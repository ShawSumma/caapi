module plugins.game.cheats;

import base.array : Array;
import base.maybe : Maybe;
import base.names : ENUM_NAMES;
import base.numbers : lowerOf;
import base.stdio : printed;
import base.units : Time;
import client.sights : Arrival, arrivalsOf, sightAt, sightCount;
import common.character.controller : MovementMode;
import common.color : SpectralFilter, Spectrum;
import common.perception : Channel, DIALS, DIAL_GROUP_TITLES, DialGroup, GRAIN_FREQUENCIES, GrainBands, SHAPE_FREQUENCIES, SPECTRUM_BAND_NAMES, SurfaceBands, dialOf, dialText;
import contract.flags : Flags;
import plugins.crafting.crafting : Insight;
import plugins.crafting.inventory : Inventory;
import plugins.game.crafts : advanceCrafting;
import plugins.game.finding : goToSight;
import plugins.game.game : Game;
import plugins.game.hud : Box, Column, DIM, GOLD, Hud, LINE_CAPACITY, Panel, WHITE;
import plugins.game.names : displayName;
import plugins.game.senses : dial, isSeeing, toggleSense, undial, undialAll;
import plugins.game.ui : DialTurn, Screen, UiAction, UiKind;
import plugins.game.widgets : Choice, NameAt, RowButton, WIDE_COLUMNS, actOn, buttonRow, choiceGrid, choiceRows, heading, labelledButtons, markOf, titled, titledIn, windowOf;

enum uint SENSE_COLUMNS = 44;
enum Time FINISHING_TIME = Time(1e6f);

struct Cheat {
    NameAt label;
    void function(ref Game game) act;
}

const(char)[] fixedName(string text)(ref const Game game, uint index, char[] buffer) {
    return text;
}

immutable Cheat[4] BUILT_IN_CHEATS = [
    Cheat(&fixedName!"empty the inventory", &emptyInventory),
    Cheat(&fixedName!"finish the crafting queue", &finishCrafting),
    Cheat(&fixedName!"notice everything", &noticeEverything),
    Cheat(&fixedName!"own every upgrade", &ownEverything),
];

struct CheatScreen {
    string label;
    Screen screen;
}

immutable CheatScreen[2] CHEAT_SCREENS = [CheatScreen("every block and ware", Screen.catalog), CheatScreen("each sense by itself", Screen.senses)];

void emptyInventory(ref Game game) {
    game.inventory = Inventory.init;
}

void finishCrafting(ref Game game) {
    game.advanceCrafting(FINISHING_TIME);
}

void noticeEverything(ref Game game) {
    foreach (index; 0 .. game.crafting.insights.length) {
        game.learn(Insight(cast(ubyte) index));
    }
}

void ownEverything(ref Game game) {
    foreach (index; 0 .. game.crafting.upgrades.length) {
        game.owned.set(cast(uint) index);
    }
    foreach (extension; game.linkage.extensions) {
        extension.upgraded(game);
    }
}

const(Cheat)* cheatAt(ref const Game game, uint index) {
    if (index < BUILT_IN_CHEATS.length) {
        return &BUILT_IN_CHEATS[index];
    } else {
        return &game.linkage.cheats[index - BUILT_IN_CHEATS.length];
    }
}

const(char)[] cheatName(ref const Game game, uint index, char[] buffer) {
    return cheatAt(game, index).label(game, index, buffer);
}

const(char)[] modeName(ref const Game game, uint index, char[] buffer) {
    return ENUM_NAMES!MovementMode[index];
}

const(char)[] presetName(ref const Game game, uint index, char[] buffer) {
    return displayName(game.loaded.lenses.presets.ptr[index].name, buffer);
}

void runCheat(ref Game game, uint index) {
    cheatAt(game, index).act(game);
}

void chooseMode(ref Game game, uint index) {
    game.mode = cast(MovementMode) index;
}

void choosePreset(ref Game game, uint index) {
    game.toggleSense(index);
}

