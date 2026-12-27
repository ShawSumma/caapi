module plugins.worlds.plugin;

import contract.api : Api, Declare, dataOf, entryOf;
import contract.binding : bound, settingsOf;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.grounds : GroundKind, Heights, HorosphereForm, Sowing;
import contract.registry : Entered, Registry;
import contract.site : Site, SitePart;
import plugins.backrooms.layout : ARRIVAL, ARRIVAL_TOWARD, Shaft, onFloor;
import canopy = plugins.canopy.canopy;
import caves = plugins.caves.graph;
import caveTables = plugins.caves.tables;
import plugins.connector.connector : Connection;
import escher = plugins.escher.escher;
import plugins.grounds.grounds : BACKROOMS_TAG, WILD_TAG, addKinds, resolveGrounds;
import lattice = plugins.lattice.lattice;
import hungMaze = plugins.lattice.maze;
import palace = plugins.palace.palace;
import plugins.ship.lattice : TrunkEnds;
import plugins.ship.materials : shipOf;
import plugins.ship.ship : seedShip, trunkEnds;
import stairs = plugins.staircases.staircases;
import plugins.turtle.turtle : Pass, SKY_LOOK, Turtle;
import plugins.worlds.escherstairs : escherStaircase, isEscherRoom;
import plugins.worlds.finds : findsOf;
import plugins.worlds.homesteads : isClearing;
import plugins.worlds.ruins : ruinsOf;
import plugins.worlds.sights : GroundSights, declareGround, declareGrounds, declareShips, declareSought;
import plugins.worlds.start : enterNear;
import plugins.worlds.templedesign : templesOf;
import plugins.worlds.towers : towersOf;
import plugins.worlds.tuning : Fixtures, Land, Tuning, Worlds;
import plugins.worlds.underground : ESCHER_DROP, GroundRules, RisenLibrary, Voids, forcedRoute, sink, undergroundRoom;

enum int ROUTE_FROM_EDGES = 2;

void addMaze(const(Declare)* declare, ref const Worlds worlds) {
    hungMaze.Maze maze = hungMaze.Maze(&worlds.lattice, worlds.fixtures.mazeChest);
    GroundKind kind = {tag: lattice.MAZE_TAG, form: HorosphereForm.hanging, odds: worlds.tuning.mazeOdds, tile: &hungMaze.maze!(Pass.paint), data: &maze, size: hungMaze.Maze.sizeof, under: WILD_TAG, edgesUnder: worlds.tuning.mazeEdges};
    declare.horosphere(declare, &kind);
    declare.lampKind(declare, lattice.MAZE_TAG, &hungMaze.maze!(Pass.lamps), &maze, hungMaze.Maze.sizeof);
    declare.foot(declare, lattice.MAZE_TAG, &hungMaze.mazeRoots, &maze, hungMaze.Maze.sizeof, hungMaze.rootSpread(worlds.tuning.mazeEdges));
    declare.look(declare, lattice.MAZE_TAG, hungMaze.MAZE_LOOK);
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

Land laid(const(Declare)* declare, Site site, const(void)* data) {
    const(Worlds)* worlds = cast(const(Worlds)*) dataOf!Entered(data).state;
    const(Tuning)* tuning = &worlds.tuning;
    Connection connection = Connection.rolled(&worlds.groundTables.city.connector);
    addKinds(declare, tuning.riseOdds, tuning.treeOdds, &connection, Shaft.dropping, &worlds.groundTables);
    declare.rooted(declare, WILD_TAG);
    declare.risingKinds(declare, tuning.riseOdds);
    canopy.declareCanopyTree(declare, tuning.canopyOdds, &worlds.canopy);
    addMaze(declare, *worlds);
    declare.worldLook(declare, SKY_LOOK);
    addEscher(declare, *worlds);
    Land land = Land(caves.Root(&worlds.caves), worlds);
    TrunkEnds ends = trunkEnds(declare, &worlds.ship);
    sink(declare, land);
    declare.clearings(declare, &isClearing, &land, Land.sizeof);
    declare.roomEdges(declare, &undergroundRoom, &land, Land.sizeof);
    Sowing ships = Sowing(tuning.shipOdds, Heights(tuning.shipLowest, tuning.shipHighest), &mayHoldShip, &land, Land.sizeof, &seedShip, &ends, TrunkEnds.sizeof);
    declare.sow(declare, &ships);
    Sowing staircases = Sowing(tuning.staircaseOdds, Heights(-double.infinity, double.infinity), &isEscherRoom, &worlds, worlds.sizeof, &escherStaircase, &worlds, worlds.sizeof, escher.ESCHER_TAG);
    declare.sow(declare, &staircases);
    declareShips(declare);
    declareGround(declare, "Backrooms", BACKROOMS_TAG, onFloor(ARRIVAL, worlds.groundTables.backrooms), onFloor(ARRIVAL_TOWARD, worlds.groundTables.backrooms));
    declareGrounds(declare, worlds.sights);
    declareSought(declare, land);
    enterNear(Turtle(&declare.api, site), land);
    return land;
}

void world(const(Declare)* declare, Site site, const(void)* data) {
    laid(declare, site, data);
}

void descent(const(Declare)* declare, Site site, const(void)* data) {
    Land land = laid(declare, site, data);
    Turtle(&declare.api, site).left().forward(ROUTE_FROM_EDGES).place(&forcedRoute, &land, Land.sizeof);
}

bool mayHoldShip(const(Api)* api, Site vertex, const(void)* data) {
    const(Land)* land = &dataOf!Land(data);
    return !caves.isRolledMouth(Turtle(api, vertex).probeHash(SitePart.vertex), land.root);
}

immutable Dependency[15] NEEDS = [dependencyOn(BASE), dependencyOn("arbor"),dependencyOn("box"), dependencyOn("buildings"), dependencyOn("connector"), dependencyOn("blocks"), dependencyOn("backrooms"), dependencyOn("grounds"), dependencyOn("caves"), dependencyOn("lattice"), dependencyOn("palace"), dependencyOn("ship"), dependencyOn("canopy"), dependencyOn("escher"), dependencyOn("staircases")];

void resolve(const(Content)* content, void* state) {
    Worlds* worlds = &stateOf!Worlds(state);
    resolveGrounds(content, worlds.groundTables);
    worlds.caves = caveTables.cavesOf(content);
    lattice.resolveLattice(content, &worlds.lattice);
    worlds.palace = palace.palaceOf(content);
    worlds.ship = shipOf(content);
    worlds.finds = findsOf(content);
    worlds.ruins = ruinsOf(content);
    worlds.temples = templesOf(content);
    worlds.towers = towersOf(content);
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
    registry.addDebug(registry, "descent", null, &descent);
}
