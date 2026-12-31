module check.walk;

import core.stdc.math : atan2, ceil, cosf, sinf, sinh;
import base.maybe : Maybe;
import base.numbers : PI, RADIANS_PER_DEGREE, higherOf, lowerOf;
import base.units : Length, Time;
import base.vector3 : Vec3, ZERO_VECTOR, cross, magnitude, plus, rejectAlong, scaled;
import check.claims : Measure, Topic, claim;
import check.script : Script, StepHook, degrees;
import check.walls : buildLayers;
import client.camera : Camera;
import client.sights : nearestBlock;
import common.character.controller : Footing, MovementMode, perpendicularTo;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.graph : Graph;
import common.material : Material;
import common.node : Chunk, ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : edgeOf;
import common.worldgen.site : Turn;
import common.worldgen.structure : ColumnSpot, SiteFrame, columnPoint, moveToLevel, nodeToNode, rootSite, sitePlacement, turnSite;
import geometry.honeycomb : Face;
import geometry.lorentz : Point, Shift = Motion;
import plugins.controls.keys : Key;
import plugins.crafting.thrown : SolidProbe;
import plugins.screens.names : materialName;

enum float SPEED = 0.225f;
enum float SPEED_TOLERANCE = 0.0025f;
enum float BLOCKED_SPEED = SPEED / 2;
enum float HALF_HEIGHT = 0.045f;
enum float CONTACT_SKIN = 0.0005f;
enum float STANDING_ALTITUDE = HALF_HEIGHT + CONTACT_SKIN;
enum float ALTITUDE_TOLERANCE = 0.0001f;
enum float LEAST_BLOCK_EDGE = 0.035f;
enum float MOST_BLOCK_EDGE = 0.077f;
enum float FLY_SPEED = 0.4f;
enum float NOCLIP_SPEED = 0.6f;
enum double STRAIGHT_DOWN_DEGREES = 89;
enum double AHEAD_DEGREES = 30;
enum double TURN_SECONDS = 0.96;
enum double SETTLE_SECONDS = 0.48;
enum double LANDING_SECONDS = 2;
enum float CELL_SLACK = 1e-4f;
enum float SEARCH_REACH = 0.6f;
enum float HOP_DISTANCE = 0.6f;
enum size_t MOST_PORT_SITES = 4096;
enum int SHAFT_HALF = 4;
enum int TREAD_REACH_CELLS = SHAFT_HALF + 2;
enum float STAND_SKIN = 0.001f;

enum ClimbGoal : ubyte {
    timed,
    ontoStep,
}

struct Across {
    float walked = 0;
    float climbed = 0;
}

struct Motion {
    float excess = 0;
    float excessAt = 0;
    float cap = SPEED;
    float rise = 0;
    float lowest = 0;
    float highest = 0;
    uint offGround;
    Footing lastFooting;
}

const(char)[] nameOf(ref const Script world, Maybe!Material target) {
    if (target.exists) {
        return world.game.materialName(target.value);
    } else {
        return "nothing";
    }
}

bool isOf(Maybe!Material target, Material wanted) {
    return target.exists && target.value == wanted;
}

bool isAnyOf(Maybe!Material target, const(Material)[] wanted) {
    size_t index = 0;
    while (index < wanted.length && !isOf(target, wanted[index])) {
        index += 1;
    }
    return index < wanted.length;
}

uint solidCellsAt(ref Script world, Position at) {
    world.game.generateWithin(at, Length(0));
    SolidProbe probe = SolidProbe(world.game.bodySolid());
    visitCells(world.game.world.graph, at, Length(0), probe);
    return probe.solidCells;
}

void noclip(ref Script world, float distance, Key key) {
    world.press(distance / NOCLIP_SPEED, key);
}

void dive(ref Script world, float edges) {
    world.mode(MovementMode.noclip);
    noclip(world, edges * world.game.world.graph.view.edgeOf(), Key.sink);
}

Maybe!Material lookBelow(ref Script world) {
    world.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES));
    Maybe!Material below = world.targetMaterial();
    world.look(degrees(0), degrees(-STRAIGHT_DOWN_DEGREES));
    return below;
}

void spawn(ref Script world) {
    world.check(world.mode() == MovementMode.walk, "spawned walking");
    world.check(world.isOnGround(), "spawned standing on the ground");
}

void snapToCell(ref Script world) {
    Camera kept = world.game.camera;
    world.game.placeAt(world.game.world.graph.ensureNormalized(world.game.onCellCenter(world.game.characterState.position)), Length(0));
    world.game.camera = kept;
    world.game.followBody();
    world.game.updateView();
}

float apartOn(ref Script world, Position from, Position to) {
    const(Graph)* graph = &world.game.world.graph;
    Point!float there = graph.ownView.nodeToNode(graph.slotOf(from.node).value, graph.slotOf(to.node).value) * from.local * Point!float.origin();
    return there.distance(to.local * Point!float.origin());
}

Maybe!Position nearestAround(ref Script world, Position from, Material wanted) {
    world.game.generateWithin(from, Length(SEARCH_REACH));
    return nearestBlock(world.game.world.graph, from, wanted, Length(SEARCH_REACH));
}

