module app.scripts.ui;

import app.script : Script, degrees, materialNamed, named, recipeNamed;
import app.scripts.areamap : longHistory;
import app.scripts.areas : longestAreaPath;
import app.scripts.claims : Measure, Topic, claim, link, titleOf;
import app.scripts.journal : longJournal;
import app.scripts.mapkeys : clickAt, spotActing;
import app.scripts.tests : AHEAD_DEGREES, Bench, LEAST_FREE_FRACTION, MENU_HEIGHT, MENU_WIDTH, SCREEN_SIZES, benchUnder, largestDifference, measureFit, overlappingControls, writeLine;
import walk = app.scripts.walk;
import base.array : Array;
import base.bits : Bits;
import base.maybe : Maybe, MaybeIndex;
import base.stdio : printed;
import base.units : Ratio;
import client.sights : sightCount;
import client.structures : StructureProblem;
import common.character.controller : MovementMode;
import common.material : materialCount;
import common.perception : Channel, presetNamed;
import common.position : Position;
import contract.material : Material;
import contract.registry : Choices, Parameter;
import geometry.cube : Cell;
import plugins.crafting.crafting : HAND, IdSet, Station;
import plugins.crafting.inventory : Cycle, HOTBAR_SLOTS, Inventory, SLOT_COUNT, STACK_LIMIT, Stack;
import plugins.crafting.items : Item, ItemKind, itemAt, itemCount;
import plugins.game.altars : offerAtAltar;
import plugins.game.areas : AreaId, AreaPath, Finding, MapPlace = Place, Toast;
import plugins.game.around : BlockSpot;
import plugins.game.bindings : ACTIONS, Action, Rules;
import plugins.game.chat : CHAT;
import plugins.game.cheats : BUILT_IN_CHEATS, CheatSection;
import plugins.game.clicks : HudClick, Pressed, clickHud, pointHud;
import plugins.game.clones : toggleRecording;
import plugins.game.clonescreen : buildSpoolEditor;
import plugins.game.config : ClientConfig;
import plugins.game.craftable : CRAFTABLE, Craftable, Listing, listingsAt, standingOf;
import plugins.game.game : ChunkSupply, Game, MOST_NOTES;
import plugins.game.guide : QUESTS,TEXT_CAPACITY, currentQuest, showItem, showPage, withKeys;
import plugins.game.hud : Box, COLUMN_COUNT, Column, Hud, LINE_CAPACITY, Panel;
import plugins.game.icons : Icon, iconOf;
import plugins.game.input : Controls, ESCAPE_KEY, Request;
import plugins.game.itemscreen : clearTrash, miningLine;
import plugins.game.keys : FrameInput, Key, KeyStroke;
import plugins.game.mapabout : aboutArea;
import plugins.game.mapgraph : markPlace, renameMark, unmark, visitMark;
import plugins.game.markers : buildMarkers;
import plugins.game.marks : START_MARK, toggleMark;
import plugins.game.menuscreen : unfold;
import plugins.game.mining : highestMiningTier, toolFor;
import plugins.game.names : NAME_CAPACITY, itemName;
import plugins.game.naming : Label;
import plugins.game.notes : NoteKind, describe;
import plugins.game.restart : pickWorldName, restartGame, worldgenOf;
import plugins.game.save : Remap, Writer;
import plugins.game.screens : ScreenBuild, isAddedShown, linkOf, openLinked;
import plugins.game.senses : toggleSense;
import plugins.game.session : SaveStore, Saved, SessionHooks, WorldFlow;
import plugins.game.signals : keepSignalBlock;
import plugins.game.signalscreen : buildSignalScreen;
import plugins.game.slots : moveOneAt, sortOf;
import plugins.game.spinning : buildSpinControl;
import plugins.game.storage : Chest, buildChest;
import plugins.game.surroundings : surroundingRows;
import plugins.game.turning : restingForm;
import plugins.game.ui : Click, Screen, UiAction, UiKind;
import plugins.game.visited : ABOUT_COLUMNS;
import plugins.game.widgets : TOLD_CAPACITY, actOn;
import plugins.game.worldmenu : MOST_CHOICES, MenuStage, PickKind, SaveName, Unfolded, WorldPick;
import plugins.pharmacology.air : GAS_MOLECULES;
import plugins.pharmacology.compounds : chooseCompound, compoundIndexOf, keepCompound, moleculeName;
import plugins.pharmacology.doses : consume, doseOf, dosesHeld;
import plugins.pharmacology.eating : mixtureText;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.molecule : Molecule, rotated;
import plugins.pharmacology.organism : Dose;
import plugins.pharmacology.panels : acting, compoundTold, buildBench, buildBody, buildCatalog, buildCollector;
import plugins.pharmacology.player : BODY, toggleReceptors;
import plugins.pharmacology.search : FoundCompound, gatherCompounds, isFoundBy, isWithinText, takeFound;
import plugins.pharmacology.state : ReceptorsShown, ShapeFilter, chosenCompound, compounds, organism, pharma, pharmacy;
import plugins.pharmacology.wild : Mixture;

enum uint CHAT_POSTED = 10;
immutable ScreenBuild[8] ADDED_SCREENS = [&buildSpinControl, &buildSignalScreen, &buildSpoolEditor, &buildChest, &buildBench, &buildCollector, &buildCatalog, &buildBody];

void uiChat(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.chat.clear();
    foreach (index; 0 .. CHAT_POSTED) {
        char[LINE_CAPACITY] buffer;
        world.game.write(0, printed(buffer[], "message %u", index));
        world.step();
    }
    size_t kept = world.game.chat.length;
    char[LINE_CAPACITY] firstBuffer;
    const(char)[] first = describe(world.game, world.game.chat.ptr[0], firstBuffer[]);
    Writer writer;
    CHAT.write(world.game, writer);
    world.game.chat.clear();
    Remap remap;
    CHAT.read(world.game, writer.bytes.slice(), remap);
    writer.bytes.release();
    char[LINE_CAPACITY] backBuffer;
    const(char)[] back = describe(world.game, world.game.chat.ptr[0], backBuffer[]);
    world.claim(Topic.screens, "Every message is kept, not only the few shown at once.", kept == CHAT_POSTED && CHAT_POSTED > MOST_NOTES, Measure.of("posted", CHAT_POSTED), Measure.of("kept", kept), Measure.of("shown at once", MOST_NOTES));
    world.link(Topic.saves, Topic.screens, "The messages are in the save: read back, the first says what it said.", world.game.chat.length == kept && back == first, Measure.of("read back", world.game.chat.length));
    longJournal(world);
    world.game.openScreen(Screen.journal);
    Hud hud;
    Controls controls = Controls.make(world.game.linkage.extras);
    uint broken = 0;
    measureFit(world, hud, controls, broken);
    uint pages = measurePages(world, hud, controls, broken);
    world.claim(Topic.screens, "The journal is one view that fits at every size: quests, what was noticed, earned and reached, and the messages, scrolled through to their ends.", broken == 0 && pages > 0, Measure.of("messages", world.game.chat.length), Measure.of("pages scrolled at all sizes", pages), Measure.of("that overran", broken));
    hud.release();
    world.game.closeScreen();
}

uint questNamed(ref Script world, const(char)[] name) {
    uint quest = 0;
    while (quest < world.game.tables.guide.quests.length && world.game.tables.guide.quests.ptr[quest].name != name) {
        quest += 1;
    }
    return quest;
}

