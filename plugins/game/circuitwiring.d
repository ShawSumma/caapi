module plugins.game.circuitwiring;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf;
import base.stdio : printed;
import plugins.crafting.items : Item, itemAt, itemCount;
import plugins.game.circuitlang : Circuit, CircuitFault, NameKind, Named, Part, PartKind, Shown, ShownAs;
import plugins.game.game : Game;
import plugins.game.names : NAME_CAPACITY, itemName;
import plugins.game.naming : LABEL_CAPACITY, Label;
import plugins.game.signallang : LETTERS, Op, SIGNS, Signal, Token, TokenKind, signalCalled, signalOfItem, tokenAt;
import plugins.game.signals : PROGRAM_LINES, RuleText;

enum size_t LEAST_SIGNAL_NAME = 2;
enum size_t MOST_SIGNAL_NAME = 10;
enum uint LEAST_STEP_TICKS = 2;
enum string LEVER_SIGNAL = "a";
enum char FIRST_LETTER = 'b';

struct Cluster {
    uint first;
    uint count;
}

struct ShownSignal {
    ShownAs kind;
    Label signal;
    uint digits;
}

struct LogicProgram {
    RuleText[PROGRAM_LINES] rules;
    uint count;
}

struct Written {
    Label text;
    uint level;
    bool isSettled;
}

struct PreparedLoad {
    uint first;
    uint count;
    Label worth;
    Label when;
    Label address;
    MaybeIndex!uint cell;
}

struct Wiring {
    Array!LogicProgram logic;
    Array!LogicProgram inputs;
    Array!ShownSignal shown;
    Array!Label slots;
    Label phase;
    uint ticks;
    CircuitFault fault;

    void release() {
        logic.release();
        inputs.release();
        shown.release();
        slots.release();
    }
}

Label textOfOp(Op op) {
    size_t index = 0;
    while (SIGNS[index].op != op) {
        index += 1;
    }
    return Label.of(SIGNS[index].text);
}

Label numbered(int value) {
    char[NAME_CAPACITY] buffer;
    return Label.of(printed(buffer[], "%d", value));
}

struct Wirer {
    const(Game)* game;
    const(Circuit)* circuit;
    Wiring made;
    Array!RuleText nets;
    Array!RuleText choices;
    Array!RuleText kept;
    Array!Cluster keptTogether;
    Array!Label netNames;
    Array!uint netLevels;
    Array!PreparedLoad loads;
    uint lettersUsed;
    uint itemsUsed;
    uint deepest;

    void fail(string message) {
        if (!made.fault.isPresent()) {
            made.fault.line = 1;
            printed(made.fault.text[], "%s", message.ptr);
        }
    }

    bool isSignalName(Item item, const(char)[] name) const {
        if (name.length < LEAST_SIGNAL_NAME || name.length > MOST_SIGNAL_NAME) {
            return false;
        } else {
            Token token = tokenAt(name, 0);
            Maybe!Signal called = signalCalled(*game, name);
            return token.kind == TokenKind.name && token.to == name.length && called.exists && called.value == signalOfItem(item);
        }
    }

    Label fresh() {
        if (lettersUsed + 1 < LETTERS) {
            char[1] letter = [cast(char)(FIRST_LETTER + lettersUsed)];
            lettersUsed += 1;
            return Label.of(letter[]);
        } else {
            char[NAME_CAPACITY] buffer;
            Label found;
            while (found.length == 0 && itemsUsed + 1 < game.crafting.items.itemCount()) {
                itemsUsed += 1;
                Item item = game.crafting.items.itemAt(itemsUsed);
                const(char)[] name = (*game).itemName(item, buffer[]);
                if (isSignalName(item, name)) {
                    found = Label.of(name);
                }
            }
            if (found.length == 0) {
                fail("it needs more signals than there are names for");
            }
            return found;
        }
    }

    Written hoisted(Written from) {
        Label target = fresh();
        nets.append(RuleText(target, from.text));
        deepest = higherOf(deepest, from.level + 1);
        return Written(target, from.level + 1, true);
    }

    Written settled(Written from) {
        if (from.isSettled) {
            return from;
        } else {
            return hoisted(from);
        }
    }

