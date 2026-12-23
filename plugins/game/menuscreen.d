module plugins.game.menuscreen;

import core.stdc.math : ceilf, floorf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES;
import base.numbers : higherOf, lowerOf;
import base.stdio : printed;
import base.units : Time;
import contract.sights : SightKind;
import plugins.game.bindings : Bound, Extra, Rules, boundCount, infoOf, isAllowed;
import plugins.game.config : SETTING_RANGES, Setting, shareOf, valueAtShare;
import plugins.game.game : Game;
import plugins.game.hud : Box, Column, DIM, GOLD, Hud, LINE_CAPACITY, Panel, RED, WHITE;
import plugins.game.input : Controls, keyLabel;
import plugins.game.names : NAME_CAPACITY, shownName;
import plugins.game.ui : Screen, UiAction, UiKind;
import plugins.game.widgets : CHEAT_LABEL_COLUMNS, Choice, FOLDED_SIGN, RowButton, UNFOLDED_SIGN, actOn, choiceGrid, heading, markOf, titled, titledAmong, window;
import plugins.game.worldmenu : Deleting, MOST_CHOICES, MenuStage, PickKind, SaveEntry, SaveState, Saving, Unfolded, WorldPick;

immutable string[SightKind.max + 1] START_KIND_TITLES = [SightKind.place: "landmarks", SightKind.ground: "kinds of ground", SightKind.sought: "things to find"];
immutable Setting[3] SETTINGS_SHOWN = [Setting.menuOpacity, Setting.backdropShade, Setting.renderScale];
enum uint SLIDER_NOTCHES = 40;
enum uint SLIDER_ROWS = 2;
enum uint MENU_FIXED_ROWS = 3;
enum uint WORLDS_FIRST_ROW = 1;
enum uint NEW_WORLD_FIRST_ROW = 2;
enum float LIST_SHARE = 0.45f;
enum float SECONDS_PER_MINUTE = 60;
enum float SECONDS_PER_HOUR = 3600;
enum string WORLD_START = "where the world starts";

uint listedScenes(ref const Game game, Rules rules) {
    final switch (rules) {
        case Rules.survival:
            return 0;
        case Rules.creative:
            return game.plugins.sceneCount();
    }
}

