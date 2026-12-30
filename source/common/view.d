module common.view;

import core.bitop : bsf;
import core.stdc.stdlib : free;
import base.array : Array;
import base.hashmap : HashMap, TABLE_MULTIPLIER;
import base.maybe : Maybe, MaybeIndex;
import base.readiness : Readiness;
import base.slab : Slab;
import common.graph : ALL_FACES, Graph, NodeId, ParentEntry, ParentList, childId, childParentFaces, farthestFaceBeyond;
import common.material : Materials;
import common.node : Awaited, ChunkLayout, GROUND_PART;
import common.position : Position;
import common.worldgen.blueprint : Blueprint;
import common.worldgen.building : Building;
import common.worldgen.burial : ReliefSpan;
import common.worldgen.climate : CubeClimate, KEPT_RINGS, KeptRing, NodeClimate;
import common.worldgen.generation : ChunkStructure, NodeState, Worldgen, climateFromParents;
import common.worldgen.grown : KeptTrees;
import common.worldgen.horospheres : CornerKey, GroundKey, Horosphere, HorosphereId, HorosphereRef, Horospheres, MOST_FORESEEING, Rise, RisingList, applyDiscoveries, ensureHorospheresAt, makeHorosphere, makeWantedHorospheres, risenHorosphere;
import common.worldgen.palette : Palette;
import common.worldgen.plane : Plane;
import common.worldgen.store : Membership, NodeMark, NodeStructure;
import common.worldgen.structure : ClaimKey;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT, Face, faceBit, mirror;
import geometry.lorentz : Point;

enum uint VIRTUAL = 1u << 31;

struct ViewNode {
    ParentList parents;
    MaybeIndex!uint[FACE_COUNT] children;
    NodeId id;
    NodeState state;
    NodeClimate climate;
    uint depth;
    ushort parentFaces;
    Readiness stateReadiness;
    Readiness climateReadiness;
}

enum Foresight : ubyte {
    blocking,
    provisional,
}

struct SideKey {
    uint node;
    Face side;

    size_t toHash() const {
        return cast(size_t) node * FACE_COUNT + side;
    }
}

struct SlotKey {
    uint slot;

    size_t toHash() const {
        return slot;
    }
}

struct SlotCorner {
    uint slot;
    Corner corner;

    size_t toHash() const {
        return cast(size_t) slot * CORNER_COUNT + corner;
    }
}

struct PlaneKey {
    uint slot;
    HorosphereId horosphere;

    size_t toHash() const {
        return slot * TABLE_MULTIPLIER ^ horosphere.bits;
    }
}

struct RefRange {
    uint start;
    uint count;
}

struct WantedHorosphere {
    uint start;
    uint pathStart;
    uint pathLength;
    HorosphereId parent;
    Corner corner;
    Rise rise;
    CornerKey key;
}

struct GraphView {
    const(Graph)* graph;
    Graph* owner;
    Array!ViewNode nodes;
    Array!WantedHorosphere wanted;
    Array!Face wantedPaths;
    HashMap!(NodeId, uint) virtualIds;
    HashMap!(SideKey, uint) missingChildren;
    HashMap!(SlotKey, NodeState) statesOfSlots;
    Array!uint statedSlots;
    Array!HorosphereRef refs;
    HashMap!(SlotKey, RefRange) refsOfNodes;
    HashMap!(PlaneKey, Plane) planes;
    Array!HorosphereId risingFound;
    HashMap!(GroundKey, RisingList) rising;
    HashMap!(SlotCorner, Rise) choices;
    Array!uint storedSlots;
    Array!GroundKey risingKeys;
    Array!SlotCorner choiceKeys;
    size_t settledWanted;
    Array!uint unsprouted;
    size_t settledUnsprouted;
    Slab!Horosphere foreseen;
    HashMap!(CornerKey, uint) foreseenOf;
    Array!HorosphereId realOf;
    HashMap!(NodeId, ReliefSpan) reliefSpans;
    HashMap!(CornerKey, uint) keptClimateOf;
    Array!CubeClimate keptClimates;
    KeptRing[KEPT_RINGS] keptRings;
    uint climateEra;
    uint seer;
    Foresight foresight;
    KeptTrees* keptTrees;

