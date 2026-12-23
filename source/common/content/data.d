module common.content.data;

import core.stdc.string : memcpy;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import base.stdio : printed;
import common.content.declarations : RANGE_ABOVE, RANGE_BELOW, ValueType;
import common.content.graph : Attribute, ContentGraph, PROBLEM_CAPACITY, Standing, ValueKind;
import common.content.lexer : Lexing, TOKEN_CAPACITY, Token;
import contract.content : ContentRef, Holder, Need;

enum size_t NAME_CAPACITY = 128;
enum string BLANK_CELL = "_";
enum string MEMBER = "member";
enum string COLOR_KEY = "color";
enum size_t COLOR_PARTS = 3;
enum size_t HEX_DIGITS_PER_PART = 2;
enum uint HEX_BASE = 16;
enum double COLOR_FULL = 255;
enum char OWNER_END = ':';
immutable string[COLOR_PARTS] COLOR_PART_KEYS = ["red", "green", "blue"];

struct Spelled(size_t capacity) {
    char[capacity] text;
    size_t length;

    const(char)[] slice() const return {
        return text[0 .. length];
    }

    void append(const(char)[] added) {
        size_t fitting = lowerOf(added.length, capacity - length);
        memcpy(text.ptr + length, added.ptr, fitting);
        length += fitting;
    }
}

alias Name = Spelled!NAME_CAPACITY;

struct Mark {
    size_t at;
    uint line;
}

struct Template {
    uint name;
    Mark body;
}

enum ColumnKind : ubyte {
    value,
    edge,
}

struct Column {
    Name key;
    ColumnKind kind;
}

enum Filling : ubyte {
    defining,
    extending,
}

enum Change : ubyte {
    set,
    add,
    replace,
}

struct DataParser {
    mixin Lexing;
    ContentGraph* graph;
    Array!Template templates;
    Filling filling;

    Name word() {
        Name made;
        if (token != Token.word) {
            fail("a name is expected here");
        } else if (length > NAME_CAPACITY) {
            fail("a name is too long");
        } else {
            memcpy(made.text.ptr, spelling.ptr, length);
            made.length = length;
            advance();
        }
        return made;
    }

    Name instance() {
        Name made = word();
        size_t index = 0;
        while (index < made.length && made.text[index] != OWNER_END) {
            index += 1;
        }
        if (index < made.length) {
            return made;
        } else {
            Name full;
            const(char)[] owner = graph.textOf(graph.owner);
            full.append(owner);
            full.append(":");
            full.append(made.slice());
            return full;
        }
    }

    void file() {
        advance();
        while (isGoing() && token != Token.end) {
            if (isWord("remove")) {
                advance();
                Name name = instance();
                if (isGoing()) {
                    graph.removeNode(name.slice());
                }
            } else if (isWord("unlink")) {
                advance();
                Name from = instance();
                Name kind = word();
                expect("->");
                Name to = instance();
                if (isGoing()) {
                    graph.removeEdges(kind.slice(), from.slice(), to.slice());
                }
            } else if (isWord("let")) {
                advance();
                constant();
            } else if (isWord("template")) {
                advance();
                Name name = instance();
                keepTemplate(name);
            } else if (isWord("table")) {
                advance();
                table();
            } else if (isWord("extend")) {
                advance();
                extend();
            } else {
                define();
            }
        }
        templates.release();
    }

    void constant() {
        Name name = instance();
        expect("=");
        if (isGoing() && token != Token.number) {
            fail("a constant is a number");
        } else if (isGoing()) {
            graph.keepConstant(name.slice(), number());
        }
    }

    void define() {
        Name kind = word();
        Name name = instance();
        if (isGoing()) {
            ContentRef node = fresh(kind, name);
            filling = Filling.defining;
            if (isWord("like")) {
                advance();
                Name like = instance();
                fillFrom(like, node, name);
            }
            body(node, name);
        }
    }

