module app.bench;

import core.stdc.math : acosh;
import core.stdc.stdio : FILE, fclose, fflush, fopen, fprintf, snprintf, stderr;
import app.bench_check : CENSUS_RADII, LoadedAround, MeshChecks, checkMeshes, printSettledSet, printUnsettled, printWaits;
import app.bench_report : LateParts, SlowFrames, StageTimes, printMeshTally, printPassTally, printRebuilds, printStuckTiles, printTileCounts, printWorldStats;
import app.main : Arguments, Detail, Profiling;
import app.memory : printMemory, printMemoryParts, printShells;
import app.script : NamedScript, Script, materialNamed;
import app.session : NULL_DEVICE, PATH_CAPACITY, grownStatus;
import app.shots : placedStatus, withOffscreen;
import base.clock : MILLISECONDS_PER_SECOND, PhaseTimes, nowSeconds, threadCpuMilliseconds;
import base.crash : reportHangAfter;
import base.maybe : Maybe, MaybeIndex;
import base.names : textFor;
import base.numbers : higherOf, lowerOf;
import base.units : Speed, Time;
import base.vector3 : Vec3;
import client.arguments : ExitStatus;
import client.farview : farEyeOf;
import client.graphics.renderer : FrameTimes, GpuTimes, Renderer;
import client.graphics.voxels.drawlist : ChunkMark, MeshTally, RenderChunk;
import client.meshing : MeshCost, Mesher, PassTally, signOf;
import client.png : writePng;
import client.sampler : Sampler;
import client.streaming : AwaitedTally;
import client.structures : tileCounts;
import client.system : pauseFor;
import client.world : LocalWorld, NearbyStage, NearbyStats, StepPhases;
import common.character.controller : MovementMode;
import common.chunks : Wake;
import common.graph : Graph;
import common.node : Chunk, ChunkId, ChunkSlot, Drawn, Level, cellIndex;
import common.traversal : NearbyScratch;
import geometry.cube : Cell;
import geometry.honeycomb : CORNER_COUNT, Corner, cubeCenter;
import geometry.lorentz : Point;
import plugins.api.api : Material;
import plugins.api.flags : Flags;
import plugins.game.config : ClientConfig;
import plugins.game.game : ChunkSupply, FrameInput, Game, Key, MOST_STEP_SECONDS;

enum double BENCH_FRAME_SECONDS = 1.0 / 60.0;
enum uint BENCH_MOVE_FRAMES = 300;
enum uint BENCH_PLAY_FRAMES = 300;
enum uint BENCH_FLIGHT_LEGS = 6;
enum uint BENCH_SETTLE_FRAMES = 3600;
enum uint BENCH_PROGRESS_FRAMES = 600;
enum uint SETTLE_SNAPSHOT_FRAMES = 300;
enum uint CENSUS_INTERVAL = 10;
enum double FRAME_DEADLINE_MS = 1000.0 / 60.0;
enum double LOAD_SLOW_MS = 100.0;
enum uint SLOW_FRAMES_SHOWN = 6;
enum uint BENCH_TIME_LIMIT_SECONDS = 300;

void paceFrame(ref LocalWorld world, double frameStart) {
    world.paceBy((BENCH_FRAME_SECONDS - (nowSeconds() - frameStart)) * MILLISECONDS_PER_SECOND);
}

void sleepUntilFrameEnd(double frameStart) {
    double remaining = BENCH_FRAME_SECONDS - (nowSeconds() - frameStart);
    if (remaining > 0) {
        pauseFor(remaining);
    }
}

void pauseUntilFrameEnd(ref LocalWorld world, double frameStart) {
    paceFrame(world, frameStart);
    sleepUntilFrameEnd(frameStart);
}

struct RenderBreakdown {
    PhaseTimes fenceWait;
    PhaseTimes chunkUpdate;
    PhaseTimes gpuFrame;
    PhaseTimes gpuCull;
    PhaseTimes gpuScene;
    PhaseTimes gpuFar;
    PhaseTimes gpuFog;
    PhaseTimes gpuPost;

    void add(FrameTimes times) {
        fenceWait.add(times.fenceWaitMs);
        chunkUpdate.add(times.chunkUpdateMs);
        gpuFrame.add(times.gpu.frameMs);
        gpuCull.add(times.gpu.cullMs);
        gpuScene.add(times.gpu.sceneMs);
        gpuFar.add(times.gpu.farMs);
        gpuFog.add(times.gpu.fogMs);
        gpuPost.add(times.gpu.postMs);
    }

    void print(FILE* report) const {
        fprintf(report, "  fence wait avg=%.2fms worst=%.2fms, chunk update avg=%.2fms worst=%.2fms\n", fenceWait.averageMs(), fenceWait.worstMs, chunkUpdate.averageMs(), chunkUpdate.worstMs);
        fprintf(report, "  gpu frame avg=%.2fms worst=%.2fms, gpu cull avg=%.3fms worst=%.3fms, scene %.2f/%.2f, far field %.2f/%.2f, fog %.2f/%.2f, post %.2f/%.2f\n", gpuFrame.averageMs(), gpuFrame.worstMs, gpuCull.averageMs(), gpuCull.worstMs, gpuScene.averageMs(), gpuScene.worstMs, gpuFar.averageMs(), gpuFar.worstMs, gpuFog.averageMs(), gpuFog.worstMs, gpuPost.averageMs(), gpuPost.worstMs);
    }

