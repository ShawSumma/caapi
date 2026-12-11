module plugins.game.screens;

import core.stdc.math : ceilf, fabsf, floorf;
import core.stdc.string : strlen;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES, textFor;
import base.numbers : higherOf, lowerOf;
import base.stdio : printed;
import base.units : Length, Time;
import client.drawing : ScreenPoint;
import client.sights : Arrival, arrivalsOf, sightAt, sightCount;
import common.material : isHidden;
import client.plugins : sceneCount,sceneParametersAt, sceneTitleAt, worldCount, worldTitleAt;
import common.character.controller : MovementMode;
import common.color : SpectralFilter, Spectrum;
import common.perception : Channel, DIALS, DIAL_GROUP_TITLES, DialGroup, GRAIN_FREQUENCIES, GrainBands, SHAPE_FREQUENCIES, SPECTRUM_BAND_NAMES, SurfaceBands, dialOf, dialText, presets;
import common.position : Position;
import common.worldgen.climate : Climate;
import common.worldgen.structure : edgeCells, edgeLength;
import plugins.api.api : Parameter;
import plugins.crafting.crafting : HAND, Insight, Product, Recipe, Reward, Station, Taken, canCraft, insights, recipes, upgrades;
import plugins.crafting.inventory : ALL_SLOTS, EQUIPMENT_SLOTS, HOTBAR_SLOTS, Inventory, PACK_ROWS, SLOT_COUNT, Stack, Wears, wearsOf;
import plugins.crafting.items : Item, ItemKind, itemCount;
import plugins.api.flags : Flags;
import plugins.game.finding : SightVisit, goToSight, visitOf;
import plugins.game.equipment : slotTitle;
import plugins.game.craftable : CRAFTABLE_COUNT, Craftable, Listing, headingOf, listingsAt;
import plugins.game.guide : aboutOf, buildGuideScreen, buildQuests;
import plugins.game.landing : Earning, earningOf, isFirstEarning, isReached, placeCount;
import plugins.api.api : Sight, SightKind;
import plugins.game.air : Air, CellReading, LEAST_BURN_THAT_LIGHTS, airAround, cellReadingOf, hasAirCell, isUnlit;
import plugins.game.bindings : Bound, Rules, boundCount, infoOf, isAllowed;
import plugins.game.config : SETTING_RANGES, Setting, shareOf, valueAtShare;
import plugins.game.clones : Clone, LEAST_LOOP_SECONDS, NO_SPOOL_HELD, Tape, canTradeWith, cloneIndexOf, copySpool, deleteClone, heldTape, retimeHeld;
import plugins.game.roles : spoolItem;
import plugins.game.game : Act, BeaconSighting, Crafting, Deleting, DialTurn, FEW_CRAFTS, Game, JournalTab, Note, MARK_REACH, MOST_CHOICES, MOST_MARKS, MenuStage, NameOwner,PickKind, RecipePlan, SaveEntry, SaveState, Saving, Screen, UiAction, UiKind, Unfolded, WorldPick, craftStationOf, extensions, isCatalogued, isSameCraft, timeOf, toolFor;
import plugins.game.hud :BAR_SHARE, Box, CYAN, Column, DIM, describe, FrameMeter, GOLD, Hud, LINE_CAPACITY, NAME_CAPACITY, Panel, RAISED, RED, RIM, ROUTE_COLOR, SOLID, STRIP_CELLS, TRASH, WHITE, cloneTitle, craftIcon, craftLabel, displayName, displays, faded, geneStrip, itemName, placeTitle, riseOf, shownName, craftWait, rewardTitle, stackName, stationName, strainColor, toolName;
import plugins.game.icons : TRASH_DRAWING;
import plugins.game.input : Controls, keyLabel;
import plugins.game.surveying : footnoteOf;

enum float LEAST_CELL_LINES = 1.4f;
immutable string[SightKind.max + 1] START_KIND_TITLES = [SightKind.place: "landmarks", SightKind.ground: "kinds of ground", SightKind.sought: "things to find"];
enum string FOLDED_SIGN = "+";
enum string UNFOLDED_SIGN = "-";
enum float PROGRESS_LABEL_SHARE = 0.4f;
enum float PROGRESS_FILL = 0.6f;
enum uint SECONDS_PER_MINUTE_WHOLE = 60;
enum uint SLIDER_NOTCHES = 40;
enum uint CRAFT_COLUMNS = 34;
enum uint WINDOW_COLUMNS = 80;
enum uint CONTROL_COLUMNS = 34;
enum uint LABEL_COLUMNS = 10;
enum float WAITING_SHADE = 0.35f;
enum float NEVER_SHADE = 0.55f;
enum float WARM = 0.3f;
enum float WET = 0.3f;
enum uint MENU_FIXED_ROWS = 3;
enum uint WORLDS_FIRST_ROW = 1;
enum uint NEW_WORLD_FIRST_ROW = 2;
enum float LIST_SHARE = 0.45f;
enum float SECONDS_PER_MINUTE = 60;
enum float SECONDS_PER_HOUR = 3600;
enum uint CHEAT_LABEL_COLUMNS = 7;
enum uint SENSE_COLUMNS = 44;
enum Time FINISHING_TIME = Time(1e6f);
enum string INVENTORY_SHEET = "inventory";
enum string SURROUNDINGS_SHEET = "surroundings";
enum string CATALOG_SHEET = "catalog";
enum uint SHEETS_AFTER_EXTRA = 2;
enum uint STRAIN_COLUMNS = 22;
enum string WORLD_START = "where the world starts";
enum string TRASH_HINT = "trash: what is in it is destroyed when this closes";
enum string CANCEL_HINT = "click cancels one, right click three, crouch click every one like it";

alias SheetBuild = void function(ref Hud hud, ref const Game game, Box content);
alias MachineBuild = void function(ref Hud hud, ref const Game game, Box area);
alias NameAt = const(char)[] function(ref const Game game, uint index, char[] buffer);

struct Sheet {
    string name;
    SheetBuild build;
}

struct Cheat {
    NameAt label;
    void function(ref Game game) act;
}

__gshared Array!Sheet extraSheets;
__gshared Array!MachineBuild machineScreens;
__gshared Array!Cheat cheats;

const(char)[] fixedName(string text)(ref const Game game, uint index, char[] buffer) {
    return text;
}

immutable Cheat[4] BUILT_IN_CHEATS = [
    Cheat(&fixedName!"empty the inventory", &emptyInventory),
    Cheat(&fixedName!"finish the crafting queue", &finishCrafting),
    Cheat(&fixedName!"notice everything", &noticeEverything),
    Cheat(&fixedName!"own every upgrade", &ownEverything),
];

void emptyInventory(ref Game game) {
    game.inventory = Inventory.init;
}

void finishCrafting(ref Game game) {
    game.advanceCrafting(FINISHING_TIME);
}

void noticeEverything(ref Game game) {
    foreach (index; 0 .. insights().length) {
        game.learn(Insight(cast(ubyte) index));
    }
}

void ownEverything(ref Game game) {
    foreach (index; 0 .. upgrades().length) {
        game.owned.set(cast(uint) index);
    }
    foreach (ref extension; extensions.slice()) {
        extension.upgraded(game);
    }
}

const(Cheat)* cheatAt(uint index) {
    if (index < BUILT_IN_CHEATS.length) {
        return &BUILT_IN_CHEATS[index];
    } else {
        return &cheats.ptr[index - BUILT_IN_CHEATS.length];
    }
}

const(char)[] cheatName(ref const Game game, uint index, char[] buffer) {
    return cheatAt(index).label(game, index, buffer);
}

const(char)[] modeName(ref const Game game, uint index, char[] buffer) {
    return ENUM_NAMES!MovementMode[index];
}

const(char)[] presetName(ref const Game game, uint index, char[] buffer) {
    return displayName(presets.ptr[index].name, buffer);
}

void runCheat(ref Game game, uint index) {
    cheatAt(index).act(game);
}

void chooseMode(ref Game game, uint index) {
    game.mode = cast(MovementMode) index;
}

void choosePreset(ref Game game, uint index) {
    game.toggleSense(index);
}

void goToPlace(ref Game game, uint index) {
    Maybe!Position target = game.placeOf(index);
    if (target.exists) {
        game.placeAt(target.value, Length(0));
    }
}

void chooseLead(ref Game game, uint index) {
    if (game.led == MaybeIndex!uint.of(index)) {
        game.leadTo(MaybeIndex!uint.init);
    } else {
        game.leadTo(MaybeIndex!uint.of(index));
    }
}

void removePlace(ref Game game, uint index) {
    game.removeMark(index - 1);
}

void renameMark(ref Game game, uint index) {
    game.startNaming(NameOwner.mark, index - 1, game.marks.ptr[index - 1].name);
}

void renameClone(ref Game game, uint id) {
    MaybeIndex!uint found = cloneIndexOf(game, id);
    if (found.exists) {
        game.startNaming(NameOwner.clone, id, game.clones.ptr[found.value].name);
    }
}

void showClone(ref Game game, uint id) {
    game.openClone(id);
}

void removeClone(ref Game game, uint id) {
    game.deleteClone(id);
    if (game.screen == Screen.clone) {
        game.openScreen(Screen.clones);
    }
}

bool isNaming(ref const Game game, NameOwner owner, uint id) {
    return game.naming.exists && game.naming.value.owner == owner && game.naming.value.id == id;
}

const(char)[] typedName(ref const Game game, char[] buffer) {
    return printed(buffer, "name: %.*s_  (Enter keeps it, Esc cancels)", cast(int) game.naming.value.text.length, game.naming.value.text.text.ptr);
}

void markHere(ref Game game, uint index) {
    game.toggleMark();
}

struct RowButton {
    string label;
    UiAction action;
}

void labelledButtons(ref Hud hud, ref Panel panel, const(char)[] label, uint color, const(RowButton)[] buttons) {
    float pad = hud.padding();
    size_t longest = 0;
    foreach (ref button; buttons) {
        longest = higherOf(longest, button.label.length);
    }
    float each = hud.columns(cast(uint) longest + 2);
    float all = buttons.length * (each + pad) - pad;
    if (hud.textWidth(label) + pad + all > panel.width) {
        hud.row(panel, label, color);
        label = "";
    }
    if (panel.takes(1)) {
        if (label.length > 0) {
            hud.clippedText(panel.x, panel.y, panel.width - all - pad, label, color);
        }
        float width = lowerOf(each, (panel.width - pad * (buttons.length - 1)) / buttons.length);
        float x = panel.x + panel.width - buttons.length * (width + pad) + pad;
        foreach (ref button; buttons) {
            hud.button(Box(x, panel.y, width, panel.row - hud.scale), button.label, Maybe!UiAction.of(button.action));
            x += width + pad;
        }
        panel.advance();
    }
}

