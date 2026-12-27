module plugins.game.cheats;

import base.array : Array;
import base.maybe : Maybe;
import base.numbers : lowerOf;
import base.stdio : printed;
import base.units : Time;
import common.character.controller : MovementMode;
import common.color : SpectralFilter;
import common.perception : Channel, DIALS, DIAL_GROUP_TITLES, DialGroup, GRAIN_FREQUENCIES, GrainBands, SHAPE_FREQUENCIES, SPECTRUM_BAND_NAMES, SurfaceBands, dialText;
import plugins.crafting.crafting : Insight;
import plugins.crafting.inventory : Inventory;
import plugins.game.circuits : circuitAt, circuitCount, layChosen;
import plugins.game.crafts : advanceCrafting;
import plugins.game.destinations : Destination, goToDestination, listDestinations;
import plugins.game.game : Game;
import plugins.game.guide : isBefore;
import plugins.game.hud : Box, Column, DIM, GOLD, Hud, LINE_CAPACITY, Panel, WHITE;
import plugins.game.input : CLOSE_LABEL;
import plugins.game.names : displayName;
import plugins.game.senses : dial, isSeeing, toggleSense, undial, undialAll;
import plugins.game.ui : DialTurn, Screen, UiAction, UiKind;
import plugins.game.widgets : Choice, NameAt, RowButton, WIDE_COLUMNS, actOn, buttonRow, choiceGrid, choiceRows, foldRow, foldingOf, groupedGrid, heading, labelledButtons, markOf, titled, titledIn, windowOf;

enum uint SENSE_COLUMNS = 44;
enum string SET_MARK = " *";
enum string EYE_ABOUT = "Light has 5 basic colors. Your eye has 3 receptors, and what each takes in is shown as one of the 3 lights of your screen. The shares say how much of each basic color a receptor takes in. Below 0% it takes that much away.";
enum Time FINISHING_TIME = Time(1e6f);
immutable string[MovementMode.max + 1] MODE_TITLES = [MovementMode.walk: "Walking", MovementMode.fly: "Flying", MovementMode.noclip: "Flying through walls"];

enum CheatGroup : ubyte {
    having,
    body,
}

enum CheatSection : ubyte {
    having,
    movement,
    body,
    senses,
    circuits,
    places,
}

void foldCheats(ref Game game, uint section) {
    CheatSection which = cast(CheatSection) section;
    game.cheatsShown.put(which, !game.cheatsShown.has(which));
}

bool isShown(ref Hud hud, ref const Game game, ref Panel panel, const(char)[] title, CheatSection section) {
    bool shown = game.cheatsShown.has(section);
    foldRow(hud, panel, title, foldingOf(shown), actOn(&foldCheats, section));
    return shown;
}

struct Cheat {
    NameAt label;
    void function(ref Game game) act;
    CheatGroup group;
}

const(char)[] fixedName(string text)(ref const Game game, uint index, char[] buffer) {
    return text;
}

immutable Cheat[4] BUILT_IN_CHEATS = [
    Cheat(&fixedName!"Empty the inventory", &emptyInventory, CheatGroup.having),
    Cheat(&fixedName!"Finish all crafting", &finishCrafting, CheatGroup.having),
    Cheat(&fixedName!"Get all upgrades", &ownEverything, CheatGroup.having),
    Cheat(&fixedName!"Notice everything", &noticeEverything, CheatGroup.having),
];

struct CheatScreen {
    string label;
    Screen screen;
    CheatGroup group;
}

immutable CheatScreen[2] CHEAT_SCREENS = [CheatScreen("All items", Screen.catalog, CheatGroup.having), CheatScreen("Adjust senses", Screen.senses, CheatGroup.body)];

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

