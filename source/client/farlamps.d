module client.farlamps;

import core.stdc.math : acosf, asinf, asinhf, coshf, sinh, sinhf, sqrtf;
import core.stdc.stdlib : calloc, free;
import base.array : Array;
import base.clock : Deadline, nowMilliseconds;
import base.hashmap : HashMap, Present;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, higherOf, lowerOf;
import base.parallel : ParallelJob;
import base.units : Speed;
import client.farfield : FarColor, SurfaceColors;
import client.structures : cellLengthOf, lampCallsOf, tileCallsOf;
import client.texels : CHANNEL_MOST;
import client.tiles : TaskEnd, TileHost, TileMode, tileApi;
import client.world : LocalWorld, Rider;
import common.graph : Graph, NodeId;
import common.material : glowing, has, materialCount;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.traversal : NearbyScratch;
import common.view : Foresight, GraphView, sproutUnsprouted;
import common.worldgen.horospheres : ChunkPoint, chunkPointOf, underAt;
import common.worldgen.store : TileKey;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT, Face, NODE_RADIUS, mirror;
import geometry.lorentz : Mat4, Motion, Point;
import plugins.api.api : Material;

enum size_t MOST_BATCH_VIEW_NODES = 8192;
enum size_t MOST_CONE_VIEW_NODES = MOST_BATCH_VIEW_NODES / 2;
enum size_t MOST_FAR_LAMPS = 1 << 19;
enum size_t MOST_FAR_NODES = 1 << 17;
enum uint CUBE_FACES = 6;
enum uint CONE_SIDE = 6;
enum uint CONE_COUNT = CUBE_FACES * CONE_SIDE * CONE_SIDE;
enum double FAR_LAMP_MILLISECONDS = 2;
enum float SWEEP_TRAVEL = 0.1f;
enum float DROPPED_SHARE = 0.25f;
enum float REFILL_SHARE = 0.25f;
enum float REBASE_DISTANCE = NODE_RADIUS;
enum float WINDOW_SECONDS = 2;
enum float LAMP_SPAN = 1;
enum double LAMP_DEPTH = 0.85;
enum double SRGB_LINEAR_SLOPE = 12.92;
enum double HALF_STEP = 0.5;
enum double CUBE_MEAN_SHADOW = 1.5;
enum uint REACH_HALVINGS = 40;
enum float LEAST_PIXELS = 2;
enum size_t LAMP_KEY_MIX = 0x9E3779B1;

struct FarLampPush {
    Mat4!float model;
    float reach;
    float window;
    float side;
    float leastAngle;
}

enum Blocks : ubyte {
    none,
    coming,
    shown,
}

Blocks isInBlocks(Meshes)(ref const Graph graph, ref const Meshes meshes, NodeId id, Corner corner) {
    MaybeIndex!uint slot = graph.slotOf(id);
    if (meshes.isDrawn(graph, id, corner)) {
        uint chunkIndex = meshes.renderBlocks.ptr[graph.chunks.blockOf(slot.value).value].value * CORNER_COUNT + corner;
        if (meshes.drawableRecords.ptr[meshes.chunks.at(chunkIndex).drawable].faceCount > 0) {
            return Blocks.shown;
        } else {
            return Blocks.coming;
        }
    } else if (slot.exists && graph.chunks.has(slot.value) && graph.chunks.at(ChunkSlot(slot.value, corner)).state == ChunkState.populated) {
        return Blocks.coming;
    } else {
        return Blocks.none;
    }
}

struct FarLamp {
    Point!float point;
    FarColor color;
    float shown = 1;
}

struct HiddenLamp {
    uint lamp;
    uint node;
}

static assert(FarLamp.sizeof == 8 * float.sizeof);
static assert(FarLampPush.sizeof == 20 * float.sizeof);

struct FarNode {
    NodeId id;
    Point!float center;
    uint lampStart;
    uint lampCount;
}

struct Visit {
    uint slot;
    Motion!float toCamera;
}

struct LampKey {
    NodeId node;
    float x;
    float y;
    float z;

    size_t toHash() const {
        return ((node.toHash() * LAMP_KEY_MIX + *cast(const(uint)*) &x) * LAMP_KEY_MIX + *cast(const(uint)*) &y) * LAMP_KEY_MIX + *cast(const(uint)*) &z;
    }
}

