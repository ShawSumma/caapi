module common.worldgen.horospheres;

import core.atomic : MemoryOrder, atomicLoad, atomicStore;
import core.math : sqrt;
import core.stdc.math : acoshf, cosh, coshf, fabs, fabsf, log, sinh, sinhf, sqrtf;
import core.stdc.string : memcpy;
import base.array : Array;
import base.hashmap : HashMap, TABLE_MULTIPLIER;
import base.limbo : Limbo;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.readiness : Readiness;
import base.slab : Run, RunPool, Slab;
import base.splitmix : SplitMix, unitOf;
import base.vector3 : Vec3;
import common.graph : Graph, NodeId, ParentEntry, ParentList, ROOT_NODE;
import common.look : Look;
import common.node : Awaited, GROUND_PART;
import common.position : Position;
import common.traversal : MIRRORED_ORIGINS, isListed;
import common.view : Foresight, GraphView, PlaneKey, SlotCorner, WantedHorosphere, applyStates;
import common.worldgen.climate : AROUND, Climate, UNDERSIDE_SWING, ensureNodesAround, smoothRamp, subsoilAt, swellBound;
import common.worldgen.climatestats : ClimateSpread, MaterialShares, SURFACE_DRAWS, drawnClimate;
import common.worldgen.palette : Palette;
import common.worldgen.plane : Plane, PlaneMeasure, footOn, logCosh;
import common.worldgen.structure : ClaimKey, ColumnSpot, GROUND_RING, SiteFrame, columnPoint, edgeCells, edgeLength, ensureGroundRing, ensureSiteOrigin, forwarded, groundSite, mixedSeed, moveToLevel, nodeToNode, parentOnCorner, pathBetween, rootedCorner, sideAxis, sitePlacement, turnSite;
import common.material : Material;
import common.worldgen.grounds : Heights, HorosphereForm, Thickness;
import common.worldgen.site : SitePart, Turn;
import common.worldgen.tags : KindTag;
import geometry.honeycomb : BEYOND_TOLERANCE, CORNER_COUNT, Corner, FACE_COUNT, FACE_DISTANCE, Face, NODE_RADIUS, across, cornerToNode, cubeScale, faceNormals, faces, mirror, nodeToCorner;
import geometry.lorentz : Motion, Normal, Point, Vec4;

enum HorosphereId ROOT = HorosphereId.init;
enum uint MOST_GROUNDS = 4;
enum uint MOST_NEAR_RINGS = GROUND_RING * GROUND_RING;
enum float RISE_REACH = 7.0f;
enum float REACH_TOLERANCE = 0.01f;
enum float GROUND_CLEARANCE = 4.5f;
enum uint GROUND_EDGES = 4;
enum ubyte LOWEST_RISE_EDGES = 2;
enum ubyte RISE_EDGE_CHOICES = 3;
enum float CLEARANCE_EDGES = 2.0f;
enum ulong BEARS_SALT = 0x4245_4152_5352_4953;
enum float CHUNK_COORD_SLACK = 1e-3f;
enum double APART_TOLERANCE = 1e-3;
enum float GROUND_LIFT_FACTOR = 0.1f;
enum float FOOT_CORRIDOR_EDGES = 0.5f;
enum float DESCENT_ALTITUDE = 2.0f;
enum float DESCENT_TOLERANCE = 1e-3f;
enum double DESCENT_TIE_SLACK = 1 + 1e-3;
enum double DESCENT_TIE_FLOOR = 1e-3;
enum float COLUMN_REACH_EDGES = 2.0f;
enum ulong REDRAW_SALT = 0x5245_4452_4157;
enum float THIN_SHIELD = -0.1f;
enum float THICK_SHIELD = 0.1f;
enum float REACH_MARGIN = 0.25f;
enum float RING_SPREAD = 3.5f;
enum float BOTTOM_SWING = 0.3f;
enum float LEAST_ROOF = 0.5f;
enum float BOTTOM_GAP = 8.0f;
enum ulong UNDERSIDE_SALT = 0x554E_4445_5253_4944;

enum Fill : ubyte {
    none,
    flat,
    terrain,
}

enum uint PROVISIONAL = 1u << 31;
enum uint PROVISIONAL_WORKER_SHIFT = 24;
enum uint PROVISIONAL_INDEX_MASK = (1u << PROVISIONAL_WORKER_SHIFT) - 1;
enum uint MOST_FORESEEING = 1u << (31 - PROVISIONAL_WORKER_SHIFT);

struct HorosphereId {
    uint bits;

    static HorosphereId ofIndex(size_t index) {
        return HorosphereId(cast(uint) index + 1);
    }

    static HorosphereId provisional(uint worker, uint index) {
        return HorosphereId(PROVISIONAL | (worker << PROVISIONAL_WORKER_SHIFT) | index);
    }

    bool isProvisional() const {
        return (bits & PROVISIONAL) != 0;
    }

    uint provisionalWorker() const {
        return (bits & ~PROVISIONAL) >> PROVISIONAL_WORKER_SHIFT;
    }

    uint provisionalIndex() const {
        return bits & PROVISIONAL_INDEX_MASK;
    }

    size_t index() const {
        assert(bits != 0);
        return bits - 1;
    }
}

struct TileReach {
    float above = float.infinity;
    float below = float.infinity;

    bool isBounded() const {
        return above != float.infinity || below != float.infinity;
    }

    bool canReach(Plane plane) const {
        if (!isBounded()) {
            return true;
        } else {
            float altitude = plane.height;
            return !(altitude > above + NODE_RADIUS + REACH_TOLERANCE) && !(altitude < -(below + NODE_RADIUS + REACH_TOLERANCE));
        }
    }
}

struct HorosphereKind {
    double odds;
    HorosphereForm form;
    KindTag tag;
    Look look;
    KindTag under;
    Crust crust;
    Maybe!float abyss;
    TileReach reach;
    ubyte hang;
    float weight = 1;
    MaybeIndex!uint dress;
    Heights heights;
    float bears = 1;
    ubyte leastRise = LOWEST_RISE_EDGES;
    MaybeIndex!uint dropsKind;
    ubyte dropsEdges;
    ubyte dropsAside;
    float footSpread = 0;
    float crown = 0;
    float knownTo = GROUND_CLEARANCE;
}

HorosphereKind plainKind(Fill fill) {
    HorosphereKind kind;
    kind.odds = 0;
    final switch (fill) {
        case Fill.none:
            kind.form = HorosphereForm.bare;
            break;
        case Fill.flat:
            kind.form = HorosphereForm.solid;
            break;
        case Fill.terrain:
            kind.form = HorosphereForm.terrain;
            break;
    }
    return kind;
}

Fill fillOfForm(HorosphereForm form) {
    if (form == HorosphereForm.terrain || form == HorosphereForm.dropped) {
        return Fill.terrain;
    } else if (form == HorosphereForm.solid) {
        return Fill.flat;
    } else {
        return Fill.none;
    }
}

struct Crust {
    float thick = float.infinity;
    Maybe!float thin;
    Maybe!float bottom;

    bool isBottomless() const {
        return !thin.exists && thick == float.infinity;
    }

    bool isShallowerThan(float units) const {
        return thick < units && (!thin.exists || thin.value < units);
    }

    Crust withThickness(float units, Thickness thickness) const {
        Crust changed = this;
        final switch (thickness) {
            case Thickness.thick:
                changed.thick = units;
                break;
            case Thickness.thin:
                changed.thin = Maybe!float.of(units);
                break;
        }
        return changed;
    }
}

struct Rise {
    MaybeIndex!uint kind;
    ubyte edges;
}

enum HorosphereStage : ubyte {
    free,
    open,
    measured,
}

enum GravityPull : ubyte {
    down,
    up,
}

struct EdgeLine {
    Plane first;
    Plane second;

    EdgeLine carriedAlong(const(Face)[] path) const {
        return EdgeLine(first.carriedAlong(path), second.carriedAlong(path));
    }
}

struct Horosphere {
    Plane plane;
    EdgeLine column;
    SiteFrame foot;
    CornerKey key;
    uint keySlot;
    HorosphereId parent;
    uint footNode;
    uint users;
    uint tiles;
    int ground;
    int balance;
    uint kind;
    Face label;
    ubyte edges;
    HorosphereStage stage;

    bool isMeasured() const {
        return stage == HorosphereStage.measured;
    }
}

