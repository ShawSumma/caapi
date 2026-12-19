module app.scripts.views;

import core.stdc.math : acosh, asinhf, atan2, atan2f, ceil, cos, cosh, coshf, exp, fabs, sin, sinh, sinhf, sqrt, sqrtf;
import client.camera : CAMERA_FORWARD;
import common.color : srgbToLinear;
import client.structures : cellLengthOf;
import client.world : LocalWorld, Placement;
import common.worldgen.blueprint : Cover;
import common.worldgen.palette : palette;
import common.worldgen.generation : anchorMotionOf;
import base.splitmix : SplitMix;
import common.worldgen.shell : Garden, GardenSpot, HEDGE_CELLS, LEAST_GARDEN_LEVEL, MazeSpot, PI, TERRACE_SIDE, WorldShell;
import core.stdc.string : memcpy;
import base.maybe : Maybe, MaybeIndex;
import base.names : textFor;
import base.units : Length, Time;
import base.vector3 : Vec3, plus, scaled;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.perception : Channel, DAYLIGHT_LEVEL;
import plugins.game.game : DialTurn;
import common.node : ChunkSlot, ChunkState;
import common.position : Position;
import client.plugins : sceneNameAt;
import client.structures : ensureRisingTag;
import base.array : Array;
import base.numbers : higherOf;
import truths = app.scripts.truths;
import app.scripts.claims : Measure, Topic, claim;
import common.worldgen.horospheres : HorosphereId, ROOT, Rise, edgeOf, ensureAirSideNode, ensureGravityAt, ensureGroundNode, ensureHorosphereHeight, ensureHorosphereOver, ensurePlaneHeight, ensureRise, ensureUndersideAt, ensureVertexClimate;
import common.worldgen.lineage : Heft, Lineage;
import common.worldgen.structure : ColumnSpot, SiteFrame, columnPoint, edgeCells, ensureGroundRing, forwarded, groundSite, moveToLevel, nodeToNode, preciseNodeToNode, rootSite, rootedCorner, sideAxis, siteOf, sitePlacement, turnSite;
import geometry.honeycomb : CORNER_COUNT, Corner, Face, cubeToNode;
import geometry.lorentz : Motion, Normal, Point, Vec4;
import plugins.api.api : HorosphereForm, KindTag, Material, Turn, tagNamed;
import plugins.crafting.crafting : Insight, Upgrade;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, Stack;
import plugins.game.bindings : Rules;
import plugins.game.clones : Use, toggleRecording;
import plugins.game.figure : ArmWork, STRIDE_SWING;
import plugins.game.game : Click, Key, RouteWaypoint, SaveEntry, SaveName, SaveState, Screen, UiAction, UiKind, Unfolded;
import plugins.game.air : airBoardScreen;
import plugins.game.finding : arriveAtSight, firstArrivalOf;
import client.sights : sightAt, sightCount;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.game.screens : actOn, unfold;
import plugins.game.stacking : MOST_FRAMES, addExposure, chooseReference, plateSeed, stackScreen, trueReference;
import app.script : NamedScript, Script, degrees, extractOf, insightNamed, materialNamed, named, recipeNamed;
import plugins.pharmacology.organism : starterDoses;
import plugins.pharmacology.panels : acting;
import plugins.pharmacology.player : ReceptorsShown, bodyScreen, chooseCompound, chosenCompound, compounds, keepCompound, organism, pharma;
import app.scripts.machines : wiresAndPipes;
import climb = app.scripts.climb;
import canopy = app.scripts.canopy;
import escher = app.scripts.escher;
import wilds = app.scripts.wilds;
import strands = app.scripts.strands;
import manyhead = app.scripts.manyhead;
import ways = app.scripts.ways;
import temples = app.scripts.temples;
import areas = app.scripts.areas;
import app.scripts.journal : earlyJournal, longJournal;
import app.scripts.tests : STRAIGHT_SCENE, CopyWell, DOOR_STAND_LIFT, LIBRARY_GROUND, LIBRARY_WELL, ShipFoot, copyRoomUnder, shipPath,ensureCopyWell, SHIP_COMPARTMENT_X, SHIP_CORRIDOR_X, SHIP_DOOR_ALONG, SHIP_DOOR_DECK, SHIP_DOOR_EDGE, BusRoom, SHIP_BUS_RISE, SHIP_BUS_X, busRoomOf, pushToward, stackConsoleSpot, otherTrunkUp,shipHome, SHIP_HEAVY, BOARD_SEARCH_RINGS,shipArm, shipDeckStand, shipGround, MoonWalker, ontoMoon, walkMoon, placeLensPanel, lensScene, placePanel, LENS_AHEAD, ontoMoonUnder, trunkUpFrom, middleArmBeyond, isLongCut, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES, GARDEN_KIND, GARDEN_EDGES, GARDEN_SOIL_Y;
import walk = app.scripts.walk : FLY_SPEED, NOCLIP_SPEED, SETTLE_SECONDS, STRAIGHT_DOWN_DEGREES;
import app.voids : FoundBoulder, Sought, Trunk, findTrunks, placeOfKind, searchBoulders, seedUnderSpawn;
import app.scripts.walk : ensureVertex;
import app.scripts.tests : LEAST_SWEEP_STOPS, SweepPath, nthSweep;
import app.scripts.tests : SHIP_LIGHT, TOWN_BASIN_RINGS, TOWN_SEARCH_EDGES, TOWN_SEARCH_RINGS, liftedOver, nearestAtHeight, ochreTowerStair;
import base.units : Angle;

enum float LANDMARK_APART = 1.5f;
enum double DOSED_SECONDS = 8;
enum double COLLECTOR_WAIT_SECONDS = 40;
enum double MINING_WAIT_SECONDS = 0.4;
enum uint STATION_SLOT = HOTBAR_SLOTS - 1;
enum uint FIRST_PACK_SLOT = HOTBAR_SLOTS;
enum uint MOST_FLOOR_TRIES = 256;
enum Heft VIEW_BRED = Heft(10);
enum float FLORA_RISE = 0.1f;
enum float FLORA_BACK = 0.5f;
enum double FLORA_PITCH = 15;
enum uint FLORA_RINGS = 6;

void above(string structure, string material, uint rings, float lift, double pitch)(ref Script world) {
    world.structure(structure);
    walk.spawn(world);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, materialNamed(material), rings);
    world.check(found.exists, "no %s stands within %u hops of where the world starts", material.ptr, rings);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(lift));
        world.look(degrees(0), degrees(pitch));
        world.step();
    }
}

void backedFrom(string structure, string material, uint rings, float lift, float back, double pitch, float drop = 0, double yaw = 0)(ref Script world) {
    world.structure(structure);
    walk.spawn(world);
    if (drop > 0) {
        world.mode(MovementMode.noclip);
        noclip(world, drop, Key.down);
    }
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, materialNamed(material), rings);
    world.check(found.exists, "no %s lies within %u hops of where the world starts", material.ptr, rings);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(lift));
        world.look(degrees(yaw), degrees(0));
        noclip(world, back, Key.back);
        world.look(degrees(0), degrees(pitch));
        world.step();
    }
}

void landedIn(string structure, string material, uint rings, float lift)(ref Script world) {
    world.structure(structure);
    walk.spawn(world);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, materialNamed(material), rings);
    world.check(found.exists, "no %s lies within %u hops of where the world starts", material.ptr, rings);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(lift));
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS);
        world.look(degrees(0), degrees(0));
        world.step();
    }
}

void landmarkFound(string material, uint rings, float back, float rise, double pitch)(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, materialNamed(material), rings);
    world.check(found.exists, "no %s stands within %u hops of where the default world starts", material.ptr, rings);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(0));
        world.press(back / NOCLIP_SPEED, Key.back);
        world.press(rise / NOCLIP_SPEED, Key.down);
        world.look(degrees(0), degrees(pitch));
        world.step();
    }
}

void overPort(string structure, float lift, double pitch)(ref Script world) {
    world.structure(structure);
    Maybe!Position port = walk.ensurePort(world);
    world.check(port.exists, "found no port near where the world starts");
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(port.value, Length(lift));
        world.look(degrees(0), degrees(pitch));
        world.step();
    }
}

void defaultPort(float lift, float back, double pitch)(ref Script world) {
    world.defaultWorld();
    Maybe!Position port = walk.ensurePort(world);
    world.check(port.exists, "found no port near where the default world starts");
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(port.value, Length(lift));
        noclip(world, back, Key.back);
        world.look(degrees(0), degrees(pitch));
        world.step();
    }
}

immutable Lineage[3] BUNDLED_STRAINS = [Lineage([0x1A2B, 0x3C4D, 0x5E6F, 0x7081]), Lineage([0x9F3E, 0x2D1C, 0x4B5A, 0x6978]), Lineage([0x8877, 0x6655, 0x4433, 0x2211])];
immutable uint[3] BUNDLED_COUNTS = [4, 2, 1];

void bundle(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Stack flowers;
    foreach (index, genes; BUNDLED_STRAINS) {
        Stack run = Stack.ofLiving(named("base:flower"), BUNDLED_COUNTS[index], genes, VIEW_BRED);
        run.pourInto(flowers);
    }
    world.game.inventory.slots[0] = flowers;
    world.game.inventory.slots[FIRST_PACK_SLOT] = flowers;
    world.material(1);
    world.open(Screen.inventory);
    world.hover(UiKind.slot, FIRST_PACK_SLOT);
}

immutable string[2] MINIMAP_FIXTURES = ["game:workbench", "game:chest"];
enum double FIXTURE_TURN = 60;

void minimapFixtures(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.look(degrees(0), degrees(40));
    foreach (fixture; MINIMAP_FIXTURES) {
        view.game.inventory.slots[0] = Stack(named(fixture), 1);
        view.material(1);
        view.step();
        view.placeBlock();
        view.step();
        view.look(degrees(FIXTURE_TURN), degrees(0));
    }
    view.look(degrees(0), degrees(-40));
    view.mode(MovementMode.noclip);
    noclip(view, FIXTURES_BACK, Key.back);
    view.step();
}

enum float FIXTURES_BACK = 1.5f;

immutable string[3] DAYLIGHT_ROW = ["base:marble", "base:sunlight", "base:grey-brick"];
enum double DAYLIGHT_ROW_TURN = 22;
enum double DAYLIGHT_ROW_PITCH = 50;
enum float DAYLIGHT_ROW_BACK = 0.15f;

void lampDaylight(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.look(degrees(-DAYLIGHT_ROW_TURN), degrees(DAYLIGHT_ROW_PITCH));
    foreach (block; DAYLIGHT_ROW) {
        view.game.inventory.slots[0] = Stack(named(block), 1);
        view.material(1);
        view.step();
        view.placeBlock();
        view.step();
        view.look(degrees(DAYLIGHT_ROW_TURN), degrees(0));
    }
    view.look(degrees(-2 * DAYLIGHT_ROW_TURN), degrees(-DAYLIGHT_ROW_PITCH / 2));
    view.mode(MovementMode.noclip);
    noclip(view, DAYLIGHT_ROW_BACK, Key.back);
    view.step();
}

enum string GRAIN_ROW_BLOCK = "base:marble";
enum uint GRAIN_ROW_LENGTH = 3;
enum double GRAIN_CORNER_PITCH = 35;
enum float GRAIN_CORNER_BACK = 0.06f;

enum Edited : ubyte {
    none,
    brokenAndPlaced,
}

void grainRow(Edited edited)(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.game.rules = Rules.creative;
    view.look(degrees(-DAYLIGHT_ROW_TURN), degrees(DAYLIGHT_ROW_PITCH));
    foreach (_; 0 .. GRAIN_ROW_LENGTH) {
        view.game.inventory.slots[0] = Stack(named(GRAIN_ROW_BLOCK), 1);
        view.material(1);
        view.step();
        view.placeBlock();
        view.step();
        view.look(degrees(DAYLIGHT_ROW_TURN), degrees(0));
    }
    if (edited == Edited.brokenAndPlaced) {
        view.look(degrees(-DAYLIGHT_ROW_TURN), degrees(0));
        view.step();
        view.check(view.breakBlock(), "the last block of the row was not broken");
        view.step();
        view.game.inventory.slots[0] = Stack(named(GRAIN_ROW_BLOCK), 1);
        view.material(1);
        view.step();
        view.check(view.placeBlock(), "the last block of the row was not placed again");
        view.step();
        view.look(degrees(DAYLIGHT_ROW_TURN), degrees(0));
    }
    view.look(degrees(-2 * DAYLIGHT_ROW_TURN), degrees(GRAIN_CORNER_PITCH - DAYLIGHT_ROW_PITCH));
    view.mode(MovementMode.noclip);
    noclip(view, GRAIN_CORNER_BACK, Key.back);
    view.step();
}

void newWorldDefault(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.game.openScreen(Screen.newWorld);
}

void newWorldPlaces(ref Script view) {
    newWorldDefault(view);
    view.game.apply(actOn(&unfold, Unfolded.places), Click.primary);
}

void settingsView(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.open(Screen.settings);
}

enum float VENTS_LIFT_EDGES = 0.4f;
enum double VENTS_PITCH = 15;

void toxicView(ref Script view) {
    view.structure("ship");
    MoonWalker walker = ontoMoonUnder(view, trunkUpFrom(view, middleArmBeyond(view, ShipFoot.scene)));
    if (!view.isFailed) {
        walkMoon(view, walker, 1.5, 96);
        view.mode(MovementMode.noclip);
        view.game.placeAt(walker.at, Length(VENTS_LIFT_EDGES * view.game.world.graph.view.edgeOf()));
        view.look(degrees(0), degrees(VENTS_PITCH));
    }
    view.step();}

enum float ROOFS_LIFT_EDGES = 3f;
enum double ROOFS_PITCH = 60;

void ochreRoofs(ref Script view) {
    MoonWalker walker = ontoMoon(view, 0);
    if (!view.isFailed) {
        walkMoon(view, walker, 1.5, 96);
        view.mode(MovementMode.noclip);
        view.game.placeAt(walker.at, Length(ROOFS_LIFT_EDGES * view.game.world.graph.view.edgeOf()));
        view.look(degrees(0), degrees(ROOFS_PITCH));
    }
    view.step();}

void lensPanel(string cut)(ref Script view) {
    placeLensPanel(view, materialNamed(cut));
}

enum double WILD_STRIDE = 1.5;
enum uint WILD_STRIDES = 96;
enum double WILD_LOAD_SECONDS = 8;

void moonWild(uint kind, float rise, double pitch)(ref Script view) {
    MoonWalker walker = ontoMoon(view, kind);
    if (!view.isFailed) {
        walkMoon(view, walker, WILD_STRIDE, WILD_STRIDES);
        view.mode(MovementMode.noclip);
        view.game.placeAt(walker.at, Length(rise * view.game.world.graph.view.edgeOf()));
        view.look(degrees(0), degrees(pitch));
        view.live();
        view.wait(WILD_LOAD_SECONDS);
    }
    view.step();}

void atSight(string title, double yaw, double pitch)(ref Script view) {
    view.defaultWorld();
    uint index = 0;
    while (index < sightCount(view.game.world.graph) && sightAt(view.game.world.graph, index).title != title) {
        index += 1;
    }
    view.check(index < sightCount(view.game.world.graph), "the default world declares no sight '%s'", title.ptr);
    if (!view.isFailed) {
        view.check(arriveAtSight(view.game, index, firstArrivalOf(view.game, index)), "found no %s", title.ptr);
        view.look(degrees(yaw), degrees(pitch));
    }
    view.step();
}

enum double SET_DOWN_SECONDS = 0.5;

void setDown(string structure, string block, double pitch)(ref Script view) {
    if (structure.length == 0) {
        view.defaultWorld();
    } else {
        view.structure(structure);
    }
    view.game.rules = Rules.creative;
    walk.spawn(view);
    view.look(degrees(0), degrees(pitch));
    view.game.inventory.slots[0] = Stack(named(block), 1);
    view.material(1);
    view.wait(SET_DOWN_SECONDS);
    view.check(view.interact(), "could not set down %s", block.ptr);
    view.wait(SET_DOWN_SECONDS);
}

