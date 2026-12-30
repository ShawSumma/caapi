module plugins.game.goods;

import common.material : ByteColor, Material;
import plugins.base.blocks : BaseBlocks;
import plugins.crafting.crafting : CraftingTables, Group, HAND, InsightRule, Making, Reward, Station;
import plugins.crafting.items : Item, itemOf;
import plugins.game.blocks : GameBlocks;

enum int PLANKS_PER_WORKBENCH = 9;
enum int PLANKS_PER_PICKAXE = 3;
enum int PLANKS_PER_CHISEL = 3;
enum int PLANKS_PER_CHEST = 9;
enum int PLANKS_PER_SIEVE = 9;
enum int STONES_PER_FURNACE = 9;
enum int IRON_PER_PICKAXE = 27;
enum int WIRES_PER_BAR = 9;
enum int ROCK_PER_SIEVING = 9;
enum int ORE_PER_SIEVING = 1;
enum int ORE_PER_FINE_SIEVING = 3;
enum int DYE_PER_MAKING = 9;

template told(string text) {
    enum string told = text;
}

template counted(int number) {
    enum string counted = number.stringof;
}

struct GameWares {
    Item copperBar;
    Item ironBar;
    Item lens;
    Item charcoal;
    Item berryDye;
    Item petalDye;
    Item pollenDye;
    Item mossDye;
    Item rustDye;
    Item verdigrisDye;
    Item sootDye;
    Item glider;
    Item tagReader;
    Item rangefinder;
    Item airCell;
    Item votive;
    Item clockwork;
    Item woodenPickaxe;
    Item stonePickaxe;
    Item copperPickaxe;
    Item ironPickaxe;
    Item steelPickaxe;
    Item chisel;
    Item shears;
}

struct GameStations {
    Station workbench;
    Station furnace;
    Station anvil;
    Station sieve;
    Station fineSieve;
}

struct GameGroups {
    Group copperHosts;
    Group coppers;
    Group ironHosts;
    Group deepIronHosts;
    Group sulfurHosts;
    Group woods;
    Group sands;
    Group stones;
    Group clays;
    Group sandySoils;
    Group siltySoils;
    Group siftable;
    Group fineSoils;
    Group waters;
    Group masonry;
    Group cloth;
    Group fibers;
    Group lamps;
    Group builtMaterials;
    Group wires;
    Group pamphlets;
}

struct AlsoCounted {
    const(Material)[] sands;
    const(Material)[] waters;
}

Item ware(ref CraftingTables craft, string title, uint color) {
    return craft.items.add(title, ByteColor.hex(color));
}

Reward made(Material block) {
    return Reward.of(itemOf(block));
}

Reward made(Item item) {
    return Reward.of(item);
}

GameWares addGameWares(ref CraftingTables craft) {
    GameWares wares;
    wares.copperBar = craft.ware("copper bar", 0xc87846);
    wares.ironBar = craft.ware("iron bar", 0xafafb4);
    wares.lens = craft.ware("lens", 0xbee1f0);
    wares.charcoal = craft.ware("charcoal", 0x2d2826);
    wares.berryDye = craft.ware("berry dye", 0x9c3560);
    wares.petalDye = craft.ware("petal dye", 0xe07cb4);
    wares.pollenDye = craft.ware("pollen dye", 0xe0b43c);
    wares.mossDye = craft.ware("moss dye", 0x7c9a4c);
    wares.rustDye = craft.ware("rust dye", 0xb4623c);
    wares.verdigrisDye = craft.ware("verdigris dye", 0x4c9c8c);
    wares.sootDye = craft.ware("soot dye", 0x404046);
    wares.glider = craft.ware("glider", 0xc4965c);
    wares.tagReader = craft.ware("tag reader", 0x8c96c8);
    wares.rangefinder = craft.ware("rangefinder", 0xb4a078);
    wares.airCell = craft.ware("air cell", 0xa0d2d2);
    wares.votive = craft.ware("votive", 0x8e7a5e);
    wares.clockwork = craft.ware("clockwork", 0xb8995a);
    wares.woodenPickaxe = craft.ware("wooden pickaxe", 0xa67c48);
    wares.stonePickaxe = craft.ware("stone pickaxe", 0x807e7a);
    wares.copperPickaxe = craft.ware("copper pickaxe", 0xc87846);
    wares.ironPickaxe = craft.ware("iron pickaxe", 0xafafb4);
    wares.steelPickaxe = craft.ware("steel pickaxe", 0x737882);
    wares.chisel = craft.ware("chisel", 0x96826e);
    wares.shears = craft.ware("shears", 0xa8a49c);
    return wares;
}

