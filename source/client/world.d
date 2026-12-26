module client.world;

import core.stdc.math : coshf, logf, tanhf;
import base.array : Array;
import base.clock : Allowance, COUNTED_PAINT_TASKS, Deadline, PhaseTimes, nowMilliseconds, threadCpuMilliseconds;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, higherOf, lowerOf;
import base.parallel : MAIN_WORKER, ParallelJob;
import base.vector3 : Vec3;
import client.arrivals : markAbsentBeside, resolveIfExposed, resolveMaterials;
import client.camera : CAMERA_FORWARD;
import client.lenses : PlacedLenses;
import client.lightpass : LightPass, lapseLightBy;
import client.ranks : Vantage;
import client.streaming : Pacing, Streamer, isSamePoint;
import common.chunks : Cause;
import common.content.load : Loaded;
import common.eviction : Evictor, Unloaded;
import common.finish : Finish;
import common.graph : Graph, MeshReach, Overlap, Quiet;
import common.look : Look;
import common.material : MaterialSet, has, including, isGlowing, joined, without;
import common.neighbors : chunkNeighborId, neighborAxisMap, touchChunksReading, touchChunksSurrounding;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, Glow, cellIndex;
import common.perception : Bend, Lenses, ViewEffects, isLens;
import common.position : Position;
import common.raycast.bent : bentRayCast;
import common.raycast.graph : GraphCastHit, rayCast;
import common.signs : SignText;
import common.traversal : LOADING_PAINT_BATCH, LOADING_PAINT_MILLISECONDS, NearbyNode, NearbyScratch, PAINT_BATCH, PAINT_MILLISECONDS, fittedTo;
import common.worldgen.blueprint : Under;
import common.worldgen.generation : Worldgen;
import common.worldgen.gravity : lookAt, underAt;
import common.worldgen.store : AheadPass, AheadStart;
import contract.grounds : Below;
import contract.material : Material;
import geometry.cube : Cell, Direction, boundaryOf;
import geometry.honeycomb : NODE_RADIUS;
import geometry.lorentz : Motion, Point, Vec4;
import geometry.ray : Ray;

enum float NEARBY_PADDING = 0.05f;
enum float NEARBY_REBUILD_DISTANCE = 0.25f;
enum double REBUILD_NARROW_TRAVEL = 4 * NEARBY_REBUILD_DISTANCE;
enum double REBUILD_ABANDON_TRAVEL = FULL_RADIUS - CAMERA_REACH;
enum float REBUILD_GROWTH = 0.25f;
enum float CUT_PER_OVERRUN_LOG = 0.5f;
enum float REBASE_DISTANCE = NODE_RADIUS + 1.0f;
enum float REDERIVE_RADIUS = 6.0f;
enum double TELEPORT_TRAVEL = 1.0e3;
enum float RENDER_RADIUS = 8.0f;
enum float OPEN_LOAD_SHARE = 0.74072f;
enum float DEEP_LOAD_SHARE = 0.78254f;
enum float FULL_RADIUS = 4.5f;
enum float CAMERA_REACH = 2.0f;
enum double LEAST_STEP_BUDGET = 4.0;
enum double MOST_STEP_BUDGET = 8.0;
enum double LOADING_MOST_STEP_BUDGET = DISPLAY_FRAME_MILLISECONDS - IDLE_TARGET_MILLISECONDS;
enum double DISPLAY_FRAME_MILLISECONDS = 1000.0 / 60;
enum double IDLE_TARGET_MILLISECONDS = 3.0;
enum double BUDGET_GAIN = 0.25;
enum double BUDGET_LOSS = 1.0;
enum double NEARBY_SHARE = 0.8;
enum double NEARBY_LEAST_MILLISECONDS = 1.0;
enum double STREAMER_LEAST_MILLISECONDS = 1.0;
enum uint NEARBY_CHECKS = 512;
enum uint STREAMER_CHECKS = 256;
enum double LIGHT_LEAST_MILLISECONDS = 2.0;
enum uint LIGHT_CHECKS = 4096;
version (WebAssembly) {
    enum size_t STRUCTURE_CANDIDATES = 16;
    enum size_t LOADING_CANDIDATES = 16;
} else {
    enum size_t STRUCTURE_CANDIDATES = 256;
    enum size_t LOADING_CANDIDATES = 512;
}
enum double RECOVERY_BUDGET_MILLISECONDS = 8.0;
enum Overlap PAINT_OVERLAP = Overlap.pipelined;

struct Placement {
    ChunkId chunk;
    Cell coords;
}

