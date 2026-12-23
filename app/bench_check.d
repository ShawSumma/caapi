module app.bench_check;

import core.bitop : bsf;
import core.stdc.math : coshf;
import core.stdc.stdio : FILE, fprintf;
import base.array : Array;
import base.clock : Deadline, nowSeconds;
import base.bits : Bits;
import base.hashmap : HashSlot;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES, textFor;
import base.numbers : higherOf;
import base.parallel : ParallelJob;
import client.graphics.renderer : Renderer;
import client.meshing : Mesher, Quad;
import client.streaming : AwaitedTally, Rest, Streamer;
import client.world : LocalWorld, NearbyStats;
import common.chunks : WaitLink, Waits;
import common.eviction : isResident;
import common.graph : Exposure, Graph, NodeContent, childParentFaces;
import common.neighbors : Neighborhood, chunkNeighborSlot, needsMesh;
import common.node : Awaited, Chunk, ChunkSlot, ChunkState, Drawn, GROUND_PART, RELIEF_PART;
import common.traversal : NearbyNode, NearbyScratch;
import geometry.cube : DIRECTIONS;
import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, FACE_COUNT, Face, NODE_RADIUS, cubeCenter, mirror;
import geometry.lorentz : Motion, Point;
import contract.flags : Flags;
import common.material : Materials;

enum uint STALE_MESHES_SHOWN = 8;
enum uint FACE_CHANGES_SHOWN = 6;
enum uint READS_SHOWN = 16;
immutable float[2] CENSUS_RADII = [2.0f, 4.0f];
enum size_t CHECK_BATCH = 1 << 16;

struct CheckedMesh {
    uint faces;
    uint lackOffset;
    uint lackCount;
    uint worker;
}

struct CheckWorker {
    Mesher mesher;
    Array!Awaited lacked;
}

struct MeshCheck {
    const(Graph)* graph;
    const(Renderer)* renderer;
    Array!ChunkSlot chunks;
    Array!CheckedMesh results;
    Array!CheckWorker workers;

    void release() {
        foreach (ref worker; workers.slice()) {
            worker.mesher.release();
            worker.lacked.release();
        }
        workers.release();
        chunks.release();
        results.release();
    }

    const(Awaited)[] lackedOf(ref const CheckedMesh made) const {
        return workers.ptr[made.worker].lacked.slice()[made.lackOffset .. made.lackOffset + made.lackCount];
    }
}

void checkJob(void* context, size_t index, uint worker) {
    MeshCheck* check = cast(MeshCheck*) context;
    const(Graph)* graph = check.graph;
    ChunkSlot chunk = check.chunks.ptr[index];
    CheckWorker* own = &check.workers.ptr[worker];
    CheckedMesh made = CheckedMesh(0, cast(uint) own.lacked.length, 0, worker);
    if ((*graph).needsMesh(chunk) || check.renderer.meshes.faceCountOf(graph.chunks.blockOf(chunk.slot), chunk.corner) > 0) {
        const(Quad)[] fresh = own.mesher.mesh(*graph, chunk, check.renderer.meshes.levelOf(graph.chunks.blockOf(chunk.slot), chunk.corner)).quads;
        made.lackCount = cast(uint) own.mesher.awaited.length;
        own.lacked.appendAll(own.mesher.awaited.slice());
        if ((*graph).needsMesh(chunk) && graph.chunks.lightAt(chunk).isLightable()) {
            made.faces = cast(uint) fresh.length;
        }
    }
    check.results.ptr[index] = made;
}

void meshChecked(ref LocalWorld world, ref MeshCheck check) {
    foreach (ref worker; check.workers.slice()) {
        worker.lacked.clear();
    }
    check.results.resize(check.chunks.length);
    ParallelJob job = ParallelJob(&checkJob, &check, Deadline.init, check.chunks.length);
    world.streamer.executor().run(&job);
}

struct CheckCounts {
    uint checked;
    uint stale;
    uint lacking;
    uint unknown;
    uint partial;
    uint mostMeshings;
    uint undrawn;
    LackTally partials;
    LackTally uncompared;
}

