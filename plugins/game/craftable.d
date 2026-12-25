module plugins.game.craftable;

import base.array : Array;
import base.units : Time;
import plugins.crafting.crafting : Recipe, Station, canCraft;
import plugins.crafting.inventory : Inventory;
import plugins.game.crafts : canQueue, canQueueFrom, isRepeatedUpgrade, stockOf;
import plugins.game.game : Game, System;
import plugins.game.save : Reader, Remap, Section, Writer, putName, takeName;

enum string CRAFTABLE_SECTION = "game:craftable";

enum Craftable : ubyte {
    now,
    through,
    lacking,
    never,
}

enum uint CRAFTABLE_COUNT = Craftable.max + 1;

struct Listing {
    uint recipe;
    Craftable standing;
}

bool hasBeenCraftable(ref const Game game, uint recipe) {
    return recipe < game.beenCraftable.count && game.beenCraftable.has(recipe);
}

Craftable standingOf(ref const Game game, uint recipe) {
    Inventory stock = stockOf(game);
    return standingFrom(game, recipe, stock);
}

Craftable standingFrom(ref const Game game, uint recipe, ref const Inventory stock) {
    bool queueable = game.canQueueFrom(recipe, stock);
    if (queueable && game.inventory.canCraft(game.crafting.recipes.ptr[recipe])) {
        return Craftable.now;
    } else if (queueable) {
        return Craftable.through;
    } else if (hasBeenCraftable(game, recipe) || game.isRepeatedUpgrade(recipe)) {
        return Craftable.lacking;
    } else {
        return Craftable.never;
    }
}

Array!Listing listingsAt(ref const Game game, Station station) {
    Array!Listing found;
    Inventory stock = stockOf(game);
    foreach (index, ref recipe; game.crafting.recipes.slice()) {
        if (recipe.station == station) {
            found.append(Listing(cast(uint) index, standingFrom(game, cast(uint) index, stock)));
        }
    }
    return found;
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
            return "Ingredients not found yet";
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
    foreach (index, ref recipe; recipes) {
        if (hasBeenCraftable(game, cast(uint) index)) {
            writer.putName(recipe.name);
        }
    }
}

void readCraftable(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    const(Recipe)[] recipes = game.crafting.recipes.slice();
    game.beenCraftable.cover(recipes.length);
    while (whole && taken < count) {
        const(char)[] name;
        whole = reader.takeName(name);
        foreach (index, ref recipe; recipes) {
            if (whole && recipe.name == name) {
                game.beenCraftable.set(index);
            }
        }
        taken += 1;
    }
}

immutable System CRAFTABLE_SYSTEM = {step: &noticeCraftable};
immutable Section CRAFTABLE = Section(CRAFTABLE_SECTION, &writeCraftable, &readCraftable);
