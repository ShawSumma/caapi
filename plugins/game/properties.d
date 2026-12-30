module plugins.game.properties;

import base.flags : Flags;
import common.material : Material;
import plugins.base.blocks : BaseBlocks;
import plugins.crafting.inventory : Wears;
import plugins.game.blocks : GameBlocks;
import plugins.game.equipment : Power;
import plugins.game.facts : BlockFacts, Fact, Facts, WareFacts;
import plugins.game.goods : GameWares, ORE_PER_FINE_SIEVING, ORE_PER_SIEVING, ROCK_PER_SIEVING, counted, told;
import plugins.game.icons : Icon;
import plugins.game.pipes : Conveys;
import plugins.game.signals : SignalPart;
import plugins.game.tags : Laying;

enum string DYE_ABOUT = "Dyes cloth, carpet, planks, plaster, masonry or glass. Use it on a block, or drop it on a stack in your inventory.";
enum string WIRE_ABOUT = "Wires with the same line on them that touch share all their signals. Signals with the same name are added up. Use a wire to read it.";
enum string PIPE_ABOUT = "Carries items one at a time to the nearest outlet with room for them. Iron pipes are 2 times as fast, steel pipes 4 times. Use it to choose which item it carries and when.";
enum string DOOR_ABOUT = "Use it to open or close it. Door blocks that touch move as one.";
enum string LAMP_ABOUT = "Lights up while its condition is true. Use it to write the condition.";
enum string SIGNAL_DOOR_ABOUT = "You can walk through it while its condition is true. Use it to write the condition.";
enum string HANGING_SIGN_ABOUT = "A small sign that hangs from the block above it. You can walk through it. Use it to write on it.";
enum Laying BUILDERS = Laying("the builders", 240, 80);

void breaksIn(ref Facts known, float seconds, const(Material)[] materials...) {
    foreach (material; materials) {
        known.of(material).breakSeconds = seconds;
    }
}

void needsTier(ref Facts known, uint tier, const(Material)[] materials...) {
    foreach (material; materials) {
        known.of(material).tier = tier;
    }
}

void tells(ref Facts known, string about, const(Material)[] materials...) {
    foreach (material; materials) {
        known.of(material).about = about;
    }
}

void shows(ref Facts known, Icon icon, const(Material)[] materials...) {
    foreach (material; materials) {
        known.of(material).icon = icon;
    }
}

void restsAs(ref Facts known, Material resting, const(Material)[] materials...) {
    foreach (material; materials) {
        known.of(material).rests = resting;
    }
}

void marks(ref Facts known, Fact fact, const(Material)[] materials...) {
    foreach (material; materials) {
        known.of(material).facts.set(fact);
    }
}

void hangsSign(ref Facts known, Material sign) {
    with (known.of(sign)) {
        about = HANGING_SIGN_ABOUT;
        icon = Icon.made;
        breakSeconds = 0.3f;
    }
}

