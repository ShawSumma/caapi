module plugins.worlds.plugin;

import contract.api : Api, dataOf, entryOf;
import contract.binding : bound, settingsOf;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.grounds : Heights, HorosphereForm, KindId, Sowing;
import contract.registry : Entered, Registry;
import contract.site : Site, SitePart, Spot;
import contract.tags : KindTag;
import box = plugins.box.box;
import canopy = plugins.canopy.canopy;
import caves = plugins.caves.graph;
import plugins.caves.routes : Entry, entryNear;
import caveTables = plugins.caves.tables;
import plugins.connector.connector : Connection, footTile, spreadFor;
import plugins.connector.settings : Routing, Style;
import escher = plugins.escher.escher;
import plugins.horospheres.horospheres : BACKROOMS_TAG, Kinds, WILD_TAG, addKinds, resolveHorospheres;
import lattice = plugins.lattice.lattice;
import hungMaze = plugins.lattice.maze;
import palace = plugins.palace.palace;
import plugins.rooms.layout : ARRIVAL, ARRIVAL_TOWARD, Shaft, onFloor;
import plugins.ship.lattice : TrunkEnds;
import plugins.ship.materials : shipOf;
import plugins.ship.ship : seedShip, trunkEnds;
import stairs = plugins.staircases.staircases;
import plugins.turtle.turtle : Found, Hashes, SKY_LOOK, Turtle, cornersOf, facesAround, unitOf;
import plugins.worlds.escherstairs : escherStaircase, isEscherRoom;
import plugins.worlds.finds : findsOf;
import plugins.worlds.homesteads : isRisingAt;
import plugins.worlds.sights : GroundSights, declareGround, declareGrounds, declareMouth, declareShips, declareSought;
import plugins.worlds.temples : templesOf;
import plugins.worlds.tuning : Fixtures, Land, Tuning, Worlds;
import plugins.worlds.underground : ESCHER_DROP, GroundRules, Voids, forcedRoute, sink, undergroundRoom;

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
    foreach (corner; cornersOf(site)) {
        if (isRisingAt(corner)) {
            return true;
        }
    }
    return false;
}

Placed landmarks(const(Api)* api, Turtle at, ref Clear clear) {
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
        stands = api.landmark(api, index, site.site);
        if (stands) {
            api.flatten(api, site.site);
            clear.keepAround(site);
            placed.sites[placed.count] = site;
            placed.count += 1;
        }
        index += 1;
    }
    return placed;
}

caves.Root mouthsOf(const(Api)* api, Turtle at, ref const Clear clear, ref const Placed placed, const(caveTables.Caves)* tables) {
    caves.Root root;
    root.caves = tables;
    root.blocked = clear.vertices;
    Entry entry = entryNear(at.right().forward(SINK_EDGES).right().forward(SINK_EDGES), root);
    if (entry.found == Found.some) {
        root.spawn = entry.surface.frame.probeHash(SitePart.vertex);
        api.flatten(api, entry.surface.frame.site);
    }
    uint shown = 0;
    foreach (site; placed.sites[0 .. placed.count]) {
        Entry beside = entryNear(site.left().forward(SINK_EDGES), root);
        if (beside.found == Found.some) {
            root.forced.add(beside.surface.frame.probeHash(SitePart.vertex));
            api.flatten(api, beside.surface.frame.site);
            if (shown == 0) {
                declareMouth(beside.surface.frame, "cave mouth by landmark");
                shown += 1;
            }
        }
    }
    if (entry.found == Found.some) {
        declareMouth(entry.surface.frame, "cave mouth by start");
    }
    return root;
}

