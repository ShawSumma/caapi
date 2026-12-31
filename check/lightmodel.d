module check.lightmodel;

import core.stdc.math : fabs, fabsf, sqrt;
import core.stdc.stdio : FILE, fflush, fprintf, stderr;
import base.array : Array;
import base.clock : nowMilliseconds;
import base.hashmap : HashMap;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.parallel : ParallelJob, TaskSource, WorkerPool, usableCores;
import base.vector3 : Vec3;
import caapi.content : Content;
import check.claims : Ledger;
import check.grounds : Beneath, ensureBelowVertex, ensureUnderGround;
import check.script : Script;
import check.walk : ensureStart;
import check.worldhash : ChunkPass, printProblem, resolveAllMaterials;
import client.arguments : ExitStatus, exitStatus;
import client.farfield : FarColor, SurfaceColors;
import client.growing : growthProblem;
import client.hosting : cellLengthOf;
import client.structures : StructureProblem;
import client.tasks : usableWorkers;
import common.color : LUMA;
import common.graph : Graph;
import common.material : Material, Materials, isSeeThrough;
import common.neighbors : acrossBorder, chunkNeighborSlot, neighborAxisMap;
import common.node : ChunkId, ChunkSlot, ChunkState, cellCount, cellIndex;
import common.position : Position;
import common.settings : CHUNK_DIMENSION;
import common.traversal : NearbyScratch;
import common.worldgen.generation : Worldgen;
import geometry.cube : AXIS_COUNT, Axis, AxisMap, DIRECTIONS, Direction, Sign, beyondBoundary, boundaryOf, directionIndex;
import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, cubeCenter;
import geometry.lorentz : Motion, Point;
import plugins.controls.config : ClientConfig;
import plugins.session.game : ChunkSupply, Game;
import plugins.session.restart : placeStructure;

enum uint SIDES = 6;
enum uint COARSE_ORDINATES = 8;
enum uint FINE_ORDINATES = 24;
enum uint CHUNK_CELLS = CHUNK_DIMENSION * CHUNK_DIMENSION * CHUNK_DIMENSION;
enum uint BORDER_CELLS = CHUNK_DIMENSION * CHUNK_DIMENSION;
enum float OPEN = -1;
enum uint OUTSIDE = uint.max;
enum float SETTLED_CHANGE = 1e-5f;
enum uint MOST_SWEEPS = 2000;
enum float PROBE_REACH = 0.6f;
enum float CHECK_TOLERANCE = 2e-3f;
enum uint MOST_SOLVERS = 8;
enum float CHECKED_CLARITY = 1;
enum uint CAVE_EDGES = 1;
enum uint MOST_PLACES = 3;
immutable float[4] REACHES = [1.0f, 1.5f, 2.0f, 2.5f];
immutable float[4] CLARITIES = [0.5f, 1.0f, 2.0f, 4.0f];

static assert(OPEN < 0);

struct Ordinates {
    float[AXIS_COUNT][FINE_ORDINATES] along = 0;
    uint count;
    float crossing = 0;

    static Ordinates make(uint wanted) {
        Ordinates made;
        double near = sqrt(1.0 / AXIS_COUNT);
        double far = near;
        uint turns = 1;
        if (wanted == FINE_ORDINATES) {
            near = (6 - sqrt(6.0)) / 12;
            far = 1.5 - 2 * near;
            turns = AXIS_COUNT;
        }
        foreach (turn; 0 .. turns) {
            foreach (signs; 0 .. COARSE_ORDINATES) {
                foreach (axis; 0 .. AXIS_COUNT) {
                    double size = near;
                    if (axis == turn) {
                        size = far;
                    }
                    if (((signs >> axis) & 1) != 0) {
                        size = -size;
                    }
                    made.along[made.count][axis] = cast(float) size;
                }
                made.count += 1;
            }
        }
        foreach (ref ordinate; made.along[0 .. made.count]) {
            if (ordinate[0] > 0) {
                made.crossing += ordinate[0];
            }
        }
        return made;
    }