    ContentRef fresh(ref const Name kind, ref const Name name) {
        MaybeIndex!uint found = graph.nodeNamed(name.slice());
        if (found.exists && graph.nodes.ptr[found.value].standing == Standing.kept) {
            report("'%.*s' is already defined; extend it to change it", name.slice());
        }
        return graph.defineNode(kind.slice(), name.slice());
    }

    void extend() {
        Name kind = word();
        filling = Filling.extending;
        if (isWord("in")) {
            advance();
            Name group = instance();
            if (isGoing()) {
                extendMembers(kind, group);
            }
        } else if (isSymbol("[")) {
            advance();
            Array!Name names;
            while (isGoing() && token == Token.word) {
                names.append(instance());
            }
            expect("]");
            Mark start = mark();
            foreach (ref name; names.slice()) {
                if (isGoing()) {
                    rewind(start);
                    extendOne(kind, name);
                }
            }
            names.release();
        } else {
            Name name = instance();
            if (isGoing()) {
                extendOne(kind, name);
            }
        }
    }

    void extendOne(ref const Name kind, ref const Name name) {
        MaybeIndex!uint found = graph.nodeNamed(name.slice());
        if (found.exists) {
            body(graph.defineNode(kind.slice(), name.slice()), name);
        } else {
            report("extends '%.*s', which nothing before it defines", name.slice());
            skipBody();
        }
    }

    void extendMembers(ref const Name kind, ref const Name group) {
        uint extended = 0;
        Mark start = mark();
        Array!uint members;
        foreach (ref edge; graph.edges.slice()) {
            if (edge.standing == Standing.kept && graph.textOf(edge.fromName) == group.slice() && graph.textOf(edge.kind) == MEMBER) {
                members.append(edge.toName);
            }
        }
        foreach (member; members.slice()) {
            MaybeIndex!uint found = graph.nodeNamed(graph.textOf(member));
            if (isGoing() && found.exists && graph.textOf(graph.nodes.ptr[found.value].kind) == kind.slice()) {
                Name name;
                name.append(graph.textOf(member));
                rewind(start);
                body(ContentRef(found.value, Holder.node), name);
                extended += 1;
            }
        }
        members.release();
        if (extended == 0) {
            report("extends the members of '%.*s', which has none of that kind before it", group.slice());
            skipBody();
        }
    }

    Mark mark() const {
        return Mark(at, line);
    }

    void rewind(Mark to) {
        at = to.at;
        line = to.line;
        token = Token.symbol;
        spelling[0] = '{';
        length = 1;
    }

    void keepTemplate(ref const Name name) {
        if (isGoing()) {
            templates.append(Template(graph.intern(name.slice()), mark()));
            skipBody();
        }
    }

    void fillFrom(ref const Name like, ContentRef node, ref const Name name) {
        size_t index = 0;
        while (isGoing() && index < templates.length && graph.textOf(templates.ptr[index].name) != like.slice()) {
            index += 1;
        }
        if (isGoing() && index < templates.length) {
            if (!isSymbol("{")) {
                fail("a body is expected here");
            } else {
                Mark here = mark();
                rewind(templates.ptr[index].body);
                body(node, name);
                rewind(here);
            }
        } else if (isGoing()) {
            report("is like '%.*s', and no template before it in the file has that name", like.slice());
        }
    }

    void skipBody() {
        uint depth = 0;
        if (!isSymbol("{")) {
            fail("a body is expected here");
        } else {
            depth = 1;
            advance();
        }
        while (isGoing() && depth > 0) {
            if (token == Token.end) {
                fail("a body is never closed");
            } else if (isSymbol("{")) {
                depth += 1;
            } else if (isSymbol("}")) {
                depth -= 1;
            }
            advance();
        }
    }

    void body(ContentRef node, ref const Name name) {
        expect("{");
        while (isGoing() && token != Token.end && !isSymbol("}")) {
            entry(node, name);
        }
        expect("}");
    }

