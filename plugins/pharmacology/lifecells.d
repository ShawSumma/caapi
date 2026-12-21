module plugins.pharmacology.lifecells;

import base.maybe : Maybe, MaybeIndex;
import base.units : Time;
import base.vector3 : Vec3;
import client.world : Placement;
import common.edits : BlockRecord, ChunkEdits, RecordTag;
import common.graph : Graph;
import common.neighbors : isInside;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, cellIndex;
import common.worldgen.horospheres : Fill, Grounds, ensureGrounds;
import common.worldgen.palette : Palette, isGroundForPlant;
import contract.material : Material;
import geometry.cube : Axis, Direction, Sign;
import plugins.game.around : BlockSpot, coordsOfBlock;
import plugins.game.game : Game, Held;

enum Walk : ubyte {
    on,
    stopped,
}

struct NodeGrounds {
    MaybeIndex!uint slot;
    Grounds grounds;

    ref const(Grounds) of(ref Game game, uint wanted) return {
        if (slot != MaybeIndex!uint.of(wanted)) {
            grounds = game.world.graph.view.ensureGrounds(wanted);
            slot = MaybeIndex!uint.of(wanted);
        }
        return grounds;
    }
}

Maybe!Time recordAgeOf(ref Game game, ChunkId chunk, uint cell, RecordTag tag, float pace) {
    BlockRecord* record = game.world.graph.edits.recordAt(chunk, cell);
    if (record !is null && record.tag == tag) {
        return Maybe!Time.of((game.time - record.placed) * pace);
    } else {
        return Maybe!Time.init;
    }
}

bool isEditedCell(const(ChunkEdits)* edits, uint cell) {
    size_t index = 0;
    if (edits !is null) {
        while (index < edits.cells.length && edits.cells.ptr[index].cell != cell) {
            index += 1;
        }
        return index < edits.cells.length;
    } else {
        return false;
    }
}

Direction downOfRising(int rising) {
    if (rising % 2 == 1) {
        return Direction(cast(Axis)(rising / 2), Sign.minus);
    } else {
        return Direction(cast(Axis)(rising / 2), Sign.plus);
    }
}

Direction upOfRising(int rising) {
    if (rising % 2 == 1) {
        return Direction(cast(Axis)(rising / 2), Sign.plus);
    } else {
        return Direction(cast(Axis)(rising / 2), Sign.minus);
    }
}

Vec3!int coordsOf(ubyte dimension, uint cell) {
    return Vec3!int(cell % dimension, cell / dimension % dimension, cell / (dimension * dimension));
}

uint cellAt(ubyte dimension, Vec3!int at) {
    return cast(uint) cellIndex(dimension, at.x, at.y, at.z);
}

Maybe!int risingOf(ref const Game game, ref const Grounds grounds, ChunkSlot slot, Vec3!int at) {
    uint index = 0;
    while (index < grounds.count && grounds.items[index].fill != Fill.terrain) {
        index += 1;
    }
    if (index < grounds.count) {
        return Maybe!int.of(grounds.items[index].surface.risingNeighbor(slot.corner, game.world.graph.layout, at));
    } else {
        return Maybe!int.init;
    }
}

Maybe!int risingAt(ref Game game, ref NodeGrounds known, Placement at) {
    uint slot = game.world.graph.slotOf(at.chunk.node).value;
    return risingOf(game, known.of(game, slot), ChunkSlot(slot, at.chunk.corner), Vec3!int(at.coords.x, at.coords.y, at.coords.z));
}

Maybe!Placement besideAlong(ref Game game, ref NodeGrounds known, Placement at, Direction function(int rising) way) {
    Maybe!int rising = risingAt(game, known, at);
    if (!rising.exists) {
        return Maybe!Placement.init;
    } else {
        Maybe!Held next = game.heldBeside(at, way(rising.value));
        if (next.exists) {
            return Maybe!Placement.of(next.value.at);
        } else {
            return Maybe!Placement.init;
        }
    }
}

Vec3!int stepped(Vec3!int at, Direction way) {
    Vec3!int moved = at;
    moved[way.axis] += cast(int) way.sign;
    return moved;
}

bool isGroundIn(ref const Palette palette, ubyte dimension, const(Material)[] cells, Vec3!int at, Material species) {
    return isInside(dimension, at) && palette.isGroundForPlant(species, cells[cellAt(dimension, at)]);
}

bool isLayeredChunk(ref const Game game, ChunkId chunk) {
    const(Graph)* graph = &game.world.graph;
    if (!graph.slotOf(chunk.node).exists) {
        return false;
    } else {
        const(Chunk)* held = graph.chunks.at(ChunkSlot(graph.slotOf(chunk.node).value, chunk.corner));
        return held.state == ChunkState.populated && held.isLayered;
    }
}

Placement placementOf(ref const Game game, ChunkId chunk, uint cell) {
    return Placement(chunk, coordsOfBlock(game, BlockSpot(chunk, cell)));
}
