module app.scripts.canopy;

import base.maybe : Maybe;
import base.units : Length;
import common.character.controller : MovementMode;
import base.numbers : higherOf, lowerOf;
import common.position : Position;
import client.sights : Corners, nearestBlock, sightAt, sightCount;
import common.character.controller : wayTo;
import base.vector3 : Vec3;
import common.worldgen.horospheres : HorosphereId;
import common.worldgen.structure : rootSite, siteOf;
import client.hosting : ensureRisingTag;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.gravity : gravityAt;
import common.worldgen.horospheres : Grounds, ROOT, edgeOf, groundsIn;
import plugins.game.finding : startAtSight;
import base.vector3 : dot;
import geometry.lorentz : Point;
import contract.site : SitePart, Turn;
import plugins.canopy.canopy : BRIDGE_SAG, CANOPY_TAG;
import common.worldgen.structure : SiteFrame, forwarded, moveToLevel, turnSite;
import common.worldgen.structure : ensureSiteHash;
import plugins.turtle.turtle : Found;
import plugins.game.keys : Key;
import contract.material : Material;
import app.script : Script, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.escher : onRootLine;
import walk = app.scripts.walk;
import climb = app.scripts.climb;
import core.stdc.math : cosf, coshf, floorf, sinf, sqrt;
import base.numbers : PI;
import common.worldgen.structure : edgeCells;
import common.worldgen.blueprint : RouteStop;
import common.worldgen.structure : columnPoint, siteToNode;
import plugins.game.beacons : sightingOfPlace;
import plugins.game.game : RouteWaypoint;
import common.character.controller : movedBy;
import base.vector3 : magnitude, minus, scaled;

enum int LOWEST_CELL = 0;
enum int HIGHEST_CELL = 48;
enum int LIFT_CELLS = 24;
enum int ISLAND_DEPTH = 12;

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
        view.press(HIGH_OVER / walk.NOCLIP_SPEED, Key.up);
        view.look(climb.waypointTo(view, farTop.value).yaw, degrees(ABOVE_PITCH));
        loadAround(view);
        view.step();
    }
}

enum size_t SAMPLED_VERTICES = 60;
enum double ISLAND_ODDS = 0.35;
enum double ODDS_SLACK = 0.15;

int highestOn(ref Script world, SiteFrame site) {
    SiteFrame up = world.game.world.graph.view.turnSite(site, Turn.pitchUp);
    Material stone = world.game.materialNamed("base:sandstone");
    Material soil = world.game.materialNamed("base:dirt");
    Found ground = Found.none;
    int highest = LOWEST_CELL - 1;
    int z = LIFT_CELLS - ISLAND_DEPTH;
    while (z < HIGHEST_CELL) {
        int edge = z / LIFT_CELLS;
        SiteFrame level = world.game.world.graph.view.moveToLevel(forwarded(up, edge), 0);
        Position at = walk.columnPosition(world, level, 0.5f, 0.5f, z - edge * LIFT_CELLS + 0.5f);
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

Position quarterSpot(ref Script world, SiteFrame site, bool swapped, float x, float y, float z) {
    float across = x;
    float along = y;
    if (swapped) {
        across = y;
        along = x;
    }
    float height = LIFT_CELLS + z;
    int edge = cast(int)(height / LIFT_CELLS);
    SiteFrame up = world.game.world.graph.view.turnSite(site, Turn.pitchUp);
    SiteFrame level = world.game.world.graph.view.moveToLevel(forwarded(up, edge), 0);
    return walk.columnPosition(world, level, across, along, height - edge * LIFT_CELLS);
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
        world.claim(Topic.blocks, "Some canopy vertices with no island hold a small hut on its own floating plank deck, with nothing under the deck but air: a body set on the deck stands on it.", world.isOnGround() && onPlank, Measure.of("vertices looked at", at.looked));
    }
}

enum int EDGE_CELLS = 24;
enum int MID_SPAN = 11;
enum uint CROSSING_STEPS = 1200;
enum float LOOK_AHEAD_BLOCKS = 2;
enum float STILL_AHEAD = 1;
enum float FAR_ISLAND_REACH = 12;
enum float LEAST_CROSSING_BLOCKS = 3;

Maybe!Material underFeet(ref Script world) {
    return materialAt(world, world.game.world.graph.movedBy(world.game.characterState.position, gravityAt(world.game.world.graph, world.game.characterState.position).up.scaled(-BELOW_FEET * world.game.blockLength().value)));
}

int dipAt(int step) {
    double share = (step + 0.5) / EDGE_CELLS;
    return cast(int)(BRIDGE_SAG * 4 * share * (1 - share) + 0.5);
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
            world.claim(Topic.blocks, "A canopy bridge sags between two islands without rails, and a body walking along it from its first planks comes off on the island at the far end, not into the air.", started && isOffBridge(world, crossing.under, plank) && crossing.left < FAR_ISLAND_REACH, Measure.of("blocks from the first planks at the end", crossing.crossed), Measure.of("blocks from the far island's top at the end", crossing.left), Measure.of("stands on at the end", walk.nameOf(world,crossing.under)), Measure.of("standing at the start", cast(int) started));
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
        world.release(Key.up);
        if (world.isOnGround() && world.horizontalSpeed().value < walk.BLOCKED_SPEED) {
            world.hold(Key.up);
        }
        steps += 1;
        under = underFeet(world);
        float rise = (world.altitude().value - began) / block;
        highest = higherOf(highest, rise);
        lowest = lowerOf(lowest, rise);
    }
    world.release(Key.forward, Key.up);
    world.wait(walk.SETTLE_SECONDS);
    return BridgeWalk(world.game.sightingOfPlace(startedAt).distance.value / block, world.game.sightingOfPlace(goal).distance.value / block, underFeet(world), highest, lowest);
}

enum uint MOST_DECKS = 6;
enum int DECK_SEGMENTS = 3;
enum float BALCONY_RADIUS = 14;
enum uint BALCONY_ANGLES = 72;
enum float ON_DECK = 7;
enum float ISLAND_OUT = 24;
enum float ISLAND_TOP = 4;
enum float BRIDGE_SIGHT = 20;
enum float BRIDGE_PROBE_NEAR = 17;
enum float BRIDGE_PROBE_FAR = 20;
enum int LOWEST_BRIDGE_PLANK = -24;

Maybe!Position plankOut(ref Script world, SiteFrame site, Balcony at, float radius) {
    Maybe!Position plank;
    foreach (turn; -3 .. 4) {
        float angle = at.angle + turn * 0.02f;
        foreach_reverse (dz; LOWEST_BRIDGE_PLANK .. 13) {
            if (!plank.exists) {
                Position spot = towerSpot(world, site, radius * cosf(angle), radius * sinf(angle), at.z + dz + 0.5f);
                if (isPlankAt(world, spot)) {
                    plank = Maybe!Position.of(spot);
                }
            }
        }
    }
    return plank;
}