struct HorosphereRef {
    Plane plane;
    EdgeLine column;
    HorosphereId horosphere;

    HorosphereRef across(Face side) const {
        Face[1] path = [side];
        return HorosphereRef(plane.carriedAlong(path[]), column.carriedAlong(path[]), horosphere);
    }
}

struct DroppedGround {
    HorosphereId horosphere;
    EdgeLine column;
}

bool isSameGround(ref const Horospheres horospheres, HorosphereId a, HorosphereId b) {
    return a == b || ((a.isProvisional || b.isProvisional) && horospheres.horosphere(a).key == horospheres.horosphere(b).key);
}

bool contains(ref const Array!HorosphereRef found, ref const Horospheres horospheres, HorosphereId horosphere) {
    uint index = 0;
    while (index < found.length && !horospheres.isSameGround(found.ptr[index].horosphere, horosphere)) {
        index += 1;
    }
    return index < found.length;
}

float lineDistanceOf(ref const EdgeLine line, Point!float point) {
    return offsetFrom(line, point).distance();
}

float columnDistanceOf(ref const HorosphereRef near, Point!float point) {
    return lineDistanceOf(near.column, point);
}

struct LineOffset {
    float along = 0;
    float across = 0;

    float distance() const {
        return acoshf(sqrtf(1 + along * along + across * across));
    }
}

LineOffset offsetFrom(ref const EdgeLine line, Point!float point) {
    return LineOffset(sinhf(line.first.distanceTo(point)), sinhf(line.second.distanceTo(point)));
}

float crustAt(Crust crust, float shield) {
    float share = smoothRamp(shield, THIN_SHIELD, THICK_SHIELD);
    if (!crust.thin.exists || !(share < 1)) {
        return crust.thick;
    } else if (!(share > 0)) {
        return crust.thin.value;
    } else {
        return crust.thin.value + (crust.thick - crust.thin.value) * share;
    }
}

float undersideUnder(float thickness, float swell, float relief) {
    return higherOf(thickness + UNDERSIDE_SWING * swell, LEAST_ROOF - relief);
}

float undersideOf(Crust crust, Climate climate) {
    return undersideUnder(crustAt(crust, climate.shield), climate.swell, climate.relief);
}

float bottomAt(Crust crust, float swell) {
    if (!crust.bottom.exists) {
        return float.infinity;
    } else {
        return crust.bottom.value + BOTTOM_SWING * swell;
    }
}

float bottomOf(Crust crust, Climate climate) {
    return bottomAt(crust, climate.swell);
}

Material undersideMaterial(ref const Palette palette, Crust crust, Climate climate) {
    return palette.subsoilAt(climate.relief + undersideOf(crust, climate), climate);
}

struct UndersideSpread {
    double depth = 0;
    double depthSquare = 0;
    MaterialShares shares;
}

UndersideSpread undersideSpread(ref const Palette palette, ClimateSpread spread, Crust crust, ulong seed) {
    UndersideSpread made;
    SplitMix draws = SplitMix(seed ^ UNDERSIDE_SALT);
    foreach (draw; 0 .. SURFACE_DRAWS) {
        Climate drawn = palette.drawnClimate(spread, draws);
        double depth = undersideOf(crust, drawn);
        made.depth += depth / SURFACE_DRAWS;
        made.depthSquare += depth * depth / SURFACE_DRAWS;
        made.shares.reach(palette.undersideMaterial(crust, drawn).id).value += 1.0 / SURFACE_DRAWS;
    }
    return made;
}

bool isHollowAt(Crust crust, Climate climate, float altitude) {
    return !(altitude > -undersideOf(crust, climate)) && altitude > -bottomOf(crust, climate);
}

struct Ground {
    Plane surface;
    Fill fill;
    HorosphereId horosphere;
    Crust crust;
    MaybeIndex!uint dress;
}

struct Grounds {
    Ground[MOST_GROUNDS] items;
    uint count;

    uint farthestRisen() const {
        uint farthest = 1;
        foreach (index; 2 .. count) {
            if (items[index].surface.height > items[farthest].surface.height) {
                farthest = index;
            }
        }
        return farthest;
    }
}

struct ChunkPoint {
    Vec3!float coords;
    Corner corner;
}

enum RisingReach : ubyte {
    ring,
    corridor,
}

struct GroundKey {
    NodeId ground;
    HorosphereId horosphere;
    RisingReach reach;

    size_t toHash() const {
        return ground.toHash() ^ horosphere.bits ^ (cast(size_t) reach * TABLE_MULTIPLIER);
    }
}

struct RisingList {
    uint start;
    uint count;
}

struct CornerKey {
    NodeId node;
    Corner corner;

    size_t toHash() const {
        return node.toHash() ^ (cast(size_t) corner * TABLE_MULTIPLIER);
    }
}

struct NodeHorospheres {
    Run run;
    Readiness state;
}

struct NodeRises {
    Rise[CORNER_COUNT] rises;
    uint known;
}

struct Horospheres {
    Array!HorosphereKind kinds;
    Array!Horosphere horospheres;
    const(Slab!Horosphere)*[MOST_FORESEEING] foreseen;
    Array!HorosphereId freeHorospheres;
    Slab!NodeHorospheres nodes;
    Slab!NodeRises rises;
    RunPool!HorosphereRef refs;
    HashMap!(CornerKey, Rise) forced;
    HashMap!(CornerKey, HorosphereId) horosphereOf;
    HashMap!(NodeId, DroppedGround) droppedAt;
    HashMap!(GroundKey, RisingList) risingFrom;
    Array!HorosphereId rising;
    HorosphereKind plainRoot = plainKind(Fill.none);
    MaybeIndex!uint rootKind;
    Crust rootCrust;
    Maybe!float rootAbyss;
    GravityPull pull;
    ubyte tallestRise = LOWEST_RISE_EDGES + RISE_EDGE_CHOICES - 1;

    float gravitySign() const {
        if (pull == GravityPull.up) {
            return -1;
        } else {
            return 1;
        }
    }

    void admitReaders(Limbo* retired) {
        kinds.admitReaders(retired);
        horospheres.admitReaders(retired);
        refs.admitReaders(retired);
        forced.admitReaders(retired);
        horosphereOf.admitReaders(retired);
        droppedAt.admitReaders(retired);
        risingFrom.admitReaders(retired);
        rising.admitReaders(retired);
    }

    void settle() {
        refs.settle();
    }

    bool hasRise(uint slot, Corner corner) const {
        return (atomicLoad!(MemoryOrder.acq)(rises.at(slot).known) & (1u << corner)) != 0;
    }

    Rise riseAt(uint slot, Corner corner) const {
        return rises.at(slot).rises[corner];
    }

    void storeRise(uint slot, Corner corner, Rise rise) {
        NodeRises* node = rises.at(slot);
        node.rises[corner] = rise;
        atomicStore!(MemoryOrder.rel)(node.known, node.known | (1u << corner));
    }

    ref const(Horosphere) horosphere(HorosphereId id) const {
        if (id.isProvisional) {
            return *foreseen[id.provisionalWorker].at(id.provisionalIndex);
        } else {
            return horospheres.ptr[id.index];
        }
    }

    Face labelOf(HorosphereId id) const {
        if (id == ROOT) {
            return Face.first;
        } else {
            return horosphere(id).label;
        }
    }

    MaybeIndex!uint kindOf(HorosphereId id) const {
        if (id == ROOT) {
            return rootKind;
        } else {
            return MaybeIndex!uint.of(horosphere(id).kind);
        }
    }

    ref const(HorosphereKind) recordOf(HorosphereId id) const return {
        MaybeIndex!uint kind = kindOf(id);
        if (kind.exists) {
            return kinds.ptr[kind.value];
        } else {
            return plainRoot;
        }
    }

    KindTag tagOf(HorosphereId id) const {
        return recordOf(id).tag;
    }

    MaybeIndex!uint kindTagged(KindTag tag) const {
        uint index = 0;
        while (index < kinds.length && kinds.ptr[index].tag != tag) {
            index += 1;
        }
        return MaybeIndex!uint.within(index, kinds.length);
    }

    bool isUpright(HorosphereId id) const {
        return id != ROOT && isUprightKind(horosphere(id).kind);
    }