enum NearbyStage : ubyte {
    initial,
    published,
    rederiving,
    rebuilding,
}

enum Arrival : ubyte {
    loading,
    settled,
}

enum Ahead : ubyte {
    idle,
    planned,
    started,
    finished,
}

struct Rider {
    ParallelJob* job;
    void function(void* context, ref LocalWorld world) settle;
    void* context;
}

struct NearbyStats {
    double slicedMilliseconds = 0;
    double recoveryMilliseconds = 0;
    double pendingTravel = 0;
    uint pendingFrames;
    uint publishes;
    uint recoveries;
    uint grown;
    uint narrowings;
    uint abandons;
    uint rebases;
}

struct StepTimes {
    double join = 0;
    double paint = 0;
    double start = 0;
    double keep = 0;
    double advance = 0;
    double follow = 0;
}

struct StepPhases {
    PhaseTimes paint;
    PhaseTimes nearby;
    PhaseTimes streamer;
    PhaseTimes evict;
    PhaseTimes light;
    PhaseTimes nearbyCpu;
    PhaseTimes streamerCpu;
}

struct LocalWorld {
    Graph graph;
    Streamer streamer;
    NearbyScratch[2] nearby;
    Position cameraPosition;
    Point!float publishedPoint;
    Point!float pendingPoint;
    Point!float trackedCamera;
    Vec3!float cameraUp = Vec3!float(0, 1, 0);
    ViewEffects view;
    uint trackedVersion;
    NearbyNode[] cachedNodes;
    Array!Unloaded unloaded;
    Array!uint candidates;
    double rebuildTravel = 0;
    double startTravel = 0;
    double stepBudget = MOST_STEP_BUDGET;
    uint nearbyChecks;
    uint streamerChecks;
    uint lightChecks;
    Pacing pacing;
    double aheadMilliseconds = 0;
    float shellReach = float.infinity;
    float renderRadius;
    float radiusCut = 0;
    float publishedCut = 0;
    float pendingCut = 0;
    float tanhReach;
    uint published;
    uint nearbyVersion;
    uint listVersion;
    uint epoch;
    Evictor evictor;
    LightPass light;
    PlacedLenses lenses;
    StepPhases phases;
    StepTimes times;
    NearbyStats nearbyStats;
    NearbyStage nearbyStage;
    Arrival arrival;
    Arrival meshing;
    Ahead ahead;
    Maybe!Rider rider;
    Maybe!Rider meshPass;
    double meshFloor = 0;
    double meshJoined = 0;
    double meshStopped = 0;
    double frameBegan = 0;
    double frameWork = 0;

    static LocalWorld make(ubyte dimension, Worldgen worldgen, float tanhReach, const(Loaded)* loaded, uint workers) {
        LocalWorld world;
        world.graph = Graph.make(dimension, worldgen, loaded);
        world.graph.bindView();
        world.streamer = Streamer.make(workers);
        world.cameraPosition = Position.origin();
        world.renderRadius = RENDER_RADIUS;
        world.tanhReach = tanhReach;
        return world;
    }

    void release() {
        joinAhead();
        graph.settleAhead(streamer.executor());
        streamer.release();
        nearby[0].release();
        nearby[1].release();
        evictor.release();
        light.release();
        lenses.release();
        unloaded.release();
        candidates.release();
        graph.release();
    }

    MaybeIndex!uint cameraNearbyIndex() const {
        return nearby[published].indexOf(graph.slotOf(cameraPosition.node).value);
    }

    Motion!float cameraInNearbyFrame() const {
        return nearby[published].nodes.ptr[cameraNearbyIndex().value].transform * cameraPosition.local;
    }

    Vantage vantage() const {
        if (cameraNearbyIndex().exists) {
            return Vantage(&nearby[published], cameraInNearbyFrame() * Point!float.origin(), streamer.travel);
        } else {
            return Vantage(null, Point!float.origin(), streamer.travel);
        }
    }

    const(Look)* lookAtCamera() const {
        return graph.lookAt(cameraPosition);
    }

    Maybe!float placeLoadRadius() const {
        const(Under)* under = graph.underAt(cameraPosition);
        if (under !is null) {
            return Maybe!float.of(under.loadRadius);
        } else {
            return graph.structures.blueprint.loadRadius;
        }
    }

    float openLoadRadius() const {
        return renderRadius * OPEN_LOAD_SHARE;
    }

    float loadRadius() const {
        Maybe!float place = placeLoadRadius();
        if (place.exists) {
            return lowerOf(place.value, openLoadRadius());
        } else {
            return openLoadRadius();
        }
    }

