module app.scripts.systems;

import core.stdc.math : atanhf, exp, fabs, sinh, tanh, tanhf;
import app.script : Script, degrees, extractOf, materialNamed, named, stationNamed;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.machines : openBeside, put, turnLever;
import walk = app.scripts.walk;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.units : Length, Ratio, Time;
import base.vector3 : Vec3, dot, magnitude, rejectAlong;
import client.sights : nearestBlock;
import client.world : Placement;
import common.material : isEmpty, materialCount, nameHashOf, within;
import common.perception : Perception, levelOf;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.lineage : Heft, Lineage;
import contract.material : Material;
import geometry.cube : DIRECTIONS;
import geometry.lorentz : Point;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : Item, placedBlock;
import plugins.game.air : Air;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt, spotOf;
import plugins.game.beacons : sightingOfPosition;
import plugins.game.clones : Clone, Tape, slotHolding, startCloneOnSpool, toggleRecording;
import plugins.game.found : FoundTape, foundAt;
import plugins.game.game : Held;
import plugins.game.gliding : ZOOM_REACH;
import plugins.game.keys : Key;
import plugins.game.ranging : baselineOf, flatRange;
import plugins.game.tags : Origin, Placer, Tag, tagOf;
import plugins.game.usables : useStation;
import plugins.pharmacology.assay : Screening, screeningOf;
import plugins.pharmacology.breeding : mixtureOf;
import plugins.pharmacology.compounds : breathedIn, compoundIndexOf, keepCompound, pressLiving;
import plugins.pharmacology.doses : doseOf, dosesHeld, dropsFor, dropsHeld, readTest;
import plugins.pharmacology.drives : Drives, lingering;
import plugins.pharmacology.kinetics : Route, clearanceOf;
import plugins.pharmacology.molecule : Fragment, Molecule, Property, propertyBit, withFragment;
import plugins.pharmacology.organism : Dose, Organism;
import plugins.pharmacology.player : clearingAt;
import plugins.pharmacology.state : Compound, compounds, organism, pharmacy;
import plugins.pharmacology.synthesis : Reaction, Synthesis, synthesisBy, synthesized;
import plugins.pharmacology.taps : TAP_DROP_SECONDS, Tapped, drain, tappedAt;
import plugins.pharmacology.wild : Mixture, cellGenes, speciesGenes;

enum double SYSTEMS_PITCH = 60;
enum float SYSTEMS_SLACK = 1e-3f;
enum uint MIXTURE_TRIES = 64;
enum double COLUMN_SECONDS = 8;
immutable string[8] MIXED_SPECIES = ["base:fern", "base:flower", "base:thornbush", "base:moss", "base:cactus", "base:mushroom-cap", "base:petals", "base:oak-leaves"];

uint testIndex(ref const Script world, const(char)[] name) {
    uint index = 0;
    while (index < world.game.pharmacy.tests.slice().length && world.game.pharmacy.tests.slice()[index].name != name) {
        index += 1;
    }
    return index;
}

Screening screeningOfHeld(ref Script world, Molecule molecule) {
    Compound held = compounds(world.game).ptr[compoundIndexOf(world.game, molecule).value];
    return world.game.pharmacy.screeningOf(held.tested, held.turned);
}

struct Mixed {
    Stack stack;
    Mixture mixture;
}

Mixed mixedPlant(ref Script world) {
    Mixed found;
    uint slot = world.game.world.graph.slotOf(world.game.characterState.position.node).value;
    Lineage here = world.game.world.graph.stateAt(slot).lineage;
    foreach (name; MIXED_SPECIES) {
        Material species = world.game.materialNamed(name);
        foreach (place; 0 .. MIXTURE_TRIES) {
            Lineage genes = cellGenes(speciesGenes(here, world.game.loaded.materials.nameHashOf(species)), place);
            Mixture made = world.game.pharmacy.habits.mixtureOf(species, genes);
            if (found.mixture.count < 2 && made.count > 1) {
                found = Mixed(Stack.ofLiving(world.game.named(name), 1, genes, Heft.of(1.0f)), made);
            }
        }
    }
    return found;
}

