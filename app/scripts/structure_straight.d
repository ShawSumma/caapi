module app.scripts.structure_straight;

import app.script : Script, degrees;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.structure_climb : STRAIGHT_SCENE;
import app.scripts.tests : apartOn;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, dot, magnitude, minus, plus, scaled;
import common.character.controller : movedBy;
import common.graph : Graph, NodeId;
import common.position : Position;
import common.traversal : NearbyScratch;
import common.worldgen.blueprint : Painted, TileRecord, TileState;
import common.worldgen.horospheres : Horosphere, HorosphereId, HorosphereRef, ROOT, columnDistanceOf, ensureGravityAt, ensureHorospheresAt;
import common.worldgen.store : TileKey;
import common.worldgen.strokes : Stroke, StrokeForm, StrokeReached, StrokeWalk;
import common.worldgen.structure : SiteFrame, forwarded, nodeToNode, pathBetween;
import client.structures : tileCallsOf;
import client.tiles : TileSpan, visitTilesAt;
import core.stdc.math : asinh, cosh, fabs, sinh;
import geometry.honeycomb : Face;
import geometry.lorentz : Moved = Motion;
import geometry.lorentz : Point, Shift = Motion, Vec4;
import plugins.api.api : Material;
import plugins.game.game : Key, RouteWaypoint;
import staircases = app.scripts.staircases;
import walk = app.scripts.walk;
import climb = app.scripts.climb;

enum double FLIGHT_DOORSTEP = 4;
enum float FLIGHT_STOP_LIFT = 1;
enum double FLIGHT_BOX_OVERLAP = 1;
enum uint LEAST_WORLDS_FLIGHTS = 1;

struct FloorBox {
    NodeId node;
    Stroke stroke;
    float back = 0;
    float ahead = 0;

    float inner() const {
        return stroke.length - back - ahead;
    }
}

bool isFloorBox(ref const Stroke stroke) {
    return stroke.form == StrokeForm.boxed && stroke.material != Material.none && stroke.sinhBox[1] < 0 && stroke.sinhBox[2] < 0 && stroke.sinhBox[3] > 0;
}

Vec4!double floorAxisAt(ref const Stroke stroke, double along) {
    return stroke.start.as!double() * cosh(along) + stroke.along.as!double() * sinh(along);
}

Position floorPosition(ref Script world, NodeId node, Vec4!double point) {
    return world.game.world.graph.ensureNormalized(Position(node, Moved!float.shiftTo(Point!float(point.as!float()))));
}

Position floorAxis(ref Script world, ref const FloorBox floor, double along) {
    return floorPosition(world, floor.node, floorAxisAt(floor.stroke, along));
}

Position strokeSpot(ref Script world, ref const FloorBox floor, double along) {
    double down = (asinh(floor.stroke.sinhBox[0]) + asinh(floor.stroke.sinhBox[1])) / 2;
    double aside = (asinh(floor.stroke.sinhBox[2]) + asinh(floor.stroke.sinhBox[3])) / 2;
    Vec4!double beside = floorAxisAt(floor.stroke, along) * cosh(down) + floor.stroke.across.as!double() * sinh(down);
    Vec4!double middle = beside * cosh(aside) + floor.stroke.up.as!double() * sinh(aside);
    Graph* graph = &world.game.world.graph;
    Position on = floorPosition(world, floor.node, middle);
    float lift = world.game.blockLength().value * FLIGHT_STOP_LIFT;
    return (*graph).ensureNormalized((*graph).movedBy(on, (*graph).ensureGravityAt(on).up.scaled(lift)));
}

struct SweepPath {
    Array!Position stops;
    size_t crest;
    Position lowerOut;
    Position upperOut;

    void release() {
        stops.release();
    }
}

