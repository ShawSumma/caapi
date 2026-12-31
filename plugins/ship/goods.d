module plugins.ship.goods;

import common.material : Material;
import plugins.crafting.crafting : CraftingTables, Group, HAND, Insight, InsightRule, Making, Station;
import plugins.crafting.goods : counted, made, told, ware;
import plugins.crafting.items : Item, itemOf;
import plugins.earth.blocks : BaseBlocks;
import plugins.journal.guide : GuideTables, Quest, QuestId, QuestTopic;
import plugins.session.plugin : GameContent;
import plugins.ship.blocks : ShipBlocks;
import plugins.ship.materials : AURORA_COLORS;
import plugins.ship.tags : MONU, OCHRE, TOXIC;

enum int BARS_PER_WOLFRAM = 3;
enum int WOLFRAM_PER_STEEL = 3;
enum uint METEOR_TIER = 6;
enum string AURORA_LABEL = "aurora";
enum string LANDFALL = "This is one of the moons under the Ship. Ochre hangs under a module with low gravity and Monu under one with high gravity. Walk on both to earn a glider. It carries you to what you zoom in on, and each glide uses 1 lens. You can make more of them from a kick-frame and 3 carpet.";

struct ShipWares {
    Item kickFrame;
    Item meteorPickaxe;
}

ShipWares addShipWares(ref CraftingTables craft) {
    return ShipWares(craft.ware("kick-frame", 0xc4965c), craft.ware("meteor pickaxe", 0x9c988c));
}

void addShipRecipes(ref CraftingTables craft, ref const GameContent game, ref const ShipBlocks blocks, ref const ShipWares wares) {
    addMoonRecipes(craft, game, blocks);
    addTurfRecipes(craft, game, blocks);
    addLensRecipes(craft, game, blocks);
    const(BaseBlocks)* base = &game.base;
    Station anvil = game.stations.anvil;
    craft.addRecipe(Making(anvil, 3, made(wares.kickFrame)), craft.need(base.woodPlanks, 9), craft.need(game.wares.ironBar, 3));
    craft.addRecipe(Making(HAND, 1, made(game.wares.glider)), craft.need(wares.kickFrame), craft.need(base.carpet, 3));
    craft.addRecipe(Making(anvil, 1, made(game.wares.ironBar)), craft.need(wares.kickFrame));
    craft.addRecipe(Making(anvil, 3, made(base.steel)), craft.need(blocks.wolfram, WOLFRAM_PER_STEEL));
    craft.addRecipe(Making(anvil, 27, made(wares.meteorPickaxe)), craft.need(blocks.wolfram, 81), craft.need(base.steel, 27));
    craft.addRecipe(Making(game.stations.furnace, 2, made(game.wares.ironBar), BARS_PER_WOLFRAM), craft.need(blocks.wolfram));
    craft.addRecipe(Making(anvil, 2, made(blocks.gravityGauge)), craft.need(game.wares.ironBar), craft.need(game.wares.lens));
}

void addMoonRecipes(ref CraftingTables craft, ref const GameContent game, ref const ShipBlocks blocks) {
    const(BaseBlocks)* base = &game.base;
    Station workbench = game.stations.workbench;
    Station furnace = game.stations.furnace;
    Group sands = game.groups.sands;
    craft.addRecipe(Making(workbench, 1, made(base.sulfur)), craft.need(blocks.sulfurCrust, 3));
    craft.addRecipe(Making(furnace, 2, made(base.glass)), craft.need(blocks.sulfurCrust, 3), craft.need(sands));
    craft.addRecipe(Making(HAND, 2, made(base.basalt)), craft.need(blocks.fumingLava));
    craft.addRecipe(Making(furnace, 1, made(base.glass)), craft.need(blocks.fumingLava), craft.need(sands));
    craft.addRecipe(Making(furnace, 2, made(game.wares.charcoal)), craft.need(blocks.ventAsh, 3));
    craft.addRecipe(Making(workbench, 1, made(base.sand)), craft.need(blocks.saltPan, 3));
    craft.addRecipe(Making(workbench, 2, made(base.concrete)), craft.need(blocks.ventAsh), craft.need(sands));
    craft.addRecipe(Making(furnace, 2, made(base.glass)), craft.need(blocks.saltPan, 3), craft.need(sands));
    craft.addRecipe(Making(HAND, 1, made(base.water), 3), craft.need(blocks.ringIce));
    craft.addRecipe(Making(HAND, 1, made(base.water)), craft.need(blocks.cloud, 3));
    craft.addRecipe(Making(HAND, 1, made(base.water)), craft.need(blocks.haze, 9));
    craft.addRecipe(Making(HAND, 1, made(blocks.cloud)), craft.need(blocks.haze, 3));
    craft.addRecipe(Making(HAND, 1, made(base.siltyLoam)), craft.need(blocks.cloud), craft.need(sands));
}

