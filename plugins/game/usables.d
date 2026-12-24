module plugins.game.usables;

import base.maybe : Maybe, MaybeIndex;
import contract.material : Material;
import plugins.crafting.crafting : stationOf;
import plugins.game.air : buildAirBoard, isAirBoard;
import plugins.game.altars : isAltar, offerAtAltar;
import plugins.game.beacons : Beacon;
import plugins.game.clones : collateSpool;
import plugins.game.clonescreen : buildSpoolEditor;
import plugins.game.game : Game;
import plugins.game.needle : isBeacon, trimCompass;
import plugins.game.signals : opensSignals;
import plugins.game.signalscreen : openSignals;
import plugins.game.spinning : isSpinControl, openSpinControl;
import plugins.game.stacking : buildStack, isStackConsole;
import plugins.game.storage : isContainer, openChest;
import plugins.game.switching : buildCard, isCard;
import plugins.game.turning : isTurnable;
import plugins.game.ui : Screen;

struct Usable {
    bool function(ref const Game game, Material material) matches;
    void function(ref Game game) use;
    string verb;
}

bool isSpoolEditor(ref const Game game, Material material) {
    return material == game.tables.roles.spoolEditorBlock;
}

bool isCollatingDesk(ref const Game game, Material material) {
    return material == game.tables.roles.collatingDeskBlock;
}

bool opensSignalsHere(ref const Game game, Material material) {
    return game.tables.signals.opensSignals(material);
}

bool isCardHere(ref const Game game, Material material) {
    return game.tables.switching.isCard(material);
}

bool isAirBoardHere(ref const Game game, Material material) {
    return game.tables.atmosphere.isAirBoard(material);
}

bool isContainerHere(ref const Game game, Material material) {
    return game.tables.storage.isContainer(material);
}

void openSpoolEditor(ref Game game) {
    game.openAdded(&buildSpoolEditor);
}

void openCard(ref Game game) {
    game.openAdded(&buildCard);
}

void openAirBoard(ref Game game) {
    game.openAdded(&buildAirBoard);
}

void openStackConsole(ref Game game) {
    game.openAdded(&buildStack);
}

void collating(ref Game game) {
    collateSpool(game);
}

bool isStationBlock(ref const Game game, Material material) {
    return game.crafting.stationOf(material).exists;
}

void useStation(ref Game game) {
    game.workstation = game.crafting.stationOf(game.materialAt(game.machine, game.machineCell).value).value;
    game.usedStations[game.workstation.id] = Maybe!Beacon.of(Beacon(game.machine, game.machineCell));
    game.openScreen(Screen.station);
}

immutable Usable[11] USABLES = [
    Usable(&isSpinControl, &openSpinControl, "Set"),
    Usable(&isBeacon, &trimCompass, "Correct the compass"),
    Usable(&opensSignalsHere, &openSignals, "Open"),
    Usable(&isSpoolEditor, &openSpoolEditor, "Open"),
    Usable(&isCollatingDesk, &collating, "Copy the spool in your hand"),
    Usable(&isCardHere, &openCard, "Read"),
    Usable(&isAirBoardHere, &openAirBoard, "Read"),
    Usable(&isStackConsole, &openStackConsole, "Open"),
    Usable(&isContainerHere, &openChest, "Open"),
    Usable(&isStationBlock, &useStation, "Open"),
    Usable(&isAltar, &offerAtAltar, "Offer a votive"),
];

MaybeIndex!uint usableOf(ref const Game game, Material material) {
    uint index = 0;
    while (index < USABLES.length && !USABLES[index].matches(game, material)) {
        index += 1;
    }
    if (index < USABLES.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

bool isUsable(ref const Game game, Material material) {
    return game.tables.turning.isTurnable(material) || game.usableOf(material).exists;
}
