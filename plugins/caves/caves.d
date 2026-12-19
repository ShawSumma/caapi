module plugins.caves.caves;

import core.stdc.math : asinh, atan2, ceil, cos, fabs, floor, sin, sqrt, tanh;
import plugins.api.api : Api, HorosphereForm, KindTag, Material, MaybeIndex, Pen, Rhythm, Risen, Rising, Site, SitePart, Span, Spot, Surface;
import plugins.api.binding : List, Named, bound, onEdge, settingsOf;
import plugins.api.content : Content;
import plugins.carve.carve : Choice, MOST_ROW, Painting, Slab, Triad, centerOf, Vec, WAYS, WAY_COUNT, Way, aimed, along, axisOf, carried, chartOf, degreesOf, dot, edgeHash, emit, fromAlong, isOwnedBy, latticeHash, length, minus, mixed, noiseAt, normalized, opposite, penCarried, physicalOf, plus, rejected, scaled, slabAt, smoothed, squared, triadAt, upOf;
import plugins.turtle.turtle : Drawing, Flight, Found, Hashes, Lie, MOST_WELL_EDGES, MouthAbove, PI, PORT, TURN_TREADS, Tread, Turtle, VERTICAL_SLACK, WELL_EDGES, WELL_HIGHEST, WELL_SLACK, WELL_TREADS, WellSegment, Winding, between, boxOf, clamped, flightAt, floorMod, higherOf, isLandingCrust, isOnPlane, isTrunkLevel, isTrunkMouth, isWellGround, landingEdges, lieOf, lowerOf, middle, mouthAbove, negated, settled, treadAround, unitOf, wellSegmentOf, wellTreadAt, wound;

enum string NAME = "caves";
enum string LOOK = "caves:look";
enum double SURFACE_BAND = 6;
enum double SURFACE_KEPT = 5;
enum double LEAST_HEADROOM = 4;
enum double RELIEF_SLACK = 6;
enum double SEALED_TOP = 1.9;
enum double RISEN_DEPTH = 3;
enum double OPEN_UNDER = 0.5;
enum double SEALED_UNDER = 1.5;
enum int LANDING_HALF = 6;
enum double LEAST_CLIMB = 1.37;
enum double WALKABLE_RISE = 47.3;
enum double STEEP_RISE = 65;
enum double SHAFT_LEAST_RISE = 55;
enum double MOST_GRADE = 0.65;
enum double RISE_STEP = 0.25;
enum double MOST_DEPTH = 5.2;
enum double ROCK_MARGIN = 0.5;
enum double FIRST_BAND = 1.6;
enum double GALLERY_DEPTH = 1.95;
enum uint BAND_COUNT = 5;
enum uint MOST_KNOWN = 256;
enum uint MOST_ENTRY_TRIES = 12;
enum uint MOST_ADIT_SITES = 2400;
enum uint MOST_FORMATIONS = 16;
enum uint MOST_STOPS = 96;
enum uint MOST_DESCENT = 512;
enum size_t MOST_WELLS = 8;
enum size_t MOST_LAYERS = 8;
enum size_t MOST_STACKS = 16;
enum uint CHANDELIER_ATTEMPTS = 4;
enum ulong CHANDELIER_SALT_STEP = 256;
struct Tuning {
    double[BAND_COUNT] keepOdds;
    double[BAND_COUNT] tubeRadii;
    double[BAND_COUNT] domeSizes;
    double loadRadius;
    double rootOdds;
    double drainOdds;
    double breachOdds;
    double drainStairOdds;
    double portOdds;
    double chamberOdds;
    double squareWellOdds;
    double galleryOdds;
    double mouthOdds;
    double linkOdds;
    double climbOdds;
    double shaftOdds;
    double stairOdds;
    double riftOdds;
    double ledgeOdds;
    double burrowOdds;
    double cavernOdds;
    double pitShare;
    double gullyShare;
    double aditOdds;
}

__gshared Tuning tuning;

enum Formations : ubyte {
    none,
    icicles,
    dripstone,
    chandelier,
    beams,
    columns,
    pillars,
    roots,
}

struct Rules {
    double floorThreshold;
    Material patched;
    Material elsewhere;
    double ceilingOdds;
    double patchiness;
    double veinOdds;
    Material lit;
    Material veined;
    Material hanging;
    Material standing;
    Material chandelier;
    Material beam;
    Formations formations;
    double dome = 0;
    @onEdge double from = 0;
}

enum Over : ubyte {
    anywhere,
    risen,
}

struct Stack {
    Named ground;
    Over over;
    List!(Rules, MOST_LAYERS) layers;

    bool isUnder(KindTag tag, Rising rising) const {
        return KindTag.of(ground.tag) == tag && (over == Over.anywhere || rising == Rising.risen);
    }
}

struct Well {
    Named ground;
    Material stair;
    Material lining;
    int liningBelow;
}

struct Materials {
    Material stair;
    Material lining;
    Material drain;
    Material rubble;
    List!(Well, MOST_WELLS) wells;
    Rules opening;
    Stack open;
    Stack sealed;
    List!(Stack, MOST_STACKS) stacks;
}

const(Stack)* stackUnder(KindTag ground, Rising rising, Mouth mouth) {
    uint index = 0;
    while (index < materials.stacks.count && !materials.stacks.items[index].isUnder(ground, rising)) {
        index += 1;
    }
    if (index < materials.stacks.count) {
        return &materials.stacks.items[index];
    } else if (mouth == Mouth.sealed) {
        return &materials.sealed;
    } else {
        return &materials.open;
    }
}

const(Rules)* themeIn(ref const Stack stack, double depth) {
    uint index = 0;
    while (index + 1 < stack.layers.count && depth >= stack.layers.items[index + 1].from) {
        index += 1;
    }
    return &stack.layers.items[index];
}

Well wellUnder(KindTag ground) {
    uint index = 0;
    while (index < materials.wells.count && KindTag.of(materials.wells.items[index].ground.tag) != ground) {
        index += 1;
    }
    if (index < materials.wells.count) {
        return materials.wells.items[index];
    } else {
        return Well(Named.init, materials.stair, materials.lining, 0);
    }
}

__gshared Materials materials;

void resolveCaves(const(Content)* content) {
    materials = content.bound!Materials(NAME ~ ":materials");
    tuning = content.settingsOf!Tuning(NAME);
}
enum double LEAST_RADIUS = 3.5;
enum double MOST_RADIUS = 10.5;
enum double MOST_DOME = 11.2;
enum double TUBE_HEIGHT = 1.15;
enum double LEAST_BULGE = -1;
enum double MOST_BULGE = 2.5;
enum double DOME_SPREAD = 1.5;
enum double LEAST_DOME_HEIGHT = 0.8;
enum double MOST_DOME_HEIGHT = 1.1;
enum double JUNCTION_MARGIN = 0.8;
enum double SHAFT_RADIUS = 8;
enum double WELL_RADIUS = 2.5;
enum double TREAD_MIDDLE = SHAFT_RADIUS - 1.5;
enum double TREAD_THICKNESS = 2;
enum double MOUTH_LOW = -8;
enum double MOUTH_HIGH = 6;
enum double MOUTH_ROOM = 3;
enum double SKIN = 1.5;
enum double STONE_RING = 10.5;
enum double STONE_REACH = 1.3;
enum double STONE_FOOT = 3;
enum double STONE_GATE = 0.5;
enum uint LEAST_STONES = 3;
enum uint STONE_CHOICES = 4;
enum ulong STONE_SALT = 0x53_544F_4E45;
enum double RIM_STOP = 11.5;
enum double DOOR_OUT = 11.5;
enum double CLEARANCE = 1.5;
enum double COLUMN_STEP = 1;
enum double LEAST_TIP_HEIGHT = 2.5;
enum double BEAM_FLOOR = 4.2;
enum double NOISE_SCALE = 4.5;
enum ulong ROOT_SALT = 0x52_4F4F_54;
enum ulong DRAIN_SALT = 0x44_5241_494E;
enum ulong BREACH_SALT = 0x42_5245_4143;
enum ulong LINK_SALT = 0x4C49_4E4B;
enum ulong CLIMB_SALT = 0x434C_494D_42;
enum ulong STAIR_SALT = 0x5354_4149_52;
enum ulong SHAFT_SALT = 0x5348_4146_54;
enum ulong STYLE_SALT = 0x5354_594C_45;
enum ulong SWAY_SALT = 0x5357_4159;
enum ulong CAVERN_SALT = 0x4341_5645_524E;
enum ulong ENTRANCE_SALT = 0x454E_5452;
enum ulong ADIT_SALT = 0x4144_4954;
enum ulong GALLERY_SALT = 0x47_414C_4C59;
enum double BURROW_RADIUS = 3.8;
enum double LEAST_SWAY = 3;
enum double MOST_SWAY = 5;
enum double RIFT_HALF = 3;
enum double RIFT_TALL = 10.8;
enum double LEDGE_RADIUS = 9;
enum double LEDGE_RISE = 5.5;
enum double LEDGE_THICKNESS = 1.5;
enum double LEDGE_INSET = 2;
enum double PAD_FROM = 19;
enum double PAD_UNTIL = 3;
enum double PAD_GULLY = -3;
enum double CORRIDOR_HALF = 2.5;
enum double LID_THICKNESS = 1.5;
enum double LID_FROM = 6;
enum double CAVERN_RADIUS = 10.5;
enum double TIGHT_JUNCTION = 5;
enum double HAND_SKEW = 0.37;
enum double LEAST_STAND_ASIDE = 4.5;
enum double PIT_RADIUS = 10.2;
enum double PIT_CORE = 3.5;
enum double RAMP_MIDDLE = 7;
enum double RAMP_THICKNESS = 2.5;
enum double GULLY_LONG = 11;
enum double GULLY_WIDE = 7;
enum double GULLY_TURN = 9;
enum double GULLY_RUN = 20;
enum double GULLY_BACK_RUN = 17;
enum double GULLY_LANE = 4;
enum double ADIT_RELIEF = 6;
enum double ADIT_HALL = 8;
enum double ADIT_TALL = 6;
enum double ADIT_DOORSTEP = 2.5;
enum double ADIT_LEAD = 1.2;
immutable int[3] ADIT_STOPS = [20, 15, 10];
enum double ADIT_DROP = -2;
enum double ADIT_PATH = 3;
enum double ROOF_KEEP = 1.5;
enum double CUT_WALL = 1;
enum double CUT_SPREAD = 1;
enum double CUT_DEEPEST = ADIT_TALL + ROOF_KEEP;
enum double CUT_SWAY = 0.75;
enum double CUT_WAVE = 14;
enum ulong CUT_SALT = 0x43_5554;
enum double GULLY_MIDDLE = GULLY_WIDE / 2;
enum double GULLY_HEADROOM = ADIT_TALL;
enum double OPEN_DEEPEST = (MOST_ROW / 2 - GULLY_WIDE) / CUT_SPREAD + CUT_WALL;
enum double SINK_THROAT = SHAFT_RADIUS;
enum double SMOOTH_STEEPEST = 1.5;
enum double WALKED_GRADE = 1;
enum double GATE_BEFORE = 1;
enum double GATE_AFTER = 2;
enum int SINK_DIP = 3;
enum int NECK_LIP = 2;
enum int NECK_MOST = MOST_ROW / 2 - 1;
enum double RIM_MEAN = 10.3;
enum uint RIM_WAVES = 3;
immutable double[RIM_WAVES] RIM_LOBES = [2, 3, 5];
immutable double[RIM_WAVES] RIM_SWAYS = [0.6, 0.4, 0.25];
enum ulong RIM_SALT = 0x52_494D;
enum double LOWERED = 0.5;
enum double SOIL_DEPTH = 4;
enum double RUBBLE_PATCH = 0.5;
enum double MOUTH_WIDE = 18;
enum int RELIEF_SPACING = 4;
enum int RELIEF_REACH = 3;
enum int RELIEF_ROW = 2 * RELIEF_REACH + 1;
immutable Way[3] PLUS_WAYS = [Way.xPlus, Way.yPlus, Way.zPlus];
enum ulong MOUTH_SALT = 0x4D_4F55_5448;
enum double GALLERY_GRADE = 0.5;
enum Span GALLERY_WIDE = Span(-3, 2);
enum Span GALLERY_NARROW = Span(-2, 1);
enum double BREACH_BAND = 0.25;
enum double DRAIN_CLEAR = 0;
enum int DRAIN_SHORT = 3;
enum int CHUTE_ENTRY = 3;
enum int CHUTE_HALF = 3;
enum ulong KEEP_SALT = 0x4B_4545_50;
enum ulong BULGE_SALT = 0x42_554C_47;
enum ulong DOME_SALT = 0x44_4F4D_45;
enum ulong FORM_SALT = 0x46_4F52_4D;
enum ulong CELL_SALT = 0x43_454C_4C;
enum ulong FLOOR_SALT = 0x46_4C4F_52;
enum ulong WELL_SALT = 0x57_454C_4C;
enum int WELL_ROOM = 3;
enum int SQUARE_INNER = 2;
enum int SQUARE_SIDES = 2;
enum int SQUARE_TREADS = 4 * (SQUARE_SIDES + 1);
immutable int[3] TUBE_STOPS = [13, 17, 21];
immutable int[5] LINK_STOPS = [3, 8, 13, 17, 21];
immutable Vec[9] GULLY_STOPS = [Vec(-9.5, 3.5, 0), Vec(-4.5, 3.5, 0), Vec(0.5, 3.5, 0), Vec(5.5, 3.5, 0), Vec(10.5, 3.5, 0), Vec(10.5, -3.5, 0), Vec(4.5, -3.5, 0), Vec(-1.5, -3.5, 0), Vec(-8.5, -3.5, 0)];
immutable int[2] LINING_SIDES = [-PORT - 1, PORT];
static assert(MOST_WELL_EDGES == cast(int) MOST_DEPTH);
static assert(WELL_HIGHEST == MOUTH_HIGH);

enum Form : ubyte {
    passage,
    rift,
    ledged,
    stair,
    ramp,
    gully,
}

enum Lid : ubyte {
    open,
    floored,
}

enum Joint : ubyte {
    none,
    level,
    climb,
    entrance,
}

enum Entrance : ubyte {
    none,
    stair,
    pit,
    gully,
    adit,
}

enum Top : ubyte {
    near,
    far,
}

enum Skin : ubyte {
    broken,
    kept,
}

enum Space : ubyte {
    rock,
    air,
    tread,
    ramp,
}

enum Place : ubyte {
    mouth,
    chamber,
}

enum Shape : ubyte {
    cone,
    beam,
}

enum WellShape : ubyte {
    spiral,
    square,
}

enum Bottom : ubyte {
    chamber,
    landing,
}

struct WellDepth {
    int edges;
    Bottom bottom;
}

struct WellPass {
    Way up;
    int depth;
    WellDepth well;
    Found found;
}

struct Spread {
    double low;
    double high;
}

Choice choiceOf(Material material) {
    if (material == Material.none) {
        return Choice.keep();
    } else {
        return Choice.dress(material);
    }
}

