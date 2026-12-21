module plugins.pharmacology.compounds;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.readiness : Readiness;
import base.splitmix : SplitMix;
import base.stdio : printed;
import base.units : Ratio, Time;
import contract.flags : Flags;
import plugins.crafting.crafting : Station, Step, Taken;
import plugins.crafting.inventory : SLOT_COUNT, Stack;
import plugins.crafting.items : Item, ItemKind;
import plugins.game.air : Air, airAround;
import plugins.game.clones : Dosage, MOST_TAPE_CONTENTS, Tape;
import plugins.game.crafts : CraftKind, Crafting, Work, queue;
import plugins.game.game : Game;
import plugins.game.names : itemName;
import plugins.game.notes : NOTE_CAPACITY;
import plugins.game.tags : PLACED_BY_YOU, Placer;
import plugins.pharmacology.air : GAS_COUNT, GAS_MOLECULES, GAS_NAMES;
import plugins.pharmacology.assay : ReagentTest, SCREENING_TEXTS, screeningOf, turnsOn;
import plugins.pharmacology.breeding : mixtureOf, productOf;
import plugins.pharmacology.genome : Genome;
import plugins.pharmacology.grounds : CompoundMark, isWhole, marksGivenAt;
import plugins.pharmacology.kinetics : Body, MOST_SPECIES, Route;
import plugins.pharmacology.living : isLivingItem;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.organism : Dose, Organism;
import plugins.pharmacology.pocket : Binding;
import plugins.pharmacology.state : Compound, MOST_SCANNED_RECEPTORS, NAME_CAPACITY, Pharma, Told, catalysisAround, chosenCompound, compounds, exhaledFrom, hasAssay, isRipened, organism, pharma, pharmacy;
import plugins.pharmacology.synthesis : DoseRoute, Oxidant, Reaction, Synthesis, SynthesisRule, Syntheses, synthesisBy, synthesized, synthesizedWith, takesLiving;
import plugins.pharmacology.wild : Mixture;

enum Ratio DOSE_SIZE = Ratio(1);
enum Ratio PLANT_DOSE = Ratio(1);
enum uint NAME_SYLLABLES = 3;
enum string CONSONANTS = "bdfgklmnprstvz";
enum string VOWELS = "aeiou";
enum ulong MOLECULE_NAME_SALT = 0x4E_A3E5;
enum string DOSED = "dosed";
enum Ratio TAPED_LEVEL = Ratio(0.5f);

static assert(MOST_SPECIES <= MOST_TAPE_CONTENTS);

immutable string[Route.max + 1] ROUTE_WORDS = [
    Route.injected: "into the blood",
    Route.inhaled: "breathed in",
    Route.ingested: "swallowed",
];

uint slotFor(ref Array!Compound compounds, Molecule molecule) {
    uint index = 0;
    while (index < compounds.length && compounds.ptr[index].molecule != molecule) {
        index += 1;
    }
    if (index == compounds.length) {
        Compound made;
        made.molecule = molecule;
        compounds.append(made);
    }
    return index;
}

const(char)[] moleculeName(Molecule molecule, char[] buffer) {
    uint gas = 0;
    while (gas < GAS_COUNT && GAS_MOLECULES[gas] != molecule) {
        gas += 1;
    }
    if (gas < GAS_COUNT) {
        return GAS_NAMES[gas];
    } else {
        ulong mixed = SplitMix(molecule.packed[0] ^ SplitMix(molecule.packed[1] ^ MOLECULE_NAME_SALT).next()).next();
        foreach (syllable; 0 .. NAME_SYLLABLES) {
            buffer[2 * syllable] = CONSONANTS[mixed % CONSONANTS.length];
            mixed /= CONSONANTS.length;
            buffer[2 * syllable + 1] = VOWELS[mixed % VOWELS.length];
            mixed /= VOWELS.length;
        }
        return buffer[0 .. 2 * NAME_SYLLABLES];
    }
}

