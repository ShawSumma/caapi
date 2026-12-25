module common.worldgen.climate;

import core.bitop : bsf, bsr;
import core.stdc.math : fabsf, floorf, sqrtf;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : acoshAtCompileTime, clamped, coshAtCompileTime, higherOf, lowerOf, smoothStep, sqrtAtCompileTime;
import base.readiness : Readiness;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import common.graph : NodeId;
import common.settings : CHUNK_DIMENSION;
import common.view : GraphView;
import common.worldgen.horospheres : CornerKey;
import common.worldgen.palette : DRIFT_COUNT, Drift, GroundDress, Palette, highestBy, laidBy, lowestBy, shapedBy;
import common.worldgen.shell : latticeHash;
import contract.material : Material;
import geometry.cube : AXIS_COUNT;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT, FACE_DISTANCE, Face, HONEYCOMB, cornerToNode, cubeScale, cubeToNode, direction, faceBit, faces, nodeToCorner;
import geometry.lorentz : Mat4, Vec4;

enum float UNDERSIDE_SWING = 0.5f;
enum float SLACK_SPREADS = 4;

immutable ulong[DRIFT_COUNT] DRIFT_SALTS = [0x51ED2701, 0x7A3D9C11, 0x2B992DD3, 0x6C8E9CF5, 0x3C6EF372, 0x1F83D9AB, 0x5D1E7A3B];

float boundOf(ref const Palette palette, Drift drift) {
    return palette.shape.spread[drift] / (1 - palette.shape.keep[drift]);
}

float smoothRamp(float value, float low, float high) {
    return smoothStep(clamped((value - low) / (high - low), 0.0f, 1.0f));
}

float reliefOf(ref const Palette palette, float hills, float ruggedness) {
    float wild = smoothRamp(fabsf(ruggedness), palette.shape.plainLimit, palette.shape.ruggedThreshold);
    float shown = palette.shape.plainHills + (1 - palette.shape.plainHills) * wild;
    float mountain = palette.shape.mountainHeight * higherOf(0, ruggedness - palette.shape.ruggedThreshold);
    float valley = palette.shape.valleyDepth * higherOf(0, -ruggedness - palette.shape.ruggedThreshold);
    return shown * hills + mountain - valley;
}

float steepestHeight(ref const Palette palette) {
    return higherOf(palette.shape.mountainHeight, palette.shape.valleyDepth);
}

float reliefBound(ref const Palette palette) {
    return palette.boundOf(Drift.broad) + palette.boundOf(Drift.local) + palette.steepestHeight() * (palette.boundOf(Drift.ruggedness) - palette.shape.ruggedThreshold);
}

float reliefSlack(ref const Palette palette) {
    float hills = palette.shape.spread[Drift.broad] + palette.shape.spread[Drift.local];
    return SLACK_SPREADS * ((2 - palette.shape.plainHills) * hills + palette.steepestHeight() * palette.shape.spread[Drift.ruggedness]);
}

float swellOf(ref const Palette palette, float hills, float ruggedness) {
    return hills + palette.shape.swellMountainHeight * higherOf(0, ruggedness - palette.shape.swellRuggedThreshold);
}

float swellBound(ref const Palette palette) {
    return palette.boundOf(Drift.broad) + palette.boundOf(Drift.local) + palette.shape.swellMountainHeight * (palette.boundOf(Drift.ruggedness) - palette.shape.swellRuggedThreshold);
}

float swellSlack(ref const Palette palette) {
    return SLACK_SPREADS * (palette.shape.spread[Drift.broad] + palette.shape.spread[Drift.local] + palette.shape.swellMountainHeight * palette.shape.spread[Drift.ruggedness]);
}

float shieldSlack(ref const Palette palette) {
    return SLACK_SPREADS * palette.shape.spread[Drift.shield];
}

float strataSlack(ref const Palette palette) {
    return SLACK_SPREADS * palette.shape.spread[Drift.strata];
}

float lowestOver(ref const Palette palette, MaybeIndex!ubyte dress, Climate climate, float slack) {
    return palette.lowestBy(dress, climate.relief - slack, climate.strata - palette.strataSlack(), climate.strata + palette.strataSlack());
}

float highestOver(ref const Palette palette, MaybeIndex!ubyte dress, Climate climate, float slack) {
    return palette.highestBy(dress, climate.relief + slack, climate.strata - palette.strataSlack(), climate.strata + palette.strataSlack());
}

struct NodeClimate {
    float broad = 0;
    float local = 0;
    float heat = 0;
    float wetness = 0;
    float strata = 0;
    float ruggedness = 0;
    float shield = 0;
    float calm = 1;

    static NodeClimate fromParents(const(NodeClimate)[] parents, ulong spice, ref const Palette palette) {
        float[DRIFT_COUNT] mean = 0;
        foreach (parent; parents) {
            float[DRIFT_COUNT] held = parent.drifts();
            foreach (drift; 0 .. DRIFT_COUNT) {
                mean[drift] += held[drift] / parents.length;
            }
        }
        foreach (drift; 0 .. DRIFT_COUNT) {
            mean[drift] = palette.stepped(mean[drift], cast(Drift) drift, spice);
        }
        return NodeClimate.ofDrifts(mean);
    }