    float deepRadius() const {
        Maybe!float widest;
        foreach (ref under; graph.structures.blueprint.unders.slice()) {
            if (under.below == Below.ground) {
                float reach = lowerOf(under.loadRadius, openLoadRadius()) * DEEP_LOAD_SHARE;
                if (!widest.exists || reach > widest.value) {
                    widest = Maybe!float.of(reach);
                }
            }
        }
        if (graph.underAt(cameraPosition) !is null) {
            return loadRadius();
        } else if (!widest.exists) {
            return lowerOf(loadRadius(), FULL_RADIUS);
        } else {
            return lowerOf(loadRadius(), widest.value);
        }
    }

    void paceBy(double idleMilliseconds) {
        if (arrival == Arrival.loading) {
            double spare = DISPLAY_FRAME_MILLISECONDS - IDLE_TARGET_MILLISECONDS - frameWork;
            stepBudget = clamped(stepBudget + gainOn(spare) * spare, LEAST_STEP_BUDGET, LOADING_MOST_STEP_BUDGET);
        } else {
            double spare = idleMilliseconds - IDLE_TARGET_MILLISECONDS;
            stepBudget = clamped(stepBudget + gainOn(spare) * spare, LEAST_STEP_BUDGET, MOST_STEP_BUDGET);
        }
    }

    double meshMilliseconds(double settled) const {
        if (meshing == Arrival.loading) {
            return higherOf(settled, stepBudget);
        } else {
            return settled;
        }
    }

    void settleMeshing(size_t backlog) {
        if (arrival == Arrival.settled && backlog == 0) {
            meshing = Arrival.settled;
        }
    }

    double gainOn(double spare) const {
        if (spare < 0) {
            return BUDGET_LOSS;
        } else {
            return BUDGET_GAIN;
        }
    }

    void planAhead() {
        if (ahead == Ahead.idle) {
            candidates.clear();
            const(NearbyScratch)* next = pending();
            if (nearby[published].isBuilding()) {
                nearby[published].collectUnpainted(graph, candidates, paintBatch());
            } else if (next.isBuilding() && !next.isKeeping()) {
                next.collectUnpainted(graph, candidates, paintBatch());
            }
            streamer.collectUnstructured(graph, cachedNodes, candidates, candidates.length + paintCandidates());
            if (graph.startAhead(candidates.slice(), streamer.executor(), paintAllowance()) == AheadStart.painting) {
                ahead = Ahead.started;
            } else {
                ahead = Ahead.planned;
            }
        }
    }

    bool isRidable() const {
        return ahead != Ahead.started && !rider.exists;
    }

    void ride(Rider started) {
        assert(isRidable());
        rider = Maybe!Rider.of(started);
        streamer.executor().start(started.job);
    }

    void passMeshes(Rider started, double floor) {
        assert(!meshPass.exists);
        meshPass = Maybe!Rider.of(started);
        meshFloor = floor;
        streamer.executor().start(started.job);
    }

    void joinAhead() {
        if (meshPass.exists) {
            double now = nowMilliseconds();
            meshJoined = now;
            bool worked = true;
            while (worked && now < meshFloor) {
                worked = meshPass.value.job.workOnce(MAIN_WORKER);
                now = nowMilliseconds();
            }
            meshStopped = now;
            streamer.executor().stop(meshPass.value.job);
        }
        if (ahead == Ahead.started) {
            double start = nowMilliseconds();
            AheadPass pass = graph.finishAhead(streamer.executor());
            aheadMilliseconds = nowMilliseconds() - start;
            if (pass == AheadPass.finished) {
                ahead = Ahead.finished;
            } else {
                ahead = Ahead.idle;
            }
        } else if (ahead == Ahead.planned) {
            ahead = Ahead.idle;
        }
        joinRiding(rider);
        joinRiding(meshPass);
    }

    void loadFurther(Deadline deadline) {
        if (!isRidden(rider) && !isRidden(meshPass)) {
            if (meshPass.exists) {
                meshJoined = nowMilliseconds();
                meshStopped = meshJoined;
            }
            joinRiding(rider);
            joinRiding(meshPass);
            graph.finishAhead(streamer.executor());
            if (cameraNearbyIndex().exists) {
                if (nearbyStage == NearbyStage.initial) {
                    buildInitialNearby(deadline);
                }
                driveStreamer(deadline);
                ahead = Ahead.idle;
                planAhead();
            }
            light.settle(graph, streamer.executor(), deadline, vantage());
        }
    }

    void driveStreamer(Deadline deadline) {
        streamer.drive(graph, nearby[published], cameraPosition, cameraInNearbyFrame(), loadRadius(), deepRadius(), shellReach, nearbyVersion, pacing, deadline);
        cachedNodes = nearby[published].nodes.slice();
    }

