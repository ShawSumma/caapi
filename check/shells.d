module check.shells;

import core.stdc.math : acosh, ceil, cos, fabs, sin, sqrt;
import core.stdc.stdio : FILE, fprintf;
import base.array : Array;
import base.numbers : PRECISE_PI;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import check.worldhash : printProblem;
import client.arguments : ExitStatus, exitStatus;
import client.growing : growthProblem, placeWorldStructure;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import common.graph : Graph;
import common.material : Material;
import common.node : Voxels, cellIndex;
import common.position : Position;
import common.traversal : NearbyNode, NearbyScratch;
import common.view : Foresight, GraphView, ViewSet;
import common.worldgen.generation : ChunkParams, ChunkStructure, GeneratedVoxels, Worldgen;
import common.worldgen.horospheres : chunkPointOf;
import common.worldgen.plane : cubePoint;
import common.worldgen.shell : WorldShell;
import common.worldgen.store : Membership;
import geometry.honeycomb : CORNER_COUNT, Corner, cubeToNode;
import geometry.lorentz : Motion, Point, Vec4;

enum uint SHELL_SAMPLES = 400;
enum ulong SHELL_CHECK_SALT = 0x5348_454C_434B;
enum double SHELL_MOST_DEVIATIONS = 4;

struct ShellCount {
    uint[MOST_SHELL_REGIONS] firsts;
    uint[MOST_SHELL_REGIONS] totals;
    uint outside;
    uint holes;
    uint strays;
    uint chunks;
    uint blocked;
    uint missed;
    uint nearShell;
}

enum float SHELL_CLEAR_RADIUS = 2.0f;
enum double LAST_ROLL = 1 - 1e-9;

enum size_t MOST_SHELL_REGIONS = 64;

Vec4!double anchoredCell(ref const ChunkParams params, uint x, uint y, uint z) {
    Vec3!float center = Vec3!float(params.layout.cellCenterAlong(x), params.layout.cellCenterAlong(y), params.layout.cellCenterAlong(z));
    return params.toAnchor * cubePoint(params.chunk.cubeToNode, center).v.as!double();
}

bool isHedgeAt(ref const WorldShell shell, Vec4!double point) {
    double apart = acosh(point.c[3]);
    Material least = shell.materialAt(point.c[0], point.c[1], point.c[2], apart, 0);
    Material most = shell.materialAt(point.c[0], point.c[1], point.c[2], apart, LAST_ROLL);
    return least != Material.none && most != Material.none && least != most;
}

void countShellChunk(ref const ChunkParams params, const Voxels voxels, ref ShellCount count) {
    const(WorldShell)* shell = params.shell;
    ubyte dimension = params.dimension;
    foreach (x; 0 .. dimension) {
        foreach (y; 0 .. dimension) {
            foreach (z; 0 .. dimension) {
                Vec4!double point = anchoredCell(params, x, y, z);
                Material material = voxels.at(cellIndex(dimension, x, y, z));
                double apart = acosh(point.c[3]);
                Material least = shell.materialAt(point.c[0], point.c[1], point.c[2], apart, 0);
                Material most = shell.materialAt(point.c[0], point.c[1], point.c[2], apart, LAST_ROLL);
                if (least == Material.none) {
                    if (material != Material.none) {
                        count.outside += 1;
                    }
                } else if (most == Material.none) {
                    if (material != Material.none && material != least) {
                        count.strays += 1;
                    }
                } else if (least == most) {
                    if (material == Material.none) {
                        count.holes += 1;
                    } else if (material != least) {
                        count.strays += 1;
                    }
                } else {
                    uint region = shell.regionOf(point.c[0], point.c[1], point.c[2]);
                    if (material == shell.regions.ptr[region].first) {
                        count.firsts[region] += 1;
                        count.totals[region] += 1;
                    } else if (material == shell.regions.ptr[region].second) {
                        count.totals[region] += 1;
                    } else if (material == Material.none) {
                        count.holes += 1;
                    } else {
                        count.strays += 1;
                    }
                }
            }
        }
    }
}

