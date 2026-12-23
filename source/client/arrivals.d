module client.arrivals;

import core.stdc.stdlib : calloc, free;
import base.array : Array;
import base.clock : Deadline, nowMilliseconds;
import base.maybe : Maybe;
import base.parallel : Executor, ParallelJob;
import client.lightpass : beginLight, findAround, isInOpenAir, lapseLight, measureFresh, queueRings, takeRinged;
import client.tasks : GenKind, GenResult;
import common.edits : ChunkEdits, applyEdits;
import common.graph : Graph;
import common.neighbors : awaitedChunk, chunkNeighborSlot, isBorderingVoid, isPredictionContradicted, needsMesh, touchChunksAround;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, Drawn, Glow, Level, Materials, glowOf;
import common.worldgen.generation : ChunkParams, GeneratedVoxels, MaterialPass;
import geometry.cube : DIRECTIONS;

enum size_t LEAST_TIMED_ARRIVALS = 64;

struct IntegrationOutput {
    Array!ChunkSlot restored;
    Array!ChunkSlot holders;
    Array!ChunkSlot changed;
    Array!ChunkSlot exposed;
    Array!ChunkSlot editedDeferred;
    Array!ChunkSlot relaid;
    Array!ChunkSlot ringed;
    Array!ChunkSlot unmeasured;

    void clear() {
        relaid.clear();
        restored.clear();
        holders.clear();
        changed.clear();
        exposed.clear();
        editedDeferred.clear();
    }

    void release() {
        ringed.release();
        unmeasured.release();
        relaid.release();
        restored.release();
        holders.release();
        changed.release();
        exposed.release();
        editedDeferred.release();
    }
}

struct IntegrationJob {
    Graph* graph;
    GenResult* arrivals;
    IntegrationOutput* outputs;
}

enum Resolving : ubyte {
    atOnce,
    queued,
}

struct Integrator {
    Array!GenResult arrivals;
    IntegrationOutput* outputs;
    uint participants;
    Resolving resolving;
    double msPerArrival = 0;

    static Integrator make(uint participants, Resolving resolving) {
        Integrator integrator;
        integrator.participants = participants;
        integrator.resolving = resolving;
        integrator.outputs = cast(IntegrationOutput*) calloc(participants, IntegrationOutput.sizeof);
        return integrator;
    }

    void run(ref Graph graph, Executor executor) {
        size_t count = arrivals.length;
        if (count > 0) {
            double start = nowMilliseconds();
            join(graph, executor);
            if (count >= LEAST_TIMED_ARRIVALS) {
                msPerArrival = (nowMilliseconds() - start) / count;
            }
        }
    }

    double pendingMilliseconds() const {
        return arrivals.length * msPerArrival;
    }

    void join(ref Graph graph, Executor executor) {
        IntegrationJob context = IntegrationJob(&graph, arrivals.ptr, outputs);
        runPass(executor, &storeArrival, &context, arrivals.length);
        runPass(executor, &settleArrival, &context, arrivals.length);
        foreach (worker; 0 .. participants) {
            graph.chunks.restores.appendAll(outputs[worker].restored.slice());
            graph.chunks.changed.appendAll(outputs[worker].changed.slice());
        }
        foreach (worker; 0 .. participants) {
            foreach (relaid; outputs[worker].relaid.slice()) {
                graph.lapseLight(relaid);
                graph.markChanged(relaid);
                graph.markAbsentBeside(relaid);
                graph.touchChunksAround(relaid, outputs[worker].holders);
            }
            foreach (holder; outputs[worker].holders.slice()) {
                graph.markChanged(holder);
            }
            foreach (exposed; outputs[worker].exposed.slice()) {
                if (graph.chunks.at(exposed).hasDeferredMaterials && graph.isBorderingVoid(exposed)) {
                    resolve(graph, exposed);
                }
            }
            foreach (edited; outputs[worker].editedDeferred.slice()) {
                if (graph.chunks.at(edited).hasDeferredMaterials) {
                    resolve(graph, edited);
                }
            }
            outputs[worker].clear();
        }
        foreach (arrival; arrivals.slice()) {
            graph.wakeWaiters(awaitedChunk(arrival.chunk));
            if (arrival.kind == GenKind.resolving) {
                graph.lapseLight(arrival.chunk);
            }
        }
        runPass(executor, &judgeArrival, &context, arrivals.length);
        foreach (worker; 0 .. participants) {
            foreach (fresh; outputs[worker].unmeasured.slice()) {
                graph.measureFresh(fresh);
            }
            graph.queueRings(outputs[worker].ringed.slice());
            outputs[worker].unmeasured.clear();
            outputs[worker].ringed.clear();
        }
        arrivals.clear();
    }

