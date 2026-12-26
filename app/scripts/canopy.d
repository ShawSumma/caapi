module app.scripts.canopy;

import core.stdc.math : tanhf;
import app.script : Script, degrees, materialNamed;
import app.scripts.canopyclimb : startAtCanopy;
import app.scripts.claims : Measure, Topic, claim;
import climb = app.scripts.climb;
import app.scripts.grounds : groundTagged;
import app.scripts.views : aimAt;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, dot, magnitude, minus, scaled;
import client.hosting : ensureRisingTag;
import client.sights : Corners, ensureSpot, firstCorner, nearestBlock;
import common.character.controller : MovementMode, movedBy, wayTo;
import common.position : Position;
import common.worldgen.gravity : gravityAt;
import common.worldgen.horospheres : ROOT, edgeOf, ensureNeighbors;
import common.worldgen.structure : SiteFrame, ensureSiteHash, moveToLevel, siteOf, turnSite;
import contract.material : Material;
import contract.site : SitePart, Spot, Turn;
import contract.tags : KindTag;
import plugins.canopy.canopy : CANOPY_TAG, WAY_ODDS_SALT;
import plugins.canopy.plan : Bearing, Islet, LANDING_TOP, TRUNK_TAG, Tuning, Use, vertexIslet;
import plugins.canopy.ways : FROM_BUILT, WayKind, wayKind;
import plugins.game.beacons : sightingOfPosition;
import plugins.game.keys : Key;
import plugins.turtle.turtle : unitOf;

enum Tuning TUNING = Tuning(0.78, 0.85, 0.45, 0.3, 0.1);
enum int LIFT_CELLS = 24;
enum uint COUNTED_VERTICES = 600;
enum size_t SAMPLED_VERTICES = 60;
enum float STAND_OVER = 1.5f;
enum float BELOW_FEET = 1.2f;
enum int HOUSE_ROOF = 5;
enum double LOAD_SECONDS = 8;

void loadAround(ref Script view) {
    view.live();
    view.wait(LOAD_SECONDS);
}

Position towerSpot(ref Script world, SiteFrame site, float x, float y, float z) {
    return world.game.world.graph.ensureSpot(world.game.world.graph.view.turnSite(site, Turn.pitchUp), Spot(x, y, z));
}

Position quarterSpot(ref Script world, SiteFrame site, bool swapped, float x, float y, float z) {
    float across = x;
    float along = y;
    if (swapped) {
        across = y;
        along = x;
    }
    return towerSpot(world, site, across, along, LIFT_CELLS + z);
}

Maybe!Material materialAt(ref Script world, Position at) {
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    return walk.generatedAt(world, at);
}

bool isPlankAt(ref Script world, Position at) {
    return walk.isMaterial(world, materialAt(world, at), "base:wood-planks");
}

Maybe!Material underFeet(ref Script world) {
    return materialAt(world, world.game.world.graph.movedBy(world.game.characterState.position, gravityAt(world.game.world.graph, world.game.characterState.position).up.scaled(-BELOW_FEET * world.game.blockLength().value)));
}

Islet isletAt(ref Script world, SiteFrame site) {
    ulong vertex = world.game.world.graph.view.ensureSiteHash(site, SitePart.vertex);
    Bearing bearing = Bearing.free;
    KindTag rising = world.game.world.graph.view.ensureRisingTag(siteOf(site), ROOT);
    if (vertex == world.game.world.graph.view.ensureSiteHash(walk.ensureStart(world), SitePart.vertex)) {
        bearing = Bearing.root;
    } else if (rising.exists && rising != TRUNK_TAG) {
        bearing = Bearing.riser;
    }
    Tuning tuning = TUNING;
    return vertexIslet(vertex, bearing, tuning);
}

Position overIslet(ref Script world, SiteFrame site, float over) {
    return towerSpot(world, site, 0.5f, 0.5f, isletAt(world, site).top + 1 + over);
}

enum float NEAR_HIGH = 3;

