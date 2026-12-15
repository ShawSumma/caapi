module client.meshing;

import core.stdc.math : acosh, asinh, cos, cosh, floor, pow, sin, sinh, sqrt;
import core.atomic : atomicLoad;
import base.clock : Deadline, PhaseTimes, nowMilliseconds;
import base.parallel : Help, Pace, ParallelJob;
import base.numbers : clamped, higherOf, lowerOf;
import base.flags : Bits, Readiness;
import client.airlight : LUMA, LitAirs, MOST_LIT_AIRS, litAirsOf, orthogonalTo, radianceAlong, shareAt, upAt;
import common.worldgen.climate : CubeClimate;
import common.worldgen.horospheres : ClimateHere, Fill, Governing, GroundSurfaces, Grounds, MOST_GROUNDS, groundsIn, loadedCubeClimate, reliefShareAmong;
import common.worldgen.palette : highestBy, lowestBy;
import common.worldgen.structure : edgeLength;
import geometry.honeycomb : cornerToNode, cubeCenter;
import geometry.lorentz : Motion;
import common.settings : CHUNK_DIMENSION;
import core.stdc.stdlib : calloc, free, malloc;
import core.stdc.string : memcpy;
import base.array : Array;
import base.hashmap : HashMap;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import client.detail : DetailSampler, DetailZone, FaceDetail;
import client.marks : MARK_SIDES, columnOfJoins;
import client.streaming : Streamer;
import client.world : LocalWorld;
import common.traversal : NearbyScratch;
import common.color : srgbToLinear;
import common.chunks : Registration;
import common.eviction : Unloaded;
import common.graph : Graph;
import common.material : ByteColor, clearMaterials = clear, glowing, has, isHidden, isMarkJoined, isOccluding, isSeeThrough, isShownAgainst, materialColors, marked;
import common.neighbors : VisitSet, glowOf, CellHop, DeepCell, HOP_ORDERS, HOP_ORDER_COUNT, Lacking, Neighbourhood, acrossBorder, borderCrossed, chunkNeighborSlot, deepCell, hasGlowAround, hopCell, hopOrdersOf, indexIn, justBeside, isOutside, materialNear, mirrored, neighborAxisMap, touchChunksBeside, touchChunksSurrounding, awaitedChunk;
import common.node : Awaited, COARSE_SCALE, Chunk, ChunkLayout, Drawn, ChunkSlot, ChunkState, GROUND_PART, Glow, Level, Occupancy, RELIEF_PART, Voxels, cellCount, cellIndex;
import geometry.cube : AXIS_COUNT, Axis, AxisMap, DIRECTIONS, Direction, Sign, beyondBoundary, boundaryOf;
import geometry.honeycomb : CORNER_COUNT, Corner, across, axisMaps, cubeScale, faces;
import geometry.lorentz : Vec4;
import plugins.api.api : Material;

enum uint CORNERS_PER_FACE = 4;
enum uint COORD_BITS = 8;
enum uint AXIS_SHIFT = 3 * COORD_BITS;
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
enum uint SKY_BITS = 8;
enum uint SKY_MOST = (1 << SKY_BITS) - 1;
enum double MOST_BOUNCE = 0.25;
enum double SKY_SCALE = 1 + MOST_BOUNCE;

uint skyCodeOf(double share) {
    return cast(uint)(share / SKY_SCALE * SKY_MOST + 0.5);
}

double skyShareOf(uint code) {
    return code * SKY_SCALE / SKY_MOST;
}
enum uint COARSE_BIT = 1 << 4;
enum uint SHADER_COARSE_SIZE = 2;
static assert(COARSE_SCALE == SHADER_COARSE_SIZE);
enum int REGION_SPACING = 6;
static assert(CHUNK_DIMENSION % REGION_SPACING == 0);
enum int SKY_PATCH = 4;
static assert(CHUNK_DIMENSION % SKY_PATCH == 0);

struct PatchCorners {
    Vec3!int[CORNERS_PER_FACE] points;
    double[CORNERS_PER_FACE] weights = 0;

    static PatchCorners of(ubyte dimension, Vec3!int at, size_t axis, int patch) {
        size_t b = (axis + 1) % AXIS_COUNT;
        size_t c = (axis + 2) % AXIS_COUNT;
        int lowB = lowerOf(at[b] / patch * patch, dimension - patch);
        int lowC = lowerOf(at[c] / patch * patch, dimension - patch);
        double shareB = cast(double)(at[b] - lowB) / patch;
        double shareC = cast(double)(at[c] - lowC) / patch;
        PatchCorners made;
        foreach (corner; 0 .. CORNERS_PER_FACE) {
            made.points[corner] = at;
            made.points[corner][b] = lowB + cast(int)(corner & 1) * patch;
            made.points[corner][c] = lowC + cast(int)(corner >> 1) * patch;
            double weight = 1;
            if ((corner & 1) == 1) {
                weight *= shareB;
            } else {
                weight *= 1 - shareB;
            }
            if ((corner >> 1) == 1) {
                weight *= shareC;
            } else {
                weight *= 1 - shareC;
            }
            made.weights[corner] = weight;
        }
        return made;
    }
}

int finerPatch(int patch) {
    if (patch % 2 == 0) {
        return patch / 2;
    } else {
        return 1;
    }
}
enum double SKY_AGREES = 6.0 / SKY_MOST;
enum uint SKY_FACINGS = 2 * AXIS_COUNT;

enum uint SKY_TURNS = 8;
immutable uint[] SKY_RINGS = [8, 8, 8, 8, 8, 8, 8, 8];
enum uint SKY_RAYS = raysIn(SKY_RINGS);
enum uint SKY_ORBITS = SKY_RAYS / SKY_TURNS;
enum double SKY_REACH = 3;
enum uint EYE_RAYS = 256;
immutable Vec4!double LINE_HELPER = Vec4!double([1, 2, 3, 0]);
enum double SKY_START = 1e-6;

uint raysIn(const(uint)[] rings) {
    uint made = 0;
    foreach (count; rings) {
        assert(count % SKY_TURNS == 0);
        made += count;
    }
    return made;
}

struct SkyRay {
    double along = 0;
    double across = 0;
    double beside = 0;
}

void fillSkyRays(const(uint)[] rings, SkyRay[] made) {
    double golden = (sqrt(5.0) - 1) / 2;
    double[SKY_ORBITS] turned;
    foreach (orbit; 0 .. SKY_ORBITS) {
        double drawn = orbit * golden;
        turned[orbit] = drawn - cast(uint) drawn;
    }
    uint before = 0;
    foreach (count; rings) {
        double spread = sqrt((before + count * 0.5) / made.length);
        foreach (turn; 0 .. count) {
            uint orbit = (before + turn) / SKY_TURNS;
            uint rank = 0;
            foreach (other; 0 .. SKY_ORBITS) {
                if (turned[other] < turned[orbit]) {
                    rank += 1;
                }
            }
            double offset = PI / 4 * (rank + 0.5) / SKY_ORBITS;
            uint member = (before + turn) % SKY_TURNS;
            double angle = PI / 2 * (member / 2);
            if (member % 2 == 0) {
                angle += offset;
            } else {
                angle -= offset;
            }
            made[before + turn] = SkyRay(sqrt(1 - spread * spread), spread * cos(angle), spread * sin(angle));
        }
        before += count;
    }
}

void fillEyeRays(SkyRay[] made) {
    double golden = (sqrt(5.0) - 1) / 2;
    foreach (index, ref ray; made) {
        double spread = sqrt((index + 0.5) / made.length);
        double drawn = index * golden;
        double angle = 2 * PI * (drawn - floor(drawn));
        ray = SkyRay(sqrt(1 - spread * spread), spread * cos(angle), spread * sin(angle));
    }
}

struct Span {
    int low;
    int high;
}

Span spanOf(int from, int to, int side) {
    if (from != to) {
        return Span(lowerOf(from, to), higherOf(from, to));
    } else {
        return Span(from - 1 + side, from + side);
    }
}

size_t skyEntries(ubyte dimension) {
    size_t side = dimension + 1;
    return side * side * side * SKY_FACINGS;
}

size_t fineFaceEntries(ubyte dimension) {
    return AXIS_COUNT * 2 * (dimension + 1) * cast(size_t) dimension * dimension;
}

size_t fineFaceEntry(ubyte dimension, Vec3!int voxel, size_t axis, int sign) {
    size_t side = 0;
    if (sign > 0) {
        side = 1;
    }
    size_t plane = (axis * 2 + side) * (dimension + 1) + voxel[axis];
    return (plane * dimension + voxel[(axis + 1) % AXIS_COUNT]) * dimension + voxel[(axis + 2) % AXIS_COUNT];
}

size_t skyEntryOf(ubyte dimension, Vec3!int at, size_t axis, int sign) {
    size_t side = dimension + 1;
    return (at.x + side * (at.y + side * at.z)) * SKY_FACINGS + facingOf(axis, sign);
}

enum Sampling : ubyte {
    whole,
    adaptive,
}

immutable uint[] QUICK_ORBITS = [2, 6];

bool isQuickRay(size_t index) {
    bool found = false;
    foreach (quick; QUICK_ORBITS) {
        found = found || quick == index / SKY_TURNS;
    }
    return found;
}

struct SkyTally {
    double sky = 0;
    double seen = 0;
    double reflected = 0;
    uint escaped;
    uint struck;
    uint buried;
    uint rays;

    double light() const {
        double bounce = reflected;
        if (struck > 0) {
            bounce += buried * reflected / struck;
        }
        double made = bounce / rays * escaped / rays;
        if (sky > 0) {
            made += seen / sky;
        }
        return made;
    }
}

struct CornerFrame {
    Vec4!double normal;
    Vec4!double across;
    Vec4!double beside;
}

struct SkyEnd {
    Reach reach;
    Material struck;
    double along = 1;
}

enum uint MOST_DEFERRED = 1 << 16;
enum uint KEY_CORNER_SHIFT = 32;
enum uint GROUND_EPOCH_SHIFT = 42;
enum ulong KEY_PLACE_MASK = (1UL << GROUND_EPOCH_SHIFT) - 1;
enum uint GROUND_EPOCHS = (1u << (64 - GROUND_EPOCH_SHIFT)) - 1;
static assert(CORNER_COUNT <= 1 << (GROUND_EPOCH_SHIFT - KEY_CORNER_SHIFT));

enum Reach : ubyte {
    escaped,
    struck,
    buried,
}

enum uint GROUND_SLOTS = 512;
enum uint NODE_GROUND_SLOTS = 256;

enum uint MOST_RELIEF_LACKS = (1 << AXIS_COUNT) - 1;

struct GroundTest {
    GroundSurfaces surfaces;
    CubeClimate climate;
    double[MOST_GROUNDS] sinhLowest = 0;
    double[MOST_GROUNDS] sinhHighest = 0;
    float share = 1;
    Readiness relief;
    Awaited[MOST_RELIEF_LACKS] reliefLacked;
    uint reliefLacks;

