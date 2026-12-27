module app.caves;

import core.stdc.math : fabsf;
import base.array : Array;
import base.bits : Bits;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.units : Length;
import base.vector3 : Vec3, ZERO_VECTOR;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.graph : Graph;
import common.neighbors : CellHop, hopCell;
import common.node : Chunk, ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.traversal : NearbyNode, NearbyScratch;
import common.worldgen.climatehere : ensureUndersideAt;
import common.worldgen.gravity : isBelowUnderside, nearestGround;
import common.worldgen.horospheres : ROOT;
import common.worldgen.structure : edgeLength, edgeSitesOf, rootedCorner;
import contract.material : Material;
import geometry.honeycomb : CORNER_COUNT, Face, cornerToNode, cubeToNode;
import geometry.lorentz : Motion, Point, Vec4;

enum CaveBand UPPER_CAVES = CaveBand(0.5f, 1.9f);
enum CaveBand DEEP_CAVES = CaveBand(1.9f, 5.2f);
enum uint LEAST_CAVE_CELLS = 64;
enum string DRAIN_WOOD = "base:spruce-planks";

struct CaveCell {
    ChunkSlot chunk;
    Vec3!int cell;
}

struct CaveBand {
    float top;
    float bottom;

    bool isEverywhere() const {
        return top == -float.infinity && bottom == float.infinity;
    }
}

struct CaveCount {
    size_t spaces;
    size_t pockets;
    size_t cells;
    size_t largest;

    double largestShare() const {
        return cast(double) largest / higherOf(cells, cast(size_t) 1);
    }
}

size_t caveIndexOf(ref const Graph graph, CaveCell at) {
    ubyte dimension = graph.layout.dimension;
    return (cast(size_t) at.chunk.slot * CORNER_COUNT + at.chunk.corner) * dimension * dimension * dimension + cellIndex(dimension, at.cell.x, at.cell.y, at.cell.z);
}

