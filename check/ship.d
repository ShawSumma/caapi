module check.ship;

import core.stdc.math : acos, fabs, fabsf;
import check.areapaths : areaOf, pathAt;
import check.bench : heldAt, turnAt;
import check.claims : Measure, Place, Topic, Trip, claim, link, passage;
import climb = check.climb;
import check.grounds : groundTagged;
import check.script : Script, StepHook, degrees;
import check.shippaths;
import walk = check.walk;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : RADIANS_PER_DEGREE, clamped, higherOf, lowerOf;
import base.units : Angle, Length;
import base.vector3 : Vec3, ZERO_VECTOR, dot, magnitude;
import client.growing : growthProblem;
import client.structures : StructureProblem;
import common.graph : Graph;
import common.material : Material, MaterialSet, has, including;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import common.worldgen.gravity : Gravity, Hold, ensureGravityAt;
import common.worldgen.horospheres : Ground, ROOT, edgeOf, ensureNeighbors, ensureReliefAt;
import common.worldgen.structure : SiteFrame, edgeCells, forwarded, moveToLevel, nodeToNode, turnSite;
import common.worldgen.site : Spin, Turn;
import common.worldgen.tags : RoomTag;
import geometry.lorentz : Shift = Motion, Vec4;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.game : RouteWaypoint;
import plugins.game.keys : Key;
import plugins.game.weighing : weightAt;
import plugins.ship.blocks : ShipBlocks;
import plugins.ship.plan : CabinKind, Layout, deckCount, deckFloor, plannedEdge;
import plugins.ship.tags : MODULE_AREA, MONU, MONU_MODULE_AREA, OCHRE_MODULE_AREA, TOXIC_MODULE_AREA;
import plugins.ship.trunk : LANDINGS, SEAM_FIRST_LANDING, StairStop, eachStairStop;
import plugins.turtle.turtle : floorDiv, floorMod;

enum double SECONDS_PER_MINUTE = 60;
enum float TALL_RELIEF = 1.0f;
enum uint GARDEN_KIND = 1;
immutable int[2] GARDEN_EDGES = [17, 18];
enum float GARDEN_LAMP_X = 4.5f;
enum float GARDEN_LAMP_Y = 3.5f;
enum float GARDEN_LAMP_Z = 12.5f;
enum float GARDEN_SOIL_X = 5.5f;
enum float GARDEN_SOIL_Y = -3.5f;
enum float GARDEN_OPEN_Y = 0.5f;
enum float GARDEN_TREE_Z = 3.5f;

Maybe!Material generatedHere(ref Script world, SiteFrame along, float x, float y, float z) {
    Position at = walk.columnPosition(world, along, x, y, z);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    return walk.generatedAt(world, at);
}

void shipGardens(ref Script world) {
    enterShip(world);
    SiteFrame arm = shipArm(world, ShipFoot.scene, GARDEN_KIND);
    uint lit = 0;
    uint beds = 0;
    uint open = 0;
    uint trees = 0;
    if (!world.isFailed) {
        foreach (edge; GARDEN_EDGES) {
            SiteFrame along = shipPath(world, arm, edge);
            if (walk.isOf(generatedHere(world, along, GARDEN_LAMP_X, GARDEN_LAMP_Y, GARDEN_LAMP_Z), world.base.sunlight)) {
                lit += 1;
            }
            if (walk.isOf(generatedHere(world, along, GARDEN_SOIL_X, GARDEN_SOIL_Y, GARDEN_LAMP_Z), world.base.dirt)) {
                beds += 1;
            }
            if (walk.isOf(generatedHere(world, along, GARDEN_SOIL_X, GARDEN_OPEN_Y, GARDEN_LAMP_Z), Material.none)) {
                open += 1;
            }
            if (walk.isOf(generatedHere(world, along, GARDEN_SOIL_X, GARDEN_SOIL_Y + 1, GARDEN_TREE_Z), world.base.birchLog)) {
                trees += 1;
            }
        }
    }
    world.claim(Topic.structures, "The middle module over the trunk has a promenade two decks tall: along both of its edges the deck over it is open, skylights of sunlight hang under the ceiling and beds of soil lie in its floor, with trees standing in them.", lit == GARDEN_EDGES.length && beds == GARDEN_EDGES.length && open == GARDEN_EDGES.length && trees == GARDEN_EDGES.length, Measure.of("edges looked at", GARDEN_EDGES.length), Measure.of("with a tree", trees), Measure.of("lit", lit), Measure.of("with a bed", beds), Measure.of("open above", open));
}

enum float SHIP_POWER_X = 10.5f;
enum float SHIP_POWER_RISE = 2.5f;
enum float SHIP_LEVER_ALONG = 6.5f;
enum float SHIP_LAMP_ALONG = 14.5f;
enum float SHIP_LAMP_RISE = 1.5f;
immutable int[SHIP_CABIN_KINDS] SHIP_POWER_DECKS = [4, 4, 3];
immutable int[SHIP_CABIN_KINDS] SHIP_POWER_WITHIN = [8, 4, 7];

uint shipPiecesNear(ref Script world, SiteFrame near, float x, float y, float z, const(Material)[] pieces) {
    Position at = walk.columnPosition(world, near, x, y, z);
    uint found = 0;
    foreach (piece; pieces) {
        if (walk.nearestAround(world, at, piece).exists) {
            found += 1;
        }
    }
    return found;
}

struct Outside {
    float x;
    float y;
}

immutable Outside[4] SHIP_OUTSIDES = [Outside(0, 14.5f), Outside(0, -14.5f), Outside(14.5f, 0), Outside(-14.5f, 0)];
immutable int[3] SHIP_OUTSIDE_EDGES = [10, 13, 18];
immutable float[SHIP_CABIN_KINDS] SHIP_MOON_WEIGHTS = [0.26f, 1.0f, 2.0f];
enum float SHIP_OUTSIDE_UPRIGHT = 0.9f;

void shipOutside(uint kind)(ref Script world) {
    enterShip(world);
    Graph* graph = &world.game.world.graph;
    SiteFrame arm = shipArm(world, ShipFoot.scene, kind);
    float least = float.infinity;
    float most = 0;
    float upright = 1;
    uint still = 0;
    foreach (edge; SHIP_OUTSIDE_EDGES) {
        SiteFrame near = shipPath(world, arm, edge);
        Vec3!float up = (*graph).ensureGravityAt(walk.columnPosition(world, near, SHIP_PROBE_X, SHIP_PROBE_Y, SHIP_PROBE_X)).up;
        Position inside = walk.columnPosition(world, near, SHIP_PROBE_X, SHIP_PROBE_Y, SHIP_PROBE_X);
        foreach (outside; SHIP_OUTSIDES) {
            Position at = walk.columnPosition(world, near, outside.x, outside.y, SHIP_PROBE_X);
            Gravity gravity = (*graph).ensureGravityAt(at);
            Shift!float carried = at.local.inverse() * graph.ownView.nodeToNode(graph.slotOf(inside.node).value, graph.slotOf(at.node).value) * inside.local;
            Vec3!float was = (carried.m * Vec4!float([up.x, up.y, up.z, 0])).spatial();
            least = lowerOf(least, gravity.strength);
            most = higherOf(most, gravity.strength);
            upright = lowerOf(upright, was.dot(gravity.up) / was.magnitude);
            if (gravity.spin == Spin.still) {
                still += 1;
            }
        }
    }
    world.claim(Topic.gravity, "Outside a module of the Ship the pull is that of the moon it hangs over: over, under and beside the hull a body weighs what it does on that moon, and down there is nearly the module's own down.", fabsf(least - SHIP_MOON_WEIGHTS[kind]) < SHIP_WEIGHT_AGREES && fabsf(most - SHIP_MOON_WEIGHTS[kind]) < SHIP_WEIGHT_AGREES && upright > SHIP_OUTSIDE_UPRIGHT && still == SHIP_OUTSIDE_EDGES.length * SHIP_OUTSIDES.length,Measure.of("kind of module", kind), Measure.of("least weight outside", least), Measure.of("most", most), Measure.of("the moon's", SHIP_MOON_WEIGHTS[kind]), Measure.of("least of the module's up along the up there", upright), Measure.of("places that do not spin", still), Measure.of("places", SHIP_OUTSIDE_EDGES.length * SHIP_OUTSIDES.length));
}

void shipNamed(ref Script world) {
    enterShip(world);
    RoomTag[SHIP_CABIN_KINDS] hanging = [OCHRE_MODULE_AREA, TOXIC_MODULE_AREA, MONU_MODULE_AREA];
    SiteFrame home = shipHome(world, ShipFoot.scene);
    uint named = 0;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        RoomTag wanted = hanging[kind];
        if (kind == SHIP_MIDDLE) {
            wanted = MODULE_AREA;
        }
        SiteFrame arm = cabinArm(world, home, cast(uint) kind);
        shipGravityAt(world, arm, SHIP_CABIN_MIDDLE, SHIP_PROBE_X);
        if (pathAt(world, walk.columnPosition(world, shipPath(world, arm, SHIP_CABIN_MIDDLE), SHIP_PROBE_X, SHIP_PROBE_Y, SHIP_PROBE_X)).leaf() == areaOf(world.game, wanted)) {
            named += 1;
        }
    }
    world.claim(Topic.navigation, "Each module of the Ship is a place with a name that tells where its trunk goes: the three round the first hinge are named for the ground, for Ochre and for Monu.", named == SHIP_CABIN_KINDS, Measure.of("modules with their own name", named));
}

enum int SHIP_FALL_LANDING = LANDINGS - 2;
enum float SHIP_FALL_ASIDE = 8.5f;
enum double SHIP_FALL_SECONDS = 60;

