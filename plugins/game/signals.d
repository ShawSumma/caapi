module plugins.game.signals;

import base.array : Array;
import base.flags : Bits;
import base.hashmap : HashMap;
import base.maybe : Maybe, MaybeIndex;
import base.names : enumNamed;
import base.numbers : clamped;
import base.stdio : printed;
import base.units : Time;
import client.world : Placement;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND, MaterialSet, has, including, isEmpty, joined, materialOfNode, meetingMarks, without;
import geometry.cube : DIRECTIONS;
import plugins.api.api : Material;
import plugins.api.content : ContentRef, Holder;
import plugins.crafting.inventory : Stack;
import plugins.crafting.items : Item, contentNameOf, itemCount, itemOf, placedBlock;
import plugins.game.around : BlockSpot, coordsOfBlock, spotOf;
import plugins.game.game : Game, Held, Label, NameOwner, UiAction, UiKind;
import plugins.game.hud : Box, CYAN, Column, DIM, Hud, LINE_CAPACITY, NAME_CAPACITY, Panel, WHITE, itemName, materialName;
import plugins.game.pipes : parcelAt;
import plugins.game.save : Reader, Remap, Section, Writer;
import plugins.game.screens : actOn, buttonRow, choiceRows, isNaming, titled, typedName;
import plugins.game.storage : chestAt, isContainer;
import plugins.game.turning : targetedBy;

enum string SIGNALS_SECTION = "game:signals";
enum string SETTINGS_SECTION = "game:signal-settings";
enum Time SIGNAL_TICK = Time(1.0f / 60);
enum uint PROGRAM_LINES = 6;
enum uint SIDES = 6;
enum uint LETTERS = 26;
enum uint FIRST_ITEM_SIGNAL = LETTERS + 1;
enum uint TICKS_BETWEEN_RETRIES = 30;
enum uint MOST_TICKS_AT_ONCE = 8;
enum uint MOST_SIGNAL_BLOCKS = 1 << 16;
enum int MOST_SIGNAL_VALUE = 1_000_000_000;

enum SignalPart : ubyte {
    none,
    conductor,
    intake,
    outlet,
    logic,
    lever,
    tally,
    reactor,
    conveyor,
    display,
    spool,
    container,
    pipe,
}

enum Reads : ubyte {
    nothing,
    contents,
    passing,
}

immutable string[Reads.max + 1] READS_TITLES = [
    Reads.nothing: "nothing",
    Reads.contents: "what it holds",
    Reads.passing: "each item as it passes",
];

enum uint TAKES_LINE = 0;
enum uint GIVES_LINE = 1;

enum Playing : ubyte {
    loops,
    starts,
    runs,
}

immutable string[Playing.max + 1] PLAYING_TITLES = [
    Playing.loops: "always loops",
    Playing.starts: "signal starts a loop",
    Playing.runs: "only while signaled",
];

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

struct SignalBlock {
    BlockSpot at;
    Label[PROGRAM_LINES] text;
    Line[PROGRAM_LINES] lines;
    Maybe!BlockSpot[SIDES] beside;
    MaybeIndex!uint[SIDES] joins;
    MaybeIndex!uint network;
    Material shown;
    SignalPart part;
    Playing playing;
    Presence presence;
    Wakefulness wakefulness;
    Reads reads;
    MaterialSet unheard;
    MaterialSet unsent;
    Readings output;
    Readings passed;

    void release() {
        output.release();
        passed.release();
    }
}

enum Presence : ubyte {
    missing,
    loaded,
}

enum Wakefulness : ubyte {
    asleep,
    awake,
}

struct SignalWork {
    Array!SignalBlock blocks;
    HashMap!(BlockSpot, uint) blockAt;
    Array!Readings networks;
    Time unspent;
    uint sinceWired;
    uint unknownSides;
    bool wired;

    void release() {
        clear();
        blocks.release();
        blockAt.release();
        networks.release();
    }

    void clear() {
        foreach (ref block; blocks.slice()) {
            block.release();
        }
        foreach (ref network; networks.slice()) {
            network.release();
        }
        blocks.clear();
        blockAt.clear();
        networks.clear();
        wired = false;
    }
}

__gshared Array!SignalPart partOfMaterial;
__gshared Array!Material signaledInto;
__gshared Array!Material restingOf;
__gshared Array!Material wires;
__gshared uint signalScreen;
enum uint MINUS_DIGIT = 10;
enum uint MOST_DIGITS = 9;
__gshared Material[MINUS_DIGIT + 1] digitBlocks;

void buildSignals(ref ContentGraph graph) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            Maybe!SignalPart part = enumNamed!SignalPart(graph.textAt(ContentRef(node, Holder.node), "signal"));
            if (part.exists) {
                partOfMaterial.append(part.value);
                if (part.value == SignalPart.conductor) {
                    wires.append(graph.materialOfNode(node));
                } else if (part.value != SignalPart.none && part.value != SignalPart.logic) {
                    meetingMarks = meetingMarks.including(graph.materialOfNode(node));
                }
            } else {
                partOfMaterial.append(SignalPart.none);
            }
            double shows = graph.number(ContentRef(node, Holder.node), "shows");
            if (shows >= 0) {
                digitBlocks[cast(uint) shows] = graph.materialOfNode(node);
            }
            signaledInto.append(targetedBy(graph, node, "signaled"));
            restingOf.append(targetedBy(graph, node, "unsignaled"));
        }
    }
}

