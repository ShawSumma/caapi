module plugins.caves.themes;

import base.list : List;
import common.material : Material;
import common.worldgen.tags : KindTag;
import plugins.base.blocks : BaseBlocks;
import plugins.caves.plugin : CaveBlocks;
import plugins.caves.tables : Caves, Growing, Growth, MOST_GROWTHS, MOST_LAYERS, Over, Rules, Stack, Well;
import plugins.grounds.tags : BACKROOMS, CITY, WILD;
import plugins.vaults.tags : VAULTS;

enum double CRYSTALS_FROM = 2.05;
enum double CORUNDUM_FROM = 3.4;
enum double BUILT_SECOND = 2.9;
enum double BUILT_THIRD = 3.9;
enum double FUNGAL_FROM = 1.6;
enum double GLOW_FROM = 1.2;
enum double GYPSUM_FROM = 1.7;
enum double CRYSTAL_FROM = 2.2;
enum double EMBER_FROM = 2.8;
enum double TALL_DOME = 10.8;

alias Growths = List!(Growth, MOST_GROWTHS);
alias Layers = List!(Rules, MOST_LAYERS);

Caves cavesFrom(ref const BaseBlocks base, ref const CaveBlocks blocks) {
    Caves made;
    made.materials.stair = base.limestone;
    made.materials.lining = base.firedBrick;
    made.materials.drain = base.sprucePlanks;
    made.materials.rubble = base.gravel;
    made.materials.wells.add(Well(CITY, base.steel, base.concrete, 12));
    made.materials.wells.add(Well(BACKROOMS, base.concrete, base.wetConcrete, 31));
    made.materials.wells.add(Well(VAULTS, base.marble, base.sandstone, 10));
    Rules opening = {floorThreshold: 1, lit: base.lightPanel};
    made.materials.opening = opening;
    made.materials.open = openStack(base, blocks);
    made.materials.sealed = sealedStack(base, blocks);
    made.materials.stacks.add(cityStack(base, blocks));
    made.materials.stacks.add(backroomsStack(base));
    made.materials.stacks.add(vaultsStack(base));
    made.materials.stacks.add(wildStack(base));
    return made;
}

Rules beginning(Rules theme, double depth) {
    Rules made = theme;
    made.from = depth;
    return made;
}

Growth spikes(Material material) {
    return Growth(Growing.hanging, material, 3, 3, 2, 5, 1.2, 1.2);
}

Growth teeth(Material material) {
    return Growth(Growing.hanging, material, 3, 3, 1.6, 4, 1.3, 1.3);
}

Growth roots(Material material) {
    return Growth(Growing.hanging, material, 7, 7, 3.2, 8, 0.7, 1.2);
}

Growth stumps(Material material) {
    return Growth(Growing.standing, material, 3, 3, 2, 4, 1.6, 1.6);
}

Growth columns(Material material) {
    return Growth(Growing.standing, material, 4, 4, 3, 6, 1.8, 1.8);
}

Growth pillars(Material material) {
    return Growth(Growing.standing, material, 6, 6, 5.6, 11.2, 1.6, 1.6);
}

Growth chandelier(Material material) {
    return Growth(Growing.chandelier, material, 6, 9, 3, 7, 0.7, 1.1);
}

Growth beams(Material material) {
    return Growth(Growing.beam, material, 3, 5, 10, 18, 0.9, 1.9);
}

Growth icicles(ref const BaseBlocks base) {
    return Growth(Growing.hanging, base.ice, 7, 7, 2, 5, 0.9, 1.6);
}

Growth drips(Material material) {
    return Growth(Growing.hanging, material, 4, 4, 1.6, 4, 1.3, 1.3);
}

Growth stalks(ref const BaseBlocks base) {
    return Growth(Growing.standing, base.mushroomStem, 3, 3, 2.5, 5, 1.4, 1.4);
}

