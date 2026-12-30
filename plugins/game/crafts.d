module plugins.game.crafts;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import base.readiness : Readiness;
import base.units : Time;
import common.material : Material, MaterialSet, isEmpty;
import plugins.crafting.crafting : HAND, IdSet, Job, Product, Recipe, Reward, Shortfall, Station, Step, Taken, Upgrade, canCraft, jobFor, madeBy, planRecipe, shortOf, takeIngredients;
import plugins.crafting.inventory : Inventory, SLOT_COUNT, Stack;
import plugins.crafting.items : Item;
import plugins.game.air : isUnlit, paceOf;
import plugins.game.beacons : Beacon, sightingOf;
import plugins.game.bindings : Rules;
import plugins.game.game : Game, STATION_REACH;
import plugins.game.guide : noticeMade;
import plugins.game.notes : Note, NoteKind;
import plugins.game.ui : Click, FEW_CRAFTS;

enum uint MOST_CRAFTS_AT_ONCE = 81;

enum CraftKind : ubyte {
    recipe,
    work,
}

struct Work {
    Station function(ref const Game game, ref const Crafting crafting) station;
    Time function(ref const Game game, ref const Crafting crafting) time;
    void function(ref Game game, ref const Crafting crafting) finish;
    void function(ref Game game, ref const Crafting crafting) cancel;
    const(char)[] function(ref const Game game, ref const Crafting crafting, char[] buffer) label;
}

struct Crafting {
    Taken taken;
    Time left;
    uint index;
    CraftKind kind;
    Readiness started;
    uint job;
    Step step;
    const(Work)* work;
    ulong[2] payload;
    Stack held;
    uint order;
}

Station craftStationOf(ref const Game game, ref const Crafting crafting) {
    final switch (crafting.kind) {
        case CraftKind.recipe:
            return game.crafting.recipes.ptr[crafting.index].station;
        case CraftKind.work:
            return crafting.work.station(game, crafting);
    }
}

bool isSameCraft(ref const Crafting a, ref const Crafting b) {
    return a.kind == b.kind && a.work is b.work && a.index == b.index && a.payload == b.payload && a.held.item == b.held.item;
}

Time timeOf(ref const Game game, ref const Crafting crafting) {
    final switch (crafting.kind) {
        case CraftKind.recipe:
            return game.crafting.recipes.ptr[crafting.index].time;
        case CraftKind.work:
            return crafting.work.time(game, crafting);
    }
}

enum PlanOutcome : ubyte {
    possible,
    lacking,
    roundabout,
}

struct RecipePlan {
    Shortfall shortfall;
    uint steps;
    PlanOutcome outcome;
}

bool hasStation(ref const Game game, Station station) {
    return station == HAND || game.rules == Rules.creative || game.keptStation(station).exists;
}

IdSet usableStations(ref const Game game) {
    IdSet usable;
    foreach (index; 0 .. cast(uint) game.crafting.stations.length) {
        if (game.hasStation(Station(cast(ubyte) index))) {
            usable.set(index);
        }
    }
    return usable;
}

struct Filled {
    Inventory left;
    uint lacking;
}

Filled fillJob(ref const Game game, ref Job job, ref Inventory from) {
    Filled made = Filled(job.held);
    foreach (ref crafting; game.crafts.slice()) {
        if (crafting.kind == CraftKind.recipe && crafting.job == job.id) {
            const(Recipe)* recipe = &game.crafting.recipes.ptr[crafting.index];
            if (crafting.started == Readiness.pending) {
                foreach (ref need; recipe.needs[0 .. recipe.needed]) {
                    uint had = lowerOf(need.count, made.left.countAmong(need.accepted));
                    uint moved = lowerOf(need.count - had, from.countAmong(need.accepted));
                    made.left.spendAmong(need.accepted, had);
                    from.moveAmong(job.held, need.accepted, moved, null);
                    made.lacking += need.count - had - moved;
                }
            }
            if (crafting.step == Step.feeding) {
                made.left.gain(Stack(recipe.made.item, recipe.yield), null);
            }
        }
    }
    return made;
}

