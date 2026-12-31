module common.worldgen.store;

import core.atomic : MemoryOrder, atomicLoad, atomicStore;
import core.stdc.string : memcpy;
import base.array : Array;
import base.clock : Allowance, Deadline;
import base.hashmap : HashMap;
import base.limbo : Limbo;
import base.maybe : MaybeIndex;
import base.parallel : Executor;
import base.slab : Run, RunPool, Slab, runClass;
import common.graph : Graph, NodeId;
import common.view : GraphView;
import common.worldgen.blueprint : Blueprint, CellBox, EdgeRecord, LineEdge, PaintOwner, Painted, TileRecord, ZoneRef, edgeOf;
import common.worldgen.building : Building;
import common.worldgen.horospheres : HorosphereId, ROOT;
import common.worldgen.strokes : Stroke, StrokeReached, Strokes;
import common.worldgen.structure : LineTouch;
import base.flags : Flags;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT;

enum uint TILE_IDLE_SWEEPS = 60;

enum AheadPass : ubyte {
    none,
    finished,
}

enum AheadStart : ubyte {
    none,
    painting,
}

struct Grower {
    void function(void* context, ref Graph graph, int through) grow;
    void function(void* context, ref Graph graph, uint slot) sprout;
    bool function(void* context, ref GraphView view, uint slot) isSeedDue;
    bool function(void* context, ref GraphView view, uint slot, Corner chunk, HorosphereId ground) isClearing;
    size_t function(void* context, ref Graph graph, const(uint)[] slots, Deadline deadline) cover;
    bool function(void* context, ref Graph graph, uint slot) probeRestored;
    void function(void* context, ref Graph graph, const(uint)[] slots, Deadline deadline) coverAll;
    AheadStart function(void* context, ref Graph graph, const(uint)[] candidates, Executor executor, Allowance allowance) paintAhead;
    AheadStart function(void* context, ref Graph graph, const(uint)[] candidates, Executor executor, Allowance allowance) startAhead;
    AheadPass function(void* context, ref Graph graph, Executor executor) finishAhead;
    void function(void* context, ref Graph graph, Executor executor) settleAhead;
    void function(void* context) forgetAsked;
    bool function(const(void)* context) isAheadSettled;
    void function(void* context) release;
    void* context;
}

bool isCleared(ref GraphView view, uint slot, Corner chunk, HorosphereId ground) {
    const(Grower)* grower = &view.graph.structures.grower;
    return grower.isClearing !is null && grower.isClearing(cast(void*) grower.context, view, slot, chunk, ground);
}

struct TileKey {
    NodeId node;
    ubyte feature;

    size_t toHash() const {
        return node.toHash() ^ feature;
    }
}

enum NodeMark : ubyte {
    finished,
    inStructure,
    strokes,
    pinning,
    covered,
    buildingQueued,
    buildingUrgent,
    sprouting,
    lapsed,
    restoring,
    unzoned,
}

enum Membership : ubyte {
    unknown,
    outside,
    inside,
}

enum ubyte FIRST_EDGE_FEATURE = FACE_COUNT + CORNER_COUNT;
enum uint EDGE_FEATURES = CORNER_COUNT * 3;

enum ubyte FIRST_FOOT_FEATURE = FIRST_EDGE_FEATURE + EDGE_FEATURES;
enum ubyte FIRST_CROWN_FEATURE = FIRST_FOOT_FEATURE + CORNER_COUNT;

static assert(EDGE_FEATURES <= ulong.sizeof * 8);
static assert(CORNER_COUNT <= uint.sizeof * 8);

bool isEdgeFeature(ubyte feature) {
    return feature >= FIRST_EDGE_FEATURE && feature < FIRST_FOOT_FEATURE;
}

bool isCrownFeature(ubyte feature) {
    return feature >= FIRST_CROWN_FEATURE;
}

ulong edgeBit(ubyte feature) {
    return 1UL << (feature - FIRST_EDGE_FEATURE);
}

uint crownBit(ubyte feature) {
    return 1U << (feature - FIRST_CROWN_FEATURE);
}

struct NodeStructure {
    align(ulong.sizeof) Run touches;
    ulong blankEdges;
    MaybeIndex!uint building;
    MaybeIndex!uint tiles;
    uint blankCrowns;
    Flags!NodeMark marks;

    bool isBlank(ubyte feature) const {
        if (isEdgeFeature(feature)) {
            return (blankEdges & edgeBit(feature)) != 0;
        } else {
            return (blankCrowns & crownBit(feature)) != 0;
        }
    }

    void markBlank(ubyte feature) {
        if (isEdgeFeature(feature)) {
            blankEdges |= edgeBit(feature);
        } else {
            blankCrowns |= crownBit(feature);
        }
    }

