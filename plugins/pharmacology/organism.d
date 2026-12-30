module plugins.pharmacology.organism;

import core.stdc.math : expf, fabsf;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : clamped, higherOf, lowerOf;
import base.units : Rate, Ratio, Time;
import plugins.pharmacology.genome : GeneKind, Genome, Receptor, assembleReceptors, enzymeGene, enzymesOf, halfOf, receptorGene;
import plugins.pharmacology.kinetics : Body, Route, Species;
import plugins.pharmacology.metabolism : Enzyme, MotifCell, Operation, Presence, ProductCache, SITE_CELL, metabolize, productOf;
import plugins.pharmacology.molecule : Fragment, GRID_CELLS, Molecule, Property, withFragment;
import plugins.pharmacology.occupancy : occupanciesOf;
import plugins.pharmacology.pocket : Binding, BindingCache, EFFICACY_LIMIT, HALF_CELLS, HalfPocket, Pocket, PocketCell, PocketKind, TRANSDUCER_COUNT, bindingOf, joined;
import plugins.pharmacology.signaling : Signaling;

enum Time BIOLOGY_TICK = Time(0.05f);
enum Rate REWRITE_RATE = Rate(0.1f);
enum Rate WEAR_RATE = Rate(0.08f);
enum Rate RECOVERY_RATE = Rate(1.0f / 240);
enum Rate LASTING_RATE = Rate(0.02f);
enum Rate LASTING_FADE = Rate(1.0f / 600);
enum Ratio MOST_LASTING = Ratio(0.5f);
enum Ratio HEAVY_USE_BELOW = Ratio(0.5f);
enum uint KEY_PASSES = 3;
enum uint KEY_CHOICES = 9;
enum ubyte BULKY = 1 << Property.bulky;
enum ubyte CHARGED = 1 << Property.charged;
enum ubyte POLAR = 1 << Property.polar;
enum ubyte ALL_PROPERTIES = BULKY | CHARGED | POLAR;

enum PocketCell WALL = PocketCell(PocketKind.wall, 0, 0, 0);
enum PocketCell BRAKE = PocketCell(PocketKind.brake, 0, 0, 0);

PocketCell open(ubyte wanted) {
    return PocketCell(PocketKind.open, wanted, ALL_PROPERTIES, 0);
}

PocketCell trigger(ubyte transducer) {
    return PocketCell(PocketKind.trigger, 0, 0, transducer);
}

Enzyme enzymeAt(Operation operation, ubyte wanted) {
    Enzyme enzyme;
    enzyme.operation = operation;
    enzyme.motif[SITE_CELL] = MotifCell(wanted, ALL_PROPERTIES, Presence.filled);
    return enzyme;
}

enum ReceptorHalf : ubyte {
    a,
    b,
    c,
    d,
    e,
    f,
    g,
    h,
    i,
}

struct StarterHalf {
    HalfPocket pocket;
    float expression = 1;
}

