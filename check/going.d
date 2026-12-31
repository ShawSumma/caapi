module check.going;

import core.stdc.math : fabs;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : isNan;
import base.units : Length;
import base.vector3 : Vec3;
import check.claims : Measure, Topic, claim, link;
import climb = check.climb;
import check.greattrees : stairStops;
import check.script : Script, degrees;
import walk = check.walk : apartOn;
import client.growing : growthProblem;
import client.sights : Arrival, sightAt, sightLeadingTo;
import client.structures : StructureProblem;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.horospheres : edgeOf;
import common.worldgen.structure : SiteFrame, forwarded, moveToLevel, rootSite;
import common.worldgen.tags : KindTag;
import common.worldgen.world : Choices, Parameter, World;
import geometry.lorentz : Point;
import plugins.arbor.plugin : arborScene;
import plugins.cheats.destinations : Destination, listDestinations, startAtDestination;
import plugins.controls.bindings : Rules;
import plugins.controls.keys : Key;
import plugins.grounds.tags : CITY;
import plugins.journal.landing : PLACES, isReached, nearestGroundTag, placeCount;
import plugins.map.areas : markLedTo;
import plugins.map.beacons : BeaconSighting, sightingOfPosition;
import plugins.map.finding : goToSight;
import plugins.map.marks : leadToNextMark, toggleMark;
import plugins.map.walked : route, wayAhead;
import plugins.screens.ui : Click, Screen, UiAction, UiKind;
import plugins.session.game : RouteWaypoint;
import plugins.session.restart : restartGame, worldgenOf;
import plugins.session.save : Writer;
import plugins.session.worldmenu : DEFAULT_WORLD, PickKind, WorldPick;
import plugins.ship.tags : OCHRE;
import base.array : Array;

enum int FAR_PLACE_EDGES = 150;
enum float FAR_PLACE_AGREES = 0.001f;

void lostFar(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Graph* graph = &world.game.world.graph;
    SiteFrame start = rootSite(graph.anchorSlot);
    world.game.placeAt(world.game.ensureSitePosition(start, Point!float.origin()), Length(0));
    SiteFrame end = graph.view.moveToLevel(forwarded(start, FAR_PLACE_EDGES), 0);
    Position there = world.game.ensureSitePosition(end, Point!float.origin());
    float expected = FAR_PLACE_EDGES * graph.view.edgeOf();
    BeaconSighting seen = world.game.sightingOfPosition(there);
    Vec3!float toward = seen.direction;
    bool finite = !isNan(toward.x + toward.y + toward.z) && fabs(toward.x + toward.y + toward.z) < float.infinity;
    world.claim(Topic.navigation, "A place however far off still has a true distance and a direction: one 150 edges straight ahead reads as 150 edges away.", finite && fabs(seen.distance.value - expected) < FAR_PLACE_AGREES * expected, Measure.of("shown", seen.distance.value), Measure.of("true", expected));
}

enum double ROUTE_LEG_SECONDS = 8;
enum double ROUTE_MOST_SECONDS = 40;
enum double ROUTE_TICK = 0.25;
enum float ROUTE_ARRIVED = 0.15f;
enum float WALKED_SLACK = 1.3f;
enum uint LOOP_LEGS = 5;
enum double LOOP_LEG_SECONDS = 4.7;
enum double LOOP_TURN = 90;

float followRoute(ref Script world) {
    double followed = 0;
    while (world.game.route().value.distance.value > ROUTE_ARRIVED && followed < ROUTE_MOST_SECONDS && !world.isFailed) {
        world.look(-world.game.yawToward(world.game.route().value.direction), degrees(0));
        world.press(ROUTE_TICK, Key.forward);
        followed += ROUTE_TICK;
    }
    return cast(float) followed;
}

