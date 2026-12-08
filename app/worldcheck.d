module app.worldcheck;

import client.meshing : Lighting;
import client.tasks : GenKind;
import common.traversal : PAINT_BATCH;
import common.node : Level;
import core.stdc.math : coshf, floor, floorf, roundf;
import core.stdc.stdio : FILE, fprintf, fputc;
import core.stdc.stdlib : free, malloc;
import base.array : Array;
import base.clock : Allowance, Deadline, NANOSECONDS_PER_MILLISECOND, nowMilliseconds;
import base.hashmap : HashMap, Present;
import base.murmur : Hash128, murmurHash3;
import base.names : ENUM_NAMES;
import base.numbers : higherOf;
import base.parallel : Executor;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import client.arguments : ExitStatus, exitStatus;
import client.arrivals : populateChunk, resolveMaterials;
import client.detail : DetailSampler;
import client.meshing : Meshed, Mesher, Quad;
import client.streaming : Pacing, Streamer;
import client.structures : StructureProblem, collectWaitingGrowth, growthProblem, placeWorldStructure, probeBottom, tileCounts;
import client.world : FULL_RADIUS;
import common.eviction : Evictor, Unloaded;
import common.graph : Graph, NodeId, ParentEntry, ROOT_NODE;
import client.plugins : registry;
import common.content.content : content;
import common.material : MaterialSet, including, joined, materialCount, materialNames, nameHashOf;
import common.neighbors : needsMesh;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, Glow, Materials, Voxels, cellIndex;
import common.position : Position;
import common.traversal : NearbyNode, NearbyScratch, PAINT_MILLISECONDS;
import common.view : SlotKey;
import common.worldgen.blueprint : Blueprint, EdgeUses;
import common.worldgen.climate : Climate, openAt;
import common.worldgen.generation : ChunkParams, GeneratedVoxels, StructureWorld, Worldgen;
import common.worldgen.horospheres : ChunkPoint, CornerKey, Horosphere, HorosphereStage, Gravity, ROOT, Rise, chunkPointOf, ensureGravityAt, ensureGroundNode, ensurePeakAround, ensureRise, ensureVertexClimate;
import common.worldgen.palette : GroundDress, laidBy, palette;
import common.worldgen.store : dropTile;
import common.worldgen.structure : ColumnSpot, GROUND_RING, SiteFrame, altitude, columnPoint, edgeCells, edgeLength, ensureGroundRing,forwarded, groundSite, moveToLevel, rootSite, rootedCorner, sideAxis, siteOf, sitePlacement, turnSite;
import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, FACE_COUNT, Face, cubeCenter;
import geometry.lorentz : Motion, Point;
import plugins.api.api : HorosphereForm, MOST_MATERIALS, Material, Turn;
import app.caves : Cover, CaveCount, DEEP_CAVES, DRAIN_DEPTH_BINS, DRAIN_WOOD, DrainCount, LEAST_CAVE_CELLS, LEAST_WALKED_CELLS, MOUTH_EDGES, WALKED_CAVES, WOOD_DEPTH_EDGES, WalkCount, countDrainEdges, UPPER_CAVES, UndersideCount, countBelowUnderside, countCaves, countWalks;
import app.script : materialNamed;
import app.check : Reach, checkReach, checkUses, terrainMaterials;
import plugins.game.game : highestMiningTier;

enum uint DRIVE_NEARBY_VERSION = 1;
enum uint DRIVE_IDLE_ITERATIONS = 200;
enum double DRIVE_BUDGET_MILLISECONDS = 5.0;
enum size_t HASH_HEADER_BYTES = 2;
enum float STRUCTURE_DUMP_RADIUS = 4.5f;
enum uint SLICE_QUARTERS_AROUND = 4;
enum uint SLICE_QUARTERS_OF_FACE = 5;
enum size_t BENCH_MAP_LIVE = 2_000_000;
enum size_t BENCH_MAP_CHURN = 8_000_000;
enum size_t BENCH_MAP_LOOKUPS = 4_000_000;
enum size_t BENCH_MAP_BATCH = 1024;
enum uint FORGET_STEPS = 16;
enum uint FORGET_SIDE_STRIDE = 5;
enum float FORGET_NEAR_RADIUS = 1.0f;
enum uint FORGET_SWEEPS = 4000;
enum int DEEP_EDGES = 8;
enum uint CHECKED_GROWTH_ROUNDS = 120;
enum float DEEP_RADIUS = 1.0f;

struct ContentHashes {
    Hash128 materials;
    Hash128 occupancy;

    static ContentHashes fromVoxels(Corner corner, const Voxels voxels, ubyte dimension) {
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
                    materials[cell] = nameHashOf(material);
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
                digest.add(ContentHashes.fromVoxels(slot.corner, chunk.voxels, graph.layout.dimension));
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

ExitStatus dumpWorld(FILE* output, float radius, ubyte dimension) {
    Graph graph = defaultGraph(dimension);
    graph.generateWorld(radius);
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        ChunkSlot slot = ChunkSlot.fromIndex(index);
        const(Chunk)* chunk = graph.chunks.at(slot);
        if (chunk.state == ChunkState.populated) {
            printChunkLine(output, graph.idAt(slot.slot), slot.corner, ContentHashes.fromVoxels(slot.corner, chunk.voxels, dimension));
        }
    }
    WorldDigest.fromGraph(graph).print(output, "digest");
    return finishWorld(output, graph);
}

ExitStatus printMaterialCensus(FILE* output, float radius, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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
        printCounts(output, counts[1 .. materialCount()], 1);
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent);
}

