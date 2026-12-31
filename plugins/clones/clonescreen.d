module plugins.clones.clonescreen;

import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.stdio : printed;
import plugins.clones.clones : Clone, LEAST_LOOP_SECONDS, NO_SPOOL_HELD, Tape, canTradeWith, cloneIndexOf, copySpool, deleteClone, heldTape, retimeHeld;
import plugins.controls.bindings : Action;
import plugins.controls.input : CAP_CAPACITY, CLOSE_LABEL;
import plugins.crafting.inventory : HOTBAR_SLOTS, PACK_ROWS, Stack;
import plugins.map.beacons : sightingOfPosition;
import plugins.screens.hud : BLACK, Box, Column, DIM, GOLD, Hud, LINE_CAPACITY, Panel, WHITE, cloneTitle, faded;
import plugins.screens.naming : NameOwner;
import plugins.screens.overlays : inBlocks;
import plugins.screens.ui : Screen, UiAction, UiKind;
import plugins.screens.widgets : HINT_ROWS, RowButton, WIDE_COLUMNS, acrossHint, actOn, buttonRow, equipmentRow, heading, isNaming, labelledButtons, slotGrid, stackTooltip, titled, titledIn, typedName, windowOf;
import plugins.session.game : Game;

enum float FAR_VEIL = 0.65f;
enum uint FAR_ROWS = 3;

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
        leaveClone(game, 0);
    }
}

void leaveClone(ref Game game, uint) {
    if (game.cloneOpenedFrom == Screen.clones) {
        game.openScreen(Screen.clones);
    } else {
        game.leaveScreen();
    }
}

void buildClones(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "Your clones", CLOSE_LABEL, closing);
    Panel panel = hud.scrollPanel(content, Column.first);
    char[LINE_CAPACITY] buffer;
    if (game.clones.length == 0) {
        char[CAP_CAPACITY] cap;
        const(char)[] key = hud.capOf(Action.record, cap[]);
        hud.row(panel, printed(buffer[], "None yet. Press %.*s, do something, then press %.*s again.", cast(int) key.length, key.ptr, cast(int) key.length, key.ptr), WHITE);
    } else {
        hud.row(panel, "If you delete a clone, you get its items.", DIM);
    }
    foreach (clone; game.clones.slice()) {
        char[LINE_CAPACITY] named;
        const(char)[] name = cloneTitle(*clone, named[]);
        const(char)[] label = printed(buffer[], "%.*s: %.0f blocks away, repeats every %u s", cast(int) name.length, name.ptr, game.inBlocks(game.sightingOfPosition((*clone).state.position).distance.value), (*clone).tape.wholeSeconds());
        RowButton[2] buttons = [RowButton("Open", actOn(&showClone, (*clone).id)), RowButton("Delete", actOn(&removeClone, (*clone).id))];
        labelledButtons(hud, panel, label, WHITE, buttons[]);
    }
    hud.closeScroll(panel, content, Column.first);
}

