module common.raycast.bent;

import core.stdc.math : atanhf;
import base.maybe : Maybe;
import base.numbers : lowerOf;
import base.units : Length;
import base.vector3 : Vec3, dot, plus, scaled;
import common.character.features : CellFace, CellRange, ChunkCellsNear, ChunkWalls, Facets, Hexahedron, LocalFrame, bentCell, bentFace, offsetAlong, sideSign, visitCells;
import common.detail : DetailSampler;
import common.graph : Graph;
import common.material : MaterialSet;
import common.node : ChunkId, ChunkSlot, ChunkState;
import common.perception : Bend;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import common.worldgen.structure : edgeCells, edgeLength;
import geometry.cube : Axis, Cell, Sign;
import geometry.honeycomb : Face, cubeToNode;
import geometry.lorentz : Mat4, Vec4;
import geometry.ray : MOST_TANH_DISTANCE, Ray;

struct BentCast {
    DetailSampler shaper;
    Bend bend;
    MaterialSet hits;
    Vec3!float heading;
    float aside;
    float best;
    Maybe!GraphCastHit hit;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        ChunkCellsNear cells = ChunkCellsNear(&graph, slot, graph.chunks.at(slot), hits);
        if (cells.chunk.state == ChunkState.populated) {
            ChunkWalls walls = ChunkWalls.of(graph.layout);
            Mat4!float toNode = slot.corner.cubeToNode;
            shaper.begin(graph, slot);
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        Vec3!int cell = Vec3!int(x, y, z);
                        if (cells.isSolid(cell, Vec3!int(0, 0, 0)) && isAlong(frame, toNode, walls, cell) && cells.hasExposedFace(cell)) {
                            castCell(cells, frame.between(toNode, walls.low(cell), walls.high(cell)), bentCell(shaper, frame, toNode, cell, bend), cell);
                        }
                    }
                }
            }
        }
    }

    bool isAlong(LocalFrame frame, Mat4!float toNode, ref const ChunkWalls walls, Vec3!int cell) const {
        Vec3!float middle = walls.low(cell).plus(walls.high(cell)).scaled(0.5f);
        Vec3!float center = frame.klein((toNode * Vec4!float([middle.x, middle.y, middle.z, 1])).toPoint());
        float along = center.dot(heading);
        return along > -aside && along < best + aside && center.dot(center) - along * along < aside * aside;
    }

    void castCell(ref const ChunkCellsNear cells, Hexahedron plain, Hexahedron bent, Vec3!int cell) {
        foreach (axis; 0 .. 3) {
            foreach (side; 0 .. 2) {
                int sign = sideSign(side);
                if (!cells.isSolid(cell, offsetAlong(axis, sign))) {
                    CellFace flat = plain.sided(axis, sign);
                    Facets facets = Facets.of(bentFace(flat, bent).quad);
                    foreach (ref facet; facets.quads[0 .. facets.count]) {
                        float rate = facet.normal.dot(heading);
                        float distance = facet.normal.dot(facet.corners[0]) / rate;
                        if (rate < 0 && distance > 0 && distance < best && facet.isAbove(heading.scaled(distance))) {
                            best = distance;
                            hit = Maybe!GraphCastHit.of(GraphCastHit(ChunkId(cells.graph.idAt(cells.slot.slot), cells.slot.corner), distance, Cell(cast(ubyte) cell.x, cast(ubyte) cell.y, cast(ubyte) cell.z), cast(Axis) axis, cast(Sign) sign));
                        }
                    }
                }
            }
        }
    }
}

Maybe!GraphCastHit bentRayCast(ref const Graph graph, Position position, Ray ray, float tanhDistance, MaterialSet hits, Bend bend) {
    float block = edgeLength(graph.layout).value / edgeCells(graph.layout.dimension);
    float aside = block * (1 + bend.farthest().value);
    BentCast cast_ = BentCast(DetailSampler.init, bend, hits, ray.heading.v.spatial(), aside, tanhDistance);
    cast_.shaper.setupShape();
    visitCells(graph, position, Length(atanhf(lowerOf(tanhDistance, MOST_TANH_DISTANCE)) + aside), cast_);
    cast_.shaper.release();
    return cast_.hit;
}