bool isCaveAir(ref Graph graph, CaveCell at, CaveBand band) {
    const(Chunk)* chunk = graph.chunks.at(at.chunk);
    if (chunk.state != ChunkState.populated || !graph.nodeAt(at.chunk.slot).hasState) {
        return false;
    } else if (chunk.voxels.at(cellIndex(graph.layout.dimension, at.cell.x, at.cell.y, at.cell.z)) != Material.none) {
        return false;
    } else {
        Vec3!float cube = graph.layout.cellCenter(at.cell);
        Point!float inNode = (at.chunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
        float depth = -graph.stateAt(at.chunk.slot).surface.distanceTo(inNode);
        return depth > band.top && depth < band.bottom && !graph.isBelowUnderside(Position(graph.idAt(at.chunk.slot), Motion!float.shiftTo(inNode)));
    }
}

Maybe!CaveCell caveStep(ref Graph graph, CaveCell at, size_t axis, int step) {
    Vec3!int moved = at.cell;
    moved[axis] += step;
    if (moved[axis] >= 0 && moved[axis] < graph.layout.dimension) {
        return Maybe!CaveCell.of(CaveCell(at.chunk, moved));
    } else {
        CellHop hop = graph.hopCell(at.chunk, moved, axis);
        if (hop.isPopulated) {
            return Maybe!CaveCell.of(CaveCell(hop.chunk.value, hop.cell));
        } else {
            return Maybe!CaveCell.init;
        }
    }
}

size_t fillCave(ref Graph graph, CaveCell first, CaveBand band, ref Bits seen, ref Array!CaveCell queue) {
    queue.clear();
    queue.append(first);
    seen.set(caveIndexOf(graph, first));
    size_t next = 0;
    while (next < queue.length) {
        CaveCell at = queue.ptr[next];
        next += 1;
        foreach (axis; 0 .. 3) {
            foreach (step; [-1, 1]) {
                Maybe!CaveCell beside = caveStep(graph, at, axis, step);
                if (beside.exists && !seen.has(caveIndexOf(graph, beside.value)) && isCaveAir(graph, beside.value, band)) {
                    seen.set(caveIndexOf(graph, beside.value));
                    queue.append(beside.value);
                }
            }
        }
    }
    return queue.length;
}

enum CaveBand WALKED_CAVES = CaveBand(0.3f, 5.4f);
enum size_t LEAST_WALKED_CELLS = 64;
enum uint MOST_ROOF_CELLS = 32;
enum uint MOST_RAISED_CELLS = 3;
enum float MOUTH_EDGES = 0.45f;
enum uint WAY_DIRECTIONS = 6;
enum uint GROUND_HEADINGS = 4;
enum float MOST_JUMP = 0.085f;
enum float SCORED_REACH = 1.6f;

struct Heading {
    size_t axis;
    int sign;
}

immutable Heading[WAY_DIRECTIONS] HEADINGS_OF_CELL = [Heading(0, -1), Heading(0, 1), Heading(1, -1), Heading(1, 1), Heading(2, -1), Heading(2, 1)];

float cellDepth(ref Graph graph, CaveCell at, Vec3!int cell) {
    Vec3!float cube = graph.layout.cellCenter(cell);
    Point!float inNode = (at.chunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
    return -graph.stateAt(at.chunk.slot).surface.distanceTo(inNode);
}

float depthUnderNearest(ref Graph graph, CaveCell at, Vec3!int cell) {
    Vec3!float cube = graph.layout.cellCenter(cell);
    Point!float inNode = (at.chunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
    return -graph.nearestGround(at.chunk.slot, inNode).altitude;
}

Heading downAt(ref Graph graph, CaveCell at) {
    Heading deepest = HEADINGS_OF_CELL[0];
    float most = -float.infinity;
    float sign = graph.horospheres.gravitySign();
    foreach (heading; HEADINGS_OF_CELL) {
        Vec3!int moved = at.cell;
        moved[heading.axis] += heading.sign;
        float depth = sign * depthUnderNearest(graph, at, moved);
        if (depth > most) {
            most = depth;
            deepest = heading;
        }
    }
    return deepest;
}

bool isLoadedCell(ref const Graph graph, CaveCell at) {
    return graph.chunks.at(at.chunk).state == ChunkState.populated && graph.nodeAt(at.chunk.slot).hasState;
}

bool isOpenCell(ref const Graph graph, CaveCell at) {
    return isLoadedCell(graph, at) && graph.chunks.at(at.chunk).voxels.at(cellIndex(graph.layout.dimension, at.cell.x, at.cell.y, at.cell.z)) == Material.none;
}

bool isSolidCell(ref const Graph graph, CaveCell at) {
    return isLoadedCell(graph, at) && !isOpenCell(graph, at);
}

Maybe!CaveCell stepped(ref Graph graph, CaveCell at, Heading heading) {
    return caveStep(graph, at, heading.axis, heading.sign);
}

Maybe!CaveCell overOf(ref Graph graph, CaveCell at) {
    Heading down = downAt(graph, at);
    return stepped(graph, at, Heading(down.axis, -down.sign));
}

Maybe!CaveCell underOf(ref Graph graph, CaveCell at) {
    return stepped(graph, at, downAt(graph, at));
}

bool isStandable(ref Graph graph, CaveCell at) {
    if (!isOpenCell(graph, at)) {
        return false;
    } else {
        Maybe!CaveCell below = underOf(graph, at);
        Maybe!CaveCell above = overOf(graph, at);
        return below.exists && isSolidCell(graph, below.value) && above.exists && isOpenCell(graph, above.value);
    }
}

bool isRoofed(ref Graph graph, CaveCell at) {
    CaveCell here = at;
    uint climbed = 0;
    while (climbed < MOST_ROOF_CELLS && isOpenCell(graph, here)) {
        Maybe!CaveCell above = overOf(graph, here);
        if (above.exists) {
            here = above.value;
            climbed += 1;
        } else {
            climbed = MOST_ROOF_CELLS;
        }
    }
    return isSolidCell(graph, here);
}

bool isWithinBand(ref Graph graph, CaveCell at, CaveBand units) {
    float depth = cellDepth(graph, at, at.cell);
    if (units.isEverywhere) {
        return true;
    } else if (!(depth > units.top && depth < units.bottom)) {
        return false;
    } else {
        Vec3!float cube = graph.layout.cellCenter(at.cell);
        Point!float inNode = (at.chunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
        return !graph.isBelowUnderside(Position(graph.idAt(at.chunk.slot), Motion!float.shiftTo(inNode)));
    }
}

Maybe!CaveCell walkedTo(ref Graph graph, CaveCell from, Heading heading) {
    Maybe!CaveCell beside = stepped(graph, from, heading);
    if (!beside.exists || !isLoadedCell(graph, beside.value)) {
        return Maybe!CaveCell.init;
    } else if (isStandable(graph, beside.value)) {
        return beside;
    } else if (isSolidCell(graph, beside.value)) {
        Maybe!CaveCell up = overOf(graph, beside.value);
        if (up.exists && isSolidCell(graph, up.value)) {
            up = overOf(graph, up.value);
        }
        if (up.exists && isStandable(graph, up.value) && isWithinJump(graph, from, up.value)) {
            return up;
        } else {
            return Maybe!CaveCell.init;
        }
    } else {
        Maybe!CaveCell down = underOf(graph, beside.value);
        if (down.exists && isOpenCell(graph, down.value) && !isStandable(graph, down.value)) {
            down = underOf(graph, down.value);
        }
        if (down.exists && isStandable(graph, down.value) && isWithinJump(graph, from, down.value)) {
            return down;
        } else {
            return Maybe!CaveCell.init;
        }
    }
}

bool isWithinJump(ref Graph graph, CaveCell from, CaveCell to) {
    return fabsf(depthUnderNearest(graph, from, from.cell) - depthUnderNearest(graph, to, to.cell)) < MOST_JUMP;
}

struct Walked {
    CaveCell cell;
    uint from;
}

struct WalkSpread {
    Array!Walked cells;
    size_t deepest;
    size_t mouths;
    float deepestDepth = 0;

    void release() {
        cells.release();
    }
}

enum Ledges : ubyte {
    taken,
    avoided,
}

bool isBroad(ref Graph graph, CaveCell at) {
    Heading down = downAt(graph, at);
    uint open = 0;
    foreach (heading; HEADINGS_OF_CELL) {
        if (heading.axis != down.axis && walkedTo(graph, at, heading).exists) {
            open += 1;
        }
    }
    return open == GROUND_HEADINGS;
}

bool isTaken(ref Graph graph, CaveCell at, Ledges ledges) {
    final switch (ledges) {
        case Ledges.taken:
            return true;
        case Ledges.avoided:
            return isBroad(graph, at);
    }
}

void spreadWalk(ref Graph graph, CaveCell first, CaveBand units, Ledges ledges, ref Bits seen, ref WalkSpread spread) {
    float edge = edgeLength(graph.layout).value;
    spread.cells.clear();
    spread.cells.append(Walked(first, 0));
    spread.deepest = 0;
    spread.mouths = 0;
    spread.deepestDepth = cellDepth(graph, first, first.cell);
    seen.set(caveIndexOf(graph, first));
    size_t next = 0;
    while (next < spread.cells.length) {
        CaveCell at = spread.cells.ptr[next].cell;
        float depth = cellDepth(graph, at, at.cell);
        if (depth > spread.deepestDepth) {
            spread.deepestDepth = depth;
            spread.deepest = next;
        }
        if (depth < MOUTH_EDGES * edge) {
            spread.mouths += 1;
        }
        Heading down = downAt(graph, at);
        foreach (heading; HEADINGS_OF_CELL) {
            if (heading.axis != down.axis) {
                Maybe!CaveCell to = walkedTo(graph, at, heading);
                if (to.exists && !seen.has(caveIndexOf(graph, to.value)) && isWithinBand(graph, to.value, units) && isTaken(graph, to.value, ledges)) {
                    seen.set(caveIndexOf(graph, to.value));
                    spread.cells.append(Walked(to.value, cast(uint) next));
                }
            }
        }
        next += 1;
    }
}

Position cellFloor(ref Graph graph, CaveCell at) {
    Heading down = downAt(graph, at);
    Vec3!int under = at.cell;
    under[down.axis] += down.sign;
    Vec3!float here = graph.layout.cellCenter(at.cell);
    Vec3!float below = graph.layout.cellCenter(under);
    Point!float inNode = (at.chunk.corner.cubeToNode * Vec4!float([(here.x + below.x) / 2, (here.y + below.y) / 2, (here.z + below.z) / 2, 1])).toPoint();
    return Position(graph.idAt(at.chunk.slot), Motion!float.shiftTo(inNode));
}

struct CellHolding {
    Maybe!CaveCell found;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        if (!found.exists && graph.chunks.at(slot).state == ChunkState.populated) {
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        if (!found.exists && !(frame.cell(graph.layout, slot.corner, Vec3!int(x, y, z)).distanceTo(ZERO_VECTOR) > 0)) {
                            found = Maybe!CaveCell.of(CaveCell(slot, Vec3!int(x, y, z)));
                        }
                    }
                }
            }
        }
    }
}

