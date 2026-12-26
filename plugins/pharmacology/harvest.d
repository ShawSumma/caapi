module plugins.pharmacology.harvest;

import core.stdc.math : roundf;
import base.maybe : Maybe;
import base.stdio : printed;
import base.units : Ratio, Time;
import client.world : Placement;
import common.edits : BlockRecord, RecordTag;
import common.material : nameHashOf;
import common.node : ChunkId, cellIndex;
import common.position : Position;
import common.worldgen.grown : grownPlantAt;
import common.worldgen.lineage : Heft, Lineage, TENTHS;
import contract.material : Material;
import geometry.lorentz : Point;
import plugins.branching.branching : Tissue;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : ItemKind, itemOf;
import plugins.game.air : airAt;
import plugins.game.around : BlockSpot, coordsOfBlock;
import plugins.game.game : Game;
import plugins.game.names : materialName;
import plugins.game.notes : NOTE_CAPACITY;
import plugins.game.records : COLLECTOR_RECORD, CUT_RECORD, PICKED_RECORD, PLACED_LIVING_RECORD, PLANTED_RECORD;
import plugins.pharmacology.bodies : Branched, BranchedCell, branchedAt, layBranched, witherBranched;
import plugins.pharmacology.breeding : branchingPlantOf, expressionIn, hangingPlantOf, isLiving, isPlant, mixtureOf, strandOf;
import plugins.pharmacology.compounds : PLANT_DOSE, scanReceptors;
import plugins.pharmacology.cycles : Life, Rooted;
import plugins.pharmacology.drips : dropDrip, isDrip, keepDrip;
import plugins.pharmacology.grounds : CompoundMark, marksGivenAt;
import plugins.pharmacology.life : generatedMaterialAt, keepMending;
import plugins.pharmacology.lifecells : NodeGrounds, downOfRising, risingAt;
import plugins.pharmacology.living : GROWN_SECONDS, blockPosition, growthPaceAt, heftAt, isGroundAt, placeHashOf;
import plugins.pharmacology.organism : Organism;
import plugins.pharmacology.state : LivingReading, NAME_CAPACITY, Ripeness, Told, hasAssay, isRipened, organism, pharma, pharmacy;
import plugins.pharmacology.strands : Hung, StrandRoot, hungAt, layStrand, relay;
import plugins.pharmacology.taps : keepTap;
import plugins.pharmacology.wild : cellGenes, irradiated, speciesGenes;

enum float MOST_EXTRA_YIELD = 2;
enum int MOST_TENTHS_APART = 1;

struct LivingGenes {
    Lineage genes;
    Time left;
    Material species;
    Ripeness growth;
    Heft bred;
}

bool isPlantedRoot(ref const BranchedCell at) {
    return at.organism.rooted == Rooted.planted && at.cell.tissue == Tissue.root;
}

bool broke(ref Game game, ref Inventory into, ChunkId chunk, uint cell, Material broken) {
    Maybe!Hung hung = hungAt(game, chunk, cell, broken);
    Maybe!BranchedCell branched = branchedAt(game, chunk, cell, broken);
    if (hung.exists && !(hung.value.rooted == Rooted.planted && hung.value.depth == 0)) {
        cutStrand(game, into, hung.value, chunk, cell, broken);
        return true;
    } else if (branched.exists && !isPlantedRoot(branched.value)) {
        cutBranched(game, into, branched.value, chunk, cell, broken);
        return true;
    } else {
        Maybe!LivingGenes genes = livingGenesAt(game, chunk, cell, broken);
        if (genes.exists) {
            harvest(game, into, genes.value, chunk, cell);
        }
        if (hung.exists) {
            Hung withered = hung.value;
            withered.root.growing.life = Life.dead;
            layStrand(game, withered.root);
        }
        if (branched.exists) {
            witherBranched(game, branched.value.organism);
        }
        if (broken == game.pharmacy.machines.collectorBlock || broken == game.pharmacy.machines.tapBlock || game.pharmacy.habits.isLiving(broken)) {
            game.world.graph.edits.dropRecord(chunk, cell);
        }
        if (!hung.exists && game.pharmacy.habits.hangingPlantOf(broken).exists && generatedMaterialAt(game, chunk, cell) == broken) {
            keepMending(game, chunk, cell, broken);
        }
        if (game.isDrip(broken)) {
            dropDrip(game, BlockSpot(chunk, cell));
        }
        return genes.exists;
    }
}

