module common.chunks;

import base.array : Array;
import base.bits : Bits;
import base.hashmap : HashMap;
import base.maybe : MaybeIndex;
import base.slab : FreeIndices, Slab;
import common.lightfield : ChunkLight, LightMark, UNLIT;
import common.node : AWAITED_PARTS, Awaited, Chunk, ChunkSlot, GROUND_PART;
import geometry.honeycomb : CORNER_COUNT;

immutable Chunk FRESH_CHUNK = Chunk.init;

enum Registration : ubyte {
    meshed,
    carried,
    deferred,
}

struct WaitLink {
    Awaited awaited;
    ChunkSlot waiter;
    MaybeIndex!uint next;
    MaybeIndex!uint previous;
    MaybeIndex!uint nextLack;
    MaybeIndex!uint previousLack;
    Registration registration;
}

struct Woken {
    ChunkSlot waiter;
    Registration registration;
}

enum Wake : ubyte {
    chunk,
    face,
    ground,
    putOff,
}

Wake wakeOf(Awaited awaited) {
    if (awaited.part < CORNER_COUNT) {
        return Wake.chunk;
    } else if (awaited.part == GROUND_PART) {
        return Wake.ground;
    } else {
        return Wake.face;
    }
}

struct Waits {
    HashMap!(Awaited, uint) heads;
    HashMap!(ChunkSlot, uint) lackHeads;
    Array!WaitLink links;
    Array!uint free;
    size_t count;
    Array!Woken forgotten;
    Array!Woken woken;
    Bits keyed;
    ulong requeued;
    ulong[Wake.max + 1] requeuedBy;

    MaybeIndex!uint linkOf(Awaited awaited, ChunkSlot waiter) const {
        MaybeIndex!uint at;
        const(uint)* first = lackHeads.find(waiter);
        if (first !is null) {
            at = MaybeIndex!uint.of(*first);
        }
        while (at.exists && links.ptr[at.value].awaited != awaited) {
            at = links.ptr[at.value].nextLack;
        }
        return at;
    }

    void await(Awaited awaited, ChunkSlot waiter, Registration registration) {
        keyed.cover(awaited.slot + 1);
        keyed.set(awaited.slot);
        MaybeIndex!uint held = linkOf(awaited, waiter);
        if (held.exists) {
            links.ptr[held.value].registration = registration;
        } else {
            uint index = cast(uint) links.length;
            if (free.length > 0) {
                index = free.ptr[free.length - 1];
                free.length -= 1;
            } else {
                links.append(WaitLink.init);
            }
            WaitLink made = WaitLink(awaited, waiter);
            made.registration = registration;
            const(uint)* head = heads.find(awaited);
            if (head !is null) {
                made.next = MaybeIndex!uint.of(*head);
                links.ptr[*head].previous = MaybeIndex!uint.of(index);
            }
            const(uint)* first = lackHeads.find(waiter);
            if (first !is null) {
                made.nextLack = MaybeIndex!uint.of(*first);
                links.ptr[*first].previousLack = MaybeIndex!uint.of(index);
            }
            links.ptr[index] = made;
            heads.insert(awaited, index);
            lackHeads.insert(waiter, index);
            count += 1;
        }
    }

    void drop(uint index) {
        free.append(index);
        count -= 1;
    }

    void take(Awaited awaited, ref Array!Woken waiters) {
        const(uint)* head = null;
        if (awaited.slot < keyed.count() && keyed.has(awaited.slot)) {
            head = heads.find(awaited);
        }
        if (head !is null) {
            MaybeIndex!uint at = MaybeIndex!uint.of(*head);
            heads.remove(awaited);
            while (at.exists) {
                WaitLink link = links.ptr[at.value];
                unlinkLack(link);
                drop(at.value);
                waiters.append(Woken(link.waiter, link.registration));
                at = link.next;
            }
        }
    }

    void forget(ChunkSlot waiter) {
        const(uint)* first = lackHeads.find(waiter);
        if (first !is null) {
            MaybeIndex!uint at = MaybeIndex!uint.of(*first);
            lackHeads.remove(waiter);
            while (at.exists) {
                WaitLink link = links.ptr[at.value];
                unlinkWaiter(link);
                drop(at.value);
                at = link.nextLack;
            }
        }
    }

