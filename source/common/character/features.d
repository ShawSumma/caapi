module common.character.features;

import core.math : sqrt;
import core.stdc.math : coshf, fabsf, floorf;
import base.array : Array;
import base.bits : Bits;
import base.maybe : Maybe;
import base.numbers : clamped, higherOf, isNan, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, cross, dot, magnitude, minus, plus, scaled, unit;
import common.chart : Matrix3, gridJacobian, inverted;
import common.detail : DetailSampler;
import common.graph : Graph;
import common.material : Material, MaterialSet, has;
import common.neighbors : Lacking, chunkNeighborSlot, indexIn, isInside, materialNear;
import common.node : Chunk, ChunkLayout, ChunkSlot, ChunkState;
import common.perception : Bend;
import common.position : Position;
import common.traversal : NodeVisit, VisitQueue;
import geometry.cube : Cell, DIRECTIONS, Direction, Sign;
import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, FACE_COUNT, Face, NODE_RADIUS, cubeCenter, cubeToNode, faces, mirror, nodeToCorner;
import geometry.lorentz : Mat4, Motion, Point, Vec4;

enum uint MOST_FEATURE_NODES = 64;
enum int RANGE_MARGIN_CELLS = 1;
enum uint CELL_CORNERS = 8;
enum uint CELL_FACES = 6;
enum uint QUAD_CORNERS = 4;
enum uint VERTEX_MARKS = 4;
enum float LEAST_FACET = 1e-9f;
enum float SAME_DISTANCE = 1e-5f;

struct Quad {
    Vec3!float[QUAD_CORNERS] corners;
    Vec3!float normal;

    float separation(Vec3!float point) const {
        return normal.dot(point.minus(corners[0]));
    }

    bool isAbove(Vec3!float point) const {
        uint index = 0;
        while (index < QUAD_CORNERS && normal.dot(corners[(index + 1) % QUAD_CORNERS].minus(corners[index]).cross(point.minus(corners[index]))) >= 0) {
            index += 1;
        }
        return index == QUAD_CORNERS;
    }

    float distanceTo(Vec3!float point) const {
        Vec3!float projected = point.minus(normal.scaled(separation(point)));
        if (isAbove(projected)) {
            return fabsf(separation(point));
        } else {
            float nearest = segmentDistance(corners[0], corners[1], point);
            foreach (index; 1 .. QUAD_CORNERS) {
                nearest = lowerOf(segmentDistance(corners[index], corners[(index + 1) % QUAD_CORNERS], point), nearest);
            }
            return nearest;
        }
    }
}

struct Box {
    Vec3!float low;
    Vec3!float high;

    static Box around(const(Vec3!float)[] points) {
        Box box = Box(points[0], points[0]);
        foreach (point; points[1 .. $]) {
            foreach (axis; 0 .. 3) {
                box.low[axis] = lowerOf(box.low[axis], point[axis]);
                box.high[axis] = higherOf(box.high[axis], point[axis]);
            }
        }
        return box;
    }

    static Box swept(Vec3!float from, Vec3!float to, float pad) {
        Box box;
        foreach (axis; 0 .. 3) {
            box.low[axis] = lowerOf(from[axis], to[axis]) - pad;
            box.high[axis] = higherOf(from[axis], to[axis]) + pad;
        }
        return box;
    }

    Box joined(Box other) const {
        Box both;
        foreach (axis; 0 .. 3) {
            both.low[axis] = lowerOf(low[axis], other.low[axis]);
            both.high[axis] = higherOf(high[axis], other.high[axis]);
        }
        return both;
    }

    bool overlaps(ref const Box other) const {
        return !(other.high.x < low.x || other.low.x > high.x || other.high.y < low.y || other.low.y > high.y || other.high.z < low.z || other.low.z > high.z);
    }

    bool contains(Vec3!float point) const {
        return !(point.x < low.x || point.x > high.x || point.y < low.y || point.y > high.y || point.z < low.z || point.z > high.z);
    }
}

struct Edge {
    Vec3!float[2] ends;

    Vec3!float start() const {
        return ends[0];
    }

    Vec3!float end() const {
        return ends[1];
    }
}

struct CellFace {
    Quad quad;
    ubyte[QUAD_CORNERS] from;
}

struct Hexahedron {
    Vec3!float[CELL_CORNERS] corners;

    Vec3!float center() const {
        Vec3!float sum = Vec3!float(0, 0, 0);
        foreach (corner; corners) {
            sum = sum.plus(corner);
        }
        return sum.scaled(1.0f / CELL_CORNERS);
    }