immutable int[3] ISLAND_PROBES = [11, 13, 15];

double groundClearance(ref Script world, Position at) {
    import client.hosting : PenFrame, clearanceBelow;
    import geometry.lorentz : Vec4;
    Position normal = world.game.world.graph.view.ensureNormalized(at);
    PenFrame pen = PenFrame(normal.local.as!double(), Vec4!double.init, world.game.world.graph.slotOf(normal.node).value);
    return clearanceBelow(world.game.world.graph.view, pen);
}
enum float GOAL_PAST_PLANK = 15;

uint grassPastBridge(ref Script world, SiteFrame site, Balcony at) {
    Maybe!Position near = plankOut(world, site, at, BRIDGE_PROBE_NEAR);
    Maybe!Position far = plankOut(world, site, at, BRIDGE_PROBE_FAR);
    uint grass = 0;
    if (near.exists && far.exists) {
        Maybe!(Vec3!float) way = world.game.world.graph.wayTo(near.value, far.value);
        if (way.exists) {
            float block = world.game.blockLength().value;
            Vec3!float unit = way.value.scaled(1 / magnitude(way.value));
            foreach (out_; ISLAND_PROBES) {
                Position along = world.game.world.graph.movedBy(far.value, unit.scaled(out_ * block));
                Vec3!float up = gravityAt(world.game.world.graph, along).up;
                foreach (dz; -6 .. 3) {
                    Maybe!Material held = materialAt(world, world.game.world.graph.movedBy(along, up.scaled(dz * block)));
                    if (held.exists && held.value == world.game.materialNamed("base:grass")) {
                        grass += 1;
                    }
                }
            }
        }
    }
    return grass;
}

float bridgeSlope(ref Script world, SiteFrame site, Balcony at) {
    Maybe!Position near = plankOut(world, site, at, BRIDGE_PROBE_NEAR);
    Maybe!Position far = plankOut(world, site, at, BRIDGE_PROBE_FAR);
    float slope = float.nan;
    if (near.exists && far.exists) {
        Maybe!(Vec3!float) way = world.game.world.graph.wayTo(near.value, far.value);
        if (way.exists) {
            slope = gravityAt(world.game.world.graph, near.value).up.dot(way.value.scaled(1 / magnitude(way.value)));
        }
    }
    return slope;
}


Position towerSpot(ref Script world, SiteFrame site, float x, float y, float z) {
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    int edge = cast(int) floorf(z / cells);
    SiteFrame up = world.game.world.graph.view.turnSite(site, Turn.pitchUp);
    SiteFrame level = world.game.world.graph.view.moveToLevel(forwarded(up, edge), 0);
    return walk.columnPosition(world, level, x, y, z - edge * cells);
}

struct Balcony {
    float z;
    float angle;
    uint decks;
}

Maybe!Balcony findBalcony(ref Script world, SiteFrame site) {
    Maybe!Balcony found;
    uint deck = 1;
    while (!found.exists && deck <= MOST_DECKS) {
        found = balconyOn(world, site, deck);
        deck += 1;
    }
    return found;
}

Maybe!Balcony balconyOn(ref Script world, SiteFrame site, uint deck) {
    float z = deck * DECK_SEGMENTS * edgeCells(world.game.world.graph.layout.dimension);
    Maybe!Balcony found;
    foreach (turn; 0 .. BALCONY_ANGLES) {
        float angle = turn * 2 * PI / BALCONY_ANGLES;
        foreach_reverse (dz; -4 .. 5) {
            if (!found.exists && isPlankAt(world, towerSpot(world, site, BALCONY_RADIUS * cosf(angle), BALCONY_RADIUS * sinf(angle), z + dz + 0.5f))) {
                found = Maybe!Balcony.of(Balcony(z + dz, angle, deck));
            }
        }
    }
    return found;
}

struct DeckHut {
    SiteFrame site;
    float z;
    uint trees;
}

Maybe!DeckHut findDeckHut(ref Script world) {
    import common.worldgen.horospheres : Horosphere, HorosphereStage;
    import plugins.arbor.arbor : ARBOR_TAG, DECK_HUT, HUT_WALLS, Hut;
    Hut hut = DECK_HUT;
    float cells = edgeCells(world.game.world.graph.layout.dimension);
    Material roof = world.game.materialNamed("base:red-sandstone");
    uint trees = 0;
    size_t index = 0;
    Maybe!DeckHut found;
    while (!found.exists && trees < MOST_TREES && index < world.game.world.graph.horospheres.horospheres.length) {
        Horosphere risen = world.game.world.graph.horospheres.horospheres.ptr[index];
        if (risen.stage != HorosphereStage.free && world.game.world.graph.horospheres.kinds.ptr[risen.kind].tag == ARBOR_TAG && decksSeen(world, risen.foot) > 0) {
            trees += 1;
            foreach (deck; 1 .. MOST_DECKS + 1) {
                float z = deck * DECK_SEGMENTS * cells;
                Maybe!Material over = materialAt(world, towerSpot(world, risen.foot, hut.x + 0.5f, hut.y + 0.5f, z + HUT_WALLS + 1.5f));
                if (!found.exists && over.exists && over.value == roof) {
                    found = Maybe!DeckHut.of(DeckHut(risen.foot, z, trees));
                }
            }
        }
        index += 1;
    }
    return found;
}

void enterDeckHut(ref Script world) {
    import plugins.arbor.arbor : DECK_HUT, HUT_WALLS, Hut;
    world.defaultWorld();
    walk.spawn(world);
    Maybe!DeckHut found = findDeckHut(world);
    world.check(found.exists, "no hut on the decks of the climbed trees looked at");
    if (!world.isFailed) {
        DeckHut at = found.value;
        Hut hut = DECK_HUT;
        int outX = hut.doorX + 2 * (hut.doorX - hut.x) / HUT_HALF_CELLS;
        int outY = hut.doorY + 2 * (hut.doorY - hut.y) / HUT_HALF_CELLS;
        world.game.placeAt(towerSpot(world, at.site, outX + 0.5f, outY + 0.5f, at.z + STAND_OVER), Length(0));
        world.wait(walk.SETTLE_SECONDS);
        bool started = world.isOnGround();
        Maybe!Material startedOn = underFeet(world);
        Position[2] path = [towerSpot(world, at.site, hut.doorX + 0.5f, hut.doorY + 0.5f, at.z + STAND_OVER), towerSpot(world, at.site, hut.x + 0.5f, hut.y + 0.5f, at.z + STAND_OVER)];
        size_t reached = climb.followPath(world, path[]);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material overhead = materialAt(world, towerSpot(world, at.site, hut.x + 0.5f, hut.y + 0.5f, at.z + HUT_WALLS + 1.5f));
        world.claim(Topic.blocks, "Some decks of a climbed tree carry a hut across the trunk from the stair: a body walks in at its door and stands under its roof.", started && reached == path.length && world.isOnGround() && overhead.exists && overhead.value == world.game.materialNamed("base:red-sandstone"), Measure.of("climbed trees looked at", at.trees), Measure.of("standing outside the door", cast(int) started), Measure.of("stands on outside the door", walk.nameOf(world,startedOn)), Measure.of("stops reached", reached), Measure.of("over the body", walk.nameOf(world,overhead)));
    }
}

