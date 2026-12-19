module plugins.api.api;

import plugins.api.content : Manifest;

enum string ENTRY = "caapi_plugin_84";

version (WebAssembly) {
    enum string entryOf(string unit) = ENTRY ~ "_" ~ unit;
} else {
    enum string entryOf(string unit) = ENTRY;
}

struct Material {
    ubyte id;

    enum Material none = Material(0);
}

enum uint MOST_MATERIALS = ubyte.max + 1;

enum Turn : ubyte {
    left,
    right,
    pitchUp,
    pitchDown,
    rollLeft,
    rollRight,
}

enum SitePart : ubyte {
    vertex,
    face,
    edge,
    line,
}

enum HorosphereForm : ubyte {
    terrain,
    solid,
    bare,
    upright,
    sunken,
    hanging,
    dropped,
}

struct MaybeIndex(Indexed) {
    uint bits;

    static MaybeIndex of(uint value) {
        assert(value != uint.max);
        return MaybeIndex(value + 1);
    }

    bool exists() const {
        return bits != 0;
    }

    uint value() const {
        assert(exists);
        return bits - 1;
    }
}

struct Tagged;

alias KindTag = MaybeIndex!Tagged;

enum ulong TAG_MIX = 0x2545F4914F6CDD1D;
enum uint TAG_FOLD = 32;

uint tagNamed(const(char)[] name) {
    ulong hash = 0;
    foreach (c; name) {
        hash = (hash ^ c) * TAG_MIX;
    }
    return cast(uint)((hash ^ (hash >> TAG_FOLD)) % uint.max);
}
alias KindId = MaybeIndex!RisingKind;

struct Site {
    int level;
    uint node;
    ubyte corner;
    ubyte xSide;
    ubyte ySide;
    byte xSign;
    byte ySign;
    byte zSign;
}

enum Extent : ubyte {
    bounded,
    endless,
}

struct ColumnCell {
    int x;
    int y;
    int z;

    ref inout(int) opIndex(size_t axis) inout return {
        if (axis == 0) {
            return x;
        } else if (axis == 1) {
            return y;
        } else {
            assert(axis == 2);
            return z;
        }
    }
}

struct Box {
    ColumnCell low;
    ColumnCell high;
    Extent extent;
}

enum Repeat : ubyte {
    rhythmic,
    always,
}

struct Rhythm {
    int every;
    int from;
    int span;
    Repeat repeat;
}

struct Spot {
    float x;
    float y;
    float z;
}

struct Span {
    int low;
    int high;
}

enum Down : ubyte {
    xLow,
    xHigh,
    yLow,
    yHigh,
    zLow,
    zHigh,
}

struct Weight {
    double atLow;
    double atHigh;
}

struct Pen {
    double[16] frame;
    double[4] ground;
    uint node;
}

enum Rising : ubyte {
    root,
    risen,
}

struct Risen {
    Site foot;
    int edges;
    int ground;
    int balance;
    KindTag lower;
    int segment;
    Rising rising;
    KindTag tag;
    HorosphereForm form;

    bool hasRisen() const {
        return rising == Rising.risen;
    }
}

ref const(T) dataOf(T)(const(void)* data) {
    static immutable T blank = T.init;
    if (data is null) {
        return blank;
    } else {
        return *cast(const(T)*) data;
    }
}

alias Structure = void function(const(Api)* api, Site site, const(void)* data);
alias Tile = void function(const(Api)* api, Site face, const(Risen)* risen, const(void)* data);

struct Traced {
    Site site;
    Tile tile;
    const(void)* data;
}

void typedTile(alias paint, T)(const(Api)* api, Site face, const(Risen)* risen, const(void)* data) {
    paint(api, face, *risen, dataOf!T(data));
}
alias PortRule = bool function(const(Api)* api, Site vertex, double rolled, const(void)* data);
alias VoidEdge = void function(const(Api)* api, Site edge, double near, double far, double abyss);