void shipFallBeside(ref Script world) {
    enterShip(world);
    Graph* graph = &world.game.world.graph;
    SiteFrame up = otherTrunkUp(world, ShipFoot.scene, SHIP_HEAVY);
    int height = SHIP_FALL_LANDING * edgeCells(graph.layout.dimension);
    world.game.placeAt(trunkSpot(world, up, SHIP_FALL_ASIDE, SHIP_FALL_ASIDE, height), Length(0));
    double began = world.time.value;
    world.wait(walk.SETTLE_SECONDS);
    while (!world.isFailed && !world.isOnGround() && world.time.value - began < SHIP_FALL_SECONDS) {
        world.step();
    }
    Maybe!Ground monu = groundTagged(world, world.game.characterState.position, MONU);
    float away = climb.waypointTo(world, trunkSpot(world, up, SHIP_FALL_ASIDE, SHIP_FALL_ASIDE, 0)).horizontal.value / world.game.blockLength().value;
    world.claim(Topic.gravity, "A body let go high beside the trunk under a heavy module falls down along it and comes to rest on Monu, near the trunk's foot.", world.isOnGround() && monu.exists && away < edgeCells(graph.layout.dimension), Measure.of("blocks up it was let go", height), Measure.of("seconds it fell", world.time.value - began), Measure.of("blocks aside of where it was let go", away), Measure.of("landed on", walk.nameOf(world, walk.lookBelow(world))));
}

enum int SHIP_SHOP_EDGE = 13;
enum float SHIP_SHOP_X = -3.5f;
enum float SHIP_SHOP_Y = -6.5f;
enum float SHIP_SHOP_Z = 9.5f;
enum float SHIP_BAY_X = 8.5f;
enum float SHIP_BAY_Y = 1.5f;
enum int SHIP_TETHER_EDGES = 7;
enum int SHIP_ANNEX_ABOVE = 4;
enum float SHIP_SPOKE_Y = 2.5f;

SiteFrame tetherUp(ref Script world, SiteFrame arm) {
    return world.game.world.graph.view.turnSite(shipPath(world, arm, SHIP_FIRST_CABIN_EDGE), Turn.pitchUp);
}

int spokeFoot(ubyte dimension, int fromPivot) {
    return SHIP_HUB_FLOOR + (SHIP_TETHER_EDGES - fromPivot) * edgeCells(dimension);
}

int annexFloor(ubyte dimension, int fromPivot) {
    return spokeFoot(dimension, fromPivot) + SHIP_ANNEX_ABOVE;
}

float spokeWeight(ref Script world, SiteFrame arm, int fromPivot, float up) {
    Graph* graph = &world.game.world.graph;
    SiteFrame spoke = tetherUp(world, arm);
    int cells = edgeCells(graph.layout.dimension);
    float height = spokeFoot(graph.layout.dimension, fromPivot) + up;
    int edge = cast(int)(height / cells);
    SiteFrame near = graph.view.moveToLevel(forwarded(spoke, edge), 0);
    return (*graph).ensureGravityAt(walk.columnPosition(world, near, SHIP_PROBE_X, SHIP_SPOKE_Y, height - edge * cells)).strength;
}

enum float SHIP_BAY_NEAR_END = 0.5f;
enum float SHIP_BAY_WEIGHT = 0.5f;
immutable int[SHIP_CABIN_KINDS] SHIP_BAY_EDGES = [4, 3, 2];

Material[4] shipCrops(ref const Script world) {
    return [world.base.fern, world.base.flower, world.base.moss, world.base.thornbush];
}

void shipShops(ref Script world) {
    enterShip(world);
    Material[4] lightShop = [world.content.laid.labs.press, world.content.laid.labs.lab, world.content.laid.labs.bench, world.content.laid.labs.bookFinder];
    Material[3] middleShop = [world.blocks.workbench, world.blocks.furnace, world.blocks.anvil];
    uint light = shipPiecesNear(world, shipPath(world, shipArm(world, ShipFoot.scene, 0), SHIP_SHOP_EDGE), SHIP_SHOP_X, SHIP_SHOP_Y, SHIP_SHOP_Z, lightShop[]);
    uint middle = shipPiecesNear(world, shipPath(world, shipArm(world, ShipFoot.scene, 1), SHIP_SHOP_EDGE), SHIP_SHOP_X, SHIP_SHOP_Y, SHIP_SHOP_Z, middleShop[]);
    world.claim(Topic.structures, "A light module of the Ship has a press, a lab, a breeding bench and a book finder, and a middle module a workbench, a furnace and an anvil.", light == lightShop.length && middle == middleShop.length, Measure.of("found in the light module", light), Measure.of("found in the middle module", middle));
}

void shipBays(ref Script world) {
    enterShip(world);
    Material[4] grown = shipCrops(world);
    uint farmed = 0;
    uint weighed = 0;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        SiteFrame arm = shipArm(world, ShipFoot.scene, cast(uint) kind);
        int edge = SHIP_BAY_EDGES[kind];
        int cells = edgeCells(world.game.world.graph.layout.dimension);
        float inner = spokeWeight(world, arm, edge, cells - SHIP_BAY_NEAR_END);
        float outer = spokeWeight(world, arm, edge, SHIP_BAY_NEAR_END);
        if (inner <= SHIP_BAY_WEIGHT && outer >= SHIP_BAY_WEIGHT) {
            weighed += 1;
        }
        int crops = annexFloor(world.game.world.graph.layout.dimension, edge) + 1;
        SiteFrame bay = world.game.world.graph.view.moveToLevel(forwarded(tetherUp(world, arm), crops / cells), 0);
        if (shipPiecesNear(world, bay, SHIP_BAY_X, SHIP_BAY_Y, crops % cells + 0.5f, grown[]) > 0) {
            farmed += 1;
        }
    }
    world.link(Topic.structures, Topic.plants, "Each cable of the Ship passes through farm bays with plants in them, along the stretch where its weight passes a half.", farmed == SHIP_CABIN_KINDS && weighed == SHIP_CABIN_KINDS, Measure.of("cables with plants", farmed), Measure.of("whose bay spans weight one half", weighed));
}

enum float SHIP_FOOT_PLAZA_X = -5.5f;
enum float SHIP_FOOT_PLAZA_Y = -2.5f;
enum float SHIP_FOOT_PLAZA_Z = -0.5f;
enum float SHIP_FOOT_LEG_Z = 8.5f;
immutable float[2][3] SHIP_FOOT_LEGS = [[8.5f, 8.5f], [8.5f, -8.5f], [-8.5f, 8.5f]];

bool isMadeOf(ref Script world, Position at, Material material) {
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    return walk.isOf(walk.generatedAt(world, at), material);
}

void shipFoot(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ShipFoot.found), Turn.pitchUp);
    bool paved = isMadeOf(world, walk.columnPosition(world, up, SHIP_FOOT_PLAZA_X, SHIP_FOOT_PLAZA_Y, SHIP_FOOT_PLAZA_Z), world.base.granite);
    uint legs = 0;
    foreach (leg; SHIP_FOOT_LEGS) {
        if (isMadeOf(world, walk.columnPosition(world, up, leg[0], leg[1], SHIP_FOOT_LEG_Z), world.base.sandstone)) {
            legs += 1;
        }
    }
    world.claim(Topic.structures, "In Worlds the trunk's foot stands in a granite plaza, with three sandstone legs outside its wall.", paved && legs == SHIP_FOOT_LEGS.length, Measure.of("legs found", legs));
}

enum int SHIP_DECK_PITCH = 4;
enum int SHIP_HATCH_FIRST = 5;
enum int SHIP_HATCH_LAST = 6;
enum float SHIP_AISLE_NEAR = 6;
enum float SHIP_AISLE_FAR = 18;
enum float SHIP_AISLE_END = 2;

float shipDeckStand(int deck) {
    return SHIP_HUB_FLOOR - (deck - 1) * SHIP_DECK_PITCH + 1;
}

enum float SHIP_COURT_WALK_X = 7.5f;
enum float SHIP_COURT_ENTER = 0.8f;
enum float SHIP_COURT_LEAVE = 23.2f;
enum int SHIP_COURT_MIDDLE = 12;
enum int SHIP_COURT_OPEN = 18;
enum uint MOST_AISLE_STOPS = 5;

bool isAisleBroken(ref Script world, SiteFrame near, int floor) {
    world.game.generateWithin(walk.cellPosition(world, near, 0, floor, SHIP_COURT_MIDDLE), Length(SHIP_COURT_MIDDLE * world.game.blockLength().value));
    return walk.isOf(walk.generatedAt(world, walk.cellPosition(world, near, 0, floor, SHIP_COURT_OPEN)), Material.none) || !walk.isOf(walk.generatedAt(world, walk.cellPosition(world, near, 0, floor + 1, SHIP_COURT_MIDDLE)), Material.none);
}

bool walksAisle(ref Script world, SiteFrame arm, int floor, int from, int to) {
    float y = floor + 1;
    Position[MOST_AISLE_STOPS * SHIP_CABIN_EDGES] stops;
    size_t count = 0;
    foreach (within; from .. to) {
        SiteFrame near = shipPath(world, arm, SHIP_FIRST_CABIN_EDGE + within);
        float first = SHIP_AISLE_NEAR;
        if (within == 0) {
            first = SHIP_AISLE_END;
        }
        if (within == from) {
            world.game.placeAt(walk.columnPosition(world, near, 0, y, first), Length(DOOR_STAND_LIFT));
        }
        if (isAisleBroken(world, near, floor)) {
            Position[MOST_AISLE_STOPS] round = [walk.columnPosition(world, near, 0, y, SHIP_COURT_ENTER), walk.columnPosition(world, near, SHIP_COURT_WALK_X, y, SHIP_COURT_ENTER), walk.columnPosition(world, near, SHIP_COURT_WALK_X, y, SHIP_COURT_MIDDLE), walk.columnPosition(world, near, SHIP_COURT_WALK_X, y, SHIP_COURT_LEAVE), walk.columnPosition(world, near, 0, y, SHIP_COURT_LEAVE)];
            foreach (stop; round) {
                stops[count] = stop;
                count += 1;
            }
        } else {
            stops[count] = walk.columnPosition(world, near, 0, y, first);
            count += 1;
            stops[count] = walk.columnPosition(world, near, 0, y, SHIP_AISLE_FAR);
            count += 1;
        }
    }
    world.wait(walk.SETTLE_SECONDS);
    size_t reached = climb.followStops(world, stops[0 .. count]);
    return reached == count && world.isOnGround();
}