GameStations addGameStations(ref CraftingTables craft, ref const GameBlocks blocks) {
    GameStations stations;
    stations.workbench = craft.addStation(blocks.workbench);
    stations.furnace = craft.addStation(blocks.furnace);
    stations.anvil = craft.addStation(blocks.anvil);
    stations.sieve = craft.addStation(blocks.sieve);
    stations.fineSieve = craft.addStation(blocks.fineSieve);
    return stations;
}

GameGroups addGameGroups(ref CraftingTables craft, ref const BaseBlocks base, ref const GameBlocks blocks, ref const GameWares wares, AlsoCounted also) {
    GameGroups groups;
    groups.copperHosts = craft.blocks("marble or slate", base.marble, base.slate);
    groups.coppers = craft.group("copper", itemOf(base.copperOre), wares.copperBar);
    groups.ironHosts = craft.blocks("granite, diorite or andesite", base.granite, base.diorite, base.andesite);
    groups.deepIronHosts = craft.blocks("gabbro, basalt or olivine", base.gabbro, base.basalt, base.olivine);
    groups.sulfurHosts = craft.blocks("limestone, dolomite, shale or sandstone", base.limestone, base.dolomite, base.shale, base.sandstone, base.ferricSandstone);
    groups.woods = craft.blocks("log", base.oakLog, base.birchLog, base.spruceLog, base.jungleLog, base.acaciaLog, base.cherryLog, base.mapleLog, base.mushroomStem, base.flowerStem);
    groups.sands = craft.blocksBeside("sand", also.sands, base.sand, base.ferricSand, base.sandstone, base.ferricSandstone);
    groups.stones = craft.blocks("stone", base.limestone, base.dolomite, base.shale, base.slate, base.sandstone, base.ferricSandstone, base.marble, base.granite, base.diorite, base.andesite, base.gabbro, base.basalt, base.olivine);
    groups.clays = craft.blocks("clay", base.clay, base.clayLoam, base.mud);
    groups.sandySoils = craft.blocks("sandy soil", base.sandyLoam, base.gravel, base.dirt, base.grass, base.lushGrass, base.coarseGrass, base.dryGrass, base.mudGrass, base.caveGrass, base.regolith, base.dustyRegolith, base.ferricRegolith);
    groups.siltySoils = craft.blocks("silty soil", base.silt, base.siltyLoam, base.clayLoam, base.mud, base.dirt, base.grass, base.lushGrass, base.coarseGrass, base.dryGrass, base.mudGrass, base.caveGrass);
    groups.siftable = craft.blocks("soil", base.sandyLoam, base.gravel, base.dirt, base.silt, base.siltyLoam, base.clayLoam, base.mud, base.grass, base.lushGrass, base.coarseGrass, base.dryGrass, base.mudGrass, base.caveGrass);
    groups.fineSoils = craft.blocks("fine soil", base.silt, base.siltyLoam, base.sandyLoam, base.regolith, base.dustyRegolith, base.ferricRegolith);
    groups.waters = craft.blocksBeside("water or ice", also.waters, base.snow, base.ice, base.iceSlush, base.water);
    groups.masonry = craft.blocks("masonry", base.firedBrick, base.limeBrick, base.concrete, base.wetConcrete, base.plaster, base.ceilingTile, base.glazedTile);
    groups.cloth = craft.blocks("cloth", base.wallpaper, base.stainedWallpaper, base.carpet, base.dampCarpet, blocks.pamphlet);
    groups.fibers = craft.blocks("plant fiber", base.fern, base.moss, base.hangvine);
    groups.lamps = craft.blocks("lamp", base.lightPanel, base.sunlight);
    groups.builtMaterials = craft.blocks("built material", base.firedBrick, base.limeBrick, base.concrete, base.wetConcrete, base.plaster, base.ceilingTile, base.glazedTile, base.wallpaper, base.stainedWallpaper, base.carpet, base.dampCarpet, base.dyedCarpet, base.lightPanel, base.sunlight, base.steel);
    groups.wires = craft.blocks("wire", blocks.thinWire, blocks.doubleWire, blocks.thickWire, blocks.dottedWire, blocks.coredWire);
    groups.pamphlets = craft.only(blocks.pamphlet);
    return groups;
}