Maybe!SiteFrame isletBeside(ref Script world, SiteFrame site) {
    Maybe!SiteFrame found;
    foreach (neighbor; world.game.world.graph.view.ensureNeighbors(site)) {
        SiteFrame level = world.game.world.graph.view.moveToLevel(neighbor, 0);
        if (!found.exists && isletAt(world, level).isThere()) {
            found = Maybe!SiteFrame.of(level);
        }
    }
    return found;
}

void overview(ref Script view) {
    view.structure("canopy");
    walk.spawn(view);
    Maybe!SiteFrame beside = isletBeside(view, walk.ensureStart(view));
    view.check(beside.exists, "no island stands at a vertex beside the one the canopy starts on");
    if (!view.isFailed) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(overIslet(view, walk.ensureStart(view), NEAR_HIGH), Length(0));
        aimAt(view, overIslet(view, beside.value, 0));
        view.step();
    }
}

void seenFrom(float height, float aside, float toward)(ref Script view) {
    startAtCanopy(view);
    if (!view.isFailed) {
        SiteFrame foot = view.game.world.graph.horospheres.horosphere(groundTagged(view, view.game.characterState.position, CANOPY_TAG).value.horosphere).foot;
        Position axis = towerSpot(view, foot, 0, 0, height);
        Position beside = towerSpot(view, foot, 1, 0, height);
        Maybe!(Vec3!float) way = view.game.world.graph.wayTo(axis, beside);
        view.mode(MovementMode.noclip);
        view.game.placeAt(view.game.world.graph.view.ensureNormalized(view.game.world.graph.movedBy(axis, way.value.scaled(tanhf(aside) / magnitude(way.value)))), Length(0));
        aimAt(view, towerSpot(view, foot, 0, 0, toward));
        view.step();
    }
}

struct FoundIslet {
    SiteFrame site;
    Islet islet;
    uint looked;
}

Maybe!FoundIslet findUse(ref Script world, Use use) {
    uint looked = 0;
    Maybe!FoundIslet found;
    bool isUsed(SiteFrame site) {
        looked += 1;
        Islet islet = isletAt(world, site);
        if (islet.isThere() && islet.use == use) {
            found = Maybe!FoundIslet.of(FoundIslet(site, islet, looked));
        }
        return found.exists;
    }
    firstCorner!isUsed(world.game.world.graph, walk.ensureStart(world), COUNTED_VERTICES);
    return found;
}

enum float USE_SEEN_FROM = 0.75f;
enum float USE_SEEN_OVER = 7;
enum float USE_AIM = 5;

void useView(Use use)(ref Script view) {
    view.structure("canopy");
    walk.spawn(view);
    Maybe!FoundIslet found = findUse(view, use);
    view.check(found.exists, "no island of the kind wanted among the canopy vertices looked at");
    if (!view.isFailed) {
        SiteFrame site = found.value.site;
        Position over = overIslet(view, site, USE_SEEN_OVER);
        Position beside = towerSpot(view, site, 1.5f, 1.2f, found.value.islet.top + 1 + USE_SEEN_OVER);
        Maybe!(Vec3!float) way = view.game.world.graph.wayTo(over, beside);
        view.mode(MovementMode.noclip);
        view.game.placeAt(view.game.world.graph.movedBy(over, way.value.scaled(USE_SEEN_FROM / magnitude(way.value))), Length(0));
        aimAt(view, overIslet(view, site, USE_AIM));
        view.step();
    }
}

struct FoundWay {
    SiteFrame from;
    SiteFrame to;
}

