module plugins.game.input;

import base.maybe : Maybe;
import base.stdio : printed;
import common.character.controller : MovementMode;
import contract.flags : Flags;
import plugins.crafting.inventory : Cycle;
import plugins.game.bindings : ACTION_COUNT, Action, Bindings, Bound, Extra, KEY_NAME_CAPACITY, extraOf, isExtra, isSameKey;
import plugins.game.clones : toggleRecording;
import plugins.game.dropping : DropAmount, dropHeld;
import plugins.game.game : Game;
import plugins.game.keys : Key, KeyStroke;
import plugins.game.mapgraph : choiceStepOf, confirmChosen, isMapShown, markHere, removeChosen, renameChosen, stepChoice;
import plugins.game.marks : leadToNextMark;
import plugins.game.naming : Naming;
import plugins.game.screens : toggleCatalog, toggleInventory;
import plugins.game.senses : nextPreset;
import plugins.game.slots : pickBlock, turnHeldBundle;
import plugins.game.ui : Screen;

enum string ESCAPE_KEY = "Escape";
enum string ENTER_KEY = "Return";
enum string ERASE_KEY = "BackSpace";
enum string MARK_HERE_KEY = "space";
enum string RENAME_KEY = "n";
enum string REMOVE_KEY = "Delete";
enum char CAP_OPENS = '\x01';
enum char CAP_CLOSES = '\x02';
enum char CAP_SPACE = '\x03';
enum size_t CAP_CAPACITY = KEY_NAME_CAPACITY + 2;
enum string CLOSE_LABEL = "Close \x01Esc\x02";
enum string NAMING_KEYS = "\x01Enter\x02 Save  \x01Esc\x02 Cancel";
enum size_t BUTTON_NAME_CAPACITY = 12;
enum string BUTTON_PREFIX = "button";

enum Request : ubyte {
    nothing,
    previousWorld,
    nextWorld,
    menu,
    bindingsChanged,
    snapshot,
}

struct KeyLabel {
    string name;
    string label;
}

immutable KeyLabel[] KEY_LABELS = [
    KeyLabel("button1", "Left mouse"),
    KeyLabel("button2", "Middle mouse"),
    KeyLabel("button3", "Right mouse"),
    KeyLabel("button4", "Wheel up"),
    KeyLabel("button5", "Wheel down"),
    KeyLabel("Shift_L", "Left Shift"),
    KeyLabel("bracketleft", "["),
    KeyLabel("bracketright", "]"),
    KeyLabel("minus", "-"),
    KeyLabel("equal", "="),
    KeyLabel("Left", "Left arrow"),
    KeyLabel("Right", "Right arrow"),
    KeyLabel("Up", "Up arrow"),
    KeyLabel("Down", "Down arrow"),
    KeyLabel("space", "Space"),
    KeyLabel(ESCAPE_KEY, "Esc"),
    KeyLabel(ENTER_KEY, "Enter"),
    KeyLabel(ERASE_KEY, "Backspace"),
    KeyLabel(REMOVE_KEY, "Delete"),
];

enum string LETTER_LABELS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ";

const(char)[] keyLabel(const(char)[] name) {
    size_t index = 0;
    while (index < KEY_LABELS.length && !isSameKey(KEY_LABELS[index].name, name)) {
        index += 1;
    }
    if (index < KEY_LABELS.length) {
        return KEY_LABELS[index].label;
    } else if (name.length == 0) {
        return "Not set";
    } else if (name.length == 1 && name[0] >= 'a' && name[0] <= 'z') {
        return LETTER_LABELS[name[0] - 'a' .. name[0] - 'a' + 1];
    } else {
        return name;
    }
}

