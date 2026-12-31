module check.voidsites;

import core.stdc.math : ceil;
import core.stdc.stdlib : calloc, free;
import check.script : Script;
import walk = check.walk : ensureVertex, noclip;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.vector3 : Vec3;
import client.sights : firstCorner;
import common.graph : Graph;
import base.own : Own;
import common.material : Material, materialAt;
import common.neighbors : isInside;
import common.node : Chunk, ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.horospheres : Fill, Grounds, ROOT, edgeOf, ensureGrounds;
import common.worldgen.site : SitePart, Turn;
import common.worldgen.structure : SiteFrame, ensureSiteHash, forwarded, moveToLevel, rootSite, turnSite;
import common.worldgen.tags : RoomTag;
import geometry.cube : CELL_STEPS;
import plugins.controls.keys : Key;
import plugins.lattice.regions : Memo, Nearest, REGION_REACH, kindIndexOf, nearestOf;
import plugins.lattice.storeys : WaySettings;
import plugins.lattice.weave : Lattice, Materials;
import plugins.turtle.turtle : Found;

enum int SEED_EDGES = 3;
enum float VOID_MARGIN_EDGES = 0.25f;
enum uint AXES = 6;
enum double BROKEN_TOP = WaySettings.init.brokenTop;
enum size_t MOST_PLACE_SAMPLES = 12000;

bool isDust(ref const Materials rocks, Material material) {
    size_t index = 0;
    while (index < rocks.dusts.count && rocks.dusts.at(index) != material) {
        index += 1;
    }
    return index < rocks.dusts.count;
}

bool isBoulder(ref const Materials rocks, Material material) {
    return material == rocks.boulder || isDust(rocks, material);
}

