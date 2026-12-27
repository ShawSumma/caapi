module common.worldgen.climatehere;

import core.stdc.math : cosh, sinh;
import base.maybe : Maybe, MaybeIndex;
import common.graph : Graph, NodeId;
import common.neighbors : Lacking;
import common.node : Awaited, GROUND_PART;
import common.position : Position;
import common.view : GraphView;
import common.worldgen.climate : Climate, ClimateSpan, CubeClimate, NodeRing, ensureLeaning, nodeSpanOf, nodesAround, verticesReachedFrom;
import common.worldgen.palette : Palette, isFooted;
import common.worldgen.horospheres : ChunkPoint, HorosphereId, bottomOf, chunkPointOf, ensurePlaneIn, heightAbove, undersideOf;
import common.worldgen.plane : Plane, footOn;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT, FACE_DISTANCE, Face;
import geometry.lorentz : Motion, Point, Vec4;

float ensureHorosphereHeight(ref GraphView view, HorosphereId horosphere, Position position) {
    uint slot = view.slotOf(position.node).value;
    Point!float point = position.local * Point!float.origin();
    Plane surface = view.ensurePlaneIn(horosphere, slot);
    float relief = view.ensureClimateOver(slot, point, surface, view.horospheres.dressOf(horosphere)).relief;
    return heightAbove(relief, surface.distanceTo(point), view.horospheres.fillOf(horosphere));
}

float ensurePlaneHeight(ref GraphView view, HorosphereId horosphere, Position position) {
    return view.ensurePlaneIn(horosphere, view.slotOf(position.node).value).distanceTo(position.local * Point!float.origin());
}

Climate ensureDressedAt(ref GraphView view, HorosphereId horosphere, Position position) {
    uint slot = view.slotOf(position.node).value;
    return view.ensureClimateOver(slot, position.local * Point!float.origin(), view.ensurePlaneIn(horosphere, slot), view.horospheres.dressOf(horosphere));
}

float ensureBottomAt(ref GraphView view, HorosphereId horosphere, Position position) {
    return bottomOf(view.horospheres.crustOf(horosphere), view.ensureDressedAt(horosphere, position));
}

float ensureUndersideAt(ref GraphView view, HorosphereId horosphere, Position position) {
    return undersideOf(view.horospheres.crustOf(horosphere), view.ensureDressedAt(horosphere, position));
}

struct ClimateHere {
    Climate raw;
    const(Palette)* palette;

    Climate over(MaybeIndex!ubyte dress) const {
        return raw.shaped(*palette, dress);
    }
}

enum double FOOT_LIFT = 0.1 * FACE_DISTANCE;

struct Foot {
    uint slot;
    Point!float point;
}

Position footPositionOf(NodeId node, Point!float point, Plane surface) {
    Vec4!double normal = surface.unitNormal();
    Vec4!double foot = footOn(normal, point.v.as!double()) * cosh(FOOT_LIFT) + normal * sinh(FOOT_LIFT);
    return Position(node, Motion!float.shiftTo(Point!float(foot.as!float())));
}

Foot ensureFootOf(ref GraphView view, uint slot, Point!float point, Plane surface) {
    Position at = view.ensureNormalized(footPositionOf(view.idAt(slot), point, surface));
    return Foot(view.slotOf(at.node).value, at.local * Point!float.origin());
}

Climate ensureClimateOver(ref GraphView view, uint slot, Point!float point, Plane surface, MaybeIndex!ubyte dress) {
    if (isFooted(view.palette(), dress)) {
        Foot foot = view.ensureFootOf(slot, point, surface);
        return view.ensureClimateHere(foot.slot, foot.point).over(dress);
    } else {
        return view.ensureClimateHere(slot, point).over(dress);
    }
}

Climate loadedClimateOver(ref const Graph graph, uint slot, Point!float point, Plane surface, MaybeIndex!ubyte dress) {
    if (isFooted(graph.palette(), dress)) {
        Position at = graph.normalized(footPositionOf(graph.idAt(slot), point, surface));
        uint foot = graph.slotOf(at.node).value;
        if (graph.nodeAt(foot).hasState) {
            return graph.loadedClimateHere(foot, at.local * Point!float.origin()).over(dress);
        }
    }
    return graph.loadedClimateHere(slot, point).over(dress);
}

