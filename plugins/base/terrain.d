module plugins.base.terrain;

import common.look : Look, Sky;
import common.material : ByteColor, Material, MaterialSet, including, joined;
import common.worldgen.palette : Bounds, ClimeRule, DRIFT_COUNT, Draw, Drift, Palette, Shape, Tree, TreePick, TreeRule;
import plugins.base.blocks : BaseBlocks;
import plugins.base.forms : BARE, BLOOM, BROAD, BUSH, CAP, COLUMN, CONE, FLAT, ROUND, TALL, WEEPING;

enum Bounds ANY = Bounds.init;

Look skyLook() {
    Sky sky = {glow: ByteColor.hex(0xb2d0f6), strength: 1.44f, takes: ByteColor.hex(0x162e57), redOverBlue: 3};
    return sky.look();
}

Shape landShape() {
    float[DRIFT_COUNT] keep = [Drift.broad: 0.92f, Drift.local: 0.5f, Drift.heat: 0.94f, Drift.wetness: 0.94f, Drift.strata: 0.8f, Drift.ruggedness: 0.9f, Drift.shield: 0.9f];
    float[DRIFT_COUNT] spread = [Drift.broad: 0.25f, Drift.local: 0.25f, Drift.heat: 0.3f, Drift.wetness: 0.3f, Drift.strata: 0.25f, Drift.ruggedness: 0.2f, Drift.shield: 0.2f];
    Shape made;
    made.keep = keep;
    made.spread = spread;
    made.ruggedThreshold = 0.22f;
    made.mountainHeight = 6;
    made.valleyDepth = 6;
    made.plainLimit = 0.08f;
    made.plainHills = 0.2f;
    made.swellRuggedThreshold = 0.4f;
    made.swellMountainHeight = 2.5f;
    made.lapseRate = 0.3f;
    made.coverDepth = 0.06f;
    made.coverRoughness = 0.03f;
    made.groundRoughness = 0.025f;
    made.roughnessSpacing = 0.2f;
    made.soilDepth = 0.4f;
    made.waterLevel = -1.1f;
    made.warmthClassLimit = 0.35f;
    made.rockBandDepths = [1.2f, 2.6f, 4.5f];
    made.wetnessClassLimits = [-0.2f, 0.3f];
    made.baseTreeDensity = 0.05f;
    made.wetnessPerTreeDensity = 4;
    made.leastTreeDensity = 0.01f;
    made.mostTreeDensity = 0.3f;
    made.plantDensity = 0.02f;
    made.veinOdds = 0.08f;
    made.veinFill = 0.7f;
    made.veinRadius = 2;
    return made;
}

void layTerrain(ref Palette palette, ref const BaseBlocks blocks) {
    palette.flatFill = blocks.dirt;
    palette.standIn = blocks.dirt;
    palette.sky = skyLook();
    palette.shape = landShape();
    layCovers(palette, blocks);
    laySoils(palette, blocks);
    layRocks(palette, blocks);
    layPlants(palette, blocks);
    layTrees(palette, blocks);
}

void layCovers(ref Palette palette, ref const BaseBlocks blocks) {
    palette.cover.append(ClimeRule(blocks.snow, ANY, Bounds.below(-0.75f)));
    palette.cover.append(ClimeRule(blocks.snow, Bounds.above(-0.5f), Bounds.below(-0.65f)));
    palette.cover.append(ClimeRule(blocks.snow, Bounds.above(0.5f), Bounds.below(-0.3f)));
    palette.cover.append(ClimeRule(blocks.snow, Bounds.above(1.1f), Bounds.below(-0.05f)));
    palette.cover.append(ClimeRule(blocks.andesite, Bounds.above(2.2f)));
    palette.cover.append(ClimeRule(blocks.gravel, Bounds.below(-1.6f)));
    palette.cover.append(ClimeRule(blocks.sand, Bounds.below(-1.02f)));
    palette.cover.append(ClimeRule(blocks.gravel, ANY, Bounds.below(-0.15f), Bounds.below(-0.2f)));
    palette.cover.append(ClimeRule(blocks.coarseGrass, ANY, Bounds.below(-0.15f)));
    palette.cover.append(ClimeRule(blocks.ferricSand, ANY, Bounds.above(0.45f), Bounds.below(-0.65f)));
    palette.cover.append(ClimeRule(blocks.sand, ANY, Bounds.above(0.45f), Bounds.below(-0.35f)));
    palette.cover.append(ClimeRule(blocks.mud, ANY, Bounds.above(0.1f), Bounds.above(0.75f)));
    palette.cover.append(ClimeRule(blocks.lushGrass, ANY, Bounds.above(0.1f), Bounds.above(0.45f)));
    palette.cover.append(ClimeRule(blocks.mudGrass, ANY, ANY, Bounds.above(0.45f)));
    palette.cover.append(ClimeRule(blocks.dryGrass, ANY, Bounds.above(0.25f), Bounds.below(-0.05f)));
    palette.cover.append(ClimeRule(blocks.grass));
}