SweepPath flightPath(ref Script world, uint tile) {
    const(Painted)* painted = &world.game.world.graph.structures.blueprint.tiles.ptr[tile].painted;
    Array!FloorBox floors;
    foreach (run; painted.strokeRuns.slice()) {
        foreach (ref stroke; painted.strokes.ptr[run.first .. run.first + run.count]) {
            if (isFloorBox(stroke)) {
                floors.append(FloorBox(run.node, stroke));
            }
        }
    }
    SweepPath path;
    uint pieces = cast(uint) floors.length;
    float block = world.game.blockLength().value;
    void add(uint piece, float along) {
        path.stops.append(strokeSpot(world, floors.ptr[piece], floors.ptr[piece].back + along));
    }
    Position outside(uint piece) {
        return strokeSpot(world, floors.ptr[piece], floors.ptr[piece].back + floors.ptr[piece].inner() + 2 * FLIGHT_DOORSTEP * block);
    }
    uint lowerEnd = floorChainEnd(world, floors.slice(), 0, pieces, block);
    uint upperEnd = floorChainEnd(world, floors.slice(), lowerEnd, pieces, block);
    if (lowerEnd > 1 && upperEnd > lowerEnd + 1 && apartOn(world, floorAxis(world, floors.ptr[0], 0), floorAxis(world, floors.ptr[lowerEnd], 0)) < FLIGHT_JOIN * block) {
        Doorstep lower = doorstepOf(floors.slice(), 0, lowerEnd, block);
        Doorstep upper = doorstepOf(floors.slice(), lowerEnd, upperEnd, block);
        add(lower.piece, lower.along);
        foreach_reverse (piece; 0 .. lower.piece + 1) {
            add(piece, 0);
        }
        path.crest = path.stops.length - 1;
        foreach (piece; lowerEnd .. upper.piece + 1) {
            add(piece, 0);
        }
        add(upper.piece, upper.along);
        path.lowerOut = outside(lowerEnd - 1);
        path.upperOut = outside(upperEnd - 1);
    }
    floors.release();
    return path;
}

enum double FLIGHT_JOIN = 0.25;

struct Doorstep {
    uint piece;
    float along = 0;
}

uint floorChainEnd(ref Script world, FloorBox[] floors, uint first, uint pieces, float block) {
    float[2] overlaps = [0, cast(float)(FLIGHT_BOX_OVERLAP * block)];
    bool isJoined(uint piece) {
        float closest = float.infinity;
        foreach (ahead; overlaps) {
            foreach (back; overlaps) {
                float apart = apartOn(world, floorAxis(world, floors[piece], back), floorAxis(world, floors[piece - 1], floors[piece - 1].stroke.length - ahead));
                if (apart < closest) {
                    closest = apart;
                    floors[piece - 1].ahead = ahead;
                    floors[piece].back = back;
                }
            }
        }
        return closest < FLIGHT_JOIN * block;
    }
    uint piece = first + 1;
    while (piece < pieces && isJoined(piece)) {
        piece += 1;
    }
    if (first < pieces) {
        floors[piece - 1].ahead = 0;
    }
    if (piece < pieces) {
        floors[piece].back = 0;
    }
    return piece;
}

Doorstep doorstepOf(const(FloorBox)[] floors, uint first, uint end, float block) {
    float left = cast(float)(FLIGHT_DOORSTEP * block);
    uint piece = end - 1;
    while (piece > first && left > floors[piece].inner()) {
        left -= floors[piece].inner();
        piece -= 1;
    }
    return Doorstep(piece, higherOf(0.0f, floors[piece].inner() - left));
}

bool isSweepTile(ref const TileRecord record) {
    return !record.isDropped && record.painted.strokes.length > 0 && record.horosphere != ROOT && record.painted.strokes.ptr[record.painted.strokes.length - 1].form == StrokeForm.built;
}

void structureNearStart(ref Script world) {
    Graph* graph = &world.game.world.graph;
    NearbyScratch scratch;
    foreach (node; scratch.collectAll(*graph, Position(graph.idAt(graph.anchorSlot), Position.origin().local), STROKE_REACH_RADIUS)) {
        (*graph).ensureStructureAt(node.slot);
    }
    scratch.release();
}

enum size_t LEAST_SWEEP_STOPS = 5;

