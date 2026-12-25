module app.scripts.slope;

import core.stdc.math : sin;
import app.script : ONE_SECOND, Script, StepHook, degrees;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.tests : CONTACT_SPEED_FRACTION, HEADINGS, WALL_PUSH_SECONDS;
import walk = app.scripts.walk : Across, ClimbGoal, Motion;
import app.scripts.walls : WALL_DISTANCE, buildWall;
import base.numbers : RADIANS_PER_DEGREE, higherOf, lowerOf;
import base.units : AngularSpeed;
import plugins.game.keys : Key;

enum double TILT_DEGREES = 25;
enum double SLOPE_WALK_SECONDS = 8;
enum float LEAST_SLOPE_FRACTION = 0.8f;
enum float LEAST_CLIMB_FRACTION = 0.4f;

void slopeAcross(ref Script world) {
    walk.acrossSlope(world, TILT_DEGREES, 90, SLOPE_WALK_SECONDS, LEAST_SLOPE_FRACTION);
}

void slopeDownhill(ref Script world) {
    walk.acrossSlope(world, TILT_DEGREES, 180, SLOPE_WALK_SECONDS, LEAST_SLOPE_FRACTION);
}

void slopeUphill(ref Script world) {
    Across across = walk.acrossSlope(world, TILT_DEGREES, 0, SLOPE_WALK_SECONDS, LEAST_SLOPE_FRACTION);
    double ideal = across.walked * sin(TILT_DEGREES * RADIANS_PER_DEGREE);
    world.check(across.climbed >= LEAST_CLIMB_FRACTION * ideal, "climbed %.4f walking %.4f up a 25 degree slope", across.climbed, across.walked);
}

enum uint HOPS = 6;
enum double SECONDS_BETWEEN_HOPS = 0.544;
enum double JUMP_PRESS_SECONDS = 0.096;
enum double HOP_LANDING_SECONDS = 0.96;

void slopeHopping(ref Script world) {
    walk.onSlope(world, TILT_DEGREES, 0);
    Motion motion;
    walk.trackMotion(world, &motion);
    foreach (heading; 0 .. 3) {
        world.hold(Key.forward);
        foreach (_; 0 .. HOPS) {
            world.wait(SECONDS_BETWEEN_HOPS);
            world.press(JUMP_PRESS_SECONDS, Key.jump);
        }
        world.release(Key.forward);
        world.wait(HOP_LANDING_SECONDS);
        world.turn(degrees(90), degrees(0), walk.TURN_SECONDS);
    }
    world.onStep(StepHook.init);
    walk.checkSpeedLimit(world, motion);
    world.check(world.isOnGround(), "on ground at the end");
}

enum double STEEP_DEGREES = 40;

void slopeSteep(ref Script world) {
    walk.onSlope(world, STEEP_DEGREES, 0);
    Motion motion;
    walk.trackMotion(world, &motion);
    float start = world.altitude().value;
    walk.climbForward(world, SLOPE_WALK_SECONDS, world.timestep, ClimbGoal.timed, 0);
    world.wait(walk.LANDING_SECONDS);
    world.onStep(StepHook.init);
    walk.checkSpeedLimit(world, motion);
    world.check(world.altitude().value > start, "climbed some of the slope");
    world.check(world.isOnGround(), "on ground at the end");
}

enum double TURN_DEGREES_PER_SECOND = 25;
enum double TURNING_SECONDS = 14.4;

void slopeTurning(ref Script world) {
    walk.onSlope(world, TILT_DEGREES, 0);
    Motion motion;
    walk.trackMotion(world, &motion);
    world.turnRate(degrees(TURN_DEGREES_PER_SECOND) / ONE_SECOND, AngularSpeed(0));
    world.press(TURNING_SECONDS, Key.forward);
    world.turnRate(AngularSpeed(0), AngularSpeed(0));
    world.wait(walk.SETTLE_SECONDS);
    world.onStep(StepHook.init);
    walk.checkSpeedLimit(world, motion);
    world.check(world.isOnGround(), "on ground at the end");
}

