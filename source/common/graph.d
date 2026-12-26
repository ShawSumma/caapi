module common.graph;

import core.atomic : MemoryOrder, atomicLoad, atomicStore;
import core.bitop : bsf;
import core.stdc.stdlib : calloc, free;
import base.array : Array;
import base.clock : Allowance, Deadline;
import base.hashmap : FIBONACCI_MULTIPLIER, HashMap, Present;
import base.limbo : Limbo;
import base.maybe : Maybe, MaybeIndex;
import base.murmur : Hash128, murmurHash3;
import base.parallel : Executor;
import base.readiness : Readiness;
import base.slab : FreeIndices, Slab;
import common.cells : CellStore;
import common.chunks : Cause, ChunkStore, Registration, Wake, wakeOf;
import common.content.load : Loaded;
import common.edits : EditStore;
import common.finish : Finish;
import common.material : Materials;
import common.neighbors : needsMesh;
import common.node : Awaited, ChunkLayout, ChunkSlot, ChunkState, Drawn, GROUND_PART, Glow, RELIEF_PART;
import common.position : Position;
import common.signs : SignStore;
import common.view : GraphView, SlotKey, ThreadViews, VIRTUAL;
import common.worldgen.blueprint : Blueprint;
import common.worldgen.building : Building, BuildingPlan;
import common.worldgen.generation : NodeState, Worldgen;
import common.worldgen.horospheres : Fill, Horospheres, plainKind;
import common.worldgen.palette : Palette;
import common.worldgen.store : AheadPass, AheadStart, NodeMark, StructureStore, unpin;
import common.worldgen.structure : PAINT_REACH, ensureAnchorSlot, finalizeStructure;
import geometry.honeycomb : BEYOND_TOLERANCE, CORNER_COUNT, Corner, FACE_COUNT, Face, adjacentFaces, faceBit, faces, mirror, normal;
import geometry.lorentz : Point;

enum size_t NODE_ID_BYTES = 16;

struct NodeId {
    Hash128 value;

    size_t toHash() const {
        return cast(size_t)(value.first + value.second * FIBONACCI_MULTIPLIER);
    }

    ulong spice() const {
        return value.first ^ value.second;
    }
}

enum NodeId ROOT_NODE = NodeId(Hash128(1, 1));
enum uint MOST_PARENTS = 3;
enum ushort ALL_FACES = (1u << FACE_COUNT) - 1;
enum uint DISCARDS_PER_FRAME = 256;

enum NodeContent : ubyte {
    unknown,
    empty,
    holding,
    shallow,
    deep,
}

enum Exposure : ubyte {
    unjudged,
    unburied,
    mixed,
    buried,
    clear,
}

enum MeshReach : ubyte {
    faces,
    surroundings,
}

enum SlotUse : ubyte {
    free,
    live,
}

enum Overlap : ubyte {
    joined,
    pipelined,
}

enum Quiet : ubyte {
    flowing,
    wanted,
}

struct Node {
    NodeId id;
    MaybeIndex!uint[FACE_COUNT] neighbors;
    uint depth;
    ushort parentFaces;
    ushort liveChildren;
    ushort references;
    NodeContent content;
    Exposure exposure;
    Readiness state;
    SlotUse use;

    bool hasState() const {
        return atomicLoad!(MemoryOrder.acq)(*cast(const(ubyte)*) &state) == Readiness.ready;
    }

    void publishState() {
        atomicStore!(MemoryOrder.rel)(*cast(ubyte*) &state, cast(ubyte) Readiness.ready);
    }
}

struct ParentEntry {
    uint slot;
    Face side;
}

struct ParentList {
    ParentEntry[MOST_PARENTS] links;
    uint count;
}

struct Finishing {
    uint slot;
    uint parent;
}

bool isOnFace(Corner corner, Face face) {
    Face[3] around = corner.faces;
    return around[0] == face || around[1] == face || around[2] == face;
}

