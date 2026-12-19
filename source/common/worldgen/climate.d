module common.worldgen.climate;

import core.stdc.math : cos, exp, fabs, fabsf, floorf, log, pow, sqrt, sqrtf;
import plugins.api.api : MOST_MATERIALS;
import base.numbers : PI;
import common.graph : ParentList;
import base.hashmap : HashMap;
import base.array : Array;
import common.view : SlotKey;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : acoshAtCompileTime, clamped, higherOf, lowerOf, sqrtAtCompileTime;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import common.settings : CHUNK_DIMENSION;
import common.view : GraphView;
import common.worldgen.horospheres : CornerKey;
import common.worldgen.palette : DRIFT_COUNT, Drift, GroundDress, highestBy, laidBy, lowestBy, palette, shapedBy;
import common.worldgen.shell : latticeHash;
import geometry.cube : AXIS_COUNT;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT, FACE_DISTANCE, Face, HONEYCOMB, cornerToNode, cubeScale, cubeToNode, direction, faces, nodeToCorner;
import geometry.lorentz : Mat4, Vec4;
import plugins.api.api : Material;

enum float UNDERSIDE_SWING = 0.5f;
enum float SLACK_SPREADS = 4;

immutable ulong[DRIFT_COUNT] DRIFT_SALTS = [0x51ED2701, 0x7A3D9C11, 0x2B992DD3, 0x6C8E9CF5, 0x3C6EF372, 0x1F83D9AB, 0x5D1E7A3B];

float boundOf(Drift drift) {
    return palette.shape.spread[drift] / (1 - palette.shape.keep[drift]);
}

float smoothRamp(float value, float low, float high) {
    float share = clamped((value - low) / (high - low), 0.0f, 1.0f);
    return share * share * (3 - 2 * share);
}

float reliefOf(float hills, float ruggedness) {
    float wild = smoothRamp(fabsf(ruggedness), palette.shape.plainLimit, palette.shape.ruggedThreshold);
    float shown = palette.shape.plainHills + (1 - palette.shape.plainHills) * wild;
    float mountain = palette.shape.mountainHeight * higherOf(0, ruggedness - palette.shape.ruggedThreshold);
    float valley = palette.shape.valleyDepth * higherOf(0, -ruggedness - palette.shape.ruggedThreshold);
    return shown * hills + mountain - valley;
}

float steepestHeight() {
    return higherOf(palette.shape.mountainHeight, palette.shape.valleyDepth);
}

float reliefBound() {
    return boundOf(Drift.broad) + boundOf(Drift.local) + steepestHeight() * (boundOf(Drift.ruggedness) - palette.shape.ruggedThreshold);
}

float reliefSlack() {
    float hills = palette.shape.spread[Drift.broad] + palette.shape.spread[Drift.local];
    return SLACK_SPREADS * ((2 - palette.shape.plainHills) * hills + steepestHeight() * palette.shape.spread[Drift.ruggedness]);
}

float swellOf(float hills, float ruggedness) {
    return hills + palette.shape.swellMountainHeight * higherOf(0, ruggedness - palette.shape.swellRuggedThreshold);
}

float swellBound() {
    return boundOf(Drift.broad) + boundOf(Drift.local) + palette.shape.swellMountainHeight * (boundOf(Drift.ruggedness) - palette.shape.swellRuggedThreshold);
}

float swellSlack() {
    return SLACK_SPREADS * (palette.shape.spread[Drift.broad] + palette.shape.spread[Drift.local] + palette.shape.swellMountainHeight * palette.shape.spread[Drift.ruggedness]);
}

float shieldSlack() {
    return SLACK_SPREADS * palette.shape.spread[Drift.shield];
}

float strataSlack() {
    return SLACK_SPREADS * palette.shape.spread[Drift.strata];
}

float lowestOver(MaybeIndex!ubyte dress, Climate climate, float slack) {
    return lowestBy(dress, climate.relief - slack, climate.strata - strataSlack(), climate.strata + strataSlack());
}