void cutStrand(ref Game game, ref Inventory into, ref const Hung hung, ChunkId chunk, uint cell, Material broken) {
    Heritage had = strandHeritage(game, hung.root);
    harvest(game, into, LivingGenes(had.genes, Time(0), broken, Ripeness.wild, had.bred), chunk, cell);
    game.world.graph.edits.unrecord(chunk, cell);
    RecordTag tag = CUT_RECORD;
    if (broken == game.pharmacy.habits.strandOf(hung.root.species).fruit) {
        tag = PICKED_RECORD;
    }
    game.world.graph.edits.keepRecord(chunk, BlockRecord(Lineage.init, game.time, cell, tag));
    relay(game, hung);
}

void cutBranched(ref Game game, ref Inventory into, ref const BranchedCell at, ChunkId chunk, uint cell, Material broken) {
    Heritage had = branchedHeritage(game, at.organism);
    harvest(game, into, LivingGenes(had.genes, Time(0), broken, Ripeness.wild, had.bred), chunk, cell);
    game.world.graph.edits.unrecord(chunk, cell);
    game.world.graph.edits.keepRecord(chunk, BlockRecord(Lineage.init, game.time, cell, CUT_RECORD));
    layBranched(game, at.organism);
}

struct Heritage {
    Lineage genes;
    Heft bred;
}

Heritage heritageAt(ref Game game, ChunkId chunk, uint cell, Material species) {
    BlockRecord* record = game.world.graph.edits.recordAt(chunk, cell);
    if (record !is null && record.tag == PLANTED_RECORD) {
        return Heritage(record.lineage, record.bred);
    } else {
        Lineage genes = wildGenesAt(game, chunk, cell, species);
        return Heritage(genes, heftAt(game, chunk, cell));
    }
}

Heritage branchedHeritage(ref Game game, ref const Branched organism) {
    return heritageAt(game, organism.chunk, organism.cell, organism.species);
}

uint cellOfPlacement(ref const Game game, Placement at) {
    return cast(uint) cellIndex(game.world.graph.layout.dimension, at.coords.x, at.coords.y, at.coords.z);
}

Heritage strandHeritage(ref Game game, ref const StrandRoot root) {
    return heritageAt(game, root.at.chunk, cellOfPlacement(game, root.at), root.species);
}

bool isFittedTo(Heft bred, Heft here) {
    int apart = cast(int) bred.tenths - here.tenths;
    return apart >= -MOST_TENTHS_APART && apart <= MOST_TENTHS_APART;
}

void harvest(ref Game game, ref Inventory into, LivingGenes genes, ChunkId chunk, uint cell) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    const(char)[] name = game.materialName(genes.species, storage[]);
    uint slot = game.world.graph.slotOf(chunk.node).value;
    uint count = 1;
    final switch (genes.growth) {
        case Ripeness.wild:
            break;
        case Ripeness.growing:
            game.write(Told.unripeHarvest, printed(buffer[], "The %.*s was not ripe. You got only the plant back.", cast(int) name.length, name.ptr));
            break;
        case Ripeness.ripe:
            if (marksGivenAt(game, blockPosition(game, chunk, cell)).has(CompoundMark.grown) && !isRipened(game, genes.genes)) {
                pharma(game).ripened.append(genes.genes);
            }
            if (isFittedTo(genes.bred, heftAt(game, chunk, cell))) {
                count += cast(uint) roundf(MOST_EXTRA_YIELD * game.pharmacy.habits.expressionIn(game.world.graph.palette, genes.species, game.world.graph.stateAt(slot).climate.climate(game.world.graph.palette)));
                game.write(Told.harvested, printed(buffer[], "Harvested a ripe %.*s: %.0f plants.", cast(int) name.length, name.ptr, cast(double) count));
            } else {
                game.write(Told.unfitHarvest, printed(buffer[], "This %.*s is bred for %.1f g gravity, so it bore nothing here. You got only the plant back.", cast(int) name.length, name.ptr, cast(double)(genes.bred.tenths / TENTHS)));
            }
            break;
    }
    game.storeInto(into, Stack.ofLiving(itemOf(genes.species), count, genes.genes, genes.bred));
}