void lostRoute(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Position start = world.game.characterState.position;
    world.press(ROUTE_LEG_SECONDS, Key.forward);
    world.turn(degrees(90), degrees(0), walk.TURN_SECONDS);
    world.press(ROUTE_LEG_SECONDS, Key.forward);
    float walked = cast(float)(2 * ROUTE_LEG_SECONDS * walk.SPEED);
    float away = apartOn(world, world.game.characterState.position, start);
    world.claim(Topic.navigation, "There is no way shown until the player asks for one.", !world.game.areas.target.exists && !world.game.route().exists);
    world.game.leadToNextMark();
    world.step();
    float said = world.game.route().value.distance.value;
    world.claim(Topic.navigation, "Asked once, the map leads back to where the player started, along what the player walked, and says how far that is.", markLedTo(world.game) == MaybeIndex!uint.of(0) && wayAhead(world.game).length > 1 && said > away * 0.9f && said < walked * WALKED_SLACK, Measure.of("walked", walked), Measure.of("away in a straight line", away), Measure.of("shown", said));
    float followed = followRoute(world);
    float home = apartOn(world, world.game.characterState.position, start);
    world.claim(Topic.navigation, "A body that goes only where the way points comes back to where it started, in about the time it took to walk out.", home < ROUTE_ARRIVED * 2 && followed * walk.SPEED < walked * WALKED_SLACK, Measure.of("walked", walked), Measure.of("seconds following", followed), Measure.of("seconds out", 2 * ROUTE_LEG_SECONDS), Measure.of("ended this far from the start", home));
}

enum float AROUND_WALL = 0.5f;

void lostAround(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Position start = world.game.characterState.position;
    foreach (leg; 0 .. LOOP_LEGS) {
        world.press(LOOP_LEG_SECONDS, Key.forward);
        world.turn(degrees(LOOP_TURN), degrees(0), walk.TURN_SECONDS);
    }
    float walked = cast(float)(LOOP_LEGS * LOOP_LEG_SECONDS * walk.SPEED);
    float away = apartOn(world, world.game.characterState.position, start);
    world.game.leadToNextMark();
    world.step();
    float said = world.game.route().value.distance.value;
    world.claim(Topic.navigation, "The way shown is the shortest one known: after a walk that comes back near where it began, it does not go round again.", away < AROUND_WALL && said < walked / 2, Measure.of("walked", walked), Measure.of("away from the start", away), Measure.of("shown", said));
}

enum double DESCENT_TICK = 0.05;
enum double DESCENT_MOST_SECONDS = 300;
enum float DESCENT_LEAST = 2.0f;

void lostUpstairs(ref Script world) {
    world.scene(arborScene(&world.content.places.arbor));
    Array!Position stops = stairStops(world);
    world.game.placeAt(stops.ptr[0], world.game.bodyExtent() + world.game.blockLength());
    world.wait(walk.SETTLE_SECONDS);
    world.game.toggleMark();
    Position foot = world.game.characterState.position;
    float low = world.altitude().value;
    climb.followPath(world, stops.slice());
    stops.release();
    float climbed = world.altitude().value - low;
    world.game.leadToNextMark();
    world.game.leadToNextMark();
    world.step();
    size_t steps = wayAhead(world.game).length;
    double followed = 0;
    while (!world.isFailed && wayAhead(world.game).length > 0 && followed < DESCENT_MOST_SECONDS) {
        world.look(-world.game.yawToward(world.game.route().value.direction), degrees(0));
        if (world.isOnGround() && followed > 0 && world.horizontalSpeed().value < walk.BLOCKED_SPEED) {
            world.press(DESCENT_TICK, Key.forward, Key.jump);
        } else {
            world.press(DESCENT_TICK, Key.forward);
        }
        followed += DESCENT_TICK;
    }
    float left = apartOn(world, world.game.characterState.position, foot);
    RouteWaypoint next;
    if (wayAhead(world.game).length > 0) {
        next = climb.waypointTo(world, world.game.walked.crumbs.ptr[wayAhead(world.game)[0]].at);
    }
    world.claim(Topic.navigation, "The way shown goes back down a stair as it was climbed: a body that only turns to it and walks, hopping where it is stopped, comes from the top of a tree to its foot.", steps > 1 && climbed > DESCENT_LEAST && left < ROUTE_ARRIVED * 2, Measure.of("climbed", climbed), Measure.of("steps of the way", steps), Measure.of("steps left", wayAhead(world.game).length), Measure.of("seconds following", followed), Measure.of("ended this far from the foot", left), Measure.of("this high", world.altitude().value - low), Measure.of("next step away", next.horizontal.value), Measure.of("next step up", next.rise.value), Measure.of("standing on", walk.nameOf(world, walk.lookBelow(world))));
}

