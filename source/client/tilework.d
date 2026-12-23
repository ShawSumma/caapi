module client.tilework;

import core.stdc.stdlib : free;
import base.array : Array;
import base.clock : Allowance, Deadline, PhaseTimes, nowMilliseconds;
import base.hashmap : HashMap, Present;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, higherOf, lowerOf;
import base.parallel : Executor, ParallelJob, Rank;
import client.calls : TileCalls;
import client.hosting : MESSAGE_CAPACITY;
import client.plugins : Worlds;
import client.tilepaint : BrushOutput, Burial, Census, FootprintCount, Heft, LineOutput, PlanEnd, PlanResult, StopKind, TaskEnd, TileOutput, TilePainter, TilePass, TileSpan, TileTask, slotAlong;
import client.tiles : Busy, PaintTally, TileHost, makeTileHost, paintedAs;
import common.graph : Exposure, Graph, NodeId, Overlap, Quiet;
import common.traversal : PAINT_MILLISECONDS;
import common.view : Foresight, GraphView, ThreadViews, ViewSet;
import common.worldgen.blueprint : Blueprint, Brush, LineEdge, LineSpec, PLACER, PaintOwner, RouteStop, Routing, edgeOf;
import common.worldgen.horospheres : HorosphereId, ROOT, madeReal;
import common.worldgen.measure : ensureMeasured, storeMeasure;
import common.worldgen.store : AheadPass, AheadStart, NodeMark, NodeStructure, TileKey, edgeBit;
import common.worldgen.structure : EDGE_NODES, LineTouch, SiteFrame, addPendingTouch;
import geometry.honeycomb : Face;

enum double INITIAL_MS_PER_TASK = PAINT_MILLISECONDS / 256;
enum double TILE_TASK_LEAST = 64;
enum double TILE_TASK_MOST = 4096;
enum uint PLAN_ROUNDS = 4;
enum double INITIAL_TASKS_PER_CANDIDATE = 4;
enum double LEAST_TASKS_PER_CANDIDATE = 0.25;
enum double PLAN_MARGIN = 1.5;
enum double LEAST_PLANNED = 16;
enum double MERGE_SLICE_MILLISECONDS = 1.0;
enum size_t EDGES_TOGETHER = 8;

enum AheadStage : ubyte {
    planning,
    painting,
}

enum Progress : ubyte {
    idle,
    running,
    done,
    merging,
}

enum Asking : ubyte {
    soon,
    first,
    covering,
}

enum Blocking : ubyte {
    paintedHere,
    deferred,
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

struct TileGroup {
    uint start;
    uint count;
}

struct TileJob {
    Graph* graph;
    TileHost** hosts;
    const(TileTask)* tasks;
    const(Face)* paths;
    const(uint)* candidates;
    const(uint)[] order;
    const(TileGroup)[] groups;
    Viewing viewing;
    ThreadViews* views;

