module app.checkfar;

import core.stdc.math : cos, cosh, fabs, sin, sinh, sqrt, tan;
import core.stdc.stdio : FILE, fprintf;
import core.stdc.stdlib : free, malloc;
import core.stdc.string : memcmp;
import app.checkcoarse : COARSE_MOST_ERRORS, FOOTPRINT_GENERATIONS, Residuals;
import app.checkmix : crossOf, unit, walkedFrom;
import app.worldcheck : printProblem;
import base.array : Array;
import base.clock : Deadline, nowMilliseconds;
import base.hashmap : HashMap, Present;
import base.names : textFor;
import base.numbers : higherOf, lowerOf;
import base.parallel : Executor, ParallelJob, TaskSource, WorkerPool, processorCount;
import base.vector3 : Vec3;
import client.arguments : ExitStatus, exitStatus;
import client.farfield : FarCamera, FarImage, SurfaceColors;
import client.png : writePng;
import client.growing : growthProblem, placeWorldStructure;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import common.color : linearToSrgb;
import common.graph : Graph;
import common.position : Position;
import common.view : SlotKey;
import common.worldgen.climate : Climate, reliefBound;
import common.worldgen.farmap : CellBatch, CellInput, CellShape, FarMap, FarMoments, Filling, GenerationVariances, GroundFrame, LandMap, MOST_CELL_DEPTH, MOST_TABLED_GENERATIONS, NOT_DRAWN, NO_PARENT, Refined, apartOf, cellInputOf, cellMoments, cellMomentsJob, coveringCells, groundFrameOf, momentsByDepth, sampleAzimuth, startRootLandMap;
import common.worldgen.generation : Worldgen;
import common.worldgen.horospheres : ROOT, ensureGroundNode, ensureGrounds, undersideOf;
import common.worldgen.palette : Drift;
import common.worldgen.plane : Plane;
import common.worldgen.structure : isBeyond;
import geometry.lorentz : Motion, Vec4;
import plugins.turtle.turtle : PI;

enum double HALF_FIELD_RADIANS = 45 * PI / 180;
enum uint FAR_WIDTH = 640;
enum uint FAR_HEIGHT = 360;
enum double FAR_PITCH_DEGREES = 20;

ExitStatus writeFarImage(ref const Worlds worlds, FILE* output, const(char)* path, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    bool written = false;
    if (!problem.isPresent && !graph.structures.blueprint.shell.exists) {
        fprintf(output, "far-image: this world declares no shell\n");
    } else if (!problem.isPresent) {
        SurfaceColors surfaces = SurfaceColors.make(graph.materials());
        double pitch = FAR_PITCH_DEGREES * PI / 180;
        Motion!double turned = Motion!double.identity();
        turned.m.c[1][1] = cos(pitch);
        turned.m.c[1][2] = -sin(pitch);
        turned.m.c[2][1] = sin(pitch);
        turned.m.c[2][2] = cos(pitch);
        double halfTangentY = tan(HALF_FIELD_RADIANS);
        FarCamera view = FarCamera(turned, halfTangentY * FAR_WIDTH / FAR_HEIGHT, halfTangentY, FAR_WIDTH, FAR_HEIGHT);
        FarImage image;
        image.render(graph.structures.blueprint.shell, surfaces, view);
        ubyte[] rgba = (cast(ubyte*) malloc(cast(size_t) FAR_WIDTH * FAR_HEIGHT * 4))[0 .. cast(size_t) FAR_WIDTH * FAR_HEIGHT * 4];
        foreach (pixel; 0 .. cast(size_t) FAR_WIDTH * FAR_HEIGHT) {
            foreach (channel; 0 .. 3) {
                rgba[pixel * 4 + channel] = cast(ubyte)(linearToSrgb(image.pixels.ptr[pixel * 4 + channel]) * 255 + 0.5f);
            }
            rgba[pixel * 4 + 3] = 255;
        }
        written = writePng(path, FAR_WIDTH, FAR_HEIGHT, rgba);
        free(rgba.ptr);
        image.release();
        surfaces.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && written);
}

