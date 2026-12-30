module plugins.lattice.weave;

import core.stdc.math : fabs;
import base.list : List;
import common.material : Material;
import common.worldgen.site : SitePart, Span;
import common.worldgen.tags : RoomTag;
import plugins.lattice.regions : Memo, Nearest, REGION_REACH, fadedShare, kindIndexOf, nearestOf, richnessOf, shareFrom;
import plugins.lattice.storeys : WaySettings;
import plugins.turtle.turtle : Axis, Found, Lie, QUARTER_TURN, Turtle, backOf, isWellEdge, isWellVertex, lieOf, lowerOf, mixed, riseOf, roll, steeperAxisOf, verticalOf;

enum int MOST_FLIGHT_EDGES = 8;
enum double MOST_STAIR_TILT = 15;
enum ulong STAIR_SALT = 0x6B43A9B5;
enum ulong WEAVE_SALT = 0x57454156;
enum ulong BROKEN_SALT = 0x42524B4E;
enum ulong DOUBLED_SALT = 0x44424C44;
enum ulong KEEP_SALT = 0x4B454550;
enum size_t MOST_REGION_WEAVES = 4;
enum size_t MOST_REGIONS = 16;
enum double HANG_CLEAR = 4;
enum size_t MOST_FLOORS = 16;
enum size_t MOST_TUFTS = 8;
enum int WELL = 4;
enum ulong STRAND_FRUIT_SALT = 0x53544652;
enum int LEAST_STRAND = 4;
enum int MOST_STRAND = 14;
enum double FRUIT_SHARE = 0.25;

enum Stair : ubyte {
    none,
    flights,
    well,
}

struct Weave {
    int beam = 1;
    double keep = 1;
    double broken = 0;
    double doubled = 0;
    double platformOdds = 0.12;
    double stairOdds = 0.2;
}

struct Materials {
    Material pole;
    Material girder;
    Material joint;
    Material step;
    Material lantern;
    Material leaves;
    Material hut;
    Material roof;
    List!(Material, MOST_FLOORS) floors;
    Material island;
    Material turf;
    Material soil;
    Material bridge;
    Material boulder;
    List!(Material, MOST_FLOORS) dusts;
    Material growth;
    Material manyhead;
    Material manyheadBud;
    Material vine;
    Material fruit;
    Material tie;
    Material wayLamp;
    Material ring;
    Material bead;
    Material limb;
    Material star;
    Material beacon;
    Material mazePath;
    Material hedge;
    Material root;
}

struct Region {
    double weight = 1;
    List!(Weave, MOST_REGION_WEAVES) weaves;
    double lanternOdds = 0;
    double treeOdds = 0;
    double hutOdds = 0;
    double strandOdds = 0;
    double ringOdds = 0;
    double beadOdds = 0;
    double islandOdds = 0;
    double limbOdds = 0;
    double longLimbOdds = 0;
    double boulderOdds = 0;
    double growthOdds = 0;
    double manyheadOdds = 0;
    double clusterOdds = 0;
    double starOdds = 0;
    double twinOdds = 0;
    Material star;
    double poleOdds = 0;
    RoomTag area;
    Material wayFloor;
    double wayWidth = 5;
    double wayLanding = 5;
    Material wayTurf;
    Material waySoil;
    Material wayRock;
    List!(Material, MOST_TUFTS) wayTufts;
    Material wayGlow;
    Material wayHang;
    Material wayBloom;
}

struct Regions {
    List!(Region, MOST_REGIONS) kinds;
    Region between;
    Region world;
}

struct Tuning {
    double loadRadius = 4.023;
    double seedOdds = 0.004;
    double growthCover = 0.5;
    double mazeLoopOdds = 0.06;
    uint regionCore = 2;
    double regionFade = 0.15;
    double crustPatchOdds = 0.35;
    double crustStrandOdds = 0.06;
    double crustFruitOdds = 0.5;
}

struct Lattice {
    Materials materials;
    Regions regions;
    Tuning tuning;
    WaySettings wayRules;
}

struct Root {
    ulong vertex;
    const(Lattice)* lattice;
}

enum Weaving : ubyte {
    single,
    regional,
}

struct Rule {
    Root root;
    Weaving weaving;
    double abyss = 0;
    double drop = 0;
    Memo* memo;
    ulong ground;

