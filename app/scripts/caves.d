module app.scripts.caves;

import core.stdc.math : atan2f, coshf, fabs, log, sinhf, sqrt, sqrtf;
import app.bouldercensus : FoundBoulder, searchBoulders;
import app.script : Script, degrees, materialNamed, named;
import climb = app.scripts.climb;
import app.scripts.grounds : BENEATH_EDGES, Beneath, ensureUnderGround;
import app.scripts.views : AIM_ASIDE, aimAt, noclip;
import walk = app.scripts.walk : SETTLE_SECONDS, ensureVertex;
import app.voidregions : Sought, placeOfKind;
import app.voidsites : seedUnderSpawn;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PRECISE_PI, higherOf;
import base.units : Length;
import base.vector3 : Vec3, scaled;
import client.farfield : SurfaceColors;
import client.farlands : FarLands, LandPlanes, LandUniforms, landPlanesAt;
import client.world : LocalWorld;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.node : ChunkSlot, ChunkState;
import common.position : Position;
import common.worldgen.climatehere : ensureBottomAt, ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : ROOT, edgeOf;
import common.worldgen.structure : SiteFrame, nodeToNode, sitePlacement;
import contract.material : Material;
import geometry.honeycomb : CORNER_COUNT, Corner, cubeToNode;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.crafting.inventory : Stack;
import plugins.game.game : RouteWaypoint;
import plugins.game.keys : Key;

enum uint MOST_FLOOR_TRIES = 256;