immutable StarterHalf[ReceptorHalf.max + 1] STARTER_HALVES = [
    ReceptorHalf.a: StarterHalf(HalfPocket([WALL, open(POLAR), WALL, trigger(0), open(BULKY), trigger(0), WALL, open(CHARGED), WALL, open(POLAR), WALL, trigger(0), WALL]), 1),
    ReceptorHalf.b: StarterHalf(HalfPocket([WALL, open(CHARGED), WALL, trigger(1), open(POLAR | BULKY), trigger(1), WALL, open(BULKY), WALL, WALL, open(CHARGED), WALL, trigger(1)]), 1),
    ReceptorHalf.c: StarterHalf(HalfPocket([WALL, open(BULKY | CHARGED), WALL, BRAKE, open(POLAR), WALL, WALL, open(BULKY), WALL, open(CHARGED), WALL, WALL, BRAKE]), 0.5f),
    ReceptorHalf.d: StarterHalf(HalfPocket([WALL, open(POLAR | CHARGED), WALL, trigger(1), open(BULKY), WALL, WALL, open(POLAR), WALL, trigger(0), open(CHARGED), WALL, WALL]), 0.5f),
    ReceptorHalf.e: StarterHalf(HalfPocket([WALL, WALL, open(BULKY), trigger(0), open(CHARGED | POLAR), WALL, open(BULKY), WALL, trigger(1), WALL, open(POLAR), WALL, WALL]), 0.5f),
    ReceptorHalf.f: StarterHalf(HalfPocket([open(CHARGED), WALL, WALL, trigger(1), open(BULKY | POLAR), WALL, WALL, open(CHARGED), WALL, WALL, trigger(0), open(BULKY), WALL]), 0.5f),
    ReceptorHalf.g: StarterHalf(HalfPocket([WALL, open(POLAR | BULKY), WALL, trigger(0), WALL, open(CHARGED), WALL, BRAKE, WALL, open(POLAR), WALL, trigger(1), WALL]), 0.5f),
    ReceptorHalf.h: StarterHalf(HalfPocket([trigger(0), WALL, open(CHARGED | POLAR), WALL, WALL, open(BULKY), WALL, trigger(0), open(POLAR), WALL, BRAKE, WALL, open(BULKY)]), 0.5f),
    ReceptorHalf.i: StarterHalf(HalfPocket([WALL, open(BULKY), WALL, BRAKE, open(CHARGED), WALL, trigger(1), WALL, open(POLAR | CHARGED), trigger(1), WALL, WALL, open(BULKY)]), 0.5f),
];

immutable HalfPocket MARROW = HalfPocket([BRAKE, open(CHARGED | BULKY), BRAKE, BRAKE, BRAKE, BRAKE, open(CHARGED | BULKY), BRAKE, WALL, BRAKE, BRAKE, BRAKE, open(CHARGED | BULKY)]);

enum Time HYDRATION_PER_DRINK = Time(180);
enum Time MOST_HYDRATION = Time(540);
enum float HYDRATED_PACE = 1.0f / 3;
enum Rate HARM_RATE = Rate(0.2f);
enum Rate HEAL_RATE = Rate(1.0f / 180);
enum float HARMLESS_OCCUPANCY = 0.15f;

struct Starter {
    Genome genome;
    Maybe!Pocket vital;
    Maybe!Molecule breathed;
}

Starter starterBody() {
    Starter starter;
    foreach (ref half; STARTER_HALVES) {
        starter.genome.add(receptorGene(half.pocket, Ratio(half.expression)));
    }
    starter.genome.add(enzymeGene(enzymeAt(Operation.oxidize, BULKY | CHARGED), Ratio(1)));
    starter.genome.add(enzymeGene(enzymeAt(Operation.conjugate, POLAR | CHARGED), Ratio(1)));
    starter.genome.add(enzymeGene(enzymeAt(Operation.cleave, POLAR), Ratio(1)));
    starter.vital = Maybe!Pocket.of(joined(MARROW, MARROW));
    Molecule vapor = complementOf(starter.vital.value, PocketKind.brake);
    starter.breathed = starter.precursorOf(vapor);
    if (!starter.breathed.exists) {
        starter.breathed = Maybe!Molecule.of(vapor);
    }
    return starter;
}

Maybe!Molecule precursorOf(ref const Starter starter, Molecule harmful) {
    Array!Enzyme enzymes;
    enzymesOf(starter.genome, enzymes);
    Maybe!Molecule best;
    float most = 0;
    foreach (cell; 0 .. GRID_CELLS) {
        foreach (choice; 0 .. KEY_CHOICES) {
            Molecule candidate = harmful.withFragment(cell, keyChoice(choice));
            float before = starter.loadOf(candidate);
            foreach (ref enzyme; enzymes.slice()) {
                Maybe!Molecule product = enzyme.productOf(candidate);
                if (product.exists && starter.loadOf(product.value) - before > most) {
                    best = Maybe!Molecule.of(candidate);
                    most = starter.loadOf(product.value) - before;
                }
            }
        }
    }
    enzymes.release();
    return best;
}

float loadOf(ref const Starter starter, Molecule molecule) {
    Ratio[1] concentrations = [Ratio(1)];
    Ratio[1] affinities = [bindingOf(starter.vital.value, molecule).affinity];
    Ratio[1] occupied;
    occupanciesOf(concentrations[], affinities[], occupied[]);
    return harmfulLoad(occupied[0]);
}

