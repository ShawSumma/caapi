module plugins.connector.settings;

import base.list : List;
import common.material : Material;
import common.worldgen.greattree : GreatTree;
import common.worldgen.site : Span;
import common.worldgen.tags : KindTag;

enum int HALF_WIDTH = 4;
enum int DOOR_TOP = 3;
enum Span DOOR = Span(-1, 0);
enum uint RAINBOW_BANDS = 6;
enum size_t MOST_PALETTES = 16;
enum size_t MOST_GROUNDS = 16;
enum size_t MOST_PAIRS = 64;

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
    Material knot;
    GreatTree tree;
    Material rock;
    Sea sea;
    List!(Palette, MOST_PALETTES) palettes;
    Palette hidden;
    Palette trunk;
    Palette stairwell;
    Palette shelves;
    Palette rainbow;
    Material[RAINBOW_BANDS] bands;
    List!(Ground, MOST_GROUNDS) grounds;
    List!(Pair, MOST_PAIRS) pairs;
}
