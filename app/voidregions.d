module app.voidregions;

import core.bitop : popcnt;
import core.stdc.math : fabs;
import core.stdc.stdio : FILE, fprintf;
import core.stdc.stdlib : calloc, free;
import app.scripts.walk : ensureVertex;
import app.voidsites : AXES, Sample, axesAt, nextVertex, sampleVoid, seedUnderSpawn;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import common.content.content : contentApi;
import common.content.load : Loaded;
import common.graph : Graph;
import common.worldgen.climatehere : ensureUndersideAt;
import common.worldgen.horospheres : ROOT, edgeOf;
import common.worldgen.structure : SiteFrame, ensureSiteHash;
import contract.binding : List, bound;
import contract.content : Content, EdgeView;
import contract.site : SitePart;
import contract.tags : MaybeIndex;
import plugins.lattice.regions : Memo, Nearest, REGION_REACH, kindIndexOf, nearestOf;
import plugins.turtle.turtle : Found;

immutable string[16] BUILT_OF = ["base:steel", "base:concrete", "base:wood-planks", "base:marble", "base:fired-brick", "base:andesite", "base:grass", "base:granite", "base:hangvine", "base:oak-leaves", "base:ferric-sandstone", "base:rockglow", "base:ring-lamp", "base:bead-lamp", "base:light-panel", "base:sunlight"];

double sharedBuild(ushort first, ushort second) {
    return cast(double) popcnt(first & second) / popcnt(first | second);
}

enum size_t MOST_REGION_KINDS = 16;
enum string REGIONS_NODE = "lattice:regions";
enum string KINDS_EDGE = "kinds";
enum string BETWEEN_EDGE = "between";
enum string LATTICE_MOD = "lattice";
enum string SEED_SETTING = "seed-odds";
enum uint SHARE_FROM_EDGES = 2;

struct RegionWeight {
    double weight;
}

struct RegionWeights {
    List!(RegionWeight, MOST_REGION_KINDS) kinds;
}

struct Step {
    Graph* graph;
    SiteFrame site;
}

void besideSteps(alias visit)(Step at) {
    foreach (axis; axesAt(*at.graph, at.site)) {
        SiteFrame beside = nextVertex(*at.graph, axis);
        visit(Step(at.graph, beside), at.graph.view.ensureSiteHash(beside, SitePart.vertex));
    }
}

struct Regioned {
    ulong seed;
    uint kind;
    uint distance;

    bool isSame(Regioned other) const {
        return seed == other.seed && kind == other.kind;
    }
}

struct RegionRule {
    Memo* memo;
    Content api;
    RegionWeights weights;
    double seedOdds = 0;

    static RegionRule make(Loaded* loaded) {
        RegionRule rule;
        rule.memo = cast(Memo*) calloc(1, Memo.sizeof);
        rule.api = contentApi(loaded);
        rule.weights = bound!RegionWeights(&rule.api, REGIONS_NODE);
        rule.seedOdds = rule.api.setting(&rule.api, LATTICE_MOD, SEED_SETTING);
        return rule;
    }

    Regioned regionOf(ref Graph graph, SiteFrame at, ulong vertex) {
        Nearest nearest = nearestOf!besideSteps(*memo, Step(&graph, at), vertex, REGION_REACH, seedOdds);
        if (nearest.found == Found.some) {
            return Regioned(nearest.seed, cast(uint) kindIndexOf(nearest.seed, weights.kinds.slice()), nearest.distance);
        } else {
            return Regioned(0, weights.kinds.count, REGION_REACH + 1);
        }
    }

    void release() {
        free(memo);
    }
}

const(char)[] kindNameOf(const(Content)* api, uint kind, uint count) {
    MaybeIndex!Content node = api.find(api, REGIONS_NODE);
    const(char)[] name = "";
    if (node.exists) {
        uint listed = 0;
        foreach (index; 0 .. api.edgeCount(api, node.value)) {
            EdgeView edge = api.edgeAt(api, node.value, index);
            if (edge.kind == KINDS_EDGE) {
                if (listed == kind) {
                    name = api.nameOf(api, edge.to);
                }
                listed += 1;
            } else if (edge.kind == BETWEEN_EDGE && kind == count) {
                name = api.nameOf(api, edge.to);
            }
        }
    }
    return name;
}

struct RegionSeen {
    ulong seed;
    uint kind;
    size_t vertices;
    uint farthest;
}

struct RegionTally {
    uint kinds;
    double seedOdds = 0;
    size_t[MOST_REGION_KINDS + 1] vertices;
    size_t[MOST_REGION_KINDS + 1] pieces;
    size_t[MOST_REGION_KINDS + 1] solid;
    size_t[REGION_REACH + 2] byDistance;
    Array!RegionSeen regions;
    size_t[REGION_REACH + 1] ringed;
    size_t[REGION_REACH + 1] ringedOwn;
    double[REGION_REACH + 1] crustChange = 0;
    double[REGION_REACH + 1] built = 0;
    size_t[REGION_REACH + 1] builtPairs;
    size_t sharedFrom;
    float thinnest = float.infinity;
    float thickest = 0;
    double crusts = 0;

