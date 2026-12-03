module client.meshing;

import core.stdc.stdlib : free, malloc;
import core.stdc.string : memcpy;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import client.detail : DetailSampler, DetailZone, FaceDetail;
import client.marks : MARK_SIDES, columnOfJoins;
import common.graph : Graph;
import common.material : has, isHidden, isMarkJoined, isOccluding, isSeeThrough, isShownAgainst, marked;
import common.neighbors : CellHop, acrossBorder, chunkNeighborSlot, hopCell, indexIn, isCellOccupied, isOutside, materialNear;
import common.node : Chunk, ChunkSlot, ChunkState, cellIndex;
import geometry.cube : AXIS_COUNT, DIRECTIONS, beyondBoundary, boundaryOf;
import plugins.api.api : Material;
import plugins.api.flags : Flags;

enum uint CORNERS_PER_FACE = 4;
enum uint OCCLUSION_LEVELS = 3;
enum uint COORD_BITS = 8;
enum uint AXIS_SHIFT = 3 * COORD_BITS;
enum uint OCCLUSION_SHIFT = 24;
enum uint OCCLUSION_BITS = 2;
enum uint REVERSED_BIT = 1 << 2;
enum uint FLIPPED_BIT = 1 << 3;
enum uint WINDOW_SHIFT = 16;
enum uint WINDOW_BITS = 8;
enum uint WINDOWS_PER_SIDE = 1 << (WINDOW_BITS / 2);
enum uint COORD_MASK = (1 << COORD_BITS) - 1;
enum uint AXIS_MASK = 3;
enum uint MATERIAL_MASK = 0xFFFF;
enum uint CHUNK_SEED_SHIFT = 40;
enum uint CELL_SEED_SHIFT = 2;

enum Facing : ubyte {
    outward,
    inward,
}

enum CornerCell : ubyte {
    edgeB,
    edgeC,
    diagonal,
}

struct Quad {
    uint posAxis;
    uint occlusionMaterial;

    static Quad fromVoxel(Vec3!int voxel, size_t axis, Facing facing, Material material, uint[CORNERS_PER_FACE] occlusion, uint window) {
        uint axisCode = cast(uint) axis;
        if (facing == Facing.inward) {
            axisCode |= REVERSED_BIT;
        }
        if (isDiagonalFlipped(occlusion)) {
            axisCode |= FLIPPED_BIT;
        }
        uint packed = material.id | window << WINDOW_SHIFT;
        foreach (corner; 0 .. CORNERS_PER_FACE) {
            packed |= occlusion[corner] << (OCCLUSION_SHIFT + OCCLUSION_BITS * corner);
        }
        return Quad(cast(uint) voxel.x | cast(uint) voxel.y << COORD_BITS | cast(uint) voxel.z << (2 * COORD_BITS) | axisCode << AXIS_SHIFT, packed);
    }

    Vec3!int voxel() const {
        return Vec3!int(posAxis & COORD_MASK, (posAxis >> COORD_BITS) & COORD_MASK, (posAxis >> (2 * COORD_BITS)) & COORD_MASK);
    }

    size_t axis() const {
        return (posAxis >> AXIS_SHIFT) & AXIS_MASK;
    }

    Material material() const {
        return Material(cast(ubyte)(occlusionMaterial & MATERIAL_MASK));
    }
}

enum CellClass : ubyte {
    empty,
    plain,
    special,
}

CellClass classOf(Material material) {
    if (material == Material.none) {
        return CellClass.empty;
    } else if (isSeeThrough(material) || isHidden(material)) {
        return CellClass.special;
    } else {
        return CellClass.plain;
    }
}

struct ChunkCells {
    const(CellClass)* classes;
    const(Material)* padded;
    const(Graph)* graph;
    ChunkSlot chunk;
    ubyte dimension;
    uint stride;
    ulong seed;

    uint windowOf(size_t index, size_t axis) const {
        return cast(uint)(SplitMix(seed ^ (index << CELL_SEED_SHIFT | axis)).next() >> (ulong.sizeof * 8 - WINDOW_BITS));
    }

    Material materialBeside(Vec3!int next, size_t axis) const {
        uint outside = 0;
        foreach (each; 0 .. AXIS_COUNT) {
            if (isOutside(dimension, next[each])) {
                outside += 1;
            }
        }
        if (outside < 2) {
            return padded[paddedIndex(dimension, next)];
        } else {
            CellHop hop = (*graph).hopCell(chunk, next, axis);
            if (hop.isPopulated) {
                return (*graph).materialNear(hop.chunk.value, hop.cell);
            } else {
                return Material.none;
            }
        }
    }

