module plugins.pharmacology.life;

import core.stdc.math : floor;
import base.array : Array;
import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe, MaybeIndex;
import base.splitmix : SplitMix, unitOf;
import base.units : Length, Ratio, Time;
import base.vector3 : Vec3, ZERO_VECTOR;
import client.world : Placement;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.edits : BlockRecord, ChunkEdits, RecordTag;
import common.graph : Graph;
import common.neighbors : chunkNeighborId, isInside;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, Voxels, cellIndex;
import common.position : Position;
import common.settings : CHUNK_DIMENSION;
import common.worldgen.generation : ChunkParams, GeneratedVoxels, MaterialPass;
import common.worldgen.horospheres : Fill, Grounds, ensureGrounds;
import common.worldgen.lineage : Lineage;
import common.worldgen.palette : isGroundForPlant;
import geometry.cube : AXIS_COUNT, Axis, CELL_STEPS, Cell, DIRECTIONS, Direction, Sign;
import geometry.honeycomb : Face;
import plugins.api.api : Material;
import plugins.game.air : airAt, paceAt;
import plugins.game.around : BlockSpot, coordsOfBlock;
import plugins.game.game : Game, Held;
import plugins.pharmacology.branching : Body, BodyCell, Flesh, Frame, MOST_LIMBS, Tissue, bodyOf, eachCell, frameOf, generatedOf, hasChildren, hasLimb, isGenerated, placeSeedOf, placedOf, planOf;
import plugins.pharmacology.breeding : Strand, budOf, branchingPlantOf, hangingPlantOf, isBodyOf, isBranching, isHanging, isPlant, isStrandOf, livesOf, strandOf;
import plugins.pharmacology.player : CUT_RECORD, GROWN_SECONDS, MENDING_RECORD, PICKED_RECORD, PLANTED_RECORD, Pharma, SPREAD_EVERY, blockPosition, exhaledFrom, growthPaceAt, isGroundAt, opposite, pharma, placeHashOf;
import plugins.pharmacology.wild : FORM_GENE;

enum Ratio ALIVE_SHARE = Ratio(0.5f);
enum float LIFE_REACH_BLOCKS = 32;
enum uint MOST_CAPTURES = 16;
enum uint MOST_BED_PARENTS = 4;
enum uint MOST_STRAND_CELLS = 32;
enum ulong LIFE_SALT = 0x4C_4946_45;
enum ulong SPROUT_SALT = 0x5350_524F_5554;
enum ulong STRAND_SALT = 0x5354_5241_4E44;
enum uint CLAIM_BITS = 64;
enum uint OCTANTS = 8;
enum size_t CLAIM_WORDS = (OCTANTS * cast(size_t) CHUNK_DIMENSION * CHUNK_DIMENSION * CHUNK_DIMENSION + CLAIM_BITS - 1) / CLAIM_BITS;

enum Life : ubyte {
    dead,
    alive,
}

enum Walk : ubyte {
    on,
    stopped,
}

enum Rooted : ubyte {
    wild,
    planted,
}

struct Shape {
    uint cells;
    uint fruits;

    bool isFruitAt(uint depth) const {
        return (fruits & (1u << depth)) != 0;
    }
}

struct WildPlant {
    uint cell;
    Material species;
    Direction support;
    Time quickened;
    Shape shape;
    uint[MOST_BED_PARENTS] parents;
    uint parentCount;
}

struct WildBed {
    uint cell;
    Material species;
    Direction support;
    uint[MOST_BED_PARENTS] parents;
    uint parentCount;
    Time quickened;
}

struct WildBranched {
    uint cell;
    Material species;
    int rising;
}

struct WildChunk {
    Array!WildPlant plants;
    Array!WildBed beds;
    Array!WildBranched branched;
    float pace = 1;
    Ratio sprouting;

    void release() {
        plants.release();
        beds.release();
        branched.release();
    }
}

enum Grown : ubyte {
    absent,
    standing,
    regrowing,
    sprouting,
}

struct LimbGrowth {
    Grown grown;
    Time since;
    int from;
    int span;
}

struct Octants {
    Maybe!ChunkId[OCTANTS] chunks;
}

struct BodyAt {
    ChunkId chunk;
    uint cell;
}

struct Branched {
    ChunkId chunk;
    uint cell;
    Material species;
    Frame frame;
    Body body;
    Octants octants;
    Rooted rooted;
    Time planted;
    float pace = 1;
}

struct Growths {
    LimbGrowth[MOST_LIMBS] limbs;
    Maybe!Time died;
}

struct BranchedCell {
    Branched organism;
    BodyCell cell;
}

struct Cut {
    ChunkId chunk;
    uint cell;
    Time at;
}

struct LifeCycle {
    long round;
    double share = 0;
}

struct Growing {
    Life life;
    Time age;
}

struct Growth {
    Time age;
    uint from;
}

struct StrandRoot {
    Placement at;
    Material species;
    Direction support;
    Shape shape;
    Growing growing;
    float pace = 1;
    uint first;
}

struct Hung {
    StrandRoot root;
    uint depth;
    Rooted rooted;
}

struct NearChunk {
    ChunkSlot slot;
    LocalFrame frame;
}

struct NearChunks {
    Array!NearChunk* found;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        if (graph.chunks.at(slot).state == ChunkState.populated) {
            found.append(NearChunk(slot, frame));
        }
    }
}

struct NodeGrounds {
    MaybeIndex!uint slot;
    Grounds grounds;

    ref const(Grounds) of(ref Game game, uint wanted) return {
        if (slot != MaybeIndex!uint.of(wanted)) {
            grounds = game.world.graph.view.ensureGrounds(wanted);
            slot = MaybeIndex!uint.of(wanted);
        }
        return grounds;
    }
}

Time cycleTimeOf(Material species) {
    return GROWN_SECONDS * (livesOf(species) / ALIVE_SHARE.value);
}

Time lifeTimeOf(Material species) {
    return GROWN_SECONDS * livesOf(species);
}

double turnsOf(ref const WildChunk wild, Material species, Time now, Time quickened) {
    return (cast(double) now.value * wild.pace + quickened.value) / cycleTimeOf(species).value;
}

double phaseOf(ChunkId chunk, uint cell) {
    return unitOf(SplitMix(placeHashOf(chunk, cell) ^ LIFE_SALT).next());
}

LifeCycle cycleAt(double turns, double phase) {
    double round = floor(turns + phase);
    return LifeCycle(cast(long) round, turns + phase - round);
}

Life lifeOf(LifeCycle at) {
    if (at.share < ALIVE_SHARE.value) {
        return Life.alive;
    } else {
        return Life.dead;
    }
}

Time ageIn(LifeCycle at, Material species) {
    return Time(cast(float)(at.share * cycleTimeOf(species).value));
}

uint liveParentsOf(ref const WildChunk wild, ChunkId chunk, uint cell, const(uint)[] parents, LifeCycle at) {
    double began = at.round - phaseOf(chunk, cell);
    uint live = 0;
    foreach (parent; parents) {
        if (lifeOf(cycleAt(began, phaseOf(chunk, wild.plants.ptr[parent].cell))) == Life.alive) {
            live += 1;
        }
    }
    return live;
}