void placeRow(ref Hud hud, ref const Game game, ref Panel panel, uint index, Position target) {
    char[LINE_CAPACITY] buffer;
    char[LINE_CAPACITY] named;
    BeaconSighting seen = game.sightingOfPlace(target);
    float rise = riseOf(game, seen);
    const(char)[] name = placeTitle(game, index, named[]);
    const(char)[] label = printed(buffer[], "%.*s  %.1f away, %.1f %s", cast(int) name.length, name.ptr, cast(double) seen.distance.value, cast(double) fabsf(rise), textFor(rise >= 0, "up".ptr, "down".ptr));
    char[LINE_CAPACITY] typing;
    if (index > 0 && isNaming(game, NameOwner.mark, index - 1)) {
        label = typedName(game, typing[]);
    }
    uint color = WHITE;
    string leading = "lead";
    if (game.led == MaybeIndex!uint.of(index)) {
        color = ROUTE_COLOR;
        leading = "stop";
    }
    RowButton[4] buttons;
    uint count = 0;
    if (game.rules == Rules.creative) {
        buttons[count] = RowButton("go to", actOn(&goToPlace, index));
        count += 1;
    }
    buttons[count] = RowButton(leading, actOn(&chooseLead, index));
    count += 1;
    if (index > 0) {
        buttons[count] = RowButton("rename", actOn(&renameMark, index));
        buttons[count + 1] = RowButton("remove", actOn(&removePlace, index));
        count += 2;
    }
    labelledButtons(hud, panel, label, color, buttons[0 .. count]);
}

void buildMap(ref Hud hud, ref const Game game, Box area) {
    char[LINE_CAPACITY] buffer;
    float pad = hud.padding();
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "map and marks  (M or Esc closes)", "close", closing);
    float side = lowerOf(content.h, content.w / 3);
    float radius = side / 2;
    hud.drawDisk(game, ScreenPoint(content.x + radius, content.y + radius), radius);
    Box list = Box(content.x + side + pad, content.y, content.w - side - pad, content.h);
    Panel panel = hud.scrollPanel(list, Column.first);
    MaybeIndex!uint near = game.markWithin(MARK_REACH);
    if (near.exists) {
        char[LINE_CAPACITY] named;
        const(char)[] name = placeTitle(game, near.value + 1, named[]);
        buttonRow(hud, panel, printed(buffer[], "unmark %.*s, where you stand", cast(int) name.length, name.ptr), Maybe!UiAction.of(actOn(&markHere, 0)));
    } else if (game.marks.length < MOST_MARKS) {
        buttonRow(hud, panel, "mark this place", Maybe!UiAction.of(actOn(&markHere, 0)));
    } else {
        buttonRow(hud, panel, printed(buffer[], "%u marks is all you can keep", MOST_MARKS), Maybe!UiAction.init);
    }
    heading(hud, panel, "places; green has the route");
    foreach (index; 0 .. cast(uint) game.marks.length + 1) {
        Maybe!Position target = game.placeOf(index);
        if (target.exists) {
            placeRow(hud, game, panel, index, target.value);
        }
    }
    if (game.rules == Rules.creative && sightCount(game.world.graph) > 0) {
        heading(hud, panel, "everything in this world");
        hud.row(panel, "each goes to the one nearest the start", DIM);
        foreach (index; 0 .. sightCount(game.world.graph)) {
            sightRow(hud, game, panel, index);
        }
    }
    hud.closeScroll(panel, list, Column.first);
}

uint sightAction(uint sight, Arrival arrival) {
    return sight * (Arrival.max + 1) + arrival;
}

void goToArrival(ref Game game, uint index) {
    if (goToSight(game, index / (Arrival.max + 1), cast(Arrival)(index % (Arrival.max + 1)))) {
        game.closeScreen();
    }
}

string arrivalLabel(Flags!Arrival offered, Arrival arrival) {
    final switch (arrival) {
        case Arrival.beside:
            if (offered.has(Arrival.upon)) {
                return "way up";
            } else {
                return "go to";
            }
        case Arrival.upon:
            if (offered.has(Arrival.beside)) {
                return "on it";
            } else {
                return "go to";
            }
        case Arrival.below:
            return "its end";
    }
}

void sightRow(ref Hud hud, ref const Game game, ref Panel panel, uint index) {
    Flags!Arrival offered = arrivalsOf(game.world.graph, index);
    RowButton[Arrival.max + 1] buttons;
    uint count = 0;
    foreach (arrival; 0 .. Arrival.max + 1) {
        if (offered.has(cast(Arrival) arrival)) {
            buttons[count] = RowButton(arrivalLabel(offered, cast(Arrival) arrival), actOn(&goToArrival, sightAction(index, cast(Arrival) arrival)));
            count += 1;
        }
    }
    if (count > 0) {
        char[LINE_CAPACITY] buffer;
        const(char)[] title = sightAt(game.world.graph, index).title;
        const(char)[] label = title;
        SightVisit visit = visitOf(game, index);
        uint color = WHITE;
        if (visit.at.exists) {
            double away = game.sightingOfPlace(visit.at.value).distance.value;
            color = CYAN;
            if (visit.corners > 0) {
                label = printed(buffer[], "%.*s  %.1f away, %u corners searched", cast(int) title.length, title.ptr, away, visit.corners);
            } else {
                label = printed(buffer[], "%.*s  %.1f away", cast(int) title.length, title.ptr, away);
            }
        }
        labelledButtons(hud, panel, label, color, buttons[0 .. count]);
    }
}

void buildClones(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "your clones", "close", closing);
    Panel panel = hud.scrollPanel(content, Column.first);
    if (game.clones.length == 0) {
        hud.row(panel, "none yet: press the record key, do something, press it again", WHITE);
    }
    foreach (clone; game.clones.slice()) {
        char[LINE_CAPACITY] named;
        char[LINE_CAPACITY] buffer;
        const(char)[] name = cloneTitle(*clone, named[]);
        const(char)[] label = printed(buffer[], "%.*s  %.1f away, %u second loop", cast(int) name.length, name.ptr, cast(double) game.sightingOfPlace((*clone).state.position).distance.value, (*clone).tape.wholeSeconds());
        RowButton[2] buttons = [RowButton("open", actOn(&showClone, (*clone).id)), RowButton("delete", actOn(&removeClone, (*clone).id))];
        labelledButtons(hud, panel, label, WHITE, buttons[]);
    }
    hud.closeScroll(panel, content, Column.first);
}

void buildClone(ref Hud hud, ref const Game game, Box area) {
    float pad = hud.padding();
    float row = hud.rowHeight();
    UiAction back = {kind: UiKind.open, index: Screen.clones};
    MaybeIndex!uint found = cloneIndexOf(game, game.shownClone);
    if (!found.exists) {
        titled(hud, area, "that clone is gone", "back", back);
    } else {
        const(Clone)* clone = game.clones.ptr[found.value];
        char[LINE_CAPACITY] named;
        char[LINE_CAPACITY] typing;
        const(char)[] title = cloneTitle(*clone, named[]);
        if (isNaming(game, NameOwner.clone, clone.id)) {
            title = typedName(game, typing[]);
        }
        Box content = titled(hud, area, title, "back", back);
        float half = (content.w - pad) / 2;
        hud.button(Box(content.x, content.y, half, row - hud.scale), "rename", Maybe!UiAction.of(actOn(&renameClone, clone.id)));
        hud.button(Box(content.x + half + pad, content.y, half, row - hud.scale), "delete; what it holds comes to you", Maybe!UiAction.of(actOn(&removeClone, clone.id)));
        bool near = canTradeWith(game, *clone);
        string hint = "walk up to it to give and take";
        if (near) {
            hint = "click moves stacks as in your inventory; crouch click sends one across";
        }
        hud.clippedText(content.x, content.y + row, content.w, hint, DIM);
        float wide = (content.w - 4 * pad) / 2;
        float cell = lowerOf(hud.hotbarSide(), wide / HOTBAR_SLOTS - pad);
        Maybe!Stack hovered;
        float top = content.y + 3 * row;
        float right = content.x + wide + 4 * pad;
        hud.clippedText(content.x, top, wide, "what the clone has", GOLD);
        slotGrid(hud, clone.inventory, UiKind.cloneSlot, content.x, top + row, cell, hovered);
        hud.clippedText(right, top, wide, "what you have", GOLD);
        slotGrid(hud, game.inventory, UiKind.slot, right, top + row, cell, hovered);
        float worn = top + row + (PACK_ROWS + 1) * (cell + pad) + 2 * pad;
        hud.clippedText(content.x, worn, wide, "what the clone has equipped", GOLD);
        equipmentRow(hud, clone.inventory, UiKind.cloneSlot, content.x, worn + row, cell, hovered);
        if (hovered.exists && !hovered.value.isEmpty) {
            stackTooltip(hud, game, hovered.value);
        }
    }
}

void retimeSpool(ref Game game, uint seconds) {
    retimeHeld(game, seconds);
}

void copyHeldSpool(ref Game game, uint index) {
    copySpool(game);
}

void buildSpoolEditor(ref Hud hud, ref const Game game, Box area) {
    char[LINE_CAPACITY] buffer;
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "spool editor", "close", closing);
    Panel panel = hud.scrollPanel(content, Column.first);
    MaybeIndex!uint tape = heldTape(game);
    if (!tape.exists) {
        hud.row(panel, NO_SPOOL_HELD, WHITE);
        hud.row(panel, "a spool is written by recording a clone (the record key) with a blank spool in your inventory", DIM);
    } else {
        const(Tape)* held = &game.tapes.ptr[tape.value];
        uint seconds = held.wholeSeconds();
        heading(hud, panel, "the spool in your hand");
        hud.row(panel, printed(buffer[], "its clone repeats every %u seconds", seconds), WHITE);
        hud.row(panel, "loops last whole seconds, so clones on loops of 2 and 3 seconds meet again every 6", DIM);
        RowButton[2] lengths = [RowButton("1 s shorter", actOn(&retimeSpool, higherOf(seconds, LEAST_LOOP_SECONDS + 1) - 1)), RowButton("1 s longer", actOn(&retimeSpool, seconds + 1))];
        labelledButtons(hud, panel, "loop length", WHITE, lengths[]);
        hud.row(panel, "shortening cuts the end of what was recorded; lengthening stands still at the end", DIM);
        heading(hud, panel, "copy");
        uint blanks = game.inventory.countOfKind(Stack(spoolItem, 1));
        hud.row(panel, printed(buffer[], "a copy uses a blank spool (you have %u); it plays on a plain body, and each copy of a copy loses more: the second places nothing, the third stands still", blanks), DIM);
        Maybe!UiAction copying;
        if (blanks > 0) {
            copying = Maybe!UiAction.of(actOn(&copyHeldSpool, 0));
        }
        buttonRow(hud, panel, "copy it onto a blank spool", copying);
    }
    hud.closeScroll(panel, content, Column.first);
}

