module plugins.game.clockworks;

import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import base.stdio : printed;
import base.units : Time;
import client.world : Placement;
import common.material : MaterialSet, has, isEmpty, materialCount;
import common.position : Position;
import contract.material : Material;
import geometry.cube : DIRECTIONS;
import geometry.lorentz : Motion;
import plugins.crafting.crafting : Product, Recipe, Shortfall, Station, canCraft, isConsumedBy, shortOf, stationOf, takeIngredients;
import plugins.crafting.inventory : Inventory, SLOT_COUNT, Stack;
import plugins.crafting.items : Item;
import plugins.game.air : Air, airAt, isUnlitIn, paceIn;
import plugins.game.around : BlockSpot, coordsOfBlock;
import plugins.game.bindings : Rules;
import plugins.game.crafts : noticeCrafted;
import plugins.game.game : Game, Held, System;
import plugins.game.hud : Box, CYAN, Column, DIM, Hud, LINE_CAPACITY, Panel, WHITE;
import plugins.game.names : NAME_CAPACITY, displayName, materialName, rewardTitle, stationName;
import plugins.game.naming : NameOwner;
import plugins.game.notes : NOTE_CAPACITY;
import plugins.game.pipes : ensureChest, hasRoom, isWorking;
import plugins.game.save : Reader, Remap, Section, Writer;
import plugins.game.signallang : LineState;
import plugins.game.signals : SignalBlock, forgetSignalBlock, keepSignalBlock, signalText;
import plugins.game.signalscreen : setLine;
import plugins.game.storage : buildChest, chestAt, emptyChest;
import plugins.game.ui : Screen, UiAction, UiKind;
import plugins.game.widgets : RowButton, actOn, buttonRow, choiceRows, heading, isNaming, labelledButtons, titled, titledAmong, window;

enum string CLOCKWORKS_SECTION = "game:clockworks";

enum Going : ubyte {
    going,
    stopped,
}

enum Waiting : ubyte {
    nothing,
    recipe,
    stopped,
    unloaded,
    signal,
    place,
    fire,
    ingredients,
    room,
}

struct Clockwork {
    BlockSpot at;
    MaybeIndex!uint recipe;
    Time left;
    Going going;
    Waiting waiting = Waiting.recipe;
}

