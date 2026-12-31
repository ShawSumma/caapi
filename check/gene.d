module check.gene;

import core.stdc.math : fabs, roundf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf;
import base.units : Length;
import check.claims : Measure, Topic, claim, link;
import check.doses : StarterDose, starterDose;
import check.recipes : MINING_SLACK_SECONDS;
import check.script : Script, degrees;
import walk = check.walk : AHEAD_DEGREES, isOf;
import client.world : Placement;
import common.character.features : visitCells;
import common.material : Material;
import common.node : cellIndex;
import common.worldgen.lineage : Heft, LINEAGE_SEEDS, Lineage;
import geometry.cube : DIRECTIONS, Direction;
import plugins.air.air : airAt;
import plugins.controls.bindings : Rules;
import plugins.crafting.crafts : cancelCraft;
import plugins.crafting.inventory : Cycle, HOTBAR_SLOTS, Inventory, MOST_STRAINS, SLOT_COUNT, Stack, isSameKind;
import plugins.crafting.items : Item, itemOf;
import plugins.crafting.slots : turnBundleAt;
import plugins.journal.notes : Note, NoteKind;
import plugins.pharmacology.breeding : crossed, expressionIn, mixtureOf, productOf;
import plugins.pharmacology.catalog : CALL_DIGITS, callNumber;
import plugins.pharmacology.compounds : DOSE_SIZE, chooseCompound, keepCompound, pressLiving, synthesize;
import plugins.pharmacology.cycles : lifeTimeOf;
import plugins.pharmacology.doses : doseOf, dosesHeld, dropsFor, dropsHeld;
import plugins.pharmacology.drives : Drives, exhaledReach;
import plugins.pharmacology.genome : GeneKind, Receptor, halfOf;
import plugins.pharmacology.harvest : MOST_EXTRA_YIELD;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.living : GROWN_SECONDS, blockPosition, growthPaceAt;
import plugins.pharmacology.molecule : Fragment, GRID_CELLS, Molecule, ROTATION_COUNT, conjugated, rotated, withFragment;
import plugins.pharmacology.organism : Dose, KEY_CHOICES, Organism, keyChoice, keyFor;
import plugins.pharmacology.panels : acting, buildBench;
import plugins.pharmacology.pocket : Binding, HalfPocket, Pocket, PocketKind, bindingOf;
import plugins.pharmacology.sowing : Planted, PlantedGatherer;
import plugins.pharmacology.state : Ripeness, Sight, Told, chosen, compounds, exhaledFrom, organism, pharma, pharmacy;
import plugins.pharmacology.synthesis : DoseRoute, Reaction, Synthesis, SynthesisRule, synthesisBy, synthesized;
import plugins.pharmacology.wild : Mixture;
import plugins.screens.screens : isAddedShown;
import plugins.screens.ui : Click, Screen, UiAction, UiKind;
import plugins.session.game : Held;
import plugins.session.records : PLANTED_RECORD;

enum Heft GROUND_BRED = Heft(10);
enum uint LEAVES_SLOT = 2;
enum uint PRESS_SLOT = HOTBAR_SLOTS - 1;

Synthesis synthesisDoing(ref const Script world, Reaction reaction) {
    return Synthesis(cast(ubyte) world.content.pharmacy.syntheses.synthesisBy(reaction).value);
}

ref const(SynthesisRule) ruleDoing(ref const Script world, Reaction reaction) {
    return world.content.pharmacy.syntheses.rules.ptr[synthesisDoing(world, reaction).id];
}

DoseRoute routeBy(ref const Script world, Route route) {
    const(DoseRoute)[] routes = world.content.pharmacy.syntheses.routes.slice();
    size_t index = 0;
    while (index < routes.length && routes[index].route != route) {
        index += 1;
    }
    assert(index < routes.length);
    return routes[index];
}

bool isLastTold(ref Script world, Told told) {
    const(Note)* last = &world.game.notes.ptr[world.game.notes.length - 1];
    return last.kind == NoteKind.written && last.code == told;
}

MaybeIndex!uint slotHolding(ref Script world, Stack kind) {
    uint slot = 0;
    while (slot < SLOT_COUNT && !(!world.game.inventory.slots[slot].isEmpty && world.game.inventory.slots[slot].isSameKind(kind))) {
        slot += 1;
    }
    return MaybeIndex!uint.within(slot, SLOT_COUNT);
}

uint stacksOf(ref Script world, Item item) {
    uint held = 0;
    foreach (ref stack; world.game.inventory.slots) {
        if (!stack.isEmpty && stack.item == item) {
            held += 1;
        }
    }
    return held;
}

