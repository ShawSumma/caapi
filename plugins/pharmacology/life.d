module plugins.pharmacology.life;

import base.array : Array;
import base.maybe : Maybe;
import base.units : Length, Ratio, Time;
import base.vector3 : Vec3, ZERO_VECTOR;
import client.world : Placement;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.edits : BlockRecord, ChunkEdits;
import common.graph : Graph;
import common.neighbors : isInside;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, Voxels, cellIndex;
import common.position : Position;
import common.worldgen.generation : ChunkParams, GeneratedVoxels, MaterialPass;
import common.worldgen.horospheres : Fill, Grounds, ensureGrounds;
import common.worldgen.lineage : Lineage;
import common.worldgen.palette : Palette, isGroundForPlant;
import contract.material : Material;
import geometry.cube : CELL_STEPS, Cell, DIRECTIONS, Direction;
import geometry.honeycomb : Face;
import plugins.game.air : airAt, paceAt;
import plugins.game.around : BlockSpot, coordsOfBlock;
import plugins.game.game : Game;
import plugins.game.records : MENDING_RECORD, PLANTED_RECORD;
import plugins.pharmacology.bodies : Branched, branchedRootAt, layBranched, plantedBranchedOf, wildBranchedOf;
import plugins.pharmacology.breeding : Habits, branchingPlantOf, hangingPlantOf, isBranching, isHanging, isPlant, isStrandOf, strandOf;
import plugins.pharmacology.cycles : ALIVE_SHARE, Life, MOST_BED_PARENTS, Shape, WildBed, WildBranched, WildChunk, WildPlant, bedGrowingOf, bedLifeOf, hangingGrowingOf, plantLifeOf;
import plugins.pharmacology.lifecells : NodeGrounds, Walk, cellAt, coordsOf, downOfRising, isEditedCell, isLayeredChunk, placementOf, risingOf, stepped, upOfRising;
import plugins.pharmacology.living : GROWN_SECONDS, SPREAD_EVERY, blockPosition, gatherSeedbeds, growthPaceAt, isGroundAt, placeHashOf;
import plugins.pharmacology.state : Pharma, exhaledFrom, pharma, pharmacy;
import plugins.pharmacology.strands : MOST_STRAND_CELLS, StrandRoot, layStrand, plantedRootOf, shapeOf;

enum float LIFE_REACH_BLOCKS = 32;
enum uint MOST_CAPTURES = 16;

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
            if (isInside(dimension, below) && isInside(dimension, above) && game.loaded.palette.isGroundForPlant(cells[cell], cells[cellAt(dimension, below)]) && cells[cellAt(dimension, above)] == Material.none) {
                down = Maybe!Direction.of(downOfRising(rising));
            }
        }
    }
    return down;
}

