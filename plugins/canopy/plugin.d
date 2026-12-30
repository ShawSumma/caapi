module plugins.canopy.plugin;

import base.array : Array;
import common.material : Material, Materials;
import common.worldgen.api : Declare;
import common.worldgen.greattree : GreatTree, LimbMade, Limbs;
import common.worldgen.grounds : GroundRooms;
import common.worldgen.sighting : Sighting;
import common.worldgen.site : Site;
import common.worldgen.world : Entered, World;
import plugins.base.blocks : BaseBlocks, solid;
import plugins.base.terrain : skyLook;
import plugins.canopy.canopy : CANOPY, CANOPY_AREA, arrivalOver, canopyRoom, declareCanopyTree;
import plugins.canopy.plan : Canopy, Timber;
import plugins.crafting.crafting : CraftingTables, InsightRule;
import plugins.crafting.items : itemOf;
import plugins.game.areas : AreaId, AreaKind, addArea;
import plugins.game.facts : Fact, Facts;
import plugins.game.plugin : GameContent;
import plugins.game.storage : Find;
import plugins.grounds.grounds : declareWild;
import plugins.grounds.plugin : greatTree;
import plugins.grounds.tags : WILD;
import plugins.library.plugin : LibraryBlocks;
import plugins.pharmacology.blocks : LabBlocks;
import plugins.turtle.turtle : Turtle;

enum uint TREE_RISE = 2;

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
    craft.addInsight(InsightRule.reading("The canopy", "Some great trees carry islands in their limbs, high over the land. A vine by the trunk climbs to the first ones and on to those above, and bridges join the islands of each height.", game.groups.pamphlets));
}

void addCanopyAreas(ref Array!AreaKind kinds, AreaId greatTreeArea) {
    AreaKind canopy = {title: "Canopy", within: greatTreeArea.around, room: CANOPY_AREA, sight: CANOPY};
    addArea(kinds, canopy);
}

GreatTree limbTree(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.oakLog, leaves: base.oakLeaves, uneven: 0.25};
    tree.limbs.add(Limbs.init);
    Limbs side = {angle: 62, spread: 14, length: 1, width: 0.55, tip: 0.5, wander: 7, elevation: 12, steer: 5, tipLeaves: 4.2};
    tree.limbs.add(side);
    Limbs twig = {count: 3, from: 0.35, angle: 48, spread: 12, length: 0.55, shorter: 0.3, width: 0.6, tip: 0.7, twigLeaves: 2.8, tipLeaves: 3.8};
    tree.limbs.add(twig);
    return tree;
}

GreatTree islandOak(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.oakLog, leaves: base.oakLeaves, leastTrunk: 8, mostTrunk: 13, girth: 1.3, uneven: 0.2};
    Limbs crown = {tip: 0.6, wander: 4, elevation: 90, steer: 3, tipLeaves: 3.4};
    Limbs boughs = {count: 5, from: 0.5, angle: 60, spread: 10, length: 0.45, shorter: 0.3, width: 0.6, tip: 0.6, tipLeaves: 3};
    tree.limbs.add(crown);
    tree.limbs.add(boughs);
    return tree;
}

GreatTree islandCherry(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.cherryLog, leaves: base.cherryLeaves, leastTrunk: 6, mostTrunk: 9, girth: 1, uneven: 0.2};
    Limbs crown = {tip: 0.7, wander: 8, elevation: 85, steer: 3, tipLeaves: 2.8};
    Limbs boughs = {count: 6, from: 0.4, angle: 68, spread: 10, length: 0.65, shorter: 0.3, width: 0.7, tip: 0.7, tipLeaves: 2.6};
    tree.limbs.add(crown);
    tree.limbs.add(boughs);
    return tree;
}

GreatTree islandSpruce(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.spruceLog, leaves: base.spruceLeaves, leastTrunk: 13, mostTrunk: 19, girth: 1.1};
    Limbs crown = {tip: 0.5, tipLeaves: 1.3};
    Limbs boughs = {count: 12, from: 0.2, angle: 98, spread: 5, length: 0.34, shorter: 0.85, width: 0.6, tip: 0.8, twigLeaves: 1.5};
    tree.limbs.add(crown);
    tree.limbs.add(boughs);
    return tree;
}

