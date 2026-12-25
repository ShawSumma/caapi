module app.checkmix;

import core.stdc.math : ceil, cos, fabs, sin, sqrt;
import core.stdc.stdio : FILE, fprintf;
import app.worldcheck : printProblem;
import base.array : Array;
import base.numbers : higherOf;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import client.arguments : ExitStatus, exitStatus;
import client.growing : growthProblem, placeWorldStructure;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import common.graph : Graph;
import common.position : Position;
import common.view : Foresight, GraphView, ViewSet;
import common.worldgen.aggregate : MaterialMix, shellMix;
import common.worldgen.generation : ChunkParams, ChunkStructure, GeneratedVoxels, Worldgen;
import common.worldgen.horospheres : chunkPointOf;
import common.worldgen.shell : WorldShell;
import common.worldgen.store : Membership;
import contract.material : Material;
import geometry.honeycomb : Corner;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.turtle.turtle : PI;

enum uint MIX_FOOTPRINTS = 8;
enum double MIX_HALF_ANGLE = 0.15;
immutable uint[2] MIX_GRIDS = [64, 8];
enum uint MIX_CHUNKS = 640;
enum ulong MIX_SALT = 0x4D49_5843_484B;
enum double MIX_MOST_ERRORS = 4;

struct Cone {
    Vec3!double center;
    Vec3!double side;
    Vec3!double up;
    double cosine;

    static Cone around(Vec3!double toward, double halfAngle) {
        Vec3!double center = unit(toward);
        Vec3!double helper = Vec3!double(1, 0, 0);
        if (center.x * center.x > 0.5) {
            helper = Vec3!double(0, 1, 0);
        }
        Vec3!double side = unit(crossOf(center, helper));
        return Cone(center, side, crossOf(center, side), cos(halfAngle));
    }

    Vec4!double toward(double coneCosine, double turn) const {
        double sine = sqrt(1 - coneCosine * coneCosine);
        Vec4!double made;
        made.c[0] = coneCosine * center.x + sine * (cos(turn) * side.x + sin(turn) * up.x);
        made.c[1] = coneCosine * center.y + sine * (cos(turn) * side.y + sin(turn) * up.y);
        made.c[2] = coneCosine * center.z + sine * (cos(turn) * side.z + sin(turn) * up.z);
        made.c[3] = 0;
        return made;
    }
}

Vec3!double unit(Vec3!double v) {
    double length = sqrt(v.x * v.x + v.y * v.y + v.z * v.z);
    return Vec3!double(v.x / length, v.y / length, v.z / length);
}

Vec3!double crossOf(Vec3!double a, Vec3!double b) {
    return Vec3!double(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);
}

MaterialMix predictedMix(ref const WorldShell shell, ref const Cone cone, uint grid) {
    Array!(Vec4!double) towards;
    if (grid == 1) {
        towards.append(cone.toward(1, 0));
    } else {
        foreach (row; 0 .. grid) {
            double coneCosine = 1 - (row + 0.5) / grid * (1 - cone.cosine);
            foreach (column; 0 .. grid) {
                towards.append(cone.toward(coneCosine, 2 * PI * (column + 0.5) / grid));
            }
        }
    }
    MaterialMix mix = shellMix(shell, Vec4!double.origin(), towards.slice(), 2 * MIX_HALF_ANGLE / grid);
    towards.release();
    return mix;
}

Position walkedTo(ref Graph graph, Vec4!double toward, double depth) {
    return graph.walkedFrom(Motion!float.identity(), toward, depth);
}

Position walkedFrom(ref Graph graph, Motion!float from, Vec4!double toward, double depth) {
    uint steps = cast(uint) ceil(depth);
    double step = depth / steps;
    Motion!float boost = Motion!float.shift(Vec3!float(cast(float)(step * toward.c[0]), cast(float)(step * toward.c[1]), cast(float)(step * toward.c[2])));
    Position at = Position(graph.idAt(graph.anchorSlot), from);
    foreach (taken; 0 .. steps) {
        at = graph.ensureNormalized(Position(at.node, (at.local * boost).orthonormalized()));
    }
    return at;
}