enum uint HEIGHT_CENSUS_PATCHES = 24;
enum size_t HEIGHT_CENSUS_PATCH = 2500;
enum uint HEIGHT_CENSUS_WALK = 24;
enum ulong HEIGHT_CENSUS_SALT = 0x4845_4947_4854;
enum size_t HEIGHT_BINS = 8;
immutable float[HEIGHT_BINS - 1] RELIEF_BIN_TOPS = [-2.0f, -1.1f, -0.5f, 0.0f, 0.5f, 1.1f, 2.2f];
immutable float[HEIGHT_BINS - 1] PEAK_BIN_TOPS = [-0.5f, 0.0f, 0.1f, 0.6f, 1.5f, 2.2f, 3.0f];

size_t heightBinOf(ref const float[HEIGHT_BINS - 1] tops, float height) {
    size_t bin = 0;
    while (bin < tops.length && height >= tops[bin]) {
        bin += 1;
    }
    return bin;
}

void printBinTops(FILE* output, string label, ref const float[HEIGHT_BINS - 1] tops) {
    fprintf(output, "%-34.*s", cast(int) label.length, label.ptr);
    foreach (top; tops) {
        fprintf(output, "%8.2f", cast(double) top);
    }
    fprintf(output, "%8s\n", "above".ptr);
}

void printBinCounts(FILE* output, ref const size_t[HEIGHT_BINS] counts) {
    fprintf(output, "%-34s", "vertices".ptr);
    foreach (count; counts) {
        fprintf(output, "%8zu", count);
    }
    fprintf(output, "\n");
}

struct HeightCensus {
    size_t[HEIGHT_BINS] vertices;
    size_t[HEIGHT_BINS] peaks;
    size_t[MOST_MATERIALS][HEIGHT_BINS] surfaces;
    size_t[HEIGHT_BINS][ubyte.max] risen;

    void visit(ref Graph graph, uint slot, Corner corner) {
        Climate here = graph.view.ensureVertexClimate(slot, corner);
        size_t bin = heightBinOf(RELIEF_BIN_TOPS, here.relief);
        vertices[bin] += 1;
        Material surface = openAt(here.relief, here);
        if (surface == Material.none) {
            surface = palette.cover.slice().laidBy(here.warmth(), here.wetness, here.relief);
        }
        surfaces[bin][surface.id] += 1;
        size_t around = heightBinOf(PEAK_BIN_TOPS, graph.view.ensurePeakAround(groundSite(slot, corner, Face.first)));
        peaks[around] += 1;
        Rise rise = graph.view.ensureRise(slot, corner, ROOT);
        if (rise.kind.exists) {
            risen[rise.kind.value][around] += 1;
        }
    }

    void print(FILE* output, ref const Graph graph) const {
        fprintf(output, "height-census: heights are the root ground's relief in units; each bin starts where the one before ends\n");
        printBinTops(output, "relief at the vertex below", RELIEF_BIN_TOPS);
        printBinCounts(output, vertices);
        fprintf(output, "the surface seen from above, percent of the bin's vertices:\n");
        foreach (id; 0 .. materialCount()) {
            size_t total = 0;
            foreach (bin; 0 .. HEIGHT_BINS) {
                total += surfaces[bin][id];
            }
            if (total > 0) {
                const(char)[] name = materialNames.ptr[id];
                fprintf(output, "%-34.*s", cast(int) name.length, name.ptr);
                foreach (bin; 0 .. HEIGHT_BINS) {
                    fprintf(output, "%8.1f", 100 * averageOf(surfaces[bin][id], vertices[bin]));
                }
                fprintf(output, "\n");
            }
        }
        fprintf(output, "grounds rising from the root ground, per thousand of the bin's vertices, by the highest relief among the 8 nodes round the vertex:\n");
        printBinTops(output, "peak below", PEAK_BIN_TOPS);
        printBinCounts(output, peaks);
        foreach (index, ref kind; graph.horospheres.kinds.slice()) {
            const(char)[] name = kind.look.name;
            if (name is null) {
                name = "(no look)";
            }
            const(char)[] form = ENUM_NAMES!HorosphereForm[kind.form];
            fprintf(output, "%2zu %08x %-13.*s %-8.*s", index, kind.tag + 1, cast(int) name.length, name.ptr, cast(int) form.length, form.ptr);
            foreach (bin; 0 .. HEIGHT_BINS) {
                fprintf(output, "%8.2f", 1000 * averageOf(risen[index][bin], peaks[bin]));
            }
            fprintf(output, "\n");
        }
    }
}

uint groundAfterWalk(ref Graph graph, uint patch) {
    SplitMix draw = SplitMix(HEIGHT_CENSUS_SALT ^ patch);
    uint ground = graph.view.ensureGroundNode(graph.anchorSlot, ROOT);
    foreach (_; 0 .. HEIGHT_CENSUS_WALK) {
        uint[GROUND_RING] ring = graph.view.ensureGroundRing(ground, Face.first);
        uint start = cast(uint)(draw.next() % GROUND_RING);
        uint tried = 0;
        while (tried < GROUND_RING && graph.depthOf(ring[(start + tried) % GROUND_RING]) <= graph.depthOf(ground)) {
            tried += 1;
        }
        ground = ring[(start + tried) % GROUND_RING];
    }
    return ground;
}

void countPatch(ref Graph graph, uint first, ref HeightCensus census, ref HashMap!(CornerKey, Present) corners) {
    Array!uint grounds;
    HashMap!(SlotKey, Present) seen;
    grounds.append(first);
    seen.insert(SlotKey(first), Present.init);
    size_t head = 0;
    while (head < grounds.length) {
        uint ground = grounds.ptr[head];
        head += 1;
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            if (sideAxis(corner, Face.first) < 3) {
                uint rooted = graph.view.rootedCorner(ground, corner).key.slot;
                CornerKey key = CornerKey(graph.idAt(rooted), corner);
                if (corners.find(key) is null) {
                    corners.insert(key, Present.init);
                    census.visit(graph, rooted, corner);
                }
            }
        }
        foreach (beside; graph.view.ensureGroundRing(ground, Face.first)) {
            if (grounds.length < HEIGHT_CENSUS_PATCH && seen.find(SlotKey(beside)) is null) {
                seen.insert(SlotKey(beside), Present.init);
                grounds.append(beside);
            }
        }
    }
    grounds.release();
    seen.release();
}