void addGameInsights(ref CraftingTables craft, ref const GameStations at, ref const GameGroups groups) {
    craft.addInsight(InsightRule.working("Charcoal", "Wood turns to charcoal in a furnace, and ore smelted with charcoal gives more metal.", at.furnace));
    craft.addInsight(InsightRule.breaking("Sifting", "Loam, grass and dirt are sand and clay mixed together. Sift them at a workbench to separate them. The finest soils melt to glass.", groups.siftable));
    craft.addInsight(InsightRule.breaking("Cooling glass", "Water added to sand in a furnace gives more glass. Lava cools to glass.", groups.waters));
    craft.addInsight(InsightRule.breaking("Taking buildings apart", "You can take apart what others built. Masonry makes a furnace, cloth makes charcoal, lamps give glass and steel gives iron.", groups.builtMaterials));
    craft.addInsight(InsightRule.working("Ore from rock", told!("Rock holds a little of the ore that is found in it. A sieve makes 1 ore from " ~ counted!ROCK_PER_SIEVING ~ " rock. The deepest rocks give more iron than the ones above them. A vein gives 1 ore for every block."), at.sieve));
    craft.addInsight(InsightRule.reading("The quarter turn", "Walk 5 equal lengths and turn right by a quarter after each. You are back where you began and face the same way. Only the compass has turned, by a quarter.", groups.pamphlets));
    craft.addInsight(InsightRule.reading("The light panels", "The panels that light these rooms are mostly glass. A furnace gets it back.", groups.pamphlets));
    craft.addInsight(InsightRule.reading("Bound in cloth", "Many of the books here are bound in cloth. Cloth turns to charcoal in a furnace, like wood.", groups.pamphlets));
    craft.addInsight(InsightRule.reading("Where ores are found", "Copper is found in marble and slate, iron in the hard rocks further down, and sulfur in the pale layered stone near the top.", groups.pamphlets));
    craft.addInsight(InsightRule.reading("Ore and charcoal", "Ore smelted alone gives less metal than ore smelted with charcoal.", groups.pamphlets));
    craft.addInsight(InsightRule.working("Chisels", "A chisel cuts pieces off bare rock and leaves the block standing. It is slower than a pickaxe, but the rock never runs out, so a clone can keep at it.", at.workbench));
    craft.addInsight(InsightRule.reading("Spools", "Record a spool while you work, then place it. A clone repeats what you did from that spot, over and over. It can even place spools of its own.", groups.pamphlets));
}