enum int LOWEST_SHOWN_SPLIT = 3;
enum int HIGHEST_SHOWN_SPLIT = 8;
enum float SPLIT_SEEN_FROM = 11;
enum double SPLIT_PITCH = 30;

void splitView(ref Script view) {
    import plugins.arbor.arbor : ARBOR_TAG;
    import plugins.grounds.tree : Growth, isSplitAt;
    import common.worldgen.horospheres : Horosphere, HorosphereStage;
    view.defaultWorld();
    walk.spawn(view);
    double edge = edgeCells(view.game.world.graph.layout.dimension);
    Maybe!SiteFrame foot;
    int segment = 0;
    size_t index = 0;
    while (!foot.exists && index < view.game.world.graph.horospheres.horospheres.length) {
        Horosphere risen = view.game.world.graph.horospheres.horospheres.ptr[index];
        if (risen.stage != HorosphereStage.free && view.game.world.graph.horospheres.kinds.ptr[risen.kind].tag == ARBOR_TAG && decksSeen(view, risen.foot) > 0) {
            Growth growth = Growth(view.game.world.graph.view.ensureSiteHash(risen.foot, SitePart.vertex), 0);
            segment = LOWEST_SHOWN_SPLIT;
            while (segment <= HIGHEST_SHOWN_SPLIT && !isSplitAt(growth, segment, edge)) {
                segment += 1;
            }
            if (segment <= HIGHEST_SHOWN_SPLIT) {
                foot = Maybe!SiteFrame.of(risen.foot);
            }
        }
        index += 1;
    }
    view.check(foot.exists, "no stored climbed tree splits between segments %d and %d", LOWEST_SHOWN_SPLIT, HIGHEST_SHOWN_SPLIT);
    if (!view.isFailed) {
        float height = cast(float)((segment + 0.5) * edge);
        view.mode(MovementMode.noclip);
        view.game.placeAt(towerSpot(view, foot.value, SPLIT_SEEN_FROM, 0, height - SPLIT_SEEN_FROM / 2), Length(0));
        view.look(climb.waypointTo(view, towerSpot(view, foot.value, 0, 0, height)).yaw, degrees(SPLIT_PITCH));
        loadAround(view);
        view.step();
    }
}

enum float VINES_SEEN_FROM = 11;
enum float VINES_BELOW = 3;
enum double VINES_PITCH = 15;

void vinesView(ref Script view) {
    view.structure("arbor");
    walk.spawn(view);
    SiteFrame site = walk.ensureStart(view);
    float z = DECK_SEGMENTS * edgeCells(view.game.world.graph.layout.dimension) - VINES_BELOW;
    view.mode(MovementMode.noclip);
    view.game.placeAt(towerSpot(view, site, VINES_SEEN_FROM, 0, z), Length(0));
    view.look(climb.waypointTo(view, towerSpot(view, site, 0, 0, z)).yaw, degrees(VINES_PITCH));
    loadAround(view);
    view.step();
}

enum float SIDE_AWAY = 0.5f;
enum float SIDE_OUT = 18;
enum float SIDE_LOOK_AT = 22;
enum float SIDE_RISE = 4;

void balconySideView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    TreeSearch search = searchBalconies(view);
    view.check(search.balcony.exists, "no balcony bridge on %u climbed trees", search.trees);
    if (!view.isFailed) {
        Balcony at = search.balcony.value;
        float side = at.angle + SIDE_AWAY;
        view.mode(MovementMode.noclip);
        view.game.placeAt(towerSpot(view, search.site, SIDE_OUT * cosf(side), SIDE_OUT * sinf(side), at.z + SIDE_RISE), Length(0));
        view.look(climb.waypointTo(view, towerSpot(view, search.site, SIDE_LOOK_AT * cosf(at.angle), SIDE_LOOK_AT * sinf(at.angle), at.z)).yaw, degrees(25));
        loadAround(view);
        view.step();
    }
}

enum float LADDER_PAST_PLANK = 13;
enum float LADDER_REACH = 8;
enum int LADDER_MOST_DROP = 40;
enum float LADDER_UNDER_GRASS = 6;

enum float LADDER_SEEN_BELOW = 6;
enum float LADDER_SEEN_ASIDE = 8;

struct Ladder {
    Position vine;
    Vec3!float along;
}

Maybe!Ladder ladderPast(ref Script world, SiteFrame site, Balcony at) {
    Maybe!Position nearPlank = plankOut(world, site, at, BRIDGE_PROBE_NEAR);
    Maybe!Position farPlank = plankOut(world, site, at, BRIDGE_PROBE_FAR);
    Maybe!Ladder ladder;
    if (nearPlank.exists && farPlank.exists) {
        Maybe!(Vec3!float) chord = world.game.world.graph.wayTo(nearPlank.value, farPlank.value);
        if (chord.exists) {
            float block = world.game.blockLength().value;
            Vec3!float unit = chord.value.scaled(1 / magnitude(chord.value));
            Position past = world.game.world.graph.movedBy(farPlank.value, unit.scaled(LADDER_PAST_PLANK * block));
            Maybe!Position under = underGrass(world, world.game.world.graph.view.ensureNormalized(past));
            if (under.exists) {
                world.game.generateWithin(under.value, Length(LADDER_REACH * block));
                Maybe!Position vine = nearestBlock(world.game.world.graph, under.value, world.game.materialNamed("base:hangvine"), Length(LADDER_REACH * block));
                if (vine.exists) {
                    ladder = Maybe!Ladder.of(Ladder(vine.value, unit));
                }
            }
        }
    }
    return ladder;
}