immutable ubyte[4] SHELF_FRAGMENTS = [1, 3, 5, 6];
immutable uint[4] SHELF_CELLS = [0, 5, 13, 21];

void catalogShelf(ref Script world) {
    Molecule shape = conjugated(Molecule.init);
    foreach (index, cell; SHELF_CELLS) {
        shape = shape.withFragment(cell, Fragment.of(SHELF_FRAGMENTS[index]));
    }
    char[CALL_DIGITS] call = callNumber(shape);
    uint same = 0;
    foreach (rotation; 0 .. ROTATION_COUNT) {
        if (callNumber(rotated(shape, rotation)) == call) {
            same += 1;
        }
    }
    world.claim(Topic.chemistry, "The shelf a book finder names for a compound does not depend on how it is turned: all 24 turnings of a shape read the same call number.", same == ROTATION_COUNT, Measure.of("turnings with the same call number", same), Measure.of("turnings", ROTATION_COUNT));
}

void geneRipening(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.game.inventory.slots[0] = Stack(itemOf(world.base.flower), 1);
    world.material(1);
    world.check(world.placeBlock() && world.game.inventory.slots[0].isEmpty, "could not plant the flower");
    world.check(world.breakBlock() && world.game.compounds.length == 0 && isLastTold(world, Told.unripeHarvest), "breaking an unripe flower gave %zu compounds or no note that it was unripe", world.game.compounds.length);
    Stack back = world.game.inventory.slots[0];
    world.claim(Topic.plants, "Breaking a plant before it is ripe gives back the one plant with its genes, and nothing more.", back.count == 1 && back.item == itemOf(world.base.flower) && back.genes.exists, Measure.of("given back", back.count));
    world.check(world.placeBlock() && isLastTold(world, Told.planted), "the flower that came back did not replant with its own genes");
    world.wait(GROWN_SECONDS.value + 1);
    uint slot = world.game.world.graph.slotOf(world.game.characterState.position.node).value;
    float fit = world.game.pharmacy.habits.expressionIn(world.game.world.graph.palette, world.base.flower, world.game.world.graph.stateAt(slot).climate.climate(world.game.world.graph.palette));
    uint predicted = 1 + cast(uint) roundf(MOST_EXTRA_YIELD * fit);
    world.check(world.breakBlock(), "could not break the ripe flower");
    uint gathered = world.game.inventory.countOfKind(back);
    world.link(Topic.climate, Topic.plants, "A ripe plant yields one of itself and up to two more, in proportion to how well the climate suits it.", gathered == predicted && world.game.compounds.length == 0, Measure.of("how well the climate suits it (0 to 1)", fit), Measure.of("yielded", gathered), Measure.of("predicted", predicted));
}

void geneHarvest(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    world.material(LEAVES_SLOT + 1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && isOf(world.targetMaterial(), world.base.oakLeaves), "could not place the leaves");
    world.step();
    world.check(world.game.pharma.sight == Sight.living, "aiming at leaves does not read them as living");
    Molecule product = world.game.pharma.living.product;
    uint leaves = world.game.inventory.countOf(itemOf(world.base.oakLeaves));
    world.check(world.breakBlock() && world.game.compounds.length == 0 && world.game.inventory.countOf(itemOf(world.base.oakLeaves)) == leaves + 1, "breaking the leaves gave %zu compounds and %u leaves back", world.game.compounds.length, world.game.inventory.countOf(itemOf(world.base.oakLeaves)) - leaves);
    Maybe!uint held = Maybe!uint.init;
    foreach (slot; 0 .. SLOT_COUNT) {
        if (world.game.inventory.slots[slot].genes.exists) {
            held = Maybe!uint.of(slot);
        }
    }
    world.check(held.exists && world.game.pharmacy.habits.productOf(world.base.oakLeaves, world.game.inventory.slots[held.value].genes.value) == product, "the broken leaves did not keep the genes that make the compound they read as");
    if (!world.isFailed) {
        Stack kind = world.game.inventory.slots[held.value].front();
        world.game.inventory.slots[PRESS_SLOT] = Stack(itemOf(world.content.laid.labs.press), 1);
        world.material(PRESS_SLOT + 1);
        world.check(world.placeBlock() && world.interact() && world.game.screen == Screen.station, "could not place and open the press");
        world.check(world.game.pressLiving(held.value), "could not queue pressing the leaves");
        world.step();
        world.check(world.game.inventory.countOfKind(kind) == 0, "pressing did not take the leaves");
        world.game.cancelCraft(0);
        world.check(world.game.inventory.countOfKind(kind) == 1, "cancelling the pressing did not give the same leaves back");
        MaybeIndex!uint again =slotHolding(world, kind);
        world.check(again.exists && world.game.pressLiving(again.value), "could not queue pressing the leaves again");
        world.wait(ruleDoing(world, Reaction.extract).time.value + MINING_SLACK_SECONDS);
        Mixture made = world.game.pharmacy.habits.mixtureOf(world.base.oakLeaves, kind.genes.value);
        uint matched = 0;
        uint total = 0;
        foreach (index; 0 .. made.count) {
            uint drops = dropsHeld(world.game, made.molecules[index]);
            if (drops == dropsFor(ruleDoing(world, Reaction.extract).extract * made.shares[index])) {
                matched += 1;
            }
            total += drops;
        }
        world.link(Topic.plants, Topic.chemistry, "Pressing a living block yields drops of what its genes make: the compound at the end of its pathway, and the related compounds its leaky enzymes leave behind, each by its share. The drops are items in the inventory.", made.molecules[0] == product && world.game.compounds.length == made.count && matched == made.count && total == world.game.inventory.countOf(world.content.pharmacy.machines.extractItem), Measure.of("compounds known", world.game.compounds.length), Measure.of("compounds in its mixture", made.count), Measure.of("drops in all", total));
        world.check(world.game.inventory.countOfKind(kind) == 0, "the pressed leaves are still held");
    }
}

