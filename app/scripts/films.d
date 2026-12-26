module app.scripts.films;

import core.math : sqrt;
import core.stdc.math : asinhf, atan2f, fabsf, floorf, sqrtf;
import core.stdc.stdio : fprintf;
import app.script : NamedScript, Script, degrees, materialNamed;
import climb = app.scripts.climb;
import app.scripts.grounds : Beneath, Valley, ensureUnderGround, ensureValley, standInValley;
import app.scripts.hollow : hollowEdgeView;
import app.scripts.views : eyeOf, seenFromEye;
import walk = app.scripts.walk : NOCLIP_SPEED, SETTLE_SECONDS, STRAIGHT_DOWN_DEGREES;
import base.maybe : Maybe;
import base.units : Angle, Length, Speed, Time;
import base.vector3 : Vec3, scaled;
import client.camera : CAMERA_FORWARD;
import client.farlamps : CellKey, cellKeyOf;
import client.hosting : cellLengthOf;
import client.sights : sightAt, sightCount;
import client.world : LocalWorld;
import common.character.controller : MovementMode, movedBy;
import common.graph : Graph;
import common.material : has, isOccluding;
import common.node : Chunk, ChunkLayout, ChunkSlot, ChunkState;
import common.position : Position;
import common.worldgen.blueprint : RouteStop;
import common.worldgen.gravity : gravityAt;
import common.worldgen.horospheres : ChunkPoint, chunkPointOf;
import contract.material : Material;
import geometry.honeycomb : cubeToNode;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.game.bindings : Rules;
import plugins.game.finding : arriveAtSight, firstArrivalOf;
import plugins.game.keys : Key;

enum Time FILM_STEP = Time(1.0f / 30);
enum float BLOCK_EDGE = 1.0613f;
enum double LEG_SECONDS = 3;
enum double TURN_SECONDS = 1;
enum uint PENTAGON_LEGS = 5;

struct NamedFilm {
    string name;
    immutable(NamedScript)[] shots;
}

void takeOff(ref Script shot) {
    shot.setTimestep(FILM_STEP);
    shot.mode(MovementMode.noclip);
    shot.look(degrees(90), degrees(0));
    shot.press(0.4f / NOCLIP_SPEED, Key.jump);
    shot.roll();
    shot.glide(Key.forward, 2.4f, degrees(-30), degrees(-10), 8);
    shot.glide(Key.jump, 1.6f, degrees(40), degrees(55), 8);
    shot.ease(degrees(120), degrees(-40), 5);
}

void cityLap(ref Script shot) {
    shot.structure("city");
    shot.setTimestep(FILM_STEP);
    shot.mode(MovementMode.noclip);
    shot.press(0.08f / NOCLIP_SPEED, Key.jump);
    shot.resetCompass();
    shot.roll();
    foreach (_; 0 .. PENTAGON_LEGS) {
        shot.glide(Key.forward, BLOCK_EDGE, degrees(0), degrees(0), LEG_SECONDS);
        shot.ease(degrees(90), degrees(0), TURN_SECONDS);
    }
    shot.wait(2);
}

void straightPass(ref Script shot) {
    shot.structure("stair straight plain wild one-way");
    shot.setTimestep(FILM_STEP);
    shot.enterRoute();
    shot.mode(MovementMode.noclip);
    shot.press(0.5f / NOCLIP_SPEED, Key.jump);
    shot.press(1.1f / NOCLIP_SPEED, Key.back);
    shot.look(degrees(0), degrees(-15));
    shot.roll();
    shot.glide(Key.jump, 0.9f, degrees(25), degrees(-40), 9);
}

void backrooms(ref Script shot) {
    shot.structure("backrooms");
    shot.setTimestep(FILM_STEP);
    shot.mode(MovementMode.noclip);
    shot.roll();
    shot.glide(Key.forward, 2.0f, degrees(-40), degrees(0), 8);
    shot.glide(Key.forward, 1.5f, degrees(70), degrees(-5), 6);
}

