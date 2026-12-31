module check.skyviews;

import core.stdc.math : asinhf, coshf, sinhf;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.units : Length;
import check.aiming : aimAt;
import check.caves : Over, enterOver;
import climb = check.climb;
import check.grounds : VALLEY_GROUNDS, Valley, ensureRisingFrom, ensureValley, groundsAround, standInValley;
import check.looking : enterBastion, enterFootpath, enterTower, followRoute, liftClear;
import check.script : Script, degrees;
import check.straight : Flown, LEAST_SWEEP_STOPS, SweepPath, flightsNearStart, structureNearStart;
import walk = check.walk : FLY_SPEED, SETTLE_SECONDS, STRAIGHT_DOWN_DEGREES, noclip;
import client.hosting : ensureRisingTag;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.blueprint : RouteStop;
import common.worldgen.grounds : HorosphereForm;
import common.worldgen.horospheres : HorosphereId, ROOT, Rise, ensureHorosphereOver, ensureRise, ensureVertexClimate;
import common.worldgen.structure : SiteFrame, groundSite, rootSite, rootedCorner, sideAxis, siteOf;
import common.worldgen.tags : KindTag;
import geometry.honeycomb : CORNER_COUNT, Corner, Face;
import plugins.controls.keys : Key;
import plugins.grounds.tags : CITY;
import plugins.session.game : RouteWaypoint;
import plugins.skies.terraces : TERRACES;

enum size_t SPAWN_GROUNDS = 4000;
enum float FLIGHT_VIEW_BACK = 1.6f;
enum float FLIGHT_VIEW_RISE = 0.5f;

Position stopAt(ref Script view, RouteStop stop) {
    return walk.columnPosition(view, stop.site, stop.spot.x, stop.spot.y, stop.spot.z);
}

void flightAside(alias enter, double yaw)(ref Script view) {
    enter(view);
    const(RouteStop)[] route = view.game.world.graph.structures.blueprint.route.slice();
    view.check(route.length > 1, "the scene lays no route");
    if (!view.isFailed) {
        Position start = stopAt(view, route[0]);
        Position crest = stopAt(view, route[route.length / 2]);
        view.mode(MovementMode.noclip);
        view.game.placeAt(start, Length(0));
        RouteWaypoint toward = climb.waypointTo(view, crest);
        view.look(toward.yaw, degrees(0));
        noclip(view, toward.horizontal.value / 2, Key.forward);
        view.look(degrees(90 + yaw), degrees(0));
        noclip(view, FLIGHT_VIEW_BACK, Key.back);
        noclip(view, FLIGHT_VIEW_RISE, Key.jump);
        aimAt(view, crest);
    }
    view.wait(1);
}

enum size_t CREST_BACK_STOPS = 5;
enum float CREST_EYE = 0.09f;

void flightCrest(alias enter)(ref Script view) {
    enter(view);
    const(RouteStop)[] route = view.game.world.graph.structures.blueprint.route.slice();
    size_t crest = route.length / 4;
    view.check(crest > CREST_BACK_STOPS, "the scene lays no route over a crest");
    if (!view.isFailed) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(stopAt(view, route[crest - CREST_BACK_STOPS]), Length(CREST_EYE));
        aimAt(view, stopAt(view, route[crest]));
    }
    view.wait(1);
}

enum uint SWEEP_VIEW_FLIGHT = 0;
enum float SWEEP_VIEW_ASIDE = 1.2f;
enum uint SWEEP_LANDING_WAITS = 12;
enum double SWEEP_LANDING_WAIT = 0.5;
enum size_t SWEEP_INSIDE_AHEAD = 4;
enum float SWEEP_DOOR_BACK = 0.5f;
enum float SWEEP_DOOR_LIFT = 0.3f;
enum float SWEEP_ASIDE_LIFT = 0.8f;

void landBelow(ref Script view, float lift) {
    noclip(view, lift, Key.jump);
    view.mode(MovementMode.walk);
    uint waits = 0;
    while (waits < SWEEP_LANDING_WAITS && !view.isOnGround()) {
        view.wait(SWEEP_LANDING_WAIT);
        waits += 1;
    }
    view.check(view.isOnGround(), "the body let fall beside the connector found no ground under it");
}

