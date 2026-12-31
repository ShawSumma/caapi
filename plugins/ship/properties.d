module plugins.ship.properties;

import base.flags : Flags;
import common.material : Material;
import plugins.chests.storage : Find;
import plugins.circuits.signals : SignalPart;
import plugins.crafting.equipment : Power;
import plugins.crafting.facts : Fact, Facts, ProgramLine;
import plugins.crafting.goods : counted, told;
import plugins.crafting.inventory : Wears;
import plugins.crafting.items : itemOf;
import plugins.crafting.properties : breaksIn, marks, pickaxe, restsAs, tells;
import plugins.screens.icons : Icon;
import plugins.session.plugin : GameContent;
import plugins.ship.blocks : ShipBlocks;
import plugins.ship.goods : BARS_PER_WOLFRAM, METEOR_TIER, ShipWares;
import plugins.ship.lattice : TURN_SECONDS;

immutable ProgramLine[2] COUNTER_RULES = [ProgramLine("t", "(t + 1) % 60", "a > 0"), ProgramLine("n", "(n + (t = 0)) % 1000", "a > 0")];
immutable ProgramLine[2] UNITS_RULES = [ProgramLine("", "n"), ProgramLine("", "0")];
immutable ProgramLine[2] TENS_RULES = [ProgramLine("", "n"), ProgramLine("", "1")];
immutable ProgramLine[2] HUNDREDS_RULES = [ProgramLine("", "n"), ProgramLine("", "2")];
immutable ProgramLine[1] BLINK_RULES = [ProgramLine("", "n % 2 = 1")];

void describeShip(ref Facts known, ref const GameContent game, ref const ShipBlocks blocks, ref const ShipWares wares) {
    describeMoons(known, blocks);
    describeAuroras(known, blocks);
    describeFittings(known, game, blocks);
    describeMast(known, game, blocks);
    stockShip(known, game, blocks, wares);
    with (known.of(wares.kickFrame)) {
        wears = Wears.frame;
        powers = Flags!Power.of(Power.kicks);
        about = "Put it in the frame slot. Next to a wall in the air, let go of the movement keys and jump to push off from it. With 3 carpet you can make it into a glider.";
    }
    known.of(wares.meteorPickaxe) = pickaxe(METEOR_TIER, "Breaks everything a steel pickaxe does.");
}

void describeMoons(ref Facts known, ref const ShipBlocks blocks) {
    known.breaksIn(0.2f, blocks.haze);
    known.breaksIn(0.3f, blocks.ventBloom, blocks.cloud);
    known.breaksIn(0.5f, blocks.ventAsh, blocks.mesaSand);
    known.breaksIn(0.6f, blocks.turf, blocks.dryTurf);
    known.breaksIn(0.7f, blocks.peroxide);
    known.breaksIn(0.8f, blocks.ringIce);
    known.breaksIn(0.9f, blocks.saltPan);
    known.breaksIn(2, blocks.fumingLava);
    known.tells("A plant that grows next to the vents of the toxic moon. It likes dry ground.", blocks.ventBloom);
    known.tells("Ash from a vent. A furnace turns it into charcoal.", blocks.ventAsh);
    known.tells("Gives off a vapor that builds up in your body. It cools into basalt.", blocks.fumingLava);
    known.tells("Pure ice from the rings around the towers on Ochre. Eating 1 hydrates you as much as 3 drinks of water.", blocks.ringIce);
    known.of(blocks.fumingLava).vents = 0.008f;
    with (known.of(blocks.wolfram)) {
        breakSeconds = 4.5f;
        tier = 3;
        facts.set(Fact.shields);
        about = told!("Metal that fell on Monu. A furnace makes " ~ counted!BARS_PER_WOLFRAM ~ " iron bars from 1. It stops radiation.");
    }
    with (known.of(blocks.moonAltar)) {
        breakSeconds = 8;
        tier = 4;
        about = "Use a votive on it to travel to one of your marks or to the start. Needs an iron pickaxe to mine. It works wherever you place it.";
    }
}

void describeAuroras(ref Facts known, ref const ShipBlocks blocks) {
    foreach (aurora; blocks.auroras()) {
        known.breaksIn(0.7f, aurora);
    }
    known.tells("The lower edge of an aurora, where nitrogen glows.", blocks.nitrogenAurora);
    known.tells("Nitrogen and oxygen glow together here.", blocks.mixedAurora);
    known.tells("The green light of oxygen ends here and its red light begins.", blocks.duskAurora);
    known.tells("Oxygen glows like this only where the air is very thin, so it is the top of an aurora.", blocks.thinOxygenAurora);
    known.breaksIn(0.7f, blocks.risingLens, blocks.fallingLens, blocks.fourthLens);
    known.of(blocks.risingLens).turns = blocks.fallingLens;
    known.of(blocks.fallingLens).turns = blocks.risingLens;
    known.tells("What you see through it looks as if its light had more energy. Use it to turn it into a falling lens.", blocks.risingLens);
    known.tells("What you see through it looks as if its light had less energy. Use it to turn it into a rising lens.", blocks.fallingLens);
    known.tells("Shows you the 4th color in what you see through it. It takes the place of the 1st, and plain eyes cannot see it.", blocks.fourthLens);
}