bool isSprouted(ref const WildChunk wild, ChunkId chunk, uint cell, const(uint)[] parents, LifeCycle at) {
    double draw = unitOf(SplitMix(placeHashOf(chunk, cell) ^ SPROUT_SALT ^ (cast(ulong) at.round * FIBONACCI_MULTIPLIER)).next());
    return lifeOf(at) == Life.alive && draw < wild.sprouting.value * liveParentsOf(wild, chunk, cell, parents, at);
}

LifeCycle bedCycleOf(ref const WildChunk wild, ChunkId chunk, ref const WildBed bed, Time now) {
    return cycleAt(turnsOf(wild, bed.species, now, bed.quickened), phaseOf(chunk, bed.cell));
}

Life bedLifeOf(ref const WildChunk wild, ChunkId chunk, ref const WildBed bed, Time now) {
    if (isSprouted(wild, chunk, bed.cell, bed.parents[0 .. bed.parentCount], bedCycleOf(wild, chunk, bed, now))) {
        return Life.alive;
    } else {
        return Life.dead;
    }
}

Growing bedGrowingOf(ref const WildChunk wild, ChunkId chunk, ref const WildBed bed, Time now) {
    return Growing(bedLifeOf(wild, chunk, bed, now), ageIn(bedCycleOf(wild, chunk, bed, now), bed.species));
}

LifeCycle plantCycleOf(ref const WildChunk wild, ChunkId chunk, ref const WildPlant plant, Time now) {
    return cycleAt(turnsOf(wild, plant.species, now, plant.quickened), phaseOf(chunk, plant.cell));
}

Life plantLifeOf(ref const WildChunk wild, ChunkId chunk, ref const WildPlant plant, Time now) {
    return lifeOf(plantCycleOf(wild, chunk, plant, now));
}

Maybe!Time recordAgeOf(ref Game game, ChunkId chunk, uint cell, RecordTag tag, float pace) {
    BlockRecord* record = game.world.graph.edits.recordAt(chunk, cell);
    if (record !is null && record.tag == tag) {
        return Maybe!Time.of((game.time - record.placed) * pace);
    } else {
        return Maybe!Time.init;
    }
}

Growing hangingGrowingOf(ref Game game, ref const WildChunk wild, ChunkId chunk, ref const WildPlant plant) {
    LifeCycle at = plantCycleOf(wild, chunk, plant, game.time);
    Time age = ageIn(at, plant.species);
    Maybe!Time cut = recordAgeOf(game, chunk, plant.cell, CUT_RECORD, wild.pace);
    if (!cut.exists) {
        return Growing(lifeOf(at), age);
    } else if (cut.value < age || !isSprouted(wild, chunk, plant.cell, plant.parents[0 .. plant.parentCount], at)) {
        return Growing(Life.dead, age);
    } else {
        return Growing(Life.alive, age);
    }
}

bool isEditedCell(const(ChunkEdits)* edits, uint cell) {
    size_t index = 0;
    if (edits !is null) {
        while (index < edits.cells.length && edits.cells.ptr[index].cell != cell) {
            index += 1;
        }
        return index < edits.cells.length;
    } else {
        return false;
    }
}

Direction downOfRising(int rising) {
    if (rising % 2 == 1) {
        return Direction(cast(Axis)(rising / 2), Sign.minus);
    } else {
        return Direction(cast(Axis)(rising / 2), Sign.plus);
    }
}

Direction upOfRising(int rising) {
    if (rising % 2 == 1) {
        return Direction(cast(Axis)(rising / 2), Sign.plus);
    } else {
        return Direction(cast(Axis)(rising / 2), Sign.minus);
    }
}

Vec3!int coordsOf(ubyte dimension, uint cell) {
    return Vec3!int(cell % dimension, cell / dimension % dimension, cell / (dimension * dimension));
}

uint cellAt(ubyte dimension, Vec3!int at) {
    return cast(uint) cellIndex(dimension, at.x, at.y, at.z);
}

Maybe!int risingOf(ref const Game game, ref const Grounds grounds, ChunkSlot slot, Vec3!int at) {
    uint index = 0;
    while (index < grounds.count && grounds.items[index].fill != Fill.terrain) {
        index += 1;
    }
    if (index < grounds.count) {
        return Maybe!int.of(grounds.items[index].surface.risingNeighbor(slot.corner, game.world.graph.layout, at));
    } else {
        return Maybe!int.init;
    }
}

Maybe!int risingAt(ref Game game, ref NodeGrounds known, Placement at) {
    uint slot = game.world.graph.slotOf(at.chunk.node).value;
    return risingOf(game, known.of(game, slot), ChunkSlot(slot, at.chunk.corner), Vec3!int(at.coords.x, at.coords.y, at.coords.z));
}

Maybe!Placement besideAlong(ref Game game, ref NodeGrounds known, Placement at, Direction function(int rising) way) {
    Maybe!int rising = risingAt(game, known, at);
    if (!rising.exists) {
        return Maybe!Placement.init;
    } else {
        Maybe!Held next = game.heldBeside(at, way(rising.value));
        if (next.exists) {
            return Maybe!Placement.of(next.value.at);
        } else {
            return Maybe!Placement.init;
        }
    }
}

Maybe!Direction sownDownOf(ref Game game, ref const Grounds grounds, ChunkSlot slot, const(Material)[] cells, uint cell) {
    ubyte dimension = game.world.graph.layout.dimension;
    Vec3!int at = coordsOf(dimension, cell);
    Maybe!Direction down;
    foreach (index; 0 .. grounds.count) {
        if (!down.exists && grounds.items[index].fill == Fill.terrain) {
            int rising = grounds.items[index].surface.risingNeighbor(slot.corner, game.world.graph.layout, at);
            Vec3!int up = CELL_STEPS[rising];
            Vec3!int below = Vec3!int(at.x - up.x, at.y - up.y, at.z - up.z);
            Vec3!int above = Vec3!int(at.x + up.x, at.y + up.y, at.z + up.z);
            if (isInside(dimension, below) && isInside(dimension, above) && isGroundForPlant(cells[cell], cells[cellAt(dimension, below)]) && cells[cellAt(dimension, above)] == Material.none) {
                down = Maybe!Direction.of(downOfRising(rising));
            }
        }
    }
    return down;
}

Shape shapeOf(Material species, ulong place) {
    Strand strand = strandOf(species);
    SplitMix draws = SplitMix(place ^ STRAND_SALT);
    uint cells = strand.leastCells + cast(uint)(draws.next() % (strand.mostCells - strand.leastCells + 1));
    Shape shape = Shape(cells, 0);
    if (strand.fruit != Material.none) {
        shape.fruits = 1u << (cells - 1);
        foreach (depth; 0 .. cells - 1) {
            if (unitOf(draws.next()) < strand.fruitShare) {
                shape.fruits |= 1u << depth;
            }
        }
    }
    return shape;
}