Maybe!CaveCell standingUnder(ref Graph graph, Position at) {
    CellHolding probe;
    visitCells(graph, at, Length(0), probe);
    if (!probe.found.exists) {
        return Maybe!CaveCell.init;
    } else {
        CaveCell here = probe.found.value;
        uint raised = 0;
        while (raised < MOST_RAISED_CELLS && isSolidCell(graph, here)) {
            Maybe!CaveCell above = overOf(graph, here);
            if (above.exists) {
                here = above.value;
                raised += 1;
            } else {
                raised = MOST_RAISED_CELLS;
            }
        }
        uint dropped = 0;
        while (dropped < MOST_ROOF_CELLS && isOpenCell(graph, here) && !isStandable(graph, here)) {
            Maybe!CaveCell below = underOf(graph, here);
            if (below.exists) {
                here = below.value;
                dropped += 1;
            } else {
                dropped = MOST_ROOF_CELLS;
            }
        }
        if (isStandable(graph, here)) {
            return Maybe!CaveCell.of(here);
        } else {
            return Maybe!CaveCell.init;
        }
    }
}

struct WalkReach {
    size_t cells;
    size_t scored;
    float deepest = 0;
}

WalkReach walkFrom(ref Graph graph, CaveCell first, CaveBand edges, Ledges ledges, ref WalkSpread spread) {
    ubyte dimension = graph.layout.dimension;
    Bits seen;
    seen.cover(cast(size_t) graph.slotCount * CORNER_COUNT * dimension * dimension * dimension);
    spreadWalk(graph, first, graph.inUnits(edges), ledges, seen, spread);
    seen.release();
    Bits inner = graph.scoredNodes();
    size_t scored = scoredIn(inner, spread);
    inner.release();
    return WalkReach(spread.cells.length, scored, spread.deepestDepth / edgeLength(graph.layout).value);
}

