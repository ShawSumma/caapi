module check.canopy;

import core.stdc.math : cosf, sinf, tanhf;
import check.aiming : aimAt;
import check.claims : Measure, Topic, claim;
import climb = check.climb;
import check.script : Script, degrees;
import walk = check.walk;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : PI, higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, dot, magnitude, minus, scaled;
import client.sights : Arrival, Arrived, ensureSpot, nearestBlock, searchArrivals, sightLeadingTo;
import client.tiles : spotIn;
import common.character.controller : MovementMode, movedBy, wayTo;
import common.graph : Graph;
import common.material : Material;
import common.position : Position;
import common.worldgen.gravity : gravityAt;
import common.worldgen.greattree : GreatTree;
import common.worldgen.horospheres : HorosphereId, HorosphereRef, ensureHorospheresAt;
import common.worldgen.measure : ensureMeasured, ensureSegmentSite;
import common.worldgen.site : SitePart, Spot, Turn;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash, forwarded, turnSite;
import geometry.lorentz : Point;
import plugins.arbor.arbor : DECK_EVERY, EVERYTHING, Habit, Habits, Storey, firstDeck, habitOf, storeyAt;
import plugins.arbor.plugin : arborScene;
static import plugins.canopy.canopy;
import plugins.canopy.canopy : CANOPY;
import plugins.canopy.plan : Islet, Use, deckIslet, isBearing, isBuilt, vertexIslet;
import plugins.canopy.ways : FROM_BUILT, WayKind, wayKind;
import plugins.controls.keys : Key;
import plugins.grounds.tags : TREE;
import plugins.map.beacons : sightingOfPosition;
import plugins.session.game : RouteWaypoint;
import plugins.tree.tree : Growth;

enum uint WAYS_OUT = 4;
enum float STAND_OVER = 1.5f;
enum float BELOW_FEET = 1.2f;
enum float DECK_STAND = -7;
enum double LOAD_SECONDS = 8;

enum int DECKS_LOOKED = 6;

struct Crown {
    HorosphereId tree;
    Growth growth;
    Habit habit;
    int edge;

    int lowest() const {
        return firstDeck(growth, edge);
    }

    bool isTier(int segment) const {
        return storeyAt(growth, habit, segment, edge) == Storey.islands;
    }

    int first() const {
        int segment = lowest;
        while (segment < last && !isTier(segment)) {
            segment += DECK_EVERY;
        }
        return segment;
    }

    int last() const {
        return lowest + (DECKS_LOOKED - 1) * DECK_EVERY;
    }
}

struct Hung {
    SiteFrame flat;
    Islet islet;
    int tier;
    ulong edge;
}

void loadAround(ref Script view) {
    view.live();
    view.wait(LOAD_SECONDS);
}

ulong hashOf(ref Script world, SiteFrame site, SitePart part) {
    return world.game.world.graph.view.ensureSiteHash(site, part);
}

Maybe!Crown crownNear(ref Script world, Habits habits = Habits.init) {
    Graph* graph = &world.game.world.graph;
    const(GreatTree)* shape = &world.content.places.arbor.tree;
    Maybe!Crown found;
    uint slot = graph.slotOf(world.game.characterState.position.node).value;
    size_t count = graph.view.ensureHorospheresAt(slot).length;
    foreach (index; 0 .. count) {
        HorosphereRef near = graph.view.ensureHorospheresAt(slot)[index];
        if (!found.exists && graph.horospheres.tagOf(near.horosphere) == TREE) {
            int ground = (*graph).ensureMeasured(near.horosphere).ground;
            ulong foot = hashOf(world, graph.horospheres.horosphere(near.horosphere).foot, SitePart.vertex);
            Crown crown = Crown(near.horosphere, Growth(foot, ground, shape), habitOf(foot, habits), edgeCells(graph.layout.dimension));
            if (crown.isTier(crown.first)) {
                found = Maybe!Crown.of(crown);
            }
        }
    }
    return found;
}