Shape shapeBelow(ref Game game, ref const Grounds grounds, ChunkSlot slot, const(Material)[] cells, Vec3!int root, Material species) {
    ubyte dimension = game.world.graph.layout.dimension;
    Shape shape;
    Vec3!int at = root;
    Walk walk = Walk.on;
    while (walk == Walk.on && shape.cells < MOST_STRAND_CELLS) {
        if (!isInside(dimension, at) || !isStrandOf(species, cells[cellAt(dimension, at)])) {
            walk = Walk.stopped;
        } else {
            if (cells[cellAt(dimension, at)] == strandOf(species).fruit) {
                shape.fruits |= 1u << shape.cells;
            }
            shape.cells += 1;
            Maybe!int rising = risingOf(game, grounds, slot, at);
            if (rising.exists) {
                Vec3!int up = CELL_STEPS[rising.value];
                at = Vec3!int(at.x - up.x, at.y - up.y, at.z - up.z);
            } else {
                walk = Walk.stopped;
            }
        }
    }
    return shape;
}

Maybe!WildPlant hangingRootAt(ref Game game, ref const Grounds grounds, ChunkSlot slot, const(Material)[] cells, uint cell, Material species) {
    ubyte dimension = game.world.graph.layout.dimension;
    Vec3!int at = coordsOf(dimension, cell);
    Maybe!int rising = risingOf(game, grounds, slot, at);
    if (!rising.exists) {
        return Maybe!WildPlant.init;
    } else {
        Vec3!int up = CELL_STEPS[rising.value];
        Vec3!int above = Vec3!int(at.x + up.x, at.y + up.y, at.z + up.z);
        if (isInside(dimension, above) && isGroundForPlant(species, cells[cellAt(dimension, above)])) {
            return Maybe!WildPlant.of(WildPlant(cell, species, upOfRising(rising.value), Time(0), shapeBelow(game, grounds, slot, cells, at, species)));
        } else {
            return Maybe!WildPlant.init;
        }
    }
}

void addParent(ref WildChunk wild, uint cell, uint parent) {
    size_t index = 0;
    while (index < wild.beds.length && wild.beds.ptr[index].cell != cell) {
        index += 1;
    }
    if (index == wild.beds.length) {
        WildPlant from = wild.plants.ptr[parent];
        wild.beds.append(WildBed(cell, from.species, from.support));
    }
    WildBed* bed = &wild.beds.ptr[index];
    assert(bed.parentCount < MOST_BED_PARENTS);
    bed.parents[bed.parentCount] = parent;
    bed.parentCount += 1;
}

Vec3!int stepped(Vec3!int at, Direction way) {
    Vec3!int moved = at;
    moved[way.axis] += cast(int) way.sign;
    return moved;
}

bool isEmptyIn(ubyte dimension, const(Material)[] cells, Vec3!int at) {
    return isInside(dimension, at) && cells[cellAt(dimension, at)] == Material.none;
}

bool isGroundIn(ubyte dimension, const(Material)[] cells, Vec3!int at, Material species) {
    return isInside(dimension, at) && isGroundForPlant(species, cells[cellAt(dimension, at)]);
}

void addSeedbedIn(ubyte dimension, const(Material)[] cells, Vec3!int at, Direction support, Material species, ref Array!uint beds) {
    if (isGroundIn(dimension, cells, stepped(at, support), species)) {
        beds.append(cellAt(dimension, at));
    }
}

void gatherSeedbedsIn(ubyte dimension, const(Material)[] cells, Vec3!int from, Direction support, Material species, ref Array!uint beds) {
    addSeedbedIn(dimension, cells, from, support, species, beds);
    foreach (side; DIRECTIONS) {
        if (side.axis != support.axis) {
            Vec3!int beside = stepped(from, side);
            Vec3!int toward = stepped(beside, support);
            Vec3!int away = stepped(beside, opposite(support));
            if (isEmptyIn(dimension, cells, beside) && isGroundIn(dimension, cells, toward, species)) {
                beds.append(cellAt(dimension, beside));
            } else if (isEmptyIn(dimension, cells, beside) && isEmptyIn(dimension, cells, toward)) {
                addSeedbedIn(dimension, cells, toward, support, species, beds);
            } else if (isGroundIn(dimension, cells, beside, species) && isEmptyIn(dimension, cells, away)) {
                beds.append(cellAt(dimension, away));
            }
        }
    }
}

void addBeds(ref WildChunk wild, ubyte dimension, const(Material)[] cells) {
    uint pairs = 0;
    Array!uint found;
    foreach (parent, ref plant; wild.plants.slice()) {
        found.clear();
        gatherSeedbedsIn(dimension, cells, coordsOf(dimension, plant.cell), plant.support, plant.species, found);
        foreach (cell; found.slice()) {
            if (cell != plant.cell) {
                addParent(wild, cell, cast(uint) parent);
                pairs += 1;
            }
        }
    }
    found.release();
    if (pairs > 0) {
        float share = ALIVE_SHARE.value;
        float neighbours = cast(float) pairs / wild.plants.length;
        wild.sprouting = Ratio((1 - share) / (share * share * neighbours));
    }
}

bool isRootBeside(ref const WildPlant root, ref const WildPlant parent, uint cell) {
    return root.cell == cell && root.species == parent.species && root.support == parent.support;
}

void addRootParents(ref Game game, ref WildChunk wild) {
    ubyte dimension = game.world.graph.layout.dimension;
    foreach (parent, ref plant; wild.plants.slice()) {
        if (isHanging(plant.species)) {
            Vec3!int at = coordsOf(dimension, plant.cell);
            foreach (side; DIRECTIONS) {
                Vec3!int beside = at;
                beside[side.axis] += cast(int) side.sign;
                if (side.axis != plant.support.axis && isInside(dimension, beside)) {
                    size_t index = 0;
                    while (index < wild.plants.length && !isRootBeside(wild.plants.ptr[index], plant, cellAt(dimension, beside))) {
                        index += 1;
                    }
                    if (index < wild.plants.length) {
                        WildPlant* root = &wild.plants.ptr[index];
                        root.parents[root.parentCount] = cast(uint) parent;
                        root.parentCount += 1;
                    }
                }
            }
        }
    }
}

Position middleOf(ref const Game game, ChunkId chunk) {
    ubyte dimension = game.world.graph.layout.dimension;
    return blockPosition(game, chunk, cast(uint) cellIndex(dimension, dimension / 2, dimension / 2, dimension / 2));
}

float lifePaceOf(ref const Game game, ChunkId chunk) {
    return paceAt(game, middleOf(game, chunk));
}

void capture(ref Game game, ChunkSlot slot, ChunkId chunk) {
    Chunk* held = game.world.graph.chunks.existing(slot);
    held.markLayered();
    const(ChunkEdits)* edits = game.world.graph.edits.editsOf(chunk);
    if (edits !is null && edits.cells.length > 0) {
        ChunkParams params = ChunkParams.make(game.world.graph.view, slot.slot, slot.corner);
        params.materials = MaterialPass.resolving;
        GeneratedVoxels generated = params.generateVoxels();
        captureFrom(game, slot, chunk, generated.voxels);
        generated.voxels.release();
    } else {
        captureFrom(game, slot, chunk, held.voxels);
    }
}