    void release() {
        regions.release();
    }
}

size_t sampleIndexOf(const(Sample)[] samples, ulong vertex) {
    size_t index = 0;
    while (index < samples.length && samples[index].vertex != vertex) {
        index += 1;
    }
    return index;
}

float crustOf(ref Graph graph, SiteFrame site) {
    return graph.view.ensureUndersideAt(ROOT, graph.ensureVertex(site)) / graph.view.edgeOf();
}

void tallyRegions(ref Graph graph, const(Sample)[] samples, const(Regioned)[] regioned, const(ushort)[] masks, ref RegionTally tally) {
    Array!float crusts;
    foreach (ref sample; samples) {
        float crust = crustOf(graph, sample.at);
        crusts.append(crust);
        tally.thinnest = lowerOf(tally.thinnest, crust);
        tally.thickest = higherOf(tally.thickest, crust);
        tally.crusts += crust;
    }
    foreach (index, ref region; regioned) {
        tally.byDistance[region.distance] += 1;
        size_t at = 0;
        while (at < tally.regions.length && !(tally.regions.ptr[at].seed == region.seed && tally.regions.ptr[at].kind == region.kind)) {
            at += 1;
        }
        if (at == tally.regions.length) {
            tally.regions.append(RegionSeen(region.seed, region.kind, 0, 0));
        }
        tally.regions.ptr[at].vertices += 1;
        tally.regions.ptr[at].farthest = higherOf(tally.regions.ptr[at].farthest, region.distance);
    }
    Array!uint beside;
    foreach (ref sample; samples) {
        foreach (axis; axesAt(graph, sample.at)) {
            beside.append(cast(uint) sampleIndexOf(samples, graph.view.ensureSiteHash(nextVertex(graph, axis), SitePart.vertex)));
        }
    }
    Array!uint reached;
    Array!uint queue;
    foreach (from, ref sample; samples) {
        if (sample.edges <= SHARE_FROM_EDGES) {
            tally.sharedFrom += 1;
            reached.resize(samples.length);
            reached.slice()[] = uint.max;
            queue.clear();
            queue.append(cast(uint) from);
            reached.ptr[from] = 0;
            size_t head = 0;
            while (head < queue.length) {
                uint at = queue.ptr[head];
                head += 1;
                if (reached.ptr[at] < REGION_REACH) {
                    foreach (next; beside.slice()[at * AXES .. (at + 1) * AXES]) {
                        if (next < samples.length && reached.ptr[next] == uint.max) {
                            reached.ptr[next] = reached.ptr[at] + 1;
                            queue.append(next);
                        }
                    }
                }
            }
            foreach (other; queue.slice()) {
                uint ring = reached.ptr[other];
                if (ring > 0) {
                    tally.ringed[ring] += 1;
                    tally.crustChange[ring] += fabs(crusts.ptr[other] - crusts.ptr[from]);
                    if (masks[other] != 0 && masks[from] != 0) {
                        tally.built[ring] += sharedBuild(masks[other], masks[from]);
                        tally.builtPairs[ring] += 1;
                    }
                    if (regioned[other].isSame(regioned[from])) {
                        tally.ringedOwn[ring] += 1;
                    }
                }
            }
        }
    }
    crusts.release();
    beside.release();
    reached.release();
    queue.release();
}

enum size_t MOST_PLACE_SAMPLES = 12000;

enum Sought : ubyte {
    seed,
    border,
}

Maybe!SiteFrame placeOfKind(ref Graph graph, Loaded* loaded, const(char)[] wanted, Sought sought) {
    Maybe!SiteFrame first = seedUnderSpawn(graph);
    Maybe!SiteFrame found;
    if (first.exists) {
        Array!Sample samples;
        sampleVoid(graph, first.value, MOST_PLACE_SAMPLES, samples);
        RegionRule rule = RegionRule.make(loaded);
        size_t index = 0;
        while (!found.exists && index < samples.length) {
            Sample sample = samples.ptr[index];
            Regioned region = rule.regionOf(graph, sample.at, sample.vertex);
            if (region.kind < rule.weights.kinds.count && (wanted.length == 0 || kindNameOf(&rule.api, region.kind, rule.weights.kinds.count) == wanted) && isSought(graph, rule, sample, region, sought)) {
                found = Maybe!SiteFrame.of(sample.up);
            }
            index += 1;
        }
        rule.release();
        samples.release();
    }
    return found;
}

