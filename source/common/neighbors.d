module common.neighbors;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.vector3 : Vec3;
import common.graph : Graph, NodeId;
import common.material : isOccluding, isSeeThrough, isShownAgainst;
import common.node : Awaited, Chunk, ChunkId, ChunkSlot, ChunkState, Occupancy, cellIndex;
import contract.material : Material;
import geometry.cube : AXIS_COUNT, Axis, AxisMap, DIRECTIONS, Direction, Sign, beyondBoundary, boundaryOf;
import geometry.honeycomb : CORNER_COUNT, Corner, across, axisMaps, faces;

enum uint EVERY_SIDE = (1 << DIRECTIONS.length) - 1;

struct CellHop {
    Maybe!ChunkSlot chunk;
    Vec3!int cell;
    ChunkState state;

    bool isPopulated() const {
        return state == ChunkState.populated;
    }
}

Maybe!ChunkId chunkNeighborId(ref const Graph graph, ChunkId chunk, Direction direction) {
    if (direction.sign == Sign.plus) {
        return Maybe!ChunkId.of(ChunkId(chunk.node, chunk.corner.across[direction.axis]));
    } else {
        Maybe!NodeId neighbor = graph.neighbor(chunk.node, chunk.corner.faces[direction.axis]);
        if (neighbor.exists) {
            return Maybe!ChunkId.of(ChunkId(neighbor.value, chunk.corner));
        } else {
            return Maybe!ChunkId.init;
        }
    }
}

pragma(inline, true) Maybe!ChunkSlot chunkNeighborSlot(ref const Graph graph, ChunkSlot chunk, Direction direction) {
    if (direction.sign == Sign.plus) {
        return Maybe!ChunkSlot.of(ChunkSlot(chunk.slot, chunk.corner.across[direction.axis]));
    } else {
        MaybeIndex!uint neighbor = graph.neighborSlot(chunk.slot, chunk.corner.faces[direction.axis]);
        if (neighbor.exists) {
            return Maybe!ChunkSlot.of(ChunkSlot(neighbor.value, chunk.corner));
        } else {
            return Maybe!ChunkSlot.init;
        }
    }
}

pragma(inline, true) AxisMap neighborAxisMap(Corner corner, Direction direction) {
    if (direction.sign == Sign.plus) {
        return corner.axisMaps[direction.axis];
    } else {
        return AxisMap.init;
    }
}

pragma(inline, true) Vec3!int acrossBorder(ubyte dimension, Corner corner, Vec3!int cell, Direction direction) {
    Vec3!int moved = cell;
    moved[direction.axis] = boundaryOf(dimension, direction.sign);
    return neighborAxisMap(corner, direction).apply(moved);
}

pragma(inline, true) Direction borderCrossed(Vec3!int cell, size_t axis) {
    if (cell[axis] < 0) {
        return Direction(cast(Axis) axis, Sign.minus);
    } else {
        return Direction(cast(Axis) axis, Sign.plus);
    }
}

pragma(inline, true) bool isOutside(ubyte dimension, int coordinate) {
    return coordinate < 0 || coordinate >= dimension;
}

pragma(inline, true) bool isInside(ubyte dimension, Vec3!int cell) {
    return !isOutside(dimension, cell.x) && !isOutside(dimension, cell.y) && !isOutside(dimension, cell.z);
}

pragma(inline, true) size_t indexIn(ubyte dimension, Vec3!int cell) {
    return cellIndex(dimension, cell.x, cell.y, cell.z);
}

CellHop hopCell(ref const Graph graph, ChunkSlot chunk, Vec3!int cell, size_t axis) {
    ubyte dimension = graph.layout.dimension;
    Direction direction = borderCrossed(cell, axis);
    Maybe!ChunkSlot neighbor = graph.chunkNeighborSlot(chunk, direction);
    if (neighbor.exists) {
        return CellHop(neighbor, acrossBorder(dimension, chunk.corner, cell, direction), graph.chunks.at(neighbor.value).state);
    } else {
        return CellHop(neighbor, cell, ChunkState.fresh);
    }
}

