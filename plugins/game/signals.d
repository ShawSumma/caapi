module plugins.game.signals;

import base.array : Array;
import base.bits : Bits;
import base.hashmap : HashMap, Present;
import base.maybe : Maybe, MaybeIndex;
import base.names : enumNamed;
import base.numbers : clamped, lowerOf;
import base.stdio : printed;
import base.units : Time;
import client.world : Placement;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND, MaterialSet, Materials, has, including, isEmpty, materialOfNode;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import geometry.cube : DIRECTIONS;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : Item, itemOf, placedBlock;
import plugins.game.around : BlockSpot, coordsOfBlock, spotOf;
import plugins.game.clockworks : clockworkAt;
import plugins.game.game : Game, Held, System;
import plugins.game.names : NAME_CAPACITY;
import plugins.game.naming : Label;
import plugins.game.pipes : parcelAt;
import plugins.game.save : Reader, Remap, Section, Writer;
import plugins.game.signallang : FIRST_ITEM_SIGNAL, Line, LineState, Reading, Readings, Signal, conditionOf, firstEqualsIn, itemLineOf, resultOf, ruleOf, signalName, signalOfItem, trimmed;
import plugins.game.storage : chestAt;
import plugins.game.turning : restingForm, targetedBy;

enum string SIGNALS_SECTION = "game:signals";
enum string SETTINGS_SECTION = "game:signal-settings";
enum Time SIGNAL_TICK = Time(1.0f / 60);
enum uint PROGRAM_LINES = 6;
enum uint SIDES = 6;
enum uint TICKS_BETWEEN_RETRIES = 30;
enum uint MOST_TICKS_AT_ONCE = 8;
enum uint MOST_SIGNAL_BLOCKS = 1 << 16;

enum SignalPart : ubyte {
    none,
    conductor,
    logic,
    lever,
    tally,
    reactor,
    conveyor,
    display,
    spool,
    container,
    pipe,
    works,
}

enum Reads : ubyte {
    nothing,
    contents,
    passing,
}

enum uint TAKES_LINE = 0;
enum uint GIVES_LINE = 1;
enum uint ONLY_LINE = 1;
enum uint DIGIT_LINE = 1;

enum Playing : ubyte {
    loops,
    starts,
    runs,
}

struct SignalBlock {
    BlockSpot at;
    Label[PROGRAM_LINES] sent;
    Label[PROGRAM_LINES] text;
    Label[PROGRAM_LINES] when;
    Line[PROGRAM_LINES] lines;
    Line[PROGRAM_LINES] conditions;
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
        foreach (ref line; lines) {
            line.release();
        }
        foreach (ref condition; conditions) {
            condition.release();
        }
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

enum uint MINUS_DIGIT = 10;
enum uint MOST_DIGITS = 9;

struct RuleText {
    Label sent;
    Label worth;
    Label when;
}

struct Program {
    uint first;
    uint count;
}

enum CircuitBlock : ubyte {
    wire,
    logic,
    lever,
    display,
    lamp,
}

immutable string[CircuitBlock.max + 1] CIRCUIT_BLOCKS = ["game:thin-wire", "game:logic-block", "game:lever", "game:signal-display", "game:signal-lamp"];

struct Signals {
    Material[CircuitBlock.max + 1] circuitBlocks;
    Array!RuleText rules;
    Array!Program programs;
    Array!SignalPart partOfMaterial;
    Array!Material signaledInto;
    Array!Material wires;
    Material[MINUS_DIGIT + 1] digitBlocks;
}

void buildSignals(ref ContentGraph graph, ref Materials materials, ref Signals made) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            Maybe!SignalPart part = enumNamed!SignalPart(graph.textAt(ContentRef(node, Holder.node), "signal"));
            if (part.exists) {
                made.partOfMaterial.append(part.value);
                if (part.value == SignalPart.conductor) {
                    made.wires.append(graph.materialOfNode(node));
                } else if (part.value != SignalPart.none) {
                    materials.meetingMarks = materials.meetingMarks.including(graph.materialOfNode(node));
                }
            } else {
                made.partOfMaterial.append(SignalPart.none);
            }
            double shows = graph.number(ContentRef(node, Holder.node), "shows");
            if (shows >= 0) {
                made.digitBlocks[cast(uint) shows] = graph.materialOfNode(node);
            }
            made.signaledInto.append(targetedBy(graph, node, "signaled"));
            made.programs.append(programOf(graph, node, made.rules));
        }
    }
    foreach (block, name; CIRCUIT_BLOCKS) {
        MaybeIndex!uint node = graph.nodeNamed(name);
        if (node.exists) {
            made.circuitBlocks[block] = graph.materialOfNode(node.value);
        }
    }
}

