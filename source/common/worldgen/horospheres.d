module common.worldgen.horospheres;

import core.math : sqrt;
import core.stdc.math : acoshf, cosf, cosh, coshf, expf, fabs, fabsf, floorf, log, sinf, sinh, sinhf, sqrtf;
import core.stdc.string : memcpy;
import base.array : Array;
import base.flags : Readiness;
import base.hashmap : HashMap, TABLE_MULTIPLIER;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, higherOf, lowerOf;
import base.slab : Run, RunPool, Slab;
import base.splitmix : SplitMix, unitOf;
import base.vector3 : Vec3, cross, dot, magnitude, minus, negated, plus, scaled;
import common.graph : Graph, NodeId, ParentEntry, ParentList, ROOT_NODE;
import common.look : Look;
import common.neighbors : Lacking;
import common.node : Awaited, GROUND_PART;
import common.position : Position;
import common.traversal : MIRRORED_ORIGINS, isListed;
import common.view : Foresight, GraphView, SlotCorner, SlotKey, WantedHorosphere;
import common.worldgen.blueprint : Below, Cover, Spin, Under, floorDivision;
import common.worldgen.building : Building;
import common.worldgen.climate : ClimateSpread, SURFACE_DRAWS, drawnClimate, groundAt;
import plugins.api.api : MOST_MATERIALS;
import common.worldgen.climate : Climate, CubeClimate, NodeClimate, UNDERSIDE_SWING, reliefBound, reliefSlack, shieldSlack, smoothRamp, strataSlack, swellBound, swellSlack;
import common.worldgen.generation : NodeState, anchorDistanceOf, anchorMotionOf;
import common.worldgen.palette : canopyOver, highestBy, lowestBy;
import common.worldgen.plane : Plane, PlaneMeasure, logCosh;
import common.worldgen.structure : ClaimKey, ColumnSpot, GROUND_RING, SiteFrame, columnPoint, edgeCells, edgeLength, ensureGroundRing, ensureSiteHash, ensureSiteOrigin, forwarded, groundSite, moveToLevel, nodeToNode, parentOnCorner, pathBetween, rootedCorner, sideAxis, sitePlacement, turnSite;
import common.worldgen.zones : zonedOr;
import geometry.honeycomb : BEYOND_TOLERANCE, CORNER_COUNT, CUBE_GRID_RADIUS, CUBE_RADIUS, Corner, FACE_COUNT, FACE_DISTANCE, Face, NODE_RADIUS, across, cornerToNode, cubeScale, faceNormals, faces, mirror, nodeToCorner;
import geometry.lorentz : Motion, Normal, Point, Vec4;
import plugins.api.api : Heights, HorosphereForm, KindTag, Material, SitePart, Span, Turn;

enum HorosphereId ROOT = HorosphereId.init;
enum uint MOST_GROUNDS = 4;
enum uint MOST_NEAR_RINGS = GROUND_RING * GROUND_RING;
enum float RISE_REACH = 7.0f;
enum float REACH_AHEAD = 1.5f;
enum float GROUND_REACH = 4.5f;
enum float GRAVITY_REACH = GROUND_REACH - NODE_RADIUS;
enum float GRAVITY_FADE = 0.7f;
enum float LEAST_PULL = 1e-4f;
enum double SHELL_GRAVITY_CENTRE = 1e-6;
enum float OPPOSED_FROM = 0.88f;
enum float OPPOSED_FULLY = 0.95f;
enum float OPPOSED_WEIGHT = 0.1f;
enum uint GROUND_EDGES = 4;
enum ubyte LOWEST_RISE_EDGES = 2;
enum ubyte RISE_EDGE_CHOICES = 3;
enum float CLEARANCE_EDGES = 2.0f;
enum float GRAVITY_FALLOFF = 0.15f;
enum ulong BEARS_SALT = 0x4245_4152_5352_4953;
enum float CHUNK_COORD_SLACK = 1e-3f;
enum float RELIEF_SPREAD = 0.8f;
enum float RISEN_SIDE_MARGIN = 2.0f * NODE_RADIUS + RELIEF_SPREAD;
enum float LINE_TOLERANCE = 0.05f;
enum double APART_TOLERANCE = 1e-3;
enum float GROUND_LIFT_FACTOR = 0.1f;
enum float DESCENT_ALTITUDE = 2.0f;
enum float DESCENT_TOLERANCE = 1e-3f;
enum double DESCENT_TIE_SLACK = 1 + 1e-3;
enum double DESCENT_TIE_FLOOR = 1e-3;
enum float COLUMN_REACH_EDGES = 1.5f;
enum int COLUMN_GROUND_EDGES = 3;
enum float COLUMN_GRAVITY_REACH = 0.8f;
enum float COLUMN_GRAVITY_FULL = 0.55f;
enum float COLUMN_GRAVITY_RISE = 0.3f;
enum float HANGING_HOLD = 0.35f;
enum float HANGING_FADE = 0.1f;
enum float FLAT_CORE = 0.6f;
enum float FLAT_EDGE = 1.5f;
enum float LEAST_FLAT_CORE = 0.45f;
enum float MOST_FLAT_CORE = 0.75f;
enum float LEAST_FLAT_EDGE = 1.15f;
enum float MOST_FLAT_EDGE = 1.45f;
enum float LEAST_FLAT_BAND = 0.55f;
enum float SMOOTH_SHARE = 0.4f;
enum float MOST_SMOOTH_CORE = 0.55f;
enum float LEAST_LIFT = 0.8f;
enum float MOST_LIFT = 3.0f;
enum float MOST_CURVE = 0.5f;
enum float LEAST_SOFTNESS = 0.15f;
enum float MOST_SOFTNESS = 0.35f;
enum float MOST_LOBE = 0.3f;
enum float THREE_LOBED_SHARE = 0.5f;
enum float FULL_TURN_RADIANS = 6.2831853f;
enum float LEAST_RELIEF = 0.05f;
enum ulong FOOTPRINT_SALT = 0x464F_4F54_0001;
enum ulong REDRAW_SALT = 0x5245_4452_4157;
enum uint MOST_FLAT_LINES = 4;
enum float THIN_SHIELD = -0.1f;
enum float THICK_SHIELD = 0.1f;
enum float CLEAR_SLACK = 2 * CUBE_GRID_RADIUS - NODE_RADIUS;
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
enum uint MOST_FORESEEING = 64;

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
            return !(altitude > above + NODE_RADIUS + REACH_AHEAD) && !(altitude < -(below + NODE_RADIUS + REACH_AHEAD));
        }
    }
}

struct HorosphereKind {
    double odds;
    HorosphereForm form;
    uint tag;
    Look look;
    uint under;
    Crust crust;
    Maybe!float abyss;
    TileReach reach;
    ubyte hang;
    float weight = 1;
    MaybeIndex!ubyte dress;
    Heights heights;
    float bears = 1;
    ubyte leastRise = LOWEST_RISE_EDGES;
    MaybeIndex!ubyte dropsKind;
    ubyte dropsEdges;
}