    GraphView* viewOf(uint worker) {
        final switch (viewing) {
            case Viewing.perWorker:
                return &(*views)[worker];
            case Viewing.owning:
                return &graph.view();
        }
    }
}

void runTileGroup(void* context, size_t index, uint worker) {
    TileJob* job = cast(TileJob*) context;
    TileGroup group = job.groups[index];
    foreach (task; job.order[group.start .. group.start + group.count]) {
        runTileTask(context, task, worker);
    }
}

void runTileTask(void* context, size_t index, uint worker) {
    TileJob* job = cast(TileJob*) context;
    const(TileTask)* task = &job.tasks[index];
    double began = nowMilliseconds();
    TileHost* host = job.hosts[worker];
    host.run(*job.graph, job.viewOf(worker), *task, job.paths[task.pathStart .. task.pathStart + task.pathLength], cast(uint) index);
    noteBusy(host.paintBusy, began);
    TileOutput* output = &host.painter.outputs.ptr[host.painter.outputs.length - 1];
    PaintTally* tally = &host.tallies[paintedAs(task.span, *output)];
    tally.tiles += 1;
    tally.ms += host.paintBusy.endedMs - began;
}

void planCandidateTask(void* context, size_t index, uint worker) {
    TileJob* job = cast(TileJob*) context;
    double began = nowMilliseconds();
    job.hosts[worker].planCandidate(*job.graph, job.viewOf(worker), job.candidates[index], cast(uint) index);
    noteBusy(job.hosts[worker].planBusy, began);
}

void noteBusy(ref Busy busy, double began) {
    busy.endedMs = nowMilliseconds();
    busy.ms += busy.endedMs - began;
    busy.slowestMs = higherOf(busy.slowestMs, busy.endedMs - began);
}

Busy* busyOf(TileHost* host, AheadStage stage) {
    final switch (stage) {
        case AheadStage.planning:
            return &host.planBusy;
        case AheadStage.painting:
            return &host.paintBusy;
    }
}

struct AheadTally {
    PhaseTimes[AheadStage.max + 1] open;
    PhaseTimes[AheadStage.max + 1] unclaimed;
    double[AheadStage.max + 1] busyMs = 0;
    double[AheadStage.max + 1] tailMs = 0;
    PhaseTimes[AheadStage.max + 1] slowest;
    ulong[AheadStage.max + 1] items;
}

struct TaskOutput {
    uint host;
    uint output;
}

struct TileWork {
    Array!(TileHost*) hosts;
    Array!TileTask tasks;
    Array!Face paths;
    Array!TaskOutput outputOf;
    Array!uint lineIndices;
    Array!uint lineFills;
    Array!uint brushOrder;
    Array!uint covered;
    Array!uint coveredNeeds;
    Array!uint planning;
    Array!uint blocked;
    Array!uint groundTasks;
    Array!uint edgeTasks;
    Array!uint order;
    Array!TileGroup groups;
    HashMap!(TileKey, uint) taskOf;
    HashMap!(LineEdge, Present) usedEdges;
    Array!NodeId askedSoon;
    Array!NodeId askedFirst;
    Array!NodeId askedCovering;
    Array!NodeId askedRestoring;
    HashMap!(NodeId, Asking) asked;
    size_t soonHead;
    size_t firstHead;
    size_t coveringHead;
    size_t restoringHead;
    size_t mergeHead;
    size_t mergeCount;
    size_t mergedWhole;
    ThreadViews planViews;
    ThreadViews paintViews;
    const(TileCalls)* calls;
    TileJob planContext;
    ParallelJob planJob;
    TileJob paintContext;
    ParallelJob paintJob;
    Viewing viewing;
    Progress[AheadStage.max + 1] progress;
    AheadTally tally;
    double[AheadStage.max + 1] stageBegan = 0;
    Burial burial;
    Burial planned;
    Burial painted;
    Maybe!double aheadAllowance;
    double msPerTask = INITIAL_MS_PER_TASK;
    double tasksPerCandidate = INITIAL_TASKS_PER_CANDIDATE;
    uint preparedTiles;
    uint fallbackTiles;
    uint repaintedTiles;
    uint replannedCandidates;
    char[MESSAGE_CAPACITY] failure = 0;
    const(Worlds)* worlds;
    Census census;
    FootprintCount footprint;

    bool hasFailed() const {
        return failure[0] != 0;
    }

    void ensureHosts(uint workers) {
        while (hosts.length < workers) {
            hosts.append(makeTileHost(calls, worlds));
        }
    }

    size_t taskBudget(Allowance allowance) const {
        if (allowance.tasks.exists) {
            return allowance.tasks.value;
        } else {
            return cast(size_t) clamped(allowance.milliseconds / msPerTask, TILE_TASK_LEAST, TILE_TASK_MOST);
        }
    }

    size_t candidatesFor(size_t room) const {
        return cast(size_t) higherOf(PLAN_MARGIN * room / higherOf(tasksPerCandidate, LEAST_TASKS_PER_CANDIDATE), LEAST_PLANNED);
    }

    void planTasks(ref Graph target, const(uint)[] candidates, Executor executor, size_t budget, Deadline deadline) {
        ensureHosts(executor.workers);
        covered.clear();
        coveredNeeds.clear();
        planning.clear();
        size_t next = 0;
        uint round = 0;
        while (!hasFailed && (planning.length > 0 || next < candidates.length) && round < PLAN_ROUNDS && tasks.length < budget && !deadline.hasPassed(nowMilliseconds())) {
            size_t taken = lowerOf(candidatesFor(budget - tasks.length), candidates.length - next);
            foreach (slot; candidates[next .. next + taken]) {
                takeCandidate(target, slot);
            }
            next += taken;
            size_t made = planCandidates(target, executor, deadline);
            takePlans(target, budget);
            planning.clear();
            if (made > 0) {
                planning.appendAll(blocked.slice());
            }
            round += 1;
        }
        preparedTiles += cast(uint) tasks.length;
    }

    void learnPace(double start, size_t painted) {
        if (painted >= TILE_TASK_LEAST) {
            msPerTask = (nowMilliseconds() - start) / painted;
        }
    }

    bool isPipelined(ref const Graph target, Executor executor) const {
        return target.overlap == Overlap.pipelined && executor.workers > 1;
    }

    bool isSettled() const {
        return progress[AheadStage.planning] == Progress.idle && progress[AheadStage.painting] == Progress.idle;
    }