void captureFrom(ref Game game, ChunkSlot slot, ChunkId chunk, const(Voxels) voxels) {
    ubyte dimension = game.world.graph.layout.dimension;
    if (!voxels.isUniform()) {
        const(Material)[] cells = voxels.cells(dimension);
        Grounds grounds = game.world.graph.view.ensureGrounds(slot.slot);
        WildChunk wild;
        foreach (index, material; cells) {
            Maybe!Material hanging = hangingPlantOf(material);
            if (hanging.exists) {
                Maybe!WildPlant root = hangingRootAt(game, grounds, slot, cells, cast(uint) index, hanging.value);
                if (root.exists) {
                    wild.plants.append(root.value);
                }
            } else if (isBranching(material)) {
                Maybe!WildBranched root = branchedRootAt(game, grounds, slot, cells, cast(uint) index, material);
                if (root.exists) {
                    wild.branched.append(root.value);
                }
            } else if (isPlant(material) && !branchingPlantOf(material).exists) {
                Maybe!Direction down = sownDownOf(game, grounds, slot, cells, cast(uint) index);
                if (down.exists) {
                    wild.plants.append(WildPlant(cast(uint) index, material, down.value, Time(0), Shape(1, 0)));
                }
            }
        }
        if (wild.plants.length > 0 || wild.branched.length > 0) {
            addRootParents(game, wild);
            addBeds(wild, dimension, cells);
            wild.pace = lifePaceOf(game, chunk);
            pharma(game).wilds.insert(chunk, wild);
        } else {
            wild.release();
        }
    }
}

bool isLayeredChunk(ref const Game game, ChunkId chunk) {
    const(Graph)* graph = &game.world.graph;
    if (!graph.slotOf(chunk.node).exists) {
        return false;
    } else {
        const(Chunk)* held = graph.chunks.at(ChunkSlot(graph.slotOf(chunk.node).value, chunk.corner));
        return held.state == ChunkState.populated && held.isLayered;
    }
}

void forgetUnlayered(ref Game game) {
    Pharma* own = &pharma(game);
    Array!ChunkId gone;
    foreach (ref const chunk, ref wild; own.wilds) {
        if (!isLayeredChunk(game, chunk)) {
            gone.append(chunk);
        }
    }
    foreach (chunk; gone.slice()) {
        own.wilds.find(chunk).release();
        own.wilds.remove(chunk);
    }
    gone.release();
}

void releaseWilds(ref Pharma own) {
    foreach (ref const chunk, ref wild; own.wilds) {
        wild.release();
    }
    own.wilds.release();
}

float blocksAwayOf(ref const Game game, LocalFrame frame, ChunkId chunk, uint cell) {
    Cell coords = coordsOfBlock(game, BlockSpot(chunk, cell));
    return frame.cell(game.world.graph.layout, chunk.corner, Vec3!int(coords.x, coords.y, coords.z)).distanceTo(ZERO_VECTOR) / game.blockLength().value;
}

Time quickeningAt(ref Game game, ChunkId chunk, LocalFrame frame, uint cell, Time elapsed) {
    float exhaled = exhaledFrom(game, blocksAwayOf(game, frame, chunk, cell));
    if (exhaled > 0) {
        return elapsed * (airAt(game, blockPosition(game, chunk, cell)).pressure * exhaled);
    } else {
        return Time(0);
    }
}

void quickenWild(ref Game game, ref WildChunk wild, ChunkId chunk, LocalFrame frame, Time elapsed) {
    if (exhaledFrom(game, 0) > 0) {
        foreach (ref plant; wild.plants.slice()) {
            plant.quickened = plant.quickened + quickeningAt(game, chunk, frame, plant.cell, elapsed);
        }
        foreach (ref bed; wild.beds.slice()) {
            bed.quickened = bed.quickened + quickeningAt(game, chunk, frame, bed.cell, elapsed);
        }
    }
}

void showLife(ref Game game, ChunkSlot slot, ChunkId chunk, uint cell, Material species, Direction support, Life wanted) {
    Material now = game.world.graph.chunks.at(slot).voxels.at(cell);
    Cell coords = coordsOfBlock(game, BlockSpot(chunk, cell));
    const(ChunkEdits)* edits = game.world.graph.edits.editsOf(chunk);
    final switch (wanted) {
        case Life.alive:
            if (now == Material.none && !isEditedCell(edits, cell) && isGroundAt(game.heldBeside(Placement(chunk, coords), support), species)) {
                game.world.layVoxel(slot, coords, species);
            }
            break;
        case Life.dead:
            if (now == species && !isEditedCell(edits, cell)) {
                game.world.layVoxel(slot, coords, Material.none);
            }
            break;
    }
}

bool isRipe(ref Game game, ref const StrandRoot root, Growth growth, ChunkId chunk, uint cell) {
    Maybe!Time picked = recordAgeOf(game, chunk, cell, PICKED_RECORD, root.pace);
    return !(growth.age < GROWN_SECONDS) && (!picked.exists || !(picked.value < growth.age) || !(picked.value < GROWN_SECONDS));
}

Material strandCellOf(ref Game game, ref const StrandRoot root, Growth growth, uint depth, ChunkId chunk, uint cell) {
    Time reached = GROWN_SECONDS * (cast(float)(depth - growth.from + 1) / (root.shape.cells - growth.from));
    if (root.growing.life == Life.dead || growth.age < reached) {
        return Material.none;
    } else if (root.shape.isFruitAt(depth) && isRipe(game, root, growth, chunk, cell)) {
        return strandOf(root.species).fruit;
    } else {
        return root.species;
    }
}

Walk layStrandCell(ref Game game, ref const StrandRoot root, ref Growth growth, uint depth, Placement at) {
    ubyte dimension = game.world.graph.layout.dimension;
    uint cell = cellAt(dimension, Vec3!int(at.coords.x, at.coords.y, at.coords.z));
    if (!isLayeredChunk(game, at.chunk) || isEditedCell(game.world.graph.edits.editsOf(at.chunk), cell)) {
        return Walk.stopped;
    } else {
        ChunkSlot slot = ChunkSlot(game.world.graph.slotOf(at.chunk.node).value, at.chunk.corner);
        Material now = game.world.graph.chunks.at(slot).voxels.at(cell);
        if (now != Material.none && !isStrandOf(root.species, now)) {
            return Walk.stopped;
        } else {
            Maybe!Time cut = recordAgeOf(game, at.chunk, cell, CUT_RECORD, root.pace);
            if (cut.exists && cut.value < growth.age) {
                growth = Growth(cut.value, depth);
            }
            Material wanted = strandCellOf(game, root, growth, depth, at.chunk, cell);
            if (now != wanted) {
                game.world.layVoxel(slot, at.coords, wanted);
            }
            return Walk.on;
        }
    }
}

