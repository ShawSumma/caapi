module client.meshing;

import core.atomic : atomicLoad;
import base.clock : Deadline, PhaseTimes, nowMilliseconds;
import base.parallel : Help, Pace, ParallelJob;
import base.numbers : higherOf;
import base.flags : Bits;
import core.stdc.stdlib : free, malloc;
import core.stdc.string : memcpy;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import client.detail : DetailSampler, DetailZone, FaceDetail;
import client.marks : MARK_SIDES, columnOfJoins;
import client.streaming : Streamer;
import client.world : LocalWorld;
import common.traversal : NearbyScratch;
import common.chunks : Registration;
import common.eviction : Unloaded;
import common.graph : Graph;
import common.material : MOST_CLEAR_MATERIALS, clearMaterials = clear, clearSlotOf, has, isHidden, isMarkJoined, isSeeThrough, isShownAgainst, marked;
import common.neighbors : glowOf, CellHop, Lacking, Neighbourhood, acrossBorder, borderCrossed, chunkNeighborSlot, hopCell, indexIn, isOutside, materialNear;
import common.node : Awaited, COARSE_SCALE, Chunk, Drawn, ChunkSlot, ChunkState, Glow, Level, cellIndex;
import geometry.cube : AXIS_COUNT, Axis, AxisMap, DIRECTIONS, Direction, Sign, beyondBoundary, boundaryOf;
import geometry.honeycomb : CORNER_COUNT, Corner, HONEYCOMB, faces;
import plugins.api.api : Material;

enum uint CORNERS_PER_FACE = 4;
enum uint COORD_BITS = 8;
enum uint AXIS_SHIFT = 3 * COORD_BITS;
enum uint REVERSED_BIT = 1 << 2;
enum uint WINDOW_SHIFT = 16;
enum uint WINDOW_BITS = 8;
enum uint WINDOWS_PER_SIDE = 1 << (WINDOW_BITS / 2);
enum uint COORD_MASK = (1 << COORD_BITS) - 1;
enum uint AXIS_MASK = 3;
enum uint MATERIAL_MASK = 0xFF;
enum uint CHUNK_SEED_SHIFT = 40;
enum uint CELL_SEED_SHIFT = 2;
enum uint MATERIAL_SEED_SHIFT = 48;
enum uint GRAIN_VARIANT_BITS = WINDOW_BITS / 2;
static assert(WINDOW_BITS - GRAIN_VARIANT_BITS == CORNERS_PER_FACE);
enum ulong VERTEX_SALT = 0xD6E8FEB86659FD93;
enum uint VERTEX_COORD_BITS = 8;
enum uint HIGH_MASKS = 1 << AXIS_COUNT;
enum uint SEEN_BITS = 32;
enum uint COARSE_BIT = 1 << 4;
enum uint WATER_SHIFT = 5;
static assert(MOST_CLEAR_MATERIALS < 1 << (COORD_BITS - WATER_SHIFT));
enum uint SHADER_COARSE_SIZE = 2;
static assert(COARSE_SCALE == SHADER_COARSE_SIZE);
enum uint MOST_DEFERRED = 1 << 16;

enum uint SEEN_WORDS = (ubyte.max + 1) / SEEN_BITS;

enum Facing : ubyte {
    outward,
    inward,
}

struct Quad {
    uint posAxis;
    uint materialWindow;
    uint exposed;

    static Quad fromVoxel(Vec3!int voxel, size_t axis, Facing facing, Material material, uint window, uint water) {
        uint axisCode = cast(uint) axis | water << WATER_SHIFT;
        if (facing == Facing.inward) {
            axisCode |= REVERSED_BIT;
        }
        return Quad(cast(uint) voxel.x | cast(uint) voxel.y << COORD_BITS | cast(uint) voxel.z << (2 * COORD_BITS) | axisCode << AXIS_SHIFT, material.id | window << WINDOW_SHIFT);
    }

    Vec3!int voxel() const {
        return Vec3!int(posAxis & COORD_MASK, (posAxis >> COORD_BITS) & COORD_MASK, (posAxis >> (2 * COORD_BITS)) & COORD_MASK);
    }

    void enlarge(uint scale) {
        Vec3!int at = voxel();
        uint code = posAxis >> AXIS_SHIFT;
        posAxis = cast(uint)(at.x * scale) | cast(uint)(at.y * scale) << COORD_BITS | cast(uint)(at.z * scale) << (2 * COORD_BITS) | (code | COARSE_BIT) << AXIS_SHIFT;
    }

