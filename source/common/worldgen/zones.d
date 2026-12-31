module common.worldgen.zones;

import core.stdc.math : acosf, floorf, sinf;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, lowerOf;
import base.vector3 : Vec3, dot, plus, scaled, unit;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.blueprint : LineSpec, Zone;
import common.worldgen.climate : smoothRamp;
import common.worldgen.gravity : Bearing, Gravity, Hold, Standing;
import common.worldgen.horospheres : ChunkPoint, chunkPointOf;
import common.worldgen.structure : ColumnChunk, isOnTouch, signedIndex;
import common.worldgen.site : Down, PullRule, Turning;
import geometry.honeycomb : nodeToCorner;
import geometry.lorentz : Mat4, Point, Vec4;

enum float CREASE_CELLS = 4;
enum float TURN_SLACK = 1e-4f;
enum float SAME_WAY = 0.7071f;

struct ZoneAt {
    MaybeIndex!uint zone;
    ColumnChunk column;
    ChunkPoint chunk;
    float height = 0;
    float layered = 1;
    uint line;
    Vec3!float place;
}

float signedPlace(float grid, int sign) {
    if (sign > 0) {
        return grid;
    } else {
        return -grid;
    }
}

Vec3!float placeIn(ref const ColumnChunk column, Vec3!float grid) {
    return Vec3!float(signedPlace(grid[column.xAxis], column.xSign), signedPlace(grid[column.yAxis], column.ySign), column.bottom + column.zSign * grid[column.zAxis]);
}

Gravity turnedToward(Gravity own, Gravity outside, float share) {
    if (!(share < 1)) {
        return outside;
    } else {
        float angle = acosf(clamped(own.up.dot(outside.up), -1.0f, 1.0f));
        float sine = sinf(angle);
        Gravity made = own;
        if (sine > TURN_SLACK) {
            made.up = own.up.scaled(sinf((1 - share) * angle) / sine).plus(outside.up.scaled(sinf(share * angle) / sine));
        } else if (share >= 0.5f) {
            made.up = outside.up;
        }
        made.strength = own.strength + (outside.strength - own.strength) * share;
        return made;
    }
}

size_t chunkAxisOf(ref const ColumnChunk column, Down down) {
    size_t[3] chunkAxes = [column.xAxis, column.yAxis, column.zAxis];
    return chunkAxes[down / 2];
}

float layeredShare(Vec3!float grid, ref const ColumnChunk column, Down down, ubyte dimension) {
    size_t falling = column.chunkAxisOf(down);
    float clearance = dimension;
    foreach (axis; 0 .. 3) {
        if (axis != falling) {
            clearance = lowerOf(clearance, dimension - grid[axis]);
        }
    }
    return smoothRamp(clearance, 0, CREASE_CELLS);
}

bool isTurning(ref const Graph graph, uint zone) {
    return graph.structures.blueprint.zones.ptr[zone].turn.turning != Turning.none;
}

bool isZoneAbove(ref const Graph graph, uint zone, uint other) {
    if (graph.isTurning(zone) != graph.isTurning(other)) {
        return graph.isTurning(zone);
    } else {
        return graph.structures.blueprint.isZoneOver(zone, other);
    }
}

ZoneAt zoneAt(ref const Graph graph, uint slot, Point!float point) {
    return graph.zoneAtExcept(slot, point, MaybeIndex!uint.init);
}

ZoneAt zoneAtExcept(ref const Graph graph, uint slot, Point!float point, MaybeIndex!uint skipped) {
    ZoneAt found;
    GridSpot spot = graph.gridSpotOf(point);
    void choose(uint line, ColumnChunk column, Vec3!int inColumn) {
        foreach (index; graph.structures.blueprint.zonesOn[line].slice()) {
            if (!(skipped.exists && skipped.value == index) && graph.structures.blueprint.zones.ptr[index].rule == PullRule.inside && graph.structures.blueprint.zones.ptr[index].box.contains(inColumn) && (!found.zone.exists || graph.isZoneAbove(index, found.zone.value))) {
                found = ZoneAt(MaybeIndex!uint.of(index), column, spot.chunk, column.bottom + column.zSign * spot.grid[column.zAxis], layeredShare(spot.grid, column, graph.structures.blueprint.zones.ptr[index].down, graph.layout.dimension), line, placeIn(column, spot.grid));
            }
        }
    }
    eachColumnAt!choose(graph, slot, spot);
    return found;
}

struct GridSpot {
    ChunkPoint chunk;
    Vec3!float grid;
    Vec3!int cell;
}

GridSpot gridSpotOf(ref const Graph graph, Point!float point) {
    GridSpot spot;
    spot.chunk = chunkPointOf(point);
    foreach (axis; 0 .. 3) {
        spot.grid[axis] = graph.layout.cubeToGrid(clamped(spot.chunk.coords[axis], 0.0f, 1.0f));
        spot.cell[axis] = clamped(cast(int) floorf(spot.grid[axis]), 0, graph.layout.dimension - 1);
    }
    return spot;
}

void eachColumnAt(alias visit)(ref const Graph graph, uint slot, GridSpot spot) {
    foreach (touch; graph.structures.touchesAt(slot)) {
        LineSpec spec = graph.structures.blueprint.lines[touch.line];
        if (isOnTouch(touch, spec, spot.chunk.corner)) {
            ColumnChunk column = ColumnChunk.fromTouch(touch, spec, spot.chunk.corner, graph.layout.dimension);
            visit(touch.line, column, column.columnOf(spot.cell));
        }
    }
}