void questSignals(ref Script world) {
    Bench bench = benchUnder(world);
    uint lever = questNamed(world, "game:quest-lever");
    world.check(lever < world.game.tables.guide.quests.length, "no quest asks for a lever");
    if (!world.isFailed) {
        bool before = world.game.questsDone.has(lever);
        bench.set(world, Cell(1, 3, 3), "game:lever");
        world.claim(Topic.learning, "Quests follow the systems of the wiki: setting a lever down meets the signals quest that asks for one.", !before && world.game.questsDone.has(lever), Measure.of("quest", world.game.tables.guide.quests.ptr[lever].topic));
    }
}

Maybe!UiAction hotspotFor(ref const Hud hud, UiAction wanted) {
    size_t index = 0;
    while (index < hud.hotspots.length && hud.hotspots.ptr[index].action != wanted) {
        index += 1;
    }
    if (index < hud.hotspots.length) {
        return Maybe!UiAction.of(hud.hotspots.ptr[index].action);
    } else {
        return Maybe!UiAction.init;
    }
}

Maybe!UiAction opening(ref const Hud hud, Screen screen) {
    UiAction wanted = {kind: UiKind.open, index: screen};
    return hotspotFor(hud, wanted);
}

bool clickFor(ref Script world, ref Hud hud, ref const Controls controls, UiAction wanted) {
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Maybe!UiAction found = hotspotFor(hud, wanted);
    if (found.exists) {
        world.game.apply(found.value, Click.primary);
    }
    return found.exists;
}

enum uint BODY_TEST_DOSES = 3;

void uiBody(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Hud hud;
    Controls controls = Controls.make(world.game.linkage.extras);
    UiAction closing = {kind: UiKind.close};
    UiAction toInventory = {kind: UiKind.open, index: Screen.inventory};
    world.game.openScreen(Screen.inventory);
    bool linked = clickFor(world, hud, controls, actOn(&openLinked, linkOf(world.game, &buildBody).value)) && isAddedShown(world.game, &buildBody);
    bool back = clickFor(world, hud, controls, toInventory) && world.game.screen == Screen.inventory;
    clickFor(world, hud, controls, actOn(&openLinked, linkOf(world.game, &buildBody).value));
    bool closed = clickFor(world, hud, controls, closing) && world.game.screen == Screen.none;
    world.claim(Topic.screens, "The inventory has a button that opens the body screen, the body screen has one that turns back to the inventory, and its close button closes it.", linked && back && closed);
    Molecule molecule = world.game.pharmacy.starter.doses.ptr[0].molecule;
    world.game.openAdded(&buildBody);
    bool folded = pharma(world.game).receptorsShown == ReceptorsShown.none;
    bool unfolded = clickFor(world, hud, controls, acting(&toggleReceptors, 0)) && pharma(world.game).receptorsShown == ReceptorsShown.all;
    world.claim(Topic.screens, "The body screen opens on how the body feels and what is in it, and its receptors, signals and enzymes unfold with a click.", folded && unfolded);
    world.game.closeScreen();
    world.game.rules = Rules.survival;
    char[TOLD_CAPACITY] before;
    char[TOLD_CAPACITY] after;
    world.game.inventory.slots[0] = doseOf(world.game, molecule, 1);
    const(char)[] unknown = compoundTold(world.game, molecule.packed, before[]);
    consume(world.game);
    const(char)[] known = compoundTold(world.game, molecule.packed, after[]);
    world.claim(Topic.screens, "A dose tells what it does once one has been taken, and not before.", isWithinText("do not know", unknown) && isWithinText("What it does", known), Measure.of("told after", known));
    hud.release();
}

enum uint MOST_ABOUT_ROWS = 400;
enum uint MOST_SURROUNDING_ROWS = 8;
enum uint LEAST_SURROUNDING_ROWS = 5;
enum double AREA_SETTLED_SECONDS = 1.5;

uint aboutRowsOf(ref Script world, ref Hud hud, AreaId area) {
    Panel panel = Panel(0, 0, hud.rowHeight(), hud.columns(ABOUT_COLUMNS), MOST_ABOUT_ROWS);
    aboutArea(hud, world.game, panel, area);
    return MOST_ABOUT_ROWS - panel.left;
}

void uiSurroundings(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.wait(AREA_SETTLED_SECONDS);
    Hud hud;
    Controls controls = Controls.make(world.game.linkage.extras);
    world.game.openScreen(Screen.map);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Maybe!AreaId here = world.game.areas.current.leaf();
    world.check(here.exists, "a second and a half after the start the body is in no area");
    if (!world.isFailed) {
        uint withBody = aboutRowsOf(world, hud, here.value);
        Panel alone = Panel(0, 0, hud.rowHeight(), hud.columns(ABOUT_COLUMNS), MOST_ABOUT_ROWS);
        surroundingRows(hud, world.game, alone);
        uint surroundings = MOST_ABOUT_ROWS - alone.left;
        AreaPath kept = world.game.areas.current;
        world.game.areas.current = AreaPath.init;
        uint away = aboutRowsOf(world, hud, here.value);
        world.game.areas.current = kept;
        world.claim(Topic.screens, "The map's panel tells the climate, the air and what grows best about the place the body stands in, in eight lines or fewer of the panel, and tells them about no other place.", surroundings >= LEAST_SURROUNDING_ROWS && surroundings <= MOST_SURROUNDING_ROWS && withBody == away + 1 + surroundings, Measure.of("rows about the surroundings", surroundings), Measure.of("rows about the place with the body in it", withBody), Measure.of("with the body elsewhere", away));
    }
    hud.release();
}

void uiKeys(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Controls controls = Controls.make(world.game.linkage.extras);
    string inventory = ACTIONS[Action.inventory].key;
    string body = BODY.info.key;
    controls.keyDown(world.game, inventory, KeyStroke.first);
    bool opened = world.game.screen == Screen.inventory;
    controls.keyDown(world.game, body, KeyStroke.first);
    bool toBody = isAddedShown(world.game, &buildBody);
    controls.keyDown(world.game, inventory, KeyStroke.first);
    bool backToInventory = world.game.screen == Screen.inventory;
    controls.keyDown(world.game, inventory, KeyStroke.first);
    bool closedByKey = world.game.screen == Screen.none;
    controls.keyDown(world.game, body, KeyStroke.first);
    bool bodyAlone = isAddedShown(world.game, &buildBody);
    controls.keyDown(world.game, body, KeyStroke.first);
    bool bodyClosed = world.game.screen == Screen.none;
    world.claim(Topic.screens, "The inventory's key opens and closes the inventory, the body's key opens and closes the body screen, and while one of the two is open the other's key turns it into the other.", opened && toBody && backToInventory && closedByKey && bodyAlone && bodyClosed);
    controls.keyDown(world.game, inventory, KeyStroke.first);
    controls.keyDown(world.game, ESCAPE_KEY, KeyStroke.first);
    controls.keyDown(world.game, ACTIONS[Action.journal].key, KeyStroke.first);
    bool journal = world.game.screen == Screen.journal;
    Request closed = controls.keyDown(world.game, ESCAPE_KEY, KeyStroke.first);
    Request asked = controls.keyDown(world.game, ESCAPE_KEY, KeyStroke.first);
    world.claim(Topic.screens, "Escape closes an open screen, and pressed again with none open, it asks for the menu.", journal && closed == Request.nothing && world.game.screen == Screen.none && asked == Request.menu);
    world.game.openScreen(Screen.menu);
    world.game.worlds.stage = MenuStage.opening;
    controls.keyDown(world.game, ESCAPE_KEY, KeyStroke.first);
    controls.keyDown(world.game, inventory, KeyStroke.first);
    UiAction closing = {kind: UiKind.close};
    world.game.apply(closing, Click.primary);
    bool kept = world.game.screen == Screen.menu;
    world.game.worlds.stage = MenuStage.playing;
    controls.keyDown(world.game, ESCAPE_KEY, KeyStroke.first);
    world.claim(Topic.screens, "The opening menu, with no world behind it, does not close to nothing; the menu over a world closes with Escape.", kept && world.game.screen == Screen.none);
}