void geneKept(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Lineage genes = Lineage([41, 42, 43, 44]);
    Stack kind = Stack.ofLiving(itemOf(world.base.oakLeaves), 1, genes, GROUND_BRED);
    world.game.inventory.slots[0] = kind;
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && world.game.inventory.countOfKind(kind) == 0, "could not place the leaves");
    world.step();
    world.check(world.game.pharma.sight == Sight.living && world.game.pharma.living.product == world.game.pharmacy.habits.productOf(world.base.oakLeaves, genes), "placed leaves read as another compound than their genes make");
    world.claim(Topic.plants, "A living block that is placed and broken again comes back with the genes it had.", world.breakBlock() && world.game.inventory.countOfKind(kind) == 1);
}

void geneSynthesis(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    Molecule starter = starterDose(world.content.pharmacy.starter.genome, StarterDose.opensMist).molecule;
    uint drops = dropsFor(ruleDoing(world, Reaction.press).extract);
    world.game.inventory = Inventory.init;
    world.game.keepCompound(starter, 2 * drops, 0);
    world.game.apply(acting(&chooseCompound, 0), Click.primary);
    Synthesis press = synthesisDoing(world, Reaction.press);
    world.check(world.game.synthesize(press) && world.game.synthesize(press), "could not queue two pressings");
    world.wait(2 * world.game.pharmacy.syntheses.rules.ptr[press.id].time.value + MINING_SLACK_SECONDS);
    world.claim(Topic.chemistry, "A press turns drops of extract into doses.", dosesHeld(world.game, starter) == 2 && dropsHeld(world.game, starter) == 0, Measure.of("drops before", 2 * drops), Measure.of("doses after", dosesHeld(world.game, starter)), Measure.of("drops after", dropsHeld(world.game, starter)));
    uint changing = 0;
    while (changing < world.game.pharmacy.syntheses.rules.length && (world.game.pharmacy.syntheses.rules.ptr[changing].reaction == Reaction.press || world.game.pharmacy.syntheses.synthesized(starter, Synthesis(cast(ubyte) changing)).value == starter)) {
        changing += 1;
    }
    world.check(changing < world.game.pharmacy.syntheses.rules.length, "no lab operation changes the starter compound");
    if (!world.isFailed) {
        Synthesis chosen = Synthesis(cast(ubyte) changing);
        Item reagent = world.game.pharmacy.syntheses.rules.ptr[chosen.id].reagent;
        world.claim(Topic.chemistry, "A lab reaction whose reagent is missing is not queued, and takes nothing.", !world.game.synthesize(chosen) && world.game.crafts.length == 0 && dosesHeld(world.game, starter) == 2, Measure.of("crafts queued", world.game.crafts.length), Measure.of("doses still held", dosesHeld(world.game, starter)));
        world.game.store(Stack(reagent, 1));
        world.claim(Topic.chemistry, "Queuing a lab reaction takes its reagent and its dose at once.", world.game.synthesize(chosen) && world.game.inventory.countOf(reagent) == 0 && dosesHeld(world.game, starter) == 1, Measure.of("reagent left", world.game.inventory.countOf(reagent)), Measure.of("doses left", dosesHeld(world.game, starter)));
        world.wait(world.game.pharmacy.syntheses.rules.ptr[chosen.id].time.value + MINING_SLACK_SECONDS);
        Molecule changed = world.game.pharmacy.syntheses.synthesized(starter, chosen).value;
        world.check(world.game.compounds.length == 2 && dosesHeld(world.game, changed) == 1, "the lab made %zu compounds", world.game.compounds.length);
        filledDevices(world, starter, changed);
    }
}