MeshChecks checkMeshes(FILE* report, ref const Renderer renderer, ref LocalWorld world) {
    world.joinAhead();
    double start = nowSeconds();
    MeshCheck check = MeshCheck(&world.graph, &renderer);
    foreach (worker; 0 .. world.streamer.executor().workers()) {
        check.workers.append(CheckWorker.init);
        check.workers.ptr[worker].mesher.setup(world.graph.layout.dimension, world.graph.materials());
    }
    Mesher mesher;
    mesher.setup(world.graph.layout.dimension, world.graph.materials());
    CheckCounts counts;
    foreach (slot; 0 .. world.graph.slotCount) {
        if (world.graph.isLive(slot) && world.graph.chunks.has(slot)) {
            foreach (index; 0 .. CORNER_COUNT) {
                ChunkSlot chunk = ChunkSlot(slot, cast(Corner) index);
                if (world.graph.chunks.at(chunk).state == ChunkState.populated && !world.graph.isBesideDropped(chunk)) {
                    check.chunks.append(chunk);
                }
            }
        }
        if (check.chunks.length >= CHECK_BATCH) {
            meshChecked(world, check);
            tallyChecked(report, renderer, world.graph, check, mesher, counts);
            check.chunks.clear();
        }
    }
    meshChecked(world, check);
    tallyChecked(report, renderer, world.graph, check, mesher, counts);
    const(Graph)* graph = &world.graph;
    fprintf(report, "meshes checked=%u stale=%u, of which %u draw fewer faces than they should (checked in %.1fs)\n", counts.checked, counts.stale, counts.lacking, nowSeconds() - start);
    fprintf(report, "meshes drawn partial=%u, beside a chunk dropped or unloaded since meshing=%u, requeued for what they lacked %llu so far, most meshes of one drawn chunk %u; waits %zu in %zu KB\n", counts.partial, counts.unknown, graph.chunks.waits.requeued, counts.mostMeshings, graph.chunks.waits.count, waitBytesOf(graph.chunks.waits) / 1024);
    fprintf(report, "meshes not drawn while waiting %u\n", counts.undrawn);
    counts.partials.print(report, "drawn partial");
    counts.uncompared.print(report, "uncompared");
    check.release();
    mesher.release();
    return MeshChecks(counts.stale, printUnwoken(report, renderer, world.graph));
}

void tallyChecked(FILE* report, ref const Renderer renderer, ref const Graph graph, ref const MeshCheck check, ref Mesher mesher, ref CheckCounts counts) {
    foreach (at, chunk; check.chunks.slice()) {
        uint slot = chunk.slot;
        uint index = chunk.corner;
        CheckedMesh made = check.results.ptr[at];
        size_t expected = made.faces;
        const(Awaited)[] lacked = check.lackedOf(made);
        Neighborhood read = renderer.meshes.readOf(graph.chunks.blockOf(slot), chunk.corner);
        if (read == Neighborhood.partial) {
            counts.partial += 1;
        }
        uint drawn = renderer.meshes.faceCountOf(graph.chunks.blockOf(slot), chunk.corner);
        counts.mostMeshings = higherOf(counts.mostMeshings, renderer.meshes.meshingsOf(graph.chunks.blockOf(slot), chunk.corner));
        counts.checked += 1;
        if (read == Neighborhood.partial) {
            counts.partials.add(graph, lacked);
        }
        if (!graph.isComparable(chunk, read, lacked) || graph.chunks.at(chunk).drawn == Drawn.lost || graph.chunks.at(chunk).isQueued) {
            counts.uncompared.add(graph, lacked);
            counts.unknown += 1;
            if (drawn == 0 && expected > 0) {
                counts.undrawn += 1;
            }
        } else {
            if (drawn < expected) {
                if (counts.lacking < STALE_MESHES_SHOWN) {
                    fprintf(report, "  stale mesh: slot %u corner %u draws %u faces, should draw %zu\n", slot, index, drawn, expected);
                    printChecked(report, renderer, graph, chunk, mesher);
                }
                counts.lacking += 1;
                counts.stale += 1;
            } else if (drawn > expected) {
                if (counts.stale - counts.lacking < STALE_MESHES_SHOWN) {
                    fprintf(report, "  stale mesh: slot %u corner %u draws %u faces, should draw %zu\n", slot, index, drawn, expected);
                    printChecked(report, renderer, graph, chunk, mesher);
                }
                counts.stale += 1;
            }
        }
    }
}

