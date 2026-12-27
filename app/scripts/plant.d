module app.scripts.plant;

import app.script : Script, degrees, materialNamed, named;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.moon : MOON_SOUNDING_HIGH, MoonWalker, ontoMoon, walkMoon;
import app.scripts.tests : AHEAD_DEGREES, AIR_ASIDE_OF_TRUNK, AIR_STRIDES, GROUND_BRED, SHIP_HEAVY, SHIP_LIGHT, toldSince;
import base.maybe : Maybe;
import base.numbers : higherOf, isNan;
import base.splitmix : SplitMix;
import base.units : Length, Time;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.node : ChunkSlot;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.lineage : Heft, Lineage;
import common.worldgen.palette : dressNamed;
import core.stdc.math : fabs, fabsf;
import contract.material : Material;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : Item;
import plugins.game.air : Atmosphere, airOver, paceAt, paceOf, paceOver;
import plugins.game.screens : isAddedShown;
import plugins.pharmacology.air : AirMix, GAS_COUNT, airOf;
import plugins.pharmacology.breeding : expressionIn, mixtureOf;
import plugins.pharmacology.kinetics : Body;
import plugins.pharmacology.collector : COLLECTION_RATE, breatheMachine;
import plugins.pharmacology.compounds : PLANT_DOSE;
import plugins.pharmacology.living : GROWN_SECONDS;
import plugins.pharmacology.player : EAT;
import plugins.pharmacology.panels : buildCollector;
import plugins.pharmacology.state : Told, organism, pharmacy;
import plugins.pharmacology.wild : MOST_MIXED, Mixture;
import walk = app.scripts.walk;

enum Time RIPENING_TIMESTEP = Time(0.1f);
enum Heft MONU_BRED = Heft(20);
enum Heft NEAR_MONU_BRED = Heft(19);
enum Heft HEAVY_CABIN_BRED = Heft(18);
enum double FIT_LANDING_SECONDS = 3;
immutable string[4] FIT_CROPS = ["base:fern", "base:flower", "base:moss", "base:thornbush"];

uint grownYield(ref Script world, Item crop, Heft bred) {
    Lineage genes = Lineage([31, 32, 33, 34]);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack.ofLiving(crop, 1, genes, bred);
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock(), "could not plant on the Monu");
    world.wait(GROWN_SECONDS.value / paceAt(world.game, world.game.characterState.position) + 1, RIPENING_TIMESTEP);
    world.check(world.breakBlock(), "could not harvest on the Monu");
    uint gathered = world.game.inventory.countOf(crop);
    world.look(degrees(0), degrees(-AHEAD_DEGREES));
    return gathered;
}

enum uint MOST_PLANTING_PLACES = 24;
enum uint PLANTING_STRIDES = 32;
enum double PLANTING_APART = 1;

bool isPlantingPlace(ref Script world) {
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    Maybe!Placement target = world.game.world.placementTarget();
    bool free = world.isOnGround() && target.exists && !world.game.isBodyOverlapping(ChunkSlot(world.game.world.graph.slotOf(target.value.chunk.node).value, target.value.chunk.corner), target.value);
    world.look(degrees(0), degrees(-AHEAD_DEGREES));
    return free;
}

void landOn(ref Script world, ref MoonWalker walker) {
    world.game.placeAt(walker.at, Length(MOON_SOUNDING_HIGH * world.game.blockLength().value));
    world.mode(MovementMode.walk);
    world.wait(FIT_LANDING_SECONDS);
}

void standWherePlantsFit(ref Script world, ref MoonWalker walker) {
    walkMoon(world, walker, AIR_ASIDE_OF_TRUNK, AIR_STRIDES);
    landOn(world, walker);
    uint places = 1;
    while (places < MOST_PLANTING_PLACES && !isPlantingPlace(world)) {
        walkMoon(world, walker, PLANTING_APART, PLANTING_STRIDES);
        landOn(world, walker);
        places += 1;
    }
}

