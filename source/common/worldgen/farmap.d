module common.worldgen.farmap;

import base.array : Array;
import base.hashmap : HashMap, Present;
import common.graph : Graph;
import common.view : GraphView, SlotKey;
import common.worldgen.climate : ClimateSpread, ReliefMoments, addInnovationWeights, addSurfaceShares, climateSpread, innovationVariance, reliefMoments, reliefMomentsExact;
import common.worldgen.palette : DRIFT_COUNT, Drift, palette;
import common.worldgen.climate : NodeClimate;
import core.stdc.math : acosh, cos, cosh, fabs, pow, sin, sinh, sqrt;
import base.numbers : PI;
import base.vector3 : Vec3;
import common.position : Position;
import common.worldgen.plane : Plane;
import geometry.lorentz : Motion;
import core.stdc.string : memcmp, memcpy;
import common.graph : NodeId;
import base.numbers : higherOf, lowerOf;
import common.worldgen.generation : anchorMotionOf;
import geometry.lorentz : Vec4;
import common.worldgen.horospheres : Crust, ROOT, UndersideSpread, ensureGroundNode, ensureGrounds, undersideSpread;
import common.worldgen.structure : GROUND_RING, ensureGroundRing, isBeyond;
import geometry.honeycomb : Face;
import plugins.api.api : MOST_MATERIALS, Material;

enum uint NO_PARENT = uint.max;
enum uint FAR_SHARES = 4;

struct MaterialShare {
    Material material;
    float share = 0;
}

enum uint COLOR_PARTS = 3;

alias MaterialColors = float[COLOR_PARTS][MOST_MATERIALS];

struct FarMoments {
    double relief = 0;
    double reliefSquare = 0;
    double underside = 0;
    double undersideSquare = 0;
    double nodes = 0;
    double[COLOR_PARTS] surface = 0;
    double[COLOR_PARTS] roof = 0;

    void add(FarMoments other) {
        relief += other.relief;
        reliefSquare += other.reliefSquare;
        underside += other.underside;
        undersideSquare += other.undersideSquare;
        nodes += other.nodes;
        foreach (part; 0 .. COLOR_PARTS) {
            surface[part] += other.surface[part];
            roof[part] += other.roof[part];
        }
    }

    double meanRelief() const {
        return relief / nodes;
    }

    double reliefVariance() const {
        return reliefSquare / nodes - meanRelief() * meanRelief();
    }

    double meanUnderside() const {
        return underside / nodes;
    }

    double undersideVariance() const {
        return undersideSquare / nodes - meanUnderside() * meanUnderside();
    }
}

struct FarNode {
    uint slot;
    NodeId id;
    uint parent = NO_PARENT;
    uint ring;
    Vec4!double at;
    FarMoments own;
    FarMoments cell;
    MaterialShare[FAR_SHARES] surface;
    MaterialShare[FAR_SHARES] roof;
}

MaterialShare[FAR_SHARES] leadingShares(ref const double[MOST_MATERIALS] shares) {
    MaterialShare[FAR_SHARES] leading;
    foreach (id; 0 .. MOST_MATERIALS) {
        float share = cast(float) shares[id];
        uint place = FAR_SHARES;
        while (place > 0 && leading[place - 1].share < share) {
            place -= 1;
        }
        if (place < FAR_SHARES) {
            foreach_reverse (moved; place + 1 .. FAR_SHARES) {
                leading[moved] = leading[moved - 1];
            }
            leading[place] = MaterialShare(Material(cast(ubyte) id), share);
        }
    }
    return leading;
}

