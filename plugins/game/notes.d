module plugins.game.notes;

import base.stdio : printed;
import base.units : Time;
import contract.material : Material;
import plugins.crafting.items : Item;
import plugins.game.game : Game;
import plugins.game.hud : LINE_CAPACITY;
import plugins.game.names : NAME_CAPACITY, displayName, itemName, materialName, toolName, withArticle;

enum size_t NOTE_CAPACITY = 128;

enum NoteKind : ubyte {
    revealed,
    faded,
    inventoryFull,
    crafted,
    upgraded,
    missingIngredients,
    needsTier,
    upgradeQueued,
    learned,
    told,
    written,
    marked,
    unmarked,
    marksFull,
    leading,
    needsLens,
    recording,
    cloned,
    spooled,
    cloneDeleted,
    worldMissing,
    lacksTool,
    reached,
}

struct Note {
    Time at;
    float amount = 0;
    const(char)[] label;
    Item item;
    Material material;
    uint family;
    uint code;
    NoteKind kind;
    ubyte length;
    char[NOTE_CAPACITY] text;

    const(char)[] written() const return {
        return text[0 .. length];
    }
}

const(char)[] describe(ref const Game game, ref const Note note, char[] buffer) {
    char[NAME_CAPACITY] storage;
    char[NAME_CAPACITY] itemStorage;
    const(char)[] name = game.materialName(note.material, storage[]);
    const(char)[] item = game.itemName(note.item, itemStorage[]);
    int length = cast(int) name.length;
    int itemLength = cast(int) item.length;
    int labelLength = cast(int) note.label.length;
    char[NAME_CAPACITY] familyStorage;
    char[LINE_CAPACITY] articled;
    final switch (note.kind) {
        case NoteKind.revealed:
            const(char)[] appearing = displayName(game.loaded.materials.families.ptr[note.family].name, familyStorage[]);
            return printed(buffer, "%.*s blocks appear", cast(int) appearing.length, appearing.ptr);
        case NoteKind.faded:
            const(char)[] fading = displayName(game.loaded.materials.families.ptr[note.family].name, familyStorage[]);
            return printed(buffer, "%.*s blocks fade", cast(int) fading.length, fading.ptr);
        case NoteKind.inventoryFull:
            return printed(buffer, "inventory full, lost %.0f %.*s", cast(double) note.amount, itemLength, item.ptr);
        case NoteKind.crafted:
            return printed(buffer, "+%.0f %.*s", cast(double) note.amount, itemLength, item.ptr);
        case NoteKind.upgraded:
            const(char)[] upgrade = withArticle(note.label, articled[]);
            return printed(buffer, "you now have %.*s", cast(int) upgrade.length, upgrade.ptr);
        case NoteKind.missingIngredients:
            const(char)[] missing = displayName(note.label, familyStorage[]);
            return printed(buffer, "need %.0f more %.*s", cast(double) note.amount, cast(int) missing.length, missing.ptr);
        case NoteKind.needsTier:
            const(char)[] tool = game.toolName(note.item, itemStorage[]);
            return printed(buffer, "%.*s needs %.*s equipped", length, name.ptr, cast(int) tool.length, tool.ptr);
        case NoteKind.upgradeQueued:
            return printed(buffer, "the %.*s is already yours or queued", labelLength, note.label.ptr);
        case NoteKind.learned:
            return printed(buffer, "noticed: %.*s (journal)", labelLength, note.label.ptr);
        case NoteKind.written:
            return note.written();
        case NoteKind.told:
            return printed(buffer, "%.*s", labelLength, note.label.ptr);
        case NoteKind.marked:
            return printed(buffer, "marked this place, mark %.0f", cast(double) note.amount);
        case NoteKind.unmarked:
            return printed(buffer, "took away mark %.0f", cast(double) note.amount);
        case NoteKind.marksFull:
            return printed(buffer, "%.0f marks is all you can keep. Stand on one and unmark it", cast(double) note.amount);
        case NoteKind.recording:
            return printed(buffer, "recording a clone");
        case NoteKind.cloned:
            return printed(buffer, "clone %.0f set going. It has the tools you used, so give it what it should place", cast(double) note.amount);
        case NoteKind.lacksTool:
            const(char)[] used = withArticle(item, articled[]);
            return printed(buffer, "clone %.0f used %.*s, and you have none to give it", cast(double) note.amount, cast(int) used.length, used.ptr);
        case NoteKind.spooled:
            return printed(buffer, "recorded onto a spool. Set it down to start a clone there");
        case NoteKind.cloneDeleted:
            return printed(buffer, "clone %.0f deleted", cast(double) note.amount);
        case NoteKind.needsLens:
            return printed(buffer, "a lens would carry you to what you zoomed in on");
        case NoteKind.reached:
            return printed(buffer, "reached: %.*s (journal)", labelLength, note.label.ptr);
        case NoteKind.worldMissing:
            return printed(buffer, "that save's world is in no plugin that is loaded");
        case NoteKind.leading:
            if (note.code == 0) {
                return printed(buffer, "the route is off");
            } else if (note.amount == 0) {
                return printed(buffer, "the map leads to where you started");
            } else {
                return printed(buffer, "the map leads to mark %.0f", cast(double) note.amount);
            }
    }
}
