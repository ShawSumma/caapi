module common.content.graph;

import core.stdc.stdlib : free, malloc;
import core.stdc.string : memcpy;
import base.array : Array;
import base.hashmap : FIBONACCI_MULTIPLIER, HashMap;
import base.maybe : Maybe, MaybeIndex;
import base.murmur : murmurHash3;
import base.stdio : printed;
import common.content.declarations : AFTER_KEY, BEFORE_KEY, Declarations, FieldDecl, ORDER_KEY, Ordering, ValueType, checkContent, fillDefaults;
import contract.content : ContentRef, Holder, Need;

enum size_t PROBLEM_CAPACITY = 256;
enum string ENGINE_OWNER = "engine";

enum Phase : ubyte {
    defining,
    frozen,
}

enum Standing : ubyte {
    kept,
    removed,
    lapsed,
}

enum ValueKind : ubyte {
    number,
    text,
}

struct Text {
    const(char)[] text;

    size_t toHash() const {
        return cast(size_t) murmurHash3(cast(const(ubyte)[]) text).first;
    }

    bool opEquals(ref const Text other) const {
        return text == other.text;
    }
}

immutable Holder[2] HOLDINGS = [Holder.node, Holder.edge];

struct NameKey {
    uint name;

    size_t toHash() const {
        return name;
    }
}

struct ContentNode {
    uint name;
    uint kind;
    uint owner;
    uint ordinal;
    Standing standing;
}

struct ContentEdge {
    uint kind;
    uint fromName;
    uint toName;
    uint from;
    uint to;
    uint owner;
    Standing standing;
    Need need;
}

struct Attribute {
    double number = 0;
    uint holder;
    uint key;
    uint text;
    Holder holding;
    ValueKind value;
}

struct HeldKey {
    uint holder;
    uint key;
    Holder holding;

    size_t toHash() const {
        return cast(size_t)((holder * 2UL + holding) * FIBONACCI_MULTIPLIER + key);
    }

    bool opEquals(ref const HeldKey other) const {
        return holder == other.holder && key == other.key && holding == other.holding;
    }
}

enum size_t INTERPOLATED_CAPACITY = 2048;
immutable string[13] NUMBER_WORDS = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"];

struct Constant {
    uint name;
    double value = 0;
}

struct Problem {
    const(char)[] message;
    uint owner;
}

struct Range {
    uint first;
    uint end;
}

MaybeIndex!uint targetOf(ref const ContentGraph graph, uint node, const(char)[] kind) {
    const(uint)[] edges = graph.edgesFrom(node);
    size_t index = 0;
    while (index < edges.length && !graph.isEdgeKind(edges[index], kind)) {
        index += 1;
    }
    if (index < edges.length) {
        return MaybeIndex!uint.of(graph.edges.ptr[edges[index]].to);
    } else {
        return MaybeIndex!uint.init;
    }
}

struct ContentGraph {
    Array!(const(char)[]) names;
    HashMap!(Text, uint) nameIndex;
    Array!ContentNode nodes;
    Array!ContentEdge edges;
    Array!Attribute attributes;
    HashMap!(HeldKey, uint) attributeIndex;
    Array!Problem problems;
    Declarations declarations;
    Array!Constant constants;
    HashMap!(NameKey, uint) nodeOfName;
    Array!uint fromOffsets;
    Array!uint fromEdges;
    Array!uint toOffsets;
    Array!uint toEdges;
    Array!uint lapsedOffsets;
    Array!uint lapsedEdges;
    Array!Range nodeAttributes;
    Array!Range edgeAttributes;
    Array!uint kindCounts;
    uint owner;
    Phase phase;

    uint intern(const(char)[] text) {
        uint* found = nameIndex.find(Text(text));
        if (found !is null) {
            return *found;
        } else {
            char* copy = cast(char*) malloc(text.length + 1);
            memcpy(copy, text.ptr, text.length);
            copy[text.length] = 0;
            const(char)[] kept = copy[0 .. text.length];
            uint index = cast(uint) names.length;
            names.append(kept);
            nameIndex.insert(Text(kept), index);
            return index;
        }
    }