    void resolve(ref Graph graph, ChunkSlot chunk) {
        final switch (resolving) {
            case Resolving.atOnce:
                graph.resolveMaterials(chunk);
                break;
            case Resolving.queued:
                if (!graph.chunks.at(chunk).isResolving) {
                    graph.chunks.existing(chunk).markResolving();
                    graph.chunks.resolves.append(chunk);
                }
                break;
        }
    }

    void release() {
        foreach (arrival; arrivals.slice()) {
            arrival.generated.voxels.release();
        }
        foreach (worker; 0 .. participants) {
            outputs[worker].release();
        }
        free(outputs);
        outputs = null;
        arrivals.release();
    }
}

void runPass(Executor executor, void function(void* context, size_t item, uint worker) pass, IntegrationJob* context, size_t count) {
    ParallelJob job = ParallelJob(pass, context, Deadline.init, count);
    executor.run(&job);
}

void storeArrival(void* context, size_t item, uint worker) {
    IntegrationJob* job = cast(IntegrationJob*) context;
    GenResult arrival = job.arrivals[item];
    Chunk* chunk = job.graph.chunks.existing(arrival.chunk);
    if (arrival.kind == GenKind.resolving) {
        chunk.releaseVoxels();
        chunk.unmarkResolving();
    }
    if (chunk.isLayered) {
        job.outputs[worker].relaid.append(arrival.chunk);
    }
    Edited edited = install(*job.graph, arrival.chunk, chunk, arrival.generated);
    if (edited == Edited.edited && chunk.hasDeferredMaterials) {
        job.outputs[worker].editedDeferred.append(arrival.chunk);
    }
    chunk.state = ChunkState.populated;
    if (arrival.kind == GenKind.fresh) {
        beginLight(*job.graph, arrival.chunk);
    }
}

void judgeArrival(void* context, size_t item, uint worker) {
    IntegrationJob* job = cast(IntegrationJob*) context;
    GenResult arrival = job.arrivals[item];
    if (arrival.kind == GenKind.fresh) {
        if (takeRinged(*job.graph, arrival.chunk)) {
            job.outputs[worker].ringed.append(arrival.chunk);
        }
        if (!isInOpenAir(*job.graph, arrival.chunk)) {
            job.outputs[worker].unmeasured.append(arrival.chunk);
        }
    }
}

enum Edited : ubyte {
    untouched,
    edited,
}

Edited install(ref Graph graph, ChunkSlot at, Chunk* chunk, GeneratedVoxels generated) {
    chunk.voxels = generated.voxels;
    chunk.materials = generated.materials;
    chunk.unmarkLayered();
    ChunkEdits* edits = graph.edits.chunks.find(ChunkId(graph.idAt(at.slot), at.corner));
    Edited edited = Edited.untouched;
    if (edits !is null) {
        applyEdits(*edits, chunk, graph.layout.dimension);
        edited = Edited.edited;
    }
    chunk.glow = glowOf(graph.materials(), chunk.voxels, graph.layout.dimension);
    return edited;
}

void settleArrival(void* context, size_t item, uint worker) {
    IntegrationJob* job = cast(IntegrationJob*) context;
    settle(*job.graph, job.arrivals[item], job.outputs[worker]);
}