void laySoils(ref Palette palette, ref const BaseBlocks blocks) {
    palette.soil.append(ClimeRule(blocks.andesite, Bounds.above(2.2f)));
    palette.soil.append(ClimeRule(blocks.sand, Bounds.below(-1.02f)));
    palette.soil.append(ClimeRule(blocks.ferricSand, ANY, Bounds.above(0.45f), Bounds.below(-0.65f)));
    palette.soil.append(ClimeRule(blocks.sand, ANY, Bounds.above(0.45f), Bounds.below(-0.35f)));
    palette.soil.append(ClimeRule(blocks.clay, ANY, ANY, Bounds.above(0.5f)));
    palette.soil.append(ClimeRule(blocks.clayLoam, ANY, ANY, Bounds.above(0.2f)));
    palette.soil.append(ClimeRule(blocks.dirt, ANY, ANY, Bounds.above(-0.1f)));
    palette.soil.append(ClimeRule(blocks.sandyLoam));
    palette.fluids.append(ClimeRule(blocks.ice, ANY, Bounds.below(-0.75f)));
    palette.fluids.append(ClimeRule(blocks.water));
}

void layRocks(ref Palette palette, ref const BaseBlocks blocks) {
    palette.rocks = [
        [[blocks.sandstone, blocks.ferricSandstone], [blocks.shale, blocks.shale], [blocks.limestone, blocks.limestone]],
        [[blocks.slate, blocks.slate], [blocks.dolomite, blocks.marble], [blocks.marble, blocks.marble]],
        [[blocks.granite, blocks.granite], [blocks.diorite, blocks.diorite], [blocks.andesite, blocks.andesite]],
        [[blocks.gabbro, blocks.olivine], [blocks.basalt, blocks.basalt], [blocks.gabbro, blocks.gabbro]],
    ];
    palette.addVeins(blocks.ironOre, blocks.granite, blocks.diorite, blocks.andesite, blocks.gabbro, blocks.basalt, blocks.olivine);
    palette.addVeins(blocks.copperOre, blocks.marble, blocks.slate);
    palette.addVeins(blocks.sulfur, blocks.limestone, blocks.dolomite, blocks.shale, blocks.sandstone, blocks.ferricSandstone);
}

void layPlants(ref Palette palette, ref const BaseBlocks blocks) {
    MaterialSet planted = blocks.plantGround();
    palette.plantGrounds[blocks.fern.id] = planted;
    palette.plantGrounds[blocks.flower.id] = planted;
    palette.plantGrounds[blocks.thornbush.id] = planted.including(blocks.sand).including(blocks.ferricSand);
    palette.plantGrounds[blocks.moss.id] = planted.including(blocks.snow).including(blocks.gravel);
    palette.plantGrounds[blocks.rockglow.id] = blocks.rockGround();
    palette.plants.append(ClimeRule(blocks.thornbush, ANY, Bounds.above(0.45f), Bounds.below(-0.35f)));
    palette.plants.append(ClimeRule(blocks.moss, ANY, Bounds.below(-0.75f)));
    palette.plants.append(ClimeRule(blocks.moss, Bounds.above(-0.5f), Bounds.below(-0.65f)));
    palette.plants.append(ClimeRule(blocks.moss, Bounds.above(0.5f), Bounds.below(-0.3f)));
    palette.plants.append(ClimeRule(blocks.fern, ANY, ANY, Bounds.above(0.45f)));
    palette.plants.append(ClimeRule(blocks.flower));
}

