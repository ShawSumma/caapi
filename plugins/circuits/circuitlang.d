module plugins.circuits.circuitlang;

import base.array : Array;
import base.maybe : MaybeIndex;
import base.stdio : printed;
import plugins.circuits.signallang : Level, MOST_SIGNAL_VALUE, Op, SIGNS, afterDigits, afterSpaces, afterWord, isDigit, isLetter, joined, signAt, truthOf, withinSignals;

enum size_t FAULT_CAPACITY = 96;
enum uint MOST_CELLS = 256;
enum uint MOST_SHOWN_DIGITS = 9;
enum uint MOST_PACE = 3600;
enum string LOADS = "<-";
immutable string[10] KEYWORDS = ["in", "let", "reg", "ram", "rom", "pace", "show", "lamp", "wide", "when"];

enum PartKind : ubyte {
    number,
    name,
    cell,
    not,
    negate,
    joined,
}

struct Part {
    PartKind kind;
    Op op;
    int value;
    uint left;
    uint right;
}

enum NameKind : ubyte {
    input,
    net,
    register,
    rom,
    ram,
}

struct Named {
    const(char)[] text;
    NameKind kind;
    uint first;
    uint count;
}

struct Load {
    uint name;
    uint worth;
    MaybeIndex!uint address;
    MaybeIndex!uint when;
}

enum ShownAs : ubyte {
    digits,
    lamp,
}

struct Shown {
    ShownAs kind;
    uint worth;
    uint digits;
}

struct CircuitFault {
    char[FAULT_CAPACITY] text = 0;
    uint line;

    bool isPresent() const {
        return line > 0;
    }
}

struct Circuit {
    Array!Part parts;
    Array!Named names;
    Array!int constants;
    Array!Load loads;
    Array!Shown shown;
    uint slots;
    uint pace = 1;
    CircuitFault fault;

    MaybeIndex!uint nameCalled(const(char)[] text) const {
        uint index = 0;
        while (index < names.length && names.ptr[index].text != text) {
            index += 1;
        }
        return MaybeIndex!uint.within(index, names.length);
    }

    void release() {
        parts.release();
        names.release();
        constants.release();
        loads.release();
        shown.release();
    }
}

bool isKeyword(const(char)[] word) {
    size_t index = 0;
    while (index < KEYWORDS.length && KEYWORDS[index] != word) {
        index += 1;
    }
    return index < KEYWORDS.length;
}

struct CircuitReader {
    Circuit made;
    const(char)[] text;
    size_t at;
    uint line;

    bool isFine() const {
        return !made.fault.isPresent();
    }

    void fail(const(char)* format, const(char)[] about) {
        if (isFine()) {
            made.fault.line = line;
            printed(made.fault.text[], format, cast(int) about.length, about.ptr);
        }
    }

    const(char)[] rest() const {
        return text[at .. $];
    }

    void skip() {
        at = afterSpaces(text, at);
    }

    const(char)[] word() {
        skip();
        size_t start = at;
        if (at < text.length && isLetter(text[at])) {
            at = afterWord(text, at);
        }
        return text[start .. at];
    }

    bool takes(const(char)[] sign) {
        skip();
        if (text.length - at >= sign.length && text[at .. at + sign.length] == sign) {
            at += sign.length;
            return true;
        } else {
            return false;
        }
    }

    bool takesWord(const(char)[] wanted) {
        size_t before = at;
        if (word() == wanted) {
            return true;
        } else {
            at = before;
            return false;
        }
    }

    void need(string sign) {
        if (!takes(sign)) {
            fail("this sign is missing: %.*s", sign);
        }
    }

    int number() {
        skip();
        long value = 0;
        size_t end = afterDigits(text, at);
        if (end == at) {
            fail("a number belongs before: %.*s", rest());
        }
        foreach (digit; text[at .. end]) {
            if (value <= MOST_SIGNAL_VALUE) {
                value = value * 10 + (digit - '0');
            }
        }
        if (value > MOST_SIGNAL_VALUE) {
            fail("this number is too large: %.*s", text[at .. end]);
        }
        at = end;
        return withinSignals(value);
    }

    int signedNumber() {
        if (takes("-")) {
            return -number();
        } else {
            return number();
        }
    }

