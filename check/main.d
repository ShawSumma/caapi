module check.main;

import core.stdc.stdio : printf, stdout;
import base.array : Array;
import base.crash : reportCrashes;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI;
import base.units : Angle, Time;
import caapi.content : Content, drop;
import caapi.files : fileStore;
import check.capture : writeRecording;
import check.claims : Ledger, writeTally;
import check.filming : takeFilm;
import check.films : FILMS;
import check.loading : benchLoad;
import check.loadplaces : LOAD_PLACES;
import check.options : Arguments, USAGE, Wish, isSelected;
import check.pictures : takeView;
import check.running : ClaimLines, Counts, Eye, Reports, runAll;
import check.script : NamedScript;
import check.tests : TESTS;
import check.tools : useTool, viewNamed;
import check.views : VIEWS;
import client.arguments : ExitStatus, StartupError, exitStatus, sliceOf;
import client.structures : StructureProblem;
import common.material : Material;
import plugins.altars.altars : offerInHand, travelToMark;
import plugins.chests.storage : ensureChest;
import plugins.clockworks.clockworks : chooseRecipe, clockworkAt, listedRecipe, recipesAt, setClockwork;
import plugins.controls.bindings : Rules;
import plugins.controls.config : ClientConfig;
import plugins.controls.keys : FrameInput, Key;
import plugins.crafting.craftable : Listing, QuestUse, listingsAt;
import plugins.crafting.crafting : HAND, Recipe, Station, isConsumedBy;
import plugins.crafting.goods : PLANKS_PER_CHISEL;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : Item, itemOf;
import plugins.map.areas : AreaId, AreaPath;
import plugins.map.mapgraph : areaPlace, placeCode, showWayTo;
import plugins.map.marks : START_MARK;
import plugins.map.walked : route;
import plugins.mining.around : BlockSpot, coordsOfBlock;
import plugins.screens.naming : Label;
import plugins.session.game : ChunkSupply, Game;
import plugins.session.restart : placeStructure, worldgenOf;
import plugins.session.save : SaveData, Writer, applyEdits, applyState, readGame, writeGame;
import plugins.session.session : SaveStore, Saved;
import plugins.session.worldmenu : SaveName, WorldPick;
import plugins.signs.signs : keepSign, writtenAt;

enum string PROGRAM = "check";
enum uint WORKERS = 1;
enum Time STEP = Time(1.0f / 60);
enum uint STEPS_TO_SETTLE = 90;
enum string WRITTEN = "north";
enum string CHOSEN_SAVE = "build/check.save";

struct Checks {
    uint passed;
    uint failed;

    void expect(bool held, string law) {
        if (held) {
            passed += 1;
            printf("pass: %.*s\n", cast(int) law.length, law.ptr);
        } else {
            failed += 1;
            printf("FAIL: %.*s\n", cast(int) law.length, law.ptr);
        }
    }
}

Game newGame(Content* content) {
    Game game = Game.make(content.worlds.worldgenOf(WorldPick.init), ClientConfig.init.reach, &content.worlds, &content.linkage, WORKERS);
    game.supply = ChunkSupply.onDemand;
    return game;
}

bool isEachUsing(const(Listing)[] listings, ref const Game game, Item item) {
    size_t index = 0;
    while (index < listings.length && item.isConsumedBy(game.crafting.recipes.ptr[listings[index].recipe])) {
        index += 1;
    }
    return index == listings.length;
}

bool isByUse(const(Listing)[] listings) {
    size_t index = 1;
    while (index < listings.length && listings[index - 1].use <= listings[index].use) {
        index += 1;
    }
    return index >= listings.length;
}

bool isMakingFrom(const(Listing)[] listings, ref const Game game, Item made, Item used) {
    size_t index = 0;
    while (index < listings.length && !(game.crafting.recipes.ptr[listings[index].recipe].made.item == made && used.isConsumedBy(game.crafting.recipes.ptr[listings[index].recipe]))) {
        index += 1;
    }
    return index < listings.length;
}