Maybe!Position underGrass(ref Script world, Position from) {
    float block = world.game.blockLength().value;
    Material grass = world.game.materialNamed("base:grass");
    Position spot = from;
    Maybe!Position under;
    int drop = 0;
    while (!under.exists && drop < LADDER_MOST_DROP) {
        Maybe!Material held = materialAt(world, spot);
        Vec3!float up = gravityAt(world.game.world.graph, spot).up;
        spot = world.game.world.graph.view.ensureNormalized(world.game.world.graph.movedBy(spot, up.scaled(-block)));
        if (held.exists && held.value == grass) {
            under = Maybe!Position.of(world.game.world.graph.movedBy(spot, up.scaled(-LADDER_UNDER_GRASS * block)));
        }
        drop += 1;
    }
    return under;
}

Maybe!Ladder findLadder(ref Script world) {
    import common.worldgen.horospheres : Horosphere, HorosphereStage;
    import plugins.grounds.tree : Growth;
    import plugins.arbor.arbor : ARBOR_TAG, isBalconyAt, isLadderAt;
    Maybe!Ladder found;
    uint tried = 0;
    size_t index = 0;
    while (!found.exists && tried < MOST_TREES && index < world.game.world.graph.horospheres.horospheres.length) {
        Horosphere risen = world.game.world.graph.horospheres.horospheres.ptr[index];
        if (risen.stage != HorosphereStage.free && world.game.world.graph.horospheres.kinds.ptr[risen.kind].tag == ARBOR_TAG) {
            Growth growth = Growth(world.game.world.graph.view.ensureSiteHash(risen.foot, SitePart.vertex), 0);
            foreach (deck; 1 .. MOST_DECKS + 1) {
                if (!found.exists && tried < MOST_TREES && isBalconyAt(growth, deck * DECK_SEGMENTS) && isLadderAt(growth, deck * DECK_SEGMENTS)) {
                    tried += 1;
                    Maybe!Balcony balcony = balconyOn(world, risen.foot, deck);
                    if (balcony.exists) {
                        found = ladderPast(world, risen.foot, balcony.value);
                    }
                }
            }
        }
        index += 1;
    }
    return found;
}

void ladderView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    Maybe!Ladder found = findLadder(view);
    view.check(found.exists, "no ladder hangs under the first %u balconies whose roll gives one", MOST_TREES);
    if (!view.isFailed) {
        float block = view.game.blockLength().value;
        Vec3!float unit = found.value.along;
        Vec3!float up = gravityAt(view.game.world.graph, found.value.vine).up;
        Position axis = view.game.world.graph.movedBy(found.value.vine, up.scaled(-LADDER_SEEN_BELOW * block));
        Vec3!float aside = Vec3!float(unit.y * up.z - unit.z * up.y, unit.z * up.x - unit.x * up.z, unit.x * up.y - unit.y * up.x);
        view.mode(MovementMode.noclip);
        view.game.placeAt(view.game.world.graph.movedBy(axis, aside.scaled(LADDER_SEEN_ASIDE * block / magnitude(aside))), Length(0));
        view.look(climb.waypointTo(view, axis).yaw, degrees(0));
        loadAround(view);
        view.step();
    }
}

enum double LADDER_CLIMB_SECONDS = 0.5;
enum float LEAST_LADDER_RISE = 1.5f;

void climbLadder(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Maybe!Ladder found = findLadder(world);
    world.check(found.exists, "no ladder hangs under the first %u balconies whose roll gives one", MOST_TREES);
    if (!world.isFailed) {
        float block = world.game.blockLength().value;
        world.game.placeAt(found.value.vine, Length(0));
        float from = world.altitude().value;
        world.press(LADDER_CLIMB_SECONDS, Key.up);
        float rose = (world.altitude().value - from) / block;
        world.wait(walk.SETTLE_SECONDS);
        world.claim(Topic.structures, "Some balcony islands of the climbed trees hang a vine to the ground: a body on it climbs it and stays on it when it lets go of every key.", rose > LEAST_LADDER_RISE && climb.isHolding(world), Measure.of("blocks climbed in half a second", rose), Measure.of("still holding", cast(uint) climb.isHolding(world)));
    }
}

void balconyStandView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    TreeSearch search = searchBalconies(view);
    view.check(search.balcony.exists, "no balcony bridge on %u climbed trees", search.trees);
    if (!view.isFailed) {
        Balcony at = search.balcony.value;
        float x = cosf(at.angle);
        float y = sinf(at.angle);
        view.game.placeAt(towerSpot(view, search.site, BALCONY_RADIUS * x, BALCONY_RADIUS * y, at.z + STAND_OVER), Length(0));
        view.wait(walk.SETTLE_SECONDS);
        Maybe!Position ahead = plankOut(view, search.site, at, BRIDGE_PROBE_FAR);
        if (ahead.exists) {
            view.look(climb.waypointTo(view, ahead.value).yaw, degrees(10));
        }
        loadAround(view);
        view.step();
    }
}

void balconyView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    TreeSearch search = searchBalconies(view);
    view.check(search.balcony.exists, "no balcony bridge on %u climbed trees", search.trees);
    if (!view.isFailed) {
        Balcony at = search.balcony.value;
        float x = cosf(at.angle);
        float y = sinf(at.angle);
        view.mode(MovementMode.noclip);
        view.game.placeAt(towerSpot(view, search.site, BALCONY_RADIUS * x, BALCONY_RADIUS * y, at.z + HUT_EYE), Length(0));
        view.look(climb.waypointTo(view, towerSpot(view, search.site, BRIDGE_SIGHT * x, BRIDGE_SIGHT * y, at.z + HUT_EYE)).yaw, degrees(15));
        loadAround(view);
        view.step();
    }
}

enum int HUT_HALF_CELLS = 2;
enum int HUT_SEEN_FROM = 5;
enum float HUT_EYE = 3;

void hutView(ref Script view) {
    import plugins.arbor.arbor : DECK_HUT, Hut;
    view.defaultWorld();
    walk.spawn(view);
    Maybe!DeckHut found = findDeckHut(view);
    view.check(found.exists, "no hut on the decks of the climbed trees looked at");
    if (!view.isFailed) {
        DeckHut at = found.value;
        Hut hut = DECK_HUT;
        int fromX = hut.doorX + HUT_SEEN_FROM * (hut.doorX - hut.x) / HUT_HALF_CELLS;
        int fromY = hut.doorY + HUT_SEEN_FROM * (hut.doorY - hut.y) / HUT_HALF_CELLS;
        view.mode(MovementMode.noclip);
        view.game.placeAt(towerSpot(view, at.site, fromX + 0.5f, fromY + 0.5f, at.z + HUT_EYE), Length(0));
        view.look(climb.waypointTo(view, towerSpot(view, at.site, hut.x + 0.5f, hut.y + 0.5f, at.z + HUT_EYE)).yaw, degrees(-10));
        loadAround(view);
        view.step();
    }
}

