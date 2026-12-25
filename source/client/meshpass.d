module client.meshpass;

import core.atomic : atomicLoad;
import base.array : Array;
import base.bits : Bits;
import base.clock : Deadline, PhaseTimes, nowMilliseconds;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf;
import base.parallel : Help, Pace, ParallelJob;
import base.splitmix : SplitMix;
import client.lightpass : LIGHT_STEP, RERANK_TRAVEL, isLightAwaited;
import client.meshing : Blended, CORNERS_PER_FACE, Meshed, Mesher, Quad;
import client.ranks : MACHINE_RANK, PLAYER_RANK, Ranking, Vantage, resortByRank;
import client.streaming : Streamer;
import client.world : LocalWorld;
import common.chunks : Cause, ChunkStore, Registration;
import common.detail : DetailSampler, DetailZone, FaceDetail;
import common.eviction : Unloaded;
import common.graph : Graph;
import common.lightfield : LEVEL_BITS, MOST_LEVEL;
import common.neighbors : Neighborhood, chunkNeighborSlot;
import common.node : Awaited, COARSE_SCALE, Chunk, ChunkSlot, ChunkState, Drawn, Glow, Level;
import common.traversal : NearbyScratch;
import geometry.cube : DIRECTIONS;
import geometry.honeycomb : CORNER_COUNT, Corner;

enum uint MOST_PUT_OFF = 1 << 16;

struct MeshRecord {
    ChunkSlot slot;
    MaybeIndex!uint block;
    uint offset;
    uint count;
    uint detailOffset;
    uint detailCount;
    Glow glow;
    Blended blended;
    Level level;
    Neighborhood read;
    ulong facesDigest;
    ulong detailsDigest;
    float shine = 0;
}

immutable float[MOST_LEVEL + 1] GLOW_SHARES = glowShares();

float[MOST_LEVEL + 1] glowShares() {
    float[MOST_LEVEL + 1] shares = 0;
    float share = 1;
    foreach_reverse (level; 1 .. MOST_LEVEL + 1) {
        shares[level] = share;
        share *= LIGHT_STEP;
    }
    return shares;
}

float shineOf(const(Quad)[] quads) {
    float total = 0;
    foreach (ref quad; quads) {
        foreach (corner; 0 .. CORNERS_PER_FACE) {
            total += GLOW_SHARES[quad.glow >> (LEVEL_BITS * corner) & MOST_LEVEL];
        }
    }
    return total / higherOf(quads.length * CORNERS_PER_FACE, cast(size_t) 1);
}

static assert(Quad.sizeof % uint.sizeof == 0);
static assert(FaceDetail.sizeof % uint.sizeof == 0);

ulong wordsDigestOf(const(uint)[] words) {
    ulong made = words.length;
    foreach (word; words) {
        made = SplitMix(made ^ word).next();
    }
    return made;
}

ulong facesDigestOf(const(Quad)[] quads) {
    return wordsDigestOf((cast(const(uint)*) quads.ptr)[0 .. quads.length * Quad.sizeof / uint.sizeof]);
}

ulong detailsDigestOf(const(FaceDetail)[] details) {
    return wordsDigestOf((cast(const(uint)*) details.ptr)[0 .. details.length * FaceDetail.sizeof / uint.sizeof]);
}

struct Awaiting {
    ChunkSlot waiter;
    uint offset;
    uint count;
    Registration registration;
}

struct PutOff {
    ChunkSlot waiter;
    ChunkSlot coming;
}

struct MeshCost {
    double milliseconds = 0;
    uint faces;
    Level level;
}

enum MeshStage : ubyte {
    idle,
    open,
    joined,
}

struct PassTally {
    PhaseTimes join;
    PhaseTimes tail;
    PhaseTimes applying;
    double workerMilliseconds = 0;
    double openMilliseconds = 0;
    ulong calls;
    uint frames;
    uint paintOpen;
    uint backlogged;
    ulong appliedBacklogged;
}

struct WorkerMeshes {
    MeshCost slowest;
    double busyMilliseconds = 0;
    double ended = 0;
    uint meshed;
    Mesher mesher;
    DetailSampler sampler;
    Array!Quad faces;
    Array!FaceDetail details;
    Array!MeshRecord records;
    Array!ChunkSlot waiting;
    Array!ChunkSlot dropped;
    Array!Awaited awaited;
    Array!Awaiting awaiting;
    Array!PutOff putOff;
    Array!ChunkSlot unapplied;