void assay(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    uint chargeTest = testIndex(world, "pharmacology:charge-test");
    uint bulkTest = testIndex(world, "pharmacology:bulk-test");
    world.check(chargeTest < world.game.pharmacy.tests.slice().length && bulkTest < world.game.pharmacy.tests.slice().length, "the charge and bulk reagent tests are not in the content");
    if (!world.isFailed) {
        Item chargeReagent = world.game.named("pharmacology:charge-reagent");
        Item bulkReagent = world.game.named("pharmacology:bulk-reagent");
        Molecule harmless = Molecule.init.withFragment(0, Fragment.of(propertyBit(Property.charged)));
        world.game.inventory = Inventory.init;
        world.game.inventory.slots[0] = Stack(chargeReagent, 2);
        world.game.inventory.slots[1] = Stack(bulkReagent, 2);
        Stack dose = doseOf(world.game, harmless, 1);
        bool tried = world.game.combineStacks(dose, world.game.inventory.slots[0]);
        Screening first = screeningOfHeld(world, harmless);
        float harm = organism(world.game).dangerOf(harmless, Ratio(1)).value;
        world.claim(Topic.chemistry, "A reagent turns on any compound with a piece of its kind, so one test alone calls a compound that does no harm suspect.", tried && first == Screening.suspect && !(harm > 0), Measure.of("harm of the compound at one dose", harm));
        bool crossed = world.game.combineStacks(dose, world.game.inventory.slots[1]);
        Screening second = screeningOfHeld(world, harmless);
        uint left = world.game.inventory.countOf(chargeReagent) + world.game.inventory.countOf(bulkReagent);
        world.claim(Topic.chemistry, "A second reagent that stays clear on the same compound clears it, and each test spends one reagent.", crossed && second == Screening.cleared && left == 2 && dose.count == 1, Measure.of("reagents left of four", left));
        world.check(world.game.pharmacy.starter.vapor.exists, "no mod defines a vital site to test a harmful compound against");
        if (!world.isFailed) {
            Molecule harmful = world.game.pharmacy.starter.vapor.value;
            readTest(world.game, harmful, chargeTest);
            readTest(world.game, harmful, bulkTest);
            float settles = organism(world.game).dangerOf(harmful, Ratio(1)).value;
            world.claim(Topic.chemistry, "The compound shaped to the place where harm is done turns every reagent that bears on harm.", screeningOfHeld(world, harmful) == Screening.marked && settles > 0, Measure.of("harm of that compound at one dose", settles));
        }
    }
    world.look(degrees(0), degrees(SYSTEMS_PITCH));
    world.step();
    Maybe!Placement spot = world.game.world.placementTarget();
    world.check(spot.exists && put(world, spot.value, "pharmacology:column"), "the column could not be set down");
    Mixed plant = mixedPlant(world);
    world.check(plant.mixture.count > 1, "no plant tried makes more than one compound");
    if (!world.isFailed) {
        BlockSpot column = spotOf(world.game, spot.value);
        world.game.machine = column.chunk;
        world.game.machineCell = column.cell;
        useStation(world.game);
        world.game.inventory.slots[2] = plant.stack;
        bool queued = pressLiving(world.game, 2);
        world.wait(COLUMN_SECONDS);
        uint least = uint.max;
        float leastShare = float.infinity;
        foreach (index; 0 .. plant.mixture.count) {
            least = lowerOf(least, dropsHeld(world.game, plant.mixture.molecules[index]));
            leastShare = lowerOf(leastShare, plant.mixture.shares[index]);
        }
        uint whole = dropsFor(world.game.extractOf("pharmacology:run-column"));
        world.claim(Topic.chemistry, "A column gives every compound of a plant's mixture whole, the scarce ones as much as the main one, where a press gives each its share.", queued && least == whole && leastShare < 1, Measure.of("compounds in the plant", plant.mixture.count), Measure.of("fewest drops of one from the column", least), Measure.of("that compound's share at a press", leastShare * world.game.extractOf("pharmacology:press-extract")));
    }
}

enum uint TAP_RINGS = 6;
enum double TAP_WAIT_SECONDS = 90;
enum float TAP_LOOK = 0.5f;

Maybe!Placement trunkSide(ref Script world, Position near) {
    Maybe!BlockSpot trunk = spotAt(world.game, near);
    if (trunk.exists) {
        return openBeside(world, Placement(trunk.value.chunk, coordsOfBlock(world.game, trunk.value)));
    } else {
        return Maybe!Placement.init;
    }
}

