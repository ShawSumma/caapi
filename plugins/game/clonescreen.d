module plugins.game.clonescreen;

import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.stdio : printed;
import plugins.crafting.inventory : HOTBAR_SLOTS, PACK_ROWS, Stack;
import plugins.game.beacons : sightingOfPlace;
import plugins.game.clones : Clone, LEAST_LOOP_SECONDS, NO_SPOOL_HELD, Tape, canTradeWith, cloneIndexOf, copySpool, deleteClone, heldTape, retimeHeld;
import plugins.game.game : Game;
import plugins.game.hud : Box, Column, DIM, GOLD, Hud, LINE_CAPACITY, Panel, WHITE, cloneTitle;
import plugins.game.naming : NameOwner;
import plugins.game.ui : Screen, UiAction, UiKind;
import plugins.game.widgets : RowButton, actOn, buttonRow, equipmentRow, heading, isNaming, labelledButtons, slotGrid, stackTooltip, titled, typedName;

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
        hud.button(Box(content.x + half + pad, content.y, half, row - hud.scale), "delete, and what it holds comes to you", Maybe!UiAction.of(actOn(&removeClone, clone.id)));
        bool near = canTradeWith(game, *clone);
        string hint = "walk up to it to give and take";
        if (near) {
            hint = "click moves stacks as in your inventory. Crouch click sends one across";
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
        hud.row(panel, "shortening cuts the end of what was recorded. Lengthening stands still at the end", DIM);
        heading(hud, panel, "copy");
        uint blanks = game.inventory.countOfKind(Stack(game.tables.roles.spoolItem, 1));
        hud.row(panel, printed(buffer[], "a copy uses a blank spool (you have %u). It plays on a plain body, and each copy of a copy loses more: the second places nothing, the third stands still", blanks), DIM);
        Maybe!UiAction copying;
        if (blanks > 0) {
            copying = Maybe!UiAction.of(actOn(&copyHeldSpool, 0));
        }
        buttonRow(hud, panel, "copy it onto a blank spool", copying);
    }
    hud.closeScroll(panel, content, Column.first);
}
