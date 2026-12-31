module common.worldgen.gravity;

import core.math : sqrt;
import core.stdc.math : expf, fabsf;
import base.clock : Deadline;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.readiness : Readiness;
import base.vector3 : Vec3, cross, dot, magnitude, negated, plus, scaled;
import common.graph : Graph;
import common.look : Look;
import common.node : ChunkSlot;
import common.position : Position;
import common.view : GraphView;
import common.worldgen.blueprint : Under;
import common.worldgen.climate : Climate, smoothRamp;
import common.worldgen.climatehere : ensureClimateOver, loadedClimateOver;
import common.worldgen.generation : anchorMotionOf;
import common.worldgen.horospheres : EdgeLine, Fill, GROUND_CLEARANCE, Grounds, HorosphereId, HorosphereRef, Horospheres, MOST_GROUNDS, ROOT, bottomOf, columnDistanceOf, ensureHorospheresAt, groundsIn, heightAbove, undersideOf;
import common.worldgen.plane : Plane, cellFrame, neighborToward;
import common.worldgen.store : NodeMark;
import common.worldgen.structure : edgeLength;
import common.worldgen.zones : keptGravity, zoneGravity, zonedOr;
import common.worldgen.grounds : Below;
import common.worldgen.site : Spin;
import common.worldgen.tags : KindTag;
import geometry.cube : CELL_STEPS;
import geometry.honeycomb : NODE_RADIUS, cubeCenter;
import geometry.lorentz : Motion, Point, Vec4;

enum float ROOT_GRAVITY_REACH = GROUND_CLEARANCE - NODE_RADIUS;
enum float GRAVITY_FADE = 0.7f;
enum float LEAST_PULL = 1e-4f;
enum double SHELL_GRAVITY_CENTRE = 1e-6;
enum float OPPOSED_FROM = 0.88f;
enum float OPPOSED_FULLY = 0.95f;
enum float OPPOSED_WEIGHT = 0.1f;
enum float GRAVITY_FALLOFF = 0.15f;
enum float COLUMN_GRAVITY_REACH = 0.8f;
enum float COLUMN_GRAVITY_FULL = 0.55f;
enum float COLUMN_GRAVITY_RISE = 0.3f;
enum float CROWN_GRAVITY_FROM = 2.5f;
enum float CROWN_GRAVITY_WHOLE = 2.8f;
enum float DROP_GRAVITY_FULL = 0.7f;
enum float DROP_GRAVITY_REACH = 1.0f;
enum float HANGING_HOLD = 1.5f;
enum float HANGING_RELEASE = 0.5f;
enum float HANGING_FADE = 0.1f;

enum Hold : ubyte {
    pulled,
    declared,
    kept,
    shifted,
}

struct Gravity {
    Vec3!float up;
    float strength;
    Hold hold;
    Spin spin;
}

enum Standing : ubyte {
    aloft,
    afoot,
}

struct Bearing {
    Maybe!(Vec3!float) up;
    Standing standing;
}

bool isGravityKnown(ref const Graph graph, uint slot) {
    return graph.nodeAt(slot).hasState && graph.horospheres.hasHorospheresAt(slot);
}

void ensureGravityKnown(ref Graph graph, Position position) {
    uint slot = graph.slotOf(position.node).value;
    graph.ensureState(slot);
    graph.view.ensureHorospheresAt(slot);
    Grounds grounds = graph.groundsIn(slot);
    if (grounds.count > 1) {
        foreach (ref ground; grounds.items[0 .. grounds.count]) {
            graph.view.ensureClimateOver(slot, position.local * Point!float.origin(), ground.surface, ground.dress);
        }
    }
    if (graph.structures.blueprint.zones.length > 0) {
        graph.ensureStructureAt(slot);
        if (graph.structures.at(slot).isUnzoned) {
            graph.structures.at(slot).marks.clear(NodeMark.unzoned);
            graph.structures.grower.cover(graph.structures.grower.context, graph, (&slot)[0 .. 1], Deadline.init);
        }
    }
}