    void clear() {
        slowest = MeshCost.init;
        busyMilliseconds = 0;
        meshed = 0;
        faces.clear();
        details.clear();
        records.clear();
        waiting.clear();
        dropped.clear();
        awaited.clear();
        awaiting.clear();
        putOff.clear();
        unapplied.clear();
    }

    void release() {
        mesher.release();
        sampler.release();
        faces.release();
        details.release();
        records.release();
        waiting.release();
        dropped.release();
        awaited.release();
        awaiting.release();
        putOff.release();
        unapplied.release();
    }
}

struct MeshBatch {
    Array!WorkerMeshes workers;
    const(Graph)* graph;
    const(Streamer)* streamer;
    const(NearbyScratch)* nearby;
    Array!PutOff putOff;
    Array!ChunkSlot caused;
    Ranking ranking;
    double rankedTravel = 0;
    size_t playerCount;
    Bits gone;
    Deadline deadline;
    uint putOffVersion;
    DetailZone zone;
    DetailZone fine;
    DetailZone keptFine;
    PassTally tally;
    MeshCost slowest;
    ParallelJob job;
    double began = 0;
    double settling = 0;
    MeshStage stage;

    void sort(ref LocalWorld world) {
        playerCount = 0;
        if (world.streamer.travel - rankedTravel >= RERANK_TRAVEL) {
            ranking.forget();
            rankedTravel = world.streamer.travel;
        }
        if (world.graph.chunks.hasCauses() || ranking.ranks.length < world.graph.chunks.pending().length) {
            rank(world);
        }
    }

    void begin(ref LocalWorld world, uint workerCount, ubyte dimension, Deadline until, Help help) {
        prepare(world, workerCount, dimension);
        deadline = until;
        job = ParallelJob(&meshJob, &this, until, world.graph.chunks.pending().length);
        job.help = help;
        began = nowMilliseconds();
        stage = MeshStage.open;
    }

    void rankCaused(ref const ChunkStore chunks) {
        foreach (index, ref rank; ranking.ranks.slice()) {
            final switch (chunks.causeOf(chunks.pending()[index])) {
                case Cause.player:
                    rank = PLAYER_RANK;
                    break;
                case Cause.loading:
                    break;
                case Cause.machine:
                    rank = MACHINE_RANK;
                    break;
            }
        }
    }

    void rank(ref LocalWorld world) {
        const(ChunkStore)* chunks = &world.graph.chunks;
        Vantage vantage = world.vantage();
        uint rankOf(ChunkSlot chunk) {
            final switch (chunks.causeOf(chunk)) {
                case Cause.player:
                    return PLAYER_RANK;
                case Cause.loading:
                    return vantage.rankOf(chunk);
                case Cause.machine:
                    return MACHINE_RANK;
            }
        }
        if (chunks.hasCauses()) {
            rankCaused(*chunks);
        }
        playerCount = resortByRank!rankOf(ranking, world.graph.chunks.pending());
    }

    void forgetCauses(ref Graph target) {
        foreach (slot; caused.slice()) {
            if (!target.chunks.has(slot.slot) || !target.chunks.at(slot).isQueued) {
                target.chunks.causes.remove(slot);
            }
        }
        caused.clear();
    }

    void settle(ref Graph target, ref Streamer scanner, uint listVersion) {
        settling = nowMilliseconds();
        foreach (_; 0 .. job.count) {
            ChunkSlot taken = target.chunks.takeChanged();
            if (target.chunks.causeOf(taken) != Cause.loading) {
                caused.append(taken);
            }
        }
        ranking.forgetFirst(job.count);
        tallyPass(nowMilliseconds() - began);
        settleWaits(target, scanner);
        settlePutOff(target, listVersion);
        settleGlow(target);
        requeueWaiting(target);
        forgetCauses(target);
        settling = nowMilliseconds() - settling;
        stage = MeshStage.joined;
    }

