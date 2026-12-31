module plugins.pharmacology.goods;

import common.material : Material;
import plugins.circuits.signals : SignalPart;
import plugins.crafting.blocks : GameBlocks;
import plugins.crafting.crafting : CraftingTables, Group, InsightRule, Making, Station;
import plugins.crafting.facts : Facts, Filling;
import plugins.crafting.goods : GameGroups, GameStations, GameWares, made, ware;
import plugins.crafting.inventory : Wears;
import plugins.crafting.items : Item, itemOf;
import plugins.crafting.properties : tells;
import plugins.earth.blocks : BaseBlocks;
import plugins.pharmacology.blocks : LabBlocks;
import plugins.screens.icons : Icon;
import plugins.session.plugin : GameContent;

enum int PLANKS_PER_PRESS = 3;
enum int IRON_PER_LAB = 3;

struct LabWares {
    Item chargeReagent;
    Item bulkReagent;
    Item polarReagent;
    Item oxidizer;
    Item conjugant;
    Item cleaver;
    Item polarPiece;
    Item chargedPiece;
    Item bulkyPiece;
    Item inhaler;
    Item syringe;
    Item assayKit;
    Item extract;
    Item dose;
    Item filledSyringe;
    Item filledInhaler;
}

struct LabStations {
    Station press;
    Station lab;
    Station column;
}

struct LabGroups {
    Group leaves;
    Group rubble;
    Group strangeStones;
    Group oxidants;
}

LabWares addLabWares(ref CraftingTables craft) {
    LabWares wares;
    wares.chargeReagent = craft.ware("charge reagent", 0xe6a03c);
    wares.bulkReagent = craft.ware("bulk reagent", 0xa08264);
    wares.polarReagent = craft.ware("polar reagent", 0x78aaf0);
    wares.oxidizer = craft.ware("oxidizer", 0xe6dc5a);
    wares.conjugant = craft.ware("conjugant", 0x78be78);
    wares.cleaver = craft.ware("cleaver", 0xaa5a5a);
    wares.polarPiece = craft.ware("polar piece", 0x5a96e6);
    wares.chargedPiece = craft.ware("charged piece", 0xe6783c);
    wares.bulkyPiece = craft.ware("bulky piece", 0x8c6e5a);
    wares.inhaler = craft.ware("inhaler", 0xbed2e6);
    wares.syringe = craft.ware("syringe", 0xdce6eb);
    wares.assayKit = craft.ware("assay kit", 0xb4c8f0);
    wares.extract = craft.ware("extract", 0xa8b070);
    wares.dose = craft.ware("dose", 0xd8d2c4);
    wares.filledSyringe = craft.ware("filled syringe", 0xdce6eb);
    wares.filledInhaler = craft.ware("filled inhaler", 0xbed2e6);
    return wares;
}

LabStations addLabStations(ref CraftingTables craft, ref const LabBlocks blocks) {
    return LabStations(craft.addStation(blocks.press), craft.addStation(blocks.lab), craft.addStation(blocks.column));
}

LabGroups addLabGroups(ref CraftingTables craft, ref const BaseBlocks base, Group oxidants) {
    LabGroups groups;
    groups.leaves = craft.blocks("leaves", base.oakLeaves, base.birchLeaves, base.spruceLeaves, base.jungleLeaves, base.acaciaLeaves, base.cherryLeaves, base.mapleLeaves, base.willowLeaves, base.mushroomCap, base.petals);
    groups.rubble = craft.blocks("gravel or lava", base.gravel, base.lava);
    groups.strangeStones = craft.blocks("strange stone", base.mistStone, base.mistLight, base.emberStone, base.emberLight, base.tideStone, base.tideLight);
    groups.oxidants = oxidants;
    return groups;
}

void tellsVial(ref Facts known, Item item, string about) {
    known.of(item).icon = Icon.vial;
    known.of(item).about = about;
}

