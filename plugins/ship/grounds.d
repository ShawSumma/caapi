module plugins.ship.grounds;

import common.material : has, including;
import common.worldgen.greattree : GreatTree, LimbMade, Limbs;
import common.worldgen.palette : Bounds, ClimeRule, GrownRule, GroundDress, LandFrom, Palette, Ramps, Step;
import plugins.air.air : Air, Atmosphere, addAir, addTide;
import plugins.caves.tables : CaveMaterials = Materials, Over, Rules, Stack;
import plugins.caves.themes : Growths, Layers, beams, beginning, chandelier, columns, drips, spikes, stumps, teeth;
import plugins.earth.blocks : BaseBlocks;
import plugins.earth.terrain : ANY;
import plugins.ship.blocks : ShipBlocks;
import plugins.ship.ship : MONU_PRESSURE, OCHRE_PRESSURE, TOXIC_PRESSURE;
import plugins.ship.tables : MoonDresses;
import plugins.ship.tags : MONU, OCHRE, TOXIC;
import plugins.ship.trunk : LANDINGS;

enum float SEA = 0;
enum float OCHRE_THINS = 0.75f * LANDINGS;

MoonDresses dressMoons(ref Palette palette, ref Atmosphere atmosphere, ref const BaseBlocks base, ref const ShipBlocks blocks) {
    plantOnTurf(palette, base, blocks);
    MoonDresses dresses;
    dresses.ochre = palette.addDress(ochreDress(palette, base, blocks));
    dresses.toxic = palette.addDress(toxicDress(base, blocks));
    dresses.monu = palette.addDress(monuDress(base, blocks));
    airMoons(atmosphere, dresses);
    return dresses;
}

void plantOnTurf(ref Palette palette, ref const BaseBlocks base, ref const ShipBlocks blocks) {
    foreach (ref ground; palette.plantGrounds.slice()) {
        if (ground.has(base.dirt)) {
            ground = ground.including(blocks.turf).including(blocks.dryTurf);
        }
    }
    foreach (ref tree; palette.trees.slice()) {
        if (tree.ground.has(base.dirt)) {
            tree.ground = tree.ground.including(blocks.turf).including(blocks.dryTurf);
        }
    }
}

void airMoons(ref Atmosphere atmosphere, ref const MoonDresses dresses) {
    atmosphere.addAir(dresses.ochre, Air(OCHRE_PRESSURE, 0.08f, 0.9f, 1), -float.infinity, OCHRE_THINS);
    atmosphere.addAir(dresses.ochre, Air(OCHRE_PRESSURE, 0.08f, 0.9f, 1, 0.3f), 1);
    atmosphere.addAir(dresses.ochre, Air(OCHRE_PRESSURE, 0.08f, 0.9f, 1, 0.8f), 2.5f);
    atmosphere.addAir(dresses.toxic, Air(TOXIC_PRESSURE, 0.06f, 0, 0.2f, 1, 0.003f, 1));
    atmosphere.addAir(dresses.monu, Air(0.31f, 0.97f, 0, 5));
    atmosphere.addAir(dresses.monu, Air(MONU_PRESSURE, 0.76f, 0.24f, 4, 0.2f), -2);
    atmosphere.addAir(dresses.monu, Air(0.2f, 0.68f, 0.32f, 1, 0.4f), 0.4f);
    atmosphere.addAir(dresses.monu, Air(0.13f, 0.59f, 0.41f, 0.25f, 0.6f), 1.2f);
    atmosphere.addAir(dresses.monu, Air(0.09f, 0.54f, 0.46f, 0, 0.8f), 2);
    atmosphere.addAir(dresses.monu, Air(0.03f, 0.5f, 0.5f, 0, 0.9f), 3);
    atmosphere.addAir(dresses.monu, Air(0.004f, 0.5f, 0.5f, 0, 1), 4);
    atmosphere.addTide(dresses.monu, 0.3f, 600);
}