void buildSights(ref Hud hud, ref const Game game, ref Panel panel) {
    Array!uint offered;
    foreach (index; 0 .. sightCount(game.world.graph)) {
        Flags!Arrival arrivals = arrivalsOf(game.world.graph, index);
        foreach (arrival; 0 .. Arrival.max + 1) {
            if (arrivals.has(cast(Arrival) arrival)) {
                offered.append(sightAction(index, cast(Arrival) arrival));
            }
        }
    }
    if (offered.length > 0) {
        Choice choiceAt(uint index, char[] buffer) {
            uint action = offered.ptr[index];
            return Choice(arrivalTitle(game, action, buffer), actOn(&goToArrival, action), markOf(false));
        }
        heading(hud, panel, "go to the nearest");
        choiceGrid(hud, panel, 0, "", cast(uint) offered.length, &choiceAt);
    }
    offered.release();
}

uint sightAction(uint sight, Arrival arrival) {
    return sight * (Arrival.max + 1) + arrival;
}

void goToArrival(ref Game game, uint index) {
    if (goToSight(game, index / (Arrival.max + 1), cast(Arrival)(index % (Arrival.max + 1)))) {
        game.closeScreen();
    }
}

const(char)[] arrivalTitle(ref const Game game, uint action, char[] buffer) {
    const(char)[] title = sightAt(game.world.graph, action / (Arrival.max + 1)).title;
    final switch (cast(Arrival)(action % (Arrival.max + 1))) {
        case Arrival.beside:
        case Arrival.upon:
            return title;
        case Arrival.below:
            return printed(buffer, "%.*s, its end", cast(int) title.length, title.ptr);
    }
}

bool isModeChosen(ref const Game game, uint index) {
    return game.mode == index;
}

bool isSenseChosen(ref const Game game, uint index) {
    return game.isSeeing(index);
}

bool isNeverChosen(ref const Game game, uint index) {
    return false;
}

void buildCheats(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titledIn(hud, windowOf(hud, area, WIDE_COLUMNS), "cheats", "close", closing);
    Panel panel = hud.scrollPanel(content, Column.first);
    Choice screenAt(uint index, char[] buffer) {
        UiAction opening = {kind: UiKind.open, index: CHEAT_SCREENS[index].screen};
        return Choice(CHEAT_SCREENS[index].label, opening, markOf(false));
    }
    choiceRows(hud, game, panel, "move", MovementMode.max + 1, &modeName, &isModeChosen, &chooseMode);
    heading(hud, panel, "take and tune");
    choiceGrid(hud, panel, 0, "", CHEAT_SCREENS.length, &screenAt);
    buildSights(hud, game, panel);
    choiceRows(hud, game, panel, "do", cast(uint)(BUILT_IN_CHEATS.length + game.linkage.cheats.length), &cheatName, &isNeverChosen, &runCheat);
    choiceRows(hud, game, panel, "see", cast(uint) game.loaded.lenses.presets.length, &presetName, &isSenseChosen, &choosePreset);
    hud.closeScroll(panel, content, Column.first);
}

void dialDown(ref Game game, uint channel) {
    game.dial(cast(Channel) channel, DialTurn.down);
}

void dialUp(ref Game game, uint channel) {
    game.dial(cast(Channel) channel, DialTurn.up);
}

void dialBack(ref Game game, uint channel) {
    game.undial(cast(Channel) channel);
}

void dialAllBack(ref Game game, uint index) {
    game.undialAll();
}

const(char)[] directionText(ref const Spectrum look, char[] buffer) {
    return printed(buffer, "it looks along %.2f %.2f %.2f %.2f %.2f", cast(double) look[0], cast(double) look[1], cast(double) look[2], cast(double) look[3], cast(double) look[4]);
}

void surfaceBandRows(ref Hud hud, ref Panel panel, SurfaceBands bands) {
    char[LINE_CAPACITY] buffer;
    foreach (octave, frequency; SHAPE_FREQUENCIES) {
        hud.row(panel, printed(buffer[], "%.3f /block (waves %.0f blocks): x%.2f", cast(double) frequency, cast(double)(1 / frequency), cast(double)(1 + bands.added[octave])), DIM);
    }
}