enum double SCREEN_WALK_SECONDS = 1;
enum float SCREEN_DRIFT = 1e-3f;
enum uint PACK_SLOT = HOTBAR_SLOTS + 3;

void uiScreenHolds(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.open(Screen.inventory);
    float start = world.traveled().value;
    world.press(SCREEN_WALK_SECONDS, Key.forward);
    float walked = world.traveled().value - start;
    world.claim(Topic.screens, "The body stands still while the inventory is open, though a movement key is held.", walked < SCREEN_DRIFT, Measure.of("walked while it was open", walked));
    Stack first = world.game.inventory.slots[0];
    UiAction pick = {kind: UiKind.slot, index: 0};
    world.game.apply(pick, Click.primary);
    bool picked = world.game.inventory.slots[0].isEmpty && world.game.carried == first;
    UiAction drop = {kind: UiKind.slot, index: PACK_SLOT};
    world.game.apply(drop, Click.secondary);
    uint putOne = world.game.inventory.slots[PACK_SLOT].count;
    uint leftCarried = world.game.carried.count;
    UiAction closing = {kind: UiKind.close};
    world.game.apply(closing, Click.primary);
    world.claim(Topic.screens, "A click picks up a slot's stack, a right click puts one of what is carried into a slot, and closing the inventory puts back what is still carried.", picked && putOne == 1 && leftCarried == first.count - 1 && world.game.carried.isEmpty && world.game.inventory.countOf(first.item) == first.count, Measure.of("put by the right click", putOne), Measure.of("still carried", leftCarried), Measure.of("held after closing", world.game.inventory.countOf(first.item)), Measure.of("held before", first.count));
    walk.forward(world, SCREEN_WALK_SECONDS, LEAST_FREE_FRACTION);
    dragAndSort(world);
}

enum uint DRAGGED_SLOTS = 3;

void dragAndSort(ref Script world) {
    Item planks = world.game.named("base:wood-planks");
    Item dirt = world.game.named("base:dirt");
    world.game.inventory = Inventory.init;
    foreach (index; 0 .. DRAGGED_SLOTS) {
        world.game.inventory.slots[PACK_SLOT + index] = Stack(planks, index + 1);
    }
    world.game.openScreen(Screen.inventory);
    Hud hud;
    Controls controls = Controls.make(world.game.linkage.extras);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    foreach (index; 0 .. DRAGGED_SLOTS) {
        UiAction slot = {kind: UiKind.slot, index: PACK_SLOT + index};
        size_t spot = 0;
        while (spot < hud.hotspots.length && hud.hotspots.ptr[spot].action != slot) {
            spot += 1;
        }
        world.check(spot < hud.hotspots.length, "the inventory shows no slot %u", PACK_SLOT + index);
        if (!world.isFailed) {
            Box box = hud.hotspots.ptr[spot].box;
            pointHud(world.game, hud, box.x + box.w / 2, box.y + box.h / 2);
            if (index == 0) {
                clickHud(world.game, hud, controls, HudClick(Pressed.button, Click.quick));
            }
        }
    }
    uint left = 0;
    foreach (ref stack; world.game.inventory.slots[HOTBAR_SLOTS .. SLOT_COUNT]) {
        left += stack.count;
    }
    world.claim(Topic.screens, "Holding the button after a crouch click and drawing the pointer over more slots sends each of their stacks across.", left == 0 && world.game.inventory.countOf(planks) == 6, Measure.of("left in the pack", left));
    hud.letGo();
    world.game.inventory = Inventory.init;
    foreach (index; 0 .. DRAGGED_SLOTS) {
        world.game.inventory.slots[PACK_SLOT + 2 * index] = Stack(planks, index + 1);
        world.game.inventory.slots[PACK_SLOT + 2 * index + 1] = Stack(dirt, index + 1);
    }
    sortOf(world.game, UiKind.slot);
    uint stacks = 0;
    foreach (ref stack; world.game.inventory.slots[HOTBAR_SLOTS .. SLOT_COUNT]) {
        if (!stack.isEmpty) {
            stacks += 1;
        }
    }
    world.claim(Topic.screens, "Sorting the pack joins stacks of one thing and lines what is left up from its first slot.", stacks == 2 && !world.game.inventory.slots[HOTBAR_SLOTS].isEmpty && !world.game.inventory.slots[HOTBAR_SLOTS + 1].isEmpty && world.game.inventory.countOf(planks) == 6 && world.game.inventory.countOf(dirt) == 6, Measure.of("stacks after", stacks));
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[PACK_SLOT] = Stack(dirt, DRAGGED_SLOTS);
    UiAction pack = {kind: UiKind.slot, index: PACK_SLOT};
    moveOneAt(world.game, Maybe!UiAction.of(pack), Cycle.ahead);
    uint sent = world.game.inventory.slots[0].count;
    moveOneAt(world.game, Maybe!UiAction.of(pack), Cycle.back);
    world.claim(Topic.screens, "Turning the wheel over a stack sends one of it across, and turning it back brings one back.", sent == 1 && world.game.inventory.slots[0].isEmpty && world.game.inventory.slots[PACK_SLOT].count == DRAGGED_SLOTS, Measure.of("sent across", sent), Measure.of("in the stack after", world.game.inventory.slots[PACK_SLOT].count));
    hud.release();
    world.game.closeScreen();
    world.game.inventory.slots[0] = Stack(dirt, 1);
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    bool placed = world.placeBlock();
    world.claim(Topic.blocks, "When the last block in the hand is placed, more of the same comes up from the pack.", placed && world.game.inventory.slots[0] == Stack(dirt, DRAGGED_SLOTS) && world.game.inventory.slots[PACK_SLOT].isEmpty, Measure.of("in the hand after", world.game.inventory.slots[0].count));
}

void unfoldCheats(ref Script world) {
    foreach (section; 0 .. CheatSection.max + 1) {
        world.game.cheatsShown.set(cast(CheatSection) section);
    }
}