void describeBase(ref Facts known, ref const BaseBlocks base) {
    known.breaksIn(0.7f, base.dirt, base.sand, base.ferricSand, base.silt, base.clay, base.mud, base.sandyLoam, base.siltyLoam, base.clayLoam, base.gravel, base.grass, base.lushGrass, base.coarseGrass, base.dryGrass, base.mudGrass, base.caveGrass, base.water, base.wallpaper, base.stainedWallpaper, base.carpet, base.dampCarpet, base.dyedCarpet, base.ceilingTile, base.mushroomStem, base.flowerStem, base.regolith, base.dustyRegolith, base.ferricRegolith);
    known.breaksIn(0.3f, base.snow, base.iceSlush, base.glass, base.oakLeaves, base.birchLeaves, base.spruceLeaves, base.jungleLeaves, base.acaciaLeaves, base.cherryLeaves, base.mapleLeaves, base.willowLeaves, base.fern, base.flower, base.thornbush, base.moss, base.mushroomCap, base.petals, base.pollen);
    known.breaksIn(3, base.ice, base.firedBrick, base.limeBrick, base.concrete, base.wetConcrete, base.plaster, base.glazedTile);
    known.needsTier(1, base.ice, base.firedBrick, base.limeBrick, base.concrete, base.wetConcrete, base.plaster, base.glazedTile);
    known.breaksIn(4.5f, base.lava, base.lightPanel, base.sunlight, base.copperOre, base.sulfur, base.ironOre, base.steel);
    known.needsTier(2, base.copperOre, base.sulfur);
    known.needsTier(3, base.ironOre);
    known.needsTier(4, base.steel);
    describeStones(known, base);
    known.tells("You can see and stand on it only while your mist sense is on.", base.mistStone, base.mistLight);
    known.tells("You can see and stand on it only while your tide sense is on.", base.tideStone, base.tideLight);
    known.tells("You can see and stand on it only while your ember sense is on.", base.emberStone, base.emberLight);
    known.tells("A glowing plant that grows on bare rock.", base.rockglow);
    known.tells("A vine that hangs from rock. Walk into it and you hold on inside it. The jump key climbs up, the crouch key climbs down, and you stay where you are if you let go of both. It weaves into carpet.", base.hangvine);
    known.tells("The glowing fruit of a hangvine. It can be eaten, and climbed like the vine.", base.hangfruit);
    known.tells("The stem of a branching plant that grows on bare rock.", base.manyhead);
    known.tells("The glowing bud of a manyhead plant. It can be eaten.", base.manyheadBud);
    known.restsAs(base.woodPlanks, base.birchPlanks, base.sprucePlanks, base.cherryPlanks, base.maplePlanks, base.acaciaPlanks);
    known.restsAs(base.carpet, base.dyedCarpet);
    known.shows(Icon.stone, base.silt, base.siltyLoam, base.caveGrass, base.ice, base.iceSlush);
    known.shows(Icon.plant, base.cactus, base.fern, base.flower, base.thornbush, base.moss);
    known.marks(Fact.snips, base.wallpaper, base.stainedWallpaper, base.carpet, base.dampCarpet, base.dyedCarpet);
    known.laidBy(BUILDERS, base.firedBrick, base.limeBrick, base.concrete, base.wetConcrete, base.plaster, base.ceilingTile, base.glazedTile, base.wallpaper, base.stainedWallpaper, base.carpet, base.dampCarpet, base.dyedCarpet, base.lightPanel, base.sunlight, base.steel);
}

void laidBy(ref Facts known, Laying laying, const(Material)[] materials...) {
    foreach (material; materials) {
        known.of(material).laying = laying;
    }
}

void describeWires(ref Facts known, const(Material)[] wires...) {
    foreach (wire; wires) {
        with (known.of(wire)) {
            breakSeconds = 0.5f;
            signal = SignalPart.conductor;
            about = WIRE_ABOUT;
        }
    }
}

void describeStones(ref Facts known, ref const BaseBlocks base) {
    known.breaksIn(3, base.limestone, base.dolomite, base.shale, base.slate, base.sandstone, base.ferricSandstone, base.marble, base.granite, base.diorite, base.andesite, base.gabbro, base.basalt, base.olivine);
    known.needsTier(1, base.limestone, base.dolomite, base.shale, base.slate, base.sandstone, base.ferricSandstone, base.marble, base.granite, base.diorite, base.andesite, base.gabbro, base.basalt, base.olivine);
    known.marks(Fact.chips, base.limestone, base.dolomite, base.shale, base.slate, base.sandstone, base.ferricSandstone, base.marble, base.granite, base.diorite, base.andesite, base.gabbro, base.basalt, base.olivine);
}

void describeBlocks(ref Facts known, ref const GameBlocks blocks) {
    known.tells("The compass gets a beacon needle that always points to it and shows the distance. The compass is turned on in the settings.", blocks.beacon);
    known.tells("Place it, then use it to make your first tools and stations.", blocks.workbench);
    with (known.of(blocks.furnace)) {
        tier = 1;
        facts.set(Fact.burns);
        about = "Smelts ore, melts sand, fires clay and turns wood into charcoal. It needs air that can feed a fire.";
    }
    with (known.of(blocks.anvil)) {
        tier = 1;
        about = "Makes tools and instruments from metal.";
    }
    known.tells(told!("Makes " ~ counted!ORE_PER_SIEVING ~ " ore from " ~ counted!ROCK_PER_SIEVING ~ " rock."), blocks.sieve);
    with (known.of(blocks.fineSieve)) {
        tier = 1;
        about = told!("Makes " ~ counted!ORE_PER_FINE_SIEVING ~ " ore from " ~ counted!ROCK_PER_SIEVING ~ " rock.");
    }
    with (known.of(blocks.spool)) {
        icon = Icon.electrical;
        signal = SignalPart.spool;
        breakSeconds = 0.3f;
        about = "If you carry a blank spool, your next recording goes onto it. Place a recorded spool to start its clone there. Use it to choose when the clone runs.";
    }
    with (known.of(blocks.spoolEditor)) {
        icon = Icon.station;
        about = "Changes how long a recorded spool runs before it repeats. It also copies spools, but each copy is worse than the last.";
    }
    with (known.of(blocks.collatingDesk)) {
        icon = Icon.station;
        facts.set(Fact.unbreakable);
        about = "Copies a recorded spool perfectly. Uses 3 blank spools.";
    }
    with (known.of(blocks.pamphlet)) {
        breakSeconds = 0.3f;
        facts.set(Fact.snips);
        about = "Use it where it lies to read it.";
    }
    with (known.of(blocks.chest)) {
        facts.set(Fact.container);
        signal = SignalPart.container;
        about = "Has as many slots as your inventory. If you break it, you get what is in it.";
    }
    with (known.of(blocks.sign)) {
        breakSeconds = 0.5f;
        icon = Icon.made;
        about = "Place it, then use it to write on it. The words show on its sides.";
    }
    known.hangsSign(blocks.littleSign);
    with (known.of(blocks.door)) {
        breakSeconds = 0.7f;
        facts.set(Fact.turnsTogether);
        turns = blocks.doorOpen;
        about = DOOR_ABOUT;
    }
    with (known.of(blocks.doorOpen)) {
        breakSeconds = 0.7f;
        facts.set(Fact.turnsTogether);
        turns = blocks.door;
        rests = blocks.door;
        about = DOOR_ABOUT;
    }
    describeSignals(known, blocks);
    describePipes(known, blocks);
}