immutable NamedScript[] VIEWS = [
    NamedScript("temple", &temples.templeView!(temples.TempleSight.front)),
    NamedScript("templeside", &temples.templeView!(temples.TempleSight.side)),
    NamedScript("templeflank", &temples.templeView!(temples.TempleSight.flank)),
    NamedScript("templeroom", &temples.templeView!(temples.TempleSight.room)),
    NamedScript("templefar", &temples.templeView!(temples.TempleSight.far)),
    NamedScript("templealtar", &temples.votiveView),
    NamedScript("areatoast", &areaToast),
    NamedScript("areagraph", &areas.graphView),
    NamedScript("areagraphlong", &areas.longGraphView),
    NamedScript("areamark", &areas.markView),
    NamedScript("areagraphship", &areas.shipGraphView),
    NamedScript("lens", &lensPanel!"ship:rising-lens"),
    NamedScript("lensfourth", &lensPanel!"ship:fourth-lens"),
    NamedScript("ochreroofs", &ochreRoofs),
    NamedScript("settings", &settingsView),
    NamedScript("newworlddefault", &newWorldDefault),
    NamedScript("newworldplaces", &newWorldPlaces),
    NamedScript("wiresandpipes", &wiresAndPipes),
    NamedScript("minimapfixtures", &minimapFixtures),
    NamedScript("lampday", &lampDaylight),
    NamedScript("grainrow", &grainRow!(Edited.none)),
    NamedScript("grainrowedited", &grainRow!(Edited.brokenAndPlaced)),
    NamedScript("toxic", &toxicView),
    NamedScript("arborcrown", &rising!("arbor", 0.9f, 3.5f, 60)),    NamedScript("foothigh", &rootFoot!(Relieved.high, 1.8f, 1.8f, 180, 52)),
    NamedScript("footdeep", &rootFoot!(Relieved.deep, 1.1f, 2.4f, 180, 25)),
    NamedScript("valley",&rootFoot!(Relieved.deep, 1.6f, 1.6f, 180, 50)),
    NamedScript("valleyfloor", &valleyFloor),
    NamedScript("arbor", &looking!("arbor", 0, -40)),
    NamedScript("escher", &looking!("escher", 0, 0)),
    NamedScript("hollow", &hollowView),
    NamedScript("hollowmaze", &hollowMazeView),
    NamedScript("hollowabove", &hollowAboveView),
    NamedScript("hollowcorridor", &hollowCorridorView),
    NamedScript("hollowsponge", &hollowFeatureView!(Garden.sponge)),
    NamedScript("hollowpyramid", &hollowFeatureView!(Garden.pyramid)),
    NamedScript("hollowterraces", &hollowTerraceView),
    NamedScript("hollowhtree", &hollowGardenAbove!(Garden.htree)),
    NamedScript("hollowlamp", &hollowMarkView!isLamp),
    NamedScript("hollowfountain", &hollowMarkView!isFountain),
    NamedScript("hollowedge", &hollowEdgeView!(0, 0)),
    NamedScript("hollowedge90", &hollowEdgeView!(90, 0)),
    NamedScript("hollowedge180", &hollowEdgeView!(180, 0)),
    NamedScript("hollowedge270", &hollowEdgeView!(270, 0)),
    NamedScript("hollowacross", &hollowEdgeView!(0, 0, -25)),
    NamedScript("eschervoid", &escher.voidView),
    NamedScript("lamp", &escher.lampView),
    NamedScript("canopy", &canopy.overview),
    NamedScript("canopyworlds", &canopy.inWorlds),
    NamedScript("canopyabove", &canopy.fromAbove),
    NamedScript("canopystacked", &canopy.climbStackedHut),
    NamedScript("canopyhamlet", &canopy.hamletFromGreen),
    NamedScript("canopyperch", &canopy.perchView),
    NamedScript("canopybridge", &canopy.bridgeView),
    NamedScript("canopyriser", &canopy.riserView),
    NamedScript("arborhut", &canopy.hutView),
    NamedScript("arborvines", &canopy.vinesView),
    NamedScript("arborbalcony", &canopy.balconyView),
    NamedScript("arborbalconyside", &canopy.balconySideView),
    NamedScript("arborbalconystand", &canopy.balconyStandView),
    NamedScript("arborladder", &canopy.ladderView),
    NamedScript("arboronward", &canopy.onwardView),
    NamedScript("treesplit", &canopy.splitView),
    NamedScript("lenstruth", &truths.lensTruth),
    NamedScript("escherworlds", &escher.inWorlds),
    NamedScript("escherstaircase", &escher.sownStaircaseView),
    NamedScript("arborclimb", &alongRoute!("arbor", 30, -30)),
    NamedScript("arboraside", &besideAxis!("arbor", 4.0f, 0.9f, 30)),
    NamedScript("arch", &arch),
    NamedScript("farflight", &farFlight),
    NamedScript("horizon", &horizonView),
    NamedScript("lawn", &lawnView),
    NamedScript("planerim", &planeRimView),
    NamedScript("grasslevel", &grassLevel!(0)),
    NamedScript("grassdown", &grassLevel!(20)),
    NamedScript("moonrim", &moonRimView),
    NamedScript("ochre", &moonView!0),
    NamedScript("monu", &moonView!2),
    NamedScript("ochrewild", &moonWild!(0, 0.6f, 25)),
    NamedScript("monuwild", &moonWild!(2, 3, 35)),
    NamedScript("wildpatch", &wilds.patchView!(0)),
    NamedScript("wildpatchlater", &wilds.patchView!(wilds.HALF_LIFE)),
    NamedScript("stacking", &stackingView),
    NamedScript("airboard", &airBoardView),
    NamedScript("mast", &mastView),
    NamedScript("shipgarden", &shipGardenView),
    NamedScript("monucut", &monuCut),
    NamedScript("monucourt", &monuCourt),
    NamedScript("shiplightcabin", &shipCabinOf!(SHIP_LIGHT)),
    NamedScript("shipheavycabin", &shipCabinOf!(SHIP_HEAVY)),
    NamedScript("ochretower", &ochreTower!(Angle(0))),
    NamedScript("ochretowerside", &ochreTower!(Angle(1.5f))),
    NamedScript("journallong", &journalLong),
    NamedScript("babel", &looking!("babel", 0, -30)),
    NamedScript("copyroom", &copyRoomView),
    NamedScript("copyroomcopies", &copyRoomCopies),
    NamedScript("wellmouth", &wellMouth),
    NamedScript("babeltop", &rising!("babel", 1.0f, 1.5f, 50)),
    NamedScript("babelroom", &above!("babel", "game:pamphlet", 6, 0.12f, 75)),
    NamedScript("backroomsbasement", &atRouteStart!("basement", 150, 0)),
    NamedScript("backroomsdeep", &backroomsDeep),
    NamedScript("backroomsdown", &atRouteStart!("backroomsstairs", 150, 0)),
    NamedScript("backrooms", &backrooms),
    NamedScript("backroomsstairs", &atRouteStart!("backroomsstairs", -60, -20)),
    NamedScript("backroomstop", &backroomsTop),
    NamedScript("backroomswalk", &looking!("backrooms", 0, 0)),
    NamedScript("backroomsworlds", &atSight!("the backrooms", 0, 0)),
    NamedScript("bigtree", &bigtree),
    NamedScript("blocks", &blocks),
    NamedScript("building", &looking!("tower", 0, 0)),
    NamedScript("bundle", &bundle),
    NamedScript("cityaerial", &cityAerial),
    NamedScript("cityblock", &cityBlock),
    NamedScript("cityfar", &streetFar),
    NamedScript("city", &looking!("city", 0, -12)),
    NamedScript("climb", &climbTower),
    NamedScript("corner", &corner),
    NamedScript("crownarch", &rising!("crown", 0, 0.6f, -12)),
    NamedScript("crown", &looking!("crown", 0, 0)),
    NamedScript("connectorspiral", &connectorFromAside!("stair spiral plain city one-way")),
    NamedScript("connectorpaired", &connectorFromAside!("stair paired wild backrooms round-trip")),
    NamedScript("connectortrunk", &connectorFromAside!("stair paired wild wild round-trip")),
    NamedScript("trunkfoot", &connectorFoot!("stair paired wild wild round-trip", 0.7f, 0.08f)),
    NamedScript("trunkaside", &connectorFoot!("stair paired wild wild round-trip", 1.5f, 0.3f)),
    NamedScript("spiralfoot", &connectorFoot!("stair spiral wild wild round-trip", 1.5f, 0.3f)),
    NamedScript("pairedfoot", &connectorFoot!("stair paired wild backrooms round-trip", 0.7f, 0.08f)),
    NamedScript("straightfoot", &connectorFoot!("stair straight wild wild round-trip", 1.5f, 0.3f)),
    NamedScript("hallfoot", &connectorFoot!("stair hall wild city round-trip", 1.5f, 0.3f)),
    NamedScript("towerrigfoot", &connectorFoot!("stair tower wild wild round-trip", 0.9f, 0.15f)),
    NamedScript("spiralinside", &alongRoute!("stair spiral wild wild round-trip", 9, -15)),
    NamedScript("straightinside", &upStraight!(6)),
    NamedScript("straightdoor", &upStraight!(0.1)),
    NamedScript("hallinside", &alongRoute!("stair hall wild wild round-trip", 6, -20)),
    NamedScript("straightflip", &upStraight!(20)),
    NamedScript("spiralflip", &alongRoute!("stair spiral wild wild round-trip", 30, -5)),
    NamedScript("citystreet", &looking!("city", 40, 0)),
    NamedScript("citytunnel", &landedIn!("city", "base:gravel", 3, 0.12f)),
    NamedScript("subwayplatform", &backedFrom!("city", "base:pollen", 4, 0.06f, 0.1f, 0, 0, 90)),
    NamedScript("subwaybore", &above!("city", "base:sunlight", 4, -0.09f, 0)),
    NamedScript("subwaymezzanine", &backedFrom!("city", "base:ceiling-tile", 4, 0.07f, 0.02f, 20, 0, 180)),
    NamedScript("subwayentrance", &sidedView!(walk.isEntrance, 3, 10, -3, 3, -2, 8, 45)),
    NamedScript("subwaycorner", &sidedView!(walk.isEntranceCorner, 1, 9, 1, 4, 0, 6, 80)),
    NamedScript("shallowplatform", &sidedView!(walk.isShallowStation, 2.5f, -3, 7.5f, 2.5f, -3, 16, 5)),
    NamedScript("subwaywell", &sidedView!(walk.isWellDoor, 0, -6, 12, 0, -10, 3, 15)),
    NamedScript("subwaycontinued", &sidedView!(walk.isContinuedStation, 0, -5, 6.5f, 0, -5, -10, 15)),
    NamedScript("subwaycrossing", &backedFrom!("city", "base:acacia-wood", 6, 0.08f, 0.1f, 20)),
    NamedScript("subwayabandoned", &sidedView!(walk.isAbandonedStation, -0.5f, -6, 3, -0.5f, -7, 20, 0)),
    NamedScript("subwaytrain", &sidedView!(walk.isDeepParkedCar, 2.5f, -8.5f, 4, 0, -9, 16, 5)),
    NamedScript("subwayjunction", &sidedView!(walk.isRailJunction, -0.5f, -8.5f, 5, -0.5f, -11, 1, 55)),
    NamedScript("watchtower", &landmarkFound!("worlds:watch-lamp", 8, 0.9f, 0.1f, 5)),
    NamedScript("towerfoot", &backedOut!("tower", 0.3f, -25)),
    NamedScript("hamletfoot", &backedOut!("hamlet", 0.2f, -8)),
    NamedScript("vaultshall", &looking!("vaults", 0, 0)),
    NamedScript("vaultscrypt", &sunk!("vaults", 0.5f, 0.5f, -10)),
    NamedScript("terraces", &looking!("terraces", 0, -15)),
    NamedScript("garden", &looking!("garden", 0, -10)),
    NamedScript("gardenbeds", &rising!("garden", 1.0f, 0.5f, 40)),
    NamedScript("trellis", &looking!("trellis", 0, -10)),
    NamedScript("connectorstraight", &connectorFromAside!("stair straight plain city one-way")),
    NamedScript("straightflight", &flightAside!("stair straight wild wild round-trip", 0)),
    NamedScript("straightflightside", &flightAside!("stair straight wild wild round-trip", 90)),
    NamedScript("sweep", &sweepAside!(SWEEP_VIEW_FLIGHT)),    NamedScript("connectorhall", &connectorFromAside!("stair hall plain city one-way")),
    NamedScript("crowntops", &rising!("crown", 1.45f, 0.55f, -35)),
    NamedScript("cubes", &cubes),
    NamedScript("far", &far),
    NamedScript("flight", &flight),
    NamedScript("hamlet", &rising!("hamlet", 0, 0.5f, 20)),
    NamedScript("hiddenstair", &stairFromAside!("plain")),
    NamedScript("hiddenstairmist", &stairFromAside!("base:mist-sight")),
    NamedScript("vaultsstair", &stairFromAside!("plain", "risenvaults")),
    NamedScript("vaultsstairmist", &stairFromAside!("base:mist-sight", "risenvaults")),
    NamedScript("interior", &towardWaypoint!("tower", 6, -10)),
    NamedScript("inventory", &inventoryView),
    NamedScript("landscape", &landscape),
    NamedScript("latticebelow", &rising!("lattice", 0, 0.6f, 50)),
    NamedScript("lattice", &looking!("lattice", 0, -10)),
    NamedScript("latticestair", &poleStair),
    NamedScript("library", &looking!("library", 0, -5)),
    NamedScript("libraryroof", &rising!("library", 0, 1.0f, 60)),
    NamedScript("librarystair", &alongRoute!("library", 46, 35)),
    NamedScript("librarystaff", &above!("library", "game:workbench", 6, 0.12f, 89)),
    NamedScript("librarystaffroom", &backedFrom!("library", "game:workbench", 6, 0.08f, 0.3f, 5, 0, 180)),
    NamedScript("vaultsport", &overPort!("vaults", 0.3f, 70)),
    NamedScript("backroomswellbelow", &downWell!("backrooms", 0.5f, 0.15f, 0, 45)),
    NamedScript("vaultswellbelow", &downWell!("vaults", 0.8f, 0.15f, 0, 45)),
    NamedScript("backroomsworks", &inStack!("backrooms", 1.5f, "base:grey-brick", 0.15f, 0.25f, 0)),
    NamedScript("librarystudy", &above!("library", "pharmacology:press", 3, 0.15f, 80)),
    NamedScript("librarywell", &libraryWell),
    NamedScript("catalog", &catalogDesk),
    NamedScript("libraryturn", &looking!("library", 100, -10)),
    NamedScript("libraryconnector", &connectorFoot!("risenlibrary", 0.8f, 0.3f)),
    NamedScript("libraryconnectorup", &connectorFromAside!("risenlibrary")),
    NamedScript("libraryboiler", &backedFrom!("library", "base:lava", 4, 0.06f, 0.05f, 25, 0.4f)),
    NamedScript("librarybasement", &sunk!("library", 0.4f, 1.0f, 0)),
    NamedScript("librarymeeting", &backedFrom!("library", "base:white-brick", 4, 0.08f, 0.1f, 30)),
    NamedScript("librarystairsdown", &backedFrom!("library", "base:limestone", 4, 0.06f, 0.1f, 35)),
    NamedScript("overview", &overview),
    NamedScript("plantscan", &plantScan),
    NamedScript("bench", &benchView),
    NamedScript("around0", &around!(0)),
    NamedScript("around90", &around!(90)),
    NamedScript("around180", &around!(180)),
    NamedScript("around270", &around!(270)),
    NamedScript("standing0", &standing!(0)),
    NamedScript("standing90", &standing!(90)),
    NamedScript("standing180", &standing!(180)),
    NamedScript("standing270", &standing!(270)),
    NamedScript("markstood", &markStood),
    NamedScript("markaway", &markAway),
    NamedScript("landmark1", &landmarkOf!(1)),
    NamedScript("landmark2", &landmarkOf!(2)),
    NamedScript("landmark3", &landmarkOf!(3, 50)),
    NamedScript("palaceinside", &rising!("palace", 1.3f, 0, 25)),
    NamedScript("palace", &looking!("palace", 0, -10)),
    NamedScript("palacestair", &towardWaypoint!("palace", 6, -15)),
    NamedScript("risencity", &routeEnd!("stair tower plain city one-way", Maybe!size_t.init, -20)),
    NamedScript("risencross", &routeEnd!("stair tower plain city one-way", Maybe!size_t.of(24), -70)),
    NamedScript("risen", &behindRoute!("stair tower plain city one-way")),
    NamedScript("risenwild", &behindRoute!("stair tower plain wild one-way")),
    NamedScript("risings", &risings!(2.0f, -25)),
    NamedScript("risingsup", &risings!(1.2f, -45)),
    NamedScript("showcase", &showcase!(0.12f, 225, -20)),
    NamedScript("shipnumber", &shipNumber),
    NamedScript("shipbus", &shipBusView),
    NamedScript("shipdoor", &shipDoorView!(Use.none)),
    NamedScript("shipdooropen", &shipDoorView!(Use.used)),
    NamedScript("showcaseroofs", &showcase!(1.4f, 45, 60)),
    NamedScript("skyline", &skyline),
    NamedScript("skyward", &skyward),
    NamedScript("slope", &slope),
    NamedScript("body", &bodyView!(ReceptorsShown.working)),
    NamedScript("bodyreceptors", &bodyView!(ReceptorsShown.all)),
    NamedScript("controls", &screen!(Screen.controls)),
    NamedScript("menu", &menuView),
    NamedScript("newworld", &newWorldView),
    NamedScript("newworldstarts", &newWorldStartsView),
    NamedScript("cheats", &cheatsView),
    NamedScript("senses", &screen!(Screen.senses)),
    NamedScript("map", &mapView),
    NamedScript("shiptether", &shipTetherView),
    NamedScript("shipcabin", &shipCabinView),
    NamedScript("shippivot", &shipPivotView),
    NamedScript("shiproom", &shipRoomView),
    NamedScript("shipfoot", &shipFootView),
    NamedScript("trunkstair", &trunkStairView),
    NamedScript("clone", &cloneFigureView),
    NamedScript("clonefront", &cloneTurned!(180)),
    NamedScript("cloneside", &cloneTurned!(90)),
    NamedScript("clonequarter", &cloneTurned!(145)),
    NamedScript("clonestriding", &cloneStridingView),
    NamedScript("clonemining", &cloneMiningView),
    NamedScript("cloneusing", &cloneUsingView),
    NamedScript("clonescreen", &cloneScreenView),
    NamedScript("clones", &cloneListView),
    NamedScript("collector", &collectorView),
    NamedScript("crafting", &craftingView),
    NamedScript("recipetip", &recipeTipView),
    NamedScript("signals", &signalsView),
    NamedScript("guide", &screen!(Screen.guide)),
    NamedScript("workbench", &workbenchView),
    NamedScript("mushroom", &floraView!("base:mushroom-cap")),
    NamedScript("lab", &labView),
    NamedScript("press", &pressView),
    NamedScript("itemcatalog", &catalogView),
    NamedScript("journal", &journalEarly),
    NamedScript("mining", &miningView),
    NamedScript("stairs", &towardWaypoint!("tower", 3, -20)),
    NamedScript("starter", &starterView),
    NamedScript("terrain", &lookingHere!(10)),
    NamedScript("terrainbehind", &perceiving!("base:behind", 10)),
    NamedScript("terraindosed", &dosed),
    NamedScript("terrainnarrow", &perceiving!("base:narrow", 10)),
    NamedScript("terrainsharp", &perceiving!("base:sharp", 10)),
    NamedScript("terrainsoft", &perceiving!("base:soft", 10)),
    NamedScript("terrainswaying", &perceiving!("base:swaying", 10)),
    NamedScript("terrainwide", &perceiving!("base:wide", 10)),
    NamedScript("tower", &tower),
    NamedScript("trail", &trail),
    NamedScript("treebase", &lookingHere!(-10)),
    NamedScript("trees", &trees),
    NamedScript("treetop", &treetop),
    NamedScript("wild", &routeEnd!("stair tower plain wild one-way", Maybe!size_t.init, -10)),
    NamedScript("zenith", &risings!(0.3f, -85)),
    NamedScript("caves", &cavesRim),
    NamedScript("cavesstair", &cavesAlong!(14, 15, 40)),
    NamedScript("mouthstair", &mouthView!("stair", 0.35f, 0.4f, 40)),
    NamedScript("mouthpit", &mouthView!("pit", 0.35f, 0.4f, 40)),
    NamedScript("mouthgully", &mouthView!("gully", 0.35f, 0.4f, 40)),
    NamedScript("mouthadit", &mouthView!("adit", 0.1f, 0.35f, 10)),
    NamedScript("gullyinside", &mouthInside!("gully", 3, 20)),
    NamedScript("aditinside", &mouthInside!("adit", 3, 5)),
    NamedScript("cavesdeep", &mouthInside!("pit", 28, 0)),
    NamedScript("cavesdome", &cavesAlong!(27, 20, -35)),
    NamedScript("cavesglow", &cavesGlow),
    NamedScript("cavesgypsum", &cavesFound!("base:silty-loam", 1.8f, -10)),
    NamedScript("caveschandelier", &cavesFound!("base:snow", 1.8f, -40, Key.down, 0.3f, 0.2f)),
    NamedScript("cavescrystal", &cavesFound!("base:glass", 2.6f, 0, Key.up, CAVES_RISE, 0.2f)),
    NamedScript("vaults", &looking!("vaults", 0, -20)),
    NamedScript("vaultsup", &rising!("vaults", 0, 0.3f, -89)),
    NamedScript("vaultsgallery", &vaultsGallery),
    NamedScript("vaultspassage", &backedFrom!("vaults", "base:red-carpet", 4, 0.06f, 0.05f, 0, 0, 270)),
    NamedScript("wildport", &defaultPort!(0.15f, 0.2f, 40)),
    NamedScript("wildwell", &defaultPort!(-1.9f, 0, -60)),
    NamedScript("vaultscistern", &backedFrom!("vaults", "base:water", 4, 0.1f, 0.35f, 15, 0.3f)),
    NamedScript("vaultsundercroft", &backedFrom!("vaults", "base:lava", 4, 0.1f, 0.25f, 15, 0.3f)),
    NamedScript("sinkhole", &sinkhole),
    NamedScript("routeshaft", &routeShaftTop),
    NamedScript("vertexmarks", &rising!("vertexmarks", 0, 0.4f, 50)),
    NamedScript("backroomspool", &foundIn!("backrooms", "base:water", 0, 0.14f, 0.12f, 60)),
    NamedScript("watertank", &waterTank!(0, 0, 0, 0)),
    NamedScript("watertankabove", &waterTank!(8, -4, 0, 40)),
    NamedScript("lake", &lakeView!(0.3f, 60, 50)),
    NamedScript("backroomscourt", &backroomsCourt),
    NamedScript("cityculvert", &inStack!("city", 1.85f, "base:wet-concrete", 0.15f, 0.25f, -15)),
    NamedScript("cityslag", &inStack!("city", 3.85f, "base:lava", 0.15f, 0.25f, -15)),
    NamedScript("backroomsdamp", &inStack!("backrooms", 1.85f, "base:damp-carpet", 0.15f, 0.25f, -15)),
    NamedScript("backroomsflooded", &inStack!("backrooms", 2.85f, "base:water", 0.15f, 0.25f, -15)),
    NamedScript("backroomsboiler", &inStack!("backrooms", 3.85f, "base:lava", 0.15f, 0.25f, -15)),
    NamedScript("vaultscave", &downWell!("vaults", 2.85f, 0.3f, 0, 10)),
    NamedScript("vaultsreliquary", &inStack!("vaults", 2.85f, "base:red-sandstone", 0.15f, 0.25f, -15)),
    NamedScript("vaultsdrowned", &inStack!("vaults", 3.85f, "base:water", 0.15f, 0.25f, -15)),
    NamedScript("librarywalk", &rising!("library", 1.5f, 0, 0)),
    NamedScript("citywell", &atPort!("city", 0.3f, 0.35f, 40)),
    NamedScript("citywelljoint", &downWell!("city", 1.0f, 0.15f, 90, 15)),
    NamedScript("wildwelljoint", &downWildWell!(1.0f, 0.15f, 15)),
    NamedScript("wildwelllanding", &downWildWell!(2.6f, 0.5f, 20)),
    NamedScript("wildwellbottom", &downWildWell!(2.7f, 0.35f, 60)),
    NamedScript("citywellchamber", &downWell!("city", 2.85f, 0.3f, 0, 10)),
    NamedScript("backroomswell", &atPort!("backrooms", 0.08f, 0.3f, 15)),
    NamedScript("backroomsstairwell", &signAtPort!("backrooms", "base:sunlight", 90, 0.2f, -10)),
    NamedScript("void", &voidBelow),
    NamedScript("uppervoid", &atSight!("the upper void", 0, 0)),
    NamedScript("waterdown", &setDown!("", "base:water", 28.6479)),
    NamedScript("lampdown", &setDown!("lattice", "base:light-panel", 68.7549)),
    NamedScript("under25", &underCave!(2.5f)),
    NamedScript("lampdark", &lampDark),
    NamedScript("under35", &underSpawn!(3.5f)),
    NamedScript("under45", &underSpawn!(4.5f)),
    NamedScript("under90", &underSpawn!(9.0f, 0.6f)),
    NamedScript("underwindow", &underWindow!(WINDOW_RISE, WINDOW_PITCH)),
    NamedScript("underside", &underWindow!(0, UNDERSIDE_PITCH)),
    NamedScript("underup", &underUp),
    NamedScript("lampback00", &lampBack!(0.0f)),
    NamedScript("lampback05", &lampBack!(0.5f)),
    NamedScript("lampback10", &lampBack!(1.0f)),
    NamedScript("lampback15", &lampBack!(1.5f)),
    NamedScript("lampback20", &lampBack!(2.0f)),
    NamedScript("lampback25", &lampBack!(2.5f)),
    NamedScript("lampback28", &lampBack!(2.8f)),
    NamedScript("lampback29", &lampBack!(2.9f)),
    NamedScript("lampback30", &lampBack!(3.0f)),
    NamedScript("lampback31", &lampBack!(3.1f)),
    NamedScript("aloft", &aloft),
    NamedScript("island", &islandFound),
    NamedScript("stars", &starField),
    NamedScript("voidrock", &voidRock!(0, 0)),
    NamedScript("voidrockface", &voidRock!(120, 0)),
    NamedScript("voidrockbelow", &voidRock!(240, -40)),
    NamedScript("voidrocks", &voidRock!(60, -20, 1.1f)),
    NamedScript("voidgrowth", &voidGrowth!("base:rockglow", 30, -45, 0.6f)),
    NamedScript("voidglow", &voidGrowth!("base:rockglow", 30, -15, 1.5f)),
    NamedScript("voidfruit", &voidGrowth!("base:hangfruit", 150, 25, 0.6f)),
    NamedScript("voidstrands", &voidGrowth!("base:hangfruit", 150, 15, 1.2f)),
    NamedScript("manyhead", &manyhead.manyheadView!(manyhead.VIEW_YAW, manyhead.VIEW_RISE, manyhead.VIEW_BACK)),
    NamedScript("manyheadcut", &manyhead.manyheadCutView!(manyhead.Regrowth.cut)),
    NamedScript("manyheadforked", &manyhead.manyheadCutView!(manyhead.Regrowth.regrown)),
    NamedScript("undercrust", &strands.crustView),
    NamedScript("strandcut", &strands.strandView!false),
    NamedScript("strandregrown", &strands.strandView!true),
    NamedScript("voidworks", &voidPlace!("lattice:works", Sought.seed, 10)),
    NamedScript("voidgardens", &voidPlace!("lattice:gardens", Sought.seed, 10)),
    NamedScript("voidgrove", &voidPlace!("lattice:grove", Sought.seed, 10)),
    NamedScript("voidislands", &voidPlace!("lattice:islands", Sought.seed, 10)),
    NamedScript("voidrocks", &voidPlace!("lattice:rocks", Sought.seed, 10)),
    NamedScript("voidopen", &voidPlace!("lattice:open", Sought.seed, 10)),
    NamedScript("voidborder", &voidPlace!("", Sought.border, 10)),
    NamedScript("voidmouth", &trunkView!(TrunkSight.mouth)),
    NamedScript("voidlanding", &trunkView!(TrunkSight.landing)),
    NamedScript("voidcrust", &trunkView!(TrunkSight.crust)),
    NamedScript("wayalong", &ways.wayAlongView),
    NamedScript("wayvine", &ways.wayVineView),
    NamedScript("maze", &mazeWalk),
    NamedScript("mazeabove", &mazeAbove),
    NamedScript("mazeside", &mazeFrom!(-20, 3, -20, 12, 24, 4)),
    NamedScript("mazelights", &mazeFrom!(-20, 8, -20, 12, 24, 35)),
    NamedScript("libraryvoid", &libraryVoid!(LIBRARY_DROP, LIBRARY_VOID_PITCH)),
    NamedScript("libraryvoidaway", &libraryVoid!(LIBRARY_AWAY_DROP, LIBRARY_UP_PITCH)),
    NamedScript("libraryvoidfar", &libraryVoid!(LIBRARY_FAR_DROP, LIBRARY_UP_PITCH)),
    NamedScript("terracesrising", &terracesRising),
    NamedScript("wellbottom", &wellBottom),
    NamedScript("route", &routeView),
    NamedScript("oresight", &oreSightView),
    NamedScript("bodydosed", &bodyDosedView!(3)),
    NamedScript("bodyonedose", &bodyDosedView!(1)),
    NamedScript("flattened", &shaped!("base:soft")),
    NamedScript("unshaped", &shaped!("plain")),
    NamedScript("shapessmoothed", &shaped!("base:smoothed-shapes")),
    NamedScript("shapescraggy", &shaped!("base:craggy-shapes")),
    NamedScript("colorsbleeding", &shaped!("base:bleeding-colors")),
    NamedScript("colorsblotchy", &shaped!("base:blotchy-colors")),
    NamedScript("spectrumslid", &shaped!("base:slid-spectrum")),
    NamedScript("graingritty", &shaped!("base:gritty-grain")),
    NamedScript("graincoarse", &shaped!("base:coarse-grain")),
    NamedScript("near", &nearGround!("plain")),
    NamedScript("nearshapessmoothed", &nearGround!("base:smoothed-shapes")),
    NamedScript("nearshapescraggy", &nearGround!("base:craggy-shapes")),
    NamedScript("nearcolorsbleeding", &nearGround!("base:bleeding-colors")),
    NamedScript("nearcolorsblotchy", &nearGround!("base:blotchy-colors")),
    NamedScript("neargraingritty", &nearGround!("base:gritty-grain")),
    NamedScript("neargraincoarse", &nearGround!("base:coarse-grain")),
    NamedScript("neargraincoarser", &tunedNearGround!("base:gritty-grain", Channel.grainShift, -4)),
    NamedScript("neargrainfiner", &tunedNearGround!("base:gritty-grain", Channel.grainShift, 3)),
    NamedScript("shapesfine", &tunedShape!("base:craggy-shapes", Channel.shapeFrequency, 2)),
    NamedScript("shapesbroad", &tunedShape!("base:craggy-shapes", Channel.shapeFrequency, -2)),
    NamedScript("spectrumhole", &tunedShape!("plain", Channel.spectrumGain, -4)),
    NamedScript("shapesclose", &tunedShape!("base:smoothed-shapes", Channel.shapeDistance, -3)),
    NamedScript("cityshapessmoothed", &cityShaped!("base:smoothed-shapes")),
    NamedScript("cityshapescraggy", &cityShaped!("base:craggy-shapes")),
    NamedScript("cityplain", &cityShaped!("plain")),
    NamedScript("cityshading", &cityDialed!(Channel.cornerShading, 12)),
    NamedScript("sweepinside", &sweepInside!(SWEEP_VIEW_FLIGHT)),
    NamedScript("sweepdoor", &sweepDoor!(SWEEP_VIEW_FLIGHT)),
    NamedScript("sweepdoor7", &sweepDoor!(6)),
    NamedScript("sweepout7", &sweepOut),
];

