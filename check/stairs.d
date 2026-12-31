module check.stairs;

import core.stdc.math : fabs;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, ZERO_VECTOR, magnitude, minus;
import check.claims : Measure, Place, Topic, Trip, claim, passage;
import climb = check.climb;
import check.scenes : PLAIN, Stairs, chainWorld;
import check.script : Script, StepHook, degrees;
import walk = check.walk;
import common.material : Material;
import common.position : Position;
import common.worldgen.blueprint : RouteStop;
import common.worldgen.structure : SiteFrame;
import common.worldgen.tags : KindTag;
import common.worldgen.world : World;
import plugins.arbor.plugin : arborScene;
import plugins.babel.plugin : babelScene;
import plugins.bastion.plugin : bastionScene;
import plugins.connector.settings : RAINBOW_BANDS, Routing, Style;
import plugins.grounds.tags : WILD;
import plugins.palace.plugin : palaceScene;
import plugins.session.game : RouteWaypoint;
import plugins.tower.plugin : towerScene;
import plugins.vaults.plugin : vaultsWorld;

enum SpawnCheck : ubyte {
    skipped,
    checked,
}

void climbing(ref Script world, World scene, float minClimb, SpawnCheck spawnCheck) {
    world.scene(scene);
    if (spawnCheck == SpawnCheck.checked) {
        walk.spawn(world);
    }
    climb.route(world, minClimb);
}

void climbArbor(ref Script world) {
    climbing(world, arborScene(&world.content.places.arbor), 2.5f, SpawnCheck.checked);
}

void climbBastion(ref Script world) {
    climbing(world, bastionScene(&world.content.places.boxes), 1.8f, SpawnCheck.skipped);
}

void climbBabel(ref Script world) {
    climbing(world, babelScene(&world.content.places.babel), 1.2f, SpawnCheck.checked);
}

void climbPalace(ref Script world) {
    climbing(world, palaceScene(&world.content.places.palace), 0.35f, SpawnCheck.checked);
}

void climbTower(ref Script world) {
    climbing(world, towerScene(&world.content.places.boxes), 2.5f, SpawnCheck.skipped);
}

void climbVaults(ref Script world) {
    climbing(world, vaultsWorld(&world.content.places.vaultsWorld), 0.35f, SpawnCheck.checked);
}

enum uint OFFICES_ABOVE = 0;
enum uint HOUSES_ABOVE = 1;

void enterBackroomsStair(uint upper)(ref Script world) {
    world.backroomsStairs(upper);
}

void climbBackrooms(uint upper, float minClimb)(ref Script world) {
    world.backroomsStairs(upper);
    climb.route(world, minClimb);
}

enum float CHAIN_LOWER_ALTITUDE = 1.5f;
enum float LEAST_MOVED = 0.5f;

void climbChain(ref Script world) {
    world.scene(chainWorld(&world.content.places.blocks));
    walk.spawn(world);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "not standing on the first city outside the connector's lower door");
    float start = world.altitude().value;
    world.check(start > CHAIN_LOWER_ALTITUDE, "starting only %.3f above the ground, not on the first city", start);
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints", reached);
    world.check(world.isOnGround(), "not standing in the city risen from the first");
    world.check(fabs(world.altitude().value - start) > LEAST_MOVED, "ended %.3f above the ground from %.3f, still by the first city", world.altitude().value, start);
    Maybe!Material below = walk.lookBelow(world);
    const(char)[] name = walk.nameOf(world, below);
    world.check(walk.isOf(below, world.base.concrete), "standing on %.*s instead of the connector's landing", cast(int) name.length, name.ptr);
    world.claim(Topic.structures, "A city can rise from a risen city: a body walks from the first up the connector and ends standing on its concrete landing in the second.", !world.isFailed, Measure.of("started this far over the ground", start), Measure.of("ended this far over it", world.altitude().value), Measure.of("standing on", name));
}