Program programOf(ref ContentGraph graph, uint node, ref Array!RuleText rules) {
    Program made = Program(cast(uint) rules.length, 0);
    foreach (edge; graph.edgesFrom(node)) {
        if (graph.isEdgeKind(edge, "programmed") && made.count < PROGRAM_LINES) {
            ContentRef rule = ContentRef(graph.edges.ptr[edge].to, Holder.node);
            rules.append(RuleText(Label.of(graph.textAt(rule, "send")), Label.of(graph.textAt(rule, "worth")), Label.of(graph.textAt(rule, "when"))));
            made.count += 1;
        } else if (graph.isEdgeKind(edge, "programmed")) {
            char[NAME_CAPACITY] buffer;
            graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "a material is programmed with more than %u lines", PROGRAM_LINES));
        }
    }
    return made;
}

SignalPart partOf(ref const Signals signals, Material material) {
    return signals.partOfMaterial.ptr[material.id];
}

bool isSignalBlock(ref const Signals signals, Material material) {
    return signals.partOf(material) != SignalPart.none;
}

SignalPart partAt(ref const Game game, BlockSpot at, Material material) {
    if (game.tables.signals.isSignalBlock(material)) {
        return game.tables.signals.partOf(material);
    } else if (clockworkAt(game, at).exists) {
        return SignalPart.works;
    } else {
        return SignalPart.none;
    }
}

bool opensSignals(ref const Signals signals, Material material) {
    return signals.isSignalBlock(material) && signals.partOf(material) != SignalPart.lever && signals.partOf(material) != SignalPart.container;
}

bool isLaidInLines(ref const Signals signals, Material material) {
    return signals.partOf(material) == SignalPart.conductor || signals.partOf(material) == SignalPart.pipe;
}

bool isKeptWhenSet(ref const Signals signals, Material material) {
    return signals.isSignalBlock(material) && signals.partOf(material) != SignalPart.container && signals.partOf(material) != SignalPart.pipe;
}

bool conducts(SignalPart part) {
    final switch (part) {
        case SignalPart.conductor:
        case SignalPart.lever:
        case SignalPart.tally:
            return true;
        case SignalPart.none:
        case SignalPart.logic:
        case SignalPart.reactor:
        case SignalPart.conveyor:
        case SignalPart.display:
        case SignalPart.spool:
        case SignalPart.container:
        case SignalPart.pipe:
        case SignalPart.works:
            return false;
    }
}

bool isNamedOnly(SignalPart part, uint line) {
    return (part == SignalPart.conveyor || part == SignalPart.pipe) && line == ONLY_LINE;
}

void readLines(ref const Game game, ref SignalBlock block) {
    foreach (index; 0 .. PROGRAM_LINES) {
        block.lines[index].release();
        block.conditions[index].release();
        block.conditions[index] = conditionOf(game, block.when[index].slice());
        if (block.part == SignalPart.logic) {
            block.lines[index] = ruleOf(game, block.sent[index].slice(), block.text[index].slice());
        } else if (isNamedOnly(block.part, index)) {
            block.lines[index] = itemLineOf(game, block.text[index].slice());
        } else {
            block.lines[index] = conditionOf(game, block.text[index].slice());
        }
    }
}

void keepSignalBlock(ref Game game, BlockSpot at, Material placed) {
    SignalPart part = partAt(game, at, placed);
    if (part != SignalPart.none && game.signals.blockAt.find(at) is null && game.signals.blocks.length < MOST_SIGNAL_BLOCKS) {
        SignalBlock made;
        made.at = at;
        made.part = part;
        Program program = game.tables.signals.programs.ptr[placed.id];
        foreach (line, ref rule; game.tables.signals.rules.slice()[program.first .. program.first + program.count]) {
            made.sent[line] = rule.sent;
            made.text[line] = rule.worth;
            made.when[line] = rule.when;
        }
        game.signals.blockAt.insert(at, cast(uint) game.signals.blocks.length);
        game.signals.blocks.append(made);
    }
    game.signals.wired = false;
}