void walkStrand(ref Game game, ref const StrandRoot root) {
    NodeGrounds known;
    Placement at = root.at;
    Growth growth = Growth(root.growing.age, 0);
    uint depth = 0;
    Walk walk = Walk.on;
    while (walk == Walk.on && depth < root.shape.cells) {
        if (depth >= root.first) {
            walk = layStrandCell(game, root, growth, depth, at);
        }
        depth += 1;
        if (walk == Walk.on && depth < root.shape.cells) {
            Maybe!Placement below = besideAlong(game, known, at, &downOfRising);
            if (below.exists) {
                at = below.value;
            } else {
                walk = Walk.stopped;
            }
        }
    }
}

void layStrand(ref Game game, StrandRoot root) {
    Maybe!Held support = game.heldBeside(root.at, root.support);
    if (support.exists) {
        if (!isGroundForPlant(root.species, support.value.material)) {
            root.growing.life = Life.dead;
        }
        walkStrand(game, root);
    }
}

Placement placementOf(ref const Game game, ChunkId chunk, uint cell) {
    return Placement(chunk, coordsOfBlock(game, BlockSpot(chunk, cell)));
}

void layWild(ref Game game, ref const WildChunk wild, ChunkId chunk, ChunkSlot slot) {
    foreach (ref plant; wild.plants.slice()) {
        if (isHanging(plant.species)) {
            layStrand(game, StrandRoot(placementOf(game, chunk, plant.cell), plant.species, plant.support, plant.shape, hangingGrowingOf(game, wild, chunk, plant), wild.pace, 0));
        } else {
            showLife(game, slot, chunk, plant.cell, plant.species, plant.support, plantLifeOf(wild, chunk, plant, game.time));
        }
    }
    foreach (ref bed; wild.beds.slice()) {
        if (isHanging(bed.species)) {
            layStrand(game, StrandRoot(placementOf(game, chunk, bed.cell), bed.species, bed.support, shapeOf(bed.species, placeHashOf(chunk, bed.cell)), bedGrowingOf(wild, chunk, bed, game.time), wild.pace, 0));
        } else {
            showLife(game, slot, chunk, bed.cell, bed.species, bed.support, bedLifeOf(wild, chunk, bed, game.time));
        }
    }
    foreach (ref entry; wild.branched.slice()) {
        Branched organism = wildBranchedOf(game, chunk, wild, entry);
        layBranched(game, organism);
    }
}

Frame frameAt(Vec3!int at, int rising) {
    Direction up = upOfRising(rising);
    return frameOf([at.x, at.y, at.z], cast(uint) up.axis, cast(int) up.sign);
}

Material fleshMaterialOf(Material species, Flesh flesh) {
    final switch (flesh) {
        case Flesh.none:
            return Material.none;
        case Flesh.stalk:
            return species;
        case Flesh.bud:
            return budOf(species);
    }
}

bool isInBlockOf(ubyte dimension, int[3] at) {
    return at[0] >= -cast(int) dimension && at[0] < dimension && at[1] >= -cast(int) dimension && at[1] < dimension && at[2] >= -cast(int) dimension && at[2] < dimension;
}

uint blockIndexOf(ubyte dimension, int[3] at) {
    uint side = 2 * dimension;
    return ((at[2] + dimension) * side + (at[1] + dimension)) * side + (at[0] + dimension);
}

Octants octantsOf(ref const Game game, ChunkId home) {
    Octants made;
    foreach (bits; 0 .. OCTANTS) {
        Maybe!ChunkId at = Maybe!ChunkId.of(home);
        foreach (axis; 0 .. AXIS_COUNT) {
            if (at.exists && ((bits >> axis) & 1) != 0) {
                at = chunkNeighborId(game.world.graph, at.value, Direction(cast(Axis) axis, Sign.minus));
            }
        }
        made.chunks[bits] = at;
    }
    return made;
}

Maybe!BodyAt bodyAtOf(ref const Branched organism, ubyte dimension, int[3] offset) {
    int[3] at = placedOf(organism.frame, offset);
    uint bits = 0;
    Vec3!int cell = Vec3!int(at[0], at[1], at[2]);
    foreach (axis; 0 .. AXIS_COUNT) {
        if (at[axis] < 0) {
            bits |= 1u << axis;
            cell[axis] = -1 - at[axis];
        }
    }
    if (isInside(dimension, cell) && organism.octants.chunks[bits].exists) {
        return Maybe!BodyAt.of(BodyAt(organism.octants.chunks[bits].value, cellAt(dimension, cell)));
    } else {
        return Maybe!BodyAt.init;
    }
}

bool isLaidIn(const(Material)[] cells, uint index, BodyCell cell, Flesh flesh, Material species) {
    return cells[index] == fleshMaterialOf(species, flesh) || (cell.tissue == Tissue.girth && isForeign(null, index, cells[index], species));
}

bool isGeneratedIn(ubyte dimension, const(Material)[] cells, ref const Frame frame, ref const Body body, Material species) {
    uint missing = 0;
    ulong[CLAIM_WORDS] claimed = 0;
    void check(BodyCell cell) {
        int[3] at = placedOf(frame, cell.at);
        Vec3!int spot = Vec3!int(at[0], at[1], at[2]);
        Flesh flesh = generatedOf(body, cell);
        if (!isInBlockOf(dimension, at)) {
            missing += 1;
        } else if (!isClaimed(claimed, blockIndexOf(dimension, at))) {
            claim(claimed, blockIndexOf(dimension, at));
            if (flesh != Flesh.none && isInside(dimension, spot) && !isLaidIn(cells, cellAt(dimension, spot), cell, flesh, species)) {
                missing += 1;
            }
        }
    }
    eachCell!check(body);
    return missing == 0;
}

Maybe!WildBranched branchedRootAt(ref Game game, ref const Grounds grounds, ChunkSlot slot, const(Material)[] cells, uint cell, Material species) {
    ubyte dimension = game.world.graph.layout.dimension;
    Vec3!int at = coordsOf(dimension, cell);
    Maybe!int rising = risingOf(game, grounds, slot, at);
    if (!rising.exists) {
        return Maybe!WildBranched.init;
    } else {
        Vec3!int up = CELL_STEPS[rising.value];
        Frame frame = frameAt(at, rising.value);
        Body body = bodyOf(planOf(placeSeedOf(frame)));
        if (isGroundIn(dimension, cells, Vec3!int(at.x - up.x, at.y - up.y, at.z - up.z), species) && isGeneratedIn(dimension, cells, frame, body, species)) {
            return Maybe!WildBranched.of(WildBranched(cell, species, rising.value));
        } else {
            return Maybe!WildBranched.init;
        }
    }
}

Branched wildBranchedOf(ref const Game game, ChunkId chunk, ref const WildChunk wild, ref const WildBranched entry) {
    Frame frame = frameAt(coordsOf(game.world.graph.layout.dimension, entry.cell), entry.rising);
    return Branched(chunk, entry.cell, entry.species, frame, bodyOf(planOf(placeSeedOf(frame))), octantsOf(game, chunk), Rooted.wild, Time(0), wild.pace);
}