void plantWeight(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    if (!world.isFailed) {
        standWherePlantsFit(world, walker);
        float weight = world.game.world.graph.ensureGravityAt(world.game.characterState.position).strength;
        uint slot = world.game.world.graph.slotOf(world.game.characterState.position.node).value;
        string best = FIT_CROPS[0];
        foreach (crop; FIT_CROPS) {
            if (expressionIn(world.game.pharmacy.habits, world.game.loaded.palette, world.game.materialNamed(crop), world.game.world.graph.stateAt(slot).climate.climate(world.game.loaded.palette)) > expressionIn(world.game.pharmacy.habits, world.game.loaded.palette, world.game.materialNamed(best), world.game.world.graph.stateAt(slot).climate.climate(world.game.loaded.palette))) {
                best = crop;
            }
        }
        uint fitted = grownYield(world, world.game.named(best), MONU_BRED);
        uint near = grownYield(world, world.game.named(best), NEAR_MONU_BRED);
        uint off = grownYield(world, world.game.named(best), HEAVY_CABIN_BRED);
        uint keptWeight = 0;
        foreach (ref stack; world.game.inventory.slots) {
            if (!stack.isEmpty && stack.bred == HEAVY_CABIN_BRED) {
                keptWeight += stack.count;
            }
        }
        world.link(Topic.gravity, Topic.plants, "A strain bred at 1.8 yields nothing extra at 2.0: ripe, it gives back only itself, still bred for 1.8, where the same genes bred within a tenth of the weight give more.", Heft.of(weight) == MONU_BRED && fitted > 1 && near == fitted && off == 1 && keptWeight == 1, Measure.of("weight where planted", weight), Measure.of("bred for 2.0", fitted), Measure.of("bred for 1.9", near), Measure.of("bred for 1.8", off));
    }
}

enum float OFF_WEIGHT = 0.2f;

void plantOchreWeight(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    if (!world.isFailed) {
        standWherePlantsFit(world, walker);
        float weight = world.game.world.graph.ensureGravityAt(world.game.characterState.position).strength;
        uint slot = world.game.world.graph.slotOf(world.game.characterState.position.node).value;
        string best = FIT_CROPS[0];
        foreach (crop; FIT_CROPS) {
            if (expressionIn(world.game.pharmacy.habits, world.game.loaded.palette, world.game.materialNamed(crop), world.game.world.graph.stateAt(slot).climate.climate(world.game.loaded.palette)) > expressionIn(world.game.pharmacy.habits, world.game.loaded.palette, world.game.materialNamed(best), world.game.world.graph.stateAt(slot).climate.climate(world.game.loaded.palette))) {
                best = crop;
            }
        }
        uint fitted = grownYield(world, world.game.named(best), Heft.of(weight));
        uint off = grownYield(world, world.game.named(best), Heft.of(weight + OFF_WEIGHT));
        world.link(Topic.gravity, Topic.plants, "On an Ochre too a strain yields extra only where it was bred for the weight: bred for the Ochre's own weight it gives more than itself, and bred for two tenths more it gives back only itself.", world.isOnGround() && fitted > 1 && off == 1, Measure.of("weight where planted", weight), Measure.of("bred for that weight", fitted), Measure.of("bred for two tenths more", off));
    }
}

enum float PACE_HEIGHT_STEP = 0.01f;
enum float PACE_LOWEST = -3;
enum float PACE_HIGHEST = 3;
enum float PACE_LEAST_STEP_SHARE = 0.05f;

void plantPaceSmooth(ref Script world) {
    ubyte monu = world.game.loaded.palette.dressNamed("ship:monu-ground").value;
    float largestStep = 0;
    float largestJump = 0;
    uint unreal = 0;
    const(Atmosphere)* atmosphere = &world.game.tables.atmosphere;
    float before = (*atmosphere).paceOver(monu, PACE_LOWEST);
    float steppedBefore = paceOf((*atmosphere).airOver(monu, PACE_LOWEST));
    for (float edges = PACE_LOWEST + PACE_HEIGHT_STEP; edges < PACE_HIGHEST; edges += PACE_HEIGHT_STEP) {
        float pace = (*atmosphere).paceOver(monu, edges);
        float stepped = paceOf((*atmosphere).airOver(monu, edges));
        if (!(pace > 0) || isNan(pace) || pace == float.infinity) {
            unreal += 1;
        }
        largestStep = higherOf(largestStep, fabsf(pace - before));
        largestJump = higherOf(largestJump, fabsf(stepped - steppedBefore));
        before = pace;
        steppedBefore = stepped;
    }
    world.claim(Topic.plants, "On Monu the pace of growth changes smoothly with height: between neighbouring heights a hundredth of an edge apart it moves by a small share of the step one air layer takes from the next.", unreal == 0 && largestJump > 0 && largestStep < PACE_LEAST_STEP_SHARE * largestJump, Measure.of("heights with no real pace", unreal), Measure.of("largest change between neighbouring heights", largestStep), Measure.of("largest step between the layers' own air", largestJump));
}

enum float EATEN_TOLERANCE = 0.01f;
enum double HALF_EAT_SECONDS = 0.5;

