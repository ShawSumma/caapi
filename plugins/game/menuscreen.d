module plugins.game.menuscreen;

import core.stdc.math : floorf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.stdio : printed;
import client.drawing : ScreenPoint;
import contract.sights : SightKind;
import plugins.game.bindings : Bound, Extra, RULES_TITLES, Rules, boundCount, infoOf, isAllowed;
import plugins.game.config : SETTING_RANGES, Setting, choicesOf, shareOf, valueAtShare;
import plugins.game.game : Game;
import plugins.game.hud : Box, Column, DIM, GOLD, Hud, LINE_CAPACITY, PANEL, Panel, RED, WHITE, rgba;
import plugins.game.input : Controls, keyLabel;
import plugins.game.names : NAME_CAPACITY, shownName, spanText;
import plugins.game.ui : Screen, UiAction, UiKind;
import plugins.game.widgets : CHEAT_LABEL_COLUMNS, Choice, RowButton, actOn, choiceGrid, foldRow, foldingOf, heading, labelledButtons, markOf, titled, titledAmong, window;
import plugins.game.worldmenu : Deleting, MOST_CHOICES, MenuStage, PickKind, SaveEntry, SaveState, Saving, Unfolded, WorldPick;

immutable string[SightKind.max + 1] START_KIND_TITLES = [SightKind.place: "Landmarks", SightKind.ground: "Landscapes", SightKind.sought: "Finds"];
immutable Setting[3] SETTINGS_SHOWN = [Setting.menuOpacity, Setting.backdropShade, Setting.renderScale];
enum uint SLIDER_NOTCHES = 40;
enum uint SLIDER_ROWS = 2;
enum uint WORLDS_FIRST_ROW = 1;
enum uint NEW_WORLD_FIRST_ROW = 2;
enum float LIST_SHARE = 0.45f;
enum string WORLD_START = "Start of the world";
enum string PLAY_LABEL = "Play";
enum float PLAY_SIGN_SHARE = 0.7f;
enum uint PLAY_FILL = rgba(46, 118, 74, 245);
enum uint PLAY_HOVERED = rgba(62, 148, 94, 250);
enum string DELETE_LABEL = "Delete";
enum float DEFAULT_MOUSE_TURN = 0.001f;

