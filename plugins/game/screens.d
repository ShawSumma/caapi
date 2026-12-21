module plugins.game.screens;

import base.array : Array;
import base.maybe : MaybeIndex;
import base.numbers : lowerOf;
import base.stdio : printed;
import plugins.game.areas : pathText;
import plugins.game.bindings : Action, Bound, Extra, boundNamed;
import plugins.game.cheats : buildCheats, buildSenses;
import plugins.game.clonescreen : buildClone, buildClones;
import plugins.game.game : Game;
import plugins.game.guide : buildGuideScreen;
import plugins.game.hud : Box, Hud, LINE_CAPACITY;
import plugins.game.input : Controls, keyLabel;
import plugins.game.itemscreen : buildCatalogScreen, buildInventory, buildStation;
import plugins.game.journal : buildJournal;
import plugins.game.menuscreen : buildControls, buildMenu, buildNewWorld, buildSettings;
import plugins.game.ui : Screen, UiAction, UiKind;
import plugins.game.visited : buildPlaces;
import plugins.game.widgets : RowButton, centered, closingTitle, frame, titledAmong, titledIn;

enum uint MOST_LINKED = 4;

alias ScreenBuild = void function(ref Hud hud, ref const Game game, Box area);

struct LinkedScreen {
    string title;
    string name;
    ScreenBuild screen;
    string action;
    uint columns;
}

void buildMap(ref Hud hud, ref const Game game, ref const Controls controls, Box area) {
    char[LINE_CAPACITY] buffer;
    char[LINE_CAPACITY] path;
    UiAction closing = {kind: UiKind.close};
    const(char)[] key = keyLabel(controls.bindings.keys[Action.mark].slice());
    const(char)[] here = "no named place";
    if (game.areas.current.count > 0) {
        here = pathText(game.tables.areaKinds.slice(), game.areas.current, path[]);
    }
    const(char)[] title = printed(buffer[], "map: you are in %.*s  (%.*s or Esc closes)", cast(int) here.length, here.ptr, cast(int) key.length, key.ptr);
    if (game.offering.exists) {
        title = "the altar: choose a mark to go to (Esc keeps the votive)";
    }
    frame(hud, area);
    Box content = titledIn(hud, area, title, "close", closing);
    buildPlaces(hud, game, content);
}

MaybeIndex!uint linkOf(ref const Game game, ScreenBuild screen) {
    const(LinkedScreen)[] linked = game.linkage.linked;
    uint index = 0;
    while (index < linked.length && linked[index].screen !is screen) {
        index += 1;
    }
    if (index < linked.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

bool isBesideInventory(ref const Game game) {
    return game.screen == Screen.inventory || (game.screen == Screen.added && linkOf(game, game.addedScreen).exists);
}

void toggleInventory(ref Game game) {
    if (game.screen != Screen.inventory && (game.screen == Screen.none || isBesideInventory(game))) {
        game.openScreen(Screen.inventory);
    } else {
        game.leaveScreen();
    }
}

bool isAddedShown(ref const Game game, ScreenBuild screen) {
    return game.screen == Screen.added && game.addedScreen is screen;
}

void toggleLinked(ref Game game, ScreenBuild screen) {
    if (!isAddedShown(game, screen) && (game.screen == Screen.none || isBesideInventory(game))) {
        game.openAdded(screen);
    } else {
        game.leaveScreen();
    }
}

void openLinked(ref Game game, uint index) {
    game.openAdded(game.linkage.linked[index].screen);
}

const(char)[] keyOfAction(ref const Controls controls, const(Extra)[] extras, const(char)[] action) {
    return keyLabel(controls.bindings.keys[extras.boundNamed(action).value.id].slice());
}

const(char)[] linkLabel(ref const Controls controls, const(Extra)[] extras, ref const LinkedScreen linked, char[] buffer) {
    const(char)[] key = controls.keyOfAction(extras, linked.action);
    return printed(buffer, "%.*s (%.*s)", cast(int) linked.name.length, linked.name.ptr, cast(int) key.length, key.ptr);
}

void buildAdded(ref Hud hud, ref const Game game, ref const Controls controls, Box area) {
    MaybeIndex!uint link = linkOf(game, game.addedScreen);
    if (!link.exists) {
        game.addedScreen(hud, game, area);
    } else {
        const(LinkedScreen)* linked = &game.linkage.linked[link.value];
        char[LINE_CAPACITY] titleBuffer;
        char[LINE_CAPACITY] back;
        const(char)[] key = controls.keyOfAction(game.linkage.extras, linked.action);
        const(char)[] inventoryKey = keyLabel(controls.bindings.keys[Action.inventory].slice());
        UiAction inventory = {kind: UiKind.open, index: Screen.inventory};
        UiAction closing = {kind: UiKind.close};
        RowButton[2] buttons = [RowButton(printed(back[], "inventory (%.*s)", cast(int) inventoryKey.length, inventoryKey.ptr), inventory), RowButton("close", closing)];
        Box box = centered(area, lowerOf(area.w, hud.columns(linked.columns) + 2 * hud.padding()), area.h);
        frame(hud, box);
        Box content = titledAmong(hud, box, closingTitle(linked.title, key, titleBuffer[]), buttons[]);
        game.addedScreen(hud, game, content);
    }
}

void buildScreen(ref Hud hud, ref const Game game, ref const Controls controls, Box area) {
    final switch (game.screen) {
        case Screen.none:
            break;
        case Screen.settings:
            buildSettings(hud, area);
            break;
        case Screen.inventory:
            buildInventory(hud, game, controls, area);
            break;
        case Screen.catalog:
            buildCatalogScreen(hud, game, controls, area);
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
            buildMap(hud, game, controls, area);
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
        case Screen.added:
            buildAdded(hud, game, controls, area);
            break;
        case Screen.station:
            buildStation(hud, game, area);
            break;
    }
}