float highestOver(MaybeIndex!ubyte dress, Climate climate, float slack) {
    return highestBy(dress, climate.relief + slack, climate.strata - strataSlack(), climate.strata + strataSlack());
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

    static NodeClimate fromParents(const(NodeClimate)[] parents, ulong spice) {
        NodeClimate mean;
        foreach (parent; parents) {
            mean.broad += parent.broad / parents.length;
            mean.local += parent.local / parents.length;
            mean.heat += parent.heat / parents.length;
            mean.wetness += parent.wetness / parents.length;
            mean.strata += parent.strata / parents.length;
            mean.ruggedness += parent.ruggedness / parents.length;
            mean.shield += parent.shield / parents.length;
        }
        return NodeClimate(stepped(mean.broad, Drift.broad, spice), stepped(mean.local, Drift.local, spice), stepped(mean.heat, Drift.heat, spice), stepped(mean.wetness, Drift.wetness, spice), stepped(mean.strata, Drift.strata, spice), stepped(mean.ruggedness, Drift.ruggedness, spice), stepped(mean.shield, Drift.shield, spice));
    }

    float uncalmedRelief() const {
        return reliefOf(broad + local, ruggedness);
    }

    Climate climate() const {
        return Climate(calm * uncalmedRelief(), heat, wetness, strata, shield, calm * swellOf(broad + local, ruggedness));
    }
}

float driftOf(NodeClimate climate, Drift drift) {
    final switch (drift) {
        case Drift.broad:
            return climate.broad;
        case Drift.local:
            return climate.local;
        case Drift.heat:
            return climate.heat;
        case Drift.wetness:
            return climate.wetness;
        case Drift.strata:
            return climate.strata;
        case Drift.ruggedness:
            return climate.ruggedness;
        case Drift.shield:
            return climate.shield;
    }
}

NodeClimate coarseClimate(ref GraphView view, uint slot, uint generations) {
    ParentList parents = view.parents(slot);
    if (generations == 0 || parents.count == 0) {
        return view.ensureState(slot).climate;
    } else {
        NodeClimate mean;
        foreach (link; parents.links[0 .. parents.count]) {
            NodeClimate parent = coarseClimate(view, link.slot, generations - 1);
            mean.broad += parent.broad / parents.count;
            mean.local += parent.local / parents.count;
            mean.heat += parent.heat / parents.count;
            mean.wetness += parent.wetness / parents.count;
            mean.strata += parent.strata / parents.count;
            mean.ruggedness += parent.ruggedness / parents.count;
            mean.shield += parent.shield / parents.count;
        }
        return NodeClimate(palette.shape.keep[Drift.broad] * mean.broad, palette.shape.keep[Drift.local] * mean.local, palette.shape.keep[Drift.heat] * mean.heat, palette.shape.keep[Drift.wetness] * mean.wetness, palette.shape.keep[Drift.strata] * mean.strata, palette.shape.keep[Drift.ruggedness] * mean.ruggedness, palette.shape.keep[Drift.shield] * mean.shield);
    }
}

double skippedInnovations(ref GraphView view, uint slot, uint generations, Drift drift) {
    ParentList parents = view.parents(slot);
    if (generations == 0 || parents.count == 0) {
        return 0;
    } else {
        double mean = 0;
        foreach (link; parents.links[0 .. parents.count]) {
            mean += skippedInnovations(view, link.slot, generations - 1, drift) / parents.count;
        }
        return palette.shape.spread[drift] * noiseOf(view.idAt(slot).spice() ^ DRIFT_SALTS[drift]) + palette.shape.keep[drift] * mean;
    }
}

void addWeight(ref HashMap!(SlotKey, double) weights, uint slot, double weight) {
    double* held = weights.find(SlotKey(slot));
    if (held is null) {
        weights.insert(SlotKey(slot), weight);
    } else {
        *held += weight;
    }
}

