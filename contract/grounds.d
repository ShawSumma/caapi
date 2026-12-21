module contract.grounds;

import contract.api : Api, Structure, dataOf;
import contract.material : Material;
import contract.site : Site, Spot;
import contract.tags : KindTag, MaybeIndex, RoomTag;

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
alias VoidEdge = void function(const(Api)* api, Site edge, double near, double far, double abyss, const(void)* state);
alias RoomRule = RoomTag function(const(Api)* api, Site segment, const(Risen)* risen, Spot at, void* state);
alias RoomEdge = RoomTag function(const(Api)* api, Site edge, const(Risen)* risen, const(void)* data);

struct RisingKind {
    double share;
    HorosphereForm form;
    uint tag;
    Tile tile;
    const(char)[] look;
    uint under;
    double function(const(void)* data) mostPorts;
    PortRule ports;
    double above = double.infinity;
    double below = double.infinity;
    Tile foot;
    Heights heights;
    double footSpread = 0;
}

alias KindId = MaybeIndex!RisingKind;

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