Oxidant oxidantAt(ref const Game game) {
    if (marksGivenAt(game, game.characterState.position).has(CompoundMark.oxidised)) {
        return Oxidant.sea;
    } else {
        return Oxidant.reagent;
    }
}

void mark(ref Game game, Molecule molecule, Flags!CompoundMark marks) {
    Compound* kept = &game.compounds.ptr[compoundIndexOf(game, molecule).value];
    foreach (step; [CompoundMark.grown, CompoundMark.oxidised, CompoundMark.finished]) {
        if (marks.has(step)) {
            kept.marks.set(step);
        }
    }
    if (isWhole(kept.marks)) {
        foreach (insight; game.pharmacy.grounds.keyedInsights.slice()) {
            game.learn(insight);
        }
    }
}

Flags!CompoundMark marksAfter(ref const Game game, Flags!CompoundMark had, Reaction reaction) {
    Flags!CompoundMark marks = had;
    if (reaction == Reaction.oxidize && marks.has(CompoundMark.grown) && oxidantAt(game) == Oxidant.sea) {
        marks.set(CompoundMark.oxidised);
    } else if (marks.has(CompoundMark.grown) && marks.has(CompoundMark.oxidised) && !(catalysisAround(game) < 1)) {
        marks.set(CompoundMark.finished);
    }
    return marks;
}

Dose breathedHere(ref const Game game, Molecule molecule, Ratio amount) {
    Air air = airAround(game);
    air.catalysis += exhaledFrom(game, 0);
    return game.pharmacy.syntheses.breathedIn(air, molecule, amount);
}

Dose breathedIn(ref const Syntheses syntheses, Air air, Molecule molecule, Ratio amount) {
    Molecule taken = molecule;
    MaybeIndex!uint oxidizing = syntheses.synthesisBy(Reaction.oxidize);
    if (!(air.catalysis < 1) && oxidizing.exists) {
        Maybe!Molecule product = syntheses.synthesized(molecule, Synthesis(cast(ubyte) oxidizing.value));
        if (product.exists) {
            taken = product.value;
        }
    }
    return Dose(taken, Ratio(amount.value * air.pressure), Route.inhaled);
}

Dose doseBy(ref const Game game, Molecule molecule, Route route) {
    final switch (route) {
        case Route.inhaled:
            return breathedHere(game, molecule, DOSE_SIZE);
        case Route.injected:
        case Route.ingested:
            return Dose(molecule, DOSE_SIZE, route);
    }
}

bool testCompound(ref Game game, uint index) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    char[NAME_CAPACITY] itemStorage;
    Pharma* own = &pharma(game);
    if (!own.chosenCompound.exists || index >= game.pharmacy.tests.length) {
        return false;
    } else {
        const(ReagentTest)* test = &game.pharmacy.tests.ptr[index];
        Compound* compound = &own.compounds.ptr[own.chosenCompound.value];
        const(char)[] reagent = game.itemName(test.reagent, itemStorage[]);
        const(char)[] name = moleculeName(compound.molecule, storage[]);
        if (!game.inventory.spend(test.reagent, 1)) {
            game.write(Told.needsReagent, printed(buffer[], "that test takes a %.*s", cast(int) reagent.length, reagent.ptr));
            return false;
        } else {
            compound.tested |= 1u << index;
            string result = "stays clear";
            if (turnsOn(*test, compound.molecule)) {
                compound.turned |= 1u << index;
                result = "turns";
            }
            string read = SCREENING_TEXTS[game.pharmacy.screeningOf(compound.tested, compound.turned)];
            game.write(Told.tested, printed(buffer[], "the %.*s %.*s on %.*s - %.*s",cast(int) reagent.length, reagent.ptr, cast(int) result.length, result.ptr, cast(int) name.length, name.ptr, cast(int) read.length, read.ptr));
            return true;
        }
    }
}

