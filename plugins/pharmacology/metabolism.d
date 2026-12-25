module plugins.pharmacology.metabolism;

import core.stdc.math : expf;
import base.array : Array;
import base.maybe : Maybe;
import base.units : Rate, Ratio, Time;
import plugins.pharmacology.kinetics : Body, MOST_SPECIES, Species;
import plugins.pharmacology.molecule : Fragment, GRID_SIDE, GridPoint, Molecule, Property, ROTATION_COUNT, cellOf, fragmentAt, isConjugated, propertyBit, rotated;
import plugins.pharmacology.tape : DECREASE_BYTE, FLAG_CELL, INCREASE_BYTE, LOOP_BYTE, LOOP_END_BYTE, Program, RIGHT_BYTE, reworkedBy;

enum uint MOTIF_SIDE = 2;
enum uint MOTIF_CELLS = MOTIF_SIDE * MOTIF_SIDE * MOTIF_SIDE;
enum uint MOTIF_PLACES = GRID_SIDE - MOTIF_SIDE + 1;
enum uint MOTIF_CORNERS = MOTIF_PLACES * MOTIF_PLACES * MOTIF_PLACES;
enum uint SITE_CELL = 0;
enum Rate GUT_ENZYME_RATE = Rate(1.0f);
enum Rate BLOOD_ENZYME_RATE = Rate(0.1f);
enum Ratio ENZYME_CAPACITY = Ratio(0.5f);

enum Operation : ubyte {
    cleave,
    attach,
    oxidize,
    conjugate,
}

immutable string[Operation.max + 1] OPERATION_WORK = [
    Operation.cleave: "cuts a piece off",
    Operation.attach: "adds a piece",
    Operation.oxidize: "makes a piece polar",
    Operation.conjugate: "flushes a compound out",
];

enum Presence : ubyte {
    any,
    filled,
    empty,
}

struct MotifCell {
    ubyte wanted;
    ubyte cares;
    Presence presence;
}

struct Enzyme {
    MotifCell[MOTIF_CELLS] motif;
    Fragment attached;
    Operation operation;
}

GridPoint motifPoint(uint index, GridPoint corner) {
    return GridPoint(corner.x + cast(int)(index % MOTIF_SIDE), corner.y + cast(int)(index / MOTIF_SIDE % MOTIF_SIDE), corner.z + cast(int)(index / (MOTIF_SIDE * MOTIF_SIDE)));
}

bool isMotifCellMatched(MotifCell wanted, Fragment fragment) {
    final switch (wanted.presence) {
        case Presence.empty:
            return !fragment.isPresent;
        case Presence.filled:
            return fragment.isPresent && ((fragment.properties ^ wanted.wanted) & wanted.cares) == 0;
        case Presence.any:
            return !fragment.isPresent || ((fragment.properties ^ wanted.wanted) & wanted.cares) == 0;
    }
}

bool isMotifAt(Enzyme enzyme, Molecule molecule, GridPoint corner) {
    uint index = 0;
    while (index < MOTIF_CELLS && isMotifCellMatched(enzyme.motif[index], molecule.fragmentAt(cellOf(motifPoint(index, corner))))) {
        index += 1;
    }
    return index == MOTIF_CELLS;
}

GridPoint cornerAt(uint place) {
    return GridPoint(cast(int)(place % MOTIF_PLACES) - 1, cast(int)(place / MOTIF_PLACES % MOTIF_PLACES) - 1, cast(int)(place / (MOTIF_PLACES * MOTIF_PLACES)) - 1);
}

Maybe!Molecule productAt(Enzyme enzyme, Molecule turned, GridPoint corner) {
    if (!enzyme.isMotifAt(turned, corner)) {
        return Maybe!Molecule.init;
    } else {
        Program program = programOf(enzyme, turned, cellOf(motifPoint(SITE_CELL, corner)));
        Molecule changed = reworkedBy(program, turned);
        if (changed == turned) {
            return Maybe!Molecule.init;
        } else {
            return Maybe!Molecule.of(changed);
        }
    }
}

