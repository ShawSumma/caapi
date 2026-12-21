module app.checkstructure;

import core.stdc.math : floorf;
import core.stdc.stdio : FILE, fprintf, fputc;
import app.worldcheck : ContentHashes, STRUCTURE_DUMP_RADIUS, printProblem;
import base.array : Array;
import base.clock : nowMilliseconds;
import base.hashmap : HashMap, Present;
import base.vector3 : Vec3;
import client.arguments : ExitStatus, exitStatus;
import client.growing : growthProblem, placeWorldStructure;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import common.eviction : Evictor, Unloaded;
import common.graph : Graph, NodeId;
import common.node : cellIndex;
import common.position : Position;
import common.traversal : NearbyNode, NearbyScratch;
import common.worldgen.blueprint : Blueprint, EdgeUses;
import common.worldgen.generation : ChunkParams, GeneratedVoxels, Worldgen;
import common.worldgen.horospheres : ChunkPoint, chunkPointOf;
import common.worldgen.store : dropTile;
import common.worldgen.structure : ColumnSpot, SiteFrame, altitude, columnPoint, edgeLength, forwarded, rootSite, sitePlacement, turnSite;
import contract.material : Material;
import contract.site : Turn;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT, Face;
import geometry.lorentz : Motion, Point;

enum uint SLICE_QUARTERS_AROUND = 4;
enum uint SLICE_QUARTERS_OF_FACE = 5;
enum uint FORGET_STEPS = 16;
enum uint FORGET_SIDE_STRIDE = 5;
enum float FORGET_NEAR_RADIUS = 1.0f;
enum uint FORGET_SWEEPS = 4000;

size_t countFilled(ref Graph graph, uint slot) {
    size_t filled = 0;
    foreach (cornerIndex; 0 .. CORNER_COUNT) {
        GeneratedVoxels generated = ChunkParams.make(graph.view, slot, cast(Corner) cornerIndex).generateVoxels();
        foreach (x; 0 .. graph.layout.dimension) {
            foreach (y; 0 .. graph.layout.dimension) {
                foreach (z; 0 .. graph.layout.dimension) {
                    if (generated.voxels.at(cellIndex(graph.layout.dimension, x, y, z)) != Material.none) {
                        filled += 1;
                    }
                }
            }
        }
        generated.voxels.release();
    }
    return filled;
}

