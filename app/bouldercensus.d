module app.bouldercensus;

import core.stdc.math : asinh, cosh, sqrt;
import core.stdc.stdio : FILE, fprintf, stderr;
import app.linked : LINKAGE;
import app.script : Script, materialNamed;
import app.scripts.claims : Ledger;
import app.scripts.walk : ensureVertex;
import app.voidsites : BoulderMaterials, SEED_EDGES, Sample, sampleVoid, seedUnderSpawn;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.vector3 : Vec3;
import client.arguments : ExitStatus, exitStatus;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import client.tasks : usableWorkers;
import common.graph : Graph;
import common.neighbors : isInside;
import common.node : Chunk, ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.worldgen.climatehere : ensureBottomAt, ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.generation : Worldgen;
import common.worldgen.horospheres : Fill, Grounds, ROOT, edgeOf, ensureGrounds;
import common.worldgen.palette : isGroundForPlant;
import common.worldgen.structure : ColumnSpot, SiteFrame, columnPoint, edgeLength, sideAxis;
import contract.material : Material;
import contract.tags : KindTag, tagNamed;
import geometry.cube : CELL_STEPS;
import geometry.honeycomb : Face;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.game.config : ClientConfig;
import plugins.game.game : ChunkSupply, Game;
import plugins.game.restart : placeStructure;
import plugins.pharmacology.life : sownDownOf;

enum size_t DEFAULT_BOULDER_SAMPLES = 100;
enum size_t MOST_BOULDER_SAMPLES = 200;
enum size_t MOST_BOULDER_VERTICES = 8000;
enum uint POWER_STEPS = 64;
enum double CELL_MOMENT = 12;
enum uint REACH_BINS = 8;
enum double REACH_BIN = 0.075;
enum uint RADIUS_HALVINGS = 40;
enum float BLOCK_CLEAR_EDGES = 1.25f;
enum size_t LEAST_MEASURED_CELLS = 64;
enum uint LIBRARY_TAG = tagNamed("library:library");
immutable int[3][6] STEPS = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]];

enum Held : ubyte {
    open,
    rock,
    solid,
    unread,
}

struct Block {
    int half;
    Array!Held cells;
    Array!(Vec4!double) points;

    int side() const {
        return 2 * half;
    }

    bool isInside(int x, int y, int z) const {
        return x >= -half && x < half && y >= -half && y < half && z >= -half && z < half;
    }

    size_t indexOf(int x, int y, int z) const {
        return (cast(size_t)(z + half) * side + (y + half)) * side + (x + half);
    }

    Vec3!int cellAt(size_t index) const {
        return Vec3!int(cast(int)(index % side) - half, cast(int)(index / side % side) - half, cast(int)(index / (side * side)) - half);
    }

    void release() {
        cells.release();
        points.release();
    }
}

struct BoulderShape {
    size_t cells;
    size_t surface;
    double reach = 0;
    double elongation = 0;
    double boxShare = 0;
    double faceShare = 0;
}

struct FoundBoulder {
    SiteFrame vertex;
    Vec4!double center;
    BoulderShape shape;
    BoulderShape sphere;
    size_t touching;
    size_t atBoundary;
    size_t unread;
    size_t pieces;
    size_t cutBodies;
    size_t acrossFaces;
    size_t besideFaces;
}

size_t changesAcross(ref const Block block, const(bool)[] chosen, uint axis, int low) {
    size_t changes = 0;
    foreach (first; -block.half .. block.half) {
        foreach (second; -block.half .. block.half) {
            int[3] near = [first, second, low];
            int[3] far = [first, second, low + 1];
            near[axis] = low;
            far[axis] = low + 1;
            near[(axis + 1) % 3] = first;
            far[(axis + 1) % 3] = first;
            near[(axis + 2) % 3] = second;
            far[(axis + 2) % 3] = second;
            if (chosen[block.indexOf(near[0], near[1], near[2])] != chosen[block.indexOf(far[0], far[1], far[2])]) {
                changes += 1;
            }
        }
    }
    return changes;
}

int distanceFrom(int cell) {
    if (cell >= 0) {
        return cell;
    } else {
        return -1 - cell;
    }
}