ushort childParentFaces(ushort parentFaces, Face face) {
    return cast(ushort)((parentFaces & adjacentFaces(face)) | faceBit(face));
}

NodeId childId(NodeId firstParent, Face face) {
    ubyte[NODE_ID_BYTES + 1] hashInput;
    hashInput[0 .. NODE_ID_BYTES] = (cast(const(ubyte)*) &firstParent.value)[0 .. NODE_ID_BYTES];
    hashInput[NODE_ID_BYTES] = face;
    return NodeId(murmurHash3(hashInput[]));
}

Maybe!Face farthestFaceBeyond(Point!float point, ushort allowed) {
    Maybe!Face farthest;
    float most = BEYOND_TOLERANCE * point.v.c[3];
    foreach (index; 0 .. FACE_COUNT) {
        float beyond = normal(cast(Face) index).minkowski(point.v);
        if ((allowed & (1u << index)) != 0 && beyond > most) {
            most = beyond;
            farthest = Maybe!Face.of(cast(Face) index);
        }
    }
    return farthest;
}

void eachSlotStore(alias act)(ref Graph graph) {
    act(graph.nodes);
    act(graph.states);
    act(graph.chunks.blocks);
    act(graph.structures.nodes);
    act(graph.horospheres.nodes);
    act(graph.horospheres.rises);
}

struct Graph {
    Slab!Node nodes;
    Slab!NodeState states;
    HashMap!(NodeId, uint) slots;
    FreeIndices freeSlots;
    ChunkStore chunks;
    EditStore edits;
    SignStore signs;
    CellStore!Finish finishes;
    StructureStore structures;
    Horospheres horospheres;
    GraphView ownView;
    GraphView risingView;
    ThreadViews threadViews;
    Worldgen worldgen;
    ChunkLayout layout;
    uint slotCount;
    uint liveCount;
    uint madeNodes;
    uint anchorSlot;
    uint climateEra;
    MeshReach meshReach;
    Overlap overlap;
    Quiet quiet;
    Limbo* limbo;
    const(Loaded)* loaded;

    static Graph make(ubyte dimension, Worldgen chosen, const(Loaded)* loaded) {
        Graph graph;
        graph.climateEra = 1;
        graph.loaded = loaded;
        graph.limbo = cast(Limbo*) calloc(1, Limbo.sizeof);
        graph.bindView();
        graph.layout = ChunkLayout.make(dimension, chosen.shape);
        graph.worldgen = chosen;
        eachSlotStore!((ref store) { store.reserveFor(VIRTUAL); })(graph);
        graph.slots.admitSteppedReaders(graph.limbo);
        graph.structures.admitReaders(graph.limbo);
        graph.horospheres.admitReaders(graph.limbo);
        graph.horospheres.plainRoot = plainKind(Fill.flat);
        graph.structures.blueprint = Blueprint.make(dimension, graph.limbo);
        uint root = graph.addNode(ROOT_NODE, 0, 0);
        graph.anchorSlot = root;
        if (chosen.hasStructure()) {
            graph.anchorSlot = graph.ensureAnchorSlot();
        }
        graph.reference(root);
        graph.reference(graph.anchorSlot);
        return graph;
    }

    void bindView() {
        ownView.graph = &this;
        ownView.owner = &this;
    }

    ref const(Palette) palette() const return {
        return loaded.palette;
    }

    ref const(Materials) materials() const return {
        return loaded.materials;
    }

    ref GraphView view() return {
        assert(ownView.owner is &this);
        return ownView;
    }

    pragma(inline, true) inout(Node)* nodeAt(uint slot) inout {
        return nodes.at(slot);
    }

    bool isLive(uint slot) const {
        return nodeAt(slot).use == SlotUse.live;
    }

    MaybeIndex!uint slotOf(NodeId id) const {
        const(uint)* found = slots.find(id);
        if (found is null) {
            return MaybeIndex!uint.init;
        } else {
            return MaybeIndex!uint.of(*found);
        }
    }

