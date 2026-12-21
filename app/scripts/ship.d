module app.scripts.ship;

import core.stdc.math : acos, atan2, fabs, fabsf;
import app.script : Script, StepHook, degrees, materialNamed;
import app.scripts.claims : Measure, Place, Topic, Way, claim, link, passage;
import climb = app.scripts.climb;
import app.scripts.tests : Branch, DOOR_STAND_LIFT, SECONDS_PER_MINUTE, SHIP_BACK_TURNS, SHIP_CABIN_EDGES, SHIP_CABIN_KINDS, SHIP_CABIN_MIDDLE, SHIP_DOOR_Y, SHIP_FIRST_CABIN_EDGE, SHIP_HEAVY, SHIP_HUB_FLOOR, SHIP_KEEL_EDGE, SHIP_LIGHT, SHIP_LINK_EDGES, SHIP_OUT_X, SHIP_PIVOTS_CHECKED, SHIP_PIVOT_PROBE, SHIP_PIVOT_TURNS, SHIP_PIVOT_WEIGHT, SHIP_PROBE_X, SHIP_PROBE_Y, SHIP_WEIGHT_AGREES, ShipFoot, SownSearch, TALL_RELIEF, TRUNK_CHECKED_CELLS, TRUNK_CROSS, TRUNK_LANDINGS, TRUNK_SAMPLES, TRUNK_SHELL_HIGH, TRUNK_SHELL_LOW, TRUNK_STAND_X, WEIGHT_BAND, cabinKindOf, heldAt, isSlowCabinWeight, onwardArm, otherTrunkUp, sampleTrunk, searchSown, shipArm, shipBeyond, shipGravityAt, shipGround, shipHome, shipPath, trunkSpot, turnAt;
import walk = app.scripts.walk;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : RADIANS_PER_DEGREE, clamped, higherOf, lowerOf;
import base.units : Angle, Length;
import base.vector3 : Vec3, ZERO_VECTOR, dot, magnitude;
import client.growing : growthProblem;
import client.structures : StructureProblem;
import common.graph : Graph;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import common.worldgen.gravity : Gravity, Hold, ensureGravityAt;
import common.worldgen.horospheres : ROOT, edgeOf, ensureNeighbors, ensureReliefAt;
import common.worldgen.structure : SiteFrame, edgeCells, forwarded, moveToLevel, nodeToNode, turnSite;
import geometry.lorentz : Shift = Motion, Vec4;
import contract.material : Material;
import contract.site : Turn;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.game.clones : Clone, deleteClone, toggleRecording;
import plugins.game.game : RouteWaypoint;
import plugins.game.holding : isLookedAt;
import plugins.game.keys : Key;
import plugins.game.stacking : FIELD_SIDE, Field, MOST_FRAMES, PlateShift = Shift, REFERENCES, Reference, addExposure, chooseReference, driftOfFrame, frameOfPlate, plateSeed, stackAt, stackedPlate, subjectOf, trueReference;
import plugins.game.switching : isCard, stepsDone;
import plugins.game.weighing : weightAt;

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
    world.structure("ship");
    SiteFrame arm = shipArm(world, ShipFoot.scene, GARDEN_KIND);
    uint lit = 0;
    uint beds = 0;
    uint open = 0;
    uint trees = 0;
    if (!world.isFailed) {
        foreach (edge; GARDEN_EDGES) {
            SiteFrame along = shipPath(world, arm, edge);
            if (walk.isMaterial(world,generatedHere(world, along, GARDEN_LAMP_X, GARDEN_LAMP_Y, GARDEN_LAMP_Z), "base:sunlight")) {
                lit += 1;
            }
            if (walk.isMaterial(world,generatedHere(world, along, GARDEN_SOIL_X, GARDEN_SOIL_Y, GARDEN_LAMP_Z), "base:dirt")) {
                beds += 1;
            }
            if (walk.isMaterial(world,generatedHere(world, along, GARDEN_SOIL_X, GARDEN_OPEN_Y, GARDEN_LAMP_Z), "engine:air")) {
                open += 1;
            }
            if (walk.isMaterial(world,generatedHere(world, along, GARDEN_SOIL_X, GARDEN_SOIL_Y + 1, GARDEN_TREE_Z), "base:birch-wood")) {
                trees += 1;
            }
        }
    }
    world.claim(Topic.structures, "The middle cabin over the trunk has a promenade two decks tall: along both of its edges the deck over it is open, skylights of sunlight hang under the ceiling and beds of soil lie in its floor, with trees standing in them.", lit == GARDEN_EDGES.length && beds == GARDEN_EDGES.length && open == GARDEN_EDGES.length && trees == GARDEN_EDGES.length, Measure.of("edges looked at", GARDEN_EDGES.length), Measure.of("with a tree", trees), Measure.of("lit", lit), Measure.of("with a bed", beds), Measure.of("open above", open));
}

enum int SHIP_BUS_ALONG = 11;
enum float SHIP_BUS_X = 10.5f;
enum float SHIP_BUS_RISE = 2.5f;
immutable int[SHIP_CABIN_KINDS] SHIP_BUS_DECKS = [4, 5, 5];
immutable int[SHIP_CABIN_KINDS] SHIP_BUS_WITHIN = [8, 4, 7];
immutable string[2] SHIP_BREAKERS = ["ship:breaker-closed", "ship:breaker-open"];