UiAction actOn(Act act, uint index) {
    UiAction made = {kind: UiKind.act, index: index, act: act};
    return made;
}

alias IsChosen = bool function(ref const Game game, uint index);

bool isModeChosen(ref const Game game, uint index) {
    return game.mode == index;
}

bool isSenseChosen(ref const Game game, uint index) {
    return game.isSeeing(index);
}

bool isNeverChosen(ref const Game game, uint index) {
    return false;
}

struct Choice {
    const(char)[] label;
    UiAction action;
    Mark mark;
}

enum Mark : ubyte {
    plain,
    chosen,
}

alias ChoiceAt = Choice delegate(uint index, char[] buffer);

void choiceGrid(ref Hud hud, ref Panel panel, float indent, const(char)[] label, uint count, scope ChoiceAt choiceAt) {
    char[LINE_CAPACITY] buffer;
    float pad = hud.padding();
    size_t longest = 0;
    foreach (index; 0 .. count) {
        longest = higherOf(longest, choiceAt(index, buffer[]).label.length);
    }
    float room = panel.width - indent;
    uint across = higherOf(cast(uint) floorf((room + pad) / (hud.columns(cast(uint) longest + 2) + pad)), 1u);
    float width = (room - (across - 1) * pad) / across;
    uint first = 0;
    while (first < count) {
        if (panel.takes(1)) {
            if (first == 0 && label.length > 0) {
                hud.clippedText(panel.x, panel.y, indent - pad, label, GOLD);
            }
            foreach (index; first .. lowerOf(first + across, count)) {
                Box cell = Box(panel.x + indent + (index - first) * (width + pad), panel.y, width, panel.row - hud.scale);
                Choice choice = choiceAt(index, buffer[]);
                hud.button(cell, choice.label, Maybe!UiAction.of(choice.action));
                final switch (choice.mark) {
                    case Mark.plain:
                        break;
                    case Mark.chosen:
                        hud.outline(cell, 2 * hud.scale, GOLD);
                        break;
                }
            }
            panel.advance();
        }
        first += across;
    }
}

Mark markOf(bool chosen) {
    if (chosen) {
        return Mark.chosen;
    } else {
        return Mark.plain;
    }
}

void choiceRows(ref Hud hud, ref const Game game, ref Panel panel, const(char)[] label, uint count, NameAt nameAt, IsChosen isChosen, Act act) {
    Choice choiceAt(uint index, char[] buffer) {
        return Choice(nameAt(game, index, buffer), actOn(act, index), markOf(isChosen(game, index)));
    }
    choiceGrid(hud, panel, hud.columns(CHEAT_LABEL_COLUMNS), label, count, &choiceAt);
}

void buildCheats(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "cheats", "close", closing);
    Panel panel = hud.scrollPanel(content, Column.first);
    choiceRows(hud, game, panel, "move", MovementMode.max + 1, &modeName, &isModeChosen, &chooseMode);
    choiceRows(hud, game, panel, "see", cast(uint) presets.length, &presetName, &isSenseChosen, &choosePreset);
    choiceRows(hud, game, panel, "do", cast(uint)(BUILT_IN_CHEATS.length + cheats.length), &cheatName, &isNeverChosen, &runCheat);
    UiAction travelling = {kind: UiKind.open, index: Screen.map};
    buttonRow(hud, panel, "go to anything in this world", Maybe!UiAction.of(travelling));
    UiAction dialling = {kind: UiKind.open, index: Screen.senses};
    buttonRow(hud, panel, "dial each sense by itself", Maybe!UiAction.of(dialling));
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
    hud.row(panel, "what you feel; gold is dialed", DIM);
    buttonRow(hud, panel, "dial nothing", Maybe!UiAction.of(actOn(&dialAllBack, 0)));
    foreach (group; 0 .. DialGroup.max + 1) {
        groupRows(hud, game, panel, cast(DialGroup) group);
    }
    hud.closeScroll(panel, content, Column.first);
}

uint addMachineScreen(MachineBuild build) {
    machineScreens.append(build);
    return cast(uint) machineScreens.length - 1;
}

uint sheetCount(Rules rules) {
    uint always = cast(uint) extraSheets.length + SHEETS_AFTER_EXTRA;
    final switch (rules) {
        case Rules.survival:
            return always;
        case Rules.creative:
            return always + 1;
    }
}

string sheetName(uint sheet) {
    uint extra = cast(uint) extraSheets.length;
    if (sheet == 0) {
        return INVENTORY_SHEET;
    } else if (sheet <= extra) {
        return extraSheets.ptr[sheet - 1].name;
    } else if (sheet == extra + 1) {
        return SURROUNDINGS_SHEET;
    } else {
        return CATALOG_SHEET;
    }
}

uint sheetNamed(const(char)[] name) {
    uint last = cast(uint) extraSheets.length + SHEETS_AFTER_EXTRA;
    uint sheet = 0;
    while (sheet < last && sheetName(sheet) != name) {
        sheet += 1;
    }
    return sheet;
}

void buildScreen(ref Hud hud, ref const Game game, ref const Controls controls, Box area) {
    final switch (game.screen) {
        case Screen.none:
            break;
        case Screen.settings:
            buildSettings(hud, area);
            break;
        case Screen.character:
            buildCharacter(hud, game, area);
            break;
        case Screen.guide:
            buildGuideScreen(hud, game, controls, area);
            break;
        case Screen.journal:
            buildJournal(hud, game, controls, area);
            break;
        case Screen.menu:
            buildMenu(hud, game, area);
            break;
        case Screen.controls:
            buildControls(hud, game, controls, area);
            break;
        case Screen.newWorld:
            buildNewWorld(hud, game, area);
            break;
        case Screen.cheats:
            buildCheats(hud, game, area);
            break;
        case Screen.map:
            buildMap(hud, game, area);
            break;
        case Screen.clones:
            buildClones(hud, game, area);
            break;
        case Screen.clone:
            buildClone(hud, game, area);
            break;
        case Screen.senses:
            buildSenses(hud, game, area);
            break;
        case Screen.machine:
            machineScreens.ptr[game.machineScreen](hud, game, area);
            break;
        case Screen.station:
            buildStation(hud, game, area);
            break;
    }
}

Box centered(Box area, float w, float h) {
    return Box(floorf(area.x + (area.w - w) / 2), floorf(area.y + (area.h - h) / 2), w, h);
}

void frame(ref Hud hud, Box box) {
    hud.rect(box.x, box.y, box.w, box.h, faded(SOLID | 0xFF000000, hud.config.menuOpacity.value));
    hud.outline(box, hud.scale, RIM);
    hud.windows.append(box);
}

Box tooltipBox(ref Hud hud, float w, float h) {
    float x = lowerOf(hud.cursor.x + 2 * hud.margin(), hud.width - hud.margin() - w);
    float y = lowerOf(hud.cursor.y + 2 * hud.margin(), hud.height - hud.margin() - h);
    hud.rect(x, y, w, h, SOLID | 0xFF000000);
    hud.outline(Box(x, y, w, h), hud.scale, RIM);
    return Box(x, y, w, h);
}

void tooltip(ref Hud hud, const(char)[] shown) {
    float pad = hud.padding();
    const(char)[] line = hud.fitting(shown, hud.width - 2 * hud.margin() - 2 * pad);
    Box box = tooltipBox(hud, hud.textWidth(line) + 2 * pad, hud.rowHeight() + pad);
    hud.text(box.x + pad, box.y + pad, line, WHITE);
}

enum uint TIP_COLUMNS = 44;
enum uint MOST_TIPS = 8;

struct Tip {
    const(char)[] text;
    uint color;
}

const(char)[] nextTipLine(const(char)[] text, size_t room, ref size_t start) {
    size_t from = start;
    size_t end = text.length;
    if (end - from > room) {
        end = from + room;
        while (end > from && text[end] != ' ') {
            end -= 1;
        }
        if (end == from) {
            end = from + room;
        }
    }
    start = end;
    while (start < text.length && text[start] == ' ') {
        start += 1;
    }
    return text[from .. end];
}

void tooltipLines(ref Hud hud, const(Tip)[] tips) {
    float pad = hud.padding();
    size_t room = lowerOf(hud.charactersIn(hud.width - 2 * hud.margin() - 2 * pad), cast(size_t) TIP_COLUMNS);
    uint lines = 0;
    float wide = 0;
    foreach (ref tip; tips) {
        size_t start = 0;
        while (start < tip.text.length) {
            wide = higherOf(wide, hud.textWidth(nextTipLine(tip.text, room, start)));
            lines += 1;
        }
    }
    Box box = tooltipBox(hud, wide + 2 * pad, lines * hud.rowHeight() + pad);
    float y = box.y + pad;
    foreach (ref tip; tips) {
        size_t start = 0;
        while (start < tip.text.length) {
            hud.text(box.x + pad, y, nextTipLine(tip.text, room, start), tip.color);
            y += hud.rowHeight();
        }
    }
}

const(char)[] wearText(Item item) {
    final switch (wearsOf(item)) {
        case Wears.nothing:
            return null;
        case Wears.tool:
            return "goes in the tool slot";
        case Wears.frame:
            return "goes in the frame slot";
        case Wears.instrument:
            return "goes in an instrument slot";
    }
}

void itemTooltip(ref Hud hud, const(char)[] title, Item item) {
    Tip[3] tips = [Tip(title, WHITE), Tip(aboutOf(item), DIM), Tip(wearText(item), CYAN)];
    tooltipLines(hud, tips[]);
}