GroundDress ochreDress(ref Palette palette, ref const BaseBlocks base, ref const ShipBlocks blocks) {
    uint fern = palette.addGreatTree(ochreFern(base, blocks));
    uint cap = palette.addGreatTree(ochreCap(base));
    uint oak = palette.addGreatTree(ochreOak(base));
    uint birch = palette.addGreatTree(ochreBirch(base));
    uint bloom = palette.addGreatTree(ochreBloom(base));
    GroundDress dress = {cover: blocks.dryTurf, soil: base.clay, sea: base.water, seaLevel: SEA};
    dress.lay(
        ClimeRule(base.ferricSandstone, Bounds.above(1.6f)),
        ClimeRule(base.sand, Bounds.below(0.05f)),
        ClimeRule(blocks.turf, ANY, ANY, Bounds.above(0.3f)),
        ClimeRule(base.clay, Bounds.above(0.9f), ANY, Bounds.above(-0.05f)),
        ClimeRule(base.ferricSand, ANY, ANY, Bounds.below(-0.45f)));
    dress.shape(Step(-4, -1.2f), Step(-1.6f, -0.05f), Step(-0.8f, 0.12f), Step(0, 0.3f), Step(3, 3.3f));
    dress.sow(0.06f,
        ClimeRule(base.fern, ANY, ANY, Bounds.above(0.3f)),
        ClimeRule(base.moss, Bounds.above(1.2f)),
        ClimeRule(base.thornbush, ANY, ANY, Bounds.below(-0.45f)),
        ClimeRule(base.flower));
    dress.grow(8,
        GrownRule(fern, 3, Bounds.above(0.15f), Bounds.below(0.6f)),
        GrownRule(cap, 2, Bounds.above(-0.1f), Bounds.below(1)),
        GrownRule(oak, 3, ANY, Bounds.below(1.6f)),
        GrownRule(birch, 2, ANY, Bounds.above(0.4f)),
        GrownRule(bloom, 1, Bounds.below(0.1f), Bounds.below(1.2f)));
    return dress;
}

GroundDress toxicDress(ref const BaseBlocks base, ref const ShipBlocks blocks) {
    GroundDress dress = {cover: blocks.sulfurCrust, soil: base.basalt, sea: base.lava, seaLevel: SEA};
    dress.lay(
        ClimeRule(base.basalt, Bounds.above(0.9f)),
        ClimeRule(blocks.saltPan, Bounds.below(0.3f), ANY, Bounds.below(-0.2f)),
        ClimeRule(blocks.ventAsh, ANY, ANY, Bounds.above(0.2f)));
    dress.shape(Step(-3, -2.8f), Step(-0.3f, -0.06f), Step(-0.1f, 0.12f), Step(0.2f, 0.12f), Step(0.6f, 0.85f), Step(3, 3.25f));
    return dress;
}

GroundDress monuDress(ref const BaseBlocks base, ref const ShipBlocks blocks) {
    GroundDress dress = {cover: base.basalt, soil: blocks.wolfram, sea: blocks.peroxide, seaLevel: SEA, terrace: 0.55f, riser: 0.12f, ramps: Ramps(0.7f, 0.2f), from: LandFrom.foot};
    dress.lay(
        ClimeRule(base.regolith, Bounds.above(4.2f)),
        ClimeRule(blocks.mesaSand, Bounds.above(1.9f)),
        ClimeRule(base.slate, Bounds.above(0.9f), ANY, Bounds.above(0.2f)),
        ClimeRule(base.basalt, Bounds.above(0.6f)),
        ClimeRule(base.ferricSand, ANY, ANY, Bounds.below(-0.3f)),
        ClimeRule(base.gravel, ANY, ANY, Bounds.above(0.3f)),
        ClimeRule(base.andesite));
    dress.shape(Step(-3, -2.2f), Step(-0.35f, -0.3f), Step(-0.25f, 0.02f), Step(0, 0.4f), Step(0.12f, 0.6f), Step(0.35f, 1.7f), Step(0.6f, 2.3f), Step(0.9f, 3), Step(1.4f, 4), Step(1.8f, 4.45f), Step(4, 4.6f));
    return dress;
}

GreatTree ochreOak(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.oakLog, leaves: base.oakLeaves, leastTrunk: 11, mostTrunk: 16, girth: 1.8};
    Limbs crown = {tip: 0.5, tipLeaves: 4};
    Limbs boughs = {count: 4, from: 0.55, angle: 55, length: 0.35, width: 0.5, tip: 0.6, tipLeaves: 3};
    tree.limbs.add(crown);
    tree.limbs.add(boughs);
    return tree;
}

GreatTree ochreBirch(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.birchLog, leaves: base.birchLeaves, leastTrunk: 10, mostTrunk: 15, girth: 1.2};
    Limbs crown = {tip: 0.5, tipLeaves: 3};
    Limbs boughs = {count: 3, from: 0.55, angle: 55, length: 0.28, width: 0.5, tip: 0.6, tipLeaves: 2.25};
    tree.limbs.add(crown);
    tree.limbs.add(boughs);
    return tree;
}

GreatTree ochreFern(ref const BaseBlocks base, ref const ShipBlocks blocks) {
    GreatTree tree = {wood: blocks.fernStalk, leaves: base.fern, girth: 1.5};
    Limbs fronds = {count: 6, from: 0.7, around: 60, angle: 40, spread: 4, length: 3.2, width: 0.5, tip: 0.6, twigLeaves: 1.6};
    tree.limbs.add(Limbs.init);
    tree.limbs.add(fronds);
    return tree;
}