uint shipPiecesNear(ref Script world, SiteFrame near, float x, float y, float z, const(string)[] pieces) {
    Position at = walk.columnPosition(world, near, x, y, z);
    uint found = 0;
    foreach (piece; pieces) {
        if (walk.nearestAround(world, at, world.game.materialNamed(piece)).exists) {
            found += 1;
        }
    }
    return found;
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
immutable string[4] SHIP_LIGHT_SHOP = ["pharmacology:press", "pharmacology:lab", "pharmacology:bench", "pharmacology:catalog"];
immutable string[3] SHIP_MIDDLE_SHOP = ["game:workbench", "game:furnace", "game:anvil"];
immutable string[4] SHIP_CROPS = ["base:fern", "base:flower", "base:moss", "base:thornbush"];

void shipShops(ref Script world) {
    world.structure("ship");
    uint light = shipPiecesNear(world, shipPath(world, shipArm(world, ShipFoot.scene, 0), SHIP_SHOP_EDGE), SHIP_SHOP_X, SHIP_SHOP_Y, SHIP_SHOP_Z, SHIP_LIGHT_SHOP[]);
    uint middle = shipPiecesNear(world, shipPath(world, shipArm(world, ShipFoot.scene, 1), SHIP_SHOP_EDGE), SHIP_SHOP_X, SHIP_SHOP_Y, SHIP_SHOP_Z, SHIP_MIDDLE_SHOP[]);
    world.claim(Topic.structures, "A light cabin of the Ship has a press, a lab, a breeding bench and a catalog desk, and a middle cabin a workbench, a furnace and an anvil.", light == SHIP_LIGHT_SHOP.length && middle == SHIP_MIDDLE_SHOP.length, Measure.of("found in the light cabin", light), Measure.of("found in the middle cabin", middle));
}

void shipBays(ref Script world) {
    world.structure("ship");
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
        if (shipPiecesNear(world, bay, SHIP_BAY_X, SHIP_BAY_Y, crops % cells + 0.5f, SHIP_CROPS[]) > 0) {
            farmed += 1;
        }
    }
    world.link(Topic.structures, Topic.plants, "Each tether of the Ship passes through farm bays with plants in them, along the stretch where its weight passes a half.", farmed == SHIP_CABIN_KINDS && weighed == SHIP_CABIN_KINDS, Measure.of("tethers with plants", farmed), Measure.of("whose bay spans weight one half", weighed));
}

enum float SHIP_FOOT_PLAZA_X = -8.5f;
enum float SHIP_FOOT_PLAZA_Y = -2.5f;
enum float SHIP_FOOT_PLAZA_Z = -0.5f;
enum float SHIP_FOOT_LEG_Z = 8.5f;
immutable float[2][3] SHIP_FOOT_LEGS = [[8.5f, 8.5f], [8.5f, -8.5f], [-8.5f, 8.5f]];

bool isMadeOf(ref Script world, Position at, string material) {
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    Maybe!Material held = walk.generatedAt(world, at);
    return held.exists && held.value == world.game.materialNamed(material);
}

void shipFoot(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ShipFoot.found), Turn.pitchUp);
    bool paved = isMadeOf(world, walk.columnPosition(world, up, SHIP_FOOT_PLAZA_X, SHIP_FOOT_PLAZA_Y, SHIP_FOOT_PLAZA_Z), "base:granite");
    uint legs = 0;
    foreach (leg; SHIP_FOOT_LEGS) {
        if (isMadeOf(world, walk.columnPosition(world, up, leg[0], leg[1], SHIP_FOOT_LEG_Z), "base:sandstone")) {
            legs += 1;
        }
    }
    world.claim(Topic.structures, "In Worlds the trunk's foot stands in a granite plaza, with three sandstone legs outside its wall.", paved && legs == SHIP_FOOT_LEGS.length, Measure.of("legs found", legs));
}

enum int SHIP_DECKS = 5;
enum int SHIP_DECK_PITCH = 4;
enum int SHIP_HATCH_FIRST = 5;
enum int SHIP_HATCH_LAST = 6;
enum float SHIP_AISLE_NEAR = 6;
enum float SHIP_AISLE_FAR = 18;
enum float SHIP_AISLE_END = 2;

float shipDeckStand(int deck) {
    return SHIP_HUB_FLOOR - (deck - 1) * SHIP_DECK_PITCH + 1;
}

bool walksAisle(ref Script world, SiteFrame arm, int deck, int from, int to) {
    Graph* graph = &world.game.world.graph;
    float y = shipDeckStand(deck);
    Position[2 * SHIP_CABIN_EDGES] stops;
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
        stops[count] = walk.columnPosition(world, near, 0, y, first);
        count += 1;
        stops[count] = walk.columnPosition(world, near, 0, y, SHIP_AISLE_FAR);
        count += 1;
    }
    world.wait(walk.SETTLE_SECONDS);
    size_t reached = climb.followStops(world, stops[0 .. count]);
    return reached == count && world.isOnGround();
}

void shipAisles(ref Script world) {
    world.structure("ship");
    uint walked = 0;
    uint wanted = 0;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        SiteFrame arm = shipArm(world, ShipFoot.scene, cast(uint) kind);
        foreach (deck; 1 .. SHIP_DECKS + 1) {
            if (deck == SHIP_DECKS) {
                wanted += 2;
                walked += walksAisle(world, arm, deck, 0, SHIP_HATCH_FIRST);
                walked += walksAisle(world, arm, deck, SHIP_HATCH_LAST + 1, SHIP_CABIN_EDGES);
            } else {
                wanted += 1;
                walked += walksAisle(world, arm, deck, 0, SHIP_CABIN_EDGES);
            }
        }
    }
    world.claim(Topic.structures, "Down the middle of every deck of a light, a middle and a heavy cabin a body can walk from one end to the other, through whatever rooms are on it. A keel deck is walked on each side of the hatch into its trunk.", walked == wanted, Measure.of("stretches walked", walked), Measure.of("stretches", wanted));
}

enum int SHIP_SIDE_EDGE = 5;
enum float SHIP_SIDE_LANDING_X = 2;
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
    world.structure("ship");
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
    world.claim(Topic.structures, "Each tether of the Ship has a side room a body can walk into from its stair, on the stretch that passes 0.7 of a ground's weight toward a light cabin, 0.85 toward a middle one and 1.2 toward a heavy one.", entered == SHIP_CABIN_KINDS && weighed == SHIP_CABIN_KINDS, Measure.of("rooms walked into", entered), Measure.of("at their stated weight", weighed));
    world.claim(Topic.gravity, "Between a tether and the rooms off it down does not swing and weight does not cut: walking from the stair into a side room or a farm bay and back, down turns by less than two degrees and weight changes by less than a fiftieth of a gravity from one step to the next.", entered == SHIP_CABIN_KINDS && bays == SHIP_CABIN_KINDS && watch.mostTurn < MOST_DOWN_TURN && watch.mostWeight < MOST_WEIGHT_STEP, Measure.of("farm bays walked into", bays), Measure.of("largest turn in one step, in degrees", watch.mostTurn), Measure.of("largest change of weight in one step", watch.mostWeight));
}