Material materialNear(ref const Graph graph, ChunkSlot chunk, Vec3!int cell, ref Lacking lacking) {
    ubyte dimension = graph.layout.dimension;
    if (isInside(dimension, cell)) {
        return graph.chunks.at(chunk).voxels.at(indexIn(dimension, cell));
    } else {
        uint axis = 0;
        while (!isOutside(dimension, cell[axis])) {
            axis += 1;
        }
        CellHop hop = graph.hopCell(chunk, cell, axis);
        if (hop.isPopulated) {
            return graph.chunks.at(hop.chunk.value).voxels.at(indexIn(dimension, hop.cell));
        } else {
            lacking.noteHop(chunk, borderCrossed(cell, axis), hop.chunk);
            return Material.none;
        }
    }
}

struct DeepCell {
    ChunkSlot chunk;
    Vec3!int cell;
}

int mirrored(ubyte dimension, int coordinate) {
    if (coordinate < 0) {
        return -1 - coordinate;
    } else {
        return 2 * dimension - 1 - coordinate;
    }
}

enum uint HOP_ORDER_COUNT = 6;
immutable size_t[AXIS_COUNT][HOP_ORDER_COUNT] HOP_ORDERS = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]];

uint outsideAxes(ubyte dimension, Vec3!int cell) {
    uint outside = 0;
    foreach (axis; 0 .. AXIS_COUNT) {
        if (isOutside(dimension, cell[axis])) {
            outside += 1;
        }
    }
    return outside;
}

uint hopOrdersOf(ubyte dimension, Vec3!int cell) {
    if (outsideAxes(dimension, cell) > 1) {
        return HOP_ORDER_COUNT;
    } else {
        return 1;
    }
}

Maybe!DeepCell deepCell(ref const Graph graph, ChunkSlot chunk, Vec3!int cell, uint order, ref Lacking lacking) {
    ubyte dimension = graph.layout.dimension;
    DeepCell at = DeepCell(chunk, cell);
    Maybe!ChunkSlot reached = Maybe!ChunkSlot.of(chunk);
    while (reached.exists && !isInside(dimension, at.cell)) {
        size_t tried = 0;
        while (!isOutside(dimension, at.cell[HOP_ORDERS[order][tried]])) {
            tried += 1;
        }
        size_t axis = HOP_ORDERS[order][tried];
        Direction direction = borderCrossed(at.cell, axis);
        reached = graph.chunkNeighborSlot(at.chunk, direction);
        if (reached.exists) {
            Vec3!int moved = at.cell;
            moved[axis] = mirrored(dimension, at.cell[axis]);
            at = DeepCell(reached.value, neighborAxisMap(at.chunk.corner, direction).apply(moved));
        } else {
            lacking.noteHop(at.chunk, direction, reached);
        }
    }
    if (reached.exists && graph.chunks.at(at.chunk).state == ChunkState.populated) {
        return Maybe!DeepCell.of(at);
    } else if (reached.exists) {
        lacking.note(awaitedChunk(at.chunk));
        return Maybe!DeepCell.init;
    } else {
        return Maybe!DeepCell.init;
    }
}

int justBeside(ubyte dimension, int side) {
    if (side < 0) {
        return beyondBoundary(dimension, Sign.minus);
    } else if (side == 0) {
        return 0;
    } else {
        return beyondBoundary(dimension, Sign.plus);
    }
}

enum Neighborhood : ubyte {
    whole,
    partial,
}

struct Lacking {
    Array!Awaited* awaited;
    Neighborhood read;

    void note(Awaited missing) {
        read = Neighborhood.partial;
        if (awaited !is null && !isNoted(missing)) {
            awaited.append(missing);
        }
    }

    bool isNoted(Awaited missing) const {
        size_t index = 0;
        while (index < awaited.length && awaited.ptr[index] != missing) {
            index += 1;
        }
        return index < awaited.length;
    }