struct CellKey {
    ChunkId chunk;
    uint cell;

    size_t toHash() const {
        return chunk.toHash() * LAMP_KEY_MIX + cell;
    }
}

struct LampAgreement {
    uint checked;
    uint glowing;
}

Maybe!CellKey cellKeyOf(ref const Graph graph, NodeId node, Point!float at) {
    ChunkPoint inChunk = chunkPointOf(at);
    uint[3] cells;
    uint axis = 0;
    bool inside = true;
    while (inside && axis < 3) {
        float grid = graph.layout.cubeToGrid(inChunk.coords[axis]);
        inside = grid >= 0 && grid < graph.layout.dimension;
        if (inside) {
            cells[axis] = cast(uint) grid;
        }
        axis += 1;
    }
    if (inside) {
        return Maybe!CellKey.of(CellKey(ChunkId(node, inChunk.corner), cast(uint) cellIndex(graph.layout.dimension, cells[0], cells[1], cells[2])));
    } else {
        return Maybe!CellKey.init;
    }
}

LampAgreement agreementWithin(ref const FarLamps far, ref LocalWorld world, float within) {
    LampAgreement made;
    Motion!float cameraToNearby = world.nearby[world.published].nodes.ptr[world.cameraNearbyIndex().value].transform;
    Point!float camera = world.cameraInNearbyFrame() * Point!float.origin();
    foreach (lamp; far.lamps.slice()) {
        Point!float placed = far.toNearby * lamp.point;
        if (placed.distance(camera) < within) {
            Position at = world.graph.view.ensureNormalized(Position(world.cameraPosition.node, Motion!float.shiftTo(cameraToNearby.inverse() * placed)));
            Maybe!CellKey key = cellKeyOf(world.graph, at.node, at.local * Point!float.origin());
            if (key.exists) {
                const(Chunk)* chunk = world.graph.chunks.at(ChunkSlot(world.graph.slotOf(at.node).value, key.value.chunk.corner));
                if (chunk.state == ChunkState.populated) {
                    made.checked += 1;
                    if (glowing.has(chunk.voxels.at(key.value.cell))) {
                        made.glowing += 1;
                    }
                }
            }
        }
    }
    return made;
}

TileHost* lampHost(ref const Graph graph) {
    TileHost* host = cast(TileHost*) calloc(1, TileHost.sizeof);
    *host = TileHost.init;
    host.api = tileApi(host);
    host.calls = tileCallsOf(graph);
    host.running = lampCallsOf(graph);
    host.mode = TileMode.emitting;
    return host;
}

void releaseHost(TileHost* host) {
    host.release();
    free(host);
}

size_t emitNodes(ref Graph graph, GraphView* view, TileHost* host, const(uint)[] slots, ref HashMap!(TileKey, Present) done, Deadline deadline, ref TaskEnd end) {
    end = TaskEnd.painted;
    size_t index = 0;
    while (index < slots.length && end == TaskEnd.painted && view.nodes.length < MOST_BATCH_VIEW_NODES && !deadline.hasPassed(nowMilliseconds())) {
        end = host.emitAt(graph, view, slots[index], done);
        if (end == TaskEnd.painted) {
            index += 1;
        }
    }
    return index;
}

double lampSeen(double apart, double gain, double radiance, double area, double pixelAngle) {
    double covered = lowerOf(1.0, area / (sinh(apart) * sinh(apart) * pixelAngle * pixelAngle));
    return gain * radiance * covered;
}

float farLampReach(double gain, double radiance, double cell, double pixelAngle, double inner) {
    double area = CUBE_MEAN_SHADOW * cell * cell;
    double least = HALF_STEP / CHANNEL_MOST / SRGB_LINEAR_SLOPE;
    double most = inner + LAMP_DEPTH;
    double low = inner;
    double high = inner;
    while (high < most && lampSeen(high, gain, radiance, area, pixelAngle) > least) {
        low = high;
        high = lowerOf(high + 1, most);
    }
    foreach (_; 0 .. REACH_HALVINGS) {
        double middle = (low + high) / 2;
        if (lampSeen(middle, gain, radiance, area, pixelAngle) > least) {
            low = middle;
        } else {
            high = middle;
        }
    }
    return cast(float) high;
}

