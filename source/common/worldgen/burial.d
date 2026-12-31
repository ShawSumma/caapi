module common.worldgen.burial;

import core.stdc.math : coshf, sinhf;
import base.array : Array;
import base.maybe : MaybeIndex;
import base.numbers : acoshAtCompileTime, higherOf, lowerOf, sqrtAtCompileTime;
import common.graph : Graph, NodeId;
import common.view : GraphView;
import common.worldgen.climate : Climate, ClimateSpan, EVERY_VERTEX, ensureRing, nodeSpanOf, reliefBound, reliefSlack, shieldSlack, strataSlack, swellBound, swellSlack;
import common.worldgen.generation : NodeState, anchorDistanceOf;
import common.worldgen.horospheres : Crust, Fill, Ground, Grounds, Horosphere, HorosphereId, HorosphereRef, Horospheres, ROOT, bottomAt, crustAt, edgeOf, ensureGrounds, ensureHorospheresAt, ensurePlaneIn, heightAbove, isWithinColumn, isWithinCrown, isWithinRisingReach, undersideUnder;
import common.worldgen.palette : Palette, canopyOver, highestBy, isFooted, lowestBy;
import common.worldgen.plane : Plane;
import common.worldgen.structure : edgeCells, pathBetween;
import geometry.honeycomb : CUBE_GRID_RADIUS, Corner, Face, NODE_RADIUS, across, cornerToNode, faces;
import geometry.lorentz : Point, Vec4;

enum float RELIEF_SPREAD = 0.8f;
enum float RISEN_SIDE_MARGIN = 2.0f * NODE_RADIUS + RELIEF_SPREAD;
enum float LINE_TOLERANCE = 0.05f;
enum float CLEAR_SLACK = 2 * CUBE_GRID_RADIUS - NODE_RADIUS;
enum uint MOST_KEPT_SPANS = 1 << 13;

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
    const(Palette)* palette = &view.palette();
    Climate climate = view.ensureClimate(slot).climate(*palette);
    HorosphereId parent = view.horospheres.horosphere(near.horosphere).parent;
    float own = heightAbove(climate.shaped(*palette, view.horospheres.dressOf(near.horosphere)).relief, near.plane.height, view.horospheres.fillOf(near.horosphere));
    float other = heightAbove(climate.shaped(*palette, view.horospheres.dressOf(parent)).relief, view.ensurePlaneIn(parent, slot).height, view.horospheres.fillOf(parent));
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
    float reach = coshf(EDGE_LINE_DISTANCE + LINE_TOLERANCE);
    return coshSquared <= reach * reach;
}

enum float EDGE_LINE_DISTANCE = cast(float) edgeLineDistance();

double edgeLineDistance() {
    Vec4!double corner = (Corner.first.cornerToNode * Point!float.origin()).v.as!double();
    Vec4!double next = (Corner.first.across[0].cornerToNode * Point!float.origin()).v.as!double();
    Vec4!double edge = next + corner * corner.minkowski(next);
    Vec4!double along = edge * (1.0 / sqrtAtCompileTime(edge.minkowski(edge)));
    Vec4!double center = Vec4!double.origin();
    double alongCorner = center.minkowski(corner);
    double alongEdge = center.minkowski(along);
    return acoshAtCompileTime(sqrtAtCompileTime(alongCorner * alongCorner - alongEdge * alongEdge));
}

float lowestUnder(ref const Palette palette, MaybeIndex!uint dress, float relief, float strataLow, float strataHigh) {
    if (palette.isFooted(dress)) {
        return palette.dresses.ptr[dress.value].lowestEver();
    } else {
        return palette.lowestBy(dress, relief, strataLow, strataHigh);
    }
}

float highestUnder(ref const Palette palette, MaybeIndex!uint dress, float relief, float strataLow, float strataHigh) {
    if (palette.isFooted(dress)) {
        return palette.dresses.ptr[dress.value].highestEver();
    } else {
        return palette.highestBy(dress, relief, strataLow, strataHigh);
    }
}

ReliefSpan surfaceSpan(ref const Palette palette, Climate climate, MaybeIndex!uint dress) {
    float slack = palette.reliefSlack();
    float bound = palette.reliefBound();
    float strataLow = climate.strata - palette.strataSlack();
    float strataHigh = climate.strata + palette.strataSlack();
    ReliefSpan span = ReliefSpan(palette.lowestUnder(dress, higherOf(climate.relief - slack, -bound), strataLow, strataHigh), palette.highestUnder(dress, lowerOf(climate.relief + slack, bound), strataLow, strataHigh));
    if (dress.exists) {
        span.lowest = lowerOf(span.lowest, 0.0f);
        span.highest = higherOf(span.highest, 0.0f);
    }
    return span;
}