uint transducersOf(const(HalfPocket)[] targets) {
    uint fed = 0;
    foreach (ref half; targets) {
        foreach (cell; half.cells) {
            if (cell.kind == PocketKind.trigger) {
                fed |= 1u << cell.transducer;
            }
        }
    }
    return fed;
}

bool isFed(uint fed, size_t transducer) {
    return ((fed >> transducer) & 1) != 0;
}

float openingWorth(const(Pocket)[] pockets, Molecule molecule, uint fed) {
    float worth = 0;
    foreach (ref pocket; pockets) {
        foreach (transducer, efficacy; bindingOf(pocket, molecule).efficacy) {
            if (isFed(fed, transducer)) {
                worth += efficacy.value;
            } else {
                worth -= fabsf(efficacy.value);
            }
        }
    }
    return worth;
}

float blockingWorth(const(Pocket)[] pockets, Molecule molecule) {
    float worth = 0;
    foreach (ref pocket; pockets) {
        foreach (efficacy; bindingOf(pocket, molecule).efficacy) {
            worth -= efficacy.value;
        }
    }
    return worth;
}

float keyWorth(const(Pocket)[] pockets, Molecule molecule, PocketKind skipped, uint fed) {
    final switch (skipped) {
        case PocketKind.trigger:
            return blockingWorth(pockets, molecule);
        case PocketKind.wall:
        case PocketKind.open:
        case PocketKind.brake:
            return openingWorth(pockets, molecule, fed);
    }
}

Fragment keyChoice(uint choice) {
    if (choice == 0) {
        return Fragment.init;
    } else {
        return Fragment.of(cast(ubyte)(choice - 1));
    }
}

bool isFreeKeyCell(PocketCell cell) {
    return cell.kind == PocketKind.trigger || cell.kind == PocketKind.brake;
}

bool isAmongHalves(HalfPocket half, const(HalfPocket)[] targets) {
    size_t index = 0;
    while (index < targets.length && targets[index] != half) {
        index += 1;
    }
    return index < targets.length;
}

Molecule keyFor(ref const Genome starter, ref const Pocket pocket, PocketKind skipped, const(HalfPocket)[] targets) {
    Array!Pocket pockets;
    pockets.append(pocket);
    foreach (first, ref one; starter.slice()) {
        foreach (ref other; starter.slice()[first .. $]) {
            if (one.kind == GeneKind.receptorHalf && other.kind == GeneKind.receptorHalf && (isAmongHalves(halfOf(one), targets) || isAmongHalves(halfOf(other), targets))) {
                pockets.append(joined(halfOf(one), halfOf(other)));
            }
        }
    }
    uint fed = transducersOf(targets);
    Molecule key = complementOf(pocket, skipped);
    float best = keyWorth(pockets.slice(), key, skipped, fed);
    foreach (pass; 0 .. KEY_PASSES) {
        foreach (cell; 0 .. GRID_CELLS) {
            if (isFreeKeyCell(pocket.cells[cell])) {
                foreach (choice; 0 .. KEY_CHOICES) {
                    Molecule tried = key.withFragment(cell, keyChoice(choice));
                    float worth = keyWorth(pockets.slice(), tried, skipped, fed);
                    if (worth > best) {
                        best = worth;
                        key = tried;
                    }
                }
            }
        }
    }
    pockets.release();
    return key;
}

Molecule complementOf(ref const Pocket pocket, PocketKind skipped) {
    Molecule molecule;
    foreach (cell; 0 .. GRID_CELLS) {
        PocketCell place = pocket.cells[cell];
        if (place.kind != PocketKind.wall && place.kind != skipped) {
            molecule = molecule.withFragment(cell, Fragment.of(place.wanted));
        }
    }
    return molecule;
}

struct Dose {
    Molecule molecule;
    Ratio amount;
    Route route;
}

float harmfulLoad(Ratio occupied) {
    return higherOf(occupied.value - HARMLESS_OCCUPANCY, 0.0f);
}

