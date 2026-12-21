module plugins.game.signallang;

import base.array : Array;
import base.maybe : Maybe;
import base.numbers : clamped;
import plugins.crafting.items : Item, Items, contentNameOf, itemCount;
import plugins.game.game : Game;
import plugins.game.names : itemName;

enum uint LETTERS = 26;
enum uint FIRST_ITEM_SIGNAL = LETTERS + 1;
enum int MOST_SIGNAL_VALUE = 1_000_000_000;

enum Op : ubyte {
    only,
    plus,
    minus,
    times,
    over,
    rest,
    above,
    below,
    equals,
    and,
    or,
}

struct OpName {
    string word;
    Op op;
}

immutable OpName[16] OP_NAMES = [
    OpName("plus", Op.plus),
    OpName("+", Op.plus),
    OpName("minus", Op.minus),
    OpName("-", Op.minus),
    OpName("times", Op.times),
    OpName("*", Op.times),
    OpName("over", Op.over),
    OpName("/", Op.over),
    OpName("rest", Op.rest),
    OpName("above", Op.above),
    OpName(">", Op.above),
    OpName("below", Op.below),
    OpName("<", Op.below),
    OpName("equals", Op.equals),
    OpName("and", Op.and),
    OpName("or", Op.or),
];

struct Signal {
    uint code;
}

struct Reading {
    Signal signal;
    int value;
}

enum OperandKind : ubyte {
    number,
    signal,
}

struct Operand {
    OperandKind kind;
    int number;
    Signal signal;
}

enum LineState : ubyte {
    empty,
    wrong,
    works,
}

struct Line {
    LineState state;
    Signal target;
    Operand left;
    Op op;
    Operand right;
}

struct Readings {
    Array!Reading items;

    int valueOf(Signal signal) const {
        uint index = 0;
        while (index < items.length && items.ptr[index].signal != signal) {
            index += 1;
        }
        if (index < items.length) {
            return items.ptr[index].value;
        } else {
            return 0;
        }
    }

    void add(Signal signal, int value) {
        set(signal, cast(int) clamped(cast(long) valueOf(signal) + value, cast(long) -MOST_SIGNAL_VALUE, cast(long) MOST_SIGNAL_VALUE));
    }

    void set(Signal signal, int value) {
        uint index = 0;
        while (index < items.length && items.ptr[index].signal != signal) {
            index += 1;
        }
        if (index < items.length) {
            items.ptr[index].value = value;
        } else {
            items.append(Reading(signal, value));
        }
    }

    void addAll(ref const Readings other) {
        foreach (reading; other.items.slice()) {
            add(reading.signal, reading.value);
        }
    }

    void release() {
        items.release();
    }
}

Signal signalOfItem(Item item) {
    return Signal(FIRST_ITEM_SIGNAL + item.id);
}

const(char)[] signalName(ref const Game game, Signal signal, char[] buffer) {
    if (signal.code < FIRST_ITEM_SIGNAL) {
        buffer[0] = cast(char)('a' + signal.code - 1);
        return buffer[0 .. 1];
    } else {
        return game.itemName(Item(cast(ushort)(signal.code - FIRST_ITEM_SIGNAL)), buffer);
    }
}

bool endsInName(const(char)[] name, const(char)[] wanted) {
    size_t start = 0;
    while (start < name.length && name[start] != ':') {
        start += 1;
    }
    return start < name.length && name[start + 1 .. $] == wanted;
}

Maybe!Item itemCalled(ref const Items items, const(char)[] word) {
    uint id = 1;
    while (id < items.itemCount() && !endsInName(items.contentNameOf(Item(cast(ushort) id)), word)) {
        id += 1;
    }
    if (id < items.itemCount()) {
        return Maybe!Item.of(Item(cast(ushort) id));
    } else {
        return Maybe!Item.init;
    }
}

Maybe!Signal signalCalled(ref const Items items, const(char)[] word) {
    if (word.length == 1 && word[0] >= 'a' && word[0] <= 'z') {
        return Maybe!Signal.of(Signal(word[0] - 'a' + 1));
    } else {
        Maybe!Item item = items.itemCalled(word);
        if (item.exists) {
            return Maybe!Signal.of(signalOfItem(item.value));
        } else {
            return Maybe!Signal.init;
        }
    }
}