    void printGpu(FILE* report) const {
        fprintf(report, "  gpu frame avg=%.2fms worst=%.2fms, scene %.2f/%.2f, far field %.2f/%.2f, fence wait avg=%.2fms worst=%.2fms\n", gpuFrame.averageMs(), gpuFrame.worstMs, gpuScene.averageMs(), gpuScene.worstMs, gpuFar.averageMs(), gpuFar.worstMs, fenceWait.averageMs(), fenceWait.worstMs);
    }
}

enum uint FRAMES_FLIGHT_EVERY = 60;

struct BenchFrames {
    const(char)* prefix;
    uint width;
    uint height;

    void write(ref Renderer renderer, const(char)* phase, uint frame) {
        if (prefix !is null) {
            char[PATH_CAPACITY] path = 0;
            snprintf(path.ptr, path.length, "%s-%s%04u.png", prefix, phase, frame);
            if (!writePng(path.ptr, width, height, renderer.capture())) {
                fprintf(stderr, "cannot write %s\n", path.ptr);
            }
        }
    }

    void load(ref Renderer renderer, uint frame) {
        if ((frame & (frame - 1)) == 0) {
            write(renderer, "load", frame);
        }
    }

    void flight(ref Renderer renderer, uint frame) {
        if (frame % FRAMES_FLIGHT_EVERY == 0) {
            write(renderer, "flight", frame);
        }
    }
}

ExitStatus benchLoad(Arguments arguments) {
    ExitStatus work(FILE* report, ref Renderer renderer) {
        return benchLoadWith(arguments, report, renderer);
    }
    return withOffscreen!work(arguments, cast(uint) arguments.benchWidth, cast(uint) arguments.benchHeight);
}

ExitStatus benchLoadWith(Arguments arguments, FILE* report, ref Renderer renderer) {
    ClientConfig config;
    Game game = Game.make(arguments.worldgen, config.reach);
    game.world.renderRadius = arguments.renderRadius;
    ExitStatus status = placedStatus(game, arguments);
    FILE* noise = report;
    if (arguments.detail == Detail.checks) {
        noise = fopen(NULL_DEVICE, "w");
        if (noise is null) {
            fprintf(stderr, "cannot open %s\n", NULL_DEVICE.ptr);
            status = ExitStatus.failed;
        }
    }
    if (status == ExitStatus.ok && arguments.from !is null) {
        status = goTo(noise, game, *arguments.from);
    }
    Sampler sampler;
    if (status == ExitStatus.ok) {
        if (arguments.profiling == Profiling.on) {
            sampler.start();
        }
        reportHangAfter(BENCH_TIME_LIMIT_SECONDS);
        BenchSummary summary;
        BenchFrames frames = BenchFrames(arguments.framesPrefix, cast(uint) arguments.benchWidth, cast(uint) arguments.benchHeight);
        measureLoad(noise, report, renderer, game, arguments.detail, summary, frames);
        if (arguments.profiling == Profiling.on) {
            sampler.report(report, "load");
            sampler.start();
        }
        Flags!Key forward;
        forward.set(Key.forward);
        measurePlay(noise, report, renderer, game, MovementMode.walk, Flags!Key.init, "still", arguments.detail, summary.still);
        measureEdits(report, renderer, game);
        measurePlay(noise, report, renderer, game, MovementMode.walk, forward, "walking", arguments.detail, summary.walking);
        measurePlay(noise, report, renderer, game, MovementMode.fly, forward, "flying", arguments.detail, summary.flying);
        if (arguments.profiling == Profiling.on) {
            sampler.report(report, "play");
            sampler.start();
        }
        fflush(report);
        if (arguments.flightSpeed > 0) {
            game.character.noclipSpeed = Speed(arguments.flightSpeed);
        }
        measureFlight(noise, report, renderer, game, arguments.detail, cast(uint) arguments.flightLegs, summary, frames);
        if (arguments.profiling == Profiling.on) {
            sampler.report(report, "flight");
            sampler.start();
        }
        measureSettle(noise, report, renderer, game, arguments.detail, summary);
        if (arguments.profiling == Profiling.on) {
            sampler.report(report, "settle");
            sampler.start();
        }
        measurePlay(noise, report, renderer, game, game.mode, Flags!Key.init, "rest", arguments.detail, summary.rest);
        if (arguments.profiling == Profiling.on) {
            sampler.report(report, "rest");
        }
        summary.fallback = tileCounts(game.world.graph).fallback;
        summary.print(report);
    }
    if (noise !is null && noise != report) {
        fclose(noise);
    }
    sampler.release();
    if (status == ExitStatus.ok) {
        status = grownStatus(game, arguments);
    }
    game.release();
    return status;
}

