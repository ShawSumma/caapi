module plugins.game.bindings;

import base.array : Array;
import base.maybe : Maybe;
import base.names : ENUM_NAMES;
import plugins.game.config : ConfigEntry;
import plugins.game.game : Game;

enum size_t KEY_NAME_CAPACITY = 24;
enum string BINDING_PREFIX = "bind_";

enum Action : ubyte {
    forward,
    back,
    left,
    right,
    jump,
    sink,
    turnLeft,
    turnRight,
    lookUp,
    lookDown,
    mine,
    use,
    inventory,
    journal,
    previousSlot,
    nextSlot,
    slot1,
    slot2,
    slot3,
    slot4,
    slot5,
    slot6,
    slot7,
    slot8,
    slot9,
    slot10,
    slot11,
    slot12,
    fly,
    noclip,
    previousWorld,
    nextWorld,
    nextPreset,
    mark,
    nextMark,
    zoom,
    record,
    cheats,
    clones,
    turnBundle,
    drop,
    guide,
    pick,
    catalog,
    snapshot,
}

enum uint ACTION_COUNT = Action.max + 1;
enum uint MOST_EXTRAS = 8;
enum uint MOST_BOUND = ACTION_COUNT + MOST_EXTRAS;

enum Rules : ubyte {
    survival,
    creative,
}

immutable string[Rules.max + 1] RULES_TITLES = [Rules.survival: "Survival", Rules.creative: "Creative"];

struct ActionInfo {
    string label;
    string key;
    Rules needs;
}

immutable ActionInfo[ACTION_COUNT] ACTIONS = [
    Action.forward: ActionInfo("Walk forward", "w", Rules.survival),
    Action.back: ActionInfo("Walk back", "s", Rules.survival),
    Action.left: ActionInfo("Step left", "a", Rules.survival),
    Action.right: ActionInfo("Step right", "d", Rules.survival),
    Action.jump: ActionInfo("Jump, or fly up", "space", Rules.survival),
    Action.sink: ActionInfo("Crouch, or fly down", "Shift_L", Rules.survival),
    Action.turnLeft: ActionInfo("Turn left", "Left", Rules.survival),
    Action.turnRight: ActionInfo("Turn right", "Right", Rules.survival),
    Action.lookUp: ActionInfo("Look up", "Up", Rules.survival),
    Action.lookDown: ActionInfo("Look down", "Down", Rules.survival),
    Action.mine: ActionInfo("Break blocks (hold)", "button1", Rules.survival),
    Action.use: ActionInfo("Place or use", "button3", Rules.survival),
    Action.inventory: ActionInfo("Inventory", "e", Rules.survival),
    Action.journal: ActionInfo("Journal", "j", Rules.survival),
    Action.previousSlot: ActionInfo("Previous slot", "button4", Rules.survival),
    Action.nextSlot: ActionInfo("Next slot", "button5", Rules.survival),
    Action.slot1: ActionInfo("Slot 1", "1", Rules.survival),
    Action.slot2: ActionInfo("Slot 2", "2", Rules.survival),
    Action.slot3: ActionInfo("Slot 3", "3", Rules.survival),
    Action.slot4: ActionInfo("Slot 4", "4", Rules.survival),
    Action.slot5: ActionInfo("Slot 5", "5", Rules.survival),
    Action.slot6: ActionInfo("Slot 6", "6", Rules.survival),
    Action.slot7: ActionInfo("Slot 7", "7", Rules.survival),
    Action.slot8: ActionInfo("Slot 8", "8", Rules.survival),
    Action.slot9: ActionInfo("Slot 9", "9", Rules.survival),
    Action.slot10: ActionInfo("Slot 10", "0", Rules.survival),
    Action.slot11: ActionInfo("Slot 11", "minus", Rules.survival),
    Action.slot12: ActionInfo("Slot 12", "equal", Rules.survival),
    Action.fly: ActionInfo("Walk or fly", "v", Rules.creative),
    Action.noclip: ActionInfo("Fly through walls", "n", Rules.creative),
    Action.previousWorld: ActionInfo("Previous world", "bracketleft", Rules.creative),
    Action.nextWorld: ActionInfo("Next world", "bracketright", Rules.creative),
    Action.nextPreset: ActionInfo("Next view effect", "p", Rules.creative),
    Action.mark: ActionInfo("Map", "m", Rules.survival),
    Action.nextMark: ActionInfo("Point to the next mark", "g", Rules.survival),
    Action.zoom: ActionInfo("Zoom (hold)", "z", Rules.survival),
    Action.record: ActionInfo("Record a clone, or stop", "r", Rules.survival),
    Action.cheats: ActionInfo("Cheats", "c", Rules.creative),
    Action.clones: ActionInfo("Your clones", "k", Rules.survival),
    Action.turnBundle: ActionInfo("Switch kind in a stack", "b", Rules.survival),
    Action.drop: ActionInfo("Drop 1, or all if crouched", "q", Rules.survival),
    Action.guide: ActionInfo("Guide", "h", Rules.survival),
    Action.pick: ActionInfo("Pick the block you face", "button2", Rules.creative),
    Action.catalog: ActionInfo("All items", "i", Rules.creative),
    Action.snapshot: ActionInfo("Save and take a screenshot", "F12", Rules.survival),
];