struct ConeWork {
    TileHost* host;
    HashMap!(TileKey, Present) done;
    HashMap!(NodeId, Present) seen;
    HashMap!(LampKey, Present) cells;
    Array!Visit visits;
    Array!uint slots;
    Array!uint emitting;
    Array!FarNode nodes;
    Array!FarLamp lamps;
    Array!Corner corners;
    uint quietCones;
    uint busyCones;
    uint cutCones;

    static ConeWork make(ref const Graph graph) {
        ConeWork made;
        made.host = lampHost(graph);
        return made;
    }

    void release() {
        releaseHost(host);
        done.release();
        seen.release();
        cells.release();
        visits.release();
        slots.release();
        emitting.release();
        nodes.release();
        lamps.release();
        corners.release();
    }
}

struct FarPass {
    Graph* graph;
    ConeWork* works;
    const(HashMap!(NodeId, uint))* held;
    const(SurfaceColors)* surfaces;
    const(float[3][CONE_COUNT])* centers;
    const(float[CONE_COUNT])* radii;
    Motion!float toCentered;
    Motion!float toFrame;
    uint cameraSlot;
    float reach;
    Deadline deadline;
    uint firstCone;

    Point!float centeredOf(Motion!float toCamera) const {
        return toCentered * (toCamera * Point!float.origin());
    }

    bool isInCone(uint cone, Point!float centered) const {
        float sinhApart = sqrtf(centered.v.c[0] * centered.v.c[0] + centered.v.c[1] * centered.v.c[1] + centered.v.c[2] * centered.v.c[2]);
        if (!(asinhf(sinhApart) - NODE_RADIUS < reach)) {
            return false;
        } else if (sinhApart <= sinhf(NODE_RADIUS)) {
            return true;
        } else {
            float spread = asinf(sinhf(NODE_RADIUS) / sinhApart);
            float cosine = 0;
            foreach (axis; 0 .. 3) {
                cosine += centered.v.c[axis] * (*centers)[cone][axis] / sinhApart;
            }
            return acosf(clamped(cosine, -1.0f, 1.0f)) < (*radii)[cone] + spread;
        }
    }
}

void settleRide(void* context, ref LocalWorld world) {
    (cast(FarLamps*) context).settleRidden(world);
}

void coneJob(void* context, size_t index, uint worker) {
    FarPass* pass = cast(FarPass*) context;
    visitCone(*pass, pass.works[worker], &pass.graph.threadViews[worker], cast(uint)((pass.firstCone + index) % CONE_COUNT));
}

void visitCone(ref FarPass pass, ref ConeWork work, GraphView* view, uint cone) {
    work.seen.clear();
    work.visits.clear();
    work.slots.clear();
    work.emitting.clear();
    work.done.clear();
    work.cells.clear();
    work.host.lamps.clear();
    work.visits.append(Visit(pass.cameraSlot, Motion!float.identity()));
    work.seen.insert(view.idAt(pass.cameraSlot), Present.init);
    size_t head = 0;
    while (head < work.visits.length && view.nodes.length < MOST_CONE_VIEW_NODES) {
        Visit at = work.visits.ptr[head];
        if (pass.held.find(view.idAt(at.slot)) is null) {
            work.slots.append(at.slot);
            work.emitting.append(cast(uint) head);
        }
        head += 1;
        foreach (face; 0 .. FACE_COUNT) {
            Motion!float toCamera = at.toCamera * mirror(cast(Face) face);
            if (pass.isInCone(cone, pass.centeredOf(toCamera))) {
                uint next = view.ensureNeighborSlot(at.slot, cast(Face) face);
                NodeId id = view.idAt(next);
                if (work.seen.find(id) is null) {
                    work.seen.insert(id, Present.init);
                    work.visits.append(Visit(next, toCamera));
                }
            }
        }
    }
    if (head < work.visits.length) {
        work.cutCones += 1;
    }
    if (work.slots.length == 0) {
        work.quietCones += 1;
    } else {
        work.busyCones += 1;
    }
    TaskEnd end = TaskEnd.painted;
    size_t emitted = emitNodes(*pass.graph, view, work.host, work.slots.slice(), work.done, pass.deadline, end);
    foreach (index; 0 .. emitted) {
        NodeId id = view.idAt(work.slots.ptr[index]);
        Motion!float toFrame = pass.toFrame * work.visits.ptr[work.emitting.ptr[index]].toCamera;
        FarNode node = FarNode(id, toFrame * Point!float.origin(), cast(uint) work.lamps.length, 0);
        foreach (lamp; work.host.lamps.slice()) {
            LampKey key = LampKey(lamp.node, lamp.at.v.c[0], lamp.at.v.c[1], lamp.at.v.c[2]);
            if (lamp.node == id && work.cells.find(key) is null) {
                work.cells.insert(key, Present.init);
                work.lamps.append(FarLamp(toFrame * lamp.at, pass.surfaces.colors.ptr[lamp.material.id]));
                work.corners.append(chunkPointOf(lamp.at).corner);
                node.lampCount += 1;
            }
        }
        work.nodes.append(node);
    }
    if (end == TaskEnd.failed) {
        NodeId id = view.idAt(work.slots.ptr[emitted]);
        Motion!float toFrame = pass.toFrame * work.visits.ptr[work.emitting.ptr[emitted]].toCamera;
        work.nodes.append(FarNode(id, toFrame * Point!float.origin(), cast(uint) work.lamps.length, 0));
    }
    view.forget();
}

