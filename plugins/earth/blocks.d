module plugins.earth.blocks;

import base.flags : Flags;
import base.maybe : Maybe, MaybeIndex;
import common.color : Beyond, beyondPart, lightAround;
import common.finish : Finish;
import common.material : ByteColor, Material, MaterialSet, Materials, Noise, Pattern, Substance, Trait, including;

enum Noise PLAIN = Noise.init;
enum Noise CRUMBS = Noise(Pattern.cloudy, [1.2f, 1.2f, 1, 1.4f]);
enum Noise GRIT = Noise(Pattern.cloudy, [2.4f, 0.4f, 0.1f, 0.6f]);
enum Noise DRIFTS = Noise(Pattern.cloudy, [0.3f, 0.4f, 1.6f, 3.4f]);
enum Noise PEBBLES = Noise(Pattern.speckled, [0, 0.7f, 1.2f, 0]);
enum Noise CRYSTALS = Noise(Pattern.speckled, [0.9f, 0.8f, 0.2f, 0.3f]);
enum Noise COARSE_CRYSTALS = Noise(Pattern.speckled, [0.4f, 1.1f, 0.9f, 0]);
enum Noise BLADES = Noise(Pattern.speckled, [0.8f, 0.5f, 0.3f, 1.8f]);
enum Noise FOLIAGE = Noise(Pattern.speckled, [0.5f, 1, 0.8f, 0.6f]);
enum Noise VEINS = Noise(Pattern.veined, [0, 0, 1.6f, 2.2f]);
enum Noise CRACKS = Noise(Pattern.veined, [0, 0.8f, 1.1f, 0]);
enum Noise PORES = Noise(Pattern.pitted, [0.8f, 0.7f, 0.3f, 0]);
enum Noise VUGS = Noise(Pattern.pitted, [0, 0.4f, 1.4f, 0.9f]);
enum Noise BEDS = Noise(Pattern.layered, [0.8f, 1.2f, 1, 0.7f]);
enum Noise LAMINAE = Noise(Pattern.layered, [1.5f, 1.4f, 0.6f, 0.5f]);
enum Noise BOARDS = Noise(Pattern.planked, [0.6f, 0.6f, 0.3f, 0.2f]);
enum Noise BARK = Noise(Pattern.barked, [0.6f, 1.4f, 1.4f, 0.6f]);
enum Noise BRUSHED = Noise(Pattern.streaked, [2.4f, 0.7f, 0, 0.2f]);
enum Noise WEAVE = Noise(Pattern.cloudy, [2.6f, 0.2f, 0, 0.4f]);

enum float WATER_REFRACTION = 1.333f;
enum float COPPER_DYE = 1.4f;

struct Families {
    uint mist;
    uint ember;
    uint tide;
}

struct BaseBlocks {
    Families families;

    Material dirt;
    Material sand;
    Material ferricSand;
    Material silt;
    Material clay;
    Material mud;
    Material sandyLoam;
    Material siltyLoam;
    Material clayLoam;
    Material gravel;
    Material grass;
    Material lushGrass;
    Material coarseGrass;
    Material dryGrass;
    Material mudGrass;
    Material caveGrass;
    Material snow;
    Material ice;
    Material iceSlush;
    Material limestone;
    Material dolomite;
    Material shale;
    Material slate;
    Material sandstone;
    Material ferricSandstone;
    Material marble;
    Material granite;
    Material diorite;
    Material andesite;
    Material gabbro;
    Material basalt;
    Material olivine;
    Material water;
    Material lava;
    Material oakLog;
    Material oakLeaves;
    Material birchLog;
    Material birchLeaves;
    Material spruceLog;
    Material spruceLeaves;
    Material woodPlanks;
    Material firedBrick;
    Material limeBrick;
    Material concrete;
    Material steel;
    Material glass;
    Material jungleLog;
    Material jungleLeaves;
    Material acaciaLog;
    Material acaciaLeaves;
    Material cherryLog;
    Material cherryLeaves;
    Material mapleLog;
    Material mapleLeaves;
    Material willowLeaves;
    Material cactus;
    Material wallpaper;
    Material stainedWallpaper;
    Material carpet;
    Material dampCarpet;
    Material ceilingTile;
    Material birchPlanks;
    Material sprucePlanks;
    Material cherryPlanks;
    Material maplePlanks;
    Material acaciaPlanks;
    Material lightPanel;
    Material dyedCarpet;
    Material sunlight;
    Material plaster;
    Material wetConcrete;
    Material glazedTile;
    Material mistStone;
    Material mistLight;
    Material emberStone;
    Material emberLight;
    Material tideStone;
    Material tideLight;
    Material ironOre;
    Material copperOre;
    Material sulfur;
    Material fern;
    Material flower;
    Material thornbush;
    Material moss;
    Material rockglow;
    Material hangvine;
    Material hangfruit;
    Material manyhead;
    Material manyheadBud;
    Material ringLamp;
    Material beadLamp;
    Material mushroomStem;
    Material mushroomCap;
    Material flowerStem;
    Material petals;
    Material pollen;
    Material berries;
    Material regolith;
    Material dustyRegolith;
    Material ferricRegolith;