    void tallyTail(double stopped) {
        double last = stopped;
        foreach (ref worker; workers.slice()) {
            last = higherOf(last, worker.ended);
        }
        tally.tail.add(last - stopped);
    }

    bool isStopped() const {
        return atomicLoad(job.pace) == Pace.late;
    }

    bool isLate(double now) {
        return deadline.hasPassed(now) || isStopped();
    }

    void tallyPass(double openMilliseconds) {
        tally.openMilliseconds += openMilliseconds;
        foreach (ref worker; workers.slice()) {
            tally.calls += worker.meshed;
            tally.workerMilliseconds += worker.busyMilliseconds;
            if (worker.slowest.milliseconds > slowest.milliseconds) {
                slowest = worker.slowest;
            }
        }
    }

    void prepare(ref const LocalWorld world, uint workerCount, ubyte dimension) {
        graph = &world.graph;
        streamer = &world.streamer;
        nearby = &world.nearby[world.published];
        while (workers.length < workerCount) {
            workers.append(WorkerMeshes.init);
            workers.ptr[workers.length - 1].mesher.setup(dimension, world.graph.materials());
        }
        foreach (ref worker; workers.slice()) {
            worker.clear();
            if (zone.nearby !is null && worker.sampler.scratch is null) {
                worker.sampler.setup(world.graph.materials());
            }
        }
    }

    void settlePutOff(ref Graph target, uint listVersion) {
        if (listVersion != putOffVersion) {
            size_t kept = 0;
            foreach (entry; putOff.slice()) {
                if (isComing(entry.coming)) {
                    putOff.ptr[kept] = entry;
                    kept += 1;
                } else if (target.chunks.at(entry.coming).state != ChunkState.populated) {
                    target.markChanged(entry.waiter);
                }
            }
            putOff.length = kept;
            putOffVersion = listVersion;
        }
        foreach (ref worker; workers.slice()) {
            foreach (entry; worker.putOff.slice()) {
                if (putOff.length < MOST_PUT_OFF) {
                    putOff.append(entry);
                }
            }
        }
    }

    bool isComing(ChunkSlot chunk) const {
        return isComingIn(*graph, *streamer, *nearby, chunk);
    }

    void settleWaits(ref Graph target, ref Streamer scanner) {
        foreach (ref worker; workers.slice()) {
            foreach (ref record; worker.records.slice()) {
                target.chunks.waits.forget(record.slot);
            }
        }
        foreach (ref worker; workers.slice()) {
            foreach (ref record; worker.records.slice()) {
                if (target.chunks.has(record.slot.slot)) {
                    Drawn drawn = Drawn.whole;
                    if (record.read == Neighborhood.partial) {
                        drawn = Drawn.partial;
                    }
                    target.chunks.existing(record.slot).drawn = drawn;
                    target.chunks.existing(record.slot).drawnLevel = record.level;
                    target.chunks.existing(record.slot).unmarkFineWaiting();
                }
            }
            foreach (slot; worker.unapplied.slice()) {
                if (target.chunks.has(slot.slot)) {
                    target.chunks.existing(slot).markFineWaiting();
                }
            }
            foreach (entry; worker.awaiting.slice()) {
                foreach (awaited; worker.awaited.ptr[entry.offset .. entry.offset + entry.count]) {
                    Registration registration = Registration.meshed;
                    if (entry.registration == Registration.putOff && awaited.part < CORNER_COUNT && isComing(ChunkSlot(awaited.slot, cast(Corner) awaited.part))) {
                        registration = Registration.putOff;
                    }
                    target.chunks.waits.await(awaited, entry.waiter, registration);
                    if (awaited.part < CORNER_COUNT && isAwaitingScan(ChunkSlot(awaited.slot, cast(Corner) awaited.part))) {
                        scanner.awaitScan(awaited.slot);
                    }
                }
            }
        }
    }

    bool isAwaitingScan(ChunkSlot chunk) const {
        return graph.chunks.at(chunk).state == ChunkState.fresh && isComing(chunk);
    }

    void requeueWaiting(ref Graph target) {
        foreach (ref worker; workers.slice()) {
            foreach (slot; worker.waiting.slice()) {
                target.chunks.queue(slot);
            }
            foreach (slot; worker.dropped.slice()) {
                Chunk* chunk = target.chunks.existing(slot);
                if (chunk.state == ChunkState.dropped) {
                    chunk.state = ChunkState.generating;
                    target.chunks.restores.append(slot);
                }
            }
        }
    }