    Maybe!uint interned(const(char)[] text) const {
        const(uint)* found = nameIndex.find(Text(text));
        if (found is null) {
            return Maybe!uint.init;
        } else {
            return Maybe!uint.of(*found);
        }
    }

    const(char)[] textOf(uint name) const {
        return names.ptr[name];
    }

    void ownedBy(const(char)[] mod) {
        owner = intern(mod);
    }

    void report(uint by, const(char)[] message) {
        char* copy = cast(char*) malloc(message.length + 1);
        memcpy(copy, message.ptr, message.length);
        copy[message.length] = 0;
        problems.append(Problem(copy[0 .. message.length], by));
    }

    MaybeIndex!uint nodeNamed(const(char)[] name) const {
        Maybe!uint text = interned(name);
        if (!text.exists) {
            return MaybeIndex!uint.init;
        } else {
            const(uint)* found = nodeOfName.find(NameKey(text.value));
            if (found is null) {
                return MaybeIndex!uint.init;
            } else {
                return MaybeIndex!uint.of(*found);
            }
        }
    }

    ContentRef defineNode(const(char)[] kind, const(char)[] name) {
        assert(phase == Phase.defining);
        uint kindName = intern(kind);
        uint nodeName = intern(name);
        uint* found = nodeOfName.find(NameKey(nodeName));
        if (found is null) {
            uint index = cast(uint) nodes.length;
            nodes.append(ContentNode(nodeName, kindName, owner, 0, Standing.kept));
            nodeOfName.insert(NameKey(nodeName), index);
            return ContentRef(index, Holder.node);
        } else {
            ContentNode* node = &nodes.ptr[*found];
            if (node.kind != kindName) {
                char[PROBLEM_CAPACITY] buffer;
                report(owner, printed(buffer[], "'%.*s' is defined as a %.*s and again as a %.*s", cast(int) name.length, name.ptr, cast(int) textOf(node.kind).length, textOf(node.kind).ptr, cast(int) kind.length, kind.ptr));
            }
            node.standing = Standing.kept;
            return ContentRef(*found, Holder.node);
        }
    }

    ContentRef defineEdge(const(char)[] kind, const(char)[] from, const(char)[] to, Need need) {
        assert(phase == Phase.defining);
        uint index = cast(uint) edges.length;
        edges.append(ContentEdge(intern(kind), intern(from), intern(to), 0, 0, owner, Standing.kept, need));
        return ContentRef(index, Holder.edge);
    }

    void removeNode(const(char)[] name) {
        assert(phase == Phase.defining);
        MaybeIndex!uint node = nodeNamed(name);
        if (node.exists) {
            nodes.ptr[node.value].standing = Standing.removed;
        }
    }

    void removeEdges(const(char)[] kind, const(char)[] from, const(char)[] to) {
        assert(phase == Phase.defining);
        Maybe!uint kindName = interned(kind);
        Maybe!uint fromName = interned(from);
        Maybe!uint toName = interned(to);
        if (kindName.exists && fromName.exists && toName.exists) {
            foreach (ref edge; edges.slice()) {
                if (edge.kind == kindName.value && edge.fromName == fromName.value && edge.toName == toName.value) {
                    edge.standing = Standing.removed;
                }
            }
        }
    }

    void setNumber(ContentRef target, const(char)[] key, double value) {
        Attribute* attribute = attributeFor(target, intern(key));
        attribute.number = value;
        attribute.value = ValueKind.number;
    }

    void setText(ContentRef target, const(char)[] key, const(char)[] value) {
        uint text = intern(value);
        Attribute* attribute = attributeFor(target, intern(key));
        attribute.text = text;
        attribute.value = ValueKind.text;
    }

    void keepConstant(const(char)[] name, double value) {
        constants.append(Constant(intern(name), value));
    }

    Maybe!double constantNamed(const(char)[] name) const {
        size_t index = 0;
        while (index < constants.length && textOf(constants.ptr[index].name) != name) {
            index += 1;
        }
        if (index < constants.length) {
            return Maybe!double.of(constants.ptr[index].value);
        } else {
            return Maybe!double.init;
        }
    }