void sweepOut(ref Script view) {
    SweepPath path = sweepFound(view, 6);
    if (!view.isFailed) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(path.stops.ptr[path.stops.length - 1], view.game.blockLength() * 0.3f);
        view.look(climb.waypointTo(view, path.stops.ptr[path.stops.length - 4]).yaw, degrees(5));
    }
    path.release();
    view.wait(1);
}

enum float FLIGHT_VIEW_BACK = 1.6f;
enum float FLIGHT_VIEW_RISE = 0.5f;

void flightAside(string scene, double yaw)(ref Script view) {
    view.structure(scene);
    view.enterRoute();
    view.mode(MovementMode.noclip);
    view.look(degrees(yaw), degrees(0));
    noclip(view, FLIGHT_VIEW_RISE, Key.up);
    noclip(view, FLIGHT_VIEW_BACK, Key.back);
    view.look(degrees(0), degrees(-10));
    view.wait(1);
}

enum uint SWEEP_VIEW_FLIGHT = 0;
enum float SWEEP_VIEW_ASIDE = 2.5f;
enum uint SWEEP_LANDING_WAITS = 12;
enum double SWEEP_LANDING_WAIT = 0.5;
enum size_t SWEEP_INSIDE_AHEAD = 4;
enum float SWEEP_DOOR_BACK = 0.5f;
enum float SWEEP_DOOR_LIFT = 0.3f;
enum float SWEEP_ASIDE_LIFT = 0.8f;

void landBelow(ref Script view, float lift) {
    noclip(view, lift, Key.up);
    view.mode(MovementMode.walk);
    uint waits = 0;
    while (waits < SWEEP_LANDING_WAITS && !view.isOnGround()) {
        view.wait(SWEEP_LANDING_WAIT);
        waits += 1;
    }
    view.check(view.isOnGround(), "the body let fall beside the connector found no ground under it");
}

SweepPath sweepFound(ref Script view, uint flight) {
    view.defaultWorld();
    SweepPath path = nthSweep(view, flight);
    view.check(path.stops.length >= LEAST_SWEEP_STOPS, "no sweeping connector stands near the start of the default world");
    return path;
}

void sweepAside(uint flight)(ref Script view) {
    SweepPath path = sweepFound(view, flight);
    if (!view.isFailed) {
        Position crest = path.stops.ptr[path.crest];
        view.mode(MovementMode.noclip);
        view.game.placeAt(path.stops.ptr[0], Length(0));
        RouteWaypoint toward = climb.waypointTo(view, crest);
        view.look(toward.yaw, degrees(0));
        noclip(view, toward.horizontal.value / 2, Key.forward);
        view.look(degrees(90), degrees(0));
        noclip(view, SWEEP_VIEW_ASIDE, Key.back);
        noclip(view, SWEEP_ASIDE_LIFT, Key.up);
        aimAt(view, crest);
    }
    path.release();
    view.wait(1);
}

void sweepInside(uint flight)(ref Script view) {
    SweepPath path = sweepFound(view, flight);
    if (!view.isFailed) {
        size_t third = path.stops.length / 3;
        view.game.placeAt(path.stops.ptr[third], Length(0));
        view.wait(SETTLE_SECONDS);
        aimAt(view, path.stops.ptr[third + SWEEP_INSIDE_AHEAD]);
    }
    path.release();
    view.wait(1);
}

void sweepDoor(uint flight)(ref Script view) {
    SweepPath path = sweepFound(view, flight);
    if (!view.isFailed) {
        Position door = path.stops.ptr[0];
        view.mode(MovementMode.noclip);
        view.game.placeAt(door, Length(0));
        view.look(climb.waypointTo(view, path.stops.ptr[1]).yaw, degrees(0));
        noclip(view, SWEEP_DOOR_BACK, Key.back);
        landBelow(view, SWEEP_DOOR_LIFT);
        aimAt(view, door);
    }
    path.release();
    view.wait(1);
}

enum size_t STRAIGHT_AIM_STOP = 3;

void upStraight(double seconds)(ref Script view) {
    view.structure(STRAIGHT_SCENE);
    view.enterRoute();
    view.wait(SETTLE_SECONDS);
    view.look(view.needWaypoint(STRAIGHT_AIM_STOP).yaw, degrees(0));
    view.press(seconds, Key.forward);
    view.look(degrees(0), degrees(-20));
    view.step();
}

void cityShaped(string preset)(ref Script view) {
    cityBlock(view);
    view.perceive(preset);
    view.step();
}

void cityDialed(Channel channel, int turns)(ref Script view) {
    cityBlock(view);
    dialTurns(view, channel, turns);
}

void tunedNearGround(string preset, Channel channel, int turns)(ref Script view) {
    nearGround!preset(view);
    dialTurns(view, channel, turns);
}

void tunedShape(string preset, Channel channel, int turns)(ref Script view) {
    shaped!preset(view);
    dialTurns(view, channel, turns);
}

void dialTurns(ref Script view, Channel channel, int turns) {
    int left = turns;
    while (left > 0) {
        view.game.dial(channel, DialTurn.up);
        left -= 1;
    }
    while (left < 0) {
        view.game.dial(channel, DialTurn.down);
        left += 1;
    }
    view.step();
}

enum double NEAR_GROUND_PITCH = 25;

void nearGround(string preset)(ref Script view) {
    view.perceive(preset);
    lookingHere!(NEAR_GROUND_PITCH)(view);
}

void bodyDosedView(uint doses)(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.game.inventory.gain(Stack(named("pharmacology:assay-kit"), 1));
    foreach (ref given; starterDoses.slice()) {
        view.game.keepCompound(given.molecule, 0, 2);
    }
    foreach (index; 0 .. doses) {
        organism(view.game).dose(starterDoses.ptr[index]);
        view.wait(6);
    }
    chooseCompound(view.game, 1);
    view.game.openAdded(bodyScreen);
    view.step();
}

void shaped(string preset)(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.perceive(preset);
    view.mode(MovementMode.noclip);
    noclip(view, 0.4f, Key.up);
    view.look(degrees(0), degrees(15));
    view.wait(2);
}

void oreSightView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.perceive("base:ore-sight");
    view.mode(MovementMode.noclip);
    noclip(view, 0.8f, Key.down);
    view.look(degrees(0), degrees(20));
    view.wait(1);
}

void routeView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.press(3, Key.forward);
    view.game.toggleMark();
    view.look(degrees(90), degrees(0));
    view.press(6, Key.forward);
    view.game.leadToNextMark();
    view.look(degrees(150), degrees(10));
    view.step();
}

void newWorldView(ref Script view) {
    view.plane(degrees(0));
    view.step();
    view.game.openScreen(Screen.newWorld);
    UiAction creative = {kind: UiKind.pickRules, index: Rules.creative};
    view.game.apply(creative, Click.primary);
    uint scene = 0;
    while (sceneNameAt(scene) != "stair") {
        scene += 1;
    }
    UiAction pick = {kind: UiKind.pickScene, index: scene};
    view.game.apply(pick, Click.primary);
}

void newWorldStartsView(ref Script view) {
    view.plane(degrees(0));
    view.step();
    view.game.openScreen(Screen.newWorld);
    UiAction pick = {kind: UiKind.pickWorld, index: 0};
    view.game.apply(pick, Click.primary);
}

void mapView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.press(3, Key.forward);
    view.game.toggleMark();
    view.look(degrees(90), degrees(0));
    view.press(6, Key.forward);
    view.game.toggleMark();
    view.look(degrees(150), degrees(0));
    view.press(2, Key.forward);
    view.game.leadToNextMark();
    view.game.openScreen(Screen.map);
    view.step();
}

enum size_t SHIP_TETHER_FROM_END = 10;
enum size_t SHIP_CABIN_FROM_END = 65;
enum size_t SHIP_PIVOT_FROM_END = 2;
enum size_t TRUNK_VIEW_STOP = 40;
enum float SHIP_FOOT_BACK = 1.2f;
enum float SHIP_FOOT_RISE = 0.35f;
enum double SHIP_FOOT_PITCH = -5;
enum size_t SHIP_COUNCIL_EDGE = 10;
enum float SHIP_ROOM_FROM_X = -3;
enum float SHIP_ROOM_FROM_Z = 3;
enum float SHIP_ROOM_TOWARD_X = 6;
enum float SHIP_ROOM_TOWARD_Z = 14;
enum float SHIP_ROOM_Y = 5;
enum float SHIP_ROOM_LIFT = 0.03f;
enum double SHIP_ROOM_PITCH = 25;
enum double SHIP_SETTLE_SECONDS = 0.5;

void facingNext(ref Script view, size_t stop) {
    view.enterRoute(stop);
    view.wait(SHIP_SETTLE_SECONDS);
    view.look(view.needWaypoint(stop + 1).yaw, degrees(0));
    view.step();
}

void shipView(ref Script view, size_t fromEnd) {
    view.structure("ship");
    facingNext(view, view.game.world.graph.structures.blueprint.route.length - fromEnd);
}

void shipTetherView(ref Script view) {
    shipView(view, SHIP_TETHER_FROM_END);
}

void shipCabinView(ref Script view) {
    shipView(view, SHIP_CABIN_FROM_END);
}

void shipPivotView(ref Script view) {
    shipView(view, SHIP_PIVOT_FROM_END);
}

void shipFootView(ref Script view) {
    view.structure("ship");
    view.enterRoute(1);
    view.wait(SHIP_SETTLE_SECONDS);
    view.look(view.needWaypoint(2).yaw, degrees(0));
    view.mode(MovementMode.noclip);
    noclip(view, SHIP_FOOT_BACK, Key.back);
    noclip(view, SHIP_FOOT_RISE, Key.up);
    view.look(degrees(0), degrees(SHIP_FOOT_PITCH));
    view.step();
}

void shipRoomView(ref Script view) {
    view.structure("ship");
    SiteFrame edge = shipPath(view, shipArm(view, ShipFoot.scene, 1), SHIP_COUNCIL_EDGE);
    view.game.placeAt(walk.columnPosition(view, edge, SHIP_ROOM_FROM_X, SHIP_ROOM_Y, SHIP_ROOM_FROM_Z), Length(SHIP_ROOM_LIFT));
    view.wait(SHIP_SETTLE_SECONDS);
    view.look(climb.waypointTo(view, walk.columnPosition(view, edge, SHIP_ROOM_TOWARD_X, SHIP_ROOM_Y, SHIP_ROOM_TOWARD_Z)).yaw, degrees(SHIP_ROOM_PITCH));
    view.step();
}

void trunkStairView(ref Script view) {
    view.structure("ship");
    facingNext(view, TRUNK_VIEW_STOP);
}

enum float CLONE_VIEW_BACK = 0.22f;
enum double CLONE_VIEW_PITCH = 8;

void cloneFigureView(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.game.toggleRecording();
    view.wait(1);
    view.game.toggleRecording();
    view.mode(MovementMode.noclip);
    noclip(view, CLONE_VIEW_BACK, Key.back);
    view.look(degrees(0), degrees(CLONE_VIEW_PITCH));
    view.step();
}

enum float CLONE_NEAR_BACK = 0.13f;
enum double CLONE_RECORDED_SECONDS = 1;
enum uint CLONE_POSE_TRIES = 240;
enum float CLONE_POSE_SHARE = 0.9f;
enum double CLONE_WORK_PITCH = 40;

void cloneTurned(double yaw)(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.game.toggleRecording();
    view.wait(CLONE_RECORDED_SECONDS);
    view.game.toggleRecording();
    view.mode(MovementMode.noclip);
    view.look(degrees(yaw), degrees(0));
    noclip(view, CLONE_NEAR_BACK, Key.back);
    view.look(degrees(0), degrees(CLONE_VIEW_PITCH));
    view.step();
}

void watchRecorded(ref Script view, float halfway) {
    view.game.toggleRecording();
    view.mode(MovementMode.noclip);
    noclip(view, halfway, Key.back);
    view.look(degrees(90), degrees(0));
    noclip(view, CLONE_NEAR_BACK, Key.back);
    view.look(degrees(0), degrees(CLONE_VIEW_PITCH));
}

void cloneStridingView(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.game.toggleRecording();
    view.press(CLONE_RECORDED_SECONDS, Key.forward);
    watchRecorded(view, view.game.character.walkSpeed.value * CLONE_RECORDED_SECONDS / 2);
    uint tries = 0;
    while (tries < CLONE_POSE_TRIES && !(view.game.clones.ptr[0].gait.swing() > CLONE_POSE_SHARE * STRIDE_SWING && view.game.clones.ptr[0].frame > view.game.clones.ptr[0].tape.frames.length / 3)) {
        view.step();
        tries += 1;
    }
    view.check(tries < CLONE_POSE_TRIES, "the clone never swung its legs wide while replaying a walk");
}

void cloneMiningView(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.look(degrees(0), degrees(CLONE_WORK_PITCH));
    view.game.toggleRecording();
    view.press(CLONE_RECORDED_SECONDS, Key.mine);
    view.look(degrees(0), degrees(-CLONE_WORK_PITCH));
    watchRecorded(view, 0);
    view.wait(CHOPPING_VIEW_SECONDS);
    view.check(view.game.clones.ptr[0].gait.arm == ArmWork.mining, "the clone is not mining while it replays holding the break key");
}

enum double CHOPPING_VIEW_SECONDS = 0.25;

void cloneUsingView(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.game.toggleRecording();
    view.wait(CLONE_RECORDED_SECONDS);
    view.look(degrees(0), degrees(CLONE_WORK_PITCH));
    view.game.inventory.gain(Stack(named("base:dirt"), 1));
    view.material(1);
    view.step();
    view.check(view.placeBlock(), "could not put a block down while recording");
    view.wait(CLONE_RECORDED_SECONDS);
    view.look(degrees(0), degrees(-CLONE_WORK_PITCH));
    watchRecorded(view, 0);
    uint tries = 0;
    while (tries < CLONE_POSE_TRIES && view.game.clones.ptr[0].gait.arm != ArmWork.reaching) {
        view.step();
        tries += 1;
    }
    view.check(tries < CLONE_POSE_TRIES, "the clone never reached out while replaying a block being set down");
}

