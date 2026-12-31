module plugins.crafting.crafting;

import core.stdc.math : ceilf;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : lowerOf;
import base.own : Own;
import base.units : Time;
import common.finish : Finish, USUAL_MAKE;
import common.material : Material, MaterialSet, Materials, has;
import common.worldgen.tags : KindTag;
import plugins.crafting.inventory : Inventory, Stack, isAmong;
import plugins.crafting.items : Item, ItemKind, Items, itemOf, titleOf;

enum uint MOST_PLAN_DEPTH = 4;
enum uint BITS_PER_SET_WORD = 32;

struct Station {
    uint id;
}

struct Upgrade {
    uint id;
}

struct Insight {
    uint id;
}

enum Station HAND = Station(0);

struct IdSet {
    Own!uint words;

    bool has(uint id) const {
        return (words.at(id / BITS_PER_SET_WORD) & (1u << (id % BITS_PER_SET_WORD))) != 0;
    }

    void set(uint id) {
        words.reach(id / BITS_PER_SET_WORD) |= 1u << (id % BITS_PER_SET_WORD);
    }

    void flip(uint id) {
        words.reach(id / BITS_PER_SET_WORD) ^= 1u << (id % BITS_PER_SET_WORD);
    }
}

enum Product : ubyte {
    item,
    upgrade,
}

enum Trigger : ubyte {
    otherwise,
    broke,
    worked,
    read,
    revealed,
    landed,
    confirmed,
}

struct Ingredient {
    const(Item)[] options;
    const(char)[] label;
    uint count;

    const(Item)[] accepted() const return {
        return options;
    }
}

struct Reward {
    Item item;
    Upgrade upgrade;
    Product product;

    static Reward of(Item item) {
        return Reward(item);
    }

    static Reward of(Upgrade upgrade) {
        return Reward(Item.init, upgrade, Product.upgrade);
    }
}

struct Recipe {
    const(Ingredient)[] needs;
    Time time;
    Reward made;
    uint yield;
    Station station;
    MaterialSet within;
    const(char)[] withinLabel;
}

struct StationInfo {
    Material block;
}

struct UpgradeInfo {
    string title;
    uint enough;
}

struct InsightRule {
    string title;
    string notice;
    Trigger trigger;
    const(Item)[] noticed;
    uint family;
    Station station;
    KindTag ground;
    Maybe!Reward earns;

    static InsightRule working(string title, string notice, Station station) {
        InsightRule made = InsightRule(title, notice, Trigger.worked);
        made.station = station;
        return made;
    }

    static InsightRule breaking(string title, string notice, Group broken) {
        return InsightRule(title, notice, Trigger.broke, broken.items);
    }

    static InsightRule reading(string title, string notice, Group read) {
        return InsightRule(title, notice, Trigger.read, read.items);
    }

    static InsightRule revealing(string title, string notice, uint family) {
        InsightRule made = InsightRule(title, notice, Trigger.revealed);
        made.family = family;
        return made;
    }

    static InsightRule confirming(string title, string notice, uint family) {
        InsightRule made = InsightRule(title, notice, Trigger.confirmed);
        made.family = family;
        return made;
    }

    static InsightRule landing(string title, string notice, KindTag ground) {
        InsightRule made = InsightRule(title, notice, Trigger.landed);
        made.ground = ground;
        return made;
    }

    InsightRule earning(Reward reward) const {
        InsightRule made = cast(InsightRule) this;
        made.earns = Maybe!Reward.of(reward);
        return made;
    }
}

struct Group {
    string label;
    const(Item)[] items;
}

struct Need {
    Group group;
    uint count = 1;
}

struct Making {
    Station station;
    float seconds = 1;
    Reward made;
    uint yield = 1;
    const(Material)[] within;
    string withinLabel;
}

struct CraftingTables {
    Items items;
    Item dye;
    Array!Recipe recipes;
    Array!(Array!Item) pool;
    Array!(Array!Ingredient) needed;
    Array!StationInfo stations;
    Array!UpgradeInfo upgrades;
    Array!InsightRule insights;

    static CraftingTables make(const(Materials)* materials) {
        CraftingTables made;
        made.items.materials = materials;
        made.stations.append(StationInfo(Material.none));
        return made;
    }

    Station addStation(Material block) {
        stations.append(StationInfo(block));
        return Station(cast(uint) stations.length - 1);
    }

    Upgrade addUpgrade(string title, uint enough = 0) {
        upgrades.append(UpgradeInfo(title, enough));
        return Upgrade(cast(uint) upgrades.length - 1);
    }

    Insight addInsight(InsightRule rule) {
        insights.append(rule);
        return Insight(cast(uint) insights.length - 1);
    }