    bool isUprightKind(uint kind) const {
        HorosphereForm form = kinds.ptr[kind].form;
        return form == HorosphereForm.upright || form == HorosphereForm.sunken;
    }

    bool isSunken(HorosphereId id) const {
        return id != ROOT && kinds.ptr[horosphere(id).kind].form == HorosphereForm.sunken;
    }

    bool isHanging(HorosphereId id) const {
        return id != ROOT && kinds.ptr[horosphere(id).kind].form == HorosphereForm.hanging;
    }

    bool isDropped(HorosphereId id) const {
        return id != ROOT && kinds.ptr[horosphere(id).kind].form == HorosphereForm.dropped;
    }

    bool hasSunkenUnder(HorosphereId id) const {
        KindTag ground = tagOf(id);
        size_t index = 0;
        while (index < kinds.length && !(kinds.ptr[index].form == HorosphereForm.sunken && ground == kinds.ptr[index].under)) {
            index += 1;
        }
        return index < kinds.length;
    }

    bool canRiseFrom(HorosphereId id, uint kind) const {
        if (isHanging(id) || isDropped(id)) {
            return false;
        } else {
            final switch (kinds.ptr[kind].form) {
                case HorosphereForm.terrain:
                case HorosphereForm.solid:
                case HorosphereForm.bare:
                case HorosphereForm.upright:
                    return true;
                case HorosphereForm.sunken:
                    return tagOf(id) == kinds.ptr[kind].under;
                case HorosphereForm.hanging:
                    return id == ROOT && tagOf(id) == kinds.ptr[kind].under;
                case HorosphereForm.dropped:
                    return false;
            }
        }
    }

    Fill fillOf(HorosphereId id) const {
        return fillOfForm(recordOf(id).form);
    }

    Fill fillOfKind(uint kind) const {
        return fillOfForm(kinds.ptr[kind].form);
    }

    Crust crustOf(HorosphereId id) const {
        Crust crust = rootCrust;
        if (id != ROOT) {
            crust = kinds.ptr[horosphere(id).kind].crust;
        }
        Maybe!float abyss = abyssOf(id);
        if (abyss.exists) {
            crust.bottom = Maybe!float.of(abyss.value + BOTTOM_GAP);
        }
        return crust;
    }

    Maybe!float abyssOf(HorosphereId id) const {
        if (id == ROOT) {
            return rootAbyss;
        } else {
            return kinds.ptr[horosphere(id).kind].abyss;
        }
    }

    float weightOf(HorosphereId id) const {
        return recordOf(id).weight;
    }

    MaybeIndex!uint dressOf(HorosphereId id) const {
        return recordOf(id).dress;
    }

    float knownTo(HorosphereId id) const {
        return recordOf(id).knownTo;
    }

    TileReach reachOf(HorosphereId id) const {
        return recordOf(id).reach;
    }

    bool isWhollyBelowBottom(ref const Palette palette, ref const HorosphereRef near) const {
        Maybe!float bottom = crustOf(near.horosphere).bottom;
        return !isUpright(near.horosphere) && bottom.exists && near.plane.height < -(bottom.value + BOTTOM_SWING * palette.swellBound() + NODE_RADIUS);
    }

    HorosphereForm formOf(HorosphereId id) const {
        return recordOf(id).form;
    }

    bool hasHorospheresAt(uint slot) const {
        return atomicLoad!(MemoryOrder.acq)(*cast(const(ubyte)*) &nodes.at(slot).state) == Readiness.ready;
    }

    const(HorosphereRef)[] horospheresAt(uint slot) const {
        return refs.slice(nodes.at(slot).run);
    }

    void storeHorospheres(uint slot, const(HorosphereRef)[] found) {
        Run run = refs.reserve(cast(uint) found.length);
        memcpy(refs.slice(run).ptr, found.ptr, found.length * HorosphereRef.sizeof);
        foreach (near; found) {
            horospheres.ptr[near.horosphere.index].users += 1;
        }
        NodeHorospheres* node = nodes.at(slot);
        node.run = run;
        atomicStore!(MemoryOrder.rel)(*cast(ubyte*) &node.state, cast(ubyte) Readiness.ready);
    }

    void forget(uint slot) {
        foreach (near; horospheresAt(slot)) {
            horospheres.ptr[near.horosphere.index].users -= 1;
        }
        refs.release(nodes.at(slot).run);
        *nodes.at(slot) = NodeHorospheres.init;
        *rises.at(slot) = NodeRises.init;
    }

    Maybe!(const(HorosphereId)[]) knownRising(GroundKey key) const {
        const(RisingList)* known = risingFrom.find(key);
        if (known is null) {
            return Maybe!(const(HorosphereId)[]).init;
        } else {
            return Maybe!(const(HorosphereId)[]).of(rising.ptr[known.start .. known.start + known.count]);
        }
    }

    const(HorosphereId)[] storeRising(GroundKey key, const(HorosphereId)[] found) {
        RisingList list = RisingList(cast(uint) rising.length, cast(uint) found.length);
        rising.appendAll(found);
        risingFrom.insert(key, list);
        return rising.ptr[list.start .. list.start + list.count];
    }

    void forgetRising() {
        risingFrom.clear();
        rising.clear();
    }

    bool isOpen() const {
        return kinds.length > 0;
    }

    double totalOdds() const {
        double total = 0;
        foreach (kind; kinds.slice()) {
            total += kind.odds;
        }
        return total;
    }

    float bearsOf(HorosphereId id) const {
        return recordOf(id).bears;
    }

    ubyte leastRiseOver(HorosphereId id) const {
        return recordOf(id).leastRise;
    }

    Rise rolled(ulong hash) const {
        double roll = unitOf(hash);
        double below = 0;
        uint index = 0;
        while (index < kinds.length && roll >= below + kinds.ptr[index].odds) {
            below += kinds.ptr[index].odds;
            index += 1;
        }
        if (index == kinds.length) {
            return Rise.init;
        } else if (kinds.ptr[index].form == HorosphereForm.hanging) {
            return Rise(MaybeIndex!uint.of(index), kinds.ptr[index].hang);
        } else {
            return Rise(MaybeIndex!uint.of(index), cast(ubyte)(LOWEST_RISE_EDGES + hash % RISE_EDGE_CHOICES));
        }
    }

    bool isRedrawn(HorosphereId parent, uint kind, float peak, float rise) const {
        return !isUprightKind(kind) && kinds.ptr[kind].form != HorosphereForm.hanging && canRiseFrom(parent, kind) && kinds.ptr[kind].heights.admits(peak, rise);
    }

    Rise redrawn(HorosphereId parent, ulong hash, ubyte edges, float peak, float rise) const {
        double total = 0;
        foreach (index, ref kind; kinds.slice()) {
            if (isRedrawn(parent, cast(uint) index, peak, rise)) {
                total += kind.odds;
            }
        }
        double roll = SplitMix(hash ^ REDRAW_SALT).unit() * total;
        double below = 0;
        uint index = 0;
        while (index < kinds.length && !(isRedrawn(parent, index, peak, rise) && roll < below + kinds.ptr[index].odds)) {
            if (isRedrawn(parent, index, peak, rise)) {
                below += kinds.ptr[index].odds;
            }
            index += 1;
        }
        if (index == kinds.length) {
            return Rise.init;
        } else {
            return Rise(MaybeIndex!uint.of(index), edges);
        }
    }

    void release() {
        kinds.release();
        horospheres.release();
        freeHorospheres.release();
        nodes.release();
        rises.release();
        refs.release();
        forced.release();
        horosphereOf.release();
        droppedAt.release();
        risingFrom.release();
        rising.release();
    }
}

float edgeOf(ref const GraphView view) {
    return edgeLength(view.layout).value;
}

float columnReach(ref const GraphView view) {
    return COLUMN_REACH_EDGES * view.edgeOf();
}

bool hasProvisional(const(HorosphereRef)[] near) {
    size_t index = 0;
    while (index < near.length && !near[index].horosphere.isProvisional) {
        index += 1;
    }
    return index < near.length;
}

bool hasProvisional(const(HorosphereId)[] ids) {
    size_t index = 0;
    while (index < ids.length && !ids[index].isProvisional) {
        index += 1;
    }
    return index < ids.length;
}

