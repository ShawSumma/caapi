module check.loadreport;

import core.stdc.stdio : FILE, fprintf;
import base.array : Array;
import base.clock : PhaseTimes;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES, textFor;
import base.numbers : higherOf;
import check.loading : FRAME_DEADLINE_MS, SLOW_FRAMES_SHOWN;
import check.loadmemory : BYTES_PER_MEGABYTE, lightBytes;
import check.options : Detail;
import client.graphics.renderer : FrameTimes, Listing, UpdatePart;
import client.graphics.voxels.drawlist : MeshKind, MeshTally;
import client.growing : TileCounts, aheadTally, collectKindTallies, paintTallies, tileCounts;
import client.lightpass : LightPass;
import client.meshpass : PassTally;
import client.sights : sightAt, sightLeadingTo;
import client.streaming : DriveTimes;
import client.tilepaint : TileSpan;
import client.tiles : KindTally, PaintedAs;
import client.tilework : AheadStage, AheadTally;
import client.world : LocalWorld, NearbyStats, StepPhases, StepTimes;
import common.chunks : Wake;
import common.graph : Graph;
import common.lightfield : LightStage;
import common.worldgen.blueprint : Blueprint, EdgeRecord;
import common.worldgen.store : holdsTouch;
import common.worldgen.tags : KindTag;

void printMeshTally(FILE* report, const(char)[] name, ref const MeshTally tally, ref const ulong[Wake.max + 1] before, ref const ulong[Wake.max + 1] after) {
    fprintf(report, "%.*s: meshes by kind: first %u, coarse to fine %u, fine to coarse %u, same level unchanged %u, same level changed %u; rebuilt identical to the drawn mesh and not applied %u; again in this phase %u; coarse for a node outside the list %u; coarse chunks marked by the fine zone %u (%u of them queued to mesh); requeued by a chunk %llu, a node made %llu, ground data %llu, put off %llu; drawn chunks whose faces then glowed brighter, by twentieths of a full lamp averaged over the chunk:", cast(int) name.length, name.ptr, tally.by[MeshKind.first], tally.by[MeshKind.toFine], tally.by[MeshKind.toCoarse], tally.by[MeshKind.unchanged], tally.by[MeshKind.changed], tally.dropped, tally.repeats, tally.unlistedCoarse, tally.zoneMarked, tally.zoneQueued, after[Wake.chunk] - before[Wake.chunk], after[Wake.face] - before[Wake.face], after[Wake.ground] - before[Wake.ground], after[Wake.putOff] - before[Wake.putOff]);
    foreach (count; tally.brightened) {
        fprintf(report, " %u", count);
    }
    fprintf(report, "\n");
}

void printPassTally(FILE* report, const(char)[] name, ref const PassTally tally) {
    double backlogged = higherOf(tally.backlogged, 1u);
    double frames = higherOf(tally.frames, 1u);
    fprintf(report, "%.*s: meshing: %u of %u frames with a backlog, meshes applied a frame there %.1f; mesh calls %llu, worker time meshing %.1fms a frame, pass open %.2fms a frame; join avg=%.3fms worst=%.3fms over %u joins, meshing past the stop avg=%.3fms worst=%.3fms; paint ahead open across %u frames\n", cast(int) name.length, name.ptr, tally.backlogged, tally.frames, tally.appliedBacklogged / backlogged, tally.calls, tally.workerMilliseconds / frames, tally.openMilliseconds / frames, tally.join.averageMs(), tally.join.worstMs, tally.join.count, tally.tail.averageMs(), tally.tail.worstMs, tally.paintOpen);
}

void printLight(FILE* report, const(char)[] name, ref const Graph graph, ref const LightPass light) {
    fprintf(report, "%.*s: light so far: %u frames, %.0fms in all, avg=%.2fms worst=%.2fms;", cast(int) name.length, name.ptr, light.times.count, light.times.totalMs, light.times.averageMs(), light.times.worstMs);
    foreach (stage, stageName; ENUM_NAMES!LightStage) {
        fprintf(report, " %.*s %llu solved %llu changed,", cast(int) stageName.length, stageName.ptr, light.solved[stage], light.changed[stage]);
    }
    fprintf(report, " %.0fms of it marking meshes; the cells' light now holds %zuMB\n", light.markingMs, lightBytes(graph) / BYTES_PER_MEGABYTE);
}