Maybe!FoundWay findWay(ref Script world, WayKind kind) {
    Maybe!FoundWay found;
    bool isJoined(SiteFrame site) {
        if (isletAt(world, site).isThere()) {
            SiteFrame heading = site;
            foreach (_; 0 .. 4) {
                ulong edge = world.game.world.graph.view.ensureSiteHash(heading, SitePart.edge);
                SiteFrame there = world.game.world.graph.view.moveToLevel(world.game.world.graph.view.ensureNeighbors(heading)[0], 0);
                if (!found.exists && unitOf(edge, WAY_ODDS_SALT) < TUNING.edgeWayOdds && wayKind(edge) == kind && isletAt(world, there).isThere()) {
                    found = Maybe!FoundWay.of(FoundWay(site, there));
                }
                heading = world.game.world.graph.view.turnSite(heading, Turn.right);
            }
        }
        return found.exists;
    }
    firstCorner!isJoined(world.game.world.graph, walk.ensureStart(world), COUNTED_VERTICES);
    return found;
}

enum float WAY_DROP = 3;
enum float WAY_EYE = 6;

Position wayStart(ref Script world, FoundWay way, float over) {
    Position from = overIslet(world, way.from, over);
    Position to = overIslet(world, way.to, over);
    world.game.generateWithin(from, Length(world.game.blockLength().value));
    Vec3!float up = gravityAt(world.game.world.graph, from).up;
    Vec3!float toward = world.game.world.graph.wayTo(from, to).value;
    Vec3!float along = toward.minus(up.scaled(toward.dot(up)));
    return world.game.world.graph.view.ensureNormalized(world.game.world.graph.movedBy(from, along.scaled(FROM_BUILT * world.game.blockLength().value / magnitude(along))));
}

void wayView(WayKind kind)(ref Script view) {
    view.structure("canopy");
    walk.spawn(view);
    Maybe!FoundWay found = findWay(view, kind);
    view.check(found.exists, "no way of the kind wanted among the canopy vertices looked at");
    if (!view.isFailed) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(wayStart(view, found.value, WAY_EYE), Length(0));
        aimAt(view, overIslet(view, found.value.to, 0));
        view.step();
    }
}

enum uint CROSSING_STEPS = 2400;
enum float FOOT_AHEAD = 0.9f;
enum float LOWEST_AHEAD = -2.2f;
enum float ARRIVED_BLOCKS = 9;
enum float LOOK_AHEAD_BLOCKS = 2;
enum float STILL_AHEAD = 1;
enum float LEAST_CROSSING_BLOCKS = 3;

bool isGapAhead(ref Script world, Position goal) {
    float block = world.game.blockLength().value;
    Position body = world.game.characterState.position;
    Vec3!float up = gravityAt(world.game.world.graph, body).up;
    Maybe!(Vec3!float) way = world.game.world.graph.wayTo(body, goal);
    uint held = 0;
    if (way.exists) {
        Vec3!float level = way.value.minus(up.scaled(way.value.dot(up)));
        Position ahead = world.game.world.graph.movedBy(body, level.scaled(FOOT_AHEAD * block / magnitude(level)));
        float down = -BELOW_FEET;
        while (down > LOWEST_AHEAD) {
            Maybe!Material under = materialAt(world, world.game.world.graph.movedBy(ahead, up.scaled(down * block)));
            if (under.exists && under.value != Material.none) {
                held += 1;
            }
            down -= 0.5f;
        }
    }
    return held == 0;
}

void crossWay(ref Script world, WayKind kind, string law) {
    Maybe!FoundWay found = findWay(world, kind);
    world.check(found.exists, "no way of the kind wanted among the canopy vertices looked at");
    if (!world.isFailed) {
        float block = world.game.blockLength().value;
        Position goal = overIslet(world, found.value.to, STAND_OVER - 1);
        world.game.placeAt(wayStart(world, found.value, WAY_DROP), Length(0));
        world.wait(walk.LANDING_SECONDS);
        bool started = world.isOnGround();
        float away = world.game.sightingOfPosition(goal).distance.value / block;
        uint steps = 0;
        world.hold(Key.forward);
        while (!world.isFailed && steps < CROSSING_STEPS && world.game.sightingOfPosition(goal).distance.value / block > ARRIVED_BLOCKS) {
            world.look(climb.waypointTo(world, goal).yaw, degrees(0));
            world.release(Key.jump);
            if (world.isOnGround() && (world.horizontalSpeed().value < walk.BLOCKED_SPEED || isGapAhead(world, goal))) {
                world.hold(Key.jump);
            }
            world.step();
            steps += 1;
        }
        world.release(Key.forward, Key.jump);
        world.wait(walk.SETTLE_SECONDS);
        float left = world.game.sightingOfPosition(goal).distance.value / block;
        world.claim(Topic.blocks, law, started && world.isOnGround() && left < ARRIVED_BLOCKS + 1, Measure.of("blocks from the far island's middle at first", away), Measure.of("at the end", left), Measure.of("steps", steps), Measure.of("stands on at the end", walk.nameOf(world, underFeet(world))));
    }
}