void describeSignals(ref Facts known, ref const GameBlocks blocks) {
    known.describeWires(blocks.thinWire, blocks.doubleWire, blocks.thickWire, blocks.dottedWire, blocks.coredWire);
    with (known.of(blocks.logicBlock)) {
        breakSeconds = 0.5f;
        signal = SignalPart.logic;
        about = "Sends signals by up to 6 rules. A rule says what to send, as what number and when, such as: send c as a + 1 when a > 0. Use it to write the rules.";
    }
    with (known.of(blocks.lever)) {
        breakSeconds = 0.5f;
        signal = SignalPart.lever;
        turns = blocks.leverOn;
        about = "Use it to turn it on and off. While it is on, it sends signal a with the value 1.";
    }
    with (known.of(blocks.leverOn)) {
        breakSeconds = 0.5f;
        signal = SignalPart.lever;
        turns = blocks.lever;
        rests = blocks.lever;
        about = "While it is on, it sends signal a with the value 1.";
    }
    with (known.of(blocks.tally)) {
        breakSeconds = 0.5f;
        signal = SignalPart.tally;
        about = "Counts the items in the chests next to it and sends the count of each as a signal.";
    }
    with (known.of(blocks.signalLamp)) {
        breakSeconds = 0.5f;
        signal = SignalPart.reactor;
        lights = blocks.signalLampLit;
        about = LAMP_ABOUT;
    }
    with (known.of(blocks.signalLampLit)) {
        breakSeconds = 0.5f;
        signal = SignalPart.reactor;
        rests = blocks.signalLamp;
        about = LAMP_ABOUT;
    }
    with (known.of(blocks.signalDisplay)) {
        breakSeconds = 0.5f;
        signal = SignalPart.display;
        about = "Shows 1 digit of a signal. It is brighter for a higher digit. Look at it to read the digit. Use it to choose the signal and the digit.";
    }
    foreach (digit, shown; blocks.digits) {
        with (known.of(shown)) {
            breakSeconds = 0.5f;
            signal = SignalPart.display;
            rests = blocks.signalDisplay;
            shows = cast(int) digit;
        }
    }
    with (known.of(blocks.signalDoor)) {
        breakSeconds = 1;
        signal = SignalPart.reactor;
        lights = blocks.signalDoorOpen;
        about = SIGNAL_DOOR_ABOUT;
    }
    with (known.of(blocks.signalDoorOpen)) {
        breakSeconds = 1;
        signal = SignalPart.reactor;
        rests = blocks.signalDoor;
        about = SIGNAL_DOOR_ABOUT;
    }
}

void describePipe(ref Facts known, Material pipe, float seconds) {
    with (known.of(pipe)) {
        breakSeconds = 0.3f;
        conveys = Conveys.pipe;
        signal = SignalPart.pipe;
        carrySeconds = seconds;
        about = PIPE_ABOUT;
    }
}