    ref const(Palette) palette() const return {
        return graph.loaded.palette;
    }

    ref const(Materials) materials() const return {
        return graph.loaded.materials;
    }

    void settleClimateEra() {
        if (climateEra != graph.climateEra) {
            reliefSpans.clear();
            keptClimateOf.clear();
            keptClimates.clear();
            foreach (ref kept; keptRings) {
                kept.node = Maybe!NodeId.init;
            }
            climateEra = graph.climateEra;
        }
    }

    bool isBlocked() const {
        final switch (foresight) {
            case Foresight.blocking:
                return wanted.length > settledWanted || unsprouted.length > settledUnsprouted;
            case Foresight.provisional:
                return unsprouted.length > settledUnsprouted;
        }
    }

    bool isSproutDue(uint node) {
        return graph.structures.at(node).marks.has(NodeMark.sprouting) || (graph.structures.grower.isSeedDue !is null && graph.structures.grower.isSeedDue(cast(void*) graph.structures.grower.context, this, node));
    }

    void ensureSproutedAt(uint node) {
        if (!isVirtual(node) && isSproutDue(node)) {
            if (owner !is null) {
                owner.sproutAt(node);
            } else {
                unsprouted.append(node);
            }
        }
    }

    static GraphView over(ref const Graph graph) {
        GraphView view;
        view.graph = &graph;
        return view;
    }

    void forget() {
        nodes.clear();
        virtualIds.clear();
        missingChildren.clear();
        statesOfSlots.clear();
        statedSlots.clear();
        refs.clear();
        refsOfNodes.clear();
        planes.clear();
        risingFound.clear();
        rising.clear();
        choices.clear();
        storedSlots.clear();
        risingKeys.clear();
        choiceKeys.clear();
        foreseenOf.clear();
        foreach (ref kept; keptRings) {
            kept.walk.restart();
        }
        settledWanted = wanted.length;
        settledUnsprouted = unsprouted.length;
    }

    void release() {
        unsprouted.release();
        nodes.release();
        wanted.release();
        wantedPaths.release();
        virtualIds.release();
        missingChildren.release();
        statesOfSlots.release();
        statedSlots.release();
        refs.release();
        refsOfNodes.release();
        planes.release();
        risingFound.release();
        rising.release();
        choices.release();
        storedSlots.release();
        risingKeys.release();
        choiceKeys.release();
        foreseen.release();
        foreseenOf.release();
        realOf.release();
        reliefSpans.release();
        keptClimateOf.release();
        keptClimates.release();
        free(keptTrees);
        keptTrees = null;
    }

    ref const(ChunkLayout) layout() const {
        return graph.layout;
    }

    ref const(Worldgen) worldgen() const {
        return graph.worldgen;
    }

    ref const(Horospheres) horospheres() const {
        return graph.horospheres;
    }

    ref const(Blueprint) blueprint() const {
        return graph.structures.blueprint;
    }

    static bool isVirtual(uint node) {
        return (node & VIRTUAL) != 0;
    }

    ref inout(ViewNode) virtualAt(uint node) inout {
        return nodes.ptr[node & ~VIRTUAL];
    }

    NodeId idAt(uint node) const {
        if (isVirtual(node)) {
            return virtualAt(node).id;
        } else {
            return graph.idAt(node);
        }
    }

    uint depthOf(uint node) const {
        if (isVirtual(node)) {
            return virtualAt(node).depth;
        } else {
            return graph.depthOf(node);
        }
    }

    ushort parentFacesOf(uint node) const {
        if (isVirtual(node)) {
            return virtualAt(node).parentFaces;
        } else {
            return graph.nodeAt(node).parentFaces;
        }
    }

    ParentList parents(uint node) const {
        if (isVirtual(node)) {
            return virtualAt(node).parents;
        } else {
            return graph.parents(node);
        }
    }

    MaybeIndex!uint slotOf(NodeId id) const {
        MaybeIndex!uint slot = graph.slotOf(id);
        if (slot.exists) {
            return slot;
        } else {
            const(uint)* known = virtualIds.find(id);
            if (known is null) {
                return MaybeIndex!uint.init;
            } else {
                return MaybeIndex!uint.of(*known);
            }
        }
    }