enum double EVEN_TILT_DEGREES = 10;
enum double EVEN_START_SECONDS = 1;
enum double EVEN_WALK_SECONDS = 5;
enum float MOST_EVEN_LOSS = 0.1f;

struct Evenness {
    float before = 0;
    float loss = 0;
}

float paceOf(ref const Script world) {
    if (world.verticalSpeed().value > 0) {
        return world.speed().value;
    } else {
        return world.horizontalSpeed().value;
    }
}

void evennessHook(ref Script world, void* context) {
    Evenness* even = cast(Evenness*) context;
    float pace = paceOf(world);
    even.loss = higherOf(even.loss, (even.before - pace) / walk.SPEED);
    even.before = pace;
}

float lossWalking(ref Script world) {
    world.hold(Key.forward);
    world.wait(EVEN_START_SECONDS);
    Evenness even = Evenness(paceOf(world));
    world.onStep(StepHook(&evennessHook, &even));
    world.wait(EVEN_WALK_SECONDS);
    world.onStep(StepHook.init);
    world.release(Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    world.turn(degrees(180), degrees(0), walk.TURN_SECONDS);
    return even.loss;
}

void slopeEven(ref Script world) {
    walk.onSlope(world, EVEN_TILT_DEGREES, 0);
    float up = lossWalking(world);
    float down = lossWalking(world);
    world.claim(Topic.movement, "A body walking over the blocks of a slope keeps its pace: from one step of time to the next it never loses more than a tenth of its walk speed, up the slope or down it.", up <= MOST_EVEN_LOSS && down <= MOST_EVEN_LOSS, Measure.of("most lost at once going up", up), Measure.of("down", down));
}

enum uint SLOPE_WALL_BLOCKS = 3;
enum double SLOPE_APPROACH_SECONDS = 1;
enum float MOST_RISE_SPEED = 0.1f;

struct Pushing {
    Motion motion;
    float slowest;
}

void pushingHook(ref Script world, void* context) {
    Pushing* pushing = cast(Pushing*) context;
    pushing.slowest = lowerOf(pushing.slowest, world.horizontalSpeed().value);
    walk.observe(world, pushing.motion);
}

void slopeWall(ref Script world) {
    walk.onSlope(world, TILT_DEGREES, 0);
    foreach (heading; HEADINGS) {
        if (heading != 0) {
            world.turn(degrees(90), degrees(0), walk.TURN_SECONDS);
        }
        buildWall(world, SLOPE_WALL_BLOCKS);
        world.wait(2);
        world.check(world.isOnGround(), "heading %d: back on the ground after building", heading);
        Pushing pushing = Pushing(walk.motionFrom(world), world.horizontalSpeed().value);
        world.onStep(StepHook(&walk.observeHook, &pushing.motion));
        world.hold(Key.forward);
        world.wait(SLOPE_APPROACH_SECONDS);
        pushing.motion.rise = 0;
        world.onStep(StepHook(&pushingHook, &pushing));
        world.wait(WALL_PUSH_SECONDS);
        world.release(Key.forward);
        world.wait(walk.SETTLE_SECONDS);
        world.onStep(StepHook.init);
        world.check(pushing.slowest <= CONTACT_SPEED_FRACTION * walk.SPEED, "heading %d: never slowed below %.4f, so the wall was not reached", heading, pushing.slowest);
        world.check(pushing.motion.rise <= MOST_RISE_SPEED, "heading %d: rose at %.4f against the wall", heading, pushing.motion.rise);
        walk.checkSpeedLimit(world, pushing.motion);
        world.check(world.isOnGround(), "heading %d: on ground against the wall", heading);
        world.press(WALL_DISTANCE / walk.SPEED, Key.back);
    }
}