    pragma(inline, true) NodeId idAt(uint slot) const {
        return nodeAt(slot).id;
    }

    uint depthOf(uint slot) const {
        return nodeAt(slot).depth;
    }

    pragma(inline, true) MaybeIndex!uint neighborSlot(uint slot, Face face) const {
        return MaybeIndex!uint(atomicLoad!(MemoryOrder.acq)(nodeAt(slot).neighbors[face].bits));
    }

    Maybe!NodeId neighbor(NodeId node, Face face) const {
        MaybeIndex!uint found = neighborSlot(slotOf(node).value, face);
        if (found.exists) {
            return Maybe!NodeId.of(idAt(found.value));
        } else {
            return Maybe!NodeId.init;
        }
    }

    bool isParentFace(uint slot, Face face) const {
        return (nodeAt(slot).parentFaces & faceBit(face)) != 0;
    }

    ParentList parents(uint slot) const {
        ParentList list;
        const(Node)* node = nodeAt(slot);
        uint remaining = node.parentFaces;
        while (remaining != 0) {
            uint face = bsf(remaining);
            remaining &= remaining - 1;
            list.links[list.count] = ParentEntry(node.neighbors[face].value, cast(Face) face);
            list.count += 1;
        }
        return list;
    }

    uint addNode(NodeId id, uint depth, ushort parentFaces) {
        ParentList none;
        return placeNode(id, depth, parentFaces, none);
    }

    uint placeNode(NodeId id, uint depth, ushort parentFaces, ref const ParentList list) {
        uint slot = slotCount;
        if (!freeSlots.isEmpty()) {
            slot = freeSlots.takeLowest();
        } else {
            slotCount += 1;
            eachSlotStore!((ref store) { store.ensure(slotCount); })(this);
        }
        Node* added = nodeAt(slot);
        *added = Node.init;
        added.id = id;
        added.depth = depth;
        added.parentFaces = parentFaces;
        added.use = SlotUse.live;
        foreach (link; list.links[0 .. list.count]) {
            added.neighbors[link.side] = MaybeIndex!uint.of(link.slot);
        }
        liveCount += 1;
        madeNodes += 1;
        slots.insert(id, slot);
        foreach (link; list.links[0 .. list.count]) {
            Node* parent = nodeAt(link.slot);
            parent.liveChildren += 1;
            atomicStore!(MemoryOrder.rel)(parent.neighbors[link.side].bits, MaybeIndex!uint.of(slot).bits);
        }
        return slot;
    }

    void removeNode(uint slot) {
        ParentList list = parents(slot);
        foreach (link; list.links[0 .. list.count]) {
            Node* parent = nodeAt(link.slot);
            parent.neighbors[link.side] = MaybeIndex!uint.init;
            parent.liveChildren -= 1;
        }
        slots.remove(idAt(slot));
        *nodeAt(slot) = Node.init;
        freeSlots.add(slot);
        eachSlotStore!((ref store) { store.note(slot, 1); })(this);
        liveCount -= 1;
    }

    void discardFreed() {
        uint calls = DISCARDS_PER_FRAME;
        chunks.discardFreed(calls);
        eachSlotStore!((ref store) { store.discardNoted(freeSlots, slotCount, 1, calls); })(this);
    }

    uint ensureNeighborSlot(uint slot, Face face) {
        MaybeIndex!uint existing = neighborSlot(slot, face);
        if (existing.exists) {
            return existing.value;
        } else {
            return addChild(slot, face);
        }
    }