    bool isRidden(ref const Maybe!Rider riding) const {
        return riding.exists && !riding.value.job.isComplete();
    }

    void joinRiding(ref Maybe!Rider riding) {
        if (riding.exists) {
            double start = nowMilliseconds();
            Rider done = riding.value;
            riding = Maybe!Rider.init;
            streamer.executor().joinClaimed(done.job);
            done.settle(done.context, this);
            aheadMilliseconds += nowMilliseconds() - start;
        }
    }

    NearbyScratch* pending() {
        return &nearby[1 - published];
    }

    void beginPendingAtCamera() {
        pending().begin(graph, cameraPosition, rebuildDistance(), FULL_RADIUS);
        pendingPoint = cameraPosition.local * Point!float.origin();
        pendingCut = radiusCut;
    }

    void update(Pacing chosen) {
        frameBegan = nowMilliseconds();
        pacing = chosen;
        times = StepTimes.init;
        graph.overlap = overlapOf(chosen);
        joinAhead();
        double start = nowMilliseconds();
        times.join = aheadMilliseconds;
        double end = start + stepBudget - phases.evict.lastMs - phases.light.lastMs - aheadMilliseconds;
        graph.pumpAhead(streamer.executor());
        if (ahead == Ahead.idle) {
            paintAhead(stepDeadline(end));
        }
        double painted = nowMilliseconds();
        times.paint = painted - start;
        double paintedCpu = threadCpuMilliseconds();
        Deadline deadline = phaseDeadline(pacing, higherOf(end - phases.streamer.lastMs, painted + (end - painted) * NEARBY_SHARE), NEARBY_LEAST_MILLISECONDS, &nearbyChecks, NEARBY_CHECKS);
        if (nearbyStage == NearbyStage.initial) {
            buildInitialNearby(deadline);
        } else if (!cameraNearbyIndex().exists) {
            recoverNearby();
        } else {
            refreshNearby(deadline);
        }
        double followed = nowMilliseconds();
        followCamera();
        times.follow = nowMilliseconds() - followed;
        keepCameraCollected();
        trackTravel();
        double found = nowMilliseconds();
        double foundCpu = threadCpuMilliseconds();
        driveStreamer(phaseDeadline(pacing, end, STREAMER_LEAST_MILLISECONDS, &streamerChecks, STREAMER_CHECKS));
        double streamed = nowMilliseconds();
        double streamedCpu = threadCpuMilliseconds();
        evict();
        double swept = nowMilliseconds();
        graph.pumpAhead(streamer.executor());
        light.settle(graph, streamer.executor(), phaseDeadline(pacing, end, LIGHT_LEAST_MILLISECONDS, &lightChecks, LIGHT_CHECKS), vantage());
        settleArrival();
        double ended = nowMilliseconds();
        phases.paint.add(painted - start + aheadMilliseconds);
        phases.nearby.add(found - painted);
        phases.streamer.add(streamed - found);
        phases.evict.add(swept - streamed);
        phases.light.add(ended - swept);
        phases.nearbyCpu.add(foundCpu - paintedCpu);
        phases.streamerCpu.add(streamedCpu - foundCpu);
        ahead = Ahead.idle;
        aheadMilliseconds = 0;
    }

    void settleArrival() {
        if (isWorldgenSettled()) {
            arrival = Arrival.settled;
        }
    }

    Overlap overlapOf(Pacing chosen) const {
        if (PAINT_OVERLAP == Overlap.pipelined && chosen == Pacing.budgeted && streamer.pool.workerCount > 0) {
            return Overlap.pipelined;
        } else {
            return Overlap.joined;
        }
    }

    size_t paintCandidates() const {
        if (nearbyStage == NearbyStage.initial) {
            return LOADING_CANDIDATES;
        } else {
            return STRUCTURE_CANDIDATES;
        }
    }

    double paintMilliseconds() const {
        if (nearbyStage == NearbyStage.initial) {
            return LOADING_PAINT_MILLISECONDS;
        } else {
            return PAINT_MILLISECONDS;
        }
    }

    size_t paintBatch() const {
        if (nearbyStage == NearbyStage.initial) {
            return LOADING_PAINT_BATCH;
        } else {
            return PAINT_BATCH;
        }
    }

    Allowance paintAllowance() const {
        if (pacing == Pacing.counted) {
            return Allowance(paintMilliseconds(), Maybe!size_t.of(COUNTED_PAINT_TASKS));
        } else {
            return Allowance(paintMilliseconds());
        }
    }