    bool isFinished() const {
        return marks.has(NodeMark.finished);
    }

    bool isInStructure() const {
        return marks.has(NodeMark.inStructure);
    }

    bool isPinning() const {
        return marks.has(NodeMark.pinning);
    }

    bool isCovered() const {
        return marks.has(NodeMark.covered);
    }

    bool isLapsed() const {
        return marks.has(NodeMark.lapsed);
    }

    bool isPainted() const {
        return isCovered && !isLapsed;
    }

    bool isRestoring() const {
        return marks.has(NodeMark.restoring);
    }

    bool isUnzoned() const {
        return marks.has(NodeMark.unzoned);
    }

    bool isBuildingQueued() const {
        return marks.has(NodeMark.buildingQueued);
    }

    bool isBuildingUrgent() const {
        return marks.has(NodeMark.buildingUrgent);
    }

    bool needsBuilding() const {
        return marks.has(NodeMark.inStructure) || marks.has(NodeMark.strokes);
    }

    Membership membership() const {
        if (isInStructure) {
            return Membership.inside;
        } else {
            return Membership.outside;
        }
    }
}

struct StructureStore {
    Slab!NodeStructure nodes;
    RunPool!LineTouch touches;
    HashMap!(NodeId, Run) pending;
    RunPool!LineTouch pendingTouches;
    HashMap!(TileKey, uint) tiledFaces;
    Array!LineTouch scratch;
    Slab!Building buildings;
    Array!uint freeBuildings;
    Blueprint blueprint;
    Strokes strokes;
    Grower grower;
    uint buildingCount;
    uint grownBelow;

    void admitReaders(Limbo* retired) {
        touches.admitReaders(retired);
        tiledFaces.admitSteppedReaders(retired);
        buildings.admitReaders(retired);
    }

    void settle() {
        touches.settle();
        blueprint.settle();
    }

    ref inout(NodeStructure) at(uint slot) inout return {
        return *nodes.at(slot);
    }

    const(LineTouch)[] touchesAt(uint slot) const {
        ulong bits = atomicLoad!(MemoryOrder.acq)(*cast(const(ulong)*) &at(slot).touches);
        return touches.slice(*cast(const(Run)*) &bits);
    }

    void setTouches(uint slot, const(LineTouch)[] found) {
        Run run = touches.reserve(cast(uint) found.length);
        memcpy(touches.slice(run).ptr, found.ptr, found.length * LineTouch.sizeof);
        atomicStore!(MemoryOrder.rel)(*cast(ulong*) &at(slot).touches, *cast(ulong*) &run);
        foreach (touch; found) {
            blueprint.lineStates[touch.line].touchers += 1;
        }
    }

    void addPending(NodeId id, LineTouch touch) {
        Run* found = pending.find(id);
        if (found is null) {
            Run made = pendingTouches.reserve(1);
            pendingTouches.slice(made)[0] = touch;
            pending.insert(id, made);
        } else if (found.length < 1u << runClass(found.length)) {
            found.length += 1;
            pendingTouches.slice(*found)[found.length - 1] = touch;
        } else {
            Run grown = pendingTouches.reserve(found.length + 1);
            memcpy(pendingTouches.slice(grown).ptr, pendingTouches.slice(*found).ptr, found.length * LineTouch.sizeof);
            pendingTouches.slice(grown)[found.length] = touch;
            pendingTouches.release(*found);
            *found = grown;
        }
    }

    const(LineTouch)[] pendingAt(NodeId id) const {
        const(Run)* found = pending.find(id);
        if (found is null) {
            return null;
        } else {
            return pendingTouches.slice(*found);
        }
    }

    bool holdsPending(NodeId id, LineEdge edge) const {
        const(LineTouch)[] touched = pendingAt(id);
        return pendingIndex(touched, edge) < touched.length;
    }

    void removePending(NodeId id, LineEdge edge) {
        Run* found = pending.find(id);
        LineTouch[] touched = pendingTouches.slice(*found);
        size_t index = pendingIndex(touched, edge);
        if (touched.length == 1) {
            pendingTouches.release(*found);
            pending.remove(id);
        } else {
            Run kept = pendingTouches.reserve(found.length - 1);
            LineTouch[] into = pendingTouches.slice(kept);
            memcpy(into.ptr, touched.ptr, index * LineTouch.sizeof);
            memcpy(into.ptr + index, touched.ptr + index + 1, (touched.length - index - 1) * LineTouch.sizeof);
            pendingTouches.release(*found);
            *found = kept;
        }
    }

    const(Building)* buildingAt(uint slot) const {
        MaybeIndex!uint building = at(slot).building;
        if (building.exists) {
            return buildings.at(building.value);
        } else {
            return null;
        }
    }