void adoptCircuit(ref Game game, BlockSpot from) {
    HashMap!(BlockSpot, Present) seen;
    Array!BlockSpot reached;
    seen.insert(from, Present.init);
    reached.append(from);
    size_t next = 0;
    while (next < reached.length) {
        BlockSpot at = reached.ptr[next];
        Maybe!Material shown = game.materialAt(at.chunk, at.cell);
        if (shown.exists && game.tables.signals.isKeptWhenSet(shown.value)) {
            if (game.signals.blockAt.find(at) is null) {
                keepSignalBlock(game, at, shown.value);
            }
            foreach (direction; DIRECTIONS) {
                Maybe!Held beside = game.heldBeside(Placement(at.chunk, coordsOfBlock(game, at)), direction);
                if (beside.exists && game.tables.signals.isKeptWhenSet(beside.value.material) && seen.find(spotOf(game, beside.value.at)) is null && reached.length < MOST_SIGNAL_BLOCKS) {
                    seen.insert(spotOf(game, beside.value.at), Present.init);
                    reached.append(spotOf(game, beside.value.at));
                }
            }
        }
        next += 1;
    }
    seen.release();
    reached.release();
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
        if (shown.exists && partAt(game, block.at, shown.value) == SignalPart.none) {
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
            if (shown.exists && game.tables.turning.restingForm(shown.value) != block.shown) {
                block.shown = game.tables.turning.restingForm(shown.value);
                block.part = partAt(game, block.at, shown.value);
                readLines(game, *block);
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
            return false;
        case SignalPart.logic:
        case SignalPart.reactor:
        case SignalPart.conveyor:
        case SignalPart.display:
        case SignalPart.spool:
        case SignalPart.container:
        case SignalPart.pipe:
        case SignalPart.works:
            return true;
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

Touching networksOn(ref const Game game, ref const SignalBlock block, Material wire) {
    Touching touching;
    foreach (join; block.joins) {
        if (game.signals.wired && join.exists) {
            const(SignalBlock)* beside = &game.signals.blocks.ptr[join.value];
            if (beside.shown == wire && beside.network.exists) {
                touching.add(beside.network.value);
            }
        }
    }
    return touching;
}

bool hasSignal(ref const Game game, ref const SignalBlock block) {
    return networksRead(game, block).count > 0;
}

void readingsFor(ref const Game game, ref const SignalBlock block, ref Readings heard) {
    heard.items.clear();
    if (block.network.exists) {
        heard.addAll(game.signals.networks.ptr[block.network.value]);
    } else {
        foreach (network; networksRead(game, block).slice()) {
            heard.addAll(game.signals.networks.ptr[network]);
        }
    }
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
        case SignalPart.reactor:
        case SignalPart.display:
        case SignalPart.spool:
        case SignalPart.works:
            break;
        case SignalPart.conveyor:
        case SignalPart.container:
        case SignalPart.pipe:
            readOut(game, block);
            break;
        case SignalPart.logic:
            send(game, block);
            break;
        case SignalPart.lever:
            Maybe!Material shown = game.materialAt(block.at.chunk, block.at.cell);
            block.output.items.clear();
            if (shown.exists && game.tables.turning.restingOf.ptr[shown.value.id] != Material.none) {
                block.output.set(Signal(1), 1);
            }
            if (block.network.exists) {
                game.signals.networks.ptr[block.network.value].addAll(block.output);
            }
            send(game, block);
            break;
        case SignalPart.tally:
            block.output.items.clear();
            countChests(game, block);
            if (block.network.exists) {
                game.signals.networks.ptr[block.network.value].addAll(block.output);
            }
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
    Readings known;
    readingsFor(game, block, known);
    foreach (ref line; block.lines) {
        if (line.state == LineState.works) {
            known.set(line.target, block.output.valueOf(line.target));
        }
    }
    block.output.items.clear();
    foreach (index, ref line; block.lines) {
        if (line.state == LineState.works && isMet(block.conditions[index], known)) {
            int made = resultOf(line, known);
            known.set(line.target, made);
            block.output.set(line.target, made);
        }
    }
    foreach (ref line; block.lines) {
        if (line.state == LineState.works && !block.output.has(line.target)) {
            block.output.set(line.target, 0);
        }
    }
    known.release();
}

bool isMet(ref const Line condition, ref const Readings known) {
    final switch (condition.state) {
        case LineState.empty:
            return true;
        case LineState.wrong:
            return false;
        case LineState.works:
            return resultOf(condition, known) != 0;
    }
}

bool holds(ref const Game game, ref const SignalBlock block, uint line) {
    Readings known;
    readingsFor(game, block, known);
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
    const(Material)[] signaledInto = game.tables.signals.signaledInto.slice();
    if (on && signaledInto[shown.id] != Material.none) {
        return signaledInto[shown.id];
    } else if (!on) {
        return game.tables.turning.restingForm(shown);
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

Material digitOf(ref const Signals signals, int value, uint place) {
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
        return signals.digitBlocks[cast(uint)(left % 10)];
    } else if (value < 0 && passed == place) {
        return signals.digitBlocks[MINUS_DIGIT];
    } else {
        return Material.none;
    }
}

void show(ref Game game, ref SignalBlock block) {
    Maybe!Material shown = game.materialAt(block.at.chunk, block.at.cell);
    if (shown.exists) {
        Material wanted = game.tables.turning.restingForm(shown.value);
        if (hasSignal(game, block)) {
            Readings known;
            readingsFor(game, block, known);
            Maybe!int value = shownValue(block, known);
            uint place = 0;
            if (block.lines[DIGIT_LINE].state == LineState.works) {
                place = cast(uint) clamped(resultOf(block.lines[DIGIT_LINE], known), 0, MOST_DIGITS);
            }
            known.release();
            if (value.exists && game.tables.signals.digitOf(value.value, place) != Material.none) {
                wanted = game.tables.signals.digitOf(value.value, place);
            }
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
    eachAwake!thinkPart(game);
    eachAwake!showPart(game);
}

void eachAwake(alias work)(ref Game game) {
    foreach (ref block; game.signals.blocks.slice()) {
        if (block.wakefulness == Wakefulness.awake) {
            work(game, block);
        }
    }
}

void thinkPart(ref Game game, ref SignalBlock block) {
    if (block.part == SignalPart.logic) {
        think(game, block);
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
        Readings known;
        readingsFor(game, game.signals.blocks.ptr[*found], known);
        int value = known.valueOf(signal);
        known.release();
        return value;
    }
}

const(char)[] signalText(ref const Game game, BlockSpot at, char[] buffer) {
    const(uint)* found = game.signals.blockAt.find(at);
    size_t length = 0;
    if (found !is null) {
        Readings known;
        readingsFor(game, game.signals.blocks.ptr[*found], known);
        foreach (reading; known.items.slice()) {
            char[NAME_CAPACITY] named;
            const(char)[] name = signalName(game, reading.signal, named[]);
            if (reading.value != 0 && length + name.length + NAME_CAPACITY < buffer.length) {
                length += printed(buffer[length .. $], "%.*s = %d  ", cast(int) name.length, name.ptr, reading.value).length;
            }
        }
        known.release();
    }
    if (length == 0) {
        return printed(buffer, "No signal");
    } else {
        return buffer[0 .. length];
    }
}

void keepLine(ref Game game, uint line, Label text) {
    const(uint)* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    if (found !is null) {
        SignalBlock* block = &game.signals.blocks.ptr[*found];
        if (block.part == SignalPart.logic) {
            const(char)[] whole = text.slice();
            size_t equals = firstEqualsIn(whole);
            block.sent[line] = Label.of(trimmed(whole[0 .. equals]));
            block.text[line] = Label.of(trimmed(whole[lowerOf(equals + 1, whole.length) .. $]));
        } else {
            block.text[line] = text;
        }
        readLines(game, *block);
    }
}

enum RulePart : ubyte {
    sent,
    worth,
    when,
}

enum uint RULE_PARTS = RulePart.max + 1;

uint fieldOf(uint line, RulePart part) {
    return line * RULE_PARTS + part;
}

ref inout(Label) fieldIn(ref inout SignalBlock block, uint field) {
    final switch (cast(RulePart)(field % RULE_PARTS)) {
        case RulePart.sent:
            return block.sent[field / RULE_PARTS];
        case RulePart.worth:
            return block.text[field / RULE_PARTS];
        case RulePart.when:
            return block.when[field / RULE_PARTS];
    }
}

void keepField(ref Game game, uint field, Label text) {
    const(uint)* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    if (found !is null) {
        SignalBlock* block = &game.signals.blocks.ptr[*found];
        fieldIn(*block, field) = Label.of(trimmed(text.slice()));
        readLines(game, *block);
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

void writeSignals(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.signals.blocks.length;
    writer.put(count);
    foreach (ref block; game.signals.blocks.slice()) {
        writer.put(block.at);
        writer.put(block.part);
        writer.put(block.playing);
        writer.put(block.beside);
        foreach (field; 0 .. PROGRAM_LINES * RULE_PARTS) {
            writer.put(fieldIn(block, field));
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
        foreach (field; 0 .. PROGRAM_LINES * RULE_PARTS) {
            whole = whole && reader.take(fieldIn(block, field));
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
            if (block.part > SignalPart.max) {
                block.part = SignalPart.none;
            }
            readLines(game, block);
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

void putWires(ref Writer writer, const(Material)[] wires, MaterialSet set) {
    uint count = 0;
    foreach (each; wires) {
        if (set.has(each)) {
            count += 1;
        }
    }
    writer.put(count);
    foreach (each; wires) {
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
            putWires(writer, game.tables.signals.wires.slice(), block.unheard);
            putWires(writer, game.tables.signals.wires.slice(), block.unsent);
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

void signalBroke(ref Game game, ref Inventory, BlockSpot at, Material) {
    forgetSignalBlock(game, at);
}

void signalPlaced(ref Game game, BlockSpot at, Material placed) {
    if (game.tables.signals.isKeptWhenSet(placed)) {
        adoptCircuit(game, at);
    }
}

immutable System SIGNALS_SYSTEM = {step: &stepSignals, broke: &signalBroke, placed: &signalPlaced};
immutable Section SETTINGS = Section(SETTINGS_SECTION, &writeSettings, &readSettings);
immutable Section SIGNALS = Section(SIGNALS_SECTION, &writeSignals, &readSignals);