    bool isAlong(uint index, ref const float[AXIS_COUNT] wanted) const {
        return along[index][0] == wanted[0] && along[index][1] == wanted[1] && along[index][2] == wanted[2];
    }

    uint indexOf(ref const float[AXIS_COUNT] wanted) const {
        uint index = 0;
        while (index < count && !isAlong(index, wanted)) {
            index += 1;
        }
        assert(index < count);
        return index;
    }

    uint across(Corner corner, Direction direction, uint ordinate) const {
        AxisMap map = neighborAxisMap(corner, direction);
        float[AXIS_COUNT] moved;
        foreach (axis; 0 .. AXIS_COUNT) {
            float part = along[ordinate][axis];
            if (axis == direction.axis) {
                part = -part;
            }
            moved[map.to[axis]] = part;
        }
        return indexOf(moved);
    }
}

Direction sideAcross(Corner corner, Direction direction) {
    return Direction(neighborAxisMap(corner, direction).to[direction.axis], direction.sign);
}

size_t borderIndex(Axis axis, Vec3!int cell) {
    return cell[(axis + 1) % AXIS_COUNT] + cast(size_t) CHUNK_DIMENSION * cell[(axis + 2) % AXIS_COUNT];
}

struct RegionChunk {
    ChunkId id;
    ChunkSlot slot;
    uint[SIDES] beside = OUTSIDE;
    float apart = 0;
}

struct Region {
    Array!RegionChunk chunks;
    Array!float walls;
    Array!float faces;

    static Region around(ref Graph graph, Position center, float reach, ref const SurfaceColors surfaces) {
        Region made;
        HashMap!(ChunkSlot, uint) placed;
        ChunkPass pass;
        NearbyScratch scratch;
        Point!float start = center.local * Point!float.origin();
        foreach (node; scratch.collectAll(graph, center, reach + CUBE_RADIUS)) {
            foreach (index; 0 .. CORNER_COUNT) {
                Corner corner = cast(Corner) index;
                ChunkSlot slot = ChunkSlot(node.slot, corner);
                float apart = start.distance(node.transform * corner.cubeCenter);
                if (apart <= reach) {
                    if (graph.chunks.at(slot).state == ChunkState.fresh) {
                        pass.generateChunk(graph, slot);
                    }
                    placed.insert(slot, cast(uint) made.chunks.length);
                    RegionChunk chunk;
                    chunk.id = ChunkId(graph.idAt(node.slot), corner);
                    chunk.slot = slot;
                    chunk.apart = apart;
                    made.chunks.append(chunk);
                }
            }
        }
        scratch.release();
        graph.resolveAllMaterials();
        foreach (ref chunk; made.chunks.slice()) {
            foreach (direction; DIRECTIONS) {
                Maybe!ChunkSlot neighbor = graph.chunkNeighborSlot(chunk.slot, direction);
                if (neighbor.exists) {
                    const(uint)* at = placed.find(neighbor.value);
                    if (at !is null) {
                        chunk.beside[directionIndex(direction)] = *at;
                    }
                }
            }
        }
        placed.release();
        made.readCells(graph, surfaces);
        return made;
    }

    void readCells(ref const Graph graph, ref const SurfaceColors surfaces) {
        walls.resize(chunks.length * CHUNK_CELLS);
        faces.resize(chunks.length * CHUNK_CELLS * SIDES);
        foreach (index, ref chunk; chunks.slice()) {
            foreach (cell; 0 .. CHUNK_CELLS) {
                walls.ptr[index * CHUNK_CELLS + cell] = albedoOf(graph.materials(), graph.chunks.at(chunk.slot).voxels.at(cell), surfaces);
            }
        }
        foreach (index, ref chunk; chunks.slice()) {
            foreach (z; 0 .. CHUNK_DIMENSION) {
                foreach (y; 0 .. CHUNK_DIMENSION) {
                    foreach (x; 0 .. CHUNK_DIMENSION) {
                        Vec3!int cell = Vec3!int(x, y, z);
                        size_t at = (index * CHUNK_CELLS + cellIndex(CHUNK_DIMENSION, x, y, z)) * SIDES;
                        foreach (direction; DIRECTIONS) {
                            faces.ptr[at + directionIndex(direction)] = wallAcross(index, cell, direction);
                        }
                    }
                }
            }
        }
    }