void filledDevices(ref Script world, Molecule first, Molecule second) {
    DoseRoute injecting = routeBy(world, Route.injected);
    DoseRoute inhaling = routeBy(world, Route.inhaled);
    Item syringe = injecting.device;
    Item inhaler = inhaling.device;
    Item filled = injecting.filled;
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = doseOf(world.game, first, 1);
    world.material(1);
    world.look(degrees(0), degrees(-AHEAD_DEGREES));
    world.step();
    world.link(Topic.chemistry, Topic.body, "Using a dose in the hand swallows it: it is spent, and its compound is in the body.", world.interact() && world.game.inventory.slots[0].isEmpty && world.game.organism.body.count == 1 && world.game.organism.body.species.ptr[0].gut.value > 0, Measure.of("compounds in the body", world.game.organism.body.count));
    world.game.inventory.slots[0] = Stack(syringe, 2);
    world.game.inventory.slots[1] = Stack(inhaler, 1);
    world.game.carried = doseOf(world.game, second, 3);
    world.game.openScreen(Screen.inventory);
    world.game.carried = doseOf(world.game, second, 3);
    UiAction onSyringe = {kind: UiKind.slot, index: 0};
    UiAction onInhaler = {kind: UiKind.slot, index: 1};
    world.game.apply(onSyringe, Click.primary);
    world.game.apply(onInhaler, Click.primary);
    Stack one = Stack.ofCompound(filled, 1, second.packed);
    uint made = world.game.inventory.countOfKind(one);
    uint left = world.game.carried.count;
    world.claim(Topic.chemistry, "A dose clicked onto a syringe or an inhaler fills one of it, and the filled one names the compound in it.", made == 1 && left == 1 && world.game.inventory.countOf(syringe) == 1 && world.game.inventory.countOf(inhaler) == 0, Measure.of("filled syringes", made), Measure.of("doses left of three", left));
    world.game.carried = Stack.init;
    world.game.closeScreen();
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = one;
    world.game.inventory.slots[1] = Stack.ofCompound(inhaling.filled, 1, second.packed);
    world.interact();
    float blood = world.game.organism.body.bloodOf(second).value;
    world.material(2);
    world.interact();
    world.link(Topic.chemistry, Topic.body, "A filled syringe is used up and puts its dose straight into the blood, and an inhaler comes back empty.", blood > 0 && world.game.inventory.slots[0].item != filled && world.game.inventory.countOf(syringe) == 0 && world.game.inventory.countOf(inhaler) == 1, Measure.of("in the blood after the injection", blood), Measure.of("inhalers", world.game.inventory.countOf(inhaler)));
}

void geneCompounds(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    foreach (cell; 0 .. GRID_CELLS) {
        world.game.keepCompound(Molecule.init.withFragment(cell, Fragment.of(0)), 1, 0);
    }
    uint held = 0;
    foreach (cell; 0 .. GRID_CELLS) {
        if (dropsHeld(world.game, Molecule.init.withFragment(cell, Fragment.of(0))) == 1) {
            held += 1;
        }
    }
    world.claim(Topic.chemistry, "Every compound the player comes to hold is kept, however many there are.", held == GRID_CELLS, Measure.of("distinct compounds kept", GRID_CELLS), Measure.of("still held with their extract", held));
    Organism* body = &organism(world.game);
    foreach (cell; 0 .. GRID_CELLS) {
        body.dose(Dose(Molecule.init.withFragment(cell, Fragment.of(0)), DOSE_SIZE, Route.injected));
    }
    world.wait(1);
    uint inBlood = 0;
    foreach (cell; 0 .. GRID_CELLS) {
        if (body.body.bloodOf(Molecule.init.withFragment(cell, Fragment.of(0))).value > 0) {
            inBlood += 1;
        }
    }
    world.claim(Topic.body, "A body holds any number of compounds at once.", inBlood == GRID_CELLS, Measure.of("distinct compounds taken", GRID_CELLS), Measure.of("of them in the blood a second later", inBlood), Measure.of("compounds in the body with what it made of them", body.body.count));
}

enum uint BENCH_SLOT = 7;