    void table() {
        Name kind = word();
        Array!Column columns;
        filling = Filling.defining;
        expect("[");
        while (isGoing() && token == Token.word) {
            Column column;
            column.key = word();
            if (isSymbol("->")) {
                column.kind = ColumnKind.edge;
                advance();
            } else {
                expect(":");
            }
            columns.append(column);
        }
        expect("]");
        expect("{");
        while (isGoing() && token != Token.end && !isSymbol("}")) {
            row(kind, columns.slice());
        }
        expect("}");
        columns.release();
    }

    void row(ref const Name kind, const(Column)[] columns) {
        Name name = instance();
        if (isGoing()) {
            ContentRef node = fresh(kind, name);
            expect("[");
            foreach (ref column; columns) {
                if (isWord(BLANK_CELL)) {
                    advance();
                } else if (isGoing()) {
                    final switch (column.kind) {
                        case ColumnKind.value:
                            value(node, column.key.slice());
                            break;
                        case ColumnKind.edge:
                            targets(node, name, column.key, Need.required);
                            break;
                    }
                }
            }
            expect("]");
        }
    }

    void report(const(char)* format, const(char)[] subject) {
        char[PROBLEM_CAPACITY] buffer;
        graph.report(graph.owner, printed(buffer[], format, cast(int) subject.length, subject.ptr));
    }

    uint kindOf(ContentRef node) const {
        return graph.nodes.ptr[node.index].kind;
    }

    MaybeIndex!uint fieldFor(ContentRef target, const(char)[] key) {
        if (target.holding == Holder.node) {
            return graph.declarations.fieldOf(Holder.node, kindOf(target), graph.intern(key));
        } else {
            return MaybeIndex!uint.init;
        }
    }

    bool isEdgeKey(ContentRef node, ref const Name key) {
        return graph.declarations.edgeOf(kindOf(node), graph.intern(key.slice())).exists;
    }

    void entry(ContentRef node, ref const Name from) {
        Name key = word();
        if (isGoing() && isSymbol(":")) {
            advance();
            refuseSecond(node, key);
            value(node, key.slice());
            if (isSymbol("{")) {
                body(node, from);
            }
        } else if (isGoing() && (isSymbol("->") || isSymbol("?->"))) {
            Need need = Need.required;
            if (isSymbol("?->")) {
                need = Need.optional;
            }
            advance();
            refuseMore(from, key);
            targets(node, from, key, need);
        } else if (isGoing() && isSymbol("+")) {
            advance();
            expect("=");
            change(node, from, key, Change.add);
        } else if (isGoing() && isSymbol("=")) {
            advance();
            change(node, from, key, Change.replace);
        } else if (isGoing()) {
            graph.setNumber(node, key.slice(), 1);
        }
    }

    void refuseSecond(ContentRef node, ref const Name key) {
        if (filling == Filling.extending && graph.findAttribute(node, graph.intern(key.slice())) !is null) {
            report("sets '%.*s' again; say = to replace it or += to add to it", key.slice());
        }
    }

    void refuseMore(ref const Name from, ref const Name key) {
        size_t index = 0;
        while (index < graph.edges.length && !isEdge(index, from, key)) {
            index += 1;
        }
        if (filling == Filling.extending && index < graph.edges.length) {
            report("links '%.*s' again; say += to add to it or = to replace it", key.slice());
        }
    }

    bool isEdge(size_t index, ref const Name from, ref const Name key) const {
        return graph.edges.ptr[index].standing == Standing.kept && graph.textOf(graph.edges.ptr[index].fromName) == from.slice() && graph.textOf(graph.edges.ptr[index].kind) == key.slice();
    }

    void change(ContentRef node, ref const Name from, ref const Name key, Change changed) {
        if (isEdgeKey(node, key)) {
            if (changed == Change.replace) {
                foreach (index; 0 .. graph.edges.length) {
                    if (isEdge(index, from, key)) {
                        graph.edges.ptr[index].standing = Standing.removed;
                    }
                }
            }
            targets(node, from, key, Need.required);
        } else if (changed == Change.add) {
            addValue(node, key);
        } else {
            value(node, key.slice());
        }
    }