const(char)[] modeName(ref const Game game, uint index, char[] buffer) {
    return MODE_TITLES[index];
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

void buildPlaces(ref Hud hud, ref const Game game, ref Panel panel) {
    Array!Destination list;
    listDestinations(game.world.graph, game.tables.areaKinds.slice(), list);
    const(char)[] groupAt(uint index) {
        return list.ptr[index].groupTitle;
    }
    Choice choiceAt(uint index, char[] buffer) {
        return Choice(list.ptr[index].title, actOn(&visitPlace, index), markOf(false));
    }
    if (list.length > 0 && isShown(hud, game, panel, "Go to a place", CheatSection.places)) {
        groupedGrid(hud, panel, cast(uint) list.length, &groupAt, &choiceAt);
    }
    list.release();
}

void keepSorted(ref const Game game, ref Array!uint listed, uint item, NameAt nameAt) {
    char[LINE_CAPACITY] itemBuffer;
    char[LINE_CAPACITY] otherBuffer;
    const(char)[] name = nameAt(game, item, itemBuffer[]);
    size_t at = listed.length;
    listed.append(item);
    while (at > 0 && isBefore(name, nameAt(game, listed.ptr[at - 1], otherBuffer[]))) {
        listed.ptr[at] = listed.ptr[at - 1];
        at -= 1;
    }
    listed.ptr[at] = item;
}

const(char)[] cheatName(ref const Game game, uint index, char[] buffer) {
    if (index < CHEAT_SCREENS.length) {
        return CHEAT_SCREENS[index].label;
    } else {
        uint cheat = index - cast(uint) CHEAT_SCREENS.length;
        return cheatAt(game, cheat).label(game, cheat, buffer);
    }
}

void buildSenseRows(ref Hud hud, ref const Game game, ref Panel panel) {
    Array!uint listed;
    foreach (index; 0 .. cast(uint) game.loaded.lenses.presets.length) {
        keepSorted(game, listed, index, &presetName);
    }
    Choice choiceAt(uint index, char[] buffer) {
        uint preset = listed.ptr[index];
        return Choice(presetName(game, preset, buffer), actOn(&choosePreset, preset), markOf(isSenseChosen(game, preset)));
    }
    choiceGrid(hud, panel, 0, "", cast(uint) listed.length, &choiceAt);
    listed.release();
}

void buildCheatGroup(ref Hud hud, ref const Game game, ref Panel panel, CheatGroup group) {
    Array!uint listed;
    foreach (index; 0 .. cast(uint)(CHEAT_SCREENS.length + BUILT_IN_CHEATS.length + game.linkage.cheats.length)) {
        if (groupAt(game, index) == group) {
            keepSorted(game, listed, index, &cheatName);
        }
    }
    Choice choiceAt(uint index, char[] buffer) {
        uint shown = listed.ptr[index];
        UiAction action = {kind: UiKind.open};
        if (shown < CHEAT_SCREENS.length) {
            action.index = CHEAT_SCREENS[shown].screen;
        } else {
            action = actOn(&runCheat, shown - cast(uint) CHEAT_SCREENS.length);
        }
        return Choice(cheatName(game, shown, buffer), action, markOf(false));
    }
    choiceGrid(hud, panel, 0, "", cast(uint) listed.length, &choiceAt);
    listed.release();
}

void buildCircuits(ref Hud hud, ref const Game game, ref Panel panel) {
    Choice choiceAt(uint index, char[] buffer) {
        return Choice(circuitAt(game, index).title, actOn(&layChosen, index), markOf(false));
    }
    choiceGrid(hud, panel, 0, "", circuitCount(game), &choiceAt);
}

CheatGroup groupAt(ref const Game game, uint index) {
    if (index < CHEAT_SCREENS.length) {
        return CHEAT_SCREENS[index].group;
    } else {
        return cheatAt(game, index - cast(uint) CHEAT_SCREENS.length).group;
    }
}

void visitPlace(ref Game game, uint index) {
    if (goToDestination(game, index)) {
        game.closeScreen();
    }
}

bool isModeChosen(ref const Game game, uint index) {
    return game.mode == index;
}

bool isSenseChosen(ref const Game game, uint index) {
    return game.isSeeing(index);
}

void buildCheats(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titledIn(hud, windowOf(hud, area, WIDE_COLUMNS), "Cheats", CLOSE_LABEL, closing);
    Panel panel = hud.scrollPanel(content, Column.first);
    if (isShown(hud, game, panel, "Items and progress", CheatSection.having)) {
        buildCheatGroup(hud, game, panel, CheatGroup.having);
    }
    if (isShown(hud, game, panel, "Movement", CheatSection.movement)) {
        choiceRows(hud, game, panel, "", MovementMode.max + 1, &modeName, &isModeChosen, &chooseMode);
    }
    if (isShown(hud, game, panel, "Your body", CheatSection.body)) {
        buildCheatGroup(hud, game, panel, CheatGroup.body);
    }
    if (isShown(hud, game, panel, "Ways of seeing", CheatSection.senses)) {
        buildSenseRows(hud, game, panel);
    }
    if (isShown(hud, game, panel, "Build a circuit", CheatSection.circuits)) {
        buildCircuits(hud, game, panel);
    }
    buildPlaces(hud, game, panel);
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

void surfaceBandRows(ref Hud hud, ref Panel panel, SurfaceBands bands) {
    char[LINE_CAPACITY] buffer;
    foreach (octave, frequency; SHAPE_FREQUENCIES) {
        hud.row(panel, printed(buffer[], "Waves %.0f blocks long: %.0f%%", cast(double)(1 / frequency), 100.0 * (1 + bands.added[octave])), DIM);
    }
}

void grainRows(ref Hud hud, ref Panel panel, GrainBands grain) {
    char[LINE_CAPACITY] buffer;
    foreach (octave, frequency; GRAIN_FREQUENCIES) {
        hud.row(panel, printed(buffer[], "Waves %.2f blocks long: %.0f%%, now %.2f blocks", cast(double)(1 / frequency), 100.0 * grain.gains[octave], cast(double)(1 / (frequency * grain.scales[octave]))), DIM);
    }
}

void spectrumRows(ref Hud hud, ref Panel panel, SpectralFilter filter) {
    char[LINE_CAPACITY] buffer;
    foreach (band, name; SPECTRUM_BAND_NAMES) {
        hud.row(panel, printed(buffer[], "%.*s: %.0f%%, moved by %.1f colors", cast(int) name.length, name.ptr, 100.0 * filter.gains[band], cast(double) filter.shifts[band]), DIM);
    }
}

void groupRows(ref Hud hud, ref const Game game, ref Panel panel, DialGroup group) {
    char[LINE_CAPACITY] buffer;
    heading(hud, panel, DIAL_GROUP_TITLES[group]);
    if (group == DialGroup.firstEye) {
        hud.row(panel, EYE_ABOUT, DIM);
    }
    final switch (group) {
        case DialGroup.worldShapes:
            surfaceBandRows(hud, panel, game.world.view.bend.bands);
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
        case DialGroup.firstEye:
        case DialGroup.secondEye:
        case DialGroup.thirdEye:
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
            float dialed = game.dialed[channel].value;
            char[LINE_CAPACITY] valued;
            const(char)[] value = dialText(game.perception, cast(Channel) channel, valued[]);
            string mark = "";
            uint color = WHITE;
            if (dialed != 0) {
                mark = SET_MARK;
                color = GOLD;
            }
            const(char)[] label = printed(buffer[], "%.*s %.*s%.*s", cast(int) dial.label.length, dial.label.ptr, cast(int) value.length, value.ptr, cast(int) mark.length, mark.ptr);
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
    Box content = titled(hud, Box(area.x, area.y, docked, area.h), "Adjust senses", "Back", back);
    Panel panel = hud.scrollPanel(content, Column.first);
    hud.row(panel, "What your senses do now. A star marks what you set here.", DIM);
    buttonRow(hud, panel, "Reset all", Maybe!UiAction.of(actOn(&dialAllBack, 0)));
    foreach (group; 0 .. DialGroup.max + 1) {
        groupRows(hud, game, panel, cast(DialGroup) group);
    }
    hud.closeScroll(panel, content, Column.first);
}