void library(ref Script shot) {
    shot.structure("library");
    shot.setTimestep(FILM_STEP);
    shot.mode(MovementMode.noclip);
    shot.roll();
    shot.glide(Key.forward, 1.5f, degrees(60), degrees(-5), 8);
    shot.glide(Key.forward, 1.5f, degrees(-90), degrees(5), 8);
}

void lattice(ref Script shot) {
    shot.structure("lattice");
    shot.setTimestep(FILM_STEP);
    shot.mode(MovementMode.noclip);
    shot.roll();
    shot.glide(Key.forward, 3.0f, degrees(120), degrees(-20), 10);
}

void cityFromAbove(ref Script shot) {
    shot.structure("city");
    shot.setTimestep(FILM_STEP);
    shot.mode(MovementMode.noclip);
    shot.look(degrees(0), degrees(-STRAIGHT_DOWN_DEGREES));
    shot.press(0.4f / NOCLIP_SPEED, Key.forward);
    shot.look(degrees(0), degrees(2 * STRAIGHT_DOWN_DEGREES));
    shot.roll();
    shot.glide(Key.back, 2.2f, degrees(90), degrees(0), 10);
}

void pan(ref Script shot) {
    shot.setTimestep(FILM_STEP);
    shot.roll();
    shot.ease(degrees(30), degrees(-10), 1);
}

enum double WALK_TURN_DEGREES = 90;
enum double WALK_TURN_SECONDS = 3;
enum string PATCH_GRASS = "base:grass";
enum uint PATCH_RINGS = 2;
enum uint PATCH_SKY_BLOCKS = 16;
enum uint PATCH_TURNS = 8;
enum double PATCH_TURN = 45;
enum double PATCH_NEAR_TURN = 5;
enum uint PATCH_NEAR_TURNS = 17;
enum float PATCH_BEYOND_BLOCKS = 3;
enum float PATCH_STEP_BLOCKS = 1;
enum uint PATCH_STEPS = 10;
enum float PATCH_PAST_TURN = 1.2f;
enum double PATCH_BELOW_CENTER = 12;

bool isOpenAbove(ref Script shot, Position grass) {
    Graph* graph = &shot.game.world.graph;
    Vec3!float up = gravityAt(*graph, grass).up;
    float block = shot.game.blockLength().value;
    bool open = true;
    foreach (above; 1 .. PATCH_SKY_BLOCKS + 1) {
        open = open && !isSolidAt(shot, (*graph).movedBy(grass, up.scaled(above * block)));
    }
    return open;
}

Vec4!double[2] faceWays(ref const Graph graph, Position face) {
    Vec4!double point = (face.local * Point!float.origin()).v.as!double();
    ChunkPoint inChunk = chunkPointOf(face.local * Point!float.origin());
    uint normal = 0;
    float nearest = float.infinity;
    foreach (each; 0 .. 3) {
        float grid = graph.layout.cubeToGrid(inChunk.coords[each]);
        float off = fabsf(grid - floorf(grid + 0.5f));
        if (off < nearest) {
            nearest = off;
            normal = each;
        }
    }
    Vec4!double[2] ways;
    uint found = 0;
    foreach (each; 0 .. 3) {
        if (each != normal) {
            Vec4!float unit;
            unit.c[each] = 1;
            Vec4!double toward = (cubeToNode(inChunk.corner) * unit).as!double();
            Vec4!double along = toward + point * toward.minkowski(point);
            ways[found] = along * (1 / sqrt(along.minkowski(along)));
            found += 1;
        }
    }
    return ways;
}

Position onFace(Position face, ref const Vec4!double[2] ways, double first, double second) {
    Vec4!double point = (face.local * Point!float.origin()).v.as!double();
    return Position(face.node, Motion!float.shiftTo((point + ways[0] * first + ways[1] * second).toPoint().as!float()));
}

