module check.loading;

import core.stdc.math : acosh, coshf;
import core.stdc.stdio : FILE, fclose, fflush, fopen, fprintf, snprintf, stderr, stdout;
import base.clock : MILLISECONDS_PER_SECOND, PhaseTimes, nowMilliseconds, nowSeconds, threadCpuMilliseconds;
import base.flags : Flags;
import base.maybe : Maybe, MaybeIndex;
import base.names : textFor;
import base.numbers : higherOf, lowerOf;
import base.units : Speed, Time;
import base.vector3 : Vec3;
import bindings.platform : VkExtent2D;
import caapi.content : Content;
import caapi.files : Path;
import caapi.pictures : writePicture;
import check.claims : Ledger;
import check.loadmemory : denseChunkCount, printMemory, printMemoryParts, printShells;
import check.loadmeshes : CENSUS_RADII, LoadedAround, MeshChecks, checkMeshes, printSettledSet, printUnsettled, printWaits;
import check.loadplaces : LOAD_PLACES;
import check.loadreport : LateParts, SlowFrames, StageTimes, printLight, printMeshTally, printPassTally, printRebuilds, printStuckTiles, printTileCounts, printWorldStats;
import check.options : Arguments, Detail, isSelected;
import check.pictures : offscreen;
import check.script : NamedScript, Script;
import client.arguments : ExitStatus, REPORT_UNOPENED, closeReport, exitStatus, openReport;
import client.farview : farEyeOf;
import client.graphics.renderer : FrameTimes, GpuTimes, Renderer;
import client.graphics.voxels.drawlist : ChunkMark, MeshTally, RenderChunk;
import client.growing : growthProblem, tileCounts;
import client.meshing : Mesher, signOf;
import client.meshpass : MeshCost, PassTally;
import client.sampler : Profiling, Sampler;
import client.spare : spendSpare;
import client.streaming : AwaitedTally, LIT_MARGIN;
import client.structures : StructureProblem;
import client.system : pauseFor;
import client.tasks : usableWorkers;
import client.world : LocalWorld, NearbyStage, NearbyStats, StepPhases;
import common.character.controller : MovementMode;
import common.chunks : Cause, Wake;
import common.graph : Graph;
import common.material : Material;
import common.neighbors : needsMesh;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, Drawn, Level, cellIndex;
import common.traversal : NearbyNode, NearbyScratch;
import geometry.cube : Cell;
import geometry.honeycomb : CORNER_COUNT, Corner, NODE_RADIUS, cubeCenter, cubeToNode;
import geometry.lorentz : Point, Vec4;
import plugins.controls.config : ClientConfig;
import plugins.controls.keys : FrameInput, Key;
import plugins.session.game : ChunkSupply, Game, MOST_STEP_SECONDS;
import plugins.session.restart : placeStructure;

version (Windows) {
    enum string NULL_DEVICE = "NUL";
} else {
    enum string NULL_DEVICE = "/dev/null";
}

enum double BENCH_FRAME_SECONDS = 1.0 / 60.0;
enum uint BENCH_MOVE_FRAMES = 300;
enum uint BENCH_PLAY_FRAMES = 300;
enum uint BENCH_SETTLE_FRAMES = 3600;
enum uint BENCH_PROGRESS_FRAMES = 100;
enum uint SETTLE_SNAPSHOT_FRAMES = 300;
enum uint CENSUS_INTERVAL = 10;
enum double FRAME_DEADLINE_MS = 1000.0 / 60.0;
enum double LOAD_SLOW_MS = 100.0;
enum uint SLOW_FRAMES_SHOWN = 6;
enum double MOST_LOAD_SECONDS = 300;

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
    spendSpare(world, FRAME_DEADLINE_MS);
    sleepUntilFrameEnd(frameStart);
}

struct SpareTally {
    uint overrun;
    double worstMs = 0;