void applyDiscoveries(ref Graph target, ref const GraphView view) {
    foreach (slot; view.storedSlots.slice()) {
        if (!target.horospheres.hasHorospheresAt(slot) && !hasProvisional(view.horospheresAt(slot))) {
            target.horospheres.storeHorospheres(slot, view.horospheresAt(slot));
            target.wakeWaiters(Awaited(slot, GROUND_PART));
        }
    }
    foreach (key; view.risingKeys.slice()) {
        if (!target.horospheres.knownRising(key).exists && !key.horosphere.isProvisional && !hasProvisional(view.knownRising(key).value)) {
            target.horospheres.storeRising(key, view.knownRising(key).value);
        }
    }
    foreach (at; view.choiceKeys.slice()) {
        if (!target.horospheres.hasRise(at.slot, at.corner)) {
            target.horospheres.storeRise(at.slot, at.corner, view.choiceAt(at));
        }
    }
}

HorosphereId makeWanted(ref Graph target, ref const GraphView view, WantedHorosphere want, HorosphereId parent) {
    const(HorosphereId)* known = target.horospheres.horosphereOf.find(want.key);
    if (known !is null) {
        return *known;
    } else {
        uint face = want.start;
        foreach (side; view.wantedPaths.ptr[want.pathStart .. want.pathStart + want.pathLength]) {
            face = target.ensureNeighborSlot(face, side);
        }
        return target.makeHorosphere(target.view.rootedCorner(face, want.corner).key, face, want.corner, parent, want.rise);
    }
}

HorosphereId madeReal(ref Graph target, ref GraphView view, HorosphereId id) {
    if (!id.isProvisional) {
        return id;
    } else {
        uint index = id.provisionalIndex;
        if (view.realOf.ptr[index] == ROOT) {
            WantedHorosphere want = view.wanted.ptr[index];
            HorosphereId parent = madeReal(target, view, want.parent);
            view.realOf.ptr[index] = makeWanted(target, view, want, parent);
        }
        return view.realOf.ptr[index];
    }
}

size_t makeWantedHorospheres(ref Graph target, ref GraphView view) {
    final switch (view.foresight) {
        case Foresight.blocking:
            size_t made = view.wanted.length;
            foreach (want; view.wanted.slice()) {
                makeWanted(target, view, want, want.parent);
            }
            view.clearWanted();
            return made;
        case Foresight.provisional:
            return 0;
    }
}

const(HorosphereRef)[] ensureHorospheresAt(ref GraphView view, uint slot) {
    if (!view.hasHorospheresAt(slot)) {
        Array!HorosphereRef found;
        if (view.horospheres.isOpen()) {
            view.discoverHorospheres(slot, found);
        }
        view.storeHorospheres(slot, found.slice());
        found.release();
    }
    return view.horospheresAt(slot);
}

bool isFaceOfNode(Plane plane) {
    uint index = 0;
    while (index < FACE_COUNT && plane != Plane.ofFace(cast(Face) index) && plane != -Plane.ofFace(cast(Face) index)) {
        index += 1;
    }
    return index < FACE_COUNT;
}

bool isEdgeOfNode(ref const EdgeLine line) {
    return isFaceOfNode(line.first) && isFaceOfNode(line.second);
}

bool isFarAbove(ref const GraphView view, ref const HorosphereRef near) {
    return view.horospheres.isDropped(near.horosphere) && near.plane.height > view.horospheres.knownTo(near.horosphere);
}

Maybe!HorosphereRef carriedDown(ref const GraphView view, HorosphereRef moved, uint slot) {
    const(Horosphere)* found = &view.horospheres.horosphere(moved.horosphere);
    Array!Face path = view.pathBetween(found.footNode, slot);
    moved.plane = found.plane.carriedAlong(path.slice());
    path.release();
    float depth = (found.edges + 1) * view.edgeOf();
    if (moved.plane.height <= view.horospheres.knownTo(moved.horosphere) || (isEdgeOfNode(moved.column) && moved.plane.height <= depth)) {
        return Maybe!HorosphereRef.of(moved);
    } else {
        return Maybe!HorosphereRef.init;
    }
}

bool isWithinColumn(ref const GraphView view, ref const HorosphereRef near) {
    return columnDistanceOf(near, Point!float.origin()) <= view.columnReach() + NODE_RADIUS;
}

double sinhOutsideCrown(double sinhHeight, double sinhFirst, double sinhSecond, double spread) {
    double aside = sinhFirst * sinhFirst + sinhSecond * sinhSecond;
    return sqrt(aside) * cosh(spread) - sqrt(1 + sinhHeight * sinhHeight + aside) * sinh(spread);
}

bool isInCrown(ref const Horospheres horospheres, ref const HorosphereRef near, Point!float point, float slack) {
    float spread = horospheres.recordOf(near.horosphere).crown;
    float height = near.plane.distanceTo(point);
    LineOffset offset = offsetFrom(near.column, point);
    return spread > 0 && height > -slack && sinhOutsideCrown(sinh(cast(double) height), offset.along, offset.across, spread) <= sinh(cast(double) slack);
}

bool isWithinCrown(ref const GraphView view, ref const HorosphereRef near) {
    return view.horospheres.isInCrown(near, Point!float.origin(), NODE_RADIUS);
}

bool isWithinPlaneReach(ref const GraphView view, ref const HorosphereRef near, float planeReach) {
    if (view.horospheres.isUpright(near.horosphere)) {
        return view.isWithinColumn(near) || view.isWithinCrown(near);
    } else {
        return near.plane.height <= planeReach + NODE_RADIUS;
    }
}

bool isWithinRisingReach(Plane plane) {
    return fabsf(plane.height) <= RISE_REACH + NODE_RADIUS;
}

void discoverHorospheres(ref GraphView view, uint slot, ref Array!HorosphereRef found) {
    ParentList parents = view.parents(slot);
    foreach (link; parents.links[0 .. parents.count]) {
        foreach (near; view.ensureHorospheresAt(link.slot)) {
            if (!found.contains(view.horospheres, near.horosphere)) {
                HorosphereRef moved = near.across(link.side);
                if (view.isFarAbove(near)) {
                    Maybe!HorosphereRef carried = view.carriedDown(moved, slot);
                    if (carried.exists) {
                        found.append(carried.value);
                    }
                } else if (view.isWithinPlaneReach(moved, view.horospheres.knownTo(moved.horosphere)) || view.horospheres.isInFootCorridor(moved, view.edgeOf())) {
                    found.append(moved);
                }
            }
        }
    }
    view.ensureSproutedAt(slot);
    const(DroppedGround)* dropped = view.horospheres.droppedAt.find(view.idAt(slot));
    if (dropped !is null && !found.contains(view.horospheres, dropped.horosphere)) {
        Maybe!HorosphereRef seeded = view.carriedDown(HorosphereRef(Plane.init, dropped.column, dropped.horosphere), slot);
        found.append(seeded.value);
    }
    Plane surface = view.ensureState(slot).surface;
    if (!view.isAboveAllRising(surface)) {
        view.addRisingOver(slot, ROOT, surface, found);
    }
    size_t index = 0;
    while (index < found.length) {
        HorosphereId over = found.ptr[index].horosphere;
        if (!view.horospheres.isUpright(over) && !view.horospheres.isHanging(over) && isWithinRisingReach(found.ptr[index].plane)) {
            view.addRisingOver(slot, over, found.ptr[index].plane, found);
        }
        index += 1;
    }
}

Maybe!Face descentFace(Plane carried, float altitude) {
    if (altitude > DESCENT_ALTITUDE) {
        Maybe!Face lowest;
        float lowestAltitude = 0;
        PlaneMeasure measured = carried.measure();
        double[FACE_COUNT] along = void;
        foreach (index; 0 .. FACE_COUNT) {
            along[index] = fabs(measured.normal.minkowski(MIRRORED_ORIGINS[index].as!double()));
        }
        double least = along[0];
        foreach (index; 1 .. FACE_COUNT) {
            least = lowerOf(least, along[index]);
        }
        foreach (index; 0 .. FACE_COUNT) {
            if (along[index] <= least * DESCENT_TIE_SLACK || along[index] * measured.scale < DESCENT_TIE_FLOOR) {
                float candidate = fabsf(measured.distanceTo(Point!float(MIRRORED_ORIGINS[index])));
                if (!lowest.exists || candidate < lowestAltitude) {
                    lowestAltitude = candidate;
                    lowest = Maybe!Face.of(cast(Face) index);
                }
            }
        }
        if (lowest.exists && lowestAltitude < altitude - DESCENT_TOLERANCE) {
            return lowest;
        } else {
            return Maybe!Face.init;
        }
    } else {
        return Maybe!Face.init;
    }
}