void cloneScreenView(ref Script view) {
    cloneFigureView(view);
    view.game.openClone(view.game.clones.ptr[0].id);
    view.step();
}

void cloneListView(ref Script view) {
    cloneFigureView(view);
    view.game.openScreen(Screen.clones);
    view.step();
}

void cheatsView(ref Script view) {
    view.game.rules = Rules.creative;
    view.game.toggleMark();
    screen!(Screen.cheats)(view);
}

SaveEntry listedSave(string name, string world, float seconds, Rules rules, SaveState state) {
    SaveEntry made = SaveEntry(SaveName.of(name));
    made.world[] = 0;
    memcpy(made.world.ptr, world.ptr, world.length);
    made.time = Time(seconds);
    made.rules = rules;
    made.state = state;
    return made;
}

void menuView(ref Script view) {
    view.game.worlds.saves.append(listedSave("worlds-1", "worlds", 754, Rules.survival, SaveState.playable));
    view.game.worlds.saves.append(listedSave("city-1", "city", 5210, Rules.creative, SaveState.playable));
    view.game.worlds.saves.append(listedSave("worlds-survival.16.4", "worlds", 0, Rules.survival, SaveState.otherVersion));
    view.game.worlds.current = MaybeIndex!uint.of(0);
    screen!(Screen.menu)(view);
}

void noclip(ref Script view, float distance, Key key) {
    view.press(distance / NOCLIP_SPEED, key);
}

void looking(string name, double yaw, double pitch)(ref Script view) {
    view.structure(name);
    view.look(degrees(yaw), degrees(pitch));
    view.step();
}

enum float HOLLOW_CENTRE_OUT = 1.0f;

void hollowView(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    view.mode(MovementMode.noclip);
    view.game.placeAt(Position(graph.idAt(graph.anchorSlot), Motion!float.identity()), Length(0));
    noclip(view, HOLLOW_CENTRE_OUT, Key.down);
    view.look(degrees(0), degrees(20));
    view.step();
}

enum float HOLLOW_EDGE_OUT = 8.0f;
enum double HOLLOW_EDGE_PITCH = -60;
enum double HOLLOW_ABOVE_PITCH = 89;
enum float HOLLOW_ABOVE_OUT = 8.5f;

void hollowAboveView(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    view.mode(MovementMode.noclip);
    view.game.placeAt(Position(graph.idAt(graph.anchorSlot), Motion!float.identity()), Length(0));
    noclip(view, HOLLOW_ABOVE_OUT, Key.down);
    view.look(degrees(0), degrees(HOLLOW_ABOVE_PITCH));
    view.live();
    view.wait(HOLLOW_EDGE_LOAD_SECONDS);
}
enum double HOLLOW_EDGE_LOAD_SECONDS = 8;

void hollowEdgeView(double heading, double rise, double pitch = HOLLOW_EDGE_PITCH)(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    view.mode(MovementMode.noclip);
    view.game.placeAt(Position(graph.idAt(graph.anchorSlot), Motion!float.identity()), Length(0));
    view.look(degrees(heading), degrees(rise));
    noclip(view, HOLLOW_EDGE_OUT, Key.down);
    view.look(degrees(0), degrees(pitch));
    view.live();
    view.wait(HOLLOW_EDGE_LOAD_SECONDS);
}

enum uint MOST_MARK_TRIES = 1 << 20;
enum ulong MARK_SEARCH_SALT = 0x4D41_524B;
enum double MARK_CLEAR_CELLS = 6;
enum uint MARK_LAMP_RINGS = 2;

bool isLamp(ref const WorldShell shell, ref const double[3] toward) {
    return shell.isLampAt(toward);
}

bool isFountain(ref const WorldShell shell, ref const double[3] toward) {
    return shell.isFountainAt(toward);
}

Motion!float downToward(double[3] toward) {
    double[3] up = [-toward[0], -toward[1], -toward[2]];
    double[3] helper = [1, 0, 0];
    if (fabs(toward[0]) > 0.9) {
        helper = [0, 0, 1];
    }
    double along = helper[0] * up[0] + helper[1] * up[1] + helper[2] * up[2];
    double[3] side = [helper[0] - along * up[0], helper[1] - along * up[1], helper[2] - along * up[2]];
    double length = sqrt(side[0] * side[0] + side[1] * side[1] + side[2] * side[2]);
    side = [side[0] / length, side[1] / length, side[2] / length];
    double[3] ahead = [side[1] * up[2] - side[2] * up[1], side[2] * up[0] - side[0] * up[2], side[0] * up[1] - side[1] * up[0]];
    Normal!float[3] axes = [Normal!float(Vec4!float([cast(float) side[0], cast(float) side[1], cast(float) side[2], 0])), Normal!float(Vec4!float([cast(float) up[0], cast(float) up[1], cast(float) up[2], 0])), Normal!float(Vec4!float([cast(float) ahead[0], cast(float) ahead[1], cast(float) ahead[2], 0]))];
    return Motion!float.fromFrame(axes, Point!float.origin());
}


void hollowMarkView(alias isWanted)(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    SplitMix draw = SplitMix(MARK_SEARCH_SALT);
    Maybe!(double[3]) found;
    uint tries = 0;
    while (!found.exists && tries < MOST_MARK_TRIES) {
        double height = 2 * draw.unit() - 1;
        double turn = 2 * PI * draw.unit();
        double across = sqrt(1 - height * height);
        double[3] toward = [across * cos(turn), height, across * sin(turn)];
        if (isWanted(*shell, toward)) {
            found = Maybe!(double[3]).of(toward);
        }
        tries += 1;
    }
    view.check(found.exists, "nothing of the wanted kind in %u directions", MOST_MARK_TRIES);
    static if (__traits(isSame, isWanted, isLamp)) {
        if (found.exists) {
            MazeSpot post = shell.spotOf(found.value[0], found.value[1], found.value[2]);
            double wall = shell.wallShare();
            if (post.within[0] < wall && post.within[1] < wall) {
                found = Maybe!(double[3]).of(shell.directionOf(post.face, [post.cell[0] + wall / 2, post.cell[1] + wall / 2]));
            }
        }
    }
    if (!view.isFailed) {
        double standing = shell.hedgeHeightAt(found.value[0], found.value[1], found.value[2], shell.wallShare());
        double depth = shell.floorAt(found.value[0], found.value[1], found.value[2]) - (standing + MARK_CLEAR_CELLS) * shell.cell;
        Position at = shellPosition(graph, found.value, depth);
        view.mode(MovementMode.noclip);
        view.game.placeAt(at, Length(0));
        static if (__traits(isSame, isWanted, isLamp)) {
            Maybe!Position lamp = walk.ensureNearest(view, view.game.characterState.position, shell.light, MARK_LAMP_RINGS);
            view.check(lamp.exists, "no generated lamp lies within %u hops of the post isLampAt names", MARK_LAMP_RINGS);
            if (lamp.exists) {
                view.game.placeAt(lamp.value, Length(MARK_CLEAR_CELLS * shell.cell));
            }
        }
        view.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES));
        view.live();
        view.wait(HOLLOW_EDGE_LOAD_SECONDS);
    }
}

Position shellPosition(Graph* graph, double[3] toward, double depth) {
    double step = depth / FEATURE_STEPS;
    Motion!float boost = Motion!float.shift(Vec3!float(0, cast(float) -step, 0));
    Position at = Position(graph.idAt(graph.anchorSlot), downToward(toward));
    foreach (taken; 0 .. FEATURE_STEPS) {
        at = graph.ensureNormalized(Position(at.node, (at.local * boost).orthonormalized()));
    }
    return at;
}

enum double TERRACE_STAND_BACK = 4;
enum uint TERRACE_LEAST_GARDEN = 16;
enum double TERRACE_EYE_CELLS = 2;
enum double TERRACE_LOOK_PITCH = 10;

enum double TERRACE_LEAST_RISE = 4;
enum double TERRACE_WALK_SHARE = 4;
enum double TERRACE_PRESS_SECONDS = 0.25;
enum double TERRACE_STALLED_BLOCKS = 0.25;

double blocksAboveFloor(ref Script world) {
    Graph* graph = &world.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    Position at = world.game.characterState.position;
    Motion!double toAnchor = graph.ownView.anchorMotionOf(graph.slotOf(at.node).value);
    Vec4!double point = toAnchor * (at.local.as!double() * Point!double.origin()).v;
    double length = sqrt(point.c[0] * point.c[0] + point.c[1] * point.c[1] + point.c[2] * point.c[2]);
    return (shell.floorAt(point.c[0] / length, point.c[1] / length, point.c[2] / length) - acosh(point.c[3])) / shell.cell;
}

void hollowTerraceClimb(ref Script world) {
    Maybe!Position centre = standByTerrace(world);
    if (centre.exists) {
        Position terraceCentre = centre.value;
        const(WorldShell)* shell = &world.game.world.graph.structures.blueprint.shell;
        double start = blocksAboveFloor(world);
        double distance = (TERRACE_SIDE / 2.0 + TERRACE_STAND_BACK) * shell.cell;
        double walking = 0;
        double highest = start;
        uint grounded = world.isOnGround();
        uint loaded = world.isLoaded();
        float before = world.traveled().value;
        while (walking < TERRACE_WALK_SHARE * distance / world.game.character.walkSpeed.value) {
            world.look(climb.waypointTo(world, terraceCentre).yaw, degrees(0));
            float pressedFrom = world.traveled().value;
            world.press(TERRACE_PRESS_SECONDS, Key.forward);
            if (world.traveled().value - pressedFrom < TERRACE_STALLED_BLOCKS * shell.cell) {
                world.press(TERRACE_PRESS_SECONDS, Key.forward, Key.up);
            }
            walking += TERRACE_PRESS_SECONDS;
            if (world.isOnGround()) {
                highest = higherOf(highest, blocksAboveFloor(world));
            }
        }
        double rose = highest - start;
        world.claim(Topic.structures, "The hollow's Cantor terraces are a devil's staircase a body can climb: walking from the gravel beside one toward its middle, and jumping where a step stalls it, a body climbs onto the top plateau, four or more blocks above where it started.", world.isOnGround() && rose >= TERRACE_LEAST_RISE, Measure.of("blocks above the floor at the start", start), Measure.of("blocks risen", rose), Measure.of("on the ground at the start", grounded), Measure.of("loaded around at the start", loaded), Measure.of("blocks walked", (world.traveled().value - before) / shell.cell));
    }
}

void hollowTerraceView(ref Script view) {
    Maybe!Position centre = standByTerrace(view);
    if (centre.exists) {
        view.look(climb.waypointTo(view, centre.value).yaw, degrees(TERRACE_LOOK_PITCH));
        view.wait(HOLLOW_EDGE_LOAD_SECONDS);
    }
}

enum double CHEST_SEARCH_UP = 0.5;
enum uint CHEST_RINGS = 2;
enum uint CHEST_DRAWS = 3;

void hollowChest(ref Script world) {
    import plugins.game.around : spotAt;
    import plugins.game.storage : chestAt, openChest, stacksIn;
    world.structure("hollow");
    Graph* graph = &world.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    SplitMix draw = SplitMix(FEATURE_SEARCH_SALT);
    Maybe!(double[3]) found;
    uint tries = 0;
    while (!found.exists && tries < MOST_MARK_TRIES) {
        double height = 2 * draw.unit() - 1;
        double turn = 2 * PI * draw.unit();
        double across = sqrt(1 - height * height);
        double[3] toward = [across * cos(turn), height, across * sin(turn)];
        foreach (level; 0 .. TERRACE_SIDE) {
            if (!found.exists && shell.isChestAt(toward, level + CHEST_SEARCH_UP)) {
                found = Maybe!(double[3]).of(toward);
            }
        }
        tries += 1;
    }
    world.check(found.exists, "no garden chest in %u directions", MOST_MARK_TRIES);
    if (!world.isFailed) {
        double[3] toward = found.value;
        world.mode(MovementMode.noclip);
        world.game.placeAt(shellPosition(graph, toward, shell.floorAt(toward[0], toward[1], toward[2]) - MARK_CLEAR_CELLS * shell.cell), Length(0));
        Maybe!Position chest = walk.ensureNearest(world, world.game.characterState.position, shell.chest, CHEST_RINGS);
        world.check(chest.exists, "no generated chest lies within %u hops of where isChestAt names one", CHEST_RINGS);
        if (!world.isFailed) {
            Maybe!BlockSpot spot = spotAt(world.game, chest.value);
            world.check(spot.exists, "the generated chest has no block spot");
            if (!world.isFailed) {
                world.game.machine = spot.value.chunk;
                world.game.machineCell = spot.value.cell;
                openChest(world.game);
                uint held = stacksIn(world.game.chests.ptr[chestAt(world.game, spot.value).value].held);
                world.game.closeScreen();
                openChest(world.game);
                uint again = stacksIn(world.game.chests.ptr[chestAt(world.game, spot.value).value].held);
                world.claim(Topic.structures, "The deepest of the hollow's gardens each keep a chest at their heart: a generated chest there holds what was left in it the first time it is opened, and holds it still when opened again.", held == CHEST_DRAWS && again == held && world.game.chests.length == 1, Measure.of("stacks found", held), Measure.of("stacks on opening again", again));
            }
        }
    }
}

void hollowGardenAbove(Garden wanted)(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    SplitMix draw = SplitMix(FEATURE_SEARCH_SALT);
    Maybe!MazeSpot found;
    GardenSpot garden;
    uint tries = 0;
    while (!found.exists && tries < MOST_FEATURE_TRIES) {
        double height = 2 * draw.unit() - 1;
        double turn = 2 * PI * draw.unit();
        double across = sqrt(1 - height * height);
        MazeSpot spot = shell.spotOf(across * cos(turn), height, across * sin(turn));
        garden = shell.gardenOf(spot);
        if (garden.kind == wanted && garden.size == 1u << LEAST_GARDEN_LEVEL) {
            found = Maybe!MazeSpot.of(spot);
        }
        tries += 1;
    }
    view.check(found.exists, "no smallest garden of the wanted kind in %u tries", MOST_FEATURE_TRIES);
    if (!view.isFailed) {
        double pitch = HEDGE_CELLS / shell.wallShare();
        double[2] centre;
        foreach (along; 0 .. 2) {
            centre[along] = found.value.cell[along] - garden.local[along] + garden.size / 2.0;
        }
        double[3] toward = shell.directionOf(found.value.face, centre);
        double clear = shell.wallHeight(garden.size) + garden.size * pitch / 2;
        view.mode(MovementMode.noclip);
        view.game.placeAt(shellPosition(graph, toward, shell.floorAt(toward[0], toward[1], toward[2]) - clear * shell.cell), Length(0));
        view.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES));
        view.live();
        view.wait(HOLLOW_EDGE_LOAD_SECONDS);
    }
}

Maybe!Position standByTerrace(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    SplitMix draw = SplitMix(FEATURE_SEARCH_SALT);
    Maybe!MazeSpot found;
    GardenSpot garden;
    uint tries = 0;
    while (!found.exists && tries < MOST_FEATURE_TRIES) {
        double height = 2 * draw.unit() - 1;
        double turn = 2 * PI * draw.unit();
        double across = sqrt(1 - height * height);
        MazeSpot spot = shell.spotOf(across * cos(turn), height, across * sin(turn));
        garden = shell.gardenOf(spot);
        if (garden.kind == Garden.terraces && garden.size >= TERRACE_LEAST_GARDEN) {
            found = Maybe!MazeSpot.of(spot);
        }
        tries += 1;
    }
    view.check(found.exists, "no terrace garden in %u tries", MOST_FEATURE_TRIES);
    Maybe!Position made;
    if (!view.isFailed) {
        double pitch = HEDGE_CELLS / shell.wallShare();
        double[2] centre;
        foreach (along; 0 .. 2) {
            centre[along] = found.value.cell[along] - garden.local[along] + garden.size / 2.0;
        }
        double[2] stand = [centre[0], centre[1] + (TERRACE_SIDE / 2.0 + TERRACE_STAND_BACK) / pitch];
        double[3] standToward = shell.directionOf(found.value.face, stand);
        double[3] centreToward = shell.directionOf(found.value.face, centre);
        double standDepth = shell.floorAt(standToward[0], standToward[1], standToward[2]) - CORRIDOR_DROP_CELLS * shell.cell;
        double centreDepth = shell.floorAt(centreToward[0], centreToward[1], centreToward[2]) - TERRACE_EYE_CELLS * shell.cell;
        Position target = shellPosition(graph, centreToward, centreDepth);
        view.mode(MovementMode.noclip);
        view.game.placeAt(shellPosition(graph, standToward, standDepth), Length(0));
        view.mode(MovementMode.walk);
        view.live();
        view.wait(HOLLOW_LANDING_SECONDS);
        made = Maybe!Position.of(target);
    }
    return made;
}

enum uint MOST_FEATURE_TRIES = 4096;
enum ulong FEATURE_SEARCH_SALT = 0x4645_4154;
enum double FEATURE_ABOVE = 2;
enum uint FEATURE_STEPS = 16;
enum double FEATURE_PITCH = 70;

void hollowFeatureView(Garden wanted)(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    SplitMix draw = SplitMix(FEATURE_SEARCH_SALT);
    Maybe!(double[3]) found;
    uint tries = 0;
    while (!found.exists && tries < MOST_FEATURE_TRIES) {
        double height = 2 * draw.unit() - 1;
        double turn = 2 * PI * draw.unit();
        double across = sqrt(1 - height * height);
        MazeSpot spot = shell.spotOf(across * cos(turn), height, across * sin(turn));
        GardenSpot garden = shell.gardenOf(spot);
        if (garden.kind == wanted) {
            double[2] centre;
            foreach (along; 0 .. 2) {
                centre[along] = spot.cell[along] - garden.local[along] + garden.size / 2.0;
            }
            found = Maybe!(double[3]).of(shell.directionOf(spot.face, centre));
        }
        tries += 1;
    }
    view.check(found.exists, "no garden of the wanted kind in %u tries", MOST_FEATURE_TRIES);
    if (!view.isFailed) {
        double depth = shell.radius - FEATURE_ABOVE;
        double step = depth / FEATURE_STEPS;
        Motion!float boost = Motion!float.shift(Vec3!float(cast(float)(step * found.value[0]), cast(float)(step * found.value[1]), cast(float)(step * found.value[2])));
        Position at = Position(graph.idAt(graph.anchorSlot), Motion!float.identity());
        foreach (taken; 0 .. FEATURE_STEPS) {
            at = graph.ensureNormalized(Position(at.node, (at.local * boost).orthonormalized()));
        }
        view.mode(MovementMode.noclip);
        view.game.placeAt(at, Length(0));
        view.look(degrees(0), degrees(FEATURE_PITCH));
        view.live();
        view.wait(HOLLOW_EDGE_LOAD_SECONDS);
    }
}

enum double CORRIDOR_DROP_CELLS = 3;
enum double CORRIDOR_WALK_SECONDS = 2;
enum double CORRIDOR_HEAD_CELLS = 4;
enum double CORRIDOR_LEAST_WALK = 0.1;

double coshApart(Vec4!double a, Vec4!double b) {
    double first = sqrt(a.c[0] * a.c[0] + a.c[1] * a.c[1] + a.c[2] * a.c[2]);
    double second = sqrt(b.c[0] * b.c[0] + b.c[1] * b.c[1] + b.c[2] * b.c[2]);
    double turn = (a.c[0] * b.c[0] + a.c[1] * b.c[1] + a.c[2] * b.c[2]) / (first * second);
    double near = acosh(a.c[3]);
    double far = acosh(b.c[3]);
    return cosh(near) * cosh(far) - sinh(near) * sinh(far) * turn;
}

Position walkedOut(Graph* graph, double[3] toward, double depth) {
    double step = depth / FEATURE_STEPS;
    Motion!float boost = Motion!float.shift(Vec3!float(cast(float)(step * toward[0]), cast(float)(step * toward[1]), cast(float)(step * toward[2])));
    Position at = Position(graph.idAt(graph.anchorSlot), Motion!float.identity());
    foreach (taken; 0 .. FEATURE_STEPS) {
        at = graph.ensureNormalized(Position(at.node, (at.local * boost).orthonormalized()));
    }
    return at;
}

struct Corridor {
    double[3] middle;
    double[3] onward;
}

