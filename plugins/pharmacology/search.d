module plugins.pharmacology.search;

import base.array : Array;
import base.maybe : MaybeIndex;
import common.material : materialCount, nameHashOf;
import common.worldgen.lineage : Lineage;
import contract.material : Material;
import plugins.game.bindings : Rules;
import plugins.game.game : Game;
import plugins.game.naming : NameOwner;
import plugins.pharmacology.air : GAS_COUNT, GAS_MOLECULES;
import plugins.pharmacology.breeding : isLiving, mixtureOf;
import plugins.pharmacology.catalog : cycledAt, toggledConjugation;
import plugins.pharmacology.compounds : keepCompound, moleculeName;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.state : Compound, NAME_CAPACITY, pharma, pharmacy;
import plugins.pharmacology.wild : Mixture, speciesGenes;

enum uint FOUND_DOSES = 3;

struct FoundCompound {
    Molecule molecule;
    Material madeBy;
}

void cycleCatalogCell(ref Game game, uint cell) {
    Compound* draft = &pharma(game).catalog;
    draft.molecule = cycledAt(draft.molecule, cell);
}

void toggleCatalogConjugation(ref Game game, uint index) {
    Compound* draft = &pharma(game).catalog;
    draft.molecule = toggledConjugation(draft.molecule);
}

void addFound(ref Array!FoundCompound found, Molecule molecule, Material madeBy) {
    uint index = 0;
    while (index < found.length && found.ptr[index].molecule != molecule) {
        index += 1;
    }
    if (index == found.length) {
        found.append(FoundCompound(molecule, madeBy));
    }
}

void gatherCompounds(ref const Game game, ref Array!FoundCompound found) {
    foreach (ref compound; pharma(game).compounds.slice()) {
        addFound(found, compound.molecule, Material.none);
    }
    foreach (gas; 0 .. GAS_COUNT) {
        addFound(found, GAS_MOLECULES[gas], Material.none);
    }
    MaybeIndex!uint slot = game.world.graph.slotOf(game.characterState.position.node);
    if (slot.exists && game.world.graph.nodeAt(slot.value).hasState) {
        Lineage here = game.world.graph.stateAt(slot.value).lineage;
        foreach (id; 1 .. game.loaded.materials.materialCount()) {
            Material species = Material(cast(ubyte) id);
            if (game.pharmacy.habits.isLiving(species)) {
                Mixture made = game.pharmacy.habits.mixtureOf(species, speciesGenes(here, game.loaded.materials.nameHashOf(species)));
                foreach (index; 0 .. made.count) {
                    addFound(found, made.molecules[index], species);
                }
            }
        }
    }
}

const(char)[] searchedText(ref const Game game) {
    if (game.naming.exists && game.naming.value.owner == NameOwner.search) {
        return game.naming.value.text.slice();
    } else {
        return game.search.slice();
    }
}

char lowered(char letter) {
    if (letter >= 'A' && letter <= 'Z') {
        return cast(char)(letter - 'A' + 'a');
    } else {
        return letter;
    }
}

bool isWithinText(const(char)[] wanted, const(char)[] text) {
    size_t start = 0;
    bool found = wanted.length == 0;
    while (!found && start + wanted.length <= text.length) {
        size_t matched = 0;
        while (matched < wanted.length && lowered(wanted[matched]) == lowered(text[start + matched])) {
            matched += 1;
        }
        found = matched == wanted.length;
        start += 1;
    }
    return found;
}

bool isFoundBy(ref const Game game, Molecule molecule) {
    char[NAME_CAPACITY] storage;
    return isWithinText(searchedText(game), moleculeName(molecule, storage[]));
}

void startSearch(ref Game game, uint index) {
    game.startNaming(NameOwner.search, 0, game.search);
}

void takeFound(ref Game game, uint index) {
    Array!FoundCompound found;
    gatherCompounds(game, found);
    if (index < found.length && game.rules == Rules.creative) {
        keepCompound(game, found.ptr[index].molecule, 0, FOUND_DOSES);
    }
    found.release();
}