    void paintAhead(Deadline deadline) {
        if (graph.structures.grower.paintAhead !is null) {
            candidates.clear();
            streamer.collectUnstructured(graph, cachedNodes, candidates, paintCandidates());
            graph.paintAhead(candidates.slice(), streamer.executor(), paintAllowance().fittedTo(deadline, nowMilliseconds()));
        }
    }

    Deadline stepDeadline(double end) const {
        if (pacing == Pacing.budgeted) {
            return Deadline.at(end);
        } else {
            return Deadline.init;
        }
    }

    void evict() {
        if (!graph.isAheadSettled() && evictor.isBehind(graph)) {
            graph.quiet = Quiet.wanted;
        }
        if (graph.isAheadSettled()) {
            graph.quiet = Quiet.flowing;
            size_t first = unloaded.length;
            NearbyScratch* next = pending();
            const(NearbyScratch)* building = null;
            if (next.isBuilding()) {
                building = next;
            }
            evictor.sweep(graph, nearby[published], building, cameraInNearbyFrame() * Point!float.origin(), unloaded, nowMilliseconds());
            streamer.forget(unloaded.slice()[first .. $]);
        }
    }

    void keepCameraCollected() {
        uint cameraSlot = graph.slotOf(cameraPosition.node).value;
        nearby[published].collectAround(graph, cameraSlot, cameraInNearbyFrame() * Point!float.origin(), CAMERA_REACH);
        NearbyScratch* next = pending();
        MaybeIndex!uint index = next.indexOf(cameraSlot);
        if (next.isBuilding() && !next.isKeeping() && index.exists) {
            next.collectAround(graph, cameraSlot, next.nodes.ptr[index.value].transform * cameraPosition.local * Point!float.origin(), CAMERA_REACH);
        }
        cachedNodes = nearby[published].nodes.slice();
    }

    void trackTravel() {
        Point!float camera = cameraInNearbyFrame() * Point!float.origin();
        if (trackedVersion != nearbyVersion) {
            streamer.travel += NEARBY_PADDING;
        } else if (!isSamePoint(camera, trackedCamera)) {
            streamer.travel += trackedCamera.distance(camera);
        }
        trackedCamera = camera;
        trackedVersion = nearbyVersion;
    }

    void buildInitialNearby(Deadline deadline) {
        NearbyScratch* current = &nearby[published];
        if (!current.isBuilding() || !cameraNearbyIndex().exists) {
            current.begin(graph, cameraPosition, rebuildDistance(), FULL_RADIUS);
            publishedPoint = cameraPosition.local * Point!float.origin();
            publishedCut = radiusCut;
            nearbyVersion += 1;
            listVersion += 1;
            streamer.travel += TELEPORT_TRAVEL;
            startTravel = streamer.travel;
        }
        double advancing = nowMilliseconds();
        current.advance(graph, deadline, streamer.executor(), paintAllowance(), paintBatch());
        times.advance = nowMilliseconds() - advancing;
        if (!current.isBuilding()) {
            nearbyStage = NearbyStage.published;
        }
        cachedNodes = current.nodes.slice();
    }

    void recoverNearby() {
        double start = nowMilliseconds();
        NearbyScratch* next = pending();
        if (!next.isBuilding() || next.isKeeping() || !next.indexOf(graph.slotOf(cameraPosition.node).value).exists) {
            beginPendingAtCamera();
            next.advance(graph, Deadline.at(start + RECOVERY_BUDGET_MILLISECONDS), streamer.executor(), paintAllowance(), paintBatch());
        }
        nearbyStats.recoveries += 1;
        nearbyStats.recoveryMilliseconds += nowMilliseconds() - start;
        streamer.travel += TELEPORT_TRAVEL;
        startTravel = streamer.travel;
        publish(pendingPoint);
    }