struct Heights {
    double leastPeak = -double.infinity;
    double mostPeak = double.infinity;
    double leastRoom = -double.infinity;

    bool isBounded() const {
        return leastPeak != -double.infinity || mostPeak != double.infinity || leastRoom != -double.infinity;
    }

    bool admits(double peak, double rise) const {
        return !(peak < leastPeak) && !(peak > mostPeak) && !(rise - peak < leastRoom);
    }
}

enum uint MOST_SIGHT_LEGS = 2;

struct Leg {
    Site from;
    int edges;
}

struct Sighting {
    Site site;
    Spot stand;
    Spot toward;
    Leg[MOST_SIGHT_LEGS] legs;
    uint legCount;
}

alias SightRule = bool function(const(Api)* api, Site vertex, Sighting* seen, const(void)* data);

struct Roomed;

alias RoomTag = MaybeIndex!Roomed;
alias RoomRule = RoomTag function(const(Api)* api, Site segment, const(Risen)* risen, Spot at);
alias RoomEdge = RoomTag function(const(Api)* api, Site edge, const(Risen)* risen, const(void)* data);

enum SightKind : ubyte {
    place,
    ground,
    sought,
}

struct Sight {
    const(char)[] title;
    SightKind kind;
    Sighting at;
    KindTag ground;
    KindTag over;
    Material below;
    SightRule rule;
    const(void)* data;
    size_t size;
}

struct RisingKind {
    double share;
    HorosphereForm form;
    uint tag;
    Tile tile;
    const(void)* data;
    size_t size;
    const(char)[] look;
    uint under;
    double function() mostPorts;
    PortRule ports;
    double above = double.infinity;
    double below = double.infinity;
    Tile foot;
    const(void)* footData;
    size_t footSize;
    Heights heights;
    double footSpread = 0;
}

alias SowRule = bool function(const(Api)* api, Site vertex, const(void)* data);

struct Sowing {
    double odds;
    Heights heights;
    SowRule rule;
    const(void)* ruleData;
    size_t ruleSize;
    Structure structure;
    const(void)* data;
    size_t size;
    KindTag ground;
}