void addInnovationWeights(ref GraphView view, uint slot, uint generations, double weight, Drift drift, ref HashMap!(SlotKey, double) weights) {
    HashMap!(SlotKey, double) frontier;
    HashMap!(SlotKey, double) next;
    frontier.insert(SlotKey(slot), weight);
    foreach (generation; 0 .. generations) {
        next.clear();
        foreach (key, carried; frontier) {
            ParentList parents = view.parents(key.slot);
            if (parents.count > 0) {
                addWeight(weights, key.slot, carried * palette.shape.spread[drift]);
                foreach (link; parents.links[0 .. parents.count]) {
                    addWeight(next, link.slot, carried * palette.shape.keep[drift] / parents.count);
                }
            }
        }
        HashMap!(SlotKey, double) swapped = frontier;
        frontier = next;
        next = swapped;
    }
    frontier.release();
    next.release();
}

double innovationVariance(ref GraphView view, uint slot, uint generations, Drift drift) {
    HashMap!(SlotKey, double) weights;
    view.addInnovationWeights(slot, generations, 1, drift, weights);
    double variance = 0;
    foreach (key, weight; weights) {
        variance += weight * weight / 3;
    }
    weights.release();
    return variance;
}

enum double LYAPUNOV_CONSTANT = 0.5600;
enum double UNIFORM_THIRD_MOMENT = 0.25;
enum double UNIFORM_SECOND_MOMENT = 1.0 / 3;

double gaussianDistance(ref GraphView view, uint slot, uint generations, Drift drift) {
    HashMap!(SlotKey, double) weights;
    view.addInnovationWeights(slot, generations, 1, drift, weights);
    double third = 0;
    double second = 0;
    foreach (key, weight; weights) {
        double size = fabs(weight);
        third += size * size * size * UNIFORM_THIRD_MOMENT;
        second += weight * weight * UNIFORM_SECOND_MOMENT;
    }
    weights.release();
    return LYAPUNOV_CONSTANT * third / (second * sqrt(second));
}

enum uint RELIEF_QUADRATURE = 240;
enum double QUADRATURE_SIGMAS = 6;
static assert(RELIEF_QUADRATURE % 2 == 0);

struct ReliefMoments {
    double mean = 0;
    double square = 0;
}

ReliefMoments reliefMoments(double hillsMean, double hillsVariance, double ruggedMean, double ruggedVariance) {
    double hillsSquare = hillsMean * hillsMean + hillsVariance;
    double shown = 0;
    double shownSquare = 0;
    double shownStanding = 0;
    double standing = 0;
    double standingSquare = 0;
    if (ruggedVariance <= 0) {
        double s = reliefOf(1, ruggedMean) - reliefOf(0, ruggedMean);
        double m = reliefOf(0, ruggedMean);
        shown = s;
        shownSquare = s * s;
        shownStanding = s * m;
        standing = m;
        standingSquare = m * m;
    } else {
        double deviation = sqrt(ruggedVariance);
        double step = 2 * QUADRATURE_SIGMAS / RELIEF_QUADRATURE;
        double total = 0;
        foreach (index; 0 .. RELIEF_QUADRATURE + 1) {
            double z = -QUADRATURE_SIGMAS + index * step;
            double simpson = 2;
            if (index == 0 || index == RELIEF_QUADRATURE) {
                simpson = 1;
            } else if (index % 2 == 1) {
                simpson = 4;
            }
            double weight = simpson * exp(-z * z / 2);
            double r = ruggedMean + deviation * z;
            double s = reliefOf(1, cast(float) r) - reliefOf(0, cast(float) r);
            double m = reliefOf(0, cast(float) r);
            total += weight;
            shown += weight * s;
            shownSquare += weight * s * s;
            shownStanding += weight * s * m;
            standing += weight * m;
            standingSquare += weight * m * m;
        }
        shown /= total;
        shownSquare /= total;
        shownStanding /= total;
        standing /= total;
        standingSquare /= total;
    }
    return ReliefMoments(shown * hillsMean + standing, shownSquare * hillsSquare + 2 * shownStanding * hillsMean + standingSquare);
}

Material surfaceOf(Climate climate, CoverRoll roll) {
    Material open = openAt(climate.relief, climate);
    if (open != Material.none) {
        return open;
    } else {
        return coverOf(climate.roughenedBy(roll));
    }
}