    Quad face(size_t axis, int sign) const {
        return sided(axis, sign).quad;
    }

    CellFace sided(size_t axis, int sign) const {
        size_t uAxis = (axis + 1) % 3;
        size_t vAxis = (axis + 2) % 3;
        uint base = sideBit(axis, sign);
        CellFace result;
        result.from = [cast(ubyte) base, cast(ubyte)(base | (1u << uAxis)), cast(ubyte)(base | (1u << uAxis) | (1u << vAxis)), cast(ubyte)(base | (1u << vAxis))];
        foreach (index, from; result.from) {
            result.quad.corners[index] = corners[from];
        }
        Vec3!float normal = unit(result.quad.corners[1].minus(result.quad.corners[0]).cross(result.quad.corners[3].minus(result.quad.corners[0])));
        Vec3!float faceCenter = result.quad.corners[0].plus(result.quad.corners[2]).scaled(0.5f);
        if (normal.dot(faceCenter.minus(center())) < 0) {
            Vec3!float second = result.quad.corners[1];
            result.quad.corners[1] = result.quad.corners[3];
            result.quad.corners[3] = second;
            ubyte swapped = result.from[1];
            result.from[1] = result.from[3];
            result.from[3] = swapped;
            normal = normal.scaled(-1);
        }
        result.quad.normal = normal;
        return result;
    }

    float distanceTo(Vec3!float point) const {
        float nearest = 0;
        uint outside = 0;
        foreach (axis; 0 .. 3) {
            foreach (side; 0 .. 2) {
                Quad candidate = face(axis, sideSign(side));
                if (candidate.separation(point) > 0) {
                    float distance = candidate.distanceTo(point);
                    if (outside == 0) {
                        nearest = distance;
                    }
                    outside += 1;
                    nearest = lowerOf(distance, nearest);
                }
            }
        }
        return nearest;
    }
}

struct Facets {
    Quad[2] quads;
    uint count;

    static Facets of(ref const Quad face) {
        Facets made;
        foreach (turn; 1 .. QUAD_CORNERS - 1) {
            Vec3!float across = face.corners[turn].minus(face.corners[0]).cross(face.corners[turn + 1].minus(face.corners[0]));
            float size = across.magnitude;
            if (size > LEAST_FACET) {
                made.quads[made.count] = Quad([face.corners[0], face.corners[turn], face.corners[turn + 1], face.corners[turn + 1]], across.scaled(1 / size));
                made.count += 1;
            }
        }
        return made;
    }
}

CellFace bentFace(ref const CellFace plain, ref const Hexahedron bent) {
    CellFace made = plain;
    foreach (index, from; plain.from) {
        made.quad.corners[index] = bent.corners[from];
    }
    return made;
}

Hexahedron bentCell(ref DetailSampler shaper, LocalFrame frame, Mat4!float toNode, Vec3!int cell, ref const Bend bend) {
    Hexahedron made;
    foreach (corner; 0 .. CELL_CORNERS) {
        Vec3!int vertex = Vec3!int(cell.x + (corner & 1), cell.y + ((corner >> 1) & 1), cell.z + ((corner >> 2) & 1));
        made.corners[corner] = frame.klein((toNode * shaper.bentCorner(vertex, bend)).toPoint());
    }
    return made;
}

struct LocalFrame {
    Motion!float toBody;

    Vec3!float klein(Point!float point) const {
        Vec4!float local = toBody * point.v;
        return Vec3!float(local.c[0] / local.c[3], local.c[1] / local.c[3], local.c[2] / local.c[3]);
    }

    Hexahedron cell(ref const ChunkLayout layout, Corner corner, Vec3!int cell) const {
        Vec3!float low;
        Vec3!float high;
        foreach (axis; 0 .. 3) {
            low[axis] = layout.gridToCube(cell[axis]);
            high[axis] = layout.gridToCube(cell[axis] + 1);
        }
        return between(corner.cubeToNode, low, high);
    }

    Hexahedron between(Mat4!float toNode, Vec3!float low, Vec3!float high) const {
        Hexahedron result;
        foreach (cellCorner; 0 .. CELL_CORNERS) {
            Vec3!float chunk;
            foreach (axis; 0 .. 3) {
                chunk[axis] = low[axis];
                if (((cellCorner >> axis) & 1) == 1) {
                    chunk[axis] = high[axis];
                }
            }
            result.corners[cellCorner] = klein((toNode * Vec4!float([chunk.x, chunk.y, chunk.z, 1.0f])).toPoint());
        }
        return result;
    }
}

