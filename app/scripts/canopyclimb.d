module app.scripts.canopyclimb;

import core.stdc.math : coshf;
import app.script : Script, degrees;
import app.scripts.canopy : COUNTED_VERTICES, HOUSE_ROOF, loadAround, quarterSpot, underFeet;
import app.scripts.claims : Measure, Topic, claim;
import climb = app.scripts.climb;
import app.scripts.grounds : groundTagged;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import base.units : Length;
import base.vector3 : dot;
import client.hosting : ensureRisingTag;
import client.sights : Corners, firstCorner;
import common.character.controller : MovementMode;
import common.position : Position;
import common.worldgen.blueprint : RouteStop;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.gravity : gravityAt;
import common.worldgen.horospheres : Ground, HorosphereId, ROOT, edgeOf;
import common.worldgen.structure : SiteFrame, columnPoint, rootSite, siteOf, siteToNode;
import contract.material : Material;
import geometry.lorentz : Point;
import plugins.canopy.canopy : CANOPY_TAG;
import plugins.game.game : RouteWaypoint;
import plugins.game.keys : Key;
import plugins.grounds.grounds : WILD_TAG;

enum string CANOPY_SIGHT = "Canopy";
enum float CANOPY_LEAST_EDGES = 1;
enum float PULL_ALONG = 0.99f;
enum double LOOK_BACK = 180;

void startAtCanopy(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    walk.goToSight(world, CANOPY_SIGHT);
}

void inWorlds(ref Script view) {
    startAtCanopy(view);
    if (!view.isFailed) {
        view.wait(walk.LANDING_SECONDS);
        view.look(degrees(LOOK_BACK), degrees(0));
        loadAround(view);
        view.step();
    }
}

void startInWorlds(ref Script world) {
    startAtCanopy(world);
    if (!world.isFailed) {
        world.wait(walk.LANDING_SECONDS);
        Position at = world.game.characterState.position;
        float edge = world.game.world.graph.view.edgeOf();
        Maybe!Ground ground = groundTagged(world, at, CANOPY_TAG);
        world.check(ground.exists, "the body arrived away from the canopy");
        if (!world.isFailed) {
            float over = ground.value.surface.distanceTo(at.local * Point!float.origin()) / edge;
            float along = gravityAt(world.game.world.graph, at).up.dot(ground.value.surface.upAt(at.local));
            float overRoot = world.game.world.graph.view.ensurePlaneHeight(ROOT, at) / edge;
            world.claim(Topic.structures, "Worlds holds the canopy as a risen ground facing back toward the first: arriving there, the body stands on an island more than an edge over the canopy's plane, pulled along the canopy's up.", world.isOnGround() && over > CANOPY_LEAST_EDGES && along > PULL_ALONG, Measure.of("edges over the canopy plane", over), Measure.of("pull along the canopy's up", along), Measure.of("edges over the first ground's plane", overRoot));
        }
    }
}

enum size_t LEAST_CLIMB_STOPS = 20;
enum double RARER_BY = 4;

uint risersOver(ref Script world, SiteFrame start, HorosphereId over) {
    Corners corners = Corners.from(world.game.world.graph.view, start);
    uint looked = 0;
    uint risers = 0;
    while (looked < COUNTED_VERTICES && corners.hasNext()) {
        SiteFrame corner = corners.ensureNext(world.game.world.graph.view);
        looked += 1;
        if (world.game.world.graph.view.ensureRisingTag(siteOf(corner), over).exists) {
            risers += 1;
        }
    }
    corners.release();
    return risers;
}

void rareRisers(ref Script world) {
    startAtCanopy(world);
    if (!world.isFailed) {
        world.wait(walk.LANDING_SECONDS);
        Maybe!Ground ground = groundTagged(world, world.game.characterState.position, CANOPY_TAG);
        world.check(ground.exists, "the body arrived away from the canopy");
        if (!world.isFailed) {
            HorosphereId canopyGround = ground.value.horosphere;
            uint onCanopy = risersOver(world, world.game.world.graph.horospheres.horosphere(canopyGround).foot, canopyGround);
            uint onFirst = risersOver(world, rootSite(world.game.world.graph.anchorSlot), ROOT);
            world.claim(Topic.structures, "Grounds rise from the canopy only rarely: over the same number of vertices, far fewer risen grounds stand on the canopy than on the first ground, though some may.", onCanopy * RARER_BY < onFirst, Measure.of("vertices counted on each", COUNTED_VERTICES), Measure.of("risers on the canopy", onCanopy), Measure.of("risers on the first ground", onFirst));
        }
    }
}

enum float RISER_SEEN_FROM = 16;

