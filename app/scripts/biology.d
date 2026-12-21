module app.scripts.biology;

import app.meals : Breadth, MealTally;
import app.script : Script, degrees, insightNamed, materialNamed, named;
import app.scripts.claims : Measure, Topic, claim, link;
import base.maybe : Maybe;
import base.numbers : clamped, higherOf, lowerOf;
import base.units : Ratio, Time;
import base.vector3 : Vec3, scaled;
import common.graph : Graph;
import common.material : has, materialCount, nameHashOf;
import common.perception : CHANNEL_COUNT, Channel, DIALS, DialGroup, Perception, REVEAL_ON_LEVEL, Sense, SenseKind, levelOf, senseNamed;
import common.position : Position;
import common.worldgen.lineage : Lineage;
import core.stdc.math : fabs;
import geometry.cube : Cell;
import geometry.lorentz : Shift = Motion;
import contract.material : Material;
import plugins.crafting.inventory : Stack;
import plugins.game.air : airAround;
import plugins.game.around : BlockSpot, spotAt;
import plugins.pharmacology.breeding : isLiving, productOf;
import plugins.pharmacology.drives : feltThrough, felt, shownResponse;
import plugins.pharmacology.kinetics : Body, MOST_SPECIES, Route, Species;
import plugins.pharmacology.molecule : Fragment, Molecule, rotated, withFragment;
import plugins.pharmacology.organism : DOSE_ROOM, Dose, Organism;
import plugins.pharmacology.compounds : PLANT_DOSE;
import plugins.pharmacology.pocket : Binding, TRANSDUCER_COUNT, efficacyOf;
import plugins.pharmacology.state : organism, pharmacy;
import plugins.pharmacology.signaling : REST_TICK, SIGNAL_COUNT, Signaling;
import plugins.pharmacology.tape : Run, ran;
import plugins.pharmacology.wild : cellGenes, speciesGenes;
import app.scripts.tests : HIDDEN_RISE, HIDDEN_STAIR, ONSET_STEP_SECONDS;
import climb = app.scripts.climb;
import walk = app.scripts.walk;

enum string MIST_FAMILY = "base:mist";
enum string TIDE_FAMILY = "base:tide";
enum string EMBER_FAMILY = "base:ember";
enum string SEEN_TIDE = "pharmacology:seen-tide";
enum uint OPENS_MIST = 0;
enum uint OPENS_SWAY = 1;
enum double DOSE_ONSET = 4;

float familyLevel(ref Script world, string family) {
    Ratio[SIGNAL_COUNT] signals = organism(world.game).signaling.signals();
    Perception made = felt(world.game.pharmacy.drives, Perception.init, signals[]);
    return made.levelOf(senseNamed(family, world.game.loaded.materials).value).value;
}

void biologyTide(ref Script world) {
    world.plane(degrees(0));
    float sober = familyLevel(world, TIDE_FAMILY);
    organism(world.game).dose(world.game.pharmacy.starter.doses.ptr[OPENS_SWAY]);
    world.wait(DOSE_ONSET);
    float mist = familyLevel(world, MIST_FAMILY);
    float tide = familyLevel(world, TIDE_FAMILY);
    bool journaled = world.game.noticed.has(world.game.insightNamed(SEEN_TIDE).id);
    world.claim(Topic.learning, "Seeing a hidden family for the first time puts it in the journal: the dose that shows tide adds the entry about the tide.", journaled, Measure.of("insight", SEEN_TIDE));
    world.link(Topic.body, Topic.perception, "Tide shows to a body whose mist signal is held below rest: a dose that opens sway pushes mist down, and the tide family's level passes the line where a family is revealed while the mist family's stays under it.", sober < REVEAL_ON_LEVEL && tide > REVEAL_ON_LEVEL && mist < REVEAL_ON_LEVEL, Measure.of("tide level sober", sober), Measure.of("seconds after the dose", DOSE_ONSET), Measure.of("tide level", tide), Measure.of("mist level", mist), Measure.of("revealed above", REVEAL_ON_LEVEL));
}

enum uint REBOUND_DOSES = 9;
enum double REBOUND_GAP = 20;
enum double REBOUND_WATCH = 300;
enum double REBOUND_TICK = 2;

