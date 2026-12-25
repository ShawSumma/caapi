module app.scripts.sky;

import core.stdc.math : asinhf, coshf, sinhf;
import app.script : Script, degrees;
import climb = app.scripts.climb;
import app.scripts.grounds : VALLEY_GROUNDS, Valley, ensureRisingFrom, ensureValley, groundsAround, standInValley;
import app.scripts.structure_climb : STRAIGHT_SCENE;
import app.scripts.structure_straight : LEAST_SWEEP_STOPS, SweepPath;
import app.scripts.tests : nthSweep;
import app.scripts.views : SPAWN_GROUNDS, aimAt, followRoute, noclip;
import walk = app.scripts.walk : FLY_SPEED, SETTLE_SECONDS, STRAIGHT_DOWN_DEGREES;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.units : Length;
import client.hosting : ensureRisingTag;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.blueprint : RouteStop;
import common.worldgen.horospheres : HorosphereId, ROOT, Rise, ensureHorosphereOver, ensureRise, ensureVertexClimate;
import common.worldgen.structure : SiteFrame, forwarded, groundSite, rootSite, rootedCorner, sideAxis, siteOf, sitePlacement, turnSite;
import contract.grounds : HorosphereForm;
import contract.site : Turn;
import contract.tags : KindTag, tagNamed;
import geometry.honeycomb : CORNER_COUNT, Corner, Face;
import geometry.lorentz : Motion, Point;
import plugins.game.game : RouteWaypoint;
import plugins.game.keys : Key;

enum float LANDMARK_APART = 1.5f;

enum float FLIGHT_VIEW_BACK = 1.6f;
enum float FLIGHT_VIEW_RISE = 0.5f;