void stackTooltip(ref Hud hud, ref const Game game, Stack stack) {
    char[LINE_CAPACITY] named;
    char[LINE_CAPACITY] buffer;
    const(char)[] name = stackName(game, stack, named[]);
    const(char)[] title = printed(buffer[], "%.*s x%u", cast(int) name.length, name.ptr, stack.count);
    if (stack.strainCount > 0) {
        float pad = hud.padding();
        float row = hud.rowHeight();
        float cell = hud.atlas.lineHeight / 2;
        float strip = STRIP_CELLS * cell;
        const(char)[] line = hud.fitting(title, hud.width - 2 * hud.margin() - 2 * pad);
        float runs = row + strip + pad + hud.columns(STRAIN_COLUMNS);
        Box box = tooltipBox(hud, higherOf(hud.textWidth(line), runs) + 2 * pad, (stack.strainCount + 1) * row + pad);
        hud.text(box.x + pad, box.y + pad, line, WHITE);
        foreach (index, ref run; stack.strains[0 .. stack.strainCount]) {
            char[LINE_CAPACITY] counted;
            char[NAME_CAPACITY] makes;
            float top = box.y + pad + (index + 1) * row;
            hud.rect(box.x + pad, top, hud.atlas.lineHeight, hud.atlas.lineHeight, strainColor(run.genes));
            geneStrip(hud, box.x + pad + row, top, cell, run.genes);
            Stack alone = Stack.ofLiving(stack.item, run.count, run.genes, stack.bred);
            const(char)[] made;
            foreach (ref display; displays.slice()) {
                if (made.length == 0) {
                    made = display.strain(game, alone, makes[]);
                }
            }
            float after = box.x + pad + row + strip + pad;
            hud.clippedText(after, top, box.x + box.w - pad - after, printed(counted[], "x%u %.*s", run.count, cast(int) made.length, made.ptr), DIM);
            if (index == 0 && stack.isBundle) {
                hud.outline(Box(box.x + pad, top, box.w - 2 * pad, hud.atlas.lineHeight), hud.scale, GOLD);
            }
        }
    } else {
        itemTooltip(hud, title, stack.item);
    }
}

void heading(ref Hud hud, ref Panel panel, const(char)[] shown) {
    hud.row(panel, shown, GOLD);
}

void barRow(ref Hud hud, ref Panel panel, const(char)[] label, float share, uint color, const(char)[] after) {
    if (panel.takes(1)) {
        float labelWidth = hud.columns(LABEL_COLUMNS + 4);
        float bar = higherOf(lowerOf(BAR_SHARE * hud.height, panel.width - labelWidth - hud.columns(12)), 0.0f);
        hud.put(panel, 0, label, WHITE);
        hud.fillBar(panel.x + labelWidth, panel.y, bar, share, color);
        hud.put(panel, labelWidth + bar + hud.padding(), after, DIM);
        panel.advance();
    }
}

void buttonRow(ref Hud hud, ref Panel panel, const(char)[] label, Maybe!UiAction action) {
    if (panel.takes(1)) {
        hud.button(Box(panel.x, panel.y, panel.width, panel.row - hud.scale), label, action);
        panel.advance();
    }
}

Box window(ref Hud hud, Box area) {
    float w = lowerOf(area.w, hud.columns(WINDOW_COLUMNS) + 2 * hud.padding());
    Box box = centered(area, w, area.h);
    frame(hud, box);
    return box;
}

float titleButton(ref const Hud hud, const(char)[] label, float room) {
    return lowerOf(hud.columns(cast(uint) label.length + 2), room / 3);
}

Box titled(ref Hud hud, Box area, const(char)[] title, const(char)[] label, UiAction action) {
    float pad = hud.padding();
    float row = hud.rowHeight();
    Box box = window(hud, area);
    float wide = titleButton(hud, label, box.w);
    hud.clippedText(box.x + pad, box.y + pad, box.w - wide - 3 * pad, title, GOLD);
    hud.button(Box(box.x + box.w - pad - wide, box.y + pad, wide, row), label, Maybe!UiAction.of(action));
    return Box(box.x + pad, box.y + row + 3 * pad, box.w - 2 * pad, box.h - row - 4 * pad);
}

uint listedScenes(Rules rules) {
    final switch (rules) {
        case Rules.survival:
            return 0;
        case Rules.creative:
            return sceneCount();
    }
}

const(char)[] pickTitle(WorldPick pick) {
    final switch (pick.kind) {
        case PickKind.world:
            return worldTitleAt(pick.index);
        case PickKind.scene:
            return sceneTitleAt(pick.index);
    }
}

const(char)[] durationText(Time played, char[] buffer) {
    float seconds = played.value;
    if (seconds < SECONDS_PER_MINUTE) {
        return printed(buffer, "%.0fs", cast(double) seconds);
    } else if (seconds < SECONDS_PER_HOUR) {
        return printed(buffer, "%.0f min", cast(double)(seconds / SECONDS_PER_MINUTE));
    } else {
        return printed(buffer, "%.1f h", cast(double)(seconds / SECONDS_PER_HOUR));
    }
}

const(char)[] saveLabel(ref const Game game, uint index, char[] buffer) {
    const(SaveEntry)* entry = &game.worlds.saves.ptr[index];
    char[NAME_CAPACITY] named;
    const(char)[] name = shownName(entry.name.slice(), named[]);
    final switch (entry.state) {
        case SaveState.otherVersion:
            return printed(buffer, "%.*s  from another version", cast(int) name.length, name.ptr);
        case SaveState.playable:
            char[NAME_CAPACITY] played;
            const(char)[] duration = durationText(entry.time, played[]);
            string mode = ENUM_NAMES!Rules[entry.rules];
            string here = "";
            if (game.worlds.current == MaybeIndex!uint.of(index)) {
                here = " (you are here)";
            }
            return printed(buffer, "%.*s  %.*s, %.*s%.*s", cast(int) name.length, name.ptr, cast(int) mode.length, mode.ptr, cast(int) duration.length, duration.ptr, cast(int) here.length, here.ptr);
    }
}

void savingLine(ref Hud hud, ref const Game game, Box content) {
    final switch (game.worlds.saving) {
        case Saving.enabled:
            hud.clippedText(content.x, content.y, content.w, "your worlds, the newest first", DIM);
            break;
        case Saving.refused:
            hud.clippedText(content.x, content.y, content.w, "this world's save is from another version or mode: nothing is saved until you delete it", RED);
            break;
        case Saving.scene:
            hud.clippedText(content.x, content.y, content.w, "you are in a scene: one structure alone, and nothing is saved", DIM);
            break;
    }
}

void buildMenu(ref Hud hud, ref const Game game, Box area) {
    char[LINE_CAPACITY] buffer;
    char[LINE_CAPACITY] playBuffer;
    char[LINE_CAPACITY] deleteBuffer;
    float pad = hud.padding();
    float row = hud.rowHeight();
    UiAction resume = {kind: UiKind.close};
    string title = "menu";
    string resumeLabel = "resume";
    final switch (game.worlds.stage) {
        case MenuStage.opening:
            title = "caapi: continue a world or start a new one";
            resumeLabel = "new world";
            UiAction starting = {kind: UiKind.open, index: Screen.newWorld};
            resume = starting;
            break;
        case MenuStage.playing:
            break;
    }
    Box content = titled(hud, area, title, resumeLabel, resume);
    UiAction controls = {kind: UiKind.open, index: Screen.controls};
    UiAction settings = {kind: UiKind.open, index: Screen.settings};
    float beside = titleButton(hud, resumeLabel, content.w + 2 * pad);
    float wide = titleButton(hud, "controls", content.w + 2 * pad);
    float controlsLeft = content.x + content.w - beside - pad - wide;
    float settingsWide = titleButton(hud, "settings", content.w + 2 * pad);
    float settingsLeft = controlsLeft - pad - settingsWide;
    hud.button(Box(controlsLeft, content.y - row - 2 * pad, wide, row), "controls", Maybe!UiAction.of(controls));
    hud.button(Box(settingsLeft, content.y - row - 2 * pad, settingsWide, row), "settings", Maybe!UiAction.of(settings));
    if (game.rules == Rules.creative) {
        UiAction cheating = {kind: UiKind.open, index: Screen.cheats};
        float cheatsWide = titleButton(hud, "cheats", content.w + 2 * pad);
        hud.button(Box(settingsLeft - pad - cheatsWide, content.y - row - 2 * pad, cheatsWide, row), "cheats", Maybe!UiAction.of(cheating));
    }
    savingLine(hud, game, content);
    if (game.worlds.failure.isPresent) {
        const(char)* reason = game.worlds.failure.text.ptr;
        Panel told = Panel(content.x, content.y + row, row, content.w, hud.rowsIn(Box(content.x, content.y + row, content.w, content.h - 3 * row)));
        hud.row(told, "that could not be played:", RED);
        hud.row(told, reason[0 .. strlen(reason)], RED);
        content = Box(content.x, told.y, content.w, content.y + content.h - told.y);
    }
    uint count = cast(uint) game.worlds.saves.length;
    if (count == 0) {
        hud.clippedText(content.x, content.y + WORLDS_FIRST_ROW * row, content.w, "no saved worlds yet; start a new one", WHITE);
    }
    uint rows = cast(uint) higherOf(floorf(content.h / row), MENU_FIXED_ROWS + 1.0f) - MENU_FIXED_ROWS;
    uint columnCount = higherOf(cast(uint) ceilf(cast(float) count / rows), 1u);
    float columnWidth = (content.w - (columnCount - 1) * pad) / columnCount;
    foreach (index; 0 .. count) {
        Box cell = Box(content.x + (index / rows) * (columnWidth + pad), content.y + (WORLDS_FIRST_ROW + index % rows) * row, columnWidth, row - hud.scale);
        UiAction pick = {kind: UiKind.pickSave, index: index};
        hud.button(cell, saveLabel(game, index, buffer[]), Maybe!UiAction.of(pick));
        if (game.worlds.pickedSave == MaybeIndex!uint.of(index)) {
            hud.outline(cell, 2 * hud.scale, GOLD);
        }
    }
    Maybe!UiAction play;
    Maybe!UiAction remove;
    const(char)[] playLabel = "pick a world to continue";
    const(char)[] deleteLabel = "pick a world to delete";
    if (game.worlds.pickedSave.exists) {
        uint picked = game.worlds.pickedSave.value;
        const(SaveEntry)* entry = &game.worlds.saves.ptr[picked];
        char[NAME_CAPACITY] named;
        const(char)[] name = shownName(entry.name.slice(), named[]);
        if (entry.state == SaveState.otherVersion) {
            playLabel = printed(playBuffer[], "%.*s is from another version", cast(int) name.length, name.ptr);
        } else if (game.worlds.current == game.worlds.pickedSave) {
            playLabel = printed(playBuffer[], "you are in %.*s", cast(int) name.length, name.ptr);
        } else {
            UiAction made = {kind: UiKind.continueSave, index: picked};
            play = Maybe!UiAction.of(made);
            playLabel = printed(playBuffer[], "continue %.*s", cast(int) name.length, name.ptr);
        }
        if (game.worlds.deleting == Deleting.asked) {
            UiAction made = {kind: UiKind.deleteSave, index: picked};
            remove = Maybe!UiAction.of(made);
            deleteLabel = printed(deleteBuffer[], "click again: %.*s is lost for good", cast(int) name.length, name.ptr);
        } else {
            UiAction made = {kind: UiKind.askDelete, index: picked};
            remove = Maybe!UiAction.of(made);
            deleteLabel = printed(deleteBuffer[], "delete %.*s", cast(int) name.length, name.ptr);
        }
    }
    float third = (content.w - 2 * pad) / 3;
    float bottom = content.y + content.h - row;
    UiAction fresh = {kind: UiKind.open, index: Screen.newWorld};
    hud.button(Box(content.x, bottom, third, row - hud.scale), playLabel, play);
    hud.button(Box(content.x + third + pad, bottom, third, row - hud.scale), deleteLabel, remove);
    hud.button(Box(content.x + 2 * (third + pad), bottom, third, row - hud.scale), "new world", Maybe!UiAction.of(fresh));
}

