module client.meshing;

import core.stdc.math : asinh, pow, sqrt;
import core.stdc.stdlib : free, malloc;
import core.stdc.string : memcpy;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import client.detail : DetailSampler, DetailZone, FaceDetail;
import client.marks : MARK_SIDES, columnOfJoins;
import common.color : srgbToLinear;
import common.graph : Graph;
import common.material : ByteColor, clearMaterials = clear, glowing, has, isHidden, isMarkJoined, isOccluding, isSeeThrough, isShownAgainst, materialColors, marked;
import common.neighbors : CellHop, DeepCell, HOP_ORDERS, HOP_ORDER_COUNT, acrossBorder, chunkNeighborSlot, deepCell, hasGlowAround, hopCell, hopOrdersOf, indexIn, isCellOccupied, isOutside, materialNear, mirrored, touchChunksSurrounding;
import common.node : COARSE_SCALE, Chunk, ChunkLayout, ChunkSlot, ChunkState, Glow, Level, Voxels, cellCount, cellIndex;
import geometry.cube : AXIS_COUNT, Axis, AxisMap, DIRECTIONS, beyondBoundary, boundaryOf;
import geometry.honeycomb : Corner, across, axisMaps, cubeScale;
import geometry.lorentz : Vec4;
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
enum uint MATERIAL_MASK = 0xFF;
enum uint CHUNK_SEED_SHIFT = 40;
enum uint CELL_SEED_SHIFT = 2;
enum uint SEEN_BITS = 32;
enum uint SEEN_WORDS = (ubyte.max + 1) / SEEN_BITS;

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
    uint light;
    uint padding;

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
        return Quad(cast(uint) voxel.x | cast(uint) voxel.y << COORD_BITS | cast(uint) voxel.z << (2 * COORD_BITS) | axisCode << AXIS_SHIFT, packed, 0, 0);
    }

    Vec3!int voxel() const {
        return Vec3!int(posAxis & COORD_MASK, (posAxis >> COORD_BITS) & COORD_MASK, (posAxis >> (2 * COORD_BITS)) & COORD_MASK);
    }

    void enlarge(uint scale) {
        Vec3!int at = voxel();
        uint code = posAxis >> AXIS_SHIFT;
        posAxis = cast(uint)(at.x * scale) | cast(uint)(at.y * scale) << COORD_BITS | cast(uint)(at.z * scale) << (2 * COORD_BITS) | code << AXIS_SHIFT;
        padding = scale - 1;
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
        } else if (level == Level.coarse) {
            return Material.none;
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
        if (outside > 1 && level == Level.coarse) {
            return false;
        } else if (outside > 1) {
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

int spanStart(ubyte dimension, int side) {
    return side * dimension;
}

bool isOwnSide(Vec3!int side) {
    return side.x == 0 && side.y == 0 && side.z == 0;
}

enum Presence : ubyte {
    unresolved,
    absent,
    present,
}

struct Mirror {
    ubyte axis;
    byte side;
}

struct MirrorPath {
    Mirror[AXIS_COUNT] mirrors;
    ubyte count;

    bool opEquals(ref const MirrorPath other) const {
        return count == other.count && mirrors[0 .. count] == other.mirrors[0 .. other.count];
    }

    Vec3!int sides() const {
        Vec3!int made;
        foreach (mirror; mirrors[0 .. count]) {
            made[mirror.axis] = mirror.side;
        }
        return made;
    }

    bool crossing(Mirror mirror) {
        if (count > 0 && mirrors[count - 1] == mirror) {
            count -= 1;
            return true;
        }
        foreach (held; mirrors[0 .. count]) {
            if (held.axis == mirror.axis) {
                return false;
            }
        }
        mirrors[count] = mirror;
        count += 1;
        return true;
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

Vec3!int extendedCell(ubyte dimension, ref const MirrorPath path, Vec3!int cell) {
    Vec3!int made = cell;
    foreach (mirror; path.mirrors[0 .. path.count]) {
        if (mirror.side > 0) {
            made[mirror.axis] = 2 * dimension - 1 - cell[mirror.axis];
        } else {
            made[mirror.axis] = -1 - cell[mirror.axis];
        }
    }
    return made;
}

struct Hops {
    MirrorPath path;
    Axis[AXIS_COUNT] label;
}

Hops pathOf(Corner corner, Vec3!int side, uint order) {
    MirrorPath path;
    Axis[AXIS_COUNT] label = [Axis.x, Axis.y, Axis.z];
    Corner at = corner;
    Vec3!int left = side;
    while (left.x != 0 || left.y != 0 || left.z != 0) {
        size_t tried = 0;
        size_t own = 0;
        bool found = false;
        while (!found) {
            own = 0;
            while (own < AXIS_COUNT && !(label[own] == HOP_ORDERS[order][tried] && left[own] != 0)) {
                own += 1;
            }
            if (own < AXIS_COUNT) {
                found = true;
            } else {
                tried += 1;
            }
        }
        path.mirrors[path.count] = Mirror(cast(ubyte) own, cast(byte) left[own]);
        path.count += 1;
        if (left[own] > 0) {
            Axis hopped = label[own];
            AxisMap map = at.axisMaps[hopped];
            foreach (axis; 0 .. AXIS_COUNT) {
                label[axis] = map.to[label[axis]];
            }
            at = at.across[hopped];
        }
        left[own] = 0;
    }
    return Hops(path, label);
}

struct Beside {
    const(Chunk)* chunk;
    Vec3!int from;
    Vec3!int origin;
    Vec3!int[AXIS_COUNT] steps;
    MirrorPath path;
    Presence presence;

    Material at(ubyte dimension, Vec3!int cell) const {
        Vec3!int mapped = origin;
        foreach (axis; 0 .. AXIS_COUNT) {
            int along = cell[axis] - from[axis];
            mapped = Vec3!int(mapped.x + steps[axis].x * along, mapped.y + steps[axis].y * along, mapped.z + steps[axis].z * along);
        }
        return chunk.voxels.at(indexIn(dimension, mapped));
    }

    Vec3!int extendedOf(Vec3!int local) const {
        Vec3!int made = from;
        foreach (axis; 0 .. AXIS_COUNT) {
            foreach (onto; 0 .. AXIS_COUNT) {
                if (steps[axis][onto] != 0) {
                    made[axis] += (local[onto] - origin[onto]) * steps[axis][onto];
                }
            }
        }
        return made;
    }
}

bool hasGlowingCell(const(Voxels) voxels) {
    return !voxels.isUniform() || glowing.has(voxels.fill);
}

Vec3!int chunkCell(ubyte dimension, ref const MirrorPath path, Vec3!int extended) {
    Vec3!int made = extended;
    foreach (mirror; path.mirrors[0 .. path.count]) {
        made[mirror.axis] = mirrored(dimension, extended[mirror.axis]);
    }
    return made;
}

enum uint REGIONS = 27;

size_t regionOf(Vec3!int side) {
    return (side.x + 1) + 3 * (side.y + 1) + 9 * (side.z + 1);
}

struct CellGeometry {
    double scale;
    double ratio;
    double span;
    ubyte dimension;
    double[2 * ubyte.max + 2] halves;

    static CellGeometry of(ChunkLayout layout) {
        CellGeometry made = CellGeometry(cubeScale(), layout.cellRatio, layout.cubeSpan, layout.dimension);
        foreach (half; 0 .. 2 * layout.dimension + 1) {
            made.halves[half] = made.scale * (1 - pow(made.ratio, half * 0.5)) / made.span;
        }
        return made;
    }

    double klein(double grid) const {
        return halves[cast(size_t)(grid * 2)];
    }

    Vec4!double point(Vec3!double grid) const {
        Vec4!double made = Vec4!double([klein(grid.x), klein(grid.y), klein(grid.z), 1]);
        return made.toPoint().v;
    }

    Vec4!double plane(size_t axis, double grid) const {
        Vec4!double made;
        made.c[axis] = 1;
        made.c[3] = klein(grid);
        return made.toNormal().v;
    }

    Vec4!double reflected(Vec4!double v, Mirror mirror) const {
        Vec4!double made = v;
        if (mirror.side < 0) {
            made.c[mirror.axis] = -v.c[mirror.axis];
        } else {
            double along = 2 * (v.c[mirror.axis] - scale * v.c[3]) / (1 - scale * scale);
            made.c[mirror.axis] -= along;
            made.c[3] -= along * scale;
        }
        return made;
    }

    Vec4!double outOf(Vec4!double v, ref const MirrorPath path) const {
        Vec4!double made = v;
        foreach_reverse (mirror; path.mirrors[0 .. path.count]) {
            made = reflected(made, mirror);
        }
        return made;
    }

    Vec4!double into(Vec4!double v, ref const MirrorPath path) const {
        Vec4!double made = v;
        foreach (mirror; path.mirrors[0 .. path.count]) {
            made = reflected(made, mirror);
        }
        return made;
    }

    double faceArea(Vec3!int cell, size_t axis, int side) const {
        Vec3!double center = Vec3!double(cell.x + 0.5, cell.y + 0.5, cell.z + 0.5);
        center[axis] += 0.5 * side;
        Vec4!double middle = point(center);
        Vec3!double towardB = center;
        towardB[(axis + 1) % AXIS_COUNT] += 0.5;
        Vec3!double towardC = center;
        towardC[(axis + 2) % AXIS_COUNT] += 0.5;
        Vec4!double alongB = tangentToward(middle, point(towardB));
        Vec4!double alongC = tangentToward(middle, point(towardC));
        double lengthB = sqrt(alongB.minkowski(alongB));
        double lengthC = sqrt(alongC.minkowski(alongC));
        double cosine = alongB.minkowski(alongC) / (lengthB * lengthC);
        return 4 * asinh(lengthB) * asinh(lengthC) * sqrt(1 - cosine * cosine);
    }

    double cutoffCosh() const {
        return 1 / sqrt(1 - scale * scale);
    }
}

Vec4!double tangentToward(Vec4!double from, Vec4!double to) {
    return to + from * from.minkowski(to);
}

struct Emitter {
    Vec4!double at;
    Vec4!double normal;
    double[COLOR_PARTS] power;
}

enum uint COLOR_PARTS = 3;
enum uint IRRADIANCE_BITS = 10;
enum uint IRRADIANCE_MOST = (1 << IRRADIANCE_BITS) - 1;
enum double DONE_ALONG = 1 - 1e-9;

uint packedIrradiance(double[COLOR_PARTS] irradiance) {
    uint packed = 0;
    foreach (part; 0 .. COLOR_PARTS) {
        double reflected = irradiance[part] / PI;
        uint code = IRRADIANCE_MOST;
        if (reflected < 1) {
            code = cast(uint)(sqrt(reflected) * IRRADIANCE_MOST + 0.5);
        }
        packed |= code << (IRRADIANCE_BITS * part);
    }
    return packed;
}

struct Mesher {
    Quad* quads;
    Material* padded;
    Material* coarsePadded;
    Array!Emitter emitters;
    Beside[REGIONS * HOP_ORDER_COUNT] besides;
    CellClass[ubyte.max + 1] classes;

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
        emitters.release();
        quads = null;
        padded = null;
        coarsePadded = null;
    }

    Meshed mesh(ref const Graph graph, ChunkSlot chunk, Lighting lighting, Level level) {
        pad(graph, chunk);
        ulong seed = graph.idAt(chunk.slot).spice() ^ (cast(ulong) chunk.corner << CHUNK_SEED_SHIFT);
        bool uniform = graph.chunks.at(chunk).voxels.isUniform();
        uint[SEEN_WORDS] seen;
        Quad[] made;
        final switch (level) {
            case Level.fine:
                uint stride = 1;
                if (uniform) {
                    stride = graph.layout.dimension;
                }
                ChunkCells cells = ChunkCells(classes.ptr, padded, &graph, chunk, graph.layout.dimension, stride, seed, Level.fine);
                made = quads[0 .. cells.extractQuads(quads, seen)];
                break;
            case Level.coarse:
                ubyte coarse = cast(ubyte)(graph.layout.dimension / COARSE_SCALE);
                coarsen(graph.layout.dimension, coarse);
                uint stride = 1;
                if (uniform) {
                    stride = coarse;
                }
                ChunkCells cells = ChunkCells(classes.ptr, coarsePadded, &graph, chunk, coarse, stride, seed, Level.coarse);
                made = quads[0 .. cells.extractQuads(quads, seen)];
                foreach (ref quad; made) {
                    quad.light = exposedOf(quad, graph.layout.dimension);
                    quad.enlarge(COARSE_SCALE);
                }
                markCells(graph.chunks.at(chunk).voxels, graph.layout.dimension, seen);
                break;
        }
        Glow glow = glowOf(seen);
        if (lighting == Lighting.lit && (glow == Glow.shown || (graph.lamps == Glow.shown && graph.hasGlowAround(chunk)))) {
            lightQuads(graph, chunk, made, glow);
        }
        return Meshed(made, glow, blendedOf(seen));
    }

    void markCells(const(Voxels) voxels, ubyte dimension, ref uint[SEEN_WORDS] seen) const {
        if (voxels.isUniform()) {
            if (glowing.has(voxels.fill)) {
                seen[voxels.fill.id / SEEN_BITS] |= 1u << (voxels.fill.id % SEEN_BITS);
            }
        } else {
            foreach (material; voxels.cells(dimension)) {
                if (glowing.has(material)) {
                    seen[material.id / SEEN_BITS] |= 1u << (material.id % SEEN_BITS);
                }
            }
        }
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

    const(Beside)* besideOf(ref const Graph graph, ChunkSlot chunk, Vec3!int side, uint order) {
        ubyte dimension = graph.layout.dimension;
        Beside* beside = &besides[regionOf(side) * HOP_ORDER_COUNT + order];
        if (beside.presence == Presence.unresolved) {
            beside.from = Vec3!int(spanStart(dimension, side.x), spanStart(dimension, side.y), spanStart(dimension, side.z));
            Hops hops = pathOf(chunk.corner, side, order);
            beside.path = hops.path;
            Maybe!DeepCell origin = graph.deepCell(chunk, beside.from, order);
            beside.presence = Presence.absent;
            if (origin.exists) {
                beside.presence = Presence.present;
                beside.chunk = graph.chunks.at(origin.value.chunk);
                beside.origin = origin.value.cell;
                foreach (axis; 0 .. AXIS_COUNT) {
                    Vec3!int step;
                    step[hops.label[axis]] = 1;
                    if (side[axis] != 0) {
                        step[hops.label[axis]] = -1;
                    }
                    beside.steps[axis] = step;
                }
            }
        }
        return beside;
    }

    Maybe!uint orderAlong(ref const Graph graph, ChunkSlot chunk, ref const MirrorPath path) {
        Vec3!int side = path.sides();
        uint orders = hopOrdersOf(graph.layout.dimension, Vec3!int(spanStart(graph.layout.dimension, side.x), spanStart(graph.layout.dimension, side.y), spanStart(graph.layout.dimension, side.z)));
        uint order = 0;
        while (order < orders && besideOf(graph, chunk, side, order).path != path) {
            order += 1;
        }
        if (order < orders) {
            return Maybe!uint.of(order);
        } else {
            return Maybe!uint.init;
        }
    }

    bool isFirstOrderOf(ref const Graph graph, ChunkSlot chunk, Vec3!int side, uint order) {
        uint earlier = 0;
        while (earlier < order && besideOf(graph, chunk, side, earlier).path != besideOf(graph, chunk, side, order).path) {
            earlier += 1;
        }
        return earlier == order;
    }

    Maybe!Material materialOn(ref const Graph graph, ChunkSlot chunk, ref const MirrorPath path, Vec3!int cell) {
        return materialIn(graph.layout.dimension, besideAlong(graph, chunk, path), path, cell);
    }

    MaybeIndex!uint besideAlong(ref const Graph graph, ChunkSlot chunk, ref const MirrorPath path) {
        Maybe!uint order = orderAlong(graph, chunk, path);
        if (order.exists && besideOf(graph, chunk, path.sides(), order.value).presence == Presence.present) {
            return MaybeIndex!uint.of(cast(uint)(regionOf(path.sides()) * HOP_ORDER_COUNT + order.value));
        } else {
            return MaybeIndex!uint.init;
        }
    }

    Maybe!Material materialIn(ubyte dimension, MaybeIndex!uint beside, ref const MirrorPath path, Vec3!int cell) const {
        if (beside.exists) {
            return Maybe!Material.of(besides[beside.value].at(dimension, extendedCell(dimension, path, cell)));
        } else {
            return Maybe!Material.init;
        }
    }

    void gatherEmitters(ref const Graph graph, ChunkSlot chunk, ref const CellGeometry geometry, Vec3!int side, uint order, Glow own) {
        ubyte dimension = graph.layout.dimension;
        const(Beside)* beside = besideOf(graph, chunk, side, order);
        if (beside.presence == Presence.present && (beside.chunk.isGlowing || (isOwnSide(side) && own == Glow.shown)) && hasGlowingCell(beside.chunk.voxels)) {
            MirrorPath path = beside.path;
            foreach (index; 0 .. cellCount(dimension)) {
                Material lamp = beside.chunk.voxels.at(index);
                if (glowing.has(lamp)) {
                    Vec3!int local = Vec3!int(cast(int)(index % dimension), cast(int)(index / dimension % dimension), cast(int)(index / (dimension * dimension)));
                    addLampFaces(graph, chunk, geometry, path, chunkCell(dimension, path, beside.extendedOf(local)), lamp);
                }
            }
        }
    }

    void addLampFaces(ref const Graph graph, ChunkSlot chunk, ref const CellGeometry geometry, ref const MirrorPath path, Vec3!int cell, Material lamp) {
        ByteColor color = materialColors.ptr[lamp.id];
        double[COLOR_PARTS] radiance = [srgbToLinear(color.red / 255.0f), srgbToLinear(color.green / 255.0f), srgbToLinear(color.blue / 255.0f)];
        foreach (direction; DIRECTIONS) {
            Vec3!int next = cell;
            next[direction.axis] += direction.sign;
            Maybe!Material beyond = materialAcross(graph, chunk, path, next);
            if (beyond.exists && !isOccluding(beyond.value)) {
                int side = direction.sign;
                Vec3!double center = Vec3!double(cell.x + 0.5, cell.y + 0.5, cell.z + 0.5);
                center[direction.axis] += 0.5 * side;
                Vec4!double normal = geometry.plane(direction.axis, center[direction.axis]) * side;
                double area = geometry.faceArea(cell, direction.axis, side);
                Emitter made = Emitter(geometry.outOf(geometry.point(center), path), geometry.outOf(normal, path));
                foreach (part; 0 .. COLOR_PARTS) {
                    made.power[part] = radiance[part] * area;
                }
                emitters.append(made);
            }
        }
    }

    Maybe!Material materialAcross(ref const Graph graph, ChunkSlot chunk, ref const MirrorPath path, Vec3!int cell) {
        ubyte dimension = graph.layout.dimension;
        MirrorPath reached = path;
        Vec3!int at = cell;
        foreach (axis; 0 .. AXIS_COUNT) {
            if (isOutside(dimension, at[axis])) {
                Mirror crossed = Mirror(cast(ubyte) axis, cast(byte) sideOf(dimension, at[axis]));
                if (!reached.crossing(crossed)) {
                    return Maybe!Material.init;
                }
                at[axis] = mirrored(dimension, at[axis]);
            }
        }
        return materialOn(graph, chunk, reached, at);
    }

    bool isLitThrough(ref const Graph graph, ChunkSlot chunk, ref const CellGeometry geometry, Vec4!double from, Vec3!int start, Vec4!double to) {
        ubyte dimension = graph.layout.dimension;
        MirrorPath path;
        MaybeIndex!uint beside = besideAlong(graph, chunk, path);
        Vec4!double near = from;
        Vec4!double far = to;
        Vec3!int cell = start;
        double along = 0;
        bool open = true;
        bool known = true;
        while (open && known && along < DONE_ALONG) {
            double nearest = 1;
            Mirror exit;
            foreach (axis; 0 .. AXIS_COUNT) {
                double heading = near.c[3] * far.c[axis] - near.c[axis] * far.c[3];
                if (heading != 0) {
                    int step = 0;
                    if (heading > 0) {
                        step = 1;
                    }
                    double k = geometry.halves[2 * (cell[axis] + step)];
                    double before = near.c[axis] - k * near.c[3];
                    double after = far.c[axis] - k * far.c[3];
                    double crossing = before / (before - after);
                    if (crossing > along && crossing < nearest) {
                        nearest = crossing;
                        exit = Mirror(cast(ubyte) axis, cast(byte)(step * 2 - 1));
                    }
                }
            }
            along = nearest;
            if (along < DONE_ALONG) {
                cell[exit.axis] += exit.side;
                if (isOutside(dimension, cell[exit.axis])) {
                    known = path.crossing(exit);
                    near = geometry.reflected(near, exit);
                    far = geometry.reflected(far, exit);
                    cell[exit.axis] = mirrored(dimension, cell[exit.axis]);
                    if (known) {
                        beside = besideAlong(graph, chunk, path);
                    }
                }
                if (known) {
                    Maybe!Material material = materialIn(dimension, beside, path, cell);
                    known = material.exists;
                    if (known) {
                        open = !isOccluding(material.value);
                    }
                }
            }
        }
        return open;
    }

    void lightQuads(ref const Graph graph, ChunkSlot chunk, Quad[] made, Glow own) {
        ubyte dimension = graph.layout.dimension;
        CellGeometry geometry = CellGeometry.of(graph.layout);
        besides[] = Beside.init;
        emitters.clear();
        foreach (z; -1 .. 2) {
            foreach (y; -1 .. 2) {
                foreach (x; -1 .. 2) {
                    Vec3!int side = Vec3!int(x, y, z);
                    foreach (order; 0 .. hopOrdersOf(dimension, Vec3!int(spanStart(dimension, x), spanStart(dimension, y), spanStart(dimension, z)))) {
                        if (isFirstOrderOf(graph, chunk, side, order)) {
                            gatherEmitters(graph, chunk, geometry, side, order, own);
                        }
                    }
                }
            }
        }
        if (emitters.length > 0) {
            double cutoff = geometry.cutoffCosh();
            foreach (ref quad; made) {
                if (!glowing.has(quad.material())) {
                    quad.light = packedIrradiance(irradianceOn(graph, chunk, geometry, quad, cutoff));
                }
            }
        }
    }

    double[COLOR_PARTS] irradianceOn(ref const Graph graph, ChunkSlot chunk, ref const CellGeometry geometry, Quad quad, double cutoff) {
        size_t axis = quad.axis();
        Vec3!int voxel = quad.voxel();
        Vec3!int open = voxel;
        int facing = 1;
        if ((quad.posAxis >> AXIS_SHIFT & REVERSED_BIT) == 0) {
            open[axis] -= 1;
            facing = -1;
        }
        Vec3!double center = Vec3!double(voxel.x + 0.5, voxel.y + 0.5, voxel.z + 0.5);
        center[axis] = voxel[axis];
        Vec4!double at = geometry.point(center);
        Vec4!double normal = geometry.plane(axis, center[axis]) * facing;
        double[COLOR_PARTS] sum = 0;
        foreach (ref emitter; emitters.slice()) {
            double coshApart = -at.minkowski(emitter.at);
            if (coshApart < cutoff) {
                double received = normal.minkowski(tangentToward(at, emitter.at));
                double sent = emitter.normal.minkowski(tangentToward(emitter.at, at));
                if (received > 0 && sent > 0 && isLitThrough(graph, chunk, geometry, at, open, emitter.at)) {
                    double sinhSquared = coshApart * coshApart - 1;
                    double share = received * sent / (sinhSquared * sinhSquared);
                    foreach (part; 0 .. COLOR_PARTS) {
                        sum[part] += emitter.power[part] * share;
                    }
                }
            }
        }
        return sum;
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
        uint packed = 0;
        bool special = false;
        foreach (column; 0 .. EXPOSED_COLUMNS) {
            Vec3!int fine;
            fine[(axis + 1) % AXIS_COUNT] = solid[(axis + 1) % AXIS_COUNT] * COARSE_SCALE + cast(int)(column % COARSE_SCALE);
            fine[(axis + 2) % AXIS_COUNT] = solid[(axis + 2) % AXIS_COUNT] * COARSE_SCALE + cast(int)(column / COARSE_SCALE);
            Material found = Material.none;
            int depth = 0;
            while (depth < COARSE_SCALE && found == Material.none) {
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
    Lighting lighting;
    Level level;
}

enum Lighting : ubyte {
    lit,
    unlit,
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
    DetailZone lit;
    DetailZone fine;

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
    if (chunk.state == ChunkState.populated && chunk.voxels.isOpaqueFill()) {
        output.records.append(MeshRecord(slot, graph.chunks.blockOf(slot.slot), cast(uint) output.faces.length, 0, cast(uint) output.details.length, 0, Glow.none, Blended.none, Lighting.lit, Level.fine));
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
            Lighting lighting = Lighting.unlit;
            if (batch.lit.nearby is null || batch.lit.holds(slot)) {
                lighting = Lighting.lit;
            }
            Level level = Level.coarse;
            if (batch.fine.nearby is null || batch.fine.holds(slot) || batch.zone.holds(slot) || graph.layout.dimension % COARSE_SCALE != 0) {
                level = Level.fine;
            } else {
                lighting = Lighting.unlit;
            }
            Meshed made = output.mesher.mesh(*graph, slot, lighting, level);
            const(Quad)[] meshed = made.quads;
            MeshRecord record = MeshRecord(slot, graph.chunks.blockOf(slot.slot), cast(uint) output.faces.length, cast(uint) meshed.length, cast(uint) output.details.length, 0, made.glow, made.blended, lighting, level);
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