struct LateParts {
    uint frames;
    double frame = 0;
    double step = 0;
    double join = 0;
    double paint = 0;
    double nearby = 0;
    double streamer = 0;
    double evict = 0;
    double light = 0;
    double render = 0;
    double fence = 0;
    double update = 0;
    double gpu = 0;

    void add(ref const LateParts other) {
        frames += other.frames;
        frame += other.frame;
        step += other.step;
        join += other.join;
        paint += other.paint;
        nearby += other.nearby;
        streamer += other.streamer;
        evict += other.evict;
        light += other.light;
        render += other.render;
        fence += other.fence;
        update += other.update;
        gpu += other.gpu;
    }

    void print(FILE* report, const(char)[] name) const {
        double count = higherOf(frames, 1u);
        fprintf(report, "%.*s: the %u frames over %.1fms, mean of each: frame %.2fms = step %.2f (join ahead %.2f, paint ahead %.2f, nearby %.2f, streamer %.2f, evict %.2f, light %.2f) + render %.2f (fence wait %.2f, chunk update with the mesh apply %.2f); gpu frame %.2f\n", cast(int) name.length, name.ptr, frames, FRAME_DEADLINE_MS, frame / count, step / count, join / count, paint / count, nearby / count, streamer / count, evict / count, light / count, render / count, fence / count, update / count, gpu / count);
    }
}

struct StageTimes {
    PhaseTimes join;
    PhaseTimes paint;
    PhaseTimes start;
    PhaseTimes keep;
    PhaseTimes advance;
    PhaseTimes integrate;
    PhaseTimes near;
    PhaseTimes facts;
    PhaseTimes cover;
    PhaseTimes scanPaint;
    PhaseTimes plan;
    PhaseTimes submit;
    PhaseTimes evict;
    PhaseTimes update;
    PhaseTimes[UpdatePart.max + 1] updateParts;
    PhaseTimes updateRest;
    FrameTimes worstUpdate;
    uint listChanges;

    void add(ref const LocalWorld world, FrameTimes times) {
        double parted = 0;
        foreach (part, ms; times.updateMs) {
            updateParts[part].add(ms);
            parted += ms;
        }
        updateRest.add(times.chunkUpdateMs - parted);
        if (times.chunkUpdateMs > update.worstMs) {
            worstUpdate = times;
        }
        if (times.listing == Listing.changed) {
            listChanges += 1;
        }
        join.add(world.times.join);
        paint.add(world.times.paint);
        start.add(world.times.start);
        keep.add(world.times.keep);
        advance.add(world.times.advance);
        integrate.add(world.streamer.times.integrate);
        near.add(world.streamer.times.near);
        facts.add(world.streamer.times.facts);
        cover.add(world.streamer.times.cover);
        scanPaint.add(world.streamer.times.paint);
        plan.add(world.streamer.times.plan);
        submit.add(world.streamer.times.submit);
        evict.add(world.phases.evict.lastMs);
        update.add(times.chunkUpdateMs);
    }