uint ensureGroundNode(ref GraphView view, uint slot, HorosphereId horosphere) {
    uint current = slot;
    Vec4!double center = Vec4!double.origin();
    Plane carried = view.ensurePlaneIn(horosphere, current);
    float altitude = fabsf(carried.height);
    Maybe!Face lower = descentFace(carried, altitude);
    while (lower.exists) {
        current = view.ensureNeighborSlot(current, lower.value);
        center = mirror(lower.value).as!double() * center;
        carried = view.ensurePlaneIn(horosphere, current);
        altitude = fabsf(carried.height);
        lower = descentFace(carried, altitude);
    }
    Vec4!double normal = carried.unitNormal();
    Vec4!double foot = footOn(normal, center);
    float lift = GROUND_LIFT_FACTOR * FACE_DISTANCE;
    Vec4!double above = foot * cosh(lift) + normal * sinh(lift);
    Motion!float toAbove = Motion!float.shiftTo(Point!float(above.as!float()));
    return view.slotOf(view.ensureNormalized(Position(view.idAt(current), toAbove)).node).value;
}

bool isAboveAllRising(ref const GraphView view, Plane parent) {
    return parent.height > RISE_REACH + NODE_RADIUS + view.horospheres.tallestRise * view.edgeOf() + RING_SPREAD;
}

void addRisingOver(ref GraphView view, uint slot, HorosphereId horosphere, Plane parent, ref Array!HorosphereRef found) {
    uint ground = view.ensureGroundNode(slot, horosphere);
    foreach (risen; view.ensureRising(ground, horosphere)) {
        if (!found.contains(view.horospheres, risen) && !view.isAboveHangingReach(risen, parent)) {
            Maybe!HorosphereRef near = view.refWithinReach(risen, slot);
            if (near.exists) {
                found.append(near.value);
            }
        }
    }
    foreach (risen; view.ensureCorridorRising(ground, horosphere)) {
        if (!found.contains(view.horospheres, risen)) {
            Maybe!HorosphereRef near = view.refAlongCorridor(risen, slot);
            if (near.exists && view.horospheres.isInFootCorridor(near.value, view.edgeOf())) {
                found.append(near.value);
            }
        }
    }
}

bool isInFootCorridor(ref const Horospheres horospheres, ref const HorosphereRef near, float edge) {
    const(Horosphere)* risen = &horospheres.horosphere(near.horosphere);
    float spread = horospheres.kinds.ptr[risen.kind].footSpread;
    float rise = risen.edges * edge;
    float reach = spread * rise + NODE_RADIUS;
    float aside = sinhf(NODE_RADIUS + FOOT_CORRIDOR_EDGES * edge);
    LineOffset offset = offsetFrom(near.column, Point!float.origin());
    return spread > 0 && !(near.plane.height < -reach) && !(near.plane.height > rise + reach) && offset.distance() <= reach && (fabsf(offset.along) <= aside || fabsf(offset.across) <= aside);
}

bool isAboveHangingReach(ref const GraphView view, HorosphereId risen, Plane parent) {
    if (!view.horospheres.isHanging(risen)) {
        return false;
    } else {
        float depth = view.horospheres.horosphere(risen).edges * view.edgeOf();
        return parent.height > RISE_REACH + NODE_RADIUS + REACH_MARGIN - depth;
    }
}

Maybe!HorosphereRef withinRiseReach(ref const GraphView view, HorosphereRef near) {
    if (view.isWithinPlaneReach(near, RISE_REACH)) {
        return Maybe!HorosphereRef.of(near);
    } else {
        return Maybe!HorosphereRef.init;
    }
}

Maybe!HorosphereRef refFromParents(ref const GraphView view, HorosphereId horosphere, uint slot) {
    ParentList parents = view.parents(slot);
    Maybe!HorosphereRef found;
    foreach (link; parents.links[0 .. parents.count]) {
        foreach (ref near; view.horospheresAt(link.slot)) {
            if (!found.exists && near.horosphere == horosphere) {
                found = Maybe!HorosphereRef.of(near.across(link.side));
            }
        }
    }
    return found;
}

Maybe!HorosphereRef refWithinReach(ref const GraphView view, HorosphereId horosphere, uint slot) {
    Maybe!HorosphereRef inherited = view.refFromParents(horosphere, slot);
    if (inherited.exists) {
        return view.withinRiseReach(inherited.value);
    } else {
        return view.refAlongPath(horosphere, slot);
    }
}

Maybe!HorosphereRef refAlongCorridor(ref const GraphView view, HorosphereId horosphere, uint slot) {
    if (!view.horospheres.isUpright(horosphere)) {
        return view.refWithinReach(horosphere, slot);
    } else {
        Maybe!HorosphereRef inherited = view.refFromParents(horosphere, slot);
        if (inherited.exists) {
            return inherited;
        } else {
            const(Horosphere)* found = &view.horospheres.horosphere(horosphere);
            Array!Face path = view.pathBetween(found.footNode, slot);
            HorosphereRef carried = HorosphereRef(found.plane.carriedAlong(path.slice()), found.column.carriedAlong(path.slice()), horosphere);
            path.release();
            return Maybe!HorosphereRef.of(carried);
        }
    }
}

Maybe!HorosphereRef refAlongPath(ref const GraphView view, HorosphereId horosphere, uint slot) {
    const(Horosphere)* found = &view.horospheres.horosphere(horosphere);
    Array!Face path = view.pathBetween(found.footNode, slot);
    Vec4!double center = centerAlong(path.slice());
    Maybe!HorosphereRef reached;
    if (view.horospheres.isUpright(horosphere)) {
        if (!isLineBeyond(found.column, center, view.columnReach() + NODE_RADIUS + REACH_MARGIN) || !isCrownBeyond(*found, center, view.horospheres.recordOf(horosphere).crown, NODE_RADIUS + REACH_MARGIN)) {
            HorosphereRef carried = HorosphereRef(found.plane.carriedAlong(path.slice()), found.column.carriedAlong(path.slice()), horosphere);
            if (view.isWithinColumn(carried) || view.isWithinCrown(carried)) {
                reached = Maybe!HorosphereRef.of(carried);
            }
        }
    } else if (!isPlaneBeyond(found.plane, center, RISE_REACH + NODE_RADIUS + REACH_MARGIN)) {
        Plane plane = found.plane.carriedAlong(path.slice());
        if (plane.height <= RISE_REACH + NODE_RADIUS) {
            reached = Maybe!HorosphereRef.of(HorosphereRef(plane, found.column.carriedAlong(path.slice()), horosphere));
        }
    }
    path.release();
    return reached;
}

Vec4!double centerAlong(const(Face)[] path) {
    Vec4!double center = Vec4!double.origin();
    foreach (side; path) {
        center = mirror(side).as!double() * center;
    }
    return center;
}

double sinhFrom(ref const Plane plane, Vec4!double point) {
    return plane.measure().sinhDistanceAt(point);
}

bool isPlaneBeyond(ref const Plane plane, Vec4!double point, float reach) {
    return sinhFrom(plane, point) > sinh(reach);
}

bool isCrownBeyond(ref const Horosphere risen, Vec4!double point, float spread, float reach) {
    return !(spread > 0) || sinhOutsideCrown(sinhFrom(risen.plane, point), sinhFrom(risen.column.first, point), sinhFrom(risen.column.second, point), spread) > sinh(reach);
}

bool isLineBeyond(ref const EdgeLine line, Vec4!double point, float reach) {
    double first = sinhFrom(line.first, point);
    double second = sinhFrom(line.second, point);
    double limit = sinh(reach);
    return first * first + second * second > limit * limit;
}

const(HorosphereId)[] ensureRising(ref GraphView view, uint ground, HorosphereId horosphere) {
    return view.ensureRisingBy(ground, horosphere, RisingReach.ring);
}

const(HorosphereId)[] ensureCorridorRising(ref GraphView view, uint ground, HorosphereId horosphere) {
    return view.ensureRisingBy(ground, horosphere, RisingReach.corridor);
}