void tap(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Maybe!Position wood = walk.ensureNearest(world, world.game.characterState.position, world.game.materialNamed("base:oak-wood"), TAP_RINGS);
    world.check(wood.exists, "no oak stands within %u hops of the start", TAP_RINGS);
    if (!world.isFailed) {
        world.game.generateWithin(wood.value, Length(TAP_LOOK));
        Maybe!Placement side = trunkSide(world, wood.value);
        world.check(side.exists && put(world, side.value, "pharmacology:tap"), "there is no room for a tap on the trunk");
        if (!world.isFailed) {
            BlockSpot at = spotOf(world.game, side.value);
            Item extract = world.game.named("pharmacology:extract");
            world.game.inventory = Inventory.init;
            drain(world.game, at.chunk, at.cell);
            uint early = world.game.inventory.countOf(extract);
            world.wait(TAP_WAIT_SECONDS);
            Maybe!Tapped tapped = tappedAt(world.game, at.chunk, at.cell);
            uint shown = 0;
            if (tapped.exists) {
                shown = tapped.value.drops;
            }
            drain(world.game, at.chunk, at.cell);
            uint drops = world.game.inventory.countOf(extract);
            uint expected = cast(uint)(Time(TAP_WAIT_SECONDS) / TAP_DROP_SECONDS).value;
            world.link(Topic.plants, Topic.chemistry, "A tap on the trunk of a tree that grew fills with drops of the tree's extract, one after another, and gives them when it is used.", early == 0 && shown == drops && drops + 1 >= expected && drops <= expected && tappedAt(world.game, at.chunk, at.cell).value.drops == 0, Measure.of("seconds waited", TAP_WAIT_SECONDS), Measure.of("drops", drops), Measure.of("expected", expected));
        }
    }
}

enum string SHEARED = "base:carpet";
enum double SHEAR_SECONDS = 90;

void shears(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(world.game.named(SHEARED), 1);
    world.game.inventory.slots[1] = Stack(world.game.named("game:shears"), 1);
    world.material(1);
    world.look(degrees(0), degrees(SHEAR_PITCH));
    world.step();
    world.check(world.placeBlock(), "the carpet was not set down");
    world.material(2);
    world.press(SHEAR_SECONDS, Key.mine);
    Maybe!Material left = world.targetMaterial();
    uint pieces = world.game.inventory.countOf(world.game.named(SHEARED));
    world.claim(Topic.crafting, "Shears cut pieces off carpet and leave the carpet in place, as a chisel does with rock.", pieces > 0 && left.exists && left.value == world.game.materialNamed(SHEARED), Measure.of("pieces", pieces), Measure.of("seconds held", SHEAR_SECONDS));
}

enum double SHEAR_PITCH = 35;

enum uint DRIP_DOSES = 27;
enum uint DRIP_SETTLING_SECONDS = 30;
enum uint DRIP_HELD_SECONDS = 150;
enum double DRIP_BREAK_SECONDS = 90;
enum float DRIP_LOW = 0.4f;
enum float DRIP_HIGH = 0.6f;
enum float DRIP_OVERSHOOT = 0.02f;

float leastReserve(ref Script world) {
    float least = 1;
    foreach (left; organism(world.game).reserve.slice()) {
        least = lowerOf(least, left.value);
    }
    return least;
}