Block readBlock(ref Script world, SiteFrame vertex, ref const BoulderMaterials rocks) {
    Graph* graph = &world.game.world.graph;
    world.game.generateWithin((*graph).ensureVertex(vertex), world.game.blockLength());
    Block block;
    block.half = graph.layout.dimension;
    Face[3] sides = [vertex.xSide, vertex.ySide, vertex.zSide()];
    byte[3] signs = [vertex.xSign, vertex.ySign, vertex.zSign];
    foreach (z; -block.half .. block.half) {
        foreach (y; -block.half .. block.half) {
            foreach (x; -block.half .. block.half) {
                int[3] along = [x, y, z];
                int[3] cell;
                uint node = vertex.node;
                foreach (axis; 0 .. 3) {
                    if ((along[axis] < 0) != (signs[axis] < 0)) {
                        node = graph.view.ensureNeighborSlot(node, sides[axis]);
                    }
                    cell[sideAxis(vertex.corner, sides[axis])] = distanceFrom(along[axis]);
                }
                const(Chunk)* chunk = graph.chunks.at(ChunkSlot(node, vertex.corner));
                Held held = Held.unread;
                if (chunk.state == ChunkState.populated) {
                    Material material = chunk.voxels.at(cellIndex(graph.layout.dimension, cell[0], cell[1], cell[2]));
                    held = heldOf(material, rocks);
                }
                block.cells.append(held);
                block.points.append(columnPoint(graph.layout, ColumnSpot(x + 0.5f, y + 0.5f, z + 0.5f)).v.as!double());
            }
        }
    }
    return block;
}

Held heldOf(Material material, ref const BoulderMaterials rocks) {
    if (rocks.isBoulder(material)) {
        return Held.rock;
    } else if (material == Material.none) {
        return Held.open;
    } else {
        return Held.solid;
    }
}

uint rootOf(ref Array!uint parents, uint cell) {
    uint at = cell;
    while (parents.ptr[at] != at) {
        parents.ptr[at] = parents.ptr[parents.ptr[at]];
        at = parents.ptr[at];
    }
    return at;
}

Maybe!size_t besideOf(ref const Block block, size_t index, int[3] step) {
    Vec3!int cell = block.cellAt(index);
    int x = cell.x + step[0];
    int y = cell.y + step[1];
    int z = cell.z + step[2];
    if (block.isInside(x, y, z)) {
        return Maybe!size_t.of(block.indexOf(x, y, z));
    } else {
        return Maybe!size_t.init;
    }
}