Maybe!int numberCalled(const(char)[] word) {
    size_t at = 0;
    long value = 0;
    if (word.length > 1 && word[0] == '-') {
        at = 1;
    }
    size_t start = at;
    while (at < word.length && word[at] >= '0' && word[at] <= '9' && value <= MOST_SIGNAL_VALUE) {
        value = value * 10 + (word[at] - '0');
        at += 1;
    }
    if (at < word.length || at == start || value > MOST_SIGNAL_VALUE) {
        return Maybe!int.init;
    } else if (start > 0) {
        return Maybe!int.of(cast(int) -value);
    } else {
        return Maybe!int.of(cast(int) value);
    }
}

Maybe!Operand operandCalled(ref const Items items, const(char)[] word) {
    Maybe!int number = numberCalled(word);
    if (number.exists) {
        return Maybe!Operand.of(Operand(OperandKind.number, number.value));
    } else {
        Maybe!Signal signal = items.signalCalled(word);
        if (signal.exists) {
            return Maybe!Operand.of(Operand(OperandKind.signal, 0, signal.value));
        } else {
            return Maybe!Operand.init;
        }
    }
}

Maybe!Op opCalled(const(char)[] word) {
    size_t index = 0;
    while (index < OP_NAMES.length && OP_NAMES[index].word != word) {
        index += 1;
    }
    if (index < OP_NAMES.length) {
        return Maybe!Op.of(OP_NAMES[index].op);
    } else {
        return Maybe!Op.init;
    }
}

const(char)[] nextWord(const(char)[] text, ref size_t at) {
    while (at < text.length && text[at] == ' ') {
        at += 1;
    }
    size_t start = at;
    while (at < text.length && text[at] != ' ') {
        at += 1;
    }
    return text[start .. at];
}

Line expressionOf(ref const Items items, const(char)[] text, ref size_t at) {
    Line made;
    Maybe!Operand left = items.operandCalled(nextWord(text, at));
    const(char)[] between = nextWord(text, at);
    made.state = LineState.wrong;
    if (left.exists && between.length == 0) {
        made.left = left.value;
        made.state = LineState.works;
    } else if (left.exists) {
        Maybe!Op op = opCalled(between);
        Maybe!Operand right = items.operandCalled(nextWord(text, at));
        if (op.exists && right.exists && nextWord(text, at).length == 0) {
            made.left = left.value;
            made.op = op.value;
            made.right = right.value;
            made.state = LineState.works;
        }
    }
    return made;
}

Line conditionOf(ref const Items items, const(char)[] text) {
    size_t at = 0;
    if (nextWord(text, at).length == 0) {
        return Line.init;
    } else {
        at = 0;
        return items.expressionOf(text, at);
    }
}

Line assignmentOf(ref const Items items, const(char)[] text) {
    size_t at = 0;
    const(char)[] target = nextWord(text, at);
    if (target.length == 0) {
        return Line.init;
    } else {
        Maybe!Signal signal = items.signalCalled(target);
        const(char)[] joining = nextWord(text, at);
        Line made = items.expressionOf(text, at);
        if (!signal.exists || (joining != "is" && joining != "=")) {
            made.state = LineState.wrong;
        } else {
            made.target = signal.value;
        }
        return made;
    }
}

int valueOf(Operand operand, ref const Readings readings) {
    final switch (operand.kind) {
        case OperandKind.number:
            return operand.number;
        case OperandKind.signal:
            return readings.valueOf(operand.signal);
    }
}

long truthOf(bool holds) {
    if (holds) {
        return 1;
    } else {
        return 0;
    }
}

int resultOf(ref const Line line, ref const Readings readings) {
    long left = valueOf(line.left, readings);
    long right = valueOf(line.right, readings);
    long made = 0;
    final switch (line.op) {
        case Op.only:
            made = left;
            break;
        case Op.plus:
            made = left + right;
            break;
        case Op.minus:
            made = left - right;
            break;
        case Op.times:
            made = left * right;
            break;
        case Op.over:
            if (right != 0) {
                made = left / right;
            }
            break;
        case Op.rest:
            if (right != 0) {
                made = left % right;
            }
            break;
        case Op.above:
            made = truthOf(left > right);
            break;
        case Op.below:
            made = truthOf(left < right);
            break;
        case Op.equals:
            made = truthOf(left == right);
            break;
        case Op.and:
            made = truthOf(left != 0 && right != 0);
            break;
        case Op.or:
            made = truthOf(left != 0 || right != 0);
            break;
    }
    return cast(int) clamped(made, cast(long) -MOST_SIGNAL_VALUE, cast(long) MOST_SIGNAL_VALUE);
}