    uint markWindow(uint window, Vec3!int solid, size_t axis, Material material) const {
        uint joined = 0;
        foreach (side; 0 .. MARK_SIDES) {
            Vec3!int next = solid;
            next[(axis + 1 + side / 2) % AXIS_COUNT] += cast(int)(side % 2) * 2 - 1;
            if (isMarkJoined(material, materialBeside(next, axis))) {
                joined |= 1u << side;
            }
        }
        return window / WINDOWS_PER_SIDE * WINDOWS_PER_SIDE + columnOfJoins(joined);
    }

    bool isOccupied(Vec3!int voxel) const {
        uint outside = 0;
        foreach (axis; 0 .. AXIS_COUNT) {
            if (isOutside(dimension, voxel[axis])) {
                outside += 1;
            }
        }
        if (outside > 1) {
            return (*graph).isCellOccupied(chunk, voxel);
        } else {
            return isOccluding(padded[paddedIndex(dimension, voxel)]);
        }
    }

    uint[CORNERS_PER_FACE] faceOcclusion(Vec3!int base, size_t axis) const {
        size_t bAxis = (axis + 1) % AXIS_COUNT;
        size_t cAxis = (axis + 2) % AXIS_COUNT;
        uint[CORNERS_PER_FACE] result;
        foreach (corner; 0 .. CORNERS_PER_FACE) {
            int stepB = cast(int)(corner & 1) * 2 - 1;
            int stepC = cast(int)(corner >> 1) * 2 - 1;
            Vec3!int edgeB = base;
            edgeB[bAxis] += stepB;
            Vec3!int edgeC = base;
            edgeC[cAxis] += stepC;
            Vec3!int diagonal = edgeB;
            diagonal[cAxis] += stepC;
            Flags!CornerCell occupied;
            occupied.put(CornerCell.edgeB, isOccupied(edgeB));
            occupied.put(CornerCell.edgeC, isOccupied(edgeC));
            occupied.put(CornerCell.diagonal, isOccupied(diagonal));
            result[corner] = cornerOcclusion(occupied);
        }
        return result;
    }

    uint extractQuads(Quad* quads) const {
        size_t side = dimension + 2;
        size_t[AXIS_COUNT] strides = [1, side, side * side];
        uint count = 0;
        foreach (axis; 0 .. AXIS_COUNT) {
            size_t bAxis = (axis + 1) % AXIS_COUNT;
            size_t cAxis = (axis + 2) % AXIS_COUNT;
            size_t step = strides[axis];
            foreach (c; 0 .. dimension) {
                foreach (b; 0 .. dimension) {
                    size_t rowStart = (b + 1) * strides[bAxis] + (c + 1) * strides[cAxis] + step;
                    for (uint a = 0; a <= dimension; a += stride) {
                        size_t index = rowStart + a * step;
                        Maybe!Facing facing = facingAt(padded[index], padded[index - step], a);
                        if (facing.exists) {
                            Vec3!int voxel;
                            voxel[axis] = cast(int) a;
                            voxel[bAxis] = cast(int) b;
                            voxel[cAxis] = cast(int) c;
                            Vec3!int base = voxel;
                            base[axis] -= solidSideStep(facing.value);
                            Material material = solidMaterial(index, step, facing.value);
                            uint window = windowOf(index, axis);
                            if (marked.has(material)) {
                                Vec3!int solid = voxel;
                                solid[axis] -= 1 - solidSideStep(facing.value);
                                window = markWindow(window, solid, axis, material);
                            }
                            quads[count] = Quad.fromVoxel(voxel, axis, facing.value, material, faceOcclusion(base, axis), window);
                            count += 1;
                        }
                    }
                }
            }
        }
        return count;
    }

    Maybe!Facing facingAt(Material self, Material other, uint a) const {
        CellClass own = classes[self.id];
        CellClass beside = classes[other.id];
        if (own == CellClass.special || beside == CellClass.special) {
            return shownFacing(self, other, a);
        } else if (own == beside) {
            return Maybe!Facing.init;
        } else if (own == CellClass.plain && a > 0) {
            return Maybe!Facing.of(Facing.outward);
        } else if (own == CellClass.empty && a < dimension) {
            return Maybe!Facing.of(Facing.inward);
        } else {
            return Maybe!Facing.init;
        }
    }