ClimateHere ensureClimateHere(ref GraphView view, uint slot, Point!float point) {
    ChunkPoint at = chunkPointOf(point);
    const(Palette)* palette = &view.palette();
    return ClimateHere(view.ensureLeaning(slot, at.corner).roughAt(at.coords, *palette), palette);
}

ClimateHere loadedClimateHere(ref const Graph graph, uint slot, Point!float point) {
    ChunkPoint at = chunkPointOf(point);
    Lacking unrecorded;
    NodeRing ring = graph.loadedRing(slot, at.corner, unrecorded);
    const(Palette)* palette = &graph.palette();
    return ClimateHere(CubeClimate.leaning(ring, at.corner, *palette).roughAt(at.coords, *palette), palette);
}

CubeClimate loadedCubeClimate(ref const Graph graph, uint slot, Corner corner, ref Lacking lacking) {
    NodeRing ring = graph.loadedRing(slot, corner, lacking);
    return CubeClimate.of(ring, corner, graph.palette());
}

NodeRing loadedRing(ref const Graph graph, uint slot, Corner chunk, ref Lacking lacking) {
    NodeRing ring;
    ring.own = graph.stateAt(slot).climate.climate(graph.palette());
    ring.spice = graph.idAt(slot).spice();
    graph.loadBeside(ring, slot);
    uint vertices = verticesReachedFrom(chunk);
    foreach (corner; 0 .. CORNER_COUNT) {
        if ((vertices & (1u << corner)) != 0) {
            graph.loadAround(ring, slot, cast(Corner) corner, chunk, lacking);
        }
    }
    return ring;
}

void loadBeside(ref const Graph graph, ref NodeRing ring, uint slot) {
    foreach (face; 0 .. FACE_COUNT) {
        MaybeIndex!uint beside = graph.neighborSlot(slot, cast(Face) face);
        ring.beside[face] = ring.own;
        if (beside.exists && graph.nodeAt(beside.value).hasState) {
            ring.beside[face] = graph.stateAt(beside.value).climate.climate(graph.palette());
        } else {
            ring.missing += 1;
        }
    }
}

Maybe!ClimateSpan loadedNodeSpan(ref const Graph graph, uint slot) {
    NodeRing ring;
    ring.own = graph.stateAt(slot).climate.climate(graph.palette());
    ring.spice = graph.idAt(slot).spice();
    graph.loadBeside(ring, slot);
    uint corner = 0;
    while (corner < CORNER_COUNT && ring.missing == 0) {
        Lacking unrecorded;
        graph.loadAround(ring, slot, cast(Corner) corner, cast(Corner) corner, unrecorded);
        corner += 1;
    }
    if (ring.missing == 0) {
        return Maybe!ClimateSpan.of(nodeSpanOf(ring, graph.palette()));
    } else {
        return Maybe!ClimateSpan.init;
    }
}

void loadAround(ref const Graph graph, ref NodeRing ring, uint slot, Corner corner, Corner chunk, ref Lacking lacking) {
    MaybeIndex!uint loadedAcross(MaybeIndex!uint from, Face side) {
        if (!from.exists) {
            return from;
        } else {
            MaybeIndex!uint next = graph.neighborSlot(from.value, side);
            if (!next.exists && corner == chunk) {
                lacking.note(Awaited(from.value, cast(ubyte)(CORNER_COUNT + side)));
            }
            return next;
        }
    }
    foreach (crossed, node; nodesAround!loadedAcross(MaybeIndex!uint.of(slot), corner)) {
        ring.around[corner][crossed] = ring.own;
        ring.spices[corner][crossed] = ring.spice;
        if (node.exists && graph.nodeAt(node.value).hasState) {
            ring.around[corner][crossed] = graph.stateAt(node.value).climate.climate(graph.palette());
            ring.spices[corner][crossed] = graph.idAt(node.value).spice();
        } else {
            ring.missing += 1;
            if (node.exists && corner == chunk) {
                lacking.note(Awaited(node.value, GROUND_PART));
            }
        }
    }
}
