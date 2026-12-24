module plugins.worlds.plugin;

import contract.api : Api, Declare, dataOf, entryOf;
import contract.binding : bound, settingsOf;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.grounds : GroundKind, Heights, HorosphereForm, Sowing;
import contract.registry : Entered, Registry;
import contract.site : Site, SitePart, Spot;
import box = plugins.box.box;
import canopy = plugins.canopy.canopy;
import caves = plugins.caves.graph;
import plugins.caves.routes : Entry, entryNear;
import caveTables = plugins.caves.tables;
import plugins.connector.connector : Connection, footTile, spreadFor;
import plugins.connector.settings : Routing, Style;
import escher = plugins.escher.escher;
import plugins.grounds.grounds : BACKROOMS_TAG, TREE_TAG, WILD_TAG, addKinds, resolveGrounds;
import lattice = plugins.lattice.lattice;
import hungMaze = plugins.lattice.maze;
import palace = plugins.palace.palace;
import plugins.backrooms.layout : ARRIVAL, ARRIVAL_TOWARD, Shaft, onFloor;
import plugins.ship.lattice : TrunkEnds;
import plugins.ship.materials : shipOf;
import plugins.ship.ship : seedShip, trunkEnds;
import stairs = plugins.staircases.staircases;
import plugins.turtle.turtle : Found, Hashes, SKY_LOOK, Turtle, cornersOf, facesAround, unitOf;
import plugins.worlds.escherstairs : escherStaircase, isEscherRoom;
import plugins.worlds.finds : findsOf;
import plugins.worlds.homesteads : isClearing, isRisingAt;
import plugins.worlds.ruins : ruinsOf;
import plugins.worlds.sights : GroundSights, declareGround, declareGrounds, declareMouth, declareShips, declareSought;
import plugins.worlds.temples : templesOf;
import plugins.worlds.tuning : Fixtures, Land, Tuning, Worlds;
import plugins.worlds.underground : ESCHER_DROP, GroundRules, RisenLibrary, Voids, forcedRoute, sink, undergroundRoom;

enum int TREE_EDGES = 1;
enum uint TREE_RISE = 2;
enum uint CANOPY_RISE = 5;
enum int CANOPY_AWAY = 3;
enum int LANDMARK_RINGS = 6;
enum int SINK_EDGES = 2;
enum uint MOST_LANDMARK_TRIES = 64;
enum int MAZE_EDGES_AWAY = 5;
immutable Spot SPAWN = Spot(-14, 12, 0);

struct LandmarkSites {
    Turtle[4] arms;
    uint next;

    Turtle take() {
        uint arm = next % arms.length;
        Turtle site = arms[arm];
        if (next / arms.length % 2 == 0) {
            arms[arm] = site.forward(2).right();
        } else {
            arms[arm] = site.forward(2).left();
        }
        next += 1;
        return site;
    }
}

struct Clear {
    Hashes vertices;

    void keepFace(Turtle face) {
        foreach (corner; cornersOf(face)) {
            vertices.add(corner.probeHash(SitePart.vertex));
        }
    }

    void keepAround(Turtle site) {
        foreach (face; facesAround(site)) {
            keepFace(face);
        }
    }
}

struct Placed {
    Turtle[LANDMARK_RINGS * 4] sites;
    uint count;
}

bool isNearRising(Turtle site) {
    bool near = false;
    foreach (corner; cornersOf(site)) {
        near = near || isRisingAt(corner);
    }
    return near;
}

Placed landmarks(const(Declare)* declare, Turtle at, ref Clear clear) {
    Turtle ahead = at.forward(2).left();
    Turtle behind = at.left().left().forward(2).right();
    Turtle aside = at.left().forward(2);
    Turtle beyond = at.right().forward(5).right();
    LandmarkSites sites = LandmarkSites([ahead.forward(1), behind.forward(1), aside, beyond]);
    Placed placed;
    uint index = 0;
    bool stands = true;
    uint tried = 0;
    while (index < placed.sites.length && stands && tried < MOST_LANDMARK_TRIES) {
        Turtle site = sites.take();
        tried += 1;
        while (isNearRising(site) && tried < MOST_LANDMARK_TRIES) {
            site = sites.take();
            tried += 1;
        }
        stands = declare.landmark(declare, index, site.site);
        if (stands) {
            declare.flatten(declare, site.site);
            clear.keepAround(site);
            placed.sites[placed.count] = site;
            placed.count += 1;
        }
        index += 1;
    }
    return placed;
}

