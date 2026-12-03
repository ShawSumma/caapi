module plugins.game.pipes;

import base.array : Array;
import base.hashmap : HashMap;
import base.maybe : Maybe, MaybeIndex;
import base.names : enumNamed;
import base.units : Time;
import client.world : Placement;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND;
import geometry.cube : DIRECTIONS;
import plugins.api.api : Material;
import plugins.api.content : ContentRef, Holder;
import plugins.crafting.inventory : Inventory, SLOT_COUNT, Stack;
import plugins.crafting.items : Item;
import plugins.game.around : BlockSpot, coordsOfBlock, spotOf;
import plugins.game.game : Game, Held;
import plugins.game.save : Reader, Remap, Section, Writer;
import plugins.game.signals : SignalBlock, holds, itemCalled, networksRead, restingForm, signaledInto;
import plugins.game.storage : Chest, chestAt, isContainer;

enum string PIPES_SECTION = "game:pipes";
enum Time PIPE_STEP = Time(0.2f);
enum uint MOST_PARCELS = 1 << 14;
enum uint MOST_PIPE_REACH = 4096;
enum uint MOST_PIPE_STEPS = 4;
enum uint ONLY_LINE = 1;

enum Conveys : ubyte {
    none,
    pipe,
    inlet,
    outlet,
}

struct Parcel {
    BlockSpot at;
    Stack stack;
}

struct PipeWork {
    Array!Parcel parcels;
    Array!BlockSpot inlets;
    Time unspent;

    void clear() {
        parcels.clear();
        inlets.clear();
        unspent = Time(0);
    }

    void release() {
        parcels.release();
        inlets.release();
    }
}

struct Along {
    BlockSpot at;
    BlockSpot first;
}

__gshared Array!Conveys conveysOf;

void buildPipes(ref ContentGraph graph) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            Maybe!Conveys found = enumNamed!Conveys(graph.textAt(ContentRef(node, Holder.node), "conveys"));
            if (found.exists) {
                conveysOf.append(found.value);
            } else {
                conveysOf.append(Conveys.none);
            }
        }
    }
}

Conveys conveysAt(ref const Game game, BlockSpot at) {
    Maybe!Material shown = game.materialAt(at.chunk, at.cell);
    if (shown.exists) {
        return conveysOf.ptr[shown.value.id];
    } else {
        return Conveys.none;
    }
}

