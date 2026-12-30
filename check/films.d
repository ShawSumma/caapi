module check.films;

import core.math : sqrt;
import core.stdc.math : asinhf, atan2f, fabsf, floorf, sqrtf;
import core.stdc.stdio : fprintf;
import base.array : Array;
import base.maybe : Maybe;
import base.units : Angle, Length, Speed, Time;
import base.vector3 : Vec3, scaled;
import check.aiming : eyeOf, seenFromEye;
import check.caves : MouthKind, Over, enterCaves, enterOver;
import climb = check.climb;
import check.grounds : Beneath, Valley, ensureUnderGround, ensureValley, isSolidAt, standInValley;
import check.hollow : hollowEdgeView;
import check.library : enterLibrary;
import check.looking : checkFound, enterLattice, enterMouth, onStairs;
import check.scenes : PLAIN;
import check.script : NamedScript, Script, degrees;
import walk = check.walk : NOCLIP_SPEED, SETTLE_SECONDS, STRAIGHT_DOWN_DEGREES;
import client.camera : CAMERA_FORWARD;
import client.hosting : cellLengthOf;
import client.sights : sightAt, sightCount;
import client.world : LocalWorld;
import common.character.controller : MovementMode, movedBy;
import common.graph : Graph;
import common.material : Material, isOccluding;
import common.node : ChunkLayout;
import common.position : Position;
import common.worldgen.blueprint : RouteStop;
import common.worldgen.gravity : gravityAt;
import common.worldgen.horospheres : ChunkPoint, chunkPointOf;
import geometry.honeycomb : cubeToNode;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.connector.settings : Routing, Style;
import plugins.game.bindings : Rules;
import plugins.game.finding : arriveAtSight, firstArrivalOf;
import plugins.game.keys : Key;
import plugins.grounds.tags : WILD;

enum Time FILM_STEP = Time(1.0f / 30);
enum float BLOCK_EDGE = 1.0613f;
enum double LEG_SECONDS = 3;
enum double TURN_SECONDS = 1;
enum uint PENTAGON_LEGS = 5;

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
    enterOver(shot, Over.city);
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
    onStairs!(Style.straight, PLAIN, WILD, Routing.routed)(shot);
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
    enterOver(shot, Over.backrooms);
    shot.setTimestep(FILM_STEP);
    shot.mode(MovementMode.noclip);
    shot.roll();
    shot.glide(Key.forward, 2.0f, degrees(-40), degrees(0), 8);
    shot.glide(Key.forward, 1.5f, degrees(70), degrees(-5), 6);
}

void library(ref Script shot) {
    enterLibrary(shot);
    shot.setTimestep(FILM_STEP);
    shot.mode(MovementMode.noclip);
    shot.roll();
    shot.glide(Key.forward, 1.5f, degrees(60), degrees(-5), 8);
    shot.glide(Key.forward, 1.5f, degrees(-90), degrees(5), 8);
}

void lattice(ref Script shot) {
    enterLattice(shot);
    shot.setTimestep(FILM_STEP);
    shot.mode(MovementMode.noclip);
    shot.roll();
    shot.glide(Key.forward, 3.0f, degrees(120), degrees(-20), 10);
}

void cityFromAbove(ref Script shot) {
    enterOver(shot, Over.city);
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
    uint above = 1;
    while (above <= PATCH_SKY_BLOCKS && !isSolidAt(shot, (*graph).movedBy(grass, up.scaled(above * block)))) {
        above += 1;
    }
    return above > PATCH_SKY_BLOCKS;
}