    uint addChild(uint slot, Face face) {
        ushort parentFaces = childParentFaces(nodeAt(slot).parentFaces, face);
        ParentList list;
        uint remaining = parentFaces;
        while (remaining != 0) {
            Face through = cast(Face) bsf(remaining);
            remaining &= remaining - 1;
            uint parent = slot;
            if (through != face) {
                parent = ensureNeighborSlot(neighborSlot(slot, through).value, face);
            }
            list.links[list.count] = ParentEntry(parent, through);
            list.count += 1;
        }
        NodeId id = childId(idAt(list.links[0].slot), list.links[0].side);
        assert(!slotOf(id).exists);
        uint child = placeNode(id, depthOf(slot) + 1, parentFaces, list);
        foreach (link; list.links[0 .. list.count]) {
            wakeMade(Awaited(link.slot, cast(ubyte)(CORNER_COUNT + link.side)), child, link.side, list.count);
            wakeMade(Awaited(link.slot, cast(ubyte)(RELIEF_PART + link.side)), child, link.side, list.count);
        }
        return child;
    }

    void wakeMade(Awaited face, uint child, Face side, uint parentCount) {
        ulong before = chunks.waits.requeued;
        chunks.waits.take(face, chunks.waits.woken);
        foreach (woken; chunks.waits.woken.slice()) {
            if (woken.registration == Registration.meshed && face.part < RELIEF_PART && parentCount == 1) {
                foreach (index; 0 .. CORNER_COUNT) {
                    if (isOnFace(cast(Corner) index, side)) {
                        chunks.waits.await(Awaited(child, cast(ubyte) index), woken.waiter, Registration.meshed);
                    }
                }
            } else {
                requeueWaiter(woken.waiter);
            }
        }
        chunks.waits.woken.clear();
        chunks.waits.requeuedBy[Wake.face] += chunks.waits.requeued - before;
    }

    void wakeWaiters(Awaited awaited) {
        ulong before = chunks.waits.requeued;
        chunks.waits.take(awaited, chunks.waits.woken);
        foreach (woken; chunks.waits.woken.slice()) {
            requeueWaiter(woken.waiter);
        }
        chunks.waits.woken.clear();
        chunks.waits.requeuedBy[wakeOf(awaited)] += chunks.waits.requeued - before;
    }

    void wakePutOff(Awaited awaited) {
        ulong before = chunks.waits.requeued;
        chunks.waits.take(awaited, chunks.waits.woken);
        foreach (woken; chunks.waits.woken.slice()) {
            if (woken.registration == Registration.putOff) {
                requeueWaiter(woken.waiter);
            } else {
                chunks.waits.await(awaited, woken.waiter, woken.registration);
            }
        }
        chunks.waits.woken.clear();
        chunks.waits.requeuedBy[Wake.putOff] += chunks.waits.requeued - before;
    }

    void requeueWaiter(ChunkSlot waiter) {
        if (isLive(waiter.slot)) {
            ChunkState state = chunks.at(waiter).state;
            if (state == ChunkState.dropped || state == ChunkState.generating) {
                chunks.existing(waiter).markRemesh();
            } else if (!chunks.at(waiter).isQueued && (this.needsMesh(waiter) || chunks.at(waiter).drawn == Drawn.partial)) {
                chunks.queue(waiter);
                chunks.waits.requeued += 1;
            }
        }
    }

    void reference(uint slot) {
        nodeAt(slot).references += 1;
    }

    void unreference(uint slot) {
        nodeAt(slot).references -= 1;
    }

    Position normalized(Position start) const {
        uint slot = slotOf(start.node).value;
        Point!float point = start.local * Point!float.origin();
        Maybe!Face face = farthestFaceBeyond(point, linkedFaces(slot));
        while (face.exists) {
            slot = neighborSlot(slot, face.value).value;
            start.local = mirror(face.value) * start.local;
            point = start.local * Point!float.origin();
            face = farthestFaceBeyond(point, linkedFaces(slot));
        }
        return Position(idAt(slot), start.local);
    }

    ushort linkedFaces(uint slot) const {
        ushort linked = 0;
        foreach (index; 0 .. FACE_COUNT) {
            if (nodeAt(slot).neighbors[index].exists) {
                linked |= faceBit(cast(Face) index);
            }
        }
        return linked;
    }