Maybe!Molecule productOf(Enzyme enzyme, Molecule molecule) {
    Maybe!Molecule product;
    uint rotation = 0;
    while (rotation < ROTATION_COUNT && !product.exists) {
        Molecule turned = molecule.rotated(rotation);
        uint place = 0;
        while (place < MOTIF_CORNERS && !product.exists) {
            product = enzyme.productAt(turned, cornerAt(place));
            place += 1;
        }
        rotation += 1;
    }
    return product;
}

Program programOf(Enzyme enzyme, Molecule molecule, uint site) {
    Program program;
    Fragment at = molecule.fragmentAt(site);
    final switch (enzyme.operation) {
        case Operation.cleave:
            program.add(RIGHT_BYTE, site);
            program.add(LOOP_BYTE, 1);
            program.add(DECREASE_BYTE, 1);
            program.add(LOOP_END_BYTE, 1);
            break;
        case Operation.attach:
            program.add(RIGHT_BYTE, site);
            if (!at.isPresent) {
                program.add(INCREASE_BYTE, enzyme.attached.bits);
            }
            break;
        case Operation.oxidize:
            program.add(RIGHT_BYTE, site);
            if (at.isPresent && at.has(Property.polar)) {
                program.add(DECREASE_BYTE, propertyBit(Property.polar));
            } else if (at.isPresent) {
                program.add(INCREASE_BYTE, propertyBit(Property.polar));
            }
            break;
        case Operation.conjugate:
            program.add(RIGHT_BYTE, FLAG_CELL);
            if (!molecule.isConjugated) {
                program.add(INCREASE_BYTE, 1);
            }
            break;
    }
    return program;
}

float convertedOver(Rate rate, Ratio load, Time step) {
    float free = ENZYME_CAPACITY.value / (ENZYME_CAPACITY.value + load.value);
    return 1 - expf(-(rate * step).value * free);
}

struct Made {
    Enzyme enzyme;
    Molecule from;
    Maybe!Molecule product;
}

struct ProductCache {
    Array!Made known;

    Maybe!Molecule productOf(ref const Enzyme enzyme, Molecule molecule) {
        size_t index = 0;
        while (index < known.length && !(known.ptr[index].from == molecule && known.ptr[index].enzyme == enzyme)) {
            index += 1;
        }
        if (index < known.length) {
            return known.ptr[index].product;
        } else {
            Maybe!Molecule made = .productOf(enzyme, molecule);
            known.append(Made(enzyme, molecule, made));
            return made;
        }
    }

    void release() {
        known.release();
    }
}

void metabolize(ref Body body, const(Enzyme)[] enzymes, ref ProductCache cache, Time step) {
    uint existing = body.count;
    foreach (ref enzyme; enzymes) {
        Maybe!Molecule[MOST_SPECIES] products;
        Ratio gutLoad = Ratio(0);
        Ratio bloodLoad = Ratio(0);
        foreach (index; 0 .. existing) {
            products[index] = cache.productOf(enzyme, body.species[index].molecule);
            if (products[index].exists) {
                gutLoad = gutLoad + body.species[index].gut;
                bloodLoad = bloodLoad + body.species[index].blood;
            }
        }
        float inGut = convertedOver(GUT_ENZYME_RATE, gutLoad, step);
        float inBlood = convertedOver(BLOOD_ENZYME_RATE, bloodLoad, step);
        foreach (index; 0 .. existing) {
            if (products[index].exists && body.hasRoomFor(products[index].value)) {
                Ratio gut = body.species[index].gut * inGut;
                Ratio blood = body.species[index].blood * inBlood;
                body.species[index].gut = body.species[index].gut - gut;
                body.species[index].blood = body.species[index].blood - blood;
                Species* made = body.speciesFor(products[index].value);
                made.gut = made.gut + gut;
                made.blood = made.blood + blood;
            }
        }
    }
}