enum float SHIP_DOOR_AISLE = 0;
enum float SHIP_DOOR_ROOM = 12;
enum float SHIP_DOOR_NEAR = 2.5f;
enum float SHIP_DOOR_CELLS_IN = 2.5f;
enum int SHIP_STAIR_CELLS_SEEN = 18;
enum size_t MOST_SPOKE_STOPS = 72;
enum int SHIP_CORNER_STEPS = 3;
immutable float[2][4] SHIP_CORNER_TREADS = [[-2.5f, 2.5f], [2.5f, 2.5f], [2.5f, 7.5f], [-2.5f, 7.5f]];

struct SpokeStops {
    Position[MOST_SPOKE_STOPS] items;
    size_t count;

    void add(Position stop) {
        items[count] = stop;
        count += 1;
    }
}

float acrossAt(float x, ShipEnd end) {
    final switch (end) {
        case ShipEnd.near:
            return x;
        case ShipEnd.far:
            return -x;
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
    float before = SHIP_DOOR_NEAR;
    final switch (end) {
        case ShipEnd.near:
            break;
        case ShipEnd.far:
            within = SHIP_CABIN_EDGES - 1;
            room = cells - SHIP_DOOR_ROOM;
            before = cells - SHIP_DOOR_NEAR;
            break;
    }
    SiteFrame cabin = shipPath(world, arm, SHIP_FIRST_CABIN_EDGE + within);
    float lane = acrossAt(SHIP_CORNER_TREADS[0][0], end);
    SiteFrame spoke = spokeAt(world, arm, end);
    world.game.placeAt(walk.columnPosition(world, cabin, SHIP_DOOR_AISLE, shipDeckStand(1), room), Length(DOOR_STAND_LIFT));
    world.wait(walk.SETTLE_SECONDS);
    stops.count = 0;
    stops.add(walk.columnPosition(world, cabin, lane, shipDeckStand(1), before));
    int step = 0;
    while (step < cellsUp - 2) {
        float[2] tread = SHIP_CORNER_TREADS[step / SHIP_CORNER_STEPS % SHIP_CORNER_TREADS.length];
        int stand = SHIP_HUB_FLOOR + step + 2;
        SiteFrame level = graph.view.moveToLevel(forwarded(spoke, stand / cells), 0);
        stops.add(walk.columnPosition(world, level, tread[0], tread[1], stand % cells));
        step += SHIP_CORNER_STEPS;
    }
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
enum float SHIP_MOUTH_ALONG = 19.5f;
enum float SHIP_PAST_MOUTH_ALONG = 11.5f;
enum float SHIP_HUB_ALONG = 6;

void shipDown(ref Script world) {
    world.structure("ship");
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
    world.claim(Topic.gravity, "Both of a cabin's doors onto its tethers keep down where it is: walking from the top deck through either end of a light, a middle or a heavy cabin and on up the stair, down turns by less than two degrees and weight changes by less than a fiftieth of a gravity from one step to the next.", doors == 2 * SHIP_CABIN_KINDS && watch.mostTurn < MOST_DOWN_TURN && watch.mostWeight < MOST_WEIGHT_STEP, Measure.of("doors walked through", doors), Measure.of("largest turn in one step, in degrees", watch.mostTurn), Measure.of("largest change of weight in one step", watch.mostWeight));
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
    world.claim(Topic.gravity, "Up the tether at a cabin's far end, as up the near one, down never swings: all the way from the top deck into the next pivot it turns by less than two degrees from one step to the next.", arrived && fabs(weight - SHIP_PIVOT_WEIGHT) < SHIP_WEIGHT_AGREES && climbing.mostTurn < MOST_DOWN_TURN && climbing.mostWeight < MOST_WEIGHT_STEP, Measure.of("stops", stops.count), Measure.of("weight where it ended", weight), Measure.of("largest turn in one step, in degrees", climbing.mostTurn), Measure.of("largest change of weight in one step", climbing.mostWeight));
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
    world.structure("ship");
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
    world.claim(Topic.structures, "From the ground a body can walk up the trunk into the keel of a middle cabin, up through its decks and along its tether to a pivot of the Ship, without ever leaving the world.", reached == stops && world.isOnGround() && weight < SHIP_PIVOT_WEIGHT + SHIP_WEIGHT_AGREES, Measure.of("stops reached", reached), Measure.of("started this high", started), Measure.of("ended this high", world.altitude().value), Measure.of("weight where it ended", weight), Measure.of("minutes the test walker took", minutes));
    world.claim(Topic.gravity, "The Ship's weight never cuts: all the way from the ground to a pivot it changes by less than a fiftieth of a gravity from one step to the next.", watch.mostWeight < MOST_WEIGHT_STEP, Measure.of("largest change in one step", watch.mostWeight));
    world.claim(Topic.gravity, "Down in the Ship never swings: all the way from the ground to a pivot its direction turns by less than two degrees from one step to the next.", watch.mostTurn < MOST_DOWN_TURN, Measure.of("largest turn in one step, in degrees", watch.mostTurn), Measure.of("steps watched", watch.steps));
    world.passage(Place.trunkFoot, Place.trunk, Way.walked, reached == stops);
    world.passage(Place.trunk, Place.shipPivot,Way.walked, reached == stops && weight < SHIP_PIVOT_WEIGHT + SHIP_WEIGHT_AGREES);
}

enum int TREAD_CORNER_CELLS = 9;
enum float DOOR_OUTSIDE_X = -7;
enum int CLIMBED_EDGES = 4;
enum float CLIMBED_SHARE = 0.9f;
enum size_t MOST_SEEN_STOPS = 64;

void shipDefaultClimb(ref Script world) {
    world.defaultWorld();
    Array!Material seen;
    sampleTrunk(world, ShipFoot.found, seen);
    Material tread = world.game.materialNamed("base:limestone");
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
        if (cells == TREAD_CORNER_CELLS && count < MOST_SEEN_STOPS) {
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
    world.claim(Topic.structures, "In Worlds a body standing outside the trunk's door walks in and climbs its stair.", climbed, Measure.of("corner treads climbed", reached), Measure.of("height gained", gained));
    world.passage(Place.trunkFoot, Place.trunk, Way.walked, climbed);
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
    world.passage(Place.worldStart, Place.trunkFoot, Way.walked, arrived);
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
            world.press(HIKE_DODGE_SECONDS, side, Key.forward, Key.up);
            world.hold(Key.forward);
            dodges += 1;
            progressed = world.time.value;
        } else {
            world.look(toward.yaw, degrees(0));
            world.release(Key.up);
            if (world.isOnGround() && world.horizontalSpeed().value < walk.BLOCKED_SPEED) {
                world.hold(Key.up);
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
    world.structure("ship");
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
    world.claim(Topic.structures, "The trunk and the Ship are in Worlds itself: the trunk nearest where the world starts is the same block for block as the one the test walker climbs, and a middle cabin and its pivot hang over it.", differing == 0 && walked.length == TRUNK_SAMPLES && keel.exists && keel.value == 1 && fabs(pivot - SHIP_PIVOT_WEIGHT) < SHIP_WEIGHT_AGREES, Measure.of("cells compared", walked.length), Measure.of("cells differing", differing), Measure.of("weight at the pivot", pivot));
    walked.release();
    found.release();
}

enum float SHIP_PIVOT_ROOM_X = -6.5f;
enum float SHIP_PIVOT_ROOM_Y = 5.5f;
enum float SHIP_PIVOT_ROOM_ALONG = 13.5f;
immutable string[3] SHIP_PIVOT_ROOM_MARKS = ["base:glass", "base:wood-planks", "engine:air"];

void shipPivotRooms(ref Script world) {
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    SiteFrame heading = shipHome(world, ShipFoot.scene);
    uint[SHIP_PIVOT_ROOM_MARKS.length] seen;
    foreach (turned; 0 .. SHIP_PIVOT_TURNS) {
        if (cabinKindOf(shipGravityAt(world, heading, SHIP_CABIN_MIDDLE, SHIP_PROBE_X)).exists) {
            Position at = walk.columnPosition(world, heading, SHIP_PIVOT_ROOM_X, SHIP_PIVOT_ROOM_Y, SHIP_PIVOT_ROOM_ALONG);
            world.game.generateWithin(at, Length(world.game.blockLength().value));
            Maybe!Material held = walk.generatedAt(world, at);
            foreach (index, material; SHIP_PIVOT_ROOM_MARKS) {
                if (held.exists && walk.nameOf(world,held) == material) {
                    seen[index] += 1;
                }
            }
        }
        heading = graph.view.turnSite(heading, Turn.right);
    }
    world.claim(Topic.structures, "Each of the three arms of the pivot over the trunk is furnished differently, as a reactor deck, a catch station and a bearing housing: at one and the same spot the first has the glass of its conversion bay, the second a wooden rack and the third nothing.", seen[0] == 1 && seen[1] == 1 && seen[2] == 1, Measure.of("arms with glass there", seen[0]), Measure.of("with a rack", seen[1]), Measure.of("with nothing", seen[2]));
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
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    SiteFrame near = shipPath(world, shipArm(world, ShipFoot.scene, 1), SHIP_DOOR_EDGE);
    float y = shipDeckStand(SHIP_DOOR_DECK);
    Position corridor = walk.columnPosition(world, near, SHIP_CORRIDOR_X, y, SHIP_DOOR_ALONG);
    Position inside = walk.columnPosition(world, near, SHIP_COMPARTMENT_X, y, SHIP_DOOR_ALONG);
    world.game.placeAt(corridor, Length(DOOR_STAND_LIFT));
    world.wait(walk.SETTLE_SECONDS);
    float shut = pushToward(world, inside);
    Maybe!Material faced = world.targetMaterial();
    world.check(faced.exists && faced.value == world.game.materialNamed("ship:door"), "pushing at the compartment from the corridor does not end facing its door");
    bool used = world.interact();
    world.step();
    float opened = pushToward(world, inside);
    world.claim(Topic.movement, "A closed door stops a body, and using it opens the whole door, which a body then walks through.", used && shut > SHIP_DOOR_PASSED && opened < shut - SHIP_DOOR_PASSED / 2, Measure.of("short of the far side with it shut", shut), Measure.of("with it open", opened));
}

void shipBusRooms(ref Script world) {
    world.structure("ship");
    uint rooms = 0;
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        SiteFrame arm = shipArm(world, ShipFoot.scene, cast(uint) kind);
        float y = shipDeckStand(SHIP_BUS_DECKS[kind]) - 1 + SHIP_BUS_RISE;
        if (shipPiecesNear(world, shipPath(world, arm, SHIP_FIRST_CABIN_EDGE + SHIP_BUS_WITHIN[kind]), SHIP_BUS_X, y, SHIP_BUS_ALONG, SHIP_BREAKERS[]) == SHIP_BREAKERS.length) {
            rooms += 1;
        }
    }
    world.claim(Topic.structures, "Each cabin of the Ship has a bus room whose panel has breakers, some closed and one open.", rooms == SHIP_CABIN_KINDS, Measure.of("cabins with such a panel", rooms));
}

enum float SHIP_CARD_ALONG = 3.5f;
enum float SHIP_HANDLE_ALONG = 5.5f;
enum float SHIP_PANEL_A_ALONG = 8.5f;
enum float SHIP_PANEL_B_ALONG = 11.5f;
enum float SHIP_PANEL_P_ALONG = 14.5f;
enum float SHIP_LAMP_RISE = 1.5f;
enum float SHIP_PLATE_RISE = 3.5f;
enum uint SHIP_MIDDLE_CABIN = 1;
enum uint BUS_CARD_STEPS = 5;

struct BusRoom {
    SiteFrame near;
    float deck;
}

BlockSpot busBlock(ref Script world, BusRoom room, float rise, float along) {
    Position at = walk.columnPosition(world, room.near, SHIP_BUS_X, room.deck + rise, along);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    Maybe!BlockSpot spot = spotAt(world.game, at);
    world.check(spot.exists, "found no block where the bus panel should be");
    if (spot.exists) {
        return spot.value;
    } else {
        return BlockSpot.init;
    }
}

BusRoom busRoomOf(ref Script world) {
    SiteFrame arm = shipArm(world, ShipFoot.scene, SHIP_MIDDLE_CABIN);
    return BusRoom(shipPath(world, arm, SHIP_FIRST_CABIN_EDGE + SHIP_BUS_WITHIN[SHIP_MIDDLE_CABIN]), shipDeckStand(SHIP_BUS_DECKS[SHIP_MIDDLE_CABIN]) - 1);
}

void shipBusCard(ref Script world) {
    uint[2] restoredWith;
    uint[2] steps;
    uint early = 0;
    foreach (run; 0 .. 2) {
        world.structure("ship");
        BusRoom room = busRoomOf(world);
        BlockSpot card = busBlock(world, room, SHIP_BUS_RISE, SHIP_CARD_ALONG);
        BlockSpot handle = busBlock(world, room, SHIP_BUS_RISE, SHIP_HANDLE_ALONG);
        BlockSpot first = busBlock(world, room, SHIP_BUS_RISE, SHIP_PANEL_A_ALONG);
        BlockSpot second = busBlock(world, room, SHIP_BUS_RISE, SHIP_PANEL_B_ALONG);
        BlockSpot feed = busBlock(world, room, SHIP_BUS_RISE, SHIP_PANEL_P_ALONG);
        BlockSpot plate = busBlock(world, room, SHIP_PLATE_RISE, SHIP_PANEL_A_ALONG);
        BlockSpot lamp = busBlock(world, room, SHIP_LAMP_RISE, SHIP_PANEL_A_ALONG);
        world.check(world.game.tables.switching.isCard(heldAt(world, card)) && heldAt(world, lamp) == world.game.materialNamed("ship:dead-lamp"), "the middle cabin's bus room has no card over dead lamps where one is looked for");
        string number = "ship:plate-a1";
        if (run == 1) {
            number = "ship:plate-a3";
        }
        world.game.world.setVoxel(plate.chunk, coordsOfBlock(world.game, plate), world.game.materialNamed(number));
        turnAt(world, second);
        early += stepsDone(world.game, card);
        turnAt(world, second);
        BlockSpot[BUS_CARD_STEPS] order = [first, handle, feed, handle, second];
        uint litEarly = 0;
        foreach (index, spot; order) {
            if (heldAt(world, lamp) != world.game.materialNamed("ship:dead-lamp")) {
                litEarly += 1;
            }
            turnAt(world, spot);
            if (!world.isFailed) {
                world.check(stepsDone(world.game, card) == index + 1, "after %zu turns in the card's order, %u of its steps count as done", index + 1, stepsDone(world.game, card));
            }
        }
        steps[run] = stepsDone(world.game, card);
        if (litEarly == 0 && heldAt(world, lamp) == world.game.materialNamed("base:light-panel")) {
            restoredWith[run] = 1;
        }
    }
    world.claim(Topic.structures, "Following the switching card in a bus room in order lights its dead lamps, which stay dark until the last step; a later step's breaker turned first counts for nothing.", restoredWith[0] == 1 && steps[0] == BUS_CARD_STEPS && early == 0, Measure.of("steps done", steps[0]), Measure.of("counted from a turn out of order", early));
    world.claim(Topic.structures, "A card step that names a missing breaker can be completed at the breaker in that position: with A-1's plate renumbered to A-3, the card still works through at that breaker.", restoredWith[1] == 1 && steps[1] == BUS_CARD_STEPS, Measure.of("steps done", steps[1]), Measure.of("lamps lit", restoredWith[1]));
}

enum float HANDLE_STAND_X = 5.5f;
enum double HANDLE_AIM_SECONDS = 0.16;
enum double HANDLE_HELD_SECONDS = 1;
enum double HANDLE_RECORDED_SECONDS = 10;
enum double HANDLE_AFTER_SECONDS = 0.5;
enum double HANDLE_CLONE_SECONDS = 2;
enum double HANDLE_STAYS_SECONDS = 12;

void aimAt(ref Script world, Position target) {
    RouteWaypoint toward = climb.waypointTo(world, target);
    float eye = world.game.bodyExtent().value + world.game.camera.eyeOffset.value;
    float down = world.game.camera.pitch.value + atan2(eye - toward.rise.value, toward.horizontal.value);
    world.turn(toward.yaw, Angle(down), HANDLE_AIM_SECONDS);
}

bool isFacing(ref Script world, BlockSpot wanted) {
    Maybe!GraphCastHit hit = world.game.world.castCenterRay();
    return isLookedAt(world.game, hit, wanted);
}

void shipTwoHands(ref Script world) {
    world.structure("ship");
    BusRoom room = busRoomOf(world);
    BlockSpot card = busBlock(world, room, SHIP_BUS_RISE, SHIP_CARD_ALONG);
    BlockSpot handle = busBlock(world, room, SHIP_BUS_RISE, SHIP_HANDLE_ALONG);
    BlockSpot first = busBlock(world, room, SHIP_BUS_RISE, SHIP_PANEL_A_ALONG);
    BlockSpot second = busBlock(world, room, SHIP_BUS_RISE, SHIP_PANEL_B_ALONG);
    BlockSpot feed = busBlock(world, room, SHIP_BUS_RISE, SHIP_PANEL_P_ALONG);
    BlockSpot lamp = busBlock(world, room, SHIP_LAMP_RISE, SHIP_PANEL_A_ALONG);
    world.game.placeAt(walk.columnPosition(world, room.near, HANDLE_STAND_X, room.deck + 1, SHIP_HANDLE_ALONG), Length(DOOR_STAND_LIFT));
    world.wait(walk.SETTLE_SECONDS);
    aimAt(world, walk.columnPosition(world, room.near, SHIP_BUS_X + 0.5f, room.deck + SHIP_BUS_RISE, SHIP_HANDLE_ALONG));
    world.check(isFacing(world, handle), "standing before the handle does not face it");
    turnAt(world, first);
    Material rest = world.game.materialNamed("ship:handle-rest");
    Material detent = world.game.materialNamed("ship:handle-detent");
    world.hold(Key.use);
    world.check(world.interact(), "the handle would not lift");
    world.wait(HANDLE_HELD_SECONDS);
    bool stayed = heldAt(world, handle) == detent;
    world.release(Key.use);
    world.wait(HANDLE_AFTER_SECONDS);
    bool fell = heldAt(world, handle) == rest;
    uint alone = stepsDone(world.game, card);
    turnAt(world, feed);
    uint closedAlone = stepsDone(world.game, card);
    turnAt(world, feed);
    world.claim(Topic.movement, "A bypass handle stays at its detent only while use is held on it, and falls back the moment it is let go; closing the pivot feed while the handle is down counts for nothing on the card.", stayed && fell && alone == 2 && closedAlone == 2, Measure.of("steps counted after lifting alone", alone), Measure.of("after closing the feed with the handle down", closedAlone));
    toggleRecording(world.game);
    world.wait(walk.SETTLE_SECONDS);
    aimAt(world, walk.columnPosition(world, room.near, SHIP_BUS_X + 0.5f, room.deck + SHIP_BUS_RISE, SHIP_HANDLE_ALONG));
    world.hold(Key.use);
    world.check(isFacing(world, handle), "recording snapped the body off the handle");
    world.check(world.interact(), "the handle would not lift while recording");
    world.wait(HANDLE_RECORDED_SECONDS);
    world.check(heldAt(world, handle) == detent, "the handle did not stay up while being recorded");
    world.release(Key.use);
    world.wait(HANDLE_AFTER_SECONDS);
    toggleRecording(world.game);
    world.check(world.game.clones.length == 1, "recording the hold made no clone");
    if (!world.isFailed) {
        world.wait(HANDLE_CLONE_SECONDS);
        bool heldByClone = heldAt(world, handle) == detent;
        Clone* playing = world.game.clones.ptr[0];
        world.check(heldByClone, "clone frame %u of %zu, holding %d, facing the handle %d", playing.frame, playing.tape.frames.length, cast(int) playing.lastHeld.has(Key.use), cast(int) isLookedAt(world.game, world.game.world.castRayFrom(playing.camera.orientedPosition(), world.game.world.tanhReach), handle));
        turnAt(world, feed);
        uint closed = stepsDone(world.game, card);
        turnAt(world, handle);
        deleteClone(world.game, world.game.clones.ptr[0].id);
        world.wait(HANDLE_STAYS_SECONDS);
        bool latched = heldAt(world, handle) == world.game.materialNamed("ship:handle-full");
        turnAt(world, second);
        bool lit = heldAt(world, lamp) == world.game.materialNamed("base:light-panel");
        world.link(Topic.movement, Topic.structures, "A clone replaying a held use is a second hand: while it keeps the bypass handle at its detent, closing the pivot feed counts, and the card runs on to lit lamps.", heldByClone && closed == 3 && latched && lit && stepsDone(world.game, card) == BUS_CARD_STEPS, Measure.of("steps counted with the clone holding", closed), Measure.of("steps done at the end", stepsDone(world.game, card)));
    }
}

struct ShipPivot {
    SiteFrame site;
    uint hasParent;
}

void shipLattice(ref Script world) {
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    ShipPivot[SHIP_PIVOTS_CHECKED * SHIP_CABIN_KINDS] pivots;
    pivots[0] = ShipPivot(shipHome(world, ShipFoot.scene), 0);
    size_t count = 1;
    size_t next = 0;
    uint threeKinds = 0;
    uint joined = 0;
    uint cabins = 0;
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
                    cabins += 1;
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
    world.claim(Topic.structures, "Every pivot of the Ship within four links of the one over the trunk holds one light, one middle and one heavy cabin, at weights 1.0, 1.4 and 1.8, or each of those times (43/45) squared in a cabin that turns in 45 seconds.", next == SHIP_PIVOTS_CHECKED && threeKinds == next, Measure.of("pivots visited", next), Measure.of("holding one of each", threeKinds));
    world.claim(Topic.structures, "Every cabin of the Ship hangs between two pivots, a link of 28 edges apart, and a pivot weighs a fiftieth of the ground's weight.", cabins > 0 && joined == cabins, Measure.of("links followed", cabins), Measure.of("ending in a pivot", joined));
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
    world.check(found.exists, "no cabin of kind %u within %zu pivots turns in 45 seconds", wanted, next);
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
    uint short_ = 0;
    float least = float.infinity;
    float apart = 0;
    Material band = world.game.materialNamed(WEIGHT_BAND);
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
                        least = lowerOf(least, lacking);
                        apart = higherOf(apart, fabsf(reading.value - weighed));
                        if (lacking > SHIP_LEAST_SHORT) {
                            short_ += 1;
                        }
                    }
                }
            }
        }
    }
    world.claim(Topic.structures, "A weight band reads the weight where it stands, so in a 45 s ship each one reads short of the tenth it was painted at.", found == expected && short_ == found && apart < SHIP_WEIGHT_AGREES, Measure.of("kind of cabin", cabin.kind), Measure.of("bands on its trunk", expected), Measure.of("read", found), Measure.of("reading short", short_), Measure.of("by at least", least), Measure.of("farthest from the weight there", apart));
}