caves.Root mouthsOf(const(Declare)* declare, Turtle at,ref const Clear clear, ref const Placed placed, const(caveTables.Caves)* tables) {
    caves.Root root;
    root.caves = tables;
    root.blocked = clear.vertices;
    Entry entry = entryNear(at.right().forward(SINK_EDGES).right().forward(SINK_EDGES), root);
    if (entry.found == Found.some) {
        root.spawn = entry.surface.frame.probeHash(SitePart.vertex);
        declare.flatten(declare, entry.surface.frame.site);
    }
    uint shown = 0;
    foreach (site; placed.sites[0 .. placed.count]) {
        Entry beside = entryNear(site.left().forward(SINK_EDGES), root);
        if (beside.found == Found.some) {
            root.forced.add(beside.surface.frame.probeHash(SitePart.vertex));
            declare.flatten(declare, beside.surface.frame.site);
            if (shown == 0) {
                declareMouth(declare, beside.surface.frame,"Cave near a landmark");
                shown += 1;
            }
        }
    }
    if (entry.found == Found.some) {
        declareMouth(declare, entry.surface.frame,"Cave near the start");
    }
    return root;
}

void addMaze(const(Declare)* declare, ref const Worlds worlds) {
    hungMaze.Maze maze = hungMaze.Maze(&worlds.lattice);
    GroundKind kind = {tag: lattice.MAZE_TAG, form: HorosphereForm.hanging, odds: worlds.tuning.mazeOdds, tile: &hungMaze.maze, data: &maze, size: hungMaze.Maze.sizeof, under: WILD_TAG, edgesUnder: worlds.tuning.mazeEdges};
    declare.horosphere(declare, &kind);
    declare.lampKind(declare, lattice.MAZE_TAG, &hungMaze.mazeLamps, &maze, hungMaze.Maze.sizeof);
    declare.look(declare, lattice.MAZE_TAG, lattice.LOOK);
}

void addCanopy(const(Declare)* declare, ref const Worlds worlds) {
    Connection climb = Connection.forced(Style.paired, Routing.routed, &worlds.groundTables.city.connector);
    canopy.Root root = canopy.Root(0, &worlds.canopy);
    GroundKind kind = {tag: canopy.CANOPY_TAG, form: HorosphereForm.bare, tile: &canopy.face, data: &root, size: canopy.Root.sizeof};
    declare.horosphere(declare, &kind);
    declare.tileReach(declare, canopy.CANOPY_TAG, canopy.REACH_ABOVE, canopy.REACH_BELOW);
    declare.bears(declare, canopy.CANOPY_TAG, worlds.canopy.tuning.riserShare, canopy.RISER_EDGES);
    declare.foot(declare, canopy.CANOPY_TAG, &footTile, &climb, Connection.sizeof, spreadFor(climb));
    declareGround(declare, "Canopy", canopy.CANOPY_TAG, canopy.ARRIVAL, canopy.ARRIVAL_TOWARD);
}

void addEscher(const(Declare)* declare, ref const Worlds worlds) {
    GroundKind kind = {tag: escher.ESCHER_TAG, form: HorosphereForm.dropped};
    declare.horosphere(declare, &kind);
    declare.look(declare, escher.ESCHER_TAG, escher.LOOK);
    declare.dropUnder(declare, BACKROOMS_TAG, escher.ESCHER_TAG, ESCHER_DROP);
    escher.Root root = escher.Root(0, &worlds.escher);
    declare.tileEdges(declare, &escher.edge, &root, escher.Root.sizeof);
    declareGround(declare, "Escher", escher.ESCHER_TAG, escher.ARRIVAL, escher.ARRIVAL_TOWARD);
}