enum Spread HANG_REACH = Spread(0.15, 0.8);
enum Spread HANG_LENGTH = Spread(0.4, 1);
enum Spread STAND_REACH = Spread(0.5, 0.8);
enum Spread STAND_LENGTH = Spread(0.5, 1);
enum Spread CHANDELIER_REACH = Spread(0, 0.6);
enum Spread ARM_TILT = Spread(0.35, 1.1);
enum Spread ARM_LENGTH = Spread(3, 7);
enum Spread ARM_WIDTH = Spread(0.7, 1.1);
enum Spread BEAM_HEIGHT = Spread(0, 0.5);
enum Spread BEAM_TILT = Spread(0, 0.35);
enum Spread BEAM_LENGTH = Spread(10, 18);
enum Spread BEAM_WIDTH = Spread(0.9, 1.9);
enum Spread STONE_HEIGHT = Spread(2, 5.5);
enum Spread MARKER_HEIGHT = Spread(7, 9);
enum double STONE_TOP = 11.5;
enum double MARKER_LIT = 2;
enum Spread ICICLE_WIDTH = Spread(0.9, 1.6);
enum uint LEAST_ARMS = 6;
enum uint ARM_CHOICES = 4;
enum uint LEAST_BEAMS = 3;
enum uint BEAM_CHOICES = 3;
enum double HUB_DROP = 0.5;
enum double BEAM_ROOT = 0.9;
enum double BEAM_SKEW = 0.6;
enum uint ICICLES = 7;
enum uint GLOW_HANGING = 4;
enum uint GLOW_STANDING = 3;
enum uint GYPSUM_HANGING = 3;
enum uint EMBER_STANDING = 4;
enum uint EMBER_HANGING = 3;
enum uint PILLARS = 6;
enum uint ROOTS_HANGING = 7;
enum uint ROOTS_STANDING = 3;
enum double ROOT_LENGTH = 8;
enum Spread ROOT_WIDTH = Spread(0.7, 1.2);
enum double STALK_LENGTH = 5;
enum double STALK_WIDTH = 1.4;
enum double ICICLE_LENGTH = 5;
enum double DRIPSTONE_LENGTH = 4;
enum double DRIPSTONE_WIDTH = 1.3;
enum double PILLAR_WIDTH = 1.6;
enum double MARBLE_LENGTH = 5;
enum double MARBLE_WIDTH = 1.2;
enum double BASALT_LENGTH = 6;
enum double BASALT_WIDTH = 1.8;
enum ulong SALT_STRIDE = 8;
enum ulong ARM_SALT = 16;
enum ulong BEAM_SALT = 64;
enum ulong BEAM_STRIDE = 16;
enum ulong MARBLE_SALT = 128;

double pickIn(ulong hash, ulong salt, Spread spread) {
    return between(hash, salt, spread.low, spread.high);
}

struct Root {
    ulong spawn;
    Entrance spawnKind = Entrance.pit;
    Hashes blocked;
    Hashes forced;
}

enum Mouth : ubyte {
    none,
    open,
    sealed,
}

enum Openness : ubyte {
    closed,
    open,
}

struct Known {
    ulong hash;
    Openness openness;
}

struct Memo {
    Known[MOST_KNOWN] items;
    uint count;

    void note(ulong hash, Openness openness) {
        if (count < MOST_KNOWN) {
            items[count] = Known(hash, openness);
            count += 1;
        }
    }
}

struct Bed {
    const(Root)* root;
    const(Stack)* stack;
    Memo* memo;
    double top = 0;
    double bottom = MOST_DEPTH;
    Mouth mouth;

    static Bed ofSurface(const(Root)* root, Memo* memo) {
        return Bed(root, stackUnder(KindTag.init, Rising.root, Mouth.open), memo, 0, MOST_DEPTH, Mouth.open);
    }

    static Bed ofGround(const(Root)* root, ref const Risen risen, Memo* memo) {
        Bed bed;
        bed.root = root;
        bed.memo = memo;
        if (risen.form == HorosphereForm.terrain || risen.form == HorosphereForm.dropped) {
            bed.mouth = Mouth.open;
        } else if (risen.form == HorosphereForm.solid) {
            bed.mouth = Mouth.sealed;
            bed.top = SEALED_TOP;
        }
        if (risen.hasRisen) {
            bed.bottom = RISEN_DEPTH;
        }
        bed.stack = stackUnder(risen.tag, risen.rising, bed.mouth);
        return bed;
    }
}

struct Vertex {
    Turtle frame;
    Drawing pen;
    Vec up;
    double height = 0;
    double[WAY_COUNT] climbs = 0;
}

struct Parent {
    Way way;
    Found found;
}

struct Tube {
    Vec axis;
    Vec upFar;
    Vec liftNear;
    Vec liftFar;
    Vec start;
    Vec turn;
    Vec side;
    double radius = 0;
    double bulge = 0;
    double sway = 0;
    double lift = 0;
    double rim = 0;
    double reach = 0;
    Form form;
    Top top;
    Lid lid;
}

enum int ALONG_REACH = 2 * MOST_ROW;
enum uint ALONG_STEPS = 2 * ALONG_REACH;

struct Bent {
    Vec stray;
    Vec lifted;
    double radius = 0;
}

struct Bends {
    Bent[ALONG_STEPS] steps;

    static Bends of(ref const Tube tube, Vec up, double edge) {
        Bends made;
        foreach (index; 0 .. ALONG_STEPS) {
            made.steps[index] = bentAt(tube, up, index - ALONG_REACH + 0.5, edge);
        }
        return made;
    }

    Bent at(ref const Tube tube, Vec up, double along, double edge) const {
        double shifted = along + ALONG_REACH - 0.5;
        if (shifted >= 0 && shifted < ALONG_STEPS && floor(shifted) == shifted) {
            return steps[cast(size_t) shifted];
        } else {
            return bentAt(tube, up, along, edge);
        }
    }
}

Bent bentAt(ref const Tube tube, Vec up, double along, double edge) {
    double share = along / edge;
    return Bent(strayAt(tube, up, along, edge), liftedAt(tube, up, share), tube.radius + tube.bulge * sin(PI * share));
}

struct Formation {
    Vec base;
    Vec direction;
    double length = 0;
    double width = 0;
    Material material;
    Shape shape;
}

struct Relief {
    double[RELIEF_ROW * RELIEF_ROW] lift = 0;
    Vec origin;
    Vec u;
    Vec v;
    Vec up;
}

struct Cut {
    Vec up;
    Vec outward;
    Vec lift;
    ulong hash;
    double daylight = 0;
    double edge = 0;
}

struct Scene {
    Vertex at;
    Triad triad;
    Tube[WAY_COUNT] tubes;
    Bends[WAY_COUNT] bends;
    Formation[MOST_FORMATIONS] formations;
    WellPass well;
    Relief relief;
    Cut cut;
    Surface ground;
    double[RIM_WAVES] sways = 0;
    double[RIM_WAVES] phases = 0;
    ulong seed;
    double dome = 0;
    double domeHeight = 0;
    double bowl = 0;
    double edge = 0;
    double top = 0;
    int entry;
    int path;
    int neck;
    double low = 0;
    double high = 0;
    double wide = 0;
    double beams = 0;
    double roof = 0;
    Skin skin;
    uint count;
    uint formationCount;
    MaybeIndex!Tube landing;
    Place place;
    Entrance entrance;
    const(Rules)* rule;

    void add(Formation formation) {
        if (formationCount < MOST_FORMATIONS) {
            formations[formationCount] = formation;
            formationCount += 1;
            double far = sqrt(formation.base.squared) + formation.length + formation.width + SKIN;
            if (formation.shape == Shape.beam && far > beams) {
                beams = far;
            }
        }
    }
}

Vertex vertexAt(Turtle frame, Drawing pen) {
    Vertex made;
    made.frame = frame;
    made.pen = pen;
    made.up = upOf(pen);
    made.height = pen.height();
    double edge = frame.edgeCells();
    foreach (way; WAYS) {
        made.climbs[way] = aimed(pen, way).forward(edge).height() - made.height;
    }
    return made;
}

Vertex neighborOf(ref const Vertex at, Way way) {
    return vertexAt(carried(at.frame, way), penCarried(at.pen, way, at.frame.edgeCells()));
}

double riseOf(ref const Vertex at, Way way) {
    return degreesOf(at.up.dot(axisOf(way)));
}

double depthOf(ref const Vertex at) {
    return -at.height / at.frame.edgeCells();
}

bool isSurface(ref const Vertex at) {
    return fabs(at.height) < SURFACE_BAND;
}

uint bandOf(double depth) {
    if (depth < FIRST_BAND) {
        return 0;
    } else {
        uint band = 1 + cast(uint) floor(depth - FIRST_BAND);
        if (band >= BAND_COUNT) {
            return BAND_COUNT - 1;
        } else {
            return band;
        }
    }
}

Place placeOf(ref const Vertex at) {
    if (isSurface(at)) {
        return Place.mouth;
    } else {
        return Place.chamber;
    }
}

const(Rules)* themeOf(ref const Vertex at, ref Bed bed) {
    final switch (placeOf(at)) {
        case Place.mouth:
            return &materials.opening;
        case Place.chamber:
            return themeIn(*bed.stack, depthOf(at));
    }
}

struct Ways {
    Way[WAY_COUNT] items;
    uint count;

    bool has(Way way) const {
        uint index = 0;
        while (index < count && items[index] != way) {
            index += 1;
        }
        return index < count;
    }
}

Ways waysUpOf(ref const Vertex at) {
    Ways walkable;
    Parent steep;
    double steepRise = -1;
    ulong steepHash = ulong.max;
    foreach (way; WAYS) {
        if (at.climbs[way] > LEAST_CLIMB) {
            double rise = riseOf(at, way);
            ulong hash = edgeHash(at.frame, way);
            if (at.climbs[way] <= MOST_GRADE * at.frame.edgeCells()) {
                walkable.items[walkable.count] = way;
                walkable.count += 1;
            } else {
                double stepped = floor(rise / RISE_STEP);
                if (stepped > steepRise || (stepped == steepRise && hash < steepHash)) {
                    steepRise = stepped;
                    steepHash = hash;
                    steep = Parent(way, Found.some);
                }
            }
        }
    }
    if (walkable.count == 0 && steep.found == Found.some) {
        walkable.items[0] = steep.way;
        walkable.count = 1;
    }
    return walkable;
}

bool isRolledMouth(ulong hash, ref const Root root) {
    return hash == root.spawn || root.forced.contains(hash) || unitOf(hash, ROOT_SALT) < tuning.rootOdds;
}

bool isOverVoid(ref const Vertex at) {
    Way down = downOf(at);
    double edge = at.frame.edgeCells();
    if (!(at.climbs[down] < VERTICAL_SLACK - edge)) {
        return false;
    } else {
        return at.height + at.climbs[down] < -(along(at.frame, down).forward(1).probeCrust() * edge + DRAIN_CLEAR);
    }
}

bool probeSunk(ref const Vertex at, ulong hash, ref Bed bed) {
    const(Root)* root = bed.root;
    if (hash == root.spawn || root.forced.contains(hash)) {
        return true;
    } else if (root.blocked.contains(hash) || !(unitOf(hash, ROOT_SALT) < tuning.rootOdds || unitOf(hash, ADIT_SALT) < tuning.aditOdds)) {
        return false;
    } else {
        if (!isMouthGround(at, hash) || !isClearAround(at)) {
            return false;
        } else {
            Vertex bottom = neighborOf(at, downOf(at));
            return keeps(bottom, bottom.frame.probeHash(SitePart.vertex), bed);
        }
    }
}

bool isBuiltAt(Turtle vertex) {
    return vertex.probeRising().exists || vertex.probePort() || vertex.probeSown();
}

bool isLevelWay(Way way, Way down) {
    return way != down && way != opposite(down);
}

bool isClearAround(ref const Vertex at) {
    if (isBuiltAt(at.frame)) {
        return false;
    } else {
        Way down = downOf(at);
        foreach (way; WAYS) {
            if (isLevelWay(way, down) && isBuiltAt(carried(at.frame, way))) {
                return false;
            }
        }
        return true;
    }
}

bool isMouthGround(ref const Vertex at, ulong hash) {
    double relief = at.frame.probeRelief();
    if (relief > MOUTH_LOW && relief < MOUTH_HIGH) {
        return unitOf(hash, ROOT_SALT) < tuning.rootOdds;
    } else {
        return relief >= ADIT_RELIEF && unitOf(hash, ADIT_SALT) < tuning.aditOdds && hasDaylightBeside(at);
    }
}

bool isAlongGround(ref const Vertex at, Way way) {
    return fabs(at.climbs[way]) < VERTICAL_SLACK;
}

bool isDaylightAt(double relief) {
    return relief >= ADIT_DROP && relief <= ADIT_DOORSTEP;
}

Parent daylightOf(ref const Vertex at) {
    Parent best;
    ulong least = ulong.max;
    foreach (way; WAYS) {
        if (isAlongGround(at, way) && isDaylightAt(along(at.frame, way).forward(1).probeRelief())) {
            ulong hash = edgeHash(at.frame, way);
            if (hash <= least) {
                least = hash;
                best = Parent(way, Found.some);
            }
        }
    }
    return best;
}

bool hasDaylightBeside(ref const Vertex at) {
    return daylightOf(at).found == Found.some;
}

Entrance entranceOf(ref const Vertex at, ref Bed bed) {
    ulong hash = at.frame.probeHash(SitePart.vertex);
    if (!probeSunk(at, hash, bed)) {
        return Entrance.none;
    } else if (hash == bed.root.spawn) {
        return bed.root.spawnKind;
    } else if (bed.root.forced.contains(hash)) {
        return Entrance.pit;
    } else if (at.frame.probeRelief() >= ADIT_RELIEF) {
        return Entrance.adit;
    } else {
        double chosen = unitOf(hash, ENTRANCE_SALT);
        if (chosen < tuning.pitShare) {
            return Entrance.pit;
        } else if (chosen < tuning.pitShare + tuning.gullyShare) {
            return Entrance.gully;
        } else {
            return Entrance.stair;
        }
    }
}

bool isRolledKept(ref const Vertex at, ulong hash, ref Bed bed) {
    double depth = depthOf(at);
    return depth <= bed.bottom && depth >= bed.top && unitOf(hash, KEEP_SALT) < tuning.keepOdds[bandOf(depth)] && hasHeadroom(at, bed);
}

bool hasHeadroom(ref const Vertex at, ref Bed bed) {
    return bed.mouth != Mouth.open || at.frame.probeRelief() - RELIEF_SLACK - at.height >= SURFACE_KEPT + LEAST_HEADROOM;
}

bool keepsInRock(ref const Vertex at, ulong hash, ref Bed bed) {
    return isRolledKept(at, hash, bed) && depthOf(at) <= at.frame.probeCrust() - ROCK_MARGIN;
}

bool isUnderKept(ref const Vertex at, ref Bed bed) {
    Ways ups = waysUpOf(at);
    uint index = 0;
    while (index < ups.count && !isAboveKept(at, ups.items[index], bed)) {
        index += 1;
    }
    return index < ups.count;
}

bool isAboveKept(ref const Vertex at, Way way, ref Bed bed) {
    Vertex above = neighborOf(at, way);
    return keepsInRock(above, above.frame.probeHash(SitePart.vertex), bed);
}

bool keeps(ref const Vertex at, ulong hash, ref Bed bed) {
    if (!isRolledKept(at, hash, bed)) {
        return false;
    } else {
        double depth = depthOf(at);
        double crust = at.frame.probeCrust();
        if (depth <= crust - ROCK_MARGIN) {
            return true;
        } else if (bed.mouth == Mouth.open && depth <= crust + BREACH_BAND && unitOf(hash, BREACH_SALT) < tuning.breachOdds) {
            return isUnderKept(at, bed);
        } else {
            return false;
        }
    }
}

bool isAboveBed(ref const Vertex at, ref Bed bed) {
    return bed.mouth == Mouth.sealed && depthOf(at) < bed.top;
}

bool isWellMouth(Turtle vertex, ref Bed bed) {
    bool port = vertex.probePort();
    if (!port) {
        return false;
    } else if (bed.mouth == Mouth.sealed) {
        return true;
    } else {
        return isWellGround(vertex.probeRelief());
    }
}

