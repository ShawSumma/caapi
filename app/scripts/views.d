module app.scripts.views;

import core.stdc.math : atan2, sqrt;
import core.stdc.string : memcpy;
import app.script : NamedScript, Script, degrees, materialNamed, named;
import areabuildings = app.scripts.areabuildings;
import areamap = app.scripts.areamap;
import areas = app.scripts.areas;
import canopy = app.scripts.canopy;
import canopyclimb = app.scripts.canopyclimb;
import app.scripts.caves : STORY_PITCH, UNDERSIDE_PITCH, WINDOW_PITCH, WINDOW_RISE, backroomsCourt, backroomsCourtRoof, cavesAlong, cavesCrystal, cavesFound, cavesGlow, cavesRim, foundIn, islandFound, lampBack, lampDark, mouthInside, mouthView, starField, underCave, underSpawn, underUp, underWindow, voidBelow, voidGrowth, voidPlace, voidRock;
import parks = app.scripts.cityparks;
import cityservice = app.scripts.cityservice;
import sides = app.scripts.citysides;
import climb = app.scripts.climb;
import climbedtrees = app.scripts.climbedtrees;
import closeups = app.scripts.closeups;
import app.scripts.doors : worstDoorView;
import escher = app.scripts.escher;
import finishes = app.scripts.finishes;
import grounds = app.scripts.grounds;
import app.scripts.hollow : hollowAboveView, hollowCorridorView, hollowEdgeView, hollowFeatureView, hollowGardenAbove, hollowMarkView, hollowMazeView, hollowTerraceView, hollowView, isFountain, isLamp, mazeAbove, mazeWalk;
import homesteads = app.scripts.homesteads;
import app.scripts.items : Edited, GROWN_SAMPLES, STONE_SAMPLES, benchView, blocks, bodyDosedView, bundle, catalogView, cloneFigureView, cloneListView, cloneMiningView, cloneScreenView, cloneStridingView, cloneTurned, cloneUsingView, collectorView, corner, craftingView, cubes, dosed, floraView, grainRow, inventoryView, labView, lampDaylight, minimapFixtures, miningView, plantScan, pressView, recipeTipView, samples, signalsView, starterView, workbenchView;
import app.scripts.journal : earlyJournal, longJournal;
import app.scripts.lens : placeLensPanel;
import app.scripts.machines : wiresAndPipes;
import manyhead = app.scripts.manyhead;
import circuits = app.scripts.circuits;
import mazes = app.scripts.mazes;
import monu = app.scripts.monu;
import ruins = app.scripts.ruins;
import app.scripts.shipviews : TrunkSight, mastView, monuCut, monuTown, moonRimView, moonView, moonWild, ochreGrove, ochreRoofs, ochreTower, shipAcross, shipCabinOf, shipCabinView, shipDoorView, shipFootView, shipGardenView, shipNumber, shipPivotView, shipPowerView, shipRoomView, shipTetherView, toxicView, trunkStairView, trunkView;
import signs = app.scripts.signs;
import app.scripts.sky : Relieved, SWEEP_VIEW_FLIGHT, aloft, arch, backrooms, backroomsDeep, backroomsTop, cityAerial, climbTower, far, farFlight, flight, flightAside, flightCrest, footpath, grassLevel, horizonView, landscape, lawnView, overview, planeRimView, risings, rootFoot, showcase, skyAt, skyline, skyward, slope, streetFar, sweepAside, sweepDoor, sweepInside, sweepOut, terracesRising, tower, trees, treetop, upStraight, valleyFloor, vaultsGallery;
import strands = app.scripts.strands;
import temples = app.scripts.temples;
import app.scripts.tests : SHIP_HEAVY, SHIP_LIGHT, stopCount;
import truths = app.scripts.truths;
import walk = app.scripts.walk : NOCLIP_SPEED, SETTLE_SECONDS;
import ways = app.scripts.ways;
import app.scripts.wells : LIBRARY_AWAY_DROP, LIBRARY_DROP, LIBRARY_FAR_DROP, LIBRARY_UP_PITCH, LIBRARY_VOID_PITCH, areaToast, atPort, catalogDesk, copyRoomCopies, copyRoomView, downWell, downWildWell, inStack, lakeView, libraryVoid, libraryWell, poleStair, routeShaftTop, sidedView, signAtPort, sinkhole, waterTank, wellBottom, wellMouth;
import wilds = app.scripts.wilds;
import app.voidregions : Sought;
import base.maybe : Maybe, MaybeIndex;
import base.units : Angle, Length, Time;
import base.vector3 : scaled;
import client.camera : CAMERA_FORWARD;
import client.sights : sightNamed;
import client.world : LocalWorld;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.perception : Channel;
import common.position : Position;
import common.worldgen.gardens : Garden;
import common.worldgen.structure : SiteFrame, nodeToNode, preciseNodeToNode;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.blocks.parks : ParkFeature = Feature;
import plugins.canopy.plan : CanopyUse = Use;
import plugins.canopy.ways : WayKind;
import plugins.crafting.inventory : Stack;
import plugins.game.bindings : Rules;
import plugins.game.cheats : CheatSection, foldCheats;
import plugins.game.clones : Use;
import plugins.game.finding : arriveAtSight, firstArrivalOf;
import plugins.game.game : RouteWaypoint;
import plugins.game.keys : Key;
import plugins.game.marks : leadToNextMark, toggleMark;
import plugins.game.menuscreen : unfold;
import plugins.game.senses : dial;
import plugins.game.ui : Click, DialTurn, Screen, UiAction, UiKind;
import plugins.game.widgets : actOn;
import plugins.game.worldmenu : SaveEntry, SaveName, SaveState, Unfolded;
import plugins.pharmacology.panels : buildBody;
import plugins.pharmacology.state : ReceptorsShown, pharma;

