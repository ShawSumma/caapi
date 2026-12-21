module common.worldgen.climatehere;

import base.maybe : Maybe, MaybeIndex;
import common.graph : Graph;
import common.neighbors : Lacking;
import common.node : Awaited, GROUND_PART;
import common.position : Position;
import common.view : GraphView;
import common.worldgen.climate : AROUND, Climate, ClimateSpan, CubeClimate, NodeRing, ensureCubeClimate, nodeSpanOf, verticesReachedFrom;
import common.worldgen.palette : Palette;
import common.worldgen.horospheres : ChunkPoint, HorosphereId, bottomOf, chunkPointOf, ensurePlaneIn, heightAbove, undersideOf;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT, Face, faces;
import geometry.lorentz : Point;

float ensureHorosphereHeight(ref GraphView view, HorosphereId horosphere, Position position) {
    uint slot = view.slotOf(position.node).value;
    Point!float point = position.local * Point!float.origin();
    float relief = view.ensureClimateHere(slot, point).over(view.horospheres.dressOf(horosphere)).relief;
    return heightAbove(relief, view.ensurePlaneIn(horosphere, slot).distanceTo(point), view.horospheres.fillOf(horosphere));
}

float ensurePlaneHeight(ref GraphView view, HorosphereId horosphere, Position position) {
    return view.ensurePlaneIn(horosphere, view.slotOf(position.node).value).distanceTo(position.local * Point!float.origin());
}

Climate ensureDressedAt(ref GraphView view, HorosphereId horosphere, Position position) {
    uint slot = view.slotOf(position.node).value;
    return view.ensureClimateHere(slot, position.local * Point!float.origin()).over(view.horospheres.dressOf(horosphere));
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

ClimateHere ensureClimateHere(ref GraphView view, uint slot, Point!float point) {
    ChunkPoint at = chunkPointOf(point);
    const(Palette)* palette = &view.palette();
    return ClimateHere(view.ensureCubeClimate(slot, at.corner).roughAt(at.coords, *palette), palette);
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
    Face[3] sides = corner.faces;
    foreach (crossed; 0 .. AROUND) {
        MaybeIndex!uint node = MaybeIndex!uint.of(slot);
        foreach (axis; 0 .. 3) {
            if (node.exists && (crossed & (1u << axis)) != 0) {
                MaybeIndex!uint next = graph.neighborSlot(node.value, sides[axis]);
                if (!next.exists && corner == chunk) {
                    lacking.note(Awaited(node.value, cast(ubyte)(CORNER_COUNT + sides[axis])));
                }
                node = next;
            }
        }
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
