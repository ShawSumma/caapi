module plugins.worlds.goods;

import common.material : Material;
import plugins.caves.plugin : CaveBlocks;
import plugins.chests.storage : Find;
import plugins.circuits.standing : describeStanding;
import plugins.crafting.crafting : CraftingTables, Group, InsightRule, Making, Station;
import plugins.crafting.facts : BlockFacts, Facts;
import plugins.crafting.goods : counted, made, told, ware;
import plugins.crafting.items : Item, itemOf;
import plugins.crafting.properties : pickaxe, tells;
import plugins.earth.blocks : BaseBlocks;
import plugins.journal.guide : GuideTables, Quest, QuestId, QuestTopic;
import plugins.screens.icons : Icon;
import plugins.session.plugin : GameContent;
import plugins.ship.blocks : ShipBlocks;
import plugins.ship.goods : AURORA_LABEL;
import plugins.ship.materials : AURORA_COLORS;
import plugins.tags.tags : Laying;
import plugins.worlds.blocks : WorldsBlocks;

enum int LENSES_PER_CRYSTAL = 9;
enum int LENSES_PER_FLUORITE = 27;
enum int BARS_PER_MALACHITE = 3;
enum int GARNETS_PER_WHEEL = 9;
enum uint CORUNDUM_TIER = 6;
enum Laying BUNKER_BUILDERS = Laying("the bunker builders", 410, 6);

struct WorldsWares {
    Item corundumPickaxe;
}

struct WorldsStations {
    Station cutting;
}

WorldsWares addWorldsWares(ref CraftingTables craft) {
    return WorldsWares(craft.ware("corundum pickaxe", 0x3a5cc0));
}

WorldsStations addWorldsStations(ref CraftingTables craft, ref const WorldsBlocks blocks) {
    return WorldsStations(craft.addStation(blocks.cuttingWheel));
}

Group addCrystals(ref CraftingTables craft, ref const CaveBlocks caves) {
    return craft.blocks("crystal", caves.quartz, caves.malachite, caves.pyrite, caves.fluorite, caves.garnet, caves.corundum);
}

BlockFacts crystalFacts(float seconds, uint tier, string about) {
    BlockFacts made = {about: about, breakSeconds: seconds, tier: tier};
    return made;
}

void describeWorlds(ref Facts known, ref const GameContent game, ref const CaveBlocks caves, ref const WorldsBlocks blocks, ref const WorldsWares wares) {
    known.of(caves.quartz) = crystalFacts(3, 1, "Found in the crystal caves under cities. It melts to clear glass and cuts into lenses. A clockwork can keep time with it.");
    known.of(caves.malachite) = crystalFacts(3, 2, told!("Found in the crystal caves under cities. A furnace makes " ~ counted!BARS_PER_MALACHITE ~ " copper bars from 1, without charcoal. It also makes a dye."));
    known.of(caves.pyrite) = crystalFacts(4.5f, 2, "Found in the crystal caves under cities. It holds iron and sulfur.");
    known.of(caves.fluorite) = crystalFacts(1.5f, 1, told!("It glows. Found in the crystal caves under cities. A cutting wheel makes " ~ counted!LENSES_PER_FLUORITE ~ " lenses from 1."));
    known.of(caves.garnet) = crystalFacts(3, 2, "Found in the crystal caves under cities. It is hard enough to grind with: it makes fine sieves and cutting wheels.");
    known.of(caves.corundum) = crystalFacts(4.5f, 4, "The hardest crystal, from the deepest caves under cities. A cutting wheel shapes it into a pickaxe.");
    with (known.of(blocks.cuttingWheel)) {
        icon = Icon.station;
        tier = 1;
        about = "Cuts crystals into lenses, tools and parts.";
    }
    with (known.of(blocks.altar)) {
        breakSeconds = 8;
        tier = 4;
        about = "Use a votive on it to travel to one of your marks or to the start. Needs an iron pickaxe to mine. It works wherever you place it.";
    }
    known.tells("The lamp that lights a temple.", blocks.templeFlame);
    with (known.of(blocks.packedDirt)) {
        breakSeconds = 0.7f;
        icon = Icon.stone;
        laying = BUNKER_BUILDERS;
        about = "Soil that somebody put here. A tag reader shows who and when.";
    }
    with (known.of(blocks.aurum)) {
        breakSeconds = 3;
        tier = 2;
        about = "Old metal from a temple. Smelt it into iron bars, or use it for a lens frame or a votive.";
    }
    describeStanding(known, game.blocks, blocks.counter, "Part of a machine at the end of a trail. Someone left rules in it. Use it to read them.");
    known.of(blocks.counterNotice).breakSeconds = 0.5f;
    known.of(blocks.counterNotice).rests = game.blocks.sign;
    known.of(wares.corundumPickaxe) = pickaxe(CORUNDUM_TIER, "Breaks everything a steel pickaxe does.");
    known.stocks(game.blocks.chest, 1, Find(game.wares.votive));
}