enum uint FAR_MAP_RINGS = 5;
immutable uint[2] FAR_MAP_CELL_RINGS = [2, 3];

ExitStatus checkFarMap(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    bool fitting = true;
    if (!problem.isPresent) {
        FarMap map;
        double started = nowMilliseconds();
        map.build(graph, FAR_MAP_RINGS, FOOTPRINT_GENERATIONS);
        double built = nowMilliseconds() - started;
        Array!FarMoments actual;
        actual.resize(map.nodes.length);
        foreach (index, ref node; map.nodes.slice()) {
            Climate climate = graph.view.ensureState(node.slot).climate.climate(graph.palette());
            double relief = climate.relief;
            double underside = undersideOf(graph.view.ensureGrounds(node.slot).items[0].crust, climate);
            actual.ptr[index] = FarMoments(relief, relief * relief, underside, underside * underside, 1);
        }
        foreach_reverse (index; 1 .. map.nodes.length) {
            actual.ptr[map.nodes.ptr[index].parent].add(actual.ptr[index]);
        }
        fprintf(output, "check-far-map: %zu ground nodes within %u ring steps of the anchor, %u generations coarse, built in %.0f ms (%.3f ms a node); each cell is a node's subtree in the ring tree, its moments summed from its nodes' conditional moments\n", map.nodes.length, FAR_MAP_RINGS, FOOTPRINT_GENERATIONS, built, built / map.nodes.length);
        foreach (cellRing; FAR_MAP_CELL_RINGS) {
            Residuals reliefOffsets;
            Residuals reliefSquares;
            Residuals undersideOffsets;
            Residuals undersideSquares;
            double nodes = 0;
            foreach (index, ref node; map.nodes.slice()) {
                if (node.ring == cellRing) {
                    FarMoments seen = actual.ptr[index];
                    reliefOffsets.add(seen.meanRelief() - node.cell.meanRelief());
                    reliefSquares.add(seen.reliefSquare / seen.nodes - node.cell.reliefSquare / node.cell.nodes);
                    undersideOffsets.add(seen.meanUnderside() - node.cell.meanUnderside());
                    undersideSquares.add(seen.undersideSquare / seen.nodes - node.cell.undersideSquare / node.cell.nodes);
                    nodes += node.cell.nodes;
                }
            }
            uint descending = 0;
            uint members = 0;
            foreach (index, ref node; map.nodes.slice()) {
                uint root = cast(uint) index;
                while (root != NO_PARENT && map.nodes.ptr[root].ring > cellRing) {
                    root = map.nodes.ptr[root].parent;
                }
                if (root != NO_PARENT && map.nodes.ptr[root].ring == cellRing && root != index) {
                    members += 1;
                    if (graph.view.isBeyond(node.slot, map.nodes.ptr[root].slot)) {
                        descending += 1;
                    }
                }
            }
            fprintf(output, "cells rooted at ring %u: %u of %u members (%.3f) descend from their cell's root in the ancestry graph\n", cellRing, descending, members, cast(double) descending / members);
            double[MOST_CELL_DEPTH][MOST_CELL_DEPTH] byRingAndDepth = 0;
            uint cells = 0;
            foreach (index, ref node; map.nodes.slice()) {
                if (node.ring == cellRing) {
                    cells += 1;
                }
                uint root = cast(uint) index;
                while (root != NO_PARENT && map.nodes.ptr[root].ring > cellRing) {
                    root = map.nodes.ptr[root].parent;
                }
                if (root != NO_PARENT && map.nodes.ptr[root].ring == cellRing) {
                    uint ringOffset = node.ring - cellRing;
                    uint depthOffset = lowerOf(graph.depthOf(node.slot) - graph.depthOf(map.nodes.ptr[root].slot), MOST_CELL_DEPTH - 1);
                    byRingAndDepth[ringOffset][depthOffset] += 1;
                }
            }
            foreach (ringOffset; 0 .. FAR_MAP_RINGS - cellRing + 1) {
                fprintf(output, "  members per cell %u rings out, by lineage depth below the root:", ringOffset);
                foreach (depthOffset; 0 .. MOST_CELL_DEPTH) {
                    if (byRingAndDepth[ringOffset][depthOffset] > 0) {
                        fprintf(output, " %u: %.2f", depthOffset, byRingAndDepth[ringOffset][depthOffset] / cells);
                    }
                }
                fprintf(output, "\n");
            }
            GenerationVariances table = GenerationVariances.measured(graph.view, map.nodes.slice());
            Residuals rootReliefOffsets;
            Residuals rootReliefSquares;
            Residuals rootUndersideOffsets;
            foreach (index, ref node; map.nodes.slice()) {
                if (node.ring == cellRing) {
                    double[MOST_CELL_DEPTH] atDepth = 0;
                    foreach (memberIndex, ref member; map.nodes.slice()) {
                        uint root = cast(uint) memberIndex;
                        while (root != NO_PARENT && map.nodes.ptr[root].ring > cellRing) {
                            root = map.nodes.ptr[root].parent;
                        }
                        if (root == index) {
                            atDepth[lowerOf(graph.depthOf(member.slot) - graph.depthOf(node.slot), MOST_CELL_DEPTH - 1)] += 1;
                        }
                    }
                    FarMoments predicted = momentsByDepth(graph.view, table, node.slot, atDepth[]);
                    FarMoments seen = actual.ptr[index];
                    rootReliefOffsets.add(seen.meanRelief() - predicted.meanRelief());
                    rootReliefSquares.add(seen.reliefSquare / seen.nodes - predicted.reliefSquare / predicted.nodes);
                    rootUndersideOffsets.add(seen.meanUnderside() - predicted.meanUnderside());
                }
            }
            if (!(fabs(rootReliefOffsets.mean()) <= COARSE_MOST_ERRORS * rootReliefOffsets.meanError()) || !(fabs(rootReliefSquares.mean()) <= COARSE_MOST_ERRORS * rootReliefSquares.meanError()) || !(fabs(rootUndersideOffsets.mean()) <= COARSE_MOST_ERRORS * rootUndersideOffsets.meanError())) {
                fitting = false;
            }
            fprintf(output, "cells rooted at ring %u predicted from the root alone (its known climate, variance from the generator's measured innovation variance at each member's depth below it): relief mean offset %+.4f (%.2f standard errors), mean square offset %+.4f (%.2f); underside mean offset %+.4f (%.2f)\n", cellRing, rootReliefOffsets.mean(), rootReliefOffsets.mean() / rootReliefOffsets.meanError(), rootReliefSquares.mean(), rootReliefSquares.mean() / rootReliefSquares.meanError(), rootUndersideOffsets.mean(), rootUndersideOffsets.mean() / rootUndersideOffsets.meanError());
            bool matched = fabs(reliefOffsets.mean()) <= COARSE_MOST_ERRORS * reliefOffsets.meanError() && fabs(reliefSquares.mean()) <= COARSE_MOST_ERRORS * reliefSquares.meanError() && fabs(undersideOffsets.mean()) <= COARSE_MOST_ERRORS * undersideOffsets.meanError() && fabs(undersideSquares.mean()) <= COARSE_MOST_ERRORS * undersideSquares.meanError();
            if (!matched) {
                fitting = false;
            }
            fprintf(output, "cells rooted at ring %u: %u cells of %.1f nodes on average; relief mean offset %+.4f (%.2f standard errors), mean square offset %+.4f (%.2f); underside mean offset %+.4f (%.2f), mean square offset %+.4f (%.2f)%s\n", cellRing, reliefOffsets.count, nodes / reliefOffsets.count, reliefOffsets.mean(), reliefOffsets.mean() / reliefOffsets.meanError(), reliefSquares.mean(), reliefSquares.mean() / reliefSquares.meanError(), undersideOffsets.mean(), undersideOffsets.mean() / undersideOffsets.meanError(), undersideSquares.mean(), undersideSquares.mean() / undersideSquares.meanError(), textFor(matched, "", " FAILS"));
        }
        CellShape shape = CellShape.measured(map, graph.view, FAR_MAP_CELL_RINGS[0]);
        GenerationVariances variances = GenerationVariances.measured(graph.view, map.nodes.slice());
        uint predictedRing = FAR_MAP_CELL_RINGS[1];
        double[MOST_CELL_DEPTH] spanned = shape.spanning(FAR_MAP_RINGS - predictedRing);
        Residuals shapeReliefOffsets;
        Residuals shapeReliefSquares;
        Residuals shapeUndersideOffsets;
        Residuals countOffsets;
        foreach (index, ref node; map.nodes.slice()) {
            if (node.ring == predictedRing) {
                FarMoments predicted = momentsByDepth(graph.view, variances, node.slot, spanned[]);
                FarMoments seen = actual.ptr[index];
                shapeReliefOffsets.add(seen.meanRelief() - predicted.meanRelief());
                shapeReliefSquares.add(seen.reliefSquare / seen.nodes - predicted.reliefSquare / predicted.nodes);
                shapeUndersideOffsets.add(seen.meanUnderside() - predicted.meanUnderside());
                countOffsets.add(seen.nodes - predicted.nodes);
            }
        }
        bool shaped = fabs(shapeReliefOffsets.mean()) <= COARSE_MOST_ERRORS * shapeReliefOffsets.meanError() && fabs(shapeReliefSquares.mean()) <= COARSE_MOST_ERRORS * shapeReliefSquares.meanError() && fabs(shapeUndersideOffsets.mean()) <= COARSE_MOST_ERRORS * shapeUndersideOffsets.meanError();
        if (!shaped) {
            fitting = false;
        }
        fprintf(output, "cells rooted at ring %u predicted with no member enumerated (the root's known climate and the members by ring and depth measured on cells rooted at ring %u): members %+.2f a cell (spread %.2f); relief mean offset %+.4f (%.2f standard errors), mean square offset %+.4f (%.2f); underside mean offset %+.4f (%.2f)%s\n", predictedRing, FAR_MAP_CELL_RINGS[0], countOffsets.mean(), sqrt(countOffsets.meanSquare()), shapeReliefOffsets.mean(), shapeReliefOffsets.mean() / shapeReliefOffsets.meanError(), shapeReliefSquares.mean(), shapeReliefSquares.mean() / shapeReliefSquares.meanError(), shapeUndersideOffsets.mean(), shapeUndersideOffsets.mean() / shapeUndersideOffsets.meanError(), textFor(shaped, "", " FAILS"));
        actual.release();
        map.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && fitting);
}

