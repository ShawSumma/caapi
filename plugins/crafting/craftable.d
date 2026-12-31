module plugins.crafting.craftable;

import base.array : Array;
import base.maybe : MaybeIndex;
import base.units : Time;
import common.material : Material;
import plugins.controls.bindings : Rules;
import plugins.crafting.crafting : Product, Recipe, Station, canCraft, isConsumedBy;
import plugins.crafting.crafts : PlanOutcome, RecipePlan, atHand, canQueue, isRepeatedUpgrade, planFrom, planOf, stockOf;
import plugins.crafting.inventory : Inventory, isAmong;
import plugins.crafting.items : Item, itemOf;
import plugins.journal.guide : Quest, currentQuest, isQuestOpen;
import plugins.session.game : Game, System;
import plugins.session.save : Reader, Section, Writer;

enum Craftable : ubyte {
    now,
    through,
    lacking,
    never,
}

enum uint CRAFTABLE_COUNT = Craftable.max + 1;

enum QuestUse : ubyte {
    current,
    ingredient,
    open,
    none,
}

struct Listing {
    uint recipe;
    Craftable standing;
    QuestUse use;
}

bool hasBeenCraftable(ref const Game game, uint recipe) {
    return recipe < game.beenCraftable.count && game.beenCraftable.has(recipe);
}

Craftable standingOf(ref const Game game, uint recipe) {
    return standingFrom(game, recipe, planOf(game, recipe));
}

Craftable standingFrom(ref const Game game, uint recipe, RecipePlan plan) {
    bool queueable = plan.outcome == PlanOutcome.possible && !game.isRepeatedUpgrade(recipe);
    Inventory held = atHand(game);
    if (queueable && held.canCraft(game.crafting.recipes.ptr[recipe])) {
        return Craftable.now;
    } else if (queueable) {
        return Craftable.through;
    } else if (hasBeenCraftable(game, recipe) || game.isRepeatedUpgrade(recipe)) {
        return Craftable.lacking;
    } else {
        return Craftable.never;
    }
}

bool isQuestItem(ref const Game game, uint quest, Item item) {
    const(Quest)* asked = &game.tables.guide.quests.ptr[quest];
    return item == asked.made || (asked.placed != Material.none && item == itemOf(asked.placed)) || (asked.used != Material.none && item == itemOf(asked.used)) || item.isAmong(asked.broke.items);
}

bool isMadeFor(ref const Game game, uint quest, ref const Recipe recipe) {
    return recipe.made.product == Product.item && isQuestItem(game, quest, recipe.made.item);
}

bool isFeeding(ref const Game game, uint quest, ref const Recipe recipe) {
    const(Recipe)[] recipes = game.crafting.recipes.slice();
    size_t index = 0;
    while (index < recipes.length && !(recipe.made.product == Product.item && isMadeFor(game, quest, recipes[index]) && recipe.made.item.isConsumedBy(recipes[index]))) {
        index += 1;
    }
    return index < recipes.length;
}

bool isForOpenQuest(ref const Game game, ref const Recipe recipe) {
    uint quest = 0;
    while (quest < game.tables.guide.quests.length && !(isQuestOpen(game, quest) && isMadeFor(game, quest, recipe))) {
        quest += 1;
    }
    return quest < game.tables.guide.quests.length;
}

QuestUse questUseOf(ref const Game game, ref const Recipe recipe) {
    MaybeIndex!uint current = currentQuest(game);
    if (game.rules != Rules.survival || !current.exists) {
        return QuestUse.none;
    } else if (isMadeFor(game, current.value, recipe)) {
        return QuestUse.current;
    } else if (isFeeding(game, current.value, recipe)) {
        return QuestUse.ingredient;
    } else if (isForOpenQuest(game, recipe)) {
        return QuestUse.open;
    } else {
        return QuestUse.none;
    }
}

bool isFiltering(ref const Game game) {
    return !game.carried.isEmpty && !game.carried.tape.exists;
}

Array!Listing listingsAt(ref const Game game, Station station) {
    Array!Listing found;
    Inventory stock = stockOf(game);
    foreach (index, ref recipe; game.crafting.recipes.slice()) {
        if (recipe.station == station && (!isFiltering(game) || game.carried.item.isConsumedBy(recipe))) {
            RecipePlan plan = planFrom(game, cast(uint) index, stock);
            if (plan.outcome != PlanOutcome.roundabout) {
                insertByUse(found, Listing(cast(uint) index, standingFrom(game, cast(uint) index, plan), questUseOf(game, recipe)));
            }
        }
    }
    return found;
}

void insertByUse(ref Array!Listing listings, Listing made) {
    size_t at = listings.length;
    listings.append(made);
    while (at > 0 && made.use < listings.ptr[at - 1].use) {
        listings.ptr[at] = listings.ptr[at - 1];
        at -= 1;
    }
    listings.ptr[at] = made;
}

string headingOf(Craftable standing) {
    final switch (standing) {
        case Craftable.now:
            return "Can make now";
        case Craftable.through:
            return "Can make, ingredients first";
        case Craftable.lacking:
            return "Missing something";
        case Craftable.never:
            return "Not possible yet";
    }
}

void noticeCraftable(ref Game game, Time) {
    size_t count = game.crafting.recipes.length;
    if (count > 0) {
        game.beenCraftable.cover(count);
        game.nextCraftable = (game.nextCraftable + 1) % cast(uint) count;
        if (!game.beenCraftable.has(game.nextCraftable) && game.canQueue(game.nextCraftable)) {
            game.beenCraftable.set(game.nextCraftable);
        }
    }
}

void writeCraftable(ref const Game game, ref Writer writer) {
    const(Recipe)[] recipes = game.crafting.recipes.slice();
    uint count = 0;
    foreach (index; 0 .. cast(uint) recipes.length) {
        if (hasBeenCraftable(game, index)) {
            count += 1;
        }
    }
    writer.put(count);
    foreach (index; 0 .. cast(uint) recipes.length) {
        if (hasBeenCraftable(game, index)) {
            writer.put(index);
        }
    }
}

void readCraftable(ref Game game, const(ubyte)[] bytes) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    game.beenCraftable.cover(game.crafting.recipes.length);
    while (whole && taken < count) {
        uint index;
        whole = reader.take(index) && index < game.crafting.recipes.length;
        if (whole) {
            game.beenCraftable.set(index);
        }
        taken += 1;
    }
}

immutable System CRAFTABLE_SYSTEM = {step: &noticeCraftable};
immutable Section CRAFTABLE = Section(&writeCraftable, &readCraftable);