FoundBoulder boulderIn(ref const Block block, SiteFrame vertex, double cell) {
    FoundBoulder found;
    found.vertex = vertex;
    Array!uint parents;
    parents.resize(block.cells.length);
    foreach (index; 0 .. cast(uint) block.cells.length) {
        parents.ptr[index] = index;
    }
    foreach (index; 0 .. block.cells.length) {
        if (block.cells.ptr[index] == Held.rock) {
            foreach (step; STEPS) {
                Maybe!size_t beside = besideOf(block, index, step);
                if (beside.exists && block.cells.ptr[beside.value] == Held.rock) {
                    parents.ptr[rootOf(parents, cast(uint) beside.value)] = rootOf(parents, cast(uint) index);
                }
            }
        }
    }
    Array!uint sizes;
    sizes.resize(block.cells.length);
    sizes.slice()[] = 0;
    Array!Held reached;
    reached.resize(block.cells.length);
    reached.slice()[] = Held.open;
    foreach (index; 0 .. cast(uint) block.cells.length) {
        if (block.cells.ptr[index] == Held.rock) {
            uint root = rootOf(parents, index);
            sizes.ptr[root] += 1;
            foreach (step; STEPS) {
                if (!besideOf(block, index, step).exists) {
                    reached.ptr[root] = Held.solid;
                }
            }
        }
    }
    Maybe!uint largest;
    foreach (index; 0 .. cast(uint) block.cells.length) {
        if (block.cells.ptr[index] == Held.rock && rootOf(parents, index) == index) {
            if (reached.ptr[index] == Held.solid) {
                found.cutBodies += 1;
            } else {
                found.pieces += 1;
                if (!largest.exists || sizes.ptr[index] > sizes.ptr[largest.value]) {
                    largest = Maybe!uint.of(index);
                }
            }
        }
    }
    reached.release();
    if (largest.exists) {
        Array!bool inBoulder;
        inBoulder.resize(block.cells.length);
        foreach (index; 0 .. cast(uint) block.cells.length) {
            inBoulder.ptr[index] = block.cells.ptr[index] == Held.rock && rootOf(parents, index) == largest.value;
        }
        found.shape = shapeIn(block, inBoulder.slice(), cell);
        found.center = centroidIn(block, inBoulder.slice());
        foreach (index; 0 .. block.cells.length) {
            if (inBoulder.ptr[index]) {
                foreach (step; STEPS) {
                    Maybe!size_t beside = besideOf(block, index, step);
                    if (!beside.exists) {
                        found.atBoundary += 1;
                    } else if (block.cells.ptr[beside.value] == Held.solid) {
                        found.touching += 1;
                    } else if (block.cells.ptr[beside.value] == Held.unread) {
                        found.unread += 1;
                    }
                }
            }
        }
        found.sphere = sphereLike(block, found.center, found.shape.cells, cell);
        foreach (axis; 0 .. 3) {
            found.acrossFaces += changesAcross(block, inBoulder.slice(), axis, -1);
            found.besideFaces += changesAcross(block, inBoulder.slice(), axis, -2) + changesAcross(block, inBoulder.slice(), axis, 0);
        }
        inBoulder.release();
    }
    parents.release();
    sizes.release();
    return found;
}

Vec4!double centroidIn(ref const Block block, const(bool)[] chosen) {
    Vec4!double sum;
    foreach (index, isChosen; chosen) {
        if (isChosen) {
            sum = sum + block.points.ptr[index];
        }
    }
    return sum.toPoint().v;
}

size_t countWithin(ref const Block block, Vec4!double center, double coshRadius) {
    size_t count = 0;
    foreach (point; block.points.slice()) {
        if (-point.minkowski(center) < coshRadius) {
            count += 1;
        }
    }
    return count;
}

BoulderShape sphereLike(ref const Block block, Vec4!double center, size_t cells, double cell) {
    double least = 1;
    double most = cosh(cast(double) block.half * cell * 2);
    foreach (_; 0 .. RADIUS_HALVINGS) {
        double middle = (least + most) / 2;
        if (countWithin(block, center, middle) < cells) {
            least = middle;
        } else {
            most = middle;
        }
    }
    Array!bool inSphere;
    inSphere.resize(block.cells.length);
    foreach (index, point; block.points.slice()) {
        inSphere.ptr[index] = -point.minkowski(center) < most;
    }
    BoulderShape shape = shapeIn(block, inSphere.slice(), cell);
    inSphere.release();
    return shape;
}

bool isBlockInVoid(ref Graph graph, SiteFrame vertex) {
    Position at = graph.ensureVertex(vertex);
    float depth = -graph.view.ensurePlaneHeight(ROOT, at);
    float margin = BLOCK_CLEAR_EDGES * graph.view.edgeOf();
    return depth - margin > graph.view.ensureUndersideAt(ROOT, at) && depth + margin < graph.view.ensureBottomAt(ROOT, at);
}

bool isUnderLibrary(ref Graph graph, uint slot) {
    Grounds grounds = graph.view.ensureGrounds(slot);
    uint index = 0;
    while (index < grounds.count && graph.horospheres.tagOf(grounds.items[index].horosphere) != KindTag.of(LIBRARY_TAG)) {
        index += 1;
    }
    return index < grounds.count;
}

struct GrowthTally {
    size_t cells;
    size_t taken;
    size_t across;
    size_t offRock;
    size_t covered;
    size_t[256] coveredBy;
}