Vec4!double[2] faceWays(ref const Graph graph, Position face) {
    Vec4!double point = (face.local * Point!float.origin()).v.as!double();
    ChunkPoint inChunk = chunkPointOf(face.local * Point!float.origin());
    uint normal = nearestAxis(graph.layout, inChunk);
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

uint nearestAxis(ChunkLayout layout, ref const ChunkPoint inChunk) {
    uint axis = 0;
    float nearest = float.infinity;
    foreach (each; 0 .. 3) {
        float grid = layout.cubeToGrid(inChunk.coords[each]);
        float off = fabsf(grid - floorf(grid + 0.5f));
        if (off < nearest) {
            nearest = off;
            axis = each;
        }
    }
    return axis;
}

Position onFace(Position face, ref const Vec4!double[2] ways, double first, double second) {
    Vec4!double point = (face.local * Point!float.origin()).v.as!double();
    return Position(face.node, Motion!float.shiftTo((point + ways[0] * first + ways[1] * second).toPoint().as!float()));
}

bool isGrassUnder(ref Script shot, Position face, ref const Vec4!double[2] ways, double first, double second) {
    Graph* graph = &shot.game.world.graph;
    Position on = (*graph).ensureNormalized(onFace(face, ways, first, second));
    Position under = (*graph).movedBy(on, gravityAt(*graph, on).up.scaled(-shot.game.blockLength().value / 2));
    return walk.isOf(walk.generatedAt(shot, under), shot.base.grass) && isOpenAbove(shot, under);
}

bool isFlatGrass(ref Script shot, Position face) {
    Vec4!double[2] ways = faceWays(shot.game.world.graph, face);
    double cell = cellLengthOf(shot.game.world.graph.layout);
    uint spot = 0;
    while (spot < 9 && isGrassUnder(shot, face, ways, (spot % 3 - 1.0) * cell, (spot / 3 - 1.0) * cell)) {
        spot += 1;
    }
    return spot == 9;
}

Maybe!Position sunlitGrass(ref Script shot, double yaw, float blocks) {
    shot.look(degrees(yaw), degrees(0));
    shot.step();
    Position ahead = aheadOf(shot, blocks * shot.game.blockLength().value);
    shot.look(degrees(-yaw), degrees(0));
    shot.step();
    Maybe!Position grass = walk.ensureNearest(shot, ahead, shot.base.grass, PATCH_RINGS);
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

bool isOccludingAt(ref Script shot, Position placed) {
    Maybe!Material held = walk.generatedAt(shot, placed);
    return held.exists && shot.game.loaded.materials.isOccluding(held.value);
}

float spreadOf(Vec4!float seen) {
    return sqrtf(seen.c[0] * seen.c[0] + seen.c[1] * seen.c[1] + seen.c[2] * seen.c[2]);
}

bool isInSight(ref Script shot, Position face) {
    LocalWorld* world = &shot.game.world;
    Vec4!float seen = seenFromEye(*world, face);
    float spread = spreadOf(seen);
    Vec3!float toward = Vec3!float(seen.c[0] / spread, seen.c[1] / spread, seen.c[2] / spread);
    float far = asinhf(spread);
    float stride = cast(float)(cellLengthOf(world.graph.layout) / 4);
    float travelled = stride;
    while (travelled < far - stride && !isOccludingAt(shot, alongSight(shot, toward, travelled))) {
        travelled += stride;
    }
    return !(travelled < far - stride);
}

Position alongSight(ref Script shot, Vec3!float toward, float apart) {
    LocalWorld* world = &shot.game.world;
    Point!float at = (eyeOf(*world) * Motion!float.shift(toward.scaled(apart))) * Point!float.origin();
    return world.graph.ensureNormalized(Position(world.cameraPosition.node, Motion!float.shiftTo(at)));
}

Position aheadOf(ref Script shot, float apart) {
    return alongSight(shot, CAMERA_FORWARD, apart);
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
enum double MOUTH_DARK_SECONDS = 8;
enum double MOUTH_OUT_SECONDS = 3;

Position stopOf(ref Script shot, size_t index) {
    RouteStop stop = shot.game.world.graph.structures.blueprint.route.slice()[index];
    return walk.columnPosition(shot, stop.site, stop.spot.x, stop.spot.y, stop.spot.z);
}

size_t beforeCaves(ref Script shot) {
    enterCaves(shot);
    shot.setTimestep(FILM_STEP);
    shot.enterRoute();
    shot.wait(SETTLE_SECONDS);
    return shot.game.world.graph.structures.blueprint.route.length / 2 - 2;
}

void caveMouth(ref Script shot) {
    size_t inside = beforeCaves(shot);
    shot.look(shot.needWaypoint(2).yaw, degrees(0));
    shot.press(MOUTH_BACK_SECONDS, Key.back);
    shot.aimed = Maybe!Position.of(stopOf(shot, inside));
    shot.roll();
    climb.follow(shot, Maybe!size_t.of(inside));
    shot.wait(MOUTH_DARK_SECONDS);
}

void caveExit(ref Script shot) {
    size_t inside = beforeCaves(shot);
    Array!Position back;
    foreach (index; 0 .. inside) {
        back.append(stopOf(shot, inside - 1 - index));
    }
    shot.aimed = Maybe!Position.of(stopOf(shot, 0));
    climb.follow(shot, Maybe!size_t.of(inside));
    shot.roll();
    shot.wait(SETTLE_SECONDS);
    climb.followStops(shot, back.slice());
    back.release();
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
    enterMouth!(MouthKind.tunnel)(shot);
    shot.setTimestep(FILM_STEP);
    shot.enterRoute();
    shot.wait(SETTLE_SECONDS);
    if (!shot.isFailed) {
        shot.aimed = Maybe!Position.of(stopOf(shot, shot.game.world.graph.structures.blueprint.route.length - 1));
        shot.roll();
        climb.follow(shot, Maybe!size_t.init);
        shot.wait(MOUTH_DARK_SECONDS);
    }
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
    shot.press(FLY_AHEAD_SECONDS, Key.forward);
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
    uint axis = nearestAxis(layout, inChunk);
    float[3] cube;
    foreach (each; 0 .. 3) {
        float grid = layout.cubeToGrid(inChunk.coords[each]);
        if (each == axis) {
            cube[each] = layout.gridToCube(floorf(grid + 0.5f));
        } else {
            cube[each] = layout.gridToCube(floorf(grid) + 0.5f);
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
        uint steps = 0;
        while (steps < FACE_STEPS && !shot.isFailed) {
            lookAt(shot, face.value);
            shot.game.character.noclipSpeed = Speed(stride / shot.timestep.value);
            shot.hold(Key.left);
            shot.step();
            shot.release(Key.left);
            steps += 1;
        }
        shot.game.character.noclipSpeed = resting;
    }
}

void faceNear(alias block, float lift, float rise, double pitch)(ref Script shot) {
    shot.defaultWorld();
    walk.spawn(shot);
    Material wanted = block(shot);
    Maybe!Position found = walk.ensureNearest(shot, shot.game.characterState.position, wanted, FACE_SEARCH_RINGS);
    checkFound(shot, found.exists, wanted);
    if (found.exists) {
        shot.mode(MovementMode.noclip);
        shot.game.placeAt(found.value, Length(lift));
        faceAround!(rise, pitch)(shot);
    }
}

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

void sightTour(ref Script shot) {
    shot.defaultWorld();
    shot.game.rules = Rules.creative;
    shot.setTimestep(FILM_STEP);
    shot.roll();
    foreach (index; 0 .. sightCount(shot.game.world.graph)) {
        const(char)[] title = sightAt(shot.game.world.graph, index).title;
        fprintf(shot.report, "going to %.*s\n", cast(int) title.length, title.ptr);
        shot.check(arriveAtSight(shot.game, index, firstArrivalOf(shot.game, index)), "found no %.*s", cast(int) title.length, title.ptr);
        shot.step();
    }
}

immutable NamedScript[] FILMS = [
    NamedScript("film/trailer/takeoff", &takeOff),
    NamedScript("film/trailer/citylap", &cityLap),
    NamedScript("film/trailer/straight", &straightPass),
    NamedScript("film/trailer/backrooms", &backrooms),
    NamedScript("film/trailer/library", &library),
    NamedScript("film/trailer/lattice", &lattice),
    NamedScript("film/trailer/above", &cityFromAbove),
    NamedScript("film/pan", &pan),
    NamedScript("film/walkturn", &walkTurn),
    NamedScript("film/treeline", &treeline),
    NamedScript("film/cavemouth", &caveMouth),
    NamedScript("film/caveexit", &caveExit),
    NamedScript("film/teleport", &teleport),
    NamedScript("film/tunnelwalk", &tunnelWalk),
    NamedScript("film/flyahead", &flyAhead),
    NamedScript("film/sighttour", &sightTour),
    NamedScript("film/hollowseam", &hollowSeam),
    NamedScript("film/facespawn", &faceAround!(FACE_RISE, FACE_PITCH)),
    NamedScript("film/facevalley", &faceInValley),
    NamedScript("film/facetrees", &faceNear!((ref v) => v.base.oakLeaves, -FACE_BELOW_LEAVES, 0, FACE_UNDER_PITCH)),
];
