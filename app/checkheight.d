module app.checkheight;

import core.stdc.stdio : FILE, fprintf;
import core.stdc.stdlib : free, malloc;
import app.worldcheck : averageOf, printProblem;
import base.array : Array;
import base.hashmap : HashMap, Present;
import base.names : ENUM_NAMES;
import base.splitmix : SplitMix;
import client.arguments : ExitStatus, exitStatus;
import client.growing : growthProblem, placeWorldStructure;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import common.graph : Graph;
import common.material : materialCount;
import common.view : SlotKey;
import common.worldgen.climate : Climate, openAt;
import common.worldgen.generation : Worldgen;
import common.worldgen.horospheres : CornerKey, ROOT, Rise, ensureGroundNode, ensurePeakAround, ensureRise, ensureVertexClimate;
import common.worldgen.palette : Palette, laidBy;
import common.worldgen.structure : GROUND_RING, ensureGroundRing, groundSite, rootedCorner, sideAxis;
import contract.grounds : HorosphereForm;
import contract.material : MOST_MATERIALS, Material;
import geometry.honeycomb : CORNER_COUNT, Corner, Face;

enum uint HEIGHT_CENSUS_PATCHES = 24;
enum size_t HEIGHT_CENSUS_PATCH = 2500;
enum uint HEIGHT_CENSUS_WALK = 24;
enum ulong HEIGHT_CENSUS_SALT = 0x4845_4947_4854;
enum size_t HEIGHT_BINS = 8;
immutable float[HEIGHT_BINS - 1] RELIEF_BIN_TOPS = [-2.0f, -1.1f, -0.5f, 0.0f, 0.5f, 1.1f, 2.2f];
immutable float[HEIGHT_BINS - 1] PEAK_BIN_TOPS = [-0.5f, 0.0f, 0.1f, 0.6f, 1.5f, 2.2f, 3.0f];

size_t heightBinOf(ref const float[HEIGHT_BINS - 1] tops, float height) {
    size_t bin = 0;
    while (bin < tops.length && height >= tops[bin]) {
        bin += 1;
    }
    return bin;
}

void printBinTops(FILE* output, string label, ref const float[HEIGHT_BINS - 1] tops) {
    fprintf(output, "%-34.*s", cast(int) label.length, label.ptr);
    foreach (top; tops) {
        fprintf(output, "%8.2f", cast(double) top);
    }
    fprintf(output, "%8s\n", "above".ptr);
}

void printBinCounts(FILE* output, ref const size_t[HEIGHT_BINS] counts) {
    fprintf(output, "%-34s", "vertices".ptr);
    foreach (count; counts) {
        fprintf(output, "%8zu", count);
    }
    fprintf(output, "\n");
}

struct HeightCensus {
    size_t[HEIGHT_BINS] vertices;
    size_t[HEIGHT_BINS] peaks;
    size_t[MOST_MATERIALS][HEIGHT_BINS] surfaces;
    size_t[HEIGHT_BINS][ubyte.max] risen;

    void visit(ref Graph graph, uint slot, Corner corner) {
        const(Palette)* palette = &graph.palette();
        Climate here = graph.view.ensureVertexClimate(slot, corner);
        size_t bin = heightBinOf(RELIEF_BIN_TOPS, here.relief);
        vertices[bin] += 1;
        Material surface = (*palette).openAt(here.relief, here);
        if (surface == Material.none) {
            surface = palette.cover.slice().laidBy(here.warmth(*palette), here.wetness, here.relief);
        }
        surfaces[bin][surface.id] += 1;
        size_t around = heightBinOf(PEAK_BIN_TOPS, graph.view.ensurePeakAround(groundSite(slot, corner, Face.first)));
        peaks[around] += 1;
        Rise rise = graph.view.ensureRise(slot, corner, ROOT);
        if (rise.kind.exists) {
            risen[rise.kind.value][around] += 1;
        }
    }