    void storeBuilding(uint slot, Building building) {
        assert(!at(slot).building.exists);
        uint index = buildingCount;
        if (freeBuildings.length > 0) {
            freeBuildings.length -= 1;
            index = freeBuildings.ptr[freeBuildings.length];
        } else {
            buildingCount += 1;
            buildings.ensure(buildingCount);
        }
        *buildings.at(index) = building;
        at(slot).building = MaybeIndex!uint.of(index);
    }

    void releaseBuilding(uint slot) {
        MaybeIndex!uint building = at(slot).building;
        if (building.exists) {
            buildings.at(building.value).release();
            freeBuildings.append(building.value);
            at(slot).building = MaybeIndex!uint.init;
        }
    }

    void linkTile(uint slot, uint tile) {
        blueprint.tiles[tile].nextOnFace = at(slot).tiles;
        at(slot).tiles = MaybeIndex!uint.of(tile);
    }

    void unlinkTile(uint slot, uint tile) {
        MaybeIndex!uint* link = &at(slot).tiles;
        while (link.value != tile) {
            link = &blueprint.tiles[link.value].nextOnFace;
        }
        *link = blueprint.tiles[tile].nextOnFace;
        blueprint.tiles[tile].nextOnFace = MaybeIndex!uint.init;
    }

    void forget(uint slot) {
        assert(!at(slot).tiles.exists);
        releaseBuilding(slot);
        foreach (touch; touchesAt(slot)) {
            blueprint.lineStates[touch.line].touchers -= 1;
            blueprint.forgetLineIfUnused(touch.line);
        }
        touches.release(at(slot).touches);
        at(slot) = NodeStructure.init;
    }

    void addStroke(ref GraphView view, PaintOwner owner, uint node, Stroke stroke) {
        uint run = blueprint.addStroke(owner, view.idAt(node), stroke);
        strokes.add(view, owner, run, node, stroke, blueprint.paintedBy(owner).reached);
    }

    void addReachedStroke(PaintOwner owner, NodeId node, Stroke stroke, const(StrokeReached)[] nodes) {
        uint run = blueprint.addStroke(owner, node, stroke);
        strokes.addReached(owner, run, nodes, blueprint.paintedBy(owner).reached);
    }

    void release() {
        if (grower.release !is null) {
            grower.release(grower.context);
        }
        grower = Grower.init;
        foreach (index; 0 .. buildingCount) {
            buildings.at(index).release();
        }
        nodes.release();
        touches.release();
        pending.release();
        pendingTouches.release();
        tiledFaces.release();
        scratch.release();
        buildings.release();
        freeBuildings.release();
        blueprint.release();
        strokes.release();
        buildingCount = 0;
    }
}

size_t pendingIndex(const(LineTouch)[] touched, LineEdge edge) {
    size_t index = 0;
    while (index < touched.length && (touched[index].line != edge.line || touched[index].level != edge.level)) {
        index += 1;
    }
    return index;
}

void pin(ref Graph graph, uint slot) {
    graph.structures.at(slot).marks.set(NodeMark.pinning);
    Blueprint* blueprint = &graph.structures.blueprint;
    foreach (touch; graph.structures.touchesAt(slot)) {
        blueprint.linePins[touch.line] += 1;
    }
}

void unpin(ref Graph graph, uint slot) {
    if (graph.structures.at(slot).isPinning) {
        graph.structures.at(slot).marks.clear(NodeMark.pinning);
        Blueprint* blueprint = &graph.structures.blueprint;
        foreach (touch; graph.structures.touchesAt(slot)) {
            blueprint.linePins[touch.line] -= 1;
            blueprint.forgetLineIfUnused(touch.line);
        }
    }
}

bool holdsTouch(ref const Graph graph, uint slot, LineTouch touch) {
    size_t index = 0;
    const(LineTouch)[] held = graph.structures.touchesAt(slot);
    while (index < held.length && held[index] != touch) {
        index += 1;
    }
    return index < held.length;
}

bool isTilePinned(ref const Graph graph, uint tile) {
    const(Blueprint)* blueprint = &graph.structures.blueprint;
    const(Painted)* painted = &blueprint.tiles[tile].painted;
    size_t run = 0;
    while (run < painted.runs.length && blueprint.linePins[painted.runs.ptr[run].line] == 0) {
        run += 1;
    }
    size_t reached = 0;
    while (reached < painted.reached.length && !graph.isPinning(painted.reached.ptr[reached])) {
        reached += 1;
    }
    return run < painted.runs.length || reached < painted.reached.length;
}

bool isPinning(ref const Graph graph, NodeId id) {
    MaybeIndex!uint slot = graph.slotOf(id);
    return slot.exists && graph.structures.at(slot.value).isPinning;
}

