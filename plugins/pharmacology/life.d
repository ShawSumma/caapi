module plugins.pharmacology.life;

import core.stdc.math : floor;
import base.array : Array;
import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe;
import base.splitmix : SplitMix, unitOf;
import base.units : Length, Ratio, Time;
import base.vector3 : Vec3, ZERO_VECTOR;
import client.world : Placement;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.edits : ChunkEdits;
import common.graph : Graph;
import common.neighbors : isInside;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.worldgen.horospheres : Fill, Grounds, ensureGrounds;
import common.worldgen.palette : isGroundForPlant;
import geometry.cube : Axis, CELL_STEPS, Cell, Direction, Sign;
import geometry.honeycomb : Face;
import plugins.api.api : Material;
import plugins.game.air : airAt, paceAt;
import plugins.game.around : BlockSpot, coordsOfBlock;
import plugins.game.game : Game;
import plugins.pharmacology.breeding : isPlant;
import plugins.pharmacology.player : GROWN_SECONDS, LIFE_GROWINGS, Pharma, SPREAD_EVERY, blockPosition, exhaledFrom, gatherSeedbeds, isGroundAt, pharma, placeHashOf;

enum Ratio ALIVE_SHARE = Ratio(0.5f);
enum float LIFE_REACH_BLOCKS = 32;
enum uint MOST_CAPTURES = 16;
enum uint MOST_BED_PARENTS = 4;
enum ulong LIFE_SALT = 0x4C_4946_45;
enum ulong SPROUT_SALT = 0x5350_524F_5554;

enum Life : ubyte {
    dead,
    alive,
}

struct WildPlant {
    uint cell;
    Material species;
    Direction down;
    Time quickened;
}

struct WildBed {
    uint cell;
    Material species;
    Direction down;
    uint[MOST_BED_PARENTS] parents;
    uint parentCount;
    Time quickened;
}

struct WildChunk {
    Array!WildPlant plants;
    Array!WildBed beds;
    float pace = 1;
    Ratio sprouting;

    void release() {
        plants.release();
        beds.release();
    }
}