bool isFlatGrass(ref Script shot, Position face) {
    Graph* graph = &shot.game.world.graph;
    Vec4!double[2] ways = faceWays(*graph, face);
    double cell = cellLengthOf(graph.layout);
    float half = shot.game.blockLength().value / 2;
    bool flat = true;
    foreach (first; -1 .. 2) {
        foreach (second; -1 .. 2) {
            Position on = (*graph).ensureNormalized(onFace(face, ways, first * cell, second * cell));
            Vec3!float up = gravityAt(*graph, on).up;
            Maybe!Material under = materialAt(shot, (*graph).movedBy(on, up.scaled(-half)));
            flat = flat && under.exists && under.value == shot.game.materialNamed(PATCH_GRASS) && isOpenAbove(shot, (*graph).movedBy(on, up.scaled(-half)));
        }
    }
    return flat;
}

Maybe!Position sunlitGrass(ref Script shot, double yaw, float blocks) {
    shot.look(degrees(yaw), degrees(0));
    shot.step();
    Position ahead = aheadOf(shot, blocks * shot.game.blockLength().value);
    shot.look(degrees(-yaw), degrees(0));
    shot.step();
    Maybe!Position grass = walk.ensureNearest(shot, ahead, shot.game.materialNamed(PATCH_GRASS), PATCH_RINGS);
    Maybe!Position made;
    if (grass.exists && isOpenAbove(shot, grass.value)) {
        Graph* graph = &shot.game.world.graph;
        Vec3!float up = gravityAt(*graph, grass.value).up;
        Position face = faceCenterOf(graph.layout, (*graph).movedBy(grass.value, up.scaled(shot.game.blockLength().value / 2)));
        if (seenFromEye(shot.game.world, face).c[1] < 0 && isInSight(shot, face) && isFlatGrass(shot, face)) {
            made = Maybe!Position.of(face);
        }
    }
    return made;
}

bool isInSight(ref Script shot, Position face) {
    LocalWorld* world = &shot.game.world;
    Vec4!float seen = seenFromEye(*world, face);
    float spread = sqrtf(seen.c[0] * seen.c[0] + seen.c[1] * seen.c[1] + seen.c[2] * seen.c[2]);
    Vec3!float toward = Vec3!float(seen.c[0] / spread, seen.c[1] / spread, seen.c[2] / spread);
    float far = asinhf(spread);
    float stride = cast(float)(cellLengthOf(world.graph.layout) / 4);
    float travelled = stride;
    bool clear = true;
    while (clear && travelled < far - stride) {
        Point!float at = (eyeOf(*world) * Motion!float.shift(toward.scaled(travelled))) * Point!float.origin();
        clear = !isOccludingAt(shot, world.graph.ensureNormalized(Position(world.cameraPosition.node, Motion!float.shiftTo(at))));
        travelled += stride;
    }
    return clear;
}

Maybe!Position patchFrom(ref Script shot, float least, double yaw, double turnStep, uint turns) {
    Maybe!Position found;
    uint step = 0;
    while (!found.exists && step < PATCH_STEPS) {
        uint turn = 0;
        while (!found.exists && turn < turns) {
            double side = turnStep * ((turn + 1) / 2);
            if (turn % 2 == 1) {
                side = -side;
            }
            found = sunlitGrass(shot, yaw + side, least + step * PATCH_STEP_BLOCKS);
            turn += 1;
        }
        step += 1;
    }
    return found;
}

float walkedBlocks(ref Script shot, double seconds) {
    return cast(float)(shot.game.character.walkSpeed.value * seconds / shot.game.blockLength().value);
}

void lookAt(ref Script shot, Position at) {
    Vec4!float seen = seenFromEye(shot.game.world, at);
    shot.look(Angle(atan2f(seen.c[0], -seen.c[2])), Angle(-atan2f(seen.c[1], sqrtf(seen.c[0] * seen.c[0] + seen.c[2] * seen.c[2]))));
}

void lookAbove(ref Script shot, Position at) {
    lookAt(shot, at);
    shot.look(degrees(0), degrees(-PATCH_BELOW_CENTER));
}

void walkLooking(ref Script shot, Position at, Key key, double seconds) {
    uint steps = cast(uint)(seconds / shot.timestep.value);
    shot.hold(key);
    foreach (_; 0 .. steps) {
        lookAbove(shot, at);
        shot.step();
    }
    shot.release(key);
}

