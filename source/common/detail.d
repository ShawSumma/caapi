module common.detail;

import core.stdc.math : roundf, sqrtf;
import core.stdc.stdlib : calloc, free;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped;
import base.vector3 : Vec3;
import common.color : SEEN_CHANNELS, srgbToLinear;
import common.graph : Graph;
import common.material : ByteColor, Materials, isOccluding, materialCount;
import common.neighbors : Lacking, acrossBorder, chunkNeighborSlot, indexIn, isAssumedOccupied, isCellOccupied, isInside, neighborAxisMap;
import common.node : Chunk, ChunkSlot, ChunkState;
import common.perception : Bend, SHAPE_FREQUENCIES, SHAPE_OCTAVES;
import common.settings : CHUNK_DIMENSION;
import common.traversal : NearbyScratch;
import common.worldgen.structure : edgeCells, edgeLength;
import contract.material : MOST_MATERIALS, Material;
import geometry.cube : AXIS_COUNT, Axis, AxisMap, CELL_STEPS, Direction, Sign;
import geometry.honeycomb : CORNER_COUNT, cornerToNode, cubeCenter, cubeScale, faces, mirror, nodeToCorner;
import geometry.lorentz : Motion, Normal, Point, Vec4;

immutable int[SHAPE_OCTAVES] DETAIL_SPANS = [1, 2, 4];

static foreach (octave; 0 .. SHAPE_OCTAVES) {
    static assert(2 * DETAIL_SPANS[octave] * SHAPE_FREQUENCIES[octave] == 1);
    static assert(CHUNK_DIMENSION % DETAIL_SPANS[octave] == 0);
}

enum float DETAIL_HEIGHT_MOST = 4;
enum uint DETAIL_WORDS = 6;
enum uint DETAIL_CORNERS = 4;
enum uint CHILD_COUNT = 1 << AXIS_COUNT;
enum uint MOST_INCIDENT = 24;
enum uint LATTICE_SIDE = CHUNK_DIMENSION + 1;
enum uint LATTICE_POINTS = LATTICE_SIDE * LATTICE_SIDE * LATTICE_SIDE;
enum uint SUMMARY_SLOTS = 1 << 13;
enum uint SUMMARY_HASH = 0x9E3779B1;
enum uint SUMMARY_SHIFT = 32 - 13;
enum float LEAST_SLOPE_SQUARED = 1e-6f;
enum float SNORM_WIDE_MOST = 32767;
enum float SNORM_NARROW_MOST = 127;
enum float BYTE_MOST = 255;

struct CornerDetail {
    uint[DETAIL_WORDS] words;
}

struct FaceDetail {
    CornerDetail[DETAIL_CORNERS] corners;
}

static assert(FaceDetail.sizeof == DETAIL_CORNERS * DETAIL_WORDS * uint.sizeof);

alias LinearRgb = float[SEEN_CHANNELS];

struct CellSummary {
    ulong key;
    uint stamp;
    float solid = 0;
    float shown = 0;
    LinearRgb color = 0;
}

struct LatticeValue {
    uint stamp;
    float solid = 0;
    float shown = 0;
    LinearRgb color = 0;
    Vec4!float outward;
}

struct DetailZone {
    const(NearbyScratch)* nearby;
    Point!float camera;
    float coshWithin = 1;

    bool holds(ChunkSlot held) const {
        if (nearby is null) {
            return false;
        } else {
            MaybeIndex!uint index = nearby.indexOf(held.slot);
            return index.exists && camera.coshDistance(nearby.nodes.ptr[index.value].transform * held.corner.cubeCenter) < coshWithin;
        }
    }
}

enum Sampled : ubyte {
    nothing,
    color,
}

enum Sampling : ubyte {
    shape,
    shapeAndColor,
}

struct VertexDetail {
    uint stamp;
    float[SHAPE_OCTAVES] heights = 0;
    LinearRgb[SHAPE_OCTAVES] colors;
    Sampled[SHAPE_OCTAVES] sampled;
    Vec4!float normal;
}

struct Incident {
    Motion!float into;
    ChunkSlot chunk;
    Vec3!int low;
    Vec3!int vertex;
}

struct IncidentCells {
    Incident[MOST_INCIDENT] cells;
    uint count;

    void add(Incident wanted) {
        uint index = 0;
        while (index < count && !(cells[index].chunk == wanted.chunk && cells[index].low == wanted.low)) {
            index += 1;
        }
        if (index == count && count < MOST_INCIDENT) {
            cells[count] = wanted;
            count += 1;
        }
    }
}