void crossWays(ref Script world) {
    world.structure("canopy");
    walk.spawn(world);
    crossWay(world, WayKind.rope, "A rope bridge joins two of the canopy's islands: a body walks over it from one to the other.");
    crossWay(world, WayKind.bough, "A bough joins two of the canopy's islands: a body walks along it from one to the other.");
    crossWay(world, WayKind.timber, "A timber bridge joins two of the canopy's islands: a body walks over it from one to the other.");
    crossWay(world, WayKind.stones, "Stepping stones join two of the canopy's islands: a body jumps from one to the next until it is across.");
}

immutable Use[6] BUILDINGS = [Use.cottage, Use.lodge, Use.lookout, Use.nursery, Use.workshop, Use.study];
enum int ROOF_FROM = 3;
enum int ROOF_LOOKED = 24;
enum float DOOR_WITHIN = 8;

bool isRoofed(ref Script world, FoundIslet found) {
    int up = ROOF_FROM;
    while (up < ROOF_LOOKED && !(materialAt(world, towerSpot(world, found.site, 0.5f, 0.5f, found.islet.top + 1.5f + up)) != Maybe!Material.of(Material.none))) {
        up += 1;
    }
    return up < ROOF_LOOKED;
}

void buildings(ref Script world) {
    world.structure("canopy");
    walk.spawn(world);
    uint found = 0;
    uint stood = 0;
    uint roofed = 0;
    uint doors = 0;
    foreach (use; BUILDINGS) {
        Maybe!FoundIslet at = findUse(world, use);
        if (at.exists) {
            found += 1;
            world.game.placeAt(overIslet(world, at.value.site, STAND_OVER), Length(0));
            world.wait(walk.SETTLE_SECONDS);
            if (world.isOnGround()) {
                stood += 1;
            }
            if (isRoofed(world, at.value)) {
                roofed += 1;
            }
            if (nearestBlock(world.game.world.graph, world.game.characterState.position, world.game.materialNamed("game:door"), Length(DOOR_WITHIN * world.game.blockLength().value)).exists) {
                doors += 1;
            }
        }
    }
    world.claim(Topic.blocks, "Six kinds of building stand on the canopy's larger islands: a cottage, a lodge, a lookout, a nursery, a workshop and a study. In each a body stands on its floor under a roof, and it has a door.", found == BUILDINGS.length && stood == found && roofed == found && doors == found, Measure.of("kinds found", found), Measure.of("stood in", stood), Measure.of("roofed", roofed), Measure.of("with a door", doors));
}

enum double LEAST_ISLAND_SHARE = 0.6;
enum float LEAST_RADIUS_APART = 4;