    void print(FILE* output, ref const Graph graph) const {
        fprintf(output, "height-census: heights are the root ground's relief in units; each bin starts where the one before ends\n");
        printBinTops(output, "relief at the vertex below", RELIEF_BIN_TOPS);
        printBinCounts(output, vertices);
        fprintf(output, "the surface seen from above, percent of the bin's vertices:\n");
        foreach (id; 0 .. graph.materials.materialCount()) {
            size_t total = 0;
            foreach (bin; 0 .. HEIGHT_BINS) {
                total += surfaces[bin][id];
            }
            if (total > 0) {
                const(char)[] name = graph.materials.names.ptr[id];
                fprintf(output, "%-34.*s", cast(int) name.length, name.ptr);
                foreach (bin; 0 .. HEIGHT_BINS) {
                    fprintf(output, "%8.1f", 100 * averageOf(surfaces[bin][id], vertices[bin]));
                }
                fprintf(output, "\n");
            }
        }
        fprintf(output, "grounds rising from the root ground, per thousand of the bin's vertices, by the highest relief among the 8 nodes round the vertex:\n");
        printBinTops(output, "peak below", PEAK_BIN_TOPS);
        printBinCounts(output, peaks);
        foreach (index, ref kind; graph.horospheres.kinds.slice()) {
            const(char)[] name = kind.look.name;
            if (name is null) {
                name = "(no look)";
            }
            const(char)[] form = ENUM_NAMES!HorosphereForm[kind.form];
            fprintf(output, "%2zu %08x %-13.*s %-8.*s", index, kind.tag + 1, cast(int) name.length, name.ptr, cast(int) form.length, form.ptr);
            foreach (bin; 0 .. HEIGHT_BINS) {
                fprintf(output, "%8.2f", 1000 * averageOf(risen[index][bin], peaks[bin]));
            }
            fprintf(output, "\n");
        }
    }
}

uint groundAfterWalk(ref Graph graph, uint patch) {
    SplitMix draw = SplitMix(HEIGHT_CENSUS_SALT ^ patch);
    uint ground = graph.view.ensureGroundNode(graph.anchorSlot, ROOT);
    foreach (_; 0 .. HEIGHT_CENSUS_WALK) {
        uint[GROUND_RING] ring = graph.view.ensureGroundRing(ground, Face.first);
        uint start = cast(uint)(draw.next() % GROUND_RING);
        uint tried = 0;
        while (tried < GROUND_RING && graph.depthOf(ring[(start + tried) % GROUND_RING]) <= graph.depthOf(ground)) {
            tried += 1;
        }
        ground = ring[(start + tried) % GROUND_RING];
    }
    return ground;
}

void countPatch(ref Graph graph, uint first, ref HeightCensus census, ref HashMap!(CornerKey, Present) corners) {
    Array!uint grounds;
    HashMap!(SlotKey, Present) seen;
    grounds.append(first);
    seen.insert(SlotKey(first), Present.init);
    size_t head = 0;
    while (head < grounds.length) {
        uint ground = grounds.ptr[head];
        head += 1;
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            if (sideAxis(corner, Face.first) < 3) {
                uint rooted = graph.view.rootedCorner(ground, corner).key.slot;
                CornerKey key = CornerKey(graph.idAt(rooted), corner);
                if (corners.find(key) is null) {
                    corners.insert(key, Present.init);
                    census.visit(graph, rooted, corner);
                }
            }
        }
        foreach (beside; graph.view.ensureGroundRing(ground, Face.first)) {
            if (grounds.length < HEIGHT_CENSUS_PATCH && seen.find(SlotKey(beside)) is null) {
                seen.insert(SlotKey(beside), Present.init);
                grounds.append(beside);
            }
        }
    }
    grounds.release();
    seen.release();
}

ExitStatus printHeightCensus(ref const Worlds worlds, FILE* output, ubyte dimension, Worldgen worldgen) {
    Graph graph = Graph.make(dimension, worldgen, &worlds.loaded);
    StructureProblem problem = graph.placeWorldStructure(&worlds);
    if (!problem.isPresent) {
        HeightCensus* census = cast(HeightCensus*) malloc(HeightCensus.sizeof);
        *census = HeightCensus.init;
        HashMap!(CornerKey, Present) corners;
        foreach (patch; 0 .. HEIGHT_CENSUS_PATCHES) {
            graph.countPatch(graph.groundAfterWalk(patch), *census, corners);
        }
        census.print(output, graph);
        free(census);
        corners.release();
        problem = growthProblem(graph);
    }
    printProblem(output, problem);
    graph.release();
    return exitStatus(!problem.isPresent);
}
