module plugins.game.signallang;

import base.array : Array;
import base.maybe : Maybe;
import base.numbers : clamped;
import base.stdio : printed;
import plugins.crafting.items : Item, itemAt, itemCount;
import plugins.game.game : Game;
import plugins.game.names : NAME_CAPACITY, itemName;
import plugins.game.naming : LABEL_CAPACITY;

enum uint LETTERS = 26;
enum uint FIRST_ITEM_SIGNAL = LETTERS + 1;
enum int MOST_SIGNAL_VALUE = 1_000_000_000;
enum size_t MOST_STEPS = LABEL_CAPACITY;

enum Op : ubyte {
    number,
    signal,
    plus,
    minus,
    times,
    over,
    rest,
    above,
    atLeast,
    below,
    atMost,
    equals,
    differs,
    and,
    or,
    not,
    negate,
}

enum Level : ubyte {
    or,
    and,
    not,
    compare,
    sum,
    product,
    negate,
    value,
}

struct Sign {
    string text;
    Op op;
    Level level;
}

immutable Sign[14] SIGNS = [
    Sign(">=", Op.atLeast, Level.compare),
    Sign("<=", Op.atMost, Level.compare),
    Sign("!=", Op.differs, Level.compare),
    Sign(">", Op.above, Level.compare),
    Sign("<", Op.below, Level.compare),
    Sign("=", Op.equals, Level.compare),
    Sign("+", Op.plus, Level.sum),
    Sign("-", Op.minus, Level.sum),
    Sign("*", Op.times, Level.product),
    Sign("/", Op.over, Level.product),
    Sign("%", Op.rest, Level.product),
    Sign("and", Op.and, Level.and),
    Sign("or", Op.or, Level.or),
    Sign("not", Op.not, Level.not),
];

struct Signal {
    uint code;
}

struct Reading {
    Signal signal;
    int value;
}

struct Step {
    Op op;
    int value;
}

enum LineState : ubyte {
    empty,
    wrong,
    works,
}

enum Fault : ubyte {
    none,
    target,
    unknownItem,
    firstValue,
    value,
    operator,
    unclosed,
    symbol,
    tooLarge,
}

struct Line {
    LineState state;
    Fault fault;
    ubyte faultFrom;
    ubyte faultTo;
    Signal target;
    Array!Step steps;

    void release() {
        steps.release();
    }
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

    bool has(Signal signal) const {
        uint index = 0;
        while (index < items.length && items.ptr[index].signal != signal) {
            index += 1;
        }
        return index < items.length;
    }