    float[DRIFT_COUNT] drifts() const {
        float[DRIFT_COUNT] made = [Drift.broad: broad, Drift.local: local, Drift.heat: heat, Drift.wetness: wetness, Drift.strata: strata, Drift.ruggedness: ruggedness, Drift.shield: shield];
        return made;
    }

    static NodeClimate ofDrifts(ref const float[DRIFT_COUNT] drifts) {
        return NodeClimate(drifts[Drift.broad], drifts[Drift.local], drifts[Drift.heat], drifts[Drift.wetness], drifts[Drift.strata], drifts[Drift.ruggedness], drifts[Drift.shield]);
    }

    float uncalmedRelief(ref const Palette palette) const {
        return palette.reliefOf(broad + local, ruggedness);
    }

    Climate climate(ref const Palette palette) const {
        return Climate(calm * uncalmedRelief(palette), heat, wetness, strata, shield, calm * palette.swellOf(broad + local, ruggedness));
    }
}

float driftOf(NodeClimate climate, Drift drift) {
    return climate.drifts()[drift];
}

float stepped(ref const Palette palette, float mean, Drift drift, ulong spice) {
    return palette.shape.keep[drift] * mean + palette.shape.spread[drift] * noiseOf(spice ^ DRIFT_SALTS[drift]);
}

float noiseOf(ulong seed) {
    return SplitMix(seed).roll() * 2 - 1;
}

enum Field : uint {
    relief,
    heat,
    wetness,
    strata,
    shield,
    swell,
}

enum uint CLIMATE_FIELDS = Field.max + 1;

struct Climate {
    float relief = 0;
    float heat = 0;
    float wetness = 0;
    float strata = 0;
    float shield = 0;
    float swell = 0;

    static Climate ofFields(ref const float[CLIMATE_FIELDS] fields) {
        return Climate(fields[Field.relief], fields[Field.heat], fields[Field.wetness], fields[Field.strata], fields[Field.shield], fields[Field.swell]);
    }

    float[CLIMATE_FIELDS] fields() const {
        return [relief, heat, wetness, strata, shield, swell];
    }

    static Climate mean(const(Climate)[] values) {
        Climate sum;
        foreach (value; values) {
            sum = Climate(sum.relief + value.relief / values.length, sum.heat + value.heat / values.length, sum.wetness + value.wetness / values.length, sum.strata + value.strata / values.length, sum.shield + value.shield / values.length, sum.swell + value.swell / values.length);
        }
        return sum;
    }

    float warmth(ref const Palette palette) const {
        return heat - palette.shape.lapseRate * relief;
    }

    Climate shaped(ref const Palette palette, MaybeIndex!ubyte dress) const {
        return Climate(palette.shapedBy(dress, relief, strata), heat, wetness, strata, shield, swell);
    }

    Climate withRelief(float changed) const {
        return Climate(changed, heat, wetness, strata, shield, swell);
    }

    Climate shiftedBy(CoverShift shift, ref const Palette palette) const {
        float reach = palette.shape.coverRoughness;
        return Climate(relief + reach * shift.relief, heat + reach * shift.heat, wetness + reach * shift.wetness, strata, shield, swell);
    }
}

enum uint AROUND = 1 << AXIS_COUNT;
enum float NODE_REACH = 0.7f;
enum float VERTEX_REACH = 1.0f;
enum uint REACH_GRID = 6;
enum uint REACH_POINTS = (REACH_GRID + 1) * (REACH_GRID + 1) * (REACH_GRID + 1);
enum double REACH_BEYOND = 1.0 / CHUNK_DIMENSION;
enum double EVEN_SPREAD_TOLERANCE = 1e-4;

T kernelAt(T)(T apart) {
    if (apart < 1) {
        T left = 1 - apart;
        return left * left * left;
    } else {
        return 0;
    }
}

double coshApart(Vec4!float a, Vec4!float b) {
    return -a.as!double().minkowski(b.as!double());
}

Vec4!float vertexOf(uint corner) {
    return HONEYCOMB.cornerToNode[corner].m.column(3);
}

Vec4!float cubeAt(uint chunk, double x, double y, double z) {
    return (cubeToNode(cast(Corner) chunk) * Vec4!float([cast(float) x, cast(float) y, cast(float) z, 1.0f])).toPoint().v;
}

Vec4!float reachPoint(uint chunk, uint i, uint j, uint k) {
    double step = (1 + REACH_BEYOND) / REACH_GRID;
    return cubeAt(chunk, i * step - REACH_BEYOND, j * step - REACH_BEYOND, k * step - REACH_BEYOND);
}

bool isEvenlySpread() {
    double[AXIS_COUNT][AXIS_COUNT] sums = 0;
    foreach (face; 0 .. FACE_COUNT) {
        Vec3!float toward = HONEYCOMB.directions[face];
        foreach (row; 0 .. AXIS_COUNT) {
            foreach (column; 0 .. AXIS_COUNT) {
                sums[row][column] += cast(double) toward[row] * toward[column];
            }
        }
    }
    bool even = true;
    foreach (row; 0 .. AXIS_COUNT) {
        foreach (column; 0 .. AXIS_COUNT) {
            double expected = 0;
            if (row == column) {
                expected = cast(double) FACE_COUNT / AXIS_COUNT;
            }
            double gap = sums[row][column] - expected;
            even = even && higherOf(gap, -gap) < EVEN_SPREAD_TOLERANCE;
        }
    }
    return even;
}

