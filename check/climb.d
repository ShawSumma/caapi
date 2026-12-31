module check.climb;

import check.claims : Measure, Topic, claim;
import check.script : Script, StepHook, degrees;
import check.walk : BLOCKED_SPEED, Motion, SETTLE_SECONDS, checkSpeedLimit, lookBelow, nameOf, trackMotion;
import base.maybe : Maybe;
import base.vector3 : magnitude;
import common.character.controller : Grip;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.gravity : Hold;
import common.worldgen.structure : nodeToNode;
import geometry.lorentz : Point;
import plugins.controls.keys : Key;
import plugins.session.game : RouteWaypoint;

enum float REACHED_DISTANCE = 0.02f;
enum float REACHED_RISE = 0.02f;
enum uint MOST_STEPS_PER_WAYPOINT = 400;
enum float STEPPING_RISE = 1e-4f;
enum float PASSED_DISTANCE = 0.045f;
enum float PASSED_RISE = 0.08f;
enum float LEDGE_DISTANCE = 0.1f;
enum float LEDGE_RISE = 0.03f;

enum Approach : ubyte {
    reached,
    going,
}

bool isFloating(ref const Script world) {
    return world.game.characterState.hold == Hold.declared && world.game.characterState.pull.magnitude < world.game.character.floatingBelow.value;
}

bool isHolding(ref const Script world) {
    return world.game.grip() == Grip.holding;
}

Approach approach(ref Script world, RouteWaypoint waypoint, size_t index, ref uint steps) {
    float rise = waypoint.rise.value;
    if ((world.isOnGround() || isFloating(world) || isHolding(world)) && waypoint.horizontal.value < REACHED_DISTANCE && rise < REACHED_RISE && -rise < REACHED_RISE) {
        steps = 0;
        return Approach.reached;
    } else {
        if (steps >= MOST_STEPS_PER_WAYPOINT) {
            const(char)[] below = nameOf(world, lookBelow(world));
            const(char)[] ahead = nameOf(world, world.targetMaterial());
            world.fail("stuck before waypoint %zu, %.4f away and %.4f up, altitude %.3f, on %.*s facing %.*s, footing %d, pull %.4f", index, waypoint.horizontal.value, rise, world.altitude().value, cast(int) below.length, below.ptr, cast(int) ahead.length, ahead.ptr, cast(int) world.footing(), cast(double) world.game.characterState.pull.magnitude);
        }
        world.look(waypoint.yaw, degrees(0));
        float before = world.altitude().value;
        world.step();
        float stepped = world.altitude().value - before;
        world.release(Key.jump, Key.sink);
        if (world.isOnGround() && world.horizontalSpeed().value < BLOCKED_SPEED && rise > REACHED_RISE && !(stepped > STEPPING_RISE)) {
            world.hold(Key.jump);
        } else if (isHolding(world) && rise > REACHED_RISE) {
            world.hold(Key.jump);
        } else if (!world.isOnGround() && isHolding(world) && rise < -REACHED_RISE) {
            world.hold(Key.sink);
        } else if (!world.isOnGround() && isFloating(world) && rise < -REACHED_RISE) {
            world.hold(Key.sink);
        } else if (!world.isOnGround() && isFloating(world) && rise > REACHED_RISE) {
            world.hold(Key.jump);
        }
        steps += 1;
        return Approach.going;
    }
}

size_t follow(ref Script world, Maybe!size_t last) {
    size_t index = 1;
    uint steps = 0;
    world.hold(Key.forward);
    Maybe!RouteWaypoint next = world.routeWaypoint(index);
    while (!world.isFailed && (!last.exists || index <= last.value) && next.exists) {
        if (approach(world, next.value, index, steps) == Approach.reached) {
            index += 1;
        }
        next = world.routeWaypoint(index);
    }
    world.release(Key.forward, Key.jump);
    return index - 1;
}

RouteWaypoint waypointTo(ref Script world, Position stop) {
    const(Graph)* graph = &world.game.world.graph;
    Point!float there = graph.ownView.nodeToNode(graph.slotOf(stop.node).value, graph.slotOf(world.game.characterState.position.node).value) * stop.local * Point!float.origin();
    RouteWaypoint waypoint = world.game.waypointAt(there);
    waypoint.yaw = -waypoint.yaw;
    return waypoint;
}

size_t followStops(ref Script world, const(Position)[] stops) {
    size_t index = 0;
    uint steps = 0;
    world.hold(Key.forward);
    while (!world.isFailed && index < stops.length) {
        if (approach(world, waypointTo(world, stops[index]), index + 1, steps) == Approach.reached) {
            index += 1;
        }
    }
    world.release(Key.forward, Key.jump);
    return index;
}

bool isLedgeAhead(RouteWaypoint waypoint) {
    return waypoint.horizontal.value < LEDGE_DISTANCE && waypoint.rise.value > LEDGE_RISE;
}

bool isPassed(RouteWaypoint waypoint) {
    float rise = waypoint.rise.value;
    return waypoint.horizontal.value < PASSED_DISTANCE && rise < PASSED_RISE && -rise < PASSED_RISE;
}

enum Ledges : ubyte {
    hopped,
    walked,
}

bool isJumpDue(ref Script world, RouteWaypoint waypoint, Ledges ledges) {
    final switch (ledges) {
        case Ledges.hopped:
            return world.horizontalSpeed().value < BLOCKED_SPEED || isLedgeAhead(waypoint);
        case Ledges.walked:
            return world.speed().value < BLOCKED_SPEED;
    }
}

size_t followPath(ref Script world, const(Position)[] path, Ledges ledges = Ledges.hopped) {
    size_t index = 0;
    uint steps = 0;
    world.hold(Key.forward);
    while (!world.isFailed && index < path.length && steps < MOST_STEPS_PER_WAYPOINT) {
        RouteWaypoint waypoint = waypointTo(world, path[index]);
        if (isPassed(waypoint)) {
            index += 1;
            steps = 0;
        } else {
            world.look(waypoint.yaw, degrees(0));
            world.release(Key.jump);
            if (world.isOnGround() && isJumpDue(world, waypoint, ledges)) {
                world.hold(Key.jump);
            }
            world.step();
            steps += 1;
        }
    }
    world.release(Key.forward, Key.jump);
    return index;
}

void route(ref Script world, float minClimb) {
    world.enterRoute();
    world.wait(SETTLE_SECONDS);
    float start = world.altitude().value;
    const(char)[] under = nameOf(world, lookBelow(world));
    world.check(world.isOnGround(), "not standing at the start of the route: %.4f over the ground, falling at %.4f, over %.*s", start, -world.verticalSpeed().value, cast(int) under.length, under.ptr);
    Motion motion;
    trackMotion(world, &motion);
    size_t reached = follow(world, Maybe!size_t.init);
    world.wait(SETTLE_SECONDS);
    world.onStep(StepHook.init);
    world.check(world.isOnGround(), "standing after %zu waypoints", reached);
    world.claim(Topic.structures, "The stair route through the structure can be walked on foot from its first stop to its last.", world.altitude().value - start >= minClimb, Measure.of("stops reached", reached), Measure.of("climbed", world.altitude().value - start));
    checkSpeedLimit(world, motion);
}