    float wallAcross(size_t index, Vec3!int cell, Direction direction) const {
        Vec3!int next = cell;
        next[direction.axis] += direction.sign;
        uint neighbor = chunks.ptr[index].beside[directionIndex(direction)];
        if (next[direction.axis] != beyondBoundary(CHUNK_DIMENSION, direction.sign)) {
            return walls.ptr[index * CHUNK_CELLS + cellIndex(CHUNK_DIMENSION, next.x, next.y, next.z)];
        } else if (neighbor == OUTSIDE) {
            return OPEN;
        } else {
            Vec3!int crossed = acrossBorder(CHUNK_DIMENSION, chunks.ptr[index].id.corner, next, direction);
            return walls.ptr[neighbor * CHUNK_CELLS + cellIndex(CHUNK_DIMENSION, crossed.x, crossed.y, crossed.z)];
        }
    }

    bool isOpen(size_t cell) const {
        return walls.ptr[cell] < 0;
    }

    void release() {
        chunks.release();
        walls.release();
        faces.release();
    }
}

float albedoOf(ref const Materials materials, Material material, ref const SurfaceColors surfaces) {
    if (materials.isSeeThrough(material)) {
        return OPEN;
    } else {
        FarColor color = surfaces.colors.ptr[material.id];
        return LUMA[0] * color.red + LUMA[1] * color.green + LUMA[2] * color.blue;
    }
}

enum Walls : ubyte {
    generated,
    perfect,
}

enum Visiting : ubyte {
    forward,
    backward,
}

struct Transport {
    float reach = 0;
    float clarity = 0;
    float source = 0;
    float arriving = 0;
    uint ordinates = FINE_ORDINATES;
    Walls walls;
    Visiting visiting;
}

struct Solution {
    Array!float irradiance;
    float change = 0;
    uint sweeps;
    double milliseconds = 0;

    bool isSettled() const {
        return change <= SETTLED_CHANGE;
    }

    void release() {
        irradiance.release();
    }
}

struct Solver {
    const(Region)* region;
    Transport asked;
    Ordinates ordinates;
    ubyte[FINE_ORDINATES][SIDES][CORNER_COUNT] carried;
    Array!float leaving;
    Array!float irradiance;
    float thickness = 0;
    float change = 0;

    static Solver make(ref const Region region, Transport asked, float cellLength) {
        Solver made;
        made.region = &region;
        made.asked = asked;
        made.ordinates = Ordinates.make(asked.ordinates);
        made.thickness = cellLength / asked.clarity;
        foreach (corner; 0 .. CORNER_COUNT) {
            foreach (direction; DIRECTIONS) {
                foreach (ordinate; 0 .. made.ordinates.count) {
                    made.carried[corner][directionIndex(direction)][ordinate] = cast(ubyte) made.ordinates.across(cast(Corner) corner, direction, ordinate);
                }
            }
        }
        made.leaving.resize(region.chunks.length * SIDES * BORDER_CELLS * made.ordinates.count);
        made.irradiance.resize(region.faces.length);
        return made;
    }

    size_t leavingAt(size_t chunk, size_t side, uint ordinate) const {
        return ((chunk * SIDES + side) * ordinates.count + ordinate) * BORDER_CELLS;
    }

    float entering(size_t chunk, Vec3!int cell, Direction from, uint ordinate) const {
        const(RegionChunk)* own = &region.chunks.ptr[chunk];
        size_t side = directionIndex(from);
        uint neighbor = own.beside[side];
        if (neighbor == OUTSIDE || region.chunks.ptr[neighbor].apart > asked.reach) {
            return asked.arriving;
        } else {
            Vec3!int crossed = acrossBorder(CHUNK_DIMENSION, own.id.corner, cell, from);
            Direction across = sideAcross(own.id.corner, from);
            return leaving.ptr[leavingAt(neighbor, directionIndex(across), carried[own.id.corner][side][ordinate]) + borderIndex(across.axis, crossed)];
        }
    }