enum uint SURFACE_DRAWS = 1024;
enum ulong SURFACE_SALT = 0x5355_5246_4143_45;

struct ClimateSpread {
    NodeClimate mean;
    double[DRIFT_COUNT] variances = 0;
}

ClimateSpread climateSpread(ref GraphView view, uint slot, uint generations) {
    ClimateSpread made;
    made.mean = view.coarseClimate(slot, generations);
    made.mean.calm = view.ensureState(slot).climate.calm;
    foreach (index; 0 .. DRIFT_COUNT) {
        made.variances[index] = view.innovationVariance(slot, generations, cast(Drift) index);
    }
    return made;
}

double normalDraw(ref SplitMix draws) {
    double first = 1 - draws.roll();
    double second = draws.roll();
    return sqrt(-2 * log(first)) * cos(2 * PI * second);
}

Climate drawnClimate(ClimateSpread spread, ref SplitMix draws) {
    NodeClimate drawn = spread.mean;
    drawn.broad += sqrt(spread.variances[Drift.broad]) * normalDraw(draws);
    drawn.local += sqrt(spread.variances[Drift.local]) * normalDraw(draws);
    drawn.heat += sqrt(spread.variances[Drift.heat]) * normalDraw(draws);
    drawn.wetness += sqrt(spread.variances[Drift.wetness]) * normalDraw(draws);
    drawn.strata += sqrt(spread.variances[Drift.strata]) * normalDraw(draws);
    drawn.ruggedness += sqrt(spread.variances[Drift.ruggedness]) * normalDraw(draws);
    drawn.shield += sqrt(spread.variances[Drift.shield]) * normalDraw(draws);
    return drawn.climate();
}

void addSurfaceShares(ClimateSpread spread, ulong seed, double weight, ref double[MOST_MATERIALS] shares) {
    SplitMix draws = SplitMix(seed ^ SURFACE_SALT);
    foreach (draw; 0 .. SURFACE_DRAWS) {
        Climate drawn = drawnClimate(spread, draws);
        shares[surfaceOf(drawn, CoverRoll(draws.next())).id] += weight / SURFACE_DRAWS;
    }
}

enum uint DENSITY_CELLS = 16384;

Array!double uniformSumDensity(ref const HashMap!(SlotKey, double) weights, out double span) {
    span = 0;
    foreach (key, weight; weights) {
        span += fabs(weight);
    }
    Array!double density;
    density.resize(DENSITY_CELLS + 1);
    density.slice()[] = 0;
    density.ptr[DENSITY_CELLS / 2] = 1;
    Array!double sums;
    sums.resize(DENSITY_CELLS + 2);
    double step = 2 * span / DENSITY_CELLS;
    foreach (key, weight; weights) {
        int half = cast(int)(fabs(weight) / step + 0.5);
        if (half > 0) {
            sums.ptr[0] = 0;
            foreach (index; 0 .. DENSITY_CELLS + 1) {
                sums.ptr[index + 1] = sums.ptr[index] + density.ptr[index];
            }
            foreach (index; 0 .. DENSITY_CELLS + 1) {
                int low = higherOf(cast(int) index - half, 0);
                int high = lowerOf(cast(int) index + half, cast(int) DENSITY_CELLS);
                density.ptr[index] = (sums.ptr[high + 1] - sums.ptr[low]) / (2 * half + 1);
            }
        }
    }
    sums.release();
    return density;
}