void addWorldsRecipes(ref CraftingTables craft, ref const GameContent game, ref const CaveBlocks caves, ref const ShipBlocks ship, ref const WorldsBlocks blocks, ref const WorldsWares wares, WorldsStations at, Station lab) {
    addLampRecipes(craft, game, caves, blocks);
    addCrystalRecipes(craft, game, caves, blocks, wares, at);
    const(BaseBlocks)* base = &game.base;
    Station workbench = game.stations.workbench;
    craft.addRecipe(Making(lab, 9, made(game.wares.votive)), craft.need(blocks.aurum, 3), craft.need(base.steel, 3));
    craft.addRecipe(Making(workbench, 2, made(base.sand)), craft.need(blocks.packedDirt, 3));
    craft.addRecipe(Making(workbench, 2, made(base.clay)), craft.need(blocks.packedDirt, 3));
    craft.addRecipe(Making(game.stations.furnace, 2, made(game.wares.ironBar)), craft.need(blocks.aurum));
    Material[AURORA_COLORS] auroras = ship.auroras();
    craft.addRecipe(Making(game.stations.anvil, 4, made(ship.risingLens), 1, auroras[], AURORA_LABEL), craft.need(base.glass, 3), craft.need(blocks.aurum, 2));
}

void addLampRecipes(ref CraftingTables craft, ref const GameContent game, ref const CaveBlocks caves, ref const WorldsBlocks blocks) {
    const(BaseBlocks)* base = &game.base;
    Station workbench = game.stations.workbench;
    foreach (lamp; [blocks.watchLamp, base.ringLamp, blocks.templeFlame]) {
        craft.addRecipe(Making(workbench, 1, made(base.lightPanel)), craft.need(lamp));
        craft.addRecipe(Making(workbench, 1, made(base.glass), 3), craft.need(lamp));
    }
    craft.addRecipe(Making(workbench, 1, made(base.lightPanel)), craft.need(base.beadLamp, 3));
    craft.addRecipe(Making(workbench, 1, made(base.glass)), craft.need(base.beadLamp));
    craft.addRecipe(Making(workbench, 1, made(game.wares.lens), LENSES_PER_CRYSTAL), craft.need(blocks.crystal));
    craft.addRecipe(Making(workbench, 1.5f, made(base.lightPanel)), craft.need(blocks.crystal), craft.need(base.glass));
    craft.addRecipe(Making(workbench, 1, made(game.wares.lens), 3), craft.need(caves.selenite));
    craft.addRecipe(Making(game.stations.furnace, 2, made(base.plaster)), craft.need(caves.selenite));
}