ExitStatus printHeightCensus(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
    if (!problem.isPresent) {
        HeightCensus* census = cast(HeightCensus*) malloc(HeightCensus.sizeof);
        *census = HeightCensus.init;
        HashMap!(CornerKey, Present) corners;
        foreach (patch; 0 .. HEIGHT_CENSUS_PATCHES) {
            graph.countPatch(graph.groundAfterWalk(patch), *census, corners);
        }
        census.print(output, graph);
        free(census);
        corners.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent);
}

ExitStatus printCaveCensus(FILE* output, float radius, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
    if (!problem.isPresent) {
        graph.generateWorld(radius);
        foreach (band; [UPPER_CAVES, DEEP_CAVES]) {
            CaveCount count = countCaves(graph, band);
            fprintf(output, "cave-census radius=%.2f band=%.2f..%.2f edges under the ground, above the rock's underside: spaces=%zu cells=%zu largest=%zu (%.0f%% of the cells) pockets under %u cells=%zu\n", cast(double) radius, cast(double) band.top, cast(double) band.bottom, count.spaces, count.cells, count.largest, 100 * count.largestShare(), LEAST_CAVE_CELLS, count.pockets);
        }
        WalkCount walked = countWalks(graph, WALKED_CAVES, Cover.roofed);
        fprintf(output, "cave-census radius=%.2f walkable cave floor, %.2f..%.2f edges down under a roof (steps and drops of at most two blocks within the jump height, two blocks clear), counted within 1.6 units of the root: spaces of %zu cells or more=%zu cells=%zu largest=%zu (%.0f%%) second=%zu, the largest reaches %.2f edges down and has %zu cells within %.2f edges of the ground plane\n", cast(double) radius, cast(double) WALKED_CAVES.top, cast(double) WALKED_CAVES.bottom, LEAST_WALKED_CELLS, walked.spaces, walked.cells, walked.largest, 100 * walked.largestShare(), walked.second, cast(double) walked.largestDeepest, walked.largestAtMouth, cast(double) MOUTH_EDGES);
        UndersideCount below = countBelowUnderside(graph, materialNamed(DRAIN_WOOD));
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

bool touchesAir(const(Chunk)* chunk, ubyte dimension, Vec3!int cell) {
    foreach (axis; 0 .. 3) {
        foreach (step; [-1, 1]) {
            Vec3!int beside = cell;
            beside[axis] += step;
            if (beside[axis] >= 0 && beside[axis] < dimension && chunk.voxels.at(cellIndex(dimension, beside.x, beside.y, beside.z)) == Material.none) {
                return true;
            }
        }
    }
    return false;
}

ExitStatus printSurfaceCensus(FILE* output, float radius, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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
        printCounts(output, counts[1 .. materialCount()], 1);
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent);
}

void printCounts(FILE* output, const(size_t)[] counts, uint first) {
    foreach (index, count; counts) {
        if (count > 0) {
            const(char)[] name = materialNames.ptr[first + index];
            fprintf(output, "%.*s %zu\n", cast(int) name.length, name.ptr, count);
        }
    }
}

void printProblem(FILE* output, ref const StructureProblem problem) {
    if (problem.isPresent) {
        fprintf(output, "%s\n", problem.text.ptr);
    }
}

ExitStatus printWorldDigest(FILE* output, float radius, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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
        return printDeepDigest(output, dimension, worldgen);
    }
}

ExitStatus printDeepDigest(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
    if (!problem.isPresent && graph.structures.blueprint.entrance.exists) {
        graph.generateDeep();
        WorldDigest.fromGraph(graph).print(output, "deep");
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent);
}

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

