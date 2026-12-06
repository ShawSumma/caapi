module app.scripts.staircases;

import core.stdc.math : atanh, cosh, fabs, log, tanh;
import app.script : Script, StepHook, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import base.maybe : Maybe;
import base.vector3 : Vec3, dot, magnitude;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.horospheres : edgeOf;
import common.worldgen.structure : nodeToNode;
import geometry.lorentz : Point, Shift = Motion;
import plugins.api.api : Material;
import plugins.game.clones : Clone, toggleRecording;
import plugins.game.game : Key, RouteWaypoint;
import walk = app.scripts.walk;

enum float REACHED_WITHIN = 0.03f;
enum float REACHED_RISE = 0.05f;
enum float STEP_RISE = 0.02f;
enum uint MOST_STEPS = 1500;
enum uint FEW_STEPS = 500;
enum string ONLY_MIST = "staircases:only-mist";
enum string ONLY_TIDE = "staircases:only-tide";
enum string ONLY_EMBER = "staircases:only-ember";
enum string SOBER = "staircases:sober";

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
            world.release(Key.up);
            if (world.isOnGround() && world.horizontalSpeed().value < walk.BLOCKED_SPEED && waypoint.rise.value > STEP_RISE) {
                world.hold(Key.up);
            }
            steps += 1;
        }
    }
    world.release(Key.forward, Key.up);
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

void start(ref Script world, string scene, size_t stop) {
    world.structure(scene);
    world.enterRoute(stop);
    world.wait(walk.SETTLE_SECONDS);
}

enum size_t LOOP_STOPS = 8;
enum uint LOOP_FLIGHTS = 4;
enum float LOOP_LEAST_CLIMB = 10;
enum float LOOP_CLOSES = 2;

void alwaysUp(ref Script world) {
    start(world, "alwaysup", 1);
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
    double gap = world.game.sightingOfPlace(from).distance.value / block;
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
        world.claim(Topic.structures, "A clone recorded on one lap of the always-up loop goes on climbing: over two more laps of its own it climbs as much again each time.", monk.net() / block > 2 * LOOP_LEAST_CLIMB, Measure.of("blocks the clone climbed in two laps", monk.net() / block), Measure.of("blocks the body climbed in one", climbing.net() / block));
    }
}

enum uint DOWNS = 3;
enum float FLIGHT_LEAST_CLIMB = 2.5f;
enum float HALL_CLOSES = 1.5f;

void threeDowns(ref Script world) {
    start(world, "threedowns", 1);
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
    double gap = world.game.sightingOfPlace(foot).distance.value / block;
    world.claim(Topic.structures, "In the hall of three downs each of the three stair sets is climbed in a down of its own, and the third sets the body down at the foot of the first: three climbs that end where they began.", walking && gap < HALL_CLOSES && flights[0] > FLIGHT_LEAST_CLIMB && flights[1] > FLIGHT_LEAST_CLIMB && flights[2] > FLIGHT_LEAST_CLIMB, Measure.of("blocks climbed on the first set", flights[0]), Measure.of("on the second", flights[1]), Measure.of("on the third", flights[2]), Measure.of("blocks from the first foot at the end", gap));
}

void timedStair(ref Script world) {
    start(world, "timedstair", 1);
    float block = blockOf(world);
    float ground = world.altitude().value;
    world.perceive(ONLY_MIST);
    bool foot = walkTo(world, 2);
    bool first = foot && walkTo(world, 3);
    bool early = walkTo(world, 4, FEW_STEPS);
    world.enterRoute(3);
    world.wait(walk.SETTLE_SECONDS);
    world.perceive(ONLY_TIDE);
    bool second = walkTo(world, 4);
    bool late = walkTo(world, 5, FEW_STEPS);
    world.enterRoute(4);
    world.wait(walk.SETTLE_SECONDS);
    world.perceive(ONLY_EMBER);
    bool third = walkTo(world, 5);
    float climbed = (world.altitude().value - ground) / block;
    world.claim(Topic.structures, "The flights of the timed stair are mist, tide and ember stone in turn: a body climbs each flight only while it sees that flight's family, so one that keeps seeing mist stops at the first landing and one that changes at each landing reaches the top.", first && !early && second && !late && third, Measure.of("first tread stood on seeing mist", foot), Measure.of("first flight climbed seeing mist", first), Measure.of("second climbed still seeing mist", early), Measure.of("second climbed seeing tide", second), Measure.of("third climbed still seeing tide", late), Measure.of("third climbed seeing ember", third), Measure.of("blocks over the ground at the top", climbed));
}

enum float SPLIT_LEAST = 4;