void drip(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.check(world.game.pharmacy.starter.doses.length > 0, "no mod defines a test dose to load a drip with");
    world.look(degrees(0), degrees(SYSTEMS_PITCH));
    world.step();
    Maybe!Placement spot = world.game.world.placementTarget();
    world.check(spot.exists && put(world, spot.value, "pharmacology:drip"), "the drip could not be set down");
    if (!world.isFailed) {
        Maybe!Placement beside = openBeside(world, spot.value);
        world.check(beside.exists && put(world, beside.value, "game:lever"), "there is no room for a lever beside the drip");
        Molecule fed = world.game.pharmacy.starter.doses.ptr[0].molecule;
        world.game.inventory.slots[0] = doseOf(world.game, fed, DRIP_DOSES);
        world.material(1);
        world.step();
        uint loaded = 0;
        foreach (_; 0 .. DRIP_DOSES) {
            world.interact();
            loaded = DRIP_DOSES - world.game.inventory.countOfKind(doseOf(world.game, fed, 1));
        }
        world.wait(1);
        float idle = organism(world.game).body.bloodOf(fed).value;
        if (!world.isFailed) {
            turnLever(world, beside.value);
            world.wait(DRIP_SETTLING_SECONDS);
            float rested = leastReserve(world);
            float lowest = float.infinity;
            float highest = 0;
            foreach (_; 0 .. DRIP_HELD_SECONDS) {
                world.wait(1);
                float level = organism(world.game).body.bloodOf(fed).value;
                lowest = lowerOf(lowest, level);
                highest = higherOf(highest, level);
            }
            float worn = leastReserve(world);
            world.link(Topic.signals, Topic.body, "A loaded drip feeds the blood of a body beside it only while its signal holds, and then keeps the level of its compound between the two ends of its band.", loaded == DRIP_DOSES && !(idle > 0) && lowest > DRIP_LOW - DRIP_OVERSHOOT && highest < DRIP_HIGH + DRIP_OVERSHOOT, Measure.of("level before the signal", idle), Measure.of("lowest level held", lowest), Measure.of("highest level held", highest));
            world.claim(Topic.body, "With the level held steady by a drip, the receptor it holds goes on wearing: tolerance is not stopped by a steady dose.", worn < rested, Measure.of("least reserve after half a minute", rested), Measure.of("least reserve after three minutes", worn));
            turnLever(world, beside.value);
            world.wait(DRIP_BREAK_SECONDS);
            float after = organism(world.game).body.bloodOf(fed).value;
            world.link(Topic.signals, Topic.body, "With the signal off the drip stops, and the level falls out of the band for as long as the break lasts.", after < DRIP_LOW, Measure.of("level after a minute and a half off", after));
        }
    }
}

enum double CLEARING_SECONDS = 20;
enum float LIGHT_PLACE = 0.5f;

float bloodAfter(ref const Script world, Molecule molecule, float clearing, double seconds) {
    Organism body = Organism.make(world.game.pharmacy.starter.genome, world.game.pharmacy.starter.vital);
    body.clearing = Ratio(clearing);
    body.body.dose(molecule, Ratio(1), Route.injected);
    body.body.advance(Time(cast(float) seconds), body.clearing);
    float left = body.body.bloodOf(molecule).value;
    body.release();
    return left;
}

void placeDose(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.step();
    world.check(world.game.pharmacy.starter.doses.length > 0, "no mod defines a test dose to breathe");
    if (!world.isFailed) {
        Molecule breathed = world.game.pharmacy.starter.doses.ptr[0].molecule;
        Air dense;
        Air reactive;
        foreach (ref layer; world.game.tables.atmosphere.layers.slice()) {
            if (layer.air.pressure > dense.pressure) {
                dense = layer.air;
            }
            if (layer.air.catalysis > reactive.catalysis) {
                reactive = layer.air;
            }
        }
        Dose thick = world.game.pharmacy.syntheses.breathedIn(dense, breathed, Ratio(1));
        world.link(Topic.air, Topic.body, "A breath of a dose in dense air puts in the body as many times the dose as the air's pressure is of plain air's.", dense.pressure > 1 && fabs(thick.amount.value - dense.pressure) < SYSTEMS_SLACK && thick.route == Route.inhaled, Measure.of("pressure of the densest air there is", dense.pressure), Measure.of("doses a breath of one dose delivers there", thick.amount.value));
        MaybeIndex!uint oxidizing = world.game.pharmacy.syntheses.synthesisBy(Reaction.oxidize);
        world.check(oxidizing.exists, "no lab reaction oxidizes");
        if (!world.isFailed) {
            Maybe!Molecule oxidized = world.game.pharmacy.syntheses.synthesized(breathed, Synthesis(cast(ubyte) oxidizing.value));
            Dose altered = world.game.pharmacy.syntheses.breathedIn(reactive, breathed, Ratio(1));
            Dose plain = world.game.pharmacy.syntheses.breathedIn(Air.init, breathed, Ratio(1));
            world.link(Topic.air, Topic.chemistry, "Air that reacts oxidizes a compound as it is breathed in: what reaches the lungs is what a lab's oxidizer would make of it, and plain air leaves it as it was.", reactive.catalysis >= 1 && oxidized.exists && oxidized.value != breathed && altered.molecule == oxidized.value && plain.molecule == breathed, Measure.of("catalysis of the most reactive air there is", reactive.catalysis));
        }
        float rate = clearanceOf(breathed).value;
        float home = bloodAfter(world, breathed, 1, CLEARING_SECONDS);
        float light = bloodAfter(world, breathed, LIGHT_PLACE, CLEARING_SECONDS);
        float homePredicted = cast(float) exp(-rate * CLEARING_SECONDS);
        float lightPredicted = cast(float) exp(-rate * LIGHT_PLACE * CLEARING_SECONDS);
        world.link(Topic.gravity, Topic.body, "The blood clears a compound in proportion to the body's weight: at half the weight a dose has fallen as far in twice the time.", fabs(home - homePredicted) < SYSTEMS_SLACK && fabs(light - lightPredicted) < SYSTEMS_SLACK && light > home, Measure.of("share of a dose left at full weight", home), Measure.of("share left at half weight", light), Measure.of("predicted at half weight", lightPredicted));
        world.claim(Topic.body, "On home ground the body clears at its plain rate.", fabs(clearingAt(world.game).value - 1) < SYSTEMS_SLACK, Measure.of("clearing pace standing at home", clearingAt(world.game).value));
    }
}