    float reflected(size_t face) const {
        final switch (asked.walls) {
            case Walls.generated:
                return region.faces.ptr[face] * irradiance.ptr[face];
            case Walls.perfect:
                return irradiance.ptr[face];
        }
    }

    void sweepChunk(size_t chunk) {
        float[CHUNK_CELLS * SIDES] gathered = 0;
        foreach (ordinate; 0 .. ordinates.count) {
            sweepOrdinate(chunk, ordinate, gathered);
        }
        size_t first = chunk * CHUNK_CELLS * SIDES;
        foreach (index, value; gathered) {
            float arrived = value / ordinates.crossing;
            change = higherOf(change, fabsf(arrived - irradiance.ptr[first + index]));
            irradiance.ptr[first + index] = arrived;
        }
    }

    void sweepOrdinate(size_t chunk, uint ordinate, ref float[CHUNK_CELLS * SIDES] gathered) {
        float[CHUNK_CELLS] radiance = 0;
        int[AXIS_COUNT] steps;
        float[AXIS_COUNT] rates;
        Direction[AXIS_COUNT] behind;
        Direction[AXIS_COUNT] ahead;
        float total = thickness;
        foreach (axis; 0 .. AXIS_COUNT) {
            rates[axis] = fabsf(ordinates.along[ordinate][axis]);
            total += rates[axis];
            behind[axis] = Direction(cast(Axis) axis, Sign.minus);
            ahead[axis] = Direction(cast(Axis) axis, Sign.plus);
            steps[axis] = 1;
            if (ordinates.along[ordinate][axis] < 0) {
                behind[axis].sign = Sign.plus;
                ahead[axis].sign = Sign.minus;
                steps[axis] = -1;
            }
        }
        size_t[AXIS_COUNT] strides = [1, CHUNK_DIMENSION, BORDER_CELLS];
        foreach (k; 0 .. CHUNK_DIMENSION) {
            foreach (j; 0 .. CHUNK_DIMENSION) {
                foreach (i; 0 .. CHUNK_DIMENSION) {
                    Vec3!int cell = Vec3!int(visitedAt(i, steps[0]), visitedAt(j, steps[1]), visitedAt(k, steps[2]));
                    size_t local = cellIndex(CHUNK_DIMENSION, cell.x, cell.y, cell.z);
                    size_t global = chunk * CHUNK_CELLS + local;
                    if (region.isOpen(global)) {
                        float sum = thickness * asked.source;
                        foreach (axis; 0 .. AXIS_COUNT) {
                            size_t face = global * SIDES + directionIndex(behind[axis]);
                            if (!(region.faces.ptr[face] < 0)) {
                                sum += rates[axis] * reflected(face);
                            } else if (cell[axis] == boundaryOf(CHUNK_DIMENSION, behind[axis].sign)) {
                                sum += rates[axis] * entering(chunk, cell, behind[axis], ordinate);
                            } else {
                                sum += rates[axis] * radiance[local - steps[axis] * cast(ptrdiff_t) strides[axis]];
                            }
                        }
                        float own = sum / total;
                        radiance[local] = own;
                        foreach (axis; 0 .. AXIS_COUNT) {
                            size_t side = directionIndex(ahead[axis]);
                            if (!(region.faces.ptr[global * SIDES + side] < 0)) {
                                gathered[local * SIDES + side] += rates[axis] * own;
                            }
                            if (cell[axis] == boundaryOf(CHUNK_DIMENSION, ahead[axis].sign)) {
                                float* border = &leaving.ptr[leavingAt(chunk, side, ordinate) + borderIndex(cast(Axis) axis, cell)];
                                change = higherOf(change, fabsf(own - *border));
                                *border = own;
                            }
                        }
                    }
                }
            }
        }
    }