    ref const(Lattice) lattice() const return {
        return *root.lattice;
    }
}

double heightIn(Turtle at, ref const Rule rule) {
    return at.openPen().height() + rule.drop * at.edgeCells();
}

Lie lifted(Lie lie, ref const Rule rule, int cells) {
    double drop = rule.drop * cells;
    return Lie(lie.near + drop, lie.far + drop);
}

Lie lieIn(Turtle edge, ref const Rule rule) {
    return lifted(lieOf(edge), rule, edge.edgeCells());
}

struct Place {
    ulong seed;
    const(Region)* kind;
    double share = 1;
    Found seeded;
}

struct Shared {
    Place place;
    double share = 1;
    Found found;
}

struct Sides {
    Place[2] ends;
    Shared along;
}

struct Woven {
    const(Weave)* weave;
    double share = 1;
    Found found;
}

void besideEach(alias visit)(Turtle at) {
    Turtle across = at.right();
    Turtle side = at.pitchUp();
    Turtle[6] ways = [at.forward(1), at.forward(-1), across.forward(1), across.forward(-1), side.forward(1), side.forward(-1)];
    foreach (way; ways) {
        visit(way, way.probeHash(SitePart.vertex));
    }
}

double shareAt(uint distance, ref const Tuning tuning) {
    return fadedShare(distance, tuning.regionCore, tuning.regionFade);
}

double wayShareAt(Turtle vertex, ref Rule rule) {
    final switch (rule.weaving) {
        case Weaving.single:
            return 1;
        case Weaving.regional:
            const(Tuning)* tuning = &rule.lattice.tuning;
            Nearest nearest = nearestOf!besideEach(*rule.memo, vertex, vertex.probeHash(SitePart.vertex), REGION_REACH, tuning.seedOdds);
            return richnessOf(nearest, rule.lattice.wayRules.wayLeast) * shareFrom(nearest, tuning.regionCore, rule.lattice.wayRules.wayFade);
    }
}

double leastWayShareOf(ref const Rule rule) {
    return rule.lattice.wayRules.wayLeast * fadedShare(REGION_REACH + 1, rule.lattice.tuning.regionCore, rule.lattice.wayRules.wayFade);
}

Place placeOf(Turtle vertex, ulong hash, ref Rule rule) {
    const(Lattice)* lattice = rule.root.lattice;
    Nearest nearest = nearestOf!besideEach(*rule.memo, vertex, hash, REGION_REACH, lattice.tuning.seedOdds);
    if (nearest.found == Found.some) {
        return Place(nearest.seed, &lattice.regions.kinds.items[kindIndexOf(nearest.seed, lattice.regions.kinds.slice())], shareAt(nearest.distance, lattice.tuning), Found.some);
    } else {
        return Place(0, &lattice.regions.between, 1, Found.none);
    }
}

Place placeWith(Turtle vertex, ulong hash, ref Rule rule) {
    final switch (rule.weaving) {
        case Weaving.single:
            return Place(0, &rule.lattice.regions.world, 1, Found.none);
        case Weaving.regional:
            return placeOf(vertex, hash, rule);
    }
}

Place placeAt(Turtle vertex, ref Rule rule) {
    final switch (rule.weaving) {
        case Weaving.single:
            return Place(0, &rule.lattice.regions.world, 1, Found.none);
        case Weaving.regional:
            return placeOf(vertex, vertex.probeHash(SitePart.vertex), rule);
    }
}

bool isSamePlace(Place first, Place second) {
    return first.seeded == second.seeded && first.seed == second.seed;
}

Shared sharedOf(Place near, Place far) {
    if (isSamePlace(near, far)) {
        return Shared(near, lowerOf(near.share, far.share), Found.some);
    } else {
        return Shared.init;
    }
}

Sides sidesOf(Turtle start, ref Rule rule) {
    Place near = placeAt(start, rule);
    Place far = placeAt(start.forward(1), rule);
    return Sides([near, far], sharedOf(near, far));
}

Woven wovenAt(Place place) {
    if (place.kind.weaves.count == 0) {
        return Woven.init;
    } else {
        return Woven(&place.kind.weaves.items[mixed(place.seed, WEAVE_SALT) % place.kind.weaves.count], place.share, Found.some);
    }
}