void walkTurn(ref Script shot) {
    shot.setTimestep(FILM_STEP);
    Maybe!Position patch = patchFrom(shot, PATCH_PAST_TURN * walkedBlocks(shot, WALK_TURN_SECONDS), WALK_TURN_DEGREES / 2, PATCH_NEAR_TURN, PATCH_NEAR_TURNS);
    shot.check(patch.exists, "no grass open to the sky and in sight lies ahead of spawn");
    shot.aimed = patch;
    shot.roll();
    shot.hold(Key.forward);
    shot.ease(degrees(WALK_TURN_DEGREES), degrees(0), WALK_TURN_SECONDS);
    shot.release(Key.forward);
}

enum double TREELINE_SECONDS = 2.2;

void treeline(ref Script shot) {
    shot.setTimestep(FILM_STEP);
    Maybe!Position patch = patchFrom(shot, walkedBlocks(shot, TREELINE_SECONDS) + PATCH_BEYOND_BLOCKS, 0, PATCH_TURN, PATCH_TURNS);
    shot.check(patch.exists, "no grass open to the sky and in sight lies around spawn");
    if (patch.exists) {
        shot.aimed = patch;
        lookAbove(shot, patch.value);
        shot.step();
        shot.roll();
        walkLooking(shot, patch.value, Key.forward, TREELINE_SECONDS);
        walkLooking(shot, patch.value, Key.back, TREELINE_SECONDS);
    }
}

enum double MOUTH_BACK_SECONDS = 2;
enum size_t MOUTH_INSIDE_STOP = 28;
enum double MOUTH_DARK_SECONDS = 8;

void caveMouth(ref Script shot) {
    shot.structure("caves");
    shot.setTimestep(FILM_STEP);
    shot.enterRoute();
    shot.wait(SETTLE_SECONDS);
    shot.look(shot.needWaypoint(2).yaw, degrees(0));
    shot.press(MOUTH_BACK_SECONDS, Key.back);
    Graph* graph = &shot.game.world.graph;
    RouteStop inside = graph.structures.blueprint.route.slice()[MOUTH_INSIDE_STOP];
    shot.aimed = Maybe!Position.of(walk.columnPosition(shot, inside.site, inside.spot.x, inside.spot.y, inside.spot.z));
    shot.roll();
    climb.follow(shot, Maybe!size_t.of(MOUTH_INSIDE_STOP));
    shot.wait(MOUTH_DARK_SECONDS);
}

enum double MOUTH_OUT_SECONDS = 3;

void caveExit(ref Script shot) {
    shot.structure("caves");
    shot.setTimestep(FILM_STEP);
    shot.enterRoute();
    shot.wait(SETTLE_SECONDS);
    Graph* graph = &shot.game.world.graph;
    const(RouteStop)[] route = graph.structures.blueprint.route.slice()[0 .. MOUTH_INSIDE_STOP + 1];
    Position[MOUTH_INSIDE_STOP + 1] back;
    foreach (index, stop; route) {
        back[MOUTH_INSIDE_STOP - index] = walk.columnPosition(shot, stop.site, stop.spot.x, stop.spot.y, stop.spot.z);
    }
    shot.aimed = Maybe!Position.of(back[MOUTH_INSIDE_STOP]);
    climb.follow(shot, Maybe!size_t.of(MOUTH_INSIDE_STOP));
    shot.roll();
    shot.wait(SETTLE_SECONDS);
    climb.followStops(shot, back[1 .. $]);
    shot.look(shot.needWaypoint(1).yaw, degrees(0));
    shot.press(MOUTH_BACK_SECONDS, Key.back);
    shot.wait(MOUTH_OUT_SECONDS);
}

enum double PLACED_SECONDS = 3;