void shipAisles(ref Script world) {
    enterShip(world);
    uint walked = 0;
    uint wanted = 0;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        SiteFrame arm = shipArm(world, ShipFoot.scene, cast(uint) kind);
        int decks = deckCount(cast(CabinKind) kind);
        foreach (deck; 1 .. decks + 1) {
            int floor = deckFloor(cast(CabinKind) kind, deck);
            if (deck == decks) {
                wanted += 2;
                walked += walksAisle(world, arm, floor, 0, SHIP_HATCH_FIRST);
                walked += walksAisle(world, arm, floor, SHIP_HATCH_LAST + 1, SHIP_CABIN_EDGES);
            } else {
                wanted += 1;
                walked += walksAisle(world, arm, floor, 0, SHIP_CABIN_EDGES);
            }
        }
    }
    world.claim(Topic.structures, "Down every deck of a light, a middle and a heavy module a body can walk from one end to the other, through whatever rooms are on it and round any court it opens on. A keel deck is walked on each side of the hatch into its trunk.", walked == wanted, Measure.of("stretches walked", walked), Measure.of("stretches", wanted));
}

enum int SHIP_SIDE_EDGE = 5;
enum float SHIP_SIDE_LANDING_X = 2.5f;
enum float SHIP_SIDE_DOOR_X = 4.5f;
enum float SHIP_SIDE_INSIDE_X = 8;
enum float SHIP_SIDE_Y = 2.5f;
immutable float[SHIP_CABIN_KINDS] SHIP_SIDE_WEIGHTS = [0.7f, 0.85f, 1.2f];

bool walksIntoAnnex(ref Script world, SiteFrame arm, int fromPivot, ref GravityWatch watch) {
    SiteFrame up = tetherUp(world, arm);
    int standing = annexFloor(world.game.world.graph.layout.dimension, fromPivot) + 1;
    world.game.placeAt(trunkSpot(world, up, SHIP_SIDE_LANDING_X, SHIP_SIDE_Y, standing), Length(DOOR_STAND_LIFT));
    world.wait(walk.SETTLE_SECONDS);
    Position[3] stops = [trunkSpot(world, up, SHIP_SIDE_DOOR_X, SHIP_SIDE_Y, standing), trunkSpot(world, up, SHIP_SIDE_INSIDE_X, SHIP_SIDE_Y, standing), trunkSpot(world, up, SHIP_SIDE_LANDING_X, SHIP_SIDE_Y, standing)];
    watch.steps = 0;
    world.hook = StepHook(&watchGravity, &watch);
    size_t reached = climb.followStops(world, stops[]);
    world.hook = StepHook.init;
    return reached == stops.length && world.isOnGround();
}

void shipSideRooms(ref Script world) {
    enterShip(world);
    Graph* graph = &world.game.world.graph;
    uint entered = 0;
    uint bays = 0;
    uint weighed = 0;
    GravityWatch watch;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        SiteFrame arm = shipArm(world, ShipFoot.scene, cast(uint) kind);
        if (walksIntoAnnex(world, arm, SHIP_SIDE_EDGE, watch)) {
            entered += 1;
        }
        if (walksIntoAnnex(world, arm, SHIP_BAY_EDGES[kind], watch)) {
            bays += 1;
        }
        int cells = edgeCells(graph.layout.dimension);
        float one = spokeWeight(world, arm, SHIP_SIDE_EDGE, SHIP_BAY_NEAR_END);
        float other = spokeWeight(world, arm, SHIP_SIDE_EDGE, cells - SHIP_BAY_NEAR_END);
        if (lowerOf(one, other) <= SHIP_SIDE_WEIGHTS[kind] && higherOf(one, other) >= SHIP_SIDE_WEIGHTS[kind]) {
            weighed += 1;
        }
    }
    world.claim(Topic.structures, "Each cable of the Ship has a side room a body can walk into from its stair, on the stretch that passes 0.7 of a ground's weight toward a light module, 0.85 toward a middle one and 1.2 toward a heavy one.", entered == SHIP_CABIN_KINDS && weighed == SHIP_CABIN_KINDS, Measure.of("rooms walked into", entered), Measure.of("at their stated weight", weighed));
    world.claim(Topic.gravity, "Between a cable and the rooms off it down does not swing and weight does not cut: walking from the stair into a side room or a farm bay and back, down turns by less than two degrees and weight changes by less than a fiftieth of a gravity from one step to the next.", entered == SHIP_CABIN_KINDS && bays == SHIP_CABIN_KINDS && watch.mostTurn < MOST_DOWN_TURN && watch.mostWeight < MOST_WEIGHT_STEP, Measure.of("farm bays walked into", bays), Measure.of("largest turn in one step, in degrees", watch.mostTurn), Measure.of("largest change of weight in one step", watch.mostWeight));
}

enum float SHIP_DOOR_AISLE = 0;
enum float SHIP_DOOR_ROOM = 12;
enum float SHIP_DOOR_X = -2.5f;
enum float SHIP_DOOR_NEAR = 2.5f;
enum float SHIP_DOOR_CELLS_IN = 2.5f;
enum int SHIP_STAIR_CELLS_SEEN = 18;
enum size_t MOST_SPOKE_STOPS = 128;
enum float SHIP_SPOKE_MIDDLE = 5;

struct SpokeStops {
    Position[MOST_SPOKE_STOPS] items;
    size_t count;

    void add(Position stop) {
        items[count] = stop;
        count += 1;
    }
}

enum ShipEnd : ubyte {
    near,
    far,
}

SiteFrame spokeAt(ref Script world, SiteFrame arm, ShipEnd end) {
    Graph* graph = &world.game.world.graph;
    final switch (end) {
        case ShipEnd.near:
            return tetherUp(world, arm);
        case ShipEnd.far:
            SiteFrame last = shipPath(world, arm, SHIP_FIRST_CABIN_EDGE + SHIP_CABIN_EDGES - 1);
            SiteFrame past = graph.view.moveToLevel(forwarded(last, 1), 0);
            return graph.view.turnSite(graph.view.turnSite(graph.view.turnSite(past, Turn.right), Turn.right), Turn.pitchUp);
    }
}

void addDoorStops(ref Script world, SiteFrame arm, ShipEnd end, int cellsUp, ref SpokeStops stops) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    int within = 0;
    float room = SHIP_DOOR_ROOM;
    final switch (end) {
        case ShipEnd.near:
            break;
        case ShipEnd.far:
            within = SHIP_CABIN_EDGES - 1;
            room = cells - SHIP_DOOR_ROOM;
            break;
    }
    SiteFrame cabin = shipPath(world, arm, SHIP_FIRST_CABIN_EDGE + within);
    SiteFrame spoke = spokeAt(world, arm, end);
    world.game.placeAt(walk.columnPosition(world, cabin, SHIP_DOOR_AISLE, shipDeckStand(1), room), Length(DOOR_STAND_LIFT));
    world.wait(walk.SETTLE_SECONDS);
    stops.count = 0;
    stops.add(trunkSpot(world, spoke, SHIP_DOOR_X, -SHIP_DOOR_NEAR, SHIP_HUB_FLOOR + 1));
    void stopOn(StairStop at) {
        int stand = SHIP_HUB_FLOOR + at.height + 2;
        SiteFrame level = graph.view.moveToLevel(forwarded(spoke, stand / cells), 0);
        stops.add(walk.columnPosition(world, level, at.x, at.y + SHIP_SPOKE_MIDDLE, stand % cells));
    }
    eachStairStop!stopOn(0, cellsUp);
}

bool walksStops(ref Script world, ref SpokeStops stops, ref GravityWatch watch) {
    watch.steps = 0;
    world.hook = StepHook(&watchGravity, &watch);
    size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
    world.hook = StepHook.init;
    return reached == stops.count && world.isOnGround();
}

enum float SHIP_MOUTH_X = -2.5f;
enum float SHIP_BESIDE_MOUTH_X = -5.5f;
enum float SHIP_MOUTH_ALONG = 20;
enum float SHIP_PAST_MOUTH_ALONG = 11.5f;
enum float SHIP_HUB_ALONG = 6;