enum float AT_VERTEX = 0.3f;

enum float LEVEL_HALF = 0.5f;

struct VertexCount {
    size_t footed;
    size_t reached;
    size_t levelFooted;
    size_t levelReached;
    size_t besideFooted;
    size_t besideReached;

    double levelShare() const {
        return cast(double) levelReached / higherOf(levelFooted, cast(size_t) 1);
    }

    double besideShare() const {
        return cast(double) besideReached / higherOf(besideFooted, cast(size_t) 1);
    }
}

bool isAtVertex(ref const Graph graph, CaveCell at) {
    Vec3!float cube = graph.layout.cellCenter(at.cell);
    Point!float inNode = (at.chunk.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
    return inNode.distance(at.chunk.corner.cornerToNode * Point!float.origin()) < AT_VERTEX;
}

size_t vertexKeyOf(ref Graph graph, ChunkSlot chunk) {
    return cast(size_t) graph.view.rootedCorner(chunk.slot, chunk.corner).key.slot * CORNER_COUNT + chunk.corner;
}

VertexCount countVertices(ref Graph graph, ref const WalkSpread spread) {
    Bits inner = graph.scoredNodes();
    Bits footed;
    Bits reached;
    footed.cover(cast(size_t) graph.slotCount * CORNER_COUNT);
    reached.cover(cast(size_t) graph.slotCount * CORNER_COUNT);
    ubyte dimension = graph.layout.dimension;
    VertexCount count;
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        ChunkSlot slot = ChunkSlot.fromIndex(index);
        if (graph.chunks.at(slot).state == ChunkState.populated && inner.has(slot.slot) && !graph.chunks.at(slot).voxels.isUniform()) {
            size_t key = graph.vertexKeyOf(slot);
            foreach (x; 0 .. dimension) {
                foreach (y; 0 .. dimension) {
                    foreach (z; 0 .. dimension) {
                        CaveCell at = CaveCell(slot, Vec3!int(x, y, z));
                        if (!footed.has(key) && graph.isAtVertex(at) && isStandable(graph, at)) {
                            footed.set(key);
                            count.footed += 1;
                        }
                    }
                }
            }
        }
    }
    foreach (ref walked; spread.cells.slice()) {
        if (graph.isAtVertex(walked.cell)) {
            size_t key = graph.vertexKeyOf(walked.cell.chunk);
            if (footed.has(key) && !reached.has(key)) {
                reached.set(key);
                count.reached += 1;
            }
        }
    }
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        if (footed.has(index)) {
            ChunkSlot slot = ChunkSlot.fromIndex(index);
            float levels = fabsf(graph.stateAt(slot.slot).surface.distanceTo(slot.corner.cornerToNode * Point!float.origin())) / edgeLength(graph.layout).value;
            if (levels < LEVEL_HALF) {
                count.levelFooted += 1;
                count.levelReached += reached.has(index);
            } else if (levels < 1 + LEVEL_HALF) {
                count.besideFooted += 1;
                count.besideReached += reached.has(index);
            }
        }
    }
    inner.release();
    footed.release();
    reached.release();
    return count;
}