enum uint HEAVY_DOSES = 24;
enum float HEAVY_DOSE = 2.75f;
enum Time BETWEEN_DOSES = Time(30);
enum Time TIME_OFF = Time(300);

float mostLasting(ref const Organism body) {
    float most = 0;
    foreach (kept; body.lasting.slice()) {
        most = higherOf(most, kept.value);
    }
    return most;
}

float offsetFelt(ref const Drives drives, ref const Organism body) {
    Perception rest;
    Perception shifted = drives.lingering(rest, body.receptors.slice(), body.lasting.slice());
    float most = 0;
    foreach (ref drive; drives.receptors.slice()) {
        most = higherOf(most, cast(float) fabs(shifted.levelOf(drive.sense).value - rest.levelOf(drive.sense).value));
    }
    return most;
}

void lasting(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.check(world.game.pharmacy.starter.doses.length > 0, "no mod defines a test dose to use heavily");
    if (!world.isFailed) {
        Molecule used = world.game.pharmacy.starter.doses.ptr[0].molecule;
        Organism resting = Organism.make(world.game.pharmacy.starter.genome, world.game.pharmacy.starter.vital);
        Organism using = Organism.make(world.game.pharmacy.starter.genome, world.game.pharmacy.starter.vital);
        Organism once = Organism.make(world.game.pharmacy.starter.genome, world.game.pharmacy.starter.vital);
        once.dose(Dose(used, Ratio(HEAVY_DOSE), Route.injected));
        once.advance(BETWEEN_DOSES);
        foreach (_; 0 .. HEAVY_DOSES) {
            resting.dose(Dose(used, Ratio(HEAVY_DOSE), Route.injected));
            resting.advance(BETWEEN_DOSES);
            using.dose(Dose(used, Ratio(HEAVY_DOSE), Route.injected));
            using.advance(BETWEEN_DOSES);
        }
        float built = mostLasting(resting);
        world.claim(Topic.body, "Heavy use leaves a lasting offset in a receptor, and a single dose leaves none.", built > 0 && !(mostLasting(once) > 0), Measure.of("lasting offset after twelve minutes of doses", built), Measure.of("after one dose", mostLasting(once)));
        resting.purge();
        resting.advance(TIME_OFF);
        foreach (_; 0 .. cast(uint)(TIME_OFF.value / BETWEEN_DOSES.value)) {
            using.dose(Dose(used, Ratio(HEAVY_DOSE), Route.injected));
            using.advance(BETWEEN_DOSES);
        }
        float rested = mostLasting(resting);
        float kept = mostLasting(using);
        world.claim(Topic.body, "The offset fades only with time off: five minutes with nothing in the body lower it, and five more minutes of use do not.", rested < built && !(kept < built), Measure.of("after five minutes off", rested), Measure.of("after five more minutes of use", kept));
        world.link(Topic.body, Topic.perception, "With the body empty again the offset is still felt: what the worn receptor moves stands off from rest.", resting.body.count == 0 && world.game.pharmacy.drives.offsetFelt(resting) > 0, Measure.of("largest offset of a sense with nothing in the body", world.game.pharmacy.drives.offsetFelt(resting)));
        resting.release();
        using.release();
        once.release();
    }
}

enum double BODY_SECONDS = 3;
enum double BODY_RECORD_SECONDS = 1;