const(char)[] keyCap(const(char)[] name, char[] buffer) {
    const(char)[] label = keyLabel(name);
    buffer[0] = CAP_OPENS;
    foreach (index, letter; label) {
        if (letter == ' ') {
            buffer[index + 1] = CAP_SPACE;
        } else {
            buffer[index + 1] = letter;
        }
    }
    buffer[label.length + 1] = CAP_CLOSES;
    return buffer[0 .. label.length + 2];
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

    static Controls make(const(Extra)[] extras) {
        return Controls(Bindings.defaults(extras));
    }

    Request keyPressed(ref Game game, const(char)[] name, KeyStroke press, Maybe!char typed) {
        if (typed.exists) {
            typeText(game, typed.value);
        }
        return keyDown(game, name, press);
    }

    Request keyDown(ref Game game, const(char)[] name, KeyStroke press) {
        if (game.naming.exists) {
            typeName(game, name);
            return Request.nothing;
        } else if (awaiting.exists) {
            if (!isSameKey(name, ESCAPE_KEY)) {
                bindings.bind(game.linkage.extras, awaiting.value, name);
            }
            awaiting = Maybe!Bound.init;
            return Request.bindingsChanged;
        } else if (isSameKey(name, ESCAPE_KEY) && game.screen != Screen.none) {
            game.leaveScreen();
            return Request.nothing;
        } else if (isSameKey(name, ESCAPE_KEY)) {
            return Request.menu;
        } else if (isMapShown(game) && isSameKey(name, ENTER_KEY)) {
            confirmChosen(game);
            return Request.nothing;
        } else {
            Maybe!Bound bound = bindings.boundOf(game.linkage.extras, name, game.rules);
            if (isMapShown(game) && bound.exists && choiceStepOf(bound.value).exists) {
                stepChoice(game, choiceStepOf(bound.value).value);
                return Request.nothing;
            } else if (isMapShown(game) && isSameKey(name, MARK_HERE_KEY)) {
                markHere(game, 0);
                return Request.nothing;
            } else if (isMapShown(game) && isSameKey(name, RENAME_KEY)) {
                renameChosen(game);
                return Request.nothing;
            } else if (isMapShown(game) && isSameKey(name, REMOVE_KEY)) {
                removeChosen(game);
                return Request.nothing;
            } else if (!bound.exists) {
                return Request.nothing;
            } else if (isExtra(bound.value)) {
                if (press == KeyStroke.first) {
                    game.linkage.extras.extraOf(bound.value).press(game);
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
        Maybe!Bound bound = bindings.boundOf(game.linkage.extras, name, game.rules);
        if (bound.exists && isExtra(bound.value)) {
            letGo(game, game.linkage.extras.extraOf(bound.value));
        } else if (bound.exists && cast(Action) bound.value.id == Action.use) {
            held.clear(Key.use);
        } else if (bound.exists && heldKeyOf(cast(Action) bound.value.id).exists) {
            held.clear(heldKeyOf(cast(Action) bound.value.id).value);
        }
    }

    void letGoAll(ref Game game) {
        held = Flags!Key.init;
        foreach (ref extra; game.linkage.extras) {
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
                toggleInventory(game);
                return Request.nothing;
            case Action.catalog:
                toggleCatalog(game);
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
            case Action.snapshot:
                return Request.snapshot;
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

enum char FIRST_TYPED = ' ';
enum char LAST_TYPED = '~';

void typeName(ref Game game, const(char)[] name) {
    if (isSameKey(name, ESCAPE_KEY)) {
        game.naming = Maybe!Naming.init;
    } else if (isSameKey(name, ENTER_KEY)) {
        game.finishNaming();
    } else if (isSameKey(name, ERASE_KEY)) {
        game.naming.value.text.erase();
    }
}

void typeText(ref Game game, char typed) {
    if (game.naming.exists && typed >= FIRST_TYPED && typed <= LAST_TYPED) {
        game.naming.value.text.append(typed);
    }
}

const(char)[] buttonName(uint button, char[] buffer) {
    return printed(buffer, "%s%u", BUTTON_PREFIX.ptr, button);
}

bool isButtonName(const(char)[] name) {
    return name.length > BUTTON_PREFIX.length && name[0 .. BUTTON_PREFIX.length] == BUTTON_PREFIX;
}
