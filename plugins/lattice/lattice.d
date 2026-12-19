module plugins.lattice.lattice;

import core.stdc.math : fabs, sqrt;
import plugins.api.api : Api, Box, KindTag, Material, Rhythm, Risen, RoomTag, Site, SitePart, Span, tagNamed;
import plugins.api.binding : List, Named, bound, settingsOf;
import plugins.api.content : Content;
import plugins.lattice.boulders : backOf, boulderLamps, boulders, isBoulderAt, isInBoulder;
import plugins.lattice.crust : crustLamps, crustStrands;
import plugins.lattice.regions : Memo, Nearest, REGION_REACH, kindIndexOf, nearestOf;
import plugins.lattice.storeys : WaySettings;
import plugins.lattice.ways : emitWays, layWays;
import plugins.turtle.turtle : Along, Axis, EVERY_HEIGHT, FACE_CORNERS, Flight, Found, Lie, QUARTER_TURN, Tread, Turtle, along, boxAcross, boxOf, cornersOf, downOf, flightAt, floorMod, higherOf, isWellEdge, isWellVertex, lieOf, lowerOf, mixed, near, riseOf, roll, treadAround, upOf, upright, verticalOf, wound;

enum int BEAM = 1;
enum int PLATFORM = 6;
enum int ROOT_PLATFORM = 10;
enum int POLE_RING = 3;
enum int POLE_TREADS = 4 * 2;
enum int MOST_FLIGHT_EDGES = 8;
enum double MOST_STAIR_TILT = 15;
enum ulong PLATFORM_SALT = 0x2F4A7C15;
enum ulong STAIR_SALT = 0x6B43A9B5;
enum ulong DECOR_SALT = 0x5BE0CD19;
enum ulong FLOOR_SALT = 0x1F83D9AB;
enum ulong WEAVE_SALT = 0x57454156;
enum ulong BROKEN_SALT = 0x42524B4E;
enum ulong DOUBLED_SALT = 0x44424C44;
enum ulong KEEP_SALT = 0x4B454550;
enum ulong ISLAND_SALT = 0x49534C44;
enum ulong LIMB_SALT = 0x4C494D42;
enum ulong LONG_LIMB_SALT = 0x4C4F4E47;
enum ulong POLE_SALT = 0x504F4C45;
enum int LIMB_STEPS = 4;
enum int LONG_LIMB = 3;
enum int LEAST_LIMB = 2;
enum int POLE_BEAM = 2;
enum int DOUBLE_GAP = 2;
enum int ISLAND_RADIUS = 9;
enum int ISLAND_DEPTH = 7;
enum int ISLAND_SOIL = 3;
enum int ISLAND_TRUNK = 5;
enum int BRIDGE_HALF = 1;
enum size_t MOST_REGION_WEAVES = 4;
enum size_t MOST_REGIONS = 16;
enum double HANG_CLEAR = 4;
enum string LOOK = "lattice:look";
enum size_t MOST_FLOORS = 16;
enum Span HUT = Span(-5, 4);
enum Span HUT_DOOR = Span(-1, 0);
enum int COLLAR = 4;
enum int WELL = 4;
enum int LANDING = 8;
enum ulong STAR_SALT = 0x53544152;
enum ulong STAR_ACROSS_SALT = 0x53544158;
enum ulong STAR_SIDE_SALT = 0x53544159;
enum ulong STAR_HEIGHT_SALT = 0x5354415A;
enum ulong TWIN_SALT = 0x5457494E;
enum ulong SUPPORT_SALT = 0x53555050;
enum ulong CLIMB_SALT = 0x434C494D;
enum int WALK_HALF = 2;
enum int RAFTER_EVERY = 6;
enum ulong SHELF_SALT = 0x53484C46;
enum ulong SHELF_LAYER_SALT = 0x53484C59;
enum ulong DECK_SALT = 0x4445434B;
enum ulong LAMP_SALT = 0x4C414D50;
enum ulong ASTEROID_SALT = 0x41535452;
enum ulong ASTEROID_SIZE_SALT = 0x4153535A;
enum ulong ASTEROID_ROCK_SALT = 0x4153524B;
immutable ulong[2] BOOK_SALTS = [0x424F4F4B, 0x424F4F32];
enum uint MAZE_TAG = tagNamed("lattice:maze");
enum uint NO_AREA = tagNamed("");
enum uint WAYS_AREA = tagNamed("lattice:ways-area");
enum ulong WALK_SALT = 0x57414C4B;
enum ulong SPOKE_SALT = 0x53504F4B;
immutable ulong[6] MAZE_STAR_SALTS = [0x4D535431, 0x4D535432, 0x4D535433, 0x4D535434, 0x4D535435, 0x4D535436];
immutable int[3] MAZE_STAR_SPACINGS = [5, 7, 9];
enum ulong STAR_SPACING_SALT = 0x53544153;
enum uint MAZE_WAYS = 4;
enum Span MAZE_DECK = Span(-1, -1);
enum int MAZE_RAFTER = -2;
enum int MAZE_HUB = 3;
enum int MAZE_SUPPORT_EDGES = 3;
enum int MAZE_ABYSS_EDGES = 3;
enum int MAZE_STAR_NEAREST = 12;
enum int MAZE_STAR_FARTHEST = 35;
enum int SHELF_HALF = 2;
enum int SHELF_DEPTH = 2;
enum int SHELF_EVERY = 6;
enum double ASTEROID_ABOVE = 0.7;
enum double ASTEROID_BELOW = 1.3;
enum ulong STRAND_SALT = 0x5354524E;
enum ulong STRAND_COUNT_SALT = 0x5354434E;
enum ulong STRAND_PLACE_SALT = 0x5354504C;
enum ulong STRAND_LENGTH_SALT = 0x53544C4E;
enum ulong STRAND_FRUIT_SALT = 0x53544652;
enum uint LEAST_STRANDS = 2;
enum uint MOST_STRANDS = 4;
enum int LEAST_STRAND = 4;
enum int MOST_STRAND = 14;
enum double FRUIT_SHARE = 0.25;
enum ulong RING_SALT = 0x52494E47;
enum ulong BEAD_SALT = 0x42454144;
enum int BEAD_EVERY = 4;
enum int BEAD_MARGIN = 2;

enum Footing : ubyte {
    collar,
    platform,
    stairwell,
}

enum Stair : ubyte {
    none,
    spiral,
    well,
}

enum Blocked : ubyte {
    none,
    near,
    far,
    both,
}

struct Weave {
    int beam;
    double keep;
    double broken;
    double doubled;
    double platformOdds;
    double stairOdds;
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
    Material deck;
    Material rafter;
    Material shelf;
    List!(Material, MOST_FLOORS) shelfDecks;
    List!(Material, MOST_FLOORS) books;
    List!(Material, MOST_FLOORS) rocks;
}

__gshared Materials materials;

struct Region {
    double weight;
    List!(Weave, MOST_REGION_WEAVES) weaves;
    double lanternOdds;
    double treeOdds;
    double hutOdds;
    double strandOdds;
    double ringOdds;
    double beadOdds;
    double islandOdds;
    double limbOdds;
    double longLimbOdds;
    double boulderOdds;
    double growthOdds;
    double manyheadOdds;
    double clusterOdds;
    double starOdds;
    double twinOdds;
    Material star;
    double poleOdds;
    Named area;
    Material wayFloor;
    int wayWidth;
    int wayLanding;
}

struct Regions {
    List!(Region, MOST_REGIONS) kinds;
    Region between;
    Region world;
}

