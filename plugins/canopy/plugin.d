module plugins.canopy.plugin;

import base.array : Array;
import common.material : Material, Materials;
import common.worldgen.greattree : GreatTree, LimbMade, Limbs;
import plugins.canopy.plan : CANOPY, CANOPY_AREA, Canopy, Timber;
import plugins.chests.storage : Find;
import plugins.crafting.crafting : CraftingTables, InsightRule;
import plugins.crafting.facts : Fact, Facts;
import plugins.crafting.items : itemOf;
import plugins.earth.blocks : BaseBlocks, solid;
import plugins.library.plugin : LibraryBlocks;
import plugins.map.areas : AreaId, AreaKind, addArea;
import plugins.pharmacology.blocks : LabBlocks;
import plugins.session.plugin : GameContent;

struct CanopyBlocks {
    Material hamper;
}

CanopyBlocks layCanopyBlocks(ref Materials materials) {
    return CanopyBlocks(materials.solid("chest", 0x8c6236, 0.1f));
}

void addCanopy(ref CraftingTables craft, ref Facts known, ref const GameContent game, ref const CanopyBlocks blocks) {
    known.of(blocks.hamper).facts.set(Fact.container);
    known.of(blocks.hamper).rests = game.blocks.chest;
    known.stocks(blocks.hamper, 3,
        Find(game.wares.copperBar, 3, 3),
        Find(game.wares.lens, 3, 2),
        Find(game.wares.charcoal, 9, 2),
        Find(itemOf(game.base.berries), 3, 2),
        Find(itemOf(game.blocks.spool), 1, 1),
        Find(game.wares.shears, 1, 1));
    craft.addInsight(InsightRule.reading("The canopy", "A stair winds up every great tree from landing to landing. Limbs lead out from the landings, each with steps cut in it or a vine along it, and fork again and again without end. Huts, gardens and workplaces sit in the forks, and bridges join some of them.", game.groups.pamphlets));
}

void addCanopyAreas(ref Array!AreaKind kinds, AreaId greatTreeArea) {
    AreaKind canopy = {title: "Canopy", within: greatTreeArea.around, room: CANOPY_AREA, sight: CANOPY};
    addArea(kinds, canopy);
}

GreatTree twigTree(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.oakLog, leaves: base.oakLeaves, uneven: 0.25};
    tree.limbs.add(Limbs.init);
    Limbs side = {angle: 58, spread: 16, length: 1, width: 0.5, tip: 0.6, wander: 9, elevation: 45, steer: 9, tipLeaves: 3};
    tree.limbs.add(side);
    Limbs twig = {count: 2, from: 0.4, angle: 48, spread: 14, length: 0.5, shorter: 0.3, width: 0.7, tip: 0.8, tipLeaves: 2.4};
    tree.limbs.add(twig);
    return tree;
}

GreatTree perchOak(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.oakLog, leaves: base.oakLeaves, leastTrunk: 6, mostTrunk: 9, girth: 1.2, uneven: 0.2};
    Limbs crown = {tip: 0.6, wander: 4, elevation: 90, steer: 3, tipLeaves: 3.2};
    Limbs boughs = {count: 5, from: 0.5, angle: 60, spread: 10, length: 0.45, shorter: 0.3, width: 0.6, tip: 0.6, tipLeaves: 2.7};
    tree.limbs.add(crown);
    tree.limbs.add(boughs);
    return tree;
}

GreatTree perchCherry(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.cherryLog, leaves: base.cherryLeaves, leastTrunk: 5, mostTrunk: 8, girth: 1, uneven: 0.2};
    Limbs crown = {tip: 0.7, wander: 8, elevation: 85, steer: 3, tipLeaves: 2.8};
    Limbs boughs = {count: 6, from: 0.4, angle: 68, spread: 10, length: 0.6, shorter: 0.3, width: 0.7, tip: 0.7, tipLeaves: 2.6};
    tree.limbs.add(crown);
    tree.limbs.add(boughs);
    return tree;
}

GreatTree perchPalm(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.jungleLog, leaves: base.jungleLeaves, leastTrunk: 6, mostTrunk: 9, girth: 0.9};
    Limbs crown = {tip: 0.8, wander: 5, elevation: 86, steer: 2};
    Limbs fronds = {count: 8, from: 1, around: 45, angle: 62, spread: 8, length: 0.7, elevation: -35, steer: 16, twigLeaves: 1, made: LimbMade.leaves};
    tree.limbs.add(crown);
    tree.limbs.add(fronds);
    return tree;
}

GreatTree perchMaple(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.mapleLog, leaves: base.mapleLeaves, leastTrunk: 6, mostTrunk: 9, girth: 1.1, uneven: 0.2};
    Limbs crown = {tip: 0.6, tipLeaves: 2.8};
    Limbs boughs = {count: 5, from: 0.45, angle: 42, spread: 8, length: 0.5, shorter: 0.2, width: 0.6, tip: 0.6, twigLeaves: 1.6, tipLeaves: 2.4};
    tree.limbs.add(crown);
    tree.limbs.add(boughs);
    return tree;
}

void canopyFrom(ref Canopy into, ref const GameContent game, ref const LabBlocks labs, ref const LibraryBlocks library, ref const CanopyBlocks blocks) {
    const(BaseBlocks)* base = &game.base;
    with (into.materials) {
        turf = base.lushGrass;
        soil = base.dirt;
        limb = base.oakLog;
        leaves = base.oakLeaves;
        plank = base.woodPlanks;
        rail = base.sprucePlanks;
        vine = base.hangvine;
        fruit = base.hangfruit;
        water = base.water;
        pane = base.glass;
        seat = base.sprucePlanks;
        bedding = base.carpet;
        chest = blocks.hamper;
        workbench = game.blocks.workbench;
        furnace = game.blocks.furnace;
        bench = labs.bench;
        press = labs.press;
        sieve = game.blocks.sieve;
        shelf = base.sprucePlanks;
        books = library.linenBooks;
        pamphlet = game.blocks.pamphlet;
        twigs = twigTree(*base);
        plants = typeof(plants).of(base.fern, base.flower, base.moss, base.berries, base.thornbush);
        timbers = typeof(timbers).of(
            Timber(base.birchPlanks, base.spruceLog, base.sprucePlanks),
            Timber(base.maplePlanks, base.jungleLog, base.oakLeaves),
            Timber(base.sprucePlanks, base.birchLog, base.cherryPlanks),
            Timber(base.acaciaPlanks, base.birchLog, base.spruceLeaves),
            Timber(base.cherryPlanks, base.spruceLog, base.sprucePlanks));
        trees.add(perchOak(*base));
        trees.add(perchCherry(*base));
        trees.add(perchPalm(*base));
        trees.add(perchMaple(*base));
    }
}