double reachSlack() {
    double widest = 1;
    foreach (i; 0 .. REACH_GRID) {
        foreach (j; 0 .. REACH_GRID) {
            foreach (k; 0 .. REACH_GRID) {
                widest = higherOf(widest, coshApart(reachPoint(0, i, j, k), reachPoint(0, i + 1, j + 1, k + 1)));
            }
        }
    }
    return acoshAtCompileTime(widest) / 2;
}

struct VertexReach {
    ubyte[CORNER_COUNT] corners;
    uint count;
}

VertexReach[CORNER_COUNT] vertexReaches() {
    VertexReach[CORNER_COUNT] made;
    double reach = coshAtCompileTime(VERTEX_REACH + reachSlack());
    Vec4!float[CORNER_COUNT] vertices;
    foreach (vertex; 0 .. CORNER_COUNT) {
        vertices[vertex] = vertexOf(vertex);
    }
    foreach (chunk; 0 .. CORNER_COUNT) {
        Vec4!float[REACH_POINTS] points;
        uint filled = 0;
        foreach (i; 0 .. REACH_GRID + 1) {
            foreach (j; 0 .. REACH_GRID + 1) {
                foreach (k; 0 .. REACH_GRID + 1) {
                    points[filled] = reachPoint(chunk, i, j, k);
                    filled += 1;
                }
            }
        }
        foreach (vertex; 0 .. CORNER_COUNT) {
            double nearest = double.infinity;
            foreach (ref point; points) {
                nearest = lowerOf(nearest, coshApart(point, vertices[vertex]));
            }
            if (nearest < reach) {
                made[chunk].corners[made[chunk].count] = cast(ubyte) vertex;
                made[chunk].count += 1;
            }
        }
    }
    return made;
}

double leastCoverage() {
    double least = double.infinity;
    foreach (i; 0 .. REACH_GRID + 1) {
        foreach (j; 0 .. REACH_GRID + 1) {
            foreach (k; 0 .. REACH_GRID + 1) {
                Vec4!float point = cubeAt(0, cast(double) i / REACH_GRID, cast(double) j / REACH_GRID, cast(double) k / REACH_GRID);
                double total = kernelAt((point.c[3] - 1) / (NODE_COSH - 1));
                foreach (vertex; 0 .. CORNER_COUNT) {
                    total += kernelAt((coshApart(point, vertexOf(vertex)) - 1) / (VERTEX_COSH - 1));
                }
                least = lowerOf(least, total);
            }
        }
    }
    return least;
}

uint mostReached(ref const VertexReach[CORNER_COUNT] reaches) {
    uint most = 0;
    foreach (ref reach; reaches) {
        most = higherOf(most, reach.count);
    }
    return most;
}

immutable VertexReach[CORNER_COUNT] VERTEX_REACHES = vertexReaches();
enum uint MOST_LEANS = 1 + mostReached(VERTEX_REACHES);
enum uint LEAN_LANES = (MOST_LEANS + 3) / 4 * 4;
enum double NODE_COSH = coshAtCompileTime(NODE_REACH);
enum double VERTEX_COSH = coshAtCompileTime(VERTEX_REACH);
enum float NODE_KERNEL = cast(float)(1 / (NODE_COSH - 1));
enum float VERTEX_KERNEL = cast(float)(1 / (VERTEX_COSH - 1));
enum float NODE_SPAN = cast(float) sqrtAtCompileTime(NODE_COSH * NODE_COSH - 1);
enum float VERTEX_SPAN = cast(float) sqrtAtCompileTime(VERTEX_COSH * VERTEX_COSH - 1);
enum double SINH_FACE = HONEYCOMB.sinhFaceDistance;
enum float NODE_SLOPE = cast(float)(AXIS_COUNT / (FACE_COUNT * 2 * SINH_FACE * sqrtAtCompileTime(1 + SINH_FACE * SINH_FACE)));
enum float VERTEX_SLOPE = cast(float)(1 / (AROUND * SINH_FACE));
enum double EDGE_LENGTH = acoshAtCompileTime(coshApart(vertexOf(0), vertexOf(HONEYCOMB.across[0][0])));
static assert(isEvenlySpread());
static assert(NODE_REACH < FACE_DISTANCE - EDGE_LENGTH / (2 * CHUNK_DIMENSION));
static assert(VERTEX_REACH < EDGE_LENGTH * (1 - 1.0 / (2 * CHUNK_DIMENSION)));
static assert(leastCoverage() > 0);

enum Channel : uint {
    surface,
    coverRelief,
    coverHeat,
    coverWetness,
}

enum uint CHANNELS = Channel.max + 1;
enum uint CHANNEL_BITS = 8;
enum uint CHANNEL_MASK = (1u << CHANNEL_BITS) - 1;
enum float CHANNEL_STEP = 2.0f / CHANNEL_MASK;
static assert(CHANNELS * CHANNEL_BITS == uint.sizeof * 8);