void uiCatalog(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    world.game.inventory = Inventory.init;
    Hud hud;
    Controls controls = Controls.make(world.game.linkage.extras);
    controls.keyDown(world.game, ACTIONS[Action.catalog].key, KeyStroke.first);
    bool byKey = world.game.screen == Screen.catalog;
    controls.keyDown(world.game, ACTIONS[Action.catalog].key, KeyStroke.first);
    bool closedByKey = world.game.screen == Screen.none;
    unfoldCheats(world);
    world.game.openScreen(Screen.cheats);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Maybe!UiAction button = opening(hud, Screen.catalog);
    if (button.exists) {
        world.game.apply(button.value, Click.primary);
    }
    bool byButton = world.game.screen == Screen.catalog;
    world.game.openScreen(Screen.inventory);
    UiAction toCatalog = {kind: UiKind.open, index: Screen.catalog};
    UiAction toInventory = {kind: UiKind.open, index: Screen.inventory};
    bool fromInventory = clickFor(world, hud, controls, toCatalog) && world.game.screen == Screen.catalog;
    bool backToInventory = clickFor(world, hud, controls, toInventory) && world.game.screen == Screen.inventory;
    world.game.rules = Rules.survival;
    bool inSurvival = clickFor(world, hud, controls, toCatalog);
    world.game.rules = Rules.creative;
    world.game.openScreen(Screen.catalog);
    world.claim(Topic.screens, "In creative the catalog is a screen of its own: its key opens and closes it, and buttons on the inventory and the cheats screen open it. In survival the inventory has no such button.", byKey && closedByKey && byButton && fromInventory && backToInventory && !inSurvival);
    Item lab = world.game.named("pharmacology:lab");
    UiAction take = {kind: UiKind.takeItem, index: lab.id};
    world.game.apply(take, Click.primary);
    world.check(world.game.screen == Screen.catalog && world.game.carried == Stack(lab, STACK_LIMIT), "the catalog gave %u of item %u, not a stack of labs", world.game.carried.count, world.game.carried.item.id);
    UiAction drop = {kind: UiKind.slot, index: PACK_SLOT};
    world.game.apply(drop, Click.primary);
    Item syringe = world.game.named("pharmacology:syringe");
    UiAction one = {kind: UiKind.takeItem, index: syringe.id};
    world.game.apply(one, Click.secondary);
    world.check(world.game.inventory.slots[PACK_SLOT] == Stack(lab, STACK_LIMIT) && world.game.carried == Stack(syringe, 1), "dropping the labs and taking one syringe left %u in the slot and %u carried", world.game.inventory.slots[PACK_SLOT].count, world.game.carried.count);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    uint offered = offeredScrolledThrough(world, hud, controls, UiKind.takeItem);
    Item water = world.game.named("base:water");
    UiAction drink = {kind: UiKind.takeItem, index: water.id};
    world.game.apply(drink, Click.primary);
    uint states = 0;
    foreach (id; 1 .. world.game.loaded.materials.materialCount()) {
        Material material = Material(cast(ubyte) id);
        if (world.game.tables.turning.restingForm(material) != material) {
            states += 1;
        }
    }
    world.claim(Topic.screens, "The creative catalog offers every block and every ware there is, fluids and hidden blocks among them, but no block that is only a state another block is in, such as a lever that is on, and no ware that exists only with a compound in it.", states > 0 && offered == world.game.crafting.items.itemCount() - 1 - states - world.game.tables.filledItems.length && world.game.carried == Stack(water, STACK_LIMIT), Measure.of("items offered", offered), Measure.of("items there are", world.game.crafting.items.itemCount() - 1), Measure.of("states among them", states), Measure.of("water taken", world.game.carried.count));
    uint unmarked = 0;
    foreach (index; 1 .. world.game.crafting.items.itemCount()) {
        if (iconOf(*world.game.tables, world.game.crafting.items.itemAt(index)) == Icon.none) {
            unmarked += 1;
        }
    }
    world.claim(Topic.screens, "Every block and every ware has an icon that tells its kind.", unmarked == 0, Measure.of("items", world.game.crafting.items.itemCount() - 1), Measure.of("without one", unmarked));
    hud.release();
}

void uiTrash(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Item planks = world.game.named("base:wood-planks");
    Stack thrown = Stack(planks, STACK_LIMIT);
    UiAction slot = {kind: UiKind.slot, index: 0};
    UiAction trash = {kind: UiKind.trashSlot};
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = thrown;
    world.game.openScreen(Screen.inventory);
    world.game.apply(slot, Click.primary);
    world.game.apply(trash, Click.primary);
    bool held = world.game.trash == thrown && world.game.carried.isEmpty && world.game.inventory.countOf(planks) == 0;
    world.game.apply(trash, Click.quick);
    uint back = world.game.inventory.countOf(planks);
    world.claim(Topic.screens, "What is put in the trash can be taken back out while the inventory is open.", held && back == STACK_LIMIT && world.game.trash.isEmpty, Measure.of("put in", thrown.count), Measure.of("taken back", back));
    world.game.apply(slot, Click.primary);
    world.game.apply(trash, Click.primary);
    world.game.apply(actOn(&clearTrash, 0), Click.primary);
    bool cleared = world.game.trash.isEmpty && world.game.inventory.countOf(planks) == 0 && world.game.screen == Screen.inventory;
    world.game.inventory.slots[0] = thrown;
    world.game.apply(slot, Click.primary);
    world.game.apply(trash, Click.primary);
    world.game.leaveScreen();
    bool closed = world.game.trash.isEmpty && world.game.inventory.countOf(planks) == 0;
    world.claim(Topic.screens, "What is in the trash is destroyed by the button beside it, and by closing the inventory.", cleared && closed, Measure.of("left after the button", cast(int) !cleared), Measure.of("left after closing", cast(int) !closed));
}

enum string SCENE_PICKED = "tower";

uint hotspotsOf(ref const Hud hud, UiKind kind) {
    uint count = 0;
    foreach (ref spot; hud.hotspots.slice()) {
        if (spot.action.kind == kind) {
            count += 1;
        }
    }
    return count;
}

uint offeredScrolledThrough(ref Script world, ref Hud hud, ref Controls controls, UiKind kind) {
    Bits seen;
    uint count = 0;
    uint below = 1;
    while (below > 0) {
        foreach (ref spot; hud.hotspots.slice()) {
            seen.cover(spot.action.index + 1);
            if (spot.action.kind == kind && !seen.has(spot.action.index)) {
                seen.set(spot.action.index);
                count += 1;
            }
        }
        below = hud.scrolled[Column.first].below;
        Box list = hud.scrolled[Column.first].box;
        hud.pointAt(list.x + list.w / 2, list.y + list.h / 2);
        hud.wheel(world.game, Cycle.ahead);
        hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    }
    seen.release();
    return count;
}

uint sceneNamed(ref Script world, const(char)[] name) {
    uint index = 0;
    while (index < world.game.plugins.sceneCount() && world.game.plugins.sceneNameAt(index) != name) {
        index += 1;
    }
    return index;
}

enum string DEFAULT_WORLD_NAME = "worlds";