    void add(Signal signal, int value) {
        set(signal, withinSignals(cast(long) valueOf(signal) + value));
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

int withinSignals(long value) {
    return cast(int) clamped(value, cast(long) -MOST_SIGNAL_VALUE, cast(long) MOST_SIGNAL_VALUE);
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

char lowered(char letter) {
    if (letter >= 'A' && letter <= 'Z') {
        return cast(char)(letter - 'A' + 'a');
    } else {
        return letter;
    }
}

bool isSameName(const(char)[] name, const(char)[] other) {
    size_t index = 0;
    while (index < name.length && index < other.length && lowered(name[index]) == lowered(other[index])) {
        index += 1;
    }
    return index == name.length && index == other.length;
}

bool isItemCalled(ref const Game game, Item item, const(char)[] name) {
    char[NAME_CAPACITY] buffer;
    return isSameName(game.itemName(item, buffer[]), name);
}

Maybe!Item itemCalled(ref const Game game, const(char)[] name) {
    uint index = 1;
    while (index < game.crafting.items.itemCount() && !isItemCalled(game, game.crafting.items.itemAt(index), name)) {
        index += 1;
    }
    if (index < game.crafting.items.itemCount()) {
        return Maybe!Item.of(game.crafting.items.itemAt(index));
    } else {
        return Maybe!Item.init;
    }
}

Maybe!Signal signalCalled(ref const Game game, const(char)[] name) {
    if (name.length == 1 && lowered(name[0]) >= 'a' && lowered(name[0]) <= 'z') {
        return Maybe!Signal.of(Signal(lowered(name[0]) - 'a' + 1));
    } else {
        Maybe!Item item = itemCalled(game, name);
        if (item.exists) {
            return Maybe!Signal.of(signalOfItem(item.value));
        } else {
            return Maybe!Signal.init;
        }
    }
}

enum TokenKind : ubyte {
    start,
    end,
    number,
    name,
    sign,
    opens,
    closes,
    unknown,
}

struct Token {
    TokenKind kind;
    size_t from;
    size_t to;
    Sign sign;
}

bool isDigit(char letter) {
    return letter >= '0' && letter <= '9';
}

bool isLetter(char letter) {
    return lowered(letter) >= 'a' && lowered(letter) <= 'z';
}

bool isInWord(char letter) {
    return isLetter(letter) || isDigit(letter) || letter == '\'';
}

size_t afterSpaces(const(char)[] text, size_t at) {
    while (at < text.length && text[at] == ' ') {
        at += 1;
    }
    return at;
}

size_t afterWord(const(char)[] text, size_t at) {
    while (at < text.length && isInWord(text[at])) {
        at += 1;
    }
    return at;
}

size_t afterDigits(const(char)[] text, size_t at) {
    while (at < text.length && isDigit(text[at])) {
        at += 1;
    }
    return at;
}

bool startsWith(const(char)[] text, const(char)[] start) {
    return text.length >= start.length && isSameName(text[0 .. start.length], start);
}

bool isSignAt(const(char)[] text, size_t at, ref const Sign sign) {
    if (isLetter(sign.text[0])) {
        return isSameName(text[at .. afterWord(text, at)], sign.text);
    } else {
        return startsWith(text[at .. $], sign.text);
    }
}

size_t signAt(const(char)[] text, size_t at) {
    size_t index = 0;
    while (index < SIGNS.length && !isSignAt(text, at, SIGNS[index])) {
        index += 1;
    }
    return index;
}

size_t afterName(const(char)[] text, size_t at) {
    size_t end = afterWord(text, at);
    size_t next = afterSpaces(text, end);
    while (next < text.length && isInWord(text[next]) && signAt(text, next) == SIGNS.length) {
        end = afterWord(text, next);
        next = afterSpaces(text, end);
    }
    return end;
}

Token tokenAt(const(char)[] text, size_t after) {
    size_t at = afterSpaces(text, after);
    if (at == text.length) {
        return Token(TokenKind.end, at, at);
    } else if (signAt(text, at) < SIGNS.length) {
        Sign sign = SIGNS[signAt(text, at)];
        return Token(TokenKind.sign, at, at + sign.text.length, sign);
    } else if (isDigit(text[at])) {
        return Token(TokenKind.number, at, afterDigits(text, at));
    } else if (isInWord(text[at])) {
        return Token(TokenKind.name, at, afterName(text, at));
    } else if (text[at] == '(') {
        return Token(TokenKind.opens, at, at + 1);
    } else if (text[at] == ')') {
        return Token(TokenKind.closes, at, at + 1);
    } else {
        return Token(TokenKind.unknown, at, at + 1);
    }
}

struct Parser {
    const(Game)* game;
    const(char)[] text;
    Token before;
    Token token;
    Line made;

    static Parser of(ref const Game game, const(char)[] text) {
        Parser parser;
        parser.game = &game;
        parser.text = text;
        parser.token = tokenAt(text, 0);
        return parser;
    }

    void next() {
        before = token;
        token = tokenAt(text, token.to);
    }

    bool isFine() const {
        return made.fault == Fault.none;
    }

    void fail(Fault fault, Token where) {
        if (isFine()) {
            made.fault = fault;
            made.faultFrom = cast(ubyte) where.from;
            made.faultTo = cast(ubyte) where.to;
        }
    }

    bool isBinaryAt(Level level) const {
        return token.kind == TokenKind.sign && token.sign.level == level && token.sign.op != Op.not;
    }

    void parse(Level level) {
        if (level == Level.value) {
            parseValue();
        } else if (level == Level.not && token.kind == TokenKind.sign && token.sign.op == Op.not) {
            next();
            parse(Level.not);
            made.steps.append(Step(Op.not));
        } else if (level == Level.negate && token.kind == TokenKind.sign && token.sign.op == Op.minus) {
            next();
            parse(Level.negate);
            made.steps.append(Step(Op.negate));
        } else {
            Level tighter = cast(Level)(level + 1);
            parse(tighter);
            while (isFine() && isBinaryAt(level)) {
                Op op = token.sign.op;
                next();
                parse(tighter);
                made.steps.append(Step(op));
            }
        }
    }

    void parseValue() {
        final switch (token.kind) {
            case TokenKind.number:
                parseNumber();
                break;
            case TokenKind.name:
                parseName();
                break;
            case TokenKind.opens:
                next();
                parse(Level.or);
                if (token.kind == TokenKind.closes) {
                    next();
                } else {
                    failAfterValue(Fault.unclosed);
                }
                break;
            case TokenKind.unknown:
                fail(Fault.symbol, token);
                break;
            case TokenKind.start:
            case TokenKind.end:
            case TokenKind.sign:
            case TokenKind.closes:
                if (before.kind == TokenKind.start) {
                    fail(Fault.firstValue, token);
                } else {
                    fail(Fault.value, before);
                }
                break;
        }
    }

    void failAfterValue(Fault atEnd) {
        if (token.kind == TokenKind.end) {
            fail(atEnd, token);
        } else if (token.kind == TokenKind.unknown || token.kind == TokenKind.closes) {
            fail(Fault.symbol, token);
        } else {
            fail(Fault.operator, token);
        }
    }

    void parseNumber() {
        long value = 0;
        foreach (digit; text[token.from .. token.to]) {
            if (value <= MOST_SIGNAL_VALUE) {
                value = value * 10 + (digit - '0');
            }
        }
        if (value > MOST_SIGNAL_VALUE) {
            fail(Fault.tooLarge, token);
        } else {
            made.steps.append(Step(Op.number, cast(int) value));
        }
        next();
    }

    void parseName() {
        Maybe!Signal signal = signalCalled(*game, text[token.from .. token.to]);
        if (signal.exists) {
            made.steps.append(Step(Op.signal, cast(int) signal.value.code));
        } else {
            fail(Fault.unknownItem, token);
        }
        next();
    }

    void parseWhole() {
        parse(Level.or);
        if (isFine() && token.kind != TokenKind.end) {
            failAfterValue(Fault.none);
        }
    }

    Line finished() {
        if (isFine()) {
            made.state = LineState.works;
        } else {
            made.state = LineState.wrong;
        }
        return made;
    }
}

bool isBlank(const(char)[] text) {
    return afterSpaces(text, 0) == text.length;
}

Line conditionOf(ref const Game game, const(char)[] text) {
    if (isBlank(text)) {
        return Line.init;
    } else {
        Parser parser = Parser.of(game, text);
        parser.parseWhole();
        return parser.finished();
    }
}

const(char)[] trimmed(const(char)[] text) {
    size_t from = afterSpaces(text, 0);
    size_t to = text.length;
    while (to > from && text[to - 1] == ' ') {
        to -= 1;
    }
    return text[from .. to];
}

size_t firstEqualsIn(const(char)[] text) {
    size_t at = 0;
    while (at < text.length && text[at] != '=') {
        at += 1;
    }
    return at;
}

Line ruleOf(ref const Game game, const(char)[] sent, const(char)[] worth) {
    if (isBlank(sent) && isBlank(worth)) {
        return Line.init;
    } else {
        Parser parser = Parser.of(game, worth);
        parser.parseWhole();
        Line made = parser.finished();
        Maybe!Signal signal = signalCalled(game, trimmed(sent));
        if (signal.exists) {
            made.target = signal.value;
        } else {
            made.state = LineState.wrong;
            made.fault = Fault.target;
            made.faultFrom = 0;
            made.faultTo = 0;
        }
        return made;
    }
}

Line itemLineOf(ref const Game game, const(char)[] text) {
    if (isBlank(text)) {
        return Line.init;
    } else {
        size_t from = afterSpaces(text, 0);
        size_t to = from + trimmed(text).length;
        Line made;
        Maybe!Item item = itemCalled(game, text[from .. to]);
        if (item.exists) {
            made.state = LineState.works;
            made.target = signalOfItem(item.value);
        } else {
            made.state = LineState.wrong;
            made.fault = Fault.unknownItem;
            made.faultFrom = cast(ubyte) from;
            made.faultTo = cast(ubyte) to;
        }
        return made;
    }
}

const(char)[] faultText(ref const Line line, const(char)[] text, char[] buffer) {
    const(char)[] word = text[line.faultFrom .. line.faultTo];
    final switch (line.fault) {
        case Fault.none:
            return null;
        case Fault.target:
            return "Choose what to send: a letter or the name of an item";
        case Fault.unknownItem:
            return printed(buffer, "Unknown item: %.*s", cast(int) word.length, word.ptr);
        case Fault.firstValue:
            return "Start with a value";
        case Fault.value:
            return printed(buffer, "Put a value after %.*s", cast(int) word.length, word.ptr);
        case Fault.operator:
            return printed(buffer, "Put an operator before %.*s", cast(int) word.length, word.ptr);
        case Fault.unclosed:
            return "Add a ) at the end";
        case Fault.symbol:
            return printed(buffer, "Remove %.*s", cast(int) word.length, word.ptr);
        case Fault.tooLarge:
            return printed(buffer, "This number is too large: %.*s", cast(int) word.length, word.ptr);
    }
}

long truthOf(bool holds) {
    if (holds) {
        return 1;
    } else {
        return 0;
    }
}

long quotientOf(long left, long right) {
    if (right == 0) {
        return 0;
    } else if (left % right != 0 && (left < 0) != (right < 0)) {
        return left / right - 1;
    } else {
        return left / right;
    }
}

long remainderOf(long left, long right) {
    if (right == 0) {
        return 0;
    } else {
        return left - quotientOf(left, right) * right;
    }
}

int resultOf(ref const Line line, ref const Readings readings) {
    long[MOST_STEPS + 1] values;
    size_t count = 0;
    foreach (step; line.steps.slice()) {
        final switch (step.op) {
            case Op.number:
                values[count] = step.value;
                count += 1;
                break;
            case Op.signal:
                values[count] = readings.valueOf(Signal(step.value));
                count += 1;
                break;
            case Op.not:
                values[count - 1] = truthOf(values[count - 1] == 0);
                break;
            case Op.negate:
                values[count - 1] = -values[count - 1];
                break;
            case Op.plus:
            case Op.minus:
            case Op.times:
            case Op.over:
            case Op.rest:
            case Op.above:
            case Op.atLeast:
            case Op.below:
            case Op.atMost:
            case Op.equals:
            case Op.differs:
            case Op.and:
            case Op.or:
                count -= 1;
                values[count - 1] = withinSignals(joined(step.op, values[count - 1], values[count]));
                break;
        }
    }
    return cast(int) values[0];
}

long joined(Op op, long left, long right) {
    final switch (op) {
        case Op.plus:
            return left + right;
        case Op.minus:
            return left - right;
        case Op.times:
            return left * right;
        case Op.over:
            return quotientOf(left, right);
        case Op.rest:
            return remainderOf(left, right);
        case Op.above:
            return truthOf(left > right);
        case Op.atLeast:
            return truthOf(left >= right);
        case Op.below:
            return truthOf(left < right);
        case Op.atMost:
            return truthOf(left <= right);
        case Op.equals:
            return truthOf(left == right);
        case Op.differs:
            return truthOf(left != right);
        case Op.and:
            return truthOf(left != 0 && right != 0);
        case Op.or:
            return truthOf(left != 0 || right != 0);
        case Op.number:
        case Op.signal:
        case Op.not:
        case Op.negate:
            return left;
    }
}