bool walksThrough(ref Script world, const(Position)[] stops) {
    size_t reached = climb.followPath(world, stops, climb.Ledges.walked);
    if (reached < stops.length) {
        world.wait(walk.SETTLE_SECONDS);
        RouteWaypoint over = climb.waypointTo(world, stops[reached]);
        if (world.isOnGround() && over.horizontal.value < climb.PASSED_DISTANCE && fabs(over.rise.value) < world.game.character.height.value) {
            reached += 1 + climb.followPath(world, stops[reached + 1 .. $], climb.Ledges.walked);
        }
    }
    return reached >= stops.length;
}

void straightWorlds(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    structureNearStart(world);
    uint flights = 0;
    uint walked = 0;
    uint back = 0;
    uint open = 0;
    uint shortDoor = 0;
    float shortBy = 0;
    const(char)[] ahead;
    const(char)[] above;
    const(char)[] below;
    bool onGround;
    float rise = 0;
    float climbed = 0;
    float quarter = 0;
    float[8] tracked = 0;
    bool stoodAt;
    char[24] profile = '-';
    const(char)[] bump;
    float stepAway = 0;
    float stepRise = 0;
    uint tiles = cast(uint) graph.structures.blueprint.tiles.length;
    foreach (tile; 0 .. tiles) {
        if (!world.isFailed && isSweepTile(graph.structures.blueprint.tiles.ptr[tile])) {
            SweepPath path = flightPath(world, tile);
            Array!Position stops = path.stops;
            if (stops.length >= LEAST_SWEEP_STOPS) {
                flights += 1;
                world.game.placeAt(stops.ptr[0], world.game.bodyExtent() + world.game.blockLength() * 2);
                world.wait(walk.SETTLE_SECONDS);
                if (walksThrough(world, stops.slice())) {
                    walked += 1;
                    world.wait(walk.SETTLE_SECONDS);
                    world.look(climb.waypointTo(world, path.upperOut).yaw, degrees(0));
                    bool standing = world.isOnGround();
                    RouteWaypoint atStep = climb.waypointTo(world, stops.ptr[stops.length - 1]);
                    Position was = world.game.characterState.position;
                    float[8] track = 0;
                    world.hold(Key.forward);
                    foreach (sample; 0 .. 4) {
                        world.wait(0.25);
                        track[2 * sample] = climb.waypointTo(world, stops.ptr[stops.length - 1]).horizontal.value / world.game.blockLength().value;
                        track[2 * sample + 1] = staircases.climbedBetween(world, was, world.game.characterState.position, world.game.characterState.up) / world.game.blockLength().value;
                    }
                    world.release(Key.forward);
                    if (climb.waypointTo(world, stops.ptr[stops.length - 1]).horizontal.value > FLIGHT_DOORSTEP * world.game.blockLength().value) {
                        open += 1;
                    } else {
                        Position door = stops.ptr[stops.length - 1];
                        Vec3!float up = (*graph).ensureGravityAt(door).up;
                        Shift!float between = graph.view.nodeToNode(graph.slotOf(path.upperOut.node).value, graph.slotOf(door.node).value);
                        Point!float there = door.local.inverse() * (between * (path.upperOut.local * Point!float.origin()));
                        Vec3!float toward = there.v.spatial();
                        toward = toward.minus(up.scaled(toward.dot(up)));
                        toward = toward.scaled(1 / toward.magnitude);
                        float block = world.game.blockLength().value;
                        foreach (k; 0 .. 24) {
                            char top = '.';
                            foreach (h; 0 .. 7) {
                                Position at = (*graph).ensureNormalized((*graph).movedBy(door, toward.scaled((k - 12) * block).plus(up.scaled((h - 3.5f) * block))));
                                world.game.generateWithin(at, Length(0));
                                Maybe!Material held = walk.generatedAt(world, at);
                                if (held.exists && held.value != Material.none) {
                                    top = cast(char)('0' + h);
                                    if (k == 12 && h == 4) {
                                        bump = walk.nameOf(held);
                                    }
                                }
                            }
                            profile[k] = top;
                        }
                        tracked = track;
                        stoodAt = standing;
                        stepAway = atStep.horizontal.value / world.game.blockLength().value;
                        stepRise = atStep.rise.value / world.game.blockLength().value;
                        climbed = staircases.climbedBetween(world, was, world.game.characterState.position, world.game.characterState.up) / world.game.blockLength().value;
                        world.look(climb.waypointTo(world, path.upperOut).yaw, degrees(0));
                        world.press(0.25, Key.forward);
                        quarter = climb.waypointTo(world, stops.ptr[stops.length - 1]).horizontal.value / world.game.blockLength().value;
                        shortDoor = 100 + flights;
                        shortBy = climb.waypointTo(world, stops.ptr[stops.length - 1]).horizontal.value / world.game.blockLength().value;
                        ahead = walk.nameOf(world.targetMaterial());
                        world.look(climb.waypointTo(world, path.upperOut).yaw, degrees(30));
                        above = walk.nameOf(world.targetMaterial());
                        world.look(climb.waypointTo(world, path.upperOut).yaw, degrees(-30));
                        below = walk.nameOf(world.targetMaterial());
                        onGround = world.isOnGround();
                        world.press(2, Key.forward);
                        rise = climb.waypointTo(world, stops.ptr[stops.length - 1]).horizontal.value / world.game.blockLength().value;
                    }
                }
                foreach (index; 0 .. stops.length / 2) {
                    Position held = stops.ptr[index];
                    stops.ptr[index] = stops.ptr[stops.length - 1 - index];
                    stops.ptr[stops.length - 1 - index] = held;
                }
                world.game.placeAt(stops.ptr[0], world.game.bodyExtent() + world.game.blockLength() * 2);
                world.wait(walk.SETTLE_SECONDS);
                if (walksThrough(world, stops.slice())) {
                    back += 1;
                    world.look(climb.waypointTo(world, path.lowerOut).yaw, degrees(0));
                    world.press(1, Key.forward);
                    if (climb.waypointTo(world, stops.ptr[stops.length - 1]).horizontal.value > FLIGHT_DOORSTEP * world.game.blockLength().value) {
                        open += 1;
                    } else {
                        shortDoor = flights;
                        shortBy = climb.waypointTo(world, stops.ptr[stops.length - 1]).horizontal.value / world.game.blockLength().value;
                        ahead = walk.nameOf(world.targetMaterial());
                        world.look(climb.waypointTo(world, path.upperOut).yaw, degrees(30));
                        above = walk.nameOf(world.targetMaterial());
                        world.look(climb.waypointTo(world, path.upperOut).yaw, degrees(-30));
                        below = walk.nameOf(world.targetMaterial());
                        onGround = world.isOnGround();
                    }
                }
            }
            stops.release();
        }
    }
    world.claim(Topic.structures, "Every straight flight near the start of Worlds is walked from its lower door to its upper one and back, and each door lets the body out onto its ground.", flights >= LEAST_WORLDS_FLIGHTS && walked == flights && back == flights && open == 2 * flights, Measure.of("flights", flights), Measure.of("walked up", walked), Measure.of("walked down", back), Measure.of("doors walked out of", open), Measure.of("short door", shortDoor), Measure.of("short by", shortBy), Measure.of("ahead", ahead), Measure.of("above", above), Measure.of("below", below), Measure.of("on ground", onGround), Measure.of("rise", rise), Measure.of("climbed", climbed), Measure.of("quarter", quarter), Measure.of("profile", profile[]), Measure.of("bump", bump), Measure.of("stood", stoodAt), Measure.of("step away", stepAway), Measure.of("step rise", stepRise), Measure.of("t0", tracked[0]), Measure.of("c0", tracked[1]), Measure.of("t1", tracked[2]), Measure.of("c1", tracked[3]), Measure.of("t2", tracked[4]), Measure.of("c2", tracked[5]), Measure.of("t3", tracked[6]), Measure.of("c3", tracked[7]));
}