void descendBelowUnderside(ref Script world, float edges) {
    Graph* graph = &world.game.world.graph;
    Position here = world.game.characterState.position;
    float depth = graph.view.ensureUndersideAt(ROOT, here) + edges * graph.view.edgeOf();
    noclip(world, graph.view.ensurePlaneHeight(ROOT, here) + depth, Key.sink);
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

bool isInSection(ref Graph graph, SiteFrame site, Section section) {
    float depth = belowCrust(graph, site);
    final switch (section) {
        case Section.structured:
            return depth < BROKEN_TOP;
        case Section.broken:
            return depth > BROKEN_TOP;
        case Section.whole:
            return true;
    }
}

int seedEdgesOf(Section section) {
    final switch (section) {
        case Section.structured:
            return SEED_EDGES;
        case Section.broken:
        case Section.whole:
            return cast(int) ceil(BROKEN_TOP) + SEED_EDGES;
    }
}

Maybe!SiteFrame seedUnderSpawn(ref Graph graph, Section section = Section.broken) {
    Maybe!SiteFrame found;
    bool isOverVoid(SiteFrame site) {
        SiteFrame below = graph.view.moveToLevel(forwarded(graph.view.turnSite(site, Turn.pitchUp), -seedEdgesOf(section)), 0);
        if (belowCrust(graph, below) > VOID_MARGIN_EDGES && isInSection(graph, below, section)) {
            found = Maybe!SiteFrame.of(below);
        }
        return found.exists;
    }
    firstCorner!isOverVoid(graph, rootSite(graph.anchorSlot), walk.MOST_PORT_SITES);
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
    RoomTag area;
    uint distance;

    bool isSame(Regioned other) const {
        return seed == other.seed && kind == other.kind;
    }
}

struct RegionRule {
    Memo* memo;
    const(Lattice)* lattice;

    static RegionRule make(const(Lattice)* lattice) {
        return RegionRule(cast(Memo*) calloc(1, Memo.sizeof), lattice);
    }

    Regioned regionOf(ref Graph graph, SiteFrame at, ulong vertex) {
        Nearest nearest = nearestOf!besideSteps(*memo, Step(&graph, at), vertex, REGION_REACH, lattice.tuning.seedOdds);
        if (nearest.found == Found.some) {
            uint kind = cast(uint) kindIndexOf(nearest.seed, lattice.regions.kinds.slice());
            return Regioned(nearest.seed, kind, lattice.regions.kinds.slice()[kind].area, nearest.distance);
        } else {
            return Regioned(0, lattice.regions.kinds.count, RoomTag.init, REGION_REACH + 1);
        }
    }

    void release() {
        free(memo);
    }
}

enum Sought : ubyte {
    middle,
    border,
}

bool isAcross(ref Graph graph, ref RegionRule rule, SiteFrame axis, Regioned region) {
    SiteFrame beside = nextVertex(graph, axis);
    Regioned other = rule.regionOf(graph, beside, graph.view.ensureSiteHash(beside, SitePart.vertex));
    return other.distance < REGION_REACH && other.kind != region.kind && region.distance < REGION_REACH;
}

bool isSought(ref Graph graph, ref RegionRule rule, SiteFrame at, Regioned region, Sought sought) {
    final switch (sought) {
        case Sought.middle:
            return region.distance == 0;
        case Sought.border:
            SiteFrame[AXES] axes = axesAt(graph, at);
            uint index = 0;
            while (index < AXES && !isAcross(graph, rule, axes[index], region)) {
                index += 1;
            }
            return index < AXES;
    }
}

Maybe!SiteFrame placeIn(ref Script world, RoomTag wanted, Sought sought) {
    Graph* graph = &world.game.world.graph;
    Maybe!SiteFrame first = seedUnderSpawn(*graph);
    Maybe!SiteFrame found;
    if (first.exists) {
        Array!Sample samples;
        sampleVoid(*graph, first.value, MOST_PLACE_SAMPLES, samples);
        RegionRule rule = RegionRule.make(&world.content.places.lattice);
        size_t index = 0;
        while (!found.exists && index < samples.length) {
            Sample sample = samples.ptr[index];
            Regioned region = rule.regionOf(*graph, sample.at, sample.vertex);
            if (region.area == wanted && isSought(*graph, rule, sample.at, region, sought)) {
                found = Maybe!SiteFrame.of(sample.up);
            }
            index += 1;
        }
        rule.release();
        samples.release();
    }
    return found;
}

struct DustTally {
    size_t tops;
    size_t dustyTops;
    size_t unders;
    size_t dustyUnders;
    Own!size_t byDust;

    void add(ref const DustTally other) {
        tops += other.tops;
        dustyTops += other.dustyTops;
        unders += other.unders;
        dustyUnders += other.dustyUnders;
        foreach (id; 0 .. other.byDust.count) {
            byDust.reach(id) += other.byDust.at(id);
        }
    }

    Material mostDust() const {
        Material most;
        foreach (id; 0 .. byDust.count) {
            if (byDust.at(id) > byDust.at(most.id)) {
                most = materialAt(id);
            }
        }
        return most;
    }
}

double shareOf(size_t part, size_t whole) {
    return cast(double) part / higherOf(whole, cast(size_t) 1);
}

void tallyDustIn(ref Script world, ChunkSlot slot, ref const Materials rocks, ref DustTally tally) {
    Graph* graph = &world.game.world.graph;
    ubyte dimension = graph.layout.dimension;
    const(Chunk)* chunk = graph.chunks.at(slot);
    if (chunk.state == ChunkState.populated && !chunk.voxels.isUniform()) {
        Grounds grounds = graph.view.ensureGrounds(slot.slot);
        uint terrain = 0;
        while (grounds.items[terrain].fill != Fill.terrain) {
            terrain += 1;
        }
        const(Material)[] cells = chunk.voxels.cells(dimension);
        foreach (index, material; cells) {
            if (isBoulder(rocks, material)) {
                Vec3!int at = Vec3!int(cast(int)(index % dimension), cast(int)(index / dimension % dimension), cast(int)(index / (dimension * dimension)));
                Vec3!int up = CELL_STEPS[grounds.items[terrain].surface.risingNeighbor(slot.corner, graph.layout, at)];
                Vec3!int below = Vec3!int(at.x - up.x, at.y - up.y, at.z - up.z);
                Vec3!int above = Vec3!int(at.x + up.x, at.y + up.y, at.z + up.z);
                if (isInside(dimension, above) && !isBoulder(rocks, cells[cellIndex(dimension, above.x, above.y, above.z)])) {
                    tally.tops += 1;
                    if (isDust(rocks, material)) {
                        tally.dustyTops += 1;
                        tally.byDust.reach(material.id) += 1;
                    }
                }
                if (isInside(dimension, below) && !isBoulder(rocks, cells[cellIndex(dimension, below.x, below.y, below.z)])) {
                    tally.unders += 1;
                    if (isDust(rocks, material)) {
                        tally.dustyUnders += 1;
                    }
                }
            }
        }
    }
}
