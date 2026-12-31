module plugins.connector.settings;

import base.own : Own;
import common.material : Material;
import common.worldgen.greattree : GreatTree;
import common.worldgen.site : Span;
import common.worldgen.tags : KindTag;

enum int HALF_WIDTH = 4;
enum int DOOR_TOP = 3;
enum Span DOOR = Span(-1, 0);
enum uint RAINBOW_BANDS = 6;

enum Style : ubyte {
    tower,
    spiral,
    straight,
    hall,
    hidden,
    paired,
    rainbow,
}

bool isArched(Style style) {
    return style == Style.straight || style == Style.rainbow;
}

enum Dress : ubyte {
    masonry,
    trunk,
    stairwell,
    shelves,
}

enum Routing : ubyte {
    unrouted,
    routed,
    roundTrip,
}

enum Bridge : ubyte {
    built,
    hidden,
    none,
}

struct Ground {
    KindTag tag;
    int level;
    Bridge bridge;
    Dress dress;
    int above;
    int leaving;
}

struct Pair {
    KindTag lower;
    KindTag upper;
    uint[Style.max + 1] shares;

    uint total() const {
        uint sum = 0;
        foreach (share; shares) {
            sum += share;
        }
        return sum;
    }
}

struct Palette {
    Material wall;
    Material trim;
    Material floor;
}

struct Sea {
    double waterLevel = 0;
}

struct Materials {
    Material landing;
    Material window;
    Material light;
    Material glowmoss;
    GreatTree tree;
    Sea sea;
    Own!Palette palettes;
    Palette hidden;
    Palette trunk;
    Palette stairwell;
    Palette shelves;
    Palette rainbow;
    Material[RAINBOW_BANDS] bands;
    Own!Ground grounds;
    Own!Pair pairs;
}