bool isRisingWithin(ref const GraphView view, const(uint)[] ring, uint face, uint kind, RisingReach reach) {
    final switch (reach) {
        case RisingReach.ring:
            return ring.isListed(face) || view.horospheres.isUprightKind(kind);
        case RisingReach.corridor:
            return (view.horospheres.isUprightKind(kind) || !ring.isListed(face)) && view.horospheres.kinds.ptr[kind].footSpread > 0;
    }
}

const(HorosphereId)[] ensureRisingBy(ref GraphView view, uint ground, HorosphereId horosphere, RisingReach reach) {
    GroundKey key = GroundKey(view.idAt(ground), horosphere, reach);
    Maybe!(const(HorosphereId)[]) known = view.knownRising(key);
    if (known.exists) {
        return known.value;
    } else if (view.owner !is null) {
        (*view.owner).settleRising(ground, horosphere, reach);
        return view.knownRising(key).value;
    } else {
        Face label = view.horospheres.labelOf(horosphere);
        uint[GROUND_RING] ring = view.ensureGroundRing(ground, label);
        RisingFound found;
        view.addWideRising(ring, horosphere, label, found);
        foreach (each, ref list; found.lists) {
            GroundKey made = GroundKey(key.ground, horosphere, cast(RisingReach) each);
            if (!view.knownRising(made).exists) {
                view.storeRising(made, list.slice());
            }
            list.release();
        }
        return view.knownRising(key).value;
    }
}

void settleRising(ref Graph graph, uint ground, HorosphereId horosphere, RisingReach reach) {
    GraphView* view = &graph.risingView;
    view.graph = &graph;
    bool settled = false;
    while (!settled) {
        view.forget();
        (*view).ensureRisingBy(ground, horosphere, reach);
        settled = !view.isBlocked;
        if (settled) {
            graph.applyStates(*view);
            graph.applyDiscoveries(*view);
        } else {
            graph.makeWantedHorospheres(*view);
        }
    }
}

struct RisingFound {
    Array!HorosphereId[RisingReach.max + 1] lists;
}

void addWideRising(ref GraphView view, ref const uint[GROUND_RING] ring, HorosphereId horosphere, Face label, ref RisingFound found) {
    uint[MOST_NEAR_RINGS] wide = void;
    uint wideCount = 0;
    foreach (face; ring) {
        foreach (outer; view.ensureGroundRing(face, label)) {
            if (!wide[0 .. wideCount].isListed(outer)) {
                wide[wideCount] = outer;
                wideCount += 1;
            }
        }
    }
    foreach (face; wide[0 .. wideCount]) {
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            if (sideAxis(corner, label) < 3) {
                view.addRisingAt(ring, face, corner, horosphere, found);
            }
        }
    }
}

void addRisingAt(ref GraphView view, ref const uint[GROUND_RING] ring, uint face, Corner corner, HorosphereId horosphere, ref RisingFound found) {
    ClaimKey rooted = view.rootedCorner(face, corner).key;
    Rise rise = view.ensureRiseAt(rooted, face, corner, horosphere);
    if (rise.kind.exists) {
        foreach (each, ref list; found.lists) {
            if (view.isRisingWithin(ring[], face, rise.kind.value, cast(RisingReach) each)) {
                Maybe!HorosphereId made = view.ensureHorosphere(rooted, face, corner, horosphere, rise);
                if (made.exists && !list.slice().isListed(made.value)) {
                    list.append(made.value);
                }
            }
        }
    }
}

Rise ensureRise(ref GraphView view, uint face, Corner corner, HorosphereId horosphere) {
    return view.ensureRiseAt(view.rootedCorner(face, corner).key, face, corner, horosphere);
}

Rise ensureRiseAt(ref GraphView view, ClaimKey rooted, uint face, Corner corner, HorosphereId horosphere) {
    SlotCorner at = SlotCorner(rooted.slot, corner);
    if (view.hasChoice(at)) {
        return view.choiceAt(at);
    } else {
        Rise rise = view.ensureChosenRise(face, corner, horosphere, view.cornerKeyOf(rooted));
        view.storeChoice(at, rise);
        return rise;
    }
}

Maybe!HorosphereId ensureHorosphereOver(ref GraphView view, uint face, Corner corner, HorosphereId horosphere) {
    ClaimKey rooted = view.rootedCorner(face, corner).key;
    Rise rise = view.ensureRiseAt(rooted, face, corner, horosphere);
    if (rise.kind.exists) {
        return view.ensureHorosphere(rooted, face, corner, horosphere, rise);
    } else {
        return Maybe!HorosphereId.init;
    }
}

SiteFrame[GROUND_EDGES] ensureNeighbors(ref GraphView view, SiteFrame site) {
    SiteFrame[GROUND_EDGES] neighbors = void;
    SiteFrame heading = site;
    foreach (edge; 0 .. GROUND_EDGES) {
        neighbors[edge] = forwarded(heading, 1);
        heading = view.turnSite(heading, Turn.right);
    }
    return neighbors;
}

ulong vertexHashOf(CornerKey key) {
    return SplitMix(mixedSeed(key.node.spice(), key.corner, SitePart.vertex)).next();
}

bool probeOutranked(ref GraphView view, SiteFrame neighbor, ulong mine) {
    CornerKey key = view.cornerKeyOf(view.ensureSiteOrigin(neighbor).key);
    ulong theirs = vertexHashOf(key);
    return view.horospheres.forced.find(key) !is null || (view.horospheres.rolled(theirs).kind.exists && theirs > mine);
}

Rise ensureChosenRise(ref GraphView view, uint face, Corner corner, HorosphereId horosphere, CornerKey key) {
    const(Rise)* forcedRise = view.horospheres.forced.find(key);
    if (forcedRise !is null) {
        return *forcedRise;
    } else {
        SiteFrame site = groundSite(face, corner, view.horospheres.labelOf(horosphere));
        ulong mine = vertexHashOf(key);
        Rise rise = view.horospheres.rolled(mine);
        if (!rise.kind.exists || !view.horospheres.canRiseFrom(horosphere, rise.kind.value) || !(SplitMix(mine ^ BEARS_SALT).unit() < view.horospheres.bearsOf(horosphere))) {
            return Rise.init;
        } else {
            SiteFrame[GROUND_EDGES] neighbors = view.ensureNeighbors(site);
            uint edge = 0;
            while (edge < GROUND_EDGES && !view.probeOutranked(neighbors[edge], mine)) {
                edge += 1;
            }
            if (edge != GROUND_EDGES) {
                return Rise.init;
            } else {
                if (view.horospheres.kinds.ptr[rise.kind.value].form != HorosphereForm.hanging) {
                    rise.edges = higherOf(rise.edges, view.horospheres.leastRiseOver(horosphere));
                }
                Rise fitting = view.ensureFittingRise(site, horosphere, rise, mine);
                if (fitting.kind.exists && view.probeRiseClear(face, corner, horosphere, fitting)) {
                    return fitting;
                } else {
                    return Rise.init;
                }
            }
        }
    }
}

float ensureReliefAt(ref GraphView view, SiteFrame vertex, HorosphereId horosphere) {
    ClaimKey key = view.ensureSiteOrigin(vertex).key;
    return view.ensureVertexClimate(key.slot, cast(Corner) key.feature).shaped(view.palette(), view.horospheres.dressOf(horosphere)).relief;
}

float ensurePeakAround(ref GraphView view, SiteFrame vertex) {
    ClaimKey key = view.ensureSiteOrigin(vertex).key;
    float peak = -float.infinity;
    foreach (node; view.ensureNodesAround(key.slot, cast(Corner) key.feature)) {
        peak = higherOf(peak, view.ensureClimate(node).uncalmedRelief(view.palette()));
    }
    return peak;
}

Rise ensureFittingRise(ref GraphView view, SiteFrame vertex, HorosphereId horosphere, Rise rise, ulong hash) {
    if (view.horospheres.fillOf(horosphere) != Fill.terrain || !view.horospheres.kinds.ptr[rise.kind.value].heights.isBounded()) {
        return rise;
    } else {
        float peak = view.ensurePeakAround(vertex);
        float height = rise.edges * view.edgeOf();
        if (view.horospheres.kinds.ptr[rise.kind.value].heights.admits(peak, height)) {
            return rise;
        } else if (view.horospheres.isUprightKind(rise.kind.value)) {
            return Rise.init;
        } else {
            return view.horospheres.redrawn(horosphere, hash, rise.edges, peak, height);
        }
    }
}