void taped(ref const Game game, ref Tape tape) {
    const(Body)* body = &pharma(game).organism.body;
    foreach (ref held; body.species[0 .. body.count]) {
        Ratio level = held.gut + held.lung + held.blood;
        if (level >= TAPED_LEVEL) {
            tape.contents[tape.contentCount] = Dosage(held.molecule.packed, level);
            tape.contentCount += 1;
        }
    }
}

bool hasDoseOf(ref const Game game, ref const Dosage needed) {
    MaybeIndex!uint found = compoundIndexOf(game, Molecule(needed.compound));
    return found.exists && !(pharma(game).compounds.ptr[found.value].doses < 1);
}

bool dosing(ref Game game, ref const Tape tape, Placer by, uint clone) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    uint lacking = 0;
    while (lacking < tape.contentCount && by.clone == PLACED_BY_YOU && hasDoseOf(game, tape.contents[lacking])) {
        lacking += 1;
    }
    if (lacking < tape.contentCount) {
        const(char)[] name = moleculeName(Molecule(tape.contents[lacking].compound), storage[]);
        game.write(Told.cloneUndosed, printed(buffer[], "clone %u got no dose of %.*s, which the recording had taken: it walks with a plain body", clone, cast(int) name.length, name.ptr));
        return false;
    } else {
        foreach (ref needed; tape.contents[0 .. tape.contentCount]) {
            pharma(game).compounds.ptr[compoundIndexOf(game, Molecule(needed.compound)).value].doses -= 1;
        }
        return true;
    }
}

