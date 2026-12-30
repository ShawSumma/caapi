module plugins.ship.blocks;

import base.flags : Flags;
import common.material : Material, MaterialSet, Materials, Trait;
import plugins.base.blocks : CRACKS, PLAIN, lit, solid;
import plugins.game.blocks : addHangingSign;
import plugins.ship.materials : AURORA_COLORS, DECK_SIGNS, MAST_PLACES, SPINS, WAYS_DOWN;

enum uint CHEST_COLOR = 0x8c6236;
enum float CHEST_GRAIN = 0.1f;
enum string WAY_SIGN = "little sign";
immutable string[WAYS_DOWN] WAY_DOWN_LETTERINGS = ["Down to Ochre", "Down to toxic moon", "Down to Monu", "Down to the ground"];
immutable string[DECK_SIGNS] DECK_LETTERINGS = ["Common rooms", "Homes", "Workshops", "Stores"];

struct ShipBlocks {
    Material hull;
    Material peroxide;
    Material sulfurCrust;
    Material ventBloom;
    Material ventAsh;
    Material fumingLava;
    Material saltPan;
    Material roofChest;
    Material townChest;
    Material locker;
    Material cloud;
    Material ringIce;
    Material haze;
    Material turf;
    Material dryTurf;
    Material fernStalk;
    Material wolfram;
    Material nitrogenAurora;
    Material mixedAurora;
    Material oxygenAurora;
    Material faintOxygenAurora;
    Material duskAurora;
    Material thinOxygenAurora;
    Material nitrogenIonAurora;
    Material risingLens;
    Material fallingLens;
    Material fourthLens;
    Material mesaSand;
    Material gravityGauge;
    Material carRail;
    Material car;
    Material launchCar;
    Material[WAYS_DOWN] downSigns;
    Material hingeSign;
    Material shipSign;
    Material[DECK_SIGNS] deckSigns;
    Material moonAltar;
    Material moonOffering;
    Material[SPINS] spinControls;
    Material track;
    Material mastCounter;
    Material[MAST_PLACES] mastDigits;
    Material mastLamp;

    Material[AURORA_COLORS] auroras() const {
        return [nitrogenAurora, mixedAurora, oxygenAurora, faintOxygenAurora, duskAurora, thinOxygenAurora, nitrogenIonAurora];
    }

    MaterialSet auroraSet() const {
        Material[AURORA_COLORS] colors = auroras();
        return MaterialSet.of(colors[]);
    }
}

Material addAurora(ref Materials materials, string title, uint color) {
    return materials.solid(title, color, 0.02f, PLAIN, Flags!Trait.of(Trait.hazy, Trait.passable, Trait.glows));
}

ShipBlocks layShipBlocks(ref Materials materials) {
    enum Flags!Trait CUT = Flags!Trait.of(Trait.seeThrough);
    ShipBlocks blocks;
    blocks.hull = materials.solid("hull", 0x606870, 0.03f);
    layMoonBlocks(materials, blocks);
    blocks.nitrogenAurora = materials.addAurora("nitrogen aurora", 0xa85c8c);
    blocks.mixedAurora = materials.addAurora("mixed aurora", 0x8c9a92);
    blocks.oxygenAurora = materials.addAurora("oxygen aurora", 0x62c08a);
    blocks.faintOxygenAurora = materials.addAurora("faint oxygen aurora", 0x3f8478);
    blocks.duskAurora = materials.addAurora("dusk aurora", 0x6c5068);
    blocks.thinOxygenAurora = materials.addAurora("thin oxygen aurora", 0x7c3440);
    blocks.nitrogenIonAurora = materials.addAurora("nitrogen ion aurora", 0x48488c);
    blocks.risingLens = materials.solid("rising lens", 0xdcc896, 0.02f, PLAIN, CUT);
    blocks.fallingLens = materials.solid("falling lens", 0x96bee6, 0.02f, PLAIN, CUT);
    blocks.fourthLens = materials.solid("fourth lens", 0xc8a0dc, 0.02f, PLAIN, CUT);
    layFittings(materials, blocks);
    return blocks;
}

void layMoonBlocks(ref Materials materials, ref ShipBlocks blocks) {
    blocks.peroxide = materials.solid("peroxide", 0x0e0d12, 0.02f, PLAIN, Flags!Trait.of(Trait.fluid));
    blocks.sulfurCrust = materials.solid("sulfur crust", 0xd6c43e, 0.25f);
    blocks.ventBloom = materials.solid("vent flower", 0x78d2c4, 0.3f);
    blocks.ventAsh = materials.solid("vent ash", 0x4a4640, 0.3f);
    blocks.fumingLava = materials.solid("fuming lava", 0xe8641e, 0.2f, CRACKS, Flags!Trait.of(Trait.glows, Trait.fluid));
    blocks.saltPan = materials.solid("salt pan", 0xe8e2d0, 0.08f);
    blocks.roofChest = materials.solid("chest", CHEST_COLOR, CHEST_GRAIN);
    blocks.townChest = materials.solid("chest", CHEST_COLOR, CHEST_GRAIN);
    blocks.cloud = materials.solid("cloud", 0xfbf4ee, 0.1f);
    blocks.ringIce = materials.solid("ring ice", 0xcfe8f4, 0.04f);
    blocks.haze = materials.solid("haze", 0xf2dccc, 0, PLAIN, Flags!Trait.of(Trait.hazy, Trait.passable));
    blocks.turf = materials.solid("turf", 0x4f8a3a, 0.14f);
    blocks.dryTurf = materials.solid("dry turf", 0xb49a46, 0.14f);
    blocks.fernStalk = materials.solid("fern stalk", 0x5a4532, 0.16f);
    blocks.wolfram = materials.solid("wolfram",0x9c988c, 0.05f);
    blocks.mesaSand = materials.solid("mesa sand", 0x2e2422, 0.22f);
    blocks.moonAltar = materials.solid("altar", 0xc9b7d8, 0.05f);
    blocks.moonOffering = materials.solid("chest", CHEST_COLOR, CHEST_GRAIN);
}

void layFittings(ref Materials materials, ref ShipBlocks blocks) {
    blocks.locker = materials.solid("chest", 0x7c868e, 0.05f);
    blocks.gravityGauge = materials.solid("gravity gauge", 0xe2e0d6);
    blocks.carRail = materials.solid("guide rail", 0x9aa0a8, 0, PLAIN, Flags!Trait.of(Trait.seeThrough, Trait.passable));
    blocks.car = materials.solid("car", 0xd6a11e);
    blocks.launchCar = materials.solid("launch car", 0xc23a2a);
    foreach (index, lettering; WAY_DOWN_LETTERINGS) {
        blocks.downSigns[index] = materials.addHangingSign(WAY_SIGN, lettering);
    }
    blocks.hingeSign = materials.addHangingSign(WAY_SIGN, "Up to a hinge");
    blocks.shipSign = materials.addHangingSign(WAY_SIGN, "Up to the Ship");
    foreach (index, lettering; DECK_LETTERINGS) {
        blocks.deckSigns[index] = materials.addHangingSign(WAY_SIGN, lettering);
    }
    foreach (ref control; blocks.spinControls) {
        control = materials.solid("spin control", 0x2a3240);
    }
    blocks.track = materials.solid("running track", 0xd6cebc, 0.04f);
    blocks.mastCounter = materials.lit("logic block", 0x32343c, 0.03f);
    foreach (ref digit; blocks.mastDigits) {
        digit = materials.lit("digit display", 0x101418);
    }
    blocks.mastLamp = materials.solid("signal lamp", 0x3c3a34, 0.04f);
}