struct DetailScratch {
    CellSummary[SUMMARY_SLOTS] summaries;
    LatticeValue[LATTICE_POINTS][SHAPE_OCTAVES] lattices;
    VertexDetail[LATTICE_POINTS] vertices;
    LinearRgb[MOST_MATERIALS] colors;
}

struct DetailSampler {
    DetailScratch* scratch;
    const(Graph)* graph;
    ChunkSlot chunk;
    uint stamp;
    float blockLength = 0;
    Sampling sampling;

    void setupShape() {
        scratch = cast(DetailScratch*) calloc(1, DetailScratch.sizeof);
    }

    void setup(ref const Materials materials) {
        setupShape();
        sampling = Sampling.shapeAndColor;
        foreach (index; 0 .. materials.materialCount()) {
            ByteColor written = materials.colors.ptr[index];
            scratch.colors[index] = [srgbToLinear(written.red / BYTE_MOST), srgbToLinear(written.green / BYTE_MOST), srgbToLinear(written.blue / BYTE_MOST)];
        }
    }

    void release() {
        free(scratch);
        scratch = null;
    }

    void begin(ref const Graph source, ChunkSlot sampled) {
        assert(source.layout.dimension == CHUNK_DIMENSION);
        graph = &source;
        chunk = sampled;
        stamp += 1;
        blockLength = edgeLength(source.layout).value / edgeCells(source.layout.dimension);
    }

    FaceDetail faceAt(Vec3!int voxel, size_t axis, Material material) {
        FaceDetail made;
        foreach (corner; 0 .. DETAIL_CORNERS) {
            Vec3!int vertex = voxel;
            vertex[(axis + 1) % AXIS_COUNT] += cast(int)(corner & 1);
            vertex[(axis + 2) % AXIS_COUNT] += cast(int)(corner >> 1);
            made.corners[corner] = packed(*vertexAt(vertex), scratch.colors[material.id]);
        }
        return made;
    }

    const(VertexDetail)* vertexAt(Vec3!int vertex) {
        VertexDetail* made = &scratch.vertices[latticeIndex(vertex)];
        if (made.stamp != stamp) {
            made.stamp = stamp;
            Vec4!float slope;
            foreach (octave; 0 .. SHAPE_OCTAVES) {
                LatticeValue value = interpolated(octave, vertex);
                made.heights[octave] = (0.5f - value.solid) * 2 * DETAIL_SPANS[octave];
                slope = slope + value.outward;
                made.sampled[octave] = Sampled.nothing;
                if (value.shown > 0) {
                    made.sampled[octave] = Sampled.color;
                    foreach (channel; 0 .. SEEN_CHANNELS) {
                        made.colors[octave][channel] = value.color[channel] / value.shown;
                    }
                }
            }
            made.normal = perBlockNormal(pointOf(vertex), slope);
        }
        return made;
    }

    Vec4!float bentCorner(Vec3!int vertex, ref const Bend bend) {
        const(VertexDetail)* detail = vertexAt(vertex);
        return Vec4!float([graph.layout.gridToCube(vertex.x), graph.layout.gridToCube(vertex.y), graph.layout.gridToCube(vertex.z), 1]) + detail.normal * bend.shiftOf(detail.heights);
    }

    Point!float pointOf(Vec3!int vertex) const {
        Vec3!float cube = Vec3!float(graph.layout.gridToCube(vertex.x), graph.layout.gridToCube(vertex.y), graph.layout.gridToCube(vertex.z));
        float scale = cubeScale();
        return Vec4!float([cube.x * scale, cube.y * scale, cube.z * scale, 1]).toPoint();
    }

    Vec4!float perBlockNormal(Point!float at, Vec4!float slope) const {
        Vec4!float level = slope + at.v * slope.minkowski(at.v);
        float squared = level.minkowski(level);
        if (!(squared > LEAST_SLOPE_SQUARED)) {
            return Vec4!float.init;
        } else {
            Vec4!float unit = level * (1 / sqrtf(squared));
            float per = blockLength / at.v.c[3];
            float scale = cubeScale();
            return Vec4!float([unit.c[0] * per / scale, unit.c[1] * per / scale, unit.c[2] * per / scale, unit.c[3] * per]);
        }
    }

