module check.worldbench;

import core.stdc.stdio : FILE, fprintf;
import base.clock : Allowance, Deadline, NANOSECONDS_PER_MILLISECOND, nowMilliseconds;
import base.hashmap : HashMap;
import base.murmur : Hash128, murmurHash3;
import base.names : ENUM_NAMES;
import base.numbers : higherOf;
import base.parallel : Executor;
import base.splitmix : SplitMix;
import check.worldhash : ChunkPass, DRIVE_BUDGET_MILLISECONDS, DRIVE_NEARBY_VERSION, averageOf, countDeferred, defaultGraph, generateWorld, printProblem;
import client.arguments : ExitStatus, exitStatus;
import client.growing : growthProblem, placeWorldStructure;
import client.plugins : Worlds;
import client.meshing : Meshed, Mesher, Quad;
import client.sampler : Profiling, Sampler;
import client.streaming : Pacing, Streamer;
import client.structures : StructureProblem;
import client.tasks : usableWorkers;
import client.world : FULL_RADIUS;
import common.detail : DetailSampler;
import common.graph : Graph, NodeId;
import common.neighbors : needsMesh;
import common.node : ChunkSlot, ChunkState, Glow, Level;
import common.position : Position;
import common.traversal : NearbyNode, NearbyScratch, PAINT_BATCH, PAINT_MILLISECONDS;
import common.worldgen.generation : Worldgen;
import geometry.honeycomb : CORNER_COUNT;
import geometry.lorentz : Motion, Point;

enum size_t BENCH_MAP_LIVE = 2_000_000;
enum size_t BENCH_MAP_CHURN = 8_000_000;
enum size_t BENCH_MAP_LOOKUPS = 4_000_000;
enum size_t BENCH_MAP_BATCH = 1024;
enum uint DRIVE_IDLE_ITERATIONS = 200;

ExitStatus benchGen(ref const Worlds worlds, FILE* output, float radius, ubyte dimension, Worldgen worldgen, Profiling profiling) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    if (!problem.isPresent) {
        NearbyScratch scratch;
        NearbyNode[] nearby = scratch.collectAll(graph, Position.origin(), radius);
        ChunkPass pass;
        Sampler sampler;
        if (profiling == Profiling.on) {
            sampler.start();
        }
        pass.generate(graph, nearby, Point!float.origin(), radius);
        if (profiling == Profiling.on) {
            sampler.report(output, "generation");
        }
        sampler.release();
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

ExitStatus benchMesh(ref const Worlds worlds, FILE* output, float radius, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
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
    mesher.setup(dimension, graph.materials());
    uint meshed = benchLevel(output, graph, mesher, radius, dimension, Level.fine);
    benchLevel(output, graph, mesher, radius, dimension, Level.coarse);
    benchDetail(output, graph, mesher, meshed);
    mesher.release();
}

uint benchLevel(FILE* output, ref Graph graph, ref Mesher mesher, float radius, ubyte dimension, Level level) {
    uint meshed = 0;
    uint glowing = 0;
    size_t faces = 0;
    size_t mostFaces = 0;
    double totalMs = 0;
    double slowestMs = 0;
    ulong checksum = 0;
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
    fprintf(output, "bench-mesh %.*s dim=%u radius=%.2f meshed=%u glowing=%u faces=%zu max_faces=%zu total=%.1fms avg=%.4fms max=%.4fms checksum=%016llx\n", cast(int) name.length, name.ptr, cast(uint) dimension, cast(double) radius, meshed, glowing, faces, mostFaces, totalMs, averageOf(totalMs, meshed), slowestMs, checksum);
    return meshed;
}

void benchDetail(FILE* output, ref Graph graph, ref Mesher mesher, uint meshed) {
    DetailSampler sampler;
    sampler.setup(graph.materials());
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

ExitStatus benchDrive(ref const Worlds worlds, FILE* output, float radius, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    if (!problem.isPresent) {
        NearbyScratch scratch;
        NearbyNode[] nearby = scratch.collectAll(graph, Position.origin(), radius);
        Streamer streamer = Streamer.make(usableWorkers());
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

void benchNearby(ref const Worlds worlds, FILE* output, float radius, uint iterations, ubyte dimension) {
    Graph graph = defaultGraph(worlds, dimension);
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