    size_t axis() const {
        return (posAxis >> AXIS_SHIFT) & AXIS_MASK;
    }

    Material material() const {
        return Material(cast(ubyte)(materialWindow & MATERIAL_MASK));
    }
}

int signOf(ref const Quad quad) {
    if ((quad.posAxis >> AXIS_SHIFT & REVERSED_BIT) != 0) {
        return 1;
    } else {
        return -1;
    }
}

struct VertexHome {
    Corner corner;
    AxisMap map;
}

bool isFound(const(Corner)[] found, Corner corner) {
    size_t index = 0;
    while (index < found.length && found[index] != corner) {
        index += 1;
    }
    return index < found.length;
}

VertexHome homeOf(Corner corner, uint high) {
    Corner[CORNER_COUNT] found;
    AxisMap[CORNER_COUNT] maps;
    uint[CORNER_COUNT] highs;
    found[0] = corner;
    highs[0] = high;
    uint count = 1;
    uint next = 0;
    uint best = 0;
    while (next < count) {
        foreach (axis; 0 .. AXIS_COUNT) {
            Corner to = HONEYCOMB.across[found[next]][axis];
            if ((highs[next] & (1u << axis)) != 0 && !isFound(found[0 .. count], to)) {
                AxisMap step = HONEYCOMB.axisMaps[found[next]][axis];
                AxisMap composed;
                uint mapped = 0;
                foreach (each; 0 .. AXIS_COUNT) {
                    composed.to[each] = step.to[maps[next].to[each]];
                    if ((highs[next] & (1u << each)) != 0) {
                        mapped |= 1u << step.to[each];
                    }
                }
                found[count] = to;
                maps[count] = composed;
                highs[count] = mapped;
                if (to < found[best]) {
                    best = count;
                }
                count += 1;
            }
        }
        next += 1;
    }
    return VertexHome(found[best], maps[best]);
}

VertexHome[HIGH_MASKS][CORNER_COUNT] vertexHomes() {
    VertexHome[HIGH_MASKS][CORNER_COUNT] made;
    foreach (corner; 0 .. CORNER_COUNT) {
        foreach (high; 0 .. HIGH_MASKS) {
            made[corner][high] = homeOf(cast(Corner) corner, high);
        }
    }
    return made;
}

immutable VertexHome[HIGH_MASKS][CORNER_COUNT] VERTEX_HOMES = vertexHomes();

