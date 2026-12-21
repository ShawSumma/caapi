module app.checkcoarse;

import core.stdc.math : erfc, exp, fabs, sqrt;
import core.stdc.stdio : FILE, fprintf;
import app.worldcheck : printProblem;
import base.array : Array;
import base.hashmap : HashMap, Present;
import base.names : ENUM_NAMES, textFor;
import base.numbers : higherOf, lowerOf;
import client.arguments : ExitStatus, exitStatus;
import client.growing : growthProblem, placeWorldStructure;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import common.graph : Graph;
import common.view : SlotKey;
import common.worldgen.climate : Climate, CoverRoll, NodeClimate, driftOf;
import common.worldgen.climatestats : ClimateSpread, ReliefMoments, SURFACE_DRAWS, addInnovationWeights, addSurfaceShares, climateSpread, coarseClimate, gaussianDistance, innovationVariance, reliefMoments, reliefMomentsExact, residualBound, skippedInnovations, surfaceOf, uniformSumDensity;
import common.worldgen.generation : Worldgen;
import common.worldgen.horospheres : Crust, ROOT, UndersideSpread, ensureGroundNode, ensureGrounds, undersideMaterial, undersideOf, undersideSpread;
import common.worldgen.palette : DRIFT_COUNT, Drift, Palette;
import common.worldgen.structure : GROUND_RING, ensureGroundRing;
import contract.material : MOST_MATERIALS, Material;
import geometry.honeycomb : Face;

enum uint COARSE_RINGS = 4;
enum uint MOST_COARSE_GENERATIONS = 4;
enum double COARSE_MOST_ERRORS = 4;
enum double COARSE_FLOAT_TOLERANCE = 1e-5;

struct Residuals {
    double sum = 0;
    double squares = 0;
    double fourths = 0;
    uint count;

    void add(double value) {
        sum += value;
        squares += value * value;
        fourths += value * value * value * value;
        count += 1;
    }

    double mean() const {
        return sum / count;
    }

    double meanSquare() const {
        return squares / count;
    }

    double meanError() const {
        return sqrt(higherOf(meanSquare() - mean() * mean(), 0.0) / count);
    }

    double squareError() const {
        return sqrt(higherOf(fourths / count - meanSquare() * meanSquare(), 0.0) / count);
    }
}

Array!uint groundsWithin(ref Graph graph, uint rings) {
    Array!uint found;
    Array!uint level;
    Array!uint next;
    HashMap!(SlotKey, Present) seen;
    uint start = graph.view.ensureGroundNode(graph.anchorSlot, ROOT);
    level.append(start);
    found.append(start);
    seen.insert(SlotKey(start), Present.init);
    foreach (ring; 0 .. rings) {
        next.clear();
        foreach (ground; level.slice()) {
            foreach (beside; graph.view.ensureGroundRing(ground, Face.first)) {
                if (seen.find(SlotKey(beside)) is null) {
                    seen.insert(SlotKey(beside), Present.init);
                    next.append(beside);
                    found.append(beside);
                }
            }
        }
        Array!uint swapped = level;
        level = next;
        next = swapped;
    }
    level.release();
    next.release();
    seen.release();
    return found;
}

ExitStatus checkCoarseClimate(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    bool fitting = true;
    if (!problem.isPresent) {
        Array!uint grounds = graph.groundsWithin(COARSE_RINGS);
        fprintf(output, "check-coarse-climate: %zu ground nodes within %u ring steps of the anchor; each drift's climate against its coarse form with the last g generations' innovations at their mean (residuals of neighbouring nodes share ancestors, so the standard errors are optimistic)\n", grounds.length, COARSE_RINGS);
        foreach (generations; 1 .. MOST_COARSE_GENERATIONS + 1) {
            foreach (index; 0 .. DRIFT_COUNT) {
                Drift drift = cast(Drift) index;
                Residuals residuals;
                double worst = 0;
                double distance = 0;
                foreach (slot; grounds.slice()) {
                    if (graph.depthOf(slot) > generations) {
                        distance = higherOf(distance, graph.view.gaussianDistance(slot, cast(uint) generations, drift));
                        NodeClimate coarse = graph.view.coarseClimate(slot, generations);
                        double residual = driftOf(graph.view.ensureState(slot).climate, drift) - driftOf(coarse, drift);
                        residuals.add(residual);
                        worst = higherOf(worst, fabs(residual - graph.view.skippedInnovations(slot, cast(uint) generations, drift)));
                    }
                }
                double bound = worlds.loaded.palette.residualBound(drift, cast(uint) generations);
                bool exact = worst <= COARSE_FLOAT_TOLERANCE;
                bool bounded = residuals.meanSquare() <= bound + COARSE_MOST_ERRORS * residuals.squareError();
                if (!exact || !bounded) {
                    fitting = false;
                }
                const(char)[] name = ENUM_NAMES!Drift[drift];
                fprintf(output, "g=%u %-10.*s nodes %u residual minus the skipped innovations at most %.2e; mean residual %+.5f, mean square %.6f against the bound %.6f (ratio %.3f); Berry-Esseen bound on the residual's distance from a Gaussian at most %.3f%s\n", cast(uint) generations, cast(int) name.length, name.ptr, residuals.count, worst, residuals.mean(), residuals.meanSquare(), bound, residuals.meanSquare() / bound, distance, textFor(exact && bounded, "", " FAILS"));
            }
        }
        grounds.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && fitting);
}