ExitStatus goTo(FILE* report, ref Game game, ref const NamedScript place) {
    game.supply = ChunkSupply.onDemand;
    double start = nowSeconds();
    Script script = Script.make(&game, report);
    ExitStatus status = script.run(place.run);
    fprintf(report, "went to %.*s in %.2fs, which grew %zu brushes\n", cast(int) place.name.length, place.name.ptr, nowSeconds() - start, game.world.graph.structures.blueprint.placed.brushes.length);
    game.supply = ChunkSupply.streamed;
    return status;
}

immutable float[3] NEAR_RADII = [1, 2, 4];

enum Finish : ubyte {
    drawn,
    whole,
}

struct NearestDone {
    Maybe!uint[NEAR_RADII.length][Finish.max + 1] at;
    double milliseconds = 0;

    void note(ref const LocalWorld world, uint frame) {
        import base.clock : nowMilliseconds;
        double began = nowMilliseconds();
        foreach (finish; [Finish.drawn, Finish.whole]) {
            foreach (index, radius; NEAR_RADII) {
                if (!at[finish][index].exists && (index == 0 || at[finish][index - 1].exists) && isDrawnWithin(world, radius, finish)) {
                    at[finish][index] = Maybe!uint.of(frame);
                }
            }
        }
        milliseconds += nowMilliseconds() - began;
    }

    void print(FILE* output, uint frames) const {
        foreach (index, radius; NEAR_RADII) {
            fprintf(output, "nearest: chunks in range within %.0f of the camera all drawn lit and not queued at frame %u, all whole at frame %u, of %u frames (%u: not by then)\n", cast(double) radius, reachedBy(at[Finish.drawn][index], frames + 1), reachedBy(at[Finish.whole][index], frames + 1), frames, frames + 1);
        }
    }
}

bool isDrawnWithin(ref const LocalWorld world, float radius, Finish finish) {
    import core.stdc.math : coshf;
    import common.neighbors : needsMesh;
    import common.node : Chunk, ChunkSlot, ChunkState;
    import geometry.honeycomb : CORNER_COUNT, Corner, NODE_RADIUS, cubeToNode;
    import geometry.lorentz : Point, Vec4;
    if (!world.cameraNearbyIndex().exists) {
        return false;
    }
    const(Graph)* graph = &world.graph;
    Point!float camera = world.cameraInNearbyFrame() * Point!float.origin();
    float middle = graph.layout.gridToCube(graph.layout.dimension * 0.5f);
    foreach (ref node; world.cachedNodes) {
        if ((node.transform * Point!float.origin()).coshDistance(camera) < coshf(radius + NODE_RADIUS) && graph.chunks.has(node.slot)) {
            foreach (corner; 0 .. CORNER_COUNT) {
                ChunkSlot chunk = ChunkSlot(node.slot, cast(Corner) corner);
                Point!float centre = (node.transform.m * (cubeToNode(cast(Corner) corner) * Vec4!float([middle, middle, middle, 1]))).toPoint();
                if (centre.coshDistance(camera) < coshf(radius) && world.streamer.isInRange(*graph, node, cast(Corner) corner)) {
                    const(Chunk)* held = graph.chunks.at(chunk);
                    if (held.state != ChunkState.populated || ((*graph).needsMesh(chunk) && !isFinished(held, finish))) {
                        return false;
                    }
                }
            }
        }
    }
    return true;
}

bool isFinished(const(Chunk)* held, Finish finish) {
    final switch (finish) {
        case Finish.drawn:
            return held.drawn != Drawn.none && !held.isQueued;
        case Finish.whole:
            return held.drawn == Drawn.whole;
    }
}

uint reachedBy(Maybe!uint seen, uint lastFrame) {
    if (seen.exists) {
        return seen.value;
    } else {
        return lastFrame;
    }
}