void printChecked(FILE* report, ref const Renderer renderer, ref const Graph graph, ChunkSlot chunk, ref Mesher mesher) {
    mesher.mesh(graph, chunk, renderer.meshes.levelOf(graph.chunks.blockOf(chunk.slot), chunk.corner));
    foreach (awaited; mesher.awaited.slice()) {
        printAwaited(report, renderer, graph, chunk, "fresh mesh lacks", awaited);
    }
}

uint printUnwoken(FILE* report, ref const Renderer renderer, ref const Graph graph) {
    uint unwoken = 0;
    foreach (slot; 0 .. graph.slotCount) {
        if (graph.isLive(slot) && graph.chunks.has(slot)) {
            foreach (index; 0 .. CORNER_COUNT) {
                ChunkSlot chunk = ChunkSlot(slot, cast(Corner) index);
                const(Chunk)* own = graph.chunks.at(chunk);
                if (own.state == ChunkState.populated && own.drawn == Drawn.partial && !own.isQueued && graph.chunks.waits.lackHeads.find(chunk) is null) {
                    if (unwoken < STALE_MESHES_SHOWN) {
                        fprintf(report, "  unwoken: slot %u corner %u, chunk state %u, drawn partial, not queued, no wait held; uniform %s, needs a mesh %s, faces %u\n", slot, index, cast(uint) own.state, textFor(own.voxels.isUniform(), "yes", "no"), textFor(graph.needsMesh(chunk), "yes", "no"), renderer.meshes.faceCountOf(graph.chunks.blockOf(slot), chunk.corner));
                    }
                    unwoken += 1;
                }
            }
        }
    }
    fprintf(report, "drawn partial meshes not queued and waiting on nothing %u\n", unwoken);
    return unwoken;
}

void printWaits(FILE* report, string name, ref const Graph graph) {
    const(Waits)* waits = &graph.chunks.waits;
    uint partial = 0;
    foreach (slot; 0 .. graph.slotCount) {
        if (graph.isLive(slot) && graph.chunks.has(slot)) {
            foreach (index; 0 .. CORNER_COUNT) {
                if (graph.chunks.at(ChunkSlot(slot, cast(Corner) index)).drawn == Drawn.partial) {
                    partial += 1;
                }
            }
        }
    }
    double perPartial = 0;
    if (partial > 0) {
        perPartial = cast(double) waits.count / partial;
    }
    fprintf(report, "%.*s waits: links %zu, lacks %zu, in %zu KB; drawn partial %u, links per drawn partial %.1f\n", cast(int) name.length, name.ptr, waits.count, waits.heads.current.used, waitBytesOf(*waits) / 1024, partial, perPartial);
}

size_t waitBytesOf(ref const Waits waits) {
    size_t links = waits.links.capacity * WaitLink.sizeof + waits.free.capacity * uint.sizeof;
    size_t heads = (waits.heads.current.capacity + waits.heads.previous.capacity) * (1 + HashSlot!(Awaited, uint).sizeof);
    size_t lackHeads = (waits.lackHeads.current.capacity + waits.lackHeads.previous.capacity) * (1 + HashSlot!(ChunkSlot, uint).sizeof);
    return links + heads + lackHeads;
}

