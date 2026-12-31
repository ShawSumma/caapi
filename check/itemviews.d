module check.itemviews;

import core.stdc.string : memcpy;
import base.maybe : Maybe, MaybeIndex;
import base.units : Length, Ratio, Time;
import check.aiming : aimAt;
import check.bench : fillChest, turnAt;
import check.circuits : BuiltIn, laidOnPlane;
import check.doses : StarterDose, starterDose;
import check.finishes : FINISH_PITCH;
import check.gene : GROUND_BRED, ruleDoing;
import check.journal : earlyJournal, longJournal;
import check.lens : placeLensPanel;
import check.looking : checkFound, lookingHere;
import check.machines : openBeside, put;
import check.recipes : planksRecipe, recipeOf, workbenchRecipe;
import check.script : STOCKED_SLOTS, Script, degrees;
import check.signs : SIGN_PITCH, WORDS_WRITTEN, setSign, writeOn;
import check.ui : Offering, sceneOffering;
import walk = check.walk : SETTLE_SECONDS, STRAIGHT_DOWN_DEGREES, noclip;
import check.walls : buildWall;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.finish : Finish, UNDYED, USUAL_MAKE;
import common.material : Material;
import common.perception : Channel;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import common.worldgen.lineage : Lineage;
import geometry.cube : DIRECTIONS;
import geometry.lorentz : Motion;
import plugins.cheats.cheats : CheatSection, foldCheats;
import plugins.circuits.circuits : BUILT_IN_CIRCUITS, LaidCircuit;
import plugins.circuits.signals : RulePart, fieldOf, keepField;
import plugins.circuits.signalscreen : addRule, openSignals, setField;
import plugins.clones.clones : toggleRecording;
import plugins.clones.figure : ArmWork, STRIDE_SWING;
import plugins.controls.bindings : Rules;
import plugins.controls.keys : Key;
import plugins.crafting.crafts : craft;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, Stack;
import plugins.crafting.items : Item, itemOf;
import plugins.map.marks : leadToNextMark, toggleMark;
import plugins.mining.around : BlockSpot, spotOf;
import plugins.pharmacology.compounds : chooseCompound, keepCompound;
import plugins.pharmacology.doses : dropsFor;
import plugins.pharmacology.panels : acting, buildBody;
import plugins.pharmacology.state : ReceptorsShown, organism, pharma;
import plugins.pharmacology.synthesis : Reaction;
import plugins.screens.menuscreen : unfold;
import plugins.screens.naming : Label;
import plugins.screens.ui : Click, Screen, UiAction, UiKind;
import plugins.screens.widgets : actOn;
import plugins.session.game : Held;
import plugins.session.worldmenu : DEFAULT_WORLD, SaveEntry, SaveName, SaveState, Unfolded;

enum double SEEN_PITCH = 10;

void onPlane(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
}

void screenView(Screen shown)(ref Script view) {
    view.open(shown);
    lookingHere!SEEN_PITCH(view);
}

void settingsView(ref Script view) {
    onPlane(view);
    view.open(Screen.settings);
}

void catalogView(ref Script view) {
    view.game.rules = Rules.creative;
    screenView!(Screen.catalog)(view);
}

void newWorldDefault(ref Script view) {
    onPlane(view);
    view.game.openScreen(Screen.newWorld);
}

void newWorldPlaces(ref Script view) {
    newWorldDefault(view);
    view.game.apply(actOn(&unfold, Unfolded.places), Click.primary);
}

void newWorldView(ref Script view) {
    newWorldDefault(view);
    UiAction creative = {kind: UiKind.pickRules, index: Rules.creative};
    view.game.apply(creative, Click.primary);
    UiAction pick = {kind: UiKind.pickScene, index: sceneOffering(view, Offering.choices)};
    view.game.apply(pick, Click.primary);
}

void newWorldStartsView(ref Script view) {
    newWorldDefault(view);
    UiAction pick = {kind: UiKind.pickWorld, index: DEFAULT_WORLD};
    view.game.apply(pick, Click.primary);
}

void cheatsView(ref Script view) {
    view.game.rules = Rules.creative;
    view.game.toggleMark();
    screenView!(Screen.cheats)(view);
}