    void spend(ref LocalWorld world, double frameStart) {
        if ((nowSeconds() - frameStart) * MILLISECONDS_PER_SECOND < FRAME_DEADLINE_MS) {
            spendSpare(world, FRAME_DEADLINE_MS);
            double past = (nowSeconds() - frameStart) * MILLISECONDS_PER_SECOND - FRAME_DEADLINE_MS;
            if (past > 0) {
                overrun += 1;
                worstMs = higherOf(worstMs, past);
            }
        }
    }

    void print(FILE* report, const(char)[] name) const {
        fprintf(report, "%.*s: work in the time left over ran past the end of %u frames, by %.2fms at worst\n", cast(int) name.length, name.ptr, overrun, worstMs);
    }
}

struct FrameMarks {
    NearbyStats before;
    double stepCpuMs = 0;
    double stepped = 0;
    double begun = 0;
    double rendered = 0;
}

FrameMarks benchFrame(ref Renderer renderer, ref Game game, FrameInput input, Time dt) {
    FrameMarks marks;
    marks.before = game.world.nearbyStats;
    double cpuStart = threadCpuMilliseconds();
    game.step(input, dt);
    marks.stepCpuMs = threadCpuMilliseconds() - cpuStart;
    marks.stepped = nowSeconds();
    renderer.beginFrame();
    marks.begun = nowSeconds();
    renderer.render(game.world, game.character.walkSpeed, dt);
    marks.rendered = nowSeconds();
    return marks;
}

struct RenderBreakdown {
    PhaseTimes fenceWait;
    PhaseTimes chunkUpdate;
    PhaseTimes gpuFrame;
    PhaseTimes gpuCull;
    PhaseTimes gpuScene;
    PhaseTimes gpuFar;
    PhaseTimes gpuCompose;
    PhaseTimes gpuPost;

    void add(FrameTimes times) {
        fenceWait.add(times.fenceWaitMs);
        chunkUpdate.add(times.chunkUpdateMs);
        gpuFrame.add(times.gpu.frameMs);
        gpuCull.add(times.gpu.cullMs);
        gpuScene.add(times.gpu.sceneMs);
        gpuFar.add(times.gpu.farMs);
        gpuCompose.add(times.gpu.composeMs);
        gpuPost.add(times.gpu.postMs);
    }

    void print(FILE* report) const {
        fprintf(report, "  fence wait avg=%.2fms worst=%.2fms, chunk update avg=%.2fms worst=%.2fms\n", fenceWait.averageMs(), fenceWait.worstMs, chunkUpdate.averageMs(), chunkUpdate.worstMs);
        fprintf(report, "  gpu frame avg=%.2fms worst=%.2fms, gpu cull avg=%.3fms worst=%.3fms, scene %.2f/%.2f, far field %.2f/%.2f, compose %.2f/%.2f, post %.2f/%.2f\n", gpuFrame.averageMs(), gpuFrame.worstMs, gpuCull.averageMs(), gpuCull.worstMs, gpuScene.averageMs(), gpuScene.worstMs, gpuFar.averageMs(), gpuFar.worstMs, gpuCompose.averageMs(), gpuCompose.worstMs, gpuPost.averageMs(), gpuPost.worstMs);
    }

    void printGpu(FILE* report) const {
        fprintf(report, "  gpu frame avg=%.2fms worst=%.2fms, scene %.2f/%.2f, far field %.2f/%.2f, fence wait avg=%.2fms worst=%.2fms\n", gpuFrame.averageMs(), gpuFrame.worstMs, gpuScene.averageMs(), gpuScene.worstMs, gpuFar.averageMs(), gpuFar.worstMs, fenceWait.averageMs(), fenceWait.worstMs);
    }
}

enum uint FRAMES_FLIGHT_EVERY = 60;

struct BenchFrames {
    const(char)* prefix;