void islandShare(ref Script world) {
    world.structure("canopy");
    walk.spawn(world);
    Corners corners = Corners.from(world.game.world.graph.view, walk.ensureStart(world));
    corners.ensureNext(world.game.world.graph.view);
    uint islands = 0;
    uint turfed = 0;
    uint vertices = 0;
    int lowest = int.max;
    int highest = int.min;
    float smallest = float.infinity;
    float largest = 0;
    while (vertices < SAMPLED_VERTICES && corners.hasNext()) {
        SiteFrame site = corners.ensureNext(world.game.world.graph.view);
        Islet islet = isletAt(world, site);
        vertices += 1;
        if (islet.isThere()) {
            islands += 1;
            lowest = lowerOf(lowest, islet.top);
            highest = higherOf(highest, islet.top);
            smallest = lowerOf(smallest, cast(float) islet.radius);
            largest = higherOf(largest, cast(float) islet.radius);
            Maybe!Material ground = materialAt(world, towerSpot(world, site, 0.5f, 0.5f, islet.top - 1.5f));
            if (ground.exists && ground.value != Material.none) {
                turfed += 1;
            }
        }
    }
    corners.release();
    double share = islands / cast(double) vertices;
    world.claim(Topic.blocks, "Most canopy vertices hold an island, and the islands differ in height and size.", share > LEAST_ISLAND_SHARE && turfed == islands && highest > lowest && largest - smallest > LEAST_RADIUS_APART, Measure.of("vertices", vertices), Measure.of("islands", islands), Measure.of("with ground at their top", turfed), Measure.of("lowest top cell", lowest), Measure.of("highest top cell", highest), Measure.of("smallest radius", smallest), Measure.of("largest radius", largest));
}

enum int TRUNK_EDGES_DOWN = 8;

void rootIsland(ref Script world) {
    world.structure("canopy");
    walk.spawn(world);
    uint wood = 0;
    foreach (edge; 0 .. TRUNK_EDGES_DOWN) {
        if (walk.isMaterial(world, materialAt(world, towerSpot(world, walk.ensureStart(world), 4.5f, 0.5f, -(edge + 0.5f) * LIFT_CELLS)), "base:oak-wood")) {
            wood += 1;
        }
    }
    world.claim(Topic.blocks, "The canopy's first island stands on the trunk of the tree all the islands hang in: under it there is wood at each of the eight edges down to the roots, and the body stands on the island.", wood == TRUNK_EDGES_DOWN && world.isOnGround(), Measure.of("edges down with wood", wood), Measure.of("body altitude", world.altitude().value));
}

enum float FALL_FROM = -30;
enum float FALL_BESIDE = 11.5f;
enum double MOST_FALL_SECONDS = 30;
enum float LEAST_FALLEN_EDGES = 5;

void fallBeside(ref Script world) {
    world.structure("canopy");
    walk.spawn(world);
    world.game.placeAt(towerSpot(world, walk.ensureStart(world), -FALL_BESIDE, FALL_BESIDE, FALL_FROM), Length(0));
    float began = world.altitude().value;
    double fallen = 0;
    world.step();
    while (!world.isFailed && !world.isOnGround() && fallen < MOST_FALL_SECONDS) {
        world.step();
        fallen += world.timestep.value;
    }
    float dropped = (began - world.altitude().value) / world.game.world.graph.view.edgeOf();
    world.claim(Topic.falls, "The canopy does not hang over nothing: a body that falls beside its trunk lands on the rock the tree stands in.", world.isOnGround() && dropped > LEAST_FALLEN_EDGES, Measure.of("edges fallen", dropped), Measure.of("seconds falling", fallen));
}

enum float CLIMB_FROM = -198;
enum float EXIT_ASIDE = 4;
enum float EXIT_LOOKED = 20.5f;
enum float HEAD_OVER = 1.6f;
enum double MOST_CLIMB_SECONDS = 120;