    MaterialSet plantGround() const {
        return MaterialSet.of(dirt, grass, mudGrass, lushGrass, dryGrass, coarseGrass);
    }

    MaterialSet rockGround() const {
        return MaterialSet.of(gabbro, granite, regolith, dustyRegolith, ferricRegolith);
    }

    MaterialSet stones() const {
        return MaterialSet.of(limestone, dolomite, shale, slate, sandstone, ferricSandstone, marble, granite, diorite, andesite, gabbro, basalt, olivine);
    }

    MaterialSet woods() const {
        return MaterialSet.of(oakLog, birchLog, spruceLog, jungleLog, acaciaLog, cherryLog, mapleLog, mushroomStem, flowerStem);
    }
}

Material solid(ref Materials made, string title, uint color, float grain = 0, Noise noise = PLAIN, Flags!Trait traits = Flags!Trait.init) {
    Substance given = {title: title, color: ByteColor.hex(color), grain: grain, noise: noise, traits: traits};
    return made.add(given);
}

Material lit(ref Materials made, string title, uint color, float grain = 0) {
    return made.solid(title, color, grain, PLAIN, Flags!Trait.of(Trait.glows));
}

Material litBeyond(ref Materials made, string title, uint color, float grain, float place) {
    Substance given = {title: title, color: ByteColor.hex(color), grain: grain, beyond: Maybe!Beyond.of(beyondPart(lightAround(place))), traits: Flags!Trait.of(Trait.glows)};
    return made.add(given);
}

Material hiddenIn(ref Materials made, uint family, string title, uint color, float grain, Noise noise, Flags!Trait traits) {
    Substance given = {title: title, color: ByteColor.hex(color), grain: grain, noise: noise, traits: traits, hiddenIn: MaybeIndex!uint.of(family)};
    return made.add(given);
}

Material waterIn(ref Materials made) {
    Substance given = {title: "water", color: ByteColor.hex(0x1f5866), grain: 0.04f, traits: Flags!Trait.of(Trait.fluid, Trait.clear), transmits: ByteColor.hex(0x9ccad0).shares(), refraction: WATER_REFRACTION};
    return made.add(given);
}