void uiScenes(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Hud hud;
    Controls controls = Controls.make(world.game.linkage.extras);
    world.game.openScreen(Screen.newWorld);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    bool ready = world.game.worlds.picked.exists && pickWorldName(*world.game.plugins, world.game.worlds.picked.value) == DEFAULT_WORLD_NAME && !world.game.worlds.startAt.exists;
    world.claim(Topic.screens, "Opened, the new-world screen already has the default world picked at its normal start, and offers to start it; other worlds are folded away.", ready && hotspotsOf(hud, UiKind.startWorld) == 1 && hotspotsOf(hud, UiKind.pickWorld) == 0, Measure.of("start buttons", hotspotsOf(hud, UiKind.startWorld)), Measure.of("worlds shown before unfolding", hotspotsOf(hud, UiKind.pickWorld)));
    world.game.apply(actOn(&unfold, Unfolded.otherWorlds), Click.primary);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    uint worldsListed = hotspotsOf(hud, UiKind.pickWorld);
    uint scenesListed = hotspotsOf(hud, UiKind.pickScene);
    world.claim(Topic.screens, "A new world in survival may be any world and no scene.", worldsListed == world.game.plugins.worldCount() && scenesListed == 0, Measure.of("worlds listed", worldsListed), Measure.of("worlds registered", world.game.plugins.worldCount()), Measure.of("scenes listed", scenesListed));
    UiAction creative = {kind: UiKind.pickRules, index: Rules.creative};
    world.game.apply(creative, Click.primary);
    world.game.apply(actOn(&unfold, Unfolded.scenes), Click.primary);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    worldsListed = hotspotsOf(hud, UiKind.pickWorld);
    scenesListed = offeredScrolledThrough(world, hud, controls, UiKind.pickScene);
    world.claim(Topic.screens, "A new world in creative may also be any scene that has a title.", worldsListed == world.game.plugins.worldCount() && scenesListed == world.game.plugins.listedSceneCount(), Measure.of("worlds listed", worldsListed), Measure.of("scenes listed", scenesListed), Measure.of("scenes with a title", world.game.plugins.listedSceneCount()));
    uint scene = sceneNamed(world, SCENE_PICKED);
    world.check(scene < world.game.plugins.sceneCount(), "no debug structure is named %s", SCENE_PICKED.ptr);
    if (!world.isFailed) {
        UiAction pick = {kind: UiKind.pickScene, index: scene};
        world.game.apply(pick, Click.primary);
        hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
        uint offered = hotspotsOf(hud, UiKind.startWorld);
        StructureProblem problem = restartGame(world.game, worldgenOf(*world.game.plugins, world.game.worlds.picked.value));
        const(char)[] entered = world.game.world.graph.worldgen.structureName(world.game.loaded.palette);
        world.claim(Topic.screens, "Picking a scene offers to start it, and starting it puts the player in that structure alone.", offered == 1 && !problem.isPresent && entered == SCENE_PICKED, Measure.of("buttons that start the scene", offered));
        checkSceneChoices(world, hud, controls);
    }
    hud.release();
}

enum string SCENE_WITH_CHOICES = "stair";

void checkSceneChoices(ref Script world, ref Hud hud, ref Controls controls) {
    uint scene = sceneNamed(world, SCENE_WITH_CHOICES);
    world.check(scene < world.game.plugins.sceneCount(), "no debug structure is named %s", SCENE_WITH_CHOICES.ptr);
    if (!world.isFailed) {
        const(Parameter)[] parameters = world.game.plugins.sceneParametersAt(scene);
        uint choices = 0;
        foreach (ref parameter; parameters) {
            choices += cast(uint) parameter.choices.length;
        }
        world.game.openScreen(Screen.newWorld);
        UiAction creative = {kind: UiKind.pickRules, index: Rules.creative};
        world.game.apply(creative, Click.primary);
        UiAction pick = {kind: UiKind.pickScene, index: scene};
        world.game.apply(pick, Click.primary);
        hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
        uint offered = hotspotsOf(hud, UiKind.pickChoice);
        foreach (index, ref parameter; parameters) {
            UiAction last = {kind: UiKind.pickChoice, index: cast(uint)(index * MOST_CHOICES + parameter.choices.length - 1)};
            world.game.apply(last, Click.primary);
        }
        StructureProblem problem = restartGame(world.game, worldgenOf(*world.game.plugins, world.game.worlds.picked.value));
        Choices started = world.game.world.graph.worldgen.choices();
        uint kept = 0;
        foreach (index, ref parameter; parameters) {
            if (started.picked[index] == parameter.choices.length - 1) {
                kept += 1;
            }
        }
        world.claim(Topic.screens, "A scene that takes choices offers every one of them on the new world screen, and the scene starts with the ones picked.", parameters.length > 0 && offered == choices && !problem.isPresent && kept == parameters.length, Measure.of("choices offered", offered), Measure.of("choices the scene has", choices), Measure.of("picks the scene started with", kept));
    }
}

void noSaveNames(void* host, ref Array!SaveName names) {
}

size_t noSaveStart(void* host, SaveName name, ubyte[] into) {
    return 0;
}

Maybe!(Array!ubyte) noSave(void* host, SaveName name) {
    return Maybe!(Array!ubyte).init;
}

Saved keepNoSave(void* host, SaveName name, const(ubyte)[] bytes) {
    return Saved.absent;
}

void removeNoSave(void* host, SaveName name) {
}

void menuUnheard(void* host, MenuStage stage) {
}

void gameUnheard(void* host, ref const Game game) {
}

void problemUnheard(void* host, StructureProblem problem) {
}

void noteUnheard(void* host, NoteKind note) {
}

enum size_t CUT_SHORT_BYTES = 4;

Maybe!(Array!ubyte) cutShortSave(void* host, SaveName name) {
    Array!ubyte bytes;
    bytes.resize(CUT_SHORT_BYTES);
    return Maybe!(Array!ubyte).of(bytes);
}

struct MenuBuilt {
    size_t markers;
    size_t controls;
    Screen screen;
}

MenuBuilt buildMenuHud(ref Hud hud, ref const Game game, ref const Controls controls) {
    hud.buildMarkers(game);
    hud.build(game, controls, MENU_WIDTH, MENU_HEIGHT);
    return MenuBuilt(hud.markers.length, hud.hotspots.length, game.screen);
}

void uiStartMenu(ref Script world) {
    Game fresh = Game.make(world.game.world.graph.worldgen, ClientConfig.init.reach, world.game.plugins, world.game.linkage, world.game.world.streamer.workerCount);
    fresh.supply = ChunkSupply.onDemand;
    WorldFlow flow;
    flow.store = SaveStore(null, &noSaveNames, &noSaveStart, &noSave, &keepNoSave, &removeNoSave);
    flow.hooks = SessionHooks(null, &menuUnheard, &gameUnheard, &problemUnheard, &noteUnheard, &gameUnheard, &problemUnheard);
    fresh.rules = flow.rules;
    flow.listSaves(fresh);
    flow.openMenu(fresh, MenuStage.opening);
    Hud hud;
    Controls controls = Controls.make(world.game.linkage.extras);
    MenuBuilt opening = buildMenuHud(hud, fresh, controls);
    bool outside = !flow.isInWorld() && fresh.isOutsideWorld();
    world.claim(Topic.screens, "A game that has just started shows the start menu before any world has stepped: its controls are built and no markers are drawn, since no world is there to hold them.", outside && opening.screen == Screen.menu && opening.controls > 0 && opening.markers == 0, Measure.of("controls", opening.controls), Measure.of("markers", opening.markers), Measure.of("outside a world", cast(size_t) outside));
    flow.enterFresh(fresh, WorldPick(0, PickKind.world), Rules.survival);
    world.check(flow.isInWorld(), "the start menu's new world did not start");
    if (!world.isFailed) {
        fresh.step(FrameInput.init, world.timestep);
        buildMenuHud(hud, fresh, controls);
        flow.pause(fresh);
        MenuBuilt left = buildMenuHud(hud, fresh, controls);
        world.claim(Topic.screens, "Leaving a world for the menu after it has stepped shows the in-game menu: its controls are built and the game still counts itself in the world it left.", left.screen == Screen.menu && left.controls > 0 && flow.isInWorld() && !fresh.isOutsideWorld(), Measure.of("controls", left.controls), Measure.of("markers", left.markers));
    }
    WorldFlow refusing;
    refusing.store = SaveStore(null, &noSaveNames, &noSaveStart, &cutShortSave, &keepNoSave, &removeNoSave);
    StructureProblem refused = refusing.startFrom(fresh, SaveName.of("cut-short"));
    world.claim(Topic.saves, "A save that cannot be read is refused with the reason, and no world is started in its place.", refused.isPresent && !refusing.isInWorld(), Measure.of("refused", refused.isPresent), Measure.of("in a world", refusing.isInWorld()));
    hud.release();
    fresh.release();
}

