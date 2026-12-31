module common.worldgen.api;

import common.look : Look;
import common.material : Material, Surface;
import common.worldgen.grounds : Below, ClearingRule, GroundKind, Heights, MemoKind, PortRule, RoomEdge, Shell, Sowing, Thickness, Tile, Traced, VoidWorld;
import common.worldgen.sighting : Sight;
import common.worldgen.site : Box, Cover, Limb, Pen, Profile, Pull, Rhythm, Section, Site, SitePart, Span, Spot, Turn;
import common.worldgen.tags : KindTag, RoomTag;
import common.worldgen.world : World;
import base.maybe : MaybeIndex;

alias Structure = void function(const(Api)* api, Site site, const(void)* data);

ref const(T) dataOf(T)(const(void)* data) {
    return *cast(const(T)*) data;
}

struct Api {
    void* host;
    void function(const(Api)* api, const(char)[] message) fail;
    Site function(const(Api)* api, Site site, int edges) forward;
    Site function(const(Api)* api, Site site, Turn turn) turn;
    Span function(const(Api)* api) column;
    int function(const(Api)* api) edgeCells;
    uint function(const(Api)* api, uint count) pick;
    double function(const(Api)* api) random;
    ulong function(const(Api)* api, Site site, SitePart part) probeHash;
    void function(const(Api)* api, Site site, Material material, Box area, Rhythm rhythm, Cover cover) paint;
    void function(const(Api)* api, Site site, Material material, Box area, Rhythm rhythm) emit;
    void function(const(Api)* api, Site site, Box area, Pull pull) zone;
    void function(const(Api)* api, Site site, Box area, RoomTag named) room;
    void function(const(Api)* api, Site site, Spot spot) stop;
    void function(const(Api)* api, Site site, Spot spot) entrance;
    void function(const(Api)* api, Pen pen) penStop;
    bool function(const(Api)* api, Site site, Structure structure, const(void)* data, size_t size) place;
    bool function(const(Api)* api, Site site, Structure structure, const(void)* data, size_t size) grow;
    void function(const(Api)* api, Site site, KindTag dropped, uint edges) dropGround;
    bool function(const(Api)* api, Site site, SitePart part) claim;
    bool function(const(Api)* api, Site site, SitePart part) probeClaimed;
    int function(const(Api)* api, Site site, int most) probeBalance;
    KindTag function(const(Api)* api, Site site) probeRising;
    bool function(const(Api)* api, Site vertex) probeLowerTaken;
    bool function(const(Api)* api, Site site) probePort;
    bool function(const(Api)* api, Site site, Site* ground) probeSown;
    bool function(const(Api)* api, Site site, SitePart part) probeOwns;
    double function(const(Api)* api, Site site) probeCrust;
    double function(const(Api)* api, Site site) probeRelief;
    double function(const(Api)* api, Site site) probeBottom;
    Spot function(const(Api)* api, Site site) probeSpot;
    Traced function(const(Api)* api, Site site) retrace;
    void function(const(Api)* api, const(VoidWorld)* world, Site edge, double near, double far, double abyss) paintVoid;
    void function(const(Api)* api, const(VoidWorld)* world, Site edge, double near, double far, double abyss) emitVoid;
    void function(const(Api)* api, Pen pen, Material material, double cells, double fromRadius, double toRadius, Limb limb, Profile profile) limb;
    void function(const(Api)* api, Pen pen, Material material, double cells, Section section) limbBoxed;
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
    double function(const(Api)* api, Pen pen) penFromFoot;
    double function(const(Api)* api, Pen pen) penRelief;
    Surface function(const(Api)* api, Pen pen) penSurface;
    double function(const(Api)* api, Pen pen) penOverLand;
    bool function(const(Api)* api, Pen pen, double cells, Section section) penKnown;
    double function(const(Api)* api, double grid) gridKlein;
    KindTag function(const(Api)* api, Site vertex) probeLowerRising;
    void* function(const(Api)* api, KindTag keeper, MemoKind kind) memo;
    ulong function(const(Api)* api) groundSeed;
}

struct Declare {
    Api api;
    Site function(const(Declare)* declare, Site site) columnSite;
    void function(const(Declare)* declare, Site site) flatten;
    void function(const(Declare)* declare, const(World)* world, Site site) build;
    void function(const(Declare)* declare, Tile tile, const(void)* data, size_t size) tile;
    void function(const(Declare)* declare, Tile tile, const(void)* data, size_t size) tileEdges;
    void function(const(Declare)* declare, Tile tile, const(void)* data, size_t size) tileVertices;
    void function(const(Declare)* declare, Tile tile, const(void)* data, size_t size) lampEdges;
    void function(const(Declare)* declare, RoomEdge rule, const(void)* data, size_t size) roomEdges;
    void function(const(Declare)* declare, double cells) edgeCeiling;
    void function(const(Declare)* declare, const(GroundKind)* kind) horosphere;
    void function(const(Declare)* declare, double odds) risingKinds;
    bool function(const(Declare)* declare, KindTag kind) probeKind;
    void function(const(Declare)* declare, KindTag tag) rooted;
    void function(const(Declare)* declare, Site site, KindTag tag, uint edges) openHorosphere;
    void function(const(Declare)* declare, KindTag ground, KindTag dropped, uint edges, uint aside) dropUnder;
    void function(const(Declare)* declare, KindTag tag, Tile tile, const(void)* data, size_t size, double spread) foot;
    void function(const(Declare)* declare, KindTag tag, Tile tile, const(void)* data, size_t size) lampKind;
    void function(const(Declare)* declare, KindTag tag, Look look) look;
    void function(const(Declare)* declare, KindTag tag, MaybeIndex!uint dress) dress;
    void function(const(Declare)* declare, KindTag tag, double weight) weigh;
    void function(const(Declare)* declare, KindTag tag, double share, uint leastEdges) bears;
    void function(const(Declare)* declare, KindTag tag, Heights wanted) heights;
    void function(const(Declare)* declare, KindTag ground, Thickness thickness, double edges) crust;
    void function(const(Declare)* declare, KindTag ground, double edges) abyss;
    void function(const(Declare)* declare, KindTag ground, Look look, Below below, double edges, double loadUnits) under;
    void function(const(Declare)* declare, KindTag ground, double cellsAbove, double cellsBelow) tileReach;
    void function(const(Declare)* declare, KindTag ground, double most, PortRule rule, const(void)* data, size_t size) portRule;
    void function(const(Declare)* declare, double odds) ports;
    void function(const(Declare)* declare, Look look) worldLook;
    void function(const(Declare)* declare, double units) loadRadius;
    void function(const(Declare)* declare) invertGravity;
    void function(const(Declare)* declare, const(Shell)* shell) shell;
    void function(const(Declare)* declare, const(Sight)* sight) sight;
    void function(const(Declare)* declare, const(Sowing)* sowing) sow;
    void function(const(Declare)* declare, ClearingRule rule, const(void)* data, size_t size) clearings;
    void function(const(Declare)* declare, KindTag tag, Tile tile, const(void)* data, size_t size) crown;
}