struct Api {
    void* host;
    const(char)* function(const(Api)* api) failure;
    void function(const(Api)* api, const(char)* message) fail;
    Site function(const(Api)* api, Site site, int edges) forward;
    Site function(const(Api)* api, Site site, Turn turn) turn;
    Span function(const(Api)* api) column;
    int function(const(Api)* api) edgeCells;
    uint function(const(Api)* api, uint count) pick;
    double function(const(Api)* api) random;
    ulong function(const(Api)* api, Site site, SitePart part) probeHash;
    void function(const(Api)* api, Site site, Material material, Box box, Rhythm rhythm) paint;
    void function(const(Api)* api, Site site, Material material, Box box, Rhythm rhythm) fill;
    void function(const(Api)* api, Site site, Spot spot) stop;
    void function(const(Api)* api, Site site, Spot spot) entrance;
    bool function(const(Api)* api, Site site, Structure structure, const(void)* data, size_t size) place;
    bool function(const(Api)* api, Site site, SitePart part) claim;
    bool function(const(Api)* api, Site site, SitePart part) probeClaimed;
    void function(const(Api)* api, Tile tile, const(void)* data, size_t size) tile;
    void function(const(Api)* api, Tile tile, const(void)* data, size_t size) tileEdges;
    KindId function(const(Api)* api, double odds, HorosphereForm form, uint tag, Tile tile, const(void)* data, size_t size) horosphere;
    KindId function(const(Api)* api, double odds, uint under, uint tag, Tile tile, const(void)* data, size_t size) sunken;
    void function(const(Api)* api, Site site, KindId kind, uint edges) openHorosphere;
    Site function(const(Api)* api, Site site) columnSite;
    void function(const(Api)* api, Site site) flatten;
    void function(const(Api)* api, KindId kind) rooted;
    void function(const(Api)* api) invertGravity;
    void function(const(Api)* api, double units) loadRadius;
    KindTag function(const(Api)* api, Site site) probeRising;
    int function(const(Api)* api, Site site, int most) probeBalance;
    Pen function(const(Api)* api, Site site) openPen;
    Pen function(const(Api)* api, Pen pen, double cells) penForward;
    Pen function(const(Api)* api, Pen pen, double yaw, double pitch) penTurn;
    Pen function(const(Api)* api, Pen pen, double degrees) penRoll;
    Pen function(const(Api)* api, Pen pen, double degrees) penLift;
    double function(const(Api)* api, Pen pen) penRise;
    double function(const(Api)* api, Pen pen) penHeight;
    void function(const(Api)* api, Pen pen, Material material, double cells, double fromRadius, double toRadius) limb;
    void function(const(Api)* api, Pen pen, Material material, double radius) leaves;
    bool function(const(Api)* api, const(char)* world, Site site) build;
    void function(const(Api)* api, KindId kind, const(char)[] look) look;
    void function(const(Api)* api, const(char)[] look) worldLook;
    void function(const(Api)* api, double odds) risingKinds;
    bool function(const(Api)* api, uint index, Site site) landmark;
    void function(const(Api)* api, KindTag ground, const(char)[] look, double depth, double loadRadius) under;
    void function(const(Api)* api, KindTag ground, double edges) crust;
    void function(const(Api)* api, double odds) ports;
    bool function(const(Api)* api, Site site) probePort;
    void function(const(Api)* api, KindTag ground, double edges) thinCrust;
    double function(const(Api)* api, Site site) probeCrust;
    void function(const(Api)* api, KindTag ground, const(char)[] look, double edges, double loadRadius) underCrust;
    void function(const(Api)* api, KindTag ground, double edges) abyss;
    void function(const(Api)* api, double cells) edgeCeiling;
    double function(const(Api)* api, Site site) probeRelief;
    void function(const(Api)* api, Site site, Material material, Box box, Rhythm rhythm) replace;
    void function(const(Api)* api, KindTag ground, double most, PortRule rule, const(void)* data, size_t size) portRule;
    void function(const(Api)* api, KindTag ground, double above, double below) tileReach;
    KindId function(const(Api)* api, double odds, uint under, uint edges, uint tag, Tile tile, const(void)* data, size_t size) hanging;
    bool function(const(Api)* api, Site site, SitePart part) probeOwns;
    bool function(const(Api)* api, uint world, Site edge, double near, double far, double abyss) paintVoid;
    void function(const(Api)* api, uint tag, Tile tile, const(void)* data, size_t size, double spread) foot;
    void function(const(Api)* api, Tile tile, const(void)* data, size_t size) tileVertices;
    double function(const(Api)* api, Site site) probeBottom;
    void function(const(Api)* api, Site site, Box area, Down down, Weight weight) zone;
    bool function(const(Api)* api, Site site, Structure structure, const(void)* data, size_t size) grow;
    void function(const(Api)* api, Site site, KindId kind, uint edges) dropGround;
    void function(const(Api)* api, KindId kind, double weight) weigh;
    void function(const(Api)* api, KindId kind, const(char)[] dress) dress;
    void function(const(Api)* api, KindTag ground, Heights heights) heights;
    void function(const(Api)* api, const(Sight)* sight) sight;
    void function(const(Api)* api, const(Sowing)* sowing) sow;
    bool function(const(Api)* api, Site vertex, Site* seeded) probeSown;
    void function(const(Api)* api, Pen pen) penStop;
    void function(const(Api)* api, Pen pen, Material material, double cells, double fromRadius, double toRadius) limbBuilt;
    void function(const(Api)* api, KindId kind, double share, uint leastEdges) bears;
    void function(const(Api)* api, Site site, Box area, Down down, Weight weight) spinZone;
    void function(const(Api)* api, KindId ground, KindId dropped, uint edges) dropUnder;
    double function(const(Api)* api, Pen pen) penClearance;
    void function(const(Api)* api, const(Shell)* shell) shell;
    void function(const(Api)* api, Site site, Material material, Box box, Rhythm rhythm) emit;
    bool function(const(Api)* api, uint world, Site edge, double near, double far, double abyss) emitVoid;
    void function(const(Api)* api, Tile tile, const(void)* data, size_t size) lampEdges;
    void function(const(Api)* api, KindId kind, Tile tile, const(void)* data, size_t size) lampKind;
    double function(const(Api)* api, double grid) gridKlein;
    double function(const(Api)* api, Pen pen) penCrust;
    Spot function(const(Api)* api, Site site) probeSpot;
    void function(const(Api)* api, RoomEdge rule, const(void)* data, size_t size) roomEdges;
    void function(const(Api)* api, Site site, Box box, RoomTag room) room;
    Traced function(const(Api)* api, Site site) retrace;
    double function(const(Api)* api, Pen pen) penRelief;
    void function(const(Api)* api, Pen pen, Material material, double cells, double fromRadius, double toRadius) limbFilled;
    Surface function(const(Api)* api, Pen pen) penSurface;
    void function(const(Api)* api, Site site, Box area, Down down, Down held, Span ramp, Weight weight) turningZone;
    double function(const(Api)* api, Pen pen) penOverLand;
    void function(const(Api)* api, Pen pen, Material material, double cells, Section section) limbBoxed;
    bool function(const(Api)* api, Pen pen, double cells, Section section) penKnown;
    Pen function(const(Api)* api, Pen pen) penLevel;
}