void biologyRebound(ref Script world) {
    world.plane(degrees(0));
    float most = -float.infinity;
    foreach (_; 0 .. REBOUND_DOSES) {
        organism(world.game).dose(world.game.pharmacy.starter.doses.ptr[OPENS_MIST]);
        world.wait(REBOUND_GAP);
        most = higherOf(most, familyLevel(world, TIDE_FAMILY));
    }
    float after = -float.infinity;
    double at = 0;
    double waited = 0;
    while (waited < REBOUND_WATCH) {
        world.wait(REBOUND_TICK);
        waited += REBOUND_TICK;
        float level = familyLevel(world, TIDE_FAMILY);
        if (level > after) {
            after = level;
            at = waited;
        }
    }
    world.link(Topic.body, Topic.perception, "Withdrawal shows tide: while doses that open mist are kept up the tide family stays under the line where a family is revealed, and after they stop the mist signal falls below rest and tide passes it.", most < REVEAL_ON_LEVEL && after > REVEAL_ON_LEVEL, Measure.of("doses", REBOUND_DOSES), Measure.of("seconds apart", REBOUND_GAP), Measure.of("highest tide level while dosing", most), Measure.of("highest after", after), Measure.of("seconds after the last gap", at), Measure.of("revealed above", REVEAL_ON_LEVEL));
}

void biologyEmber(ref Script world) {
    world.plane(degrees(0));
    organism(world.game).dose(world.game.pharmacy.starter.doses.ptr[OPENS_MIST]);
    world.wait(DOSE_ONSET);
    float alone = familyLevel(world, EMBER_FAMILY);
    float mist = familyLevel(world, MIST_FAMILY);
    organism(world.game).dose(world.game.pharmacy.starter.doses.ptr[OPENS_SWAY]);
    world.wait(DOSE_ONSET);
    float both = familyLevel(world, EMBER_FAMILY);
    world.link(Topic.body, Topic.perception, "Ember does not show to a body that only has mist: the dose that reveals the mist family leaves the ember family under the line where a family is revealed.", mist > REVEAL_ON_LEVEL && alone < REVEAL_ON_LEVEL, Measure.of("mist level", mist), Measure.of("ember level", alone), Measure.of("ember level with sway opened too", both), Measure.of("revealed above", REVEAL_ON_LEVEL));
    float weakMist = levelUnder(world, MIST_FAMILY, WEAK_DRIVE);
    float weakEmber = levelUnder(world, EMBER_FAMILY, WEAK_DRIVE);
    float fullEmber = levelUnder(world, EMBER_FAMILY, 1);
    world.link(Topic.body, Topic.perception, "Ember asks more of a compound than mist does: with the first trigger driven part way the mist family passes the line where a family is revealed and ember does not, and with it driven fully ember passes too.", weakMist > REVEAL_ON_LEVEL && weakEmber < REVEAL_ON_LEVEL && fullEmber > REVEAL_ON_LEVEL, Measure.of("first trigger driven at", WEAK_DRIVE), Measure.of("mist level", weakMist), Measure.of("ember level", weakEmber), Measure.of("ember level driven fully", fullEmber), Measure.of("revealed above", REVEAL_ON_LEVEL));
}

enum double ROUTE_WATCH = 6;
enum uint OXIDIZED_CELL = 13;
enum ubyte OXIDIZED_FRAGMENT = 3;

float reworkedAfter(ref Script world, Molecule molecule, Route route) {
    world.game.startOver();
    organism(world.game).dose(Dose(molecule, PLANT_DOSE, route));
    world.wait(ROUTE_WATCH);
    const(Body)* body = &organism(world.game).body;
    float reworked = 0;
    foreach (held; 0 .. body.count) {
        if (body.species[held].molecule != molecule) {
            reworked += body.species[held].gut.value + body.species[held].lung.value + body.species[held].blood.value;
        }
    }
    return reworked;
}

void biologyRoute(ref Script world) {
    world.plane(degrees(0));
    Molecule molecule = Molecule.init.withFragment(OXIDIZED_CELL, Fragment.of(OXIDIZED_FRAGMENT));
    float swallowed = reworkedAfter(world, molecule, Route.ingested);
    float breathed = reworkedAfter(world, molecule, Route.inhaled);
    world.claim(Topic.body, "The route matters to what reaches you: the body's enzymes rework a compound in the gut and the blood but not in the lungs, so the same dose swallowed comes out more reworked than breathed in.", swallowed > breathed, Measure.of("seconds watched", ROUTE_WATCH), Measure.of("reworked when swallowed", swallowed), Measure.of("reworked when breathed in", breathed));
}