void measureLoad(FILE* report, FILE* checks, ref Renderer renderer, ref Game game, Detail detail, ref BenchSummary summary, ref BenchFrames shots) {
    PhaseTimes step;
    PhaseTimes render;
    PhaseTimes frame;
    RenderBreakdown breakdown;
    uint frames = 0;
    Maybe!uint nearbyFrame;
    Maybe!uint generatedFrame;
    NearestDone nearest;
    game.world.phases = StepPhases.init;
    PhaseTimes stepCpu;
    SlowFrames slow = SlowFrames(LOAD_SLOW_MS);
    SlowestMesh sky;
    SlowestMesh*[1] tallies = [&sky];
    renderer.meshes.batch.tally = PassTally.init;
    double start = nowSeconds();
    do {
        double frameStart = nowSeconds();
        double cpuStart = threadCpuMilliseconds();
        NearbyStats before = game.world.nearbyStats;
        game.step(FrameInput.init, Time(cast(float) BENCH_FRAME_SECONDS));
        stepCpu.add(threadCpuMilliseconds() - cpuStart);
        double stepped = nowSeconds();
        renderer.beginFrame();
        renderer.render(game.world, game.character.walkSpeed, Time(cast(float) BENCH_FRAME_SECONDS));
        double rendered = nowSeconds();
        noteSlowest(renderer, tallies[]);
        step.add((stepped - frameStart) * MILLISECONDS_PER_SECOND);
        render.add((rendered - stepped) * MILLISECONDS_PER_SECOND);
        frame.add((rendered - frameStart) * MILLISECONDS_PER_SECOND);
        breakdown.add(renderer.frameTimes);
        slow.note(report, frames, (stepped - frameStart) * MILLISECONDS_PER_SECOND, (rendered - stepped) * MILLISECONDS_PER_SECOND, game.world, before, renderer.frameTimes, detail);
        frames += 1;
        shots.load(renderer, frames);
        nearest.note(game.world, frames);
        if (!nearbyFrame.exists && game.world.nearbyStage != NearbyStage.initial) {
            nearbyFrame = Maybe!uint.of(frames);
        }
        if (!generatedFrame.exists && game.world.isWorldgenSettled()) {
            generatedFrame = Maybe!uint.of(frames);
        }
        if (frames % BENCH_PROGRESS_FRAMES == 0) {
            fprintf(report, "loading: frame %u at %.1fs, nearby %zu nodes, %u chunks in flight, %u meshes queued\n", frames, nowSeconds() - start, game.world.cachedNodes.length, game.world.streamer.inFlight, renderer.meshBacklog());
            fflush(report);
        }
        pauseUntilFrameEnd(game.world, frameStart);
    } while (renderer.meshBacklog() > 0 || !game.world.isWorldgenSettled());
    double elapsed = nowSeconds() - start - nearest.milliseconds / MILLISECONDS_PER_SECOND;
    uint dense = 0;
    foreach (index; 0 .. cast(size_t) game.world.graph.chunks.blockCount * CORNER_COUNT) {
        if (!game.world.graph.chunks.records.at(index).voxels.isUniform()) {
            dense += 1;
        }
    }
    fprintf(checks, "bench-load frames=%u wall=%.2fs nodes=%u dense_chunks=%u meshed=%u faces=%u\n", frames, elapsed, game.world.graph.slotCount, dense, renderer.meshes.meshedChunks, renderer.meshes.allocator.used());
    fprintf(report, "nearby set complete at frame %u, worldgen settled at frame %u, meshing done at frame %u\n", reachedBy(nearbyFrame, frames), reachedBy(generatedFrame, frames), frames);
    nearest.print(checks, frames);
    sky.printSlowest(checks, "load");
    printPassTally(checks, "load", renderer.meshes.batch.tally);
    summary.loadFrames = frames;
    summary.loadSeconds = elapsed;
    summary.load = PhaseSummary.of(slow.count, renderer.meshes.meshedChunks, renderer.meshes.batch.tally);
    summary.loaded = checkMeshes(checks, renderer, game.world);
    printWaits(checks, "load", game.world.graph);
    printMemory(report, game.world);
    final switch (detail) {
        case Detail.full:
            printMemoryParts(report, game.world, renderer);
            printShells(report, game.world, renderer);
            printWorldStats(report, game.world);
            break;
        case Detail.brief:
        case Detail.checks:
            printTileCounts(report, game.world);
            break;
    }
    fprintf(checks, "frame avg=%.2fms worst=%.2fms, %u over %.0fms\n", frame.averageMs(), frame.worstMs, slow.count, LOAD_SLOW_MS);
    summary.loadSlow = slow.count;
    summary.loadWorst = frame.worstMs;
    fprintf(report, "step avg=%.2fms worst=%.2fms, of which main thread cpu avg=%.2fms\n", step.averageMs(), step.worstMs, stepCpu.averageMs());
    fprintf(report, "render avg=%.2fms worst=%.2fms\n", render.averageMs(), render.worstMs);
    breakdown.print(report);
}

enum uint MOST_EDIT_FRAMES = 120;
enum string EDIT_LAMP = "base:light-panel";

struct EditTarget {
    ChunkSlot slot;
    Cell cell;
    Material material;
}

Maybe!EditTarget editTargetNear(ref Renderer renderer, ref Game game) {
    Graph* graph = &game.world.graph;
    ubyte dimension = graph.layout.dimension;
    const(NearbyScratch)* nearby = &game.world.nearby[game.world.published];
    Point!float camera = game.world.cameraInNearbyFrame() * Point!float.origin();
    float nearest = float.max;
    MaybeIndex!uint chosen;
    foreach (chunkIndex; renderer.meshes.drawableChunks.slice()) {
        const(RenderChunk)* entry = renderer.meshes.chunks.at(chunkIndex);
        MaybeIndex!uint index = nearby.indexOf(entry.slot);
        if (entry.faceCount > 0 && !entry.marks.has(ChunkMark.coarse) && index.exists) {
            float apart = camera.coshDistance(nearby.nodes.ptr[index.value].transform * (cast(Corner)(chunkIndex % CORNER_COUNT)).cubeCenter);
            if (apart < nearest) {
                nearest = apart;
                chosen = MaybeIndex!uint.of(chunkIndex);
            }
        }
    }
    Maybe!EditTarget made;
    if (chosen.exists) {
        ChunkSlot slot = ChunkSlot(renderer.meshes.chunks.at(chosen.value).slot, cast(Corner)(chosen.value % CORNER_COUNT));
        Mesher mesher;
        mesher.setup(dimension);
        foreach (ref quad; mesher.mesh(*graph, slot, Level.fine).quads) {
            Vec3!int open = quad.voxel();
            if (signOf(quad) < 0) {
                open[quad.axis()] -= 1;
            }
            if (!made.exists && open[quad.axis()] >= 0 && open[quad.axis()] < dimension && quad.material() != Material.none && graph.chunks.at(slot).voxels.at(cellIndex(dimension, open.x, open.y, open.z)) == Material.none) {
                made = Maybe!EditTarget.of(EditTarget(slot, Cell(cast(ubyte) open.x, cast(ubyte) open.y, cast(ubyte) open.z), materialNamed(EDIT_LAMP)));
            }
        }
        mesher.release();
    }
    return made;
}