MaybeIndex!uint parcelAt(ref const Game game, BlockSpot at) {
    uint index = 0;
    while (index < game.pipes.parcels.length && game.pipes.parcels.ptr[index].at != at) {
        index += 1;
    }
    if (index < game.pipes.parcels.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

Maybe!BlockSpot spotBeside(ref const Game game, BlockSpot at, size_t side) {
    Maybe!Held beside = game.heldBeside(Placement(at.chunk, coordsOfBlock(game, at)), DIRECTIONS[side]);
    if (beside.exists) {
        return Maybe!BlockSpot.of(spotOf(game, beside.value.at));
    } else {
        return Maybe!BlockSpot.init;
    }
}

void keepPipe(ref Game game, BlockSpot at, Material placed) {
    if (conveysOf.ptr[placed.id] == Conveys.inlet) {
        game.pipes.inlets.append(at);
    }
}

void breakPipe(ref Game game, ref Inventory into, BlockSpot at) {
    MaybeIndex!uint parcel = parcelAt(game, at);
    if (parcel.exists) {
        Stack held = game.pipes.parcels.ptr[parcel.value].stack;
        removeParcel(game, parcel.value);
        game.storeInto(into, held);
    }
}

void removeParcel(ref Game game, uint index) {
    game.pipes.parcels.ptr[index] = game.pipes.parcels.ptr[game.pipes.parcels.length - 1];
    game.pipes.parcels.length -= 1;
}

const(SignalBlock)* signalsOf(ref const Game game, BlockSpot at) {
    const(uint)* found = game.signals.blockAt.find(at);
    if (found is null) {
        return null;
    } else {
        return &game.signals.blocks.ptr[*found];
    }
}

bool isWorking(ref const Game game, BlockSpot at) {
    const(SignalBlock)* block = signalsOf(game, at);
    return block is null || (game.signals.wired && (networksRead(game, *block).count == 0 || holds(game, *block, 0)));
}

bool letsThrough(ref const Game game, BlockSpot at, Item item) {
    const(SignalBlock)* block = signalsOf(game, at);
    if (block is null || block.text[ONLY_LINE].length == 0) {
        return true;
    } else {
        Maybe!Item only = itemCalled(block.text[ONLY_LINE].slice());
        return only.exists && only.value == item;
    }
}

uint ensureChest(ref Game game, BlockSpot at) {
    MaybeIndex!uint found = chestAt(game, at);
    if (found.exists) {
        return found.value;
    } else {
        game.chests.append(Chest(at));
        return cast(uint) game.chests.length - 1;
    }
}

bool isContainerAt(ref const Game game, BlockSpot at) {
    Maybe!Material shown = game.materialAt(at.chunk, at.cell);
    return shown.exists && isContainer(shown.value);
}

bool hasRoom(ref const Inventory held, ref const Stack stack) {
    Inventory trial = held;
    Stack left = stack;
    trial.pourWithin(0, SLOT_COUNT, left);
    return left.isEmpty;
}

MaybeIndex!uint chestTaking(ref Game game, BlockSpot outlet, ref const Stack stack) {
    MaybeIndex!uint taking;
    foreach (side; 0 .. DIRECTIONS.length) {
        Maybe!BlockSpot beside = spotBeside(game, outlet, side);
        if (!taking.exists && beside.exists && isContainerAt(game, beside.value)) {
            uint chest = ensureChest(game, beside.value);
            if (hasRoom(game.chests.ptr[chest].held, stack)) {
                taking = MaybeIndex!uint.of(chest);
            }
        }
    }
    return taking;
}

bool takesIn(ref Game game, BlockSpot outlet, ref const Stack stack) {
    return isWorking(game, outlet) && letsThrough(game, outlet, stack.item) && chestTaking(game, outlet, stack).exists;
}

Maybe!BlockSpot wayToOutlet(ref Game game, BlockSpot from, ref const Stack stack) {
    Maybe!BlockSpot way;
    HashMap!(BlockSpot, uint) seen;
    Array!Along walked;
    walked.append(Along(from, from));
    seen.insert(from, 0);
    size_t next = 0;
    while (!way.exists && next < walked.length && walked.length < MOST_PIPE_REACH) {
        Along here = walked.ptr[next];
        foreach (side; 0 .. DIRECTIONS.length) {
            Maybe!BlockSpot beside = spotBeside(game, here.at, side);
            if (!way.exists && beside.exists && seen.find(beside.value) is null) {
                Conveys conveys = conveysAt(game, beside.value);
                BlockSpot first = here.first;
                if (next == 0) {
                    first = beside.value;
                }
                seen.insert(beside.value, 0);
                if (conveys == Conveys.outlet && takesIn(game, beside.value, stack)) {
                    way = Maybe!BlockSpot.of(first);
                } else if (conveys == Conveys.pipe) {
                    walked.append(Along(beside.value, first));
                }
            }
        }
        next += 1;
    }
    walked.release();
    seen.release();
    return way;
}

void showPipe(ref Game game, BlockSpot at) {
    Maybe!Material shown = game.materialAt(at.chunk, at.cell);
    if (shown.exists && conveysOf.ptr[shown.value.id] == Conveys.pipe) {
        Material wanted = restingForm(shown.value);
        if (parcelAt(game, at).exists && signaledInto.ptr[wanted.id] != Material.none) {
            wanted = signaledInto.ptr[wanted.id];
        }
        if (wanted != shown.value) {
            game.world.setVoxel(at.chunk, coordsOfBlock(game, at), wanted);
        }
    }
}

void deliver(ref Game game, uint index, BlockSpot outlet) {
    Stack held = game.pipes.parcels.ptr[index].stack;
    MaybeIndex!uint chest = chestTaking(game, outlet, held);
    if (chest.exists) {
        BlockSpot left = game.pipes.parcels.ptr[index].at;
        game.chests.ptr[chest.value].held.pourWithin(0, SLOT_COUNT, held);
        removeParcel(game, index);
        showPipe(game, left);
    }
}

void moveParcel(ref Game game, uint index, Array!BlockSpot* arrived) {
    Parcel parcel = game.pipes.parcels.ptr[index];
    Maybe!BlockSpot way = wayToOutlet(game, parcel.at, parcel.stack);
    if (way.exists && conveysAt(game, way.value) == Conveys.outlet) {
        deliver(game, index, way.value);
    } else if (way.exists) {
        MaybeIndex!uint other = parcelAt(game, way.value);
        if (!other.exists) {
            game.pipes.parcels.ptr[index].at = way.value;
            arrived.append(way.value);
            showPipe(game, parcel.at);
            showPipe(game, way.value);
        } else {
            Maybe!BlockSpot back = wayToOutlet(game, way.value, game.pipes.parcels.ptr[other.value].stack);
            if (back.exists && back.value == parcel.at) {
                game.pipes.parcels.ptr[index].at = way.value;
                game.pipes.parcels.ptr[other.value].at = parcel.at;
                arrived.append(way.value);
                arrived.append(parcel.at);
            }
        }
    }
}

bool isArrived(ref const Array!BlockSpot arrived, BlockSpot at) {
    size_t index = 0;
    while (index < arrived.length && arrived.ptr[index] != at) {
        index += 1;
    }
    return index < arrived.length;
}

Maybe!BlockSpot emptyPipeBeside(ref const Game game, BlockSpot inlet) {
    Maybe!BlockSpot found;
    foreach (side; 0 .. DIRECTIONS.length) {
        Maybe!BlockSpot beside = spotBeside(game, inlet, side);
        if (!found.exists && beside.exists && conveysAt(game, beside.value) == Conveys.pipe && !parcelAt(game, beside.value).exists) {
            found = beside;
        }
    }
    return found;
}

void takeInto(ref Game game, BlockSpot inlet, BlockSpot pipe) {
    bool taken = false;
    foreach (side; 0 .. DIRECTIONS.length) {
        Maybe!BlockSpot beside = spotBeside(game, inlet, side);
        if (!taken && beside.exists && isContainerAt(game, beside.value)) {
            uint chest = ensureChest(game, beside.value);
            foreach (slot; 0 .. SLOT_COUNT) {
                Stack one = game.chests.ptr[chest].held.slots[slot].front();
                if (!taken && !game.chests.ptr[chest].held.slots[slot].isEmpty && letsThrough(game, inlet, one.item) && wayToOutlet(game, pipe, one).exists) {
                    Stack drawn = game.chests.ptr[chest].held.slots[slot].draw(1);
                    game.pipes.parcels.append(Parcel(pipe, drawn));
                    taken = true;
                }
            }
        }
    }
    if (taken) {
        showPipe(game, pipe);
    }
}

void drawIn(ref Game game) {
    size_t kept = 0;
    foreach (index; 0 .. game.pipes.inlets.length) {
        BlockSpot inlet = game.pipes.inlets.ptr[index];
        Maybe!Material shown = game.materialAt(inlet.chunk, inlet.cell);
        if (!shown.exists || conveysOf.ptr[shown.value.id] == Conveys.inlet) {
            game.pipes.inlets.ptr[kept] = inlet;
            kept += 1;
            if (shown.exists && game.pipes.parcels.length < MOST_PARCELS && isWorking(game, inlet)) {
                Maybe!BlockSpot pipe = emptyPipeBeside(game, inlet);
                if (pipe.exists) {
                    takeInto(game, inlet, pipe.value);
                }
            }
        }
    }
    game.pipes.inlets.length = kept;
}

void tickPipes(ref Game game) {
    Array!BlockSpot arrived;
    uint index = 0;
    while (index < game.pipes.parcels.length) {
        BlockSpot at = game.pipes.parcels.ptr[index].at;
        uint before = cast(uint) game.pipes.parcels.length;
        if (!isArrived(arrived, at) && game.materialAt(at.chunk, at.cell).exists) {
            moveParcel(game, index, &arrived);
        }
        if (game.pipes.parcels.length == before) {
            index += 1;
        }
    }
    arrived.release();
    drawIn(game);
}

void stepPipes(ref Game game, Time dt) {
    if (game.pipes.inlets.length > 0 || game.pipes.parcels.length > 0) {
        game.pipes.unspent = game.pipes.unspent + dt;
        uint steps = 0;
        while (game.pipes.unspent >= PIPE_STEP && steps < MOST_PIPE_STEPS) {
            game.pipes.unspent = game.pipes.unspent - PIPE_STEP;
            tickPipes(game);
            steps += 1;
        }
        if (steps == MOST_PIPE_STEPS) {
            game.pipes.unspent = Time(0);
        }
    }
}

void writePipes(ref const Game game, ref Writer writer) {
    uint parcels = cast(uint) game.pipes.parcels.length;
    writer.put(parcels);
    foreach (ref parcel; game.pipes.parcels.slice()) {
        writer.put(parcel.at);
        writer.put(parcel.stack);
    }
    uint inlets = cast(uint) game.pipes.inlets.length;
    writer.put(inlets);
    writer.putAll(game.pipes.inlets.slice());
}

void readPipes(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint parcels;
    bool whole = reader.take(parcels) && parcels <= MOST_PARCELS;
    uint taken = 0;
    while (whole && taken < parcels) {
        Parcel parcel;
        whole = reader.take(parcel.at) && reader.take(parcel.stack);
        parcel.stack = remap.stack(parcel.stack);
        if (whole && !parcel.stack.isEmpty) {
            game.pipes.parcels.append(parcel);
        }
        taken += 1;
    }
    uint inlets;
    whole = whole && reader.take(inlets) && inlets <= MOST_PARCELS;
    taken = 0;
    while (whole && taken < inlets) {
        BlockSpot inlet;
        whole = reader.take(inlet);
        if (whole) {
            game.pipes.inlets.append(inlet);
        }
        taken += 1;
    }
}

immutable Section PIPES = Section(PIPES_SECTION, &writePipes, &readPipes);