    void write(ref Renderer renderer, const(char)* phase, uint frame) {
        if (prefix !is null) {
            Path path = 0;
            snprintf(path.ptr, path.length, "%s-%s%04u.png", prefix, phase, frame);
            if (!writePicture(renderer, path.ptr, renderer.capture(), renderer.swapchain.extent)) {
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

ExitStatus benchLoad(Content* content, ref const Arguments arguments) {
    FILE* report = openReport(arguments.reportPath);
    if (report is null) {
        fprintf(stderr, "%s %s\n", REPORT_UNOPENED.ptr, arguments.reportPath);
        return ExitStatus.failed;
    } else {
        ExitStatus work(ref Renderer renderer) {
            return benchLoadWith(content, arguments, report, renderer);
        }
        ExitStatus status = offscreen!work(content, VkExtent2D(arguments.width, arguments.height), arguments.renderScale);
        closeReport(report);
        return status;
    }
}

ExitStatus wellStatus(StructureProblem problem) {
    if (problem.isPresent) {
        fprintf(stderr, "%s\n", problem.text.ptr);
    }
    return exitStatus(!problem.isPresent);
}

ExitStatus goToPlace(Content* content, FILE* report, ref Game game, ref const Arguments arguments) {
    size_t index = 0;
    while (index < LOAD_PLACES.length && !isSelected(LOAD_PLACES[index].name, arguments.prefixes.slice())) {
        index += 1;
    }
    if (index < LOAD_PLACES.length) {
        return goTo(content, report, game, LOAD_PLACES[index]);
    } else {
        fprintf(stderr, "No place to load has a name that starts so\n");
        return ExitStatus.usage;
    }
}

ExitStatus benchLoadWith(Content* content, ref const Arguments arguments, FILE* report, ref Renderer renderer) {
    Game game = Game.make(arguments.worldgen, ClientConfig.init.reach, &content.worlds, &content.linkage, usableWorkers());
    game.world.renderRadius = arguments.renderRadius;
    ExitStatus status = wellStatus(placeStructure(game));
    FILE* noise = report;
    if (arguments.detail == Detail.checks) {
        noise = fopen(NULL_DEVICE, "w");
        if (noise is null) {
            fprintf(stderr, "cannot open %s\n", NULL_DEVICE.ptr);
            status = ExitStatus.failed;
        }
    }
    if (status == ExitStatus.ok && arguments.prefixes.length > 0) {
        status = goToPlace(content, noise, game, arguments);
    }
    Sampler sampler;
    if (status == ExitStatus.ok) {
        if (arguments.profiling == Profiling.on) {
            sampler.start();
        }
        BenchSummary summary;
        BenchFrames frames = BenchFrames(arguments.framesPrefix);
        measureLoad(noise, report, renderer, game, arguments.detail, summary, frames);
        if (arguments.profiling == Profiling.on) {
            sampler.report(report, "load");
            sampler.start();
        }
        Flags!Key forward;
        forward.set(Key.forward);
        measurePlay(noise, report, renderer, game, MovementMode.walk, Flags!Key.init, "still", arguments.detail, summary.still);
        measureEdits(report, renderer, game, content.game.base.lightPanel);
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
        measureFlight(noise, report, renderer, game, arguments.detail, arguments.flightLegs, summary, frames);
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
        if (report !is stdout) {
            summary.print(stdout);
        }
    }
    if (noise !is null && noise != report) {
        fclose(noise);
    }
    sampler.release();
    if (status == ExitStatus.ok) {
        status = wellStatus(growthProblem(game.world.graph));
    }
    game.release();
    return status;
}

ExitStatus goTo(Content* content, FILE* report, ref Game game, ref const NamedScript place) {
    game.supply = ChunkSupply.onDemand;
    double start = nowSeconds();
    Ledger ledger;
    Script script = Script.make(content, &game, report, &ledger);
    ExitStatus status = script.run(place.run);
    ledger.release();
    fprintf(report, "went to %.*s in %.2fs, which grew %zu brushes\n", cast(int) place.name.length, place.name.ptr, nowSeconds() - start, game.world.graph.structures.blueprint.placed.brushes.length);
    game.supply = ChunkSupply.streamed;
    return status;
}

immutable float[4] NEAR_RADII = [1, 2, 3, 4];

enum Finish : ubyte {
    shown,
    drawn,
    whole,
}

struct NearestDone {
    Maybe!uint[NEAR_RADII.length][Finish.max + 1] at;
    size_t[Finish.max + 1] unfinished;
    double milliseconds = 0;

    void note(ref const LocalWorld world, uint frame) {
        double began = nowMilliseconds();
        foreach (finish; [Finish.shown, Finish.drawn, Finish.whole]) {
            foreach (index, radius; NEAR_RADII) {
                if (!at[finish][index].exists && (index == 0 || at[finish][index - 1].exists) && isDrawnWithin(world, radius, finish, unfinished[finish])) {
                    at[finish][index] = Maybe!uint.of(frame);
                }
            }
        }
        milliseconds += nowMilliseconds() - began;
    }

    void print(FILE* output, uint frames) const {
        foreach (index, radius; NEAR_RADII) {
            fprintf(output, "nearest: chunks in range within %.0f of the camera all drawn at frame %u, all drawn and not queued at frame %u, all whole at frame %u, of %u frames (%u: not by then)\n", cast(double) radius, reachedBy(at[Finish.shown][index], frames + 1), reachedBy(at[Finish.drawn][index], frames + 1), reachedBy(at[Finish.whole][index], frames + 1), frames, frames + 1);
        }
    }
}

bool isDrawnWithin(ref const LocalWorld world, float radius, Finish finish, ref size_t unfinished) {
    if (!world.cameraNearbyIndex().exists) {
        return false;
    } else {
        Point!float camera = world.cameraInNearbyFrame() * Point!float.origin();
        size_t count = world.cachedNodes.length;
        size_t looked = 0;
        while (looked < count && !hasUnfinishedWithin(world, world.cachedNodes[(unfinished + looked) % count], camera, radius, finish)) {
            looked += 1;
        }
        unfinished += looked;
        return looked == count;
    }
}

bool hasUnfinishedWithin(ref const LocalWorld world, NearbyNode node, Point!float camera, float radius, Finish finish) {
    if ((node.transform * Point!float.origin()).coshDistance(camera) < coshf(radius + NODE_RADIUS) && world.graph.chunks.has(node.slot)) {
        uint corner = 0;
        while (corner < CORNER_COUNT && !isUnfinishedWithin(world, node, cast(Corner) corner, camera, radius, finish)) {
            corner += 1;
        }
        return corner < CORNER_COUNT;
    } else {
        return false;
    }
}

bool isUnfinishedWithin(ref const LocalWorld world, NearbyNode node, Corner corner, Point!float camera, float radius, Finish finish) {
    const(Graph)* graph = &world.graph;
    float middle = graph.layout.gridToCube(graph.layout.dimension * 0.5f);
    Point!float center = (node.transform.m * (cubeToNode(corner) * Vec4!float([middle, middle, middle, 1]))).toPoint();
    float finishable = world.streamer.lastRange.rangeAt(graph.nodeAt(node.slot).content, node.transform * Point!float.origin()) - LIT_MARGIN;
    if (center.coshDistance(camera) < coshf(lowerOf(radius, higherOf(finishable, 0.0f)))) {
        ChunkSlot chunk = ChunkSlot(node.slot, corner);
        const(Chunk)* held = graph.chunks.at(chunk);
        return held.state != ChunkState.populated || ((*graph).needsMesh(chunk) && !isFinished(held, finish));
    } else {
        return false;
    }
}

bool isFinished(const(Chunk)* held, Finish finish) {
    final switch (finish) {
        case Finish.shown:
            return held.drawn != Drawn.none;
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
    StageTimes stages;
    game.world.phases = StepPhases.init;
    PhaseTimes stepCpu;
    SlowFrames slow = SlowFrames(LOAD_SLOW_MS);
    SlowestMesh slowest;
    SlowestMesh*[1] tallies = [&slowest];
    renderer.meshes.batch.tally = PassTally.init;
    double start = nowSeconds();
    do {
        double frameStart = nowSeconds();
        FrameMarks marks = benchFrame(renderer, game, FrameInput.init, Time(cast(float) BENCH_FRAME_SECONDS));
        NearbyStats before = marks.before;
        stepCpu.add(marks.stepCpuMs);
        double stepped = marks.stepped;
        double rendered = marks.rendered;
        noteSlowest(renderer, tallies[]);
        step.add((stepped - frameStart) * MILLISECONDS_PER_SECOND);
        render.add((rendered - stepped) * MILLISECONDS_PER_SECOND);
        frame.add((rendered - frameStart) * MILLISECONDS_PER_SECOND);
        breakdown.add(renderer.frameTimes);
        stages.add(game.world, renderer.frameTimes);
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
            fprintf(report, "loading: frame %u at %.1fs, nearby %zu nodes, %u chunks in flight, %u meshes queued, workers slept %.0fms so far; scanned to %u, %zu waiting on a building, light to do: %zu\n", frames, nowSeconds() - start, game.world.cachedNodes.length, game.world.streamer.inFlight, renderer.meshBacklog(), game.world.streamer.pool.idleMilliseconds(), game.world.streamer.scanCursor, game.world.streamer.waiting.length, game.world.graph.chunks.lightQueued());
            fflush(report);
        }
        pauseUntilFrameEnd(game.world, frameStart);
    } while ((renderer.meshBacklog() > 0 || !game.world.isWorldgenSettled()) && nowSeconds() - start < MOST_LOAD_SECONDS);
    if (renderer.meshBacklog() > 0 || !game.world.isWorldgenSettled()) {
        printUnsettled(checks, renderer, game.world, frames);
    }
    double elapsed = nowSeconds() - start - nearest.milliseconds / MILLISECONDS_PER_SECOND;
    fprintf(checks, "bench-load frames=%u wall=%.2fs nodes=%u dense_chunks=%zu meshed=%u faces=%u\n", frames, elapsed, game.world.graph.slotCount, denseChunkCount(game.world.graph), renderer.meshes.meshedChunks, renderer.meshes.allocator.used());
    fprintf(report, "nearby set complete at frame %u, worldgen settled at frame %u, meshing done at frame %u\n", reachedBy(nearbyFrame, frames), reachedBy(generatedFrame, frames), frames);
    nearest.print(checks, frames);
    slowest.printSlowest(checks, "load");
    ulong[Wake.max + 1] wokenBefore;
    printMeshTally(checks, "load", renderer.meshes.meshTally, wokenBefore, game.world.graph.chunks.waits.requeuedBy);
    printPassTally(checks, "load", renderer.meshes.batch.tally);
    stages.print(checks, "load", renderer.meshes.batch.tally);
    fprintf(checks, "load: parallel jobs %u, main waited %.0fms for other threads to finish them; %u workers slept %.0fms in all with nothing to take\n", game.world.streamer.pool.runs, game.world.streamer.pool.waitedMs, game.world.streamer.pool.workerCount, game.world.streamer.pool.idleMilliseconds());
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
            printTileCounts(checks, game.world);
            break;
    }
    fprintf(checks, "frame avg=%.2fms worst=%.2fms, %u over %.0fms\n", frame.averageMs(), frame.worstMs, slow.count, LOAD_SLOW_MS);
    summary.loadSlow = slow.count;
    summary.loadWorst = frame.worstMs;
    fprintf(report, "step avg=%.2fms worst=%.2fms, of which main thread cpu avg=%.2fms\n", step.averageMs(), step.worstMs, stepCpu.averageMs());
    fprintf(report, "render avg=%.2fms worst=%.2fms\n", render.averageMs(), render.worstMs);
    printLight(checks, "load", game.world.graph, game.world.light);
    breakdown.print(report);
}

enum uint MOST_EDIT_FRAMES = 120;

struct EditTarget {
    ChunkSlot slot;
    Cell cell;
}

Maybe!EditTarget editTargetNear(ref Renderer renderer, ref Game game) {
    Graph* graph = &game.world.graph;
    ubyte dimension = graph.layout.dimension;
    const(NearbyScratch)* nearby = &game.world.nearby[game.world.published];
    Point!float camera = game.world.cameraInNearbyFrame() * Point!float.origin();
    float nearest = 0;
    MaybeIndex!uint chosen;
    foreach (chunkIndex; renderer.meshes.drawableChunks.slice()) {
        const(RenderChunk)* entry = renderer.meshes.chunks.at(chunkIndex);
        MaybeIndex!uint index = nearby.indexOf(entry.slot);
        if (entry.faceCount > 0 && !entry.marks.has(ChunkMark.coarse) && index.exists) {
            float apart = camera.coshDistance(nearby.nodes.ptr[index.value].transform * (cast(Corner)(chunkIndex % CORNER_COUNT)).cubeCenter);
            if (!chosen.exists || apart < nearest) {
                nearest = apart;
                chosen = MaybeIndex!uint.of(chunkIndex);
            }
        }
    }
    Maybe!EditTarget made;
    if (chosen.exists) {
        ChunkSlot slot = ChunkSlot(renderer.meshes.chunks.at(chosen.value).slot, cast(Corner)(chosen.value % CORNER_COUNT));
        Mesher mesher;
        mesher.setup(dimension, graph.materials());
        foreach (ref quad; mesher.mesh(*graph, slot, Level.fine).quads) {
            Vec3!int open = quad.voxel();
            if (signOf(quad) < 0) {
                open[quad.axis()] -= 1;
            }
            if (!made.exists && open[quad.axis()] >= 0 && open[quad.axis()] < dimension && quad.material() != Material.none && graph.chunks.at(slot).voxels.at(cellIndex(dimension, open.x, open.y, open.z)) == Material.none) {
                made = Maybe!EditTarget.of(EditTarget(slot, Cell(cast(ubyte) open.x, cast(ubyte) open.y, cast(ubyte) open.z)));
            }
        }
        mesher.release();
    }
    return made;
}

uint framesUntilDrawn(ref Renderer renderer, ref Game game, ChunkSlot slot) {
    MaybeIndex!uint block = game.world.graph.chunks.blockOf(slot.slot);
    uint meshings = renderer.meshes.meshingsOf(block, slot.corner);
    FrameInput input;
    double last = nowSeconds();
    uint drawn = 0;
    uint frame = 0;
    while (frame < MOST_EDIT_FRAMES && drawn == 0) {
        double frameStart = nowSeconds();
        game.world.paceBy(renderer.frameTimes.fenceWaitMs);
        Time dt = Time(cast(float) lowerOf(frameStart - last, cast(double) MOST_STEP_SECONDS));
        last = frameStart;
        benchFrame(renderer, game, input, dt);
        frame += 1;
        if (drawn == 0 && renderer.meshes.meshingsOf(block, slot.corner) != meshings) {
            drawn = frame;
        }
        sleepUntilFrameEnd(frameStart);
    }
    return drawn;
}

void measureEdits(FILE* report, ref Renderer renderer, ref Game game, Material lamp) {
    Maybe!EditTarget target = editTargetNear(renderer, game);
    if (target.exists) {
        ChunkId chunk = ChunkId(game.world.graph.idAt(target.value.slot.slot), target.value.slot.corner);
        game.world.setVoxel(chunk, target.value.cell, lamp, Cause.player);
        uint placed = framesUntilDrawn(renderer, game, target.value.slot);
        game.world.setVoxel(chunk, target.value.cell, Material.none, Cause.player);
        uint broken = framesUntilDrawn(renderer, game, target.value.slot);
        fprintf(report, "edit: a lamp placed in the open cell before a face of the drawn fine chunk nearest the camera: its chunk's new mesh drawn in frame %u after the edit; broken again: frame %u (0: not within %u frames)\n", placed, broken, MOST_EDIT_FRAMES);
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
    PhaseTimes compose;
    PhaseTimes post;
    PhaseTimes readback;

    void addGpu(GpuTimes times) {
        readback.add(times.readbackMs);
        gpu.add(times.frameMs);
        cull.add(times.cullMs);
        scene.add(times.sceneMs);
        far.add(times.farMs);
        compose.add(times.composeMs);
        post.add(times.postMs);
    }
}

void measurePlay(FILE* report, FILE* checks, ref Renderer renderer, ref Game game, MovementMode mode, Flags!Key held, string name, Detail detail, ref PhaseSummary summary) {
    game.mode = mode;
    FrameInput input;
    input.held = held;
    SpareTally spare;
    PlayTimes times;
    PhaseTimes stepCpu;
    SlowFrames slow;
    SlowestMesh slowest;
    SlowestMesh*[1] tallies = [&slowest];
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
        FrameMarks marks = benchFrame(renderer, game, input, dt);
        NearbyStats before = marks.before;
        stepCpu.add(marks.stepCpuMs);
        double stepped = marks.stepped;
        double begun = marks.begun;
        double rendered = marks.rendered;
        noteSlowest(renderer, tallies[]);
        slow.note(report, frame, (stepped - frameStart) * MILLISECONDS_PER_SECOND, (rendered - stepped) * MILLISECONDS_PER_SECOND, game.world, before, renderer.frameTimes, detail);
        times.frame.add((rendered - frameStart) * MILLISECONDS_PER_SECOND);
        times.fenceWait.add(renderer.frameTimes.fenceWaitMs);
        times.step.add((stepped - frameStart) * MILLISECONDS_PER_SECOND);
        times.render.add((rendered - begun) * MILLISECONDS_PER_SECOND);
        times.chunkUpdate.add(renderer.frameTimes.chunkUpdateMs);
        times.addGpu(renderer.frameTimes.gpu);
        spare.spend(game.world, frameStart);
        sleepUntilFrameEnd(frameStart);
    }
    double seconds = nowSeconds() - began;
    uint applied = renderer.meshes.meshedChunks - meshedBefore;
    ulong requeued = game.world.graph.chunks.waits.requeued - requeuedBefore;
    fprintf(checks, "%.*s: %u of %u frames over %.1fms; meshes applied %u (%.0f a second), requeued for what they lacked %llu, queued now %u; travel %.9f to %.9f\n", cast(int) name.length, name.ptr, slow.count, BENCH_PLAY_FRAMES, FRAME_DEADLINE_MS, applied, applied / seconds, requeued, renderer.meshBacklog(), travelBefore, game.world.streamer.travel);
    slow.parts.print(checks, name);
    spare.print(checks, name);
    printMeshTally(checks, name, renderer.meshes.meshTally, wokenBefore, game.world.graph.chunks.waits.requeuedBy);
    printPassTally(checks, name, renderer.meshes.batch.tally);
    summary = PhaseSummary.of(slow.count, applied, renderer.meshes.batch.tally);
    summary.gpu = times.gpu.averageMs();
    slowest.printSlowest(checks, name);
    const(StepPhases)* phases = &game.world.phases;
    fprintf(checks, "%.*s: step phases avg/worst paint ahead %.2f/%.2fms, nearby %.2f/%.2fms, streamer %.2f/%.2fms, evict %.2f/%.2fms\n", cast(int) name.length, name.ptr, phases.paint.averageMs(), phases.paint.worstMs, phases.nearby.averageMs(), phases.nearby.worstMs, phases.streamer.averageMs(), phases.streamer.worstMs, phases.evict.averageMs(), phases.evict.worstMs);
    fprintf(checks, "%.*s: frame avg=%.2fms worst=%.2fms (%.0f frames a second), fence wait %.2fms, step %.2fms (main thread cpu %.2f) worst %.2fms, render cpu %.2fms (chunk update %.2f) worst %.2fms\n", cast(int) name.length, name.ptr, times.frame.averageMs(), times.frame.worstMs, MILLISECONDS_PER_SECOND / times.frame.averageMs(), times.fenceWait.averageMs(), times.step.averageMs(), stepCpu.averageMs(), times.step.worstMs, times.render.averageMs(), times.chunkUpdate.averageMs(), times.render.worstMs);
    fprintf(report, "%.*s: gpu frame avg=%.2fms worst=%.2fms: cull %.2f, scene %.2f, far field %.2f, compose %.2f, post %.2f, readback %.2f\n", cast(int) name.length, name.ptr, times.gpu.averageMs(), times.gpu.worstMs, times.cull.averageMs(), times.scene.averageMs(), times.far.averageMs(), times.compose.averageMs(), times.post.averageMs(), times.readback.averageMs());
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
    benchFrame(renderer, game, FrameInput.init, Time(cast(float) BENCH_FRAME_SECONDS));
    noteSlowest(renderer, tallies);
    pauseUntilFrameEnd(game.world, frameStart);
}

void measureSettle(FILE* report, FILE* checks, ref Renderer renderer, ref Game game, Detail detail, ref BenchSummary summary) {
    SlowestMesh slowest;
    SlowestMesh*[1] tallies = [&slowest];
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
    slowest.printSlowest(checks, "settle");
    LoadedAround around;
    around.count(game.world);
    fprintf(checks, "stopped after the flight for %u frames (at most %u): %s, nearby %zu nodes reaching %.2f\n", frames, BENCH_SETTLE_FRAMES, textFor(game.world.isWorldgenSettled(), "settled", "still loading"), game.world.cachedNodes.length, cast(double)(game.world.loadRadius() - game.world.radiusCut));
    printSettledSet(checks, game.world, awaitedBefore, cutBefore, statsBefore);
    around.print(report);
    around.release();
    summary.settled = checkMeshes(checks, renderer, game.world);
    printWaits(checks, "settle", game.world.graph);
    printLight(checks, "settle", game.world.graph, game.world.light);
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
    SlowestMesh*[1] tallies = [&flight];
    PhaseTimes moving;
    PhaseTimes movingStep;
    PhaseTimes movingRender;
    RenderBreakdown breakdown;
    LoadedAround around;
    SlowFrames slow;
    SpareTally spare;
    uint backloggedFrames = 0;
    FrameInput forward;
    forward.held.set(Key.forward);
    game.world.phases = StepPhases.init;
    PhaseTimes stepCpu;
    NearbyStats start = game.world.nearbyStats;
    foreach (frame; 0 .. BENCH_MOVE_FRAMES) {
        double frameStart = nowSeconds();
        FrameMarks marks = benchFrame(renderer, game, forward, Time(cast(float) BENCH_FRAME_SECONDS));
        NearbyStats before = marks.before;
        stepCpu.add(marks.stepCpuMs);
        double stepped = marks.stepped;
        double rendered = marks.rendered;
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
        spare.spend(game.world, frameStart);
        sleepUntilFrameEnd(frameStart);
    }
    fprintf(report, "moving noclip: frame avg=%.2fms worst=%.2fms, %u of %u frames with loading pending, %u over %.1fms\n", moving.averageMs(), moving.worstMs, backloggedFrames, BENCH_MOVE_FRAMES, slow.count, FRAME_DEADLINE_MS);
    breakdown.printGpu(report);
    spare.print(report, "leg");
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