MaybeIndex!uint clockworkAt(ref const Game game, BlockSpot at) {
    uint index = 0;
    while (index < game.clockworks.length && game.clockworks.ptr[index].at != at) {
        index += 1;
    }
    if (index < game.clockworks.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

Maybe!Station stationAt(ref const Game game, BlockSpot at) {
    Maybe!Material shown = game.materialAt(at.chunk, at.cell);
    if (shown.exists) {
        return game.crafting.stationOf(shown.value);
    } else {
        return Maybe!Station.init;
    }
}

bool isMadeAt(ref const Recipe recipe, Station station) {
    return recipe.station == station && recipe.made.product == Product.item;
}

uint recipesAt(const(Recipe)[] recipes, Station station) {
    uint count = 0;
    foreach (ref recipe; recipes) {
        if (recipe.isMadeAt(station)) {
            count += 1;
        }
    }
    return count;
}

MaybeIndex!uint listedRecipe(const(Recipe)[] recipes, Station station, uint listed) {
    MaybeIndex!uint found;
    uint seen = 0;
    foreach (index, ref recipe; recipes) {
        if (recipe.isMadeAt(station)) {
            if (seen == listed) {
                found = MaybeIndex!uint.of(cast(uint) index);
            }
            seen += 1;
        }
    }
    return found;
}

bool isWantedAt(ref const Game game, BlockSpot at, Item item) {
    MaybeIndex!uint found = clockworkAt(game, at);
    return found.exists && game.clockworks.ptr[found.value].recipe.exists && item.isConsumedBy(game.crafting.recipes.ptr[game.clockworks.ptr[found.value].recipe.value]);
}

Air airOfBlock(ref const Game game, BlockSpot at) {
    return airAt(game, Position(at.chunk.node, Motion!float.shiftTo(game.blockCenter(at.chunk, at.cell))));
}

bool isTouching(ref const Game game, BlockSpot at, MaterialSet within) {
    Placement from = Placement(at.chunk, coordsOfBlock(game, at));
    uint touching = 0;
    foreach (direction; DIRECTIONS) {
        Maybe!Held beside = game.heldBeside(from, direction);
        if (beside.exists && within.has(beside.value.material)) {
            touching += 1;
        }
    }
    return touching > 0;
}

bool isPlaceReady(ref const Game game, BlockSpot at, ref const Recipe recipe) {
    return recipe.within.isEmpty || game.rules == Rules.creative || isTouching(game, at, recipe.within);
}

Inventory storeOf(ref const Game game, BlockSpot at) {
    MaybeIndex!uint chest = chestAt(game, at);
    if (chest.exists) {
        return game.chests.ptr[chest.value].held;
    } else {
        return Inventory.init;
    }
}

Waiting storeWaiting(ref const Game game, BlockSpot at, ref const Recipe recipe) {
    Inventory trial = storeOf(game, at);
    if (!trial.canCraft(recipe)) {
        return Waiting.ingredients;
    } else {
        trial.takeIngredients(recipe);
        Stack made = Stack(recipe.made.item, recipe.yield);
        if (hasRoom(trial, made)) {
            return Waiting.nothing;
        } else {
            return Waiting.room;
        }
    }
}

Waiting waitingOf(ref const Game game, ref const Clockwork clockwork) {
    const(Recipe)[] recipes = game.crafting.recipes.slice();
    Maybe!Station station = stationAt(game, clockwork.at);
    if (!game.materialAt(clockwork.at.chunk, clockwork.at.cell).exists) {
        return Waiting.unloaded;
    } else if (!clockwork.recipe.exists || !station.exists || !recipes[clockwork.recipe.value].isMadeAt(station.value)) {
        return Waiting.recipe;
    } else if (clockwork.going == Going.stopped) {
        return Waiting.stopped;
    } else if (!isWorking(game, clockwork.at)) {
        return Waiting.signal;
    } else if (!isPlaceReady(game, clockwork.at, recipes[clockwork.recipe.value])) {
        return Waiting.place;
    } else if (game.isUnlitIn(airOfBlock(game, clockwork.at), station.value)) {
        return Waiting.fire;
    } else {
        return storeWaiting(game, clockwork.at, recipes[clockwork.recipe.value]);
    }
}

void finishWork(ref Game game, ref Clockwork clockwork, ref const Recipe recipe) {
    uint chest = ensureChest(game, clockwork.at);
    game.chests.ptr[chest].held.takeIngredients(recipe);
    Stack made = Stack(recipe.made.item, recipe.yield);
    game.chests.ptr[chest].held.pourWithin(0, SLOT_COUNT, made);
    clockwork.left = recipe.time;
    game.noticeCrafted(recipe);
}

Waiting work(ref Game game, ref Clockwork clockwork, Time dt) {
    Time unspent = dt;
    Waiting waiting = waitingOf(game, clockwork);
    while (unspent > Time(0) && waiting == Waiting.nothing) {
        const(Recipe)* recipe = &game.crafting.recipes.ptr[clockwork.recipe.value];
        float pace = game.paceIn(airOfBlock(game, clockwork.at), stationAt(game, clockwork.at).value);
        Time needed = clockwork.left / pace;
        Time spent = lowerOf(unspent, needed);
        if (spent < needed) {
            clockwork.left = clockwork.left - spent * pace;
        } else {
            finishWork(game, clockwork, *recipe);
        }
        unspent = unspent - spent;
        waiting = waitingOf(game, clockwork);
    }
    return waiting;
}

bool isTold(Waiting waiting) {
    final switch (waiting) {
        case Waiting.place:
        case Waiting.fire:
        case Waiting.ingredients:
        case Waiting.room:
            return true;
        case Waiting.nothing:
        case Waiting.recipe:
        case Waiting.stopped:
        case Waiting.unloaded:
        case Waiting.signal:
            return false;
    }
}

void stepClockworks(ref Game game, Time dt) {
    foreach (index; 0 .. game.clockworks.length) {
        Clockwork* clockwork = &game.clockworks.ptr[index];
        Waiting before = clockwork.waiting;
        clockwork.waiting = work(game, *clockwork, dt);
        if (before == Waiting.nothing && isTold(clockwork.waiting)) {
            tell(game, *clockwork);
        }
    }
}

const(char)[] withinName(ref const Game game, ref const Recipe recipe, char[] buffer) {
    uint id = 1;
    while (id < game.world.graph.materials.materialCount() && !recipe.within.has(Material(cast(ubyte) id))) {
        id += 1;
    }
    return materialName(game, Material(cast(ubyte) id), buffer);
}

const(char)[] stateText(ref const Game game, ref const Clockwork clockwork, char[] buffer) {
    const(Recipe)[] recipes = game.crafting.recipes.slice();
    char[NAME_CAPACITY] named;
    final switch (clockwork.waiting) {
        case Waiting.nothing:
            const(Recipe)* making = &recipes[clockwork.recipe.value];
            const(char)[] made = rewardTitle(game, making.made, named[]);
            return printed(buffer, "makes %u %.*s, %.1f s left", making.yield, cast(int) made.length, made.ptr, cast(double) clockwork.left.value);
        case Waiting.recipe:
            return "set to nothing: choose below what it makes";
        case Waiting.stopped:
            return "stopped";
        case Waiting.unloaded:
            return "its place is not loaded, so it waits";
        case Waiting.signal:
            return "waits for its signal";
        case Waiting.place:
            const(char)[] place = withinName(game, recipes[clockwork.recipe.value], named[]);
            return printed(buffer, "waits for %.*s touching the station", cast(int) place.length, place.ptr);
        case Waiting.fire:
            return "waits for air that burns";
        case Waiting.ingredients:
            Inventory store = storeOf(game, clockwork.at);
            Shortfall missing = store.shortOf(recipes[clockwork.recipe.value]);
            const(char)[] wanted = displayName(missing.label, named[]);
            return printed(buffer, "waits for %u %.*s", missing.count, cast(int) wanted.length, wanted.ptr);
        case Waiting.room:
            return "waits for room in its store";
    }
}

void tell(ref Game game, ref const Clockwork clockwork) {
    char[NAME_CAPACITY] named;
    char[LINE_CAPACITY] state;
    char[NOTE_CAPACITY] buffer;
    const(char)[] name = stationName(game, stationAt(game, clockwork.at).value, named[]);
    const(char)[] text = stateText(game, clockwork, state[]);
    game.write(0, printed(buffer[], "the %.*s's clockwork %.*s", cast(int) name.length, name.ptr, cast(int) text.length, text.ptr));
}

void removeClockwork(ref Game game, ref Inventory into, BlockSpot at) {
    MaybeIndex!uint found = clockworkAt(game, at);
    if (found.exists) {
        game.clockworks.ptr[found.value] = game.clockworks.ptr[game.clockworks.length - 1];
        game.clockworks.length -= 1;
        emptyChest(game, into, at);
        game.storeInto(into, Stack(game.tables.roles.clockworkItem, 1));
        forgetSignalBlock(game, at);
    }
}

BlockSpot machineSpot(ref const Game game) {
    return BlockSpot(game.machine, game.machineCell);
}

void openClockwork(ref Game game, uint index) {
    game.openAdded(&buildClockwork);
}

void backToStation(ref Game game, uint index) {
    game.openScreen(Screen.station);
}

void setClockwork(ref Game game, uint index) {
    BlockSpot at = machineSpot(game);
    Maybe!Material shown = game.materialAt(at.chunk, at.cell);
    if (shown.exists && game.crafting.stationOf(shown.value).exists && !clockworkAt(game, at).exists && game.inventory.spend(game.tables.roles.clockworkItem, 1)) {
        game.clockworks.append(Clockwork(at));
        keepSignalBlock(game, at, shown.value);
    }
}

void takeClockwork(ref Game game, uint index) {
    removeClockwork(game, game.inventory, machineSpot(game));
}

void toggleGoing(ref Game game, uint index) {
    MaybeIndex!uint found = clockworkAt(game, machineSpot(game));
    if (found.exists) {
        Clockwork* clockwork = &game.clockworks.ptr[found.value];
        final switch (clockwork.going) {
            case Going.going:
                clockwork.going = Going.stopped;
                break;
            case Going.stopped:
                clockwork.going = Going.going;
                break;
        }
    }
}

void openStore(ref Game game, uint index) {
    ensureChest(game, machineSpot(game));
    game.openAdded(&buildChest);
}

void chooseRecipe(ref Game game, uint listed) {
    MaybeIndex!uint found = clockworkAt(game, machineSpot(game));
    Maybe!Station station = stationAt(game, machineSpot(game));
    if (found.exists && station.exists) {
        MaybeIndex!uint recipe = game.crafting.recipes.slice().listedRecipe(station.value, listed);
        Clockwork* clockwork = &game.clockworks.ptr[found.value];
        if (recipe.exists && clockwork.recipe != recipe) {
            clockwork.recipe = recipe;
            clockwork.left = game.crafting.recipes.ptr[recipe.value].time;
        }
    }
}

const(char)[] recipeTitle(ref const Game game, uint listed, char[] buffer) {
    const(Recipe)[] recipes = game.crafting.recipes.slice();
    const(Recipe)* recipe = &recipes[recipes.listedRecipe(stationAt(game, machineSpot(game)).value, listed).value];
    char[NAME_CAPACITY] named;
    const(char)[] name = rewardTitle(game, recipe.made, named[]);
    return printed(buffer, "%u %.*s", recipe.yield, cast(int) name.length, name.ptr);
}

bool isRecipeChosen(ref const Game game, uint listed) {
    MaybeIndex!uint found = clockworkAt(game, machineSpot(game));
    Maybe!Station station = stationAt(game, machineSpot(game));
    return found.exists && station.exists && game.clockworks.ptr[found.value].recipe == game.crafting.recipes.slice().listedRecipe(station.value, listed);
}

void whenRow(ref Hud hud, ref const Game game, ref Panel panel) {
    const(uint)* found = game.signals.blockAt.find(machineSpot(game));
    if (found !is null) {
        char[LINE_CAPACITY] buffer;
        const(SignalBlock)* block = &game.signals.blocks.ptr[*found];
        if (isNaming(game, NameOwner.program, 0)) {
            const(char)[] typed = game.naming.value.text.slice();
            hud.row(panel, printed(buffer[], "when: %.*s_  (enter keeps it, escape cancels)", cast(int) typed.length, typed.ptr), WHITE);
        } else {
            const(char)[] text = block.text[0].slice();
            string wrong = "";
            if (text.length > 0 && block.lines[0].state == LineState.wrong) {
                wrong = " (not understood)";
            }
            buttonRow(hud, panel, printed(buffer[], "when: %.*s%.*s", cast(int) text.length, text.ptr, cast(int) wrong.length, wrong.ptr), Maybe!UiAction.of(actOn(&setLine, 0)));
        }
    }
}

void clockworkRows(ref Hud hud, ref const Game game, ref Panel panel, ref const Clockwork clockwork, Station station) {
    char[LINE_CAPACITY] buffer;
    char[LINE_CAPACITY] heard;
    char[LINE_CAPACITY] hearing;
    heading(hud, panel, "now");
    hud.row(panel, stateText(game, clockwork, buffer[]), CYAN);
    const(char)[] signals = signalText(game, clockwork.at, heard[]);
    hud.row(panel, printed(hearing[], "hears: %.*s", cast(int) signals.length, signals.ptr), DIM);
    string going = "stop";
    if (clockwork.going == Going.stopped) {
        going = "start";
    }
    RowButton[3] acts = [RowButton(going, actOn(&toggleGoing, 0)), RowButton("its store", actOn(&openStore, 0)), RowButton("take it out", actOn(&takeClockwork, 0))];
    labelledButtons(hud, panel, "", WHITE, acts[]);
    whenRow(hud, game, panel);
    hud.row(panel, "when: a condition on the wires touching the station, as a > 0. With none touching it, it always works", DIM);
    choiceRows(hud, game, panel, "makes", game.crafting.recipes.slice().recipesAt(station), &recipeTitle, &isRecipeChosen, &chooseRecipe);
    hud.row(panel, "it makes it as you would here: the same ingredients and time, the station's air and what touches it", DIM);
    hud.row(panel, "an outlet touching the station fills its store with what this takes. An inlet takes the rest out", DIM);
    hud.row(panel, "taken out or broken, it comes back to you with what its store holds", DIM);
}

void emptyRows(ref Hud hud, ref const Game game, ref Panel panel) {
    char[LINE_CAPACITY] buffer;
    uint carried = game.inventory.countOf(game.tables.roles.clockworkItem);
    hud.row(panel, "a clockwork set into this station makes one of its recipes by itself, over and over, from its store", WHITE);
    hud.row(panel, "an outlet touching the station fills the store with what the recipe takes. An inlet takes the rest out", DIM);
    hud.row(panel, "it works while its place is loaded, as pipes do. A lab casts clockworks from a logic block and steel", DIM);
    Maybe!UiAction setting;
    if (carried > 0) {
        setting = Maybe!UiAction.of(actOn(&setClockwork, 0));
    }
    buttonRow(hud, panel, printed(buffer[], "set a clockwork in (you carry %u)", carried), setting);
}

void buildClockwork(ref Hud hud, ref const Game game, Box area) {
    BlockSpot at = machineSpot(game);
    Maybe!Station station = stationAt(game, at);
    UiAction closing = {kind: UiKind.close};
    if (!station.exists) {
        titled(hud, area, "that station is gone", "close", closing);
    } else {
        char[NAME_CAPACITY] named;
        char[LINE_CAPACITY] title;
        const(char)[] name = stationName(game, station.value, named[]);
        RowButton[2] buttons = [RowButton("recipes", actOn(&backToStation, 0)), RowButton("close", closing)];
        Box content = titledAmong(hud, window(hud, area), printed(title[], "%.*s: clockwork", cast(int) name.length, name.ptr), buttons[]);
        Panel panel = hud.scrollPanel(content, Column.first);
        MaybeIndex!uint found = clockworkAt(game, at);
        if (found.exists) {
            clockworkRows(hud, game, panel, game.clockworks.ptr[found.value], station.value);
        } else {
            emptyRows(hud, game, panel);
        }
        hud.closeScroll(panel, content, Column.first);
    }
}

void writeClockworks(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.clockworks.length;
    writer.put(count);
    foreach (ref clockwork; game.clockworks.slice()) {
        writer.put(clockwork.at);
        writer.put(clockwork.recipe);
        writer.put(clockwork.left);
        writer.put(clockwork.going);
        writer.put(clockwork.waiting);
    }
}

void readClockworks(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        Clockwork clockwork;
        MaybeIndex!uint saved;
        whole = reader.take(clockwork.at) && reader.take(saved) && reader.take(clockwork.left) && reader.take(clockwork.going) && clockwork.going <= Going.max && reader.take(clockwork.waiting) && clockwork.waiting <= Waiting.max;
        if (whole) {
            if (saved.exists) {
                clockwork.recipe = remap.recipe(saved.value);
            }
            if (!clockwork.recipe.exists) {
                clockwork.waiting = Waiting.recipe;
            }
            game.clockworks.append(clockwork);
        }
        taken += 1;
    }
}

void clockworkBroke(ref Game game, ref Inventory into, BlockSpot at, Material) {
    removeClockwork(game, into, at);
}

immutable System CLOCKWORKS_SYSTEM = {step: &stepClockworks, broke: &clockworkBroke};
immutable Section CLOCKWORKS = Section(CLOCKWORKS_SECTION, &writeClockworks, &readClockworks);