enum float SEARCH_LEAK_SHARE = 0.3f;
enum uint SEARCH_TURN = 5;

void uiCompoundSearch(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    Array!FoundCompound found;
    gatherCompounds(world.game, found);
    uint living = 0;
    foreach (ref compound; found.slice()) {
        if (compound.madeBy != Material.none) {
            living += 1;
        }
    }
    world.check(living > 0, "nothing living here makes a compound the search can find");
    if (!world.isFailed) {
        FoundCompound wanted = found.ptr[found.length - 1];
        char[NAME_CAPACITY] storage;
        const(char)[] name = moleculeName(wanted.molecule, storage[]);
        foreach (letter; name[1 .. 4]) {
            world.game.search.append(letter);
        }
        uint matched = 0;
        uint wrong = 0;
        foreach (ref compound; found.slice()) {
            char[NAME_CAPACITY] other;
            bool named = isWithinText(world.game.search.slice(), moleculeName(compound.molecule, other[]));
            if (isFoundBy(world.game, compound.molecule) && named) {
                matched += 1;
            } else if (isFoundBy(world.game, compound.molecule) != named) {
                wrong += 1;
            }
        }
        world.claim(Topic.screens, "In creative the Body screen finds compounds by part of their name, among those held, the gases and what each living thing makes where you stand.", isFoundBy(world.game, wanted.molecule) && wrong == 0, Measure.of("candidates", found.length), Measure.of("made by living things here", living), Measure.of("matching the name", matched), Measure.of("shown against the name", wrong));
        world.game.search = Label.init;
        pharma(world.game).catalog.molecule = wanted.molecule.rotated(SEARCH_TURN);
        pharma(world.game).shape = ShapeFilter.drawn;
        uint shaped = 0;
        foreach (ref compound; found.slice()) {
            if (isFoundBy(world.game, compound.molecule)) {
                shaped += 1;
            }
        }
        world.claim(Topic.screens, "Searching by shape finds a compound whose pieces sit where the shape drawn at a book finder has them, however the drawing is turned.", isFoundBy(world.game, wanted.molecule) && shaped <= found.length, Measure.of("candidates", found.length), Measure.of("holding the shape", shaped));
        uint before = cast(uint) world.game.compounds.length;
        takeFound(world.game, cast(uint) found.length - 1);
        MaybeIndex!uint taken = compoundIndexOf(world.game, wanted.molecule);
        world.claim(Topic.screens, "Picking a found compound in creative gives doses of it.", taken.exists && dosesHeld(world.game, wanted.molecule) >= 1, Measure.of("compounds held before", before), Measure.of("after", world.game.compounds.length));
        Mixture mixed;
        mixed.add(found.ptr[0].molecule, 1 - SEARCH_LEAK_SHARE);
        mixed.add(wanted.molecule, SEARCH_LEAK_SHARE);
        char[LINE_CAPACITY] listed;
        const(char)[] text = mixtureText(world.game, mixed, listed[]);
        world.claim(Topic.screens, "Where the assay can tell, a living thing's compounds are each named with its share of what it makes.", isWithinText("70%", text) && isWithinText("30%", text) && isWithinText(name, text), Measure.of("shares listed", mixed.count));
    }
    found.release();
}

immutable Screen[11] FITTED_SCREENS = [Screen.none, Screen.inventory, Screen.catalog, Screen.journal, Screen.menu, Screen.controls, Screen.newWorld, Screen.cheats, Screen.map, Screen.clones, Screen.senses];

uint measurePages(ref Script world, ref Hud hud, ref Controls controls, ref uint broken) {
    uint pages = 0;
    foreach (size; SCREEN_SIZES) {
        hud.build(world.game, controls, size[0], size[1]);
        foreach (column; 0 .. COLUMN_COUNT) {
            while (hud.scrolled[column].below > 0 && !world.isFailed) {
                Box shown = hud.scrolled[column].box;
                hud.pointAt(shown.x + shown.w / 2, shown.y + shown.h / 2);
                hud.scroll(Cycle.ahead);
                hud.build(world.game, controls, size[0], size[1]);
                pages += 1;
                if (hud.overruns.cuts > 0 || hud.overruns.strays > 0 || overlappingControls(hud) > 0 || hud.overruns.semicolons > 0) {
                    broken += 1;
                    world.fail("screen %u column %u scrolled by %u rows at %ux%u: %u texts cut (first: %s), %u points off the window, %u texts with a semicolon (first: %s)", cast(uint) world.game.screen, column, hud.scrolled[column].above, size[0], size[1], hud.overruns.cuts, hud.overruns.first.ptr, hud.overruns.strays, hud.overruns.semicolons, hud.overruns.punctuated.ptr);
                }
            }
        }
    }
    return pages;
}

enum double BODY_FILL_SECONDS = 3;

void fillBody(ref Script world) {
    foreach (ref given; world.game.pharmacy.starter.doses.slice()) {
        world.game.organism.dose(given);
        world.game.keepCompound(given.molecule, 0, BODY_TEST_DOSES);
    }
    foreach (gas; GAS_MOLECULES) {
        world.game.organism.dose(Dose(gas, Ratio(1), Route.inhaled));
        world.game.keepCompound(gas, 0, BODY_TEST_DOSES);
    }
    chooseCompound(world.game, 0);
    pharma(world.game).receptorsShown = ReceptorsShown.all;
    world.wait(BODY_FILL_SECONDS);
}