SignalPart partOf(Material material) {
    return partOfMaterial.ptr[material.id];
}

bool isSignalBlock(Material material) {
    return partOf(material) != SignalPart.none;
}

bool opensSignals(Material material) {
    return isSignalBlock(material) && partOf(material) != SignalPart.lever && partOf(material) != SignalPart.container;
}

bool isLaidInLines(Material material) {
    return partOf(material) == SignalPart.conductor || partOf(material) == SignalPart.pipe;
}

bool isKeptWhenSet(Material material) {
    return isSignalBlock(material) && partOf(material) != SignalPart.container && partOf(material) != SignalPart.pipe;
}

Material restingForm(Material material) {
    if (restingOf.ptr[material.id] != Material.none) {
        return restingOf.ptr[material.id];
    } else {
        return material;
    }
}

bool conducts(SignalPart part) {
    final switch (part) {
        case SignalPart.conductor:
        case SignalPart.lever:
        case SignalPart.tally:
            return true;
        case SignalPart.none:
        case SignalPart.intake:
        case SignalPart.outlet:
        case SignalPart.logic:
        case SignalPart.reactor:
        case SignalPart.conveyor:
        case SignalPart.display:
        case SignalPart.spool:
        case SignalPart.container:
        case SignalPart.pipe:
            return false;
    }
}

Signal signalOfItem(Item item) {
    return Signal(FIRST_ITEM_SIGNAL + item.id);
}

const(char)[] signalName(Signal signal, char[] buffer) {
    if (signal.code < FIRST_ITEM_SIGNAL) {
        buffer[0] = cast(char)('a' + signal.code - 1);
        return buffer[0 .. 1];
    } else {
        return itemName(Item(cast(ushort)(signal.code - FIRST_ITEM_SIGNAL)), buffer);
    }
}

bool endsInName(const(char)[] name, const(char)[] wanted) {
    size_t start = 0;
    while (start < name.length && name[start] != ':') {
        start += 1;
    }
    return start < name.length && name[start + 1 .. $] == wanted;
}

Maybe!Item itemCalled(const(char)[] word) {
    uint id = 1;
    while (id < itemCount() && !endsInName(contentNameOf(Item(cast(ushort) id)), word)) {
        id += 1;
    }
    if (id < itemCount()) {
        return Maybe!Item.of(Item(cast(ushort) id));
    } else {
        return Maybe!Item.init;
    }
}

