module plugins.caves.tables;

import contract.binding : List, Named, bound, onEdge, settingsOf;
import contract.content : Content, stateOf;
import contract.grounds : Rising;
import contract.material : Material;
import contract.site : Span;
import contract.tags : KindTag;
import plugins.carve.carve : Choice, MOST_ROW;
import plugins.turtle.turtle : Found, MOST_WELL_EDGES, WELL_HIGHEST, Way, between, hashed, unitOf;
import plugins.turtle.vectors : Vec;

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
enum double LEVEL_SLACK = 0.1;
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
enum size_t MOST_GROWTHS = 4;
enum uint CHANDELIER_ATTEMPTS = 4;
enum ulong CHANDELIER_SALT_STEP = 256;
enum ulong GROWTH_STRIDE = CHANDELIER_ATTEMPTS * CHANDELIER_SALT_STEP;
enum ulong GROWTH_COUNT_SALT = GROWTH_STRIDE - 1;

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
    double riftOdds;
    double ledgeOdds;
    double burrowOdds;
    double cavernOdds;
    double aditOdds;
}

enum Growing : ubyte {
    hanging,
    standing,
    chandelier,
    beam,
}

struct Growth {
    Growing growing;
    Material material;
    uint fewest;
    uint most;
    double shortest = 0;
    double longest = 0;
    double thinnest = 0;
    double thickest = 0;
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
    List!(Growth, MOST_GROWTHS) formations;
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

struct Caves {
    Materials materials;
    Tuning tuning;
}

Caves cavesOf(const(Content)* content) {
    return Caves(content.bound!Materials(NAME ~ ":materials"), content.settingsOf!Tuning(NAME));
}

void resolveCaves(const(Content)* content, void* state) {
    stateOf!Caves(state) = cavesOf(content);
}

const(Stack)* stackUnder(ref const Materials materials, KindTag ground, Rising rising, Mouth mouth) {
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

const(Rules)* themeIn(ref const Stack stack, double depth, ulong hash) {
    uint last = 0;
    while (last + 1 < stack.layers.count && depth >= stack.layers.items[last + 1].from) {
        last += 1;
    }
    uint first = last;
    while (first > 0 && stack.layers.items[first - 1].from == stack.layers.items[last].from) {
        first -= 1;
    }
    return &stack.layers.items[first + cast(uint)(hashed(hash, THEME_SALT) % (last - first + 1))];
}

Well wellUnder(ref const Materials materials, KindTag ground) {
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
enum double MOUTH_LOW = -8;
enum double MOUTH_HIGH = 6;
enum double MOUTH_ROOM = 3;
enum double MOUTH_DEEP = 3;
enum double MOUTH_TOP = 11.5;
enum double SKIN = 1.5;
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
enum ulong SHAFT_SALT = 0x5348_4146_54;
enum ulong STYLE_SALT = 0x5354_594C_45;
enum ulong SWAY_SALT = 0x5357_4159;
enum ulong CAVERN_SALT = 0x4341_5645_524E;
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
enum double PAD_FROM = -3;
enum double PAD_UNTIL = -8.5;
enum double PAD_GRADE = 1;
enum double CORRIDOR_HALF = 2.5;
enum double CAVERN_RADIUS = 10.5;
enum double TIGHT_JUNCTION = 5;
enum double HAND_SKEW = 0.37;
enum double LEAST_STAND_ASIDE = 4.5;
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
enum ulong THEME_SALT = 0x5448_454D;
enum ulong WELL_SALT = 0x57_454C_4C;
enum int WELL_ROOM = 3;
enum int SQUARE_INNER = 2;
enum int SQUARE_SIDES = 2;
enum int SQUARE_TREADS = 4 * (SQUARE_SIDES + 1);
immutable int[3] TUBE_STOPS = [13, 17, 21];
immutable int[5] LINK_STOPS = [3, 8, 13, 17, 21];
immutable Vec[9] GULLY_STOPS = [Vec(-9.5, 3.5, 0), Vec(-4.5, 3.5, 0), Vec(0.5, 3.5, 0), Vec(5.5, 3.5, 0), Vec(10.5, 3.5, 0), Vec(10.5, -3.5, 0), Vec(4.5, -3.5, 0), Vec(-1.5, -3.5, 0), Vec(-8.5, -3.5, 0)];
enum Vec ADIT_DOOR = Vec(-9.5, 1.5, 0);
enum Vec LANDING_STOP = Vec(-7.5, 2, 0);
enum Vec CENTRE_STOP = Vec(0, 2, 0);
static assert(MOST_WELL_EDGES == cast(int) MOST_DEPTH);
static assert(WELL_HIGHEST == MOUTH_HIGH);

enum Form : ubyte {
    passage,
    rift,
    ledged,
    gully,
}

enum Leads : ubyte {
    outside,
    deeper,
}

enum Joint : ubyte {
    none,
    level,
    climb,
    entrance,
}

enum Entrance : ubyte {
    none,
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
enum Spread STAND_REACH = Spread(0.5, 0.8);
enum Spread CHANDELIER_REACH = Spread(0, 0.6);
enum Spread ARM_TILT = Spread(0.35, 1.1);
enum Spread BEAM_HEIGHT = Spread(0, 0.5);
enum Spread BEAM_TILT = Spread(0, 0.35);
enum double HUB_DROP = 0.5;
enum double BEAM_ROOT = 0.9;
enum double BEAM_SKEW = 0.6;
enum ulong SALT_STRIDE = 8;
enum ulong ARM_SALT = 16;
enum ulong BEAM_STRIDE = 16;

double pickIn(ulong hash, ulong salt, Spread spread) {
    return between(hash, salt, spread.low, spread.high);
}

double lengthIn(ulong hash, ulong salt, ref const Growth growth) {
    return between(hash, salt, growth.shortest, growth.longest);
}

double widthIn(ulong hash, ulong salt, ref const Growth growth) {
    return between(hash, salt, growth.thinnest, growth.thickest);
}

uint countIn(ulong hash, ulong salt, ref const Growth growth) {
    return growth.fewest + cast(uint)(unitOf(hash, salt) * (growth.most - growth.fewest + 1));
}

enum Mouth : ubyte {
    none,
    open,
    sealed,
}