void convexConcave(ref Script world) {
    start(world, "convexconcave", 2);
    float block = blockOf(world);
    float platform = world.altitude().value;
    world.perceive(ONLY_MIST);
    bool up = walkTo(world, 3);
    float rose = (world.altitude().value - platform) / block;
    world.enterRoute(2);
    world.wait(walk.SETTLE_SECONDS);
    world.perceive(ONLY_TIDE);
    bool down = walkTo(world, 4);
    float sank = (platform - world.altitude().value) / block;
    world.claim(Topic.structures, "One volume holds two stairs: walking the same way off the same platform, a body that sees mist climbs to the landing above and one that sees tide goes down to the floor below.", up && down && rose > SPLIT_LEAST && sank > SPLIT_LEAST, Measure.of("reached the upper landing seeing mist", up), Measure.of("blocks risen", rose), Measure.of("reached the lower floor seeing tide", down), Measure.of("blocks sunk", sank));
}

enum float SOBER_LEAST_DROP = 2;

void soberStair(ref Script world) {
    start(world, "soberstair", 1);
    float block = blockOf(world);
    world.perceive(SOBER);
    bool sober = walkThrough(world, 2, 3) && walkTo(world, 5);
    world.enterRoute(1);
    world.wait(walk.SETTLE_SECONDS);
    world.perceive(ONLY_MIST);
    bool carried = walkThrough(world, 2, 4);
    float high = world.altitude().value;
    bool over = walkTo(world, 5, FEW_STEPS);
    world.perceive(SOBER);
    world.wait(walk.LANDING_SECONDS);
    float dropped = (high - world.altitude().value) / block;
    world.perceive(ONLY_MIST);
    bool through = walkTo(world, 5, FEW_STEPS);
    world.perceive(SOBER);
    bool arrived = walkTo(world, 5);
    world.claim(Topic.structures, "The stair for the sober is passed only by a body that does not see mist: sober, it falls through the hidden floor and walks through the hidden wall to the end; seeing mist it is carried over the floor to a dead end, drops through once it stops seeing, is stopped by the wall while it sees again and passes once it does not.", sober && carried && !over && dropped > SOBER_LEAST_DROP && !through && arrived, Measure.of("sober body reached the end", sober), Measure.of("seeing body crossed the hidden floor", carried), Measure.of("seeing body reached the end from above", over), Measure.of("blocks dropped on going sober", dropped), Measure.of("seeing body passed the hidden wall", through), Measure.of("sober again it reached the end", arrived));
}

enum string FOOT_LENS = "staircases:foot-lens";
enum float BACKWARD_LEAST = 6;

void backwardStair(ref Script world) {
    start(world, "backwardstair", 1);
    float block = blockOf(world);
    float ground = world.altitude().value;
    Maybe!Position lens = walk.nearestAround(world, bodyOf(world), materialNamed(FOOT_LENS));
    world.perceive(SOBER);
    bool unseen = walkTo(world, 2, FEW_STEPS) && walkTo(world, 3, FEW_STEPS);
    world.enterRoute(1);
    world.wait(walk.SETTLE_SECONDS);
    world.perceive(ONLY_MIST);
    bool seen = walkThrough(world, 2, 3);
    float climbed = (world.altitude().value - ground) / block;
    world.claim(Topic.structures, "The treads of the stair climbed backwards are mist stone with a lens block at the foot: a body that does not see mist cannot climb them and one that does climbs to the top.", lens.exists && !unseen && seen && climbed > BACKWARD_LEAST, Measure.of("lens block at the foot", lens.exists), Measure.of("climbed unseeing", unseen), Measure.of("climbed seeing mist", seen), Measure.of("blocks climbed", climbed));
}

enum size_t LONG_TREADS = 40;
enum double BEAM_RADIUS_BLOCKS = 1.5;
enum double LONG_EDGES = 2;
enum double LEAST_RATIO = 4;
enum double SHORT_WITHIN = 2;
enum string LONG_BEAM = "base:steel";

void longShort(ref Script world) {
    start(world, "longshort", 1);
    double block = blockOf(world);
    double edge = world.game.world.graph.view.edgeOf();
    double ground = world.altitude().value;
    bool walking = walkTo(world, 2);
    double low = world.altitude().value - ground;
    bool along = walking && walkTo(world, 3);
    world.enterRoute(4);
    world.wait(walk.SETTLE_SECONDS);
    double high = world.altitude().value - ground;
    Maybe!Position beam = walk.nearestAround(world, bodyOf(world), materialNamed(LONG_BEAM));
    size_t stop = 5;
    bool down = true;
    while (down && stop <= LONG_TREADS + 3) {
        down = walkTo(world, stop);
        stop += 1;
    }
    double radius = BEAM_RADIUS_BLOCKS * edge / 24;
    double predicted = atanh(tanh(high - radius) / cosh(LONG_EDGES * edge)) + radius;
    double left = (world.altitude().value - ground) / block;
    world.claim(Topic.structures, "Two straight floors are near each other at one place only: between the ground and a straight beam, the stair at the vertex where they are nearest is a few blocks tall and the stair two edges on is several times as tall, as tanh h = tanh h0 cosh s gives; each stair is walked, and the beam is walked from the short stair to over the next vertex.", walking && along && down && beam.exists && high / low > LEAST_RATIO && fabs(low - predicted) / block < SHORT_WITHIN, Measure.of("blocks up the short stair", low / block), Measure.of("predicted from the long one", predicted / block), Measure.of("blocks up the long stair", high / block), Measure.of("beam walked to over the next vertex", along), Measure.of("beam at the long stair's head", beam.exists), Measure.of("treads walked down the long stair", stop - 5), Measure.of("blocks over the ground at its foot", left));
}

