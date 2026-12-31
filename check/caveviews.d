module check.caveviews;

import core.stdc.math : coshf, sinhf, sqrtf;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.units : Length;
import base.vector3 : Vec3, scaled;
import check.aiming : aimAt;
import check.boulders : FoundBoulder, searchBoulders;
import check.caves : MouthKind, enterCaves;
import check.grounds : BENEATH_EDGES, Beneath, ensureUnderGround;
import check.looking : checkFound, enterMouth, facePitched, isSeenAround;
import check.script : Script, degrees;
import check.strands : placementAt;
import check.voidsites : Sought, descendBelowUnderside, placeIn;
import walk = check.walk : SETTLE_SECONDS, noclip;
import check.wilds : nearestGrowth;
import client.sights : firstCorner;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.material : Material;
import common.node : ChunkId, ChunkSlot, ChunkState;
import common.position : Position;
import common.worldgen.climatehere : ensureUndersideAt;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : ROOT, edgeOf;
import common.worldgen.structure : SiteFrame, nodeToNode, rootSite, sitePlacement;
import common.worldgen.tags : RoomTag;
import geometry.cube : DIRECTIONS;
import geometry.honeycomb : CORNER_COUNT, Corner, cubeToNode;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.caves.themes : CRYSTAL_FROM, EMBER_FROM;
import plugins.controls.keys : Key;
import plugins.crafting.inventory : Stack;
import plugins.crafting.items : itemOf;
import plugins.session.game : Held;

enum uint MOST_FLOOR_TRIES = 256;