const(char)[] settingText(Setting setting, float value, char[] buffer) {
    final switch (setting) {
        case Setting.sensitivity:
            return printed(buffer, "%.2f milliradians per count", cast(double)(value * 1000));
        case Setting.menuOpacity:
        case Setting.backdropShade:
            return printed(buffer, "%.0f%%", cast(double)(value * 100));
        case Setting.renderScale:
            return printed(buffer, "%.2f scene pixels across a screen pixel", cast(double) value);
    }
}

Setting settingOf(uint index) {
    return cast(Setting)(index / SLIDER_NOTCHES);
}

float settingValueOf(uint index) {
    return valueAtShare(settingOf(index), cast(float)(index % SLIDER_NOTCHES) / (SLIDER_NOTCHES - 1));
}

void sliderRow(ref Hud hud, ref Panel panel, float value, Setting setting) {
    char[LINE_CAPACITY] buffer;
    char[LINE_CAPACITY] valued;
    string label = SETTING_RANGES[setting].label;
    const(char)[] shown = settingText(setting, value, valued[]);
    hud.row(panel, printed(buffer[], "%.*s: %.*s", cast(int) label.length, label.ptr, cast(int) shown.length, shown.ptr), WHITE);
    if (panel.takes(1)) {
        float notch = panel.width / SLIDER_NOTCHES;
        float high = panel.row - hud.scale;
        hud.rect(panel.x, panel.y, panel.width, high, RAISED);
        hud.rect(panel.x, panel.y, panel.width * shareOf(setting, value), high, GOLD);
        foreach (index; 0 .. SLIDER_NOTCHES) {
            Box spot = Box(panel.x + index * notch, panel.y, notch, high);
            UiAction choose = {kind: UiKind.setting, index: cast(uint) setting * SLIDER_NOTCHES + index};
            hud.hotspot(spot, choose);
            if (hud.isUnderCursor(spot)) {
                hud.outline(spot, hud.scale, WHITE);
            }
        }
        panel.advance();
    }
}

void buildSettings(ref Hud hud, Box area) {
    UiAction back = {kind: UiKind.open, index: Screen.menu};
    Box content = titled(hud, area, "settings", "back", back);
    Panel panel = hud.scrollPanel(content, Column.first);
    hud.row(panel, "click along a bar to set it", DIM);
    foreach (setting; 0 .. Setting.max + 1) {
        sliderRow(hud, panel, hud.config.valueOf(cast(Setting) setting), cast(Setting) setting);
    }
    hud.closeScroll(panel, content, Column.first);
}

string rulesHint(Rules rules) {
    final switch (rules) {
        case Rules.survival:
            return "survival: gather, craft and build";
        case Rules.creative:
            return "creative: every block, flying, and scenes to look at";
    }
}

uint pickCount(PickKind kind) {
    final switch (kind) {
        case PickKind.world:
            return worldCount();
        case PickKind.scene:
            return sceneCount();
    }
}

UiKind pickingOf(PickKind kind) {
    final switch (kind) {
        case PickKind.world:
            return UiKind.pickWorld;
        case PickKind.scene:
            return UiKind.pickScene;
    }
}

void pickGrid(ref Hud hud, ref const Game game, ref Panel panel, const(char)[] title, PickKind kind) {
    Choice choiceAt(uint index, char[] buffer) {
        WorldPick listed = WorldPick(index, kind);
        UiAction pick = {kind: pickingOf(kind), index: index};
        return Choice(pickTitle(listed), pick, markOf(game.worlds.picked.exists && game.worlds.picked.value.isSameEntry(listed)));
    }
    hud.row(panel, title, GOLD);
    choiceGrid(hud, panel, 0, "", pickCount(kind), &choiceAt);
}

bool isStartChosen(ref const Game game, uint index) {
    if (index == 0) {
        return !game.worlds.startAt.exists;
    } else {
        return game.worlds.startAt == MaybeIndex!uint.of(index - 1);
    }
}

void startGrid(ref Hud hud, ref const Game game, ref Panel panel) {
    WorldPick picked = game.worlds.picked.value;
    hud.row(panel, pickTitle(picked), GOLD);
    hud.row(panel, "where to start; home is where you start", DIM);
    Choice startAt(uint index, char[] buffer) {
        UiAction pick = {kind: UiKind.pickStart, index: index};
        const(char)[] title = WORLD_START;
        if (index > 0) {
            title = game.worlds.starts.ptr[index - 1].slice();
        }
        return Choice(title, pick, markOf(isStartChosen(game, index)));
    }
    choiceGrid(hud, panel, 0, "", 1, &startAt);
    if (game.worlds.starts.length > 0) {
        foldRow(hud, game, panel, "other places to start", Unfolded.places);
        if (isUnfolded(game, Unfolded.places)) {
            Array!uint listed;
            foreach (kind; 0 .. SightKind.max + 1) {
                listed.clear();
                foreach (index, ref start; game.worlds.starts.slice()) {
                    if (start.kind == kind) {
                        listed.append(cast(uint) index);
                    }
                }
                if (listed.length > 0) {
                    heading(hud, panel, START_KIND_TITLES[kind]);
                    Choice placeAt(uint index, char[] buffer) {
                        return startAt(listed.ptr[index] + 1, buffer);
                    }
                    choiceGrid(hud, panel, 0, "", cast(uint) listed.length, &placeAt);
                }
            }
            listed.release();
        }
    }
}

void unfold(ref Game game, uint section) {
    Unfolded which = cast(Unfolded) section;
    game.worlds.unfolded.put(which, !game.worlds.unfolded.has(which));
}

bool isUnfolded(ref const Game game, Unfolded section) {
    return game.worlds.unfolded.has(section);
}

void foldRow(ref Hud hud, ref const Game game, ref Panel panel, const(char)[] title, Unfolded section) {
    Choice foldAt(uint index, char[] buffer) {
        string sign = FOLDED_SIGN;
        if (isUnfolded(game, section)) {
            sign = UNFOLDED_SIGN;
        }
        return Choice(printed(buffer, "%.*s %.*s", cast(int) sign.length, sign.ptr, cast(int) title.length, title.ptr), actOn(&unfold, cast(uint) section), markOf(false));
    }
    choiceGrid(hud, panel, 0, "", 1, &foldAt);
}

void sceneDetails(ref Hud hud, ref const Game game, Box box) {
    Panel panel = hud.scrollPanel(box, Column.second);
    WorldPick picked = game.worlds.picked.value;
    hud.row(panel, pickTitle(picked), GOLD);
    hud.row(panel, "a scene, never saved", DIM);
    foreach (parameter, ref listed; sceneParametersAt(picked.index)) {
        Choice choiceAt(uint index, char[] buffer) {
            UiAction pick = {kind: UiKind.pickChoice, index: cast(uint) parameter * MOST_CHOICES + index};
            return Choice(listed.choices[index], pick, markOf(picked.choices.picked[parameter] == index));
        }
        choiceGrid(hud, panel, hud.columns(CHEAT_LABEL_COLUMNS), listed.name, cast(uint) listed.choices.length, &choiceAt);
    }
    hud.closeScroll(panel, box, Column.second);
}

bool isScenePicked(ref const Game game) {
    return game.worlds.picked.exists && game.worlds.picked.value.kind == PickKind.scene;
}

void buildNewWorld(ref Hud hud, ref const Game game, Box area) {
    char[LINE_CAPACITY] buffer;
    float pad = hud.padding();
    float row = hud.rowHeight();
    UiAction back = {kind: UiKind.open, index: Screen.menu};
    Box content = titled(hud, area, "new world", "back", back);
    float half = (content.w - pad) / 2;
    foreach (index, name; ENUM_NAMES!Rules) {
        Box mode = Box(content.x + index * (half + pad), content.y, half, row - hud.scale);
        UiAction choose = {kind: UiKind.pickRules, index: cast(uint) index};
        hud.button(mode, name, Maybe!UiAction.of(choose));
        if (game.worlds.newRules == index) {
            hud.outline(mode, 2 * hud.scale, GOLD);
        }
    }
    hud.clippedText(content.x, content.y + row, content.w, rulesHint(game.worlds.newRules), DIM);
    float top = content.y + NEW_WORLD_FIRST_ROW * row;
    Box body = Box(content.x, top, content.w, content.y + content.h - row - pad - top);
    float listed = body.w;
    if (isScenePicked(game)) {
        listed = floorf(body.w * LIST_SHARE);
        sceneDetails(hud, game, Box(body.x + listed + 3 * pad, body.y, body.w - listed - 3 * pad, body.h));
    }
    Box list = Box(body.x, body.y, listed, body.h);
    Panel panel = hud.scrollPanel(list, Column.first);
    if (game.worlds.picked.exists && game.worlds.picked.value.kind == PickKind.world) {
        startGrid(hud, game, panel);
    }
    foldRow(hud, game, panel, "other worlds", Unfolded.otherWorlds);
    if (isUnfolded(game, Unfolded.otherWorlds)) {
        pickGrid(hud, game, panel, "worlds", PickKind.world);
    }
    if (listedScenes(game.worlds.newRules) > 0) {
        foldRow(hud, game, panel, "scenes, for looking and testing", Unfolded.scenes);
        if (isUnfolded(game, Unfolded.scenes)) {
            pickGrid(hud, game, panel, "scenes", PickKind.scene);
        }
    }
    hud.closeScroll(panel, list, Column.first);
    Maybe!UiAction start;
    const(char)[] startLabel = "pick a world to start";
    if (game.worlds.picked.exists) {
        const(char)[] name = pickTitle(game.worlds.picked.value);
        string mode = ENUM_NAMES!Rules[game.worlds.newRules];
        UiAction made = {kind: UiKind.startWorld};
        start = Maybe!UiAction.of(made);
        final switch (game.worlds.picked.value.kind) {
            case PickKind.world:
                startLabel = printed(buffer[], "start a new %.*s in %.*s", cast(int) name.length, name.ptr, cast(int) mode.length, mode.ptr);
                break;
            case PickKind.scene:
                startLabel = printed(buffer[], "look at the scene %.*s alone", cast(int) name.length, name.ptr);
                break;
        }
    }
    hud.button(Box(content.x, content.y + content.h - row, content.w, row - hud.scale), startLabel, start);
}

