module plugins.game.names;

import base.maybe : Maybe;
import base.numbers : lowerOf;
import base.stdio : printed;
import common.worldgen.generation : Worldgen, WorldgenKind;
import common.worldgen.palette : Palette;
import contract.material : Material;
import plugins.crafting.crafting : Product, Reward, Station;
import plugins.crafting.items : Item, ItemKind, contentNameOf, itemOf;
import plugins.game.game : Game;

enum size_t NAME_CAPACITY = 32;
enum string VOWELS = "aeiouAEIOU";

const(char)[] worldNameOf(ref const Worldgen worldgen, ref const Palette palette) {
    final switch (worldgen.kind) {
        case WorldgenKind.plane:
            return "plane";
        case WorldgenKind.structure:
            return worldgen.structureName(palette);
    }
}

const(char)[] spacedName(const(char)[] name, char[] buffer) {
    size_t length = 0;
    foreach (character; name) {
        if (character >= 'A' && character <= 'Z') {
            buffer[length] = ' ';
            buffer[length + 1] = cast(char)(character - 'A' + 'a');
            length += 2;
        } else {
            buffer[length] = character;
            length += 1;
        }
    }
    return buffer[0 .. length];
}

const(char)[] materialName(ref const Game game, Material material, char[] buffer) {
    const(char)[] title = game.tables.mining.materialTitles.ptr[material.id];
    if (title.length > 0) {
        return title;
    } else {
        return displayName(game.loaded.materials.names.ptr[material.id], buffer);
    }
}

const(char)[] displayName(const(char)[] name, char[] buffer) {
    size_t start = 0;
    while (start < name.length && name[start] != ':') {
        start += 1;
    }
    if (start < name.length) {
        start += 1;
    } else {
        start = 0;
    }
    size_t length = lowerOf(name.length - start, buffer.length);
    foreach (index; 0 .. length) {
        char character = name[start + index];
        if (character == '-') {
            character = ' ';
        }
        buffer[index] = character;
    }
    return buffer[0 .. length];
}

const(char)[] shownName(const(char)[] name, char[] buffer) {
    const(char)[] spaced = displayName(name, buffer);
    if (spaced.length > 0 && spaced[0] >= 'a' && spaced[0] <= 'z') {
        buffer[0] = cast(char)(spaced[0] - 'a' + 'A');
    }
    return spaced;
}

const(char)[] itemName(ref const Game game, Item item, char[] buffer) {
    final switch (item.kind) {
        case ItemKind.nothing:
            return printed(buffer, "nothing");
        case ItemKind.block:
            return game.materialName(item.block, buffer);
        case ItemKind.ware:
            return displayName(game.crafting.items.contentNameOf(item), buffer);
    }
}

const(char)[] toolName(ref const Game game, Item tool, char[] buffer) {
    if (tool.kind == ItemKind.nothing) {
        return "a tool no recipe makes";
    } else {
        char[NAME_CAPACITY] storage;
        return withArticle(game.itemName(tool, storage[]), buffer);
    }
}

bool isVowel(char letter) {
    size_t index = 0;
    while (index < VOWELS.length && VOWELS[index] != letter) {
        index += 1;
    }
    return index < VOWELS.length;
}

const(char)[] withArticle(const(char)[] name, char[] buffer) {
    if (name.length > 0 && isVowel(name[0])) {
        return printed(buffer, "an %.*s", cast(int) name.length, name.ptr);
    } else {
        return printed(buffer, "a %.*s", cast(int) name.length, name.ptr);
    }
}

const(char)[] rewardTitle(ref const Game game, Reward reward, char[] buffer) {
    final switch (reward.product) {
        case Product.upgrade:
            return game.crafting.upgrades.ptr[reward.upgrade.id].title;
        case Product.item:
            return game.itemName(reward.item, buffer);
    }
}

const(char)[] stationName(ref const Game game, Station station, char[] buffer) {
    Maybe!Item block = game.blockItemOf(station);
    if (block.exists) {
        return game.itemName(block.value, buffer);
    } else {
        return printed(buffer, "hand");
    }
}

Maybe!Item blockItemOf(ref const Game game, Station station) {
    Material block = game.crafting.stations.ptr[station.id].block;
    if (block == Material.none) {
        return Maybe!Item.init;
    } else {
        return Maybe!Item.of(itemOf(block));
    }
}