SweepPath sweepFound(ref Script view, uint flight) {
    view.defaultWorld();
    structureNearStart(view);
    Array!Flown flown = flightsNearStart(view);
    SweepPath found;
    foreach (index, ref flight_; flown.slice()) {
        if (index == flight) {
            found = flight_.path;
        } else {
            flight_.path.release();
        }
    }
    view.check(found.stops.length >= LEAST_SWEEP_STOPS, "fewer than %u sweeping connectors stand near the start of the default world", flight + 1);
    flown.release();
    return found;
}

void sweepAside(uint flight, double yaw)(ref Script view) {
    SweepPath path = sweepFound(view, flight);
    if (!view.isFailed) {
        Position crest = path.stops.ptr[path.crest];
        view.mode(MovementMode.noclip);
        view.game.placeAt(path.stops.ptr[0], Length(0));
        RouteWaypoint toward = climb.waypointTo(view, crest);
        view.look(toward.yaw, degrees(0));
        noclip(view, toward.horizontal.value / 2, Key.forward);
        view.look(degrees(yaw), degrees(0));
        noclip(view, SWEEP_VIEW_ASIDE, Key.back);
        noclip(view, SWEEP_ASIDE_LIFT, Key.jump);
        aimAt(view, crest);
    }
    path.release();
    view.wait(1);
}

void sweepInside(uint flight)(ref Script view) {
    SweepPath path = sweepFound(view, flight);
    if (!view.isFailed) {
        size_t third = path.stops.length / 3;
        view.game.placeAt(path.stops.ptr[third], Length(0));
        view.wait(SETTLE_SECONDS);
        aimAt(view, path.stops.ptr[third + SWEEP_INSIDE_AHEAD]);
    }
    path.release();
    view.wait(1);
}

void sweepDoor(uint flight)(ref Script view) {
    SweepPath path = sweepFound(view, flight);
    if (!view.isFailed) {
        Position door = path.stops.ptr[0];
        view.mode(MovementMode.noclip);
        view.game.placeAt(door, Length(0));
        view.look(climb.waypointTo(view, path.stops.ptr[1]).yaw, degrees(0));
        noclip(view, SWEEP_DOOR_BACK, Key.back);
        landBelow(view, SWEEP_DOOR_LIFT);
        aimAt(view, door);
    }
    path.release();
    view.wait(1);
}

enum float SWEEP_OUT_LIFT = 0.3f;

void sweepOut(uint flight)(ref Script view) {
    SweepPath path = sweepFound(view, flight);
    if (!view.isFailed) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(path.stops.ptr[path.stops.length - 1], view.game.blockLength() * SWEEP_OUT_LIFT);
        view.look(climb.waypointTo(view, path.stops.ptr[path.stops.length - 4]).yaw, degrees(5));
    }
    path.release();
    view.wait(1);
}

enum size_t STRAIGHT_AIM_STOP = 3;

void upRoute(alias enter, double seconds)(ref Script view) {
    enter(view);
    view.enterRoute();
    view.wait(SETTLE_SECONDS);
    view.look(view.needWaypoint(STRAIGHT_AIM_STOP).yaw, degrees(0));
    view.press(seconds, Key.forward);
    view.look(degrees(0), degrees(-20));
    view.step();
}

enum Relieved : ubyte {
    high,
    deep,
}

struct FootVertex {
    SiteFrame site;
    float relief = 0;
}

bool isFurther(Relieved wanted, float relief, Maybe!FootVertex best) {
    final switch (wanted) {
        case Relieved.high:
            return !best.exists || relief > best.value.relief;
        case Relieved.deep:
            return !best.exists || relief < best.value.relief;
    }
}

Maybe!FootVertex steepestFoot(ref Script view, Relieved wanted) {
    Graph* graph = &view.game.world.graph;
    Array!uint grounds = groundsAround(view, SPAWN_GROUNDS);
    Maybe!FootVertex best;
    foreach (ground; grounds.slice()) {
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            if (sideAxis(corner, Face.first) < 3) {
                Rise rise = graph.view.ensureRise(ground, corner, ROOT);
                if (rise.kind.exists && !graph.horospheres.isUprightKind(rise.kind.value) && graph.horospheres.kinds.ptr[rise.kind.value].form != HorosphereForm.hanging) {
                    float relief = graph.view.ensureVertexClimate(graph.view.rootedCorner(ground, corner).key.slot, corner).relief;
                    if (isFurther(wanted, relief, best) && graph.view.ensureHorosphereOver(ground, corner, ROOT).exists) {
                        best = Maybe!FootVertex.of(FootVertex(groundSite(ground, corner, Face.first), relief));
                    }
                }
            }
        }
    }
    grounds.release();
    return best;
}

