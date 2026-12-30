module client.streaming;

import core.atomic : atomicLoad;
import core.stdc.math : acoshf, coshf;
import core.stdc.stdlib : calloc, free;
import base.array : Array;
import base.bits : Bits;
import base.clock : COUNTED_PAINT_TASKS, Deadline, nowMilliseconds;
import base.heap : rekeyed;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.parallel : Executor, ParallelJob, TaskSource, WorkerIndex, WorkerPool;
import base.units : Length;
import client.arrivals : Integrator, Resolving;
import client.lightpass : MissingNode, findMissing;
import client.tasks : BuildingRequest, BuildingResult, GenKind, GenRequest, GenResult, TaskQueues, takeTask;
import common.character.features : RequiredChunks, visitCells;
import common.eviction : KEEP_RADIUS, Unloaded;
import common.graph : Exposure, Graph, NodeContent, Overlap;
import common.neighbors : awaitedChunk, needsMesh;
import common.node : Chunk, ChunkSlot, ChunkState, Materials, Occupancy, Voxels;
import common.position : Position;
import common.traversal : NearbyNode, NearbyScratch, PAINT_MILLISECONDS, ensureDepthAt;
import common.view : Foresight, GraphView, ViewSet;
import common.worldgen.building : BuildingPlan;
import common.worldgen.burial : probeBuried, probeClear;
import common.worldgen.generation : ChunkParams, ChunkStructure, GeneratedVoxels, MaterialPass, anchorMotionOf;
import common.worldgen.shell : WorldShell;
import common.worldgen.store : NodeMark, NodeStructure, unpin;
import common.material : Material;
import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, NODE_RADIUS, cubeCenter;
import geometry.lorentz : Motion, Point, Vec4;

enum size_t LOOKAHEAD_PER_CANDIDATE = 8;
enum size_t PAINTED_PER_BATCH = 256;
enum size_t COVERED_PER_BATCH = 32;
version (WebAssembly) {
    enum Maybe!uint MOST_SCANNED_PER_FRAME = Maybe!uint.init;
    enum size_t SCAN_WINDOW = 256;
} else {
    enum Maybe!uint MOST_SCANNED_PER_FRAME = Maybe!uint.of(16384);
    enum size_t SCAN_WINDOW = 1024;
}
enum uint IN_FLIGHT_PER_WORKER = 256;
enum uint FAR_BUILDINGS_PER_WORKER = 4;
enum size_t INTEGRATION_BATCH = 4096;
enum double LEAST_PLAN_MILLISECONDS = 1.0;
enum double LEAST_PLANNED = 64;
enum Length FOCUS_REACH = Length(0.75f);
enum double NEAR_REFRESH_TRAVEL = 0.25;
enum uint NEAR_BANDS = 7;
enum uint URGENT_BANDS = 4;
enum float LIT_MARGIN = 1.5f;
enum float NEAREST_KEY = 1.0f;
immutable float[NEAR_BANDS] NEAR_BAND_RADII = [1.5f, 2.0f, 2.5f, 3.0f, 3.5f, 4.0f, 4.5f];

enum ScanEnd : ubyte {
    finished,
    waitingOnBuilding,
    interrupted,
}

enum ScanProgress : ubyte {
    through,
    stopped,
}

enum Urgency : ubyte {
    normal,
    urgent,
}

enum Pacing : ubyte {
    budgeted,
    unbudgeted,
    counted,
}

enum Rest : ubyte {
    moving,
    resting,
}

enum NearLight : ubyte {
    lacking,
    whole,
}

enum Rescan : ubyte {
    onceTraveled,
    never,
}

enum Ancestry : ubyte {
    covered,
    uncovered,
}

Ancestry ancestryOf(size_t uncovered) {
    if (uncovered > 0) {
        return Ancestry.uncovered;
    } else {
        return Ancestry.covered;
    }
}

struct NextScan {
    double travel = 0;
    Rescan rescan;
}

enum NextScan RESCAN_NOW = NextScan.init;

struct ScanOutcome {
    Maybe!float nearestOutOfRange;
    Maybe!float nearestDropped;
    ScanEnd end;
    float range = 0;
    float keepRange = 0;
}

struct WorkKeys {
    MaybeIndex!uint index;
    float key = float.infinity;
}

void clearBuildingQueued(ref Graph graph, uint slot) {
    graph.structures.at(slot).marks.clear(NodeMark.buildingQueued);
    graph.structures.at(slot).marks.clear(NodeMark.buildingUrgent);
}

Maybe!float marginPast(Maybe!float coshNearest, float reach) {
    if (coshNearest.exists) {
        return Maybe!float.of(acoshf(coshNearest.value) - reach);
    } else {
        return Maybe!float.init;
    }
}

bool isSamePoint(Point!float a, Point!float b) {
    size_t index = 0;
    while (index < a.v.c.length && a.v.c[index] == b.v.c[index]) {
        index += 1;
    }
    return index == a.v.c.length;
}

Maybe!float nearerOf(Maybe!float a, Maybe!float b) {
    if (!a.exists) {
        return b;
    } else if (!b.exists) {
        return a;
    } else {
        return Maybe!float.of(lowerOf(a.value, b.value));
    }
}

struct ScanRange {
    Point!float camera;
    float range = 0;
    float keepRange = 0;
    float deepRange = 0;
    float shellRange = 0;
    Maybe!(Point!float) anchor;
    float shellNearest = 0;
    float shellFarthest = 0;

    float rangeAt(NodeContent content, Point!float node) const {
        float made = rangeFor(content);
        if (anchor.exists) {
            float apart = acoshf(higherOf(anchor.value.coshDistance(node), 1.0f));
            if (apart + NODE_RADIUS >= shellNearest && apart - NODE_RADIUS < shellFarthest) {
                made = lowerOf(made, shellRange);
            }
        }
        return made;
    }

    float rangeFor(NodeContent content) const {
        if (content == NodeContent.deep) {
            return deepRange;
        } else {
            return range;
        }
    }

    float widenedFrom(ref const ScanRange before) const {
        return higherOf(higherOf(range - before.range, deepRange - before.deepRange), higherOf(shellRange - before.shellRange, 0.0f));
    }

    NextScan nextAfter(double travel, ScanOutcome outcome) const {
        Maybe!float margin = nearerOf(marginPast(outcome.nearestOutOfRange, outcome.range), marginPast(outcome.nearestDropped, outcome.keepRange));
        if (margin.exists) {
            return NextScan(travel + margin.value, Rescan.onceTraveled);
        } else {
            return NextScan(0, Rescan.never);
        }
    }
}

struct DriveTimes {
    double integrate = 0;
    double around = 0;
    double exposures = 0;
    double near = 0;
    double facts = 0;
    double cover = 0;
    double paint = 0;
    double windows = 0;
    double plan = 0;
    double submit = 0;
}

struct PlannedChunk {
    ChunkSlot chunk;
    float key;
    GenKind kind;
}

struct AwaitedTally {
    ulong asked;
    ulong scanned;
    ulong planned;
    ulong freshPlans;
    float farthest = 0;
}

struct PendingBuilding {
    uint slot;
    float key;
}

enum ParamsEnd : ubyte {
    unmade,
    made,
    blocked,
}

struct PlannedParams {
    ChunkParams params;
    GeneratedVoxels generated;
    Occupancy predicted;
    ParamsEnd end;
}

struct NodeRun {
    size_t first;
    size_t end;
}

struct ParamsJob {
    Graph* graph;
    const(PlannedChunk)* chunks;
    PlannedParams* made;
    const(NodeRun)* runs;
}