void shipDown(ref Script world) {
    enterShip(world);
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    uint doors = 0;
    GravityWatch watch;
    SpokeStops stops;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        SiteFrame arm = shipArm(world, ShipFoot.scene, cast(uint) kind);
        foreach (end; 0 .. ShipEnd.max + 1) {
            addDoorStops(world, arm, cast(ShipEnd) end, SHIP_STAIR_CELLS_SEEN, stops);
            if (walksStops(world, stops, watch)) {
                doors += 1;
            }
        }
    }
    world.claim(Topic.gravity, "Both of a module's doors onto its cables keep down where it is: walking from the top deck through either end of a light, a middle or a heavy module and on up the stair, down turns by less than two degrees and weight changes by less than a fiftieth of a gravity from one step to the next.", doors == 2 * SHIP_CABIN_KINDS && watch.mostTurn < MOST_DOWN_TURN && watch.mostWeight < MOST_WEIGHT_STEP, Measure.of("doors walked through", doors), Measure.of("largest turn in one step, in degrees", watch.mostTurn), Measure.of("largest change of weight in one step", watch.mostWeight));
    SiteFrame arm = shipArm(world, ShipFoot.scene, SHIP_MIDDLE_CABIN);
    Graph* graph = &world.game.world.graph;
    addDoorStops(world, arm, ShipEnd.far, SHIP_TETHER_EDGES * cells, stops);
    SiteFrame back = graph.view.turnSite(graph.view.turnSite(shipBeyond(world, arm), Turn.right), Turn.right);
    float floor = SHIP_HUB_FLOOR + 1;
    stops.add(walk.columnPosition(world, back, SHIP_MOUTH_X, floor, SHIP_MOUTH_ALONG));
    stops.add(walk.columnPosition(world, back, SHIP_BESIDE_MOUTH_X, floor, SHIP_MOUTH_ALONG));
    stops.add(walk.columnPosition(world, back, SHIP_BESIDE_MOUTH_X, floor, SHIP_PAST_MOUTH_ALONG));
    stops.add(walk.columnPosition(world, back, 0, floor, SHIP_HUB_ALONG));
    GravityWatch climbing;
    bool arrived = walksStops(world, stops, climbing);
    float weight = (*graph).ensureGravityAt(world.game.characterState.position).strength;
    world.claim(Topic.gravity, "Up the cable at a module's far end, as up the near one, down never swings: all the way from the top deck into the next hinge it turns by less than two degrees from one step to the next.", arrived && fabs(weight - SHIP_PIVOT_WEIGHT) < SHIP_WEIGHT_AGREES && climbing.mostTurn < MOST_DOWN_TURN && climbing.mostWeight < MOST_WEIGHT_STEP, Measure.of("stops", stops.count), Measure.of("weight where it ended", weight), Measure.of("largest turn in one step, in degrees", climbing.mostTurn), Measure.of("largest change of weight in one step", climbing.mostWeight));
}

enum uint SOWN_SEARCHED = 2187;
enum uint LEAST_SOWN = 2;
enum uint MOST_SOWN_ONE_IN = 81;
enum float SOWN_RELIEF_SLACK = 0.001f;

void shipFound(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SownSearch search = searchSown(world, SOWN_SEARCHED, SOWN_SEARCHED);
    world.claim(Topic.structures, "In Worlds ships' trunks are found now and then: among the ground vertices nearest the start several are the foot of one, and most are not.", search.sown >= LEAST_SOWN && search.sown * MOST_SOWN_ONE_IN < search.searched, Measure.of("ground vertices searched", search.searched), Measure.of("trunk feet among them", search.sown));
    SiteFrame foot = shipGround(world, ShipFoot.found);
    if (!world.isFailed) {
        float lowest = graph.view.ensureReliefAt(foot, ROOT);
        float highest = lowest;
        foreach (neighbor; graph.view.ensureNeighbors(foot)) {
            float relief = graph.view.ensureReliefAt(neighbor, ROOT);
            lowest = lowerOf(lowest, relief);
            highest = higherOf(highest, relief);
        }
        world.claim(Topic.structures, "A ship's trunk stands only on ground of middle height: neither the ground at its foot nor at any vertex an edge from it is as high as a mountain or as deep as a valley.", lowest > -TALL_RELIEF / 2 && highest < TALL_RELIEF / 2, Measure.of("lowest of the five", lowest), Measure.of("highest", highest));
        Array!Material[2] seen;
        foreach (run; 0 .. 2) {
            world.defaultWorld();
            if (run == 1) {
                SiteFrame home = shipHome(world, ShipFoot.found);
                shipGravityAt(world, home, SHIP_CABIN_MIDDLE, SHIP_PROBE_X);
            }
            sampleTrunk(world, ShipFoot.found, seen[run]);
            StructureProblem refused = growthProblem(world.game.world.graph);
            world.check(!refused.isPresent, "%s", refused.text.ptr);
        }
        size_t differing = 0;
        size_t solid = 0;
        foreach (index; 0 .. seen[0].length) {
            if (seen[0].ptr[index] != Material.none) {
                solid += 1;
            }
            if (seen[0].ptr[index] != seen[1].ptr[index]) {
                differing += 1;
            }
        }
        world.claim(Topic.structures, "A trunk found in Worlds comes out the same whether its foot or the ship over it is looked at first.", differing == 0 && solid > 0, Measure.of("cells compared", seen[0].length), Measure.of("solid", solid), Measure.of("cells differing", differing));
        foreach (ref run; seen) {
            run.release();
        }
    }
}

enum float MOST_WEIGHT_STEP = 0.02f;
enum double MOST_DOWN_TURN = 2;

struct GravityWatch {
    Position last;
    Vec3!float up = ZERO_VECTOR;
    float weight = 0;
    float mostWeight = 0;
    double mostTurn = 0;
    uint steps;
}

void watchGravity(ref Script world, void* context) {
    GravityWatch* watch = cast(GravityWatch*) context;
    Graph* graph = &world.game.world.graph;
    Position here = world.game.characterState.position;
    Gravity gravity = (*graph).ensureGravityAt(here);
    if (watch.steps > 0) {
        Shift!float carried = here.local.inverse() * graph.ownView.nodeToNode(graph.slotOf(watch.last.node).value, graph.slotOf(here.node).value) * watch.last.local;
        Vec4!float moved = carried.m * Vec4!float([watch.up.x, watch.up.y, watch.up.z, 0]);
        Vec3!float was = moved.spatial();
        double cosine = clamped(cast(double)(was.dot(gravity.up) / was.magnitude), -1.0, 1.0);
        watch.mostTurn = higherOf(watch.mostTurn, acos(cosine) / RADIANS_PER_DEGREE);
        watch.mostWeight = higherOf(watch.mostWeight, cast(float) fabs(gravity.strength - watch.weight));
    }
    watch.last = here;
    watch.up = gravity.up;
    watch.weight = gravity.strength;
    watch.steps += 1;
}

void shipConnected(ref Script world) {
    enterShip(world);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on the ground outside the trunk's door");
    float started = world.altitude().value;
    double began = world.time.value;
    GravityWatch watch;
    world.hook = StepHook(&watchGravity, &watch);
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.hook = StepHook.init;
    world.wait(walk.SETTLE_SECONDS);
    double minutes = (world.time.value - began) / SECONDS_PER_MINUTE;
    float weight = world.game.world.graph.ensureGravityAt(world.game.characterState.position).strength;
    size_t stops = world.game.world.graph.structures.blueprint.route.length;
    world.claim(Topic.structures, "From the ground a body can walk up the trunk into the keel of a middle module, up through its decks and along its cable to a hinge of the Ship, without ever leaving the world.", reached == stops && world.isOnGround() && weight < SHIP_PIVOT_WEIGHT + SHIP_WEIGHT_AGREES, Measure.of("stops reached", reached), Measure.of("started this high", started), Measure.of("ended this high", world.altitude().value), Measure.of("weight where it ended", weight), Measure.of("minutes the test walker took", minutes));
    world.claim(Topic.gravity, "The Ship's weight never cuts: all the way from the ground to a hinge it changes by less than a fiftieth of a gravity from one step to the next.", watch.mostWeight < MOST_WEIGHT_STEP, Measure.of("largest change in one step", watch.mostWeight));
    world.claim(Topic.gravity, "Down in the Ship never swings: all the way from the ground to a hinge its direction turns by less than two degrees from one step to the next.", watch.mostTurn < MOST_DOWN_TURN, Measure.of("largest turn in one step, in degrees", watch.mostTurn), Measure.of("steps watched", watch.steps));
    world.passage(Place.trunkFoot, Place.trunk, Trip.walked, reached == stops);
    world.passage(Place.trunk, Place.shipPivot, Trip.walked, reached == stops && weight < SHIP_PIVOT_WEIGHT + SHIP_WEIGHT_AGREES);
}

enum int CORNER_CELLS = 9;
enum float DOOR_OUTSIDE_X = -7;
enum int CLIMBED_EDGES = SEAM_FIRST_LANDING;
enum float CLIMBED_SHARE = 0.9f;
enum size_t MOST_SEEN_STOPS = 128;

void shipDefaultClimb(ref Script world) {
    world.defaultWorld();
    Array!Material seen;
    sampleTrunk(world, ShipFoot.found, seen);
    Material tread = world.base.limestone;
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ShipFoot.found), Turn.pitchUp);
    Position[MOST_SEEN_STOPS] stops;
    size_t count = 0;
    foreach (height; 0 .. TRUNK_CHECKED_CELLS) {
        uint cells = 0;
        float sumX = 0;
        float sumY = 0;
        foreach (x; 0 .. TRUNK_CROSS) {
            foreach (y; 0 .. TRUNK_CROSS) {
                if (seen.ptr[(height * TRUNK_CROSS + x) * TRUNK_CROSS + y] == tread) {
                    cells += 1;
                    sumX += TRUNK_SHELL_LOW + x + 0.5f;
                    sumY += TRUNK_SHELL_LOW + y + 0.5f;
                }
            }
        }
        if (cells == CORNER_CELLS && count < MOST_SEEN_STOPS) {
            if (count == 0) {
                world.game.placeAt(trunkSpot(world, up, DOOR_OUTSIDE_X, sumY / cells, 0), Length(DOOR_STAND_LIFT));
            }
            stops[count] = trunkSpot(world, up, sumX / cells, sumY / cells, height + 1);
            count += 1;
        }
    }
    seen.release();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on the ground outside the trunk's door in the default world");
    float started = world.altitude().value;
    size_t reached = climb.followStops(world, stops[0 .. count]);
    world.wait(walk.SETTLE_SECONDS);
    float gained = world.altitude().value - started;
    float wanted = CLIMBED_EDGES * world.game.world.graph.view.edgeOf() * CLIMBED_SHARE;
    bool climbed = count > 0 && reached == count && world.isOnGround() && gained > wanted;
    world.claim(Topic.structures, "In Worlds a body standing outside the trunk's door walks in and climbs its stair.", climbed, Measure.of("landing stops climbed", reached), Measure.of("height gained", gained));
    world.passage(Place.trunkFoot, Place.trunk, Trip.walked, climbed);
}

