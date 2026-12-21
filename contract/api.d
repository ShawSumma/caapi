module contract.api;

import contract.grounds : HorosphereForm, Heights, KindId, PortRule, RoomEdge, Shell, Sowing, Tile, Traced;
import contract.material : Material, Surface;
import contract.sights : Sight;
import contract.site : Box, Down, Pen, Rhythm, Section, Site, SitePart, Span, Spot, Turn, Weight;
import contract.tags : KindTag, RoomTag;

enum string ENTRY = "caapi_plugin_85";

version (WebAssembly) {
    enum string entryOf(string unit) = ENTRY ~ "_" ~ unit;
} else {
    enum string entryOf(string unit) = ENTRY;
}

alias Structure = void function(const(Api)* api, Site site, const(void)* data);

ref const(T) dataOf(T)(const(void)* data) {
    static immutable T blank = T.init;
    if (data is null) {
        return blank;
    } else {
        return *cast(const(T)*) data;
    }
}

struct Api {
    void* host;
    const(char)* function(const(Api)* api) failure;
    void function(const(Api)* api, const(char)* message) fail;

    Site function(const(Api)* api, Site site, int edges) forward;
    Site function(const(Api)* api, Site site, Turn turn) turn;
    Site function(const(Api)* api, Site site) columnSite;
    Span function(const(Api)* api) column;
    int function(const(Api)* api) edgeCells;
    double function(const(Api)* api, double grid) gridKlein;
    ulong function(const(Api)* api, Site site, SitePart part) probeHash;
    bool function(const(Api)* api, Site site, SitePart part) probeOwns;
    bool function(const(Api)* api, Site site, SitePart part) claim;
    bool function(const(Api)* api, Site site, SitePart part) probeClaimed;
    Spot function(const(Api)* api, Site site) probeSpot;

    uint function(const(Api)* api, uint count) pick;
    double function(const(Api)* api) random;

    void function(const(Api)* api, Site site, Material material, Box box, Rhythm rhythm) paint;
    void function(const(Api)* api, Site site, Material material, Box box, Rhythm rhythm) fill;
    void function(const(Api)* api, Site site, Material material, Box box, Rhythm rhythm) replace;
    void function(const(Api)* api, Site site, Material material, Box box, Rhythm rhythm) emit;
    void function(const(Api)* api, Site site, Box area, Down down, Weight weight) zone;
    void function(const(Api)* api, Site site, Box area, Down down, Weight weight) spinZone;
    void function(const(Api)* api, Site site, Box area, Down down, Down held, Span ramp, Weight weight) turningZone;
    void function(const(Api)* api, Site site, Box box, RoomTag room) room;
    void function(const(Api)* api, Site site) flatten;
    void function(const(Api)* api, Site site, Spot spot) stop;
    void function(const(Api)* api, Site site, Spot spot) entrance;

    Pen function(const(Api)* api, Site site) openPen;
    Pen function(const(Api)* api, Pen pen, double cells) penForward;
    Pen function(const(Api)* api, Pen pen, double yaw, double pitch) penTurn;
    Pen function(const(Api)* api, Pen pen, double degrees) penRoll;
    Pen function(const(Api)* api, Pen pen, double degrees) penLift;
    Pen function(const(Api)* api, Pen pen) penLevel;
    double function(const(Api)* api, Pen pen) penRise;
    double function(const(Api)* api, Pen pen) penHeight;
    double function(const(Api)* api, Pen pen) penClearance;
    double function(const(Api)* api, Pen pen) penCrust;
    double function(const(Api)* api, Pen pen) penRelief;
    double function(const(Api)* api, Pen pen) penOverLand;
    Surface function(const(Api)* api, Pen pen) penSurface;
    bool function(const(Api)* api, Pen pen, double cells, Section section) penKnown;
    void function(const(Api)* api, Pen pen) penStop;
    void function(const(Api)* api, Pen pen, Material material, double cells, double fromRadius, double toRadius) limb;
    void function(const(Api)* api, Pen pen, Material material, double cells, double fromRadius, double toRadius) limbBuilt;
    void function(const(Api)* api, Pen pen, Material material, double cells, double fromRadius, double toRadius) limbFilled;
    void function(const(Api)* api, Pen pen, Material material, double cells, Section section) limbBoxed;
    void function(const(Api)* api, Pen pen, Material material, double radius) leaves;