void printAwaited(FILE* report, ref const Renderer renderer, ref const Graph graph, ChunkSlot waiter, string label, Awaited awaited) {
    MaybeIndex!uint link = graph.chunks.waits.linkOf(awaited, waiter);
    int registration = -1;
    if (link.exists) {
        registration = graph.chunks.waits.links.ptr[link.value].registration;
    }
    fprintf(report, "      %.*s slot %u part %u (node %s), still awaited %s (registration %d: -1 none, 0 meshed, 1 carried, 2 deferred): ", cast(int) label.length, label.ptr, awaited.slot, awaited.part, textFor(graph.isLive(awaited.slot), "live", "free"), textFor(graph.chunks.waits.isAwaitingSinceMeshed(awaited, waiter), "yes", "no"), registration);
    if (!graph.isLive(awaited.slot)) {
        fprintf(report, "slot free\n");
    } else if (awaited.part < CORNER_COUNT) {
        ChunkSlot lacked = ChunkSlot(awaited.slot, cast(Corner) awaited.part);
        const(Streamer)* streamer = renderer.meshes.batch.streamer;
        MaybeIndex!uint index = renderer.meshes.batch.nearby.indexOf(awaited.slot);
        bool building = false;
        long shown = -1;
        if (index.exists) {
            shown = index.value;
            foreach (held; streamer.waiting.slice()) {
                if (held == index.value) {
                    building = true;
                }
            }
        }
        fprintf(report, "chunk state %u, coming %s, scan pending %s, node content %u, nearby index %lld of %zu, scan cursor %u, waiting on its building %s\n", cast(uint) graph.chunks.at(lacked).state, textFor(renderer.meshes.batch.isComing(lacked), "yes", "no"), textFor(streamer.isScanPending(awaited.slot), "yes", "no"), cast(uint) graph.nodeAt(awaited.slot).content, shown, renderer.meshes.batch.nearby.nodes.length, streamer.scanCursor, textFor(building, "yes", "no"));
    } else if (awaited.part < GROUND_PART) {
        fprintf(report, "neighbour across face %u %s\n", awaited.part - CORNER_COUNT, textFor(graph.neighborSlot(awaited.slot, cast(Face)(awaited.part - CORNER_COUNT)).exists, "made", "missing"));
    } else if (awaited.part > GROUND_PART) {
        fprintf(report, "neighbour for relief across face %u %s\n", awaited.part - RELIEF_PART, textFor(graph.neighborSlot(awaited.slot, cast(Face)(awaited.part - RELIEF_PART)).exists, "made", "missing"));
    } else {
        fprintf(report, "node state %s, grounds %s\n", textFor(graph.nodeAt(awaited.slot).hasState, "ready", "missing"), textFor(graph.horospheres.hasHorospheresAt(awaited.slot), "stored", "missing"));
    }
}

enum LackKind : ubyte {
    chunk,
    face,
    stateless,
    undiscovered,
}

struct LackTally {
    uint[LackKind.max + 1] by;
    uint groundOnly;

    void add(ref const Graph graph, const(Awaited)[] lacked) {
        Flags!LackKind kinds;
        foreach (awaited; lacked) {
            if (awaited.part < CORNER_COUNT) {
                kinds.set(LackKind.chunk);
            } else if (awaited.part != GROUND_PART) {
                kinds.set(LackKind.face);
            } else if (!graph.nodeAt(awaited.slot).hasState) {
                kinds.set(LackKind.stateless);
            } else {
                kinds.set(LackKind.undiscovered);
            }
        }
        foreach (kind; 0 .. LackKind.max + 1) {
            if (kinds.has(cast(LackKind) kind)) {
                by[kind] += 1;
            }
        }
        if (!kinds.has(LackKind.chunk) && !kinds.has(LackKind.face) && (kinds.has(LackKind.stateless) || kinds.has(LackKind.undiscovered))) {
            groundOnly += 1;
        }
    }

    void print(FILE* report, string name) const {
        fprintf(report, "  %.*s now lacking chunks %u, node faces %u, node state %u, node grounds %u, ground data alone %u\n", cast(int) name.length, name.ptr, by[LackKind.chunk], by[LackKind.face], by[LackKind.stateless], by[LackKind.undiscovered], groundOnly);
    }
}

bool isComparable(ref const Graph graph, ChunkSlot chunk, Neighborhood drawn, const(Awaited)[] lacked) {
    if (drawn == Neighborhood.whole) {
        return lacked.length == 0;
    } else {
        size_t index = 0;
        while (index < lacked.length && graph.chunks.waits.isAwaitingSinceMeshed(lacked[index], chunk)) {
            index += 1;
        }
        return index == lacked.length;
    }
}

bool isSettledSolid(ref const Materials materials, const(Chunk)* chunk) {
    return chunk.state == ChunkState.populated && chunk.voxels.isOpaqueFill(materials) && !chunk.isEdited && !chunk.isQueued;
}