    Solution solved() {
        Solution made;
        double start = nowMilliseconds();
        change = 1;
        while (change > SETTLED_CHANGE && made.sweeps < MOST_SWEEPS) {
            change = 0;
            size_t count = region.chunks.length;
            foreach (index; 0 .. count) {
                size_t chunk = index;
                if (asked.visiting == Visiting.backward) {
                    chunk = count - 1 - index;
                }
                if (region.chunks.ptr[chunk].apart <= asked.reach) {
                    sweepChunk(chunk);
                }
            }
            made.sweeps += 1;
        }
        made.change = change;
        foreach (index, ref chunk; region.chunks.slice()) {
            if (chunk.apart <= PROBE_REACH) {
                made.irradiance.appendAll(irradiance.slice()[index * CHUNK_CELLS * SIDES .. (index + 1) * CHUNK_CELLS * SIDES]);
            }
        }
        made.milliseconds = nowMilliseconds() - start;
        return made;
    }

    void release() {
        leaving.release();
        irradiance.release();
    }
}

int visitedAt(int index, int step) {
    if (step > 0) {
        return index;
    } else {
        return CHUNK_DIMENSION - 1 - index;
    }
}

struct SolveBatch {
    const(Region)* region;
    const(Transport)[] asked;
    Solution[] solutions;
    float cellLength = 0;
}

void solveJob(void* context, size_t index, uint worker) {
    SolveBatch* batch = cast(SolveBatch*) context;
    Solver solver = Solver.make(*batch.region, batch.asked[index], batch.cellLength);
    batch.solutions[index] = solver.solved();
    solver.release();
}

bool noTask(void* context, uint worker) {
    return false;
}

enum uint BOUND_SOLVES = 2 * REACHES.length * CLARITIES.length;

enum Check : ubyte {
    equilibriumInside,
    equilibriumArriving,
    backwardInside,
    backwardEscape,
    coarseInside,
    coarseEscape,
}

enum uint SOLVES = BOUND_SOLVES + Check.max + 1;

uint insideOf(size_t clarity, size_t reach) {
    return cast(uint)(2 * (clarity * REACHES.length + reach));
}

Transport[SOLVES] transports() {
    Transport[SOLVES] made;
    foreach (clarity, length; CLARITIES) {
        foreach (reach, radius; REACHES) {
            made[insideOf(clarity, reach)] = Transport(radius, length, 1, 0);
            made[insideOf(clarity, reach) + 1] = Transport(radius, length, 0, 1);
        }
    }
    float checked = REACHES[$ - 1];
    made[BOUND_SOLVES + Check.equilibriumInside] = Transport(checked, CHECKED_CLARITY, 1, 1, FINE_ORDINATES, Walls.perfect);
    made[BOUND_SOLVES + Check.equilibriumArriving] = Transport(REACHES[0], CHECKED_CLARITY, 1, 1, FINE_ORDINATES, Walls.perfect);
    made[BOUND_SOLVES + Check.backwardInside] = Transport(checked, CHECKED_CLARITY, 1, 0, FINE_ORDINATES, Walls.generated, Visiting.backward);
    made[BOUND_SOLVES + Check.backwardEscape] = Transport(checked, CHECKED_CLARITY, 0, 1, FINE_ORDINATES, Walls.generated, Visiting.backward);
    made[BOUND_SOLVES + Check.coarseInside] = Transport(checked, CHECKED_CLARITY, 1, 0, COARSE_ORDINATES);
    made[BOUND_SOLVES + Check.coarseEscape] = Transport(checked, CHECKED_CLARITY, 0, 1, COARSE_ORDINATES);
    return made;
}

struct ProbeFaces {
    Array!size_t indices;

    static ProbeFaces of(ref const Region region) {
        ProbeFaces made;
        size_t offset = 0;
        foreach (index, ref chunk; region.chunks.slice()) {
            if (chunk.apart <= PROBE_REACH) {
                foreach (cell; 0 .. CHUNK_CELLS) {
                    foreach (side; 0 .. SIDES) {
                        size_t local = cell * SIDES + side;
                        if (region.isOpen(index * CHUNK_CELLS + cell) && !(region.faces.ptr[index * CHUNK_CELLS * SIDES + local] < 0)) {
                            made.indices.append(offset + local);
                        }
                    }
                }
                offset += CHUNK_CELLS * SIDES;
            }
        }
        return made;
    }