void world(const(Declare)* declare, Site site, const(void)* data) {
    const(Worlds)* worlds = cast(const(Worlds)*) dataOf!Entered(data).state;
    const(Tuning)* tuning = &worlds.tuning;
    Connection connection = Connection.rolled(&worlds.groundTables.city.connector);
    Turtle at = Turtle(&declare.api, site);
    Clear clear;
    clear.keepAround(at);
    addKinds(declare, tuning.riseOdds, tuning.treeOdds, &connection, Shaft.dropping, &worlds.groundTables);
    declare.rooted(declare, WILD_TAG);
    declare.risingKinds(declare, tuning.riseOdds);
    addMaze(declare, *worlds);
    declare.worldLook(declare, SKY_LOOK);
    Turtle tree = at.right().forward(TREE_EDGES);
    declare.openHorosphere(declare, tree.site, TREE_TAG, TREE_RISE);
    addCanopy(declare, *worlds);
    declare.openHorosphere(declare, at.left().forward(CANOPY_AWAY).site, canopy.CANOPY_TAG, CANOPY_RISE);
    declare.openHorosphere(declare, mazeSiteOf(at).site, lattice.MAZE_TAG, tuning.mazeEdges);
    addEscher(declare, *worlds);
    tree.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
    Placed placed = landmarks(declare, at, clear);
    Land land = Land(mouthsOf(declare, at, clear, placed, &worlds.caves), worlds);
    foreach (stood; placed.sites[0 .. placed.count]) {
        foreach (corner; cornersOf(stood)) {
            land.standing.add(corner.probeHash(SitePart.vertex));
        }
    }
    TrunkEnds ends = trunkEnds(declare, &worlds.ship);
    sink(declare, land);
    declare.clearings(declare, &isClearing, &land, Land.sizeof);
    declare.roomEdges(declare, &undergroundRoom, &land, Land.sizeof);
    at.left().forward(SINK_EDGES).place(&forcedRoute, &land, Land.sizeof);
    Sowing ships = Sowing(tuning.shipOdds, Heights(tuning.shipLowest, tuning.shipHighest), &mayHoldShip, &land, Land.sizeof, &seedShip, &ends, TrunkEnds.sizeof);
    declare.sow(declare, &ships);
    Sowing staircases = Sowing(tuning.staircaseOdds, Heights(-double.infinity, double.infinity), &isEscherRoom, &worlds, worlds.sizeof, &escherStaircase, &worlds, worlds.sizeof, escher.ESCHER_TAG);
    declare.sow(declare, &staircases);
    declareShips(declare);
    declareGround(declare, "Backrooms", BACKROOMS_TAG, onFloor(ARRIVAL, worlds.groundTables.backrooms), onFloor(ARRIVAL_TOWARD, worlds.groundTables.backrooms));
    declareGrounds(declare, worlds.sights);
    declareSought(declare, land);
}

bool mayHoldShip(const(Api)* api, Site vertex, const(void)* data) {
    const(Land)* land = &dataOf!Land(data);
    ulong hash = Turtle(api, vertex).probeHash(SitePart.vertex);
    return !(land.root.blocked.contains(hash) || caves.isRolledMouth(hash, land.root) || unitOf(hash, caveTables.ADIT_SALT) < land.worlds.caves.tuning.aditOdds);
}

Turtle mazeSiteOf(Turtle at) {
    return at.left().left().forward(MAZE_EDGES_AWAY);
}

immutable Dependency[14] NEEDS = [dependencyOn(BASE), dependencyOn("box"), dependencyOn("buildings"), dependencyOn("connector"), dependencyOn("blocks"), dependencyOn("backrooms"), dependencyOn("grounds"), dependencyOn("caves"), dependencyOn("lattice"), dependencyOn("palace"), dependencyOn("ship"), dependencyOn("canopy"), dependencyOn("escher"), dependencyOn("staircases")];

void resolve(const(Content)* content, void* state) {
    Worlds* worlds = &stateOf!Worlds(state);
    resolveGrounds(content, worlds.groundTables);
    worlds.palettes = box.palettesOf(content);
    worlds.caves = caveTables.cavesOf(content);
    lattice.resolveLattice(content, &worlds.lattice);
    worlds.palace = palace.palaceOf(content);
    worlds.ship = shipOf(content);
    worlds.finds = findsOf(content);
    worlds.ruins = ruinsOf(content);
    worlds.temples = templesOf(content);
    canopy.resolveCanopy(content, worlds.canopy);
    escher.resolveEscher(content, &worlds.escher);
    worlds.staircases = stairs.staircasesOf(content);
    worlds.tuning = content.settingsOf!Tuning("worlds");
    worlds.fixtures = content.bound!Fixtures("worlds:fixtures");
    worlds.voids = content.bound!Voids("worlds:voids");
    worlds.library = content.bound!RisenLibrary("worlds:risen-library");
    worlds.grounds = content.bound!GroundRules("worlds:grounds");
    worlds.sights = content.bound!GroundSights("worlds:sights");
}

immutable Manifest MANIFEST = Manifest("worlds", FIRST_VERSION, NEEDS[], null, &resolve, null, import("plugins/worlds/settings.conf"), import("plugins/worlds/worlds.decl"), import("plugins/worlds/worlds.content"), Worlds.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "worlds", "Worlds", &world);
}