struct ChunkWalls {
    float[ubyte.max + 2] cube;

    static ChunkWalls of(ref const ChunkLayout layout) {
        ChunkWalls walls = void;
        foreach (wall; 0 .. layout.dimension + 1) {
            walls.cube[wall] = layout.gridToCube(wall);
        }
        return walls;
    }

    Vec3!float low(Vec3!int cell) const {
        return Vec3!float(cube[cell.x], cube[cell.y], cube[cell.z]);
    }

    Vec3!float high(Vec3!int cell) const {
        return Vec3!float(cube[cell.x + 1], cube[cell.y + 1], cube[cell.z + 1]);
    }
}

struct CellRange {
    Vec3!int low;
    Vec3!int high;

    bool isEmpty() const {
        return low.x > high.x || low.y > high.y || low.z > high.z;
    }

    bool contains(Vec3!int cell) const {
        return cell.x >= low.x && cell.x <= high.x && cell.y >= low.y && cell.y <= high.y && cell.z >= low.z && cell.z <= high.z;
    }

    bool isTouching(Direction direction, ubyte dimension) const {
        if (direction.sign == Sign.plus) {
            return high[direction.axis] == dimension - 1;
        } else {
            return low[direction.axis] == 0;
        }
    }
}

struct Features {
    Array!Quad quads;
    Array!Box quadBounds;
    Array!Edge edges;
    Array!Box edgeBounds;
    Array!(Vec3!float) corners;
    Bits met;
    MaterialSet solid;
    Bend bend;
    DetailSampler shaper;
    uint unloaded;

    bool isLoaded() const {
        return unloaded == 0;
    }

    bool isBuried(Vec3!float point) const {
        float nearest = float.infinity;
        float facing = 0;
        foreach (ref quad; quads.slice()) {
            float distance = quad.distanceTo(point);
            float separation = quad.separation(point);
            if (distance < nearest - SAME_DISTANCE || (distance < nearest + SAME_DISTANCE && fabsf(separation) > fabsf(facing))) {
                nearest = lowerOf(distance, nearest);
                facing = separation;
            }
        }
        return facing < 0;
    }

    bool isAnyBuried(const(Vec3!float)[] points) const {
        size_t index = 0;
        while (index < points.length && !isBuried(points[index])) {
            index += 1;
        }
        return index < points.length;
    }

    Maybe!float highestGround(Vec3!float up, float low, float high) const {
        Maybe!float found;
        foreach (ref quad; quads.slice()) {
            float rate = quad.normal.dot(up);
            if (rate > 0) {
                float height = quad.normal.dot(quad.corners[0]) / rate;
                if (height >= low && height <= high && (!found.exists || height > found.value) && quad.isAbove(up.scaled(height))) {
                    found = Maybe!float.of(height);
                }
            }
        }
        return found;
    }

    void release() {
        shaper.release();
        quads.release();
        quadBounds.release();
        edges.release();
        edgeBounds.release();
        corners.release();
        met.release();
    }

    void begin(MaterialSet chosen, Bend chosenBend) {
        quads.clear();
        quadBounds.clear();
        edges.clear();
        edgeBounds.clear();
        corners.clear();
        unloaded = 0;
        solid = chosen;
        bend = chosenBend;
        if (!bend.isPlain() && shaper.scratch is null) {
            shaper.setupShape();
        }
    }