    uint countedNumber(uint most) {
        skip();
        size_t start = at;
        int value = number();
        if (value < 1 || value > most) {
            fail("this count is out of range: %.*s", text[start .. at]);
            return 1;
        } else {
            return value;
        }
    }

    uint add(Part part) {
        made.parts.append(part);
        return cast(uint) made.parts.length - 1;
    }

    bool isBinaryAt(size_t sign, Level level) const {
        return sign < SIGNS.length && SIGNS[sign].level == level && SIGNS[sign].op != Op.not;
    }

    uint parse(Level level) {
        skip();
        size_t sign = signAt(text, at);
        if (level == Level.value) {
            return parseValue();
        } else if (level == Level.not && sign < SIGNS.length && SIGNS[sign].op == Op.not) {
            at += SIGNS[sign].text.length;
            uint denied = parse(Level.not);
            return add(Part(PartKind.not, Op.not, 0, denied));
        } else if (level == Level.negate && sign < SIGNS.length && SIGNS[sign].op == Op.minus) {
            at += SIGNS[sign].text.length;
            uint negated = parse(Level.negate);
            return add(Part(PartKind.negate, Op.negate, 0, negated));
        } else {
            Level tighter = cast(Level)(level + 1);
            uint left = parse(tighter);
            skip();
            sign = signAt(text, at);
            while (isFine() && isBinaryAt(sign, level)) {
                at += SIGNS[sign].text.length;
                uint right = parse(tighter);
                left = add(Part(PartKind.joined, SIGNS[sign].op, 0, left, right));
                skip();
                sign = signAt(text, at);
            }
            return left;
        }
    }

    uint parseValue() {
        if (at < text.length && isDigit(text[at])) {
            return add(Part(PartKind.number, Op.number, number()));
        } else if (takes("(")) {
            uint inside = parse(Level.or);
            need(")");
            return inside;
        } else {
            return parseName();
        }
    }

    uint parseName() {
        const(char)[] name = word();
        MaybeIndex!uint found = made.nameCalled(name);
        if (name.length == 0) {
            fail("a value belongs before: %.*s", rest());
            return add(Part.init);
        } else if (!found.exists) {
            fail("nothing above is called %.*s", name);
            return add(Part.init);
        } else if (hasCells(made.names.ptr[found.value].kind)) {
            need("[");
            uint address = parse(Level.or);
            need("]");
            return add(Part(PartKind.cell, Op.signal, 0, found.value, address));
        } else {
            return add(Part(PartKind.name, Op.signal, 0, found.value));
        }
    }

    const(char)[] newName() {
        const(char)[] name = word();
        if (name.length == 0) {
            fail("a name belongs before: %.*s", rest());
        } else if (isKeyword(name) || signAt(name, 0) < SIGNS.length) {
            fail("this word has a meaning of its own: %.*s", name);
        } else if (made.nameCalled(name).exists) {
            fail("two things are called %.*s", name);
        }
        return name;
    }

    void addSlots(NameKind kind, const(char)[] name, uint count) {
        made.names.append(Named(name, kind, made.slots, count));
        made.slots += count;
    }

    void readRom(const(char)[] name) {
        uint first = cast(uint) made.constants.length;
        need("=");
        skip();
        while (isFine() && at < text.length) {
            made.constants.append(signedNumber());
            skip();
        }
        made.names.append(Named(name, NameKind.rom, first, cast(uint) made.constants.length - first));
    }

    void readLoad(const(char)[] name) {
        MaybeIndex!uint found = made.nameCalled(name);
        if (!found.exists) {
            fail("no statement starts with %.*s", name);
        } else if (made.names.ptr[found.value].kind != NameKind.register && made.names.ptr[found.value].kind != NameKind.ram) {
            fail("only a reg or a ram can be loaded, not %.*s", name);
        } else {
            Load load = Load(found.value);
            if (made.names.ptr[found.value].kind == NameKind.ram) {
                need("[");
                load.address = MaybeIndex!uint.of(parse(Level.or));
                need("]");
            }
            need(LOADS);
            load.worth = parse(Level.or);
            if (takesWord("when")) {
                load.when = MaybeIndex!uint.of(parse(Level.or));
            }
            made.loads.append(load);
        }
    }