void shipSlowBands(ref Script world) {
    foreach (kind; 0 .. SHIP_CABIN_KINDS) {
        world.structure("ship");
        Maybe!SlowCabin cabin = slowCabin(world, cast(uint) kind);
        if (cabin.exists) {
            readSlowBands(world, cabin.value);
        }
    }
}

enum string SHIP_STACK_CONSOLE = "ship:stack-console";
enum int SHIP_OBSERVATION_EDGE = 8;
enum float SHIP_CONSOLE_X = 5.5f;
enum float SHIP_CONSOLE_Z = 5.5f;
enum float MOST_SINGLE_SHOWS = 0.5f;
enum float LEAST_STACK_SHOWS = 0.85f;

float shownShare(ref const Field field, ref const Field subject) {
    uint structure = 0;
    foreach (value; subject.values) {
        if (value > 0) {
            structure += 1;
        }
    }
    uint among = 0;
    foreach (index, value; field.values) {
        uint brighter = 0;
        foreach (other; field.values) {
            if (other > value) {
                brighter += 1;
            }
        }
        if (brighter < structure && subject.values[index] > 0) {
            among += 1;
        }
    }
    return cast(float) among / structure;
}

Maybe!BlockSpot stackConsoleSpot(ref Script world) {
    world.structure("ship");
    SiteFrame arm = shipArm(world, ShipFoot.scene, 0);
    SiteFrame room = shipPath(world, arm, SHIP_OBSERVATION_EDGE);
    Maybe!Position console = walk.nearestAround(world, walk.columnPosition(world, room, SHIP_CONSOLE_X, shipDeckStand(1), SHIP_CONSOLE_Z), world.game.materialNamed(SHIP_STACK_CONSOLE));
    world.check(console.exists, "found no stacking console in the light cabin's observation section");
    Maybe!BlockSpot spot;
    if (console.exists) {
        spot = spotAt(world.game, console.value);
        world.check(spot.exists && world.game.materialAt(spot.value.chunk, spot.value.cell).value == world.game.materialNamed(SHIP_STACK_CONSOLE), "the spot found is not the console");
    }
    return spot;
}

