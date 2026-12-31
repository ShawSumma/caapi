module client.rooms;

import core.stdc.math : floorf;
import core.stdc.stdlib : free;
import base.array : Array;
import base.maybe : Maybe;
import base.vector3 : Vec3;
import client.growing : worldHost;
import client.hosting : Memos, textIn;
import client.structures : StructureHost;
import client.tilepaint : FACE_CORNERS;
import client.tiles : TileHost, makeTileHost, spotIn;
import common.graph : Graph;
import common.position : Position;
import common.view : GraphView;
import common.worldgen.gravity : isGravityKnown;
import common.worldgen.horospheres : Fill, Grounds, HorosphereId, HorosphereRef, ROOT, chunkPointOf, ensureGroundNode, ensureGrounds, isWithinColumn, isWithinCrown;
import common.worldgen.measure : ensureSegmentSite;
import common.worldgen.structure : ColumnChunk, ColumnSpot, GROUND_RING, SiteFrame, edgeCells, edgeLength, edgeSite, ensureGroundRing, faceSite, forwarded, groundSite, turnSite;
import common.worldgen.zones : eachColumnAt, gridSpotOf;
import common.worldgen.grounds : GroundRooms;
import common.worldgen.site : Spot, Turn;
import common.worldgen.tags : RoomTag;
import geometry.honeycomb : Corner, Face, faces;
import geometry.lorentz : Point;

struct RuledColumn {
    HorosphereRef near;
    GroundRooms rooms;
}

struct RuledPlane {
    HorosphereId over;
    GroundRooms rooms;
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
    Memos memos;

    static Rooms make() {
        Rooms made;
        made.host = makeTileHost(null, null);
        return made;
    }

    RoomsHere roomsAt(ref Graph graph, Position position) {
        uint slot = graph.slotOf(position.node).value;
        Point!float point = position.local * Point!float.origin();
        RoomsHere found;
        found.room = namedRoomAt(graph, slot, point);
        StructureHost* structures = worldHost(graph);
        if (graph.isGravityKnown(slot) && structures !is null) {
            host.calls = &structures.calls;
            host.running = &structures.calls;
            host.worlds = structures.worlds;
            host.aim(&graph.view(), slot, point);
            if (!found.room.exists) {
                found.room = groundRoomAt(graph, slot, point);
            }
            if (!found.room.exists && structures.calls.room.rule !is null) {
                found.beside = edgeRoomAt(graph, *structures, slot, point);
            }
            if (host.failure[0] != 0) {
                structures.fail(textIn(host.failure));
                host.failure[0] = 0;
            }
        }
        return found;
    }

    void* memoOf(ref const GroundRooms rooms) {
        return memos.of(rooms.ground.bits, rooms.memo,host.view.graph.climateEra);
    }

    RoomTag groundRoomAt(ref Graph graph, uint slot, Point!float point) {
        RoomTag found;
        Array!RuledColumn crowns;
        Array!RuledColumn columns;
        Array!RuledPlane planes;
        if (graph.horospheres.tagOf(ROOT).exists) {
            GroundRooms rooms = host.worlds.roomsOf(graph.horospheres.tagOf(ROOT));
            if (rooms.rule !is null) {
                planes.append(RuledPlane(ROOT, rooms));
            }
        }
        foreach (near; graph.horospheres.horospheresAt(slot)) {
            GroundRooms rooms = host.worlds.roomsOf(graph.horospheres.tagOf(near.horosphere));
            if (rooms.crown !is null && graph.view.isWithinCrown(near)) {
                crowns.append(RuledColumn(near, rooms));
            }
            if (rooms.rule !is null && graph.horospheres.isUpright(near.horosphere) && graph.view.isWithinColumn(near)) {
                columns.append(RuledColumn(near, rooms));
            } else if (rooms.rule !is null && !graph.horospheres.isUpright(near.horosphere)) {
                planes.append(RuledPlane(near.horosphere, rooms));
            }
        }
        size_t index = 0;
        while (index < crowns.length && !found.exists) {
            found = askCrown(crowns.ptr[index].rooms, crowns.ptr[index].near.horosphere, slot, point);
            index += 1;
        }
        index = 0;
        while (index < columns.length && !found.exists) {
            found = askColumn(graph, columns.ptr[index], slot, point);
            index += 1;
        }
        index = 0;
        while (index < planes.length && !found.exists) {
            found = askPlane(graph, planes.ptr[index], slot, point);
            index += 1;
        }
        crowns.release();
        columns.release();
        planes.release();
        return found;
    }

    RoomTag askCrown(ref const GroundRooms rooms, HorosphereId tree, uint slot, Point!float point) {
        Corner corner = chunkPointOf(point).corner;
        SiteFrame vertex = groundSite(slot, corner, corner.faces[0]);
        ColumnSpot spot = (*host.view).spotIn(vertex, slot, point);
        return host.askRoom(rooms.crown, rooms.state, null, tree, vertex, 0, Spot(spot.x, spot.y, spot.z));
    }

    RoomTag askColumn(ref Graph graph,RuledColumn column, uint slot, Point!float point) {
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
        return host.askRoom(column.rooms.rule, column.rooms.state, memoOf(column.rooms), near.horosphere, site, segment, Spot(spot.x, spot.y, spot.z));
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
            found = host.askRoom(plane.rooms.rule, plane.rooms.state, memoOf(plane.rooms), plane.over, quarter.value.corner, 0, Spot(spot.x, spot.y, spot.z));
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
        memos.release();
        host.release();
        free(host);
    }
}

RoomTag namedRoomAt(ref const Graph graph, uint slot, Point!float point) {
    RoomTag found;
    void choose(uint line, ColumnChunk column, Vec3!int inColumn) {
        foreach (index; graph.structures.blueprint.roomsOn[line].slice()) {
            if (graph.structures.blueprint.rooms.ptr[index].box.contains(inColumn)) {
                found = graph.structures.blueprint.rooms.ptr[index].room;
            }
        }
    }
    if (graph.structures.blueprint.rooms.length > 0) {
        eachColumnAt!choose(graph, slot, graph.gridSpotOf(point));
    }
    return found;
}