void computeRun(void* context, size_t index, uint worker) {
    ParamsJob* job = cast(ParamsJob*) context;
    foreach (chunk; job.runs[index].first .. job.runs[index].end) {
        computeParams(job, chunk, worker);
    }
}

void computeParams(ParamsJob* job, size_t index, uint worker) {
    GraphView* view = &job.graph.threadViews[worker];
    ChunkSlot chunk = job.chunks[index].chunk;
    PlannedParams* made = &job.made[index];
    made.end = ParamsEnd.unmade;
    ChunkStructure structure = view.ensureChunkStructure(chunk.slot);
    if (structure.isKnown) {
        made.params = ChunkParams.make(*view, chunk.slot, chunk.corner);
        made.params.materials = materialPassOf(made.params.materials, job.chunks[index].kind);
        if (view.isBlocked) {
            view.forget();
            made.params.release();
            made.end = ParamsEnd.blocked;
        } else {
            made.end = ParamsEnd.made;
            predictPlanned(*job.graph, job.chunks[index], *made);
        }
    }
}

void predictPlanned(ref Graph graph, PlannedChunk plan, ref PlannedParams made) {
    made.predicted = made.params.predictOccupancy();
    if (plan.kind == GenKind.fresh) {
        graph.chunks.existing(plan.chunk).predicted = made.predicted;
        if (made.params.isUniformlyFilled(made.predicted)) {
            made.generated = made.params.generateVoxels();
        }
    }
}

MaterialPass materialPassOf(MaterialPass made, GenKind kind) {
    if (kind == GenKind.resolving) {
        return MaterialPass.resolving;
    } else {
        return made;
    }
}

struct BuildingJob {
    const(Graph)* graph;
    const(PendingBuilding)* slots;
    BuildingPlan* plans;
}

void makeBuildingPlan(void* context, size_t index, uint worker) {
    BuildingJob* job = cast(BuildingJob*) context;
    job.plans[index] = BuildingPlan.make(*job.graph, job.slots[index].slot);
}

struct ScanFacts {
    uint freshInRange;
    uint droppedInRange;
    Maybe!float nearestOutOfRange;
    Maybe!float nearestDropped;
    float range = 0;
    float keepRange = 0;
    Exposure exposure;
}

Exposure exposureOf(Graph* graph, uint slot, uint worker) {
    NodeContent content = graph.nodeAt(slot).content;
    Exposure judged = graph.nodeAt(slot).exposure;
    if (content == NodeContent.deep) {
        return Exposure.mixed;
    } else if (judged != Exposure.unjudged && judged != Exposure.unburied) {
        return judged;
    } else {
        GraphView* view = &graph.threadViews[worker];
        bool buried = judged == Exposure.unjudged && (content == NodeContent.unknown || content == NodeContent.shallow) && (*view).probeBuried(slot);
        bool clear = !buried && (*view).probeClear(slot);
        if (view.isBlocked) {
            view.forget();
            return Exposure.unjudged;
        } else if (buried) {
            return Exposure.buried;
        } else if (clear) {
            return Exposure.clear;
        } else {
            return Exposure.mixed;
        }
    }
}

bool probeOpenAir(ref Graph graph, uint slot) {
    bool needsBuilding = graph.ensureStructureAt(slot);
    return !needsBuilding;
}

ScanFacts scanFacts(ref const Graph graph, NearbyNode nearbyNode, ScanRange range) {
    ScanFacts found;
    found.range = range.rangeAt(graph.nodeAt(nearbyNode.slot).content, nearbyNode.transform * Point!float.origin());
    found.keepRange = lowerOf(range.keepRange, found.range);
    float threshold = coshf(found.range);
    float keepThreshold = coshf(found.keepRange);
    foreach (index; 0 .. CORNER_COUNT) {
        Corner corner = cast(Corner) index;
        ChunkState state = graph.chunks.at(ChunkSlot(nearbyNode.slot, corner)).state;
        if (state == ChunkState.fresh) {
            float product = range.camera.coshDistance(nearbyNode.transform * corner.cubeCenter);
            if (!(product > threshold)) {
                found.freshInRange |= 1u << index;
            } else {
                found.nearestOutOfRange = nearerOf(found.nearestOutOfRange, Maybe!float.of(product));
            }
        } else if (state == ChunkState.dropped) {
            float product = range.camera.coshDistance(nearbyNode.transform * corner.cubeCenter);
            if (!(product > keepThreshold)) {
                found.droppedInRange |= 1u << index;
            } else {
                found.nearestDropped = nearerOf(found.nearestDropped, Maybe!float.of(product));
            }
        }
    }
    return found;
}

struct ScanJob {
    Graph* graph;
    const(Streamer)* streamer;
    const(NearbyNode)* nodes;
    ScanFacts* facts;
    ScanRange range;

    void gather(NearbyNode nearbyNode, ref ScanFacts found, uint worker) {
        if (streamer.isScanPending(nearbyNode.slot)) {
            found = scanFacts(*graph, nearbyNode, range);
            if (found.freshInRange != 0) {
                found.exposure = exposureOf(graph, nearbyNode.slot, worker);
            }
        }
    }
}

void gatherScanFacts(void* context, size_t item, uint worker) {
    ScanJob* job = cast(ScanJob*) context;
    job.gather(job.nodes[item], job.facts[item], worker);
}

struct ListedJob {
    ScanJob scan;
    const(uint)* indices;
}

void gatherListedFacts(void* context, size_t item, uint worker) {
    ListedJob* job = cast(ListedJob*) context;
    job.scan.gather(job.scan.nodes[job.indices[item]], job.scan.facts[item], worker);
}

struct NearBands {
    Array!uint[NEAR_BANDS] bands;
    Array!MissingNode missing;

    void release() {
        missing.release();
        foreach (ref band; bands) {
            band.release();
        }
    }
}

struct NearJob {
    const(NearbyNode)* nodes;
    NearBands* outputs;
    Point!float camera;
    float[NEAR_BANDS] thresholds;
}

void sortIntoBand(void* context, size_t item, uint worker) {
    NearJob* job = cast(NearJob*) context;
    float product = job.camera.coshDistance(job.nodes[item].transform * Point!float.origin());
    uint band = 0;
    while (band < NEAR_BANDS && product > job.thresholds[band]) {
        band += 1;
    }
    if (band < NEAR_BANDS) {
        job.outputs[worker].bands[band].append(cast(uint) item);
    }
}

struct MissingJob {
    const(Graph)* graph;
    const(NearbyNode)* nodes;
    const(uint)* indices;
    NearBands* outputs;
    Point!float camera;
    float threshold;
}

void gatherMissing(void* context, size_t item, uint worker) {
    MissingJob* job = cast(MissingJob*) context;
    NearbyNode node = job.nodes[job.indices[item]];
    if (!(job.camera.coshDistance(node.transform * Point!float.origin()) > job.threshold)) {
        foreach (corner; 0 .. CORNER_COUNT) {
            ChunkSlot chunk = ChunkSlot(node.slot, cast(Corner) corner);
            if (job.graph.chunks.at(chunk).state == ChunkState.populated && !job.graph.chunks.lightAt(chunk).isLightable() && (*job.graph).needsMesh(chunk)) {
                findMissing(*job.graph, chunk, job.outputs[worker].missing);
            }
        }
    }
}