bool isTileIdle(ref const Graph graph, uint tile) {
    const(Blueprint)* blueprint = &graph.structures.blueprint;
    return blueprint.sweep - blueprint.liveUses.ptr[blueprint.tiles[tile].listIndex] > TILE_IDLE_SWEEPS && !graph.isTilePinned(tile);
}

struct TileDrops {
    uint dropped;
    uint forgotten;
}

TileDrops dropIdleTilesAt(ref Graph graph, uint slot) {
    TileDrops drops;
    MaybeIndex!uint next = graph.structures.at(slot).tiles;
    while (next.exists) {
        uint tile = next.value;
        next = graph.structures.blueprint.tiles[tile].nextOnFace;
        if (graph.isTileIdle(tile)) {
            graph.dropTile(tile);
            drops.dropped += 1;
            if (graph.isTileGone(tile)) {
                graph.forgetTile(tile);
                drops.forgotten += 1;
            }
        }
    }
    return drops;
}

void dropTile(ref Graph graph, uint tile) {
    StructureStore* structures = &graph.structures;
    structures.unlinkTile(graph.slotOf(structures.blueprint.tiles[tile].face).value, tile);
    foreach (id; structures.blueprint.tiles[tile].painted.reached.slice()) {
        structures.strokes.remove(id, PaintOwner.ofTile(tile));
        MaybeIndex!uint slot = graph.slotOf(id);
        if (slot.exists && !structures.at(slot.value).isFinished) {
            structures.at(slot.value).marks.clear(NodeMark.covered);
        }
    }
    HorosphereId horosphere = structures.blueprint.tiles[tile].horosphere;
    if (horosphere != ROOT) {
        graph.horospheres.horospheres.ptr[horosphere.index].tiles -= 1;
    }
    foreach (held; structures.blueprint.tiles[tile].zones.slice()) {
        graph.markUnzoned(held);
    }
    structures.blueprint.dropTile(tile);
}

void markUnzoned(ref Graph graph, ZoneRef held) {
    Blueprint* blueprint = &graph.structures.blueprint;
    CellBox box = blueprint.zones.ptr[held.zone].box;
    foreach (level; edgeOf(box.low.z, blueprint.dimension) .. edgeOf(box.high.z, blueprint.dimension) + 1) {
        const(EdgeRecord)* edge = blueprint.touchedEdges.find(LineEdge(held.line, level));
        if (edge !is null) {
            foreach (node; edge.nodes) {
                MaybeIndex!uint slot = graph.slotOf(node);
                if (slot.exists && graph.structures.at(slot.value).isFinished) {
                    graph.structures.at(slot.value).marks.set(NodeMark.unzoned);
                }
            }
        }
    }
}

bool isTileGone(ref const Graph graph, uint tile) {
    const(Blueprint)* blueprint = &graph.structures.blueprint;
    if (blueprint.tiles[tile].isRouted) {
        return false;
    } else {
        const(LineEdge)[] edges = blueprint.tiles[tile].edges.slice();
        size_t index = 0;
        while (index < edges.length && graph.isEdgeSettled(*blueprint.touchedEdges.find(edges[index]))) {
            index += 1;
        }
        return index == edges.length;
    }
}

bool isEdgeSettled(ref const Graph graph, ref const EdgeRecord record) {
    size_t index = 0;
    while (index < record.nodes.length && !graph.isTouchMissing(record.nodes[index], record.touches[index])) {
        index += 1;
    }
    return index == record.nodes.length;
}

bool isTouchMissing(ref const Graph graph, NodeId node, LineTouch touch) {
    MaybeIndex!uint slot = graph.slotOf(node);
    return slot.exists && graph.structures.at(slot.value).isFinished && !graph.holdsTouch(slot.value, touch);
}

void forgetTile(ref Graph graph, uint tile) {
    StructureStore* structures = &graph.structures;
    Blueprint* blueprint = &structures.blueprint;
    TileRecord* record = &blueprint.tiles[tile];
    structures.tiledFaces.remove(TileKey(record.face, record.feature));
    foreach (edge; record.edges.slice()) {
        bool unused = blueprint.releaseEdge(edge);
        if (unused) {
            foreach (node; blueprint.touchedEdges.find(edge).nodes) {
                if (structures.holdsPending(node, edge)) {
                    structures.removePending(node, edge);
                    MaybeIndex!uint slot = graph.slotOf(node);
                    if (slot.exists && !structures.at(slot.value).isFinished) {
                        structures.at(slot.value).marks.set(NodeMark.lapsed);
                    }
                }
            }
            blueprint.forgetEdge(edge);
        }
    }
    blueprint.freeTile(tile);
}