enum uint REFINED_RINGS = 8;
enum double REFINED_HALF_FIELD_DEGREES = 45;
enum uint REFINED_PIXELS_TALL = 2160;
enum uint REFINED_PIXELS_WIDE = 3840;

bool takesNothing(void* context, uint worker) {
    return false;
}

ExitStatus checkFarRefinement(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    bool matching = true;
    if (!problem.isPresent) {
        FarMap map;
        double started = nowMilliseconds();
        map.build(graph, REFINED_RINGS, FOOTPRINT_GENERATIONS, Filling.structure);
        double built = nowMilliseconds() - started;
        GenerationVariances table = GenerationVariances.measured(graph.view, map.nodes.slice());
        double farthest = 0;
        double[REFINED_RINGS + 1] ringFarthest = 0;
        foreach (ref node; map.nodes.slice()) {
            double apart = apartOf(map.nodes.ptr[0].at, node.at);
            farthest = higherOf(farthest, apart);
            ringFarthest[node.ring] = higherOf(ringFarthest[node.ring], apart);
        }
        fprintf(output, "distance from the eye to the farthest node %.3f; farthest by ring:", farthest);
        foreach (ring, apart; ringFarthest) {
            fprintf(output, " %zu: %.2f", ring, apart);
        }
        fprintf(output, "\n");
        double pixelAngle = 2 * tan(REFINED_HALF_FIELD_DEGREES * PI / 180) / REFINED_PIXELS_TALL;
        started = nowMilliseconds();
        Refined refined = map.refine(graph.view, table, map.nodes.ptr[0].at, pixelAngle);
        double refining = nowMilliseconds() - started;
        fprintf(output, "check-far-refinement: %zu ground nodes within %u ring steps (structure built in %.0f ms, mean ring step %.3f); from the anchor's ground node, a cell is expanded while its unresolved relief's standard deviation over sinh of its nearest distance exceeds half a pixel of a %u-tall 90 degree view\n", map.nodes.length, REFINED_RINGS, built, map.meanRingStep(), REFINED_PIXELS_TALL);
        fprintf(output, "cells drawn %u (%u expanded) in %.0f ms, against %zu nodes (%.4f of them) and %u pixels (%.5f a pixel)\n", refined.cells, refined.expanded, refining, map.nodes.length, cast(double) refined.cells / map.nodes.length, REFINED_PIXELS_TALL * REFINED_PIXELS_WIDE, cast(double) refined.cells / (REFINED_PIXELS_TALL * REFINED_PIXELS_WIDE));
        CellShape shape = CellShape.measured(map, graph.view, 1);
        Array!CellInput inputs;
        started = nowMilliseconds();
        foreach (cell; refined.drawn.slice()) {
            double[MOST_CELL_DEPTH] atDepth = shape.spanning(cell.span);
            if (cell.span == 0) {
                atDepth[] = 0;
                atDepth[0] = 1;
            }
            inputs.append(cellInputOf(graph.view, map.nodes.ptr[cell.node].slot, atDepth[]));
        }
        double gathered = nowMilliseconds() - started;
        Array!FarMoments alone;
        alone.resize(inputs.length);
        started = nowMilliseconds();
        foreach (index, ref input; inputs.slice()) {
            alone.ptr[index] = cellMoments(input, table);
        }
        double serial = nowMilliseconds() - started;
        Array!FarMoments pooled;
        pooled.resize(inputs.length);
        uint helpers = cast(uint) higherOf(processorCount() - 1, 0L);
        WorkerPool* pool = WorkerPool.make(helpers, TaskSource(&takesNothing, null));
        CellBatch batch = CellBatch(inputs.slice(), pooled.slice(), &table);
        ParallelJob job = ParallelJob(&cellMomentsJob, &batch, Deadline.init, inputs.length);
        started = nowMilliseconds();
        Executor(pool).run(&job);
        double parallel = nowMilliseconds() - started;
        pool.release();
        free(pool);
        uint differing = 0;
        foreach (index; 0 .. inputs.length) {
            if (memcmp(&alone.ptr[index], &pooled.ptr[index], FarMoments.sizeof) != 0) {
                differing += 1;
            }
        }
        fprintf(output, "moments of the %zu drawn cells: inputs read from the graph in %.0f ms; computed on one thread in %.0f ms, on %u participants in %.0f ms; %u cells differ between the two\n", inputs.length, gathered, serial, helpers + 1, parallel, differing);
        if (differing > 0) {
            matching = false;
        }
        inputs.release();
        alone.release();
        pooled.release();
        refined.release();
        foreach (generations; 1 .. MOST_TABLED_GENERATIONS + 1) {
            fprintf(output, "  relief-driving variances at %2u generations: broad %.4f local %.4f ruggedness %.4f\n", cast(uint) generations, table.variances[generations][Drift.broad], table.variances[generations][Drift.local], table.variances[generations][Drift.ruggedness]);
        }
        map.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && matching);
}

