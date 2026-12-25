module app.worldcheck;

import core.stdc.math : coshf;
import core.stdc.stdio : FILE, fprintf;
import core.stdc.stdlib : free, malloc;
import base.array : Array;
import base.clock : nowMilliseconds;
import base.murmur : Hash128, murmurHash3;
import client.arguments : ExitStatus, exitStatus;
import client.arrivals : populateChunk, resolveMaterials;
import client.growing : collectWaitingGrowth, growthProblem, placeWorldStructure;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import client.tasks : GenKind;
import common.graph : Graph, NodeId;
import common.material : MaterialTable = Materials, materialCount, nameHashOf;
import common.node : Chunk, ChunkSlot, ChunkState, Materials, Voxels, cellIndex;
import common.position : Position;
import common.traversal : NearbyNode, NearbyScratch;
import common.worldgen.generation : ChunkParams, GeneratedVoxels, Worldgen;
import common.worldgen.structure : SiteFrame, forwarded, moveToLevel, sitePlacement, turnSite;
import contract.material : MOST_MATERIALS, Material;
import contract.site : Turn;
import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, cubeCenter;
import geometry.lorentz : Point;

enum uint DRIVE_NEARBY_VERSION = 1;
enum double DRIVE_BUDGET_MILLISECONDS = 5.0;
enum size_t HASH_HEADER_BYTES = 2;
enum float STRUCTURE_DUMP_RADIUS = 4.5f;
enum int DEEP_EDGES = 8;
enum float DEEP_RADIUS = 1.0f;

struct ContentHashes {
    Hash128 materials;
    Hash128 occupancy;

    static ContentHashes fromVoxels(ref const MaterialTable table, Corner corner, const Voxels voxels, ubyte dimension) {
        size_t cells = cast(size_t) dimension * dimension * dimension;
        ubyte* materialBytes = cast(ubyte*) malloc(HASH_HEADER_BYTES + cells * ulong.sizeof);
        ubyte* occupancy = cast(ubyte*) malloc(HASH_HEADER_BYTES + cells);
        ulong* materials = cast(ulong*)(materialBytes + HASH_HEADER_BYTES);
        materialBytes[0] = corner;
        materialBytes[1] = dimension;
        occupancy[0] = corner;
        occupancy[1] = dimension;
        size_t cell = 0;
        foreach (x; 0 .. dimension) {
            foreach (y; 0 .. dimension) {
                foreach (z; 0 .. dimension) {
                    Material material = voxels.at(cellIndex(dimension, x, y, z));
                    materials[cell] = table.nameHashOf(material);
                    occupancy[HASH_HEADER_BYTES + cell] = 0;
                    if (material != Material.none) {
                        occupancy[HASH_HEADER_BYTES + cell] = 1;
                    }
                    cell += 1;
                }
            }
        }
        ContentHashes result = ContentHashes(murmurHash3(materialBytes[0 .. HASH_HEADER_BYTES + cells * ulong.sizeof]), murmurHash3(occupancy[0 .. HASH_HEADER_BYTES + cells]));
        free(materialBytes);
        free(occupancy);
        return result;
    }
}

struct WorldDigest {
    Hash128 materials;
    Hash128 occupancy;
    size_t populated;

    static WorldDigest fromGraph(ref const Graph graph) {
        WorldDigest digest;
        foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
            ChunkSlot slot = ChunkSlot.fromIndex(index);
            const(Chunk)* chunk = graph.chunks.at(slot);
            if (chunk.state == ChunkState.populated) {
                digest.add(ContentHashes.fromVoxels(graph.materials, slot.corner, chunk.voxels, graph.layout.dimension));
            }
        }
        return digest;
    }

    void add(ContentHashes hashes) {
        materials.first += hashes.materials.first;
        materials.second += hashes.materials.second;
        occupancy.first += hashes.occupancy.first;
        occupancy.second += hashes.occupancy.second;
        populated += 1;
    }

    void print(FILE* output, string label) const {
        fprintf(output, "%.*s populated=%zu materials ", cast(int) label.length, label.ptr, populated);
        printHash(output, materials);
        fprintf(output, " occupancy ");
        printHash(output, occupancy);
        fprintf(output, "\n");
    }
}

struct ChunkPass {
    double paramsMs = 0;
    double voxelsMs = 0;
    double denseMs = 0;
    double populateMs = 0;
    uint generated;
    uint solid;
    uint deferred;

    void generate(ref Graph graph, const(NearbyNode)[] nearby, Point!float start, float radius) {
        float threshold = coshf(radius + CUBE_RADIUS);
        foreach (nearbyNode; nearby) {
            foreach (cornerIndex; 0 .. CORNER_COUNT) {
                Corner corner = cast(Corner) cornerIndex;
                ChunkSlot slot = ChunkSlot(nearbyNode.slot, corner);
                Point!float chunkCenter = nearbyNode.transform * corner.cubeCenter;
                if (graph.chunks.at(slot).state == ChunkState.fresh && !(start.coshDistance(chunkCenter) > threshold)) {
                    generateChunk(graph, slot);
                }
            }
        }
    }

    void generateChunk(ref Graph graph, ChunkSlot slot) {
        double t0 = nowMilliseconds();
        ChunkParams params = ChunkParams.make(graph.view, slot.slot, slot.corner);
        graph.chunks.writable(slot).predicted = params.predictOccupancy();
        double t1 = nowMilliseconds();
        GeneratedVoxels result = params.generateVoxels();
        params.release();
        double t2 = nowMilliseconds();
        graph.populateChunk(slot, result, GenKind.fresh);
        double t3 = nowMilliseconds();
        paramsMs += t1 - t0;
        voxelsMs += t2 - t1;
        populateMs += t3 - t2;
        generated += 1;
        if (result.voxels.isUniform()) {
            solid += 1;
        } else {
            denseMs += t2 - t1;
        }
        if (result.materials == Materials.deferred) {
            deferred += 1;
        }
    }
}

