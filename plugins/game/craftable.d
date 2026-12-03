module plugins.game.craftable;

import base.array : Array;
import plugins.crafting.crafting : Station, recipes;
import plugins.game.game : Game;
import plugins.game.save : Reader, Remap, Section, Writer, putName, takeName;

enum string CRAFTABLE_SECTION = "game:craftable";

enum Craftable : ubyte {
    now,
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
    if (game.canQueue(recipe)) {
        return Craftable.now;
    } else if (hasBeenCraftable(game, recipe) || game.isRepeatedUpgrade(recipe)) {
        return Craftable.lacking;
    } else {
        return Craftable.never;
    }
}

Array!Listing listingsAt(ref const Game game, Station station) {
    Array!Listing found;
    foreach (index, ref recipe; recipes()) {
        if (recipe.station == station) {
            found.append(Listing(cast(uint) index, standingOf(game, cast(uint) index)));
        }
    }
    return found;
}

string headingOf(Craftable standing) {
    final switch (standing) {
        case Craftable.now:
            return "can be made now";
        case Craftable.lacking:
            return "short of something";
        case Craftable.never:
            return "never had what it takes";
    }
}

void noticeCraftable(ref Game game) {
    if (recipes().length > 0) {
        game.beenCraftable.cover(recipes().length);
        game.nextCraftable = (game.nextCraftable + 1) % cast(uint) recipes().length;
        if (!game.beenCraftable.has(game.nextCraftable) && game.canQueue(game.nextCraftable)) {
            game.beenCraftable.set(game.nextCraftable);
        }
    }
}

void writeCraftable(ref const Game game, ref Writer writer) {
    uint count = 0;
    foreach (index; 0 .. cast(uint) recipes().length) {
        if (hasBeenCraftable(game, index)) {
            count += 1;
        }
    }
    writer.put(count);
    foreach (index, ref recipe; recipes()) {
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
    game.beenCraftable.cover(recipes().length);
    while (whole && taken < count) {
        const(char)[] name;
        whole = reader.takeName(name);
        foreach (index, ref recipe; recipes()) {
            if (whole && recipe.name == name) {
                game.beenCraftable.set(index);
            }
        }
        taken += 1;
    }
}

immutable Section CRAFTABLE = Section(CRAFTABLE_SECTION, &writeCraftable, &readCraftable);