void checkFilter(ref Checks checks, Content* content, ref Game game) {
    Station workbench = content.game.stations.workbench;
    Item glass = itemOf(content.game.base.glass);
    Array!Listing all = listingsAt(game, workbench);
    game.carried = Stack(glass, 1);
    Array!Listing filtered = listingsAt(game, workbench);
    checks.expect(filtered.length > 0 && filtered.length < all.length && isEachUsing(filtered.slice(), game, glass), "a carried item leaves only the recipes that use it");
    game.carried = Stack.init;
    all.release();
    filtered.release();
}

void checkQuestOrder(ref Checks checks, ref Game game) {
    uint led = 0;
    uint unsorted = 0;
    foreach (quest; 0 .. cast(uint) game.tables.guide.quests.length) {
        foreach (station; 0 .. cast(uint) game.crafting.stations.length) {
            Array!Listing listings = listingsAt(game, Station(station));
            if (!isByUse(listings.slice())) {
                unsorted += 1;
            }
            if (listings.length > 0 && listings.ptr[0].use == QuestUse.current) {
                led += 1;
            }
            listings.release();
        }
        game.questsDone.set(quest);
    }
    checks.expect(led > 0 && unsorted == 0, "recipes for the current quest come first at every station");
    game.startOver();
}

void checkLoops(ref Checks checks, Content* content, ref Game game) {
    Item planks = itemOf(content.game.base.woodPlanks);
    Item spool = itemOf(content.game.blocks.spool);
    game.rules = Rules.creative;
    game.inventory = Inventory.init;
    game.inventory.slots[0] = Stack(planks, 1);
    game.inventory.slots[1] = Stack(content.game.wares.lens, 1);
    Array!Listing looping = listingsAt(game, HAND);
    checks.expect(!isMakingFrom(looping.slice(), game, planks, spool), "a recipe that only turns an item back into itself is hidden");
    game.inventory = Inventory.init;
    game.inventory.slots[0] = Stack(spool, 1);
    Array!Listing straight = listingsAt(game, HAND);
    checks.expect(isMakingFrom(straight.slice(), game, planks, spool), "the same recipe is listed once its ingredient is held");
    game.rules = Rules.survival;
    game.inventory = Inventory.init;
    looping.release();
    straight.release();
}

bool layAt(ref Game game, BlockSpot at, Material material) {
    game.machine = at.chunk;
    game.machineCell = at.cell;
    return game.world.setVoxel(at.chunk, coordsOfBlock(game, at), material);
}

void checkSign(ref Checks checks, Content* content, ref Game game, BlockSpot at) {
    checks.expect(layAt(game, at, content.game.blocks.sign), "a sign can stand in the ground");
    keepSign(game, Label.of(WRITTEN));
    checks.expect(writtenAt(game, at) == WRITTEN, "a sign says what was written on it");
}

MaybeIndex!uint listedMaking(ref const Game game, Station station, Item made) {
    const(Recipe)[] recipes = game.crafting.recipes.slice();
    uint count = recipes.recipesAt(station);
    uint listed = 0;
    while (listed < count && recipes[recipes.listedRecipe(station, listed).value].made.item != made) {
        listed += 1;
    }
    return MaybeIndex!uint.within(listed, count);
}

void checkClockwork(ref Checks checks, Content* content, ref Game game, BlockSpot at) {
    Item chisel = content.game.wares.chisel;
    checks.expect(layAt(game, at, content.game.blocks.workbench), "a workbench can stand in the ground");
    game.inventory.slots[0] = Stack(content.game.wares.clockwork, 1);
    setClockwork(game, 0);
    MaybeIndex!uint listed = listedMaking(game, content.game.stations.workbench, chisel);
    checks.expect(clockworkAt(game, at).exists && listed.exists, "a clockwork is installed in a workbench");
    if (clockworkAt(game, at).exists && listed.exists) {
        chooseRecipe(game, listed.value);
        uint chest = ensureChest(game, at, content.game.blocks.workbench);
        game.chests.ptr[chest].held.slots[0] = Stack(itemOf(content.game.base.woodPlanks), PLANKS_PER_CHISEL);
        foreach (_; 0 .. STEPS_TO_SETTLE) {
            game.step(FrameInput.init, STEP);
        }
        checks.expect(game.chests.ptr[chest].held.countOf(chisel) == 1, "a clockwork makes the chosen recipe from its storage");
    }
}