    LatticeValue interpolated(uint octave, Vec3!int vertex) {
        int span = DETAIL_SPANS[octave];
        Vec3!int base;
        Vec3!float share;
        foreach (axis; 0 .. AXIS_COUNT) {
            int low = vertex[axis] / span * span;
            if (low > CHUNK_DIMENSION - span) {
                low = CHUNK_DIMENSION - span;
            }
            base[axis] = low;
            share[axis] = cast(float)(vertex[axis] - low) / span;
        }
        LatticeValue made;
        foreach (child; 0 .. CHILD_COUNT) {
            float weight = 1;
            Vec3!int at = base;
            foreach (axis; 0 .. AXIS_COUNT) {
                if ((child & (1u << axis)) != 0) {
                    weight *= share[axis];
                    at[axis] += span;
                } else {
                    weight *= 1 - share[axis];
                }
            }
            if (weight > 0) {
                const(LatticeValue)* value = latticeAt(octave, at);
                made.solid += weight * value.solid;
                made.shown += weight * value.shown;
                foreach (channel; 0 .. SEEN_CHANNELS) {
                    made.color[channel] += weight * value.color[channel];
                }
                made.outward = made.outward + value.outward * weight;
            }
        }
        return made;
    }

    const(LatticeValue)* latticeAt(uint octave, Vec3!int vertex) {
        LatticeValue* made = &scratch.lattices[octave][latticeIndex(vertex)];
        if (made.stamp != stamp) {
            *made = LatticeValue.init;
            made.stamp = stamp;
            IncidentCells incident = incidentAt(DETAIL_SPANS[octave], vertex);
            Point!float at = pointOf(vertex);
            foreach (ref cell; incident.cells[0 .. incident.count]) {
                CellSummary summary = summaryOf(octave, cell.chunk, cell.low);
                made.solid += summary.solid;
                made.shown += summary.shown;
                foreach (channel; 0 .. SEEN_CHANNELS) {
                    made.color[channel] += summary.color[channel];
                }
                if (summary.solid > 0) {
                    Point!float center = centerOf(cell, DETAIL_SPANS[octave]);
                    Vec4!float toward = center.v + at.v * at.v.minkowski(center.v);
                    made.outward = made.outward - toward.toNormal().v * summary.solid;
                }
            }
            float share = 1.0f / incident.count;
            made.solid *= share;
            made.outward = made.outward * share;
        }
        return made;
    }

    IncidentCells incidentAt(int span, Vec3!int vertex) const {
        IncidentCells made;
        foreach (child; 0 .. CHILD_COUNT) {
            Vec3!int low = vertex;
            foreach (axis; 0 .. AXIS_COUNT) {
                if ((child & (1u << axis)) != 0) {
                    low[axis] -= span;
                }
            }
            if (isCellWithin(low, span)) {
                made.add(Incident(Motion!float.identity(), chunk, low, vertex));
            }
        }
        uint next = 0;
        while (next < made.count) {
            foreach (axis; 0 .. AXIS_COUNT) {
                Incident from = made.cells[next];
                if (from.low[axis] == 0 && from.vertex[axis] == 0) {
                    hop(made, from, Direction(cast(Axis) axis, Sign.minus), span);
                }
                if (from.low[axis] == CHUNK_DIMENSION - span && from.vertex[axis] == CHUNK_DIMENSION) {
                    hop(made, from, Direction(cast(Axis) axis, Sign.plus), span);
                }
            }
            next += 1;
        }
        return made;
    }

    void hop(ref IncidentCells made, Incident from, Direction direction, int span) const {
        Maybe!ChunkSlot neighbor = (*graph).chunkNeighborSlot(from.chunk, direction);
        if (neighbor.exists) {
            Vec3!int low = from.low;
            if (direction.sign == Sign.plus) {
                low[direction.axis] = CHUNK_DIMENSION - span;
            }
            Motion!float into = from.into;
            if (direction.sign == Sign.minus) {
                into = into * mirror(from.chunk.corner.faces[direction.axis]);
            }
            AxisMap turned = neighborAxisMap(from.chunk.corner, direction);
            made.add(Incident(into, neighbor.value, turned.apply(low), turned.apply(from.vertex)));
        }
    }

    Point!float centerOf(ref const Incident cell, int span) const {
        float half = span / 2.0f;
        float scale = cubeScale();
        Vec4!float center = Vec4!float([graph.layout.gridToCube(cell.low.x + half) * scale, graph.layout.gridToCube(cell.low.y + half) * scale, graph.layout.gridToCube(cell.low.z + half) * scale, 1]);
        if (cell.chunk == chunk) {
            return center.toPoint();
        } else {
            return (nodeToCorner(chunk.corner) * (cell.into * (cornerToNode(cell.chunk.corner) * center))).toPoint();
        }
    }