ReliefMoments reliefMomentsExact(double hillsMean, double hillsVariance, double ruggedMean, ref const HashMap!(SlotKey, double) ruggedWeights) {
    double span;
    Array!double density = uniformSumDensity(ruggedWeights, span);
    double hillsSquare = hillsMean * hillsMean + hillsVariance;
    double total = 0;
    double shown = 0;
    double shownSquare = 0;
    double shownStanding = 0;
    double standing = 0;
    double standingSquare = 0;
    foreach (index; 0 .. DENSITY_CELLS + 1) {
        double weight = density.ptr[index];
        double r = ruggedMean - span + 2 * span * index / DENSITY_CELLS;
        double s = reliefOf(1, cast(float) r) - reliefOf(0, cast(float) r);
        double m = reliefOf(0, cast(float) r);
        total += weight;
        shown += weight * s;
        shownSquare += weight * s * s;
        shownStanding += weight * s * m;
        standing += weight * m;
        standingSquare += weight * m * m;
    }
    density.release();
    shown /= total;
    shownSquare /= total;
    shownStanding /= total;
    standing /= total;
    standingSquare /= total;
    return ReliefMoments(shown * hillsMean + standing, shownSquare * hillsSquare + 2 * shownStanding * hillsMean + standingSquare);
}

double residualBound(Drift drift, uint generations) {
    double keep = palette.shape.keep[drift];
    double spread = palette.shape.spread[drift];
    return spread * spread / 3 * (1 - pow(keep * keep, generations)) / (1 - keep * keep);
}

float stepped(float mean, Drift drift, ulong spice) {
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

    float warmth() const {
        return heat - palette.shape.lapseRate * relief;
    }

    Climate shaped(MaybeIndex!ubyte dress) const {
        return Climate(shapedBy(dress, relief, strata), heat, wetness, strata, shield, swell);
    }

    Climate withRelief(float changed) const {
        return Climate(changed, heat, wetness, strata, shield, swell);
    }

    Climate shiftedBy(CoverShift shift) const {
        float reach = palette.shape.coverRoughness;
        return Climate(relief + reach * shift.relief, heat + reach * shift.heat, wetness + reach * shift.wetness, strata, shield, swell);
    }
}

enum uint AROUND = 1 << AXIS_COUNT;
enum float NODE_REACH = 0.7f;
enum float VERTEX_REACH = 1.0f;
enum uint COSH_TERMS = 24;
enum uint REACH_GRID = 6;
enum uint REACH_POINTS = (REACH_GRID + 1) * (REACH_GRID + 1) * (REACH_GRID + 1);
enum double REACH_BEYOND = 1.0 / CHUNK_DIMENSION;
enum double EVEN_SPREAD_TOLERANCE = 1e-4;

double coshAtCompileTime(double x) {
    double square = x * x;
    double term = 1;
    double sum = 0;
    foreach (k; 0 .. COSH_TERMS) {
        sum += term;
        term = term * square / ((2 * k + 1) * (2 * k + 2));
    }
    return sum;
}

T kernelAt(T)(T apart) {
    if (apart < 1) {
        T left = 1 - apart;
        return left * left * left;
    } else {
        return 0;
    }
}