    Maybe!Facing shownFacing(Material self, Material other, uint a) const {
        bool otherShows = isShownAgainst(other, self);
        bool selfShows = isShownAgainst(self, other);
        if (otherShows && (a < dimension || selfShows)) {
            return Maybe!Facing.of(Facing.inward);
        } else if (!otherShows && a > 0 && selfShows) {
            return Maybe!Facing.of(Facing.outward);
        } else {
            return Maybe!Facing.init;
        }
    }

    Material solidMaterial(size_t index, size_t step, Facing facing) const {
        if (facing == Facing.inward) {
            return padded[index - step];
        } else {
            return padded[index];
        }
    }
}

struct Mesher {
    Quad* quads;
    Material* padded;
    CellClass[ubyte.max + 1] classes;

    void setup(ubyte dimension) {
        quads = cast(Quad*) malloc(maxQuads(dimension) * Quad.sizeof);
        padded = cast(Material*) malloc(paddedCellCount(dimension));
        foreach (id; 0 .. classes.length) {
            classes[id] = classOf(Material(cast(ubyte) id));
        }
    }

    void release() {
        free(quads);
        free(padded);
        quads = null;
        padded = null;
    }

    const(Quad)[] mesh(ref const Graph graph, ChunkSlot chunk) {
        pad(graph, chunk);
        ulong seed = graph.idAt(chunk.slot).spice() ^ (cast(ulong) chunk.corner << CHUNK_SEED_SHIFT);
        uint stride = 1;
        if (graph.chunks.at(chunk).voxels.isUniform()) {
            stride = graph.layout.dimension;
        }
        ChunkCells cells = ChunkCells(classes.ptr, padded, &graph, chunk, graph.layout.dimension, stride, seed);
        return quads[0 .. cells.extractQuads(quads)];
    }

    void pad(ref const Graph graph, ChunkSlot chunk) {
        ubyte dimension = graph.layout.dimension;
        const(Chunk)* own = graph.chunks.at(chunk);
        foreach (z; 0 .. dimension) {
            foreach (y; 0 .. dimension) {
                Material* row = padded + paddedIndex(dimension, Vec3!int(0, y, z));
                if (own.voxels.isUniform()) {
                    row[0 .. dimension] = own.voxels.fill;
                } else {
                    memcpy(row, own.voxels.cells(dimension).ptr + cellIndex(dimension, 0, y, z), dimension);
                }
            }
        }
        foreach (direction; DIRECTIONS) {
            Maybe!ChunkSlot neighbor = graph.chunkNeighborSlot(chunk, direction);
            const(Chunk)* other = null;
            if (neighbor.exists && graph.chunks.at(neighbor.value).state == ChunkState.populated) {
                other = graph.chunks.at(neighbor.value);
            }
            size_t u = (direction.axis + 1) % AXIS_COUNT;
            size_t v = (direction.axis + 2) % AXIS_COUNT;
            Vec3!int past;
            past[direction.axis] = beyondBoundary(dimension, direction.sign);
            Vec3!int inside;
            inside[direction.axis] = boundaryOf(dimension, direction.sign);
            foreach (j; 0 .. dimension) {
                foreach (i; 0 .. dimension) {
                    past[u] = i;
                    past[v] = j;
                    inside[u] = i;
                    inside[v] = j;
                    if (other is null) {
                        padded[paddedIndex(dimension, past)] = own.voxels.at(indexIn(dimension, inside));
                    } else {
                        padded[paddedIndex(dimension, past)] = other.voxels.at(indexIn(dimension, acrossBorder(dimension, chunk.corner, past, direction)));
                    }
                }
            }
        }
    }
}

struct MeshRecord {
    ChunkSlot slot;
    MaybeIndex!uint block;
    uint offset;
    uint count;
    uint detailOffset;
    uint detailCount;
}

struct WorkerMeshes {
    Mesher mesher;
    DetailSampler sampler;
    Array!Quad faces;
    Array!FaceDetail details;
    Array!MeshRecord records;
    Array!ChunkSlot waiting;
    Array!ChunkSlot dropped;
}

struct MeshBatch {
    Array!WorkerMeshes workers;
    const(Graph)* graph;
    DetailZone zone;

    void prepare(ref const Graph source, uint workerCount, ubyte dimension) {
        graph = &source;
        while (workers.length < workerCount) {
            workers.append(WorkerMeshes.init);
            workers.ptr[workers.length - 1].mesher.setup(dimension);
        }
        foreach (i; 0 .. workers.length) {
            workers.ptr[i].faces.clear();
            workers.ptr[i].details.clear();
            workers.ptr[i].records.clear();
            if (zone.nearby !is null && workers.ptr[i].sampler.scratch is null) {
                workers.ptr[i].sampler.setup();
            }
            workers.ptr[i].waiting.clear();
            workers.ptr[i].dropped.clear();
        }
    }