    void forgetUnloaded(const(Unloaded)[] unloaded) {
        if (unloaded.length > 0) {
            foreach (released; unloaded) {
                gone.cover(released.slot + 1);
                gone.set(released.slot);
            }
            size_t kept = 0;
            foreach (entry; putOff.slice()) {
                if (!isGone(entry.waiter.slot) && !isGone(entry.coming.slot)) {
                    putOff.ptr[kept] = entry;
                    kept += 1;
                }
            }
            putOff.length = kept;
            foreach (released; unloaded) {
                gone.clear(released.slot);
            }
        }
    }

    bool isGone(uint slot) const {
        return slot < gone.count() && gone.has(slot);
    }

    void forgetWorld() {
        putOff.clear();
        ranking.forget();
    }

    void settleGlow(ref Graph target) {
        foreach (ref worker; workers.slice()) {
            foreach (ref record; worker.records.slice()) {
                if (target.chunks.has(record.slot.slot)) {
                    target.chunks.existing(record.slot).glow = record.glow;
                }
            }
        }
    }

    void release() {
        foreach (ref worker; workers.slice()) {
            worker.release();
        }
        workers.release();
        putOff.release();
        caused.release();
        ranking.release();
        gone.release();
    }
}

bool isComingIn(ref const Graph graph, ref const Streamer streamer, ref const NearbyScratch nearby, ChunkSlot chunk) {
    ChunkState state = graph.chunks.at(chunk).state;
    if (state == ChunkState.generating) {
        return true;
    } else if (state == ChunkState.fresh && streamer.isScanPending(chunk.slot)) {
        MaybeIndex!uint index = nearby.indexOf(chunk.slot);
        return index.exists && streamer.isInRange(graph, nearby.nodes.ptr[index.value], chunk.corner);
    } else {
        return false;
    }
}

bool isBesideUnsettled(ref const Graph graph, ChunkSlot slot) {
    uint side = 0;
    while (side < DIRECTIONS.length && !isUnsettled(graph, graph.chunkNeighborSlot(slot, DIRECTIONS[side]))) {
        side += 1;
    }
    return side < DIRECTIONS.length;
}

bool isUnsettled(ref const Graph graph, Maybe!ChunkSlot chunk) {
    return chunk.exists && (graph.chunks.at(chunk.value).state == ChunkState.generating || graph.chunks.at(chunk.value).state == ChunkState.dropped || graph.chunks.at(chunk.value).isResolving);
}

Maybe!ChunkSlot comingAmong(const(MeshBatch)* batch, const(Awaited)[] lacked) {
    size_t index = 0;
    while (index < lacked.length && !(lacked[index].part < CORNER_COUNT && batch.isComing(ChunkSlot(lacked[index].slot, cast(Corner) lacked[index].part)))) {
        index += 1;
    }
    if (index < lacked.length) {
        return Maybe!ChunkSlot.of(ChunkSlot(lacked[index].slot, cast(Corner) lacked[index].part));
    } else {
        return Maybe!ChunkSlot.init;
    }
}

void meshJob(void* context, size_t index, uint worker) {
    MeshBatch* batch = cast(MeshBatch*) context;
    meshSlot(batch, index, worker);
}

void meshSlot(MeshBatch* batch, size_t index, uint worker) {
    ChunkSlot slot = batch.graph.chunks.pending()[index];
    const(Graph)* graph = batch.graph;
    const(Chunk)* chunk = graph.chunks.at(slot);
    WorkerMeshes* output = &batch.workers.ptr[worker];
    if (chunk.state == ChunkState.populated && !chunk.voxels.isOpaqueFill(graph.materials()) && output.meshed > 0 && batch.isLate(nowMilliseconds())) {
        output.waiting.append(slot);
    } else if (chunk.state == ChunkState.populated && chunk.voxels.isOpaqueFill(graph.materials())) {
        output.records.append(MeshRecord(slot, graph.chunks.blockOf(slot.slot), cast(uint) output.faces.length, 0, cast(uint) output.details.length, 0, Glow.none, Blended.none, Level.fine));
    } else if (chunk.state == ChunkState.populated) {
        foreach (direction; DIRECTIONS) {
            Maybe!ChunkSlot neighbor = (*graph).chunkNeighborSlot(slot, direction);
            if (neighbor.exists && graph.chunks.at(neighbor.value).state == ChunkState.dropped) {
                output.dropped.append(neighbor.value);
            }
        }
        if (chunk.isResolving || (*graph).isBesideUnsettled(slot) || (index >= batch.playerCount && (*graph).isLightAwaited(slot))) {
            output.waiting.append(slot);
        } else if (graph.chunks.lightAt(slot).isLightable()) {
            meshChunk(batch, *output, chunk, slot);
        }
    }
}

