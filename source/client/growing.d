module client.growing;

import core.stdc.stdlib : free, malloc;
import base.array : Array;
import base.clock : Allowance, Deadline;
import base.maybe : Maybe;
import base.parallel : Executor;
import client.calls : TileCalls;
import client.plugins : Worlds;
import client.structures : PLAIN_LOOK, StructureHost, StructureProblem, UNKNOWN_LOOK;
import client.tilework : TileWork;
import common.graph : Graph, NodeId;
import common.look : Look, lookNamed;
import common.view : GraphView;
import common.worldgen.generation : StructureWorld, Worldgen;
import common.worldgen.horospheres : HorosphereId;
import common.worldgen.store : AheadPass, AheadStart, Grower;
import common.worldgen.structure : rootSite;
import contract.site : Site;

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
    return Worldgen.fromStructure(StructureWorld.fromName(worlds.allNames()[index]));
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

StructureProblem placeWorldStructure(ref Graph graph, const(Worlds)* worlds) {
    StructureProblem problem = placeDeclaredStructure(graph, worlds);
    Maybe!Look sky = lookNamed(graph.loaded.graph, PLAIN_LOOK);
    if (!problem.isPresent && !sky.exists) {
        problem = StructureProblem.fromMessage(PLAIN_LOOK, UNKNOWN_LOOK);
    } else if (!problem.isPresent) {
        if (graph.structures.blueprint.look.name.length == 0) {
            graph.structures.blueprint.look = sky.value;
        }
        foreach (ref kind; graph.horospheres.kinds.slice()) {
            if (kind.look.name.length == 0) {
                kind.look = sky.value;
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
        host.build(rootSite(graph.anchorSlot));
        StructureProblem problem = host.problem;
        if (problem.isPresent || !(host.nextKey < host.queue.length || host.waiting > 0 || host.hasCover() || host.sights.length > 0 || host.calls.sowings.length > 0)) {
            releaseStructureHost(host);
        } else {
            graph.structures.grower = Grower(&growStructures, &sproutStructures, &isSeedDueAt, &coverStructures, &coverAllStructures, &paintStructuresAhead, &startStructuresAhead, &finishStructuresAhead, &settleStructuresAhead, &areStructuresSettled, &releaseStructureHost, host);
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

void coverAllStructures(void* context, ref Graph graph, const(uint)[] slots, Deadline deadline) {
    (cast(StructureHost*) context).coverAll(graph, slots, deadline);
}

AheadStart paintStructuresAhead(void* context, ref Graph graph, const(uint)[] candidates, Executor executor, Allowance allowance) {
    return (cast(StructureHost*) context).paintAhead(graph, candidates, executor, allowance);
}

void settleStructuresAhead(void* context, ref Graph graph, Executor executor) {
    (cast(StructureHost*) context).settleAhead(graph, executor);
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