bool isBesideDropped(ref const Graph graph, ChunkSlot chunk) {
    size_t side = 0;
    while (side < DIRECTIONS.length && !isDropped(graph, graph.chunkNeighborSlot(chunk, DIRECTIONS[side]))) {
        side += 1;
    }
    return side < DIRECTIONS.length;
}

bool isDropped(ref const Graph graph, Maybe!ChunkSlot chunk) {
    return chunk.exists && graph.chunks.at(chunk.value).state == ChunkState.dropped;
}

void printUnsettled(FILE* report, ref const Renderer renderer, ref const LocalWorld world, uint frame) {
    const(Streamer)* streamer = &world.streamer;
    const(Graph)* graph = &world.graph;
    uint pendingScans = 0;
    foreach (ref node; world.cachedNodes) {
        if (streamer.isScanPending(node.slot)) {
            pendingScans += 1;
        }
    }
    fprintf(report, "unsettled at frame %u: nearby stage %u building %s, radius cut %.3f, published cut %.3f; chunks in flight %u, buildings in flight %u, queued %zu and urgent %zu, nodes waiting on a building %zu, scan cursor %u of %zu, nodes due a scan %u, awaited scans %zu, camera %s; meshes queued %u, put off for coming chunks %zu\n", frame, cast(uint) world.nearbyStage, textFor(world.nearby[world.published].isBuilding(), "yes", "no"), cast(double) world.radiusCut, cast(double) world.publishedCut, streamer.inFlight, streamer.buildingsInFlight, streamer.buildingSlots.length, streamer.urgentBuildingSlots.length, streamer.waiting.length, streamer.scanCursor, world.cachedNodes.length, pendingScans, streamer.awaited.length, textFor(streamer.rest == Rest.resting, "resting", "moving"), renderer.meshBacklog(), renderer.meshes.batch.held.length);
    uint shown = 0;
    foreach (index; streamer.waiting.slice()) {
        if (shown < STALE_MESHES_SHOWN && index < world.cachedNodes.length) {
            uint slot = world.cachedNodes[index].slot;
            fprintf(report, "  waiting node slot %u: building queued %s, urgent %s, building held %s, finished %s, content %u\n", slot, textFor(graph.structures.at(slot).isBuildingQueued, "yes", "no"), textFor(graph.structures.at(slot).isBuildingUrgent, "yes", "no"), textFor(graph.structures.buildingAt(slot) !is null, "yes", "no"), textFor(graph.isFinished(slot), "yes", "no"), cast(uint) graph.nodeAt(slot).content);
            shown += 1;
        }
    }
    uint[ChunkState.max + 1] states;
    uint[Drawn.max + 1] drawn;
    uint unlisted = 0;
    foreach (chunk; graph.chunks.pending()) {
        states[graph.chunks.at(chunk).state] += 1;
        drawn[graph.chunks.at(chunk).drawn] += 1;
        if (!world.nearby[world.published].indexOf(chunk.slot).exists) {
            unlisted += 1;
        }
    }
    fprintf(report, "  queued meshes by chunk state:");
    foreach (kind, name; ENUM_NAMES!ChunkState) {
        fprintf(report, " %.*s %u", cast(int) name.length, name.ptr, states[kind]);
    }
    fprintf(report, "; by drawn:");
    foreach (kind, name; ENUM_NAMES!Drawn) {
        fprintf(report, " %.*s %u", cast(int) name.length, name.ptr, drawn[kind]);
    }
    fprintf(report, "; outside the list %u\n", unlisted);
}