struct Extra {
    string name;
    ActionInfo info;
    void function(ref Game game) press;
    void function(ref Game game) release;
}

struct Bound {
    ubyte id;

    static Bound of(Action action) {
        return Bound(action);
    }
}

uint boundCount(const(Extra)[] extras) {
    return ACTION_COUNT + cast(uint) extras.length;
}

bool isExtra(Bound bound) {
    return bound.id >= ACTION_COUNT;
}

ref const(Extra) extraOf(const(Extra)[] extras, Bound bound) {
    return extras[bound.id - ACTION_COUNT];
}

ActionInfo infoOf(const(Extra)[] extras, Bound bound) {
    if (isExtra(bound)) {
        return extras.extraOf(bound).info;
    } else {
        return ACTIONS[bound.id];
    }
}

const(char)[] nameOf(const(Extra)[] extras, Bound bound) {
    if (isExtra(bound)) {
        return extras.extraOf(bound).name;
    } else {
        return ENUM_NAMES!Action[bound.id];
    }
}

Maybe!Bound boundNamed(const(Extra)[] extras, const(char)[] name) {
    uint id = 0;
    while (id < extras.boundCount() && extras.nameOf(Bound(cast(ubyte) id)) != name) {
        id += 1;
    }
    if (id < extras.boundCount()) {
        return Maybe!Bound.of(Bound(cast(ubyte) id));
    } else {
        return Maybe!Bound.init;
    }
}

struct KeyName {
    char[KEY_NAME_CAPACITY] text;
    ubyte length;

    static KeyName of(const(char)[] name) {
        KeyName made;
        size_t length = name.length;
        if (length > KEY_NAME_CAPACITY) {
            length = KEY_NAME_CAPACITY;
        }
        foreach (index; 0 .. length) {
            made.text[index] = name[index];
        }
        made.length = cast(ubyte) length;
        return made;
    }

    const(char)[] slice() const return {
        return text[0 .. length];
    }
}

char lowered(char c) {
    if (c >= 'A' && c <= 'Z') {
        return cast(char)(c - 'A' + 'a');
    } else {
        return c;
    }
}

bool isSameKey(const(char)[] a, const(char)[] b) {
    size_t index = 0;
    while (index < a.length && index < b.length && lowered(a[index]) == lowered(b[index])) {
        index += 1;
    }
    return index == a.length && index == b.length;
}

bool isAllowed(const(Extra)[] extras, Bound bound, Rules rules) {
    return extras.infoOf(bound).needs == Rules.survival || rules == Rules.creative;
}

struct Bindings {
    KeyName[MOST_BOUND] keys;

    static Bindings defaults(const(Extra)[] extras) {
        Bindings made;
        foreach (id; 0 .. extras.boundCount()) {
            made.keys[id] = KeyName.of(extras.infoOf(Bound(cast(ubyte) id)).key);
        }
        return made;
    }

    Maybe!Bound boundOf(const(Extra)[] extras, const(char)[] name, Rules rules) const {
        uint id = 0;
        while (id < extras.boundCount() && !(keys[id].length > 0 && isSameKey(keys[id].slice(), name) && extras.isAllowed(Bound(cast(ubyte) id), rules))) {
            id += 1;
        }
        if (id < extras.boundCount()) {
            return Maybe!Bound.of(Bound(cast(ubyte) id));
        } else {
            return Maybe!Bound.init;
        }
    }

    void bind(const(Extra)[] extras, Bound bound, const(char)[] name) {
        foreach (id; 0 .. extras.boundCount()) {
            if (isSameKey(keys[id].slice(), name) && extras.infoOf(Bound(cast(ubyte) id)).needs == extras.infoOf(bound).needs) {
                keys[id] = KeyName.init;
            }
        }
        keys[bound.id] = KeyName.of(name);
    }

    void apply(const(Extra)[] extras, ConfigEntry entry) {
        if (entry.key.length > BINDING_PREFIX.length && entry.key[0 .. BINDING_PREFIX.length] == BINDING_PREFIX) {
            Maybe!Bound bound = extras.boundNamed(entry.key[BINDING_PREFIX.length .. $]);
            if (bound.exists) {
                keys[bound.value.id] = KeyName.of(entry.value);
            }
        }
    }
}