void risen(Style style, KindTag lower, KindTag upper, float risenAltitude)(ref Script world) {
    world.stairs(Stairs(style, lower, upper, Routing.routed));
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
    world.check(walk.isOf(world.targetMaterial(), world.base.concrete), "standing on %.*s instead of the connector's landing", cast(int) below.length, below.ptr);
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

Material landingOf(ref const Script world, Style style, KindTag lower) {
    if (style == Style.spiral) {
        return world.base.dirt;
    } else if (style == Style.paired && lower == WILD) {
        return world.base.woodPlanks;
    } else {
        return world.base.concrete;
    }
}

void roundTrip(Style style, KindTag lower, KindTag upper, Place far = Place.flatGround)(ref Script world) {
    world.stairs(Stairs(style, lower, upper, Routing.roundTrip));
    walkTrip!far(world, landingOf(world, style, lower));
}

void walkTrip(Place far)(ref Script world, Material landing) {
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing at the start of the round trip, %.3f over the ground plane, the next stop %.3f away and %.3f up", world.altitude().value, world.needWaypoint(1).horizontal.value, world.needWaypoint(1).rise.value);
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
    world.check(walk.isOf(world.targetMaterial(), landing), "ended on %.*s instead of the landing", cast(int) below.length, below.ptr);
}

enum int SPIRAL_SQUARE = 9;
enum int SPIRAL_BESIDE = 14;
enum int LAND_LAYERS = 3;
enum size_t MOST_LAND_KINDS = 8;

void spiralBare(ref Script world) {
    world.stairs(Stairs(Style.spiral, PLAIN, WILD, Routing.routed));
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    SiteFrame foot = world.game.world.graph.structures.blueprint.route.ptr[0].site;
    int top = cast(int) world.game.world.graph.structures.blueprint.route.ptr[0].spot.z - 1;
    Maybe!Material heldAt(int x, int y, int z) {
        Position at = walk.cellPosition(world, foot, x, y, z);
        world.game.generateWithin(at, Length(0));
        return walk.generatedAt(world, at);
    }
    Maybe!Material[MOST_LAND_KINDS] land;
    size_t kinds = 0;
    foreach (z; top - LAND_LAYERS .. top + 1) {
        Maybe!Material held = heldAt(-SPIRAL_BESIDE, 0, z);
        if (held.exists && held.value != Material.none) {
            land[kinds] = held;
            kinds += 1;
        }
    }
    uint looked = 0;
    uint built = 0;
    foreach (z; top - 1 .. top + 1) {
        foreach (y; -SPIRAL_SQUARE .. SPIRAL_SQUARE) {
            foreach (x; -SPIRAL_SQUARE .. SPIRAL_SQUARE) {
                Maybe!Material held = heldAt(x, y, z);
                size_t kind = 0;
                while (kind < kinds && held != land[kind]) {
                    kind += 1;
                }
                looked += 1;
                if (kind == kinds && held != Maybe!Material.of(Material.none)) {
                    built += 1;
                }
            }
        }
    }
    world.claim(Topic.structures, "An open spiral stair winds down until it meets the ground, and nothing is built under it: in its whole square the ground is the land itself.", kinds > 0 && built == 0, Measure.of("cells of ground looked at", looked), Measure.of("built", built));
}

enum size_t SPIRAL_ENDS = 6;

void spiralWild(ref Script world) {
    world.stairs(Stairs(Style.spiral, WILD, WILD, Routing.roundTrip));
    Array!Position stops;
    foreach (ref stop; world.game.world.graph.structures.blueprint.route.slice()) {
        stops.append(walk.columnPosition(world, stop.site, stop.spot.x, stop.spot.y, stop.spot.z));
    }
    size_t top = stops.length / 2;
    size_t up = offSpiral(world, stops.slice()[SPIRAL_ENDS .. top]);
    size_t down = offSpiral(world, stops.slice()[top + SPIRAL_ENDS .. $]);
    const(char)[] below = walk.nameOf(world, walk.lookBelow(world));
    world.claim(Topic.structures, "On uneven wild ground too an open spiral stair is walked up and off its head onto the risen ground, and down and off its foot onto the land.", up == top - SPIRAL_ENDS && down == stops.length - top - SPIRAL_ENDS && world.isOnGround(), Measure.of("stops up", top - SPIRAL_ENDS), Measure.of("reached going up", up), Measure.of("stops down", stops.length - top - SPIRAL_ENDS), Measure.of("reached going down", down), Measure.of("standing on", below));
    stops.release();
}

size_t offSpiral(ref Script world, const(Position)[] stops) {
    world.game.placeAt(stops[0], world.game.bodyExtent() + world.game.blockLength());
    world.wait(walk.SETTLE_SECONDS);
    size_t walked = climb.followStops(world, stops[0 .. $ - SPIRAL_ENDS]);
    walked += climb.followPath(world, stops[$ - SPIRAL_ENDS .. $]);
    world.wait(walk.SETTLE_SECONDS);
    return walked;
}

enum uint BAND_RINGS = 1;

void rainbowBridge(ref Script world) {
    archedFlight!(Style.rainbow, WILD, WILD)(world);
    if (!world.isFailed) {
        const(RouteStop)[] stops = world.game.world.graph.structures.blueprint.route.slice();
        RouteStop crest = stops[stops.length / 4];
        Position middle = walk.columnPosition(world, crest.site, crest.spot.x, crest.spot.y, crest.spot.z);
        uint found = 0;
        foreach (band; world.content.laid.rainbow.bands) {
            if (walk.ensureNearest(world, middle, band, BAND_RINGS).exists) {
                found += 1;
            }
        }
        world.claim(Topic.structures, "A rainbow bridge arches between two grounds in six bands of mist, one over another, that hold a body up.", found == RAINBOW_BANDS,Measure.of("bands at its crest", found));
    }
}

void archedFlight(Style style, KindTag lower, KindTag upper)(ref Script world) {
    world.stairs(Stairs(style, lower, upper, Routing.roundTrip));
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
        Maybe!Material below = walk.lookBelow(world);
        bool stepped = walk.isOf(below, world.base.concrete);
        if (style == Style.rainbow) {
            stepped = walk.isAnyOf(below, world.content.laid.rainbow.bands[]);
        }
        bool arrived = climbed == up && world.isOnGround() && stepped;
        world.look(degrees(0), degrees(0));
        size_t returned = climb.followPath(world, stops.slice()[up .. $], climb.Ledges.walked);
        world.wait(walk.SETTLE_SECONDS);
        world.onStep(StepHook.init);
        world.claim(Topic.structures, "A straight flight arches off the axis between two grounds, from the lower ground over a crest onto the risen one: walked from its lower door it ends on the doorstep at the top, and walked back it ends where it began.", arrived && risen > TRIP_LEAST_RISE && returned == stops.length - up && fabs(world.altitude().value - start) < TRIP_HOME_TOLERANCE, Measure.of("stops up", up), Measure.of("reached going up", climbed), Measure.of("rose", risen), Measure.of("blocks from the next stop", missed.horizontal.value / world.game.blockLength().value), Measure.of("blocks under it", missed.rise.value / world.game.blockLength().value), Measure.of("facing", ahead), Measure.of("reached coming back", returned));
        world.claim(Topic.gravity, "Through a straight flight the pull of gravity changes gradually, never jumps and never lets go.", watch.largest <= MOST_PULL_PER_STEP && watch.weakest >= LEAST_FLIGHT_PULL, Measure.of("largest change in one step", watch.largest), Measure.of("weakest pull", watch.weakest), Measure.of("rose", watch.highest - start));
    }
    stops.release();
}