Maybe!Corridor openCorridorOf(ref const WorldShell shell) {
    SplitMix draw = SplitMix(FEATURE_SEARCH_SALT);
    Maybe!Corridor found;
    uint tries = 0;
    while (!found.exists && tries < MOST_FEATURE_TRIES) {
        double height = 2 * draw.unit() - 1;
        double turn = 2 * PI * draw.unit();
        double across = sqrt(1 - height * height);
        MazeSpot spot = shell.spotOf(across * cos(turn), height, across * sin(turn));
        double[3] middle = shell.directionOf(spot.face, [spot.cell[0] + 0.5, spot.cell[1] + 0.5]);
        uint side = 1u << shell.mazeLevels;
        if (shell.hedgeHeightAt(middle[0], middle[1], middle[2], shell.wallShare()) == 0 && shell.gardenOf(spot).kind == Garden.none && spot.cell[0] + 2 < side && !shell.isWallAt(spot.face, 0, spot.cell[0] + 1, spot.cell[1])) {
            found = Maybe!Corridor.of(Corridor(middle, shell.directionOf(spot.face, [spot.cell[0] + 1.5, spot.cell[1] + 0.5])));
        }
        tries += 1;
    }
    return found;
}

void standInCorridor(ref Script view, ref const Corridor corridor) {
    Graph* graph = &view.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    double ground = shell.floorAt(corridor.middle[0], corridor.middle[1], corridor.middle[2]);
    view.mode(MovementMode.noclip);
    view.game.placeAt(walkedOut(graph, corridor.middle, ground - CORRIDOR_DROP_CELLS * shell.cell), Length(0));
    view.mode(MovementMode.walk);
    view.live();
    view.wait(HOLLOW_LANDING_SECONDS);
}

void hollowCorridorView(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    Maybe!Corridor corridor = openCorridorOf(*shell);
    view.check(corridor.exists, "no open corridor cell in %u tries", MOST_FEATURE_TRIES);
    if (!view.isFailed) {
        Corridor chosen = corridor.value;
        double[3] toward = chosen.middle;
        double[3] onward = chosen.onward;
        standInCorridor(view, chosen);
        Position start = view.game.world.cameraPosition;
        Vec4!double from = graph.ownView.anchorMotionOf(graph.slotOf(start.node).value) * start.local.as!double() * Vec4!double.origin();
        double onwardGround = shell.floorAt(onward[0], onward[1], onward[2]);
        view.look(climb.waypointTo(view, walkedOut(graph, onward, onwardGround - CORRIDOR_DROP_CELLS * shell.cell)).yaw, degrees(0));
        view.press(CORRIDOR_WALK_SECONDS, Key.forward);
        view.step();
        Position reached = view.game.world.cameraPosition;
        Vec4!double to = graph.ownView.anchorMotionOf(graph.slotOf(reached.node).value) * reached.local.as!double() * Vec4!double.origin();
        double walked = acosh(higherOf(coshApart(from, to), 1.0));
        view.check(walked > CORRIDOR_LEAST_WALK, "the body walked %.3f along the corridor", walked);
        double apart = acosh((graph.ownView.anchorMotionOf(graph.slotOf(view.game.characterState.position.node).value) * view.game.characterState.position.local.as!double() * Vec4!double.origin()).c[3]);
        double floorHere = shell.floorAt(toward[0], toward[1], toward[2]);
        view.check(apart < floorHere + shell.thickness && apart > floorHere - (shell.tallestHedge() + CORRIDOR_HEAD_CELLS) * shell.cell, "the body is %.2f out, not on the maze floor near %.2f", apart, floorHere);
    }
}

enum float HOLLOW_MAZE_OUT = 9.9f;
enum double HOLLOW_LANDING_SECONDS = 3;

void hollowMazeView(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    view.mode(MovementMode.noclip);
    view.game.placeAt(Position(graph.idAt(graph.anchorSlot), Motion!float.identity()), Length(0));
    noclip(view, HOLLOW_MAZE_OUT, Key.down);
    view.mode(MovementMode.walk);
    view.live();
    view.wait(HOLLOW_LANDING_SECONDS);
    view.look(degrees(0), degrees(0));
    view.step();
}