void teleport(ref Script shot) {
    shot.setTimestep(FILM_STEP);
    Position start = shot.game.characterState.position;
    Maybe!Position patch = patchFrom(shot, PATCH_BEYOND_BLOCKS, 0, PATCH_TURN, PATCH_TURNS);
    Maybe!Position under = ensureUnderGround(shot, Beneath.open);
    shot.check(patch.exists && under.exists, "no grass open to the sky around spawn, or no open void under a ground vertex near spawn");
    if (patch.exists && under.exists) {
        shot.aimed = patch;
        shot.mode(MovementMode.noclip);
        shot.roll();
        shot.wait(1);
        shot.game.placeAt(under.value, Length(0));
        shot.wait(PLACED_SECONDS);
        shot.game.placeAt(start, Length(0));
        lookAbove(shot, patch.value);
        shot.wait(PLACED_SECONDS);
    }
}

void tunnelWalk(ref Script shot) {
    shot.structure("mouth tunnel");
    shot.setTimestep(FILM_STEP);
    shot.enterRoute();
    shot.wait(SETTLE_SECONDS);
    Graph* graph = &shot.game.world.graph;
    RouteStop last = graph.structures.blueprint.route.slice()[$ - 1];
    shot.aimed = Maybe!Position.of(walk.columnPosition(shot, last.site, last.spot.x, last.spot.y, last.spot.z));
    shot.roll();
    climb.follow(shot, Maybe!size_t.init);
    shot.wait(MOUTH_DARK_SECONDS);
}

enum double FLY_AHEAD_SECONDS = 2;
enum double FLY_AHEAD_PITCH = -10;
enum float FLY_AHEAD_RISE = 0.4f;

void flyAhead(ref Script shot) {
    shot.setTimestep(FILM_STEP);
    shot.mode(MovementMode.noclip);
    shot.press(FLY_AHEAD_RISE / NOCLIP_SPEED, Key.jump);
    shot.look(degrees(0), degrees(FLY_AHEAD_PITCH));
    shot.roll();
    shot.hold(Key.forward);
    shot.wait(FLY_AHEAD_SECONDS);
    shot.release(Key.forward);
}

enum double SEAM_PAN_DEGREES = 10;
enum double SEAM_PAN_SECONDS = 1;

void hollowSeam(ref Script shot) {
    hollowEdgeView!(0, 0, -25)(shot);
    shot.setTimestep(FILM_STEP);
    shot.roll();
    shot.ease(degrees(SEAM_PAN_DEGREES), degrees(0), SEAM_PAN_SECONDS);
}

enum uint FACE_STEPS = 360;
enum float FACE_STRIDE_CELLS = 0.1f;
enum double FACE_PITCH = 35;
enum float FACE_RISE = 0.3f;
enum double FACE_UNDER_PITCH = 20;
enum float FACE_SEARCH_REACH = 1.5f;
enum uint FACE_HALVINGS = 20;
enum uint FACE_SEARCH_RINGS = 4;
enum float FACE_BELOW_LEAVES = 0.13f;
enum float FACE_VALLEY_RISE = 0.05f;

Position aheadOf(ref Script shot, float apart) {
    LocalWorld* world = &shot.game.world;
    Point!float at = (eyeOf(*world) * Motion!float.shift(CAMERA_FORWARD.scaled(apart))) * Point!float.origin();
    return world.graph.ensureNormalized(Position(world.cameraPosition.node, Motion!float.shiftTo(at)));
}

bool isSolidAt(ref Script shot, Position placed) {
    Maybe!Material held = materialAt(shot, placed);
    return held.exists && held.value != Material.none && !shot.game.loaded.materials.seeThrough.has(held.value);
}

bool isOccludingAt(ref Script shot, Position placed) {
    Maybe!Material held = materialAt(shot, placed);
    return held.exists && shot.game.loaded.materials.isOccluding(held.value);
}

Maybe!Material materialAt(ref Script shot, Position placed) {
    Graph* graph = &shot.game.world.graph;
    Maybe!CellKey key = cellKeyOf(*graph, placed.node, placed.local * Point!float.origin());
    Maybe!Material made;
    if (key.exists) {
        const(Chunk)* chunk = graph.chunks.at(ChunkSlot(graph.slotOf(placed.node).value, key.value.chunk.corner));
        if (chunk.state == ChunkState.populated) {
            made = Maybe!Material.of(chunk.voxels.at(key.value.cell));
        }
    }
    return made;
}