MaybeIndex!uint compoundIndexOf(ref const Game game, Molecule molecule) {
    const(Pharma)* own = &pharma(game);
    uint index = 0;
    while (index < own.compounds.length && own.compounds.ptr[index].molecule != molecule) {
        index += 1;
    }
    if (index < own.compounds.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

void chooseCompound(ref Game game, uint index) {
    Pharma* own = &pharma(game);
    if (index < own.compounds.length) {
        own.chosenCompound = MaybeIndex!uint.of(index);
    }
}

bool isKnownProduct(ref const Game game, Molecule molecule) {
    return hasAssay(game) || compoundIndexOf(game, molecule).exists;
}

Molecule moleculeOf(ref const Crafting crafting) {
    return Molecule(crafting.payload);
}

const(SynthesisRule)* ruleOf(ref const Game game, uint synthesis) {
    return &game.pharmacy.syntheses.rules.ptr[synthesis];
}

bool isPressing(ref const Game game, uint synthesis) {
    return game.ruleOf(synthesis).reaction == Reaction.press;
}

bool isExtracting(ref const Game game, uint synthesis) {
    return takesLiving(*game.ruleOf(synthesis));
}

float shareGained(ref const Game game, uint synthesis, float share) {
    if (game.ruleOf(synthesis).reaction == Reaction.separate) {
        return 1;
    } else {
        return share;
    }
}

MaybeIndex!uint extractionAt(ref const Game game, Station station) {
    uint count = cast(uint) game.pharmacy.syntheses.rules.length;
    uint index = 0;
    while (index < count && !(game.isExtracting(index) && game.ruleOf(index).station == station)) {
        index += 1;
    }
    if (index < count) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

const(char)[] synthesisName(ref const Game game, ref const Crafting crafting) {
    return game.ruleOf(crafting.index).name;
}

Station synthesisStation(ref const Game game, ref const Crafting crafting) {
    return game.ruleOf(crafting.index).station;
}

Time synthesisTime(ref const Game game, ref const Crafting crafting) {
    return game.ruleOf(crafting.index).time;
}

const(char)[] synthesisLabel(ref const Game game, ref const Crafting crafting, char[] buffer) {
    char[NAME_CAPACITY] storage;
    const(char)[] label = game.ruleOf(crafting.index).title;
    const(char)[] subject = moleculeName(moleculeOf(crafting), storage[]);
    if (!crafting.held.isEmpty) {
        subject = game.itemName(crafting.held.item, storage[]);
    }
    return printed(buffer, "%.*s %.*s", cast(int) label.length, label.ptr, cast(int) subject.length, subject.ptr);
}

void finishSynthesis(ref Game game, ref const Crafting crafting) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    char[NAME_CAPACITY] itemStorage;
    if (game.isExtracting(crafting.index)) {
        float gained = game.ruleOf(crafting.index).extract;
        Mixture pressed = game.pharmacy.habits.mixtureOf(crafting.held.item.block, crafting.held.genes.value);
        Flags!CompoundMark grown;
        if (isRipened(game, crafting.held.genes.value)) {
            grown.set(CompoundMark.grown);
        }
        size_t length = 0;
        foreach (index; 0 .. pressed.count) {
            float share = game.shareGained(crafting.index, pressed.shares[index]);
            keepCompound(game, pressed.molecules[index], gained * share, 0);
            mark(game, pressed.molecules[index], grown);
            const(char)[] molecule = moleculeName(pressed.molecules[index], storage[]);
            const(char)[] joining = ", ";
            if (index == 0) {
                joining = "";
            }
            length += printed(buffer[length .. $], "%.*s+%.1f %.*s", cast(int) joining.length, joining.ptr, cast(double)(gained * share), cast(int) molecule.length, molecule.ptr).length;
        }
        const(char)[] item = game.itemName(crafting.held.item, itemStorage[]);
        length += printed(buffer[length .. $], " extract from the %.*s", cast(int) item.length, item.ptr).length;
        game.write(Told.extracted, buffer[0 .. length]);
    } else {
        Synthesis worked = Synthesis(cast(ubyte) crafting.index);
        Maybe!Molecule made = game.pharmacy.syntheses.synthesizedWith(moleculeOf(crafting), worked, oxidantAt(game));
        if (!made.exists) {
            made = game.pharmacy.syntheses.synthesized(moleculeOf(crafting), worked);
        }
        Molecule product = made.value;
        Flags!CompoundMark had;
        MaybeIndex!uint source = compoundIndexOf(game, moleculeOf(crafting));
        if (source.exists) {
            had = game.compounds.ptr[source.value].marks;
        }
        keepCompound(game, product, 0, 1);
        mark(game, product, marksAfter(game, had, game.ruleOf(crafting.index).reaction));
        const(char)[] molecule = moleculeName(product, storage[]);
        game.write(Told.synthesized, printed(buffer[], "made a dose of %.*s", cast(int) molecule.length, molecule.ptr));
    }
}

bool needsReagent(ref const Game game, ref const SynthesisRule rule) {
    return rule.reagent.kind != ItemKind.nothing && catalysisAround(game) < 1;
}

void refundSynthesis(ref Game game, ref const Crafting crafting) {
    const(SynthesisRule)* rule = game.ruleOf(crafting.index);
    if (needsReagent(game, *rule)) {
        game.store(Stack(rule.reagent, 1));
    }
    if (game.isExtracting(crafting.index)) {
        game.store(crafting.held);
    } else if (game.isPressing(crafting.index)) {
        keepCompound(game, moleculeOf(crafting), rule.extract, 0);
    } else {
        keepCompound(game, moleculeOf(crafting), 0, 1);
    }
}

immutable Work SYNTHESIS = Work(&synthesisName, &synthesisStation, &synthesisTime, &finishSynthesis, &refundSynthesis, &synthesisLabel);

Crafting synthesisOf(ref const Game game, uint synthesis, Molecule molecule, Stack pressed) {
    return Crafting(Taken.init, game.ruleOf(synthesis).time, synthesis,CraftKind.work, Readiness.pending, 0, Step.last, &SYNTHESIS, molecule.packed, pressed);
}

bool isPressable(ref const Game game, uint slot) {
    Stack stack = game.inventory.slots[slot];
    return !stack.isEmpty && game.isLivingItem(stack.item) && stack.genes.exists;
}

bool pressLiving(ref Game game, uint slot) {
    MaybeIndex!uint rule = game.extractionAt(game.workstation);
    if (!rule.exists || slot >= SLOT_COUNT) {
        return false;
    } else if (!isPressable(game, slot)) {
        tellNoGenes(game, game.inventory.slots[slot].item);
        return false;
    } else {
        Stack pressed = game.inventory.slots[slot].front();
        game.inventory.spendKind(pressed);
        game.queue(game.synthesisOf(rule.value, game.pharmacy.habits.productOf(pressed.item.block, pressed.genes.value), pressed));
        return true;
    }
}

void tellNoGenes(ref Game game, Item item) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    const(char)[] name = game.itemName(item, storage[]);
    game.write(Told.noGenes,printed(buffer[], "this %.*s has no genes of its own until it is set down somewhere", cast(int) name.length, name.ptr));
}

bool canPay(ref const Game game, ref const Crafting crafting) {
    MaybeIndex!uint found = compoundIndexOf(game, moleculeOf(crafting));
    const(SynthesisRule)* rule = game.ruleOf(crafting.index);
    if (!found.exists) {
        return false;
    } else if (needsReagent(game, *rule) && game.inventory.countCarried(rule.reagent) == 0) {
        return false;
    } else if (game.isPressing(crafting.index)) {
        return game.compounds.ptr[found.value].raw >= rule.extract;
    } else {
        return game.compounds.ptr[found.value].doses >= 1;
    }
}

void pay(ref Game game, ref const Crafting crafting) {
    const(SynthesisRule)* rule = game.ruleOf(crafting.index);
    if (needsReagent(game, *rule)) {
        game.inventory.spend(rule.reagent, 1);
    }
    if (game.isPressing(crafting.index)) {
        game.compounds.ptr[compoundIndexOf(game, moleculeOf(crafting)).value].raw -= rule.extract;
    } else {
        game.compounds.ptr[compoundIndexOf(game, moleculeOf(crafting)).value].doses -= 1;
    }
}

bool synthesize(ref Game game, Synthesis synthesis) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    char[NAME_CAPACITY] itemStorage;
    if (!game.chosenCompound.exists) {
        return false;
    } else {
        Molecule molecule = game.compounds.ptr[game.chosenCompound.value].molecule;
        Maybe!Molecule product = game.pharmacy.syntheses.synthesized(molecule, synthesis);
        if (!product.exists) {
            product = game.pharmacy.syntheses.synthesizedWith(molecule, synthesis, oxidantAt(game));
        }
        Crafting made = game.synthesisOf(synthesis.id, molecule, Stack.init);
        const(char)[] name = moleculeName(molecule, storage[]);
        Item reagent = game.ruleOf(synthesis.id).reagent;
        if (!product.exists || (!game.isPressing(synthesis.id) && product.value == molecule)) {
            game.write(Told.unchanged, printed(buffer[], "that would not change %.*s", cast(int) name.length, name.ptr));
            return false;
        } else if (!canPay(game, made) && reagent.kind == ItemKind.nothing) {
            game.write(Told.cannotPay, printed(buffer[], "not enough %.*s to hand for that", cast(int) name.length, name.ptr));
            return false;
        } else if (!canPay(game, made)) {
            const(char)[] item = game.itemName(reagent, itemStorage[]);
            game.write(Told.cannotPay, printed(buffer[], "that takes a %.*s and a dose of %.*s", cast(int) item.length, item.ptr, cast(int) name.length, name.ptr));
            return false;
        } else {
            pay(game, made);
            game.queue(made);
            return true;
        }
    }
}