Maybe!Branched plantedBranchedOf(ref Game game, ref NodeGrounds known, ChunkId chunk, ref const BlockRecord record, Material species) {
    Placement at = placementOf(game, chunk, record.cell);
    Maybe!int rising = risingAt(game, known, at);
    if (rising.exists) {
        Frame frame = frameAt(Vec3!int(at.coords.x, at.coords.y, at.coords.z), rising.value);
        return Maybe!Branched.of(Branched(chunk, record.cell, species, frame, bodyOf(planOf(record.lineage.seeds[FORM_GENE])), octantsOf(game, chunk), Rooted.planted, record.placed, growthPaceAt(game, chunk, record.cell)));
    } else {
        return Maybe!Branched.init;
    }
}

Time reachedAt(int before, int span) {
    return GROWN_SECONDS * (cast(float)(before + 1) / span);
}

bool isStepGrown(ref const LimbGrowth growth, int step, Time now, float pace) {
    final switch (growth.grown) {
        case Grown.absent:
            return false;
        case Grown.standing:
            return true;
        case Grown.regrowing:
            return step < growth.from || !((now - growth.since) * pace < reachedAt(step - growth.from, growth.span));
        case Grown.sprouting:
            return !((now - growth.since) * pace < reachedAt(growth.from + step, growth.span));
    }
}

bool isBelowLimb(uint index, uint limb) {
    uint at = index;
    while (at > limb) {
        at = (at - 1) / 2;
    }
    return at == limb && index != limb;
}

bool isTerminal(ref const Body body, ref const Growths growths, uint limb) {
    return !hasChildren(body, limb) || (growths.limbs[2 * limb + 1].grown == Grown.absent && growths.limbs[2 * limb + 2].grown == Grown.absent);
}

void regrowFrom(ref const Body body, ref Growths growths, uint limb, int step, Time at) {
    foreach (index; 0 .. MOST_LIMBS) {
        if (isBelowLimb(index, limb)) {
            growths.limbs[index] = LimbGrowth.init;
        }
    }
    int remainder = body.limbs[limb].cells - step;
    int span = remainder;
    if (hasChildren(body, limb)) {
        int longer = body.limbs[2 * limb + 1].cells;
        if (body.limbs[2 * limb + 2].cells > longer) {
            longer = body.limbs[2 * limb + 2].cells;
        }
        span += longer;
        growths.limbs[2 * limb + 1] = LimbGrowth(Grown.sprouting, at, remainder, span);
        growths.limbs[2 * limb + 2] = LimbGrowth(Grown.sprouting, at, remainder, span);
    }
    growths.limbs[limb] = LimbGrowth(Grown.regrowing, at, step, span);
}

Maybe!BodyCell bodyCellAt(ref const Game game, ref const Branched organism, ChunkId chunk, uint wanted) {
    ubyte dimension = game.world.graph.layout.dimension;
    Maybe!BodyCell found;
    void visit(BodyCell cell) {
        Maybe!BodyAt at = bodyAtOf(organism, dimension, cell.at);
        if (!found.exists && at.exists && at.value.chunk == chunk && at.value.cell == wanted) {
            found = Maybe!BodyCell.of(cell);
        }
    }
    eachCell!visit(organism.body);
    return found;
}

void applyCut(ref Game game, ref const Branched organism, ref Growths growths, Cut cut) {
    Maybe!BodyCell found = bodyCellAt(game, organism, cut.chunk, cut.cell);
    if (found.exists && !growths.died.exists) {
        BodyCell cell = found.value;
        final switch (cell.tissue) {
            case Tissue.root:
                growths.died = Maybe!Time.of(cut.at);
                break;
            case Tissue.girth:
                break;
            case Tissue.limb:
                if (isStepGrown(growths.limbs[cell.limb], cell.step, cut.at, organism.pace)) {
                    regrowFrom(organism.body, growths, cell.limb, cell.step, cut.at);
                }
                break;
        }
    }
}

void replayCuts(ref Game game, ref const Branched organism, ref Growths growths) {
    Array!Cut cuts;
    foreach (octant; organism.octants.chunks) {
        const(ChunkEdits)* edits = null;
        if (octant.exists) {
            edits = game.world.graph.edits.editsOf(octant.value);
        }
        if (edits !is null) {
            foreach (ref record; edits.records.slice()) {
                if (record.tag == CUT_RECORD) {
                    size_t index = cuts.length;
                    cuts.append(Cut(octant.value, record.cell, record.placed));
                    while (index > 0 && cuts.ptr[index].at < cuts.ptr[index - 1].at) {
                        Cut kept = cuts.ptr[index];
                        cuts.ptr[index] = cuts.ptr[index - 1];
                        cuts.ptr[index - 1] = kept;
                        index -= 1;
                    }
                }
            }
        }
    }
    foreach (cut; cuts.slice()) {
        applyCut(game, organism, growths, cut);
    }
    cuts.release();
}

Growths growthsOf(ref Game game, ref const Branched organism) {
    Growths growths;
    final switch (organism.rooted) {
        case Rooted.wild:
            foreach (index; 0 .. MOST_LIMBS) {
                if (hasLimb(organism.body, index) && isGenerated(organism.body, index)) {
                    growths.limbs[index] = LimbGrowth(Grown.standing);
                }
            }
            break;
        case Rooted.planted:
            growths.limbs[0] = LimbGrowth(Grown.sprouting, organism.planted, 0, organism.body.limbs[0].cells);
            break;
    }
    replayCuts(game, organism, growths);
    return growths;
}

bool isFleshCut(ref Game game, ref const Branched organism, BodyAt at) {
    Maybe!Time cut = recordAgeOf(game, at.chunk, at.cell, CUT_RECORD, organism.pace);
    return cut.exists && cut.value < GROWN_SECONDS;
}

Flesh fleshNow(ref Game game, ref const Branched organism, ref const Growths growths, BodyCell cell, BodyAt index) {
    if (growths.died.exists) {
        return Flesh.none;
    } else {
        final switch (cell.tissue) {
            case Tissue.root:
                return Flesh.stalk;
            case Tissue.girth:
                if (isFleshCut(game, organism, index) || !(cell.step == 0 || isStepGrown(growths.limbs[0], cell.step - 1, game.time, organism.pace))) {
                    return Flesh.none;
                } else {
                    return Flesh.stalk;
                }
            case Tissue.limb:
                if (!isStepGrown(growths.limbs[cell.limb], cell.step, game.time, organism.pace)) {
                    return Flesh.none;
                } else if (cell.step == organism.body.limbs[cell.limb].cells - 1 && isTerminal(organism.body, growths, cell.limb)) {
                    return Flesh.bud;
                } else {
                    return Flesh.stalk;
                }
        }
    }
}

bool isClaimed(ref const ulong[CLAIM_WORDS] claimed, uint cell) {
    return ((claimed[cell / CLAIM_BITS] >> (cell % CLAIM_BITS)) & 1) != 0;
}

void claim(ref ulong[CLAIM_WORDS] claimed, uint cell) {
    claimed[cell / CLAIM_BITS] |= 1UL << (cell % CLAIM_BITS);
}

