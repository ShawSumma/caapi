module plugins.pharmacology.doses;

import base.maybe : MaybeIndex;
import base.numbers : higherOf;
import base.stdio : printed;
import contract.material : Material;
import plugins.crafting.inventory : Stack;
import plugins.crafting.items : Item, ItemKind;
import plugins.game.around : BlockSpot;
import plugins.game.game : Game;
import plugins.game.names : itemName;
import plugins.game.notes : NOTE_CAPACITY;
import plugins.pharmacology.assay : ReagentTest, SCREENING_TEXTS, screeningOf, turnsOn;
import plugins.pharmacology.compounds : BODY_FULL, DOSED, doseBy, knownCompound, moleculeName, tellDosed;
import plugins.pharmacology.drips : isDrip, loadDrip;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.organism : Dose;
import plugins.pharmacology.state : Compound, Knowledge, NAME_CAPACITY, Told, organism, pharmacy;
import plugins.pharmacology.synthesis : DoseRoute;

enum uint DROPS = 9;

uint dropsFor(float extract) {
    return higherOf(cast(uint)(extract * DROPS + 0.5f), 1u);
}

Stack doseOf(ref const Game game, Molecule molecule, uint count) {
    return Stack.ofCompound(game.pharmacy.machines.doseItem, count, molecule.packed);
}

Stack dropsOf(ref const Game game, Molecule molecule, uint count) {
    return Stack.ofCompound(game.pharmacy.machines.extractItem, count, molecule.packed);
}

uint dosesHeld(ref const Game game, Molecule molecule) {
    return game.inventory.countOfKind(doseOf(game, molecule, 1));
}

uint dropsHeld(ref const Game game, Molecule molecule) {
    return game.inventory.countOfKind(dropsOf(game, molecule, 1));
}

bool isDose(ref const Game game, ref const Stack stack) {
    return stack.isFilled && stack.item == game.pharmacy.machines.doseItem;
}

MaybeIndex!uint routeTaking(ref const Game game, Item filled) {
    const(DoseRoute)[] routes = game.pharmacy.syntheses.routes.slice();
    uint index = 0;
    while (index < routes.length && routes[index].filled != filled) {
        index += 1;
    }
    return MaybeIndex!uint.within(index, cast(uint) routes.length);
}

MaybeIndex!uint routeFilling(ref const Game game, Item device) {
    const(DoseRoute)[] routes = game.pharmacy.syntheses.routes.slice();
    uint index = 0;
    while (index < routes.length && (device.kind == ItemKind.nothing || routes[index].device != device)) {
        index += 1;
    }
    return MaybeIndex!uint.within(index, cast(uint) routes.length);
}

MaybeIndex!uint testUsing(ref const Game game, Item reagent) {
    const(ReagentTest)[] tests = game.pharmacy.tests.slice();
    uint index = 0;
    while (index < tests.length && tests[index].reagent != reagent) {
        index += 1;
    }
    return MaybeIndex!uint.within(index, cast(uint) tests.length);
}

bool consume(ref Game game) {
    Stack held = game.inventory.slots[game.inventory.selected];
    MaybeIndex!uint route = routeTaking(game, held.item);
    if (!held.isFilled || !route.exists) {
        return false;
    } else {
        take(game, game.pharmacy.syntheses.routes.ptr[route.value], Molecule(held.compound));
        return true;
    }
}

void take(ref Game game, ref const DoseRoute route, Molecule molecule) {
    if (!game.organism.body.hasRoomFor(molecule)) {
        game.write(Told.bodyFull, BODY_FULL);
    } else {
        Dose taken = doseBy(game, molecule, route.route);
        game.organism.dose(taken);
        game.inventory.spendHeld();
        if (route.device.kind != ItemKind.nothing && route.uses == 0) {
            game.store(Stack(route.device, 1));
        }
        knownCompound(game, molecule).knowledge = Knowledge.taken;
        knownCompound(game, taken.molecule).knowledge = Knowledge.taken;
        tellDosed(game, taken.molecule, route.route);
        game.happen(DOSED, route.name);
    }
}

bool offer(ref Game game, Material target) {
    Stack* held = &game.inventory.slots[game.inventory.selected];
    if (!isDose(game, *held) || !game.isDrip(target)) {
        return false;
    } else {
        loadDrip(game, BlockSpot(game.machine, game.machineCell), *held);
        return true;
    }
}

bool combine(ref Game game, ref Stack onto, ref Stack held) {
    if (isDose(game, onto)) {
        return combineDose(game, onto, held);
    } else if (isDose(game, held)) {
        return combineDose(game, held, onto);
    } else {
        return false;
    }
}

bool combineDose(ref Game game, ref Stack dose, ref Stack other) {
    MaybeIndex!uint route = routeFilling(game, other.item);
    MaybeIndex!uint test = testUsing(game, other.item);
    Molecule molecule = Molecule(dose.compound);
    if (route.exists) {
        dose.draw(1);
        other.draw(1);
        game.store(Stack.ofCompound(game.pharmacy.syntheses.routes.ptr[route.value].filled, 1, molecule.packed));
        return true;
    } else if (test.exists) {
        other.draw(1);
        readTest(game, molecule, test.value);
        return true;
    } else {
        return false;
    }
}

void readTest(ref Game game, Molecule molecule, uint index) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    char[NAME_CAPACITY] itemStorage;
    const(ReagentTest)* test = &game.pharmacy.tests.ptr[index];
    Compound* compound = &knownCompound(game, molecule);
    const(char)[] reagent = game.itemName(test.reagent, itemStorage[]);
    const(char)[] name = moleculeName(molecule, storage[]);
    compound.tested |= 1u << index;
    string result = "stayed clear";
    if (turnsOn(*test, molecule)) {
        compound.turned |= 1u << index;
        result = "changed color";
    }
    string read = SCREENING_TEXTS[game.pharmacy.screeningOf(compound.tested, compound.turned)];
    game.write(Told.tested, printed(buffer[], "The %.*s %.*s with %.*s. %.*s", cast(int) reagent.length, reagent.ptr, cast(int) result.length, result.ptr, cast(int) name.length, name.ptr, cast(int) read.length, read.ptr));
}