BaseBlocks layBase(ref Materials made) {
    enum Flags!Trait DYED = Flags!Trait.of(Trait.takesDye);
    enum Flags!Trait FINISHED = Flags!Trait.of(Trait.takesDye, Trait.takesMake);
    enum Flags!Trait NO_TRAITS = Flags!Trait.init;
    enum Flags!Trait LIT = Flags!Trait.of(Trait.glows);
    BaseBlocks blocks;
    blocks.families = Families(made.addFamily("mist"), made.addFamily("ember"), made.addFamily("tide"));
    layGround(made, blocks);
    blocks.water = made.waterIn();
    blocks.lava = made.solid("lava", 0xdc5014, 0.3f, CRACKS, Flags!Trait.of(Trait.glows, Trait.fluid));
    blocks.oakLog = made.solid("oak log", 0x694b2d, 0.16f, BARK);
    blocks.oakLeaves = made.solid("oak leaves", 0x5c7d3c, 0.2f, FOLIAGE);
    blocks.birchLog = made.solid("birch log", 0xd7d2c3, 0.1f, BARK);
    blocks.birchLeaves = made.solid("birch leaves", 0x93ab58, 0.18f, FOLIAGE);
    blocks.spruceLog = made.solid("spruce log", 0x503a26, 0.2f, BARK);
    blocks.spruceLeaves = made.solid("spruce leaves", 0x465f42, 0.22f, FOLIAGE);
    blocks.woodPlanks = made.solid("wood planks", 0xb48c5a, 0.08f, BOARDS, FINISHED);
    blocks.firedBrick = made.solid("fired brick", 0x828287, 0.07f, PORES, FINISHED);
    blocks.limeBrick = made.solid("lime brick", 0xdcdcd7, 0.04f, DRIFTS, DYED);
    blocks.concrete = made.solid("concrete", 0xa0a09b, 0.05f, PORES, DYED);
    blocks.steel = made.solid("steel", 0x737882, 0.04f, BRUSHED);
    blocks.glass = made.solid("glass", 0xa5cde1, 0, PLAIN, Flags!Trait.of(Trait.seeThrough, Trait.takesDye));
    blocks.jungleLog = made.solid("jungle log", 0x7d5f37, 0.13f, BARK);
    blocks.jungleLeaves = made.solid("jungle leaves", 0x4a7c38, 0.2f, FOLIAGE);
    blocks.acaciaLog = made.solid("acacia log", 0x8c735f, 0.15f, BARK);
    blocks.acaciaLeaves = made.solid("acacia leaves", 0x8f9448, 0.2f, FOLIAGE);
    blocks.cherryLog = made.solid("cherry log", 0x7a4238, 0.12f, BARK);
    blocks.cherryLeaves = made.solid("cherry leaves", 0xeeb4c4, 0.14f, FOLIAGE);
    blocks.mapleLog = made.solid("maple log", 0xa98a68, 0.1f, BARK);
    blocks.mapleLeaves = made.solid("maple leaves", 0xcc7440, 0.18f, FOLIAGE);
    blocks.willowLeaves = made.solid("willow leaves", 0x9fab5e, 0.2f, FOLIAGE);
    blocks.cactus = made.solid("cactus", 0x46823c, 0.1f, BRUSHED);
    blocks.wallpaper = made.solid("wallpaper", 0xd6c57c, 0.03f, BRUSHED, DYED);
    blocks.stainedWallpaper = made.solid("stained wallpaper", 0xbca862, 0.09f, DRIFTS, DYED);
    blocks.carpet = made.solid("carpet", 0xa6945c, 0.06f, WEAVE, FINISHED);
    blocks.dampCarpet = made.solid("damp carpet", 0x847648, 0.1f, DRIFTS, DYED);
    blocks.ceilingTile = made.solid("ceiling tile", 0xe0dac2, 0.05f, PORES, DYED);
    blocks.birchPlanks = made.solid("wood planks", 0xd8c494, 0.08f, BOARDS);
    blocks.sprucePlanks = made.solid("wood planks", 0x7d5b3a, 0.08f, BOARDS);
    blocks.cherryPlanks = made.solid("wood planks", 0xc98d7c, 0.08f, BOARDS);
    blocks.maplePlanks = made.solid("wood planks", 0xd3a877, 0.08f, BOARDS);
    blocks.acaciaPlanks = made.solid("wood planks", 0xb8623a, 0.08f, BOARDS);
    blocks.lightPanel = made.lit("light panel", 0xfcfaec);
    blocks.dyedCarpet = made.solid("carpet", 0x802428, 0.08f, WEAVE, DYED);
    blocks.sunlight = made.lit("sun lamp", 0xfceca8);
    blocks.plaster = made.solid("plaster", 0xdad0ba, 0.025f, DRIFTS, DYED);
    blocks.wetConcrete = made.solid("wet concrete", 0x767670, 0.09f, DRIFTS, DYED);
    blocks.glazedTile = made.solid("glazed tile", 0xe8c030, 0.04f, CRACKS, DYED);
    blocks.mistStone = made.hiddenIn(blocks.families.mist, "mist stone", 0xb0bed6, 0.06f, DRIFTS, NO_TRAITS);
    blocks.mistLight = made.hiddenIn(blocks.families.mist, "mist light", 0xdee8fc, 0, PLAIN, LIT);
    blocks.emberStone = made.hiddenIn(blocks.families.ember, "ember stone", 0x964a34, 0.14f, CRACKS, NO_TRAITS);
    blocks.emberLight = made.hiddenIn(blocks.families.ember, "ember light", 0xff9658, 0, PLAIN, LIT);
    blocks.tideStone = made.hiddenIn(blocks.families.tide, "tide stone", 0x347880, 0.1f, BEDS, NO_TRAITS);
    blocks.tideLight = made.hiddenIn(blocks.families.tide, "tide light", 0x6eecdc, 0, PLAIN, LIT);
    blocks.ironOre = made.solid("iron ore", 0x8c6050, 0.3f, PEBBLES);
    blocks.copperOre = made.solid("copper ore", 0x509678, 0.3f, VEINS);
    blocks.sulfur = made.solid("sulfur", 0xe1d246, 0.2f, CRYSTALS);
    layPlants(made, blocks);
    layMakes(made, blocks);
    return blocks;
}

