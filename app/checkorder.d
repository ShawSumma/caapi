module app.checkorder;

import core.stdc.math : roundf;
import core.stdc.stdio : FILE, fprintf;
import app.worldcheck : ChunkPass, ContentHashes, DRIVE_BUDGET_MILLISECONDS, DRIVE_NEARBY_VERSION, printProblem, resolveAllMaterials;
import base.array : Array;
import base.clock : Deadline, nowMilliseconds;
import base.hashmap : HashMap, Present;
import base.splitmix : SplitMix;
import client.arguments : ExitStatus, exitStatus;
import client.streaming : Pacing, Streamer;
import client.growing : collectWaitingGrowth, growthProblem, placeWorldStructure, tileCounts;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import client.tasks : usableWorkers;
import common.eviction : Evictor, Unloaded;
import common.graph : Graph, NodeId, ParentEntry, ROOT_NODE;
import common.node : ChunkId, ChunkSlot, ChunkState;
import common.position : Position;
import common.traversal : NearbyNode, NearbyScratch;
import common.worldgen.generation : Worldgen;
import common.worldgen.gravity : Gravity, ensureGravityAt;
import common.worldgen.horospheres : CornerKey, ensureHorospheresAt;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT, Face, cubeCenter;
import geometry.lorentz : Motion, Point;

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

void scoutOpened(ref Graph graph, ref Places places) {
    Array!CornerKey opened;
    foreach (ref const key, ref rise; graph.horospheres.forced) {
        opened.append(key);
    }
    foreach (key; opened.slice()) {
        foreach (near; graph.view.ensureHorospheresAt(graph.slotOf(key.node).value)) {
            if (graph.horospheres.horosphere(near.horosphere).key == key) {
                places.add(graph, graph.horospheres.horosphere(near.horosphere).footNode);
            }
        }
    }
    opened.release();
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

void streamAround(ref Graph graph, ref NearbyScratch scratch, Position center) {
    Streamer streamer = Streamer.make(usableWorkers());
    do {
        streamer.drive(graph, scratch, center, Motion!float.identity(), ORDER_RADIUS, ORDER_RADIUS, float.infinity, DRIVE_NEARBY_VERSION, Pacing.budgeted, Deadline.at(nowMilliseconds() + DRIVE_BUDGET_MILLISECONDS));
        if (streamer.inFlight > 0) {
            streamer.integrate(graph, Deadline.init);
        }
    } while (!streamer.isIdle() || streamer.waiting.length > 0 || streamer.scanCursor < scratch.nodes.length);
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
            graph.streamAround(scratch, center);
            break;
    }
    graph.resolveAllMaterials();
    foreach (node; scratch.nodes.slice()) {
        NodeId id = graph.idAt(node.slot);
        foreach (index; 0 .. CORNER_COUNT) {
            ChunkSlot chunk = ChunkSlot(node.slot, cast(Corner) index);
            if (graph.chunks.at(chunk).state == ChunkState.populated) {
                note(seen.chunks, ChunkId(id, cast(Corner) index), ContentHashes.fromVoxels(graph.materials(), cast(Corner) index, graph.chunks.at(chunk).voxels, graph.layout.dimension).materials.first, seen.chunksChanged);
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

StructureProblem seeInOrder(ref const Worlds worlds, ubyte dimension, Worldgen worldgen, ref const Places places, ref const OrderRun run, ref Seen seen, ref uint repainted) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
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

ExitStatus checkOrder(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Places places;
    Graph scout = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = scout.placeWorldStructure(&worlds);
    if (!problem.isPresent) {
        places.add(scout, scout.anchorSlot);
        scout.scoutStops(places);
        scout.scoutWalks(places);
        scout.scoutOpened(places);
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
            problem = seeInOrder(worlds, dimension, worldgen, places, run, seen, repainted);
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