void shipStacking(ref Script world) {
    Maybe!BlockSpot spot = stackConsoleSpot(world);
    if (!world.isFailed) {
        world.game.machine = spot.value.chunk;
        world.game.machineCell = spot.value.cell;
        ulong seed = plateSeed(spot.value.chunk, spot.value.cell);
        Field subject = subjectOf(seed);
        float bestSingle = 0;
        foreach (frame; 0 .. MOST_FRAMES) {
            Field exposed = frameOfPlate(seed, frame);
            PlateShift drift = driftOfFrame(seed, frame);
            Field upright;
            foreach (y; 0 .. FIELD_SIDE) {
                foreach (x; 0 .. FIELD_SIDE) {
                    upright.values[y * FIELD_SIDE + x] = exposed.values[(y + drift.y) % FIELD_SIDE * FIELD_SIDE + (x + drift.x) % FIELD_SIDE];
                }
            }
            bestSingle = higherOf(bestSingle, shownShare(upright, subject));
        }
        Reference right = trueReference(seed);
        chooseReference(world.game, right);
        foreach (_; 0 .. MOST_FRAMES + 1) {
            addExposure(world.game, 0);
        }
        uint kept = world.game.stacks.ptr[stackAt(world.game, spot.value.chunk, spot.value.cell).value].frames;
        Field stacked = stackedPlate(seed, kept, right);
        float aligned = shownShare(stacked, subject);
        float bestAstray = 0;
        foreach (reference; 0 .. REFERENCES) {
            if (reference != right) {
                Field astray = stackedPlate(seed, MOST_FRAMES, cast(Reference) reference);
                bestAstray = higherOf(bestAstray, shownShare(astray, subject));
            }
        }
        world.claim(Topic.structures, "A stack of aligned frames shows what no single frame shows.", kept == MOST_FRAMES && bestSingle < MOST_SINGLE_SHOWS && aligned > LEAST_STACK_SHOWS && bestAstray < MOST_SINGLE_SHOWS, Measure.of("exposures stacked", kept), Measure.of("share of the shape among the brightest, best single frame", bestSingle), Measure.of("aligned stack", aligned), Measure.of("best stack on a wrong reference", bestAstray));
    }
}