enum uint SAMPLED_AZIMUTHS = 64;
enum double SAMPLED_STEP = 0.5;
enum double SAMPLED_FARTHEST = 13;

ExitStatus checkFarSampling(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    bool matching = true;
    if (!problem.isPresent) {
        FarMap map;
        map.build(graph, REFINED_RINGS, FOOTPRINT_GENERATIONS, Filling.structure);
        GenerationVariances table = GenerationVariances.measured(graph.view, map.nodes.slice());
        double pixelAngle = 2 * tan(REFINED_HALF_FIELD_DEGREES * PI / 180) / REFINED_PIXELS_TALL;
        Refined refined = map.refine(graph.view, table, map.nodes.ptr[0].at, pixelAngle);
        CellShape shape = CellShape.measured(map, graph.view, 1);
        Array!FarMoments moments;
        foreach (cell; refined.drawn.slice()) {
            double[MOST_CELL_DEPTH] atDepth = shape.spanning(cell.span);
            if (cell.span == 0) {
                atDepth[] = 0;
                atDepth[0] = 1;
            }
            CellInput input = cellInputOf(graph.view, map.nodes.ptr[cell.node].slot, atDepth[]);
            moments.append(cellMoments(input, table));
        }
        Array!uint covering = coveringCells(map, refined);
        Plane surface = graph.view.ensureGrounds(graph.anchorSlot).items[0].surface;
        Vec4!double normal = Vec4!double([surface.up.x * cosh(surface.height), surface.up.y * cosh(surface.height), surface.up.z * cosh(surface.height), -sinh(surface.height)]);
        Vec4!double origin = Vec4!double.origin();
        double lift = sinh(surface.height);
        Vec4!double foot = Vec4!double([(origin.c[0] - lift * normal.c[0]) / cosh(surface.height), (origin.c[1] - lift * normal.c[1]) / cosh(surface.height), (origin.c[2] - lift * normal.c[2]) / cosh(surface.height), (origin.c[3] - lift * normal.c[3]) / cosh(surface.height)]);
        Motion!float atFoot = Motion!float.shiftTo(Vec4!float([cast(float) foot.c[0], cast(float) foot.c[1], cast(float) foot.c[2], cast(float) foot.c[3]]).toPoint());
        Vec4!double localNormal = atFoot.inverse().as!double() * normal;
        Vec3!double upward = unit(Vec3!double(localNormal.c[0], localNormal.c[1], localNormal.c[2]));
        Vec3!double helper = Vec3!double(1, 0, 0);
        if (fabs(upward.x) > 0.5) {
            helper = Vec3!double(0, 1, 0);
        }
        Vec3!double first = unit(crossOf(upward, helper));
        Vec3!double second = crossOf(upward, first);
        Residuals scores;
        uint sampled = 0;
        uint outside = 0;
        uint exact = 0;
        HashMap!(SlotKey, Present) grounds;
        HashMap!(SlotKey, Present) cells;
        foreach (azimuth; 0 .. SAMPLED_AZIMUTHS) {
            double turn = 2 * PI * azimuth / SAMPLED_AZIMUTHS;
            Vec4!double toward;
            toward.c[0] = cos(turn) * first.x + sin(turn) * second.x;
            toward.c[1] = cos(turn) * first.y + sin(turn) * second.y;
            toward.c[2] = cos(turn) * first.z + sin(turn) * second.z;
            for (double reach = SAMPLED_STEP; reach <= SAMPLED_FARTHEST; reach += SAMPLED_STEP) {
                Position at = graph.walkedFrom(atFoot, toward, reach);
                uint ground = graph.view.ensureGroundNode(graph.slotOf(at.node).value, ROOT);
                const(uint)* index = map.indexOf.find(graph.idAt(ground));
                sampled += 1;
                grounds.insert(SlotKey(ground), Present.init);
                if (index is null || covering.ptr[*index] == NOT_DRAWN) {
                    outside += 1;
                } else if (refined.drawn.ptr[covering.ptr[*index]].span == 0) {
                    exact += 1;
                    cells.insert(SlotKey(covering.ptr[*index]), Present.init);
                } else {
                    cells.insert(SlotKey(covering.ptr[*index]), Present.init);
                    FarMoments cell = moments.ptr[covering.ptr[*index]];
                    double actual = graph.view.ensureState(ground).climate.climate(graph.palette()).relief;
                    scores.add((actual - cell.meanRelief()) / sqrt(higherOf(cell.reliefVariance(), 1e-12)));
                }
            }
        }
        double square = scores.meanSquare();
        bool centred = fabs(scores.mean()) <= COARSE_MOST_ERRORS * scores.meanError();
        if (!centred || !(square < 1 + COARSE_MOST_ERRORS * scores.squareError())) {
            matching = false;
        }
        uint distinctGrounds = 0;
        foreach (key, present; grounds) {
            distinctGrounds += 1;
        }
        uint distinctCells = 0;
        foreach (key, present; cells) {
            distinctCells += 1;
        }
        grounds.release();
        cells.release();
        fprintf(output, "check-far-sampling: %u distinct ground nodes and %u distinct drawn cells reached; %u points in cells drawn as one known node (exact)\n", distinctGrounds, distinctCells, exact);
        fprintf(output, "check-far-sampling: %u points on geodesics along the base ground from the anchor (%u azimuths, every %.1f out to %.0f); %u fall in no drawn cell; in unexpanded cells (%u points), the ground node's relief against its covering cell's predicted relief: mean z %+.3f (%.2f standard errors), mean z squared %.3f%s\n", sampled, SAMPLED_AZIMUTHS, SAMPLED_STEP, SAMPLED_FARTHEST, outside, scores.count, scores.mean(), scores.mean() / scores.meanError(), square, textFor(centred, "", " FAILS"));
        foreach (index; 0 .. MESHED_EYES) {
            double away = MESHED_STEP * ((index + 1) / 2);
            double side = 1 - 2.0 * (index % 2);
            Position eye = graph.walkedFrom(atFoot, Vec4!double([side * first.x, side * first.y, side * first.z, 0]), away);
            if (!meshedWithinBounds(output, graph, map, covering.slice(), moments.slice(), eye, away)) {
                matching = false;
            }
        }
        covering.release();
        moments.release();
        refined.release();
        map.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && matching);
}