void addLattice(ref float[CHANNELS] sums, float weight, uint seed, float x, float y, float z) {
    float lowX = floorf(x);
    float lowY = floorf(y);
    float lowZ = floorf(z);
    int cellX = cast(int) lowX;
    int cellY = cast(int) lowY;
    int cellZ = cast(int) lowZ;
    float easedX = smoothStep(x - lowX);
    float easedY = smoothStep(y - lowY);
    float easedZ = smoothStep(z - lowZ);
    float[2] alongX = [1 - easedX, easedX];
    float[2] alongY = [1 - easedY, easedY];
    float[2] alongZ = [1 - easedZ, easedZ];
    foreach (corner; 0 .. AROUND) {
        int dx = corner & 1;
        int dy = (corner >> 1) & 1;
        int dz = (corner >> 2) & 1;
        float share = weight * alongX[dx] * alongY[dy] * alongZ[dz];
        uint hash = latticeHash(cellX + dx, cellY + dy, cellZ + dz, seed);
        foreach (channel; 0 .. CHANNELS) {
            sums[channel] += share * (((hash >> (CHANNEL_BITS * channel)) & CHANNEL_MASK) * CHANNEL_STEP - 1);
        }
    }
}

uint seedOf(ulong spice) {
    return cast(uint)(spice ^ (spice >> 32));
}

float sideOf(uint crossed, uint axis) {
    if ((crossed & (1u << axis)) != 0) {
        return -1;
    } else {
        return 1;
    }
}

float stretchedDown(float value, float widest) {
    if (value < 0) {
        return value * widest;
    } else {
        return value;
    }
}

float stretchedUp(float value, float widest) {
    if (value > 0) {
        return value * widest;
    } else {
        return value;
    }
}

struct NodeRing {
    Climate own;
    ulong spice;
    Climate[FACE_COUNT] beside;
    Climate[AROUND][CORNER_COUNT] around;
    ulong[AROUND][CORNER_COUNT] spices;
    uint missing;
}

enum uint EVERY_VERTEX = (1u << CORNER_COUNT) - 1;
static assert(CORNER_COUNT < uint.sizeof * 8);

uint verticesReachedFrom(Corner chunk) {
    uint made = 0;
    foreach (vertex; VERTEX_REACHES[chunk].corners[0 .. VERTEX_REACHES[chunk].count]) {
        made |= 1u << vertex;
    }
    return made;
}

struct RingNode {
    Climate climate;
    ulong spice;
    uint slot;
}

RingNode ensureRingNode(ref GraphView view, uint slot) {
    return RingNode(view.ensureClimate(slot).climate(view.palette), view.idAt(slot).spice(), slot);
}

struct RingWalk {
    RingNode[FACE_COUNT][FACE_COUNT] over;
    ushort[FACE_COUNT] reached;

    void restart() {
        reached = 0;
    }

    RingNode ensureOver(ref GraphView view, uint slot, Face first, Face second) {
        Face low = lowerOf(first, second);
        Face high = higherOf(first, second);
        if ((reached[low] & faceBit(high)) == 0) {
            uint start = slot;
            if (low != high) {
                start = ensureOver(view, slot, low, low).slot;
            }
            over[low][high] = view.ensureRingNode(view.ensureNeighborSlot(start, high));
            reached[low] |= faceBit(high);
        }
        return over[low][high];
    }

    RingNode ensureAround(ref GraphView view, uint slot, Corner corner, uint crossed) {
        Face[AXIS_COUNT] sides = corner.faces;
        if (crossed == AROUND - 1) {
            return view.ensureRingNode(view.ensureNeighborSlot(ensureOver(view, slot, sides[0], sides[1]).slot, sides[2]));
        } else {
            return ensureOver(view, slot, sides[bsf(crossed)], sides[bsr(crossed)]);
        }
    }
}

enum uint KEPT_RINGS = 8;

struct KeptRing {
    NodeRing ring;
    RingWalk walk;
    Maybe!NodeId node;
    uint vertices;
}

ref const(NodeRing) ensureRing(return ref GraphView view, uint slot, uint vertices) {
    view.settleClimateEra();
    Maybe!NodeId node = Maybe!NodeId.of(view.idAt(slot));
    KeptRing* kept = &view.keptRings[node.value.spice() % KEPT_RINGS];
    if (kept.node != node || (vertices & ~kept.vertices) != 0) {
        if (kept.node != node || view.owner !is null) {
            kept.walk.restart();
        }
        if (kept.node != node) {
            kept.node = node;
            kept.vertices = 0;
            kept.ring.own = view.ensureClimate(slot).climate(view.palette);
            kept.ring.spice = node.value.spice();
            foreach (face; 0 .. FACE_COUNT) {
                kept.ring.beside[face] = kept.walk.ensureOver(view, slot, cast(Face) face, cast(Face) face).climate;
            }
        }
        foreach (corner; 0 .. CORNER_COUNT) {
            if ((vertices & ~kept.vertices & (1u << corner)) != 0) {
                kept.ring.around[corner][0] = kept.ring.own;
                kept.ring.spices[corner][0] = kept.ring.spice;
                foreach (crossed; 1 .. AROUND) {
                    RingNode around = kept.walk.ensureAround(view, slot, cast(Corner) corner, crossed);
                    kept.ring.around[corner][crossed] = around.climate;
                    kept.ring.spices[corner][crossed] = around.spice;
                }
            }
        }
        kept.vertices |= vertices;
    }
    return kept.ring;
}