    void refreshNearby(Deadline deadline) {
        double start = nowMilliseconds();
        NearbyScratch* current = &nearby[published];
        NearbyScratch* next = pending();
        Point!float camera = cameraInNearbyFrame() * Point!float.origin();
        if ((current.isBuilding() || nearbyStage == NearbyStage.rebuilding) && streamer.travel - startTravel > REBUILD_ABANDON_TRAVEL) {
            abandonRebuild(deadline);
        } else if (current.isBuilding()) {
            current.advance(graph, deadline, streamer.executor(), paintAllowance(), paintBatch());
            cachedNodes = current.nodes.slice();
        } else {
            double traveled = streamer.travel - rebuildTravel;
            if (next.isBuilding() && !next.isKeeping() && traveled > REBUILD_NARROW_TRAVEL) {
                cutRadius(traveled);
                next.narrow(rebuildDistance());
                pendingCut = radiusCut;
                rebuildTravel = streamer.travel;
                nearbyStats.narrowings += 1;
            } else if (nearbyStage == NearbyStage.published && (publishedPoint.coshDistance(camera) > coshf(NEARBY_REBUILD_DISTANCE) || publishedCut > 0 || radiusCut > 0 || isOutreached())) {
                current.beginRederive(graph.slotOf(cameraPosition.node).value, camera, FULL_RADIUS + NODE_RADIUS);
                nearbyStage = NearbyStage.rederiving;
            }
            if (nearbyStage == NearbyStage.rederiving) {
                double starting = nowMilliseconds();
                current.continueRederive(graph, deadline, streamer.executor());
                if (!current.isRederiving()) {
                    startNext(camera);
                }
                times.start = nowMilliseconds() - starting;
            }
            if (nearbyStage == NearbyStage.rebuilding) {
                nearbyStats.pendingFrames += 1;
                double keeping = nowMilliseconds();
                next.continueKeeping(*current, deadline, streamer.executor());
                double advancing = nowMilliseconds();
                times.keep = advancing - keeping;
                next.advance(graph, deadline, streamer.executor(), paintAllowance(), paintBatch());
                times.advance = nowMilliseconds() - advancing;
                if (!next.isBuilding()) {
                    publishOrRestart();
                }
            }
        }
        nearbyStats.slicedMilliseconds += nowMilliseconds() - start;
    }

    void abandonRebuild(Deadline deadline) {
        NearbyScratch* next = pending();
        cutRadius(streamer.travel - rebuildTravel);
        beginPendingAtCamera();
        rebuildTravel = streamer.travel;
        startTravel = streamer.travel;
        next.advance(graph, deadline, streamer.executor(), paintAllowance(), paintBatch());
        nearbyStats.abandons += 1;
        publish(pendingPoint);
    }

    float rebuildDistance() const {
        return loadRadius() - radiusCut + NEARBY_PADDING;
    }

    bool isOutreached() const {
        return nearby[published].coshThreshold < coshf(rebuildDistance() + NODE_RADIUS);
    }

    void cutRadius(double traveled) {
        if (traveled > NEARBY_REBUILD_DISTANCE) {
            radiusCut += CUT_PER_OVERRUN_LOG * logf(cast(float)(traveled / NEARBY_REBUILD_DISTANCE));
        } else if (traveled < NEARBY_REBUILD_DISTANCE / 2) {
            radiusCut -= REBUILD_GROWTH;
        }
        radiusCut = higherOf(lowerOf(radiusCut, loadRadius() - FULL_RADIUS), 0.0f);
    }

    void startNext(Point!float camera) {
        NearbyScratch* current = &nearby[published];
        NearbyScratch* next = pending();
        next.beginFrom(*current, graph, camera, rebuildDistance(), FULL_RADIUS);
        pendingPoint = camera;
        pendingCut = radiusCut;
        rebuildTravel = streamer.travel;
        startTravel = streamer.travel;
        nearbyStage = NearbyStage.rebuilding;
        nearbyStats.grown += 1;
    }

    void publishOrRestart() {
        NearbyScratch* next = pending();
        if (next.indexOf(graph.slotOf(cameraPosition.node).value).exists) {
            cutRadius(streamer.travel - rebuildTravel);
            nearbyStats.pendingTravel += streamer.travel - startTravel;
            publish(pendingPoint);
        } else {
            beginPendingAtCamera();
            startTravel = streamer.travel;
        }
    }

    void publish(Point!float point) {
        published = 1 - published;
        evictor.depart(graph, nearby[published].departed.slice());
        nearbyStage = NearbyStage.published;
        publishedCut = pendingCut;
        cachedNodes = nearby[published].nodes.slice();
        publishedPoint = point;
        nearbyVersion += 1;
        listVersion += 1;
        nearbyStats.publishes += 1;
    }

