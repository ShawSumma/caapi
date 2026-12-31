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
import client.tilelane : Busy, Covering, PaintLane, Progress, TaskOutput, Viewing, isRunning, restart, runOn, viewFor, viewingOf;
import client.tilepaint : BrushOutput, Burial, Census, FootprintCount, Heft, LineOutput, PlanEnd, PlanResult, StopKind, TaskEnd, TileOutput, TilePainter, TilePass, TileTask, isBlankable, slotAlong;
import client.tiles : TileHost, makeTileHost;
import common.graph : Exposure, Graph, NodeId, Overlap, Quiet;
import common.traversal : PAINT_MILLISECONDS;
import common.view : Foresight, GraphView, ThreadViews, ViewSet;
import common.worldgen.blueprint : Blueprint, Brush, LineEdge, LineSpec, PLACER, PaintOwner, RouteStop, Routing, edgeOf;
import common.worldgen.horospheres : HorosphereId, ROOT, madeReal;
import common.worldgen.measure : ensureMeasured, storeMeasure;
import common.worldgen.store : AheadPass, AheadStart, NodeMark, NodeStructure, TileKey;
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
enum uint LANES = ViewSet.secondTiles - ViewSet.firstTiles + 1;

static assert(LANES == 2);

enum AheadStage : ubyte {
    planning,
    painting,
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

struct PlanJob {
    Graph* graph;
    TileHost** hosts;
    const(uint)* candidates;
    Busy* busy;
    Viewing viewing;
    ThreadViews* views;
}

void planCandidateTask(void* context, size_t index, uint worker) {
    PlanJob* job = cast(PlanJob*) context;
    double began = nowMilliseconds();
    job.hosts[worker].planCandidate(*job.graph, viewFor(job.viewing, *job.graph, *job.views, worker), job.candidates[index], cast(uint) index);
    job.busy[worker].add(began);
}

struct AheadTally {
    PhaseTimes[AheadStage.max + 1] open;
    PhaseTimes[AheadStage.max + 1] unclaimed;
    double[AheadStage.max + 1] busyMs = 0;
    double[AheadStage.max + 1] tailMs = 0;
    PhaseTimes[AheadStage.max + 1] slowest;
    ulong[AheadStage.max + 1] items;
    PhaseTimes merging;
    PhaseTimes unpainted;
    double unaskedMs = 0;
    double plannedMs = 0;
    double pumpedAt = 0;

    double add(AheadStage stage, const(Busy)[] busy, double began, size_t done) {
        double ended = began;
        double slowestMs = 0;
        foreach (ref worker; busy) {
            ended = higherOf(ended, worker.endedMs);
            slowestMs = higherOf(slowestMs, worker.slowestMs);
            busyMs[stage] += worker.ms;
        }
        foreach (ref worker; busy) {
            tailMs[stage] += ended - worker.endedMs;
        }
        slowest[stage].add(slowestMs);
        open[stage].add(ended - began);
        unclaimed[stage].add(nowMilliseconds() - ended);
        items[stage] += done;
        return ended;
    }
}

struct TileWork {
    Array!(TileHost*) hosts;
    PaintLane[LANES] lanes;
    uint leading;
    Array!TaskOutput planOf;
    Array!Busy planBusy;
    Array!uint lineIndices;
    Array!uint lineFills;
    Array!uint brushOrder;
    Array!uint planning;
    Array!uint blocked;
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
    ThreadViews planViews;
    const(TileCalls)* calls;
    PlanJob planContext;
    ParallelJob planJob;
    Progress planProgress;
    AheadTally tally;
    double planBegan = 0;
    double paintingEnded = 0;
    Burial burial;
    Burial planned;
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

    PaintLane* openLane() return {
        if (lanes[leading].isIdle) {
            return &lanes[leading];
        } else {
            return &lanes[LANES - 1 - leading];
        }
    }

    ViewSet viewSetOf(const(PaintLane)* lane) const {
        return cast(ViewSet)(ViewSet.firstTiles + (lane - lanes.ptr));
    }