void geneBreedSplice(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Lineage first = Lineage([11, 12, 13, 14]);
    Lineage second = Lineage([21, 22, 23, 24]);
    Stack mother = Stack.ofLiving(itemOf(world.base.flower), 2, first, GROUND_BRED);
    Stack father = Stack.ofLiving(itemOf(world.base.flower), 1, second, GROUND_BRED);
    Stack both = mother;
    Stack poured = father;
    poured.pourInto(both);
    world.game.inventory.slots[HOTBAR_SLOTS] = both;
    world.material(BENCH_SLOT);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && isOf(world.targetMaterial(), world.content.laid.labs.bench), "could not place the bench");
    world.interact();
    world.check(isAddedShown(world.game, &buildBench), "right clicking the bench did not open it");
    world.check(world.game.chosen[0] == MaybeIndex!uint.of(HOTBAR_SLOTS * MOST_STRAINS) && world.game.chosen[1] == MaybeIndex!uint.of(HOTBAR_SLOTS * MOST_STRAINS + 1), "opening the bench did not mark the two strains of the bundle");
    uint flowers = world.game.inventory.countOf(itemOf(world.base.flower));
    world.check(world.cross(), "could not cross the flowers");
    world.check(world.game.inventory.countOfKind(mother) == 1 && world.game.inventory.countOfKind(father) == 1 && world.game.inventory.countOf(itemOf(world.base.flower)) == flowers, "crossing did not turn one of the first flower into the cross: %u first, %u second, %u flowers from %u", world.game.inventory.countOfKind(mother), world.game.inventory.countOfKind(father), world.game.inventory.countOf(itemOf(world.base.flower)), flowers);
    Maybe!Lineage bred = Maybe!Lineage.init;
    foreach (ref stack; world.game.inventory.slots) {
        foreach (ref run; stack.strains[0 .. stack.strainCount]) {
            if (stack.item == mother.item && run.genes.seeds != first.seeds && run.genes.seeds != second.seeds) {
                bred = Maybe!Lineage.of(run.genes);
            }
        }
    }
    world.check(bred.exists, "the cross is not in the inventory");
    if (!world.isFailed) {
        Lineage child = bred.value;
        uint inherited = 0;
        foreach (index; 0 .. LINEAGE_SEEDS) {
            if (child.seeds[index] == first.seeds[index] || child.seeds[index] == second.seeds[index]) {
                inherited += 1;
            }
        }
        world.claim(Topic.breeding, "A cross takes each of its genes from one of its two parents, apart from the occasional mutation.", inherited >= LINEAGE_SEEDS - 1, Measure.of("genes taken from a parent", inherited), Measure.of("genes in all", LINEAGE_SEEDS));
        uint genes = world.game.organism.genome.count;
        world.link(Topic.breeding, Topic.body, "Splicing uses up the plant and adds one gene to the player's genome.", world.splice() && world.game.organism.genome.count == genes + 1 && world.game.inventory.countOfKind(mother) == 0, Measure.of("genes before", genes), Measure.of("genes after", world.game.organism.genome.count));
    }
}

void geneGrow(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Lineage genes = Lineage([31, 32, 33, 34]);
    world.game.inventory.slots[0] = Stack.ofLiving(itemOf(world.base.flower), 1, genes, GROUND_BRED);
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && world.game.inventory.slots[0].isEmpty, "planting did not use the flower");
    world.step();
    world.check(world.game.pharma.sight == Sight.living && world.game.pharma.living.growth == Ripeness.growing && world.game.pharma.living.product == world.game.pharmacy.habits.productOf(world.base.flower, genes), "aiming at the planted flower does not read it as a growing plant with its genes");
    world.wait(GROWN_SECONDS.value + 1);
    world.claim(Topic.plants, "A planted plant reads as growing at first, and as ripe once its growing time has passed.", world.game.pharma.living.growth == Ripeness.ripe, Measure.of("growing time (seconds)", GROWN_SECONDS.value));
}

enum double QUICKENING_REDOSE = 15;
enum uint QUICKENING_PASSES = 6;
enum float QUICKENING_AFFINITY_WEIGHT = 0.1f;

Molecule quickeningMolecule(ref const Organism body, size_t receptor) {
    Array!HalfPocket halves;
    foreach (ref gene; body.genome.slice()) {
        if (gene.kind == GeneKind.receptorHalf) {
            halves.append(halfOf(gene));
        }
    }
    const(Receptor)* turned = &body.receptors.ptr[receptor];
    HalfPocket[2] targets = [halves.ptr[turned.firstHalf], halves.ptr[turned.secondHalf]];
    halves.release();
    Molecule key = body.genome.keyFor(turned.pocket, PocketKind.brake, targets[]);
    float best = turningOf(turned.pocket, key);
    foreach (pass; 0 .. QUICKENING_PASSES) {
        foreach (cell; 0 .. GRID_CELLS) {
            foreach (choice; 0 .. KEY_CHOICES) {
                Molecule tried = key.withFragment(cell, keyChoice(choice));
                float turning = turningOf(turned.pocket, tried);
                if (turning > best) {
                    best = turning;
                    key = tried;
                }
            }
        }
    }
    return key;
}

