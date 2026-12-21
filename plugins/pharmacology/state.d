module plugins.pharmacology.state;

import base.array : Array;
import base.hashmap : HashMap;
import base.maybe : Maybe, MaybeIndex;
import base.readiness : Readiness;
import base.units : Ratio, Time;
import common.node : ChunkId;
import common.worldgen.lineage : Lineage;
import contract.flags : Flags;
import contract.material : Material;
import plugins.crafting.inventory : Stack;
import plugins.game.air : airAround;
import plugins.game.bindings : Rules;
import plugins.game.game : Game;
import plugins.pharmacology.air : GAS_COUNT;
import plugins.pharmacology.drips : Drip;
import plugins.pharmacology.cycles : WildChunk;
import plugins.pharmacology.drives : exhaledAt;
import plugins.pharmacology.grounds : CompoundMark;
import plugins.pharmacology.machines : grantsAssay;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.organism : Organism;
import plugins.pharmacology.player : EXTENSION;
import plugins.pharmacology.signaling : SIGNAL_COUNT;
import plugins.pharmacology.tables : PharmacologyTables;
import plugins.pharmacology.wild : Mixture;

enum uint MOST_SCANNED_RECEPTORS = 45;
enum uint CHOSEN_PLANTS = 2;
enum size_t NAME_CAPACITY = 32;
enum uint HISTORY_SAMPLES = 240;
enum Time HISTORY_EVERY = Time(0.25f);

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
    Flags!CompoundMark marks;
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

ref inout(Pharma) pharma(ref inout Game game) {
    return *cast(inout(Pharma)*) game.guests[game.guestOf(&EXTENSION)];
}

ref const(PharmacologyTables) pharmacy(ref const Game game) {
    return *cast(const(PharmacologyTables)*) game.guestTables[game.guestOf(&EXTENSION)];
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

bool hasAssay(ref const Game game) {
    return game.rules == Rules.creative || game.pharmacy.machines.grantsAssay(game.inventory);
}

bool isRipened(ref const Game game, Lineage genes) {
    const(Pharma)* own = &pharma(game);
    size_t index = 0;
    while (index < own.ripened.length && own.ripened.ptr[index] != genes) {
        index += 1;
    }
    return index < own.ripened.length;
}

float exhaledFrom(ref const Game game, float blocksAway) {
    const(Organism)* body = &pharma(game).organism;
    return game.pharmacy.drives.exhaledAt(body.receptors.slice(), body.activity.slice(), blocksAway);
}

float catalysisAround(ref const Game game) {
    return airAround(game).catalysis + exhaledFrom(game, 0);
}