    const(Attribute)* findAttribute(ContentRef target, uint key) const {
        const(uint)* found = attributeIndex.find(HeldKey(target.index, key, target.holding));
        if (found !is null) {
            return &attributes.ptr[*found];
        } else {
            return null;
        }
    }

    void addAttribute(Attribute made) {
        attributeIndex.insert(HeldKey(made.holder, made.key, made.holding), cast(uint) attributes.length);
        attributes.append(made);
    }

    void orderKinds() {
        Array!(MaybeIndex!uint) after;
        Array!(MaybeIndex!uint) before;
        after.resize(nodes.length);
        before.resize(nodes.length);
        after.slice()[] = MaybeIndex!uint.init;
        before.slice()[] = MaybeIndex!uint.init;
        foreach (ref edge; edges.slice()) {
            if (edge.standing == Standing.kept && textOf(edge.kind) == AFTER_KEY && !after.ptr[edge.from].exists) {
                after.ptr[edge.from] = MaybeIndex!uint.of(edge.to);
            } else if (edge.standing == Standing.kept && textOf(edge.kind) == BEFORE_KEY && !before.ptr[edge.from].exists) {
                before.ptr[edge.from] = MaybeIndex!uint.of(edge.to);
            }
        }
        foreach (ref kind; declarations.kinds.slice()) {
            if (kind.ordering == Ordering.ordered) {
                orderKind(kind.name, after.slice(), before.slice());
            }
        }
        after.release();
        before.release();
    }

    MaybeIndex!uint keptEdgeFrom(uint node, const(char)[] key) const {
        size_t index = 0;
        while (index < edges.length && !(edges.ptr[index].standing == Standing.kept && edges.ptr[index].from == node && textOf(edges.ptr[index].kind) == key)) {
            index += 1;
        }
        if (index < edges.length) {
            return MaybeIndex!uint.of(cast(uint) index);
        } else {
            return MaybeIndex!uint.init;
        }
    }

    void orderKind(uint kind, const(MaybeIndex!uint)[] afters, const(MaybeIndex!uint)[] befores) {
        Array!uint placed;
        foreach (node; 0 .. cast(uint) nodes.length) {
            if (nodes.ptr[node].standing == Standing.kept && nodes.ptr[node].kind == kind && !afters[node].exists && !befores[node].exists) {
                placed.append(node);
            }
        }
        foreach (node; 0 .. cast(uint) nodes.length) {
            MaybeIndex!uint after = afters[node];
            MaybeIndex!uint before = befores[node];
            if (nodes.ptr[node].standing == Standing.kept && nodes.ptr[node].kind == kind && (after.exists || before.exists)) {
                size_t at = placed.length;
                foreach (index, other; placed.slice()) {
                    if (after == MaybeIndex!uint.of(other)) {
                        at = index + 1;
                    } else if (before == MaybeIndex!uint.of(other)) {
                        at = index;
                    }
                }
                placed.append(node);
                foreach_reverse (later; at + 1 .. placed.length) {
                    placed.ptr[later] = placed.ptr[later - 1];
                }
                placed.ptr[at] = node;
            }
        }
        foreach (index, node; placed.slice()) {
            setNumber(ContentRef(node, Holder.node), ORDER_KEY, index);
        }
        placed.release();
    }

    void interpolate() {
        foreach (index; 0 .. attributes.length) {
            if (attributes.ptr[index].value == ValueKind.text) {
                attributes.ptr[index].text = interpolated(attributes.ptr[index]);
            }
        }
    }

    uint ownerOf(ref const Attribute attribute) const {
        final switch (attribute.holding) {
            case Holder.node:
                return nodes.ptr[attribute.holder].owner;
            case Holder.edge:
                return edges.ptr[attribute.holder].owner;
        }
    }

    uint interpolated(ref const Attribute attribute) {
        char[INTERPOLATED_CAPACITY] made;
        const(char)[] text = textOf(attribute.text);
        size_t length = 0;
        size_t at = 0;
        while (at < text.length && length < made.length) {
            size_t close = at;
            size_t named = text.length;
            if (text[at] == '{') {
                while (close < text.length && text[close] != '}') {
                    if (text[close] == ':') {
                        named = close;
                    }
                    close += 1;
                }
            }
            if (named < text.length && close < text.length) {
                length += printedValue(text[at + 1 .. close], ownerOf(attribute), made[length .. $]);
                at = close + 1;
            } else {
                made[length] = text[at];
                length += 1;
                at += 1;
            }
        }
        return intern(made[0 .. length]);
    }