    double meanOf(ref const Solution solution) const {
        double sum = 0;
        foreach (index; indices.slice()) {
            sum += solution.irradiance.ptr[index];
        }
        return sum / indices.length;
    }

    double mostOf(ref const Solution solution) const {
        double most = 0;
        foreach (index; indices.slice()) {
            most = higherOf(most, cast(double) solution.irradiance.ptr[index]);
        }
        return most;
    }

    double furthestFrom(ref const Solution solution, double expected) const {
        double most = 0;
        foreach (index; indices.slice()) {
            most = higherOf(most, fabs(solution.irradiance.ptr[index] - expected));
        }
        return most;
    }

    double furthestApart(ref const Solution first, ref const Solution second) const {
        double most = 0;
        foreach (index; indices.slice()) {
            most = higherOf(most, cast(double) fabsf(first.irradiance.ptr[index] - second.irradiance.ptr[index]));
        }
        return most;
    }

    double outsideBounds(ref const Solution inside, ref const Solution escape, ref const Solution widerInside, ref const Solution widerEscape) const {
        double most = 0;
        foreach (index; indices.slice()) {
            double low = inside.irradiance.ptr[index];
            double high = low + escape.irradiance.ptr[index];
            double widerLow = widerInside.irradiance.ptr[index];
            double widerHigh = widerLow + widerEscape.irradiance.ptr[index];
            most = higherOf(most, higherOf(low - widerLow, widerHigh - high));
        }
        return most;
    }

    void release() {
        indices.release();
    }
}

struct LightPlace {
    string name;
    Position at;
}

bool report(FILE* output, string law, double measured) {
    string verdict = "holds";
    if (!(measured <= CHECK_TOLERANCE)) {
        verdict = "FAILS";
    }
    fprintf(output, "  %.*s: %.*s, largest departure %.6f of %.6f allowed\n", cast(int) law.length, law.ptr, cast(int) verdict.length, verdict.ptr, measured, cast(double) CHECK_TOLERANCE);
    return measured <= CHECK_TOLERANCE;
}

bool checkPlace(FILE* output, ref Graph graph, LightPlace place, ref const SurfaceColors surfaces, WorkerPool* pool) {
    Region region = Region.around(graph, ensureExposed(graph, place.at, surfaces), REACHES[$ - 1], surfaces);
    ProbeFaces probes = ProbeFaces.of(region);
    fprintf(output, "%.*s: %zu chunks within %.2f, %zu faces probed within %.2f\n", cast(int) place.name.length, place.name.ptr, region.chunks.length, cast(double) REACHES[$ - 1], probes.indices.length, cast(double) PROBE_REACH);
    bool fitting = probes.indices.length > 0;
    if (fitting) {
        Transport[SOLVES] asked = transports();
        Solution[SOLVES] solutions;
        SolveBatch batch = SolveBatch(&region, asked[], solutions[], cast(float) cellLengthOf(graph.layout));
        ParallelJob job;
        job.run = &solveJob;
        job.context = &batch;
        job.count = SOLVES;
        pool.run(&job);
        fitting = judgePlace(output, probes, solutions);
        foreach (ref solution; solutions) {
            solution.release();
        }
    } else {
        fprintf(output, "  no face to probe\n");
    }
    probes.release();
    region.release();
    fflush(output);
    return fitting;
}