bool isSought(ref Graph graph, ref RegionRule rule, Sample sample, Regioned region, Sought sought) {
    final switch (sought) {
        case Sought.seed:
            return region.distance == 0;
        case Sought.border:
            SiteFrame[AXES] axes = axesAt(graph, sample.at);
            uint index = 0;
            while (index < AXES && !isAcross(graph, rule, axes[index], region)) {
                index += 1;
            }
            return index < AXES;
    }
}

bool isAcross(ref Graph graph, ref RegionRule rule, SiteFrame axis, Regioned region) {
    SiteFrame beside = nextVertex(graph, axis);
    Regioned other = rule.regionOf(graph, beside, graph.view.ensureSiteHash(beside, SitePart.vertex));
    return other.kind < rule.weights.kinds.count && other.kind != region.kind && other.distance < REGION_REACH && region.distance < REGION_REACH;
}

double builtShareAt(ref const RegionTally tally, size_t ring) {
    return tally.built[ring] / higherOf(tally.builtPairs[ring], cast(size_t) 1);
}

void printRegions(FILE* output, const(Content)* api, ref const RegionTally tally) {
    size_t sampled = 0;
    foreach (count; tally.vertices) {
        sampled += count;
    }
    sampled = higherOf(sampled, cast(size_t) 1);
    fprintf(output, "  regions, by the painter's rule (a vertex belongs to the nearest seed within %d edges, seeds %.4f of vertices, the kind picked from the seed): of the vertices sampled, by kind: share, pieces (bodies of solid cells) in the window, solid cells in the window\n", REGION_REACH, tally.seedOdds);
    foreach (kind; 0 .. tally.kinds + 1) {
        const(char)[] name = kindNameOf(api, kind, tally.kinds);
        const(char)[] seeded = "";
        if (kind == tally.kinds) {
            seeded = " (no seed within reach)";
        }
        size_t count = higherOf(tally.vertices[kind], cast(size_t) 1);
        fprintf(output, "    %.*s%.*s: %zu vertices (%.2f), %.1f pieces and %.0f solid cells a vertex\n", cast(int) name.length, name.ptr, cast(int) seeded.length, seeded.ptr, tally.vertices[kind], cast(double) tally.vertices[kind] / sampled, cast(double) tally.pieces[kind] / count, cast(double) tally.solid[kind] / count);
    }
    fprintf(output, "  edges from each vertex sampled to its region's seed:");
    foreach (distance, count; tally.byDistance) {
        if (distance <= REGION_REACH) {
            fprintf(output, " %zu: %zu", distance, count);
        } else {
            fprintf(output, ", no seed within reach: %zu", count);
        }
    }
    fprintf(output, "\n");
    size_t seeded = 0;
    size_t inSeeded = 0;
    size_t most = 0;
    size_t whole = 0;
    size_t inWhole = 0;
    foreach (ref region; tally.regions.slice()) {
        if (region.kind < tally.kinds) {
            seeded += 1;
            inSeeded += region.vertices;
            most = higherOf(most, region.vertices);
            if (region.farthest == REGION_REACH) {
                whole += 1;
                inWhole += region.vertices;
            }
        }
    }
    fprintf(output, "  regions met: %zu with a seed, %.0f vertices sampled in each on average, most %zu; of them reaching the full %d edges from their seed within the sample: %zu, %.0f vertices each\n", seeded, cast(double) inSeeded / higherOf(seeded, cast(size_t) 1), most, REGION_REACH, whole, cast(double) inWhole / higherOf(whole, cast(size_t) 1));
    fprintf(output, "  share of the vertices k edges from a vertex at most %u edges from the first (%zu such) that lie in its region, along the void's own edges:", SHARE_FROM_EDGES, tally.sharedFrom);
    foreach (ring; 1 .. REGION_REACH + 1) {
        fprintf(output, " k %d: %.2f of %zu", ring, cast(double) tally.ringedOwn[ring] / higherOf(tally.ringed[ring], cast(size_t) 1), tally.ringed[ring]);
    }
    fprintf(output, "\n");
    fprintf(output, "  crust thickness over the vertices sampled, edges: least %.2f, mean %.2f, most %.2f; mean change k edges away, from the same vertices:", cast(double) tally.thinnest, tally.crusts / sampled, cast(double) tally.thickest);
    foreach (ring; 1 .. REGION_REACH + 1) {
        fprintf(output, " k %d: %.3f", ring, tally.crustChange[ring] / higherOf(tally.ringed[ring], cast(size_t) 1));
    }
    fprintf(output, "\n");
    fprintf(output, "  what the windows are built of, from the same vertices: mean share of the materials of two windows k edges apart that both hold (of %zu materials), over pairs of windows holding any:", BUILT_OF.length);
    foreach (ring; 1 .. REGION_REACH + 1) {
        fprintf(output, " k %d: %.2f of %zu", ring, builtShareAt(tally, ring), tally.builtPairs[ring]);
    }
    fprintf(output, "\n");
}