void rootFoot(Relieved wanted, float rise, float back, double yaw, double pitch)(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    Maybe!FootVertex found = steepestFoot(view, wanted);
    view.check(found.exists, "no ground with a smoothly blended foot rises near where the default world starts");
    if (found.exists) {
        view.mode(MovementMode.noclip);
        float lift = asinhf(sinhf(higherOf(found.value.relief, 0.0f) + rise) / coshf(back));
        view.game.placeAt(walk.ensureVertex(view.game.world.graph, found.value.site), Length(lift));
        view.look(degrees(yaw), degrees(0));
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
        view.step();
    }
}

void skyAt(float rise, double pitch)(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    noclip(view, rise, Key.jump);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

enum double VALLEY_PITCH = -8;

void valleyFloor(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    Maybe!Valley valley = ensureValley(view);
    view.check(valley.exists, "no dry ground vertex lies among the %zu grounds around spawn", VALLEY_GROUNDS);
    if (valley.exists) {
        standInValley(view, valley.value);
        view.look(climb.waypointTo(view, walk.ensureVertex(view.game.world.graph, valley.value.slope)).yaw, degrees(VALLEY_PITCH));
    }
    view.step();
}

void flownUp(float up, double yaw, double pitch)(ref Script view) {
    view.mode(MovementMode.noclip);
    view.look(degrees(yaw), degrees(-STRAIGHT_DOWN_DEGREES));
    noclip(view, up, Key.forward);
    view.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES + pitch));
    view.step();
}

void cityAerial(ref Script view) {
    enterOver(view, Over.city);
    flownUp!(1, 0, STRAIGHT_DOWN_DEGREES)(view);
}

enum size_t ARCH_STOP = 45;
enum size_t ARCH_TOWARD = 50;

void arch(ref Script view) {
    enterBastion(view);
    view.enterRoute();
    climb.follow(view, Maybe!size_t.of(ARCH_STOP));
    view.look(view.needWaypoint(ARCH_TOWARD).yaw, degrees(-15));
    view.step();
}

void backroomsDeep(alias enter)(ref Script view) {
    enter(view);
    followRoute(view, Maybe!size_t.init);
    view.look(degrees(40), degrees(0));
    view.press(5, Key.forward);
    view.press(1, Key.back);
    view.look(degrees(-60), degrees(0));
    view.step();
}

void backroomsArrival(alias enter)(ref Script view) {
    enter(view);
    followRoute(view, Maybe!size_t.init);
    view.press(1.5, Key.forward);
    view.look(degrees(180), degrees(0));
    view.step();
}

void backroomsTop(alias enter)(ref Script view) {
    enter(view);
    followRoute(view, Maybe!size_t.init);
    view.mode(MovementMode.noclip);
    noclip(view, 0.7f, Key.jump);
    view.look(degrees(120), degrees(0));
    view.step();
}

void climbTower(ref Script view) {
    enterTower(view);
    climb.route(view, 2.5f);
    view.takeFailure();
}

void far(ref Script view) {
    view.look(degrees(180), degrees(0));
    view.mode(MovementMode.fly);
    view.press(3, Key.jump);
    view.press(10.0f / FLY_SPEED, Key.forward);
    view.look(degrees(0), degrees(60));
    view.step();
}

void flight(ref Script view) {
    view.live();
    view.look(degrees(180), degrees(0));
    view.mode(MovementMode.fly);
    view.press(3, Key.jump);
    view.press(8, Key.forward);
    view.look(degrees(0), degrees(60));
    view.step();
}

void landscape(ref Script view) {
    view.mode(MovementMode.noclip);
    noclip(view, 2, Key.forward);
    noclip(view, 0.7f, Key.jump);
    view.look(degrees(0), degrees(25));
    liftClear(view);
    view.step();
}

enum float RISING_LIFT = 0.3f;