void buildCharacter(ref Hud hud, ref const Game game, Box area) {
    float pad = hud.padding();
    float row = hud.rowHeight();
    Box box = window(hud, area);
    uint sheets = sheetCount(game.rules);
    uint extra = cast(uint) extraSheets.length;
    Panel tabs = Panel(box.x + pad, box.y + pad, row, box.w - 2 * pad, sheets);
    Choice tabAt(uint index, char[] buffer) {
        UiAction choose = {kind: UiKind.sheet, index: index};
        return Choice(sheetName(index), choose, markOf(index == game.sheet));
    }
    choiceGrid(hud, tabs, 0, "", sheets, &tabAt);
    float top = tabs.y + 2 * pad;
    Box content = Box(box.x + pad, top, box.w - 2 * pad, box.y + box.h - pad - top);
    if (game.sheet == 0) {
        buildItems(hud, game, content, HAND);
    } else if (game.sheet <= extra) {
        extraSheets.ptr[game.sheet - 1].build(hud, game, content);
    } else if (game.sheet == extra + 1) {
        buildSurroundings(hud, game, content);
    } else {
        buildCatalog(hud, game, content);
    }
}

immutable string[JournalTab.max + 1] JOURNAL_TABS = ["achievements", "quests", "messages"];

void chooseJournalTab(ref Game game, uint index) {
    game.journalTab = cast(JournalTab) index;
}

void buildJournal(ref Hud hud, ref const Game game, ref const Controls controls, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "journal", "close", closing);
    float pad = hud.padding();
    float row = hud.rowHeight();
    Panel tabs = Panel(content.x, content.y, row, content.w, 1);
    Choice tabAt(uint index, char[] buffer) {
        return Choice(JOURNAL_TABS[index], actOn(&chooseJournalTab, index), markOf(index == game.journalTab));
    }
    choiceGrid(hud, tabs, 0, "", JournalTab.max + 1, &tabAt);
    Box body = Box(content.x, content.y + row + pad, content.w, content.h - row - pad);
    Panel panel = hud.scrollPanel(body, Column.first);
    final switch (game.journalTab) {
        case JournalTab.achievements:
            buildAchievements(hud, game, panel);
            break;
        case JournalTab.quests:
            buildQuests(hud, game, controls, panel);
            break;
        case JournalTab.messages:
            buildMessages(hud, game, panel);
            break;
    }
    hud.closeScroll(panel, body, Column.first);
}

void progressRow(ref Hud hud, ref Panel panel, const(char)[] label, uint done, uint needed, uint color) {
    if (panel.takes(1)) {
        char[LINE_CAPACITY] buffer;
        float pad = hud.padding();
        float labelled = floorf(panel.width * PROGRESS_LABEL_SHARE);
        float wide = panel.width - labelled;
        float high = panel.row - hud.scale;
        float share = 1;
        if (needed > 0) {
            share = cast(float) done / needed;
        }
        hud.clippedText(panel.x, panel.y, labelled - pad, label, color);
        hud.rect(panel.x + labelled, panel.y, wide, high, RAISED);
        hud.rect(panel.x + labelled, panel.y, floorf(wide * share), high, faded(color, PROGRESS_FILL));
        const(char)[] count = printed(buffer[], "%u of %u", done, needed);
        hud.clippedText(panel.x + labelled + pad, panel.y, wide - pad, count, WHITE);
        panel.advance();
    }
}

void buildAchievements(ref Hud hud, ref const Game game, ref Panel panel) {
    uint noticed = 0;
    foreach (index; 0 .. cast(uint) insights().length) {
        if (game.noticed.has(index)) {
            noticed += 1;
        }
    }
    progressRow(hud, panel, "noticed", noticed, cast(uint) insights().length, CYAN);
    uint rewards = 0;
    foreach (index, ref rule; insights()) {
        if (rule.earns.exists && isFirstEarning(cast(uint) index)) {
            if (rewards == 0) {
                heading(hud, panel, "earned by noticing");
            }
            Earning earning = earningOf(game, rule.earns.value);
            char[NAME_CAPACITY] named;
            uint color = WHITE;
            if (earning.done == earning.needed) {
                color = GOLD;
            }
            progressRow(hud, panel, rewardTitle(rule.earns.value, named[]), earning.done, earning.needed, color);
            rewards += 1;
        }
    }
    if (placeCount(game) > 0) {
        heading(hud, panel, "places of this world");
        progressRow(hud, panel, "reached on foot", cast(uint) game.reached.length, placeCount(game), GOLD);
        foreach (index; 0 .. sightCount(game.world.graph)) {
            const(Sight)* sight = &sightAt(game.world.graph, index);
            if (sight.kind == SightKind.ground && isReached(game, sight.ground)) {
                hud.row(panel, sight.title, GOLD);
            }
        }
        if (game.reached.length < placeCount(game)) {
            hud.row(panel, "the rest are out there; stand on one to have reached it", DIM);
        }
    }
    heading(hud, panel, "what you have noticed");
    if (noticed == 0) {
        hud.row(panel, "nothing yet; look closely at what you mine and make, and where you stand", WHITE);
    }
    foreach (index, ref rule; insights()) {
        if (game.noticed.has(cast(uint) index)) {
            char[LINE_CAPACITY] numbered;
            MaybeIndex!uint footnote = footnoteOf(game, cast(uint) index);
            if (footnote.exists) {
                hud.row(panel, printed(numbered[], "%u. %.*s", footnote.value + 1, cast(int) rule.title.length, rule.title.ptr), CYAN);
            } else {
                hud.row(panel, rule.title, CYAN);
            }
            hud.row(panel, rule.notice, WHITE);
        }
    }
}

void buildMessages(ref Hud hud, ref const Game game, ref Panel panel) {
    if (game.chat.length == 0) {
        hud.row(panel, "nothing has been said yet", DIM);
    }
    size_t index = game.chat.length;
    while (index > 0) {
        index -= 1;
        char[LINE_CAPACITY] said;
        char[LINE_CAPACITY] buffer;
        const(Note)* note = &game.chat.ptr[index];
        uint seconds = cast(uint) note.at.value;
        const(char)[] text = describe(*note, said[]);
        hud.row(panel, printed(buffer[], "%u:%02u  %.*s", seconds / SECONDS_PER_MINUTE_WHOLE, seconds % SECONDS_PER_MINUTE_WHOLE, cast(int) text.length, text.ptr), WHITE);
    }
}

uint columnsFor(ref const Hud hud, Box content, float cell) {
    return cast(uint) higherOf(floorf((content.w + hud.padding()) / (cell + hud.padding())), 1.0f);
}

bool isCatalogFitting(ref const Hud hud, Box content, uint shown, float itemCell, float slotCell) {
    uint columns = columnsFor(hud, content, itemCell);
    uint itemRows = (shown + columns - 1) / columns;
    float items = itemRows * (itemCell + hud.padding());
    float slots = (PACK_ROWS + 1) * (slotCell + hud.padding());
    return columnsFor(hud, content, slotCell) >= HOTBAR_SLOTS && hud.rowHeight() + items + slots + 2 * hud.padding() <= content.h;
}

void buildCatalog(ref Hud hud, ref const Game game, Box content) {
    float pad = hud.padding();
    float row = hud.rowHeight();
    uint shown = 0;
    foreach (id; 1 .. itemCount()) {
        if (isCatalogued(Item(cast(ushort) id))) {
            shown += 1;
        }
    }
    float least = hud.atlas.lineHeight * LEAST_CELL_LINES;
    float cell = hud.hotbarSide();
    while (cell > least && !isCatalogFitting(hud, content, shown, cell, cell)) {
        cell -= hud.scale;
    }
    float itemCell = cell;
    while (itemCell > hud.scale && !isCatalogFitting(hud, content, shown, itemCell, cell)) {
        itemCell -= hud.scale;
    }
    uint columns = columnsFor(hud, content, itemCell);
    hud.clippedText(content.x, content.y, content.w, "click takes a stack, right click takes one; put it in a slot below", DIM);
    Maybe!Item hovered;
    uint placed = 0;
    foreach (id; 1 .. itemCount()) {
        Item item = Item(cast(ushort) id);
        if (isCatalogued(item)) {
            Box box = Box(content.x + (placed % columns) * (itemCell + pad), content.y + row + (placed / columns) * (itemCell + pad), itemCell, itemCell);
            hud.stackCell(box, Stack(item, 1), RAISED);
            UiAction take = {kind: UiKind.takeItem, index: id};
            hud.hotspot(box, take);
            if (hud.isUnderCursor(box)) {
                hud.outline(box, hud.scale, WHITE);
                hovered = Maybe!Item.of(item);
            }
            placed += 1;
        }
    }
    Maybe!Stack slotHovered;
    float gridTop = content.y + row + ((placed + columns - 1) / columns) * (itemCell + pad) + pad;
    slotGrid(hud, game.inventory, UiKind.slot, content.x, gridTop, cell, slotHovered);
    char[NAME_CAPACITY] storage;
    if (hovered.exists) {
        catalogTooltip(hud, hovered.value, itemName(hovered.value, storage[]));
    } else if (slotHovered.exists && !slotHovered.value.isEmpty) {
        stackTooltip(hud, game, slotHovered.value);
    }
}