    bool isBuried(ref const Graph graph, ChunkSlot chunk, Vec4!double end, ref Array!Awaited scratch, ref Lacking lacking) {
        Governing governing = surfaces.governingAt(end);
        ClimateHere here;
        if (surfaces.grounds.items[governing.ground].fill == Fill.terrain) {
            if (relief == Readiness.pending) {
                settleRelief(graph, chunk, scratch);
            }
            foreach (awaited; reliefLacked[0 .. reliefLacks]) {
                lacking.note(awaited);
            }
            if (!(governing.sinhAltitude < sinhHighest[governing.ground])) {
                return false;
            } else if (governing.sinhAltitude < sinhLowest[governing.ground]) {
                return true;
            }
            Vec3!float cube;
            foreach (axis; 0 .. AXIS_COUNT) {
                cube[axis] = cast(float) clamped(end.c[axis] / end.c[3] / cubeScale(), 0.0, 1.0);
            }
            here = ClimateHere(climate.at(cube), share);
        }
        return surfaces.isUnder(governing, here);
    }

    void settleRelief(ref const Graph graph, ChunkSlot chunk, ref Array!Awaited scratch) {
        scratch.clear();
        Lacking lacks = Lacking(&scratch, Neighbourhood.whole);
        climate = graph.loadedCubeClimate(chunk.slot, chunk.corner, lacks);
        foreach (awaited; scratch.slice()) {
            reliefLacked[reliefLacks] = reliefAwaited(awaited);
            reliefLacks += 1;
        }
        share = graph.horospheres.reliefShareAmong(graph.horospheres.horospheresAt(chunk.slot), chunk.corner.cubeCenter, climate.at(Vec3!float(0.5f, 0.5f, 0.5f)).relief, edgeLength(graph.layout).value);
        foreach (index, ref ground; surfaces.grounds.items[0 .. surfaces.grounds.count]) {
            sinhLowest[index] = sinh(lowestBy(ground.dress, climate.lowest.relief, climate.lowest.strata, climate.highest.strata) * share);
            sinhHighest[index] = sinh(highestBy(ground.dress, climate.highest.relief, climate.lowest.strata, climate.highest.strata) * share);
        }
        relief = Readiness.ready;
    }
}

Awaited reliefAwaited(Awaited awaited) {
    if (awaited.part >= CORNER_COUNT && awaited.part < GROUND_PART) {
        return Awaited(awaited.slot, cast(ubyte)(RELIEF_PART + awaited.part - CORNER_COUNT));
    } else {
        return awaited;
    }
}

struct GroundEntry {
    ulong key;
    Maybe!GroundTest test;
    Neighbourhood read;
}

struct NodeGroundEntry {
    ulong key;
    Maybe!GroundSurfaces surfaces;
    Neighbourhood read;
}

Maybe!GroundSurfaces nodeSurfacesOf(ref const Graph graph, uint slot) {
    Maybe!GroundSurfaces made;
    if (graph.nodeAt(slot).hasState) {
        Grounds grounds = graph.groundsIn(slot);
        made = Maybe!GroundSurfaces.of(GroundSurfaces.of(grounds));
    }
    return made;
}

Neighbourhood groundReadOf(ref const Graph graph, uint slot) {
    if (graph.nodeAt(slot).hasState && graph.horospheres.hasHorospheresAt(slot)) {
        return Neighbourhood.whole;
    } else {
        return Neighbourhood.partial;
    }
}

enum double SAME_CENTER_COSH = 1 + 1e-6;

uint facingOf(size_t axis, float along) {
    if (along > 0) {
        return cast(uint)(2 * axis + 1);
    } else {
        return cast(uint)(2 * axis);
    }
}

Vec4!double[AXIS_COUNT] gridAxesAt(ref const CellGeometry geometry, Vec3!double at, int dimension) {
    Vec4!double point = geometry.point(at);
    Vec4!double[AXIS_COUNT] made;
    foreach (axis; 0 .. AXIS_COUNT) {
        Vec3!double toward = at;
        if (at[axis] < dimension) {
            toward[axis] += 0.5;
            made[axis] = unitTangent(point, geometry.point(toward));
        } else {
            toward[axis] -= 0.5;
            made[axis] = unitTangent(point, geometry.point(toward)) * -1;
        }
    }
    return made;
}

double nearReach(ref const CellGeometry geometry) {
    return acosh(geometry.cutoffCosh());
}

float albedoOf(Material material) {
    ByteColor color = materialColors.ptr[material.id];
    return LUMA[0] * srgbToLinear(color.red / 255.0f) + LUMA[1] * srgbToLinear(color.green / 255.0f) + LUMA[2] * srgbToLinear(color.blue / 255.0f);
}

Vec4!double unitTangent(Vec4!double from, Vec4!double to) {
    Vec4!double toward = tangentToward(from, to);
    return toward * (1 / sqrt(toward.minkowski(toward)));
}

enum uint SEEN_WORDS = (ubyte.max + 1) / SEEN_BITS;

enum Facing : ubyte {
    outward,
    inward,
}

struct Quad {
    uint posAxis;
    uint materialWindow;
    uint light;
    uint sky;
    uint exposed;

    static Quad fromVoxel(Vec3!int voxel, size_t axis, Facing facing, Material material, uint window) {
        uint axisCode = cast(uint) axis;
        if (facing == Facing.inward) {
            axisCode |= REVERSED_BIT;
        }
        return Quad(cast(uint) voxel.x | cast(uint) voxel.y << COORD_BITS | cast(uint) voxel.z << (2 * COORD_BITS) | axisCode << AXIS_SHIFT, material.id | window << WINDOW_SHIFT, 0, 0);
    }

