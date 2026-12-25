module app.scripts.canopy;

import app.script : Script, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import climb = app.scripts.climb;
import app.scripts.escher : onRootLine;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, dot, magnitude, minus, scaled;
import client.sights : Corners, ensureSpot, firstCorner, nearestBlock;
import common.character.controller : MovementMode, movedBy, wayTo;
import common.position : Position;
import common.worldgen.gravity : gravityAt;
import common.worldgen.horospheres : ensureNeighbors;
import common.worldgen.structure : SiteFrame, moveToLevel, turnSite;
import contract.material : Material;
import contract.site : Spot, Turn;
import plugins.game.beacons : sightingOfPosition;
import plugins.game.game : RouteWaypoint;
import plugins.game.keys : Key;
import plugins.turtle.turtle : Found;

enum int LOWEST_CELL = 0;
enum int HIGHEST_CELL = 48;
enum int LIFT_CELLS = 24;
enum int ISLAND_DEPTH = 12;
enum uint COUNTED_VERTICES = 600;

enum double OVERVIEW_PITCH = 30;
enum double LOAD_SECONDS = 8;

void loadAround(ref Script view) {
    view.live();
    view.wait(LOAD_SECONDS);
}

void overview(ref Script view) {
    view.structure("canopy");
    walk.spawn(view);
    Maybe!Position farTop = farIslandTop(view, walk.ensureStart(view));
    view.check(farTop.exists, "no island stands at a vertex beside the one the canopy starts on");
    if (!view.isFailed) {
        view.look(climb.waypointTo(view, farTop.value).yaw, degrees(OVERVIEW_PITCH));
        view.step();
    }
}

enum float HIGH_OVER = 0.5f;
enum double ABOVE_PITCH = 65;

void fromAbove(ref Script view) {
    view.structure("canopy");
    walk.spawn(view);
    Maybe!Position farTop = farIslandTop(view, walk.ensureStart(view));
    view.check(farTop.exists, "no island stands at a vertex beside the one the canopy starts on");
    if (!view.isFailed) {
        view.mode(MovementMode.noclip);
        view.press(HIGH_OVER / walk.NOCLIP_SPEED, Key.jump);
        view.look(climb.waypointTo(view, farTop.value).yaw, degrees(ABOVE_PITCH));
        loadAround(view);
        view.step();
    }
}

enum size_t SAMPLED_VERTICES = 60;
enum double ISLAND_ODDS = 0.35;
enum double ODDS_SLACK = 0.15;

int highestOn(ref Script world, SiteFrame site) {
    Material stone = world.game.materialNamed("base:sandstone");
    Material soil = world.game.materialNamed("base:dirt");
    Found ground = Found.none;
    int highest = LOWEST_CELL - 1;
    int z = LIFT_CELLS - ISLAND_DEPTH;
    while (z < HIGHEST_CELL) {
        Position at = towerSpot(world, site, 0.5f, 0.5f, z + 0.5f);
        world.game.generateWithin(at, Length(world.game.blockLength().value));
        Maybe!Material held = walk.generatedAt(world, at);
        if (held.exists && held.value != Material.none) {
            highest = z;
        }
        if (held.exists && (held.value == stone || held.value == soil)) {
            ground = Found.some;
        }
        z += 1;
    }
    if (ground == Found.some) {
        return highest;
    } else {
        return LOWEST_CELL - 1;
    }
}

enum int STAIR_X = 6;
enum int STAIR_TREADS = 5;
enum int DECK_CELL = 5;
enum float STAND_OVER = 1.5f;
enum int COTTAGE_LOW = 2;
enum int COTTAGE_HIGH = 5;
enum int HOUSE_ROOF = 5;
enum int PERCH_EDGE = 4;
enum int UNDER_PERCH = 3;
enum float BELOW_FEET = 1.2f;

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

bool isPlankAt(ref Script world, Position at) {
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    Maybe!Material held = walk.generatedAt(world, at);
    return held.exists && held.value == world.game.materialNamed("base:wood-planks");
}

struct Holding {
    SiteFrame site;
    bool swapped;
    uint looked;
}

alias Holds = Maybe!bool function(ref Script world, SiteFrame site);