Shape shapeBelow(ref Game game, ref const Grounds grounds, ChunkSlot slot, const(Material)[] cells, Vec3!int root, Material species) {
    ubyte dimension = game.world.graph.layout.dimension;
    Shape shape;
    Vec3!int at = root;
    Walk walk = Walk.on;
    while (walk == Walk.on && shape.cells < MOST_STRAND_CELLS) {
        if (!isInside(dimension, at) || !game.pharmacy.habits.isStrandOf(species, cells[cellAt(dimension, at)])) {
            walk = Walk.stopped;
        } else {
            if (cells[cellAt(dimension, at)] == game.pharmacy.habits.strandOf(species).fruit) {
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
        if (isInside(dimension, above) && game.loaded.palette.isGroundForPlant(species, cells[cellAt(dimension, above)])) {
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

struct CellSeen {
    Vec3!int at;
    Material material;
}

void gatherSeedbedsIn(ref const Palette palette, ubyte dimension, const(Material)[] cells, Vec3!int from, Direction support, Material species, ref Array!uint beds) {
    Maybe!CellSeen beside(Vec3!int at, Direction way) {
        Vec3!int next = stepped(at, way);
        if (isInside(dimension, next)) {
            return Maybe!CellSeen.of(CellSeen(next, cells[cellAt(dimension, next)]));
        } else {
            return Maybe!CellSeen.init;
        }
    }
    void keep(Vec3!int at) {
        beds.append(cellAt(dimension, at));
    }
    gatherSeedbeds!(CellSeen, beside, keep)(palette, from, support, species);
}

void addBeds(ref const Palette palette, ref WildChunk wild, ubyte dimension, const(Material)[] cells) {
    uint pairs = 0;
    Array!uint found;
    foreach (parent, ref plant; wild.plants.slice()) {
        found.clear();
        gatherSeedbedsIn(palette, dimension, cells, coordsOf(dimension, plant.cell), plant.support, plant.species, found);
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
        if (game.pharmacy.habits.isHanging(plant.species)) {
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
            Maybe!Material hanging = game.pharmacy.habits.hangingPlantOf(material);
            if (hanging.exists) {
                Maybe!WildPlant root = hangingRootAt(game, grounds, slot, cells, cast(uint) index, hanging.value);
                if (root.exists) {
                    wild.plants.append(root.value);
                }
            } else if (game.pharmacy.habits.isBranching(material)) {
                Maybe!WildBranched root = branchedRootAt(game, grounds, slot, cells, cast(uint) index, material);
                if (root.exists) {
                    wild.branched.append(root.value);
                }
            } else if (game.pharmacy.habits.isPlant(material) && !game.pharmacy.habits.branchingPlantOf(material).exists) {
                Maybe!Direction down = sownDownOf(game, grounds, slot, cells, cast(uint) index);
                if (down.exists) {
                    wild.plants.append(WildPlant(cast(uint) index, material, down.value, Time(0), Shape(1, 0)));
                }
            }
        }
        if (wild.plants.length > 0 || wild.branched.length > 0) {
            addRootParents(game, wild);
            addBeds(game.loaded.palette, wild, dimension, cells);
            wild.pace = lifePaceOf(game, chunk);
            pharma(game).wilds.insert(chunk, wild);
        } else {
            wild.release();
        }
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
            if (now == Material.none && !isEditedCell(edits, cell) && game.loaded.palette.isGroundAt(game.heldBeside(Placement(chunk, coords), support), species)) {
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
    const(Habits)* habits = &game.pharmacy.habits;
    foreach (ref plant; wild.plants.slice()) {
        if ((*habits).isHanging(plant.species)) {
            layStrand(game, StrandRoot(placementOf(game, chunk, plant.cell), plant.species, plant.support, plant.shape, hangingGrowingOf(game, wild, chunk, plant), wild.pace, 0));
        } else {
            showLife(game, slot, chunk, plant.cell, plant.species, plant.support, (*habits).plantLifeOf(wild, chunk, plant, game.time));
        }
    }
    foreach (ref bed; wild.beds.slice()) {
        if ((*habits).isHanging(bed.species)) {
            layStrand(game, StrandRoot(placementOf(game, chunk, bed.cell), bed.species, bed.support, (*habits).shapeOf(bed.species, placeHashOf(chunk, bed.cell)), (*habits).bedGrowingOf(wild, chunk, bed, game.time), wild.pace, 0));
        } else {
            showLife(game, slot, chunk, bed.cell, bed.species, bed.support, (*habits).bedLifeOf(wild, chunk, bed, game.time));
        }
    }
    foreach (ref entry; wild.branched.slice()) {
        Branched organism = wildBranchedOf(game, chunk, wild, entry);
        layBranched(game, organism);
    }
}

void layPlanted(ref Game game, ChunkId chunk) {
    NodeGrounds known;
    const(ChunkEdits)* edits = game.world.graph.edits.editsOf(chunk);
    if (edits !is null) {
        foreach (ref record; edits.records.slice()) {
            Maybe!Material species = game.materialAt(chunk, record.cell);
            if (record.tag == PLANTED_RECORD && species.exists && game.pharmacy.habits.isHanging(species.value)) {
                Maybe!StrandRoot root = plantedRootOf(game, known, chunk, record, species.value);
                if (root.exists) {
                    layStrand(game, root.value);
                }
            } else if (record.tag == PLANTED_RECORD && species.exists && game.pharmacy.habits.isBranching(species.value)) {
                Maybe!Branched organism = plantedBranchedOf(game, known, chunk, record, species.value);
                if (organism.exists) {
                    layBranched(game, organism.value);
                }
            }
        }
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