struct FarLamps {
    SurfaceColors surfaces;
    Array!FarNode nodes;
    Array!FarLamp lamps;
    Array!Corner corners;
    Array!HiddenLamp hidden;
    Array!ChunkId awaiting;
    HashMap!(NodeId, uint) held;
    Array!ConeWork works;
    float[3][CONE_COUNT] centers;
    float[CONE_COUNT] radii;
    Maybe!NodeId frame;
    Maybe!uint epoch;
    Motion!float toNearby = Motion!float.identity();
    Point!float swept = Point!float.origin();
    Point!float filledAt = Point!float.origin();
    Point!float passCamera = Point!float.origin();
    FarPass pass;
    ParallelJob job;
    uint participants;
    uint shownVersion;
    size_t changedFrom;
    size_t settledNodes;
    float radiance = 0;
    float inner = 0;
    float reach = 0;
    float litReach = 0;
    float window = 0;
    float side = 0;
    uint cursor;
    uint quiet;
    uint cut;

    static FarLamps make() {
        FarLamps made;
        foreach (cone; 0 .. CONE_COUNT) {
            uint face = cone / (CONE_SIDE * CONE_SIDE);
            float across = -1 + (2 * (cone / CONE_SIDE % CONE_SIDE) + 1.0f) / CONE_SIDE;
            float along = -1 + (2 * (cone % CONE_SIDE) + 1.0f) / CONE_SIDE;
            made.centers[cone] = coneDirection(face, across, along);
            float widest = 0;
            foreach (corner; 0 .. 4) {
                float[3] at = coneDirection(face, across + (2.0f * (corner & 1) - 1) / CONE_SIDE, along + (2.0f * (corner >> 1) - 1) / CONE_SIDE);
                float cosine = 0;
                foreach (axis; 0 .. 3) {
                    cosine += at[axis] * made.centers[cone][axis];
                }
                widest = higherOf(widest, acosf(clamped(cosine, -1.0f, 1.0f)));
            }
            made.radii[cone] = widest;
        }
        made.settleColors();
        return made;
    }