void gainAll(ref Inventory into, ref const Inventory from) {
    foreach (ref stack; from.slots) {
        if (!stack.isEmpty) {
            into.gain(stack, null);
        }
    }
}

MaybeIndex!uint lackingJob(ref const Game game, ref Inventory spare) {
    uint index = 0;
    uint lacking = 0;
    while (index < game.jobs.length && lacking == 0) {
        Job trial = game.jobs.ptr[index];
        Filled filled = fillJob(game, trial, spare);
        lacking = filled.lacking;
        if (lacking == 0) {
            gainAll(spare, filled.left);
            index += 1;
        }
    }
    if (index < game.jobs.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

MaybeIndex!uint freeSlot(ref const Inventory inventory) {
    uint slot = 0;
    while (slot < SLOT_COUNT && !inventory.slots[slot].isEmpty) {
        slot += 1;
    }
    return MaybeIndex!uint.within(slot, SLOT_COUNT);
}

Inventory atHand(ref const Game game) {
    Inventory all = game.inventory;
    MaybeIndex!uint slot = freeSlot(all);
    if (slot.exists) {
        all.slots[slot.value] = game.carried;
    }
    return all;
}

Inventory stockOf(ref const Game game) {
    Inventory spare;
    lackingJob(game, spare);
    Inventory stock = atHand(game);
    gainAll(stock, spare);
    return stock;
}

RecipePlan planOf(ref const Game game, uint recipe) {
    Inventory stock = stockOf(game);
    return planFrom(game, recipe, stock);
}

bool isMadeOnTheWay(const(Recipe)[] recipes, const(uint)[] feeding, Item item) {
    size_t index = 0;
    while (index < feeding.length && recipes[feeding[index]].made.item != item) {
        index += 1;
    }
    return index < feeding.length;
}

bool isRoundabout(const(Recipe)[] recipes, const(uint)[] plan, ref const Inventory before, ref const Inventory left) {
    const(Recipe)* last = &recipes[plan[$ - 1]];
    Item item = last.made.item;
    return last.made.product == Product.item && (left.countOf(item) + last.yield <= before.countOf(item) || isMadeOnTheWay(recipes, plan[0 .. $ - 1], item));
}

RecipePlan planOnce(ref const Game game, uint recipe, ref const Inventory stock, ref Array!uint plan) {
    const(Recipe)[] recipes = game.crafting.recipes.slice();
    IdSet usable = game.usableStations();
    Inventory left = stock;
    Shortfall shortfall = game.crafting.planRecipe(left, recipe, 1, plan, 0, usable);
    if (shortfall.count > 0) {
        return RecipePlan(shortfall, 0, PlanOutcome.lacking);
    } else if (plan.length > 1 && isRoundabout(recipes, plan.slice(), stock, left)) {
        return RecipePlan(stock.shortOf(recipes[recipe]), 0, PlanOutcome.roundabout);
    } else {
        return RecipePlan(Shortfall.init, cast(uint) plan.length, PlanOutcome.possible);
    }
}

RecipePlan planFrom(ref const Game game, uint recipe, ref const Inventory stock) {
    Array!uint plan;
    RecipePlan made = planOnce(game, recipe, stock, plan);
    plan.release();
    return made;
}

bool hasOrQueued(ref const Game game, Upgrade upgrade) {
    const(Recipe)[] recipes = game.crafting.recipes.slice();
    uint index = 0;
    while (index < game.crafts.length && !(game.crafts.ptr[index].kind == CraftKind.recipe && recipes[game.crafts.ptr[index].index].made.product == Product.upgrade && recipes[game.crafts.ptr[index].index].made.upgrade == upgrade)) {
        index += 1;
    }
    return game.owned.has(upgrade.id) || index < game.crafts.length;
}

bool isRepeatedUpgrade(ref const Game game, uint recipe) {
    const(Recipe)* chosen = &game.crafting.recipes.ptr[recipe];
    return chosen.made.product == Product.upgrade && game.hasOrQueued(chosen.made.upgrade);
}

bool craft(ref Game game, uint recipe) {
    Inventory stock = stockOf(game);
    Array!uint plan;
    RecipePlan planned = planOnce(game, recipe, stock, plan);
    bool queued = !game.isRepeatedUpgrade(recipe) && planned.outcome == PlanOutcome.possible;
    if (game.isRepeatedUpgrade(recipe)) {
        Note made = {kind: NoteKind.upgradeQueued, label: game.crafting.upgrades.ptr[game.crafting.recipes.ptr[recipe].made.upgrade.id].title};
        game.post(made);
    } else if (planned.outcome != PlanOutcome.possible) {
        Note made = {kind: NoteKind.missingIngredients, label: planned.shortfall.label, amount: planned.shortfall.count};
        game.post(made);
    } else {
        game.enqueueAtHand(plan.slice());
    }
    plan.release();
    return queued;
}

void enqueueAtHand(ref Game game, const(uint)[] plan) {
    MaybeIndex!uint slot = freeSlot(game.inventory);
    if (slot.exists) {
        game.inventory.slots[slot.value] = game.carried;
        game.carried = Stack.init;
    }
    game.enqueue(plan);
    if (slot.exists) {
        game.carried = game.inventory.slots[slot.value];
        game.inventory.slots[slot.value] = Stack.init;
    }
}

bool canQueue(ref const Game game, uint recipe) {
    return !game.isRepeatedUpgrade(recipe) && planOf(game, recipe).outcome == PlanOutcome.possible;
}

uint craftSeveral(ref Game game, uint recipe, uint wanted) {
    uint queued = 0;
    while (queued < wanted && game.canQueue(recipe)) {
        game.craft(recipe);
        queued += 1;
    }
    if (queued == 0) {
        game.craft(recipe);
    }
    return queued;
}

void enqueue(ref Game game, const(uint)[] plan) {
    game.lastJob += 1;
    game.jobs.append(game.crafting.jobFor(game.inventory, plan, game.lastJob));
    foreach (at, index; plan) {
        Step step = Step.last;
        if (at + 1 < plan.length) {
            step = Step.feeding;
        }
        game.queue(Crafting(Taken.init, game.crafting.recipes.ptr[index].time, index, CraftKind.recipe, Readiness.pending, game.lastJob, step));
    }
}

void queue(ref Game game, Crafting crafting) {
    game.lastQueued += 1;
    Crafting made = crafting;
    made.order = game.lastQueued;
    game.crafts.append(made);
}

void requeue(ref Game game, Crafting crafting) {
    size_t at = game.crafts.length;
    while (at > 0 && game.crafts.ptr[at - 1].order > crafting.order) {
        at -= 1;
    }
    game.crafts.append(crafting);
    foreach_reverse (later; at + 1 .. game.crafts.length) {
        game.crafts.ptr[later] = game.crafts.ptr[later - 1];
    }
    game.crafts.ptr[at] = crafting;
}

uint jobIndexOf(ref const Game game, uint id) {
    uint index = 0;
    while (index < game.jobs.length && game.jobs.ptr[index].id != id) {
        index += 1;
    }
    assert(index < game.jobs.length);
    return index;
}

void closeJob(ref Game game, uint id) {
    uint index = game.jobIndexOf(id);
    Inventory left = game.jobs.ptr[index].held;
    foreach (later; index + 1 .. game.jobs.length) {
        game.jobs.ptr[later - 1] = game.jobs.ptr[later];
    }
    game.jobs.length -= 1;
    foreach (ref job; game.jobs.slice()) {
        fillJob(game, job, left);
    }
    foreach (ref stack; left.slots) {
        if (!stack.isEmpty) {
            game.store(stack);
        }
    }
}

uint recipeOfJob(ref const Game game, uint id) {
    size_t index = game.crafts.length - 1;
    while (!(game.crafts.ptr[index].kind == CraftKind.recipe && game.crafts.ptr[index].job == id && game.crafts.ptr[index].step == Step.last)) {
        index -= 1;
    }
    return game.crafts.ptr[index].index;
}

void replanLacking(ref Game game) {
    foreach (_; 0 .. game.jobs.length) {
        Inventory spare;
        MaybeIndex!uint lacking = lackingJob(game, spare);
        if (lacking.exists) {
            uint id = game.jobs.ptr[lacking.value].id;
            uint recipe = game.recipeOfJob(id);
            game.cancelJob(id);
            game.craft(recipe);
        }
    }
}

void cancelJob(ref Game game, uint id) {
    size_t index = game.crafts.length;
    while (index > 0) {
        index -= 1;
        Crafting step = game.crafts.ptr[index];
        if (step.kind == CraftKind.recipe && step.job == id) {
            if (step.started == Readiness.ready) {
                game.giveBack(game.crafting.recipes.ptr[step.index], step.taken);
            }
            game.removeCraft(index);
        }
    }
    game.closeJob(id);
}

void giveBack(ref Game game, ref const Recipe recipe, ref const Taken taken) {
    foreach (need, ref ingredient; recipe.needs[0 .. recipe.needed]) {
        foreach (option, item; ingredient.accepted) {
            if (taken.counts[need][option] > 0) {
                game.store(Stack(item, taken.counts[need][option]));
            }
        }
    }
}

void cancelCraft(ref Game game, uint index) {
    if (index < game.crafts.length) {
        Crafting crafting = game.crafts.ptr[index];
        final switch (crafting.kind) {
            case CraftKind.recipe:
                game.cancelJob(crafting.job);
                game.replanLacking();
                break;
            case CraftKind.work:
                crafting.work.cancel(game, crafting);
                game.removeCraft(index);
                break;
        }
    }
}

uint cancelsFor(ref const Game game, Click click) {
    final switch (click) {
        case Click.primary:
            return 1;
        case Click.secondary:
            return FEW_CRAFTS;
        case Click.quick:
            return cast(uint) game.crafts.length;
    }
}

MaybeIndex!uint lastLike(ref const Game game, ref const Crafting like) {
    size_t index = game.crafts.length;
    while (index > 0 && !isSameCraft(game.crafts.ptr[index - 1], like)) {
        index -= 1;
    }
    if (index > 0) {
        return MaybeIndex!uint.of(cast(uint) index - 1);
    } else {
        return MaybeIndex!uint.init;
    }
}

uint cancelSeveral(ref Game game, uint index, uint wanted) {
    uint cancelled = 0;
    if (index < game.crafts.length) {
        Crafting like = game.crafts.ptr[index];
        MaybeIndex!uint next = MaybeIndex!uint.of(index);
        while (cancelled < wanted && next.exists) {
            game.cancelCraft(next.value);
            cancelled += 1;
            next = game.lastLike(like);
        }
    }
    return cancelled;
}

Maybe!Beacon keptStation(ref const Game game, Station station) {
    if (!game.usedStations[station.id].exists) {
        return Maybe!Beacon.init;
    } else {
        Beacon spot = game.usedStations[station.id].value;
        Maybe!Material there = game.materialAt(spot.chunk, spot.cell);
        if (there.exists && there.value != game.crafting.stations.ptr[station.id].block) {
            return Maybe!Beacon.init;
        } else {
            return Maybe!Beacon.of(spot);
        }
    }
}

bool isNearStation(ref const Game game, Station station) {
    Maybe!Beacon spot = game.keptStation(station);
    return spot.exists && game.materialAt(spot.value.chunk, spot.value.cell).exists && !(game.sightingOf(spot.value).distance > STATION_REACH);
}

bool isStationReady(ref const Game game, Station station) {
    return station == HAND || game.rules == Rules.creative || game.isNearStation(station);
}

bool canStart(ref const Game game, ref const Crafting crafting) {
    final switch (crafting.kind) {
        case CraftKind.recipe:
            return game.jobs.ptr[game.jobIndexOf(crafting.job)].held.canCraft(game.crafting.recipes.ptr[crafting.index]);
        case CraftKind.work:
            return true;
    }
}

bool isPlaceReady(ref const Game game, ref const Crafting crafting) {
    final switch (crafting.kind) {
        case CraftKind.recipe:
            MaterialSet within = game.crafting.recipes.ptr[crafting.index].within;
            return within.isEmpty || game.rules == Rules.creative || game.isBodyIn(within);
        case CraftKind.work:
            return true;
    }
}

struct StationsNear {
    IdSet asked;
    IdSet ready;

    bool isReady(ref const Game game, Station station) {
        if (!asked.has(station.id)) {
            asked.set(station.id);
            if (game.isStationReady(station)) {
                ready.set(station.id);
            }
        }
        return ready.has(station.id);
    }
}

bool isWorkable(ref const Game game, ref const Crafting crafting, ref StationsNear near) {
    return near.isReady(game, game.craftStationOf(crafting)) && game.isPlaceReady(crafting) && !isUnlit(game, game.craftStationOf(crafting)) && (crafting.started == Readiness.ready || game.canStart(crafting));
}

void start(ref Game game, ref Crafting crafting) {
    final switch (crafting.kind) {
        case CraftKind.recipe:
            crafting.taken = game.jobs.ptr[game.jobIndexOf(crafting.job)].held.takeIngredients(game.crafting.recipes.ptr[crafting.index]).value;
            break;
        case CraftKind.work:
            break;
    }
    crafting.started = Readiness.ready;
}

void finish(ref Game game, Crafting crafting) {
    final switch (crafting.kind) {
        case CraftKind.recipe:
            const(Recipe)* recipe = &game.crafting.recipes.ptr[crafting.index];
            Stack made = game.crafting.madeBy(*recipe, crafting.taken);
            final switch (crafting.step) {
                case Step.feeding:
                    game.jobs.ptr[game.jobIndexOf(crafting.job)].held.gain(made, null);
                    break;
                case Step.last:
                    game.grant(recipe.made, made);
                    game.closeJob(crafting.job);
                    break;
            }
            game.noticeCrafted(*recipe);
            break;
        case CraftKind.work:
            game.noticeWorking(game.craftStationOf(crafting));
            crafting.work.finish(game, crafting);
            break;
    }
}

void noticeCrafted(ref Game game, ref const Recipe recipe) {
    game.noticeWorking(recipe.station);
    noticeMade(game, recipe.made.item);
}

void grant(ref Game game, Reward reward, Stack stack) {
    final switch (reward.product) {
        case Product.item:
            game.store(stack);
            Note made = {kind: NoteKind.crafted, item: stack.item, amount: stack.count};
            game.post(made);
            break;
        case Product.upgrade:
            if (!game.owned.has(reward.upgrade.id)) {
                game.owned.set(reward.upgrade.id);
                foreach (extension; game.linkage.extensions) {
                    extension.upgraded(game);
                }
                Note granted = {kind: NoteKind.upgraded, label: game.crafting.upgrades.ptr[reward.upgrade.id].title};
                game.post(granted);
            }
            break;
    }
}

MaybeIndex!uint activeCraft(ref const Game game) {
    uint index = 0;
    StationsNear near;
    while (index < game.crafts.length && !game.isWorkable(game.crafts.ptr[index], near)) {
        index += 1;
    }
    if (index < game.crafts.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

void advanceCrafting(ref Game game, Time dt) {
    Time unspent = dt;
    MaybeIndex!uint active = game.activeCraft();
    while (active.exists && unspent > Time(0)) {
        uint index = active.value;
        Crafting* crafting = &game.crafts.ptr[index];
        if (crafting.started == Readiness.pending) {
            game.start(*crafting);
        }
        float pace = paceOf(game, game.craftStationOf(*crafting));
        Time needed = crafting.left / pace;
        Time spent = lowerOf(unspent, needed);
        if (spent < needed) {
            crafting.left = crafting.left - spent * pace;
        } else {
            crafting.left = Time(0);
        }
        unspent = unspent - spent;
        if (crafting.left <= Time(0)) {
            Crafting done = *crafting;
            game.removeCraft(index);
            game.finish(done);
        }
        active = game.activeCraft();
    }
}

void removeCraft(ref Game game, size_t index) {
    foreach (later; index + 1 .. game.crafts.length) {
        game.crafts.ptr[later - 1] = game.crafts.ptr[later];
    }
    game.crafts.length -= 1;
}