struct WalkCount {
    size_t spaces;
    size_t cells;
    size_t largest;
    size_t second;
    size_t largestAtMouth;
    float largestDeepest = 0;

    double largestShare() const {
        return cast(double) largest / higherOf(cells, cast(size_t) 1);
    }
}

CaveBand inUnits(ref const Graph graph, CaveBand edges) {
    float edge = edgeLength(graph.layout).value;
    return CaveBand(edges.top * edge, edges.bottom * edge);
}

Bits scoredNodes(ref Graph graph) {
    Bits inner;
    NearbyScratch scratch;
    NearbyNode[] found = scratch.collectAll(graph, Position.origin(), SCORED_REACH);
    inner.cover(graph.slotCount);
    foreach (nearby; found) {
        inner.set(nearby.slot);
    }
    scratch.release();
    return inner;
}

size_t scoredIn(ref const Bits inner, ref const WalkSpread spread) {
    size_t scored = 0;
    foreach (ref walked; spread.cells.slice()) {
        if (inner.has(walked.cell.chunk.slot)) {
            scored += 1;
        }
    }
    return scored;
}

enum Cover : ubyte {
    roofed,
    any,
}

bool isCovered(ref Graph graph, CaveCell at, Cover wanted) {
    final switch (wanted) {
        case Cover.roofed:
            return isRoofed(graph, at);
        case Cover.any:
            return true;
    }
}

