module plugins.pharmacology.saved;

import base.array : Array;
import base.readiness : Readiness;
import base.units : Ratio, Time;
import common.worldgen.lineage : Lineage;
import plugins.crafting.crafting : Step, Taken;
import plugins.crafting.inventory : Stack;
import plugins.game.crafts : CraftKind, Crafting, requeue;
import plugins.game.game : Game;
import plugins.game.save : Reader, Remap, Section, Writer, putName, takeAll, takeName;
import plugins.pharmacology.compounds : SYNTHESIS, assayAll;
import plugins.pharmacology.drips : Drip;
import plugins.pharmacology.genome : Genome;
import plugins.pharmacology.kinetics : Body;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.organism : Organism;
import plugins.pharmacology.signaling : Signaling;
import plugins.pharmacology.state : Compound, Pharma, pharma, pharmacy;
import plugins.pharmacology.synthesis : SynthesisRule;

enum string SECTION_NAME = "pharmacology";

struct SavedSynthesis {
    Stack held;
    ulong[2] payload;
    Time left;
    uint order;
    Readiness started;
}

void write(ref const Game game, ref Writer writer) {
    const(Pharma)* own = &pharma(game);
    uint count = cast(uint) own.compounds.length;
    writer.put(count);
    writer.putAll(own.compounds.slice());
    writer.put(own.organism.genome);
    uint inBody = own.organism.body.count;
    writer.put(inBody);
    writer.putAll(own.organism.body.species.slice());
    writer.put(own.organism.signaling);
    writer.put(own.organism.harm);
    writer.put(own.organism.hydrated);
    uint held = cast(uint) own.organism.reserve.length;
    writer.put(held);
    writer.putAll(own.organism.reserve.slice());
    uint queued = 0;
    foreach (ref crafting; game.crafts.slice()) {
        if (crafting.work is &SYNTHESIS) {
            queued += 1;
        }
    }
    writer.put(queued);
    foreach (ref crafting; game.crafts.slice()) {
        if (crafting.work is &SYNTHESIS) {
            SavedSynthesis saved = SavedSynthesis(crafting.held, crafting.payload, crafting.left, crafting.order, crafting.started);
            writer.put(saved);
            writer.putName(game.pharmacy.syntheses.rules.ptr[crafting.index].name);
        }
    }
    writer.put(own.catalog.molecule);
    uint lasting = cast(uint) own.organism.lasting.length;
    writer.put(lasting);
    writer.putAll(own.organism.lasting.slice());
    uint drips = cast(uint) own.drips.length;
    writer.put(drips);
    writer.putAll(own.drips.slice());
    writer.put(own.settled);
    uint ripened = cast(uint) own.ripened.length;
    writer.put(ripened);
    writer.putAll(own.ripened.slice());
}

void read(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Pharma* own = &pharma(game);
    Reader reader = Reader(bytes);
    Array!Compound held;
    Genome genome;
    Body body;
    Signaling signaling;
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        Compound compound;
        whole = reader.take(compound);
        held.append(compound);
        taken += 1;
    }
    Ratio harm;
    Time hydrated;
    uint receptors;
    uint inBody;
    if (whole && reader.take(genome) && reader.take(inBody) && reader.takeAll(inBody, body.species) && reader.take(signaling) && reader.take(harm) && reader.take(hydrated) && reader.take(receptors)) {
        own.organism.release();
        own.organism = Organism.make(genome, game.pharmacy.starter.vital);
        own.organism.body = body;
        own.organism.signaling = signaling;
        own.organism.harm = harm;
        own.organism.hydrated = hydrated;
        uint index = 0;
        Ratio left;
        while (index < receptors && reader.take(left)) {
            if (index < own.organism.reserve.length) {
                own.organism.reserve.ptr[index] = left;
            }
            index += 1;
        }
        own.compounds.clear();
        own.compounds.appendAll(held.slice());
        assayAll(game);
        Molecule desk;
        if (readQueued(game, reader, remap) && reader.take(desk)) {
            own.catalog.molecule = desk;
            readLasting(*own, reader);
        }
    } else {
        body.release();
    }
    held.release();
}

void readLasting(ref Pharma own, ref Reader reader) {
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        Ratio kept;
        whole = reader.take(kept);
        if (whole && taken < own.organism.lasting.length) {
            own.organism.lasting.ptr[taken] = kept;
        }
        taken += 1;
    }
    uint drips;
    whole = whole && reader.take(drips);
    own.drips.clear();
    taken = 0;
    while (whole && taken < drips) {
        Drip drip;
        whole = reader.take(drip);
        if (whole) {
            own.drips.append(drip);
        }
        taken += 1;
    }
    float settled;
    uint ripened;
    whole = whole && reader.take(settled) && reader.take(ripened);
    own.ripened.clear();
    if (whole) {
        own.settled = settled;
    }
    taken = 0;
    while (whole && taken < ripened) {
        Lineage genes;
        whole = reader.take(genes);
        if (whole) {
            own.ripened.append(genes);
        }
        taken += 1;
    }
}

bool readQueued(ref Game game, ref Reader reader, ref const Remap remap) {
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        SavedSynthesis saved;
        const(char)[] name;
        whole = reader.take(saved) && reader.takeName(name);
        if (whole) {
            restoreSynthesis(game, saved, name, remap);
        }
        taken += 1;
    }
    return whole;
}

void restoreSynthesis(ref Game game, ref const SavedSynthesis saved, const(char)[] name, ref const Remap remap) {
    Stack held = remap.stack(saved.held);
    const(SynthesisRule)[] rules = game.pharmacy.syntheses.rules.slice();
    uint index = 0;
    while (index < rules.length && rules[index].name != name) {
        index += 1;
    }
    if (index < rules.length) {
        game.requeue(Crafting(Taken.init, saved.left, index, CraftKind.work, saved.started, 0, Step.last, &SYNTHESIS, saved.payload, held, saved.order));
    } else if (!held.isEmpty) {
        game.store(held);
    }
}

immutable Section SECTION = Section(SECTION_NAME, &write, &read);