FarNode farNodeAt(ref GraphView view, uint slot, uint generations) {
    FarNode made;
    made.slot = slot;
    ClimateSpread spread = view.climateSpread(slot, generations);
    double hillsVariance = spread.variances[Drift.broad] + spread.variances[Drift.local];
    HashMap!(SlotKey, double) ruggedWeights;
    view.addInnovationWeights(slot, generations, 1, Drift.ruggedness, ruggedWeights);
    ReliefMoments relief = reliefMomentsExact(spread.mean.broad + spread.mean.local, hillsVariance, spread.mean.ruggedness, ruggedWeights);
    ruggedWeights.release();
    double calm = spread.mean.calm;
    made.own.relief = calm * relief.mean;
    made.own.reliefSquare = calm * calm * relief.square;
    Crust crust = view.ensureGrounds(slot).items[0].crust;
    UndersideSpread under = undersideSpread(spread, crust, view.idAt(slot).spice());
    made.own.underside = under.depth;
    made.own.undersideSquare = under.depthSquare;
    made.own.nodes = 1;
    made.roof = leadingShares(under.shares);
    double[MOST_MATERIALS] surface = 0;
    addSurfaceShares(spread, view.idAt(slot).spice(), 1, surface);
    made.surface = leadingShares(surface);
    return made;
}

enum uint MOST_TABLED_GENERATIONS = 2 * MOST_CELL_RINGS;
enum uint VARIANCE_SAMPLES = 64;

struct GenerationVariances {
    double[DRIFT_COUNT][MOST_TABLED_GENERATIONS + 1] variances = 0;

    static GenerationVariances measured(ref GraphView view, const(FarNode)[] sampled) {
        GenerationVariances made;
        uint step = cast(uint)(sampled.length / VARIANCE_SAMPLES);
        if (step == 0) {
            step = 1;
        }
        foreach (generations; 1 .. MOST_TABLED_GENERATIONS + 1) {
            uint count = 0;
            for (size_t index = sampled.length - 1; index > 0 && count < VARIANCE_SAMPLES; index -= step) {
                if (view.depthOf(sampled[index].slot) > generations) {
                    foreach (drift; 0 .. DRIFT_COUNT) {
                        made.variances[generations][drift] += view.innovationVariance(sampled[index].slot, generations, cast(Drift) drift);
                    }
                    count += 1;
                }
                if (index < step) {
                    break;
                }
            }
            foreach (drift; 0 .. DRIFT_COUNT) {
                made.variances[generations][drift] /= count;
            }
        }
        return made;
    }

    double at(Drift drift, double generations) const {
        uint low = cast(uint) generations;
        if (low >= MOST_TABLED_GENERATIONS) {
            return variances[MOST_TABLED_GENERATIONS][drift];
        } else {
            double share = generations - low;
            return variances[low][drift] + (variances[low + 1][drift] - variances[low][drift]) * share;
        }
    }
}

enum uint MOST_CELL_RINGS = 8;
enum uint MOST_CELL_DEPTH = 2 * MOST_CELL_RINGS + 1;

struct CellShape {
    double[MOST_CELL_DEPTH][MOST_CELL_RINGS] members = 0;

    static CellShape measured(ref const FarMap map, ref GraphView view, uint cellRing) {
        CellShape made;
        uint cells = 0;
        foreach (index, ref node; map.nodes.slice()) {
            if (node.ring == cellRing) {
                cells += 1;
            }
            uint root = map.rootAt(cast(uint) index, cellRing);
            if (root != NO_PARENT && node.ring - cellRing < MOST_CELL_RINGS) {
                uint depth = view.depthOf(node.slot) - view.depthOf(map.nodes.ptr[root].slot);
                if (depth < MOST_CELL_DEPTH) {
                    made.members[node.ring - cellRing][depth] += 1;
                }
            }
        }
        foreach (ref row; made.members) {
            foreach (ref count; row) {
                count /= cells;
            }
        }
        return made;
    }

    double[MOST_CELL_DEPTH] spanning(uint rings) const {
        double[MOST_CELL_DEPTH] atDepth = 0;
        foreach (ring; 0 .. lowerOf(rings, MOST_CELL_RINGS - 1) + 1) {
            foreach (depth; 0 .. MOST_CELL_DEPTH) {
                atDepth[depth] += members[ring][depth];
            }
        }
        return atDepth;
    }
}

FarMoments momentsByDepth(ref GraphView view, ref const GenerationVariances table, uint root, const(double)[] membersAtDepth) {
    CellInput input = cellInputOf(view, root, membersAtDepth);
    return cellMoments(input, table);
}