void world(const(Api)* api, Site site, const(void)* data) {
    const(Worlds)* worlds = cast(const(Worlds)*) dataOf!Entered(data).state;
    const(Tuning)* tuning = &worlds.tuning;
    Connection connection = Connection.rolled(&worlds.horospheres.city.connector);
    Connection climb = Connection.forced(Style.paired, Routing.routed, &worlds.horospheres.city.connector);
    Turtle at = Turtle(api, site);
    Clear clear;
    clear.keepAround(at);
    Kinds kinds = addKinds(api, tuning.riseOdds, tuning.treeOdds, &connection, Shaft.dropping, &worlds.horospheres);
    api.rooted(api, kinds.wild);
    api.risingKinds(api, tuning.riseOdds);
    hungMaze.Maze maze = hungMaze.Maze(&worlds.lattice);
    KindId mazeKind = api.hanging(api, tuning.mazeOdds, WILD_TAG, tuning.mazeEdges, lattice.MAZE_TAG, &hungMaze.maze, &maze, hungMaze.Maze.sizeof);
    api.lampKind(api, mazeKind, &hungMaze.mazeLamps, &maze, hungMaze.Maze.sizeof);
    api.look(api, mazeKind, lattice.LOOK);
    api.worldLook(api, SKY_LOOK);
    Turtle tree = at.right().forward(TREE_EDGES);
    api.openHorosphere(api, tree.site, kinds.tree, TREE_RISE);
    canopy.Root canopyRoot = canopy.Root(0, &worlds.canopy);
    KindId canopyKind = api.horosphere(api, 0, HorosphereForm.bare, canopy.CANOPY_TAG, &canopy.face, &canopyRoot, canopy.Root.sizeof);
    api.tileReach(api, KindTag.of(canopy.CANOPY_TAG), canopy.REACH_ABOVE, canopy.REACH_BELOW);
    api.bears(api, canopyKind, worlds.canopy.tuning.riserShare, canopy.RISER_EDGES);
    api.foot(api, canopy.CANOPY_TAG, &footTile, &climb, Connection.sizeof, spreadFor(climb));
    api.openHorosphere(api, at.left().forward(CANOPY_AWAY).site, canopyKind, CANOPY_RISE);
    declareGround(api, "the canopy", KindTag.of(canopy.CANOPY_TAG), canopy.ARRIVAL, canopy.ARRIVAL_TOWARD);
    api.openHorosphere(api, mazeSiteOf(at).site, mazeKind, tuning.mazeEdges);
    KindId escherKind = api.horosphere(api, 0, HorosphereForm.dropped, escher.ESCHER_TAG, null, null, 0);
    api.dropUnder(api, kinds.backrooms, escherKind, ESCHER_DROP);
    escher.Root escherRoot = escher.Root(0, &worlds.escher);
    api.tileEdges(api, &escher.edge, &escherRoot, escher.Root.sizeof);
    declareGround(api, "the Escher world", KindTag.of(escher.ESCHER_TAG), escher.ARRIVAL, escher.ARRIVAL_TOWARD);
    tree.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
    Placed placed = landmarks(api, at, clear);
    Land land = Land(mouthsOf(api, at, clear, placed, &worlds.caves), worlds);
    TrunkEnds ends = trunkEnds(at, &worlds.ship);
    sink(api, land);
    api.roomEdges(api, &undergroundRoom, &land, Land.sizeof);
    at.left().forward(SINK_EDGES).place(&forcedRoute, &land, Land.sizeof);
    Sowing ships = Sowing(tuning.shipOdds, Heights(tuning.shipLowest, tuning.shipHighest), &mayHoldShip, &land, Land.sizeof, &seedShip, &ends, TrunkEnds.sizeof);
    api.sow(api, &ships);
    Sowing staircases = Sowing(tuning.staircaseOdds, Heights(-double.infinity, double.infinity), &isEscherRoom, &worlds, worlds.sizeof, &escherStaircase, &worlds, worlds.sizeof, KindTag.of(escher.ESCHER_TAG));
    api.sow(api, &staircases);
    declareShips(api);
    declareGround(api, "the backrooms", KindTag.of(BACKROOMS_TAG), onFloor(ARRIVAL, worlds.horospheres.backrooms), onFloor(ARRIVAL_TOWARD, worlds.horospheres.backrooms));
    declareGrounds(api, worlds.sights);
    declareSought(api, land);
}

bool mayHoldShip(const(Api)* api, Site vertex, const(void)* data) {
    const(Land)* land = &dataOf!Land(data);
    ulong hash = Turtle(api, vertex).probeHash(SitePart.vertex);
    return !(land.root.blocked.contains(hash) || caves.isRolledMouth(hash, land.root) || unitOf(hash, caveTables.ADIT_SALT) < land.worlds.caves.tuning.aditOdds);
}

Turtle mazeSiteOf(Turtle at) {
    return at.left().left().forward(MAZE_EDGES_AWAY);
}

immutable Dependency[14] NEEDS = [dependencyOn(BASE), dependencyOn("box"), dependencyOn("buildings"), dependencyOn("connector"), dependencyOn("blocks"), dependencyOn("rooms"), dependencyOn("horospheres"), dependencyOn("caves"), dependencyOn("lattice"), dependencyOn("palace"), dependencyOn("ship"), dependencyOn("canopy"), dependencyOn("escher"), dependencyOn("staircases")];

void resolve(const(Content)* content, void* state) {
    Worlds* worlds = &stateOf!Worlds(state);
    resolveHorospheres(content, worlds.horospheres);
    worlds.palettes = box.palettesOf(content);
    worlds.caves = caveTables.cavesOf(content);
    lattice.resolveLattice(content, &worlds.lattice);
    worlds.palace = palace.palaceOf(content);
    worlds.ship = shipOf(content);
    worlds.finds = findsOf(content);
    worlds.temples = templesOf(content);
    canopy.resolveCanopy(content, worlds.canopy);
    escher.resolveEscher(content, &worlds.escher);
    worlds.staircases = stairs.staircasesOf(content);
    worlds.tuning = content.settingsOf!Tuning("worlds");
    worlds.fixtures = content.bound!Fixtures("worlds:fixtures");
    worlds.voids = content.bound!Voids("worlds:voids");
    worlds.grounds = content.bound!GroundRules("worlds:grounds");
    worlds.sights = content.bound!GroundSights("worlds:sights");
}

immutable Manifest MANIFEST = Manifest("worlds", FIRST_VERSION, NEEDS[], null, &resolve, null, import("plugins/worlds/settings.conf"), import("plugins/worlds/worlds.decl"), import("plugins/worlds/worlds.content"), Worlds.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "worlds", "Worlds", &world);
}