Position hopped(ref Script world, Position from, float angle, float distance) {
    Vec3!float up = world.game.world.graph.ensureGravityAt(from).up;
    Vec3!float side = perpendicularTo(up).rejectAlong(up);
    Vec3!float first = side.scaled(1 / side.magnitude);
    Vec3!float second = up.cross(first);
    Vec3!float along = first.scaled(cosf(angle)).plus(second.scaled(sinf(angle)));
    return world.game.world.graph.ensureNormalized(Position(from.node, (from.local * Shift!float.shift(along.scaled(distance))).orthonormalized()));
}

Maybe!Position ensureNearest(ref Script world, Position from, Material wanted, uint rings) {
    Maybe!Position found = nearestAround(world, from, wanted);
    uint ring = 1;
    while (!found.exists && ring <= rings) {
        float radius = ring * HOP_DISTANCE;
        uint count = cast(uint) ceil(2 * PI * sinh(radius) / HOP_DISTANCE);
        uint index = 0;
        while (!found.exists && index < count) {
            found = nearestAround(world, hopped(world, from, index * 2 * PI / count, radius), wanted);
            index += 1;
        }
        ring += 1;
    }
    return found;
}

struct CellMaterial {
    Maybe!Material found;
    float nearest = CELL_SLACK;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        const(Chunk)* chunk = graph.chunks.at(slot);
        if (nearest > 0 && chunk.state == ChunkState.populated) {
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        float away = frame.cell(graph.layout, slot.corner, Vec3!int(x, y, z)).distanceTo(ZERO_VECTOR);
                        if (nearest > 0 && (!(away > 0) || away < nearest)) {
                            nearest = away;
                            found = Maybe!Material.of(chunk.voxels.at(cellIndex(graph.layout.dimension, x, y, z)));
                        }
                    }
                }
            }
        }
    }
}

Position columnPosition(ref Script world, SiteFrame site, float x, float y, float z) {
    Graph* graph = &world.game.world.graph;
    Point!float point = sitePlacement(site, graph.layout) * columnPoint(graph.layout, ColumnSpot(x, y, z));
    return (*graph).ensureNormalized(Position(graph.idAt(site.node), Shift!float.shiftTo(point)));
}

Position cellPosition(ref Script world, SiteFrame site, int x, int y, int z) {
    return columnPosition(world, site, x + 0.5f, y + 0.5f, z + 0.5f);
}

Maybe!Material generatedAt(ref Script world, Position at) {
    CellMaterial probe;
    visitCells(world.game.world.graph, at, Length(CELL_SLACK), probe);
    return probe.found;
}

Position ensureVertex(ref Graph graph, SiteFrame site) {
    Point!float vertex = sitePlacement(site, graph.layout) * Point!float.origin();
    return graph.ensureNormalized(Position(graph.idAt(site.node), Shift!float.shiftTo(vertex)));
}

SiteFrame ensureStart(ref Script world) {
    Graph* graph = &world.game.world.graph;
    return graph.view.moveToLevel(rootSite(graph.anchorSlot), 0);
}

SiteFrame[4] waysAt(ref Graph graph, SiteFrame foot) {
    return [foot, graph.view.turnSite(foot, Turn.right), graph.view.turnSite(graph.view.turnSite(foot, Turn.right), Turn.right), graph.view.turnSite(foot, Turn.left)];
}

void standAt(ref Script world, Position floor) {
    world.mode(MovementMode.noclip);
    world.game.placeAt(floor, Length(world.game.bodyExtent().value + STAND_SKIN));
    world.mode(MovementMode.walk);
    world.wait(SETTLE_SECONDS);
}

bool isNewel(int x, int y) {
    return (x == -1 || x == 0) && (y == -1 || y == 0);
}

struct TreadSeen {
    double degrees = 0;
    uint cells;
    Maybe!Material other;
}

TreadSeen treadIn(ref Script world, SiteFrame up, Material stair, int z) {
    double sumX = 0;
    double sumY = 0;
    uint cells = 0;
    Maybe!Material other;
    world.game.generateWithin(cellPosition(world, up, 0, 0, z), Length(TREAD_REACH_CELLS * world.game.blockLength().value));
    foreach (x; -SHAFT_HALF .. SHAFT_HALF) {
        foreach (y; -SHAFT_HALF .. SHAFT_HALF) {
            if (!isNewel(x, y)) {
                Maybe!Material held = generatedAt(world, cellPosition(world, up, x, y, z));
                if (isOf(held, stair)) {
                    sumX += x + 0.5;
                    sumY += y + 0.5;
                    cells += 1;
                } else if (held.exists && held.value != Material.none) {
                    other = held;
                }
            }
        }
    }
    return TreadSeen(atan2(sumY, sumX) / RADIANS_PER_DEGREE, cells, other);
}

void onSlope(ref Script world, double tilt, double heading) {
    world.plane(degrees(tilt));
    spawn(world);
    if (heading != 0) {
        world.turn(degrees(heading), degrees(0), TURN_SECONDS);
    }
    world.wait(SETTLE_SECONDS);
}

