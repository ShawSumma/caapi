module plugins.game.input;

import base.maybe : Maybe;
import base.stdio : printed;
import common.character.controller : MovementMode;
import plugins.api.flags : Flags;
import plugins.crafting.inventory : Cycle;
import plugins.game.bindings : ACTION_COUNT, Action, Bindings, Bound, Extra, extraOf, extras, isExtra, isSameKey;
import plugins.game.clones : toggleRecording;
import plugins.game.dropping : DropAmount, dropHeld;
import plugins.game.game : Game, Key, KeyStroke, Naming, Screen;

enum string ESCAPE_KEY = "Escape";
enum string ENTER_KEY = "Return";
enum string ERASE_KEY = "BackSpace";
enum size_t BUTTON_NAME_CAPACITY = 12;

enum Request : ubyte {
    nothing,
    previousWorld,
    nextWorld,
    menu,
    bindingsChanged,
}

struct KeyLabel {
    string name;
    string label;
}

immutable KeyLabel[] KEY_LABELS = [
    KeyLabel("button1", "left mouse"),
    KeyLabel("button2", "middle mouse"),
    KeyLabel("button3", "right mouse"),
    KeyLabel("button4", "wheel up"),
    KeyLabel("button5", "wheel down"),
    KeyLabel("Shift_L", "left shift"),
    KeyLabel("bracketleft", "["),
    KeyLabel("bracketright", "]"),
    KeyLabel("minus", "-"),
    KeyLabel("equal", "="),
    KeyLabel("Left", "left arrow"),
    KeyLabel("Right", "right arrow"),
    KeyLabel("Up", "up arrow"),
    KeyLabel("Down", "down arrow"),
    KeyLabel("Return", "enter"),
];

const(char)[] keyLabel(const(char)[] name) {
    size_t index = 0;
    while (index < KEY_LABELS.length && !isSameKey(KEY_LABELS[index].name, name)) {
        index += 1;
    }
    if (index < KEY_LABELS.length) {
        return KEY_LABELS[index].label;
    } else if (name.length == 0) {
        return "unbound";
    } else {
        return name;
    }
}

immutable Maybe!Key[ACTION_COUNT] HELD_KEYS = [
    Action.forward: Maybe!Key.of(Key.forward),
    Action.back: Maybe!Key.of(Key.back),
    Action.left: Maybe!Key.of(Key.left),
    Action.right: Maybe!Key.of(Key.right),
    Action.jump: Maybe!Key.of(Key.up),
    Action.sink: Maybe!Key.of(Key.down),
    Action.turnLeft: Maybe!Key.of(Key.yawLeft),
    Action.turnRight: Maybe!Key.of(Key.yawRight),
    Action.lookUp: Maybe!Key.of(Key.pitchUp),
    Action.lookDown: Maybe!Key.of(Key.pitchDown),
    Action.mine: Maybe!Key.of(Key.mine),
    Action.zoom: Maybe!Key.of(Key.zoom),
];

Maybe!Key heldKeyOf(Action action) {
    return HELD_KEYS[action];
}

void letGo(ref Game game, ref const Extra extra) {
    if (extra.release !is null) {
        extra.release(game);
    }
}

struct Controls {
    Bindings bindings;
    Flags!Key held;
    Maybe!Bound awaiting;

    static Controls make() {
        return Controls(Bindings.defaults());
    }

    Request keyDown(ref Game game, const(char)[] name, KeyStroke press) {
        if (game.naming.exists) {
            typeName(game, name);
            return Request.nothing;
        } else if (awaiting.exists) {
            if (!isSameKey(name, ESCAPE_KEY)) {
                bindings.bind(awaiting.value, name);
            }
            awaiting = Maybe!Bound.init;
            return Request.bindingsChanged;
        } else if (isSameKey(name, ESCAPE_KEY) && game.screen != Screen.none) {
            game.leaveScreen();
            return Request.nothing;
        } else if (isSameKey(name, ESCAPE_KEY)) {
            return Request.menu;
        } else {
            Maybe!Bound bound = bindings.boundOf(name, game.rules);
            if (!bound.exists) {
                return Request.nothing;
            } else if (isExtra(bound.value)) {
                if (press == KeyStroke.first) {
                    extraOf(bound.value).press(game);
                }
                return Request.nothing;
            } else if (heldKeyOf(cast(Action) bound.value.id).exists) {
                held.set(heldKeyOf(cast(Action) bound.value.id).value);
                return Request.nothing;
            } else if (press == KeyStroke.first) {
                if (cast(Action) bound.value.id == Action.use) {
                    held.set(Key.use);
                }
                return run(game, cast(Action) bound.value.id);
            } else {
                return Request.nothing;
            }
        }
    }

