module plugins.screens.screens;

import base.array : Array;
import base.maybe : MaybeIndex;
import base.numbers : lowerOf;
import base.stdio : printed;
import plugins.altars.altarscreen : buildAltar;
import plugins.cheats.cheats : buildCheats, buildSenses;
import plugins.clones.clonescreen : buildClone, buildClones;
import plugins.controls.bindings : ACTION_COUNT, Action;
import plugins.controls.input : CAP_CAPACITY, CLOSE_LABEL, Controls, keyCap;
import plugins.crafting.itemscreen : buildCatalogScreen, buildInventory, buildStation;
import plugins.journal.guide : buildGuideScreen;
import plugins.journal.journal : buildJournal;
import plugins.map.mapabout : MapButtons, mapButtonsOf;
import plugins.map.visited : buildPlaces;
import plugins.screens.hud : Box, Hud, LINE_CAPACITY;
import plugins.screens.menuscreen : buildControls, buildMenu, buildNewWorld, buildSettings;
import plugins.screens.ui : Screen, UiAction, UiKind;
import plugins.screens.widgets : RowButton, centered, frame, titledAmong;
import plugins.session.game : Game;

enum uint MOST_LINKED = 4;

alias ScreenBuild = void function(ref Hud hud, ref const Game game, Box area);

struct LinkedScreen {
    string title;
    string name;
    ScreenBuild screen;
    uint extra;
    uint columns;
}

void buildMap(ref Hud hud, ref const Game game, Box area) {
    if (game.offering.exists) {
        buildAltar(hud, game, area);
    } else {
        MapButtons buttons = mapButtonsOf(game);
        frame(hud, area);
        Box content = titledAmong(hud, area, "Map", buttons.slice());
        buildPlaces(hud, game, content);
    }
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
    return game.screen == Screen.inventory || game.screen == Screen.catalog || (game.screen == Screen.added && linkOf(game, game.addedScreen).exists);
}

void toggleInventory(ref Game game) {
    if (game.screen != Screen.inventory && (game.screen == Screen.none || isBesideInventory(game))) {
        game.openScreen(Screen.inventory);
    } else {
        game.leaveScreen();
    }
}

void toggleCatalog(ref Game game) {
    if (game.screen != Screen.catalog && (game.screen == Screen.none || isBesideInventory(game))) {
        game.openScreen(Screen.catalog);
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

const(char)[] linkLabel(ref const Controls controls, ref const LinkedScreen linked, char[] buffer) {
    char[CAP_CAPACITY] cap;
    const(char)[] key = keyCap(controls.bindings.keys[ACTION_COUNT + linked.extra].slice(), cap[]);
    return printed(buffer, "%.*s %.*s", cast(int) linked.name.length, linked.name.ptr, cast(int) key.length, key.ptr);
}

void buildAdded(ref Hud hud, ref const Game game, ref const Controls controls, Box area) {
    MaybeIndex!uint link = linkOf(game, game.addedScreen);
    if (!link.exists) {
        game.addedScreen(hud, game, area);
    } else {
        const(LinkedScreen)* linked = &game.linkage.linked[link.value];
        char[LINE_CAPACITY] back;
        char[CAP_CAPACITY] cap;
        const(char)[] inventoryKey = keyCap(controls.bindings.keys[Action.inventory].slice(), cap[]);
        UiAction inventory = {kind: UiKind.open, index: Screen.inventory};
        UiAction closing = {kind: UiKind.close};
        RowButton[2] buttons = [RowButton(printed(back[], "Inventory %.*s", cast(int) inventoryKey.length, inventoryKey.ptr), inventory), RowButton(CLOSE_LABEL, closing)];
        Box box = centered(area, lowerOf(area.w, hud.columns(linked.columns) + 2 * hud.inset()), area.h);
        frame(hud, box);
        Box content = titledAmong(hud, box, linked.title, buttons[]);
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
            buildCatalogScreen(hud, game, area);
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
        case Screen.added:
            buildAdded(hud, game, controls, area);
            break;
        case Screen.station:
            buildStation(hud, game, area);
            break;
    }
}
