module app.scripts.structure_climb;

import core.stdc.math : fabs;
import app.script : Script, StepHook, degrees;
import app.scripts.claims : Measure, Place, Topic, Trip, claim, passage;
import climb = app.scripts.climb;
import walk = app.scripts.walk;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.vector3 : Vec3, ZERO_VECTOR, magnitude, minus;
import common.position : Position;
import plugins.game.game : RouteWaypoint;

enum SpawnCheck : ubyte {
    skipped,
    checked,
}

void climbing(string name, float minClimb, SpawnCheck spawnCheck)(ref Script world) {
    world.structure(name);
    if (spawnCheck == SpawnCheck.checked) {
        walk.spawn(world);
    }
    climb.route(world, minClimb);
}

enum float CHAIN_LOWER_ALTITUDE = 1.5f;
enum float LEAST_MOVED = 0.5f;

void structureChain(ref Script world) {
    world.structure("chain");
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on the first city outside the connector's lower door");
    float start = world.altitude().value;
    world.check(start > CHAIN_LOWER_ALTITUDE, "starting only %.3f above the ground, not on the first city", start);
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints", reached);
    world.check(world.isOnGround(), "standing in the city risen from the first");
    world.check(fabs(world.altitude().value - start) > LEAST_MOVED, "ended %.3f above the ground from %.3f, still by the first city", world.altitude().value, start);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] below = walk.nameOf(world, world.targetMaterial());
    world.check(walk.isMaterial(world, world.targetMaterial(), "base:concrete"), "standing on %.*s instead of the connector's landing", cast(int) below.length, below.ptr);
    world.claim(Topic.structures, "A city can rise from a risen city: a body walks from the first up the connector and ends standing on its concrete landing in the second.", !world.isFailed, Measure.of("started this far over the ground", start), Measure.of("ended this far over it", world.altitude().value), Measure.of("standing on", below));
}

void risen(string name, float risenAltitude, string landing, string what)(ref Script world) {
    world.structure(name);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing at the start of the route");
    world.check(world.altitude().value < risenAltitude, "starting on the ground, %.3f up", world.altitude().value);
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints", reached);
    world.check(world.isOnGround(), "standing at the end of the route");
    world.claim(Topic.structures, "A connector's route leads on foot from the lower ground up onto the risen one.", world.altitude().value > risenAltitude, Measure.of("ended this high", world.altitude().value));
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] below = walk.nameOf(world, world.targetMaterial());
    world.check(walk.isMaterial(world, world.targetMaterial(), landing), "standing on %.*s instead of %.*s", cast(int) below.length, below.ptr, cast(int) what.length, what.ptr);
}

enum float TRIP_LEAST_RISE = 1.5f;
enum float TRIP_HOME_TOLERANCE = 0.1f;
enum float MOST_PULL_PER_STEP = 0.15f;

struct PullWatch {
    Vec3!float last = ZERO_VECTOR;
    float largest = 0;
    float highest = 0;
    float weakest = float.infinity;
    uint steps;
}

enum float LEAST_FLIGHT_PULL = 0.2f;

void pullWatchHook(ref Script world, void* context) {
    PullWatch* watch = cast(PullWatch*) context;
    Vec3!float pull = world.game.characterState.pull;
    watch.weakest = lowerOf(watch.weakest, pull.magnitude);
    if (watch.steps > 0) {
        watch.largest = higherOf(watch.largest, pull.minus(watch.last).magnitude);
    }
    watch.last = pull;
    watch.highest = higherOf(watch.highest, world.altitude().value);
    watch.steps += 1;
}

void roundTrip(string name, Place far = Place.flatGround)(ref Script world) {
    world.structure(name);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing at the start of the round trip");
    float start = world.altitude().value;
    PullWatch watch;
    world.onStep(StepHook(&pullWatchHook, &watch));
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.onStep(StepHook.init);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints", reached);
    world.check(world.isOnGround(), "standing at the end of the round trip");
    world.check(watch.highest - start > TRIP_LEAST_RISE, "rose only %.3f on the way", watch.highest - start);
    world.check(fabs(world.altitude().value - start) < TRIP_HOME_TOLERANCE, "came back to altitude %.3f from %.3f", world.altitude().value, start);
    world.claim(Topic.gravity, "On the way up to a risen ground and back down, the pull of gravity changes gradually and never jumps.", watch.largest <= MOST_PULL_PER_STEP, Measure.of("largest change in one step", watch.largest), Measure.of("rose", watch.highest - start));
    static if (far != Place.flatGround) {
        bool went = reached > 0 && watch.highest - start > TRIP_LEAST_RISE;
        world.passage(Place.flatGround, far, Trip.walked, went);
        world.passage(far, Place.flatGround, Trip.walked, went && fabs(world.altitude().value - start) < TRIP_HOME_TOLERANCE);
    }
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] below = walk.nameOf(world, world.targetMaterial());
    world.check(walk.isMaterial(world, world.targetMaterial(), "base:concrete"), "ended on %.*s instead of the lower landing", cast(int) below.length, below.ptr);
}

enum string STRAIGHT_SCENE = "stair straight wild wild round-trip";

void straightFlight(string scene)(ref Script world) {
    world.structure(scene);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "not standing outside the straight flight's lower door");
    Array!Position stops;
    foreach (ref stop; world.game.world.graph.structures.blueprint.route.slice()) {
        stops.append(walk.columnPosition(world, stop.site, stop.spot.x, stop.spot.y, stop.spot.z));
    }
    size_t up = stops.length / 2;
    if (!world.isFailed) {
        float start = world.altitude().value;
        PullWatch watch;
        world.onStep(StepHook(&pullWatchHook, &watch));
        size_t climbed = climb.followPath(world, stops.slice()[0 .. up], climb.Ledges.walked);
        RouteWaypoint missed = climb.waypointTo(world, stops.ptr[lowerOf(climbed, up - 1)]);
        const(char)[] ahead = walk.nameOf(world, world.targetMaterial());
        world.wait(walk.SETTLE_SECONDS);
        float risen = world.altitude().value - start;
        bool arrived = climbed == up && world.isOnGround() && walk.isMaterial(world, walk.lookBelow(world), "base:concrete");
        world.look(degrees(0), degrees(0));
        size_t returned = climb.followPath(world, stops.slice()[up .. $], climb.Ledges.walked);
        world.wait(walk.SETTLE_SECONDS);
        world.onStep(StepHook.init);
        world.claim(Topic.structures, "A straight flight arches off the axis between two grounds, from the lower ground over a crest onto the risen one: walked from its lower door it ends on the doorstep at the top, and walked back it ends where it began.", arrived && risen > TRIP_LEAST_RISE && returned == stops.length - up && fabs(world.altitude().value - start) < TRIP_HOME_TOLERANCE, Measure.of("stops up", up), Measure.of("reached going up", climbed), Measure.of("rose", risen), Measure.of("blocks from the next stop", missed.horizontal.value / world.game.blockLength().value), Measure.of("blocks under it", missed.rise.value / world.game.blockLength().value), Measure.of("facing", ahead), Measure.of("reached coming back", returned));
        world.claim(Topic.gravity, "Through a straight flight the pull of gravity changes gradually, never jumps and never lets go.", watch.largest <= MOST_PULL_PER_STEP && watch.weakest >= LEAST_FLIGHT_PULL, Measure.of("largest change in one step", watch.largest), Measure.of("weakest pull", watch.weakest), Measure.of("rose", watch.highest - start));
    }
    stops.release();
}