double coshApart(Vec4!float a, Vec4!float b) {
    return -(cast(double) a.c[0] * b.c[0] + cast(double) a.c[1] * b.c[1] + cast(double) a.c[2] * b.c[2] - cast(double) a.c[3] * b.c[3]);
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

float eased(float t) {
    return t * t * (3 - 2 * t);
}

void addLattice(ref float[CHANNELS] sums, float weight, uint seed, float x, float y, float z) {
    float lowX = floorf(x);
    float lowY = floorf(y);
    float lowZ = floorf(z);
    int cellX = cast(int) lowX;
    int cellY = cast(int) lowY;
    int cellZ = cast(int) lowZ;
    float easedX = eased(x - lowX);
    float easedY = eased(y - lowY);
    float easedZ = eased(z - lowZ);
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

float along(Vec4!float row, Vec4!float point) {
    return row.c[0] * point.c[0] + row.c[1] * point.c[1] + row.c[2] * point.c[2] + row.c[3] * point.c[3];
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

NodeRing ensureRing(ref GraphView view, uint slot, uint vertices) {
    NodeRing ring;
    ring.own = view.ensureState(slot).climate.climate();
    ring.spice = view.idAt(slot).spice();
    uint[FACE_COUNT] beside;
    foreach (face; 0 .. FACE_COUNT) {
        beside[face] = view.ensureNeighborSlot(slot, cast(Face) face);
        ring.beside[face] = view.ensureState(beside[face]).climate.climate();
    }
    MaybeIndex!uint[FACE_COUNT][FACE_COUNT] edges;
    foreach (corner; 0 .. CORNER_COUNT) {
        if ((vertices & (1u << corner)) != 0) {
            Face[3] sides = (cast(Corner) corner).faces;
            foreach (crossed; 0 .. AROUND) {
                uint node = view.crossedFrom(slot, beside, edges, sides, crossed);
                ring.around[corner][crossed] = view.ensureState(node).climate.climate();
                ring.spices[corner][crossed] = view.idAt(node).spice();
            }
        }
    }
    return ring;
}

uint crossedFrom(ref GraphView view, uint slot, ref const uint[FACE_COUNT] beside, ref MaybeIndex!uint[FACE_COUNT][FACE_COUNT] edges, Face[3] sides, uint crossed) {
    Face[AXIS_COUNT] crossings;
    uint count = 0;
    foreach (axis; 0 .. AXIS_COUNT) {
        if ((crossed & (1u << axis)) != 0) {
            crossings[count] = sides[axis];
            count += 1;
        }
    }
    if (count == 0) {
        return slot;
    } else if (count == 1) {
        return beside[crossings[0]];
    } else {
        if (!edges[crossings[0]][crossings[1]].exists) {
            uint edge = view.ensureNeighborSlot(beside[crossings[0]], crossings[1]);
            edges[crossings[0]][crossings[1]] = MaybeIndex!uint.of(edge);
            edges[crossings[1]][crossings[0]] = MaybeIndex!uint.of(edge);
        }
        uint across = edges[crossings[0]][crossings[1]].value;
        if (count == 2) {
            return across;
        } else {
            return view.ensureNeighborSlot(across, crossings[2]);
        }
    }
}

struct Lean {
    Vec4!float centre;
    float[CLIMATE_FIELDS] level = 0;
    Vec4!float[CLIMATE_FIELDS] slopes;
    Vec4!float[AXIS_COUNT] lattice;
    uint seed;
    float kernel = 0;
    float span = 0;
}

Vec4!float[AXIS_COUNT] latticeOf(Mat4!float toFrame, uint flipped) {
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

Lean nodeLean(ref const NodeRing ring, Mat4!float toNode, Mat4!float fromNode) {
    Lean made;
    made.centre = fromNode * Vec4!float.origin();
    made.level = ring.own.fields();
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
        made.slopes[field] = fromNode * Vec4!float([NODE_SLOPE * sums[field][0], NODE_SLOPE * sums[field][1], NODE_SLOPE * sums[field][2], 0.0f]);
    }
    made.lattice = latticeOf(toNode, 0);
    made.seed = seedOf(ring.spice);
    made.kernel = NODE_KERNEL;
    made.span = NODE_SPAN;
    return made;
}

Lean vertexLean(ref const NodeRing ring, Corner vertex, Mat4!float toNode, Mat4!float fromNode) {
    Lean made;
    Mat4!float outward = fromNode * vertex.cornerToNode.m;
    Mat4!float inward = vertex.nodeToCorner.m * toNode;
    made.centre = outward * Vec4!float.origin();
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
        made.slopes[field] = outward * Vec4!float([VERTEX_SLOPE * tilts[field][0], VERTEX_SLOPE * tilts[field][1], VERTEX_SLOPE * tilts[field][2], 0.0f]);
    }
    made.lattice = latticeOf(inward, canonical);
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
    float[MOST_LEANS] weights = 0;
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

struct CubeClimate {
    Lean[MOST_LEANS] leans;
    uint count;
    Climate[AROUND] corners;
    Climate lowest;
    Climate highest;

    static CubeClimate of(ref const NodeRing ring, Corner chunk) {
        CubeClimate made;
        Mat4!float toNode = chunk.cornerToNode.m;
        Mat4!float fromNode = chunk.nodeToCorner.m;
        made.leans[0] = nodeLean(ring, toNode, fromNode);
        made.count = 1;
        const(VertexReach)* reached = &VERTEX_REACHES[chunk];
        foreach (vertex; reached.corners[0 .. reached.count]) {
            made.leans[made.count] = vertexLean(ring, cast(Corner) vertex, toNode, fromNode);
            made.count += 1;
        }
        foreach (index; 0 .. AROUND) {
            made.corners[index] = made.at(Vec3!float(index & 1, (index >> 1) & 1, (index >> 2) & 1));
        }
        ClimateSpan span = spanOf(made.leans[0 .. made.count], Bounding.chunk);
        made.lowest = span.lowest;
        made.highest = span.highest;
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
        foreach (index, ref lean; leans[0 .. count]) {
            made.weights[index] = kernelAt((-made.point.minkowski(lean.centre) - 1) * lean.kernel);
            made.total += made.weights[index];
        }
        return made;
    }

    Climate climateOf(ref const LandWeights weights) const {
        float[CLIMATE_FIELDS] sums = 0;
        foreach (index, ref lean; leans[0 .. count]) {
            float weight = weights.weights[index];
            if (weight > 0) {
                foreach (field; 0 .. CLIMATE_FIELDS) {
                    sums[field] += weight * (lean.level[field] + lean.slopes[field].minkowski(weights.point));
                }
            }
        }
        foreach (ref sum; sums) {
            sum /= weights.total;
        }
        return Climate.ofFields(sums);
    }

    float[CHANNELS] channelsOf(ref const LandWeights weights) const {
        float[CHANNELS] sums = 0;
        foreach (index, ref lean; leans[0 .. count]) {
            float weight = weights.weights[index];
            if (weight > 0) {
                addLattice(sums, weight, lean.seed, along(lean.lattice[0], weights.point), along(lean.lattice[1], weights.point), along(lean.lattice[2], weights.point));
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

    Climate roughAt(Vec3!float cube) const {
        Land land = landAt(cube);
        return land.climate.withRelief(land.climate.relief + palette.shape.groundRoughness * land.roughness);
    }

    Climate mean() const {
        return Climate.mean(corners[]);
    }
}

enum uint MOST_KEPT_CLIMATES = 256;

CubeClimate ensureCubeClimate(ref GraphView view, uint slot, Corner chunk) {
    view.settleClimateEra();
    CornerKey key = CornerKey(view.idAt(slot), chunk);
    const(uint)* kept = view.keptClimateOf.find(key);
    if (kept !is null) {
        return view.keptClimates.ptr[*kept];
    } else {
        NodeRing ring = view.ensureRing(slot, verticesReachedFrom(chunk));
        CubeClimate made = CubeClimate.of(ring, chunk);
        if (view.keptClimates.length >= MOST_KEPT_CLIMATES) {
            view.keptClimateOf.clear();
            view.keptClimates.clear();
        }
        view.keptClimateOf.insert(key, cast(uint) view.keptClimates.length);
        view.keptClimates.append(made);
        return made;
    }
}

enum Bounding : ubyte {
    reach,
    chunk,
}

ClimateSpan spanOf(const(Lean)[] leans, Bounding bounding) {
    float scale = cubeScale();
    float widest = 1 / sqrtf(1 - AXIS_COUNT * scale * scale);
    float[CLIMATE_FIELDS] low = float.infinity;
    float[CLIMATE_FIELDS] high = -float.infinity;
    foreach (ref lean; leans) {
        foreach (field; 0 .. CLIMATE_FIELDS) {
            Vec4!float slope = lean.slopes[field];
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

ClimateSpan nodeSpanOf(ref const NodeRing ring) {
    Mat4!float same = Mat4!float.identity();
    Lean[1 + CORNER_COUNT] leans;
    leans[0] = nodeLean(ring, same, same);
    foreach (vertex; 0 .. CORNER_COUNT) {
        leans[1 + vertex] = vertexLean(ring, cast(Corner) vertex, same, same);
    }
    return spanOf(leans[], Bounding.reach);
}

struct CoverRoll {
    ulong seed;
}

Climate roughenedBy(Climate climate, CoverRoll roll) {
    SplitMix draws = SplitMix(roll.seed);
    float relief = 2 * draws.roll() - 1;
    float heat = 2 * draws.roll() - 1;
    float wetness = 2 * draws.roll() - 1;
    return climate.shiftedBy(CoverShift(relief, heat, wetness));
}

Material coverOf(Climate climate) {
    return palette.cover.slice().laidBy(climate.warmth(), climate.wetness, climate.relief);
}

bool isCoverDepth(float depth, float riser) {
    return depth < higherOf(palette.shape.coverDepth, lowerOf(riser, palette.shape.soilDepth));
}

Material groundAt(float depth, float riser, float altitude, Climate climate, CoverShift shift) {
    if (isCoverDepth(depth, riser)) {
        return coverOf(climate.withRelief(altitude).shiftedBy(shift));
    } else if (depth < palette.shape.soilDepth) {
        return soilOf(climate);
    } else {
        return rockAt(climate.relief - altitude, climate);
    }
}

Material soilOf(Climate climate) {
    return palette.soil.slice().laidBy(climate.warmth(), climate.wetness, climate.relief);
}

Material rockAt(float depth, Climate climate) {
    return palette.rocks[rockBand(depth + climate.strata)][wetnessClass(climate.wetness)][warmthClass(climate.warmth())];
}

Material subsoilAt(float depth, Climate climate) {
    if (depth < palette.shape.soilDepth) {
        return soilOf(climate);
    } else {
        return rockAt(depth, climate);
    }
}

Material dressedAt(const GroundDress dress, float depth, float riser, float altitude, Climate climate, CoverShift shift) {
    if (isCoverDepth(depth, riser)) {
        Climate rough = climate.withRelief(altitude).shiftedBy(shift);
        return dress.coverAt(rough.warmth(), rough.wetness, rough.relief);
    } else if (depth < palette.shape.soilDepth) {
        return dress.soil;
    } else {
        return rockAt(climate.relief - altitude, climate);
    }
}

Material dressedOpenAt(const GroundDress dress, float altitude) {
    if (altitude >= dress.seaLevel) {
        return Material.none;
    } else {
        return dress.sea;
    }
}

Material underAt(float depth, Climate climate) {
    if (depth < palette.shape.soilDepth) {
        return palette.flatFill;
    } else {
        return palette.rocks[rockBand(depth + climate.strata)][wetnessClass(climate.wetness)][warmthClass(climate.warmth())];
    }
}

Material openAt(float altitude, Climate climate) {
    if (altitude >= palette.shape.waterLevel) {
        return Material.none;
    } else {
        return palette.fluids.slice().laidBy(climate.warmth(), climate.wetness, climate.relief);
    }
}

uint rockBand(float depth) {
    uint band = 0;
    while (band < palette.shape.rockBandDepths.length && depth >= palette.shape.rockBandDepths[band]) {
        band += 1;
    }
    return band;
}

uint wetnessClass(float wetness) {
    uint index = 0;
    while (index < palette.shape.wetnessClassLimits.length && wetness >= palette.shape.wetnessClassLimits[index]) {
        index += 1;
    }
    return index;
}

uint warmthClass(float warmth) {
    if (warmth >= palette.shape.warmthClassLimit) {
        return 1;
    } else {
        return 0;
    }
}

Maybe!Material uniformRock(float shallowest, float deepest, Climate lowest, Climate highest) {
    float coldest = lowest.heat - palette.shape.lapseRate * highest.relief;
    float warmest = highest.heat - palette.shape.lapseRate * lowest.relief;
    if (shallowest >= palette.shape.soilDepth && rockBand(shallowest + lowest.strata) == rockBand(deepest + highest.strata) && wetnessClass(lowest.wetness) == wetnessClass(highest.wetness) && warmthClass(coldest) == warmthClass(warmest)) {
        return Maybe!Material.of(palette.rocks[rockBand(shallowest + lowest.strata)][wetnessClass(lowest.wetness)][warmthClass(coldest)]);
    } else {
        return Maybe!Material.init;
    }
}