Maybe!Position faceAhead(ref Script shot) {
    float stride = cast(float)(cellLengthOf(shot.game.world.graph.layout) / 4);
    float travelled = stride;
    while (travelled < FACE_SEARCH_REACH && !isSolidAt(shot, aheadOf(shot, travelled))) {
        travelled += stride;
    }
    Maybe!Position made;
    if (travelled < FACE_SEARCH_REACH) {
        float low = travelled - stride;
        float high = travelled;
        foreach (_; 0 .. FACE_HALVINGS) {
            float middle = (low + high) / 2;
            if (isSolidAt(shot, aheadOf(shot, middle))) {
                high = middle;
            } else {
                low = middle;
            }
        }
        made = Maybe!Position.of(faceCenterOf(shot.game.world.graph.layout, aheadOf(shot, low)));
    }
    return made;
}

Position faceCenterOf(ChunkLayout layout, Position on) {
    ChunkPoint inChunk = chunkPointOf(on.local * Point!float.origin());
    float[3] grid;
    uint axis = 0;
    float nearest = float.infinity;
    foreach (each; 0 .. 3) {
        grid[each] = layout.cubeToGrid(inChunk.coords[each]);
        float off = fabsf(grid[each] - floorf(grid[each] + 0.5f));
        if (off < nearest) {
            nearest = off;
            axis = each;
        }
    }
    float[3] cube;
    foreach (each; 0 .. 3) {
        if (each == axis) {
            cube[each] = layout.gridToCube(floorf(grid[each] + 0.5f));
        } else {
            cube[each] = layout.gridToCube(floorf(grid[each]) + 0.5f);
        }
    }
    Point!float center = (cubeToNode(inChunk.corner) * Vec4!float([cube[0], cube[1], cube[2], 1])).toPoint();
    return Position(on.node, Motion!float.shiftTo(center));
}

void faceAround(float rise, double pitch)(ref Script shot) {
    shot.setTimestep(FILM_STEP);
    shot.mode(MovementMode.noclip);
    if (rise > 0) {
        shot.press(rise / NOCLIP_SPEED, Key.jump);
    }
    shot.look(degrees(0), degrees(pitch));
    shot.step();
    shot.game.generateWithin(shot.game.world.cameraPosition, Length(FACE_SEARCH_REACH));
    Maybe!Position face = faceAhead(shot);
    shot.check(face.exists, "no block lies under the crosshair");
    if (face.exists) {
        shot.aimed = face;
        float stride = cast(float)(FACE_STRIDE_CELLS * cellLengthOf(shot.game.world.graph.layout));
        Speed resting = shot.game.character.noclipSpeed;
        shot.roll();
        foreach (_; 0 .. FACE_STEPS) {
            if (!shot.isFailed) {
                Vec4!float seen = seenFromEye(shot.game.world, face.value);
                shot.look(Angle(atan2f(seen.c[0], -seen.c[2])), Angle(-atan2f(seen.c[1], sqrtf(seen.c[0] * seen.c[0] + seen.c[2] * seen.c[2]))));
                shot.game.character.noclipSpeed = Speed(stride / shot.timestep.value);
                shot.hold(Key.left);
                shot.step();
                shot.release(Key.left);
            }
        }
        shot.game.character.noclipSpeed = resting;
    }
}

void faceNear(string material, float lift, float rise, double pitch)(ref Script shot) {
    shot.defaultWorld();
    walk.spawn(shot);
    Maybe!Position found = walk.ensureNearest(shot, shot.game.characterState.position, shot.game.materialNamed(material), FACE_SEARCH_RINGS);
    shot.check(found.exists, "no %s lies within %u hops of spawn", material.ptr, FACE_SEARCH_RINGS);
    if (found.exists) {
        shot.mode(MovementMode.noclip);
        shot.game.placeAt(found.value, Length(lift));
        faceAround!(rise, pitch)(shot);
    }
}

