module plugins.ship.plugin;

import base.array : Array;
import common.loaded : Loaded;
import common.material : including;
import common.perception : Channel, Perception;
import common.worldgen.api : Declare;
import common.worldgen.site : Site;
import common.worldgen.world : Entered, World;
import plugins.caves.tables : CaveMaterials = Materials;
import plugins.crafting.crafting : CraftingTables, Insight;
import plugins.crafting.facts : Facts;
import plugins.earth.blocks : BaseBlocks;
import plugins.journal.guide : QuestTopic;
import plugins.map.areas : AreaId, AreaKind, addArea;
import plugins.pharmacology.blocks : LabBlocks;
import plugins.pharmacology.breeding : Thrives;
import plugins.pharmacology.grounds : CompoundMark, MarkingGround;
import plugins.pharmacology.tables : PharmacologyTables;
import plugins.session.plugin : GameContent, PlaceGroups;
import plugins.session.tables : GameTables;
import plugins.ship.blocks : ShipBlocks;
import plugins.ship.goods : ShipWares, addShipInsights, addShipQuests, addShipRecipes, addShipWares;
import plugins.ship.grounds : dressMoons, hollowMoons, ochreArch;
import plugins.ship.lattice : TrunkEnds;
import plugins.ship.materials : Materials;
import plugins.ship.properties : describeShip;
import plugins.ship.ship : seedShip, shipRoute, trunkEnds;
import plugins.ship.tables : MoonDresses, Ship;
import plugins.ship.tags : CABLE_AREA, HINGE_AREA, MODULE_AREA, MONU, MONU_MODULE, MONU_MODULE_AREA, OCHRE, OCHRE_MODULE, OCHRE_MODULE_AREA, SHIP, SHIP_CABLE, SHIP_HINGE, SHIP_MODULE, TOXIC, TOXIC_MODULE, TOXIC_MODULE_AREA, TRUNK_AREA;
import plugins.turtle.turtle : Turtle;

enum int SCENE_AHEAD = 3;

QuestTopic addShip(ref CraftingTables craft, ref Facts known, ref GameTables tables, ref PharmacologyTables pharmacy, ref Loaded loaded, ref CaveMaterials caves, ref Ship ship, ref const GameContent game, ref const LabBlocks labs, ref const ShipBlocks blocks) {
    ShipWares wares = addShipWares(craft);
    addShipRecipes(craft, game, blocks, wares);
    Insight threeMoons = addShipInsights(craft, game, blocks);
    describeShip(known, game, blocks, wares);
    addShipLenses(loaded, blocks);
    ship.dresses = dressMoons(loaded.palette, tables.atmosphere, game.base, blocks);
    shipMaterials(ship.materials, game, labs, blocks);
    hollowMoons(caves, game.base, blocks);
    tables.roles.altarBlocks = tables.roles.altarBlocks.including(blocks.moonAltar);
    addMoonLife(pharmacy, blocks, ship.dresses, threeMoons);
    return addShipQuests(craft, tables.guide, game, blocks);
}

void addShipLenses(ref Loaded loaded, ref const ShipBlocks blocks) {
    Perception plain;
    Perception rising = plain.with_(Channel.spectrumShift, 1).with_(Channel.spectrumWidth, 2);
    Perception falling = plain.with_(Channel.spectrumShift, -1).with_(Channel.spectrumWidth, 2);
    Perception fourth = plain.with_(Channel.firstEyeRed, -1).with_(Channel.firstEyeFourth, 1);
    loaded.lenses.add(blocks.risingLens, rising, loaded.materials);
    loaded.lenses.add(blocks.fallingLens, falling, loaded.materials);
    loaded.lenses.add(blocks.fourthLens, fourth, loaded.materials);
}

void addMoonLife(ref PharmacologyTables pharmacy, ref const ShipBlocks blocks, MoonDresses dresses, Insight threeMoons) {
    pharmacy.habits.addPlant(blocks.ventBloom, Thrives.arid);
    pharmacy.habits.drinks = pharmacy.habits.drinks.including(blocks.ringIce);
    pharmacy.quenching.ptr[blocks.ringIce.id] = 3;
    pharmacy.fumes.ptr[blocks.sulfurCrust.id] = 0.004f;
    pharmacy.grounds.markingGrounds.append(MarkingGround(CompoundMark.grown, dresses.ochre.value));
    pharmacy.grounds.markingGrounds.append(MarkingGround(CompoundMark.oxidized, dresses.monu.value));
    pharmacy.grounds.keyedInsights.append(threeMoons);
}

