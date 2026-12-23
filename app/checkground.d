module app.checkground;

import core.stdc.math : acosh;
import core.stdc.stdio : FILE, fprintf;
import app.caves : Cover, CaveCount, DEEP_CAVES, DRAIN_DEPTH_BINS, DRAIN_WOOD, DrainCount, LEAST_CAVE_CELLS, LEAST_WALKED_CELLS, MOUTH_EDGES, UPPER_CAVES, UndersideCount, WALKED_CAVES, WOOD_DEPTH_EDGES, WalkCount, countBelowUnderside, countCaves, countDrainEdges, countWalks;
import app.worldcheck : generateWorld, printCounts, printProblem;
import base.array : Array;
import base.hashmap : HashMap, Present;
import base.vector3 : Vec3;
import client.arguments : ExitStatus, exitStatus;
import client.growing : growthProblem, placeWorldStructure;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import common.graph : Graph;
import common.material : materialCount, materialOfName;
import common.node : Chunk, ChunkSlot, ChunkState, cellIndex;
import common.view : SlotKey;
import common.worldgen.generation : Worldgen;
import common.worldgen.horospheres : ROOT, centerAlong, ensureGroundNode;
import common.worldgen.structure : ensureGroundRing, pathBetween;
import contract.material : MOST_MATERIALS, Material;
import geometry.honeycomb : CORNER_COUNT, Face;

enum uint GROUND_CENSUS_STEPS = 120;
enum size_t GROUND_CENSUS_MOST = 400_000;

ExitStatus printGroundCensus(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    if (!problem.isPresent) {
        uint start = graph.view.ensureGroundNode(graph.anchorSlot, ROOT);
        Array!uint level;
        Array!uint next;
        HashMap!(SlotKey, Present) seen;
        level.append(start);
        seen.insert(SlotKey(start), Present.init);
        size_t reached = 1;
        uint made = graph.madeNodes;
        fprintf(output, "ground-census: ring steps from the anchor's ground node over the root ground; ground nodes at the step, reached so far, real nodes made so far, distance of one node at the step\n");
        uint step = 0;
        while (step < GROUND_CENSUS_STEPS && reached < GROUND_CENSUS_MOST) {
            step += 1;
            next.clear();
            foreach (ground; level.slice()) {
                foreach (beside; graph.view.ensureGroundRing(ground, Face.first)) {
                    if (seen.find(SlotKey(beside)) is null) {
                        seen.insert(SlotKey(beside), Present.init);
                        next.append(beside);
                    }
                }
            }
            reached += next.length;
            Array!Face path = graph.view.pathBetween(start, next.ptr[0]);
            double distance = acosh(centerAlong(path.slice()).c[3]);
            path.release();
            fprintf(output, "%4u %8zu %10zu %10u %6.2f\n", step, next.length, reached, graph.madeNodes - made, distance);
            Array!uint swapped = level;
            level = next;
            next = swapped;
        }
        level.release();
        next.release();
        seen.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent);
}

ExitStatus printCaveCensus(ref const Worlds worlds, FILE* output, float radius, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    if (!problem.isPresent) {
        graph.generateWorld(radius);
        foreach (band; [UPPER_CAVES, DEEP_CAVES]) {
            CaveCount count = countCaves(graph, band);
            fprintf(output, "cave-census radius=%.2f band=%.2f..%.2f edges under the ground, above the rock's underside: spaces=%zu cells=%zu largest=%zu (%.0f%% of the cells) pockets under %u cells=%zu\n", cast(double) radius, cast(double) band.top, cast(double) band.bottom, count.spaces, count.cells, count.largest, 100 * count.largestShare(), LEAST_CAVE_CELLS, count.pockets);
        }
        WalkCount walked = countWalks(graph, WALKED_CAVES, Cover.roofed);
        fprintf(output, "cave-census radius=%.2f walkable cave floor, %.2f..%.2f edges down under a roof (steps and drops of at most two blocks within the jump height, two blocks clear), counted within 1.6 units of the root: spaces of %zu cells or more=%zu cells=%zu largest=%zu (%.0f%%) second=%zu, the largest reaches %.2f edges down and has %zu cells within %.2f edges of the ground plane\n", cast(double) radius, cast(double) WALKED_CAVES.top, cast(double) WALKED_CAVES.bottom, LEAST_WALKED_CELLS, walked.spaces, walked.cells, walked.largest, 100 * walked.largestShare(), walked.second, cast(double) walked.largestDeepest, walked.largestAtMouth, cast(double) MOUTH_EDGES);
        UndersideCount below = countBelowUnderside(graph, graph.materials().materialOfName(DRAIN_WOOD).value);
        fprintf(output, "cave-census radius=%.2f open cells below the rock's underside=%zu, %.*s cells deeper than %.1f edges under the ground=%zu (drain stairs and landings, and square wells)\n", cast(double) radius, below.open, cast(int) DRAIN_WOOD.length, DRAIN_WOOD.ptr, cast(double) WOOD_DEPTH_EDGES, below.wanted);
        DrainCount drains = countDrainEdges(graph);
        foreach (bin; 0 .. DRAIN_DEPTH_BINS) {
            fprintf(output, "cave-census radius=%.2f vertical edges whose upper end is %u to %u edges down: %zu, of them kept above the underside and ending past it: %zu\n", cast(double) radius, bin, bin + 1, drains.vertical[bin], drains.straddling[bin]);
        }
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent);
}

bool isAirBeside(const(Chunk)* chunk, ubyte dimension, Vec3!int cell, size_t axis, int step) {
    Vec3!int beside = cell;
    beside[axis] += step;
    return beside[axis] >= 0 && beside[axis] < dimension && chunk.voxels.at(cellIndex(dimension, beside.x, beside.y, beside.z)) == Material.none;
}

bool touchesAir(const(Chunk)* chunk, ubyte dimension, Vec3!int cell) {
    size_t axis = 0;
    while (axis < 3 && !isAirBeside(chunk, dimension, cell, axis, -1) && !isAirBeside(chunk, dimension, cell, axis, 1)) {
        axis += 1;
    }
    return axis < 3;
}

ExitStatus printSurfaceCensus(ref const Worlds worlds, FILE* output, float radius, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    if (!problem.isPresent) {
        graph.generateWorld(radius);
        size_t[MOST_MATERIALS] counts;
        foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
            const(Chunk)* chunk = graph.chunks.at(ChunkSlot.fromIndex(index));
            if (chunk.state == ChunkState.populated && !chunk.voxels.isUniform()) {
                foreach (x; 0 .. dimension) {
                    foreach (y; 0 .. dimension) {
                        foreach (z; 0 .. dimension) {
                            Material material = chunk.voxels.at(cellIndex(dimension, x, y, z));
                            if (material != Material.none && touchesAir(chunk, dimension, Vec3!int(x, y, z))) {
                                counts[material.id] += 1;
                            }
                        }
                    }
                }
            }
        }
        printCounts(output, graph.materials().names.slice(), counts[1 .. graph.materials().materialCount()], 1);
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent);
}