void grainRows(ref Hud hud, ref Panel panel, GrainBands grain) {
    char[LINE_CAPACITY] buffer;
    foreach (octave, frequency; GRAIN_FREQUENCIES) {
        hud.row(panel, printed(buffer[], "%.2f /block: x%.2f, now at %.2f /block", cast(double) frequency, cast(double) grain.gains[octave], cast(double)(frequency * grain.scales[octave])), DIM);
    }
}

void spectrumRows(ref Hud hud, ref Panel panel, SpectralFilter filter) {
    char[LINE_CAPACITY] buffer;
    foreach (band, name; SPECTRUM_BAND_NAMES) {
        hud.row(panel, printed(buffer[], "band %zu %.*s: x%.2f, now at %.2f", band + 1, cast(int) name.length, name.ptr, cast(double) filter.gains[band], cast(double)(band + 1 + filter.shifts[band])), DIM);
    }
}

void groupRows(ref Hud hud, ref const Game game, ref Panel panel, DialGroup group) {
    char[LINE_CAPACITY] buffer;
    heading(hud, panel, DIAL_GROUP_TITLES[group]);
    final switch (group) {
        case DialGroup.firstEye:
            hud.row(panel, directionText(game.world.view.eye.looks[0], buffer[]), DIM);
            break;
        case DialGroup.secondEye:
            hud.row(panel, directionText(game.world.view.eye.looks[1], buffer[]), DIM);
            break;
        case DialGroup.thirdEye:
            hud.row(panel, directionText(game.world.view.eye.looks[2], buffer[]), DIM);
            break;
        case DialGroup.worldShapes:
            surfaceBandRows(hud, panel, game.world.view.shapes);
            break;
        case DialGroup.surfaceColor:
            surfaceBandRows(hud, panel, game.world.view.patches);
            break;
        case DialGroup.colorSpectrum:
            spectrumRows(hud, panel, game.world.view.spectrum);
            break;
        case DialGroup.grain:
            grainRows(hud, panel, game.world.view.grain);
            break;
        case DialGroup.body:
        case DialGroup.view:
        case DialGroup.warp:
        case DialGroup.sharpening:
        case DialGroup.shading:
        case DialGroup.oreSight:
        case DialGroup.soughtMarks:
            break;
    }
    foreach (channel, ref dial; DIALS) {
        if (dial.group == group) {
            float felt = game.perception.dialOf(cast(Channel) channel);
            float dialed = game.dialed[channel].value;
            char[LINE_CAPACITY] valued;
            const(char)[] value = dialText(cast(Channel) channel, felt, valued[]);
            const(char)[] label = printed(buffer[], "%.*s %.*s", cast(int) dial.label.length, dial.label.ptr, cast(int) value.length, value.ptr);
            uint color = WHITE;
            if (dialed != 0) {
                color = GOLD;
            }
            RowButton[3] buttons = [RowButton("-", actOn(&dialDown, cast(uint) channel)), RowButton("+", actOn(&dialUp, cast(uint) channel)), RowButton("0", actOn(&dialBack, cast(uint) channel))];
            labelledButtons(hud, panel, label, color, buttons[]);
        }
    }
}

bool isOverWorld(Screen screen) {
    return screen == Screen.senses;
}

void buildSenses(ref Hud hud, ref const Game game, Box area) {
    UiAction back = {kind: UiKind.open, index: Screen.cheats};
    float docked = lowerOf(area.w, hud.columns(SENSE_COLUMNS) + 2 * hud.padding());
    Box content = titled(hud, Box(area.x, area.y, docked, area.h), "senses", "back", back);
    Panel panel = hud.scrollPanel(content, Column.first);
    hud.row(panel, "what you feel, gold where dialed", DIM);
    buttonRow(hud, panel, "dial nothing", Maybe!UiAction.of(actOn(&dialAllBack, 0)));
    foreach (group; 0 .. DialGroup.max + 1) {
        groupRows(hud, game, panel, cast(DialGroup) group);
    }
    hud.closeScroll(panel, content, Column.first);
}
