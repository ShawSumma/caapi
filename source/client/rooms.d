module client.rooms;

import core.stdc.math : floorf;
import core.stdc.stdlib : calloc, free;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : clamped;
import base.vector3 : Vec3;
import client.plugins : registry;
import client.structures : StructureHost;
import client.tiles : FACE_CORNERS, TileHost, spotIn, tileApi;
import common.graph : Graph;
import common.position : Position;
import common.view : GraphView;
import common.worldgen.horospheres : ChunkPoint, Fill, Grounds, HorosphereId, HorosphereRef, ROOT, chunkPointOf, ensureGroundNode, ensureGrounds, ensureSegmentSite, isGravityKnown;
import common.worldgen.structure : ColumnChunk, ColumnSpot, GROUND_RING, SiteFrame, edgeCells, edgeLength, edgeSite, ensureGroundRing, faceSite, forwarded, isOnTouch, turnSite;
import geometry.honeycomb : Corner, Face;
import geometry.lorentz : Point;
import plugins.api.api : RoomRule, RoomTag, Spot, Turn;

struct RuledColumn {
    HorosphereRef near;
    RoomRule rule;
}

struct RuledPlane {
    HorosphereId over;
    RoomRule rule;
}

struct Quarter {
    SiteFrame corner;
    ColumnSpot spot;
}

struct RoomsHere {
    RoomTag room;
    RoomTag beside;
}

struct Rooms {
    TileHost* host;

    static Rooms make() {
        Rooms made;
        made.host = cast(TileHost*) calloc(1, TileHost.sizeof);
        *made.host = TileHost.init;
        made.host.api = tileApi(made.host);
        return made;
    }

    RoomsHere roomsAt(ref Graph graph, Position position) {
        uint slot = graph.slotOf(position.node).value;
        Point!float point = position.local * Point!float.origin();
        RoomsHere found;
        found.room = namedRoomAt(graph, slot, point);
        if (graph.isGravityKnown(slot) && graph.structures.grower.context !is null) {
            StructureHost* structures = cast(StructureHost*) graph.structures.grower.context;
            host.calls = &structures.calls;
            host.running = &structures.calls;
            host.aim(&graph.view(), slot, point);
            if (!found.room.exists) {
                found.room = groundRoomAt(graph, slot, point);
            }
            if (!found.room.exists && structures.calls.room.rule !is null) {
                found.beside = edgeRoomAt(graph, *structures, slot, point);
            }
            if (host.failure[0] != 0) {
                structures.fail(host.failure.ptr);
                host.failure[0] = 0;
            }
        }
        return found;
    }

    RoomTag groundRoomAt(ref Graph graph, uint slot, Point!float point) {
        RoomTag found;
        Array!RuledColumn columns;
        Array!RuledPlane planes;
        if (graph.horospheres.tagOf(ROOT).exists) {
            RoomRule rule = registry().roomsOf(graph.horospheres.tagOf(ROOT).value);
            if (rule !is null) {
                planes.append(RuledPlane(ROOT, rule));
            }
        }
        foreach (near; graph.horospheres.horospheresAt(slot)) {
            RoomRule rule = registry().roomsOf(graph.horospheres.tagOf(near.horosphere).value);
            if (rule !is null && graph.horospheres.isUpright(near.horosphere)) {
                columns.append(RuledColumn(near, rule));
            } else if (rule !is null) {
                planes.append(RuledPlane(near.horosphere, rule));
            }
        }
        size_t index = 0;
        while (index < columns.length && !found.exists) {
            found = askColumn(graph, columns.ptr[index], slot, point);
            index += 1;
        }
        index = 0;
        while (index < planes.length && !found.exists) {
            found = askPlane(graph, planes.ptr[index], slot, point);
            index += 1;
        }
        columns.release();
        planes.release();
        return found;
    }