Stack cityStack(ref const BaseBlocks base, ref const CaveBlocks blocks) {
    Rules culvert = {floorThreshold: 0.45, patched: base.wetConcrete, elsewhere: base.gravel, ceilingOdds: 0.05, veinOdds: 0.08, lit: base.lightPanel, veined: base.firedBrick, formations: Growths.of(beams(base.steel))};
    Growth quartzPoints = Growth(Growing.standing, blocks.quartz, 4, 7, 2, 6, 1, 1.8);
    Growth quartzSpears = Growth(Growing.beam, blocks.quartz, 2, 4, 7, 14, 0.9, 1.5);
    Rules quartz = {floorThreshold: 0.7, patched: blocks.quartz, ceilingOdds: 0.03, veinOdds: 0.12, patchiness: 1, lit: blocks.fluorite, veined: blocks.quartz, formations: Growths.of(quartzPoints, quartzSpears)};
    Growth malachiteDrips = Growth(Growing.hanging, blocks.malachite, 4, 7, 2, 5, 1.2, 1.8);
    Growth malachiteStumps = Growth(Growing.standing, blocks.malachite, 3, 5, 1.5, 3, 1.8, 2.6);
    Rules malachite = {floorThreshold: 0.6, patched: blocks.malachite, elsewhere: base.limestone, ceilingOdds: 0.03, veinOdds: 0.16, patchiness: 1, lit: blocks.fluorite, veined: blocks.malachite, formations: Growths.of(malachiteDrips, malachiteStumps)};
    Growth pyriteClusters = Growth(Growing.standing, blocks.pyrite, 5, 9, 1.5, 3, 1.6, 2.4);
    Rules pyrite = {floorThreshold: 0.65, patched: blocks.pyrite, elsewhere: base.slate, ceilingOdds: 0.03, veinOdds: 0.16, patchiness: 1, lit: blocks.fluorite, veined: blocks.pyrite, formations: Growths.of(pyriteClusters)};
    Growth fluoriteChandelier = Growth(Growing.chandelier, blocks.fluorite, 6, 9, 3, 6, 0.8, 1.2);
    Growth fluoriteStumps = Growth(Growing.standing, blocks.fluorite, 2, 4, 1.5, 3, 1.4, 2);
    Rules fluorite = {floorThreshold: 0.65, patched: blocks.fluorite, ceilingOdds: 0.08, veinOdds: 0.04, patchiness: 1, lit: blocks.fluorite, veined: blocks.quartz, formations: Growths.of(fluoriteChandelier, fluoriteStumps)};
    Growth garnetClusters = Growth(Growing.standing, blocks.garnet, 5, 8, 1.5, 3.5, 1.5, 2.2);
    Rules garnet = {floorThreshold: 0.65, patched: blocks.garnet, elsewhere: base.shale, ceilingOdds: 0.03, veinOdds: 0.16, patchiness: 1, lit: blocks.fluorite, veined: blocks.garnet, formations: Growths.of(garnetClusters)};
    Growth corundumSpears = Growth(Growing.beam, blocks.corundum, 4, 6, 6, 12, 0.8, 1.3);
    Rules corundum = {floorThreshold: 0.72, patched: blocks.corundum, elsewhere: base.marble, ceilingOdds: 0.03, veinOdds: 0.1, patchiness: 1, lit: blocks.fluorite, veined: blocks.corundum, formations: Growths.of(corundumSpears)};
    return Stack(CITY, Over.anywhere, Layers.of(culvert, quartz.beginning(CRYSTALS_FROM), malachite.beginning(CRYSTALS_FROM), pyrite.beginning(CRYSTALS_FROM), fluorite.beginning(CRYSTALS_FROM), garnet.beginning(CRYSTALS_FROM), corundum.beginning(CORUNDUM_FROM)));
}

Stack backroomsStack(ref const BaseBlocks base) {
    Rules damp = {floorThreshold: 0.4, patched: base.dampCarpet, elsewhere: base.wetConcrete, ceilingOdds: 0.3, patchiness: 1, veinOdds: 0.3, lit: base.lightPanel, veined: base.ceilingTile, formations: Growths.of(pillars(base.concrete))};
    Rules flooded = {floorThreshold: 0.35, patched: base.water, elsewhere: base.carpet, ceilingOdds: 0.12, veinOdds: 0.2, lit: base.lightPanel, veined: base.stainedWallpaper, formations: Growths.of(pillars(base.plaster))};
    Rules boiler = {floorThreshold: 0.6, patched: base.lava, elsewhere: base.concrete, ceilingOdds: 0.04, veinOdds: 0.1, lit: base.sunlight, veined: base.mistStone, formations: Growths.of(beams(base.steel))};
    return Stack(BACKROOMS, Over.anywhere, Layers.of(damp, flooded.beginning(BUILT_SECOND), boiler.beginning(BUILT_THIRD)));
}