WellDepth wellDepthOf(Turtle mouth, ref Bed bed) {
    double crust = mouth.probeCrust();
    if (isLandingCrust(crust)) {
        return WellDepth(landingEdges(crust), Bottom.landing);
    } else {
        return WellDepth(cast(int) floor(bed.bottom), Bottom.chamber);
    }
}

WellPass probeWell(ref const Vertex at, ref Bed bed) {
    double edge = at.frame.edgeCells();
    double depth = depthOf(at);
    int level = cast(int) floor(depth + 0.5);
    if (bed.mouth == Mouth.none || level < 1 || level > MOST_WELL_EDGES || fabs(depth - level) > WELL_SLACK) {
        return WellPass.init;
    } else {
        Parent up;
        foreach (way; WAYS) {
            if (at.climbs[way] > edge - VERTICAL_SLACK) {
                up = Parent(way, Found.some);
            }
        }
        if (up.found == Found.none) {
            return WellPass.init;
        } else {
            Turtle mouth = along(at.frame, up.way).forward(level).rebased();
            if (!isOnPlane(mouth) || !isWellMouth(mouth, bed)) {
                return WellPass.init;
            } else {
                WellDepth well = wellDepthOf(mouth, bed);
                if (level > well.edges) {
                    return WellPass.init;
                } else {
                    return WellPass(up.way, level, well, Found.some);
                }
            }
        }
    }
}

bool isOpenedBy(WellPass pass, ref Bed bed) {
    if (pass.found == Found.none) {
        return false;
    } else if (pass.depth == pass.well.edges) {
        return pass.well.bottom == Bottom.chamber;
    } else {
        return bed.mouth == Mouth.sealed && pass.depth >= bed.top;
    }
}

bool isAlongWell(ref const WellPass pass, Way way) {
    return pass.found == Found.some && (way == pass.up || (way == opposite(pass.up) && pass.depth < pass.well.edges));
}

bool isOpenWell(ref const Vertex at, ref Bed bed) {
    return bed.mouth == Mouth.open && isOpenedBy(probeWell(at, bed), bed);
}

bool isOpenVertex(ref const Vertex at, ref Bed bed) {
    if (isSurface(at)) {
        return bed.mouth == Mouth.open && probeSunk(at, at.frame.probeHash(SitePart.vertex), bed);
    } else if (!(at.height < 0)) {
        return false;
    } else {
        ulong hash = at.frame.probeHash(SitePart.vertex);
        uint index = 0;
        while (index < bed.memo.count && bed.memo.items[index].hash != hash) {
            index += 1;
        }
        if (index < bed.memo.count) {
            return bed.memo.items[index].openness == Openness.open;
        } else {
            Openness judged = Openness.closed;
            if (isJoined(at, hash, bed)) {
                judged = Openness.open;
            }
            bed.memo.note(hash, judged);
            return judged == Openness.open;
        }
    }
}

bool isTopLayer(ref const Vertex at, ref Bed bed) {
    return depthOf(at) < higherOf(FIRST_BAND, bed.top + 1);
}

bool isJoined(ref const Vertex at, ulong hash, ref Bed bed) {
    if (isOpenedBy(probeWell(at, bed), bed)) {
        return true;
    } else if (isAboveBed(at, bed) || !keeps(at, hash, bed)) {
        return false;
    } else if (isTopLayer(at, bed)) {
        return true;
    } else {
        return parentOf(at, bed).found == Found.some;
    }
}

Parent parentOf(ref const Vertex at, ref Bed bed) {
    Ways ups = waysUpOf(at);
    if (ups.count > 0 && at.climbs[ups.items[0]] > MOST_GRADE * at.frame.edgeCells() && !(unitOf(at.frame.probeHash(SitePart.vertex), SHAFT_SALT) < tuning.shaftOdds)) {
        ups.count = 0;
    }
    ulong[WAY_COUNT] hashes;
    foreach (index; 0 .. ups.count) {
        hashes[index] = edgeHash(at.frame, ups.items[index]);
    }
    foreach (first; 0 .. ups.count) {
        uint least = first;
        foreach (index; first + 1 .. ups.count) {
            if (hashes[index] < hashes[least]) {
                least = index;
            }
        }
        Way way = ups.items[least];
        ups.items[least] = ups.items[first];
        hashes[least] = hashes[first];
        Vertex above = neighborOf(at, way);
        if (!isSurface(above) && (isWalkableGrade(at, above) || isShaftSteep(at, above, way)) && isReachable(above, way, bed)) {
            return Parent(way, Found.some);
        }
    }
    return levelParentOf(at, bed);
}

Parent levelParentOf(ref const Vertex at, ref Bed bed) {
    ulong own = at.frame.probeHash(SitePart.vertex);
    Parent best;
    ulong least = own;
    foreach (way; WAYS) {
        if (fabs(at.climbs[way]) <= LEAST_CLIMB) {
            Vertex beside = neighborOf(at, way);
            ulong hash = beside.frame.probeHash(SitePart.vertex);
            if (hash < least && !(beside.height < at.height) && !isSurface(beside) && isWalkableGrade(at, beside) && keeps(beside, hash, bed)) {
                least = hash;
                best = Parent(way, Found.some);
            }
        }
    }
    if (best.found == Found.none) {
        return Parent.init;
    } else {
        Vertex beside = neighborOf(at, best.way);
        if (isReachable(beside, best.way, bed)) {
            return best;
        } else {
            return Parent.init;
        }
    }
}

bool isParentLink(ref const Vertex child, ref const Vertex above, Way way, ref Bed bed) {
    if (isTopLayer(child, bed)) {
        return false;
    } else {
        Parent parent = parentOf(child, bed);
        return parent.found == Found.some && parent.way == way;
    }
}

Joint passageJoint(ref const Vertex at, ref const Vertex to) {
    if (isWalkableGrade(at, to)) {
        return Joint.level;
    } else {
        return Joint.climb;
    }
}

bool isShaftSteep(ref const Vertex at, ref const Vertex to, Way way) {
    return fabs(riseOf(at, way)) > SHAFT_LEAST_RISE && fabs(riseOf(to, opposite(way))) > SHAFT_LEAST_RISE;
}

Joint jointOf(ref const Vertex at, ref const Vertex to, Way way, ref Bed bed) {
    if (isSurface(at)) {
        return entranceJoint(at, to, way, to, bed);
    } else if (isSurface(to)) {
        return entranceJoint(to, at, opposite(way), to, bed);
    } else if (!isReachable(to, way, bed)) {
        return Joint.none;
    } else if (isParentLink(at, to, way, bed) || isParentLink(to, at, opposite(way), bed)) {
        return passageJoint(at, to);
    } else {
        ulong hash = edgeHash(at.frame, way);
        if (isWalkableGrade(at, to) && unitOf(hash, LINK_SALT) < tuning.linkOdds) {
            return Joint.level;
        } else if (isUpright(at, to, way) && unitOf(hash, CLIMB_SALT) < tuning.climbOdds) {
            return Joint.climb;
        } else {
            return Joint.none;
        }
    }
}

bool isWalkableGrade(ref const Vertex at, ref const Vertex to) {
    return fabs(to.height - at.height) <= MOST_GRADE * at.frame.edgeCells();
}

bool isUpright(ref const Vertex at, ref const Vertex to, Way way) {
    return fabs(riseOf(at, way)) > STEEP_RISE && fabs(riseOf(to, opposite(way))) > STEEP_RISE;
}

double liftOf(ref const Vertex at, ref const Vertex to, Way way) {
    double half = at.frame.edgeCells() / 2.0;
    double bowed = (at.height + to.height) / 2 - aimed(at.pen, way).forward(half).height();
    return bowed * mixed(at.up, to.up, 0.5).normalized.rejected(axisOf(way)).length;
}

bool isReachable(ref const Vertex to, Way way, ref Bed bed) {
    if (!isOpenVertex(to, bed)) {
        return false;
    } else {
        WellPass pass = probeWell(to, bed);
        return !isAlongWell(pass, opposite(way));
    }
}

Joint entranceJoint(ref const Vertex surface, ref const Vertex under, Way way, ref const Vertex other, ref Bed bed) {
    if (!isSurface(under) && way == downOf(surface) && isOpenVertex(other, bed)) {
        return Joint.entrance;
    } else {
        return Joint.none;
    }
}

double radiusOf(ref const Vertex near, ref const Vertex far) {
    double depth = depthOf(near);
    if (depthOf(far) > depth) {
        depth = depthOf(far);
    }
    return tuning.tubeRadii[bandOf(depth)];
}

bool isCavern(ref const Vertex at, ulong hash) {
    return !isSurface(at) && depthOf(at) >= FIRST_BAND && unitOf(hash, CAVERN_SALT) < tuning.cavernOdds;
}

Vec crossed(Vec a, Vec b) {
    return Vec(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);
}

bool isWalking(Form form) {
    final switch (form) {
        case Form.passage:
        case Form.rift:
        case Form.ledged:
            return true;
        case Form.stair:
        case Form.ramp:
        case Form.gully:
            return false;
    }
}

Form formOf(Entrance entrance) {
    final switch (entrance) {
        case Entrance.stair:
            return Form.stair;
        case Entrance.pit:
        case Entrance.adit:
            return Form.ramp;
        case Entrance.gully:
            return Form.gully;
        case Entrance.none:
            assert(false);
    }
}

Vec handed(Vec aside, ref const Vertex at, Way way) {
    Helix helix = helixOf(along(at.frame, way));
    if (aside.dot(fromAlong(way, helix.start).plus(fromAlong(way, helix.turn).scaled(HAND_SKEW))) < 0) {
        return aside.scaled(-1);
    } else {
        return aside;
    }
}

void shapePassage(ref Tube tube, ref const Vertex at, ref const Vertex to, Way way) {
    ulong mine = at.frame.probeHash(SitePart.vertex);
    ulong theirs = to.frame.probeHash(SitePart.vertex);
    ulong hash = edgeHash(at.frame, way);
    double hand = 1;
    if (theirs < mine) {
        hand = -1;
    }
    tube.lift = liftOf(at, to, way);
    tube.form = Form.passage;
    if (isCavern(at, mine) || isCavern(to, theirs)) {
        tube.radius = CAVERN_RADIUS;
    } else {
        double chosen = unitOf(along(at.frame, way).probeHash(SitePart.line), STYLE_SALT);
        if (chosen >= tuning.riftOdds && chosen < tuning.riftOdds + tuning.ledgeOdds + tuning.burrowOdds) {
            tube.side = handed(crossed(tube.axis, mixed(at.up, to.up, 0.5)).normalized, at, way);
        }
        if (chosen < tuning.riftOdds) {
            tube.form = Form.rift;
            tube.radius = RIFT_HALF;
        } else if (chosen < tuning.riftOdds + tuning.ledgeOdds) {
            tube.form = Form.ledged;
            tube.radius = LEDGE_RADIUS;
        } else if (chosen < tuning.riftOdds + tuning.ledgeOdds + tuning.burrowOdds) {
            tube.radius = BURROW_RADIUS;
            tube.sway = hand * between(hash, SWAY_SALT, LEAST_SWAY, MOST_SWAY);
        } else {
            tube.radius = radiusOf(at, to);
            tube.bulge = clamped(between(hash, BULGE_SALT, LEAST_BULGE, MOST_BULGE), LEAST_RADIUS - tube.radius, MOST_RADIUS - tube.radius);
        }
    }
}

void shapeVertical(ref Tube tube, ref const Vertex at, Way way, Form form) {
    tube.form = form;
    final switch (form) {
        case Form.stair:
            tube.radius = SHAFT_RADIUS;
            break;
        case Form.ramp:
            tube.radius = PIT_RADIUS;
            break;
        case Form.gully:
            tube.radius = GULLY_LONG;
            break;
        case Form.passage:
        case Form.rift:
        case Form.ledged:
            assert(false);
    }
    Helix helix = helixOf(along(at.frame, way));
    tube.start = fromAlong(way, helix.start);
    tube.turn = fromAlong(way, helix.turn);
}

void shapeEntrance(ref Tube tube, ref const Vertex at, Way way, ref const Vertex surface, ref Bed bed) {
    Entrance entrance = entranceOf(surface, bed);
    shapeVertical(tube, at, way, formOf(entrance));
    if (entrance == Entrance.adit) {
        aimAtDaylight(tube, surface);
    } else if (entrance == Entrance.gully) {
        tube.rim = gullyRimOf(surface);
    }
}

Way wayOf(Vec direction) {
    uint index = 0;
    while (index < WAY_COUNT && axisOf(WAYS[index]).dot(direction) < 0.5) {
        index += 1;
    }
    return WAYS[index];
}

Drawing stepped(Drawing pen, Way way, double cells) {
    if (cells < 0) {
        return penCarried(pen, opposite(way), -cells);
    } else {
        return penCarried(pen, way, cells);
    }
}

double gullyRimOf(ref const Vertex surface) {
    Way down = downOf(surface);
    Helix helix = helixOf(along(surface.frame, down));
    Drawing start = stepped(surface.pen, wayOf(fromAlong(down, helix.start)), -GULLY_LONG);
    Drawing lane = stepped(start, wayOf(fromAlong(down, helix.turn)), GULLY_MIDDLE);
    return clamped(lane.relief() - lane.height(), MOUTH_LOW, MOUTH_HIGH);
}

Relief reliefAround(Drawing pen, Vec up, Way u, Way v, Vec origin) {
    Relief made;
    made.origin = origin;
    made.u = axisOf(u);
    made.v = axisOf(v);
    made.up = up;
    foreach (i; 0 .. RELIEF_ROW) {
        Drawing row = stepped(pen, u, (i - RELIEF_REACH) * RELIEF_SPACING);
        foreach (j; 0 .. RELIEF_ROW) {
            Drawing at = stepped(row, v, (j - RELIEF_REACH) * RELIEF_SPACING);
            made.lift[i * RELIEF_ROW + j] = at.relief() - at.height();
        }
    }
    return made;
}

double surfaceAt(ref const Relief relief, Vec point) {
    Vec local = point.minus(relief.origin);
    double a = clamped(local.dot(relief.u) / RELIEF_SPACING + RELIEF_REACH, 0.0, RELIEF_ROW - 1.0);
    double b = clamped(local.dot(relief.v) / RELIEF_SPACING + RELIEF_REACH, 0.0, RELIEF_ROW - 1.0);
    int i = lowerOf(cast(int) floor(a), RELIEF_ROW - 2);
    int j = lowerOf(cast(int) floor(b), RELIEF_ROW - 2);
    double across = a - i;
    double along = b - j;
    double nearLow = relief.lift[i * RELIEF_ROW + j];
    double nearHigh = relief.lift[i * RELIEF_ROW + j + 1];
    double farLow = relief.lift[(i + 1) * RELIEF_ROW + j];
    double farHigh = relief.lift[(i + 1) * RELIEF_ROW + j + 1];
    double near = nearLow + (nearHigh - nearLow) * along;
    double far = farLow + (farHigh - farLow) * along;
    Vec column = relief.origin.plus(relief.u.scaled((a - RELIEF_REACH) * RELIEF_SPACING)).plus(relief.v.scaled((b - RELIEF_REACH) * RELIEF_SPACING));
    return column.dot(relief.up) + near + (far - near) * across;
}

Way levelAcross(Vec up) {
    if (fabs(up.x) < fabs(up.y)) {
        return Way.xPlus;
    } else {
        return Way.yPlus;
    }
}