void catalogTooltip(ref Hud hud, Item item, const(char)[] name) {
    if (item.kind == ItemKind.block && isHidden(item.block)) {
        char[LINE_CAPACITY] buffer;
        tooltip(hud, printed(buffer[], "%.*s, hidden: unseen until its sense is on (cheats, see)", cast(int) name.length, name.ptr));
    } else {
        itemTooltip(hud, name, item);
    }
}

void buildStation(ref Hud hud, ref const Game game, Box area) {
    char[NAME_CAPACITY] place;
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, stationName(game.workstation, place[]), "close", closing);
    uint built = 0;
    foreach (ref display; displays.slice()) {
        if (built == 0 && display.station(hud, game, content, game.workstation)) {
            built += 1;
        }
    }
    if (built == 0) {
        buildItems(hud, game, content, game.workstation);
    }
}

void slotGrid(ref Hud hud, ref const Inventory inventory, UiKind kind, float x, float y, float cell, ref Maybe!Stack hovered) {
    float pad = hud.padding();
    foreach (row; 0 .. PACK_ROWS + 1) {
        foreach (column; 0 .. HOTBAR_SLOTS) {
            uint slot = cast(uint)(HOTBAR_SLOTS * (row + 1) + column);
            float top = y + row * (cell + pad);
            if (row == PACK_ROWS) {
                slot = cast(uint) column;
                top += pad;
            }
            Box box = Box(x + column * (cell + pad), top, cell, cell);
            hud.stackCell(box, inventory.slots[slot], RAISED);
            UiAction click = {kind: kind, index: slot};
            hud.hotspot(box, click);
            if (kind == UiKind.slot && slot == inventory.selected) {
                hud.outline(box, hud.scale, GOLD);
            }
            if (hud.isUnderCursor(box)) {
                hud.outline(box, hud.scale, WHITE);
                hovered = Maybe!Stack.of(inventory.slots[slot]);
            }
        }
    }
}

void equipmentRow(ref Hud hud, ref const Inventory inventory, UiKind kind, float x, float y, float cell, ref Maybe!Stack hovered) {
    float pad = hud.padding();
    foreach (slot; SLOT_COUNT .. ALL_SLOTS) {
        Box box = Box(x + (slot - SLOT_COUNT) * (cell + pad), y, cell, cell);
        hud.stackCell(box, inventory.slots[slot], RAISED);
        UiAction click = {kind: kind, index: slot};
        hud.hotspot(box, click);
        if (hud.isUnderCursor(box)) {
            hud.outline(box, hud.scale, WHITE);
            hovered = Maybe!Stack.of(inventory.slots[slot]);
            if (inventory.slots[slot].isEmpty) {
                tooltip(hud, slotTitle(slot));
            }
        }
    }
}

void clearTrash(ref Game game, uint index) {
    game.trash = Stack.init;
}

void trashRow(ref Hud hud, ref const Game game, float x, float y, float cell, ref Maybe!Stack hovered) {
    float step = cell + hud.padding();
    Box button = Box(x + EQUIPMENT_SLOTS * step, y, (HOTBAR_SLOTS - EQUIPMENT_SLOTS - 1) * step - hud.padding(), cell);
    Box slot = Box(x + (HOTBAR_SLOTS - 1) * step, y, cell, cell);
    Maybe!UiAction clearing;
    if (!game.trash.isEmpty) {
        clearing = Maybe!UiAction.of(actOn(&clearTrash, 0));
    }
    hud.button(button, "destroy", clearing);
    hud.stackCell(slot, game.trash, TRASH);
    if (game.trash.isEmpty) {
        hud.drawIcon(slot, TRASH_DRAWING, TRASH);
    }
    UiAction click = {kind: UiKind.trashSlot};
    hud.hotspot(slot, click);
    if (hud.isUnderCursor(slot)) {
        hud.outline(slot, hud.scale, WHITE);
        hovered = Maybe!Stack.of(game.trash);
        if (game.trash.isEmpty) {
            tooltip(hud, TRASH_HINT);
        }
    }
}

void buildItems(ref Hud hud, ref const Game game, Box content, Station station) {
    float pad = hud.padding();
    float row = hud.rowHeight();
    float least = hud.atlas.lineHeight * LEAST_CELL_LINES;
    float craftWidth = hud.columns(CRAFT_COLUMNS);
    uint gridRows = PACK_ROWS + 1;
    float beside = (content.w - craftWidth - 2 * pad) / HOTBAR_SLOTS - pad;
    float cell = lowerOf(hud.hotbarSide(), (content.h - 3 * row - 2 * pad) / (gridRows + 1) - pad);
    Box crafting;
    if (lowerOf(beside, cell) >= least) {
        cell = lowerOf(beside, cell);
        float gridWidth = HOTBAR_SLOTS * (cell + pad);
        crafting = Box(content.x + gridWidth + pad, content.y, content.w - gridWidth - pad, content.h);
    } else {
        cell = higherOf(lowerOf(cell, (content.w / HOTBAR_SLOTS) - pad), least);
        float gridHigh = 3 * row + (gridRows + 1) * (cell + pad) + 2 * pad;
        crafting = Box(content.x, content.y + gridHigh + pad, content.w, content.h - gridHigh - pad);
    }
    char[NAME_CAPACITY] storage;
    char[LINE_CAPACITY] buffer;
    float gridWidth = HOTBAR_SLOTS * (cell + pad);
    hud.clippedText(content.x, content.y, gridWidth, "inventory", GOLD);
    char[NAME_CAPACITY] named;
    const(char)[] tool = "bare hands";
    if (game.miningTier() > 0) {
        tool = toolName(toolFor(game.miningTier()), named[]);
    }
    hud.clippedText(content.x, content.y + row, gridWidth, printed(buffer[], "mining with %.*s", cast(int) tool.length, tool.ptr), DIM);
    Maybe!Stack hovered;
    slotGrid(hud, game.inventory, UiKind.slot, content.x, content.y + 2 * row, cell, hovered);
    float worn = content.y + 2 * row + gridRows * (cell + pad) + 2 * pad;
    hud.clippedText(content.x, worn, gridWidth, "equipped: tool, frame, instruments", GOLD);
    equipmentRow(hud, game.inventory, UiKind.slot, content.x, worn + row, cell, hovered);
    trashRow(hud, game, content.x, worn + row, cell, hovered);
    Panel panel = hud.scrollPanel(crafting, Column.first);
    buildQueue(hud, game, panel);
    Maybe!uint recipe = buildRecipes(hud, game, panel, station);
    if (station == HAND) {
        hud.row(panel, "more at placed stations", DIM);
    }
    hud.closeScroll(panel, crafting, Column.first);
    if (hovered.exists && !hovered.value.isEmpty) {
        stackTooltip(hud, game, hovered.value);
    } else if (recipe.exists) {
        recipeTooltip(hud, game, recipe.value);
    }
}

void recipeTooltip(ref Hud hud, ref const Game game, uint recipe) {
    char[LINE_CAPACITY] titled;
    char[LINE_CAPACITY] planned;
    char[LINE_CAPACITY] hinted;
    RecipePlan plan = game.planOf(recipe);
    Crafting shown = Crafting(Taken.init, recipes()[recipe].time, recipe);
    Tip[MOST_TIPS] tips;
    uint count = 2;
    tips[0] = Tip(craftLabel(shown, titled[]), WHITE);
    if (recipes()[recipe].made.product == Product.item) {
        tips[1] = Tip(aboutOf(recipes()[recipe].made.item), DIM);
    }
    if (plan.shortfall.count > 0) {
        char[NAME_CAPACITY] storage;
        const(char)[] missing = displayName(plan.shortfall.label, storage[]);
        tips[count] = Tip(printed(planned[], "short %u %.*s", plan.shortfall.count, cast(int) missing.length, missing.ptr), RED);
        count += 1;
    } else if (plan.steps > 1) {
        tips[count] = Tip(printed(planned[], "%u steps to its ingredients are queued first", plan.steps - 1), CYAN);
        count += 1;
    }
    if (plan.shortfall.count == 0) {
        tips[count] = Tip(printed(hinted[], "takes %.1fs; right click makes %u, crouch click all it can", cast(double) recipes()[recipe].time.value, FEW_CRAFTS), GOLD);
    } else {
        tips[count] = Tip(printed(hinted[], "takes %.1fs", cast(double) recipes()[recipe].time.value), GOLD);
    }
    count += 1;
    tooltipLines(hud, tips[0 .. count]);
}

string ownership(ref const Game game, ref const Recipe recipe) {
    if (game.owned.has(recipe.made.upgrade.id)) {
        return "have it";
    } else {
        return "queued";
    }
}

Maybe!uint buildRecipes(ref Hud hud, ref const Game game, ref Panel panel, Station station) {
    Maybe!uint hovered;
    Array!Listing listings = listingsAt(game, station);
    foreach (standing; 0 .. CRAFTABLE_COUNT) {
        Maybe!uint chosen = recipesIn(hud, game, panel, listings.slice(), cast(Craftable) standing);
        if (chosen.exists) {
            hovered = chosen;
        }
    }
    listings.release();
    return hovered;
}