    void print(FILE* report, const(char)[] name, ref const PassTally tally) const {
        fprintf(report, "%.*s: stages avg/worst ms: join ahead %.2f/%.1f, paint ahead %.2f/%.1f, nearby start %.2f/%.1f, keep %.2f/%.1f, advance %.2f/%.1f; streamer integrate %.2f/%.1f, near %.2f/%.1f, facts %.2f/%.1f, cover %.2f/%.1f, scan paint %.2f/%.1f, plan %.2f/%.1f, submit %.2f/%.1f; evict %.2f/%.1f; chunk update %.2f/%.1f, mesh settle and apply %.2f/%.1f\n", cast(int) name.length, name.ptr, join.averageMs(), join.worstMs, paint.averageMs(), paint.worstMs, start.averageMs(), start.worstMs, keep.averageMs(), keep.worstMs, advance.averageMs(), advance.worstMs, integrate.averageMs(), integrate.worstMs, near.averageMs(), near.worstMs, facts.averageMs(), facts.worstMs, cover.averageMs(), cover.worstMs, scanPaint.averageMs(), scanPaint.worstMs, plan.averageMs(), plan.worstMs, submit.averageMs(), submit.worstMs, evict.averageMs(), evict.worstMs, update.averageMs(), update.worstMs, tally.applying.averageMs(), tally.applying.worstMs);
        fprintf(report, "%.*s: chunk update parts avg/worst ms:", cast(int) name.length, name.ptr);
        foreach (part, partName; ENUM_NAMES!UpdatePart) {
            fprintf(report, " %.*s %.2f/%.1f,", cast(int) partName.length, partName.ptr, updateParts[part].averageMs(), updateParts[part].worstMs);
        }
        fprintf(report, " the rest %.2f/%.1f; the list version changed in %u frames\n", updateRest.averageMs(), updateRest.worstMs, listChanges);
        fprintf(report, "%.*s: worst chunk update %.2fms:", cast(int) name.length, name.ptr, worstUpdate.chunkUpdateMs);
        foreach (part, partName; ENUM_NAMES!UpdatePart) {
            fprintf(report, " %.*s %.2f,", cast(int) partName.length, partName.ptr, worstUpdate.updateMs[part]);
        }
        fprintf(report, " with %u chunks drawn, %u nodes unloaded, list version %s\n", worstUpdate.drawnChunks, worstUpdate.unloadedNodes, textFor(worstUpdate.listing == Listing.changed, "changed", "kept"));
    }
}

struct SlowFrames {
    double threshold = FRAME_DEADLINE_MS;
    uint count;
    uint shown;
    LateParts parts;

    void note(FILE* report, uint frame, double stepMs, double renderMs, ref const LocalWorld world, NearbyStats before, FrameTimes times, Detail detail) {
        if (stepMs + renderMs > threshold) {
            count += 1;
            const(StepPhases)* stepped = &world.phases;
            parts.frames += 1;
            parts.frame += stepMs + renderMs;
            parts.step += stepMs;
            parts.join += world.times.join;
            parts.paint += stepped.paint.lastMs;
            parts.nearby += stepped.nearby.lastMs;
            parts.streamer += stepped.streamer.lastMs;
            parts.evict += stepped.evict.lastMs;
            parts.light += stepped.light.lastMs;
            parts.render += renderMs;
            parts.fence += times.fenceWaitMs;
            parts.update += times.chunkUpdateMs;
            parts.gpu += times.gpu.frameMs;
            if (detail == Detail.full && shown < SLOW_FRAMES_SHOWN) {
                const(StepPhases)* phases = &world.phases;
                double phased = phases.paint.lastMs + phases.nearby.lastMs + phases.streamer.lastMs + phases.evict.lastMs;
                fprintf(report, "  slow frame %u: %.1fms, step %.1f (paint ahead %.1f, nearby %.1f, streamer %.1f, evict %.1f, the rest %.1f), render %.1f (fence wait %.1f, chunk update %.1f of which far view %.1f, gpu %.1f)%s%s%s\n", frame, stepMs + renderMs, stepMs, phases.paint.lastMs, phases.nearby.lastMs, phases.streamer.lastMs, phases.evict.lastMs, stepMs - phased, renderMs, times.fenceWaitMs, times.chunkUpdateMs, times.updateMs[UpdatePart.farView], times.gpu.frameMs, textFor(world.nearbyStats.rebases != before.rebases, " rebased", ""), textFor(world.nearbyStats.publishes != before.publishes, " published", ""), textFor(world.nearbyStats.grown != before.grown, " started a rebuild", ""));
                const(StepTimes)* parts = &world.times;
                fprintf(report, "    step: join ahead %.1f, paint ahead %.1f, nearby start %.1f, keep %.1f, advance %.1f, follow %.1f\n", parts.join, parts.paint, parts.start, parts.keep, parts.advance, parts.follow);
                const(DriveTimes)* drive = &world.streamer.times;
                fprintf(report, "    streamer: integrate %.1f, around %.1f, near %.1f (exposures %.1f), windows %.1f (facts %.1f, cover %.1f, paint %.1f), plan %.1f, submit %.1f\n", drive.integrate, drive.around, drive.near, drive.exposures, drive.windows, drive.facts, drive.cover, drive.paint, drive.plan, drive.submit);
                shown += 1;
            }
        }
    }
}