struct CellInput {
    NodeClimate known;
    Crust crust;
    ulong spice;
    double[MOST_CELL_DEPTH] atDepth = 0;
}

CellInput cellInputOf(ref GraphView view, uint root, const(double)[] atDepth) {
    CellInput made;
    made.known = view.ensureState(root).climate;
    made.crust = view.ensureGrounds(root).items[0].crust;
    made.spice = view.idAt(root).spice();
    memcpy(made.atDepth.ptr, atDepth.ptr, lowerOf(atDepth.length, MOST_CELL_DEPTH) * double.sizeof);
    return made;
}

FarMoments cellMoments(ref const CellInput input, ref const GenerationVariances table, const(MaterialColors)* colors = null) {
    FarMoments made;
    foreach (depth, members; input.atDepth) {
        if (members > 0) {
            ClimateSpread spread = spreadFromKnown(input.known, table, depth);
            ReliefMoments relief = reliefMoments(spread.mean.broad + spread.mean.local, spread.variances[Drift.broad] + spread.variances[Drift.local], spread.mean.ruggedness, spread.variances[Drift.ruggedness]);
            double calm = spread.mean.calm;
            UndersideSpread under = undersideSpread(spread, input.crust, input.spice);
            made.relief += members * calm * relief.mean;
            made.reliefSquare += members * calm * calm * relief.square;
            made.underside += members * under.depth;
            made.undersideSquare += members * under.depthSquare;
            made.nodes += members;
            if (colors !is null) {
                double[MOST_MATERIALS] surface = 0;
                addSurfaceShares(spread, input.spice, 1, surface);
                foreach (id; 0 .. MOST_MATERIALS) {
                    foreach (part; 0 .. COLOR_PARTS) {
                        made.surface[part] += members * surface[id] * (*colors)[id][part];
                        made.roof[part] += members * under.shares[id] * (*colors)[id][part];
                    }
                }
            }
        }
    }
    return made;
}

struct CellBatch {
    const(CellInput)[] inputs;
    FarMoments[] outputs;
    const(GenerationVariances)* table;
    const(MaterialColors)* colors;
}

void cellMomentsJob(void* context, size_t index, uint worker) {
    CellBatch* batch = cast(CellBatch*) context;
    batch.outputs[index] = cellMoments(batch.inputs[index], *batch.table, batch.colors);
}

double reliefVarianceFromRoot(ref GraphView view, ref const GenerationVariances table, uint root, double depthBelow) {
    ClimateSpread spread = spreadFromRoot(view, table, root, depthBelow);
    ReliefMoments relief = reliefMoments(spread.mean.broad + spread.mean.local, spread.variances[Drift.broad] + spread.variances[Drift.local], spread.mean.ruggedness, spread.variances[Drift.ruggedness]);
    double calm = spread.mean.calm;
    return calm * calm * (relief.square - relief.mean * relief.mean);
}

ClimateSpread spreadFromRoot(ref GraphView view, ref const GenerationVariances table, uint root, double depthBelow) {
    return spreadFromKnown(view.ensureState(root).climate, table, depthBelow);
}

ClimateSpread spreadFromKnown(NodeClimate known, ref const GenerationVariances table, double depthBelow) {
    ClimateSpread spread;
    spread.mean = known;
    spread.mean.broad = pow(palette.shape.keep[Drift.broad], depthBelow) * known.broad;
    spread.mean.local = pow(palette.shape.keep[Drift.local], depthBelow) * known.local;
    spread.mean.heat = pow(palette.shape.keep[Drift.heat], depthBelow) * known.heat;
    spread.mean.wetness = pow(palette.shape.keep[Drift.wetness], depthBelow) * known.wetness;
    spread.mean.strata = pow(palette.shape.keep[Drift.strata], depthBelow) * known.strata;
    spread.mean.ruggedness = pow(palette.shape.keep[Drift.ruggedness], depthBelow) * known.ruggedness;
    spread.mean.shield = pow(palette.shape.keep[Drift.shield], depthBelow) * known.shield;
    foreach (index; 0 .. DRIFT_COUNT) {
        spread.variances[index] = table.at(cast(Drift) index, depthBelow);
    }
    return spread;
}