Cut cutOf(Vec up, Way outward, ulong hash, double daylight, double edge) {
    Vec axis = axisOf(outward);
    return Cut(up, axis, up.rejected(axis).normalized, hash, daylight, edge);
}

double cutFloor(ref const Cut cut, double along) {
    double flat = ADIT_STOPS[0];
    return cut.daylight * smoothed(clamped((along - flat) / (cut.edge - flat), 0.0, 1.0));
}

double cutSway(ref const Cut cut, double along) {
    return CUT_SWAY * sin(2 * PI * (along / CUT_WAVE + unitOf(cut.hash, CUT_SALT)));
}

Space cutSpaceOf(ref const Cut cut, ref const Relief relief, Vec point) {
    double along = point.dot(cut.outward);
    double height = point.dot(cut.up);
    double surface = surfaceAt(relief, point);
    double floor = cutFloor(cut, along);
    if (!(along > 0) || !(height > floor) || !(height < surface + MOUTH_ROOM)) {
        return Space.rock;
    } else {
        double side = point.rejected(cut.outward).rejected(cut.lift).length;
        double half = ADIT_PATH + cutSway(cut, along);
        if (surface - floor > CUT_DEEPEST) {
            double share = side / half;
            if (share < 1 && height < floor + ADIT_TALL * sqrt(1 - share * share)) {
                return Space.air;
            } else {
                return Space.rock;
            }
        } else {
            double ground = floor;
            if (side > half) {
                ground = floor + CUT_WALL + (side - half) / CUT_SPREAD;
            }
            if (height > ground && ground < surface - LOWERED) {
                return Space.air;
            } else {
                return Space.rock;
            }
        }
    }
}

Choice floorDressed(ref const Surface ground, double depth, double patch) {
    if (depth < SOIL_DEPTH) {
        return Choice.dress(ground.cover);
    } else if (patch > RUBBLE_PATCH) {
        return Choice.dress(materials.rubble);
    } else {
        return Choice.keep();
    }
}

Choice underDressed(ref const Surface ground, double depth) {
    if (depth < SOIL_DEPTH) {
        return Choice.dress(ground.soil);
    } else {
        return Choice.keep();
    }
}

void aimAtDaylight(ref Tube tube, ref const Vertex surface) {
    Vec out_ = axisOf(daylightOf(surface).way);
    Vec aside = handed(crossed(axisOf(downOf(surface)), out_), surface, downOf(surface));
    double lead = ADIT_LEAD * 2 * PI / TURN_TREADS;
    tube.start = out_.scaled(cos(lead)).minus(aside.scaled(sin(lead)));
    tube.turn = out_.scaled(sin(lead)).plus(aside.scaled(cos(lead)));
}

double reachOf(ref const Tube tube) {
    if (tube.form == Form.rift) {
        return RIFT_TALL + tube.radius + fabs(tube.lift) + SKIN;
    } else {
        return TUBE_HEIGHT * (tube.radius + fabs(tube.bulge)) + fabs(tube.sway) + fabs(tube.lift) + SKIN;
    }
}

Tube tubeTo(ref const Vertex at, ref const Vertex to, Way way, Joint joint, ref Bed bed) {
    Tube tube;
    tube.axis = axisOf(way);
    tube.upFar = to.up;
    tube.liftNear = at.up.rejected(tube.axis);
    tube.liftFar = to.up.rejected(tube.axis);
    final switch (joint) {
        case Joint.level:
            shapePassage(tube, at, to, way);
            break;
        case Joint.climb:
            Form form = Form.ramp;
            if (unitOf(edgeHash(at.frame, way), STAIR_SALT) < tuning.stairOdds) {
                form = Form.stair;
            }
            shapeVertical(tube, at, way, form);
            tube.lid = Lid.floored;
            break;
        case Joint.entrance:
            if (isSurface(at)) {
                shapeEntrance(tube, at, way, at, bed);
            } else {
                shapeEntrance(tube, at, way, to, bed);
            }
            break;
        case Joint.none:
            assert(false);
    }
    tube.top = Top.far;
    if (at.height > to.height) {
        tube.top = Top.near;
    }
    tube.reach = reachOf(tube);
    return tube;
}

struct Helix {
    Vec start;
    Vec turn;
}

immutable Vec[4] PENTAGON_DIRECTIONS = [Vec(1, 0, 0), Vec(0, -1, 0), Vec(-1, 0, 0), Vec(0, 1, 0)];

Helix helixOf(Turtle shaft) {
    ulong[4] hashes;
    Turtle rolled = shaft;
    foreach (index; 0 .. 4) {
        hashes[index] = rolled.probeHash(SitePart.face);
        rolled = rolled.rollRight();
    }
    uint least = 0;
    foreach (index; 1 .. 4) {
        if (hashes[index] < hashes[least]) {
            least = index;
        }
    }
    uint next = (least + 1) % 4;
    uint previous = (least + 3) % 4;
    uint turn = next;
    if (hashes[previous] < hashes[next]) {
        turn = previous;
    }
    return Helix(PENTAGON_DIRECTIONS[least], PENTAGON_DIRECTIONS[turn]);
}

double bowlOf(ref const Vertex at) {
    Pen pen = at.pen.pen;
    double sinh = pen.ground[0] * pen.frame[12] + pen.ground[1] * pen.frame[13] + pen.ground[2] * pen.frame[14] - pen.ground[3] * pen.frame[15];
    double depth = asinh(sinh);
    return fabs(tanh(depth)) / 2 * depth / at.height;
}

Scene sceneAt(ref const Vertex at, ref Bed bed) {
    Scene scene;
    scene.at = at;
    scene.edge = at.frame.edgeCells();
    if (isSurface(at)) {
        scene.entrance = entranceOf(at, bed);
    } else {
        scene.bowl = bowlOf(at);
    }
    scene.triad = triadAt(at.frame);
    scene.seed = at.frame.probeHash(SitePart.vertex);
    if (!isSurface(at) && bed.mouth == Mouth.open && !isCavern(at, scene.seed)) {
        roofOver(scene, at);
    }
    scene.place = placeOf(at);
    scene.rule = themeOf(at, bed);
    if (!isSurface(at)) {
        scene.well = probeWell(at, bed);
    }
    double widest = 0;
    foreach (way; WAYS) {
        if (!isAlongWell(scene.well, way)) {
            Vertex to = neighborOf(at, way);
            Joint joint = jointOf(at, to, way, bed);
            if (joint != Joint.none) {
                Tube tube = tubeTo(at, to, way, joint, bed);
                if (isWalking(tube.form) && tube.radius + tube.bulge > widest) {
                    widest = tube.radius + tube.bulge;
                } else if (joint == Joint.entrance && !isSurface(at)) {
                    scene.landing = MaybeIndex!Tube.of(scene.count);
                }
                scene.tubes[scene.count] = tube;
                if (isWalking(tube.form)) {
                    scene.bends[scene.count] = Bends.of(tube, at.up, scene.edge);
                }
                scene.count += 1;
            }
        }
    }
    if (scene.place == Place.chamber) {
        uint band = bandOf(depthOf(at));
        double dome = widest + JUNCTION_MARGIN;
        if ((scene.count >= 3 && widest > TIGHT_JUNCTION) || unitOf(scene.seed, DOME_SALT) < tuning.chamberOdds || isOpenedBy(scene.well, bed)) {
            dome = tuning.domeSizes[band] + between(scene.seed, DOME_SALT + 1, -DOME_SPREAD, DOME_SPREAD);
        }
        if (scene.rule.dome > 0) {
            dome = scene.rule.dome;
        }
        if (scene.landing.exists || isCavern(at, scene.seed)) {
            dome = MOST_DOME;
        }
        if (dome < widest + JUNCTION_MARGIN) {
            dome = widest + JUNCTION_MARGIN;
        }
        if (dome > MOST_DOME) {
            dome = MOST_DOME;
        }
        scene.dome = dome;
        scene.domeHeight = dome * between(scene.seed, DOME_SALT + 2, LEAST_DOME_HEIGHT, MOST_DOME_HEIGHT);
        double highest = MOST_DOME - scene.bowl * dome * dome;
        if (scene.domeHeight > highest) {
            scene.domeHeight = highest;
        }
        scene.low = -SKIN;
        scene.high = MOST_DOME + SKIN;
        scene.wide = (dome + SKIN) * (dome + SKIN);
        if (!scene.landing.exists) {
            addFormations(scene);
        }
    } else {
        scene.low = MOUTH_LOW - STONE_FOOT - SKIN;
        scene.high = STONE_TOP + SKIN;
        scene.wide = MOUTH_WIDE * MOUTH_WIDE;
        shapeMouth(scene);
    }
    return scene;
}

Way[2] levelWaysOf(Way down) {
    Way[2] level;
    uint count = 0;
    foreach (way; PLUS_WAYS) {
        if (isLevelWay(way, down)) {
            level[count] = way;
            count += 1;
        }
    }
    return level;
}

void shapeMouth(ref Scene scene) {
    Way[2] level = levelWaysOf(downOf(scene.at));
    scene.relief = reliefAround(scene.at.pen, scene.at.up, level[0], level[1], Vec(0, 0, 0));
    scene.ground = scene.at.pen.surface();
    foreach (index; 0 .. RIM_WAVES) {
        scene.sways[index] = RIM_SWAYS[index] * unitOf(scene.seed, RIM_SALT + index);
        scene.phases[index] = 2 * PI * unitOf(scene.seed, RIM_SALT + RIM_WAVES + index);
    }
    double centre = clamped(surfaceAt(scene.relief, Vec(0, 0, 0)), MOUTH_LOW, MOUTH_HIGH);
    if (centre < 0) {
        scene.entry = cast(int) ceil(-centre);
    } else {
        scene.path = cast(int) floor(centre);
    }
    scene.top = -scene.entry;
    scene.neck = lowerOf(scene.entry + SINK_DIP + NECK_LIP, NECK_MOST);
    if (scene.entrance == Entrance.adit) {
        Way outward = daylightOf(scene.at).way;
        scene.cut = cutOf(scene.at.up, outward, edgeHash(scene.at.frame, outward), along(scene.at.frame, outward).forward(1).probeRelief(), scene.edge);
    }
}

double rimAt(ref const Scene scene, double turn) {
    double angle = turn * 2 * PI / TURN_TREADS;
    double rim = RIM_MEAN;
    foreach (index; 0 .. RIM_WAVES) {
        rim += scene.sways[index] * sin(RIM_LOBES[index] * angle + scene.phases[index]);
    }
    return rim;
}

double wallFloorAt(ref const Scene scene, double turn) {
    double past = turn - scene.entry;
    if (past < 0) {
        past += TURN_TREADS;
    }
    double end = TURN_TREADS - scene.path;
    if (past < SINK_DIP) {
        return scene.top - floor(past);
    } else if (past < end) {
        return scene.top - SINK_DIP + (scene.path + SINK_DIP) * (past - SINK_DIP) / (end - SINK_DIP);
    } else {
        return scene.top + TURN_TREADS - floor(past);
    }
}

bool isInGate(double turn) {
    return turn < GATE_AFTER || turn >= TURN_TREADS - GATE_BEFORE;
}

double gateRimOf(double turn, double drop) {
    if (isInGate(turn)) {
        return SINK_THROAT + SMOOTH_STEEPEST * drop / WALKED_GRADE;
    } else {
        return 0;
    }
}

double sinkFloorAt(ref const Scene scene, ref const Tube tube, Vec side, double surface) {
    double turn = turnOf(tube, side);
    double wall = lowerOf(wallFloorAt(scene, turn), surface);
    double rim = higherOf(rimAt(scene, turn), gateRimOf(turn, surface - wall));
    double reach = side.length;
    if (!(reach < rim)) {
        return surface;
    } else {
        double share = clamped((reach - SINK_THROAT) / (rim - SINK_THROAT), 0.0, 1.0);
        return wall + (surface - wall) * smoothed(share);
    }
}

enum uint ROOF_VERTICES = 1 + 4 + 4 * 3;

struct RoofProbes {
    ulong[ROOF_VERTICES] seen;
    uint count;
    double lowest = double.infinity;

    void consider(Turtle vertex) {
        ulong hash = vertex.probeHash(SitePart.vertex);
        uint index = 0;
        while (index < count && seen[index] != hash) {
            index += 1;
        }
        if (index == count) {
            seen[count] = hash;
            count += 1;
            lowest = lowerOf(lowest, vertex.probeRelief());
        }
    }
}

void roofOver(ref Scene scene, ref const Vertex at) {
    RoofProbes probes;
    probes.consider(at.frame);
    Way down = downOf(at);
    foreach (way; WAYS) {
        if (isLevelWay(way, down)) {
            Turtle beside = carried(at.frame, way);
            probes.consider(beside);
            foreach (onward; WAYS) {
                if (isLevelWay(onward, down) && onward != opposite(way)) {
                    probes.consider(carried(beside, onward));
                }
            }
        }
    }
    double lowest = probes.lowest;
    scene.skin = Skin.kept;
    scene.roof = lowest - RELIEF_SLACK - at.height - SURFACE_KEPT;
}

Vec horizontalOf(ref const Scene scene, ulong salt) {
    Vec physical = Vec(between(scene.seed, salt, -1, 1), between(scene.seed, salt + 1, -1, 1), between(scene.seed, salt + 2, -1, 1));
    return chartOf(scene.triad, physical).rejected(scene.at.up).normalized;
}

double rayDistance(Vec point, Vec axis) {
    double along = point.dot(axis);
    if (along <= 0) {
        return sqrt(point.squared);
    } else {
        return sqrt(point.minus(axis.scaled(along)).squared);
    }
}

bool isClear(ref const Scene scene, Vec floorPoint) {
    foreach (index; 0 .. scene.count) {
        Tube tube = scene.tubes[index];
        if (rayDistance(floorPoint, tube.axis) < tube.radius + tube.bulge + fabs(tube.sway) + fabs(tube.lift) + CLEARANCE) {
            return false;
        }
    }
    return true;
}

bool isClearOverhead(ref const Scene scene, Vec foot) {
    Vec floor = floorAt(scene, foot);
    double top = ceilingAt(scene, sqrt(foot.squared)) + CLEARANCE;
    foreach (index; 0 .. scene.count) {
        double height = 0;
        while (scene.tubes[index].top == Top.far && height <= top) {
            if (tubeSpace(scene, index, floor.plus(scene.at.up.scaled(height))) != Space.rock) {
                return false;
            }
            height += COLUMN_STEP;
        }
    }
    return true;
}

double ceilingAt(ref const Scene scene, double across) {
    double share = across / scene.dome;
    return scene.domeHeight * sqrt(1 - share * share);
}

Vec floorAt(ref const Scene scene, Vec foot) {
    return foot.plus(scene.at.up.scaled(scene.bowl * foot.squared));
}

void hang(ref Scene scene, ulong salt, Material material, double longest, double width) {
    Vec side = horizontalOf(scene, salt);
    double across = scene.dome * pickIn(scene.seed, salt + 3, HANG_REACH);
    Vec foot = side.scaled(across);
    if (isClearOverhead(scene, foot)) {
        double ceiling = ceilingAt(scene, across);
        double length = pickIn(scene.seed, salt + 4, HANG_LENGTH) * longest;
        if (length > ceiling - LEAST_TIP_HEIGHT) {
            length = ceiling - LEAST_TIP_HEIGHT;
        }
        if (length > 1) {
            Vec base = floorAt(scene, foot).plus(scene.at.up.scaled(ceiling + 1));
            scene.add(Formation(base, scene.at.up.scaled(-1), length + 1, width, material, Shape.cone));
        }
    }
}