float reserveAfter(float left, float wear, Time step) {
    float rate = RECOVERY_RATE.value + WEAR_RATE.value * wear;
    float settled = RECOVERY_RATE.value / rate;
    return settled + (left - settled) * expf(-rate * step.value);
}

float lastingAfter(float lasting, float wear, float left, float occupied, Time step) {
    if (left < HEAVY_USE_BELOW.value && wear > 0) {
        return MOST_LASTING.value + (lasting - MOST_LASTING.value) * expf(-LASTING_RATE.value * wear * step.value);
    } else if (!(occupied > HARMLESS_OCCUPANCY)) {
        return lasting * expf(-(LASTING_FADE * step).value);
    } else {
        return lasting;
    }
}

struct Organism {
    Genome genome;
    Maybe!Pocket vital;
    Array!Receptor receptors;
    Array!Enzyme enzymes;
    Array!Ratio occupancy;
    Array!Ratio activity;
    Array!Ratio reserve;
    Array!Ratio lasting;
    Array!Ratio bound;
    uint boundSpecies;
    Array!Molecule seen;
    Array!Binding known;
    Body body;
    Signaling signaling;
    BindingCache cache;
    ProductCache products;
    Ratio[TRANSDUCER_COUNT] activation;
    Ratio harm;
    Ratio clearing = Ratio(1);
    Time hydrated;
    Time owed;

    static Organism make(Genome chosen, Maybe!Pocket vital) {
        Organism organism;
        organism.genome = chosen;
        organism.vital = vital;
        assembleReceptors(organism.genome, organism.receptors);
        enzymesOf(organism.genome, organism.enzymes);
        organism.occupancy.resize(organism.receptors.length);
        organism.activity.resize(organism.receptors.length);
        organism.reserve.resize(organism.receptors.length);
        foreach (ref left; organism.reserve.slice()) {
            left = Ratio(1);
        }
        organism.lasting.resize(organism.receptors.length);
        foreach (ref kept; organism.lasting.slice()) {
            kept = Ratio(0);
        }
        organism.signaling = Signaling.atRest();
        return organism;
    }

    void splice(Enzyme enzyme) {
        genome.add(enzymeGene(enzyme, Ratio(1)));
        enzymesOf(genome, enzymes);
    }

    void dose(Dose given) {
        body.dose(given.molecule, given.amount, given.route);
    }

    Ratio dangerOf(Molecule molecule, Ratio dose) {
        if (vital.exists) {
            Ratio[1] concentrations = [dose];
            Ratio[1] affinities = [cache.bindingOf(vital.value, molecule).affinity];
            Ratio[1] occupied;
            occupanciesOf(concentrations[], affinities[], occupied[]);
            return Ratio(harmfulLoad(occupied[0]));
        } else {
            return Ratio(0);
        }
    }

    void drink(float worth) {
        hydrated = lowerOf(hydrated + HYDRATION_PER_DRINK * worth, MOST_HYDRATION);
    }

    void purge() {
        body.species.clear();
    }

    float tolerancePace() const {
        if (hydrated > Time(0)) {
            return HYDRATED_PACE;
        } else {
            return 1;
        }
    }

    void advance(Time elapsed) {
        owed = owed + elapsed;
        while (owed >= BIOLOGY_TICK) {
            tick(BIOLOGY_TICK);
            owed = owed - BIOLOGY_TICK;
        }
    }

