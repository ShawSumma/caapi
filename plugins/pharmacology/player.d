module plugins.pharmacology.player;

import common.material : hiddenFamilyOf;

import core.stdc.math : expf, fabsf, roundf;
import core.stdc.stdlib : free, malloc;
import base.array : Array;
import base.clock : MILLISECONDS_PER_SECOND;
import base.flags : Readiness;
import base.hashmap : HashMap;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES;
import base.numbers : clamped, higherOf, lowerOf;
import base.splitmix : SplitMix;
import base.stdio : printed;
import base.units : Rate, Ratio, Time;
import common.edits : BlockRecord, ChunkEdits, RecordTag;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.node : ChunkSlot;
import geometry.honeycomb : Face;
import base.vector3 : ZERO_VECTOR;
import base.units : Length;
import plugins.pharmacology.drives : exhaledAt, exhaledReach;
import base.splitmix : unitOf;
import client.world : Placement;
import common.material : has, plainSolid;
import common.node : ChunkState;
import geometry.cube : DIRECTIONS, Direction;
import plugins.game.around : coordsOfBlock;
import plugins.game.game : Held;
import common.graph : Graph;
import base.vector3 : Vec3, magnitude, scaled;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND, materialCount, nameHashOf;
import plugins.api.content : ContentRef, Holder;
import plugins.game.around : BlockSpot, spotAt;
import common.node : ChunkId, cellIndex;
import common.perception : Perception;
import common.raycast.graph : GraphCastHit;
import common.position : Position;
import common.worldgen.horospheres : Fill, ROOT, ensureGravityAt;
import common.worldgen.lineage : Heft, Lineage, TENTHS;
import common.worldgen.plane : Plane;
import common.worldgen.structure : edgeLength;
import geometry.cube : Cell;
import common.worldgen.grown : grownPlantAt;
import common.worldgen.palette : isGroundForPlant;
import geometry.lorentz : Motion, Point;
import plugins.api.api : Material;
import plugins.api.flags : Flags;
import plugins.crafting.crafting : Station, Step, Taken;
import plugins.crafting.inventory : Inventory, MOST_STRAINS, SLOT_COUNT, Stack, isSameKind;
import plugins.crafting.items : Item, ItemKind, itemOf;
import plugins.game.bindings : ActionInfo, Extra, Rules;
import plugins.game.game : AimKind, CraftKind, Crafting, Extension, Game, NOTE_CAPACITY, NameOwner, Screen, Work;
import plugins.game.air : Air, PLAIN_AIR, airAround, airAt, paceAt;
import plugins.game.clones : Dosage, MOST_TAPE_CONTENTS, Tape;
import plugins.game.hud : itemName, materialName;
import plugins.game.screens : isAddedShown, toggleLinked;
import plugins.game.tags : PLACED_BY_YOU, Placer;
import plugins.pharmacology.air : ASH_GAS, AirMix, GAS_COUNT, GAS_MOLECULES, GAS_NAMES, airOf;
import plugins.pharmacology.assay : ReagentTest, SCREENING_TEXTS, reagentTests, screeningOf, turnsOn;
import plugins.pharmacology.branching : Tissue;
import plugins.pharmacology.breeding : branchingPlantOf, crossed, expressionIn, hangingPlantOf, isDrink, isHanging, isLiving, isPlant, isPurge, mixtureOf, productOf, strandOf;
import plugins.pharmacology.drips : Drip, dropDrip, isDrip, keepDrip, stepDrips;
import plugins.pharmacology.drives : ailing, felt, feltThrough, lingering;
import plugins.pharmacology.genome : Genome, MOST_GENES, enzymeGene;
import plugins.pharmacology.grounds : Mark, decompression, isWhole, keyedInsights, marksGivenAt;
import plugins.pharmacology.kinetics : Body, MOST_SPECIES, Route;
import plugins.pharmacology.life : Branched, BranchedCell, Hung, Life, NodeGrounds, Rooted, StrandRoot, WildChunk, branchedAt, downOfRising, generatedMaterialAt, hungAt, keepMending, layBranched, layStrand, lifeTimeOf, liveWild, relay, releaseWilds, risingAt, upOfRising, witherBranched;
import plugins.pharmacology.catalog : cycledAt, toggledConjugation;
import plugins.pharmacology.machines : benchBlock, catalogBlock, collectorBlock, grantsAssay, mutagenItem;
import plugins.pharmacology.metabolism : Enzyme, Operation;
import plugins.pharmacology.molecule : GRID_CELLS, Molecule, ROTATION_COUNT, fragmentAt, rotated;
import plugins.pharmacology.organism : Dose, Organism, breathedVapor, starterDoses, starterGenome;
import plugins.pharmacology.pocket : Binding;
import plugins.pharmacology.signaling : SIGNAL_COUNT, Signaling;
import plugins.pharmacology.synthesis : DoseRoute, Oxidant, Reaction, Synthesis, SynthesisRule, doseRoutes, syntheses, synthesisBy, synthesized, synthesizedWith, takesLiving;
import plugins.pharmacology.wild : FIRST_ENZYME_GENE, Mixture, cellGenes, enzymeFromSeed, irradiated, speciesGenes;

enum uint MOST_SCANNED_RECEPTORS = 45;
enum Ratio PLANT_DOSE = Ratio(1);
enum uint CELL_HASH_SHIFT = 40;
enum Time MOST_COLLECTED_SECONDS = Time(120);
enum Rate COLLECTION_RATE = Rate(0.02f);
enum Ratio SEALED_GAIN = Ratio(3);
enum float SEALED_DEPTH_EDGES = 1.9f;
enum Time GROWN_SECONDS = Time(240);
enum Time SPREAD_EVERY = Time(1);
enum ulong SOWING_SALT = 0x534F_5749_4E47;
enum float MOST_EXTRA_YIELD = 2;
enum int MOST_TENTHS_APART = 1;
enum Time EAT_TIME = Time(1.5f);
enum float BASE_BREEDING_MUTATION = 0.05f;
enum float ASH_BREEDING_MUTATION = 0.3f;
enum float MUTAGEN_BREEDING_MUTATION = 0.3f;
enum float RADIATION_BREEDING_MUTATION = 0.4f;
enum ulong BREEDING_SALT = 0xB4EED;
enum Ratio DOSE_SIZE = Ratio(1);
enum uint CHOSEN_PLANTS = 2;
enum size_t NAME_CAPACITY = 32;
enum uint NAME_SYLLABLES = 3;
enum string CONSONANTS = "bdfgklmnprstvz";
enum string VOWELS = "aeiou";
enum ulong MOLECULE_NAME_SALT = 0x4E_A3E5;
enum string DOSED = "dosed";
enum uint HISTORY_SAMPLES = 240;
enum float FOUND_DOSES = 3;
enum Time HISTORY_EVERY = Time(0.25f);
enum Ratio LEAST_CLEARING = Ratio(0.25f);
enum Ratio TAPED_LEVEL = Ratio(0.5f);

static assert(MOST_SPECIES <= MOST_TAPE_CONTENTS);

enum RecordTag COLLECTOR_RECORD = RecordTag(1);
enum RecordTag PLANTED_RECORD = RecordTag(2);
enum RecordTag PLACED_LIVING_RECORD = RecordTag(3);
enum RecordTag CUT_RECORD = RecordTag(5);
enum RecordTag PICKED_RECORD = RecordTag(6);
enum RecordTag MENDING_RECORD = RecordTag(7);

enum Told : uint {
    planted,
    plantedWild,
    ate,
    ateUnknown,
    nothingToEat,
    noGenes,
    spliced,
    genomeFull,
    noPlant,
    needPlants,
    crossed,
    crossedWithMutagen,
    breathed,
    dosed,
    harvested,
    extracted,
    synthesized,
    unchanged,
    noDose,
    noTestDose,
    needsDevice,
    bodyFull,
    cannotPay,
    unripeHarvest,
    unfitHarvest,
    drank,
    purged,
    tested,
    needsReagent,
    dripLoaded,
    dripRefused,
    cloneUndosed,
    rooted,
    unrooted,
}

immutable string[Route.max + 1] ROUTE_WORDS = [
    Route.injected: "into the blood",
    Route.inhaled: "breathed in",
    Route.ingested: "swallowed",
];

enum Ripeness : ubyte {
    wild,
    growing,
    ripe,
}

enum ShapeFilter : ubyte {
    any,
    drawn,
}

enum Sight : ubyte {
    nothing,
    living,
    collector,
    bench,
}

enum ReceptorsShown : ubyte {
    working,
    all,
}

struct Compound {
    Molecule molecule;
    Ratio[MOST_SCANNED_RECEPTORS] affinity;
    Ratio[MOST_SCANNED_RECEPTORS] efficacy;
    float raw = 0;
    float doses = 0;
    uint receptors;
    Ratio danger;
    uint tested;
    uint turned;
    Flags!Mark marks;
}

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

struct LivingGenes {
    Lineage genes;
    Time left;
    Material species;
    Ripeness growth;
    Heft bred;
}

struct Eating {
    Stack food;
    Time spent;
    uint slot;
}