Crown inScene(ref Script world) {
    world.scene(arborScene(&world.content.places.arbor));
    walk.spawn(world);
    Maybe!Crown found = crownNear(world, EVERYTHING);
    world.check(found.exists, "the great tree's scene has no tree with islands");
    if (found.exists) {
        world.game.placeAt(world.game.world.graph.ensureSpot(trunkAt(world, found.value, found.value.first), Spot(DECK_STAND, 0.5f, deckAt(world, found.value, found.value.first).islet.top + 1 + STAND_OVER)), Length(0));
        world.wait(walk.SETTLE_SECONDS);
        return found.value;
    } else {
        return Crown.init;
    }
}

SiteFrame trunkAt(ref Script world, Crown crown, int segment) {
    return world.game.world.graph.view.ensureSegmentSite(crown.tree, segment);
}

SiteFrame flatAt(ref Script world, Crown crown, int tier) {
    Graph* graph = &world.game.world.graph;
    return graph.view.turnSite(graph.view.turnSite(trunkAt(world, crown, tier), Turn.rollLeft), Turn.pitchDown);
}

Hung deckAt(ref Script world, Crown crown, int tier) {
    SiteFrame flat = flatAt(world, crown, tier);
    return Hung(flat, deckIslet(hashOf(world, flat, SitePart.vertex)), tier, 0);
}

void islandsOf(ref Script world, Crown crown, int tier, ref Array!Hung found) {
    Graph* graph = &world.game.world.graph;
    Hung deck = deckAt(world, crown, tier);
    SiteFrame heading = deck.flat;
    foreach (uint way; 0 .. WAYS_OUT) {
        if (isBearing(tier, way)) {
            SiteFrame there = forwarded(heading, 1);
            found.append(Hung(there, vertexIslet(hashOf(world, there, SitePart.vertex), deck.islet), tier, hashOf(world, heading, SitePart.edge)));
        }
        heading = graph.view.turnSite(heading, Turn.right);
    }
}

Array!Hung islands(ref Script world, Crown crown) {
    Array!Hung found;
    foreach (tier; crown.first .. crown.last + 1) {
        if (crown.isTier(tier)) {
            islandsOf(world, crown, tier, found);
        }
    }
    return found;
}

Position towerSpot(ref Script world, SiteFrame site, float x, float y, float z) {
    return world.game.world.graph.ensureSpot(world.game.world.graph.view.turnSite(site, Turn.pitchUp), Spot(x, y, z));
}

Position overIslet(ref Script world, ref const Hung hung, float over) {
    return towerSpot(world, hung.flat, 0.5f, 0.5f, hung.islet.top + 1 + over);
}

Maybe!Material materialAt(ref Script world, Position at) {
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    return walk.generatedAt(world, at);
}

Maybe!Material underFeet(ref Script world) {
    return materialAt(world, world.game.world.graph.movedBy(world.game.characterState.position, gravityAt(world.game.world.graph, world.game.characterState.position).up.scaled(-BELOW_FEET * world.game.blockLength().value)));
}

enum float NEAR_HIGH = 12;

void placeBeside(ref Script view, Position axis, Position toward, float away) {
    Maybe!(Vec3!float) way = view.game.world.graph.wayTo(axis, toward);
    view.mode(MovementMode.noclip);
    view.game.placeAt(view.game.world.graph.view.ensureNormalized(view.game.world.graph.movedBy(axis, way.value.scaled(tanhf(away) / magnitude(way.value)))), Length(0));
}

enum float OVERVIEW_OUT = 0.45f;

void overview(ref Script view) {
    Crown crown = inScene(view);
    if (!view.isFailed) {
        Array!Hung found;
        islandsOf(view, crown, crown.first, found);
        Hung deck = deckAt(view, crown, crown.first);
        placeBeside(view, overIslet(view, deck, NEAR_HIGH), overIslet(view, found.ptr[0], NEAR_HIGH), OVERVIEW_OUT);
        aimAt(view, overIslet(view, found.ptr[0], 0));
        found.release();
        view.step();
    }
}

void seenFrom(float up, float aside, float toward)(ref Script view) {
    Crown crown = inScene(view);
    if (!view.isFailed) {
        SiteFrame trunk = trunkAt(view, crown, crown.first);
        Graph* graph = &view.game.world.graph;
        placeBeside(view, (*graph).ensureSpot(trunk, Spot(0, 0, up)), (*graph).ensureSpot(trunk, Spot(3, 1, up)), aside);
        aimAt(view, (*graph).ensureSpot(trunk, Spot(0, 0, toward)));
        view.step();
    }
}

