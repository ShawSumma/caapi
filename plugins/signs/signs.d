module plugins.signs.signs;

import base.maybe : Maybe;
import base.stdio : printed;
import common.material : Material, has, materialCount;
import common.signs : SIGN_LETTERS, Sign, SignText;
import plugins.controls.input : CLOSE_LABEL;
import plugins.crafting.inventory : Inventory;
import plugins.mining.around : BlockSpot;
import plugins.screens.hud : Box, Column, DIM, Hud, LINE_CAPACITY, Panel, WHITE;
import plugins.screens.naming : LABEL_CAPACITY, Label, NameOwner;
import plugins.screens.ui : UiAction, UiKind;
import plugins.screens.widgets : actOn, buttonRow, isNaming, titled, typedName;
import plugins.session.game : Game, System;
import plugins.session.save : Reader, Section, Writer;

enum uint MOST_SIGNS = 1 << 16;
static assert(LABEL_CAPACITY <= SIGN_LETTERS);

bool isSign(ref const Game game, Material material) {
    return game.loaded.materials.writable.has(material);
}

const(char)[] writtenAt(ref const Game game, BlockSpot at) {
    const(Sign)* sign = game.world.graph.signs.cells.at(at.chunk, at.cell);
    if (sign is null) {
        return null;
    } else {
        return sign.written.slice();
    }
}

const(char)[] shownOn(ref const Game game, BlockSpot at) {
    const(char)[] written = writtenAt(game, at);
    Maybe!Material held = game.materialAt(at.chunk, at.cell);
    if (written.length > 0 || !held.exists) {
        return written;
    } else {
        return game.loaded.materials.letterings.ptr[held.value.id];
    }
}

void startWriting(ref Game game, uint) {
    game.startNaming(NameOwner.sign, 0, Label.of(shownOn(game, BlockSpot(game.machine, game.machineCell))));
}

void openSign(ref Game game) {
    game.openAdded(&buildSign);
    startWriting(game, 0);
}

void keepSign(ref Game game, Label text) {
    Maybe!Material held = game.materialAt(game.machine, game.machineCell);
    if (held.exists && isSign(game, held.value)) {
        game.world.writeSign(game.machine, game.machineCell, SignText.of(held.value, text.slice()));
    }
    game.closeScreen();
}

void buildSign(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "Sign", CLOSE_LABEL, closing);
    Panel panel = hud.scrollPanel(content, Column.first);
    char[LINE_CAPACITY] buffer;
    if (isNaming(game, NameOwner.sign, 0)) {
        hud.row(panel, typedName(game, buffer[]), WHITE);
    } else {
        const(char)[] written = shownOn(game, BlockSpot(game.machine, game.machineCell));
        if (written.length > 0) {
            hud.row(panel, printed(buffer[], "It says: %.*s", cast(int) written.length, written.ptr), WHITE);
        } else {
            hud.row(panel, "Nothing is written on it.", DIM);
        }
        buttonRow(hud, panel, "Write on it", Maybe!UiAction.of(actOn(&startWriting, 0)));
    }
    hud.closeScroll(panel, content, Column.first);
}

void signBroke(ref Game game, ref Inventory, BlockSpot at, Material broken) {
    if (isSign(game, broken)) {
        game.world.writeSign(at.chunk, at.cell, SignText.init);
    }
}

void writeSigns(ref const Game game, ref Writer writer) {
    writer.put(game.world.graph.signs.cells.total);
    foreach (ref const chunk, ref const entries; game.world.graph.signs.cells.chunks) {
        foreach (ref entry; entries.slice()) {
            BlockSpot at = BlockSpot(chunk, entry.cell);
            writer.put(at);
            writer.put(entry.held.written);
        }
    }
}

void readSigns(ref Game game, const(ubyte)[] bytes) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count) && count <= MOST_SIGNS;
    uint taken = 0;
    while (whole && taken < count) {
        BlockSpot at;
        SignText written;
        whole = reader.take(at) && reader.take(written) && written.length <= SIGN_LETTERS && written.material.id < game.loaded.materials.materialCount();
        if (whole) {
            game.world.writeSign(at.chunk, at.cell, written);
        }
        taken += 1;
    }
}

immutable System SIGNS_SYSTEM = {broke: &signBroke};
immutable Section SIGNS = Section(&writeSigns, &readSigns);