void lookingHere(double pitch)(ref Script view) {
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void benchPlaced(ref Script view) {
    view.plane(degrees(0));
    view.step();
    view.game.inventory.slots[FIRST_PACK_SLOT] = Stack.ofLiving(named("base:flower"), 3, Lineage([0x1234_5678_9ABC_DEF0, 0x0FED_CBA9_8765_4321, 0x1357_9BDF_2468_ACE0, 0xA5A5_5A5A_F0F0_0F0F]), VIEW_BRED);
    view.game.inventory.slots[FIRST_PACK_SLOT + 1] = Stack.ofLiving(named("base:fern"), 2, Lineage([0x1111_2222_3333_4444, 0x5555_6666_7777_8888, 0x9999_AAAA_BBBB_CCCC, 0xDDDD_EEEE_FFFF_0000]), VIEW_BRED);
    view.material(7);
    view.look(degrees(0), degrees(30));
    view.placeBlock();
}

void benchView(ref Script view) {
    benchPlaced(view);
    view.interact();
    view.step();
}

void benchAimed(ref Script view) {
    benchPlaced(view);
    view.step();
}

void plantScan(ref Script view) {
    view.plane(degrees(0));
    view.step();
    view.game.inventory.slots[0] = Stack(named("base:flower"), 1);
    view.material(1);
    view.look(degrees(0), degrees(30));
    view.placeBlock();
    view.step();
}

void inventoryView(ref Script view) {
    view.plane(degrees(0));
    view.look(degrees(0), degrees(30));
    view.step();
    view.breakBlock();
    view.open(Screen.inventory);
    view.step();
}

void starterView(ref Script view) {
    view.game.inventory = Inventory.init;
    lookingHere!(10)(view);
}

void screen(Screen shown)(ref Script view) {
    view.open(shown);
    lookingHere!(10)(view);
}

void bodyView(ReceptorsShown receptors)(ref Script view) {
    pharma(view.game).receptorsShown = receptors;
    view.game.openAdded(bodyScreen);
    lookingHere!(10)(view);
}

void collectorView(ref Script view) {
    view.plane(degrees(0));
    view.step();
    view.material(8);
    view.look(degrees(0), degrees(30));
    view.placeBlock();
    view.wait(COLLECTOR_WAIT_SECONDS);
    view.interact();
    view.step();
}

void recipeTipView(ref Script view) {
    view.game.inventory = Inventory.init;
    view.game.inventory.gain(Stack(named("base:oak-wood"), 6));
    view.game.inventory.gain(Stack(named("base:sand"), 5));
    view.open(Screen.inventory);
    view.hover(UiKind.craft, recipeNamed("game:make-workbench"));
    lookingHere!(10)(view);
}

void signalsView(ref Script view) {
    view.plane(degrees(0));
    view.step();
    view.game.inventory.slots[STATION_SLOT] = Stack(named("game:logic-block"), 1);
    view.material(STATION_SLOT + 1);
    view.look(degrees(0), degrees(30));
    view.placeBlock();
    view.step();
    view.interact();
    view.step();
}

void craftingView(ref Script view) {
    view.game.inventory = Inventory.init;
    view.game.inventory.gain(Stack(named("base:oak-wood"), 6));
    view.game.inventory.gain(Stack(named("base:sand"), 5));
    view.game.inventory.gain(Stack(named("base:iron-ore"), 2));
    view.game.craft(1);
    view.open(Screen.inventory);
    lookingHere!(10)(view);
}

void stationPlaced(string station)(ref Script view) {
    view.plane(degrees(0));
    view.step();
    view.game.inventory.slots[STATION_SLOT] = Stack(named(station), 1);
    view.material(STATION_SLOT + 1);
    view.look(degrees(0), degrees(30));
    view.placeBlock();
    view.interact();
}

void workbenchView(ref Script view) {
    view.game.inventory = Inventory.init;
    view.game.inventory.gain(Stack(named("base:oak-wood"), 3));
    view.game.inventory.gain(Stack(named("base:granite"), 9));
    stationPlaced!("game:workbench")(view);
    view.game.craft(3);
    view.step();
}

void keepCompounds(ref Script view) {
    foreach (index, ref dose; starterDoses.slice()) {
        view.game.keepCompound(dose.molecule, extractOf("pharmacology:press-dose") * (index + 1), index);
    }
    view.game.apply(acting(&chooseCompound, 1), Click.primary);
}

void labView(ref Script view) {
    view.game.inventory.gain(Stack(named("pharmacology:assay-kit"), 1));
    view.game.inventory.gain(Stack(named("pharmacology:oxidizer"), 2));
    view.game.inventory.gain(Stack(named("base:sulfur"), 3));
    stationPlaced!("pharmacology:lab")(view);
    keepCompounds(view);
    view.step();
}

void pressView(ref Script view) {
    view.game.inventory.gain(Stack(named("pharmacology:assay-kit"), 1));
    view.game.inventory.slots[FIRST_PACK_SLOT] = Stack.ofLiving(named("base:oak-leaves"), 4, Lineage([0x0123_4567_89AB_CDEF, 0x7654_3210_FEDC_BA98, 0x1357_9BDF_2468_ACE0, 0x0F0F_F0F0_5A5A_A5A5]), VIEW_BRED);
    stationPlaced!("pharmacology:press")(view);
    keepCompounds(view);
    view.step();
}

void catalogView(ref Script view) {
    view.game.rules = Rules.creative;
    screen!(Screen.catalog)(view);
}

Maybe!Position firstOf(ref Script view, Material wanted) {
    const(Graph)* graph = &view.game.world.graph;
    ubyte dimension = graph.layout.dimension;
    foreach (slot; 0 .. graph.slotCount) {
        foreach (corner; 0 .. CORNER_COUNT) {
            ChunkSlot chunk = ChunkSlot(slot, cast(Corner) corner);
            if (graph.chunks.at(chunk).state == ChunkState.populated) {
                foreach (cell; 0 .. dimension * dimension * dimension) {
                    if (graph.chunks.at(chunk).voxels.at(cell) == wanted) {
                        Vec3!float cube = graph.layout.cellCenter(Vec3!int(cell % dimension, cell / dimension % dimension, cell / (dimension * dimension)));
                        Point!float inNode = (chunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
                        return Maybe!Position.of(Position(graph.idAt(slot), Motion!float.shiftTo(inNode)));
                    }
                }
            }
        }
    }
    return Maybe!Position.init;
}

Maybe!Position openFloorOf(ref Script view, Material wanted, float lift, float room) {
    const(Graph)* graph = &view.game.world.graph;
    ubyte dimension = graph.layout.dimension;
    Maybe!Position found;
    uint tried = 0;
    foreach (slot; 0 .. graph.slotCount) {
        foreach (corner; 0 .. CORNER_COUNT) {
            ChunkSlot chunk = ChunkSlot(slot, cast(Corner) corner);
            if (!found.exists && tried < MOST_FLOOR_TRIES && graph.chunks.at(chunk).state == ChunkState.populated) {
                foreach (cell; 0 .. dimension * dimension * dimension) {
                    if (!found.exists && tried < MOST_FLOOR_TRIES && graph.chunks.at(chunk).voxels.at(cell) == wanted) {
                        Vec3!float cube = graph.layout.cellCenter(Vec3!int(cell % dimension, cell / dimension % dimension, cell / (dimension * dimension)));
                        Point!float inNode = (chunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
                        Position at = view.game.world.graph.ensureNormalized(Position(graph.idAt(slot), Motion!float.shiftTo(inNode)));
                        view.game.placeAt(at, Length(lift));
                        view.step();
                        tried += 1;
                        if (view.isClearAhead(Length(room))) {
                            found = Maybe!Position.of(at);
                        }
                    }
                }
            }
        }
    }
    return found;
}

void floraView(string wanted)(ref Script view) {
    view.mode(MovementMode.noclip);
    view.wait(SETTLE_SECONDS);
    Maybe!Position found = walk.ensureNearest(view, view.game.characterState.position, materialNamed(wanted), FLORA_RINGS);
    view.check(found.exists, "no %s stands within %u rings of where the world starts", wanted.ptr, FLORA_RINGS);
    if (found.exists) {
        view.game.placeAt(found.value, Length(0));
        noclip(view, FLORA_RISE, Key.up);
        noclip(view, FLORA_BACK, Key.back);
        view.look(degrees(0), degrees(FLORA_PITCH));
    }
    view.wait(SETTLE_SECONDS);
}

void miningView(ref Script view) {
    view.plane(degrees(0));
    view.game.inventory = Inventory.init;
    view.look(degrees(0), degrees(30));
    view.hold(Key.mine);
    view.wait(MINING_WAIT_SECONDS);
}

void dosed(ref Script view) {
    view.dose();
    view.wait(DOSED_SECONDS);
    view.look(degrees(0), degrees(10));
    view.step();
}

void perceiving(string preset, double pitch)(ref Script view) {
    view.perceive(preset);
    lookingHere!(pitch)(view);
}

void rising(string name, float ahead, float rise, double pitch)(ref Script view) {
    view.structure(name);
    view.mode(MovementMode.noclip);
    if (ahead > 0) {
        noclip(view, ahead, Key.forward);
    }
    if (rise > 0) {
        noclip(view, rise, Key.up);
    }
    view.look(degrees(0), degrees(pitch));
    view.step();
}

enum size_t SPAWN_GROUNDS = 4000;

enum Relieved : ubyte {
    high,
    deep,
}

struct FootVertex {
    SiteFrame site;
    float relief = 0;
}

Maybe!FootVertex steepestFoot(ref Script view, Relieved wanted) {
    Graph* graph = &view.game.world.graph;
    Array!uint grounds = walk.groundsAround(view, SPAWN_GROUNDS);
    Maybe!FootVertex best;
    foreach (ground; grounds.slice()) {
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            if (sideAxis(corner, Face.first) < 3) {
                Rise rise = graph.view.ensureRise(ground, corner, ROOT);
                if (rise.kind.exists && !graph.horospheres.isUprightKind(rise.kind.value) && graph.horospheres.kinds.ptr[rise.kind.value].form != HorosphereForm.hanging) {
                    float relief = graph.view.ensureVertexClimate(graph.view.rootedCorner(ground, corner).key.slot, corner).relief;
                    bool further = !best.exists || (wanted == Relieved.high && relief > best.value.relief) || (wanted == Relieved.deep && relief < best.value.relief);
                    if (further) {
                        Maybe!HorosphereId made = graph.view.ensureHorosphereOver(ground, corner, ROOT);
                        if (made.exists) {
                            best = Maybe!FootVertex.of(FootVertex(groundSite(ground, corner, Face.first), relief));
                        }
                    }
                }
            }
        }
    }
    grounds.release();
    return best;
}

void rootFoot(Relieved wanted, float rise, float back, double yaw, double pitch)(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    Maybe!FootVertex found = steepestFoot(view, wanted);
    view.check(found.exists, "no ground with a smoothly blended foot rises near where the default world starts");
    if (found.exists) {
        Graph* graph = &view.game.world.graph;
        Point!float foot = sitePlacement(found.value.site, graph.layout) * Point!float.origin();
        view.mode(MovementMode.noclip);
        float lift = asinhf(sinhf(higherOf(found.value.relief, 0.0f) + rise) / coshf(back));
        view.game.placeAt((*graph).ensureNormalized(Position(graph.idAt(found.value.site.node), Motion!float.shiftTo(foot))), Length(lift));
        view.look(degrees(yaw), degrees(0));
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
        view.step();
    }
}

enum float ALOFT_RISE = 1.2f;
enum double ALOFT_PITCH = 53;

void aloft(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    noclip(view, ALOFT_RISE, Key.up);
    view.look(degrees(0), degrees(ALOFT_PITCH));
    view.step();
}

enum double VALLEY_PITCH = -8;

void valleyFloor(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    Maybe!(walk.Valley) valley = walk.ensureValley(view);
    view.check(valley.exists, "no dry ground vertex lies among the %zu grounds around spawn", walk.VALLEY_GROUNDS);
    if (valley.exists) {
        walk.standInValley(view, valley.value);
        view.look(climb.waypointTo(view, walk.ensureVertex(view.game.world.graph, valley.value.slope)).yaw, degrees(VALLEY_PITCH));
    }
    view.step();
}

enum float UNDER_UP_DROP = 4.5f;
enum double UNDER_UP_PITCH = -89;

void underUp(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    noclip(view, UNDER_UP_DROP, Key.down);
    view.look(degrees(0), degrees(UNDER_UP_PITCH));
    view.step();
}

void sunk(string name, float down, float ahead, double pitch)(ref Script view) {
    view.structure(name);
    view.mode(MovementMode.noclip);
    noclip(view, ahead, Key.forward);
    noclip(view, down, Key.down);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void backedOut(string name, float back, double pitch)(ref Script view) {
    view.structure(name);
    view.mode(MovementMode.noclip);
    noclip(view, back, Key.back);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void atRouteStart(string name, double yaw, double pitch)(ref Script view) {
    view.structure(name);
    view.enterRoute();
    view.wait(SETTLE_SECONDS);
    view.look(degrees(yaw), degrees(pitch));
    view.step();
}

void towardWaypoint(string name, size_t number, double pitch)(ref Script view) {
    view.structure(name);
    view.enterRoute();
    view.wait(SETTLE_SECONDS);
    view.look(view.needWaypoint(number).yaw, degrees(pitch));
    view.step();
}

void followRoute(ref Script view, Maybe!size_t last) {
    view.enterRoute();
    view.wait(SETTLE_SECONDS);
    climb.follow(view, last);
    view.wait(SETTLE_SECONDS);
}

void routeEnd(string name, Maybe!size_t last, double pitch)(ref Script view) {
    view.structure(name);
    followRoute(view, last);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void alongRoute(string name, size_t last, double pitch)(ref Script view) {
    view.structure(name);
    followRoute(view, Maybe!size_t.of(last));
    view.look(view.needWaypoint(last + 1).yaw, degrees(pitch));
    view.step();
}

void besideAxis(string name, float height, float away, double pitch)(ref Script view) {
    view.structure(name);
    view.mode(MovementMode.noclip);
    view.enterStructure(Length(height));
    noclip(view, away, Key.back);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void libraryWell(ref Script view) {
    view.structure("library");
    view.mode(MovementMode.noclip);
    view.enterStructure(Length(-2.0f));
    view.look(degrees(0), degrees(55));
    view.step();
}

void behindRoute(string name)(ref Script view) {
    view.structure(name);
    view.enterRoute();
    view.mode(MovementMode.noclip);
    noclip(view, 1.2f, Key.back);
    view.look(degrees(0), degrees(-40));
    view.step();
}

void connectorFromAside(string name)(ref Script view) {
    view.structure(name);
    view.enterRoute();
    view.mode(MovementMode.noclip);
    noclip(view, 0.5f, Key.up);
    noclip(view, 1.1f, Key.back);
    view.look(degrees(0), degrees(-15));
    view.step();
}

void connectorFoot(string name, float back, float rise)(ref Script view) {
    view.structure(name);
    view.enterRoute();
    view.mode(MovementMode.noclip);
    noclip(view, rise, Key.up);
    noclip(view, back, Key.back);
    view.look(degrees(0), degrees(0));
    view.step();
}

void stairFromAside(string preset, string rig = "stair hidden plain city one-way")(ref Script view) {
    view.structure(rig);
    view.perceive(preset);
    view.enterRoute();
    view.mode(MovementMode.noclip);
    noclip(view, 0.5f, Key.up);
    noclip(view, 1.1f, Key.back);
    view.look(degrees(0), degrees(-15));
    view.step();
}

void around(double yaw)(ref Script view) {
    view.mode(MovementMode.noclip);
    noclip(view, 0.5f, Key.up);
    view.look(degrees(yaw), degrees(10));
    view.step();
}

void standing(double yaw)(ref Script view) {
    view.look(degrees(yaw), degrees(0));
    view.step();
}

size_t landmarkStop(ref Script view, uint wanted) {
    size_t stop = 1;
    uint found = 0;
    view.enterRoute(stop);
    Maybe!RouteWaypoint next = view.routeWaypoint(stop + 1);
    while (found < wanted && next.exists) {
        if (next.value.horizontal.value > LANDMARK_APART) {
            found += 1;
        }
        stop += 1;
        view.enterRoute(stop);
        next = view.routeWaypoint(stop + 1);
    }
    return stop;
}

void landmarkOf(uint wanted, double pitch = 30)(ref Script view) {
    view.defaultWorld();
    view.mode(MovementMode.noclip);
    landmarkStop(view, wanted);
    noclip(view, 0.9f, Key.up);
    noclip(view, 1.2f, Key.back);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void overview(ref Script view) {
    view.mode(MovementMode.noclip);
    view.look(degrees(0), degrees(-STRAIGHT_DOWN_DEGREES));
    noclip(view, 1.6f, Key.forward);
    view.look(degrees(0), degrees(2 * STRAIGHT_DOWN_DEGREES));
    view.step();
}

void arch(ref Script view) {
    view.structure("crown");
    view.enterRoute();
    climb.follow(view, Maybe!size_t.of(45));
    view.look(view.needWaypoint(50).yaw, degrees(-15));
    view.step();
}

void backroomsDeep(ref Script view) {
    view.structure("stair tower plain backrooms one-way");
    followRoute(view, Maybe!size_t.init);
    view.look(degrees(40), degrees(0));
    view.press(5, Key.forward);
    view.press(1, Key.back);
    view.look(degrees(-60), degrees(0));
    view.step();
}

void backrooms(ref Script view) {
    view.structure("stair tower plain backrooms one-way");
    followRoute(view, Maybe!size_t.init);
    view.press(1.5, Key.forward);
    view.look(degrees(180), degrees(0));
    view.step();
}

void backroomsTop(ref Script view) {
    view.structure("stair tower plain backrooms one-way");
    followRoute(view, Maybe!size_t.init);
    view.mode(MovementMode.noclip);
    noclip(view, 0.7f, Key.up);
    view.look(degrees(120), degrees(0));
    view.step();
}

enum int BIG_TREE_EDGES = 1;
enum float BIG_TREE_BACK = 1.0f;
enum float BIG_TREE_RISE = 0.3f;
enum double BIG_TREE_PITCH = -20;

void bigtree(ref Script view) {
    view.defaultWorld();
    Graph* graph = &view.game.world.graph;
    SiteFrame tree = forwarded(graph.view.turnSite(rootSite(graph.anchorSlot), Turn.right), BIG_TREE_EDGES);
    Point!float foot = sitePlacement(tree, graph.layout) * Point!float.origin();
    view.mode(MovementMode.noclip);
    view.game.placeAt((*graph).ensureNormalized(Position(graph.idAt(tree.node), Motion!float.shiftTo(foot))), Length(0));
    noclip(view, BIG_TREE_BACK, Key.back);
    noclip(view, BIG_TREE_RISE, Key.up);
    view.look(degrees(0), degrees(BIG_TREE_PITCH));
    view.step();
}

void blocks(ref Script view) {
    enum double yawStep = 15;
    enum uint materials = 9;
    view.plane(degrees(0));
    view.step();
    view.look(degrees(0), degrees(20));
    view.look(degrees(-yawStep * (materials - 1) / 2), degrees(0));
    foreach (slot; 1 .. materials + 1) {
        view.material(slot);
        view.placeBlock();
        view.look(degrees(yawStep), degrees(0));
    }
    view.look(degrees(-yawStep * (materials + 1) / 2), degrees(-10));
    view.step();
}

void cityAerial(ref Script view) {
    view.structure("city");
    view.mode(MovementMode.noclip);
    view.look(degrees(0), degrees(-STRAIGHT_DOWN_DEGREES));
    noclip(view, 1.0f, Key.forward);
    view.look(degrees(0), degrees(2 * STRAIGHT_DOWN_DEGREES));
    view.step();
}

void cityBlock(ref Script view) {
    view.structure("city");
    view.mode(MovementMode.noclip);
    view.look(degrees(90), degrees(0));
    noclip(view, 0.3f, Key.back);
    noclip(view, 0.3f, Key.up);
    view.look(degrees(0), degrees(20));
    view.step();
}

void climbTower(ref Script view) {
    view.structure("tower");
    climb.route(view, 2.5f);
    view.takeFailure();
}

void corner(ref Script view) {
    view.plane(degrees(0));
    walk.buildWall(view, 2);
    view.press(0.5, Key.right);
    view.look(degrees(-35), degrees(0));
    view.step();
}

void cubes(ref Script view) {
    view.plane(degrees(0));
    walk.buildWall(view, 3);
    view.press(0.3, Key.back);
    view.wait(SETTLE_SECONDS);
}

void far(ref Script view) {
    view.look(degrees(180), degrees(0));
    view.mode(MovementMode.fly);
    view.press(3, Key.up);
    view.press(10.0f / FLY_SPEED, Key.forward);
    view.look(degrees(0), degrees(60));
    view.step();
}

enum double FLIGHT_PITCH = 60;

void flight(ref Script view) {
    view.live();
    view.look(degrees(180), degrees(0));
    view.mode(MovementMode.fly);
    view.press(3, Key.up);
    view.press(8, Key.forward);
    view.look(degrees(0), degrees(FLIGHT_PITCH));
    view.step();
}

void landscape(ref Script view) {
    view.mode(MovementMode.noclip);
    noclip(view, 2.0f, Key.forward);
    view.look(degrees(0), degrees(-STRAIGHT_DOWN_DEGREES));
    noclip(view, 0.7f, Key.forward);
    view.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES + 25));
    view.step();
}

enum uint RISINGS_GROUND = tagNamed("horospheres:city");

void risings(float back, double pitch)(ref Script view) {
    view.defaultWorld();
    Graph* graph = &view.game.world.graph;
    Maybe!SiteFrame rising = walk.ensureRisingFrom(view, rootSite(graph.anchorSlot), ROOT, KindTag.of(RISINGS_GROUND));
    view.check(rising.exists, "no city rises among the ground vertices searched from spawn");
    if (rising.exists) {
        Point!float foot = sitePlacement(rising.value, graph.layout) * Point!float.origin();
        view.mode(MovementMode.noclip);
        view.game.placeAt((*graph).ensureNormalized(Position(graph.idAt(rising.value.node), Motion!float.shiftTo(foot))), Length(TERRACES_LIFT));
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
    }
    view.step();}

void showcase(float height, double yaw, double pitch)(ref Script view) {
    view.structure("showcase");
    view.mode(MovementMode.noclip);
    view.enterStructure(Length(height));
    view.look(degrees(yaw), degrees(pitch));
    view.step();
}

enum double STREET_YAW = 40;
enum float STREET_RISE = 0.5f;
enum double STREET_PITCH = 5;

void streetFar(ref Script view) {
    view.structure("city");
    view.mode(MovementMode.noclip);
    view.look(degrees(STREET_YAW), degrees(0));
    noclip(view, STREET_RISE, Key.up);
    view.look(degrees(0), degrees(STREET_PITCH));
    view.step();
}

void skyline(ref Script view) {
    view.structure("city");
    view.mode(MovementMode.noclip);
    noclip(view, 0.45f, Key.up);
    view.look(degrees(330), degrees(5));
    view.step();
}

void skyward(ref Script view) {
    view.mode(MovementMode.noclip);
    view.look(degrees(90), degrees(-STRAIGHT_DOWN_DEGREES));
    noclip(view, 2.5f, Key.forward);
    view.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES + 70));
    view.step();
}

void slope(ref Script view) {
    view.plane(degrees(40));
    view.press(3, Key.forward);
    view.look(degrees(60), degrees(0));
    view.step();
}

void tower(ref Script view) {
    view.structure("tower");
    view.mode(MovementMode.noclip);
    view.enterStructure(Length(2));
    noclip(view, 0.75f, Key.forward);
    view.look(degrees(180), degrees(20));
    view.step();
}

void trail(ref Script view) {
    view.structure("trail");
    view.enterRoute();
    view.mode(MovementMode.noclip);
    noclip(view, 0.7f, Key.up);
    view.look(degrees(0), degrees(75));
    view.step();
}

enum double TREES_YAW = 90;

void trees(ref Script view) {
    view.mode(MovementMode.fly);
    view.press(1, Key.up);
    view.look(degrees(TREES_YAW), degrees(0));
    view.press(5, Key.forward);
    view.look(degrees(0), degrees(20));
    view.step();
}

void treetop(ref Script view) {
    view.defaultWorld();
    view.mode(MovementMode.noclip);
    noclip(view, 1.2f, Key.forward);
    view.look(degrees(0), degrees(-75));
    view.step();
}

enum double VAULTS_GALLERY_PITCH = 15;

void vaultsGallery(ref Script view) {
    view.structure("vaults");
    followRoute(view, Maybe!size_t.init);
    view.look(view.needWaypoint(1).yaw, degrees(VAULTS_GALLERY_PITCH));
    view.step();
}

enum double CAVES_LOAD_SECONDS = 4;
enum size_t CAVES_DEEP_STOP = 28;
enum float CAVES_RISE = 0.12f;
enum float CAVES_BACK = 0.45f;
enum float CAVES_RIM_RISE = 0.3f;
enum float CAVES_RIM_BACK = 0.35f;

void cavesRim(ref Script view) {
    view.structure("caves");
    view.enterRoute();
    view.look(view.needWaypoint(2).yaw, degrees(0));
    view.mode(MovementMode.noclip);
    noclip(view, CAVES_RIM_RISE, Key.up);
    noclip(view, CAVES_RIM_BACK, Key.back);
    view.look(degrees(0), degrees(40));
    view.step();
}

void mouthView(string kind, float rise, float back, double pitch)(ref Script view) {
    view.structure("mouth " ~ kind);
    view.enterRoute();
    view.look(view.needWaypoint(2).yaw, degrees(0));
    view.mode(MovementMode.noclip);
    noclip(view, rise, Key.up);
    noclip(view, back, Key.back);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void mouthInside(string kind, size_t stop, double pitch)(ref Script view) {
    view.structure("mouth " ~ kind);
    view.enterRoute(stop);
    view.look(view.needWaypoint(stop + 2).yaw, degrees(pitch));
    view.step();
}

enum double CAVES_PITCH_RESET = 180;
enum float GLOW_DEPTH = 0.1f;
enum float GLOW_ROOM = 0.4f;
enum double GLOW_PITCH = 15;

void cavesGlow(ref Script view) {
    view.structure("caves");
    view.live();
    view.enterRoute(CAVES_DEEP_STOP);
    view.mode(MovementMode.noclip);
    noclip(view, GLOW_DEPTH, Key.down);
    view.wait(CAVES_LOAD_SECONDS);
    view.look(degrees(0), degrees(-CAVES_PITCH_RESET));
    view.look(degrees(0), degrees(CAVES_PITCH_RESET / 2));
    Maybe!Position found = openFloorOf(view, materialNamed("base:cave-grass"), CAVES_RISE, GLOW_ROOM);
    view.check(found.exists, "no cave grass among the first %u found has %.2f of open room in front of it", MOST_FLOOR_TRIES, GLOW_ROOM);
    if (found.exists) {
        view.game.placeAt(found.value, Length(CAVES_RISE));
        view.look(degrees(0), degrees(GLOW_PITCH));
    }
    view.wait(SETTLE_SECONDS);
}

void foundIn(string name, string wanted, float depth, float rise, float back, double pitch)(ref Script view) {
    view.structure(name);
    view.live();
    view.mode(MovementMode.noclip);
    if (depth > 0) {
        noclip(view, depth, Key.down);
    }
    view.wait(CAVES_LOAD_SECONDS);
    Maybe!Position found = firstOf(view, materialNamed(wanted));
    view.check(found.exists, "found no %s among %u loaded nodes of %s", wanted.ptr, view.game.world.graph.slotCount, name.ptr);
    if (found.exists) {
        view.game.placeAt(view.game.world.graph.ensureNormalized(found.value), Length(0));
        noclip(view, rise, Key.up);
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
    }
    view.wait(SETTLE_SECONDS);
}

enum string COURT_TREE = "base:oak-wood";
enum uint MOST_TRUNK_CELLS = 8;
enum float COURT_LIFT = 0.05f;
enum float COURT_BACK = 0.13f;
enum double COURT_PITCH = -35;

Position cellBelow(ref Script view, Position at) {
    Vec3!float up = view.game.world.graph.ensureGravityAt(at).up;
    Motion!float step = Motion!float.shift(up.scaled(-view.game.blockLength().value));
    return view.game.world.graph.ensureNormalized(Position(at.node, (at.local * step).orthonormalized()));
}

bool isTrunkAt(ref Script view, Position at) {
    Maybe!Material held = walk.generatedAt(view, at);
    return held.exists && held.value == materialNamed(COURT_TREE);
}

Position trunkFootOf(ref Script view, Position top) {
    Position at = top;
    uint steps = 0;
    while (steps < MOST_TRUNK_CELLS && isTrunkAt(view, cellBelow(view, at))) {
        at = cellBelow(view, at);
        steps += 1;
    }
    return at;
}

void backroomsCourt(ref Script view) {
    view.structure("backrooms");
    view.live();
    view.mode(MovementMode.noclip);
    view.wait(CAVES_LOAD_SECONDS);
    Maybe!Position found = firstOf(view, materialNamed(COURT_TREE));
    view.check(found.exists, "found no court tree among %u loaded nodes of the backrooms", view.game.world.graph.slotCount);
    if (found.exists) {
        Position trunk = trunkFootOf(view, view.game.world.graph.ensureNormalized(found.value));
        view.game.placeAt(trunk, Length(COURT_LIFT));
        noclip(view, COURT_BACK, Key.back);
        view.mode(MovementMode.walk);
        view.wait(walk.LANDING_SECONDS);
        view.look(climb.waypointTo(view, trunk).yaw, degrees(COURT_PITCH));
    }
    view.wait(SETTLE_SECONDS);
}

void sinkhole(ref Script view) {
    view.defaultWorld();
    Maybe!Position rim = walk.ensureLastFlat(view);
    view.check(rim.exists, "the default world flattened no ground, so it has no sinkhole");
    if (rim.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(rim.value, Length(0));
        noclip(view, CAVES_RIM_RISE, Key.up);
        noclip(view, CAVES_RIM_BACK, Key.back);
        view.look(degrees(0), degrees(40));
    }
    view.step();
}

void atPort(string name, float rise, float back, double pitch)(ref Script view) {
    view.structure(name);
    Maybe!Position port = walk.ensurePort(view);
    view.check(port.exists, "found no port among the vertices nearest the root of %s", name.ptr);
    if (port.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(port.value, Length(0));
        noclip(view, rise, Key.up);
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
    }
    view.step();
}

void inWell(ref Script view, float edges, float aside, double yaw, double pitch) {
    Maybe!Position port = walk.ensurePort(view);
    view.check(port.exists, "found no port among the vertices nearest the world's root");
    if (port.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(port.value, Length(-edges * view.game.world.graph.view.edgeOf()));
        noclip(view, aside, Key.back);
        view.look(degrees(yaw), degrees(pitch));
    }
    view.step();
}

void downWell(string name, float edges, float aside, double yaw, double pitch)(ref Script view) {
    view.structure(name);
    inWell(view, edges, aside, yaw, pitch);
}

void inStack(string name, float edges, string floor, float lift, float back, double pitch)(ref Script view) {
    view.structure(name);
    Maybe!Position port = walk.ensurePort(view);
    view.check(port.exists, "found no port among the vertices nearest the root of %s", name.ptr);
    if (port.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(port.value, Length(-edges * view.game.world.graph.view.edgeOf()));
        Maybe!Position found = walk.nearestAround(view, view.game.characterState.position, materialNamed(floor));
        view.check(found.exists, "no %s lies within %.2f of the well %.2f edges down in %s", floor.ptr, walk.SEARCH_REACH, edges, name.ptr);
        if (found.exists) {
            view.game.placeAt(found.value, Length(lift));
            noclip(view, back, Key.back);
            view.look(degrees(0), degrees(pitch));
        }
    }
    view.step();
}

enum float TANK_BEHIND = 4;
enum float TANK_AHEAD = 40;
enum float TANK_HALF_WIDE = 4;
enum float TANK_TOP = 3;
enum float TANK_BOTTOM = -12;
enum float TANK_SAMPLE = 0.25f;
enum float TANK_REACH = 2.5f;
enum float TANK_MARK_ASIDE = 1.5f;
immutable float[5] TANK_MARKS = [2, 4, 8, 16, 32];
immutable string[2] TANK_MARK_BLOCKS = ["base:marble", "base:red-carpet"];

Position besideCamera(ref Script view, float right, float up, float ahead) {
    float cell = cast(float) cellLengthOf(view.game.world.graph.layout);
    Position camera = view.game.world.cameraPosition;
    Vec3!float shifted = Vec3!float(right * cell, up * cell, 0).plus(CAMERA_FORWARD.scaled(ahead * cell));
    return view.game.world.graph.ensureNormalized(Position(camera.node, (camera.local * Motion!float.shift(shifted)).orthonormalized()));
}

void layAt(ref Script view, Position at, Material material, Cover cover) {
    Maybe!BlockSpot spot = spotAt(view.game, at);
    if (spot.exists) {
        Placement placement = Placement(spot.value.chunk, coordsOfBlock(view.game, spot.value));
        if (cover == Cover.over || view.game.world.isEmptyAt(placement)) {
            view.game.world.setVoxel(placement.chunk, placement.coords, material);
        }
    }
}

void waterTank(float rise, float back, double yaw, double pitch)(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.game.rules = Rules.creative;
    view.game.generateWithin(view.game.characterState.position, Length(TANK_REACH));
    Material water = materialNamed("base:water");
    float ahead = -TANK_BEHIND;
    while (ahead <= TANK_AHEAD) {
        float right = -TANK_HALF_WIDE;
        while (right <= TANK_HALF_WIDE) {
            float up = TANK_TOP;
            while (up >= TANK_BOTTOM) {
                layAt(view, besideCamera(view, right, up, ahead), water, Cover.intoAir);
                up -= TANK_SAMPLE;
            }
            right += TANK_SAMPLE;
        }
        ahead += TANK_SAMPLE;
    }
    foreach (mark; TANK_MARKS) {
        foreach (index, block; TANK_MARK_BLOCKS) {
            float side = TANK_MARK_ASIDE * (2.0f * index - 1);
            layAt(view, besideCamera(view, side, 0, mark), materialNamed(block), Cover.over);
            layAt(view, besideCamera(view, side, -1, mark), materialNamed(block), Cover.over);
        }
    }
    view.mode(MovementMode.noclip);
    float cell = cast(float) cellLengthOf(view.game.world.graph.layout);
    if (rise > 0) {
        noclip(view, rise * cell, Key.up);
    }
    if (back < 0) {
        noclip(view, -back * cell, Key.back);
    }
    view.look(degrees(yaw), degrees(pitch));
    view.wait(SETTLE_SECONDS);
}

Maybe!SiteFrame deepestGround(ref Script view) {
    Graph* graph = &view.game.world.graph;
    Array!uint grounds = walk.groundsAround(view, SPAWN_GROUNDS);
    Maybe!SiteFrame found;
    float lowest = palette.shape.waterLevel;
    foreach (ground; grounds.slice()) {
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            if (sideAxis(corner, Face.first) < 3) {
                SiteFrame site = groundSite(ground, corner, Face.first);
                float relief = walk.reliefAtSite(*graph, site);
                if (relief < lowest) {
                    lowest = relief;
                    found = Maybe!SiteFrame.of(site);
                }
            }
        }
    }
    grounds.release();
    return found;
}

void lakeView(float over, double yaw, double pitch)(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    Maybe!SiteFrame lake = deepestGround(view);
    view.check(lake.exists, "no ground vertex among the %zu grounds around spawn lies under the water level", SPAWN_GROUNDS);
    if (lake.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(view.game.world.graph.ensureVertex(lake.value), Length(palette.shape.waterLevel + over));
        view.look(degrees(yaw), degrees(pitch));
    }
    view.wait(SETTLE_SECONDS);
}

void downWildWell(float edges, float aside, double pitch)(ref Script view) {
    view.defaultWorld();
    inWell(view, edges, aside, 0, pitch);
}

enum float SHIP_BUS_VIEW_X = 4.5f;
enum float SHIP_BUS_VIEW_ALONG = 9;

void shipBusView(ref Script view) {
    view.structure("ship");
    BusRoom room = busRoomOf(view);
    float stand = room.deck + 1;
    view.game.placeAt(walk.columnPosition(view, room.near, SHIP_BUS_VIEW_X, stand, SHIP_BUS_VIEW_ALONG), Length(DOOR_STAND_LIFT));
    view.wait(SETTLE_SECONDS);
    view.look(climb.waypointTo(view, walk.columnPosition(view, room.near, SHIP_BUS_X, room.deck + SHIP_BUS_RISE, SHIP_BUS_VIEW_ALONG)).yaw, degrees(0));
    view.step();
}

enum float SHIP_DOOR_VIEW_BACK = 0.2f;

void shipDoorView(Use use)(ref Script view) {
    view.structure("ship");
    SiteFrame near = shipPath(view, shipArm(view, ShipFoot.scene, 1), SHIP_DOOR_EDGE);
    float y = shipDeckStand(SHIP_DOOR_DECK);
    Position inside = walk.columnPosition(view, near, SHIP_COMPARTMENT_X, y, SHIP_DOOR_ALONG);
    view.game.placeAt(walk.columnPosition(view, near, SHIP_CORRIDOR_X, y, SHIP_DOOR_ALONG), Length(DOOR_STAND_LIFT));
    view.wait(SETTLE_SECONDS);
    pushToward(view, inside);
    final switch (use) {
        case Use.none:
        case Use.chipping:
            break;
        case Use.used:
            view.interact();
            break;
    }
    noclip(view, SHIP_DOOR_VIEW_BACK, Key.back);
    view.look(climb.waypointTo(view, inside).yaw, degrees(0));
    view.step();
}

enum int SHIP_NUMBER_EDGE = 9;
enum float SHIP_NUMBER_CELL = 1.5f;
enum float SHIP_NUMBER_FROM = -1.5f;
enum float SHIP_NUMBER_WALL = -4.5f;

void shipNumber(ref Script view) {
    view.structure("ship");
    Graph* graph = &view.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(view, ShipFoot.scene), Turn.pitchUp);
    SiteFrame near = graph.view.moveToLevel(forwarded(up, SHIP_NUMBER_EDGE), 0);
    view.mode(MovementMode.noclip);
    view.game.placeAt(walk.columnPosition(view, near, SHIP_NUMBER_FROM, 0, SHIP_NUMBER_CELL), Length(0));
    view.wait(SETTLE_SECONDS);
    view.look(climb.waypointTo(view, walk.columnPosition(view, near, SHIP_NUMBER_WALL, 0, SHIP_NUMBER_CELL)).yaw, degrees(0));
    view.step();
}

enum float MOON_VIEW_LIFT = 0.15f;
enum double MOON_VIEW_SECONDS = 5;
enum double MOON_VIEW_PITCH = -15;
enum double MOON_VIEW_AWAY = 2;
enum uint MOON_VIEW_STRIDES = 128;
enum uint MOON_VIEW_TRIES = 4;

void moonView(uint kind)(ref Script view) {
    MoonWalker walker = ontoMoon(view, kind);
    if (!view.isFailed) {
        uint tries = 0;
        while (tries < MOON_VIEW_TRIES && (tries == 0 || !view.isOnGround())) {
            walkMoon(view, walker, MOON_VIEW_AWAY, MOON_VIEW_STRIDES);
            float over = view.game.world.graph.view.ensureHorosphereHeight(walker.moon, walker.at);
            view.game.placeAt(walker.at, Length(MOON_VIEW_LIFT - over));
            view.wait(MOON_VIEW_SECONDS);
            tries += 1;
        }
        view.check(view.isOnGround(), "none of %u places walked to over the moon gave the body somewhere to stand", MOON_VIEW_TRIES);
        view.look(degrees(0), degrees(MOON_VIEW_PITCH));
        view.step();    }
}

void stackingView(ref Script view) {
    Maybe!BlockSpot spot = stackConsoleSpot(view);
    if (!view.isFailed) {
        view.game.machine = spot.value.chunk;
        view.game.machineCell = spot.value.cell;
        chooseReference(view.game, trueReference(plateSeed(spot.value.chunk, spot.value.cell)));
        foreach (_; 0 .. MOST_FRAMES) {
            addExposure(view.game, 0);
        }
        view.game.openAdded(stackScreen);
        view.step();
    }
}

void machineAt(ref Script view, Maybe!Position found, uint screen) {
    view.check(found.exists, "found no block to open");
    if (found.exists) {
        view.game.rules = Rules.creative;
        view.mode(MovementMode.noclip);
        view.game.placeAt(found.value, Length(0));
        view.wait(SETTLE_SECONDS);
        Maybe!BlockSpot spot = spotAt(view.game, found.value);
        view.check(spot.exists, "the block found is in no loaded chunk");
        if (spot.exists) {
            view.game.machine = spot.value.chunk;
            view.game.machineCell = spot.value.cell;
            view.game.openAdded(screen);
            view.step();
        }
    }
}

void airBoardView(ref Script view) {
    MoonWalker walker = ontoMoon(view, SHIP_HEAVY);
    if (!view.isFailed) {
        machineAt(view, walk.ensureNearest(view, walker.at, materialNamed("ship:air-board"), BOARD_SEARCH_RINGS), airBoardScreen);
    }
}

enum float MAST_VIEW_BACK = -11.5f;
enum float MAST_VIEW_ASIDE = -11.5f;
enum float MAST_VIEW_HEIGHT = 20;
enum float MAST_VIEW_AT = 12;
enum double MAST_VIEW_PITCH = 10;

void mastView(ref Script view) {
    view.structure("ship");
    SiteFrame up = otherTrunkUp(view, ShipFoot.scene, SHIP_HEAVY);
    view.game.rules = Rules.creative;
    view.mode(MovementMode.noclip);
    view.game.placeAt(walk.columnPosition(view, up, MAST_VIEW_BACK, MAST_VIEW_ASIDE, MAST_VIEW_HEIGHT), Length(0));
    view.wait(MOON_VIEW_SECONDS);
    view.look(climb.waypointTo(view, walk.columnPosition(view, up, 0, 0, MAST_VIEW_AT)).yaw, degrees(MAST_VIEW_PITCH));
    view.step();}

enum float SIGN_DROP = 0.08f;

void signAtPort(string name, string material, double yaw, float back, double pitch)(ref Script view) {
    view.structure(name);
    Maybe!Position port = walk.ensurePort(view);
    view.check(port.exists, "found no port among the vertices nearest the root of %s", name.ptr);
    if (port.exists) {
        Maybe!Position sign = walk.nearestAround(view, port.value, materialNamed(material));
        view.check(sign.exists, "no %s lies within %.2f of the port of %s", material.ptr, walk.SEARCH_REACH, name.ptr);
        if (sign.exists) {
            view.mode(MovementMode.noclip);
            view.game.placeAt(sign.value, Length(0));
            noclip(view, SIGN_DROP, Key.down);
            view.look(degrees(yaw), degrees(0));
            noclip(view, back, Key.back);
            view.look(degrees(0), degrees(pitch));
        }
    }
    view.step();
}

enum float CATALOG_DROP = 0.45f;
enum uint CATALOG_HOPS = 12;

void catalogDesk(ref Script view) {
    view.structure("library");
    view.mode(MovementMode.noclip);
    noclip(view, CATALOG_DROP, Key.down);
    Maybe!Position found = walk.ensureNearest(view, view.game.characterState.position, materialNamed("pharmacology:catalog"), CATALOG_HOPS);
    view.check(found.exists, "no catalog stands within %u hops of the library's start", CATALOG_HOPS);
    if (found.exists) {
        view.game.inventory.gain(Stack(named("pharmacology:assay-kit"), 1));
        view.game.placeAt(found.value, Length(0.06f));
        view.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES));
        view.interact();
        view.step();
    }
}