Stack vaultsStack(ref const BaseBlocks base) {
    Rules crypt = {floorThreshold: 0.5, patched: base.marble, elsewhere: base.sandstone, ceilingOdds: 0.04, veinOdds: 0.08, lit: base.sunlight, veined: base.mistStone, formations: Growths.of(pillars(base.marble))};
    Rules reliquary = {floorThreshold: 0.45, patched: base.ferricSandstone, elsewhere: base.marble, ceilingOdds: 0.05, veinOdds: 0.1, lit: base.sunlight, veined: base.mistStone, formations: Growths.of(chandelier(base.glass), spikes(base.limestone))};
    Rules drowned = {floorThreshold: 0.4, patched: base.water, elsewhere: base.marble, ceilingOdds: 0.03, veinOdds: 0.1, lit: base.lightPanel, veined: base.tideStone, formations: Growths.of(columns(base.ferricSandstone), teeth(base.marble))};
    return Stack(VAULTS, Over.anywhere, Layers.of(crypt, reliquary.beginning(BUILT_SECOND), drowned.beginning(BUILT_THIRD)));
}

Stack wildStack(ref const BaseBlocks base) {
    Rules rooted = {floorThreshold: 0.4, patched: base.moss, elsewhere: base.dirt, ceilingOdds: 0.02, lit: base.lightPanel, formations: Growths.of(roots(base.oakLog), stalks(base)), dome: TALL_DOME};
    Rules fungal = {floorThreshold: 0.45, patched: base.caveGrass, elsewhere: base.mud, ceilingOdds: 0.15, patchiness: 1, veinOdds: 0.1, lit: base.lightPanel, veined: base.mushroomCap, formations: Growths.of(roots(base.flowerStem), stalks(base))};
    return Stack(WILD, Over.risen, Layers.of(rooted, fungal.beginning(FUNGAL_FROM)));
}

Stack openStack(ref const BaseBlocks base, ref const CaveBlocks blocks) {
    Rules frost = {floorThreshold: -1, patched: base.iceSlush, ceilingOdds: 0.015, lit: base.lightPanel, formations: Growths.of(icicles(base)), dome: TALL_DOME};
    Rules glow = {floorThreshold: 0.5, patched: base.caveGrass, elsewhere: base.silt, ceilingOdds: 0.22, patchiness: 1, lit: base.lightPanel, formations: Growths.of(drips(base.tideStone), stumps(base.dolomite))};
    Rules gypsum = {floorThreshold: 0.42, patched: base.siltyLoam, ceilingOdds: 0.03, lit: base.lightPanel, formations: Growths.of(chandelier(base.snow), spikes(base.marble))};
    Rules crystal = {floorThreshold: 0.6, patched: base.silt, ceilingOdds: 0.012, lit: base.tideLight, formations: Growths.of(beams(blocks.selenite))};
    Rules ember = {floorThreshold: 0.58, patched: base.lava, ceilingOdds: 0.03, veinOdds: 0.12, lit: base.emberLight, veined: base.emberStone, formations: Growths.of(columns(base.basalt), teeth(base.emberStone))};
    return Stack(KindTag.init, Over.anywhere, Layers.of(frost, glow.beginning(GLOW_FROM), gypsum.beginning(GYPSUM_FROM), crystal.beginning(CRYSTAL_FROM), ember.beginning(EMBER_FROM)));
}

Stack sealedStack(ref const BaseBlocks base, ref const CaveBlocks blocks) {
    Rules frost = {floorThreshold: -1, patched: base.iceSlush, ceilingOdds: 0.04, veinOdds: 0.06, lit: base.lightPanel, veined: base.mistStone, formations: Growths.of(icicles(base)), dome: TALL_DOME};
    Rules glow = {floorThreshold: 0.3, patched: base.caveGrass, elsewhere: base.moss, ceilingOdds: 0.35, patchiness: 1, veinOdds: 0.08, lit: base.lightPanel, veined: base.tideStone, formations: Growths.of(drips(base.tideStone), stumps(base.tideStone))};
    Rules gypsum = {floorThreshold: 0.3, patched: base.siltyLoam, ceilingOdds: 0.06, veinOdds: 0.06, lit: base.lightPanel, veined: base.mistStone, formations: Growths.of(chandelier(base.snow), spikes(base.mistStone))};
    Rules crystal = {floorThreshold: 0.5, patched: base.silt, ceilingOdds: 0.03, veinOdds: 0.05, lit: base.tideLight, veined: base.tideStone, formations: Growths.of(beams(blocks.selenite))};
    Rules ember = {floorThreshold: 0.5, patched: base.lava, ceilingOdds: 0.06, veinOdds: 0.2, lit: base.emberLight, veined: base.emberStone, formations: Growths.of(columns(base.emberStone), teeth(base.emberStone))};
    return Stack(KindTag.init, Over.anywhere, Layers.of(frost, glow.beginning(GLOW_FROM), gypsum.beginning(GYPSUM_FROM), crystal.beginning(CRYSTAL_FROM), ember.beginning(EMBER_FROM)));
}