void addGameRecipes(ref CraftingTables craft, ref const BaseBlocks base, ref const GameBlocks blocks, ref const GameWares wares, ref const GameStations at, ref const GameGroups groups) {
    craft.addRecipe(Making(at.workbench, 3, made(blocks.spoolEditor)), craft.need(base.woodPlanks, 9), craft.need(wares.lens, 3));
    craft.addRecipe(Making(at.workbench, 2, made(base.carpet)), craft.need(groups.fibers, 3));
    addDyeRecipes(craft, base, wares, at);
    craft.addRecipe(Making(at.anvil, 3, made(wares.rangefinder)), craft.need(wares.lens, 3), craft.need(wares.copperBar, 3));
    craft.addRecipe(Making(HAND, 0.5f, made(base.woodPlanks), 3), craft.need(groups.woods));
    craft.addRecipe(Making(HAND, 1.5f, made(blocks.workbench)), craft.need(base.woodPlanks, PLANKS_PER_WORKBENCH));
    craft.addRecipe(Making(at.workbench, 1, made(wares.chisel)), craft.need(base.woodPlanks, PLANKS_PER_CHISEL));
    craft.addRecipe(Making(at.workbench, 2, made(blocks.chest)), craft.need(base.woodPlanks, PLANKS_PER_CHEST));
    craft.addRecipe(Making(at.workbench, 1, made(blocks.sign), 3), craft.need(base.woodPlanks, 3), craft.need(wares.charcoal));
    craft.addRecipe(Making(at.workbench, 1, made(blocks.littleSign), 9), craft.need(base.woodPlanks, 3), craft.need(wares.charcoal));
    craft.addRecipe(Making(at.workbench, 1, made(blocks.door), 3), craft.need(base.woodPlanks, 3));
    addSignalRecipes(craft, base, blocks, wares, at, groups);
    craft.addRecipe(Making(at.workbench, 1.5f, made(wares.woodenPickaxe)), craft.need(base.woodPlanks, PLANKS_PER_PICKAXE));
    craft.addRecipe(Making(at.workbench, 2, made(wares.stonePickaxe)), craft.need(base.woodPlanks, PLANKS_PER_PICKAXE), craft.need(groups.stones, 9));
    craft.addRecipe(Making(at.workbench, 3, made(blocks.furnace)), craft.need(groups.stones, STONES_PER_FURNACE));
    craft.addRecipe(Making(at.workbench, 3, made(blocks.anvil)), craft.need(groups.stones, 3), craft.need(wares.copperBar, 3));
    craft.addRecipe(Making(at.furnace, 1, made(base.glass)), craft.need(groups.sands, 3));
    craft.addRecipe(Making(at.furnace, 2, made(wares.copperBar)), craft.need(base.copperOre, 3));
    craft.addRecipe(Making(at.furnace, 3, made(wares.ironBar)), craft.need(base.ironOre, 3));
    craft.addRecipe(Making(at.anvil, 3, made(wares.copperPickaxe)), craft.need(base.woodPlanks, PLANKS_PER_PICKAXE), craft.need(wares.copperBar, 9));
    craft.addRecipe(Making(at.anvil, 4, made(wares.ironPickaxe)), craft.need(wares.ironBar, IRON_PER_PICKAXE), craft.need(base.woodPlanks, PLANKS_PER_PICKAXE));
    craft.addRecipe(Making(at.anvil, 9, made(wares.steelPickaxe)), craft.need(base.steel, 27), craft.need(base.woodPlanks, PLANKS_PER_PICKAXE));
    craft.addRecipe(Making(at.anvil, 1.5f, made(wares.shears)), craft.need(wares.copperBar, 3));
    craft.addRecipe(Making(at.anvil, 2, made(blocks.beacon)), craft.need(base.glass), craft.need(wares.copperBar));
    craft.addRecipe(Making(at.furnace, 2, made(base.firedBrick)), craft.need(groups.clays, 3));
    craft.addRecipe(Making(at.furnace, 2, made(wares.charcoal), 3), craft.need(groups.woods));
    craft.addRecipe(Making(at.furnace, 3, made(wares.ironBar), 3), craft.need(base.ironOre, 3), craft.need(wares.charcoal));
    craft.addRecipe(Making(at.furnace, 2, made(wares.copperBar), 3), craft.need(base.copperOre, 3), craft.need(wares.charcoal));
    craft.addRecipe(Making(at.workbench, 2, made(base.sand)), craft.need(groups.sandySoils, 3));
    craft.addRecipe(Making(at.workbench, 2, made(base.clay)), craft.need(groups.siltySoils, 3));
    craft.addRecipe(Making(at.furnace, 1.5f, made(base.glass)), craft.need(groups.fineSoils, 3));
    craft.addRecipe(Making(at.furnace, 1, made(base.glass), 3), craft.need(groups.sands, 3), craft.need(groups.waters));
    craft.addRecipe(Making(at.furnace, 1, made(base.glass)), craft.need(base.lava));
    craft.addRecipe(Making(at.workbench, 3, made(blocks.furnace)), craft.need(groups.masonry, 9));
    craft.addRecipe(Making(at.furnace, 1.5f, made(wares.charcoal)), craft.need(groups.cloth, 3));
    craft.addRecipe(Making(at.furnace, 1, made(base.glass), 3), craft.need(groups.lamps));
    craft.addRecipe(Making(at.anvil, 2, made(blocks.beacon)), craft.need(groups.lamps), craft.need(wares.copperBar));
    craft.addRecipe(Making(at.anvil, 2, made(wares.ironBar), 3), craft.need(base.steel));
    craft.addRecipe(Making(at.workbench, 1, made(wares.lens), 3), craft.need(base.glass));
    craft.addRecipe(Making(at.anvil, 2, made(blocks.beacon)), craft.need(wares.lens), craft.need(wares.copperBar));
    craft.addRecipe(Making(at.workbench, 1, made(blocks.spool), 3), craft.need(base.woodPlanks), craft.need(wares.lens));
    craft.addRecipe(Making(at.anvil, 2, made(blocks.beacon)), craft.need(blocks.spool), craft.need(wares.copperBar));
    craft.addRecipe(Making(HAND, 0.5f, made(base.woodPlanks)), craft.need(blocks.spool));
    craft.addRecipe(Making(at.workbench, 1, made(base.gravel)), craft.need(groups.stones));
    addSieveRecipes(craft, base, blocks, wares, at, groups);
    craft.addRecipe(Making(at.anvil, 4, made(base.steel)), craft.need(wares.ironBar, 3), craft.need(wares.charcoal));
    craft.addRecipe(Making(at.workbench, 3, made(blocks.anvil)), craft.need(groups.stones, 3), craft.need(base.steel));
}