void tallyGrowth(ref Script world, SiteFrame vertex, Material growth, ref GrowthTally tally) {
    Graph* graph = &world.game.world.graph;
    ubyte dimension = graph.layout.dimension;
    Face[3] sides = [vertex.xSide, vertex.ySide, vertex.zSide()];
    foreach (octant; 0 .. 8) {
        uint node = vertex.node;
        foreach (axis; 0 .. 3) {
            if (((octant >> axis) & 1) != 0) {
                node = graph.view.ensureNeighborSlot(node, sides[axis]);
            }
        }
        ChunkSlot slot = ChunkSlot(node, vertex.corner);
        const(Chunk)* chunk = graph.chunks.at(slot);
        if (chunk.state == ChunkState.populated && !chunk.voxels.isUniform()) {
            Grounds grounds = graph.view.ensureGrounds(node);
            const(Material)[] cells = chunk.voxels.cells(dimension);
            foreach (index, material; cells) {
                if (material == growth) {
                    tally.cells += 1;
                    if (sownDownOf(world.game, grounds, slot, cells, cast(uint) index).exists) {
                        tally.taken += 1;
                    } else {
                        uint terrain = 0;
                        while (grounds.items[terrain].fill != Fill.terrain) {
                            terrain += 1;
                        }
                        Vec3!int at = Vec3!int(cast(int)(index % dimension), cast(int)(index / dimension % dimension), cast(int)(index / (dimension * dimension)));
                        Vec3!int up = CELL_STEPS[grounds.items[terrain].surface.risingNeighbor(vertex.corner, graph.layout, at)];
                        Vec3!int below = Vec3!int(at.x - up.x, at.y - up.y, at.z - up.z);
                        Vec3!int above = Vec3!int(at.x + up.x, at.y + up.y, at.z + up.z);
                        if (!isInside(dimension, below) || !isInside(dimension, above)) {
                            tally.across += 1;
                        } else if (!world.game.loaded.palette.isGroundForPlant(growth, cells[cellIndex(dimension, below.x, below.y, below.z)])) {
                            tally.offRock += 1;
                        } else {
                            tally.covered += 1;
                            tally.coveredBy[cells[cellIndex(dimension, above.x, above.y, above.z)].id] += 1;
                        }
                    }
                }
            }
        }
    }
}

struct DustTally {
    size_t tops;
    size_t dustyTops;
    size_t unders;
    size_t dustyUnders;
    size_t[256] byDust;

    void add(ref const DustTally other) {
        tops += other.tops;
        dustyTops += other.dustyTops;
        unders += other.unders;
        dustyUnders += other.dustyUnders;
        foreach (id, count; other.byDust) {
            byDust[id] += count;
        }
    }

    ubyte mostDust() const {
        ubyte most = 0;
        foreach (id, count; byDust) {
            if (count > byDust[most]) {
                most = cast(ubyte) id;
            }
        }
        return most;
    }
}

void tallyDustIn(ref Script world, ChunkSlot slot, ref const BoulderMaterials rocks, ref DustTally tally) {
    Graph* graph = &world.game.world.graph;
    ubyte dimension = graph.layout.dimension;
    const(Chunk)* chunk = graph.chunks.at(slot);
    if (chunk.state == ChunkState.populated && !chunk.voxels.isUniform()) {
        Grounds grounds = graph.view.ensureGrounds(slot.slot);
        uint terrain = 0;
        while (grounds.items[terrain].fill != Fill.terrain) {
            terrain += 1;
        }
        const(Material)[] cells = chunk.voxels.cells(dimension);
        foreach (index, material; cells) {
            if (rocks.isBoulder(material)) {
                Vec3!int at = Vec3!int(cast(int)(index % dimension), cast(int)(index / dimension % dimension), cast(int)(index / (dimension * dimension)));
                Vec3!int up = CELL_STEPS[grounds.items[terrain].surface.risingNeighbor(slot.corner, graph.layout, at)];
                Vec3!int below = Vec3!int(at.x - up.x, at.y - up.y, at.z - up.z);
                Vec3!int above = Vec3!int(at.x + up.x, at.y + up.y, at.z + up.z);
                if (isInside(dimension, above) && !rocks.isBoulder(cells[cellIndex(dimension, above.x, above.y, above.z)])) {
                    tally.tops += 1;
                    if (rocks.isDust(material)) {
                        tally.dustyTops += 1;
                        tally.byDust[material.id] += 1;
                    }
                }
                if (isInside(dimension, below) && !rocks.isBoulder(cells[cellIndex(dimension, below.x, below.y, below.z)])) {
                    tally.unders += 1;
                    if (rocks.isDust(material)) {
                        tally.dustyUnders += 1;
                    }
                }
            }
        }
    }
}