    bool isRunning() const {
        return progress[AheadStage.planning] == Progress.running || progress[AheadStage.painting] == Progress.running;
    }

    ParallelJob* jobOf(AheadStage stage) return {
        final switch (stage) {
            case AheadStage.planning:
                return &planJob;
            case AheadStage.painting:
                return &paintJob;
        }
    }

    void request(ref Graph target, const(uint)[] candidates, Asking asking) {
        foreach (slot; candidates) {
            NodeId id = target.idAt(slot);
            const(Asking)* known = asked.find(id);
            if (known is null || (*known != Asking.covering && asking == Asking.covering)) {
                asked.insert(id, asking);
                final switch (asking) {
                    case Asking.soon:
                        askedSoon.append(id);
                        break;
                    case Asking.first:
                        askedFirst.append(id);
                        break;
                    case Asking.covering:
                        askedCovering.append(id);
                        break;
                }
            }
        }
    }

    void takeAsked(ref Graph target, ref Array!NodeId queue, ref size_t head, size_t limit) {
        while (head < queue.length && planning.length < limit) {
            NodeId id = queue.ptr[head];
            head += 1;
            asked.remove(id);
            MaybeIndex!uint slot = target.slotOf(id);
            if (slot.exists && !target.isFinished(slot.value) && !target.structures.at(slot.value).isPainted) {
                takeCandidate(target, slot.value);
            }
        }
        if (head == queue.length) {
            queue.clear();
            head = 0;
        }
    }

    void takeCandidate(ref Graph target, uint slot) {
        NodeStructure* node = &target.structures.at(slot);
        if (node.isLapsed) {
            node.marks.clear(NodeMark.lapsed);
            node.marks.clear(NodeMark.covered);
        }
        planning.append(slot);
    }

    void requestRestoring(ref Graph target, uint slot) {
        target.structures.at(slot).marks.set(NodeMark.restoring);
        askedRestoring.append(target.idAt(slot));
    }

    void takeRestoring(ref Graph target, size_t limit) {
        while (restoringHead < askedRestoring.length && planning.length < limit) {
            MaybeIndex!uint slot = target.slotOf(askedRestoring.ptr[restoringHead]);
            restoringHead += 1;
            if (slot.exists && target.structures.at(slot.value).isRestoring) {
                if (target.structures.at(slot.value).isBuildingQueued) {
                    planning.append(slot.value);
                } else {
                    target.structures.at(slot.value).marks.clear(NodeMark.restoring);
                }
            }
        }
        if (restoringHead == askedRestoring.length) {
            askedRestoring.clear();
            restoringHead = 0;
        }
    }

    void askAgain(ref Graph target, uint slot, Burial judging) {
        if (target.structures.at(slot).isRestoring) {
            requestRestoring(target, slot);
        } else {
            request(target, (&slot)[0 .. 1], askingAgain(judging));
        }
    }

    void forgetAsked() {
        askedSoon.clear();
        askedFirst.clear();
        askedCovering.clear();
        asked.clear();
        soonHead = 0;
        firstHead = 0;
        coveringHead = 0;
    }

    void beginStage(AheadStage stage) {
        progress[stage] = Progress.running;
        stageBegan[stage] = nowMilliseconds();
        foreach (host; hosts.slice()) {
            *busyOf(host, stage) = Busy(0, stageBegan[stage], 0);
        }
    }

    void tallyStage(AheadStage stage, size_t items) {
        double ended = stageBegan[stage];
        double slowest = 0;
        foreach (host; hosts.slice()) {
            const(Busy)* busy = busyOf(host, stage);
            ended = higherOf(ended, busy.endedMs);
            slowest = higherOf(slowest, busy.slowestMs);
            tally.busyMs[stage] += busy.ms;
        }
        foreach (host; hosts.slice()) {
            tally.tailMs[stage] += ended - busyOf(host, stage).endedMs;
        }
        tally.slowest[stage].add(slowest);
        tally.open[stage].add(ended - stageBegan[stage]);
        tally.unclaimed[stage].add(nowMilliseconds() - ended);
        tally.items[stage] += items;
    }

    void harvestStage(Executor executor, AheadStage stage) {
        if (progress[stage] == Progress.running && executor.harvest(jobOf(stage))) {
            tallyStage(stage, itemsOf(stage));
            progress[stage] = Progress.done;
        }
    }

    void awaitStage(Executor executor, AheadStage stage) {
        if (progress[stage] == Progress.running) {
            executor.await(jobOf(stage));
            progress[stage] = Progress.done;
        }
    }