    Written chosen(ref const Named held, uint address) {
        const(Part)* part = &circuit.parts.ptr[address];
        if (part.kind == PartKind.number) {
            return cellAt(held, part.value);
        } else {
            Written at = hoisted(written(address));
            Label target = fresh();
            foreach (index; 0 .. held.count) {
                char[NAME_CAPACITY] buffer;
                Written cell = cellAt(held, index);
                choices.append(RuleText(target, cell.text, Label.of(printed(buffer[], "%.*s = %u", cast(int) at.text.length, at.text.text.ptr, index))));
            }
            deepest = higherOf(deepest, at.level + 1);
            return Written(target, at.level + 1, true);
        }
    }

    Written cellAt(ref const Named held, int index) {
        if (index < 0 || index >= held.count) {
            return Written(numbered(0), 0, true);
        } else if (held.kind == NameKind.rom) {
            return Written(numbered(circuit.constants.ptr[held.first + index]), 0, true);
        } else {
            return Written(made.slots.ptr[held.first + index], 0, false);
        }
    }

    Written named(uint index) {
        const(Named)* found = &circuit.names.ptr[index];
        if (found.kind == NameKind.net) {
            return Written(netNames.ptr[index], netLevels.ptr[index], true);
        } else {
            return Written(made.slots.ptr[found.first], 0, false);
        }
    }

    Written prefixed(string prefix, Written of) {
        Written inside = of;
        if (inside.text.length + prefix.length + 2 > LABEL_CAPACITY) {
            inside = hoisted(inside);
        }
        char[2 * LABEL_CAPACITY] buffer;
        return Written(Label.of(printed(buffer[], "(%s%.*s)", prefix.ptr, cast(int) inside.text.length, inside.text.text.ptr)), inside.level, false);
    }

    Written both(Op op, Written left, Written right) {
        Label sign = textOfOp(op);
        while (left.text.length + right.text.length + sign.length + 4 > LABEL_CAPACITY) {
            if (left.text.length > right.text.length) {
                left = hoisted(left);
            } else {
                right = hoisted(right);
            }
        }
        char[2 * LABEL_CAPACITY] buffer;
        const(char)[] whole = printed(buffer[], "(%.*s %.*s %.*s)", cast(int) left.text.length, left.text.text.ptr, cast(int) sign.length, sign.text.ptr, cast(int) right.text.length, right.text.text.ptr);
        return Written(Label.of(whole), higherOf(left.level, right.level), false);
    }

    Written written(uint index) {
        const(Part)* part = &circuit.parts.ptr[index];
        final switch (part.kind) {
            case PartKind.number:
                return Written(numbered(part.value), 0, true);
            case PartKind.name:
                return named(part.left);
            case PartKind.cell:
                return chosen(circuit.names.ptr[part.left], part.right);
            case PartKind.not:
                return prefixed("not ", written(part.left));
            case PartKind.negate:
                return prefixed("-", written(part.left));
            case PartKind.joined:
                Written left = written(part.left);
                Written right = written(part.right);
                return both(part.op, left, right);
        }
    }

    void nameSlots() {
        made.phase = fresh();
        foreach (_; 0 .. circuit.slots) {
            made.slots.append(fresh());
        }
    }

    void wireNets() {
        foreach (ref each; circuit.names.slice()) {
            Written net;
            if (each.kind == NameKind.net) {
                net = settled(written(each.first));
            }
            netNames.append(net.text);
            netLevels.append(net.level);
        }
    }

    void prepareLoads() {
        foreach (ref load; circuit.loads.slice()) {
            const(Named)* target = &circuit.names.ptr[load.name];
            PreparedLoad ready = PreparedLoad(target.first, target.count, settled(written(load.worth)).text);
            if (load.when.exists) {
                ready.when = settled(written(load.when.value)).text;
            }
            if (load.address.exists && circuit.parts.ptr[load.address.value].kind == PartKind.number) {
                ready.cell = MaybeIndex!uint.of(circuit.parts.ptr[load.address.value].value);
            } else if (load.address.exists) {
                ready.address = settled(written(load.address.value)).text;
            }
            loads.append(ready);
        }
    }

    bool isPlainRegister(uint part) const {
        return circuit.parts.ptr[part].kind == PartKind.name && circuit.names.ptr[circuit.parts.ptr[part].left].kind != NameKind.net;
    }