Maybe!LivingGenes livingGenesAt(ref Game game, ChunkId chunk, uint cell, Material species) {
    uint slot = game.world.graph.slotOf(chunk.node).value;
    BlockRecord* record = game.world.graph.edits.recordAt(chunk, cell);
    if (!game.pharmacy.habits.isLiving(species) || !game.world.graph.nodeAt(slot).hasState) {
        return Maybe!LivingGenes.init;
    } else if (record !is null && record.tag == PLANTED_RECORD) {
        float pace = growthPaceAt(game, chunk, cell);
        Time left = (GROWN_SECONDS - (game.time - record.placed) * pace) / pace;
        Ripeness growth = Ripeness.growing;
        if (left <= Time(0)) {
            growth = Ripeness.ripe;
            left = Time(0);
        }
        return Maybe!LivingGenes.of(LivingGenes(record.lineage, left, species, growth, record.bred));
    } else if (record !is null && record.tag == PLACED_LIVING_RECORD) {
        return Maybe!LivingGenes.of(LivingGenes(record.lineage, Time(0), species, Ripeness.wild, record.bred));
    } else {
        Maybe!Hung hung = hungAt(game, chunk, cell, species);
        Maybe!BranchedCell branched = branchedAt(game, chunk, cell, species);
        Heritage had;
        if (hung.exists) {
            had = strandHeritage(game, hung.value.root);
        } else if (branched.exists) {
            had = branchedHeritage(game, branched.value.organism);
        } else {
            Lineage genes = wildGenesAt(game, chunk, cell, species);
            had = Heritage(genes, heftAt(game, chunk, cell));
        }
        return Maybe!LivingGenes.of(LivingGenes(had.genes, Time(0), species, Ripeness.wild, had.bred));
    }
}

Lineage wildGenesAt(ref Game game, ChunkId chunk, uint cell, Material species) {
    ulong place = placeHashOf(chunk, cell);
    Position at = blockPosition(game, chunk, cell);
    Maybe!ulong plant = grownPlantAt(game.world.graph.view, game.world.graph.slotOf(at.node).value, (at.local * Point!float.origin()).v);
    if (plant.exists) {
        place = plant.value;
    }
    Lineage genes = irradiated(speciesGenes(game.world.graph.stateAt(game.world.graph.slotOf(chunk.node).value).lineage, game.loaded.materials.nameHashOf(species)), place, airAt(game, at).radiation);
    if (game.pharmacy.habits.isPlant(species)) {
        return cellGenes(genes, place);
    } else {
        return genes;
    }
}

Maybe!LivingReading livingReadingAt(ref Game game, ChunkId chunk, uint cell, Material species) {
    Maybe!LivingGenes genes = livingGenesAt(game, chunk, cell, species);
    if (!genes.exists) {
        return Maybe!LivingReading.init;
    } else {
        Organism* body = &game.organism;
        uint slot = game.world.graph.slotOf(chunk.node).value;
        LivingReading reading;
        reading.mixture = game.pharmacy.habits.mixtureOf(genes.value.species, genes.value.genes);
        reading.product = reading.mixture.molecules[0];
        reading.left = genes.value.left;
        reading.fit = Ratio(game.pharmacy.habits.expressionIn(game.world.graph.palette, genes.value.species, game.world.graph.stateAt(slot).climate.climate(game.world.graph.palette)));
        reading.species = genes.value.species;
        reading.growth = genes.value.growth;
        reading.genes = genes.value.genes;
        if (hasAssay(game)) {
            reading.danger = body.dangerOf(reading.product, PLANT_DOSE);
            reading.receptors = scanReceptors(*body, reading.product, reading.affinity, reading.efficacy);
        }
        return Maybe!LivingReading.of(reading);
    }
}