    void collect(ref const Graph graph, Position body, Length reach, MaterialSet chosen) {
        begin(chosen, Bend.init);
        visitCells(graph, body, reach, this);
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        ChunkCellsNear cells = ChunkCellsNear(&graph, slot, graph.chunks.at(slot), solid);
        if (cells.chunk.state != ChunkState.populated || !graph.areNeighborsPopulated(slot, range)) {
            unloaded += 1;
        } else {
            ChunkWalls walls = ChunkWalls.of(graph.layout);
            Mat4!float toNode = slot.corner.cubeToNode;
            size_t side = graph.layout.dimension + 1;
            met.cover(side * side * side * VERTEX_MARKS);
            met.clearAll();
            if (!bend.isPlain()) {
                shaper.begin(graph, slot);
            }
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        Vec3!int cell = Vec3!int(x, y, z);
                        if (cells.isSolid(cell, Vec3!int(0, 0, 0)) && cells.hasExposedFace(cell)) {
                            Hexahedron plain = frame.between(toNode, walls.low(cell), walls.high(cell));
                            if (bend.isPlain()) {
                                addCell(cells, plain, cell);
                            } else {
                                addBentCell(cells, plain, bentCell(shaper, frame, toNode, cell, bend), cell);
                            }
                        }
                    }
                }
            }
        }
    }

    void visitMissingNode(uint, Face) {
        unloaded += 1;
    }

    void addCell(ref const ChunkCellsNear cells, Hexahedron hexahedron, Vec3!int cell) {
        foreach (axis; 0 .. 3) {
            foreach (side; 0 .. 2) {
                int sign = sideSign(side);
                if (!cells.isSolid(cell, offsetAlong(axis, sign))) {
                    CellFace made = hexahedron.sided(axis, sign);
                    quads.append(made.quad);
                    quadBounds.append(Box.around(made.quad.corners[]));
                    addBoundary(made, cell, cells.graph.layout.dimension + 1);
                }
            }
        }
    }

    void addBentCell(ref const ChunkCellsNear cells, Hexahedron plain, Hexahedron bent, Vec3!int cell) {
        foreach (axis; 0 .. 3) {
            foreach (side; 0 .. 2) {
                int sign = sideSign(side);
                if (!cells.isSolid(cell, offsetAlong(axis, sign))) {
                    CellFace flat = plain.sided(axis, sign);
                    CellFace made = bentFace(flat, bent);
                    Facets facets = Facets.of(made.quad);
                    foreach (ref facet; facets.quads[0 .. facets.count]) {
                        quads.append(facet);
                        quadBounds.append(Box.around(facet.corners[]));
                    }
                    Edge fold = Edge([made.quad.corners[0], made.quad.corners[2]]);
                    edges.append(fold);
                    edgeBounds.append(Box.around(fold.ends[]));
                    addBoundary(made, cell, cells.graph.layout.dimension + 1);
                }
            }
        }
    }

    void addBoundary(ref const CellFace made, Vec3!int cell, size_t side) {
        foreach (index; 0 .. QUAD_CORNERS) {
            ubyte from = made.from[index];
            ubyte to = made.from[(index + 1) % QUAD_CORNERS];
            size_t corner = vertexOf(cell, from, side) * VERTEX_MARKS;
            size_t line = vertexOf(cell, from & to, side) * VERTEX_MARKS + 1 + axisOfBit(from ^ to);
            if (!met.has(line)) {
                met.set(line);
                Edge edge = Edge([made.quad.corners[index], made.quad.corners[(index + 1) % QUAD_CORNERS]]);
                edges.append(edge);
                edgeBounds.append(Box.around(edge.ends[]));
            }
            if (!met.has(corner)) {
                met.set(corner);
                corners.append(made.quad.corners[index]);
            }
        }
    }
}

struct CellOverlap {
    Vec3!float[] centers;
    ChunkSlot target;
    Cell coords;
    float radius;
    uint overlaps;

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        Vec3!int cell = coords.as!int();
        if (slot == target && range.contains(cell) && overlaps == 0 && isTouchingAny(frame.cell(graph.layout, slot.corner, cell), centers, radius)) {
            overlaps += 1;
        }
    }
}

struct MaterialOverlap {
    Vec3!float[] centers;
    MaterialSet materials;
    float radius;
    uint overlaps;

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        void count(Vec3!int cell) {
            if (isTouchingAny(frame.cell(graph.layout, slot.corner, cell), centers, radius)) {
                overlaps += 1;
            }
        }
        if (overlaps == 0) {
            eachCellOf!count(graph, slot, range, materials);
        }
    }
}

void eachCellOf(alias visit)(ref const Graph graph, ChunkSlot slot, CellRange range, MaterialSet materials) {
    const(Chunk)* chunk = graph.chunks.at(slot);
    if (chunk.state == ChunkState.populated && !(chunk.voxels.isUniform() && !materials.has(chunk.voxels.fill))) {
        foreach (x; range.low.x .. range.high.x + 1) {
            foreach (y; range.low.y .. range.high.y + 1) {
                foreach (z; range.low.z .. range.high.z + 1) {
                    Vec3!int cell = Vec3!int(x, y, z);
                    if (materials.has(chunk.voxels.at(indexIn(graph.layout.dimension, cell)))) {
                        visit(cell);
                    }
                }
            }
        }
    }
}

enum Overlap : ubyte {
    beside,
    inside,
}