void lostMarks(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.press(ROUTE_LEG_SECONDS, Key.forward);
    Position marked = world.game.characterState.position;
    world.game.toggleMark();
    world.check(world.game.marks.length == 2, "pressing mark beside the start's own left %zu marks", world.game.marks.length);
    world.turn(degrees(120), degrees(0), walk.TURN_SECONDS);
    world.press(ROUTE_LEG_SECONDS, Key.forward);
    world.game.leadToNextMark();
    world.game.leadToNextMark();
    world.step();
    float away = apartOn(world, world.game.characterState.position, marked);
    float followed = followRoute(world);
    float there = apartOn(world, world.game.characterState.position, marked);
    world.claim(Topic.navigation, "A place the player marks can be led to: with the mark chosen, a body that walks only where the way points arrives at it.", markLedTo(world.game) == MaybeIndex!uint.of(1) && there < ROUTE_ARRIVED * 2, Measure.of("out this far", away), Measure.of("seconds following", followed), Measure.of("ended this far from the mark", there));
    world.game.leadToNextMark();
    world.claim(Topic.navigation, "Stepping past the last place shows no way any more.", !world.game.areas.target.exists && !world.game.route().exists);
    world.game.toggleMark();
    world.claim(Topic.navigation, "Marking again while standing on a mark takes it away, and the mark of the start stays.", world.game.marks.length == 1, Measure.of("marks left", world.game.marks.length));
}

enum Length START_REACH = Length(0.4f);

uint picksOf(const(Parameter)[] parameters) {
    uint picks = 1;
    foreach (ref parameter; parameters) {
        picks *= cast(uint) parameter.choices.length;
    }
    return picks;
}

Choices pickNumbered(const(Parameter)[] parameters, uint number) {
    Choices choices;
    uint left = number;
    foreach (index, ref parameter; parameters) {
        choices.picked[index] = cast(ubyte)(left % parameter.choices.length);
        left /= cast(uint) parameter.choices.length;
    }
    return choices;
}

void startAndGenerate(ref Script world, ref const World chosen, WorldPick pick, ref uint started) {
    StructureProblem problem = restartGame(world.game, worldgenOf(*world.game.plugins, pick));
    if (!problem.isPresent) {
        world.game.generateWithin(world.game.characterState.position, START_REACH);
        problem = growthProblem(world.game.world.graph);
    }
    if (!problem.isPresent) {
        started += 1;
    } else {
        world.fail("%.*s with choices %u %u %u %u: %s", cast(int) chosen.saveName.length, chosen.saveName.ptr, cast(uint) pick.choices.picked[0], cast(uint) pick.choices.picked[1], cast(uint) pick.choices.picked[2], cast(uint) pick.choices.picked[3], problem.text.ptr);
    }
}

void everyWorldStarts(ref Script world) {
    uint started = 0;
    uint wanted = 0;
    foreach (index, ref listed; world.game.plugins.worlds.slice()) {
        wanted += 1;
        if (!world.isFailed) {
            startAndGenerate(world, listed, WorldPick(cast(uint) index, PickKind.world), started);
        }
    }
    foreach (index, ref listed; world.game.plugins.scenes.slice()) {
        uint picks = picksOf(listed.parameters);
        wanted += picks;
        foreach (number; 0 .. picks) {
            if (!world.isFailed) {
                startAndGenerate(world, listed, WorldPick(cast(uint) index, PickKind.scene, pickNumbered(listed.parameters, number)), started);
            }
        }
    }
    world.claim(Topic.structures, "Every world and every scene the menu offers, with every choice a scene takes, starts and generates the chunks around the body.", started == wanted, Measure.of("started", started), Measure.of("offered", wanted));
}