enum double NEAREST_CELL = 0.05;

struct DrawnCell {
    uint node;
    uint span;
}

struct Refined {
    uint cells;
    uint expanded;
    uint covered;
    Array!DrawnCell drawn;

    void release() {
        drawn.release();
    }
}

double apartOf(Vec4!double first, Vec4!double second) {
    return acosh(higherOf(-first.minkowski(second), 1.0));
}

enum Filling : ubyte {
    moments,
    structure,
}

FarNode farNodeFilled(ref GraphView view, uint slot, uint generations, Filling filling) {
    FarNode made;
    final switch (filling) {
        case Filling.moments:
            made = farNodeAt(view, slot, generations);
            break;
        case Filling.structure:
            made.slot = slot;
            break;
    }
    made.at = view.anchorMotionOf(slot) * Vec4!double.origin();
    made.id = view.idAt(slot);
    return made;
}

struct FarMap {
    Array!FarNode nodes;
    HashMap!(SlotKey, uint) indexOf;

    void build(ref Graph graph, uint rings, uint generations, Filling filling = Filling.moments) {
        nodes.clear();
        HashMap!(SlotKey, Present) seen;
        uint start = graph.view.ensureGroundNode(graph.anchorSlot, ROOT);
        nodes.append(farNodeFilled(graph.view, start, generations, filling));
        seen.insert(SlotKey(start), Present.init);
        size_t ringStart = 0;
        HashMap!(SlotKey, uint) placed;
        placed.insert(SlotKey(start), 0);
        Array!(uint[GROUND_RING]) arounds;
        arounds.append(graph.view.ensureGroundRing(start, Face.first));
        foreach (ring; 0 .. rings) {
            size_t ringEnd = nodes.length;
            foreach (index; ringStart .. ringEnd) {
                foreach (beside; arounds.ptr[index]) {
                    if (seen.find(SlotKey(beside)) is null) {
                        seen.insert(SlotKey(beside), Present.init);
                        FarNode made = farNodeFilled(graph.view, beside, generations, filling);
                        made.parent = cast(uint) index;
                        made.ring = ring + 1;
                        placed.insert(SlotKey(beside), cast(uint) nodes.length);
                        nodes.append(made);
                    }
                }
            }
            foreach (index; ringEnd .. nodes.length) {
                arounds.append(graph.view.ensureGroundRing(nodes.ptr[index].slot, Face.first));
                if (!graph.view.isBeyond(nodes.ptr[index].slot, nodes.ptr[nodes.ptr[index].parent].slot)) {
                    foreach (beside; arounds.ptr[index]) {
                        const(uint)* at = placed.find(SlotKey(beside));
                        if (at !is null && nodes.ptr[*at].ring == ring && graph.view.isBeyond(nodes.ptr[index].slot, beside)) {
                            nodes.ptr[index].parent = *at;
                        }
                    }
                }
            }
            ringStart = ringEnd;
        }
        indexOf.release();
        indexOf = placed;
        seen.release();
        arounds.release();
        foreach (index; 0 .. nodes.length) {
            nodes.ptr[index].cell = nodes.ptr[index].own;
        }
        foreach_reverse (index; 1 .. nodes.length) {
            nodes.ptr[nodes.ptr[index].parent].cell.add(nodes.ptr[index].cell);
        }
    }

    uint lastRing() const {
        return nodes.ptr[nodes.length - 1].ring;
    }

    double meanRingStep() const {
        double sum = 0;
        foreach (index; 1 .. nodes.length) {
            sum += apartOf(nodes.ptr[index].at, nodes.ptr[nodes.ptr[index].parent].at);
        }
        return sum / (nodes.length - 1);
    }