uint framesUntilDrawn(ref Renderer renderer, ref Game game, ChunkSlot slot) {
    MaybeIndex!uint block = game.world.graph.chunks.blockOf(slot.slot);
    uint chunkIndex = renderer.meshes.renderBlocks.ptr[block.value].value * CORNER_COUNT + slot.corner;
    uint meshings = renderer.meshes.chunks.at(chunkIndex).meshings;
    FrameInput input;
    double last = nowSeconds();
    uint drawn = 0;
    uint frame = 0;
    while (frame < MOST_EDIT_FRAMES && drawn == 0) {
        double frameStart = nowSeconds();
        game.world.paceBy(renderer.frameTimes.fenceWaitMs);
        Time dt = Time(cast(float) lowerOf(frameStart - last, cast(double) MOST_STEP_SECONDS));
        last = frameStart;
        game.step(input, dt);
        renderer.beginFrame();
        renderer.render(game.world, game.character.walkSpeed, dt);
        frame += 1;
        if (drawn == 0 && renderer.meshes.chunks.at(chunkIndex).meshings != meshings) {
            drawn = frame;
        }
        sleepUntilFrameEnd(frameStart);
    }
    return drawn;
}

void measureEdits(FILE* report, ref Renderer renderer, ref Game game) {
    Maybe!EditTarget target = editTargetNear(renderer, game);
    if (target.exists) {
        ChunkId chunk = ChunkId(game.world.graph.idAt(target.value.slot.slot), target.value.slot.corner);
        game.world.setVoxel(chunk, target.value.cell, target.value.material);
        uint placed = framesUntilDrawn(renderer, game, target.value.slot);
        game.world.setVoxel(chunk, target.value.cell, Material.none);
        uint broken = framesUntilDrawn(renderer, game, target.value.slot);
        fprintf(report, "edit: a block (%.*s) placed in the open cell before a face of the drawn fine chunk nearest the camera: its chunk's new mesh drawn in frame %u after the edit; broken again: frame %u (0: not within %u frames)\n", cast(int) EDIT_LAMP.length, EDIT_LAMP.ptr, placed, broken, MOST_EDIT_FRAMES);
    } else {
        fprintf(report, "edit: no drawn fine chunk with an open cell before a solid face near the camera\n");
    }
}

struct PlayTimes {
    PhaseTimes frame;
    PhaseTimes step;
    PhaseTimes render;
    PhaseTimes chunkUpdate;
    PhaseTimes fenceWait;
    PhaseTimes gpu;
    PhaseTimes cull;
    PhaseTimes scene;
    PhaseTimes far;
    PhaseTimes fog;
    PhaseTimes post;
    PhaseTimes readback;

    void addGpu(GpuTimes times) {
        readback.add(times.readbackMs);
        gpu.add(times.frameMs);
        cull.add(times.cullMs);
        scene.add(times.sceneMs);
        far.add(times.farMs);
        fog.add(times.fogMs);
        post.add(times.postMs);
    }
}