    CellSummary summaryOf(uint octave, ChunkSlot held, Vec3!int low) {
        ulong key = ((cast(ulong) held.slot * CORNER_COUNT + held.corner) << 16) | (latticeIndex(low) << 2) | octave;
        CellSummary* found = &scratch.summaries[(cast(uint)(key ^ (key >> 32)) * SUMMARY_HASH) >> SUMMARY_SHIFT];
        if (found.stamp != stamp || found.key != key) {
            *found = summed(DETAIL_SPANS[octave], held, low);
            found.key = key;
            found.stamp = stamp;
        }
        return *found;
    }

    CellSummary summed(int span, ChunkSlot held, Vec3!int low) const {
        CellSummary made;
        const(Chunk)* own = graph.chunks.at(held);
        if (own.state != ChunkState.populated) {
            if (isAssumedOccupied(own.predicted)) {
                made.solid = 1;
            }
        } else {
            foreach (z; 0 .. span) {
                foreach (y; 0 .. span) {
                    foreach (x; 0 .. span) {
                        Vec3!int cell = Vec3!int(low.x + x, low.y + y, low.z + z);
                        Material material = own.voxels.at(indexIn(CHUNK_DIMENSION, cell));
                        if (graph.materials().isOccluding(material)) {
                            made.solid += 1;
                            if (sampling == Sampling.shapeAndColor && isExposed(held, cell)) {
                                made.shown += 1;
                                foreach (channel; 0 .. SEEN_CHANNELS) {
                                    made.color[channel] += scratch.colors[material.id][channel];
                                }
                            }
                        }
                    }
                }
            }
            float share = 1.0f / (span * span * span);
            made.solid *= share;
            made.shown *= share;
            foreach (channel; 0 .. SEEN_CHANNELS) {
                made.color[channel] *= share;
            }
        }
        return made;
    }

    bool isExposed(ChunkSlot held, Vec3!int cell) const {
        uint side = 0;
        while (side < CELL_STEPS.length && isCovered(held, Vec3!int(cell.x + CELL_STEPS[side].x, cell.y + CELL_STEPS[side].y, cell.z + CELL_STEPS[side].z))) {
            side += 1;
        }
        return side < CELL_STEPS.length;
    }

    bool isCovered(ChunkSlot held, Vec3!int cell) const {
        if (isInside(CHUNK_DIMENSION, cell)) {
            return graph.materials().isOccluding(graph.chunks.at(held).voxels.at(indexIn(CHUNK_DIMENSION, cell)));
        } else {
            Lacking lacking;
            return (*graph).isCellOccupied(held, cell, lacking);
        }
    }
}

bool isCellWithin(Vec3!int low, int span) {
    uint axis = 0;
    while (axis < AXIS_COUNT && low[axis] >= 0 && low[axis] <= CHUNK_DIMENSION - span) {
        axis += 1;
    }
    return axis == AXIS_COUNT;
}

uint latticeIndex(Vec3!int point) {
    return point.x + LATTICE_SIDE * (point.y + LATTICE_SIDE * point.z);
}

uint wideBits(float share) {
    return cast(ushort) cast(short) roundf(clamped(share, -1.0f, 1.0f) * SNORM_WIDE_MOST);
}

uint narrowBits(float share) {
    return cast(ubyte) cast(byte) roundf(clamped(share, -1.0f, 1.0f) * SNORM_NARROW_MOST);
}

CornerDetail packed(ref const VertexDetail vertex, LinearRgb own) {
    uint[SHAPE_OCTAVES][SEEN_CHANNELS] bands;
    LinearRgb finer = own;
    foreach (octave; 0 .. SHAPE_OCTAVES) {
        LinearRgb broader = finer;
        if (vertex.sampled[octave] == Sampled.color) {
            broader = vertex.colors[octave];
        }
        foreach (channel; 0 .. SEEN_CHANNELS) {
            bands[channel][octave] = narrowBits(finer[channel] - broader[channel]);
        }
        finer = broader;
    }
    CornerDetail made;
    made.words[0] = wideBits(vertex.normal.c[0]) | wideBits(vertex.normal.c[1]) << 16;
    made.words[1] = wideBits(vertex.normal.c[2]) | wideBits(vertex.normal.c[3]) << 16;
    made.words[2] = wideBits(vertex.heights[0] / DETAIL_HEIGHT_MOST) | wideBits(vertex.heights[1] / DETAIL_HEIGHT_MOST) << 16;
    made.words[3] = wideBits(vertex.heights[2] / DETAIL_HEIGHT_MOST) | bands[0][0] << 16 | bands[1][0] << 24;
    made.words[4] = bands[2][0] | bands[0][1] << 8 | bands[1][1] << 16 | bands[2][1] << 24;
    made.words[5] = bands[0][2] | bands[1][2] << 8 | bands[2][2] << 16;
    return made;
}