    size_t printedValue(const(char)[] path, uint asking, char[] into) {
        size_t end = 0;
        while (end < path.length && path[end] != '.') {
            end += 1;
        }
        MaybeIndex!uint node = nodeNamed(path[0 .. end]);
        Maybe!double found;
        if (node.exists && end < path.length) {
            found = valueAlong(node.value, path[end + 1 .. $]);
        }
        if (!found.exists) {
            char[PROBLEM_CAPACITY] buffer;
            report(asking, printed(buffer[], "a text names '%.*s', which is no number", cast(int) path.length, path.ptr));
            return 0;
        } else if (found.value >= 0 && found.value < NUMBER_WORDS.length && found.value == cast(uint) found.value) {
            string word = NUMBER_WORDS[cast(uint) found.value];
            return printed(into, "%.*s", cast(int) word.length, word.ptr).length;
        } else {
            return printed(into, "%g", found.value).length;
        }
    }

    Maybe!double valueAlong(uint node, const(char)[] path) {
        size_t end = 0;
        while (end < path.length && path[end] != '.') {
            end += 1;
        }
        const(Attribute)* held;
        if (end == path.length) {
            held = findAttribute(ContentRef(node, Holder.node), intern(path));
        } else {
            MaybeIndex!uint edge = keptEdgeFrom(node, path[0 .. end]);
            if (edge.exists) {
                held = findAttribute(ContentRef(edge.value, Holder.edge), intern(path[end + 1 .. $]));
            }
        }
        if (held is null || held.value != ValueKind.number) {
            return Maybe!double.init;
        } else {
            return Maybe!double.of(held.number);
        }
    }

    Attribute* attributeFor(ContentRef target, uint key) {
        assert(phase == Phase.defining);
        const(uint)* found = attributeIndex.find(HeldKey(target.index, key, target.holding));
        if (found !is null) {
            return &attributes.ptr[*found];
        } else {
            Attribute made;
            made.holder = target.index;
            made.holding = target.holding;
            made.key = key;
            addAttribute(made);
            return &attributes.ptr[attributes.length - 1];
        }
    }

    void freeze() {
        assert(phase == Phase.defining);
        resolveEdges();
        orderKinds();
        checkContent(this);
        fillDefaults(this);
        interpolate();
        numberKinds();
        index();
        attributeIndex.release();
        phase = Phase.frozen;
    }

    void resolveEdges() {
        char[PROBLEM_CAPACITY] buffer;
        foreach (ref edge; edges.slice()) {
            uint* from = nodeOfName.find(NameKey(edge.fromName));
            uint* to = nodeOfName.find(NameKey(edge.toName));
            if (edge.standing == Standing.kept && from is null) {
                report(edge.owner, printed(buffer[], "a %.*s edge runs from '%.*s', which nothing defines", cast(int) textOf(edge.kind).length, textOf(edge.kind).ptr, cast(int) textOf(edge.fromName).length, textOf(edge.fromName).ptr));
                edge.standing = Standing.removed;
            } else if (edge.standing == Standing.kept && to is null && edge.need == Need.optional) {
                edge.from = *from;
                edge.standing = Standing.lapsed;
            } else if (edge.standing == Standing.kept && to is null) {
                report(edge.owner, printed(buffer[], "a %.*s edge names '%.*s', which nothing defines", cast(int) textOf(edge.kind).length, textOf(edge.kind).ptr, cast(int) textOf(edge.toName).length, textOf(edge.toName).ptr));
                edge.standing = Standing.removed;
            } else if (edge.standing == Standing.kept) {
                edge.from = *from;
                edge.to = *to;
            }
        }
    }

    void index() {
        indexEdges();
        indexAttributes();
    }

    const(uint)[] outgoing(uint node) const return {
        return fromEdges.slice()[fromOffsets.ptr[node] .. fromOffsets.ptr[node + 1]];
    }

