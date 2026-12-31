module common.worldgen.grounds;

import common.look : Look;
import common.material : Material;
import common.worldgen.api : Api, Structure;
import common.worldgen.site : Site, Spot;
import common.worldgen.tags : KindTag, RoomTag;

enum HorosphereForm : ubyte {
    terrain,
    solid,
    bare,
    upright,
    sunken,
    hanging,
    dropped,
}

enum Thickness : ubyte {
    thick,
    thin,
}

enum Below : ubyte {
    ground,
    crust,
    withinBottom,
}

struct Heights {
    double leastPeak = -double.infinity;
    double mostPeak = double.infinity;
    double headroom = 0;

    bool isBounded() const {
        return leastPeak > -double.infinity || mostPeak < double.infinity || headroom > 0;
    }

    bool admits(double peak, double rise) const {
        return peak >= leastPeak && peak <= mostPeak && rise - peak >= headroom;
    }
}

enum Rising : ubyte {
    none,
    risen,
}

struct Risen {
    Rising rising;
    HorosphereForm form;
    KindTag tag;
    KindTag lower;
    Site foot;
    int segment;
    int edges;
    int ground;
    int balance;

    bool hasRisen() const {
        return rising == Rising.risen;
    }
}

alias Tile = void function(const(Api)* api, Site site, const(Risen)* risen, const(void)* data);
alias PortRule = bool function(const(Api)* api, Site site, double rolled, const(void)* data);
alias RoomRule = RoomTag function(const(Api)* api, Site site, const(Risen)* risen, Spot at, const(void)* state, void* memo);
alias RoomEdge = RoomTag function(const(Api)* api, Site site, const(Risen)* risen, const(void)* data);
alias ClearingRule = bool function(const(Api)* api, Site vertex, const(Risen)* risen, const(void)* data);
alias SowRule = bool function(const(Api)* api, Site site, const(void)* data);
alias VoidEdge = void function(const(Api)* api, Site edge, double near, double far, double abyss, ulong seed, const(void)* state, void* memo);

void typedTile(alias tile, T)(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    tile(api, site, *risen, *cast(const(T)*) data);
}

struct Traced {
    Site site;
    Tile tile;
    const(void)* data;
}

struct GroundKind {
    KindTag tag;
    HorosphereForm form;
    double odds = 0;
    Tile tile;
    const(void)* data;
    size_t size;
    KindTag under;
    uint edgesUnder;
    double crownEdges = 0;
}

struct RisingKind {
    KindTag tag;
    HorosphereForm form;
    double share = 1;
    Tile tile;
    Look look;
    PortRule ports;
    double function(const(void)* data) mostPorts;
    double cellsAbove = double.infinity;
    double cellsBelow = double.infinity;
    Tile foot;
    double footSpread = 0;
    KindTag under;
    Heights heights;
    const(void)* state;
}

struct MemoKind {
    size_t bytes;
    void function(void* memo) empty;

    static MemoKind of(T)() {
        static if (__traits(isPOD, T)) {
            return MemoKind(T.sizeof);
        } else {
            return MemoKind(T.sizeof, &emptied!T);
        }
    }
}

void emptied(T)(void* memo) {
    *cast(T*) memo = T.init;
}

struct VoidWorld {
    KindTag tag;
    VoidEdge edge;
    VoidEdge lamps;
    MemoKind memo;
    const(void)* state;
}

struct GroundRooms {
    KindTag ground;
    RoomRule rule;
    MemoKind memo;
    const(void)* state;
    RoomRule crown;
}

struct Sowing {
    Structure structure;
    const(void)* data;
    size_t size;
    double odds = 0;
    Heights heights;
    SowRule rule;
    const(void)* ruleData;
    size_t ruleSize;
    KindTag ground;
}

struct ShellRegion {
    double[3] direction = 0;
    Material first;
    Material second;
    double share = 1;
}

struct ShellMaze {
    Material stone;
    Material light;
    Material water;
    Material flower;
    Material chest;
    double hedgeHeight = 0;
    double pitchCells = 2;
    double slope = 0;
    double slopeLength = 1;
}

struct Shell {
    double radius = 0;
    double thickness = 0;
    double warp = 0;
    double warpFrequency = 1;
    double warpGain = 0;
    Material floor;
    ShellMaze maze;
    const(ShellRegion)[] regions;
}