enum uint MESHED_EYES = 7;
enum double MESHED_STEP = 4;

bool meshedWithinBounds(FILE* output, ref Graph graph, ref const FarMap map, const(uint)[] covering, const(FarMoments)[] moments, Position eye, double away) {
    GroundFrame frame = groundFrameOf(graph, eye);
    double relief = reliefBound(graph.palette());
    uint outside = 0;
    double highest = -double.infinity;
    double lowest = double.infinity;
    LandMap land = startRootLandMap(graph, frame);
    foreach (azimuth; 0 .. land.azimuths) {
        sampleAzimuth(graph.palette(), map, covering, moments, land, azimuth);
    }
    foreach (ref texel; land.texels.slice()) {
        if (!(texel[3] >= -relief && texel[3] <= relief)) {
            outside += 1;
        }
        highest = higherOf(highest, cast(double) texel[3]);
        lowest = lowerOf(lowest, cast(double) texel[3]);
    }
    fprintf(output, "check-far-sampling: land map from an eye %.0f along the ground from the anchor's foot: %zu texels, %u outside the generator's relief bound %.3f; heights %.3f to %.3f%s\n", away, land.texels.length, outside, relief, lowest, highest, textFor(outside == 0, "", " FAILS"));
    land.release();
    return outside == 0;
}
