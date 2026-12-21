module client.lenses;

import base.array : Array;
import base.maybe : Maybe;
import common.edits : ChunkEdits, EditStore;
import common.node : ChunkId;
import common.perception : Lenses, isLens;
import contract.material : Material;

struct PlacedLens {
    ChunkId chunk;
    uint cell;
    Material material;
}

struct PlacedLenses {
    Array!PlacedLens placed;
    Maybe!uint revision;

    void refresh(ref const Lenses lenses, ref const EditStore edits) {
        if (!revision.exists || revision.value != edits.revision) {
            placed.clear();
            foreach (ref const chunk, ref const changed; edits.chunks) {
                foreach (edit; changed.cells.slice()) {
                    if (lenses.isLens(edit.material)) {
                        placed.append(PlacedLens(chunk, edit.cell, edit.material));
                    }
                }
            }
            revision = Maybe!uint.of(edits.revision);
        }
    }

    void release() {
        placed.release();
    }
}