N[AROUND] nodesAround(alias cross, N)(N node, Corner corner) {
    Face[AXIS_COUNT] sides = corner.faces;
    N[AROUND] nodes;
    nodes[0] = node;
    foreach (axis; 0 .. AXIS_COUNT) {
        foreach (crossed; 0 .. 1u << axis) {
            nodes[crossed | (1u << axis)] = cross(nodes[crossed], sides[axis]);
        }
    }
    return nodes;
}

uint[AROUND] ensureNodesAround(ref GraphView view, uint slot, Corner corner) {
    return nodesAround!((uint node, Face side) => view.ensureNeighborSlot(node, side))(slot, corner);
}

enum float REACHED_SLACK = 1e-3f;
enum uint FIELD_LANES = 8;
static assert(FIELD_LANES >= CLIMATE_FIELDS);

struct Slopes {
    float[FIELD_LANES][4] along = 0;

    void set(uint field, Vec4!float slope) {
        foreach (axis; 0 .. 4) {
            along[axis][field] = slope.c[axis];
        }
    }

    Vec4!float at(uint field) const {
        return Vec4!float([along[0][field], along[1][field], along[2][field], along[3][field]]);
    }
}

struct Lean {
    Vec4!float center;
    float[FIELD_LANES] level = 0;
    Slopes slopes;
    Vec4!float[AXIS_COUNT] lattice;
    uint seed;
    float kernel = 0;
    float span = 0;
}

Vec4!float[AXIS_COUNT] latticeOf(Mat4!float toFrame, uint flipped, ref const Palette palette) {
    float scale = 1 / palette.shape.roughnessSpacing;
    Vec4!float[AXIS_COUNT] made;
    foreach (axis; 0 .. AXIS_COUNT) {
        float signed = scale;
        if ((flipped & (1u << axis)) != 0) {
            signed = -scale;
        }
        made[axis] = Vec4!float(toFrame.row(axis)) * signed;
    }
    return made;
}

Lean nodeLean(ref const NodeRing ring, Mat4!float toNode, Mat4!float fromNode, ref const Palette palette) {
    Lean made;
    made.center = fromNode * Vec4!float.origin();
    made.level[0 .. CLIMATE_FIELDS] = ring.own.fields();
    float[AXIS_COUNT][CLIMATE_FIELDS] sums = 0;
    foreach (face; 0 .. FACE_COUNT) {
        float[CLIMATE_FIELDS] beside = ring.beside[face].fields();
        Vec3!float toward = direction(cast(Face) face);
        foreach (field; 0 .. CLIMATE_FIELDS) {
            foreach (axis; 0 .. AXIS_COUNT) {
                sums[field][axis] += (beside[field] - made.level[field]) * toward[axis];
            }
        }
    }
    foreach (field; 0 .. CLIMATE_FIELDS) {
        made.slopes.set(field, fromNode * Vec4!float([NODE_SLOPE * sums[field][0], NODE_SLOPE * sums[field][1], NODE_SLOPE * sums[field][2], 0.0f]));
    }
    made.lattice = latticeOf(toNode, 0, palette);
    made.seed = seedOf(ring.spice);
    made.kernel = NODE_KERNEL;
    made.span = NODE_SPAN;
    return made;
}

Lean vertexLean(ref const NodeRing ring, Corner vertex, Mat4!float toNode, Mat4!float fromNode, ref const Palette palette) {
    Lean made;
    Mat4!float outward = fromNode * vertex.cornerToNode.m;
    Mat4!float inward = vertex.nodeToCorner.m * toNode;
    made.center = outward * Vec4!float.origin();
    float[CLIMATE_FIELDS] sums = 0;
    float[AXIS_COUNT][CLIMATE_FIELDS] tilts = 0;
    uint canonical = 0;
    ulong spices = 0;
    foreach (crossed; 0 .. AROUND) {
        float[CLIMATE_FIELDS] level = ring.around[vertex][crossed].fields();
        foreach (field; 0 .. CLIMATE_FIELDS) {
            sums[field] += level[field];
            foreach (axis; 0 .. AXIS_COUNT) {
                tilts[field][axis] += sideOf(crossed, axis) * level[field];
            }
        }
        if (ring.spices[vertex][crossed] < ring.spices[vertex][canonical]) {
            canonical = crossed;
        }
        spices ^= ring.spices[vertex][crossed];
    }
    foreach (field; 0 .. CLIMATE_FIELDS) {
        made.level[field] = sums[field] / AROUND;
        made.slopes.set(field, outward * Vec4!float([VERTEX_SLOPE * tilts[field][0], VERTEX_SLOPE * tilts[field][1], VERTEX_SLOPE * tilts[field][2], 0.0f]));
    }
    made.lattice = latticeOf(inward, canonical, palette);
    made.seed = seedOf(spices);
    made.kernel = VERTEX_KERNEL;
    made.span = VERTEX_SPAN;
    return made;
}

struct CoverShift {
    float relief = 0;
    float heat = 0;
    float wetness = 0;
}

struct LandWeights {
    Vec4!float point;
    float[LEAN_LANES] weights = 0;
    float total = 0;
}

struct Land {
    Climate climate;
    float roughness = 0;
    CoverShift shift;
}

struct ClimateSpan {
    Climate lowest;
    Climate highest;
}