struct Section {
    double acrossLow;
    double acrossHigh;
    double upLow;
    double upHigh;
}

struct Surface {
    Material cover;
    Material soil;
}

struct ShellRegion {
    double[3] direction;
    Material first;
    Material second;
    double share;
}

struct Shell {
    double radius;
    double thickness;
    const(ShellRegion)* regions;
    size_t count;
    double warp;
    double warpFrequency;
    double warpGain;
    Material floor;
    double hedgeHeight;
    double mazePitch;
    double slope;
    double slopeLength;
    Material stone;
    Material light;
    Material water;
    Material flower;
    Material chest;
}

enum Part : ubyte {
    none,
    wood,
    heart,
    leaves,
}

alias Shape = Part function(int trunk, int level, int across, int along);

struct Form {
    Shape shape;
    int above;
}

enum size_t MOST_PARAMETERS = 4;

struct Parameter {
    string name;
    const(string)[] choices;
}

struct Choices {
    ubyte[MOST_PARAMETERS] picked;
}

struct Registry {
    void* host;
    void function(const(Registry)* registry, const(char)* name, const(char)* title, Structure world) add;
    void function(const(Registry)* registry, const(char)* name, const(RisingKind)* kind) addKind;
    void function(const(Registry)* registry, const(char)* name, Structure landmark) addLandmark;
    void function(const(Registry)* registry, const(Manifest)* manifest) declare;
    void function(const(Registry)* registry, const(char)* name, const(char)* title, Structure structure) addDebug;
    void function(const(Registry)* registry, const(char)* name, const(Form)* form) addForm;
    void function(const(Registry)* registry, const(char)* name, VoidEdge edge) addVoid;
    void function(const(Registry)* registry, const(char)* name, const(char)* title, Structure structure, const(Parameter)[] parameters) addParametric;
    void function(const(Registry)* registry, const(char)* name, Structure structure) addRefused;
    void function(const(Registry)* registry, const(char)* name, VoidEdge lamps) addVoidLamps;
    void function(const(Registry)* registry, const(char)* ground, RoomRule rule) addRooms;
}

alias Entry = void function(const(Registry)* registry);