    MaybeIndex!uint neighborSlot(uint node, Face face) const {
        if (!isVirtual(node)) {
            return graph.neighborSlot(node, face);
        } else if ((virtualAt(node).parentFaces & faceBit(face)) != 0) {
            const(ParentList)* list = &virtualAt(node).parents;
            uint index = 0;
            while (list.links[index].side != face) {
                index += 1;
            }
            return MaybeIndex!uint.of(list.links[index].slot);
        } else {
            return virtualAt(node).children[face];
        }
    }

    uint ensureNeighborSlot(uint node, Face face) {
        MaybeIndex!uint existing = neighborSlot(node, face);
        if (existing.exists) {
            return existing.value;
        } else if (owner !is null) {
            return owner.addChild(node, face);
        } else if (isVirtual(node)) {
            uint child = virtualChild(node, face);
            virtualAt(node).children[face] = MaybeIndex!uint.of(child);
            return child;
        } else {
            const(uint)* known = missingChildren.find(SideKey(node, face));
            if (known !is null) {
                return *known;
            } else {
                uint child = virtualChild(node, face);
                missingChildren.insert(SideKey(node, face), child);
                return child;
            }
        }
    }

    uint virtualChild(uint node, Face face) {
        ushort parentFaces = childParentFaces(parentFacesOf(node), face);
        ParentList list;
        uint remaining = parentFaces;
        while (remaining != 0) {
            Face through = cast(Face) bsf(remaining);
            remaining &= remaining - 1;
            uint parent = node;
            if (through != face) {
                parent = ensureNeighborSlot(neighborSlot(node, through).value, face);
            }
            list.links[list.count] = ParentEntry(parent, through);
            list.count += 1;
        }
        NodeId id = childId(idAt(list.links[0].slot), list.links[0].side);
        const(uint)* known = virtualIds.find(id);
        if (known !is null) {
            return *known;
        } else {
            ViewNode made;
            made.parents = list;
            made.id = id;
            made.depth = depthOf(node) + 1;
            made.parentFaces = parentFaces;
            nodes.append(made);
            uint handle = cast(uint)(nodes.length - 1) | VIRTUAL;
            virtualIds.insert(id, handle);
            return handle;
        }
    }

    Position ensureNormalized(Position start) {
        uint node = slotOf(start.node).value;
        Maybe!Face face = farthestFaceBeyond(start.local * Point!float.origin(), ALL_FACES);
        while (face.exists) {
            node = ensureNeighborSlot(node, face.value);
            start.local = mirror(face.value) * start.local;
            face = farthestFaceBeyond(start.local * Point!float.origin(), ALL_FACES);
        }
        return Position(idAt(node), start.local);
    }

    uint pathTo(uint node, ref Array!Face sides) const {
        if (!isVirtual(node)) {
            return node;
        } else {
            ParentEntry parent = virtualAt(node).parents.links[0];
            uint start = pathTo(parent.slot, sides);
            sides.append(parent.side);
            return start;
        }
    }

    NodeState ensureState(uint node) {
        if (owner !is null) {
            return *owner.ensureState(node);
        } else if (isVirtual(node)) {
            if (virtualAt(node).stateReadiness == Readiness.pending) {
                NodeState state = NodeState.fromParents(this, node);
                virtualAt(node).state = state;
                virtualAt(node).stateReadiness = Readiness.ready;
            }
            return virtualAt(node).state;
        } else if (graph.nodeAt(node).hasState) {
            return graph.stateAt(node);
        } else {
            const(NodeState)* known = statesOfSlots.find(SlotKey(node));
            if (known !is null) {
                return *known;
            } else {
                NodeState state = NodeState.fromParents(this, node);
                statesOfSlots.insert(SlotKey(node), state);
                statedSlots.append(node);
                return state;
            }
        }
    }