ExitStatus dumpStructure(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    if (!problem.isPresent) {
        NearbyScratch scratch;
        NearbyNode[] nearby = scratch.collectAll(graph, Position(graph.idAt(graph.anchorSlot), Motion!float.identity()), STRUCTURE_DUMP_RADIUS);
        foreach (node; nearby) {
            bool needsBuilding = graph.ensureStructureAt(node.slot);
            if (needsBuilding) {
                fprintf(output, "altitude=%.3f filled=%zu\n", cast(double)(*graph.ensureState(node.slot)).altitude(), graph.countFilled(node.slot));
            }
        }
        scratch.release();
        fprintf(output, "lines=%zu brushes=%zu stops=%zu claims=%u edge=%.4f\n", graph.structures.blueprint.lines.length, graph.structures.blueprint.brushTotal(), graph.structures.blueprint.route.length, graph.structures.blueprint.claimCount, cast(double) edgeLength(graph.layout).value);
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    ExitStatus status = exitStatus(!problem.isPresent);
    graph.release();
    return status;
}

ExitStatus checkRepaint(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    uint differing = 0;
    if (!problem.isPresent) {
        NearbyScratch scratch;
        NearbyNode[] nearby = scratch.collectAll(graph, Position(graph.idAt(graph.anchorSlot), Motion!float.identity()), STRUCTURE_DUMP_RADIUS);
        Array!ulong painted;
        foreach (node; nearby) {
            bool needsBuilding = graph.ensureStructureAt(node.slot);
            if (needsBuilding) {
                painted.append(graph.hashGenerated(node.slot));
            }
        }
        size_t tiles = graph.structures.blueprint.tiles.length;
        foreach (tile; 0 .. tiles) {
            if (tile % 2 == 0) {
                graph.dropTile(cast(uint) tile);
            }
        }
        foreach (slot; 0 .. graph.slotCount) {
            graph.structures.releaseBuilding(slot);
        }
        size_t index = 0;
        foreach (node; nearby) {
            bool needsBuilding = graph.ensureStructureAt(node.slot);
            if (needsBuilding) {
                ulong repainted = graph.hashGenerated(node.slot);
                if (repainted != painted.ptr[index]) {
                    differing += 1;
                }
                index += 1;
            }
        }
        fprintf(output, "repaint structured=%zu tiles=%zu painted_again=%u differing=%u\n", painted.length, tiles, graph.structures.blueprint.restoredTiles, differing);
        painted.release();
        scratch.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && differing == 0);
}

struct StructureCounts {
    size_t lines;
    size_t edges;
    size_t pending;
    size_t tiles;

    static StructureCounts of(ref const Graph graph) {
        const(Blueprint)* blueprint = &graph.structures.blueprint;
        size_t pending = 0;
        foreach (ref const id, ref const list; graph.structures.pending) {
            pending += 1;
        }
        return StructureCounts(blueprint.lines.length - blueprint.freeLines.length, blueprint.edgeCount(), pending, blueprint.liveTiles.length + blueprint.droppedTiles.length);
    }
}

void hashStructured(ref Graph graph, const(NearbyNode)[] nearby, ref HashMap!(NodeId, ulong) hashes) {
    foreach (node; nearby) {
        bool needsBuilding = graph.ensureStructureAt(node.slot);
        if (needsBuilding) {
            hashes.insert(graph.idAt(node.slot), graph.hashGenerated(node.slot));
        }
    }
}

ExitStatus checkForget(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    uint differing = 0;
    uint forgotten = 0;
    if (!problem.isPresent) {
        NearbyScratch scratch;
        Position anchor = Position(graph.idAt(graph.anchorSlot), Motion!float.identity());
        HashMap!(NodeId, ulong) first;
        graph.hashStructured(scratch.collectAll(graph, anchor, STRUCTURE_DUMP_RADIUS), first);
        StructureCounts painted = StructureCounts.of(graph);
        uint far = graph.anchorSlot;
        foreach (step; 0 .. FORGET_STEPS) {
            uint side = step * FORGET_SIDE_STRIDE;
            while (graph.isParentFace(far, cast(Face)(side % FACE_COUNT))) {
                side += 1;
            }
            far = graph.ensureNeighborSlot(far, cast(Face)(side % FACE_COUNT));
        }
        NearbyScratch away;
        away.collectAll(graph, Position(graph.idAt(far), Motion!float.identity()), FORGET_NEAR_RADIUS);
        Evictor evictor;
        Array!Unloaded unloaded;
        double evicting = nowMilliseconds();
        foreach (_; 0 .. FORGET_SWEEPS) {
            unloaded.clear();
            evictor.sweep(graph, away, null, Point!float.origin(), unloaded, nowMilliseconds());
        }
        evicting = nowMilliseconds() - evicting;
        forgotten = evictor.forgottenTiles;
        StructureCounts left = StructureCounts.of(graph);
        EdgeUses edgeUses = graph.structures.blueprint.edgeUses();
        HashMap!(NodeId, Present) kept;
        size_t structured = 0;
        size_t keptCount = 0;
        foreach (ref const id, ref const hash; first) {
            structured += 1;
            if (graph.slotOf(id).exists) {
                kept.insert(id, Present.init);
                keptCount += 1;
            }
        }
        HashMap!(NodeId, ulong) again;
        graph.hashStructured(scratch.collectAll(graph, anchor, STRUCTURE_DUMP_RADIUS), again);
        uint missing = 0;
        uint keptDiffering = 0;
        foreach (ref const id, ref const hash; first) {
            const(ulong)* repainted = again.find(id);
            if (repainted is null) {
                missing += 1;
            } else if (*repainted != hash) {
                differing += 1;
                if (kept.find(id) !is null) {
                    keptDiffering += 1;
                }
            }
        }
        differing += missing;
        fprintf(output, "forget evicting %u nodes and %u tiles took %.0fms\n", evictor.evicted, evictor.droppedTiles, evicting);
        fprintf(output, "forget structured=%zu (%zu never evicted) forgot=%u of %u dropped tiles,lines %zu->%zu edges %zu->%zu (kept %u, used %u, unused %u) pending %zu->%zu tiles %zu->%zu, differing=%u (%u never evicted, %u missing)\n", structured, keptCount, forgotten, evictor.droppedTiles, painted.lines, left.lines, painted.edges, left.edges, edgeUses.kept, edgeUses.used, edgeUses.unused, painted.pending, left.pending, painted.tiles, left.tiles, differing, keptDiffering, missing);
        kept.release();
        first.release();
        again.release();
        unloaded.release();
        evictor.release();
        away.release();
        scratch.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && differing == 0 && forgotten > 0);
}

ExitStatus printSlices(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen, int height) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    if (!problem.isPresent) {
        SiteFrame root = rootSite(graph.anchorSlot);
        SiteFrame[2] vertices = [root, forwarded(root, 1)];
        foreach (vertex, first; vertices) {
            SiteFrame around = first;
            foreach (index; 0 .. SLICE_QUARTERS_AROUND) {
                fprintf(output, "vertex %u quarter %u\n", cast(uint) vertex, cast(uint) index);
                graph.printQuarter(output, around, height);
                around = graph.view.turnSite(around, Turn.right);
            }
        }
        SiteFrame corner = root;
        foreach (index; 0 .. SLICE_QUARTERS_OF_FACE) {
            fprintf(output, "face quarter %u\n", cast(uint) index);
            graph.printQuarter(output, corner, height);
            corner = graph.view.turnSite(forwarded(corner, 1), Turn.right);
        }
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    ExitStatus status = exitStatus(!problem.isPresent);
    graph.release();
    return status;
}

void printQuarter(ref Graph graph, FILE* output, SiteFrame quarter, int height) {
    SiteFrame tower = graph.view.turnSite(graph.view.turnSite(quarter, Turn.pitchUp), Turn.rollRight);
    int far = graph.layout.dimension - 1;
    foreach_reverse (y; 0 .. far + 1) {
        foreach (x; 0 .. far + 1) {
            char mark = '#';
            Material generated = graph.generateAt(tower, Vec3!int(x, y, height));
            if (generated == Material.none) {
                mark = '.';
            }
            fputc(mark, output);
        }
        fputc('\n', output);
    }
}

Material generateAt(ref Graph graph, SiteFrame tower, Vec3!int cell) {
    Point!float center = sitePlacement(tower, graph.layout) * columnPoint(graph.layout, ColumnSpot(cell.x + 0.5f, cell.y + 0.5f, cell.z + 0.5f));
    Position at = graph.ensureNormalized(Position(graph.idAt(tower.node), Motion!float.shiftTo(center)));
    uint slot = graph.slotOf(at.node).value;
    ChunkPoint inChunk = chunkPointOf(at.local * Point!float.origin());
    Vec3!int voxel = void;
    foreach (axis; 0 .. 3) {
        voxel[axis] = cast(int) floorf(graph.layout.cubeToGrid(inChunk.coords[axis]));
    }
    GeneratedVoxels generated = ChunkParams.make(graph.view, slot, inChunk.corner).generateVoxels();
    Material material = generated.voxels.at(cellIndex(graph.layout.dimension, voxel.x, voxel.y, voxel.z));
    generated.voxels.release();
    return material;
}

ulong hashGenerated(ref Graph graph, uint slot) {
    ulong hash = 0;
    foreach (cornerIndex; 0 .. CORNER_COUNT) {
        GeneratedVoxels generated = ChunkParams.make(graph.view, slot, cast(Corner) cornerIndex).generateVoxels();
        hash += ContentHashes.fromVoxels(graph.materials(), cast(Corner) cornerIndex, generated.voxels, graph.layout.dimension).materials.first;
        generated.voxels.release();
    }
    return hash;
}