void checkVotive(ref Checks checks, Content* content, ref Game game) {
    Item votive = content.game.wares.votive;
    FrameInput walking;
    walking.held.set(Key.forward);
    foreach (_; 0 .. STEPS_TO_SETTLE) {
        game.step(walking, STEP);
    }
    game.inventory.slots[0] = Stack(votive, 1);
    game.inventory.selected = 0;
    checks.expect(offerInHand(game), "a votive in the hand can be offered");
    checks.expect(travelToMark(game, START_MARK) && game.characterState.position.node == game.marks.ptr[START_MARK].at.node && game.inventory.countOf(votive) == 0, "a votive takes the body to the start and is spent");
}

void checkSave(ref Checks checks, Content* content, ref Game game) {
    foreach (_; 0 .. STEPS_TO_SETTLE) {
        game.step(FrameInput.init, STEP);
    }
    Maybe!AreaId here = game.areas.current.leaf();
    checks.expect(here.exists, "the start of the main world is a place on the map");
    game.look(Angle(0), Angle(PI / 2));
    game.step(FrameInput.init, STEP);
    Maybe!BlockSpot dug = game.aim.spot;
    checks.expect(dug.exists && game.breakBlock(), "the ground under the body can be broken");
    if (here.exists && dug.exists) {
        showWayTo(game, placeCode(areaPlace(here.value)));
        checks.expect(!game.route().exists, "the way ends inside the place it leads to");
        game.areas.current = AreaPath.init;
        checks.expect(game.route().exists, "the way to a place is shown from outside it");
        game.updateAim(game.world.castCenterRay());
        Maybe!BlockSpot under = game.aim.spot;
        checks.expect(under.exists && under.value != dug.value, "there is ground under the broken block");
        if (under.exists) {
            checkSign(checks, content, game, under.value);
            checkReadBack(checks, content, game, dug.value, under.value);
            checkClockwork(checks, content, game, under.value);
        }
        checkVotive(checks, content, game);
    }
}

void checkChosenFile(ref Checks checks, const(ubyte)[] bytes) {
    SaveStore store = fileStore(CHOSEN_SAVE.ptr);
    SaveName name = SaveName.of(CHOSEN_SAVE);
    checks.expect(store.write(store.host, name, bytes) == Saved.present, "a save chosen by its path is written there");
    Maybe!(Array!ubyte) read = store.read(store.host, name);
    checks.expect(read.exists && read.value.slice() == bytes, "a save chosen by its path is read from there");
    if (read.exists) {
        read.value.release();
    }
}

void checkReadBack(ref Checks checks, Content* content, ref Game game, BlockSpot dug, BlockSpot sign) {
    Writer writer;
    writeGame(game, writer);
    checkChosenFile(checks, writer.bytes.slice());
    Game second = newGame(content);
    SaveData saved;
    const(char)* problem = readGame(writer.bytes.slice(), second, saved);
    checks.expect(problem is null, "a save written by this build is read by it");
    if (problem is null) {
        applyEdits(second, saved);
        StructureProblem placing = second.placeStructure();
        checks.expect(!placing.isPresent, "the saved world starts again");
        if (!placing.isPresent) {
            applyState(second, saved);
            second.step(FrameInput.init, STEP);
            second.areas.current = AreaPath.init;
            Maybe!Material there = second.materialAt(dug.chunk, dug.cell);
            checks.expect(second.inventory == game.inventory && second.time.value > 0, "the inventory and the time come back from the save");
            checks.expect(there.exists && there.value == Material.none, "a broken block stays broken in the save");
            checks.expect(second.route().exists, "the way being shown comes back from the save");
            checks.expect(writtenAt(second, sign) == WRITTEN, "what a sign says comes back from the save");
        }
    }
    saved.release();
    writer.bytes.release();
    second.release();
}