    void followCamera() {
        uint cameraSlot = graph.slotOf(cameraPosition.node).value;
        NearbyScratch* current = &nearby[published];
        NearbyScratch* next = pending();
        Motion!float toCamera = current.nodes.ptr[current.indexOf(cameraSlot).value].transform;
        if (!next.isKeeping() && isFarFromOrigin(toCamera * cameraPosition.local)) {
            Motion!float toFrame = toCamera.inverse();
            current.rebase(graph, cameraSlot, toFrame, REDERIVE_RADIUS, streamer.executor());
            publishedPoint = toFrame * publishedPoint;
            trackedCamera = toFrame * trackedCamera;
            listVersion += 1;
            nearbyStats.rebases += 1;
        }
        MaybeIndex!uint index = next.indexOf(cameraSlot);
        if (next.isBuilding() && !next.isKeeping() && index.exists && isFarFromOrigin(next.nodes.ptr[index.value].transform * cameraPosition.local)) {
            Motion!float toFrame = next.nodes.ptr[index.value].transform.inverse();
            next.rebase(graph, cameraSlot, toFrame, REDERIVE_RADIUS, streamer.executor());
            pendingPoint = toFrame * pendingPoint;
        }
    }

    bool isWorldgenSettled() const {
        return nearbyStage == NearbyStage.published && !isOutreached() && !nearby[published].isBuilding() && radiusCut == 0 && publishedCut == 0 && streamer.isIdle() && streamer.waiting.length == 0 && streamer.scanCursor >= cachedNodes.length && graph.isAheadSettled() && graph.chunks.isLit();
    }

    Maybe!GraphCastHit castCenterRay() const {
        return castViewRay(tanhReach);
    }

    Maybe!GraphCastHit castViewRay(float tanhDistance) const {
        return castRayFrom(cameraPosition, tanhDistance, view.visible, view.bend);
    }

    Maybe!GraphCastHit castRayFrom(Position eye, float tanhDistance, MaterialSet hits, Bend bend) const {
        if (bend.isPlain()) {
            return graph.rayCast(eye, forwardRay(), tanhDistance, hits);
        } else {
            Maybe!GraphCastHit near = graph.bentRayCast(eye, forwardRay(), lowerOf(tanhDistance, tanhReach), hits, bend);
            if (near.exists || tanhDistance <= tanhReach) {
                return near;
            } else {
                return graph.rayCast(eye, forwardRay(), tanhDistance, hits);
            }
        }
    }

    bool isEmptyAt(Placement placement) const {
        const(Chunk)* chunk = graph.chunks.at(ChunkSlot(graph.slotOf(placement.chunk.node).value, placement.chunk.corner));
        return chunk.state == ChunkState.populated && chunk.voxels.at(cellIndex(graph.layout.dimension, placement.coords.x, placement.coords.y, placement.coords.z)) == Material.none;
    }

    Maybe!Material targetMaterial() const {
        Maybe!GraphCastHit hit = castCenterRay();
        if (hit.exists) {
            return Maybe!Material.of(materialAtHit(hit.value));
        } else {
            return Maybe!Material.init;
        }
    }

    Material materialAtHit(GraphCastHit hit) const {
        const(Chunk)* chunk = graph.chunks.at(ChunkSlot(graph.slotOf(hit.chunk.node).value, hit.chunk.corner));
        Cell cell = hit.voxelCoords;
        return chunk.voxels.at(cellIndex(graph.layout.dimension, cell.x, cell.y, cell.z));
    }

    Maybe!Material lensSeenMaterial() const {
        const(Lenses)* lenses = &graph.loaded.lenses;
        Maybe!GraphCastHit first = castCenterRay();
        if (!first.exists || !(*lenses).isLens(materialAtHit(first.value))) {
            return Maybe!Material.init;
        } else {
            Material lens = materialAtHit(first.value);
            MaterialSet through = view.visible.joined(lenses.lenses.ptr[lens.id].reveals).without(MaterialSet.init.including(lens));
            Maybe!GraphCastHit behind = castRayFrom(cameraPosition, tanhReach, through, view.bend);
            if (behind.exists && lenses.lenses.ptr[lens.id].reveals.has(materialAtHit(behind.value))) {
                return Maybe!Material.of(materialAtHit(behind.value));
            } else {
                return Maybe!Material.init;
            }
        }
    }

    bool breakBlock() {
        Maybe!GraphCastHit hit = castCenterRay();
        if (hit.exists) {
            return setVoxel(hit.value.chunk, hit.value.voxelCoords, Material.none, Cause.player);
        } else {
            return false;
        }
    }

    Maybe!Placement placementTarget() const {
        Maybe!GraphCastHit hit = castCenterRay();
        if (hit.exists) {
            return placementBeside(hit.value);
        } else {
            return Maybe!Placement.init;
        }
    }