uint listedScenes(ref const Game game, Rules rules) {
    final switch (rules) {
        case Rules.survival:
            return 0;
        case Rules.creative:
            return game.plugins.listedSceneCount();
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

const(char)[] saveLabel(ref const Game game, uint index, char[] buffer) {
    const(SaveEntry)* entry = &game.worlds.saves.ptr[index];
    char[NAME_CAPACITY] named;
    const(char)[] name = shownName(entry.name.slice(), named[]);
    final switch (entry.state) {
        case SaveState.otherVersion:
            return printed(buffer, "%.*s: made with another version of the game", cast(int) name.length, name.ptr);
        case SaveState.playable:
            char[NAME_CAPACITY] played;
            const(char)[] duration = spanText(entry.time, played[]);
            string mode = RULES_TITLES[entry.rules];
            string here = "";
            if (game.worlds.current == MaybeIndex!uint.of(index)) {
                here = ", playing now";
            }
            return printed(buffer, "%.*s: %.*s, %.*s%.*s", cast(int) name.length, name.ptr, cast(int) mode.length, mode.ptr, cast(int) duration.length, duration.ptr, cast(int) here.length, here.ptr);
    }
}

void savingLine(ref Hud hud, ref const Game game, Box content) {
    final switch (game.worlds.saving) {
        case Saving.enabled:
            hud.clippedText(content.x, content.y, content.w, "Your worlds", DIM);
            break;
        case Saving.scene:
            hud.clippedText(content.x, content.y, content.w, "This is a scene. It is not saved.", DIM);
            break;
    }
}

void buildMenu(ref Hud hud, ref const Game game, Box area) {
    char[LINE_CAPACITY] deleteBuffer;
    float pad = hud.padding();
    float row = hud.rowHeight();
    UiAction resume = {kind: UiKind.close};
    string title = "Menu";
    size_t shown = 4;
    final switch (game.worlds.stage) {
        case MenuStage.opening:
            title = "Caapi";
            shown = 3;
            break;
        case MenuStage.playing:
            break;
    }
    UiAction cheating = {kind: UiKind.open, index: Screen.cheats};
    UiAction settings = {kind: UiKind.open, index: Screen.settings};
    UiAction controls = {kind: UiKind.open, index: Screen.controls};
    RowButton[4] buttons = [RowButton("Cheats", cheating), RowButton("Settings", settings), RowButton("Controls", controls), RowButton("Resume", resume)];
    uint skipped = 1;
    if (game.rules == Rules.creative) {
        skipped = 0;
    }
    Box content = titledAmong(hud, window(hud, area), title, buttons[skipped .. shown]);
    savingLine(hud, game, content);
    if (game.worlds.failure.isPresent) {
        Panel told = Panel(content.x, content.y + row, row, content.w, hud.rowsIn(Box(content.x, content.y + row, content.w, content.h - 3 * row)));
        hud.row(told, game.worlds.failure.shown(), RED);
        content = Box(content.x, told.y, content.w, content.y + content.h - told.y);
    }
    Maybe!UiAction play;
    Maybe!UiAction remove;
    const(char)[] deleteLabel = DELETE_LABEL;
    if (game.worlds.pickedSave.exists) {
        uint picked = game.worlds.pickedSave.value;
        const(SaveEntry)* entry = &game.worlds.saves.ptr[picked];
        if (entry.state == SaveState.playable && game.worlds.current != game.worlds.pickedSave) {
            UiAction made = {kind: UiKind.continueSave, index: picked};
            play = Maybe!UiAction.of(made);
        }
        if (game.worlds.deleting == Deleting.asked) {
            char[NAME_CAPACITY] named;
            const(char)[] name = shownName(entry.name.slice(), named[]);
            UiAction made = {kind: UiKind.deleteSave, index: picked};
            remove = Maybe!UiAction.of(made);
            deleteLabel = printed(deleteBuffer[], "Click again to delete %.*s for good", cast(int) name.length, name.ptr);
        } else {
            UiAction made = {kind: UiKind.askDelete, index: picked};
            remove = Maybe!UiAction.of(made);
        }
    }
    UiAction fresh = {kind: UiKind.open, index: Screen.newWorld};
    BottomButton[3] bottom = [BottomButton(PLAY_LABEL, play), BottomButton(deleteLabel, remove), BottomButton("New world", Maybe!UiAction.of(fresh))];
    float buttonsHigh = bottomButtons(hud, content, bottom[]);
    float top = content.y + WORLDS_FIRST_ROW * row;
    Box list = Box(content.x, top, content.w, content.y + content.h - buttonsHigh - pad - top);
    Panel panel = hud.scrollPanel(list, Column.first);
    Choice saveAt(uint index, char[] into) {
        UiAction pick = {kind: UiKind.pickSave, index: index};
        return Choice(saveLabel(game, index, into), pick, markOf(game.worlds.pickedSave == MaybeIndex!uint.of(index)));
    }
    if (game.worlds.saves.length == 0) {
        hud.row(panel, "No saved worlds yet.", WHITE);
    } else {
        choiceGrid(hud, panel, 0, "", cast(uint) game.worlds.saves.length, &saveAt);
    }
    hud.closeScroll(panel, list, Column.first);
}

struct BottomButton {
    const(char)[] label;
    Maybe!UiAction action;
}

void bottomButton(ref Hud hud, Box box, ref const BottomButton button) {
    if (button.label == PLAY_LABEL) {
        playButton(hud, box, button.action);
    } else {
        hud.button(box, button.label, button.action);
    }
}

void playButton(ref Hud hud, Box box, Maybe!UiAction action) {
    float side = floorf(hud.atlas.lineHeight * PLAY_SIGN_SHARE);
    float left = floorf(box.x + (box.w - hud.textWidth(PLAY_LABEL) - side - hud.columns(1)) / 2);
    float top = floorf(box.y + (box.h - side) / 2);
    uint ink = DIM;
    uint fill = PANEL;
    if (action.exists) {
        ink = WHITE;
        fill = PLAY_FILL;
        hud.hotspot(box, action.value);
    }
    if (action.exists && hud.isUnderCursor(box)) {
        fill = PLAY_HOVERED;
    }
    hud.rect(box.x, box.y, box.w, box.h, fill);
    ScreenPoint tip = ScreenPoint(left + side, top + side / 2);
    hud.quad(ScreenPoint(left, top), tip, tip, ScreenPoint(left, top + side), ink);
    hud.text(left + side + hud.columns(1), box.y + (box.h - hud.atlas.lineHeight) / 2, PLAY_LABEL, ink);
}

float bottomButtons(ref Hud hud, Box content, const(BottomButton)[] buttons) {
    float pad = hud.padding();
    float row = hud.rowHeight();
    float share = (content.w - (buttons.length - 1) * pad) / buttons.length;
    uint tooLong = 0;
    foreach (ref button; buttons) {
        if (hud.textWidth(button.label) + 2 * pad > share) {
            tooLong += 1;
        }
    }
    float bottom = content.y + content.h;
    if (tooLong == 0) {
        foreach (index, ref button; buttons) {
            bottomButton(hud, Box(content.x + index * (share + pad), bottom - row, share, row - hud.scale), button);
        }
        return row;
    } else {
        float high = buttons.length * row;
        foreach (index, ref button; buttons) {
            bottomButton(hud, Box(content.x, bottom - high + index * row, content.w, row - hud.scale), button);
        }
        return high;
    }
}

const(char)[] settingText(Setting setting, float value, char[] buffer) {
    final switch (setting) {
        case Setting.sensitivity:
            return printed(buffer, "%.0f%%", cast(double)(100 * value / DEFAULT_MOUSE_TURN));
        case Setting.menuOpacity:
        case Setting.backdropShade:
        case Setting.renderScale:
            return printed(buffer, "%.0f%%", cast(double)(value * 100));
        case Setting.subpixels:
        case Setting.subpixelFit:
        case Setting.blockShape:
            return choicesOf(setting)[cast(size_t) value].label;
    }
}

Setting settingOf(uint index) {
    return cast(Setting)(index / SLIDER_NOTCHES);
}

float settingValueOf(uint index) {
    uint notch = index % SLIDER_NOTCHES;
    if (choicesOf(settingOf(index)).length > 0) {
        return notch;
    } else {
        return valueAtShare(settingOf(index), cast(float) notch / (SLIDER_NOTCHES - 1));
    }
}

void settingChoices(ref Hud hud, ref Panel panel, Setting setting) {
    uint chosen = cast(uint) hud.config.valueOf(setting);
    Choice choiceAt(uint index, char[] buffer) {
        UiAction choose = {kind: UiKind.setting, index: cast(uint) setting * SLIDER_NOTCHES + index};
        return Choice(choicesOf(setting)[index].label, choose, markOf(index == chosen));
    }
    hud.row(panel, SETTING_RANGES[setting].label, WHITE);
    choiceGrid(hud, panel, 0, "", cast(uint) choicesOf(setting).length, &choiceAt);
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
    Box content = titled(hud, area, "Settings", "Back", back);
    Panel panel = hud.scrollPanel(content, Column.first);
    foreach (setting; SETTINGS_SHOWN) {
        sliderRow(hud, panel, hud.config.valueOf(setting), setting);
    }
    hud.row(panel, "A higher render scale looks sharper but lowers the frame rate.", DIM);
    settingChoices(hud, panel, Setting.subpixels);
    settingChoices(hud, panel, Setting.subpixelFit);
    hud.row(panel, "Blocks are not perfect cubes. The square shape gives their shorter sides fewer pixels.", DIM);
    settingChoices(hud, panel, Setting.blockShape);
    hud.row(panel, "Even volume squeezes blocks so that each holds about as much. Even edges squeezes them less, so their sides are closer in length. A saved world keeps the shape it was made with.", DIM);
    hud.closeScroll(panel, content, Column.first);
}

const(char)[] keyShown(ref const Controls controls, Bound bound) {
    if (controls.awaiting.exists && controls.awaiting.value == bound) {
        return "Press a key";
    } else {
        return keyLabel(controls.bindings.keys[bound.id].slice());
    }
}

void buildControls(ref Hud hud, ref const Game game, ref const Controls controls, Box area) {
    float pad = hud.padding();
    float row = hud.rowHeight();
    UiAction back = {kind: UiKind.open, index: Screen.menu};
    Box content = titled(hud, area, "Controls", "Back", back);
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
    hud.clippedText(content.x, keysTop, content.w, "Click a key to change it. Press \x01Esc\x02 to cancel.", DIM);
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
        UiAction rebind = {kind: UiKind.rebind, index: cast(uint) index};
        if (extras.isAllowed(bound, game.rules) && wanted > panel.width) {
            RowButton[1] key = [RowButton(keyShown(controls, bound), rebind)];
            labelledButtons(hud, panel, extras.infoOf(bound).label, WHITE, key[]);
        } else if (extras.isAllowed(bound, game.rules)) {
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
    hud.button(Box(content.x, content.y + content.h - row, lowerOf(content.w, hud.columns(24)), row - hud.scale), "Reset to defaults", Maybe!UiAction.of(reset));
}

string rulesHint(Rules rules) {
    final switch (rules) {
        case Rules.survival:
            return "Gather, craft and build.";
        case Rules.creative:
            return "Fly and use every item.";
    }
}

uint pickCount(ref const Game game, PickKind kind) {
    final switch (kind) {
        case PickKind.world:
            return game.plugins.worldCount();
        case PickKind.scene:
            return game.plugins.listedSceneCount();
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
    hud.row(panel, "Starting place", DIM);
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
        menuFold(hud, game, panel, "More starting places", Unfolded.places);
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

void menuFold(ref Hud hud, ref const Game game, ref Panel panel, const(char)[] title, Unfolded section) {
    foldRow(hud, panel, title, foldingOf(isUnfolded(game, section)), actOn(&unfold, section));
}

void sceneDetails(ref Hud hud, ref const Game game, Box box) {
    Panel panel = hud.scrollPanel(box, Column.second);
    WorldPick picked = game.worlds.picked.value;
    hud.row(panel, game.pickTitle(picked), GOLD);
    hud.row(panel, "This is a scene. It is not saved.", DIM);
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
    float pad = hud.padding();
    float row = hud.rowHeight();
    UiAction back = {kind: UiKind.open, index: Screen.menu};
    Box content = titled(hud, area, "New world", "Back", back);
    float half = (content.w - pad) / 2;
    foreach (index, name; RULES_TITLES) {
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
    menuFold(hud, game, panel, "Other worlds", Unfolded.otherWorlds);
    if (isUnfolded(game, Unfolded.otherWorlds)) {
        pickGrid(hud, game, panel, "Worlds", PickKind.world);
    }
    if (game.listedScenes(game.worlds.newRules) > 0) {
        menuFold(hud, game, panel, "Scenes (not saved)", Unfolded.scenes);
        if (isUnfolded(game, Unfolded.scenes)) {
            pickGrid(hud, game, panel, "Scenes", PickKind.scene);
        }
    }
    hud.closeScroll(panel, list, Column.first);
    Maybe!UiAction start;
    if (game.worlds.picked.exists) {
        UiAction made = {kind: UiKind.startWorld};
        start = Maybe!UiAction.of(made);
    }
    playButton(hud, Box(content.x, content.y + content.h - row, content.w, row - hud.scale), start);
}