void layGround(ref Materials made, ref BaseBlocks blocks) {
    blocks.dirt = made.solid("dirt", 0x78553a, 0.13f, CRUMBS);
    blocks.sand = made.solid("sand", 0xdbcb96, 0.05f, GRIT);
    blocks.ferricSand = made.solid("ferric sand", 0xbe643c, 0.07f, GRIT);
    blocks.silt = made.solid("silt", 0xa08c6e, 0.06f, DRIFTS);
    blocks.clay = made.solid("clay", 0xaa6e50, 0.07f, DRIFTS);
    blocks.mud = made.solid("mud", 0x5a4632, 0.12f, VUGS);
    blocks.sandyLoam = made.solid("sandy loam", 0x967850, 0.1f, GRIT);
    blocks.siltyLoam = made.solid("silty loam", 0x82694b, 0.09f, CRUMBS);
    blocks.clayLoam = made.solid("clay loam", 0x875a41, 0.1f, CRUMBS);
    blocks.gravel = made.solid("gravel", 0x87827d, 0.16f, PEBBLES);
    blocks.grass = made.solid("grass", 0x7c9650, 0.13f, BLADES);
    blocks.lushGrass = made.solid("lush grass", 0x669448, 0.12f, BLADES);
    blocks.coarseGrass = made.solid("coarse grass", 0x8a8f58, 0.16f, BLADES);
    blocks.dryGrass = made.solid("dry grass", 0xb8a868, 0.13f, BLADES);
    blocks.mudGrass = made.solid("mud grass", 0x757a48, 0.15f, BLADES);
    blocks.caveGrass = made.solid("cave grass", 0x466450, 0.1f, BLADES);
    blocks.snow = made.solid("snow", 0xf5f8fa, 0.02f, DRIFTS);
    blocks.ice = made.solid("ice", 0xb4d7f0, 0.05f, CRACKS);
    blocks.iceSlush = made.solid("ice slush", 0xc8dce6, 0.05f, VUGS);
    blocks.limestone = made.solid("limestone", 0xc8c3af, 0.07f, PORES);
    blocks.dolomite = made.solid("dolomite", 0xd2cdbe, 0.06f, BEDS);
    blocks.shale = made.solid("shale", 0x5f5f64, 0.14f, LAMINAE);
    blocks.slate = made.solid("slate", 0x4b505a, 0.11f, LAMINAE);
    blocks.sandstone = made.solid("sandstone", 0xcdaf7d, 0.08f, BEDS);
    blocks.ferricSandstone = made.solid("ferric sandstone", 0xaa5037, 0.09f, BEDS);
    blocks.marble = made.solid("marble", 0xebebe6, 0.09f, VEINS);
    blocks.granite = made.solid("granite", 0xa59691, 0.08f, COARSE_CRYSTALS);
    blocks.diorite = made.solid("diorite", 0xc8c8c3, 0.08f, CRYSTALS);
    blocks.andesite = made.solid("andesite", 0x828282, 0.06f, CRYSTALS);
    blocks.gabbro = made.solid("gabbro", 0x3c3c3c, 0.11f, COARSE_CRYSTALS);
    blocks.basalt = made.solid("basalt", 0x323237, 0.1f, PORES);
    blocks.olivine = made.solid("olivine", 0x6e823c, 0.1f, CRYSTALS);
}