enum uint SHIELD_CELL = 26;

float keptAfter(ref Script world, Molecule molecule, Maybe!Molecule shield) {
    world.game.startOver();
    organism(world.game).dose(Dose(molecule, PLANT_DOSE, Route.ingested));
    if (shield.exists) {
        organism(world.game).dose(Dose(shield.value, PLANT_DOSE * SHIELD_DOSES, Route.ingested));
    }
    world.wait(ROUTE_WATCH);
    const(Species)* held = &organism(world.game).body.species[organism(world.game).body.indexOf(molecule)];
    return held.gut.value + held.blood.value;
}

enum uint SHIELD_DOSES = 3;

void biologyShield(ref Script world) {
    world.plane(degrees(0));
    Molecule molecule = Molecule.init.withFragment(OXIDIZED_CELL, Fragment.of(OXIDIZED_FRAGMENT));
    Molecule shield = molecule.withFragment(SHIELD_CELL, Fragment.of(OXIDIZED_FRAGMENT));
    float shieldReworked = reworkedAfter(world, shield, Route.ingested);
    float alone = keptAfter(world, molecule, Maybe!Molecule.init);
    float shielded = keptAfter(world, molecule, Maybe!Molecule.of(shield));
    world.claim(Topic.body, "The body's enzymes can be filled: a compound swallowed with three doses of another that the same enzyme reworks comes through less reworked than swallowed alone, because the enzyme is busy with the other.", shieldReworked > 0 && shielded > alone, Measure.of("seconds watched", ROUTE_WATCH), Measure.of("the other compound reworked alone", shieldReworked), Measure.of("first compound left unreworked alone", alone), Measure.of("with the other", shielded));
}

enum float HETEROMER_AGREES = 1e-4f;
enum uint HETEROMER_DOSES = 2;

void biologyHeteromer(ref Script world) {
    world.plane(degrees(0));
    foreach (_; 0 .. HETEROMER_DOSES) {
        organism(world.game).dose(world.game.pharmacy.starter.doses.ptr[OPENS_MIST]);
        organism(world.game).dose(world.game.pharmacy.starter.doses.ptr[OPENS_SWAY]);
    }
    world.wait(DOSE_ONSET);
    const(Organism)* body = &organism(world.game);
    Ratio[SIGNAL_COUNT] signals = body.signaling.signals();
    Perception bySignals = felt(world.game.pharmacy.drives, Perception.init, signals[]);
    Perception both = feltThrough(world.game.pharmacy.drives, bySignals, body.receptors.slice(), body.activity.slice());
    Sense view = Sense.of(Channel.fieldOfView);
    float added = both.levelOf(view).value - bySignals.levelOf(view).value;
    float predicted = 0;
    uint widening = 0;
    uint narrowing = 0;
    foreach (ref drive; world.game.pharmacy.drives.receptors.slice()) {
        if (drive.sense == view && drive.gain > 0) {
            widening += 1;
        }
        if (drive.sense == view && drive.gain < 0) {
            narrowing += 1;
        }
        foreach (index, ref receptor; body.receptors.slice()) {
            if (drive.sense == view && drive.isOn(receptor)) {
                predicted += shownResponse(body.activity.ptr[index].value) * drive.gain;
            }
        }
    }
    world.link(Topic.body, Topic.perception, "A receptor made of two different halves can do what neither half's own pair does, and a parametric effect has receptors that push it each way: the field of view is widened by one heteromer and narrowed by another, each by its drive's gain times how far its answer passes the least the body notices, on top of what the three signals do.", widening > 0 && narrowing > 0 && predicted != 0 && fabs(added - predicted) < HETEROMER_AGREES, Measure.of("receptors that widen the view", widening), Measure.of("that narrow it", narrowing), Measure.of("predicted from the receptors", predicted), Measure.of("view changed by", added));
}

enum float TURN_AGREES = 1e-5f;