    Group group(string label, const(Item)[] members...) {
        Array!Item kept;
        kept.appendAll(members);
        pool.append(kept);
        return Group(label, kept.slice());
    }

    Group blocks(string label, const(Material)[] members...) {
        return blocksBeside(label, null, members);
    }

    Group blocksBeside(string label, const(Material)[] added, const(Material)[] members...) {
        Array!Item kept;
        foreach (member; members) {
            kept.append(itemOf(member));
        }
        foreach (member; added) {
            kept.append(itemOf(member));
        }
        pool.append(kept);
        return Group(label, kept.slice());
    }

    Group only(Item item) {
        return group(items.titleOf(item), item);
    }

    Group only(Material material) {
        return only(itemOf(material));
    }

    Need need(Group group, uint count = 1) {
        return Need(group, count);
    }

    Need need(Item item, uint count = 1) {
        return Need(only(item), count);
    }

    Need need(Material material, uint count = 1) {
        return Need(only(material), count);
    }

    uint addRecipe(Making making, const(Need)[] needs...) {
        assert(needs.length > 0);
        Recipe recipe;
        recipe.time = Time(making.seconds);
        recipe.station = making.station;
        recipe.made = making.made;
        recipe.yield = making.yield;
        recipe.within = MaterialSet.of(making.within);
        recipe.withinLabel = making.withinLabel;
        Array!Ingredient kept;
        foreach (need; needs) {
            kept.append(Ingredient(othersThan(recipe, need), need.group.label, need.count));
        }
        needed.append(kept);
        recipe.needs = kept.slice();
        recipes.append(recipe);
        return cast(uint) recipes.length - 1;
    }

    const(Item)[] othersThan(ref const Recipe recipe, ref const Need need) {
        if (recipe.made.product != Product.item || recipe.yield > need.count || !recipe.made.item.isAmong(need.group.items)) {
            return need.group.items;
        } else {
            Array!Item kept;
            foreach (item; need.group.items) {
                if (item != recipe.made.item) {
                    kept.append(item);
                }
            }
            pool.append(kept);
            return kept.slice();
        }
    }

    void release() {
        foreach (ref kept; pool.slice()) {
            kept.release();
        }
        pool.release();
        foreach (ref kept; needed.slice()) {
            kept.release();
        }
        needed.release();
        items.wares.release();
        recipes.release();
        stations.release();
        upgrades.release();
        insights.release();
    }
}

Maybe!Station stationOf(ref const CraftingTables tables, Material material) {
    uint index = 1;
    while (index < tables.stations.length && tables.stations.ptr[index].block != material) {
        index += 1;
    }
    if (index < tables.stations.length) {
        return Maybe!Station.of(Station(index));
    } else {
        return Maybe!Station.init;
    }
}

struct Take {
    Item item;
    uint count;
    uint need;
}

struct Taken {
    Own!Take takes;

    void add(Take take) {
        takes.add(take);
    }

    const(Take)[] slice() const return {
        return takes.slice();
    }
}

enum Step : ubyte {
    last,
    feeding,
}

struct Job {
    uint id;
    Inventory held;
}

Shortfall shortOf(ref const Inventory inventory, ref const Recipe recipe) {
    uint index = 0;
    while (index < recipe.needs.length && inventory.countAmong(recipe.needs[index].accepted) >= recipe.needs[index].count) {
        index += 1;
    }
    if (index < recipe.needs.length) {
        return Shortfall(recipe.needs[index].label, recipe.needs[index].count - inventory.countAmong(recipe.needs[index].accepted));
    } else {
        return Shortfall.init;
    }
}

bool canCraft(ref const Inventory inventory, ref const Recipe recipe) {
    return inventory.shortOf(recipe).count == 0;
}

bool isConsumedBy(Item item, ref const Recipe recipe) {
    uint need = 0;
    while (need < recipe.needs.length && !item.isAmong(recipe.needs[need].accepted)) {
        need += 1;
    }
    return need < recipe.needs.length;
}

Maybe!Taken takeIngredients(ref Inventory inventory, ref const Recipe recipe) {
    if (!inventory.canCraft(recipe)) {
        return Maybe!Taken.init;
    } else {
        Taken taken;
        foreach (need, ref ingredient; recipe.needs) {
            uint left = ingredient.count;
            foreach (option, item; ingredient.accepted) {
                uint spent = lowerOf(left, inventory.countAmong(ingredient.accepted[option .. option + 1]));
                if (spent > 0) {
                    inventory.spend(item, spent);
                    taken.add(Take(item, spent, cast(uint) need));
                    left -= spent;
                }
            }
        }
        return Maybe!Taken.of(taken);
    }
}