bool judgePlace(FILE* output, ref const ProbeFaces probes, ref const Solution[SOLVES] solutions) {
    bool fitting = true;
    double breach = 0;
    fprintf(output, "  clear length, reach: light from inside (mean), light that could arrive from beyond (mean, most), sweeps, ms\n");
    foreach (clarity, length; CLARITIES) {
        foreach (reach, radius; REACHES) {
            uint at = insideOf(clarity, reach);
            fprintf(output, "  %.2f %.2f: %.4f, %.4f %.4f, %u, %.0f\n", cast(double) length, cast(double) radius, probes.meanOf(solutions[at]), probes.meanOf(solutions[at + 1]), probes.mostOf(solutions[at + 1]), higherOf(solutions[at].sweeps, solutions[at + 1].sweeps), solutions[at].milliseconds + solutions[at + 1].milliseconds);
            if (reach > 0) {
                breach = higherOf(breach, probes.outsideBounds(solutions[at - 2], solutions[at - 1], solutions[at], solutions[at + 1]));
            }
        }
    }
    foreach (index, ref solution; solutions) {
        if (!solution.isSettled()) {
            fprintf(output, "  solve %zu did not settle: %u sweeps, last change %.6f\n", index, solution.sweeps, cast(double) solution.change);
            fitting = false;
        }
    }
    uint checked = insideOf(1, REACHES.length - 1);
    static assert(CLARITIES[1] == CHECKED_CLARITY);
    bool equilibrium = report(output, "equilibrium: between perfect reflectors in air at one radiance, every face receives that radiance", higherOf(probes.furthestFrom(solutions[BOUND_SOLVES + Check.equilibriumInside], 1), probes.furthestFrom(solutions[BOUND_SOLVES + Check.equilibriumArriving], 1)));
    bool refinement = report(output, "controlled approximation: a wider solve stays within the bounds of every narrower one", breach);
    bool order = report(output, "partition independence: visiting the chunks backward gives the same light", higherOf(probes.furthestApart(solutions[checked], solutions[BOUND_SOLVES + Check.backwardInside]), probes.furthestApart(solutions[checked + 1], solutions[BOUND_SOLVES + Check.backwardEscape])));
    fprintf(output, "  directions: %u in place of %u change a face's light from inside by at most %.4f and what could arrive by at most %.4f\n", COARSE_ORDINATES, FINE_ORDINATES, probes.furthestApart(solutions[checked], solutions[BOUND_SOLVES + Check.coarseInside]), probes.furthestApart(solutions[checked + 1], solutions[BOUND_SOLVES + Check.coarseEscape]));
    return fitting && equilibrium && refinement && order;
}

struct LightSample {
    ChunkId chunk;
    float sum = 0;
}

Solution solvedAt(ref Graph graph, Position at, ref const SurfaceColors surfaces, ref Array!LightSample samples) {
    Region region = Region.around(graph, ensureExposed(graph, at, surfaces), REACHES[1], surfaces);
    Solver solver = Solver.make(region, Transport(REACHES[1], CHECKED_CLARITY, 1, 0), cast(float) cellLengthOf(graph.layout));
    Solution made = solver.solved();
    size_t offset = 0;
    foreach (ref chunk; region.chunks.slice()) {
        if (chunk.apart <= PROBE_REACH) {
            LightSample sample = LightSample(chunk.id);
            foreach (value; made.irradiance.slice()[offset .. offset + CHUNK_CELLS * SIDES]) {
                sample.sum += value;
            }
            samples.append(sample);
            offset += CHUNK_CELLS * SIDES;
        }
    }
    solver.release();
    region.release();
    return made;
}

double sampledApart(ref const Array!LightSample first, ref const Array!LightSample second) {
    double most = 0;
    if (first.length != second.length) {
        most = double.infinity;
    }
    foreach (ref sample; first.slice()) {
        size_t index = 0;
        while (index < second.length && second.ptr[index].chunk != sample.chunk) {
            index += 1;
        }
        if (index < second.length) {
            most = higherOf(most, fabs(sample.sum - second.ptr[index].sum) / (CHUNK_CELLS * SIDES));
        } else {
            most = double.infinity;
        }
    }
    return most;
}

bool isExposed(ref const Region region, size_t chunk) {
    size_t cell = 0;
    while (cell < CHUNK_CELLS && !isCellExposed(region, chunk * CHUNK_CELLS + cell)) {
        cell += 1;
    }
    return cell < CHUNK_CELLS;
}