Counts runScripts(Content* content, const(NamedScript)[] scripts, Eye eye, ref const Arguments arguments) {
    Array!uint chosen;
    foreach (index, ref script; scripts) {
        if (isSelected(script.name, arguments.prefixes.slice())) {
            chosen.append(cast(uint) index);
        }
    }
    Ledger ledger;
    Counts counts;
    if (chosen.length > 0) {
        counts = runAll(content, ledger, scripts, chosen.slice(), arguments.worldgen, eye, stdout, ClaimLines.hidden, null, Reports.failed);
        writeTally(stdout, ledger, null);
    }
    ledger.release();
    chosen.release();
    return counts;
}

extern (C) int main(int count, char** given) {
    reportCrashes();
    Content* content = Content.make();
    Arguments arguments = Arguments.fromArgv(&content.worlds, count, given);
    ExitStatus status = ExitStatus.ok;
    if (arguments.error.isPresent()) {
        arguments.error.report(PROGRAM.ptr);
        status = ExitStatus.usage;
    } else {
        final switch (arguments.wish) {
            case Wish.run:
                status = runChosen(content, arguments);
                break;
            case Wish.screenshot:
                status = takeNamed(content, arguments);
                break;
            case Wish.film:
                status = takeFilm(content, arguments);
                break;
            case Wish.recording:
                status = writeRecording(content, arguments.recordingPath);
                break;
            case Wish.benchLoad:
                status = benchLoad(content, arguments);
                break;
            case Wish.tool:
                status = useTool(content, arguments);
                break;
            case Wish.list:
                printNames("Tests", TESTS);
                printNames("Views", VIEWS);
                printNames("Films", FILMS);
                printNames("Places to load", LOAD_PLACES);
                break;
            case Wish.help:
                printf("%s", USAGE.ptr);
                break;
        }
    }
    arguments.release();
    drop(content);
    return status;
}

void printNames(string title, const(NamedScript)[] scripts) {
    printf("%.*s\n", cast(int) title.length, title.ptr);
    foreach (ref script; scripts) {
        printf("  %.*s\n", cast(int) script.name.length, script.name.ptr);
    }
}

ExitStatus takeNamed(Content* content, ref const Arguments arguments) {
    MaybeIndex!uint view = viewNamed(sliceOf(arguments.prefixes.ptr[0]));
    if (!view.exists) {
        StartupError(null, "Unknown view", arguments.prefixes.ptr[0]).report(PROGRAM.ptr);
        return ExitStatus.usage;
    } else {
        return takeView(content, VIEWS[view.value], arguments);
    }
}

ExitStatus runChosen(Content* content, ref const Arguments arguments) {
    Counts all = runScripts(content, TESTS, Eye.unchecked, arguments);
    all.join(runScripts(content, VIEWS, Eye.clear, arguments));
    all.join(runScripts(content, FILMS, Eye.clear, arguments));
    all.join(runScripts(content, LOAD_PLACES, Eye.unchecked, arguments));
    if (all.passed + all.failed == 0) {
        printf("no test, view, film or place to load has a name that starts so\n");
        return ExitStatus.usage;
    } else if (arguments.prefixes.length == 0 && runChecks(content) != ExitStatus.ok) {
        return ExitStatus.failed;
    } else {
        return exitStatus(all.failed == 0);
    }
}

ExitStatus runChecks(Content* content) {
    Checks checks;
    Game game = newGame(content);
    StructureProblem problem = game.placeStructure();
    checks.expect(!problem.isPresent, "the main world starts");
    if (!problem.isPresent) {
        checkFilter(checks, content, game);
        checkQuestOrder(checks, game);
        checkLoops(checks, content, game);
        checkSave(checks, content, game);
    }
    game.release();
    printf("%u passed, %u failed\n", checks.passed, checks.failed);
    return exitStatus(checks.failed == 0);
}