    void flipByLight() {
        uint[CORNERS_PER_FACE] codes;
        foreach (corner; 0 .. CORNERS_PER_FACE) {
            codes[corner] = (sky >> (SKY_BITS * corner)) & SKY_MOST;
        }
        if (codes[1] + codes[2] > codes[0] + codes[3]) {
            posAxis |= FLIPPED_BIT << AXIS_SHIFT;
        } else {
            posAxis &= ~(FLIPPED_BIT << AXIS_SHIFT);
        }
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

enum uint REGION_SIDE = CHUNK_DIMENSION / REGION_SPACING;
enum uint REGION_CELLS = REGION_SIDE * REGION_SIDE * REGION_SIDE;
enum uint SKY_REGIONS = REGION_CELLS * SKY_FACINGS;
static assert(SKY_REGIONS <= ulong.sizeof * 8);

struct FaceCorner {
    uint region;
    Vec3!int at;
}

FaceCorner faceCornerOf(uint place, uint corner) {
    Quad quad = Quad(place);
    int scale = 1;
    if ((place >> AXIS_SHIFT & COARSE_BIT) != 0) {
        scale = COARSE_SCALE;
    }
    size_t axis = quad.axis();
    Vec3!int at = quad.voxel();
    at[(axis + 1) % AXIS_COUNT] += cast(int)(corner & 1) * scale;
    at[(axis + 2) % AXIS_COUNT] += cast(int)(corner >> 1) * scale;
    return FaceCorner(skyRegionOf(facingOf(axis, signOf(quad)), at), at);
}

uint skyRegionOf(uint facing, Vec3!int at) {
    uint index = facing;
    foreach (axis; 0 .. AXIS_COUNT) {
        index = index * REGION_SIDE + lowerOf(cast(uint)(at[axis] / REGION_SPACING), REGION_SIDE - 1);
    }
    return index;
}

Maybe!uint wholeRegionOf(ref const Quad quad) {
    uint region = faceCornerOf(quad.posAxis, 0).region;
    foreach (corner; 1 .. CORNERS_PER_FACE) {
        if (faceCornerOf(quad.posAxis, corner).region != region) {
            return Maybe!uint.init;
        }
    }
    return Maybe!uint.of(region);
}

uint regionFacing(uint region) {
    return region / REGION_CELLS;
}

int signOf(ref const Quad quad) {
    if ((quad.posAxis >> AXIS_SHIFT & REVERSED_BIT) != 0) {
        return 1;
    } else {
        return -1;
    }
}

int signOfFacing(Facing facing) {
    if (facing == Facing.inward) {
        return 1;
    } else {
        return -1;
    }
}

bool isShared(ubyte dimension, Vec3!int corner, size_t axis) {
    foreach (step; 1 .. AXIS_COUNT) {
        int along = corner[(axis + step) % AXIS_COUNT];
        if (along == 0 || along == dimension) {
            return true;
        }
    }
    return false;
}

bool isMovable(ubyte dimension, FaceCorner at, size_t axis, double light, double wanted) {
    return !isShared(dimension, at.at, axis) && ((wanted > 0 && light < SKY_MOST) || (wanted < 0 && light > 0));
}

Facing facingOfSign(int sign) {
    if (sign > 0) {
        return Facing.inward;
    } else {
        return Facing.outward;
    }
}

Vec3!int columnOf(Vec3!int at, size_t axis, uint column) {
    Vec3!int made = at;
    made[(axis + 1) % AXIS_COUNT] += cast(int)(column & 1);
    made[(axis + 2) % AXIS_COUNT] += cast(int)(column >> 1);
    return made;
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

    uint windowOf(size_t index, size_t axis) const {
        return cast(uint)(SplitMix(seed ^ (index << CELL_SEED_SHIFT | axis)).next() >> (ulong.sizeof * 8 - WINDOW_BITS));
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
            uint window = windowOf(index, axis);
            if (marked.has(material)) {
                Vec3!int solid = voxel;
                solid[axis] -= 1 - solidSideStep(facing);
                window = markWindow(window, solid, axis, material);
            }
            seen[material.id / SEEN_BITS] |= 1u << (material.id % SEEN_BITS);
            quads[count] = Quad.fromVoxel(voxel, axis, facing, material, window);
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
    Neighbourhood read;
    Lamplit lamplit;
}

int spanStart(ubyte dimension, int side) {
    return side * dimension;
}

bool isOwnSide(Vec3!int side) {
    return side.x == 0 && side.y == 0 && side.z == 0;
}

enum Presence : ubyte {
    unresolved,
    pathed,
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
    ChunkSlot slot;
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

double acrossChunk(ref const CellGeometry geometry, ubyte dimension, Vec4!double near, Vec4!double far, double along, ref Vec3!int cell) {
    double nearest = 1;
    size_t leaving = AXIS_COUNT;
    int boundary = 0;
    foreach (axis; 0 .. AXIS_COUNT) {
        double heading = near.c[3] * far.c[axis] - near.c[axis] * far.c[3];
        if (heading != 0) {
            int edge = 0;
            if (heading > 0) {
                edge = dimension;
            }
            double k = geometry.halves[2 * edge];
            double before = near.c[axis] - k * near.c[3];
            double after = far.c[axis] - k * far.c[3];
            double crossing = before / (before - after);
            if (crossing > along && crossing < nearest) {
                nearest = crossing;
                leaving = axis;
                boundary = edge;
            }
        }
    }
    double entered = 1;
    if (leaving < AXIS_COUNT) {
        entered = along;
        int last = 1;
        int lastCell = 0;
        if (boundary > 0) {
            last = dimension - 1;
            lastCell = dimension - 1;
        }
        double k = geometry.halves[2 * last];
        double before = near.c[leaving] - k * near.c[3];
        double after = far.c[leaving] - k * far.c[3];
        double crossing = before / (before - after);
        if (crossing > along && crossing < nearest) {
            entered = crossing;
            Vec4!double reached = near + (far - near) * entered;
            foreach (axis; 0 .. AXIS_COUNT) {
                if (axis == leaving) {
                    cell[axis] = lastCell;
                } else {
                    cell[axis] = gridOf(geometry, dimension, reached.c[axis] / reached.c[3]);
                }
            }
        }
    }
    return entered;
}

int gridOf(ref const CellGeometry geometry, ubyte dimension, double klein) {
    int low = 0;
    int high = dimension;
    while (high - low > 1) {
        int middle = (low + high) / 2;
        if (geometry.halves[2 * middle] > klein) {
            high = middle;
        } else {
            low = middle;
        }
    }
    return low;
}

struct Exits {
    double[AXIS_COUNT] at;
    byte[AXIS_COUNT] sides;

    static Exits of(ref const CellGeometry geometry, Vec4!double near, Vec4!double far, Vec3!int cell, double along) {
        Exits made;
        foreach (axis; 0 .. AXIS_COUNT) {
            double heading = near.c[3] * far.c[axis] - near.c[axis] * far.c[3];
            if (heading > 0) {
                made.sides[axis] = 1;
            } else if (heading < 0) {
                made.sides[axis] = -1;
            }
            made.at[axis] = made.crossing(geometry, near, far, cell, axis, along);
        }
        return made;
    }

    double crossing(ref const CellGeometry geometry, Vec4!double near, Vec4!double far, Vec3!int cell, size_t axis, double along) const {
        if (sides[axis] == 0) {
            return 1;
        } else {
            int edge = cell[axis];
            if (sides[axis] > 0) {
                edge += 1;
            }
            double k = geometry.halves[2 * edge];
            double before = near.c[axis] - k * near.c[3];
            double after = far.c[axis] - k * far.c[3];
            double reached = before / (before - after);
            if (reached > along && reached < 1) {
                return reached;
            } else {
                return 1;
            }
        }
    }

    Mirror nearest() const {
        size_t chosen = 0;
        foreach (axis; 1 .. AXIS_COUNT) {
            if (at[axis] < at[chosen]) {
                chosen = axis;
            }
        }
        return Mirror(cast(ubyte) chosen, sides[chosen]);
    }
}

struct Lane {
    const(Material)* cells;
    ptrdiff_t base;
    ptrdiff_t[AXIS_COUNT] strides;
    Material fill;

    Material at(Vec3!int cell) const {
        if (cells is null) {
            return fill;
        } else {
            return cells[base + strides[0] * cell.x + strides[1] * cell.y + strides[2] * cell.z];
        }
    }
}

ptrdiff_t indexStep(ubyte dimension, Vec3!int step) {
    return step.x + dimension * (step.y + cast(ptrdiff_t) dimension * step.z);
}

Vec4!double mapped(AxisMap map, Vec4!double v) {
    Vec4!double made = v;
    foreach (axis; 0 .. AXIS_COUNT) {
        made.c[map.to[axis]] = v.c[axis];
    }
    return made;
}

enum Walked : ubyte {
    within,
    left,
}

struct RayEnd {
    Material struck;
    double along = 1;
    ChunkSlot chunk;
    Vec4!double far;
    Walked walked;
    Vec4!double left;
}

struct RayWalk {
    ChunkSlot chunk;
    Vec4!double near;
    Vec4!double far;
    Vec3!int cell;
    Lane lane;
    double until = DONE_ALONG;

    bool read(ref const Graph graph, ref Lacking lacking) {
        ubyte dimension = graph.layout.dimension;
        lacking.visit(chunk);
        if (graph.chunks.at(chunk).state == ChunkState.populated) {
            const(Chunk)* held = graph.chunks.at(chunk);
            if (held.hasDeferredMaterials) {
                lacking.note(awaitedChunk(chunk));
            }
            if (held.voxels.isUniform()) {
                lane = Lane(null, 0, [0, 0, 0], held.voxels.fill);
            } else {
                lane = Lane(held.voxels.cells(dimension).ptr, 0, [1, dimension, cast(ptrdiff_t) dimension * dimension], Material.none);
            }
            return true;
        } else if (graph.chunks.at(chunk).predicted == Occupancy.empty) {
            lacking.note(awaitedChunk(chunk));
            lane = Lane.init;
            return true;
        } else {
            lacking.note(awaitedChunk(chunk));
            return false;
        }
    }

    bool cross(ref const Graph graph, ref const CellGeometry geometry, Mirror exit, ref Lacking lacking) {
        Direction direction = Direction(cast(Axis) exit.axis, cast(Sign) exit.side);
        Maybe!ChunkSlot beside = graph.chunkNeighborSlot(chunk, direction);
        if (beside.exists) {
            AxisMap map = neighborAxisMap(chunk.corner, direction);
            near = mapped(map, geometry.reflected(near, exit));
            far = mapped(map, geometry.reflected(far, exit));
            cell[exit.axis] = mirrored(graph.layout.dimension, cell[exit.axis]);
            cell = map.apply(cell);
            chunk = beside.value;
            return true;
        } else {
            lacking.noteHop(chunk, direction, beside);
            return false;
        }
    }

    bool isClear() const {
        return lane.cells is null && isSeeThrough(lane.fill);
    }
}

RayEnd walkRay(ref const Graph graph, ref const CellGeometry geometry, ChunkSlot from, Vec3!int start, Vec4!double near, Vec4!double far, ref Lacking lacking) {
    RayWalk walk = RayWalk(from, near, far, start);
    return walkOn(graph, geometry, walk, lacking);
}

RayEnd walkOn(ref const Graph graph, ref const CellGeometry geometry, ref RayWalk walk, ref Lacking lacking) {
    ubyte dimension = graph.layout.dimension;
    bool known = walk.read(graph, lacking);
    RayEnd made;
    double along = 0;
    Exits exits = Exits.of(geometry, walk.near, walk.far, walk.cell, along);
    while (made.struck == Material.none && known && along < walk.until) {
        if (walk.isClear()) {
            along = acrossChunk(geometry, dimension, walk.near, walk.far, along, walk.cell);
            exits = Exits.of(geometry, walk.near, walk.far, walk.cell, along);
        }
        Mirror exit = exits.nearest();
        along = exits.at[exit.axis];
        if (along < walk.until) {
            walk.cell[exit.axis] += exit.side;
            if (isOutside(dimension, walk.cell[exit.axis])) {
                known = walk.cross(graph, geometry, exit, lacking) && walk.read(graph, lacking);
                if (known) {
                    exits = Exits.of(geometry, walk.near, walk.far, walk.cell, along);
                }
            } else {
                exits.at[exit.axis] = exits.crossing(geometry, walk.near, walk.far, walk.cell, exit.axis, along);
            }
            if (known) {
                Material material = walk.lane.at(walk.cell);
                if (!isSeeThrough(material)) {
                    made.struck = material;
                    made.along = along;
                }
            }
        }
    }
    made.chunk = walk.chunk;
    made.far = walk.far;
    if (known && made.struck == Material.none) {
        made.walked = Walked.left;
        made.left = (walk.near + (walk.far - walk.near) * walk.until).toPoint().v;
    }
    return made;
}

struct Emitter {
    Vec4!double at;
    Vec4!double normal;
    double[COLOR_PARTS] power;
}

struct FineFace {
    Vec3!int voxel;
    size_t axis;
    int sign;
    Material material;
}

enum Lamplit : ubyte {
    whole,
    sliced,
}

enum Resumed : ubyte {
    none,
    partly,
    wholly,
}

enum Resumption : ubyte {
    fresh,
    kept,
    lost,
}

struct LampRecord {
    ChunkSlot slot;
    ulong inputs;
    size_t faces;
    Array!(double[COLOR_PARTS]) lights;
    Array!Awaited lacked;
    Array!ChunkSlot visited;
    ulong skyInputs;
    Array!uint skyEntries;
    Array!float skyValues;
    uint serial;

    void release() {
        lights.release();
        lacked.release();
        visited.release();
        skyEntries.release();
        skyValues.release();
    }

    size_t size() const {
        return LampRecord.sizeof + lights.length * (double[COLOR_PARTS]).sizeof + lacked.length * Awaited.sizeof + visited.length * ChunkSlot.sizeof + skyValues.length * (uint.sizeof + float.sizeof);
    }
}

struct KeptOrder {
    ChunkSlot slot;
    uint serial;
}

ulong chunkDigestOf(ref const Graph graph, ChunkSlot chunk) {
    ulong made = SplitMix(chunk.slot ^ (cast(ulong) chunk.corner << CHUNK_SEED_SHIFT)).next();
    if (graph.isLive(chunk.slot)) {
        const(Chunk)* held = graph.chunks.at(chunk);
        made = SplitMix(made ^ graph.idAt(chunk.slot).spice()).next();
        made = SplitMix(made ^ held.state ^ (cast(ulong) held.predicted << 2) ^ (cast(ulong) held.isGlowing << 4) ^ (cast(ulong) held.hasDeferredMaterials << 5) ^ (cast(ulong) held.isEdited << 6) ^ (cast(ulong) held.isLayered << 7)).next();
        if (held.state == ChunkState.populated && (held.isEdited || held.isLayered)) {
            made = SplitMix(made ^ cellsDigestOf(held.voxels, graph.layout.dimension)).next();
        }
    }
    return made;
}

static assert(RELIEF_PART > GROUND_PART && GROUND_PART > CORNER_COUNT);

ulong nodeGroundDigestOf(ref const Graph graph, uint slot) {
    ulong made = 0;
    if (graph.isLive(slot) && graph.nodeAt(slot).hasState) {
        Grounds grounds = graph.groundsIn(slot);
        made = SplitMix(1 + grounds.count ^ (cast(ulong) graph.horospheres.hasHorospheresAt(slot) << 8)).next();
        foreach (ref ground; grounds.items[0 .. grounds.count]) {
            made = SplitMix(made ^ ground.horosphere.bits).next();
        }
    }
    return made;
}

ulong awaitedStateOf(ref const Graph graph, Awaited awaited) {
    ulong made = SplitMix(awaited.slot ^ (cast(ulong) awaited.part << 32)).next();
    if (graph.isLive(awaited.slot)) {
        made = SplitMix(made ^ graph.idAt(awaited.slot).spice() ^ cast(ulong) graph.nodeAt(awaited.slot).hasState ^ (cast(ulong) graph.horospheres.hasHorospheresAt(awaited.slot) << 1)).next();
        if (awaited.part < CORNER_COUNT) {
            made = SplitMix(made ^ chunkDigestOf(graph, ChunkSlot(awaited.slot, cast(Corner) awaited.part))).next();
        } else if (awaited.part != GROUND_PART) {
            uint face = awaited.part - CORNER_COUNT;
            if (awaited.part > GROUND_PART) {
                face = awaited.part - RELIEF_PART;
            }
            MaybeIndex!uint beside = graph.neighborSlot(awaited.slot, cast(typeof(faces(Corner.init)[0])) face);
            if (beside.exists) {
                made = SplitMix(made ^ graph.idAt(beside.value).spice() ^ cast(ulong) graph.nodeAt(beside.value).hasState).next();
            }
        }
    }
    return made;
}

enum uint KEPT_LAMP_RAYS = 4096;


enum Sliced : ubyte {
    no,
    yes,
}
enum size_t MOST_KEPT_BYTES = 32 << 20;
enum size_t KEPT_ORDER_SLACK = 1 << 12;

ulong cellsDigestOf(const(Voxels) voxels, ubyte dimension) {
    if (voxels.isUniform()) {
        return voxels.fill.id;
    } else {
        ulong made = 0;
        const(Material)[] all = voxels.cells(dimension);
        const(ulong)[] words = (cast(const(ulong)*) all.ptr)[0 .. all.length / ulong.sizeof];
        foreach (word; words) {
            made = SplitMix(made ^ word).next();
        }
        foreach (material; all[words.length * ulong.sizeof .. $]) {
            made = SplitMix(made ^ material.id).next();
        }
        return made;
    }
}

enum uint COLOR_PARTS = 3;
enum uint IRRADIANCE_BITS = 10;
enum uint IRRADIANCE_MOST = (1 << IRRADIANCE_BITS) - 1;
enum uint LAMP_FITTING_ROUNDS = 8;
enum uint SKY_FITTING_PASSES = 3;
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

double lampLuminanceOf(double[COLOR_PARTS] irradiance) {
    double made = 0;
    foreach (part; 0 .. COLOR_PARTS) {
        made += LUMA[part] * irradiance[part] / PI;
    }
    return made;
}

double reflectedLuminanceOf(uint packed) {
    double made = 0;
    foreach (part; 0 .. COLOR_PARTS) {
        double code = cast(double)((packed >> (IRRADIANCE_BITS * part)) & IRRADIANCE_MOST) / IRRADIANCE_MOST;
        made += LUMA[part] * code * code;
    }
    return made;
}

struct Mesher {
    Quad* quads;
    Material* padded;
    Material* coarsePadded;
    Array!Emitter emitters;
    Beside[REGIONS * HOP_ORDER_COUNT] besides;
    CellGeometry geometry;
    CellClass[ubyte.max + 1] classes;
    Array!Awaited awaited;
    Lacking lacking;
    GroundEntry* groundEntries;
    NodeGroundEntry* nodeGrounds;
    Motion!double[CORNER_COUNT] toCorners;
    float[ubyte.max + 1] albedos = 0;
    Array!Awaited reliefScratch;
    SkyRay[SKY_RAYS] skyRays;
    SkyRay[EYE_RAYS] eyeRays;
    LitAirs airs;
    double[MOST_LIT_AIRS] airShares = 0;
    double coshSkyReach = 1;
    double sinhSkyReach = 0;
    double coshStart = 1;
    double sinhStart = 0;
    double nearUntil = DONE_ALONG;
    float* gatheredSky;
    float* cornerSky;
    uint* gatheredStamps;
    uint* cornerStamps;
    double[COLOR_PARTS]* fineLamps;
    uint* fineLampStamps;
    Array!(double[COLOR_PARTS]) coarseLamps;
    Array!double cornerLights;
    uint skyStamp;
    uint generation;
    uint groundEpoch;
    Deadline deadline;
    const(LampRecord)* stored;
    Array!FineFace fineFaces;
    Array!(double[COLOR_PARTS]) lampLights;
    VisitSet visited;
    Array!uint keptEntries;
    Array!float keptValues;
    Sliced skySliced;
    uint lampRays;
    Resumed resumed;
    Lamplit lamplit;
    const(MeshBatch)* batch;
    Maybe!Awaited putOff;
    ulong keptFound;
    ulong keptValid;
    Resumption resumption;

    void setup(ubyte dimension) {
        groundEntries = cast(GroundEntry*) calloc(GROUND_SLOTS, GroundEntry.sizeof);
        nodeGrounds = cast(NodeGroundEntry*) calloc(NODE_GROUND_SLOTS, NodeGroundEntry.sizeof);
        foreach (corner; 0 .. CORNER_COUNT) {
            toCorners[corner] = cornerToNode(cast(Corner) corner).as!double().inverse();
        }
        quads = cast(Quad*) malloc(maxQuads(dimension) * Quad.sizeof);
        padded = cast(Material*) malloc(paddedCellCount(dimension));
        coarsePadded = cast(Material*) malloc(paddedCellCount(cast(ubyte)(dimension / COARSE_SCALE)));
        foreach (id; 0 .. classes.length) {
            classes[id] = classOf(Material(cast(ubyte) id));
        }
        foreach (id; 0 .. materialColors.length) {
            albedos[id] = albedoOf(Material(cast(ubyte) id));
        }
        geometry = CellGeometry.of(ChunkLayout.make(dimension));
        coshSkyReach = cosh(SKY_REACH);
        sinhSkyReach = sinh(SKY_REACH);
        coshStart = cosh(SKY_START);
        sinhStart = sinh(SKY_START);
        double near = nearReach(geometry);
        nearUntil = sinh(near) / (sinh(near) + sinh(SKY_REACH - near));
        fillSkyRays(SKY_RINGS, skyRays[]);
        fillEyeRays(eyeRays[]);
        size_t entries = skyEntries(dimension);
        gatheredSky = cast(float*) malloc(entries * float.sizeof);
        cornerSky = cast(float*) malloc(entries * float.sizeof);
        gatheredStamps = cast(uint*) calloc(entries, uint.sizeof);
        cornerStamps = cast(uint*) calloc(entries, uint.sizeof);
        fineLamps = cast(double[COLOR_PARTS]*) malloc(fineFaceEntries(dimension) * (double[COLOR_PARTS]).sizeof);
        fineLampStamps = cast(uint*) calloc(fineFaceEntries(dimension), uint.sizeof);
    }

    void release() {
        free(quads);
        free(padded);
        free(coarsePadded);
        free(gatheredSky);
        free(cornerSky);
        free(gatheredStamps);
        free(cornerStamps);
        free(fineLamps);
        free(fineLampStamps);
        coarseLamps.release();
        cornerLights.release();
        fineLamps = null;
        fineLampStamps = null;
        gatheredSky = null;
        cornerSky = null;
        gatheredStamps = null;
        cornerStamps = null;
        free(groundEntries);
        groundEntries = null;
        free(nodeGrounds);
        nodeGrounds = null;
        reliefScratch.release();
        emitters.release();
        fineFaces.release();
        lampLights.release();
        visited.release();
        keptEntries.release();
        keptValues.release();
        awaited.release();
        quads = null;
        padded = null;
        coarsePadded = null;
    }

    Meshed mesh(ref const Graph graph, ChunkSlot chunk, Level level) {
        awaited.clear();
        lacking = Lacking(&awaited, Neighbourhood.whole);
        putOff = Maybe!Awaited.init;
        nextSkyStamp(graph.layout.dimension);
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
        emitters.clear();
        lampLights.clear();
        visited.clear();
        keptEntries.clear();
        keptValues.clear();
        skySliced = Sliced.no;
        lampRays = 0;
        resumed = Resumed.none;
        resumption = Resumption.fresh;
        lamplit = Lamplit.whole;
        besides[] = Beside.init;
        if (made.length > 0 && (glow == Glow.shown || (graph.lamps == Glow.shown && graph.hasGlowAround(chunk)))) {
            lightQuads(graph, chunk, fine, made, glow, level);
        }
        if (made.length > 0 && lamplit == Lamplit.whole) {
            lacking.visited = &visited;
            lightSky(graph, chunk, fine, made, level);
            lacking.visited = null;
            if (skySliced == Sliced.yes) {
                lamplit = Lamplit.sliced;
            }
        }
        return Meshed(made, glow, blendedOf(seen), lacking.read, lamplit);
    }

    bool isPastDeadline() {
        return deadline.hasPassed(nowMilliseconds()) || (batch !is null && batch.isStopped());
    }

    ulong inputsOf(ref const Graph graph, const(ChunkSlot)[] visited) const {
        ulong made = SplitMix(graph.lamps).next();
        foreach (index, ref beside; besides) {
            if (beside.presence == Presence.present) {
                made = SplitMix(made ^ index ^ chunkDigestOf(graph, beside.slot)).next();
            } else if (beside.presence == Presence.absent) {
                made = SplitMix(made ^ ~index).next();
            }
        }
        foreach (chunk; visited) {
            made = SplitMix(made ^ chunkDigestOf(graph, chunk)).next();
        }
        return made;
    }

    bool isLampWorthKeeping() const {
        return isLampLightWorthKeeping() || (keptValues.length > 0 && skySliced == Sliced.yes);
    }

    bool isLampLightWorthKeeping() const {
        return lampLights.length > 0 && (lamplit == Lamplit.sliced || resumed == Resumed.partly || lampRays >= KEPT_LAMP_RAYS);
    }

    LampRecord lampRecordOf(ref const Graph graph, ChunkSlot chunk) {
        LampRecord made = LampRecord(chunk, inputsOf(graph, visited.list.slice()), fineFaces.length);
        if (isLampLightWorthKeeping()) {
            made.lights.appendAll(lampLights.slice());
        }
        made.lacked.appendAll(awaited.slice());
        made.visited.appendAll(visited.list.slice());
        made.skyInputs = skyInputsOf(graph, visited.list.slice(), awaited.slice());
        made.skyEntries.appendAll(keptEntries.slice());
        made.skyValues.appendAll(keptValues.slice());
        return made;
    }

    ulong skyInputsOf(ref const Graph graph, const(ChunkSlot)[] read, const(Awaited)[] lacked) const {
        ulong made = SplitMix(read.length).next();
        foreach (chunk; read) {
            made = SplitMix(made ^ chunkDigestOf(graph, chunk) ^ nodeGroundDigestOf(graph, chunk.slot)).next();
        }
        foreach (awaited; lacked) {
            made = SplitMix(made ^ awaitedStateOf(graph, awaited)).next();
        }
        return made;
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

    ref const(MirrorPath) pathAlong(Corner corner, Vec3!int side, uint order) {
        Beside* beside = &besides[regionOf(side) * HOP_ORDER_COUNT + order];
        if (beside.presence == Presence.unresolved) {
            beside.path = pathOf(corner, side, order).path;
            beside.presence = Presence.pathed;
        }
        return beside.path;
    }

    const(Beside)* besideOf(ref const Graph graph, ChunkSlot chunk, Vec3!int side, uint order) {
        ubyte dimension = graph.layout.dimension;
        Beside* beside = &besides[regionOf(side) * HOP_ORDER_COUNT + order];
        if (beside.presence == Presence.unresolved || beside.presence == Presence.pathed) {
            beside.from = Vec3!int(spanStart(dimension, side.x), spanStart(dimension, side.y), spanStart(dimension, side.z));
            Hops hops = pathOf(chunk.corner, side, order);
            beside.path = hops.path;
            Maybe!DeepCell origin = graph.deepCell(chunk, beside.from, order, lacking);
            beside.presence = Presence.absent;
            if (origin.exists) {
                beside.presence = Presence.present;
                beside.slot = origin.value.chunk;
                beside.chunk = graph.chunks.at(origin.value.chunk);
                if (beside.chunk.hasDeferredMaterials) {
                    lacking.note(awaitedChunk(origin.value.chunk));
                }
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
        while (order < orders && pathAlong(chunk.corner, side, order) != path) {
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
        while (earlier < order && pathAlong(chunk.corner, side, earlier) != pathAlong(chunk.corner, side, order)) {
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
        return walkRay(graph, geometry, chunk, start, from, to, lacking).struck == Material.none;
    }

    void lightQuads(ref const Graph graph, ChunkSlot chunk, ref const ChunkCells fine, Quad[] made, Glow own, Level level) {
        ubyte dimension = graph.layout.dimension;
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
            lamplit = lightFaces(graph, chunk, fine);
            if (lamplit == Lamplit.whole) {
                final switch (level) {
                    case Level.fine:
                        assert(made.length == fineFaces.length);
                        foreach (index, ref quad; made) {
                            if (!glowing.has(quad.material())) {
                                quad.light = packedIrradiance(lampLights.ptr[index]);
                            }
                        }
                        break;
                    case Level.coarse:
                        lightCoarse(graph, chunk, fine, made, geometry.cutoffCosh());
                        break;
                }
            }
        }
    }

    Lamplit lightFaces(ref const Graph graph, ChunkSlot chunk, ref const ChunkCells fine) {
        fineFaces.clear();
        void collect(Vec3!int voxel, size_t axis, Facing facing, size_t index, size_t step) {
            fineFaces.append(FineFace(voxel, axis, signOfFacing(facing), fine.solidMaterial(index, step, facing)));
        }
        eachFace!collect(fine);
        if (stored !is null && stored.lights.length > 0) {
            resumption = Resumption.lost;
        }
        if (stored !is null && stored.lights.length > 0 && stored.faces == fineFaces.length && stored.inputs == inputsOf(graph, stored.visited.slice())) {
            resumption = Resumption.kept;
            lampLights.appendAll(stored.lights.slice());
            foreach (read; stored.visited.slice()) {
                visited.add(read);
            }
            foreach (missing; stored.lacked.slice()) {
                lacking.note(missing);
            }
            resumed = Resumed.partly;
            if (lampLights.length == fineFaces.length) {
                resumed = Resumed.wholly;
            }
        }
        double cutoff = geometry.cutoffCosh();
        lacking.visited = &visited;
        Lamplit made = Lamplit.whole;
        while (lampLights.length < fineFaces.length && made == Lamplit.whole) {
            FineFace face = fineFaces.ptr[lampLights.length];
            double[COLOR_PARTS] received = 0;
            if (!glowing.has(face.material)) {
                received = irradianceOn(graph, chunk, face.voxel, face.axis, face.sign, cutoff);
            }
            lampLights.append(received);
            if (lampLights.length < fineFaces.length && isPastDeadline()) {
                made = Lamplit.sliced;
            }
        }
        lacking.visited = null;
        return made;
    }

    void lightCoarse(ref const Graph graph, ChunkSlot chunk, ref const ChunkCells fine, Quad[] made, double cutoff) {
        double[COLOR_PARTS][SKY_REGIONS] targets = 0;
        uint[SKY_REGIONS] targetCounts;
        foreach (index, ref face; fineFaces.slice()) {
            if (!glowing.has(face.material)) {
                size_t entry = fineFaceEntry(graph.layout.dimension, face.voxel, face.axis, face.sign);
                fineLampStamps[entry] = skyStamp;
                fineLamps[entry] = lampLights.ptr[index];
            }
            foreach (corner; 0 .. CORNERS_PER_FACE) {
                uint region = skyRegionOf(facingOf(face.axis, face.sign), columnOf(face.voxel, face.axis, corner));
                targets[region][] += lampLights.ptr[index][];
                targetCounts[region] += 1;
            }
        }
        coarseLamps.clear();
        foreach (ref quad; made) {
            double[COLOR_PARTS] received = 0;
            if (!glowing.has(quad.material())) {
                received = coarseIrradianceOn(graph, chunk, fine, quad, cutoff);
            }
            coarseLamps.append(received);
        }
        double[COLOR_PARTS][SKY_REGIONS] held = 0;
        double[COLOR_PARTS][SKY_REGIONS] movable = 0;
        uint[SKY_REGIONS] counts;
        uint[SKY_REGIONS] movableFaces;
        foreach (face, ref quad; made) {
            Maybe!uint whole = wholeRegionOf(quad);
            foreach (corner; 0 .. CORNERS_PER_FACE) {
                uint region = faceCornerOf(quad.posAxis, corner).region;
                counts[region] += 1;
                if (whole.exists && !glowing.has(quad.material())) {
                    movable[region][] += coarseLamps.ptr[face][];
                } else {
                    held[region][] += coarseLamps.ptr[face][];
                }
            }
            if (whole.exists && !glowing.has(quad.material())) {
                movableFaces[whole.value] += 1;
            }
        }
        foreach (face, ref quad; made) {
            Maybe!uint whole = wholeRegionOf(quad);
            if (whole.exists && !glowing.has(quad.material()) && targetCounts[whole.value] > 0) {
                uint region = whole.value;
                double[COLOR_PARTS] needed;
                foreach (part; 0 .. COLOR_PARTS) {
                    needed[part] = targets[region][part] * counts[region] / targetCounts[region] - held[region][part];
                }
                if (lampLuminanceOf(movable[region]) > 0) {
                    double factor = higherOf(lampLuminanceOf(needed) / lampLuminanceOf(movable[region]), 0.0);
                    coarseLamps.ptr[face][] *= factor;
                } else {
                    foreach (part; 0 .. COLOR_PARTS) {
                        coarseLamps.ptr[face][part] = higherOf(needed[part] / (movableFaces[region] * CORNERS_PER_FACE), 0.0);
                    }
                }
            }
        }
        foreach (round; 0 .. LAMP_FITTING_ROUNDS) {
            double[SKY_REGIONS] sums = 0;
            foreach (face, ref quad; made) {
                foreach (corner; 0 .. CORNERS_PER_FACE) {
                    sums[faceCornerOf(quad.posAxis, corner).region] += lampLuminanceOf(coarseLamps.ptr[face]);
                }
            }
            foreach (face, ref quad; made) {
                double factor = 0;
                foreach (corner; 0 .. CORNERS_PER_FACE) {
                    uint region = faceCornerOf(quad.posAxis, corner).region;
                    if (sums[region] > 0 && targetCounts[region] > 0) {
                        factor += lampLuminanceOf(targets[region]) * counts[region] / targetCounts[region] / sums[region];
                    } else {
                        factor += 1;
                    }
                }
                coarseLamps.ptr[face][] *= factor / CORNERS_PER_FACE;
            }
        }
        foreach (face, ref quad; made) {
            if (!glowing.has(quad.material())) {
                quad.light = packedIrradiance(coarseLamps.ptr[face]);
            }
        }
    }

    double[COLOR_PARTS] fineIrradiance(ref const Graph graph, ChunkSlot chunk, Vec3!int voxel, size_t axis, int sign, double cutoff) {
        size_t entry = fineFaceEntry(graph.layout.dimension, voxel, axis, sign);
        if (fineLampStamps[entry] != skyStamp) {
            fineLampStamps[entry] = skyStamp;
            fineLamps[entry] = irradianceOn(graph, chunk, voxel, axis, sign, cutoff);
        }
        return fineLamps[entry];
    }

    double[COLOR_PARTS] coarseIrradianceOn(ref const Graph graph, ChunkSlot chunk, ref const ChunkCells fine, Quad quad, double cutoff) {
        size_t axis = quad.axis();
        Vec3!int voxel = quad.voxel();
        int sign = signOf(quad);
        Maybe!int[CORNERS_PER_FACE] planes;
        uint found = 0;
        foreach (column; 0 .. CORNERS_PER_FACE) {
            planes[column] = finePlaneOf(fine, columnOf(voxel, axis, column), axis, sign);
            if (planes[column].exists) {
                found += 1;
            }
        }
        if (found == 0) {
            foreach (column; 0 .. CORNERS_PER_FACE) {
                planes[column] = Maybe!int.of(voxel[axis]);
            }
        }
        double[COLOR_PARTS] sum = 0;
        double area = 0;
        foreach (column; 0 .. CORNERS_PER_FACE) {
            if (planes[column].exists) {
                Vec3!int at = columnOf(voxel, axis, column);
                at[axis] = planes[column].value;
                double weight = fineFaceArea(fine.dimension, at, axis);
                double[COLOR_PARTS] received = fineIrradiance(graph, chunk, at, axis, sign, cutoff);
                foreach (part; 0 .. COLOR_PARTS) {
                    sum[part] += weight * received[part];
                }
                area += weight;
            }
        }
        foreach (part; 0 .. COLOR_PARTS) {
            sum[part] /= area;
        }
        return sum;
    }

    double fineFaceArea(ubyte dimension, Vec3!int at, size_t axis) const {
        Vec3!int cell = at;
        int side = -1;
        if (at[axis] == dimension) {
            cell[axis] -= 1;
            side = 1;
        }
        return geometry.faceArea(cell, axis, side);
    }

    Maybe!int finePlaneOf(ref const ChunkCells fine, Vec3!int column, size_t axis, int sign) const {
        int deeper = 1;
        int last = fine.dimension;
        if (sign > 0) {
            deeper = -1;
            last = 0;
        }
        int depths = COARSE_SCALE;
        if (column[axis] == last) {
            depths = 1;
        }
        foreach (depth; 0 .. depths) {
            Vec3!int high = column;
            high[axis] += deeper * depth;
            Vec3!int low = high;
            low[axis] -= 1;
            if (fine.facingAt(padded[paddedIndex(fine.dimension, high)], padded[paddedIndex(fine.dimension, low)], high[axis]) == Maybe!Facing.of(facingOfSign(sign))) {
                return Maybe!int.of(high[axis]);
            }
        }
        return Maybe!int.init;
    }

    void prepareSky(ref const Graph graph, ChunkSlot chunk) {
        if (generation == 0) {
            nextGroundEpoch();
        }
        Grounds grounds;
        const(NodeGroundEntry)* node = nodeGroundOf(graph, chunk.slot);
        if (node.read == Neighbourhood.partial) {
            lacking.note(Awaited(chunk.slot, GROUND_PART));
        }
        if (node.surfaces.exists) {
            grounds = node.surfaces.value.grounds;
        }
        double middle = graph.layout.dimension * 0.5;
        airs = litAirsOf(graph, chunk.slot, grounds, toCorners[chunk.corner], geometry.point(Vec3!double(middle, middle, middle)));
    }

    double skyUp(ref const Graph graph, ChunkSlot chunk, Vec4!double point) {
        awaited.clear();
        lacking = Lacking(&awaited, Neighbourhood.whole);
        prepareSky(graph, chunk);
        double made = 0;
        if (airs.count > 0) {
            Vec4!double up = upAt(airs.airs[0].normal, point);
            Vec4!double across = orthogonalTo(point, up, Vec4!double.init);
            made = skyOn(graph, chunk, point, CornerFrame(up, across, orthogonalTo(point, up, across)), eyeRays[], Sampling.whole);
        }
        return made;
    }

    double skyOn(ref const Graph graph, ChunkSlot chunk, Vec4!double point, CornerFrame frame, const(SkyRay)[] rays, Sampling sampling) {
        foreach (index; 0 .. airs.count) {
            airShares[index] = shareAt(airs, index, point);
        }
        SkyTally tally;
        final switch (sampling) {
            case Sampling.whole:
                foreach (ref ray; rays) {
                    castSky(graph, chunk, point, frame, ray, tally);
                }
                break;
            case Sampling.adaptive:
                foreach (index, ref ray; rays) {
                    if (isQuickRay(index)) {
                        castSky(graph, chunk, point, frame, ray, tally);
                    }
                }
                if (tally.escaped > 0 && tally.escaped < tally.rays) {
                    foreach (index, ref ray; rays) {
                        if (!isQuickRay(index)) {
                            castSky(graph, chunk, point, frame, ray, tally);
                        }
                    }
                }
                break;
        }
        return tally.light();
    }

    void castSky(ref const Graph graph, ChunkSlot chunk, Vec4!double point, CornerFrame frame, ref const SkyRay ray, ref SkyTally tally) {
        if (!putOff.exists) {
            castOpen(graph, chunk, point, frame, ray, tally);
        }
    }

    void castOpen(ref const Graph graph, ChunkSlot chunk, Vec4!double point, CornerFrame frame, ref const SkyRay ray, ref SkyTally tally) {
        Vec4!double heading = frame.normal * ray.along + frame.across * ray.across + frame.beside * ray.beside;
        double light = 0;
        foreach (index, ref air; airs.airs[0 .. airs.count]) {
            if (airShares[index] > 0) {
                double[3] radiance = radianceAlong(air, point, heading);
                light += airShares[index] * (LUMA[0] * radiance[0] + LUMA[1] * radiance[1] + LUMA[2] * radiance[2]);
            }
        }
        tally.sky += light;
        tally.rays += 1;
        size_t lacksBefore = awaited.length;
        SkyEnd end = skyEndOf(graph, chunk, point, heading);
        if (batch !is null) {
            foreach (lacked; awaited.slice()[lacksBefore .. $]) {
                if (lacked.part < CORNER_COUNT && batch.isComing(ChunkSlot(lacked.slot, cast(Corner) lacked.part))) {
                    putOff = Maybe!Awaited.of(lacked);
                }
            }
        }
        final switch (end.reach) {
            case Reach.escaped:
                tally.seen += light;
                tally.escaped += 1;
                break;
            case Reach.struck:
                tally.reflected += albedos[end.struck.id];
                tally.struck += 1;
                break;
            case Reach.buried:
                tally.buried += 1;
                break;
        }
    }

    SkyEnd skyEndOf(ref const Graph graph, ChunkSlot chunk, Vec4!double point, Vec4!double heading) {
        ubyte dimension = graph.layout.dimension;
        Vec4!double near = point * coshStart + heading * sinhStart;
        Vec4!double far = near * coshSkyReach + (heading * coshStart + point * sinhStart) * sinhSkyReach;
        RayWalk walk = RayWalk(chunk, near, far);
        walk.until = nearUntil;
        bool known = true;
        Maybe!Mirror outside = outsideOf(walk.near, dimension);
        while (known && outside.exists) {
            known = walk.cross(graph, geometry, outside.value, lacking);
            outside = outsideOf(walk.near, dimension);
        }
        SkyEnd made;
        ChunkSlot last = walk.chunk;
        Vec4!double lastFar = walk.far;
        Walked walked = Walked.within;
        Vec4!double left;
        if (known) {
            foreach (axis; 0 .. AXIS_COUNT) {
                walk.cell[axis] = gridOf(geometry, dimension, walk.near.c[axis] / walk.near.c[3]);
            }
            lacking.visit(walk.chunk);
            const(Chunk)* start = graph.chunks.at(walk.chunk);
            if (start.state == ChunkState.populated && !isSeeThrough(start.voxels.at(indexIn(dimension, walk.cell)))) {
                made = SkyEnd(Reach.struck, start.voxels.at(indexIn(dimension, walk.cell)), 0);
            } else {
                RayEnd end = walkOn(graph, geometry, walk, lacking);
                made.struck = end.struck;
                made.along = end.along;
                last = end.chunk;
                lastFar = end.far;
                walked = end.walked;
                left = end.left;
                if (made.struck != Material.none) {
                    made.reach = Reach.struck;
                }
            }
        }
        if (made.reach == Reach.escaped && walked == Walked.left) {
            made.reach = farReach(graph, last, left, lastFar);
        } else if (made.reach == Reach.escaped && isBuriedAt(graph, last, lastFar)) {
            made.reach = Reach.buried;
        }
        return made;
    }

    Reach farReach(ref const Graph graph, ChunkSlot chunk, Vec4!double left, Vec4!double end) {
        if (isBuriedAt(graph, chunk, left) || isBuriedAt(graph, chunk, end)) {
            return Reach.buried;
        } else {
            return Reach.escaped;
        }
    }

    bool isBuriedAt(ref const Graph graph, ChunkSlot chunk, Vec4!double point) {
        lacking.visit(chunk);
        GroundEntry* entry = groundOf(graph, chunk);
        if (entry.read == Neighbourhood.partial) {
            lacking.note(Awaited(chunk.slot, GROUND_PART));
        }
        return entry.test.exists && entry.test.value.isBuried(graph, chunk, point, reliefScratch, lacking);
    }

    Maybe!Mirror outsideOf(Vec4!double near, ubyte dimension) const {
        Maybe!Mirror made;
        foreach (axis; 0 .. AXIS_COUNT) {
            double klein = near.c[axis] / near.c[3];
            if (klein < 0) {
                made = Maybe!Mirror.of(Mirror(cast(ubyte) axis, -1));
            } else if (klein > geometry.halves[2 * dimension]) {
                made = Maybe!Mirror.of(Mirror(cast(ubyte) axis, 1));
            }
        }
        return made;
    }

    GroundEntry* groundOf(ref const Graph graph, ChunkSlot chunk) {
        ulong key = chunk.slot | cast(ulong) chunk.corner << KEY_CORNER_SHIFT | cast(ulong) groundEpoch << GROUND_EPOCH_SHIFT;
        GroundEntry* entry = &groundEntries[SplitMix(key & KEY_PLACE_MASK).next() % GROUND_SLOTS];
        if (entry.key != key) {
            entry.key = key;
            const(NodeGroundEntry)* node = nodeGroundOf(graph, chunk.slot);
            entry.test = Maybe!GroundTest.init;
            entry.read = node.read;
            if (node.surfaces.exists) {
                entry.test = Maybe!GroundTest.of(GroundTest(node.surfaces.value.movedBy(toCorners[chunk.corner])));
            }
        }
        return entry;
    }

    const(NodeGroundEntry)* nodeGroundOf(ref const Graph graph, uint slot) {
        ulong key = slot | cast(ulong) groundEpoch << GROUND_EPOCH_SHIFT;
        NodeGroundEntry* entry = &nodeGrounds[SplitMix(key & KEY_PLACE_MASK).next() % NODE_GROUND_SLOTS];
        if (entry.key != key) {
            entry.key = key;
            entry.surfaces = nodeSurfacesOf(graph, slot);
            entry.read = graph.groundReadOf(slot);
        }
        return entry;
    }

    void nextGroundEpoch() {
        if (groundEpoch == GROUND_EPOCHS) {
            foreach (ref entry; groundEntries[0 .. GROUND_SLOTS]) {
                entry.key = 0;
            }
            foreach (ref entry; nodeGrounds[0 .. NODE_GROUND_SLOTS]) {
                entry.key = 0;
            }
            groundEpoch = 0;
        }
        groundEpoch += 1;
    }

    void beginPass() {
        generation += 1;
        nextGroundEpoch();
    }

    void lightSky(ref const Graph graph, ChunkSlot chunk, ref const ChunkCells fine, Quad[] made, Level level) {
        lacking.visit(chunk);
        foreach (direction; DIRECTIONS) {
            Maybe!ChunkSlot beside = graph.chunkNeighborSlot(chunk, direction);
            if (beside.exists) {
                lacking.visit(beside.value);
            }
        }
        prepareSky(graph, chunk);
        resumeSky(graph);
        uint scale = 1;
        if (level == Level.coarse) {
            scale = COARSE_SCALE;
        }
        foreach (ref quad; made) {
            size_t axis = quad.axis();
            Vec3!int voxel = quad.voxel();
            int sign = signOf(quad);
            uint packed = 0;
            foreach (corner; 0 .. CORNERS_PER_FACE) {
                Vec3!int at = voxel;
                at[(axis + 1) % AXIS_COUNT] += cast(int)((corner & 1) * scale);
                at[(axis + 2) % AXIS_COUNT] += cast(int)((corner >> 1) * scale);
                packed |= skyCodeOf(skyAt(graph, chunk, at, axis, sign)) << (SKY_BITS * corner);
            }
            quad.sky = packed;
        }
        if (level == Level.coarse) {
            matchRegions(graph, chunk, fine, made);
        }
        foreach (ref quad; made) {
            quad.flipByLight();
        }
    }

    void resumeSky(ref const Graph graph) {
        if (stored !is null && stored.skyValues.length > 0) {
            keptFound += 1;
            resumption = Resumption.lost;
        }
        if (stored !is null && stored.skyValues.length > 0 && stored.skyInputs == skyInputsOf(graph, stored.visited.slice(), stored.lacked.slice())) {
            keptValid += 1;
            resumption = Resumption.kept;
            foreach (index, entry; stored.skyEntries.slice()) {
                gatheredStamps[entry] = skyStamp;
                gatheredSky[entry] = stored.skyValues.ptr[index];
            }
            keptEntries.appendAll(stored.skyEntries.slice());
            keptValues.appendAll(stored.skyValues.slice());
            foreach (read; stored.visited.slice()) {
                visited.add(read);
            }
            foreach (missing; stored.lacked.slice()) {
                lacking.note(missing);
            }
        }
    }

    void matchRegions(ref const Graph graph, ChunkSlot chunk, ref const ChunkCells fine, Quad[] made) {
        ulong adjustable = 0;
        foreach (ref quad; made) {
            foreach (corner; 0 .. CORNERS_PER_FACE) {
                FaceCorner at = faceCornerOf(quad.posAxis, corner);
                if (!isShared(fine.dimension, at.at, quad.axis())) {
                    adjustable |= 1UL << at.region;
                }
            }
        }
        double[SKY_REGIONS] fineSums = 0;
        uint[SKY_REGIONS] fineCounts;
        void addFine(Vec3!int voxel, size_t axis, Facing facing, size_t index, size_t step) {
            int sign = signOfFacing(facing);
            foreach (corner; 0 .. CORNERS_PER_FACE) {
                Vec3!int at = columnOf(voxel, axis, corner);
                uint region = skyRegionOf(facingOf(axis, sign), at);
                if ((adjustable & (1UL << region)) != 0) {
                    fineSums[region] += skyCodeOf(skyAt(graph, chunk, at, axis, sign));
                    fineCounts[region] += 1;
                }
            }
        }
        eachFace!addFine(fine);
        cornerLights.clear();
        foreach (ref quad; made) {
            foreach (corner; 0 .. CORNERS_PER_FACE) {
                cornerLights.append((quad.sky >> (SKY_BITS * corner)) & SKY_MOST);
            }
        }
        foreach (pass; 0 .. SKY_FITTING_PASSES) {
            double[SKY_REGIONS] wanted = 0;
            foreach (face, ref quad; made) {
                foreach (corner; 0 .. CORNERS_PER_FACE) {
                    uint region = faceCornerOf(quad.posAxis, corner).region;
                    if (fineCounts[region] > 0) {
                        wanted[region] += fineSums[region] / fineCounts[region] - cornerLights.ptr[face * CORNERS_PER_FACE + corner];
                    }
                }
            }
            uint[SKY_REGIONS] movable;
            foreach (face, ref quad; made) {
                foreach (corner; 0 .. CORNERS_PER_FACE) {
                    FaceCorner at = faceCornerOf(quad.posAxis, corner);
                    if (isMovable(fine.dimension, at, quad.axis(), cornerLights.ptr[face * CORNERS_PER_FACE + corner], wanted[at.region])) {
                        movable[at.region] += 1;
                    }
                }
            }
            foreach (face, ref quad; made) {
                foreach (corner; 0 .. CORNERS_PER_FACE) {
                    FaceCorner at = faceCornerOf(quad.posAxis, corner);
                    double* light = &cornerLights.ptr[face * CORNERS_PER_FACE + corner];
                    if (isMovable(fine.dimension, at, quad.axis(), *light, wanted[at.region])) {
                        *light = clamped(*light + wanted[at.region] / movable[at.region], 0.0, cast(double) SKY_MOST);
                    }
                }
            }
        }
        foreach (face, ref quad; made) {
            uint packed = 0;
            foreach (corner; 0 .. CORNERS_PER_FACE) {
                packed |= cast(uint)(cornerLights.ptr[face * CORNERS_PER_FACE + corner] + 0.5) << (SKY_BITS * corner);
            }
            quad.sky = packed;
        }
    }

    float skyAt(ref const Graph graph, ChunkSlot chunk, Vec3!int at, size_t axis, int sign) {
        size_t entry = skyEntryOf(graph.layout.dimension, at, axis, sign);
        if (cornerStamps[entry] != skyStamp) {
            cornerStamps[entry] = skyStamp;
            cornerSky[entry] = cast(float) clamped(patchSkyAt(graph, chunk, at, axis, sign, SKY_PATCH), 0.0, SKY_SCALE);
        }
        return cornerSky[entry];
    }


    void nextSkyStamp(ubyte dimension) {
        if (skyStamp == uint.max) {
            gatheredStamps[0 .. skyEntries(dimension)] = 0;
            cornerStamps[0 .. skyEntries(dimension)] = 0;
            fineLampStamps[0 .. fineFaceEntries(dimension)] = 0;
            skyStamp = 0;
        }
        skyStamp += 1;
    }

    double patchSkyAt(ref const Graph graph, ChunkSlot chunk, Vec3!int at, size_t axis, int sign, int patch) {
        if (patch == 1) {
            return gatheredSkyAt(graph, chunk, at, axis, sign);
        }
        ubyte dimension = graph.layout.dimension;
        PatchCorners around = PatchCorners.of(dimension, at, axis, patch);
        double sum = 0;
        double least = double.infinity;
        double most = 0;
        bool whole = true;
        foreach (corner; 0 .. CORNERS_PER_FACE) {
            if (around.weights[corner] > 0) {
                double light = gatheredSkyAt(graph, chunk, around.points[corner], axis, sign);
                sum += around.weights[corner] * light;
                least = lowerOf(least, light);
                most = higherOf(most, light);
                whole = whole && isOpenBetween(dimension, at, around.points[corner], axis, sign);
            }
        }
        if (most == 0 || (whole && most - least <= SKY_AGREES)) {
            return sum;
        } else {
            return patchSkyAt(graph, chunk, at, axis, sign, finerPatch(patch));
        }
    }

    double gatheredSkyAt(ref const Graph graph, ChunkSlot chunk, Vec3!int at, size_t axis, int sign) {
        ubyte dimension = graph.layout.dimension;
        size_t entry = skyEntryOf(dimension, at, axis, sign);
        if (gatheredStamps[entry] != skyStamp && skySliced == Sliced.no && !putOff.exists) {
            Vec4!double point = geometry.point(Vec3!double(at.x, at.y, at.z));
            double gathered = skyOn(graph, chunk, point, cornerFrame(dimension, chunk.corner, at, axis, sign), skyRays[], Sampling.adaptive);
            if (!putOff.exists) {
                gatheredStamps[entry] = skyStamp;
                gatheredSky[entry] = cast(float) gathered;
                keptEntries.append(cast(uint) entry);
                keptValues.append(gatheredSky[entry]);
                if (isPastDeadline()) {
                    skySliced = Sliced.yes;
                }
            }
        }
        if (gatheredStamps[entry] == skyStamp) {
            return gatheredSky[entry];
        } else {
            return 0;
        }
    }

    CornerFrame cornerFrame(ubyte dimension, Corner corner, Vec3!int at, size_t axis, int sign) const {
        size_t b = (axis + 1) % AXIS_COUNT;
        size_t c = (axis + 2) % AXIS_COUNT;
        Vec4!double normal = geometry.plane(axis, at[axis]) * sign;
        if (at[b] == dimension && at[c] == dimension && at[axis] == dimension) {
            return nodeFrame(corner, geometry.point(Vec3!double(at.x, at.y, at.z)), normal);
        } else if (at[b] == dimension && at[c] == dimension) {
            return lineFrame(corner, geometry.point(Vec3!double(at.x, at.y, at.z)), normal, geometry.plane(b, dimension), geometry.plane(c, dimension));
        }
        Vec4!double[AXIS_COUNT] axes = gridAxesAt(geometry, Vec3!double(at.x, at.y, at.z), dimension);
        size_t[2] sides = [b, c];
        foreach (each; sides) {
            if (at[each] == dimension) {
                normal = normal + geometry.reflected(normal, Mirror(cast(ubyte) each, 1));
                axes[each] = geometry.plane(each, dimension);
            }
        }
        Vec4!double across = axes[b] + axes[c];
        Vec4!double beside = axes[b] - axes[c];
        return CornerFrame(normal * (1 / sqrt(normal.minkowski(normal))), across * (1 / sqrt(across.minkowski(across))), beside * (1 / sqrt(beside.minkowski(beside))));
    }

    CornerFrame lineFrame(Corner corner, Vec4!double point, Vec4!double normal, Vec4!double first, Vec4!double second) const {
        Vec4!double other = second - first * second.minkowski(first);
        other = other * (1 / sqrt(other.minkowski(other)));
        Vec4!double line = normal - first * normal.minkowski(first) - other * normal.minkowski(other);
        return nodeFrame(corner, point, line * (1 / sqrt(line.minkowski(line))));
    }

    CornerFrame nodeFrame(Corner corner, Vec4!double point, Vec4!double normal) const {
        Motion!double toNode = toCorners[corner].inverse();
        Vec4!double inNode = toNode * point;
        Vec4!double along = toNode * normal;
        Vec4!double across = LINE_HELPER + inNode * LINE_HELPER.minkowski(inNode) - along * LINE_HELPER.minkowski(along);
        across = across * (1 / sqrt(across.minkowski(across)));
        Vec4!double beside = orthogonalTo(inNode, along, across);
        Motion!double back = toCorners[corner];
        return CornerFrame(normal, back * across, back * beside);
    }

    bool isOpenBetween(ubyte dimension, Vec3!int from, Vec3!int to, size_t axis, int sign) const {
        if (from == to) {
            return true;
        }
        size_t b = (axis + 1) % AXIS_COUNT;
        size_t c = (axis + 2) % AXIS_COUNT;
        int layer = from[axis];
        if (sign < 0) {
            layer -= 1;
        }
        bool open = false;
        foreach (sideB; 0 .. 2) {
            foreach (sideC; 0 .. 2) {
                if ((sideB == 0 || from[b] == to[b]) && (sideC == 0 || from[c] == to[c])) {
                    open = open || isOpenSpan(dimension, layer, axis, spanOf(from[b], to[b], sideB), spanOf(from[c], to[c], sideC));
                }
            }
        }
        return open;
    }

    bool isOpenSpan(ubyte dimension, int layer, size_t axis, Span spanB, Span spanC) const {
        Vec3!int cell;
        cell[axis] = layer;
        bool open = true;
        foreach (b; spanB.low .. spanB.high) {
            foreach (c; spanC.low .. spanC.high) {
                cell[(axis + 1) % AXIS_COUNT] = b;
                cell[(axis + 2) % AXIS_COUNT] = c;
                open = open && isSeeThrough(padded[paddedIndex(dimension, cell)]);
            }
        }
        return open;
    }

    double[COLOR_PARTS] irradianceOn(ref const Graph graph, ChunkSlot chunk, Vec3!int voxel, size_t axis, int sign, double cutoff) {
        Vec3!int open = voxel;
        if (sign < 0) {
            open[axis] -= 1;
        }
        Vec3!double center = Vec3!double(voxel.x + 0.5, voxel.y + 0.5, voxel.z + 0.5);
        center[axis] = voxel[axis];
        Vec4!double at = geometry.point(center);
        Vec4!double normal = geometry.plane(axis, center[axis]) * sign;
        double[COLOR_PARTS] sum = 0;
        foreach (ref emitter; emitters.slice()) {
            double coshApart = -at.minkowski(emitter.at);
            if (coshApart < cutoff && coshApart > SAME_CENTER_COSH) {
                double received = normal.minkowski(tangentToward(at, emitter.at));
                double sent = emitter.normal.minkowski(tangentToward(emitter.at, at));
                if (received > 0 && sent > 0) {
                    lampRays += 1;
                    if (isLitThrough(graph, chunk, geometry, at, open, emitter.at)) {
                        double sinhSquared = coshApart * coshApart - 1;
                        double share = received * sent / (sinhSquared * sinhSquared);
                        foreach (part; 0 .. COLOR_PARTS) {
                            sum[part] += emitter.power[part] * share;
                        }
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
    Resumed resumed;
    uint emitters;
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
    uint emitters;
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
    Array!ChunkSlot resuming;
    Array!ChunkSlot dropped;
    Array!Awaited awaited;
    Array!Awaiting awaiting;
    Array!PutOff deferred;
    Array!ChunkSlot unapplied;
    Array!LampRecord kept;
}

struct MeshBatch {
    Array!WorkerMeshes workers;
    const(Graph)* graph;
    const(Streamer)* streamer;
    const(NearbyScratch)* nearby;
    Array!PutOff held;
    Bits gone;
    Array!LampRecord lamps;
    HashMap!(ChunkSlot, uint) lampIndex;
    Array!uint freeLamps;
    Array!KeptOrder keptOrder;
    size_t keptHead;
    size_t keptBytes;
    size_t keptCount;
    uint keptSerial;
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
        settleLamps();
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
            workers.ptr[i].resuming.clear();
            workers.ptr[i].dropped.clear();
            workers.ptr[i].awaited.clear();
            workers.ptr[i].awaiting.clear();
            workers.ptr[i].deferred.clear();
            workers.ptr[i].unapplied.clear();
            workers.ptr[i].mesher.beginPass();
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

    Maybe!Awaited comingAround(ref Mesher mesher, ChunkSlot chunk) const {
        ubyte dimension = graph.layout.dimension;
        mesher.awaited.clear();
        Lacking lacking = Lacking(&mesher.awaited, Neighbourhood.whole);
        foreach (z; -1 .. 2) {
            foreach (y; -1 .. 2) {
                foreach (x; -1 .. 2) {
                    (*graph).deepCell(chunk, Vec3!int(justBeside(dimension, x), justBeside(dimension, y), justBeside(dimension, z)), 0, lacking);
                }
            }
        }
        foreach (awaited; mesher.awaited.slice()) {
            if (awaited.part < CORNER_COUNT && isComing(ChunkSlot(awaited.slot, cast(Corner) awaited.part))) {
                return Maybe!Awaited.of(awaited);
            }
        }
        return Maybe!Awaited.init;
    }

    bool isComing(ChunkSlot chunk) const {
        ChunkState state = graph.chunks.at(chunk).state;
        if (state == ChunkState.generating) {
            return true;
        } else if (state == ChunkState.fresh && streamer.isScanPending(chunk.slot)) {
            MaybeIndex!uint index = nearby.indexOf(chunk.slot);
            return index.exists && streamer.isInRange(*graph, nearby.nodes.ptr[index.value], chunk.corner);
        } else {
            return false;
        }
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
            foreach_reverse (slot; worker.resuming.slice()) {
                target.chunks.queueFirst(slot);
            }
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

    const(LampRecord)* lampOf(ChunkSlot slot) const {
        const(uint)* place = lampIndex.find(slot);
        if (place is null) {
            return null;
        } else {
            return &lamps.ptr[*place];
        }
    }

    void settleLamps() {
        foreach (ref worker; workers.slice()) {
            foreach (ref record; worker.kept.slice()) {
                keepRecord(record);
            }
            worker.kept.clear();
        }
        while (keptBytes > MOST_KEPT_BYTES) {
            forgetOldest();
        }
        if (keptOrder.length - keptHead > 2 * keptCount + KEPT_ORDER_SLACK) {
            compactOrder();
        }
    }

    void keepRecord(LampRecord record) {
        keptSerial += 1;
        record.serial = keptSerial;
        const(uint)* held = lampIndex.find(record.slot);
        uint place = cast(uint) lamps.length;
        if (held !is null) {
            place = *held;
            keptBytes -= lamps.ptr[place].size();
            lamps.ptr[place].release();
        } else if (freeLamps.length > 0) {
            place = freeLamps.ptr[freeLamps.length - 1];
            freeLamps.length -= 1;
            lampIndex.insert(record.slot, place);
            keptCount += 1;
        } else {
            lamps.append(LampRecord.init);
            lampIndex.insert(record.slot, place);
            keptCount += 1;
        }
        lamps.ptr[place] = record;
        keptBytes += record.size();
        keptOrder.append(KeptOrder(record.slot, record.serial));
    }

    bool isCurrent(KeptOrder entry) const {
        const(uint)* place = lampIndex.find(entry.slot);
        return place !is null && lamps.ptr[*place].serial == entry.serial;
    }

    void forgetOldest() {
        KeptOrder oldest = keptOrder.ptr[keptHead];
        keptHead += 1;
        if (isCurrent(oldest)) {
            dropLamp(*lampIndex.find(oldest.slot), oldest.slot);
        }
    }

    void dropLamp(uint place, ChunkSlot slot) {
        keptBytes -= lamps.ptr[place].size();
        lamps.ptr[place].release();
        lamps.ptr[place] = LampRecord.init;
        lampIndex.remove(slot);
        freeLamps.append(place);
        keptCount -= 1;
    }

    void forgetUnloaded(const(Unloaded)[] unloaded) {
        if (unloaded.length > 0) {
            foreach (released; unloaded) {
                gone.cover(released.slot + 1);
                gone.set(released.slot);
                foreach (corner; 0 .. CORNER_COUNT) {
                    const(uint)* place = lampIndex.find(ChunkSlot(released.slot, cast(Corner) corner));
                    if (place !is null) {
                        dropLamp(*place, ChunkSlot(released.slot, cast(Corner) corner));
                    }
                }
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
        foreach (ref record; lamps.slice()) {
            record.release();
        }
        lamps.clear();
        lampIndex.clear();
        freeLamps.clear();
        keptOrder.clear();
        keptHead = 0;
        keptBytes = 0;
        keptCount = 0;
    }

    void compactOrder() {
        size_t kept = 0;
        foreach (index; keptHead .. keptOrder.length) {
            if (isCurrent(keptOrder.ptr[index])) {
                keptOrder.ptr[kept] = keptOrder.ptr[index];
                kept += 1;
            }
        }
        keptOrder.length = kept;
        keptHead = 0;
    }

    void settleGlow(ref Graph target) {
        Array!ChunkSlot around;
        foreach (ref worker; workers.slice()) {
            foreach (ref record; worker.records.slice()) {
                if (target.chunks.has(record.slot.slot) && target.chunks.at(record.slot).isGlowing != (record.glow == Glow.shown)) {
                    target.chunks.existing(record.slot).glow = record.glow;
                    target.lamps = Glow.shown;
                    target.touchChunksSurrounding(record.slot, around);
                    target.touchChunksBeside(record.slot, around);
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
            workers.ptr[i].resuming.release();
            workers.ptr[i].dropped.release();
            workers.ptr[i].awaited.release();
            workers.ptr[i].awaiting.release();
            workers.ptr[i].deferred.release();
            workers.ptr[i].unapplied.release();
            foreach (ref record; workers.ptr[i].kept.slice()) {
                record.release();
            }
            workers.ptr[i].kept.release();
        }
        workers.release();
        held.release();
        gone.release();
        foreach (ref record; lamps.slice()) {
            record.release();
        }
        lamps.release();
        lampIndex.release();
        freeLamps.release();
        keptOrder.release();
        keptHead = 0;
        keptBytes = 0;
        keptCount = 0;
    }
}

struct ChunkVertex {
    ChunkSlot chunk;
    Vec3!int vertex;
}

void touchChunksTracing(ref const Graph graph, ChunkSlot chunk, ref Array!ChunkSlot holders) {
    int dimension = graph.layout.dimension;
    Array!ChunkVertex found;
    foreach (corner; 0 .. 1 << AXIS_COUNT) {
        Vec3!int vertex;
        foreach (axis; 0 .. AXIS_COUNT) {
            vertex[axis] = ((corner >> axis) & 1) * dimension;
        }
        found.append(ChunkVertex(chunk, vertex));
    }
    size_t next = 0;
    while (next < found.length) {
        ChunkVertex at = found.ptr[next];
        foreach (axis; 0 .. AXIS_COUNT) {
            Sign sign = Sign.minus;
            if (at.vertex[axis] == dimension) {
                sign = Sign.plus;
            }
            Direction direction = Direction(cast(Axis) axis, sign);
            Maybe!ChunkSlot beside = graph.chunkNeighborSlot(at.chunk, direction);
            if (beside.exists) {
                ChunkVertex reached = ChunkVertex(beside.value, neighborAxisMap(at.chunk.corner, direction).apply(at.vertex));
                bool listed = false;
                foreach (ref held; found.slice()) {
                    listed = listed || (held.chunk == reached.chunk && held.vertex == reached.vertex);
                }
                if (!listed) {
                    found.append(reached);
                }
            }
        }
        next += 1;
    }
    foreach (ref held; found.slice()) {
        bool listed = false;
        foreach (each; holders.slice()) {
            listed = listed || each == held.chunk;
        }
        if (!listed) {
            holders.append(held.chunk);
        }
    }
    found.release();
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
        Maybe!Awaited coming;
        if (chunk.drawn != Drawn.whole) {
            coming = batch.comingAround(output.mesher, slot);
        }
        if ((*graph).isBesideUnsettled(slot)) {
            output.waiting.append(slot);
        } else if (coming.exists) {
            output.awaiting.append(Awaiting(slot, cast(uint) output.awaited.length, 1, Registration.deferred));
            output.awaited.append(coming.value);
            output.deferred.append(PutOff(slot, ChunkSlot(coming.value.slot, cast(Corner) coming.value.part)));
            output.unapplied.append(slot);
        } else {
            Level level = Level.coarse;
            if (batch.fine.nearby is null || batch.fine.holds(slot) || (chunk.drawn != Drawn.none && chunk.drawnLevel == Level.fine && batch.keptFine.holds(slot)) || batch.zone.holds(slot) || graph.layout.dimension % COARSE_SCALE != 0) {
                level = Level.fine;
            }
            output.mesher.deadline = batch.deadline;
            output.mesher.stored = batch.lampOf(slot);
            output.mesher.batch = batch;
            double began = nowMilliseconds();
            Meshed made = output.mesher.mesh(*graph, slot, level);
            output.meshed += 1;
            output.ended = nowMilliseconds();
            double took = output.ended - began;
            output.busyMilliseconds += took;
            if (took > output.slowest.milliseconds) {
                output.slowest = MeshCost(took, cast(uint) output.mesher.emitters.length, cast(uint) made.quads.length, level);
            }
            if (output.mesher.isLampWorthKeeping()) {
                output.kept.append(output.mesher.lampRecordOf(*graph, slot));
            }
            if (output.mesher.putOff.exists && chunk.drawn != Drawn.whole) {
                Awaited lacked = output.mesher.putOff.value;
                output.awaiting.append(Awaiting(slot, cast(uint) output.awaited.length, 1, Registration.deferred));
                output.awaited.append(lacked);
                output.deferred.append(PutOff(slot, ChunkSlot(lacked.slot, cast(Corner) lacked.part)));
                output.unapplied.append(slot);
            } else if (made.lamplit == Lamplit.sliced && output.mesher.resumption == Resumption.lost) {
                output.waiting.append(slot);
            } else if (made.lamplit == Lamplit.sliced) {
                output.resuming.append(slot);
            } else {
                settleMeshed(batch, *output, slot, made, level);
            }
        }
    }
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
        MeshRecord record = MeshRecord(slot, graph.chunks.blockOf(slot.slot), cast(uint) output.faces.length, cast(uint) meshed.length, cast(uint) output.details.length, 0, made.glow, made.blended, level, made.read, facesDigestOf(meshed), 0, output.mesher.resumed, cast(uint) output.mesher.emitters.length);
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

uint lightDigestOf(const(Quad)[] quads) {
    ulong made = 0;
    foreach (ref quad; quads) {
        made = SplitMix(made ^ quad.sky ^ (cast(ulong) quad.light << 32)).next();
    }
    return cast(uint) made;
}

int solidSideStep(Facing facing) {
    if (facing == Facing.inward) {
        return 0;
    } else {
        return 1;
    }
}
