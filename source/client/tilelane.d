module client.tilelane;

import base.array : Array;
import base.clock : Deadline, nowMilliseconds;
import base.hashmap : HashMap;
import base.numbers : higherOf, lowerOf;
import base.parallel : Executor, ParallelJob;
import client.tilepaint : Burial, Census, Heft, TileOutput, TilePainter, TileSpan, TileTask;
import client.tiles : KindTally, PaintTally, TileHost, addTally, paintedAs;
import common.graph : Graph, NodeId;
import common.view : Foresight, GraphView, ThreadViews, ViewSet;
import common.worldgen.store : TileKey;
import geometry.honeycomb : Face;

enum size_t EDGES_TOGETHER = 8;
enum uint NEVER_PAINTED = uint.max;

enum Progress : ubyte {
    idle,
    running,
    joining,
    done,
    merging,
}

bool isRunning(Progress progress) {
    return progress == Progress.running || progress == Progress.joining;
}

enum Viewing : ubyte {
    perWorker,
    owning,
}

Viewing viewingOf(Executor executor) {
    if (executor.workers > 1) {
        return Viewing.perWorker;
    } else {
        return Viewing.owning;
    }
}

GraphView* viewFor(Viewing viewing, ref Graph graph, ref ThreadViews views, uint worker) {
    final switch (viewing) {
        case Viewing.perWorker:
            return &views[worker];
        case Viewing.owning:
            return &graph.view();
    }
}

struct Busy {
    double ms = 0;
    double endedMs = 0;
    double slowestMs = 0;

    void add(double began) {
        endedMs = nowMilliseconds();
        ms += endedMs - began;
        slowestMs = higherOf(slowestMs, endedMs - began);
    }
}

void restart(ref Array!Busy busy, uint workers, double now) {
    busy.clear();
    foreach (_; 0 .. workers) {
        busy.append(Busy(0, now, 0));
    }
}

struct TileGroup {
    uint start;
    uint count;
}

struct TaskOutput {
    uint host;
    uint output;
}

struct Covering {
    uint slot;
    Burial burial;
    uint needs;
    uint leans;
}

struct LaneJob {
    PaintLane* lane;
    Graph* graph;
    TileHost** hosts;
    Viewing viewing;
}

struct PaintLane {
    Array!TilePainter painters;
    Array!TileTask tasks;
    Array!Face paths;
    Array!TaskOutput outputOf;
    Array!uint groundTasks;
    Array!uint edgeTasks;
    Array!uint order;
    Array!TileGroup groups;
    Array!Covering covered;
    Array!Busy busy;
    HashMap!(TileKey, uint) taskOf;
    ThreadViews views;
    LaneJob context;
    ParallelJob job;
    Progress progress;
    double began = 0;
    size_t mergeHead;
    size_t mergeCount;
    size_t mergedWhole;

    bool isIdle() const {
        return progress == Progress.idle;
    }

    bool isMerged() const {
        return mergeHead == mergeCount;
    }

    uint add(TileTask task, const(Face)[] path, Heft heft) {
        uint index = cast(uint) tasks.length;
        taskOf.insert(task.key, index);
        final switch (heft) {
            case Heft.heavy:
                order.append(index);
                break;
            case Heft.light:
                final switch (task.span) {
                    case TileSpan.ground:
                    case TileSpan.foot:
                        groundTasks.append(index);
                        break;
                    case TileSpan.edge:
                    case TileSpan.crown:
                        edgeTasks.append(index);
                        break;
                }
                break;
        }
        task.pathStart = cast(uint) paths.length;
        task.pathLength = cast(uint) path.length;
        tasks.append(task);
        paths.appendAll(path);
        return index;
    }

    void group() {
        order.appendAll(groundTasks.slice());
        foreach (place; 0 .. order.length) {
            groups.append(TileGroup(cast(uint) place, 1));
        }
        size_t place = order.length;
        order.appendAll(edgeTasks.slice());
        while (place < order.length) {
            size_t count = lowerOf(EDGES_TOGETHER, order.length - place);
            groups.append(TileGroup(cast(uint) place, cast(uint) count));
            place += count;
        }
    }