void stand(ref Scene scene, ulong salt, Material material, double longest, double width) {
    Vec side = horizontalOf(scene, salt);
    double across = scene.dome * pickIn(scene.seed, salt + 3, STAND_REACH);
    Vec foot = side.scaled(across);
    if (across >= width + LEAST_STAND_ASIDE && isClear(scene, foot)) {
        double length = pickIn(scene.seed, salt + 4, STAND_LENGTH) * longest;
        if (length > ceilingAt(scene, across) - 1) {
            length = ceilingAt(scene, across) - 1;
        }
        scene.add(Formation(floorAt(scene, foot).minus(scene.at.up), scene.at.up, length + 1, width, material, Shape.cone));
    }
}

void chandelier(ref Scene scene, ulong salt) {
    Vec side = horizontalOf(scene, salt);
    double across = scene.dome * pickIn(scene.seed, salt + 3, CHANDELIER_REACH);
    Vec foot = side.scaled(across);
    if (isClearOverhead(scene, foot)) {
        double ceiling = ceilingAt(scene, across);
        double lowest = ceiling - LEAST_TIP_HEIGHT - HUB_DROP;
        Vec hub = floorAt(scene, foot).plus(scene.at.up.scaled(ceiling - HUB_DROP));
        uint arms = LEAST_ARMS + cast(uint)(unitOf(scene.seed, salt + 4) * ARM_CHOICES);
        foreach (arm; 0 .. arms) {
            ulong armSalt = salt + ARM_SALT + arm * SALT_STRIDE;
            Vec outward = horizontalOf(scene, armSalt);
            double tilt = pickIn(scene.seed, armSalt + 3, ARM_TILT);
            Vec direction = scene.at.up.scaled(-1).plus(outward.scaled(tilt)).normalized;
            double length = pickIn(scene.seed, armSalt + 4, ARM_LENGTH);
            double sinking = -direction.dot(scene.at.up);
            if (sinking * length > lowest) {
                length = lowest / sinking;
            }
            if (length > 1) {
                scene.add(Formation(hub, direction, length, pickIn(scene.seed, armSalt + 5, ARM_WIDTH), scene.rule.chandelier, Shape.cone));
            }
        }
    }
}

void crystal(ref Scene scene, ulong salt) {
    Vec side = horizontalOf(scene, salt);
    Vec across = horizontalOf(scene, salt + SALT_STRIDE);
    double height = BEAM_FLOOR + pickIn(scene.seed, salt + 3, BEAM_HEIGHT) * (scene.domeHeight - BEAM_FLOOR);
    double tilt = pickIn(scene.seed, salt + 4, BEAM_TILT);
    Vec base = floorAt(scene, side.scaled(scene.dome * BEAM_ROOT)).plus(scene.at.up.scaled(height));
    Vec direction = side.scaled(-1).plus(across.scaled(BEAM_SKEW)).plus(scene.at.up.scaled(tilt)).normalized;
    double length = pickIn(scene.seed, salt + 5, BEAM_LENGTH);
    scene.add(Formation(base, direction, length, pickIn(scene.seed, salt + 6, BEAM_WIDTH), scene.rule.beam, Shape.beam));
}

void addFormations(ref Scene scene) {
    Rules rule = *scene.rule;
    final switch (rule.formations) {
        case Formations.none:
            break;
        case Formations.icicles:
            foreach (index; 0 .. ICICLES) {
                ulong salt = FORM_SALT + index * SALT_STRIDE;
                hang(scene, salt, rule.hanging, ICICLE_LENGTH, pickIn(scene.seed, salt + 5, ICICLE_WIDTH));
            }
            break;
        case Formations.dripstone:
            foreach (index; 0 .. GLOW_HANGING) {
                hang(scene, FORM_SALT + index * SALT_STRIDE, rule.hanging, DRIPSTONE_LENGTH, DRIPSTONE_WIDTH);
            }
            foreach (index; GLOW_HANGING .. GLOW_HANGING + GLOW_STANDING) {
                stand(scene, FORM_SALT + index * SALT_STRIDE, rule.standing, DRIPSTONE_LENGTH, PILLAR_WIDTH);
            }
            break;
        case Formations.chandelier:
            uint attempt = 0;
            uint before = scene.formationCount;
            while (attempt < CHANDELIER_ATTEMPTS && scene.formationCount == before) {
                chandelier(scene, FORM_SALT + attempt * CHANDELIER_SALT_STEP);
                attempt += 1;
            }
            foreach (index; 0 .. GYPSUM_HANGING) {
                hang(scene, FORM_SALT + MARBLE_SALT + index * SALT_STRIDE, rule.hanging, MARBLE_LENGTH, MARBLE_WIDTH);
            }
            break;
        case Formations.beams:
            uint beams = LEAST_BEAMS + cast(uint)(unitOf(scene.seed, FORM_SALT) * BEAM_CHOICES);
            foreach (index; 0 .. beams) {
                crystal(scene, FORM_SALT + BEAM_SALT + index * BEAM_STRIDE);
            }
            break;
        case Formations.columns:
            foreach (index; 0 .. EMBER_STANDING) {
                stand(scene, FORM_SALT + index * SALT_STRIDE, rule.standing, BASALT_LENGTH, BASALT_WIDTH);
            }
            foreach (index; EMBER_STANDING .. EMBER_STANDING + EMBER_HANGING) {
                hang(scene, FORM_SALT + index * SALT_STRIDE, rule.hanging, DRIPSTONE_LENGTH, DRIPSTONE_WIDTH);
            }
            break;
        case Formations.pillars:
            foreach (index; 0 .. PILLARS) {
                stand(scene, FORM_SALT + index * SALT_STRIDE, rule.standing, MOST_DOME, PILLAR_WIDTH);
            }
            break;
        case Formations.roots:
            foreach (index; 0 .. ROOTS_HANGING) {
                ulong salt = FORM_SALT + index * SALT_STRIDE;
                hang(scene, salt, rule.hanging, ROOT_LENGTH, pickIn(scene.seed, salt + 5, ROOT_WIDTH));
            }
            foreach (index; ROOTS_HANGING .. ROOTS_HANGING + ROOTS_STANDING) {
                stand(scene, FORM_SALT + index * SALT_STRIDE, rule.standing, STALK_LENGTH, STALK_WIDTH);
            }
            break;
    }
}

Vec liftedAt(ref const Tube tube, Vec up, double share) {
    return mixed(tube.liftNear, tube.liftFar, share).normalized;
}

double floorHeight(ref const Tube tube, Vec point, Vec up, double edge) {
    double along = point.dot(tube.axis);
    Vec across = point.minus(tube.axis.scaled(along));
    return across.dot(liftedAt(tube, up, along / edge));
}

Vec strayAt(ref const Tube tube, Vec up, double along, double edge) {
    double share = clamped(along / edge, 0.0, 1.0);
    return tube.side.scaled(tube.sway * sin(2 * PI * share)).plus(liftedAt(tube, up, share).scaled(4 * tube.lift * share * (1 - share)));
}

Vec straightened(ref const Tube tube, Vec point, Vec up, double edge) {
    return point.minus(strayAt(tube, up, point.dot(tube.axis), edge));
}

bool isUnderRamp(ref const Scene scene, Vec point) {
    foreach (index; 0 .. scene.count) {
        Tube tube = scene.tubes[index];
        if (isWalking(tube.form) && tube.top == Top.far) {
            double along = point.dot(tube.axis);
            double reach = tube.radius + tube.bulge + 1;
            if (along > 0) {
                Vec straight = straightened(tube, point, scene.at.up, scene.edge);
                if (straight.minus(tube.axis.scaled(along)).squared < reach * reach && floorHeight(tube, straight, scene.at.up, scene.edge) < 0) {
                    return true;
                }
            }
        }
    }
    return false;
}

bool isInCorridor(ref const Tube tube, Vec point, Vec up, double edge) {
    Vec straight = straightened(tube, point, up, edge);
    double along = straight.dot(tube.axis);
    double height = floorHeight(tube, straight, up, edge);
    return straight.minus(tube.axis.scaled(along)).squared - height * height < CORRIDOR_HALF * CORRIDOR_HALF;
}

Space passageSpace(ref const Tube tube, ref const Bends bends, Vec point, Vec up, double edge) {
    double along = point.dot(tube.axis);
    double core = tube.reach - SKIN;
    if (!(point.squared - along * along < core * core)) {
        return Space.rock;
    }
    Bent bent = bends.at(tube, up, along, edge);
    Vec straight = point.minus(bent.stray);
    along = straight.dot(tube.axis);
    Vec across = straight.minus(tube.axis.scaled(along));
    double height = -1;
    if (across.squared < core * core) {
        height = across.dot(bent.lifted);
    }
    if (height < 0) {
        return Space.rock;
    } else if (tube.form == Form.rift) {
        return riftSpace(tube, across.squared - height * height, height);
    } else {
        double share = along / edge;
        double radius = bent.radius;
        double side = across.squared - height * height;
        double tall = radius * TUBE_HEIGHT;
        if (!(side / (radius * radius) + height * height / (tall * tall) < 1)) {
            return Space.rock;
        } else if (tube.form == Form.ledged && isOnLedge(across.dot(tube.side), height, share)) {
            return Space.rock;
        } else {
            return Space.air;
        }
    }
}

Space riftSpace(ref const Tube tube, double side, double height) {
    double share = height / RIFT_TALL;
    if (!(share < 1)) {
        return Space.rock;
    } else {
        double width = tube.radius * (1 - share * share * share * share);
        if (side < width * width) {
            return Space.air;
        } else {
            return Space.rock;
        }
    }
}

bool isOnLedge(double lateral, double height, double share) {
    double ledge = LEDGE_RISE * sin(PI * share);
    return lateral > LEDGE_INSET && height < ledge && height >= ledge - LEDGE_THICKNESS;
}

Vec acrossOf(ref const Tube tube, Vec point) {
    return point.minus(tube.axis.scaled(point.dot(tube.axis)));
}

bool isOnLid(ref const Tube tube, Vec across, double down) {
    return tube.lid == Lid.floored && down < LID_THICKNESS && across.squared < tube.radius * tube.radius && (across.squared < PIT_CORE * PIT_CORE || turnOf(tube, across) >= LID_FROM);
}

Space shaftSpace(ref const Tube tube, Vec across, double down) {
    double reach = across.squared;
    if (isOnLid(tube, across, down)) {
        return Space.ramp;
    }
    final switch (tube.form) {
        case Form.stair:
            if (reach >= SHAFT_RADIUS * SHAFT_RADIUS) {
                return Space.rock;
            } else if (reach < WELL_RADIUS * WELL_RADIUS) {
                return Space.air;
            } else {
                return treadSpace(tube, across, down);
            }
        case Form.ramp:
            if (reach >= PIT_RADIUS * PIT_RADIUS) {
                return Space.rock;
            } else if (reach < PIT_CORE * PIT_CORE) {
                return Space.air;
            } else {
                return rampSpace(tube, across, down);
            }
        case Form.gully:
            return gullySpace(tube, across, down);
        case Form.passage:
        case Form.rift:
        case Form.ledged:
            assert(false);
    }
}

Space tubeSpace(ref const Scene scene, uint index, Vec point) {
    const(Tube)* tube = &scene.tubes[index];
    Vec up = scene.at.up;
    double edge = scene.edge;
    double along = point.dot(tube.axis);
    if (along < 0) {
        return Space.rock;
    } else if (isWalking(tube.form)) {
        return passageSpace(*tube, scene.bends[index], point, up, edge);
    } else if (along > edge) {
        return Space.rock;
    } else {
        double down = along;
        if (tube.top == Top.far) {
            down = edge - along;
        }
        return shaftSpace(*tube, acrossOf(*tube, point), down);
    }
}

double turnOf(ref const Tube tube, Vec across) {
    double angle = atan2(across.dot(tube.turn), across.dot(tube.start));
    if (angle < 0) {
        angle += 2 * PI;
    }
    return angle / (2 * PI) * TURN_TREADS;
}

Space treadSpace(ref const Tube tube, Vec across, double down) {
    double wedge = floor(turnOf(tube, across));
    if (down >= wedge && down < wedge + TREAD_THICKNESS) {
        return Space.tread;
    } else {
        return Space.air;
    }
}

Space rampSpace(ref const Tube tube, Vec across, double down) {
    double under = down - floor(turnOf(tube, across));
    if (under - TURN_TREADS * floor(under / TURN_TREADS) < RAMP_THICKNESS) {
        return Space.ramp;
    } else {
        return Space.air;
    }
}

double gullySlope(double rim, double x, double y) {
    double half = TURN_TREADS / 2;
    if (y >= 0) {
        return (half + rim) * clamped((x + GULLY_LONG) / GULLY_RUN, 0.0, 1.0) - rim;
    } else {
        return half + half * clamped((GULLY_TURN - x) / GULLY_BACK_RUN, 0.0, 1.0);
    }
}

double gullyFloor(double rim, double x, double y) {
    return ceil(gullySlope(rim, x, y) - 0.5);
}

bool isOverGully(double x, double y) {
    return fabs(x) < GULLY_LONG && fabs(y) < GULLY_WIDE;
}

Space gullySpace(ref const Tube tube, Vec across, double down) {
    double x = across.dot(tube.start);
    double y = across.dot(tube.turn);
    if (!isOverGully(x, y)) {
        return Space.rock;
    } else {
        double floorDown = gullyFloor(tube.rim, x, y);
        if (!(down > floorDown - GULLY_HEADROOM)) {
            return Space.rock;
        } else if (down < floorDown) {
            return Space.air;
        } else if (down < floorDown + RAMP_THICKNESS) {
            return Space.ramp;
        } else {
            return Space.rock;
        }
    }
}

uint entranceTubeOf(ref const Scene scene) {
    uint index = 0;
    while (index < scene.count && isWalking(scene.tubes[index].form)) {
        index += 1;
    }
    return index;
}

double helixDown(ref const Tube tube, Vec point, double height) {
    if (height > 0) {
        return TURN_TREADS - height;
    } else {
        return higherOf(0.0, point.dot(tube.axis));
    }
}

Space sinkAt(ref const Scene scene, ref const Tube tube, Vec point, double height, double surface) {
    Vec side = acrossOf(tube, point);
    double throat = SINK_THROAT;
    if (scene.entrance == Entrance.pit && height < -scene.neck) {
        throat = PIT_RADIUS;
    }
    if (side.squared < throat * throat) {
        if (height > surface) {
            return Space.air;
        } else {
            return shaftSpace(tube, side, helixDown(tube, point, height));
        }
    } else {
        double floor = sinkFloorAt(scene, tube, side, surface);
        if (floor < surface - LOWERED && height > floor) {
            return Space.air;
        } else {
            return Space.rock;
        }
    }
}

Space laneAt(ref const Tube tube, double x, double y, double height, double surface) {
    if (!isOverGully(x, y)) {
        return Space.rock;
    } else {
        double floor = -gullyFloor(tube.rim, x, y);
        if (!(height > floor)) {
            if (height > floor - RAMP_THICKNESS && !(height > surface)) {
                return Space.ramp;
            } else {
                return Space.rock;
            }
        } else if (surface - floor < OPEN_DEEPEST || height < lowerOf(floor + GULLY_HEADROOM, surface - ROOF_KEEP)) {
            return Space.air;
        } else {
            return Space.rock;
        }
    }
}