immutable NamedScript[] FACE_SPAWN = [
    NamedScript("face/spawn", &faceAround!(FACE_RISE, FACE_PITCH)),
];

void faceInValley(ref Script shot) {
    shot.defaultWorld();
    walk.spawn(shot);
    Maybe!Valley valley = ensureValley(shot);
    shot.check(valley.exists, "no valley lies around spawn");
    if (valley.exists) {
        standInValley(shot, valley.value);
        faceAround!(FACE_VALLEY_RISE, FACE_UNDER_PITCH)(shot);
    }
}

immutable NamedScript[] FACE_VALLEY = [
    NamedScript("face/valley", &faceInValley),
];

immutable NamedScript[] FACE_TREES = [
    NamedScript("face/trees", &faceNear!("base:oak-leaves", -FACE_BELOW_LEAVES, 0, FACE_UNDER_PITCH)),
];

immutable NamedScript[] SEAM = [
    NamedScript("hollow/seam", &hollowSeam),
];

immutable NamedScript[] TRAILER = [
    NamedScript("trailer/takeoff", &takeOff),
    NamedScript("trailer/citylap", &cityLap),
    NamedScript("trailer/straight", &straightPass),
    NamedScript("trailer/backrooms", &backrooms),
    NamedScript("trailer/library", &library),
    NamedScript("trailer/lattice", &lattice),
    NamedScript("trailer/above", &cityFromAbove),
];

immutable NamedScript[] PAN = [
    NamedScript("pan", &pan),
];

immutable NamedScript[] WALK_TURN = [
    NamedScript("walkturn", &walkTurn),
];

immutable NamedScript[] TREELINE = [
    NamedScript("treeline", &treeline),
];

immutable NamedScript[] CAVE_MOUTH = [
    NamedScript("cavemouth", &caveMouth),
];

immutable NamedScript[] CAVE_EXIT = [
    NamedScript("caveexit", &caveExit),
];

immutable NamedScript[] TELEPORT = [
    NamedScript("teleport", &teleport),
];

immutable NamedScript[] TUNNEL_WALK = [
    NamedScript("tunnelwalk", &tunnelWalk),
];

void sightTour(ref Script shot) {
    shot.defaultWorld();
    shot.game.rules = Rules.creative;
    shot.setTimestep(FILM_STEP);
    shot.roll();
    foreach (index; 0 .. sightCount(shot.game.world.graph)) {
        const(char)[] title = sightAt(shot.game.world.graph, index).title;
        fprintf(shot.report, "sighttour: going to %.*s\n", cast(int) title.length, title.ptr);
        shot.check(arriveAtSight(shot.game, index, firstArrivalOf(shot.game, index)), "found no %.*s", cast(int) sightAt(shot.game.world.graph, index).title.length, sightAt(shot.game.world.graph, index).title.ptr);
        shot.step();
    }
}

immutable NamedScript[] SIGHT_TOUR = [
    NamedScript("sighttour", &sightTour),
];

immutable NamedScript[] FLY_AHEAD = [
    NamedScript("flyahead", &flyAhead),
];

immutable NamedFilm[] FILMS = [
    NamedFilm("trailer", TRAILER),
    NamedFilm("pan", PAN),
    NamedFilm("walkturn", WALK_TURN),
    NamedFilm("treeline", TREELINE),
    NamedFilm("cavemouth", CAVE_MOUTH),
    NamedFilm("caveexit", CAVE_EXIT),
    NamedFilm("teleport", TELEPORT),
    NamedFilm("tunnelwalk", TUNNEL_WALK),
    NamedFilm("flyahead", FLY_AHEAD),
    NamedFilm("sighttour", SIGHT_TOUR),
    NamedFilm("hollowseam", SEAM),
    NamedFilm("facespawn", FACE_SPAWN),
    NamedFilm("facevalley", FACE_VALLEY),
    NamedFilm("facetrees", FACE_TREES),
];
