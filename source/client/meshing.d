module client.meshing;

import core.stdc.stdlib : free, malloc;
import core.stdc.string : memcpy;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import client.marks : MARK_SIDES, columnOfJoins;
import common.finish : Finish;
import common.graph : Graph;
import common.lightfield : ChunkLight, GLOW_CHANNELS, LEVEL_BITS, glowIn, skyIn;
import common.material : MOST_CLEAR_MATERIALS, Material, Materials, NOT_CLEAR, clearSlotOf, has, isFinishable, isHidden, isMarkJoined, isSeeThrough, isShownAgainst;
import common.neighbors : CellHop, DeepCell, Lacking, Neighborhood, acrossBorder, borderCrossed, chunkNeighborSlot, deepCell, hopCell, indexIn, isInside, isOutside, materialNear, neighborAxisMap, outsideAxes;
import common.node : Awaited, COARSE_SCALE, Chunk, ChunkId, ChunkSlot, ChunkState, Glow, Level, cellIndex, glowOf;
import common.signs : SIGN_SLOTS;
import common.worldgen.gravity : stepUpAt, stepUpIn;
import geometry.cube : AXIS_COUNT, Axis, AxisMap, DIRECTIONS, Direction, Sign, beyondBoundary, boundaryOf;
import geometry.honeycomb : CORNER_COUNT, Corner, HONEYCOMB, faces;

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
enum uint GROWN_MASK = 3;
enum uint GROWN_UNKNOWN = AXIS_COUNT;
immutable int[2] RUN_STEPS = [-1, 1];
static assert(GROWN_UNKNOWN <= GROWN_MASK && GROWN_MASK < 1 << GRAIN_VARIANT_BITS);
enum ulong VERTEX_SALT = 0xD6E8FEB86659FD93;
enum uint VERTEX_COORD_BITS = 8;
enum uint HIGH_MASKS = 1 << AXIS_COUNT;
enum uint SEEN_BITS = 32;
enum uint COARSE_BIT = 1 << 4;
enum uint WATER_SHIFT = 5;
enum uint SURFACE_SHIFT = 8;
enum uint RISE_SHIFT = SURFACE_SHIFT + CORNERS_PER_FACE;
enum uint RISE_BIT = 1 << (RISE_SHIFT + 2);
enum uint LETTERED_BIT = 1 << (RISE_SHIFT + 3);
static assert(LETTERED_BIT < 1 << WINDOW_SHIFT);
enum uint SIGN_SHIFT = WINDOW_SHIFT + WINDOW_BITS;
static assert(SIGN_SLOTS < 1 << (uint.sizeof * 8 - SIGN_SHIFT));
enum uint LETTERS_SWAPPED = 1 << 0;
enum uint LETTERS_TURNED_ACROSS = 1 << 1;
enum uint LETTERS_TURNED_DOWN = 1 << 2;
enum uint LETTERS_BLANK = 1 << 3;
static assert(MOST_CLEAR_MATERIALS < 1 << (COORD_BITS - WATER_SHIFT));
enum uint CLOSED_BITS = 2;
enum uint MOST_CLOSED = (1 << CLOSED_BITS) - 1;
enum uint SEEN_WORDS = (ubyte.max + 1) / SEEN_BITS;

enum Facing : ubyte {
    outward,
    inward,
}