enum float VINE_RADIUS = 9;
enum uint VINE_ANGLES = 96;

void deckVines(ref Script world) {
    world.structure("arbor");
    walk.spawn(world);
    SiteFrame site = walk.ensureStart(world);
    float z = DECK_SEGMENTS * edgeCells(world.game.world.graph.layout.dimension);
    Material leaves = world.game.materialNamed("base:willow-leaves");
    uint hanging = 0;
    foreach (turn; 0 .. VINE_ANGLES) {
        float angle = turn * 2 * PI / VINE_ANGLES;
        Maybe!Material under = materialAt(world, towerSpot(world, site, VINE_RADIUS * cosf(angle), VINE_RADIUS * sinf(angle), z - 0.5f));
        if (under.exists && under.value == leaves) {
            hanging += 1;
        }
    }
    world.claim(Topic.blocks, "Vines hang from the outer rim of a climbed tree's deck.", decksSeen(world, site) > 0 && hanging > 0, Measure.of("decks", decksSeen(world, site)), Measure.of("directions round the first deck's rim with a vine under it", hanging), Measure.of("directions looked", VINE_ANGLES));
}

uint decksSeen(ref Script world, SiteFrame site) {
    float cells = edgeCells(world.game.world.graph.layout.dimension);
    uint seen = 0;
    foreach (deck; 1 .. MOST_DECKS + 1) {
        if (isPlankAt(world, towerSpot(world, site, 0, ON_DECK, deck * DECK_SEGMENTS * cells + 0.5f))) {
            seen += 1;
        }
    }
    return seen;
}

enum uint CENSUS_SEGMENTS = 12;
enum double CENSUS_SIGMAS = 3;

bool isNearOdds(uint hits, uint tries, double odds) {
    double share = hits / cast(double) tries;
    double spread = CENSUS_SIGMAS * sqrt(odds * (1 - odds) / tries);
    return share > odds - spread && share < odds + spread;
}

void treeCensus(ref Script world) {
    import plugins.grounds.tree : END_ODDS, Growth, SPLIT_ODDS, THIRD_ODDS, hasThirdTrunk, isEnding, isGrownAt, isSplitAt;
    import plugins.turtle.turtle : mixed;
    world.defaultWorld();
    walk.spawn(world);
    double edge = edgeCells(world.game.world.graph.layout.dimension);
    Corners corners = Corners.from(world.game.world.graph.view, rootSite(world.game.world.graph.anchorSlot));
    uint trees = 0;
    uint ending = 0;
    uint segments = 0;
    uint splits = 0;
    uint thirds = 0;
    uint split = 0;
    while (trees < COUNTED_VERTICES && corners.hasNext()) {
        SiteFrame corner = corners.ensureNext(world.game.world.graph.view);
        Growth growth = Growth(world.game.world.graph.view.ensureSiteHash(corner, SitePart.vertex), 0);
        trees += 1;
        if (isEnding(growth)) {
            ending += 1;
        }
        uint here = 0;
        foreach (index; 1 .. CENSUS_SEGMENTS + 1) {
            if (isGrownAt(growth, index, edge) && !(isEnding(growth) && !isGrownAt(growth, index + 1, edge))) {
                segments += 1;
                if (isSplitAt(growth, index, edge)) {
                    splits += 1;
                    here += 1;
                    if (hasThirdTrunk(mixed(growth.tree, index))) {
                        thirds += 1;
                    }
                }
            }
        }
        if (here > 0) {
            split += 1;
        }
    }
    corners.release();
    world.claim(Topic.structures, "Over the ground vertices a tree may stand on, about half the trees end and the rest go on; a segment below a tree's end splits rarely, about one in eight, and about three splits in ten put out two trunks besides the main one, the rest one.", isNearOdds(ending, trees, END_ODDS) && isNearOdds(splits, segments, SPLIT_ODDS) && isNearOdds(thirds, splits, THIRD_ODDS), Measure.of("trees", trees), Measure.of("ending", ending), Measure.of("segments below an end", segments), Measure.of("splits", splits), Measure.of("splits into three", thirds), Measure.of("trees with a split in their first 12 segments", split));
}

enum uint MOST_TREES = 12;

struct TreeSearch {
    SiteFrame site;
    Maybe!Balcony balcony;
    uint trees;
    uint decks;
    size_t next;
}

TreeSearch searchBalconies(ref Script world) {
    TreeSearch search;
    nextBalcony(world, search);
    return search;
}

void nextBalcony(ref Script world, ref TreeSearch search) {
    import plugins.arbor.arbor : ARBOR_TAG;
    import common.worldgen.horospheres : Horosphere;
    import common.worldgen.horospheres : HorosphereStage;
    search.balcony = Maybe!Balcony.init;
    while (!search.balcony.exists && search.trees < MOST_TREES && search.next < world.game.world.graph.horospheres.horospheres.length) {
        Horosphere risen = world.game.world.graph.horospheres.horospheres.ptr[search.next];
        if (risen.stage != HorosphereStage.free && world.game.world.graph.horospheres.kinds.ptr[risen.kind].tag == ARBOR_TAG) {
            uint decks = decksSeen(world, risen.foot);
            if (decks > 0) {
                search.trees += 1;
                search.decks += decks;
                search.site = risen.foot;
                search.balcony = findBalcony(world, risen.foot);
            }
        }
        search.next += 1;
    }
}

void crossBalcony(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    TreeSearch search = searchBalconies(world);
    world.check(search.balcony.exists, "no balcony bridge on %u climbed trees with %u decks among them", search.trees, search.decks);
    if (!world.isFailed) {
        SiteFrame site = search.site;
        Balcony at = search.balcony.value;
        float x = cosf(at.angle);
        float y = sinf(at.angle);
        world.game.placeAt(towerSpot(world, site, BALCONY_RADIUS * x, BALCONY_RADIUS * y, at.z + STAND_OVER), Length(0));
        world.wait(walk.SETTLE_SECONDS);
        Position plankStart = towerSpot(world, site, BALCONY_RADIUS * x, BALCONY_RADIUS * y, at.z + STAND_OVER);
        Position along = towerSpot(world, site, BRIDGE_SIGHT * x, BRIDGE_SIGHT * y, at.z + STAND_OVER);
        Maybe!(Vec3!float) way = world.game.world.graph.wayTo(plankStart, along);
        world.check(way.exists, "no way along the balcony bridge from its first plank");
        if (!world.isFailed) {
            crossFrom(world, site, at, plankStart, way.value);
        }
    }
}