void riserView(ref Script view) {
    startAtCanopy(view);
    if (!view.isFailed) {
        view.wait(walk.LANDING_SECONDS);
        Maybe!Ground ground = groundTagged(view, view.game.characterState.position, CANOPY_TAG);
        view.check(ground.exists, "the body arrived away from the canopy");
        if (!view.isFailed) {
            HorosphereId canopyGround = ground.value.horosphere;
            bool isRising(SiteFrame corner) {
                return view.game.world.graph.view.ensureRisingTag(siteOf(corner), canopyGround).exists;
            }
            Maybe!SiteFrame riser = firstCorner!isRising(view.game.world.graph, view.game.world.graph.horospheres.horosphere(canopyGround).foot, COUNTED_VERTICES);
            view.check(riser.exists, "no ground rises from the canopy within %u vertices", COUNTED_VERTICES);
            if (!view.isFailed) {
                view.mode(MovementMode.noclip);
                view.game.placeAt(quarterSpot(view, riser.value, false, RISER_SEEN_FROM, RISER_SEEN_FROM, HOUSE_ROOF), Length(0));
                RouteWaypoint toward = climb.waypointTo(view, quarterSpot(view, riser.value, false, 0.5f, 0.5f, HOUSE_ROOF));
                view.look(toward.yaw, degrees(0));
                loadAround(view);
                view.step();
            }
        }
    }
}

enum float ROUTE_JUMP = 1;

float coshApart(ref Script world, Position from, RouteStop stop) {
    Point!float there = world.game.world.graph.ownView.siteToNode(stop.site, world.game.world.graph.slotOf(from.node).value) * columnPoint(world.game.world.graph.layout, stop.spot);
    return (from.local * Point!float.origin()).coshDistance(there);
}

Position stopPosition(ref Script world, RouteStop stop) {
    return world.game.ensureSitePosition(stop.site, columnPoint(world.game.world.graph.layout, stop.spot));
}

struct Run {
    size_t first;
    size_t last;
}

Run canopyRun(ref Script world) {
    Position island = world.game.characterState.position;
    const(RouteStop)[] stops = world.game.world.graph.structures.blueprint.route.slice();
    size_t nearest = 0;
    float least = float.infinity;
    foreach (index, stop; stops) {
        float apart = coshApart(world, island, stop);
        if (apart < least) {
            least = apart;
            nearest = index;
        }
    }
    Run run = Run(nearest, nearest);
    while (run.first > 0 && coshApart(world, stopPosition(world, stops[run.first]), stops[run.first - 1]) < coshf(ROUTE_JUMP)) {
        run.first -= 1;
    }
    while (run.last + 1 < stops.length && coshApart(world, stopPosition(world, stops[run.last]), stops[run.last + 1]) < coshf(ROUTE_JUMP)) {
        run.last += 1;
    }
    return run;
}

void walkRun(ref Script world, Run run) {
    size_t index = run.first + 1;
    uint steps = 0;
    world.hold(Key.forward);
    while (!world.isFailed && index <= run.last + 1) {
        if (climb.approach(world, world.routeWaypoint(index).value, index, steps) == climb.Approach.reached) {
            index += 1;
        }
    }
    world.release(Key.forward, Key.jump);
    world.wait(walk.SETTLE_SECONDS);
}

void claimOnCanopy(ref Script world, string law, Measure walked, Measure began) {
    Position at = world.game.characterState.position;
    Maybe!Ground ground = groundTagged(world, at, CANOPY_TAG);
    world.check(ground.exists, "the walk in Worlds ended away from the canopy");
    if (!world.isFailed) {
        float over = ground.value.surface.distanceTo(at.local * Point!float.origin()) / world.game.world.graph.view.edgeOf();
        float along = gravityAt(world.game.world.graph, at).up.dot(ground.value.surface.upAt(at.local));
        world.claim(Topic.structures, law, world.isOnGround() && over > CANOPY_LEAST_EDGES && along > PULL_ALONG, walked, began, Measure.of("edges over the canopy plane", over), Measure.of("pull along the canopy's up", along));
    }
}

void climbInWorlds(ref Script world) {
    startAtCanopy(world);
    world.check(!world.isFailed && world.game.world.graph.structures.blueprint.route.length > 0, "Worlds has no route stops");
    if (!world.isFailed) {
        Run run = canopyRun(world);
        world.enterRoute(run.first + 1);
        world.wait(walk.SETTLE_SECONDS);
        float began = world.game.world.graph.view.ensurePlaneHeight(ROOT, world.game.characterState.position) / world.game.world.graph.view.edgeOf();
        walkRun(world, run);
        claimOnCanopy(world, "In Worlds a connector climbs from the first ground to the canopy: a body walks its stair from the lower door out onto the canopy's first island, pulled along the canopy's up.", Measure.of("stops walked", run.last + 1 - run.first), Measure.of("edges over the first ground at the lower door", began));
    }
}

