module common.neighbors;

import core.stdc.stdlib : calloc, free;
import core.stdc.string : memset;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import common.graph : Graph, NodeId;
import common.material : glowing, has, isOccluding, isSeeThrough, isShownAgainst;
import common.node : Awaited, Chunk, ChunkId, ChunkSlot, ChunkState, Glow, Occupancy, Voxels, cellIndex;
import geometry.cube : AXIS_COUNT, Axis, AxisMap, DIRECTIONS, Direction, Sign, beyondBoundary, boundaryOf;
import geometry.honeycomb : CORNER_COUNT, Corner, across, axisMaps, faces;
import plugins.api.api : Material;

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

Maybe!ChunkSlot chunkNeighborSlot(ref const Graph graph, ChunkSlot chunk, Direction direction) {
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

AxisMap neighborAxisMap(Corner corner, Direction direction) {
    if (direction.sign == Sign.plus) {
        return corner.axisMaps[direction.axis];
    } else {
        return AxisMap.init;
    }
}

Vec3!int acrossBorder(ubyte dimension, Corner corner, Vec3!int cell, Direction direction) {
    Vec3!int moved = cell;
    moved[direction.axis] = boundaryOf(dimension, direction.sign);
    return neighborAxisMap(corner, direction).apply(moved);
}

Direction borderCrossed(Vec3!int cell, size_t axis) {
    if (cell[axis] < 0) {
        return Direction(cast(Axis) axis, Sign.minus);
    } else {
        return Direction(cast(Axis) axis, Sign.plus);
    }
}

bool isOutside(ubyte dimension, int coordinate) {
    return coordinate < 0 || coordinate >= dimension;
}

bool isInside(ubyte dimension, Vec3!int cell) {
    return !isOutside(dimension, cell.x) && !isOutside(dimension, cell.y) && !isOutside(dimension, cell.z);
}

size_t indexIn(ubyte dimension, Vec3!int cell) {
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

void touchChunksBeside(ref const Graph graph, ChunkSlot chunk, ref Array!ChunkSlot holders) {
    ubyte dimension = graph.layout.dimension;
    foreach (z; -1 .. 2) {
        foreach (y; -1 .. 2) {
            foreach (x; -1 .. 2) {
                Vec3!int cell = Vec3!int(justBeside(dimension, x), justBeside(dimension, y), justBeside(dimension, z));
                foreach (order; 0 .. hopOrdersOf(dimension, cell)) {
                    Lacking lacking;
                    Maybe!DeepCell beside = graph.deepCell(chunk, cell, order, lacking);
                    if (beside.exists && beside.value.chunk != chunk) {
                        holders.append(beside.value.chunk);
                    }
                }
            }
        }
    }
}

bool hasGlowAround(ref const Graph graph, ChunkSlot chunk) {
    ubyte dimension = graph.layout.dimension;
    foreach (z; -1 .. 2) {
        foreach (y; -1 .. 2) {
            foreach (x; -1 .. 2) {
                Vec3!int cell = Vec3!int(justBeside(dimension, x), justBeside(dimension, y), justBeside(dimension, z));
                foreach (order; 0 .. hopOrdersOf(dimension, cell)) {
                    Lacking lacking;
                    Maybe!DeepCell beside = graph.deepCell(chunk, cell, order, lacking);
                    if (beside.exists && beside.value.chunk != chunk && graph.chunks.at(beside.value.chunk).isGlowing) {
                        return true;
                    }
                }
            }
        }
    }
    return false;
}

Glow glowOf(const(Voxels) voxels, ubyte dimension) {
    if (voxels.isUniform()) {
        if (glowing.has(voxels.fill)) {
            return Glow.shown;
        } else {
            return Glow.none;
        }
    } else {
        foreach (material; voxels.cells(dimension)) {
            if (glowing.has(material)) {
                return Glow.shown;
            }
        }
        return Glow.none;
    }
}

enum Neighbourhood : ubyte {
    whole,
    partial,
}

enum size_t VISIT_SLOTS = 1 << 12;

struct VisitSet {
    Array!ChunkSlot list;
    ulong* table;
    size_t capacity;

    void add(ChunkSlot chunk) {
        if (table is null) {
            grow(VISIT_SLOTS);
        } else if ((list.length + 1) * 2 > capacity) {
            grow(capacity * 2);
        }
        if (insert(chunk)) {
            list.append(chunk);
        }
    }

    bool insert(ChunkSlot chunk) {
        ulong key = (cast(ulong) chunk.slot + 1) << 8 | chunk.corner;
        size_t at = SplitMix(key).next() & (capacity - 1);
        while (table[at] != 0 && table[at] != key) {
            at = (at + 1) & (capacity - 1);
        }
        if (table[at] == 0) {
            table[at] = key;
            return true;
        } else {
            return false;
        }
    }

    void grow(size_t size) {
        free(table);
        table = cast(ulong*) calloc(size, ulong.sizeof);
        capacity = size;
        foreach (held; list.slice()) {
            insert(held);
        }
    }

    void clear() {
        if (list.length > 0) {
            memset(table, 0, capacity * ulong.sizeof);
            list.clear();
        }
    }

    void release() {
        free(table);
        table = null;
        capacity = 0;
        list.release();
    }
}

struct Lacking {
    Array!Awaited* awaited;
    Neighbourhood read;
    VisitSet* visited;

    void visit(ChunkSlot chunk) {
        if (visited !is null) {
            visited.add(chunk);
        }
    }

    void note(Awaited missing) {
        read = Neighbourhood.partial;
        if (awaited !is null && !isNoted(missing)) {
            awaited.append(missing);
        }
    }

    bool isNoted(Awaited missing) const {
        foreach (held; awaited.slice()) {
            if (held == missing) {
                return true;
            }
        }
        return false;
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
        return isOccluding(graph.chunks.at(chunk).voxels.at(indexIn(dimension, cell)));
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
    if (own.state != ChunkState.populated || own.voxels.isOpaqueFill()) {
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
        return isShownAgainst(graph.chunks.at(neighbor.value).voxels.fill, fill);
    } else {
        return true;
    }
}

bool isBorderingVoid(ref const Graph graph, ChunkSlot chunk) {
    foreach (direction; DIRECTIONS) {
        Maybe!ChunkSlot neighbor = graph.chunkNeighborSlot(chunk, direction);
        if (neighbor.exists && graph.chunks.at(neighbor.value).state == ChunkState.populated && graph.showsVoidAcross(chunk, direction, graph.chunks.at(neighbor.value))) {
            return true;
        }
    }
    return false;
}

bool showsVoidAcross(ref const Graph graph, ChunkSlot chunk, Direction direction, const(Chunk)* other) {
    if (other.voxels.isUniform()) {
        return isSeeThrough(other.voxels.fill);
    } else {
        ubyte dimension = graph.layout.dimension;
        size_t u = (direction.axis + 1) % AXIS_COUNT;
        size_t v = (direction.axis + 2) % AXIS_COUNT;
        Vec3!int cell;
        cell[direction.axis] = beyondBoundary(dimension, direction.sign);
        foreach (j; 0 .. dimension) {
            foreach (i; 0 .. dimension) {
                cell[u] = i;
                cell[v] = j;
                if (isSeeThrough(other.voxels.at(indexIn(dimension, acrossBorder(dimension, chunk.corner, cell, direction))))) {
                    return true;
                }
            }
        }
        return false;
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
    ubyte dimension = graph.layout.dimension;
    Vec3!int outward;
    uint borderAxes = 0;
    foreach (axis; 0 .. AXIS_COUNT) {
        if (cell[axis] == 0) {
            outward[axis] = beyondBoundary(dimension, Sign.minus);
            borderAxes |= 1u << axis;
        } else if (cell[axis] == dimension - 1) {
            outward[axis] = beyondBoundary(dimension, Sign.plus);
            borderAxes |= 1u << axis;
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
    int last = graph.layout.dimension - 1;
    foreach (corner; 0 .. 2 ^^ AXIS_COUNT) {
        Vec3!int cell;
        foreach (axis; 0 .. AXIS_COUNT) {
            if ((corner & (1u << axis)) != 0) {
                cell[axis] = last;
            }
        }
        graph.touchChunksReading(chunk, cell, holders);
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