Maybe!bool holdsStackedHut(ref Script world, SiteFrame site) {
    if (!isPlankAt(world, quarterSpot(world, site, false, DECK_CELL + 0.5f, DECK_CELL + 0.5f, DECK_CELL + 0.5f))) {
        return Maybe!bool.init;
    } else if (isPlankAt(world, quarterSpot(world, site, false, STAIR_X + 0.5f, 0.5f, 1.5f))) {
        return Maybe!bool.of(false);
    } else if (isPlankAt(world, quarterSpot(world, site, true, STAIR_X + 0.5f, 0.5f, 1.5f))) {
        return Maybe!bool.of(true);
    } else {
        return Maybe!bool.init;
    }
}

Maybe!Material materialAt(ref Script world, Position at) {
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    return walk.generatedAt(world, at);
}

Maybe!bool holdsCottage(ref Script world, SiteFrame site) {
    Maybe!Material wall = materialAt(world, quarterSpot(world, site, false, COTTAGE_HIGH + 0.5f, COTTAGE_HIGH + 0.5f, 1.5f));
    Maybe!Material room = materialAt(world, quarterSpot(world, site, false, COTTAGE_LOW + 1.5f, COTTAGE_LOW + 1.5f, 1.5f));
    if (!(wall.exists && wall.value == world.game.materialNamed("base:birch-wood") && room.exists && room.value == Material.none)) {
        return Maybe!bool.init;
    } else {
        Maybe!Material door = materialAt(world, quarterSpot(world, site, false, COTTAGE_LOW + 0.5f, COTTAGE_LOW + 1.5f, 1.5f));
        return Maybe!bool.of(!(door.exists && door.value == Material.none));
    }
}

Maybe!bool holdsPerch(ref Script world, SiteFrame site) {
    bool deck = isPlankAt(world, quarterSpot(world, site, false, PERCH_EDGE + 0.5f, PERCH_EDGE + 0.5f, 0.5f));
    Maybe!Material under = materialAt(world, quarterSpot(world, site, false, PERCH_EDGE + 0.5f, PERCH_EDGE + 0.5f, -UNDER_PERCH + 0.5f));
    if (deck && under.exists && under.value == Material.none) {
        return Maybe!bool.of(false);
    } else {
        return Maybe!bool.init;
    }
}

void standOnPerch(ref Script world) {
    world.structure("canopy");
    walk.spawn(world);
    Maybe!Holding found = findHolding(world, &holdsPerch);
    world.check(found.exists, "no hut on its own floating deck among the canopy vertices looked at");
    if (!world.isFailed) {
        Holding at = found.value;
        world.game.placeAt(quarterSpot(world, at.site, false, PERCH_EDGE + 0.5f, PERCH_EDGE + 0.5f, STAND_OVER), Length(0));
        world.wait(walk.SETTLE_SECONDS);
        Position feet = world.game.world.graph.movedBy(world.game.characterState.position, gravityAt(world.game.world.graph, world.game.characterState.position).up.scaled(-BELOW_FEET * world.game.blockLength().value));
        bool onPlank = isPlankAt(world, feet);
        world.claim(Topic.blocks, "Some canopy vertices with no island hold a small hut on its own plank deck, with air under the deck's corners: a body set on the deck stands on it.", world.isOnGround() && onPlank, Measure.of("vertices looked at", at.looked));
    }
}

enum int MID_SPAN = 11;
enum uint CROSSING_STEPS = 1200;
enum float LOOK_AHEAD_BLOCKS = 2;
enum float STILL_AHEAD = 1;
enum float FAR_ISLAND_REACH = 12;
enum float LEAST_CROSSING_BLOCKS = 3;

Maybe!Material underFeet(ref Script world) {
    return materialAt(world, world.game.world.graph.movedBy(world.game.characterState.position, gravityAt(world.game.world.graph, world.game.characterState.position).up.scaled(-BELOW_FEET * world.game.blockLength().value)));
}

enum int DEEPEST_PLANK = -8;
enum int HIGHEST_PLANK = 3;

struct PlankAt {
    int z;
    float side;
}