    void advance(ref LocalWorld world, float halfTangent, uint pixelsTall, Speed walkSpeed) {
        world.joinRider();
        if (!epoch.exists || epoch.value != world.epoch) {
            forget();
            epoch = Maybe!uint.of(world.epoch);
        }
        MaybeIndex!uint cameraIndex = world.cameraNearbyIndex();
        if (world.graph.underAt(world.cameraPosition) is null || !cameraIndex.exists) {
            forget();
        } else {
            inner = world.loadRadius();
            float cell = cast(float) cellLengthOf(world.graph.layout);
            side = sqrtf(CUBE_MEAN_SHADOW) * cell;
            window = WINDOW_SECONDS * walkSpeed.value;
            reach = farLampReach(world.view.mostGain, radiance, cell, 2 * halfTangent / pixelsTall, inner);
            if (reach > inner) {
                Motion!float cameraToNearby = world.nearby[world.published].nodes.ptr[cameraIndex.value].transform;
                follow(world, cameraToNearby);
                Point!float camera = toNearby.inverse() * (world.cameraInNearbyFrame() * Point!float.origin());
                if (camera.coshDistance(swept) > coshf(SWEEP_TRAVEL)) {
                    if (DROPPED_SHARE * nodes.length < passedNodes(camera)) {
                        sweep(camera);
                    }
                    swept = camera;
                    float walked = walkReach();
                    litReach = 0;
                    foreach (node; nodes.slice()) {
                        if (node.lampCount > 0) {
                            litReach = higherOf(litReach, camera.distance(node.center) + NODE_RADIUS);
                        }
                    }
                    if (walkReach() > walked) {
                        quiet = 0;
                    }
                }
                if (quiet >= CONE_COUNT && camera.coshDistance(filledAt) > coshf(REFILL_SHARE * window)) {
                    quiet = 0;
                }
            } else {
                forget();
            }
        }
    }

    float walkReach() const {
        return lowerOf(reach, higherOf(inner, litReach) + LAMP_SPAN);
    }

    size_t passedNodes(Point!float camera) const {
        size_t passed = 0;
        foreach (node; nodes.slice()) {
            if (!(camera.distance(node.center) - NODE_RADIUS < reach)) {
                passed += 1;
            }
        }
        return passed;
    }

    bool isDue() const {
        return frame.exists && quiet < CONE_COUNT && nodes.length < MOST_FAR_NODES && lamps.length < MOST_FAR_LAMPS;
    }

    void rideAhead(ref LocalWorld world) {
        if (isDue() && world.isRidable()) {
            Motion!float cameraToNearby = world.nearby[world.published].nodes.ptr[world.cameraNearbyIndex().value].transform;
            participants = world.streamer.workerCount + 1;
            while (works.length < participants) {
                works.append(ConeWork.make(world.graph));
            }
            world.graph.threadViews.begin(world.graph, participants, Foresight.provisional);
            Motion!float toFrame = toNearby.inverse() * cameraToNearby;
            Point!float camera = toFrame * (world.cameraPosition.local * Point!float.origin());
            passCamera = camera;
            Deadline deadline = Deadline.at(nowMilliseconds() + FAR_LAMP_MILLISECONDS);
            pass = FarPass(&world.graph, works.ptr, &held, &surfaces, &centers, &radii, Motion!float.shiftTo(camera).inverse() * toFrame, toFrame, world.graph.slotOf(world.cameraPosition.node).value, walkReach(), deadline, cursor);
            job = ParallelJob(&coneJob, &pass, deadline, higherOf(participants - 1, 1u));
            world.ride(Rider(&job, &settleRide, &this));
        }
    }

    void settleRidden(ref LocalWorld world) {
        cursor = cast(uint)((cursor + job.count) % CONE_COUNT);
        foreach (index; 0 .. participants) {
            world.graph.sproutUnsprouted(world.graph.threadViews[index]);
        }
        merge();
        if (quiet >= CONE_COUNT) {
            filledAt = passCamera;
        }
    }

    void settleColors() {
        surfaces = SurfaceColors.make();
        foreach (id; 1 .. materialCount()) {
            if (glowing.has(Material(cast(ubyte) id))) {
                FarColor color = surfaces.colors.ptr[id];
                radiance = higherOf(radiance, higherOf(color.red, higherOf(color.green, color.blue)));
            }
        }
    }