void crossFrom(ref Script world, SiteFrame site, Balcony at, Position plankStart, Vec3!float way) {
    bool started = world.isOnGround();
    Material plank = world.game.materialNamed("base:wood-planks");
    Position goal = world.game.world.graph.movedBy(plankStart, way.scaled((ISLAND_OUT - BALCONY_RADIUS) * world.game.blockLength().value / magnitude(way)));
    float slope = bridgeSlope(world, site, at);
    uint grassAhead = grassPastBridge(world, site, at);
    Maybe!Position nearPlank = plankOut(world, site, at, BRIDGE_PROBE_NEAR);
    Maybe!Position farPlank = plankOut(world, site, at, BRIDGE_PROBE_FAR);
    double clearance = double.nan;
    if (nearPlank.exists && farPlank.exists) {
        Maybe!(Vec3!float) chord = world.game.world.graph.wayTo(nearPlank.value, farPlank.value);
        if (chord.exists) {
            goal = world.game.world.graph.movedBy(farPlank.value, chord.value.scaled(GOAL_PAST_PLANK * world.game.blockLength().value / magnitude(chord.value)));
        }
        clearance = groundClearance(world, goal);
    }
    BridgeWalk crossing = walkBridgeTo(world, goal, plank);
    Maybe!Material below = walk.lookBelow(world);
    bool onGrass = below.exists && below.value == world.game.materialNamed("base:grass");
    world.claim(Topic.blocks, "Some decks of a climbed tree have a balcony: a plank bridge leaves the deck, and a body walking out along it from its first planks comes off onto the grass of a small floating island.", started && world.isOnGround() && onGrass, Measure.of("bridge's rise along it against the local up, 17 to 20 out", slope), Measure.of("cells from the island to the ground below it", clearance), Measure.of("grass cells 11 to 15 blocks past the plank 20 out", grassAhead), Measure.of("highest over the start", crossing.highest), Measure.of("lowest under the start", crossing.lowest), Measure.of("first block below at the end", walk.nameOf(world,below)), Measure.of("standing at the end", cast(int) world.isOnGround()), Measure.of("blocks walked", crossing.crossed), Measure.of("blocks from the trunk's axis at the end", world.game.sightingOfPlace(towerSpot(world, site, 0, 0, at.z + STAND_OVER)).distance.value / world.game.blockLength().value), Measure.of("standing at the start", cast(int) started));
}

enum float ONWARD_NEAR = 9;
enum float ONWARD_FURTHER = 4;
enum int ONWARD_LOWEST = -10;
enum int ONWARD_HIGHEST = 6;
enum uint ONWARD_ANGLES = 28;
enum float ONWARD_WIDEST = 135;

struct Onward {
    Position near;
    Position far;
}

Maybe!Position plankRound(ref Script world, Position middle, Vec3!float unit, Vec3!float side, Vec3!float up, float sign, float radius) {
    float block = world.game.blockLength().value;
    Maybe!Position plank;
    foreach (step; 1 .. ONWARD_ANGLES + 1) {
        float t = sign * step * ONWARD_WIDEST / ONWARD_ANGLES * PI / 180;
        Vec3!float way = Vec3!float(unit.x * cosf(t) + side.x * sinf(t), unit.y * cosf(t) + side.y * sinf(t), unit.z * cosf(t) + side.z * sinf(t));
        Position along = world.game.world.graph.movedBy(middle, way.scaled(radius * block));
        foreach_reverse (dz; ONWARD_LOWEST .. ONWARD_HIGHEST) {
            Position spot = world.game.world.graph.movedBy(along, up.scaled((dz + 0.5f) * block));
            if (!plank.exists && isPlankAt(world, spot)) {
                plank = Maybe!Position.of(spot);
            }
        }
    }
    return plank;
}

Maybe!Onward onwardPlanks(ref Script world, Position middle, Vec3!float unit) {
    Vec3!float up = gravityAt(world.game.world.graph, middle).up;
    Vec3!float side = Vec3!float(up.y * unit.z - up.z * unit.y, up.z * unit.x - up.x * unit.z, up.x * unit.y - up.y * unit.x);
    side = side.scaled(1 / magnitude(side));
    float block = world.game.blockLength().value;
    Maybe!Onward onward;
    foreach (sign; [-1.0f, 1.0f]) {
        Maybe!Position near = plankRound(world, middle, unit, side, up, sign, ONWARD_NEAR);
        if (!onward.exists && near.exists) {
            Maybe!(Vec3!float) out_ = world.game.world.graph.wayTo(middle, near.value);
            Position probe = world.game.world.graph.movedBy(near.value, out_.value.scaled(ONWARD_FURTHER * block / magnitude(out_.value)));
            world.game.generateWithin(probe, Length(ONWARD_FURTHER * block));
            Maybe!Position far = nearestBlock(world.game.world.graph, probe, world.game.materialNamed("base:wood-planks"), Length(ONWARD_FURTHER * block));
            if (far.exists) {
                onward = Maybe!Onward.of(Onward(near.value, far.value));
            }
        }
    }
    return onward;
}

Maybe!Onward onwardFrom(ref Script world, SiteFrame site, Balcony at) {
    Maybe!Position nearPlank = plankOut(world, site, at, BRIDGE_PROBE_NEAR);
    Maybe!Position farPlank = plankOut(world, site, at, BRIDGE_PROBE_FAR);
    if (nearPlank.exists && farPlank.exists) {
        Maybe!(Vec3!float) chord = world.game.world.graph.wayTo(nearPlank.value, farPlank.value);
        Vec3!float unit = chord.value.scaled(1 / magnitude(chord.value));
        Position middle = world.game.world.graph.movedBy(farPlank.value, unit.scaled((ISLAND_OUT - BRIDGE_PROBE_FAR) * world.game.blockLength().value));
        return onwardPlanks(world, middle, unit);
    } else {
        return Maybe!Onward.init;
    }
}

Maybe!Onward findOnward(ref Script world) {
    TreeSearch search = searchBalconies(world);
    Maybe!Onward onward;
    while (!onward.exists && search.balcony.exists) {
        onward = onwardFrom(world, search.site, search.balcony.value);
        nextBalcony(world, search);
    }
    world.check(onward.exists, "no onward bridge's planks found past the balconies of %u climbed trees", search.trees);
    return onward;
}

void standOnOnward(ref Script world, Onward planks) {
    world.game.placeAt(world.game.world.graph.movedBy(planks.near, gravityAt(world.game.world.graph, planks.near).up.scaled(STAND_OVER * world.game.blockLength().value)), Length(0));
    world.wait(walk.SETTLE_SECONDS);
}