Space bankAt(ref const Scene scene, ref const Tube tube, double x, double y, double height, double surface) {
    double lane = -gullyFloor(tube.rim, clamped(x, -GULLY_LONG, GULLY_LONG), GULLY_MIDDLE);
    if (!(surface - lane < OPEN_DEEPEST)) {
        return Space.rock;
    } else {
        double off = higherOf(0.0, fabs(y - GULLY_MIDDLE) - GULLY_MIDDLE) + higherOf(0.0, x - GULLY_LONG);
        double sway = rimAt(scene, (x + GULLY_LONG) * TURN_TREADS / (2 * GULLY_LONG)) - RIM_MEAN;
        double ground = lane + higherOf(0.0, CUT_WALL + sway) + off / CUT_SPREAD;
        if (height > ground && ground < surface - LOWERED) {
            return Space.air;
        } else {
            return Space.rock;
        }
    }
}

Space gullyAt(ref const Scene scene, ref const Tube tube, Vec point, double height, double surface) {
    Vec side = acrossOf(tube, point);
    double x = side.dot(tube.start);
    double y = side.dot(tube.turn);
    Space lane = laneAt(tube, x, y, height, surface);
    if (lane != Space.rock) {
        return lane;
    } else {
        return bankAt(scene, tube, x, y, height, surface);
    }
}

Space aditAt(ref const Scene scene, ref const Tube tube, Vec point, double height, double surface) {
    Vec side = acrossOf(tube, point);
    double along = point.dot(tube.axis);
    if (!(height > 0) && !(along < 0)) {
        Space shaft = shaftSpace(tube, side, along);
        if (shaft == Space.rock) {
            return cutSpaceOf(scene.cut, scene.relief, point);
        } else if (isBuilt(shaft) && height > surface) {
            return Space.air;
        } else {
            return shaft;
        }
    } else {
        double hall = ADIT_HALL + higherOf(0.0, rimAt(scene, turnOf(tube, side)) - RIM_MEAN);
        double tall = lowerOf(ADIT_TALL, surface - ROOF_KEEP);
        if (height > 0 && tall > 0 && side.squared / (hall * hall) + height * height / (tall * tall) < 1) {
            return Space.air;
        } else {
            return cutSpaceOf(scene.cut, scene.relief, point);
        }
    }
}

Space mouthAt(ref const Scene scene, Vec point) {
    uint index = entranceTubeOf(scene);
    double height = point.dot(scene.at.up);
    double surface = surfaceAt(scene.relief, point);
    if (index == scene.count || !(height < surface + MOUTH_ROOM)) {
        return Space.rock;
    } else {
        const(Tube)* tube = &scene.tubes[index];
        final switch (scene.entrance) {
            case Entrance.stair:
            case Entrance.pit:
                return sinkAt(scene, *tube, point, height, surface);
            case Entrance.gully:
                return gullyAt(scene, *tube, point, height, surface);
            case Entrance.adit:
                return aditAt(scene, *tube, point, height, surface);
            case Entrance.none:
                return Space.rock;
        }
    }
}

bool isOnFootPad(ref const Scene scene, Vec point, double height) {
    if (!scene.landing.exists || !(height < 0)) {
        return false;
    } else {
        Tube tube = scene.tubes[scene.landing.value];
        Vec side = acrossOf(tube, point);
        if (!(side.squared < PIT_RADIUS * PIT_RADIUS)) {
            return false;
        } else if (tube.form == Form.gully) {
            return side.dot(tube.start) < PAD_GULLY;
        } else {
            double turned = turnOf(tube, side);
            return turned >= PAD_FROM || turned < PAD_UNTIL;
        }
    }
}

bool isBuilt(Space space) {
    return space == Space.tread || space == Space.ramp;
}

Space spaceAt(ref const Scene scene, Vec point) {
    final switch (scene.place) {
        case Place.mouth:
            return mouthAt(scene, point);
        case Place.chamber:
            return chamberAt(scene, point);
    }
}

Space chamberAt(ref const Scene scene, Vec point) {
    double raw = point.dot(scene.at.up);
    double across = point.squared - raw * raw;
    double height = raw - scene.bowl * across;
    Space found = Space.rock;
    if (height >= 0 && across / (scene.dome * scene.dome) + height * height / (scene.domeHeight * scene.domeHeight) < 1) {
        found = Space.air;
    }
    Found ramped = Found.none;
    bool padded = isOnFootPad(scene, point, height);
    foreach (index; 0 .. scene.count) {
        const(Tube)* tube = &scene.tubes[index];
        Space inside = tubeSpace(scene, index, point);
        if (padded && isWalking(tube.form)) {
            inside = Space.rock;
        }
        if (isBuilt(inside)) {
            return inside;
        } else if (inside != Space.rock) {
            found = Space.air;
            if (!isWalking(tube.form) || tube.top == Top.far || isInCorridor(*tube, point, scene.at.up, scene.edge)) {
                ramped = Found.some;
            }
        }
    }
    if (found == Space.air && ramped == Found.none && isUnderRamp(scene, point)) {
        return Space.rock;
    } else {
        return found;
    }
}

bool isInside(ref const Formation formation, Vec point) {
    Vec offset = point.minus(formation.base);
    double along = offset.dot(formation.direction);
    if (along < 0 || along > formation.length) {
        return false;
    } else {
        double side = offset.squared - along * along;
        double width = formation.width;
        final switch (formation.shape) {
            case Shape.cone:
                width = formation.width * (1 - along / formation.length);
                break;
            case Shape.beam:
                double tip = (formation.length - along) / formation.width;
                if (tip < 1) {
                    width = formation.width * tip;
                }
                break;
        }
        return side < width * width;
    }
}

ulong cellKey(ref const Scene scene, Vec point) {
    Vec physical = physicalOf(scene.triad, point);
    return latticeHash(scene.seed ^ CELL_SALT, cast(long) floor(physical.x), cast(long) floor(physical.y), cast(long) floor(physical.z));
}

double patchAt(ref const Scene scene, Vec point) {
    return noiseAt(scene.seed ^ FLOOR_SALT, physicalOf(scene.triad, point), NOISE_SCALE);
}

double cellRoll(ref const Scene scene, Vec point) {
    return unitOf(cellKey(scene, point), CELL_SALT);
}

Choice floorChoice(ref const Scene scene, Vec point) {
    Rules rule = *scene.rule;
    if (patchAt(scene, point) > rule.floorThreshold) {
        return choiceOf(rule.patched);
    } else {
        return choiceOf(rule.elsewhere);
    }
}

Choice ceilingChoice(ref const Scene scene, Vec point) {
    Rules rule = *scene.rule;
    double odds = rule.ceilingOdds * (1 - rule.patchiness + rule.patchiness * patchAt(scene, point));
    double roll = cellRoll(scene, point);
    if (roll < odds) {
        return Choice.dress(rule.lit);
    } else if (roll < odds + rule.veinOdds) {
        return Choice.dress(rule.veined);
    } else {
        return Choice.keep();
    }
}

bool isInWell(ref const Scene scene, Vec point) {
    if (scene.well.found == Found.none) {
        return false;
    } else {
        Vec axis = axisOf(scene.well.up);
        double height = point.dot(axis);
        Vec side = point.minus(axis.scaled(height));
        return (height > 0 || scene.well.depth < scene.well.well.edges) && fabs(side.x) < PORT && fabs(side.y) < PORT && fabs(side.z) < PORT;
    }
}

bool isNear(ref const Tube tube, Vec point, double far) {
    double along = point.dot(tube.axis);
    return along > -SKIN && far - along * along < tube.reach * tube.reach;
}

bool isBeyond(ref const Scene scene, Vec point) {
    double far = point.squared;
    double raw = point.dot(scene.at.up);
    if (raw > scene.low && raw < scene.high && far - raw * raw < scene.wide) {
        return false;
    } else if (far < scene.beams * scene.beams) {
        return false;
    } else {
        uint index = 0;
        while (index < scene.count && !isNear(scene.tubes[index], point, far)) {
            index += 1;
        }
        return index == scene.count;
    }
}

bool isUnderSurface(ref const Scene scene, Vec point) {
    final switch (scene.skin) {
        case Skin.broken:
            return true;
        case Skin.kept:
            return point.dot(scene.at.up) < scene.roof || isInEntrance(scene, point);
    }
}

bool isInEntrance(ref const Scene scene, Vec point) {
    uint index = 0;
    while (index < scene.count && !isInShaftUp(scene, index, point)) {
        index += 1;
    }
    return index < scene.count;
}

bool isInShaftUp(ref const Scene scene, uint index, Vec point) {
    const(Tube)* tube = &scene.tubes[index];
    return !isWalking(tube.form) && tube.lid == Lid.open && tube.top == Top.far && tubeSpace(scene, index, point) != Space.rock;
}

Choice choiceAt(ref const Scene scene, ref SpaceGrid grid, Vec point) {
    if (isBeyond(scene, point) || isInWell(scene, point) || !isUnderSurface(scene, point)) {
        return Choice.keep();
    } else {
        return chosenAt(scene, grid, point);
    }
}

bool hasStones(Entrance entrance) {
    return entrance == Entrance.stair || entrance == Entrance.pit;
}

Choice stoneAt(ref const Scene scene, Vec point) {
    double raw = point.dot(scene.at.up);
    double inner = STONE_RING - STONE_REACH;
    uint shaft = entranceTubeOf(scene);
    if (shaft == scene.count || !hasStones(scene.entrance) || point.squared - raw * raw < inner * inner) {
        return Choice.keep();
    } else {
        const(Tube)* tube = &scene.tubes[shaft];
        Vec gate = tube.start;
        uint stones = LEAST_STONES + cast(uint)(unitOf(scene.seed, STONE_SALT) * STONE_CHOICES);
        foreach (index; 0 .. stones) {
            ulong salt = STONE_SALT + 1 + index * SALT_STRIDE;
            Vec side = horizontalOf(scene, salt);
            Vec centre = side.scaled(STONE_RING);
            Vec offset = point.minus(centre);
            double height = offset.dot(scene.at.up);
            double ground = sinkFloorAt(scene, *tube, acrossOf(*tube, centre), surfaceAt(scene.relief, centre));
            Spread tall = STONE_HEIGHT;
            if (index == 0) {
                tall = MARKER_HEIGHT;
            }
            double top = clamped(ground + pickIn(scene.seed, salt + 3, tall), ground, STONE_TOP);
            if (side.dot(gate) < STONE_GATE && offset.squared - height * height < STONE_REACH * STONE_REACH && height > ground - STONE_FOOT && height < top) {
                if (height >= top - 1 || (index == 0 && height >= top - MARKER_LIT)) {
                    return Choice.of(materials.opening.lit);
                } else {
                    return Choice.of(materials.stair);
                }
            }
        }
        return Choice.keep();
    }
}

struct Cell3 {
    int x;
    int y;
    int z;

    Vec center() const {
        return centerOf(x, y, z);
    }

    Cell3 offset(Cell3 by, int sign) const {
        return Cell3(x + sign * by.x, y + sign * by.y, z + sign * by.z);
    }
}

Cell3 cellOf(Vec point) {
    return Cell3(cast(int) floor(point.x), cast(int) floor(point.y), cast(int) floor(point.z));
}

Cell3 nearestStep(Vec up) {
    if (fabs(up.x) >= fabs(up.y) && fabs(up.x) >= fabs(up.z)) {
        return Cell3(signOf(up.x), 0, 0);
    } else if (fabs(up.y) >= fabs(up.z)) {
        return Cell3(0, signOf(up.y), 0);
    } else {
        return Cell3(0, 0, signOf(up.z));
    }
}

int signOf(double value) {
    if (value < 0) {
        return -1;
    } else {
        return 1;
    }
}

struct SpaceGrid {
    Slab slab;
    Cell3 up;
    ubyte[MOST_ROW * MOST_ROW * MOST_ROW] known;
    ubyte[MOST_ROW * MOST_ROW * MOST_ROW] caveAir;

    static SpaceGrid of(ref const Scene scene, Slab slab) {
        SpaceGrid grid;
        grid.slab = slab;
        grid.up = nearestStep(scene.at.up);
        return grid;
    }

    bool isInside(Cell3 cell) const {
        return cell.x >= slab.x.low && cell.x <= slab.x.high && cell.y >= slab.y.low && cell.y <= slab.y.high && cell.z >= slab.z.low && cell.z <= slab.z.high;
    }

    size_t indexOf(Cell3 cell) const {
        return ((cell.z - slab.z.low) * MOST_ROW + (cell.y - slab.y.low)) * MOST_ROW + (cell.x - slab.x.low);
    }

    Space spaceOf(ref const Scene scene, Cell3 cell) {
        if (!isInside(cell)) {
            return spaceAt(scene, cell.center());
        } else {
            size_t index = indexOf(cell);
            if (known[index] == 0) {
                known[index] = cast(ubyte)(spaceAt(scene, cell.center()) + 1);
            }
            return cast(Space)(known[index] - 1);
        }
    }

    bool isCaveAir(ref const Scene scene, Cell3 cell) {
        if (!isInside(cell)) {
            return isUnderSurface(scene, cell.center()) && spaceOf(scene, cell) == Space.air;
        } else {
            size_t index = indexOf(cell);
            if (caveAir[index] == Openness.closed + 1 || caveAir[index] == Openness.open + 1) {
                return caveAir[index] == Openness.open + 1;
            } else {
                Openness judged = Openness.closed;
                if (isUnderSurface(scene, cell.center()) && spaceOf(scene, cell) == Space.air) {
                    judged = Openness.open;
                }
                caveAir[index] = cast(ubyte)(judged + 1);
                return judged == Openness.open;
            }
        }
    }
}

Choice chosenAt(ref const Scene scene, ref SpaceGrid grid, Vec point) {
    final switch (scene.place) {
        case Place.chamber:
            return carvedAt(scene, grid, point);
        case Place.mouth:
            Choice stone = stoneAt(scene, point);
            if (stone.painting == Painting.painted) {
                return stone;
            } else {
                return carvedAt(scene, grid, point);
            }
    }
}

Choice carvedAt(ref const Scene scene, ref SpaceGrid grid, Vec point) {
    Cell3 cell = cellOf(point);
    Space here = grid.spaceOf(scene, cell);
    final switch (here) {
        case Space.tread:
            return Choice.of(materials.stair);
        case Space.ramp:
            return Choice.of(materials.rubble);
        case Space.air:
            foreach (index; 0 .. scene.formationCount) {
                if (isInside(scene.formations[index], point)) {
                    return Choice.dress(scene.formations[index].material);
                }
            }
            return Choice.of(Material.none);
        case Space.rock:
            foreach (index; 0 .. scene.formationCount) {
                if (scene.formations[index].shape == Shape.beam && isInside(scene.formations[index], point)) {
                    return Choice.dress(scene.formations[index].material);
                }
            }
            return rockAt(scene, grid, cell, point);
    }
}

Choice rockAt(ref const Scene scene, ref SpaceGrid grid, Cell3 cell, Vec point) {
    Cell3 above = cell.offset(grid.up, 1);
    final switch (scene.place) {
        case Place.chamber:
            if (grid.isCaveAir(scene, above)) {
                return floorChoice(scene, point);
            } else if (grid.isCaveAir(scene, cell.offset(grid.up, -1))) {
                return ceilingChoice(scene, point);
            } else {
                return Choice.keep();
            }
        case Place.mouth:
            double depth = surfaceAt(scene.relief, point) - point.dot(scene.at.up) - 0.5;
            if (grid.isCaveAir(scene, above)) {
                return floorDressed(scene.ground, depth, patchAt(scene, point));
            } else if (grid.spaceOf(scene, above) == Space.rock && grid.isCaveAir(scene, above.offset(grid.up, 1))) {
                return underDressed(scene.ground, depth);
            } else {
                return Choice.keep();
            }
    }
}