enum size_t SHAFT_TOP_STOP = 4;
enum float SHAFT_TOP_BELOW_EDGES = 0.5f;
enum float SHAFT_TOP_LIFT = 0.12f;
enum float SHAFT_TOP_BACK = 0.1f;
enum double SHAFT_TOP_PITCH = -60;

void routeShaftTop(ref Script view) {
    view.defaultWorld();
    Graph* graph = &view.game.world.graph;
    float edge = graph.view.edgeOf();
    size_t under = 0;
    Maybe!Position at;
    Maybe!Position next;
    foreach (stop; graph.structures.blueprint.route.slice()) {
        Position here = walk.columnPosition(view, stop.site, stop.spot.x, stop.spot.y, stop.spot.z);
        if (graph.view.ensurePlaneHeight(ROOT, here) < -SHAFT_TOP_BELOW_EDGES * edge) {
            if (under == SHAFT_TOP_STOP) {
                at = Maybe!Position.of(here);
            } else if (under == SHAFT_TOP_STOP + 1) {
                next = Maybe!Position.of(here);
            }
            under += 1;
        }
    }
    view.check(next.exists, "the default world laid %zu route stops under the ground, too few to reach the shaft on its route down", under);
    if (!view.isFailed) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(at.value, Length(SHAFT_TOP_LIFT));
        RouteWaypoint toward = climb.waypointTo(view, next.value);
        view.look(toward.yaw, degrees(0));
        noclip(view, SHAFT_TOP_BACK, Key.back);
        view.look(degrees(0), degrees(SHAFT_TOP_PITCH));
    }
    view.step();
}

enum float VOID_DEPTH = 6.5f;
enum double VOID_PITCH = -20;

void voidBelow(ref Script view) {
    view.defaultWorld();
    view.mode(MovementMode.noclip);
    noclip(view, VOID_DEPTH, Key.down);
    view.look(degrees(0), degrees(VOID_PITCH));
    view.step();
}

enum double UNDER_SPAWN_YAW = 90;
enum float UNDER_ROOM = 0.2f;

void underCave(float depth)(ref Script view) {
    view.defaultWorld();
    view.live();
    view.mode(MovementMode.noclip);
    noclip(view, depth, Key.down);
    view.wait(CAVES_LOAD_SECONDS);
    view.look(degrees(0), degrees(-CAVES_PITCH_RESET));
    view.look(degrees(0), degrees(CAVES_PITCH_RESET / 2));
    Maybe!Position found = openFloorOf(view, materialNamed("base:cave-grass"), CAVES_RISE, UNDER_ROOM);
    view.check(found.exists, "no cave grass among the first %u found %.1f under spawn has %.2f of open room in front of it", MOST_FLOOR_TRIES, depth, UNDER_ROOM);
    if (found.exists) {
        view.game.placeAt(found.value, Length(CAVES_RISE));
    }
    view.wait(SETTLE_SECONDS);
}

enum string DARK_LAMP_BLOCK = "base:light-panel";
enum double DARK_LAMP_PITCH = 40;

void lampDark(ref Script view) {
    underCave!(2.5f)(view);
    view.look(degrees(0), degrees(DARK_LAMP_PITCH));
    view.game.inventory.slots[0] = Stack(named(DARK_LAMP_BLOCK), 1);
    view.material(1);
    view.step();
    view.placeBlock();
    view.step();
    view.look(degrees(0), degrees(-DARK_LAMP_PITCH / 2));
    view.step();
}

void underSpawn(float depth, float back = 0)(ref Script view) {
    view.defaultWorld();
    view.mode(MovementMode.noclip);
    noclip(view, depth, Key.down);
    view.look(degrees(UNDER_SPAWN_YAW), degrees(0));
    if (back > 0) {
        noclip(view, back, Key.back);
    }
    view.step();
}

enum float ISLAND_FALL_DEPTH = 6.6f;

enum float ISLAND_LIFT = 0.3f;
enum float ISLAND_BACK = 0.6f;
enum double ISLAND_PITCH = 30;

void islandFound(ref Script view) {
    view.defaultWorld();
    view.mode(MovementMode.noclip);
    noclip(view, ISLAND_FALL_DEPTH, Key.down);
    view.game.generateWithin(view.game.characterState.position, Length(CAVES_FOUND_REACH));
    Maybe!Position turf = openFloorOf(view, materialNamed("base:grass"), ISLAND_LIFT, ISLAND_BACK);
    view.check(turf.exists, "no island turf with open room in front among %u loaded nodes %.1f under spawn", view.game.world.graph.slotCount, ISLAND_FALL_DEPTH);
    if (turf.exists) {
        view.game.placeAt(turf.value, Length(ISLAND_LIFT));
        view.look(degrees(0), degrees(ISLAND_PITCH));
    }
    view.wait(SETTLE_SECONDS);}

void descendBelowUnderside(ref Script view, float edges) {
    Graph* graph = &view.game.world.graph;
    Position here = view.game.characterState.position;
    float edge = graph.view.edgeOf();
    float depth = graph.view.ensureUndersideAt(ROOT, here) + edges * edge;
    noclip(view, graph.view.ensurePlaneHeight(ROOT, here) + depth, Key.down);
}

enum float STARS_EDGES = 6.0f;
enum double STARS_PITCH = 25;

void starField(ref Script view) {
    view.defaultWorld();
    view.mode(MovementMode.noclip);
    descendBelowUnderside(view, STARS_EDGES);
    view.look(degrees(0), degrees(STARS_PITCH));
    view.step();}

enum size_t VIEW_BOULDERS = 12;
enum float BOULDER_VIEW_REACHES = 2.2f;
enum float LEAST_BOULDER_VIEW = 0.3f;

Maybe!Position largestBoulder(ref Script view, size_t among, ref float reach) {
    Graph* graph = &view.game.world.graph;
    Array!FoundBoulder found;
    searchBoulders(view, among, found);
    Maybe!Position centre;
    size_t most = 0;
    foreach (ref boulder; found.slice()) {
        if (boulder.shape.cells > most) {
            most = boulder.shape.cells;
            reach = cast(float) boulder.shape.reach;
            Point!float middle = sitePlacement(boulder.vertex, graph.layout) * Point!float(boulder.centre.as!float());
            centre = Maybe!Position.of((*graph).ensureNormalized(Position(graph.idAt(boulder.vertex.node), Motion!float.shiftTo(middle))));
        }
    }
    found.release();
    return centre;
}

void faceToward(ref Script view, Position target) {
    RouteWaypoint toward = climb.waypointTo(view, target);
    view.look(toward.yaw, degrees(atan2f(-toward.rise.value, toward.horizontal.value) * 180 / PI));
}

enum string BOULDER_LAMP = "base:light-panel";
immutable double[3] BOULDER_LAMP_YAWS = [30, 150, 270];
enum double BOULDER_LAMP_RISE = -35;
enum float BOULDER_LAMP_OUT = 0.12f;

void lightBoulder(ref Script view, Position centre, float reach) {
    view.game.inventory.slots[0] = Stack(named(BOULDER_LAMP), cast(uint) BOULDER_LAMP_YAWS.length);
    view.material(1);
    foreach (yaw; BOULDER_LAMP_YAWS) {
        view.game.placeAt(centre, Length(0));
        view.look(degrees(yaw), degrees(BOULDER_LAMP_RISE));
        noclip(view, reach + BOULDER_LAMP_OUT, Key.back);
        view.look(degrees(0), degrees(-BOULDER_LAMP_RISE));
        faceToward(view, centre);
        view.step();
        view.placeBlock();
        view.step();
    }
}

enum uint GROWTH_RINGS = 4;

void voidGrowth(string material, double yaw, double rise, float back)(ref Script view) {
    view.defaultWorld();
    Graph* graph = &view.game.world.graph;
    Maybe!SiteFrame seed = seedUnderSpawn(*graph);
    view.check(seed.exists, "no vertex under a ground vertex near spawn lies in the open void");
    if (seed.exists) {
        Maybe!Position found = walk.ensureNearest(view, (*graph).ensureVertex(seed.value), materialNamed(material), GROWTH_RINGS);
        view.check(found.exists, "no %s grows within %u hops of the open void under spawn", material.ptr, GROWTH_RINGS);
        if (found.exists) {
            view.mode(MovementMode.noclip);
            view.game.placeAt(found.value, Length(0));
            view.look(degrees(yaw), degrees(rise));
            noclip(view, back, Key.back);
            view.look(degrees(0), degrees(-rise));
            faceToward(view, found.value);
        }
    }
    view.step();}

void voidRock(double yaw, double rise, float away = 0)(ref Script view) {
    view.defaultWorld();
    float reach = 0;
    Maybe!Position centre = largestBoulder(view, VIEW_BOULDERS, reach);
    view.check(centre.exists, "no boulder among the vertices nearest the open void under spawn holds one of the %zu wanted", VIEW_BOULDERS);
    if (centre.exists) {
        view.mode(MovementMode.noclip);
        lightBoulder(view, centre.value, reach);
        view.game.placeAt(centre.value, Length(0));
        view.look(degrees(yaw), degrees(rise));
        noclip(view, higherOf(BOULDER_VIEW_REACHES * reach, higherOf(LEAST_BOULDER_VIEW, away)), Key.back);
        view.look(degrees(0), degrees(-rise));
        faceToward(view, centre.value);
    }
    view.step();}

enum float MAZE_STAND = 0.12f;
enum double MAZE_PITCH = -12;
enum float MAZE_OVER = 0.5f;
enum double MAZE_OVER_PITCH = 70;

void mazeWalk(ref Script view) {
    view.defaultWorld();
    Maybe!HorosphereId maze = walk.ensureMaze(view);
    if (maze.exists) {
        Maybe!Position found = walk.ensureMazeDeck(view, maze.value);
        view.check(found.exists, "no walkway runs along an edge from the maze's foot");
        if (found.exists) {
            view.mode(MovementMode.noclip);
            view.game.placeAt(found.value, Length(MAZE_STAND));
            view.mode(MovementMode.walk);
            view.wait(walk.LANDING_SECONDS);
            float height = view.game.world.graph.view.ensurePlaneHeight(maze.value, view.game.characterState.position);
            view.check(view.isOnGround() && height > 0 && height < MAZE_STAND, "the body set down on a walkway of the maze is %.3f over the maze's plane, %s", height, textFor(view.isOnGround(), "standing", "not standing"));
            view.look(degrees(0), degrees(MAZE_PITCH));
        }
    }
    view.step();}

void mazeFrom(float x, float y, float z, float toX, float toZ, double pitch)(ref Script view) {
    view.defaultWorld();
    Maybe!HorosphereId maze = walk.ensureMaze(view);
    if (maze.exists) {
        Graph* graph = &view.game.world.graph;
        SiteFrame foot = graph.horospheres.horosphere(maze.value).foot;
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.ensureOnMaze(*graph, foot, ColumnSpot(x, y, z)), Length(0));
        view.look(climb.waypointTo(view, walk.ensureOnMaze(*graph, foot, ColumnSpot(toX, 0, toZ))).yaw, degrees(pitch));
    }
    view.step();}

void mazeAbove(ref Script view) {
    view.defaultWorld();
    Maybe!HorosphereId maze = walk.ensureMaze(view);
    if (maze.exists) {
        Graph* graph = &view.game.world.graph;
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.ensureOnMaze(*graph, graph.horospheres.horosphere(maze.value).foot, ColumnSpot(3, 0, 3)), Length(MAZE_OVER));
        view.look(degrees(0), degrees(MAZE_OVER_PITCH));
    }
    view.step();}

enum float COPY_ROOM_VIEW_X = 7.5f;
enum float COPY_ROOM_VIEW_Y = -2.5f;
enum float COPY_ROOM_VIEW_Z = 3.5f;
enum float MOUTH_VIEW_X = 9.5f;
enum float MOUTH_VIEW_Y = 1.5f;
enum float MOUTH_VIEW_Z = 3;
enum double AREA_TOAST_SECONDS = 1.5;

void areaToast(ref Script view) {
    view.defaultWorld();
    Maybe!CopyWell well = ensureCopyWell(view);
    Maybe!int depth;
    if (!view.isFailed) {
        depth = copyRoomUnder(view, well.value.up);
        view.check(depth.exists, "no collating desk stands under the library's well");
    }
    if (!view.isFailed) {
        Graph* graph = &view.game.world.graph;
        SiteFrame room = graph.view.moveToLevel(forwarded(well.value.up, -depth.value), 0);
        view.mode(MovementMode.walk);
        view.game.placeAt(walk.columnPosition(view, room, COPY_ROOM_VIEW_X, COPY_ROOM_VIEW_Y, 1), view.game.bodyExtent() + view.game.character.skin);
        view.wait(AREA_TOAST_SECONDS);
        RouteWaypoint toward = climb.waypointTo(view, walk.columnPosition(view, room, 0, 0, COPY_ROOM_VIEW_Z));
        view.look(toward.yaw, degrees(0));
        view.step();    }
}

void viewColumn(ref Script view, SiteFrame segment, float x, float y, float z, float toX, float toY, float toZ) {
    view.game.rules = Rules.creative;
    view.mode(MovementMode.noclip);
    view.game.placeAt(walk.columnPosition(view, segment, x, y, z), Length(0));
    view.wait(SETTLE_SECONDS);
    RouteWaypoint toward = climb.waypointTo(view, walk.columnPosition(view, segment, toX, toY, toZ));
    view.look(toward.yaw, degrees(0));
    view.step();}

enum TrunkSight : ubyte {
    mouth,
    landing,
    crust,
}

enum float MOUTH_SEEN_X = 14;
enum float MOUTH_SEEN_Y = 8;
enum float MOUTH_SEEN_OVER = 10;
enum double MOUTH_SEEN_PITCH = 40;
enum float LANDING_SEEN_X = 10;
enum float LANDING_SEEN_Y = 6;
enum float LANDING_SEEN_Z = 4;
enum float CRUST_SEEN_ACROSS = 9;
enum float CRUST_SEEN_Z = 6;
enum double CRUST_SEEN_PITCH = -45;