void onwardView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    Maybe!Onward onward = findOnward(view);
    if (!view.isFailed) {
        standOnOnward(view, onward.value);
        view.look(climb.waypointTo(view, onward.value.far).yaw, degrees(-10));
        loadAround(view);
        view.step();
    }
}

Maybe!Position farIslandTop(ref Script world, SiteFrame site) {
    import common.worldgen.horospheres : ensureNeighbors;
    Maybe!Position found;
    float nearest = float.infinity;
    foreach (neighbor; world.game.world.graph.view.ensureNeighbors(site)) {
        SiteFrame level = world.game.world.graph.view.moveToLevel(neighbor, 0);
        int top = highestOn(world, level);
        if (top >= LOWEST_CELL) {
            Position over = quarterSpot(world, level, false, 0.5f, 0.5f, top - LIFT_CELLS + STAND_OVER);
            float away = world.game.sightingOfPlace(over).distance.value;
            if (away < nearest) {
                nearest = away;
                found = Maybe!Position.of(over);
            }
        }
    }
    return found;
}

enum float OVER_BRIDGE = 12;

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

enum double BRIDGE_VIEW_PITCH = 35;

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
    SiteFrame[SAMPLED_VERTICES * 3] sites;
    sites[0] = walk.ensureStart(world);
    size_t count = 1;
    size_t next = 0;
    ulong[SAMPLED_VERTICES * 3] seen;
    uint vertices = 0;
    Maybe!Holding found;
    while (!found.exists && vertices < SAMPLED_VERTICES * 3 && next < count) {
        SiteFrame site = world.game.world.graph.view.moveToLevel(sites[next], 0);
        ulong vertex = world.game.world.graph.view.ensureSiteHash(site, SitePart.vertex);
        if (!isAmong(seen[0 .. vertices], vertex)) {
            seen[vertices] = vertex;
            vertices += 1;
            Maybe!bool swapped = holds(world, site);
            if (swapped.exists) {
                found = Maybe!Holding.of(Holding(site, swapped.value, vertices));
            }
        }
        next += 1;
        if (count + 3 <= sites.length) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = world.game.world.graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = world.game.world.graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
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
        world.claim(Topic.blocks, "Some canopy islands hold a hut on the roof of a hut: a body walks the outside stair one block a tread from the turf onto the deck between them, rising a storey.", reached == path.length && world.isOnGround() && rose > DECK_CELL - STAND_OVER, Measure.of("vertices looked at", vertices), Measure.of("stops reached", reached), Measure.of("blocks risen", rose));
    }
}

bool isAmong(const(ulong)[] seen, ulong vertex) {
    size_t index = 0;
    while (index < seen.length && seen[index] != vertex) {
        index += 1;
    }
    return index < seen.length;
}

void islandShare(ref Script world) {
    world.structure("canopy");
    walk.spawn(world);
    SiteFrame[SAMPLED_VERTICES * 3] sites;
    sites[0] = walk.ensureStart(world);
    size_t count = 1;
    size_t next = 0;
    uint islands = 0;
    uint vertices = 0;
    int lowestTop = HIGHEST_CELL;
    int highestTop = LOWEST_CELL;
    ulong[SAMPLED_VERTICES * 3] seen;
    while (vertices < SAMPLED_VERTICES && next < count) {
        SiteFrame site = world.game.world.graph.view.moveToLevel(sites[next], 0);
        ulong vertex = world.game.world.graph.view.ensureSiteHash(site, SitePart.vertex);
        if (next > 0 && !isAmong(seen[0 .. vertices], vertex)) {
            seen[vertices] = vertex;
            vertices += 1;
            int top = highestOn(world, site);
            if (top >= LIFT_CELLS - ISLAND_DEPTH) {
                islands += 1;
                lowestTop = lowerOf(lowestTop, top);
                highestTop = higherOf(highestTop, top);
            }
        }
        next += 1;
        if (count + 3 <= sites.length) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = world.game.world.graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = world.game.world.graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    double share = islands / cast(double) vertices;
    world.claim(Topic.blocks, "Over a sample of canopy vertices about a third hold an island, and their tops stand at different heights.", share > ISLAND_ODDS - ODDS_SLACK && share < ISLAND_ODDS + ODDS_SLACK && highestTop > lowestTop, Measure.of("vertices", vertices), Measure.of("islands", islands), Measure.of("lowest top cell", lowestTop), Measure.of("highest top cell", highestTop));
}

enum string CANOPY_SIGHT = "the canopy";
enum float CANOPY_LEAST_EDGES = 1;
enum float PULL_ALONG = 0.99f;
enum double LOOK_BACK = 180;

void startAtCanopy(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    uint index = 0;
    while (index < sightCount(world.game.world.graph) && sightAt(world.game.world.graph, index).title != CANOPY_SIGHT) {
        index += 1;
    }
    world.check(index < sightCount(world.game.world.graph), "Worlds declares no place called %s", CANOPY_SIGHT.ptr);
    if (!world.isFailed) {
        startAtSight(world.game, index);
    }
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
        Grounds grounds = world.game.world.graph.groundsIn(world.game.world.graph.slotOf(at.node).value);
        uint found = 0;
        while (found < grounds.count && world.game.world.graph.horospheres.tagOf(grounds.items[found].horosphere) != CANOPY_TAG) {
            found += 1;
        }
        world.check(found < grounds.count, "the body arrived away from the canopy");
        if (!world.isFailed) {
            float over = grounds.items[found].surface.distanceTo(at.local * Point!float.origin()) / edge;
            float along = gravityAt(world.game.world.graph, at).up.dot(grounds.items[found].surface.upAt(at.local));
            float overRoot = world.game.world.graph.view.ensurePlaneHeight(ROOT, at) / edge;
            world.claim(Topic.structures, "Worlds holds the canopy as a risen ground facing back toward the first: arriving there, the body stands on an island more than an edge over the canopy's plane, pulled along the canopy's up.", world.isOnGround() && over > CANOPY_LEAST_EDGES && along > PULL_ALONG, Measure.of("edges over the canopy plane", over), Measure.of("pull along the canopy's up", along), Measure.of("edges over the first ground's plane", overRoot));
        }
    }
}

enum size_t LEAST_CLIMB_STOPS = 20;