enum uint MOST_WALK_STEPS = 12000;
enum float AT_DOOR = 0.03f;

void walkFromStart(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Position start = world.game.characterState.position;
    walk.goToSight(world, CANOPY_SIGHT);
    world.check(world.game.world.graph.structures.blueprint.route.length > 0, "Worlds has no route stops");
    if (!world.isFailed) {
        Run run = canopyRun(world);
        Position door = stopPosition(world, world.game.world.graph.structures.blueprint.route.ptr[run.first]);
        world.game.placeAt(start, Length(0));
        world.wait(walk.SETTLE_SECONDS);
        uint steps = 0;
        world.hold(Key.forward);
        RouteWaypoint toward = climb.waypointTo(world, door);
        while (!world.isFailed && steps < MOST_WALK_STEPS && toward.horizontal.value > AT_DOOR) {
            world.look(toward.yaw, degrees(0));
            world.release(Key.jump);
            if (world.isOnGround() && world.horizontalSpeed().value < walk.BLOCKED_SPEED) {
                world.hold(Key.jump);
            }
            world.step();
            steps += 1;
            toward = climb.waypointTo(world, door);
        }
        world.release(Key.forward, Key.jump);
        world.check(toward.horizontal.value <= AT_DOOR, "the walk from the start did not reach the canopy connector's lower door (%.4f away after %u steps)", cast(double) toward.horizontal.value, steps);
        if (!world.isFailed) {
            walkRun(world, run);
            claimOnCanopy(world, "From the normal start of Worlds a body walks over the ground to the canopy's connector and climbs it onto the canopy's first island.", Measure.of("steps walked to the lower door", steps), Measure.of("stops climbed", run.last + 1 - run.first));
        }
    }
}

void climbConnector(ref Script world) {
    world.structure("canopyclimb");
    walk.spawn(world);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing at the foot of the canopy's connector");
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    if (!world.isFailed) {
        Position at = world.game.characterState.position;
        Maybe!Ground ground = groundTagged(world, at, CANOPY_TAG);
        world.check(ground.exists, "the connector ended away from the canopy");
        if (!world.isFailed) {
            float over = ground.value.surface.distanceTo(at.local * Point!float.origin()) / world.game.world.graph.view.edgeOf();
            float along = gravityAt(world.game.world.graph, at).up.dot(ground.value.surface.upAt(at.local));
            world.claim(Topic.structures, "A connector climbs from the first ground to the canopy: a body walks its stair from the lower door and out of the upper door onto the canopy's first island, standing over the canopy's plane and pulled along its up.", world.isOnGround() && reached >= LEAST_CLIMB_STOPS && over > CANOPY_LEAST_EDGES && along > PULL_ALONG, Measure.of("stops reached", reached), Measure.of("edges over the canopy plane", over), Measure.of("pull along the canopy's up", along));
        }
    }
}

enum float RISER_REACH_EDGES = 4;

void climbFromCanopy(ref Script world) {
    world.structure("canopyriser");
    walk.spawn(world);
    world.game.generateWithin(world.game.characterState.position, Length(RISER_REACH_EDGES * world.game.world.graph.view.edgeOf()));
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing at the foot of the riser's connector on the canopy");
    Maybe!Material foot = underFeet(world);
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    if (!world.isFailed) {
        Position at = world.game.characterState.position;
        Maybe!Ground ground = groundTagged(world, at, WILD_TAG);
        world.check(ground.exists, "the connector ended away from the riser");
        if (!world.isFailed) {
            float over = ground.value.surface.distanceTo(at.local * Point!float.origin()) / world.game.world.graph.view.edgeOf();
            float along = gravityAt(world.game.world.graph, at).up.dot(ground.value.surface.upAt(at.local));
            world.claim(Topic.structures, "A ground that rises from the canopy is reached by a connector from the mesa island under its foot: a body walks its stair from the canopy up onto the risen ground, standing over that ground's plane and pulled along its up.", world.isOnGround() && reached >= LEAST_CLIMB_STOPS && over > 0 && along > PULL_ALONG && foot.exists && foot.value != Material.none, Measure.of("stands on at the lower door", walk.nameOf(world, foot)), Measure.of("stops reached", reached), Measure.of("edges over the risen ground's plane", over), Measure.of("pull along its up", along));
        }
    }
}