    void follow(ref LocalWorld world, Motion!float cameraToNearby) {
        const(NearbyScratch)* near = &world.nearby[world.published];
        MaybeIndex!uint frameIndex;
        if (frame.exists && world.graph.slotOf(frame.value).exists) {
            frameIndex = near.indexOf(world.graph.slotOf(frame.value).value);
        }
        if (!frameIndex.exists) {
            forget();
            frame = Maybe!NodeId.of(world.cameraPosition.node);
            toNearby = cameraToNearby;
            swept = cameraToNearby.inverse() * (world.cameraInNearbyFrame() * Point!float.origin());
        } else {
            toNearby = near.nodes.ptr[frameIndex.value].transform;
            Point!float camera = toNearby.inverse() * (world.cameraInNearbyFrame() * Point!float.origin());
            if (camera.coshDistance(Point!float.origin()) > coshf(REBASE_DISTANCE)) {
                Motion!float moved = (cameraToNearby.inverse() * toNearby).orthonormalized();
                foreach (ref node; nodes.slice()) {
                    node.center = moved * node.center;
                }
                foreach (ref lamp; lamps.slice()) {
                    lamp.point = moved * lamp.point;
                }
                swept = moved * swept;
                filledAt = moved * filledAt;
                frame = Maybe!NodeId.of(world.cameraPosition.node);
                toNearby = cameraToNearby;
                changedFrom = 0;
            }
        }
    }

    void sweep(Point!float camera) {
        size_t keptNodes = 0;
        size_t keptLamps = 0;
        size_t keptSettled = 0;
        hidden.clear();
        foreach (index; 0 .. nodes.length) {
            FarNode node = nodes.ptr[index];
            if (camera.distance(node.center) - NODE_RADIUS < reach) {
                foreach (lamp; 0 .. node.lampCount) {
                    lamps.ptr[keptLamps + lamp] = lamps.ptr[node.lampStart + lamp];
                    corners.ptr[keptLamps + lamp] = corners.ptr[node.lampStart + lamp];
                    if (lamps.ptr[keptLamps + lamp].shown == 0) {
                        hidden.append(HiddenLamp(cast(uint)(keptLamps + lamp), cast(uint) keptNodes));
                    }
                }
                node.lampStart = cast(uint) keptLamps;
                nodes.ptr[keptNodes] = node;
                keptNodes += 1;
                keptLamps += node.lampCount;
                if (index < settledNodes) {
                    keptSettled += 1;
                }
            }
        }
        nodes.length = keptNodes;
        lamps.length = keptLamps;
        corners.length = keptLamps;
        settledNodes = keptSettled;
        held.clear();
        foreach (index, node; nodes.slice()) {
            held.insert(node.id, cast(uint) index);
        }
        changedFrom = 0;
    }

    void hideIfDrawn(NodeId id, Corner corner, scope Blocks delegate(NodeId, Corner) isDrawn) {
        const(uint)* node = held.find(id);
        if (node !is null && *node < settledNodes) {
            handOver(*node, corner, isDrawn(id, corner));
        }
    }

    void handOver(uint node, Corner corner, Blocks blocks) {
        FarNode at = nodes.ptr[node];
        uint waiting = 0;
        foreach (lamp; at.lampStart .. at.lampStart + at.lampCount) {
            if (corners.ptr[lamp] == corner && lamps.ptr[lamp].shown != 0) {
                final switch (blocks) {
                    case Blocks.none:
                        break;
                    case Blocks.coming:
                        waiting += 1;
                        break;
                    case Blocks.shown:
                        hide(lamp, node);
                        break;
                }
            }
        }
        if (waiting > 0) {
            await(ChunkId(at.id, corner));
        }
    }

    bool hasLampAt(FarNode at, Corner corner) const {
        uint lamp = at.lampStart;
        while (lamp < at.lampStart + at.lampCount && corners.ptr[lamp] != corner) {
            lamp += 1;
        }
        return lamp < at.lampStart + at.lampCount;
    }

    void await(ChunkId chunk) {
        size_t index = 0;
        while (index < awaiting.length && awaiting.ptr[index] != chunk) {
            index += 1;
        }
        if (index == awaiting.length) {
            awaiting.append(chunk);
        }
    }

    void showUndrawn(uint listVersion, scope Blocks delegate(NodeId, Corner) isDrawn) {
        shownVersion = listVersion;
        size_t kept = 0;
        foreach (entry; hidden.slice()) {
            NodeId id = nodes.ptr[entry.node].id;
            Blocks blocks = isDrawn(id, corners.ptr[entry.lamp]);
            if (blocks == Blocks.shown) {
                hidden.ptr[kept] = entry;
                kept += 1;
            } else {
                lamps.ptr[entry.lamp].shown = 1;
                changedFrom = lowerOf(changedFrom, cast(size_t) entry.lamp);
                if (blocks == Blocks.coming) {
                    await(ChunkId(id, corners.ptr[entry.lamp]));
                }
            }
        }
        hidden.length = kept;
    }

