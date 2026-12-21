module app.scripts.trunk;

import core.stdc.math : fabs;
import app.script : Script, degrees, named;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.tests : ShipFoot, TRUNK_KEEL_CHECKED_FROM, TRUNK_LANDINGS, TRUNK_STAND_X, WEIGHT_BAND, shipGround;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.units : Length;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.structure : SiteFrame, edgeCells, forwarded, moveToLevel, turnSite;
import contract.material : Material;
import contract.site : Turn;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.game.keys : Key;
import plugins.game.mining : MiningRules, highestMiningTier, toolFor;

enum uint TRUNK_BANDS = 4;
enum uint TRUNK_SEAM_FIRST = 10;
enum uint TRUNK_KEEL_FIRST = 33;
enum float BAND_MOST_CHANGE = 0.1f;
enum float BAND_SLACK = 0.002f;

float trunkWeightAt(ref Script world, float cell) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ShipFoot.scene), Turn.pitchUp);
    int cells = edgeCells(graph.layout.dimension);
    int edge = cast(int)(cell / cells);
    SiteFrame near = graph.view.moveToLevel(forwarded(up, edge), 0);
    return (*graph).ensureGravityAt(walk.columnPosition(world, near, TRUNK_STAND_X, TRUNK_STAND_X, cell - edge * cells)).strength;
}

void trunkWeight(ref Script world) {
    world.structure("ship");
    float cells = edgeCells(world.game.world.graph.layout.dimension);
    float foot = trunkWeightAt(world, cells / 2);
    float keel = trunkWeightAt(world, TRUNK_KEEL_CHECKED_FROM);
    float last = foot;
    float largest = 0;
    foreach (band; 1 .. TRUNK_BANDS + 1) {
        float cell = TRUNK_SEAM_FIRST * cells + (TRUNK_KEEL_FIRST - TRUNK_SEAM_FIRST) * cells * band / TRUNK_BANDS;
        float here = trunkWeightAt(world, cell);
        largest = higherOf(largest, cast(float) fabs(here - last));
        last = here;
    }
    world.claim(Topic.gravity, "Up a trunk from a ground, weight changes by no more than a tenth between two painted bands, from 1.0 at the foot to 1.4 at the keel.", largest <= BAND_MOST_CHANGE + BAND_SLACK && fabs(foot - 1) < BAND_SLACK && fabs(keel - 1.4f) < BAND_SLACK, Measure.of("weight at the foot", foot), Measure.of("weight at the keel", keel), Measure.of("largest change between bands", largest));
}

enum float TRUNK_WALL_X = -4.5f;
enum float TRUNK_TENS_Y = 0.5f;
enum float TRUNK_UNITS_Y = -0.5f;
enum float TRUNK_BAND_NUMBER_Y = 2.5f;
enum uint TRUNK_NUMBER_CELL = 1;
immutable string[10] TRUNK_DIGITS = ["ship:stencil-0", "ship:stencil-1", "ship:stencil-2", "ship:stencil-3", "ship:stencil-4", "ship:stencil-5", "ship:stencil-6", "ship:stencil-7", "ship:stencil-8", "ship:stencil-9"];

bool isTrunkWall(ref Script world, float cell, float across, const(char)[] material) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ShipFoot.scene), Turn.pitchUp);
    int cells = edgeCells(graph.layout.dimension);
    int edge = cast(int)(cell / cells);
    SiteFrame near = graph.view.moveToLevel(forwarded(up, edge), 0);
    Position at = walk.columnPosition(world, near, TRUNK_WALL_X, across, cell - edge * cells + 0.5f);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    Maybe!Material held = walk.generatedAt(world, at);
    return held.exists && walk.nameOf(world,held) == material;
}

void trunkLandingNumbers(ref Script world) {
    world.structure("ship");
    uint cells = edgeCells(world.game.world.graph.layout.dimension);
    uint numbered = 0;
    foreach (landing; 1 .. TRUNK_LANDINGS + 1) {
        float cell = (landing - 1) * cells + TRUNK_NUMBER_CELL;
        if (isTrunkWall(world, cell, TRUNK_UNITS_Y, TRUNK_DIGITS[landing % 10]) && (landing < 10 || isTrunkWall(world, cell, TRUNK_TENS_Y, TRUNK_DIGITS[landing / 10]))) {
            numbered += 1;
        }
    }
    uint weighed = 0;
    foreach (band; 1 .. TRUNK_BANDS + 1) {
        uint cell = TRUNK_SEAM_FIRST * cells + (TRUNK_KEEL_FIRST - TRUNK_SEAM_FIRST) * cells * band / TRUNK_BANDS;
        if (isTrunkWall(world, cell + 1, TRUNK_BAND_NUMBER_Y, WEIGHT_BAND)) {
            weighed += 1;
        }
    }
    world.claim(Topic.structures, "Every one of a trunk's 43 landings has its number on the wall in digit blocks, counting up from the foot, and over each of the ground trunk's weight bands is the one weight band block that reads the weight where it stands.", numbered == TRUNK_LANDINGS && weighed == TRUNK_BANDS, Measure.of("landings numbered", numbered), Measure.of("bands with a weight band block", weighed));
}

enum uint HULL_TURNS = 72;
enum double HULL_TURN_DEGREES = 5;
enum double HULL_MINE_SECONDS = 12;

void trunkHull(ref Script world) {
    world.structure("ship");
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory = Inventory.init;
    const(MiningRules)* mining = &world.game.tables.mining;
    world.game.store(Stack((*mining).toolFor((*mining).highestMiningTier()), 1));
    uint turns = 0;
    while (turns < HULL_TURNS && !walk.isMaterial(world, world.targetMaterial(), "ship:hull")) {
        world.look(degrees(HULL_TURN_DEGREES), degrees(0));
        world.step();
        turns += 1;
    }
    world.check(walk.isMaterial(world, world.targetMaterial(), "ship:hull"), "no hull within reach of the trunk's door");
    uint tier = world.game.miningTier();
    world.press(HULL_MINE_SECONDS, Key.mine);
    world.claim(Topic.blocks, "A ship's hull cannot be broken with any tool.", walk.isMaterial(world, world.targetMaterial(), "ship:hull") && tier > 0 && world.game.inventory.countOf(world.game.named("ship:hull")) == 0, Measure.of("mining tier held", tier), Measure.of("seconds spent mining it", HULL_MINE_SECONDS));
}