void printRebuilds(FILE* report, NearbyStats start, NearbyStats end) {
    uint rebuilt = end.publishes - end.recoveries - end.abandons - (start.publishes - start.recoveries - start.abandons);
    uint abandoned = end.abandons - start.abandons;
    if (rebuilt == 0) {
        fprintf(report, "  no rebuild published, %u abandoned, %u frames pending and %.0fms of nearby time\n", abandoned, end.pendingFrames - start.pendingFrames, end.slicedMilliseconds - start.slicedMilliseconds);
    } else {
        fprintf(report, "  rebuilds published %u and abandoned %u, each published one %.0f frames pending and %.1fms of nearby time while the camera moved %.2f\n", rebuilt, abandoned, cast(double)(end.pendingFrames - start.pendingFrames) / rebuilt, (end.slicedMilliseconds - start.slicedMilliseconds) / rebuilt, (end.pendingTravel - start.pendingTravel) / rebuilt);
    }
}

enum Holding : ubyte {
    routed,
    unfinished,
    otherTouch,
}

void printStuckTiles(FILE* report, ref const LocalWorld world) {
    const(Graph)* graph = &world.graph;
    const(Blueprint)* blueprint = &graph.structures.blueprint;
    uint[Holding.max + 1] held;
    uint stuck = 0;
    foreach (tile; blueprint.droppedTiles.slice()) {
        Maybe!Holding why;
        if (blueprint.tiles[tile].isRouted) {
            why = Maybe!Holding.of(Holding.routed);
        }
        foreach (edge; blueprint.tiles[tile].edges.slice()) {
            const(EdgeRecord)* record = blueprint.touchedEdges.find(edge);
            foreach (index, node; record.nodes) {
                MaybeIndex!uint slot = graph.slotOf(node);
                if (!why.exists && slot.exists) {
                    if (!graph.structures.at(slot.value).isFinished) {
                        why = Maybe!Holding.of(Holding.unfinished);
                    } else if (!(*graph).holdsTouch(slot.value, record.touches[index])) {
                        why = Maybe!Holding.of(Holding.otherTouch);
                    }
                }
            }
        }
        if (why.exists) {
            stuck += 1;
            held[why.value] += 1;
        }
    }
    fprintf(report, "dropped tiles %zu, %u held, by the first condition that keeps them:", blueprint.droppedTiles.length, stuck);
    foreach (kind, name; ENUM_NAMES!Holding) {
        fprintf(report, " %.*s %u", cast(int) name.length, name.ptr, held[kind]);
    }
    fprintf(report, "\n");
}

void printTileCounts(FILE* report, ref const LocalWorld world) {
    TileCounts tiles = tileCounts(world.graph);
    fprintf(report, "tiles painted ahead on all threads %u, painted when needed %u; because a thread could not see enough, %u tiles painted a second time and %u nodes put off while planning; %u grown structures waiting for someone to come near\n", tiles.prepared, tiles.fallback, tiles.repainted, tiles.replanned, tiles.sprouts);
    AheadTally ahead = aheadTally(world.graph);
    foreach (stage; [AheadStage.planning, AheadStage.painting]) {
        string name = ENUM_NAMES!AheadStage[stage];
        fprintf(report, "  %.*s ahead: %u jobs of %.0f items, open %.0fms in all (worst %.1fms), done and not yet taken %.0fms, thread time %.0fms; threads done with a job before its last item ended waited %.0fms in all, the slowest item of a job avg %.2fms worst %.1fms\n", cast(int) name.length, name.ptr, ahead.open[stage].count, cast(double) ahead.items[stage] / higherOf(ahead.open[stage].count, 1u), ahead.open[stage].totalMs, ahead.open[stage].worstMs, ahead.unclaimed[stage].totalMs, ahead.busyMs[stage], ahead.tailMs[stage], ahead.slowest[stage].averageMs(), ahead.slowest[stage].worstMs);
    }
    fprintf(report, "  between painting jobs: %.0fms in all with no job open (avg %.2fms, worst %.1fms), of which %.0fms with nothing asked for and %.0fms only planning; merging on the main thread %.0fms in %u slices\n", ahead.unpainted.totalMs, ahead.unpainted.averageMs(), ahead.unpainted.worstMs, ahead.unaskedMs, ahead.plannedMs, ahead.merging.totalMs, ahead.merging.count);
    fprintf(report, "  painting on all threads:");
    foreach (kind, tally; paintTallies(world.graph)) {
        string name = ENUM_NAMES!PaintedAs[kind];
        fprintf(report, " %.*s %llu tiles in %.0fms,", cast(int) name.length, name.ptr, tally.tiles, tally.ms);
    }
    fprintf(report, " painted again included\n");
    printSlowestKinds(report, world.graph);
}