struct CubeBox {
    Vec3!float low;
    Vec3!float high;
    float least;
    float most;

    static CubeBox of(Vec3!float low, Vec3!float high) {
        return CubeBox(low, high, stretchAt(low), stretchAt(high));
    }
}

float stretchAt(Vec3!float cube) {
    float scale = cubeScale();
    float x = cube.x * scale;
    float y = cube.y * scale;
    float z = cube.z * scale;
    return 1 / sqrtf(1 - (x * x + y * y + z * z));
}

struct CubeClimate {
    Lean[MOST_LEANS] leans;
    float[LEAN_LANES][4] centers = 0;
    float[LEAN_LANES] kernels = -1;
    uint count;
    Climate[AROUND] corners;
    Climate lowest;
    Climate highest;
    Readiness bounded;

    static CubeClimate of(ref const NodeRing ring, Corner chunk, ref const Palette palette) {
        CubeClimate made = leaning(ring, chunk, palette);
        made.bound(palette);
        return made;
    }

    void bound(ref const Palette palette) {
        foreach (index; 0 .. AROUND) {
            corners[index] = at(Vec3!float(index & 1, (index >> 1) & 1, (index >> 2) & 1));
        }
        ClimateSpan span = spanOf(leans[0 .. count], Bounding.chunk, palette);
        lowest = span.lowest;
        highest = span.highest;
        bounded = Readiness.ready;
    }

    static CubeClimate leaning(ref const NodeRing ring, Corner chunk, ref const Palette palette) {
        CubeClimate made;
        Mat4!float toNode = chunk.cornerToNode.m;
        Mat4!float fromNode = chunk.nodeToCorner.m;
        made.leans[0] = nodeLean(ring, toNode, fromNode, palette);
        made.count = 1;
        const(VertexReach)* reached = &VERTEX_REACHES[chunk];
        foreach (vertex; reached.corners[0 .. reached.count]) {
            made.leans[made.count] = vertexLean(ring, cast(Corner) vertex, toNode, fromNode, palette);
            made.count += 1;
        }
        foreach (index, ref lean; made.leans[0 .. made.count]) {
            foreach (axis; 0 .. 4) {
                made.centers[axis][index] = lean.center.c[axis];
            }
            made.kernels[index] = lean.kernel;
        }
        return made;
    }

    LandWeights weightsAt(Vec3!float cube) const {
        float scale = cubeScale();
        float x = cube.x * scale;
        float y = cube.y * scale;
        float z = cube.z * scale;
        float inverse = 1 / sqrtf(1 - (x * x + y * y + z * z));
        LandWeights made;
        made.point = Vec4!float([x * inverse, y * inverse, z * inverse, inverse]);
        float[LEAN_LANES] weights = void;
        foreach (lane; 0 .. LEAN_LANES) {
            float near = made.point.c[0] * centers[0][lane] + made.point.c[1] * centers[1][lane] + made.point.c[2] * centers[2][lane] - made.point.c[3] * centers[3][lane];
            float left = higherOf(1 - (-near - 1) * kernels[lane], 0.0f);
            weights[lane] = left * left * left;
        }
        made.weights = weights;
        foreach (weight; weights[0 .. count]) {
            made.total += weight;
        }
        return made;
    }

    Climate climateOf(ref const LandWeights weights) const {
        float[FIELD_LANES] sums = 0;
        Vec4!float point = weights.point;
        foreach (index, ref lean; leans[0 .. count]) {
            float weight = weights.weights[index];
            if (weight > 0) {
                const(float[FIELD_LANES])[] along = lean.slopes.along[];
                foreach (lane; 0 .. FIELD_LANES) {
                    sums[lane] += weight * (lean.level[lane] + (along[0][lane] * point.c[0] + along[1][lane] * point.c[1] + along[2][lane] * point.c[2] - along[3][lane] * point.c[3]));
                }
            }
        }
        float[CLIMATE_FIELDS] fields = void;
        foreach (field; 0 .. CLIMATE_FIELDS) {
            fields[field] = sums[field] / weights.total;
        }
        return Climate.ofFields(fields);
    }

    float[CHANNELS] channelsOf(ref const LandWeights weights) const {
        float[CHANNELS] sums = 0;
        foreach (index, ref lean; leans[0 .. count]) {
            float weight = weights.weights[index];
            if (weight > 0) {
                addLattice(sums, weight, lean.seed, lean.lattice[0].dot(weights.point), lean.lattice[1].dot(weights.point), lean.lattice[2].dot(weights.point));
            }
        }
        foreach (ref sum; sums) {
            sum /= weights.total;
        }
        return sums;
    }

    Climate at(Vec3!float cube) const {
        LandWeights weights = weightsAt(cube);
        return climateOf(weights);
    }

    Land landAt(Vec3!float cube) const {
        LandWeights weights = weightsAt(cube);
        float[CHANNELS] channels = channelsOf(weights);
        return Land(climateOf(weights), channels[Channel.surface], CoverShift(channels[Channel.coverRelief], channels[Channel.coverHeat], channels[Channel.coverWetness]));
    }

    Climate roughAt(Vec3!float cube, ref const Palette palette) const {
        Land land = landAt(cube);
        return land.climate.withRelief(land.climate.relief + palette.shape.groundRoughness * land.roughness);
    }