GreatTree islandPalm(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.jungleLog, leaves: base.jungleLeaves, leastTrunk: 9, mostTrunk: 14, girth: 0.9};
    Limbs crown = {tip: 0.8, wander: 5, elevation: 86, steer: 2};
    Limbs fronds = {count: 8, from: 1, around: 45, angle: 62, spread: 8, length: 0.55, elevation: -35, steer: 16, twigLeaves: 1, made: LimbMade.leaves};
    tree.limbs.add(crown);
    tree.limbs.add(fronds);
    return tree;
}

GreatTree islandMaple(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.mapleLog, leaves: base.mapleLeaves, leastTrunk: 9, mostTrunk: 14, girth: 1.2, uneven: 0.2};
    Limbs crown = {tip: 0.6, tipLeaves: 3};
    Limbs boughs = {count: 5, from: 0.45, angle: 42, spread: 8, length: 0.5, shorter: 0.2, width: 0.6, tip: 0.6, twigLeaves: 1.6, tipLeaves: 2.6};
    tree.limbs.add(crown);
    tree.limbs.add(boughs);
    return tree;
}

GreatTree islandMushroom(ref const BaseBlocks base) {
    GreatTree tree = {wood: base.mushroomStem, leaves: base.mushroomCap, leastTrunk: 5, mostTrunk: 9, girth: 1.1};
    Limbs crown = {tip: 0.7, tipLeaves: 2.4};
    Limbs gills = {count: 7, from: 1, around: 51.4, angle: 98, length: 0.45, width: 1.8, made: LimbMade.leaves};
    tree.limbs.add(crown);
    tree.limbs.add(gills);
    return tree;
}

void canopyFrom(ref Canopy into, ref const GameContent game, ref const LabBlocks labs, ref const LibraryBlocks library, ref const CanopyBlocks blocks) {
    const(BaseBlocks)* base = &game.base;
    into.tree = greatTree(*base);
    with (into.materials) {
        turf = base.lushGrass;
        soil = base.dirt;
        stone = base.sandstone;
        limb = base.oakLog;
        leaves = base.oakLeaves;
        plank = base.woodPlanks;
        rail = base.sprucePlanks;
        vine = base.hangvine;
        water = base.water;
        pane = base.glass;
        door = game.blocks.door;
        lantern = base.lightPanel;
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
        crown = limbTree(*base);
        plants = typeof(plants).of(base.fern, base.flower, base.moss, base.berries, base.thornbush);
        timbers = typeof(timbers).of(
            Timber(base.birchPlanks, base.spruceLog, base.slate),
            Timber(base.woodPlanks, base.oakLog, base.sprucePlanks),
            Timber(base.plaster, base.cherryLog, base.slate),
            Timber(base.maplePlanks, base.jungleLog, base.oakLeaves),
            Timber(base.acaciaPlanks, base.birchLog, base.cherryPlanks));
        trees.add(islandOak(*base));
        trees.add(islandCherry(*base));
        trees.add(islandSpruce(*base));
        trees.add(islandPalm(*base));
        trees.add(islandMaple(*base));
        trees.add(islandMushroom(*base));
    }
}

void enter(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(Canopy)* canopy = cast(const(Canopy)*) entered.state;
    declareWild(declare, 0);
    declare.rooted(declare, WILD);
    declareCanopyTree(declare, 0, canopy);
    declare.worldLook(declare, skyLook());
    declare.openHorosphere(declare, site, CANOPY, TREE_RISE);
    Sighting arrival = arrivalOver(Turtle(&declare.api, site), *canopy);
    Turtle(&declare.api, arrival.site).entrance(arrival.stand.x, arrival.stand.y, arrival.stand.z);
}

World canopyScene(const(Canopy)* canopy) {
    return World("canopy", "Canopy", &enter, canopy);
}

GroundRooms canopyRooms(const(Canopy)* canopy) {
    return GroundRooms(CANOPY, &canopyRoom, 0, canopy);
}