Vec3!float layerUpAt(ref const ZoneAt found, Down down, Position position, Point!float point) {
    int[3] signs = [found.column.xSign, found.column.ySign, found.column.zSign];
    uint axis = down / 2;
    int rising = signs[axis];
    if (down % 2 == 1) {
        rising = -rising;
    }
    Mat4!float toCorner = found.chunk.corner.nodeToCorner.m;
    Vec4!float dual = toCorner * point.v;
    size_t along = found.column.chunkAxisOf(down);
    float ratio = dual.c[along] / dual.c[3];
    if (along != found.column.zAxis) {
        ratio *= found.layered;
    }
    Vec4!float normal = void;
    foreach (column; 0 .. 4) {
        normal.c[column] = (toCorner.c[column][along] - ratio * toCorner.c[column][3]) * rising;
    }
    normal.c[3] = -normal.c[3];
    Vec4!double local = position.local.inverse().as!double() * normal.as!double();
    return local.spatial().unit().as!float();
}

Gravity ownGravity(ref const Graph graph, ref const ZoneAt found, Position position, Point!float point) {
    const(Zone)* zone = &graph.structures.blueprint.zones.ptr[found.zone.value];
    return Gravity(layerUpAt(found, zone.down, position, point), zone.weightAt(found.height) * graph.structures.blueprint.spunShare(found.line, found.height), Hold.declared, zone.spin);
}

bool isZonedAt(ref const Graph graph, uint slot, Point!float point) {
    uint holding = 0;
    void count(uint line, ColumnChunk column, Vec3!int inColumn) {
        foreach (index; graph.structures.blueprint.zonesOn[line].slice()) {
            if (graph.structures.blueprint.zones.ptr[index].box.contains(inColumn)) {
                holding += 1;
            }
        }
    }
    eachColumnAt!count(graph, slot, graph.gridSpotOf(point));
    return holding > 0;
}

struct KeptAt {
    ZoneAt keeping;
    ZoneAt stair;
    Vec3!float stairUp;
    Settled settled;
}

enum Settled : ubyte {
    no,
    yes,
}

Vec3!float nearestUp(ref const ZoneAt found, Position position, Point!float point, Vec3!float grid, ubyte dimension, Vec3!float held) {
    Vec3!float nearest = held;
    float most = -float.infinity;
    foreach (way; Down.min .. Down.max + 1) {
        Down down = cast(Down) way;
        ZoneAt along = found;
        along.layered = layeredShare(grid, found.column, down, dimension);
        Vec3!float up = layerUpAt(along, down, position, point);
        if (up.dot(held) > most) {
            most = up.dot(held);
            nearest = up;
        }
    }
    return nearest;
}

Maybe!Gravity keptGravity(ref const Graph graph, Position position, Point!float point, Bearing bearing) {
    if (!bearing.up.exists || graph.structures.blueprint.zones.length == 0) {
        return Maybe!Gravity.init;
    } else {
        KeptAt kept;
        GridSpot spot = graph.gridSpotOf(point);
        void choose(uint line, ColumnChunk column, Vec3!int inColumn) {
            foreach (index; graph.structures.blueprint.zonesOn[line].slice()) {
                const(Zone)* zone = &graph.structures.blueprint.zones.ptr[index];
                if (zone.rule != PullRule.inside && zone.box.contains(inColumn)) {
                    ZoneAt here = ZoneAt(MaybeIndex!uint.of(index), column, spot.chunk, column.bottom + column.zSign * spot.grid[column.zAxis], layeredShare(spot.grid, column, zone.down, graph.layout.dimension), line, placeIn(column, spot.grid));
                    if (zone.rule == PullRule.keeping) {
                        if (!kept.keeping.zone.exists || graph.isZoneAbove(index, kept.keeping.zone.value)) {
                            kept.keeping = here;
                        }
                    } else if (bearing.standing == Standing.afoot) {
                        Vec3!float up = layerUpAt(here, zone.down, position, point);
                        if (up.dot(bearing.up.value) > SAME_WAY) {
                            kept.settled = Settled.yes;
                        } else if (!kept.stair.zone.exists || graph.isZoneAbove(index, kept.stair.zone.value)) {
                            kept.stair = here;
                            kept.stairUp = up;
                        }
                    }
                }
            }
        }
        eachColumnAt!choose(graph, graph.slotOf(position.node).value, spot);
        if (!kept.keeping.zone.exists) {
            return Maybe!Gravity.init;
        } else if (kept.stair.zone.exists && kept.settled == Settled.no) {
            return Maybe!Gravity.of(Gravity(kept.stairUp, 1, Hold.kept));
        } else {
            return Maybe!Gravity.of(Gravity(nearestUp(kept.keeping, position, point, spot.grid, graph.layout.dimension, bearing.up.value), 1, Hold.kept));
        }
    }
}

Maybe!Gravity zoneGravity(ref const Graph graph, Position position, Point!float point) {
    if (graph.structures.blueprint.zones.length == 0) {
        return Maybe!Gravity.init;
    } else {
        ZoneAt found = graph.zoneAt(graph.slotOf(position.node).value, point);
        if (!found.zone.exists) {
            return Maybe!Gravity.init;
        } else {
            return Maybe!Gravity.of(ownGravity(graph, found, position, point));
        }
    }
}

Gravity gravityUnder(ref const Graph graph, ref const ZoneAt found, Gravity outside, Position position, Point!float point) {
    ZoneAt under = graph.zoneAtExcept(graph.slotOf(position.node).value, point, found.zone);
    if (under.zone.exists) {
        return ownGravity(graph, under, position, point);
    } else {
        return outside;
    }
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
            final switch (zone.turn.turning) {
                case Turning.none:
                    return ownGravity(graph, found, position, point);
                case Turning.outward:
                    return turnedToward(ownGravity(graph, found, position, point), graph.gravityUnder(found, outside, position, point), zone.turnedAt(found.place));
            }
        }
    }
}