    void unlinkWaiter(ref const WaitLink link) {
        if (link.previous.exists) {
            links.ptr[link.previous.value].next = link.next;
        } else if (link.next.exists) {
            heads.insert(link.awaited, link.next.value);
        } else {
            heads.remove(link.awaited);
        }
        if (link.next.exists) {
            links.ptr[link.next.value].previous = link.previous;
        }
    }

    void unlinkLack(ref const WaitLink link) {
        if (link.previousLack.exists) {
            links.ptr[link.previousLack.value].nextLack = link.nextLack;
        } else if (link.nextLack.exists) {
            lackHeads.insert(link.waiter, link.nextLack.value);
        } else {
            lackHeads.remove(link.waiter);
        }
        if (link.nextLack.exists) {
            links.ptr[link.nextLack.value].previousLack = link.previousLack;
        }
    }

    bool isAwaitingSinceMeshed(Awaited awaited, ChunkSlot waiter) const {
        MaybeIndex!uint link = linkOf(awaited, waiter);
        return link.exists && links.ptr[link.value].registration == Registration.meshed;
    }

    const(Woken)[] takeAll(uint slot) {
        forgotten.clear();
        foreach (part; 0 .. AWAITED_PARTS) {
            take(Awaited(slot, cast(ubyte) part), forgotten);
        }
        if (slot < keyed.count()) {
            keyed.clear(slot);
        }
        return forgotten.slice();
    }

    void release() {
        heads.release();
        lackHeads.release();
        links.release();
        free.release();
        count = 0;
        forgotten.release();
        woken.release();
        keyed.release();
        requeued = 0;
        requeuedBy[] = 0;
    }
}

struct ChunkStore {
    Slab!Chunk records;
    Slab!ChunkLight lights;
    Slab!(MaybeIndex!uint) blocks;
    FreeIndices freeBlocks;
    Array!ChunkSlot changed;
    Array!ChunkSlot restores;
    Array!ChunkSlot resolves;
    Array!uint buried;
    Array!ChunkSlot roomless;
    Array!ChunkSlot unringed;
    Array!ChunkSlot unlit;
    Array!ChunkSlot relit;
    Waits waits;
    size_t changedHead;
    uint blockCount;

    pragma(inline, true) MaybeIndex!uint blockOf(uint slot) const {
        return *blocks.at(slot);
    }

    bool has(uint slot) const {
        return blockOf(slot).exists;
    }

    pragma(inline, true) const(Chunk)* at(ChunkSlot chunk) const {
        MaybeIndex!uint block = blockOf(chunk.slot);
        if (block.exists) {
            return records.at(indexOf(block.value, chunk));
        } else {
            return &FRESH_CHUNK;
        }
    }

    Chunk* existing(ChunkSlot chunk) {
        return records.at(indexOf(blockOf(chunk.slot).value, chunk));
    }

    pragma(inline, true) const(ChunkLight)* lightAt(ChunkSlot chunk) const {
        MaybeIndex!uint block = blockOf(chunk.slot);
        if (block.exists) {
            return lights.at(indexOf(block.value, chunk));
        } else {
            return &UNLIT;
        }
    }

    ChunkLight* existingLight(ChunkSlot chunk) {
        return lights.at(indexOf(blockOf(chunk.slot).value, chunk));
    }

    void queueRoom(ChunkSlot chunk) {
        ChunkLight* light = existingLight(chunk);
        if (!light.marks.has(LightMark.roomQueued)) {
            light.marks.set(LightMark.roomQueued);
            roomless.append(chunk);
        }
    }

    void remeasureRoom(ChunkSlot chunk) {
        existingLight(chunk).marks.set(LightMark.roomLapsed);
        queueRoom(chunk);
    }

    void queueRing(ChunkSlot chunk) {
        ChunkLight* light = existingLight(chunk);
        if (light.isRingWanted()) {
            light.marks.set(LightMark.ringQueued);
            unringed.append(chunk);
        }
    }