    const(Attribute)[] attributesOf(ContentRef target) const return {
        Range range = rangesOf(target.holding).ptr[target.index];
        return attributes.slice()[range.first .. range.end];
    }

    const(Attribute)* attributeIn(ContentRef target, uint key) const {
        const(Attribute)[] held = attributesOf(target);
        size_t index = 0;
        while (index < held.length && held[index].key != key) {
            index += 1;
        }
        if (index < held.length) {
            return &held[index];
        } else {
            return null;
        }
    }

    void fillDefault(ContentRef target, ref const FieldDecl field) {
        Attribute made;
        made.holder = target.index;
        made.holding = target.holding;
        made.key = field.key;
        if (field.type == ValueType.number || field.type == ValueType.integer) {
            made.number = field.fallbackNumber;
            made.value = ValueKind.number;
        } else {
            made.text = field.fallbackText;
            made.value = ValueKind.text;
        }
        addAttribute(made);
    }

    void numberKinds() {
        kindCounts.resize(names.length);
        foreach (ref count; kindCounts.slice()) {
            count = 0;
        }
        foreach (ref node; nodes.slice()) {
            if (node.standing == Standing.kept) {
                node.ordinal = kindCounts.ptr[node.kind];
                kindCounts.ptr[node.kind] += 1;
            }
        }
    }

    void indexEdges() {
        fromOffsets.resize(nodes.length + 1);
        toOffsets.resize(nodes.length + 1);
        foreach (index; 0 .. nodes.length + 1) {
            fromOffsets.ptr[index] = 0;
            toOffsets.ptr[index] = 0;
        }
        foreach (ref edge; edges.slice()) {
            if (edge.standing == Standing.kept) {
                fromOffsets.ptr[edge.from + 1] += 1;
                toOffsets.ptr[edge.to + 1] += 1;
            }
        }
        foreach (index; 1 .. nodes.length + 1) {
            fromOffsets.ptr[index] += fromOffsets.ptr[index - 1];
            toOffsets.ptr[index] += toOffsets.ptr[index - 1];
        }
        fromEdges.resize(fromOffsets.ptr[nodes.length]);
        toEdges.resize(toOffsets.ptr[nodes.length]);
        Array!uint fromFill;
        Array!uint toFill;
        fromFill.appendAll(fromOffsets.slice()[0 .. nodes.length]);
        toFill.appendAll(toOffsets.slice()[0 .. nodes.length]);
        foreach (index, ref edge; edges.slice()) {
            if (edge.standing == Standing.kept) {
                fromEdges.ptr[fromFill.ptr[edge.from]] = cast(uint) index;
                fromFill.ptr[edge.from] += 1;
                toEdges.ptr[toFill.ptr[edge.to]] = cast(uint) index;
                toFill.ptr[edge.to] += 1;
            }
        }
        fromFill.release();
        toFill.release();
        indexLapsed();
    }

    void indexLapsed() {
        lapsedOffsets.resize(nodes.length + 1);
        lapsedOffsets.slice()[] = 0;
        foreach (ref edge; edges.slice()) {
            if (edge.standing == Standing.lapsed) {
                lapsedOffsets.ptr[edge.from + 1] += 1;
            }
        }
        foreach (index; 1 .. nodes.length + 1) {
            lapsedOffsets.ptr[index] += lapsedOffsets.ptr[index - 1];
        }
        lapsedEdges.resize(lapsedOffsets.ptr[nodes.length]);
        Array!uint fill;
        fill.appendAll(lapsedOffsets.slice()[0 .. nodes.length]);
        foreach (index, ref edge; edges.slice()) {
            if (edge.standing == Standing.lapsed) {
                lapsedEdges.ptr[fill.ptr[edge.from]] = cast(uint) index;
                fill.ptr[edge.from] += 1;
            }
        }
        fill.release();
    }

    const(uint)[] lapsedFrom(uint node) const return {
        return lapsedEdges.slice()[lapsedOffsets.ptr[node] .. lapsedOffsets.ptr[node + 1]];
    }