bool isBlockedLimb(ulong blocked, uint limb) {
    return ((blocked >> limb) & 1) != 0;
}

bool isForeign(const(ChunkEdits)* edits, uint cell, Material held, Material species) {
    return isEditedCell(edits, cell) || (held != Material.none && !isBodyOf(species, held));
}

Material heldIn(ref const Game game, Maybe!BodyAt at) {
    if (at.exists && isLayeredChunk(game, at.value.chunk)) {
        ChunkSlot slot = ChunkSlot(game.world.graph.slotOf(at.value.chunk.node).value, at.value.chunk.corner);
        return game.world.graph.chunks.at(slot).voxels.at(at.value.cell);
    } else {
        return Material.none;
    }
}

bool isLayable(ref const Game game, Maybe!BodyAt at, Material species) {
    return at.exists && isLayeredChunk(game, at.value.chunk) && !isForeign(game.world.graph.edits.editsOf(at.value.chunk), at.value.cell, heldIn(game, at), species);
}

void layGrowths(ref Game game, ref const Branched organism, ref const Growths growths) {
    ubyte dimension = game.world.graph.layout.dimension;
    ulong blocked = 0;
    ulong[CLAIM_WORDS] claimed = 0;
    assert(dimension == CHUNK_DIMENSION);
    void visit(BodyCell cell) {
        if (cell.tissue == Tissue.limb && cell.step == 0 && cell.limb > 0 && isBlockedLimb(blocked, (cell.limb - 1) / 2)) {
            blocked |= 1UL << cell.limb;
        }
        Maybe!BodyAt at = bodyAtOf(organism, dimension, cell.at);
        uint block = blockIndexOf(dimension, placedOf(organism.frame, cell.at));
        if (!isLayable(game, at, organism.species)) {
            if (cell.tissue == Tissue.limb) {
                blocked |= 1UL << cell.limb;
            }
        } else if (!isClaimed(claimed, block)) {
            claim(claimed, block);
            Material held = heldIn(game, at);
            Material wanted = Material.none;
            if (cell.tissue == Tissue.root || !isBlockedLimb(blocked, cell.limb)) {
                wanted = fleshMaterialOf(organism.species, fleshNow(game, organism, growths, cell, at.value));
            }
            if (held != wanted) {
                ChunkSlot slot = ChunkSlot(game.world.graph.slotOf(at.value.chunk.node).value, at.value.chunk.corner);
                Vec3!int coords = coordsOf(dimension, at.value.cell);
                game.world.layVoxel(slot, Cell(cast(ubyte) coords.x, cast(ubyte) coords.y, cast(ubyte) coords.z), wanted);
            }
        }
    }
    eachCell!visit(organism.body);
}

void layBranched(ref Game game, ref const Branched organism) {
    if (isLayeredChunk(game, organism.chunk)) {
        Growths growths = growthsOf(game, organism);
        layGrowths(game, organism, growths);
    }
}

void witherBranched(ref Game game, ref const Branched organism) {
    if (isLayeredChunk(game, organism.chunk)) {
        Growths growths;
        growths.died = Maybe!Time.of(game.time);
        layGrowths(game, organism, growths);
    }
}

Maybe!BranchedCell cellOfOrganism(ref Game game, ref const Branched organism, ChunkId chunk, uint cell) {
    Maybe!BodyCell at = bodyCellAt(game, organism, chunk, cell);
    if (at.exists) {
        return Maybe!BranchedCell.of(BranchedCell(organism, at.value));
    } else {
        return Maybe!BranchedCell.init;
    }
}

Maybe!BranchedCell branchedAt(ref Game game, ChunkId chunk, uint cell, Material material) {
    Maybe!Material species = branchingPlantOf(material);
    Maybe!BranchedCell found;
    if (species.exists) {
        foreach (home; octantsOf(game, chunk).chunks) {
            if (home.exists && !found.exists) {
                found = rootedHolding(game, home.value, chunk, cell, species.value);
            }
        }
    }
    return found;
}

Maybe!BranchedCell rootedHolding(ref Game game, ChunkId home, ChunkId chunk, uint cell, Material species) {
    Maybe!BranchedCell found;
    const(WildChunk)* wild = pharma(game).wilds.find(home);
    if (wild !is null) {
        foreach (ref entry; wild.branched.slice()) {
            if (!found.exists && entry.species == species) {
                Branched organism = wildBranchedOf(game, home, *wild, entry);
                found = cellOfOrganism(game, organism, chunk, cell);
            }
        }
    }
    const(ChunkEdits)* edits = game.world.graph.edits.editsOf(home);
    if (edits !is null) {
        NodeGrounds known;
        foreach (ref record; edits.records.slice()) {
            Maybe!Material planted = game.materialAt(home, record.cell);
            if (!found.exists && record.tag == PLANTED_RECORD && planted.exists && planted.value == species) {
                Maybe!Branched organism = plantedBranchedOf(game, known, home, record, species);
                if (organism.exists) {
                    found = cellOfOrganism(game, organism.value, chunk, cell);
                }
            }
        }
    }
    return found;
}

Growing plantedGrowingOf(ref Game game, ChunkId chunk, ref const BlockRecord record, Material species) {
    Time age = (game.time - record.placed) * growthPaceAt(game, chunk, record.cell);
    if (age < lifeTimeOf(species)) {
        return Growing(Life.alive, age);
    } else {
        return Growing(Life.dead, age);
    }
}

Maybe!StrandRoot plantedRootOf(ref Game game, ref NodeGrounds known, ChunkId chunk, ref const BlockRecord record, Material species) {
    Placement at = placementOf(game, chunk, record.cell);
    Maybe!int rising = risingAt(game, known, at);
    if (rising.exists) {
        return Maybe!StrandRoot.of(StrandRoot(at, species, upOfRising(rising.value), shapeOf(species, placeHashOf(chunk, record.cell)), plantedGrowingOf(game, chunk, record, species), growthPaceAt(game, chunk, record.cell), 1));
    } else {
        return Maybe!StrandRoot.init;
    }
}

void layPlanted(ref Game game, ChunkId chunk) {
    NodeGrounds known;
    const(ChunkEdits)* edits = game.world.graph.edits.editsOf(chunk);
    if (edits !is null) {
        foreach (ref record; edits.records.slice()) {
            Maybe!Material species = game.materialAt(chunk, record.cell);
            if (record.tag == PLANTED_RECORD && species.exists && isHanging(species.value)) {
                Maybe!StrandRoot root = plantedRootOf(game, known, chunk, record, species.value);
                if (root.exists) {
                    layStrand(game, root.value);
                }
            } else if (record.tag == PLANTED_RECORD && species.exists && isBranching(species.value)) {
                Maybe!Branched organism = plantedBranchedOf(game, known, chunk, record, species.value);
                if (organism.exists) {
                    layBranched(game, organism.value);
                }
            }
        }
    }
}

bool isStrandHeld(ref const Game game, Placement at, Material plant) {
    Maybe!Material there = game.materialAt(at.chunk, cast(uint) cellIndex(game.world.graph.layout.dimension, at.coords.x, at.coords.y, at.coords.z));
    return there.exists && isStrandOf(plant, there.value);
}