void uiFits(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.press(1, Key.forward);
    world.game.toggleMark();
    world.game.toggleRecording();
    world.wait(1);
    world.game.toggleRecording();
    world.game.rules = Rules.creative;
    longHistory(world.game);
    longJournal(world);
    Hud hud;
    Controls controls = Controls.make(world.game.linkage.extras);
    uint broken = 0;
    uint measured = 0;
    foreach (screen; FITTED_SCREENS) {
        if (screen == Screen.none) {
            world.game.closeScreen();
        } else {
            world.game.openScreen(screen);
        }
        measureFit(world, hud, controls, broken);
        measured += 1;
    }
    fillBody(world);
    world.game.openAdded(&buildBody);
    measured += measurePages(world, hud, controls, broken);
    world.game.openScreen(Screen.catalog);
    measured += measurePages(world, hud, controls, broken);
    unfoldCheats(world);
    world.game.openScreen(Screen.cheats);
    measured += measurePages(world, hud, controls, broken);
    world.game.openScreen(Screen.journal);
    measured += measurePages(world, hud, controls, broken);
    world.game.openScreen(Screen.map);
    world.game.areas.chosen = Maybe!MapPlace.of(markPlace(0));
    measureFit(world, hud, controls, broken);
    renameMark(world.game, 0);
    measureFit(world, hud, controls, broken);
    measured += 2;
    world.game.closeScreen();
    world.game.store(Stack(world.game.tables.roles.votiveItem, 1));
    offerAtAltar(world.game);
    measureFit(world, hud, controls, broken);
    measured += 1;
    world.game.closeScreen();
    world.game.areas.toast = Maybe!Toast.of(Toast(longestAreaPath(world.game), world.game.time, Finding.discovered));
    measureFit(world, hud, controls, broken);
    measured += 1;
    world.game.areas.toast = Maybe!Toast.init;
    world.game.openClone(world.game.clones.ptr[0].id);
    measureFit(world, hud, controls, broken);
    measured += 1;
    world.game.openScreen(Screen.settings);
    measureFit(world, hud, controls, broken);
    measured += 1 + measurePages(world, hud, controls, broken);
    world.game.chests.append(Chest(BlockSpot(world.game.machine, world.game.machineCell)));
    world.game.storeInto(world.game.chests.ptr[0].held, Stack(world.game.named("base:dirt"), STACK_LIMIT));
    foreach (station; 0 .. world.game.crafting.stations.length) {
        world.game.workstation = Station(cast(ubyte) station);
        world.game.openScreen(Screen.station);
        measureFit(world, hud, controls, broken);
        measured += 1;
    }
    keepSignalBlock(world.game, BlockSpot(world.game.machine, world.game.machineCell), world.game.materialNamed("game:logic-block"));
    writeLine(world, BlockSpot(world.game.machine, world.game.machineCell), 0, "sulfur = iron ore + 9");
    foreach (added; ADDED_SCREENS) {
        world.game.openAdded(added);
        measureFit(world, hud, controls, broken);
        measured += 1;
    }
    foreach (scene; 0 .. world.game.plugins.sceneCount()) {
        world.game.openScreen(Screen.newWorld);
        UiAction pick = {kind: UiKind.pickScene, index: scene};
        world.game.apply(pick, Click.primary);
        measureFit(world, hud, controls, broken);
        measured += 1;
    }
    world.game.openScreen(Screen.guide);
    foreach (page; 0 .. cast(uint) world.game.tables.guide.pages.length) {
        showPage(world.game, page);
        measureFit(world, hud, controls, broken);
        measured += 1;
    }
    foreach (index; 1 .. world.game.crafting.items.itemCount()) {
        showItem(world.game, world.game.crafting.items.itemAt(index).id);
        measureFit(world, hud, controls, broken);
        measured += 1;
    }
    world.game.openScreen(Screen.senses);
    measured += measurePages(world, hud, controls, broken);
    world.claim(Topic.screens, "Nothing on the screens runs out of its place: at every size no text is cut off, nothing is drawn outside the window and no two controls overlap.", broken == 0, Measure.of("screens measured", measured), Measure.of("sizes each", SCREEN_SIZES.length), Measure.of("that overran", broken), Measure.of("places on the map", world.game.areas.found.length + world.game.marks.length), Measure.of("links on the map", world.game.areas.crossings.length));
    hud.release();
}

void uiFitsSights(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.game.rules = Rules.creative;
    Hud hud;
    Controls controls = Controls.make(world.game.linkage.extras);
    uint broken = 0;
    unfoldCheats(world);
    world.game.openScreen(Screen.cheats);
    measureFit(world, hud, controls, broken);
    uint pages = measurePages(world, hud, controls, broken);
    uint sights = sightCount(world.game.world.graph);
    world.claim(Topic.screens, "The cheats screen's list of everything in Worlds fits: at every size, scrolled through to its end, no text is cut off, nothing is drawn outside the window and no two controls overlap.", broken == 0 && sights > 0 && pages > 0, Measure.of("things listed", sights), Measure.of("pages scrolled at all sizes", pages), Measure.of("that overran", broken));
    longJournal(world);
    world.game.openScreen(Screen.journal);
    uint overran = 0;
    measureFit(world, hud, controls, overran);
    uint journalPages = measurePages(world, hud, controls, overran);
    world.claim(Topic.screens, "The journal of a long game in Worlds fits with the places reached in it: at every size, scrolled through to its ends, no text is cut off, nothing is drawn outside the window and no two controls overlap.", overran == 0 && world.game.reached.length > 1 && journalPages > 0, Measure.of("places reached", world.game.reached.length), Measure.of("pages scrolled at all sizes", journalPages), Measure.of("that overran", overran));
    hud.release();
}

bool isTopicTitle(const(char)[] title) {
    uint index = 0;
    while (index <= Topic.max && titleOf(cast(Topic) index) != title) {
        index += 1;
    }
    return index <= Topic.max;
}

bool hasBrace(const(char)[] text) {
    size_t index = 0;
    while (index < text.length && text[index] != '{') {
        index += 1;
    }
    return index < text.length;
}

void uiGuide(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    Controls controls = Controls.make(world.game.linkage.extras);
    uint unresolved = 0;
    uint titled = 0;
    foreach (ref page; world.game.tables.guide.pages.slice()) {
        char[TEXT_CAPACITY] buffer;
        if (hasBrace(withKeys(page.text, controls, world.game.linkage.extras, buffer[])) || (page.topic.length > 0 && !isTopicTitle(page.topic))) {
            unresolved += 1;
        }
        titled += 1;
    }
    foreach (ref quest; world.game.tables.guide.quests.slice()) {
        char[TEXT_CAPACITY] buffer;
        if (hasBrace(withKeys(quest.text, controls, world.game.linkage.extras, buffer[]))) {
            unresolved += 1;
        }
    }
    world.claim(Topic.screens, "Every page and quest of the guide names keys that exist, and every page that lists laws names a topic that has them.", titled > 0 && unresolved == 0, Measure.of("pages", titled), Measure.of("quests", world.game.tables.guide.quests.length), Measure.of("with a name that is nothing", unresolved));
    controls.keyDown(world.game, "h", KeyStroke.first);
    bool opened = world.game.screen == Screen.guide;
    controls.keyDown(world.game, "h", KeyStroke.first);
    world.claim(Topic.screens, "The guide key opens the guide and closes it.", opened && world.game.screen == Screen.none);
    MaybeIndex!uint first = currentQuest(world.game);
    world.game.store(Stack(world.game.named("base:oak-wood"), 1));
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    world.check(world.placeBlock(), "could not set the wood down");
    world.step();
    world.check(world.breakBlock(), "could not break the wood");
    MaybeIndex!uint second = currentQuest(world.game);
    world.claim(Topic.learning, "A player who starts is shown one thing to do, and doing it shows the next.", first == MaybeIndex!uint.of(0) && second == MaybeIndex!uint.of(1), Measure.of("quests", world.game.tables.guide.quests.length));
    Writer writer;
    QUESTS.write(world.game, writer);
    world.game.questsDone = IdSet.init;
    Remap remap;
    QUESTS.read(world.game, writer.bytes.slice(), remap);
    world.link(Topic.saves, Topic.learning, "Which of the first things to do are done is in the save.", currentQuest(world.game) == second);
    writer.bytes.release();
    uint copper = questNamed(world, "game:quest-copper");
    world.check(copper < world.game.tables.guide.quests.length, "no quest asks for copper");
    if (!world.isFailed) {
        bool before = world.game.questsDone.has(copper);
        world.game.store(Stack(world.game.named("game:copper-bar"), 1));
        world.step();
        world.claim(Topic.learning, "Having copper meets the quest that asks for it, however it was come by.", !before && world.game.questsDone.has(copper));
    }
}

bool isInOrder(const(Listing)[] listings, Station station, ref const Hud hud) {
    uint last = 0;
    bool ordered = true;
    foreach (ref spot; hud.hotspots.slice()) {
        if (ordered && spot.action.kind == UiKind.craft) {
            size_t index = 0;
            while (index < listings.length && listings[index].recipe != spot.action.index) {
                index += 1;
            }
            ordered = index < listings.length && listings[index].standing >= last;
            if (ordered) {
                last = listings[index].standing;
            }
        }
    }
    return ordered;
}