    void keyUp(ref Game game, const(char)[] name) {
        Maybe!Bound bound = bindings.boundOf(name, game.rules);
        if (bound.exists && isExtra(bound.value)) {
            letGo(game, extraOf(bound.value));
        } else if (bound.exists && cast(Action) bound.value.id == Action.use) {
            held.clear(Key.use);
        } else if (bound.exists && heldKeyOf(cast(Action) bound.value.id).exists) {
            held.clear(heldKeyOf(cast(Action) bound.value.id).value);
        }
    }

    void letGoAll(ref Game game) {
        held = Flags!Key.init;
        foreach (ref extra; extras.slice()) {
            letGo(game, extra);
        }
    }

    Request run(ref Game game, Action action) {
        final switch (action) {
            case Action.forward:
            case Action.back:
            case Action.left:
            case Action.right:
            case Action.jump:
            case Action.sink:
            case Action.turnLeft:
            case Action.turnRight:
            case Action.lookUp:
            case Action.lookDown:
            case Action.mine:
            case Action.zoom:
                return Request.nothing;
            case Action.slot1:
            case Action.slot2:
            case Action.slot3:
            case Action.slot4:
            case Action.slot5:
            case Action.slot6:
            case Action.slot7:
            case Action.slot8:
            case Action.slot9:
            case Action.slot10:
            case Action.slot11:
            case Action.slot12:
                game.inventory.select(action - Action.slot1);
                return Request.nothing;
            case Action.use:
                if (held.has(Key.down)) {
                    game.placeBlock();
                } else {
                    game.interact();
                }
                return Request.nothing;
            case Action.inventory:
                game.toggle(Screen.character);
                return Request.nothing;
            case Action.journal:
                game.toggle(Screen.journal);
                return Request.nothing;
            case Action.guide:
                game.toggle(Screen.guide);
                return Request.nothing;
            case Action.previousSlot:
                game.inventory.cycle(Cycle.back);
                return Request.nothing;
            case Action.nextSlot:
                game.inventory.cycle(Cycle.ahead);
                return Request.nothing;
            case Action.fly:
                game.toggleMode(MovementMode.walk);
                return Request.nothing;
            case Action.noclip:
                game.toggleMode(MovementMode.noclip);
                return Request.nothing;
            case Action.previousWorld:
                return Request.previousWorld;
            case Action.nextWorld:
                return Request.nextWorld;
            case Action.throwBlock:
                game.throwBlock();
                return Request.nothing;
            case Action.nextPreset:
                game.nextPreset();
                return Request.nothing;
            case Action.mark:
                game.toggle(Screen.map);
                return Request.nothing;
            case Action.nextMark:
                game.leadToNextMark();
                return Request.nothing;
            case Action.record:
                game.toggleRecording();
                return Request.nothing;
            case Action.clones:
                game.toggle(Screen.clones);
                return Request.nothing;
            case Action.cheats:
                game.toggle(Screen.cheats);
                return Request.nothing;
            case Action.turnBundle:
                game.turnHeldBundle();
                return Request.nothing;
            case Action.pick:
                game.pickBlock();
                return Request.nothing;
            case Action.drop:
                if (held.has(Key.down)) {
                    dropHeld(game, DropAmount.stack);
                } else {
                    dropHeld(game, DropAmount.one);
                }
                return Request.nothing;
        }
    }
}

struct TypedKey {
    string name;
    char typed;
}

immutable TypedKey[7] TYPED_KEYS = [
    TypedKey("equal", '='),
    TypedKey("slash", '/'),
    TypedKey("space", ' '),
    TypedKey("minus", '-'),
    TypedKey("period", '.'),
    TypedKey("comma", ','),
    TypedKey("apostrophe", '\''),
];

void typeName(ref Game game, const(char)[] name) {
    size_t index = 0;
    while (index < TYPED_KEYS.length && !isSameKey(TYPED_KEYS[index].name, name)) {
        index += 1;
    }
    if (isSameKey(name, ESCAPE_KEY)) {
        game.naming = Maybe!Naming.init;
    } else if (isSameKey(name, ENTER_KEY)) {
        game.finishNaming();
    } else if (isSameKey(name, ERASE_KEY)) {
        game.naming.value.text.erase();
    } else if (index < TYPED_KEYS.length) {
        game.naming.value.text.append(TYPED_KEYS[index].typed);
    } else if (name.length == 1) {
        game.naming.value.text.append(name[0]);
    }
}

const(char)[] buttonName(uint button, char[] buffer) {
    return printed(buffer, "button%u", button);
}