WalkCount countWalks(ref Graph graph, CaveBand edges, Cover cover) {
    Bits inner = graph.scoredNodes();
    ubyte dimension = graph.layout.dimension;
    float edge = edgeLength(graph.layout).value;
    CaveBand band = graph.inUnits(edges);
    Bits seen;
    seen.cover(cast(size_t) graph.slotCount * CORNER_COUNT * dimension * dimension * dimension);
    WalkSpread spread;
    WalkCount count;
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        ChunkSlot slot = ChunkSlot.fromIndex(index);
        if (graph.chunks.at(slot).state == ChunkState.populated && graph.nodeAt(slot.slot).hasState && !graph.chunks.at(slot).voxels.isUniform()) {
            foreach (x; 0 .. dimension) {
                foreach (y; 0 .. dimension) {
                    foreach (z; 0 .. dimension) {
                        CaveCell at = CaveCell(slot, Vec3!int(x, y, z));
                        if (!seen.has(caveIndexOf(graph, at)) && isOpenCell(graph, at) && isWithinBand(graph, at, band) && isStandable(graph, at) && isCovered(graph, at, cover)) {
                            spreadWalk(graph, at, band, Ledges.taken, seen, spread);
                            size_t size = scoredIn(inner, spread);
                            if (size >= LEAST_WALKED_CELLS) {
                                count.spaces += 1;
                                count.cells += size;
                                if (size > count.largest) {
                                    count.second = count.largest;
                                    count.largest = size;
                                    count.largestAtMouth = spread.mouths;
                                    count.largestDeepest = spread.deepestDepth / edge;
                                } else if (size > count.second) {
                                    count.second = size;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    spread.release();
    seen.release();
    inner.release();
    return count;
}

enum uint DRAIN_DEPTH_BINS = 8;
enum float VERTICAL_SHARE = 0.02f;
enum float KEPT_MARGIN_EDGES = 0.5f;
enum float WOOD_DEPTH_EDGES = 1.5f;

struct DrainCount {
    size_t[DRAIN_DEPTH_BINS] vertical;
    size_t[DRAIN_DEPTH_BINS] straddling;
}

DrainCount countDrainEdges(ref Graph graph) {
    float edge = edgeLength(graph.layout).value;
    DrainCount count;
    foreach (slot; 0 .. graph.slotCount) {
        if (graph.nodeAt(slot).hasState) {
            foreach (site; graph.view.edgeSitesOf(slot)) {
                Point!float near = site.corner.cornerToNode * Point!float.origin();
                Point!float far = site.nextCorner().cornerToNode * Point!float.origin();
                float nearDepth = -graph.stateAt(slot).surface.distanceTo(near);
                float farDepth = -graph.stateAt(slot).surface.distanceTo(far);
                float rise = nearDepth - farDepth;
                if (rise < 0) {
                    rise = -rise;
                }
                if (rise > (1 - VERTICAL_SHARE) * edge && rise < (1 + VERTICAL_SHARE) * edge) {
                    Point!float upper = near;
                    float upperDepth = nearDepth;
                    float lowerDepth = farDepth;
                    if (farDepth < nearDepth) {
                        upper = far;
                        upperDepth = farDepth;
                        lowerDepth = nearDepth;
                    }
                    if (upperDepth > 0) {
                        uint bin = cast(uint)(upperDepth / edge);
                        if (bin >= DRAIN_DEPTH_BINS) {
                            bin = DRAIN_DEPTH_BINS - 1;
                        }
                        count.vertical[bin] += 1;
                        float underside = graph.view.ensureUndersideAt(ROOT, Position(graph.idAt(slot), Motion!float.shiftTo(upper)));
                        if (upperDepth <= underside - KEPT_MARGIN_EDGES * edge && lowerDepth > underside) {
                            count.straddling[bin] += 1;
                        }
                    }
                }
            }
        }
    }
    return count;
}

struct UndersideCount {
    size_t open;
    size_t wanted;
}

UndersideCount countBelowUnderside(ref Graph graph, Material wanted) {
    ubyte dimension = graph.layout.dimension;
    float edge = edgeLength(graph.layout).value;
    UndersideCount count;
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        ChunkSlot slot = ChunkSlot.fromIndex(index);
        if (graph.chunks.at(slot).state == ChunkState.populated && graph.nodeAt(slot.slot).hasState) {
            foreach (x; 0 .. dimension) {
                foreach (y; 0 .. dimension) {
                    foreach (z; 0 .. dimension) {
                        Material held = graph.chunks.at(slot).voxels.at(cellIndex(dimension, x, y, z));
                        if (held == Material.none || held == wanted) {
                            Vec3!float cube = graph.layout.cellCenter(Vec3!int(x, y, z));
                            Point!float inNode = (slot.corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
                            float depth = -graph.stateAt(slot.slot).surface.distanceTo(inNode);
                            if (held == wanted && depth > WOOD_DEPTH_EDGES * edge) {
                                count.wanted += 1;
                            } else if (held == Material.none && graph.isBelowUnderside(Position(graph.idAt(slot.slot), Motion!float.shiftTo(inNode)))) {
                                count.open += 1;
                            }
                        }
                    }
                }
            }
        }
    }
    return count;
}

CaveCount countCaves(ref Graph graph, CaveBand edges) {
    ubyte dimension = graph.layout.dimension;
    float edge = edgeLength(graph.layout).value;
    CaveBand band = CaveBand(edges.top * edge, edges.bottom * edge);
    Bits seen;
    seen.cover(cast(size_t) graph.slotCount * CORNER_COUNT * dimension * dimension * dimension);
    Array!CaveCell queue;
    CaveCount count;
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        ChunkSlot slot = ChunkSlot.fromIndex(index);
        if (graph.chunks.at(slot).state == ChunkState.populated && !graph.chunks.at(slot).voxels.isUniform()) {
            foreach (x; 0 .. dimension) {
                foreach (y; 0 .. dimension) {
                    foreach (z; 0 .. dimension) {
                        CaveCell at = CaveCell(slot, Vec3!int(x, y, z));
                        if (!seen.has(caveIndexOf(graph, at)) && isCaveAir(graph, at, band)) {
                            size_t size = fillCave(graph, at, band, seen, queue);
                            if (size >= LEAST_CAVE_CELLS) {
                                count.spaces += 1;
                                count.cells += size;
                                count.largest = higherOf(count.largest, size);
                            } else {
                                count.pockets += 1;
                            }
                        }
                    }
                }
            }
        }
    }
    queue.release();
    seen.release();
    return count;
}
