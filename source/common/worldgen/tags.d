module common.worldgen.tags;

import base.splitmix : SplitMix;

struct KindTag {
    uint bits;

    bool exists() const {
        return bits != 0;
    }
}

struct RoomTag {
    uint bits;

    bool exists() const {
        return bits != 0;
    }
}

enum KindTag kindTag(Declared) = KindTag(bitsOf(Declared.mangleof));
enum RoomTag roomTag(Declared) = RoomTag(bitsOf(Declared.mangleof));

uint bitsOf(string mangled) {
    ulong mixed = mangled.length;
    foreach (character; mangled) {
        mixed = SplitMix(mixed ^ character).next();
    }
    return cast(uint)(mixed >> 32) | 1;
}
