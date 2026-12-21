module app.voidsites;

import core.stdc.math : ceil;
import walk = app.scripts.walk;
import app.scripts.walk : ensureVertex;
import base.array : Array;
import base.maybe : Maybe;
import common.content.content : contentApi;
import common.content.graph : ContentGraph;
import common.content.load : Loaded;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.horospheres : ROOT, edgeOf;
import common.worldgen.structure : SiteFrame, ensureSiteHash, forwarded, moveToLevel, rootSite, turnSite;
import contract.binding : List, bound;
import contract.content : Content, ContentRef, Holder;
import contract.material : Material;
import contract.site : SitePart, Turn;

enum int SEED_EDGES = 3;
enum float VOID_MARGIN_EDGES = 0.25f;
enum uint AXES = 6;

enum string LATTICE_MATERIALS = "lattice:materials";
enum string LATTICE = "lattice";
enum string BROKEN_TOP = "broken-top";
enum size_t MOST_DUSTS = 16;

struct BoulderMaterials {
    Material boulder;
    List!(Material, MOST_DUSTS) dusts;

    static BoulderMaterials read(Loaded* loaded) {
        Content api = contentApi(loaded);
        return bound!BoulderMaterials(&api, LATTICE_MATERIALS);
    }

    bool isDust(Material material) const {
        size_t index = 0;
        while (index < dusts.count && dusts.items[index] != material) {
            index += 1;
        }
        return index < dusts.count;
    }

    bool isBoulder(Material material) const {
        return material == boulder || isDust(material);
    }
}

struct Sample {
    SiteFrame up;
    float below = 0;
    uint edges;
    SiteFrame at;
    ulong vertex;
}

struct Visit {
    SiteFrame site;
    uint edges;
}

SiteFrame[AXES] axesAt(ref Graph graph, SiteFrame at) {
    SiteFrame back = graph.view.turnSite(graph.view.turnSite(at, Turn.pitchUp), Turn.pitchUp);
    return [at, graph.view.turnSite(at, Turn.left), graph.view.turnSite(at, Turn.right), graph.view.turnSite(at, Turn.pitchUp), graph.view.turnSite(at, Turn.pitchDown), back];
}

SiteFrame nextVertex(ref Graph graph, SiteFrame axis) {
    return graph.view.moveToLevel(forwarded(axis, 1), 0);
}

float heightOf(ref Graph graph, SiteFrame site) {
    return graph.view.ensurePlaneHeight(ROOT, graph.ensureVertex(site));
}

SiteFrame upAt(ref Graph graph, SiteFrame at) {
    SiteFrame best = at;
    float highest = -float.infinity;
    foreach (axis; axesAt(graph, at)) {
        float height = heightOf(graph, nextVertex(graph, axis));
        if (height > highest) {
            highest = height;
            best = axis;
        }
    }
    return best;
}

float belowCrust(ref Graph graph, SiteFrame site) {
    Position at = graph.ensureVertex(site);
    float depth = -graph.view.ensurePlaneHeight(ROOT, at);
    return (depth - graph.view.ensureUndersideAt(ROOT, at)) / graph.view.edgeOf();
}

enum Section : ubyte {
    structured,
    broken,
    whole,
}

double brokenTop(ref const Graph graph) {
    const(ContentGraph)* content = &graph.loaded.graph;
    return content.numberOf(ContentRef(content.nodeNamed(LATTICE).value, Holder.node), BROKEN_TOP).value;
}

bool isInSection(ref Graph graph, SiteFrame site, Section section) {
    float depth = belowCrust(graph, site);
    final switch (section) {
        case Section.structured:
            return depth < brokenTop(graph);
        case Section.broken:
            return depth > brokenTop(graph);
        case Section.whole:
            return true;
    }
}

int seedEdgesOf(ref const Graph graph, Section section) {
    final switch (section) {
        case Section.structured:
            return SEED_EDGES;
        case Section.broken:
        case Section.whole:
            return cast(int) ceil(brokenTop(graph)) + SEED_EDGES;
    }
}

Maybe!SiteFrame seedUnderSpawn(ref Graph graph, Section section = Section.broken) {
    Array!SiteFrame sites;
    sites.append(rootSite(graph.anchorSlot));
    size_t next = 0;
    Maybe!SiteFrame found;
    while (!found.exists && next < sites.length && sites.length < walk.MOST_PORT_SITES) {
        SiteFrame site = graph.view.moveToLevel(sites.ptr[next], 0);
        next += 1;
        SiteFrame below = graph.view.moveToLevel(forwarded(graph.view.turnSite(site, Turn.pitchUp), -seedEdgesOf(graph, section)), 0);
        if (belowCrust(graph, below) > VOID_MARGIN_EDGES && isInSection(graph, below, section)) {
            found = Maybe!SiteFrame.of(below);
        } else {
            SiteFrame ahead = forwarded(site, 1);
            sites.append(ahead);
            sites.append(graph.view.turnSite(ahead, Turn.left));
            sites.append(graph.view.turnSite(ahead, Turn.right));
        }
    }
    sites.release();
    return found;
}

bool isSeen(const(ulong)[] seen, ulong vertex) {
    size_t index = 0;
    while (index < seen.length && seen[index] != vertex) {
        index += 1;
    }
    return index < seen.length;
}

void sampleVoid(ref Graph graph, SiteFrame seed, size_t most, ref Array!Sample samples, Section section = Section.broken) {
    Array!Visit queue;
    Array!ulong seen;
    queue.append(Visit(seed, 0));
    seen.append(graph.view.ensureSiteHash(seed, SitePart.vertex));
    size_t next = 0;
    while (next < queue.length && samples.length < most) {
        Visit visit = queue.ptr[next];
        next += 1;
        float below = belowCrust(graph, visit.site);
        if (below > VOID_MARGIN_EDGES && isInSection(graph, visit.site, section)) {
            samples.append(Sample(upAt(graph, visit.site), below, visit.edges, visit.site, seen.ptr[next - 1]));
            foreach (axis; axesAt(graph, visit.site)) {
                SiteFrame beside = nextVertex(graph, axis);
                ulong vertex = graph.view.ensureSiteHash(beside, SitePart.vertex);
                if (!isSeen(seen.slice(), vertex)) {
                    seen.append(vertex);
                    queue.append(Visit(beside, visit.edges + 1));
                }
            }
        }
    }
    queue.release();
    seen.release();
}