void settle(ref Graph graph, GenResult arrival, ref IntegrationOutput output) {
    const(Chunk)* chunk = graph.chunks.at(arrival.chunk);
    if (arrival.kind == GenKind.fresh || arrival.kind == GenKind.resolving || graph.chunks.existing(arrival.chunk).takeRemesh()) {
        queueMesh(graph, arrival.chunk, output);
    }
    if (arrival.kind == GenKind.fresh) {
        graph.findAround(arrival.chunk, output.ringed);
        if ((*chunk).isPredictionContradicted()) {
            graph.touchChunksAround(arrival.chunk, output.holders);
        }
    }
    if (chunk.hasDeferredMaterials && graph.isBorderingVoid(arrival.chunk)) {
        output.exposed.append(arrival.chunk);
    }
    foreach (direction; DIRECTIONS) {
        Maybe!ChunkSlot neighbor = graph.chunkNeighborSlot(arrival.chunk, direction);
        if (neighbor.exists && graph.chunks.has(neighbor.value.slot)) {
            Chunk* other = graph.chunks.existing(neighbor.value);
            bool restored = false;
            if (arrival.kind == GenKind.fresh) {
                restored = other.casState(ChunkState.dropped, ChunkState.generating);
            }
            if (restored) {
                other.markRemesh();
                output.restored.append(neighbor.value);
            } else {
                ChunkState state = other.loadState();
                if (state == ChunkState.populated) {
                    if ((other.voxels.isUniform() && other.drawn != Drawn.partial && other.drawn != Drawn.whole) || (arrival.kind == GenKind.fresh && other.drawn == Drawn.none) || arrival.kind == GenKind.resolving) {
                        queueMesh(graph, neighbor.value, output);
                    }
                    if (other.hasDeferredMaterials && graph.isBorderingVoid(neighbor.value)) {
                        output.exposed.append(neighbor.value);
                    }
                } else if (arrival.kind == GenKind.resolving && (state == ChunkState.dropped || state == ChunkState.generating)) {
                    other.markRemesh();
                }
            }
        }
    }
}

void queueMesh(ref Graph graph, ChunkSlot target, ref IntegrationOutput output) {
    if (graph.needsMesh(target)) {
        bool claimed = graph.chunks.existing(target).claimQueued();
        if (claimed) {
            output.changed.append(target);
        }
    }
}

void generateNow(ref Graph graph, ChunkSlot chunk) {
    if (graph.chunks.at(chunk).state == ChunkState.fresh) {
        ChunkParams params = ChunkParams.make(graph.view, chunk.slot, chunk.corner);
        graph.chunks.writable(chunk).predicted = params.predictOccupancy();
        graph.populateChunk(chunk, params.generateVoxels(), GenKind.fresh);
    }
}

void populateChunk(ref Graph graph, ChunkSlot chunk, GeneratedVoxels generated, GenKind kind) {
    Integrator integrator = Integrator.make(1, Resolving.atOnce);
    integrator.arrivals.append(GenResult(generated, chunk, kind));
    integrator.run(graph, Executor(null));
    integrator.release();
}

void resolveIfExposed(ref Graph graph, ChunkSlot chunk) {
    if (graph.chunks.at(chunk).hasDeferredMaterials && graph.isBorderingVoid(chunk)) {
        graph.resolveMaterials(chunk);
    }
}

void resolveMaterials(ref Graph graph, ChunkSlot chunk) {
    ChunkParams params = ChunkParams.make(graph.view, chunk.slot, chunk.corner);
    params.materials = MaterialPass.resolving;
    GeneratedVoxels generated = params.generateVoxels();
    Chunk* target = graph.chunks.existing(chunk);
    target.releaseVoxels();
    generated.materials = Materials.resolved;
    install(graph, chunk, target, generated);
    graph.lapseLight(chunk);
    graph.markChanged(chunk);
    foreach (direction; DIRECTIONS) {
        Maybe!ChunkSlot neighbor = graph.chunkNeighborSlot(chunk, direction);
        if (neighbor.exists && graph.chunks.at(neighbor.value).state == ChunkState.populated) {
            graph.markChanged(neighbor.value);
        }
    }
    graph.markAbsentBeside(chunk);
    graph.wakeWaiters(awaitedChunk(chunk));
}

void markAbsentBeside(ref Graph graph, ChunkSlot chunk) {
    foreach (direction; DIRECTIONS) {
        Maybe!ChunkSlot neighbor = graph.chunkNeighborSlot(chunk, direction);
        if (neighbor.exists && (graph.chunks.at(neighbor.value).state == ChunkState.dropped || graph.chunks.at(neighbor.value).state == ChunkState.generating)) {
            graph.chunks.existing(neighbor.value).markRemesh();
        }
    }
}
