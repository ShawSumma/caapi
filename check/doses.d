module check.doses;

import base.units : Ratio;
import plugins.pharmacology.genome : Genome;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.organism : Dose, ReceptorHalf, STARTER_HALVES, keyFor;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.pocket : HalfPocket, Pocket, PocketKind, joined;

enum Ratio STARTER_AMOUNT = Ratio(2.75f);

enum StarterDose : ubyte {
    opensMist,
    opensSway,
    blocks,
}

Molecule pairKey(ref const Genome genome, PocketKind skipped, ReceptorHalf half) {
    HalfPocket[1] halves = [STARTER_HALVES[half].pocket];
    Pocket pocket = joined(halves[0], halves[0]);
    return genome.keyFor(pocket, skipped, halves[]);
}

Dose starterDose(ref const Genome genome, StarterDose which) {
    final switch (which) {
        case StarterDose.opensMist:
            return Dose(pairKey(genome, PocketKind.brake, ReceptorHalf.a), STARTER_AMOUNT, Route.ingested);
        case StarterDose.opensSway:
            return Dose(pairKey(genome, PocketKind.brake, ReceptorHalf.b), STARTER_AMOUNT, Route.inhaled);
        case StarterDose.blocks:
            return Dose(pairKey(genome, PocketKind.trigger, ReceptorHalf.c), STARTER_AMOUNT, Route.injected);
    }
}