void placed(ref Game game, ChunkId chunk, uint cell, Stack stack) {
    Material block = stack.item.block;
    if (block == game.pharmacy.machines.collectorBlock) {
        game.world.graph.edits.keepRecord(chunk, BlockRecord(Lineage.init, game.time, cell, COLLECTOR_RECORD));
    } else if (stack.item.kind == ItemKind.block && block == game.pharmacy.machines.tapBlock) {
        keepTap(game, chunk, cell);
    } else if (game.pharmacy.habits.isLiving(block)) {
        placeLiving(game, chunk, cell, stack);
    } else if (stack.item.kind == ItemKind.block && game.isDrip(block)) {
        keepDrip(game, BlockSpot(chunk, cell));
    }
}

void placeLiving(ref Game game, ChunkId chunk, uint cell, Stack stack) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    Material block = stack.item.block;
    const(char)[] name = game.materialName(block, storage[]);
    Lineage genes = wildGenesAt(game, chunk, cell, block);
    Heft bred = heftAt(game, chunk, cell);
    if (stack.genes.exists) {
        genes = stack.genes.value;
        bred = stack.bred;
    }
    double ripening = (GROWN_SECONDS / growthPaceAt(game, chunk, cell)).value;
    Maybe!Material rooting = game.pharmacy.habits.branchingPlantOf(block);
    if (rooting.exists && rooting.value != block) {
        plantBud(game, chunk, cell, genes, bred, rooting.value, name, ripening);
    } else if (game.pharmacy.habits.isPlant(block) && stack.genes.exists) {
        game.world.graph.edits.keepRecord(chunk, BlockRecord(genes, game.time, cell, PLANTED_RECORD, bred));
        game.write(Told.planted, printed(buffer[], "Planted: %.*s. Ripe in %.0f s.", cast(int) name.length, name.ptr, ripening));
    } else if (game.pharmacy.habits.isPlant(block)) {
        game.world.graph.edits.keepRecord(chunk, BlockRecord(genes, game.time, cell, PLANTED_RECORD, bred));
        game.write(Told.plantedWild, printed(buffer[], "Planted: %.*s. It took on the genes of the plants here. Ripe in %.0f s.", cast(int) name.length, name.ptr, ripening));
    } else {
        game.world.graph.edits.keepRecord(chunk, BlockRecord(genes, game.time, cell, PLACED_LIVING_RECORD, bred));
    }
}

void plantBud(ref Game game, ChunkId chunk, uint cell, Lineage genes, Heft bred, Material species, const(char)[] name, double ripening) {
    char[NOTE_CAPACITY] buffer;
    Placement at = Placement(chunk, coordsOfBlock(game, BlockSpot(chunk, cell)));
    NodeGrounds known;
    Maybe!int rising = risingAt(game, known, at);
    if (rising.exists && game.world.graph.palette.isGroundAt(game.heldBeside(at, downOfRising(rising.value)), species) && game.world.setVoxel(chunk, at.coords, species)) {
        game.world.graph.edits.keepRecord(chunk, BlockRecord(genes, game.time, cell, PLANTED_RECORD, bred));
        game.write(Told.rooted, printed(buffer[], "The %.*s took root. It has a new bud in %.0f s.", cast(int) name.length, name.ptr, ripening));
    } else {
        game.world.graph.edits.keepRecord(chunk, BlockRecord(genes, game.time, cell, PLACED_LIVING_RECORD, bred));
        game.write(Told.unrooted, printed(buffer[], "The %.*s does not take root here. Place it on bare rock.", cast(int) name.length, name.ptr));
    }
}