    Climate mean() const {
        return Climate.mean(corners[]);
    }

    ClimateSpan span() const {
        return ClimateSpan(lowest, highest);
    }

    ClimateSpan spanWithin(ref const CubeBox box, ref const Palette palette) const {
        float scale = cubeScale();
        float[AXIS_COUNT] near = [box.low.x * scale, box.low.y * scale, box.low.z * scale];
        float[AXIS_COUNT] far = [box.high.x * scale, box.high.y * scale, box.high.z * scale];
        float[FIELD_LANES] least = float.infinity;
        float[FIELD_LANES] most = -float.infinity;
        foreach (ref lean; leans[0 .. count]) {
            if (isReachedWithin(lean, near, far, box.least)) {
                float[FIELD_LANES] low = void;
                float[FIELD_LANES] high = void;
                foreach (lane; 0 .. FIELD_LANES) {
                    low[lane] = -lean.slopes.along[AXIS_COUNT][lane];
                    high[lane] = low[lane];
                }
                foreach (axis; 0 .. AXIS_COUNT) {
                    foreach (lane; 0 .. FIELD_LANES) {
                        float nearRise = lean.slopes.along[axis][lane] * near[axis];
                        float farRise = lean.slopes.along[axis][lane] * far[axis];
                        low[lane] += lowerOf(nearRise, farRise);
                        high[lane] += higherOf(nearRise, farRise);
                    }
                }
                foreach (lane; 0 .. FIELD_LANES) {
                    least[lane] = lowerOf(least[lane], lean.level[lane] + lowerOf(low[lane] * box.least, low[lane] * box.most));
                    most[lane] = higherOf(most[lane], lean.level[lane] + higherOf(high[lane] * box.least, high[lane] * box.most));
                }
            }
        }
        least[Field.relief] -= palette.shape.groundRoughness;
        most[Field.relief] += palette.shape.groundRoughness;
        return ClimateSpan(Climate.ofFields(least[0 .. CLIMATE_FIELDS]), Climate.ofFields(most[0 .. CLIMATE_FIELDS]));
    }
}

bool isReachedWithin(ref const Lean lean, ref const float[AXIS_COUNT] near, ref const float[AXIS_COUNT] far, float leastStretch) {
    float closest = lean.center.c[AXIS_COUNT];
    foreach (axis; 0 .. AXIS_COUNT) {
        closest -= higherOf(lean.center.c[axis] * near[axis], lean.center.c[axis] * far[axis]);
    }
    return !((closest * leastStretch - 1) * lean.kernel > 1 + REACHED_SLACK);
}

enum uint MOST_KEPT_CLIMATES = 1024;

CubeClimate* ensureLeaning(ref GraphView view, uint slot, Corner chunk) {
    view.settleClimateEra();
    CornerKey key = CornerKey(view.idAt(slot), chunk);
    const(uint)* kept = view.keptClimateOf.find(key);
    if (kept !is null) {
        return &view.keptClimates.ptr[*kept];
    } else {
        CubeClimate made = CubeClimate.leaning(view.ensureRing(slot, verticesReachedFrom(chunk)), chunk, view.palette);
        if (view.keptClimates.length >= MOST_KEPT_CLIMATES) {
            view.keptClimateOf.clear();
            view.keptClimates.clear();
        }
        uint index = cast(uint) view.keptClimates.length;
        view.keptClimateOf.insert(key, index);
        view.keptClimates.append(made);
        return &view.keptClimates.ptr[index];
    }
}

ref const(CubeClimate) ensureCubeClimate(return ref GraphView view, uint slot, Corner chunk) {
    CubeClimate* kept = view.ensureLeaning(slot, chunk);
    if (kept.bounded == Readiness.pending) {
        kept.bound(view.palette);
    }
    return *kept;
}

enum Bounding : ubyte {
    reach,
    chunk,
}

ClimateSpan spanOf(const(Lean)[] leans, Bounding bounding, ref const Palette palette) {
    float scale = cubeScale();
    float widest = 1 / sqrtf(1 - AXIS_COUNT * scale * scale);
    float[CLIMATE_FIELDS] low = float.infinity;
    float[CLIMATE_FIELDS] high = -float.infinity;
    foreach (ref lean; leans) {
        foreach (field; 0 .. CLIMATE_FIELDS) {
            Vec4!float slope = lean.slopes.at(field);
            float reach = sqrtf(higherOf(slope.minkowski(slope), 0.0f)) * lean.span;
            float least = -reach;
            float most = reach;
            if (bounding == Bounding.chunk) {
                float lowest = float.infinity;
                float highest = -float.infinity;
                foreach (corner; 0 .. AROUND) {
                    float rise = scale * (slope.c[0] * (corner & 1) + slope.c[1] * ((corner >> 1) & 1) + slope.c[2] * ((corner >> 2) & 1)) - slope.c[3];
                    lowest = lowerOf(lowest, rise);
                    highest = higherOf(highest, rise);
                }
                least = higherOf(least, stretchedDown(lowest, widest));
                most = lowerOf(most, stretchedUp(highest, widest));
            }
            low[field] = lowerOf(low[field], lean.level[field] + least);
            high[field] = higherOf(high[field], lean.level[field] + most);
        }
    }
    low[Field.relief] -= palette.shape.groundRoughness;
    high[Field.relief] += palette.shape.groundRoughness;
    return ClimateSpan(Climate.ofFields(low), Climate.ofFields(high));
}