enum uint SHIP_NEAR_LINKS = 6;
enum uint SHIP_FAR_LINKS = 12;
enum double SHIP_MOST_GROWTH = 3;

uint cabinsAround(ref Script world, SiteFrame pivot) {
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
    world.structure("ship");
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
        whole += cabinsAround(world, pivot);
        if (link + 1 == SHIP_NEAR_LINKS) {
            near = graph.structures.blueprint.placed.brushes.length - before;
        }
    }
    size_t far = graph.structures.blueprint.placed.brushes.length - before;
    world.claim(Topic.structures, "The Ship goes on as far as it is followed: twelve links out from the pivot over the trunk, every pivot passed still holds one cabin of each kind, and twice the way has laid less than three times as many blocks' worth of brushes, though the Ship branches at every pivot.", whole == SHIP_FAR_LINKS && near > 0 && far < SHIP_MOST_GROWTH * near, Measure.of("pivots holding one of each", whole), Measure.of("brushes laid in six links", near), Measure.of("brushes laid in twelve", far));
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
        world.structure("ship");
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
    world.claim(Topic.structures, "The Ship comes out the same in whatever order it is explored: two cabins four links out along different branches are the same block for block whichever is visited first.", differing == 0 && solid > 0, Measure.of("cells compared", compared), Measure.of("cells that are not air", solid), Measure.of("cells differing", differing));
}

