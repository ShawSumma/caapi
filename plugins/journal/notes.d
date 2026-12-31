module plugins.journal.notes;

import base.stdio : printed;
import base.units : Time;
import common.material : Material;
import plugins.crafting.items : Item;
import plugins.screens.hud : LINE_CAPACITY;
import plugins.screens.names : itemName, materialName, toolName, withArticle;
import plugins.session.game : Game;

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
    const(char)[] name = game.materialName(note.material);
    const(char)[] item = game.itemName(note.item);
    int length = cast(int) name.length;
    int itemLength = cast(int) item.length;
    int labelLength = cast(int) note.label.length;
    char[LINE_CAPACITY] articled;
    final switch (note.kind) {
        case NoteKind.revealed:
            const(char)[] appearing = game.loaded.materials.families.ptr[note.family].title;
            return printed(buffer, "You can now see %.*s blocks.", cast(int) appearing.length, appearing.ptr);
        case NoteKind.faded:
            const(char)[] fading = game.loaded.materials.families.ptr[note.family].title;
            return printed(buffer, "You can no longer see %.*s blocks.", cast(int) fading.length, fading.ptr);
        case NoteKind.inventoryFull:
            return printed(buffer, "Your inventory is full. Lost: %.0f %.*s.", cast(double) note.amount, itemLength, item.ptr);
        case NoteKind.crafted:
            return printed(buffer, "+%.0f %.*s", cast(double) note.amount, itemLength, item.ptr);
        case NoteKind.upgraded:
            const(char)[] upgrade = withArticle(note.label, articled[]);
            return printed(buffer, "You now have %.*s.", cast(int) upgrade.length, upgrade.ptr);
        case NoteKind.missingIngredients:
            return printed(buffer, "Missing: %.0f %.*s.", cast(double) note.amount, labelLength, note.label.ptr);
        case NoteKind.needsTier:
            const(char)[] tool = game.toolName(note.item, articled[]);
            return printed(buffer, "To break %.*s you need %.*s or better.", length, name.ptr, cast(int) tool.length, tool.ptr);
        case NoteKind.upgradeQueued:
            const(char)[] repeated = withArticle(note.label, articled[]);
            return printed(buffer, "You already have %.*s, or it is in the queue.", cast(int) repeated.length, repeated.ptr);
        case NoteKind.learned:
            return printed(buffer, "Noticed: %.*s. The journal has more.", labelLength, note.label.ptr);
        case NoteKind.written:
            return note.written();
        case NoteKind.told:
            return printed(buffer, "%.*s", labelLength, note.label.ptr);
        case NoteKind.marked:
            return printed(buffer, "Added mark %.0f here.", cast(double) note.amount);
        case NoteKind.unmarked:
            return printed(buffer, "Deleted mark %.0f.", cast(double) note.amount);
        case NoteKind.marksFull:
            return printed(buffer, "You can have at most %.0f marks. Delete one on the map first.", cast(double) note.amount);
        case NoteKind.recording:
            return printed(buffer, "Recording started.");
        case NoteKind.cloned:
            return printed(buffer, "Clone %.0f started. Give it the blocks that it should place.", cast(double) note.amount);
        case NoteKind.lacksTool:
            const(char)[] used = withArticle(item, articled[]);
            return printed(buffer, "Clone %.0f needs %.*s, and you have none to give it.", cast(double) note.amount, cast(int) used.length, used.ptr);
        case NoteKind.spooled:
            return printed(buffer, "Recorded onto a spool. Place it to start a clone there.");
        case NoteKind.cloneDeleted:
            return printed(buffer, "Deleted clone %.0f.", cast(double) note.amount);
        case NoteKind.needsLens:
            return printed(buffer, "You need a lens to glide there.");
        case NoteKind.reached:
            return printed(buffer, "Reached: %.*s.", labelLength, note.label.ptr);
        case NoteKind.worldMissing:
            return printed(buffer, "This world needs a plugin that is not installed.");
        case NoteKind.leading:
            if (note.code == 0) {
                return printed(buffer, "The way is hidden now.");
            } else if (note.amount == 0) {
                return printed(buffer, "The round map shows the way to where the world starts.");
            } else {
                return printed(buffer, "The round map shows the way to mark %.0f.", cast(double) note.amount);
            }
    }
}
