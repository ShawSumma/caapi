module app.meals;

import core.stdc.math : fabsf;
import base.numbers : clamped;
import base.splitmix : SplitMix;
import base.units : Ratio, Time;
import common.perception : CHANNEL_COUNT, DIALS, Perception;
import common.worldgen.lineage : Lineage;
import contract.material : Material;
import plugins.pharmacology.breeding : productOf;
import plugins.pharmacology.drives : Drives, ailing, felt, feltThrough;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.organism : Dose, Organism;
import plugins.pharmacology.signaling : SIGNAL_COUNT;
import plugins.pharmacology.tables : PharmacologyTables;

enum uint MEAL_SECONDS = 90;
enum float LEAST_EFFECT_SHOWN = 0.05f;
enum float STRONG_EFFECT = 0.25f;

enum Digestion : ubyte {
    whole,
    unchanged,
}

struct Meal {
    float[CHANNEL_COUNT] peak = 0;
    float harm = 0;

    uint effects(float least) const {
        uint count = 0;
        foreach (change; peak) {
            if (fabsf(change) > least) {
                count += 1;
            }
        }
        return count;
    }

    float strongest() const {
        float most = 0;
        foreach (change; peak) {
            if (fabsf(change) > most) {
                most = fabsf(change);
            }
        }
        return most;
    }
}

Meal eaten(ref const Drives drives, ref Organism body, Molecule molecule, Digestion digestion) {
    final switch (digestion) {
        case Digestion.whole:
            break;
        case Digestion.unchanged:
            body.enzymes.clear();
            break;
    }
    body.dose(Dose(molecule, Ratio(1), Route.ingested));
    Meal meal;
    foreach (second; 0 .. MEAL_SECONDS) {
        body.advance(Time(1));
        Ratio[SIGNAL_COUNT] signals = body.signaling.signals();
        Perception made = drives.ailing(drives.feltThrough(drives.felt(Perception.init, signals[]), body.receptors.slice(), body.activity.slice()), body.harm);
        if (body.harm.value > meal.harm) {
            meal.harm = body.harm.value;
        }
        foreach (channel; 0 .. CHANNEL_COUNT) {
            float change = clamped(made.level[channel].value, DIALS[channel].least, DIALS[channel].most);
            if (fabsf(change) > fabsf(meal.peak[channel])) {
                meal.peak[channel] = change;
            }
        }
    }
    return meal;
}

Organism starterBody(ref const PharmacologyTables tables) {
    return Organism.make(tables.starter.genome, tables.starter.vital);
}

Meal mealOf(ref const PharmacologyTables tables, Molecule molecule, Digestion digestion) {
    Organism body = tables.starterBody();
    Meal meal = tables.drives.eaten(body, molecule, digestion);
    body.release();
    return meal;
}

enum uint FEW_EFFECTS = 3;
enum float WORN_SHARE = 0.5f;
enum ulong MEAL_SALT = 0x5A_4D1E;

enum Breadth : ubyte {
    inert,
    precise,
    few,
    dirty,
}

Breadth breadthOf(uint effects) {
    if (effects == 0) {
        return Breadth.inert;
    } else if (effects == 1) {
        return Breadth.precise;
    } else if (effects <= FEW_EFFECTS) {
        return Breadth.few;
    } else {
        return Breadth.dirty;
    }
}

struct MealTally {
    uint meals;
    uint[Breadth.max + 1] breadths;
    uint strong;
    uint prodrugs;
    uint worn;
    uint harmful;
    uint[CHANNEL_COUNT] raised;
    uint[CHANNEL_COUNT] lowered;

    void add(ref const PharmacologyTables tables, Molecule product) {
        Organism body = tables.starterBody();
        Meal meal = tables.drives.eaten(body, product, Digestion.whole);
        Meal again = tables.drives.eaten(body, product, Digestion.whole);
        body.release();
        uint effects = meal.effects(LEAST_EFFECT_SHOWN);
        meals += 1;
        breadths[breadthOf(effects)] += 1;
        if (meal.strongest() > STRONG_EFFECT) {
            strong += 1;
        }
        if (meal.strongest() > LEAST_EFFECT_SHOWN && again.strongest() < meal.strongest() * WORN_SHARE) {
            worn += 1;
        }
        if (meal.harm > LEAST_EFFECT_SHOWN) {
            harmful += 1;
        }
        if (effects > 0 && tables.mealOf(product, Digestion.unchanged).effects(LEAST_EFFECT_SHOWN) == 0) {
            prodrugs += 1;
        }
        foreach (channel; 0 .. CHANNEL_COUNT) {
            if (meal.peak[channel] > LEAST_EFFECT_SHOWN) {
                raised[channel] += 1;
            } else if (meal.peak[channel] < -LEAST_EFFECT_SHOWN) {
                lowered[channel] += 1;
            }
        }
    }

    void addSpecies(ref const PharmacologyTables tables, Material species, uint count) {
        SplitMix draw = SplitMix(MEAL_SALT ^ species.id);
        foreach (sample; 0 .. count) {
            Lineage genes;
            foreach (ref seed; genes.seeds) {
                seed = draw.next();
            }
            add(tables, tables.habits.productOf(species, genes));
        }
    }

    uint active() const {
        return meals - breadths[Breadth.inert];
    }
}