MaybeIndex!uint plantIndexOf(ref const WildChunk wild, uint cell) {
    uint index = 0;
    while (index < wild.plants.length && !(wild.plants.ptr[index].cell == cell && isHanging(wild.plants.ptr[index].species))) {
        index += 1;
    }
    if (index < wild.plants.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

MaybeIndex!uint bedIndexOf(ref const WildChunk wild, uint cell) {
    uint index = 0;
    while (index < wild.beds.length && !(wild.beds.ptr[index].cell == cell && isHanging(wild.beds.ptr[index].species))) {
        index += 1;
    }
    if (index < wild.beds.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

Maybe!Hung rootedAt(ref Game game, ref NodeGrounds known, Placement at, uint depth) {
    uint cell = cast(uint) cellIndex(game.world.graph.layout.dimension, at.coords.x, at.coords.y, at.coords.z);
    BlockRecord* record = game.world.graph.edits.recordAt(at.chunk, cell);
    Maybe!Material planted = game.materialAt(at.chunk, cell);
    const(WildChunk)* wild = pharma(game).wilds.find(at.chunk);
    if (record !is null && record.tag == PLANTED_RECORD && planted.exists && isHanging(planted.value)) {
        Maybe!StrandRoot root = plantedRootOf(game, known, at.chunk, *record, planted.value);
        if (root.exists) {
            return Maybe!Hung.of(Hung(root.value, depth, Rooted.planted));
        } else {
            return Maybe!Hung.init;
        }
    } else if (wild is null) {
        return Maybe!Hung.init;
    } else if (plantIndexOf(*wild, cell).exists) {
        const(WildPlant)* plant = &wild.plants.ptr[plantIndexOf(*wild, cell).value];
        return Maybe!Hung.of(Hung(StrandRoot(at, plant.species, plant.support, plant.shape, hangingGrowingOf(game, *wild, at.chunk, *plant), wild.pace, 0), depth, Rooted.wild));
    } else if (bedIndexOf(*wild, cell).exists) {
        const(WildBed)* bed = &wild.beds.ptr[bedIndexOf(*wild, cell).value];
        return Maybe!Hung.of(Hung(StrandRoot(at, bed.species, bed.support, shapeOf(bed.species, placeHashOf(at.chunk, cell)), bedGrowingOf(*wild, at.chunk, *bed, game.time), wild.pace, 0), depth, Rooted.wild));
    } else {
        return Maybe!Hung.init;
    }
}

Maybe!Hung hungAt(ref Game game, ChunkId chunk, uint cell, Material material) {
    Maybe!Material plant = hangingPlantOf(material);
    if (!plant.exists) {
        return Maybe!Hung.init;
    } else {
        NodeGrounds known;
        Placement at = placementOf(game, chunk, cell);
        uint depth = 0;
        Maybe!Placement above = besideAlong(game, known, at, &upOfRising);
        while (above.exists && depth < MOST_STRAND_CELLS && isStrandHeld(game, above.value, plant.value)) {
            at = above.value;
            depth += 1;
            above = besideAlong(game, known, at, &upOfRising);
        }
        Maybe!Hung hung = rootedAt(game, known, at, depth);
        if (hung.exists && hung.value.root.species == plant.value) {
            return hung;
        } else {
            return Maybe!Hung.init;
        }
    }
}

void relay(ref Game game, ref const Hung hung) {
    NodeGrounds known;
    Maybe!Hung again = rootedAt(game, known, hung.root.at, 0);
    if (again.exists) {
        layStrand(game, again.value.root);
    }
}

Material generatedMaterialAt(ref Game game, ChunkId chunk, uint cell) {
    ChunkParams params = ChunkParams.make(game.world.graph.view, game.world.graph.slotOf(chunk.node).value, chunk.corner);
    params.materials = MaterialPass.resolving;
    GeneratedVoxels generated = params.generateVoxels();
    Material made = generated.voxels.at(cell);
    generated.voxels.release();
    return made;
}

void keepMending(ref Game game, ChunkId chunk, uint cell, Material broken) {
    Lineage kept;
    kept.seeds[0] = broken.id;
    game.world.graph.edits.unrecord(chunk, cell);
    game.world.graph.edits.keepRecord(chunk, BlockRecord(kept, game.time, cell, MENDING_RECORD));
}

void tendMending(ref Game game, ChunkSlot slot, ChunkId chunk) {
    const(ChunkEdits)* edits = game.world.graph.edits.editsOf(chunk);
    if (edits !is null) {
        Array!uint mended;
        foreach (ref record; edits.records.slice()) {
            if (record.tag == MENDING_RECORD && !isEditedCell(edits, record.cell)) {
                Material grown = Material(cast(ubyte) record.lineage.seeds[0]);
                Material now = game.world.graph.chunks.at(slot).voxels.at(record.cell);
                Cell coords = coordsOfBlock(game, BlockSpot(chunk, record.cell));
                if ((game.time - record.placed) * growthPaceAt(game, chunk, record.cell) < GROWN_SECONDS) {
                    if (now == grown) {
                        game.world.layVoxel(slot, coords, Material.none);
                    }
                } else {
                    if (now == Material.none) {
                        game.world.layVoxel(slot, coords, grown);
                    }
                    mended.append(record.cell);
                }
            }
        }
        foreach (cell; mended.slice()) {
            game.world.graph.edits.dropRecord(chunk, cell);
        }
        mended.release();
    }
}

void tendWild(ref Game game, Time elapsed) {
    forgetUnlayered(game);
    Array!NearChunk near;
    NearChunks gatherer = NearChunks(&near);
    visitCells(game.world.graph, game.characterState.position, Length(LIFE_REACH_BLOCKS * game.blockLength().value), gatherer);
    uint captured = 0;
    foreach (ref found; near.slice()) {
        ChunkId chunk = ChunkId(game.world.graph.idAt(found.slot.slot), found.slot.corner);
        if (!game.world.graph.chunks.at(found.slot).isLayered && captured < MOST_CAPTURES) {
            capture(game, found.slot, chunk);
            captured += 1;
        }
        WildChunk* wild = pharma(game).wilds.find(chunk);
        if (wild !is null) {
            quickenWild(game, *wild, chunk, found.frame, elapsed);
            layWild(game, *wild, chunk, found.slot);
        }
        if (game.world.graph.chunks.at(found.slot).isLayered) {
            tendMending(game, found.slot, chunk);
        }
    }
    foreach (ref found; near.slice()) {
        layPlanted(game, ChunkId(game.world.graph.idAt(found.slot.slot), found.slot.corner));
    }
    near.release();
}

void liveWild(ref Game game, Time dt) {
    Pharma* own = &pharma(game);
    own.wildOwed = own.wildOwed + dt;
    if (own.wildOwed >= SPREAD_EVERY) {
        Time elapsed = own.wildOwed;
        own.wildOwed = Time(0);
        tendWild(game, elapsed);
    }
}