struct Quad {
    uint posAxis;
    uint materialWindow;
    uint exposed;
    uint glow;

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

CellClass classOf(ref const Materials materials, Material material) {
    if (material == Material.none) {
        return CellClass.empty;
    } else if (materials.isSeeThrough(material) || materials.isHidden(material)) {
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

enum uint SKY_BITS = LEVEL_BITS + 1;
enum uint SKY_SHIFT = CLOSED_BITS * CORNERS_PER_FACE;
static assert(SKY_SHIFT + SKY_BITS * CORNERS_PER_FACE == uint.sizeof * 8);
enum uint HUE_BITS = 4;
enum uint MOST_HUE = (1 << HUE_BITS) - 1;
enum uint HUE_SHIFT = LEVEL_BITS * CORNERS_PER_FACE;
static assert(HUE_SHIFT + HUE_BITS * GLOW_CHANNELS == uint.sizeof * 8);

struct CellLevels {
    uint sky;
    uint[GLOW_CHANNELS] glow;
    uint cells;

    void add(CellLevels other) {
        sky += other.sky;
        foreach (channel; 0 .. GLOW_CHANNELS) {
            glow[channel] += other.glow[channel];
        }
        cells += other.cells;
    }

    uint skyShare() const {
        if (cells == 0) {
            return 0;
        } else {
            return (2 * sky + cells / 2) / cells;
        }
    }

    uint[GLOW_CHANNELS] glowShare() const {
        uint[GLOW_CHANNELS] made = 0;
        if (cells > 0) {
            foreach (channel; 0 .. GLOW_CHANNELS) {
                made[channel] = (glow[channel] + cells / 2) / cells;
            }
        }
        return made;
    }
}

CellLevels levelsIn(ref const ChunkLight light, size_t index) {
    CellLevels made;
    ushort glow = light.glowAt(index);
    made.sky = skyIn(light.airAt(index));
    foreach (channel; 0 .. GLOW_CHANNELS) {
        made.glow[channel] = glowIn(glow, channel);
    }
    made.cells = 1;
    return made;
}

struct FaceGlow {
    uint[GLOW_CHANNELS][CORNERS_PER_FACE] levels;

    uint packed() const {
        uint made = 0;
        uint total = 0;
        uint[GLOW_CHANNELS] sums = 0;
        foreach (corner; 0 .. CORNERS_PER_FACE) {
            uint most = 0;
            foreach (channel; 0 .. GLOW_CHANNELS) {
                most = higherOf(most, levels[corner][channel]);
                sums[channel] += levels[corner][channel];
            }
            total += most;
            made |= most << (LEVEL_BITS * corner);
        }
        foreach (channel; 0 .. GLOW_CHANNELS) {
            uint below = lowerOf((total - sums[channel] + CORNERS_PER_FACE / 2) / CORNERS_PER_FACE, MOST_HUE);
            made |= below << (HUE_SHIFT + HUE_BITS * channel);
        }
        return made;
    }
}

size_t axisOf(Vec3!int step) {
    size_t axis = 0;
    while (axis < AXIS_COUNT && step[axis] == 0) {
        axis += 1;
    }
    return axis;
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
    Vec3!int rise;
    ulong[HIGH_MASKS] spices;
    uint spicesKnown;

    ulong spicesAround(Vec3!int at) {
        uint low = 0;
        foreach (axis; 0 .. AXIS_COUNT) {
            if (at[axis] == 0) {
                low |= 1u << axis;
            }
        }
        if ((spicesKnown & (1u << low)) == 0) {
            spices[low] = spicesBeside(low);
            spicesKnown |= 1u << low;
        }
        return spices[low];
    }

    ulong spicesBeside(uint low) {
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

    bool isClosedAt(Vec3!int cell) {
        size_t axis = 0;
        while (axis + 1 < AXIS_COUNT && !isOutside(dimension, cell[axis])) {
            axis += 1;
        }
        return classes[materialBeside(cell, axis).id] == CellClass.plain;
    }

    Material materialAround(Vec3!int cell) {
        if (outsideAxes(dimension, cell) < 2) {
            return padded[paddedIndex(dimension, cell)];
        } else {
            Maybe!DeepCell found = (*graph).deepCell(chunk, cell, 0, *lacking);
            if (found.exists) {
                return graph.chunks.at(found.value.chunk).voxels.at(indexIn(dimension, found.value.cell));
            } else {
                return Material.none;
            }
        }
    }

    size_t riseAxis() const {
        return axisOf(rise);
    }

    bool isOnSurface(Vec3!int vertex, Material water) {
        size_t upward = riseAxis();
        size_t across = (upward + 1) % AXIS_COUNT;
        size_t along = (upward + 2) % AXIS_COUNT;
        uint wetAbove = 0;
        uint openOver = 0;
        foreach (quarter; 0 .. 4) {
            Vec3!int over = vertex;
            over[across] -= quarter & 1;
            over[along] -= quarter >> 1;
            Vec3!int under = over;
            if (rise[upward] > 0) {
                under[upward] -= 1;
            } else {
                over[upward] -= 1;
            }
            Material above = materialAround(over);
            if (above == water) {
                wetAbove += 1;
            } else if (classes[above.id] != CellClass.plain && materialAround(under) == water) {
                openOver += 1;
            }
        }
        return wetAbove == 0 && openOver > 0;
    }

    uint surfaceOf(Vec3!int voxel, size_t axis, Material water) {
        size_t upward = riseAxis();
        if (upward == AXIS_COUNT) {
            return 0;
        } else {
            uint made = cast(uint) upward << RISE_SHIFT;
            if (rise[upward] > 0) {
                made |= RISE_BIT;
            }
            foreach (corner; 0 .. CORNERS_PER_FACE) {
                Vec3!int vertex = voxel;
                vertex[(axis + 1) % AXIS_COUNT] += cast(int)(corner & 1);
                vertex[(axis + 2) % AXIS_COUNT] += cast(int)(corner >> 1);
                if (isOnSurface(vertex, water)) {
                    made |= 1u << (SURFACE_SHIFT + corner);
                }
            }
            return made;
        }
    }

    CellLevels levelsAt(Vec3!int cell) const {
        Vec3!int at = cell;
        ChunkSlot held = chunk;
        bool isReached = true;
        while (isReached && !isInside(dimension, at)) {
            size_t axis = 0;
            while (!isOutside(dimension, at[axis])) {
                axis += 1;
            }
            CellHop hop = (*graph).hopCell(held, at, axis);
            isReached = hop.isPopulated;
            if (isReached) {
                held = hop.chunk.value;
                at = hop.cell;
            }
        }
        if (isReached && graph.chunks.lightAt(held).isLightable()) {
            return levelsIn(*graph.chunks.lightAt(held), indexIn(dimension, at));
        } else {
            return CellLevels.init;
        }
    }

    bool isSurrounded(Vec3!int open, size_t axis) const {
        size_t across = (axis + 1) % AXIS_COUNT;
        size_t along = (axis + 2) % AXIS_COUNT;
        return !isOutside(dimension, open[axis]) && open[across] > 0 && open[across] < dimension - 1 && open[along] > 0 && open[along] < dimension - 1;
    }

    void readWithin(Vec3!int open, size_t across, size_t along, ref uint[3][3] closed, ref CellLevels[3][3] lit) const {
        const(ChunkLight)* light = graph.chunks.lightAt(chunk);
        size_t side = dimension + 2;
        size_t[AXIS_COUNT] paddedSteps = [1, side, side * side];
        size_t[AXIS_COUNT] steps = [1, dimension, cast(size_t) dimension * dimension];
        size_t firstPadded = paddedIndex(dimension, open) - paddedSteps[across] - paddedSteps[along];
        size_t first = indexIn(dimension, open) - steps[across] - steps[along];
        foreach (j; 0 .. 3) {
            foreach (i; 0 .. 3) {
                Material beside = padded[firstPadded + i * paddedSteps[across] + j * paddedSteps[along]];
                if ((i != 1 || j != 1) && classes[beside.id] == CellClass.plain) {
                    closed[j][i] = 1;
                } else {
                    lit[j][i] = levelsIn(*light, first + i * steps[across] + j * steps[along]);
                }
            }
        }
    }

    void readAround(Vec3!int open, size_t across, size_t along, ref uint[3][3] closed, ref CellLevels[3][3] lit) {
        foreach (j; 0 .. 3) {
            foreach (i; 0 .. 3) {
                Vec3!int beside = open;
                beside[across] += cast(int) i - 1;
                beside[along] += cast(int) j - 1;
                if ((i != 1 || j != 1) && isClosedAt(beside)) {
                    closed[j][i] = 1;
                } else {
                    lit[j][i] = levelsAt(beside);
                }
            }
        }
    }

    void lightFace(ref Quad quad, Vec3!int voxel, size_t axis, Facing facing) {
        size_t across = (axis + 1) % AXIS_COUNT;
        size_t along = (axis + 2) % AXIS_COUNT;
        Vec3!int open = voxel;
        open[axis] -= solidSideStep(facing);
        uint[3][3] closed;
        CellLevels[3][3] lit;
        if (isSurrounded(open, axis)) {
            readWithin(open, across, along, closed, lit);
        } else {
            readAround(open, across, along, closed, lit);
        }
        FaceGlow glow;
        foreach (corner; 0 .. CORNERS_PER_FACE) {
            size_t i = 2 * (corner & 1);
            size_t j = 2 * (corner >> 1);
            uint count = closed[1][i] + closed[j][1] + closed[j][i];
            CellLevels sum = lit[1][1];
            sum.add(lit[1][i]);
            sum.add(lit[j][1]);
            if (closed[1][i] + closed[j][1] == 2) {
                count = MOST_CLOSED;
            } else {
                sum.add(lit[j][i]);
            }
            quad.exposed |= count << (CLOSED_BITS * corner) | sum.skyShare() << (SKY_SHIFT + SKY_BITS * corner);
            glow.levels[corner] = sum.glowShare();
        }
        quad.glow = glow.packed();
    }

    uint markWindow(uint window, Vec3!int solid, size_t axis, Material material) {
        uint joined = 0;
        foreach (side; 0 .. MARK_SIDES) {
            Vec3!int next = solid;
            next[(axis + 1 + side / 2) % AXIS_COUNT] += cast(int)(side % 2) * 2 - 1;
            if (graph.materials.isMarkJoined(material, materialBeside(next, axis))) {
                joined |= 1u << side;
            }
        }
        return window / WINDOWS_PER_SIDE * WINDOWS_PER_SIDE + columnOfJoins(joined);
    }

    uint runAlong(DeepCell solid, size_t axis, Material material) const {
        uint run = 1;
        foreach (step; RUN_STEPS) {
            Vec3!int at = solid.cell;
            at[axis] += step;
            while (!isOutside(graph.layout.dimension, at[axis]) && graph.chunks.at(solid.chunk).voxels.at(indexIn(graph.layout.dimension, at)) == material) {
                run += 1;
                at[axis] += step;
            }
        }
        return run;
    }

    bool isLongerRun(uint run, uint other) const {
        return 2 * run > 3 * other;
    }

    uint grownAxis(Vec3!int solid, size_t beyond, Material material) const {
        DeepCell held = heldAt(fineOf(solid), beyond);
        uint grown = grownIn(held, material);
        if (held.chunk == chunk) {
            return grown;
        } else {
            AxisMap map = neighborAxisMap(chunk.corner, borderCrossed(solid, beyond));
            uint own = 0;
            while (own < AXIS_COUNT && map.to[own] != grown) {
                own += 1;
            }
            return own;
        }
    }

    uint grownIn(DeepCell held, Material material) const {
        uint[AXIS_COUNT] runs;
        foreach (axis; 0 .. AXIS_COUNT) {
            runs[axis] = runAlong(held, axis, material);
        }
        uint grown = cast(uint) axisOf((*graph).stepUpIn(held.chunk));
        if (grown == GROWN_UNKNOWN) {
            foreach (uint axis; 0 .. AXIS_COUNT) {
                if (isLongerRun(runs[axis], runs[(axis + 1) % AXIS_COUNT]) && isLongerRun(runs[axis], runs[(axis + 2) % AXIS_COUNT])) {
                    grown = axis;
                }
            }
        } else {
            foreach (uint axis; 0 .. AXIS_COUNT) {
                if (isLongerRun(runs[axis], runs[grown])) {
                    grown = axis;
                }
            }
        }
        return grown;
    }

    DeepCell heldAt(Vec3!int solid, size_t axis) const {
        if (isInside(graph.layout.dimension, solid)) {
            return DeepCell(chunk, solid);
        } else {
            CellHop hop = (*graph).hopCell(chunk, solid, axis);
            return DeepCell(hop.chunk.value, hop.cell);
        }
    }

    ChunkId idOf(ChunkSlot held) const {
        return ChunkId((*graph).idAt(held.slot), held.corner);
    }

    uint signOn(Vec3!int solid, size_t axis) const {
        DeepCell at = heldAt(solid, axis);
        return graph.signs.shownAt(idOf(at.chunk), cast(uint) indexIn(dimension, at.cell));
    }

    Vec3!int fineOf(Vec3!int cell) const {
        Vec3!int fine = cell;
        if (level == Level.coarse) {
            foreach (each; 0 .. AXIS_COUNT) {
                fine[each] = lowerOf(higherOf(cell[each] * COARSE_SCALE, -1), cast(int) graph.layout.dimension);
            }
        }
        return fine;
    }

    uint finishOn(Vec3!int solid, size_t axis) const {
        DeepCell at = heldAt(fineOf(solid), axis);
        const(Finish)* finish = graph.finishes.at(idOf(at.chunk), cast(uint) indexIn(graph.layout.dimension, at.cell));
        if (finish is null) {
            return 0;
        } else {
            return finish.packed();
        }
    }

    Vec3!int riseOf(Vec3!int solid) const {
        if (level == Level.coarse) {
            return rise;
        } else {
            Vec3!int within = solid;
            foreach (each; 0 .. AXIS_COUNT) {
                within[each] = lowerOf(higherOf(solid[each], 0), dimension - 1);
            }
            return (*graph).stepUpAt(chunk, within);
        }
    }

    uint letteringWindow(Vec3!int solid, size_t axis, Facing facing) const {
        Vec3!int lifted = riseOf(solid);
        size_t upward = axisOf(lifted);
        if (upward == AXIS_COUNT || upward == axis) {
            return LETTERS_BLANK;
        } else {
            uint made = 0;
            int rightward = lifted[upward];
            if (facing == Facing.outward) {
                rightward = -rightward;
            }
            if (axis != (upward + 1) % AXIS_COUNT) {
                rightward = -rightward;
            }
            if (upward == (axis + 1) % AXIS_COUNT) {
                made |= LETTERS_SWAPPED;
            }
            if (rightward < 0) {
                made |= LETTERS_TURNED_ACROSS;
            }
            if (lifted[upward] > 0) {
                made |= LETTERS_TURNED_DOWN;
            }
            return made;
        }
    }

    uint extractQuads(Quad* quads, ref uint[SEEN_WORDS] seen) {
        uint count = 0;
        void add(Vec3!int voxel, size_t axis, Facing facing, size_t index, size_t step) {
            Material material = solidMaterial(index, step, facing);
            uint window = windowOf(voxel, axis, index, material);
            if (graph.materials.marked.has(material)) {
                Vec3!int solid = voxel;
                solid[axis] -= 1 - solidSideStep(facing);
                window = markWindow(window, solid, axis, material);
            }
            if (graph.materials.barked.has(material)) {
                Vec3!int solid = voxel;
                solid[axis] -= 1 - solidSideStep(facing);
                window = window & ~GROWN_MASK | grownAxis(solid, axis, material);
            }
            if (graph.materials.lettered.has(material)) {
                Vec3!int solid = voxel;
                solid[axis] -= 1 - solidSideStep(facing);
                window = letteringWindow(solid, axis, facing);
            }
            seen[material.id / SEEN_BITS] |= 1u << (material.id % SEEN_BITS);
            uint water = graph.materials.waterOf(material, besideMaterial(index, step, facing));
            quads[count] = Quad.fromVoxel(voxel, axis, facing, material, window, water);
            if (graph.materials.lettered.has(material)) {
                quads[count].materialWindow |= LETTERED_BIT;
            }
            if (level == Level.fine && graph.materials.writable.has(material)) {
                Vec3!int solid = voxel;
                solid[axis] -= 1 - solidSideStep(facing);
                quads[count].materialWindow |= signOn(solid, axis) << SIGN_SHIFT;
            } else if (graph.finishes.total > 0 && graph.materials.isFinishable(material)) {
                Vec3!int solid = voxel;
                solid[axis] -= 1 - solidSideStep(facing);
                quads[count].materialWindow |= finishOn(solid, axis) << SIGN_SHIFT;
            }
            if (level == Level.fine) {
                lightFace(quads[count], voxel, axis, facing);
            }
            if (level == Level.fine && water != NOT_CLEAR) {
                quads[count].materialWindow |= surfaceOf(voxel, axis, graph.materials.clearList.ptr[water - 1]);
            }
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
        bool otherShows = graph.materials.isShownAgainst(other, self);
        bool selfShows = graph.materials.isShownAgainst(self, other);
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

uint waterOf(ref const Materials materials, Material shown, Material beside) {
    if (materials.clear.has(shown)) {
        return materials.clearSlotOf(shown);
    } else {
        return materials.clearSlotOf(beside);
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
    Neighborhood read;
}

struct Mesher {
    Quad* quads;
    Material* padded;
    Material* coarsePadded;
    CellClass[ubyte.max + 1] classes;
    Array!Awaited awaited;
    Lacking lacking;

    void setup(ubyte dimension, ref const Materials materials) {
        quads = cast(Quad*) malloc(mostQuads(dimension) * Quad.sizeof);
        padded = cast(Material*) malloc(paddedCellCount(dimension));
        coarsePadded = cast(Material*) malloc(paddedCellCount(cast(ubyte)(dimension / COARSE_SCALE)));
        foreach (id; 0 .. classes.length) {
            classes[id] = materials.classOf(Material(cast(ubyte) id));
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
        gather(graph, chunk);
        return meshGathered(graph, chunk, level);
    }

    void gather(ref const Graph graph, ChunkSlot chunk) {
        awaited.clear();
        lacking = Lacking(&awaited, Neighborhood.whole);
        pad(graph, chunk);
    }

    Meshed meshGathered(ref const Graph graph, ChunkSlot chunk, Level level) {
        ulong seed = graph.idAt(chunk.slot).spice() ^ (cast(ulong) chunk.corner << CHUNK_SEED_SHIFT);
        bool uniform = graph.chunks.at(chunk).voxels.isUniform();
        uint[SEEN_WORDS] seen;
        Quad[] made;
        uint stride = 1;
        if (uniform) {
            stride = graph.layout.dimension;
        }
        ChunkCells fine = ChunkCells(classes.ptr, padded, &graph, chunk, graph.layout.dimension, stride, seed, Level.fine, &lacking, graph.stepUpIn(chunk));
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
        Glow glow = graph.materials.glowOf(graph.chunks.at(chunk).voxels, graph.layout.dimension);
        return Meshed(made, glow, blendedOf(seen, graph.materials), lacking.read);
    }

    Blended blendedOf(ref const uint[SEEN_WORDS] seen, ref const Materials materials) const {
        uint shared_ = 0;
        foreach (index; 0 .. SEEN_WORDS) {
            shared_ |= seen[index] & materials.clear.words[index];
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

pragma(inline, true) size_t paddedIndex(ubyte dimension, Vec3!int cell) {
    size_t side = dimension + 2;
    return (cell.x + 1) + (cell.y + 1) * side + (cell.z + 1) * side * side;
}

size_t paddedCellCount(ubyte dimension) {
    size_t side = dimension + 2;
    return side * side * side;
}

uint mostQuads(ubyte dimension) {
    return AXIS_COUNT * (dimension * dimension * dimension + dimension * dimension);
}

int solidSideStep(Facing facing) {
    if (facing == Facing.inward) {
        return 0;
    } else {
        return 1;
    }
}