void buildClone(ref Hud hud, ref const Game game, Box area) {
    float pad = hud.padding();
    float row = hud.rowHeight();
    UiAction back = actOn(&leaveClone, 0);
    MaybeIndex!uint found = cloneIndexOf(game, game.shownClone);
    if (!found.exists) {
        titled(hud, area, "This clone is gone", "Back", back);
    } else {
        const(Clone)* clone = game.clones.ptr[found.value];
        char[LINE_CAPACITY] named;
        char[LINE_CAPACITY] typing;
        const(char)[] title = cloneTitle(*clone, named[]);
        if (isNaming(game, NameOwner.clone, clone.id)) {
            title = typedName(game, typing[]);
        }
        Box content = titledIn(hud, windowOf(hud, area, WIDE_COLUMNS), title, "Back", back);
        float half = (content.w - pad) / 2;
        hud.button(Box(content.x, content.y, half, row - hud.scale), "Rename", Maybe!UiAction.of(actOn(&renameClone, clone.id)));
        hud.button(Box(content.x + half + pad, content.y, half, row - hud.scale), "Delete and take its items", Maybe!UiAction.of(actOn(&removeClone, clone.id)));
        bool near = canTradeWith(game, *clone);
        if (near) {
            char[LINE_CAPACITY] hinted;
            Panel hint = Panel(content.x, content.y + row, row, content.w, HINT_ROWS);
            hud.row(hint, acrossHint(hud, hinted[]), DIM);
        }
        float wide = (content.w - 4 * pad) / 2;
        float cell = lowerOf(hud.hotbarSide(), wide / HOTBAR_SLOTS - pad);
        Maybe!Stack hovered;
        float top = content.y + (1 + HINT_ROWS) * row;
        float right = content.x + wide + 4 * pad;
        hud.clippedText(content.x, top, wide, "Clone's inventory", GOLD);
        slotGrid(hud, clone.inventory, UiKind.cloneSlot, content.x, top + row, cell, hovered);
        hud.clippedText(right, top, wide, "Your inventory", GOLD);
        slotGrid(hud, game.inventory, UiKind.slot, right, top + row, cell, hovered);
        float worn = top + row + (PACK_ROWS + 1) * (cell + pad) + 2 * pad;
        hud.clippedText(content.x, worn, wide, "Clone's equipment", GOLD);
        equipmentRow(hud, clone.inventory, UiKind.cloneSlot, content.x, worn + row, cell, hovered);
        hud.clippedText(right, worn, wide, "Your equipment", GOLD);
        equipmentRow(hud, game.inventory, UiKind.slot, right, worn + row, cell, hovered);
        if (!near) {
            hud.rect(content.x, top, wide, worn + row + cell - top, faded(BLACK, FAR_VEIL));
            Panel told = Panel(content.x, top + row + (cell + pad), row, wide, FAR_ROWS);
            hud.row(told, "This clone is too far away to trade with. Walk up to it.", GOLD);
        }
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
    Box content = titled(hud, area, "Spool editor", CLOSE_LABEL, closing);
    Panel panel = hud.scrollPanel(content, Column.first);
    MaybeIndex!uint tape = heldTape(game);
    if (!tape.exists) {
        char[CAP_CAPACITY] cap;
        const(char)[] key = hud.capOf(Action.record, cap[]);
        hud.row(panel, NO_SPOOL_HELD, WHITE);
        hud.row(panel, printed(buffer[], "To record a spool, carry a blank spool and press %.*s.", cast(int) key.length, key.ptr), DIM);
    } else {
        const(Tape)* held = &game.tapes.ptr[tape.value];
        uint seconds = held.wholeSeconds();
        heading(hud, panel, "Spool in your hand");
        hud.row(panel, printed(buffer[], "Its clone repeats every %u s.", seconds), WHITE);
        hud.row(panel, "Clones with loops of 2 s and 3 s line up every 6 s.", DIM);
        RowButton[2] lengths = [RowButton("1 s shorter", actOn(&retimeSpool, higherOf(seconds, LEAST_LOOP_SECONDS + 1) - 1)), RowButton("1 s longer", actOn(&retimeSpool, seconds + 1))];
        labelledButtons(hud, panel, "Loop length", WHITE, lengths[]);
        hud.row(panel, "A shorter loop cuts off the end. In a longer loop, the clone waits at the end.", DIM);
        heading(hud, panel, "Copy");
        uint blanks = game.inventory.countOfKind(Stack(game.tables.roles.spoolItem, 1));
        hud.row(panel, printed(buffer[], "This uses 1 blank spool. You have %u.", blanks), DIM);
        hud.row(panel, "Copies get worse. A copy of a copy places no blocks, and the next one does not walk.", DIM);
        Maybe!UiAction copying;
        if (blanks > 0) {
            copying = Maybe!UiAction.of(actOn(&copyHeldSpool, 0));
        }
        buttonRow(hud, panel, "Copy", copying);
    }
    hud.closeScroll(panel, content, Column.first);
}
