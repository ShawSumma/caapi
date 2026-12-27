module app.scripts.climbedtrees;

import core.stdc.math : cosf, sinf, sqrt;
import app.script : Script, degrees, materialNamed;
import app.scripts.canopy : STAND_OVER, loadAround, materialAt, towerSpot, underFeet;
import app.scripts.claims : Measure, Topic, claim;
import climb = app.scripts.climb;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import base.numbers : PI, higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, dot, magnitude, minus, plus, scaled;
import client.hosting : PenFrame, clearanceBelow;
import client.sights : Corners, nearestBlock;
import common.character.controller : MovementMode, movedBy, wayTo;
import common.position : Position;
import common.worldgen.gravity : gravityAt;
import common.worldgen.horospheres : Horosphere, HorosphereStage;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash, rootSite;
import contract.material : Material;
import contract.site : SitePart;
import contract.trees : GreatTree;
import geometry.lorentz : Vec4;
import plugins.arbor.arbor : ARBOR_TAG, DECK_HUT, HUT_WALLS, Hut, isBalconyAt, isLadderAt;
import plugins.game.beacons : sightingOfPosition;
import plugins.game.keys : Key;
import plugins.tree.tree : Growth, THIRD_ODDS, hasThirdTrunk, isEnding, isGrownAt, isSplitAt;
import plugins.turtle.turtle : mixed;

enum uint COUNTED_VERTICES = 600;
enum uint BRIDGE_STEPS = 1200;
enum uint STEPS_ON_ISLAND = 12;
enum float LOOK_AHEAD_BLOCKS = 2;
enum float STILL_AHEAD = 1;
enum float LEAST_CROSSING_BLOCKS = 3;

bool isPlankAt(ref Script world, Position at) {
    return walk.isMaterial(world, materialAt(world, at), "base:wood-planks");
}

struct BridgeWalk {
    float crossed;
    float left;
    Maybe!Material under;
    float highest;
    float lowest;
}

bool isOnIsland(ref Script world, Maybe!Material under) {
    return world.isOnGround() && walk.isMaterial(world, under, "base:grass");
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
    uint onGrass = 0;
    world.hold(Key.forward);
    while (steps < BRIDGE_STEPS && !((world.traveled().value - setOff) / block > LEAST_CROSSING_BLOCKS && onGrass >= STEPS_ON_ISLAND)) {
        Position body = world.game.characterState.position;
        Position aim = goal;
        Maybe!(Vec3!float) way = world.game.world.graph.wayTo(body, goal);
        if (way.exists && onGrass == 0) {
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
        if (isOnIsland(world, under)) {
            onGrass += 1;
        }
        float rise = (world.altitude().value - began) / block;
        highest = higherOf(highest, rise);
        lowest = lowerOf(lowest, rise);
    }
    world.release(Key.forward, Key.jump);
    world.wait(walk.SETTLE_SECONDS);
    return BridgeWalk(world.game.sightingOfPosition(startedAt).distance.value / block, world.game.sightingOfPosition(goal).distance.value / block, underFeet(world), highest, lowest);
}

enum uint MOST_DECKS = 6;
enum int DECK_SEGMENTS = 3;
enum float BALCONY_RADIUS = 14;
enum float LET_GO_OVER = 2.5f;
enum uint BALCONY_ANGLES = 72;
enum float ON_DECK = 7;
enum float ISLAND_OUT = 24;
enum float BRIDGE_SIGHT = 20;
enum float BRIDGE_PROBE_NEAR = 17;
enum float BRIDGE_PROBE_FAR = 20;
enum int LOWEST_BRIDGE_PLANK = -24;

const(GreatTree)* splittingTree(ref Script world) {
    const(GreatTree)[] trees = world.game.loaded.palette.greatTrees.slice();
    size_t index = 0;
    while (index < trees.length && !(trees[index].splits > 0)) {
        index += 1;
    }
    assert(index < trees.length);
    return &trees[index];
}

Growth growthAt(ref Script world, SiteFrame foot) {
    return Growth(world.game.world.graph.view.ensureSiteHash(foot, SitePart.vertex), 0, splittingTree(world));
}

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

double groundClearance(ref Script world, Position at) {
    Position normal = world.game.world.graph.view.ensureNormalized(at);
    PenFrame pen = PenFrame(normal.local.as!double(), Vec4!double.init, world.game.world.graph.slotOf(normal.node).value);
    return clearanceBelow(world.game.world.graph.view, pen);
}

enum float GOAL_PAST_PLANK = 15;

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
    Maybe!int[BALCONY_ANGLES] planks;
    uint seen = 0;
    foreach (turn; 0 .. BALCONY_ANGLES) {
        planks[turn] = clearPlank(world, site, turnAngle(turn), z);
        if (planks[turn].exists) {
            seen += 1;
        }
    }
    if (seen == 0 || seen == BALCONY_ANGLES) {
        return Maybe!Balcony.init;
    } else {
        uint first = 0;
        while (!planks[first].exists || planks[(first + BALCONY_ANGLES - 1) % BALCONY_ANGLES].exists) {
            first += 1;
        }
        uint run = 0;
        while (planks[(first + run) % BALCONY_ANGLES].exists) {
            run += 1;
        }
        uint middle = (first + run / 2) % BALCONY_ANGLES;
        return Maybe!Balcony.of(Balcony(z + planks[middle].value, turnAngle(middle), deck));
    }
}