void biologyTape(ref Script world) {
    world.plane(degrees(0));
    organism(world.game).dose(world.game.pharmacy.starter.doses.ptr[OPENS_MIST]);
    organism(world.game).dose(world.game.pharmacy.starter.doses.ptr[OPENS_SWAY]);
    world.wait(DOSE_ONSET);
    Organism* body = &organism(world.game);
    uint answering = 0;
    uint rewriting = 0;
    float worst = 0;
    float[TRANSDUCER_COUNT] signalled = 0;
    foreach (index, ref receptor; body.receptors.slice()) {
        float predicted = 0;
        foreach (held; 0 .. body.body.count) {
            Molecule molecule = body.body.species[held].molecule;
            Binding binding = body.cache.bindingOf(receptor.pocket, molecule);
            Run run = ran(receptor.pocket, molecule.rotated(binding.pose));
            float full = body.bound.ptr[index][held].value;
            float whole = 0;
            foreach (transducer, efficacy; efficacyOf(receptor.pocket, run)) {
                whole += efficacy.value;
                signalled[transducer] += receptor.amount.value * full * efficacy.value;
            }
            predicted += full * clamped(whole, -1.0f, 1.0f);
            if (run.rewritten > 0 && full > 0) {
                rewriting += 1;
            }
        }
        worst = higherOf(worst, cast(float) fabs(predicted * body.reserve.ptr[index].value - body.activity.ptr[index].value));
        if (fabs(body.activity.ptr[index].value) > 0) {
            answering += 1;
        }
    }
    float signalGap = 0;
    foreach (transducer; 0 .. TRANSDUCER_COUNT) {
        signalGap = higherOf(signalGap, cast(float) fabs(signalled[transducer] - body.activation[transducer].value));
    }
    world.claim(Topic.body, "Everything a receptor does is what its pair of halves and the compound in it do when joined into one tape and run as a program whose code and data are the same bytes: it drives each signal's transducer by its amount times how full it is times the share of that transducer's trigger cells the run rewrote, less the brakes it rewrote, and its own answer is how full it is times those drives together, less what wear has taken.", worst < TURN_AGREES && signalGap < TURN_AGREES && answering > 0, Measure.of("receptors answering", answering), Measure.of("pairs whose run rewrote the pocket", rewriting), Measure.of("largest gap in the answers from the runs", worst),Measure.of("largest gap in the signals' drive from the runs", signalGap));
    uint written = 0;
    uint found = 0;
    foreach (index, ref receptor; body.receptors.slice()) {
        foreach (held; 0 .. body.body.count) {
            Molecule molecule = body.body.species[held].molecule;
            Maybe!Molecule product = body.cache.bindingOf(receptor.pocket, molecule).product;
            if (product.exists && body.bound.ptr[index][held].value > 0) {
                written += 1;
                if (body.body.indexOf(product.value) < body.body.count) {
                    found += 1;
                }
            }
        }
    }
    world.claim(Topic.body, "The same run rewrites the compound: the half of the tape that held it comes out as a new compound, and the body turns some of what a receptor holds into it, so compounds are made from compounds by the receptors they sit in, until products fill all but the room the body keeps for doses.", written > 0 && found > 0 && (found == written || body.body.count == MOST_SPECIES - DOSE_ROOM) && body.body.count <= MOST_SPECIES - DOSE_ROOM, Measure.of("held pairs whose run wrote a new compound", written), Measure.of("of those products in the blood", found), Measure.of("compounds in the body", body.body.count), Measure.of("room kept for doses", DOSE_ROOM));
}

enum float LEAST_KEY_DRIVE = 0.5f;

void biologyKeys(ref Script world) {
    world.plane(degrees(0));
    Organism* body = &organism(world.game);
    Measure[MOST_KEY_MEASURES] measures;
    uint count = 0;
    uint opened = 0;
    foreach (dose; 0 .. world.game.pharmacy.starter.doses.length) {
        Molecule key = world.game.pharmacy.starter.doses.ptr[dose].molecule;
        float most = 0;
        foreach (ref receptor; body.receptors.slice()) {
            foreach (efficacy; body.cache.bindingOf(receptor.pocket, key).efficacy) {
                most = higherOf(most, cast(float) fabs(efficacy.value));
            }
        }
        if (most >= LEAST_KEY_DRIVE) {
            opened += 1;
        }
        measures[count] = Measure.of("starter dose", cast(uint) dose);
        measures[count + 1] = Measure.of("strongest drive of a transducer", most);
        count += 2;
    }
    world.claim(Topic.body, "The starter doses are keys found by the machine: run against the receptors, each drives some receptor's transducer at least half way, by what its run rewrites in the trigger or brake cells.", opened == world.game.pharmacy.starter.doses.length, measures[0 .. count]);
}

enum uint MOST_KEY_MEASURES = 8;