float forward(ref Script world, double seconds, float minFraction) {
    float start = world.traveled().value;
    world.press(seconds, Key.forward);
    float walked = world.traveled().value - start;
    float free = SPEED * seconds;
    const(char)[] facing = nameOf(world, world.targetMaterial());
    world.check(walked >= minFraction * free, "walked %.4f of an unobstructed %.4f, facing %.*s", walked, free, cast(int) facing.length, facing.ptr);
    return walked;
}

bool probeOnStep(ref Script world, float standing) {
    Maybe!Material below = lookBelow(world);
    return world.isOnGround() && world.altitude().value - standing > LEAST_BLOCK_EDGE / 2 && isOf(below, buildLayers(world)[0].material);
}

bool probeReached(ref Script world, ClimbGoal goal, float standing) {
    final switch (goal) {
        case ClimbGoal.ontoStep:
            return probeOnStep(world, standing);
        case ClimbGoal.timed:
            return false;
    }
}

void climbForward(ref Script world, double seconds, Time dt, ClimbGoal goal, float standing) {
    double deadline = world.time().value + seconds;
    world.hold(Key.forward);
    world.step(dt);
    bool reached = probeReached(world, goal, standing);
    while (!world.isFailed && world.time().value < deadline && !reached) {
        jumpIfBlocked(world);
        world.step(dt);
        reached = probeReached(world, goal, standing);
    }
    world.release(Key.forward, Key.jump);
}

void jumpIfBlocked(ref Script world) {
    world.release(Key.jump);
    if (world.isOnGround() && world.horizontalSpeed().value < BLOCKED_SPEED) {
        world.hold(Key.jump);
    }
}

void checkOnStep(ref Script world, float standing, const(char)* what) {
    world.check(world.isOnGround(), "%s: on ground", what);
    float rise = world.altitude().value - standing;
    world.check(rise > LEAST_BLOCK_EDGE / 2, "%s: rose %.4f", what, rise);
    Maybe!Material below = lookBelow(world);
    const(char)[] name = nameOf(world, below);
    world.check(isOf(below, buildLayers(world)[0].material), "%s: standing on %.*s", what, cast(int) name.length, name.ptr);
}

void checkStanding(ref Script world, const(char)* what) {
    float altitude = world.altitude().value;
    world.check(world.isOnGround(), "%s: on ground", what);
    world.check(altitude - STANDING_ALTITUDE <= ALTITUDE_TOLERANCE && STANDING_ALTITUDE - altitude <= ALTITUDE_TOLERANCE, "%s: standing at altitude %.5f (expected %.5f)", what, altitude, STANDING_ALTITUDE);
}

Across acrossSlope(ref Script world, double tilt, double heading, double seconds, float minFraction) {
    onSlope(world, tilt, heading);
    Motion motion;
    trackMotion(world, &motion);
    float start = world.altitude().value;
    float before = world.traveled().value;
    climbForward(world, seconds, world.timestep, ClimbGoal.timed, 0);
    float walked = world.traveled().value - before;
    float free = SPEED * seconds;
    const(char)[] facing = nameOf(world, world.targetMaterial());
    world.check(walked >= minFraction * free, "walked %.4f of an unobstructed %.4f, facing %.*s", walked, free, cast(int) facing.length, facing.ptr);
    world.wait(LANDING_SECONDS);
    world.onStep(StepHook.init);
    checkSpeedLimit(world, motion);
    world.check(world.isOnGround(), "on ground at the end");
    return Across(walked, world.altitude().value - start);
}

Motion motionFrom(ref Script world) {
    Motion motion;
    motion.lowest = world.altitude().value;
    motion.highest = motion.lowest;
    motion.lastFooting = world.footing();
    return motion;
}

void trackMotion(ref Script world, Motion* motion) {
    *motion = motionFrom(world);
    world.onStep(StepHook(&observeHook, motion));
}

void observeHook(ref Script world, void* context) {
    observe(world, *cast(Motion*) context);
}

void observe(ref Script world, ref Motion motion) {
    float speed = world.horizontalSpeed().value;
    float altitude = world.altitude().value;
    if (world.isOnGround()) {
        if (motion.lastFooting == Footing.airborne) {
            motion.cap = higherOf(SPEED, speed);
        }
        if (speed - motion.cap > motion.excess) {
            motion.excess = speed - motion.cap;
            motion.excessAt = world.time().value;
        }
        motion.cap = higherOf(SPEED, lowerOf(motion.cap, speed));
    } else {
        motion.offGround += 1;
    }
    motion.lastFooting = world.footing();
    motion.rise = higherOf(motion.rise, world.verticalSpeed().value);
    motion.lowest = lowerOf(motion.lowest, altitude);
    motion.highest = higherOf(motion.highest, altitude);
}

void checkSpeedLimit(ref Script world, ref const Motion motion) {
    world.claim(Topic.movement, "On the ground the body never moves faster than its walk speed, or than the speed it landed with.", motion.excess <= SPEED_TOLERANCE, Measure.of("largest excess", motion.excess), Measure.of("at second", motion.excessAt));
}