GreatTree ochreCap(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.mushroomStem, leaves: base.mushroomCap, leastTrunk: 8, mostTrunk: 15, girth: 1.6};
    Limbs crown = {tip: 0.5, tipLeaves: 2.6};
    Limbs gills = {count: 6, from: 1, around: 60, angle: 100, length: 0.4, width: 1.6, made: LimbMade.leaves};
    tree.limbs.add(crown);
    tree.limbs.add(gills);
    return tree;
}

GreatTree ochreBloom(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.flowerStem, leaves: base.petals, leastTrunk: 6, mostTrunk: 11, girth: 1};
    Limbs crown = {tip: 0.7, tipLeaves: 2.6};
    Limbs petals = {count: 6, from: 1, around: 60, angle: 100, length: 0.42, width: 1.8, made: LimbMade.leaves};
    tree.limbs.add(crown);
    tree.limbs.add(petals);
    return tree;
}

GreatTree ochreArch(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.oakLog, leaves: base.oakLeaves, uneven: 0.25};
    Limbs side = {angle: 62, spread: 14, length: 1, width: 0.55, tip: 0.5, wander: 7, elevation: 12, steer: 5, tipLeaves: 4.2};
    Limbs twigs = {count: 3, from: 0.35, angle: 48, spread: 12, length: 0.55, shorter: 0.3, width: 0.6, tip: 0.7, twigLeaves: 2.8, tipLeaves: 3.8};
    tree.limbs.add(Limbs.init);
    tree.limbs.add(side);
    tree.limbs.add(twigs);
    return tree;
}

void hollowMoons(ref CaveMaterials caves, ref const BaseBlocks base, ref const ShipBlocks blocks) {
    caves.stacks.add(monuStack(base, blocks));
    caves.stacks.add(toxicStack(base, blocks));
    caves.stacks.add(ochreStack(base));
}

Stack ochreStack(ref const BaseBlocks base) {
    Rules clayHollows = {floorThreshold: 0.45, patched: base.clay, elsewhere: base.ferricSandstone, ceilingOdds: 0.07, veinOdds: 0.2, lit: base.sunlight, veined: base.copperOre, formations: Growths.of(drips(base.clay), stumps(base.ferricSandstone))};
    Rules grottos = {floorThreshold: 0.6, patched: base.water, elsewhere: base.limestone, ceilingOdds: 0.05, veinOdds: 0.15, lit: base.sunlight, veined: base.copperOre, formations: Growths.of(columns(base.limestone), teeth(base.dolomite))};
    return Stack(OCHRE, Over.anywhere, Layers.of(clayHollows, grottos.beginning(1.5)));
}

Stack toxicStack(ref const BaseBlocks base, ref const ShipBlocks blocks) {
    Rules galleries = {floorThreshold: 0.4, patched: blocks.sulfurCrust, elsewhere: base.basalt, ceilingOdds: 0.05, veinOdds: 0.25, lit: base.lightPanel, veined: base.sulfur, formations: Growths.of(drips(blocks.sulfurCrust), stumps(blocks.sulfurCrust))};
    Rules lakes = {floorThreshold: 0.55, patched: base.lava, elsewhere: blocks.sulfurCrust, ceilingOdds: 0.04, veinOdds: 0.3, lit: base.sunlight, veined: base.sulfur, formations: Growths.of(columns(base.basalt), teeth(base.sulfur))};
    return Stack(TOXIC, Over.anywhere, Layers.of(galleries, lakes.beginning(1.6)));
}

Stack monuStack(ref const BaseBlocks base, ref const ShipBlocks blocks) {
    Rules vugs = {floorThreshold: 0.45, patched: blocks.peroxide, elsewhere: base.gravel, ceilingOdds: 0.03, veinOdds: 0.3, lit: base.lightPanel, veined: blocks.wolfram, formations: Growths.of(columns(base.basalt), teeth(base.basalt))};
    Rules seams = {floorThreshold: 0.5, patched: base.gravel, elsewhere: base.slate, ceilingOdds: 0.04, veinOdds: 0.4, lit: base.lightPanel, veined: base.copperOre, formations: Growths.of(columns(base.ironOre), teeth(base.slate))};
    Rules lode = {floorThreshold: 0.5, patched: blocks.wolfram, elsewhere: base.gabbro, ceilingOdds: 0.04, veinOdds: 0.45, lit: base.lightPanel, veined: blocks.wolfram, formations: Growths.of(beams(blocks.wolfram))};
    Rules furnace = {floorThreshold: 0.55, patched: base.lava, elsewhere: base.basalt, ceilingOdds: 0.05, veinOdds: 0.25, lit: base.sunlight, veined: blocks.wolfram, formations: Growths.of(chandelier(base.steel), spikes(blocks.wolfram))};
    return Stack(MONU, Over.anywhere, Layers.of(vugs, seams.beginning(0.8), lode.beginning(1.4), furnace.beginning(2.6)));
}