enum double TOLERANCE_WATCH = 60;

float leastReserveAfter(ref Script world, uint drinksFirst) {
    world.game.startOver();
    foreach (_; 0 .. drinksFirst) {
        world.game.inventory.slots[0] = Stack(world.game.named("base:water"), 1);
        world.material(1);
        world.check(world.eat() && world.game.inventory.slots[0].isEmpty, "holding eat with water did not drink it");
    }
    organism(world.game).dose(world.game.pharmacy.starter.doses.ptr[OPENS_MIST]);
    world.wait(TOLERANCE_WATCH);
    float least = 1;
    foreach (left; organism(world.game).reserve.slice()) {
        least = lowerOf(least, left.value);
    }
    return least;
}

void biologyWater(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    float dry = leastReserveAfter(world, 0);
    float watered = leastReserveAfter(world, 1);
    world.claim(Topic.body, "Drinking water slows tolerance: a minute after the same dose, the most worn receptor of a body that drank first has lost less than half as much as that of one that did not.", dry < 1 && 1 - watered < (1 - dry) / 2, Measure.of("left dry", dry), Measure.of("left after drinking", watered));
}

void biologySunlight(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    organism(world.game).dose(world.game.pharmacy.starter.doses.ptr[OPENS_MIST]);
    organism(world.game).dose(world.game.pharmacy.starter.doses.ptr[OPENS_SWAY]);
    world.wait(ROUTE_WATCH);
    uint before = organism(world.game).body.count;
    world.game.inventory.slots[0] = Stack(world.game.named("base:sunlight"), 1);
    world.material(1);
    bool ate = world.eat();
    world.claim(Topic.body, "Eating sunlight clears the body of every compound in it.", ate && before > 0 && organism(world.game).body.count == 0, Measure.of("compounds before", before), Measure.of("after", organism(world.game).body.count));
}

enum uint MEALS_PER_SPECIES = 10;

void biologyWildMeals(ref Script world) {
    MealTally tally;
    foreach (id; 1 .. world.game.loaded.materials.materialCount()) {
        Material material = Material(cast(ubyte) id);
        if (isLiving(world.game.pharmacy.habits, material)) {
            tally.addSpecies(world.game.pharmacy, material, MEALS_PER_SPECIES);
        }
    }
    uint precise = tally.breadths[Breadth.precise];
    uint dirty = tally.breadths[Breadth.dirty];
    world.claim(Topic.body, "Wild compounds differ in how much they touch: some change one thing the body feels, and some change more than three.", precise > 0 && dirty > 0, Measure.of("meals", tally.meals), Measure.of("changing one thing", precise), Measure.of("changing two or three", tally.breadths[Breadth.few]), Measure.of("changing more", dirty), Measure.of("changing nothing", tally.breadths[Breadth.inert]));
    world.claim(Topic.body, "Some compounds do nothing as eaten and act only once the body has changed them.", tally.prodrugs > 0 && tally.prodrugs < tally.active(), Measure.of("meals that act", tally.active()), Measure.of("only once changed", tally.prodrugs));
    world.claim(Topic.body, "Some compounds wear the body out, so that a second meal does less than half as much, and most that act do not.", tally.worn > 0 && 2 * tally.worn < tally.active(), Measure.of("meals that act", tally.active()), Measure.of("much weaker the second time", tally.worn));
    world.claim(Topic.body, "Some compounds do harm, and most that act do not.", tally.harmful > 0 && 2 * tally.harmful < tally.active(), Measure.of("meals that act", tally.active()), Measure.of("harmful", tally.harmful));
}