void paintEnd(Turtle frame, Way own, ref Bed bed) {
    Drawing pen = frame.openPen();
    double height = pen.height();
    double edge = frame.edgeCells();
    if (height < SURFACE_BAND && height > -(bed.bottom + 1) * edge) {
        Triad triad = triadAt(frame);
        if (isOwnedBy(triad, own)) {
            Vertex at = vertexAt(frame, pen);
            if (isOpenVertex(at, bed)) {
                Scene scene = sceneAt(at, bed);
                Slab slab = slabAt(frame, own);
                SpaceGrid grid = SpaceGrid.of(scene, slab);
                Choice choose(Vec point) {
                    return choiceAt(scene, grid, point);
                }
                emit!choose(slab);
            }
        }
    }
}

void tile(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Memo memo;
    Bed bed = Bed.ofGround(cast(const(Root)*) data, *risen, &memo);
    if (bed.mouth != Mouth.none) {
        Turtle start = Turtle(api, site);
        paintEnd(start, Way.zPlus, bed);
        paintEnd(start.forward(1), Way.zMinus, bed);
    }
    if (bed.mouth != Mouth.none) {
        Turtle start = Turtle(api, site);
        Lie lie = lieOf(start);
        Well kind = wellUnder(risen.tag);
        Found sunk = well(start, lie, kind, bed);
        if (bed.mouth == Mouth.open) {
            if (sunk == Found.none) {
                drain(start, lie, bed, materials.drain);
            }
            gallery(start, lie, bed);
            mouth(start, lie, bed);
            adits(start, lie, bed);
            wellMouth(start, lie, kind, bed);
        }
    }
}

void adits(Turtle start, Lie lie, ref Bed bed) {
    double edge = start.edgeCells();
    if (fabs(lie.near) < WELL_SLACK * edge && fabs(lie.far) < WELL_SLACK * edge) {
        Turtle back = start.forward(1).pitchUp().pitchUp();
        if (isAditToward(start, back, bed)) {
            adit(start, back.probeRelief());
        }
        if (isAditToward(back, start, bed)) {
            adit(back, start.probeRelief());
        }
    }
}

bool isAditToward(Turtle from, Turtle outward, ref Bed bed) {
    ulong hash = from.probeHash(SitePart.vertex);
    if (!((hash == bed.root.spawn || unitOf(hash, ADIT_SALT) < tuning.aditOdds) && isDaylightAt(outward.probeRelief()))) {
        return false;
    } else {
        Vertex at = vertexAt(from, from.openPen());
        if (entranceOf(at, bed) != Entrance.adit) {
            return false;
        } else {
            return along(at.frame, daylightOf(at).way).forward(1).probeHash(SitePart.vertex) == outward.probeHash(SitePart.vertex);
        }
    }
}

void adit(Turtle from, double daylight) {
    Drawing pen = from.openPen();
    int edge = from.edgeCells();
    Vec up = upOf(pen);
    Cut cut = cutOf(up, Way.zPlus, from.probeHash(SitePart.edge), daylight, edge);
    Relief relief = reliefAround(pen.forward(edge), up, Way.zPlus, levelAcross(up), Vec(0, 0, edge));
    Surface ground = pen.forward(edge).surface();
    Cell3 step = nearestStep(up);
    Span column = from.column();
    Slab slab = Slab(from, column, column, Span(edge / 2, edge - 1));
    Choice choose(Vec point) {
        return approachAt(cut, relief, ground, step, point);
    }
    emit!choose(slab);
}

Choice approachAt(ref const Cut cut, ref const Relief relief, ref const Surface ground, Cell3 step, Vec point) {
    Vec rise = Vec(step.x, step.y, step.z);
    Vec above = point.plus(rise);
    double depth = surfaceAt(relief, point) - point.dot(cut.up) - 0.5;
    if (cutSpaceOf(cut, relief, point) == Space.air) {
        return Choice.of(Material.none);
    } else if (cutSpaceOf(cut, relief, above) == Space.air) {
        return floorDressed(ground, depth, noiseAt(cut.hash ^ FLOOR_SALT, point, NOISE_SCALE));
    } else if (cutSpaceOf(cut, relief, above.plus(rise)) == Space.air) {
        return underDressed(ground, depth);
    } else {
        return Choice.keep();
    }
}

bool isGalleryEnd(Turtle vertex, double height) {
    double edge = vertex.edgeCells();
    double depth = -height / edge;
    double crust = vertex.probeCrust();
    return crust < double.infinity && depth >= GALLERY_DEPTH && depth <= crust - ROCK_MARGIN;
}

void gallery(Turtle start, Lie lie, ref Bed bed) {
    double edge = start.edgeCells();
    if (unitOf(start.probeHash(SitePart.line), GALLERY_SALT) < tuning.galleryOdds && fabs(lie.far - lie.near) < GALLERY_GRADE * edge && isGalleryEnd(start, lie.near) && isGalleryEnd(start.forward(1), lie.far)) {
        tunnel(start, bed);
    }
}

void mouth(Turtle start, Lie lie, ref Bed bed) {
    double edge = start.edgeCells();
    Turtle end = start.forward(1);
    if (unitOf(start.probeHash(SitePart.edge), MOUTH_SALT) < tuning.mouthOdds && fabs(lie.far - lie.near) < GALLERY_GRADE * edge && (isMouthFrom(start, end, lie.far, bed) || isMouthFrom(end, start, lie.near, bed))) {
        tunnel(start, bed);
    }
}

bool isWellAt(Turtle vertex, ref Bed bed) {
    Vertex at = vertexAt(vertex, vertex.openPen());
    return probeWell(at, bed).found == Found.some;
}

bool isMouthFrom(Turtle chamber, Turtle open, double openHeight, ref Bed bed) {
    if (!isInOpen(open, openHeight)) {
        return false;
    } else {
        Vertex at = vertexAt(chamber, chamber.openPen());
        return isOpenVertex(at, bed);
    }
}

void tunnel(Turtle start, ref Bed bed) {
    Span along = Span(0, start.edgeCells() - 1);
    if (isWellAt(start, bed)) {
        along.low = PORT;
    }
    if (isWellAt(start.forward(1).rebased(), bed)) {
        along.high -= PORT;
    }
    start.replace(Material.none, boxOf(GALLERY_WIDE, GALLERY_NARROW, along));
    start.replace(Material.none, boxOf(GALLERY_NARROW, GALLERY_WIDE, along));
}

bool isInOpen(Turtle vertex, double height) {
    double edge = vertex.edgeCells();
    return height < -(vertex.probeCrust() * edge + DRAIN_CLEAR);
}

void drain(Turtle start, Lie lie, ref Bed bed, Material stair) {
    double edge = start.edgeCells();
    double near = lie.near;
    double far = lie.far;
    if (fabs(fabs(far - near) - edge) < VERTICAL_SLACK && near < -SURFACE_BAND && far < -SURFACE_BAND) {
        Turtle top = start;
        Turtle bottom = start.forward(1);
        double topHeight = near;
        double bottomHeight = far;
        if (far > near) {
            top = start.forward(1).pitchUp().pitchUp();
            bottom = start;
            topHeight = far;
            bottomHeight = near;
        }
        ulong hash = start.probeHash(SitePart.edge);
        if (unitOf(hash, DRAIN_SALT) < tuning.drainOdds && isInOpen(bottom, bottomHeight)) {
            Vertex upper = vertexAt(top, top.openPen());
            if (isOpenVertex(upper, bed)) {
                if (unitOf(hash, DRAIN_SALT + 1) < tuning.drainStairOdds) {
                    stairDown(Flight(top, Winding.straight), 0, stair, WellShape.spiral);
                } else {
                    Span chute = Span(-CHUTE_HALF, CHUTE_HALF - 1);
                    top.paint(Material.none, boxOf(chute, chute, Span(0, cast(int) edge - DRAIN_SHORT)));
                }
                landing(top, stair, Onward.ends);
            }
        }
    }
}

Found well(Turtle start, Lie lie, ref const Well kind, ref Bed bed) {
    WellSegment segment = wellSegmentOf(start, lie);
    if (segment.found == Found.none || !isOnPlane(segment.mouth) || !isWellMouth(segment.mouth, bed)) {
        return Found.none;
    } else {
        WellDepth depth = wellDepthOf(segment.mouth, bed);
        if (segment.above < depth.edges) {
            sink(segment.mouth, segment.above, depth, kind, bed);
            return Found.some;
        } else if (isTrunkMouth(segment.mouth) && isTrunkLevel(segment.mouth, segment.above + 1)) {
            trunk(segment.mouth, segment.above, kind, bed);
            return Found.some;
        } else {
            return Found.none;
        }
    }
}

enum Onward : ubyte {
    ends,
    continues,
}

Onward onwardBelow(Turtle mouth, int level) {
    Turtle below = flightAt(mouth).frame.forward(level).rebased();
    WellSegment next = wellSegmentOf(below, lieOf(below));
    if (next.found == Found.some && next.above == level && isTrunkMouth(next.mouth) && isTrunkLevel(next.mouth, level + 1)) {
        return Onward.continues;
    } else {
        return Onward.ends;
    }
}

void sink(Turtle mouth, int above, WellDepth depth, ref const Well kind, ref Bed bed) {
    Flight flight = flightAt(mouth);
    WellShape shape = shapeOf(mouth, bed);
    Material stair = stairOf(kind, shape);
    Turtle top = flight.frame.forward(above);
    stairDown(flight, above, stair, shape);
    lining(top, kind, liningOf(kind, bed, above, top.edgeCells()));
    if (above == depth.edges - 1 && depth.bottom == Bottom.landing) {
        landing(top, stair, onwardBelow(mouth, depth.edges));
    }
}

void trunk(Turtle mouth, int above, ref const Well kind, ref Bed bed) {
    Flight flight = flightAt(mouth);
    WellShape shape = shapeOf(mouth, bed);
    Material stair = stairOf(kind, shape);
    stairDown(flight, above, stair, shape);
    landing(flight.frame.forward(above), stair, onwardBelow(mouth, above + 1));
}

void landing(Turtle top, Material stair, Onward onward) {
    int last = top.edgeCells() - 1;
    Span level = Span(last, last);
    Span deck = Span(-LANDING_HALF, LANDING_HALF - 1);
    final switch (onward) {
        case Onward.ends:
            top.paint(stair, boxOf(deck, deck, level));
            break;
        case Onward.continues:
            Span port = Span(-PORT, PORT - 1);
            top.paint(stair, boxOf(Span(-LANDING_HALF, -PORT - 1), deck, level));
            top.paint(stair, boxOf(Span(PORT, LANDING_HALF - 1), deck, level));
            top.paint(stair, boxOf(port, Span(-LANDING_HALF, -PORT - 1), level));
            top.paint(stair, boxOf(port, Span(PORT, LANDING_HALF - 1), level));
            break;
    }
}

void wellMouth(Turtle start, Lie lie, ref const Well kind, ref Bed bed) {
    MouthAbove mouth = mouthAbove(start, lie);
    if (mouth.found == Found.some && isWellMouth(mouth.up, bed)) {
        Turtle up = mouth.up;
        int ground = cast(int) ceil(up.probeRelief());
        Turtle column = settled(up);
        Span port = Span(-PORT, PORT - 1);
        column.paint(Material.none, boxOf(port, port, Span(0, ground + WELL_ROOM)));
        lining(column, kind, Span(0, ground - 1));
        stairUp(up, ground, kind, bed);
    }
}

void stairUp(Turtle up, int ground, ref const Well kind, ref Bed bed) {
    Turtle mouth = up.pitchUp().pitchUp();
    Flight flight = flightAt(mouth);
    WellShape shape = shapeOf(mouth, bed);
    Material stair = stairOf(kind, shape);
    Turtle turned = flight.frame.pitchUp().pitchUp();
    foreach (height; 1 .. ground + 1) {
        Tread tread = wound(treadOf(shape, -height), flight.winding);
        turned.paint(stair, boxOf(tread.x, negated(tread.y), Span(height - 1, height - 1)));
    }
    final switch (shape) {
        case WellShape.spiral:
            if (ground > 0) {
                Span newel = Span(-1, 0);
                turned.paint(stair, boxOf(newel, newel, Span(0, ground - 1)));
            }
            break;
        case WellShape.square:
            break;
    }
}

Span liningOf(ref const Well kind, ref Bed bed, int above, int edge) {
    if (above >= WELL_EDGES || (bed.mouth == Mouth.open && above > 0)) {
        return Span(0, -1);
    } else {
        return Span(higherOf(0, kind.liningBelow - above * edge), edge - 1);
    }
}

WellShape shapeOf(Turtle mouth, ref Bed bed) {
    if (bed.mouth == Mouth.open && unitOf(mouth.probeHash(SitePart.vertex), WELL_SALT) < tuning.squareWellOdds) {
        return WellShape.square;
    } else {
        return WellShape.spiral;
    }
}

Material stairOf(ref const Well kind, WellShape shape) {
    final switch (shape) {
        case WellShape.spiral:
            return kind.stair;
        case WellShape.square:
            return materials.drain;
    }
}

void lining(Turtle top, ref const Well kind, Span z) {
    if (z.low <= z.high) {
        Span across = Span(-PORT - 1, PORT);
        foreach (side; LINING_SIDES) {
            Span wall = Span(side, side);
            top.replace(kind.lining, boxOf(wall, across, z));
            top.replace(kind.lining, boxOf(across, wall, z));
        }
    }
}

void stairDown(Flight flight, int above, Material stair, WellShape shape) {
    Turtle top = flight.frame.forward(above);
    int edge = top.edgeCells();
    int descended = above * edge;
    Span port = Span(-PORT, PORT - 1);
    Span whole = Span(0, edge - 1);
    top.paint(Material.none, boxOf(port, port, whole));
    final switch (shape) {
        case WellShape.spiral:
            Span newel = Span(-1, 0);
            top.paint(stair, boxOf(newel, newel, whole));
            break;
        case WellShape.square:
            break;
    }
    int treads = treadsOf(shape);
    foreach (index; 0 .. treads) {
        Tread tread = wound(treadOf(shape, index), flight.winding);
        top.paint(stair, boxOf(tread.x, tread.y, whole), Rhythm(treads, floorMod(index - descended, treads), 1));
    }
}

int treadsOf(WellShape shape) {
    final switch (shape) {
        case WellShape.spiral:
            return WELL_TREADS;
        case WellShape.square:
            return SQUARE_TREADS;
    }
}

Tread treadOf(WellShape shape, int index) {
    final switch (shape) {
        case WellShape.spiral:
            return wellTreadAt(index);
        case WellShape.square:
            return treadAround(SQUARE_INNER, PORT - SQUARE_INNER, SQUARE_SIDES, index);
    }
}

void flightStops(Turtle mouth, WellShape shape, int edges) {
    Flight flight = flightAt(mouth);
    foreach (step; 0 .. edges * mouth.edgeCells()) {
        Tread tread = wound(treadOf(shape, step), flight.winding);
        flight.frame.stop(middle(tread.x), middle(tread.y), step);
    }
}

void carve(const(Api)* api) {
    Root root;
    api.tileEdges(api, &tile, &root, Root.sizeof);
    api.edgeCeiling(api, SURFACE_BAND);
}

void layCaves(const(Api)* api, KindTag ground, double depth) {
    api.under(api, ground, LOOK, depth, tuning.loadRadius);
}

void underlie(const(Api)* api) {
    carve(api);
    api.ports(api, tuning.portOdds);
    layCaves(api, KindTag.init, SEALED_UNDER);
}

struct Entry {
    Vertex surface;
    Way down;
    Ways branches;
    Found found;
}