Maybe!PlankAt plankHeight(ref Script world, SiteFrame site, bool swapped, int step) {
    Maybe!PlankAt plank;
    foreach_reverse (z; DEEPEST_PLANK .. HIGHEST_PLANK) {
        foreach (side; [-0.5f, 0.5f, -1.5f, 1.5f, -2.5f, 2.5f]) {
            if (!plank.exists && isBridgePlankAt(world, quarterSpot(world, site, swapped, step + 0.5f, side, z + 0.5f))) {
                plank = Maybe!PlankAt.of(PlankAt(z, side));
            }
        }
    }
    return plank;
}

bool isBridgePlankAt(ref Script world, Position at) {
    Maybe!Material held = materialAt(world, at);
    return held.exists && held.value == world.game.materialNamed("base:spruce-wood");
}

bool isBridgeAlong(ref Script world, SiteFrame site, bool swapped) {
    return plankHeight(world, site, swapped, MID_SPAN).exists && plankHeight(world, site, swapped, MID_SPAN - 1).exists;
}

Maybe!bool holdsBridge(ref Script world, SiteFrame site) {
    if (isBridgeAlong(world, site, false)) {
        return Maybe!bool.of(false);
    } else if (isBridgeAlong(world, site, true)) {
        return Maybe!bool.of(true);
    } else {
        return Maybe!bool.init;
    }
}

void crossBridge(ref Script world) {
    world.structure("canopy");
    walk.spawn(world);
    Maybe!Holding found = findHolding(world, &holdsBridge);
    world.check(found.exists, "no bridge among the canopy vertices looked at");
    if (!world.isFailed) {
        Holding at = found.value;
        PlankAt first = plankHeight(world, at.site, at.swapped, MID_SPAN - 1).value;
        world.game.placeAt(quarterSpot(world, at.site, at.swapped, MID_SPAN - 0.5f, first.side, first.z + STAND_OVER), Length(0));
        world.wait(walk.SETTLE_SECONDS);
        bool started = world.isOnGround();
        Maybe!Position farTop = farIslandTop(world, at.site);
        world.check(farTop.exists, "no island at a vertex next to the bridge's start");
        if (!world.isFailed) {
            Material plank = world.game.materialNamed("base:spruce-wood");
            BridgeWalk crossing = walkBridgeTo(world, farTop.value, plank);
            world.claim(Topic.blocks, "A canopy bridge joins two islands without rails, and a body walking along it from its first planks comes off on the island at the far end, not into the air.", started && isOffBridge(world, crossing.under, plank) && crossing.left < FAR_ISLAND_REACH, Measure.of("blocks from the first planks at the end", crossing.crossed), Measure.of("blocks from the far island's top at the end", crossing.left), Measure.of("stands on at the end", walk.nameOf(world, crossing.under)), Measure.of("standing at the start", cast(int) started));
        }
    }
}

bool isOffBridge(ref Script world, Maybe!Material under, Material plank) {
    return world.isOnGround() && under.exists && under.value != Material.none && under.value != plank;
}