void describePipes(ref Facts known, ref const GameBlocks blocks) {
    known.describePipe(blocks.pipe, 0.2f);
    known.describePipe(blocks.ironPipe, 0.1f);
    known.describePipe(blocks.steelPipe, 0.05f);
    with (known.of(blocks.pipeCarrying)) {
        breakSeconds = 0.3f;
        conveys = Conveys.pipe;
        rests = blocks.pipe;
        about = "Carries items one at a time to the nearest outlet with room for them.";
    }
    with (known.of(blocks.pipeInlet)) {
        breakSeconds = 0.5f;
        conveys = Conveys.inlet;
        signal = SignalPart.conveyor;
        about = "Takes items out of the chest or station next to it and puts them into the pipe next to it.";
    }
    with (known.of(blocks.pipeOutlet)) {
        breakSeconds = 0.5f;
        conveys = Conveys.outlet;
        signal = SignalPart.conveyor;
        about = "Takes items from the pipe next to it and puts them into the chest or station next to it.";
    }
}

void describeWares(ref Facts known, ref const BaseBlocks base, ref const GameWares wares) {
    known.of(wares.copperBar).about = "Made from copper ore in a furnace. Used for tools, wires and pipes.";
    known.of(wares.ironBar).about = "Made from iron ore in a furnace. Used for tools, instruments and steel.";
    known.of(wares.lens).about = "A part of beacons, spools and instruments. Gliding uses up 1.";
    known.of(wares.charcoal).about = "Put 1 in a furnace with 3 ore to get 3 bars instead of 1.";
    known.of(wares.berryDye) = WareFacts(DYE_ABOUT);
    known.of(wares.petalDye) = WareFacts(DYE_ABOUT);
    known.of(wares.pollenDye) = WareFacts(DYE_ABOUT);
    known.of(wares.mossDye) = WareFacts(DYE_ABOUT);
    known.of(wares.rustDye) = WareFacts(DYE_ABOUT);
    known.of(wares.verdigrisDye) = WareFacts(DYE_ABOUT);
    known.of(wares.sootDye) = WareFacts(DYE_ABOUT);
    known.of(wares.berryDye).dye = base.dyes.berry;
    known.of(wares.petalDye).dye = base.dyes.petal;
    known.of(wares.pollenDye).dye = base.dyes.pollen;
    known.of(wares.mossDye).dye = base.dyes.moss;
    known.of(wares.rustDye).dye = base.dyes.rust;
    known.of(wares.verdigrisDye).dye = base.dyes.verdigris;
    known.of(wares.sootDye).dye = base.dyes.soot;
    with (known.of(wares.glider)) {
        wears = Wears.frame;
        powers = Flags!Power.of(Power.kicks, Power.glides);
        about = "Put it in the frame slot. Jump next to a wall without holding a movement key to push off from it. Hold the zoom key to zoom, then let go to glide there. Each glide uses 1 lens.";
    }
    with (known.of(wares.tagReader)) {
        wears = Wears.instrument;
        about = "Shows who placed a block, and when. Put it in an instrument slot, then use a block with an empty hand.";
    }
    with (known.of(wares.rangefinder)) {
        icon = Icon.instrument;
        baseline = 0.1f;
        about = "Hold it and use it to measure the distance to what you look at. It assumes that space is flat, so it is wrong for anything far away.";
    }
    with (known.of(wares.airCell)) {
        wears = Wears.instrument;
        about = "Shows exact air values on the map screen, next to the place you are in. Put it in an instrument slot.";
    }
    known.of(wares.votive).about = "Hold it and use it anywhere to go back to where the world starts. At a temple altar it also takes you to any place you marked. It is used up. Temples keep some in their chests.";
    with (known.of(wares.clockwork)) {
        icon = Icon.part;
        about = "Works a station for you, as long as the station has the ingredients. Open a station and click Clockwork to install it.";
    }
    known.of(wares.woodenPickaxe) = pickaxe(1, "Breaks stone. Put it in the tool slot and it works whatever you hold.");
    known.of(wares.stonePickaxe) = pickaxe(2, "Breaks everything a wooden pickaxe does, and also copper ore and sulfur.");
    known.of(wares.copperPickaxe) = pickaxe(3, "Breaks everything a stone pickaxe does, and also iron ore.");
    known.of(wares.ironPickaxe) = pickaxe(4, "Breaks everything a copper pickaxe does, and also steel.");
    known.of(wares.steelPickaxe) = pickaxe(5, "Breaks everything an iron pickaxe does.");
    with (known.of(wares.chisel)) {
        icon = Icon.tool;
        about = "Hold it and mine bare rock to cut off small pieces. The rest of the block stays.";
    }
    with (known.of(wares.shears)) {
        icon = Icon.tool;
        about = "Hold it and mine cloth, carpet or paper to cut off pieces. The rest of the block stays.";
    }
}

WareFacts pickaxe(uint tier, string about) {
    WareFacts made = {about: about, tier: tier, wears: Wears.tool};
    return made;
}