    void indexAttributes() {
        nodeAttributes.resize(nodes.length);
        edgeAttributes.resize(edges.length);
        foreach (ref range; nodeAttributes.slice()) {
            range = Range(0, 0);
        }
        foreach (ref range; edgeAttributes.slice()) {
            range = Range(0, 0);
        }
        foreach (ref attribute; attributes.slice()) {
            rangesOf(attribute.holding).ptr[attribute.holder].end += 1;
        }
        uint start = 0;
        foreach (holding; HOLDINGS) {
            foreach (ref range; rangesOf(holding).slice()) {
                uint count = range.end;
                range = Range(start, start);
                start += count;
            }
        }
        Array!Attribute sorted;
        sorted.resize(attributes.length);
        foreach (ref attribute; attributes.slice()) {
            Range* range = &rangesOf(attribute.holding).ptr[attribute.holder];
            sorted.ptr[range.end] = attribute;
            range.end += 1;
        }
        attributes.release();
        attributes = sorted;
        attributeIndex.clear();
        foreach (index, ref attribute; attributes.slice()) {
            attributeIndex.insert(HeldKey(attribute.holder, attribute.key, attribute.holding), cast(uint) index);
        }
    }

    inout(Array!Range)* rangesOf(Holder holding) inout return {
        final switch (holding) {
            case Holder.node:
                return &nodeAttributes;
            case Holder.edge:
                return &edgeAttributes;
        }
    }

    uint countOf(const(char)[] kind) const {
        Maybe!uint name = interned(kind);
        if (!name.exists || name.value >= kindCounts.length) {
            return 0;
        } else {
            return kindCounts.ptr[name.value];
        }
    }

    bool isKind(uint node, const(char)[] kind) const {
        return nodes.ptr[node].standing == Standing.kept && textOf(nodes.ptr[node].kind) == kind;
    }

    const(char)[] nameOf(uint node) const {
        return textOf(nodes.ptr[node].name);
    }

    uint ordinalOf(uint node) const {
        return nodes.ptr[node].ordinal;
    }

    const(uint)[] edgesFrom(uint node) const return {
        assert(phase == Phase.frozen);
        return outgoing(node);
    }

    const(uint)[] edgesTo(uint node) const return {
        assert(phase == Phase.frozen);
        return toEdges.slice()[toOffsets.ptr[node] .. toOffsets.ptr[node + 1]];
    }

    bool isEdgeKind(uint edge, const(char)[] kind) const {
        return textOf(edges.ptr[edge].kind) == kind;
    }

    const(Attribute)* attributeOf(ContentRef target, const(char)[] key) const {
        assert(phase == Phase.frozen);
        Maybe!uint name = interned(key);
        if (!name.exists) {
            return null;
        } else {
            return attributeIn(target, name.value);
        }
    }

    Maybe!double numberOf(ContentRef target, const(char)[] key) const {
        const(Attribute)* attribute = attributeOf(target, key);
        if (attribute is null || attribute.value != ValueKind.number) {
            return Maybe!double.init;
        } else {
            return Maybe!double.of(attribute.number);
        }
    }

    double number(ContentRef target, const(char)[] key) const {
        return numberOf(target, key).value;
    }

    double numberOr(ContentRef target, const(char)[] key, double fallback) const {
        Maybe!double found = numberOf(target, key);
        if (found.exists) {
            return found.value;
        } else {
            return fallback;
        }
    }

    const(char)[] textAt(ContentRef target, const(char)[] key) const {
        const(Attribute)* attribute = attributeOf(target, key);
        if (attribute is null || attribute.value != ValueKind.text) {
            return null;
        } else {
            return textOf(attribute.text);
        }
    }

    void release() {
        foreach (text; names.slice()) {
            free(cast(void*) text.ptr);
        }
        foreach (ref problem; problems.slice()) {
            free(cast(void*) problem.message.ptr);
        }
        names.release();
        nameIndex.release();
        nodes.release();
        edges.release();
        attributes.release();
        attributeIndex.release();
        problems.release();
        declarations.release();
        constants.release();
        nodeOfName.release();
        fromOffsets.release();
        fromEdges.release();
        toOffsets.release();
        toEdges.release();
        lapsedOffsets.release();
        lapsedEdges.release();
        nodeAttributes.release();
        edgeAttributes.release();
        kindCounts.release();
    }
}