struct RiseLine {
    Vec4!float base;
    Vec4!float along;
}

RiseLine riseLineOver(Corner corner, Face label, float edge) {
    Corner upper = corner.across[sideAxis(corner, label)];
    Vec4!float base = (corner.cornerToNode * Point!float.origin()).v;
    Vec4!float next = (upper.cornerToNode * Point!float.origin()).v;
    return RiseLine(base, (next - base * coshf(edge)) * (1.0f / sinhf(edge)));
}

Plane risenPlaneOver(Corner corner, Face label, ubyte edges, float edge) {
    RiseLine line = riseLineOver(corner, label, edge);
    float rise = edges * edge;
    return Plane.fromNormal(-(line.base * sinhf(rise) + line.along * coshf(rise)));
}

bool isRayApart(Vec4!float base, Vec4!float along, Plane plane, float separation) {
    Vec4!double normal = plane.unitNormal();
    double a = base.as!double().minkowski(normal);
    double b = along.as!double().minkowski(normal);
    double least = fabs(a);
    if ((a > 0) != (b > 0)) {
        double remaining = a * a - b * b;
        least = 0;
        if (remaining > 0) {
            least = sqrt(remaining);
        }
    }
    return least >= sinh(separation);
}

bool probeRiseClear(ref GraphView view, uint face, Corner corner, HorosphereId horosphere, Rise rise) {
    HorosphereForm form = view.horospheres.kinds.ptr[rise.kind.value].form;
    if (form == HorosphereForm.sunken || form == HorosphereForm.hanging) {
        return view.horospheres.canRiseFrom(horosphere, rise.kind.value);
    } else {
        uint foot = view.ensureAirSideNode(face, corner, view.horospheres.labelOf(horosphere));
        if (view.horospheres.isUprightKind(rise.kind.value)) {
            return view.probeColumnClearOfAncestors(foot, corner, horosphere);
        } else {
            return view.probeClearOfAncestors(foot, corner, horosphere, rise.edges);
        }
    }
}

bool probeColumnClearOfAncestors(ref GraphView view, uint face, Corner corner, HorosphereId horosphere) {
    RiseLine line = riseLineOver(corner, view.horospheres.labelOf(horosphere), view.edgeOf());
    float separation = CLEARANCE_EDGES * view.edgeOf();
    return isClearOfAncestors!((Plane plane) => isRayApart(line.base, line.along, plane, separation))(view, face, horosphere);
}

bool isClearOfAncestors(alias isClearOf)(ref GraphView view, uint face, HorosphereId horosphere) {
    HorosphereId ancestor = horosphere;
    bool clear = true;
    while (clear && ancestor != ROOT) {
        ancestor = view.horospheres.horosphere(ancestor).parent;
        clear = isClearOf(view.ensurePlaneIn(ancestor, face));
    }
    return clear;
}

Plane ensurePlaneIn(ref GraphView view, HorosphereId horosphere, uint slot) {
    if (horosphere == ROOT) {
        return view.ensureState(slot).surface;
    } else if (view.owner !is null) {
        return view.planeAlongPath(horosphere, slot);
    } else {
        const(Plane)* known = view.planes.find(PlaneKey(slot, horosphere));
        if (known !is null) {
            return *known;
        } else {
            Plane carried = view.planeAlongPath(horosphere, slot);
            view.planes.insert(PlaneKey(slot, horosphere), carried);
            return carried;
        }
    }
}

Plane planeAlongPath(ref const GraphView view, HorosphereId horosphere, uint slot) {
    const(Horosphere)* found = &view.horospheres.horosphere(horosphere);
    Array!Face path = view.pathBetween(found.footNode, slot);
    Plane carried = found.plane.carriedAlong(path.slice());
    path.release();
    return carried;
}

bool isApart(Plane first, Plane second, float separation) {
    double product = first.scaledNormal().minkowski(second.scaledNormal());
    return product < 0 && log(-product) + logCosh(first.height) + logCosh(second.height) >= log(cosh(separation)) - APART_TOLERANCE;
}

bool probeClearOfAncestors(ref GraphView view, uint face, Corner corner, HorosphereId horosphere, ubyte edges) {
    Plane candidate = risenPlaneOver(corner, view.horospheres.labelOf(horosphere), edges, view.edgeOf());
    float separation = CLEARANCE_EDGES * view.edgeOf();
    return isClearOfAncestors!((Plane plane) => isApart(candidate, plane, separation))(view, face, horosphere);
}

uint ensureAirSideNode(ref GraphView view, uint node, Corner corner, Face label) {
    uint slot = node;
    uint crossings = 0;
    Maybe!ParentEntry lower = parentOnCorner(view.parents(slot), corner);
    while (lower.exists) {
        if (lower.value.side == label) {
            crossings += 1;
        }
        slot = lower.value.slot;
        lower = parentOnCorner(view.parents(slot), corner);
    }
    if (crossings % 2 == 1) {
        slot = view.ensureNeighborSlot(slot, label);
    }
    return slot;
}

EdgeLine edgeLineOver(Corner corner, Face label) {
    Face[2] sides;
    uint count = 0;
    foreach (side; corner.faces) {
        if (side != label) {
            sides[count] = side;
            count += 1;
        }
    }
    return EdgeLine(Plane.ofFace(sides[0]), Plane.ofFace(sides[1]));
}

Horosphere risenHorosphere(ref GraphView view, uint face, Corner corner, HorosphereId parent, Rise rise) {
    Face parentLabel = view.horospheres.labelOf(parent);
    Horosphere made;
    made.parent = parent;
    made.kind = rise.kind.value;
    made.edges = rise.edges;
    made.stage = HorosphereStage.open;
    if (view.horospheres.isUprightKind(rise.kind.value)) {
        uint foot = view.ensureAirSideNode(face, corner, parentLabel);
        made.plane = view.ensurePlaneIn(parent, foot);
        made.column = edgeLineOver(corner, parentLabel);
        made.foot = groundSite(foot, corner, parentLabel);
        made.footNode = foot;
        made.label = parentLabel;
    } else {
        Turn away = Turn.pitchUp;
        if (view.horospheres.kinds.ptr[rise.kind.value].form == HorosphereForm.hanging) {
            away = Turn.pitchDown;
        }
        view.layAtEndOf(made, view.turnSite(groundSite(face, corner, parentLabel), away));
    }
    return made;
}

void layAtEndOf(ref GraphView view, ref Horosphere made, SiteFrame tower) {
    SiteFrame top = view.moveToLevel(forwarded(tower, made.edges), 0);
    Face label = top.zSide();
    uint foot = view.ensureAirSideNode(top.node, top.corner, label);
    made.plane = -Plane.ofFace(label);
    made.column = edgeLineOver(top.corner, label);
    made.foot = groundSite(foot, top.corner, label);
    made.footNode = foot;
    made.label = label;
}

HorosphereId storeNewHorosphere(ref Graph graph, Horosphere made) {
    if (graph.horospheres.freeHorospheres.length > 0) {
        HorosphereId id = graph.horospheres.freeHorospheres.ptr[graph.horospheres.freeHorospheres.length - 1];
        graph.horospheres.freeHorospheres.length -= 1;
        graph.horospheres.horospheres.ptr[id.index] = made;
        return id;
    } else {
        HorosphereId id = HorosphereId.ofIndex(graph.horospheres.horospheres.length);
        graph.horospheres.horospheres.append(made);
        return id;
    }
}

bool dropGround(ref Graph graph, uint at, Corner corner, SiteFrame down, uint kind, ubyte edges) {
    if (graph.horospheres.droppedAt.find(graph.idAt(at)) !is null) {
        return false;
    } else {
        Horosphere made;
        made.kind = kind;
        made.edges = edges;
        made.stage = HorosphereStage.open;
        graph.view.layAtEndOf(made, down);
        HorosphereId id = graph.storeNewHorosphere(made);
        graph.horospheres.droppedAt.insert(graph.idAt(at), DroppedGround(id, edgeLineOver(corner, down.zSide())));
        graph.reference(made.footNode);
        graph.reference(at);
        return true;
    }
}

SiteFrame ensureSiteAside(ref GraphView view, SiteFrame foot, Face label, uint edges) {
    SiteFrame reached = view.moveToLevel(forwarded(foot, edges), 0);
    return groundSite(view.ensureAirSideNode(reached.node, reached.corner, label), reached.corner, label);
}

