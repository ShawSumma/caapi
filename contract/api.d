module contract.api;

import contract.grounds : Below, ClearingRule, GroundKind, Heights, PortRule, RoomEdge, Shell, Sowing, Thickness, Tile, Traced;
import contract.material : Material, Surface;
import contract.sights : Sight;
import contract.site : Box, Cover, Limb, Pen, Profile, Pull, Rhythm, Section, Site, SitePart, Span, Spot, Turn;
import contract.tags : KindTag, RoomTag;

enum string ENTRY = "caapi_plugin_92";

version (WebAssembly) {
    enum string entryOf(string unit) = ENTRY ~ "_" ~ unit;
} else {
    enum string entryOf(string unit) = ENTRY;
}

alias Structure = void function(const(Api)* api, Site site, const(void)* data);
alias World = void function(const(Declare)* declare, Site site, const(void)* data);

void asWorld(alias structure)(const(Declare)* declare, Site site, const(void)* data) {
    structure(&declare.api, site, data);
}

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
    void function(const(Api)* api, const(char)[] message) fail;

    Site function(const(Api)* api, Site site, int edges) forward;
    Site function(const(Api)* api, Site site, Turn turn) turn;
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

    void function(const(Api)* api, Site site, Material material, Box box, Rhythm rhythm, Cover cover) paint;
    void function(const(Api)* api, Site site, Material material, Box box, Rhythm rhythm) emit;
    void function(const(Api)* api, Site site, Box area, Pull pull) zone;
    void function(const(Api)* api, Site site, Box box, RoomTag room) room;
    void function(const(Api)* api, Site site, Spot spot) stop;
    void function(const(Api)* api, Site site, Spot spot) entrance;

    Pen function(const(Api)* api, Site site) openPen;
    Pen function(const(Api)* api, Pen pen, double cells) penForward;
    Pen function(const(Api)* api, Pen pen, double yawDegrees, double pitchDegrees) penTurn;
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
    void function(const(Api)* api, Pen pen, Material material, double cells, double fromRadiusCells, double toRadiusCells, Limb limb, Profile profile) limb;
    void function(const(Api)* api, Pen pen, Material material, double cells, Section section) limbBoxed;

    bool function(const(Api)* api, Site site, Structure structure, const(void)* data, size_t size) place;
    bool function(const(Api)* api, Site site, Structure structure, const(void)* data, size_t size) grow;
    void function(const(Api)* api, Site site, KindTag dropped, uint edges) dropGround;
    bool function(const(Api)* api, uint world, Site edge, double nearCells, double farCells, double abyssEdges) paintVoid;
    bool function(const(Api)* api, uint world, Site edge, double nearCells, double farCells, double abyssEdges) emitVoid;
    Traced function(const(Api)* api, Site site) retrace;

    KindTag function(const(Api)* api, Site site) probeRising;
    int function(const(Api)* api, Site site, int mostCells) probeBalance;
    bool function(const(Api)* api, Site site) probePort;
    double function(const(Api)* api, Site site) probeCrust;
    double function(const(Api)* api, Site site) probeBottom;
    double function(const(Api)* api, Site site) probeRelief;
    bool function(const(Api)* api, Site vertex, Site* seeded) probeSown;
    bool function(const(Api)* api, Site vertex) probeLowerTaken;
    double function(const(Api)* api, Pen pen) penFromFoot;
}

struct Declare {
    Api api;

    Site function(const(Declare)* declare, Site site) columnSite;
    void function(const(Declare)* declare, Site site) flatten;
    bool function(const(Declare)* declare, const(char)[] world, Site site) build;
    bool function(const(Declare)* declare, uint index, Site site) landmark;

    void function(const(Declare)* declare, Tile tile, const(void)* data, size_t size) tile;
    void function(const(Declare)* declare, Tile tile, const(void)* data, size_t size) tileEdges;
    void function(const(Declare)* declare, Tile tile, const(void)* data, size_t size) tileVertices;
    void function(const(Declare)* declare, Tile tile, const(void)* data, size_t size) lampEdges;
    void function(const(Declare)* declare, RoomEdge rule, const(void)* data, size_t size) roomEdges;
    void function(const(Declare)* declare, double cells) edgeCeiling;

    void function(const(Declare)* declare, const(GroundKind)* kind) horosphere;
    void function(const(Declare)* declare, double odds) risingKinds;
    bool function(const(Declare)* declare, KindTag kind) probeKind;
    void function(const(Declare)* declare, KindTag kind) rooted;
    void function(const(Declare)* declare, Site site, KindTag kind, uint edges) openHorosphere;
    void function(const(Declare)* declare, KindTag ground, KindTag dropped, uint edges) dropUnder;
    void function(const(Declare)* declare, KindTag kind, Tile tile, const(void)* data, size_t size, double spread) foot;
    void function(const(Declare)* declare, KindTag kind, Tile tile, const(void)* data, size_t size) lampKind;
    void function(const(Declare)* declare, KindTag kind, const(char)[] look) look;
    void function(const(Declare)* declare, KindTag kind, const(char)[] dress) dress;
    void function(const(Declare)* declare, KindTag kind, double weight) weigh;
    void function(const(Declare)* declare, KindTag kind, double share, uint leastEdges) bears;
    void function(const(Declare)* declare, KindTag kind, Heights heights) heights;

    void function(const(Declare)* declare, KindTag ground, Thickness thickness, double edges) crust;
    void function(const(Declare)* declare, KindTag ground, double edges) abyss;
    void function(const(Declare)* declare, KindTag ground, const(char)[] look, Below below, double edges, double loadUnits) under;
    void function(const(Declare)* declare, KindTag ground, double cellsAbove, double cellsBelow) tileReach;
    void function(const(Declare)* declare, KindTag ground, double most, PortRule rule, const(void)* data, size_t size) portRule;
    void function(const(Declare)* declare, double odds) ports;

    void function(const(Declare)* declare, const(char)[] look) worldLook;
    void function(const(Declare)* declare, double units) loadRadius;
    void function(const(Declare)* declare) invertGravity;
    void function(const(Declare)* declare, const(Shell)* shell) shell;
    void function(const(Declare)* declare, const(Sight)* sight) sight;
    void function(const(Declare)* declare, const(Sowing)* sowing) sow;
    void function(const(Declare)* declare, ClearingRule rule, const(void)* data, size_t size) clearings;
}