void printSettledSet(FILE* report, ref const LocalWorld world, AwaitedTally before, float cutBefore, NearbyStats statsBefore) {
    fprintf(report, "settle began with radius cut %.3f (published %.3f), rebuilds published %u, narrowed %u, abandoned %u\n", cast(double) cutBefore, cast(double) world.publishedCut, world.nearbyStats.publishes - statsBefore.publishes, world.nearbyStats.narrowings - statsBefore.narrowings, world.nearbyStats.abandons - statsBefore.abandons);
    const(Graph)* graph = &world.graph;
    const(NearbyScratch)* set = &world.nearby[world.published];
    const(Streamer)* streamer = &world.streamer;
    size_t[NodeContent.max + 1] contents;
    size_t inRange = 0;
    size_t outOfRange = 0;
    size_t missing = 0;
    size_t deepBuried = 0;
    size_t deepBlocking = 0;
    size_t deepBlockingBuried = 0;
    foreach (ref node; set.nodes.slice()) {
        contents[graph.nodeAt(node.slot).content] += 1;
        if (graph.nodeAt(node.slot).content == NodeContent.deep) {
            bool buried = graph.nodeAt(node.slot).exposure == Exposure.buried;
            if (buried) {
                deepBuried += 1;
            }
            uint open = 0;
            foreach (side; 0 .. FACE_COUNT) {
                MaybeIndex!uint neighbor = graph.neighborSlot(node.slot, cast(Face) side);
                if (!set.isInner(node) && set.isWithinReach(node, cast(Face) side) && (!neighbor.exists || !set.indexOf(neighbor.value).exists)) {
                    open += 1;
                }
            }
            if (open > 0) {
                deepBlocking += 1;
                if (buried) {
                    deepBlockingBuried += 1;
                }
            }
        }
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            ChunkState state = graph.chunks.at(ChunkSlot(node.slot, corner)).state;
            bool within = streamer.isInRange(*graph, node, corner);
            if (isResident(state) && within) {
                inRange += 1;
            } else if (isResident(state)) {
                outOfRange += 1;
            } else if (within) {
                missing += 1;
            }
        }
    }
    Bits reached;
    reached.cover(set.nodes.length);
    Array!uint queue;
    uint first = world.cameraNearbyIndex().value;
    queue.append(first);
    reached.set(first);
    size_t head = 0;
    size_t outside = 0;
    size_t unmade = 0;
    size_t unresolved = 0;
    while (head < queue.length) {
        NearbyNode current = set.nodes.ptr[queue.ptr[head]];
        head += 1;
        NodeContent content = graph.nodeAt(current.slot).content;
        if (!set.isInner(current) && (content == NodeContent.unknown || content == NodeContent.shallow)) {
            unresolved += 1;
        }
        if (set.isInner(current) || content == NodeContent.holding) {
            foreach (index; 0 .. FACE_COUNT) {
                Face side = cast(Face) index;
                if (set.isWithinReach(current, side)) {
                    MaybeIndex!uint neighbor = graph.neighborSlot(current.slot, side);
                    MaybeIndex!uint listed;
                    if (neighbor.exists) {
                        listed = set.indexOf(neighbor.value);
                    }
                    if (!neighbor.exists) {
                        unmade += 1;
                    } else if (!listed.exists) {
                        outside += 1;
                    } else if (!reached.has(listed.value)) {
                        reached.set(listed.value);
                        queue.append(listed.value);
                    }
                }
            }
        }
    }
    fprintf(report, "settled set: nodes %zu, reached afresh from the camera %zu (unresolved %zu, sides in reach to nodes outside the set %zu, unmade %zu); by content", set.nodes.length, queue.length, unresolved, outside, unmade);
    foreach (kind, name; ENUM_NAMES!NodeContent) {
        fprintf(report, " %.*s %zu", cast(int) name.length, name.ptr, contents[kind]);
    }
    AwaitedTally now = streamer.awaitedTally;
    fprintf(report, "; deep judged buried %zu, deep with a side in reach to a node outside the set %zu (judged buried %zu)", deepBuried, deepBlocking, deepBlockingBuried);
    fprintf(report, "; chunks resident in range %zu, resident out of range %zu, not loaded in range %zu; awaited scans asked %llu, nodes scanned %llu, chunks planned %llu (farthest %.2f) of %llu fresh chunks planned\n", inRange, outOfRange, missing, now.asked - before.asked, now.scanned - before.scanned, now.planned - before.planned, cast(double) now.farthest, now.freshPlans - before.freshPlans);
    queue.release();
    reached.release();
}

enum Shortfall : ubyte {
    generating,
    building,
    unscanned,
    scanned,
    unlisted,
    unmade,
    buried,
}

struct LoadedAround {
    Array!NearbyNode queue;
    Array!uint seen;
    uint generation;
    ulong[CENSUS_RADII.length] total;
    Maybe!uint[CENSUS_RADII.length] least;
    ulong[Shortfall.max + 1] missed;
    uint samples;

