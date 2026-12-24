module plugins.pharmacology.drips;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import base.stdio : printed;
import base.units : Ratio, Time;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY;
import common.material : MATERIAL_KIND;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import plugins.game.around : BlockSpot;
import plugins.game.beacons : Beacon, sightingOf;
import plugins.game.game : Game, STATION_REACH;
import plugins.game.notes : NOTE_CAPACITY;
import plugins.game.turning : restingForm;
import plugins.pharmacology.compounds : keepCompound, moleculeName;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.organism : Dose, Organism;
import plugins.pharmacology.state : Compound, NAME_CAPACITY, Pharma, Told, pharma, pharmacy;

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

void buildDrips(ref ContentGraph graph, ref Array!DripRule dripRules) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            ContentRef at = ContentRef(node, Holder.node);
            DripRule rule = DripRule(cast(float) graph.number(at, "drip-rate"), cast(float) graph.number(at, "drip-low"), cast(float) graph.number(at, "drip-high"));
            if (rule.rate > 0 && !(rule.low < rule.high)) {
                char[PROBLEM_CAPACITY] buffer;
                const(char)[] name = graph.nameOf(node);
                graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "Drip '%.*s': the low level must be below the high level.", cast(int) name.length, name.ptr));
            }
            dripRules.append(rule);
        }
    }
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
    if (drip.feeding == Feeding.feeding && body.body.hasRoomFor(drip.molecule)) {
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

MaybeIndex!uint dripNear(ref const Game game) {
    const(Pharma)* own = &pharma(game);
    uint index = 0;
    while (index < own.drips.length && !isWithinReach(game, own.drips.ptr[index].at)) {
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
            keepCompound(game, dropped.molecule, 0, dropped.doses);
        }
    }
}

bool loadDrip(ref Game game) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    Pharma* own = &pharma(game);
    MaybeIndex!uint near = dripNear(game);
    if (!near.exists || !own.chosenCompound.exists) {
        game.write(Told.dripRefused, "To load a drip, stand next to it and choose a compound on the Body screen.");
        return false;
    } else {
        Drip* drip = &own.drips.ptr[near.value];
        Compound* compound = &own.compounds.ptr[own.chosenCompound.value];
        const(char)[] name = moleculeName(compound.molecule, storage[]);
        if (compound.doses < 1) {
            game.write(Told.dripRefused, printed(buffer[], "You have no dose of %.*s.", cast(int) name.length, name.ptr));
            return false;
        } else if (drip.doses > 0 && drip.molecule != compound.molecule) {
            game.write(Told.dripRefused, "The drip holds another compound. Break the drip to get it back.");
            return false;
        } else {
            compound.doses -= 1;
            drip.molecule = compound.molecule;
            drip.doses += 1;
            game.write(Told.dripLoaded, printed(buffer[], "Loaded 1 dose of %.*s. Doses in the drip: %.1f.", cast(int) name.length, name.ptr, cast(double) drip.doses));
            return true;
        }
    }
}