void describeLabWares(ref Facts known, ref const LabWares wares) {
    known.tellsVial(wares.chargeReagent, "Click a dose with it in your inventory. It changes color if the compound has a charged piece.");
    known.tellsVial(wares.bulkReagent, "Click a dose with it in your inventory. It changes color if the compound has a bulky piece.");
    known.tellsVial(wares.polarReagent, "Click a dose with it in your inventory. It changes color if the compound has a polar piece.");
    known.tellsVial(wares.oxidizer, "Used at a lab. Changes whether a piece of a compound is polar.");
    known.tellsVial(wares.conjugant, "Used at a lab. Makes a compound leave the blood faster.");
    known.tellsVial(wares.cleaver, "Used at a lab. Cuts 1 piece off a compound.");
    known.tellsVial(wares.polarPiece, "Used at a lab. Adds a polar piece to a compound, which changes the receptors it fits.");
    known.tellsVial(wares.chargedPiece, "Used at a lab. Adds a charged piece to a compound, which changes the receptors it fits.");
    known.tellsVial(wares.bulkyPiece, "Used at a lab. Adds a bulky piece to a compound, which changes the receptors it fits.");
    known.tellsVial(wares.inhaler, "Click it with a dose in your inventory to fill it. An inhaled dose skips the stomach.");
    known.tellsVial(wares.syringe, "Click it with a dose in your inventory to fill it. An injection uses it up.");
    known.tellsVial(wares.extract, "Drops of a compound from a living block. An extract press makes 27 drops into a dose.");
    known.tellsVial(wares.dose, "Use it to swallow it. In your inventory, pick it up and click a syringe or an inhaler to fill it, or a reagent to test it. Use it on a drip to load the drip.");
    known.tellsVial(wares.filledSyringe, "Use it to inject what is in it. All of it reaches your blood.");
    known.tellsVial(wares.filledInhaler, "Use it to inhale what is in it, past your stomach. You get the inhaler back.");
    known.of(wares.extract).filling = Filling.needed;
    known.of(wares.dose).filling = Filling.needed;
    known.of(wares.filledSyringe).filling = Filling.needed;
    known.of(wares.filledInhaler).filling = Filling.needed;
    known.of(wares.assayKit).wears = Wears.instrument;
    known.of(wares.assayKit).about = "Shows what a compound would do to you. Put it in an instrument slot.";
}

void describeLabBlocks(ref Facts known, ref const BaseBlocks base, ref const LabBlocks blocks) {
    with (known.of(blocks.tap)) {
        icon = Icon.station;
        breakSeconds = 0.5f;
        about = "Put it on the trunk of a growing tree. It fills with drops of extract without hurting the tree, up to 81. Use it to take them.";
    }
    with (known.of(blocks.collector)) {
        icon = Icon.station;
        about = "Fills with the air around it. Use it to see which gases it holds and to breathe them in.";
    }
    with (known.of(blocks.bench)) {
        icon = Icon.station;
        about = "Crosses 2 plants, or adds a plant's enzyme to your own body.";
    }
    with (known.of(blocks.bookFinder)) {
        icon = Icon.station;
        about = "Draw a compound to find which library shelf has the book about it.";
    }
    known.tells("Gets extract out of living blocks and makes doses from it.", blocks.press);
    with (known.of(blocks.lab)) {
        tier = 3;
        about = "Changes one compound into another, and makes instruments.";
    }
    with (known.of(blocks.column)) {
        tier = 3;
        about = "Separates a living block into its compounds. An extract press splits its extract among them. A column gives the full amount of each.";
    }
    with (known.of(blocks.drip)) {
        breakSeconds = 0.5f;
        icon = Icon.electrical;
        signal = SignalPart.reactor;
        lights = blocks.dripOpen;
        about = "Gives its compound to anyone standing next to it. It starts when the level in the blood falls below 0.4 and stops at 0.6. Use a dose on it to load it. A signal condition can turn it off.";
    }
    with (known.of(blocks.dripOpen)) {
        breakSeconds = 0.5f;
        signal = SignalPart.reactor;
        rests = blocks.drip;
        about = "This drip is giving its compound right now.";
    }
    known.tells("Shows the mist stones behind it, even while your mist sense is off.", blocks.mistLens);
    known.tells("Shows the tide stones behind it, even while your tide sense is off.", blocks.tideLens);
    known.tells("Shows the ember stones behind it, even while your ember sense is off.", blocks.emberLens);
    known.of(base.manyheadBud).breakSeconds = 0.3f;
}