enum Bite : ubyte {
    none,
    fresh,
    held,
}

struct LivingReading {
    Molecule product;
    Mixture mixture;
    Ratio[MOST_SCANNED_RECEPTORS] affinity;
    Ratio[MOST_SCANNED_RECEPTORS] efficacy;
    Time left;
    Ratio fit;
    uint receptors;
    Material species;
    Ripeness growth;
    Lineage genes;
    Ratio danger;
}

struct Pharma {
    Organism organism;
    Array!Compound compounds;
    Array!Drip drips;
    LivingReading living;
    Ratio[GAS_COUNT] gathered;
    Ratio mutation;
    Ratio[GAS_COUNT] machineAir;
    Ratio machineFill;
    Compound catalog;
    Maybe!Eating eating;
    MaybeIndex!uint[CHOSEN_PLANTS] chosen;
    MaybeIndex!uint chosenCompound;
    uint doses;
    Readiness assayed;
    Sight sight;
    Bite bite;
    ShapeFilter shape;
    ReceptorsShown receptorsShown;
    Ratio[SIGNAL_COUNT][HISTORY_SAMPLES] history;
    uint historyCount;
    Time historyOwed;
    Array!Lineage ripened;
    float settled = 1;
    Time spreadOwed;
    HashMap!(ChunkId, WildChunk) wilds;
    Time wildOwed;

    void remember(Time dt) {
        historyOwed = historyOwed + dt;
        while (historyOwed >= HISTORY_EVERY) {
            historyOwed = historyOwed - HISTORY_EVERY;
            if (historyCount == HISTORY_SAMPLES) {
                foreach (sample; 1 .. HISTORY_SAMPLES) {
                    history[sample - 1] = history[sample];
                }
                historyCount -= 1;
            }
            history[historyCount] = organism.signaling.signals();
            historyCount += 1;
        }
    }
}

__gshared uint guest;
__gshared uint benchScreen;
__gshared uint collectorScreen;
__gshared uint catalogScreen;
__gshared uint bodyScreen;

ref inout(Pharma) pharma(ref inout Game game) {
    return *cast(inout(Pharma)*) game.guests[guest];
}

ref inout(Organism) organism(ref inout Game game) {
    return pharma(game).organism;
}

ref inout(Array!Compound) compounds(ref inout Game game) {
    return pharma(game).compounds;
}

ref inout(Maybe!Eating) eating(ref inout Game game) {
    return pharma(game).eating;
}

ref inout(MaybeIndex!uint[CHOSEN_PLANTS]) chosen(ref inout Game game) {
    return pharma(game).chosen;
}

ref inout(MaybeIndex!uint) chosenCompound(ref inout Game game) {
    return pharma(game).chosenCompound;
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

bool isLivingItem(Item item) {
    return item.kind == ItemKind.block && isLiving(item.block);
}

bool isPlantItem(Item item) {
    return item.kind == ItemKind.block && isPlant(item.block);
}

void attach(ref Game game) {
    Pharma* made = cast(Pharma*) malloc(Pharma.sizeof);
    *made = Pharma.init;
    made.organism = Organism.make(starterGenome());
    game.guests[guest] = made;
}

void detach(ref Game game) {
    Pharma* own = &pharma(game);
    own.organism.release();
    own.compounds.release();
    own.drips.release();
    own.ripened.release();
    releaseWilds(*own);
    free(own);
    game.guests[guest] = null;
}

void startOver(ref Game game) {
    Pharma* own = &pharma(game);
    own.compounds.clear();
    own.drips.clear();
    own.ripened.clear();
    releaseWilds(*own);
    own.wildOwed = Time(0);
    own.settled = 1;
    own.chosenCompound = MaybeIndex!uint.init;
    own.chosen[] = MaybeIndex!uint.init;
    own.eating = Maybe!Eating.init;
    own.organism.release();
    own.organism = Organism.make(starterGenome());
    own.doses = 0;
    own.historyCount = 0;
}

void bite(ref Game game) {
    pharma(game).bite = Bite.fresh;
}

void letGo(ref Game game) {
    pharma(game).bite = Bite.none;
}

void decompress(ref Game game, float around, Time dt) {
    Pharma* own = &pharma(game);
    own.settled = around + (own.settled - around) * expf(-dt.value / decompression.settlesSeconds);
    float over = own.settled / higherOf(around, PLAIN_AIR.pressure) - decompression.safeRatio;
    if (over > 0) {
        own.organism.harm = Ratio(lowerOf(own.organism.harm.value + decompression.harmRate * over * dt.value, 1.0f));
    }
}

Oxidant oxidantAt(ref const Game game) {
    if (marksGivenAt(game, game.characterState.position).has(Mark.oxidised)) {
        return Oxidant.sea;
    } else {
        return Oxidant.reagent;
    }
}

bool isRipened(ref const Game game, Lineage genes) {
    const(Pharma)* own = &pharma(game);
    size_t index = 0;
    while (index < own.ripened.length && own.ripened.ptr[index] != genes) {
        index += 1;
    }
    return index < own.ripened.length;
}

void mark(ref Game game, Molecule molecule, Flags!Mark marks) {
    Compound* kept = &game.compounds.ptr[compoundIndexOf(game, molecule).value];
    foreach (step; [Mark.grown, Mark.oxidised, Mark.finished]) {
        if (marks.has(step)) {
            kept.marks.set(step);
        }
    }
    if (isWhole(kept.marks)) {
        foreach (insight; keyedInsights.slice()) {
            game.learn(insight);
        }
    }
}

Flags!Mark marksAfter(ref const Game game, Flags!Mark had, Reaction reaction) {
    Flags!Mark marks = had;
    if (reaction == Reaction.oxidize && marks.has(Mark.grown) && oxidantAt(game) == Oxidant.sea) {
        marks.set(Mark.oxidised);
    } else if (marks.has(Mark.grown) && marks.has(Mark.oxidised) && !(catalysisAround(game) < 1)) {
        marks.set(Mark.finished);
    }
    return marks;
}

void step(ref Game game, Time dt) {
    Air around = airAround(game);
    breatheVapor(game, around.vapor, dt);
    decompress(game, around.pressure, dt);
    Pharma* own = &pharma(game);
    if (!hasAssay(game)) {
        own.assayed = Readiness.pending;
    } else if (own.assayed == Readiness.pending) {
        own.assayed = Readiness.ready;
        assayAll(game);
    }
    if (hasAssay(game)) {
        Maybe!Material seen = game.world.lensSeenMaterial();
        if (seen.exists && hiddenFamilyOf(seen.value).exists) {
            game.noticeConfirming(hiddenFamilyOf(seen.value).value);
        }
    }
    own.sight = Sight.nothing;
    own.organism.clearing = clearingAt(game);
    stepDrips(game, dt);
    quicken(game, dt);
    spreadLife(game, dt);
    liveWild(game, dt);
    own.organism.advance(dt);
    own.remember(dt);
    if (own.bite != Bite.none && game.screen == Screen.none) {
        chew(game, dt);
        own.bite = Bite.held;
    } else {
        own.eating = Maybe!Eating.init;
        if (own.bite == Bite.held) {
            own.bite = Bite.fresh;
        }
    }
    if (isAddedShown(game, collectorScreen)) {
        own.machineAir = machineGathered(game);
        own.machineFill = machineFilled(game);
    }
    if (isAddedShown(game, catalogScreen)) {
        assay(game, own.catalog);
    }
}

void cycleCatalogCell(ref Game game, uint cell) {
    Compound* draft = &pharma(game).catalog;
    draft.molecule = cycledAt(draft.molecule, cell);
}

void toggleCatalogConjugation(ref Game game, uint index) {
    Compound* draft = &pharma(game).catalog;
    draft.molecule = toggledConjugation(draft.molecule);
}

Perception feel(ref const Game game, Perception base) {
    const(Organism)* body = &pharma(game).organism;
    Ratio[SIGNAL_COUNT] signals = body.signaling.signals();
    return ailing(lingering(feltThrough(felt(base, signals[]), body.receptors.slice(), body.activity.slice()), body.receptors.slice(), body.lasting.slice()), body.harm);
}

Ratio clearingAt(ref const Game game) {
    return Ratio(higherOf(game.characterState.pull.magnitude, LEAST_CLEARING.value));
}

Dose breathedHere(ref const Game game, Molecule molecule, Ratio amount) {
    Air air = airAround(game);
    air.catalysis += exhaledFrom(game, 0);
    return breathedIn(air, molecule, amount);
}

float exhaledFrom(ref const Game game, float blocksAway) {
    const(Organism)* body = &pharma(game).organism;
    return exhaledAt(body.receptors.slice(), body.activity.slice(), blocksAway);
}

float catalysisAround(ref const Game game) {
    return airAround(game).catalysis + exhaledFrom(game, 0);
}

struct Planted {
    ChunkId chunk;
    uint cell;
    float blocksAway = 0;
}

struct PlantedGatherer {
    Array!Planted* found;
    float block = 0;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        ChunkId chunk = ChunkId(graph.idAt(slot.slot), slot.corner);
        const(ChunkEdits)* edits = graph.edits.editsOf(chunk);
        if (edits !is null) {
            ubyte dimension = graph.layout.dimension;
            foreach (ref record; edits.records.slice()) {
                Vec3!int at = Vec3!int(cast(int)(record.cell % dimension), cast(int)(record.cell / dimension % dimension), cast(int)(record.cell / (dimension * dimension)));
                if (isGrowthRecord(record.tag) && isWithin(range, at)) {
                    found.append(Planted(chunk, record.cell, frame.cell(graph.layout, slot.corner, at).distanceTo(ZERO_VECTOR) / block));
                }
            }
        }
    }
}

