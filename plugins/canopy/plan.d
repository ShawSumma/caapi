module plugins.canopy.plan;

import core.stdc.math : acosh, atanh, cosh, exp, tan;
import contract.binding : List;
import contract.material : Material;
import contract.site : SitePart;
import contract.tags : KindTag, kindNamed;
import contract.trees : GreatTree;
import plugins.turtle.turtle : Drawing, FACE_CORNERS, FULL_TURN, Found, PI, QUARTER_TURN, Turtle, aroundCorner, between, floorDiv, floorMod, mixed, unitOf;

enum KindTag TRUNK_TAG = kindNamed("canopy:trunk");
enum int LANDING_TOP = 24;
enum double LANDING_RADIUS = 11;
enum double PLATEAU_SHARE = 0.8;
enum double LEAST_VERTEX_RADIUS = 7;
enum double MOST_VERTEX_RADIUS = 13;
enum double LEAST_FACE_RADIUS = 6;
enum double MOST_FACE_RADIUS = 12;
enum double BUILT_RADIUS = 9.5;
enum int VERTEX_LOWEST = 22;
enum int VERTEX_HEIGHTS = 7;
enum int FACE_LOWEST = 20;
enum int FACE_HEIGHTS = 12;
enum double FACE_ASIDE = 5;
enum double UNDER_SHARE = 0.75;
enum double HALF_CORNER = 45;
enum double GIRTH_AT_FOOT = 5.5;
enum double GIRTH_FAR = 1.3;
enum double GIRTH_FADES = 1.7;
enum double FOOT_JOINT = -15;
enum double BARE_JOINT_LOW = 8;
enum double BARE_JOINT_HIGH = 17;
enum double NEARER_SLACK = 1;
enum ulong ISLET_SALT = 0x49534C4E;
enum ulong RADIUS_SALT = 0x52414449;
enum ulong HEIGHT_SALT = 0x48454947;
enum ulong USE_SALT = 0x5553_4531;
enum ulong ASIDE_SALT = 0x4153_4944;
enum ulong TURN_SALT = 0x5455_524E;
enum ulong JOINT_SALT = 0x4A4F_494E;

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
    GreatTree trunk;
    GreatTree crown;
}

struct Tuning {
    double vertexOdds;
    double faceOdds;
    double wayOdds;
    double edgeWayOdds;
    double riserShare;
}

struct Canopy {
    Materials materials;
    Tuning tuning;
}

struct Root {
    ulong vertex;
    const(Canopy)* canopy;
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

enum Bearing : ubyte {
    free,
    root,
    riser,
}

bool isBuilt(Use use) {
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

Islet landing()(ulong vertex) {
    return Islet(Found.some, Use.landing, LANDING_TOP, LANDING_RADIUS, vertex);
}

Islet vertexIslet()(ulong vertex, Bearing bearing, ref const Tuning tuning) {
    if (bearing != Bearing.free) {
        return landing(vertex);
    } else if (!(unitOf(vertex, ISLET_SALT) < tuning.vertexOdds)) {
        return Islet.init;
    } else {
        Islet made = Islet(Found.some, Use.grove, VERTEX_LOWEST + cast(int)(mixed(vertex, HEIGHT_SALT) % VERTEX_HEIGHTS), between(vertex, RADIUS_SALT, LEAST_VERTEX_RADIUS, MOST_VERTEX_RADIUS), vertex);
        if (made.radius > BUILT_RADIUS) {
            made.use = BUILT_USES[mixed(vertex, USE_SALT) % BUILT_USES.length];
        } else {
            made.use = SMALL_USES[mixed(vertex, USE_SALT) % SMALL_USES.length];
        }
        return made;
    }
}

Islet faceIslet()(ulong face, ref const Tuning tuning) {
    if (!(unitOf(face, ISLET_SALT) < tuning.faceOdds)) {
        return Islet.init;
    } else {
        return Islet(Found.some, SMALL_USES[mixed(face, USE_SALT) % SMALL_USES.length], FACE_LOWEST + cast(int)(mixed(face, HEIGHT_SALT) % FACE_HEIGHTS), between(face, RADIUS_SALT, LEAST_FACE_RADIUS, MOST_FACE_RADIUS), face);
    }
}

Bearing bearingOf(Turtle corner, ulong vertex, ref const Root root) {
    if (vertex == root.vertex) {
        return Bearing.root;
    } else {
        KindTag rising = corner.probeRising();
        if (rising.exists && rising != TRUNK_TAG) {
            return Bearing.riser;
        } else {
            return Bearing.free;
        }
    }
}

Islet isletAt(Turtle corner, ref const Root root) {
    ulong vertex = corner.probeHash(SitePart.vertex);
    return vertexIslet(vertex, bearingOf(corner, vertex, root), root.canopy.tuning);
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
    return seat.lift(QUARTER_TURN).forward(height);
}

struct Joint {
    Drawing seat;
    double height = 0;
    double girth = 0;
    double away = 0;
}

double girthAway(double cells, int edge) {
    return GIRTH_FAR + (GIRTH_AT_FOOT - GIRTH_FAR) * exp(-cells / edge / GIRTH_FADES);
}

double jointHeight(Turtle at, ref const Islet islet, ulong hash) {
    if (islet.isThere()) {
        return heightOf(at, islet.top) - islet.deep();
    } else {
        return between(hash, JOINT_SALT, BARE_JOINT_LOW, BARE_JOINT_HIGH);
    }
}

Joint vertexJoint(Turtle corner, ref const Islet islet, ref const Root root) {
    ulong vertex = corner.probeHash(SitePart.vertex);
    Joint made;
    made.seat = corner.openPen();
    made.away = made.seat.fromFoot();
    made.girth = girthAway(made.away, corner.edgeCells());
    if (vertex == root.vertex) {
        made.height = FOOT_JOINT;
    } else {
        made.height = jointHeight(corner, islet, vertex);
    }
    return made;
}

bool isNearer(double away, ulong hash, double other, ulong otherHash) {
    if (other - away > NEARER_SLACK) {
        return true;
    } else if (away - other > NEARER_SLACK) {
        return false;
    } else {
        return hash < otherHash;
    }
}

ulong parentOf(Turtle corner) {
    ulong best = 0;
    double least = double.infinity;
    foreach (way; aroundCorner(corner)) {
        Turtle next = way.forward(1);
        ulong hash = next.probeHash(SitePart.vertex);
        double away = next.openPen().fromFoot();
        if (isNearer(away, hash, least, best)) {
            best = hash;
            least = away;
        }
    }
    return best;
}

uint nearestCorner(ref const Joint[FACE_CORNERS] joints, ref const ulong[FACE_CORNERS] vertices) {
    uint best = 0;
    foreach (index; 1 .. FACE_CORNERS) {
        if (isNearer(joints[index].away, vertices[index], joints[best].away, vertices[best])) {
            best = index;
        }
    }
    return best;
}
