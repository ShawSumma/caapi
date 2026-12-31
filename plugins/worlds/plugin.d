module plugins.worlds.plugin;

import common.worldgen.api : Api, Declare, dataOf;
import common.worldgen.grounds : GroundKind, Heights, HorosphereForm, Sowing;
import common.worldgen.site : Site, SitePart;
import common.worldgen.world : Entered, World;
import plugins.backrooms.layout : ARRIVAL, ARRIVAL_TOWARD, PIT_ASIDE, Shaft, onFloor;
import plugins.arbor.arbor : Planted, declareTree;
import caves = plugins.caves.graph;
import plugins.connector.connector : Connection;
import plugins.earth.terrain : skyLook;
import escher = plugins.escher.escher;
import plugins.grounds.grounds : addKinds;
import plugins.grounds.tags : BACKROOMS, WILD;
import hungMaze = plugins.lattice.maze;
import plugins.lattice.tags : MAZE;
import plugins.ship.lattice : TrunkEnds;
import plugins.ship.ship : seedShip, trunkEnds;
import plugins.turtle.turtle : Pass, Turtle;
import plugins.worlds.escherstairs : escherStaircase, isEscherRoom;
import plugins.worlds.homesteads : isClearing;
import plugins.worlds.sights : declareGround, declareGrounds, declareShips, declareSought;
import plugins.worlds.start : enterNear;
import plugins.worlds.tuning : Land, Tuning, Worlds;
import plugins.worlds.underground : ESCHER_DROP, sink, undergroundRoom;

void addMaze(const(Declare)* declare, ref const Worlds worlds) {
    hungMaze.Maze maze = hungMaze.Maze(worlds.built.lattice, worlds.fixtures.mazeChest);
    GroundKind kind = {tag: MAZE, form: HorosphereForm.hanging, odds: worlds.tuning.mazeOdds, tile: &hungMaze.maze!(Pass.paint), data: &maze, size: hungMaze.Maze.sizeof, under: WILD, edgesUnder: worlds.tuning.mazeEdges};
    declare.horosphere(declare, &kind);
    declare.lampKind(declare, MAZE, &hungMaze.maze!(Pass.lamps), &maze, hungMaze.Maze.sizeof);
    declare.foot(declare, MAZE, &hungMaze.mazeRoots, &maze, hungMaze.Maze.sizeof, hungMaze.rootSpread(worlds.tuning.mazeEdges));
    declare.look(declare, MAZE, hungMaze.mazeLook());
}

void addEscher(const(Declare)* declare, ref const Worlds worlds) {
    GroundKind kind = {tag: escher.ESCHER, form: HorosphereForm.dropped};
    declare.horosphere(declare, &kind);
    declare.look(declare, escher.ESCHER, escher.escherLook());
    declare.dropUnder(declare, BACKROOMS, escher.ESCHER, ESCHER_DROP, PIT_ASIDE);
    escher.Root root = escher.Root(0, worlds.built.escher);
    declare.tileEdges(declare, &escher.edge, &root, escher.Root.sizeof);
    declareGround(declare, "Escher", escher.ESCHER, escher.ESCHER, escher.ARRIVAL, escher.ARRIVAL_TOWARD);
}

void world(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(Worlds)* worlds = cast(const(Worlds)*) entered.state;
    const(Tuning)* tuning = &worlds.tuning;
    Connection connection = Connection.rolled(&worlds.groundTables.city.connector);
    addKinds(declare, tuning.riseOdds, &connection, Shaft.dropping, &worlds.groundTables);
    declare.rooted(declare, WILD);
    declare.risingKinds(declare, tuning.riseOdds);
    declareTree(declare, tuning.treeOdds, Planted(worlds.built.arbor));
    addMaze(declare, *worlds);
    declare.worldLook(declare, skyLook());
    addEscher(declare, *worlds);
    Land land = Land(caves.Root(worlds.built.caves), worlds);
    TrunkEnds ends = trunkEnds(declare, worlds.built.ship);
    sink(declare, land);
    declare.clearings(declare, &isClearing, &land, Land.sizeof);
    declare.roomEdges(declare, &undergroundRoom, &land, Land.sizeof);
    Sowing ships = {structure: &seedShip, data: &ends, size: TrunkEnds.sizeof, odds: tuning.shipOdds, heights: Heights(tuning.shipLowest, tuning.shipHighest), rule: &mayHoldShip, ruleData: &land, ruleSize: Land.sizeof};
    declare.sow(declare, &ships);
    Sowing staircases = {structure: &escherStaircase, data: &worlds, size: worlds.sizeof, odds: tuning.staircaseOdds, rule: &isEscherRoom, ruleData: &worlds, ruleSize: worlds.sizeof, ground: escher.ESCHER};
    declare.sow(declare, &staircases);
    declareShips(declare);
    declareGround(declare, "Backrooms", BACKROOMS, BACKROOMS, onFloor(ARRIVAL, *worlds.groundTables.backrooms), onFloor(ARRIVAL_TOWARD, *worlds.groundTables.backrooms));
    declareGrounds(declare, worlds.fixtures.collatingDesk);
    declareSought(declare, land);
    enterNear(Turtle(&declare.api, site), land);
}

bool mayHoldShip(const(Api)* api, Site vertex, const(void)* data) {
    const(Land)* land = &dataOf!Land(data);
    return !caves.isRolledMouth(Turtle(api, vertex).probeHash(SitePart.vertex), land.root);
}

World worldsWorld(const(Worlds)* worlds) {
    return World("worlds", "Worlds", &world, worlds);
}