    void addValue(ContentRef node, ref const Name key) {
        Value made;
        value(made);
        const(Attribute)* held = graph.findAttribute(node, graph.intern(key.slice()));
        if (isGoing() && held !is null && held.value == made.kind) {
            final switch (made.kind) {
                case ValueKind.number:
                    made.number += held.number;
                    break;
                case ValueKind.text:
                    Spelled!TOKEN_CAPACITY whole;
                    whole.append(graph.textOf(held.text));
                    whole.append(made.text.slice());
                    made.text = whole;
                    break;
            }
            (*graph).setValue(node, key.slice(), made);
        } else if (isGoing()) {
            report("adds to '%.*s', which holds nothing of that type", key.slice());
        }
    }

    void targets(ContentRef node, ref const Name from, ref const Name key, Need need) {
        Array!ContentRef made;
        if (isSymbol("[")) {
            advance();
            while (isGoing() && token != Token.end && !isSymbol("]")) {
                target(node, from, key, need, made);
            }
            expect("]");
            if (isGoing() && isSymbol("{")) {
                edgeBody(made.slice());
            }
        } else {
            target(node, from, key, need, made);
        }
        made.release();
    }

    void target(ContentRef node, ref const Name from, ref const Name key, Need need, ref Array!ContentRef made) {
        if (isSymbol("{")) {
            Name name = anonymous(from, key);
            MaybeIndex!uint kind = targetKind(node, key);
            if (!kind.exists) {
                fail("an instance is written in place where its edge is not declared");
            } else {
                ContentRef inner = graph.defineNode(graph.textOf(kind.value), name.slice());
                made.append(graph.defineEdge(key.slice(), from.slice(), name.slice(), need));
                body(inner, name);
            }
        } else {
            Name name = instance();
            if (isGoing()) {
                made.append(graph.defineEdge(key.slice(), from.slice(), name.slice(), need));
                if (isSymbol("{")) {
                    edgeBody(made.slice()[$ - 1 .. $]);
                }
            }
        }
    }

    void edgeBody(const(ContentRef)[] edges) {
        advance();
        while (isGoing() && token != Token.end && !isSymbol("}")) {
            Value made;
            made.key = word();
            if (isSymbol(":")) {
                advance();
                value(made);
            } else {
                made.number = 1;
            }
            if (isGoing()) {
                foreach (edge; edges) {
                    made.apply(*graph, edge);
                }
            }
        }
        expect("}");
    }

    Name anonymous(ref const Name from, ref const Name key) {
        char[NAME_CAPACITY] buffer;
        Name made;
        made.append(from.slice());
        made.append(printed(buffer[], ".%.*s.%zu", cast(int) key.length, key.text.ptr, graph.nodes.length));
        return made;
    }

    MaybeIndex!uint targetKind(ContentRef node, ref const Name key) {
        MaybeIndex!uint decl = graph.declarations.edgeOf(kindOf(node), graph.intern(key.slice()));
        if (decl.exists) {
            return MaybeIndex!uint.of(graph.declarations.pool.ptr[graph.declarations.edges.ptr[decl.value].firstTarget]);
        } else {
            return MaybeIndex!uint.init;
        }
    }

    void value(ref Value made) {
        if (token == Token.number) {
            made.number = number();
            made.kind = ValueKind.number;
        } else if (isSymbol("$")) {
            advance();
            Name name = instance();
            Maybe!double found = graph.constantNamed(name.slice());
            made.kind = ValueKind.number;
            if (found.exists) {
                made.number = found.value;
            } else if (isGoing()) {
                report("uses the constant '%.*s', which nothing before it lets", name.slice());
            }
        } else if (token == Token.text || token == Token.word) {
            made.kind = ValueKind.text;
            words(made);
        } else {
            fail("a value is a number, a string, a word, a color, a range or a list of words");
        }
    }

    void words(ref Value made) {
        bool joining = token == Token.word;
        made.text.append(current());
        advance();
        while (isGoing() && joining && isSymbol("+")) {
            advance();
            made.text.append("+");
            made.text.append(current());
            advance();
        }
    }