bool isGrowthRecord(RecordTag tag) {
    return tag == PLANTED_RECORD || tag == CUT_RECORD || tag == PICKED_RECORD || tag == MENDING_RECORD;
}

bool isWithin(CellRange range, Vec3!int at) {
    return at.x >= range.low.x && at.x <= range.high.x && at.y >= range.low.y && at.y <= range.high.y && at.z >= range.low.z && at.z <= range.high.z;
}

void quicken(ref Game game, Time dt) {
    if (exhaledFrom(game, 0) > 0) {
        Array!Planted found;
        PlantedGatherer gatherer = PlantedGatherer(&found, game.blockLength().value);
        visitCells(game.world.graph, game.characterState.position, Length(exhaledReach() * gatherer.block), gatherer);
        foreach (planted; found.slice()) {
            BlockRecord* record = game.world.graph.edits.recordAt(planted.chunk, planted.cell);
            float pressure = airAt(game, blockPosition(game, planted.chunk, planted.cell)).pressure;
            float pace = growthPaceAt(game, planted.chunk, planted.cell);
            record.placed = record.placed - Time(pressure * exhaledFrom(game, planted.blocksAway) * dt.value / pace);
        }
        found.release();
    }
}

Dose breathedIn(Air air, Molecule molecule, Ratio amount) {
    Molecule taken = molecule;
    MaybeIndex!uint oxidizing = synthesisBy(Reaction.oxidize);
    if (!(air.catalysis < 1) && oxidizing.exists) {
        Maybe!Molecule product = synthesized(molecule, Synthesis(cast(ubyte) oxidizing.value));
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
    if (!own.chosenCompound.exists || index >= reagentTests().length) {
        return false;
    } else {
        const(ReagentTest)* test = &reagentTests()[index];
        Compound* compound = &own.compounds.ptr[own.chosenCompound.value];
        const(char)[] reagent = itemName(test.reagent, itemStorage[]);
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
            string read = SCREENING_TEXTS[screeningOf(compound.tested, compound.turned)];
            game.write(Told.tested, printed(buffer[], "the %.*s %.*s on %.*s; %.*s", cast(int) reagent.length, reagent.ptr, cast(int) result.length, result.ptr, cast(int) name.length, name.ptr, cast(int) read.length, read.ptr));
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

void upgraded(ref Game game) {
    assayAll(game);
}

bool hasAssay(ref const Game game) {
    return game.rules == Rules.creative || grantsAssay(game.inventory);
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

bool isKnownProduct(ref const Game game, Molecule molecule) {
    return hasAssay(game) || compoundIndexOf(game, molecule).exists;
}


Molecule moleculeOf(ref const Crafting crafting) {
    return Molecule(crafting.payload);
}

bool isPressing(uint synthesis) {
    return syntheses()[synthesis].reaction == Reaction.press;
}

bool isExtracting(uint synthesis) {
    return takesLiving(syntheses()[synthesis]);
}

float shareGained(uint synthesis, float share) {
    if (syntheses()[synthesis].reaction == Reaction.separate) {
        return 1;
    } else {
        return share;
    }
}

MaybeIndex!uint extractionAt(Station station) {
    uint index = 0;
    while (index < syntheses().length && !(isExtracting(index) && syntheses()[index].station == station)) {
        index += 1;
    }
    if (index < syntheses().length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

const(char)[] synthesisName(ref const Crafting crafting) {
    return syntheses()[crafting.index].name;
}

Station synthesisStation(ref const Crafting crafting) {
    return syntheses()[crafting.index].station;
}

Time synthesisTime(ref const Crafting crafting) {
    return syntheses()[crafting.index].time;
}

const(char)[] synthesisLabel(ref const Crafting crafting, char[] buffer) {
    char[NAME_CAPACITY] storage;
    const(char)[] label = syntheses()[crafting.index].title;
    const(char)[] subject = moleculeName(moleculeOf(crafting), storage[]);
    if (!crafting.held.isEmpty) {
        subject = itemName(crafting.held.item, storage[]);
    }
    return printed(buffer, "%.*s %.*s", cast(int) label.length, label.ptr, cast(int) subject.length, subject.ptr);
}

void finishSynthesis(ref Game game, ref const Crafting crafting) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    char[NAME_CAPACITY] itemStorage;
    if (isExtracting(crafting.index)) {
        float gained = syntheses()[crafting.index].extract;
        Mixture pressed = mixtureOf(crafting.held.item.block, crafting.held.genes.value);
        Flags!Mark grown;
        if (isRipened(game, crafting.held.genes.value)) {
            grown.set(Mark.grown);
        }
        size_t length = 0;
        foreach (index; 0 .. pressed.count) {
            float share = shareGained(crafting.index, pressed.shares[index]);
            keepCompound(game, pressed.molecules[index], gained * share, 0);
            mark(game, pressed.molecules[index], grown);
            const(char)[] molecule = moleculeName(pressed.molecules[index], storage[]);
            const(char)[] joining = ", ";
            if (index == 0) {
                joining = "";
            }
            length += printed(buffer[length .. $], "%.*s+%.1f %.*s", cast(int) joining.length, joining.ptr, cast(double)(gained * share), cast(int) molecule.length, molecule.ptr).length;
        }
        const(char)[] item = itemName(crafting.held.item, itemStorage[]);
        length += printed(buffer[length .. $], " extract from the %.*s", cast(int) item.length, item.ptr).length;
        game.write(Told.extracted, buffer[0 .. length]);
    } else {
        Synthesis worked = Synthesis(cast(ubyte) crafting.index);
        Maybe!Molecule made = synthesizedWith(moleculeOf(crafting), worked, oxidantAt(game));
        if (!made.exists) {
            made = synthesized(moleculeOf(crafting), worked);
        }
        Molecule product = made.value;
        Flags!Mark had;
        MaybeIndex!uint source = compoundIndexOf(game, moleculeOf(crafting));
        if (source.exists) {
            had = game.compounds.ptr[source.value].marks;
        }
        keepCompound(game, product, 0, 1);
        mark(game, product, marksAfter(game, had, syntheses()[crafting.index].reaction));
        const(char)[] molecule = moleculeName(product, storage[]);
        game.write(Told.synthesized, printed(buffer[], "made a dose of %.*s", cast(int) molecule.length, molecule.ptr));
    }
}

bool needsReagent(ref const Game game, ref const SynthesisRule rule) {
    return rule.reagent.kind != ItemKind.nothing && catalysisAround(game) < 1;
}

void refundSynthesis(ref Game game, ref const Crafting crafting) {
    const(SynthesisRule)* rule = &syntheses()[crafting.index];
    if (needsReagent(game, *rule)) {
        game.store(Stack(rule.reagent, 1));
    }
    if (isExtracting(crafting.index)) {
        game.store(crafting.held);
    } else if (isPressing(crafting.index)) {
        keepCompound(game, moleculeOf(crafting), rule.extract, 0);
    } else {
        keepCompound(game, moleculeOf(crafting), 0, 1);
    }
}

immutable Work SYNTHESIS = Work(&synthesisName, &synthesisStation, &synthesisTime, &finishSynthesis, &refundSynthesis, &synthesisLabel);

Crafting synthesisOf(uint synthesis, Molecule molecule, Stack pressed) {
    return Crafting(Taken.init, syntheses()[synthesis].time, synthesis, CraftKind.work, Readiness.pending, 0, Step.last, &SYNTHESIS, molecule.packed, pressed);
}

bool isPressable(ref const Game game, uint slot) {
    Stack stack = game.inventory.slots[slot];
    return !stack.isEmpty && isLivingItem(stack.item) && stack.genes.exists;
}

bool pressLiving(ref Game game, uint slot) {
    MaybeIndex!uint rule = extractionAt(game.workstation);
    if (!rule.exists || slot >= SLOT_COUNT) {
        return false;
    } else if (!isPressable(game, slot)) {
        tellNoGenes(game, game.inventory.slots[slot].item);
        return false;
    } else {
        Stack pressed = game.inventory.slots[slot].front();
        game.inventory.spendKind(pressed);
        game.queue(synthesisOf(rule.value, productOf(pressed.item.block, pressed.genes.value), pressed));
        return true;
    }
}

void tellNoGenes(ref Game game, Item item) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    const(char)[] name = itemName(item, storage[]);
    game.write(Told.noGenes, printed(buffer[], "this %.*s has no genes of its own until it is set down somewhere", cast(int) name.length, name.ptr));
}

bool canPay(ref const Game game, ref const Crafting crafting) {
    MaybeIndex!uint found = compoundIndexOf(game, moleculeOf(crafting));
    const(SynthesisRule)* rule = &syntheses()[crafting.index];
    if (!found.exists) {
        return false;
    } else if (needsReagent(game, *rule) && game.inventory.countOf(rule.reagent) == 0) {
        return false;
    } else if (isPressing(crafting.index)) {
        return game.compounds.ptr[found.value].raw >= rule.extract;
    } else {
        return game.compounds.ptr[found.value].doses >= 1;
    }
}

void pay(ref Game game, ref const Crafting crafting) {
    const(SynthesisRule)* rule = &syntheses()[crafting.index];
    if (needsReagent(game, *rule)) {
        game.inventory.spend(rule.reagent, 1);
    }
    if (isPressing(crafting.index)) {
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
        Maybe!Molecule product = synthesized(molecule, synthesis);
        if (!product.exists) {
            product = synthesizedWith(molecule, synthesis, oxidantAt(game));
        }
        Crafting made = synthesisOf(synthesis.id, molecule, Stack.init);
        const(char)[] name = moleculeName(molecule, storage[]);
        Item reagent = syntheses()[synthesis.id].reagent;
        if (!product.exists || (!isPressing(synthesis.id) && product.value == molecule)) {
            game.write(Told.unchanged, printed(buffer[], "that would not change %.*s", cast(int) name.length, name.ptr));
            return false;
        } else if (!canPay(game, made) && reagent.kind == ItemKind.nothing) {
            game.write(Told.cannotPay, printed(buffer[], "not enough %.*s to hand for that", cast(int) name.length, name.ptr));
            return false;
        } else if (!canPay(game, made)) {
            const(char)[] item = itemName(reagent, itemStorage[]);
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
        compound.receptors = cast(uint) lowerOf(body.receptors.length, cast(size_t) MOST_SCANNED_RECEPTORS);
        foreach (index; 0 .. compound.receptors) {
            Binding binding = body.cache.bindingOf(body.receptors.ptr[index].pocket, compound.molecule);
            compound.affinity[index] = binding.affinity;
            float efficacy = 0;
            foreach (transducer; binding.efficacy) {
                efficacy += transducer.value;
            }
            compound.efficacy[index] = Ratio(efficacy);
        }
    }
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
    const(DoseRoute)* route = &doseRoutes()[routeIndex];
    if (!game.chosenCompound.exists || game.compounds.ptr[game.chosenCompound.value].doses < 1) {
        game.write(Told.noDose, "no doses of that; press some extract first");
        return false;
    } else if (!game.organism.body.hasRoomFor(game.compounds.ptr[game.chosenCompound.value].molecule)) {
        game.write(Told.bodyFull, "your body holds too many compounds; wait for some to clear");
        return false;
    } else if (route.device.kind != ItemKind.nothing && game.inventory.countOf(route.device) < higherOf(route.uses, 1u)) {
        const(char)[] device = itemName(route.device, storage[]);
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
    if (starterDoses.length == 0) {
        game.write(Told.noTestDose, "no mod defines a test dose");
    } else {
        Dose given = starterDoses.ptr[own.doses % starterDoses.length];
        own.organism.dose(given);
        own.doses += 1;
        tellDosed(game, given.molecule, given.route);
    }
}

const(char)[] doseNextName(ref const Game game, uint index, char[] buffer) {
    if (starterDoses.length == 0) {
        return printed(buffer, "take a test dose (no mod defines one)");
    } else {
        char[NAME_CAPACITY] storage;
        Dose given = starterDoses.ptr[pharma(game).doses % starterDoses.length];
        const(char)[] name = moleculeName(given.molecule, storage[]);
        string how = ROUTE_WORDS[given.route];
        return printed(buffer, "take a test dose of %.*s, %.*s", cast(int) name.length, name.ptr, cast(int) how.length, how.ptr);
    }
}

void clearBody(ref Game game) {
    Pharma* own = &pharma(game);
    Genome genome = own.organism.genome;
    own.organism.release();
    own.organism = Organism.make(genome);
}

bool isPlantedRoot(ref const BranchedCell at) {
    return at.organism.rooted == Rooted.planted && at.cell.tissue == Tissue.root;
}

bool broke(ref Game game, ref Inventory into, ChunkId chunk, uint cell, Material broken) {
    Maybe!Hung hung = hungAt(game, chunk, cell, broken);
    Maybe!BranchedCell branched = branchedAt(game, chunk, cell, broken);
    if (hung.exists && !(hung.value.rooted == Rooted.planted && hung.value.depth == 0)) {
        cutStrand(game, into, hung.value, chunk, cell, broken);
        return true;
    } else if (branched.exists && !isPlantedRoot(branched.value)) {
        cutBranched(game, into, branched.value, chunk, cell, broken);
        return true;
    } else {
        Maybe!LivingGenes genes = livingGenesAt(game, chunk, cell, broken);
        if (genes.exists) {
            harvest(game, into, genes.value, chunk, cell);
        }
        if (hung.exists) {
            Hung withered = hung.value;
            withered.root.growing.life = Life.dead;
            layStrand(game, withered.root);
        }
        if (branched.exists) {
            witherBranched(game, branched.value.organism);
        }
        if (broken == collectorBlock || isLiving(broken)) {
            game.world.graph.edits.dropRecord(chunk, cell);
        }
        if (!hung.exists && hangingPlantOf(broken).exists && generatedMaterialAt(game, chunk, cell) == broken) {
            keepMending(game, chunk, cell, broken);
        }
        if (isDrip(broken)) {
            dropDrip(game, BlockSpot(chunk, cell));
        }
        return genes.exists;
    }
}

void cutStrand(ref Game game, ref Inventory into, ref const Hung hung, ChunkId chunk, uint cell, Material broken) {
    harvest(game, into, LivingGenes(strandGenesOf(game, hung.root), Time(0), broken, Ripeness.wild, strandHeftOf(game, hung.root)), chunk, cell);
    game.world.graph.edits.unrecord(chunk, cell);
    RecordTag tag = CUT_RECORD;
    if (broken == strandOf(hung.root.species).fruit) {
        tag = PICKED_RECORD;
    }
    game.world.graph.edits.keepRecord(chunk, BlockRecord(Lineage.init, game.time, cell, tag));
    relay(game, hung);
}

void cutBranched(ref Game game, ref Inventory into, ref const BranchedCell at, ChunkId chunk, uint cell, Material broken) {
    harvest(game, into, LivingGenes(branchedGenesOf(game, at.organism), Time(0), broken, Ripeness.wild, branchedHeftOf(game, at.organism)), chunk, cell);
    game.world.graph.edits.unrecord(chunk, cell);
    game.world.graph.edits.keepRecord(chunk, BlockRecord(Lineage.init, game.time, cell, CUT_RECORD));
    layBranched(game, at.organism);
}

Lineage branchedGenesOf(ref Game game, ref const Branched organism) {
    BlockRecord* record = game.world.graph.edits.recordAt(organism.chunk, organism.cell);
    if (record !is null && record.tag == PLANTED_RECORD) {
        return record.lineage;
    } else {
        return wildGenesAt(game, organism.chunk, organism.cell, organism.species);
    }
}

Heft branchedHeftOf(ref Game game, ref const Branched organism) {
    BlockRecord* record = game.world.graph.edits.recordAt(organism.chunk, organism.cell);
    if (record !is null && record.tag == PLANTED_RECORD) {
        return record.bred;
    } else {
        return heftAt(game, organism.chunk, organism.cell);
    }
}

uint cellOfPlacement(ref const Game game, Placement at) {
    return cast(uint) cellIndex(game.world.graph.layout.dimension, at.coords.x, at.coords.y, at.coords.z);
}

Lineage strandGenesOf(ref Game game, ref const StrandRoot root) {
    uint cell = cellOfPlacement(game, root.at);
    BlockRecord* record = game.world.graph.edits.recordAt(root.at.chunk, cell);
    if (record !is null && record.tag == PLANTED_RECORD) {
        return record.lineage;
    } else {
        return wildGenesAt(game, root.at.chunk, cell, root.species);
    }
}

Heft strandHeftOf(ref Game game, ref const StrandRoot root) {
    uint cell = cellOfPlacement(game, root.at);
    BlockRecord* record = game.world.graph.edits.recordAt(root.at.chunk, cell);
    if (record !is null && record.tag == PLANTED_RECORD) {
        return record.bred;
    } else {
        return heftAt(game, root.at.chunk, cell);
    }
}

float growthPaceAt(ref const Game game, ChunkId chunk, uint cell) {
    return paceAt(game, blockPosition(game, chunk, cell));
}

Heft heftAt(ref Game game, ChunkId chunk, uint cell) {
    Position at = Position(chunk.node, Motion!float.shiftTo(game.blockCenter(chunk, cell)));
    return Heft.of(game.world.graph.ensureGravityAt(at).strength);
}

bool isFittedTo(Heft bred, Heft here) {
    int apart = cast(int) bred.tenths - here.tenths;
    return apart >= -MOST_TENTHS_APART && apart <= MOST_TENTHS_APART;
}

void harvest(ref Game game, ref Inventory into, LivingGenes genes, ChunkId chunk, uint cell) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    const(char)[] name = materialName(genes.species, storage[]);
    uint slot = game.world.graph.slotOf(chunk.node).value;
    uint count = 1;
    final switch (genes.growth) {
        case Ripeness.wild:
            break;
        case Ripeness.growing:
            game.write(Told.unripeHarvest, printed(buffer[], "the %.*s was not ripe: only the plant back", cast(int) name.length, name.ptr));
            break;
        case Ripeness.ripe:
            if (marksGivenAt(game, blockPosition(game, chunk, cell)).has(Mark.grown) && !isRipened(game, genes.genes)) {
                pharma(game).ripened.append(genes.genes);
            }
            if (isFittedTo(genes.bred, heftAt(game, chunk, cell))) {
                count += cast(uint) roundf(MOST_EXTRA_YIELD * expressionIn(genes.species, game.world.graph.stateAt(slot).climate.climate()));
                game.write(Told.harvested, printed(buffer[], "the ripe %.*s gave %.0f", cast(int) name.length, name.ptr, cast(double) count));
            } else {
                game.write(Told.unfitHarvest, printed(buffer[], "the %.*s was bred for %.1f g and set nothing here: only the plant back", cast(int) name.length, name.ptr, cast(double)(genes.bred.tenths / TENTHS)));
            }
            break;
    }
    game.storeInto(into, Stack.ofLiving(itemOf(genes.species), count, genes.genes, genes.bred));
}

Maybe!LivingGenes livingGenesAt(ref Game game, ChunkId chunk, uint cell, Material species) {
    uint slot = game.world.graph.slotOf(chunk.node).value;
    BlockRecord* record = game.world.graph.edits.recordAt(chunk, cell);
    if (!isLiving(species) || !game.world.graph.nodeAt(slot).hasState) {
        return Maybe!LivingGenes.init;
    } else if (record !is null && record.tag == PLANTED_RECORD) {
        float pace = growthPaceAt(game, chunk, cell);
        Time left = (GROWN_SECONDS - (game.time - record.placed) * pace) / pace;
        Ripeness growth = Ripeness.growing;
        if (left <= Time(0)) {
            growth = Ripeness.ripe;
            left = Time(0);
        }
        return Maybe!LivingGenes.of(LivingGenes(record.lineage, left, species, growth, record.bred));
    } else if (record !is null && record.tag == PLACED_LIVING_RECORD) {
        return Maybe!LivingGenes.of(LivingGenes(record.lineage, Time(0), species, Ripeness.wild, record.bred));
    } else {
        Maybe!Hung hung = hungAt(game, chunk, cell, species);
        Maybe!BranchedCell branched = branchedAt(game, chunk, cell, species);
        if (hung.exists) {
            return Maybe!LivingGenes.of(LivingGenes(strandGenesOf(game, hung.value.root), Time(0), species, Ripeness.wild, strandHeftOf(game, hung.value.root)));
        } else if (branched.exists) {
            return Maybe!LivingGenes.of(LivingGenes(branchedGenesOf(game, branched.value.organism), Time(0), species, Ripeness.wild, branchedHeftOf(game, branched.value.organism)));
        } else {
            return Maybe!LivingGenes.of(LivingGenes(wildGenesAt(game, chunk, cell, species), Time(0), species, Ripeness.wild, heftAt(game, chunk, cell)));
        }
    }
}

ulong placeHashOf(ChunkId chunk, uint cell) {
    return chunk.node.spice() ^ (cast(ulong) chunk.corner << CELL_HASH_SHIFT) ^ cell;
}

Lineage wildGenesAt(ref Game game, ChunkId chunk, uint cell, Material species) {
    ulong place = placeHashOf(chunk, cell);
    Position at = blockPosition(game, chunk, cell);
    Maybe!ulong plant = grownPlantAt(game.world.graph.view, game.world.graph.slotOf(at.node).value, (at.local * Point!float.origin()).v);
    if (plant.exists) {
        place = plant.value;
    }
    Lineage genes = irradiated(speciesGenes(game.world.graph.stateAt(game.world.graph.slotOf(chunk.node).value).lineage, nameHashOf(species)), place, airAt(game, at).radiation);
    if (isPlant(species)) {
        return cellGenes(genes, place);
    } else {
        return genes;
    }
}

Maybe!LivingReading livingReadingAt(ref Game game, ChunkId chunk, uint cell, Material species) {
    Maybe!LivingGenes genes = livingGenesAt(game, chunk, cell, species);
    if (!genes.exists) {
        return Maybe!LivingReading.init;
    } else {
        Organism* body = &game.organism;
        uint slot = game.world.graph.slotOf(chunk.node).value;
        LivingReading reading;
        reading.mixture = mixtureOf(genes.value.species, genes.value.genes);
        reading.product = reading.mixture.molecules[0];
        reading.left = genes.value.left;
        reading.fit = Ratio(expressionIn(genes.value.species, game.world.graph.stateAt(slot).climate.climate()));
        reading.species = genes.value.species;
        reading.growth = genes.value.growth;
        reading.genes = genes.value.genes;
        if (hasAssay(game)) {
            reading.danger = body.dangerOf(reading.product, PLANT_DOSE);
            reading.receptors = cast(uint) lowerOf(body.receptors.length, cast(size_t) MOST_SCANNED_RECEPTORS);
        }
        foreach (index; 0 .. reading.receptors) {
            Binding binding = body.cache.bindingOf(body.receptors.ptr[index].pocket, reading.product);
            reading.affinity[index] = binding.affinity;
            float efficacy = 0;
            foreach (transducer; binding.efficacy) {
                efficacy += transducer.value;
            }
            reading.efficacy[index] = Ratio(efficacy);
        }
        return Maybe!LivingReading.of(reading);
    }
}

Position blockPosition(ref const Game game, ChunkId chunk, uint cell) {
    return Position(chunk.node, Motion!float.shiftTo(game.blockCenter(chunk, cell)));
}

Ratio mutationOddsAt(ref const Game game, Position at) {
    float odds = placeMutationAt(game, at).value;
    if (game.inventory.countOf(mutagenItem) > 0) {
        odds += MUTAGEN_BREEDING_MUTATION;
    }
    return Ratio(odds);
}

Ratio placeMutationAt(ref const Game game, Position at) {
    uint slot = game.world.graph.slotOf(at.node).value;
    float odds = BASE_BREEDING_MUTATION + RADIATION_BREEDING_MUTATION * airAt(game, at).radiation;
    if (game.world.graph.nodeAt(slot).hasState) {
        odds += ASH_BREEDING_MUTATION * airOf(game.world.graph.stateAt(slot).climate.climate()).fractions[ASH_GAS].value;
    }
    return Ratio(odds);
}

struct Dying {
    ChunkId chunk;
    uint cell;
    Lineage genes;
    Heft bred;
    Time died;
    Material species;
}

bool isLoadedChunk(ref const Game game, ChunkId chunk) {
    MaybeIndex!uint slot = game.world.graph.slotOf(chunk.node);
    return slot.exists && game.world.graph.chunks.at(ChunkSlot(slot.value, chunk.corner)).state == ChunkState.populated;
}

void spreadLife(ref Game game, Time dt) {
    Pharma* own = &pharma(game);
    own.spreadOwed = own.spreadOwed + dt;
    if (own.spreadOwed >= SPREAD_EVERY) {
        own.spreadOwed = Time(0);
        Array!Dying dying;
        foreach (ref const chunk, ref edits; game.world.graph.edits.chunks) {
            if (isLoadedChunk(game, chunk)) {
                foreach (ref record; edits.records.slice()) {
                    Maybe!Material species = game.materialAt(chunk, record.cell);
                    if (record.tag == PLANTED_RECORD && species.exists && isPlant(species.value)) {
                        float pace = growthPaceAt(game, chunk, record.cell);
                        if ((game.time - record.placed) * pace >= lifeTimeOf(species.value)) {
                            dying.append(Dying(chunk, record.cell, record.lineage, record.bred, record.placed + lifeTimeOf(species.value) / pace, species.value));
                        }
                    }
                }
            }
        }
        foreach (ref ended; dying.slice()) {
            Maybe!Hung hung = hungAt(game, ended.chunk, ended.cell, ended.species);
            if (hung.exists) {
                layStrand(game, hung.value.root);
            }
            game.world.graph.edits.dropRecord(ended.chunk, ended.cell);
            game.world.setVoxel(ended.chunk, coordsOfBlock(game, BlockSpot(ended.chunk, ended.cell)), Material.none);
            sow(game, ended);
        }
        dying.release();
    }
}

Maybe!Direction supportOf(ref const Game game, Placement at) {
    foreach (direction; DIRECTIONS) {
        Maybe!Held beside = game.heldBeside(at, direction);
        if (beside.exists && plainSolid.has(beside.value.material)) {
            return Maybe!Direction.of(direction);
        }
    }
    return Maybe!Direction.init;
}

Direction opposite(Direction direction) {
    size_t index = 0;
    while (DIRECTIONS[index].axis != direction.axis || DIRECTIONS[index].sign == direction.sign) {
        index += 1;
    }
    return DIRECTIONS[index];
}

bool isEmptyAt(Maybe!Held held) {
    return held.exists && held.value.material == Material.none;
}

bool isGroundAt(Maybe!Held held, Material species) {
    return held.exists && isGroundForPlant(species, held.value.material);
}

void addSeedbed(ref const Game game, ref Array!Placement beds, Placement at, Direction down, Material species) {
    if (isGroundAt(game.heldBeside(at, down), species)) {
        beds.append(at);
    }
}

void gatherSeedbeds(ref const Game game, Placement from, Direction down, Material species, ref Array!Placement beds) {
    addSeedbed(game, beds, from, down, species);
    foreach (side; DIRECTIONS) {
        if (side.axis != down.axis) {
            Maybe!Held beside = game.heldBeside(from, side);
            if (isEmptyAt(beside)) {
                Maybe!Held below = game.heldBeside(beside.value.at, down);
                if (isGroundAt(below, species)) {
                    beds.append(beside.value.at);
                } else if (isEmptyAt(below)) {
                    addSeedbed(game, beds, below.value.at, down, species);
                }
            } else if (isGroundAt(beside, species)) {
                Maybe!Held above = game.heldBeside(beside.value.at, opposite(down));
                if (isEmptyAt(above)) {
                    beds.append(above.value.at);
                }
            }
        }
    }
}

Maybe!Direction supportFor(ref Game game, Placement at, Material species) {
    if (!isHanging(species)) {
        return supportOf(game, at);
    } else {
        NodeGrounds known;
        Maybe!int rising = risingAt(game, known, at);
        if (rising.exists && isGroundAt(game.heldBeside(at, upOfRising(rising.value)), species)) {
            return Maybe!Direction.of(upOfRising(rising.value));
        } else {
            return Maybe!Direction.init;
        }
    }
}

void sow(ref Game game, ref const Dying ended) {
    Placement from = Placement(ended.chunk, coordsOfBlock(game, BlockSpot(ended.chunk, ended.cell)));
    Maybe!Direction down = supportFor(game, from, ended.species);
    if (down.exists) {
        Array!Placement beds;
        gatherSeedbeds(game, from, down.value, ended.species, beds);
        SplitMix draws = SplitMix(ended.genes.seeds[0] ^ cast(ulong)(ended.died.value * MILLISECONDS_PER_SECOND) ^ SOWING_SALT);
        uint slot = game.world.graph.slotOf(ended.chunk.node).value;
        float fit = expressionIn(ended.species, game.world.graph.stateAt(slot).climate.climate());
        uint seeds = 1;
        if (unitOf(draws.next()) < fit) {
            seeds += 1;
        }
        Position at = blockPosition(game, ended.chunk, ended.cell);
        float odds = placeMutationAt(game, at).value;
        ubyte dimension = game.world.graph.layout.dimension;
        while (seeds > 0 && beds.length > 0) {
            size_t pick = cast(size_t)(draws.next() % beds.length);
            Placement bed = beds.ptr[pick];
            beds.ptr[pick] = beds.ptr[beds.length - 1];
            beds.length -= 1;
            Lineage child = crossed(ended.genes, ended.genes, draws.next(), odds);
            uint cell = cast(uint) cellIndex(dimension, bed.coords.x, bed.coords.y, bed.coords.z);
            if (game.world.setVoxel(bed.chunk, bed.coords, ended.species)) {
                game.world.graph.edits.keepRecord(bed.chunk, BlockRecord(child, ended.died, cell, PLANTED_RECORD, ended.bred));
            }
            seeds -= 1;
        }
        beds.release();
    }
}

Ratio[GAS_COUNT] gatheredBy(ref const Game game, ref const BlockRecord record, uint slot) {
    Ratio[GAS_COUNT] gathered;
    if (game.world.graph.nodeAt(slot).hasState) {
        float elapsed = lowerOf((game.time - record.placed).value, MOST_COLLECTED_SECONDS.value);
        AirMix air = airOf(game.world.graph.stateAt(slot).climate.climate());
        float gain = sealedGainAt(game.world.graph, slot).value;
        foreach (gas; 0 .. GAS_COUNT) {
            gathered[gas] = Ratio(air.fractions[gas].value * COLLECTION_RATE.value * elapsed * gain);
        }
    }
    return gathered;
}

Ratio sealedGainAt(ref const Graph graph, uint slot) {
    Plane nearest = graph.stateAt(slot).surface;
    Fill fill = graph.horospheres.fillOf(ROOT);
    if (graph.horospheres.hasHorospheresAt(slot)) {
        foreach (near; graph.horospheres.horospheresAt(slot)) {
            if (!graph.horospheres.isUpright(near.horosphere) && fabsf(near.plane.height) < fabsf(nearest.height)) {
                nearest = near.plane;
                fill = graph.horospheres.fillOf(near.horosphere);
            }
        }
    }
    if (fill == Fill.flat && nearest.height < -SEALED_DEPTH_EDGES * edgeLength(graph.layout).value) {
        return SEALED_GAIN;
    } else {
        return Ratio(1);
    }
}

void aim(ref Game game, ref const GraphCastHit hit, Material target) {
    Pharma* own = &pharma(game);
    Cell coords = hit.voxelCoords;
    uint cell = cast(uint) cellIndex(game.world.graph.layout.dimension, coords.x, coords.y, coords.z);
    uint slot = game.world.graph.slotOf(hit.chunk.node).value;
    BlockRecord* record = game.world.graph.edits.recordAt(hit.chunk, cell);
    Maybe!LivingReading reading = livingReadingAt(game, hit.chunk, cell, target);
    if (reading.exists) {
        own.living = reading.value;
        own.sight = Sight.living;
    } else if (target == collectorBlock && record !is null) {
        own.gathered = gatheredBy(game, *record, slot);
        own.sight = Sight.collector;
        game.aim.kind = AimKind.usable;
    } else if (target == benchBlock) {
        own.mutation = mutationOddsAt(game, blockPosition(game, hit.chunk, cell));
        own.sight = Sight.bench;
        game.aim.kind = AimKind.usable;
    }
}

uint strainPick(uint slot, uint run) {
    return slot * MOST_STRAINS + run;
}

uint slotOfPick(uint pick) {
    return pick / MOST_STRAINS;
}

uint runOfPick(uint pick) {
    return pick % MOST_STRAINS;
}

bool isBreedable(ref const Game game, uint pick) {
    if (slotOfPick(pick) >= SLOT_COUNT) {
        return false;
    } else {
        Stack stack = game.inventory.slots[slotOfPick(pick)];
        return !stack.isEmpty && isPlantItem(stack.item) && runOfPick(pick) < stack.strainCount;
    }
}

bool isChosenBreedable(ref const Game game, uint index) {
    return game.chosen[index].exists && isBreedable(game, game.chosen[index].value);
}

void chooseFirstPlants(ref Game game) {
    Pharma* own = &pharma(game);
    own.chosen[] = MaybeIndex!uint.init;
    uint marked = 0;
    foreach (pick; 0 .. SLOT_COUNT * MOST_STRAINS) {
        if (marked < CHOSEN_PLANTS && isBreedable(game, pick)) {
            own.chosen[marked] = MaybeIndex!uint.of(pick);
            marked += 1;
        }
    }
}

Lineage genesOfPick(ref const Game game, uint pick) {
    return game.inventory.slots[slotOfPick(pick)].strains[runOfPick(pick)].genes;
}

void spendPick(ref Game game, uint pick) {
    Stack* stack = &game.inventory.slots[slotOfPick(pick)];
    uint strains = stack.strainCount;
    stack.takeFromRun(runOfPick(pick), 1);
    if (stack.strainCount != strains) {
        chooseFirstPlants(game);
    }
}

void choose(ref Game game, uint pick) {
    Pharma* own = &pharma(game);
    MaybeIndex!uint picked = MaybeIndex!uint.of(pick);
    if (isBreedable(game, pick)) {
        if (own.chosen[0] == picked) {
            own.chosen[0] = own.chosen[1];
            own.chosen[1] = MaybeIndex!uint.init;
        } else if (own.chosen[1] == picked) {
            own.chosen[1] = MaybeIndex!uint.init;
        } else if (!own.chosen[0].exists) {
            own.chosen[0] = picked;
        } else {
            own.chosen[1] = picked;
        }
    }
}

void chooseCompound(ref Game game, uint index) {
    Pharma* own = &pharma(game);
    if (index < own.compounds.length) {
        own.chosenCompound = MaybeIndex!uint.of(index);
    }
}

bool crossChosen(ref Game game) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    char[NAME_CAPACITY] itemStorage;
    Pharma* own = &pharma(game);
    MaybeIndex!uint bench = game.world.graph.slotOf(game.machine.node);
    if (!isChosenBreedable(game, 0) || !isChosenBreedable(game, 1) || !bench.exists) {
        game.write(Told.needPlants, "mark two plants to cross");
        return false;
    } else {
        Ratio odds = mutationOddsAt(game, blockPosition(game, game.machine, game.machineCell));
        bool spent = game.inventory.spend(mutagenItem, 1);
        uint mother = own.chosen[0].value;
        Stack first = game.inventory.slots[slotOfPick(mother)];
        Lineage motherGenes = genesOfPick(game, mother);
        Lineage fatherGenes = genesOfPick(game, own.chosen[1].value);
        ulong salt = BREEDING_SALT ^ (cast(ulong)(game.time.value * MILLISECONDS_PER_SECOND) << 8) ^ first.count;
        spendPick(game, mother);
        game.store(Stack.ofLiving(first.item, 1, crossed(motherGenes, fatherGenes, salt, odds.value), heftAt(game, game.machine, game.machineCell)));
        const(char)[] name = materialName(first.item.block, storage[]);
        if (spent) {
            const(char)[] mutagen = itemName(mutagenItem, itemStorage[]);
            game.write(Told.crossedWithMutagen, printed(buffer[], "one %.*s became a cross, %.*s used, mutation %.0f%%", cast(int) name.length, name.ptr, cast(int) mutagen.length, mutagen.ptr, cast(double) odds.value * 100));
        } else {
            game.write(Told.crossed, printed(buffer[], "one %.*s became a cross, mutation %.0f%%", cast(int) name.length, name.ptr, cast(double) odds.value * 100));
        }
        return true;
    }
}

bool spliceChosen(ref Game game) {
    char[NOTE_CAPACITY] buffer;
    Pharma* own = &pharma(game);
    if (!isChosenBreedable(game, 0)) {
        game.write(Told.noPlant, "mark a plant first");
        return false;
    } else if (own.organism.genome.count == MOST_GENES) {
        game.write(Told.genomeFull, "your genome is full");
        return false;
    } else {
        Lineage source = genesOfPick(game, own.chosen[0].value);
        spendPick(game, own.chosen[0].value);
        Genome genome = own.organism.genome;
        Enzyme enzyme = enzymeFromSeed(source.seeds[FIRST_ENZYME_GENE]);
        genome.add(enzymeGene(enzyme, Ratio(1)));
        string operation = ENUM_NAMES!Operation[enzyme.operation];
        game.write(Told.spliced, printed(buffer[], "spliced in a %.*s enzyme", cast(int) operation.length, operation.ptr));
        Body body = own.organism.body;
        Signaling signaling = own.organism.signaling;
        Ratio harm = own.organism.harm;
        Time hydrated = own.organism.hydrated;
        own.organism.release();
        own.organism = Organism.make(genome);
        own.organism.body = body;
        own.organism.signaling = signaling;
        own.organism.harm = harm;
        own.organism.hydrated = hydrated;
        assayAll(game);
        return true;
    }
}

bool use(ref Game game, Material target) {
    if (target == benchBlock) {
        chooseFirstPlants(game);
        game.openAdded(benchScreen);
        return true;
    } else if (target == collectorBlock) {
        game.openAdded(collectorScreen);
        return true;
    } else if (target == catalogBlock) {
        game.openAdded(catalogScreen);
        return true;
    } else {
        return false;
    }
}

bool breatheMachine(ref Game game) {
    Pharma* own = &pharma(game);
    BlockRecord* record = game.world.graph.edits.recordAt(game.machine, game.machineCell);
    MaybeIndex!uint slot = game.world.graph.slotOf(game.machine.node);
    if (record is null || !slot.exists || !game.world.graph.nodeAt(slot.value).hasState) {
        return false;
    } else {
        Ratio[GAS_COUNT] gathered = gatheredBy(game, *record, slot.value);
        foreach (gas; 0 .. GAS_COUNT) {
            own.organism.dose(Dose(GAS_MOLECULES[gas], gathered[gas], Route.inhaled));
        }
        record.placed = game.time;
        game.write(Told.breathed, "breathed in the collected air");
        return true;
    }
}

Ratio machineFilled(ref Game game) {
    BlockRecord* record = game.world.graph.edits.recordAt(game.machine, game.machineCell);
    if (record is null) {
        return Ratio(0);
    } else {
        return Ratio(lowerOf((game.time - record.placed).value, MOST_COLLECTED_SECONDS.value) / MOST_COLLECTED_SECONDS.value);
    }
}

Ratio[GAS_COUNT] machineGathered(ref Game game) {
    BlockRecord* record = game.world.graph.edits.recordAt(game.machine, game.machineCell);
    MaybeIndex!uint slot = game.world.graph.slotOf(game.machine.node);
    if (record is null || !slot.exists) {
        Ratio[GAS_COUNT] nothing;
        return nothing;
    } else {
        return gatheredBy(game, *record, slot.value);
    }
}

bool isPlainMeal(Item item) {
    return item.kind == ItemKind.block && (isDrink(item.block) || isPurge(item.block));
}

Maybe!Eating startEating(ref Game game, Stack food) {
    if (!food.isEmpty && isPlainMeal(food.item)) {
        return Maybe!Eating.of(Eating(food, Time(0), game.inventory.selected));
    } else if (food.isEmpty || !isLivingItem(food.item)) {
        game.write(Told.nothingToEat, "hold something living, water or sunlight to eat or drink it");
        return Maybe!Eating.init;
    } else if (!food.genes.exists) {
        tellNoGenes(game, food.item);
        return Maybe!Eating.init;
    } else if (!game.organism.body.hasRoomFor(productOf(food.item.block, food.genes.value))) {
        game.write(Told.bodyFull, "your body holds too many compounds; wait for some to clear");
        return Maybe!Eating.init;
    } else {
        return Maybe!Eating.of(Eating(food, Time(0), game.inventory.selected));
    }
}

void chew(ref Game game, Time dt) {
    Pharma* own = &pharma(game);
    Stack food = game.inventory.slots[game.inventory.selected];
    if (own.eating.exists && own.eating.value.slot == game.inventory.selected && !food.isEmpty && food.isSameKind(own.eating.value.food)) {
        own.eating.value.spent = own.eating.value.spent + dt;
        if (own.eating.value.spent >= EAT_TIME) {
            swallow(game, food);
            own.eating = Maybe!Eating.init;
        }
    } else if (own.bite == Bite.fresh) {
        own.eating = startEating(game, food);
    } else {
        own.eating = Maybe!Eating.init;
    }
}

void swallow(ref Game game, Stack food) {
    game.inventory.spendFrom(game.inventory.selected);
    if (isDrink(food.item.block)) {
        game.organism.drink(quenching.ptr[food.item.block.id]);
        game.write(Told.drank, "drank the water: while it lasts your body grows used to things more slowly");
    } else if (isPurge(food.item.block)) {
        game.organism.purge();
        game.write(Told.purged, "ate the sunlight: everything you had taken is gone");
    } else {
        digest(game, food);
    }
}

void digest(ref Game game, Stack food) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    char[NAME_CAPACITY] itemStorage;
    Mixture eaten = mixtureOf(food.item.block, food.genes.value);
    Molecule product = eaten.molecules[0];
    const(char)[] item = itemName(food.item, itemStorage[]);
    if (isKnownProduct(game, product)) {
        char[NOTE_CAPACITY] mixed;
        const(char)[] made = mixtureText(game, eaten, mixed[]);
        string how = ROUTE_WORDS[Route.ingested];
        game.write(Told.ate, printed(buffer[], "ate the %.*s: %.*s, %.*s", cast(int) item.length, item.ptr, cast(int) made.length, made.ptr, cast(int) how.length, how.ptr));
    } else {
        game.write(Told.ateUnknown, printed(buffer[], "ate the %.*s", cast(int) item.length, item.ptr));
    }
    foreach (index; 0 .. eaten.count) {
        game.organism.dose(Dose(eaten.molecules[index], Ratio(PLANT_DOSE.value * eaten.shares[index]), Route.ingested));
    }
}

const(char)[] mixtureText(ref const Game game, ref const Mixture mixture, char[] buffer) {
    size_t length = 0;
    foreach (index; 0 .. mixture.count) {
        char[NAME_CAPACITY] storage;
        const(char)[] name = "an unidentified compound";
        if (isKnownProduct(game, mixture.molecules[index])) {
            name = moleculeName(mixture.molecules[index], storage[]);
        }
        const(char)[] joining = "";
        if (index > 0 && index + 1 == mixture.count) {
            joining = " and ";
        } else if (index > 0) {
            joining = ", ";
        }
        length += printed(buffer[length .. $], "%.*s%.*s", cast(int) joining.length, joining.ptr, cast(int) name.length, name.ptr).length;
        if (hasAssay(game) && mixture.count > 1) {
            length += printed(buffer[length .. $], " %.0f%%", cast(double)(100 * mixture.shares[index])).length;
        }
    }
    return buffer[0 .. length];
}

struct FoundCompound {
    Molecule molecule;
    Material madeBy;
}

void addFound(ref Array!FoundCompound found, Molecule molecule, Material madeBy) {
    uint index = 0;
    while (index < found.length && found.ptr[index].molecule != molecule) {
        index += 1;
    }
    if (index == found.length) {
        found.append(FoundCompound(molecule, madeBy));
    }
}

void gatherCompounds(ref const Game game, ref Array!FoundCompound found) {
    foreach (ref compound; pharma(game).compounds.slice()) {
        addFound(found, compound.molecule, Material.none);
    }
    foreach (gas; 0 .. GAS_COUNT) {
        addFound(found, GAS_MOLECULES[gas], Material.none);
    }
    MaybeIndex!uint slot = game.world.graph.slotOf(game.characterState.position.node);
    if (slot.exists && game.world.graph.nodeAt(slot.value).hasState) {
        Lineage here = game.world.graph.stateAt(slot.value).lineage;
        foreach (id; 1 .. materialCount()) {
            Material species = Material(cast(ubyte) id);
            if (isLiving(species)) {
                Mixture made = mixtureOf(species, speciesGenes(here, nameHashOf(species)));
                foreach (index; 0 .. made.count) {
                    addFound(found, made.molecules[index], species);
                }
            }
        }
    }
}

const(char)[] searchedText(ref const Game game) {
    if (game.naming.exists && game.naming.value.owner == NameOwner.search) {
        return game.naming.value.text.slice();
    } else {
        return game.search.slice();
    }
}

char lowered(char letter) {
    if (letter >= 'A' && letter <= 'Z') {
        return cast(char)(letter - 'A' + 'a');
    } else {
        return letter;
    }
}

bool isWithinText(const(char)[] wanted, const(char)[] text) {
    size_t start = 0;
    bool found = wanted.length == 0;
    while (!found && start + wanted.length <= text.length) {
        size_t matched = 0;
        while (matched < wanted.length && lowered(wanted[matched]) == lowered(text[start + matched])) {
            matched += 1;
        }
        found = matched == wanted.length;
        start += 1;
    }
    return found;
}

bool isShapeWithin(Molecule shape, Molecule molecule) {
    uint cell = 0;
    while (cell < GRID_CELLS && !(shape.fragmentAt(cell).isPresent && !molecule.fragmentAt(cell).isPresent)) {
        cell += 1;
    }
    return cell == GRID_CELLS;
}

bool holdsShape(Molecule molecule, Molecule shape) {
    uint rotation = 0;
    while (rotation < ROTATION_COUNT && !isShapeWithin(rotated(shape, rotation), molecule)) {
        rotation += 1;
    }
    return rotation < ROTATION_COUNT;
}

bool isFoundBy(ref const Game game, Molecule molecule) {
    char[NAME_CAPACITY] storage;
    bool shaped = true;
    final switch (pharma(game).shape) {
        case ShapeFilter.any:
            break;
        case ShapeFilter.drawn:
            shaped = holdsShape(molecule, pharma(game).catalog.molecule);
            break;
    }
    return shaped && isWithinText(searchedText(game), moleculeName(molecule, storage[]));
}

void startSearch(ref Game game, uint index) {
    game.startNaming(NameOwner.search, 0, game.search);
}

void toggleShape(ref Game game, uint index) {
    final switch (pharma(game).shape) {
        case ShapeFilter.any:
            pharma(game).shape = ShapeFilter.drawn;
            break;
        case ShapeFilter.drawn:
            pharma(game).shape = ShapeFilter.any;
            break;
    }
}

void takeFound(ref Game game, uint index) {
    Array!FoundCompound found;
    gatherCompounds(game, found);
    if (index < found.length && game.rules == Rules.creative) {
        keepCompound(game, found.ptr[index].molecule, 0, FOUND_DOSES);
    }
    found.release();
}

Ratio eatingShare(ref const Game game) {
    const(Pharma)* own = &pharma(game);
    if (!own.eating.exists) {
        return Ratio(0);
    } else {
        return Ratio(lowerOf((own.eating.value.spent / EAT_TIME).value, 1.0f));
    }
}

void placed(ref Game game, ChunkId chunk, uint cell, Stack stack) {
    Material block = stack.item.block;
    if (block == collectorBlock) {
        game.world.graph.edits.keepRecord(chunk, BlockRecord(Lineage.init, game.time, cell, COLLECTOR_RECORD));
    } else if (isLiving(block)) {
        placeLiving(game, chunk, cell, stack);
    } else if (stack.item.kind == ItemKind.block && isDrip(block)) {
        keepDrip(game, BlockSpot(chunk, cell));
    }
}

void placeLiving(ref Game game, ChunkId chunk, uint cell, Stack stack) {
    char[NOTE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    Material block = stack.item.block;
    const(char)[] name = materialName(block, storage[]);
    Lineage genes = wildGenesAt(game, chunk, cell, block);
    Heft bred = heftAt(game, chunk, cell);
    if (stack.genes.exists) {
        genes = stack.genes.value;
        bred = stack.bred;
    }
    double ripening = (GROWN_SECONDS / growthPaceAt(game, chunk, cell)).value;
    Maybe!Material rooting = branchingPlantOf(block);
    if (rooting.exists && rooting.value != block) {
        plantBud(game, chunk, cell, genes, bred, rooting.value, name, ripening);
    } else if (isPlant(block) && stack.genes.exists) {
        game.world.graph.edits.keepRecord(chunk, BlockRecord(genes, game.time, cell, PLANTED_RECORD, bred));
        game.write(Told.planted, printed(buffer[], "planted a %.*s, ripe in %.0fs", cast(int) name.length, name.ptr, ripening));
    } else if (isPlant(block)) {
        game.world.graph.edits.keepRecord(chunk, BlockRecord(genes, game.time, cell, PLANTED_RECORD, bred));
        game.write(Told.plantedWild, printed(buffer[], "planted a %.*s with no genes of its own; it took this place's, ripe in %.0fs", cast(int) name.length, name.ptr, ripening));
    } else {
        game.world.graph.edits.keepRecord(chunk, BlockRecord(genes, game.time, cell, PLACED_LIVING_RECORD, bred));
    }
}

void plantBud(ref Game game, ChunkId chunk, uint cell, Lineage genes, Heft bred, Material species, const(char)[] name, double ripening) {
    char[NOTE_CAPACITY] buffer;
    Placement at = Placement(chunk, coordsOfBlock(game, BlockSpot(chunk, cell)));
    NodeGrounds known;
    Maybe!int rising = risingAt(game, known, at);
    if (rising.exists && isGroundAt(game.heldBeside(at, downOfRising(rising.value)), species) && game.world.setVoxel(chunk, at.coords, species)) {
        game.world.graph.edits.keepRecord(chunk, BlockRecord(genes, game.time, cell, PLANTED_RECORD, bred));
        game.write(Told.rooted, printed(buffer[], "the %.*s took root: its stalk stands with a bud in %.0fs", cast(int) name.length, name.ptr, ripening));
    } else {
        game.world.graph.edits.keepRecord(chunk, BlockRecord(genes, game.time, cell, PLACED_LIVING_RECORD, bred));
        game.write(Told.unrooted, printed(buffer[], "the %.*s takes root only standing on the rock its kind grows on", cast(int) name.length, name.ptr));
    }
}

__gshared Array!float fumes;
__gshared Array!float quenching;

void buildFumes(ref ContentGraph graph) {
    fumes.clear();
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            fumes.append(cast(float) graph.number(ContentRef(node, Holder.node), "fumes"));
        }
    }
}

void buildDrinks(ref ContentGraph graph) {
    quenching.clear();
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            quenching.append(cast(float) graph.number(ContentRef(node, Holder.node), "quench"));
        }
    }
}