enum double HIKE_SECONDS = 90;
enum double HIKE_STUCK_SECONDS = 2;
enum double HIKE_DODGE_SECONDS = 1.2;
enum float HIKE_PROGRESS = 0.05f;
enum float HIKE_ARRIVED = 0.2f;

struct Hike {
    double began = 0;
    uint dodges;
    float left = 0;
}

float hikeLeft(ref Script world, Position target) {
    return climb.waypointTo(world, target).horizontal.value;
}

void shipHike(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ShipFoot.found), Turn.pitchUp);
    Position door = trunkSpot(world, up, DOOR_OUTSIDE_X, 0, 1);
    world.wait(walk.SETTLE_SECONDS);
    float away = hikeLeft(world, door);
    float round = edgeCells(graph.layout.dimension) / 2;
    float[2] sides = [round, -round];
    float nearest = float.infinity;
    float across = 0;
    float along = 0;
    foreach (x; sides) {
        foreach (y; sides) {
            float apart = hikeLeft(world, trunkSpot(world, up, x, y, 1));
            if (apart < nearest) {
                nearest = apart;
                across = x;
                along = y;
            }
        }
    }
    Hike hike = Hike(world.time.value, 0, away);
    bool walking = true;
    if (across > 0) {
        walking = hikeTo(world, trunkSpot(world, up, across, along, 1), hike);
    }
    walking = walking && hikeTo(world, trunkSpot(world, up, -round, along, 1), hike);
    walking = walking && hikeTo(world, door, hike);
    float left = hike.left;
    uint dodges = hike.dodges;
    double began = hike.began;
    bool arrived = walking;
    world.claim(Topic.navigation, "In Worlds a body can walk from where it starts to the foot of the ship's trunk, steering at it and round the trunk to its door, jumping what blocks it and stepping aside when stuck.", arrived, Measure.of("distance at the start", away), Measure.of("distance left", left), Measure.of("times it stepped aside", dodges), Measure.of("seconds", world.time.value - began));
    world.passage(Place.worldStart, Place.trunkFoot, Trip.walked, arrived);
}

bool hikeTo(ref Script world, Position door, ref Hike hike) {
    float best = hikeLeft(world, door);
    double progressed = world.time.value;
    uint dodges = hike.dodges;
    double began = hike.began;
    float left = best;
    world.hold(Key.forward);
    while (!world.isFailed && left > HIKE_ARRIVED && world.time.value - began < HIKE_SECONDS) {
        RouteWaypoint toward = climb.waypointTo(world, door);
        left = toward.horizontal.value;
        if (left < best - HIKE_PROGRESS) {
            best = left;
            progressed = world.time.value;
        }
        if (world.time.value - progressed > HIKE_STUCK_SECONDS) {
            Key side = Key.left;
            if (dodges % 4 >= 2) {
                side = Key.right;
            }
            world.press(HIKE_DODGE_SECONDS, side, Key.forward, Key.jump);
            world.hold(Key.forward);
            dodges += 1;
            progressed = world.time.value;
        } else {
            world.look(toward.yaw, degrees(0));
            world.release(Key.jump);
            if (world.isOnGround() && world.horizontalSpeed().value < walk.BLOCKED_SPEED) {
                world.hold(Key.jump);
            }
            world.step();
        }
    }
    world.releaseAll();
    hike.dodges = dodges;
    hike.left = left;
    return !(left > HIKE_ARRIVED);
}

void shipDefaultWorld(ref Script world) {
    enterShip(world);
    Array!Material walked;
    sampleTrunk(world, ShipFoot.scene, walked);
    world.defaultWorld();
    Array!Material found;
    sampleTrunk(world, ShipFoot.found, found);
    size_t differing = 0;
    foreach (index; 0 .. walked.length) {
        if (walked.ptr[index] != found.ptr[index]) {
            differing += 1;
        }
    }
    SiteFrame home = shipHome(world, ShipFoot.found);
    Maybe!uint keel = cabinKindOf(shipGravityAt(world, home, SHIP_CABIN_MIDDLE, SHIP_PROBE_X));
    float pivot = shipGravityAt(world, home, 0, SHIP_PROBE_X).strength;
    world.claim(Topic.structures, "The trunk and the Ship are in Worlds itself: the trunk nearest where the world starts is the same block for block as the one the test walker climbs, and a middle module and its hinge hang over it.", differing == 0 && walked.length == TRUNK_SAMPLES && keel.exists && keel.value == 1 && fabs(pivot - SHIP_PIVOT_WEIGHT) < SHIP_WEIGHT_AGREES, Measure.of("cells compared", walked.length), Measure.of("cells differing", differing), Measure.of("weight at the hinge", pivot));
    walked.release();
    found.release();
}

enum float SHIP_PIVOT_ROOM_X = -6.5f;
enum float SHIP_PIVOT_ROOM_Y = 5.5f;
enum float SHIP_PIVOT_ROOM_ALONG = 13.5f;

void shipPivotRooms(ref Script world) {
    enterShip(world);
    Material[3] marks = [world.base.glass, world.base.woodPlanks, Material.none];
    Graph* graph = &world.game.world.graph;
    SiteFrame heading = shipHome(world, ShipFoot.scene);
    uint[marks.length] seen;
    foreach (turned; 0 .. SHIP_PIVOT_TURNS) {
        if (cabinKindOf(shipGravityAt(world, heading, SHIP_CABIN_MIDDLE, SHIP_PROBE_X)).exists) {
            Position at = walk.columnPosition(world, heading, SHIP_PIVOT_ROOM_X, SHIP_PIVOT_ROOM_Y, SHIP_PIVOT_ROOM_ALONG);
            world.game.generateWithin(at, Length(world.game.blockLength().value));
            Maybe!Material held = walk.generatedAt(world, at);
            foreach (index, material; marks) {
                if (walk.isOf(held, material)) {
                    seen[index] += 1;
                }
            }
        }
        heading = graph.view.turnSite(heading, Turn.right);
    }
    world.claim(Topic.structures, "Each of the three arms of the hinge over the trunk is furnished differently, as a reactor deck, a catch station and a bearing housing: at one and the same spot the first has the glass of its conversion bay, the second a wooden rack and the third nothing.", seen[0] == 1 && seen[1] == 1 && seen[2] == 1, Measure.of("arms with glass there", seen[0]), Measure.of("with a rack", seen[1]), Measure.of("with nothing", seen[2]));
}

enum int SHIP_DOOR_DECK = 2;
enum int SHIP_DOOR_EDGE = 10;
enum float SHIP_DOOR_ALONG = 4;
enum float SHIP_CORRIDOR_X = 0.5f;
enum float SHIP_COMPARTMENT_X = 7;
enum double SHIP_DOOR_PUSH_SECONDS = 1.5;
enum float SHIP_DOOR_PASSED = 0.12f;
enum double SHIP_DOOR_LOOK_DOWN = 10;

float pushToward(ref Script world, Position target) {
    world.look(climb.waypointTo(world, target).yaw, degrees(0));
    world.press(SHIP_DOOR_PUSH_SECONDS, Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    return climb.waypointTo(world, target).horizontal.value;
}

void shipDoors(ref Script world) {
    enterShip(world);
    Graph* graph = &world.game.world.graph;
    SiteFrame near = shipPath(world, shipArm(world, ShipFoot.scene, 1), SHIP_DOOR_EDGE);
    float y = shipDeckStand(SHIP_DOOR_DECK);
    Position corridor = walk.columnPosition(world, near, SHIP_CORRIDOR_X, y, SHIP_DOOR_ALONG);
    Position inside = walk.columnPosition(world, near, SHIP_COMPARTMENT_X, y, SHIP_DOOR_ALONG);
    world.game.placeAt(corridor, Length(DOOR_STAND_LIFT));
    world.wait(walk.SETTLE_SECONDS);
    float shut = pushToward(world, inside);
    Maybe!Material faced = world.targetMaterial();
    world.check(walk.isOf(faced, world.blocks.door), "pushing at the compartment from the corridor does not end facing its door");
    bool used = world.interact();
    world.step();
    float opened = pushToward(world, inside);
    world.claim(Topic.movement, "A closed door stops a body, and using it opens the whole door, which a body then walks through.", used && shut > SHIP_DOOR_PASSED && opened < shut - SHIP_DOOR_PASSED / 2, Measure.of("short of the far side with it shut", shut), Measure.of("with it open", opened));
}

void shipPowerRooms(ref Script world) {
    enterShip(world);
    uint rooms = 0;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        SiteFrame arm = shipArm(world, ShipFoot.scene, cast(uint) kind);
        uint found = 0;
        foreach (layout; [Layout.ahead, Layout.swapped]) {
            PowerRoom room = PowerRoom(shipPath(world, arm, SHIP_FIRST_CABIN_EDGE + plannedEdge(layout, SHIP_POWER_WITHIN[kind])), deckFloor(cast(CabinKind) kind, SHIP_POWER_DECKS[kind]));
            if (isPowerRoom(world, room)) {
                found += 1;
            }
        }
        if (found == 1) {
            rooms += 1;
        }
    }
    world.claim(Topic.structures, "Each module of the Ship has a power room with a lever, a wire and signal lamps on its wall.", rooms == SHIP_CABIN_KINDS, Measure.of("modules with such a wall", rooms));
}

