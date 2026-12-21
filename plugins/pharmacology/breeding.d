module plugins.pharmacology.breeding;

import core.stdc.math : expf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.names : enumNamed;
import base.splitmix : SplitMix;
import base.stdio : printed;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY, targetOf;
import common.material : MATERIAL_KIND, MaterialSet, Materials, has, materialCount, materialOfNode, withTrait;
import common.worldgen.climate : Climate;
import common.worldgen.lineage : LINEAGE_SEEDS, Lineage, mutated;
import common.worldgen.palette : Palette;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import plugins.pharmacology.genome : Genome;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.organism : halfNamed, keyFor;
import plugins.pharmacology.pocket : HalfPocket, Pocket, PocketKind, joined;
import plugins.pharmacology.wild : Mixture, mixtureFrom, productFrom;

enum ulong CROSS_SALT = 0xC2055_ED;
enum float SUITABILITY_STEEPNESS = 4;
enum float WET_HABIT_WETNESS = 0.45f;
enum float COLD_HABIT_WARMTH = -0.45f;
enum float HABIT_MARGIN = 0.5f;
enum uint MOST_TARGETS = 2;

enum Thrives : ubyte {
    mild,
    cold,
    wet,
    arid,
}

struct Strand {
    Material fruit;
    float fruitShare = 0;
    uint leastCells;
    uint mostCells;
}

struct Habit {
    Maybe!Molecule core;
    Thrives thrives;
    float lives = 0;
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

Strand strandAt(ref ContentGraph graph, uint node) {
    ContentRef at = ContentRef(node, Holder.node);
    Strand strand = Strand(Material.none, cast(float) graph.number(at, "fruit-share"), cast(uint) graph.number(at, "least-hang"), cast(uint) graph.number(at, "most-hang"));
    MaybeIndex!uint fruit = targetOf(graph, node, "fruit");
    if (fruit.exists) {
        strand.fruit = materialOfNode(graph, fruit.value);
    }
    return strand;
}

E traitOf(E)(ref const ContentGraph graph, uint node, string key) {
    return enumNamed!E(graph.textAt(ContentRef(node, Holder.node), key)).value;
}

void buildHabits(ref ContentGraph graph, ref const Materials materials, ref const Genome starter, ref Habits made) {
    uint count = materials.materialCount();
    made.habits.resize(count);
    made.bearers.resize(count);
    made.budders.resize(count);
    foreach (ref habit; made.habits.slice()) {
        habit = Habit.init;
    }
    foreach (ref bearer; made.bearers.slice()) {
        bearer = Material.none;
    }
    foreach (ref budder; made.budders.slice()) {
        budder = Material.none;
    }
    foreach (index; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(index, MATERIAL_KIND)) {
            Material material = materialOfNode(graph, index);
            ContentRef at = ContentRef(index, Holder.node);
            made.habits.ptr[material.id] = Habit(coreOf(graph, index, starter), traitOf!Thrives(graph, index, "thrives"), cast(float) graph.number(at, "lives"), strandAt(graph, index), budAt(graph, index));
            made.living = made.living.withTrait(graph, at, material, "living");
            made.plants = made.plants.withTrait(graph, at, material, "plant");
            made.hanging = made.hanging.withTrait(graph, at, material, "hangs");
            made.branching = made.branching.withTrait(graph, at, material, "branches");
            made.drinks = made.drinks.withTrait(graph, at, material, "quenches");
            made.purgers = made.purgers.withTrait(graph, at, material, "purges");
            Strand strand = made.habits.ptr[material.id].strand;
            MaterialSet hanging = made.hanging;
            MaterialSet branching = made.branching;
            if (hanging.has(material) && strand.leastCells > strand.mostCells) {
                char[PROBLEM_CAPACITY] buffer;
                const(char)[] name = graph.nameOf(index);
                graph.report(graph.nodes.ptr[index].owner, printed(buffer[], "the hanging plant '%.*s' grows down fewest cells more than most", cast(int) name.length, name.ptr));
            }
            if (hanging.has(material) && strand.fruit != Material.none) {
                made.bearers.ptr[strand.fruit.id] = material;
            }
            Material bud = made.habits.ptr[material.id].bud;
            if (branching.has(material) && bud == Material.none) {
                char[PROBLEM_CAPACITY] buffer;
                const(char)[] name = graph.nameOf(index);
                graph.report(graph.nodes.ptr[index].owner, printed(buffer[], "the branching body '%.*s' names no bud for its tips", cast(int) name.length, name.ptr));
            }
            if (branching.has(material) && bud != Material.none) {
                made.budders.ptr[bud.id] = material;
            }
        }
    }
}

Material budAt(ref ContentGraph graph, uint node) {
    MaybeIndex!uint bud = targetOf(graph, node, "bud");
    if (bud.exists) {
        return materialOfNode(graph, bud.value);
    } else {
        return Material.none;
    }
}

Maybe!Molecule coreOf(ref ContentGraph graph, uint material, ref const Genome starter) {
    MaybeIndex!uint chemistry = targetOf(graph, material, "makes");
    if (!chemistry.exists) {
        return Maybe!Molecule.init;
    } else {
        HalfPocket[MOST_TARGETS] halves;
        uint count = 0;
        uint broken = 0;
        foreach (edge; graph.edgesFrom(chemistry.value)) {
            if (graph.isEdgeKind(edge, "targets")) {
                Maybe!HalfPocket half = halfNamed(graph, graph.edges.ptr[edge].to);
                if (half.exists) {
                    halves[count] = half.value;
                    count += 1;
                } else {
                    broken += 1;
                }
            }
        }
        if (broken > 0) {
            return Maybe!Molecule.init;
        } else {
            HalfPocket far = HalfPocket.init;
            if (count == MOST_TARGETS) {
                far = halves[1];
            }
            Pocket pocket = joined(halves[0], far);
            PocketKind skipped = traitOf!PocketKind(graph, chemistry.value, "skips");
            return Maybe!Molecule.of(starter.keyFor(pocket, skipped, halves[0 .. count]));
        }
    }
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