Position cellIn(ref const Graph graph, ChunkSlot chunk, int cell) {
    ubyte dimension = graph.layout.dimension;
    Vec3!float cube = graph.layout.cellCenter(Vec3!int(cell % dimension, cell / dimension % dimension, cell / (dimension * dimension)));
    Point!float inNode = (chunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
    return Position(graph.idAt(chunk.slot), Motion!float.shiftTo(inNode));
}

Maybe!Position firstIn(ref const Graph graph, ChunkSlot chunk, Material wanted) {
    ubyte dimension = graph.layout.dimension;
    int cells = dimension * dimension * dimension;
    int cell = 0;
    while (cell < cells && graph.chunks.at(chunk).voxels.at(cell) != wanted) {
        cell += 1;
    }
    if (cell < cells) {
        return Maybe!Position.of(cellIn(graph, chunk, cell));
    } else {
        return Maybe!Position.init;
    }
}

Maybe!Position firstOf(ref Script view, Material wanted) {
    const(Graph)* graph = &view.game.world.graph;
    size_t chunks = cast(size_t) graph.slotCount * CORNER_COUNT;
    Maybe!Position found;
    size_t index = 0;
    while (!found.exists && index < chunks) {
        ChunkSlot chunk = ChunkSlot.fromIndex(index);
        if (graph.chunks.at(chunk).state == ChunkState.populated) {
            found = firstIn(*graph, chunk, wanted);
        }
        index += 1;
    }
    return found;
}

Maybe!Position openFloorOf(ref Script view, Material wanted, float lift, float room) {
    const(Graph)* graph = &view.game.world.graph;
    ubyte dimension = graph.layout.dimension;
    Maybe!Position found;
    uint tried = 0;
    foreach (slot; 0 .. graph.slotCount) {
        foreach (corner; 0 .. CORNER_COUNT) {
            ChunkSlot chunk = ChunkSlot(slot, cast(Corner) corner);
            if (!found.exists && tried < MOST_FLOOR_TRIES && graph.chunks.at(chunk).state == ChunkState.populated) {
                foreach (cell; 0 .. dimension * dimension * dimension) {
                    if (!found.exists && tried < MOST_FLOOR_TRIES && graph.chunks.at(chunk).voxels.at(cell) == wanted) {
                        Position at = view.game.world.graph.ensureNormalized(cellIn(*graph, chunk, cell));
                        view.game.placeAt(at, Length(lift));
                        view.step();
                        tried += 1;
                        if (view.isClearAhead(Length(room))) {
                            found = Maybe!Position.of(at);
                        }
                    }
                }
            }
        }
    }
    return found;
}

enum double CAVES_LOAD_SECONDS = 4;
enum size_t CAVES_DEEP_STOP = 13;
enum float CAVES_RISE = 0.12f;
enum float CAVES_BACK = 0.45f;
enum float CAVES_RIM_RISE = 0.3f;
enum float CAVES_RIM_BACK = 0.35f;
enum float CAVES_FOUND_REACH = 2.8f;

void cavesRim(ref Script view) {
    enterCaves(view);
    view.enterRoute();
    view.look(view.needWaypoint(2).yaw, degrees(0));
    view.mode(MovementMode.noclip);
    noclip(view, CAVES_RIM_RISE, Key.jump);
    noclip(view, CAVES_RIM_BACK, Key.back);
    view.look(degrees(0), degrees(40));
    view.step();
}

void mouthView(MouthKind kind, float rise, float back, double pitch)(ref Script view) {
    enterMouth!kind(view);
    view.enterRoute();
    view.look(view.needWaypoint(2).yaw, degrees(0));
    view.mode(MovementMode.noclip);
    noclip(view, rise, Key.jump);
    noclip(view, back, Key.back);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void mouthInside(MouthKind kind, size_t stop, double pitch)(ref Script view) {
    enterMouth!kind(view);
    view.enterRoute(stop);
    view.look(view.needWaypoint(stop + 2).yaw, degrees(pitch));
    view.step();
}

enum double CAVES_PITCH_RESET = 180;
enum float GLOW_DEPTH = 0.1f;
enum float GLOW_ROOM = 0.4f;
enum double GLOW_PITCH = 15;

void lookLevel(ref Script view) {
    view.look(degrees(0), degrees(-CAVES_PITCH_RESET));
    view.look(degrees(0), degrees(CAVES_PITCH_RESET / 2));
}

void cavesGlow(ref Script view) {
    enterCaves(view);
    view.live();
    view.enterRoute(CAVES_DEEP_STOP);
    view.mode(MovementMode.noclip);
    noclip(view, GLOW_DEPTH, Key.sink);
    view.wait(CAVES_LOAD_SECONDS);
    lookLevel(view);
    Maybe!Position found = openFloorOf(view, view.base.caveGrass, CAVES_RISE, GLOW_ROOM);
    checkFound(view, found.exists, view.base.caveGrass);
    if (found.exists) {
        view.game.placeAt(found.value, Length(CAVES_RISE));
        view.look(degrees(0), degrees(GLOW_PITCH));
    }
    view.wait(SETTLE_SECONDS);
}

enum float CRYSTAL_EDGES = (CRYSTAL_FROM + EMBER_FROM) / 2;
enum uint CRYSTAL_RINGS = 1;
enum float CRYSTAL_BACK = 0.4f;
enum uint MOST_CRYSTAL_TRIES = 32;

bool isSelenite(ref Script view, Material material) {
    return material == view.content.laid.caves.selenite;
}

bool hasOpenSide(ref Script view, Placement at) {
    size_t side = 0;
    while (side < DIRECTIONS.length && !isOpen(view.game.heldBeside(at, DIRECTIONS[side]))) {
        side += 1;
    }
    return side < DIRECTIONS.length;
}

bool isOpen(Maybe!Held held) {
    return held.exists && held.value.material == Material.none;
}

bool isShownFromOpen(ref Script view, Material wanted) {
    const(Graph)* graph = &view.game.world.graph;
    ubyte dimension = graph.layout.dimension;
    uint cells = dimension * dimension * dimension;
    size_t chunks = cast(size_t) graph.slotCount * CORNER_COUNT;
    uint tried = 0;
    bool isShown = false;
    size_t index = 0;
    while (!isShown && tried < MOST_CRYSTAL_TRIES && index < chunks) {
        ChunkSlot chunk = ChunkSlot.fromIndex(index);
        uint cell = 0;
        while (!isShown && tried < MOST_CRYSTAL_TRIES && cell < cells && graph.chunks.at(chunk).state == ChunkState.populated) {
            if (graph.chunks.at(chunk).voxels.at(cell) == wanted && hasOpenSide(view, placementAt(view, ChunkId(graph.idAt(chunk.slot), chunk.corner), cell))) {
                isShown = isSeenAround!isSelenite(view, view.game.world.graph.ensureNormalized(cellIn(*graph, chunk, cell)), CRYSTAL_BACK);
                tried += 1;
            }
            cell += 1;
        }
        index += 1;
    }
    return isShown;
}

Maybe!Position ensureDeepBlock(ref Script view, Material wanted, float edges) {
    Graph* graph = &view.game.world.graph;
    float depth = edges * graph.view.edgeOf();
    Maybe!Position found;
    bool isOverBlock(SiteFrame site) {
        Position top = walk.ensureVertex(*graph, site);
        if (graph.view.ensureUndersideAt(ROOT, top) > depth) {
            view.game.placeAt(top, Length(-depth));
            found = walk.ensureNearest(view, view.game.characterState.position, wanted, CRYSTAL_RINGS);
        }
        return found.exists;
    }
    firstCorner!isOverBlock(*graph, rootSite(graph.anchorSlot), walk.MOST_PORT_SITES);
    return found;
}

void cavesCrystal(ref Script view) {
    enterCaves(view);
    view.mode(MovementMode.noclip);
    Material selenite = view.content.laid.caves.selenite;
    Maybe!Position beam = ensureDeepBlock(view, selenite, CRYSTAL_EDGES);
    checkFound(view, beam.exists, selenite);
    if (beam.exists) {
        view.check(isShownFromOpen(view, selenite), "no selenite found is seen from open air beside it");
    }
    view.step();
}

void foundIn(alias enter, alias block, float rise, float back, double pitch)(ref Script view) {
    enter(view);
    view.live();
    view.mode(MovementMode.noclip);
    view.wait(CAVES_LOAD_SECONDS);
    Material wanted = block(view);
    Maybe!Position found = firstOf(view, wanted);
    checkFound(view, found.exists, wanted);
    if (found.exists) {
        view.game.placeAt(view.game.world.graph.ensureNormalized(found.value), Length(0));
        noclip(view, rise, Key.jump);
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
    }
    view.wait(SETTLE_SECONDS);
}

enum uint MOST_TRUNK_CELLS = 8;
enum float COURT_LIFT = 0.08f;
enum float COURT_BACK = 0.14f;

Position cellBelow(ref Script view, Position at) {
    Vec3!float up = view.game.world.graph.ensureGravityAt(at).up;
    Motion!float step = Motion!float.shift(up.scaled(-view.game.blockLength().value));
    return view.game.world.graph.ensureNormalized(Position(at.node, (at.local * step).orthonormalized()));
}

Position trunkFootOf(ref Script view, Position top) {
    Position at = top;
    uint steps = 0;
    while (steps < MOST_TRUNK_CELLS && walk.isOf(walk.generatedAt(view, cellBelow(view, at)), view.base.oakLog)) {
        at = cellBelow(view, at);
        steps += 1;
    }
    return at;
}

Maybe!Position courtTrunk(alias enter)(ref Script view) {
    enter(view);
    view.live();
    view.mode(MovementMode.noclip);
    view.wait(CAVES_LOAD_SECONDS);
    Maybe!Position found = firstOf(view, view.base.oakLog);
    checkFound(view, found.exists, view.base.oakLog);
    if (found.exists) {
        return Maybe!Position.of(trunkFootOf(view, view.game.world.graph.ensureNormalized(found.value)));
    } else {
        return found;
    }
}

void courtView(alias enter)(ref Script view) {
    Maybe!Position trunk = courtTrunk!enter(view);
    if (trunk.exists) {
        view.game.placeAt(trunk.value, Length(COURT_LIFT));
        noclip(view, COURT_BACK, Key.back);
        facePitched(view, trunk.value);
    }
    view.wait(SETTLE_SECONDS);
}

enum float COURT_ROOF_LIFT = 0.8f;
enum float COURT_ROOF_BACK = 0.6f;
enum double COURT_ROOF_PITCH = 40;

void courtRoofView(alias enter)(ref Script view) {
    Maybe!Position trunk = courtTrunk!enter(view);
    if (trunk.exists) {
        view.game.placeAt(trunk.value, Length(COURT_ROOF_LIFT));
        noclip(view, COURT_ROOF_BACK, Key.back);
        view.look(degrees(0), degrees(COURT_ROOF_PITCH));
    }
    view.wait(CAVES_LOAD_SECONDS);
}

enum double UNDER_SPAWN_YAW = 90;
enum float UNDER_ROOM = 0.2f;

void underSpawn(float depth, float back = 0, double pitch = 0, double yaw = UNDER_SPAWN_YAW)(ref Script view) {
    view.defaultWorld();
    view.mode(MovementMode.noclip);
    noclip(view, depth, Key.sink);
    view.look(degrees(yaw), degrees(pitch));
    if (back > 0) {
        noclip(view, back, Key.back);
    }
    view.step();
}

void underCave(float depth)(ref Script view) {
    view.defaultWorld();
    view.live();
    view.mode(MovementMode.noclip);
    noclip(view, depth, Key.sink);
    view.wait(CAVES_LOAD_SECONDS);
    lookLevel(view);
    Maybe!Position found = openFloorOf(view, view.base.caveGrass, CAVES_RISE, UNDER_ROOM);
    checkFound(view, found.exists, view.base.caveGrass);
    if (found.exists) {
        view.game.placeAt(found.value, Length(CAVES_RISE));
    }
    view.wait(SETTLE_SECONDS);
}

enum double DARK_LAMP_PITCH = 40;

void lampDark(ref Script view) {
    underCave!2.5f(view);
    view.look(degrees(0), degrees(DARK_LAMP_PITCH));
    view.game.inventory.slots[0] = Stack(itemOf(view.base.lightPanel), 1);
    view.material(1);
    view.step();
    view.placeBlock();
    view.step();
    view.look(degrees(0), degrees(-DARK_LAMP_PITCH / 2));
    view.step();
}

enum float ISLAND_FALL_DEPTH = 6.6f;
enum float ISLAND_LIFT = 0.3f;
enum float ISLAND_BACK = 0.6f;
enum double ISLAND_PITCH = 30;

void islandFound(ref Script view) {
    view.defaultWorld();
    view.mode(MovementMode.noclip);
    noclip(view, ISLAND_FALL_DEPTH, Key.sink);
    view.game.generateWithin(view.game.characterState.position, Length(CAVES_FOUND_REACH));
    Maybe!Position turf = openFloorOf(view, view.base.grass, ISLAND_LIFT, ISLAND_BACK);
    checkFound(view, turf.exists, view.base.grass);
    if (turf.exists) {
        view.game.placeAt(turf.value, Length(ISLAND_LIFT));
        view.look(degrees(0), degrees(ISLAND_PITCH));
    }
    view.wait(SETTLE_SECONDS);
}

enum float STARS_EDGES = 6;
enum double STARS_PITCH = 25;

void starField(ref Script view) {
    view.defaultWorld();
    view.mode(MovementMode.noclip);
    descendBelowUnderside(view, STARS_EDGES);
    view.look(degrees(0), degrees(STARS_PITCH));
    view.step();
}

enum size_t VIEW_BOULDERS = 12;
enum float BOULDER_VIEW_REACHES = 2.2f;
enum float LEAST_BOULDER_VIEW = 0.3f;

struct Largest {
    Position center;
    float reach = 0;
}

Maybe!Largest largestBoulder(ref Script view, size_t among) {
    Graph* graph = &view.game.world.graph;
    Array!FoundBoulder found;
    searchBoulders(view, among, found);
    Maybe!Largest largest;
    size_t most = 0;
    foreach (ref boulder; found.slice()) {
        if (boulder.shape.cells > most) {
            most = boulder.shape.cells;
            Point!float middle = sitePlacement(boulder.vertex, graph.layout) * Point!float(boulder.center.as!float());
            largest = Maybe!Largest.of(Largest((*graph).ensureNormalized(Position(graph.idAt(boulder.vertex.node), Motion!float.shiftTo(middle))), cast(float) boulder.shape.reach));
        }
    }
    found.release();
    return largest;
}

immutable double[3] BOULDER_LAMP_YAWS = [30, 150, 270];
enum double BOULDER_LAMP_RISE = -35;
enum float BOULDER_LAMP_OUT = 0.12f;

void lookFrom(ref Script view, Position center, double yaw, double rise, float back) {
    view.game.placeAt(center, Length(0));
    view.look(degrees(yaw), degrees(rise));
    noclip(view, back, Key.back);
    view.look(degrees(0), degrees(-rise));
    facePitched(view, center);
}

void lightBoulder(ref Script view, Largest boulder) {
    view.game.inventory.slots[0] = Stack(itemOf(view.base.lightPanel), cast(uint) BOULDER_LAMP_YAWS.length);
    view.material(1);
    foreach (yaw; BOULDER_LAMP_YAWS) {
        lookFrom(view, boulder.center, yaw, BOULDER_LAMP_RISE, boulder.reach + BOULDER_LAMP_OUT);
        view.step();
        view.placeBlock();
        view.step();
    }
}

void voidGrowth(double yaw, double rise, float back)(ref Script view) {
    view.defaultWorld();
    Maybe!Position found = nearestGrowth(view);
    if (found.exists) {
        view.mode(MovementMode.noclip);
        lookFrom(view, found.value, yaw, rise, back);
    }
    view.step();
}

void voidRock(double yaw, double rise, float away = 0)(ref Script view) {
    view.defaultWorld();
    Maybe!Largest boulder = largestBoulder(view, VIEW_BOULDERS);
    view.check(boulder.exists, "no boulder among the vertices nearest the open void under spawn holds one of the %zu wanted", VIEW_BOULDERS);
    if (boulder.exists) {
        view.mode(MovementMode.noclip);
        lightBoulder(view, boulder.value);
        lookFrom(view, boulder.value.center, yaw, rise, higherOf(BOULDER_VIEW_REACHES * boulder.value.reach, higherOf(LEAST_BOULDER_VIEW, away)));
    }
    view.step();
}

enum float WINDOW_RISE = 0.6f;
enum double WINDOW_PITCH = -70;
enum double UNDERSIDE_PITCH = -15;
enum double STORY_PITCH = 50;

void underWindow(float rise, double pitch)(ref Script view) {
    view.defaultWorld();
    Maybe!Position window = ensureUnderGround(view, Beneath.open);
    view.check(window.exists, "no node %d and a half edges under a ground vertex near spawn is in the open void", BENEATH_EDGES);
    if (window.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(window.value, Length(0));
        if (rise > 0) {
            noclip(view, rise, Key.jump);
        }
        view.look(degrees(0), degrees(pitch));
    }
    view.step();
}

enum float PLACE_BACK = 1.5f;
enum double PLACE_PITCH = 10;

void voidPlace(RoomTag kind, Sought sought)(ref Script view) {
    view.defaultWorld();
    Maybe!SiteFrame place = placeIn(view, kind, sought);
    view.check(place.exists, "no place of that kind lies among the vertices of the open void nearest spawn");
    if (place.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.ensureVertex(view.game.world.graph, place.value), Length(0));
        view.look(degrees(0), degrees(0));
        noclip(view, PLACE_BACK, Key.back);
        view.look(degrees(0), degrees(PLACE_PITCH));
    }
    view.step();
}

enum uint LAMP_RINGS = 4;
enum float LAMP_NEAR = 0.3f;
enum double LAMP_ASIDE = 8;

Position alongFrom(ref Graph graph, Position lamp, Position toward, float apart) {
    Point!float at = lamp.local * Point!float.origin();
    Point!float other = graph.ownView.nodeToNode(graph.slotOf(toward.node).value, graph.slotOf(lamp.node).value) * toward.local * Point!float.origin();
    float coshApart = at.coshDistance(other);
    Vec4!float tangent = (other.v - at.v * coshApart) * (1 / sqrtf(coshApart * coshApart - 1));
    Point!float placed = (at.v * coshf(apart) + tangent * sinhf(apart)).toPoint();
    return graph.ensureNormalized(Position(lamp.node, Motion!float.shiftTo(placed)));
}

void lampBack(float back)(ref Script view) {
    view.defaultWorld();
    Maybe!Position window = ensureUnderGround(view, Beneath.open);
    view.check(window.exists, "no node %d and a half edges under a ground vertex near spawn is in the open void", BENEATH_EDGES);
    if (window.exists) {
        Material[4] lamps = [view.base.lightPanel, view.base.beadLamp, view.base.ringLamp, view.base.sunlight];
        Maybe!Position lamp;
        foreach (block; lamps) {
            if (!lamp.exists) {
                lamp = walk.ensureNearest(view, window.value, block, LAMP_RINGS);
            }
        }
        view.check(lamp.exists, "no lamp of the void lies within %u hops of the open void under spawn", LAMP_RINGS);
        if (lamp.exists) {
            view.mode(MovementMode.noclip);
            view.game.placeAt(alongFrom(view.game.world.graph, lamp.value, window.value, LAMP_NEAR + back), Length(0));
            aimAt(view, lamp.value);
            view.look(degrees(LAMP_ASIDE), degrees(0));
            view.aimed = lamp;
        }
    }
    view.step();
}

void cavesAlong(size_t stop, size_t toward, double pitch)(ref Script view) {
    enterCaves(view);
    view.enterRoute(stop);
    view.wait(SETTLE_SECONDS);
    view.look(view.needWaypoint(toward).yaw, degrees(pitch));
    view.step();
}

void cavesFound(alias block, float depth, double pitch, Key shift = Key.jump, float shifted = CAVES_RISE, float back = CAVES_BACK)(ref Script view) {
    enterCaves(view);
    view.enterRoute(CAVES_DEEP_STOP);
    view.mode(MovementMode.noclip);
    noclip(view, depth, Key.sink);
    view.game.generateWithin(Position.origin(), Length(CAVES_FOUND_REACH));
    Material wanted = block(view);
    Maybe!Position found = firstOf(view, wanted);
    checkFound(view, found.exists, wanted);
    if (found.exists) {
        view.game.placeAt(view.game.world.graph.ensureNormalized(found.value), Length(0));
        noclip(view, shifted, shift);
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
    }
    view.wait(SETTLE_SECONDS);
}