bool isInSurfaceBand(ref const Palette palette, Plane plane, Fill fill, Climate climate, MaybeIndex!uint dress, float cell) {
    float altitude = plane.height;
    float top = 0;
    float bottom = 0;
    if (fill == Fill.terrain) {
        ReliefSpan span = palette.surfaceSpan(climate, dress);
        top = span.highest + palette.canopyOver(dress) * cell;
        bottom = span.lowest;
    }
    return fill != Fill.none && altitude - NODE_RADIUS < top && altitude + NODE_RADIUS > bottom;
}

float shallowestUnderside(ref const Palette palette, Crust crust, Climate climate, float highestSurface) {
    float lowShield = crustAt(crust, climate.shield - palette.shieldSlack());
    float highShield = crustAt(crust, climate.shield + palette.shieldSlack());
    return undersideUnder(lowerOf(lowShield, highShield), climate.swell - palette.swellSlack(), highestSurface);
}

bool isInBand(ref const Palette palette, Plane plane, Fill fill, Climate climate, Crust crust, MaybeIndex!uint dress, float cell) {
    float altitude = plane.height;
    ReliefSpan span = palette.surfaceSpan(climate, dress);
    float lowShield = crustAt(crust, climate.shield - palette.shieldSlack());
    float highShield = crustAt(crust, climate.shield + palette.shieldSlack());
    float deepest = undersideUnder(higherOf(lowShield, highShield), climate.swell + palette.swellSlack(), span.lowest);
    if (fill == Fill.none) {
        return altitude - NODE_RADIUS < -bottomAt(crust, climate.swell - palette.swellSlack());
    } else if (palette.isInSurfaceBand(plane, fill, climate, dress, cell)) {
        return true;
    } else if (altitude - NODE_RADIUS < -bottomAt(crust, climate.swell - palette.swellSlack())) {
        return true;
    } else {
        return altitude - NODE_RADIUS < -palette.shallowestUnderside(crust, climate, span.highest) && altitude + NODE_RADIUS > -deepest;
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

bool isBurying(ref const Horospheres horospheres, HorosphereId id, Plane plane, float lowestSurface) {
    return !horospheres.isUpright(id) && !horospheres.hasSunkenUnder(id) && isBuriedUnder(plane, horospheres.fillOf(id), lowestSurface);
}

bool probeDeep(ref Graph graph, uint slot) {
    NodeState state = *graph.ensureState(slot);
    const(Palette)* palette = &graph.palette();
    Climate climate = state.climate.climate(*palette);
    float lowestSurface = lowerOf((*palette).lowestBy(graph.horospheres.dressOf(ROOT), higherOf(climate.relief - (*palette).reliefSlack(), -(*palette).reliefBound()), climate.strata - (*palette).strataSlack(), climate.strata + (*palette).strataSlack()), 0.0f);
    return graph.worldgen.groundTiltRadians == 0 && graph.horospheres.isBurying(ROOT, state.surface, lowestSurface);
}

struct ReliefSpan {
    float lowest = 0;
    float highest = 0;
    float strataLow = 0;
    float strataHigh = 0;

    float lowestOver(ref const Palette palette, MaybeIndex!uint dress) const {
        return lowerOf(palette.lowestUnder(dress, lowest, strataLow, strataHigh), 0.0f);
    }

    float highestOver(ref const Palette palette, MaybeIndex!uint dress) const {
        return higherOf(palette.highestUnder(dress, highest, strataLow, strataHigh), 0.0f);
    }
}

ReliefSpan reliefAround(ref GraphView view, uint slot) {
    view.settleClimateEra();
    NodeId node = view.idAt(slot);
    const(ReliefSpan)* known = view.reliefSpans.find(node);
    if (known !is null) {
        return *known;
    } else {
        ReliefSpan span = measuredReliefAround(view, slot);
        if (view.reliefSpans.current.used >= MOST_KEPT_SPANS) {
            view.reliefSpans.clear();
        }
        view.reliefSpans.insert(node, span);
        return span;
    }
}

ReliefSpan measuredReliefAround(ref GraphView view, uint slot) {
    ClimateSpan span = nodeSpanOf(view.ensureRing(slot, EVERY_VERTEX), view.palette());
    return ReliefSpan(lowerOf(span.lowest.relief, 0.0f), higherOf(span.highest.relief, 0.0f), span.lowest.strata, span.highest.strata);
}

ReliefSpan reliefWithin(ref GraphView view, uint slot) {
    Climate own = view.ensureClimate(slot).climate(view.palette());
    float roughness = view.palette().shape.groundRoughness;
    return ReliefSpan(own.relief - roughness, own.relief + roughness, own.strata, own.strata);
}

bool probeBuriedBy(ref GraphView view, uint slot, HorosphereId id, Plane plane) {
    if (!(topOver(plane) < 0) || view.horospheres.isUpright(id) || view.horospheres.hasSunkenUnder(id)) {
        return false;
    } else if (view.horospheres.fillOf(id) == Fill.terrain) {
        return topOver(plane) < view.reliefAround(slot).lowestOver(view.palette(), view.horospheres.dressOf(id));
    } else {
        return view.horospheres.fillOf(id) == Fill.flat;
    }
}

bool probeBuried(ref GraphView view, uint slot) {
    NodeState state = view.ensureState(slot);
    if (view.worldgen.groundTiltRadians != 0) {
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

bool isOver(ref const Palette palette, ref const Ground ground, ReliefSpan highestSurface, float cell) {
    float bottom = ground.surface.height - NODE_RADIUS - CLEAR_SLACK;
    final switch (ground.fill) {
        case Fill.none:
            return bottom > -bottomAt(ground.crust, -palette.swellBound());
        case Fill.flat:
            return bottom > 0;
        case Fill.terrain:
            return bottom > highestSurface.highestOver(palette, ground.dress) + palette.canopyOver(ground.dress) * cell;
    }
}

bool isOverAll(ref const Palette palette, ref const Grounds grounds, ReliefSpan highestSurface, float cell) {
    uint index = 0;
    while (index < grounds.count && palette.isOver(grounds.items[index], highestSurface, cell)) {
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
    } else if (view.worldgen.groundTiltRadians != 0 || !isOverAll(view.palette(), grounds, ReliefSpan.init, view.cellOf())) {
        return false;
    } else if (!hasTerrain(grounds)) {
        return true;
    } else if (!isOverAll(view.palette(), grounds, view.reliefWithin(slot), view.cellOf())) {
        return false;
    } else {
        return isOverAll(view.palette(), grounds, view.reliefAround(slot), view.cellOf());
    }
}

bool mayHoldGround(ref const Horospheres horospheres, ref const Palette palette, HorosphereId id, Plane plane, Climate climate, float cell) {
    return palette.isInBand(plane, horospheres.fillOf(id), climate, horospheres.crustOf(id), horospheres.dressOf(id), cell);
}

bool isPastUnderside(ref const Graph graph, uint slot) {
    const(Palette)* palette = &graph.palette();
    Climate climate = graph.stateAt(slot).climate.climate(*palette);
    float highest = (*palette).surfaceSpan(climate, graph.horospheres.dressOf(ROOT)).highest;
    return graph.stateAt(slot).surface.height - NODE_RADIUS < -(*palette).shallowestUnderside(graph.horospheres.crustOf(ROOT), climate, highest);
}

bool isAtBottom(ref const Graph graph, uint slot) {
    const(Palette)* palette = &graph.palette();
    Crust crust = graph.horospheres.crustOf(ROOT);
    float altitude = graph.stateAt(slot).surface.height;
    float swell = graph.stateAt(slot).climate.climate(*palette).swell;
    return altitude - NODE_RADIUS < -bottomAt(crust, swell - (*palette).swellSlack()) && altitude + NODE_RADIUS > -bottomAt(crust, swell + (*palette).swellSlack());
}

bool probeMayHoldContent(ref Graph graph, uint slot) {
    if (graph.view.isNearShell(slot)) {
        return true;
    } else {
        NodeState state = *graph.ensureState(slot);
        const(Palette)* palette = &graph.palette();
        Climate climate = state.climate.climate(*palette);
        const(HorosphereRef)[] nearby = graph.view.ensureHorospheresAt(slot);
        float cell = graph.view.cellOf();
        if (graph.horospheres.mayHoldGround(*palette, ROOT, state.surface, climate, cell)) {
            return true;
        } else {
            size_t index = 0;
            while (index < nearby.length && !(graph.horospheres.isUpright(nearby[index].horosphere) && (graph.view.isWithinColumn(nearby[index]) || graph.view.isWithinCrown(nearby[index]))) && !graph.horospheres.mayHoldGround(*palette, nearby[index].horosphere, nearby[index].plane, climate, cell)) {
                index += 1;
            }
            if (index < nearby.length) {
                return true;
            } else {
                return graph.ensureStructureAt(slot);
            }
        }
    }
}