Gravity ensureGravityAt(ref Graph graph, Position position, Bearing bearing = Bearing.init) {
    graph.ensureGravityKnown(position);
    return graph.gravityAt(position, bearing);
}

const(Look)* lookOfGround(ref const Graph graph, HorosphereId horosphere) {
    MaybeIndex!uint kind = graph.horospheres.kindOf(horosphere);
    if (kind.exists && graph.horospheres.kinds.ptr[kind.value].look.isGiven) {
        return &graph.horospheres.kinds.ptr[kind.value].look;
    } else {
        return &graph.structures.blueprint.look;
    }
}

struct NearGround {
    HorosphereId horosphere;
    float altitude;
    Plane surface;
}

NearGround nearestGround(ref const Graph graph, uint slot, Point!float point) {
    Plane root = graph.stateAt(slot).surface;
    NearGround nearest = NearGround(ROOT, root.distanceTo(point), root);
    foreach (near; graph.horospheres.horospheresAt(slot)) {
        float altitude = near.plane.distanceTo(point);
        if (!graph.horospheres.isUpright(near.horosphere) && fabsf(altitude) < fabsf(nearest.altitude)) {
            nearest = NearGround(near.horosphere, altitude, near.plane);
        }
    }
    return nearest;
}

Vec3!int stepUpIn(ref const Graph graph, ChunkSlot chunk) {
    if (graph.structures.blueprint.shell.exists || !graph.isGravityKnown(chunk.slot)) {
        return Vec3!int(0, 0, 0);
    } else {
        int middle = graph.layout.dimension / 2;
        Plane surface = graph.nearestGround(chunk.slot, cubeCenter(chunk.corner)).surface;
        if (graph.horospheres.gravitySign() < 0) {
            surface = -surface;
        }
        return CELL_STEPS[surface.risingNeighbor(chunk.corner, graph.layout, Vec3!int(middle, middle, middle))];
    }
}