struct BridgeWalk {
    float crossed;
    float left;
    Maybe!Material under;
    float highest;
    float lowest;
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
    while (steps < CROSSING_STEPS && !((world.traveled().value - setOff) / block > LEAST_CROSSING_BLOCKS && isOffBridge(world, under, plankMaterial))) {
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

Maybe!Position farIslandTop(ref Script world, SiteFrame site) {
    Maybe!Position found;
    float nearest = float.infinity;
    foreach (neighbor; world.game.world.graph.view.ensureNeighbors(site)) {
        SiteFrame level = world.game.world.graph.view.moveToLevel(neighbor, 0);
        int top = highestOn(world, level);
        if (top >= LOWEST_CELL) {
            Position over = quarterSpot(world, level, false, 0.5f, 0.5f, top - LIFT_CELLS + STAND_OVER);
            float away = world.game.sightingOfPosition(over).distance.value;
            if (away < nearest) {
                nearest = away;
                found = Maybe!Position.of(over);
            }
        }
    }
    return found;
}

enum double BRIDGE_VIEW_PITCH = 35;

void bridgeView(ref Script view) {
    view.structure("canopy");
    walk.spawn(view);
    Maybe!Holding found = findHolding(view, &holdsBridge);
    view.check(found.exists, "no bridge among the canopy vertices looked at");
    if (!view.isFailed) {
        Holding at = found.value;
        PlankAt first = plankHeight(view, at.site, at.swapped, MID_SPAN - 1).value;
        view.game.placeAt(quarterSpot(view, at.site, at.swapped, MID_SPAN - 0.5f, first.side, first.z + STAND_OVER), Length(0));
        view.wait(walk.SETTLE_SECONDS);
        Maybe!Position farTop = farIslandTop(view, at.site);
        if (farTop.exists) {
            view.look(climb.waypointTo(view, farTop.value).yaw, degrees(BRIDGE_VIEW_PITCH));
        }
        loadAround(view);
        view.step();
    }
}

enum float PERCH_SEEN_FROM = 12;

void perchView(ref Script view) {
    view.structure("canopy");
    walk.spawn(view);
    Maybe!Holding found = findHolding(view, &holdsPerch);
    view.check(found.exists, "no hut on its own floating deck among the canopy vertices looked at");
    if (!view.isFailed) {
        Holding at = found.value;
        view.mode(MovementMode.noclip);
        view.game.placeAt(quarterSpot(view, at.site, false, PERCH_SEEN_FROM, PERCH_SEEN_FROM, HOUSE_ROOF), Length(0));
        RouteWaypoint toward = climb.waypointTo(view, quarterSpot(view, at.site, false, 0.5f, 0.5f, 1.5f));
        view.look(toward.yaw, degrees(OVERVIEW_PITCH));
        loadAround(view);
        view.step();
    }
}

Maybe!Holding findHolding(ref Script world, Holds holds) {
    uint looked = 0;
    Maybe!Holding found;
    bool isHolding(SiteFrame site) {
        looked += 1;
        Maybe!bool swapped = holds(world, site);
        if (swapped.exists) {
            found = Maybe!Holding.of(Holding(site, swapped.value, looked));
        }
        return swapped.exists;
    }
    firstCorner!isHolding(world.game.world.graph, walk.ensureStart(world), SAMPLED_VERTICES * 3);
    return found;
}

void enterCottage(ref Script world) {
    world.structure("canopy");
    walk.spawn(world);
    Maybe!Holding found = findHolding(world, &holdsCottage);
    world.check(found.exists, "no hamlet among the canopy vertices looked at");
    if (!world.isFailed) {
        Holding at = found.value;
        world.game.placeAt(quarterSpot(world, at.site, at.swapped, 0.5f, COTTAGE_LOW + 1.5f, STAND_OVER), Length(0));
        world.wait(walk.SETTLE_SECONDS);
        Position[2] path = [quarterSpot(world, at.site, at.swapped, COTTAGE_LOW + 0.5f, COTTAGE_LOW + 1.5f, STAND_OVER), quarterSpot(world, at.site, at.swapped, COTTAGE_LOW + 1.5f, COTTAGE_LOW + 1.5f, STAND_OVER)];
        size_t reached = climb.followPath(world, path[]);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material overhead = materialAt(world, quarterSpot(world, at.site, at.swapped, COTTAGE_LOW + 1.5f, COTTAGE_LOW + 1.5f, HOUSE_ROOF + 0.5f));
        world.claim(Topic.blocks, "Some large canopy islands hold a hamlet, a cottage in each quarter around a green: a body walks from the green through a cottage door and stands inside under its roof.", reached == path.length && world.isOnGround() && overhead.exists && overhead.value != Material.none, Measure.of("vertices looked at", at.looked), Measure.of("stops reached", reached));
    }
}

enum float GREEN_BACK = -0.5f;

void hamletFromGreen(ref Script view) {
    view.structure("canopy");
    walk.spawn(view);
    Maybe!Holding found = findHolding(view, &holdsCottage);
    view.check(found.exists, "no hamlet among the canopy vertices looked at");
    if (!view.isFailed) {
        Holding at = found.value;
        view.game.placeAt(quarterSpot(view, at.site, at.swapped, -GREEN_BACK, -GREEN_BACK, STAND_OVER), Length(0));
        view.wait(walk.SETTLE_SECONDS);
        RouteWaypoint toward = climb.waypointTo(view, quarterSpot(view, at.site, at.swapped, COTTAGE_HIGH, COTTAGE_HIGH, STAND_OVER));
        view.look(toward.yaw, degrees(0));
        loadAround(view);
        view.step();
    }
}

void climbStackedHut(ref Script world) {
    world.structure("canopy");
    walk.spawn(world);
    Maybe!Holding found = findHolding(world, &holdsStackedHut);
    uint vertices = 0;
    Maybe!SiteFrame stacked;
    bool swapped = false;
    if (found.exists) {
        vertices = found.value.looked;
        stacked = Maybe!SiteFrame.of(found.value.site);
        swapped = found.value.swapped;
    }
    world.check(stacked.exists, "no stacked hut among %u canopy vertices", vertices);
    if (!world.isFailed) {
        SiteFrame site = stacked.value;
        world.game.placeAt(quarterSpot(world, site, swapped, STAIR_X + 1.5f, 0.5f, STAND_OVER), Length(0));
        world.wait(walk.SETTLE_SECONDS);
        float began = world.altitude().value;
        Position[STAIR_TREADS + 1] path;
        foreach (tread; 0 .. STAIR_TREADS) {
            path[tread] = quarterSpot(world, site, swapped, STAIR_X + 0.5f, tread + 0.5f, tread + 1 + STAND_OVER);
        }
        path[STAIR_TREADS] = quarterSpot(world, site, swapped, DECK_CELL - 0.5f, STAIR_TREADS - 0.5f, DECK_CELL + STAND_OVER);
        size_t reached = climb.followPath(world, path[]);
        world.wait(walk.SETTLE_SECONDS);
        float rose = (world.altitude().value - began) / world.game.blockLength().value;
        world.claim(Topic.blocks, "Some canopy islands hold a hut on the roof of a hut: a body walks the outside stair one block a tread from the turf onto the deck between them, rising a story.", reached == path.length && world.isOnGround() && rose > DECK_CELL - STAND_OVER, Measure.of("vertices looked at", vertices), Measure.of("stops reached", reached), Measure.of("blocks risen", rose));
    }
}

void islandShare(ref Script world) {
    world.structure("canopy");
    walk.spawn(world);
    Corners corners = Corners.from(world.game.world.graph.view, walk.ensureStart(world));
    corners.ensureNext(world.game.world.graph.view);
    uint islands = 0;
    uint vertices = 0;
    int lowestTop = HIGHEST_CELL;
    int highestTop = LOWEST_CELL;
    while (vertices < SAMPLED_VERTICES && corners.hasNext()) {
        int top = highestOn(world, corners.ensureNext(world.game.world.graph.view));
        vertices += 1;
        if (top >= LIFT_CELLS - ISLAND_DEPTH) {
            islands += 1;
            lowestTop = lowerOf(lowestTop, top);
            highestTop = higherOf(highestTop, top);
        }
    }
    corners.release();
    double share = islands / cast(double) vertices;
    world.claim(Topic.blocks, "Over a sample of canopy vertices about a third hold an island, and their tops stand at different heights.", share > ISLAND_ODDS - ODDS_SLACK && share < ISLAND_ODDS + ODDS_SLACK && highestTop > lowestTop, Measure.of("vertices", vertices), Measure.of("islands", islands), Measure.of("lowest top cell", lowestTop), Measure.of("highest top cell", highestTop));
}

void rootIsland(ref Script world) {
    world.structure("canopy");
    walk.spawn(world);
    int solid = 0;
    int top = LOWEST_CELL - 1;
    int z = LOWEST_CELL;
    while (z < HIGHEST_CELL) {
        Position at = onRootLine(world, 0.5f, 0.5f, z + 0.5f);
        world.game.generateWithin(at, Length(world.game.blockLength().value));
        Maybe!Material held = walk.generatedAt(world, at);
        if (held.exists && held.value != Material.none) {
            solid += 1;
            top = z;
        }
        z += 1;
    }
    world.claim(Topic.blocks, "The canopy's first island stands on a trunk over its root vertex, solid from the floor of leaves an edge below up to the turf, and the body stands on it.", top >= LIFT_CELLS && solid == top - LOWEST_CELL + 1 && world.isOnGround(), Measure.of("solid cells on the root line", solid), Measure.of("highest solid cell", top), Measure.of("body altitude", world.altitude().value));
}