enum float FOOT_ASIDE = 2.2f;
enum float FOOT_EYE = 10;

void fromLand(ref Script view) {
    Crown crown = inScene(view);
    if (!view.isFailed) {
        SiteFrame trunk = trunkAt(view, crown, 0);
        Graph* graph = &view.game.world.graph;
        float eye = crown.growth.ground + FOOT_EYE;
        placeBeside(view, (*graph).ensureSpot(trunk, Spot(0, 0, eye)), (*graph).ensureSpot(trunk, Spot(1, 1, eye)), FOOT_ASIDE);
        aimAt(view, (*graph).ensureSpot(trunkAt(view, crown, crown.first), Spot(0, 0, 0)));
        view.step();
    }
}

enum float USE_SEEN_FROM = 0.75f;
enum float USE_SEEN_OVER = 7;
enum float USE_AIM = 5;

enum uint MOST_CANOPIES = 8;

Maybe!T inSomeTree(alias findIn, T)(ref Script view) {
    Maybe!T found = findIn(view, inScene(view));
    if (!view.isFailed && !found.exists) {
        view.defaultWorld();
        bool isInTree(Arrived arrived) {
            view.game.placeAt(arrived.stand, Length(0));
            Maybe!Crown near = crownNear(view);
            if (near.exists) {
                found = findIn(view, near.value);
            }
            return found.exists;
        }
        searchArrivals!isInTree(view.game.world.graph, sightLeadingTo(view.game.world.graph, CANOPY).value, Arrival.beside, MOST_CANOPIES);
    }
    return found;
}

Maybe!Hung islandFor(Use use)(ref Script view, Crown crown) {
    Array!Hung hung = islands(view, crown);
    size_t index = 0;
    while (index < hung.length && hung.ptr[index].islet.use != use) {
        index += 1;
    }
    Maybe!Hung found;
    if (index < hung.length) {
        found = Maybe!Hung.of(hung.ptr[index]);
    }
    hung.release();
    return found;
}

void useView(Use use)(ref Script view) {
    Maybe!Hung found = inSomeTree!(islandFor!use, Hung)(view);
    view.check(found.exists, "no island of the kind wanted hangs in the scene's tree or the canopies of Worlds");
    if (!view.isFailed) {
        Hung hung = found.value;
        placeBeside(view, overIslet(view, hung, USE_SEEN_OVER), towerSpot(view, hung.flat, 1.5f, 1.2f, hung.islet.top + 1 + USE_SEEN_OVER), USE_SEEN_FROM);
        aimAt(view, overIslet(view, hung, USE_AIM));
        view.step();
    }
}

struct FoundWay {
    Hung from;
    Hung to;
}

