module plugins.pharmacology.bench;

import base.clock : MILLISECONDS_PER_SECOND;
import base.maybe : MaybeIndex;
import base.stdio : printed;
import base.units : Ratio;
import common.position : Position;
import common.worldgen.lineage : Lineage;
import plugins.crafting.inventory : MOST_STRAINS, SLOT_COUNT, Stack;
import plugins.game.game : Game;
import plugins.game.names : itemName, materialName;
import plugins.game.notes : NOTE_CAPACITY;
import plugins.pharmacology.breeding : crossed;
import plugins.pharmacology.compounds : assayAll;
import plugins.pharmacology.genome : MOST_GENES;
import plugins.pharmacology.living : blockPosition, heftAt, isPlantItem;
import plugins.pharmacology.metabolism : Enzyme, OPERATION_WORK;
import plugins.pharmacology.sowing : placeMutationAt;
import plugins.pharmacology.state : CHOSEN_PLANTS, NAME_CAPACITY, Pharma, Told, chosen, pharma, pharmacy;
import plugins.pharmacology.wild : FIRST_ENZYME_GENE, enzymeFromSeed;

enum float MUTAGEN_BREEDING_MUTATION = 0.3f;
enum ulong BREEDING_SALT = 0xB4EED;

Ratio mutationOddsAt(ref const Game game, Position at) {
    float odds = placeMutationAt(game, at).value;
    if (game.inventory.countCarried(game.pharmacy.machines.mutagenItem) > 0) {
        odds += MUTAGEN_BREEDING_MUTATION;
    }
    return Ratio(odds);
}

uint strainPick(uint slot, uint run) {
    return slot * MOST_STRAINS + run;
}

uint slotOfPick(uint pick) {
    return pick / MOST_STRAINS;
}

uint runOfPick(uint pick) {
    return pick % MOST_STRAINS;
}

bool isBreedable(ref const Game game, uint pick) {
    if (slotOfPick(pick) >= SLOT_COUNT) {
        return false;
    } else {
        Stack stack = game.inventory.slots[slotOfPick(pick)];
        return !stack.isEmpty && game.isPlantItem(stack.item) && runOfPick(pick) < stack.strainCount;
    }
}

bool isChosenBreedable(ref const Game game, uint index) {
    return game.chosen[index].exists && isBreedable(game, game.chosen[index].value);
}

void chooseFirstPlants(ref Game game) {
    Pharma* own = &pharma(game);
    own.chosen[] = MaybeIndex!uint.init;
    uint marked = 0;
    foreach (pick; 0 .. SLOT_COUNT * MOST_STRAINS) {
        if (marked < CHOSEN_PLANTS && isBreedable(game, pick)) {
            own.chosen[marked] = MaybeIndex!uint.of(pick);
            marked += 1;
        }
    }
}

Lineage genesOfPick(ref const Game game, uint pick) {
    return game.inventory.slots[slotOfPick(pick)].strains[runOfPick(pick)].genes;
}

void spendPick(ref Game game, uint pick) {
    Stack* stack = &game.inventory.slots[slotOfPick(pick)];
    uint strains = stack.strainCount;
    stack.takeFromRun(runOfPick(pick), 1);
    if (stack.strainCount != strains) {
        chooseFirstPlants(game);
    }
}

void choose(ref Game game, uint pick) {
    Pharma* own = &pharma(game);
    MaybeIndex!uint picked = MaybeIndex!uint.of(pick);
    if (isBreedable(game, pick)) {
        if (own.chosen[0] == picked) {
            own.chosen[0] = own.chosen[1];
            own.chosen[1] = MaybeIndex!uint.init;
        } else if (own.chosen[1] == picked) {
            own.chosen[1] = MaybeIndex!uint.init;
        } else if (!own.chosen[0].exists) {
            own.chosen[0] = picked;
        } else {
            own.chosen[1] = picked;
        }
    }
}

bool crossChosen(ref Game game) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    char[NAME_CAPACITY] itemStorage;
    Pharma* own = &pharma(game);
    MaybeIndex!uint bench = game.world.graph.slotOf(game.machine.node);
    if (!isChosenBreedable(game, 0) || !isChosenBreedable(game, 1) || !bench.exists) {
        game.write(Told.needPlants, "Click 2 plants to cross them.");
        return false;
    } else {
        Ratio odds = mutationOddsAt(game, blockPosition(game, game.machine, game.machineCell));
        bool spent = game.inventory.spend(game.pharmacy.machines.mutagenItem, 1);
        uint mother = own.chosen[0].value;
        Stack first = game.inventory.slots[slotOfPick(mother)];
        Lineage motherGenes = genesOfPick(game, mother);
        Lineage fatherGenes = genesOfPick(game, own.chosen[1].value);
        ulong salt = BREEDING_SALT ^ (cast(ulong)(game.time.value * MILLISECONDS_PER_SECOND) << 8) ^ first.count;
        spendPick(game, mother);
        game.store(Stack.ofLiving(first.item, 1, crossed(motherGenes, fatherGenes, salt, odds.value), heftAt(game, game.machine, game.machineCell)));
        const(char)[] name = game.materialName(first.item.block, storage[]);
        if (spent) {
            const(char)[] mutagen = game.itemName(game.pharmacy.machines.mutagenItem, itemStorage[]);
            game.write(Told.crossedWithMutagen, printed(buffer[], "You bred a new %.*s and used 1 %.*s. Mutation chance: %.0f%%.", cast(int) name.length, name.ptr, cast(int) mutagen.length, mutagen.ptr, cast(double) odds.value * 100));
        } else {
            game.write(Told.crossed, printed(buffer[], "You bred a new %.*s. Mutation chance: %.0f%%.", cast(int) name.length, name.ptr, cast(double) odds.value * 100));
        }
        return true;
    }
}

bool spliceChosen(ref Game game) {
    char[NOTE_CAPACITY] buffer;
    Pharma* own = &pharma(game);
    if (!isChosenBreedable(game, 0)) {
        game.write(Told.noPlant, "Click a plant first.");
        return false;
    } else if (own.organism.genome.count == MOST_GENES) {
        game.write(Told.genomeFull, "Your genome is full. It cannot take another enzyme.");
        return false;
    } else {
        Lineage source = genesOfPick(game, own.chosen[0].value);
        spendPick(game, own.chosen[0].value);
        Enzyme enzyme = enzymeFromSeed(source.seeds[FIRST_ENZYME_GENE]);
        own.organism.splice(enzyme);
        string work = OPERATION_WORK[enzyme.operation];
        game.write(Told.spliced, printed(buffer[], "Your body has a new enzyme: %.*s.", cast(int) work.length, work.ptr));
        assayAll(game);
        return true;
    }
}
