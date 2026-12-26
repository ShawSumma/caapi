module app.scripts.items;

import app.script : Script, degrees, extractOf, materialNamed, named, recipeNamed;
import app.scripts.machines : openBeside, put;
import app.scripts.views : lookingHere, noclip, screen;
import walk = app.scripts.walk : SETTLE_SECONDS;
import app.scripts.walls : buildWall;
import base.maybe : Maybe;
import base.units : Length;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.position : Position;
import common.worldgen.lineage : Heft, Lineage;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, Stack;
import plugins.game.around : BlockSpot, spotOf;
import plugins.game.bindings : Rules;
import plugins.game.clones : toggleRecording;
import plugins.game.crafts : craft;
import plugins.game.figure : ArmWork, STRIDE_SWING;
import plugins.game.keys : Key;
import plugins.game.naming : Label;
import plugins.game.signals : RulePart, fieldOf, keepField;
import plugins.game.signalscreen : addRule, openSignals, setField;
import plugins.game.ui : Click, Screen, UiKind;
import plugins.pharmacology.compounds : chooseCompound, dropsInDose, keepCompound;
import plugins.pharmacology.panels : acting, buildBody;
import plugins.pharmacology.state : organism, pharmacy;

enum double DOSED_SECONDS = 8;
enum double COLLECTOR_WAIT_SECONDS = 40;
enum double MINING_WAIT_SECONDS = 0.4;
enum uint STATION_SLOT = HOTBAR_SLOTS - 1;
enum uint FIRST_PACK_SLOT = HOTBAR_SLOTS;
enum Heft VIEW_BRED = Heft(10);
enum float FLORA_RISE = 0.1f;
enum float FLORA_BACK = 0.5f;
enum double FLORA_PITCH = 15;
enum uint FLORA_RINGS = 6;

immutable Lineage[3] BUNDLED_STRAINS = [Lineage([0x1A2B, 0x3C4D, 0x5E6F, 0x7081]), Lineage([0x9F3E, 0x2D1C, 0x4B5A, 0x6978]), Lineage([0x8877, 0x6655, 0x4433, 0x2211])];
immutable uint[3] BUNDLED_COUNTS = [4, 2, 1];