    NodeClimate ensureClimate(uint node) {
        if (isVirtual(node) && virtualAt(node).stateReadiness == Readiness.pending) {
            if (virtualAt(node).climateReadiness == Readiness.pending) {
                NodeClimate made = climateFromParents(this, node);
                virtualAt(node).climate = made;
                virtualAt(node).climateReadiness = Readiness.ready;
            }
            return virtualAt(node).climate;
        } else if (!isVirtual(node) && graph.nodeAt(node).hasState) {
            return graph.stateAt(node).climate;
        } else {
            return ensureState(node).climate;
        }
    }

    bool hasStructureAt(uint node) const {
        return !isVirtual(node) && graph.isFinished(node);
    }

    ChunkStructure ensureChunkStructure(uint slot) {
        if (owner !is null) {
            bool needsBuilding = owner.ensureStructureAt(slot);
            if (needsBuilding) {
                return ChunkStructure(owner.ensureBuildingAt(slot), owner.structures.at(slot).membership);
            } else {
                return ChunkStructure(null, Membership.outside);
            }
        } else {
            const(NodeStructure)* node = &graph.structures.at(slot);
            const(Building)* building = graph.structures.buildingAt(slot);
            if (!node.isFinished || (node.needsBuilding() && building is null)) {
                return ChunkStructure(null, Membership.unknown);
            } else {
                return ChunkStructure(building, node.membership);
            }
        }
    }

    bool hasHorospheresAt(uint node) const {
        return (!isVirtual(node) && graph.horospheres.hasHorospheresAt(node)) || refsOfNodes.find(SlotKey(node)) !is null;
    }

    const(HorosphereRef)[] horospheresAt(uint node) const {
        if (!isVirtual(node) && graph.horospheres.hasHorospheresAt(node)) {
            return graph.horospheres.horospheresAt(node);
        } else {
            const(RefRange)* range = refsOfNodes.find(SlotKey(node));
            if (range is null || range.count == 0) {
                return null;
            } else {
                return refs.ptr[range.start .. range.start + range.count];
            }
        }
    }

    void storeHorospheres(uint node, const(HorosphereRef)[] found) {
        if (owner !is null) {
            owner.horospheres.storeHorospheres(node, found);
            owner.wakeWaiters(Awaited(node, GROUND_PART));
        } else {
            refsOfNodes.insert(SlotKey(node), RefRange(cast(uint) refs.length, cast(uint) found.length));
            refs.appendAll(found);
            if (!isVirtual(node)) {
                storedSlots.append(node);
            }
        }
    }

    Maybe!(const(HorosphereId)[]) knownRising(GroundKey key) const {
        Maybe!(const(HorosphereId)[]) global = graph.horospheres.knownRising(key);
        const(RisingList)* local = rising.find(key);
        if (global.exists || local is null) {
            return global;
        } else {
            return Maybe!(const(HorosphereId)[]).of(risingFound.ptr[local.start .. local.start + local.count]);
        }
    }

    const(HorosphereId)[] storeRising(GroundKey key, const(HorosphereId)[] found) {
        if (owner !is null) {
            return owner.horospheres.storeRising(key, found);
        } else {
            RisingList list = RisingList(cast(uint) risingFound.length, cast(uint) found.length);
            risingFound.appendAll(found);
            rising.insert(key, list);
            risingKeys.append(key);
            return risingFound.ptr[list.start .. list.start + list.count];
        }
    }

    bool hasChoice(SlotCorner at) const {
        return (!isVirtual(at.slot) && graph.horospheres.hasRise(at.slot, at.corner)) || choices.find(at) !is null;
    }

    Rise choiceAt(SlotCorner at) const {
        if (!isVirtual(at.slot) && graph.horospheres.hasRise(at.slot, at.corner)) {
            return graph.horospheres.riseAt(at.slot, at.corner);
        } else {
            return *choices.find(at);
        }
    }

    void storeChoice(SlotCorner at, Rise rise) {
        if (owner !is null) {
            owner.horospheres.storeRise(at.slot, at.corner, rise);
        } else {
            choices.insert(at, rise);
            if (!isVirtual(at.slot)) {
                choiceKeys.append(at);
            }
        }
    }

    CornerKey cornerKeyOf(ClaimKey key) const {
        return CornerKey(idAt(key.slot), cast(Corner) key.feature);
    }