void layPlants(ref Materials made, ref BaseBlocks blocks) {
    enum Flags!Trait HANGING = Flags!Trait.of(Trait.leafy, Trait.passable, Trait.climbable);
    enum Flags!Trait HANGING_LIT = Flags!Trait.of(Trait.leafy, Trait.passable, Trait.climbable, Trait.glows);
    blocks.fern = made.solid("fern", 0x3c8c46, 0.15f);
    blocks.flower = made.solid("flower", 0xd278c8, 0.15f);
    blocks.thornbush = made.solid("thornbush", 0x968246, 0.15f);
    blocks.moss = made.solid("moss", 0x6e965a, 0.15f);
    blocks.rockglow = made.litBeyond("rockglow", 0x30897b, 0.15f, 3);
    blocks.hangvine = made.solid("hangvine", 0x4c6434, 0.18f, FOLIAGE, HANGING);
    blocks.hangfruit = made.solid("hangfruit", 0xc48238, 0.1f, PLAIN, HANGING_LIT);
    blocks.manyhead = made.solid("manyhead stem", 0xdcc8d0, 0.14f);
    blocks.manyheadBud = made.litBeyond("manyhead bud", 0xee4f90, 0.08f, 4);
    blocks.ringLamp = made.lit("ring lamp", 0xa16ce1);
    blocks.beadLamp = made.lit("bead lamp", 0x7cb3e7);
    blocks.mushroomStem = made.solid("mushroom stem", 0xe1d7c3, 0.06f);
    blocks.mushroomCap = made.solid("mushroom cap", 0xbe3c37, 0.1f);
    blocks.flowerStem = made.solid("flower stem", 0x50963c, 0.08f);
    blocks.petals = made.solid("petals", 0xeb8cc8, 0.06f);
    blocks.pollen = made.solid("pollen", 0xf5cd3c, 0.15f);
    blocks.berries = made.solid("berries", 0x8c2850, 0.12f);
    blocks.regolith = made.solid("regolith", 0xb8b2a6, 0.06f);
    blocks.dustyRegolith = made.solid("dusty regolith", 0xc4ae8a, 0.06f);
    blocks.ferricRegolith = made.solid("ferric regolith", 0xc0907a, 0.06f);
}

void layMakes(ref Materials made, ref BaseBlocks blocks) {
    made.addMake("oak", ByteColor.hex(0xb48c5a), blocks.woodPlanks, blocks.oakLog);
    ubyte birch = made.addMake("birch", ByteColor.hex(0xd8c494), blocks.woodPlanks, blocks.birchLog);
    ubyte spruce = made.addMake("spruce", ByteColor.hex(0x7d5b3a), blocks.woodPlanks, blocks.spruceLog);
    made.addMake("jungle", ByteColor.hex(0xa87a50), blocks.woodPlanks, blocks.jungleLog);
    ubyte acacia = made.addMake("acacia", ByteColor.hex(0xb8623a), blocks.woodPlanks, blocks.acaciaLog);
    ubyte cherry = made.addMake("cherry", ByteColor.hex(0xc98d7c), blocks.woodPlanks, blocks.cherryLog);
    ubyte maple = made.addMake("maple", ByteColor.hex(0xd3a877), blocks.woodPlanks, blocks.mapleLog);
    made.addMake("mushroom", ByteColor.hex(0xd9cdb6), blocks.woodPlanks, blocks.mushroomStem);
    made.addMake("flower stem", ByteColor.hex(0x8ba05a), blocks.woodPlanks, blocks.flowerStem);
    made.addMake("fern", ByteColor.hex(0x8a9460), blocks.carpet, blocks.fern);
    made.addMake("moss", ByteColor.hex(0x7f8a58), blocks.carpet, blocks.moss);
    made.addMake("vine", ByteColor.hex(0x6e6a48), blocks.carpet, blocks.hangvine);
    made.addMake("clay", ByteColor.hex(0x9c6a55), blocks.firedBrick, blocks.clay);
    made.addMake("loam", ByteColor.hex(0x8c7a62), blocks.firedBrick, blocks.clayLoam);
    made.addMake("mud", ByteColor.hex(0x6b5a4c), blocks.firedBrick, blocks.mud);
    made.addDye(0, blocks.berries);
    made.addDye(0.3f, blocks.ferricSand);
    made.addDye(0.5f, blocks.pollen);
    made.addDye(1, blocks.moss);
    made.addDye(COPPER_DYE, blocks.copperOre);
    made.addDye(2, blocks.petals);
    made.addDye(3, blocks.rockglow);
    made.addDye(4, blocks.manyheadBud);
    made.laid.ptr[blocks.birchPlanks.id].make = birch;
    made.laid.ptr[blocks.sprucePlanks.id].make = spruce;
    made.laid.ptr[blocks.cherryPlanks.id].make = cherry;
    made.laid.ptr[blocks.maplePlanks.id].make = maple;
    made.laid.ptr[blocks.acaciaPlanks.id].make = acacia;
    made.laid.ptr[blocks.dyedCarpet.id].dye = made.dyeOf.ptr[blocks.berries.id];
}
