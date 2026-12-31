module common.worldgen.climatestats;

import core.stdc.math : cos, exp, fabs, log, pow, sqrt;
import base.array : Array;
import base.hashmap : HashMap;
import base.numbers : PI, higherOf, lowerOf;
import base.splitmix : SplitMix;
import common.graph : ParentList;
import common.view : GraphView, SlotKey;
import common.worldgen.climate : Climate, CoverRoll, DRIFT_SALTS, NodeClimate, coverOf, noiseOf, openAt, reliefOf, roughenedBy;
import common.worldgen.palette : DRIFT_COUNT, Drift, Palette;
import base.own : Own;
import common.material : Material;

NodeClimate coarseClimate(ref GraphView view, uint slot, uint generations) {
    ParentList parents = view.parents(slot);
    if (generations == 0 || parents.count == 0) {
        return view.ensureState(slot).climate;
    } else {
        float[DRIFT_COUNT] mean = 0;
        foreach (link; parents.links[0 .. parents.count]) {
            float[DRIFT_COUNT] parent = coarseClimate(view, link.slot, generations - 1).drifts();
            foreach (drift; 0 .. DRIFT_COUNT) {
                mean[drift] += parent[drift] / parents.count;
            }
        }
        foreach (drift; 0 .. DRIFT_COUNT) {
            mean[drift] = view.palette.shape.keep[drift] * mean[drift];
        }
        return NodeClimate.ofDrifts(mean);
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
        return view.palette.shape.spread[drift] * noiseOf(view.idAt(slot).spice() ^ DRIFT_SALTS[drift]) + view.palette.shape.keep[drift] * mean;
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
                addWeight(weights, key.slot, carried * view.palette.shape.spread[drift]);
                foreach (link; parents.links[0 .. parents.count]) {
                    addWeight(next, link.slot, carried * view.palette.shape.keep[drift] / parents.count);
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

struct ReliefSums {
    const(Palette)* palette;
    double total = 0;
    double shown = 0;
    double shownSquare = 0;
    double shownStanding = 0;
    double standing = 0;
    double standingSquare = 0;

    void add(double weight, double ruggedness) {
        double s = reliefOf(*palette, 1, cast(float) ruggedness) - reliefOf(*palette, 0, cast(float) ruggedness);
        double m = reliefOf(*palette, 0, cast(float) ruggedness);
        total += weight;
        shown += weight * s;
        shownSquare += weight * s * s;
        shownStanding += weight * s * m;
        standing += weight * m;
        standingSquare += weight * m * m;
    }

    ReliefMoments moments(double hillsMean, double hillsVariance) const {
        double hillsSquare = hillsMean * hillsMean + hillsVariance;
        return ReliefMoments(shown / total * hillsMean + standing / total, shownSquare / total * hillsSquare + 2 * (shownStanding / total) * hillsMean + standingSquare / total);
    }
}

ReliefMoments reliefMoments(ref const Palette palette, double hillsMean, double hillsVariance, double ruggedMean, double ruggedVariance) {
    ReliefSums sums = ReliefSums(&palette);
    if (ruggedVariance <= 0) {
        sums.add(1, ruggedMean);
    } else {
        double deviation = sqrt(ruggedVariance);
        double step = 2 * QUADRATURE_SIGMAS / RELIEF_QUADRATURE;
        foreach (index; 0 .. RELIEF_QUADRATURE + 1) {
            double z = -QUADRATURE_SIGMAS + index * step;
            double simpson = 2;
            if (index == 0 || index == RELIEF_QUADRATURE) {
                simpson = 1;
            } else if (index % 2 == 1) {
                simpson = 4;
            }
            sums.add(simpson * exp(-z * z / 2), ruggedMean + deviation * z);
        }
    }
    return sums.moments(hillsMean, hillsVariance);
}

Material surfaceOf(ref const Palette palette, Climate climate, CoverRoll roll) {
    Material open = palette.openAt(climate.relief, climate);
    if (open != Material.none) {
        return open;
    } else {
        return palette.coverOf(climate.roughenedBy(roll, palette));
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

Climate drawnClimate(ref const Palette palette, ClimateSpread spread, ref SplitMix draws) {
    float[DRIFT_COUNT] drifts = spread.mean.drifts();
    foreach (drift; 0 .. DRIFT_COUNT) {
        drifts[drift] += sqrt(spread.variances[drift]) * normalDraw(draws);
    }
    NodeClimate drawn = NodeClimate.ofDrifts(drifts);
    drawn.calm = spread.mean.calm;
    return drawn.climate(palette);
}

struct Share {
    double value = 0;
}

alias MaterialShares = Own!Share;

void addSurfaceShares(ref const Palette palette, ClimateSpread spread, ulong seed, double weight, ref MaterialShares shares) {
    SplitMix draws = SplitMix(seed ^ SURFACE_SALT);
    foreach (draw; 0 .. SURFACE_DRAWS) {
        Climate drawn = palette.drawnClimate(spread, draws);
        shares.reach(palette.surfaceOf(drawn, CoverRoll(draws.next())).id).value += weight / SURFACE_DRAWS;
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

ReliefMoments reliefMomentsExact(ref const Palette palette, double hillsMean, double hillsVariance, double ruggedMean, ref const HashMap!(SlotKey, double) ruggedWeights) {
    double span;
    Array!double density = uniformSumDensity(ruggedWeights, span);
    ReliefSums sums = ReliefSums(&palette);
    foreach (index; 0 .. DENSITY_CELLS + 1) {
        sums.add(density.ptr[index], ruggedMean - span + 2 * span * index / DENSITY_CELLS);
    }
    density.release();
    return sums.moments(hillsMean, hillsVariance);
}

double residualBound(ref const Palette palette, Drift drift, uint generations) {
    double keep = palette.shape.keep[drift];
    double spread = palette.shape.spread[drift];
    return spread * spread / 3 * (1 - pow(keep * keep, generations)) / (1 - keep * keep);
}