    void count(ref const LocalWorld world) {
        const(Graph)* graph = &world.graph;
        generation += 1;
        if (seen.length < graph.slotCount) {
            seen.resize(graph.slotCount);
        }
        Point!float eye = world.cameraPosition.local * Point!float.origin();
        float nodeReach = coshf(CENSUS_RADII[$ - 1] + NODE_RADIUS + CUBE_RADIUS);
        float outer = coshf(CENSUS_RADII[$ - 1]);
        float[CENSUS_RADII.length] within;
        foreach (radius, distance; CENSUS_RADII) {
            within[radius] = coshf(distance);
        }
        uint[CENSUS_RADII.length] loaded;
        queue.clear();
        uint first = graph.slotOf(world.cameraPosition.node).value;
        queue.append(NearbyNode(Motion!float.identity(), first));
        seen.ptr[first] = generation;
        size_t head = 0;
        while (head < queue.length) {
            NearbyNode current = queue.ptr[head];
            head += 1;
            Shortfall waiting = Shortfall.unlisted;
            if (graph.structures.at(current.slot).isBuildingQueued) {
                waiting = Shortfall.building;
            } else if (world.nearby[world.published].indexOf(current.slot).exists) {
                waiting = Shortfall.scanned;
                if (world.streamer.isScanPending(current.slot)) {
                    waiting = Shortfall.unscanned;
                }
            }
            foreach (index; 0 .. CORNER_COUNT) {
                Corner corner = cast(Corner) index;
                ChunkState state = graph.chunks.at(ChunkSlot(current.slot, corner)).state;
                float product = eye.coshDistance(current.transform * corner.cubeCenter);
                foreach (radius, threshold; within) {
                    if (isResident(state) && !(product > threshold)) {
                        loaded[radius] += 1;
                    }
                }
                if (!isResident(state) && !(product > outer)) {
                    Shortfall reason = waiting;
                    if (state == ChunkState.generating) {
                        reason = Shortfall.generating;
                    } else if (graph.nodeAt(current.slot).content == NodeContent.deep) {
                        reason = Shortfall.buried;
                    }
                    missed[reason] += 1;
                }
            }
            foreach (index; 0 .. FACE_COUNT) {
                Face face = cast(Face) index;
                MaybeIndex!uint neighbor = graph.neighborSlot(current.slot, face);
                Motion!float transform = current.transform * face.mirror;
                if (!neighbor.exists && bsf(childParentFaces(graph.nodeAt(current.slot).parentFaces, face)) == index) {
                    foreach (corner; 0 .. CORNER_COUNT) {
                        if (!(eye.coshDistance(transform * (cast(Corner) corner).cubeCenter) > outer)) {
                            missed[Shortfall.unmade] += 1;
                        }
                    }
                } else if (neighbor.exists && seen.ptr[neighbor.value] != generation && !(eye.coshDistance(transform * Point!float.origin()) > nodeReach)) {
                    seen.ptr[neighbor.value] = generation;
                    queue.append(NearbyNode(transform, neighbor.value));
                }
            }
        }
        foreach (radius; 0 .. CENSUS_RADII.length) {
            total[radius] += loaded[radius];
            if (!least[radius].exists || loaded[radius] < least[radius].value) {
                least[radius] = Maybe!uint.of(loaded[radius]);
            }
        }
        samples += 1;
    }

    void print(FILE* report) const {
        fprintf(report, "  chunks loaded around the camera:");
        foreach (radius, distance; CENSUS_RADII) {
            fprintf(report, " within %.0f avg %.0f least %u", cast(double) distance, cast(double) total[radius] / samples, least[radius].value);
        }
        fprintf(report, "\n  not loaded within %.0f avg:", cast(double) CENSUS_RADII[$ - 1]);
        foreach (kind, name; ENUM_NAMES!Shortfall) {
            fprintf(report, " %.*s %.0f", cast(int) name.length, name.ptr, cast(double) missed[kind] / samples);
        }
        fprintf(report, "\n");
    }

    void release() {
        queue.release();
        seen.release();
    }
}

struct MeshChecks {
    uint stale;
    uint unwoken;
}