void addDyeRecipes(ref CraftingTables craft, ref const BaseBlocks base, ref const GameWares wares, ref const GameStations at) {
    craft.addRecipe(Making(at.workbench, 1, made(wares.berryDye), DYE_PER_MAKING), craft.need(base.berries, 3));
    craft.addRecipe(Making(at.workbench, 1, made(wares.petalDye), DYE_PER_MAKING), craft.need(base.petals, 3));
    craft.addRecipe(Making(at.workbench, 1, made(wares.pollenDye), DYE_PER_MAKING), craft.need(base.pollen, 3));
    craft.addRecipe(Making(at.workbench, 1, made(wares.mossDye), DYE_PER_MAKING), craft.need(base.moss, 3));
    craft.addRecipe(Making(at.workbench, 1, made(wares.rustDye), DYE_PER_MAKING), craft.need(base.ferricSand, 3));
    craft.addRecipe(Making(at.workbench, 1, made(wares.verdigrisDye), DYE_PER_MAKING), craft.need(base.copperOre));
    craft.addRecipe(Making(at.workbench, 1, made(wares.sootDye), DYE_PER_MAKING), craft.need(wares.charcoal));
}

void addSignalRecipes(ref CraftingTables craft, ref const BaseBlocks base, ref const GameBlocks blocks, ref const GameWares wares, ref const GameStations at, ref const GameGroups groups) {
    craft.addRecipe(Making(at.workbench, 1, made(blocks.signalDisplay)), craft.need(groups.wires), craft.need(wares.lens));
    craft.addRecipe(Making(at.workbench, 0.5f, made(blocks.thinWire), WIRES_PER_BAR), craft.need(wares.copperBar), craft.need(base.clay));
    craft.addRecipe(Making(at.workbench, 0.5f, made(blocks.thinWire)), craft.need(groups.wires));
    craft.addRecipe(Making(at.workbench, 0.5f, made(blocks.doubleWire)), craft.need(groups.wires));
    craft.addRecipe(Making(at.workbench, 0.5f, made(blocks.thickWire)), craft.need(groups.wires));
    craft.addRecipe(Making(at.workbench, 0.5f, made(blocks.dottedWire)), craft.need(groups.wires));
    craft.addRecipe(Making(at.workbench, 0.5f, made(blocks.coredWire)), craft.need(groups.wires));
    craft.addRecipe(Making(at.anvil, 2, made(blocks.logicBlock)), craft.need(groups.wires, 3), craft.need(wares.ironBar));
    craft.addRecipe(Making(at.workbench, 0.5f, made(blocks.lever)), craft.need(groups.wires), craft.need(base.woodPlanks));
    craft.addRecipe(Making(at.workbench, 1, made(blocks.tally)), craft.need(groups.wires), craft.need(wares.lens));
    craft.addRecipe(Making(at.workbench, 1, made(blocks.signalLamp)), craft.need(groups.wires), craft.need(base.glass));
    craft.addRecipe(Making(at.anvil, 1, made(blocks.signalDoor)), craft.need(groups.wires), craft.need(wares.ironBar));
    craft.addRecipe(Making(at.workbench, 1, made(blocks.pipe), 9), craft.need(base.glass), craft.need(wares.copperBar));
    craft.addRecipe(Making(at.anvil, 1, made(blocks.ironPipe), 9), craft.need(blocks.pipe, 9), craft.need(wares.ironBar));
    craft.addRecipe(Making(at.anvil, 1, made(blocks.steelPipe), 9), craft.need(blocks.ironPipe, 9), craft.need(base.steel));
    craft.addRecipe(Making(at.workbench, 1, made(blocks.pipeInlet)), craft.need(blocks.pipe), craft.need(base.woodPlanks, 3));
    craft.addRecipe(Making(at.workbench, 1, made(blocks.pipeOutlet)), craft.need(blocks.pipe), craft.need(base.woodPlanks, 3));
}

