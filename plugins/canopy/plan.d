module plugins.canopy.plan;

import core.stdc.math : acosh, atanh, cosh, tan;
import base.list : List;
import common.material : Material;
import common.worldgen.greattree : GreatTree;
import plugins.tree.tree : Growth, endSegment, isEnding, segmentAbove;
import plugins.turtle.turtle : Drawing, FACE_CORNERS, FULL_TURN, Found, PI, QUARTER_TURN, Turtle, between, floorDiv, floorMod, lowerOf, mixed, roll;

enum int FIRST_TIER = 3;
enum int MOST_TIERS = 5;
enum int DECK_HEIGHTS = 7;
enum double DECK_RADIUS = 11;
enum double PLATEAU_SHARE = 0.8;
enum double LEAST_VERTEX_RADIUS = 7.5;
enum double MOST_VERTEX_RADIUS = 11;
enum double LEAST_FACE_RADIUS = 5;
enum double MOST_FACE_RADIUS = 8;
enum double BUILT_RADIUS = 9;
enum int VERTEX_SWING = 7;
enum int FACE_SWING = 6;
enum double FACE_ASIDE = 3;
enum double UNDER_SHARE = 0.75;
enum double HALF_CORNER = 45;
enum double GIRTH_AT_TRUNK = 3.2;
enum double GIRTH_AT_ISLET = 2.2;
enum double TRUNK_JOINT_UNDER = 12;
enum ulong ISLET_SALT = 0x49534C4E;
enum ulong RADIUS_SALT = 0x52414449;
enum ulong HEIGHT_SALT = 0x48454947;
enum ulong USE_SALT = 0x5553_4531;
enum ulong ASIDE_SALT = 0x4153_4944;
enum ulong TURN_SALT = 0x5455_524E;

enum uint MOST_TREES = 8;
enum uint MOST_PLANTS = 8;
enum uint MOST_WOODS = 6;

struct Timber {
    Material wall;
    Material post;
    Material roof;
}

struct Materials {
    Material turf;
    Material soil;
    Material stone;
    Material limb;
    Material leaves;
    Material plank;
    Material rail;
    Material vine;
    Material water;
    Material pane;
    Material door;
    Material lantern;
    Material seat;
    Material bedding;
    Material chest;
    Material workbench;
    Material furnace;
    Material bench;
    Material press;
    Material sieve;
    Material shelf;
    Material books;
    Material pamphlet;
    List!(Material, MOST_PLANTS) plants;
    List!(Timber, MOST_WOODS) timbers;
    List!(GreatTree, MOST_TREES) trees;
    GreatTree crown;
}

struct Tuning {
    double faceOdds = 0.7;
    double wayOdds = 0.6;
}

struct Canopy {
    Materials materials;
    Tuning tuning;
    GreatTree tree;
}

enum Use : ubyte {
    landing,
    grove,
    garden,
    pond,
    cottage,
    lodge,
    lookout,
    nursery,
    workshop,
    study,
}

enum Use[7] BUILT_USES = [Use.cottage, Use.cottage, Use.lodge, Use.lookout, Use.nursery, Use.workshop, Use.study];
enum Use[5] SMALL_USES = [Use.grove, Use.grove, Use.garden, Use.garden, Use.pond];

struct Islet {
    Found found;
    Use use;
    int top;
    double radius = 0;
    ulong hash;

    bool isThere()() const {
        return found == Found.some;
    }

    double deep() const {
        return UNDER_SHARE * radius;
    }
}

bool isBuilt()(Use use) {
    final switch (use) {
        case Use.landing:
        case Use.grove:
        case Use.garden:
        case Use.pond:
            return false;
        case Use.cottage:
        case Use.lodge:
        case Use.lookout:
        case Use.nursery:
        case Use.workshop:
        case Use.study:
            return true;
    }
}

int swung()(ulong hash, int swing) {
    return cast(int)(mixed(hash, HEIGHT_SALT) % (2 * swing + 1)) - swing;
}

Islet deckIslet()(ulong vertex) {
    return Islet(Found.some, Use.landing, cast(int)(mixed(vertex, HEIGHT_SALT) % DECK_HEIGHTS), DECK_RADIUS, vertex);
}

Islet vertexIslet()(ulong vertex, ref const Islet deck) {
    Islet made = Islet(Found.some, Use.grove, deck.top + swung(vertex, VERTEX_SWING), between(vertex, RADIUS_SALT, LEAST_VERTEX_RADIUS, MOST_VERTEX_RADIUS), vertex);
    if (made.radius > BUILT_RADIUS) {
        made.use = BUILT_USES[mixed(vertex, USE_SALT) % BUILT_USES.length];
    } else {
        made.use = SMALL_USES[mixed(vertex, USE_SALT) % SMALL_USES.length];
    }
    return made;
}

Islet faceIslet()(ulong face, ref const Islet deck, ref const Tuning tuning) {
    if (!(roll(face, ISLET_SALT) < tuning.faceOdds)) {
        return Islet.init;
    } else {
        return Islet(Found.some, SMALL_USES[mixed(face, USE_SALT) % SMALL_USES.length], deck.top + swung(face, FACE_SWING), between(face, RADIUS_SALT, LEAST_FACE_RADIUS, MOST_FACE_RADIUS), face);
    }
}

bool isBearing()(int segment, uint way) {
    return floorMod(segment + cast(int) way, 2) == 0;
}

int firstTier()(Growth growth, double edge) {
    return segmentAbove(growth, edge) + FIRST_TIER;
}

int lastTier()(Growth growth, double edge) {
    int last = firstTier(growth, edge) + MOST_TIERS - 1;
    if (isEnding(growth)) {
        return lowerOf(last, endSegment(growth, edge));
    } else {
        return last;
    }
}

bool isTier()(Growth growth, int segment, double edge) {
    return segment >= firstTier(growth, edge) && segment <= lastTier(growth, edge);
}

double cellOf(Turtle at) {
    return at.edgeLength() / at.edgeCells();
}

double heightOf(Turtle at, int z) {
    int cells = at.edgeCells();
    int level = floorDiv(z, cells);
    int local = floorMod(z, cells);
    double cell = cellOf(at);
    if (local <= cells / 2) {
        return level * cells + atanh(at.gridKlein(local)) / cell;
    } else {
        return (level + 1) * cells - atanh(at.gridKlein(cells - local)) / cell;
    }
}

double stretchAt(double height, double cell) {
    return cosh(height * cell);
}

Drawing middleOf(Turtle corner) {
    return corner.openPen().turn(HALF_CORNER, 0).forward(acosh(1 / tan(PI / FACE_CORNERS)) / cellOf(corner));
}

Drawing faceSeat(Turtle corner, ref const Islet islet) {
    return middleOf(corner).turn(between(islet.hash, TURN_SALT, 0, FULL_TURN), 0).forward(between(islet.hash, ASIDE_SALT, 0, FACE_ASIDE));
}

Drawing raised(Drawing seat, double height) {
    return seat.turn(0, QUARTER_TURN).forward(height);
}

struct Joint {
    Drawing seat;
    double height = 0;
    double girth = 0;
}

Joint trunkJoint(Turtle corner, ref const Islet deck) {
    return Joint(corner.openPen(), heightOf(corner, deck.top) - TRUNK_JOINT_UNDER, GIRTH_AT_TRUNK);
}

Joint isletJoint(Turtle corner, Drawing seat, ref const Islet islet) {
    return Joint(seat, heightOf(corner, islet.top) - islet.deep(), GIRTH_AT_ISLET);
}