bool isCellExposed(ref const Region region, size_t cell) {
    uint side = 0;
    while (side < SIDES && region.faces.ptr[cell * SIDES + side] < 0) {
        side += 1;
    }
    return region.isOpen(cell) && side < SIDES;
}

Position ensureExposed(ref Graph graph, Position from, ref const SurfaceColors surfaces) {
    Region region = Region.around(graph, from, REACHES[$ - 1], surfaces);
    Position nearest = from;
    float apart = float.infinity;
    foreach (index, ref chunk; region.chunks.slice()) {
        if (chunk.apart < apart && isExposed(region, index)) {
            apart = chunk.apart;
            nearest = Position(chunk.id.node, Motion!float.shiftTo(chunk.id.corner.cubeCenter));
        }
    }
    region.release();
    return nearest;
}

uint findPlaces(Content* content, ref Game game, ref LightPlace[MOST_PLACES] places) {
    Ledger ledger;
    Script script = Script.make(content, &game, stderr, &ledger);
    places[0] = LightPlace("the surface nearest the start", game.characterState.position);
    places[1] = LightPlace("the surface nearest an edge under the start", game.world.graph.ensureBelowVertex(ensureStart(script), CAVE_EDGES));
    Maybe!Position under = ensureUnderGround(script, Beneath.open);
    uint count = 2;
    if (under.exists) {
        places[2] = LightPlace("the surface nearest a point in the open void", under.value);
        count = 3;
    }
    ledger.release();
    return count;
}

bool checkLoadOrder(FILE* output, Content* content, Worldgen worldgen, ref Graph loaded, const(LightPlace)[] places, ref const SurfaceColors surfaces) {
    ClientConfig config;
    Game fresh = Game.make(worldgen, config.reach, &content.worlds, &content.linkage, usableWorkers());
    fresh.supply = ChunkSupply.onDemand;
    StructureProblem problem = fresh.placeStructure();
    double most = 0;
    if (!problem.isPresent) {
        LightPlace[MOST_PLACES] found;
        uint count = findPlaces(content, fresh, found);
        foreach_reverse (index; 0 .. lowerOf(count, cast(uint) places.length)) {
            Array!LightSample first;
            Array!LightSample second;
            Solution once = solvedAt(loaded, places[index].at, surfaces, first);
            Solution again = solvedAt(fresh.world.graph, found[index].at, surfaces, second);
            most = higherOf(most, sampledApart(first, second));
            once.release();
            again.release();
            first.release();
            second.release();
        }
    }
    printProblem(output, problem);
    fresh.release();
    return report(output, "load-order independence: a world visited in the opposite order, with less of it loaded, gives each chunk the same light", most) && !problem.isPresent;
}

ExitStatus checkLightModel(Content* content, FILE* output, Worldgen worldgen) {
    ClientConfig config;
    Game game = Game.make(worldgen, config.reach, &content.worlds, &content.linkage, usableWorkers());
    game.supply = ChunkSupply.onDemand;
    StructureProblem problem = game.placeStructure();
    bool fitting = false;
    if (!problem.isPresent) {
        SurfaceColors surfaces = SurfaceColors.make(game.loaded.materials);
        WorkerPool* pool = WorkerPool.make(lowerOf(usableCores() - 1, MOST_SOLVERS - 1), TaskSource(&noTask, null));
        LightPlace[MOST_PLACES] places;
        uint count = findPlaces(content, game, places);
        fitting = true;
        fprintf(output, "check-light-model: light is the radiance of the air's own equilibrium, 1; lengths are in units, a cell is %.4f\n", cellLengthOf(game.world.graph.layout));
        foreach (place; places[0 .. count]) {
            bool held = checkPlace(output, game.world.graph, place, surfaces, pool);
            fitting = fitting && held;
        }
        bool ordered = checkLoadOrder(output, content, worldgen, game.world.graph, places[0 .. count], surfaces);
        fitting = fitting && ordered;
        pool.release();
        surfaces.release();
        problem = growthProblem(game.world.graph);
    }
    printProblem(output, problem);
    game.release();
    return exitStatus(!problem.isPresent && fitting);
}