ClimateSpan nodeSpanOf(ref const NodeRing ring, ref const Palette palette) {
    Mat4!float same = Mat4!float.identity();
    Lean[1 + CORNER_COUNT] leans;
    leans[0] = nodeLean(ring, same, same, palette);
    foreach (vertex; 0 .. CORNER_COUNT) {
        leans[1 + vertex] = vertexLean(ring, cast(Corner) vertex, same, same, palette);
    }
    return spanOf(leans[], Bounding.reach, palette);
}

struct CoverRoll {
    ulong seed;
}

Climate roughenedBy(Climate climate, CoverRoll roll, ref const Palette palette) {
    SplitMix draws = SplitMix(roll.seed);
    float relief = 2 * draws.roll() - 1;
    float heat = 2 * draws.roll() - 1;
    float wetness = 2 * draws.roll() - 1;
    return climate.shiftedBy(CoverShift(relief, heat, wetness), palette);
}

Material coverOf(ref const Palette palette, Climate climate) {
    return palette.cover.slice().laidBy(climate.warmth(palette), climate.wetness, climate.relief);
}

bool isCoverDepth(ref const Palette palette, float depth, float riser) {
    return depth < higherOf(palette.shape.coverDepth, lowerOf(riser, palette.shape.soilDepth));
}

Material groundAt(ref const Palette palette, float depth, float riser, float altitude, Climate climate, CoverShift shift) {
    if (palette.isCoverDepth(depth, riser)) {
        return palette.coverOf(climate.withRelief(altitude).shiftedBy(shift, palette));
    } else if (depth < palette.shape.soilDepth) {
        return palette.soilOf(climate);
    } else {
        return palette.rockAt(climate.relief - altitude, climate);
    }
}

Material soilOf(ref const Palette palette, Climate climate) {
    return palette.soil.slice().laidBy(climate.warmth(palette), climate.wetness, climate.relief);
}

Material rockAt(ref const Palette palette, float depth, Climate climate) {
    return palette.rocks[palette.rockBand(depth + climate.strata)][palette.wetnessClass(climate.wetness)][palette.warmthClass(climate.warmth(palette))];
}

Material subsoilAt(ref const Palette palette, float depth, Climate climate) {
    if (depth < palette.shape.soilDepth) {
        return palette.soilOf(climate);
    } else {
        return palette.rockAt(depth, climate);
    }
}

Material dressedAt(ref const Palette palette, ref const GroundDress dress, float depth, float riser, float altitude, Climate climate, CoverShift shift) {
    if (palette.isCoverDepth(depth, riser)) {
        Climate rough = climate.withRelief(altitude).shiftedBy(shift, palette);
        return dress.coverAt(rough.warmth(palette), rough.wetness, rough.relief);
    } else if (depth < palette.shape.soilDepth) {
        return dress.soil;
    } else {
        return palette.rockAt(climate.relief - altitude, climate);
    }
}

Material dressedOpenAt(ref const GroundDress dress, float altitude) {
    if (altitude >= dress.seaLevel) {
        return Material.none;
    } else {
        return dress.sea;
    }
}

Material underAt(ref const Palette palette, float depth, Climate climate) {
    if (depth < palette.shape.soilDepth) {
        return palette.flatFill;
    } else {
        return palette.rockAt(depth, climate);
    }
}

Material openAt(ref const Palette palette, float altitude, Climate climate) {
    if (altitude >= palette.shape.waterLevel) {
        return Material.none;
    } else {
        return palette.fluids.slice().laidBy(climate.warmth(palette), climate.wetness, climate.relief);
    }
}

uint rockBand(ref const Palette palette, float depth) {
    uint band = 0;
    while (band < palette.shape.rockBandDepths.length && depth >= palette.shape.rockBandDepths[band]) {
        band += 1;
    }
    return band;
}

uint wetnessClass(ref const Palette palette, float wetness) {
    uint index = 0;
    while (index < palette.shape.wetnessClassLimits.length && wetness >= palette.shape.wetnessClassLimits[index]) {
        index += 1;
    }
    return index;
}

uint warmthClass(ref const Palette palette, float warmth) {
    if (warmth >= palette.shape.warmthClassLimit) {
        return 1;
    } else {
        return 0;
    }
}

Maybe!Material uniformRock(ref const Palette palette, float shallowest, float deepest, Climate lowest, Climate highest) {
    float coldest = lowest.heat - palette.shape.lapseRate * highest.relief;
    float warmest = highest.heat - palette.shape.lapseRate * lowest.relief;
    if (shallowest >= palette.shape.soilDepth && palette.rockBand(shallowest + lowest.strata) == palette.rockBand(deepest + highest.strata) && palette.wetnessClass(lowest.wetness) == palette.wetnessClass(highest.wetness) && palette.warmthClass(coldest) == palette.warmthClass(warmest)) {
        return Maybe!Material.of(palette.rocks[palette.rockBand(shallowest + lowest.strata)][palette.wetnessClass(lowest.wetness)][palette.warmthClass(coldest)]);
    } else {
        return Maybe!Material.init;
    }
}