float turningOf(ref const Pocket pocket, Molecule molecule) {
    Binding binding = bindingOf(pocket, molecule);
    float efficacy = 0;
    foreach (transducer; binding.efficacy) {
        efficacy += transducer.value;
    }
    return efficacy - QUICKENING_AFFINITY_WEIGHT * binding.affinity.value;
}

void geneQuickened(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Organism* body = &organism(world.game);
    size_t receptor = 0;
    const(Drives)* drives = &world.game.pharmacy.drives;
    while (receptor < body.receptors.length && !drives.catalysts.ptr[0].isOn(body.receptors.ptr[receptor])) {
        receptor += 1;
    }
    world.check(drives.catalysts.length > 0 && receptor < body.receptors.length, "no receptor of the body drives what it breathes out");
    if (!world.isFailed) {
        Molecule quickening = quickeningMolecule(*body, receptor);
        Lineage genes = Lineage([31, 32, 33, 34]);
        world.game.inventory.slots[0] = Stack.ofLiving(itemOf(world.base.flower), 1, genes, GROUND_BRED);
        world.material(1);
        world.look(degrees(0), degrees(AHEAD_DEGREES));
        world.check(world.placeBlock(), "planting did not use the flower");
        world.step();
        Array!Planted found;
        PlantedGatherer gatherer = PlantedGatherer(&found, world.game.blockLength().value);
        visitCells(world.game.world.graph, world.game.characterState.position, Length((*drives).exhaledReach() * gatherer.block), gatherer);
        world.check(found.length == 1, "%zu planted plants lie within the reach of the body's breath, not the one flower", found.length);
        if (!world.isFailed) {
            Planted planted = found.ptr[0];
            float pressure = airAt(world.game, blockPosition(world.game, planted.chunk, planted.cell)).pressure;
            float pace = growthPaceAt(world.game, planted.chunk, planted.cell);
            Quickened felt;
            double waited = 0;
            double sinceDose = QUICKENING_REDOSE;
            float breathed = 0;
            float response = 0;
            while (!world.isFailed && world.game.pharma.living.growth == Ripeness.growing && waited < GROWN_SECONDS.value) {
                if (sinceDose >= QUICKENING_REDOSE) {
                    organism(world.game).dose(Dose(quickening, DOSE_SIZE, Route.injected));
                    sinceDose = 0;
                }
                double left = world.game.pharma.living.left.value;
                float before = exhaledFrom(world.game, planted.blocksAway);
                world.wait(1);
                waited += 1;
                sinceDose += 1;
                float after = exhaledFrom(world.game, planted.blocksAway);
                if (before > 0 && world.game.pharma.living.growth == Ripeness.growing) {
                    double grown = left - world.game.pharma.living.left.value;
                    felt.seconds += 1;
                    felt.grown += grown;
                    felt.predicted += 1 + pressure * (before + after) / 2 / pace;
                    felt.fastest = higherOf(felt.fastest, grown);
                }
                breathed = higherOf(breathed, exhaledFrom(world.game, 0));
                response = higherOf(response, organism(world.game).activity.ptr[receptor].value);
            }
            double ratio = felt.grown / felt.predicted;
            world.link(Topic.body, Topic.plants, "A body whose a-d receptor is turned breathes out catalysis, and a plant planted beside it grows several times as fast while the drug is felt, as fast as the catalysis breathed out at it predicts, and back at the plain air's pace once it wears off: it ripens sooner than the plain air would let it.", world.game.pharma.living.growth == Ripeness.ripe && waited < GROWN_SECONDS.value && felt.seconds > 0 && fabs(ratio - 1) < QUICKENED_AGREES && felt.fastest > SEVERAL_TIMES, Measure.of("blocks from the body", planted.blocksAway), Measure.of("seconds the drug was felt", felt.seconds), Measure.of("growth per second while felt, against the plain air's", felt.grown / felt.seconds), Measure.of("predicted from the catalysis breathed out", felt.predicted / felt.seconds), Measure.of("fastest second", felt.fastest), Measure.of("seconds to ripen beside the dosed body", waited), Measure.of("seconds in the plain air alone", GROWN_SECONDS.value), Measure.of("most catalysis breathed out", breathed), Measure.of("most response of the receptor", response));
        }
        found.release();
    }
}