enum Thickness : ubyte {
    thick,
    thin,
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
    MaybeIndex!ubyte kind;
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
    Face label;
    ubyte kind;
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

bool contains(ref const Array!HorosphereRef found, HorosphereId horosphere) {
    uint index = 0;
    while (index < found.length && found.ptr[index].horosphere != horosphere) {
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

enum Blend : ubyte {
    round,
    smooth,
}

enum Lobes : ubyte {
    two,
    three,
}

float smoothLeast(float first, float second, float softness) {
    if (!(softness > 0)) {
        return lowerOf(first, second);
    } else {
        float overlap = higherOf(softness - fabsf(first - second), 0.0f) / softness;
        return lowerOf(first, second) - overlap * overlap * softness * 0.25f;
    }
}

struct Footprint {
    float core = FLAT_CORE;
    float edge = FLAT_EDGE;
    float lift = 0;
    float curve = 0;
    float softness = 0;
    float lobe = 0;
    float turnAlong = 1;
    float turnAcross = 0;
    Lobes lobes;
    Blend blend;

    static Footprint of(ulong hash) {
        SplitMix draw = SplitMix(hash ^ FOOTPRINT_SALT);
        Footprint made;
        made.core = lerp(LEAST_FLAT_CORE, MOST_FLAT_CORE, draw.roll());
        made.lobe = MOST_LOBE * draw.roll();
        float turn = FULL_TURN_RADIANS * draw.roll();
        made.turnAlong = cosf(turn);
        made.turnAcross = sinf(turn);
        if (draw.roll() < THREE_LOBED_SHARE) {
            made.lobes = Lobes.three;
        }
        if (draw.roll() < SMOOTH_SHARE) {
            made.blend = Blend.smooth;
            made.core = lerp(LEAST_FLAT_CORE, MOST_SMOOTH_CORE, draw.roll());
            made.lift = lerp(LEAST_LIFT, MOST_LIFT, draw.roll());
            made.curve = MOST_CURVE * draw.roll();
            made.softness = lerp(LEAST_SOFTNESS, MOST_SOFTNESS, draw.roll());
        } else {
            made.edge = lerp(LEAST_FLAT_EDGE, MOST_FLAT_EDGE, draw.roll());
        }
        return made;
    }

    float waveToward(LineOffset at) const {
        float length = sqrtf(at.along * at.along + at.across * at.across);
        if (!(length > 0)) {
            return 0;
        } else {
            float turned = (at.along * turnAlong + at.across * turnAcross) / length;
            final switch (lobes) {
                case Lobes.two:
                    return 2 * turned * turned - 1;
                case Lobes.three:
                    return (4 * turned * turned - 3) * turned;
            }
        }
    }

    float coreToward(LineOffset at) const {
        return clamped(core * (1 + lobe * waveToward(at)), LEAST_FLAT_CORE, edge - LEAST_FLAT_BAND);
    }

    float shareAt(LineOffset at, float relief) const {
        float distance = at.distance();
        if (!(distance < edge)) {
            return 1;
        } else {
            float from = coreToward(at);
            final switch (blend) {
                case Blend.round:
                    return smoothRamp(distance, from, edge);
                case Blend.smooth:
                    float past = clamped((distance - from) / (edge - from), 0.0f, 1.0f);
                    float rising = past * lerp(1.0f, past, curve);
                    float room = rising * higherOf(lift / higherOf(fabsf(relief), LEAST_RELIEF), 1 / (1 - softness));
                    return smoothLeast(1.0f, room, softness * room);
            }
        }
    }
}

float lerp(float from, float to, float share) {
    return from + (to - from) * share;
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

Material undersideMaterial(Crust crust, Climate climate) {
    return groundAt(climate.relief + undersideOf(crust, climate), 0, climate);
}

struct UndersideSpread {
    double depth = 0;
    double depthSquare = 0;
    double[MOST_MATERIALS] shares = 0;
}

UndersideSpread undersideSpread(ClimateSpread spread, Crust crust, ulong seed) {
    UndersideSpread made;
    SplitMix draws = SplitMix(seed ^ UNDERSIDE_SALT);
    foreach (draw; 0 .. SURFACE_DRAWS) {
        Climate drawn = drawnClimate(spread, draws);
        double depth = undersideOf(crust, drawn);
        made.depth += depth / SURFACE_DRAWS;
        made.depthSquare += depth * depth / SURFACE_DRAWS;
        made.shares[undersideMaterial(crust, drawn).id] += 1.0 / SURFACE_DRAWS;
    }
    return made;
}

bool isHollowAt(Crust crust, Climate climate, float altitude) {
    return !(altitude > -undersideOf(crust, climate)) && altitude > -bottomOf(crust, climate);
}

struct FootLine {
    EdgeLine column;
    Plane top;
    float riseSinh = 0;
    float riseCosh = 1;
}

struct FlatLines {
    FootLine[MOST_FLAT_LINES] lines;
    Footprint[MOST_FLAT_LINES] footprints;
    uint count;
}

LineOffset alongGround(float along, float across, float topSinh, float riseSinh, float riseCosh) {
    float underSinh = riseSinh * sqrtf(1 + along * along + across * across + topSinh * topSinh) - riseCosh * topSinh;
    float shrink = 1 / sqrtf(1 + lowerOf(underSinh * underSinh, topSinh * topSinh));
    return LineOffset(along * shrink, across * shrink);
}

struct MeasuredLine {
    PlaneMeasure first;
    PlaneMeasure second;
    PlaneMeasure top;
    float riseSinh = 0;
    float riseCosh = 1;

    static MeasuredLine of(ref const FootLine line) {
        return MeasuredLine(line.column.first.measure(), line.column.second.measure(), line.top.measure(), line.riseSinh, line.riseCosh);
    }

    LineOffset fromLine(Point!float point) const {
        return LineOffset(cast(float) first.sinhDistanceTo(point), cast(float) second.sinhDistanceTo(point));
    }

    LineOffset onGround(LineOffset about, Point!float point) const {
        return alongGround(about.along, about.across, cast(float) top.sinhDistanceTo(point), riseSinh, riseCosh);
    }

    LineOffset offsetFor(Blend blend, Point!float point) const {
        final switch (blend) {
            case Blend.round:
                return fromLine(point);
            case Blend.smooth:
                return onGround(fromLine(point), point);
        }
    }
}

bool hasFootprint(ref const Horospheres horospheres, HorosphereId id) {
    return !horospheres.isUpright(id) && !horospheres.isHanging(id);
}

FootLine footLineOf(ref const Horospheres horospheres, ref const HorosphereRef near, float edge) {
    float rise = horospheres.horosphere(near.horosphere).edges * edge;
    return FootLine(near.column, near.plane, sinhf(rise), coshf(rise));
}

FlatLines flatLinesNear(ref const Horospheres horospheres, const(HorosphereRef)[] near, Point!float center, float edge) {
    FlatLines found;
    foreach (ref line; near) {
        if (found.count < MOST_FLAT_LINES && horospheres.hasFootprint(line.horosphere)) {
            FootLine foot = horospheres.footLineOf(line, edge);
            MeasuredLine measured = MeasuredLine.of(foot);
            if (measured.onGround(measured.fromLine(center), center).distance() <= FLAT_EDGE + CUBE_RADIUS) {
                Footprint shape = horospheres.footprintOf(line.horosphere);
                if (measured.offsetFor(shape.blend, center).distance() <= FLAT_EDGE + CUBE_RADIUS) {
                    found.lines[found.count] = foot;
                    found.footprints[found.count] = shape;
                    found.count += 1;
                }
            }
        }
    }
    return found;
}

float reliefShareAmong(ref const Horospheres horospheres, const(HorosphereRef)[] near, Point!float point, float relief, float edge) {
    float share = 1;
    foreach (ref line; near) {
        if (horospheres.hasFootprint(line.horosphere)) {
            FootLine foot = horospheres.footLineOf(line, edge);
            MeasuredLine measured = MeasuredLine.of(foot);
            if (measured.onGround(measured.fromLine(point), point).distance() < FLAT_EDGE) {
                Footprint shape = horospheres.footprintOf(line.horosphere);
                share = lowerOf(share, shape.shareAt(measured.offsetFor(shape.blend, point), relief));
            }
        }
    }
    return share;
}

struct Ground {
    Plane surface;
    Fill fill;
    HorosphereId horosphere;
    Crust crust;
    MaybeIndex!ubyte dress;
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

enum Hold : ubyte {
    pulled,
    declared,
    shifted,
}

struct Gravity {
    Vec3!float up;
    float strength;
    Hold hold;
    Spin spin;
}

struct ChunkPoint {
    Vec3!float coords;
    Corner corner;
}

struct GroundKey {
    NodeId ground;
    HorosphereId horosphere;

    size_t toHash() const {
        return ground.toHash() ^ horosphere.bits;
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
    Fill rootFill;
    MaybeIndex!ubyte rootKind;
    Crust rootCrust;
    Maybe!float rootAbyss;
    TileReach rootReach;
    GravityPull pull;
    ubyte tallestRise = LOWEST_RISE_EDGES + RISE_EDGE_CHOICES - 1;

    float gravitySign() const {
        if (pull == GravityPull.up) {
            return -1;
        } else {
            return 1;
        }
    }

    void ensureSlots(uint count) {
        nodes.ensure(count);
        rises.ensure(count);
    }

    bool hasRise(uint slot, Corner corner) const {
        return (rises.at(slot).known & (1u << corner)) != 0;
    }

    Rise riseAt(uint slot, Corner corner) const {
        return rises.at(slot).rises[corner];
    }

    void storeRise(uint slot, Corner corner, Rise rise) {
        NodeRises* node = rises.at(slot);
        node.rises[corner] = rise;
        node.known |= 1u << corner;
    }

    ref const(Horosphere) horosphere(HorosphereId id) const {
        if (id.isProvisional) {
            return *foreseen[id.provisionalWorker].at(id.provisionalIndex);
        } else {
            return horospheres.ptr[id.index];
        }
    }

    Footprint footprintOf(HorosphereId id) const {
        if (id == ROOT) {
            return Footprint.init;
        } else {
            return Footprint.of(horosphere(id).key.toHash());
        }
    }

    Face labelOf(HorosphereId id) const {
        if (id == ROOT) {
            return Face.first;
        } else {
            return horosphere(id).label;
        }
    }

    MaybeIndex!ubyte kindOf(HorosphereId id) const {
        if (id == ROOT) {
            return rootKind;
        } else {
            return MaybeIndex!ubyte.of(horosphere(id).kind);
        }
    }

    KindTag tagOf(HorosphereId id) const {
        MaybeIndex!ubyte kind = kindOf(id);
        if (kind.exists) {
            return KindTag.of(kinds.ptr[kind.value].tag);
        } else {
            return KindTag.init;
        }
    }

    bool isUpright(HorosphereId id) const {
        return id != ROOT && isUprightKind(horosphere(id).kind);
    }

    bool isUprightKind(ubyte kind) const {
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
        while (index < kinds.length && !(kinds.ptr[index].form == HorosphereForm.sunken && ground == KindTag.of(kinds.ptr[index].under))) {
            index += 1;
        }
        return index < kinds.length;
    }

    bool canRiseFrom(HorosphereId id, ubyte kind) const {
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
                    return tagOf(id) == KindTag.of(kinds.ptr[kind].under);
                case HorosphereForm.hanging:
                    return id == ROOT && tagOf(id) == KindTag.of(kinds.ptr[kind].under);
                case HorosphereForm.dropped:
                    return false;
            }
        }
    }

    bool isBurying(HorosphereId id, Plane plane, float lowestSurface) const {
        return !isUpright(id) && !hasSunkenUnder(id) && isBuriedUnder(plane, fillOf(id), lowestSurface);
    }

    Fill fillOf(HorosphereId id) const {
        MaybeIndex!ubyte kind = kindOf(id);
        if (!kind.exists) {
            return rootFill;
        } else {
            return fillOfKind(cast(ubyte) kind.value);
        }
    }

    Fill fillOfKind(ubyte kind) const {
        if (kinds.ptr[kind].form == HorosphereForm.terrain || kinds.ptr[kind].form == HorosphereForm.dropped) {
            return Fill.terrain;
        } else if (kinds.ptr[kind].form == HorosphereForm.solid) {
            return Fill.flat;
        } else {
            return Fill.none;
        }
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
        MaybeIndex!ubyte kind = kindOf(id);
        if (kind.exists) {
            return kinds.ptr[kind.value].weight;
        } else {
            return 1;
        }
    }

    MaybeIndex!ubyte dressOf(HorosphereId id) const {
        MaybeIndex!ubyte kind = kindOf(id);
        if (kind.exists) {
            return kinds.ptr[kind.value].dress;
        } else {
            return MaybeIndex!ubyte.init;
        }
    }

    TileReach reachOf(HorosphereId id) const {
        MaybeIndex!ubyte kind = kindOf(id);
        if (kind.exists) {
            return kinds.ptr[kind.value].reach;
        } else {
            return rootReach;
        }
    }

    bool isWhollyBelowBottom(ref const HorosphereRef near) const {
        Maybe!float bottom = crustOf(near.horosphere).bottom;
        return !isUpright(near.horosphere) && bottom.exists && near.plane.height < -(bottom.value + BOTTOM_SWING * swellBound() + NODE_RADIUS);
    }

    HorosphereForm formOf(HorosphereId id) const {
        MaybeIndex!ubyte kind = kindOf(id);
        if (kind.exists) {
            return kinds.ptr[kind.value].form;
        } else if (rootFill == Fill.terrain) {
            return HorosphereForm.terrain;
        } else if (rootFill == Fill.flat) {
            return HorosphereForm.solid;
        } else {
            return HorosphereForm.bare;
        }
    }

    bool hasHorospheresAt(uint slot) const {
        return nodes.at(slot).state == Readiness.ready;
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
        *nodes.at(slot) = NodeHorospheres(run, Readiness.ready);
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
        MaybeIndex!ubyte kind = kindOf(id);
        if (kind.exists) {
            return kinds.ptr[kind.value].bears;
        } else {
            return 1;
        }
    }

    ubyte leastRiseOver(HorosphereId id) const {
        MaybeIndex!ubyte kind = kindOf(id);
        if (kind.exists) {
            return kinds.ptr[kind.value].leastRise;
        } else {
            return LOWEST_RISE_EDGES;
        }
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
            return Rise(MaybeIndex!ubyte.of(cast(ubyte) index), kinds.ptr[index].hang);
        } else {
            return Rise(MaybeIndex!ubyte.of(cast(ubyte) index), cast(ubyte)(LOWEST_RISE_EDGES + hash % RISE_EDGE_CHOICES));
        }
    }

    bool isRedrawn(HorosphereId parent, ubyte kind, float peak, float rise) const {
        return !isUprightKind(kind) && kinds.ptr[kind].form != HorosphereForm.hanging && canRiseFrom(parent, kind) && kinds.ptr[kind].heights.admits(peak, rise);
    }

    Rise redrawn(HorosphereId parent, ulong hash, ubyte edges, float peak, float rise) const {
        double total = 0;
        foreach (index, ref kind; kinds.slice()) {
            if (isRedrawn(parent, cast(ubyte) index, peak, rise)) {
                total += kind.odds;
            }
        }
        double roll = SplitMix(hash ^ REDRAW_SALT).unit() * total;
        double below = 0;
        uint index = 0;
        while (index < kinds.length && !(isRedrawn(parent, cast(ubyte) index, peak, rise) && roll < below + kinds.ptr[index].odds)) {
            if (isRedrawn(parent, cast(ubyte) index, peak, rise)) {
                below += kinds.ptr[index].odds;
            }
            index += 1;
        }
        if (index == kinds.length) {
            return Rise.init;
        } else {
            return Rise(MaybeIndex!ubyte.of(cast(ubyte) index), edges);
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

Maybe!HorosphereId makeWanted(ref Graph target, ref const GraphView view, WantedHorosphere want, HorosphereId parent) {
    uint face = want.start;
    foreach (side; view.wantedPaths.ptr[want.pathStart .. want.pathStart + want.pathLength]) {
        face = target.ensureNeighborSlot(face, side);
    }
    return target.view.ensureHorosphereOver(face, want.corner, parent);
}

HorosphereId madeReal(ref Graph target, ref GraphView view, HorosphereId id) {
    if (!id.isProvisional) {
        return id;
    } else {
        uint index = id.provisionalIndex;
        if (view.realOf.ptr[index] == ROOT) {
            WantedHorosphere want = view.wanted.ptr[index];
            HorosphereId parent = madeReal(target, view, want.parent);
            view.realOf.ptr[index] = makeWanted(target, view, want, parent).value;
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
    return view.horospheres.isDropped(near.horosphere) && near.plane.height > GROUND_REACH;
}

Maybe!HorosphereRef carriedDown(ref const GraphView view, HorosphereRef moved, uint slot) {
    const(Horosphere)* found = &view.horospheres.horosphere(moved.horosphere);
    Array!Face path = view.pathBetween(found.footNode, slot);
    moved.plane = found.plane.carriedAlong(path.slice());
    path.release();
    float depth = (found.edges + 1) * view.edgeOf();
    if (moved.plane.height <= GROUND_REACH || (isEdgeOfNode(moved.column) && moved.plane.height <= depth)) {
        return Maybe!HorosphereRef.of(moved);
    } else {
        return Maybe!HorosphereRef.init;
    }
}

bool isWithinPlaneReach(ref const GraphView view, ref const HorosphereRef near, float planeReach) {
    if (view.horospheres.isUpright(near.horosphere)) {
        return columnDistanceOf(near, Point!float.origin()) <= view.columnReach() + NODE_RADIUS;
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
            if (!found.contains(near.horosphere)) {
                HorosphereRef moved = near.across(link.side);
                if (view.isFarAbove(near)) {
                    Maybe!HorosphereRef carried = view.carriedDown(moved, slot);
                    if (carried.exists) {
                        found.append(carried.value);
                    }
                } else if (view.isWithinPlaneReach(moved, GROUND_REACH)) {
                    found.append(moved);
                }
            }
        }
    }
    view.ensureSproutedAt(slot);
    const(DroppedGround)* dropped = view.horospheres.droppedAt.find(view.idAt(slot));
    if (dropped !is null && !found.contains(dropped.horosphere)) {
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
    Vec4!double normal = carried.scaledNormal.as!double();
    normal = normal * (1.0 / sqrt(normal.minkowski(normal)));
    double along = center.minkowski(normal);
    Vec4!double foot = (center - normal * along) * (1.0 / sqrt(1.0 + along * along));
    float lift = GROUND_LIFT_FACTOR * FACE_DISTANCE;
    Vec4!double above = foot * cosh(lift) + normal * sinh(lift);
    Motion!float toAbove = Motion!float.shiftTo(Point!float(above.as!float()));
    return view.slotOf(view.ensureNormalized(Position(view.idAt(current), toAbove)).node).value;
}

bool isAboveAllRising(ref const GraphView view, Plane parent) {
    return parent.height > RISE_REACH + NODE_RADIUS + view.horospheres.tallestRise * view.edgeOf() + RING_SPREAD;
}

void addRisingOver(ref GraphView view, uint slot, HorosphereId horosphere, Plane parent, ref Array!HorosphereRef found) {
    foreach (risen; view.ensureRising(view.ensureGroundNode(slot, horosphere), horosphere)) {
        if (!found.contains(risen) && !view.isAboveHangingReach(risen, parent)) {
            Maybe!HorosphereRef near = view.refWithinReach(risen, slot);
            if (near.exists) {
                found.append(near.value);
            }
        }
    }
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

Maybe!HorosphereRef refWithinReach(ref const GraphView view, HorosphereId horosphere, uint slot) {
    ParentList parents = view.parents(slot);
    foreach (link; parents.links[0 .. parents.count]) {
        foreach (near; view.horospheresAt(link.slot)) {
            if (near.horosphere == horosphere) {
                return view.withinRiseReach(near.across(link.side));
            }
        }
    }
    const(Horosphere)* found = &view.horospheres.horosphere(horosphere);
    Array!Face path = view.pathBetween(found.footNode, slot);
    Vec4!double center = centerAlong(path.slice());
    Maybe!HorosphereRef reached;
    if (view.horospheres.isUpright(horosphere)) {
        if (!isLineBeyond(found.column, center, view.columnReach() + NODE_RADIUS + REACH_MARGIN)) {
            EdgeLine column = found.column.carriedAlong(path.slice());
            if (lineDistanceOf(column, Point!float.origin()) <= view.columnReach() + NODE_RADIUS) {
                reached = Maybe!HorosphereRef.of(HorosphereRef(found.plane.carriedAlong(path.slice()), column, horosphere));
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

bool isLineBeyond(ref const EdgeLine line, Vec4!double point, float reach) {
    double first = sinhFrom(line.first, point);
    double second = sinhFrom(line.second, point);
    double limit = sinh(reach);
    return first * first + second * second > limit * limit;
}

const(HorosphereId)[] ensureRising(ref GraphView view, uint ground, HorosphereId horosphere) {
    GroundKey key = GroundKey(view.idAt(ground), horosphere);
    Maybe!(const(HorosphereId)[]) known = view.knownRising(key);
    if (known.exists) {
        return known.value;
    } else {
        Face label = view.horospheres.labelOf(horosphere);
        uint[GROUND_RING] ring = view.ensureGroundRing(ground, label);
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
        Array!HorosphereId found;
        foreach (face; wide[0 .. wideCount]) {
            foreach (index; 0 .. CORNER_COUNT) {
                Corner corner = cast(Corner) index;
                if (sideAxis(corner, label) < 3) {
                    Rise rise = view.ensureRise(face, corner, horosphere);
                    if (rise.kind.exists && (ring[].isListed(face) || view.horospheres.isUprightKind(rise.kind.value))) {
                        Maybe!HorosphereId made = view.ensureHorosphereOver(face, corner, horosphere);
                        if (made.exists && !found.slice().isListed(made.value)) {
                            found.append(made.value);
                        }
                    }
                }
            }
        }
        const(HorosphereId)[] stored = view.storeRising(key, found.slice());
        found.release();
        return stored;
    }
}

Rise ensureRise(ref GraphView view, uint face, Corner corner, HorosphereId horosphere) {
    ClaimKey rooted = view.rootedCorner(face, corner).key;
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
    Rise rise = view.ensureRise(face, corner, horosphere);
    if (rise.kind.exists) {
        return view.ensureHorosphere(view.rootedCorner(face, corner).key, face, corner, horosphere, rise);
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

bool probeOutranked(ref GraphView view, SiteFrame neighbor, ulong mine) {
    ulong theirs = view.ensureSiteHash(neighbor, SitePart.vertex);
    CornerKey key = view.cornerKeyOf(view.ensureSiteOrigin(neighbor).key);
    return view.horospheres.forced.find(key) !is null || (view.horospheres.rolled(theirs).kind.exists && theirs > mine);
}

Rise ensureChosenRise(ref GraphView view, uint face, Corner corner, HorosphereId horosphere, CornerKey key) {
    const(Rise)* forcedRise = view.horospheres.forced.find(key);
    if (forcedRise !is null) {
        return *forcedRise;
    } else {
        SiteFrame site = groundSite(face, corner, view.horospheres.labelOf(horosphere));
        ulong mine = view.ensureSiteHash(site, SitePart.vertex);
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
    return view.ensureVertexClimate(key.slot, cast(Corner) key.feature).shaped(view.horospheres.dressOf(horosphere)).relief;
}

float ensurePeakAround(ref GraphView view, SiteFrame vertex) {
    ClaimKey key = view.ensureSiteOrigin(vertex).key;
    Face[3] sides = (cast(Corner) key.feature).faces;
    float peak = -float.infinity;
    foreach (crossed; 0 .. 8) {
        uint node = key.slot;
        foreach (axis; 0 .. 3) {
            if ((crossed & (1u << axis)) != 0) {
                node = view.ensureNeighborSlot(node, sides[axis]);
            }
        }
        peak = higherOf(peak, view.ensureState(node).climate.uncalmedRelief());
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
    Vec4!double normal = plane.scaledNormal().as!double();
    normal = normal * (1.0 / sqrt(normal.minkowski(normal)));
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
    HorosphereId ancestor = horosphere;
    while (ancestor != ROOT) {
        ancestor = view.horospheres.horosphere(ancestor).parent;
        Plane plane = view.ensurePlaneIn(ancestor, face);
        if (!isRayApart(line.base, line.along, plane, separation)) {
            return false;
        }
    }
    return true;
}

Plane ensurePlaneIn(ref GraphView view, HorosphereId horosphere, uint slot) {
    if (horosphere == ROOT) {
        return view.ensureState(slot).surface;
    } else {
        const(Horosphere)* found = &view.horospheres.horosphere(horosphere);
        Array!Face path = view.pathBetween(found.footNode, slot);
        Plane carried = found.plane.carriedAlong(path.slice());
        path.release();
        return carried;
    }
}

bool isApart(Plane first, Plane second, float separation) {
    double product = first.scaledNormal().minkowski(second.scaledNormal());
    return product < 0 && log(-product) + logCosh(first.height) + logCosh(second.height) >= log(cosh(separation)) - APART_TOLERANCE;
}

bool probeClearOfAncestors(ref GraphView view, uint face, Corner corner, HorosphereId horosphere, ubyte edges) {
    Plane candidate = risenPlaneOver(corner, view.horospheres.labelOf(horosphere), edges, view.edgeOf());
    float separation = CLEARANCE_EDGES * view.edgeOf();
    HorosphereId ancestor = horosphere;
    while (ancestor != ROOT) {
        ancestor = view.horospheres.horosphere(ancestor).parent;
        Plane plane = view.ensurePlaneIn(ancestor, face);
        if (!isApart(candidate, plane, separation)) {
            return false;
        }
    }
    return true;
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

bool dropGround(ref Graph graph, uint at, Corner corner, SiteFrame down, ubyte kind, ubyte edges) {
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
        graph.dropGround(made.footNode, made.foot.corner, graph.view.turnSite(made.foot, Turn.pitchDown), cast(ubyte) kind.dropsKind.value, kind.dropsEdges);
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
    foreach (neighbor; graph.view.ensureNeighbors(ground)) {
        CornerKey beside = graph.view.cornerKeyOf(graph.view.ensureSiteOrigin(neighbor).key);
        if (graph.horospheres.forced.find(beside) !is null) {
            return false;
        }
    }
    ClaimKey key = graph.view.ensureSiteOrigin(ground).key;
    graph.horospheres.forced.insert(graph.view.cornerKeyOf(key), rise);
    graph.horospheres.tallestRise = higherOf(graph.horospheres.tallestRise, rise.edges);
    graph.reference(key.slot);
    graph.forgetDiscoveries();
    return true;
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
        if (!horospheres.isUpright(found.horosphere) && found.plane.height <= GROUND_REACH) {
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

bool isGravityKnown(ref const Graph graph, uint slot) {
    return graph.nodeAt(slot).hasState && graph.horospheres.hasHorospheresAt(slot);
}

void ensureGravityKnown(ref Graph graph, Position position) {
    uint slot = graph.slotOf(position.node).value;
    graph.ensureState(slot);
    graph.view.ensureHorospheresAt(slot);
    if (graph.structures.blueprint.zones.length > 0) {
        graph.ensureStructureAt(slot);
    }
}

Gravity ensureGravityAt(ref Graph graph, Position position) {
    graph.ensureGravityKnown(position);
    return graph.gravityAt(position);
}

const(Look)* lookOfGround(ref const Graph graph, HorosphereId horosphere) {
    MaybeIndex!ubyte kind = graph.horospheres.kindOf(horosphere);
    if (kind.exists && graph.horospheres.kinds.ptr[kind.value].look.name !is null) {
        return &graph.horospheres.kinds.ptr[kind.value].look;
    } else {
        return &graph.structures.blueprint.look;
    }
}

struct NearGround {
    HorosphereId horosphere;
    float altitude;
}

NearGround nearestGround(ref const Graph graph, uint slot, Point!float point) {
    NearGround nearest = NearGround(ROOT, graph.stateAt(slot).surface.distanceTo(point));
    foreach (near; graph.horospheres.horospheresAt(slot)) {
        float altitude = near.plane.distanceTo(point);
        if (!graph.horospheres.isUpright(near.horosphere) && fabsf(altitude) < fabsf(nearest.altitude)) {
            nearest = NearGround(near.horosphere, altitude);
        }
    }
    return nearest;
}

const(Under)* underAt(ref const Graph graph, Position position) {
    uint slot = graph.slotOf(position.node).value;
    const(Under)[] unders = graph.structures.blueprint.unders.slice();
    if (unders.length == 0 || !graph.isGravityKnown(slot)) {
        return null;
    } else {
        Point!float point = position.local * Point!float.origin();
        NearGround nearest = graph.nearestGround(slot, point);
        KindTag tag = graph.horospheres.tagOf(nearest.horosphere);
        Fill fill = graph.horospheres.fillOf(nearest.horosphere);
        Climate here = graph.loadedClimateHere(slot, point).over(graph.horospheres.dressOf(nearest.horosphere));
        float depth = -heightAbove(here.relief, nearest.altitude, fill);
        float underside = -heightAbove(here.relief, -undersideOf(graph.horospheres.crustOf(nearest.horosphere), here), fill);
        size_t deepest = unders.length;
        float deepestStart = 0;
        foreach (index, ref under; unders) {
            float start = startOf(under, underside);
            if (under.isOver(nearest.horosphere, tag) && depth > start && (deepest == unders.length || start > deepestStart)) {
                deepest = index;
                deepestStart = start;
            }
        }
        if (deepest < unders.length) {
            return &unders[deepest];
        } else {
            return null;
        }
    }
}

bool isBelowUnderside(ref const Graph graph, Position position) {
    uint slot = graph.slotOf(position.node).value;
    Point!float point = position.local * Point!float.origin();
    NearGround nearest = graph.nearestGround(slot, point);
    return !(nearest.altitude > -undersideOf(graph.horospheres.crustOf(nearest.horosphere), graph.loadedClimateHere(slot, point).over(graph.horospheres.dressOf(nearest.horosphere))));
}

bool probeBelowBottom(ref GraphView view, uint slot) {
    HorosphereRef root = HorosphereRef(view.ensureState(slot).surface, EdgeLine.init, ROOT);
    if (!view.horospheres.isWhollyBelowBottom(root)) {
        return false;
    } else {
        const(HorosphereRef)[] near = view.ensureHorospheresAt(slot);
        size_t index = 0;
        while (index < near.length && view.horospheres.isWhollyBelowBottom(near[index])) {
            index += 1;
        }
        return index == near.length;
    }
}

float startOf(ref const Under under, float underside) {
    final switch (under.below) {
        case Below.ground:
            return under.depth;
        case Below.crust:
            return underside + under.depth;
    }
}

const(Look)* lookAt(ref const Graph graph, Position position) {
    uint slot = graph.slotOf(position.node).value;
    const(Under)* under = graph.underAt(position);
    if (under !is null) {
        return &under.look;
    } else if (!graph.isGravityKnown(slot)) {
        return &graph.structures.blueprint.look;
    } else {
        return graph.lookOfGround(graph.nearestGround(slot, position.local * Point!float.origin()).horosphere);
    }
}

float columnGravityShare(ref const Horospheres horospheres, ref const HorosphereRef near, Point!float point) {
    if (!horospheres.isUpright(near.horosphere)) {
        return 0;
    } else {
        float height = near.plane.distanceTo(point);
        if (horospheres.isSunken(near.horosphere)) {
            height = -height;
        }
        return smoothRamp(height, 0, COLUMN_GRAVITY_RISE) * (1 - smoothRamp(columnDistanceOf(near, point), COLUMN_GRAVITY_FULL, COLUMN_GRAVITY_REACH));
    }
}

Vec3!float columnUp(ref const HorosphereRef near, Motion!float local) {
    Vec3!float across = near.column.first.upAt(local).cross(near.column.second.upAt(local));
    Vec3!float up = across.scaled(1.0f / across.magnitude);
    if (up.dot(near.plane.upAt(local)) < 0) {
        return up.negated;
    } else {
        return up;
    }
}

Gravity gravityAt(ref const Graph graph, Position position) {
    uint slot = graph.slotOf(position.node).value;
    assert(graph.isGravityKnown(slot));
    Point!float point = position.local * Point!float.origin();
    Maybe!Gravity outward = graph.shellGravity(slot, position);
    if (outward.exists) {
        return graph.zonedOr(outward.value, position, point);
    } else {
        return graph.zonedOr(graph.groundGravity(slot, position, point), position, point);
    }
}

Maybe!Gravity shellGravity(ref const Graph graph, uint slot, Position position) {
    if (!graph.structures.blueprint.shell.exists) {
        return Maybe!Gravity.init;
    } else {
        Vec4!double anchor = graph.ownView.anchorMotionOf(slot).inverse() * Vec4!double.origin();
        Vec4!double seen = position.local.as!double().inverse() * anchor;
        double length = sqrt(seen.c[0] * seen.c[0] + seen.c[1] * seen.c[1] + seen.c[2] * seen.c[2]);
        if (!(length > SHELL_GRAVITY_CENTRE)) {
            return Maybe!Gravity.init;
        } else {
            return Maybe!Gravity.of(Gravity(Vec3!float(cast(float)(seen.c[0] / length), cast(float)(seen.c[1] / length), cast(float)(seen.c[2] / length)), 1.0f));
        }
    }
}

Gravity groundGravity(ref const Graph graph, uint slot, Position position, Point!float point) {
    Grounds grounds = graph.groundsIn(slot);
    float sign = graph.horospheres.gravitySign();
    float[MOST_GROUNDS] weights = [1, 0, 0, 0];
    Gravity field = Gravity(grounds.items[0].surface.upAt(position.local).scaled(sign), 1.0f);
    if (grounds.count > 1) {
        ClimateHere here = graph.loadedClimateHere(slot, point);
        float[MOST_GROUNDS] heights = void;
        float[MOST_GROUNDS] shares = void;
        float[MOST_GROUNDS] altitudes = void;
        Vec3!float[MOST_GROUNDS] ups = void;
        foreach (index, ground; grounds.items[0 .. grounds.count]) {
            float altitude = ground.surface.distanceTo(point);
            altitudes[index] = altitude;
            heights[index] = sign * heightAbove(here.over(ground.dress).relief, altitude, ground.fill);
            shares[index] = 1 - smoothRamp(altitude, GRAVITY_REACH - GRAVITY_FADE, GRAVITY_REACH);
            if (graph.horospheres.isHanging(ground.horosphere)) {
                shares[index] = 0;
            }
            ups[index] = ground.surface.upAt(position.local).scaled(sign);
        }
        heights[0] = lowerOf(heights[0], GRAVITY_REACH);
        shares[0] = 1;
        holdUnderDropped(graph.horospheres, grounds, altitudes[0 .. grounds.count], DROPPED_HOLD_EDGES * edgeLength(graph.layout).value, heights[0 .. grounds.count]);
        weights = groundWeights(heights[0 .. grounds.count], shares[0 .. grounds.count]);
        field = weightedGravity(weights[0 .. grounds.count], ups[0 .. grounds.count]);
        float surface = 1;
        foreach (index, ground; grounds.items[0 .. grounds.count]) {
            surface += weights[index] * (graph.horospheres.weightOf(ground.horosphere) - 1);
        }
        field.strength *= surface;
    }
    return graph.bentAlongColumns(graph.heldByHanging(field, grounds, position, point), grounds, weights, position, point);
}

float holdOf(float altitude) {
    return smoothRamp(altitude, -HANGING_FADE, 0) * (1 - smoothRamp(altitude, HANGING_HOLD - HANGING_FADE, HANGING_HOLD));
}

Gravity heldByHanging(ref const Graph graph, Gravity field, ref const Grounds grounds, Position position, Point!float point) {
    float held = 0;
    Vec3!float up = field.up;
    foreach (ground; grounds.items[1 .. grounds.count]) {
        float share = holdOf(ground.surface.distanceTo(point));
        if (graph.horospheres.isHanging(ground.horosphere) && share > held) {
            held = share;
            up = ground.surface.upAt(position.local).scaled(graph.horospheres.gravitySign());
        }
    }
    if (!(held > 0)) {
        return field;
    } else {
        Vec3!float pull = field.up.scaled(field.strength * (1 - held)).plus(up.scaled(held));
        return gravityOfPull(pull, up, pull.magnitude);
    }
}

Gravity bentAlongColumns(ref const Graph graph, Gravity field, ref const Grounds grounds, ref const float[MOST_GROUNDS] weights, Position position, Point!float point) {
    Vec3!float pull = field.up.scaled(field.strength);
    Readiness bent = Readiness.pending;
    foreach (ref near; graph.horospheres.horospheresAt(graph.slotOf(position.node).value)) {
        float share = graph.horospheres.columnGravityShare(near, point);
        if (share > 0) {
            HorosphereId parent = graph.horospheres.horosphere(near.horosphere).parent;
            float kept = 1;
            foreach (index; 1 .. grounds.count) {
                if (grounds.items[index].horosphere != parent) {
                    kept -= weights[index];
                }
            }
            float mixed = share * kept;
            pull = pull.scaled(1 - mixed).plus(columnUp(near, position.local).scaled(graph.horospheres.gravitySign() * mixed));
            bent = Readiness.ready;
        }
    }
    if (bent == Readiness.pending) {
        return field;
    } else {
        return gravityOfPull(pull, field.up, pull.magnitude);
    }
}

enum float DROPPED_HOLD = 8;
enum float DROPPED_HOLD_EDGES = 0.5f;

void holdUnderDropped(ref const Horospheres horospheres, ref const Grounds grounds, const(float)[] altitudes, float over, float[] heights) {
    foreach (index, ground; grounds.items[0 .. grounds.count]) {
        if (horospheres.isDropped(ground.horosphere) && altitudes[index] < over) {
            float deepest = heights[index];
            foreach (other; heights) {
                deepest = lowerOf(deepest, other);
            }
            heights[index] = deepest - DROPPED_HOLD * GRAVITY_FALLOFF;
        }
    }
}

float[MOST_GROUNDS] groundWeights(const(float)[] heights, const(float)[] shares) {
    Maybe!float lowest;
    foreach (index, height; heights) {
        if (shares[index] > 0 && (!lowest.exists || height < lowest.value)) {
            lowest = Maybe!float.of(height);
        }
    }
    float[MOST_GROUNDS] weights = 0;
    float total = 0;
    foreach (index, height; heights) {
        if (shares[index] > 0) {
            weights[index] = shares[index] * expf(-(height - lowest.value) / GRAVITY_FALLOFF);
            total += weights[index];
        }
    }
    foreach (index; 0 .. heights.length) {
        weights[index] = weights[index] / total;
    }
    return weights;
}

Gravity weightedGravity(const(float)[] weights, const(Vec3!float)[] ups) {
    Vec3!float pull = Vec3!float(0, 0, 0);
    size_t heaviest = 0;
    foreach (index, weight; weights) {
        pull = pull.plus(ups[index].scaled(weight));
        if (weight > weights[heaviest]) {
            heaviest = index;
        }
    }
    float opposed = 0;
    foreach (index, weight; weights) {
        opposed = higherOf(opposed, smoothRamp(weight, 0, OPPOSED_WEIGHT) * smoothRamp(-ups[index].dot(ups[heaviest]), OPPOSED_FROM, OPPOSED_FULLY));
    }
    Vec3!float toward = pull.scaled(1 - opposed).plus(ups[heaviest].scaled(opposed));
    return gravityOfPull(toward, ups[heaviest], higherOf(0.0f, pull.dot(ups[heaviest])));
}

Gravity gravityOfPull(Vec3!float pull, Vec3!float idleUp, float strength) {
    float length = pull.magnitude;
    if (length < LEAST_PULL) {
        return Gravity(idleUp, 0);
    } else {
        return Gravity(pull.scaled(1 / length), strength);
    }
}

Gravity blendedGravity(const(float)[] heights, const(float)[] shares, const(Vec3!float)[] ups) {
    float[MOST_GROUNDS] weights = groundWeights(heights, shares);
    return weightedGravity(weights[0 .. heights.length], ups);
}

bool probePaintedBy(ref GraphView view, uint slot, HorosphereRef near) {
    if (view.horospheres.isUpright(near.horosphere)) {
        return true;
    } else if (!isWithinRisingReach(near.plane)) {
        return false;
    } else if (view.horospheres.isHanging(near.horosphere)) {
        return view.horospheres.reachOf(near.horosphere).canReach(near.plane) && view.probeRisenSide(slot, near);
    } else {
        bool risen = view.horospheres.reachOf(near.horosphere).canReach(near.plane) && view.probeRisenSide(slot, near);
        return risen || view.isOnFootLine(slot, near.horosphere);
    }
}

bool probeReachedBy(ref GraphView view, uint slot, HorosphereId horosphere) {
    Plane plane = view.ensurePlaneIn(horosphere, slot);
    return view.horospheres.reachOf(horosphere).canReach(plane) || (horosphere != ROOT && !view.horospheres.isHanging(horosphere) && view.isOnFootLine(slot, horosphere));
}

bool probeRisenSide(ref GraphView view, uint slot, HorosphereRef near) {
    Climate climate = view.ensureState(slot).climate.climate();
    HorosphereId parent = view.horospheres.horosphere(near.horosphere).parent;
    float own = heightAbove(climate.shaped(view.horospheres.dressOf(near.horosphere)).relief, near.plane.height, view.horospheres.fillOf(near.horosphere));
    float other = heightAbove(climate.shaped(view.horospheres.dressOf(parent)).relief, view.ensurePlaneIn(parent, slot).height, view.horospheres.fillOf(parent));
    if (view.horospheres.isHanging(near.horosphere)) {
        return own + other <= RISEN_SIDE_MARGIN;
    } else {
        return own - other <= RISEN_SIDE_MARGIN;
    }
}

bool isOnFootLine(ref const GraphView view, uint slot, HorosphereId horosphere) {
    const(Horosphere)* found = &view.horospheres.horosphere(horosphere);
    Array!Face path = view.pathBetween(found.footNode, slot);
    float coshSquared = 1;
    foreach (side; found.foot.corner.faces) {
        if (side != found.label) {
            float across = sinhf(Plane.ofFace(side).carriedAlong(path.slice()).height);
            coshSquared += across * across;
        }
    }
    path.release();
    float reach = coshf(edgeLineDistance() + LINE_TOLERANCE);
    return coshSquared <= reach * reach;
}

float edgeLineDistance() {
    Vec4!float corner = (Corner.first.cornerToNode * Point!float.origin()).v;
    Vec4!float next = (Corner.first.across[0].cornerToNode * Point!float.origin()).v;
    Vec4!float edge = next + corner * corner.minkowski(next);
    Vec4!float along = edge * (1.0f / sqrtf(edge.minkowski(edge)));
    Vec4!float center = Point!float.origin().v;
    float alongCorner = center.minkowski(corner);
    float alongEdge = center.minkowski(along);
    return acoshf(sqrtf(alongCorner * alongCorner - alongEdge * alongEdge));
}

ReliefSpan surfaceSpan(Climate climate, MaybeIndex!ubyte dress) {
    float slack = reliefSlack();
    float bound = reliefBound();
    float strataLow = climate.strata - strataSlack();
    float strataHigh = climate.strata + strataSlack();
    ReliefSpan span = ReliefSpan(lowestBy(dress, higherOf(climate.relief - slack, -bound), strataLow, strataHigh), highestBy(dress, lowerOf(climate.relief + slack, bound), strataLow, strataHigh));
    if (dress.exists) {
        span.lowest = lowerOf(span.lowest, 0.0f);
        span.highest = higherOf(span.highest, 0.0f);
    }
    return span;
}

bool isInSurfaceBand(Plane plane, Fill fill, Climate climate, MaybeIndex!ubyte dress, float cell) {
    float altitude = plane.height;
    float top = 0;
    float bottom = 0;
    if (fill == Fill.terrain) {
        ReliefSpan span = surfaceSpan(climate, dress);
        top = span.highest + canopyOver(dress) * cell;
        bottom = span.lowest;
    }
    return fill != Fill.none && altitude - NODE_RADIUS < top && altitude + NODE_RADIUS > bottom;
}

bool isInBand(Plane plane, Fill fill, Climate climate, Crust crust, MaybeIndex!ubyte dress, float cell) {
    float altitude = plane.height;
    ReliefSpan span = surfaceSpan(climate, dress);
    float lowShield = crustAt(crust, climate.shield - shieldSlack());
    float highShield = crustAt(crust, climate.shield + shieldSlack());
    float shallowest = undersideUnder(lowerOf(lowShield, highShield), climate.swell - swellSlack(), span.highest);
    float deepest = undersideUnder(higherOf(lowShield, highShield), climate.swell + swellSlack(), span.lowest);
    if (fill == Fill.none) {
        return false;
    } else if (isInSurfaceBand(plane, fill, climate, dress, cell)) {
        return true;
    } else if (altitude - NODE_RADIUS < -bottomAt(crust, climate.swell - swellSlack())) {
        return true;
    } else {
        return altitude - NODE_RADIUS < -shallowest && altitude + NODE_RADIUS > -deepest;
    }
}

float topOver(Plane plane) {
    return plane.height + NODE_RADIUS;
}

bool isBuriedUnder(Plane plane, Fill fill, float lowestSurface) {
    if (fill == Fill.none) {
        return false;
    } else if (fill == Fill.flat) {
        return topOver(plane) < 0;
    } else {
        return topOver(plane) < lowestSurface;
    }
}

bool probeDeep(ref Graph graph, uint slot) {
    NodeState state = *graph.ensureState(slot);
    Climate climate = state.climate.climate();
    float lowestSurface = lowerOf(lowestBy(graph.horospheres.dressOf(ROOT), higherOf(climate.relief - reliefSlack(), -reliefBound()), climate.strata - strataSlack(), climate.strata + strataSlack()), 0.0f);
    return graph.worldgen.groundTiltRadians() == 0 && graph.horospheres.isBurying(ROOT, state.surface, lowestSurface);
}

struct ReliefSpan {
    float lowest = 0;
    float highest = 0;
    float strataLow = 0;
    float strataHigh = 0;

    float lowestOver(MaybeIndex!ubyte dress) const {
        return lowerOf(lowestBy(dress, lowest, strataLow, strataHigh), 0.0f);
    }

    float highestOver(MaybeIndex!ubyte dress) const {
        return higherOf(highestBy(dress, highest, strataLow, strataHigh), 0.0f);
    }
}

ReliefSpan reliefAround(ref GraphView view, uint slot) {
    const(ReliefSpan)* known = view.reliefSpans.find(SlotKey(slot));
    if (known !is null) {
        return *known;
    } else {
        ReliefSpan span = measuredReliefAround(view, slot);
        view.reliefSpans.insert(SlotKey(slot), span);
        return span;
    }
}

ReliefSpan measuredReliefAround(ref GraphView view, uint slot) {
    ReliefSpan span;
    Readiness started = Readiness.pending;
    foreach (index; 0 .. CORNER_COUNT) {
        Face[3] sides = (cast(Corner) index).faces;
        foreach (crossed; 0 .. 8) {
            uint node = slot;
            foreach (axis; 0 .. 3) {
                if ((crossed & (1u << axis)) != 0) {
                    node = view.ensureNeighborSlot(node, sides[axis]);
                }
            }
            Climate climate = view.ensureState(node).climate.climate();
            span.lowest = lowerOf(span.lowest, climate.relief);
            span.highest = higherOf(span.highest, climate.relief);
            if (started == Readiness.pending) {
                span.strataLow = climate.strata;
                span.strataHigh = climate.strata;
                started = Readiness.ready;
            }
            span.strataLow = lowerOf(span.strataLow, climate.strata);
            span.strataHigh = higherOf(span.strataHigh, climate.strata);
        }
    }
    float bound = reliefBound();
    return ReliefSpan(higherOf(span.lowest, -bound), lowerOf(span.highest, bound), span.strataLow, span.strataHigh);
}

bool probeBuriedBy(ref GraphView view, uint slot, HorosphereId id, Plane plane) {
    if (!(topOver(plane) < 0) || view.horospheres.isUpright(id) || view.horospheres.hasSunkenUnder(id)) {
        return false;
    } else if (view.horospheres.fillOf(id) == Fill.terrain) {
        return topOver(plane) < view.reliefAround(slot).lowestOver(view.horospheres.dressOf(id));
    } else {
        return view.horospheres.fillOf(id) == Fill.flat;
    }
}

bool probeBuried(ref GraphView view, uint slot) {
    NodeState state = view.ensureState(slot);
    if (view.worldgen.groundTiltRadians() != 0) {
        return false;
    } else if (view.probeBuriedBy(slot, ROOT, state.surface)) {
        return true;
    } else {
        const(HorosphereRef)[] near = view.ensureHorospheresAt(slot);
        size_t index = 0;
        while (index < near.length && !view.probeBuriedBy(slot, near[index].horosphere, near[index].plane)) {
            index += 1;
        }
        return index < near.length;
    }
}

bool hasTerrain(ref const Grounds grounds) {
    uint index = 0;
    while (index < grounds.count && grounds.items[index].fill != Fill.terrain) {
        index += 1;
    }
    return index < grounds.count;
}

bool isOver(ref const Ground ground, ReliefSpan highestSurface, float cell) {
    float bottom = ground.surface.height - NODE_RADIUS - CLEAR_SLACK;
    final switch (ground.fill) {
        case Fill.none:
            return true;
        case Fill.flat:
            return bottom > 0;
        case Fill.terrain:
            return bottom > highestSurface.highestOver(ground.dress) + canopyOver(ground.dress) * cell;
    }
}

bool isOverAll(ref const Grounds grounds, ReliefSpan highestSurface, float cell) {
    uint index = 0;
    while (index < grounds.count && isOver(grounds.items[index], highestSurface, cell)) {
        index += 1;
    }
    return index == grounds.count;
}

float cellOf(ref const GraphView view) {
    return view.edgeOf() / edgeCells(view.layout.dimension);
}

bool isNearShell(ref const GraphView view, uint slot) {
    if (!view.blueprint.shell.exists) {
        return false;
    } else {
        double distance = view.anchorDistanceOf(slot);
        return view.blueprint.shell.meets(distance - NODE_RADIUS, distance + NODE_RADIUS);
    }
}

bool probeClear(ref GraphView view, uint slot) {
    Grounds grounds = view.ensureGrounds(slot);
    if (view.isNearShell(slot)) {
        return false;
    } else if (view.worldgen.groundTiltRadians() != 0 || !isOverAll(grounds, ReliefSpan.init, view.cellOf())) {
        return false;
    } else if (!hasTerrain(grounds)) {
        return true;
    } else {
        return isOverAll(grounds, view.reliefAround(slot), view.cellOf());
    }
}

bool probeMayHoldContent(ref Graph graph, uint slot) {
    if (graph.view.isNearShell(slot)) {
        return true;
    }
    NodeState state = *graph.ensureState(slot);
    Climate climate = state.climate.climate();
    const(HorosphereRef)[] nearby = graph.view.ensureHorospheresAt(slot);
    float cell = graph.view.cellOf();
    if (isInBand(state.surface, graph.horospheres.fillOf(ROOT), climate, graph.horospheres.crustOf(ROOT), graph.horospheres.dressOf(ROOT), cell)) {
        return true;
    }
    foreach (near; nearby) {
        if (graph.horospheres.isUpright(near.horosphere) || isInBand(near.plane, graph.horospheres.fillOf(near.horosphere), climate, graph.horospheres.crustOf(near.horosphere), graph.horospheres.dressOf(near.horosphere), cell)) {
            return true;
        }
    }
    return graph.ensureStructureAt(slot);
}

float ensureHorosphereHeight(ref GraphView view, HorosphereId horosphere, Position position) {
    uint slot = view.slotOf(position.node).value;
    Point!float point = position.local * Point!float.origin();
    float relief = view.ensureClimateHere(slot, point).over(view.horospheres.dressOf(horosphere)).relief;
    return heightAbove(relief, view.ensurePlaneIn(horosphere, slot).distanceTo(point), view.horospheres.fillOf(horosphere));
}

float ensurePlaneHeight(ref GraphView view, HorosphereId horosphere, Position position) {
    return view.ensurePlaneIn(horosphere, view.slotOf(position.node).value).distanceTo(position.local * Point!float.origin());
}

float ensureBottomAt(ref GraphView view, HorosphereId horosphere, Position position) {
    uint slot = view.slotOf(position.node).value;
    return bottomOf(view.horospheres.crustOf(horosphere), view.ensureClimateHere(slot, position.local * Point!float.origin()).over(view.horospheres.dressOf(horosphere)));
}
float ensureUndersideAt(ref GraphView view, HorosphereId horosphere, Position position) {
    uint slot = view.slotOf(position.node).value;
    return undersideOf(view.horospheres.crustOf(horosphere), view.ensureClimateHere(slot, position.local * Point!float.origin()).over(view.horospheres.dressOf(horosphere)));
}

Climate ensureVertexClimate(ref GraphView view, uint slot, Corner corner) {
    return CubeClimate.ensureAround(view, slot, corner).corners[0];
}

struct ClimateHere {
    Climate raw;
    float share = 1;

    Climate over(MaybeIndex!ubyte dress) const {
        return raw.shaped(dress).flattened(share);
    }
}

ClimateHere ensureClimateHere(ref GraphView view, uint slot, Point!float point) {
    ChunkPoint at = chunkPointOf(point);
    Climate here = CubeClimate.ensureAround(view, slot, at.corner).at(at.coords);
    return ClimateHere(here, view.horospheres.reliefShareAmong(view.ensureHorospheresAt(slot), point, here.relief, view.edgeOf()));
}

ClimateHere loadedClimateHere(ref const Graph graph, uint slot, Point!float point) {
    ChunkPoint at = chunkPointOf(point);
    Lacking unrecorded;
    Climate here = graph.loadedCubeClimate(slot, at.corner, unrecorded).at(at.coords);
    return ClimateHere(here, graph.horospheres.reliefShareAmong(graph.horospheres.horospheresAt(slot), point, here.relief, edgeLength(graph.layout).value));
}

CubeClimate loadedCubeClimate(ref const Graph graph, uint slot, Corner corner, ref Lacking lacking) {
    Face[3] sides = corner.faces;
    NodeClimate own = graph.stateAt(slot).climate;
    NodeClimate[8] around;
    foreach (crossed; 0 .. 8) {
        MaybeIndex!uint node = MaybeIndex!uint.of(slot);
        foreach (axis; 0 .. 3) {
            if (node.exists && (crossed & (1u << axis)) != 0) {
                MaybeIndex!uint next = graph.neighborSlot(node.value, sides[axis]);
                if (!next.exists) {
                    lacking.note(Awaited(node.value, cast(ubyte)(CORNER_COUNT + sides[axis])));
                }
                node = next;
            }
        }
        around[crossed] = own;
        if (node.exists && graph.nodeAt(node.value).hasState) {
            around[crossed] = graph.stateAt(node.value).climate;
        } else if (node.exists) {
            lacking.note(Awaited(node.value, GROUND_PART));
        }
    }
    return CubeClimate.fromAround(around);
}

struct Governing {
    uint ground;
    double sinhAltitude = 0;
}

struct GroundSurfaces {
    Grounds grounds;
    PlaneMeasure[MOST_GROUNDS] planes;

    static GroundSurfaces of(ref const Grounds grounds) {
        GroundSurfaces made;
        made.grounds = grounds;
        foreach (index; 0 .. grounds.count) {
            made.planes[index] = grounds.items[index].surface.measure();
        }
        return made;
    }

    GroundSurfaces movedBy(Motion!double motion) const {
        GroundSurfaces made = this;
        foreach (index; 0 .. grounds.count) {
            made.planes[index].normal = motion * planes[index].normal;
        }
        return made;
    }

    Governing governingAt(Vec4!double point) const {
        Governing made = Governing(0, planes[0].sinhDistanceAt(point));
        foreach (index; 1 .. grounds.count) {
            double sinhAltitude = planes[index].sinhDistanceAt(point);
            if (sinhAltitude < made.sinhAltitude) {
                made = Governing(index, sinhAltitude);
            }
        }
        return made;
    }

    double sinhSurfaceOf(uint index, ClimateHere here) const {
        const(Ground)* ground = &grounds.items[index];
        final switch (ground.fill) {
            case Fill.none:
                return -double.infinity;
            case Fill.flat:
                return 0;
            case Fill.terrain:
                return sinh(here.over(ground.dress).relief);
        }
    }

    bool isUnder(Governing governing, ClimateHere here) const {
        return governing.sinhAltitude < sinhSurfaceOf(governing.ground, here);
    }
}

Position ensureCellOnLine(ref GraphView view, SiteFrame line, int cell) {
    Point!float inSite = sitePlacement(line, view.layout) * columnPoint(view.layout, ColumnSpot(0, 0, cell + 0.5f));
    return view.ensureNormalized(Position(view.idAt(line.node), Motion!float.shiftTo(inSite)));
}

int ensureGroundAlong(ref GraphView view, SiteFrame line, HorosphereId horosphere, int span) {
    int cell = -span;
    while (cell < span && view.ensureHorosphereHeight(horosphere, view.ensureCellOnLine(line, cell)) < 0) {
        cell += 1;
    }
    return cell;
}

bool probeRisenNearer(ref GraphView view, SiteFrame line, HorosphereId horosphere, int cell) {
    Position at = view.ensureCellOnLine(line, cell);
    float risen = view.ensurePlaneHeight(horosphere, at);
    float lower = view.ensurePlaneHeight(view.horospheres.horosphere(horosphere).parent, at);
    return risen < lower;
}

int ensureBalanceAlong(ref GraphView view, SiteFrame line, HorosphereId horosphere, int most) {
    int nearer = 0;
    int farther = 1;
    while (farther < most && view.probeRisenNearer(line, horosphere, farther)) {
        nearer = farther;
        farther = lowerOf(farther * 2, most);
    }
    if (farther == most && view.probeRisenNearer(line, horosphere, most)) {
        return most;
    } else {
        while (farther - nearer > 1) {
            int middle = (nearer + farther) / 2;
            if (view.probeRisenNearer(line, horosphere, middle)) {
                nearer = middle;
            } else {
                farther = middle;
            }
        }
        return farther;
    }
}

struct RiseMeasure {
    int ground;
    int balance;
}

RiseMeasure ensureMeasure(ref GraphView view, HorosphereId horosphere) {
    Horosphere measured = view.horospheres.horosphere(horosphere);
    if (view.horospheres.isSunken(horosphere) || view.horospheres.isHanging(horosphere)) {
        return RiseMeasure.init;
    } else if (view.horospheres.isUpright(horosphere)) {
        int reach = COLUMN_GROUND_EDGES * edgeCells(view.layout.dimension);
        return RiseMeasure(view.ensureGroundAlong(view.turnSite(measured.foot, Turn.pitchUp), measured.parent, reach), 0);
    } else {
        int span = measured.edges * edgeCells(view.layout.dimension);
        return RiseMeasure(0, view.ensureBalanceAlong(view.turnSite(measured.foot, Turn.pitchUp), horosphere, span));
    }
}

void storeMeasure(ref Graph graph, HorosphereId horosphere, RiseMeasure measure) {
    Horosphere* stored = &graph.horospheres.horospheres.ptr[horosphere.index];
    stored.ground = measure.ground;
    stored.balance = measure.balance;
    stored.stage = HorosphereStage.measured;
}

ref const(Horosphere) ensureMeasured(ref Graph graph, HorosphereId horosphere) {
    if (!graph.horospheres.horosphere(horosphere).isMeasured) {
        graph.storeMeasure(horosphere, graph.view.ensureMeasure(horosphere));
    }
    return graph.horospheres.horosphere(horosphere);
}

int ensureLowestSegment(ref GraphView view, HorosphereId horosphere) {
    const(Horosphere)* found = &view.horospheres.horosphere(horosphere);
    int ground = found.ground;
    if (!found.isMeasured) {
        ground = view.ensureMeasure(horosphere).ground;
    }
    return lowerOf(0, floorDivision(ground, edgeCells(view.layout.dimension)) - 1);
}

Span ensureSegmentsNear(ref GraphView view, ref const HorosphereRef near) {
    float edge = view.edgeOf();
    float height = near.plane.height;
    int low = cast(int) floorf((height - NODE_RADIUS) / edge) - 2;
    int high = cast(int) floorf((height + NODE_RADIUS) / edge) + 1;
    if (view.horospheres.isSunken(near.horosphere)) {
        return Span(low, lowerOf(0, high));
    } else {
        return Span(higherOf(view.ensureLowestSegment(near.horosphere), low), high);
    }
}

SiteFrame ensureColumnSite(ref Graph graph, SiteFrame site) {
    SiteFrame at = graph.view.moveToLevel(site, 0);
    return graph.view.turnSite(groundSite(graph.view.ensureAirSideNode(at.node, at.corner, at.ySide), at.corner, at.ySide), Turn.pitchUp);
}

SiteFrame ensureSegmentSite(ref GraphView view, HorosphereId horosphere, int segment) {
    const(Horosphere)* found = &view.horospheres.horosphere(horosphere);
    return view.moveToLevel(forwarded(view.turnSite(found.foot, Turn.pitchUp), segment), 0);
}