    void wordList(ref Value made) {
        advance();
        made.kind = ValueKind.text;
        while (isGoing() && token == Token.word) {
            if (made.text.length > 0) {
                made.text.append(" ");
            }
            words(made);
        }
        expect("]");
    }

    void value(ContentRef target, const(char)[] key) {
        MaybeIndex!uint field = fieldFor(target, key);
        if (token == Token.color) {
            color(target, key);
        } else if (isRange(target, key)) {
            range(target, key);
        } else {
            Value made;
            if (field.exists && graph.declarations.fields.ptr[field.value].type == ValueType.choice && token == Token.text) {
                report("quotes the choice '%.*s'; a choice is written bare", current());
            }
            if (isSymbol("[")) {
                wordList(made);
            } else {
                value(made);
            }
            if (isGoing()) {
                (*graph).setValue(target, key, made);
            }
        }
    }

    bool isRange(ContentRef target, const(char)[] key) {
        char[NAME_CAPACITY] buffer;
        return fieldFor(target, printed(buffer[], "%.*s%s", cast(int) key.length, key.ptr, RANGE_ABOVE.ptr)).exists || fieldFor(target, printed(buffer[], "%.*s%s", cast(int) key.length, key.ptr, RANGE_BELOW.ptr)).exists;
    }

    void range(ContentRef target, const(char)[] key) {
        char[NAME_CAPACITY] buffer;
        if (token == Token.number) {
            graph.setNumber(target, printed(buffer[], "%.*s%s", cast(int) key.length, key.ptr, RANGE_ABOVE.ptr), number());
        }
        bool closed = at < text.length && (isDigit(text[at]) || text[at] == '-');
        expect("..");
        if (isGoing() && closed) {
            graph.setNumber(target, printed(buffer[], "%.*s%s", cast(int) key.length, key.ptr, RANGE_BELOW.ptr), number());
        }
    }

    void color(ContentRef target, const(char)[] key) {
        foreach (part, partKey; COLOR_PART_KEYS) {
            char[2 * NAME_CAPACITY] buffer;
            double level = 0;
            foreach (digit; spelling[part * HEX_DIGITS_PER_PART .. (part + 1) * HEX_DIGITS_PER_PART]) {
                level = level * HEX_BASE + hexDigit(digit);
            }
            const(char)[] made = partKey;
            if (key != COLOR_KEY) {
                made = printed(buffer[], "%.*s-%.*s", cast(int) key.length, key.ptr, cast(int) partKey.length, partKey.ptr);
            }
            MaybeIndex!uint field = fieldFor(target, made);
            if (field.exists && graph.declarations.fields.ptr[field.value].high == 1) {
                level /= COLOR_FULL;
            }
            graph.setNumber(target, made, level);
        }
        advance();
    }
}

uint hexDigit(char digit) {
    if (digit >= 'a') {
        return digit - 'a' + 10;
    } else {
        return digit - '0';
    }
}

struct Value {
    Name key;
    Spelled!TOKEN_CAPACITY text;
    double number = 0;
    ValueKind kind;

    void apply(ref ContentGraph graph, ContentRef target) const {
        graph.setValue(target, key.slice(), this);
    }
}

void setValue(ref ContentGraph graph, ContentRef target, const(char)[] key, ref const Value made) {
    final switch (made.kind) {
        case ValueKind.number:
            graph.setNumber(target, key, made.number);
            break;
        case ValueKind.text:
            graph.setText(target, key, made.text.slice());
            break;
    }
}

void loadData(ref ContentGraph graph, const(char)[] text, const(char)[] source) {
    DataParser parser;
    parser.text = text;
    parser.graph = &graph;
    parser.file();
    if (!parser.isGoing()) {
        char[PROBLEM_CAPACITY] buffer;
        graph.report(graph.owner, printed(buffer[], "%.*s, line %u: %.*s", cast(int) source.length, source.ptr, parser.failedLine, cast(int) parser.failure.length, parser.failure.ptr));
    }
}