void tallyDust(ref Script world, SiteFrame vertex, ref const BoulderMaterials rocks, ref DustTally tally) {
    Graph* graph = &world.game.world.graph;
    Face[3] sides = [vertex.xSide, vertex.ySide, vertex.zSide()];
    foreach (octant; 0 .. 8) {
        uint node = vertex.node;
        foreach (axis; 0 .. 3) {
            if (((octant >> axis) & 1) != 0) {
                node = graph.view.ensureNeighborSlot(node, sides[axis]);
            }
        }
        tallyDustIn(world, ChunkSlot(node, vertex.corner), rocks, tally);
    }
}

size_t searchBoulders(ref Script world, size_t most, ref Array!FoundBoulder found) {
    Graph* graph = &world.game.world.graph;
    BoulderMaterials rocks = BoulderMaterials.read(world.game.loaded);
    double cell = edgeLength(graph.layout).value / (2 * graph.layout.dimension);
    Maybe!SiteFrame seed = seedUnderSpawn(*graph);
    world.check(seed.exists, "no vertex %d edges under a ground vertex near spawn lies in the open void", SEED_EDGES);
    size_t visited = 0;
    if (seed.exists) {
        Array!Sample samples;
        sampleVoid(*graph, seed.value, MOST_BOULDER_VERTICES, samples);
        size_t index = 0;
        while (index < samples.length && found.length < most) {
            SiteFrame vertex = samples.ptr[index].up;
            if (!isUnderLibrary(*graph, vertex.node) && isBlockInVoid(*graph, vertex)) {
                visited += 1;
                Block block = readBlock(world, vertex, rocks);
                FoundBoulder boulder = boulderIn(block, vertex, cell);
                if (boulder.shape.cells > 0) {
                    found.append(boulder);
                }
                block.release();
            }
            index += 1;
        }
        samples.release();
    }
    return visited;
}

Vec3!double tangentOf(ref const Motion!double toCenter, Vec4!double point) {
    Vec4!double moved = toCenter * point;
    double spread = sqrt(moved.c[0] * moved.c[0] + moved.c[1] * moved.c[1] + moved.c[2] * moved.c[2]);
    double factor = 1;
    if (spread > 0) {
        factor = asinh(spread) / spread;
    }
    return Vec3!double(moved.c[0] * factor, moved.c[1] * factor, moved.c[2] * factor);
}

double[3] timesInertia(ref const double[3][3] inertia, double[3] axis) {
    double[3] made = 0;
    foreach (row; 0 .. 3) {
        foreach (column; 0 .. 3) {
            made[row] += inertia[row][column] * axis[column];
        }
    }
    return made;
}

double largestRoot(ref const double[3][3] inertia, ref double[3] axis) {
    double[3] guess = [1, 0.5, 0.25];
    double root = 0;
    foreach (_; 0 .. POWER_STEPS) {
        double[3] next = timesInertia(inertia, guess);
        root = sqrt(next[0] * next[0] + next[1] * next[1] + next[2] * next[2]);
        if (root > 0) {
            guess = [next[0] / root, next[1] / root, next[2] / root];
        }
    }
    axis = guess;
    return root;
}

double elongationOf(const(Vec3!double)[] spots, double cell) {
    double[3][3] inertia = 0;
    foreach (axis; 0 .. 3) {
        inertia[axis][axis] = cell * cell / CELL_MOMENT;
    }
    foreach (spot; spots) {
        double[3] at = [spot.x, spot.y, spot.z];
        foreach (row; 0 .. 3) {
            foreach (column; 0 .. 3) {
                inertia[row][column] += at[row] * at[column] / spots.length;
            }
        }
    }
    double trace = inertia[0][0] + inertia[1][1] + inertia[2][2];
    double[3] first;
    double largest = largestRoot(inertia, first);
    foreach (row; 0 .. 3) {
        foreach (column; 0 .. 3) {
            inertia[row][column] -= largest * first[row] * first[column];
        }
    }
    double[3] second;
    double middle = largestRoot(inertia, second);
    double smallest = trace - largest - middle;
    return sqrt(largest / higherOf(smallest, double.min_normal));
}