enum uint SLOWEST_KINDS_SHOWN = 12;

const(char)[] titleOfKind(ref const Graph graph, KindTag kind) {
    MaybeIndex!uint sight = graph.sightLeadingTo(kind);
    if (sight.exists) {
        return graph.sightAt(sight.value).title;
    } else {
        return "a kind no sight leads to";
    }
}

void printSlowestKinds(FILE* report, ref const Graph graph) {
    Array!KindTally tallies;
    graph.collectKindTallies(tallies);
    uint shown = 0;
    while (shown < SLOWEST_KINDS_SHOWN && tallies.length > 0) {
        size_t slowest = 0;
        foreach (index; 1 .. tallies.length) {
            if (tallies.ptr[index].slowestMs > tallies.ptr[slowest].slowestMs) {
                slowest = index;
            }
        }
        KindTally tally = tallies.ptr[slowest];
        const(char)[] title = titleOfKind(graph, tally.kind);
        string span = ENUM_NAMES!TileSpan[tally.span];
        fprintf(report, "  slowest %.*s tile of %.*s (%08x) %.1fms, of %llu that take %.2fms on average\n", cast(int) span.length, span.ptr, cast(int) title.length, title.ptr, tally.kind.bits, tally.slowestMs, tally.tiles, tally.ms / tally.tiles);
        tallies.ptr[slowest] = tallies.ptr[tallies.length - 1];
        tallies.length -= 1;
        shown += 1;
    }
    tallies.release();
}

void printWorldStats(FILE* report, ref const LocalWorld world) {
    fprintf(report, "made %u nodes, evicted %u, %u of them never looked at, dropped %u far chunks and %u tiles, forgot %u tiles\n", world.graph.madeNodes, world.evictor.evicted, world.evictor.unused, world.evictor.dropped, world.evictor.droppedTiles, world.evictor.forgottenTiles);
    fprintf(report, "step phases avg/worst: paint ahead %.2f/%.2fms ", world.phases.paint.averageMs(), world.phases.paint.worstMs);
    fprintf(report, "nearby %.2f/%.2fms (cpu %.2f) ", world.phases.nearby.averageMs(), world.phases.nearby.worstMs, world.phases.nearbyCpu.averageMs());
    fprintf(report, "streamer %.2f/%.2fms (cpu %.2f) ", world.phases.streamer.averageMs(), world.phases.streamer.worstMs, world.phases.streamerCpu.averageMs());
    fprintf(report, "evict %.2f/%.2fms\n", world.phases.evict.averageMs(), world.phases.evict.worstMs);
    fprintf(report, "parallel jobs %u, main waited %.0fms for other threads to finish them\n", world.streamer.pool.runs, world.streamer.pool.waitedMs);
    printTileCounts(report, world);
    fprintf(report, "nearby %zu nodes, %u published, %u recoveries (%.0fms), %.0fms sliced\n", world.cachedNodes.length, world.nearbyStats.publishes, world.nearbyStats.recoveries, world.nearbyStats.recoveryMilliseconds, world.nearbyStats.slicedMilliseconds);
    fprintf(report, "nearby sets grown from the last %u, keeping %zu nodes as they were and expanding %zu again; %u moved to the camera\n", world.nearbyStats.grown, world.nearby[0].keptNodes + world.nearby[1].keptNodes, world.nearby[0].reexpandedNodes + world.nearby[1].reexpandedNodes, world.nearbyStats.rebases);
    fprintf(report, "nearby rebuilds narrowed after the camera outran them %u, abandoned for a fresh set at the camera %u, now reaching %.2f of %.2f\n", world.nearbyStats.narrowings, world.nearbyStats.abandons, cast(double)(world.loadRadius() - world.radiusCut), cast(double) world.loadRadius());
}