Maybe!Position firstIn(ref const Graph graph, ChunkSlot chunk, Material wanted) {
    ubyte dimension = graph.layout.dimension;
    int cells = dimension * dimension * dimension;
    int cell = 0;
    while (cell < cells && graph.chunks.at(chunk).voxels.at(cell) != wanted) {
        cell += 1;
    }
    if (cell < cells) {
        Vec3!float cube = graph.layout.cellCenter(Vec3!int(cell % dimension, cell / dimension % dimension, cell / (dimension * dimension)));
        Point!float inNode = (chunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
        return Maybe!Position.of(Position(graph.idAt(chunk.slot), Motion!float.shiftTo(inNode)));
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
                        Vec3!float cube = graph.layout.cellCenter(Vec3!int(cell % dimension, cell / dimension % dimension, cell / (dimension * dimension)));
                        Point!float inNode = (chunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
                        Position at = view.game.world.graph.ensureNormalized(Position(graph.idAt(slot), Motion!float.shiftTo(inNode)));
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

void cavesRim(ref Script view) {
    view.structure("caves");
    view.enterRoute();
    view.look(view.needWaypoint(2).yaw, degrees(0));
    view.mode(MovementMode.noclip);
    noclip(view, CAVES_RIM_RISE, Key.jump);
    noclip(view, CAVES_RIM_BACK, Key.back);
    view.look(degrees(0), degrees(40));
    view.step();
}

void mouthView(string kind, float rise, float back, double pitch)(ref Script view) {
    view.structure("mouth " ~ kind);
    view.enterRoute();
    view.look(view.needWaypoint(2).yaw, degrees(0));
    view.mode(MovementMode.noclip);
    noclip(view, rise, Key.jump);
    noclip(view, back, Key.back);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void mouthInside(string kind, size_t stop, double pitch)(ref Script view) {
    view.structure("mouth " ~ kind);
    view.enterRoute(stop);
    view.look(view.needWaypoint(stop + 2).yaw, degrees(pitch));
    view.step();
}

enum double CAVES_PITCH_RESET = 180;
enum float GLOW_DEPTH = 0.1f;
enum float GLOW_ROOM = 0.4f;
enum double GLOW_PITCH = 15;

void cavesGlow(ref Script view) {
    view.structure("caves");
    view.live();
    view.enterRoute(CAVES_DEEP_STOP);
    view.mode(MovementMode.noclip);
    noclip(view, GLOW_DEPTH, Key.sink);
    view.wait(CAVES_LOAD_SECONDS);
    view.look(degrees(0), degrees(-CAVES_PITCH_RESET));
    view.look(degrees(0), degrees(CAVES_PITCH_RESET / 2));
    Maybe!Position found = openFloorOf(view, view.game.materialNamed("base:cave-grass"), CAVES_RISE, GLOW_ROOM);
    view.check(found.exists, "no cave grass among the first %u found has %.2f of open room in front of it", MOST_FLOOR_TRIES, GLOW_ROOM);
    if (found.exists) {
        view.game.placeAt(found.value, Length(CAVES_RISE));
        view.look(degrees(0), degrees(GLOW_PITCH));
    }
    view.wait(SETTLE_SECONDS);
}

enum float CRYSTAL_DEPTH = 2.6f;
enum float CRYSTAL_ROOM = 0.15f;
enum double CRYSTAL_PITCH = 25;

void cavesCrystal(ref Script view) {
    view.structure("caves");
    view.enterRoute(CAVES_DEEP_STOP);
    view.mode(MovementMode.noclip);
    noclip(view, CRYSTAL_DEPTH, Key.sink);
    view.game.generateWithin(Position.origin(), Length(CAVES_FOUND_REACH));
    Maybe!Position beam = openFloorOf(view, view.game.materialNamed("caves:selenite"), CAVES_RISE, CRYSTAL_ROOM);
    view.check(beam.exists, "no selenite among the first %u found has %.2f of open room in front of it", MOST_FLOOR_TRIES, CRYSTAL_ROOM);
    if (beam.exists) {
        view.game.placeAt(beam.value, Length(CAVES_RISE));
        view.look(degrees(0), degrees(CRYSTAL_PITCH));
    }
    view.wait(SETTLE_SECONDS);
}

void foundIn(string name, string wanted, float depth, float rise, float back, double pitch)(ref Script view) {
    view.structure(name);
    view.live();
    view.mode(MovementMode.noclip);
    if (depth > 0) {
        noclip(view, depth, Key.sink);
    }
    view.wait(CAVES_LOAD_SECONDS);
    Maybe!Position found = firstOf(view, view.game.materialNamed(wanted));
    view.check(found.exists, "found no %s among %u loaded nodes of %s", wanted.ptr, view.game.world.graph.slotCount, name.ptr);
    if (found.exists) {
        view.game.placeAt(view.game.world.graph.ensureNormalized(found.value), Length(0));
        noclip(view, rise, Key.jump);
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
    }
    view.wait(SETTLE_SECONDS);
}

enum string COURT_TREE = "base:oak-wood";
enum uint MOST_TRUNK_CELLS = 8;
enum float COURT_LIFT = 0.08f;
enum float COURT_BACK = 0.14f;

Position cellBelow(ref Script view, Position at) {
    Vec3!float up = view.game.world.graph.ensureGravityAt(at).up;
    Motion!float step = Motion!float.shift(up.scaled(-view.game.blockLength().value));
    return view.game.world.graph.ensureNormalized(Position(at.node, (at.local * step).orthonormalized()));
}

bool isTrunkAt(ref Script view, Position at) {
    Maybe!Material held = walk.generatedAt(view, at);
    return held.exists && held.value == view.game.materialNamed(COURT_TREE);
}

Position trunkFootOf(ref Script view, Position top) {
    Position at = top;
    uint steps = 0;
    while (steps < MOST_TRUNK_CELLS && isTrunkAt(view, cellBelow(view, at))) {
        at = cellBelow(view, at);
        steps += 1;
    }
    return at;
}

Maybe!Position courtTrunk(ref Script view) {
    view.structure("backrooms");
    view.live();
    view.mode(MovementMode.noclip);
    view.wait(CAVES_LOAD_SECONDS);
    Maybe!Position found = firstOf(view, view.game.materialNamed(COURT_TREE));
    view.check(found.exists, "found no court tree among %u loaded nodes of the backrooms", view.game.world.graph.slotCount);
    if (found.exists) {
        return Maybe!Position.of(trunkFootOf(view, view.game.world.graph.ensureNormalized(found.value)));
    } else {
        return found;
    }
}

void backroomsCourt(ref Script view) {
    Maybe!Position trunk = courtTrunk(view);
    if (trunk.exists) {
        view.game.placeAt(trunk.value, Length(COURT_LIFT));
        noclip(view, COURT_BACK, Key.back);
        faceToward(view, trunk.value);
    }
    view.wait(SETTLE_SECONDS);
}

enum float COURT_ROOF_LIFT = 0.8f;
enum float COURT_ROOF_BACK = 0.6f;
enum double COURT_ROOF_PITCH = 40;

void backroomsCourtRoof(ref Script view) {
    Maybe!Position trunk = courtTrunk(view);
    if (trunk.exists) {
        view.game.placeAt(trunk.value, Length(COURT_ROOF_LIFT));
        noclip(view, COURT_ROOF_BACK, Key.back);
        view.look(degrees(0), degrees(COURT_ROOF_PITCH));
    }
    view.wait(CAVES_LOAD_SECONDS);
}

enum float UNDER_UP_DROP = 4.5f;
enum double UNDER_UP_PITCH = -89;

void underUp(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    noclip(view, UNDER_UP_DROP, Key.sink);
    view.look(degrees(0), degrees(UNDER_UP_PITCH));
    view.step();
}

enum float VOID_DEPTH = 6.5f;
enum double VOID_PITCH = -20;

void voidBelow(ref Script view) {
    view.defaultWorld();
    view.mode(MovementMode.noclip);
    noclip(view, VOID_DEPTH, Key.sink);
    view.look(degrees(0), degrees(VOID_PITCH));
    view.step();
}

enum double UNDER_SPAWN_YAW = 90;
enum float UNDER_ROOM = 0.2f;

void underCave(float depth)(ref Script view) {
    view.defaultWorld();
    view.live();
    view.mode(MovementMode.noclip);
    noclip(view, depth, Key.sink);
    view.wait(CAVES_LOAD_SECONDS);
    view.look(degrees(0), degrees(-CAVES_PITCH_RESET));
    view.look(degrees(0), degrees(CAVES_PITCH_RESET / 2));
    Maybe!Position found = openFloorOf(view, view.game.materialNamed("base:cave-grass"), CAVES_RISE, UNDER_ROOM);
    view.check(found.exists, "no cave grass among the first %u found %.1f under spawn has %.2f of open room in front of it", MOST_FLOOR_TRIES, depth, UNDER_ROOM);
    if (found.exists) {
        view.game.placeAt(found.value, Length(CAVES_RISE));
    }
    view.wait(SETTLE_SECONDS);
}

enum string DARK_LAMP_BLOCK = "base:light-panel";
enum double DARK_LAMP_PITCH = 40;

void lampDark(ref Script view) {
    underCave!(2.5f)(view);
    view.look(degrees(0), degrees(DARK_LAMP_PITCH));
    view.game.inventory.slots[0] = Stack(view.game.named(DARK_LAMP_BLOCK), 1);
    view.material(1);
    view.step();
    view.placeBlock();
    view.step();
    view.look(degrees(0), degrees(-DARK_LAMP_PITCH / 2));
    view.step();
}

void underSpawn(float depth, float back = 0, double pitch = 0)(ref Script view) {
    view.defaultWorld();
    view.mode(MovementMode.noclip);
    noclip(view, depth, Key.sink);
    view.look(degrees(UNDER_SPAWN_YAW), degrees(pitch));
    if (back > 0) {
        noclip(view, back, Key.back);
    }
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
    Maybe!Position turf = openFloorOf(view, view.game.materialNamed("base:grass"), ISLAND_LIFT, ISLAND_BACK);
    view.check(turf.exists, "no island turf with open room in front among %u loaded nodes %.1f under spawn", view.game.world.graph.slotCount, ISLAND_FALL_DEPTH);
    if (turf.exists) {
        view.game.placeAt(turf.value, Length(ISLAND_LIFT));
        view.look(degrees(0), degrees(ISLAND_PITCH));
    }
    view.wait(SETTLE_SECONDS);
}

void descendBelowUnderside(ref Script view, float edges) {
    Graph* graph = &view.game.world.graph;
    Position here = view.game.characterState.position;
    float edge = graph.view.edgeOf();
    float depth = graph.view.ensureUndersideAt(ROOT, here) + edges * edge;
    noclip(view, graph.view.ensurePlaneHeight(ROOT, here) + depth, Key.sink);
}

enum float ROCK_OVER = 3;
enum double ROCK_AGREES = 0.05;
enum double ROCK_LEAST_FACING = 1e-6;

Maybe!double rockMeeting(ref const LandUniforms lands, uint entry, Vec4!double eye, Vec4!double toward) {
    Vec4!double horosphere = Vec4!double([lands.normals[entry][0], lands.normals[entry][1], lands.normals[entry][2], lands.normals[entry][3]]);
    double over = -horosphere.minkowski(eye);
    double rising = -horosphere.minkowski(toward);
    double inside = 1 - (over * over - rising * rising);
    if (inside < 0) {
        return Maybe!double.init;
    } else {
        double near = (over - rising) / (1 + sqrt(inside));
        double far = (1 + sqrt(inside)) / (over + rising);
        if (near > 1) {
            return Maybe!double.of(log(near));
        } else if (over + rising > ROCK_LEAST_FACING * over && far > 1) {
            return Maybe!double.of(log(far));
        } else {
            return Maybe!double.init;
        }
    }
}

double metOr(Maybe!double met) {
    if (met.exists) {
        return met.value;
    } else {
        return -1;
    }
}

void farRock(ref Script world) {
    world.defaultWorld();
    world.mode(MovementMode.noclip);
    Graph* graph = &world.game.world.graph;
    Position start = world.game.characterState.position;
    float bottom = graph.view.ensureBottomAt(ROOT, start);
    world.check(bottom < float.infinity, "no bottom rock lies under the start");
    if (!world.isFailed) {
        noclip(world, graph.view.ensurePlaneHeight(ROOT, start) + bottom - ROCK_OVER, Key.sink);
        world.live();
        world.wait(SETTLE_SECONDS);
        LocalWorld* local = &world.game.world;
        Position camera = local.cameraPosition;
        MaybeIndex!uint near = local.cameraNearbyIndex();
        world.check(near.exists, "the camera's node is not in the nearby set");
        if (!world.isFailed) {
            Motion!double toNearby = local.nearby[local.published].nodes.ptr[near.value].transform.as!double();
            LandPlanes planes = landPlanesAt(*local, camera, toNearby);
            FarLands lands;
            SurfaceColors surfaces = SurfaceColors.make(local.graph.materials);
            LandUniforms made = lands.uniformsOf(*local, planes, surfaces);
            bool listed = planes.count < made.normals.length && ((made.mapped >> planes.count) & 1) == 1 && made.unders[planes.count][3] > 0;
            double over = graph.view.ensureBottomAt(ROOT, camera) + graph.view.ensurePlaneHeight(ROOT, camera);
            Vec3!float up = (*graph).ensureGravityAt(camera).up;
            Vec4!double down = toNearby * (camera.local.as!double() * Vec4!double([-up.x, -up.y, -up.z, 0]));
            Maybe!double below;
            Maybe!double above;
            if (listed) {
                below = rockMeeting(made, planes.count, planes.eye, down);
                above = rockMeeting(made, planes.count, planes.eye, down * -1.0);
            }
            world.check(listed && below.exists && fabs(below.value - over) < ROCK_AGREES && !above.exists, "%.3f units over the bottom rock the far rock is met %.3f down and %.3f up, -1 for none, past %u land planes", over, metOr(below), metOr(above), planes.count);
            lands.release();
            surfaces.release();
        }
    }
}

enum float STARS_EDGES = 6.0f;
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

Maybe!Position largestBoulder(ref Script view, size_t among, ref float reach) {
    Graph* graph = &view.game.world.graph;
    Array!FoundBoulder found;
    searchBoulders(view, among, found);
    Maybe!Position center;
    size_t most = 0;
    foreach (ref boulder; found.slice()) {
        if (boulder.shape.cells > most) {
            most = boulder.shape.cells;
            reach = cast(float) boulder.shape.reach;
            Point!float middle = sitePlacement(boulder.vertex, graph.layout) * Point!float(boulder.center.as!float());
            center = Maybe!Position.of((*graph).ensureNormalized(Position(graph.idAt(boulder.vertex.node), Motion!float.shiftTo(middle))));
        }
    }
    found.release();
    return center;
}

void faceToward(ref Script view, Position target) {
    RouteWaypoint toward = climb.waypointTo(view, target);
    view.look(toward.yaw, degrees(atan2f(-toward.rise.value, toward.horizontal.value) * 180 / PRECISE_PI));
}

enum string BOULDER_LAMP = "base:light-panel";
immutable double[3] BOULDER_LAMP_YAWS = [30, 150, 270];
enum double BOULDER_LAMP_RISE = -35;
enum float BOULDER_LAMP_OUT = 0.12f;

void lightBoulder(ref Script view, Position center, float reach) {
    view.game.inventory.slots[0] = Stack(view.game.named(BOULDER_LAMP), cast(uint) BOULDER_LAMP_YAWS.length);
    view.material(1);
    foreach (yaw; BOULDER_LAMP_YAWS) {
        view.game.placeAt(center, Length(0));
        view.look(degrees(yaw), degrees(BOULDER_LAMP_RISE));
        noclip(view, reach + BOULDER_LAMP_OUT, Key.back);
        view.look(degrees(0), degrees(-BOULDER_LAMP_RISE));
        faceToward(view, center);
        view.step();
        view.placeBlock();
        view.step();
    }
}

enum uint GROWTH_RINGS = 4;

void voidGrowth(string material, double yaw, double rise, float back)(ref Script view) {
    view.defaultWorld();
    Graph* graph = &view.game.world.graph;
    Maybe!SiteFrame seed = seedUnderSpawn(*graph);
    view.check(seed.exists, "no vertex under a ground vertex near spawn lies in the open void");
    if (seed.exists) {
        Maybe!Position found = walk.ensureNearest(view, (*graph).ensureVertex(seed.value), view.game.materialNamed(material), GROWTH_RINGS);
        view.check(found.exists, "no %s grows within %u hops of the open void under spawn", material.ptr, GROWTH_RINGS);
        if (found.exists) {
            view.mode(MovementMode.noclip);
            view.game.placeAt(found.value, Length(0));
            view.look(degrees(yaw), degrees(rise));
            noclip(view, back, Key.back);
            view.look(degrees(0), degrees(-rise));
            faceToward(view, found.value);
        }
    }
    view.step();
}

void voidRock(double yaw, double rise, float away = 0)(ref Script view) {
    view.defaultWorld();
    float reach = 0;
    Maybe!Position center = largestBoulder(view, VIEW_BOULDERS, reach);
    view.check(center.exists, "no boulder among the vertices nearest the open void under spawn holds one of the %zu wanted", VIEW_BOULDERS);
    if (center.exists) {
        view.mode(MovementMode.noclip);
        lightBoulder(view, center.value, reach);
        view.game.placeAt(center.value, Length(0));
        view.look(degrees(yaw), degrees(rise));
        noclip(view, higherOf(BOULDER_VIEW_REACHES * reach, higherOf(LEAST_BOULDER_VIEW, away)), Key.back);
        view.look(degrees(0), degrees(-rise));
        faceToward(view, center.value);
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
        noclip(view, rise, Key.jump);
        view.look(degrees(0), degrees(pitch));
    }
    view.step();
}

enum float PLACE_BACK = 1.5f;

void voidPlace(string kind, Sought sought, double pitch)(ref Script view) {
    view.defaultWorld();
    Graph* graph = &view.game.world.graph;
    Maybe!SiteFrame place = placeOfKind(*graph, view.game.loaded, kind, sought);
    view.check(place.exists, "no place of the kind '%s' lies among the vertices of the open void nearest spawn", kind.ptr);
    if (place.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt((*graph).ensureVertex(place.value), Length(0));
        view.look(degrees(0), degrees(0));
        noclip(view, PLACE_BACK, Key.back);
        view.look(degrees(0), degrees(pitch));
    }
    view.step();
}

immutable string[4] VOID_LAMPS = ["base:light-panel", "base:bead-lamp", "base:ring-lamp", "base:sunlight"];
enum uint LAMP_RINGS = 4;
enum float LAMP_NEAR = 0.3f;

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
        Maybe!Position lamp;
        foreach (block; VOID_LAMPS) {
            if (!lamp.exists) {
                lamp = walk.ensureNearest(view, window.value, view.game.materialNamed(block), LAMP_RINGS);
            }
        }
        view.check(lamp.exists, "no lamp of the void lies within %u hops of the open void under spawn", LAMP_RINGS);
        if (lamp.exists) {
            view.mode(MovementMode.noclip);
            view.game.placeAt(alongFrom(view.game.world.graph, lamp.value, window.value, LAMP_NEAR + back), Length(0));
            aimAt(view, lamp.value);
            view.look(degrees(AIM_ASIDE), degrees(0));
            view.aimed = lamp;
        }
    }
    view.step();
}

void cavesAlong(size_t stop, size_t toward, double pitch)(ref Script view) {
    view.structure("caves");
    view.enterRoute(stop);
    view.wait(SETTLE_SECONDS);
    view.look(view.needWaypoint(toward).yaw, degrees(pitch));
    view.step();
}

enum float CAVES_FOUND_REACH = 2.8f;

void cavesFound(string wanted, float depth, double pitch, Key shift = Key.jump, float shifted = CAVES_RISE, float back = CAVES_BACK)(ref Script view) {
    view.structure("caves");
    view.enterRoute(CAVES_DEEP_STOP);
    view.mode(MovementMode.noclip);
    noclip(view, depth, Key.sink);
    view.game.generateWithin(Position.origin(), Length(CAVES_FOUND_REACH));
    Maybe!Position found = firstOf(view, view.game.materialNamed(wanted));
    view.check(found.exists, "found no %s among %u loaded nodes %.1f down", wanted.ptr, view.game.world.graph.slotCount, depth);
    if (found.exists) {
        view.game.placeAt(view.game.world.graph.ensureNormalized(found.value), Length(0));
        noclip(view, shifted, shift);
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
    }
    view.wait(SETTLE_SECONDS);
}