enum float BRIDGE_LEAST_DIP = 2;
enum float BRIDGE_LEVEL = 1;
enum float BRIDGE_PREDICTED_WITHIN = 1.5f;

void saggingBridge(ref Script world) {
    start(world, "saggingbridge", 1);
    float block = blockOf(world);
    double edge = world.game.world.graph.view.edgeOf();
    float ground = world.altitude().value;
    bool walking = walkTo(world, 2);
    float tower = world.altitude().value - ground;
    walking = walking && walkTo(world, 3);
    float middle = world.altitude().value - ground;
    bool crossed = walking && walkTo(world, 4);
    bool decked = crossed && walkThrough(world, 5, 7);
    float deck = world.altitude().value - ground;
    walking = decked && walkThrough(world, 8, 10);
    double radius = BEAM_RADIUS_BLOCKS * edge / 24;
    double predicted = tower - radius - atanh(tanh(tower - radius) / cosh(edge));
    float dip = (tower - middle) / block;
    world.claim(Topic.structures, "A straight beam between two towers dips in the middle and a deck that keeps to one layer of blocks does not: walked from tower to tower, the beam is lowest over the vertex between them, by what tanh h0 = tanh h / cosh s gives, and the deck beside it is there as high as the towers.", walking && dip > BRIDGE_LEAST_DIP && fabs(dip - predicted / block) < BRIDGE_PREDICTED_WITHIN && fabs(deck - tower) / block < BRIDGE_LEVEL, Measure.of("blocks the towers stand", tower / block), Measure.of("blocks the beam dips", dip), Measure.of("predicted", predicted / block), Measure.of("beam crossed to the far tower", crossed), Measure.of("deck walked to its middle", decked), Measure.of("blocks the deck stands at the middle", deck / block));
}

enum float UNDER_BY = 1.5f;
enum float UNDER_WITHIN = 6;
enum float BACK_WITHIN = 2;
enum string MOBIUS_WIRE = "game:red-wire";

void mobius(ref Script world) {
    start(world, "mobius", 1);
    float block = blockOf(world);
    Position from = bodyOf(world);
    float top = world.altitude().value;
    const(char)[] stood = walk.nameOf(walk.lookBelow(world));
    bool walking = walkThrough(world, 2, 5);
    float under = world.altitude().value;
    const(char)[] hung = walk.nameOf(walk.lookBelow(world));
    double below = world.game.sightingOfPlace(from).distance.value / block;
    Maybe!Position wire = walk.nearestAround(world, bodyOf(world), materialNamed(MOBIUS_WIRE));
    walking = walking && walkThrough(world, 6, 9);
    double back = world.game.sightingOfPlace(from).distance.value / block;
    world.claim(Topic.structures, "One lap of the Mobius walkway ends on its underside: a body that walks out along the plate, off its end and back comes to stand on the same plate from below, under where it began with the plate's wire by it, and a second lap brings it back on top.", walking && wire.exists && stood == hung && (top - under) / block > UNDER_BY && below < UNDER_WITHIN && back < BACK_WITHIN, Measure.of("stood on", stood), Measure.of("after a lap stood on", hung), Measure.of("blocks lower", (top - under) / block), Measure.of("blocks from the start", below), Measure.of("wire in reach", wire.exists), Measure.of("blocks from the start after two laps", back));
}

enum uint LANDINGS = 4;
enum double LIGHTER = 0.1;
enum double LIGHTER_WITHIN = 0.02;
immutable size_t[LANDINGS] LANDING_STOPS = [1, 2, 4, 6];

void breedingStair(ref Script world) {
    start(world, "breedingstair", 1);
    double[LANDINGS] weights = 0;
    bool walking = true;
    size_t stop = 2;
    weights[0] = world.game.characterState.pull.magnitude;
    foreach (landing; 1 .. LANDINGS) {
        walking = walking && walkThrough(world, stop, LANDING_STOPS[landing]);
        stop = LANDING_STOPS[landing] + 1;
        world.wait(walk.SETTLE_SECONDS);
        weights[landing] = world.game.characterState.pull.magnitude;
    }
    double most = 0;
    foreach (landing; 1 .. LANDINGS) {
        double off = fabs((weights[landing - 1] - weights[landing]) / weights[0] - LIGHTER);
        if (off > most) {
            most = off;
        }
    }
    world.claim(Topic.structures, "Each landing of the breeding stair is a tenth lighter: a body that climbs it weighs a tenth of its weight at the foot less on every landing.", walking && most < LIGHTER_WITHIN, Measure.of("weight at the foot", weights[0]), Measure.of("first landing", weights[1]), Measure.of("second", weights[2]), Measure.of("third", weights[3]), Measure.of("furthest a step is from a tenth", most));
}