    Maybe!HorosphereId ensureHorosphere(ClaimKey rooted, uint face, Corner corner, HorosphereId parent, Rise rise) {
        const(HorosphereId)* known = graph.horospheres.horosphereOf.find(cornerKeyOf(rooted));
        if (known !is null) {
            return Maybe!HorosphereId.of(*known);
        } else if (owner !is null) {
            return Maybe!HorosphereId.of((*owner).makeHorosphere(rooted, face, corner, parent, rise));
        } else {
            final switch (foresight) {
                case Foresight.blocking:
                    want(cornerKeyOf(rooted), face, corner, parent, rise);
                    return Maybe!HorosphereId.init;
                case Foresight.provisional:
                    return Maybe!HorosphereId.of(foresee(cornerKeyOf(rooted), face, corner, parent, rise));
            }
        }
    }

    void want(CornerKey key, uint face, Corner corner, HorosphereId parent, Rise rise) {
        uint pathStart = cast(uint) wantedPaths.length;
        uint start = pathTo(face, wantedPaths);
        wanted.append(WantedHorosphere(start, pathStart, cast(uint) wantedPaths.length - pathStart, parent, corner, rise, key));
    }

    HorosphereId foresee(CornerKey key, uint face, Corner corner, HorosphereId parent, Rise rise) {
        const(uint)* known = foreseenOf.find(key);
        if (known !is null) {
            return HorosphereId.provisional(seer, *known);
        } else {
            Horosphere made = this.risenHorosphere(face, corner, parent, rise);
            made.key = key;
            uint index = cast(uint) realOf.length;
            foreseen.ensure(index + 1);
            *foreseen.at(index) = made;
            realOf.append(HorosphereId.init);
            want(key, face, corner, parent, rise);
            foreseenOf.insert(key, index);
            return HorosphereId.provisional(seer, index);
        }
    }

    void clearWanted() {
        wanted.clear();
        wantedPaths.clear();
        settledWanted = 0;
    }

    void clearUnsprouted() {
        unsprouted.clear();
        settledUnsprouted = 0;
    }
}

size_t sproutUnsprouted(ref Graph target, ref GraphView view) {
    size_t made = view.unsprouted.length;
    foreach (slot; view.unsprouted.slice()) {
        target.view.ensureHorospheresAt(slot);
        target.sproutAt(slot);
    }
    view.clearUnsprouted();
    return made;
}

void applyStates(ref Graph target, ref const GraphView view) {
    foreach (slot; view.statedSlots.slice()) {
        if (!target.nodeAt(slot).hasState) {
            *target.states.at(slot) = *view.statesOfSlots.find(SlotKey(slot));
            target.nodeAt(slot).publishState();
            target.wakeWaiters(Awaited(slot, GROUND_PART));
        }
    }
}

enum ViewSet : ubyte {
    graph,
    plans,
    firstTiles,
    secondTiles,
}

enum uint SET_SEERS = MOST_FORESEEING / (ViewSet.max + 1);

struct ThreadViews {
    Array!GraphView views;

    void begin(ref Graph graph, ViewSet set, uint threads, Foresight foresight) {
        while (views.length < threads) {
            views.append(GraphView.init);
        }
        assert(views.length <= SET_SEERS);
        foreach (index, ref view; views.slice()) {
            view.graph = &graph;
            view.seer = set * SET_SEERS + cast(uint) index;
            view.foresight = foresight;
            view.clearWanted();
            view.realOf.clear();
            view.forget();
            if (foresight == Foresight.provisional) {
                graph.horospheres.foreseen[view.seer] = &view.foreseen;
            }
        }
    }

    ref GraphView opIndex(uint worker) return {
        return views.ptr[worker];
    }

    size_t finish(ref Graph graph) {
        size_t made = 0;
        foreach (ref view; views.slice()) {
            graph.applyStates(view);
            graph.applyDiscoveries(view);
            made += graph.makeWantedHorospheres(view);
        }
        foreach (ref view; views.slice()) {
            made += graph.sproutUnsprouted(view);
        }
        return made;
    }

    void release() {
        foreach (ref view; views.slice()) {
            view.release();
        }
        views.release();
    }
}