void measurePlay(FILE* report, FILE* checks, ref Renderer renderer, ref Game game, MovementMode mode, Flags!Key held, string name, Detail detail, ref PhaseSummary summary) {
    game.mode = mode;
    FrameInput input;
    input.held = held;
    PlayTimes times;
    PhaseTimes stepCpu;
    SlowFrames slow;
    SlowestMesh sky;
    SlowestMesh*[1] tallies = [&sky];
    double last = nowSeconds();
    double began = last;
    uint meshedBefore = renderer.meshes.meshedChunks;
    ulong requeuedBefore = game.world.graph.chunks.waits.requeued;
    ulong[Wake.max + 1] wokenBefore = game.world.graph.chunks.waits.requeuedBy;
    double travelBefore = game.world.streamer.travel;
    renderer.meshes.meshTally = MeshTally(renderer.meshes.meshedChunks);
    renderer.meshes.batch.tally = PassTally.init;
    game.world.phases = StepPhases.init;
    foreach (frame; 0 .. BENCH_PLAY_FRAMES) {
        double frameStart = nowSeconds();
        game.world.paceBy(renderer.frameTimes.fenceWaitMs);
        Time dt = Time(cast(float) lowerOf(frameStart - last, cast(double) MOST_STEP_SECONDS));
        last = frameStart;
        double cpuStart = threadCpuMilliseconds();
        NearbyStats before = game.world.nearbyStats;
        game.step(input, dt);
        stepCpu.add(threadCpuMilliseconds() - cpuStart);
        double stepped = nowSeconds();
        renderer.beginFrame();
        double begun = nowSeconds();
        renderer.render(game.world, game.character.walkSpeed, dt);
        double rendered = nowSeconds();
        noteSlowest(renderer, tallies[]);
        slow.note(report, frame, (stepped - frameStart) * MILLISECONDS_PER_SECOND, (rendered - stepped) * MILLISECONDS_PER_SECOND, game.world, before, renderer.frameTimes, detail);
        times.frame.add((rendered - frameStart) * MILLISECONDS_PER_SECOND);
        times.fenceWait.add(renderer.frameTimes.fenceWaitMs);
        times.step.add((stepped - frameStart) * MILLISECONDS_PER_SECOND);
        times.render.add((rendered - begun) * MILLISECONDS_PER_SECOND);
        times.chunkUpdate.add(renderer.frameTimes.chunkUpdateMs);
        times.addGpu(renderer.frameTimes.gpu);
        sleepUntilFrameEnd(frameStart);
    }
    double seconds = nowSeconds() - began;
    uint applied = renderer.meshes.meshedChunks - meshedBefore;
    ulong requeued = game.world.graph.chunks.waits.requeued - requeuedBefore;
    fprintf(checks, "%.*s: %u of %u frames over %.1fms; meshes applied %u (%.0f a second), requeued for what they lacked %llu, queued now %u; travel %.9f to %.9f\n", cast(int) name.length, name.ptr, slow.count, BENCH_PLAY_FRAMES, FRAME_DEADLINE_MS, applied, applied / seconds, requeued, renderer.meshBacklog(), travelBefore, game.world.streamer.travel);
    slow.parts.print(checks, name);
    printMeshTally(checks, name, renderer.meshes.meshTally, wokenBefore, game.world.graph.chunks.waits.requeuedBy);
    printPassTally(checks, name, renderer.meshes.batch.tally);
    summary = PhaseSummary.of(slow.count, applied, renderer.meshes.batch.tally);
    summary.gpu = times.gpu.averageMs();
    sky.printSlowest(checks, name);
    const(StepPhases)* phases = &game.world.phases;
    fprintf(checks, "%.*s: step phases avg/worst paint ahead %.2f/%.2fms, nearby %.2f/%.2fms, streamer %.2f/%.2fms, evict %.2f/%.2fms\n", cast(int) name.length, name.ptr, phases.paint.averageMs(), phases.paint.worstMs, phases.nearby.averageMs(), phases.nearby.worstMs, phases.streamer.averageMs(), phases.streamer.worstMs, phases.evict.averageMs(), phases.evict.worstMs);
    fprintf(checks, "%.*s: frame avg=%.2fms worst=%.2fms (%.0f frames a second), fence wait %.2fms, step %.2fms (main thread cpu %.2f) worst %.2fms, render cpu %.2fms (chunk update %.2f) worst %.2fms\n", cast(int) name.length, name.ptr, times.frame.averageMs(), times.frame.worstMs, MILLISECONDS_PER_SECOND / times.frame.averageMs(), times.fenceWait.averageMs(), times.step.averageMs(), stepCpu.averageMs(), times.step.worstMs, times.render.averageMs(), times.chunkUpdate.averageMs(), times.render.worstMs);
    fprintf(report, "%.*s: gpu frame avg=%.2fms worst=%.2fms: cull %.2f, scene %.2f, far field %.2f, fog %.2f, post %.2f, readback %.2f\n", cast(int) name.length, name.ptr, times.gpu.averageMs(), times.gpu.worstMs, times.cull.averageMs(), times.scene.averageMs(), times.far.averageMs(), times.fog.averageMs(), times.post.averageMs(), times.readback.averageMs());
}

void measureFlight(FILE* report, FILE* checks, ref Renderer renderer, ref Game game, Detail detail, uint legs, ref BenchSummary summary, ref BenchFrames shots) {
    game.mode = MovementMode.noclip;
    uint late = 0;
    SlowestMesh flight;
    ulong[Wake.max + 1] wokenBefore = game.world.graph.chunks.waits.requeuedBy;
    renderer.meshes.meshTally = MeshTally(renderer.meshes.meshedChunks);
    renderer.meshes.batch.tally = PassTally.init;
    LateParts parts;
    StageTimes stages;
    foreach (leg; 0 .. legs) {
        fprintf(report, "flight leg %u from depth %u, %.2f above the ground, %.2f from the anchor:\n", leg + 1, game.world.graph.depthOf(game.world.graph.slotOf(game.characterState.position.node).value), cast(double) game.altitude.value, acosh(farEyeOf(game.world).c[3]));
        late += measureLeg(report, renderer, game, detail, flight, summary.within, parts, stages, shots, leg * BENCH_MOVE_FRAMES);
        summary.legs += 1;
        printWaits(checks, "leg", game.world.graph);
        printMemory(report, game.world);
        printTileCounts(report, game.world);
        printStuckTiles(report, game.world);
        fflush(report);
    }
    fprintf(checks, "flight: %u of %u frames over %.1fms\n", late, legs * BENCH_MOVE_FRAMES, FRAME_DEADLINE_MS);
    parts.print(checks, "flight");
    stages.print(checks, "flight", renderer.meshes.batch.tally);
    printMeshTally(checks, "flight", renderer.meshes.meshTally, wokenBefore, game.world.graph.chunks.waits.requeuedBy);
    printPassTally(checks, "flight", renderer.meshes.batch.tally);
    summary.flight = PhaseSummary.of(late, 0, renderer.meshes.batch.tally);
    flight.printSlowest(checks, "flight");
}

