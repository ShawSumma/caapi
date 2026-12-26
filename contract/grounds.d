module contract.grounds;

import contract.api : Api, Structure, dataOf;
import contract.material : Material;
import contract.site : Site, Spot;
import contract.tags : KindTag, RoomTag;

enum HorosphereForm : ubyte {
    terrain,
    solid,
    bare,
    upright,
    sunken,
    hanging,
    dropped,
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

alias Tile = void function(const(Api)* api, Site face, const(Risen)* risen, const(void)* data);

void typedTile(alias paint, T)(const(Api)* api, Site face, const(Risen)* risen, const(void)* data) {
    paint(api, face, *risen, dataOf!T(data));
}

struct Traced {
    Site site;
    Tile tile;
    const(void)* data;
}

alias PortRule = bool function(const(Api)* api, Site vertex, double rolled, const(void)* data);
alias VoidEdge = void function(const(Api)* api, Site edge, double nearCells, double farCells, double abyssEdges, ulong ground, const(void)* state, void* memo);
alias RoomRule = RoomTag function(const(Api)* api, Site segment, const(Risen)* risen, Spot at, const(void)* state, void* memo);
alias RoomEdge = RoomTag function(const(Api)* api, Site edge, const(Risen)* risen, const(void)* data);
alias ClearingRule = bool function(const(Api)* api, Site vertex, const(Risen)* risen, const(void)* data);

enum Thickness : ubyte {
    thick,
    thin,
}

enum Below : ubyte {
    ground,
    crust,
    withinBottom,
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
    double share;
    HorosphereForm form;
    KindTag tag;
    Tile tile;
    const(char)[] look;
    KindTag under;
    double function(const(void)* data) mostPorts;
    PortRule ports;
    double cellsAbove = double.infinity;
    double cellsBelow = double.infinity;
    Tile foot;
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

struct ShellRegion {
    double[3] direction;
    Material first;
    Material second;
    double share;
}

struct ShellMaze {
    double hedgeHeight;
    double pitchCells;
    double slope;
    double slopeLength;
    Material stone;
    Material light;
    Material water;
    Material flower;
    Material chest;
}

struct Shell {
    double radius;
    double thickness;
    const(ShellRegion)[] regions;
    double warp;
    double warpFrequency;
    double warpGain;
    Material floor;
    ShellMaze maze;
}