struct Streamer {
    Array!PendingBuilding buildingSlots;
    Array!PendingBuilding urgentBuildingSlots;
    Array!PlannedChunk planned;
    Array!PlannedParams made;
    Array!NodeRun runs;
    Array!BuildingPlan plans;
    Array!ScanFacts facts;
    Array!NextScan rescanAt;
    Array!uint waiting;
    Array!uint awaited;
    Array!uint awaitedIndices;
    Array!uint unpainted;
    Array!uint restoring;
    Array!uint nearCamera;
    Array!ScanFacts listed;
    RequiredChunks around;
    Integrator integrator;
    TaskQueues* queues;
    WorkerPool* pool;
    NearBands* bands;
    ScanRange lastRange;
    DriveTimes times;
    AwaitedTally awaitedTally;
    double travel = 0;
    double widened = 0;
    double nearTravel = 0;
    double keyedTravel = 0;
    double msPerPlanned = 0;
    Rest rest;
    size_t nearHead;
    size_t nearUrgent;
    size_t nearListed;
    size_t nearFound;
    NearLight nearLight;
    Bits nearAsked;
    uint workerCount;
    uint inFlight;
    uint buildingsInFlight;
    uint scanCursor;
    uint scanVersion;

    static Streamer make(uint workers) {
        Streamer streamer;
        streamer.queues = TaskQueues.make();
        version (WebAssembly) {
            streamer.workerCount = 1;
            streamer.pool = WorkerPool.make(0, TaskSource(&takeTask, streamer.queues));
        } else {
            streamer.workerCount = workers;
            streamer.pool = WorkerPool.make(streamer.workerCount, TaskSource(&takeTask, streamer.queues));
        }
        streamer.queues.pool = streamer.pool;
        streamer.integrator = Integrator.make(streamer.pool.participants(), Resolving.queued);
        streamer.bands = cast(NearBands*) calloc(streamer.pool.participants(), NearBands.sizeof);
        return streamer;
    }

    double pendingMilliseconds() const {
        return integrator.pendingMilliseconds() + planned.length * msPerPlanned;
    }

    double expectedMilliseconds() const {
        return nowMilliseconds() + pendingMilliseconds();
    }

    size_t planCount(Deadline deadline, double now) const {
        if (deadline.milliseconds.exists && msPerPlanned > 0) {
            double room = deadline.milliseconds.value - now - integrator.pendingMilliseconds();
            return lowerOf(planned.length, cast(size_t) higherOf(room / msPerPlanned, LEAST_PLANNED));
        } else {
            return planned.length;
        }
    }

    void planParams(ref Graph graph, Deadline deadline) {
        if (planned.length > 0) {
            double start = nowMilliseconds();
            double arriving = integrator.pendingMilliseconds();
            size_t count = planCount(deadline, start);
            made.resize(count);
            findRuns(count);
            graph.threadViews.begin(graph, ViewSet.graph, pool.participants(), Foresight.blocking);
            ParamsJob context = ParamsJob(&graph, planned.ptr, made.ptr, runs.ptr);
            ParallelJob job = ParallelJob(&computeRun, &context, deadline, runs.length);
            pool.run(&job);
            graph.threadViews.finish(graph);
            count = runs.ptr[job.count - 1].end;
            uint pushed = 0;
            uint madeHere = 0;
            size_t kept = 0;
            foreach (index; 0 .. count) {
                PlannedChunk plan = planned.ptr[index];
                PlannedParams* result = &made.ptr[index];
                if ((result.end == ParamsEnd.blocked && deadline.isBounded) || (result.end == ParamsEnd.unmade && madeHere > 0 && deadline.isOverdue(nowMilliseconds()))) {
                    planned.ptr[kept] = plan;
                    kept += 1;
                } else {
                    if (result.end != ParamsEnd.made) {
                        madeHere += 1;
                        result.params = ChunkParams.make(graph.view, plan.chunk.slot, plan.chunk.corner);
                        result.params.materials = materialPassOf(result.params.materials, plan.kind);
                        predictPlanned(graph, plan, *result);
                    }
                    if (plan.kind != GenKind.fresh || !result.params.isUniformlyFilled(result.predicted)) {
                        queues.generations.push(plan.key, GenRequest(result.params, plan.chunk, plan.kind));
                        pushed += 1;
                    } else {
                        integrator.arrivals.append(GenResult(result.generated, plan.chunk, GenKind.fresh));
                        result.params.release();
                    }
                }
            }
            size_t left = planned.length - count;
            foreach (index; 0 .. left) {
                planned.ptr[kept + index] = planned.ptr[count + index];
            }
            planned.length = kept + left;
            inFlight += pushed;
            if (pushed > 0) {
                pool.signal();
            }
            integrator.run(graph, executor());
            if (count >= LEAST_PLANNED) {
                msPerPlanned = higherOf(nowMilliseconds() - start - arriving, 0.0) / count;
            }
        }
    }

    void findRuns(size_t count) {
        runs.clear();
        foreach (index; 0 .. count) {
            if (index == 0 || planned.ptr[index].chunk.slot != planned.ptr[index - 1].chunk.slot) {
                runs.append(NodeRun(index, index));
            }
            runs.ptr[runs.length - 1].end = index + 1;
        }
    }

    void runParallel(ParallelJob* job) {
        pool.run(job);
    }

    void runTasksUntil(double deadline) {
        bool took = true;
        double now = nowMilliseconds();
        while (took && now < deadline) {
            took = takeTask(queues, WorkerIndex.main);
            now = nowMilliseconds();
        }
    }

    Executor executor() {
        return Executor(pool);
    }

    void requestAround(ref Graph graph, Position focus) {
        around.clear();
        visitCells(graph, focus, FOCUS_REACH, around);
        foreach (missing; around.missing.slice()) {
            graph.ensureNeighborSlot(missing.slot, missing.side);
        }
        foreach (chunk; around.chunks.slice()) {
            ChunkState state = graph.chunks.at(chunk).state;
            if (state == ChunkState.dropped) {
                plan(graph, chunk, GenKind.restoring, NEAREST_KEY);
            } else if (state == ChunkState.fresh && probeStructureReady(graph, chunk.slot)) {
                bool ready = probeBuildingReady(graph, chunk.slot);
                if (ready) {
                    plan(graph, chunk, GenKind.fresh, NEAREST_KEY);
                } else {
                    scheduleBuilding(graph, chunk.slot, Urgency.urgent, NEAREST_KEY);
                }
            }
        }
    }