    Refined refine(ref GraphView view, ref const GenerationVariances table, Vec4!double eye, double pixelAngle) const {
        Array!uint childStart;
        Array!uint children;
        childStart.resize(nodes.length + 1);
        childStart.slice()[] = 0;
        foreach (index; 1 .. nodes.length) {
            childStart.ptr[nodes.ptr[index].parent + 1] += 1;
        }
        foreach (index; 0 .. nodes.length) {
            childStart.ptr[index + 1] += childStart.ptr[index];
        }
        children.resize(nodes.length);
        Array!uint filled;
        filled.resize(nodes.length);
        filled.slice()[] = 0;
        foreach (index; 1 .. nodes.length) {
            uint parent = nodes.ptr[index].parent;
            children.ptr[childStart.ptr[parent] + filled.ptr[parent]] = cast(uint) index;
            filled.ptr[parent] += 1;
        }
        filled.release();
        double step = meanRingStep();
        Refined made;
        Array!uint pending;
        pending.append(0);
        while (pending.length > 0) {
            uint index = pending.ptr[pending.length - 1];
            pending.length -= 1;
            uint span = lastRing() - nodes.ptr[index].ring;
            double nearest = higherOf(apartOf(eye, nodes.ptr[index].at) - span * step, NEAREST_CELL);
            double hidden = sqrt(higherOf(reliefVarianceFromRoot(view, table, nodes.ptr[index].slot, 2.0 * span), 0.0));
            bool flattened = view.ensureState(nodes.ptr[index].slot).climate.calm < 1;
            if (span > 0 && (flattened || hidden / sinh(nearest) > pixelAngle / 2)) {
                made.expanded += 1;
                made.cells += 1;
                made.drawn.append(DrawnCell(index, 0));
                foreach (child; children.ptr[childStart.ptr[index] .. childStart.ptr[index + 1]]) {
                    pending.append(child);
                }
            } else {
                made.cells += 1;
                made.covered += cast(uint)(span + 1);
                made.drawn.append(DrawnCell(index, span));
            }
        }
        pending.release();
        childStart.release();
        children.release();
        return made;
    }

    uint rootAt(uint index, uint cellRing) const {
        uint root = index;
        while (root != NO_PARENT && nodes.ptr[root].ring > cellRing) {
            root = nodes.ptr[root].parent;
        }
        if (root != NO_PARENT && nodes.ptr[root].ring == cellRing) {
            return root;
        } else {
            return NO_PARENT;
        }
    }

    void release() {
        nodes.release();
        indexOf.release();
    }
}

enum uint NOT_DRAWN = uint.max;
enum uint FAR_AZIMUTHS = 256;
enum double FAR_RING_STEP = 0.1;
enum double FAR_FARTHEST = 13;
enum double PLANE_FLIP = 0.5;

enum FarSide : ubyte {
    top,
    underside,
}

struct FarVertex {
    float[4] point = 0;
    float[4] color = 0;
    float[4] normal = 0;
}

struct FarMesh {
    Array!FarVertex vertices;
    uint rings;
    uint azimuths;

    void release() {
        vertices.release();
    }
}

struct GroundFrame {
    Vec4!double normal;
    Vec4!double foot;
    Motion!float atFoot;
    Vec3!double first;
    Vec3!double second;

    static GroundFrame of(Plane surface, Vec4!double eye) {
        GroundFrame made;
        double cosine = cosh(surface.height);
        made.normal = Vec4!double([surface.up.x * cosine, surface.up.y * cosine, surface.up.z * cosine, -sinh(surface.height)]);
        double above = made.normal.minkowski(eye);
        foreach (part; 0 .. 4) {
            made.foot.c[part] = (eye.c[part] - above * made.normal.c[part]) / sqrt(1 + above * above);
        }
        made.atFoot = Motion!float.shiftTo(Vec4!float([cast(float) made.foot.c[0], cast(float) made.foot.c[1], cast(float) made.foot.c[2], cast(float) made.foot.c[3]]).toPoint());
        Vec4!double local = made.atFoot.inverse().as!double() * made.normal;
        Vec3!double upward = unitOf(Vec3!double(local.c[0], local.c[1], local.c[2]));
        Vec3!double helper = Vec3!double(1, 0, 0);
        if (fabs(upward.x) > PLANE_FLIP) {
            helper = Vec3!double(0, 1, 0);
        }
        made.first = unitOf(crossOf(upward, helper));
        made.second = crossOf(upward, made.first);
        return made;
    }

