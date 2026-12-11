module common.worldgen.climate;

import core.stdc.math : cos, exp, fabs, fabsf, log, pow, sqrt;
import plugins.api.api : MOST_MATERIALS;
import base.numbers : PI;
import common.graph : ParentList;
import base.hashmap : HashMap;
import base.array : Array;
import common.view : SlotKey;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, higherOf, lowerOf;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import common.view : GraphView;
import common.worldgen.palette : DRIFT_COUNT, Drift, GroundDress, highestBy, laidBy, lowestBy, palette, shapedBy;
import geometry.honeycomb : Corner, Face, faces;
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

Material surfaceOf(Climate climate) {
    Material open = openAt(climate.relief, climate);
    if (open != Material.none) {
        return open;
    } else {
        return palette.cover.slice().laidBy(climate.warmth(), climate.wetness, climate.relief);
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
        shares[surfaceOf(drawnClimate(spread, draws)).id] += weight / SURFACE_DRAWS;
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

struct Climate {
    float relief = 0;
    float heat = 0;
    float wetness = 0;
    float strata = 0;
    float shield = 0;
    float swell = 0;

    static Climate lerp(Climate a, Climate b, float t) {
        return Climate(a.relief + (b.relief - a.relief) * t, a.heat + (b.heat - a.heat) * t, a.wetness + (b.wetness - a.wetness) * t, a.strata + (b.strata - a.strata) * t, a.shield + (b.shield - a.shield) * t, a.swell + (b.swell - a.swell) * t);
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

    Climate flattened(float share) const {
        return Climate(relief * share, heat, wetness, strata, shield, swell * share);
    }

    Climate shaped(MaybeIndex!ubyte dress) const {
        return Climate(shapedBy(dress, relief, strata), heat, wetness, strata, shield, swell);
    }

    Climate withRelief(float changed) const {
        return Climate(changed, heat, wetness, strata, shield, swell);
    }
}

struct CubeClimate {
    Climate[8] corners;
    Climate lowest;
    Climate highest;

    static CubeClimate fromAround(ref const NodeClimate[8] around) {
        CubeClimate cube;
        foreach (index; 0 .. 8) {
            uint onFaces = ~index & 7;
            Climate[8] sharing;
            uint count = 0;
            foreach (crossed; 0 .. 8) {
                if ((crossed & ~onFaces) == 0) {
                    sharing[count] = around[crossed].climate();
                    count += 1;
                }
            }
            cube.corners[index] = Climate.mean(sharing[0 .. count]);
        }
        cube.lowest = cube.corners[0];
        cube.highest = cube.corners[0];
        foreach (corner; cube.corners[1 .. $]) {
            cube.lowest = Climate(lowerOf(cube.lowest.relief, corner.relief), lowerOf(cube.lowest.heat, corner.heat), lowerOf(cube.lowest.wetness, corner.wetness), lowerOf(cube.lowest.strata, corner.strata), lowerOf(cube.lowest.shield, corner.shield), lowerOf(cube.lowest.swell, corner.swell));
            cube.highest = Climate(higherOf(cube.highest.relief, corner.relief), higherOf(cube.highest.heat, corner.heat), higherOf(cube.highest.wetness, corner.wetness), higherOf(cube.highest.strata, corner.strata), higherOf(cube.highest.shield, corner.shield), higherOf(cube.highest.swell, corner.swell));
        }
        return cube;
    }

    static CubeClimate ensureAround(ref GraphView view, uint slot, Corner chunk) {
        Face[3] sides = chunk.faces;
        NodeClimate[8] around;
        foreach (crossed; 0 .. 8) {
            uint node = slot;
            foreach (axis; 0 .. 3) {
                if ((crossed & (1u << axis)) != 0) {
                    node = view.ensureNeighborSlot(node, sides[axis]);
                }
            }
            around[crossed] = view.ensureState(node).climate;
        }
        return fromAround(around);
    }

    Climate at(Vec3!float cube) const {
        Climate[4] alongX;
        foreach (index; 0 .. 4) {
            alongX[index] = Climate.lerp(corners[2 * index], corners[2 * index + 1], cube.x);
        }
        Climate low = Climate.lerp(alongX[0], alongX[1], cube.y);
        Climate high = Climate.lerp(alongX[2], alongX[3], cube.y);
        return Climate.lerp(low, high, cube.z);
    }

    Climate mean() const {
        return Climate.mean(corners[]);
    }

    CubeClimate reachingFlat() const {
        CubeClimate reaching = this;
        reaching.lowest.relief = lowerOf(lowest.relief, 0.0f);
        reaching.highest.relief = higherOf(highest.relief, 0.0f);
        reaching.lowest.swell = lowerOf(lowest.swell, 0.0f);
        reaching.highest.swell = higherOf(highest.swell, 0.0f);
        return reaching;
    }
}

Material groundAt(float depth, float riser, Climate climate) {
    float warmth = climate.warmth();
    if (depth < higherOf(palette.shape.coverDepth, lowerOf(riser, palette.shape.soilDepth))) {
        return palette.cover.slice().laidBy(warmth, climate.wetness, climate.relief);
    } else if (depth < palette.shape.soilDepth) {
        return palette.soil.slice().laidBy(warmth, climate.wetness, climate.relief);
    } else {
        return palette.rocks[rockBand(depth + climate.strata)][wetnessClass(climate.wetness)][warmthClass(warmth)];
    }
}

Material dressedAt(const GroundDress dress, float depth, float riser, Climate climate) {
    if (depth < higherOf(palette.shape.coverDepth, lowerOf(riser, palette.shape.soilDepth))) {
        return dress.coverAt(climate.warmth(), climate.wetness, climate.relief);
    } else if (depth < palette.shape.soilDepth) {
        return dress.soil;
    } else {
        return palette.rocks[rockBand(depth + climate.strata)][wetnessClass(climate.wetness)][warmthClass(climate.warmth())];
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