    void prepare(ref Graph target, TileHost** hosts, Executor executor, ViewSet set, Census census, Deadline deadline) {
        while (painters.length < executor.workers) {
            painters.append(TilePainter.init);
        }
        foreach (ref painter; painters.slice()) {
            painter.clear();
            painter.probes.clear();
            painter.census = census;
        }
        context = LaneJob(&this, &target, hosts, viewingOf(executor));
        if (context.viewing == Viewing.perWorker) {
            views.begin(target, set, executor.workers, Foresight.provisional);
        }
        job = ParallelJob(&runTask, &context, deadline, tasks.length);
        began = nowMilliseconds();
        busy.restart(executor.workers, began);
    }

    void groupJob() {
        group();
        job.run = &runGroup;
        job.count = groups.length;
    }

    void beginMerge(ref Graph target, size_t painted) {
        if (context.viewing == Viewing.perWorker) {
            views.finish(target);
        }
        outputOf.resize(painted);
        foreach (index, ref painter; painters.slice()) {
            foreach (outputIndex, output; painter.outputs.slice()) {
                outputOf.ptr[output.task] = TaskOutput(cast(uint) index, cast(uint) outputIndex);
            }
        }
        mergeHead = 0;
        mergeCount = painted;
        mergedWhole = painted;
    }

    const(Face)[] pathOf(ref const TileTask task) const {
        return paths.ptr[task.pathStart .. task.pathStart + task.pathLength];
    }

    void settleLeans(size_t paintedBefore) {
        foreach (ref entry; covered.slice()) {
            if (entry.leans > paintedBefore) {
                entry.needs = NEVER_PAINTED;
            }
            entry.leans = 0;
        }
    }

    void clearTasks() {
        tasks.clear();
        groundTasks.clear();
        edgeTasks.clear();
        order.clear();
        groups.clear();
        paths.clear();
        taskOf.clear();
    }

    void release() {
        foreach (ref painter; painters.slice()) {
            painter.release();
        }
        painters.release();
        tasks.release();
        paths.release();
        outputOf.release();
        groundTasks.release();
        edgeTasks.release();
        order.release();
        groups.release();
        covered.release();
        busy.release();
        taskOf.release();
        views.release();
    }
}

void runGroup(void* context, size_t index, uint worker) {
    LaneJob* job = cast(LaneJob*) context;
    TileGroup group = job.lane.groups.ptr[index];
    foreach (task; job.lane.order.ptr[group.start .. group.start + group.count]) {
        runTask(context, task, worker);
    }
}

void runTask(void* context, size_t index, uint worker) {
    LaneJob* job = cast(LaneJob*) context;
    double began = nowMilliseconds();
    TileHost* host = job.hosts[worker];
    const(TileOutput)* output = runOn(*job, host, cast(uint) index, worker, viewFor(job.viewing, *job.graph, job.lane.views, worker));
    Busy* busy = &job.lane.busy.ptr[worker];
    busy.add(began);
    PaintTally* tally = &host.tallies[paintedAs(job.lane.tasks.ptr[index].span, *output)];
    tally.tiles += 1;
    tally.ms += busy.endedMs - began;
    host.kinds.addTally(KindTally(job.graph.horospheres.tagOf(job.lane.tasks.ptr[index].horosphere), job.lane.tasks.ptr[index].span, 1, busy.endedMs - began, busy.endedMs - began));
}

const(TileOutput)* runOn(ref LaneJob job, TileHost* host, uint index, uint worker, GraphView* view) {
    const(TileTask)* task = &job.lane.tasks.ptr[index];
    host.painter = &job.lane.painters.ptr[worker];
    host.run(*job.graph, view, *task, job.lane.pathOf(*task), index);
    return &host.painter.outputs.ptr[host.painter.outputs.length - 1];
}