Maybe!Signal signalCalled(const(char)[] word) {
    if (word.length == 1 && word[0] >= 'a' && word[0] <= 'z') {
        return Maybe!Signal.of(Signal(word[0] - 'a' + 1));
    } else {
        Maybe!Item item = itemCalled(word);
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

Maybe!Operand operandCalled(const(char)[] word) {
    Maybe!int number = numberCalled(word);
    if (number.exists) {
        return Maybe!Operand.of(Operand(OperandKind.number, number.value));
    } else {
        Maybe!Signal signal = signalCalled(word);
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

Line expressionOf(const(char)[] text, ref size_t at) {
    Line made;
    Maybe!Operand left = operandCalled(nextWord(text, at));
    const(char)[] between = nextWord(text, at);
    made.state = LineState.wrong;
    if (left.exists && between.length == 0) {
        made.left = left.value;
        made.state = LineState.works;
    } else if (left.exists) {
        Maybe!Op op = opCalled(between);
        Maybe!Operand right = operandCalled(nextWord(text, at));
        if (op.exists && right.exists && nextWord(text, at).length == 0) {
            made.left = left.value;
            made.op = op.value;
            made.right = right.value;
            made.state = LineState.works;
        }
    }
    return made;
}

Line conditionOf(const(char)[] text) {
    size_t at = 0;
    if (nextWord(text, at).length == 0) {
        return Line.init;
    } else {
        at = 0;
        return expressionOf(text, at);
    }
}

Line assignmentOf(const(char)[] text) {
    size_t at = 0;
    const(char)[] target = nextWord(text, at);
    if (target.length == 0) {
        return Line.init;
    } else {
        Maybe!Signal signal = signalCalled(target);
        const(char)[] joining = nextWord(text, at);
        Line made = expressionOf(text, at);
        if (!signal.exists || (joining != "is" && joining != "=")) {
            made.state = LineState.wrong;
        } else {
            made.target = signal.value;
        }
        return made;
    }
}

void readLines(ref SignalBlock block) {
    foreach (index; 0 .. PROGRAM_LINES) {
        if (block.part == SignalPart.logic) {
            block.lines[index] = assignmentOf(block.text[index].slice());
        } else {
            block.lines[index] = conditionOf(block.text[index].slice());
        }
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

void keepSignalBlock(ref Game game, BlockSpot at, Material placed) {
    if (isSignalBlock(placed) && game.signals.blockAt.find(at) is null && game.signals.blocks.length < MOST_SIGNAL_BLOCKS) {
        SignalBlock made;
        made.at = at;
        made.part = partOf(placed);
        game.signals.blockAt.insert(at, cast(uint) game.signals.blocks.length);
        game.signals.blocks.append(made);
    }
    game.signals.wired = false;
}

void dropSignalBlock(ref Game game, uint index) {
    SignalWork* work = &game.signals;
    uint last = cast(uint) work.blocks.length - 1;
    work.blocks.ptr[index].release();
    work.blockAt.remove(work.blocks.ptr[index].at);
    if (index != last) {
        work.blocks.ptr[index] = work.blocks.ptr[last];
        *work.blockAt.find(work.blocks.ptr[index].at) = index;
    }
    work.blocks.length -= 1;
    work.wired = false;
}

void forgetSignalBlock(ref Game game, BlockSpot at) {
    const(uint)* found = game.signals.blockAt.find(at);
    if (found !is null) {
        dropSignalBlock(game, *found);
    }
    game.signals.wired = false;
}

void checkParts(ref Game game) {
    uint index = 0;
    while (index < game.signals.blocks.length) {
        SignalBlock* block = &game.signals.blocks.ptr[index];
        Maybe!Material shown = game.materialAt(block.at.chunk, block.at.cell);
        if (shown.exists && !isSignalBlock(shown.value)) {
            dropSignalBlock(game, index);
        } else {
            Presence presence = Presence.missing;
            if (shown.exists) {
                presence = Presence.loaded;
            }
            if (presence != block.presence) {
                block.presence = presence;
                game.signals.wired = false;
            }
            if (shown.exists && restingForm(shown.value) != block.shown) {
                block.shown = restingForm(shown.value);
                block.part = partOf(shown.value);
                readLines(*block);
                game.signals.wired = false;
            }
            index += 1;
        }
    }
}

void findBeside(ref Game game, ref SignalBlock block) {
    foreach (side, direction; DIRECTIONS) {
        if (block.presence == Presence.loaded) {
            Maybe!Held beside = game.heldBeside(Placement(block.at.chunk, coordsOfBlock(game, block.at)), direction);
            if (beside.exists) {
                block.beside[side] = Maybe!BlockSpot.of(spotOf(game, beside.value.at));
            } else if (!block.beside[side].exists) {
                game.signals.unknownSides += 1;
            }
        }
        block.joins[side] = MaybeIndex!uint.init;
        if (block.beside[side].exists) {
            const(uint)* joined = game.signals.blockAt.find(block.beside[side].value);
            if (joined !is null) {
                block.joins[side] = MaybeIndex!uint.of(*joined);
            }
        }
    }
}

bool isSameWire(ref const SignalBlock block, ref const SignalBlock other) {
    return block.part == SignalPart.conductor && other.part == SignalPart.conductor && block.shown == other.shown;
}

void gatherNetwork(ref SignalWork work, uint start, ref Array!uint reached) {
    uint network = cast(uint) work.networks.length;
    work.networks.append(Readings.init);
    reached.clear();
    reached.append(start);
    work.blocks.ptr[start].network = MaybeIndex!uint.of(network);
    size_t next = 0;
    while (next < reached.length) {
        SignalBlock* block = &work.blocks.ptr[reached.ptr[next]];
        foreach (join; block.joins) {
            if (join.exists && isSameWire(*block, work.blocks.ptr[join.value]) && !work.blocks.ptr[join.value].network.exists) {
                work.blocks.ptr[join.value].network = MaybeIndex!uint.of(network);
                reached.append(join.value);
            }
        }
        next += 1;
    }
}

void wakeMachine(ref SignalWork work, uint start, ref Array!uint reached, ref Bits seen) {
    Wakefulness wakefulness = Wakefulness.awake;
    reached.clear();
    reached.append(start);
    seen.set(start);
    size_t next = 0;
    while (next < reached.length) {
        SignalBlock* block = &work.blocks.ptr[reached.ptr[next]];
        if (block.presence == Presence.missing) {
            wakefulness = Wakefulness.asleep;
        }
        foreach (join; block.joins) {
            if (join.exists && !seen.has(join.value)) {
                seen.set(join.value);
                reached.append(join.value);
            }
        }
        next += 1;
    }
    foreach (index; reached.slice()) {
        work.blocks.ptr[index].wakefulness = wakefulness;
    }
}

void wire(ref Game game) {
    SignalWork* work = &game.signals;
    Array!Readings before = work.networks;
    work.networks = Array!Readings.init;
    Array!(MaybeIndex!uint) kept;
    work.unknownSides = 0;
    foreach (ref block; work.blocks.slice()) {
        kept.append(block.network);
        block.network = MaybeIndex!uint.init;
        findBeside(game, block);
    }
    Array!uint reached;
    Bits seen;
    seen.cover(work.blocks.length);
    foreach (start; 0 .. cast(uint) work.blocks.length) {
        if (conducts(work.blocks.ptr[start].part) && !work.blocks.ptr[start].network.exists) {
            gatherNetwork(*work, start, reached);
            if (kept.ptr[start].exists && kept.ptr[start].value < before.length) {
                work.networks.ptr[work.blocks.ptr[start].network.value].addAll(before.ptr[kept.ptr[start].value]);
            }
        }
        if (!seen.has(start)) {
            wakeMachine(*work, start, reached, seen);
        }
    }
    foreach (ref network; before.slice()) {
        network.release();
    }
    before.release();
    kept.release();
    seen.release();
    reached.release();
    work.wired = true;
    work.sinceWired = 0;
}

struct Touching {
    uint[SIDES] networks;
    uint count;

    void add(uint network) {
        uint index = 0;
        while (index < count && networks[index] != network) {
            index += 1;
        }
        if (index == count) {
            networks[count] = network;
            count += 1;
        }
    }

    const(uint)[] slice() const return {
        return networks[0 .. count];
    }
}

bool isNetworkRead(SignalPart reader) {
    final switch (reader) {
        case SignalPart.none:
        case SignalPart.conductor:
        case SignalPart.lever:
        case SignalPart.tally:
        case SignalPart.logic:
        case SignalPart.outlet:
            return false;
        case SignalPart.intake:
        case SignalPart.reactor:
        case SignalPart.conveyor:
        case SignalPart.display:
        case SignalPart.spool:
        case SignalPart.container:
        case SignalPart.pipe:
            return true;
    }
}

bool isOutputRead(SignalPart reader, SignalPart beside) {
    final switch (reader) {
        case SignalPart.none:
        case SignalPart.conductor:
        case SignalPart.lever:
        case SignalPart.tally:
        case SignalPart.intake:
            return false;
        case SignalPart.outlet:
            return beside == SignalPart.intake || beside == SignalPart.logic;
        case SignalPart.logic:
        case SignalPart.reactor:
        case SignalPart.conveyor:
        case SignalPart.display:
        case SignalPart.spool:
        case SignalPart.container:
        case SignalPart.pipe:
            return beside == SignalPart.intake;
    }
}

Touching networksRead(ref const Game game, ref const SignalBlock block) {
    Touching touching;
    foreach (join; block.joins) {
        if (join.exists && game.signals.wired && isNetworkRead(block.part)) {
            const(SignalBlock)* beside = &game.signals.blocks.ptr[join.value];
            if (beside.network.exists && !block.unheard.has(beside.shown)) {
                touching.add(beside.network.value);
            }
        }
    }
    return touching;
}

Touching wiresTouched(ref const Game game, ref const SignalBlock block) {
    Touching touching;
    foreach (join; block.joins) {
        if (join.exists) {
            const(SignalBlock)* beside = &game.signals.blocks.ptr[join.value];
            if (beside.part == SignalPart.conductor && beside.network.exists && !block.unsent.has(beside.shown)) {
                touching.add(beside.network.value);
            }
        }
    }
    return touching;
}

bool hasSignal(ref const Game game, ref const SignalBlock block) {
    uint sources = networksRead(game, block).count;
    foreach (join; block.joins) {
        if (join.exists && game.signals.wired && isOutputRead(block.part, game.signals.blocks.ptr[join.value].part)) {
            sources += 1;
        }
    }
    return sources > 0;
}

Readings gatheredFor(ref const Game game, ref const SignalBlock block) {
    Readings made;
    foreach (network; networksRead(game, block).slice()) {
        made.addAll(game.signals.networks.ptr[network]);
    }
    foreach (join; block.joins) {
        if (join.exists && game.signals.wired && isOutputRead(block.part, game.signals.blocks.ptr[join.value].part)) {
            made.addAll(game.signals.blocks.ptr[join.value].output);
        }
    }
    return made;
}

Readings readingsFor(ref const Game game, ref const SignalBlock block) {
    if (block.part == SignalPart.intake || block.part == SignalPart.outlet) {
        Readings made;
        made.addAll(block.output);
        return made;
    } else if (block.network.exists) {
        Readings made;
        made.addAll(game.signals.networks.ptr[block.network.value]);
        return made;
    } else {
        return gatheredFor(game, block);
    }
}

void takeIn(ref Game game, ref SignalBlock block) {
    Readings known = gatheredFor(game, block);
    Maybe!Signal only = signalCalled(block.text[0].slice());
    block.output.items.clear();
    if (block.text[0].length == 0) {
        block.output.addAll(known);
    } else if (only.exists && known.valueOf(only.value) != 0) {
        block.output.set(only.value, known.valueOf(only.value));
    }
    known.release();
}

void giveOut(ref Game game, ref SignalBlock block) {
    Readings known = gatheredFor(game, block);
    block.output.items.clear();
    if (block.lines[0].state == LineState.empty || (block.lines[0].state == LineState.works && resultOf(block.lines[0], known) != 0)) {
        block.output.addAll(known);
    }
    known.release();
}

void countChest(ref Game game, ref SignalBlock block, BlockSpot at) {
    MaybeIndex!uint chest = chestAt(game, at);
    if (chest.exists) {
        foreach (ref stack; game.chests.ptr[chest.value].held.slots) {
            if (!stack.isEmpty) {
                block.output.add(signalOfItem(stack.item), stack.count);
            }
        }
    }
}

void countChests(ref Game game, ref SignalBlock block) {
    foreach (beside; block.beside) {
        if (beside.exists) {
            countChest(game, block, beside.value);
        }
    }
}

void countHeld(ref Game game, ref SignalBlock block) {
    countChest(game, block, block.at);
    MaybeIndex!uint parcel = parcelAt(game, block.at);
    if (parcel.exists) {
        block.output.add(signalOfItem(game.pipes.parcels.ptr[parcel.value].stack.item), game.pipes.parcels.ptr[parcel.value].stack.count);
    }
}

void readOut(ref Game game, ref SignalBlock block) {
    block.output.items.clear();
    final switch (block.reads) {
        case Reads.nothing:
            break;
        case Reads.contents:
            countHeld(game, block);
            break;
        case Reads.passing:
            block.output.addAll(block.passed);
            break;
    }
    block.passed.items.clear();
    send(game, block);
}

void notePassing(ref Game game, BlockSpot at, ref const Stack stack) {
    const(uint)* found = game.signals.blockAt.find(at);
    if (found !is null) {
        game.signals.blocks.ptr[*found].passed.add(signalOfItem(stack.item), stack.count);
    }
}

bool allows(ref const Game game, BlockSpot at, uint line) {
    const(uint)* found = game.signals.blockAt.find(at);
    if (found is null) {
        return true;
    } else {
        const(SignalBlock)* block = &game.signals.blocks.ptr[*found];
        return block.lines[line].state == LineState.empty || !hasSignal(game, *block) || holds(game, *block, line);
    }
}

void emit(ref Game game, ref SignalBlock block) {
    final switch (block.part) {
        case SignalPart.none:
        case SignalPart.conductor:
        case SignalPart.intake:
        case SignalPart.logic:
        case SignalPart.reactor:
        case SignalPart.display:
        case SignalPart.spool:
            break;
        case SignalPart.conveyor:
        case SignalPart.container:
        case SignalPart.pipe:
            readOut(game, block);
            break;
        case SignalPart.outlet:
            send(game, block);
            break;
        case SignalPart.lever:
            Maybe!Material shown = game.materialAt(block.at.chunk, block.at.cell);
            block.output.items.clear();
            if (shown.exists && restingOf.ptr[shown.value.id] != Material.none) {
                block.output.set(Signal(1), 1);
            }
            game.signals.networks.ptr[block.network.value].addAll(block.output);
            send(game, block);
            break;
        case SignalPart.tally:
            block.output.items.clear();
            countChests(game, block);
            game.signals.networks.ptr[block.network.value].addAll(block.output);
            send(game, block);
            break;
    }
}

void send(ref Game game, ref const SignalBlock block) {
    foreach (network; wiresTouched(game, block).slice()) {
        game.signals.networks.ptr[network].addAll(block.output);
    }
}

void think(ref Game game, ref SignalBlock block) {
    Readings known = readingsFor(game, block);
    block.output.items.clear();
    foreach (ref line; block.lines) {
        if (line.state == LineState.works) {
            int made = resultOf(line, known);
            known.set(line.target, made);
            block.output.set(line.target, made);
        }
    }
    known.release();
}

bool holds(ref const Game game, ref const SignalBlock block, uint line) {
    Readings known = readingsFor(game, block);
    bool made = false;
    final switch (block.lines[line].state) {
        case LineState.empty:
            foreach (reading; known.items.slice()) {
                made = made || reading.value > 0;
            }
            break;
        case LineState.wrong:
            break;
        case LineState.works:
            made = resultOf(block.lines[line], known) != 0;
            break;
    }
    known.release();
    return made;
}

Material wantedOf(ref const Game game, ref const SignalBlock block, Material shown) {
    bool on = holds(game, block, 0);
    if (on && signaledInto.ptr[shown.id] != Material.none) {
        return signaledInto.ptr[shown.id];
    } else if (!on) {
        return restingForm(shown);
    } else {
        return shown;
    }
}

void react(ref Game game, ref SignalBlock block) {
    Maybe!Material shown = game.materialAt(block.at.chunk, block.at.cell);
    if (shown.exists) {
        Material wanted = wantedOf(game, block, shown.value);
        Placement[1] spot;
        spot[0] = Placement(block.at.chunk, coordsOfBlock(game, block.at));
        if (wanted != shown.value && !(game.character.solid.has(wanted) && game.isBodyInAny(spot[]))) {
            game.world.setVoxel(block.at.chunk, spot[0].coords, wanted);
        }
    }
}

Maybe!int shownValue(ref const SignalBlock block, ref const Readings known) {
    final switch (block.lines[0].state) {
        case LineState.empty:
            if (known.items.length > 0) {
                return Maybe!int.of(known.items.ptr[0].value);
            } else {
                return Maybe!int.init;
            }
        case LineState.wrong:
            return Maybe!int.init;
        case LineState.works:
            return Maybe!int.of(resultOf(block.lines[0], known));
    }
}

Material digitOf(int value, uint place) {
    long left = value;
    if (left < 0) {
        left = -left;
    }
    uint passed = 0;
    while (passed < place && left > 0) {
        left /= 10;
        passed += 1;
    }
    if (left > 0 || place == 0) {
        return digitBlocks[cast(uint)(left % 10)];
    } else if (value < 0 && passed == place) {
        return digitBlocks[MINUS_DIGIT];
    } else {
        return Material.none;
    }
}

void show(ref Game game, ref SignalBlock block) {
    Maybe!Material shown = game.materialAt(block.at.chunk, block.at.cell);
    if (shown.exists) {
        Material wanted = restingForm(shown.value);
        if (hasSignal(game, block)) {
            Readings known = readingsFor(game, block);
            Maybe!int value = shownValue(block, known);
            uint place = 0;
            if (block.lines[1].state == LineState.works) {
                place = cast(uint) clamped(resultOf(block.lines[1], known), 0, MOST_DIGITS);
            }
            if (value.exists && digitOf(value.value, place) != Material.none) {
                wanted = digitOf(value.value, place);
            }
            known.release();
        }
        if (wanted != shown.value) {
            game.world.setVoxel(block.at.chunk, coordsOfBlock(game, block.at), wanted);
        }
    }
}

void tickSignals(ref Game game) {
    SignalWork* work = &game.signals;
    checkParts(game);
    work.sinceWired += 1;
    if (!work.wired || (work.unknownSides > 0 && work.sinceWired >= TICKS_BETWEEN_RETRIES)) {
        wire(game);
    }
    foreach (ref block; work.blocks.slice()) {
        if (block.wakefulness == Wakefulness.awake && block.network.exists) {
            work.networks.ptr[block.network.value].items.clear();
        }
    }
    eachAwake!emit(game);
    eachAwake!takeInPart(game);
    eachAwake!thinkPart(game);
    eachAwake!giveOutPart(game);
    eachAwake!showPart(game);
}

void eachAwake(alias work)(ref Game game) {
    foreach (ref block; game.signals.blocks.slice()) {
        if (block.wakefulness == Wakefulness.awake) {
            work(game, block);
        }
    }
}

void takeInPart(ref Game game, ref SignalBlock block) {
    if (block.part == SignalPart.intake) {
        takeIn(game, block);
    }
}

void thinkPart(ref Game game, ref SignalBlock block) {
    if (block.part == SignalPart.logic) {
        think(game, block);
    }
}

void giveOutPart(ref Game game, ref SignalBlock block) {
    if (block.part == SignalPart.outlet) {
        giveOut(game, block);
    }
}

void showPart(ref Game game, ref SignalBlock block) {
    if (block.part == SignalPart.reactor) {
        react(game, block);
    } else if (block.part == SignalPart.display) {
        show(game, block);
    }
}

void stepSignals(ref Game game, Time dt) {
    if (game.signals.blocks.length > 0) {
        game.signals.unspent = game.signals.unspent + dt;
        uint ticks = 0;
        while (game.signals.unspent >= SIGNAL_TICK && ticks < MOST_TICKS_AT_ONCE) {
            game.signals.unspent = game.signals.unspent - SIGNAL_TICK;
            tickSignals(game);
            ticks += 1;
        }
        if (ticks == MOST_TICKS_AT_ONCE) {
            game.signals.unspent = Time(0);
        }
    }
}

int signalAt(ref const Game game, BlockSpot at, Signal signal) {
    const(uint)* found = game.signals.blockAt.find(at);
    if (found is null) {
        return 0;
    } else {
        Readings known = readingsFor(game, game.signals.blocks.ptr[*found]);
        int value = known.valueOf(signal);
        known.release();
        return value;
    }
}

const(char)[] signalText(ref const Game game, BlockSpot at, char[] buffer) {
    const(uint)* found = game.signals.blockAt.find(at);
    size_t length = 0;
    if (found !is null) {
        Readings known = readingsFor(game, game.signals.blocks.ptr[*found]);
        foreach (reading; known.items.slice()) {
            char[NAME_CAPACITY] named;
            const(char)[] name = signalName(reading.signal, named[]);
            if (reading.value != 0 && length + name.length + NAME_CAPACITY < buffer.length) {
                length += printed(buffer[length .. $], "%.*s %d  ", cast(int) name.length, name.ptr, reading.value).length;
            }
        }
        known.release();
    }
    if (length == 0) {
        return printed(buffer, "no signal");
    } else {
        return buffer[0 .. length];
    }
}

void setLine(ref Game game, uint line) {
    const(uint)* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    if (found !is null) {
        game.startNaming(NameOwner.program, line, game.signals.blocks.ptr[*found].text[line]);
    }
}

void keepLine(ref Game game, uint line, Label text) {
    const(uint)* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    if (found !is null) {
        SignalBlock* block = &game.signals.blocks.ptr[*found];
        block.text[line] = text;
        readLines(*block);
    }
}

string askFor(SignalPart part, uint line) {
    if (part == SignalPart.logic) {
        return "line";
    } else if (part == SignalPart.intake) {
        return "only";
    } else if (part == SignalPart.container && line == TAKES_LINE) {
        return "takes items when";
    } else if (part == SignalPart.container) {
        return "gives items when";
    } else if (part == SignalPart.display && line == 0) {
        return "show";
    } else if (part == SignalPart.display) {
        return "digit";
    } else if (line == 0) {
        return "when";
    } else {
        return "only";
    }
}

uint linesOf(SignalPart part) {
    final switch (part) {
        case SignalPart.none:
        case SignalPart.conductor:
        case SignalPart.lever:
        case SignalPart.tally:
            return 0;
        case SignalPart.intake:
        case SignalPart.outlet:
            return 1;
        case SignalPart.logic:
            return PROGRAM_LINES;
        case SignalPart.reactor:
        case SignalPart.spool:
            return 1;
        case SignalPart.conveyor:
        case SignalPart.display:
        case SignalPart.container:
        case SignalPart.pipe:
            return 2;
    }
}

bool isNamedOnly(SignalPart part, uint line) {
    return (part == SignalPart.intake && line == 0) || ((part == SignalPart.conveyor || part == SignalPart.pipe) && line == 1);
}

uint readsOf(SignalPart part) {
    if (part == SignalPart.container) {
        return Reads.contents + 1;
    } else if (part == SignalPart.pipe || part == SignalPart.conveyor) {
        return Reads.max + 1;
    } else {
        return 0;
    }
}

bool isSender(SignalPart part) {
    return readsOf(part) > 0 || part == SignalPart.outlet || part == SignalPart.tally;
}

SignalBlock* shownBlock(ref Game game) {
    uint* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    if (found is null) {
        return null;
    } else {
        return &game.signals.blocks.ptr[*found];
    }
}

const(SignalBlock)* blockShown(ref const Game game) {
    const(uint)* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    if (found is null) {
        return null;
    } else {
        return &game.signals.blocks.ptr[*found];
    }
}

const(char)[] readsTitle(ref const Game game, uint index, char[] buffer) {
    return READS_TITLES[index];
}

bool isReadsChosen(ref const Game game, uint index) {
    const(SignalBlock)* block = blockShown(game);
    return block !is null && block.reads == index;
}

void chooseReads(ref Game game, uint index) {
    SignalBlock* block = shownBlock(game);
    if (block !is null) {
        block.reads = cast(Reads) index;
    }
}

const(char)[] wireTitle(ref const Game game, uint index, char[] buffer) {
    return materialName(wires.ptr[index], buffer);
}

bool isHeard(ref const Game game, uint index) {
    const(SignalBlock)* block = blockShown(game);
    return block !is null && !block.unheard.has(wires.ptr[index]);
}

bool isSent(ref const Game game, uint index) {
    const(SignalBlock)* block = blockShown(game);
    return block !is null && !block.unsent.has(wires.ptr[index]);
}

void turnIn(ref MaterialSet set, Material material) {
    MaterialSet alone = MaterialSet.init.including(material);
    if (set.has(material)) {
        set = set.without(alone);
    } else {
        set = set.joined(alone);
    }
}

void turnHeard(ref Game game, uint index) {
    SignalBlock* block = shownBlock(game);
    if (block !is null) {
        turnIn(block.unheard, wires.ptr[index]);
    }
}

void turnSent(ref Game game, uint index) {
    SignalBlock* block = shownBlock(game);
    if (block !is null) {
        turnIn(block.unsent, wires.ptr[index]);
    }
}

const(char)[] playingTitle(ref const Game game, uint index, char[] buffer) {
    return PLAYING_TITLES[index];
}

bool isPlayingChosen(ref const Game game, uint index) {
    const(uint)* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    return found !is null && game.signals.blocks.ptr[*found].playing == index;
}

void choosePlaying(ref Game game, uint index) {
    const(uint)* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    if (found !is null) {
        game.signals.blocks.ptr[*found].playing = cast(Playing) index;
    }
}

bool isSpoolPlaying(ref const Game game, BlockSpot at, uint frame) {
    const(uint)* found = game.signals.blockAt.find(at);
    if (found is null) {
        return true;
    } else {
        const(SignalBlock)* block = &game.signals.blocks.ptr[*found];
        final switch (block.playing) {
            case Playing.loops:
                return true;
            case Playing.starts:
                return frame > 0 || holds(game, *block, 0);
            case Playing.runs:
                return holds(game, *block, 0);
        }
    }
}

void openSignals(ref Game game) {
    Maybe!Material shown = game.materialAt(game.machine, game.machineCell);
    if (shown.exists) {
        keepSignalBlock(game, BlockSpot(game.machine, game.machineCell), shown.value);
    }
    game.openMachine(signalScreen);
}

void buildSignalScreen(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Maybe!Material held = game.materialAt(game.machine, game.machineCell);
    const(uint)* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    if (!held.exists || found is null) {
        titled(hud, area, "that block is gone", "close", closing);
    } else {
        char[NAME_CAPACITY] named;
        const(SignalBlock)* block = &game.signals.blocks.ptr[*found];
        Box content = titled(hud, area, materialName(held.value, named[]), "close", closing);
        Panel panel = hud.scrollPanel(content, Column.first);
        Readings known = readingsFor(game, *block);
        foreach (reading; known.items.slice()) {
            char[NAME_CAPACITY] storage;
            char[LINE_CAPACITY] buffer;
            const(char)[] name = signalName(reading.signal, storage[]);
            hud.row(panel, printed(buffer[], "%.*s: %d", cast(int) name.length, name.ptr, reading.value), CYAN);
        }
        if (known.items.length == 0) {
            hud.row(panel, "no signal reaches it", DIM);
        }
        known.release();
        if (block.part == SignalPart.spool) {
            choiceRows(hud, game, panel, "plays", Playing.max + 1, &playingTitle, &isPlayingChosen, &choosePlaying);
        }
        if (readsOf(block.part) > 0) {
            choiceRows(hud, game, panel, "reads", readsOf(block.part), &readsTitle, &isReadsChosen, &chooseReads);
        }
        if (isNetworkRead(block.part)) {
            choiceRows(hud, game, panel, "hears", cast(uint) wires.length, &wireTitle, &isHeard, &turnHeard);
        }
        if (isSender(block.part)) {
            choiceRows(hud, game, panel, "sends", cast(uint) wires.length, &wireTitle, &isSent, &turnSent);
        }
        foreach (line; 0 .. linesOf(block.part)) {
            char[LINE_CAPACITY] buffer;
            string ask = askFor(block.part, line);
            if (isNaming(game, NameOwner.program, line)) {
                char[LINE_CAPACITY] typing;
                hud.row(panel, typedName(game, typing[]), WHITE);
            } else {
                const(char)[] text = block.text[line].slice();
                string wrong = "";
                if (text.length > 0 && block.lines[line].state == LineState.wrong && !isNamedOnly(block.part, line)) {
                    wrong = " (not understood)";
                }
                buttonRow(hud, panel, printed(buffer[], "%.*s: %.*s%.*s", cast(int) ask.length, ask.ptr, cast(int) text.length, text.ptr, cast(int) wrong.length, wrong.ptr), Maybe!UiAction.of(actOn(&setLine, line)));
            }
        }
        hintRows(hud, panel, block.part);
        hud.closeScroll(panel, content, Column.first);
    }
}

void hintRows(ref Hud hud, ref Panel panel, SignalPart part) {
    final switch (part) {
        case SignalPart.none:
        case SignalPart.lever:
        case SignalPart.conductor:
        case SignalPart.tally:
            break;
        case SignalPart.intake:
            hud.row(panel, "takes from the wires touching it and hands on to a machine or an outlet touching it", DIM);
            hud.row(panel, "only: the one signal it takes, as iron-ore; left empty, all of them", DIM);
            break;
        case SignalPart.outlet:
            hud.row(panel, "sends to the wires touching it what a logic block or an intake touching it hands on", DIM);
            hud.row(panel, "when: a condition on that, as b above 2; left empty, always", DIM);
            break;
        case SignalPart.logic:
            hud.row(panel, "a line reads: c is a plus 2", DIM);
            hud.row(panel, "plus minus times over rest above below equals and or", DIM);
            hud.row(panel, "a name is a letter or an item, as iron-ore", DIM);
            break;
        case SignalPart.reactor:
        case SignalPart.spool:
            hud.row(panel, "a condition reads: iron-ore above 20", DIM);
            hud.row(panel, "left empty, any signal above nothing holds", DIM);
            break;
        case SignalPart.display:
            hud.row(panel, "show: a signal or a sum, as iron-ore plus a; left empty, the first signal there is", DIM);
            hud.row(panel, "digit: 0 for ones, 1 for tens, 2 for hundreds", DIM);
            break;
        case SignalPart.container:
            hud.row(panel, "inlets and outlets obey these; left empty, always", DIM);
            break;
        case SignalPart.pipe:
            hud.row(panel, "when: it holds what it carries while this does not hold; left empty, it always carries", DIM);
            hud.row(panel, "only: the item it lets in, as iron-ore; left empty, any", DIM);
            break;
        case SignalPart.conveyor:
            hud.row(panel, "when: a condition; with no signal block beside it, it always works", DIM);
            hud.row(panel, "only: the item it moves, as iron-ore; left empty, any", DIM);
            break;
    }
}

void writeSignals(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.signals.blocks.length;
    writer.put(count);
    foreach (ref block; game.signals.blocks.slice()) {
        writer.put(block.at);
        writer.put(block.part);
        writer.put(block.playing);
        writer.put(block.beside);
        foreach (ref text; block.text) {
            writer.put(text);
        }
        uint made = cast(uint) block.output.items.length;
        writer.put(made);
        writer.putAll(block.output.items.slice());
    }
}

Reading remapped(Reading saved, ref const Remap remap) {
    if (saved.signal.code < FIRST_ITEM_SIGNAL) {
        return saved;
    } else {
        return Reading(signalOfItem(remap.item(Item(cast(ushort)(saved.signal.code - FIRST_ITEM_SIGNAL)))), saved.value);
    }
}

void readSignals(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count) && count <= MOST_SIGNAL_BLOCKS;
    uint taken = 0;
    while (whole && taken < count) {
        SignalBlock block;
        uint made;
        whole = reader.take(block.at) && reader.take(block.part) && reader.take(block.playing) && block.playing <= Playing.max && reader.take(block.beside);
        foreach (ref text; block.text) {
            whole = whole && reader.take(text);
        }
        whole = whole && reader.take(made);
        uint read = 0;
        while (whole && read < made) {
            Reading reading;
            whole = reader.take(reading);
            if (whole) {
                Reading kept = remapped(reading, remap);
                block.output.set(kept.signal, kept.value);
            }
            read += 1;
        }
        if (whole) {
            readLines(block);
            game.signals.blockAt.insert(block.at, cast(uint) game.signals.blocks.length);
            game.signals.blocks.append(block);
        } else {
            block.release();
        }
        taken += 1;
    }
}

bool isSettled(ref const SignalBlock block) {
    return block.reads != Reads.nothing || !block.unheard.isEmpty || !block.unsent.isEmpty;
}

void putWires(ref Writer writer, MaterialSet set) {
    uint count = 0;
    foreach (each; wires.slice()) {
        if (set.has(each)) {
            count += 1;
        }
    }
    writer.put(count);
    foreach (each; wires.slice()) {
        if (set.has(each)) {
            Item item = itemOf(each);
            writer.put(item);
        }
    }
}

bool takeWires(ref Reader reader, ref const Remap remap, ref MaterialSet set) {
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        Item item;
        whole = reader.take(item);
        Material material = placedBlock(remap.item(item));
        if (whole && material != Material.none) {
            set = set.including(material);
        }
        taken += 1;
    }
    return whole;
}

void writeSettings(ref const Game game, ref Writer writer) {
    uint count = 0;
    foreach (ref block; game.signals.blocks.slice()) {
        if (isSettled(block)) {
            count += 1;
        }
    }
    writer.put(count);
    foreach (ref block; game.signals.blocks.slice()) {
        if (isSettled(block)) {
            writer.put(block.at);
            writer.put(block.reads);
            putWires(writer, block.unheard);
            putWires(writer, block.unsent);
        }
    }
}

void readSettings(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        BlockSpot at;
        Reads reads;
        MaterialSet unheard;
        MaterialSet unsent;
        whole = reader.take(at) && reader.take(reads) && reads <= Reads.max && takeWires(reader, remap, unheard) && takeWires(reader, remap, unsent);
        uint* found = game.signals.blockAt.find(at);
        if (whole && found !is null) {
            SignalBlock* block = &game.signals.blocks.ptr[*found];
            block.reads = reads;
            block.unheard = unheard;
            block.unsent = unsent;
        }
        taken += 1;
    }
}

immutable Section SETTINGS = Section(SETTINGS_SECTION, &writeSettings, &readSettings);
immutable Section SIGNALS = Section(SIGNALS_SECTION, &writeSignals, &readSignals);