void layTrees(ref Palette palette, ref const BaseBlocks blocks) {
    MaterialSet planted = blocks.plantGround();
    MaterialSet boggy = planted.including(blocks.mud);
    MaterialSet frozen = planted.including(blocks.snow).including(blocks.gravel);
    MaterialSet desert = MaterialSet.of(blocks.sand, blocks.ferricSand);
    uint oak = palette.addTree(Tree(ROUND, 4, 2, 2, blocks.oakLog, blocks.oakLeaves, Material.none, planted));
    uint birch = palette.addTree(Tree(ROUND, 5, 2, 2, blocks.birchLog, blocks.birchLeaves, Material.none, planted));
    uint spruce = palette.addTree(Tree(CONE, 5, 3, 2, blocks.spruceLog, blocks.spruceLeaves, Material.none, planted));
    uint bigOak = palette.addTree(Tree(BROAD, 5, 2, 3, blocks.oakLog, blocks.oakLeaves, Material.none, planted));
    uint cherry = palette.addTree(Tree(ROUND, 4, 2, 2, blocks.cherryLog, blocks.cherryLeaves, Material.none, planted));
    uint maple = palette.addTree(Tree(ROUND, 4, 3, 2, blocks.mapleLog, blocks.mapleLeaves, Material.none, planted));
    uint willow = palette.addTree(Tree(WEEPING, 5, 2, 2, blocks.oakLog, blocks.willowLeaves, Material.none, boggy));
    uint jungle = palette.addTree(Tree(TALL, 7, 3, 2, blocks.jungleLog, blocks.jungleLeaves, Material.none, planted));
    uint acacia = palette.addTree(Tree(FLAT, 3, 2, 3, blocks.acaciaLog, blocks.acaciaLeaves, Material.none, planted));
    uint shrub = palette.addTree(Tree(BUSH, 0, 1, 1, blocks.oakLog, blocks.oakLeaves, Material.none, boggy));
    uint snag = palette.addTree(Tree(BARE, 3, 3, 1, blocks.spruceLog, Material.none, Material.none, frozen));
    uint cactus = palette.addTree(Tree(COLUMN, 2, 3, 1, blocks.cactus, Material.none, Material.none, desert));
    uint giantMushroom = palette.addTree(Tree(CAP, 4, 3, 3, blocks.mushroomStem, blocks.mushroomCap, Material.none, boggy));
    uint giantFlower = palette.addTree(Tree(BLOOM, 5, 3, 2, blocks.flowerStem, blocks.petals, blocks.pollen, planted));
    palette.addTreeRule(TreeRule(ANY, Bounds.above(0.45f), Bounds.below(-0.35f)), TreePick(cactus));
    palette.addTreeRule(TreeRule(ANY, Bounds.below(-0.75f), ANY, Draw.choice, 3), TreePick(snag));
    palette.addTreeRule(TreeRule(Bounds.above(0.5f), Bounds.below(-0.3f), ANY, Draw.choice, 3), TreePick(snag));
    palette.addTreeRule(TreeRule(ANY, Bounds.below(-0.45f)), TreePick(spruce));
    palette.addTreeRule(TreeRule(ANY, Bounds.below(-0.2f), ANY, Draw.choice, 6), TreePick(birch));
    palette.addTreeRule(TreeRule(ANY, Bounds.below(-0.2f)), TreePick(spruce));
    palette.addTreeRule(TreeRule(ANY, ANY, ANY, Draw.roll, 8), TreePick(shrub));
    palette.addTreeRule(TreeRule(ANY, Bounds.above(0.25f), Bounds.above(0.45f), Draw.choice, 3), TreePick(bigOak));
    palette.addTreeRule(TreeRule(ANY, Bounds.above(0.25f), Bounds.above(0.45f)), TreePick(jungle));
    palette.addTreeRule(TreeRule(ANY, Bounds.above(0.25f), Bounds.below(-0.05f)), TreePick(acacia));
    palette.addTreeRule(TreeRule(ANY, ANY, Bounds.above(0.45f)), TreePick(willow), TreePick(bigOak), TreePick(oak), TreePick(giantMushroom));
    palette.addTreeRule(TreeRule(ANY, Bounds.below(0.05f)), TreePick(maple, 2), TreePick(birch), TreePick(oak), TreePick(giantMushroom));
    palette.addTreeRule(TreeRule.init, TreePick(oak, 2), TreePick(birch), TreePick(bigOak), TreePick(cherry), TreePick(maple), TreePick(giantFlower));
}