void meshChunk(MeshBatch* batch, ref WorkerMeshes output, const(Chunk)* chunk, ChunkSlot slot) {
    const(Graph)* graph = batch.graph;
    Level level = Level.fine;
    double began = nowMilliseconds();
    output.mesher.gather(*graph, slot);
    if (isAlreadyPutOff(batch, output, chunk)) {
        settleMeshed(batch, output, slot, Meshed(null, Glow.none, Blended.none, Neighborhood.partial), level);
    } else {
        Meshed made = output.mesher.meshGathered(*graph, slot, level);
        output.meshed += 1;
        output.ended = nowMilliseconds();
        double took = output.ended - began;
        output.busyMilliseconds += took;
        if (took > output.slowest.milliseconds) {
            output.slowest = MeshCost(took, cast(uint) made.quads.length, level);
        }
        settleMeshed(batch, output, slot, made, level);
    }
}

bool isAlreadyPutOff(const(MeshBatch)* batch, ref const WorkerMeshes output, const(Chunk)* chunk) {
    return output.mesher.lacking.read != Neighborhood.whole && (chunk.drawn == Drawn.whole || comingAmong(batch, output.mesher.awaited.slice()).exists);
}

void settleMeshed(MeshBatch* batch, ref WorkerMeshes output, ChunkSlot slot, Meshed made, Level level) {
    const(Graph)* graph = batch.graph;
    const(Chunk)* chunk = graph.chunks.at(slot);
    const(Awaited)[] lacked = output.mesher.awaited.slice();
    Maybe!ChunkSlot awaitedComing;
    if (made.read != Neighborhood.whole && chunk.drawn != Drawn.whole) {
        awaitedComing = comingAmong(batch, lacked);
    }
    bool applied = made.read == Neighborhood.whole || (chunk.drawn != Drawn.whole && !awaitedComing.exists);
    if (lacked.length > 0) {
        Registration registration = Registration.meshed;
        if (!applied && chunk.drawn != Drawn.whole) {
            registration = Registration.putOff;
        }
        output.awaiting.append(Awaiting(slot, cast(uint) output.awaited.length, cast(uint) lacked.length, registration));
        output.awaited.appendAll(lacked);
    }
    if (applied) {
        const(Quad)[] meshed = made.quads;
        MeshRecord record = MeshRecord(slot, graph.chunks.blockOf(slot.slot), cast(uint) output.faces.length, cast(uint) meshed.length, cast(uint) output.details.length, 0, made.glow, made.blended, level, made.read, facesDigestOf(meshed), 0, shineOf(meshed));
        output.faces.appendAll(meshed);
        if (batch.zone.holds(slot)) {
            sampleDetails(*graph, slot, meshed, output);
            record.detailCount = record.count;
            record.detailsDigest = detailsDigestOf(output.details.slice()[record.detailOffset .. $]);
        }
        output.records.append(record);
    } else if (chunk.drawn != Drawn.whole) {
        output.putOff.append(PutOff(slot, awaitedComing.value));
        output.unapplied.append(slot);
    } else {
        output.unapplied.append(slot);
    }
}

void sampleDetails(ref const Graph graph, ChunkSlot slot, const(Quad)[] meshed, ref WorkerMeshes output) {
    output.sampler.begin(graph, slot);
    foreach (ref quad; meshed) {
        output.details.append(output.sampler.faceAt(quad.voxel(), quad.axis(), quad.material()));
    }
}