    bool function(const(Api)* api, Site site, Structure structure, const(void)* data, size_t size) place;
    bool function(const(Api)* api, Site site, Structure structure, const(void)* data, size_t size) grow;
    bool function(const(Api)* api, const(char)* world, Site site) build;
    bool function(const(Api)* api, uint index, Site site) landmark;
    bool function(const(Api)* api, uint world, Site edge, double near, double far, double abyss) paintVoid;
    bool function(const(Api)* api, uint world, Site edge, double near, double far, double abyss) emitVoid;
    Traced function(const(Api)* api, Site site) retrace;

    KindTag function(const(Api)* api, Site site) probeRising;
    int function(const(Api)* api, Site site, int most) probeBalance;
    bool function(const(Api)* api, Site site) probePort;
    double function(const(Api)* api, Site site) probeCrust;
    double function(const(Api)* api, Site site) probeBottom;
    double function(const(Api)* api, Site site) probeRelief;
    bool function(const(Api)* api, Site vertex, Site* seeded) probeSown;

    void function(const(Api)* api, Tile tile, const(void)* data, size_t size) tile;
    void function(const(Api)* api, Tile tile, const(void)* data, size_t size) tileEdges;
    void function(const(Api)* api, Tile tile, const(void)* data, size_t size) tileVertices;
    void function(const(Api)* api, Tile tile, const(void)* data, size_t size) lampEdges;
    void function(const(Api)* api, RoomEdge rule, const(void)* data, size_t size) roomEdges;
    void function(const(Api)* api, uint tag, Tile tile, const(void)* data, size_t size, double spread) foot;

    KindId function(const(Api)* api, double odds, HorosphereForm form, uint tag, Tile tile, const(void)* data, size_t size) horosphere;
    KindId function(const(Api)* api, double odds, uint under, uint tag, Tile tile, const(void)* data, size_t size) sunken;
    KindId function(const(Api)* api, double odds, uint under, uint edges, uint tag, Tile tile, const(void)* data, size_t size) hanging;
    void function(const(Api)* api, double odds) risingKinds;
    void function(const(Api)* api, KindId kind) rooted;
    void function(const(Api)* api, Site site, KindId kind, uint edges) openHorosphere;
    void function(const(Api)* api, Site site, KindId kind, uint edges) dropGround;
    void function(const(Api)* api, KindId ground, KindId dropped, uint edges) dropUnder;
    void function(const(Api)* api, KindId kind, const(char)[] look) look;
    void function(const(Api)* api, KindId kind, const(char)[] dress) dress;
    void function(const(Api)* api, KindId kind, double weight) weigh;
    void function(const(Api)* api, KindId kind, double share, uint leastEdges) bears;
    void function(const(Api)* api, KindId kind, Tile tile, const(void)* data, size_t size) lampKind;

    void function(const(Api)* api, KindTag ground, double edges) crust;
    void function(const(Api)* api, KindTag ground, double edges) thinCrust;
    void function(const(Api)* api, KindTag ground, double edges) abyss;
    void function(const(Api)* api, KindTag ground, const(char)[] look, double depth, double loadRadius) under;
    void function(const(Api)* api, KindTag ground, const(char)[] look, double edges, double loadRadius) underCrust;
    void function(const(Api)* api, KindTag ground, Heights heights) heights;
    void function(const(Api)* api, KindTag ground, double above, double below) tileReach;
    void function(const(Api)* api, KindTag ground, double most, PortRule rule, const(void)* data, size_t size) portRule;
    void function(const(Api)* api, double odds) ports;

    void function(const(Api)* api, const(char)[] look) worldLook;
    void function(const(Api)* api, double cells) edgeCeiling;
    void function(const(Api)* api, double units) loadRadius;
    void function(const(Api)* api) invertGravity;
    void function(const(Api)* api, const(Shell)* shell) shell;
    void function(const(Api)* api, const(Sight)* sight) sight;
    void function(const(Api)* api, const(Sowing)* sowing) sow;
}