uint countDeferred(ref const Graph graph) {
    uint count = 0;
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        if (graph.chunks.at(ChunkSlot.fromIndex(index)).hasDeferredMaterials) {
            count += 1;
        }
    }
    return count;
}

void resolveAllMaterials(ref Graph graph) {
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        if (graph.chunks.at(ChunkSlot.fromIndex(index)).hasDeferredMaterials) {
            graph.resolveMaterials(ChunkSlot.fromIndex(index));
        }
    }
}

void generateNear(ref Graph graph, ref ChunkPass pass, Position center, float radius) {
    NearbyScratch scratch;
    NearbyNode[] nearby = scratch.collectAll(graph, center, radius);
    pass.generate(graph, nearby, center.local * Point!float.origin(), radius);
    scratch.release();
}

void generateWorld(ref Graph graph, float radius) {
    ChunkPass pass;
    graph.generateNear(pass, Position.origin(), radius);
    graph.resolveAllMaterials();
}

void generateDeep(ref Graph graph) {
    ChunkPass pass;
    SiteFrame down = graph.view.turnSite(graph.structures.blueprint.entrance.value.site, Turn.pitchDown);
    foreach (edges; 0 .. DEEP_EDGES + 1) {
        SiteFrame vertex = graph.view.moveToLevel(forwarded(down, edges), 0);
        graph.generateNear(pass, Position(graph.idAt(vertex.node), sitePlacement(vertex, graph.layout)), DEEP_RADIUS);
    }
    graph.resolveAllMaterials();
}

void printHash(FILE* output, Hash128 hash) {
    fprintf(output, "%016llx%016llx", hash.first, hash.second);
}

void printChunkLine(FILE* output, NodeId node, Corner corner, ContentHashes hashes) {
    printHash(output, node.value);
    fprintf(output, " %02u ", cast(uint) corner);
    printHash(output, hashes.materials);
    fprintf(output, " ");
    printHash(output, hashes.occupancy);
    fprintf(output, "\n");
}

ExitStatus finishWorld(FILE* output, ref Graph graph) {
    StructureProblem problem = growthProblem(graph);
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent);
}

ExitStatus dumpWorld(ref const Worlds worlds, FILE* output, float radius, ubyte dimension) {
    Graph graph = defaultGraph(worlds, dimension);
    graph.generateWorld(radius);
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        ChunkSlot slot = ChunkSlot.fromIndex(index);
        const(Chunk)* chunk = graph.chunks.at(slot);
        if (chunk.state == ChunkState.populated) {
            printChunkLine(output, graph.idAt(slot.slot), slot.corner, ContentHashes.fromVoxels(worlds.loaded.materials, slot.corner, chunk.voxels, dimension));
        }
    }
    WorldDigest.fromGraph(graph).print(output, "digest");
    return finishWorld(output, graph);
}

ExitStatus printMaterialCensus(ref const Worlds worlds, FILE* output, float radius, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    if (!problem.isPresent) {
        graph.generateWorld(radius);
        size_t[MOST_MATERIALS] counts;
        foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
            const(Chunk)* chunk = graph.chunks.at(ChunkSlot.fromIndex(index));
            if (chunk.state == ChunkState.populated) {
                foreach (cell; 0 .. cast(size_t) dimension * dimension * dimension) {
                    counts[chunk.voxels.at(cell).id] += 1;
                }
            }
        }
        printCounts(output, worlds.loaded.materials.names.slice(), counts[1 .. worlds.loaded.materials.materialCount()], 1);
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent);
}

void printCounts(FILE* output, const(const(char)[])[] names, const(size_t)[] counts, uint first) {
    foreach (index, count; counts) {
        if (count > 0) {
            const(char)[] name = names[first + index];
            fprintf(output, "%.*s %zu\n", cast(int) name.length, name.ptr, count);
        }
    }
}

void printProblem(FILE* output, ref const StructureProblem problem) {
    if (problem.isPresent) {
        fprintf(output, "%s\n", problem.text.ptr);
    }
}

ExitStatus printWorldDigest(ref const Worlds worlds, FILE* output, float radius, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    if (!problem.isPresent) {
        graph.generateWorld(radius);
        WorldDigest.fromGraph(graph).print(output, "digest");
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    if (problem.isPresent) {
        return ExitStatus.failed;
    } else {
        return printDeepDigest(worlds, output, dimension, worldgen);
    }
}

ExitStatus printDeepDigest(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    if (!problem.isPresent && graph.structures.blueprint.entrance.exists) {
        graph.generateDeep();
        WorldDigest.fromGraph(graph).print(output, "deep");
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent);
}

void growWaiting(ref Graph graph, uint rounds) {
    Array!NodeId waiting;
    foreach (round; 0 .. rounds) {
        waiting.clear();
        collectWaitingGrowth(graph, waiting);
        foreach (id; waiting.slice()) {
            graph.ensureStructureAt(graph.slotOf(id).value);
        }
    }
    waiting.release();
}

double averageOf(double total, size_t count) {
    if (count > 0) {
        return total / count;
    } else {
        return 0;
    }
}

Graph defaultGraph(ref const Worlds worlds, ubyte dimension) {
    Graph graph = Graph.make(dimension, Worldgen.makeDefault(worlds.loaded.palette), &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    assert(!problem.isPresent);
    return graph;
}