void biologyEveryEffect(ref Script world) {
    world.plane(degrees(0));
    uint unheard = 0;
    uint driven = 0;
    foreach (channel; 0 .. CHANNEL_COUNT) {
        uint count = 0;
        foreach (ref drive; world.game.pharmacy.drives.receptors.slice()) {
            if (drive.sense == Sense.of(cast(Channel) channel)) {
                count += 1;
            }
        }
        if (count == 0) {
            unheard += 1;
        } else {
            driven += 1;
        }
    }
    const(Organism)* body = &organism(world.game);
    uint doubled = 0;
    uint astray = 0;
    foreach (ref receptor; body.receptors.slice()) {
        uint count = 0;
        Maybe!DialGroup first;
        foreach (ref drive; world.game.pharmacy.drives.receptors.slice()) {
            if (drive.isOn(receptor)) {
                count += 1;
                if (drive.sense.kind == SenseKind.channel) {
                    DialGroup group = DIALS[drive.sense.index].group;
                    if (first.exists && first.value != group) {
                        astray += 1;
                    }
                    first = Maybe!DialGroup.of(group);
                }
            }
        }
        if (count > 1) {
            doubled += 1;
        }
    }
    world.claim(Topic.body, "Every effect the engine reads can be reached through the starter body: each perception channel is driven by at least one receptor type, and a receptor type that drives more than one number drives numbers of one effect only.", unheard == 0 && astray == 0, Measure.of("channels", CHANNEL_COUNT), Measure.of("driven by a receptor", driven), Measure.of("receptor types in the body", body.receptors.length), Measure.of("receptors driving several numbers of one effect", doubled), Measure.of("receptors driving two effects", astray));
}

enum uint WILD_FLOWERS = 27;
enum double FLOWER_WATCH = 30;
enum double FLOWER_TICK = 0.5;
enum Time WILD_TIMESTEP = Time(0.1f);

float mostAfterEating(ref Script world, Lineage genes, Material species, string family, Route route, uint count) {
    organism(world.game).dose(Dose(productOf(world.game.pharmacy.habits, species, genes), PLANT_DOSE * count, route));
    float most = -float.infinity;
    double waited = 0;
    while (waited < FLOWER_WATCH) {
        world.wait(FLOWER_TICK);
        waited += FLOWER_TICK;
        most = higherOf(most, familyLevel(world, family));
    }
    return most;
}

struct Eaten {
    uint shown;
    float best;
}

Eaten eatWild(ref Script world, string plant, string family, Route route, uint count) {
    world.setTimestep(WILD_TIMESTEP);
    Graph* graph = &world.game.world.graph;
    Position here = world.game.characterState.position;
    Material species = world.game.materialNamed(plant);
    Lineage genes = speciesGenes(graph.stateAt(graph.slotOf(here.node).value).lineage, world.game.loaded.materials.nameHashOf(species));
    ulong spice = here.node.spice();
    Eaten eaten = Eaten(0, -float.infinity);
    foreach (cell; 0 .. WILD_FLOWERS) {
        world.game.startOver();
        float most = mostAfterEating(world, cellGenes(genes, spice ^ cell), species, family, route, count);
        eaten.best = higherOf(eaten.best, most);
        if (most > REVEAL_ON_LEVEL) {
            eaten.shown += 1;
        }
    }
    return eaten;
}

void biologyWildTide(ref Script world) {
    world.plane(degrees(0));
    world.step();
    Eaten mushroom = eatWild(world, "base:mushroom-cap", TIDE_FAMILY, Route.ingested, 1);
    Eaten thornbush = eatWild(world, "base:thornbush", TIDE_FAMILY, Route.ingested, 1);
    Eaten moss = eatWild(world, "base:moss", TIDE_FAMILY, Route.ingested, 1);
    Eaten fern = eatWild(world, "base:fern", TIDE_FAMILY, Route.ingested, 1);
    world.link(Topic.body, Topic.perception, "Some wild strains of mushroom cap show tide when one is eaten, and no wild strain of thornbush, moss or fern does.", mushroom.shown > 0 && thornbush.shown == 0 && moss.shown == 0 && fern.shown == 0, Measure.of("wild strains tried of each", WILD_FLOWERS), Measure.of("mushroom caps that showed tide", mushroom.shown), Measure.of("thornbush", thornbush.shown), Measure.of("its highest tide level", thornbush.best), Measure.of("moss", moss.shown), Measure.of("fern", fern.shown));
}

void biologyWildMist(ref Script world) {
    world.plane(degrees(0));
    world.step();
    Eaten fern = eatWild(world, "base:fern", MIST_FAMILY, Route.ingested, 1);
    Eaten flower = eatWild(world, "base:flower", MIST_FAMILY, Route.ingested, 1);
    world.link(Topic.body, Topic.perception, "Some wild strains of fern and of flower show mist when one is eaten.", fern.shown > 0 && flower.shown > 0, Measure.of("wild strains tried of each", WILD_FLOWERS), Measure.of("ferns that showed mist", fern.shown), Measure.of("flowers", flower.shown), Measure.of("highest mist level", higherOf(fern.best, flower.best)));
}