    void readStatement() {
        const(char)[] first = word();
        if (first == "in") {
            addSlots(NameKind.input, newName(), 1);
        } else if (first == "reg") {
            addSlots(NameKind.register, newName(), 1);
        } else if (first == "ram") {
            const(char)[] name = newName();
            addSlots(NameKind.ram, name, countedNumber(MOST_CELLS));
        } else if (first == "rom") {
            readRom(newName());
        } else if (first == "let") {
            const(char)[] name = newName();
            need("=");
            uint worth = parse(Level.or);
            made.names.append(Named(name, NameKind.net, worth, 1));
        } else if (first == "pace") {
            made.pace = countedNumber(MOST_PACE);
        } else if (first == "lamp") {
            made.shown.append(Shown(ShownAs.lamp, parse(Level.or), 1));
        } else if (first == "show") {
            Shown shown = Shown(ShownAs.digits, parse(Level.or), 1);
            if (takesWord("wide")) {
                shown.digits = countedNumber(MOST_SHOWN_DIGITS);
            }
            made.shown.append(shown);
        } else {
            readLoad(first);
        }
        skip();
        if (at < text.length) {
            fail("nothing belongs here: %.*s", rest());
        }
    }

    void readLine(const(char)[] whole) {
        size_t end = 0;
        while (end < whole.length && whole[end] != '#' && whole[end] != '\r') {
            end += 1;
        }
        line += 1;
        text = whole[0 .. end];
        at = afterSpaces(text, 0);
        if (at < text.length) {
            readStatement();
        }
    }
}

bool hasCells(NameKind kind) {
    return kind == NameKind.rom || kind == NameKind.ram;
}

Circuit circuitOf(const(char)[] source) {
    CircuitReader reader;
    size_t start = 0;
    while (start < source.length && reader.isFine()) {
        size_t end = start;
        while (end < source.length && source[end] != '\n') {
            end += 1;
        }
        reader.readLine(source[start .. end]);
        start = end + 1;
    }
    return reader.made;
}

struct CircuitRun {
    const(Circuit)* circuit;
    Array!int state;
    Array!int next;
    Array!int given;

    static CircuitRun of(return ref const Circuit circuit) {
        CircuitRun run;
        run.circuit = &circuit;
        run.state.resize(circuit.slots);
        run.next.resize(circuit.slots);
        run.given.resize(circuit.slots);
        return run;
    }

    int cellOf(ref const Named held, int address) const {
        if (address < 0 || address >= held.count) {
            return 0;
        } else if (held.kind == NameKind.rom) {
            return circuit.constants.ptr[held.first + address];
        } else {
            return state.ptr[held.first + address];
        }
    }

    int valueOf(uint index) const {
        const(Part)* part = &circuit.parts.ptr[index];
        final switch (part.kind) {
            case PartKind.number:
                return part.value;
            case PartKind.name:
                const(Named)* named = &circuit.names.ptr[part.left];
                if (named.kind == NameKind.net) {
                    return valueOf(named.first);
                } else {
                    return state.ptr[named.first];
                }
            case PartKind.cell:
                return cellOf(circuit.names.ptr[part.left], valueOf(part.right));
            case PartKind.not:
                return cast(int) truthOf(valueOf(part.left) == 0);
            case PartKind.negate:
                return -valueOf(part.left);
            case PartKind.joined:
                return withinSignals(joined(part.op, valueOf(part.left), valueOf(part.right)));
        }
    }

    void step() {
        next.clear();
        next.appendAll(state.slice());
        foreach (ref named; circuit.names.slice()) {
            if (named.kind == NameKind.input) {
                next.ptr[named.first] = given.ptr[named.first];
            }
        }
        foreach (ref load; circuit.loads.slice()) {
            const(Named)* named = &circuit.names.ptr[load.name];
            int address = 0;
            if (load.address.exists) {
                address = valueOf(load.address.value);
            }
            if (address >= 0 && address < named.count && (!load.when.exists || valueOf(load.when.value) != 0)) {
                next.ptr[named.first + address] = valueOf(load.worth);
            }
        }
        Array!int before = state;
        state = next;
        next = before;
    }

    void release() {
        state.release();
        next.release();
        given.release();
    }
}