void keepCompound(ref Game game, Molecule molecule, float raw, float doses) {
    MaybeIndex!uint found = compoundIndexOf(game, molecule);
    uint index = game.compounds.slotFor(molecule);
    game.compounds.ptr[index].raw += raw;
    game.compounds.ptr[index].doses += doses;
    if (!found.exists) {
        assay(game, game.compounds.ptr[index]);
    }
}

void assay(ref Game game, ref Compound compound) {
    Organism* body = &game.organism;
    compound.receptors = 0;
    compound.danger = Ratio(0);
    if (hasAssay(game)) {
        compound.danger = body.dangerOf(compound.molecule, DOSE_SIZE);
        compound.receptors = scanReceptors(*body, compound.molecule, compound.affinity, compound.efficacy);
    }
}

uint scanReceptors(ref Organism body, Molecule molecule, ref Ratio[MOST_SCANNED_RECEPTORS] affinity, ref Ratio[MOST_SCANNED_RECEPTORS] efficacy) {
    uint receptors = cast(uint) lowerOf(body.receptors.length, cast(size_t) MOST_SCANNED_RECEPTORS);
    foreach (index; 0 .. receptors) {
        Binding binding = body.cache.bindingOf(body.receptors.ptr[index].pocket, molecule);
        affinity[index] = binding.affinity;
        float summed = 0;
        foreach (transducer; binding.efficacy) {
            summed += transducer.value;
        }
        efficacy[index] = Ratio(summed);
    }
    return receptors;
}