Maybe!FoundWay findWay(ref Script world, Crown crown, WayKind kind) {
    Array!Hung found = islands(world, crown);
    Maybe!FoundWay joined;
    foreach (ref hung; found.slice()) {
        if (!isBuilt(hung.islet.use) && !joined.exists && wayKind(hung.edge) == kind) {
            joined = Maybe!FoundWay.of(FoundWay(deckAt(world, crown, hung.tier), hung));
        }
    }
    foreach (ref hung; found.slice()) {
        if (!joined.exists && wayKind(hung.edge) == kind) {
            joined = Maybe!FoundWay.of(FoundWay(deckAt(world, crown, hung.tier), hung));
        }
    }
    found.release();
    return joined;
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

Maybe!FoundWay wayFor(WayKind kind)(ref Script view, Crown crown) {
    return findWay(view, crown, kind);
}

void wayView(WayKind kind)(ref Script view) {
    Maybe!FoundWay found = inSomeTree!(wayFor!kind, FoundWay)(view);
    view.check(found.exists, "no way of the kind wanted in the scene's tree or the canopies of Worlds");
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

void crossWay(ref Script world, Crown crown, WayKind kind, string law) {
    Maybe!FoundWay found = findWay(world, crown, kind);
    if (found.exists && !world.isFailed) {
        float block = world.game.blockLength().value;
        Position goal = overIslet(world, found.value.to, STAND_OVER - 1);
        world.game.placeAt(wayStart(world, found.value, WAY_DROP), Length(0));
        world.wait(walk.LANDING_SECONDS);
        bool started = world.isOnGround();
        float away = world.game.sightingOfPosition(goal).distance.value / block;
        uint steps = 0;
        world.hold(Key.forward);
        while (!world.isFailed && steps < CROSSING_STEPS && !(world.isOnGround() && world.game.sightingOfPosition(goal).distance.value / block < ARRIVED_BLOCKS)) {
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
        world.claim(Topic.structures, law, started && world.isOnGround() && left < ARRIVED_BLOCKS + 1, Measure.of("blocks from the far island's middle at first", away), Measure.of("at the end", left), Measure.of("steps", steps), Measure.of("stands on at the end", walk.nameOf(world, underFeet(world))), Measure.of("faces", walk.nameOf(world, world.targetMaterial())), Measure.of("blocks up to the island's middle", climb.waypointTo(world, goal).rise.value / block), Measure.of("the island's radius", found.value.to.islet.radius), Measure.of("built on", isBuilt(found.value.to.islet.use)));
    }
}

immutable string[WayKind.max + 1] CROSSING_LAWS = [
    WayKind.rope: "A rope bridge leads from a deck round a canopy tree's trunk to an island: a body walks over it from one to the other.",
    WayKind.bough: "A bough leads from a deck round a canopy tree's trunk to an island: a body walks along it from one to the other.",
    WayKind.stones: "Stepping stones lead from a deck round a canopy tree's trunk to an island: a body jumps from one to the next until it is across.",
    WayKind.timber: "A timber bridge leads from a deck round a canopy tree's trunk to an island: a body walks over it from one to the other.",
];

void crossWays(ref Script world) {
    Crown crown = inScene(world);
    uint kinds = 0;
    foreach (kind, law; CROSSING_LAWS) {
        if (findWay(world, crown, cast(WayKind) kind).exists) {
            kinds += 1;
        }
        crossWay(world, crown, cast(WayKind) kind, law);
    }
    world.check(kinds > 1, "the scene's tree has %u kinds of way", kinds);
}

enum int ROOF_FROM = 3;
enum int ROOF_LOOKED = 24;
enum float DOOR_WITHIN = 8;

bool isRoofed(ref Script world, ref const Hung hung) {
    int up = ROOF_FROM;
    while (up < ROOF_LOOKED && !(materialAt(world, towerSpot(world, hung.flat, 0.5f, 0.5f, hung.islet.top + 1.5f + up)) != Maybe!Material.of(Material.none))) {
        up += 1;
    }
    return up < ROOF_LOOKED;
}

void buildings(ref Script world) {
    Crown crown = inScene(world);
    Array!Hung found = islands(world, crown);
    uint built = 0;
    uint stood = 0;
    uint roofed = 0;
    uint doors = 0;
    foreach (ref hung; found.slice()) {
        if (isBuilt(hung.islet.use)) {
            built += 1;
            world.game.placeAt(overIslet(world, hung, STAND_OVER), Length(0));
            world.wait(walk.SETTLE_SECONDS);
            if (world.isOnGround()) {
                stood += 1;
            }
            if (isRoofed(world, hung)) {
                roofed += 1;
            }
            if (nearestBlock(world.game.world.graph, world.game.characterState.position, world.blocks.door, Length(DOOR_WITHIN * world.game.blockLength().value)).exists) {
                doors += 1;
            }
        }
    }
    found.release();
    world.claim(Topic.structures, "Buildings stand on a canopy's larger islands: in each a body stands on its floor under a roof, and it has a door.", built > 0 && stood == built && roofed == built && doors == built, Measure.of("buildings", built), Measure.of("stood in", stood), Measure.of("roofed", roofed), Measure.of("with a door", doors));
}

enum uint LEAST_TIERS = 2;
enum float LEAST_CLEAR_EDGES = 2;

void islandShare(ref Script world) {
    Crown crown = inScene(world);
    uint tiers = 0;
    foreach (tier; crown.first .. crown.last + 1) {
        if (crown.isTier(tier)) {
            tiers += 1;
        }
    }
    Array!Hung found = islands(world, crown);
    uint solid = 0;
    int lowest = int.max;
    int highest = int.min;
    foreach (ref hung; found.slice()) {
        int top = hung.tier * crown.edge + hung.islet.top;
        lowest = lowerOf(lowest, top);
        highest = higherOf(highest, top);
        Maybe!Material ground = materialAt(world, towerSpot(world, hung.flat, 0.5f, 0.5f, hung.islet.top - 1.5f));
        if (ground.exists && ground.value != Material.none) {
            solid += 1;
        }
    }
    float clear = (lowest - crown.growth.ground) / cast(float) crown.edge;
    float spread = (highest - lowest) / cast(float) crown.edge;
    world.claim(Topic.structures, "A canopy hangs high in a great tree and goes up it: its lowest island is over two edges above the land, and islands hang tier over tier along the trunk.", tiers >= LEAST_TIERS && solid == found.length && clear > LEAST_CLEAR_EDGES && spread > tiers - 2, Measure.of("tiers", tiers), Measure.of("islands at the ends of limbs", found.length), Measure.of("with ground at their top", solid), Measure.of("edges the lowest is over the land", clear), Measure.of("edges from the lowest to the highest", spread));
    found.release();
}

enum int TRUNK_CELLS = 12;
enum int TRUNK_UNDER = 20;
enum float TRUNK_ASIDE = 2.5f;

void rootIsland(ref Script world) {
    Crown crown = inScene(world);
    if (!world.isFailed) {
        SiteFrame trunk = trunkAt(world, crown, crown.first);
        uint wood = 0;
        foreach (z; 0 .. TRUNK_CELLS) {
            if (walk.isOf(materialAt(world, world.game.world.graph.ensureSpot(trunk, Spot(TRUNK_ASIDE, 0.5f, z - TRUNK_UNDER + 0.5f))), world.base.oakLog)) {
                wood += 1;
            }
        }
        float up = world.altitude().value / world.game.blockLength().value;
        world.claim(Topic.structures, "A canopy's first deck hangs round the tree's trunk: the body stands on it high over the land, and under it the trunk goes on down.", wood == TRUNK_CELLS && world.isOnGround() && up > LEAST_CLEAR_EDGES * crown.edge, Measure.of("cells of trunk under it", wood), Measure.of("blocks over the land's plane", up));
    }
}

enum float FALL_BESIDE = 16;
enum uint FALL_TURNS = 16;
enum int FALL_LOOKED = 16;
enum float FALL_ROOM = 1;
enum double MOST_FALL_SECONDS = 60;
enum float LEAST_FALLEN_BLOCKS = 12;

void steerAgainstDrift(ref Script world) {
    Vec3!float up = world.game.characterState.up;
    Vec3!float velocity = world.game.characterState.velocity;
    Vec3!float drift = velocity.minus(up.scaled(velocity.dot(up)));
    if (magnitude(drift) > 0) {
        Position against = world.game.world.graph.movedBy(world.game.characterState.position, drift.scaled(-world.game.blockLength().value / magnitude(drift)));
        world.look(climb.waypointTo(world, against).yaw, degrees(0));
    }
}

Spot besideDeck(uint turn, float z, float outer = 0, float aside = 0) {
    float angle = turn * 2 * PI / FALL_TURNS;
    float away = FALL_BESIDE + outer;
    return Spot(away * cosf(angle) - aside * sinf(angle), away * sinf(angle) + aside * cosf(angle), z);
}

bool isOpenLayer(ref Script world, SiteFrame trunk, uint turn, int z) {
    uint open = 0;
    foreach (outer; [-FALL_ROOM, 0, FALL_ROOM]) {
        foreach (aside; [-FALL_ROOM, 0, FALL_ROOM]) {
            if (materialAt(world, world.game.world.graph.ensureSpot(trunk, besideDeck(turn, z, outer, aside))) == Maybe!Material.of(Material.none)) {
                open += 1;
            }
        }
    }
    return open == 9;
}

bool isOpenBelow(ref Script world, SiteFrame trunk, uint turn, int top) {
    int down = 0;
    while (down < FALL_LOOKED && isOpenLayer(world, trunk, turn, top - down)) {
        down += 1;
    }
    return down == FALL_LOOKED;
}

void fallBeside(ref Script world) {
    Crown crown = inScene(world);
    Hung deck = deckAt(world, crown, crown.first);
    SiteFrame trunk = trunkAt(world, crown, crown.first);
    uint turn = 0;
    while (turn < FALL_TURNS && !isOpenBelow(world, trunk, turn, deck.islet.top)) {
        turn += 1;
    }
    world.check(turn < FALL_TURNS, "islands or limbs lie on every side of the canopy's first deck");
    if (!world.isFailed) {
        float block = world.game.blockLength().value;
        Position over = overIslet(world, deck, 0);
        world.game.placeAt(world.game.world.graph.ensureSpot(trunk, besideDeck(turn, deck.islet.top)), Length(0));
        float began = world.altitude().value;
        double fallen = 0;
        world.step();
        world.hold(Key.forward);
        while (!world.isFailed && !world.isOnGround() && fallen < MOST_FALL_SECONDS) {
            steerAgainstDrift(world);
            world.step();
            fallen += world.timestep.value;
        }
        world.release(Key.forward);
        float dropped = (began - world.altitude().value) / block;
        world.claim(Topic.falls, "A canopy hangs over the land: a body that falls past its first deck and steers against its drift lands on the land.", world.isOnGround() && dropped > LEAST_FALLEN_BLOCKS && world.game.sightingOfPosition(over).distance.value / block > LEAST_FALLEN_BLOCKS, Measure.of("blocks fallen", dropped), Measure.of("seconds falling", fallen), Measure.of("landed on", walk.nameOf(world, underFeet(world))));
    }
}

enum float VINE_X = plugins.canopy.canopy.VINE_AHEAD;
enum float VINE_Y = -plugins.canopy.canopy.VINE_AWAY;
enum float OVER_RIM = 1.5f;
enum float OFF_VINE_X = 0;
enum float OFF_VINE_Y = -7;
enum float VINE_FROM = 1.5f;
enum double OFF_VINE_SECONDS = 3;
enum float BESIDE_VINE = -14.5f;
enum float OVER_LAND = 3;
enum uint MOST_WALK_STEPS = 6000;
enum float MOST_SHORT = 3;
enum float NEAR_VINE = 0.08f;
enum float ON_VINE = 0.01f;
enum float VINE_AHEAD = 2;
enum double MOST_CLIMB_SECONDS = 240;

Position vineSpot(ref Script world, Crown crown, float aside, float z) {
    return world.game.world.graph.ensureSpot(trunkAt(world, crown, 0), Spot(aside, VINE_Y, z));
}

float heightUpTrunk(ref Script world, Crown crown) {
    Graph* graph = &world.game.world.graph;
    Position at = world.game.characterState.position;
    uint slot = graph.slotOf(at.node).value;
    return graph.view.spotIn(trunkAt(world, crown, 0), slot, at.local * Point!float.origin()).z;
}

enum float VINE_SEEN_FROM = -16;
enum float VINE_EYE = 3;

void vineView(ref Script view) {
    Crown crown = inScene(view);
    if (!view.isFailed) {
        float foot = crown.growth.ground + VINE_FROM;
        view.mode(MovementMode.noclip);
        view.game.placeAt(view.game.world.graph.ensureSpot(trunkAt(view, crown, 0), Spot(VINE_X, VINE_SEEN_FROM, foot + VINE_EYE)), Length(0));
        aimAt(view, vineSpot(view, crown, VINE_X, foot + 2 * VINE_EYE));
        view.step();
    }
}

enum float VINE_TOP_SEEN_OVER = 1.5f;
enum float VINE_TOP_SEEN_ASIDE = -4;

void vineTopView(ref Script view) {
    Crown crown = inScene(view);
    if (!view.isFailed) {
        float top = standingOn(view, crown, crown.first + DECK_EVERY);
        view.mode(MovementMode.noclip);
        view.game.placeAt(vineSpot(view, crown, VINE_TOP_SEEN_ASIDE, top + VINE_TOP_SEEN_OVER), Length(0));
        aimAt(view, vineSpot(view, crown, VINE_X, top));
        view.step();
    }
}

uint walkToVine(ref Script world, Crown crown) {
    Position foot = vineSpot(world, crown, VINE_X, crown.growth.ground + VINE_FROM);
    uint steps = 0;
    world.hold(Key.forward);
    RouteWaypoint toward = climb.waypointTo(world, foot);
    while (!world.isFailed && !climb.isHolding(world) && steps < MOST_WALK_STEPS) {
        world.look(toward.yaw, degrees(0));
        world.release(Key.jump);
        if (world.isOnGround() && (world.horizontalSpeed().value < walk.BLOCKED_SPEED || toward.horizontal.value < NEAR_VINE)) {
            world.hold(Key.jump);
        }
        world.step();
        steps += 1;
        toward = climb.waypointTo(world, foot);
    }
    world.check(climb.isHolding(world), "the walk did not reach the canopy's vine (%.4f away after %u steps)", cast(double) toward.horizontal.value, steps);
    world.release(Key.forward, Key.jump);
    return steps;
}

float standingOn(ref Script world, Crown crown, int tier) {
    if (crown.isTier(tier)) {
        return tier * crown.edge + deckAt(world, crown, tier).islet.top + 1 + STAND_OVER;
    } else {
        return tier * crown.edge + 1 + STAND_OVER;
    }
}

float climbVine(ref Script world, Crown crown, int tier) {
    float top = standingOn(world, crown, tier) + OVER_RIM;
    double climbed = 0;
    world.hold(Key.jump);
    float height = heightUpTrunk(world, crown);
    while (!world.isFailed && height < top && climbed < MOST_CLIMB_SECONDS) {
        RouteWaypoint beside = climb.waypointTo(world, vineSpot(world, crown, VINE_X, height + VINE_AHEAD));
        world.release(Key.forward);
        if (beside.horizontal.value > ON_VINE) {
            world.look(beside.yaw, degrees(0));
            world.hold(Key.forward);
        }
        world.step();
        climbed += world.timestep.value;
        height = heightUpTrunk(world, crown);
    }
    world.look(climb.waypointTo(world, world.game.world.graph.ensureSpot(trunkAt(world, crown, 0), Spot(OFF_VINE_X, OFF_VINE_Y, top))).yaw, degrees(0));
    world.release(Key.jump);
    world.hold(Key.forward);
    double stepping = 0;
    while (!world.isFailed && (climb.isHolding(world) || !world.isOnGround()) && stepping < OFF_VINE_SECONDS) {
        world.step();
        stepping += world.timestep.value;
    }
    world.release(Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    return top - OVER_RIM - heightUpTrunk(world, crown);
}

void climbTrunk(ref Script world) {
    Crown crown = inScene(world);
    if (!world.isFailed) {
        world.game.placeAt(world.game.world.graph.ensureSpot(trunkAt(world, crown, 0), Spot(VINE_X, BESIDE_VINE, crown.growth.ground + OVER_LAND)), Length(0));
        world.wait(walk.LANDING_SECONDS);
        walkToVine(world, crown);
        float first = climbVine(world, crown, crown.lowest);
        bool stood = world.isOnGround();
        world.claim(Topic.structures, "A vine hangs beside a great tree's trunk down to the ground: a body that holds it climbs up to the first deck and steps off onto it.", stood && first < MOST_SHORT && first > -MOST_SHORT, Measure.of("blocks short of the deck", first), Measure.of("stands on", walk.nameOf(world, underFeet(world))));
        if (!world.isFailed) {
            world.game.placeAt(vineSpot(world, crown, VINE_X, standingOn(world, crown, crown.lowest)), Length(0));
            float next = climbVine(world, crown, crown.lowest + DECK_EVERY);
            world.claim(Topic.structures, "The vine goes on from a great tree's first deck to the one over it: a body climbs from the one to the other.", world.isOnGround() && next < MOST_SHORT && next > -MOST_SHORT, Measure.of("blocks short of the second deck", next), Measure.of("stands on", walk.nameOf(world, underFeet(world))), Measure.of("faces", walk.nameOf(world, world.targetMaterial())), Measure.of("blocks from the vine's middle", climb.waypointTo(world, vineSpot(world, crown, VINE_X, heightUpTrunk(world, crown))).horizontal.value / world.game.blockLength().value), Measure.of("holding", cast(uint) climb.isHolding(world)));
        }
    }
}