enum uint FOOTPRINT_RINGS = 6;
enum uint FOOTPRINT_GENERATIONS = 3;

struct Scores {
    double sum = 0;
    double squares = 0;
    uint count;

    void add(double z) {
        sum += z;
        squares += z * z;
        count += 1;
    }
}

Array!(uint[GROUND_RING]) independentFootprints(ref Graph graph) {
    Array!(uint[GROUND_RING]) chosen;
    Array!uint inner = graph.groundsWithin(FOOTPRINT_RINGS - 1);
    Array!uint grounds = graph.groundsWithin(FOOTPRINT_RINGS);
    HashMap!(SlotKey, Present) used;
    foreach (center; grounds.slice()[inner.length .. $]) {
        uint[GROUND_RING] footprint = graph.view.ensureGroundRing(center, Face.first);
        HashMap!(SlotKey, double) weights;
        foreach (slot; footprint) {
            graph.view.addInnovationWeights(slot, FOOTPRINT_GENERATIONS, 1.0 / GROUND_RING, Drift.broad, weights);
        }
        bool apart = true;
        foreach (key, weight; weights) {
            if (used.find(key) !is null) {
                apart = false;
            }
        }
        if (apart) {
            foreach (key, weight; weights) {
                used.insert(key, Present.init);
            }
            chosen.append(footprint);
        }
        weights.release();
    }
    used.release();
    inner.release();
    grounds.release();
    return chosen;
}

ExitStatus checkCoarseFootprints(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    bool fitting = true;
    if (!problem.isPresent) {
        Array!(uint[GROUND_RING]) footprints = graph.independentFootprints();
        Scores[DRIFT_COUNT] scores;
        foreach (footprint; footprints.slice()) {
            HashMap!(SlotKey, double)[DRIFT_COUNT] weights;
            foreach (index; 0 .. DRIFT_COUNT) {
                foreach (slot; footprint) {
                    graph.view.addInnovationWeights(slot, FOOTPRINT_GENERATIONS, 1.0 / GROUND_RING, cast(Drift) index, weights[index]);
                }
            }
            {
                foreach (index; 0 .. DRIFT_COUNT) {
                    Drift drift = cast(Drift) index;
                    double actual = 0;
                    double predicted = 0;
                    foreach (slot; footprint) {
                        actual += driftOf(graph.view.ensureState(slot).climate, drift) / GROUND_RING;
                        predicted += driftOf(graph.view.coarseClimate(slot, FOOTPRINT_GENERATIONS), drift) / GROUND_RING;
                    }
                    double variance = 0;
                    foreach (key, weight; weights[index]) {
                        variance += weight * weight / 3;
                    }
                    scores[index].add((actual - predicted) / sqrt(variance));
                }
            }
            foreach (index; 0 .. DRIFT_COUNT) {
                weights[index].release();
            }
        }
        fprintf(output, "check-coarse-footprints: footprints of %u ground nodes (a node and its ground ring) centred %u ring steps out, %u generations coarse, kept only where their ancestor weights share no node, so their errors are independent; z = (real mean - coarse mean) / the exact standard deviation of the footprint's mean\n", GROUND_RING, FOOTPRINT_RINGS, FOOTPRINT_GENERATIONS);
        foreach (index; 0 .. DRIFT_COUNT) {
            Scores held = scores[index];
            double mean = held.sum / held.count;
            double square = held.squares / held.count;
            bool centred = fabs(mean) <= COARSE_MOST_ERRORS / sqrt(cast(double) held.count);
            bool scaled = fabs(square - 1) <= COARSE_MOST_ERRORS * sqrt(2.0 / held.count);
            if (!centred || !scaled) {
                fitting = false;
            }
            const(char)[] name = ENUM_NAMES!Drift[cast(Drift) index];
            fprintf(output, "%-10.*s footprints %u mean z %+.3f (allowed %.3f) mean z squared %.3f (allowed 1 +- %.3f)%s\n", cast(int) name.length, name.ptr, held.count, mean, COARSE_MOST_ERRORS / sqrt(cast(double) held.count), square, COARSE_MOST_ERRORS * sqrt(2.0 / held.count), textFor(centred && scaled, "", " FAILS"));
        }
        footprints.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && fitting);
}