Way downOf(ref const Vertex at) {
    Way lowest = Way.zPlus;
    foreach (way; WAYS) {
        if (at.up.dot(axisOf(way)) < at.up.dot(axisOf(lowest))) {
            lowest = way;
        }
    }
    return lowest;
}

Entry entryAt(Turtle frame) {
    Vertex surface = vertexAt(frame, frame.openPen());
    return entryUnder(surface);
}

Entry entryUnder(ref const Vertex surface) {
    Entry entry;
    entry.surface = surface;
    entry.down = downOf(entry.surface);
    Vertex bottom = neighborOf(entry.surface, entry.down);
    Memo memo;
    Bed bed = Bed.ofSurface(null, &memo);
    if (isOpenVertex(bottom, bed)) {
        foreach (way; WAYS) {
            if (isLevelWay(way, entry.down)) {
                Vertex child = neighborOf(bottom, way);
                if (child.height < bottom.height && jointOf(bottom, child, way, bed) == Joint.level) {
                    entry.branches.items[entry.branches.count] = way;
                    entry.branches.count += 1;
                    entry.found = Found.some;
                }
            }
        }
    }
    return entry;
}

Entry clearEntryAt(Turtle frame, ref const Hashes blocked) {
    Entry entry = entryAt(frame);
    if (entry.found == Found.some) {
        bool taken = blocked.contains(frame.probeHash(SitePart.vertex));
        if (!taken) {
            taken = frame.probeRising().exists;
        }
        if (taken) {
            entry.found = Found.none;
        }
    }
    return entry;
}

bool isAditSite(Turtle frame) {
    Vertex at = vertexAt(frame, frame.openPen());
    return isSurface(at) && frame.probeRelief() >= ADIT_RELIEF && !frame.probeRising().exists && hasDaylightBeside(at);
}

Entry mouthNear(Turtle start, ref const Root root, Entrance kind) {
    if (kind != Entrance.adit) {
        return entryNear(start, root.blocked);
    } else {
        Turtle[MOST_ADIT_SITES] sites;
        sites[0] = start;
        uint count = 1;
        uint next = 0;
        Entry found;
        while (found.found == Found.none && next < count) {
            if (isAditSite(sites[next])) {
                found = clearEntryAt(sites[next], root.blocked);
            }
            if (count + 3 <= MOST_ADIT_SITES) {
                Turtle ahead = sites[next].forward(1);
                sites[count] = ahead;
                sites[count + 1] = ahead.left();
                sites[count + 2] = ahead.right();
                count += 3;
            }
            next += 1;
        }
        return found;
    }
}

Entry entryNear(Turtle start, ref const Hashes blocked) {
    Turtle frame = start;
    Entry entry = clearEntryAt(frame, blocked);
    uint tries = 1;
    while (entry.found == Found.none && tries < MOST_ENTRY_TRIES) {
        frame = frame.forward(1);
        if (tries % 3 == 0) {
            frame = frame.right();
        }
        entry = clearEntryAt(frame, blocked);
        tries += 1;
    }
    return entry;
}

struct Stop {
    Turtle site;
    Spot spot;
}

struct Stops {
    Stop[MOST_STOPS] items;
    uint count;

    void add(Turtle site, double x, double y, double z) {
        assert(count < MOST_STOPS);
        items[count] = Stop(site, Spot(cast(float) x, cast(float) y, cast(float) z));
        count += 1;
    }
}

Vec onCircle(Helix helix, double radius, double angle) {
    return helix.start.scaled(radius * cos(angle)).plus(helix.turn.scaled(radius * sin(angle)));
}

double wedgeAngle(double wedge) {
    return (wedge + 0.5) * 2 * PI / TURN_TREADS;
}

Vec toAlong(Way way, Vec chart) {
    Vec x = fromAlong(way, Vec(1, 0, 0));
    Vec y = fromAlong(way, Vec(0, 1, 0));
    Vec z = fromAlong(way, Vec(0, 0, 1));
    return Vec(chart.dot(x), chart.dot(y), chart.dot(z));
}

double angleOf(Helix helix, Way down, Way way) {
    Vec branch = toAlong(down, axisOf(way));
    double angle = atan2(branch.dot(helix.turn), branch.dot(helix.start));
    if (angle < 0) {
        return angle + 2 * PI;
    } else {
        return angle;
    }
}

Vec passageStop(ref const Tube tube, Vec up, Way way, int cell, double edge) {
    Vec aside = toAlong(way, strayAt(tube, up, cell, edge));
    return aside.plus(Vec(0, 0, cell));
}

bool isHoled(ref const Vertex at, ref Bed bed) {
    uint index = 0;
    while (index < WAY_COUNT && !isShaftDown(at, WAYS[index], bed)) {
        index += 1;
    }
    return index < WAY_COUNT;
}

bool isShaftDown(ref const Vertex at, Way way, ref Bed bed) {
    Vertex to = neighborOf(at, way);
    return to.height < at.height && jointOf(at, to, way, bed) == Joint.climb;
}

Way clearestBranch(ref const Entry entry, ref const Vertex bottom, Helix helix, ref Bed bed) {
    Way branch = entry.branches.items[0];
    double best = double.infinity;
    foreach (way; entry.branches.items[0 .. entry.branches.count]) {
        Vertex child = neighborOf(bottom, way);
        double score = fabs(angleOf(helix, entry.down, way) - PI);
        if (isHoled(child, bed)) {
            score += 2 * PI;
        }
        if (score < best) {
            best = score;
            branch = way;
        }
    }
    return branch;
}

void descentStops(ref Stops stops, ref const Entry entry, ref const Tube tube, Helix helix, Entrance entrance) {
    Turtle shaft = along(entry.surface.frame, entry.down);
    final switch (entrance) {
        case Entrance.stair:
            Vec rim = onCircle(helix, RIM_STOP, wedgeAngle(0));
            stops.add(shaft, rim.x, rim.y, 0);
            foreach (tread; 0 .. TURN_TREADS) {
                Vec at = onCircle(helix, TREAD_MIDDLE, wedgeAngle(tread));
                stops.add(shaft, at.x, at.y, tread);
            }
            break;
        case Entrance.pit:
            Vec rim = onCircle(helix, RIM_STOP, wedgeAngle(0));
            stops.add(shaft, rim.x, rim.y, 0);
            foreach (tread; 0 .. TURN_TREADS) {
                Vec at = onCircle(helix, RAMP_MIDDLE, wedgeAngle(tread));
                stops.add(shaft, at.x, at.y, tread);
            }
            break;
        case Entrance.adit:
            Way out_ = daylightOf(entry.surface).way;
            foreach (cell; ADIT_STOPS) {
                stops.add(along(entry.surface.frame, out_), 0, 0, cell);
            }
            Vec aim = toAlong(entry.down, tube.start);
            Vec side = toAlong(entry.down, tube.turn);
            foreach (tread; 1 .. TURN_TREADS) {
                Vec at = onCircle(Helix(aim, side), RAMP_MIDDLE, wedgeAngle(tread));
                stops.add(shaft, at.x, at.y, tread);
            }
            break;
        case Entrance.gully:
            double top = gullyFloor(tube.rim, -GULLY_LONG - 0.5, GULLY_STOPS[0].y);
            Vec rim = helix.start.scaled(-GULLY_LONG - 0.5).plus(helix.turn.scaled(GULLY_STOPS[0].y));
            stops.add(shaft, rim.x, rim.y, top);
            foreach (stop; GULLY_STOPS) {
                Vec at = helix.start.scaled(stop.x).plus(helix.turn.scaled(stop.y));
                stops.add(shaft, at.x, at.y, gullyFloor(tube.rim, stop.x, stop.y));
            }
            break;
        case Entrance.none:
            assert(false);
    }
}

void route(ref const Entry entry, ref const Root root) {
    Turtle shaft = along(entry.surface.frame, entry.down);
    int edge = shaft.edgeCells();
    Memo memo;
    Bed bed = Bed.ofSurface(&root, &memo);
    Vertex bottom = neighborOf(entry.surface, entry.down);
    Entrance entrance = entranceOf(entry.surface, bed);
    Tube way = tubeTo(entry.surface, bottom, entry.down, Joint.entrance, bed);
    Helix helix = Helix(toAlong(entry.down, way.start), toAlong(entry.down, way.turn));
    Stops stops;
    descentStops(stops, entry, way, helix, entrance);
    if (entrance == Entrance.gully) {
        Vec leaving = helix.start.scaled(-GULLY_LONG + 0.5);
        stops.add(shaft, leaving.x, leaving.y, edge);
    } else {
        Vec foot = onCircle(helix, RAMP_MIDDLE, wedgeAngle(0));
        stops.add(shaft, foot.x, foot.y, edge);
        stops.add(shaft, 0, 0, edge);
    }
    Way branch = clearestBranch(entry, bottom, helix, bed);
    Vertex child = neighborOf(bottom, branch);
    Tube passage = tubeTo(bottom, child, branch, Joint.level, bed);
    Turtle tube = along(bottom.frame, branch);
    foreach (cell; TUBE_STOPS) {
        Vec at = passageStop(passage, bottom.up, branch, cell, edge);
        stops.add(tube, at.x, at.y, at.z);
    }
    foreach (index; 0 .. stops.count) {
        Stop stop = stops.items[index];
        stop.site.stop(stop.spot.x, stop.spot.y, stop.spot.z);
    }
    foreach_reverse (index; 0 .. stops.count - 1) {
        Stop stop = stops.items[index];
        stop.site.stop(stop.spot.x, stop.spot.y, stop.spot.z);
    }
}

struct Descent {
    Vertex at;
    uint parent;
    Way way;
    ulong hash;
}

bool isReached(const(Descent)[] reached, ulong hash) {
    size_t index = 0;
    while (index < reached.length && reached[index].hash != hash) {
        index += 1;
    }
    return index < reached.length;
}

bool isRoutedTo(ref const Vertex at, ref const Vertex child, Way way, ref Bed bed) {
    Joint joint = jointOf(at, child, way, bed);
    return joint == Joint.level || (joint != Joint.none && child.height < at.height);
}

bool hasChuteBelow(ref const Vertex at, ref Bed bed) {
    Turtle down = along(at.frame, downOf(at));
    Lie lie = lieOf(down);
    double edge = down.edgeCells();
    ulong hash = down.probeHash(SitePart.edge);
    if (!(fabs(fabs(lie.far - lie.near) - edge) < VERTICAL_SLACK && lie.near < -SURFACE_BAND && lie.far < -SURFACE_BAND && lie.far < lie.near)) {
        return false;
    } else if (!(unitOf(hash, DRAIN_SALT) < tuning.drainOdds) || unitOf(hash, DRAIN_SALT + 1) < tuning.drainStairOdds) {
        return false;
    } else {
        return isInOpen(down.forward(1), lie.far) && keepsInRock(at, at.frame.probeHash(SitePart.vertex), bed) && probeWell(at, bed).found == Found.none && isOpenVertex(at, bed);
    }
}

void helixStops(Turtle link, double middle, bool first) {
    Helix helix = helixOf(link);
    if (first) {
        Vec rim = onCircle(helix, RIM_STOP, wedgeAngle(0));
        link.stop(rim.x, rim.y, 0);
    }
    foreach (tread; 0 .. TURN_TREADS) {
        Vec on = onCircle(helix, middle, wedgeAngle(tread));
        link.stop(on.x, on.y, tread);
    }
}

void gullyStops(Turtle link, ref const Tube tube, Way way) {
    Helix helix = helixOf(link);
    foreach (index; 0 .. GULLY_STOPS.length) {
        Vec at = helix.start.scaled(GULLY_STOPS[index].x).plus(helix.turn.scaled(GULLY_STOPS[index].y));
        link.stop(at.x, at.y, gullyFloor(tube.rim, GULLY_STOPS[index].x, GULLY_STOPS[index].y));
    }
}

void linkStops(ref const Vertex upper, ref const Vertex lower, Way way, Joint joint, ref Bed bed, bool first) {
    Turtle link = along(upper.frame, way);
    Tube tube = tubeTo(upper, lower, way, joint, bed);
    final switch (tube.form) {
        case Form.passage:
        case Form.rift:
        case Form.ledged:
            foreach (cell; LINK_STOPS) {
                Vec at = passageStop(tube, upper.up, way, cell, link.edgeCells());
                link.stop(at.x, at.y, at.z);
            }
            break;
        case Form.stair:
            helixStops(link, TREAD_MIDDLE, first);
            break;
        case Form.ramp:
            helixStops(link, RAMP_MIDDLE, first);
            break;
        case Form.gully:
            gullyStops(link, tube, way);
            break;
    }
}

Found routeToDrain(ref const Entry entry, ref const Root root) {
    Memo memo;
    Bed bed = Bed.ofSurface(&root, &memo);
    Descent[MOST_DESCENT] reached;
    reached[0] = Descent(neighborOf(entry.surface, entry.down), 0, entry.down);
    reached[0].hash = reached[0].at.frame.probeHash(SitePart.vertex);
    if (!probeSunk(entry.surface, entry.surface.frame.probeHash(SitePart.vertex), bed) || isOverVoid(reached[0].at)) {
        return Found.none;
    }
    uint count = 1;
    uint next = 0;
    while (next < count && !hasChuteBelow(reached[next].at, bed)) {
        foreach (way; WAYS) {
            Vertex child = neighborOf(reached[next].at, way);
            ulong hash = child.frame.probeHash(SitePart.vertex);
            if (count < MOST_DESCENT && !isSurface(child) && !isReached(reached[0 .. count], hash) && isRoutedTo(reached[next].at, child, way, bed) && (!isOverVoid(child) || hasChuteBelow(child, bed))) {
                reached[count] = Descent(child, next, way, hash);
                count += 1;
            }
        }
        next += 1;
    }
    if (!(next < count && next > 0)) {
        return Found.none;
    } else {
        uint[MOST_DESCENT] path;
        uint steps = 0;
        uint at = next;
        while (at != 0) {
            path[steps] = at;
            steps += 1;
            at = reached[at].parent;
        }
        foreach_reverse (index; 0 .. steps) {
            Descent step = reached[path[index]];
            linkStops(reached[step.parent].at, step.at, step.way, jointOf(reached[step.parent].at, step.at, step.way, bed), bed, index == steps - 1);
        }
        Turtle chute = along(reached[next].at.frame, downOf(reached[next].at));
        chute.stop(0, 0, CHUTE_ENTRY);
        chute.stop(0, 0, chute.edgeCells() - 1);
        return Found.some;
    }
}

Vec gateOf(ref const Entry entry, ref const Root root) {
    Memo memo;
    Bed bed = Bed.ofSurface(&root, &memo);
    if (entranceOf(entry.surface, bed) == Entrance.adit) {
        return axisOf(daylightOf(entry.surface).way);
    } else {
        Helix helix = helixOf(along(entry.surface.frame, entry.down));
        return fromAlong(entry.down, helix.start);
    }
}

double doorOf(ref const Entry entry, ref const Root root) {
    Memo memo;
    Bed bed = Bed.ofSurface(&root, &memo);
    if (entranceOf(entry.surface, bed) == Entrance.adit) {
        return 0;
    } else {
        return DOOR_OUT;
    }
}

void enter(ref const Entry entry, ref const Root root) {
    Way rising = opposite(entry.down);
    Turtle upright = along(entry.surface.frame, rising);
    Vec inUpright = toAlong(rising, gateOf(entry, root));
    Turtle door = upright;
    Vec x = Vec(1, 0, 0);
    uint turns = 0;
    while (turns < 4 && x.dot(inUpright) > -0.5) {
        door = door.rollRight();
        x = Vec(x.y, -x.x, 0);
        turns += 1;
    }
    door.entrance(-doorOf(entry, root), 0, 0);
}
