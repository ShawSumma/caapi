module client.meshing;

import core.stdc.stdlib : free, malloc;
import core.stdc.string : memcpy, memset;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import client.detail : DetailSampler, DetailZone, FaceDetail;
import client.marks : MARK_SIDES, columnOfJoins;
import common.graph : Graph;
import common.material : clearMaterials = clear, glowing, has, isHidden, isMarkJoined, isOccluding, isSeeThrough, isShownAgainst, marked;
import common.neighbors : CellHop, DeepCell, acrossBorder, chunkNeighborSlot, deepCell, hasGlowAround, hopCell, hopOrdersOf, indexIn, isCellOccupied, isOutside, materialNear, touchChunksSurrounding;
import common.node : Chunk, ChunkSlot, ChunkState, Glow, cellIndex;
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
enum uint SEEN_BITS = 32;
enum uint SEEN_WORDS = (ubyte.max + 1) / SEEN_BITS;
enum int LIGHT_REACH = 6;
enum uint LIGHT_SHIFT = AXIS_SHIFT + 4;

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

    uint extractQuads(Quad* quads, ref uint[SEEN_WORDS] seen) const {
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
                            seen[material.id / SEEN_BITS] |= 1u << (material.id % SEEN_BITS);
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

enum Passage : ubyte {
    unknown,
    open,
    blocked,
}

enum Blended : ubyte {
    none,
    some,
}

struct Meshed {
    const(Quad)[] quads;
    Glow glow;
    Blended blended;
}

size_t lightSide(ubyte dimension) {
    return dimension + 2 * LIGHT_REACH;
}

size_t lightCellCount(ubyte dimension) {
    return lightSide(dimension) * lightSide(dimension) * lightSide(dimension);
}

size_t lightIndex(ubyte dimension, Vec3!int cell) {
    size_t side = lightSide(dimension);
    return (cell.x + LIGHT_REACH) + (cell.y + LIGHT_REACH) * side + (cell.z + LIGHT_REACH) * side * side;
}

Vec3!int lightCell(ubyte dimension, size_t index) {
    size_t side = lightSide(dimension);
    return Vec3!int(cast(int)(index % side) - LIGHT_REACH, cast(int)(index / side % side) - LIGHT_REACH, cast(int)(index / (side * side)) - LIGHT_REACH);
}

bool isInLight(ubyte dimension, Vec3!int cell) {
    foreach (axis; 0 .. AXIS_COUNT) {
        if (cell[axis] < -LIGHT_REACH || cell[axis] >= dimension + LIGHT_REACH) {
            return false;
        }
    }
    return true;
}

struct LightSpan {
    int low;
    int high;
}

LightSpan spanBeside(ubyte dimension, int side) {
    if (side < 0) {
        return LightSpan(-LIGHT_REACH, -1);
    } else if (side == 0) {
        return LightSpan(0, dimension - 1);
    } else {
        return LightSpan(dimension, dimension + LIGHT_REACH - 1);
    }
}

int sideOf(ubyte dimension, int coordinate) {
    if (coordinate < 0) {
        return -1;
    } else if (coordinate < dimension) {
        return 0;
    } else {
        return 1;
    }
}

bool isOwnSide(Vec3!int side) {
    return side.x == 0 && side.y == 0 && side.z == 0;
}

enum Presence : ubyte {
    unresolved,
    absent,
    present,
}

struct Beside {
    const(Chunk)* chunk;
    Vec3!int from;
    Vec3!int origin;
    Vec3!int[AXIS_COUNT] steps;
    Presence presence;

    Material at(ubyte dimension, Vec3!int cell) const {
        Vec3!int mapped = origin;
        foreach (axis; 0 .. AXIS_COUNT) {
            int along = cell[axis] - from[axis];
            mapped = Vec3!int(mapped.x + steps[axis].x * along, mapped.y + steps[axis].y * along, mapped.z + steps[axis].z * along);
        }
        return chunk.voxels.at(indexIn(dimension, mapped));
    }
}

enum uint BESIDES = 27;

struct Mesher {
    Quad* quads;
    Material* padded;
    ubyte* light;
    Passage* passage;
    uint* lit;
    size_t litCount;
    Beside[BESIDES] besides;
    CellClass[ubyte.max + 1] classes;

    void setup(ubyte dimension) {
        quads = cast(Quad*) malloc(maxQuads(dimension) * Quad.sizeof);
        padded = cast(Material*) malloc(paddedCellCount(dimension));
        light = cast(ubyte*) malloc(lightCellCount(dimension));
        passage = cast(Passage*) malloc(lightCellCount(dimension));
        lit = cast(uint*) malloc(lightCellCount(dimension) * uint.sizeof);
        foreach (id; 0 .. classes.length) {
            classes[id] = classOf(Material(cast(ubyte) id));
        }
    }

    void release() {
        free(quads);
        free(padded);
        free(light);
        free(passage);
        free(lit);
        quads = null;
        padded = null;
        light = null;
        passage = null;
        lit = null;
    }

    Meshed mesh(ref const Graph graph, ChunkSlot chunk) {
        pad(graph, chunk);
        ulong seed = graph.idAt(chunk.slot).spice() ^ (cast(ulong) chunk.corner << CHUNK_SEED_SHIFT);
        uint stride = 1;
        if (graph.chunks.at(chunk).voxels.isUniform()) {
            stride = graph.layout.dimension;
        }
        ChunkCells cells = ChunkCells(classes.ptr, padded, &graph, chunk, graph.layout.dimension, stride, seed);
        uint[SEEN_WORDS] seen;
        Quad[] made = quads[0 .. cells.extractQuads(quads, seen)];
        Glow glow = glowOf(seen);
        if (glow == Glow.shown || (graph.lamps == Glow.shown && graph.hasGlowAround(chunk))) {
            lightQuads(graph, chunk, made, glow);
        }
        return Meshed(made, glow, blendedOf(seen));
    }

    Blended blendedOf(ref const uint[SEEN_WORDS] seen) const {
        uint shared_ = 0;
        foreach (index; 0 .. SEEN_WORDS) {
            shared_ |= seen[index] & clearMaterials.words[index];
        }
        if (shared_ != 0) {
            return Blended.some;
        } else {
            return Blended.none;
        }
    }

    Glow glowOf(ref const uint[SEEN_WORDS] seen) const {
        uint shared_ = 0;
        foreach (index; 0 .. SEEN_WORDS) {
            shared_ |= seen[index] & glowing.words[index];
        }
        if (shared_ != 0) {
            return Glow.shown;
        } else {
            return Glow.none;
        }
    }

    void kindle(ubyte dimension, Vec3!int cell) {
        size_t index = lightIndex(dimension, cell);
        light[index] = LIGHT_REACH + 1;
        lit[litCount] = cast(uint) index;
        litCount += 1;
    }

    const(Beside)* besideOf(ref const Graph graph, ChunkSlot chunk, Vec3!int side) {
        ubyte dimension = graph.layout.dimension;
        Beside* beside = &besides[(side.x + 1) + 3 * (side.y + 1) + 9 * (side.z + 1)];
        if (beside.presence == Presence.unresolved) {
            beside.from = Vec3!int(spanBeside(dimension, side.x).low, spanBeside(dimension, side.y).low, spanBeside(dimension, side.z).low);
            uint order = 0;
            foreach (tried; 0 .. hopOrdersOf(dimension, beside.from)) {
                Maybe!DeepCell lamp = graph.deepCell(chunk, beside.from, tried);
                if (order == 0 && lamp.exists && graph.chunks.at(lamp.value.chunk).isGlowing) {
                    order = tried;
                }
            }
            Maybe!DeepCell origin = graph.deepCell(chunk, beside.from, order);
            beside.presence = Presence.absent;
            if (origin.exists) {
                beside.presence = Presence.present;
                beside.chunk = graph.chunks.at(origin.value.chunk);
                beside.origin = origin.value.cell;
                foreach (axis; 0 .. AXIS_COUNT) {
                    Vec3!int next = beside.from;
                    next[axis] += 1;
                    Vec3!int image = graph.deepCell(chunk, next, order).value.cell;
                    beside.steps[axis] = Vec3!int(image.x - beside.origin.x, image.y - beside.origin.y, image.z - beside.origin.z);
                }
            }
        }
        return beside;
    }

    void kindleBeside(ref const Graph graph, ChunkSlot chunk, Vec3!int side, Glow own) {
        ubyte dimension = graph.layout.dimension;
        const(Beside)* beside = besideOf(graph, chunk, side);
        if (beside.presence == Presence.present && (beside.chunk.isGlowing || (isOwnSide(side) && own == Glow.shown))) {
            LightSpan xs = spanBeside(dimension, side.x);
            LightSpan ys = spanBeside(dimension, side.y);
            LightSpan zs = spanBeside(dimension, side.z);
            foreach (z; zs.low .. zs.high + 1) {
                foreach (y; ys.low .. ys.high + 1) {
                    foreach (x; xs.low .. xs.high + 1) {
                        if (glowing.has(beside.at(dimension, Vec3!int(x, y, z)))) {
                            kindle(dimension, Vec3!int(x, y, z));
                        }
                    }
                }
            }
        }
    }

    bool isOpen(ref const Graph graph, ChunkSlot chunk, Vec3!int cell) {
        ubyte dimension = graph.layout.dimension;
        size_t index = lightIndex(dimension, cell);
        if (passage[index] == Passage.unknown) {
            const(Beside)* beside = besideOf(graph, chunk, Vec3!int(sideOf(dimension, cell.x), sideOf(dimension, cell.y), sideOf(dimension, cell.z)));
            if (beside.presence == Presence.present && !isOccluding(beside.at(dimension, cell))) {
                passage[index] = Passage.open;
            } else {
                passage[index] = Passage.blocked;
            }
        }
        return passage[index] == Passage.open;
    }

    void spread(ref const Graph graph, ChunkSlot chunk) {
        ubyte dimension = graph.layout.dimension;
        size_t head = 0;
        while (head < litCount) {
            Vec3!int from = lightCell(dimension, lit[head]);
            ubyte level = light[lit[head]];
            head += 1;
            if (level > 1) {
                foreach (direction; DIRECTIONS) {
                    Vec3!int next = from;
                    next[direction.axis] += direction.sign;
                    if (isInLight(dimension, next) && light[lightIndex(dimension, next)] + 1 < level && isOpen(graph, chunk, next)) {
                        light[lightIndex(dimension, next)] = cast(ubyte)(level - 1);
                        lit[litCount] = cast(uint) lightIndex(dimension, next);
                        litCount += 1;
                    }
                }
            }
        }
    }

    void lightQuads(ref const Graph graph, ChunkSlot chunk, Quad[] made, Glow own) {
        ubyte dimension = graph.layout.dimension;
        memset(light, 0, lightCellCount(dimension));
        memset(passage, 0, lightCellCount(dimension));
        litCount = 0;
        besides[] = Beside.init;
        foreach (z; -1 .. 2) {
            foreach (y; -1 .. 2) {
                foreach (x; -1 .. 2) {
                    kindleBeside(graph, chunk, Vec3!int(x, y, z), own);
                }
            }
        }
        if (litCount > 0) {
            spread(graph, chunk);
            foreach (ref quad; made) {
                if (!glowing.has(quad.material())) {
                    Vec3!int base = quad.voxel();
                    if ((quad.posAxis >> AXIS_SHIFT & REVERSED_BIT) == 0) {
                        base[quad.axis()] -= 1;
                    }
                    quad.posAxis |= cast(uint) light[lightIndex(dimension, base)] << LIGHT_SHIFT;
                }
            }
        }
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
    Glow glow;
    Blended blended;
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

    void settleGlow(ref Graph target) {
        Array!ChunkSlot around;
        foreach (ref worker; workers.slice()) {
            foreach (ref record; worker.records.slice()) {
                if (target.chunks.has(record.slot.slot) && target.chunks.at(record.slot).isGlowing != (record.glow == Glow.shown)) {
                    target.chunks.existing(record.slot).glow = record.glow;
                    target.lamps = Glow.shown;
                    target.touchChunksSurrounding(record.slot, around);
                }
            }
        }
        foreach (slot; around.slice()) {
            target.markChanged(slot);
        }
        around.release();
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
            Meshed made = output.mesher.mesh(*graph, slot);
            const(Quad)[] meshed = made.quads;
            MeshRecord record = MeshRecord(slot, graph.chunks.blockOf(slot.slot), cast(uint) output.faces.length, cast(uint) meshed.length, cast(uint) output.details.length, 0, made.glow, made.blended);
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