ExitStatus checkCoarseRelief(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    const(Palette)* palette = &worlds.loaded.palette;
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    bool fitting = true;
    if (!problem.isPresent) {
        Array!(uint[GROUND_RING]) footprints = graph.independentFootprints();
        Residuals offsets;
        Residuals gaussianOffsets;
        double densityRatio = 0;
        uint densityCount = 0;
        double squared = 0;
        double predicted = 0;
        double gaussianSquared = 0;
        double gaussianPredicted = 0;
        Residuals spreads;
        foreach (footprint; footprints.slice()) {
            double offset = 0;
            double squares = 0;
            double variances = 0;
            double gaussianOffset = 0;
            double gaussianSquares = 0;
            double gaussianVariances = 0;
            foreach (slot; footprint) {
                NodeClimate actual = graph.view.ensureState(slot).climate;
                NodeClimate coarse = graph.view.coarseClimate(slot, FOOTPRINT_GENERATIONS);
                double hillsVariance = graph.view.innovationVariance(slot, FOOTPRINT_GENERATIONS, Drift.broad) + graph.view.innovationVariance(slot, FOOTPRINT_GENERATIONS, Drift.local);
                double ruggedVariance = graph.view.innovationVariance(slot, FOOTPRINT_GENERATIONS, Drift.ruggedness);
                HashMap!(SlotKey, double) ruggedWeights;
                graph.view.addInnovationWeights(slot, FOOTPRINT_GENERATIONS, 1, Drift.ruggedness, ruggedWeights);
                ReliefMoments moments = (*palette).reliefMomentsExact(coarse.broad + coarse.local, hillsVariance, coarse.ruggedness, ruggedWeights);
                double span;
                Array!double density = uniformSumDensity(ruggedWeights, span);
                double mass = 0;
                double spread = 0;
                foreach (index; 0 .. density.length) {
                    double at = -span + 2 * span * index / (density.length - 1);
                    mass += density.ptr[index];
                    spread += density.ptr[index] * at * at;
                }
                densityRatio += spread / mass / ruggedVariance;
                densityCount += 1;
                density.release();
                ruggedWeights.release();
                ReliefMoments gaussian = (*palette).reliefMoments(coarse.broad + coarse.local, hillsVariance, coarse.ruggedness, ruggedVariance);
                double calm = actual.calm;
                double relief = actual.climate(*palette).relief;
                double difference = relief - calm * moments.mean;
                offset += difference / GROUND_RING;
                squares += difference * difference / GROUND_RING;
                variances += calm * calm * (moments.square - moments.mean * moments.mean) / GROUND_RING;
                double gaussianDifference = relief - calm * gaussian.mean;
                gaussianOffset += gaussianDifference / GROUND_RING;
                gaussianSquares += gaussianDifference * gaussianDifference / GROUND_RING;
                gaussianVariances += calm * calm * (gaussian.square - gaussian.mean * gaussian.mean) / GROUND_RING;
            }
            offsets.add(offset);
            gaussianOffsets.add(gaussianOffset);
            spreads.add(squares - variances);
            squared += squares;
            predicted += variances;
            gaussianSquared += gaussianSquares;
            gaussianPredicted += gaussianVariances;
        }
        bool centred = fabs(offsets.mean()) <= COARSE_MOST_ERRORS * offsets.meanError();
        bool scaled = fabs(spreads.mean()) <= COARSE_MOST_ERRORS * spreads.meanError();
        if (!centred || !scaled) {
            fitting = false;
        }
        fprintf(output, "check-coarse-relief: %u footprints of %u ground nodes with independent ancestry, %u generations coarse; each node's relief against the expected relief over its coarse climate's residuals, ruggedness by the residual's exact density (a convolution of uniform boxes)\n", offsets.count, GROUND_RING, FOOTPRINT_GENERATIONS);
        fprintf(output, "exact density: mean offset %+.5f (%.2f standard errors)%s; mean squared offset %.6f against the predicted variance %.6f (ratio %.3f, difference %.2f standard errors)%s\n", offsets.mean(), offsets.mean() / offsets.meanError(), textFor(centred, "", " FAILS"), squared / footprints.length, predicted / footprints.length, squared / predicted, spreads.mean() / spreads.meanError(), textFor(scaled, "", " FAILS"));
        fprintf(output, "the exact density's variance against the residual's exact variance, mean ratio %.4f over %u nodes\n", densityRatio / densityCount, densityCount);
        fprintf(output, "Gaussian ruggedness, for comparison: mean offset %+.5f (%.2f standard errors); mean squared offset %.6f against %.6f (ratio %.3f)\n", gaussianOffsets.mean(), gaussianOffsets.mean() / gaussianOffsets.meanError(), gaussianSquared / footprints.length, gaussianPredicted / footprints.length, gaussianSquared / gaussianPredicted);
        footprints.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && fitting);
}