bool isSurfaceIn(ref const Block block, const(bool)[] chosen, size_t index) {
    uint open = 0;
    foreach (step; STEPS) {
        Maybe!size_t beside = besideOf(block, index, step);
        if (!beside.exists || !chosen[beside.value]) {
            open += 1;
        }
    }
    return open > 0;
}

BoulderShape shapeIn(ref const Block block, const(bool)[] chosen, double cell) {
    BoulderShape shape;
    Vec4!double center = centroidIn(block, chosen);
    Motion!double toCenter = Motion!double.shiftTo(Point!double(center)).inverse();
    Array!(Vec3!double) spots;
    int[3] least = [block.half, block.half, block.half];
    int[3] most = [-block.half, -block.half, -block.half];
    foreach (index, isChosen; chosen) {
        if (isChosen) {
            shape.cells += 1;
            Vec3!double spot = tangentOf(toCenter, block.points.ptr[index]);
            spots.append(spot);
            shape.reach = higherOf(shape.reach, sqrt(spot.x * spot.x + spot.y * spot.y + spot.z * spot.z));
            Vec3!int at = block.cellAt(index);
            int[3] along = [at.x, at.y, at.z];
            foreach (axis; 0 .. 3) {
                least[axis] = lowerOf(least[axis], along[axis]);
                most[axis] = higherOf(most[axis], along[axis]);
            }
        }
    }
    shape.elongation = elongationOf(spots.slice(), cell);
    spots.release();
    size_t[6] faces;
    size_t onBox = 0;
    foreach (index, isChosen; chosen) {
        if (isChosen && isSurfaceIn(block, chosen, index)) {
            shape.surface += 1;
            Vec3!int at = block.cellAt(index);
            int[3] along = [at.x, at.y, at.z];
            uint touched = 0;
            foreach (axis; 0 .. 3) {
                if (along[axis] == least[axis]) {
                    faces[2 * axis] += 1;
                    touched += 1;
                }
                if (along[axis] == most[axis]) {
                    faces[2 * axis + 1] += 1;
                    touched += 1;
                }
            }
            if (touched > 0) {
                onBox += 1;
            }
        }
    }
    size_t largest = 0;
    foreach (count; faces) {
        largest = higherOf(largest, count);
    }
    if (shape.surface > 0) {
        shape.boxShare = cast(double) onBox / shape.surface;
        shape.faceShare = cast(double) largest / shape.surface;
    }
    return shape;
}

struct BoulderTally {
    size_t visited;
    size_t boulders;
    size_t measured;
    size_t[REACH_BINS] reaches;
    size_t leastCells = size_t.max;
    size_t mostCells;
    size_t allCells;
    double elongations = 0;
    double mostElongation = 0;
    size_t elongated;
    double boxShares = 0;
    double mostBox = 0;
    double faceShares = 0;
    double mostFace = 0;
    double leastReach = double.infinity;
    double mostReach = 0;
    double sphereBoxShares = 0;
    double sphereFaceShares = 0;
    double mostOverSphere = -1;
    size_t touching;
    size_t touchingCells;
    size_t atBoundary;
    size_t unread;
    size_t broken;
    size_t acrossFaces;
    size_t besideFaces;
    size_t cutBodies;
    uint across;
    double cell = 0;
    GrowthTally growth;
    DustTally dust;
    size_t[256] dustedBoulders;
    size_t bareBoulders;

    void addDust(ref const DustTally own) {
        dust.add(own);
        if (own.dustyTops == 0) {
            bareBoulders += 1;
        } else {
            dustedBoulders[own.mostDust()] += 1;
        }
    }