    void requeueWaiting(ref Graph target) {
        foreach (worker; workers.slice()) {
            foreach (slot; worker.waiting.slice()) {
                target.chunks.queue(slot);
            }
            foreach (slot; worker.dropped.slice()) {
                Chunk* chunk = target.chunks.existing(slot);
                if (chunk.state == ChunkState.dropped) {
                    chunk.state = ChunkState.generating;
                    target.chunks.restores.append(slot);
                }
            }
        }
    }

    void release() {
        foreach (i; 0 .. workers.length) {
            workers.ptr[i].mesher.release();
            workers.ptr[i].sampler.release();
            workers.ptr[i].faces.release();
            workers.ptr[i].details.release();
            workers.ptr[i].records.release();
            workers.ptr[i].waiting.release();
            workers.ptr[i].dropped.release();
        }
        workers.release();
    }
}

bool isBesideUnsettled(ref const Graph graph, ChunkSlot slot) {
    foreach (direction; DIRECTIONS) {
        Maybe!ChunkSlot neighbor = graph.chunkNeighborSlot(slot, direction);
        if (neighbor.exists && (graph.chunks.at(neighbor.value).state == ChunkState.generating || graph.chunks.at(neighbor.value).state == ChunkState.dropped)) {
            return true;
        }
    }
    return false;
}

void meshJob(void* context, size_t index, uint worker) {
    MeshBatch* batch = cast(MeshBatch*) context;
    const(Graph)* graph = batch.graph;
    ChunkSlot slot = graph.chunks.pending()[index];
    const(Chunk)* chunk = graph.chunks.at(slot);
    WorkerMeshes* output = &batch.workers.ptr[worker];
    if (chunk.state == ChunkState.populated && !chunk.voxels.isOpaqueFill()) {
        foreach (direction; DIRECTIONS) {
            Maybe!ChunkSlot neighbor = (*graph).chunkNeighborSlot(slot, direction);
            if (neighbor.exists && graph.chunks.at(neighbor.value).state == ChunkState.dropped) {
                output.dropped.append(neighbor.value);
            }
        }
        if ((*graph).isBesideUnsettled(slot)) {
            output.waiting.append(slot);
        } else {
            const(Quad)[] meshed = output.mesher.mesh(*graph, slot);
            MeshRecord record = MeshRecord(slot, graph.chunks.blockOf(slot.slot), cast(uint) output.faces.length, cast(uint) meshed.length, cast(uint) output.details.length);
            output.faces.appendAll(meshed);
            if (batch.zone.holds(slot)) {
                sampleDetails(*graph, slot, meshed, *output);
                record.detailCount = record.count;
            }
            output.records.append(record);
        }
    }
}

void sampleDetails(ref const Graph graph, ChunkSlot slot, const(Quad)[] meshed, ref WorkerMeshes output) {
    output.sampler.begin(graph, slot);
    foreach (ref quad; meshed) {
        output.details.append(output.sampler.faceAt(quad.voxel(), quad.axis(), quad.material()));
    }
}

size_t paddedIndex(ubyte dimension, Vec3!int cell) {
    size_t side = dimension + 2;
    return (cell.x + 1) + (cell.y + 1) * side + (cell.z + 1) * side * side;
}

size_t paddedCellCount(ubyte dimension) {
    size_t side = dimension + 2;
    return side * side * side;
}

uint maxQuads(ubyte dimension) {
    return AXIS_COUNT * (dimension * dimension * dimension + dimension * dimension);
}

uint cornerOcclusion(Flags!CornerCell occupied) {
    if (occupied.has(CornerCell.edgeB) && occupied.has(CornerCell.edgeC)) {
        return 0;
    } else {
        uint level = OCCLUSION_LEVELS;
        foreach (cell; [CornerCell.edgeB, CornerCell.edgeC, CornerCell.diagonal]) {
            if (occupied.has(cell)) {
                level -= 1;
            }
        }
        return level;
    }
}

bool isDiagonalFlipped(uint[CORNERS_PER_FACE] occlusion) {
    return occlusion[1] + occlusion[2] > occlusion[0] + occlusion[3];
}

int solidSideStep(Facing facing) {
    if (facing == Facing.inward) {
        return 0;
    } else {
        return 1;
    }
}