void uiCraftable(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Controls controls = Controls.make(world.game.linkage.extras);
    uint planks = world.game.recipeNamed("game:planks");
    uint workbench = world.game.recipeNamed("game:make-workbench");
    world.game.startOver();
    Craftable before = standingOf(world.game, planks);
    world.game.store(Stack(world.game.named("base:oak-wood"), 1));
    foreach (_; 0 .. world.game.crafting.recipes.length) {
        world.step();
    }
    Craftable having = standingOf(world.game, planks);
    Craftable other = standingOf(world.game, workbench);
    world.game.openScreen(Screen.inventory);
    Hud hud;
    hud.build(world.game, controls, 1920, 1080);
    Array!Listing listings = listingsAt(world.game, HAND);
    bool ordered = isInOrder(listings.slice(), HAND, hud);
    uint first = uint.max;
    uint offered = 0;
    foreach (ref spot; hud.hotspots.slice()) {
        if (spot.action.kind == UiKind.craft) {
            if (offered == 0) {
                first = spot.action.index;
            }
            offered += 1;
        }
    }
    world.claim(Topic.screens, "What can be made is listed first, then what was once possible, then what never was, which is still listed.", before == Craftable.never && having == Craftable.now && other == Craftable.never && ordered && first == planks && offered > 1, Measure.of("recipes listed", offered));
    world.game.closeScreen();
    world.game.inventory = Inventory.init;
    Craftable spent = standingOf(world.game, planks);
    Writer writer;
    CRAFTABLE.write(world.game, writer);
    world.game.beenCraftable.release();
    Craftable forgotten = standingOf(world.game, planks);
    Remap remap;
    CRAFTABLE.read(world.game, writer.bytes.slice(), remap);
    world.link(Topic.saves, Topic.screens, "What was ever possible to make is remembered, and it is in the save.", spent == Craftable.lacking && forgotten == Craftable.never && standingOf(world.game, planks) == Craftable.lacking);
    writer.bytes.release();
    listings.release();
    hud.release();
}

enum string SPOKEN_VOWELS = "aeiou";
enum string IRON_MINING = "You mine with an iron pickaxe.";

bool isSpokenVowel(char letter) {
    size_t index = 0;
    while (index < SPOKEN_VOWELS.length && SPOKEN_VOWELS[index] != letter) {
        index += 1;
    }
    return index < SPOKEN_VOWELS.length;
}

void uiToolNames(ref Script world) {
    world.plane(degrees(0));
    uint tools = 0;
    uint fitting = 0;
    bool iron = false;
    char[LINE_CAPACITY] wrong = 0;
    size_t wrongLength = 0;
    foreach (tier; 1 .. world.game.tables.mining.highestMiningTier() + 1) {
        Item tool = world.game.tables.mining.toolFor(tier);
        if (tool.kind != ItemKind.nothing) {
            world.game.inventory.slots[0] = Stack(tool, 1);
            world.game.inventory.selected = 0;
            char[NAME_CAPACITY] named;
            char[LINE_CAPACITY] buffer;
            char[LINE_CAPACITY] wanted;
            const(char)[] name = world.game.itemName(tool, named[]);
            string article = "a";
            if (name.length > 0 && isSpokenVowel(name[0])) {
                article = "an";
            }
            const(char)[] line = miningLine(world.game, buffer[]);
            tools += 1;
            if (line == printed(wanted[], "You mine with %.*s %.*s.", cast(int) article.length, article.ptr, cast(int) name.length, name.ptr)) {
                fitting += 1;
            } else if (wrongLength == 0) {
                wrongLength = printed(wrong[], "%.*s", cast(int) line.length, line.ptr).length;
            }
            if (line == IRON_MINING) {
                iron = true;
            }
        }
    }
    world.claim(Topic.screens, "The inventory names the pickaxe the body mines with by its article, a before a consonant and an before a vowel: holding an iron pickaxe it reads You mine with an iron pickaxe.", tools > 0 && fitting == tools && iron, Measure.of("tools", tools), Measure.of("named with the right article", fitting), Measure.of("first named wrong", wrong[0 .. wrongLength]));
}

enum double CHEAT_WALK_SECONDS = 2;
enum float CHEAT_HOME_TOLERANCE = 1e-3f;

void uiCheats(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    Position start = world.game.marks.ptr[START_MARK].at;
    world.press(CHEAT_WALK_SECONDS, Key.forward);
    world.game.toggleMark();
    world.game.openScreen(Screen.cheats);
    Hud hud;
    Controls controls = Controls.make(world.game.linkage.extras);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    uint folds = hotspotsOf(hud, UiKind.act);
    unfoldCheats(world);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    uint offered = hotspotsOf(hud, UiKind.act) - folds;
    uint expected = cast(uint)(MovementMode.max + 1 + world.game.loaded.lenses.presets.length + BUILT_IN_CHEATS.length + world.game.linkage.cheats.length);
    world.claim(Topic.screens, "The cheats screen opens as a short list of sections, and unfolded they offer every movement mode, every perception preset and every cheat.", folds < CheatSection.max + 1 && offered == expected, Measure.of("offered", offered), Measure.of("expected", expected));
    uint widens = presetIndexOf(world, "base:wide-view");
    uint lightens = presetIndexOf(world, "base:light");
    world.game.toggleSense(widens);
    world.game.toggleSense(lightens);
    float wide = world.game.perception.level[Channel.fieldOfView].value;
    float light = world.game.perception.level[Channel.gravity].value;
    world.game.toggleSense(0);
    float after = world.game.perception.level[Channel.fieldOfView].value;
    world.claim(Topic.screens, "Two ways of seeing chosen on the cheats screen act together, and plain drops them all.", wide > 0 && light < 0 && !(after > 0), Measure.of("field of view, both chosen", wide), Measure.of("gravity, both chosen", light), Measure.of("field of view after plain", after));
    Position marked = world.game.marks.ptr[START_MARK + 1].at;
    world.game.openScreen(Screen.map);
    world.game.areas.chosen = Maybe!MapPlace.of(markPlace(START_MARK));
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    uint travelling = hotspotsOf(hud, UiKind.act);
    Maybe!Box going = spotActing(hud, &visitMark, START_MARK);
    bool kept = !spotActing(hud, &unmark, START_MARK).exists;
    world.game.rules = Rules.survival;
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    uint staying = hotspotsOf(hud, UiKind.act);
    world.claim(Topic.screens, "The start of the world is always a mark, one that cannot be deleted. In creative the map offers to go to the chosen mark, and in survival it does not.", travelling == staying + 1 && going.exists && kept, Measure.of("buttons in creative", travelling), Measure.of("buttons in survival", staying));
    world.game.rules = Rules.creative;
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    if (going.exists) {
        clickAt(world, hud, controls, going.value);
    }
    Position back = world.game.characterState.position;
    float apart = largestDifference(start.local, back.local);
    world.claim(Topic.screens, "Going to the start from the map puts the body back where the world started it.", back.node == start.node && apart < CHEAT_HOME_TOLERANCE, Measure.of("frame off by", apart));
    world.game.apply(actOn(&visitMark, START_MARK + 1), Click.primary);
    Position there = world.game.characterState.position;
    float off = largestDifference(marked.local, there.local);
    world.claim(Topic.screens, "Going to a mark from the map in creative puts the body at the mark.", there.node == marked.node && off < CHEAT_HOME_TOLERANCE, Measure.of("frame off by", off));
    hud.release();
}

uint presetIndexOf(ref Script world, string name) {
    MaybeIndex!uint found = world.game.loaded.lenses.presetNamed(name);
    world.check(found.exists, "no mod defines the perception preset %s", name.ptr);
    if (found.exists) {
        return found.value;
    } else {
        return 0;
    }
}