ExitStatus dumpStructure(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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

enum size_t MOST_BOTTOM_SITES = 160;
enum float FOOT_SAMPLE_RADIUS = 2.5f;

MaterialSet materialsIn(const Voxels voxels, ubyte dimension) {
    MaterialSet found;
    if (voxels.isUniform()) {
        found = found.including(voxels.fill);
    } else {
        foreach (material; voxels.cells(dimension)) {
            found = found.including(material);
        }
    }
    return found;
}

MaterialSet onBottomRock(ref Graph graph) {
    MaterialSet found;
    int cells = edgeCells(graph.layout.dimension);
    SiteFrame[MOST_BOTTOM_SITES] sites;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    size_t next = 0;
    while (next < count) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        double bottom = graph.view.probeBottom(siteOf(site), ROOT);
        if (bottom < double.infinity) {
            int whole = cast(int) floor(bottom);
            SiteFrame lower = graph.view.moveToLevel(forwarded(graph.view.turnSite(site, Turn.pitchDown), whole), 0);
            Point!float point = sitePlacement(lower, graph.layout) * columnPoint(graph.layout, ColumnSpot(0, 0, cast(float)((bottom - whole) * cells)));
            Position at = graph.ensureNormalized(Position(graph.idAt(lower.node), Motion!float.shiftTo(point)));
            uint slot = graph.slotOf(at.node).value;
            foreach (corner; 0 .. CORNER_COUNT) {
                GeneratedVoxels generated = ChunkParams.make(graph.view, slot, cast(Corner) corner).generateVoxels();
                found = found.joined(materialsIn(generated.voxels, graph.layout.dimension));
                generated.voxels.release();
            }
        }
        if (count + 3 <= MOST_BOTTOM_SITES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    return found;
}

MaterialSet atDressedFeet(ref Graph graph) {
    MaterialSet found;
    size_t made = graph.horospheres.horospheres.length;
    foreach (index; 0 .. made) {
        const(Horosphere)* ground = &graph.horospheres.horospheres.ptr[index];
        if (ground.stage != HorosphereStage.free && graph.horospheres.kinds.ptr[ground.kind].dress.exists) {
            NearbyScratch scratch;
            NearbyNode[] around = scratch.collectAll(graph, Position(graph.idAt(ground.footNode), Motion!float.identity()), FOOT_SAMPLE_RADIUS);
            foreach (node; around) {
                foreach (corner; 0 .. CORNER_COUNT) {
                    GeneratedVoxels generated = ChunkParams.make(graph.view, node.slot, cast(Corner) corner).generateVoxels();
                    found = found.joined(materialsIn(generated.voxels, graph.layout.dimension));
                    generated.voxels.release();
                }
            }
            scratch.release();
        }
    }
    return found;
}

MaterialSet placedBy(const(char)[] name, ubyte dimension, FILE* output) {
    MaterialSet placed;
    Graph graph = Graph.make(dimension, Worldgen.fromStructure(StructureWorld.fromName(name)));
    StructureProblem problem = graph.placeWorldStructure();
    if (problem.isPresent) {
        fprintf(output, "%.*s: ", cast(int) name.length, name.ptr);
        printProblem(output, problem);
    } else {
        NearbyScratch scratch;
        NearbyNode[] nearby = scratch.collectAll(graph, Position(graph.idAt(graph.anchorSlot), Motion!float.identity()), STRUCTURE_DUMP_RADIUS);
        foreach (node; nearby) {
            graph.ensureStructureAt(node.slot);
        }
        graph.growWaiting(CHECKED_GROWTH_ROUNDS);
        problem = growthProblem(graph);
        printProblem(output, problem);
        foreach (material; graph.structures.blueprint.materials.slice()) {
            placed = placed.including(material);
        }
        placed = placed.joined(onBottomRock(graph));
        placed = placed.joined(atDressedFeet(graph));
        foreach (ref kind; graph.horospheres.kinds.slice()) {
            if (kind.dress.exists) {
                const(GroundDress)* dress = &palette.dresses.ptr[kind.dress.value];
                placed = placed.including(dress.cover).including(dress.soil).including(dress.sea);
            }
        }
        scratch.release();
    }
    graph.release();
    return placed;
}

ExitStatus checkContent(FILE* output, ubyte dimension) {
    MaterialSet found = terrainMaterials();
    foreach (name; registry().allNames()) {
        found = found.joined(placedBy(name, dimension, output));
    }
    foreach (name; registry().allDebugNames()) {
        found = found.joined(placedBy(name, dimension, output));
    }
    Reach reach = Reach.make(found);
    reach.settle();
    uint problems = cast(uint) content().problems.length + checkReach(reach, output) + checkUses(output);
    if (reach.tier != highestMiningTier()) {
        fprintf(output, "the reachable tools mine tier %u of the %u some block needs\n", reach.tier, highestMiningTier());
        problems += 1;
    }
    reach.release();
    fprintf(output, "content-check: %u problems\n", problems);
    return exitStatus(problems == 0);
}

ExitStatus checkRepaint(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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

ExitStatus checkForget(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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

enum uint ORDER_WALKS = 8;
enum uint ORDER_SHORTEST_WALK = 3;
enum uint ORDER_STOPS = 6;
enum uint ORDER_GROWTH_ROUNDS = 60;
enum uint ORDER_KEEP_EVERY = 4;
enum uint ORDER_FIRST_KEPT = 4;
enum size_t ORDER_PAINTED_KEPT = 3;
enum float ORDER_RADIUS = 0.8f;
enum uint ORDER_SWEEPS = 600;
enum float ORDER_AWAY_RADIUS = 0.5f;
enum float ORDER_STEPS_OF_UP = 100;
enum float ORDER_STEPS_OF_WEIGHT = 1000;
enum ulong ORDER_SALT = 0x4F52_4445_5231;

enum PlaceKind : ubyte {
    cell,
    corner,
}

struct Places {
    Array!Face faces;
    Array!uint ends;
    Array!PlaceKind kinds;

    uint count() const {
        return cast(uint) ends.length;
    }

    const(Face)[] pathOf(uint place) const {
        uint start = 0;
        if (place > 0) {
            start = ends.ptr[place - 1];
        }
        return faces.ptr[start .. ends.ptr[place]];
    }

    void add(ref const Graph graph, uint slot, PlaceKind kind = PlaceKind.cell) {
        kinds.append(kind);
        size_t start = faces.length;
        uint at = slot;
        while (graph.depthOf(at) > 0) {
            ParentEntry parent = graph.parents(at).links[0];
            faces.append(parent.side);
            at = parent.slot;
        }
        size_t end = faces.length;
        foreach (index; 0 .. (end - start) / 2) {
            Face swapped = faces.ptr[start + index];
            faces.ptr[start + index] = faces.ptr[end - 1 - index];
            faces.ptr[end - 1 - index] = swapped;
        }
        ends.append(cast(uint) end);
    }

    void release() {
        faces.release();
        ends.release();
        kinds.release();
    }
}

uint ensureAlong(ref Graph graph, const(Face)[] path) {
    uint slot = graph.slotOf(ROOT_NODE).value;
    foreach (side; path) {
        slot = graph.ensureNeighborSlot(slot, side);
    }
    return slot;
}

void scoutWalks(ref Graph graph, ref Places places) {
    SplitMix draw = SplitMix(ORDER_SALT);
    foreach (walk; 0 .. ORDER_WALKS) {
        uint slot = graph.anchorSlot;
        foreach (step; 0 .. ORDER_SHORTEST_WALK + walk) {
            slot = graph.ensureNeighborSlot(slot, cast(Face)(draw.next() % FACE_COUNT));
        }
        places.add(graph, slot);
    }
}

void scoutStops(ref Graph graph, ref Places places) {
    size_t stops = graph.structures.blueprint.route.length;
    foreach (index; 0 .. ORDER_STOPS) {
        if (stops > 0) {
            places.add(graph, graph.structures.blueprint.route.ptr[index * stops / ORDER_STOPS].site.node);
        }
    }
}

bool isChosenBefore(ref const Graph graph, uint round, NodeId candidate, NodeId best) {
    uint candidateDepth = graph.depthOf(graph.slotOf(candidate).value);
    uint bestDepth = graph.depthOf(graph.slotOf(best).value);
    if (round % ORDER_KEEP_EVERY != 0 && candidateDepth != bestDepth) {
        return candidateDepth > bestDepth;
    } else {
        return SplitMix(candidate.spice() ^ round).next() < SplitMix(best.spice() ^ round).next();
    }
}

void collectPainted(ref Graph graph, ref HashMap!(NodeId, Present) into) {
    foreach (ref const id, ref list; graph.structures.pending) {
        into.insert(id, Present.init);
    }
}

void addPaintedSince(ref Graph graph, ref const HashMap!(NodeId, Present) before, uint round, ref Places places) {
    NodeId[ORDER_PAINTED_KEPT] chosen;
    ulong[ORDER_PAINTED_KEPT] ranks = ulong.max;
    foreach (ref const id, ref list; graph.structures.pending) {
        if (before.find(id) is null && graph.slotOf(id).exists) {
            ulong rank = SplitMix(id.spice() ^ round).next();
            size_t worst = 0;
            foreach (index; 1 .. ORDER_PAINTED_KEPT) {
                if (ranks[index] > ranks[worst]) {
                    worst = index;
                }
            }
            if (rank < ranks[worst]) {
                ranks[worst] = rank;
                chosen[worst] = id;
            }
        }
    }
    foreach (index; 0 .. ORDER_PAINTED_KEPT) {
        if (ranks[index] != ulong.max) {
            places.add(graph, graph.slotOf(chosen[index]).value);
        }
    }
}

void scoutGrowth(ref Graph graph, ref Places places) {
    Array!NodeId waiting;
    foreach (round; 0 .. ORDER_GROWTH_ROUNDS) {
        waiting.clear();
        collectWaitingGrowth(graph, waiting);
        if (waiting.length > 0) {
            NodeId best = waiting.ptr[0];
            foreach (candidate; waiting.slice()) {
                if (graph.isChosenBefore(round, candidate, best)) {
                    best = candidate;
                }
            }
            uint slot = graph.slotOf(best).value;
            HashMap!(NodeId, Present) before;
            graph.collectPainted(before);
            graph.ensureStructureAt(slot);
            if (round < ORDER_FIRST_KEPT || round % ORDER_KEEP_EVERY == 0 || round + 1 == ORDER_GROWTH_ROUNDS) {
                places.add(graph, slot, PlaceKind.corner);
                graph.addPaintedSince(before, round, places);
            }
            before.release();
        }
    }
    waiting.release();
}

enum Threads : ubyte {
    none,
    workers,
}

enum Unloading : ubyte {
    never,
    between,
}

enum Sequence : ubyte {
    forward,
    backward,
    shuffled,
    cornersBackward,
}

struct OrderRun {
    string name;
    Sequence sequence;
    Threads threads;
    Unloading unloading;
}

immutable OrderRun[7] ORDER_RUNS = [
    OrderRun("forward", Sequence.forward, Threads.none, Unloading.never),
    OrderRun("backward", Sequence.backward, Threads.none, Unloading.never),
    OrderRun("corners first, latest first", Sequence.cornersBackward, Threads.none, Unloading.never),
    OrderRun("corners first, latest first, workers", Sequence.cornersBackward, Threads.workers, Unloading.never),
    OrderRun("shuffled, workers", Sequence.shuffled, Threads.workers, Unloading.never),
    OrderRun("backward, workers", Sequence.backward, Threads.workers, Unloading.never),
    OrderRun("shuffled, workers, unloading", Sequence.shuffled, Threads.workers, Unloading.between),
];

struct Seen {
    HashMap!(ChunkId, ulong) chunks;
    HashMap!(NodeId, ulong) pulls;
    uint chunksChanged;
    uint pullsChanged;

    void release() {
        chunks.release();
        pulls.release();
    }
}

ulong pullHash(Gravity gravity) {
    ulong hash = cast(ulong) gravity.hold;
    foreach (axis; 0 .. 3) {
        hash = SplitMix(hash ^ cast(ulong) cast(long) roundf(gravity.up[axis] * ORDER_STEPS_OF_UP)).next();
    }
    return SplitMix(hash ^ cast(ulong) cast(long) roundf(gravity.strength * ORDER_STEPS_OF_WEIGHT)).next();
}

void note(Key)(ref HashMap!(Key, ulong) into, Key key, ulong value, ref uint changed) {
    const(ulong)* known = into.find(key);
    if (known is null) {
        into.insert(key, value);
    } else if (*known != value) {
        changed += 1;
    }
}

void streamAround(ref Graph graph, ref const NearbyScratch scratch, Position center, size_t nodes) {
    Streamer streamer = Streamer.make();
    do {
        streamer.drive(graph, scratch, center, Motion!float.identity(), ORDER_RADIUS, ORDER_RADIUS, float.infinity, DRIVE_NEARBY_VERSION, Pacing.budgeted, Deadline.at(nowMilliseconds() + DRIVE_BUDGET_MILLISECONDS));
        if (streamer.inFlight > 0) {
            streamer.integrate(graph, Deadline.init);
        }
    } while (!streamer.isIdle() || streamer.waiting.length > 0 || streamer.scanCursor < nodes);
    streamer.release();
}

void visitPlace(ref Graph graph, const(Face)[] path, Threads threads, ref Seen seen) {
    uint slot = graph.ensureAlong(path);
    graph.ensureStructureAt(slot);
    Position center = Position(graph.idAt(slot), Motion!float.identity());
    NearbyScratch scratch;
    NearbyNode[] nearby = scratch.collectAll(graph, center, ORDER_RADIUS);
    final switch (threads) {
        case Threads.none:
            ChunkPass pass;
            pass.generate(graph, nearby, Point!float.origin(), ORDER_RADIUS);
            break;
        case Threads.workers:
            graph.streamAround(scratch, center, nearby.length);
            break;
    }
    graph.resolveAllMaterials();
    foreach (node; nearby) {
        NodeId id = graph.idAt(node.slot);
        foreach (index; 0 .. CORNER_COUNT) {
            ChunkSlot chunk = ChunkSlot(node.slot, cast(Corner) index);
            if (graph.chunks.at(chunk).state == ChunkState.populated) {
                note(seen.chunks, ChunkId(id, cast(Corner) index), ContentHashes.fromVoxels(cast(Corner) index, graph.chunks.at(chunk).voxels, graph.layout.dimension).materials.first, seen.chunksChanged);
            }
        }
        ulong pulls = 0;
        foreach (index; 0 .. CORNER_COUNT) {
            pulls = SplitMix(pulls ^ pullHash(graph.ensureGravityAt(Position(id, Motion!float.shiftTo((cast(Corner) index).cubeCenter))))).next();
        }
        note(seen.pulls, id, pulls, seen.pullsChanged);
    }
    scratch.release();
}

void unloadElsewhere(ref Graph graph) {
    NearbyScratch away;
    away.collectAll(graph, Position(graph.idAt(graph.anchorSlot), Motion!float.identity()), ORDER_AWAY_RADIUS);
    Evictor evictor;
    Array!Unloaded unloaded;
    foreach (_; 0 .. ORDER_SWEEPS) {
        unloaded.clear();
        evictor.sweep(graph, away, null, Point!float.origin(), unloaded, nowMilliseconds());
    }
    unloaded.release();
    evictor.release();
    away.release();
}

void sequence(ref Array!uint order, ref const Places places, Sequence kind) {
    uint count = places.count();
    order.clear();
    if (kind == Sequence.cornersBackward) {
        foreach_reverse (index; 0 .. count) {
            if (places.kinds.ptr[index] == PlaceKind.corner) {
                order.append(index);
            }
        }
    }
    foreach (index; 0 .. count) {
        final switch (kind) {
            case Sequence.forward:
            case Sequence.shuffled:
                order.append(index);
                break;
            case Sequence.backward:
                order.append(count - 1 - index);
                break;
            case Sequence.cornersBackward:
                if (places.kinds.ptr[index] != PlaceKind.corner) {
                    order.append(index);
                }
                break;
        }
    }
    if (kind == Sequence.shuffled) {
        SplitMix draw = SplitMix(ORDER_SALT);
        foreach_reverse (index; 1 .. count) {
            size_t other = draw.next() % (index + 1);
            uint swapped = order.ptr[index];
            order.ptr[index] = order.ptr[other];
            order.ptr[other] = swapped;
        }
    }
}

StructureProblem seeInOrder(ubyte dimension, Worldgen worldgen, ref const Places places, ref const OrderRun run, ref Seen seen, ref uint repainted) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
    if (!problem.isPresent) {
        Array!uint order;
        sequence(order, places, run.sequence);
        foreach (place; order.slice()) {
            graph.visitPlace(places.pathOf(place), run.threads, seen);
            if (run.unloading == Unloading.between) {
                graph.unloadElsewhere();
            }
        }
        order.release();
        repainted = tileCounts(graph).repainted;
        problem = growthProblem(graph);
    }
    graph.release();
    return problem;
}

uint countDiffering(Key)(ref const HashMap!(Key, ulong) first, ref const HashMap!(Key, ulong) other, ref uint compared) {
    uint differing = 0;
    foreach (ref const key, ref const value; first) {
        const(ulong)* found = other.find(key);
        if (found !is null) {
            compared += 1;
            if (*found != value) {
                differing += 1;
            }
        }
    }
    return differing;
}

ExitStatus checkOrder(FILE* output, ubyte dimension, Worldgen worldgen) {
    Places places;
    Graph scout = Graph.make(dimension, worldgen);
    StructureProblem problem = scout.placeWorldStructure();
    if (!problem.isPresent) {
        places.add(scout, scout.anchorSlot);
        scout.scoutStops(places);
        scout.scoutWalks(places);
        scout.scoutGrowth(places);
        problem = growthProblem(scout);
    }
    scout.release();
    Seen first;
    uint differing = 0;
    foreach (index, ref run; ORDER_RUNS) {
        if (!problem.isPresent) {
            Seen seen;
            double start = nowMilliseconds();
            uint repainted = 0;
            problem = seeInOrder(dimension, worldgen, places, run, seen, repainted);
            uint chunks = 0;
            uint pulls = 0;
            uint chunksDiffering = seen.chunksChanged;
            uint pullsDiffering = seen.pullsChanged;
            if (index > 0) {
                chunksDiffering += countDiffering(first.chunks, seen.chunks, chunks);
                pullsDiffering += countDiffering(first.pulls, seen.pulls, pulls);
            }
            fprintf(output, "order %.*s: places=%u chunks compared=%u differing=%u, pulls compared=%u differing=%u, tiles repainted=%u, %.0fms\n", cast(int) run.name.length, run.name.ptr, places.count(), chunks, chunksDiffering, pulls, pullsDiffering, repainted, nowMilliseconds() - start);
            differing += chunksDiffering + pullsDiffering;
            if (index == 0) {
                first = seen;
            } else {
                seen.release();
            }
        }
    }
    printProblem(output, problem);
    fprintf(output, "check-order: %u differences\n", differing);
    first.release();
    places.release();
    return exitStatus(!problem.isPresent && differing == 0);
}

ExitStatus printSlices(FILE* output, ubyte dimension, Worldgen worldgen, int height) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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
        hash += ContentHashes.fromVoxels(cast(Corner) cornerIndex, generated.voxels, graph.layout.dimension).materials.first;
        generated.voxels.release();
    }
    return hash;
}

Graph defaultGraph(ubyte dimension) {
    Graph graph = Graph.make(dimension, Worldgen.makeDefault());
    StructureProblem problem = graph.placeWorldStructure();
    assert(!problem.isPresent);
    return graph;
}

double averageOf(double total, size_t count) {
    if (count > 0) {
        return total / count;
    } else {
        return 0;
    }
}

ExitStatus benchGen(FILE* output, float radius, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
    if (!problem.isPresent) {
        NearbyScratch scratch;
        NearbyNode[] nearby = scratch.collectAll(graph, Position.origin(), radius);
        ChunkPass pass;
        pass.generate(graph, nearby, Point!float.origin(), radius);
        uint dense = pass.generated - pass.solid;
        fprintf(output, "bench-gen dim=%u radius=%.2f chunks=%u solid=%u dense=%u deferred=%u resolved_on_exposure=%u\n", cast(uint) dimension, cast(double) radius, pass.generated, pass.solid, dense, pass.deferred, pass.deferred - graph.countDeferred());
        fprintf(output, "params total=%.1fms avg=%.3fms\n", pass.paramsMs, averageOf(pass.paramsMs, pass.generated));
        fprintf(output, "voxels total=%.1fms avg=%.3fms dense_avg=%.3fms\n", pass.voxelsMs, averageOf(pass.voxelsMs, pass.generated), averageOf(pass.denseMs, dense));
        fprintf(output, "populate total=%.1fms avg=%.3fms\n", pass.populateMs, averageOf(pass.populateMs, pass.generated));
        fprintf(output, "blueprint tiles=%zu lines=%zu brushes=%zu\n", graph.structures.blueprint.tiles.length, graph.structures.blueprint.lines.length, graph.structures.blueprint.brushTotal());
        scratch.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent);
}

ExitStatus benchMesh(FILE* output, float radius, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
    if (!problem.isPresent) {
        graph.generateWorld(radius);
        benchMeshing(output, graph, radius, dimension);
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent);
}

void benchMeshing(FILE* output, ref Graph graph, float radius, ubyte dimension) {
    Mesher mesher;
    mesher.setup(dimension);
    uint meshed = 0;
    uint glowing = 0;
    size_t faces = 0;
    size_t mostFaces = 0;
    double totalMs = 0;
    double slowestMs = 0;
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        if (graph.needsMesh(ChunkSlot.fromIndex(index))) {
            double start = nowMilliseconds();
            Meshed made = mesher.mesh(graph, ChunkSlot.fromIndex(index), Lighting.lit, Level.fine);
            size_t count = made.quads.length;
            double elapsed = nowMilliseconds() - start;
            if (made.glow == Glow.shown) {
                glowing += 1;
            }
            totalMs += elapsed;
            slowestMs = higherOf(elapsed, slowestMs);
            mostFaces = higherOf(count, mostFaces);
            faces += count;
            meshed += 1;
        }
    }
    fprintf(output, "bench-mesh dim=%u radius=%.2f meshed=%u glowing=%u faces=%zu max_faces=%zu total=%.1fms avg=%.4fms max=%.4fms\n", cast(uint) dimension, cast(double) radius, meshed, glowing, faces, mostFaces, totalMs, averageOf(totalMs, meshed), slowestMs);
    benchDetail(output, graph, mesher, meshed);
    mesher.release();
}

