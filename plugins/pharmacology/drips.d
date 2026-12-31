module plugins.pharmacology.drips;

import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import base.stdio : printed;
import base.units : Ratio, Time;
import common.material : Material;
import plugins.crafting.inventory : Stack;
import plugins.journal.notes : NOTE_CAPACITY;
import plugins.map.beacons : Beacon, sightingOf;
import plugins.mining.around : BlockSpot;
import plugins.pharmacology.compounds : dropsInDose, keepCompound, moleculeName;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.organism : Dose, Organism;
import plugins.pharmacology.state : NAME_CAPACITY, Pharma, Told, pharma, pharmacy;
import plugins.session.game : Game, STATION_REACH;
import plugins.using.turning : restingForm;

struct DripRule {
    float rate = 0;
    float low = 0;
    float high = 0;
}

enum Feeding : ubyte {
    waiting,
    feeding,
}

struct Drip {
    BlockSpot at;
    Molecule molecule;
    float doses = 0;
    Feeding feeding;
}

DripRule ruleOf(ref const Game game, Material material) {
    return game.pharmacy.dripRules.ptr[game.tables.turning.restingForm(material).id];
}

bool isDrip(ref const Game game, Material material) {
    return game.ruleOf(material).rate > 0;
}

bool isOpenDrip(ref const Game game, Material material) {
    return game.isDrip(material) && game.tables.turning.restingForm(material) != material;
}

bool isWithinReach(ref const Game game, BlockSpot at) {
    return game.materialAt(at.chunk, at.cell).exists && !(game.sightingOf(Beacon(at.chunk, at.cell)).distance > STATION_REACH);
}

void stepDrips(ref Game game, Time dt) {
    foreach (ref drip; pharma(game).drips.slice()) {
        Maybe!Material shown = game.materialAt(drip.at.chunk, drip.at.cell);
        if (shown.exists && game.isOpenDrip(shown.value) && drip.doses > 0 && isWithinReach(game, drip.at)) {
            feed(pharma(game).organism, drip, game.ruleOf(shown.value), dt);
        }
    }
}

void feed(ref Organism body, ref Drip drip, DripRule rule, Time dt) {
    float level = body.body.bloodOf(drip.molecule).value;
    if (level < rule.low) {
        drip.feeding = Feeding.feeding;
    } else if (!(level < rule.high)) {
        drip.feeding = Feeding.waiting;
    }
    if (drip.feeding == Feeding.feeding) {
        float given = lowerOf(rule.rate * dt.value, drip.doses);
        body.dose(Dose(drip.molecule, Ratio(given), Route.injected));
        drip.doses -= given;
    }
}

MaybeIndex!uint dripAt(ref const Game game, BlockSpot at) {
    const(Pharma)* own = &pharma(game);
    uint index = 0;
    while (index < own.drips.length && own.drips.ptr[index].at != at) {
        index += 1;
    }
    if (index < own.drips.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

void keepDrip(ref Game game, BlockSpot at) {
    if (!dripAt(game, at).exists) {
        pharma(game).drips.append(Drip(at));
    }
}

void dropDrip(ref Game game, BlockSpot at) {
    Pharma* own = &pharma(game);
    MaybeIndex!uint found = dripAt(game, at);
    if (found.exists) {
        Drip dropped = own.drips.ptr[found.value];
        own.drips.ptr[found.value] = own.drips.ptr[own.drips.length - 1];
        own.drips.length -= 1;
        if (dropped.doses > 0) {
            uint whole = cast(uint) dropped.doses;
            keepCompound(game, dropped.molecule, cast(uint)((dropped.doses - whole) * dropsInDose(game)), whole);
        }
    }
}

bool loadDrip(ref Game game, BlockSpot at, ref Stack dose) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    keepDrip(game, at);
    Drip* drip = &pharma(game).drips.ptr[dripAt(game, at).value];
    Molecule molecule = Molecule(dose.compound);
    if (drip.doses > 0 && drip.molecule != molecule) {
        game.write(Told.dripRefused, "The drip holds another compound. Break the drip to get it back.");
        return false;
    } else {
        const(char)[] name = moleculeName(molecule, storage[]);
        dose.draw(1);
        drip.molecule = molecule;
        drip.doses += 1;
        game.write(Told.dripLoaded, printed(buffer[], "Loaded 1 dose of %.*s. Doses in the drip: %.1f.", cast(int) name.length, name.ptr, cast(double) drip.doses));
        return true;
    }
}