void plantEat(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory.slots[0] = Stack(world.game.named("base:flower"), 2);
    world.material(1);
    Time tried = world.time();
    world.check(!world.eat() && toldSince(world, Told.noGenes, tried), "ate a flower with no genes of its own");
    Lineage genes = Lineage([51, 52, 53, 54]);
    world.game.inventory.slots[0] = Stack.ofLiving(world.game.named("base:flower"), 2, genes, GROUND_BRED);
    world.pressed(EAT.name);
    world.wait(HALF_EAT_SECONDS);
    world.released(EAT.name);
    world.step();
    world.check(world.game.inventory.slots[0].count == 2 && world.game.organism.body.count == 0, "letting go of eat after %.1f s still ate", HALF_EAT_SECONDS);
    Mixture made = mixtureOf(world.game.pharmacy.habits, world.game.materialNamed("base:flower"), genes);
    world.check(world.eat() && world.game.inventory.slots[0].count == 1 && world.game.organism.body.count == made.count, "holding eat did not eat one flower: %u left, %u molecules in the body, %u in its mixture", world.game.inventory.slots[0].count, world.game.organism.body.count, made.count);
    if (!world.isFailed) {
        const(Body)* body = &world.game.organism.body;
        float eaten = 0;
        uint matched = 0;
        foreach (held; 0 .. body.count) {
            float amount = body.species.ptr[held].gut.value + body.species.ptr[held].blood.value;
            eaten += amount;
            foreach (index; 0 .. made.count) {
                if (body.species.ptr[held].molecule == made.molecules[index] && fabs(amount - PLANT_DOSE.value * made.shares[index]) < EATEN_TOLERANCE) {
                    matched += 1;
                }
            }
        }
        world.link(Topic.plants, Topic.body, "Eating a living block puts one dose of what its genes make into the body: the compound at the end of its pathway and any related compounds its leaky enzymes leave, each by its share.", matched == made.count && fabs(eaten - PLANT_DOSE.value) < EATEN_TOLERANCE, Measure.of("compounds in its mixture", made.count), Measure.of("amount in the body", eaten), Measure.of("one dose", PLANT_DOSE.value));
    }
    world.game.inventory.slots[1] = Stack(world.game.named("base:basalt"), 1);
    world.material(2);
    tried = world.time();
    uint held = world.game.inventory.slots[1].count;
    world.pressed(EAT.name);
    world.step();
    bool told = toldSince(world, Told.nothingToEat, tried);
    world.released(EAT.name);
    world.check(told && world.game.inventory.slots[1].count == held, "ate something that is not living");
}

enum uint MIXTURE_GENOMES = 81;
enum ulong MIXTURE_SALT = 0x4D49_5854;

void plantMixtures(ref Script world) {
    uint[MOST_MIXED + 1] sizes;
    SplitMix draw = SplitMix(MIXTURE_SALT);
    foreach (_; 0 .. MIXTURE_GENOMES) {
        Lineage genes;
        foreach (ref seed; genes.seeds) {
            seed = draw.next();
        }
        sizes[mixtureOf(world.game.pharmacy.habits, world.game.materialNamed("base:flower"), genes).count] += 1;
    }
    world.claim(Topic.plants, "A plant makes one compound or a few related ones: among wild flowers most make one, some also leave a precursor behind, and a few leave two.", sizes[1] > sizes[2] && sizes[2] > 0 && sizes[3] > 0, Measure.of("flowers", MIXTURE_GENOMES), Measure.of("making one", sizes[1]), Measure.of("making two", sizes[2]), Measure.of("making three", sizes[3]));
}

enum uint COLLECTOR_SLOT = 8;
enum double COLLECTING_SECONDS = 30;
enum float COLLECTED_TOLERANCE = 1e-3f;

void plantCollector(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.material(COLLECTOR_SLOT);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock(), "could not place the collector");
    world.wait(COLLECTING_SECONDS);
    world.interact();
    world.check(isAddedShown(world.game, &buildCollector), "right clicking the collector did not open it");
    world.game.breatheMachine();
    const(Body)* body = &world.game.organism.body;
    world.check(body.count == GAS_COUNT, "breathing the collected air dosed %u gases", body.count);
    if (!world.isFailed) {
        uint slot = world.game.world.graph.slotOf(world.game.characterState.position.node).value;
        AirMix air = airOf(world.game.loaded.palette, world.game.world.graph.stateAt(slot).climate.climate(world.game.loaded.palette));
        float expected = air.fractions[0].value * COLLECTION_RATE.value * cast(float) COLLECTING_SECONDS;
        float held = body.species.ptr[0].lung.value + body.species.ptr[0].blood.value;
        world.link(Topic.air, Topic.body, "A collector gathers a gas at its level in the local air times the collection rate, and breathing it in puts that much into the body.", fabs(held - expected) < COLLECTED_TOLERANCE + expected * 0.05f, Measure.of("seconds collecting", COLLECTING_SECONDS), Measure.of("first gas breathed in", held), Measure.of("predicted", expected));
        world.game.breatheMachine();
        float again = body.species.ptr[0].lung.value + body.species.ptr[0].blood.value;
        world.check(fabs(again - held) < COLLECTED_TOLERANCE, "collecting again at once added %.4f", again - held);
    }
}
