module client.world;

import core.stdc.math : coshf, expf, logf, powf, tanhf;
import base.array : Array;
import base.clock : Allowance, COUNTED_PAINT_TASKS, Deadline, PhaseTimes, nowMilliseconds, threadCpuMilliseconds;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, higherOf, lowerOf;
import base.parallel : ParallelJob;
import base.vector3 : Vec3;
import client.arrivals : resolveIfExposed, resolveMaterials;
import client.camera : CAMERA_FORWARD;
import client.lenses : PlacedLenses;
import client.meshing : touchChunksTracing;
import client.streaming : Pacing, Streamer, isSamePoint;
import common.eviction : Evictor, Unloaded;
import common.graph : Graph, MeshReach;
import common.look : Color, Look, Tint;
import common.neighbors : chunkNeighborId, hasGlowAround, neighborAxisMap, touchChunksReading, touchChunksSurrounding;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, Glow, cellIndex;
import common.material : MaterialSet, glowing, has, including, isOccluding, isSeeThrough, joined, without;
import common.perception : PLAIN_FOG_SHARPNESS, ViewEffects, lensMaterials;
import perception = common.perception;
import common.position : Position;
import common.raycast.graph : GraphCastHit, rayCast;
import common.traversal : LOADING_PAINT_BATCH, LOADING_PAINT_MILLISECONDS, NearbyNode, NearbyScratch, PAINT_BATCH, PAINT_MILLISECONDS;
import common.worldgen.blueprint : Under;
import common.worldgen.generation : Worldgen;
import common.worldgen.horospheres : lookAt, underAt;
import common.worldgen.store : AheadPass, AheadStart;
import geometry.cube : Cell, Direction, boundaryOf;
import geometry.honeycomb : NODE_RADIUS;
import geometry.lorentz : Motion, Point, Vec4;
import geometry.ray : Ray;
import plugins.api.api : Material;

enum float NEARBY_PADDING = 0.05f;
enum float NEARBY_REBUILD_DISTANCE = 0.25f;
enum double REBUILD_NARROW_TRAVEL = 4 * NEARBY_REBUILD_DISTANCE;
enum double REBUILD_ABANDON_TRAVEL = FULL_RADIUS - CAMERA_REACH;
enum float REBUILD_GROWTH = 0.25f;
enum float REBASE_DISTANCE = NODE_RADIUS + 1.0f;
enum float REDERIVE_RADIUS = 6.0f;
enum double TELEPORT_TRAVEL = 1.0e3;
enum float RENDER_RADIUS = 8.0f;
enum float FOG_VISIBILITY_THRESHOLD = 1e-3f;
enum float FOG_LOAD_THRESHOLD = 1.0f / 8;
enum float FOG_FAINT_THRESHOLD = 1.0f / 256;
enum float LOAD_FALLOFF = 4;
enum float FULL_RADIUS = 4.5f;
enum float CAMERA_REACH = 2.0f;
enum double STEP_BUDGET_MILLISECONDS = 8.0;
enum double LEAST_STEP_BUDGET = 4.0;
enum double LOADING_STEP_BUDGET = 30.0;
enum double ARRIVED_MESH_BUDGET = 2 * LOADING_STEP_BUDGET;
enum double MOST_SETTLED_STEP_BUDGET = 8.0;
enum double IDLE_TARGET_MILLISECONDS = 3.0;
enum double BUDGET_GAIN = 0.25;
enum double BUDGET_LOSS = 1.0;
enum double NEARBY_SHARE = 0.8;
enum double NEARBY_LEAST_MILLISECONDS = 1.0;
enum double STREAMER_LEAST_MILLISECONDS = 1.0;
enum uint NEARBY_CHECKS = 512;
enum uint STREAMER_CHECKS = 256;
version (WebAssembly) {
    enum size_t STRUCTURE_CANDIDATES = 16;
    enum size_t LOADING_CANDIDATES = 16;
} else {
    enum size_t STRUCTURE_CANDIDATES = 256;
    enum size_t LOADING_CANDIDATES = 512;
}
enum double RECOVERY_BUDGET_MILLISECONDS = 8.0;
enum float FOG_COLOR_RATE = 1.5f;
enum Color SKY_SRGB = Color(0.55f, 0.7f, 0.94f);

