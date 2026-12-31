module check.trunk;

import core.stdc.math : fabs;
import check.claims : Measure, Topic, claim;
import check.script : Script, degrees;
import check.shippaths : ShipFoot, TRUNK_KEEL_CHECKED_FROM, TRUNK_STAND_X, enterShip, shipGround;
import walk = check.walk;
import base.numbers : higherOf;
import base.units : Length;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.gravity : ensureGravityAt;
import common.material : Material;
import common.worldgen.site : Turn;
import common.worldgen.structure : SiteFrame, edgeCells, forwarded, moveToLevel, turnSite;
import plugins.controls.keys : Key;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : itemOf;
import plugins.mining.mining : MiningRules, highestMiningTier, toolFor;
import plugins.ship.trunk : KEEL_FIRST_LANDING, SEAM_FIRST_LANDING;

enum uint TRUNK_BANDS = 4;
enum uint TRUNK_SEAM_FIRST = SEAM_FIRST_LANDING;
enum uint TRUNK_KEEL_FIRST = KEEL_FIRST_LANDING;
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
    enterShip(world);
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
enum float TRUNK_WEIGHT_BAND_Y = 2.5f;

bool isTrunkWall(ref Script world, float cell, float across, Material material) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ShipFoot.scene), Turn.pitchUp);
    int cells = edgeCells(graph.layout.dimension);
    int edge = cast(int)(cell / cells);
    SiteFrame near = graph.view.moveToLevel(forwarded(up, edge), 0);
    Position at = walk.columnPosition(world, near, TRUNK_WALL_X, across, cell - edge * cells + 0.5f);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    return walk.isOf(walk.generatedAt(world, at), material);
}

void trunkWeightBands(ref Script world) {
    enterShip(world);
    uint cells = edgeCells(world.game.world.graph.layout.dimension);
    uint weighed = 0;
    foreach (band; 1 .. TRUNK_BANDS + 1) {
        uint cell = TRUNK_SEAM_FIRST * cells + (TRUNK_KEEL_FIRST - TRUNK_SEAM_FIRST) * cells * band / TRUNK_BANDS;
        if (isTrunkWall(world, cell + 1, TRUNK_WEIGHT_BAND_Y, world.content.laid.ship.gravityGauge)) {
            weighed += 1;
        }
    }
    world.claim(Topic.structures, "Over each of the ground trunk's weight bands is the one weight band block that reads the weight where it stands.", weighed == TRUNK_BANDS, Measure.of("bands with a weight band block", weighed));
}

enum uint HULL_TURNS = 72;
enum double HULL_TURN_DEGREES = 5;
enum double HULL_MINE_SECONDS = 12;

void trunkHull(ref Script world) {
    enterShip(world);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory = Inventory.init;
    const(MiningRules)* mining = &world.game.tables.mining;
    world.game.store(Stack((*mining).toolFor((*mining).highestMiningTier()), 1));
    uint turns = 0;
    while (turns < HULL_TURNS && !walk.isOf(world.targetMaterial(), world.content.laid.ship.hull)) {
        world.look(degrees(HULL_TURN_DEGREES), degrees(0));
        world.step();
        turns += 1;
    }
    world.check(walk.isOf(world.targetMaterial(), world.content.laid.ship.hull), "no hull within reach of the trunk's door");
    uint tier = world.game.miningTier();
    world.press(HULL_MINE_SECONDS, Key.mine);
    world.claim(Topic.blocks, "A ship's hull cannot be broken with any tool.", walk.isOf(world.targetMaterial(), world.content.laid.ship.hull) && tier > 0 && world.game.inventory.countOf(itemOf(world.content.laid.ship.hull)) == 0, Measure.of("mining tier held", tier), Measure.of("seconds spent mining it", HULL_MINE_SECONDS));
}