void cheatsPlacesView(ref Script view) {
    view.defaultWorld();
    view.game.rules = Rules.creative;
    screenView!(Screen.cheats)(view);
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
    view.game.worlds.saves.append(listedSave("worlds-1", "Worlds", 754, Rules.survival, SaveState.playable));
    view.game.worlds.saves.append(listedSave("city-1", "City", 5210, Rules.creative, SaveState.playable));
    view.game.worlds.saves.append(listedSave("worlds-2", "Worlds", 0, Rules.survival, SaveState.otherVersion));
    view.game.worlds.current = MaybeIndex!uint.of(0);
    screenView!(Screen.menu)(view);
}

void journalEarly(ref Script view) {
    onPlane(view);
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

void walkedAndMarked(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.press(3, Key.forward);
    view.game.toggleMark();
    view.look(degrees(90), degrees(0));
    view.press(6, Key.forward);
}

void routeView(ref Script view) {
    walkedAndMarked(view);
    view.game.leadToNextMark();
    view.look(degrees(150), degrees(10));
    view.step();
}

void mapView(ref Script view) {
    walkedAndMarked(view);
    view.game.toggleMark();
    view.look(degrees(150), degrees(0));
    view.press(2, Key.forward);
    view.game.leadToNextMark();
    view.game.openScreen(Screen.map);
    view.step();
}

void markStood(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.wait(SETTLE_SECONDS);
    view.game.toggleMark();
    view.step();
}

enum float MARK_VIEW_RISE = 2;
enum double MARK_ASIDE = -8;

void markAway(ref Script view) {
    markStood(view);
    Position mark = view.game.marks.ptr[0].at;
    view.mode(MovementMode.noclip);
    noclip(view, MARK_VIEW_RISE, Key.jump);
    aimAt(view, mark);
    view.look(degrees(0), degrees(MARK_ASIDE));
    view.step();
}

void bodyView(ReceptorsShown receptors)(ref Script view) {
    pharma(view.game).receptorsShown = receptors;
    view.game.openAdded(&buildBody);
    lookingHere!SEEN_PITCH(view);
}

enum double DOSE_APART_SECONDS = 6;
enum uint DOSES_HELD = 2;

Stack assayKit(ref const Script view) {
    return Stack(view.content.pharmacy.machines.assayItems.ptr[0], 1);
}

void bodyDosedView(uint doses)(ref Script view) {
    onPlane(view);
    view.game.store(assayKit(view));
    foreach (which; 0 .. StarterDose.max + 1) {
        view.game.keepCompound(starterDose(view.content.pharmacy.starter.genome, cast(StarterDose) which).molecule, 0, DOSES_HELD);
    }
    foreach (which; 0 .. doses) {
        view.dose(cast(StarterDose) which);
        view.wait(DOSE_APART_SECONDS);
    }
    chooseCompound(view.game, 1);
    view.game.openAdded(&buildBody);
    view.step();
}

enum double DOSED_SECONDS = 8;

void dosed(ref Script view) {
    view.dose(StarterDose.opensMist);
    view.wait(DOSED_SECONDS);
    lookingHere!SEEN_PITCH(view);
}

void lensPanel(alias cut)(ref Script view) {
    placeLensPanel(view, cut(view));
}

bool setAhead(ref Script view, Stack block) {
    view.game.inventory.slots[0] = block;
    view.material(1);
    view.step();
    bool isPlaced = view.placeBlock();
    view.step();
    return isPlaced;
}

struct RowSeen {
    double turn;
    double pitch;
    double lookPitch;
    float back;
}

void rowOf(ref Script view, const(Stack)[] row, RowSeen seen) {
    onPlane(view);
    view.game.rules = Rules.creative;
    view.look(degrees(-seen.turn * (row.length - 1) / 2), degrees(seen.pitch));
    foreach (index, block; row) {
        view.check(setAhead(view, block), "block %zu of the row was not set down", index + 1);
        view.look(degrees(seen.turn), degrees(0));
    }
    lookAlong(view, row.length, seen);
}

void lookAlong(ref Script view, size_t length, RowSeen seen) {
    view.look(degrees(-seen.turn * (length + 1) / 2), degrees(seen.lookPitch - seen.pitch));
    view.mode(MovementMode.noclip);
    noclip(view, seen.back, Key.back);
    view.step();
}

Stack[N] singles(size_t N)(Material[N] blocks) {
    Stack[N] made;
    foreach (index, block; blocks) {
        made[index] = Stack(itemOf(block), 1);
    }
    return made;
}

enum RowSeen LAMP_ROW = RowSeen(22, 50, 25, 0.15f);
enum RowSeen GRAIN_ROW = RowSeen(22, 50, 35, 0.06f);
enum RowSeen SAMPLE_ROW = RowSeen(26, 38, 25, 0.03f);
enum RowSeen FINISH_ROW = RowSeen(26, FINISH_PITCH, 23, 0.05f);
enum RowSeen STOCK_ROW = RowSeen(15, 20, 10, 0);

void lampDaylight(ref Script view) {
    Material[3] blocks = [view.base.marble, view.base.sunlight, view.base.firedBrick];
    rowOf(view, singles(blocks)[], LAMP_ROW);
}

void stoneSamples(ref Script view) {
    Material[5] blocks = [view.base.marble, view.base.granite, view.base.slate, view.base.sandstone, view.base.basalt];
    rowOf(view, singles(blocks)[], SAMPLE_ROW);
}

void grownSamples(ref Script view) {
    Material[5] blocks = [view.base.oakLog, view.base.woodPlanks, view.base.oakLeaves, view.base.grass, view.base.gravel];
    rowOf(view, singles(blocks)[], SAMPLE_ROW);
}

void stockView(ref Script view) {
    Stack[STOCKED_SLOTS] stocked = view.game.inventory.slots[0 .. STOCKED_SLOTS];
    rowOf(view, stocked[], STOCK_ROW);
}

void grainRow(ref Script view) {
    Material[3] blocks = [view.base.marble, view.base.marble, view.base.marble];
    rowOf(view, singles(blocks)[], GRAIN_ROW);
}

void grainRowEdited(ref Script view) {
    onPlane(view);
    view.game.rules = Rules.creative;
    Stack marble = Stack(itemOf(view.base.marble), 1);
    view.look(degrees(-GRAIN_ROW.turn), degrees(GRAIN_ROW.pitch));
    foreach (_; 0 .. 2) {
        setAhead(view, marble);
        view.look(degrees(GRAIN_ROW.turn), degrees(0));
    }
    setAhead(view, marble);
    view.check(view.breakBlock(), "the last block of the row was not broken");
    view.step();
    view.check(setAhead(view, marble), "the last block of the row was not placed again");
    view.look(degrees(GRAIN_ROW.turn), degrees(0));
    lookAlong(view, 3, GRAIN_ROW);
}

ubyte makeOf(ref const Script view, Material block) {
    return view.game.loaded.materials.laid.ptr[block.id].make;
}

void finishView(ref Script view) {
    ubyte birch = makeOf(view, view.base.birchPlanks);
    ubyte cherry = makeOf(view, view.base.cherryPlanks);
    Finish[4] finishes = [Finish(USUAL_MAKE, UNDYED), Finish(birch, UNDYED), Finish(cherry, UNDYED), Finish(USUAL_MAKE, 1)];
    Stack[4] planks;
    foreach (index, finish; finishes) {
        planks[index] = Stack.ofFinish(itemOf(view.base.woodPlanks), 1, finish);
    }
    rowOf(view, planks[], FINISH_ROW);
    holdDyes(view, itemOf(view.base.carpet));
}

void holdDyes(ref Script view, Item item) {
    foreach (index; 0 .. view.game.loaded.materials.dyePlaces.length) {
        view.game.inventory.slots[index] = Stack.ofFinish(item, 1, Finish(USUAL_MAKE, cast(ubyte)(index + 1)));
    }
    view.step();
}

enum float EYE_TURNED = 2;

void dyeView(ref Script view) {
    Material[4] pigments = [view.base.berries, view.base.moss, view.base.rockglow, view.base.manyheadBud];
    Stack[4] bricks;
    foreach (index, ref brick; bricks) {
        brick = Stack.ofFinish(itemOf(view.base.limeBrick), 1, Finish(USUAL_MAKE, view.game.loaded.materials.dyeOf.ptr[pigments[index].id]));
    }
    rowOf(view, bricks[], FINISH_ROW);
    holdDyes(view, view.wares.dye);
}

void turnEye(ref Script view) {
    foreach (channel; [Channel.firstEyeFourth, Channel.secondEyeFifth]) {
        view.game.dialed[channel] = Ratio(EYE_TURNED);
    }
    foreach (channel; [Channel.firstEyeRed, Channel.secondEyeGreen]) {
        view.game.dialed[channel] = Ratio(-1);
    }
    view.step();
}

void eyeTurned(alias scene)(ref Script view) {
    scene(view);
    turnEye(view);
}

alias dyeTurnedView = eyeTurned!dyeView;

enum double FIXTURE_TURN = 60;
enum double FIXTURE_PITCH = 40;
enum float FIXTURES_BACK = 1.5f;

void minimapFixtures(ref Script view) {
    onPlane(view);
    view.look(degrees(0), degrees(FIXTURE_PITCH));
    foreach (fixture; [view.blocks.workbench, view.blocks.chest]) {
        setAhead(view, Stack(itemOf(fixture), 1));
        view.look(degrees(FIXTURE_TURN), degrees(0));
    }
    view.look(degrees(0), degrees(-FIXTURE_PITCH));
    view.mode(MovementMode.noclip);
    noclip(view, FIXTURES_BACK, Key.back);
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

enum uint FIRST_PACK_SLOT = HOTBAR_SLOTS;
enum uint STATION_SLOT = HOTBAR_SLOTS - 1;
enum double AHEAD_PITCH = 30;
immutable Lineage[3] BUNDLED_STRAINS = [Lineage([0x1A2B, 0x3C4D, 0x5E6F, 0x7081]), Lineage([0x9F3E, 0x2D1C, 0x4B5A, 0x6978]), Lineage([0x8877, 0x6655, 0x4433, 0x2211])];
immutable uint[3] BUNDLED_COUNTS = [4, 2, 1];

Stack living(Material plant, uint count, Lineage genes) {
    return Stack.ofLiving(itemOf(plant), count, genes, GROUND_BRED);
}

void bundle(ref Script view) {
    onPlane(view);
    Stack flowers;
    foreach (index, genes; BUNDLED_STRAINS) {
        Stack run = living(view.base.flower, BUNDLED_COUNTS[index], genes);
        run.pourInto(flowers);
    }
    view.game.inventory.slots[0] = flowers;
    view.game.inventory.slots[FIRST_PACK_SLOT] = flowers;
    view.material(1);
    view.open(Screen.inventory);
    view.hover(UiKind.slot, FIRST_PACK_SLOT);
}

void stationPlaced(ref Script view, Material station) {
    view.plane(degrees(0));
    view.step();
    view.game.inventory.slots[STATION_SLOT] = Stack(itemOf(station), 1);
    view.material(STATION_SLOT + 1);
    view.look(degrees(0), degrees(AHEAD_PITCH));
    view.placeBlock();
}

void benchView(ref Script view) {
    stationPlaced(view, view.content.laid.labs.bench);
    view.game.inventory.slots[FIRST_PACK_SLOT] = living(view.base.flower, 3, BUNDLED_STRAINS[0]);
    view.game.inventory.slots[FIRST_PACK_SLOT + 1] = living(view.base.fern, 2, BUNDLED_STRAINS[1]);
    view.interact();
    view.step();
}

void plantScan(ref Script view) {
    stationPlaced(view, view.base.flower);
    view.step();
}

enum double COLLECTOR_WAIT_SECONDS = 40;

void collectorView(ref Script view) {
    stationPlaced(view, view.content.laid.labs.collector);
    view.wait(COLLECTOR_WAIT_SECONDS);
    view.interact();
    view.step();
}

void workbenchView(ref Script view) {
    stationPlaced(view, view.blocks.workbench);
    view.game.inventory = Inventory.init;
    view.game.store(Stack(itemOf(view.base.oakLog), 3));
    view.game.store(Stack(itemOf(view.base.granite), 9));
    view.interact();
    view.game.craft(recipeOf(view, view.wares.stonePickaxe, itemOf(view.base.granite)));
    view.step();
}

void keepCompounds(ref Script view) {
    uint drops = dropsFor(ruleDoing(view, Reaction.press).extract);
    foreach (which; 0 .. StarterDose.max + 1) {
        view.game.keepCompound(starterDose(view.content.pharmacy.starter.genome, cast(StarterDose) which).molecule, drops * (which + 1), which);
    }
    view.game.apply(acting(&chooseCompound, 1), Click.primary);
}

void labView(ref Script view) {
    view.game.store(assayKit(view));
    view.game.store(Stack(ruleDoing(view, Reaction.oxidize).reagent, 2));
    view.game.store(Stack(itemOf(view.base.sulfur), 3));
    stationPlaced(view, view.content.laid.labs.lab);
    view.interact();
    keepCompounds(view);
    view.step();
}

void pressView(ref Script view) {
    view.game.store(assayKit(view));
    view.game.inventory.slots[FIRST_PACK_SLOT] = living(view.base.oakLeaves, 4, BUNDLED_STRAINS[2]);
    stationPlaced(view, view.content.laid.labs.press);
    view.interact();
    keepCompounds(view);
    view.step();
}

void inventoryView(ref Script view) {
    view.plane(degrees(0));
    view.look(degrees(0), degrees(AHEAD_PITCH));
    view.step();
    view.breakBlock();
    view.open(Screen.inventory);
    view.step();
}

void starterView(ref Script view) {
    view.game.inventory = Inventory.init;
    lookingHere!SEEN_PITCH(view);
}

void recipeTipView(ref Script view) {
    view.game.inventory = Inventory.init;
    view.game.store(Stack(itemOf(view.base.oakLog), 6));
    view.game.store(Stack(itemOf(view.base.sand), 5));
    view.open(Screen.inventory);
    view.hover(UiKind.craft, workbenchRecipe(view));
    lookingHere!SEEN_PITCH(view);
}

void craftingView(ref Script view) {
    view.game.inventory = Inventory.init;
    view.game.store(Stack(itemOf(view.base.oakLog), 6));
    view.game.store(Stack(itemOf(view.base.sand), 5));
    view.game.store(Stack(itemOf(view.base.ironOre), 2));
    view.game.craft(planksRecipe(view));
    view.open(Screen.inventory);
    lookingHere!SEEN_PITCH(view);
}

enum double MINING_WAIT_SECONDS = 0.4;

void miningView(ref Script view) {
    view.plane(degrees(0));
    view.game.inventory = Inventory.init;
    view.look(degrees(0), degrees(AHEAD_PITCH));
    view.hold(Key.mine);
    view.wait(MINING_WAIT_SECONDS);
}

enum float FLORA_RISE = 0.1f;
enum float FLORA_BACK = 0.5f;
enum double FLORA_PITCH = 15;
enum uint FLORA_RINGS = 6;

void floraView(alias plant)(ref Script view) {
    view.mode(MovementMode.noclip);
    view.wait(SETTLE_SECONDS);
    Material wanted = plant(view);
    Maybe!Position found = walk.ensureNearest(view, view.game.characterState.position, wanted, FLORA_RINGS);
    checkFound(view, found.exists, wanted);
    if (found.exists) {
        view.game.placeAt(found.value, Length(0));
        noclip(view, FLORA_RISE, Key.jump);
        noclip(view, FLORA_BACK, Key.back);
        view.look(degrees(0), degrees(FLORA_PITCH));
    }
    view.wait(SETTLE_SECONDS);
}

enum double SIGN_TURN = 30;
enum float SIGN_BACK = 0.04f;
immutable string[2] VIEWED_WORDS = [WORDS_WRITTEN, "Closed"];

void signView(ref Script view) {
    onPlane(view);
    foreach (words; VIEWED_WORDS) {
        if (setSign(view).exists) {
            writeOn(view, words);
        }
        view.look(degrees(SIGN_TURN), degrees(-SIGN_PITCH));
    }
    view.look(degrees(-1.5 * SIGN_TURN), degrees(SIGN_PITCH / 2));
    view.mode(MovementMode.noclip);
    noclip(view, SIGN_BACK, Key.back);
    view.wait(1);
}

enum double SIGNALS_SETTLE_SECONDS = 0.2;

void signalsView(ref Script view) {
    view.plane(degrees(0));
    view.step();
    view.look(degrees(0), degrees(AHEAD_PITCH));
    Maybe!Placement spot = view.game.world.placementTarget();
    view.check(spot.exists && put(view, spot.value, view.blocks.logicBlock), "the logic block was not set down");
    if (!view.isFailed) {
        foreach (block; [view.blocks.thinWire, view.blocks.leverOn]) {
            Maybe!Placement beside = openBeside(view, spot.value);
            view.check(beside.exists && put(view, beside.value, block), "there is no room beside the logic block");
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
}

enum float CIRCUIT_RISE = 0.25f;
enum float CIRCUIT_NEARER = 0.4f;
enum float CIRCUIT_ASIDE = 0.2f;

Position centerOf(ref Script view, BlockSpot spot) {
    return Position(spot.chunk.node, Motion!float.shiftTo(view.game.blockCenter(spot.chunk, spot.cell)));
}

void circuitView(BuiltIn which, double seconds)(ref Script view) {
    LaidCircuit laid = laidOnPlane(view, BUILT_IN_CIRCUITS[which].text);
    if (!view.isFailed) {
        turnAt(view, laid.levers.ptr[0]);
        view.wait(seconds);
        view.mode(MovementMode.noclip);
        noclip(view, CIRCUIT_RISE, Key.jump);
        aimAt(view, centerOf(view, laid.wire));
        noclip(view, CIRCUIT_NEARER, Key.forward);
        noclip(view, CIRCUIT_ASIDE, Key.right);
    }
    laid.release();
    view.step();
}

enum float BOARD_AWAY = 0.28f;
enum uint BOARD_STOCK = 9;
enum double BOARD_SECONDS = 1.75;
enum uint BOARD_JOIN_ROW = 4;
enum uint BOARD_LINE_ROW = 6;

struct Board {
    Placement corner;
    uint right;
    uint ahead;

    Placement at(ref Script view, uint across, uint along) const {
        return steppedBy(view, steppedBy(view, corner, right, across), ahead, along);
    }
}

Placement steppedBy(ref Script view, Placement from, uint side, uint steps) {
    Placement at = from;
    foreach (_; 0 .. steps) {
        Maybe!Held beside = view.game.heldBeside(at, DIRECTIONS[side]);
        if (beside.exists) {
            at = beside.value.at;
        }
    }
    return at;
}

void layWires(ref Script view, ref const Board board) {
    Material[5] wires = [view.blocks.thinWire, view.blocks.doubleWire, view.blocks.thickWire, view.blocks.dottedWire, view.blocks.coredWire];
    foreach (index, wire; wires) {
        uint across = cast(uint)(2 * index);
        foreach (along; 1 .. 4) {
            put(view, board.at(view, across, along), wire);
        }
        put(view, board.at(view, across + 1, 1), wire);
        put(view, board.at(view, across + 1, 2), wire);
    }
    put(view, board.at(view, 1, 3), wires[0]);
    put(view, board.at(view, 2, 2), wires[0]);
    put(view, board.at(view, 0, BOARD_JOIN_ROW), wires[0]);
    put(view, board.at(view, 1, BOARD_JOIN_ROW), wires[0]);
}

void wiresAndPipes(ref Script view) {
    onPlane(view);
    view.look(degrees(0), degrees(AHEAD_PITCH));
    view.step();
    Maybe!GraphCastHit hit = view.game.world.castCenterRay();
    view.check(hit.exists, "no ground lies ahead of the view");
    if (!view.isFailed) {
        uint up = hit.value.faceAxis;
        Board board = Board(Placement(hit.value.chunk, hit.value.voxelCoords), (up + 1) % 3, (up + 2) % 3);
        board.corner.coords[board.right] = 1;
        board.corner.coords[board.ahead] = 1;
        layWires(view, board);
        Material[7] line = [view.blocks.chest, view.blocks.pipeInlet, view.blocks.pipe, view.blocks.pipe, view.blocks.ironPipe, view.blocks.pipeOutlet, view.blocks.chest];
        foreach (index, piece; line) {
            put(view, board.at(view, cast(uint) index, BOARD_LINE_ROW), piece);
        }
        fillChest(view, spotOf(view.game, board.at(view, 0, BOARD_LINE_ROW)), itemOf(view.base.lava), BOARD_STOCK);
        Position over = centerOf(view, spotOf(view.game, board.at(view, 4, BOARD_JOIN_ROW)));
        view.wait(BOARD_SECONDS);
        view.mode(MovementMode.noclip);
        view.game.placeAt(over, Length(BOARD_AWAY));
        view.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES));
        view.step();
        view.check(view.game.pipes.parcels.length > 0, "nothing is in the pipes");
    }
}

enum float CLONE_VIEW_BACK = 0.22f;
enum float CLONE_NEAR_BACK = 0.13f;
enum float CLONE_AWAY = 1;
enum double CLONE_VIEW_PITCH = 8;
enum double CLONE_RECORDED_SECONDS = 1;
enum uint CLONE_POSE_TRIES = 240;
enum float CLONE_POSE_SHARE = 0.9f;
enum double CLONE_WORK_PITCH = 40;
enum double CHOPPING_VIEW_SECONDS = 0.25;

void cloneSeen(double yaw, float back)(ref Script view) {
    onPlane(view);
    view.game.toggleRecording();
    view.wait(CLONE_RECORDED_SECONDS);
    view.game.toggleRecording();
    view.mode(MovementMode.noclip);
    view.look(degrees(yaw), degrees(0));
    noclip(view, back, Key.back);
    view.look(degrees(0), degrees(CLONE_VIEW_PITCH));
    view.step();
}

alias cloneFigureView = cloneSeen!(0, CLONE_VIEW_BACK);
alias cloneTurned(double yaw) = cloneSeen!(yaw, CLONE_NEAR_BACK);

void watchRecorded(ref Script view, float halfway) {
    view.game.toggleRecording();
    view.mode(MovementMode.noclip);
    noclip(view, halfway, Key.back);
    view.look(degrees(90), degrees(0));
    noclip(view, CLONE_NEAR_BACK, Key.back);
    view.look(degrees(0), degrees(CLONE_VIEW_PITCH));
}

void waitForPose(alias isPosed)(ref Script view) {
    uint tries = 0;
    while (tries < CLONE_POSE_TRIES && !isPosed(view)) {
        view.step();
        tries += 1;
    }
    view.check(tries < CLONE_POSE_TRIES, "the clone never took the pose looked for");
}

bool isStriding(ref Script view) {
    return view.game.clones.ptr[0].gait.swing() > CLONE_POSE_SHARE * STRIDE_SWING && view.game.clones.ptr[0].frame > view.game.clones.ptr[0].tape.frames.length / 3;
}

bool isReaching(ref Script view) {
    return view.game.clones.ptr[0].gait.arm == ArmWork.reaching;
}

void cloneStridingView(ref Script view) {
    onPlane(view);
    view.game.toggleRecording();
    view.press(CLONE_RECORDED_SECONDS, Key.forward);
    watchRecorded(view, cast(float)(view.game.character.walkSpeed.value * CLONE_RECORDED_SECONDS / 2));
    waitForPose!isStriding(view);
}

void cloneMiningView(ref Script view) {
    onPlane(view);
    view.look(degrees(0), degrees(CLONE_WORK_PITCH));
    view.game.toggleRecording();
    view.press(CLONE_RECORDED_SECONDS, Key.mine);
    view.look(degrees(0), degrees(-CLONE_WORK_PITCH));
    watchRecorded(view, 0);
    view.wait(CHOPPING_VIEW_SECONDS);
    view.check(view.game.clones.ptr[0].gait.arm == ArmWork.mining, "the clone is not mining while it replays holding the break key");
}

void cloneUsingView(ref Script view) {
    onPlane(view);
    view.game.toggleRecording();
    view.wait(CLONE_RECORDED_SECONDS);
    view.look(degrees(0), degrees(CLONE_WORK_PITCH));
    view.game.store(Stack(itemOf(view.base.dirt), 1));
    view.material(1);
    view.step();
    view.check(view.placeBlock(), "could not put a block down while recording");
    view.wait(CLONE_RECORDED_SECONDS);
    view.look(degrees(0), degrees(-CLONE_WORK_PITCH));
    watchRecorded(view, 0);
    waitForPose!isReaching(view);
}

void cloneScreenView(ref Script view) {
    cloneFigureView(view);
    view.game.openClone(view.game.clones.ptr[0].id);
    view.step();
}

void cloneFarView(ref Script view) {
    cloneFigureView(view);
    noclip(view, CLONE_AWAY, Key.back);
    view.game.openClone(view.game.clones.ptr[0].id);
    view.step();
}

void cloneListView(ref Script view) {
    cloneFigureView(view);
    view.game.openScreen(Screen.clones);
    view.step();
}
