module client.growing;

import core.stdc.stdlib : free, malloc;
import base.array : Array;
import base.clock : Allowance, Deadline;
import base.parallel : Executor;
import base.stdio : fprintf, stderr;
import base.vector3 : Vec3;
import client.calls : TileCalls;
import client.declaring : declareWorld;
import client.plugins : Worlds;
import client.sowing : SownGround, skySlotOf;
import client.structures : StructureHost, StructureProblem;
import client.tiles : KindTally, PaintTally, PaintedAs, TileHost, TileMode, addTally, makeTileHost;
import client.tilework : AheadTally, TileWork;
import common.graph : Graph, NodeId;
import common.position : Position;
import common.view : GraphView;
import common.worldgen.generation : Worldgen;
import common.worldgen.horospheres : HorosphereId, chunkPointOf, ensurePlaneIn;
import common.worldgen.plane : chunkPoint, footOn;
import common.worldgen.store : AheadPass, AheadStart, Grower;
import common.worldgen.structure : groundSite, rootSite, sideAxis;
import common.worldgen.site : Site;
import geometry.honeycomb : Corner, Face;
import geometry.lorentz : Motion, Point, Vec4;

enum WorldStep : ubyte {
    previous,
    next,
}

uint steppedWorld(ref const Worlds worlds, uint index, WorldStep direction) {
    uint count = worlds.worldCount();
    uint step = count - 1;
    if (direction == WorldStep.next) {
        step = 1;
    }
    return (index + step) % count;
}

Worldgen worldgenAt(ref const Worlds worlds, uint index) {
    return Worldgen.fromWorld(&worlds.worlds.ptr[index]);
}

inout(StructureHost)* worldHost(ref inout(Graph) graph) {
    return cast(inout(StructureHost)*) graph.structures.grower.context;
}

bool probeWorldPort(ref Graph graph, Site site) {
    StructureHost* host = worldHost(graph);
    if (host is null) {
        return false;
    } else {
        bool port = host.probePortAt(site);
        host.takeRefusal();
        return port;
    }
}

bool probeWorldSown(ref Graph graph, Site vertex, HorosphereId over, Site* ground) {
    StructureHost* host = worldHost(graph);
    if (host is null) {
        return false;
    } else {
        host.builder.graph = &graph;
        bool sown = host.probeSownOver(vertex, over, ground);
        host.takeRefusal();
        return sown;
    }
}

bool isSeedDueAt(void* context, ref GraphView view, uint slot) {
    return (cast(StructureHost*) context).isSeedDue(view, slot);
}

bool isClearingUnder(void* context, ref GraphView view, uint slot, Corner chunk, HorosphereId ground) {
    const(StructureHost)* structures = cast(const(StructureHost)*) context;
    if (structures.calls.clearing.rule is null) {
        return false;
    } else {
        Vec4!double middle = chunkPoint(chunk, Vec3!float(0.5f, 0.5f, 0.5f)).v.as!double();
        Vec4!double foot = footOn(view.ensurePlaneIn(ground, slot).unitNormal(), middle);
        Position at = view.ensureNormalized(Position(view.idAt(slot), Motion!float.shiftTo(Point!float(foot.as!float()))));
        uint under = view.slotOf(at.node).value;
        Corner corner = chunkPointOf(at.local * Point!float.origin()).corner;
        Face label = view.horospheres.labelOf(ground);
        if (sideAxis(corner, label) == 3) {
            return false;
        } else {
            uint sky = view.skySlotOf(under, corner, SownGround(ground, label));
            TileHost* host = makeTileHost(&structures.calls, structures.worlds);
            host.view = &view;
            host.mode = TileMode.asking;
            bool clear = host.askClearing(structures.calls.clearing, ground, groundSite(sky, corner, label));
            if (host.failure[0] != 0) {
                fprintf(stderr, "%s\n", host.failure.ptr);
            }
            host.release();
            free(host);
            return clear;
        }
    }
}

StructureProblem placeWorldStructure(ref Graph graph, const(Worlds)* worlds) {
    StructureProblem problem = placeDeclaredStructure(graph, worlds);
    if (!problem.isPresent) {
        if (!graph.structures.blueprint.look.isGiven) {
            graph.structures.blueprint.look = graph.palette.sky;
        }
        foreach (ref kind; graph.horospheres.kinds.slice()) {
            if (!kind.look.isGiven) {
                kind.look = graph.structures.blueprint.look;
            }
        }
    }
    return problem;
}