void settleFrame(ref Renderer renderer, ref Game game, SlowestMesh*[] tallies) {
    double frameStart = nowSeconds();
    game.step(FrameInput.init, Time(cast(float) BENCH_FRAME_SECONDS));
    renderer.beginFrame();
    renderer.render(game.world, game.character.walkSpeed, Time(cast(float) BENCH_FRAME_SECONDS));
    noteSlowest(renderer, tallies);
    pauseUntilFrameEnd(game.world, frameStart);
}

void measureSettle(FILE* report, FILE* checks, ref Renderer renderer, ref Game game, Detail detail, ref BenchSummary summary) {
    SlowestMesh sky;
    SlowestMesh*[1] tallies = [&sky];
    AwaitedTally awaitedBefore = game.world.streamer.awaitedTally;
    float cutBefore = game.world.radiusCut;
    NearbyStats statsBefore = game.world.nearbyStats;
    ulong[Wake.max + 1] wokenBefore = game.world.graph.chunks.waits.requeuedBy;
    renderer.meshes.meshTally = MeshTally(renderer.meshes.meshedChunks);
    renderer.meshes.batch.tally = PassTally.init;
    settleFrame(renderer, game, tallies[]);
    uint frames = 1;
    while (frames < BENCH_SETTLE_FRAMES && (renderer.meshBacklog() > 0 || !game.world.isWorldgenSettled())) {
        if (frames + SETTLE_SNAPSHOT_FRAMES == BENCH_SETTLE_FRAMES) {
            printUnsettled(checks, renderer, game.world, frames);
        }
        settleFrame(renderer, game, tallies[]);
        frames += 1;
    }
    if (frames == BENCH_SETTLE_FRAMES) {
        printUnsettled(checks, renderer, game.world, frames);
    }
    printMeshTally(checks, "settle", renderer.meshes.meshTally, wokenBefore, game.world.graph.chunks.waits.requeuedBy);
    printPassTally(checks, "settle", renderer.meshes.batch.tally);
    summary.settle = PhaseSummary.of(0, 0, renderer.meshes.batch.tally);
    summary.settleFrames = frames;
    sky.printSlowest(checks, "settle");
    LoadedAround around;
    around.count(game.world);
    fprintf(checks, "stopped after the flight for %u frames (at most %u): %s, nearby %zu nodes reaching %.2f\n", frames, BENCH_SETTLE_FRAMES, textFor(game.world.isWorldgenSettled(), "settled", "still loading"), game.world.cachedNodes.length, cast(double)(game.world.loadRadius() - game.world.radiusCut));
    printSettledSet(checks, game.world, awaitedBefore, cutBefore, statsBefore);
    around.print(report);
    around.release();
    summary.settled = checkMeshes(checks, renderer, game.world);
    printWaits(checks, "settle", game.world.graph);
    printMemory(report, game.world);
    if (detail == Detail.full) {
        printMemoryParts(report, game.world, renderer);
        printShells(report, game.world, renderer);
    }
}

struct SlowestMesh {
    MeshCost slowest;

    void printSlowest(FILE* report, const(char)[] name) const {
        fprintf(report, "%.*s: slowest mesh %.2fms, %u faces, %s\n", cast(int) name.length, name.ptr, slowest.milliseconds, slowest.faces, textFor(slowest.level == Level.fine, "fine", "coarse"));
    }
}

void noteSlowest(ref Renderer renderer, SlowestMesh*[] tallies) {
    foreach (tally; tallies) {
        if (renderer.meshes.batch.slowest.milliseconds > tally.slowest.milliseconds) {
            tally.slowest = renderer.meshes.batch.slowest;
        }
    }
    renderer.meshes.batch.slowest = MeshCost.init;
}

struct PhaseSummary {
    uint late;
    uint applied;
    double perFrame = 0;
    double joinAverage = 0;
    double joinWorst = 0;
    double gpu = 0;
    double tailWorst = 0;
    double applyAverage = 0;
    double applyWorst = 0;

    static PhaseSummary of(uint late, uint applied, ref const PassTally tally) {
        return PhaseSummary(late, applied, tally.appliedBacklogged / cast(double) higherOf(tally.backlogged, 1u), tally.join.averageMs(), tally.join.worstMs, 0, tally.tail.worstMs, tally.applying.averageMs(), tally.applying.worstMs);
    }
}

struct BenchSummary {
    uint loadFrames;
    double loadSeconds = 0;
    uint loadSlow;
    double loadWorst = 0;
    MeshChecks loaded;
    MeshChecks settled;
    PhaseSummary load;
    PhaseSummary still;
    PhaseSummary walking;
    PhaseSummary flying;
    PhaseSummary flight;
    PhaseSummary settle;
    PhaseSummary rest;
    uint settleFrames;
    double within = 0;
    uint legs;
    uint fallback;