enum uint SHIP_MIDDLE_CABIN = 1;

struct PowerRoom {
    SiteFrame near;
    float deck;
}

BlockSpot powerBlock(ref Script world, PowerRoom room, float rise, float along) {
    Position at = walk.columnPosition(world, room.near, SHIP_POWER_X, room.deck + rise, along);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    Maybe!BlockSpot spot = spotAt(world.game, at);
    world.check(spot.exists, "found no block where the power room's wall should be");
    if (spot.exists) {
        return spot.value;
    } else {
        return BlockSpot.init;
    }
}

bool isPowerRoom(ref Script world, PowerRoom room) {
    BlockSpot lever = powerBlock(world, room, SHIP_POWER_RISE, SHIP_LEVER_ALONG);
    BlockSpot wire = powerBlock(world, room, SHIP_POWER_RISE, SHIP_LAMP_ALONG);
    BlockSpot lamp = powerBlock(world, room, SHIP_LAMP_RISE, SHIP_LAMP_ALONG);
    return !world.isFailed && heldAt(world, lever) == world.blocks.lever && heldAt(world, wire) == world.blocks.thickWire && heldAt(world, lamp) == world.blocks.signalLamp;
}

PowerRoom powerRoomOf(ref Script world) {
    SiteFrame arm = shipArm(world, ShipFoot.scene, SHIP_MIDDLE_CABIN);
    return PowerRoom(shipPath(world, arm, SHIP_FIRST_CABIN_EDGE + SHIP_POWER_WITHIN[SHIP_MIDDLE_CABIN]), deckFloor(CabinKind.middle, SHIP_POWER_DECKS[SHIP_MIDDLE_CABIN]));
}

enum double SHIP_LAMP_SECONDS = 0.5;

void shipPowerLever(ref Script world) {
    enterShip(world);
    PowerRoom room = powerRoomOf(world);
    BlockSpot lever = powerBlock(world, room, SHIP_POWER_RISE, SHIP_LEVER_ALONG);
    BlockSpot lamp = powerBlock(world, room, SHIP_LAMP_RISE, SHIP_LAMP_ALONG);
    bool dark = heldAt(world, lamp) == world.blocks.signalLamp;
    turnAt(world, lever);
    world.wait(SHIP_LAMP_SECONDS);
    bool lit = heldAt(world, lamp) == world.blocks.signalLampLit;
    turnAt(world, lever);
    world.wait(SHIP_LAMP_SECONDS);
    bool darkAgain = heldAt(world, lamp) == world.blocks.signalLamp;
    world.link(Topic.structures, Topic.signals, "The circuit in a power room of the Ship is an ordinary one: its lever lights the lamps wired to it and puts them out again.", dark && lit && darkAgain, Measure.of("dark at first", dark), Measure.of("lit by the lever", lit), Measure.of("dark again", darkAgain));
}

struct ShipPivot {
    SiteFrame site;
    uint hasParent;
}

void shipLattice(ref Script world) {
    enterShip(world);
    Graph* graph = &world.game.world.graph;
    ShipPivot[SHIP_PIVOTS_CHECKED * SHIP_CABIN_KINDS] pivots;
    pivots[0] = ShipPivot(shipHome(world, ShipFoot.scene), 0);
    size_t count = 1;
    size_t next = 0;
    uint threeKinds = 0;
    uint joined = 0;
    uint modules = 0;
    while (next < SHIP_PIVOTS_CHECKED && next < count && !world.isFailed) {
        ShipPivot pivot = pivots[next];
        next += 1;
        uint[SHIP_CABIN_KINDS] seen;
        uint arms = 0;
        SiteFrame heading = pivot.site;
        foreach (turned; 0 .. 4) {
            SiteFrame arm = heading;
            heading = graph.view.turnSite(heading, Turn.right);
            Maybe!uint kind = cabinKindOf(shipGravityAt(world, arm, SHIP_CABIN_MIDDLE, SHIP_PROBE_X));
            if (kind.exists) {
                arms += 1;
                seen[kind.value] += 1;
                if (!(pivot.hasParent == 1 && turned == 2)) {
                    SiteFrame far = shipBeyond(world, arm);
                    Gravity end = shipGravityAt(world, arm, SHIP_LINK_EDGES - 1, SHIP_PIVOT_PROBE);
                    modules += 1;
                    if (end.hold == Hold.declared && fabs(end.strength - SHIP_PIVOT_WEIGHT) < SHIP_WEIGHT_AGREES) {
                        joined += 1;
                    }
                    if (count < pivots.length) {
                        pivots[count] = ShipPivot(far, 1);
                        count += 1;
                    }
                }
            }
        }
        if (arms == SHIP_CABIN_KINDS && seen[0] == 1 && seen[1] == 1 && seen[2] == 1) {
            threeKinds += 1;
        }
    }
    world.claim(Topic.structures, "Every hinge of the Ship within four links of the one over the trunk holds one light, one middle and one heavy module, at weights 1.0, 1.4 and 1.8, or each of those times (43/45) squared in a module that turns in 45 seconds.", next == SHIP_PIVOTS_CHECKED && threeKinds == next, Measure.of("hinges visited", next), Measure.of("holding one of each", threeKinds));
    world.claim(Topic.structures, "Every module of the Ship hangs between two hinges, a link of 28 edges apart, and a hinge weighs a fiftieth of the ground's weight.", modules > 0 && joined == modules, Measure.of("links followed", modules), Measure.of("ending in a hinge", joined));
}

struct SlowCabin {
    SiteFrame arm;
    uint kind;
}

Maybe!SlowCabin slowCabin(ref Script world, uint wanted) {
    Graph* graph = &world.game.world.graph;
    ShipPivot[SHIP_PIVOTS_CHECKED * SHIP_CABIN_KINDS] pivots;
    pivots[0] = ShipPivot(shipHome(world, ShipFoot.scene), 0);
    size_t count = 1;
    size_t next = 0;
    Maybe!SlowCabin found;
    while (next < SHIP_PIVOTS_CHECKED && next < count && !found.exists && !world.isFailed) {
        ShipPivot pivot = pivots[next];
        next += 1;
        SiteFrame heading = pivot.site;
        foreach (turned; 0 .. SHIP_PIVOT_TURNS) {
            SiteFrame arm = heading;
            heading = graph.view.turnSite(heading, Turn.right);
            Gravity inside = shipGravityAt(world, arm, SHIP_CABIN_MIDDLE, SHIP_PROBE_X);
            Maybe!uint kind = cabinKindOf(inside);
            if (kind.exists && !(pivot.hasParent == 1 && turned == SHIP_BACK_TURNS)) {
                if (!found.exists && kind.value == wanted && isSlowCabinWeight(inside.strength, kind.value)) {
                    found = Maybe!SlowCabin.of(SlowCabin(arm, kind.value));
                }
                shipGravityAt(world, arm, SHIP_LINK_EDGES - 1, SHIP_PIVOT_PROBE);
                if (count < pivots.length) {
                    pivots[count] = ShipPivot(shipBeyond(world, arm), 1);
                    count += 1;
                }
            }
        }
    }
    world.check(found.exists, "no module of kind %u within %zu pivots turns in 45 seconds", wanted, next);
    return found;
}

enum size_t MOST_TRUNK_BANDS = 7;
immutable uint[SHIP_CABIN_KINDS] BANDS_OF_KIND = [7, 4, 1];
immutable float[MOST_TRUNK_BANDS][SHIP_CABIN_KINDS] BAND_WEIGHTS = [
    [0.3f, 0.4f, 0.5f, 0.6f, 0.7f, 0.8f, 0.9f],
    [1.1f, 1.2f, 1.3f, 1.4f, 0, 0, 0],
    [1.9f, 0, 0, 0, 0, 0, 0],
];

enum int SHIP_TRUNK_WALL = 5;
enum int SHIP_BAND_GENERATE_EVERY = 8;
enum float SHIP_BAND_PROBE = 2.5f;
enum float SHIP_BAND_MIDDLE = 0.5f;
enum float SHIP_LEAST_SHORT = 0.001f;

bool isOnTrunkWall(int x, int y) {
    return x == -SHIP_TRUNK_WALL || x == SHIP_TRUNK_WALL - 1 || y == -SHIP_TRUNK_WALL || y == SHIP_TRUNK_WALL - 1;
}

