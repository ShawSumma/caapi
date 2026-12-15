module app.worldcheck;

import client.tasks : GenKind;
import common.traversal : PAINT_BATCH;
import common.node : Level;
import core.stdc.math : acosh, ceil, cos, cosh, coshf, fabs, floor, floorf, roundf, sin, sinh, sqrt;
import common.worldgen.plane : cubePoint;
import common.worldgen.aggregate : MaterialMix, shellMix;
import client.farfield : FarImage, FarView, SurfaceColors;
import client.png : writePng;
import common.color : linearToSrgb;
import core.stdc.math : erfc, exp, tan;
enum double HALF_FIELD_RADIANS = 45 * PI / 180;
import common.worldgen.shell : WorldShell;
import geometry.honeycomb : cubeToNode;
import geometry.lorentz : Vec4;
import plugins.turtle.turtle : PI;
import core.stdc.stdio : FILE, fprintf, fputc;
import core.stdc.stdlib : free, malloc;
import core.stdc.string : memcmp;
import base.array : Array;
import base.clock : Allowance, Deadline, NANOSECONDS_PER_MILLISECOND, nowMilliseconds;
import base.hashmap : HashMap, Present;
import base.murmur : Hash128, murmurHash3;
import base.names : ENUM_NAMES;
import base.numbers : higherOf, lowerOf;
import base.parallel : Executor;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import client.arguments : ExitStatus, exitStatus;
import client.arrivals : populateChunk, resolveMaterials;
import client.detail : DetailSampler;
import client.meshing : Meshed, Mesher, Quad, SKY_MOST, SKY_REGIONS;
import app.scripts.tests : RegionLight;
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
import common.worldgen.climate : ClimateSpread, SURFACE_DRAWS, addSurfaceShares, climateSpread, surfaceOf;
import common.worldgen.farmap : CellBatch, CellInput, CellShape, FarMap, FarMoments, Filling, GenerationVariances, MOST_CELL_DEPTH, MOST_TABLED_GENERATIONS, NO_PARENT, Refined, apartOf, cellInputOf, cellMoments, cellMomentsJob, momentsByDepth;
import base.parallel : ParallelJob, TaskSource, WorkerPool, processorCount;
import common.worldgen.farmap : NOT_DRAWN, coveringCells;
import common.worldgen.farmap : FAR_RING_STEP, FarMesh, FarSide, FarVertex, GroundFrame, NEAREST_CELL, groundFrameOf, meshAzimuth, startFarMesh;
import common.worldgen.climate : UNDERSIDE_SWING, reliefBound, swellBound;
import common.worldgen.horospheres : LEAST_ROOF;
import core.stdc.math : atanh, tanh;
import common.worldgen.plane : Plane;
import common.worldgen.horospheres : ensureGroundNode;
import common.worldgen.structure : isBeyond;
import common.worldgen.horospheres : Crust, UndersideSpread, ensureGrounds, undersideMaterial, undersideOf, undersideSpread;
import common.worldgen.climate : Climate, NodeClimate, ReliefMoments, addInnovationWeights, coarseClimate, driftOf, gaussianDistance, reliefMomentsExact, uniformSumDensity, innovationVariance, openAt, reliefMoments, residualBound, skippedInnovations;
import common.worldgen.palette : DRIFT_COUNT, Drift;
import base.names : textFor;
import common.worldgen.generation : ChunkParams, ChunkStructure, GeneratedVoxels, StructureWorld, Worldgen;
import common.worldgen.store : Standing;
import common.view : Foresight, GraphView;
import common.worldgen.horospheres : centerAlong, ChunkPoint, CornerKey, Horosphere, HorosphereStage, Gravity, ROOT, Rise, chunkPointOf, ensureGravityAt, ensureGroundNode, ensurePeakAround, ensureRise, ensureVertexClimate;
import common.worldgen.palette : GroundDress, laidBy, palette;
import common.worldgen.store : dropTile;
import common.worldgen.structure : ColumnSpot, GROUND_RING, SiteFrame, pathBetween, altitude, columnPoint, edgeCells, edgeLength, ensureGroundRing,forwarded, groundSite, moveToLevel, rootSite, rootedCorner, sideAxis, siteOf, sitePlacement, turnSite;
import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, FACE_COUNT, Face, cubeCenter;
import geometry.lorentz : Motion, Point;
import plugins.api.api : HorosphereForm, MOST_MATERIALS, Material, Turn;
import app.caves : Cover, CaveCount, DEEP_CAVES, DRAIN_DEPTH_BINS, DRAIN_WOOD, DrainCount, LEAST_CAVE_CELLS, LEAST_WALKED_CELLS, MOUTH_EDGES, WALKED_CAVES, WOOD_DEPTH_EDGES, WalkCount, countDrainEdges, UPPER_CAVES, UndersideCount, countBelowUnderside, countCaves, countWalks;
import app.script : materialNamed;
import app.check : Reach, checkReach, checkUses, terrainMaterials;
import plugins.game.game : highestMiningTier;