    void queueLight(ChunkSlot chunk) {
        ChunkLight* light = existingLight(chunk);
        if (!light.marks.has(LightMark.lightQueued)) {
            light.marks.set(LightMark.lightQueued);
            unlit.append(chunk);
        }
    }

    void relight(ChunkSlot chunk) {
        existingLight(chunk).marks.set(LightMark.lightLapsed);
        queueLight(chunk);
    }

    bool isLightSettled() const {
        return buried.length == 0 && roomless.length == 0 && unringed.length == 0 && unlit.length == 0;
    }

    bool isLit() const {
        return isLightSettled() && relit.length == 0;
    }

    Chunk* writable(ChunkSlot chunk) {
        MaybeIndex!uint* block = blocks.at(chunk.slot);
        if (!block.exists) {
            if (!freeBlocks.isEmpty()) {
                *block = MaybeIndex!uint.of(freeBlocks.takeLowest());
            } else {
                *block = MaybeIndex!uint.of(blockCount);
                blockCount += 1;
                records.ensure(cast(size_t) blockCount * CORNER_COUNT);
                lights.ensure(cast(size_t) blockCount * CORNER_COUNT);
            }
        }
        return records.at(indexOf(block.value, chunk));
    }

    void releaseBlock(uint slot) {
        MaybeIndex!uint* block = blocks.at(slot);
        uint index = block.value;
        foreach (corner; 0 .. CORNER_COUNT) {
            Chunk* chunk = records.at(cast(size_t) index * CORNER_COUNT + corner);
            chunk.releaseVoxels();
            *chunk = Chunk.init;
            ChunkLight* light = lights.at(cast(size_t) index * CORNER_COUNT + corner);
            light.release();
            *light = ChunkLight.init;
        }
        freeBlocks.add(index);
        *block = MaybeIndex!uint.init;
        while (blockCount > 0 && freeBlocks.contains(blockCount - 1)) {
            freeBlocks.drop(blockCount - 1);
            blockCount -= 1;
        }
        records.trim(cast(size_t) blockCount * CORNER_COUNT);
        records.note(index, CORNER_COUNT);
        lights.trim(cast(size_t) blockCount * CORNER_COUNT);
        lights.note(index, CORNER_COUNT);
    }

    void discardFreed(ref uint calls) {
        records.discardNoted(freeBlocks, blockCount, CORNER_COUNT, calls);
        lights.discardNoted(freeBlocks, blockCount, CORNER_COUNT, calls);
    }

    void queue(ChunkSlot chunk) {
        writable(chunk).markQueued();
        writable(chunk).unmarkFineWaiting();
        changed.append(chunk);
    }

    void queueFirst(ChunkSlot chunk) {
        if (changedHead > 0) {
            writable(chunk).markQueued();
            writable(chunk).unmarkFineWaiting();
            changedHead -= 1;
            changed.ptr[changedHead] = chunk;
        } else {
            queue(chunk);
        }
    }

    const(ChunkSlot)[] pending() const {
        return changed.slice()[changedHead .. $];
    }

    bool hasChanges() const {
        return changedHead < changed.length;
    }

    ChunkSlot takeChanged() {
        ChunkSlot taken = changed.ptr[changedHead];
        changedHead += 1;
        if (has(taken.slot)) {
            existing(taken).unmarkQueued();
        }
        if (changedHead == changed.length) {
            changed.clear();
            changedHead = 0;
        }
        return taken;
    }

    void release() {
        foreach (index; 0 .. cast(size_t) blockCount * CORNER_COUNT) {
            records.at(index).releaseVoxels();
            lights.at(index).release();
        }
        records.release();
        lights.release();
        blocks.release();
        freeBlocks.release();
        changed.release();
        restores.release();
        resolves.release();
        buried.release();
        roomless.release();
        unringed.release();
        unlit.release();
        relit.release();
        waits.release();
        changedHead = 0;
        blockCount = 0;
    }
}

pragma(inline, true) size_t indexOf(uint block, ChunkSlot chunk) {
    return cast(size_t) block * CORNER_COUNT + chunk.corner;
}