void addLabInsights(ref CraftingTables craft, ref const GameContent game, ref const LabBlocks blocks, ref const LabGroups groups) {
    craft.addInsight(InsightRule.breaking("Hidden stones", "At a lab, the stones that only a sense shows can be made into charged pieces and bulky pieces.", groups.strangeStones));
    craft.addInsight(InsightRule.breaking("Polar pieces from ice", "At a lab, ice, snow and water give a polar piece.", game.groups.waters));
    craft.addInsight(InsightRule.breaking("Pieces from old buildings", "At a lab, masonry gives a bulky piece and cloth gives conjugant.", game.groups.builtMaterials));
    craft.addInsight(InsightRule.revealing("Mist stones", "While your mist body signal is high, your mist sense is on and mist stones appear where there was air. You can stand on them. They are gone again when the signal falls.", game.base.families.mist));
    craft.addInsight(InsightRule.revealing("Tide stones", "While your mist body signal is below normal, your tide sense is on and tide stones appear. That happens with compounds that lower it, and for some minutes after it was high for a long time.", game.base.families.tide));
    craft.addInsight(InsightRule.revealing("Ember stones", "While your mist and lift body signals are both high, your ember sense is on and ember stones appear. Only 1 of them is not enough.", game.base.families.ember));
    craft.addInsight(InsightRule.confirming("Mist stones are real", "Seen through a lens, an assay kit reads mist stones like any other stone. They are there whether you see them or not.", game.base.families.mist).earning(made(blocks.tideLens)));
    craft.addInsight(InsightRule.confirming("Tide stones are real", "Seen through a lens, an assay kit reads tide stones as solid stone. They never move. Only your sight of them comes and goes.", game.base.families.tide).earning(made(blocks.emberLens)));
    craft.addInsight(InsightRule.confirming("Ember stones are real", "Seen through a lens, an assay kit reads ember stones as solid stone, whatever your body signals are.", game.base.families.ember).earning(made(game.wares.lens)));
    craft.addInsight(InsightRule.reading("Fern and thornbush", "Fern, from wet ground, raises the mist body signal. Thornbush, from dry sand, fits the same receptor but does not switch it, so it keeps fern from working.", game.groups.pamphlets));
    craft.addInsight(InsightRule.reading("Ash and sulfur", "Plants crossed in air that is thick with ash change more often. With sulfur in your inventory they change even more often.", game.groups.pamphlets));
    craft.addInsight(InsightRule.reading("When tide stones appear", "Tide stones appear while the mist body signal is below normal. Some mushrooms push it down far enough. So do the minutes after it was high for a long time.", game.groups.pamphlets));
    craft.addInsight(InsightRule.reading("When ember stones appear", "Fern raises the mist body signal. Flowers can raise mist and lift together, and that shows ember stones.", game.groups.pamphlets));
    craft.addInsight(InsightRule.reading("Swallowing 2 compounds", "Your stomach destroys much of a swallowed compound before it reaches the blood. Swallow it together with another compound that the same enzyme works on, and more of both gets through. An inhaled dose skips the stomach.", game.groups.pamphlets));
    craft.addInsight(InsightRule.reading("Pairs of halves", "Each receptor in your body is made of 2 halves, and each pair controls something else: speed, weight, colors or the shapes of things. A compound made for one pair can also fit another.", game.groups.pamphlets));
}