    Position ensureNormalized(Position start) {
        return view.ensureNormalized(start);
    }

    ref const(NodeState) stateAt(uint slot) const {
        assert(nodeAt(slot).hasState);
        return *states.at(slot);
    }

    const(NodeState)* ensureState(uint slot) {
        if (!nodeAt(slot).hasState) {
            *states.at(slot) = NodeState.fromParents(view, slot);
            nodeAt(slot).publishState();
            wakeWaiters(Awaited(slot, GROUND_PART));
        }
        return states.at(slot);
    }

    void settleQuiet() {
        structures.settle();
        horospheres.settle();
        limbo.empty();
    }

    bool isAheadSettled() const {
        return structures.grower.isAheadSettled is null || structures.grower.isAheadSettled(structures.grower.context);
    }

    void settleAhead(Executor executor) {
        if (structures.grower.settleAhead !is null) {
            structures.grower.settleAhead(structures.grower.context, this, executor);
        }
    }

    void forgetAsked() {
        if (structures.grower.forgetAsked !is null) {
            structures.grower.forgetAsked(structures.grower.context);
        }
    }

    void markChanged(ChunkSlot chunk) {
        if (!chunks.at(chunk).isQueued && this.needsMesh(chunk)) {
            chunks.queue(chunk);
        }
    }

    void markChangedBy(ChunkSlot chunk, Cause cause) {
        if (this.needsMesh(chunk)) {
            chunks.queueFor(chunk, cause);
        }
    }

    void bury(uint slot) {
        if (nodeAt(slot).content != NodeContent.deep) {
            ensureState(slot);
            nodeAt(slot).content = NodeContent.deep;
            chunks.buried.append(slot);
        }
    }

    bool isFinished(uint slot) const {
        return structures.at(slot).isFinished;
    }

    size_t coverAncestors(const(uint)[] slots, Deadline deadline) {
        size_t covering = 0;
        if (structures.grower.coverAll !is null) {
            Array!uint uncovered;
            Array!uint stack;
            HashMap!(SlotKey, Present) seen;
            foreach (slot; slots) {
                pushUnfinishedParents(slot, stack, seen);
            }
            while (stack.length > 0) {
                uint top = stack.ptr[stack.length - 1];
                stack.length -= 1;
                if (!structures.at(top).isPainted) {
                    uncovered.append(top);
                }
                pushUnfinishedParents(top, stack, seen);
            }
            covering = uncovered.length;
            if (uncovered.length > 0) {
                structures.grower.coverAll(structures.grower.context, this, uncovered.slice(), deadline);
            }
            uncovered.release();
            stack.release();
            seen.release();
        }
        return covering;
    }

    bool probeCovered(uint slot) {
        size_t lacking = coverAncestors((&slot)[0 .. 1], Deadline.init);
        if (structures.grower.coverAll !is null && !structures.at(slot).isPainted) {
            structures.grower.coverAll(structures.grower.context, this, (&slot)[0 .. 1], Deadline.init);
            lacking += 1;
        }
        return lacking == 0;
    }

    void pushUnfinishedParents(uint slot, ref Array!uint stack, ref HashMap!(SlotKey, Present) seen) {
        ParentList list = parents(slot);
        foreach (link; list.links[0 .. list.count]) {
            if (!isFinished(link.slot) && seen.find(SlotKey(link.slot)) is null) {
                seen.insert(SlotKey(link.slot), Present.init);
                stack.append(link.slot);
            }
        }
    }

    bool ensureStructureAt(uint slot) {
        if (!isFinished(slot)) {
            Array!Finishing stack;
            stack.append(Finishing(slot, 0));
            while (stack.length > 0) {
                Finishing* top = &stack.ptr[stack.length - 1];
                ParentList list = parents(top.slot);
                if (top.parent < list.count) {
                    uint parent = list.links[top.parent].slot;
                    top.parent += 1;
                    if (!isFinished(parent)) {
                        stack.append(Finishing(parent, 0));
                    }
                } else {
                    uint done = top.slot;
                    stack.length -= 1;
                    finishStructure(done);
                }
            }
            stack.release();
        }
        return structures.at(slot).needsBuilding();
    }