void backFromFoot(ref Script view, Maybe!SiteFrame foot, float back, double pitch) {
    if (foot.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.ensureVertex(view.game.world.graph, foot.value), Length(RISING_LIFT));
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
    }
    view.step();
}

void risings(float back, double pitch)(ref Script view) {
    view.defaultWorld();
    Maybe!SiteFrame rising = ensureRisingFrom(view, rootSite(view.game.world.graph.anchorSlot), ROOT, CITY);
    view.check(rising.exists, "no city rises among the ground vertices searched from spawn");
    backFromFoot(view, rising, back, pitch);
}

Maybe!SiteFrame risingOnGrounds(ref Script view, KindTag wanted) {
    Graph* graph = &view.game.world.graph;
    Array!uint grounds = groundsAround(view, SPAWN_GROUNDS);
    Maybe!SiteFrame found;
    size_t index = 0;
    while (!found.exists && index < grounds.length) {
        foreach (at; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) at;
            if (!found.exists && sideAxis(corner, Face.first) < 3) {
                SiteFrame site = groundSite(grounds.ptr[index], corner, Face.first);
                if (graph.view.ensureRisingTag(siteOf(site), ROOT) == wanted) {
                    found = Maybe!SiteFrame.of(site);
                }
            }
        }
        index += 1;
    }
    grounds.release();
    return found;
}

enum float TERRACES_BACK = 1.2f;
enum double TERRACES_PITCH = 35;

void terracesRising(ref Script view) {
    view.defaultWorld();
    Maybe!SiteFrame rising = risingOnGrounds(view, TERRACES);
    view.check(rising.exists, "no terraces rise among the grounds searched around spawn");
    backFromFoot(view, rising, TERRACES_BACK, TERRACES_PITCH);
}

void slope(ref Script view) {
    view.plane(degrees(40));
    view.press(3, Key.forward);
    view.look(degrees(60), degrees(0));
    view.step();
}

void tower(ref Script view) {
    enterTower(view);
    view.mode(MovementMode.noclip);
    view.enterStructure(Length(2));
    noclip(view, 0.75f, Key.forward);
    view.look(degrees(180), degrees(20));
    view.step();
}

void onAxis(alias enter, float height, double yaw, double pitch)(ref Script view) {
    enter(view);
    view.mode(MovementMode.noclip);
    view.enterStructure(Length(height));
    view.look(degrees(yaw), degrees(pitch));
    view.step();
}

void cityFrom(float rise, double yaw, double pitch)(ref Script view) {
    enterOver(view, Over.city);
    view.mode(MovementMode.noclip);
    noclip(view, rise, Key.jump);
    view.look(degrees(yaw), degrees(pitch));
    view.step();
}

void footpath(ref Script view) {
    enterFootpath(view);
    view.enterRoute();
    view.mode(MovementMode.noclip);
    noclip(view, 0.7f, Key.jump);
    view.look(degrees(0), degrees(75));
    view.step();
}

void trees(ref Script view) {
    view.mode(MovementMode.fly);
    view.press(1, Key.jump);
    view.look(degrees(90), degrees(0));
    view.press(5, Key.forward);
    view.look(degrees(0), degrees(20));
    view.step();
}

void treetop(ref Script view) {
    view.defaultWorld();
    view.mode(MovementMode.noclip);
    noclip(view, 1.2f, Key.forward);
    view.look(degrees(0), degrees(-75));
    view.step();
}

void vaultsGallery(ref Script view) {
    enterOver(view, Over.vaults);
    followRoute(view, Maybe!size_t.init);
    view.look(view.needWaypoint(1).yaw, degrees(15));
    view.step();
}

void farFlight(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    noclip(view, 9.6f, Key.forward);
    view.look(degrees(0), degrees(5));
    view.step();
}

enum double LAWN_LOAD_SECONDS = 8;

void loadedFrom(float rise, double pitch)(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    noclip(view, rise, Key.jump);
    view.look(degrees(0), degrees(pitch));
    view.live();
    view.wait(LAWN_LOAD_SECONDS);
}

enum double GRASS_WALK_SECONDS = 6;

void grassLevel(double pitch)(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.live();
    view.look(degrees(180), degrees(0));
    view.press(GRASS_WALK_SECONDS, Key.forward);
    view.look(degrees(0), degrees(pitch));
    view.wait(LAWN_LOAD_SECONDS);
}