    void drive(ref Graph graph, ref NearbyScratch set, Position focus, Motion!float cameraLocal, float distance, float deepDistance, float shellDistance, uint nearbyVersion, Pacing pacing, Deadline deadline) {
        const(NearbyNode)[] nearby = set.nodes.slice();
        times = DriveTimes.init;
        if (rescanAt.length < graph.slotCount) {
            rescanAt.resize(graph.slotCount);
        }
        double started = nowMilliseconds();
        integrate(graph, deadline);
        times.integrate = nowMilliseconds() - started;
        takeRequested(graph);
        ScanRange range = ScanRange(cameraLocal * Point!float.origin(), distance + CUBE_RADIUS, KEEP_RADIUS + CUBE_RADIUS, lowerOf(distance, deepDistance) + CUBE_RADIUS, lowerOf(distance, shellDistance) + CUBE_RADIUS);
        const(WorldShell)* shell = &graph.structures.blueprint.shell;
        if (shell.exists && shellDistance < distance) {
            Motion!double toAnchor = graph.ownView.anchorMotionOf(graph.slotOf(focus.node).value);
            Motion!double toNearby = cameraLocal.as!double() * focus.local.as!double().inverse();
            range.anchor = Maybe!(Point!float).of(Point!float((toNearby * toAnchor.inverse() * Vec4!double.origin()).as!float()));
            range.shellNearest = cast(float) shell.innermost();
            range.shellFarthest = cast(float) shell.outermost();
        }
        if (scanVersion == nearbyVersion && isSamePoint(range.camera, lastRange.camera)) {
            rest = Rest.resting;
        } else {
            rest = Rest.moving;
        }
        float grown = range.widenedFrom(lastRange);
        widened += grown;
        lastRange = range;
        if (scanVersion != nearbyVersion || grown > 0) {
            scanVersion = nearbyVersion;
            scanCursor = 0;
            waiting.clear();
            graph.forgetAsked();
            awaited.clear();
            findNearCamera(nearby, range.camera);
            rekeyWork(graph, set, range);
        } else if (travel - nearTravel >= NEAR_REFRESH_TRAVEL || nearby.length > nearListed) {
            findNearCamera(nearby, range.camera);
        }
        if (travel - keyedTravel >= NEAR_REFRESH_TRAVEL) {
            rekeyWork(graph, set, range);
        }
        double arounded = nowMilliseconds();
        requestAround(graph, focus);
        times.around = nowMilliseconds() - arounded;
        version (WebAssembly) {
            size_t plans = scanAndPlan(graph, set, range, pacing, deadline);
            double now = nowMilliseconds();
            while (plans > 0 && !deadline.hasPassed(now)) {
                plans = scanAndPlan(graph, set, range, pacing, deadline);
                now = nowMilliseconds();
            }
        } else {
            scanAndPlan(graph, set, range, pacing, deadline);
        }
    }

    void takeRequested(ref Graph graph) {
        foreach (chunk; graph.chunks.restores.slice()) {
            planned.append(PlannedChunk(chunk, NEAREST_KEY, GenKind.restoring));
        }
        graph.chunks.restores.clear();
        foreach (chunk; graph.chunks.resolves.slice()) {
            planned.append(PlannedChunk(chunk, NEAREST_KEY, GenKind.resolving));
        }
        graph.chunks.resolves.clear();
    }

    size_t scanAndPlan(ref Graph graph, ref NearbyScratch set, ScanRange range, Pacing pacing, Deadline deadline) {
        const(NearbyNode)[] nearby = set.nodes.slice();
        Maybe!uint budget = requestBudget(pacing);
        double started = nowMilliseconds();
        rescanBuilt(graph, nearby, range, budget);
        ScanProgress progress = scanNearCamera(graph, nearby, range, budget, deadline);
        if (progress == ScanProgress.through && scanCursor < nearby.length && nearLight == NearLight.lacking) {
            addMissingNear(graph, set, range);
            nearby = set.nodes.slice();
            progress = scanNearCamera(graph, nearby, range, budget, deadline);
        }
        double nearDone = nowMilliseconds();
        times.near += nearDone - started;
        if (progress == ScanProgress.through) {
            scanCursor = cast(uint) scan(graph, nearby, range, budget, deadline);
            if (scanCursor >= nearby.length && rest == Rest.resting) {
                scanAwaited(graph, set, range, budget, deadline);
            }
        }
        double scanned = nowMilliseconds();
        times.windows += scanned - nearDone;
        size_t plans = planned.length;
        planParams(graph, leastDeadline(deadline, scanned));
        graph.pumpAhead(executor());
        double planDone = nowMilliseconds();
        times.plan += planDone - scanned;
        integrator.run(graph, executor());
        submitRequests(graph, leastDeadline(deadline, nowMilliseconds()));
        times.submit += nowMilliseconds() - planDone;
        return plans;
    }

    void rescanBuilt(ref Graph graph, const(NearbyNode)[] nearby, ScanRange range, Maybe!uint budget) {
        size_t kept = 0;
        foreach (index; waiting.slice()) {
            bool finished = finishWaiting(graph, nearby[index], range, budget);
            if (!finished) {
                waiting.ptr[kept] = index;
                kept += 1;
            }
        }
        waiting.length = kept;
    }

    bool finishWaiting(ref Graph graph, NearbyNode nearbyNode, ScanRange range, Maybe!uint budget) {
        if (graph.structures.at(nearbyNode.slot).isBuildingQueued) {
            return false;
        } else {
            graph.ensureDepthAt(nearbyNode.slot);
            ScanOutcome outcome = scanNode(graph, nearbyNode, scanFacts(graph, nearbyNode, range), range, budget, Urgency.normal);
            if (outcome.end == ScanEnd.finished) {
                rescanAt.ptr[nearbyNode.slot] = range.nextAfter(travel + widened, outcome);
                return true;
            } else {
                return false;
            }
        }
    }

    Deadline leastDeadline(Deadline deadline, double now) const {
        if (deadline.milliseconds.exists) {
            return Deadline.at(higherOf(deadline.milliseconds.value, now + LEAST_PLAN_MILLISECONDS));
        } else {
            return Deadline.init;
        }
    }

    Maybe!uint requestBudget(Pacing pacing) const {
        if (pacing == Pacing.unbudgeted) {
            return Maybe!uint.init;
        } else if (inFlight < workerCount * IN_FLIGHT_PER_WORKER) {
            return Maybe!uint.of(workerCount * IN_FLIGHT_PER_WORKER - inFlight);
        } else {
            return Maybe!uint.of(0);
        }
    }

    bool isInRange(ref const Graph graph, NearbyNode node, Corner corner) const {
        float reach = lastRange.rangeAt(graph.nodeAt(node.slot).content, node.transform * Point!float.origin());
        return !(lastRange.camera.coshDistance(node.transform * corner.cubeCenter) > coshf(reach));
    }

    bool isScanPending(uint slot) const {
        return slot < rescanAt.length && rescanAt.ptr[slot].rescan == Rescan.onceTraveled && rescanAt.ptr[slot].travel <= travel + widened;
    }

    void collectUnstructured(ref const Graph graph, const(NearbyNode)[] nearby, ref Array!uint into, size_t limit) const {
        size_t looked = 0;
        size_t near = nearHead;
        while (near < nearCamera.length && looked < limit * LOOKAHEAD_PER_CANDIDATE && into.length < limit) {
            if (isWithinLoadReach(graph, nearby[nearCamera.ptr[near]])) {
                collectIfUnstructured(graph, nearby[nearCamera.ptr[near]].slot, into);
            }
            near += 1;
            looked += 1;
        }
        size_t index = scanCursor;
        while (index < nearby.length && looked < limit * LOOKAHEAD_PER_CANDIDATE && into.length < limit) {
            if (isWithinLoadReach(graph, nearby[index])) {
                collectIfUnstructured(graph, nearby[index].slot, into);
            }
            index += 1;
            looked += 1;
        }
    }

    bool isWithinLoadReach(ref const Graph graph, NearbyNode node) const {
        float reach = lastRange.rangeAt(graph.nodeAt(node.slot).content, node.transform * Point!float.origin()) + NODE_RADIUS;
        return !(lastRange.camera.coshDistance(node.transform * Point!float.origin()) > coshf(reach));
    }

    void collectIfUnstructured(ref const Graph graph, uint slot, ref Array!uint into) const {
        if (isScanPending(slot) && !graph.isFinished(slot) && !graph.structures.at(slot).isPainted) {
            into.append(slot);
        }
    }

    size_t scan(ref Graph graph, const(NearbyNode)[] nearby, ScanRange range, Maybe!uint budget, Deadline deadline) {
        if (deadline.hasPassed(expectedMilliseconds()) || scanCursor >= nearby.length) {
            return scanCursor;
        } else {
            return scanWindows(graph, nearby, range, budget, deadline);
        }
    }

