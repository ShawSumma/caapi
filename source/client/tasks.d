module client.tasks;

import core.atomic : atomicLoad, atomicOp, atomicStore, cas;
import core.stdc.stdlib : calloc;
import base.heap : WorkHeap;
import base.numbers : higherOf;
import base.parallel : ConcurrentQueue, WorkerIndex, WorkerPool;
import base.threads;
import common.node : ChunkSlot;
import common.worldgen.building : Building, BuildingPlan;
import common.worldgen.generation : ChunkParams, GeneratedVoxels, Yield;

enum uint RESERVED_CORES = 1;
enum size_t QUEUE_CAPACITY = 1 << 14;

enum GenKind : ubyte {
    fresh,
    restoring,
    resolving,
}

struct GenRequest {
    ChunkParams params;
    ChunkSlot chunk;
    GenKind kind;
}

struct GenResult {
    GeneratedVoxels generated;
    ChunkSlot chunk;
    GenKind kind;
}

struct BuildingRequest {
    BuildingPlan plan;
    uint slot;
}

struct BuildingResult {
    Building building;
    uint slot;
}

struct TaskQueues {
    WorkHeap!GenRequest generations;
    WorkHeap!BuildingRequest buildings;
    ConcurrentQueue!GenResult finished;
    ConcurrentQueue!BuildingResult made;
    WorkerPool* pool;
    shared uint completed;
    shared uint awaiting;
    shared uint generating;
    shared uint constructing;

    static TaskQueues* make() {
        TaskQueues* queues = cast(TaskQueues*) calloc(1, TaskQueues.sizeof);
        queues.finished = ConcurrentQueue!GenResult.make(QUEUE_CAPACITY);
        queues.made = ConcurrentQueue!BuildingResult.make(QUEUE_CAPACITY);
        return queues;
    }

    bool popGenerated(ref GenResult result) {
        bool popped = finished.pop(result);
        if (popped) {
            atomicOp!"-="(generating, 1);
        }
        return popped;
    }

    bool popBuilt(ref BuildingResult result) {
        bool popped = made.pop(result);
        if (popped) {
            atomicOp!"-="(constructing, 1);
        }
        return popped;
    }

    void announce() {
        atomicOp!"+="(completed, 1);
        static if (THREADED) {
            uint waiting = atomicLoad(awaiting);
            if (waiting != 0) {
                wake(completed);
            }
        }
    }

    void await(uint seen) {
        static if (THREADED) {
            atomicStore(awaiting, 1);
            uint latest = atomicLoad(completed);
            if (latest == seen) {
                waitWhile(completed, seen);
            }
            atomicStore(awaiting, 0);
        } else {
            takeTask(&this, WorkerIndex.main);
        }
    }

    void release() {
        void dropVoxels(ref GenResult result) {
            result.generated.voxels.release();
        }
        void dropBuilding(ref BuildingResult result) {
            result.building.release();
        }
        BuildingRequest building;
        bool took = buildings.pop(building);
        while (took) {
            building.plan.release();
            took = buildings.pop(building);
        }
        GenRequest generation;
        took = generations.pop(generation);
        while (took) {
            generation.params.release();
            took = generations.pop(generation);
        }
        drained!dropVoxels(finished);
        drained!dropBuilding(made);
        generations.release();
        buildings.release();
        finished.release();
        made.release();
    }
}

bool claimRoom(ref shared uint held) {
    uint seen = atomicLoad(held);
    while (seen < QUEUE_CAPACITY && !cas(&held, seen, seen + 1)) {
        seen = atomicLoad(held);
    }
    return seen < QUEUE_CAPACITY;
}

bool takeBuilding(TaskQueues* queues) {
    BuildingRequest building;
    bool took = false;
    if (claimRoom(queues.constructing)) {
        took = queues.buildings.pop(building);
        if (took) {
            makeBuilding(queues, building);
        } else {
            atomicOp!"-="(queues.constructing, 1);
        }
    }
    return took;
}

bool takeGeneration(TaskQueues* queues, uint worker) {
    GenRequest request;
    bool took = false;
    if (claimRoom(queues.generating)) {
        took = queues.generations.pop(request);
        if (took) {
            generate(queues, request, worker);
        } else {
            atomicOp!"-="(queues.generating, 1);
        }
    }
    return took;
}

void drained(alias drop, T)(ref ConcurrentQueue!T queue) {
    T item;
    bool popped = queue.pop(item);
    while (popped) {
        drop(item);
        popped = queue.pop(item);
    }
}

struct JobHelp {
    WorkerPool* pool;
    uint worker;
}

void yieldToJob(void* context) {
    JobHelp* help = cast(JobHelp*) context;
    help.pool.helpWithJob(help.worker);
}

bool takeTask(void* context, uint worker) {
    TaskQueues* queues = cast(TaskQueues*) context;
    bool took = false;
    if (queues.buildings.nearest() <= queues.generations.nearest()) {
        took = takeBuilding(queues);
    }
    if (!took) {
        took = takeGeneration(queues, worker);
    }
    if (!took) {
        took = takeBuilding(queues);
    }
    if (took) {
        queues.announce();
    }
    return took;
}

void makeBuilding(TaskQueues* queues, BuildingRequest building) {
    BuildingResult result = BuildingResult(Building.make(building.plan), building.slot);
    building.plan.release();
    bool accepted = queues.made.push(result);
    assert(accepted);
}

void generate(TaskQueues* queues, GenRequest request, uint worker) {
    JobHelp help = JobHelp(queues.pool, worker);
    bool accepted = queues.finished.push(GenResult(request.params.generateVoxels(Yield(&yieldToJob, &help)), request.chunk, request.kind));
    assert(accepted);
    request.params.release();
}

static if (THREADED) {
    import base.parallel : usableCores;

    uint usableWorkers() {
        return cast(uint) higherOf(cast(long) usableCores() - RESERVED_CORES, 1L);
    }
}