Woven wovenAlong(Shared along) {
    Woven woven = Woven.init;
    if (along.found == Found.some) {
        woven = wovenAt(along.place);
        woven.share = along.share;
    }
    return woven;
}

Woven wovenOf(Turtle edge, ref Rule rule) {
    return wovenAlong(sharedOf(placeAt(edge, rule), placeAt(edge.forward(1), rule)));
}

bool isStair(ulong edge, ref const Weave weave) {
    return roll(edge, STAIR_SALT) < weave.stairOdds;
}

bool isUpright(Turtle edge) {
    return fabs(riseOf(edge, Axis.z)) >= QUARTER_TURN - MOST_STAIR_TILT && fabs(riseOf(edge.forward(1), Axis.z)) >= QUARTER_TURN - MOST_STAIR_TILT;
}

bool isClimbedEdge(Turtle edge, ref const Weave weave) {
    return isStair(edge.probeHash(SitePart.edge), weave) && isUpright(edge);
}

bool isClimbedAs(Turtle edge, ref Rule rule, ref const Weave weave) {
    if (!isClimbedEdge(edge, weave)) {
        return false;
    } else {
        Woven woven = wovenOf(edge, rule);
        return woven.found == Found.some && woven.weave is &weave && isKept(edge, woven);
    }
}

Turtle upwardOf(Turtle start) {
    if (riseOf(start, Axis.z) > 0) {
        return start;
    } else {
        return backOf(start);
    }
}

struct Strut {
    Span length;
    Material material;
    Axis axis;
    Found doubled;
    Stair stair;
}

Axis axisOf(Turtle start) {
    Axis vertical = verticalOf(start);
    if (vertical == Axis.z && verticalOf(start.forward(1)) == Axis.z) {
        return Axis.z;
    } else if (vertical == Axis.z) {
        return steeperAxisOf(start);
    } else {
        return vertical;
    }
}

bool isFooted(Turtle start, ref const Weave weave, ref Rule rule) {
    Turtle up = upwardOf(start);
    int below = 1;
    while (below <= MOST_FLIGHT_EDGES && isClimbedAs(up.forward(-below), rule, weave)) {
        below += 1;
    }
    return below <= MOST_FLIGHT_EDGES;
}

bool isFlightEdge(Turtle start, ref const Weave weave, ref Rule rule) {
    return isUpright(start) && isFooted(start, weave, rule) && !isWellVertex(start) && !isWellVertex(start.forward(1));
}

Strut strutOf(Turtle start, ref const Weave weave, ref Rule rule, Axis vertical, int length) {
    Strut strut = Strut(Span(1, length - 2), rule.lattice.materials.girder, vertical, Found.none, Stair.none);
    if (vertical == Axis.z) {
        strut.material = rule.lattice.materials.pole;
    }
    if (vertical == Axis.z && isWellEdge(start)) {
        strut.stair = Stair.well;
    } else {
        ulong hash = start.probeHash(SitePart.edge);
        if (roll(hash, BROKEN_SALT) < weave.broken) {
            strut.length = Span(1, length / 2);
        }
        if (vertical == Axis.z && isStair(hash, weave) && isFlightEdge(start, weave, rule)) {
            strut.stair = Stair.flights;
        }
        if (strut.stair == Stair.none && roll(hash, DOUBLED_SALT) < weave.doubled) {
            strut.doubled = Found.some;
        }
    }
    return strut;
}

bool isKept(Turtle start, ref const Woven woven) {
    double keep = woven.weave.keep * woven.share;
    return keep >= 1 || roll(start.probeHash(SitePart.edge), KEEP_SALT) < keep;
}

bool isFruitAt(ulong strand, int below, int length) {
    return below == length - 1 || roll(mixed(strand, STRAND_FRUIT_SALT + below), STRAND_FRUIT_SALT) < FRUIT_SHARE;
}

bool probeOpen(Turtle end, double height) {
    if (!(height < -HANG_CLEAR)) {
        return false;
    } else {
        return height < -(end.probeCrust() * end.edgeCells() + HANG_CLEAR);
    }
}

bool isHung(Turtle start, Lie lie, double abyss) {
    double bottom = -abyss * start.edgeCells();
    bool open = probeOpen(start, lie.near);
    if (!open) {
        open = probeOpen(start.forward(1), lie.far);
    }
    return open && (lie.near > bottom || lie.far > bottom);
}
