module plugins.pharmacology.collector;

import core.stdc.math : fabsf;
import base.maybe : MaybeIndex;
import base.numbers : lowerOf;
import base.units : Rate, Ratio, Time;
import common.edits : BlockRecord;
import common.graph : Graph;
import common.worldgen.horospheres : Fill, ROOT;
import common.worldgen.plane : Plane;
import common.worldgen.structure : edgeLength;
import plugins.pharmacology.air : AirMix, GAS_COUNT, GAS_MOLECULES, airOf;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.organism : Dose;
import plugins.pharmacology.state : Pharma, Told, pharma;
import plugins.session.game : Game;

enum Time MOST_COLLECTED_SECONDS = Time(120);
enum Rate COLLECTION_RATE = Rate(0.02f);
enum Ratio SEALED_GAIN = Ratio(3);
enum float SEALED_DEPTH_EDGES = 1.9f;

Ratio[GAS_COUNT] gatheredBy(ref const Game game, ref const BlockRecord record, uint slot) {
    Ratio[GAS_COUNT] gathered;
    if (game.world.graph.nodeAt(slot).hasState) {
        float elapsed = lowerOf((game.time - record.placed).value, MOST_COLLECTED_SECONDS.value);
        AirMix air = airOf(game.loaded.palette, game.world.graph.stateAt(slot).climate.climate(game.loaded.palette));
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
        game.write(Told.breathed, "You breathed in the collected air.");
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