    void noteHop(ChunkSlot from, Direction direction, Maybe!ChunkSlot reached) {
        if (reached.exists) {
            note(awaitedChunk(reached.value));
        } else {
            note(Awaited(from.slot, cast(ubyte)(CORNER_COUNT + from.corner.faces[direction.axis])));
        }
    }
}

Awaited awaitedChunk(ChunkSlot chunk) {
    return Awaited(chunk.slot, cast(ubyte) chunk.corner);
}

bool isOccupiedAcross(ref const Graph graph, ChunkSlot chunk, Vec3!int cell, size_t axis, ref Lacking lacking) {
    if (isOutside(graph.layout.dimension, cell[axis])) {
        CellHop hop = graph.hopCell(chunk, cell, axis);
        if (hop.isPopulated) {
            return graph.isCellOccupied(hop.chunk.value, hop.cell, lacking);
        } else {
            lacking.noteHop(chunk, borderCrossed(cell, axis), hop.chunk);
            return !hop.chunk.exists || isAssumedOccupied(graph.chunks.at(hop.chunk.value).predicted);
        }
    } else {
        return false;
    }
}

bool isCellOccupied(ref const Graph graph, ChunkSlot chunk, Vec3!int cell, ref Lacking lacking) {
    ubyte dimension = graph.layout.dimension;
    if (isInside(dimension, cell)) {
        return graph.materials().isOccluding(graph.chunks.at(chunk).voxels.at(indexIn(dimension, cell)));
    } else {
        uint axis = 0;
        while (axis < AXIS_COUNT && !graph.isOccupiedAcross(chunk, cell, axis, lacking)) {
            axis += 1;
        }
        return axis < AXIS_COUNT;
    }
}

bool isAssumedOccupied(Occupancy predicted) {
    return predicted != Occupancy.empty;
}

bool isPredictionContradicted(ref const Chunk chunk) {
    if (chunk.voxels.isUniform()) {
        return !chunk.voxels.isFilledWith(Material.none) != isAssumedOccupied(chunk.predicted);
    } else {
        return true;
    }
}

bool needsMesh(ref const Graph graph, ChunkSlot chunk) {
    const(Chunk)* own = graph.chunks.at(chunk);
    if (own.state != ChunkState.populated || own.voxels.isOpaqueFill(graph.materials())) {
        return false;
    } else if (!own.voxels.isUniform()) {
        return true;
    } else {
        uint direction = 0;
        while (direction < DIRECTIONS.length && !graph.showsAgainst(chunk, DIRECTIONS[direction], own.voxels.fill)) {
            direction += 1;
        }
        return direction < DIRECTIONS.length;
    }
}

bool showsAgainst(ref const Graph graph, ChunkSlot chunk, Direction direction, Material fill) {
    Maybe!ChunkSlot neighbor = graph.chunkNeighborSlot(chunk, direction);
    if (!neighbor.exists || graph.chunks.at(neighbor.value).state != ChunkState.populated) {
        return false;
    } else if (graph.chunks.at(neighbor.value).voxels.isUniform()) {
        return graph.materials().isShownAgainst(graph.chunks.at(neighbor.value).voxels.fill, fill);
    } else {
        return true;
    }
}

bool isBorderingVoid(ref const Graph graph, ChunkSlot chunk) {
    uint side = 0;
    while (side < DIRECTIONS.length && !graph.isVoidBeside(chunk, DIRECTIONS[side])) {
        side += 1;
    }
    return side < DIRECTIONS.length;
}

bool isVoidBeside(ref const Graph graph, ChunkSlot chunk, Direction direction) {
    Maybe!ChunkSlot neighbor = graph.chunkNeighborSlot(chunk, direction);
    return neighbor.exists && graph.chunks.at(neighbor.value).state == ChunkState.populated && graph.showsVoidAcross(chunk, direction, graph.chunks.at(neighbor.value));
}

