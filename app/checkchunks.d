module app.checkchunks;

import core.stdc.stdio : FILE, fprintf;
import app.worldcheck : ContentHashes, printProblem;
import base.hashmap : HashMap;
import base.splitmix : SplitMix;
import client.arguments : ExitStatus, exitStatus;
import client.growing : growthProblem, placeWorldStructure;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import common.graph : Graph;
import common.node : ChunkId;
import common.view : Foresight, GraphView, ViewSet;
import common.worldgen.generation : ChunkParams, ChunkStructure, GeneratedVoxels, Worldgen, generatedAt;
import common.worldgen.store : Membership;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT, Face;

enum uint VIRTUAL_WALKS = 96;
enum uint VIRTUAL_STEPS = 9;
enum ulong VIRTUAL_SALT = 0x5649_5254;

struct VirtualCount {
    uint compared;
    uint differing;
    uint structured;
    uint blocked;
}

void hashVirtualChunks(ref Graph graph, ref HashMap!(ChunkId, ulong) hashes, ref VirtualCount count) {
    graph.threadViews.begin(graph, ViewSet.graph, 1, Foresight.provisional);
    GraphView* view = &graph.threadViews[0];
    SplitMix draw = SplitMix(VIRTUAL_SALT);
    foreach (walk; 0 .. VIRTUAL_WALKS) {
        uint slot = graph.anchorSlot;
        foreach (step; 0 .. VIRTUAL_STEPS) {
            slot = (*view).ensureNeighborSlot(slot, cast(Face)(draw.next() % FACE_COUNT));
        }
        foreach (index; 0 .. CORNER_COUNT) {
            ChunkParams params = ChunkParams.made(*view, slot, cast(Corner) index, ChunkStructure(null, Membership.outside));
            if (view.isBlocked) {
                view.forget();
                count.blocked += 1;
            } else {
                GeneratedVoxels generated = params.generateVoxels();
                hashes.insert(ChunkId(view.idAt(slot), cast(Corner) index), ContentHashes.fromVoxels(graph.materials(), cast(Corner) index, generated.voxels, graph.layout.dimension).materials.first);
                generated.voxels.release();
            }
            params.release();
        }
    }
    graph.threadViews.finish(graph);
}

void compareRealChunks(ref Graph graph, ref const HashMap!(ChunkId, ulong) hashes, ref VirtualCount count) {
    SplitMix draw = SplitMix(VIRTUAL_SALT);
    foreach (walk; 0 .. VIRTUAL_WALKS) {
        uint slot = graph.anchorSlot;
        foreach (step; 0 .. VIRTUAL_STEPS) {
            slot = graph.ensureNeighborSlot(slot, cast(Face)(draw.next() % FACE_COUNT));
        }
        bool needsBuilding = graph.ensureStructureAt(slot);
        if (needsBuilding) {
            count.structured += 1;
        } else {
            foreach (index; 0 .. CORNER_COUNT) {
                const(ulong)* known = hashes.find(ChunkId(graph.idAt(slot), cast(Corner) index));
                if (known !is null) {
                    GeneratedVoxels generated = generatedAt(graph.view, slot, cast(Corner) index);
                    count.compared += 1;
                    if (ContentHashes.fromVoxels(graph.materials(), cast(Corner) index, generated.voxels, graph.layout.dimension).materials.first != *known) {
                        count.differing += 1;
                    }
                    generated.voxels.release();
                }
            }
        }
    }
}

ExitStatus checkVirtualChunks(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    VirtualCount count;
    if (!problem.isPresent) {
        HashMap!(ChunkId, ulong) hashes;
        graph.hashVirtualChunks(hashes, count);
        graph.compareRealChunks(hashes, count);
        fprintf(output, "virtual-chunks walks=%u steps=%u chunks compared=%u differing=%u, nodes needing a building (not compared)=%u, chunks blocked on a view=%u\n", VIRTUAL_WALKS, VIRTUAL_STEPS, count.compared, count.differing, count.structured, count.blocked);
        hashes.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && count.differing == 0 && count.compared > 0);
}