    size_t scanWindows(ref Graph graph, const(NearbyNode)[] nearby, ScanRange range, Maybe!uint budget, Deadline deadline) {
        uint scanned = 0;
        size_t index = scanCursor;
        ScanProgress progress = ScanProgress.through;
        while (progress == ScanProgress.through && index < nearby.length) {
            graph.pumpAhead(executor());
            size_t first = index;
            size_t end = gatherWindow(graph, nearby, first, range, deadline);
            size_t coveredTo = index;
            size_t askedTo = index;
            Ancestry ancestry = Ancestry.covered;
            while (progress == ScanProgress.through && index < end) {
                if (isScanPending(nearby[index].slot)) {
                    scanned += 1;
                    if (index >= coveredTo) {
                        double covering = nowMilliseconds();
                        coveredTo = lowerOf(index + COVERED_PER_BATCH, end);
                        ancestry = ancestryOf(coverAncestorsIn(graph, nearby[first .. end], index - first, coveredTo - first, leastDeadline(deadline, covering)));
                        double covered = nowMilliseconds();
                        times.cover += covered - covering;
                        if (ancestry == Ancestry.uncovered && deadline.isOverdue(covered)) {
                            progress = ScanProgress.stopped;
                        }
                    }
                    if (progress == ScanProgress.through && (index >= askedTo || graph.overlap == Overlap.joined)) {
                        double painting = nowMilliseconds();
                        askedTo = first + paintFrom(graph, nearby[first .. end], index - first, deadline);
                        times.paint += nowMilliseconds() - painting;
                    }
                    if (progress == ScanProgress.through) {
                        progress = scanOnceReady(graph, nearby, index, facts.ptr[index - first], range, budget, Urgency.normal, ancestry);
                    }
                    if (progress == ScanProgress.through) {
                        index += 1;
                        if ((MOST_SCANNED_PER_FRAME.exists && scanned >= MOST_SCANNED_PER_FRAME.value) || deadline.hasPassed(expectedMilliseconds())) {
                            progress = ScanProgress.stopped;
                        }
                    }
                } else {
                    index += 1;
                }
            }
            if (deadline.isOverdue(expectedMilliseconds())) {
                progress = ScanProgress.stopped;
            }
        }
        return index;
    }

    size_t gatherWindow(ref Graph graph, const(NearbyNode)[] nearby, size_t first, ScanRange range, Deadline deadline) {
        size_t end = lowerOf(first + SCAN_WINDOW, nearby.length);
        if (!hasPendingAmong(nearby[first .. end])) {
            return end;
        } else {
            double gathering = nowMilliseconds();
            facts.resize(end - first);
            ScanJob context = ScanJob(&graph, &this, nearby.ptr + first, facts.ptr, range);
            ParallelJob job = ParallelJob(&gatherScanFacts, &context, leastDeadline(deadline, gathering), end - first);
            graph.threadViews.begin(graph, ViewSet.graph, pool.participants(), Foresight.blocking);
            pool.run(&job);
            graph.threadViews.finish(graph);
            keepExposures(graph, nearby[first .. first + job.count], range);
            times.facts += nowMilliseconds() - gathering;
            return first + job.count;
        }
    }

    bool probeAwaitingPaint(ref Graph graph, uint slot, ref const ScanFacts found, Ancestry ancestry) {
        if (!graph.hasPainter || graph.overlap != Overlap.pipelined || found.freshInRange == 0 || graph.isFinished(slot)) {
            return false;
        } else {
            return isUnpainted(graph, slot, found) || (ancestry == Ancestry.uncovered && graph.coverAncestors((&slot)[0 .. 1], Deadline.init) > 0);
        }
    }

    ScanProgress scanOnceReady(ref Graph graph, const(NearbyNode)[] nearby, size_t index, ScanFacts found, ScanRange range, Maybe!uint budget, Urgency urgency, Ancestry ancestry) {
        bool awaiting = probeAwaitingPaint(graph, nearby[index].slot, found, ancestry);
        if (awaiting || scanAt(graph, nearby, index, found, range, budget, urgency) == ScanEnd.interrupted) {
            return ScanProgress.stopped;
        } else {
            return ScanProgress.through;
        }
    }

    size_t paintFrom(ref Graph graph, const(NearbyNode)[] window, size_t from, Deadline deadline) {
        size_t ahead = from;
        if (isUnpainted(graph, window[from].slot, facts.ptr[from])) {
            double now = nowMilliseconds();
            if (!deadline.hasPassed(now + PAINT_MILLISECONDS)) {
                unpainted.clear();
                while (ahead < window.length && unpainted.length < PAINTED_PER_BATCH) {
                    if (isScanPending(window[ahead].slot) && isUnpainted(graph, window[ahead].slot, facts.ptr[ahead])) {
                        unpainted.append(window[ahead].slot);
                    }
                    ahead += 1;
                }
                graph.paintAhead(unpainted.slice(), executor(), deadline.allowanceOf(PAINT_MILLISECONDS, COUNTED_PAINT_TASKS));
            }
        }
        return ahead;
    }

    size_t coverAncestorsIn(ref Graph graph, const(NearbyNode)[] window, size_t from, size_t to, Deadline deadline) {
        unpainted.clear();
        foreach (offset; from .. to) {
            uint slot = window[offset].slot;
            if (isScanPending(slot) && facts.ptr[offset].freshInRange != 0 && !graph.isFinished(slot)) {
                unpainted.append(slot);
            }
        }
        return graph.coverAncestors(unpainted.slice(), deadline);
    }

    bool isUnpainted(ref const Graph graph, uint slot, ref const ScanFacts found) const {
        return found.freshInRange != 0 && !graph.isFinished(slot) && !graph.structures.at(slot).isPainted;
    }

    void keepExposures(ref Graph graph, const(NearbyNode)[] nodes, ScanRange range) {
        foreach (offset, ref node; nodes) {
            keepExposure(graph, node, facts.ptr[offset], range);
        }
    }

    void keepExposure(ref Graph graph, NearbyNode node, ref ScanFacts found, ScanRange range) {
        if (isScanPending(node.slot) && found.freshInRange != 0) {
            Exposure settled = settleExposure(graph, node.slot, found.exposure);
            if (settled != found.exposure) {
                found = scanFacts(graph, node, range);
                found.exposure = settled;
            }
        }
    }

    bool hasPendingAmong(const(NearbyNode)[] nodes) const {
        size_t index = 0;
        while (index < nodes.length && !isScanPending(nodes[index].slot)) {
            index += 1;
        }
        return index < nodes.length;
    }

    ScanEnd scanAt(ref Graph graph, const(NearbyNode)[] nearby, size_t index, ScanFacts found, ScanRange range, Maybe!uint budget, Urgency urgency) {
        uint slot = nearby[index].slot;
        ScanFacts settled = found;
        if (graph.nodeAt(slot).content == NodeContent.unknown) {
            graph.ensureDepthAt(slot);
            settled = scanFacts(graph, nearby[index], range);
        }
        ScanOutcome outcome = scanNode(graph, nearby[index], settled, range, budget, urgency);
        if (outcome.end == ScanEnd.waitingOnBuilding) {
            rescanAt.ptr[slot] = RESCAN_NOW;
            waiting.append(cast(uint) index);
        } else if (outcome.end == ScanEnd.finished) {
            rescanAt.ptr[slot] = range.nextAfter(travel + widened, outcome);
        }
        return outcome.end;
    }

    void awaitScan(uint slot) {
        awaited.append(slot);
        awaitedTally.asked += 1;
    }