    Maybe!Placement placementBeside(GraphCastHit hit) const {
        ubyte dimension = graph.layout.dimension;
        Cell coords = hit.voxelCoords;
        int stepped = coords[hit.faceAxis] + hit.faceSign;
        Direction direction = Direction(hit.faceAxis, hit.faceSign);
        Maybe!ChunkId neighbor = graph.chunkNeighborId(hit.chunk, direction);
        if (stepped >= 0 && stepped < dimension) {
            coords[hit.faceAxis] = cast(ubyte) stepped;
            return Maybe!Placement.of(Placement(hit.chunk, coords));
        } else if (neighbor.exists) {
            coords[hit.faceAxis] = boundaryOf(dimension, direction.sign);
            return Maybe!Placement.of(Placement(neighbor.value, neighborAxisMap(hit.chunk.corner, direction).apply(coords)));
        } else {
            return Maybe!Placement.init;
        }
    }

    bool setVoxel(ChunkId chunkId, Cell coords, Material material, Cause cause = Cause.machine) {
        ubyte dimension = graph.layout.dimension;
        ChunkSlot slot = ChunkSlot(graph.slotOf(chunkId.node).value, chunkId.corner);
        if (graph.chunks.at(slot).state != ChunkState.populated) {
            return false;
        } else {
            Chunk* chunk = graph.chunks.existing(slot);
            uint cell = cast(uint) cellIndex(dimension, coords.x, coords.y, coords.z);
            Maybe!Material was;
            if (!chunk.isLayered) {
                was = Maybe!Material.of(chunk.voxels.at(cell));
            }
            graph.edits.record(chunkId, cell, material, was);
            lenses.refresh(graph.loaded.lenses, graph.edits);
            if (chunk.hasDeferredMaterials) {
                graph.resolveMaterials(slot);
            }
            chunk.markEdited();
            layVoxel(slot, coords, material, cause);
            return true;
        }
    }

    void layVoxel(ChunkSlot slot, Cell coords, Material material, Cause cause = Cause.machine) {
        ubyte dimension = graph.layout.dimension;
        Chunk* chunk = graph.chunks.existing(slot);
        Material[] cells = chunk.denseVoxels(dimension);
        cells[cellIndex(dimension, coords.x, coords.y, coords.z)] = material;
        if (graph.materials.isGlowing(material)) {
            chunk.glow = Glow.shown;
        }
        graph.lapseLightBy(slot, cause);
        graph.markAbsentBeside(slot);
        redraw(slot, coords, cause);
    }

    void writeSign(ChunkId chunk, uint cell, SignText written) {
        joinAhead();
        graph.signs.write(chunk, cell, written);
        redrawCell(chunk, cell);
    }

    void writeFinish(ChunkId chunk, uint cell, Finish finish) {
        joinAhead();
        if (finish.isPlain()) {
            graph.finishes.drop(chunk, cell);
        } else {
            graph.finishes.put(chunk, cell, finish);
        }
        redrawCell(chunk, cell);
    }

    void redrawCell(ChunkId chunk, uint cell) {
        ubyte dimension = graph.layout.dimension;
        MaybeIndex!uint node = graph.slotOf(chunk.node);
        if (node.exists && graph.chunks.at(ChunkSlot(node.value, chunk.corner)).state == ChunkState.populated) {
            Cell coords = Cell(cast(ubyte)(cell % dimension), cast(ubyte)(cell / dimension % dimension), cast(ubyte)(cell / (dimension * dimension)));
            redraw(ChunkSlot(node.value, chunk.corner), coords, Cause.player);
        }
    }

    void redraw(ChunkSlot slot, Cell coords, Cause cause) {
        graph.markChangedBy(slot, cause);
        Array!ChunkSlot holders;
        if (graph.meshReach == MeshReach.surroundings) {
            graph.touchChunksSurrounding(slot, holders);
        } else {
            graph.touchChunksReading(slot, coords.as!int(), holders);
        }
        foreach (holder; holders.slice()) {
            graph.markChangedBy(holder, cause);
            graph.resolveIfExposed(holder);
        }
        holders.release();
    }
}

Ray forwardRay() {
    return Ray(Point!float.origin(), Vec4!float([CAMERA_FORWARD.x, CAMERA_FORWARD.y, CAMERA_FORWARD.z, 0]).toNormal());
}

bool isFarFromOrigin(Motion!float camera) {
    return (camera * Point!float.origin()).v.c[3] > coshf(REBASE_DISTANCE);
}

Deadline phaseDeadline(Pacing pacing, double planned, double leastMilliseconds, uint* checks, uint counted) {
    final switch (pacing) {
        case Pacing.unbudgeted:
            return Deadline.init;
        case Pacing.budgeted:
            return Deadline.at(higherOf(planned, nowMilliseconds() + leastMilliseconds));
        case Pacing.counted:
            *checks = counted;
            return Deadline.counted(checks);
    }
}
