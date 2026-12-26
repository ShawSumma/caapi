module plugins.connector.settings;

import contract.binding : List, Named, bound;
import contract.content : Content;
import contract.material : Material;
import contract.site : Span;
import contract.trees : GreatTree;

enum int HALF_WIDTH = 4;
enum int DOOR_TOP = 3;
enum Span DOOR = Span(-1, 0);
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
    Named tag;
    int level;
    Bridge bridge;
    Dress dress;
    int above;
    int leaving;
}

struct Pair {
    Named lower;
    Named upper;
    uint tower;
    uint spiral;
    uint straight;
    uint hall;
    uint hidden;
    uint paired;

    uint shareOf(Style style) const {
        final switch (style) {
            case Style.tower:
                return tower;
            case Style.spiral:
                return spiral;
            case Style.straight:
                return straight;
            case Style.hall:
                return hall;
            case Style.hidden:
                return hidden;
            case Style.paired:
                return paired;
        }
    }

    uint total() const {
        return tower + spiral + straight + hall + hidden + paired;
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
    List!(Ground, MOST_GROUNDS) grounds;
    List!(Pair, MOST_PAIRS) pairs;
}

Materials connectorOf(const(Content)* content) {
    return content.bound!Materials("connector:materials");
}