float turnAngle(uint turn) {
    return turn * 2 * PI / BALCONY_ANGLES;
}

Maybe!int clearPlank(ref Script world, SiteFrame site, float angle, float z) {
    Maybe!int found;
    foreach_reverse (dz; -4 .. 5) {
        Position spot = towerSpot(world, site, BALCONY_RADIUS * cosf(angle), BALCONY_RADIUS * sinf(angle), z + dz + 0.5f);
        if (!found.exists && isPlankAt(world, spot) && hasRoomOver(world, spot)) {
            found = Maybe!int.of(dz);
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
    Hut hut = DECK_HUT;
    float cells = edgeCells(world.game.world.graph.layout.dimension);
    Material roof = world.game.materialNamed("base:ferric-sandstone");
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
        world.claim(Topic.structures, "Some decks of a climbed tree carry a hut across the trunk from the stair: a body walks in at its door and stands under its roof.", started && reached == path.length && world.isOnGround() && overhead.exists && overhead.value == world.game.materialNamed("base:ferric-sandstone"), Measure.of("climbed trees looked at", at.trees), Measure.of("standing outside the door", cast(int) started), Measure.of("stands on outside the door", walk.nameOf(world, startedOn)), Measure.of("stops reached", reached), Measure.of("over the body", walk.nameOf(world, overhead)));
    }
}

enum int LOWEST_SHOWN_SPLIT = 3;
enum int HIGHEST_SHOWN_SPLIT = 8;
enum float SPLIT_SEEN_FROM = 11;
enum double SPLIT_PITCH = 30;

void splitView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    double edge = edgeCells(view.game.world.graph.layout.dimension);
    Maybe!SiteFrame foot;
    int segment = 0;
    size_t index = 0;
    while (!foot.exists && index < view.game.world.graph.horospheres.horospheres.length) {
        Horosphere risen = view.game.world.graph.horospheres.horospheres.ptr[index];
        if (risen.stage != HorosphereStage.free && view.game.world.graph.horospheres.kinds.ptr[risen.kind].tag == ARBOR_TAG && decksSeen(view, risen.foot) > 0) {
            Growth growth = growthAt(view, risen.foot);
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
enum float LADDER_UNDER_GRASS = 12;

enum float LADDER_SEEN_BELOW = 6;
enum float LADDER_SEEN_ASIDE = 8;
enum uint LADDER_VIEW_TURNS = 12;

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
    Maybe!Ladder found;
    uint tried = 0;
    size_t index = 0;
    while (!found.exists && tried < MOST_TREES && index < world.game.world.graph.horospheres.horospheres.length) {
        Horosphere risen = world.game.world.graph.horospheres.horospheres.ptr[index];
        if (risen.stage != HorosphereStage.free && world.game.world.graph.horospheres.kinds.ptr[risen.kind].tag == ARBOR_TAG) {
            Growth growth = growthAt(world, risen.foot);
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

immutable Vec3!float[7] AROUND_EYE = [Vec3!float(0, 0, 0), Vec3!float(1, 0, 0), Vec3!float(-1, 0, 0), Vec3!float(0, 1, 0), Vec3!float(0, -1, 0), Vec3!float(0, 0, 1), Vec3!float(0, 0, -1)];

bool isOpenAround(ref Script view, Position eye) {
    size_t index = 0;
    while (index < AROUND_EYE.length && materialAt(view, view.game.world.graph.movedBy(eye, AROUND_EYE[index].scaled(view.game.blockLength().value))) == Maybe!Material.of(Material.none)) {
        index += 1;
    }
    return index == AROUND_EYE.length;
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
        Vec3!float across = aside.scaled(1 / magnitude(aside));
        view.mode(MovementMode.noclip);
        uint turn = 0;
        bool isClear = false;
        while (turn < LADDER_VIEW_TURNS && !isClear) {
            float angle = turn * 2 * PI / LADDER_VIEW_TURNS;
            Vec3!float toward = across.scaled(cosf(angle)).plus(unit.scaled(sinf(angle)));
            view.game.placeAt(view.game.world.graph.movedBy(axis, toward.scaled(LADDER_SEEN_ASIDE * block)), Length(0));
            view.look(climb.waypointTo(view, axis).yaw, degrees(0));
            view.step();
            isClear = isOpenAround(view, view.game.world.cameraPosition);
            turn += 1;
        }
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
        world.press(LADDER_CLIMB_SECONDS, Key.jump);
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
        view.game.placeAt(towerSpot(view, search.site, BALCONY_RADIUS * x, BALCONY_RADIUS * y, at.z + LET_GO_OVER), Length(0));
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
    world.claim(Topic.structures, "Vines hang from the outer rim of a climbed tree's deck.", decksSeen(world, site) > 0 && hanging > 0, Measure.of("decks", decksSeen(world, site)), Measure.of("directions round the first deck's rim with a vine under it", hanging), Measure.of("directions looked", VINE_ANGLES));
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
        Growth growth = growthAt(world, corner);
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
    world.claim(Topic.structures, "Over the ground vertices a tree may stand on, about half the trees end and the rest go on; a segment below a tree's end splits rarely, about one in eight, and about three splits in ten put out two trunks besides the main one, the rest one.", isNearOdds(ending, trees, 1 - splittingTree(world).endless) && isNearOdds(splits, segments, splittingTree(world).splits) && isNearOdds(thirds, splits, THIRD_ODDS), Measure.of("trees", trees), Measure.of("ending", ending), Measure.of("segments below an end", segments), Measure.of("splits", splits), Measure.of("splits into three", thirds), Measure.of("trees with a split in their first 12 segments", split));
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
        Crossing crossing = crossFrom(world, search.site, search.balcony.value);
        uint tried = 1;
        while (!world.isFailed && !crossing.isAcross() && search.balcony.exists) {
            nextBalcony(world, search);
            if (search.balcony.exists) {
                crossing = crossFrom(world, search.site, search.balcony.value);
                tried += 1;
            }
        }
        world.claim(Topic.structures, "Some decks of a climbed tree have a balcony: a plank bridge leaves the deck, and a body walking out along it from its first planks comes off onto the grass of a small floating island.", crossing.isAcross(), Measure.of("bridges walked", tried), Measure.of("the last one's rise along it against the local up, 17 to 20 out", crossing.slope), Measure.of("cells from its island to the ground below it", crossing.clearance), Measure.of("highest over the start", crossing.walked.highest), Measure.of("lowest under the start", crossing.walked.lowest), Measure.of("first block below at the end", walk.nameOf(world, crossing.below)), Measure.of("blocks walked", crossing.walked.crossed), Measure.of("blocks from the trunk's axis at the end", crossing.fromAxis));
    }
}

enum Stood : ubyte {
    no,
    yes,
}

struct Crossing {
    BridgeWalk walked;
    Maybe!Material below;
    Material grass;
    float slope;
    double clearance;
    float fromAxis;
    Stood atStart;
    Stood atEnd;

    bool isAcross() const {
        return atStart == Stood.yes && atEnd == Stood.yes && below.exists && below.value == grass;
    }
}

Stood stoodNow(ref const Script world) {
    if (world.isOnGround()) {
        return Stood.yes;
    } else {
        return Stood.no;
    }
}

Crossing crossFrom(ref Script world, SiteFrame site, Balcony at) {
    float x = cosf(at.angle);
    float y = sinf(at.angle);
    world.game.placeAt(towerSpot(world, site, BALCONY_RADIUS * x, BALCONY_RADIUS * y, at.z + LET_GO_OVER), Length(0));
    world.wait(walk.SETTLE_SECONDS);
    Position plankStart = towerSpot(world, site, BALCONY_RADIUS * x, BALCONY_RADIUS * y, at.z + STAND_OVER);
    Vec3!float way = world.game.world.graph.wayTo(plankStart, towerSpot(world, site, BRIDGE_SIGHT * x, BRIDGE_SIGHT * y, at.z + STAND_OVER)).value;
    Crossing made;
    made.grass = world.game.materialNamed("base:grass");
    made.atStart = stoodNow(world);
    made.slope = bridgeSlope(world, site, at);
    Material plank = world.game.materialNamed("base:wood-planks");
    Position goal = world.game.world.graph.movedBy(plankStart, way.scaled((ISLAND_OUT - BALCONY_RADIUS) * world.game.blockLength().value / magnitude(way)));
    Maybe!Position nearPlank = plankOut(world, site, at, BRIDGE_PROBE_NEAR);
    Maybe!Position farPlank = plankOut(world, site, at, BRIDGE_PROBE_FAR);
    if (nearPlank.exists && farPlank.exists) {
        Maybe!(Vec3!float) chord = world.game.world.graph.wayTo(nearPlank.value, farPlank.value);
        if (chord.exists) {
            goal = world.game.world.graph.movedBy(farPlank.value, chord.value.scaled(GOAL_PAST_PLANK * world.game.blockLength().value / magnitude(chord.value)));
        }
    }
    made.clearance = groundClearance(world, goal);
    made.walked = walkBridgeTo(world, goal, plank);
    made.below = walk.lookBelow(world);
    made.atEnd = stoodNow(world);
    made.fromAxis = world.game.sightingOfPosition(towerSpot(world, site, 0, 0, at.z + STAND_OVER)).distance.value / world.game.blockLength().value;
    return made;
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

enum int ROOM_OVER_PLANK = 3;

bool hasRoomOver(ref Script world, Position plank) {
    Vec3!float up = gravityAt(world.game.world.graph, plank).up;
    float block = world.game.blockLength().value;
    int over = 1;
    while (over <= ROOM_OVER_PLANK && materialAt(world, world.game.world.graph.movedBy(plank, up.scaled(over * block))) == Maybe!Material.of(Material.none)) {
        over += 1;
    }
    return over > ROOM_OVER_PLANK;
}

Maybe!Onward onwardPlanks(ref Script world, Position middle, Vec3!float unit) {
    Vec3!float up = gravityAt(world.game.world.graph, middle).up;
    Vec3!float side = Vec3!float(up.y * unit.z - up.z * unit.y, up.z * unit.x - up.x * unit.z, up.x * unit.y - up.y * unit.x);
    side = side.scaled(1 / magnitude(side));
    float block = world.game.blockLength().value;
    Maybe!Onward onward;
    foreach (sign; [-1.0f, 1.0f]) {
        Maybe!Position near = plankRound(world, middle, unit, side, up, sign, ONWARD_NEAR);
        if (!onward.exists && near.exists && hasRoomOver(world, near.value)) {
            Maybe!(Vec3!float) outward = world.game.world.graph.wayTo(middle, near.value);
            Position probe = world.game.world.graph.movedBy(near.value, outward.value.scaled(ONWARD_FURTHER * block / magnitude(outward.value)));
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
    world.check(onward.exists, "no onward bridge's planks with room to stand found past the balconies of %u climbed trees", search.trees);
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