    void mergeDone(ref Graph target, Executor executor, Deadline deadline) {
        if (!isRunning()) {
            if (progress[AheadStage.painting] != Progress.idle) {
                finishPainting(target, deadline);
            }
            if (progress[AheadStage.painting] == Progress.idle && progress[AheadStage.planning] == Progress.done && !deadline.isOverdue(nowMilliseconds())) {
                finishPlanning(target, executor);
            }
        }
    }

    void pump(ref Graph target, Executor executor) {
        harvestStage(executor, AheadStage.planning);
        harvestStage(executor, AheadStage.painting);
        mergeDone(target, executor, Deadline.at(nowMilliseconds() + MERGE_SLICE_MILLISECONDS));
        if (progress[AheadStage.planning] == Progress.idle && progress[AheadStage.painting] != Progress.merging && !hasFailed && target.quiet == Quiet.flowing) {
            startPlanning(target, executor);
        }
    }

    void settle(ref Graph target, Executor executor) {
        while (!isSettled()) {
            awaitStage(executor, AheadStage.planning);
            awaitStage(executor, AheadStage.painting);
            mergeDone(target, executor, Deadline.init);
        }
    }

    void startPlanning(ref Graph target, Executor executor) {
        ensureHosts(executor.workers);
        planning.clear();
        size_t limit = candidatesFor(cast(size_t) TILE_TASK_MOST);
        takeRestoring(target, limit);
        takeAsked(target, askedCovering, coveringHead, limit);
        planned = Burial.ignored;
        if (planning.length == 0) {
            planned = Burial.judged;
            takeAsked(target, askedFirst, firstHead, limit);
            takeAsked(target, askedSoon, soonHead, limit);
        }
        if (planning.length > 0) {
            burial = planned;
            preparePlanning(target, executor, Deadline.init);
            burial = Burial.judged;
            planJob.rank = Rank.background;
            beginStage(AheadStage.planning);
            executor.start(&planJob);
        }
    }

    Asking askingAgain(Burial judging) const {
        final switch (judging) {
            case Burial.judged:
                return Asking.first;
            case Burial.ignored:
                return Asking.covering;
        }
    }

    void finishPlanning(ref Graph target, Executor executor) {
        covered.clear();
        coveredNeeds.clear();
        collectPlanning(target);
        size_t taken = takePlans(target, cast(size_t) TILE_TASK_MOST);
        foreach (slot; blocked.slice()) {
            askAgain(target, slot, planned);
        }
        foreach (slot; planning.slice()[taken .. $]) {
            if (target.structures.at(slot).isRestoring) {
                requestRestoring(target, slot);
            }
        }
        planning.clear();
        preparedTiles += cast(uint) tasks.length;
        if (tasks.length > 0 && !hasFailed) {
            painted = planned;
            beginTasks(target, executor, Deadline.init);
            groupTasks();
            paintContext.order = order.slice();
            paintContext.groups = groups.slice();
            paintJob.run = &runTileGroup;
            paintJob.count = groups.length;
            paintJob.rank = Rank.background;
            beginStage(AheadStage.painting);
            executor.start(&paintJob);
        } else {
            clearTasks();
            markCovered(target, 0);
        }
        progress[AheadStage.planning] = Progress.idle;
    }