Maybe!uint recipesIn(ref Hud hud, ref const Game game, ref Panel panel, const(Listing)[] listings, Craftable standing) {
    float swatch = hud.atlas.lineHeight;
    Maybe!uint hovered;
    uint listed = 0;
    foreach (listing; listings) {
        uint index = listing.recipe;
        const(Recipe)* recipe = &recipes()[index];
        if (listing.standing == standing) {
            if (listed == 0) {
                heading(hud, panel, headingOf(standing));
            }
            listed += 1;
            char[LINE_CAPACITY] storage;
            char[LINE_CAPACITY] owning;
            char[LINE_CAPACITY] buffer;
            Crafting shown = Crafting(Taken.init, recipe.time, index);
            const(char)[] title = craftLabel(shown, storage[]);
            if (game.isRepeatedUpgrade(index)) {
                string owned = ownership(game, *recipe);
                title = printed(owning[], "%.*s, %.*s", cast(int) title.length, title.ptr, cast(int) owned.length, owned.ptr);
            }
            size_t length = 0;
            foreach (need; 0 .. recipe.needed) {
                const(char)[] separator = "";
                if (need > 0) {
                    separator = ", ";
                }
                uint held = game.inventory.countAmong(recipe.needs[need].accepted);
                char[NAME_CAPACITY] named;
                const(char)[] label = displayName(recipe.needs[need].label, named[]);
                length += printed(buffer[length .. $], "%.*s%u/%u %.*s", cast(int) separator.length, separator.ptr, lowerOf(held, recipe.needs[need].count), recipe.needs[need].count, cast(int) label.length, label.ptr).length;
            }
            float indent = swatch + hud.padding();
            uint lines = hud.linesIn(title, panel.width - indent) + hud.linesIn(buffer[0 .. length], panel.width - indent);
            if (panel.takes(lines)) {
                Box line = Box(panel.x, panel.y, panel.width, lines * panel.row);
                uint color = DIM;
                uint needColor = RED;
                float strength = 1;
                final switch (standing) {
                    case Craftable.now:
                        color = WHITE;
                        needColor = CYAN;
                        if (game.inventory.canCraft(*recipe)) {
                            needColor = DIM;
                        }
                        hud.rect(line.x, line.y, line.w, line.h - hud.scale, RAISED);
                        break;
                    case Craftable.lacking:
                        if (game.isRepeatedUpgrade(index)) {
                            needColor = DIM;
                        }
                        break;
                    case Craftable.never:
                        color = faded(DIM, NEVER_SHADE);
                        needColor = faded(DIM, NEVER_SHADE);
                        strength = WAITING_SHADE;
                        break;
                }
                craftIcon(hud, Box(panel.x, panel.y, swatch, swatch), shown, strength);
                hud.wrapTaken(panel, indent, title, color);
                hud.wrapTaken(panel, indent, buffer[0 .. length], needColor);
                if (!game.isRepeatedUpgrade(index)) {
                    UiAction make = {kind: UiKind.craft, index: index};
                    hud.hotspot(line, make);
                    if (hud.isUnderCursor(line)) {
                        hud.outline(line, hud.scale, WHITE);
                        hovered = Maybe!uint.of(index);
                    }
                }
            }
        }
    }
    return hovered;
}

void buildQueue(ref Hud hud, ref const Game game, ref Panel panel) {
    if (panel.takes(1)) {
        float side = panel.row - hud.scale;
        float label = hud.columns(6);
        hud.put(panel, 0, "queue", GOLD);
        if (game.crafts.length == 0) {
            hud.put(panel, label, "empty; click a recipe", DIM);
        }
        MaybeIndex!uint active = game.activeCraft();
        float across = label;
        uint first = 0;
        while (first < game.crafts.length && panel.takes(1)) {
            uint length = runLength(game, first);
            if (across + side > panel.width && across > label) {
                panel.advance();
                across = label;
            } else {
                queueSlot(hud, game, Box(panel.x + across, panel.y, side, side), Run(first, length), active);
                across += side + hud.padding();
                first += length;
            }
        }
        panel.advance();
    }
}

struct Run {
    uint first;
    uint length;

    bool holds(MaybeIndex!uint index) const {
        return index.exists && index.value >= first && index.value < first + length;
    }
}

uint runLength(ref const Game game, uint first) {
    uint end = first + 1;
    while (end < game.crafts.length && isSameCraft(game.crafts.ptr[first], game.crafts.ptr[end])) {
        end += 1;
    }
    return end - first;
}

void queueSlot(ref Hud hud, ref const Game game, Box slot, Run run, MaybeIndex!uint active) {
    char[LINE_CAPACITY] buffer;
    const(Crafting)* crafting = &game.crafts.ptr[run.first];
    float strength = 1;
    if (!game.isWorkable(*crafting)) {
        strength = WAITING_SHADE;
    }
    hud.rect(slot.x, slot.y, slot.w, slot.h, RAISED);
    craftIcon(hud, Box(slot.x + hud.scale, slot.y + hud.scale, slot.w - 2 * hud.scale, slot.h - 2 * hud.scale), *crafting, strength);
    if (run.length > 1) {
        hud.text(slot.x + hud.padding(), slot.y, printed(buffer[], "%u", run.length), WHITE);
    }
    if (run.holds(active)) {
        const(Crafting)* working = &game.crafts.ptr[active.value];
        float done = 1 - (working.left / timeOf(*working)).value;
        hud.rect(slot.x, slot.y + slot.h - hud.padding(), slot.w * done, hud.padding(), GOLD);
    }
    UiAction cancel = {kind: UiKind.cancelCraft, index: run.first + run.length - 1};
    hud.hotspot(slot, cancel);
    if (hud.isUnderCursor(slot)) {
        hud.outline(slot, hud.scale, WHITE);
        queueTooltip(hud, game, run, active);
    }
}

void queueTooltip(ref Hud hud, ref const Game game, Run run, MaybeIndex!uint active) {
    char[LINE_CAPACITY] storage;
    char[LINE_CAPACITY] counted;
    char[LINE_CAPACITY] buffer;
    const(Crafting)* crafting = &game.crafts.ptr[run.first];
    const(char)[] name = craftLabel(*crafting, storage[]);
    if (run.length > 1) {
        name = printed(counted[], "%u x %.*s", run.length, cast(int) name.length, name.ptr);
    }
    char[LINE_CAPACITY] waiting;
    const(char)[] state;
    if (run.holds(active)) {
        state = printed(waiting[], "making %.*s", cast(int) name.length, name.ptr);
    } else {
        state = craftWait(game, *crafting, name, waiting[]);
    }
    tooltip(hud, printed(buffer[], "%.*s; %s", cast(int) state.length, state.ptr, CANCEL_HINT.ptr));
}

string warmthWord(float warmth) {
    if (warmth > WARM) {
        return "warm";
    } else if (warmth < -WARM) {
        return "cold";
    } else {
        return "mild";
    }
}

string wetnessWord(float wetness) {
    if (wetness > WET) {
        return "wet";
    } else if (wetness < -WET) {
        return "dry";
    } else {
        return "neither wet nor dry";
    }
}

void airRows(ref Hud hud, ref const Game game, ref Panel panel) {
    char[LINE_CAPACITY] buffer;
    Air air = airAround(game);
    if (hasAirCell(game)) {
        CellReading cell = cellReadingOf(air);
        hud.row(panel, printed(buffer[], "air cell: pressure %.2f, %.0f%% oxygen, %.0f%% residual", cast(double) cell.pressure, 100.0 * cell.oxygen, 100.0 * cell.residual), WHITE);
    }
    if (air.burn < LEAST_BURN_THAT_LIGHTS) {
        hud.row(panel, "a furnace will not light here", RED);
    } else {
        hud.row(panel, printed(buffer[], "a furnace works at %g times its usual pace here", cast(double) air.burn), DIM);
    }
}

void buildSurroundings(ref Hud hud, ref const Game game, Box content) {
    Panel panel = hud.scrollPanel(content, Column.first);
    char[LINE_CAPACITY] buffer;
    uint slot = game.world.graph.slotOf(game.characterState.position.node).value;
    heading(hud, panel, "here");
    if (!game.world.graph.nodeAt(slot).hasState) {
        hud.row(panel, "still being explored", WHITE);
    } else {
        Climate climate = game.world.graph.stateAt(slot).climate.climate();
        string warmth = warmthWord(climate.warmth());
        string wetness = wetnessWord(climate.wetness);
        double cell = edgeLength(game.world.graph.layout).value / edgeCells(game.world.graph.layout.dimension);
        hud.row(panel, printed(buffer[], "%.*s and %.*s, %.0f blocks above the ground", cast(int) warmth.length, warmth.ptr, cast(int) wetness.length, wetness.ptr, game.altitude.value / cell), WHITE);
        airRows(hud, game, panel);
        foreach (ref display; displays.slice()) {
            display.surroundings(hud, game, panel, slot);
        }
    }
    hud.closeScroll(panel, content, Column.first);
}

const(char)[] keyShown(ref const Controls controls, Bound bound) {
    if (controls.awaiting.exists && controls.awaiting.value == bound) {
        return "press a key";
    } else {
        return keyLabel(controls.bindings.keys[bound.id].slice());
    }
}

void buildControls(ref Hud hud, ref const Game game, ref const Controls controls, Box area) {
    float pad = hud.padding();
    float row = hud.rowHeight();
    UiAction back = {kind: UiKind.open, index: Screen.menu};
    Box content = titled(hud, area, "controls", "back", back);
    size_t longestLabel = 0;
    size_t longestKey = 0;
    foreach (index; 0 .. boundCount()) {
        Bound bound = Bound(cast(ubyte) index);
        if (isAllowed(bound, game.rules)) {
            longestLabel = higherOf(longestLabel, infoOf(bound).label.length);
            longestKey = higherOf(longestKey, keyShown(controls, bound).length);
        }
    }
    hud.clippedText(content.x, content.y, content.w, "click a key, press another; Esc cancels", DIM);
    Box list = Box(content.x, content.y + row, content.w, content.h - 2 * row - pad);
    Panel panel = hud.scrollPanel(list, Column.first);
    float labelWidth = hud.columns(cast(uint) longestLabel + 1);
    float wanted = labelWidth + hud.columns(cast(uint) longestKey + 2);
    uint across = higherOf(cast(uint) floorf((panel.width + pad) / (wanted + pad)), 1u);
    float columnWidth = (panel.width - (across - 1) * pad) / across;
    uint placed = 0;
    bool open = false;
    foreach (index; 0 .. boundCount()) {
        Bound bound = Bound(cast(ubyte) index);
        if (isAllowed(bound, game.rules)) {
            if (placed % across == 0) {
                if (open) {
                    panel.advance();
                }
                open = panel.takes(1);
            }
            if (open) {
                float x = panel.x + (placed % across) * (columnWidth + pad);
                hud.clippedText(x, panel.y, labelWidth, infoOf(bound).label, WHITE);
                Box key = Box(x + labelWidth, panel.y, columnWidth - labelWidth, row - hud.scale);
                UiAction rebind = {kind: UiKind.rebind, index: cast(uint) index};
                hud.button(key, keyShown(controls, bound), Maybe!UiAction.of(rebind));
            }
            placed += 1;
        }
    }
    if (open) {
        panel.advance();
    }
    hud.closeScroll(panel, list, Column.first);
    UiAction reset = {kind: UiKind.resetBindings};
    hud.button(Box(content.x, content.y + content.h - row, lowerOf(content.w, hud.columns(24)), row - hud.scale), "reset to defaults", Maybe!UiAction.of(reset));
}