    void add(ref const FoundBoulder boulder) {
        BoulderShape shape = boulder.shape;
        boulders += 1;
        if (shape.cells >= LEAST_MEASURED_CELLS) {
            measured += 1;
            boxShares += shape.boxShare;
            mostBox = higherOf(mostBox, shape.boxShare);
            faceShares += shape.faceShare;
            mostFace = higherOf(mostFace, shape.faceShare);
            sphereBoxShares += boulder.sphere.boxShare;
            sphereFaceShares += boulder.sphere.faceShare;
            mostOverSphere = higherOf(mostOverSphere, shape.boxShare - boulder.sphere.boxShare);
        }
        reaches[lowerOf(cast(size_t)(shape.reach / REACH_BIN), cast(size_t)(REACH_BINS - 1))] += 1;
        leastCells = lowerOf(leastCells, shape.cells);
        mostCells = higherOf(mostCells, shape.cells);
        allCells += shape.cells;
        elongations += shape.elongation;
        mostElongation = higherOf(mostElongation, shape.elongation);
        if (shape.elongation > ELONGATED) {
            elongated += 1;
        }
        leastReach = lowerOf(leastReach, shape.reach);
        mostReach = higherOf(mostReach, shape.reach);
        if (boulder.touching > 0) {
            touching += 1;
            touchingCells += boulder.touching;
        }
        atBoundary += boulder.atBoundary;
        unread += boulder.unread;
        acrossFaces += boulder.acrossFaces;
        besideFaces += boulder.besideFaces;
        cutBodies += boulder.cutBodies;
        if (boulder.pieces > 1) {
            broken += 1;
        }
    }
}

enum double ELONGATED = 1.5;

BoulderTally tallyBoulders(ref Script world, size_t most) {
    Array!FoundBoulder found;
    BoulderTally tally;
    tally.visited = searchBoulders(world, most, found);
    tally.across = 2 * world.game.world.graph.layout.dimension;
    tally.cell = edgeLength(world.game.world.graph.layout).value / tally.across;
    BoulderMaterials rocks = BoulderMaterials.read(world.game.loaded);
    Material growth = world.game.materialNamed("base:rockglow");
    foreach (ref boulder; found.slice()) {
        tally.add(boulder);
        tallyGrowth(world, boulder.vertex, growth, tally.growth);
        DustTally own;
        tallyDust(world, boulder.vertex, rocks, own);
        tally.addDust(own);
    }
    found.release();
    return tally;
}

