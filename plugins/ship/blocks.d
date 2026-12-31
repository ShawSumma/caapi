module plugins.ship.blocks;

import base.flags : Flags;
import common.material : Material, Materials, Trait;
import plugins.crafting.blocks : addSign;
import plugins.earth.blocks : CRACKS, PLAIN, lit, solid;
import plugins.ship.materials : AURORA_COLORS, MAST_PLACES, SPINS, WAYS_DOWN;
import plugins.ship.plan : DECK_SIGNS, DECK_USES, DeckUse, MOST_DECKS, deckSignOf;
import plugins.ship.rooms : ROOM_SIGNS, Room;

enum uint CHEST_COLOR = 0x8c6236;
enum float CHEST_GRAIN = 0.1f;
immutable string[WAYS_DOWN] WAY_DOWN_LETTERINGS = ["Down to Ochre", "Down to toxic moon", "Down to Monu", "Down to the ground"];
enum string DECK_NUMBERS = "12345";
static assert(DECK_NUMBERS.length == MOST_DECKS);
enum string[DECK_USES] USE_LETTERINGS = [DeckUse.meeting: "lounges", DeckUse.housing: "homes", DeckUse.working: "workrooms", DeckUse.storing: "stores"];
enum string DECK_LETTERING(uint deck, DeckUse use) = "Deck " ~ DECK_NUMBERS[deck - 1 .. deck] ~ ": " ~ USE_LETTERINGS[use];
immutable string[ROOM_SIGNS] ROOM_LETTERINGS = [
    Room.none: "Homes",
    Room.observation: "Observation room",
    Room.relay: "Relay room",
    Room.postings: "Job postings",
    Room.commons: "Dining room",
    Room.clinic: "Clinic",
    Room.galley: "Kitchen",
    Room.laundry: "Laundry",
    Room.teaching: "Classroom",
    Room.portCommon: "Window seats",
    Room.trainer: "Training room",
    Room.allocation: "Supply office",
    Room.medicalBay: "Hospital",
    Room.stores: "Storeroom",
    Room.ringCommon: "Meeting hall",
    Room.flightDeck: "Flight deck",
    Room.lavatory: "Washroom",
    Room.council: "Council room",
    Room.noticeBoard: "Notice board",
    Room.greensRacks: "Garden",
    Room.machineShop: "Machine shop",
    Room.pumpHall: "Pump room",
    Room.archiveOffice: "Archive",
    Room.readingRoom: "Reading room",
    Room.deepStorage: "Cargo hold",
    Room.anchorGallery: "Anchor room",
    Room.assemblyTrack: "Assembly line",
    Room.gym: "Gym",
    Room.waterReclaim: "Water tanks",
    Room.powerRoom: "Power room",
    Room.lounge: "Lounge",
    Room.foundry: "Foundry",
    Room.laboratory: "Laboratory",
    Room.workshop: "Workshop",
    Room.landing: "Stairs",
];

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
    Material[ROOM_SIGNS] roomSigns;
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
}

Material addAurora(ref Materials materials, string title, uint color) {
    return materials.solid(title, color, 0.02f, PLAIN, Flags!Trait.of(Trait.hazy, Trait.passable, Trait.glows));
}

ShipBlocks layShipBlocks(ref Materials materials) {
    enum Flags!Trait CUT = Flags!Trait.of(Trait.seeThrough);
    ShipBlocks blocks;
    blocks.hull = materials.solid("hull", 0xc6c4ba, 0.03f);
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
        blocks.downSigns[index] = materials.addSign(lettering);
    }
    blocks.hingeSign = materials.addSign("Up to the other modules");
    blocks.shipSign = materials.addSign("Up to the Ship");
    static foreach (deck; 1 .. MOST_DECKS + 1) {
        static foreach (use; 0 .. DECK_USES) {
            blocks.deckSigns[deckSignOf(deck, cast(DeckUse) use)] = materials.addSign(DECK_LETTERING!(deck, cast(DeckUse) use));
        }
    }
    foreach (room, lettering; ROOM_LETTERINGS) {
        blocks.roomSigns[room] = materials.addSign(lettering);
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