void flightAside(string scene, double yaw)(ref Script view) {
    view.structure(scene);
    const(RouteStop)[] route = view.game.world.graph.structures.blueprint.route.slice();
    view.check(route.length > 1, "the %s scene lays no route", scene.ptr);
    if (!view.isFailed) {
        RouteStop first = route[0];
        RouteStop middle = route[route.length / 2];
        Position start = walk.columnPosition(view, first.site, first.spot.x, first.spot.y, first.spot.z);
        Position crest = walk.columnPosition(view, middle.site, middle.spot.x, middle.spot.y, middle.spot.z);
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

void flightCrest(string scene)(ref Script view) {
    view.structure(scene);
    const(RouteStop)[] route = view.game.world.graph.structures.blueprint.route.slice();
    size_t crest = route.length / 4;
    view.check(crest > CREST_BACK_STOPS, "the %s scene lays no route over a crest", scene.ptr);
    if (!view.isFailed) {
        RouteStop before = route[crest - CREST_BACK_STOPS];
        RouteStop top = route[crest];
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.columnPosition(view, before.site, before.spot.x, before.spot.y, before.spot.z), Length(CREST_EYE));
        aimAt(view, walk.columnPosition(view, top.site, top.spot.x, top.spot.y, top.spot.z));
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
    SweepPath path = nthSweep(view, flight);
    view.check(path.stops.length >= LEAST_SWEEP_STOPS, "no sweeping connector stands near the start of the default world");
    return path;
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

void sweepOut(ref Script view) {
    SweepPath path = sweepFound(view, 6);
    if (!view.isFailed) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(path.stops.ptr[path.stops.length - 1], view.game.blockLength() * 0.3f);
        view.look(climb.waypointTo(view, path.stops.ptr[path.stops.length - 4]).yaw, degrees(5));
    }
    path.release();
    view.wait(1);
}

enum size_t STRAIGHT_AIM_STOP = 3;

void upStraight(double seconds)(ref Script view) {
    view.structure(STRAIGHT_SCENE);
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
                    bool further = !best.exists || (wanted == Relieved.high && relief > best.value.relief) || (wanted == Relieved.deep && relief < best.value.relief);
                    if (further) {
                        Maybe!HorosphereId made = graph.view.ensureHorosphereOver(ground, corner, ROOT);
                        if (made.exists) {
                            best = Maybe!FootVertex.of(FootVertex(groundSite(ground, corner, Face.first), relief));
                        }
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
        Graph* graph = &view.game.world.graph;
        Point!float foot = sitePlacement(found.value.site, graph.layout) * Point!float.origin();
        view.mode(MovementMode.noclip);
        float lift = asinhf(sinhf(higherOf(found.value.relief, 0.0f) + rise) / coshf(back));
        view.game.placeAt((*graph).ensureNormalized(Position(graph.idAt(found.value.site.node), Motion!float.shiftTo(foot))), Length(lift));
        view.look(degrees(yaw), degrees(0));
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
        view.step();
    }
}

enum float ALOFT_RISE = 1.2f;
enum double ALOFT_PITCH = 53;

void aloft(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    noclip(view, ALOFT_RISE, Key.jump);
    view.look(degrees(0), degrees(ALOFT_PITCH));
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

void overview(ref Script view) {
    view.mode(MovementMode.noclip);
    view.look(degrees(0), degrees(-STRAIGHT_DOWN_DEGREES));
    noclip(view, 1.6f, Key.forward);
    view.look(degrees(0), degrees(2 * STRAIGHT_DOWN_DEGREES));
    view.step();
}

void arch(ref Script view) {
    view.structure("bastion");
    view.enterRoute();
    climb.follow(view, Maybe!size_t.of(45));
    view.look(view.needWaypoint(50).yaw, degrees(-15));
    view.step();
}

void backroomsDeep(ref Script view) {
    view.structure("stair tower plain backrooms one-way");
    followRoute(view, Maybe!size_t.init);
    view.look(degrees(40), degrees(0));
    view.press(5, Key.forward);
    view.press(1, Key.back);
    view.look(degrees(-60), degrees(0));
    view.step();
}

void backrooms(ref Script view) {
    view.structure("stair tower plain backrooms one-way");
    followRoute(view, Maybe!size_t.init);
    view.press(1.5, Key.forward);
    view.look(degrees(180), degrees(0));
    view.step();
}

void backroomsTop(ref Script view) {
    view.structure("stair tower plain backrooms one-way");
    followRoute(view, Maybe!size_t.init);
    view.mode(MovementMode.noclip);
    noclip(view, 0.7f, Key.jump);
    view.look(degrees(120), degrees(0));
    view.step();
}

enum int BIG_TREE_EDGES = 1;
enum float BIG_TREE_BACK = 1.0f;
enum float BIG_TREE_RISE = 0.3f;
enum double BIG_TREE_PITCH = -20;

void bigtree(ref Script view) {
    view.defaultWorld();
    Graph* graph = &view.game.world.graph;
    SiteFrame tree = forwarded(graph.view.turnSite(rootSite(graph.anchorSlot), Turn.right), BIG_TREE_EDGES);
    Point!float foot = sitePlacement(tree, graph.layout) * Point!float.origin();
    view.mode(MovementMode.noclip);
    view.game.placeAt((*graph).ensureNormalized(Position(graph.idAt(tree.node), Motion!float.shiftTo(foot))), Length(0));
    noclip(view, BIG_TREE_BACK, Key.back);
    noclip(view, BIG_TREE_RISE, Key.jump);
    view.look(degrees(0), degrees(BIG_TREE_PITCH));
    view.step();
}

void cityAerial(ref Script view) {
    view.structure("city");
    view.mode(MovementMode.noclip);
    view.look(degrees(0), degrees(-STRAIGHT_DOWN_DEGREES));
    noclip(view, 1.0f, Key.forward);
    view.look(degrees(0), degrees(2 * STRAIGHT_DOWN_DEGREES));
    view.step();
}

void climbTower(ref Script view) {
    view.structure("tower");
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

enum double FLIGHT_PITCH = 60;

void flight(ref Script view) {
    view.live();
    view.look(degrees(180), degrees(0));
    view.mode(MovementMode.fly);
    view.press(3, Key.jump);
    view.press(8, Key.forward);
    view.look(degrees(0), degrees(FLIGHT_PITCH));
    view.step();
}

void landscape(ref Script view) {
    view.mode(MovementMode.noclip);
    noclip(view, 2.0f, Key.forward);
    view.look(degrees(0), degrees(-STRAIGHT_DOWN_DEGREES));
    noclip(view, 0.7f, Key.forward);
    view.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES + 25));
    view.step();
}

enum uint RISINGS_GROUND = tagNamed("grounds:city");

void risings(float back, double pitch)(ref Script view) {
    view.defaultWorld();
    Graph* graph = &view.game.world.graph;
    Maybe!SiteFrame rising = ensureRisingFrom(view, rootSite(graph.anchorSlot), ROOT, KindTag.of(RISINGS_GROUND));
    view.check(rising.exists, "no city rises among the ground vertices searched from spawn");
    if (rising.exists) {
        Point!float foot = sitePlacement(rising.value, graph.layout) * Point!float.origin();
        view.mode(MovementMode.noclip);
        view.game.placeAt((*graph).ensureNormalized(Position(graph.idAt(rising.value.node), Motion!float.shiftTo(foot))), Length(TERRACES_LIFT));
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
    }
    view.step();
}

void showcase(float height, double yaw, double pitch)(ref Script view) {
    view.structure("showcase");
    view.mode(MovementMode.noclip);
    view.enterStructure(Length(height));
    view.look(degrees(yaw), degrees(pitch));
    view.step();
}

enum double STREET_YAW = 40;
enum float STREET_RISE = 0.5f;
enum double STREET_PITCH = 5;

void streetFar(ref Script view) {
    view.structure("city");
    view.mode(MovementMode.noclip);
    view.look(degrees(STREET_YAW), degrees(0));
    noclip(view, STREET_RISE, Key.jump);
    view.look(degrees(0), degrees(STREET_PITCH));
    view.step();
}

void skyline(ref Script view) {
    view.structure("city");
    view.mode(MovementMode.noclip);
    noclip(view, 0.45f, Key.jump);
    view.look(degrees(330), degrees(5));
    view.step();
}

void skyward(ref Script view) {
    view.mode(MovementMode.noclip);
    view.look(degrees(90), degrees(-STRAIGHT_DOWN_DEGREES));
    noclip(view, 2.5f, Key.forward);
    view.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES + 70));
    view.step();
}