void climbTrunk(ref Script world) {
    world.structure("canopy");
    walk.spawn(world);
    SiteFrame start = walk.ensureStart(world);
    Position exit;
    uint found = 0;
    foreach (turn; 0 .. 4) {
        Position place = towerSpot(world, start, EXIT_ASIDE * (2 * (turn % 2) - 1.0f), EXIT_ASIDE * (2 * (turn / 2) - 1.0f), EXIT_LOOKED);
        if (walk.isMaterial(world, materialAt(world, place), "base:hangvine")) {
            exit = place;
            found += 1;
        }
    }
    world.check(found == 1, "%u vines lead out of the canopy's trunk", found);
    if (!world.isFailed) {
        world.game.placeAt(towerSpot(world, start, 0.5f, 0.5f, CLIMB_FROM), Length(0));
        float top = LANDING_TOP * world.game.blockLength().value;
        double climbed = 0;
        world.hold(Key.jump);
        while (!world.isFailed && world.altitude().value < top && climbed < MOST_CLIMB_SECONDS) {
            if (world.altitude().value > 0) {
                world.look(climb.waypointTo(world, exit).yaw, degrees(0));
                world.hold(Key.forward);
            }
            world.step();
            climbed += world.timestep.value;
        }
        world.release(Key.jump, Key.forward);
        world.claim(Topic.structures, "A vine runs up inside the canopy's trunk: a body that holds it climbs from the roots up onto the first island.", world.altitude().value >= top, Measure.of("seconds climbing", climbed), Measure.of("altitude reached", world.altitude().value), Measure.of("holds", cast(uint) climb.isHolding(world)), Measure.of("over the body", walk.nameOf(world, overHead(world))));
    }
}

Maybe!Material overHead(ref Script world) {
    return materialAt(world, world.game.world.graph.movedBy(world.game.characterState.position, gravityAt(world.game.world.graph, world.game.characterState.position).up.scaled(HEAD_OVER * world.game.blockLength().value)));
}

struct BridgeWalk {
    float crossed;
    float left;
    Maybe!Material under;
    float highest;
    float lowest;
}

bool isOffBridge(ref Script world, Maybe!Material under, Material plank) {
    return world.isOnGround() && under.exists && under.value != Material.none && under.value != plank;
}

BridgeWalk walkBridgeTo(ref Script world, Position goal, Material plankMaterial) {
    float block = world.game.blockLength().value;
    Position startedAt = world.game.characterState.position;
    float setOff = world.traveled().value;
    Maybe!Material under = underFeet(world);
    uint steps = 0;
    float began = world.altitude().value;
    float highest = 0;
    float lowest = 0;
    world.hold(Key.forward);
    while (steps < CROSSING_STEPS / 2 && !((world.traveled().value - setOff) / block > LEAST_CROSSING_BLOCKS && isOffBridge(world, under, plankMaterial))) {
        Position body = world.game.characterState.position;
        Position aim = goal;
        Maybe!(Vec3!float) way = world.game.world.graph.wayTo(body, goal);
        if (way.exists) {
            Vec3!float up = gravityAt(world.game.world.graph, body).up;
            Vec3!float level = way.value.minus(up.scaled(way.value.dot(up)));
            Position ahead = world.game.world.graph.movedBy(body, level.scaled(LOOK_AHEAD_BLOCKS * block / magnitude(level)));
            Maybe!Position plank = nearestBlock(world.game.world.graph, ahead, plankMaterial, Length(LOOK_AHEAD_BLOCKS * block));
            if (plank.exists && climb.waypointTo(world, plank.value).horizontal.value > STILL_AHEAD * block) {
                aim = world.game.world.graph.movedBy(plank.value, gravityAt(world.game.world.graph, plank.value).up.scaled(STAND_OVER * block));
            }
        }
        world.look(climb.waypointTo(world, aim).yaw, degrees(0));
        world.step();
        world.release(Key.jump);
        if (world.isOnGround() && world.horizontalSpeed().value < walk.BLOCKED_SPEED) {
            world.hold(Key.jump);
        }
        steps += 1;
        under = underFeet(world);
        float rise = (world.altitude().value - began) / block;
        highest = higherOf(highest, rise);
        lowest = lowerOf(lowest, rise);
    }
    world.release(Key.forward, Key.jump);
    world.wait(walk.SETTLE_SECONDS);
    return BridgeWalk(world.game.sightingOfPosition(startedAt).distance.value / block, world.game.sightingOfPosition(goal).distance.value / block, underFeet(world), highest, lowest);
}