enum uint COUNTED_VERTICES = 600;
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
        Position at = world.game.characterState.position;
        Grounds grounds = world.game.world.graph.groundsIn(world.game.world.graph.slotOf(at.node).value);
        uint found = 0;
        while (found < grounds.count && world.game.world.graph.horospheres.tagOf(grounds.items[found].horosphere) != CANOPY_TAG) {
            found += 1;
        }
        world.check(found < grounds.count, "the body arrived away from the canopy");
        if (!world.isFailed) {
            HorosphereId canopyGround = grounds.items[found].horosphere;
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
        Position at = view.game.characterState.position;
        Grounds grounds = view.game.world.graph.groundsIn(view.game.world.graph.slotOf(at.node).value);
        uint found = 0;
        while (found < grounds.count && view.game.world.graph.horospheres.tagOf(grounds.items[found].horosphere) != CANOPY_TAG) {
            found += 1;
        }
        view.check(found < grounds.count, "the body arrived away from the canopy");
        if (!view.isFailed) {
            HorosphereId canopyGround = grounds.items[found].horosphere;
            Corners corners = Corners.from(view.game.world.graph.view, view.game.world.graph.horospheres.horosphere(canopyGround).foot);
            Maybe!SiteFrame riser;
            uint looked = 0;
            while (!riser.exists && looked < COUNTED_VERTICES && corners.hasNext()) {
                SiteFrame corner = corners.ensureNext(view.game.world.graph.view);
                looked += 1;
                if (view.game.world.graph.view.ensureRisingTag(siteOf(corner), canopyGround).exists) {
                    riser = Maybe!SiteFrame.of(corner);
                }
            }
            corners.release();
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
    world.release(Key.forward, Key.up);
    world.wait(walk.SETTLE_SECONDS);
}

Maybe!uint canopyGroundAt(ref Script world, ref const Grounds grounds) {
    uint found = 0;
    while (found < grounds.count && world.game.world.graph.horospheres.tagOf(grounds.items[found].horosphere) != CANOPY_TAG) {
        found += 1;
    }
    if (found < grounds.count) {
        return Maybe!uint.of(found);
    } else {
        return Maybe!uint.init;
    }
}

void claimOnCanopy(ref Script world, string law, Measure walked, Measure began) {
    Position at = world.game.characterState.position;
    Grounds grounds = world.game.world.graph.groundsIn(world.game.world.graph.slotOf(at.node).value);
    Maybe!uint found = canopyGroundAt(world, grounds);
    world.check(found.exists, "the walk in Worlds ended away from the canopy");
    if (!world.isFailed) {
        float over = grounds.items[found.value].surface.distanceTo(at.local * Point!float.origin()) / world.game.world.graph.view.edgeOf();
        float along = gravityAt(world.game.world.graph, at).up.dot(grounds.items[found.value].surface.upAt(at.local));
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
    uint index = 0;
    while (index < sightCount(world.game.world.graph) && sightAt(world.game.world.graph, index).title != CANOPY_SIGHT) {
        index += 1;
    }
    world.check(index < sightCount(world.game.world.graph) && world.game.world.graph.structures.blueprint.route.length > 0, "Worlds has no canopy or no route stops");
    if (!world.isFailed) {
        startAtSight(world.game, index);
        Run run = canopyRun(world);
        Position door = stopPosition(world, world.game.world.graph.structures.blueprint.route.ptr[run.first]);
        world.game.placeAt(start, Length(0));
        world.wait(walk.SETTLE_SECONDS);
        uint steps = 0;
        world.hold(Key.forward);
        RouteWaypoint toward = climb.waypointTo(world, door);
        while (!world.isFailed && steps < MOST_WALK_STEPS && toward.horizontal.value > AT_DOOR) {
            world.look(toward.yaw, degrees(0));
            world.release(Key.up);
            if (world.isOnGround() && world.horizontalSpeed().value < walk.BLOCKED_SPEED) {
                world.hold(Key.up);
            }
            world.step();
            steps += 1;
            toward = climb.waypointTo(world, door);
        }
        world.release(Key.forward, Key.up);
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
        Grounds grounds = world.game.world.graph.groundsIn(world.game.world.graph.slotOf(at.node).value);
        uint found = 0;
        while (found < grounds.count && world.game.world.graph.horospheres.tagOf(grounds.items[found].horosphere) != CANOPY_TAG) {
            found += 1;
        }
        world.check(found < grounds.count, "the connector ended away from the canopy");
        if (!world.isFailed) {
            float over = grounds.items[found].surface.distanceTo(at.local * Point!float.origin()) / world.game.world.graph.view.edgeOf();
            float along = gravityAt(world.game.world.graph, at).up.dot(grounds.items[found].surface.upAt(at.local));
            world.claim(Topic.structures, "A connector climbs from the first ground to the canopy: a body walks its stair from the lower door and out of the upper door onto the canopy's first island, standing over the canopy's plane and pulled along its up.", world.isOnGround() && reached >= LEAST_CLIMB_STOPS && over > CANOPY_LEAST_EDGES && along > PULL_ALONG, Measure.of("stops reached", reached), Measure.of("edges over the canopy plane", over), Measure.of("pull along the canopy's up", along));
        }
    }
}

enum float RISER_REACH_EDGES = 4;

void climbFromCanopy(ref Script world) {
    import plugins.grounds.grounds : WILD_TAG;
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
        Grounds grounds = world.game.world.graph.groundsIn(world.game.world.graph.slotOf(at.node).value);
        uint found = 0;
        while (found < grounds.count && world.game.world.graph.horospheres.tagOf(grounds.items[found].horosphere) != WILD_TAG) {
            found += 1;
        }
        world.check(found < grounds.count, "the connector ended away from the riser");
        if (!world.isFailed) {
            float over = grounds.items[found].surface.distanceTo(at.local * Point!float.origin()) / world.game.world.graph.view.edgeOf();
            float along = gravityAt(world.game.world.graph, at).up.dot(grounds.items[found].surface.upAt(at.local));
            world.claim(Topic.structures, "A ground that rises from the canopy is reached by a connector from the mesa island under its foot: a body walks its stair from the canopy up onto the risen ground, standing over that ground's plane and pulled along its up.", world.isOnGround() && reached >= LEAST_CLIMB_STOPS && over > 0 && along > PULL_ALONG && foot.exists && foot.value != Material.none, Measure.of("stands on at the lower door", walk.nameOf(world,foot)), Measure.of("stops reached", reached), Measure.of("edges over the risen ground's plane", over), Measure.of("pull along its up", along));
        }
    }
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
    world.claim(Topic.blocks, "The canopy's first island floats over its root vertex an edge above the ground plane, with nothing under it, and the body stands on it.", top >= LIFT_CELLS && solid < top - LIFT_CELLS + ISLAND_DEPTH && world.isOnGround(), Measure.of("solid cells on the root line", solid), Measure.of("highest solid cell", top), Measure.of("body altitude", world.altitude().value));
}