void trunkView(TrunkSight sight)(ref Script view) {
    view.defaultWorld();
    Array!Trunk trunks;
    findTrunks(view.game.world.graph, 1, trunks);
    view.check(trunks.length == 1, "no well near spawn reaches the void");
    if (trunks.length == 1) {
        Trunk trunk = trunks.ptr[0];
        Graph* graph = &view.game.world.graph;
        final switch (sight) {
            case TrunkSight.mouth:
                viewColumn(view, trunk.up, MOUTH_SEEN_X, MOUTH_SEEN_Y, trunk.ground + MOUTH_SEEN_OVER, 0, 0, trunk.ground);
                view.look(degrees(0), degrees(MOUTH_SEEN_PITCH));
                break;
            case TrunkSight.landing:
                SiteFrame level = graph.view.moveToLevel(forwarded(trunk.up, -(trunk.top + 1)), 0);
                viewColumn(view, level, LANDING_SEEN_X, LANDING_SEEN_Y, LANDING_SEEN_Z, 0, 0, LANDING_SEEN_Z);
                break;
            case TrunkSight.crust:
                SiteFrame below = graph.view.moveToLevel(forwarded(trunk.up, -(trunk.top + 2)), 0);
                viewColumn(view, below, CRUST_SEEN_ACROSS, CRUST_SEEN_ACROSS, CRUST_SEEN_Z, 0, 0, CRUST_SEEN_Z);
                view.look(degrees(0), degrees(CRUST_SEEN_PITCH));
                break;
        }
        view.step();    }
    trunks.release();
}

void journalEarly(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    earlyJournal(view);
    view.game.openScreen(Screen.journal);
    view.step();
}

void journalLong(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    longJournal(view);
    view.game.openScreen(Screen.journal);
    view.step();
}

void ochreTower(Angle turned)(ref Script view) {
    ochreTowerStair(view);
    view.look(turned, degrees(0));
    view.step();
}

enum float COURT_OVER_BASIN = 2.5f;
enum double COURT_LOOK_DOWN = 25;

void monuCourt(ref Script view) {
    MoonWalker walker = ontoMoon(view, SHIP_HEAVY);
    Maybe!Position basin;
    if (!view.isFailed) {
        walkMoon(view, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        Maybe!Position wall = nearestAtHeight(view, walker, TOWN_SEARCH_EDGES, "base:steel", TOWN_SEARCH_RINGS);
        if (wall.exists) {
            basin = walk.ensureNearest(view, wall.value, materialNamed("base:water"), TOWN_BASIN_RINGS);
        }
    }
    view.check(basin.exists, "no basin of a Monu town found");
    if (!view.isFailed) {
        view.game.rules = Rules.creative;
        view.game.placeAt(liftedOver(view, basin.value, COURT_OVER_BASIN), Length(0));
        view.mode(MovementMode.noclip);
        view.look(degrees(0), degrees(COURT_LOOK_DOWN));
        view.step();
    }
}

enum uint CUT_SOUNDINGS = 600;
enum double CUT_APART = 0.25;
enum uint CUT_STRIDES = 8;
enum float CUT_VIEW_LIFT = 0.3f;
enum double CUT_VIEW_PITCH = 60;

void monuCut(ref Script view) {
    MoonWalker walker = ontoMoon(view, SHIP_HEAVY);
    bool found = false;
    uint sounded = 0;
    if (!view.isFailed) {
        walkMoon(view, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        while (!found && sounded < CUT_SOUNDINGS) {
            walkMoon(view, walker, CUT_APART, CUT_STRIDES);
            found = isLongCut(view, walker);
            sounded += 1;
        }
    }
    view.check(found, "no ravine lies along %u soundings of a Monu", CUT_SOUNDINGS);
    if (found) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(walker.at, Length(CUT_VIEW_LIFT));
        view.look(degrees(0), degrees(CUT_VIEW_PITCH));
    }
    view.step();}

enum float GARDEN_VIEW_X = 4.5f;
enum float GARDEN_VIEW_RISE = 2;
enum float GARDEN_VIEW_FROM = 2;
enum float GARDEN_VIEW_TO = 20;

void shipGardenView(ref Script view) {
    view.structure("ship");
    SiteFrame arm = shipArm(view, ShipFoot.scene, GARDEN_KIND);
    if (!view.isFailed) {
        SiteFrame along = shipPath(view, arm, GARDEN_EDGES[0]);
        float y = GARDEN_SOIL_Y + GARDEN_VIEW_RISE;
        viewColumn(view, along, GARDEN_VIEW_X, y, GARDEN_VIEW_FROM, GARDEN_VIEW_X, y, GARDEN_VIEW_TO);
    }
}

enum float CABIN_VIEW_RISE = 1.5f;
enum float CABIN_VIEW_IN = 0.5f;

void shipCabinOf(uint kind)(ref Script view) {
    view.structure("ship");
    SiteFrame arm = shipArm(view, ShipFoot.scene, kind);
    if (!view.isFailed) {
        SiteFrame along = shipPath(view, arm, SHIP_DOOR_EDGE);
        viewColumn(view, along, SHIP_CORRIDOR_X, SHIP_DOOR_DECK + CABIN_VIEW_RISE, GARDEN_VIEW_FROM + CABIN_VIEW_IN, SHIP_CORRIDOR_X, SHIP_DOOR_DECK + CABIN_VIEW_RISE, GARDEN_VIEW_TO);
    }
}

void copyRoomView(ref Script view) {
    view.defaultWorld();
    Maybe!CopyWell well = ensureCopyWell(view);
    if (!view.isFailed) {
        Maybe!int depth = copyRoomUnder(view, well.value.up);
        view.check(depth.exists, "no copy room lies under the well");
        if (depth.exists) {
            Graph* graph = &view.game.world.graph;
            SiteFrame room = graph.view.moveToLevel(forwarded(well.value.up, -depth.value), 0);
            viewColumn(view, room, COPY_ROOM_VIEW_X, COPY_ROOM_VIEW_Y, COPY_ROOM_VIEW_Z, -4, 0, 2);
            view.look(degrees(0), degrees(12));
            view.step();
        }
    }
}

void copyRoomCopies(ref Script view) {
    view.structure("copyroom");
    view.enterRoute();
    view.wait(SETTLE_SECONDS);
    climb.follow(view, Maybe!size_t.init);
    Maybe!Position desk = walk.nearestAround(view, view.game.characterState.position, materialNamed("game:collating-desk"));
    view.check(desk.exists, "no desk lies where the stair ends");
    if (!view.isFailed) {
        view.look(climb.waypointTo(view, desk.value).yaw, degrees(0));
        view.look(degrees(65), degrees(18));
        view.step();
    }
}

void wellMouth(ref Script view) {
    view.defaultWorld();
    Maybe!CopyWell well = ensureCopyWell(view);
    if (!view.isFailed) {
        SiteFrame mouth = view.game.world.graph.view.moveToLevel(well.value.up, 0);
        viewColumn(view, mouth, MOUTH_VIEW_X, MOUTH_VIEW_Y, MOUTH_VIEW_Z, 6.5f, 6.5f, MOUTH_VIEW_Z);
    }
}

enum int LIBRARY_AWAY_EDGES = 5;
enum int LIBRARY_BELOW_EDGES = 2;
enum float LIBRARY_DROP = 0.5f;
enum float LIBRARY_AWAY_DROP = 3.25f;
enum float LIBRARY_FAR_DROP = 6;
enum float WELL_WALLED = 0.5f;
enum float WELL_SPIRAL_BELOW = 1;
enum float WELL_ABOVE_LANDING = 0.3f;
enum float WELL_BACK = 1.2f;
enum double LIBRARY_VOID_PITCH = 10;
enum double LIBRARY_UP_PITCH = -60;
enum double WELL_BOTTOM_PITCH = -15;

enum uint TERRACES_GROUND = tagNamed("skies:terraces");
enum float TERRACES_LIFT = 0.3f;
enum float TERRACES_BACK = 1.2f;
enum double TERRACES_PITCH = 35;

Maybe!SiteFrame risingOnGrounds(ref Script view, KindTag wanted) {
    Graph* graph = &view.game.world.graph;
    Array!uint grounds = walk.groundsAround(view, SPAWN_GROUNDS);
    Maybe!SiteFrame found;
    size_t index = 0;
    while (!found.exists && index < grounds.length) {
        foreach (at; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) at;
            if (!found.exists && sideAxis(corner, Face.first) < 3) {
                SiteFrame site = groundSite(grounds.ptr[index], corner, Face.first);
                if (graph.view.ensureRisingTag(siteOf(site), ROOT) == wanted) {
                    found = Maybe!SiteFrame.of(site);
                }
            }
        }
        index += 1;
    }
    grounds.release();
    return found;
}

void terracesRising(ref Script view) {
    view.defaultWorld();
    Graph* graph = &view.game.world.graph;
    Maybe!SiteFrame rising = risingOnGrounds(view, KindTag.of(TERRACES_GROUND));
    view.check(rising.exists, "no terraces rise among the grounds searched around spawn");
    if (rising.exists) {
        Point!float foot = sitePlacement(rising.value, graph.layout) * Point!float.origin();
        view.mode(MovementMode.noclip);
        view.game.placeAt((*graph).ensureNormalized(Position(graph.idAt(rising.value.node), Motion!float.shiftTo(foot))), Length(TERRACES_LIFT));
        noclip(view, TERRACES_BACK, Key.back);
        view.look(degrees(0), degrees(TERRACES_PITCH));
    }
    view.step();}

void libraryVoid(float drop, double pitch)(ref Script view) {
    view.defaultWorld();
    Maybe!(walk.RisenGround) library = walk.ensureRisen(view, LIBRARY_GROUND);
    if (library.exists) {
        Graph* graph = &view.game.world.graph;
        SiteFrame away = graph.view.moveToLevel(forwarded(library.value.foot, LIBRARY_AWAY_EDGES), 0);
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.ensureBelowVertex(*graph, away, LIBRARY_BELOW_EDGES), Length(0));
        noclip(view, drop, Key.down);
        view.look(degrees(0), degrees(pitch));
    }
    view.step();}

void wellBottom(ref Script view) {
    view.defaultWorld();
    Maybe!(walk.RisenGround) library = walk.ensureRisen(view, LIBRARY_GROUND);
    if (library.exists) {
        Maybe!SiteFrame well = walk.ensureRisingFrom(view, library.value.foot, library.value.ground, KindTag.of(LIBRARY_WELL));
        view.check(well.exists, "no well sinks among the library's vertices searched from its foot");
        if (well.exists) {
            Graph* graph = &view.game.world.graph;
            SiteFrame up = graph.view.turnSite(well.value, Turn.pitchUp);
            Point!float top = sitePlacement(up, graph.layout) * Point!float.origin();
            float crust = graph.view.ensureUndersideAt(library.value.ground, (*graph).ensureNormalized(Position(graph.idAt(up.node), Motion!float.shiftTo(top)))) / graph.view.edgeOf();
            float cells = edgeCells(graph.layout.dimension) * (ceil(crust + WELL_WALLED) + WELL_SPIRAL_BELOW - WELL_ABOVE_LANDING);
            Point!float spot = sitePlacement(up, graph.layout) * columnPoint(graph.layout, ColumnSpot(0, 0, -cells));
            view.mode(MovementMode.noclip);
            view.game.placeAt((*graph).ensureNormalized(Position(graph.idAt(up.node), Motion!float.shiftTo(spot))), Length(0));
            noclip(view, WELL_BACK, Key.back);
            view.look(degrees(0), degrees(WELL_BOTTOM_PITCH));
        }
    }
    view.step();}

void sidedView(alias matches, float x, float y, float z, float toX, float toY, float toZ, double pitch)(ref Script view) {
    view.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(matches)(view);
    view.check(found.exists, "no such place in the subway lies near the city's start");
    if (found.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(found.value.spot(view, x, y, z), Length(0));
        view.look(climb.waypointTo(view, found.value.spot(view, toX, toY, toZ)).yaw, degrees(pitch));
    }
    view.step();
}

enum float POLE_BACK = 0.5f;
enum int POLE_BELOW = 8;
enum double POLE_PITCH = 0;

void poleStair(ref Script view) {
    view.structure("lattice");
    Maybe!(walk.PoleStair) stair = walk.ensurePoleStair(view);
    view.check(stair.exists, "no pole stair of two edges stands on the lines through the lattice's vertices near its start");
    if (stair.exists) {
        int cells = edgeCells(view.game.world.graph.layout.dimension);
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.columnPosition(view, stair.value.line, 0, 0, (stair.value.edge + 1) * cells - POLE_BELOW), Length(0));
        noclip(view, POLE_BACK, Key.back);
        view.look(degrees(0), degrees(POLE_PITCH));
    }
    view.step();
}

enum float FAR_FLIGHT_AHEAD = 9.6f;
enum double FAR_FLIGHT_PITCH = 5;

void farFlight(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    view.look(degrees(0), degrees(0));
    noclip(view, FAR_FLIGHT_AHEAD, Key.forward);
    view.look(degrees(0), degrees(FAR_FLIGHT_PITCH));
    view.step();}

enum float LAWN_RISE = 0.5f;
enum double LAWN_PITCH = 60;
enum double LAWN_LOAD_SECONDS = 8;

void lawnView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    noclip(view, LAWN_RISE, Key.up);
    view.look(degrees(0), degrees(LAWN_PITCH));
    view.live();
    view.wait(LAWN_LOAD_SECONDS);
}

enum float RIM_RISE = 1.8f;
enum double RIM_PITCH = 62;

void planeRimView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    noclip(view, RIM_RISE, Key.up);
    view.look(degrees(0), degrees(RIM_PITCH));
    view.live();
    view.wait(LAWN_LOAD_SECONDS);
}

enum double GRASS_WALK_SECONDS = 6;

void grassLevel(double pitch)(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.live();
    view.look(degrees(180), degrees(0));
    view.press(GRASS_WALK_SECONDS, Key.forward);
    view.look(degrees(0), degrees(pitch));
    view.wait(LAWN_LOAD_SECONDS);
}

enum float HORIZON_RISE = 1;
enum double HORIZON_PITCH = 3;

void horizonView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.mode(MovementMode.noclip);
    noclip(view, HORIZON_RISE, Key.up);
    view.look(degrees(0), degrees(HORIZON_PITCH));
    view.step();
}

enum float MOON_RIM_RISE_EDGES = 3;

void moonRimView(ref Script view) {
    view.structure("ship");
    MoonWalker monu = ontoMoonUnder(view, otherTrunkUp(view, ShipFoot.scene, SHIP_HEAVY));
    if (!view.isFailed) {
        Position seen = monu.at;
        MoonWalker ochre = ontoMoonUnder(view, otherTrunkUp(view, ShipFoot.scene, SHIP_LIGHT));
        if (!view.isFailed) {
            view.mode(MovementMode.noclip);
            view.game.placeAt(ochre.at, Length(MOON_RIM_RISE_EDGES * view.game.world.graph.view.edgeOf()));
            view.check(view.game.world.graph.slotOf(seen.node).exists, "the spot on the Monu by its trunk was dropped once the body stood over the Ochre");
            if (!view.isFailed) {
                aimAt(view, seen);
            }
        }
    }
    view.step();
}

enum float WINDOW_RISE = 0.6f;
enum double WINDOW_PITCH = -70;
enum double UNDERSIDE_PITCH = -15;

void underWindow(float rise, double pitch)(ref Script view) {
    view.defaultWorld();
    Maybe!Position window = walk.ensureUnderGround(view, walk.Beneath.open);
    view.check(window.exists, "no node %d and a half edges under a ground vertex near spawn is in the open void", walk.BENEATH_EDGES);
    if (window.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(window.value, Length(0));
        noclip(view, rise, Key.up);
        view.look(degrees(0), degrees(pitch));
    }
    view.step();}

enum float PLACE_BACK = 1.5f;

void voidPlace(string kind, Sought sought, double pitch)(ref Script view) {
    view.defaultWorld();
    Graph* graph = &view.game.world.graph;
    Maybe!SiteFrame place = placeOfKind(*graph, kind, sought);
    view.check(place.exists, "no place of the kind '%s' lies among the vertices of the open void nearest spawn", kind.ptr);
    if (place.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt((*graph).ensureVertex(place.value), Length(0));
        view.look(degrees(0), degrees(0));
        noclip(view, PLACE_BACK, Key.back);
        view.look(degrees(0), degrees(pitch));
    }
    view.step();
}

enum string LAMP_BLOCK = "base:light-panel";
enum uint LAMP_RINGS = 4;
enum float LAMP_NEAR = 0.3f;
enum uint AIM_TRIES = 6;
enum double AIM_ASIDE = 8;

Motion!float eyeOf(ref const LocalWorld world) {
    return world.cameraPosition.local * Motion!float.shift(CAMERA_FORWARD.scaled(-world.view.eyeBack.value));
}

Vec4!float seenFromEye(ref const LocalWorld world, Position at) {
    const(Graph)* graph = &world.graph;
    Point!float there = graph.ownView.nodeToNode(graph.slotOf(at.node).value, graph.slotOf(world.cameraPosition.node).value) * at.local * Point!float.origin();
    return (eyeOf(world).inverse() * there).v;
}

Position alongFrom(ref Graph graph, Position lamp, Position toward, float apart) {
    Point!float at = lamp.local * Point!float.origin();
    Point!float other = graph.ownView.nodeToNode(graph.slotOf(toward.node).value, graph.slotOf(lamp.node).value) * toward.local * Point!float.origin();
    float coshApart = at.coshDistance(other);
    Vec4!float tangent = (other.v - at.v * coshApart) * (1 / sqrtf(coshApart * coshApart - 1));
    Point!float placed = (at.v * coshf(apart) + tangent * sinhf(apart)).toPoint();
    return graph.ensureNormalized(Position(lamp.node, Motion!float.shiftTo(placed)));
}

Vec4!double directionFromEye(ref const LocalWorld world, Position at) {
    const(Graph)* graph = &world.graph;
    Motion!double between = graph.ownView.preciseNodeToNode(graph.slotOf(at.node).value, graph.slotOf(world.cameraPosition.node).value);
    Vec4!double there = eyeOf(world).inverse().as!double() * between * at.local.as!double() * Vec4!double.origin();
    double length = sqrt(there.c[0] * there.c[0] + there.c[1] * there.c[1] + there.c[2] * there.c[2]);
    return Vec4!double([there.c[0] / length, there.c[1] / length, there.c[2] / length, 0]);
}

void aimAt(ref Script view, Position at) {
    foreach (_; 0 .. AIM_TRIES) {
        view.step();
        Vec4!double seen = directionFromEye(view.game.world, at);
        float yaw = cast(float) atan2(seen.c[0], -seen.c[2]);
        float pitch = cast(float) atan2(seen.c[1], sqrt(seen.c[0] * seen.c[0] + seen.c[2] * seen.c[2]));
        view.look(Angle(yaw), Angle(-pitch));
    }
}

enum float MARK_VIEW_RISE = 2;

void markStood(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.wait(SETTLE_SECONDS);
    view.game.toggleMark();
    view.step();
}

void markAway(ref Script view) {
    markStood(view);
    if (view.game.marks.length > 0) {
        Position mark = view.game.marks.ptr[0].at;
        view.mode(MovementMode.noclip);
        noclip(view, MARK_VIEW_RISE, Key.up);
        aimAt(view, mark);
        view.look(degrees(0), degrees(-AIM_ASIDE));
    }
    view.step();
}

void lampBack(float back)(ref Script view) {
    view.defaultWorld();
    Maybe!Position window = walk.ensureUnderGround(view, walk.Beneath.open);
    view.check(window.exists, "no node %d and a half edges under a ground vertex near spawn is in the open void", walk.BENEATH_EDGES);
    if (window.exists) {
        Maybe!Position lamp = walk.ensureNearest(view, window.value, materialNamed(LAMP_BLOCK), LAMP_RINGS);
        view.check(lamp.exists, "no %s lies within %u hops of the open void under spawn", LAMP_BLOCK.ptr, LAMP_RINGS);
        if (lamp.exists) {
            view.mode(MovementMode.noclip);
            view.game.placeAt(alongFrom(view.game.world.graph, lamp.value, window.value, LAMP_NEAR + back), Length(0));
            aimAt(view, lamp.value);
            view.look(degrees(AIM_ASIDE), degrees(0));
            view.aimed = lamp;
        }
    }
    view.step();}

void cavesAlong(size_t stop, size_t toward, double pitch)(ref Script view) {
    view.structure("caves");
    view.enterRoute(stop);
    view.wait(SETTLE_SECONDS);
    view.look(view.needWaypoint(toward).yaw, degrees(pitch));
    view.step();
}

enum float CAVES_FOUND_REACH = 2.8f;

void cavesFound(string wanted, float depth, double pitch, Key shift = Key.up, float shifted = CAVES_RISE, float back = CAVES_BACK)(ref Script view) {
    view.structure("caves");
    view.enterRoute(CAVES_DEEP_STOP);
    view.mode(MovementMode.noclip);
    noclip(view, depth, Key.down);
    view.game.generateWithin(Position.origin(), Length(CAVES_FOUND_REACH));
    Maybe!Position found = firstOf(view, materialNamed(wanted));
    view.check(found.exists, "found no %s among %u loaded nodes %.1f down", wanted.ptr, view.game.world.graph.slotCount, depth);
    if (found.exists) {
        view.game.placeAt(view.game.world.graph.ensureNormalized(found.value), Length(0));
        noclip(view, shifted, shift);
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
    }
    view.wait(SETTLE_SECONDS);
}