enum double POISSON_LIMIT = 20;

double poissonTail(double expected, double seen) {
    uint count = cast(uint)(seen + 0.5);
    double term = exp(-expected);
    double below = 0;
    foreach (k; 0 .. count + 1) {
        if (k > 0) {
            term *= expected / k;
        }
        below += term;
    }
    double atOrAbove = 1 - below + term;
    return lowerOf(below, atOrAbove);
}

void printMaterialLine(FILE* output, const(const(char)[])[] materialNames, Material material,double seenShare, double expectedShare, double seenCount, double expectedCount, double offset, double error, bool matched) {
    const(char)[] name = materialNames[material.id];
    if (expectedCount < POISSON_LIMIT) {
        fprintf(output, "%-28.*s seen %.4f expected %.4f (nodes %.0f against %.1f, Poisson tail %.3g)%s\n", cast(int) name.length, name.ptr, seenShare, expectedShare, seenCount, expectedCount, poissonTail(expectedCount, seenCount), textFor(matched, "", " FAILS"));
    } else {
        fprintf(output, "%-28.*s seen %.4f expected %.4f (nodes %.0f against %.1f), mean offset %+.4f (%.2f standard errors)%s\n", cast(int) name.length, name.ptr, seenShare, expectedShare, seenCount, expectedCount, offset, offset / error, textFor(matched, "", " FAILS"));
    }
}

bool isMaterialMatched(double expectedCount, double seenCount, double offset, double error) {
    if (expectedCount < POISSON_LIMIT) {
        return poissonTail(expectedCount, seenCount) >= erfc(COARSE_MOST_ERRORS / sqrt(2.0)) / 2;
    } else {
        return fabs(offset) <= COARSE_MOST_ERRORS * error;
    }
}

ExitStatus checkCoarseSurface(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    const(Palette)* palette = &worlds.loaded.palette;
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    bool fitting = true;
    if (!problem.isPresent) {
        Array!(uint[GROUND_RING]) footprints = graph.independentFootprints();
        Residuals[MOST_MATERIALS] offsets;
        double[MOST_MATERIALS] chance = 0;
        double[MOST_MATERIALS] expectedTotal = 0;
        double[MOST_MATERIALS] seenTotal = 0;
        foreach (footprint; footprints.slice()) {
            double[MOST_MATERIALS] expected = 0;
            double[MOST_MATERIALS] seen = 0;
            foreach (slot; footprint) {
                double[MOST_MATERIALS] own = 0;
                ClimateSpread spread = graph.view.climateSpread(slot, FOOTPRINT_GENERATIONS);
                (*palette).addSurfaceShares(spread, graph.idAt(slot).spice(), 1, own);
                foreach (id; 0 .. MOST_MATERIALS) {
                    expected[id] += own[id] / GROUND_RING;
                    chance[id] += own[id] * (1 - own[id]) / (GROUND_RING * GROUND_RING);
                }
                seen[(*palette).surfaceOf(graph.view.ensureState(slot).climate.climate(*palette), CoverRoll(graph.idAt(slot).spice())).id] += 1.0 / GROUND_RING;
            }
            foreach (id; 0 .. MOST_MATERIALS) {
                if (expected[id] > 0 || seen[id] > 0) {
                    offsets[id].add(seen[id] - expected[id]);
                    expectedTotal[id] += expected[id];
                    seenTotal[id] += seen[id];
                }
            }
        }
        fprintf(output, "check-coarse-surface: %zu footprints of %u ground nodes with independent ancestry, %u generations coarse; the share of each surface material (water below the water level, else the cover rule) seen at the nodes against its share drawn %u times from the coarse climate's residuals\n", footprints.length, GROUND_RING, FOOTPRINT_GENERATIONS, SURFACE_DRAWS);
        foreach (id; 0 .. MOST_MATERIALS) {
            if (offsets[id].count > 0) {
                double error = higherOf(offsets[id].meanError(), sqrt(chance[id] / footprints.length / footprints.length));
                double expectedCount = expectedTotal[id] * GROUND_RING;
                double seenCount = seenTotal[id] * GROUND_RING;
                bool centred = isMaterialMatched(expectedCount, seenCount, offsets[id].mean(), error);
                if (!centred) {
                    fitting = false;
                }
                printMaterialLine(output, worlds.loaded.materials.names.slice(), Material(cast(ubyte) id), seenTotal[id] / footprints.length, expectedTotal[id] / footprints.length, seenCount, expectedCount, offsets[id].mean(), error, centred);
            }
        }
        footprints.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && fitting);
}