void addSieveRecipes(ref CraftingTables craft, ref const BaseBlocks base, ref const GameBlocks blocks, ref const GameWares wares, ref const GameStations at, ref const GameGroups groups) {
    craft.addRecipe(Making(at.workbench, 1.5f, made(blocks.sieve)), craft.need(base.woodPlanks, PLANKS_PER_SIEVE));
    craft.addRecipe(Making(at.anvil, 3, made(blocks.fineSieve)), craft.need(blocks.sieve), craft.need(wares.copperBar, 3));
    craft.addRecipe(Making(at.sieve, 3, made(base.copperOre), ORE_PER_SIEVING), craft.need(groups.copperHosts, ROCK_PER_SIEVING));
    craft.addRecipe(Making(at.sieve, 3, made(base.ironOre), ORE_PER_SIEVING), craft.need(groups.ironHosts, ROCK_PER_SIEVING));
    craft.addRecipe(Making(at.sieve, 3, made(base.ironOre), 2 * ORE_PER_SIEVING), craft.need(groups.deepIronHosts, ROCK_PER_SIEVING));
    craft.addRecipe(Making(at.sieve, 3, made(base.sulfur), ORE_PER_SIEVING), craft.need(groups.sulfurHosts, ROCK_PER_SIEVING));
    craft.addRecipe(Making(at.fineSieve, 3, made(base.copperOre), ORE_PER_FINE_SIEVING), craft.need(groups.copperHosts, ROCK_PER_SIEVING));
    craft.addRecipe(Making(at.fineSieve, 3, made(base.ironOre), ORE_PER_FINE_SIEVING), craft.need(groups.ironHosts, ROCK_PER_SIEVING));
    craft.addRecipe(Making(at.fineSieve, 3, made(base.ironOre), 2 * ORE_PER_FINE_SIEVING), craft.need(groups.deepIronHosts, ROCK_PER_SIEVING));
    craft.addRecipe(Making(at.fineSieve, 3, made(base.sulfur), ORE_PER_FINE_SIEVING), craft.need(groups.sulfurHosts, ROCK_PER_SIEVING));
}
