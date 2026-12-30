module plugins.pharmacology.breeding;

import core.stdc.math : expf;
import base.array : Array;
import base.maybe : Maybe;
import base.splitmix : SplitMix;
import common.material : Material, MaterialSet, has, including;
import common.worldgen.climate : Climate;
import common.worldgen.lineage : LINEAGE_SEEDS, Lineage, mutated;
import common.worldgen.palette : Palette;
import plugins.pharmacology.genome : Genome;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.organism : ReceptorHalf, STARTER_HALVES, keyFor;
import plugins.pharmacology.pocket : HalfPocket, Pocket, PocketKind, joined;
import plugins.pharmacology.wild : Mixture, mixtureFrom, productFrom;

enum ulong CROSS_SALT = 0xC2055_ED;
enum float SUITABILITY_STEEPNESS = 4;
enum float WET_HABIT_WETNESS = 0.45f;
enum float COLD_HABIT_WARMTH = -0.45f;
enum float HABIT_MARGIN = 0.5f;
enum float USUAL_LIVES = 2;

enum Thrives : ubyte {
    mild,
    cold,
    wet,
    arid,
}

struct Strand {
    Material fruit;
    float fruitShare = 0;
    uint leastCells = 1;
    uint mostCells = 1;
}

struct Habit {
    Maybe!Molecule core;
    Thrives thrives;
    float lives = USUAL_LIVES;
    Strand strand;
    Material bud;
}

struct Habits {
    Array!Habit habits;
    Array!Material bearers;
    Array!Material budders;
    MaterialSet living;
    MaterialSet plants;
    MaterialSet hanging;
    MaterialSet branching;
    MaterialSet drinks;
    MaterialSet purgers;

    void cover(uint materials) {
        foreach (_; 0 .. materials) {
            habits.append(Habit.init);
            bearers.append(Material.none);
            budders.append(Material.none);
        }
    }

    void addLiving(const(Material)[] materials...) {
        foreach (material; materials) {
            living = living.including(material);
        }
    }

    void addPlant(Material plant, Thrives thrives = Thrives.mild) {
        addLiving(plant);
        plants = plants.including(plant);
        habits.ptr[plant.id].thrives = thrives;
    }

    void addHanging(Material plant, float lives, Strand strand) {
        assert(strand.leastCells <= strand.mostCells);
        addPlant(plant);
        hanging = hanging.including(plant);
        habits.ptr[plant.id].lives = lives;
        habits.ptr[plant.id].strand = strand;
        if (strand.fruit != Material.none) {
            bearers.ptr[strand.fruit.id] = plant;
        }
    }

    void addBranching(Material plant, Material bud) {
        addLiving(plant);
        branching = branching.including(plant);
        habits.ptr[plant.id].bud = bud;
        budders.ptr[bud.id] = plant;
    }

    void addMakers(Molecule core, const(Material)[] makers...) {
        foreach (maker; makers) {
            habits.ptr[maker.id].core = Maybe!Molecule.of(core);
        }
    }

    void release() {
        habits.release();
        bearers.release();
        budders.release();
    }
}

Molecule coreFor(ref const Genome starter, PocketKind skipped, ReceptorHalf target) {
    HalfPocket[1] halves = [STARTER_HALVES[target].pocket];
    Pocket pocket = joined(halves[0], HalfPocket.init);
    return starter.keyFor(pocket, skipped, halves[]);
}

Molecule coreFor(ref const Genome starter, PocketKind skipped, ReceptorHalf first, ReceptorHalf second) {
    HalfPocket[2] halves = [STARTER_HALVES[first].pocket, STARTER_HALVES[second].pocket];
    Pocket pocket = joined(halves[0], halves[1]);
    return starter.keyFor(pocket, skipped, halves[]);
}

bool isDrink(ref const Habits habits, Material material) {
    return habits.drinks.has(material);
}

bool isPurge(ref const Habits habits, Material material) {
    return habits.purgers.has(material);
}

Habit habitOf(ref const Habits habits, Material plant) {
    return habits.habits.ptr[plant.id];
}

bool isLiving(ref const Habits habits, Material material) {
    return habits.living.has(material);
}

bool isPlant(ref const Habits habits, Material material) {
    return habits.plants.has(material);
}

bool isHanging(ref const Habits habits, Material material) {
    return habits.hanging.has(material);
}

float livesOf(ref const Habits habits, Material plant) {
    return habits.habits.ptr[plant.id].lives;
}

Strand strandOf(ref const Habits habits, Material plant) {
    return habits.habits.ptr[plant.id].strand;
}

Maybe!Material hangingPlantOf(ref const Habits habits, Material material) {
    if (habits.isHanging(material)) {
        return Maybe!Material.of(material);
    } else if (habits.bearers.ptr[material.id] != Material.none) {
        return Maybe!Material.of(habits.bearers.ptr[material.id]);
    } else {
        return Maybe!Material.init;
    }
}

bool isStrandOf(ref const Habits habits, Material plant, Material material) {
    return material == plant || (material == habits.strandOf(plant).fruit && material != Material.none);
}

bool isBranching(ref const Habits habits, Material material) {
    return habits.branching.has(material);
}

Material budOf(ref const Habits habits, Material plant) {
    return habits.habits.ptr[plant.id].bud;
}

Maybe!Material branchingPlantOf(ref const Habits habits, Material material) {
    if (habits.isBranching(material)) {
        return Maybe!Material.of(material);
    } else if (habits.budders.ptr[material.id] != Material.none) {
        return Maybe!Material.of(habits.budders.ptr[material.id]);
    } else {
        return Maybe!Material.init;
    }
}

bool isBodyOf(ref const Habits habits, Material plant, Material material) {
    return material == plant || (material == habits.budOf(plant) && material != Material.none);
}

Molecule productOf(ref const Habits habits, Material species, Lineage genes) {
    return productFrom(habits.habitOf(species).core, genes);
}

Mixture mixtureOf(ref const Habits habits, Material species, Lineage genes) {
    return mixtureFrom(habits.habitOf(species).core, genes);
}

Lineage crossed(Lineage first, Lineage second, ulong salt, float mutationOdds) {
    Lineage child;
    foreach (index; 0 .. LINEAGE_SEEDS) {
        bool fromFirst = (SplitMix(salt ^ CROSS_SALT ^ index).next() & 1) == 0;
        ulong seed = second.seeds[index];
        if (fromFirst) {
            seed = first.seeds[index];
        }
        child.seeds[index] = mutated(seed, salt ^ index, mutationOdds);
    }
    return child;
}

float suitabilityOf(ref const Habits habits, ref const Palette palette, Material plant, Climate climate) {
    float warmth = climate.warmth(palette);
    final switch (habits.habitOf(plant).thrives) {
        case Thrives.arid:
            return warmth - climate.wetness;
        case Thrives.cold:
            return COLD_HABIT_WARMTH - warmth + HABIT_MARGIN;
        case Thrives.wet:
            return climate.wetness - WET_HABIT_WETNESS + HABIT_MARGIN;
        case Thrives.mild:
            return HABIT_MARGIN - (climate.wetness * climate.wetness + warmth * warmth);
    }
}

float expressionIn(ref const Habits habits, ref const Palette palette, Material plant, Climate climate) {
    return 1 / (1 + expf(-SUITABILITY_STEEPNESS * habits.suitabilityOf(palette, plant, climate)));
}