struct PlannedReach {
    uint reached;
    uint asking;
    uint unknowing;
    uint rooted;
    float farthest = 0;
    float highest = 0;
    uint rise;

    void miss(ref Script world, uint slot, HorosphereId ground) {
        Graph* graph = &world.game.world.graph;
        bool known = false;
        foreach (near; graph.view.ensureHorospheresAt(slot)) {
            if (near.horosphere == ground) {
                known = true;
                farthest = higherOf(farthest, columnDistanceOf(near, Point!float.origin()));
                highest = higherOf(highest, near.plane.height);
            }
        }
        if (!known) {
            unknowing += 1;
            const(Horosphere)* risen = &graph.horospheres.horosphere(ground);
            Array!Face path = graph.view.pathBetween(risen.footNode, slot);
            HorosphereRef near = HorosphereRef(risen.plane.carriedAlong(path.slice()), risen.column.carriedAlong(path.slice()), ground);
            path.release();
            farthest = higherOf(farthest, columnDistanceOf(near, Point!float.origin()));
            highest = higherOf(highest, near.plane.height);
        }
        rise = graph.horospheres.horosphere(ground).edges;
    }
}

bool isPlanning(ref Script world, uint slot, TileKey wanted) {
    Graph* graph = &world.game.world.graph;
    bool asks = false;
    void collectAsked(TileKey key, SiteFrame site, HorosphereId over, int segment, TileSpan span) {
        asks = asks || key == wanted;
    }
    visitTilesAt!collectAsked(graph.view, *tileCallsOf(*graph), slot);
    return asks;
}

