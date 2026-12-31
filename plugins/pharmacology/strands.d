module plugins.pharmacology.strands;

import base.maybe : Maybe, MaybeIndex;
import base.splitmix : SplitMix, unitOf;
import base.units : Time;
import base.vector3 : Vec3;
import client.world : Placement;
import common.edits : BlockRecord;
import common.material : Material;
import common.node : ChunkId, ChunkSlot, cellIndex;
import common.worldgen.palette : isGroundForPlant;
import geometry.cube : Direction;
import plugins.pharmacology.breeding : Habits, Strand, hangingPlantOf, isHanging, isStrandOf, strandOf;
import plugins.pharmacology.cycles : Growing, Life, Rooted, Shape, WildBed, WildChunk, WildPlant, bedGrowingOf, hangingGrowingOf, lifeTimeOf;
import plugins.pharmacology.lifecells : NodeGrounds, Walk, besideAlong, cellAt, downOfRising, isEditedCell, isLayeredChunk, placementOf, recordAgeOf, risingAt, upOfRising;
import plugins.pharmacology.living : GROWN_SECONDS, growthPaceAt, placeHashOf;
import plugins.pharmacology.state : pharma, pharmacy;
import plugins.session.game : Game, Held;
import plugins.session.records : CUT_RECORD, PICKED_RECORD, PLANTED_RECORD;

enum uint MOST_STRAND_CELLS = 32;
enum ulong STRAND_SALT = 0x5354_5241_4E44;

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

Shape shapeOf(ref const Habits habits, Material species, ulong place) {
    Strand strand = habits.strandOf(species);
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

bool isRipe(ref Game game, ref const StrandRoot root, Growth growth, ChunkId chunk, uint cell) {
    Maybe!Time picked = recordAgeOf(game, chunk, cell, PICKED_RECORD, root.pace);
    return !(growth.age < GROWN_SECONDS) && (!picked.exists || !(picked.value < growth.age) || !(picked.value < GROWN_SECONDS));
}

Material strandCellOf(ref Game game, ref const StrandRoot root, Growth growth, uint depth, ChunkId chunk, uint cell) {
    Time reached = GROWN_SECONDS * (cast(float)(depth - growth.from + 1) / (root.shape.cells - growth.from));
    if (root.growing.life == Life.dead || growth.age < reached) {
        return Material.none;
    } else if (root.shape.isFruitAt(depth) && isRipe(game, root, growth, chunk, cell)) {
        return game.pharmacy.habits.strandOf(root.species).fruit;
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
        if (now != Material.none && !game.pharmacy.habits.isStrandOf(root.species, now)) {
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
        if (!game.loaded.palette.isGroundForPlant(root.species, support.value.material)) {
            root.growing.life = Life.dead;
        }
        walkStrand(game, root);
    }
}

Growing plantedGrowingOf(ref Game game, ChunkId chunk, ref const BlockRecord record, Material species) {
    Time age = (game.time - record.placed) * growthPaceAt(game, chunk, record.cell);
    if (age < game.pharmacy.habits.lifeTimeOf(species)) {
        return Growing(Life.alive, age);
    } else {
        return Growing(Life.dead, age);
    }
}

Maybe!StrandRoot plantedRootOf(ref Game game, ref NodeGrounds known, ChunkId chunk, ref const BlockRecord record, Material species) {
    Placement at = placementOf(game, chunk, record.cell);
    Maybe!int rising = risingAt(game, known, at);
    if (rising.exists) {
        return Maybe!StrandRoot.of(StrandRoot(at, species, upOfRising(rising.value), game.pharmacy.habits.shapeOf(species, placeHashOf(chunk, record.cell)), plantedGrowingOf(game, chunk, record, species), growthPaceAt(game, chunk, record.cell), 1));
    } else {
        return Maybe!StrandRoot.init;
    }
}

bool isStrandHeld(ref const Game game, Placement at, Material plant) {
    Maybe!Material there = game.materialAt(at.chunk, cast(uint) cellIndex(game.world.graph.layout.dimension, at.coords.x, at.coords.y, at.coords.z));
    return there.exists && game.pharmacy.habits.isStrandOf(plant, there.value);
}

MaybeIndex!uint plantIndexOf(ref const Habits habits, ref const WildChunk wild, uint cell) {
    uint index = 0;
    while (index < wild.plants.length && !(wild.plants.ptr[index].cell == cell && habits.isHanging(wild.plants.ptr[index].species))) {
        index += 1;
    }
    if (index < wild.plants.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

MaybeIndex!uint bedIndexOf(ref const Habits habits, ref const WildChunk wild, uint cell) {
    uint index = 0;
    while (index < wild.beds.length && !(wild.beds.ptr[index].cell == cell && habits.isHanging(wild.beds.ptr[index].species))) {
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
    const(Habits)* habits = &game.pharmacy.habits;
    if (record !is null && record.tag == PLANTED_RECORD && planted.exists && (*habits).isHanging(planted.value)) {
        Maybe!StrandRoot root = plantedRootOf(game, known, at.chunk, *record, planted.value);
        if (root.exists) {
            return Maybe!Hung.of(Hung(root.value, depth, Rooted.planted));
        } else {
            return Maybe!Hung.init;
        }
    } else if (wild is null) {
        return Maybe!Hung.init;
    } else if ((*habits).plantIndexOf(*wild, cell).exists) {
        const(WildPlant)* plant = &wild.plants.ptr[(*habits).plantIndexOf(*wild, cell).value];
        return Maybe!Hung.of(Hung(StrandRoot(at, plant.species, plant.support, plant.shape, hangingGrowingOf(game, *wild, at.chunk, *plant), wild.pace, 0), depth, Rooted.wild));
    } else if ((*habits).bedIndexOf(*wild, cell).exists) {
        const(WildBed)* bed = &wild.beds.ptr[(*habits).bedIndexOf(*wild, cell).value];
        return Maybe!Hung.of(Hung(StrandRoot(at, bed.species, bed.support, (*habits).shapeOf(bed.species, placeHashOf(at.chunk, cell)), (*habits).bedGrowingOf(*wild, at.chunk, *bed, game.time), wild.pace, 0), depth, Rooted.wild));
    } else {
        return Maybe!Hung.init;
    }
}

Maybe!Hung hungAt(ref Game game, ChunkId chunk, uint cell, Material material) {
    Maybe!Material plant = game.pharmacy.habits.hangingPlantOf(material);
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