__gshared Regions regions;

struct Tuning {
    double loadRadius;
    double seedOdds;
    double growthCover;
    double starOdds;
    double twinOdds;
    double mazeWalkOdds;
    double mazeSpokeOdds;
    double mazeSupportOdds;
    double mazeStarOdds;
    double shelfKeep;
    double shelfStairOdds;
    double lampOdds;
    double asteroidOdds;
    int asteroidLeast;
    int asteroidMost;
    uint regionCore;
    double regionFade;
    double crustPatchOdds;
    double crustStrandOdds;
    double crustFruitOdds;
}

struct Band {
    double top;
    double bottom;
}

__gshared Tuning tuning;
__gshared WaySettings wayRules;

Memo memo;

void resolveLattice(const(Content)* content) {
    materials = content.bound!Materials("lattice:materials");
    regions = content.bound!Regions("lattice:regions");
    tuning = content.settingsOf!Tuning("lattice");
    wayRules = content.settingsOf!WaySettings("lattice");
}

immutable Axis[3] AXES = [Axis.x, Axis.y, Axis.z];
immutable int[2] SIGNS = [1, -1];

struct Root {
    ulong vertex;
}

struct End {
    Turtle frame;
    Axis vertical;
    ulong vertex;
    int sign;
}

struct Lamp {
    Found found;
    Box box;
    Rhythm rhythm;
    Material material;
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

double shareAt(uint distance) {
    double share = 1;
    uint step = tuning.regionCore;
    while (step < distance) {
        share *= tuning.regionFade;
        step += 1;
    }
    return share;
}

Place placeOf(Turtle vertex, ulong hash) {
    Nearest nearest = nearestOf!besideEach(memo, vertex, hash, REGION_REACH, tuning.seedOdds);
    if (nearest.found == Found.some) {
        return Place(nearest.seed, &regions.kinds.items[kindIndexOf(nearest.seed, regions.kinds.slice())], shareAt(nearest.distance), Found.some);
    } else {
        return Place(0, &regions.between, 1, Found.none);
    }
}

RoomTag regionRoomAt(Turtle vertex) {
    Place place = placeOf(vertex, vertex.probeHash(SitePart.vertex));
    if (!(vertex.openPen().height() < -(vertex.probeCrust() + wayRules.brokenTop) * vertex.edgeCells())) {
        return RoomTag.of(WAYS_AREA);
    } else if (place.kind.area.tag == NO_AREA) {
        return RoomTag.init;
    } else {
        return RoomTag.of(place.kind.area.tag);
    }
}

Place placeWith(Turtle vertex, ulong hash, ref const Rule rule) {
    final switch (rule.weaving) {
        case Weaving.single:
            return Place(0, &regions.world, 1, Found.none);
        case Weaving.regional:
            return placeOf(vertex, hash);
    }
}

Place placeAt(Turtle vertex, ref const Rule rule) {
    final switch (rule.weaving) {
        case Weaving.single:
            return Place(0, &regions.world, 1, Found.none);
        case Weaving.regional:
            return placeOf(vertex, vertex.probeHash(SitePart.vertex));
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

Sides sidesOf(Turtle start, ref const Rule rule) {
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

Woven wovenOf(Turtle edge, ref const Rule rule) {
    return wovenAlong(sharedOf(placeAt(edge, rule), placeAt(edge.forward(1), rule)));
}

bool isStair(ulong edge, ref const Weave weave) {
    return roll(edge, STAIR_SALT) < weave.stairOdds;
}

bool isLaid(Turtle frame, ref const Rule rule, ref const Woven woven) {
    final switch (rule.weaving) {
        case Weaving.single:
            return isKept(frame, woven);
        case Weaving.regional:
            return isKept(frame, woven) && isHung(frame, lieIn(frame, rule), rule.abyss) && blockedOf(frame, rule) == Blocked.none;
    }
}

Blocked blockedOf(Turtle start, ref const Rule rule) {
    bool near = isBoulderAt(start, rule);
    bool far = isBoulderAt(backOf(start), rule);
    if (!near && !far) {
        return Blocked.none;
    } else if (!far) {
        return Blocked.near;
    } else if (!near) {
        return Blocked.far;
    } else {
        return Blocked.both;
    }
}

bool isStairEdge(Turtle frame, ref const Rule rule) {
    Woven woven = wovenOf(frame, rule);
    return woven.found == Found.some && isClimbedEdge(frame, *woven.weave) && isLaid(frame, rule, woven) && strutOf(frame, *woven.weave, rule, axisOf(frame), frame.edgeCells()).stair == Stair.spiral;
}

bool isUpright(Turtle edge) {
    return fabs(riseOf(edge, Axis.z)) >= QUARTER_TURN - MOST_STAIR_TILT && fabs(riseOf(edge.forward(1), Axis.z)) >= QUARTER_TURN - MOST_STAIR_TILT;
}

bool isClimbedEdge(Turtle edge, ref const Weave weave) {
    return isStair(edge.probeHash(SitePart.edge), weave) && isUpright(edge);
}

bool isClimbedAs(Turtle edge, ref const Rule rule, ref const Weave weave) {
    if (!isClimbedEdge(edge, weave)) {
        return false;
    } else {
        Woven woven = wovenOf(edge, rule);
        return woven.found == Found.some && woven.weave is &weave && isKept(edge, woven);
    }
}

bool probeStairwell(ref const End end, ref const Rule rule) {
    bool climbed = isStairEdge(along(end.frame, end.vertical, 1), rule);
    if (!climbed) {
        climbed = isStairEdge(along(end.frame, end.vertical, -1), rule);
    }
    return climbed;
}

Footing footingOf(ref const End end, ref const Rule rule, ref const Woven woven) {
    if (isWellVertex(end.frame) || probeStairwell(end, rule)) {
        return Footing.stairwell;
    } else if (end.vertex == rule.root.vertex || roll(end.vertex, PLATFORM_SALT) < woven.weave.platformOdds * woven.share) {
        return Footing.platform;
    } else {
        return Footing.collar;
    }
}

bool probeUpward(ref const End end) {
    double rise = riseOf(end.frame, Axis.z);
    return rise * end.sign > 0;
}

Axis acrossOf(Axis vertical) {
    if (vertical == Axis.x) {
        return Axis.y;
    } else {
        return Axis.x;
    }
}

ulong lineHash(Turtle frame, Axis axis) {
    return lowerOf(along(frame, axis, 1).probeHash(SitePart.edge), along(frame, axis, -1).probeHash(SitePart.edge));
}

bool probeDesignated(ref const End end) {
    ulong own = lineHash(end.frame, Axis.z);
    ulong across = lineHash(end.frame, acrossOf(end.vertical));
    return own < across;
}

int reachOf(ref const End end, ref const Root root, Footing footing) {
    if (end.vertex == root.vertex) {
        return ROOT_PLATFORM;
    } else {
        final switch (footing) {
            case Footing.collar:
                return COLLAR;
            case Footing.platform:
                return PLATFORM;
            case Footing.stairwell:
                return LANDING;
        }
    }
}

void slab(ref const End end, Material floor, Span wide, Span length) {
    Span thin = Span(-BEAM, BEAM - 1);
    if (end.vertical == Axis.y) {
        end.frame.fill(floor, boxOf(wide, thin, length));
    } else {
        end.frame.fill(floor, boxOf(thin, wide, length));
    }
}

void platform(ref const End end, ref const Root root, Footing footing) {
    int reach = reachOf(end, root, footing);
    Material floor = materials.floors.items[cast(size_t)(roll(end.vertex, FLOOR_SALT) * materials.floors.count)];
    final switch (footing) {
        case Footing.collar:
        case Footing.platform:
            slab(end, floor, Span(-reach, reach - 1), near(end.sign, 0, reach - 1));
            break;
        case Footing.stairwell:
            slab(end, floor, Span(-reach, -WELL - 1), near(end.sign, 0, reach - 1));
            slab(end, floor, Span(WELL, reach - 1), near(end.sign, 0, reach - 1));
            slab(end, floor, Span(-WELL, WELL - 1), near(end.sign, WELL, reach - 1));
            break;
    }
}

enum Decor : ubyte {
    none,
    lantern,
    tree,
    hut,
}

Decor decorOf(ulong vertex, ref const Region kind) {
    double choice = roll(vertex, DECOR_SALT);
    if (choice < kind.lanternOdds) {
        return Decor.lantern;
    } else if (choice < kind.lanternOdds + kind.treeOdds) {
        return Decor.tree;
    } else if (choice < kind.lanternOdds + kind.treeOdds + kind.hutOdds) {
        return Decor.hut;
    } else {
        return Decor.none;
    }
}

Box lanternBox(int sign) {
    return boxOf(Span(-2, 1), Span(-2, 1), near(sign, 3, 4));
}

void decorate(ref const End end, ref const Region kind) {
    Turtle frame = end.frame;
    int sign = end.sign;
    final switch (decorOf(end.vertex, kind)) {
        case Decor.lantern:
            frame.paint(materials.lantern, lanternBox(sign));
            break;
        case Decor.tree:
            frame.fill(materials.leaves, boxOf(Span(-4, 3), Span(-4, 3), near(sign, 5, 8)));
            frame.fill(materials.leaves, boxOf(Span(-2, 1), Span(-2, 1), near(sign, 9, 10)));
            break;
        case Decor.hut:
            Span walls = near(sign, 1, 5);
            Span inside = Span(HUT.low + 1, HUT.high - 1);
            frame.paint(materials.hut, boxOf(HUT, HUT, near(sign, 0, 0)));
            frame.paint(Material.none, boxOf(inside, inside, walls));
            frame.paint(materials.hut, boxOf(HUT, Span(HUT.low, HUT.low), walls));
            frame.paint(materials.hut, boxOf(HUT, Span(HUT.high, HUT.high), walls));
            frame.paint(materials.hut, boxOf(Span(HUT.low, HUT.low), inside, walls));
            frame.paint(materials.hut, boxOf(Span(HUT.high, HUT.high), inside, walls));
            foreach (side; [HUT.low, HUT.high]) {
                frame.paint(Material.none, boxOf(Span(side, side), HUT_DOOR, near(sign, 1, 4)));
                frame.paint(Material.none, boxOf(HUT_DOOR, Span(side, side), near(sign, 1, 4)));
            }
            frame.paint(materials.roof, boxOf(Span(HUT.low - 1, HUT.high + 1), Span(HUT.low - 1, HUT.high + 1), near(sign, 6, 6)));
            break;
        case Decor.none:
            break;
    }
}

Turtle upwardOf(Turtle start) {
    if (riseOf(start, Axis.z) > 0) {
        return start;
    } else {
        return start.forward(1).pitchUp().pitchUp();
    }
}

bool isShelfClimbed(ulong edge) {
    return roll(edge, CLIMB_SALT) < tuning.shelfStairOdds;
}

bool isShelfFlight(Turtle way) {
    return isShelfClimbed(way.probeHash(SitePart.edge));
}

void spiral(alias climbs)(Turtle start, int length, int inner, int width) {
    Turtle up = upwardOf(start);
    int below = 1;
    while (below <= MOST_FLIGHT_EDGES && climbs(up.forward(-below))) {
        below += 1;
    }
    if (below <= MOST_FLIGHT_EDGES) {
        int under = below - 1;
        Flight flight = flightAt(up.forward(-under));
        Turtle frame = flight.frame.forward(under);
        foreach (index; 0 .. POLE_TREADS) {
            Tread tread = wound(treadAround(inner, width, 1, index), flight.winding);
            frame.paint(materials.step, boxOf(tread.x, tread.y, Span(0, length - 1)), Rhythm(POLE_TREADS, floorMod(index - under * length, POLE_TREADS), 1));
        }
    }
}

End endAt(Turtle frame, int sign) {
    return End(frame, verticalOf(frame), frame.probeHash(SitePart.vertex), sign);
}

void edge(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle start = Turtle(api, site);
    Rule rule = Rule(*cast(const(Root)*) data, Weaving.single);
    Sides sides = sidesOf(start, rule);
    layHang(start, rule, sides, Blocked.none);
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
        return upOf(start);
    } else {
        return vertical;
    }
}

bool isFooted(Turtle start, ref const Weave weave, ref const Rule rule) {
    Turtle up = upwardOf(start);
    int below = 1;
    while (below <= MOST_FLIGHT_EDGES && isClimbedAs(up.forward(-below), rule, weave)) {
        below += 1;
    }
    return below <= MOST_FLIGHT_EDGES;
}

bool isSpiralEdge(Turtle start, ref const Weave weave, ref const Rule rule) {
    return isUpright(start) && isFooted(start, weave, rule) && !isWellVertex(start) && !isWellVertex(start.forward(1));
}

Strut strutOf(Turtle start, ref const Weave weave, ref const Rule rule, Axis vertical, int length) {
    Strut strut = Strut(Span(1, length - 2), materials.girder, vertical, Found.none, Stair.none);
    if (vertical == Axis.z) {
        strut.material = materials.pole;
    }
    if (vertical == Axis.z && isWellEdge(start)) {
        strut.stair = Stair.well;
    } else {
        ulong hash = start.probeHash(SitePart.edge);
        if (roll(hash, BROKEN_SALT) < weave.broken) {
            strut.length = Span(1, length / 2);
        }
        if (vertical == Axis.z && isStair(hash, weave) && isSpiralEdge(start, weave, rule)) {
            strut.stair = Stair.spiral;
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

bool isWovenSide(ref const Sides sides) {
    return wovenAt(sides.ends[0]).found == Found.some || wovenAt(sides.ends[1]).found == Found.some;
}

void hang(Turtle start, Lie lie, ref const Rule rule, ref const Sides sides) {
    if (isWovenSide(sides) && isHung(start, lie, rule.abyss)) {
        layHang(start, rule, sides, blockedOf(start, rule));
    }
}

void layHang(Turtle start, ref const Rule rule, ref const Sides sides, Blocked blocked) {
    Ends at = endsOf(start, rule, sides);
    if (at.edge.found == Found.some && isKept(start, at.edge) && blocked == Blocked.none) {
        layStrut(start, at, rule);
    }
    foreach (index; 0 .. at.ends.length) {
        if (isSlabLaid(blocked, index)) {
            platformAt(at, index, rule);
        }
    }
}

bool isSlabKept(ref const End end, ref const Woven woven) {
    return isKept(end.frame, woven) && isKept(end.frame.pitchUp().pitchUp(), woven);
}

bool isSlabAt(ref const Ends at, size_t index, ref const Rule rule) {
    End end = at.ends[index];
    return at.woven[index].found == Found.some && end.vertical != Axis.z && probeDesignated(end) && isSlabKept(end, at.woven[index]) && isOpenEnd(end, rule);
}

void platformAt(ref const Ends at, size_t index, ref const Rule rule) {
    if (isSlabAt(at, index, rule)) {
        End end = at.ends[index];
        platform(end, rule.root, at.footings[index]);
        int reach = reachOf(end, rule.root, at.footings[index]);
        double odds = at.places[index].kind.strandOdds;
        eachStrand!paintVine(end, at.hash, reach, odds);
        eachStrand!paintFruit(end, at.hash, reach, odds);
    }
}

struct Ends {
    End[2] ends;
    Place[2] places;
    Woven[2] woven;
    Footing[2] footings;
    Woven edge;
    Strut strut;
    ulong hash;
}

Ends endsOf(Turtle start, ref const Rule rule, ref const Sides sides) {
    Ends at;
    at.ends = [endAt(start, 1), endAt(start.forward(1), -1)];
    at.places = sides.ends;
    at.hash = start.probeHash(SitePart.edge);
    foreach (index; 0 .. at.ends.length) {
        at.woven[index] = wovenAt(at.places[index]);
        if (at.woven[index].found == Found.some) {
            at.footings[index] = footingOf(at.ends[index], rule, at.woven[index]);
        }
    }
    at.edge = wovenAlong(sides.along);
    if (at.edge.found == Found.some) {
        at.strut = strutOf(start, *at.edge.weave, rule, axisOf(start), start.edgeCells());
    }
    return at;
}

ulong strandSeedOf(ulong vertex, ulong edge) {
    return mixed(vertex, edge ^ STRAND_SALT);
}

bool isStranded(ulong vertex, ulong edge, double odds) {
    return roll(strandSeedOf(vertex, edge), STRAND_SALT) < odds;
}

bool isRinged(ulong edge, double odds) {
    return roll(edge, RING_SALT) < odds;
}

bool isBeaded(ulong edge, double odds) {
    return roll(edge, BEAD_SALT) < odds;
}

void eachRing(alias lay)(int half, int at) {
    Span ring = Span(-half - 1, half);
    Span inner = Span(-half, half - 1);
    Span level = Span(at, at);
    lay(materials.ring, boxOf(ring, Span(-half - 1, -half - 1), level));
    lay(materials.ring, boxOf(ring, Span(half, half), level));
    lay(materials.ring, boxOf(Span(-half - 1, -half - 1), inner, level));
    lay(materials.ring, boxOf(Span(half, half), inner, level));
}

void eachStrutLamp(alias lay)(Turtle start, ref const Strut strut, Span span, int beam, ulong edge, ref const Region kind) {
    if (strut.axis == Axis.z && strut.stair == Stair.none && isRinged(edge, kind.ringOdds)) {
        eachRing!lay(beam, (span.low + span.high) / 2);
    } else if (strut.axis != Axis.z && isBeaded(edge, kind.beadOdds)) {
        int down = 1;
        if (riseOf(start, strut.axis) > 0) {
            down = -1;
        }
        int along = span.low + BEAD_MARGIN;
        while (along <= span.high - BEAD_MARGIN) {
            lay(materials.bead, boxAcross(strut.axis, Span(-1, -1), near(down, beam, beam), Span(along, along)));
            along += BEAD_EVERY;
        }
    }
}

Box strandBox(ref const End end, int across, Span height, int along) {
    if (end.vertical == Axis.y) {
        return boxOf(Span(across, across), height, Span(along, along));
    } else {
        return boxOf(height, Span(across, across), Span(along, along));
    }
}

int downSignOf(ref const End end) {
    if (riseOf(end.frame, end.vertical) > 0) {
        return -1;
    } else {
        return 1;
    }
}

bool isFruitAt(ulong strand, int below, int length) {
    return below == length - 1 || roll(mixed(strand, STRAND_FRUIT_SALT + below), STRAND_FRUIT_SALT) < FRUIT_SHARE;
}

void eachStrand(alias lay)(ref const End end, ulong edge, int reach, double odds) {
    ulong seed = strandSeedOf(end.vertex, edge);
    if (isStranded(end.vertex, edge, odds)) {
        int down = downSignOf(end);
        uint count = LEAST_STRANDS + cast(uint)(mixed(seed, STRAND_COUNT_SALT) % (MOST_STRANDS - LEAST_STRANDS + 1));
        foreach (index; 0 .. count) {
            ulong own = mixed(seed, STRAND_PLACE_SALT + index);
            int across = -reach;
            if (own % 2 == 1) {
                across = reach - 1;
            }
            Span along = near(end.sign, 0, reach - 1);
            int at = along.low + cast(int)(mixed(own, STRAND_PLACE_SALT) % cast(ulong)(along.high - along.low + 1));
            int length = lowerOf(LEAST_STRAND + cast(int)(mixed(own, STRAND_LENGTH_SALT) % cast(ulong)(MOST_STRAND - LEAST_STRAND + 1)), end.frame.column().high + 1 - BEAM);
            lay(end, across, at, down, length, own);
        }
    }
}

void paintVine(ref const End end, int across, int along, int down, int length, ulong strand) {
    end.frame.fill(materials.vine, strandBox(end, across, near(down, BEAM, BEAM + length - 1), along));
}

void paintFruit(ref const End end, int across, int along, int down, int length, ulong strand) {
    foreach (below; 0 .. length) {
        if (isFruitAt(strand, below, length)) {
            end.frame.fill(materials.fruit, strandBox(end, across, near(down, BEAM + below, BEAM + below), along));
        }
    }
}

void emitStrand(ref const End end, int across, int along, int down, int length, ulong strand) {
    foreach (below; 0 .. length) {
        if (isFruitAt(strand, below, length)) {
            end.frame.emit(materials.fruit, strandBox(end, across, near(down, BEAM + below, BEAM + below), along));
        }
    }
}

Span strutSpanOf(ref const Ends at, int length) {
    Span span = at.strut.length;
    if (at.strut.axis != Axis.z) {
        if (at.footings[0] == Footing.stairwell) {
            span.low = higherOf(span.low, WELL);
        }
        if (at.footings[1] == Footing.stairwell) {
            span.high = lowerOf(span.high, length - 1 - WELL);
        }
    }
    return span;
}

bool isOpenEnd(ref const End end, ref const Rule rule) {
    final switch (rule.weaving) {
        case Weaving.single:
            return true;
        case Weaving.regional:
            return probeOpen(end.frame, heightIn(end.frame, rule));
    }
}

bool isDecorated(ref const Ends at, size_t index, ref const Rule rule) {
    return at.footings[index] == Footing.platform && at.strut.axis == Axis.z && at.strut.stair == Stair.none && probeUpward(at.ends[index]) && isOpenEnd(at.ends[index], rule);
}

void layStrut(Turtle start, ref const Ends at, ref const Rule rule) {
    const(Weave)* weave = at.edge.weave;
    const(Region)* kind = at.places[0].kind;
    int length = start.edgeCells();
    Span cross = Span(-weave.beam, weave.beam - 1);
    foreach (index, end; at.ends) {
        if (isDecorated(at, index, rule)) {
            decorate(end, *kind);
        }
    }
    Strut strut = at.strut;
    strut.length = strutSpanOf(at, length);
    start.fill(strut.material, boxOf(cross, cross, strut.length));
    if (strut.doubled == Found.some) {
        Span beside = Span(weave.beam + DOUBLE_GAP, 2 * weave.beam + DOUBLE_GAP - 1);
        start.fill(strut.material, boxOf(beside, cross, strut.length));
    }
    if (!isWellVertex(at.ends[0].frame)) {
        start.fill(materials.joint, boxOf(cross, cross, Span(0, 0)));
    }
    if (!isWellVertex(at.ends[1].frame)) {
        start.fill(materials.joint, boxOf(cross, cross, Span(length - 1, length - 1)));
    }
    void layLamp(Material material, Box box) {
        start.fill(material, box);
    }
    eachStrutLamp!layLamp(start, strut, strut.length, weave.beam, at.hash, *kind);
    if (strut.stair == Stair.spiral) {
        bool climbs(Turtle way) {
            return isClimbedAs(way, rule, *weave);
        }
        spiral!climbs(start, length, weave.beam, WELL - weave.beam);
    }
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

bool isSlabLaid(Blocked blocked, size_t index) {
    final switch (blocked) {
        case Blocked.none:
            return true;
        case Blocked.near:
            return index == 1;
        case Blocked.far:
            return index == 0;
        case Blocked.both:
            return false;
    }
}

bool hasLantern(ref const Sides sides, Turtle start) {
    return decorOf(start.probeHash(SitePart.vertex), *sides.ends[0].kind) == Decor.lantern || decorOf(start.forward(1).probeHash(SitePart.vertex), *sides.ends[1].kind) == Decor.lantern;
}

bool hasStrutLamp(ref const Sides sides, ulong edge) {
    return sides.along.found == Found.some && (isRinged(edge, sides.along.place.kind.ringOdds) || isBeaded(edge, sides.along.place.kind.beadOdds));
}

bool hasStrand(ref const Sides sides, Turtle start, ulong edge) {
    return isStranded(start.probeHash(SitePart.vertex), edge, sides.ends[0].kind.strandOdds) || isStranded(start.forward(1).probeHash(SitePart.vertex), edge, sides.ends[1].kind.strandOdds);
}

void emitLanterns(Turtle start, ref const Ends at, ref const Rule rule) {
    int length = start.edgeCells();
    Span strut = strutSpanOf(at, length);
    Span cross = Span(-at.edge.weave.beam, at.edge.weave.beam - 1);
    foreach (index, end; at.ends) {
        if (decorOf(end.vertex, *at.places[index].kind) == Decor.lantern && isDecorated(at, index, rule)) {
            Span along = strut;
            if (index == 1) {
                along = Span(strut.low - length, strut.high - length);
            }
            emitOutside(end.frame, materials.lantern, lanternBox(end.sign), cross, along);
        }
    }
}

void hangLamps(Turtle start, Lie lie, ref const Rule rule, ref const Sides sides) {
    ulong edge = start.probeHash(SitePart.edge);
    if (isWovenSide(sides) && (hasLantern(sides, start) || hasStrutLamp(sides, edge) || hasStrand(sides, start, edge)) && isHung(start, lie, rule.abyss)) {
        Blocked blocked = blockedOf(start, rule);
        Ends at = endsOf(start, rule, sides);
        if (at.edge.found == Found.some && isKept(start, at.edge) && blocked == Blocked.none) {
            emitLanterns(start, at, rule);
            void emitLamp(Material material, Box box) {
                start.emit(material, box);
            }
            eachStrutLamp!emitLamp(start, at.strut, strutSpanOf(at, start.edgeCells()), at.edge.weave.beam, edge, *at.places[0].kind);
        }
        foreach (index, end; at.ends) {
            if (isSlabLaid(blocked, index) && isSlabAt(at, index, rule)) {
                eachStrand!emitStrand(end, at.hash, reachOf(end, rule.root, at.footings[index]), at.places[index].kind.strandOdds);
            }
        }
    }
}

void emitSpans(Turtle frame, Material material, Span x, Span y, Span z) {
    if (x.low <= x.high && y.low <= y.high && z.low <= z.high) {
        frame.emit(material, boxOf(x, y, z));
    }
}

void emitOutside(Turtle frame, Material material, Box box, Span cross, Span along) {
    Span x = Span(box.low.x, box.high.x);
    Span y = Span(box.low.y, box.high.y);
    Span z = Span(box.low.z, box.high.z);
    Span inside = Span(higherOf(z.low, along.low), lowerOf(z.high, along.high));
    Span across = Span(higherOf(x.low, cross.low), lowerOf(x.high, cross.high));
    emitSpans(frame, material, x, y, Span(z.low, lowerOf(z.high, along.low - 1)));
    emitSpans(frame, material, x, y, Span(higherOf(z.low, along.high + 1), z.high));
    emitSpans(frame, material, Span(x.low, lowerOf(x.high, cross.low - 1)), y, inside);
    emitSpans(frame, material, Span(higherOf(x.low, cross.high + 1), x.high), y, inside);
    emitSpans(frame, material, across, Span(y.low, lowerOf(y.high, cross.low - 1)), inside);
    emitSpans(frame, material, across, Span(higherOf(y.low, cross.high + 1), y.high), inside);
}

bool isIsland(ulong vertex, Place place) {
    return roll(vertex, ISLAND_SALT) < place.kind.islandOdds * place.share;
}

int cutOf(int half) {
    return (half * 10 + 8) / 17;
}

void octagon(Turtle frame, Material material, int half, Span z) {
    if (half > 0) {
        int cut = cutOf(half);
        frame.fill(material, boxOf(Span(-half, half - 1), Span(cut - half, half - cut - 1), z));
        frame.fill(material, boxOf(Span(cut - half, half - cut - 1), Span(-half, half - 1), z));
    }
}

void island(Turtle down) {
    int top = ISLAND_TRUNK + 5;
    foreach (step; 0 .. ISLAND_DEPTH) {
        int half = ISLAND_RADIUS - (step * step * ISLAND_RADIUS) / (ISLAND_DEPTH * ISLAND_DEPTH);
        Material material = materials.island;
        if (step == 0) {
            material = materials.turf;
        } else if (step < ISLAND_SOIL) {
            material = materials.soil;
        }
        octagon(down, material, half, Span(top + step, top + step));
    }
    down.fill(materials.joint, boxOf(Span(-1, 0), Span(-1, 0), Span(top - ISLAND_TRUNK, top - 1)));
    down.fill(materials.leaves, boxOf(Span(-3, 2), Span(-3, 2), Span(top - ISLAND_TRUNK - 3, top - ISLAND_TRUNK)));
    down.fill(materials.leaves, boxOf(Span(-2, 1), Span(-2, 1), Span(top - ISLAND_TRUNK - 4, top - ISLAND_TRUNK - 4)));
}

Turtle downFrom(Turtle frame) {
    Axis up = upOf(frame);
    return along(frame, up, downOf(frame, up));
}

void drift(Turtle start, Lie lie, ref const Rule rule, ref const Sides sides) {
    double bottom = -rule.abyss * start.edgeCells();
    if ((sides.ends[0].kind.islandOdds > 0 || sides.ends[1].kind.islandOdds > 0) && probeOpen(start, lie.near) && probeOpen(start.forward(1), lie.far) && (lie.near > bottom || lie.far > bottom)) {
        ulong first = start.probeHash(SitePart.vertex);
        ulong second = start.forward(1).probeHash(SitePart.vertex);
        if (verticalOf(start) == Axis.z) {
            Turtle down = start;
            ulong top = first;
            Place place = sides.ends[0];
            if (riseOf(start, Axis.z) > 0) {
                down = start.forward(1).pitchUp().pitchUp();
                top = second;
                place = sides.ends[1];
            }
            if (isIsland(top, place) && blockedOf(start, rule) == Blocked.none) {
                island(down);
            }
        } else if (sides.along.found == Found.some && isIsland(first, sides.along.place) && isIsland(second, sides.along.place) && blockedOf(start, rule) == Blocked.none && blockedOf(downFrom(start), rule) == Blocked.none && blockedOf(downFrom(backOf(start)), rule) == Blocked.none) {
            Span walk = Span(-BRIDGE_HALF, BRIDGE_HALF - 1);
            start.fill(materials.bridge, boxOf(walk, walk, Span(ISLAND_RADIUS / 2, start.edgeCells() - ISLAND_RADIUS / 2)));
        }
    }
}

struct Neighbor {
    Turtle frame;
    ulong vertex;
}

Neighbor highestAround(Turtle frame) {
    Neighbor best = Neighbor(frame, 0);
    foreach (axis; AXES) {
        foreach (sign; SIGNS) {
            Turtle next = along(frame, axis, sign).forward(1);
            ulong vertex = next.probeHash(SitePart.vertex);
            if (vertex > best.vertex) {
                best = Neighbor(next, vertex);
            }
        }
    }
    return best;
}

int stepsToTrunk(Turtle frame, ulong vertex) {
    Turtle at = frame;
    ulong here = vertex;
    Neighbor up = highestAround(at);
    int steps = 0;
    while (steps < LIMB_STEPS && up.vertex > here) {
        at = up.frame;
        here = up.vertex;
        up = highestAround(at);
        steps += 1;
    }
    return steps;
}

struct Limb {
    int half;
    Found found;
}

bool isLongLimb(Turtle start, ref const Region kind) {
    return roll(start.probeHash(SitePart.line), LONG_LIMB_SALT) < kind.longLimbOdds;
}

Limb limbOf(Turtle start, Lie lie, ref const Rule rule, ref const Sides sides) {
    if (sides.along.found == Found.none || !(sides.along.place.kind.limbOdds > 0 || sides.along.place.kind.longLimbOdds > 0)) {
        return Limb.init;
    } else if (!probeOpenEdge(start, lie, rule.abyss) || isWellVertex(start) || isWellVertex(start.forward(1)) || blockedOf(start, rule) != Blocked.none) {
        return Limb.init;
    } else if (isLongLimb(start, *sides.along.place.kind)) {
        return Limb(LONG_LIMB, Found.some);
    } else {
        Turtle end = start.forward(1);
        ulong first = start.probeHash(SitePart.vertex);
        ulong second = end.probeHash(SitePart.vertex);
        Turtle child = start;
        ulong childVertex = first;
        ulong other = second;
        if (second < first) {
            child = end;
            childVertex = second;
            other = first;
        }
        if (roll(childVertex, LIMB_SALT) < sides.along.place.kind.limbOdds * sides.along.share && highestAround(child).vertex == other) {
            int half = LIMB_STEPS + 1 - stepsToTrunk(child, childVertex);
            if (half >= LEAST_LIMB) {
                return Limb(half, Found.some);
            } else {
                return Limb.init;
            }
        } else {
            return Limb.init;
        }
    }
}

bool isRingedLimb(Turtle start, ref const Sides sides) {
    return sides.along.found == Found.some && (isLongLimb(start, *sides.along.place.kind) || isRinged(start.probeHash(SitePart.edge), sides.along.place.kind.ringOdds));
}

void branch(Turtle start, Lie lie, ref const Rule rule, ref const Sides sides) {
    Limb limb = limbOf(start, lie, rule, sides);
    if (limb.found == Found.some) {
        int length = start.edgeCells();
        Span across = Span(-limb.half, limb.half - 1);
        start.fill(materials.limb, boxOf(across, across, Span(0, length - 1)));
        if (isRingedLimb(start, sides)) {
            void layRing(Material material, Box box) {
                start.fill(material, box);
            }
            eachRing!layRing(limb.half, length / 2);
        }
    }
}

void limbLamps(Turtle start, Lie lie, ref const Rule rule, ref const Sides sides) {
    if (isRingedLimb(start, sides)) {
        Limb limb = limbOf(start, lie, rule, sides);
        if (limb.found == Found.some) {
            void emitRing(Material material, Box box) {
                start.emit(material, box);
            }
            eachRing!emitRing(limb.half, start.edgeCells() / 2);
        }
    }
}

bool probeOpenEdge(Turtle start, Lie lie, double abyss) {
    double bottom = -abyss * start.edgeCells();
    if (!(lie.near > bottom || lie.far > bottom)) {
        return false;
    } else {
        return probeOpen(start, lie.near) && probeOpen(start.forward(1), lie.far);
    }
}

bool isPoled(Turtle start, Lie lie, ref const Rule rule, ref const Sides sides) {
    if (sides.along.found == Found.none || !(roll(start.probeHash(SitePart.line), POLE_SALT) < sides.along.place.kind.poleOdds)) {
        return false;
    } else {
        return axisOf(start) == Axis.z && probeOpenEdge(start, lie, rule.abyss) && !isWellVertex(start) && !isWellVertex(start.forward(1)) && blockedOf(start, rule) == Blocked.none;
    }
}

void eachPoleBead(alias lay)(Turtle start) {
    int length = start.edgeCells();
    int at = BEAD_MARGIN;
    uint turn = 0;
    while (at <= length - 1 - BEAD_MARGIN) {
        Span outside = Span(POLE_BEAM, POLE_BEAM);
        Span inside = Span(-POLE_BEAM - 1, -POLE_BEAM - 1);
        Span middle = Span(-1, 0);
        Span level = Span(at, at);
        Box[4] sides = [boxOf(outside, middle, level), boxOf(middle, outside, level), boxOf(inside, middle, level), boxOf(middle, inside, level)];
        lay(materials.beacon, sides[turn % sides.length]);
        turn += 1;
        at += BEAD_EVERY;
    }
}

void pole(Turtle start, Lie lie, ref const Rule rule, ref const Sides sides) {
    if (isPoled(start, lie, rule, sides)) {
        Span beam = Span(-POLE_BEAM, POLE_BEAM - 1);
        start.fill(materials.pole, boxOf(beam, beam, Span(0, start.edgeCells() - 1)));
        void layBead(Material material, Box box) {
            start.fill(material, box);
        }
        eachPoleBead!layBead(start);
    }
}

void poleLamps(Turtle start, Lie lie, ref const Rule rule, ref const Sides sides) {
    if (isPoled(start, lie, rule, sides)) {
        void emitBead(Material material, Box box) {
            start.emit(material, box);
        }
        eachPoleBead!emitBead(start);
    }
}

Lamp starOf(Turtle start, Lie lie, double abyss, double odds, double twinOdds, Material material) {
    ulong edge = start.probeHash(SitePart.edge);
    if (roll(edge, STAR_SALT) < odds && probeOpenEdge(start, lie, abyss) && !isWellEdge(start)) {
        Span column = start.column();
        ulong width = column.high - column.low + 1;
        int x = column.low + cast(int)(mixed(edge, STAR_ACROSS_SALT) % width);
        int y = column.low + cast(int)(mixed(edge, STAR_SIDE_SALT) % width);
        int z = cast(int)(mixed(edge, STAR_HEIGHT_SALT) % cast(ulong)(start.edgeCells() - 1));
        int twin = 0;
        if (roll(edge, TWIN_SALT) < twinOdds) {
            twin = 1;
        }
        return Lamp(Found.some, boxOf(Span(x, x), Span(y, y), Span(z, z + twin)), EVERY_HEIGHT, material);
    } else {
        return Lamp.init;
    }
}

Lamp regionalStarOf(Turtle start, Lie lie, ref const Rule rule, ref const Sides sides) {
    if (sides.along.found == Found.none) {
        return Lamp.init;
    } else {
        const(Region)* kind = sides.along.place.kind;
        Lamp star = starOf(start, lie, rule.abyss, kind.starOdds * sides.along.share, kind.twinOdds, kind.star);
        if (star.found == Found.some && isStarBuried(start, star.box, rule)) {
            return Lamp.init;
        } else {
            return star;
        }
    }
}

bool isStarBuried(Turtle start, Box box, ref const Rule rule) {
    return isInBoulder(start, box.low.x, box.low.y, box.low.z, rule) || isInBoulder(start, box.high.x, box.high.y, box.high.z, rule);
}

void paintStar(Turtle start, Lamp star) {
    if (star.found == Found.some) {
        start.fill(star.material, star.box, star.rhythm);
    }
}

void emitStar(Turtle start, Lamp star) {
    if (star.found == Found.some) {
        start.emit(star.material, star.box, star.rhythm);
    }
}

Rule regionalRule(double abyss) {
    return Rule(Root.init, Weaving.regional, abyss - wayRules.brokenTop, wayRules.brokenTop);
}

void regional(Turtle start, Lie placed, double abyss) {
    Rule rule = regionalRule(abyss);
    Sides sides = sidesOf(start, rule);
    Lie lie = lifted(placed, rule, start.edgeCells());
    layWays(start, rule);
    hang(start, lie, rule, sides);
    drift(start, lie, rule, sides);
    branch(start, lie, rule, sides);
    pole(start, lie, rule, sides);
    paintStar(start, regionalStarOf(start, lie, rule, sides));
    boulders(start, rule, sides);
    crustStrands(start, rule);
}

void regionalLamps(Turtle start, Lie placed, double abyss) {
    Rule rule = regionalRule(abyss);
    Sides sides = sidesOf(start, rule);
    Lie lie = lifted(placed, rule, start.edgeCells());
    hangLamps(start, lie, rule, sides);
    limbLamps(start, lie, rule, sides);
    poleLamps(start, lie, rule, sides);
    emitStar(start, regionalStarOf(start, lie, rule, sides));
    boulderLamps(start, rule, sides);
    crustLamps(start, rule);
    emitWays(start, rule);
}

bool isWalked(ulong edge) {
    return roll(edge, WALK_SALT) < tuning.mazeWalkOdds;
}

bool isSpoke(ulong edge) {
    return roll(edge, SPOKE_SALT) < tuning.mazeSpokeOdds;
}

Turtle[MAZE_WAYS] waysAt(Turtle corner) {
    return [corner, corner.right(), corner.right().right(), corner.left()];
}

bool probeSupport(Turtle corner) {
    if (!(roll(corner.probeHash(SitePart.vertex), SUPPORT_SALT) < tuning.mazeSupportOdds)) {
        return false;
    } else {
        Turtle[MAZE_WAYS] ways = waysAt(corner);
        uint index = 0;
        while (index < MAZE_WAYS && !isWalked(ways[index].probeHash(SitePart.edge))) {
            index += 1;
        }
        return index < MAZE_WAYS;
    }
}

void deck(Turtle quarter, Box area) {
    quarter.fill(materials.deck, area);
}

void rafters(Turtle quarter, Along along) {
    int far = quarter.column().high;
    Span walk = Span(0, WALK_HALF - 1);
    Span under = Span(MAZE_RAFTER, MAZE_RAFTER);
    int at = 0;
    while (at <= far) {
        if (along == Along.x) {
            quarter.fill(materials.rafter, boxOf(Span(at, at), walk, under));
        } else {
            quarter.fill(materials.rafter, boxOf(walk, Span(at, at), under));
        }
        at += RAFTER_EVERY;
    }
}

Lamp mazeStarOf(Turtle quarter, ulong hash, ulong salt) {
    if (roll(hash, salt) < tuning.mazeStarOdds) {
        ulong width = quarter.column().high + 1;
        int x = cast(int)(mixed(hash, salt ^ STAR_ACROSS_SALT) % width);
        int y = cast(int)(mixed(hash, salt ^ STAR_SIDE_SALT) % width);
        int every = MAZE_STAR_SPACINGS[mixed(hash, salt ^ STAR_SPACING_SALT) % MAZE_STAR_SPACINGS.length];
        int from = cast(int)(mixed(hash, salt ^ STAR_HEIGHT_SALT) % cast(ulong) every);
        return Lamp(Found.some, boxOf(Span(x, x), Span(y, y), Span(-MAZE_STAR_FARTHEST, -MAZE_STAR_NEAREST)), Rhythm(every, from, 1));
    } else {
        return Lamp.init;
    }
}

ulong starSpotOf(Turtle corner, ulong faceHash) {
    return corner.probeHash(SitePart.vertex) ^ faceHash;
}

void mazeStar(Turtle quarter, ulong hash, ulong salt) {
    Lamp star = mazeStarOf(quarter, hash, salt);
    if (star.found == Found.some) {
        quarter.fill(materials.star, star.box, star.rhythm);
    }
}

void mazeLamps(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle face = Turtle(api, site);
    ulong faceHash = face.probeHash(SitePart.face);
    foreach (corner; cornersOf(face)) {
        Turtle quarter = upright(corner);
        ulong spot = starSpotOf(corner, faceHash);
        foreach (salt; MAZE_STAR_SALTS) {
            Lamp star = mazeStarOf(quarter, spot, salt);
            if (star.found == Found.some) {
                quarter.emit(materials.star, star.box, star.rhythm);
            }
        }
    }
}

int mazeAbove(Turtle at) {
    return MAZE_SUPPORT_EDGES * at.edgeCells();
}

void maze(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle face = Turtle(api, site);
    ulong faceHash = face.probeHash(SitePart.face);
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    ulong[FACE_CORNERS] edges;
    Found hub = Found.none;
    foreach (index, corner; corners) {
        edges[index] = corner.probeHash(SitePart.edge);
        if (isSpoke(edges[index])) {
            hub = Found.some;
        }
    }
    foreach (index, corner; corners) {
        Turtle quarter = upright(corner);
        int far = quarter.column().high;
        Span walk = Span(0, WALK_HALF - 1);
        Span inner = Span(far - WALK_HALF + 1, far);
        Span whole = Span(0, far);
        ulong after = edges[index];
        ulong before = edges[(index + FACE_CORNERS - 1) % FACE_CORNERS];
        if (isWalked(after)) {
            deck(quarter, boxOf(whole, walk, MAZE_DECK));
            rafters(quarter, Along.x);
        }
        if (isWalked(before)) {
            deck(quarter, boxOf(walk, whole, MAZE_DECK));
            rafters(quarter, Along.y);
        }
        if (isSpoke(after)) {
            deck(quarter, boxOf(inner, whole, MAZE_DECK));
        }
        if (isSpoke(before)) {
            deck(quarter, boxOf(whole, inner, MAZE_DECK));
        }
        if (hub == Found.some) {
            Span middle = Span(far - MAZE_HUB + 1, far);
            deck(quarter, boxOf(middle, middle, MAZE_DECK));
        }
        if (probeSupport(corner)) {
            quarter.fill(materials.rafter, boxOf(Span(0, 0), Span(0, 0), Span(0, mazeAbove(quarter) - 1)));
        }
        ulong spot = starSpotOf(corner, faceHash);
        foreach (salt; MAZE_STAR_SALTS) {
            mazeStar(quarter, spot, salt);
        }
    }
}

void hangMaze(const(Api)* api, KindTag ground) {
    api.tileReach(api, ground, MAZE_SUPPORT_EDGES * api.edgeCells(api), MAZE_STAR_FARTHEST + 1);
    api.abyss(api, ground, MAZE_ABYSS_EDGES);
}

Material pickOf(ref const List!(Material, MOST_FLOORS) list, ulong hash, ulong salt) {
    return list.items[mixed(hash, salt) % list.count];
}

void bookcase(Turtle start, ulong edge) {
    int length = start.edgeCells();
    Span core = Span(-SHELF_HALF, SHELF_HALF - 1);
    Span inner = Span(1 - SHELF_HALF, SHELF_HALF - 2);
    Span along = Span(0, length - 1);
    start.fill(materials.shelf, boxOf(core, core, along));
    foreach (index, salt; BOOK_SALTS) {
        Material book = pickOf(materials.books, edge, salt);
        Rhythm row = Rhythm(2 * SHELF_EVERY, 1 + cast(int) index * SHELF_EVERY, SHELF_EVERY - 1);
        start.fill(book, boxOf(core, inner, along), row);
        start.fill(book, boxOf(inner, core, along), row);
    }
    if (isShelfClimbed(edge)) {
        spiral!isShelfFlight(start, length, SHELF_HALF, POLE_RING);
    }
}

void shelf(Turtle start, ulong edge) {
    int length = start.edgeCells();
    Axis up = upOf(start);
    int down = downOf(start, up);
    Span wide = Span(-SHELF_HALF, SHELF_HALF - 1);
    Span along = Span(0, length - 1);
    Span body = near(down, 1, SHELF_DEPTH);
    start.fill(pickOf(materials.shelfDecks, edge, DECK_SALT), boxAcross(up, wide, near(down, 0, 0), along));
    start.fill(materials.shelf, boxAcross(up, wide, body, along));
    foreach (index, salt; BOOK_SALTS) {
        Rhythm row = Rhythm(2 * SHELF_EVERY, 1 + cast(int) index * SHELF_EVERY, SHELF_EVERY - 1);
        start.fill(pickOf(materials.books, edge, salt), boxAcross(up, wide, body, along), row);
    }
    start.fill(materials.shelf, boxAcross(up, wide, near(down, 0, SHELF_DEPTH), Span(0, 0)));
    start.fill(materials.shelf, boxAcross(up, wide, near(down, 0, SHELF_DEPTH), Span(length - 1, length - 1)));
    Lamp lamp = shelfLampOf(start, edge, up, down);
    if (lamp.found == Found.some) {
        start.fill(materials.lantern, lamp.box, lamp.rhythm);
    }
}

Lamp shelfLampOf(Turtle start, ulong edge, Axis up, int down) {
    if (roll(edge, LAMP_SALT) < tuning.lampOdds) {
        int middle = start.edgeCells() / 2;
        return Lamp(Found.some, boxAcross(up, Span(-1, 0), near(down, SHELF_DEPTH + 1, SHELF_DEPTH + 1), Span(middle, middle)), EVERY_HEIGHT);
    } else {
        return Lamp.init;
    }
}

enum Shelving : ubyte {
    none,
    bookcase,
    shelf,
}

Shelving shelvingOf(Turtle start, Lie lie, double abyss, ulong edge) {
    double bottom = -abyss * start.edgeCells();
    if (roll(edge, SHELF_SALT) < tuning.shelfKeep && (lie.near > bottom || lie.far > bottom)) {
        bool open = probeOpen(start, lie.near) || probeOpen(start.forward(1), lie.far);
        if (open && verticalOf(start) == Axis.z) {
            return Shelving.bookcase;
        } else if (open) {
            return Shelving.shelf;
        } else {
            return Shelving.none;
        }
    } else {
        return Shelving.none;
    }
}

void shelves(Turtle start, Lie lie, double abyss) {
    ulong edge = start.probeHash(SitePart.edge);
    final switch (shelvingOf(start, lie, abyss, edge)) {
        case Shelving.none:
            break;
        case Shelving.bookcase:
            bookcase(start, edge);
            break;
        case Shelving.shelf:
            shelf(start, edge);
            break;
    }
}

int halfAt(int radius, int reach, int level) {
    double share = cast(double) level / (reach + 1);
    return cast(int)(radius * sqrt(1 - share * share) + 0.5);
}

void lump(Turtle end, Material rock, int radius, double squash) {
    int reach = lowerOf(cast(int)(radius * squash), end.edgeCells() - 1);
    int from = 0;
    int half = radius;
    foreach (level; 1 .. reach + 1) {
        int next = halfAt(radius, reach, level);
        if (next != half) {
            octagon(end, rock, half, Span(from, level - 1));
            from = level;
            half = next;
        }
    }
    octagon(end, rock, half, Span(from, reach));
}

void asteroidAt(Turtle end, double height, Band band) {
    ulong vertex = end.probeHash(SitePart.vertex);
    if (roll(vertex, ASTEROID_SALT) < tuning.asteroidOdds && verticalOf(end) == Axis.z) {
        double depth = -height / end.edgeCells() - end.probeCrust();
        if (depth >= band.top && depth < band.bottom) {
            ulong sizes = tuning.asteroidMost - tuning.asteroidLeast + 1;
            int radius = tuning.asteroidLeast + cast(int)(mixed(vertex, ASTEROID_SIZE_SALT) % sizes);
            double squash = ASTEROID_BELOW;
            if (riseOf(end, Axis.z) > 0) {
                squash = ASTEROID_ABOVE;
            }
            lump(end, pickOf(materials.rocks, vertex, ASTEROID_ROCK_SALT), radius, squash);
        }
    }
}

void asteroids(Turtle start, Lie lie, Band band) {
    asteroidAt(start, lie.near, band);
    asteroidAt(start.forward(1).pitchUp().pitchUp(), lie.far, band);
}

bool isShelfLayer(Turtle start, Lie lie, double shelfLayer) {
    double below = -lowerOf(lie.near, lie.far) / start.edgeCells() - start.probeCrust();
    double shift = roll(start.probeHash(SitePart.edge), SHELF_LAYER_SALT) - 0.5;
    return below < shelfLayer + shift;
}

void bookVoid(Turtle start, Lie lie, double shelfLayer, double abyss) {
    if (isShelfLayer(start, lie, shelfLayer)) {
        shelves(start, lie, abyss);
    }
    asteroids(start, lie, Band(shelfLayer, abyss));
    paintStar(start, starOf(start, lie, abyss, tuning.starOdds, tuning.twinOdds, materials.star));
}

void bookLamps(Turtle start, Lie lie, double shelfLayer, double abyss) {
    ulong edge = start.probeHash(SitePart.edge);
    if (roll(edge, LAMP_SALT) < tuning.lampOdds && isShelfLayer(start, lie, shelfLayer) && shelvingOf(start, lie, abyss, edge) == Shelving.shelf) {
        Axis up = upOf(start);
        Lamp lamp = shelfLampOf(start, edge, up, downOf(start, up));
        start.emit(materials.lantern, lamp.box, lamp.rhythm);
    }
    emitStar(start, starOf(start, lie, abyss, tuning.starOdds, tuning.twinOdds, materials.star));
}

void deepen(const(Api)* api, KindTag ground) {
    api.underCrust(api, ground, LOOK, 0, tuning.loadRadius);
}