PlannedReach tileStrokeReach(ref Script world) {
    Graph* graph = &world.game.world.graph;
    PlannedReach found;
    StrokeWalk walker;
    Array!StrokeReached reached;
    Array!NodeId nodes;
    foreach (ref record; graph.structures.blueprint.tiles.slice()) {
        if (record.state == TileState.live) {
            nodes.clear();
            foreach (run; record.painted.strokeRuns.slice()) {
                foreach (ref stroke; record.painted.strokes.ptr[run.first .. run.first + run.count]) {
                    if (stroke.form == StrokeForm.built || stroke.form == StrokeForm.filled || stroke.form == StrokeForm.boxed) {
                        reached.clear();
                        walker.reach(graph.view, graph.slotOf(run.node).value, stroke, reached);
                        foreach (node; reached.slice()) {
                            size_t index = 0;
                            while (index < nodes.length && nodes.ptr[index] != node.node) {
                                index += 1;
                            }
                            if (index == nodes.length) {
                                nodes.append(node.node);
                            }
                        }
                    }
                }
            }
            foreach (node; nodes.slice()) {
                uint slot = graph.slotOf(node).value;
                found.reached += 1;
                if (isPlanning(world, slot, TileKey(record.face, record.feature))) {
                    found.asking += 1;
                } else if (record.horosphere == ROOT) {
                    found.rooted += 1;
                } else {
                    found.miss(world, slot, record.horosphere);
                }
            }
        }
    }
    walker.release();
    reached.release();
    nodes.release();
    return found;
}

void straightReach(ref Script world) {
    world.structure(STRAIGHT_SCENE);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    claimPlanned(world, tileStrokeReach(world));
}

enum float STROKE_REACH_RADIUS = 4.5f;

void straightReachWorlds(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    NearbyScratch scratch;
    foreach (node; scratch.collectAll(*graph, Position(graph.idAt(graph.anchorSlot), Position.origin().local), STROKE_REACH_RADIUS)) {
        (*graph).ensureStructureAt(node.slot);
    }
    scratch.release();
    claimPlanned(world, tileStrokeReach(world));
}

void claimPlanned(ref Script world, PlannedReach found) {
    world.claim(Topic.structures, "Every node a straight flight's strokes reach out of its column waits for the tile that draws them: whichever way such a node is come to, it plans that tile before it is built.", found.reached > 0 && found.asking == found.reached, Measure.of("nodes and tiles the strokes reach", found.reached), Measure.of("where the node plans that tile", found.asking), Measure.of("that do not know the ground", found.unknowing), Measure.of("of the root's tiles", found.rooted), Measure.of("farthest of the others from the foot line", found.farthest), Measure.of("highest over the ground", found.highest), Measure.of("edges the ground rose", found.rise));
}