struct NearestCell {
    Vec3!float[] centers;
    MaterialSet materials;
    float radius;
    float bodyRadius;
    Maybe!(Vec3!float) nearest;
    Overlap overlap;

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        void keep(Vec3!int cell) {
            Hexahedron hexahedron = frame.cell(graph.layout, slot.corner, cell);
            Vec3!float center = hexahedron.center();
            if (isTouchingAny(hexahedron, centers, bodyRadius)) {
                overlap = Overlap.inside;
            }
            if (isTouchingAny(hexahedron, centers, radius) && (!nearest.exists || center.magnitude < nearest.value.magnitude)) {
                nearest = Maybe!(Vec3!float).of(center);
            }
        }
        eachCellOf!keep(graph, slot, range, materials);
    }
}

struct Surroundings {
    Features* features;
    NearestCell vine;

    void visitMissingNode(uint slot, Face side) {
        features.visitMissingNode(slot, side);
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        features.visitChunk(graph, frame, slot, range);
        vine.visitChunk(graph, frame, slot, range);
    }
}

struct CellEdges {
    Vec3!float[3] along;

    float heightAlong(Vec3!float up) const {
        float height = 0;
        foreach (edge; along) {
            height += fabsf(edge.dot(up));
        }
        return height;
    }
}

struct CellProbe {
    Maybe!CellEdges cell;

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange) {
        Motion!float toCorner = slot.corner.nodeToCorner * frame.toBody.inverse();
        if (!cell.exists && isInsideGrid(gridPoint(graph.layout, toCorner), graph.layout.dimension)) {
            Matrix3 bodyPerGrid = inverted(gridJacobian(graph.layout, toCorner));
            CellEdges edges;
            foreach (axis; 0 .. 3) {
                edges.along[axis] = Vec3!float(bodyPerGrid.x[axis], bodyPerGrid.y[axis], bodyPerGrid.z[axis]);
            }
            cell = Maybe!CellEdges.of(edges);
        }
    }
}

Vec3!float gridPoint(ref const ChunkLayout layout, Motion!float toCorner) {
    Vec4!float at = (toCorner * Point!float.origin()).v;
    return Vec3!float(layout.kleinToGrid(at.c[0] / at.c[3]), layout.kleinToGrid(at.c[1] / at.c[3]), layout.kleinToGrid(at.c[2] / at.c[3]));
}

bool isInsideGrid(Vec3!float grid, ubyte dimension) {
    return grid.x >= 0 && grid.x < dimension && grid.y >= 0 && grid.y < dimension && grid.z >= 0 && grid.z < dimension;
}

struct NodeSide {
    uint slot;
    Face side;
}

struct RequiredChunks {
    Array!ChunkSlot chunks;
    Array!NodeSide missing;

    void clear() {
        chunks.clear();
        missing.clear();
    }

    void release() {
        chunks.release();
        missing.release();
    }

    void visitMissingNode(uint slot, Face side) {
        missing.append(NodeSide(slot, side));
    }

    void visitChunk(ref const Graph graph, LocalFrame, ChunkSlot slot, CellRange range) {
        chunks.append(slot);
        foreach (direction; DIRECTIONS) {
            if (range.isTouching(direction, graph.layout.dimension)) {
                Maybe!ChunkSlot neighbor = graph.chunkNeighborSlot(slot, direction);
                if (neighbor.exists) {
                    chunks.append(neighbor.value);
                } else {
                    missing.append(NodeSide(slot.slot, slot.corner.faces[direction.axis]));
                }
            }
        }
    }
}

void visitCells(V)(ref const Graph graph, Position body, Length reach, ref V visitor) {
    Vec4!float point = (body.local * Point!float.origin()).v;
    Motion!float bodyInverse = body.local.inverse();
    float nodeThreshold = coshf(reach.value + NODE_RADIUS + CUBE_RADIUS);
    float chunkThreshold = coshf(reach.value + CUBE_RADIUS);
    VisitQueue!MOST_FEATURE_NODES queue = VisitQueue!MOST_FEATURE_NODES.fromSlot(graph.slotOf(body.node).value);
    while (queue.hasNext()) {
        NodeVisit visit = queue.current();
        Vec4!float local = visit.inverse * point;
        LocalFrame frame = LocalFrame(bodyInverse * visit.inverse.inverse());
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            if (!(-local.minkowski(corner.cubeCenter.v) > chunkThreshold)) {
                CellRange range = cellRange(graph.layout, corner, local, reach);
                if (!range.isEmpty()) {
                    visitor.visitChunk(graph, frame, ChunkSlot(visit.slot, corner), range);
                }
            }
        }
        static if (__traits(hasMember, V, "visitMissingNode")) {
            foreach (index; 0 .. FACE_COUNT) {
                Face side = cast(Face) index;
                if (!graph.neighborSlot(visit.slot, side).exists && !((side.mirror * visit.inverse * point).c[3] > nodeThreshold)) {
                    visitor.visitMissingNode(visit.slot, side);
                }
            }
        }
        queue.expand(graph, visit, point, nodeThreshold);
    }
}