float fumesUnderfoot(ref const Game game) {
    if (!game.characterState.isOnGround()) {
        return 0;
    } else {
        Position at = game.characterState.position;
        Vec3!float down = game.characterState.up.scaled(-(game.character.halfHeight.value + game.blockLength().value / 2));
        Maybe!BlockSpot spot = spotAt(game, Position(at.node, at.local * Motion!float.shift(down)));
        if (!spot.exists) {
            return 0;
        } else {
            Maybe!Material under = game.materialAt(spot.value.chunk, spot.value.cell);
            if (under.exists) {
                return fumes.ptr[under.value.id];
            } else {
                return 0;
            }
        }
    }
}

void breatheVapor(ref Game game, float carried, Time dt) {
    float vapor = carried + fumesUnderfoot(game);
    if (vapor > 0 && breathedVapor.exists) {
        organism(game).dose(Dose(breathedVapor.value, Ratio(vapor * dt.value), Route.inhaled));
    }
}

immutable Extension EXTENSION = Extension(&attach, &detach, &startOver, &step, &feel, &broke, &placed, &use, &aim, &upgraded, &taped, &dosing);

void toggleBody(ref Game game) {
    toggleLinked(game, bodyScreen);
}

void toggleReceptors(ref Game game, uint index) {
    final switch (pharma(game).receptorsShown) {
        case ReceptorsShown.working:
            pharma(game).receptorsShown = ReceptorsShown.all;
            break;
        case ReceptorsShown.all:
            pharma(game).receptorsShown = ReceptorsShown.working;
            break;
    }
}

immutable Extra EAT = Extra("eat", ActionInfo("eat or drink what you hold (hold)", "f", Rules.survival), &bite, &letGo);
immutable Extra DOSE = Extra("dose", ActionInfo("take a test dose", "o", Rules.creative), &doseNext, null);
immutable Extra BODY = Extra("body", ActionInfo("your body and compounds", "x", Rules.survival), &toggleBody, null);
