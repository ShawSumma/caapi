module check.straight;

import core.stdc.math : asinh, cosh, fabs, sinh;
import check.claims : Measure, Topic, claim;
import climb = check.climb;
import check.scenes : Stairs;
import check.script : Script, degrees;
import walk = check.walk : apartOn;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, dot, magnitude, minus, plus, scaled;
import client.growing : tileCallsOf;
import client.tilepaint : TileSpan, visitTilesAt;
import common.character.controller : movedBy;
import common.graph : Graph, NodeId;
import common.material : Material, has;
import common.node : ChunkSlot;
import common.position : Position;
import common.traversal : NearbyScratch;
import common.worldgen.blueprint : Blueprint, Brush, LineRun, LineSpec, Paint, PaintOwner, Painted, TileRecord, TileState;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : CornerKey, Horosphere, HorosphereId, HorosphereRef, ROOT, columnDistanceOf, ensureHorospheresAt;
import common.worldgen.site : Cover;
import common.worldgen.store : TileKey, isCrownFeature;
import common.worldgen.strokes : Stroke, StrokeForm, StrokeReached, StrokeWalk;
import common.worldgen.structure : ColumnChunk, SiteFrame, forwarded, isOnTouch, nodeToNode, pathBetween;
import common.worldgen.tags : KindTag;
import geometry.cube : Cell;
import geometry.honeycomb : Face;
import geometry.lorentz : Moved = Motion, Point, Vec4;
import plugins.connector.flight : BAND_THICK, FLOOR_DOWN, FLOOR_LEVEL, FLOOR_RADIUS;
import plugins.connector.settings : Routing, Style;
import plugins.controls.keys : Key;
import plugins.grounds.tags : WILD;
import plugins.mining.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.session.game : RouteWaypoint;

enum double FLIGHT_DOORSTEP = 4;
enum float FLIGHT_STOP_LIFT = 1;
enum double FLIGHT_BOX_OVERLAP = 0.5;
enum uint LEAST_WORLDS_FLIGHTS = 1;
enum double DOOR_SECONDS = 2;

struct FloorBox {
    NodeId node;
    Stroke stroke;
    float back = 0;
    float ahead = 0;

    float inner() const {
        return stroke.length - back - ahead;
    }
}

bool isDeepTo(ref const Stroke stroke, double down) {
    double bottom = asinh(stroke.sinhBox[0]);
    double top = asinh(stroke.sinhBox[1]);
    return top < 0 && fabs(bottom * FLOOR_LEVEL - top * down) < fabs(top) / 2;
}

bool isFloorDeep(ref const Stroke stroke) {
    return isDeepTo(stroke, FLOOR_DOWN + FLOOR_RADIUS) || isDeepTo(stroke, FLOOR_LEVEL + BAND_THICK);
}