void above(string structure, string material, uint rings, float lift, double pitch)(ref Script world) {
    world.structure(structure);
    walk.spawn(world);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, world.game.materialNamed(material), rings);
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
        noclip(world, drop, Key.sink);
    }
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, world.game.materialNamed(material), rings);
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

void defaultPort(float lift, float back, double pitch)(ref Script world) {
    world.defaultWorld();
    Maybe!Position port = grounds.ensurePort(world);
    world.check(port.exists, "found no port near where the default world starts");
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(port.value, Length(lift));
        noclip(world, back, Key.back);
        world.look(degrees(0), degrees(pitch));
        world.step();
    }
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

void lensPanel(string cut)(ref Script view) {
    placeLensPanel(view, view.game.materialNamed(cut));
}

void atSight(string title, double yaw, double pitch)(ref Script view) {
    view.defaultWorld();
    MaybeIndex!uint index = sightNamed(view.game.world.graph, title);
    view.check(index.exists, "the default world declares no sight '%s'", title.ptr);
    if (!view.isFailed) {
        view.check(arriveAtSight(view.game, index.value, firstArrivalOf(view.game, index.value)), "found no %s", title.ptr);
        view.look(degrees(yaw), degrees(pitch));
    }
    view.step();
}

enum double SET_DOWN_SECONDS = 0.5;
enum uint SET_DOWN_TURNS = 12;