void describeWaySign(ref Facts known, ref const GameContent game, Material sign) {
    with (known.of(sign)) {
        breakSeconds = 0.5f;
        rests = game.blocks.sign;
        about = "Shows the way through the Ship. Use it to write something else on it.";
    }
}

void describeFittings(ref Facts known, ref const GameContent game, ref const ShipBlocks blocks) {
    known.marks(Fact.unbreakable, blocks.hull, blocks.carRail, blocks.car, blocks.launchCar, blocks.track);
    with (known.of(blocks.gravityGauge)) {
        icon = Icon.instrument;
        breakSeconds = 0.5f;
        facts.set(Fact.weighs);
        about = "Shows the gravity at the spot where it is. Look at it to read it.";
    }
    with (known.of(blocks.car)) {
        carSpeed = 12;
        rail = blocks.carRail;
        about = "Stand on it and hold use. It moves along its rail, the way you look.";
    }
    with (known.of(blocks.launchCar)) {
        carSpeed = 60;
        rail = blocks.carRail;
        about = "Stand on it, look along the rail and hold use. At the end of the rail you fly on at the speed of the car.";
    }
    foreach (sign; blocks.downSigns) {
        known.describeWaySign(game, sign);
    }
    foreach (sign; blocks.deckSigns) {
        known.describeWaySign(game, sign);
    }
    foreach (sign; blocks.roomSigns) {
        known.describeWaySign(game, sign);
    }
    known.describeWaySign(game, blocks.hingeSign);
    known.describeWaySign(game, blocks.shipSign);
    foreach (spin, control; blocks.spinControls) {
        with (known.of(control)) {
            facts.set(Fact.unbreakable);
            turnSeconds = TURN_SECONDS[spin];
            about = "Changes how fast this module of the Ship spins. The faster it spins, the heavier you are.";
        }
    }
    known.of(blocks.track).conditions = 3;
    known.tells("On it, your body gets used to the gravity here 3 times as fast.", blocks.track);
}

void describeMast(ref Facts known, ref const GameContent game, ref const ShipBlocks blocks) {
    with (known.of(blocks.mastCounter)) {
        breakSeconds = 0.5f;
        signal = SignalPart.logic;
        rests = game.blocks.logicBlock;
        program = COUNTER_RULES[];
        about = "Someone left rules in it. It counts seconds while the lever under it is on.";
    }
    foreach (digit; blocks.mastDigits) {
        with (known.of(digit)) {
            breakSeconds = 0.5f;
            signal = SignalPart.display;
            rests = game.blocks.signalDisplay;
            about = "Shows 1 digit of what the mast counts.";
        }
    }
    known.of(blocks.mastDigits[0]).program = UNITS_RULES[];
    known.of(blocks.mastDigits[1]).program = TENS_RULES[];
    known.of(blocks.mastDigits[2]).program = HUNDREDS_RULES[];
    with (known.of(blocks.mastLamp)) {
        breakSeconds = 0.5f;
        signal = SignalPart.reactor;
        lights = game.blocks.signalLampLit;
        rests = game.blocks.signalLamp;
        program = BLINK_RULES[];
        about = "Blinks while the mast counts.";
    }
}

void stockShip(ref Facts known, ref const GameContent game, ref const ShipBlocks blocks, ref const ShipWares wares) {
    known.marks(Fact.container, blocks.roofChest, blocks.townChest, blocks.locker, blocks.moonOffering);
    known.restsAs(game.blocks.chest, blocks.roofChest, blocks.townChest, blocks.locker, blocks.moonOffering);
    known.stocks(blocks.roofChest, 1, Find(wares.kickFrame));
    known.stocks(blocks.moonOffering, 1, Find(game.wares.votive));
    known.stocks(blocks.townChest, 3,
        Find(game.wares.ironBar, 3, 3),
        Find(game.wares.lens, 3, 2),
        Find(itemOf(blocks.wolfram), 3, 2),
        Find(game.wares.charcoal, 3, 2),
        Find(game.wares.rangefinder));
    known.stocks(blocks.locker, 1,
        Find(itemOf(game.base.berries), 3, 4),
        Find(game.wares.charcoal, 3, 3),
        Find(itemOf(game.base.carpet), 3, 3),
        Find(game.wares.copperBar, 1, 2),
        Find(itemOf(game.blocks.thinWire), 9, 2),
        Find(game.wares.lens, 1, 2),
        Find(itemOf(game.blocks.spool), 1, 1),
        Find(game.wares.shears, 1, 1));
}