ExitStatus checkCoarseUnderside(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    const(Palette)* palette = &worlds.loaded.palette;
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    bool fitting = true;
    if (!problem.isPresent) {
        Array!(uint[GROUND_RING]) footprints = graph.independentFootprints();
        Residuals depths;
        Residuals depthSpreads;
        Residuals[MOST_MATERIALS] offsets;
        double[MOST_MATERIALS] chance = 0;
        double[MOST_MATERIALS] expectedTotal = 0;
        double[MOST_MATERIALS] seenTotal = 0;
        foreach (footprint; footprints.slice()) {
            double depthOffset = 0;
            double depthSquares = 0;
            double depthVariance = 0;
            double[MOST_MATERIALS] expected = 0;
            double[MOST_MATERIALS] seen = 0;
            foreach (slot; footprint) {
                Crust crust = graph.view.ensureGrounds(slot).items[0].crust;
                Climate actual = graph.view.ensureState(slot).climate.climate(*palette);
                UndersideSpread spread = (*palette).undersideSpread(graph.view.climateSpread(slot, FOOTPRINT_GENERATIONS), crust, graph.idAt(slot).spice());
                double difference = undersideOf(crust, actual) - spread.depth;
                depthOffset += difference / GROUND_RING;
                depthSquares += difference * difference / GROUND_RING;
                depthVariance += (spread.depthSquare - spread.depth * spread.depth) / GROUND_RING;
                foreach (id; 0 .. MOST_MATERIALS) {
                    expected[id] += spread.shares[id] / GROUND_RING;
                    chance[id] += spread.shares[id] * (1 - spread.shares[id]) / (GROUND_RING * GROUND_RING);
                }
                seen[(*palette).undersideMaterial(crust, actual).id] += 1.0 / GROUND_RING;
            }
            depths.add(depthOffset);
            depthSpreads.add(depthSquares - depthVariance);
            foreach (id; 0 .. MOST_MATERIALS) {
                if (expected[id] > 0 || seen[id] > 0) {
                    offsets[id].add(seen[id] - expected[id]);
                    expectedTotal[id] += expected[id];
                    seenTotal[id] += seen[id];
                }
            }
        }
        bool centred = fabs(depths.mean()) <= COARSE_MOST_ERRORS * depths.meanError();
        bool scaled = fabs(depthSpreads.mean()) <= COARSE_MOST_ERRORS * depthSpreads.meanError();
        if (!centred || !scaled) {
            fitting = false;
        }
        fprintf(output, "check-coarse-underside: %zu footprints of %u ground nodes with independent ancestry, %u generations coarse; the base ground's underside depth and the rock at its roof at each node against %u draws from the coarse climate's residuals\n", footprints.length, GROUND_RING, FOOTPRINT_GENERATIONS, SURFACE_DRAWS);
        fprintf(output, "depth: mean offset %+.5f (%.2f standard errors)%s; mean squared offset against the predicted variance differs by %.2f standard errors%s\n", depths.mean(), depths.mean() / depths.meanError(), textFor(centred, "", " FAILS"), depthSpreads.mean() / depthSpreads.meanError(), textFor(scaled, "", " FAILS"));
        foreach (id; 0 .. MOST_MATERIALS) {
            if (offsets[id].count > 0) {
                double error = higherOf(offsets[id].meanError(), sqrt(chance[id] / footprints.length / footprints.length));
                double expectedCount = expectedTotal[id] * GROUND_RING;
                double seenCount = seenTotal[id] * GROUND_RING;
                bool matched = isMaterialMatched(expectedCount, seenCount, offsets[id].mean(), error);
                if (!matched) {
                    fitting = false;
                }
                printMaterialLine(output, worlds.loaded.materials.names.slice(), Material(cast(ubyte) id), seenTotal[id] / footprints.length, expectedTotal[id] / footprints.length, seenCount, expectedCount, offsets[id].mean(), error, matched);
            }
        }
        footprints.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && fitting);
}