enum float QUICKENED_AGREES = 0.05f;
enum double SEVERAL_TIMES = 3;

struct Quickened {
    double seconds = 0;
    double grown = 0;
    double predicted = 0;
    double fastest = 0;
}

uint barrenAround(ref Script world, Placement plant) {
    uint turned = 0;
    Maybe!Direction down;
    foreach (direction; DIRECTIONS) {
        Maybe!Held beside = world.game.heldBeside(plant, direction);
        if (!down.exists && beside.exists && beside.value.material != Material.none) {
            down = Maybe!Direction.of(direction);
        }
    }
    if (down.exists) {
        Maybe!Held under = world.game.heldBeside(plant, down.value);
        if (world.game.world.setVoxel(under.value.at.chunk, under.value.at.coords, world.base.granite)) {
            turned += 1;
        }
        foreach (side; DIRECTIONS) {
            Maybe!Held beside = world.game.heldBeside(plant, side);
            if (side.axis != down.value.axis && beside.exists) {
                Maybe!Held below = world.game.heldBeside(beside.value.at, down.value);
                if (below.exists && world.game.world.setVoxel(below.value.at.chunk, below.value.at.coords, world.base.granite)) {
                    turned += 1;
                }
            }
        }
    }
    return turned;
}

void geneSeedbed(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory.slots[0] = Stack.ofLiving(itemOf(world.base.flower), 1, Lineage([35, 36, 37, 38]), GROUND_BRED);
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    Maybe!Placement spot = world.game.world.placementTarget();
    world.check(spot.exists && world.placeBlock(), "planting did not use the flower");
    if (!world.isFailed) {
        uint turned = barrenAround(world, spot.value);
        world.wait(world.game.pharmacy.habits.lifeTimeOf(world.base.flower).value + SPREAD_MARGIN);
        ubyte dimension = world.game.world.graph.layout.dimension;
        Maybe!Material there = world.game.materialAt(spot.value.chunk, cast(uint) cellIndex(dimension, spot.value.coords.x, spot.value.coords.y, spot.value.coords.z));
        bool died = there.exists && there.value == Material.none;
        world.claim(Topic.plants, "A plant sows only the ground it grows on: a flower whose own ground and the ground beside it are granite dies at the end of its life and leaves no seedling.", turned == 5 && died && plantedCount(world) == 0, Measure.of("ground blocks turned to granite", turned), Measure.of("planted plants left after its life", plantedCount(world)));
    }
}

enum uint SPREAD_LIVES = 3;
enum double SPREAD_MARGIN = 5;

uint plantedCount(ref Script world) {
    uint count = 0;
    foreach (ref const chunk, ref edits; world.game.world.graph.edits.chunks) {
        foreach (ref record; edits.records.slice()) {
            if (record.tag == PLANTED_RECORD) {
                count += 1;
            }
        }
    }
    return count;
}