    Vec3!double toward(double turn) const {
        return Vec3!double(cos(turn) * first.x + sin(turn) * second.x, cos(turn) * first.y + sin(turn) * second.y, cos(turn) * first.z + sin(turn) * second.z);
    }

    Vec4!double pointAt(Vec3!double direction, double reach) const {
        Vec4!double local = Vec4!double([direction.x * sinh(reach), direction.y * sinh(reach), direction.z * sinh(reach), cosh(reach)]);
        return atFoot.as!double() * local;
    }
}

bool isSameNode(NodeId first, NodeId second) {
    return memcmp(&first, &second, NodeId.sizeof) == 0;
}

Vec3!double unitOf(Vec3!double v) {
    double length = sqrt(v.x * v.x + v.y * v.y + v.z * v.z);
    return Vec3!double(v.x / length, v.y / length, v.z / length);
}

Vec3!double crossOf(Vec3!double a, Vec3!double b) {
    return Vec3!double(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);
}

FarMesh buildFarMesh(ref Graph graph, ref const FarMap map, const(uint)[] covering, const(FarMoments)[] moments, FarSide side, Vec4!double eye, double nearest) {
    FarMesh made;
    made.azimuths = FAR_AZIMUTHS;
    made.rings = cast(uint)((FAR_FARTHEST - nearest) / FAR_RING_STEP) + 1;
    made.vertices.resize(cast(size_t) made.rings * made.azimuths);
    GroundFrame frame = GroundFrame.of(graph.view.ensureGrounds(graph.anchorSlot).items[0].surface, eye);
    foreach (azimuth; 0 .. made.azimuths) {
        Vec3!double direction = frame.toward(2 * PI * azimuth / made.azimuths);
        Position at = Position(graph.idAt(graph.anchorSlot), frame.atFoot);
        double walked = 0;
        double height = 0;
        float[4] shown = 0;
        foreach (ring; 0 .. made.rings) {
            double reach = nearest + ring * FAR_RING_STEP;
            float stride = cast(float)(reach - walked);
            at = graph.ensureNormalized(Position(at.node, (at.local * Motion!float.shift(Vec3!float(cast(float) direction.x * stride, cast(float) direction.y * stride, cast(float) direction.z * stride))).orthonormalized()));
            walked = reach;
            Vec4!double onPlane = frame.pointAt(direction, reach);
            FarVertex vertex;
            uint ground = graph.view.ensureGroundNode(graph.slotOf(at.node).value, ROOT);
            const(uint)* index = map.indexOf.find(SlotKey(ground));
            if (index !is null && isSameNode(map.nodes.ptr[*index].id, graph.idAt(ground)) && covering[*index] != NOT_DRAWN) {
                FarMoments cell = moments[covering[*index]];
                double[COLOR_PARTS] color;
                final switch (side) {
                    case FarSide.top:
                        height = cell.meanRelief();
                        color = cell.surface;
                        break;
                    case FarSide.underside:
                        height = -cell.meanUnderside();
                        color = cell.roof;
                        break;
                }
                foreach (part; 0 .. COLOR_PARTS) {
                    shown[part] = cast(float)(color[part] / cell.nodes);
                }
                shown[3] = 1;
            }
            vertex.color = shown;
            foreach (part; 0 .. 4) {
                vertex.point[part] = cast(float)(onPlane.c[part] * cosh(height) + frame.normal.c[part] * sinh(height));
                vertex.normal[part] = cast(float) frame.normal.c[part];
            }
            made.vertices.ptr[cast(size_t) ring * made.azimuths + azimuth] = vertex;
        }
    }
    return made;
}

Array!uint coveringCells(ref const FarMap map, ref const Refined refined) {
    Array!uint covering;
    covering.resize(map.nodes.length);
    covering.slice()[] = NOT_DRAWN;
    foreach (cellIndex, cell; refined.drawn.slice()) {
        covering.ptr[cell.node] = cast(uint) cellIndex;
    }
    foreach (index; 1 .. map.nodes.length) {
        if (covering.ptr[index] == NOT_DRAWN) {
            covering.ptr[index] = covering.ptr[map.nodes.ptr[index].parent];
        }
    }
    return covering;
}
