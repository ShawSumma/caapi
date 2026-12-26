module common.cells;

import base.array : Array;
import base.hashmap : HashMap;
import common.node : ChunkId;

struct CellEntry(T) {
    uint cell;
    T held;
}

struct CellStore(T) {
    HashMap!(ChunkId, Array!(CellEntry!T)) chunks;
    uint total;

    const(T)* at(ChunkId chunk, uint cell) const {
        const(Array!(CellEntry!T))* entries = chunks.find(chunk);
        if (entries is null) {
            return null;
        } else {
            size_t index = indexOf(*entries, cell);
            if (index < entries.length) {
                return &entries.ptr[index].held;
            } else {
                return null;
            }
        }
    }

    void put(ChunkId chunk, uint cell, T held) {
        drop(chunk, cell);
        if (chunks.find(chunk) is null) {
            chunks.insert(chunk, Array!(CellEntry!T).init);
        }
        chunks.find(chunk).append(CellEntry!T(cell, held));
        total += 1;
    }

    void drop(ChunkId chunk, uint cell) {
        Array!(CellEntry!T)* entries = chunks.find(chunk);
        if (entries !is null) {
            size_t index = indexOf(*entries, cell);
            if (index < entries.length) {
                entries.ptr[index] = entries.ptr[entries.length - 1];
                entries.length -= 1;
                total -= 1;
            }
        }
    }

    void release() {
        foreach (ref const chunk, ref entries; chunks) {
            entries.release();
        }
        chunks.release();
        total = 0;
    }
}

size_t indexOf(T)(ref const Array!(CellEntry!T) entries, uint cell) {
    size_t index = 0;
    while (index < entries.length && entries.ptr[index].cell != cell) {
        index += 1;
    }
    return index;
}