void addLabRecipes(ref CraftingTables craft, ref const GameContent game, ref const LabBlocks blocks, ref const LabWares wares, ref const LabStations at, ref const LabGroups groups) {
    const(BaseBlocks)* base = &game.base;
    Station workbench = game.stations.workbench;
    Station anvil = game.stations.anvil;
    craft.addRecipe(Making(workbench, 1, made(blocks.tap)), craft.need(base.woodPlanks, 3), craft.need(game.wares.copperBar));
    craft.addRecipe(Making(at.lab, 3, made(game.wares.tagReader)), craft.need(game.wares.lens), craft.need(game.wares.copperBar, 3));
    craft.addRecipe(Making(at.lab, 3, made(game.wares.airCell)), craft.need(base.glass, 3), craft.need(game.wares.ironBar));
    craft.addRecipe(Making(at.lab, 8, made(game.wares.clockwork)), craft.need(game.blocks.logicBlock), craft.need(base.steel, 6));
    craft.addRecipe(Making(at.lab, 4, made(blocks.column)), craft.need(base.glass, 9), craft.need(game.wares.copperBar, 3));
    craft.addRecipe(Making(at.lab, 3, made(blocks.drip)), craft.need(game.blocks.signalLamp), craft.need(wares.syringe));
    craft.addRecipe(Making(at.lab, 1.5f, made(wares.chargeReagent), 3), craft.need(wares.chargedPiece), craft.need(base.glass));
    craft.addRecipe(Making(at.lab, 1.5f, made(wares.bulkReagent), 3), craft.need(wares.bulkyPiece), craft.need(base.glass));
    craft.addRecipe(Making(at.lab, 1.5f, made(wares.polarReagent), 3), craft.need(wares.polarPiece), craft.need(base.glass));
    craft.addRecipe(Making(at.lab, 3, made(blocks.mistLens)), craft.need(game.wares.lens), craft.need(base.mistStone, 3));
    craft.addRecipe(Making(at.lab, 3, made(blocks.tideLens)), craft.need(game.wares.lens), craft.need(base.tideStone, 3));
    craft.addRecipe(Making(at.lab, 3, made(blocks.emberLens)), craft.need(game.wares.lens), craft.need(base.emberStone, 3));
    craft.addRecipe(Making(workbench, 2, made(blocks.press)), craft.need(base.woodPlanks, PLANKS_PER_PRESS), craft.need(game.groups.stones, 3));
    craft.addRecipe(Making(workbench, 2, made(blocks.bench)), craft.need(base.woodPlanks, 3), craft.need(base.glass, 3));
    craft.addRecipe(Making(workbench, 3, made(blocks.bookFinder)), craft.need(base.woodPlanks, 9), craft.need(base.glass, 3));
    craft.addRecipe(Making(workbench, 1.5f, made(wares.inhaler)), craft.need(base.glass, 3), craft.need(base.woodPlanks));
    craft.addRecipe(Making(anvil, 2, made(blocks.collector)), craft.need(base.glass, 3), craft.need(game.wares.copperBar, 3));
    craft.addRecipe(Making(anvil, 4, made(blocks.lab)), craft.need(game.wares.ironBar, IRON_PER_LAB), craft.need(base.glass, 3));
    craft.addRecipe(Making(anvil, 2, made(wares.syringe)), craft.need(base.glass), craft.need(game.wares.ironBar));
    craft.addRecipe(Making(at.lab, 3, made(wares.assayKit)), craft.need(base.glass, 3), craft.need(game.wares.copperBar, 3));
    craft.addRecipe(Making(at.lab, 1.5f, made(wares.oxidizer), 3), craft.need(groups.oxidants));
    craft.addRecipe(Making(at.lab, 1.5f, made(wares.conjugant), 3), craft.need(groups.leaves, 3));
    craft.addRecipe(Making(at.lab, 2, made(wares.cleaver)), craft.need(game.wares.ironBar), craft.need(groups.oxidants));
    craft.addRecipe(Making(at.lab, 1.5f, made(wares.polarPiece)), craft.need(game.groups.clays, 3));
    craft.addRecipe(Making(at.lab, 1.5f, made(wares.chargedPiece)), craft.need(base.copperOre));
    craft.addRecipe(Making(at.lab, 1.5f, made(wares.bulkyPiece)), craft.need(game.groups.stones, 3));
    craft.addRecipe(Making(at.lab, 1.5f, made(wares.bulkyPiece)), craft.need(groups.rubble, 3));
    craft.addRecipe(Making(at.lab, 1.5f, made(wares.polarPiece)), craft.need(game.groups.waters, 3));
    craft.addRecipe(Making(at.lab, 1, made(wares.bulkyPiece)), craft.need(game.groups.masonry));
    craft.addRecipe(Making(at.lab, 1.5f, made(wares.conjugant)), craft.need(game.groups.cloth, 3));
    craft.addRecipe(Making(at.lab, 2, made(wares.chargedPiece)), craft.need(groups.strangeStones, 3));
    craft.addRecipe(Making(at.lab, 2, made(wares.bulkyPiece)), craft.need(groups.strangeStones, 3));
}
