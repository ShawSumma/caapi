module plugins.pharmacology.synthesis;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.units : Time;
import plugins.crafting.crafting : Station;
import plugins.crafting.items : Item;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.metabolism : Enzyme, MotifCell, Operation, Presence, SITE_CELL, productOf;
import plugins.pharmacology.molecule : Fragment, GRID_CELLS, Molecule, Property, fragmentAt, propertyBit;

struct Synthesis {
    ubyte id;
}

enum Reaction : ubyte {
    extract,
    press,
    oxidize,
    conjugate,
    cleave,
    attach,
    separate,
}

struct SynthesisRule {
    string title;
    Reaction reaction;
    Station station;
    Time time;
    float extract = 1;
    Item reagent;
    Fragment attached;
}

struct DoseRoute {
    Item filled;
    Item device;
    uint uses;
    Route route;
}

struct Syntheses {
    Array!SynthesisRule rules;
    Array!DoseRoute routes;

    void release() {
        rules.release();
        routes.release();
    }
}

Enzyme reactionOf(ref const SynthesisRule rule) {
    Enzyme enzyme;
    enzyme.motif[SITE_CELL] = MotifCell(0, 0, Presence.filled);
    final switch (rule.reaction) {
        case Reaction.extract:
        case Reaction.press:
        case Reaction.separate:
            break;
        case Reaction.oxidize:
            enzyme.operation = Operation.oxidize;
            break;
        case Reaction.conjugate:
            enzyme.operation = Operation.conjugate;
            break;
        case Reaction.cleave:
            enzyme.operation = Operation.cleave;
            break;
        case Reaction.attach:
            enzyme.operation = Operation.attach;
            enzyme.attached = rule.attached;
            enzyme.motif[SITE_CELL] = MotifCell(0, 0, Presence.empty);
            break;
    }
    return enzyme;
}

Maybe!Molecule synthesized(ref const Syntheses syntheses, Molecule molecule, Synthesis synthesis) {
    const(SynthesisRule)* rule = &syntheses.rules.ptr[synthesis.id];
    if (rule.reaction == Reaction.press || takesLiving(*rule)) {
        return Maybe!Molecule.of(molecule);
    } else {
        return reactionOf(*rule).productOf(molecule);
    }
}

enum Oxidant : ubyte {
    reagent,
    sea,
}

Enzyme climbing() {
    Enzyme enzyme;
    enzyme.operation = Operation.oxidize;
    enzyme.motif[SITE_CELL] = MotifCell(0, propertyBit(Property.polar), Presence.filled);
    return enzyme;
}

Maybe!Molecule synthesizedWith(ref const Syntheses syntheses, Molecule molecule, Synthesis synthesis, Oxidant oxidant) {
    if (syntheses.rules.ptr[synthesis.id].reaction == Reaction.oxidize && oxidant == Oxidant.sea) {
        return climbing().productOf(molecule);
    } else {
        return syntheses.synthesized(molecule, synthesis);
    }
}

uint rungOf(Molecule molecule) {
    uint rung = 0;
    foreach (cell; 0 .. GRID_CELLS) {
        Fragment at = molecule.fragmentAt(cell);
        if (at.isPresent && at.has(Property.polar)) {
            rung += 1;
        }
    }
    return rung;
}

struct Ladder {
    Molecule[GRID_CELLS + 1] rungs;
    uint count;
}

Ladder ladderOf(Molecule molecule) {
    Ladder ladder;
    Maybe!Molecule next = Maybe!Molecule.of(molecule);
    while (next.exists && ladder.count <= GRID_CELLS) {
        ladder.rungs[ladder.count] = next.value;
        ladder.count += 1;
        next = climbing().productOf(next.value);
    }
    return ladder;
}

bool takesLiving(ref const SynthesisRule rule) {
    return rule.reaction == Reaction.extract || rule.reaction == Reaction.separate;
}

bool actsOnCompounds(ref const SynthesisRule rule) {
    return !takesLiving(rule);
}

MaybeIndex!uint synthesisBy(ref const Syntheses syntheses, Reaction reaction) {
    const(SynthesisRule)[] rules = syntheses.rules.slice();
    uint index = 0;
    while (index < rules.length && rules[index].reaction != reaction) {
        index += 1;
    }
    if (index < rules.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}
