module plugins.pharmacology.breeding;

import core.stdc.math : expf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.names : enumNamed;
import base.splitmix : SplitMix;
import base.stdio : printed;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY, targetOf;
import common.material : MATERIAL_KIND, MaterialSet, has, materialCount, materialOfNode, withTrait;
import common.worldgen.climate : Climate;
import common.worldgen.lineage : LINEAGE_SEEDS, Lineage, mutated;
import plugins.api.api : Material;
import plugins.api.content : ContentRef, Holder;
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

__gshared Array!Habit habits;
__gshared Array!Material bearers;
__gshared Array!Material budders;
__gshared MaterialSet living;
__gshared MaterialSet plants;
__gshared MaterialSet hanging;
__gshared MaterialSet branching;
__gshared MaterialSet drinks;
__gshared MaterialSet purgers;

bool isDrink(Material material) {
    return drinks.has(material);
}

bool isPurge(Material material) {
    return purgers.has(material);
}

Habit habitOf(Material plant) {
    return habits.ptr[plant.id];
}

bool isLiving(Material material) {
    return living.has(material);
}

bool isPlant(Material material) {
    return plants.has(material);
}

bool isHanging(Material material) {
    return hanging.has(material);
}

float livesOf(Material plant) {
    return habits.ptr[plant.id].lives;
}

Strand strandOf(Material plant) {
    return habits.ptr[plant.id].strand;
}

Maybe!Material hangingPlantOf(Material material) {
    if (isHanging(material)) {
        return Maybe!Material.of(material);
    } else if (bearers.ptr[material.id] != Material.none) {
        return Maybe!Material.of(bearers.ptr[material.id]);
    } else {
        return Maybe!Material.init;
    }
}

bool isStrandOf(Material plant, Material material) {
    return material == plant || (material == strandOf(plant).fruit && material != Material.none);
}

bool isBranching(Material material) {
    return branching.has(material);
}

Material budOf(Material plant) {
    return habits.ptr[plant.id].bud;
}

Maybe!Material branchingPlantOf(Material material) {
    if (isBranching(material)) {
        return Maybe!Material.of(material);
    } else if (budders.ptr[material.id] != Material.none) {
        return Maybe!Material.of(budders.ptr[material.id]);
    } else {
        return Maybe!Material.init;
    }
}

bool isBodyOf(Material plant, Material material) {
    return material == plant || (material == budOf(plant) && material != Material.none);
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

void buildHabits(ref ContentGraph graph) {
    habits.resize(materialCount());
    bearers.resize(materialCount());
    budders.resize(materialCount());
    foreach (ref habit; habits.slice()) {
        habit = Habit.init;
    }
    foreach (ref bearer; bearers.slice()) {
        bearer = Material.none;
    }
    foreach (ref budder; budders.slice()) {
        budder = Material.none;
    }
    living = MaterialSet.init;
    plants = MaterialSet.init;
    hanging = MaterialSet.init;
    branching = MaterialSet.init;
    drinks = MaterialSet.init;
    purgers = MaterialSet.init;
    foreach (index; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(index, MATERIAL_KIND)) {
            Material material = materialOfNode(graph, index);
            ContentRef at = ContentRef(index, Holder.node);
            habits.ptr[material.id] = Habit(coreOf(graph, index), traitOf!Thrives(graph, index, "thrives"), cast(float) graph.number(at, "lives"), strandAt(graph, index), budAt(graph, index));
            living = living.withTrait(graph, at, material, "living");
            plants = plants.withTrait(graph, at, material, "plant");
            hanging = hanging.withTrait(graph, at, material, "hangs");
            branching = branching.withTrait(graph, at, material, "branches");
            drinks = drinks.withTrait(graph, at, material, "quenches");
            purgers = purgers.withTrait(graph, at, material, "purges");
            Strand strand = habits.ptr[material.id].strand;
            if (hanging.has(material) && strand.leastCells > strand.mostCells) {
                char[PROBLEM_CAPACITY] buffer;
                const(char)[] name = graph.nameOf(index);
                graph.report(graph.nodes.ptr[index].owner, printed(buffer[], "the hanging plant '%.*s' grows down fewest cells more than most", cast(int) name.length, name.ptr));
            }
            if (hanging.has(material) && strand.fruit != Material.none) {
                bearers.ptr[strand.fruit.id] = material;
            }
            Material bud = habits.ptr[material.id].bud;
            if (branching.has(material) && bud == Material.none) {
                char[PROBLEM_CAPACITY] buffer;
                const(char)[] name = graph.nameOf(index);
                graph.report(graph.nodes.ptr[index].owner, printed(buffer[], "the branching body '%.*s' names no bud for its tips", cast(int) name.length, name.ptr));
            }
            if (branching.has(material) && bud != Material.none) {
                budders.ptr[bud.id] = material;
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

Maybe!Molecule coreOf(ref ContentGraph graph, uint material) {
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
            return Maybe!Molecule.of(keyFor(pocket, skipped, halves[0 .. count]));
        }
    }
}

Molecule productOf(Material species, Lineage genes) {
    return productFrom(habitOf(species).core, genes);
}

Mixture mixtureOf(Material species, Lineage genes) {
    return mixtureFrom(habitOf(species).core, genes);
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

float suitabilityOf(Material plant, Climate climate) {
    float warmth = climate.warmth();
    final switch (habitOf(plant).thrives) {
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

float expressionIn(Material plant, Climate climate) {
    return 1 / (1 + expf(-SUITABILITY_STEEPNESS * suitabilityOf(plant, climate)));
}