import common.perception : DAYLIGHT_LEVEL, LIGHT_FLOOR;

enum double LEVEL_WEBER = 0.02;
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

void countShellChunk(ref const ChunkParams params, const Voxels voxels, ref ShellCount count) {
    const(WorldShell)* shell = params.shell;
    ubyte dimension = params.dimension;
    foreach (x; 0 .. dimension) {
        foreach (y; 0 .. dimension) {
            foreach (z; 0 .. dimension) {
                Vec3!float center = Vec3!float(params.layout.cellCenterAlong(x), params.layout.cellCenterAlong(y), params.layout.cellCenterAlong(z));
                Vec4!double point = params.toAnchor * cubePoint(params.chunk.cubeToNode, center).v.as!double();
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

ExitStatus checkShell(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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
                if (ChunkParams.make(graph.view, node.slot, cast(Corner) index).shell !is null) {
                    count.nearShell += 1;
                }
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
            double turn = 2 * PI * draw.unit();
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
        graph.threadViews.begin(graph, 1, Foresight.provisional);
        GraphView* view = &graph.threadViews[0];
        foreach (sample, at; targets.slice()) {
            uint slot = view.slotOf(at.node).value;
            Corner corner = chunkPointOf(at.local * Point!float.origin()).corner;
            ChunkParams params = ChunkParams.made(*view, slot, corner, ChunkStructure(null, Standing.outside));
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

enum uint FAR_WIDTH = 640;
enum uint FAR_HEIGHT = 360;
enum double FAR_PITCH_DEGREES = 20;

ExitStatus writeFarImage(FILE* output, const(char)* path, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
    bool written = false;
    if (!problem.isPresent && !graph.structures.blueprint.shell.exists) {
        fprintf(output, "far-image: this world declares no shell\n");
    } else if (!problem.isPresent) {
        SurfaceColors surfaces = SurfaceColors.make();
        double pitch = FAR_PITCH_DEGREES * PI / 180;
        Motion!double turned = Motion!double.identity();
        turned.m.c[1][1] = cos(pitch);
        turned.m.c[1][2] = -sin(pitch);
        turned.m.c[2][1] = sin(pitch);
        turned.m.c[2][2] = cos(pitch);
        double halfTangentY = tan(HALF_FIELD_RADIANS);
        FarView view = FarView(turned, halfTangentY * FAR_WIDTH / FAR_HEIGHT, halfTangentY, FAR_WIDTH, FAR_HEIGHT);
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

ExitStatus checkFarMix(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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
            graph.threadViews.begin(graph, 1, Foresight.provisional);
            GraphView* view = &graph.threadViews[0];
            double total = 0;
            double squares = 0;
            uint chunks = 0;
            foreach (at; targets.slice()) {
                uint slot = view.slotOf(at.node).value;
                Corner corner = chunkPointOf(at.local * Point!float.origin()).corner;
                ChunkParams params = ChunkParams.made(*view, slot, corner, ChunkStructure(null, Standing.outside));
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
    graph.threadViews.begin(graph, 1, Foresight.provisional);
    GraphView* view = &graph.threadViews[0];
    SplitMix draw = SplitMix(VIRTUAL_SALT);
    foreach (walk; 0 .. VIRTUAL_WALKS) {
        uint slot = graph.anchorSlot;
        foreach (step; 0 .. VIRTUAL_STEPS) {
            slot = (*view).ensureNeighborSlot(slot, cast(Face)(draw.next() % FACE_COUNT));
        }
        foreach (index; 0 .. CORNER_COUNT) {
            ChunkParams params = ChunkParams.made(*view, slot, cast(Corner) index, ChunkStructure(null, Standing.outside));
            if (view.isBlocked) {
                view.forget();
                count.blocked += 1;
            } else {
                GeneratedVoxels generated = params.generateVoxels();
                hashes.insert(ChunkId(view.idAt(slot), cast(Corner) index), ContentHashes.fromVoxels(cast(Corner) index, generated.voxels, graph.layout.dimension).materials.first);
                generated.voxels.release();
            }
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
                    GeneratedVoxels generated = ChunkParams.make(graph.view, slot, cast(Corner) index).generateVoxels();
                    count.compared += 1;
                    if (ContentHashes.fromVoxels(cast(Corner) index, generated.voxels, graph.layout.dimension).materials.first != *known) {
                        count.differing += 1;
                    }
                    generated.voxels.release();
                }
            }
        }
    }
}

ExitStatus checkVirtualChunks(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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

ExitStatus checkCoarseClimate(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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
                double bound = residualBound(drift, cast(uint) generations);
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

ExitStatus checkCoarseFootprints(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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

ExitStatus checkCoarseRelief(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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
                ReliefMoments moments = reliefMomentsExact(coarse.broad + coarse.local, hillsVariance, coarse.ruggedness, ruggedWeights);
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
                ReliefMoments gaussian = reliefMoments(coarse.broad + coarse.local, hillsVariance, coarse.ruggedness, ruggedVariance);
                double calm = actual.calm;
                double relief = actual.climate().relief;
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

void printMaterialLine(FILE* output, Material material, double seenShare, double expectedShare, double seenCount, double expectedCount, double offset, double error, bool matched) {
    const(char)[] name = materialNames.ptr[material.id];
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

ExitStatus checkCoarseSurface(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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
                addSurfaceShares(spread, graph.idAt(slot).spice(), 1, own);
                foreach (id; 0 .. MOST_MATERIALS) {
                    expected[id] += own[id] / GROUND_RING;
                    chance[id] += own[id] * (1 - own[id]) / (GROUND_RING * GROUND_RING);
                }
                seen[surfaceOf(graph.view.ensureState(slot).climate.climate()).id] += 1.0 / GROUND_RING;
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
                printMaterialLine(output, Material(cast(ubyte) id), seenTotal[id] / footprints.length, expectedTotal[id] / footprints.length, seenCount, expectedCount, offsets[id].mean(), error, centred);
            }
        }
        footprints.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && fitting);
}

ExitStatus checkCoarseUnderside(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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
                Climate actual = graph.view.ensureState(slot).climate.climate();
                UndersideSpread spread = undersideSpread(graph.view.climateSpread(slot, FOOTPRINT_GENERATIONS), crust, graph.idAt(slot).spice());
                double difference = undersideOf(crust, actual) - spread.depth;
                depthOffset += difference / GROUND_RING;
                depthSquares += difference * difference / GROUND_RING;
                depthVariance += (spread.depthSquare - spread.depth * spread.depth) / GROUND_RING;
                foreach (id; 0 .. MOST_MATERIALS) {
                    expected[id] += spread.shares[id] / GROUND_RING;
                    chance[id] += spread.shares[id] * (1 - spread.shares[id]) / (GROUND_RING * GROUND_RING);
                }
                seen[undersideMaterial(crust, actual).id] += 1.0 / GROUND_RING;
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
                printMaterialLine(output, Material(cast(ubyte) id), seenTotal[id] / footprints.length, expectedTotal[id] / footprints.length, seenCount, expectedCount, offsets[id].mean(), error, matched);
            }
        }
        footprints.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent && fitting);
}

enum uint FAR_MAP_RINGS = 5;
immutable uint[2] FAR_MAP_CELL_RINGS = [2, 3];

ExitStatus checkFarMap(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
    bool fitting = true;
    if (!problem.isPresent) {
        FarMap map;
        double started = nowMilliseconds();
        map.build(graph, FAR_MAP_RINGS, FOOTPRINT_GENERATIONS);
        double built = nowMilliseconds() - started;
        Array!FarMoments actual;
        actual.resize(map.nodes.length);
        foreach (index, ref node; map.nodes.slice()) {
            Climate climate = graph.view.ensureState(node.slot).climate.climate();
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

ExitStatus checkFarRefinement(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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

ExitStatus checkFarSampling(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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
                    double actual = graph.view.ensureState(ground).climate.climate().relief;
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
enum double MESHED_ROUNDINGS = 4;

bool meshedWithinBounds(FILE* output, ref Graph graph, ref const FarMap map, const(uint)[] covering, const(FarMoments)[] moments, Position eye, double away) {
    GroundFrame frame = groundFrameOf(graph, eye);
    Vec3!double upward = crossOf(frame.first, frame.second);
    Motion!double fromFoot = frame.atFoot.inverse().as!double();
    Crust crust = graph.view.horospheres.crustOf(ROOT);
    double relief = reliefBound();
    double swing = UNDERSIDE_SWING * swellBound();
    double thickest = crust.thick;
    double thinnest = crust.thick;
    if (crust.thin.exists) {
        thickest = higherOf(thickest, cast(double) crust.thin.value);
        thinnest = lowerOf(thinnest, cast(double) crust.thin.value);
    }
    double deepest = higherOf(thickest + swing, LEAST_ROOF + relief);
    double shallowest = higherOf(thinnest - swing, LEAST_ROOF - relief);
    uint shown = 0;
    uint hidden = 0;
    uint outside = 0;
    double highest = -double.infinity;
    double lowest = double.infinity;
    foreach (side; 0 .. FarSide.max + 1) {
        FarMesh mesh = startFarMesh(frame, NEAREST_CELL);
        foreach (azimuth; 0 .. mesh.azimuths) {
            meshAzimuth(graph, map, covering, moments, cast(FarSide) side, frame, NEAREST_CELL, mesh, azimuth);
        }
        foreach (ring; 0 .. mesh.rings) {
            double reach = NEAREST_CELL + ring * FAR_RING_STEP;
            foreach (azimuth; 0 .. mesh.azimuths) {
                const(FarVertex)* vertex = &mesh.vertices.ptr[cast(size_t) ring * mesh.azimuths + azimuth];
                if (vertex.color[3] < 1) {
                    hidden += 1;
                } else {
                    Vec4!double at = fromFoot * Vec4!double([vertex.point[0], vertex.point[1], vertex.point[2], vertex.point[3]]);
                    double vertical = at.c[0] * upward.x + at.c[1] * upward.y + at.c[2] * upward.z;
                    double across = sqrt(higherOf(at.c[0] * at.c[0] + at.c[1] * at.c[1] + at.c[2] * at.c[2] - vertical * vertical, 0.0));
                    double rise = vertical / across * sinh(reach);
                    double slack = MESHED_ROUNDINGS * float.epsilon * cosh(reach);
                    double height = atanh(rise);
                    bool within = false;
                    final switch (cast(FarSide) side) {
                        case FarSide.top:
                            within = rise >= tanh(-relief) - slack && rise <= tanh(relief) + slack;
                            break;
                        case FarSide.underside:
                            within = rise >= tanh(-deepest) - slack && rise <= tanh(-shallowest) + slack;
                            break;
                    }
                    if (!within) {
                        outside += 1;
                    }
                    if (height > highest) {
                        highest = height;
                    }
                    if (height < lowest) {
                        lowest = height;
                    }
                    shown += 1;
                }
            }
        }
        mesh.release();
    }
    fprintf(output, "check-far-sampling: far mesh from an eye %.0f along the ground from the anchor's foot: %u vertices shown (%u hidden), %u outside the generator's bounds as seen from the eye's foot to float precision (relief within %.3f, underside depth %.3f to %.3f); heights %.3f to %.3f%s\n", away, shown, hidden, outside, relief, shallowest, deepest, lowest, highest, textFor(outside == 0, "", " FAILS"));
    return outside == 0;
}

enum uint GROUND_CENSUS_STEPS = 120;
enum size_t GROUND_CENSUS_MOST = 400_000;

ExitStatus printGroundCensus(FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen);
    StructureProblem problem = graph.placeWorldStructure();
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
        Array!Material shellMaterials = graph.structures.blueprint.shell.materials();
        foreach (material; shellMaterials.slice()) {
            placed = placed.including(material);
        }
        shellMaterials.release();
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
    uint meshed = benchLevel(output, graph, mesher, radius, dimension, Level.fine);
    benchLevel(output, graph, mesher, radius, dimension, Level.coarse);
    benchDetail(output, graph, mesher, meshed);
    compareLevels(output, graph, mesher);
    mesher.release();
}

struct LevelTally {
    uint regions;
    uint skyOver;
    double skyShift = 0;
    uint litRegions;
    uint lampOver;
    double lampShift = 0;

    void add(ref const RegionLight fine, ref const RegionLight coarse) {
        foreach (region; 0 .. SKY_REGIONS) {
            if (fine.corners[region] > 0 && coarse.corners[region] > 0) {
                double fineLight = fine.skyAt(region) / SKY_MOST * DAYLIGHT_LEVEL + LIGHT_FLOOR;
                double coarseLight = coarse.skyAt(region) / SKY_MOST * DAYLIGHT_LEVEL + LIGHT_FLOOR;
                double most = higherOf(fineLight, coarseLight);
                double shift = fabs(fineLight - coarseLight) / most;
                regions += 1;
                skyShift += shift;
                if (shift > LEVEL_WEBER) {
                    skyOver += 1;
                }
                if (fine.lampAt(region) > 0 || coarse.lampAt(region) > 0) {
                    double brightest = higherOf(fineLight + fine.lampAt(region), coarseLight + coarse.lampAt(region));
                    double lampShifted = fabs(fine.lampAt(region) - coarse.lampAt(region)) / brightest;
                    litRegions += 1;
                    lampShift += lampShifted;
                    if (lampShifted > LEVEL_WEBER) {
                        lampOver += 1;
                    }
                }
            }
        }
    }
}

void compareLevels(FILE* output, ref Graph graph, ref Mesher mesher) {
    LevelTally tally;
    uint chunks = 0;
    mesher.beginPass();
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        ChunkSlot chunk = ChunkSlot.fromIndex(index);
        if (graph.needsMesh(chunk)) {
            RegionLight fine = RegionLight.of(mesher.mesh(graph, chunk, Level.fine).quads, graph.layout.dimension);
            RegionLight coarse = RegionLight.of(mesher.mesh(graph, chunk, Level.coarse).quads, graph.layout.dimension);
            tally.add(fine, coarse);
            chunks += 1;
        }
    }
    fprintf(output, "bench-mesh levels: chunks=%u regions=%u sky differing over 2%%=%u (%.2f%%) mean shift %.4f; lamp-lit regions=%u lamp differing over 2%%=%u (%.2f%%) mean shift %.4f\n", chunks, tally.regions, tally.skyOver, 100.0 * tally.skyOver / higherOf(tally.regions, 1u), tally.skyShift / higherOf(tally.regions, 1u), tally.litRegions, tally.lampOver, 100.0 * tally.lampOver / higherOf(tally.litRegions, 1u), tally.lampShift / higherOf(tally.litRegions, 1u));
}

uint benchLevel(FILE* output, ref Graph graph, ref Mesher mesher, float radius, ubyte dimension, Level level) {
    uint meshed = 0;
    uint glowing = 0;
    size_t faces = 0;
    size_t mostFaces = 0;
    double totalMs = 0;
    double slowestMs = 0;
    ulong checksum = 0;
    mesher.beginPass();
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        if (graph.needsMesh(ChunkSlot.fromIndex(index))) {
            double start = nowMilliseconds();
            Meshed made = mesher.mesh(graph, ChunkSlot.fromIndex(index), level);
            size_t count = made.quads.length;
            double elapsed = nowMilliseconds() - start;
            if (made.glow == Glow.shown) {
                glowing += 1;
            }
            checksum += murmurHash3((cast(const(ubyte)*) made.quads.ptr)[0 .. count * Quad.sizeof]).first;
            totalMs += elapsed;
            slowestMs = higherOf(elapsed, slowestMs);
            mostFaces = higherOf(count, mostFaces);
            faces += count;
            meshed += 1;
        }
    }
    const(char)[] name = ENUM_NAMES!Level[level];
    fprintf(output, "bench-mesh %.*s dim=%u radius=%.2f meshed=%u glowing=%u faces=%zu max_faces=%zu total=%.1fms avg=%.4fms max=%.4fms checksum=%016llx\n", cast(int) name.length, name.ptr, cast(uint) dimension, cast(double) radius, meshed, glowing, faces, mostFaces, totalMs, averageOf(totalMs, meshed), slowestMs, checksum);    return meshed;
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
            const(Quad)[] quads = mesher.mesh(graph, chunk, Level.fine).quads;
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
