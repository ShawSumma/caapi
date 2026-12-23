module common.edits;

import base.array : Array;
import base.hashmap : HashMap;
import base.maybe : Maybe;
import base.units : Time;
import common.node : Chunk, ChunkId;
import common.worldgen.lineage : Heft, Lineage;
import contract.material : Material;

struct CellEdit {
    uint cell;
    Material material;
    Maybe!Material was;
}

struct RecordTag {
    ubyte id;
}

struct BlockRecord {
    Lineage lineage;
    Time placed;
    uint cell;
    RecordTag tag;
    Heft bred;
}

struct ChunkEdits {
    Array!CellEdit cells;
    Array!BlockRecord records;

    void keep(BlockRecord record) {
        drop(record.cell);
        records.append(record);
    }

    size_t indexOfRecord(uint cell) const {
        size_t index = 0;
        while (index < records.length && records.ptr[index].cell != cell) {
            index += 1;
        }
        return index;
    }

    size_t placeOfCell(uint cell) const {
        size_t first = 0;
        size_t last = cells.length;
        while (first < last) {
            size_t middle = (first + last) / 2;
            if (cells.ptr[middle].cell < cell) {
                first = middle + 1;
            } else {
                last = middle;
            }
        }
        return first;
    }

    bool hasCell(uint cell) const {
        size_t index = placeOfCell(cell);
        return index < cells.length && cells.ptr[index].cell == cell;
    }

    void drop(uint cell) {
        size_t index = indexOfRecord(cell);
        if (index < records.length) {
            records.ptr[index] = records.ptr[records.length - 1];
            records.length -= 1;
        }
    }

    void unset(uint cell) {
        if (hasCell(cell)) {
            foreach (index; placeOfCell(cell) + 1 .. cells.length) {
                cells.ptr[index - 1] = cells.ptr[index];
            }
            cells.length -= 1;
        }
    }

    void set(uint cell, Material material, Maybe!Material was) {
        size_t place = placeOfCell(cell);
        if (hasCell(cell)) {
            cells.ptr[place].material = material;
        } else {
            CellEdit made = CellEdit(cell, material, was);
            cells.append(made);
            foreach_reverse (index; place + 1 .. cells.length) {
                cells.ptr[index] = cells.ptr[index - 1];
            }
            cells.ptr[place] = made;
        }
    }
}

struct EditStore {
    HashMap!(ChunkId, ChunkEdits) chunks;
    size_t cellCount;
    uint revision;

    ChunkEdits* ensure(ChunkId chunk) {
        ChunkEdits* found = chunks.find(chunk);
        if (found is null) {
            chunks.insert(chunk, ChunkEdits.init);
            found = chunks.find(chunk);
        }
        return found;
    }

    void record(ChunkId chunk, uint cell, Material material, Maybe!Material was) {
        ChunkEdits* found = ensure(chunk);
        size_t before = found.cells.length;
        found.set(cell, material, was);
        cellCount += found.cells.length - before;
        revision += 1;
    }

    void unrecord(ChunkId chunk, uint cell) {
        ChunkEdits* found = chunks.find(chunk);
        if (found !is null) {
            size_t before = found.cells.length;
            found.unset(cell);
            cellCount -= before - found.cells.length;
            revision += 1;
        }
    }

    void keepRecord(ChunkId chunk, BlockRecord record) {
        ensure(chunk).keep(record);
    }

    void dropRecord(ChunkId chunk, uint cell) {
        ChunkEdits* found = chunks.find(chunk);
        if (found !is null) {
            found.drop(cell);
        }
    }

    const(ChunkEdits)* editsOf(ChunkId chunk) const {
        return chunks.find(chunk);
    }

    BlockRecord* recordAt(ChunkId chunk, uint cell) {
        ChunkEdits* found = chunks.find(chunk);
        if (found is null) {
            return null;
        } else {
            size_t index = found.indexOfRecord(cell);
            if (index < found.records.length) {
                return &found.records.ptr[index];
            } else {
                return null;
            }
        }
    }

    void release() {
        foreach (ref const chunk, ref edits; chunks) {
            edits.cells.release();
            edits.records.release();
        }
        chunks.release();
        cellCount = 0;
        revision += 1;
    }
}

void applyEdits(ref ChunkEdits edits, Chunk* chunk, ubyte dimension) {
    Material[] cells = chunk.denseVoxels(dimension);
    foreach (ref edit; edits.cells.slice()) {
        edit.was = Maybe!Material.of(cells[edit.cell]);
        cells[edit.cell] = edit.material;
    }
    chunk.markEdited();
}