    bool isPainting() const {
        return lanes[0].progress.isRunning || lanes[1].progress.isRunning;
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
        PaintLane* lane = openLane();
        lane.covered.clear();
        planning.clear();
        size_t next = 0;
        uint round = 0;
        while (!hasFailed && (planning.length > 0 || next < candidates.length) && round < PLAN_ROUNDS && lane.tasks.length < budget && !deadline.hasPassed(nowMilliseconds())) {
            size_t taken = lowerOf(candidatesFor(budget - lane.tasks.length), candidates.length - next);
            foreach (slot; candidates[next .. next + taken]) {
                takeCandidate(target, slot);
            }
            next += taken;
            size_t made = planCandidates(target, executor, deadline);
            takePlans(target, *lane, budget);
            planning.clear();
            if (made > 0) {
                planning.appendAll(blocked.slice());
            }
            round += 1;
        }
        preparedTiles += cast(uint) lane.tasks.length;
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
        return planProgress == Progress.idle && lanes[0].isIdle && lanes[1].isIdle;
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

    void harvest(Executor executor) {
        if (planProgress.isRunning && executor.harvest(&planJob)) {
            tally.add(AheadStage.planning, planBusy.slice(), planBegan, planning.length);
            planProgress = Progress.done;
        }
        foreach (ref lane; lanes) {
            if (lane.progress.isRunning && executor.harvest(&lane.job)) {
                paintingEnded = higherOf(paintingEnded, tally.add(AheadStage.painting, lane.busy.slice(), lane.began, lane.tasks.length));
                lane.progress = Progress.done;
            }
        }
    }

    void awaitAll(Executor executor) {
        if (planProgress.isRunning) {
            executor.await(&planJob);
            planProgress = Progress.done;
        }
        foreach (ref lane; lanes) {
            if (lane.progress.isRunning) {
                executor.await(&lane.job);
                lane.progress = Progress.done;
            }
        }
    }

    void mergeDone(ref Graph target, Executor executor, Deadline deadline) {
        if (lanes[leading].progress == Progress.done || lanes[leading].progress == Progress.merging) {
            finishPainting(target, lanes[leading], deadline);
        }
        if (openLane().isIdle && planProgress == Progress.done && !deadline.isOverdue(nowMilliseconds())) {
            finishPlanning(target, *openLane(), executor);
        }
    }

    void tallyWait() {
        double now = nowMilliseconds();
        double since = 0;
        if (tally.pumpedAt > 0) {
            since = now - tally.pumpedAt;
        }
        if (lanes[leading].isIdle && planProgress == Progress.idle) {
            tally.unaskedMs += since;
        } else if (lanes[leading].isIdle) {
            tally.plannedMs += since;
        }
        tally.pumpedAt = now;
    }

    void pump(ref Graph target, Executor executor) {
        tallyWait();
        harvest(executor);
        mergeDone(target, executor, Deadline.at(nowMilliseconds() + MERGE_SLICE_MILLISECONDS));
        if (planProgress == Progress.idle && !hasFailed && target.quiet == Quiet.flowing) {
            startPlanning(target, executor);
        }
    }

    void settle(ref Graph target, Executor executor) {
        while (!isSettled()) {
            awaitAll(executor);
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
            planProgress = Progress.running;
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

    void finishPlanning(ref Graph target, ref PaintLane lane, Executor executor) {
        lane.covered.clear();
        collectPlanning(target);
        size_t taken = takePlans(target, lane, cast(size_t) TILE_TASK_MOST);
        foreach (slot; blocked.slice()) {
            askAgain(target, slot, planned);
        }
        foreach (slot; planning.slice()[taken .. $]) {
            if (target.structures.at(slot).isRestoring) {
                requestRestoring(target, slot);
            }
        }
        planning.clear();
        preparedTiles += cast(uint) lane.tasks.length;
        if (lane.tasks.length > 0 && !hasFailed) {
            bool resuming = !isPainting() && paintingEnded > 0;
            beginTasks(target, lane, executor, Deadline.init);
            lane.groupJob();
            lane.job.rank = Rank.background;
            lane.progress = Progress.running;
            if (resuming) {
                tally.unpainted.add(lane.began - paintingEnded);
            }
            executor.start(&lane.job);
        } else {
            lane.clearTasks();
            markCovered(target, lane, 0);
        }
        planProgress = Progress.idle;
    }

    void finishPainting(ref Graph target, ref PaintLane lane, Deadline deadline) {
        double began = nowMilliseconds();
        if (lane.progress == Progress.done) {
            beginMerge(target, lane, lane.tasks.length);
            lane.progress = Progress.merging;
        }
        mergeTasks(target, lane, Blocking.deferred, deadline);
        if (lane.isMerged || hasFailed) {
            lane.clearTasks();
            markCovered(target, lane, lane.mergedWhole);
            foreach (entry; lane.covered.slice()) {
                if (entry.needs > lane.mergedWhole) {
                    askAgain(target, entry.slot, entry.burial);
                }
            }
            lane.progress = Progress.idle;
            leading = LANES - 1 - leading;
            lanes[leading].settleLeans(lane.mergedWhole);
        }
        tally.merging.add(nowMilliseconds() - began);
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
            markCovered(target, *openLane(), painted);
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
            markCovered(target, *openLane(), painted);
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
            PaintLane* lane = openLane();
            if (lane.tasks.length > 0 && !hasFailed) {
                aheadAllowance = Maybe!double.init;
                if (!allowance.tasks.exists) {
                    aheadAllowance = Maybe!double.of(allowance.milliseconds);
                }
                beginTasks(target, *lane, executor, Deadline.at(double.infinity));
                executor.start(&lane.job);
                lane.progress = Progress.joining;
                return AheadStart.painting;
            } else {
                lane.clearTasks();
                markCovered(target, *lane, 0);
                return AheadStart.none;
            }
        }
    }

    AheadPass finishAhead(ref Graph target, Executor executor) {
        if (isPipelined(target, executor)) {
            pump(target, executor);
            return AheadPass.none;
        } else if (lanes[leading].progress == Progress.joining) {
            PaintLane* lane = &lanes[leading];
            lane.progress = Progress.idle;
            if (!aheadAllowance.exists) {
                executor.join(&lane.job);
            } else if (executor.workers > 1) {
                executor.joinClaimed(&lane.job);
            } else {
                lane.job.deadline = Deadline.at(nowMilliseconds() + aheadAllowance.value);
                executor.join(&lane.job);
            }
            size_t painted = endTasks(target, *lane, lane.job.count, Blocking.deferred);
            lane.clearTasks();
            markCovered(target, *lane, painted);
            return AheadPass.finished;
        } else if (!isSettled()) {
            settle(target, executor);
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

    void cover(ref PaintLane lane, Covering entry) {
        if (entry.needs == 0 && entry.leans > 0) {
            lanes[leading].covered.append(Covering(entry.slot, entry.burial, entry.leans));
        } else {
            lane.covered.append(entry);
        }
    }

    size_t takePlans(ref Graph target, ref PaintLane lane, size_t budget) {
        size_t before = lane.tasks.length;
        blocked.clear();
        size_t index = 0;
        while (index < planJob.count && lane.tasks.length < budget) {
            const(TileHost)* host = hosts.ptr[planOf.ptr[index].host];
            PlanResult result = host.plan.results.ptr[planOf.ptr[index].output];
            if (result.end == PlanEnd.blocked) {
                replannedCandidates += 1;
                blocked.append(planning.ptr[index]);
            } else if (result.end == PlanEnd.buried) {
                target.bury(planning.ptr[index]);
            } else {
                Covering entry = Covering(planning.ptr[index], planned);
                foreach (tile; host.plan.tiles.ptr[result.tileStart .. result.tileStart + result.tileCount]) {
                    addTask(target, lane, entry, TileTask(tile.key, tile.start, 0, 0, MaybeIndex!uint.init, tile.horosphere, tile.site, tile.segment, tile.span), host.plan.paths.ptr[tile.pathStart .. tile.pathStart + tile.pathLength], tile.heft);
                }
                cover(lane, entry);
            }
            index += 1;
        }
        if (index > 0) {
            tasksPerCandidate = cast(double)(lane.tasks.length - before) / index;
        }
        return index;
    }

    void markCovered(ref Graph target, ref const PaintLane lane, size_t painted) {
        if (!hasFailed) {
            foreach (entry; lane.covered.slice()) {
                if (entry.needs <= painted) {
                    target.structures.at(entry.slot).marks.set(NodeMark.covered);
                    target.structures.at(entry.slot).marks.clear(NodeMark.restoring);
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
        planBegan = nowMilliseconds();
        planBusy.restart(executor.workers, planBegan);
        planContext = PlanJob(&target, hosts.ptr, planning.ptr, planBusy.ptr, viewingOf(executor), &planViews);
        if (planContext.viewing == Viewing.perWorker) {
            planViews.begin(target, ViewSet.plans, executor.workers, Foresight.provisional);
        }
        planJob = ParallelJob(&planCandidateTask, &planContext, deadline, planning.length);
    }

    size_t collectPlanning(ref Graph target) {
        size_t made = 0;
        if (planContext.viewing == Viewing.perWorker) {
            made = planViews.finish(target);
        }
        planOf.resize(planning.length);
        foreach (hostIndex, host; hosts.slice()) {
            foreach (record; host.plan.usedRecords.slice()) {
                target.structures.blueprint.useTile(record);
            }
            if (planContext.viewing == Viewing.perWorker) {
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
                planOf.ptr[result.candidate] = TaskOutput(cast(uint) hostIndex, cast(uint) resultIndex);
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

    bool isKnownBlank(ref const Graph target, TileKey key) const {
        MaybeIndex!uint slot = target.slotOf(key.node);
        return slot.exists && target.structures.at(slot.value).isBlank(key.feature);
    }

    void addTask(ref Graph target, ref PaintLane lane, ref Covering entry, TileTask task, const(Face)[] path, Heft heft) {
        const(uint)* queued = lane.taskOf.find(task.key);
        const(uint)* ahead = null;
        if (&lane !is &lanes[leading]) {
            ahead = lanes[leading].taskOf.find(task.key);
        }
        const(uint)* known = target.structures.tiledFaces.find(task.key);
        if (queued !is null) {
            entry.needs = higherOf(entry.needs, *queued + 1);
        } else if (ahead !is null) {
            entry.leans = higherOf(entry.leans, *ahead + 1);
        } else if (!(isBlankable(task.span) && isKnownBlank(target, task.key)) &&(known is null || target.structures.blueprint.tiles[*known].isDropped)) {
            if (known !is null) {
                task.record = MaybeIndex!uint.of(*known);
                target.structures.blueprint.tiles[*known].horosphere = task.horosphere;
                task.pass = TilePass.restoring;
            }
            if (task.horosphere != ROOT) {
                target.horospheres.horospheres.ptr[task.horosphere.index].tiles += 1;
                target.ensureMeasured(task.horosphere);
            }
            entry.needs = higherOf(entry.needs, lane.add(task, path, heft) + 1);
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

    void apply(ref Graph target, ref const PaintLane lane, ref const TileTask task, ref const TilePainter painter, TileOutput output) {
        uint face = target.slotAlong(task.start, lane.pathOf(task));
        if (isBlankable(task.span) && output.isBlank) {
            target.structures.at(face).markBlank(task.key.feature);
            if (task.horosphere != ROOT) {
                target.horospheres.horospheres.ptr[task.horosphere.index].tiles -= 1;
            }
        } else {
            keep(target, task, ensureRecord(target, task, face), painter, output);
        }
    }

    size_t runTasks(ref Graph target, Executor executor, Deadline deadline, Blocking blocking) {
        assert(isSettled());
        PaintLane* lane = openLane();
        size_t painted = 0;
        if (lane.tasks.length > 0 && !hasFailed) {
            beginTasks(target, *lane, executor, deadline);
            executor.run(&lane.job);
            painted = endTasks(target, *lane, lane.job.count, blocking);
        }
        lane.clearTasks();
        return painted;
    }

    void beginTasks(ref Graph target, ref PaintLane lane, Executor executor, Deadline deadline) {
        ensureHosts(executor.workers);
        lane.prepare(target, hosts.ptr, executor, viewSetOf(&lane), census, deadline);
    }

    size_t endTasks(ref Graph target, ref PaintLane lane, size_t painted, Blocking blocking) {
        beginMerge(target, lane, painted);
        mergeTasks(target, lane, blocking, Deadline.init);
        return lane.mergedWhole;
    }

    void beginMerge(ref Graph target, ref PaintLane lane, size_t painted) {
        lane.beginMerge(target, painted);
        foreach (ref painter; lane.painters.slice()) {
            footprint.brushes += painter.brushesCounted;
            footprint.strays += painter.strays;
            painter.brushesCounted = 0;
            painter.strays = 0;
        }
        foreach (ref task; lane.tasks.slice()[painted .. $]) {
            if (task.horosphere != ROOT) {
                target.horospheres.horospheres.ptr[task.horosphere.index].tiles -= 1;
            }
        }
    }

    void mergeTasks(ref Graph target, ref PaintLane lane, Blocking blocking, Deadline deadline) {
        bool going = !lane.isMerged && !hasFailed;
        while (going) {
            size_t index = lane.mergeHead;
            uint worker = lane.outputOf.ptr[index].host;
            const(TileTask)* task = &lane.tasks.ptr[index];
            TileOutput output = lane.painters.ptr[worker].outputs.ptr[lane.outputOf.ptr[index].output];
            if (output.end == TaskEnd.blocked && blocking == Blocking.deferred) {
                repaintedTiles += 1;
                lane.mergedWhole = lowerOf(lane.mergedWhole, index);
                if (task.horosphere != ROOT) {
                    target.horospheres.horospheres.ptr[task.horosphere.index].tiles -= 1;
                }
            } else {
                if (output.end == TaskEnd.blocked) {
                    repaintedTiles += 1;
                    output = *runOn(lane.context, hosts.ptr[worker], cast(uint) index, worker, &target.view());
                }
                final switch (output.end) {
                    case TaskEnd.failed:
                        takeFailure(hosts.ptr[worker]);
                        break;
                    case TaskEnd.painted:
                        apply(target, lane, *task, lane.painters.ptr[worker], output);
                        break;
                    case TaskEnd.blocked:
                        assert(false);
                }
            }
            lane.mergeHead += 1;
            going = !lane.isMerged && !hasFailed && !deadline.isOverdue(nowMilliseconds());
        }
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
        foreach (ref lane; lanes) {
            lane.release();
        }
        planOf.release();
        planBusy.release();
        lineIndices.release();
        lineFills.release();
        brushOrder.release();
        planning.release();
        blocked.release();
        usedEdges.release();
        askedSoon.release();
        askedFirst.release();
        askedCovering.release();
        askedRestoring.release();
        asked.release();
        planViews.release();
    }
}