void cloneBody(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.check(world.game.pharmacy.starter.doses.length > 0, "no mod defines a test dose to record with");
    if (!world.isFailed) {
        Molecule taken = world.game.pharmacy.starter.doses.ptr[0].molecule;
        organism(world.game).dose(Dose(taken, Ratio(HEAVY_DOSE), Route.injected));
        world.wait(BODY_SECONDS);
        world.check(!world.game.reveal.touchable.isEmpty, "the test dose showed the body no hidden blocks to stand on");
        world.game.inventory = Inventory.init;
        world.game.inventory.slots[0] = Stack(world.game.tables.roles.spoolItem, 1);
        toggleRecording(world.game);
        world.press(BODY_RECORD_SECONDS, Key.forward);
        toggleRecording(world.game);
        MaybeIndex!uint written = slotHolding(world.game.inventory, world.game.tables.roles.spoolItem);
        world.check(written.exists && world.game.inventory.slots[written.value].tape.exists, "recording with a blank spool wrote none");
        if (!world.isFailed) {
            uint index = world.game.inventory.slots[written.value].tape.value;
            const(Tape)* tape = &world.game.tapes.ptr[index];
            uint recorded = 0;
            float level = 0;
            foreach (ref held; tape.contents[0 .. tape.contentCount]) {
                if (Molecule(held.compound) == taken) {
                    recorded += 1;
                    level = held.level.value;
                }
            }
            world.link(Topic.body, Topic.clones, "A spool records what was in the body when the recording began, beside the weight.", recorded == 1 && level > 0 && tape.weight.exists, Measure.of("compounds on the spool", tape.contentCount), Measure.of("level of the dose taken", level));
            world.material(written.value + 1);
            world.look(degrees(0), degrees(SYSTEMS_PITCH));
            world.step();
            Maybe!Placement spot = world.game.world.placementTarget();
            world.check(spot.exists && world.placeBlock() && world.game.clones.length == 1, "setting the spool down started no clone");
            if (!world.isFailed) {
                bool plain = world.game.reveal.touchable.within(world.game.clones.ptr[0].tape.body.solid).isEmpty;
                keepCompound(world.game, taken, 0, 1);
                startCloneOnSpool(world.game, index, spot.value.chunk, spot.value.coords, Placer.init);
                bool started = world.game.clones.length == 2;
                bool dosed = started && !world.game.reveal.touchable.within(world.game.clones.ptr[1].tape.body.solid).isEmpty;
                uint left = dosesHeld(world.game, taken);
                world.link(Topic.body, Topic.clones, "A clone started from a spool stands on hidden blocks only if whoever sets it down hands it a dose of each compound the recording had taken: without one its body is plain, with one the dose goes to the clone.", plain && dosed && !(left > 0), Measure.of("doses left after the dosed clone started", left));
            }
        }
    }
}

enum uint FOUND_CELLS = 512;
enum double FOUND_WALK_SECONDS = 2;
enum double FOUND_JUMP_SECONDS = 4;

MaybeIndex!uint brokenFound(ref Script world, GraphCastHit under, uint wanted) {
    Material spool = placedBlock(world.game.tables.roles.spoolItem);
    uint cell = 0;
    const(FoundTape)[] found = world.game.tables.foundTapes.slice();
    while (cell < FOUND_CELLS && !(foundAt(found, BlockSpot(under.chunk, cell)).exists && foundAt(found, BlockSpot(under.chunk, cell)).value == wanted)) {
        cell += 1;
    }
    if (cell == FOUND_CELLS) {
        return MaybeIndex!uint.init;
    } else {
        BlockSpot at = BlockSpot(under.chunk, cell);
        world.game.world.setVoxel(at.chunk, coordsOfBlock(world.game, at), spool);
        world.game.world.setVoxel(at.chunk, coordsOfBlock(world.game, at), Material.none);
        world.game.collectBroken(world.game.inventory, at.chunk, at.cell, spool);
        return MaybeIndex!uint.of(cast(uint) world.game.tapes.length - 1);
    }
}

uint foundNamed(ref const Script world, const(char)[] title) {
    uint index = 0;
    while (index < world.game.tables.foundTapes.length && world.game.tables.foundTapes.ptr[index].title != title) {
        index += 1;
    }
    return index;
}

