module plugins.pharmacology.eating;

import base.array : Array;
import base.maybe : Maybe;
import base.numbers : lowerOf;
import base.stdio : printed;
import base.units : Ratio, Time;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND;
import contract.content : ContentRef, Holder;
import plugins.crafting.inventory : Stack, isSameKind;
import plugins.crafting.items : Item, ItemKind;
import plugins.game.game : Game;
import plugins.game.names : itemName;
import plugins.game.notes : NOTE_CAPACITY;
import plugins.pharmacology.breeding : Habits, isDrink, isPurge, mixtureOf, productOf;
import plugins.pharmacology.compounds : PLANT_DOSE, ROUTE_WORDS, isKnownProduct, moleculeName, tellNoGenes;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.living : isLivingItem;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.organism : Dose;
import plugins.pharmacology.state : Bite, Eating, NAME_CAPACITY, Pharma, Told, hasAssay, organism, pharma, pharmacy;
import plugins.pharmacology.wild : Mixture;

enum Time EAT_TIME = Time(1.5f);

void buildDrinks(ref ContentGraph graph, ref Array!float quenching) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            quenching.append(cast(float) graph.number(ContentRef(node, Holder.node), "quench"));
        }
    }
}

void bite(ref Game game) {
    pharma(game).bite = Bite.fresh;
}

void letGo(ref Game game) {
    pharma(game).bite = Bite.none;
}

bool isPlainMeal(ref const Habits habits, Item item) {
    return item.kind == ItemKind.block && (habits.isDrink(item.block) || habits.isPurge(item.block));
}

Maybe!Eating startEating(ref Game game, Stack food) {
    const(Habits)* habits = &game.pharmacy.habits;
    if (!food.isEmpty && (*habits).isPlainMeal(food.item)) {
        return Maybe!Eating.of(Eating(food, Time(0), game.inventory.selected));
    } else if (food.isEmpty || !game.isLivingItem(food.item)) {
        game.write(Told.nothingToEat, "hold something living, water or sunlight to eat or drink it");
        return Maybe!Eating.init;
    } else if (!food.genes.exists) {
        tellNoGenes(game, food.item);
        return Maybe!Eating.init;
    } else if (!game.organism.body.hasRoomFor((*habits).productOf(food.item.block, food.genes.value))) {
        game.write(Told.bodyFull, "your body holds too many compounds. Wait for some to clear");
        return Maybe!Eating.init;
    } else {
        return Maybe!Eating.of(Eating(food, Time(0), game.inventory.selected));
    }
}

void chew(ref Game game, Time dt) {
    Pharma* own = &pharma(game);
    Stack food = game.inventory.slots[game.inventory.selected];
    if (own.eating.exists && own.eating.value.slot == game.inventory.selected && !food.isEmpty && food.isSameKind(own.eating.value.food)) {
        own.eating.value.spent = own.eating.value.spent + dt;
        if (own.eating.value.spent >= EAT_TIME) {
            swallow(game, food);
            own.eating = Maybe!Eating.init;
        }
    } else if (own.bite == Bite.fresh) {
        own.eating = startEating(game, food);
    } else {
        own.eating = Maybe!Eating.init;
    }
}

void swallow(ref Game game, Stack food) {
    game.inventory.spendFrom(game.inventory.selected);
    if (game.pharmacy.habits.isDrink(food.item.block)) {
        game.organism.drink(game.pharmacy.quenching.ptr[food.item.block.id]);
        game.write(Told.drank, "drank the water: while it lasts your body grows used to things more slowly");
    } else if (game.pharmacy.habits.isPurge(food.item.block)) {
        game.organism.purge();
        game.write(Told.purged, "ate the sunlight: everything you had taken is gone");
    } else {
        digest(game, food);
    }
}

void digest(ref Game game, Stack food) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    char[NAME_CAPACITY] itemStorage;
    Mixture eaten = game.pharmacy.habits.mixtureOf(food.item.block, food.genes.value);
    Molecule product = eaten.molecules[0];
    const(char)[] item = game.itemName(food.item, itemStorage[]);
    if (isKnownProduct(game, product)) {
        char[NOTE_CAPACITY] mixed;
        const(char)[] made = mixtureText(game, eaten, mixed[]);
        string how = ROUTE_WORDS[Route.ingested];
        game.write(Told.ate, printed(buffer[], "ate the %.*s: %.*s, %.*s", cast(int) item.length, item.ptr, cast(int) made.length, made.ptr, cast(int) how.length, how.ptr));
    } else {
        game.write(Told.ateUnknown, printed(buffer[], "ate the %.*s", cast(int) item.length, item.ptr));
    }
    foreach (index; 0 .. eaten.count) {
        game.organism.dose(Dose(eaten.molecules[index], Ratio(PLANT_DOSE.value * eaten.shares[index]), Route.ingested));
    }
}

const(char)[] mixtureText(ref const Game game, ref const Mixture mixture, char[] buffer) {
    size_t length = 0;
    foreach (index; 0 .. mixture.count) {
        char[NAME_CAPACITY] storage;
        const(char)[] name = "an unidentified compound";
        if (isKnownProduct(game, mixture.molecules[index])) {
            name = moleculeName(mixture.molecules[index], storage[]);
        }
        const(char)[] joining = "";
        if (index > 0 && index + 1 == mixture.count) {
            joining = " and ";
        } else if (index > 0) {
            joining = ", ";
        }
        length += printed(buffer[length .. $], "%.*s%.*s", cast(int) joining.length, joining.ptr, cast(int) name.length, name.ptr).length;
        if (hasAssay(game) && mixture.count > 1) {
            length += printed(buffer[length .. $], " %.0f%%", cast(double)(100 * mixture.shares[index])).length;
        }
    }
    return buffer[0 .. length];
}

Ratio eatingShare(ref const Game game) {
    const(Pharma)* own = &pharma(game);
    if (!own.eating.exists) {
        return Ratio(0);
    } else {
        return Ratio(lowerOf((own.eating.value.spent / EAT_TIME).value, 1.0f));
    }
}