enum double SPAWN_SETTLE_SECONDS = 2;
enum float SPAWN_HOME_REACH = 0.5f;

MaybeIndex!uint startLeadingTo(ref const Script world, KindTag ground) {
    Array!Destination list;
    listDestinations(world.game.world.graph, world.game.tables.areaKinds.slice(), list);
    uint index = 0;
    while (index < list.length && (list.ptr[index].searched.exists || sightAt(world.game.world.graph, list.ptr[index].sight).leads != ground)) {
        index += 1;
    }
    MaybeIndex!uint found = MaybeIndex!uint.within(index, list.length);
    list.release();
    return found;
}

void goTo(ref Script world, KindTag place) {
    MaybeIndex!uint start = startLeadingTo(world, place);
    world.check(start.exists && world.game.startAtDestination(start.value), "the world leads to no such place");
}

void worldsSpawnPoint(ref Script world) {
    world.defaultWorld();
    world.game.rules = Rules.survival;
    MaybeIndex!uint start = startLeadingTo(world, OCHRE);
    world.game.openScreen(Screen.newWorld);
    UiAction pickWorld = {kind: UiKind.pickWorld, index: DEFAULT_WORLD};
    world.game.apply(pickWorld, Click.primary);
    world.check(start.exists && start.value < world.game.worlds.starts.length, "the new-world screen offers no start on Ochre among %zu", world.game.worlds.starts.length);
    if (!world.isFailed) {
        size_t offered = world.game.worlds.starts.length;
        UiAction pickStart = {kind: UiKind.pickStart, index: start.value + 1};
        world.game.apply(pickStart, Click.primary);
        StructureProblem problem = restartGame(world.game, worldgenOf(*world.game.plugins, world.game.worlds.picked.value));
        world.check(!problem.isPresent, "%s", problem.text.ptr);
        if (!world.isFailed) {
            world.wait(SPAWN_SETTLE_SECONDS);
            KindTag under = nearestGroundTag(world.game);
            float fromHome = world.game.sightingOfPosition(world.game.marks.ptr[0].at).distance.value;
            world.claim(Topic.navigation, "A new world can start somewhere other than where the world itself starts: chosen on the new-world screen, a start at Ochre puts a survival body on the Ochre moon, and the mark of the start is there.", under == OCHRE && world.game.mode == MovementMode.walk && fromHome < SPAWN_HOME_REACH, Measure.of("starts offered", offered), Measure.of("this far from home after settling", fromHome));
        }
    }
}

enum double PLACE_LANDING_SECONDS = 4;

void worldPlaces(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.game.rules = Rules.survival;
    world.game.reached.clear();
    world.wait(walk.SETTLE_SECONDS);
    size_t atStart = world.game.reached.length;
    MaybeIndex!uint city = sightLeadingTo(world.game.world.graph, CITY);
    world.check(city.exists, "Worlds declares no sight that leads to a city");
    if (!world.isFailed) {
        world.game.rules = Rules.creative;
        bool flown = goToSight(world.game, city.value, Arrival.upon);
        world.wait(walk.SETTLE_SECONDS);
        bool byFlying = isReached(world.game, CITY);
        world.game.rules = Rules.survival;
        world.game.mode = MovementMode.walk;
        world.wait(PLACE_LANDING_SECONDS);
        bool onFoot = isReached(world.game, CITY);
        world.claim(Topic.learning, "A place of the world is reached by standing on it in survival: the ground the body starts on counts at once, a city flown to in creative does not count, and standing on that city in survival does.", atStart == 1 && flown && !byFlying && onFoot, Measure.of("reached at the start", atStart), Measure.of("reached by flying there", byFlying), Measure.of("reached standing on it", onFoot), Measure.of("places this world has", placeCount(world.game)));
        size_t kept = world.game.reached.length;
        Writer writer;
        PLACES.write(world.game, writer);
        world.game.reached.clear();
        PLACES.read(world.game, writer.bytes.slice());
        writer.bytes.release();
        world.link(Topic.saves, Topic.learning, "The places reached are in the save.", world.game.reached.length == kept && isReached(world.game, CITY), Measure.of("places", kept));
    }
}