    void groupTasks() {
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

    size_t itemsOf(AheadStage stage) const {
        final switch (stage) {
            case AheadStage.planning:
                return planning.length;
            case AheadStage.painting:
                return tasks.length;
        }
    }

    void finishPainting(ref Graph target, Deadline deadline) {
        if (progress[AheadStage.painting] == Progress.done) {
            beginMerge(target, tasks.length);
            progress[AheadStage.painting] = Progress.merging;
        }
        mergeTasks(target, Blocking.deferred, deadline);
        if (isMerged) {
            clearTasks();
            markCovered(target, mergedWhole);
            foreach (index, slot; covered.slice()) {
                if (coveredNeeds.ptr[index] > mergedWhole) {
                    askAgain(target, slot, painted);
                }
            }
            progress[AheadStage.painting] = Progress.idle;
        }
    }

    AheadStart paintAhead(ref Graph target, const(uint)[] candidates, Executor executor, Allowance allowance) {
        if (isPipelined(target, executor)) {
            request(target, candidates, Asking.soon);
            pump(target, executor);
        } else {
            settle(target, executor);
            Deadline deadline = paintDeadline(nowMilliseconds(), allowance);
            double start = nowMilliseconds();
            planTasks(target, candidates, executor, taskBudget(allowance), deadline);
            size_t painted = runTasks(target, executor, deadline, Blocking.deferred);
            markCovered(target, painted);
            learnPace(start, painted);
        }
        return AheadStart.painting;
    }

    void coverAll(ref Graph target, const(uint)[] slots, Executor executor, Deadline deadline) {
        if (isPipelined(target, executor)) {
            request(target, slots, Asking.covering);
            pump(target, executor);
        } else {
            settle(target, executor);
            burial = Burial.ignored;
            planTasks(target, slots, executor, cast(size_t) TILE_TASK_MOST, deadline);
            burial = Burial.judged;
            size_t painted = runTasks(target, executor, deadline, Blocking.deferred);
            markCovered(target, painted);
        }
    }

    AheadStart startAhead(ref Graph target, const(uint)[] candidates, Executor executor, Allowance allowance) {
        if (isPipelined(target, executor)) {
            request(target, candidates, Asking.soon);
            pump(target, executor);
            return AheadStart.none;
        } else {
            settle(target, executor);
            Deadline deadline = paintDeadline(nowMilliseconds(), allowance);
            planTasks(target, candidates, executor, taskBudget(allowance), deadline);
            if (tasks.length > 0 && !hasFailed) {
                aheadAllowance = Maybe!double.init;
                if (!allowance.tasks.exists) {
                    aheadAllowance = Maybe!double.of(allowance.milliseconds);
                }
                beginTasks(target, executor, Deadline.at(double.infinity));
                executor.start(&paintJob);
                progress[AheadStage.painting] = Progress.running;
                return AheadStart.painting;
            } else {
                clearTasks();
                markCovered(target, 0);
                return AheadStart.none;
            }
        }
    }

    AheadPass finishAhead(ref Graph target, Executor executor) {
        if (isPipelined(target, executor)) {
            pump(target, executor);
            return AheadPass.none;
        } else if (progress[AheadStage.planning] != Progress.idle || progress[AheadStage.painting] == Progress.merging) {
            settle(target, executor);
            return AheadPass.finished;
        } else if (progress[AheadStage.painting] != Progress.idle) {
            progress[AheadStage.painting] = Progress.idle;
            if (!aheadAllowance.exists) {
                executor.join(&paintJob);
            } else if (executor.workers > 1) {
                executor.joinClaimed(&paintJob);
            } else {
                paintJob.deadline = Deadline.at(nowMilliseconds() + aheadAllowance.value);
                executor.join(&paintJob);
            }
            size_t painted = endTasks(target, paintJob.count, Blocking.deferred);
            clearTasks();
            markCovered(target, painted);
            return AheadPass.finished;
        } else {
            return AheadPass.none;
        }
    }

    Deadline paintDeadline(double start, Allowance allowance) const {
        if (allowance.tasks.exists) {
            return Deadline.init;
        } else {
            return Deadline.at(start + allowance.milliseconds);
        }
    }

    size_t takePlans(ref Graph target, size_t budget) {
        size_t before = tasks.length;
        blocked.clear();
        size_t index = 0;
        while (index < planJob.count && tasks.length < budget) {
            const(TileHost)* host = hosts.ptr[outputOf.ptr[index].host];
            PlanResult result = host.plan.results.ptr[outputOf.ptr[index].output];
            if (result.end == PlanEnd.blocked) {
                replannedCandidates += 1;
                blocked.append(planning.ptr[index]);
            } else if (result.end == PlanEnd.buried) {
                target.bury(planning.ptr[index]);
            } else {
                uint needs = 0;
                foreach (tile; host.plan.tiles.ptr[result.tileStart .. result.tileStart + result.tileCount]) {
                    MaybeIndex!uint task = addTask(target, tile.key, tile.start, host.plan.paths.ptr[tile.pathStart .. tile.pathStart + tile.pathLength], tile.horosphere, tile.site, tile.segment, tile.span, tile.heft);
                    if (task.exists) {
                        needs = higherOf(needs, task.value + 1);
                    }
                }
                covered.append(planning.ptr[index]);
                coveredNeeds.append(needs);
            }
            index += 1;
        }
        if (index > 0) {
            tasksPerCandidate = cast(double)(tasks.length - before) / index;
        }
        return index;
    }

    void markCovered(ref Graph target, size_t painted) {
        if (!hasFailed) {
            foreach (index, slot; covered.slice()) {
                if (coveredNeeds.ptr[index] <= painted) {
                    target.structures.at(slot).marks.set(NodeMark.covered);
                    target.structures.at(slot).marks.clear(NodeMark.restoring);
                }
            }
        }
    }

    size_t planCandidates(ref Graph target, Executor executor, Deadline deadline) {
        preparePlanning(target, executor, deadline);
        executor.run(&planJob);
        return collectPlanning(target);
    }

    void preparePlanning(ref Graph target, Executor executor, Deadline deadline) {
        foreach (host; hosts.slice()) {
            host.plan.clear();
            host.burial = burial;
        }
        viewing = viewingOf(executor);
        if (viewing == Viewing.perWorker) {
            planViews.begin(target, ViewSet.plans, executor.workers, Foresight.provisional);
        }
        planContext = TileJob(&target, hosts.ptr, null, null, planning.ptr, null, null, viewing, &planViews);
        planJob = ParallelJob(&planCandidateTask, &planContext, deadline, planning.length);
    }

    size_t collectPlanning(ref Graph target) {
        size_t made = 0;
        if (viewing == Viewing.perWorker) {
            made = planViews.finish(target);
        }
        outputOf.resize(planning.length);
        foreach (hostIndex, host; hosts.slice()) {
            foreach (record; host.plan.usedRecords.slice()) {
                target.structures.blueprint.useTile(record);
            }
            if (viewing == Viewing.perWorker) {
                GraphView* seen = &planViews[cast(uint) hostIndex];
                foreach (ref tile; host.plan.tiles.slice()) {
                    tile.horosphere = madeReal(target, *seen, tile.horosphere);
                }
                foreach (ref measured; host.plan.measures.slice()) {
                    measured.horosphere = madeReal(target, *seen, measured.horosphere);
                }
            }
            foreach (measured; host.plan.measures.slice()) {
                if (!target.horospheres.horosphere(measured.horosphere).isMeasured) {
                    target.storeMeasure(measured.horosphere, measured.measure);
                }
            }
            foreach (resultIndex, result; host.plan.results.slice()) {
                outputOf.ptr[result.candidate] = TaskOutput(cast(uint) hostIndex, cast(uint) resultIndex);
                if (result.exposure != Exposure.unjudged && target.nodeAt(planning.ptr[result.candidate]).exposure == Exposure.unjudged) {
                    target.nodeAt(planning.ptr[result.candidate]).exposure = result.exposure;
                }
            }
        }
        return made;
    }

    void takeFailure(const(TileHost)* host) {
        failure = host.failure;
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

    bool isKnownBlank(ref const Graph target, TileKey key) const {
        MaybeIndex!uint slot = target.slotOf(key.node);
        return slot.exists && target.structures.at(slot.value).isBlankEdge(key.feature);
    }

    MaybeIndex!uint addTask(ref Graph target, TileKey key, uint start, const(Face)[] path, HorosphereId horosphere, SiteFrame site, int segment, TileSpan span, Heft heft) {
        const(uint)* queued = taskOf.find(key);
        const(uint)* known = target.structures.tiledFaces.find(key);
        if (queued !is null) {
            return MaybeIndex!uint.of(*queued);
        } else if (span == TileSpan.edge && isKnownBlank(target, key)) {
            return MaybeIndex!uint.init;
        } else if (known is null || target.structures.blueprint.tiles[*known].isDropped) {
            MaybeIndex!uint record;
            TilePass pass = TilePass.first;
            if (known !is null) {
                record = MaybeIndex!uint.of(*known);
                target.structures.blueprint.tiles[record.value].horosphere = horosphere;
                pass = TilePass.restoring;
            }
            if (horosphere != ROOT) {
                target.horospheres.horospheres.ptr[horosphere.index].tiles += 1;
                target.ensureMeasured(horosphere);
            }
            uint index = cast(uint) tasks.length;
            taskOf.insert(key, index);
            final switch (heft) {
                case Heft.heavy:
                    order.append(index);
                    break;
                case Heft.light:
                    final switch (span) {
                        case TileSpan.ground:
                            groundTasks.append(index);
                            break;
                        case TileSpan.edge:
                            edgeTasks.append(index);
                            break;
                    }
                    break;
            }
            tasks.append(TileTask(key, start, cast(uint) paths.length, cast(uint) path.length, record, horosphere, site, segment, span, pass));
            paths.appendAll(path);
            return MaybeIndex!uint.of(index);
        } else {
            return MaybeIndex!uint.init;
        }
    }

    uint ensureRecord(ref Graph target, ref const TileTask task, uint face) {
        Blueprint* blueprint = &target.structures.blueprint;
        if (task.record.exists) {
            blueprint.reviveTile(task.record.value);
            target.structures.linkTile(face, task.record.value);
            return task.record.value;
        } else {
            uint record = blueprint.addTile(task.key.node, task.key.feature, task.horosphere);
            target.structures.tiledFaces.insert(task.key, record);
            target.structures.linkTile(face, record);
            return record;
        }
    }

    void apply(ref Graph target, ref const TileTask task, ref const TilePainter painter, TileOutput output) {
        uint face = target.slotAlong(task.start, paths.ptr[task.pathStart .. task.pathStart + task.pathLength]);
        if (task.span == TileSpan.edge && output.isBlank) {
            target.structures.at(face).blankEdges |= edgeBit(task.key.feature);
        } else {
            keep(target, task, ensureRecord(target, task, face), painter, output);
        }
    }

    size_t runTasks(ref Graph target, Executor executor, Deadline deadline, Blocking blocking) {
        assert(isSettled());
        size_t painted = 0;
        if (tasks.length > 0 && !hasFailed) {
            beginTasks(target, executor, deadline);
            executor.run(&paintJob);
            painted = endTasks(target, paintJob.count, blocking);
        }
        clearTasks();
        return painted;
    }

    void beginTasks(ref Graph target, Executor executor, Deadline deadline) {
        ensureHosts(executor.workers);
        foreach (host; hosts.slice()) {
            host.painter.clear();
            host.painter.census = census;
            host.probes.clear();
        }
        viewing = viewingOf(executor);
        if (viewing == Viewing.perWorker) {
            paintViews.begin(target, ViewSet.tiles, executor.workers, Foresight.provisional);
        }
        paintContext = TileJob(&target, hosts.ptr, tasks.ptr, paths.ptr, null, null, null, viewing, &paintViews);
        paintJob = ParallelJob(&runTileTask, &paintContext, deadline, tasks.length);
    }

    size_t endTasks(ref Graph target, size_t painted, Blocking blocking) {
        beginMerge(target, painted);
        mergeTasks(target, blocking, Deadline.init);
        return mergedWhole;
    }

    bool isMerged() const {
        return mergeHead == mergeCount || hasFailed;
    }

    void beginMerge(ref Graph target, size_t painted) {
        if (viewing == Viewing.perWorker) {
            paintViews.finish(target);
        }
        foreach (host; hosts.slice()) {
            footprint.brushes += host.painter.brushesCounted;
            footprint.strays += host.painter.strays;
            host.painter.brushesCounted = 0;
            host.painter.strays = 0;
        }
        outputOf.resize(painted);
        foreach (hostIndex, host; hosts.slice()) {
            foreach (outputIndex, output; host.painter.outputs.slice()) {
                outputOf.ptr[output.task] = TaskOutput(cast(uint) hostIndex, cast(uint) outputIndex);
            }
        }
        foreach (ref task; tasks.slice()[painted .. $]) {
            if (task.horosphere != ROOT) {
                target.horospheres.horospheres.ptr[task.horosphere.index].tiles -= 1;
            }
        }
        mergeHead = 0;
        mergeCount = painted;
        mergedWhole = painted;
    }

    void mergeTasks(ref Graph target, Blocking blocking, Deadline deadline) {
        bool going = !isMerged;
        while (going) {
            size_t index = mergeHead;
            TileHost* host = hosts.ptr[outputOf.ptr[index].host];
            TileOutput output = host.painter.outputs.ptr[outputOf.ptr[index].output];
            if (output.end == TaskEnd.blocked && blocking == Blocking.deferred) {
                repaintedTiles += 1;
                mergedWhole = lowerOf(mergedWhole, index);
                if (tasks.ptr[index].horosphere != ROOT) {
                    target.horospheres.horospheres.ptr[tasks.ptr[index].horosphere.index].tiles -= 1;
                }
            } else {
                if (output.end == TaskEnd.blocked) {
                    output = runHere(target, host, cast(uint) index);
                }
                final switch (output.end) {
                    case TaskEnd.failed:
                        takeFailure(host);
                        break;
                    case TaskEnd.painted:
                        apply(target, tasks.ptr[index], host.painter, output);
                        break;
                    case TaskEnd.blocked:
                        assert(false);
                }
            }
            mergeHead += 1;
            going = !isMerged && !deadline.isOverdue(nowMilliseconds());
        }
    }

    TileOutput runHere(ref Graph target, TileHost* host, uint index) {
        const(TileTask)* task = &tasks.ptr[index];
        repaintedTiles += 1;
        host.run(target, &target.view(), *task, paths.ptr[task.pathStart .. task.pathStart + task.pathLength], index);
        return host.painter.outputs.ptr[host.painter.outputs.length - 1];
    }

    void keep(ref Graph target, ref const TileTask task, uint record, ref const TilePainter painter, TileOutput output) {
        Blueprint* blueprint = &target.structures.blueprint;
        lineIndices.resize(output.lineCount);
        uint[] lines = lineIndices.slice();
        foreach (local; 0 .. output.lineCount) {
            const(LineOutput)* line = &painter.lines.ptr[output.lineStart + local];
            LineSpec spec = line.spec;
            spec.node = MaybeIndex!uint.init;
            uint index = blueprint.ensureLine(spec, line.key.node);
            blueprint.lines[index].edges.widen(line.edges);
            lines[local] = index;
        }
        const(BrushOutput)[] painted = painter.brushes.ptr[output.brushStart .. output.brushStart + output.brushCount];
        blueprint.tiles[record].painted.brushes.reserve(output.brushCount);
        lineFills.resize(output.lineCount + 1);
        lineFills.slice()[] = 0;
        foreach (made; painted) {
            lineFills.ptr[made.line - output.lineStart + 1] += 1;
        }
        foreach (local; 0 .. output.lineCount) {
            lineFills.ptr[local + 1] += lineFills.ptr[local];
        }
        brushOrder.resize(output.brushCount);
        foreach (index, made; painted) {
            uint local = made.line - output.lineStart;
            brushOrder.ptr[lineFills.ptr[local]] = cast(uint) index;
            lineFills.ptr[local] += 1;
        }
        foreach (index; brushOrder.slice()) {
            const(BrushOutput)* made = &painted[index];
            Brush brush = made.brush;
            brush.order = index;
            brush.paint.material = blueprint.ensurePaint(made.material);
            blueprint.addBrush(PaintOwner.ofTile(record), PLACER, lines[made.line - output.lineStart], brush);
        }
        foreach (ref made; painter.zones.ptr[output.zoneStart .. output.zoneStart + output.zoneCount]) {
            blueprint.addTileZone(record, lines[made.line - output.lineStart], made.zone);
        }
        foreach (touched; painter.touches.ptr[output.touchStart .. output.touchStart + output.touchCount]) {
            uint line = lines[touched.line - output.lineStart];
            if (!blueprint.isEdgeTouched(LineEdge(line, touched.level))) {
                LineTouch[EDGE_NODES] touches = touched.touches;
                foreach (corner; 0 .. EDGE_NODES) {
                    touches[corner].line = line;
                    target.addPendingTouch(touched.nodes[corner], touches[corner]);
                }
                blueprint.touchEdge(LineEdge(line, touched.level), touched.nodes, touches);
            }
        }
        if (task.pass == TilePass.first) {
            useEdges(blueprint, record, painted, lines, output.lineStart);
        }
        if (output.stopCount > 0) {
            blueprint.tiles[record].routing = Routing.stops;
        }
        foreach (stop; painter.stops.ptr[output.stopStart .. output.stopStart + output.stopCount]) {
            uint slot = target.slotAlong(stop.start, painter.paths.ptr[stop.pathStart .. stop.pathStart + stop.pathLength]);
            SiteFrame site = stop.site;
            site.node = slot;
            if (stop.kind == StopKind.route) {
                blueprint.route.append(RouteStop(site, stop.spot));
                target.reference(slot);
            } else if (!blueprint.entrance.exists) {
                blueprint.entrance = Maybe!RouteStop.of(RouteStop(site, stop.spot));
                target.reference(slot);
            }
        }
        foreach (ref drawn; painter.strokes.ptr[output.strokeStart .. output.strokeStart + output.strokeCount]) {
            target.structures.addReachedStroke(PaintOwner.ofTile(record), drawn.node, drawn.stroke, painter.reaches.ptr[drawn.reachStart .. drawn.reachStart + drawn.reachCount]);
        }
        blueprint.useTile(record);
        if (task.pass == TilePass.restoring) {
            blueprint.restoredTiles += 1;
        }
    }

    void useEdges(Blueprint* blueprint, uint tile, const(BrushOutput)[] painted, const(uint)[] lines, uint lineStart) {
        Array!LineEdge* edges = &blueprint.tiles[tile].edges;
        usedEdges.clear();
        foreach (edge; edges.slice()) {
            usedEdges.insert(edge, Present.init);
        }
        foreach (ref made; painted) {
            uint line = lines[made.line - lineStart];
            foreach (level; edgeOf(made.brush.box.low.z, blueprint.dimension) .. edgeOf(made.brush.box.high.z, blueprint.dimension) + 1) {
                LineEdge edge = LineEdge(line, level);
                if (usedEdges.find(edge) is null) {
                    usedEdges.insert(edge, Present.init);
                    blueprint.useEdge(edge);
                    edges.append(edge);
                }
            }
        }
    }

    void release() {
        foreach (host; hosts.slice()) {
            host.release();
            free(host);
        }
        hosts.release();
        tasks.release();
        paths.release();
        outputOf.release();
        lineIndices.release();
        lineFills.release();
        brushOrder.release();
        covered.release();
        coveredNeeds.release();
        planning.release();
        blocked.release();
        groundTasks.release();
        edgeTasks.release();
        order.release();
        groups.release();
        taskOf.release();
        usedEdges.release();
        askedSoon.release();
        askedFirst.release();
        askedCovering.release();
        askedRestoring.release();
        asked.release();
        planViews.release();
        paintViews.release();
    }
}