bool showsVoidAcross(ref const Graph graph, ChunkSlot chunk, Direction direction, const(Chunk)* other) {
    if (other.voxels.isUniform()) {
        return graph.materials().isSeeThrough(other.voxels.fill);
    } else {
        ubyte dimension = graph.layout.dimension;
        size_t u = (direction.axis + 1) % AXIS_COUNT;
        size_t v = (direction.axis + 2) % AXIS_COUNT;
        Vec3!int cell;
        cell[direction.axis] = beyondBoundary(dimension, direction.sign);
        int count = dimension * dimension;
        int index = 0;
        bool shown = false;
        while (index < count && !shown) {
            cell[u] = index % dimension;
            cell[v] = index / dimension;
            shown = graph.materials().isSeeThrough(other.voxels.at(indexIn(dimension, acrossBorder(dimension, chunk.corner, cell, direction))));
            index += 1;
        }
        return shown;
    }
}

void touchHolders(ref const Graph graph, ChunkSlot chunk, Vec3!int cell, ref Array!ChunkSlot holders) {
    ubyte dimension = graph.layout.dimension;
    if (isInside(dimension, cell)) {
        holders.append(chunk);
    } else {
        foreach (axis; 0 .. AXIS_COUNT) {
            if (isOutside(dimension, cell[axis])) {
                CellHop hop = graph.hopCell(chunk, cell, axis);
                if (hop.isPopulated) {
                    graph.touchHolders(hop.chunk.value, hop.cell, holders);
                }
            }
        }
    }
}

void touchChunksReading(ref const Graph graph, ChunkSlot chunk, Vec3!int cell, ref Array!ChunkSlot holders) {
    graph.touchCellPast(chunk, cell, EVERY_SIDE, holders);
}

void touchCellPast(ref const Graph graph, ChunkSlot chunk, Vec3!int cell, uint sides, ref Array!ChunkSlot holders) {
    ubyte dimension = graph.layout.dimension;
    Vec3!int outward;
    uint borderAxes = 0;
    foreach (side, direction; DIRECTIONS) {
        if (cell[direction.axis] == boundaryOf(dimension, direction.sign) && (sides & (1u << side)) != 0) {
            outward[direction.axis] = beyondBoundary(dimension, direction.sign);
            borderAxes |= 1u << direction.axis;
        }
    }
    foreach (subset; 1 .. 2 ^^ AXIS_COUNT) {
        if ((subset & borderAxes) == subset) {
            Vec3!int pushed = cell;
            foreach (axis; 0 .. AXIS_COUNT) {
                if ((subset & (1u << axis)) != 0) {
                    pushed[axis] = outward[axis];
                }
            }
            graph.touchHolders(chunk, pushed, holders);
        }
    }
}

void touchChunksAround(ref const Graph graph, ChunkSlot chunk, ref Array!ChunkSlot holders) {
    graph.touchChunksPast(chunk, EVERY_SIDE, holders);
}

void touchChunksPast(ref const Graph graph, ChunkSlot chunk, uint sides, ref Array!ChunkSlot holders) {
    int last = graph.layout.dimension - 1;
    foreach (corner; 0 .. 2 ^^ AXIS_COUNT) {
        Vec3!int cell;
        foreach (axis; 0 .. AXIS_COUNT) {
            if ((corner & (1u << axis)) != 0) {
                cell[axis] = last;
            }
        }
        graph.touchCellPast(chunk, cell, sides, holders);
    }
}

void touchChunksSurrounding(ref const Graph graph, ChunkSlot chunk, ref Array!ChunkSlot holders) {
    graph.touchChunksAround(chunk, holders);
    foreach (direction; DIRECTIONS) {
        Maybe!ChunkSlot neighbor = graph.chunkNeighborSlot(chunk, direction);
        if (neighbor.exists && graph.chunks.at(neighbor.value).state == ChunkState.populated) {
            holders.append(neighbor.value);
            graph.touchChunksAround(neighbor.value, holders);
        }
    }
}