ExitStatus checkShell(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    bool fitting = true;
    ShellCount count;
    if (!problem.isPresent && !graph.structures.blueprint.shell.exists) {
        fprintf(output, "check-shell: this world declares no shell\n");
        fitting = false;
    } else if (!problem.isPresent) {
        const(WorldShell)* shell = &graph.structures.blueprint.shell;
        assert(shell.regions.length <= MOST_SHELL_REGIONS);
        NearbyScratch near;
        NearbyNode[] around = near.collectAll(graph, Position(graph.idAt(graph.anchorSlot), Motion!float.identity()), SHELL_CLEAR_RADIUS);
        uint nearChunks = 0;
        foreach (node; around) {
            graph.ensureStructureAt(node.slot);
            foreach (index; 0 .. CORNER_COUNT) {
                ChunkParams params = ChunkParams.make(graph.view, node.slot, cast(Corner) index);
                if (params.shell !is null) {
                    count.nearShell += 1;
                }
                params.release();
                nearChunks += 1;
            }
        }
        fprintf(output, "check-shell within %.1f of the centre: %u chunks, %u meeting the shell\n", cast(double) SHELL_CLEAR_RADIUS, nearChunks, count.nearShell);
        near.release();
        SplitMix draw = SplitMix(SHELL_CHECK_SALT);
        double depth = shell.radius - shell.hedgeHeight * shell.cell / 2;
        Array!Position targets;
        foreach (sample; 0 .. SHELL_SAMPLES) {
            double height = 2 * draw.unit() - 1;
            double turn = 2 * PRECISE_PI * draw.unit();
            double across = sqrt(1 - height * height);
            uint steps = cast(uint) ceil(depth);
            double step = depth / steps;
            Motion!float boost = Motion!float.shift(Vec3!float(cast(float)(step * across * cos(turn)), cast(float)(step * height), cast(float)(step * across * sin(turn))));
            Position at = Position(graph.idAt(graph.anchorSlot), Motion!float.identity());
            foreach (taken; 0 .. steps) {
                at = graph.ensureNormalized(Position(at.node, (at.local * boost).orthonormalized()));
            }
            targets.append(at);
        }
        graph.threadViews.begin(graph, ViewSet.graph, 1, Foresight.provisional);
        GraphView* view = &graph.threadViews[0];
        foreach (sample, at; targets.slice()) {
            uint slot = view.slotOf(at.node).value;
            Corner corner = chunkPointOf(at.local * Point!float.origin()).corner;
            ChunkParams params = ChunkParams.made(*view, slot, corner, ChunkStructure(null, Membership.outside));
            if (view.isBlocked) {
                view.forget();
                count.blocked += 1;
            } else if (params.shell is null) {
                count.missed += 1;
            } else {
                GeneratedVoxels generated = params.generateVoxels();
                countShellChunk(params, generated.voxels, count);
                generated.voxels.release();
                count.chunks += 1;
            }
            params.release();
        }
        graph.threadViews.finish(graph);
        targets.release();
        foreach (index, ref region; shell.regions.slice()) {
            uint total = count.totals[index];
            double deviation = 0;
            if (total > 0 && region.share > 0 && region.share < 1) {
                double expected = total * region.share;
                deviation = (count.firsts[index] - expected) / sqrt(expected * (1 - region.share));
            } else if (total > 0 && (count.firsts[index] != cast(uint)(total * region.share))) {
                deviation = double.infinity;
            }
            if (fabs(deviation) > SHELL_MOST_DEVIATIONS) {
                fitting = false;
            }
            double observed = 0;
            if (total > 0) {
                observed = cast(double) count.firsts[index] / total;
            }
            fprintf(output, "shell region %2zu share %.2f cells %7u first %7u (%.4f) deviation %+.2f\n", index, region.share, total, count.firsts[index], observed, deviation);
        }
        fprintf(output, "check-shell chunks=%u blocked=%u off the band=%u material outside the band=%u empty inside it=%u foreign=%u\n", count.chunks, count.blocked, count.missed, count.outside, count.holes, count.strays);
        if (count.outside > 0 || count.holes > 0 || count.strays > 0 || count.missed > 0 || count.nearShell > 0 || count.chunks == 0) {
            fitting = false;
        }
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && fitting);
}