void addCrystalRecipes(ref CraftingTables craft, ref const GameContent game, ref const CaveBlocks caves, ref const WorldsBlocks blocks, ref const WorldsWares wares, WorldsStations at) {
    const(BaseBlocks)* base = &game.base;
    Station workbench = game.stations.workbench;
    Station furnace = game.stations.furnace;
    Station anvil = game.stations.anvil;
    craft.addRecipe(Making(anvil, 6, made(blocks.cuttingWheel)), craft.need(caves.garnet, GARNETS_PER_WHEEL), craft.need(base.steel, 3));
    craft.addRecipe(Making(anvil, 6, made(blocks.cuttingWheel)), craft.need(caves.corundum, 3), craft.need(base.steel, 3));
    craft.addRecipe(Making(furnace, 2, made(base.glass), 3), craft.need(caves.quartz));
    craft.addRecipe(Making(at.cutting, 1, made(game.wares.lens), LENSES_PER_CRYSTAL), craft.need(caves.quartz));
    craft.addRecipe(Making(at.cutting, 1, made(game.wares.lens), LENSES_PER_FLUORITE), craft.need(caves.fluorite));
    craft.addRecipe(Making(workbench, 1, made(base.lightPanel), 3), craft.need(caves.fluorite), craft.need(base.glass));
    craft.addRecipe(Making(at.cutting, 6, made(game.wares.clockwork)), craft.need(game.blocks.logicBlock), craft.need(caves.quartz, 9));
    craft.addRecipe(Making(furnace, 2, made(game.wares.copperBar), BARS_PER_MALACHITE), craft.need(caves.malachite));
    craft.addRecipe(Making(workbench, 1, made(game.wares.dye), 27), craft.need(caves.malachite));
    craft.addRecipe(Making(furnace, 3, made(game.wares.ironBar), 3), craft.need(caves.pyrite), craft.need(game.wares.charcoal));
    craft.addRecipe(Making(furnace, 2, made(base.sulfur), 3), craft.need(caves.pyrite));
    craft.addRecipe(Making(workbench, 2, made(game.blocks.fineSieve)), craft.need(game.blocks.sieve), craft.need(caves.garnet, 3));
    craft.addRecipe(Making(at.cutting, 27, made(wares.corundumPickaxe)), craft.need(caves.corundum, 81), craft.need(base.steel, 27));
}

void addWorldsInsights(ref CraftingTables craft, ref const GameContent game, ref const WorldsBlocks blocks, Group crystals) {
    Group pamphlets = game.groups.pamphlets;
    craft.addInsight(InsightRule.reading("A machine from 6 lines", "This machine counts seconds while its lever is on. It was written as text: in run, reg count, count <- (count + 1) % 1000 when run, show count wide 3, lamp count % 2 = 1. Each logic block holds a few of the rules those lines became. Copy the rules into logic blocks of your own to build another.", craft.only(blocks.counterNotice)));
    craft.addInsight(InsightRule.reading("Where trails end", "Some trails end at a pile of stones. Others end at a machine with a lever, a lamp and 3 digits, and a sign that tells how it was written.", pamphlets));
    craft.addInsight(InsightRule.breaking("Crystals under the city", "The caves deep under a city are full of crystals instead of ore. Malachite is copper, pyrite is iron and sulfur, and garnet makes a wheel that cuts the others.", crystals));
    craft.addInsight(InsightRule.reading("Behind the tracks", "Not every niche beside the subway track ends in a wall. Some lead to the rooms of the people who kept the trains running, and one of those broke through into a cave.", pamphlets));
    craft.addInsight(InsightRule.reading("Geodes", told!("Under the hills, a short dig down, there are round hollows lined with glowing crystal. 1 crystal cuts into " ~ counted!LENSES_PER_CRYSTAL ~ " lenses at a workbench."), pamphlets));
    craft.addInsight(InsightRule.reading("The void", "Below the ground there is a void with places of its own: girders with lanterns, hanging gardens with glowing fruit, white trees, floating islands and glowing rocks. From one you can see the next. At the very bottom there is rock again.", pamphlets));
    craft.addInsight(InsightRule.reading("Buried bunkers", "There are sealed bunkers under the land: a round hall with a recorded spool, and wings with bunks, stores and a water tank. The way out is filled with packed dirt, so packed dirt in the rock means one is near. Others are labs, built around a crystal behind glass.", pamphlets));
    craft.addInsight(InsightRule.reading("Temples on the bottom rock", "Temples of pale stone stand on the rock below the void. Each has a block of aurum on its floor. It is weaker than wolfram from Monu, but strong enough for a lens frame.", pamphlets));
}

void addWorldsQuests(ref GuideTables guide, ref const GameContent game, ref const WorldsBlocks blocks, Group crystals, QuestTopic builtWorlds) {
    Quest crystal = {topic: builtWorlds, title: "Mine a crystal under a city", text: "The caves 2 edges down and more under a city are lined with crystals. A stair well in the streets goes down to them, and some of the doors beside the subway track do too.", broke: crystals};
    QuestId crystalQuest = guide.addQuest(crystal, game.quests.copper);
    Quest wheel = {topic: game.topics.crafting, title: "Make a cutting wheel", text: told!("Make it at the anvil from " ~ counted!GARNETS_PER_WHEEL ~ " garnets and 3 steel. It cuts crystals into lenses, clockworks and the hardest pickaxe."), made: itemOf(blocks.cuttingWheel)};
    guide.addQuest(wheel, crystalQuest, game.quests.steel);
}
