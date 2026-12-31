module plugins.using.usables;

import base.maybe : Maybe, MaybeIndex;
import common.material : Material;
import plugins.altars.altars : isAltar, offerAtAltar;
import plugins.chests.storage : isContainer, openChest;
import plugins.circuits.signals : opensSignals;
import plugins.circuits.signalscreen : openSignals;
import plugins.clones.clones : collateSpool;
import plugins.clones.clonescreen : buildSpoolEditor;
import plugins.crafting.crafting : stationOf;
import plugins.map.beacons : Beacon;
import plugins.screens.ui : Screen;
import plugins.session.game : Game;
import plugins.ship.spinning : isSpinControl, openSpinControl;
import plugins.signs.signs : isSign, openSign;
import plugins.using.turning : isTurnable;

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

bool isContainerHere(ref const Game game, Material material) {
    return game.tables.storage.isContainer(material);
}

void openSpoolEditor(ref Game game) {
    game.openAdded(&buildSpoolEditor);
}

void collating(ref Game game) {
    collateSpool(game);
}

bool isStationBlock(ref const Game game, Material material) {
    return game.crafting.stationOf(material).exists;
}

void useStation(ref Game game) {
    game.workstation = game.crafting.stationOf(game.materialAt(game.machine, game.machineCell).value).value;
    game.usedStations.reach(game.workstation.id) =Maybe!Beacon.of(Beacon(game.machine, game.machineCell));
    game.openScreen(Screen.station);
}

immutable Usable[8] USABLES = [
    Usable(&isSign, &openSign, "Write"),
    Usable(&isSpinControl, &openSpinControl, "Set"),
    Usable(&opensSignalsHere, &openSignals, "Open"),
    Usable(&isSpoolEditor, &openSpoolEditor, "Open"),
    Usable(&isCollatingDesk, &collating, "Copy the spool in your hand"),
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