void bundle(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Stack flowers;
    foreach (index, genes; BUNDLED_STRAINS) {
        Stack run = Stack.ofLiving(world.game.named("base:flower"), BUNDLED_COUNTS[index], genes, VIEW_BRED);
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
        view.game.inventory.slots[0] = Stack(view.game.named(fixture), 1);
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

immutable string[3] DAYLIGHT_ROW = ["base:marble", "base:sunlight", "base:fired-brick"];
enum double DAYLIGHT_ROW_TURN = 22;
enum double DAYLIGHT_ROW_PITCH = 50;
enum float DAYLIGHT_ROW_BACK = 0.15f;

void lampDaylight(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.look(degrees(-DAYLIGHT_ROW_TURN), degrees(DAYLIGHT_ROW_PITCH));
    foreach (block; DAYLIGHT_ROW) {
        view.game.inventory.slots[0] = Stack(view.game.named(block), 1);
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
        view.game.inventory.slots[0] = Stack(view.game.named(GRAIN_ROW_BLOCK), 1);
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
        view.game.inventory.slots[0] = Stack(view.game.named(GRAIN_ROW_BLOCK), 1);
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

void bodyDosedView(uint doses)(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.game.store(Stack(view.game.named("pharmacology:assay-kit"), 1));
    foreach (ref given; view.game.pharmacy.starter.doses.slice()) {
        view.game.keepCompound(given.molecule, 0, 2);
    }
    foreach (index; 0 .. doses) {
        organism(view.game).dose(view.game.pharmacy.starter.doses.ptr[index]);
        view.wait(6);
    }
    chooseCompound(view.game, 1);
    view.game.openAdded(&buildBody);
    view.step();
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
    view.game.store(Stack(view.game.named("base:dirt"), 1));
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

void benchPlaced(ref Script view) {
    view.plane(degrees(0));
    view.step();
    view.game.inventory.slots[FIRST_PACK_SLOT] = Stack.ofLiving(view.game.named("base:flower"), 3, Lineage([0x1234_5678_9ABC_DEF0, 0x0FED_CBA9_8765_4321, 0x1357_9BDF_2468_ACE0, 0xA5A5_5A5A_F0F0_0F0F]), VIEW_BRED);
    view.game.inventory.slots[FIRST_PACK_SLOT + 1] = Stack.ofLiving(view.game.named("base:fern"), 2, Lineage([0x1111_2222_3333_4444, 0x5555_6666_7777_8888, 0x9999_AAAA_BBBB_CCCC, 0xDDDD_EEEE_FFFF_0000]), VIEW_BRED);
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
    view.game.inventory.slots[0] = Stack(view.game.named("base:flower"), 1);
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
    view.game.store(Stack(view.game.named("base:oak-wood"), 6));
    view.game.store(Stack(view.game.named("base:sand"), 5));
    view.open(Screen.inventory);
    view.hover(UiKind.craft, view.game.recipeNamed("game:make-workbench"));
    lookingHere!(10)(view);
}

void signalsView(ref Script view) {
    view.plane(degrees(0));
    view.step();
    view.game.inventory.slots[STATION_SLOT] = Stack(view.game.named("game:logic-block"), 1);
    view.material(STATION_SLOT + 1);
    view.look(degrees(0), degrees(30));
    Maybe!Placement spot = view.game.world.placementTarget();
    view.placeBlock();
    view.step();
    foreach (name; SIGNALED_BY) {
        Maybe!Placement beside = openBeside(view, spot.value);
        view.check(beside.exists && put(view, beside.value, name), "there is no room for %s beside the logic block", name.ptr);
    }
    view.step();
    BlockSpot logic = spotOf(view.game, spot.value);
    view.game.machine = logic.chunk;
    view.game.machineCell = logic.cell;
    openSignals(view.game);
    addRule(view.game, 0);
    addRule(view.game, 0);
    keepField(view.game, fieldOf(1, RulePart.worth), Label.of("a + 2"));
    keepField(view.game, fieldOf(1, RulePart.when), Label.of("iron ore > 20 or a"));
    setField(view.game, fieldOf(0, RulePart.when));
    view.wait(SIGNALS_SETTLE_SECONDS);
}

immutable string[2] SIGNALED_BY = ["game:thin-wire", "game:lever-on"];
enum double SIGNALS_SETTLE_SECONDS = 0.2;

void craftingView(ref Script view) {
    view.game.inventory = Inventory.init;
    view.game.store(Stack(view.game.named("base:oak-wood"), 6));
    view.game.store(Stack(view.game.named("base:sand"), 5));
    view.game.store(Stack(view.game.named("base:iron-ore"), 2));
    view.game.craft(1);
    view.open(Screen.inventory);
    lookingHere!(10)(view);
}

void stationPlaced(string station)(ref Script view) {
    view.plane(degrees(0));
    view.step();
    view.game.inventory.slots[STATION_SLOT] = Stack(view.game.named(station), 1);
    view.material(STATION_SLOT + 1);
    view.look(degrees(0), degrees(30));
    view.placeBlock();
    view.interact();
}

void workbenchView(ref Script view) {
    view.game.inventory = Inventory.init;
    view.game.store(Stack(view.game.named("base:oak-wood"), 3));
    view.game.store(Stack(view.game.named("base:granite"), 9));
    stationPlaced!("game:workbench")(view);
    view.game.craft(3);
    view.step();
}

void keepCompounds(ref Script view) {
    foreach (index, ref dose; view.game.pharmacy.starter.doses.slice()) {
        view.game.keepCompound(dose.molecule, dropsInDose(view.game) * (cast(uint) index + 1), cast(uint) index);
    }
    view.game.apply(acting(&chooseCompound, 1), Click.primary);
}

void labView(ref Script view) {
    view.game.store(Stack(view.game.named("pharmacology:assay-kit"), 1));
    view.game.store(Stack(view.game.named("pharmacology:oxidizer"), 2));
    view.game.store(Stack(view.game.named("base:sulfur"), 3));
    stationPlaced!("pharmacology:lab")(view);
    keepCompounds(view);
    view.step();
}

void pressView(ref Script view) {
    view.game.store(Stack(view.game.named("pharmacology:assay-kit"), 1));
    view.game.inventory.slots[FIRST_PACK_SLOT] = Stack.ofLiving(view.game.named("base:oak-leaves"), 4, Lineage([0x0123_4567_89AB_CDEF, 0x7654_3210_FEDC_BA98, 0x1357_9BDF_2468_ACE0, 0x0F0F_F0F0_5A5A_A5A5]), VIEW_BRED);
    stationPlaced!("pharmacology:press")(view);
    keepCompounds(view);
    view.step();
}

void catalogView(ref Script view) {
    view.game.rules = Rules.creative;
    screen!(Screen.catalog)(view);
}

void floraView(string wanted)(ref Script view) {
    view.mode(MovementMode.noclip);
    view.wait(SETTLE_SECONDS);
    Maybe!Position found = walk.ensureNearest(view, view.game.characterState.position, view.game.materialNamed(wanted), FLORA_RINGS);
    view.check(found.exists, "no %s stands within %u rings of where the world starts", wanted.ptr, FLORA_RINGS);
    if (found.exists) {
        view.game.placeAt(found.value, Length(0));
        noclip(view, FLORA_RISE, Key.jump);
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

immutable string[5] STONE_SAMPLES = ["base:marble", "base:granite", "base:slate", "base:sandstone", "base:basalt"];
immutable string[5] GROWN_SAMPLES = ["base:oak-wood", "base:wood-planks", "base:oak-leaves", "base:grass", "base:gravel"];
enum double SAMPLE_TURN = 26;
enum double SAMPLE_PITCH = 38;
enum float SAMPLES_BACK = 0.03f;

void samples(alias names)(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.game.rules = Rules.creative;
    view.look(degrees(-SAMPLE_TURN * (names.length - 1) / 2), degrees(SAMPLE_PITCH));
    foreach (name; names) {
        view.game.inventory.slots[0] = Stack(view.game.named(name), 1);
        view.material(1);
        view.step();
        view.check(view.placeBlock(), "could not set down %s", name.ptr);
        view.look(degrees(SAMPLE_TURN), degrees(0));
    }
    view.look(degrees(-SAMPLE_TURN * (names.length + 1) / 2), degrees(-SAMPLE_PITCH / 3));
    view.mode(MovementMode.noclip);
    noclip(view, SAMPLES_BACK, Key.back);
    view.step();
}

void corner(ref Script view) {
    view.plane(degrees(0));
    buildWall(view, 2);
    view.press(0.5, Key.right);
    view.look(degrees(-35), degrees(0));
    view.step();
}

void cubes(ref Script view) {
    view.plane(degrees(0));
    buildWall(view, 3);
    view.press(0.3, Key.back);
    view.wait(SETTLE_SECONDS);
}