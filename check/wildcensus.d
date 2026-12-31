module check.wildcensus;

import core.stdc.stdio : FILE, fprintf;
import base.array : Array;
import base.names : ENUM_NAMES;
import base.units : Ratio, Time;
import caapi.content : Content;
import check.doses : StarterDose, starterDose;
import check.meals : Breadth, FEW_EFFECTS, MealTally, starterBody;
import common.graph : Graph, ROOT_NODE;
import common.material : Material, materialAt, materialCount;
import common.perception : CHANNEL_COUNT, DIALS, DIAL_GROUP_TITLES;
import common.settings : CHUNK_DIMENSION;
import common.worldgen.generation : Worldgen;
import common.worldgen.lineage : Lineage;
import geometry.honeycomb : FACE_COUNT, Face;
import plugins.pharmacology.breeding : isLiving;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.occupancy : occupanciesOf;
import plugins.pharmacology.organism : Dose, Organism;
import plugins.pharmacology.pocket : Binding;
import plugins.pharmacology.tables : PharmacologyTables;
import plugins.pharmacology.wild : differingGenes;

enum float LEAST_TABLE_CONCENTRATION = 0.001f;
enum float MOST_TABLE_CONCENTRATION = 10;
enum float TABLE_CONCENTRATION_STEP = 10;
enum uint TABLE_ROWS = 31;
enum Time TABLE_ROW_SECONDS = Time(2);
enum uint CENSUS_DEPTH = 40;
enum size_t CENSUS_WIDTH = 2000;
enum uint CENSUS_MEALS = 100;

void printMealCensus(ref const Content content, FILE* output) {
    const(PharmacologyTables)* tables = &content.pharmacy;
    MealTally tally;
    foreach (id; 1 .. content.worlds.loaded.materials.materialCount()) {
        Material species = materialAt(id);
        if (tables.habits.isLiving(species)) {
            tally.addSpecies(*tables, species, CENSUS_MEALS);
        }
    }
    fprintf(output, "meals %u: inert %u, one effect %u, two to %u %u, more %u; with a strong effect %u; inert until the body changes them %u; much weaker the second time %u; harmful %u\n", tally.meals, tally.breadths[Breadth.inert], tally.breadths[Breadth.precise], FEW_EFFECTS, tally.breadths[Breadth.few], tally.breadths[Breadth.dirty], tally.strong, tally.prodrugs, tally.worn, tally.harmful);
    foreach (channel; 0 .. CHANNEL_COUNT) {
        string group = DIAL_GROUP_TITLES[DIALS[channel].group];
        string label = DIALS[channel].label;
        fprintf(output, "  %.*s, %.*s: raised by %u, lowered by %u\n", cast(int) group.length, group.ptr, cast(int) label.length, label.ptr, tally.raised[channel], tally.lowered[channel]);
    }
}

void printWildCensus(ref const Content content, FILE* output) {
    Graph graph = Graph.make(CHUNK_DIMENSION, Worldgen.fromPlane(&content.worlds.worlds.ptr[0], 0), &content.worlds.loaded);
    graph.bindView();
    uint root = graph.slotOf(ROOT_NODE).value;
    Lineage rootGenes = graph.ensureState(root).lineage;
    Array!uint frontier;
    Array!uint next;
    frontier.append(root);
    fprintf(output, "depth nodes mean_genes_differing_from_root\n");
    foreach (depth; 1 .. CENSUS_DEPTH + 1) {
        next.clear();
        foreach (slot; frontier.slice()) {
            foreach (face; 0 .. FACE_COUNT) {
                if (next.length < CENSUS_WIDTH && !graph.isParentFace(slot, cast(Face) face)) {
                    uint child = graph.ensureNeighborSlot(slot, cast(Face) face);
                    if (graph.depthOf(child) == depth) {
                        next.append(child);
                    }
                }
            }
        }
        float differing = 0;
        foreach (slot; next.slice()) {
            differing += differingGenes(graph.ensureState(slot).lineage, rootGenes);
        }
        fprintf(output, "%5u %5zu %.3f\n", cast(uint) depth, next.length, cast(double)(differing / next.length));
        Array!uint swapped = frontier;
        frontier = next;
        next = swapped;
    }
    printMealCensus(content, output);
    frontier.release();
    next.release();
    graph.release();
}

void printBiologyTables(ref const PharmacologyTables tables, FILE* output) {
    Organism organism = starterBody(tables);
    foreach (index, name; ENUM_NAMES!StarterDose) {
        Dose given = tables.starter.genome.starterDose(cast(StarterDose) index);
        fprintf(output, "dose %s, %s\n  concentration:", name.ptr, ENUM_NAMES!Route[given.route].ptr);
        foreach (receptor; organism.receptors.slice()) {
            fprintf(output, " %c%c", cast(char)('A' + receptor.firstHalf), cast(char)('A' + receptor.secondHalf));
        }
        fprintf(output, "\n");
        float concentration = LEAST_TABLE_CONCENTRATION;
        while (concentration <= MOST_TABLE_CONCENTRATION) {
            fprintf(output, "  %10.4f:", cast(double) concentration);
            foreach (ref receptor; organism.receptors.slice()) {
                Binding binding = organism.cache.bindingOf(receptor.pocket, given.molecule);
                Ratio[1] concentrations = [Ratio(concentration)];
                Ratio[1] affinities = [binding.affinity];
                Ratio[1] occupied;
                occupanciesOf(concentrations[], affinities[], occupied[]);
                fprintf(output, " %.2f", cast(double) occupied[0].value);
            }
            fprintf(output, "\n");
            concentration *= TABLE_CONCENTRATION_STEP;
        }
        Organism dosed = starterBody(tables);
        dosed.dose(given);
        fprintf(output, "  seconds: blood, then signals\n");
        foreach (row; 0 .. TABLE_ROWS) {
            fprintf(output, "  %7.1f: %.4f", cast(double)(row * TABLE_ROW_SECONDS.value), cast(double) dosed.body.bloodOf(given.molecule).value);
            foreach (signal; dosed.signaling.signals()) {
                fprintf(output, " %+.3f", cast(double) signal.value);
            }
            fprintf(output, "\n");
            dosed.advance(TABLE_ROW_SECONDS);
        }
        dosed.release();
    }
    organism.release();
}