Stack madeBy(ref const CraftingTables tables, ref const Recipe recipe, ref const Taken taken) {
    const(Materials)* materials = tables.items.materials;
    Stack made = Stack(recipe.made.item, recipe.yield);
    if (made.item.kind == ItemKind.block && materials.takesMake.has(made.item.block)) {
        foreach (take; taken.slice()) {
            if (take.item.kind == ItemKind.block && materials.makeOf.ptr[take.item.block.id] != USUAL_MAKE) {
                made.finish.make = materials.makeOf.ptr[take.item.block.id];
            }
        }
    } else {
        made.finish = tables.finishOf(recipe);
    }
    return made;
}

Finish finishOf(ref const CraftingTables tables, ref const Recipe recipe) {
    Finish made;
    if (recipe.made.product == Product.item && recipe.made.item == tables.dye) {
        made.dye = tables.items.materials.dyeOf.ptr[recipe.needs[0].options[0].block.id];
    }
    return made;
}

struct Shortfall {
    const(char)[] label;
    uint count;
}

Job jobFor(ref const CraftingTables tables, ref Inventory inventory, const(uint)[] plan, uint id) {
    Job job = Job(id);
    Inventory coming;
    foreach (step, index; plan) {
        const(Recipe)* recipe = &tables.recipes.ptr[index];
        foreach (ref need; recipe.needs) {
            uint made = lowerOf(need.count, coming.countAmong(need.accepted));
            coming.spendAmong(need.accepted, made);
            inventory.moveAmong(job.held, need.accepted, need.count - made, null);
        }
        if (step + 1 < plan.length) {
            coming.gain(Stack(recipe.made.item, recipe.yield), null);
        }
    }
    return job;
}

void gatherMakers(ref const CraftingTables tables, Item item, ref Array!uint makers) {
    foreach (index, ref recipe; tables.recipes.slice()) {
        if (recipe.made.product == Product.item && recipe.made.item == item) {
            size_t at = makers.length;
            makers.append(cast(uint) index);
            while (at > 0 && tables.recipes.ptr[makers.ptr[at - 1]].yield < recipe.yield) {
                makers.ptr[at] = makers.ptr[at - 1];
                at -= 1;
            }
            makers.ptr[at] = cast(uint) index;
        }
    }
}

Shortfall planNeed(ref const CraftingTables tables, ref Inventory stock, ref const Ingredient need, uint wanted, ref Array!uint plan, uint depth, ref const IdSet usable) {
    Array!uint makers;
    if (depth < MOST_PLAN_DEPTH) {
        tables.gatherMakers(need.options[0], makers);
    }
    uint missing = wanted - stock.countAmong(need.accepted);
    Shortfall reported = Shortfall(need.label, missing);
    uint reportedFrom = cast(uint) tables.recipes.length;
    uint index = 0;
    while (index < makers.length && reported.count > 0) {
        uint maker = makers.ptr[index];
        if (usable.has(tables.recipes.ptr[maker].station.id)) {
            Inventory trial = stock;
            size_t mark = plan.length;
            uint batches = cast(uint) ceilf(cast(float) missing / tables.recipes.ptr[maker].yield);
            uint made = batches * tables.recipes.ptr[maker].yield;
            Shortfall inner = tables.planRecipe(trial, maker, batches, plan, depth + 1, usable);
            if (inner.count == 0 && trial.countAmong(need.accepted) + made >= wanted) {
                uint used = lowerOf(made, wanted);
                trial.spendAmong(need.accepted, wanted - used);
                trial.gain(Stack(need.options[0], made - used), null);
                stock = trial;
                reported = Shortfall.init;
            } else {
                plan.length = mark;
                if (inner.count > 0 && maker < reportedFrom) {
                    reported = inner;
                    reportedFrom = maker;
                }
            }
        }
        index += 1;
    }
    makers.release();
    return reported;
}

Shortfall planRecipe(ref const CraftingTables tables, ref Inventory stock, uint recipe, uint times, ref Array!uint plan, uint depth, ref const IdSet usable) {
    const(Recipe)* chosen = &tables.recipes.ptr[recipe];
    Shortfall missing;
    uint index = 0;
    while (index < chosen.needs.length && missing.count == 0) {
        const(Ingredient)* need = &chosen.needs[index];
        uint wanted = need.count * times;
        if (stock.countAmong(need.accepted) < wanted) {
            missing = tables.planNeed(stock, *need, wanted, plan, depth, usable);
        } else {
            stock.spendAmong(need.accepted, wanted);
        }
        index += 1;
    }
    if (missing.count == 0) {
        foreach (_; 0 .. times) {
            plan.append(recipe);
        }
    }
    return missing;
}