CellRange cellRange(ref const ChunkLayout layout, Corner corner, Vec4!float local, Length reach) {
    Motion!float toCorner = corner.nodeToCorner * Motion!float.shiftTo(Point!float(local));
    Vec3!float grid = gridPoint(layout, toCorner);
    Matrix3 jacobian = gridJacobian(layout, toCorner);
    CellRange range;
    foreach (axis; 0 .. 3) {
        float extent = jacobian[axis].dot(jacobian[axis]);
        float span = sqrt(extent) * reach.value;
        if (isNan(grid[axis]) || isNan(span)) {
            range.low[axis] = 0;
            range.high[axis] = -1;
        } else {
            range.low[axis] = higherOf(clampedCell(grid[axis] - span, layout.dimension) - RANGE_MARGIN_CELLS, 0);
            range.high[axis] = lowerOf(clampedCell(grid[axis] + span, layout.dimension) + RANGE_MARGIN_CELLS, layout.dimension - 1);
        }
    }
    return range;
}

int clampedCell(float grid, ubyte dimension) {
    return cast(int) floorf(clamped!float(grid, -RANGE_MARGIN_CELLS - 1, dimension + RANGE_MARGIN_CELLS));
}

bool areNeighborsPopulated(ref const Graph graph, ChunkSlot slot, CellRange range) {
    uint index = 0;
    while (index < DIRECTIONS.length && !(range.isTouching(DIRECTIONS[index], graph.layout.dimension) && !graph.isNeighborPopulated(slot, DIRECTIONS[index]))) {
        index += 1;
    }
    return index == DIRECTIONS.length;
}

bool isNeighborPopulated(ref const Graph graph, ChunkSlot slot, Direction direction) {
    Maybe!ChunkSlot neighbor = graph.chunkNeighborSlot(slot, direction);
    return neighbor.exists && graph.chunks.at(neighbor.value).state == ChunkState.populated;
}

struct ChunkCellsNear {
    const(Graph)* graph;
    ChunkSlot slot;
    const(Chunk)* chunk;
    MaterialSet solid;

    bool isSolid(Vec3!int cell, Vec3!int offset) const {
        Vec3!int at = Vec3!int(cell.x + offset.x, cell.y + offset.y, cell.z + offset.z);
        ubyte dimension = graph.layout.dimension;
        if (isInside(dimension, at)) {
            return solid.has(chunk.voxels.at(indexIn(dimension, at)));
        } else {
            Lacking lacking;
            return solid.has((*graph).materialNear(slot, at, lacking));
        }
    }

    bool hasExposedFace(Vec3!int cell) const {
        uint face = 0;
        while (face < CELL_FACES && isSolid(cell, offsetAlong(face / 2, sideSign(face % 2)))) {
            face += 1;
        }
        return face < CELL_FACES;
    }
}

bool isTouchingAny(Hexahedron hexahedron, const(Vec3!float)[] centers, float radius) {
    size_t index = 0;
    while (index < centers.length && !(hexahedron.distanceTo(centers[index]) < radius)) {
        index += 1;
    }
    return index < centers.length;
}

Vec3!int offsetAlong(size_t axis, int sign) {
    Vec3!int offset = Vec3!int(0, 0, 0);
    offset[axis] = sign;
    return offset;
}

size_t vertexOf(Vec3!int cell, uint corner, size_t side) {
    return ((cell.x + (corner & 1)) * side + cell.y + ((corner >> 1) & 1)) * side + cell.z + ((corner >> 2) & 1);
}

uint axisOfBit(uint bit) {
    return bit >> 1;
}

uint sideBit(size_t axis, int sign) {
    if (sign > 0) {
        return 1u << axis;
    } else {
        return 0;
    }
}

int sideSign(int side) {
    if (side == 1) {
        return 1;
    } else {
        return -1;
    }
}

float segmentDistance(Vec3!float start, Vec3!float end, Vec3!float point) {
    Vec3!float along = end.minus(start);
    float t = clamped(point.minus(start).dot(along) / along.dot(along), 0.0f, 1.0f);
    return point.minus(start.plus(along.scaled(t))).magnitude;
}