struct Placement {
    ChunkId chunk;
    Cell coords;
}

enum NearbyStage : ubyte {
    initial,
    published,
    rebuilding,
}

enum Arrival : ubyte {
    loading,
    settled,
}

enum Adapting : ubyte {
    following,
    placed,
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
    Color fogColor = SKY_SRGB;
    float airDensity = 0;
    Maybe!float adaptedLight;
    Adapting adapting;
    ViewEffects view;
    uint trackedVersion;
    NearbyNode[] cachedNodes;
    Array!Unloaded unloaded;
    Array!uint candidates;
    double rebuildTravel = 0;
    double startTravel = 0;
    double stepBudget = STEP_BUDGET_MILLISECONDS;
    uint nearbyChecks;
    uint streamerChecks;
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

    static LocalWorld make(ubyte dimension, Worldgen worldgen, float tanhReach) {
        LocalWorld world;
        world.graph = Graph.make(dimension, worldgen);
        world.graph.bindView();
        world.streamer = Streamer.make();
        world.cameraPosition = Position.origin();
        world.renderRadius = RENDER_RADIUS;
        world.tanhReach = tanhReach;
        return world;
    }

    void release() {
        joinAhead();
        streamer.release();
        nearby[0].release();
        nearby[1].release();
        evictor.release();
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

    const(Look)* lookAtCamera() const {
        return graph.lookAt(cameraPosition);
    }

    Color wantedFogColor() const {
        const(Look)* look = lookAtCamera();
        const(Look)* world = &graph.structures.blueprint.look;
        if (look.tint == Tint.fog) {
            return look.fog;
        } else if (world.tint == Tint.fog) {
            return world.fog;
        } else {
            return SKY_SRGB;
        }
    }

    void settleFogColor() {
        fogColor = wantedFogColor();
        airDensity = densityOf(airRadius());
    }

    void approachFogColor(float seconds) {
        Color wanted = wantedFogColor();
        float kept = expf(-FOG_COLOR_RATE * seconds);
        fogColor.red = wanted.red + (fogColor.red - wanted.red) * kept;
        fogColor.green = wanted.green + (fogColor.green - wanted.green) * kept;
        fogColor.blue = wanted.blue + (fogColor.blue - wanted.blue) * kept;
        float density = densityOf(airRadius());
        airDensity = density + (airDensity - density) * kept;
    }

    float seenDensity() const {
        float share = view.fogShare.value;
        return airDensity / share + (1 / share - 1) / renderRadius;
    }

    float viewRadius() const {
        return lowerOf(renderRadius, airRadius());
    }

    float airRadius() const {
        const(Under)* under = graph.underAt(cameraPosition);
        Maybe!float fog = graph.structures.blueprint.fog;
        if (under !is null) {
            return under.fog;
        } else if (graph.lookAt(cameraPosition).reach.exists) {
            return graph.lookAt(cameraPosition).reach.value;
        } else if (fog.exists) {
            return fog.value;
        } else {
            return float.infinity;
        }
    }

    float loadRadius() const {
        return lowerOf(fogDistance(viewRadius(), FOG_FAINT_THRESHOLD), loadReach(renderRadius));
    }

    float deepRadius() const {
        const(Under)[] unders = graph.structures.blueprint.unders.slice();
        float widest = 0;
        foreach (ref under; unders) {
            widest = higherOf(widest, loadReach(lowerOf(renderRadius, under.fog)));
        }
        if (graph.underAt(cameraPosition) !is null) {
            return loadRadius();
        } else if (unders.length == 0) {
            return lowerOf(loadRadius(), FULL_RADIUS);
        } else {
            return lowerOf(loadRadius(), widest);
        }
    }

    void paceBy(double idleMilliseconds) {
        double spare = idleMilliseconds - IDLE_TARGET_MILLISECONDS;
        if (arrival == Arrival.settled) {
            stepBudget = clamped(stepBudget + gainOn(spare) * spare, LEAST_STEP_BUDGET, MOST_SETTLED_STEP_BUDGET);
        } else {
            stepBudget = LOADING_STEP_BUDGET;
        }
    }

    double meshMilliseconds(double settled) const {
        if (meshing == Arrival.loading && arrival == Arrival.settled) {
            return ARRIVED_MESH_BUDGET;
        } else if (meshing == Arrival.loading) {
            return LOADING_STEP_BUDGET;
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
        if (spare < 0 && arrival == Arrival.settled) {
            return BUDGET_LOSS;
        } else {
            return BUDGET_GAIN;
        }
    }

    void planAhead() {
        if (ahead == Ahead.idle) {
            candidates.clear();
            const(NearbyScratch)* next = &nearby[1 - published];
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
            while (now < meshFloor) {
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
        joinRider();
        joinMeshes();
    }

    void joinMeshes() {
        if (meshPass.exists) {
            double start = nowMilliseconds();
            Rider done = meshPass.value;
            meshPass = Maybe!Rider.init;
            streamer.executor().joinClaimed(done.job);
            done.settle(done.context, this);
            aheadMilliseconds += nowMilliseconds() - start;
        }
    }

    void joinRider() {
        if (rider.exists) {
            double start = nowMilliseconds();
            Rider done = rider.value;
            rider = Maybe!Rider.init;
            streamer.executor().joinClaimed(done.job);
            done.settle(done.context, this);
            aheadMilliseconds += nowMilliseconds() - start;
        }
    }

    void update(Pacing chosen) {
        pacing = chosen;
        times = StepTimes.init;
        joinAhead();
        double start = nowMilliseconds();
        times.join = aheadMilliseconds;
        double end = start + stepBudget - phases.evict.lastMs - aheadMilliseconds;
        if (ahead == Ahead.idle) {
            paintAhead();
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
        streamer.drive(graph, nearby[published], cameraPosition, cameraInNearbyFrame(), loadRadius(), deepRadius(), shellReach, nearbyVersion, pacing, phaseDeadline(pacing, end, STREAMER_LEAST_MILLISECONDS, &streamerChecks, STREAMER_CHECKS));
        double streamed = nowMilliseconds();
        double streamedCpu = threadCpuMilliseconds();
        evict();
        settleArrival();
        double ended = nowMilliseconds();
        phases.paint.add(painted - start + aheadMilliseconds);
        phases.nearby.add(found - painted);
        phases.streamer.add(streamed - found);
        phases.evict.add(ended - streamed);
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

    void paintAhead() {
        if (graph.structures.grower.paintAhead !is null) {
            candidates.clear();
            streamer.collectUnstructured(graph, cachedNodes, candidates, paintCandidates());
            graph.paintAhead(candidates.slice(), streamer.executor(), paintAllowance());
        }
    }

    void evict() {
        size_t first = unloaded.length;
        NearbyScratch* next = &nearby[1 - published];
        const(NearbyScratch)* building = null;
        if (next.isBuilding()) {
            building = next;
        }
        evictor.sweep(graph, nearby[published], building, cameraInNearbyFrame() * Point!float.origin(), unloaded, nowMilliseconds());
        streamer.forget(unloaded.slice()[first .. $]);
    }

    void keepCameraCollected() {
        uint cameraSlot = graph.slotOf(cameraPosition.node).value;
        nearby[published].collectAround(graph, cameraSlot, cameraInNearbyFrame() * Point!float.origin(), CAMERA_REACH);
        NearbyScratch* next = &nearby[1 - published];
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
        NearbyScratch* next = &nearby[1 - published];
        if (!next.isBuilding() || next.isKeeping() || !next.indexOf(graph.slotOf(cameraPosition.node).value).exists) {
            next.begin(graph, cameraPosition, rebuildDistance(), FULL_RADIUS);
            pendingPoint = cameraPosition.local * Point!float.origin();
            pendingCut = radiusCut;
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
        NearbyScratch* next = &nearby[1 - published];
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
            } else if (nearbyStage == NearbyStage.published && (publishedPoint.coshDistance(camera) > coshf(NEARBY_REBUILD_DISTANCE) || publishedCut > 0 || radiusCut > 0)) {
                double starting = nowMilliseconds();
                startNext(camera);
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
        NearbyScratch* next = &nearby[1 - published];
        cutRadius(streamer.travel - rebuildTravel);
        next.begin(graph, cameraPosition, rebuildDistance(), FULL_RADIUS);
        pendingPoint = cameraPosition.local * Point!float.origin();
        pendingCut = radiusCut;
        rebuildTravel = streamer.travel;
        startTravel = streamer.travel;
        next.advance(graph, deadline, streamer.executor(), paintAllowance(), paintBatch());
        nearbyStats.abandons += 1;
        publish(pendingPoint);
    }

    float rebuildDistance() const {
        return loadRadius() - radiusCut + NEARBY_PADDING;
    }

    void cutRadius(double traveled) {
        if (traveled > NEARBY_REBUILD_DISTANCE) {
            radiusCut += 0.5f * logf(cast(float)(traveled / NEARBY_REBUILD_DISTANCE));
        } else if (traveled < NEARBY_REBUILD_DISTANCE / 2) {
            radiusCut -= REBUILD_GROWTH;
        }
        radiusCut = higherOf(lowerOf(radiusCut, loadRadius() - FULL_RADIUS), 0.0f);
    }

    void startNext(Point!float camera) {
        NearbyScratch* current = &nearby[published];
        NearbyScratch* next = &nearby[1 - published];
        current.rederive(graph, graph.slotOf(cameraPosition.node).value, camera, FULL_RADIUS + NODE_RADIUS, streamer.executor());
        next.beginFrom(*current, graph, camera, rebuildDistance(), FULL_RADIUS);
        pendingPoint = camera;
        pendingCut = radiusCut;
        rebuildTravel = streamer.travel;
        startTravel = streamer.travel;
        nearbyStage = NearbyStage.rebuilding;
        nearbyStats.grown += 1;
    }

    void publishOrRestart() {
        NearbyScratch* next = &nearby[1 - published];
        if (next.indexOf(graph.slotOf(cameraPosition.node).value).exists) {
            cutRadius(streamer.travel - rebuildTravel);
            nearbyStats.pendingTravel += streamer.travel - startTravel;
            publish(pendingPoint);
        } else {
            next.begin(graph, cameraPosition, rebuildDistance(), FULL_RADIUS);
            pendingPoint = cameraPosition.local * Point!float.origin();
            pendingCut = radiusCut;
            startTravel = streamer.travel;
        }
    }

    void publish(Point!float point) {
        published = 1 - published;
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
        NearbyScratch* next = &nearby[1 - published];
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
        return nearbyStage != NearbyStage.initial && !nearby[published].isBuilding() && radiusCut == 0 && publishedCut == 0 && streamer.isIdle() && streamer.waiting.length == 0 && streamer.scanCursor >= cachedNodes.length;
    }

    Maybe!GraphCastHit castCenterRay() const {
        return castViewRay(tanhReach);
    }

    Maybe!GraphCastHit castViewRay(float tanhDistance) const {
        return castRayFrom(cameraPosition, tanhDistance);
    }

    Maybe!GraphCastHit castRayFrom(Position eye, float tanhDistance) const {
        Ray ray = Ray(Point!float.origin(), Vec4!float([CAMERA_FORWARD.x, CAMERA_FORWARD.y, CAMERA_FORWARD.z, 0]).toNormal());
        return graph.rayCast(eye, ray, tanhDistance, view.visible);
    }

    bool isEmptyAt(Placement placement) const {
        const(Chunk)* chunk = graph.chunks.at(ChunkSlot(graph.slotOf(placement.chunk.node).value, placement.chunk.corner));
        return chunk.state == ChunkState.populated && chunk.voxels.at(cellIndex(graph.layout.dimension, placement.coords.x, placement.coords.y, placement.coords.z)) == Material.none;
    }

    bool isClearAhead(float distance) const {
        return !castViewRay(tanhf(distance)).exists;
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
        Maybe!GraphCastHit first = castCenterRay();
        if (!first.exists || !lensMaterials.has(materialAtHit(first.value))) {
            return Maybe!Material.init;
        } else {
            Material lens = materialAtHit(first.value);
            MaterialSet through = view.visible.joined(perception.lenses.ptr[lens.id].reveals).without(MaterialSet.init.including(lens));
            Ray ray = Ray(Point!float.origin(), Vec4!float([CAMERA_FORWARD.x, CAMERA_FORWARD.y, CAMERA_FORWARD.z, 0]).toNormal());
            Maybe!GraphCastHit behind = graph.rayCast(cameraPosition, ray, tanhReach, through);
            if (behind.exists && perception.lenses.ptr[lens.id].reveals.has(materialAtHit(behind.value))) {
                return Maybe!Material.of(materialAtHit(behind.value));
            } else {
                return Maybe!Material.init;
            }
        }
    }

    bool breakBlock() {
        Maybe!GraphCastHit hit = castCenterRay();
        if (hit.exists) {
            return setVoxel(hit.value.chunk, hit.value.voxelCoords, Material.none);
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

    bool setVoxel(ChunkId chunkId, Cell coords, Material material) {
        ubyte dimension = graph.layout.dimension;
        ChunkSlot slot = ChunkSlot(graph.slotOf(chunkId.node).value, chunkId.corner);
        if (graph.chunks.at(slot).state != ChunkState.populated) {
            return false;
        } else {
            Chunk* chunk = graph.chunks.existing(slot);
            graph.edits.record(chunkId, cast(uint) cellIndex(dimension, coords.x, coords.y, coords.z), material);
            lenses.refresh(graph.edits);
            if (chunk.hasDeferredMaterials) {
                graph.resolveMaterials(slot);
            }
            chunk.markEdited();
            layVoxel(slot, coords, material);
            return true;
        }
    }

    void layVoxel(ChunkSlot slot, Cell coords, Material material) {
        ubyte dimension = graph.layout.dimension;
        Chunk* chunk = graph.chunks.existing(slot);
        Material[] cells = chunk.denseVoxels(dimension);
        Material before = cells[cellIndex(dimension, coords.x, coords.y, coords.z)];
        cells[cellIndex(dimension, coords.x, coords.y, coords.z)] = material;
        graph.markChanged(slot);
        Array!ChunkSlot holders;
        if (graph.meshReach == MeshReach.surroundings || (graph.lamps == Glow.shown && isLampLightChanged(before, material) && (chunk.isGlowing || graph.hasGlowAround(slot)))) {
            graph.touchChunksSurrounding(slot, holders);
        } else {
            graph.touchChunksReading(slot, coords.as!int(), holders);
        }
        if (isLightChanged(before, material)) {
            graph.touchChunksTracing(slot, holders);
        }
        foreach (holder; holders.slice()) {
            graph.markChanged(holder);
            graph.resolveIfExposed(holder);
        }
        holders.release();
    }
}

bool isLampLightChanged(Material before, Material after) {
    return glowing.has(before) || glowing.has(after) || isSeeThrough(before) != isSeeThrough(after) || isOccluding(before) != isOccluding(after);
}

bool isLightChanged(Material before, Material after) {
    return isOccluding(before) || isOccluding(after) || glowing.has(before) || glowing.has(after);
}

float loadScale(float viewRadius) {
    return viewRadius / powf(logf(1.0f / FOG_VISIBILITY_THRESHOLD), 1.0f / LOAD_FALLOFF);
}

float fogDistance(float viewRadius, float left) {
    return loadScale(viewRadius) * powf(logf(1.0f / left), 1.0f / LOAD_FALLOFF);
}

float loadReach(float viewRadius) {
    return fogDistance(viewRadius, FOG_LOAD_THRESHOLD);
}

float densityOf(float reach) {
    return 1.0f / reach;
}

float fogVisibility(float distance, float density) {
    return powf(FOG_VISIBILITY_THRESHOLD, distance * density);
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