    void print(FILE* report) const {
        fprintf(report, "summary: load %u frames %.2fs worst %.1fms, %u over %.0fms, %.1f a frame, join %.2f/%.2fms; after load stale=%u unwoken %u; late of 300 still %u walking %u flying %u, applied a frame %.1f %.1f %.1f, join avg/worst %.3f/%.2f %.3f/%.2f %.3f/%.2f, gpu still %.2fms; flight late %u, %.1f a frame, join %.3f/%.2fms, meshing past the stop worst %.2fms, settle and apply %.3f/%.2fms, loaded within 4 avg %.0f; settle %u frames, %.1f a frame, join %.3f/%.2fms, stale=%u unwoken %u; rest late %u applied %u; tiles painted when needed %u\n", loadFrames, loadSeconds, loadWorst, loadSlow, LOAD_SLOW_MS, load.perFrame, load.joinAverage, load.joinWorst, loaded.stale, loaded.unwoken, still.late, walking.late, flying.late, still.perFrame, walking.perFrame, flying.perFrame, still.joinAverage, still.joinWorst, walking.joinAverage, walking.joinWorst, flying.joinAverage, flying.joinWorst, still.gpu, flight.late, flight.perFrame, flight.joinAverage, flight.joinWorst, flight.tailWorst, flight.applyAverage, flight.applyWorst, within / higherOf(legs, 1u), settleFrames, settle.perFrame, settle.joinAverage, settle.joinWorst, settled.stale, settled.unwoken, rest.late, rest.applied, fallback);
    }
}

uint measureLeg(FILE* report, ref Renderer renderer, ref Game game, Detail detail, ref SlowestMesh flight, ref double within, ref LateParts late, ref StageTimes stages, ref BenchFrames shots, uint flown) {
    SlowestMesh sky;
    SlowestMesh*[2] tallies = [&sky, &flight];
    PhaseTimes moving;
    PhaseTimes movingStep;
    PhaseTimes movingRender;
    RenderBreakdown breakdown;
    LoadedAround around;
    SlowFrames slow;
    uint backloggedFrames = 0;
    FrameInput forward;
    forward.held.set(Key.forward);
    game.world.phases = StepPhases.init;
    PhaseTimes stepCpu;
    NearbyStats start = game.world.nearbyStats;
    foreach (frame; 0 .. BENCH_MOVE_FRAMES) {
        double frameStart = nowSeconds();
        double cpuStart = threadCpuMilliseconds();
        NearbyStats before = game.world.nearbyStats;
        game.step(forward, Time(cast(float) BENCH_FRAME_SECONDS));
        stepCpu.add(threadCpuMilliseconds() - cpuStart);
        double stepped = nowSeconds();
        renderer.beginFrame();
        renderer.render(game.world, game.character.walkSpeed, Time(cast(float) BENCH_FRAME_SECONDS));
        double rendered = nowSeconds();
        noteSlowest(renderer, tallies[]);
        moving.add((rendered - frameStart) * MILLISECONDS_PER_SECOND);
        movingStep.add((stepped - frameStart) * MILLISECONDS_PER_SECOND);
        movingRender.add((rendered - stepped) * MILLISECONDS_PER_SECOND);
        slow.note(report, frame, (stepped - frameStart) * MILLISECONDS_PER_SECOND, (rendered - stepped) * MILLISECONDS_PER_SECOND, game.world, before, renderer.frameTimes, detail);
        stages.add(game.world, renderer.frameTimes);
        breakdown.add(renderer.frameTimes);
        shots.flight(renderer, flown + frame + 1);
        if (renderer.meshBacklog() > 0 || !game.world.isWorldgenSettled()) {
            backloggedFrames += 1;
        }
        paceFrame(game.world, frameStart);
        if (frame % CENSUS_INTERVAL == 0) {
            around.count(game.world);
        }
        sleepUntilFrameEnd(frameStart);
    }
    fprintf(report, "moving noclip: frame avg=%.2fms worst=%.2fms, %u of %u frames with loading pending, %u over %.1fms\n", moving.averageMs(), moving.worstMs, backloggedFrames, BENCH_MOVE_FRAMES, slow.count, FRAME_DEADLINE_MS);
    breakdown.printGpu(report);
    around.print(report);
    within += cast(double) around.total[CENSUS_RADII.length - 1] / higherOf(around.samples, 1u);
    fprintf(report, "  drawn chunks %u\n", renderer.meshes.drawableCount);
    if (detail == Detail.full) {
        fprintf(report, "moving step avg=%.2fms worst=%.2fms (main thread cpu avg=%.2fms), render avg=%.2fms worst=%.2fms\n", movingStep.averageMs(), movingStep.worstMs, stepCpu.averageMs(), movingRender.averageMs(), movingRender.worstMs);
        printRebuilds(report, start, game.world.nearbyStats);
        breakdown.print(report);
        fprintf(report, "  drawable chunks %u, %zu of them waiting for their node\n", renderer.meshes.drawableCount, renderer.meshes.unlisted.length);
        printMemory(report, game.world);
        printWorldStats(report, game.world);
    }
    around.release();
    late.add(slow.parts);
    return slow.count;
}