    void scanAwaited(ref Graph graph, ref const NearbyScratch set, ScanRange range, Maybe!uint budget, Deadline deadline) {
        const(NearbyNode)[] nearby = set.nodes.slice();
        awaitedIndices.clear();
        foreach (slot; awaited.slice()) {
            MaybeIndex!uint index = set.indexOf(slot);
            if (index.exists && isScanPending(slot)) {
                awaitedIndices.append(index.value);
            }
        }
        awaited.clear();
        if (awaitedIndices.length > 0) {
            judgeAndScanAwaited(graph, nearby, range, budget, deadline);
        }
    }

    void judgeAndScanAwaited(ref Graph graph, const(NearbyNode)[] nearby, ScanRange range, Maybe!uint budget, Deadline deadline) {
        double start = nowMilliseconds();
        listed.resize(awaitedIndices.length);
        ListedJob context = ListedJob(ScanJob(&graph, &this, nearby.ptr, listed.ptr, range), awaitedIndices.ptr);
        graph.threadViews.begin(graph, ViewSet.graph, pool.participants(), Foresight.blocking);
        ParallelJob job = ParallelJob(&gatherListedFacts, &context, Deadline.init, awaitedIndices.length);
        pool.run(&job);
        graph.threadViews.finish(graph);
        times.exposures += nowMilliseconds() - start;
        size_t item = 0;
        ScanProgress progress = ScanProgress.through;
        while (progress == ScanProgress.through && item < awaitedIndices.length) {
            uint index = awaitedIndices.ptr[item];
            uint slot = nearby[index].slot;
            if (isScanPending(slot) && !graph.structures.at(slot).isBuildingQueued) {
                keepExposure(graph, nearby[index], listed.ptr[item], range);
                ScanFacts found = listed.ptr[item];
                bool awaiting = probeAwaitingPaint(graph, slot, found, Ancestry.uncovered);
                if (awaiting) {
                    uint[1] asked = [slot];
                    graph.paintAhead(asked[], executor(), deadline.allowanceOf(PAINT_MILLISECONDS, COUNTED_PAINT_TASKS));
                    awaited.append(slot);
                } else {
                    size_t before = planned.length;
                    ScanEnd end = scanAt(graph, nearby, index, found, range, budget, Urgency.normal);
                    awaitedTally.scanned += 1;
                    awaitedTally.planned += planned.length - before;
                    foreach (ref each; planned.slice()[before .. $]) {
                        awaitedTally.farthest = higherOf(awaitedTally.farthest, acoshf(higherOf(each.key, 1.0f)));
                    }
                    if (end == ScanEnd.interrupted) {
                        progress = ScanProgress.stopped;
                    }
                }
            }
            if (progress == ScanProgress.through) {
                item += 1;
                if (deadline.hasPassed(nowMilliseconds())) {
                    progress = ScanProgress.stopped;
                }
            }
        }
        foreach (left; awaitedIndices.slice()[item .. $]) {
            awaited.append(nearby[left].slot);
        }
    }

    void findNearCamera(const(NearbyNode)[] nearby, Point!float camera) {
        NearJob context = NearJob(nearby.ptr, bands, camera);
        foreach (band; 0 .. NEAR_BANDS) {
            context.thresholds[band] = coshf(NEAR_BAND_RADII[band]);
        }
        ParallelJob job = ParallelJob(&sortIntoBand, &context, Deadline.init, nearby.length);
        pool.run(&job);
        nearCamera.clear();
        foreach (band; 0 .. NEAR_BANDS) {
            foreach (worker; 0 .. pool.participants()) {
                nearCamera.appendAll(bands[worker].bands[band].slice());
                bands[worker].bands[band].clear();
            }
            if (band + 1 == URGENT_BANDS) {
                nearUrgent = nearCamera.length;
            }
        }
        if (nearCamera.length != nearFound || travel != nearTravel) {
            nearLight = NearLight.lacking;
        }
        nearHead = 0;
        nearFound = nearCamera.length;
        nearListed = nearby.length;
        nearTravel = travel;
    }

    void addMissingNear(ref Graph graph, ref NearbyScratch set, ScanRange range) {
        nearCamera.length = nearFound;
        nearHead = nearFound;
        addMissingAmong(graph, set, range, 0, nearUrgent);
        addMissingAmong(graph, set, range, nearUrgent, nearFound);
        if (rescanAt.length < graph.slotCount) {
            rescanAt.resize(graph.slotCount);
        }
        foreach (index; nearCamera.slice()[nearFound .. $]) {
            nearAsked.clear(set.nodes.ptr[index].slot);
        }
        if (nearCamera.length == nearFound && isIdle()) {
            nearLight = NearLight.whole;
        }
    }

    void addMissingAmong(ref Graph graph, ref NearbyScratch set, ScanRange range, size_t first, size_t end) {
        MissingJob context = MissingJob(&graph, set.nodes.ptr, nearCamera.ptr + first, bands, range.camera, coshf(higherOf(range.range - LIT_MARGIN, 0.0f)));
        ParallelJob job = ParallelJob(&gatherMissing, &context, Deadline.init, end - first);
        pool.run(&job);
        foreach (worker; 0 .. pool.participants()) {
            foreach (missing; bands[worker].missing.slice()) {
                uint slot = missing.from;
                if (missing.side.exists) {
                    set.collectBeside(graph, missing.from, missing.side.value);
                    slot = graph.neighborSlot(missing.from, missing.side.value).value;
                }
                addNear(graph, set, slot);
            }
            bands[worker].missing.clear();
        }
    }

    void addNear(ref const Graph graph, ref const NearbyScratch set, uint slot) {
        MaybeIndex!uint index = set.indexOf(slot);
        nearAsked.cover(slot + 1);
        if (index.exists && !nearAsked.has(slot) && (slot >= rescanAt.length || isScanPending(slot)) && !graph.structures.at(slot).isBuildingQueued) {
            nearAsked.set(slot);
            nearCamera.append(index.value);
        }
    }

    ScanProgress scanNearCamera(ref Graph graph, const(NearbyNode)[] nearby, ScanRange range, Maybe!uint budget, Deadline deadline) {
        ScanProgress progress = ScanProgress.through;
        if (deadline.hasPassed(expectedMilliseconds())) {
            progress = ScanProgress.stopped;
        }
        while (progress == ScanProgress.through && nearHead < nearCamera.length) {
            while (nearHead < nearCamera.length && !isScanPending(nearby[nearCamera.ptr[nearHead]].slot)) {
                nearHead += 1;
            }
            size_t first = nearHead;
            size_t end = judgeNear(graph, nearby, range, first, lowerOf(first + SCAN_WINDOW, nearCamera.length), deadline);
            double covering = nowMilliseconds();
            Ancestry ancestry = ancestryOf(coverNear(graph, nearby, first, end, deadline));
            times.cover += nowMilliseconds() - covering;
            while (progress == ScanProgress.through && nearHead < end) {
                progress = scanNearHead(graph, nearby, range, budget, listed.ptr[nearHead - first], ancestry, deadline);
            }
        }
        return progress;
    }

    ScanProgress scanNearHead(ref Graph graph, const(NearbyNode)[] nearby, ScanRange range, Maybe!uint budget, ScanFacts found, Ancestry ancestry, Deadline deadline) {
        uint index = nearCamera.ptr[nearHead];
        if (!isScanPending(nearby[index].slot)) {
            nearHead += 1;
            return ScanProgress.through;
        } else {
            Urgency urgency = Urgency.normal;
            Maybe!uint allowed = budget;
            if (nearHead < nearUrgent) {
                urgency = Urgency.urgent;
                allowed = Maybe!uint.init;
            }
            ScanProgress progress = scanOnceReady(graph, nearby, index, found, range, allowed, urgency, ancestry);
            if (progress == ScanProgress.through) {
                nearHead += 1;
                if (deadline.hasPassed(expectedMilliseconds())) {
                    progress = ScanProgress.stopped;
                }
            }
            return progress;
        }
    }