void readSlowBands(ref Script world, SlowCabin cabin) {
    Graph* graph = &world.game.world.graph;
    SiteFrame keel = shipPath(world, cabin.arm, SHIP_KEEL_EDGE);
    SiteFrame down = graph.view.turnSite(keel, Turn.pitchDown);
    SiteFrame bottom = down;
    int cells = edgeCells(graph.layout.dimension);
    foreach (edge; 1 .. TRUNK_LANDINGS + 1) {
        bottom = graph.view.moveToLevel(forwarded(down, edge), 0);
        (*graph).ensureGravityAt(walk.columnPosition(world, bottom, SHIP_PROBE_X, SHIP_PROBE_Y, SHIP_PROBE_X));
    }
    SiteFrame up = graph.view.turnSite(graph.view.turnSite(bottom, Turn.pitchUp), Turn.pitchUp);
    uint expected = BANDS_OF_KIND[cabin.kind];
    uint found = 0;
    float nearestShort = 0;
    float most = 0;
    float apart = 0;
    Material band = world.content.laid.ship.gravityGauge;
    foreach (height; 1 .. TRUNK_LANDINGS * cells) {
        SiteFrame level = graph.view.moveToLevel(forwarded(up, height / cells), 0);
        int z = height % cells;
        if (height % SHIP_BAND_GENERATE_EVERY == 1) {
            world.game.generateWithin(walk.cellPosition(world, level, 0, 0, z + SHIP_BAND_GENERATE_EVERY / 2), Length(SHIP_BAND_GENERATE_EVERY * world.game.blockLength().value));
        }
        foreach (x; -SHIP_TRUNK_WALL .. SHIP_TRUNK_WALL) {
            foreach (y; -SHIP_TRUNK_WALL .. SHIP_TRUNK_WALL) {
                Maybe!Material held;
                if (isOnTrunkWall(x, y)) {
                    held = walk.generatedAt(world, walk.cellPosition(world, level, x, y, z));
                }
                if (held.exists && held.value == band && found < MOST_TRUNK_BANDS) {
                    Maybe!BlockSpot spot = spotAt(world.game, walk.cellPosition(world, level, x, y, z));
                    Maybe!float reading;
                    if (spot.exists) {
                        reading = weightAt(world.game, spot.value);
                    }
                    world.check(reading.exists, "a weight band on the trunk reads nothing");
                    if (reading.exists) {
                        float weighed = (*graph).ensureGravityAt(walk.columnPosition(world, level, SHIP_BAND_PROBE, SHIP_BAND_PROBE, z + SHIP_BAND_MIDDLE)).strength;
                        float lacking = BAND_WEIGHTS[cabin.kind][found] - reading.value;
                        found += 1;
                        nearestShort = lacking;
                        most = higherOf(most, lacking);
                        apart = higherOf(apart, fabsf(reading.value - weighed));
                    }
                }
            }
        }
    }
    world.claim(Topic.structures, "A weight band reads the weight where it stands, so under a module that turns in 45 s it reads short of the tenth it was painted at, the most in the band nearest the module.", found == expected && nearestShort > SHIP_LEAST_SHORT && !(nearestShort < most) && apart < SHIP_WEIGHT_AGREES, Measure.of("kind of module", cabin.kind), Measure.of("bands on its trunk", expected), Measure.of("read", found), Measure.of("nearest the module short by", nearestShort), Measure.of("shortest by", most), Measure.of("farthest from the weight there", apart));
}

void shipSlowBands(ref Script world) {
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        enterShip(world);
        Maybe!SlowCabin cabin = slowCabin(world, cast(uint) kind);
        if (cabin.exists) {
            readSlowBands(world, cabin.value);
        }
    }
}

enum uint SHIP_NEAR_LINKS = 6;
enum uint SHIP_FAR_LINKS = 12;
enum double SHIP_MOST_GROWTH = 3;

uint modulesAround(ref Script world, SiteFrame pivot) {
    Graph* graph = &world.game.world.graph;
    uint[SHIP_CABIN_KINDS] seen;
    SiteFrame heading = pivot;
    uint arms = 0;
    foreach (turned; 0 .. SHIP_PIVOT_TURNS) {
        Maybe!uint kind = cabinKindOf(shipGravityAt(world, heading, SHIP_CABIN_MIDDLE, SHIP_PROBE_X));
        if (kind.exists) {
            seen[kind.value] += 1;
            arms += 1;
        }
        heading = graph.view.turnSite(heading, Turn.right);
    }
    if (arms == SHIP_CABIN_KINDS && seen[0] == 1 && seen[1] == 1 && seen[2] == 1) {
        return 1;
    } else {
        return 0;
    }
}

void shipEndless(ref Script world) {
    enterShip(world);
    Graph* graph = &world.game.world.graph;
    SiteFrame pivot = shipHome(world, ShipFoot.scene);
    size_t before = graph.structures.blueprint.placed.brushes.length;
    size_t near = 0;
    uint whole = 0;
    foreach (link; 0 .. SHIP_FAR_LINKS) {
        uint arrived = 0;
        if (link > 0) {
            arrived = 1;
        }
        SiteFrame arm = onwardArm(world, pivot, cast(Branch)(link % 2), arrived);
        pivot = shipBeyond(world, arm);
        shipGravityAt(world, arm, SHIP_LINK_EDGES - 1, SHIP_PIVOT_PROBE);
        whole += modulesAround(world, pivot);
        if (link + 1 == SHIP_NEAR_LINKS) {
            near = graph.structures.blueprint.placed.brushes.length - before;
        }
    }
    size_t far = graph.structures.blueprint.placed.brushes.length - before;
    world.claim(Topic.structures, "The Ship goes on as far as it is followed: twelve links out from the hinge over the trunk, every hinge passed still holds one module of each kind, and twice the way has laid less than three times as many blocks' worth of brushes, though the Ship branches at every hinge.", whole == SHIP_FAR_LINKS && near > 0 && far < SHIP_MOST_GROWTH * near, Measure.of("hinges holding one of each", whole), Measure.of("brushes laid in six links", near), Measure.of("brushes laid in twelve", far));
}

enum uint SHIP_ORDER_LINKS = 4;
enum int SHIP_ORDER_EDGES = 6;

void followShip(ref Script world, Branch branch, ref Array!Material into) {
    Graph* graph = &world.game.world.graph;
    SiteFrame pivot = shipHome(world, ShipFoot.scene);
    SiteFrame arm = pivot;
    foreach (link; 0 .. SHIP_ORDER_LINKS) {
        uint arrived = 0;
        if (link > 0) {
            arrived = 1;
        }
        arm = onwardArm(world, pivot, branch, arrived);
        pivot = shipBeyond(world, arm);
    }
    int cells = edgeCells(graph.layout.dimension);
    foreach (edge; SHIP_CABIN_MIDDLE - SHIP_ORDER_EDGES / 2 .. SHIP_CABIN_MIDDLE + SHIP_ORDER_EDGES / 2) {
        SiteFrame near = shipPath(world, arm, edge);
        world.game.generateWithin(walk.cellPosition(world, near, 0, 0, cells / 2), Length(cells * world.game.blockLength().value));
        foreach (x; -cells / 2 .. cells / 2) {
            foreach (y; -cells / 2 .. cells / 2) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, near, x, y, cells / 2));
                if (held.exists) {
                    into.append(held.value);
                } else {
                    into.append(Material.none);
                }
            }
        }
    }
}

void shipOrder(ref Script world) {
    Array!Material[2][2] seen;
    foreach (run; 0 .. 2) {
        enterShip(world);
        foreach (visit; 0 .. 2) {
            size_t branch = (visit + run) % 2;
            followShip(world, cast(Branch) branch, seen[run][branch]);
        }
    }
    size_t compared = 0;
    size_t differing = 0;
    size_t solid = 0;
    foreach (branch; 0 .. 2) {
        foreach (index; 0 .. seen[0][branch].length) {
            compared += 1;
            if (seen[0][branch].ptr[index] != Material.none) {
                solid += 1;
            }
            if (seen[0][branch].ptr[index] != seen[1][branch].ptr[index]) {
                differing += 1;
            }
        }
    }
    foreach (ref run; seen) {
        foreach (ref branch; run) {
            branch.release();
        }
    }
    world.claim(Topic.structures, "The Ship comes out the same in whatever order it is explored: two modules four links out along different branches are the same block for block whichever is visited first.", differing == 0 && solid > 0, Measure.of("cells compared", compared), Measure.of("cells that are not air", solid), Measure.of("cells differing", differing));
}

enum int SHIP_TRUNK_CELLS_UNDER = 12;
enum size_t MOST_TRUNK_STOPS = 800;
enum double SHIP_OUT_SECONDS = 2;
enum int SHIP_GROUND_AWAY = 1;
enum int SHIP_GROUND_LOW = -28;
enum int SHIP_GROUND_HIGH = 4;
enum double SHIP_MONU_WEIGHT = 2.0;

void shipOtherTrunk(ref Script world) {
    enterShip(world);
    Graph* graph = &world.game.world.graph;
    SiteFrame up = otherTrunkUp(world, ShipFoot.scene, SHIP_HEAVY);
    int cells = edgeCells(graph.layout.dimension);
    int top = TRUNK_LANDINGS * cells - SHIP_TRUNK_CELLS_UNDER;
    Material deck = world.base.concrete;
    Material foot = world.base.gabbro;
    Position[MOST_TRUNK_STOPS] stops;
    size_t count = 0;
    int level = trunkFoot(world, up);
    foreach_reverse (height; level .. top - 1) {
        SiteFrame near = graph.view.moveToLevel(forwarded(up, floorDiv(height, cells)), 0);
        int z = floorMod(height, cells);
        world.game.generateWithin(walk.cellPosition(world, near, 0, 0, z), Length(TRUNK_CROSS * world.game.blockLength().value));
        uint treads = 0;
        float sumX = 0;
        float sumY = 0;
        foreach (x; TRUNK_SHELL_LOW + 1 .. TRUNK_SHELL_HIGH) {
            foreach (y; TRUNK_SHELL_LOW + 1 .. TRUNK_SHELL_HIGH) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, near, x, y, z));
                if (held.exists && (held.value == deck || held.value == foot)) {
                    treads += 1;
                    sumX += x + 0.5f;
                    sumY += y + 0.5f;
                }
            }
        }
        if (treads == CORNER_CELLS && count < MOST_TRUNK_STOPS) {
            stops[count] = trunkSpot(world, up, sumX / treads, sumY / treads, height + 1);
            count += 1;
        }
    }
    world.check(count > 0, "found no stair in the heavy module's trunk");
    if (!world.isFailed) {
        world.live();
        world.game.placeAt(stops[0], Length(DOOR_STAND_LIFT));
        world.wait(walk.SETTLE_SECONDS);
        size_t reached = climb.followStops(world, stops[1 .. count]);
        world.wait(walk.SETTLE_SECONDS);
        bool down = reached == count - 1 && world.isOnGround();
        float weight = (*graph).ensureGravityAt(world.game.characterState.position).strength;
        Position door = trunkSpot(world, up, DOOR_OUTSIDE_X, SHIP_DOOR_Y, level);
        Position beyond = trunkSpot(world, up, SHIP_OUT_X, SHIP_DOOR_Y, level);
        if (down) {
            foreach (target; [door, beyond]) {
                world.look(climb.waypointTo(world, target).yaw, degrees(0));
                world.press(SHIP_OUT_SECONDS, Key.forward);
            }
        }
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        const(char)[] under = walk.nameOf(world, below);
        Gravity outside = (*graph).ensureGravityAt(world.game.characterState.position);
        bool offPlaza = !walk.isOf(below, foot) && !walk.isOf(below, world.content.laid.ship.hull);
        bool stood = world.isOnGround() && offPlaza && outside.hold == Hold.pulled && fabs(outside.strength - SHIP_MONU_WEIGHT) < SHIP_WEIGHT_AGREES;
        world.claim(Topic.structures, "The trunk under a module that is not over the starting ground comes down on a ground of its own: a body walks from the top of a heavy module's trunk to its bottom and out of the door, and stands there on a moon that pulls twice as hard as the starting ground.", down && stood, Measure.of("stairs walked down", reached), Measure.of("stairs", count - 1), Measure.of("weight inside at the bottom", weight), Measure.of("pull outside", outside.strength), Measure.of("standing on", under));
        if (down && stood) {
            world.passage(Place.otherTrunk, Place.otherGround, Trip.walked, true);
        }
    }
}