void foundSpools(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(SYSTEMS_PITCH));
    world.step();
    Maybe!GraphCastHit under = world.game.world.castCenterRay();
    Maybe!Placement spot = world.game.world.placementTarget();
    world.check(under.exists && spot.exists && world.game.tables.foundTapes.length == 3, "no ground lies ahead, or the content does not define three found tapes");
    if (!world.isFailed) {
        world.game.inventory = Inventory.init;
        uint free = 0;
        uint bound = 0;
        uint worn = 0;
        foreach (index, ref found; world.game.tables.foundTapes.slice()) {
            if (found.weight > 0) {
                bound = cast(uint) index;
            } else if (found.copies > 0) {
                worn = cast(uint) index;
            } else {
                free = cast(uint) index;
            }
        }
        MaybeIndex!uint freeTape = brokenFound(world, under.value, free);
        MaybeIndex!uint boundTape = brokenFound(world, under.value, bound);
        MaybeIndex!uint wornTape = brokenFound(world, under.value, worn);
        world.check(freeTape.exists && boundTape.exists && wornTape.exists, "the cells tried held no found spool of some kind");
        if (!world.isFailed) {
            uint carried = 0;
            foreach (ref stack; world.game.inventory.slots) {
                if (!stack.isEmpty && stack.tape.exists) {
                    carried += 1;
                }
            }
            world.claim(Topic.clones, "A spool that was part of a place as it was made is somebody's recording: broken, it comes away written, where one you set down blank comes back blank.", carried == 3, Measure.of("written spools carried from three found", carried));
            float here = world.game.world.graph.ensureGravityAt(world.game.characterState.position).strength;
            startCloneOnSpool(world.game, boundTape.value, spot.value.chunk, spot.value.coords, Placer.init);
            float wound = world.game.tapes.ptr[boundTape.value].weight.value.value;
            world.link(Topic.gravity, Topic.clones, "A found spool wound at another weight starts no clone where the weight is not within a tenth of it.", world.game.clones.length == 0 && fabs(wound - here) > 0.1, Measure.of("weight it was wound at", wound), Measure.of("weight where it was set down", here));
            startCloneOnSpool(world.game, freeTape.value, spot.value.chunk, spot.value.coords, Placer.init);
            world.check(world.game.clones.length == 1, "the found walk started no clone");
            if (!world.isFailed) {
                Clone* walker = world.game.clones.ptr[0];
                float before = world.game.sightingOfPosition(walker.state.position).distance.value;
                world.wait(FOUND_WALK_SECONDS);
                float after = world.game.sightingOfPosition(walker.state.position).distance.value;
                startCloneOnSpool(world.game, wornTape.value, spot.value.chunk, spot.value.coords, Placer.init);
                world.check(world.game.clones.length == 2, "the worn copy started no clone");
                if (!world.isFailed) {
                    Clone* jumper = world.game.clones.ptr[1];
                    world.wait(1);
                    Position stood = jumper.state.position;
                    float rose = 0;
                    foreach (_; 0 .. cast(uint)(FOUND_JUMP_SECONDS / world.timestep.value)) {
                        world.step();
                        rose = higherOf(rose, jumper.state.velocity.dot(jumper.state.up));
                    }
                    float strayed = float.infinity;
                    if (jumper.state.position.node == stood.node) {
                        Vec3!float moved = (stood.local.inverse() * jumper.state.position.local * Point!float.origin()).v.spatial();
                        strayed = moved.rejectAlong(jumper.state.up).magnitude;
                    }
                    world.claim(Topic.clones, "A found walk plays where it is set down, and a found copy of a copy of a copy only jumps on the spot.", fabs(after - before) > world.game.blockLength().value && rose > 0 && strayed < world.game.blockLength().value, Measure.of("how far the walk carried its clone", cast(float) fabs(after - before)), Measure.of("how far the worn copy's clone strayed", strayed), Measure.of("fastest it rose", rose));
                }
            }
        }
    }
}

enum Length TAG_REACH = Length(1.5f);