StructureProblem placeDeclaredStructure(ref Graph graph, const(Worlds)* worlds) {
    if (!graph.worldgen.hasStructure()) {
        return StructureProblem.init;
    } else {
        StructureHost* host = cast(StructureHost*) malloc(StructureHost.sizeof);
        *host = StructureHost.make(graph, worlds);
        declareWorld(*host, rootSite(graph.anchorSlot));
        StructureProblem problem = host.problem;
        if (problem.isPresent || !(host.nextKey < host.queue.length || host.waiting > 0 || host.hasCover() || host.sights.length > 0 || host.calls.sowings.length > 0)) {
            releaseStructureHost(host);
        } else {
            graph.structures.grower = Grower(&growStructures, &sproutStructures, &isSeedDueAt, &isClearingUnder, &coverStructures, &probeStructuresRestored, &coverAllStructures, &paintStructuresAhead, &startStructuresAhead, &finishStructuresAhead, &settleStructuresAhead, &forgetAskedStructures, &areStructuresSettled, &releaseStructureHost, host);
        }
        return problem;
    }
}

void growStructures(void* context, ref Graph graph, int through) {
    (cast(StructureHost*) context).grow(graph, through);
}

void sproutStructures(void* context, ref Graph graph, uint slot) {
    (cast(StructureHost*) context).sprout(graph, slot);
}

size_t coverStructures(void* context, ref Graph graph, const(uint)[] slots, Deadline deadline) {
    return (cast(StructureHost*) context).cover(graph, slots, deadline);
}

bool probeStructuresRestored(void* context, ref Graph graph, uint slot) {
    return (cast(StructureHost*) context).probeRestored(graph, slot);
}

void coverAllStructures(void* context, ref Graph graph, const(uint)[] slots, Deadline deadline) {
    (cast(StructureHost*) context).coverAll(graph, slots, deadline);
}

AheadStart paintStructuresAhead(void* context, ref Graph graph, const(uint)[] candidates, Executor executor, Allowance allowance) {
    return (cast(StructureHost*) context).paintAhead(graph, candidates, executor, allowance);
}

void settleStructuresAhead(void* context, ref Graph graph, Executor executor) {
    (cast(StructureHost*) context).settleAhead(graph, executor);
}

void forgetAskedStructures(void* context) {
    (cast(StructureHost*) context).tiles.forgetAsked();
}

bool areStructuresSettled(const(void)* context) {
    return (cast(const(StructureHost)*) context).tiles.isSettled();
}

AheadStart startStructuresAhead(void* context, ref Graph graph, const(uint)[] candidates, Executor executor, Allowance allowance) {
    return (cast(StructureHost*) context).startAhead(graph, candidates, executor, allowance);
}

AheadPass finishStructuresAhead(void* context, ref Graph graph, Executor executor) {
    return (cast(StructureHost*) context).finishAhead(graph, executor);
}

void releaseStructureHost(void* context) {
    StructureHost* host = cast(StructureHost*) context;
    host.release();
    free(host);
}

struct TileCounts {
    uint prepared;
    uint fallback;
    uint repainted;
    uint replanned;
    uint sprouts;
}

TileCounts tileCounts(ref const Graph graph) {
    const(StructureHost)* host = worldHost(graph);
    if (host is null) {
        return TileCounts.init;
    } else {
        const(TileWork)* tiles = &host.tiles;
        return TileCounts(tiles.preparedTiles, tiles.fallbackTiles, tiles.repaintedTiles, tiles.replannedCandidates, host.waiting);
    }
}

AheadTally aheadTally(ref const Graph graph) {
    const(StructureHost)* host = worldHost(graph);
    if (host is null) {
        return AheadTally.init;
    } else {
        return host.tiles.tally;
    }
}

PaintTally[PaintedAs.max + 1] paintTallies(ref const Graph graph) {
    PaintTally[PaintedAs.max + 1] tallies;
    const(StructureHost)* structures = worldHost(graph);
    if (structures !is null) {
        foreach (host; structures.tiles.hosts.slice()) {
            foreach (kind, ref tally; host.tallies) {
                tallies[kind].tiles += tally.tiles;
                tallies[kind].ms += tally.ms;
            }
        }
    }
    return tallies;
}

void collectKindTallies(ref const Graph graph, ref Array!KindTally into) {
    const(StructureHost)* structures = worldHost(graph);
    if (structures !is null) {
        foreach (host; structures.tiles.hosts.slice()) {
            foreach (tally; host.kinds.slice()) {
                into.addTally(tally);
            }
        }
    }
}

const(TileCalls)* tileCallsOf(ref const Graph graph) {
    assert(worldHost(graph) !is null);
    return &worldHost(graph).calls;
}

const(TileCalls)* lampCallsOf(ref const Graph graph) {
    assert(worldHost(graph) !is null);
    return &worldHost(graph).lamps;
}

void collectWaitingGrowth(ref Graph graph, ref Array!NodeId into) {
    StructureHost* host = worldHost(graph);
    if (host !is null) {
        foreach (ref const id, ref list; host.sprouts) {
            into.append(id);
        }
    }
}

StructureProblem growthProblem(ref const Graph graph) {
    const(StructureHost)* host = worldHost(graph);
    if (host is null) {
        return StructureProblem.init;
    } else {
        return host.problem;
    }
}