const(char)[] pickTitle(ref const Game game, WorldPick pick) {
    final switch (pick.kind) {
        case PickKind.world:
            return game.plugins.worldTitleAt(pick.index);
        case PickKind.scene:
            return game.plugins.sceneTitleAt(pick.index);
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
            title = "caapi";
            resumeLabel = "new world";
            UiAction starting = {kind: UiKind.open, index: Screen.newWorld};
            resume = starting;
            break;
        case MenuStage.playing:
            break;
    }
    UiAction cheating = {kind: UiKind.open, index: Screen.cheats};
    UiAction settings = {kind: UiKind.open, index: Screen.settings};
    UiAction controls = {kind: UiKind.open, index: Screen.controls};
    RowButton[4] buttons = [RowButton("cheats", cheating), RowButton("settings", settings), RowButton("controls", controls), RowButton(resumeLabel, resume)];
    uint skipped = 1;
    if (game.rules == Rules.creative) {
        skipped = 0;
    }
    Box content = titledAmong(hud, window(hud, area), title, buttons[skipped .. $]);
    savingLine(hud, game, content);
    if (game.worlds.failure.isPresent) {
        Panel told = Panel(content.x, content.y + row, row, content.w, hud.rowsIn(Box(content.x, content.y + row, content.w, content.h - 3 * row)));
        hud.row(told, "that could not be played:", RED);
        hud.row(told, game.worlds.failure.message(), RED);
        content = Box(content.x, told.y, content.w, content.y + content.h - told.y);
    }
    uint count = cast(uint) game.worlds.saves.length;
    if (count == 0) {
        hud.clippedText(content.x, content.y + WORLDS_FIRST_ROW * row, content.w, "no saved worlds yet. Start a new one", WHITE);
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
            return printed(buffer, "%.2f mrad a count", cast(double)(value * 1000));
        case Setting.menuOpacity:
        case Setting.backdropShade:
            return printed(buffer, "%.0f%%", cast(double)(value * 100));
        case Setting.renderScale:
            return printed(buffer, "x%.2f", cast(double) value);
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
    float room = panel.width - hud.textWidth(shown);
    if (hud.textWidth(label) + hud.columns(1) > room) {
        hud.row(panel, printed(buffer[], "%.*s: %.*s", cast(int) label.length, label.ptr, cast(int) shown.length, shown.ptr), WHITE);
    } else if (panel.takes(1)) {
        hud.put(panel, 0, label, WHITE);
        hud.put(panel, room, shown, GOLD);
        panel.advance();
    }
    if (panel.takes(1)) {
        float notch = panel.width / SLIDER_NOTCHES;
        float high = panel.row - hud.scale;
        hud.fillBar(panel.x, panel.y, panel.width, shareOf(setting, value), GOLD);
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
    foreach (setting; SETTINGS_SHOWN) {
        sliderRow(hud, panel, hud.config.valueOf(setting), setting);
    }
    hud.row(panel, "a higher render scale is smoother and slower", DIM);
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
    const(Extra)[] extras = game.linkage.extras;
    foreach (index; 0 .. extras.boundCount()) {
        Bound bound = Bound(cast(ubyte) index);
        if (extras.isAllowed(bound, game.rules)) {
            longestLabel = higherOf(longestLabel, extras.infoOf(bound).label.length);
            longestKey = higherOf(longestKey, keyShown(controls, bound).length);
        }
    }
    Panel mouse = Panel(content.x, content.y, row, content.w, SLIDER_ROWS);
    sliderRow(hud, mouse, hud.config.valueOf(Setting.sensitivity), Setting.sensitivity);
    float keysTop = content.y + SLIDER_ROWS * row;
    hud.clippedText(content.x, keysTop, content.w, "click a key, press another. Esc cancels", DIM);
    Box list = Box(content.x, keysTop + row, content.w, content.h - (SLIDER_ROWS + 2) * row - pad);
    Panel panel = hud.scrollPanel(list, Column.first);
    float labelWidth = hud.columns(cast(uint) longestLabel + 1);
    float wanted = labelWidth + hud.columns(cast(uint) longestKey + 2);
    uint across = higherOf(cast(uint) floorf((panel.width + pad) / (wanted + pad)), 1u);
    float columnWidth = (panel.width - (across - 1) * pad) / across;
    uint placed = 0;
    bool open = false;
    foreach (index; 0 .. extras.boundCount()) {
        Bound bound = Bound(cast(ubyte) index);
        if (extras.isAllowed(bound, game.rules)) {
            if (placed % across == 0) {
                if (open) {
                    panel.advance();
                }
                open = panel.takes(1);
            }
            if (open) {
                float x = panel.x + (placed % across) * (columnWidth + pad);
                hud.clippedText(x, panel.y, labelWidth, extras.infoOf(bound).label, WHITE);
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

string rulesHint(Rules rules) {
    final switch (rules) {
        case Rules.survival:
            return "survival: gather, craft and build";
        case Rules.creative:
            return "creative: every block, flying, and scenes to look at";
    }
}

uint pickCount(ref const Game game, PickKind kind) {
    final switch (kind) {
        case PickKind.world:
            return game.plugins.worldCount();
        case PickKind.scene:
            return game.plugins.sceneCount();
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
        return Choice(game.pickTitle(listed), pick, markOf(game.worlds.picked.exists && game.worlds.picked.value.isSameEntry(listed)));
    }
    hud.row(panel, title, GOLD);
    choiceGrid(hud, panel, 0, "", game.pickCount(kind), &choiceAt);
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
    hud.row(panel, game.pickTitle(picked), GOLD);
    hud.row(panel, "where to start. Home is where you start", DIM);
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
    hud.row(panel, game.pickTitle(picked), GOLD);
    hud.row(panel, "a scene, never saved", DIM);
    foreach (parameter, ref listed; game.plugins.sceneParametersAt(picked.index)) {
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
    if (game.listedScenes(game.worlds.newRules) > 0) {
        foldRow(hud, game, panel, "scenes, for looking and testing", Unfolded.scenes);
        if (isUnfolded(game, Unfolded.scenes)) {
            pickGrid(hud, game, panel, "scenes", PickKind.scene);
        }
    }
    hud.closeScroll(panel, list, Column.first);
    Maybe!UiAction start;
    const(char)[] startLabel = "pick a world to start";
    if (game.worlds.picked.exists) {
        const(char)[] name = game.pickTitle(game.worlds.picked.value);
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