ExitStatus checkFarMix(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    bool fitting = true;
    if (!problem.isPresent && !graph.structures.blueprint.shell.exists) {
        fprintf(output, "check-far-mix: this world declares no shell\n");
        fitting = false;
    } else if (!problem.isPresent) {
        const(WorldShell)* shell = &graph.structures.blueprint.shell;
        SplitMix draw = SplitMix(MIX_SALT);
        double depth = shell.radius + shell.thickness / 2;
        foreach (footprint; 0 .. MIX_FOOTPRINTS) {
            uint first = footprint % cast(uint) shell.regions.length;
            uint second = nearestOtherRegion(*shell, first);
            const(double)[] a = shell.regions.ptr[first].direction[];
            const(double)[] b = shell.regions.ptr[second].direction[];
            Cone cone = Cone.around(Vec3!double(a[0] + b[0], a[1] + b[1], a[2] + b[2]), MIX_HALF_ANGLE);
            MaterialMix predicted = predictedMix(*shell, cone, MIX_GRIDS[0]);
            Array!Position targets;
            foreach (sample; 0 .. MIX_CHUNKS) {
                double coneCosine = 1 - draw.unit() * (1 - cone.cosine);
                targets.append(graph.walkedTo(cone.toward(coneCosine, 2 * PI * draw.unit()), depth));
            }
            Material watched = predicted.materials[0];
            foreach (index; 1 .. predicted.count) {
                if (fabs(predictedShareOf(predicted, predicted.materials[index]) - 0.5) < fabs(predictedShareOf(predicted, watched) - 0.5)) {
                    watched = predicted.materials[index];
                }
            }
            graph.threadViews.begin(graph, ViewSet.graph, 1, Foresight.provisional);
            GraphView* view = &graph.threadViews[0];
            double total = 0;
            double squares = 0;
            uint chunks = 0;
            foreach (at; targets.slice()) {
                uint slot = view.slotOf(at.node).value;
                Corner corner = chunkPointOf(at.local * Point!float.origin()).corner;
                ChunkParams params = ChunkParams.made(*view, slot, corner, ChunkStructure(null, Membership.outside));
                if (!view.isBlocked && params.shell !is null) {
                    GeneratedVoxels generated = params.generateVoxels();
                    uint watchedCells = 0;
                    uint shellCells = 0;
                    if (generated.voxels.isUniform()) {
                        if (generated.voxels.fill != Material.none) {
                            shellCells = cast(uint) dimension * dimension * dimension;
                            if (generated.voxels.fill == watched) {
                                watchedCells = shellCells;
                            }
                        }
                    } else {
                        foreach (material; generated.voxels.cells(dimension)) {
                            if (material != Material.none) {
                                shellCells += 1;
                                if (material == watched) {
                                    watchedCells += 1;
                                }
                            }
                        }
                    }
                    generated.voxels.release();
                    if (shellCells > 0) {
                        double fraction = cast(double) watchedCells / shellCells;
                        total += fraction;
                        squares += fraction * fraction;
                        chunks += 1;
                    }
                } else if (view.isBlocked) {
                    view.forget();
                }
                params.release();
            }
            graph.threadViews.finish(graph);
            targets.release();
            double mean = total / chunks;
            double spread = sqrt(higherOf(squares / chunks - mean * mean, 0.0) / chunks);
            fprintf(output, "far-mix footprint %u between regions %u and %u: watched share measured %.4f over %u chunks (standard error %.4f)\n", footprint, first, second, mean, chunks, spread);
            if (chunks == 0) {
                fitting = false;
            }
            foreach (grid; MIX_GRIDS) {
                MaterialMix gridded = predictedMix(*shell, cone, grid);
                double expected = predictedShareOf(gridded, watched);
                double error = 0;
                if (spread > 0) {
                    error = (mean - expected) / spread;
                } else if (mean != expected) {
                    error = double.infinity;
                }
                if (fabs(error) > MIX_MOST_ERRORS) {
                    fitting = false;
                }
                fprintf(output, "  predicted on a %2u-wide grid: %u kinds, watched share %.4f (%+.2f)\n", grid, gridded.count, expected, error);
            }
        }
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && fitting);
}

uint nearestOtherRegion(ref const WorldShell shell, uint from) {
    const(double)[] own = shell.regions.ptr[from].direction[];
    uint best = from;
    double most = -double.infinity;
    foreach (index, ref region; shell.regions.slice()) {
        double along = own[0] * region.direction[0] + own[1] * region.direction[1] + own[2] * region.direction[2];
        if (index != from && along > most) {
            most = along;
            best = cast(uint) index;
        }
    }
    return best;
}

double predictedShareOf(ref const MaterialMix mix, Material material) {
    return mix.shareOf(material) / mix.coverage;
}