void benchDetail(FILE* output, ref Graph graph, ref Mesher mesher, uint meshed) {
    DetailSampler sampler;
    sampler.setup();
    double totalMs = 0;
    double slowestMs = 0;
    uint checksum = 0;
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        ChunkSlot chunk = ChunkSlot.fromIndex(index);
        if (graph.needsMesh(chunk)) {
            const(Quad)[] quads = mesher.mesh(graph, chunk, Lighting.lit, Level.fine).quads;
            double start = nowMilliseconds();
            sampler.begin(graph, chunk);
            foreach (ref quad; quads) {
                checksum ^= sampler.faceAt(quad.voxel(), quad.axis(), quad.material()).corners[0].words[2];
            }
            double elapsed = nowMilliseconds() - start;
            totalMs += elapsed;
            slowestMs = higherOf(elapsed, slowestMs);
        }
    }
    fprintf(output, "bench-mesh surface detail: total=%.1fms avg=%.4fms max=%.4fms checksum=%08x\n", totalMs, averageOf(totalMs, meshed), slowestMs, checksum);
    sampler.release();
}

ExitStatus benchDrive(FILE* output, float radius, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
    if (!problem.isPresent) {
        NearbyScratch scratch;
        NearbyNode[] nearby = scratch.collectAll(graph, Position.origin(), radius);
        Streamer streamer = Streamer.make();
        uint nodesBefore = graph.slotCount;
        double start = nowMilliseconds();
        double driveMs = 0;
        uint drives = 0;
        do {
            double driveStart = nowMilliseconds();
            streamer.drive(graph, scratch, Position.origin(), Motion!float.identity(), radius, radius, float.infinity, DRIVE_NEARBY_VERSION, Pacing.budgeted, Deadline.at(driveStart + DRIVE_BUDGET_MILLISECONDS));
            driveMs += nowMilliseconds() - driveStart;
            drives += 1;
            if (streamer.inFlight > 0) {
                streamer.integrate(graph, Deadline.init);
            }
        } while (!streamer.isIdle() || streamer.waiting.length > 0 || streamer.scanCursor < nearby.length);
        double totalMs = nowMilliseconds() - start;
        uint populated = 0;
        foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
            if (graph.chunks.at(ChunkSlot.fromIndex(index)).state == ChunkState.populated) {
                populated += 1;
            }
        }
        fprintf(output, "bench-drive dim=%u radius=%.2f populated=%u nodes=%u->%u drives=%u total=%.1fms drive=%.1fms integrate_and_wait=%.1fms\n", cast(uint) dimension, cast(double) radius, populated, nodesBefore, graph.slotCount, drives, totalMs, driveMs, totalMs - driveMs);
        double idleStart = nowMilliseconds();
        foreach (_; 0 .. DRIVE_IDLE_ITERATIONS) {
            streamer.drive(graph, scratch, Position.origin(), Motion!float.identity(), radius, radius, float.infinity, DRIVE_NEARBY_VERSION, Pacing.budgeted, Deadline.at(nowMilliseconds() + DRIVE_BUDGET_MILLISECONDS));
        }
        fprintf(output, "bench-drive idle scan=%.3fms/drive nodes=%zu\n", (nowMilliseconds() - idleStart) / DRIVE_IDLE_ITERATIONS, nearby.length);
        streamer.release();
        scratch.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent);
}