uint grainColorOf(ulong spices, Corner corner, Vec3!int at, int dimension) {
    uint high = 0;
    foreach (axis; 0 .. AXIS_COUNT) {
        if (at[axis] == dimension) {
            high |= 1u << axis;
        }
    }
    VertexHome home = VERTEX_HOMES[corner][high];
    Vec3!int placed = home.map.apply(at);
    ulong key = home.corner | cast(ulong) placed.x << VERTEX_COORD_BITS | cast(ulong) placed.y << (2 * VERTEX_COORD_BITS) | cast(ulong) placed.z << (3 * VERTEX_COORD_BITS);
    return cast(uint)(SplitMix(key ^ spices ^ VERTEX_SALT).next() >> (ulong.sizeof * 8 - 1));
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

enum uint COARSE_CELLS = COARSE_SCALE * COARSE_SCALE * COARSE_SCALE;
enum uint EXPOSED_COLUMNS = COARSE_SCALE * COARSE_SCALE;
enum uint MATERIAL_BITS = 8;
static assert(EXPOSED_COLUMNS * MATERIAL_BITS == uint.sizeof * 8);
static assert(MATERIAL_MASK == (1 << MATERIAL_BITS) - 1);

uint rankOf(CellClass kind) {
    final switch (kind) {
        case CellClass.empty:
            return 0;
        case CellClass.special:
            return 1;
        case CellClass.plain:
            return 2;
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
    Level level;
    Lacking* lacking;

    ulong spicesAround(Vec3!int at) {
        uint low = 0;
        foreach (axis; 0 .. AXIS_COUNT) {
            if (at[axis] == 0) {
                low |= 1u << axis;
            }
        }
        ulong made = 0;
        foreach (subset; 0 .. HIGH_MASKS) {
            if ((subset & low) == subset) {
                MaybeIndex!uint node = MaybeIndex!uint.of(chunk.slot);
                foreach (axis; 0 .. AXIS_COUNT) {
                    if (node.exists && (subset & (1u << axis)) != 0) {
                        uint from = node.value;
                        node = (*graph).neighborSlot(from, chunk.corner.faces[axis]);
                        if (!node.exists && level == Level.fine) {
                            lacking.noteHop(ChunkSlot(from, chunk.corner), Direction(cast(Axis) axis, Sign.minus), Maybe!ChunkSlot.init);
                        }
                    }
                }
                if (node.exists) {
                    made ^= (*graph).idAt(node.value).spice();
                }
            }
        }
        return made;
    }

    uint windowOf(Vec3!int voxel, size_t axis, size_t index, Material material) {
        int scale = 1;
        if (level == Level.coarse) {
            scale = COARSE_SCALE;
        }
        uint corners = 0;
        foreach (corner; 0 .. CORNERS_PER_FACE) {
            Vec3!int at;
            foreach (each; 0 .. AXIS_COUNT) {
                at[each] = voxel[each] * scale;
            }
            at[(axis + 1) % AXIS_COUNT] += cast(int)(corner & 1) * scale;
            at[(axis + 2) % AXIS_COUNT] += cast(int)(corner >> 1) * scale;
            corners |= grainColorOf(spicesAround(at), chunk.corner, at, dimension * scale) << corner;
        }
        uint variant = cast(uint)(SplitMix(seed ^ (index << CELL_SEED_SHIFT | axis) ^ (cast(ulong) material.id << MATERIAL_SEED_SHIFT)).next() >> (ulong.sizeof * 8 - GRAIN_VARIANT_BITS));
        return corners << GRAIN_VARIANT_BITS | variant;
    }

    Material materialBeside(Vec3!int next, size_t axis) {
        uint outside = 0;
        foreach (each; 0 .. AXIS_COUNT) {
            if (isOutside(dimension, next[each])) {
                outside += 1;
            }
        }
        if (outside < 2) {
            return padded[paddedIndex(dimension, next)];
        } else if (level == Level.coarse) {
            return Material.none;
        } else {
            CellHop hop = (*graph).hopCell(chunk, next, axis);
            if (hop.isPopulated) {
                return (*graph).materialNear(hop.chunk.value, hop.cell, *lacking);
            } else {
                lacking.noteHop(chunk, borderCrossed(next, axis), hop.chunk);
                return Material.none;
            }
        }
    }

    uint markWindow(uint window, Vec3!int solid, size_t axis, Material material) {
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

    uint extractQuads(Quad* quads, ref uint[SEEN_WORDS] seen) {
        uint count = 0;
        void add(Vec3!int voxel, size_t axis, Facing facing, size_t index, size_t step) {
            Material material = solidMaterial(index, step, facing);
            uint window = windowOf(voxel, axis, index, material);
            if (marked.has(material)) {
                Vec3!int solid = voxel;
                solid[axis] -= 1 - solidSideStep(facing);
                window = markWindow(window, solid, axis, material);
            }
            seen[material.id / SEEN_BITS] |= 1u << (material.id % SEEN_BITS);
            quads[count] = Quad.fromVoxel(voxel, axis, facing, material, window, waterOf(material, besideMaterial(index, step, facing)));
            count += 1;
        }
        eachFace!add(this);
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

    Material besideMaterial(size_t index, size_t step, Facing facing) const {
        if (facing == Facing.inward) {
            return padded[index];
        } else {
            return padded[index - step];
        }
    }
}

uint waterOf(Material shown, Material beside) {
    if (clearMaterials.has(shown)) {
        return clearSlotOf(shown);
    } else {
        return clearSlotOf(beside);
    }
}

void eachFace(alias visit)(ref const ChunkCells cells) {
    size_t side = cells.dimension + 2;
    size_t[AXIS_COUNT] strides = [1, side, side * side];
    foreach (axis; 0 .. AXIS_COUNT) {
        size_t bAxis = (axis + 1) % AXIS_COUNT;
        size_t cAxis = (axis + 2) % AXIS_COUNT;
        size_t step = strides[axis];
        foreach (c; 0 .. cells.dimension) {
            foreach (b; 0 .. cells.dimension) {
                size_t rowStart = (b + 1) * strides[bAxis] + (c + 1) * strides[cAxis] + step;
                for (uint a = 0; a <= cells.dimension; a += cells.stride) {
                    size_t index = rowStart + a * step;
                    Maybe!Facing facing = cells.facingAt(cells.padded[index], cells.padded[index - step], a);
                    if (facing.exists) {
                        Vec3!int voxel;
                        voxel[axis] = cast(int) a;
                        voxel[bAxis] = cast(int) b;
                        voxel[cAxis] = cast(int) c;
                        visit(voxel, axis, facing.value, index, step);
                    }
                }
            }
        }
    }
}

enum Blended : ubyte {
    none,
    some,
}

struct Meshed {
    const(Quad)[] quads;
    Glow glow;
    Blended blended;
    Neighbourhood read;
}

struct Mesher {
    Quad* quads;
    Material* padded;
    Material* coarsePadded;
    CellClass[ubyte.max + 1] classes;
    Array!Awaited awaited;
    Lacking lacking;

    void setup(ubyte dimension) {
        quads = cast(Quad*) malloc(maxQuads(dimension) * Quad.sizeof);
        padded = cast(Material*) malloc(paddedCellCount(dimension));
        coarsePadded = cast(Material*) malloc(paddedCellCount(cast(ubyte)(dimension / COARSE_SCALE)));
        foreach (id; 0 .. classes.length) {
            classes[id] = classOf(Material(cast(ubyte) id));
        }
    }

    void release() {
        free(quads);
        free(padded);
        free(coarsePadded);
        awaited.release();
        quads = null;
        padded = null;
        coarsePadded = null;
    }

    Meshed mesh(ref const Graph graph, ChunkSlot chunk, Level level) {
        awaited.clear();
        lacking = Lacking(&awaited, Neighbourhood.whole);
        pad(graph, chunk);
        ulong seed = graph.idAt(chunk.slot).spice() ^ (cast(ulong) chunk.corner << CHUNK_SEED_SHIFT);
        bool uniform = graph.chunks.at(chunk).voxels.isUniform();
        uint[SEEN_WORDS] seen;
        Quad[] made;
        uint stride = 1;
        if (uniform) {
            stride = graph.layout.dimension;
        }
        ChunkCells fine = ChunkCells(classes.ptr, padded, &graph, chunk, graph.layout.dimension, stride, seed, Level.fine, &lacking);
        final switch (level) {
            case Level.fine:
                made = quads[0 .. fine.extractQuads(quads, seen)];
                break;
            case Level.coarse:
                ubyte coarse = cast(ubyte)(graph.layout.dimension / COARSE_SCALE);
                coarsen(graph.layout.dimension, coarse);
                uint coarseStride = 1;
                if (uniform) {
                    coarseStride = coarse;
                }
                ChunkCells cells = ChunkCells(classes.ptr, coarsePadded, &graph, chunk, coarse, coarseStride, seed, Level.coarse, &lacking);
                made = quads[0 .. cells.extractQuads(quads, seen)];
                foreach (ref quad; made) {
                    quad.exposed = exposedOf(quad, graph.layout.dimension);
                    quad.enlarge(COARSE_SCALE);
                }
                break;
        }
        Glow glow = glowOf(graph.chunks.at(chunk).voxels, graph.layout.dimension);
        return Meshed(made, glow, blendedOf(seen), lacking.read);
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

    uint exposedOf(ref const Quad quad, ubyte dimension) const {
        size_t axis = quad.axis();
        Vec3!int solid = quad.voxel();
        int first = solid[axis] * COARSE_SCALE;
        int step = 1;
        if ((quad.posAxis >> AXIS_SHIFT & REVERSED_BIT) != 0) {
            solid[axis] -= 1;
            first = solid[axis] * COARSE_SCALE + COARSE_SCALE - 1;
            step = -1;
        }
        int depths = COARSE_SCALE;
        if (isOutside(cast(ubyte)(dimension / COARSE_SCALE), solid[axis])) {
            depths = 1;
        }
        uint packed = 0;
        bool special = false;
        foreach (column; 0 .. EXPOSED_COLUMNS) {
            Vec3!int fine;
            fine[(axis + 1) % AXIS_COUNT] = solid[(axis + 1) % AXIS_COUNT] * COARSE_SCALE + cast(int)(column % COARSE_SCALE);
            fine[(axis + 2) % AXIS_COUNT] = solid[(axis + 2) % AXIS_COUNT] * COARSE_SCALE + cast(int)(column / COARSE_SCALE);
            Material found = Material.none;
            int depth = 0;
            while (depth < depths && found == Material.none) {
                fine[axis] = first + step * depth;
                found = padded[paddedIndex(dimension, fine)];
                depth += 1;
            }
            if (classes[found.id] == CellClass.special) {
                special = true;
            }
            packed |= cast(uint) found.id << (MATERIAL_BITS * column);
        }
        if (special) {
            return 0;
        } else {
            return packed;
        }
    }

    void coarsen(ubyte dimension, ubyte coarse) {
        foreach (z; -1 .. coarse + 1) {
            foreach (y; -1 .. coarse + 1) {
                foreach (x; -1 .. coarse + 1) {
                    Vec3!int cell = Vec3!int(x, y, z);
                    uint outside = 0;
                    foreach (axis; 0 .. AXIS_COUNT) {
                        if (isOutside(coarse, cell[axis])) {
                            outside += 1;
                        }
                    }
                    if (outside < 2) {
                        coarsePadded[paddedIndex(coarse, cell)] = coarseMaterial(dimension, coarse, cell);
                    }
                }
            }
        }
    }

    Material coarseMaterial(ubyte dimension, ubyte coarse, Vec3!int cell) const {
        Material[COARSE_CELLS] found;
        uint[COARSE_CELLS] times;
        uint kinds = 0;
        Vec3!int low;
        Vec3!int high;
        foreach (axis; 0 .. AXIS_COUNT) {
            if (cell[axis] < 0) {
                low[axis] = -1;
                high[axis] = -1;
            } else if (cell[axis] >= coarse) {
                low[axis] = dimension;
                high[axis] = dimension;
            } else {
                low[axis] = cell[axis] * COARSE_SCALE;
                high[axis] = cell[axis] * COARSE_SCALE + COARSE_SCALE - 1;
            }
        }
        foreach (z; low.z .. high.z + 1) {
            foreach (y; low.y .. high.y + 1) {
                foreach (x; low.x .. high.x + 1) {
                    Material held = padded[paddedIndex(dimension, Vec3!int(x, y, z))];
                    uint index = 0;
                    while (index < kinds && found[index] != held) {
                        index += 1;
                    }
                    if (index == kinds) {
                        found[kinds] = held;
                        kinds += 1;
                    }
                    times[index] += 1;
                }
            }
        }
        Material chosen = Material.none;
        CellClass chosenClass = CellClass.empty;
        uint most = 0;
        foreach (index; 0 .. kinds) {
            CellClass kind = classes[found[index].id];
            if (rankOf(kind) > rankOf(chosenClass) || (kind == chosenClass && times[index] > most)) {
                chosen = found[index];
                chosenClass = kind;
                most = times[index];
            }
        }
        return chosen;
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
            } else {
                lacking.noteHop(chunk, direction, neighbor);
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
    Level level;
    Neighbourhood read;
    ulong facesDigest;
    ulong detailsDigest;
}

static assert(Quad.sizeof % uint.sizeof == 0);
static assert(FaceDetail.sizeof % uint.sizeof == 0);

ulong wordsDigestOf(const(uint)[] words) {
    ulong made = words.length;
    foreach (word; words) {
        made = SplitMix(made ^ word).next();
    }
    return made;
}

ulong facesDigestOf(const(Quad)[] quads) {
    return wordsDigestOf((cast(const(uint)*) quads.ptr)[0 .. quads.length * Quad.sizeof / uint.sizeof]);
}

ulong detailsDigestOf(const(FaceDetail)[] details) {
    return wordsDigestOf((cast(const(uint)*) details.ptr)[0 .. details.length * FaceDetail.sizeof / uint.sizeof]);
}

struct Awaiting {
    ChunkSlot waiter;
    uint offset;
    uint count;
    Registration registration;
}

struct PutOff {
    ChunkSlot waiter;
    ChunkSlot coming;
}

struct MeshCost {
    double milliseconds = 0;
    uint faces;
    Level level;
}

enum MeshStage : ubyte {
    idle,
    open,
    joined,
}

struct PassTally {
    PhaseTimes join;
    PhaseTimes tail;
    PhaseTimes applying;
    double workerMilliseconds = 0;
    double openMilliseconds = 0;
    ulong calls;
    uint frames;
    uint paintOpen;
    uint backlogged;
    ulong appliedBacklogged;
}

struct WorkerMeshes {
    MeshCost slowest;
    double busyMilliseconds = 0;
    double ended = 0;
    uint meshed;
    Mesher mesher;
    DetailSampler sampler;
    Array!Quad faces;
    Array!FaceDetail details;
    Array!MeshRecord records;
    Array!ChunkSlot waiting;
    Array!ChunkSlot dropped;
    Array!Awaited awaited;
    Array!Awaiting awaiting;
    Array!PutOff deferred;
    Array!ChunkSlot unapplied;
}

struct MeshBatch {
    Array!WorkerMeshes workers;
    const(Graph)* graph;
    const(Streamer)* streamer;
    const(NearbyScratch)* nearby;
    Array!PutOff held;
    Bits gone;
    Deadline deadline;
    uint heldVersion;
    DetailZone zone;
    DetailZone fine;
    DetailZone keptFine;
    PassTally tally;
    MeshCost slowest;
    ParallelJob job;
    double began = 0;
    double settling = 0;
    MeshStage stage;

    void begin(ref const LocalWorld world, uint workerCount, ubyte dimension, Deadline until, Help help) {
        prepare(world, workerCount, dimension);
        deadline = until;
        job = ParallelJob(&meshJob, &this, until, world.graph.chunks.pending().length);
        job.help = help;
        began = nowMilliseconds();
        stage = MeshStage.open;
    }

    void settle(ref Graph target, ref Streamer scanner, uint listVersion) {
        settling = nowMilliseconds();
        foreach (_; 0 .. job.count) {
            target.chunks.takeChanged();
        }
        tallyPass(nowMilliseconds() - began);
        settleWaits(target, scanner);
        settleDeferred(target, listVersion);
        settleGlow(target);
        requeueWaiting(target);
        settling = nowMilliseconds() - settling;
        stage = MeshStage.joined;
    }

    void tallyTail(double stopped) {
        double last = stopped;
        foreach (ref worker; workers.slice()) {
            last = higherOf(last, worker.ended);
        }
        tally.tail.add(last - stopped);
    }

    bool isStopped() const {
        return atomicLoad(job.pace) == Pace.late;
    }

    bool isLate(double now) {
        return deadline.hasPassed(now) || isStopped();
    }

    void tallyPass(double openMilliseconds) {
        tally.openMilliseconds += openMilliseconds;
        foreach (ref worker; workers.slice()) {
            tally.calls += worker.meshed;
            tally.workerMilliseconds += worker.busyMilliseconds;
            if (worker.slowest.milliseconds > slowest.milliseconds) {
                slowest = worker.slowest;
            }
        }
    }

    void prepare(ref const LocalWorld world, uint workerCount, ubyte dimension) {
        graph = &world.graph;
        streamer = &world.streamer;
        nearby = &world.nearby[world.published];
        while (workers.length < workerCount) {
            workers.append(WorkerMeshes.init);
            workers.ptr[workers.length - 1].mesher.setup(dimension);
        }
        foreach (i; 0 .. workers.length) {
            workers.ptr[i].slowest = MeshCost.init;
            workers.ptr[i].busyMilliseconds = 0;
            workers.ptr[i].meshed = 0;
            workers.ptr[i].faces.clear();
            workers.ptr[i].details.clear();
            workers.ptr[i].records.clear();
            if (zone.nearby !is null && workers.ptr[i].sampler.scratch is null) {
                workers.ptr[i].sampler.setup();
            }
            workers.ptr[i].waiting.clear();
            workers.ptr[i].dropped.clear();
            workers.ptr[i].awaited.clear();
            workers.ptr[i].awaiting.clear();
            workers.ptr[i].deferred.clear();
            workers.ptr[i].unapplied.clear();
        }
    }

    void settleDeferred(ref Graph target, uint listVersion) {
        if (listVersion != heldVersion) {
            size_t kept = 0;
            foreach (entry; held.slice()) {
                if (isComing(entry.coming)) {
                    held.ptr[kept] = entry;
                    kept += 1;
                } else if (target.chunks.at(entry.coming).state != ChunkState.populated) {
                    target.markChanged(entry.waiter);
                }
            }
            held.length = kept;
            heldVersion = listVersion;
        }
        foreach (ref worker; workers.slice()) {
            foreach (entry; worker.deferred.slice()) {
                if (held.length < MOST_DEFERRED) {
                    held.append(entry);
                }
            }
        }
    }

    bool isComing(ChunkSlot chunk) const {
        return isComingIn(*graph, *streamer, *nearby, chunk);
    }

    void settleWaits(ref Graph target, ref Streamer scanner) {
        foreach (ref worker; workers.slice()) {
            foreach (ref record; worker.records.slice()) {
                target.chunks.waits.forget(record.slot);
            }
        }
        foreach (ref worker; workers.slice()) {
            foreach (ref record; worker.records.slice()) {
                if (target.chunks.has(record.slot.slot)) {
                    Drawn drawn = Drawn.whole;
                    if (record.read == Neighbourhood.partial) {
                        drawn = Drawn.partial;
                    }
                    target.chunks.existing(record.slot).drawn = drawn;
                    target.chunks.existing(record.slot).drawnLevel = record.level;
                    target.chunks.existing(record.slot).unmarkFineWaiting();
                }
            }
            foreach (slot; worker.unapplied.slice()) {
                if (target.chunks.has(slot.slot)) {
                    target.chunks.existing(slot).markFineWaiting();
                }
            }
            foreach (entry; worker.awaiting.slice()) {
                foreach (awaited; worker.awaited.ptr[entry.offset .. entry.offset + entry.count]) {
                    Registration registration = Registration.meshed;
                    if (entry.registration == Registration.deferred && awaited.part < CORNER_COUNT && isComing(ChunkSlot(awaited.slot, cast(Corner) awaited.part))) {
                        registration = Registration.deferred;
                    }
                    target.chunks.waits.await(awaited, entry.waiter, registration);
                    if (awaited.part < CORNER_COUNT && isAwaitingScan(ChunkSlot(awaited.slot, cast(Corner) awaited.part))) {
                        scanner.awaitScan(awaited.slot);
                    }
                }
            }
        }
    }

    bool isAwaitingScan(ChunkSlot chunk) const {
        return graph.chunks.at(chunk).state == ChunkState.fresh && isComing(chunk);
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

    void forgetUnloaded(const(Unloaded)[] unloaded) {
        if (unloaded.length > 0) {
            foreach (released; unloaded) {
                gone.cover(released.slot + 1);
                gone.set(released.slot);
            }
            size_t kept = 0;
            foreach (entry; held.slice()) {
                if (!isGone(entry.waiter.slot) && !isGone(entry.coming.slot)) {
                    held.ptr[kept] = entry;
                    kept += 1;
                }
            }
            held.length = kept;
            foreach (released; unloaded) {
                gone.clear(released.slot);
            }
        }
    }

    bool isGone(uint slot) const {
        return slot < gone.count() && gone.has(slot);
    }

    void forgetWorld() {
        held.clear();
    }

    void settleGlow(ref Graph target) {
        foreach (ref worker; workers.slice()) {
            foreach (ref record; worker.records.slice()) {
                if (target.chunks.has(record.slot.slot)) {
                    target.chunks.existing(record.slot).glow = record.glow;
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
            workers.ptr[i].awaited.release();
            workers.ptr[i].awaiting.release();
            workers.ptr[i].deferred.release();
            workers.ptr[i].unapplied.release();
        }
        workers.release();
        held.release();
        gone.release();
    }
}

bool isComingIn(ref const Graph graph, ref const Streamer streamer, ref const NearbyScratch nearby, ChunkSlot chunk) {
    ChunkState state = graph.chunks.at(chunk).state;
    if (state == ChunkState.generating) {
        return true;
    } else if (state == ChunkState.fresh && streamer.isScanPending(chunk.slot)) {
        MaybeIndex!uint index = nearby.indexOf(chunk.slot);
        return index.exists && streamer.isInRange(graph, nearby.nodes.ptr[index.value], chunk.corner);
    } else {
        return false;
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

Maybe!ChunkSlot comingAmong(const(MeshBatch)* batch, const(Awaited)[] lacked) {
    foreach (awaited; lacked) {
        if (awaited.part < CORNER_COUNT && batch.isComing(ChunkSlot(awaited.slot, cast(Corner) awaited.part))) {
            return Maybe!ChunkSlot.of(ChunkSlot(awaited.slot, cast(Corner) awaited.part));
        }
    }
    return Maybe!ChunkSlot.init;
}

void meshJob(void* context, size_t index, uint worker) {
    MeshBatch* batch = cast(MeshBatch*) context;
    meshSlot(batch, batch.graph.chunks.pending()[index], worker);
}

void meshSlot(MeshBatch* batch, ChunkSlot slot, uint worker) {
    const(Graph)* graph = batch.graph;
    const(Chunk)* chunk = graph.chunks.at(slot);
    WorkerMeshes* output = &batch.workers.ptr[worker];
    if (chunk.state == ChunkState.populated && !chunk.voxels.isOpaqueFill() && output.meshed > 0 && batch.isLate(nowMilliseconds())) {
        output.waiting.append(slot);
    } else if (chunk.state == ChunkState.populated && chunk.voxels.isOpaqueFill()) {
        output.records.append(MeshRecord(slot, graph.chunks.blockOf(slot.slot), cast(uint) output.faces.length, 0, cast(uint) output.details.length, 0, Glow.none, Blended.none, Level.fine));
    } else if (chunk.state == ChunkState.populated) {
        foreach (direction; DIRECTIONS) {
            Maybe!ChunkSlot neighbor = (*graph).chunkNeighborSlot(slot, direction);
            if (neighbor.exists && graph.chunks.at(neighbor.value).state == ChunkState.dropped) {
                output.dropped.append(neighbor.value);
            }
        }
        if ((*graph).isBesideUnsettled(slot)) {
            output.waiting.append(slot);
        } else {
            meshChunk(batch, *output, chunk, slot);
        }
    }
}

void meshChunk(MeshBatch* batch, ref WorkerMeshes output, const(Chunk)* chunk, ChunkSlot slot) {
    const(Graph)* graph = batch.graph;
    Level level = Level.coarse;
    if (batch.fine.nearby is null || batch.fine.holds(slot) || (chunk.drawn != Drawn.none && chunk.drawnLevel == Level.fine && batch.keptFine.holds(slot)) || batch.zone.holds(slot) || graph.layout.dimension % COARSE_SCALE != 0) {
        level = Level.fine;
    }
    double began = nowMilliseconds();
    Meshed made = output.mesher.mesh(*graph, slot, level);
    output.meshed += 1;
    output.ended = nowMilliseconds();
    double took = output.ended - began;
    output.busyMilliseconds += took;
    if (took > output.slowest.milliseconds) {
        output.slowest = MeshCost(took, cast(uint) made.quads.length, level);
    }
    settleMeshed(batch, output, slot, made, level);
}

void settleMeshed(MeshBatch* batch, ref WorkerMeshes output, ChunkSlot slot, ref const Meshed made, Level level) {
    const(Graph)* graph = batch.graph;
    const(Chunk)* chunk = graph.chunks.at(slot);
    const(Awaited)[] lacked = output.mesher.awaited.slice();
    Maybe!ChunkSlot awaitedComing;
    if (made.read != Neighbourhood.whole && chunk.drawn != Drawn.whole) {
        awaitedComing = comingAmong(batch, lacked);
    }
    bool applied = made.read == Neighbourhood.whole || (chunk.drawn != Drawn.whole && !awaitedComing.exists);
    if (lacked.length > 0) {
        Registration registration = Registration.meshed;
        if (!applied && chunk.drawn != Drawn.whole) {
            registration = Registration.deferred;
        }
        output.awaiting.append(Awaiting(slot, cast(uint) output.awaited.length, cast(uint) lacked.length, registration));
        output.awaited.appendAll(lacked);
    }
    if (applied) {
        const(Quad)[] meshed = made.quads;
        MeshRecord record = MeshRecord(slot, graph.chunks.blockOf(slot.slot), cast(uint) output.faces.length, cast(uint) meshed.length, cast(uint) output.details.length, 0, made.glow, made.blended, level, made.read, facesDigestOf(meshed), 0);
        output.faces.appendAll(meshed);
        if (batch.zone.holds(slot)) {
            sampleDetails(*graph, slot, meshed, output);
            record.detailCount = record.count;
            record.detailsDigest = detailsDigestOf(output.details.slice()[record.detailOffset .. $]);
        }
        output.records.append(record);
    } else if (chunk.drawn != Drawn.whole) {
        output.deferred.append(PutOff(slot, awaitedComing.value));
        output.unapplied.append(slot);
    } else {
        output.unapplied.append(slot);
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

int solidSideStep(Facing facing) {
    if (facing == Facing.inward) {
        return 0;
    } else {
        return 1;
    }
}
