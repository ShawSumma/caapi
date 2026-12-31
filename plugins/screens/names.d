module plugins.screens.names;

import base.maybe : Maybe;
import base.numbers : lowerOf;
import base.stdio : printed;
import base.units : Time;
import common.material : Material;
import common.worldgen.generation : Worldgen, WorldgenKind;
import plugins.crafting.crafting : Product, Reward, Station;
import plugins.crafting.items : Item, ItemKind, itemOf, titleOf;
import plugins.session.game : Game;

enum size_t NAME_CAPACITY = 32;
enum string VOWELS = "aeiouAEIOU";
enum uint SECONDS_PER_MINUTE = 60;
enum uint SECONDS_PER_HOUR = 3600;

const(char)[] worldNameOf(ref const Worldgen worldgen) {
    final switch (worldgen.kind) {
        case WorldgenKind.plane:
            return "plane";
        case WorldgenKind.structure:
            return worldgen.world.saveName;
    }
}

const(char)[] savedTitle(const(char)[] saveName, char[] buffer) {
    size_t length = lowerOf(saveName.length, buffer.length);
    foreach (index, character; saveName[0 .. length]) {
        if (character == '-') {
            buffer[index] = ' ';
        } else {
            buffer[index] = character;
        }
    }
    return buffer[0 .. length];
}

const(char)[] materialName(ref const Game game, Material material) {
    return game.loaded.materials.titles.ptr[material.id];
}

const(char)[] itemName(ref const Game game, Item item) {
    return game.crafting.items.titleOf(item);
}

const(char)[] toolName(ref const Game game, Item tool, char[] buffer) {
    if (tool.kind == ItemKind.nothing) {
        return "a tool that cannot be crafted";
    } else {
        return withArticle(game.itemName(tool), buffer);
    }
}

const(char)[] spanText(Time span, char[] buffer) {
    uint seconds = cast(uint) span.value;
    if (seconds < SECONDS_PER_MINUTE) {
        return printed(buffer, "%u s", seconds);
    } else if (seconds < SECONDS_PER_HOUR) {
        return printed(buffer, "%u min %u s", seconds / SECONDS_PER_MINUTE, seconds % SECONDS_PER_MINUTE);
    } else {
        return printed(buffer, "%u h %u min", seconds / SECONDS_PER_HOUR, seconds % SECONDS_PER_HOUR / SECONDS_PER_MINUTE);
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

const(char)[] rewardTitle(ref const Game game, Reward reward) {
    final switch (reward.product) {
        case Product.upgrade:
            return game.crafting.upgrades.ptr[reward.upgrade.id].title;
        case Product.item:
            return game.itemName(reward.item);
    }
}

const(char)[] stationName(ref const Game game, Station station) {
    Maybe!Item block = game.blockItemOf(station);
    if (block.exists) {
        return game.itemName(block.value);
    } else {
        return "by hand";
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
