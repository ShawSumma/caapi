module check.staircases;

import core.stdc.math : fabs;
import base.array : Array;
import base.maybe : Maybe;
import check.claims : Measure, Topic, claim;
import check.script : Script, StepHook, degrees;
import walk = check.walk;
import base.vector3 : Vec3, dot, magnitude;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.structure : nodeToNode;
import common.worldgen.world : World;
import geometry.lorentz : Point, Shift = Motion;
import plugins.clones.clones : Clone, toggleRecording;
import plugins.controls.keys : Key;
import plugins.map.beacons : sightingOfPosition;
import plugins.session.game : RouteWaypoint;
import plugins.staircases.plugin : addStaircaseScenes;

enum Staircase : uint {
    alwaysUp,
    threeDowns,
    mobius,
}

enum float REACHED_WITHIN = 0.03f;
enum float REACHED_RISE = 0.05f;
enum float STEP_RISE = 0.02f;
enum uint MOST_STEPS = 1500;

Position bodyOf(ref Script world) {
    return world.game.characterState.position;
}

float blockOf(ref Script world) {
    return world.game.blockLength().value;
}

bool walkTo(ref Script world, size_t stop, uint most) {
    uint steps = 0;
    bool there = false;
    world.hold(Key.forward);
    while (!world.isFailed && !there && steps < most) {
        RouteWaypoint waypoint = world.needWaypoint(stop);
        if (world.isOnGround() && waypoint.horizontal.value < REACHED_WITHIN && fabs(waypoint.rise.value) < REACHED_RISE) {
            there = true;
        } else {
            world.look(waypoint.yaw, degrees(0));
            world.step();
            world.release(Key.jump);
            if (world.isOnGround() && world.horizontalSpeed().value < walk.BLOCKED_SPEED && waypoint.rise.value > STEP_RISE) {
                world.hold(Key.jump);
            }
            steps += 1;
        }
    }
    world.release(Key.forward, Key.jump);
    if (!there) {
        RouteWaypoint left = world.needWaypoint(stop);
        const(char)[] below = walk.nameOf(world, walk.lookBelow(world));
        world.fail("stuck before stop %zu, %.4f away and %.4f up, on %.*s, footing %d", stop, cast(double) left.horizontal.value, cast(double) left.rise.value, cast(int) below.length, below.ptr, cast(int) world.footing());
    }
    return there;
}

bool walkTo(ref Script world, size_t stop) {
    return walkTo(world, stop, MOST_STEPS);
}

bool walkThrough(ref Script world, size_t from, size_t to) {
    size_t stop = from;
    bool walking = true;
    while (walking && stop <= to) {
        walking = walkTo(world, stop);
        stop += 1;
    }
    return walking;
}

float climbedBetween(ref Script world, Position from, Position to, Vec3!float up) {
    Graph* graph = &world.game.world.graph;
    Shift!float between = graph.view.nodeToNode(graph.slotOf(from.node).value, graph.slotOf(to.node).value);
    Point!float was = to.local.inverse() * (between * (from.local * Point!float.origin()));
    return -was.v.spatial().dot(up);
}

struct Climbing {
    Position last;
    float rose = 0;
    float sank = 0;

    void follow(ref Script world, Position now, Vec3!float up) {
        float climbed = climbedBetween(world, last, now, up);
        if (climbed > 0) {
            rose += climbed;
        } else {
            sank -= climbed;
        }
        last = now;
    }

    float net() const {
        return rose - sank;
    }
}

void bodyHook(ref Script world, void* context) {
    (cast(Climbing*) context).follow(world, bodyOf(world), world.game.characterState.up);
}

void cloneHook(ref Script world, void* context) {
    if (world.game.clones.length > 0) {
        const(Clone)* clone = world.game.clones.ptr[0];
        (cast(Climbing*) context).follow(world, clone.state.position, clone.state.up);
    }
}

void start(ref Script world, Staircase which) {
    Array!World scenes;
    scenes.addStaircaseScenes(&world.content.places.staircases);
    World chosen = scenes.ptr[which];
    scenes.release();
    world.scene(chosen);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
}

enum size_t LOOP_STOPS = 8;
enum uint LOOP_FLIGHTS = 4;
enum float LOOP_LEAST_CLIMB = 10;
enum float LOOP_CLOSES = 2;