    size_t coverNear(ref Graph graph, const(NearbyNode)[] nearby, size_t first, size_t end, Deadline deadline) {
        size_t uncovered = 0;
        unpainted.clear();
        foreach (at; first .. end) {
            uint slot = nearby[nearCamera.ptr[at]].slot;
            if (isScanPending(slot) && !graph.isFinished(slot) && listed.ptr[at - first].freshInRange != 0) {
                unpainted.append(slot);
            }
        }
        if (unpainted.length > 0) {
            uncovered = graph.coverAncestors(unpainted.slice(), leastDeadline(deadline, nowMilliseconds()));
            size_t kept = 0;
            foreach (slot; unpainted.slice()) {
                if (!graph.isFinished(slot) && !graph.structures.at(slot).isPainted) {
                    unpainted.ptr[kept] = slot;
                    kept += 1;
                }
            }
            unpainted.length = kept;
            if (kept > 0 && !deadline.hasPassed(nowMilliseconds() + PAINT_MILLISECONDS)) {
                graph.paintAhead(unpainted.slice(), executor(), deadline.allowanceOf(PAINT_MILLISECONDS, COUNTED_PAINT_TASKS));
            }
        }
        return uncovered;
    }

    size_t judgeNear(ref Graph graph, const(NearbyNode)[] nearby, ScanRange range, size_t first, size_t end, Deadline deadline) {
        if (first < end) {
            double start = nowMilliseconds();
            listed.resize(end - first);
            ListedJob context = ListedJob(ScanJob(&graph, &this, nearby.ptr, listed.ptr, range), nearCamera.ptr + first);
            graph.threadViews.begin(graph, ViewSet.graph, pool.participants(), Foresight.blocking);
            ParallelJob job = ParallelJob(&gatherListedFacts, &context, leastDeadline(deadline, start), end - first);
            pool.run(&job);
            graph.threadViews.finish(graph);
            foreach (item, ref found; listed.slice()[0 .. job.count]) {
                keepExposure(graph, nearby[nearCamera.ptr[first + item]], found, range);
            }
            times.exposures += nowMilliseconds() - start;
            return first + job.count;
        } else {
            return end;
        }
    }

    ScanOutcome scanNode(ref Graph graph, NearbyNode nearbyNode, ScanFacts found, ScanRange range, Maybe!uint budget, Urgency urgency) {
        ScanOutcome outcome = ScanOutcome(found.nearestOutOfRange, found.nearestDropped, ScanEnd.finished, found.range, found.keepRange);
        uint slot = nearbyNode.slot;
        uint wanted = found.freshInRange | found.droppedInRange;
        bool clear = found.exposure == Exposure.clear && found.freshInRange != 0 && probeOpenAir(graph, slot);
        uint index = 0;
        while (index < CORNER_COUNT && outcome.end != ScanEnd.interrupted) {
            uint bit = 1u << index;
            if ((wanted & bit) != 0) {
                ChunkSlot chunk = ChunkSlot(slot, cast(Corner) index);
                float key = range.camera.coshDistance(nearbyNode.transform * chunk.corner.cubeCenter);
                if (budget.exists && planned.length >= budget.value) {
                    outcome.end = ScanEnd.interrupted;
                } else if ((found.droppedInRange & bit) != 0) {
                    plan(graph, chunk, GenKind.restoring, key);
                } else if (clear) {
                    fillAir(graph, chunk);
                } else {
                    bool ready = probeBuildingReady(graph, slot);
                    if (ready) {
                        plan(graph, chunk, GenKind.fresh, key);
                    } else {
                        scheduleBuilding(graph, slot, urgency, range.camera.coshDistance(nearbyNode.transform * Point!float.origin()));
                        outcome.end = ScanEnd.waitingOnBuilding;
                    }
                }
            }
            index += 1;
        }
        if (outcome.end == ScanEnd.finished) {
            foreach (corner; 0 .. CORNER_COUNT) {
                ChunkSlot chunk = ChunkSlot(slot, cast(Corner) corner);
                if (graph.chunks.at(chunk).state == ChunkState.fresh) {
                    graph.wakePutOff(awaitedChunk(chunk));
                }
            }
        }
        return outcome;
    }

    void plan(ref Graph graph, ChunkSlot slot, GenKind kind, float key) {
        graph.chunks.writable(slot).state = ChunkState.generating;
        planned.append(PlannedChunk(slot, key, kind));
        if (kind == GenKind.fresh) {
            awaitedTally.freshPlans += 1;
        }
    }

    void fillAir(ref Graph graph, ChunkSlot slot) {
        awaitedTally.freshPlans += 1;
        Chunk* chunk = graph.chunks.writable(slot);
        chunk.state = ChunkState.generating;
        chunk.predicted = Occupancy.empty;
        integrator.arrivals.append(GenResult(GeneratedVoxels(Voxels.filled(Material.none), Materials.resolved), slot, GenKind.fresh));
    }

    void scheduleBuilding(ref Graph graph, uint slot, Urgency urgency, float key) {
        NodeStructure* node = &graph.structures.at(slot);
        if (graph.structures.buildingAt(slot) is null && !node.isBuildingQueued) {
            node.marks.set(NodeMark.buildingQueued);
            if (urgency == Urgency.urgent) {
                node.marks.set(NodeMark.buildingUrgent);
                urgentBuildingSlots.append(PendingBuilding(slot, key));
            } else {
                node.marks.clear(NodeMark.buildingUrgent);
                buildingSlots.append(PendingBuilding(slot, key));
            }
        } else if (urgency == Urgency.urgent && node.isBuildingQueued && !node.isBuildingUrgent) {
            node.marks.set(NodeMark.buildingUrgent);
            size_t index = 0;
            while (index < buildingSlots.length && buildingSlots.ptr[index].slot != slot) {
                index += 1;
            }
            if (index < buildingSlots.length) {
                foreach (moved; index + 1 .. buildingSlots.length) {
                    buildingSlots.ptr[moved - 1] = buildingSlots.ptr[moved];
                }
                buildingSlots.length -= 1;
                urgentBuildingSlots.append(PendingBuilding(slot, key));
            }
        }
    }

    void submitRequests(ref Graph graph, Deadline deadline) {
        size_t buildings = submitBuildings(graph, urgentBuildingSlots, urgentBuildingSlots.length, deadline);
        size_t farLimit = workerCount * FAR_BUILDINGS_PER_WORKER;
        if (buildingsInFlight + buildings < farLimit && !deadline.isOverdue(nowMilliseconds())) {
            buildings += submitBuildings(graph, buildingSlots, farLimit - buildingsInFlight - buildings, deadline);
        }
        buildingsInFlight += cast(uint) buildings;
        if (buildings > 0) {
            pool.signal();
        }
    }

    size_t restoreFirst(ref Graph graph, const(PendingBuilding)[] slots, Deadline deadline) {
        restoring.clear();
        foreach (pending; slots) {
            restoring.append(pending.slot);
        }
        return graph.restoreBrushesOf(restoring.slice(), deadline);
    }