Vec3!int stepUpAt(ref const Graph graph, ChunkSlot chunk, Vec3!int cell) {
    Motion!float local = cellFrame(chunk.corner, graph.layout, cell);
    Maybe!Gravity zoned = graph.zoneGravity(Position(graph.idAt(chunk.slot), local), local * Point!float.origin());
    if (zoned.exists) {
        return CELL_STEPS[neighborToward(chunk.corner, graph.layout, local, zoned.value.up)];
    } else {
        return graph.stepUpIn(chunk);
    }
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
        Climate here = graph.loadedClimateOver(slot, point, nearest.surface, graph.horospheres.dressOf(nearest.horosphere));
        float depth = -heightAbove(here.relief, nearest.altitude, fill);
        float underside = -heightAbove(here.relief, -undersideOf(graph.horospheres.crustOf(nearest.horosphere), here), fill);
        float bottom = -heightAbove(here.relief, -bottomOf(graph.horospheres.crustOf(nearest.horosphere), here), fill);
        size_t deepest = unders.length;
        float deepestStart = 0;
        foreach (index, ref under; unders) {
            float start = startOf(under, underside, bottom);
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
    return !(nearest.altitude > -undersideOf(graph.horospheres.crustOf(nearest.horosphere), graph.loadedClimateOver(slot, point, nearest.surface, graph.horospheres.dressOf(nearest.horosphere))));
}

bool probeBelowBottom(ref GraphView view, uint slot) {
    HorosphereRef root = HorosphereRef(view.ensureState(slot).surface, EdgeLine.init, ROOT);
    if (!view.horospheres.isWhollyBelowBottom(view.palette(), root)) {
        return false;
    } else {
        const(HorosphereRef)[] near = view.ensureHorospheresAt(slot);
        size_t index = 0;
        while (index < near.length && view.horospheres.isWhollyBelowBottom(view.palette(), near[index])) {
            index += 1;
        }
        return index == near.length;
    }
}

float startOf(ref const Under under, float underside, float bottom) {
    final switch (under.below) {
        case Below.ground:
            return under.depth;
        case Below.crust:
            return underside + under.depth;
        case Below.withinBottom:
            return bottom - under.depth;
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
        float widened = horospheres.recordOf(near.horosphere).crown * smoothRamp(height, CROWN_GRAVITY_FROM, CROWN_GRAVITY_WHOLE);
        return smoothRamp(height, 0, COLUMN_GRAVITY_RISE) * (1 - smoothRamp(columnDistanceOf(near, point), COLUMN_GRAVITY_FULL + widened, COLUMN_GRAVITY_REACH + widened));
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

Gravity gravityAt(ref const Graph graph, Position position, Bearing bearing = Bearing.init) {
    uint slot = graph.slotOf(position.node).value;
    assert(graph.isGravityKnown(slot));
    Point!float point = position.local * Point!float.origin();
    Maybe!Gravity kept = graph.keptGravity(position, point, bearing);
    if (kept.exists) {
        return kept.value;
    } else {
        Maybe!Gravity outward = graph.shellGravity(slot, position);
        if (outward.exists) {
            return graph.zonedOr(outward.value, position, point);
        } else {
            return graph.zonedOr(graph.groundGravity(slot, position, point), position, point);
        }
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
        float[MOST_GROUNDS] heights = void;
        float[MOST_GROUNDS] shares = void;
        float[MOST_GROUNDS] altitudes = void;
        Vec3!float[MOST_GROUNDS] ups = void;
        foreach (index, ground; grounds.items[0 .. grounds.count]) {
            float altitude = ground.surface.distanceTo(point);
            altitudes[index] = altitude;
            heights[index] = sign * heightAbove(graph.loadedClimateOver(slot, point, ground.surface, ground.dress).relief, altitude, ground.fill);
            float reach = graph.horospheres.knownTo(ground.horosphere) - NODE_RADIUS;
            shares[index] = 1 - smoothRamp(altitude, reach - GRAVITY_FADE, reach);
            if (graph.horospheres.isHanging(ground.horosphere)) {
                shares[index] = 0;
            }
            ups[index] = ground.surface.upAt(position.local).scaled(sign);
        }
        heights[0] = lowerOf(heights[0], ROOT_GRAVITY_REACH);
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
    return graph.bentAlongColumns(graph.heldByHanging(graph.drawnToDropped(field, grounds, position, point), grounds, position, point), grounds, weights, position, point);
}

float nearestOther(ref const Grounds grounds, HorosphereId skipped, Point!float point) {
    float nearest = float.infinity;
    foreach (ref ground; grounds.items[0 .. grounds.count]) {
        if (ground.horosphere != skipped) {
            nearest = lowerOf(nearest, fabsf(ground.surface.distanceTo(point)));
        }
    }
    return nearest;
}

Gravity drawnToDropped(ref const Graph graph, Gravity field, ref const Grounds grounds, Position position, Point!float point) {
    float held = 0;
    HorosphereId holder;
    Vec3!float up = field.up;
    foreach (ref near; graph.horospheres.horospheresAt(graph.slotOf(position.node).value)) {
        if (graph.horospheres.isDropped(near.horosphere)) {
            float nearer = nearestOther(grounds, near.horosphere, point) - near.plane.distanceTo(point);
            float share = (1 - smoothRamp(columnDistanceOf(near, point), DROP_GRAVITY_FULL, DROP_GRAVITY_REACH)) * smoothRamp(nearer, 0, GRAVITY_FADE);
            if (share > held) {
                held = share;
                holder = near.horosphere;
                up = near.plane.upAt(position.local).scaled(graph.horospheres.gravitySign());
            }
        }
    }
    if (!(held > 0)) {
        return field;
    } else {
        Vec3!float pull = field.up.scaled(field.strength * (1 - held)).plus(up.scaled(graph.horospheres.weightOf(holder) * held));
        return gravityOfPull(pull, up, pull.magnitude);
    }
}

float holdOf(float altitude) {
    return smoothRamp(altitude, -HANGING_FADE, 0) * (1 - smoothRamp(altitude, HANGING_HOLD - HANGING_RELEASE, HANGING_HOLD));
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