void assayAll(ref Game game) {
    foreach (ref compound; game.compounds.slice()) {
        assay(game, compound);
    }
}

void tellDosed(ref Game game, Molecule molecule, Route route) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    const(char)[] name = moleculeName(molecule, storage[]);
    string how = ROUTE_WORDS[route];
    game.write(Told.dosed, printed(buffer[], "took a dose of %.*s, %.*s", cast(int) name.length, name.ptr, cast(int) how.length, how.ptr));
}

bool takeDose(ref Game game, uint routeIndex) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    const(DoseRoute)* route = &game.pharmacy.syntheses.routes.ptr[routeIndex];
    if (!game.chosenCompound.exists || game.compounds.ptr[game.chosenCompound.value].doses < 1) {
        game.write(Told.noDose, "no doses of that. Press some extract first");
        return false;
    } else if (!game.organism.body.hasRoomFor(game.compounds.ptr[game.chosenCompound.value].molecule)) {
        game.write(Told.bodyFull, "your body holds too many compounds. Wait for some to clear");
        return false;
    } else if (route.device.kind != ItemKind.nothing && game.inventory.countOf(route.device) < higherOf(route.uses, 1u)) {
        const(char)[] device = game.itemName(route.device, storage[]);
        game.write(Told.needsDevice, printed(buffer[], "you need the %.*s for that", cast(int) device.length, device.ptr));
        return false;
    } else {
        if (route.device.kind != ItemKind.nothing && route.uses > 0) {
            game.inventory.spend(route.device, route.uses);
        }
        Compound* compound = &game.compounds.ptr[game.chosenCompound.value];
        Dose taken = doseBy(game, compound.molecule, route.route);
        game.organism.dose(taken);
        compound.doses -= 1;
        tellDosed(game, taken.molecule, route.route);
        game.happen(DOSED, route.name);
        return true;
    }
}

void doseNext(ref Game game) {
    Pharma* own = &pharma(game);
    const(Dose)[] doses = game.pharmacy.starter.doses.slice();
    if (doses.length == 0) {
        game.write(Told.noTestDose, "no mod defines a test dose");
    } else {
        Dose given = doses[own.doses % doses.length];
        own.organism.dose(given);
        own.doses += 1;
        tellDosed(game, given.molecule, given.route);
    }
}

const(char)[] doseNextName(ref const Game game, uint index, char[] buffer) {
    const(Dose)[] doses = game.pharmacy.starter.doses.slice();
    if (doses.length == 0) {
        return printed(buffer, "take a test dose (no mod defines one)");
    } else {
        char[NAME_CAPACITY] storage;
        Dose given = doses[pharma(game).doses % doses.length];
        const(char)[] name = moleculeName(given.molecule, storage[]);
        string how = ROUTE_WORDS[given.route];
        return printed(buffer, "take a test dose of %.*s, %.*s", cast(int) name.length, name.ptr, cast(int) how.length, how.ptr);
    }
}

void clearBody(ref Game game) {
    Pharma* own = &pharma(game);
    Genome genome = own.organism.genome;
    own.organism.release();
    own.organism = Organism.make(genome, game.pharmacy.starter.vital);
}