    RoomTag askColumn(ref Graph graph, RuledColumn column, uint slot, Point!float point) {
        HorosphereRef near = column.near;
        int cells = edgeCells(graph.layout.dimension);
        int segment = cast(int) floorf(near.plane.distanceTo(point) / edgeLength(graph.layout).value);
        SiteFrame site = graph.view.ensureSegmentSite(near.horosphere, segment);
        ColumnSpot spot = graph.view.spotIn(site, slot, point);
        int off = cast(int) floorf(spot.z / cells);
        if (off != 0) {
            segment += off;
            site = graph.view.ensureSegmentSite(near.horosphere, segment);
            spot = graph.view.spotIn(site, slot, point);
        }
        return host.askRoom(column.rule, near.horosphere, site, segment, Spot(spot.x, spot.y, spot.z));
    }

    RoomTag askPlane(ref Graph graph, RuledPlane plane, uint slot, Point!float point) {
        GraphView* view = &graph.view();
        Face label = graph.horospheres.labelOf(plane.over);
        float half = graph.layout.dimension;
        RoomTag found;
        Maybe!Quarter quarter;
        uint[GROUND_RING] ring = (*view).ensureGroundRing((*view).ensureGroundNode(slot, plane.over), label);
        uint face = 0;
        while (face < GROUND_RING && !quarter.exists) {
            SiteFrame corner = faceSite(ring[face], label);
            uint index = 0;
            while (index < FACE_CORNERS && !quarter.exists) {
                SiteFrame column = (*view).turnSite((*view).turnSite(corner, Turn.pitchUp), Turn.rollRight);
                ColumnSpot spot = (*view).spotIn(column, slot, point);
                if (!(spot.x < 0) && spot.x < half && !(spot.y < 0) && spot.y < half) {
                    quarter = Maybe!Quarter.of(Quarter(corner, spot));
                }
                corner = (*view).turnSite(forwarded(corner, 1), Turn.right);
                index += 1;
            }
            face += 1;
        }
        if (quarter.exists) {
            ColumnSpot spot = quarter.value.spot;
            found = host.askRoom(plane.rule, plane.over, quarter.value.corner, 0, Spot(spot.x, spot.y, spot.z));
        }
        return found;
    }

    RoomTag edgeRoomAt(ref Graph graph, ref const StructureHost structures, uint slot, Point!float point) {
        Corner corner = chunkPointOf(point).corner;
        SiteFrame[3] edges = [graph.view.edgeSite(slot, corner, 0), graph.view.edgeSite(slot, corner, 1), graph.view.edgeSite(slot, corner, 2)];
        RoomTag found = askEdges(structures, ROOT, edges);
        Grounds grounds = graph.view.ensureGrounds(slot);
        uint index = 1;
        while (index < grounds.count && !found.exists) {
            if (grounds.items[index].fill != Fill.none) {
                found = askEdges(structures, grounds.items[index].horosphere, edges);
            }
            index += 1;
        }
        return found;
    }

    RoomTag askEdges(ref const StructureHost structures, HorosphereId over, ref const SiteFrame[3] edges) {
        RoomTag found;
        uint index = 0;
        while (index < edges.length && !found.exists) {
            found = host.askEdge(structures.calls.room, over, edges[index]);
            index += 1;
        }
        return found;
    }

    void release() {
        host.release();
        free(host);
    }
}

RoomTag namedRoomAt(ref const Graph graph, uint slot, Point!float point) {
    RoomTag found;
    if (graph.structures.blueprint.rooms.length > 0) {
        ChunkPoint at = chunkPointOf(point);
        ubyte dimension = graph.layout.dimension;
        Vec3!int cell = void;
        foreach (axis; 0 .. 3) {
            cell[axis] = clamped(cast(int) floorf(graph.layout.cubeToGrid(clamped(at.coords[axis], 0.0f, 1.0f))), 0, dimension - 1);
        }
        foreach (touch; graph.structures.touchesAt(slot)) {
            if (isOnTouch(touch, graph.structures.blueprint.lines.ptr[touch.line], at.corner)) {
                ColumnChunk column = ColumnChunk.fromTouch(touch, graph.structures.blueprint.lines.ptr[touch.line], at.corner, dimension);
                Vec3!int inColumn = column.columnOf(cell);
                foreach (index; graph.structures.blueprint.roomsOn.ptr[touch.line].slice()) {
                    if (graph.structures.blueprint.rooms.ptr[index].box.contains(inColumn)) {
                        found = graph.structures.blueprint.rooms.ptr[index].room;
                    }
                }
            }
        }
    }
    return found;
}