void geneSpread(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Lineage genes = Lineage([31, 32, 33, 34]);
    world.game.inventory.slots[0] = Stack.ofLiving(itemOf(world.base.flower), 1, genes, GROUND_BRED);
    world.material(1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    Maybe!Placement spot = world.game.world.placementTarget();
    world.check(spot.exists && world.placeBlock(), "planting did not use the flower");
    if (!world.isFailed) {
        double life = world.game.pharmacy.habits.lifeTimeOf(world.base.flower).value;
        world.wait(life - SPREAD_MARGIN);
        ubyte dimension = world.game.world.graph.layout.dimension;
        Maybe!Material there = world.game.materialAt(spot.value.chunk, cast(uint) cellIndex(dimension, spot.value.coords.x, spot.value.coords.y, spot.value.coords.z));
        bool standing = there.exists && there.value == world.base.flower;
        world.wait(2 * SPREAD_MARGIN);
        uint afterOne = plantedCount(world);
        world.wait(life * (SPREAD_LIVES - 1));
        uint afterMany = plantedCount(world);
        world.claim(Topic.plants, "A planted plant lives two growing times, then dies and sows the ground beside it, so a planting spreads across the ground it stands on.", standing && afterOne >= 1 && afterMany > afterOne, Measure.of("seconds of a life in plain air", life), Measure.of("planted plants after one life", afterOne), Measure.of("after three lives", afterMany));
    }
}

void geneWild(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    Maybe!Placement spot = world.game.world.placementTarget();
    world.check(spot.exists && world.game.world.setVoxel(spot.value.chunk, spot.value.coords, world.base.flower), "could not set a flower into the world");
    world.step();
    world.check(world.game.pharma.sight == Sight.living && world.game.pharma.living.growth == Ripeness.wild, "a flower that nobody planted does not read as wild");
    uint slot = world.game.world.graph.slotOf(world.game.characterState.position.node).value;
    float fit = world.game.pharmacy.habits.expressionIn(world.game.world.graph.palette, world.base.flower, world.game.world.graph.stateAt(slot).climate.climate(world.game.world.graph.palette));
    world.check(world.breakBlock(), "could not break the wild flower");
    uint gathered = world.game.inventory.countOf(itemOf(world.base.flower));
    world.claim(Topic.plants, "Breaking a plant that nobody planted gives one of itself.", gathered == 1, Measure.of("yielded", gathered), Measure.of("a ripe planted one would yield here", 1 + cast(uint) roundf(MOST_EXTRA_YIELD * fit)));
}

void geneUnsorted(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    Item flower = itemOf(world.base.flower);
    Stack first = Stack.ofLiving(flower, 2, Lineage([61, 62, 63, 64]), GROUND_BRED);
    Stack second = Stack.ofLiving(flower, 3, Lineage([71, 72, 73, 74]), GROUND_BRED);
    world.game.store(first);
    world.game.store(second);
    world.game.keepCompound(world.game.pharmacy.habits.productOf(world.base.flower, first.strains[0].genes), dropsFor(ruleDoing(world, Reaction.extract).extract), 0);
    uint together = stacksOf(world, flower);
    world.claim(Topic.plants, "Plants of one kind share a stack, identified or not, and each strain keeps its own genes inside it.", together == 1 && world.game.inventory.countOfKind(first) == 2 && world.game.inventory.countOfKind(second) == 3, Measure.of("stacks held", together), Measure.of("of the first strain", world.game.inventory.countOfKind(first)), Measure.of("of the second strain", world.game.inventory.countOfKind(second)));
    world.game.openScreen(Screen.inventory);
    UiAction bundle = {kind: UiKind.slot, index: 0};
    bool turned = world.game.turnBundleAt(Maybe!UiAction.of(bundle), Cycle.ahead);
    world.game.apply(bundle, Click.secondary);
    Stack lifted = world.game.carried;
    world.claim(Topic.plants, "A bundle is picked from by turning it and then lifting what is on top: turned once and right-clicked, it gives up the whole second strain and keeps the first.", turned && lifted.strainCount == 1 && lifted.count == 3 && lifted.strains[0].genes.seeds == second.strains[0].genes.seeds && world.game.inventory.slots[0].count == 2, Measure.of("lifted out", lifted.count), Measure.of("left in the bundle", world.game.inventory.slots[0].count));
}

enum uint CROSSES = 400;
enum ulong CROSSES_SALT = 0x43_524F_5353;
enum float CROSS_MUTATION = 0.3f;
enum double CROSS_SLACK = 0.1;

void geneCrosses(ref Script world) {
    Lineage first = Lineage([11, 12, 13, 14]);
    Lineage second = Lineage([21, 22, 23, 24]);
    uint fromFirst = 0;
    uint fromSecond = 0;
    uint changed = 0;
    foreach (cross; 0 .. CROSSES) {
        ulong salt = CROSSES_SALT * (cross + 1);
        Lineage plain = crossed(first, second, salt, 0);
        Lineage mutant = crossed(first, second, salt, CROSS_MUTATION);
        foreach (index; 0 .. LINEAGE_SEEDS) {
            if (plain.seeds[index] == first.seeds[index]) {
                fromFirst += 1;
            } else if (plain.seeds[index] == second.seeds[index]) {
                fromSecond += 1;
            }
            if (mutant.seeds[index] != first.seeds[index] && mutant.seeds[index] != second.seeds[index]) {
                changed += 1;
            }
        }
    }
    uint genes = CROSSES * LINEAGE_SEEDS;
    double share = cast(double) fromFirst / genes;
    double mutated = cast(double) changed / genes;
    world.claim(Topic.breeding, "Where nothing mutates, every gene of a cross is one parent's, and over many crosses each parent gives about half of them.", fromFirst + fromSecond == genes && fabs(share - 0.5) < CROSS_SLACK, Measure.of("crosses", CROSSES), Measure.of("genes", genes), Measure.of("share from the first parent", share));
    world.claim(Topic.breeding, "A gene of a cross mutates about as often as the place's mutation odds say.", fabs(mutated - CROSS_MUTATION) < CROSS_SLACK, Measure.of("odds", CROSS_MUTATION), Measure.of("share of genes that are neither parent's", mutated));
}