    void sproutAt(uint slot) {
        if (structures.grower.sprout !is null && ownView.isSproutDue(slot)) {
            structures.at(slot).marks.clear(NodeMark.sprouting);
            structures.grower.sprout(structures.grower.context, this, slot);
            structures.at(slot).marks.clear(NodeMark.sprouting);
        }
    }

    void finishStructure(uint slot) {
        growBefore(depthOf(slot));
        sproutAt(slot);
        if (structures.grower.cover !is null && !structures.at(slot).isPainted) {
            structures.grower.cover(structures.grower.context, this, (&slot)[0 .. 1], Deadline.init);
        }
        structures.at(slot).marks.clear(NodeMark.lapsed);
        this.finalizeStructure(slot);
        structures.at(slot).marks.set(NodeMark.finished);
    }

    bool hasPainter() const {
        return structures.grower.paintAhead !is null;
    }

    AheadStart paintAhead(const(uint)[] candidates, Executor executor, Allowance allowance) {
        if (hasPainter && candidates.length > 0) {
            return structures.grower.paintAhead(structures.grower.context, this, candidates, executor, allowance);
        } else {
            return AheadStart.none;
        }
    }

    AheadStart startAhead(const(uint)[] candidates, Executor executor, Allowance allowance) {
        if (structures.grower.startAhead !is null && candidates.length > 0) {
            return structures.grower.startAhead(structures.grower.context, this, candidates, executor, allowance);
        } else {
            return AheadStart.none;
        }
    }

    AheadPass finishAhead(Executor executor) {
        if (structures.grower.finishAhead !is null) {
            return structures.grower.finishAhead(structures.grower.context, this, executor);
        } else {
            return AheadPass.none;
        }
    }

    void pumpAhead(Executor executor) {
        if (overlap == Overlap.pipelined) {
            finishAhead(executor);
        }
    }

    void growBefore(uint depth) {
        uint through = depth + PAINT_REACH;
        if (structures.grower.grow !is null && through >= structures.grownBelow) {
            structures.grownBelow = through + 1;
            structures.grower.grow(structures.grower.context, this, cast(int) through);
        }
    }

    void restoreBrushes(uint slot) {
        restoreBrushesOf((&slot)[0 .. 1], Deadline.init);
    }

    bool probeRestored(uint slot) {
        return structures.grower.probeRestored is null || structures.grower.probeRestored(structures.grower.context, this, slot);
    }

    size_t restoreBrushesOf(const(uint)[] slots, Deadline deadline) {
        if (structures.grower.cover !is null && slots.length > 0) {
            return structures.grower.cover(structures.grower.context, this, slots, deadline);
        } else {
            return slots.length;
        }
    }

    const(Building)* ensureBuildingAt(uint slot) {
        if (structures.buildingAt(slot) is null) {
            ensureStructureAt(slot);
            BuildingPlan plan = planBuilding(slot);
            structures.storeBuilding(slot, Building.make(plan));
            plan.release();
        }
        return structures.buildingAt(slot);
    }

    BuildingPlan planBuilding(uint slot) {
        restoreBrushes(slot);
        BuildingPlan plan = BuildingPlan.make(this, slot);
        this.unpin(slot);
        return plan;
    }

    void release() {
        structures.release();
        chunks.release();
        edits.release();
        signs.release();
        finishes.release();
        horospheres.release();
        nodes.release();
        states.release();
        slots.release();
        freeSlots.release();
        ownView.release();
        risingView.release();
        threadViews.release();
        limbo.release();
        free(limbo);
        limbo = null;
        slotCount = 0;
        liveCount = 0;
    }
}