HorosphereId makeHorosphere(ref Graph graph, ClaimKey rooted, uint face, Corner corner, HorosphereId parent, Rise rise) {
    CornerKey key = graph.view.cornerKeyOf(rooted);
    Horosphere made = graph.view.risenHorosphere(face, corner, parent, rise);
    made.key = key;
    made.keySlot = rooted.slot;
    HorosphereId id = graph.storeNewHorosphere(made);
    graph.horospheres.horosphereOf.insert(key, id);
    graph.reference(made.footNode);
    graph.reference(rooted.slot);
    if (parent != ROOT) {
        graph.horospheres.horospheres.ptr[parent.index].users += 1;
    }
    const(HorosphereKind)* kind = &graph.horospheres.kinds.ptr[made.kind];
    if (kind.dropsKind.exists) {
        SiteFrame aside = graph.view.ensureSiteAside(made.foot, made.label, kind.dropsAside);
        graph.dropGround(aside.node, aside.corner, graph.view.turnSite(aside, Turn.pitchDown), kind.dropsKind.value, kind.dropsEdges);
    }
    return id;
}

bool isIdle(ref const Graph graph, ref const Horosphere horosphere) {
    return horosphere.stage != HorosphereStage.free && graph.horospheres.kinds.ptr[horosphere.kind].form != HorosphereForm.dropped && horosphere.users == 0 && horosphere.tiles == 0 && graph.horospheres.forced.find(horosphere.key) is null;
}

void releaseIdleHorospheres(ref Graph graph) {
    uint released = 0;
    foreach (index; 0 .. graph.horospheres.horospheres.length) {
        HorosphereId idle = HorosphereId.ofIndex(index);
        while (idle != ROOT && graph.isIdle(graph.horospheres.horosphere(idle))) {
            HorosphereId parent = graph.horospheres.horosphere(idle).parent;
            graph.releaseHorosphere(idle);
            released += 1;
            idle = parent;
        }
    }
    if (released > 0) {
        graph.horospheres.forgetRising();
    }
}

void releaseHorosphere(ref Graph graph, HorosphereId id) {
    Horosphere released = graph.horospheres.horosphere(id);
    graph.unreference(released.footNode);
    graph.unreference(released.keySlot);
    graph.horospheres.horosphereOf.remove(released.key);
    if (released.parent != ROOT) {
        graph.horospheres.horospheres.ptr[released.parent.index].users -= 1;
    }
    graph.horospheres.horospheres.ptr[id.index] = Horosphere.init;
    graph.horospheres.freeHorospheres.append(id);
}

bool openHorosphere(ref Graph graph, SiteFrame site, Rise rise) {
    SiteFrame at = graph.view.moveToLevel(site, 0);
    SiteFrame ground = groundSite(at.node, at.corner, at.ySide);
    SiteFrame[GROUND_EDGES] neighbors = graph.view.ensureNeighbors(ground);
    uint edge = 0;
    while (edge < GROUND_EDGES && !graph.isForcedAt(neighbors[edge])) {
        edge += 1;
    }
    if (edge < GROUND_EDGES) {
        return false;
    } else {
        ClaimKey key = graph.view.ensureSiteOrigin(ground).key;
        graph.horospheres.forced.insert(graph.view.cornerKeyOf(key), rise);
        graph.horospheres.tallestRise = higherOf(graph.horospheres.tallestRise, rise.edges);
        graph.reference(key.slot);
        graph.forgetDiscoveries();
        return true;
    }
}

bool isForcedAt(ref Graph graph, SiteFrame site) {
    CornerKey key = graph.view.cornerKeyOf(graph.view.ensureSiteOrigin(site).key);
    return graph.horospheres.forced.find(key) !is null;
}

void forgetDiscoveries(ref Graph graph) {
    foreach (slot; 0 .. graph.slotCount) {
        if (graph.horospheres.hasHorospheresAt(slot)) {
            graph.horospheres.forget(slot);
        } else {
            *graph.horospheres.rises.at(slot) = NodeRises.init;
        }
    }
    graph.horospheres.forgetRising();
}

Grounds ensureGrounds(ref GraphView view, uint slot) {
    Plane surface = view.ensureState(slot).surface;
    return groundsOf(view.horospheres, surface, view.ensureHorospheresAt(slot));
}

Grounds groundsIn(ref const Graph graph, uint slot) {
    return groundsOf(graph.horospheres, graph.stateAt(slot).surface, graph.horospheres.horospheresAt(slot));
}

Grounds groundsOf(ref const Horospheres horospheres, Plane surface, const(HorosphereRef)[] near) {
    Grounds grounds;
    grounds.items[0] = Ground(surface, horospheres.fillOf(ROOT), ROOT, horospheres.crustOf(ROOT));
    grounds.count = 1;
    foreach (found; near) {
        if (!horospheres.isUpright(found.horosphere) && found.plane.height <= horospheres.knownTo(found.horosphere)) {
            Ground ground = Ground(found.plane, horospheres.fillOf(found.horosphere), found.horosphere, horospheres.crustOf(found.horosphere), horospheres.dressOf(found.horosphere));
            if (grounds.count < MOST_GROUNDS) {
                grounds.items[grounds.count] = ground;
                grounds.count += 1;
            } else {
                uint farthest = grounds.farthestRisen();
                if (found.plane.height < grounds.items[farthest].surface.height) {
                    grounds.items[farthest] = ground;
                }
            }
        }
    }
    return grounds;
}

ChunkPoint chunkPointOf(Point!float point) {
    ChunkPoint best;
    float leastOutside = 0;
    foreach (index; 0 .. CORNER_COUNT) {
        Corner corner = cast(Corner) index;
        Vec4!float dual = corner.nodeToCorner * point.v;
        Vec3!float coords = void;
        float outside = 0;
        foreach (axis; 0 .. 3) {
            coords[axis] = dual.c[axis] / dual.c[3] * (1 / cubeScale());
            outside = higherOf(-coords[axis], outside);
            outside = higherOf(coords[axis] - 1, outside);
        }
        if (index == 0 || outside < leastOutside) {
            leastOutside = outside;
            best = ChunkPoint(coords, corner);
        }
    }
    return best;
}

float heightAbove(float relief, float altitude, Fill fill) {
    if (fill == Fill.terrain) {
        return altitude - relief;
    } else {
        return altitude;
    }
}

bool isNearerAt(ref const GraphView view, SiteFrame tower, Plane own, Plane child, int z) {
    float half = edgeCells(view.layout.dimension) / 2;
    float[2] sides = [-half, half];
    bool nearer = false;
    foreach (x; sides) {
        foreach (y; sides) {
            Point!float point = sitePlacement(tower, view.layout) * columnPoint(view.layout, ColumnSpot(x, y, z));
            nearer = nearer || child.distanceTo(point) < own.distanceTo(point);
        }
    }
    return nearer;
}

int ensureHeadroomAlong(ref GraphView view, SiteFrame tower, HorosphereId horosphere, int most) {
    int lowest = LOWEST_RISE_EDGES * edgeCells(view.layout.dimension) / 2;
    if (most <= lowest) {
        return most;
    } else {
        const(HorosphereId)[] risen = view.ensureRising(view.ensureGroundNode(tower.node, horosphere), horosphere);
        Plane own = view.ensurePlaneIn(horosphere, tower.node);
        int clear = most;
        foreach (child; risen) {
            if (!view.horospheres.isUpright(child) && !view.horospheres.isHanging(child)) {
                Plane ceiling = view.ensurePlaneIn(child, tower.node);
                if (view.isNearerAt(tower, own, ceiling, clear)) {
                    int open = lowest;
                    while (clear - open > 1) {
                        int middle = (open + clear) / 2;
                        if (view.isNearerAt(tower, own, ceiling, middle)) {
                            clear = middle;
                        } else {
                            open = middle;
                        }
                    }
                    clear = open;
                }
            }
        }
        return clear;
    }
}

Climate ensureVertexClimate(ref GraphView view, uint slot, Corner corner) {
    Climate[AROUND] around;
    foreach (crossed, node; view.ensureNodesAround(slot, corner)) {
        around[crossed] = view.ensureState(node).climate.climate(view.palette());
    }
    return Climate.mean(around[]);
}