    void settleShown(scope Blocks delegate(NodeId, Corner) isDrawn) {
        foreach (index; settledNodes .. nodes.length) {
            FarNode at = nodes.ptr[index];
            foreach (corner; 0 .. CORNER_COUNT) {
                if (hasLampAt(at, cast(Corner) corner)) {
                    handOver(cast(uint) index, cast(Corner) corner, isDrawn(at.id, cast(Corner) corner));
                }
            }
        }
        settledNodes = nodes.length;
        size_t kept = 0;
        foreach (chunk; awaiting.slice()) {
            const(uint)* node = held.find(chunk.node);
            if (node !is null) {
                Blocks blocks = isDrawn(chunk.node, chunk.corner);
                if (blocks == Blocks.shown) {
                    handOver(*node, chunk.corner, blocks);
                } else if (blocks == Blocks.coming) {
                    awaiting.ptr[kept] = chunk;
                    kept += 1;
                }
            }
        }
        awaiting.length = kept;
    }

    void hide(uint lamp, uint node) {
        lamps.ptr[lamp].shown = 0;
        hidden.append(HiddenLamp(lamp, node));
        changedFrom = lowerOf(changedFrom, cast(size_t) lamp);
    }

    void merge() {
        size_t before = lamps.length;
        float walked = walkReach();
        foreach (ref work; works.slice()[0 .. participants]) {
            foreach (node; work.nodes.slice()) {
                if (held.find(node.id) is null && nodes.length < MOST_FAR_NODES && lamps.length + node.lampCount <= MOST_FAR_LAMPS) {
                    held.insert(node.id, cast(uint) nodes.length);
                    if (node.lampCount > 0) {
                        litReach = higherOf(litReach, passCamera.distance(node.center) + NODE_RADIUS);
                    }
                    FarNode kept = node;
                    kept.lampStart = cast(uint) lamps.length;
                    lamps.appendAll(work.lamps.slice()[node.lampStart .. node.lampStart + node.lampCount]);
                    corners.appendAll(work.corners.slice()[node.lampStart .. node.lampStart + node.lampCount]);
                    nodes.append(kept);
                }
            }
            work.nodes.clear();
            work.lamps.clear();
            work.corners.clear();
            if (work.busyCones > 0) {
                quiet = 0;
            } else {
                quiet += work.quietCones;
            }
            cut += work.cutCones;
            work.quietCones = 0;
            work.busyCones = 0;
            work.cutCones = 0;
        }
        if (walkReach() > walked) {
            quiet = 0;
        }
        changedFrom = lowerOf(changedFrom, before);
    }

    FarLampPush pushFor(float halfTangent, uint sceneTall) const {
        return FarLampPush(toNearby.m, reach, window, side, LEAST_PIXELS * 2 * halfTangent / sceneTall);
    }

    bool isSettled() const {
        return !frame.exists || quiet >= CONE_COUNT || nodes.length >= MOST_FAR_NODES || lamps.length >= MOST_FAR_LAMPS;
    }

    void forget() {
        nodes.clear();
        lamps.clear();
        corners.clear();
        hidden.clear();
        awaiting.clear();
        held.clear();
        frame = Maybe!NodeId.init;
        changedFrom = 0;
        settledNodes = 0;
        quiet = 0;
        litReach = 0;
    }

    void release() {
        foreach (ref work; works.slice()) {
            work.release();
        }
        works.release();
        surfaces.release();
        nodes.release();
        lamps.release();
        corners.release();
        hidden.release();
        awaiting.release();
        held.release();
    }
}

float[3] coneDirection(uint face, float across, float along) {
    uint axis = face / 2;
    float[3] made;
    if (face % 2 == 0) {
        made[axis] = 1;
    } else {
        made[axis] = -1;
    }
    made[(axis + 1) % 3] = across;
    made[(axis + 2) % 3] = along;
    float length = sqrtf(made[0] * made[0] + made[1] * made[1] + made[2] * made[2]);
    foreach (ref part; made) {
        part /= length;
    }
    return made;
}