    size_t gatherRestored(ref Graph graph, PendingBuilding[] slots, size_t room, Deadline deadline) {
        size_t ready = 0;
        size_t index = 0;
        while (index < slots.length && ready < room && (index == 0 || !deadline.isOverdue(nowMilliseconds()))) {
            PendingBuilding pending = slots[index];
            bool restored = graph.probeRestored(pending.slot);
            if (restored) {
                slots[index] = slots[ready];
                slots[ready] = pending;
                ready += 1;
            }
            index += 1;
        }
        return ready;
    }

    size_t submitBuildings(ref Graph graph, ref Array!PendingBuilding slots, size_t room, Deadline deadline) {
        size_t pushed = 0;
        if (graph.overlap == Overlap.pipelined && deadline.isBounded) {
            pushed = gatherRestored(graph, slots.slice(), room, deadline);
        } else {
            pushed = restoreFirst(graph, slots.slice()[0 .. lowerOf(slots.length, room)], deadline);
        }
        plans.resize(pushed);
        BuildingJob context = BuildingJob(&graph, slots.ptr, plans.ptr);
        ParallelJob job = ParallelJob(&makeBuildingPlan, &context, Deadline.init, pushed);
        pool.run(&job);
        foreach (index, pending; slots.slice()[0 .. pushed]) {
            graph.unpin(pending.slot);
            queues.buildings.push(pending.key, BuildingRequest(plans.ptr[index], pending.slot));
        }
        foreach (index; pushed .. slots.length) {
            slots.ptr[index - pushed] = slots.ptr[index];
        }
        slots.length -= pushed;
        return pushed;
    }

    void rekeyWork(ref Graph graph, ref const NearbyScratch set, ScanRange range) {
        float reachOf(uint slot, MaybeIndex!uint index) {
            if (index.exists) {
                return range.rangeAt(graph.nodeAt(slot).content, set.nodes.ptr[index.value].transform * Point!float.origin());
            } else {
                return range.rangeFor(graph.nodeAt(slot).content);
            }
        }
        WorkKeys keysOf(uint slot, Point!float at) {
            WorkKeys keys;
            keys.index = set.indexOf(slot);
            if (keys.index.exists) {
                keys.key = range.camera.coshDistance(set.nodes.ptr[keys.index.value].transform * at);
            }
            return keys;
        }
        Maybe!float chunkKey(ref GenRequest request) {
            WorkKeys keys = keysOf(request.chunk.slot, request.chunk.corner.cubeCenter);
            if (request.kind != GenKind.fresh) {
                return Maybe!float.of(keys.key);
            } else if (keys.key > coshf(reachOf(request.chunk.slot, keys.index))) {
                request.params.release();
                graph.chunks.existing(request.chunk).state = ChunkState.fresh;
                graph.wakePutOff(awaitedChunk(request.chunk));
                inFlight -= 1;
                rescanAt.ptr[request.chunk.slot] = RESCAN_NOW;
                return Maybe!float.init;
            } else {
                return Maybe!float.of(keys.key);
            }
        }
        Maybe!float buildingKey(ref BuildingRequest request) {
            WorkKeys keys = keysOf(request.slot, Point!float.origin());
            if (keys.key > coshf(reachOf(request.slot, keys.index) + NODE_RADIUS)) {
                request.plan.release();
                clearBuildingQueued(graph, request.slot);
                buildingsInFlight -= 1;
                rescanAt.ptr[request.slot] = RESCAN_NOW;
                return Maybe!float.init;
            } else {
                return Maybe!float.of(keys.key);
            }
        }
        void dropLeft(ref Array!PendingBuilding slots) {
            size_t kept = 0;
            foreach (pending; slots.slice()) {
                WorkKeys keys = keysOf(pending.slot, Point!float.origin());
                if (keys.key > coshf(reachOf(pending.slot, keys.index) + NODE_RADIUS)) {
                    clearBuildingQueued(graph, pending.slot);
                    rescanAt.ptr[pending.slot] = RESCAN_NOW;
                } else {
                    slots.ptr[kept] = PendingBuilding(pending.slot, keys.key);
                    kept += 1;
                }
            }
            slots.length = kept;
        }
        rekeyed!chunkKey(queues.generations);
        rekeyed!buildingKey(queues.buildings);
        dropLeft(urgentBuildingSlots);
        dropLeft(buildingSlots);
        keyedTravel = travel;
    }

    void forget(const(Unloaded)[] unloaded) {
        foreach (entry; unloaded) {
            if (entry.slot < rescanAt.length) {
                rescanAt.ptr[entry.slot] = RESCAN_NOW;
            }
        }
    }

    bool isIdle() const {
        return inFlight == 0 && buildingsInFlight == 0 && buildingSlots.length == 0 && urgentBuildingSlots.length == 0 && planned.length == 0;
    }

    void settle(ref Graph graph) {
        takeRequested(graph);
        while (!isIdle()) {
            planParams(graph, Deadline.init);
            submitRequests(graph, Deadline.init);
            uint seen = atomicLoad(queues.completed);
            uint integrated = integrate(graph, Deadline.init);
            if (integrated == 0) {
                queues.await(seen);
            }
            takeRequested(graph);
        }
    }

    uint integrate(ref Graph graph, Deadline deadline) {
        uint integrated = 0;
        BuildingResult built;
        bool popped = queues.popBuilt(built);
        while (popped) {
            integrateBuilding(graph, built);
            integrated += 1;
            popped = queues.popBuilt(built);
        }
        GenResult result;
        popped = true;
        double now = nowMilliseconds();
        while (popped && !deadline.hasPassed(now + integrator.pendingMilliseconds()) && integrator.arrivals.length < INTEGRATION_BATCH) {
            popped = queues.popGenerated(result);
            if (popped) {
                inFlight -= 1;
                integrated += 1;
                integrator.arrivals.append(result);
            }
            now = nowMilliseconds();
        }
        integrator.run(graph, executor());
        return integrated;
    }

    void integrateBuilding(ref Graph graph, BuildingResult built) {
        buildingsInFlight -= 1;
        clearBuildingQueued(graph, built.slot);
        if (graph.structures.buildingAt(built.slot) !is null) {
            built.building.release();
        } else {
            graph.structures.storeBuilding(built.slot, built.building);
        }
        if (built.slot < rescanAt.length) {
            rescanAt.ptr[built.slot] = RESCAN_NOW;
        }
    }

    void release() {
        foreach (index; 0 .. pool.participants()) {
            bands[index].release();
        }
        free(bands);
        bands = null;
        integrator.release();
        pool.release();
        free(pool);
        pool = null;
        workerCount = 0;
        queues.release();
        free(queues);
        queues = null;
        buildingSlots.release();
        urgentBuildingSlots.release();
        planned.release();
        made.release();
        runs.release();
        plans.release();
        facts.release();
        nearCamera.release();
        nearAsked.release();
        listed.release();
        around.release();
        rescanAt.release();
        waiting.release();
        awaited.release();
        awaitedIndices.release();
        unpainted.release();
        restoring.release();
    }
}

bool probeStructureReady(ref Graph graph, uint slot) {
    return graph.overlap != Overlap.pipelined || graph.isFinished(slot) || graph.probeCovered(slot);
}

Exposure settleExposure(ref Graph graph, uint slot, Exposure judged) {
    if (judged != Exposure.unjudged) {
        graph.nodeAt(slot).exposure = judged;
    }
    if (judged == Exposure.buried) {
        graph.bury(slot);
        return Exposure.mixed;
    } else {
        return judged;
    }
}

bool probeBuildingReady(ref Graph graph, uint slot) {
    bool needsBuilding = graph.ensureStructureAt(slot);
    return !needsBuilding || graph.structures.buildingAt(slot) !is null;
}