void tagArchaeology(ref Script world) {
    world.structure("city");
    world.step();
    Position body = world.game.characterState.position;
    world.game.generateWithin(body, TAG_REACH);
    Maybe!BlockSpot first;
    Material built;
    foreach (id; 1 .. world.game.loaded.materials.materialCount()) {
        Material material = Material(cast(ubyte) id);
        if (!first.exists && world.game.tables.layings.ptr[id].who.length > 0) {
            Maybe!Position found = nearestBlock(world.game.world.graph, body, material, TAG_REACH);
            if (found.exists) {
                first = spotAt(world.game, found.value);
                built = material;
            }
        }
    }
    world.check(first.exists, "nothing built stands within reach of the city's start");
    if (!world.isFailed) {
        Tag tag = tagOf(world.game, first.value);
        float oldest = world.game.tables.layings.ptr[built.id].years;
        float span = world.game.tables.layings.ptr[built.id].over;
        float other = tag.years;
        Placement at = Placement(first.value.chunk, coordsOfBlock(world.game, first.value));
        uint dated = 1;
        foreach (direction; DIRECTIONS) {
            Maybe!Held beside = world.game.heldBeside(at, direction);
            if (beside.exists && beside.value.material == built) {
                Tag next = tagOf(world.game, spotOf(world.game, beside.value.at));
                dated += 1;
                if (next.years != tag.years) {
                    other = next.years;
                }
            }
        }
        world.claim(Topic.learning, "A block of a built place as it was made carries a tag: who set it down and how many years ago, within the years its builders worked.", tag.origin == Origin.laid && tag.who.length > 0 && tag.years <= oldest && tag.years >= oldest - span, Measure.of("years ago", tag.years), Measure.of("oldest its material was laid", oldest));
        world.claim(Topic.learning, "The reader dates a built place block by block: two blocks of one wall were set down in different years.", dated > 1 && other != tag.years, Measure.of("blocks dated", dated), Measure.of("years between two of them", cast(float) fabs(other - tag.years)));
        Material ground = world.game.materialNamed("worlds:made-ground");
        world.claim(Topic.learning, "Some ground was set down by someone: the fill the bunkers and ruins stand on is tagged, and older than what the builders built.", world.game.tables.layings.ptr[ground.id].who.length > 0 && world.game.tables.layings.ptr[ground.id].years - world.game.tables.layings.ptr[ground.id].over > oldest, Measure.of("years ago the fill was laid", world.game.tables.layings.ptr[ground.id].years));
    }
}

immutable double[3] RANGE_PITCHES = [70, 35, 12];
enum float FAR_AWAY = 12;
enum float FARTHER_AWAY = 24;

void sky(ref Script world) {
    world.defaultWorld();
    world.step();
    Item rangefinder = world.game.named("game:rangefinder");
    Maybe!Length baseline = world.game.tables.rangefinders.slice().baselineOf(rangefinder);
    world.check(baseline.exists, "the rangefinder has no baseline");
    if (!world.isFailed) {
        float between = baseline.value.value;
        float worst = 0;
        float farthest = 0;
        float farthestRead = 0;
        double pitched = 0;
        foreach (pitch; RANGE_PITCHES) {
            world.look(degrees(0), degrees(pitch - pitched));
            pitched = pitch;
            world.step();
            Maybe!GraphCastHit hit = world.game.world.castViewRay(tanhf(ZOOM_REACH.value));
            if (hit.exists) {
                float away = atanhf(hit.value.tanhDistance);
                float read = flatRange(baseline.value, Length(away)).value;
                float predicted = cast(float)(between * tanh(cast(double) away) / sinh(cast(double) between));
                worst = higherOf(worst, cast(float) fabs(read - predicted));
                if (away > farthest) {
                    farthest = away;
                    farthestRead = read;
                }
            }
        }
        world.claim(Topic.space, "A rangefinder that sights from two eyes and reckons as on flat ground reads the eyes' distance apart times tanh of the true distance over sinh of how far apart they are.", farthest > 0 && worst < SYSTEMS_SLACK, Measure.of("farthest thing ranged", farthest), Measure.of("what it read there", farthestRead), Measure.of("largest miss against the prediction", worst));
        float far = flatRange(baseline.value, Length(FAR_AWAY)).value;
        float farther = flatRange(baseline.value, Length(FARTHER_AWAY)).value;
        float limit = cast(float)(between / sinh(cast(double) between));
        world.claim(Topic.space, "Its reading has an end: things twelve and twenty-four units off read the same, just under one, however far they are.", fabs(far - farther) < SYSTEMS_SLACK && far <= limit && far > 1 - SYSTEMS_SLACK * 10, Measure.of("read at 12", far), Measure.of("read at 24", farther), Measure.of("the end of its scale", limit));
        world.game.inventory = Inventory.init;
        world.game.inventory.slots[0] = Stack(rangefinder, 1);
        world.material(1);
        size_t told = world.game.chat.length;
        world.claim(Topic.navigation, "Used in the hand, the rangefinder tells its reading and sets nothing down.", world.interact() && world.game.chat.length == told + 1 && world.game.inventory.countOf(rangefinder) == 1, Measure.of("notes it wrote", cast(uint)(world.game.chat.length - told)));
    }
}