enum int SHIP_TRUNK_CELLS_UNDER = 12;
enum size_t MOST_TRUNK_STOPS = 400;
enum double SHIP_OUT_SECONDS = 4;
enum int SHIP_GROUND_AWAY = 1;
enum int SHIP_GROUND_LOW = -28;
enum int SHIP_GROUND_HIGH = 4;
enum double SHIP_MONU_WEIGHT = 2.0;

void shipOtherTrunk(ref Script world) {
    world.structure("ship");
    Graph* graph = &world.game.world.graph;
    SiteFrame up = otherTrunkUp(world, ShipFoot.scene, SHIP_HEAVY);
    int cells = edgeCells(graph.layout.dimension);
    int top = TRUNK_LANDINGS * cells - SHIP_TRUNK_CELLS_UNDER;
    Material deck = world.game.materialNamed("base:concrete");
    Material foot = world.game.materialNamed("base:gabbro");
    Position[MOST_TRUNK_STOPS] stops;
    size_t count = 0;
    foreach_reverse (height; 0 .. top - 1) {
        SiteFrame near = graph.view.moveToLevel(forwarded(up, height / cells), 0);
        world.game.generateWithin(walk.cellPosition(world, near, 0, 0, height % cells), Length(TRUNK_CROSS * world.game.blockLength().value));
        uint treads = 0;
        float sumX = 0;
        float sumY = 0;
        foreach (x; TRUNK_SHELL_LOW + 1 .. TRUNK_SHELL_HIGH) {
            foreach (y; TRUNK_SHELL_LOW + 1 .. TRUNK_SHELL_HIGH) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, near, x, y, height % cells));
                if (held.exists && (held.value == deck || held.value == foot)) {
                    treads += 1;
                    sumX += x + 0.5f;
                    sumY += y + 0.5f;
                }
            }
        }
        if (treads == TREAD_CORNER_CELLS && count < MOST_TRUNK_STOPS) {
            stops[count] = trunkSpot(world, up, sumX / treads, sumY / treads, height + 1);
            count += 1;
        }
    }
    world.check(count > 0, "found no stair in the heavy cabin's trunk");
    if (!world.isFailed) {
        world.live();
        world.game.placeAt(stops[0], Length(DOOR_STAND_LIFT));
        world.wait(walk.SETTLE_SECONDS);
        size_t reached = climb.followStops(world, stops[1 .. count]);
        world.wait(walk.SETTLE_SECONDS);
        bool down = reached == count - 1 && world.isOnGround();
        float weight = (*graph).ensureGravityAt(world.game.characterState.position).strength;
        Position door = trunkSpot(world, up, DOOR_OUTSIDE_X, SHIP_DOOR_Y, 0);
        Position beyond = trunkSpot(world, up, SHIP_OUT_X, SHIP_DOOR_Y, 0);
        Position[1] leaving = [door];
        size_t left = 0;
        if (down) {
            left = climb.followStops(world, leaving[]);
            world.look(climb.waypointTo(world, beyond).yaw, degrees(0));
            world.press(SHIP_OUT_SECONDS, Key.forward);
        }
        world.wait(walk.SETTLE_SECONDS);
        const(char)[] under = walk.nameOf(world,walk.lookBelow(world));
        Gravity outside = (*graph).ensureGravityAt(world.game.characterState.position);
        bool offPlaza = under != "base:gabbro" && under != "ship:hull";
        bool stood = left == leaving.length && world.isOnGround() && offPlaza && outside.hold == Hold.pulled && fabs(outside.strength - SHIP_MONU_WEIGHT) < SHIP_WEIGHT_AGREES;
        world.claim(Topic.structures, "The trunk under a cabin that is not over the starting ground comes down on a ground of its own: a body walks from the top of a heavy cabin's trunk to its bottom and out of the door, and stands there on a moon that pulls twice as hard as the starting ground.",down && stood, Measure.of("stairs walked down", reached), Measure.of("stairs", count - 1), Measure.of("weight inside at the bottom", weight), Measure.of("pull outside", outside.strength), Measure.of("standing on", under));
        if (down && stood) {
            world.passage(Place.otherTrunk, Place.otherGround, Way.walked, true);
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
        world.structure("ship");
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

enum int MAST_WINDOW_X = 4;
enum int MAST_WINDOW_Y = -1;
enum int MAST_WINDOW_FIRST_LANDING = 5;
enum int MAST_LANDINGS_LOOKED = 8;
enum int MAST_BUTTRESS_X = 5;
enum int MAST_RAIL_X = 10;
immutable int[4] MAST_RAIL_TRACKS = [-8, -5, 4, 7];

bool isBlockUp(ref Script world, SiteFrame up, int x, int y, int height, string material) {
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
            if (isBlockUp(world, up, MAST_WINDOW_X, MAST_WINDOW_Y, (landing - 1) * cells + z, "base:glass")) {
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
    world.structure("ship");
    SiteFrame monu = otherTrunkUp(world, ShipFoot.scene, SHIP_HEAVY);
    uint low = windowedLandings(world, monu, 1, MAST_WINDOW_FIRST_LANDING);
    uint high = windowedLandings(world, monu, MAST_WINDOW_FIRST_LANDING, MAST_LANDINGS_LOOKED);
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    bool buttressed = isBlockUp(world, monu, MAST_BUTTRESS_X, 0, cells, "base:gabbro");
    uint rails = 0;
    foreach (track; MAST_RAIL_TRACKS) {
        if (isBlockUp(world, monu, MAST_RAIL_X, track, -1, "base:steel")) {
            rails += 1;
        }
    }
    world.structure("ship");
    SiteFrame ochre = otherTrunkUp(world, ShipFoot.scene, SHIP_LIGHT);
    uint elsewhere = windowedLandings(world, ochre, 1, MAST_WINDOW_FIRST_LANDING);
    world.claim(Topic.structures, "A Monu trunk's foot, the Mast, has no windows below landing 5, and has dark stone buttresses and four rails set in its paving.", low == 0 && high == MAST_LANDINGS_LOOKED - MAST_WINDOW_FIRST_LANDING && buttressed && rails == MAST_RAIL_TRACKS.length && elsewhere > 0, Measure.of("windowed landings under 5 on the Mast", low), Measure.of("windowed landings from 5 up", high), Measure.of("rails found", rails), Measure.of("windowed landings under 5 on an Ochre trunk", elsewhere));
}