void groundSample(ref Script world, SiteFrame up, ref Array!Material into) {
    Graph* graph = &world.game.world.graph;
    SiteFrame along = graph.view.turnSite(up, Turn.pitchDown);
    SiteFrame away = graph.view.moveToLevel(forwarded(along, SHIP_GROUND_AWAY), 0);
    SiteFrame there = graph.view.turnSite(away, Turn.pitchUp);
    int cells = edgeCells(graph.layout.dimension);
    world.game.generateWithin(walk.cellPosition(world, there, 0, 0, 0), Length(cells * world.game.blockLength().value));
    foreach (x; -cells / 2 .. cells / 2) {
        foreach (y; -cells / 2 .. cells / 2) {
            foreach (z; SHIP_GROUND_LOW .. SHIP_GROUND_HIGH) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, there, x, y, z));
                if (held.exists) {
                    into.append(held.value);
                } else {
                    into.append(Material.none);
                }
            }
        }
    }
}

void shipOtherOrder(ref Script world) {
    Array!Material[2] seen;
    foreach (run; 0 .. 2) {
        enterShip(world);
        SiteFrame up = otherTrunkUp(world, ShipFoot.scene, SHIP_HEAVY);
        if (run == 1) {
            Graph* graph = &world.game.world.graph;
            int cells = edgeCells(graph.layout.dimension);
            foreach_reverse (edge; 0 .. TRUNK_LANDINGS) {
                (*graph).ensureGravityAt(walk.columnPosition(world, graph.view.moveToLevel(forwarded(up, edge), 0), TRUNK_STAND_X, TRUNK_STAND_X, cells / 2));
            }
        }
        groundSample(world, up, seen[run]);
        StructureProblem refused = growthProblem(world.game.world.graph);
        world.check(!refused.isPresent, "%s", refused.text.ptr);
    }
    size_t differing = 0;
    size_t solid = 0;
    size_t air = 0;
    foreach (index; 0 .. seen[0].length) {
        if (seen[0].ptr[index] != Material.none) {
            solid += 1;
        } else {
            air += 1;
        }
        if (seen[0].ptr[index] != seen[1].ptr[index]) {
            differing += 1;
        }
    }
    world.claim(Topic.structures, "A ground at the bottom of a trunk comes out the same whether it is the first thing looked at or is reached by way of the trunk.", differing == 0 && solid > 0 && air > 0, Measure.of("cells compared", seen[0].length), Measure.of("solid", solid), Measure.of("air", air), Measure.of("cells differing", differing));
    foreach (ref run; seen) {
        run.release();
    }
}

enum int SKY_BESIDE = 4;

MaterialSet skyStuff(ref const Script world) {
    const(ShipBlocks)* ship = &world.content.laid.ship;
    return ship.auroraSet().including(ship.cloud).including(ship.haze).including(ship.ringIce);
}

struct SkyFound {
    uint within;
    uint beside;
}

bool isInShell(int cell) {
    return cell >= TRUNK_SHELL_LOW && cell <= TRUNK_SHELL_HIGH;
}

SkyFound skyAlong(ref Script world, SiteFrame up) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    MaterialSet sky = skyStuff(world);
    float reach = (TRUNK_CROSS + 2 * SKY_BESIDE) * world.game.blockLength().value;
    SkyFound found;
    foreach (height; 0 .. TRUNK_LANDINGS * cells - SHIP_TRUNK_CELLS_UNDER) {
        SiteFrame near = graph.view.moveToLevel(forwarded(up, height / cells), 0);
        world.game.generateWithin(walk.cellPosition(world, near, 0, 0, height % cells), Length(reach));
        foreach (x; TRUNK_SHELL_LOW - SKY_BESIDE .. TRUNK_SHELL_HIGH + SKY_BESIDE + 1) {
            foreach (y; TRUNK_SHELL_LOW - SKY_BESIDE .. TRUNK_SHELL_HIGH + SKY_BESIDE + 1) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, near, x, y, height % cells));
                if (held.exists && sky.has(held.value)) {
                    if (isInShell(x) && isInShell(y)) {
                        found.within += 1;
                    } else {
                        found.beside += 1;
                    }
                }
            }
        }
    }
    return found;
}

enum uint MOST_SKY_TRUNKS = 12;

void shipThroughSky(uint kind)(ref Script world) {
    enterShip(world);
    SiteFrame pivot = shipHome(world, ShipFoot.scene);
    SkyFound found;
    uint trunks = 0;
    while (!world.isFailed && found.beside == 0 && trunks < MOST_SKY_TRUNKS) {
        SiteFrame arm = cabinArm(world, pivot, kind);
        found = skyAlong(world, trunkUpFrom(world, arm));
        trunks += 1;
        pivot = shipBeyond(world, onwardArm(world, shipBeyond(world, arm), Branch.first, 1));
    }
    world.claim(Topic.structures, "What hangs in a moon's sky stops at the Ship: a trunk that goes up through clouds or aurora has none of it in its walls or in its shaft, though they touch it outside.", found.within == 0 && found.beside > 0, Measure.of("kind of module over it", kind), Measure.of("trunks looked along", trunks), Measure.of("blocks of sky inside the last", found.within), Measure.of("within four blocks outside it", found.beside));
}

enum int MAST_WINDOW_X = 4;
enum int MAST_WINDOW_Y = -1;
enum int MAST_WINDOW_FIRST_LANDING = 5;
enum int MAST_LANDINGS_LOOKED = LANDINGS;
enum int MAST_BUTTRESS_X = 5;
enum int MAST_RAIL_X = 10;
immutable int[4] MAST_RAIL_TRACKS = [-8, -5, 4, 7];

bool isBlockUp(ref Script world, SiteFrame up, int x, int y, int height, Material material) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    int edge = height / cells;
    int z = height % cells;
    if (z < 0) {
        edge -= 1;
        z += cells;
    }
    SiteFrame level = graph.view.moveToLevel(forwarded(up, edge), 0);
    return isMadeOf(world, walk.cellPosition(world, level, x, y, z), material);
}

uint windowedLandings(ref Script world, SiteFrame up, int first, int past) {
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    uint windowed = 0;
    foreach (landing; first .. past) {
        uint glazed = 0;
        foreach (z; 0 .. cells) {
            if (isBlockUp(world, up, MAST_WINDOW_X, MAST_WINDOW_Y, (landing - 1) * cells + z, world.base.glass)) {
                glazed += 1;
            }
        }
        if (glazed > 0) {
            windowed += 1;
        }
    }
    return windowed;
}

void shipMast(ref Script world) {
    enterShip(world);
    SiteFrame monu = otherTrunkUp(world, ShipFoot.scene, SHIP_HEAVY);
    uint low = windowedLandings(world, monu, 1, MAST_WINDOW_FIRST_LANDING);
    uint high = windowedLandings(world, monu, MAST_WINDOW_FIRST_LANDING, MAST_LANDINGS_LOOKED);
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    bool buttressed = isBlockUp(world, monu, MAST_BUTTRESS_X, 0, cells, world.base.gabbro);
    uint rails = 0;
    int foot = trunkFoot(world, monu);
    foreach (track; MAST_RAIL_TRACKS) {
        if (isBlockUp(world, monu, MAST_RAIL_X, track, foot - 1, world.base.steel)) {
            rails += 1;
        }
    }
    enterShip(world);
    SiteFrame ochre = otherTrunkUp(world, ShipFoot.scene, SHIP_LIGHT);
    uint elsewhere = windowedLandings(world, ochre, 1, MAST_WINDOW_FIRST_LANDING);
    world.claim(Topic.structures, "A Monu trunk's foot, the Mast, has no windows below landing 5, and has dark stone buttresses and four rails set in its paving.", low == 0 && high == MAST_LANDINGS_LOOKED - MAST_WINDOW_FIRST_LANDING && buttressed && rails == MAST_RAIL_TRACKS.length && elsewhere > 0, Measure.of("windowed landings under 5 on the Mast", low), Measure.of("windowed landings from 5 up", high), Measure.of("rails found", rails), Measure.of("windowed landings under 5 on an Ochre trunk", elsewhere));
}