void alwaysUp(ref Script world) {
    start(world, Staircase.alwaysUp);
    float block = blockOf(world);
    Position from = bodyOf(world);
    Climbing climbing = Climbing(from);
    float[LOOP_FLIGHTS] flights = 0;
    world.onStep(StepHook(&bodyHook, &climbing));
    toggleRecording(world.game);
    double began = world.time.value;
    bool walking = true;
    foreach (flight; 0 .. LOOP_FLIGHTS) {
        float before = climbing.net();
        walking = walking && walkThrough(world, 2 * flight + 2, 2 * flight + 3);
        flights[flight] = (climbing.net() - before) / block;
    }
    double lap = world.time.value - began;
    toggleRecording(world.game);
    world.onStep(StepHook.init);
    double gap = world.game.sightingOfPosition(from).distance.value / block;
    float least = flights[0];
    foreach (flight; flights) {
        if (flight < least) {
            least = flight;
        }
    }
    world.claim(Topic.structures, "Round the always-up loop every flight is a climb: a body that walks one lap of the ring of four flights, each in the down its zone declares, climbs on each of them and is back where it began.", walking && gap < LOOP_CLOSES && least > 0 && climbing.net() / block > LOOP_LEAST_CLIMB, Measure.of("blocks climbed on the first flight", flights[0]), Measure.of("on the second", flights[1]), Measure.of("on the third", flights[2]), Measure.of("on the fourth", flights[3]), Measure.of("blocks from the start after the lap", gap), Measure.of("seconds a lap", lap));
    world.claim(Topic.structures, "A log of the always-up loop never closes: the climbs from each landing to the next, added round to the first landing, give it a height over itself.", walking && gap < LOOP_CLOSES && climbing.net() / block > LOOP_LEAST_CLIMB, Measure.of("blocks the first landing stands over itself", climbing.net() / block), Measure.of("blocks risen", climbing.rose / block), Measure.of("blocks sunk", climbing.sank / block));
    world.check(world.game.clones.length > 0, "the lap recorded no clone");
    if (!world.isFailed) {
        Climbing monk = Climbing(world.game.clones.ptr[0].state.position);
        world.onStep(StepHook(&cloneHook, &monk));
        world.wait(2 * lap);
        world.onStep(StepHook.init);
        world.claim(Topic.structures, "A clone recorded on one lap of the always-up loop goes on climbing: over two more laps of its own it climbs as much again each time.", monk.net() / block > 2 * LOOP_LEAST_CLIMB, Measure.of("blocks the clone climbed in two laps", monk.net() / block), Measure.of("blocks it rose", monk.rose / block), Measure.of("blocks it sank", monk.sank / block), Measure.of("blocks the body climbed in one", climbing.net() / block));
    }
}

enum uint DOWNS = 3;
enum float FLIGHT_LEAST_CLIMB = 2.5f;
enum float HALL_CLOSES = 1.5f;

void threeDowns(ref Script world) {
    start(world, Staircase.threeDowns);
    float block = blockOf(world);
    bool walking = walkTo(world, 2);
    Position foot = bodyOf(world);
    Climbing climbing = Climbing(foot);
    float[DOWNS] flights = 0;
    world.onStep(StepHook(&bodyHook, &climbing));
    foreach (flight; 0 .. DOWNS) {
        float before = climbing.net();
        walking = walking && walkTo(world, 2 * flight + 3);
        flights[flight] = (climbing.net() - before) / block;
        walking = walking && walkTo(world, 2 * flight + 4);
    }
    world.onStep(StepHook.init);
    double gap = world.game.sightingOfPosition(foot).distance.value / block;
    world.claim(Topic.structures, "In the hall of three downs each of the three stair sets is climbed in a down of its own, and the third sets the body down at the foot of the first: three climbs that end where they began.", walking && gap < HALL_CLOSES && flights[0] > FLIGHT_LEAST_CLIMB && flights[1] > FLIGHT_LEAST_CLIMB && flights[2] > FLIGHT_LEAST_CLIMB, Measure.of("blocks climbed on the first set", flights[0]), Measure.of("on the second", flights[1]), Measure.of("on the third", flights[2]), Measure.of("blocks from the first foot at the end", gap));
}

enum float UNDER_BY = 1.5f;
enum float UNDER_WITHIN = 6;
enum float BACK_WITHIN = 2;

void mobius(ref Script world) {
    start(world, Staircase.mobius);
    float block = blockOf(world);
    Position from = bodyOf(world);
    float top = world.altitude().value;
    const(char)[] stood = walk.nameOf(world, walk.lookBelow(world));
    bool walking = walkThrough(world, 2, 6);
    float under = world.altitude().value;
    const(char)[] hung = walk.nameOf(world, walk.lookBelow(world));
    double below = world.game.sightingOfPosition(from).distance.value / block;
    Maybe!Position wire = walk.nearestAround(world, bodyOf(world), world.blocks.thinWire);
    walking = walking && walkThrough(world, 7, 11);
    double back = world.game.sightingOfPosition(from).distance.value / block;
    world.claim(Topic.structures, "One lap of the Mobius walkway ends on its underside: a body that walks off the plate's end, along the floor and up the corner stairs over the end wall comes to stand on the same plate from below, under where it began with the plate's wire by it, and a second lap brings it back on top.", walking && wire.exists && stood == hung && (top - under) / block > UNDER_BY && below < UNDER_WITHIN && back < BACK_WITHIN, Measure.of("stood on", stood), Measure.of("after a lap stood on", hung), Measure.of("blocks lower", (top - under) / block), Measure.of("blocks from the start", below), Measure.of("wire in reach", wire.exists), Measure.of("blocks from the start after two laps", back));
}