    void prepareShown() {
        foreach (ref each; circuit.shown.slice()) {
            Label signal;
            if (isPlainRegister(each.worth)) {
                signal = named(circuit.parts.ptr[each.worth].left).text;
            } else {
                uint slot = cast(uint) made.slots.length;
                signal = fresh();
                made.slots.append(signal);
                loads.append(PreparedLoad(slot, 1, settled(written(each.worth)).text));
            }
            made.shown.append(ShownSignal(each.kind, signal, each.digits));
        }
    }

    Label latching(ref const PreparedLoad load, uint cell) const {
        char[2 * LABEL_CAPACITY] buffer;
        const(char)[] text = printed(buffer[], "%.*s = %u", cast(int) made.phase.length, made.phase.text.ptr, made.ticks - 1);
        size_t length = text.length;
        if (load.when.length > 0) {
            length += printed(buffer[length .. $], " and %.*s", cast(int) load.when.length, load.when.text.ptr).length;
        }
        if (load.address.length > 0) {
            length += printed(buffer[length .. $], " and %.*s = %u", cast(int) load.address.length, load.address.text.ptr, cell).length;
        }
        return Label.of(buffer[0 .. length]);
    }

    bool isInput(uint slot) const {
        size_t index = 0;
        while (index < circuit.names.length && !(circuit.names.ptr[index].kind == NameKind.input && circuit.names.ptr[index].first == slot)) {
            index += 1;
        }
        return index < circuit.names.length;
    }

    void keepSlot(uint slot) {
        Label name = made.slots.ptr[slot];
        Cluster together = Cluster(cast(uint) kept.length, 1);
        kept.append(RuleText(name, name));
        foreach (ref load; loads.slice()) {
            if (slot >= load.first && slot < load.first + load.count && (!load.cell.exists || load.cell.value == slot - load.first)) {
                kept.append(RuleText(name, load.worth, latching(load, slot - load.first)));
                together.count += 1;
            }
        }
        if (together.count > PROGRAM_LINES) {
            fail("one reg or ram is loaded in more than 5 statements");
        } else {
            keptTogether.append(together);
        }
    }

    void keepInput(uint slot) {
        Label name = made.slots.ptr[slot];
        PreparedLoad always;
        LogicProgram program;
        program.rules[0] = RuleText(name, name);
        program.rules[1] = RuleText(name, Label.of(LEVER_SIGNAL), latching(always, 0));
        program.count = 2;
        made.inputs.append(program);
    }

    void pack(const(RuleText)[] rules, uint from) {
        if (made.logic.length == from || made.logic.ptr[made.logic.length - 1].count + rules.length > PROGRAM_LINES) {
            LogicProgram opened;
            made.logic.append(opened);
        }
        LogicProgram* last = &made.logic.ptr[made.logic.length - 1];
        foreach (ref rule; rules) {
            last.rules[last.count] = rule;
            last.count += 1;
        }
    }

    void packSingly(ref const Array!RuleText rules) {
        uint from = cast(uint) made.logic.length;
        foreach (index; 0 .. rules.length) {
            pack(rules.slice()[index .. index + 1], from);
        }
    }

    void packAll() {
        char[LABEL_CAPACITY] buffer;
        nets.append(RuleText(made.phase, Label.of(printed(buffer[], "(%.*s + 1) %% %u", cast(int) made.phase.length, made.phase.text.ptr, made.ticks))));
        packSingly(nets);
        packSingly(choices);
        uint from = cast(uint) made.logic.length;
        foreach (together; keptTogether.slice()) {
            pack(kept.slice()[together.first .. together.first + together.count], from);
        }
    }

    void wire() {
        nameSlots();
        wireNets();
        prepareLoads();
        prepareShown();
        made.ticks = higherOf(higherOf(deepest + 1, circuit.pace), LEAST_STEP_TICKS);
        foreach (slot; 0 .. cast(uint) made.slots.length) {
            if (isInput(slot)) {
                keepInput(slot);
            } else {
                keepSlot(slot);
            }
        }
        if (!made.fault.isPresent()) {
            packAll();
        }
    }

    void release() {
        nets.release();
        choices.release();
        kept.release();
        keptTogether.release();
        netNames.release();
        netLevels.release();
        loads.release();
    }
}

Wiring wiringOf(ref const Game game, ref const Circuit circuit) {
    Wirer wirer;
    wirer.game = &game;
    wirer.circuit = &circuit;
    wirer.wire();
    wirer.release();
    return wirer.made;
}