void slope(ref Script view) {
    view.plane(degrees(40));
    view.press(3, Key.forward);
    view.look(degrees(60), degrees(0));
    view.step();
}

void tower(ref Script view) {
    view.structure("tower");
    view.mode(MovementMode.noclip);
    view.enterStructure(Length(2));
    noclip(view, 0.75f, Key.forward);
    view.look(degrees(180), degrees(20));
    view.step();
}

void footpath(ref Script view) {
    view.structure("footpath");
    view.enterRoute();
    view.mode(MovementMode.noclip);
    noclip(view, 0.7f, Key.jump);
    view.look(degrees(0), degrees(75));
    view.step();
}

enum double TREES_YAW = 90;

void trees(ref Script view) {
    view.mode(MovementMode.fly);
    view.press(1, Key.jump);
    view.look(degrees(TREES_YAW), degrees(0));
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

enum double VAULTS_GALLERY_PITCH = 15;

void vaultsGallery(ref Script view) {
    view.structure("vaults");
    followRoute(view, Maybe!size_t.init);
    view.look(view.needWaypoint(1).yaw, degrees(VAULTS_GALLERY_PITCH));
    view.step();
}

size_t landmarkStop(ref Script view, uint wanted) {
    size_t stop = 1;
    uint found = 0;
    view.enterRoute(stop);
    Maybe!RouteWaypoint next = view.routeWaypoint(stop + 1);
    while (found < wanted && next.exists) {
        if (next.value.horizontal.value > LANDMARK_APART) {
            found += 1;
        }
        stop += 1;
        view.enterRoute(stop);
        next = view.routeWaypoint(stop + 1);
    }
    return stop;
}

void landmarkOf(uint wanted, double pitch = 30)(ref Script view) {
    view.defaultWorld();
    view.mode(MovementMode.noclip);
    landmarkStop(view, wanted);
    noclip(view, 0.9f, Key.jump);
    noclip(view, 1.2f, Key.back);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

enum uint TERRACES_GROUND = tagNamed("skies:terraces");
enum float TERRACES_LIFT = 0.3f;
enum float TERRACES_BACK = 1.2f;
enum double TERRACES_PITCH = 35;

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

void terracesRising(ref Script view) {
    view.defaultWorld();
    Graph* graph = &view.game.world.graph;
    Maybe!SiteFrame rising = risingOnGrounds(view, KindTag.of(TERRACES_GROUND));
    view.check(rising.exists, "no terraces rise among the grounds searched around spawn");
    if (rising.exists) {
        Point!float foot = sitePlacement(rising.value, graph.layout) * Point!float.origin();
        view.mode(MovementMode.noclip);
        view.game.placeAt((*graph).ensureNormalized(Position(graph.idAt(rising.value.node), Motion!float.shiftTo(foot))), Length(TERRACES_LIFT));
        noclip(view, TERRACES_BACK, Key.back);
        view.look(degrees(0), degrees(TERRACES_PITCH));
    }
    view.step();
}

enum float FAR_FLIGHT_AHEAD = 9.6f;
enum double FAR_FLIGHT_PITCH = 5;

void farFlight(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    view.look(degrees(0), degrees(0));
    noclip(view, FAR_FLIGHT_AHEAD, Key.forward);
    view.look(degrees(0), degrees(FAR_FLIGHT_PITCH));
    view.step();
}

enum float LAWN_RISE = 0.5f;
enum double LAWN_PITCH = 60;
enum double LAWN_LOAD_SECONDS = 8;

void lawnView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    noclip(view, LAWN_RISE, Key.jump);
    view.look(degrees(0), degrees(LAWN_PITCH));
    view.live();
    view.wait(LAWN_LOAD_SECONDS);
}

enum float RIM_RISE = 1.8f;
enum double RIM_PITCH = 62;

void planeRimView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    noclip(view, RIM_RISE, Key.jump);
    view.look(degrees(0), degrees(RIM_PITCH));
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

enum float HORIZON_RISE = 1;
enum double HORIZON_PITCH = 3;

void horizonView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    noclip(view, HORIZON_RISE, Key.jump);
    view.look(degrees(0), degrees(HORIZON_PITCH));
    view.step();
}