struct LifeCycle {
    long round;
    double share = 0;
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

Time cycleTime() {
    return GROWN_SECONDS * (LIFE_GROWINGS / ALIVE_SHARE.value);
}

double turnsOf(ref const WildChunk wild, Time now, Time quickened) {
    return (cast(double) now.value * wild.pace + quickened.value) / cycleTime().value;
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

uint liveParentsOf(ref const WildChunk wild, ChunkId chunk, ref const WildBed bed, LifeCycle at) {
    double began = at.round - phaseOf(chunk, bed.cell);
    uint live = 0;
    foreach (parent; bed.parents[0 .. bed.parentCount]) {
        if (lifeOf(cycleAt(began, phaseOf(chunk, wild.plants.ptr[parent].cell))) == Life.alive) {
            live += 1;
        }
    }
    return live;
}

Life bedLifeOf(ref const WildChunk wild, ChunkId chunk, ref const WildBed bed, Time now) {
    LifeCycle at = cycleAt(turnsOf(wild, now, bed.quickened), phaseOf(chunk, bed.cell));
    double draw = unitOf(SplitMix(placeHashOf(chunk, bed.cell) ^ SPROUT_SALT ^ (cast(ulong) at.round * FIBONACCI_MULTIPLIER)).next());
    if (lifeOf(at) == Life.alive && draw < wild.sprouting.value * liveParentsOf(wild, chunk, bed, at)) {
        return Life.alive;
    } else {
        return Life.dead;
    }
}

Life plantLifeOf(ref const WildChunk wild, ChunkId chunk, ref const WildPlant plant, Time now) {
    return lifeOf(cycleAt(turnsOf(wild, now, plant.quickened), phaseOf(chunk, plant.cell)));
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

Maybe!Direction sownDownOf(ref Game game, ref const Grounds grounds, ChunkSlot slot, const(Material)[] cells, uint cell) {
    ubyte dimension = game.world.graph.layout.dimension;
    Vec3!int at = Vec3!int(cell % dimension, cell / dimension % dimension, cell / (dimension * dimension));
    Maybe!Direction down;
    foreach (index; 0 .. grounds.count) {
        if (!down.exists && grounds.items[index].fill == Fill.terrain) {
            int rising = grounds.items[index].surface.risingNeighbor(slot.corner, game.world.graph.layout, at);
            Vec3!int up = CELL_STEPS[rising];
            Vec3!int below = Vec3!int(at.x - up.x, at.y - up.y, at.z - up.z);
            Vec3!int above = Vec3!int(at.x + up.x, at.y + up.y, at.z + up.z);
            if (isInside(dimension, below) && isInside(dimension, above) && isGroundForPlant(cells[cell], cells[cellIndex(dimension, below.x, below.y, below.z)]) && cells[cellIndex(dimension, above.x, above.y, above.z)] == Material.none) {
                down = Maybe!Direction.of(downOfRising(rising));
            }
        }
    }
    return down;
}

void addParent(ref WildChunk wild, uint cell, uint parent) {
    size_t index = 0;
    while (index < wild.beds.length && wild.beds.ptr[index].cell != cell) {
        index += 1;
    }
    if (index == wild.beds.length) {
        WildPlant from = wild.plants.ptr[parent];
        wild.beds.append(WildBed(cell, from.species, from.down));
    }
    WildBed* bed = &wild.beds.ptr[index];
    assert(bed.parentCount < MOST_BED_PARENTS);
    bed.parents[bed.parentCount] = parent;
    bed.parentCount += 1;
}

void addBeds(ref Game game, ref WildChunk wild, ChunkId chunk, const(ChunkEdits)* edits) {
    ubyte dimension = game.world.graph.layout.dimension;
    uint pairs = 0;
    Array!Placement found;
    foreach (parent, ref plant; wild.plants.slice()) {
        found.clear();
        gatherSeedbeds(game, Placement(chunk, coordsOfBlock(game, BlockSpot(chunk, plant.cell))), plant.down, plant.species, found);
        foreach (bed; found.slice()) {
            uint cell = cast(uint) cellIndex(dimension, bed.coords.x, bed.coords.y, bed.coords.z);
            if (bed.chunk == chunk && cell != plant.cell && !isEditedCell(edits, cell)) {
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
    if (!held.voxels.isUniform()) {
        const(Material)[] cells = held.voxels.cells(game.world.graph.layout.dimension);
        const(ChunkEdits)* edits = game.world.graph.edits.editsOf(chunk);
        Grounds grounds = game.world.graph.view.ensureGrounds(slot.slot);
        WildChunk wild;
        foreach (index, material; cells) {
            if (isPlant(material) && !isEditedCell(edits, cast(uint) index)) {
                Maybe!Direction down = sownDownOf(game, grounds, slot, cells, cast(uint) index);
                if (down.exists) {
                    wild.plants.append(WildPlant(cast(uint) index, material, down.value));
                }
            }
        }
        if (wild.plants.length > 0) {
            addBeds(game, wild, chunk, edits);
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

void showLife(ref Game game, ChunkSlot slot, ChunkId chunk, uint cell, Material species, Direction down, Life wanted) {
    Material now = game.world.graph.chunks.at(slot).voxels.at(cell);
    Cell coords = coordsOfBlock(game, BlockSpot(chunk, cell));
    const(ChunkEdits)* edits = game.world.graph.edits.editsOf(chunk);
    final switch (wanted) {
        case Life.alive:
            if (now == Material.none && !isEditedCell(edits, cell) && isGroundAt(game.heldBeside(Placement(chunk, coords), down), species)) {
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

void layWild(ref Game game, ref const WildChunk wild, ChunkId chunk, ChunkSlot slot) {
    foreach (ref plant; wild.plants.slice()) {
        showLife(game, slot, chunk, plant.cell, plant.species, plant.down, plantLifeOf(wild, chunk, plant, game.time));
    }
    foreach (ref bed; wild.beds.slice()) {
        showLife(game, slot, chunk, bed.cell, bed.species, bed.down, bedLifeOf(wild, chunk, bed, game.time));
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