    void tick(Time step) {
        metabolize(body, enzymes.slice(), products, step);
        body.advance(step, clearing);
        recognize();
        Array!Ratio concentrations;
        Array!Ratio affinities;
        foreach (ref held; body.species.slice()) {
            concentrations.append(held.blood);
        }
        affinities.resize(body.count);
        boundSpecies = body.count;
        bound.resize(receptors.length * boundSpecies);
        activation = Ratio(0);
        foreach (index, ref receptor; receptors.slice()) {
            foreach (held, ref affinity; affinities.slice()) {
                affinity = bindingAt(index, held).affinity;
            }
            Ratio[] occupied = bound.slice()[index * boundSpecies .. (index + 1) * boundSpecies];
            occupanciesOf(concentrations.slice(), affinities.slice(), occupied);
            float total = 0;
            float response = 0;
            float wear = 0;
            float left = reserve.ptr[index].value;
            foreach (held, full; occupied) {
                const(Binding)* binding = &bindingAt(index, held);
                total += full.value;
                wear += full.value * binding.turn.value;
                float efficacy = 0;
                foreach (transducer; 0 .. TRANSDUCER_COUNT) {
                    efficacy += binding.efficacy[transducer].value;
                    float driven = receptor.amount.value * full.value * binding.efficacy[transducer].value;
                    activation[transducer] = activation[transducer] + Ratio(driven);
                }
                response += full.value * clamped(efficacy, -EFFICACY_LIMIT.value, EFFICACY_LIMIT.value);
            }
            occupancy.ptr[index] = Ratio(total);
            reserve.ptr[index] = Ratio(reserveAfter(left, wear * tolerancePace(), step));
            lasting.ptr[index] = Ratio(lastingAfter(lasting.ptr[index].value, wear * tolerancePace(), reserve.ptr[index].value, total, step));
            activity.ptr[index] = Ratio(reserve.ptr[index].value * response);
        }
        affinities.release();
        concentrations.release();
        signaling.advance(activation, step, tolerancePace());
        injure(step);
        rewrite(step);
        if (hydrated > Time(0)) {
            hydrated = higherOf(hydrated - step, Time(0));
        }
    }

    void recognize() {
        if (known.length < body.count * receptors.length) {
            known.resize(body.count * receptors.length);
        }
        foreach (held, ref species; body.species.slice()) {
            if (held == seen.length) {
                seen.append(species.molecule);
                bindAll(held);
            } else if (seen.ptr[held] != species.molecule) {
                seen.ptr[held] = species.molecule;
                bindAll(held);
            }
        }
    }

    void bindAll(size_t held) {
        foreach (index, ref receptor; receptors.slice()) {
            known.ptr[held * receptors.length + index] = cache.bindingOf(receptor.pocket, seen.ptr[held]);
        }
    }

    ref const(Binding) bindingAt(size_t receptor, size_t held) const return {
        return known.ptr[held * receptors.length + receptor];
    }

    Ratio boundOf(size_t receptor, size_t held) const {
        if (held < boundSpecies) {
            return bound.ptr[receptor * boundSpecies + held];
        } else {
            return Ratio(0);
        }
    }

    void injure(Time step) {
        float load = 0;
        if (vital.exists) {
            Array!Ratio concentrations;
            Array!Ratio affinities;
            Array!Ratio occupied;
            foreach (ref held; body.species.slice()) {
                concentrations.append(held.blood);
                affinities.append(cache.bindingOf(vital.value, held.molecule).affinity);
            }
            occupied.resize(body.count);
            occupanciesOf(concentrations.slice(), affinities.slice(), occupied.slice());
            foreach (full; occupied.slice()) {
                load += harmfulLoad(full);
            }
            occupied.release();
            affinities.release();
            concentrations.release();
        }
        float rate = HEAL_RATE.value + HARM_RATE.value * load;
        float settled = HARM_RATE.value * load / rate;
        harm = Ratio(settled + (harm.value - settled) * expf(-rate * step.value));
    }

    void rewrite(Time step) {
        foreach (index, ref receptor; receptors.slice()) {
            foreach (held; 0 .. boundSpecies) {
                const(Binding)* binding = &bindingAt(index, held);
                float fullness = boundOf(index, held).value;
                if (binding.product.exists && fullness > 0) {
                    float share = 1 - expf(-(REWRITE_RATE * step).value * receptor.amount.value * fullness);
                    Ratio moved = body.species.ptr[held].blood * share;
                    body.species.ptr[held].blood = body.species.ptr[held].blood - moved;
                    Species* made = body.speciesFor(binding.product.value);
                    made.blood = made.blood + moved;
                }
            }
        }
    }

    void release() {
        receptors.release();
        enzymes.release();
        occupancy.release();
        activity.release();
        reserve.release();
        lasting.release();
        bound.release();
        seen.release();
        known.release();
        body.release();
        cache.release();
        products.release();
    }
}