void benchNearby(FILE* output, float radius, uint iterations, ubyte dimension) {
    Graph graph = defaultGraph(dimension);
    NearbyScratch scratch;
    double coldStart = nowMilliseconds();
    size_t nodeCount = scratch.collectPruned(graph, radius).length;
    double coldMs = nowMilliseconds() - coldStart;
    double start = nowMilliseconds();
    foreach (_; 0 .. iterations) {
        scratch.collectPruned(graph, radius);
    }
    fprintf(output, "bench-nearby dim=%u radius=%.1f nodes=%zu graph=%u iterations=%u cold=%.1fms collect=%.3fms\n", cast(uint) dimension, cast(double) radius, nodeCount, graph.slotCount, iterations, coldMs, (nowMilliseconds() - start) / iterations);
    scratch.release();
    graph.release();
}

NodeId benchKey(ulong index) {
    return NodeId(Hash128(SplitMix(index).next(), SplitMix(~index).next()));
}

struct WorstBatch {
    double start = 0;
    double worst = 0;

    void after(size_t index) {
        if (index % BENCH_MAP_BATCH == BENCH_MAP_BATCH - 1) {
            double now = nowMilliseconds();
            worst = higherOf(now - start, worst);
            start = now;
        }
    }
}

void benchHashMap(FILE* output) {
    HashMap!(NodeId, uint) map;
    double start = nowMilliseconds();
    WorstBatch batch = WorstBatch(start);
    foreach (index; 0 .. BENCH_MAP_LIVE) {
        map.insert(benchKey(index), cast(uint) index);
        batch.after(index);
    }
    double filled = nowMilliseconds();
    batch.start = filled;
    foreach (index; 0 .. BENCH_MAP_CHURN) {
        map.insert(benchKey(BENCH_MAP_LIVE + index), cast(uint) index);
        map.remove(benchKey(index));
        batch.after(index);
    }
    double churned = nowMilliseconds();
    size_t found = 0;
    SplitMix pick = SplitMix(BENCH_MAP_LIVE);
    foreach (_; 0 .. BENCH_MAP_LOOKUPS) {
        if (map.find(benchKey(BENCH_MAP_CHURN + pick.next() % BENCH_MAP_LIVE)) !is null) {
            found += 1;
        }
    }
    double hit = nowMilliseconds();
    foreach (index; 0 .. BENCH_MAP_LOOKUPS) {
        if (map.find(benchKey(index)) !is null) {
            found += 1;
        }
    }
    double missed = nowMilliseconds();
    size_t capacity = map.current.capacity;
    map.release();
    double released = nowMilliseconds();
    fprintf(output, "bench-hashmap live=%zu: fill %.1fns/insert, churn %.1fns/insert+remove, slowest %zu changes %.2fms, hit %.1fns, miss %.1fns, found %zu of %zu, releasing %zu slots %.1fms\n", BENCH_MAP_LIVE, (filled - start) * NANOSECONDS_PER_MILLISECOND / BENCH_MAP_LIVE, (churned - filled) * NANOSECONDS_PER_MILLISECOND / BENCH_MAP_CHURN, BENCH_MAP_BATCH, batch.worst, (hit - churned) * NANOSECONDS_PER_MILLISECOND / BENCH_MAP_LOOKUPS, (missed - hit) * NANOSECONDS_PER_MILLISECOND / BENCH_MAP_LOOKUPS, found, BENCH_MAP_LOOKUPS, capacity, released - missed);
}

NearbyNode[] collectPruned(ref NearbyScratch scratch, ref Graph graph, float radius) {
    scratch.begin(graph, Position.origin(), radius, FULL_RADIUS);
    scratch.advance(graph, Deadline.init, Executor.init, Allowance(PAINT_MILLISECONDS), PAINT_BATCH);
    return scratch.nodes.slice();
}