void biologyWildEmber(ref Script world) {
    world.plane(degrees(0));
    world.step();
    Eaten fern = eatWild(world, "base:fern", EMBER_FAMILY, Route.ingested, 1);
    Eaten flower = eatWild(world, "base:flower", EMBER_FAMILY, Route.ingested, 1);
    world.link(Topic.body, Topic.perception, "Some wild strains of fern show ember when one is eaten, and no wild flower eaten alone does.", fern.shown > 0 && flower.shown == 0, Measure.of("wild strains tried of each", WILD_FLOWERS), Measure.of("ferns that showed ember", fern.shown), Measure.of("highest ember level from a flower", flower.best), Measure.of("revealed above", REVEAL_ON_LEVEL));
}

enum uint DRIVEN_TICKS = 200;
enum float WEAK_DRIVE = 0.4f;

float levelUnder(ref Script world, string family, float first) {
    Signaling body = Signaling.atRest();
    Ratio[TRANSDUCER_COUNT] driven = [Ratio(first), Ratio(0)];
    foreach (_; 0 .. DRIVEN_TICKS) {
        body.advance(driven, REST_TICK, 1);
    }
    Ratio[SIGNAL_COUNT] signals = body.signals();
    Perception made = felt(world.game.pharmacy.drives, Perception.init, signals[]);
    return made.levelOf(senseNamed(family, world.game.loaded.materials).value).value;
}

enum double MOST_ONSET_SECONDS = 30;
enum double SOBER_SECONDS = 20;
enum float SOBER_SIGNAL = 1e-4f;

void biologyDosedClimb(ref Script world) {
    world.structure(HIDDEN_STAIR);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.dose();
    double waited = 0;
    while (!world.isFailed && !world.game.reveal.revealed.has(world.game.materialNamed("base:mist-stone")) && waited < MOST_ONSET_SECONDS) {
        world.wait(ONSET_STEP_SECONDS);
        waited += ONSET_STEP_SECONDS;
    }
    world.link(Topic.body, Topic.perception, "A swallowed dose of the first starter compound raises the mist signal until the hidden mist blocks are revealed.", world.game.reveal.revealed.has(world.game.materialNamed("base:mist-stone")), Measure.of("seconds until revealed", waited), Measure.of("mist signal then", world.game.organism.signaling.signalOf(0).value));
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.link(Topic.perception, Topic.movement, "Blocks that a dose reveals are solid: the body can climb a stair made of them.", !world.routeWaypoint(reached + 1).exists && world.altitude().value > HIDDEN_RISE, Measure.of("climbed to", world.altitude().value), Measure.of("stops reached", reached));
}

void biologySober(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.wait(SOBER_SECONDS);
    foreach (signal; 0 .. 3) {
        float level = world.game.organism.signaling.signalOf(signal).value;
        world.claim(Topic.body, "With nothing in the body, its signals stay at rest.", level <= SOBER_SIGNAL && level >= -SOBER_SIGNAL, Measure.of("signal", signal), Measure.of("level", level));
    }
}

enum double FUMES_SECONDS = 60;

float harmOnBlock(ref Script world, string ground) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.wait(walk.SETTLE_SECONDS);
    if (ground.length > 0) {
        Position at = world.game.characterState.position;
        Vec3!float down = world.game.characterState.up.scaled(-(world.game.character.halfHeight.value + world.game.blockLength().value / 2));
        Maybe!BlockSpot spot = spotAt(world.game, Position(at.node, at.local * Shift!float.shift(down)));
        if (spot.exists) {
            uint cell = spot.value.cell;
            ubyte dimension = world.game.world.graph.layout.dimension;
            world.game.world.setVoxel(spot.value.chunk, Cell(cast(ubyte)(cell % dimension), cast(ubyte)(cell / dimension % dimension), cast(ubyte)(cell / (dimension * dimension))), world.game.materialNamed(ground));
        }
    }
    world.wait(FUMES_SECONDS);
    return world.game.organism.harm.value;
}

void groundFumes(ref Script world) {
    float harmed = harmOnBlock(world, "ship:sulfur-crust");
    float vapor = airAround(world.game).vapor;
    world.claim(Topic.body, "Standing on sulfur crust harms the body through the fumes it gives off, even in air that carries no vapor.", harmed > 0 && vapor == 0, Measure.of("vapor in the air", vapor), Measure.of("harm after a minute standing on it", harmed));
}