void printBoulderTally(FILE* output, ref const BoulderTally tally, const(const(char)[])[] materialNames) {
    size_t count = higherOf(tally.boulders, cast(size_t) 1);
    fprintf(output, "boulder-census: %zu vertices of the open void under spawn read (the block of cells around each, %u across), nearest first, leaving out vertices under a library and those whose block reaches within %.2f edges of the crust's underside or the bottom; %zu holding a boulder; a cell along an edge is %.4f units\n", tally.visited, tally.across, cast(double) BLOCK_CLEAR_EDGES, tally.boulders, tally.cell);
    fprintf(output, "  cells a boulder: least %zu, mean %.0f, most %zu; reach from its center: least %.3f, most %.3f units (%.1f to %.1f cells along an edge)\n", tally.leastCells, cast(double) tally.allCells / count, tally.mostCells, tally.leastReach, tally.mostReach, tally.leastReach / tally.cell, tally.mostReach / tally.cell);
    fprintf(output, "  boulders by reach, bins of %.3f units:", REACH_BIN);
    foreach (bin, reached; tally.reaches) {
        fprintf(output, " %.3f-%.3f: %zu", bin * REACH_BIN, (bin + 1) * REACH_BIN, reached);
    }
    fprintf(output, "\n");
    fprintf(output, "  elongation (root of the largest over the smallest principal moment): mean %.2f, most %.2f; %zu of %zu over %.1f\n", tally.elongations / count, tally.mostElongation, tally.elongated, tally.boulders, ELONGATED);
    size_t measured = higherOf(tally.measured, cast(size_t) 1);
    fprintf(output, "  of the %zu boulders of at least %zu cells, surface cells on the faces of the boulder's bounding box in the block's grid: mean %.3f, most %.3f (a box squared to the grid: 1); a ball of the same cells about the same center in the same grid: mean %.3f; most a boulder exceeds its ball by %.3f\n", tally.measured, LEAST_MEASURED_CELLS, tally.boxShares / measured, tally.mostBox, tally.sphereBoxShares / measured, tally.mostOverSphere);
    fprintf(output, "  surface cells on the largest single face of that box: mean %.3f, most %.3f (a cube: 1/6); the ball: mean %.3f\n", tally.faceShares / measured, tally.mostFace, tally.sphereFaceShares / measured);
    fprintf(output, "  boulders with a cell beside a solid block of another material: %zu (%zu sides); sides of boulder cells on the block's boundary: %zu; sides beside a cell not generated: %zu; blocks holding more than one whole body of boulder material: %zu; bodies of it cut by the blocks' boundaries, left out as not a boulder: %zu\n", tally.touching, tally.touchingCells, tally.atBoundary, tally.unread, tally.broken, tally.cutBodies);
    fprintf(output, "  neighboring cells of which one is boulder and one is not, across the three node faces through each vertex: %zu; across the planes a cell to either side of them, per plane: %.1f\n", tally.acrossFaces, tally.besideFaces / 2.0);
    GrowthTally growth = tally.growth;
    fprintf(output, "  rock growth in the blocks read: %zu cells; taken by the wild life as standing on gabbro or regolith along the world's down: %zu; not taken: the cell below or above in another chunk %zu, the cell below not ground it grows on %zu, below its ground but the cell above not open %zu", growth.cells, growth.taken, growth.across, growth.offRock, growth.covered);
    foreach (id, covers; growth.coveredBy) {
        if (covers > 0) {
            const(char)[] name = materialNames[id];
            fprintf(output, " %.*s x%zu", cast(int) name.length, name.ptr, covers);
        }
    }
    fprintf(output, "\n");
    DustTally dust = tally.dust;
    fprintf(output, "  regolith: of the boulder cells whose next cell up along the world's down is not boulder %zu, regolith %zu (%.3f); of those whose next cell down is not boulder %zu, regolith %zu (%.3f); boulders with no regolith on top %zu; boulders by the regolith most of their top wears:", dust.tops, dust.dustyTops, shareOf(dust.dustyTops, dust.tops), dust.unders, dust.dustyUnders, shareOf(dust.dustyUnders, dust.unders), tally.bareBoulders);
    foreach (id, boulders; tally.dustedBoulders) {
        if (boulders > 0) {
            const(char)[] name = materialNames[id];
            fprintf(output, " %.*s x%zu (%zu top cells)", cast(int) name.length, name.ptr, boulders, dust.byDust[id]);
        }
    }
    fprintf(output, "\n");
}

double shareOf(size_t part, size_t whole) {
    return cast(double) part / higherOf(whole, cast(size_t) 1);
}

ExitStatus printBoulderCensus(FILE* output, Worlds* worlds, Worldgen worldgen, Maybe!float samples) {
    ClientConfig config;
    Game game = Game.make(worldgen, config.reach, worlds, &LINKAGE, usableWorkers());
    game.supply = ChunkSupply.onDemand;
    StructureProblem problem = game.placeStructure();
    bool done = false;
    if (problem.isPresent) {
        fprintf(stderr, "%s\n", problem.text.ptr);
    } else {
        size_t most = DEFAULT_BOULDER_SAMPLES;
        if (samples.exists && samples.value >= 1 && samples.value <= MOST_BOULDER_SAMPLES) {
            most = cast(size_t) samples.value;
        }
        Ledger ledger;
        Script script = Script.make(&game, stderr, &ledger);
        BoulderTally tally = tallyBoulders(script, most);
        if (script.isFailed) {
            fprintf(output, "boulder-census: %s\n", script.failure.ptr);
        } else {
            printBoulderTally(output, tally, worlds.loaded.materials.names.slice());
            done = true;
        }
        ledger.release();
    }
    game.release();
    return exitStatus(done);
}