void addTurfRecipes(ref CraftingTables craft, ref const GameContent game, ref const ShipBlocks blocks) {
    const(BaseBlocks)* base = &game.base;
    Station workbench = game.stations.workbench;
    craft.addRecipe(Making(workbench, 1, made(base.dirt), 3), craft.need(blocks.turf, 3));
    craft.addRecipe(Making(workbench, 1, made(base.dirt), 3), craft.need(blocks.dryTurf, 3));
    craft.addRecipe(Making(HAND, 2, made(base.clayLoam), 3), craft.need(blocks.turf, 3), craft.need(base.clay));
    craft.addRecipe(Making(HAND, 2, made(base.sandyLoam), 3), craft.need(blocks.dryTurf, 3), craft.need(game.groups.sands));
    craft.addRecipe(Making(workbench, 1, made(base.woodPlanks), 3), craft.need(blocks.fernStalk));
    craft.addRecipe(Making(game.stations.furnace, 2, made(game.wares.charcoal)), craft.need(blocks.fernStalk));
}

void addLensRecipes(ref CraftingTables craft, ref const GameContent game, ref const ShipBlocks blocks) {
    Material[AURORA_COLORS] auroras = blocks.auroras();
    Station anvil = game.stations.anvil;
    craft.addRecipe(Making(anvil, 3, made(blocks.risingLens), 1, auroras[], AURORA_LABEL), craft.need(game.base.glass, 3), craft.need(game.wares.ironBar));
    craft.addRecipe(Making(anvil, 3, made(blocks.fallingLens), 1, auroras[], AURORA_LABEL), craft.need(game.base.glass, 3), craft.need(game.wares.ironBar));
    craft.addRecipe(Making(anvil, 4, made(blocks.fourthLens), 1, auroras[], AURORA_LABEL), craft.need(game.base.glass, 3), craft.need(game.base.steel));
}

Insight addShipInsights(ref CraftingTables craft, ref const GameContent game, ref const ShipBlocks blocks) {
    craft.addInsight(InsightRule.landing("Walking on Ochre", LANDFALL, OCHRE).earning(made(game.wares.glider)));
    craft.addInsight(InsightRule.landing("Walking on Monu", LANDFALL, MONU).earning(made(game.wares.glider)));
    craft.addInsight(InsightRule.landing("Walking on the toxic moon", "The vents here give off a vapor that builds up in your body the longer you stay. At a lab in this air, you can change compounds without an oxidizer or a cleaver. The genes of wild plants change quickly here.", TOXIC));
    craft.addInsight(InsightRule.breaking("Walking on clouds", "The air on Ochre is so dense that you can walk on its clouds. The highest ones have walls like a bowl. A few of those hold something that you cannot see from below.", craft.only(blocks.cloud)));
    craft.addInsight(InsightRule.breaking("Wolfram and the compass", "The wolfram on Monu pulls the compass needles toward itself. Use a beacon while they are off, and your compass is corrected for it from then on.", craft.only(blocks.wolfram)));
    craft.addInsight(InsightRule.breaking("Auroras", "Auroras hang over Monu, and sometimes over Ochre. You can walk through one and take pieces of it. Inside an aurora, an anvil can cut glass into lens blocks. A lens block changes the colors of what you see through it.", craft.blocks(AURORA_LABEL, blocks.auroras()[])));
    craft.addInsight(InsightRule.breaking("Wolfram", told!("The caves of Monu hold wolfram that fell from the sky. An anvil makes steel from " ~ counted!WOLFRAM_PER_STEEL ~ " blocks of it without charcoal. A furnace makes " ~ counted!BARS_PER_WOLFRAM ~ " iron bars from 1 block."), craft.only(blocks.wolfram)));
    return craft.addInsight(InsightRule("A compound from 3 moons", "You harvested a ripe plant on Ochre, oxidized its compound next to the sea on Monu and changed it once more at a lab in the air of the toxic moon. No single place could have made this compound."));
}

QuestTopic addShipQuests(ref CraftingTables craft, ref GuideTables guide, ref const GameContent game, ref const ShipBlocks blocks) {
    QuestTopic builtWorlds = guide.addTopic("Built worlds");
    Quest cloud = {topic: builtWorlds, title: "Get a piece of cloud", text: "The clouds of Ochre, a moon of the Ship, are thick enough to stand on. Climb to one and break a piece off.", broke: craft.only(blocks.cloud)};
    QuestId cloudQuest = guide.addQuest(cloud, game.quests.ironPickaxe);
    Quest ringIce = {topic: builtWorlds, title: "Get ring ice", text: "A ring of ice hangs around each tower on Ochre, a moon of the Ship. It is too far away to jump to. Find a way onto one and break a piece off.", broke: craft.only(blocks.ringIce)};
    guide.addQuest(ringIce, cloudQuest);
    Quest wolfram = {topic: builtWorlds, title: "Mine wolfram", text: "It is found in the caves of Monu, a moon of the Ship. You need a copper pickaxe to mine it.", broke: craft.only(blocks.wolfram)};
    guide.addQuest(wolfram, game.quests.ironPickaxe);
    Quest risingLens = {topic: builtWorlds, title: "Cut a lens in an aurora", text: "Auroras hang over Monu, a moon of the Ship. Place an anvil, stand inside an aurora next to it and make a rising lens from 3 glass and 1 iron bar.", made: itemOf(blocks.risingLens)};
    guide.addQuest(risingLens, game.quests.ironPickaxe);
    return builtWorlds;
}
