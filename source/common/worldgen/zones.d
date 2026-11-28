module common.worldgen.zones;

import core.stdc.math : floorf;
import base.maybe : MaybeIndex;
import base.numbers : clamped;
import base.vector3 : Vec3;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.blueprint : LineSpec, Zone;
import common.worldgen.horospheres : ChunkPoint, Gravity, Hold, chunkPointOf;
import common.worldgen.plane : unit;
import common.worldgen.structure : ColumnChunk, isOnTouch, signedIndex;
import geometry.honeycomb : nodeToCorner;
import geometry.lorentz : Mat4, Point, Vec4;
import plugins.api.api : Down;

struct ZoneAt {
    MaybeIndex!uint zone;
    ColumnChunk column;
    ChunkPoint chunk;
    float height = 0;
}

ZoneAt zoneAt(ref const Graph graph, uint slot, Point!float point) {
    ZoneAt found;
    ChunkPoint at = chunkPointOf(point);
    ubyte dimension = graph.layout.dimension;
    Vec3!float grid = void;
    Vec3!int cell = void;
    foreach (axis; 0 .. 3) {
        grid[axis] = graph.layout.cubeToGrid(clamped(at.coords[axis], 0.0f, 1.0f));
        cell[axis] = clamped(cast(int) floorf(grid[axis]), 0, dimension - 1);
    }
    foreach (touch; graph.structures.touchesAt(slot)) {
        LineSpec spec = graph.structures.blueprint.lines.ptr[touch.line];
        if (isOnTouch(touch, spec, at.corner)) {
            ColumnChunk column = ColumnChunk.fromTouch(touch, spec, at.corner, dimension);
            Vec3!int inColumn = column.columnOf(cell);
            foreach (index; graph.structures.blueprint.zonesOn.ptr[touch.line].slice()) {
                if (graph.structures.blueprint.zones.ptr[index].box.contains(inColumn) && (!found.zone.exists || graph.structures.blueprint.isZoneOver(index, found.zone.value))) {
                    found = ZoneAt(MaybeIndex!uint.of(index), column, at, column.bottom + column.zSign * grid[column.zAxis]);
                }
            }
        }
    }
    return found;
}

Vec3!float layerUpAt(ref const ZoneAt found, Down down, Position position, Point!float point) {
    size_t[3] chunkAxes = [found.column.xAxis, found.column.yAxis, found.column.zAxis];
    int[3] signs = [found.column.xSign, found.column.ySign, found.column.zSign];
    uint axis = down / 2;
    int rising = signs[axis];
    if (down % 2 == 1) {
        rising = -rising;
    }
    Mat4!float toCorner = found.chunk.corner.nodeToCorner.m;
    Vec4!float dual = toCorner * point.v;
    size_t along = chunkAxes[axis];
    float ratio = dual.c[along] / dual.c[3];
    Vec4!float normal = void;
    foreach (column; 0 .. 4) {
        normal.c[column] = (toCorner.c[column][along] - ratio * toCorner.c[column][3]) * rising;
    }
    normal.c[3] = -normal.c[3];
    Vec4!double local = position.local.inverse().as!double() * normal.as!double();
    return unit(local.spatial());
}

Gravity zonedOr(ref const Graph graph, Gravity outside, Position position, Point!float point) {
    if (graph.structures.blueprint.zones.length == 0) {
        return outside;
    } else {
        ZoneAt found = graph.zoneAt(graph.slotOf(position.node).value, point);
        if (!found.zone.exists) {
            return outside;
        } else {
            const(Zone)* zone = &graph.structures.blueprint.zones.ptr[found.zone.value];
            return Gravity(layerUpAt(found, zone.down, position, point), zone.weightAt(found.height), Hold.declared);
        }
    }
}