void setDown(string structure, string block, double pitch)(ref Script view) {
    if (structure.length == 0) {
        view.defaultWorld();
    } else {
        view.structure(structure);
    }
    view.game.rules = Rules.creative;
    walk.spawn(view);
    view.look(degrees(0), degrees(pitch));
    view.game.inventory.slots[0] = Stack(view.game.named(block), 1);
    view.material(1);
    view.wait(SET_DOWN_SECONDS);
    uint turned = 0;
    bool isDown = view.interact();
    while (turned < SET_DOWN_TURNS && !isDown) {
        view.look(degrees(360.0 / SET_DOWN_TURNS), degrees(0));
        view.step();
        isDown = view.interact();
        turned += 1;
    }
    view.check(isDown, "could not set down %s", block.ptr);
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
    NamedScript("areagraph", &areamap.graphView),
    NamedScript("areagraphlong", &areamap.longGraphView),
    NamedScript("areamark", &areamap.markView),
    NamedScript("areagraphship", &areas.shipGraphView),
    NamedScript("lens", &lensPanel!"ship:rising-lens"),
    NamedScript("lensfourth", &lensPanel!"ship:fourth-lens"),
    NamedScript("ochreroofs", &ochreRoofs),
    NamedScript("ochregrove", &ochreGrove!(12, 1.1f, 10)),
    NamedScript("ochregroveabove", &ochreGrove!(26, 0.9f, 4)),
    NamedScript("settings", &settingsView),
    NamedScript("newworlddefault", &newWorldDefault),
    NamedScript("newworldplaces", &newWorldPlaces),
    NamedScript("wiresandpipes", &wiresAndPipes),
    NamedScript("minimapfixtures", &minimapFixtures),
    NamedScript("lampday", &lampDaylight),
    NamedScript("grainrow", &grainRow!(Edited.none)),
    NamedScript("samplesstone", &samples!STONE_SAMPLES),
    NamedScript("samplesgrown", &samples!GROWN_SAMPLES),
    NamedScript("grainrowedited", &grainRow!(Edited.brokenAndPlaced)),
    NamedScript("toxic", &toxicView),
    NamedScript("arborcrown", &rising!("arbor", 0.9f, 3.5f, 60)),
    NamedScript("foothigh", &rootFoot!(Relieved.high, 1.8f, 1.8f, 180, 52)),
    NamedScript("footdeep", &rootFoot!(Relieved.deep, 1.1f, 2.4f, 180, 25)),
    NamedScript("valley", &rootFoot!(Relieved.deep, 1.6f, 1.6f, 180, 50)),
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
    NamedScript("escherhall", &escher.hallView),
    NamedScript("escheraround", &looking!("escher", 120, 0)),
    NamedScript("eschervoid", &escher.voidView),
    NamedScript("lamp", &escher.lampView),
    NamedScript("canopy", &canopy.overview),
    NamedScript("canopyworlds", &canopyclimb.inWorlds),
    NamedScript("canopyabove", &canopy.seenFrom!(44, 1.4f, 10)),
    NamedScript("canopybelow", &canopy.seenFrom!(-30, 1.2f, 20)),
    NamedScript("canopyaside", &canopy.seenFrom!(20, 1.9f, 20)),
    NamedScript("canopyfromland", &canopy.fromLand),
    NamedScript("canopyvine", &canopy.vineView),
    NamedScript("canopyvinetop", &canopy.vineTopView),
    NamedScript("canopycottage", &canopy.useView!(CanopyUse.cottage)),
    NamedScript("canopylookout", &canopy.useView!(CanopyUse.lookout)),
    NamedScript("canopygrove", &canopy.useView!(CanopyUse.grove)),
    NamedScript("canopyrope", &canopy.wayView!(WayKind.rope)),
    NamedScript("canopybough", &canopy.wayView!(WayKind.bough)),
    NamedScript("canopystones", &canopy.wayView!(WayKind.stones)),
    NamedScript("canopytimber", &canopy.wayView!(WayKind.timber)),
    NamedScript("arborhut", &climbedtrees.hutView),
    NamedScript("arborvines", &climbedtrees.vinesView),
    NamedScript("arborbalcony", &climbedtrees.balconyView),
    NamedScript("arborbalconyside", &climbedtrees.balconySideView),
    NamedScript("arborbalconystand", &climbedtrees.balconyStandView),
    NamedScript("arborladder", &climbedtrees.ladderView),
    NamedScript("arboronward", &climbedtrees.onwardView),
    NamedScript("treesplit", &climbedtrees.splitView),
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
    NamedScript("mast", &mastView),
    NamedScript("shipgarden", &shipGardenView),
    NamedScript("monucut", &monuCut),
    NamedScript("monucourt", &monuTown!(2.5f, 25)),
    NamedScript("monutown", &monuTown!(18, 55)),
    NamedScript("monuhigh", &moonWild!(2, 1.8f, 0)),
    NamedScript("monusea", &monu.bandView!(-60, -6, 10, 14, 0)),
    NamedScript("monuhouses", &monu.bandView!(0, 1, 11, 9, 4)),
    NamedScript("monucity", &monu.bandView!(20, 40, 11, 20, 4)),
    NamedScript("monuworn", &monu.bandView!(49, 55, 11, 14, 3)),
    NamedScript("monuslum", &monu.bandView!(61, 78, 11, 12, 3)),
    NamedScript("monupeaks", &monu.bandView!(84, 95, 11, 14, 5)),
    NamedScript("monubarren", &monu.bandView!(98, 130, 11, 6, 6)),
    NamedScript("monumast", &monu.mastCloseView),
    NamedScript("monuground", &monu.bandView!(0, 1, 11, 1.7f, 7)),
    NamedScript("circuitcounter", &circuits.circuitView!("Counter", 7)),
    NamedScript("circuitcomputer", &circuits.circuitView!("Computer", 12)),
    NamedScript("skylow",&skyAt!(0.5f, 0)),
    NamedScript("skymid", &skyAt!(3.5f, 12)),
    NamedScript("skydusk", &skyAt!(6, 45)),
    NamedScript("skyhigh", &skyAt!(9, 40)),
    NamedScript("ochresky",&moonWild!(0, 0.3f, -30)),
    NamedScript("ochreover", &moonWild!(0, 2.4f, 50)),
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
    NamedScript("backroomsworlds", &atSight!("Backrooms", 0, 0)),
    NamedScript("bigtree", &atSight!("Great tree", 0, -20)),
    NamedScript("blocks", &blocks),
    NamedScript("building", &looking!("tower", 0, 0)),
    NamedScript("bundle", &bundle),
    NamedScript("cityaerial", &cityAerial),
    NamedScript("cityblock", &cityBlock),
    NamedScript("cityfar", &streetFar),
    NamedScript("city", &looking!("city", 0, -12)),
    NamedScript("climb", &climbTower),
    NamedScript("corner", &corner),
    NamedScript("bastionarch", &rising!("bastion", 0, 0.6f, -12)),
    NamedScript("bastion", &looking!("bastion", 0, 0)),
    NamedScript("connectortower", &connectorFromAside!("stair tower plain city one-way")),
    NamedScript("connectorpaired", &connectorFromAside!("stair paired wild backrooms round-trip")),
    NamedScript("connectortrunk", &connectorFromAside!("stair paired wild wild round-trip")),
    NamedScript("trunkfoot", &connectorFoot!("stair paired wild wild round-trip", 0.7f, 0.08f)),
    NamedScript("trunkaside", &connectorFoot!("stair paired wild wild round-trip", 1.5f, 0.3f)),
    NamedScript("pairedfoot", &connectorFoot!("stair paired wild backrooms round-trip", 0.7f, 0.08f)),
    NamedScript("straightfoot", &connectorFoot!("stair straight wild wild round-trip", 1.5f, 0.3f)),
    NamedScript("hallfoot", &connectorFoot!("stair hall wild city round-trip", 1.5f, 0.3f)),
    NamedScript("towerrigfoot", &connectorFoot!("stair tower wild wild round-trip", 0.9f, 0.15f)),
    NamedScript("towerinside", &alongRoute!("stair tower wild wild round-trip", 9, -15)),
    NamedScript("straightinside", &upStraight!(6)),
    NamedScript("straightdoor", &upStraight!(0.1)),
    NamedScript("connectorspiral", &connectorFromAside!("stair spiral plain city one-way")),
    NamedScript("hallinside",&alongRoute!("stair hall wild wild round-trip", 6, -20)),
    NamedScript("straightflip", &upStraight!(20)),
    NamedScript("towerflip", &alongRoute!("stair tower wild wild round-trip", 30, -5)),
    NamedScript("citystreet", &looking!("city", 40, 0)),
    NamedScript("citytunnel", &sidedView!(sides.isTrack, 0, -9.5f, 10.5f, 10.5f, -9.5f, 10.5f, 0)),
    NamedScript("subwayplatform", &sidedView!(sides.isKeptStation, 2.5f, -7.5f, 8, 11, -9, 9.5f, 5)),
    NamedScript("subwaybore", &sidedView!(sides.isPassing, 0, -9.5f, 10.5f, 10.5f, -9.5f, 10.5f, 0)),
    NamedScript("subwayentrance", &sidedView!(sides.isEntrance, -5, 5, 10, 5, -2, 9, 30)),
    NamedScript("subwayhall", &sidedView!(sides.isKeptStation, 1.5f, -6.5f, 7, 11, -9, 9, 10)),
    NamedScript("subwayconcourse", &sidedView!(sides.isEntrance, 10.5f, -2.5f, 10.5f, 4, -4, 6, 5)),
    NamedScript("subwaystreet", &sidedView!(sides.isEntrance, -5, 7, 10, 5, -2, 9, 35)),
    NamedScript("subwayjunction", &sidedView!(sides.isKeptStation, 0, -8.5f, 10.5f, 11, -11, 10.5f, 10)),
    NamedScript("subwaywell", &sidedView!(sides.isWellDoor, 0, -10, 10, 0, -15, 3, 15)),
    NamedScript("subwayabandoned", &sidedView!(sides.isAbandonedStation, 1.5f, -6.5f, 7, 11, -9, 9, 10)),
    NamedScript("cityarcade", &sidedView!(sides.isArcade, 10.5f, -2.5f, 10.5f, 4, -3, 6, 5)),
    NamedScript("citypumps", &sidedView!(sides.isPumpRoom, 10.5f, -2.5f, 10.5f, 4, -3, 6, 5)),
    NamedScript("cityriver", &sidedView!(sides.isUnderBridge, 1, 6, -11, 1, -2, 11, 15)),
    NamedScript("citybank", &sidedView!(sides.isUnderBridge, 8, 3, 2, 0, -2, 11, 10)),
    NamedScript("bridgearch", &sidedView!(closeups.isBridgeOf!"base:limestone", 4, 4, -5, 1, 2, 9, 10)),
    NamedScript("bridgetimber", &sidedView!(closeups.isBridgeOf!"base:wood-planks", 4, 4, -5, 1, 2, 9, 10)),
    NamedScript("bridgetruss", &sidedView!(closeups.isBridgeOf!"base:spruce-log", 4, 4, -5, 1, 2, 9, 10)),
    NamedScript("bridgegirder", &sidedView!(closeups.isBridgeOf!"base:steel", 4, 4, -5, 1, 2, 9, 10)),
    NamedScript("cityoffice", &closeups.quarterView!("city", closeups.officeFloor, 5.5f, 5.5f, 3.5f, -5.5f, -3, 10)),
    NamedScript("cityofficeback", &closeups.quarterView!("city", closeups.officeFloor, -5.5f, -5.5f, 3.5f, 5.5f, 3, 10)),
    NamedScript("citypark", &parks.parkView!(parks.sunkFloor, 11, 11, 2.6f, 11, 0, -20)),
    NamedScript("cityparkabove", &parks.parkView!(parks.sunkFloor, 11, 11, 40, 0, 0, 60)),
    NamedScript("cityparkgate", &parks.parkView!(parks.gateFloor, 11, -6, 7, 11, 11, 10)),
    NamedScript("servicedoor", &cityservice.serviceView!(cityservice.doorFloor, 10.5f, 9, -10, 6, 3, 0)),
    NamedScript("servicebreakroom", &cityservice.serviceView!(cityservice.breakRoomFloor, 3.5f, 3.5f, -9, -4, -4, 15)),
    NamedScript("serviceway", &cityservice.serviceView!(cityservice.wayFloor, 4, 0, -10, 12, 0, 0)),
    NamedScript("servicebreach", &cityservice.serviceView!(cityservice.breachFloor, 4, 4, -9, 0, 0, 30)),
    NamedScript("crystalhollow", &cityservice.serviceView!(cityservice.breachFloor, 6, 3, -31, -6, -3, 10)),
    NamedScript("parkwood", &parks.parkView!(parks.featureFloor!(ParkFeature.wood), 11, 11, 2.6f, 2, 2, 0)),
    NamedScript("parkmeadow", &parks.parkView!(parks.featureFloor!(ParkFeature.meadow), 11, 11, 3.6f, 2, 2, 5)),
    NamedScript("parklake", &parks.parkView!(parks.featureFloor!(ParkFeature.lake), 9, 9, 3, 2, 2, 12)),
    NamedScript("parkrocks", &parks.parkView!(parks.featureFloor!(ParkFeature.rocks), 11, 11, 3.6f, 2, 2, 0)),
    NamedScript("parkfountain", &parks.parkView!(parks.featureFloor!(ParkFeature.fountain), 11, 11, 3.6f, 2, 2, 8)),
    NamedScript("parkpavilion", &parks.parkView!(parks.featureFloor!(ParkFeature.pavilion), 11, 11, 3.6f, 2, 2, 0)),
    NamedScript("parkgarden", &parks.parkView!(parks.featureFloor!(ParkFeature.garden), 11, 11, 4.6f, 2, 2, 15)),
    NamedScript("cityshop", &sidedView!(sides.isEntrance, -4, 3, -4, 3, 2, -7, 5)),
    NamedScript("watchtower", &homesteads.houseView!(homesteads.WATCHTOWER_AREA, 0.5f)),
    NamedScript("towerringcourt", &homesteads.courtView),
    NamedScript("housepalace", &homesteads.houseView!(homesteads.PALACE_AREA, 5.5f)),
    NamedScript("housetowerring", &homesteads.houseView!(homesteads.TOWER_RING_AREA, 8.5f)),
    NamedScript("towerfoot", &backedOut!("tower", 0.3f, -25)),
    NamedScript("hamletfoot", &backedOut!("hamlet", 0.2f, -8)),
    NamedScript("vaultshall", &looking!("vaults", 0, 0)),
    NamedScript("vaultscrypt", &sunk!("vaults", 0.5f, 0.5f, -10)),
    NamedScript("vaultsfoundation", &sunk!("vaults", 0.6f, 0.5f, 0)),
    NamedScript("terraces", &looking!("terraces", 0, -15)),
    NamedScript("terracesacross", &rising!("terraces", 2.6f, 0.45f, 20)),
    NamedScript("landingvaults", &landing!("risenvaults", 1)),
    NamedScript("landinghall", &landing!("stair hall wild city round-trip", 2)),
    NamedScript("worstdoor", &worstDoorView),
    NamedScript("hallupperdoor", &alongRoute!("stair hall wild city round-trip", 50, 10)),
    NamedScript("landingspiral", &landing!("stair spiral wild city round-trip", 2)),
    NamedScript("landingcity", &landing!("stair hall city city round-trip", 2)),
    NamedScript("landingrooms", &landing!("stair paired wild backrooms round-trip", 2)),
    NamedScript("garden", &looking!("garden", 0, -10)),
    NamedScript("gardenbeds", &rising!("garden", 1.0f, 0.5f, 40)),
    NamedScript("trellis", &looking!("trellis", 0, -10)),
    NamedScript("connectorstraight", &flightAside!("stair straight plain city one-way", 0)),
    NamedScript("straightflight", &flightAside!("stair straight wild wild round-trip", 0)),
    NamedScript("straightflightside", &flightAside!("stair straight wild wild round-trip", 90)),
    NamedScript("straightplain", &flightAside!("stair straight plain wild round-trip", 0)),
    NamedScript("straightcrest", &flightCrest!("stair straight plain wild round-trip")),
    NamedScript("straightcrestwild", &flightCrest!("stair straight wild wild round-trip")),
    NamedScript("sweep", &sweepAside!(SWEEP_VIEW_FLIGHT, 90)),
    NamedScript("connectorhall", &connectorFromAside!("stair hall plain city one-way")),
    NamedScript("bastiontops", &rising!("bastion", 1.45f, 0.55f, -35)),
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
    NamedScript("libraryhardwood", &closeups.quarterView!("library", closeups.stockFloor!"base:cherry-log", 7.5f, 5.5f, 3.5f, 1.5f, 2.5f, 15)),
    NamedScript("librarydesert", &closeups.quarterView!("library", closeups.stockFloor!"base:sand", 7.5f, 5.5f, 3.5f, 1.5f, 2.5f, 15)),
    NamedScript("libraryquarry", &closeups.quarterView!("library", closeups.stockFloor!"base:limestone", 7.5f, 5.5f, 3.5f, 1.5f, 2.5f, 15)),
    NamedScript("librarychandelier", &closeups.quarterView!("library", closeups.hungFloor!"base:light-panel", 3.5f, 3.5f, 3, 11.5f, 11.5f, -10)),
    NamedScript("libraryhanging", &closeups.quarterView!("library", closeups.hungFloor!"base:hangfruit", 3.5f, 3.5f, 3, 11.5f, 11.5f, -10)),
    NamedScript("vaultsport", &atPort!("vaults", 0.15f, 0.3f, 40)),
    NamedScript("backroomswellbelow", &downWell!("backrooms", 0.5f, 0.15f, 0, 45)),
    NamedScript("vaultswellbelow", &downWell!("vaults", 0.8f, 0.15f, 0, 45)),
    NamedScript("backroomsworks", &inStack!("backrooms", 1.5f, "base:fired-brick", 0.15f, 0.25f, 0)),
    NamedScript("librarystudy", &above!("library", "pharmacology:press", 3, 0.12f, 80)),
    NamedScript("librarywell", &libraryWell),
    NamedScript("catalog", &catalogDesk),
    NamedScript("libraryturn", &looking!("library", 100, -10)),
    NamedScript("libraryconnector", &connectorFoot!("risenlibrary", 0.8f, 0.3f)),
    NamedScript("libraryconnectorup", &connectorFromAside!("risenlibrary")),
    NamedScript("libraryboiler", &backedFrom!("library", "base:lava", 4, 0.06f, 0.05f, 25, 0.4f)),
    NamedScript("librarybasement", &sunk!("library", 0.4f, 1.0f, 0)),
    NamedScript("librarymeeting", &backedFrom!("library", "base:lime-brick", 4, 0.08f, 0.1f, 30)),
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
    NamedScript("shippower", &shipPowerView),
    NamedScript("shipdoor", &shipDoorView!(Use.none)),
    NamedScript("shipdooropen", &shipDoorView!(Use.used)),
    NamedScript("showcaseroofs", &showcase!(1.4f, 45, 60)),
    NamedScript("skyline", &skyline),
    NamedScript("skyward", &skyward),
    NamedScript("slope", &slope),
    NamedScript("body", &bodyView!(ReceptorsShown.none)),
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
    NamedScript("shipmeeting", &shipAcross!(1, 1, 12)),
    NamedScript("shipmeetingnext", &shipAcross!(1, 1, 13)),
    NamedScript("shipworking", &shipAcross!(1, 4, 15)),
    NamedScript("shipstoring", &shipAcross!(0, 5, 17)),
    NamedScript("shiplanding", &shipAcross!(1, 4, 9)),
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
    NamedScript("clonefar", &cloneFarView),
    NamedScript("clones", &cloneListView),
    NamedScript("collector", &collectorView),
    NamedScript("crafting", &craftingView),
    NamedScript("recipetip", &recipeTipView),
    NamedScript("signals", &signalsView),
    NamedScript("sign", &signs.signView),
    NamedScript("finishes", &finishes.finishView),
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
    NamedScript("terrainbehind", &perceiving!("base:view-from-behind", 10)),
    NamedScript("terraindosed", &dosed),
    NamedScript("terrainnarrow", &perceiving!("base:narrow-view", 10)),
    NamedScript("terrainsharp", &perceiving!("base:sharp-textures", 10)),
    NamedScript("terrainsoft", &perceiving!("base:soft-textures", 10)),
    NamedScript("terrainswaying", &perceiving!("base:swaying-view", 10)),
    NamedScript("terrainwide", &perceiving!("base:wide-view", 10)),
    NamedScript("tower", &tower),
    NamedScript("footpath", &footpath),
    NamedScript("treebase", &lookingHere!(-10)),
    NamedScript("trees", &trees),
    NamedScript("treetop", &treetop),
    NamedScript("wild", &routeEnd!("stair tower plain wild one-way", Maybe!size_t.init, -10)),
    NamedScript("zenith", &risings!(0.3f, -85)),
    NamedScript("caves", &cavesRim),
    NamedScript("cavesramp", &cavesAlong!(5, 6, 20)),
    NamedScript("mouthsinkhole", &mouthView!("sinkhole", 0.35f, 0.4f, 40)),
    NamedScript("mouthtunnel", &mouthView!("tunnel", 0.1f, 0.35f, 10)),
    NamedScript("sinkholeinside", &mouthInside!("sinkhole", 3, 20)),
    NamedScript("tunnelinside", &mouthInside!("tunnel", 3, 5)),
    NamedScript("cavesdeep", &mouthInside!("sinkhole", 11, 0)),
    NamedScript("cavesdome", &cavesAlong!(11, 13, -35)),
    NamedScript("cavesglow", &cavesGlow),
    NamedScript("cavesgypsum", &cavesFound!("base:silty-loam", 1.8f, -10)),
    NamedScript("caveschandelier", &cavesFound!("base:snow", 1.8f, -40, Key.sink, 0.3f, 0.2f)),
    NamedScript("cavescrystal", &cavesCrystal),
    NamedScript("vaults", &looking!("vaults", 0, -20)),
    NamedScript("vaultsup", &rising!("vaults", 0, 0.3f, -89)),
    NamedScript("vaultsgallery", &vaultsGallery),
    NamedScript("vaultspassage", &backedFrom!("vaults", "base:dyed-carpet", 4, 0.06f, 0.05f, 0, 0, 270)),
    NamedScript("wildport", &defaultPort!(0.15f, 0.2f, 40)),
    NamedScript("wildwell", &defaultPort!(-1.9f, 0.15f, -60)),
    NamedScript("vaultscistern", &backedFrom!("vaults", "base:water", 4, 0.1f, 0.35f, 15, 0.3f)),
    NamedScript("vaultsundercroft", &backedFrom!("vaults", "base:lava", 4, 0.1f, 0.25f, 15, 0.3f)),
    NamedScript("sinkhole", &sinkhole),
    NamedScript("routeshaft", &routeShaftTop),
    NamedScript("vertexmarks", &rising!("vertexmarks", 0, 0.4f, 50)),
    NamedScript("backroomspool", &foundIn!("backrooms", "base:water", 0, 0.14f, 0.12f, 60)),
    NamedScript("watertank", &waterTank!(0, 0, 0, 0)),
    NamedScript("watertankabove", &waterTank!(8, -4, 0, 40)),
    NamedScript("lake", &lakeView!(0.3f, 60, 50)),
    NamedScript("lakelow", &lakeView!(0.12f, 60, 6)),
    NamedScript("lakeunder", &lakeView!(-0.15f, 60, -20)),
    NamedScript("lakeaside", &lakeView!(-0.15f, 105, -20)),
    NamedScript("lakeover", &lakeView!(0.25f, 105, 20)),
    NamedScript("backroomscourt", &backroomsCourt),
    NamedScript("backroomscourtroof", &backroomsCourtRoof),
    NamedScript("leveloffices", &areabuildings.levelView!(areabuildings.LEVEL_AREAS[0])),
    NamedScript("levelhouses", &areabuildings.levelView!(areabuildings.LEVEL_AREAS[1])),
    NamedScript("levelmazes", &areabuildings.levelView!(areabuildings.LEVEL_AREAS[2])),
    NamedScript("levelworks", &areabuildings.levelView!(areabuildings.LEVEL_AREAS[3])),
    NamedScript("cityculvert", &inStack!("city", 1.85f, "base:wet-concrete", 0.15f, 0.25f, -15)),
    NamedScript("citycrystals", &inStack!("city", 2.85f, "caves:fluorite", 0.15f, 0.25f, -15)),
    NamedScript("citycrystalsdeep", &inStack!("city", 3.85f, "caves:fluorite", 0.15f, 0.1f, -15)),
    NamedScript("backroomsdamp", &inStack!("backrooms", 1.85f, "base:damp-carpet", 0.15f, 0.25f, -15)),
    NamedScript("backroomsflooded", &inStack!("backrooms", 2.85f, "base:water", 0.15f, 0.25f, -15)),
    NamedScript("backroomsboiler", &inStack!("backrooms", 3.85f, "base:lava", 0.15f, 0.25f, -15)),
    NamedScript("vaultscave", &downWell!("vaults", 2.85f, 0.3f, 0, 10)),
    NamedScript("vaultsreliquary", &inStack!("vaults", 2.85f, "base:ferric-sandstone", 0.15f, 0.25f, -15)),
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
    NamedScript("uppervoid", &atSight!("Upper void", 0, 0)),
    NamedScript("geode", &atSight!("Geode", 0, 0)),
    NamedScript("bunker", &atSight!("Buried bunker", 0, 0)),
    NamedScript("bunkeraround", &atSight!("Buried bunker", 120, 0)),
    NamedScript("buriedlab", &atSight!("Buried lab", 0, 0)),
    NamedScript("buriedlabaround",&atSight!("Buried lab", 120, 0)),
    NamedScript("ruin", &atSight!("Ruin", 0, 0)),
    NamedScript("toxicsight", &atSight!("Toxic moon", 0, 0)),
    NamedScript("cheatsplaces", &cheatsPlacesView),
    NamedScript("ruinsecond", &ruins.ruinView!(1)),
    NamedScript("ruinthird", &ruins.ruinView!(2)),
    NamedScript("ruinfourth", &ruins.ruinView!(3)),
    NamedScript("waterdown", &setDown!("", "base:water", 28.6479)),
    NamedScript("lampdown", &setDown!("lattice", "base:light-panel", 68.7549)),
    NamedScript("under25", &underCave!(2.5f)),
    NamedScript("lampdark", &lampDark),
    NamedScript("under35", &underSpawn!(3.5f)),
    NamedScript("under35up", &underSpawn!(3.5f, 0, -60)),
    NamedScript("under35down", &underSpawn!(3.5f, 0, 60)),
    NamedScript("under45", &underSpawn!(4.5f)),
    NamedScript("under90", &underSpawn!(9.0f, 0.6f)),
    NamedScript("overrock", &underSpawn!(23.7f, 0, 60)),
    NamedScript("overrockfar", &underSpawn!(23.0f, 0, 60)),
    NamedScript("fallenout", &underSpawn!(16.0f, 0, -60)),
    NamedScript("deepup", &underSpawn!(17.0f, 0, -60)),
    NamedScript("overrockup", &underSpawn!(21.0f, 0, -60)),
    NamedScript("underwindow", &underWindow!(WINDOW_RISE, WINDOW_PITCH)),
    NamedScript("underside", &underWindow!(0, UNDERSIDE_PITCH)),
    NamedScript("storybelow", &underWindow!(WINDOW_RISE, STORY_PITCH)),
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
    NamedScript("voidrockaway", &voidRock!(60, -20, 1.1f)),
    NamedScript("voidgrowth", &voidGrowth!(30, -45, 0.6f)),
    NamedScript("voidglow", &voidGrowth!(30, -15, 1.5f)),
    NamedScript("voidfruit", &strands.fruitView!(0.3f)),
    NamedScript("voidstrands", &strands.fruitView!(0.6f)),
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
    NamedScript("mazeoutside", &mazes.outside!(2.4f, 0.7f, 0)),
    NamedScript("mazeunder", &mazes.outside!(1.6f, -1.0f, -25)),
    NamedScript("libraryvoid", &libraryVoid!(LIBRARY_DROP, LIBRARY_VOID_PITCH)),
    NamedScript("libraryvoidaway", &libraryVoid!(LIBRARY_AWAY_DROP, LIBRARY_UP_PITCH)),
    NamedScript("libraryvoidfar", &libraryVoid!(LIBRARY_FAR_DROP, LIBRARY_UP_PITCH)),
    NamedScript("terracesrising", &terracesRising),
    NamedScript("wellbottom", &wellBottom),
    NamedScript("route", &routeView),
    NamedScript("oresight", &oreSightView),
    NamedScript("bodydosed", &bodyDosedView!(3)),
    NamedScript("bodyonedose", &bodyDosedView!(1)),
    NamedScript("flattened", &shaped!("base:soft-textures")),
    NamedScript("unshaped", &shaped!("plain")),
    NamedScript("shapessmoothed", &shaped!("base:smoothed-shapes")),
    NamedScript("shapescraggy", &shaped!("base:craggy-shapes")),
    NamedScript("colorsbleeding", &shaped!("base:bleeding-colors")),
    NamedScript("colorsblotchy", &shaped!("base:blotchy-colors")),
    NamedScript("spectrumslid", &shaped!("base:shifted-colors")),
    NamedScript("graingritty", &shaped!("base:rough-textures")),
    NamedScript("graincoarse", &shaped!("base:coarse-textures")),
    NamedScript("near", &nearGround!("plain")),
    NamedScript("nearshapessmoothed", &nearGround!("base:smoothed-shapes")),
    NamedScript("nearshapescraggy", &nearGround!("base:craggy-shapes")),
    NamedScript("nearcolorsbleeding", &nearGround!("base:bleeding-colors")),
    NamedScript("nearcolorsblotchy", &nearGround!("base:blotchy-colors")),
    NamedScript("neargraingritty", &nearGround!("base:rough-textures")),
    NamedScript("neargraincoarse", &nearGround!("base:coarse-textures")),
    NamedScript("neargraincoarser", &tunedNearGround!("base:rough-textures", Channel.grainShift, -4)),
    NamedScript("neargrainfiner", &tunedNearGround!("base:rough-textures", Channel.grainShift, 3)),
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

void shaped(string preset)(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.perceive(preset);
    view.mode(MovementMode.noclip);
    noclip(view, 0.4f, Key.jump);
    view.look(degrees(0), degrees(15));
    view.wait(2);
}

void oreSightView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.perceive("base:ore-sight");
    view.mode(MovementMode.noclip);
    noclip(view, 0.8f, Key.sink);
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
    while (view.game.plugins.sceneNameAt(scene) != "stair") {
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

void cheatsView(ref Script view) {
    view.game.rules = Rules.creative;
    view.game.toggleMark();
    screen!(Screen.cheats)(view);
}

void cheatsPlacesView(ref Script view) {
    view.defaultWorld();
    view.game.rules = Rules.creative;
    screen!(Screen.cheats)(view);
    view.game.apply(actOn(&foldCheats, CheatSection.places), Click.primary);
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

void lookingHere(double pitch)(ref Script view) {
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void screen(Screen shown)(ref Script view) {
    view.open(shown);
    lookingHere!(10)(view);
}

void bodyView(ReceptorsShown receptors)(ref Script view) {
    pharma(view.game).receptorsShown = receptors;
    view.game.openAdded(&buildBody);
    lookingHere!(10)(view);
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
        noclip(view, rise, Key.jump);
    }
    view.look(degrees(0), degrees(pitch));
    view.step();
}

enum size_t SPAWN_GROUNDS = 4000;

void sunk(string name, float down, float ahead, double pitch)(ref Script view) {
    view.structure(name);
    view.mode(MovementMode.noclip);
    noclip(view, ahead, Key.forward);
    noclip(view, down, Key.sink);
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

enum float LANDING_BACK = 0.35f;
enum float LANDING_RISE = 0.12f;

void landing(string name, size_t legs)(ref Script view) {
    view.structure(name);
    view.perceive("base:mist-sight");
    view.enterRoute(stopCount(view) / legs);
    view.mode(MovementMode.noclip);
    noclip(view, LANDING_RISE, Key.jump);
    noclip(view, LANDING_BACK, Key.back);
    view.look(degrees(0), degrees(5));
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
    noclip(view, 0.5f, Key.jump);
    noclip(view, 1.1f, Key.back);
    view.look(degrees(0), degrees(-15));
    view.step();
}

void connectorFoot(string name, float back, float rise)(ref Script view) {
    view.structure(name);
    view.enterRoute();
    view.mode(MovementMode.noclip);
    noclip(view, rise, Key.jump);
    noclip(view, back, Key.back);
    view.look(degrees(0), degrees(0));
    view.step();
}

void stairFromAside(string preset, string rig = "stair hidden plain city one-way")(ref Script view) {
    view.structure(rig);
    view.perceive(preset);
    view.enterRoute();
    view.mode(MovementMode.noclip);
    noclip(view, 0.5f, Key.jump);
    noclip(view, 1.1f, Key.back);
    view.look(degrees(0), degrees(-15));
    view.step();
}

void around(double yaw)(ref Script view) {
    view.mode(MovementMode.noclip);
    noclip(view, 0.5f, Key.jump);
    view.look(degrees(yaw), degrees(10));
    view.step();
}

void standing(double yaw)(ref Script view) {
    view.look(degrees(yaw), degrees(0));
    view.step();
}

void cityBlock(ref Script view) {
    view.structure("city");
    view.mode(MovementMode.noclip);
    view.look(degrees(90), degrees(0));
    noclip(view, 0.3f, Key.back);
    noclip(view, 0.3f, Key.jump);
    view.look(degrees(0), degrees(20));
    view.step();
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

void viewColumn(ref Script view, SiteFrame segment, float x, float y, float z, float toX, float toY, float toZ) {
    view.game.rules = Rules.creative;
    view.mode(MovementMode.noclip);
    view.game.placeAt(walk.columnPosition(view, segment, x, y, z), Length(0));
    view.wait(SETTLE_SECONDS);
    RouteWaypoint toward = climb.waypointTo(view, walk.columnPosition(view, segment, toX, toY, toZ));
    view.look(toward.yaw, degrees(0));
    view.step();
}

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

enum float CLONE_AWAY = 1;

void cloneFarView(ref Script view) {
    cloneScreenView(view);
    uint shown = view.game.shownClone;
    view.game.closeScreen();
    view.mode(MovementMode.noclip);
    noclip(view, CLONE_AWAY, Key.back);
    view.game.openClone(shown);
    view.step();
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
        noclip(view, MARK_VIEW_RISE, Key.jump);
        aimAt(view, mark);
        view.look(degrees(0), degrees(-AIM_ASIDE));
    }
    view.step();
}