void shipMaterials(ref Materials into, ref const GameContent game, ref const LabBlocks labs, ref const ShipBlocks blocks) {
    const(BaseBlocks)* base = &game.base;
    into.door = game.blocks.door;
    into.track = blocks.track;
    into.lever = game.blocks.lever;
    into.wire = game.blocks.thickWire;
    into.signalLamp = game.blocks.signalLamp;
    into.hull = blocks.hull;
    into.deck = base.concrete;
    into.rail = base.firedBrick;
    into.lamp = base.lightPanel;
    into.window = base.glass;
    into.band = base.limeBrick;
    into.furniture = base.woodPlanks;
    into.soil = base.dirt;
    into.seat = base.dyedCarpet;
    into.metal = base.steel;
    into.paper = base.plaster;
    into.tank = base.water;
    into.foam = base.dampCarpet;
    into.plaza = base.granite;
    into.leg = base.sandstone;
    into.footStep = base.limestone;
    into.mastStone = base.gabbro;
    into.towerStone = base.dolomite;
    into.sunlight = base.sunlight;
    into.groveWood = base.birchLog;
    into.groveLeaves = base.birchLeaves;
    into.townWall = base.limeBrick;
    into.townRoof = base.concrete;
    into.townPath = base.dustyRegolith;
    into.townChest = blocks.townChest;
    into.pane = base.glass;
    into.cloud = blocks.cloud;
    into.ringIce = blocks.ringIce;
    into.carRail = blocks.carRail;
    into.car = blocks.car;
    into.launchCar = blocks.launchCar;
    into.spinControls = typeof(into.spinControls).of(blocks.spinControls[]);
    into.downSigns = typeof(into.downSigns).of(blocks.downSigns[]);
    into.hingeSign = blocks.hingeSign;
    into.shipSign = blocks.shipSign;
    into.deckSigns = typeof(into.deckSigns).of(blocks.deckSigns[]);
    into.roomSigns = typeof(into.roomSigns).of(blocks.roomSigns[]);
    into.moonAltar = blocks.moonAltar;
    into.moonOffering = blocks.moonOffering;
    into.haze = blocks.haze;
    into.templeStone = base.marble;
    into.templeFlame = base.sunlight;
    into.auroras = typeof(into.auroras).of(blocks.auroras()[]);
    into.roofChest = blocks.roofChest;
    into.sulfurCrust = blocks.sulfurCrust;
    into.ventFire = blocks.fumingLava;
    into.ventBloom = blocks.ventBloom;
    into.crops = typeof(into.crops).of(base.fern, base.flower, base.moss, base.thornbush);
    into.locker = blocks.locker;
    into.pamphlet = game.blocks.pamphlet;
    into.lightShop = typeof(into.lightShop).of(labs.press, labs.lab, labs.bench, labs.bookFinder);
    into.middleShop = typeof(into.middleShop).of(game.blocks.workbench, game.blocks.furnace, game.blocks.anvil);
    into.decks = typeof(into.decks).of(base.sandstone, base.woodPlanks, base.andesite);
    into.furnitures = typeof(into.furnitures).of(base.birchPlanks, base.sprucePlanks, base.sprucePlanks);
    into.seats = typeof(into.seats).of(base.dyedCarpet, base.dyedCarpet, base.carpet);
    into.metals = typeof(into.metals).of(base.steel, base.steel, base.steel);
    into.papers = typeof(into.papers).of(base.limestone, base.plaster, base.ferricSandstone);
    into.weightBand = blocks.gravityGauge;
    into.arch = ochreArch(*base);
    into.shackWalls = typeof(into.shackWalls).of(base.sprucePlanks, base.woodPlanks, base.ferricSandstone, base.carpet, base.concrete);
    into.mastCounter = blocks.mastCounter;
    into.mastLamp = blocks.mastLamp;
    into.mastDigits = typeof(into.mastDigits).of(blocks.mastDigits[]);
}

void addShipAreas(ref Array!AreaKind kinds, ref const PlaceGroups places) {
    AreaKind ochre = {title: "Ochre", listed: places.ship.listed, ground: OCHRE, sight: OCHRE};
    addArea(kinds, ochre);
    AreaKind monu = {title: "Monu", listed: places.ship.listed, ground: MONU, sight: MONU};
    addArea(kinds, monu);
    AreaKind toxic = {title: "Toxic moon", listed: places.ship.listed, ground: TOXIC, sight: TOXIC};
    addArea(kinds, toxic);
    AreaKind ship = {title: "Ship", listed: places.ship.listed, sight: SHIP};
    AreaId whole = addArea(kinds, ship);
    AreaKind home = {title: "Ship module", within: whole.around, room: MODULE_AREA, sight: SHIP_MODULE};
    addArea(kinds, home);
    AreaKind overOchre = {title: "Ochre module", within: whole.around, room: OCHRE_MODULE_AREA, sight: OCHRE_MODULE};
    addArea(kinds, overOchre);
    AreaKind overToxic = {title: "Toxic moon module", within: whole.around, room: TOXIC_MODULE_AREA, sight: TOXIC_MODULE};
    addArea(kinds, overToxic);
    AreaKind overMonu = {title: "Monu module", within: whole.around, room: MONU_MODULE_AREA, sight: MONU_MODULE};
    addArea(kinds, overMonu);
    AreaKind hinge = {title: "Ship hinge", within: whole.around, room: HINGE_AREA, sight: SHIP_HINGE};
    addArea(kinds, hinge);
    AreaKind cable = {title: "Ship cable", within: whole.around, room: CABLE_AREA, sight: SHIP_CABLE};
    addArea(kinds, cable);
    AreaKind trunk = {title: "Ship trunk", within: whole.around, room: TRUNK_AREA};
    addArea(kinds, trunk);
}

void scene(const(Declare)* declare, Site site, const(Entered)* entered) {
    Turtle ground = Turtle(&declare.api, site).forward(SCENE_AHEAD);
    TrunkEnds ends = trunkEnds(declare, cast(const(Ship)*) entered.state);
    seedShip(&declare.api, ground.site, &ends);
    shipRoute(ground);
}

World shipScene(const(Ship)* ship) {
    return World("ship", "Ship", &scene, ship);
}