bool isFloorBox(ref const Stroke stroke) {
    return stroke.form == StrokeForm.boxed && stroke.material != Material.none && isFloorDeep(stroke) && stroke.sinhBox[2] < 0 && stroke.sinhBox[3] > 0;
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
    const(Painted)* painted = &world.game.world.graph.structures.blueprint.tiles[tile].painted;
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

bool isLaidForm(StrokeForm form) {
    return form == StrokeForm.built || form == StrokeForm.boxed;
}

bool isSweepTile(ref const TileRecord record) {
    return !record.isDropped && !isCrownFeature(record.feature) && record.painted.strokes.length > 0 && record.horosphere != ROOT && isLaidForm(record.painted.strokes.ptr[record.painted.strokes.length - 1].form);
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

size_t stopsWalked(ref Script world, const(Position)[] stops) {
    size_t reached = climb.followPath(world, stops, climb.Ledges.walked);
    if (reached < stops.length) {
        world.wait(walk.SETTLE_SECONDS);
        RouteWaypoint over = climb.waypointTo(world, stops[reached]);
        if (world.isOnGround() && over.horizontal.value < climb.PASSED_DISTANCE && fabs(over.rise.value) < world.game.character.height.value) {
            reached += 1 + climb.followPath(world, stops[reached + 1 .. $], climb.Ledges.walked);
        }
    }
    return reached;
}

bool isUnderWater(ref const Script world) {
    Maybe!BlockSpot spot = spotAt(world.game, world.game.world.cameraPosition);
    if (spot.exists) {
        const(Graph)* graph = &world.game.world.graph;
        return graph.materials.clear.has(graph.chunks.at(ChunkSlot(graph.slotOf(spot.value.chunk.node).value, spot.value.chunk.corner)).voxels.at(spot.value.cell));
    } else {
        return false;
    }
}

void straightWorlds(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    structureNearStart(world);
    uint flights = 0;
    uint walked = 0;
    uint back = 0;
    uint open = 0;
    uint sunk = 0;
    uint shortDoor = 0;
    float shortBy = 0;
    uint stuckFlight = 0;
    size_t stuckStop = 0;
    size_t stuckOf = 0;
    float stuckAway = 0;
    float stuckRise = 0;
    const(char)[] stuckOn = "nothing";
    const(char)[] stuckFacing = "nothing";
    void noteStuck(size_t reached, const(Position)[] stops) {
        stuckOn = walk.nameOf(world, walk.lookBelow(world));
        stuckFacing = walk.nameOf(world, world.targetMaterial());
        RouteWaypoint missed = climb.waypointTo(world, stops[reached]);
        stuckFlight = flights;
        stuckStop = reached;
        stuckOf = stops.length;
        stuckAway = missed.horizontal.value / world.game.blockLength().value;
        stuckRise = missed.rise.value / world.game.blockLength().value;
    }
    uint tiles = cast(uint) graph.structures.blueprint.tiles.length;
    foreach (tile; 0 .. tiles) {
        if (!world.isFailed && isSweepTile(graph.structures.blueprint.tiles[tile])) {
            SweepPath path = flightPath(world, tile);
            Array!Position stops = path.stops;
            if (stops.length >= LEAST_SWEEP_STOPS) {
                flights += 1;
                world.game.placeAt(stops.ptr[0], world.game.bodyExtent() + world.game.blockLength() * 2);
                world.wait(walk.SETTLE_SECONDS);
                size_t up = stopsWalked(world, stops.slice());
                if (up < stops.length) {
                    noteStuck(up, stops.slice());
                } else {
                    walked += 1;
                    world.wait(walk.SETTLE_SECONDS);
                    world.look(climb.waypointTo(world, path.upperOut).yaw, degrees(0));
                    world.press(DOOR_SECONDS, Key.forward);
                    if (isUnderWater(world)) {
                        sunk += 1;
                    }
                    if (climb.waypointTo(world, stops.ptr[stops.length - 1]).horizontal.value > FLIGHT_DOORSTEP * world.game.blockLength().value) {
                        open += 1;
                    } else {
                        shortDoor = 100 + flights;
                        shortBy = climb.waypointTo(world, stops.ptr[stops.length - 1]).horizontal.value / world.game.blockLength().value;
                    }
                }
                foreach (index; 0 .. stops.length / 2) {
                    Position held = stops.ptr[index];
                    stops.ptr[index] = stops.ptr[stops.length - 1 - index];
                    stops.ptr[stops.length - 1 - index] = held;
                }
                world.game.placeAt(stops.ptr[0], world.game.bodyExtent() + world.game.blockLength() * 2);
                world.wait(walk.SETTLE_SECONDS);
                size_t down = stopsWalked(world, stops.slice());
                if (down < stops.length) {
                    noteStuck(down, stops.slice());
                } else {
                    back += 1;
                    world.look(climb.waypointTo(world, path.lowerOut).yaw, degrees(0));
                    world.press(DOOR_SECONDS, Key.forward);
                    if (isUnderWater(world)) {
                        sunk += 1;
                    }
                    if (climb.waypointTo(world, stops.ptr[stops.length - 1]).horizontal.value > FLIGHT_DOORSTEP * world.game.blockLength().value) {
                        open += 1;
                    } else {
                        shortDoor = flights;
                        shortBy = climb.waypointTo(world, stops.ptr[stops.length - 1]).horizontal.value / world.game.blockLength().value;
                    }
                }
            }
            stops.release();
        }
    }
    world.claim(Topic.structures, "Every straight flight near the start of Worlds is walked from its lower door to its upper one and back, and each door lets the body out onto dry ground.", flights >= LEAST_WORLDS_FLIGHTS && walked == flights && back == flights && open == 2 * flights && sunk == 0, Measure.of("flights", flights), Measure.of("walked up", walked), Measure.of("walked down", back), Measure.of("doors walked out of", open), Measure.of("doors under water", sunk), Measure.of("short door", shortDoor), Measure.of("short by", shortBy), Measure.of("stuck flight", stuckFlight), Measure.of("stuck before stop", stuckStop), Measure.of("of stops", stuckOf), Measure.of("blocks away", stuckAway), Measure.of("blocks up", stuckRise), Measure.of("stuck on", stuckOn), Measure.of("facing", stuckFacing));
}

struct Painter {
    PaintOwner owner;
    Material material;
    Vec3!int column;
}

bool isPaintOf(ref const Blueprint blueprint, PaintOwner owner, TileKey tile) {
    return owner.tile.exists && TileKey(blueprint.tiles[owner.tile.value].face, blueprint.tiles[owner.tile.value].feature) == tile;
}

Maybe!Painter otherPainterAt(ref Script world, Position at, TileKey own) {
    world.game.generateWithin(at, Length(0));
    Maybe!BlockSpot spot = spotAt(world.game, at);
    Maybe!Painter found;
    if (spot.exists) {
        const(Graph)* graph = &world.game.world.graph;
        const(Blueprint)* blueprint = &graph.structures.blueprint;
        Cell coords = coordsOfBlock(world.game, spot.value);
        Vec3!int cell = Vec3!int(coords.x, coords.y, coords.z);
        foreach (touch; graph.structures.touchesAt(graph.slotOf(spot.value.chunk.node).value)) {
            LineSpec spec = blueprint.lines[touch.line];
            if (isOnTouch(touch, spec, spot.value.chunk.corner)) {
                Vec3!int column = ColumnChunk.fromTouch(touch, spec, spot.value.chunk.corner, graph.layout.dimension).columnOf(cell);
                foreach (listed; blueprint.runsOn[touch.line].slice()) {
                    if (!isPaintOf(*blueprint, listed.owner, own)) {
                        Maybe!Paint paint = paintOf(blueprint.paintedBy(listed.owner), listed.run, column);
                        if (paint.exists) {
                            found = Maybe!Painter.of(Painter(listed.owner, blueprint.materials.ptr[paint.value.material.value], column));
                        }
                    }
                }
            }
        }
    }
    return found;
}

Maybe!Paint paintOf(ref const Painted painted, uint run, Vec3!int column) {
    LineRun held = painted.runs.ptr[run];
    Maybe!Paint last;
    foreach (index; held.first .. held.first + held.count) {
        Brush brush = painted.brushAt(index);
        if (isBuiltAt(brush, column)) {
            last = Maybe!Paint.of(brush.paint);
        }
    }
    return last;
}

bool isFloored(ref Script world, Position stop) {
    Graph* graph = &world.game.world.graph;
    float lift = world.game.blockLength().value * FLIGHT_STOP_LIFT;
    Position under = (*graph).ensureNormalized((*graph).movedBy(stop, (*graph).ensureGravityAt(stop).up.scaled(-lift)));
    world.game.generateWithin(under, Length(0));
    Maybe!Material held = walk.generatedAt(world, under);
    return held.exists && held.value != Material.none;
}

bool isBuiltAt(Brush brush, Vec3!int column) {
    return brush.paint.cover != Cover.intoSolid && brush.covers(column);
}

struct Flown {
    TileKey tile;
    CornerKey ground;
    SweepPath path;
}

Array!Flown flightsNearStart(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Array!Flown flights;
    uint tiles = cast(uint) graph.structures.blueprint.tiles.length;
    foreach (tile; 0 .. tiles) {
        const(TileRecord)* record = &graph.structures.blueprint.tiles[tile];
        if (isSweepTile(*record)) {
            TileKey key = TileKey(record.face, record.feature);
            CornerKey ground = graph.horospheres.horosphere(record.horosphere).key;
            SweepPath path = flightPath(world, tile);
            if (path.stops.length >= LEAST_SWEEP_STOPS) {
                flights.append(Flown(key, ground, path));
            } else {
                path.release();
            }
        }
    }
    return flights;
}

bool isRainbow(ref const Painted painted, Material band) {
    size_t index = 0;
    while (index < painted.strokes.length && painted.strokes.ptr[index].material != band) {
        index += 1;
    }
    return index < painted.strokes.length;
}

void rainbowWorlds(ref Script world) {
    world.defaultWorld();
    structureNearStart(world);
    uint arched = 0;
    uint rainbows = 0;
    foreach (ref record; world.game.world.graph.structures.blueprint.tiles) {
        if (isSweepTile(record)) {
            arched += 1;
            if (isRainbow(record.painted, world.content.laid.rainbow.bands[0])) {
                rainbows += 1;
            }
        }
    }
    world.claim(Topic.structures, "Some of the arched bridges near the start of Worlds are rainbows.", rainbows > 0 && rainbows < arched, Measure.of("arched bridges", arched), Measure.of("rainbows", rainbows));
}

string groundOf(ref const Graph graph, HorosphereId other, CornerKey flown) {
    if (other == ROOT) {
        return "the root";
    } else {
        const(Horosphere)* ground = &graph.horospheres.horosphere(other);
        if (ground.key == flown) {
            return "the flight's upper ground";
        } else if (ground.parent != ROOT && graph.horospheres.horosphere(ground.parent).key == flown) {
            return "one risen from the flight's upper ground";
        } else {
            return "another";
        }
    }
}

void straightClear(ref Script world) {
    world.defaultWorld();
    structureNearStart(world);
    Graph* graph = &world.game.world.graph;
    uint cut = 0;
    size_t stopsCut = 0;
    size_t firstStop = 0;
    size_t firstOf = 0;
    Maybe!Painter first;
    string firstGround = "none";
    float firstAltitude = 0;
    Array!Flown flown = flightsNearStart(world);
    size_t flights = flown.length;
    foreach (ref flight; flown.slice()) {
        size_t before = stopsCut;
        foreach (index, stop; flight.path.stops.slice()) {
            Maybe!Painter other = otherPainterAt(world, stop, flight.tile);
            if (other.exists && (other.value.material != Material.none || !isFloored(world, stop))) {
                stopsCut += 1;
                if (!first.exists) {
                    first = other;
                    if (other.value.owner.tile.exists) {
                        HorosphereId painted = graph.structures.blueprint.tiles[other.value.owner.tile.value].horosphere;
                        firstGround = groundOf(*graph, painted, flight.ground);
                    }
                    world.game.placeAt(stop, Length(0));
                    firstAltitude = world.altitude().value;
                    firstStop = index;
                    firstOf = flight.path.stops.length;
                }
            }
        }
        if (stopsCut > before) {
            cut += 1;
        }
        flight.path.release();
    }
    flown.release();
    bool placed = first.exists && !first.value.owner.tile.exists;
    const(char)[] firstMaterial = "nothing";
    Vec3!int firstColumn = Vec3!int(0, 0, 0);
    if (first.exists) {
        firstMaterial = walk.nameOf(world, Maybe!Material.of(first.value.material));
        firstColumn = first.value.column;
    }
    world.claim(Topic.structures, "No straight flight near the start of Worlds runs through a building: nothing but the flight itself is built where a body walks along it, and where another place opens there the flight's floor is whole.", flights >= LEAST_WORLDS_FLIGHTS && cut == 0, Measure.of("flights", flights), Measure.of("flights cut", cut), Measure.of("stops inside a building", stopsCut), Measure.of("first at stop", firstStop), Measure.of("of stops", firstOf), Measure.of("in a placed structure", placed), Measure.of("or in a tile of this ground", firstGround), Measure.of("made of", firstMaterial), Measure.of("across", firstColumn.x), Measure.of("aside", firstColumn.y), Measure.of("along", firstColumn.z), Measure.of("this high over the ground", firstAltitude));
}

struct PlannedReach {
    uint reached;
    uint asking;
    uint unknowing;
    uint rooted;
    float farthest = 0;
    float highest = 0;
    uint rise;
    TileKey tile;
    KindTag kind;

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
    foreach (ref record; graph.structures.blueprint.tiles) {
        if (record.state == TileState.live && isSweepTile(record)) {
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
                    found.tile = TileKey(record.face, record.feature);
                    found.kind = graph.horospheres.tagOf(record.horosphere);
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
    world.stairs(Stairs(Style.straight, WILD, WILD, Routing.roundTrip));
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    claimPlanned(world, tileStrokeReach(world));
}

enum float STROKE_REACH_RADIUS = 4.5f;

void straightReachWorlds(ref Script world) {
    world.defaultWorld();
    structureNearStart(world);
    claimPlanned(world, tileStrokeReach(world));
}

void claimPlanned(ref Script world, PlannedReach found) {
    world.claim(Topic.structures, "Every node a straight flight's strokes reach out of its column waits for the tile that draws them: whichever way such a node is come to, it plans that tile before it is built.", found.reached > 0 && found.asking == found.reached, Measure.of("nodes and tiles the strokes reach", found.reached), Measure.of("where the node plans that tile", found.asking), Measure.of("that do not know the ground", found.unknowing), Measure.of("of the root's tiles", found.rooted), Measure.of("farthest of the others from the foot line", found.farthest), Measure.of("highest over the ground", found.highest), Measure.of("edges the ground rose", found.rise), Measure.of("feature of that tile", found.tile.feature), Measure.of("kind of that ground", found.kind.bits));
}
