module app.scripts.ways;

import core.stdc.math : cosh, fabs;
import core.stdc.stdlib : calloc, free;
import app.caves : CaveCell, Ledges, WalkSpread, cellFloor, standingUnder, walkFrom;
import app.script : Script, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import climb = app.scripts.climb;
import app.scripts.grounds : liftedAlong;
import app.scripts.structure_lattice : OPEN_BAND, WalkProof, walkAlong;
import app.scripts.tests : apartOn;
import walk = app.scripts.walk;
import app.scripts.walk : ensureVertex;
import app.scripts.wilds : WILD_STEP;
import app.trunks : isInWell;
import app.voidregions : Step, besideSteps;
import app.voidsites : AXES, Sample, Section, axesAt, belowCrust, isSeen, nextVertex, planeHeightOf = heightOf, sampleVoid, seedUnderSpawn, upAt;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.units : Length, Time;
import common.character.controller : MovementMode;
import common.content.content : contentApi;
import common.content.load : Loaded;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : edgeOf;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash, nodeToNode, turnSite;
import contract.binding : List, bound, settingsOf;
import contract.content : Content;
import contract.material : Material;
import contract.site : SitePart, Turn;
import geometry.lorentz : Point;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.lattice.regions : EdgeMemo, Memo, Nearest, REGION_REACH, fadedShare, nearestOf, richnessOf, shareFrom;
import plugins.lattice.storeys : HeightMemo, Recalled, Run, STOREYS, Storey, WayClimb = Climb, WaySettings, isLevelEdge, isWalkway, keep, recalled, runThrough, storeyOf;
import plugins.lattice.weave : HANG_CLEAR;
import plugins.pharmacology.cycles : cycleTimeOf;
import plugins.pharmacology.living : GROWN_SECONDS, growthPaceAt;
import plugins.pharmacology.state : pharmacy;
import plugins.turtle.turtle : Found, NEWEL, width;

enum string REGIONS_NODE = "lattice:regions";
enum string VINE = "base:hangvine";
enum string FRUIT = "base:hangfruit";
enum size_t MOST_WAY_KINDS = 16;
enum size_t SEARCH_SAMPLES = 800;
enum uint CROSSING_WAYS = 3;
enum int LAND_ASIDE = 7;
enum int LAND_OVER = 9;
enum float CROSSING_REACH = 9;
enum float TROD_WITHIN = 2.2f;
enum size_t TROD_SAMPLES = 400;
enum size_t LEAST_TRODDEN = 6;
enum float LAND_REACHED = 0.2f;
enum int WELL_HALF = 4;
enum int BIG_HALF = 8;
enum int STAIR_LOWEST = -8;
enum uint STAIR_LANDING_CELLS = 16;
enum uint NEWEL_CELLS = width(NEWEL) * width(NEWEL);
enum int HEADROOM = 3;
enum int VINE_FOOT = 2;
enum int VINE_TOP_BELOW = 2;
enum int VINE_OVER_LANDING = 1;
enum int VINE_STEP = 4;
enum int VINE_LOOK_BACK = 3;
enum int VINE_LOOK_UP = 8;
immutable int[2] VINE_OUT = [2, -3];
immutable int[2] VINE_ASIDE = [2, -3];
enum float STAND = 1.1f;
enum double SETTLE_SECONDS = 0.5;
enum uint WALK_EDGES = 30;
enum size_t MOST_WALKED = 600;
enum size_t LEAST_NETWORK = 30;
enum uint STARTS = 3;
enum double ALONG_PITCH = 8;
enum size_t HANG_STOP = 2;
enum float MOST_HANG_SLIP = 0.25f;
enum float LEAST_FALL_PAST = 2;
enum double VINE_PITCH = -35;

struct WayFloor {
    Material wayFloor;
}

struct WayFloors {
    List!(WayFloor, MOST_WAY_KINDS) kinds;
    WayFloor between;

    static WayFloors read(Loaded* loaded) {
        Content api = contentApi(loaded);
        return bound!WayFloors(&api, REGIONS_NODE);
    }

    bool isFloor(Material material) const {
        if (material == Material.none) {
            return false;
        } else if (material == between.wayFloor) {
            return true;
        } else {
            size_t index = 0;
            while (index < kinds.count && kinds.items[index].wayFloor != material) {
                index += 1;
            }
            return index < kinds.count;
        }
    }
}

struct Square {
    int x;
    int y;
}

struct Vine {
    SiteFrame up;
    Square at;
}

enum int MOST_CLIMB_EDGES = 3;

struct Climb {
    SiteFrame[MOST_CLIMB_EDGES + 1] frames;
    int edges;
    int length;

    int total() const {
        return edges * length;
    }

    SiteFrame high() const {
        return frames[edges];
    }

    SiteFrame frameAt(int z) const {
        return frames[lowerOf(z / length, edges)];
    }

    int within(int z) const {
        return z - lowerOf(z / length, edges) * length;
    }
}

struct Searched {
    Maybe!SiteFrame stair;
    Maybe!Vine vine;
    size_t searched;
}

struct Trail {
    SiteFrame at;
    uint tried;
}

struct Row {
    uint cells;
    float x = 0;
    float y = 0;
}

struct Stretch {
    size_t stops;
    size_t reached;
    float rose = 0;
}

struct Hang {
    size_t reached;
    float slipped = 0;
    float fell = 0;
    bool held;
}

enum string LATTICE = "lattice";
enum double LOAD_UNITS = 4;
enum size_t GRAPH_SAMPLES = 2000;
enum double MOST_VOID_SHARE = 0.5;
enum double LEAST_TOUCHED_SHARE = 0.01;
enum double LEAST_BRANCHING = 1.05;

struct RegionSettings {
    double seedOdds = 0;
    uint regionCore;
}

struct GraphWalker {
    Graph* graph;
    Memo* regionMemo;
    WaySettings ways;
    RegionSettings regions;
    int cells;
    double cellLength = 0;
    HeightMemo memo;
    EdgeMemo rawWalks;
    EdgeMemo walkways;

    Nearest seedNear(SiteFrame vertex) {
        return nearestOf!besideSteps(*regionMemo, Step(graph, vertex), vertexHashOf(vertex), REGION_REACH, regions.seedOdds);
    }

    double wayShareAt(SiteFrame vertex) {
        Nearest nearest = seedNear(vertex);
        return richnessOf(nearest, ways.wayLeast) * shareFrom(nearest, regions.regionCore, ways.wayFade);
    }

    double leastWayShare() const {
        return ways.wayLeast * fadedShare(REGION_REACH + 1, regions.regionCore, ways.wayFade);
    }

    static GraphWalker make(ref Graph graph, Loaded* loaded) {
        GraphWalker made;
        Content api = contentApi(loaded);
        made.graph = &graph;
        made.regionMemo = cast(Memo*) calloc(1, Memo.sizeof);
        made.ways = settingsOf!WaySettings(&api, LATTICE);
        made.regions = settingsOf!RegionSettings(&api, LATTICE);
        made.cells = edgeCells(graph.layout.dimension);
        made.cellLength = graph.view.edgeOf() / made.cells;
        return made;
    }

    void release() {
        free(regionMemo);
    }

    double heightOf(SiteFrame vertex) {
        ulong hash = vertexHashOf(vertex);
        Recalled known = recalled(memo, hash);
        if (known.found == Found.some) {
            return known.height;
        } else {
            double height = planeHeightOf(*graph, vertex) / cellLength;
            keep(memo, hash, height);
            return height;
        }
    }

    SiteFrame[AXES] edgesAt(SiteFrame vertex) {
        return axesAt(*graph, vertex);
    }

    SiteFrame onwardOf(SiteFrame edge) {
        return nextVertex(*graph, edge);
    }

    SiteFrame reversedOf(SiteFrame frame) {
        return graph.view.turnSite(graph.view.turnSite(frame, Turn.pitchUp), Turn.pitchUp);
    }

    SiteFrame backOf(SiteFrame edge) {
        return reversedOf(onwardOf(edge));
    }

    ulong edgeHashOf(SiteFrame edge) {
        return graph.view.ensureSiteHash(edge, SitePart.edge);
    }

    ulong vertexHashOf(SiteFrame vertex) {
        return graph.view.ensureSiteHash(vertex, SitePart.vertex);
    }

    bool isOpenAt(SiteFrame vertex, double height) {
        double below = belowCrust(*graph, vertex);
        return below * cells > HANG_CLEAR && below < ways.brokenTop && !isInWell(*graph, upAt(*graph, vertex));
    }
}

struct Reach {
    size_t read;
    size_t touched;
    size_t ends;
    size_t excess;

    double branching() const {
        return cast(double) excess / higherOf(ends, 1);
    }

    double share() const {
        return cast(double) touched / higherOf(read, 1);
    }

    double waysOn() const {
        return cast(double) ends / higherOf(touched, 1);
    }
}

struct WaysAt {
    SiteFrame[AXES] onto;
    uint count;
}

WaysAt waysOf(ref GraphWalker walker, SiteFrame vertex) {
    WaysAt made;
    foreach (edge; walker.edgesAt(vertex)) {
        if (isWalkway(walker, edge) || runThrough(walker, edge).climb != WayClimb.none) {
            made.onto[made.count] = walker.onwardOf(edge);
            made.count += 1;
        }
    }
    return made;
}

struct RuleWalked {
    uint deepest;
    size_t vertices;
}

RuleWalked walkRule(ref GraphWalker walker, SiteFrame start, ref Array!ulong walked) {
    Array!Trail path;
    Array!ulong seen;
    path.append(Trail(start, 0));
    seen.append(walker.vertexHashOf(start));
    RuleWalked made;
    while (path.length > 0 && made.deepest < WALK_EDGES && seen.length < MOST_WALKED) {
        Trail* top = &path.ptr[path.length - 1];
        WaysAt ways = waysOf(walker, top.at);
        if (top.tried == ways.count) {
            path.resize(path.length - 1);
        } else {
            SiteFrame next = ways.onto[top.tried];
            top.tried += 1;
            ulong vertex = walker.vertexHashOf(next);
            if (!isSeen(seen.slice(), vertex)) {
                seen.append(vertex);
                path.append(Trail(next, 0));
                if (path.length - 1 > made.deepest) {
                    made.deepest = cast(uint)(path.length - 1);
                }
            }
        }
    }
    made.vertices = seen.length;
    walked.appendAll(seen.slice());
    path.release();
    seen.release();
    return made;
}

size_t indexOf(const(Sample)[] samples, ulong vertex) {
    size_t index = 0;
    while (index < samples.length && samples[index].vertex != vertex) {
        index += 1;
    }
    return index;
}

size_t rootOf(ref Array!size_t parents, size_t index) {
    size_t at = index;
    while (parents.ptr[at] != at) {
        at = parents.ptr[at];
    }
    return at;
}

double coshFromSeed(ref Graph graph, Position seed, Position at) {
    Point!float there = graph.ownView.nodeToNode(graph.slotOf(at.node).value, graph.slotOf(seed.node).value) * at.local * Point!float.origin();
    Point!float here = seed.local * Point!float.origin();
    return here.coshDistance(there);
}

void waysGraph(ref Script world, SiteFrame seed, const(Sample)[] samples, const(Sample)[] whole) {
    Graph* graph = &world.game.world.graph;
    GraphWalker walker = GraphWalker.make(*graph, world.game.loaded);
    Position from = ensureVertex(*graph, seed);
    double loadCosh = cosh(LOAD_UNITS);
    size_t[STOREYS] inStorey;
    size_t levelEnds = 0;
    size_t touched = 0;
    size_t near = 0;
    size_t nearTouched = 0;
    size_t wayEnds = 0;
    size_t wayExcess = 0;
    size_t levelExcess = 0;
    size_t levelVertices = 0;
    Reach core;
    Reach outer;
    Array!size_t parents;
    foreach (index; 0 .. samples.length) {
        parents.append(index);
    }
    foreach (index, ref sample; samples) {
        Storey storey = storeyOf(walker.heightOf(sample.at), walker.cells, walker.ways);
        if (storey.found == Found.some) {
            inStorey[storey.index] += 1;
        }
        uint level = 0;
        foreach (edge; walker.edgesAt(sample.at)) {
            if (isLevelEdge(walker, edge)) {
                level += 1;
            }
        }
        if (level > 0) {
            levelVertices += 1;
            levelEnds += level;
            levelExcess += level * (level - 1);
        }
        WaysAt ways = waysOf(walker, sample.at);
        bool isNear = coshFromSeed(*graph, from, ensureVertex(*graph, sample.at)) < loadCosh;
        if (isNear) {
            near += 1;
        }
        Nearest region = walker.seedNear(sample.at);
        if (region.found == Found.none) {
            outer.read += 1;
        } else if (region.distance <= walker.regions.regionCore) {
            core.read += 1;
        }
        if (ways.count > 0 && region.found == Found.none) {
            outer.touched += 1;
            outer.ends += ways.count;
        } else if (ways.count > 0 && region.distance <= walker.regions.regionCore) {
            core.touched += 1;
            core.ends += ways.count;
            core.excess += ways.count * (ways.count - 1);
        }
        if (ways.count > 0) {
            touched += 1;
            wayEnds += ways.count;
            wayExcess += ways.count * (ways.count - 1);
            if (isNear) {
                nearTouched += 1;
            }
            foreach (onto; ways.onto[0 .. ways.count]) {
                size_t other = indexOf(samples, walker.vertexHashOf(onto));
                if (other < samples.length) {
                    parents.ptr[rootOf(parents, index)] = rootOf(parents, other);
                }
            }
        }
    }
    size_t pieces = 0;
    foreach (index, ref sample; samples) {
        if (rootOf(parents, index) == index && waysOf(walker, sample.at).count > 0) {
            pieces += 1;
        }
    }
    Array!ulong walked;
    uint starts = 0;
    uint endless = 0;
    uint deepest = 0;
    size_t largest = 0;
    size_t index = 0;
    while (starts < STARTS && index < samples.length) {
        Sample sample = samples[index];
        index += 1;
        if (!isSeen(walked.slice(), sample.vertex) && waysOf(walker, sample.at).count > 0) {
            RuleWalked made = walkRule(walker, sample.at, walked);
            starts += 1;
            if (made.vertices > largest) {
                largest = made.vertices;
            }
            if (made.deepest > deepest) {
                deepest = made.deepest;
            }
            if (made.deepest >= WALK_EDGES) {
                endless += 1;
            }
        }
    }
    double share = cast(double) touched / samples.length;
    double branching = cast(double) wayExcess / higherOf(wayEnds, 1);
    double levelBranching = cast(double) levelExcess / higherOf(levelEnds, 1);
    size_t wholeTouched = 0;
    foreach (ref sample; whole) {
        if (waysOf(walker, sample.at).count > 0) {
            wholeTouched += 1;
        }
    }
    double wholeShare = cast(double) wholeTouched / higherOf(whole.length, 1);
    world.claim(Topic.structures, "The ways of the void's structured section keep to its storeys and branch on within a place while most of the void's height stays empty: among the vertices of the open void between the crust and the abyss nearest spawn, those a walkway, stair or vine touches are fewer than one in two; among those of the structured section above the broken void they are more than one in a hundred; in the core of a place a way reached along a way goes on, on average, by more than one way; and the ways thin out away from the places of the void: a larger share of the vertices in the core of a place is touched by a way than of those beyond every place's reach, and a touched vertex there has more ways on from it.", whole.length > 0 && wholeShare < MOST_VOID_SHARE && share > LEAST_TOUCHED_SHARE && core.branching() > LEAST_BRANCHING && core.touched > 0 && outer.read > 0 && core.share() > outer.share() && core.waysOn() > outer.waysOn(), Measure.of("vertices in the core of a place", core.read), Measure.of("share of them touched", core.share()), Measure.of("ways on from each touched", core.waysOn()), Measure.of("vertices beyond every place's reach", outer.read), Measure.of("share of them touched", outer.share()), Measure.of("ways on from each touched", outer.waysOn()), Measure.of("vertices of the whole void read", whole.length), Measure.of("of those touched by a way", wholeTouched), Measure.of("share of the whole void touched", wholeShare), Measure.of("vertices read", samples.length), Measure.of("in the upper storey", inStorey[0]), Measure.of("in the lower storey", inStorey[1]), Measure.of("with a level edge", levelVertices), Measure.of("level edges on from a level edge", levelBranching), Measure.of("touched by a way", touched), Measure.of("share", share), Measure.of("ways on from a way", branching), Measure.of("within the load radius of the first", near), Measure.of("of those touched", nearTouched), Measure.of("separate pieces among them", pieces));
    world.claim(Topic.navigation, "The structured section's ways, as the rule lays them, keep finding a way on: from starts on separate pieces near spawn, a walk along walkways, stairs and vines that turns back only at dead ends reaches thirty vertices or more from at least one of them.", starts == STARTS && largest >= LEAST_NETWORK, Measure.of("starts", starts), Measure.of("walks past thirty edges", endless), Measure.of("most edges out", deepest), Measure.of("vertices reached by the largest walk", largest));
    walked.release();
    parents.release();
    walker.release();
}

Material heldAt(ref Script world, SiteFrame frame, int x, int y, int z) {
    Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, frame, x, y, z));
    if (held.exists) {
        return held.value;
    } else {
        return Material.none;
    }
}

bool isFloorAt(ref Script world, ref const WayFloors floors, SiteFrame frame, int x, int y, int z) {
    return floors.isFloor(heldAt(world, frame, x, y, z));
}

bool isVineAt(ref Script world, SiteFrame frame, Square at, int z) {
    Material held = heldAt(world, frame, at.x, at.y, z);
    return held == world.game.materialNamed(VINE) || held == world.game.materialNamed(FRUIT);
}

Maybe!Square vineSquareAt(ref Script world, SiteFrame frame, int z) {
    Maybe!Square found;
    foreach (away; VINE_OUT) {
        foreach (aside; VINE_ASIDE) {
            Square[2] candidates = [Square(away, aside), Square(aside, away)];
            foreach (candidate; candidates) {
                if (!found.exists && isVineAt(world, frame, candidate, z)) {
                    found = Maybe!Square.of(candidate);
                }
            }
        }
    }
    return found;
}

void generateAround(ref Script world, SiteFrame vertex) {
    world.game.generateWithin(walk.ensureVertex(world.game.world.graph, vertex), world.game.blockLength());
}

Maybe!CaveCell landNear(ref Script world, SiteFrame up) {
    Graph* graph = &world.game.world.graph;
    Position vertex = ensureVertex(*graph, up);
    Maybe!CaveCell found;
    float nearest = CROSSING_REACH * world.game.blockLength().value;
    foreach (x; -LAND_ASIDE .. LAND_ASIDE + 1) {
        foreach (y; -LAND_ASIDE .. LAND_ASIDE + 1) {
            Maybe!CaveCell under = (*graph).standingUnder(walk.cellPosition(world, up, x, y, LAND_OVER));
            if (under.exists) {
                float away = apartOn(world, vertex, (*graph).cellFloor(under.value));
                if (away < nearest) {
                    nearest = away;
                    found = under;
                }
            }
        }
    }
    return found;
}

struct Trodden {
    WalkSpread spread;
    size_t vertices;
    size_t ways;
    size_t broken;
    size_t farthest;
    float far = 0;
}

bool isReachedAt(ref Script world, ref const WalkSpread spread, Position vertex) {
    Graph* graph = &world.game.world.graph;
    float reach = CROSSING_REACH * world.game.blockLength().value;
    size_t index = 0;
    while (index < spread.cells.length && !(apartOn(world, vertex, (*graph).cellFloor(spread.cells.ptr[index].cell)) < reach)) {
        index += 1;
    }
    return index < spread.cells.length;
}

uint walkwaysAt(ref GraphWalker walker, SiteFrame at) {
    uint count = 0;
    foreach (edge; walker.edgesAt(at)) {
        if (isWalkway(walker, edge)) {
            count += 1;
        }
    }
    return count;
}

Maybe!SiteFrame crossingNear(ref Script world, SiteFrame seed) {
    Graph* graph = &world.game.world.graph;
    GraphWalker walker = GraphWalker.make(*graph, world.game.loaded);
    Array!Sample samples;
    sampleVoid(*graph, seed, SEARCH_SAMPLES, samples, Section.structured);
    Maybe!SiteFrame found;
    size_t index = 0;
    while (!found.exists && index < samples.length) {
        if (walkwaysAt(walker, samples.ptr[index].at) >= CROSSING_WAYS) {
            found = Maybe!SiteFrame.of(samples.ptr[index].up);
        }
        index += 1;
    }
    samples.release();
    walker.release();
    return found;
}

Trodden treadFrom(ref Script world, SiteFrame crossing, CaveCell start) {
    Graph* graph = &world.game.world.graph;
    Trodden made;
    walkFrom(*graph, start, OPEN_BAND, Ledges.taken, made.spread);
    Position from = ensureVertex(*graph, crossing);
    foreach (index, ref walked; made.spread.cells.slice()) {
        float away = apartOn(world, from, (*graph).cellFloor(walked.cell));
        if (away > made.far && away < TROD_WITHIN) {
            made.far = away;
            made.farthest = index;
        }
    }
    GraphWalker walker = GraphWalker.make(*graph, world.game.loaded);
    Array!Sample samples;
    sampleVoid(*graph, crossing, TROD_SAMPLES, samples, Section.structured);
    foreach (ref sample; samples.slice()) {
        Position vertex = ensureVertex(*graph, sample.at);
        if (apartOn(world, from, vertex) < TROD_WITHIN && isReachedAt(world, made.spread, vertex)) {
            made.vertices += 1;
            foreach (edge; walker.edgesAt(sample.at)) {
                Position next = ensureVertex(*graph, walker.onwardOf(edge));
                if (isWalkway(walker, edge) && apartOn(world, from, next) < TROD_WITHIN) {
                    made.ways += 1;
                    if (!isReachedAt(world, made.spread, next)) {
                        made.broken += 1;
                    }
                }
            }
        }
    }
    samples.release();
    walker.release();
    return made;
}

void waysTrodden(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    Maybe!SiteFrame seed = seedUnderSpawn(*graph, Section.structured);
    world.check(seed.exists, "no vertex under a ground vertex near spawn lies in the open void");
    if (seed.exists) {
        Maybe!SiteFrame crossing = crossingNear(world, seed.value);
        world.check(crossing.exists, "no crossing of the ways lies near spawn");
        if (crossing.exists) {
            world.game.generateWithin(ensureVertex(*graph, crossing.value), Length(TROD_WITHIN + 1));
            Maybe!CaveCell start = landNear(world, crossing.value);
            world.check(start.exists, "no land lies where the ways cross");
            if (start.exists) {
                Trodden trod = treadFrom(world, crossing.value, start.value);
                world.claim(Topic.structures, "The hanging ways are land that can be walked: from a crossing near spawn a body gets on foot along every way between two crossings, however it winds, to the crossing at its other end.", trod.ways >= LEAST_TRODDEN && trod.broken == 0, Measure.of("crossings reached", trod.vertices), Measure.of("ways looked at from their ends", trod.ways), Measure.of("not joined", trod.broken), Measure.of("cells walked", trod.spread.cells.length));
                if (!world.isFailed) {
                    WalkProof proof = walkAlong(world, trod.spread, trod.farthest, OPEN_BAND);
                    world.claim(Topic.structures, "A body walks along the hanging ways from a crossing to a place more than an edge away without falling off.", !world.isFailed && trod.far > graph.view.edgeOf() && proof.left < LAND_REACHED, Measure.of("this far away", trod.far), Measure.of("waypoints", proof.waypoints), Measure.of("slips", proof.slips), Measure.of("ended this far from it", proof.left));
                }
                trod.spread.release();
            }
        }
    }
}

bool isWithin(int at, int half) {
    return at >= -half && at < half;
}

void waysEndless(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    Maybe!SiteFrame seed = seedUnderSpawn(*graph, Section.structured);
    world.check(seed.exists, "no vertex under a ground vertex near spawn lies in the open void");
    if (seed.exists) {
        Array!Sample all;
        sampleVoid(*graph, seed.value, GRAPH_SAMPLES, all, Section.structured);
        Array!Sample whole;
        Maybe!SiteFrame middle = seedUnderSpawn(*graph, Section.whole);
        if (middle.exists) {
            sampleVoid(*graph, middle.value, GRAPH_SAMPLES, whole, Section.whole);
        }
        waysGraph(world, seed.value, all.slice(), whole.slice());
        whole.release();
        all.release();
    }
}

bool isOutside(int at) {
    return at == VINE_OUT[0] || at == VINE_OUT[1];
}

bool isAside(int at) {
    return at == VINE_ASIDE[0] || at == VINE_ASIDE[1];
}

bool isVineColumn(Square at) {
    return isOutside(at.x) && isAside(at.y);
}

int inwardBy(int at, int steps) {
    if (at < 0) {
        return at + steps;
    } else {
        return at - steps;
    }
}

Square besideVine(Square vine, int steps) {
    return Square(inwardBy(vine.x, steps), inwardBy(vine.y, steps));
}

Climb climbOf(ref Script world, SiteFrame up) {
    generateAround(world, up);
    Content api = contentApi(world.game.loaded);
    Climb rope;
    rope.edges = lowerOf(cast(int) settingsOf!WaySettings(&api, LATTICE).climbEdges, MOST_CLIMB_EDGES);
    rope.length = edgeCells(world.game.world.graph.layout.dimension);
    rope.frames[0] = up;
    foreach (index; 1 .. rope.edges + 1) {
        rope.frames[index] = nextVertex(world.game.world.graph, rope.frames[index - 1]);
        generateAround(world, rope.frames[index]);
    }
    return rope;
}

bool isVineOnClimb(ref Script world, Climb rope, Square at, int z) {
    return isVineAt(world, rope.frameAt(z), at, rope.within(z));
}

Position standingOnClimb(ref Script world, Climb rope, Square at, int z) {
    return standing(world, rope.frameAt(z), at.x + 0.5f, at.y + 0.5f, rope.within(z));
}

Maybe!Square vineNear(ref Script world, Climb rope, Square from, int z) {
    if (isVineOnClimb(world, rope, from, z)) {
        return Maybe!Square.of(from);
    } else {
        Maybe!Square found;
        foreach (dx; -1 .. 2) {
            foreach (dy; -1 .. 2) {
                Square candidate = Square(from.x + dx, from.y + dy);
                if (!found.exists && isVineOnClimb(world, rope, candidate, z)) {
                    found = Maybe!Square.of(candidate);
                }
            }
        }
        return found;
    }
}

Maybe!Square vineHead(ref Script world, Climb rope, Square foot) {
    Maybe!Square at = Maybe!Square.of(foot);
    int z = VINE_FOOT;
    while (at.exists && z < rope.total() - VINE_TOP_BELOW) {
        z += 1;
        at = vineNear(world, rope, at.value, z);
    }
    return at;
}

Maybe!Square vineUp(ref Script world, ref const WayFloors floors, SiteFrame up) {
    Maybe!Square foot = vineSquareAt(world, up, VINE_FOOT);
    if (!foot.exists) {
        return foot;
    } else {
        Square landing = besideVine(foot.value, 1);
        Climb rope = climbOf(world, up);
        Maybe!Square head = vineHead(world, rope, foot.value);
        if (isFloorAt(world, floors, up, landing.x, landing.y, 0) && head.exists && isVineColumn(head.value) && isFloorAt(world, floors, rope.high(), besideVine(head.value, 1).x, besideVine(head.value, 1).y, 0)) {
            return foot;
        } else {
            return Maybe!Square.init;
        }
    }
}

Row treadRowOf(ref Script world, ref const WayFloors floors, SiteFrame up, int z) {
    Row row;
    float sumX = 0;
    float sumY = 0;
    foreach (x; -WELL_HALF .. WELL_HALF) {
        foreach (y; -WELL_HALF .. WELL_HALF) {
            if (isFloorAt(world, floors, up, x, y, z)) {
                sumX += x + 0.5f;
                sumY += y + 0.5f;
                row.cells += 1;
            }
        }
    }
    if (row.cells > 0) {
        row.x = sumX / row.cells;
        row.y = sumY / row.cells;
    }
    return row;
}

bool isNewelAt(ref Script world, ref const WayFloors floors, SiteFrame up, int z) {
    uint cells = 0;
    foreach (x; NEWEL.low .. NEWEL.high + 1) {
        foreach (y; NEWEL.low .. NEWEL.high + 1) {
            if (isFloorAt(world, floors, up, x, y, z)) {
                cells += 1;
            }
        }
    }
    return cells == NEWEL_CELLS;
}

bool isStairBelow(ref Script world, ref const WayFloors floors, SiteFrame up) {
    int z = STAIR_LOWEST;
    while (z < 0 && isNewelAt(world, floors, up, z) && treadRowOf(world, floors, up, z).cells > NEWEL_CELLS) {
        z += 1;
    }
    return z == 0;
}

Searched findWays(ref Script world, ref const WayFloors floors) {
    Graph* graph = &world.game.world.graph;
    Searched found;
    Maybe!SiteFrame seed = seedUnderSpawn(*graph, Section.structured);
    world.check(seed.exists, "no vertex under a ground vertex near spawn lies in the open void");
    if (seed.exists) {
        Array!Sample samples;
        sampleVoid(*graph, seed.value, SEARCH_SAMPLES, samples, Section.structured);
        size_t index = 0;
        while (index < samples.length && !(found.stair.exists && found.vine.exists)) {
            SiteFrame up = samples.ptr[index].up;
            generateAround(world, up);
            if (!found.vine.exists) {
                Maybe!Square vine = vineUp(world, floors, up);
                if (vine.exists) {
                    found.vine = Maybe!Vine.of(Vine(up, vine.value));
                }
            }
            if (!found.stair.exists && isStairBelow(world, floors, up)) {
                found.stair = Maybe!SiteFrame.of(up);
            }
            index += 1;
        }
        found.searched = index;
        samples.release();
    }
    return found;
}

Position standing(ref Script world, SiteFrame frame, float x, float y, int z) {
    return walk.columnPosition(world, frame, x, y, z + STAND);
}

void standOn(ref Script world, Position at) {
    world.mode(MovementMode.noclip);
    world.game.placeAt(at, Length(0));
    world.mode(MovementMode.walk);
    world.wait(SETTLE_SECONDS);
}

Stretch follow(ref Script world, const(Position)[] stops) {
    Stretch made;
    made.stops = stops.length;
    if (stops.length > 1) {
        standOn(world, stops[0]);
        float from = world.altitude().value;
        made.reached = 1 + climb.followStops(world, stops[1 .. $]);
        world.wait(SETTLE_SECONDS);
        world.takeFailure();
        world.releaseAll();
        made.rose = world.altitude().value - from;
    }
    return made;
}

Hang hangOn(ref Script world, const(Position)[] stops) {
    Hang hang;
    if (stops.length > HANG_STOP + 2) {
        standOn(world, stops[0]);
        hang.reached = 1 + climb.followStops(world, stops[1 .. HANG_STOP + 1]);
        world.releaseAll();
        world.wait(SETTLE_SECONDS);
        float from = world.altitude().value;
        world.wait(SETTLE_SECONDS);
        hang.held = climb.isHolding(world);
        hang.slipped = from - world.altitude().value;
        world.game.placeAt(stops[stops.length - 3], Length(0));
        float placed = world.altitude().value;
        world.wait(SETTLE_SECONDS);
        hang.fell = placed - world.altitude().value;
    }
    return hang;
}

bool isWhole(ref Script world, ref const Stretch stretch) {
    return stretch.stops > 1 && stretch.reached == stretch.stops && world.isOnGround();
}

bool isClearOver(ref Script world, SiteFrame up, int x, int y) {
    int z = 1;
    while (z <= HEADROOM && heldAt(world, up, x, y, z) == Material.none) {
        z += 1;
    }
    return z > HEADROOM;
}

Position besideLane(ref Script world, SiteFrame up, Row landing, Row lane, int z) {
    if (fabs(landing.x) > fabs(landing.y)) {
        return standing(world, up, landing.x, lane.y, z);
    } else {
        return standing(world, up, lane.x, landing.y, z);
    }
}

void stairStops(ref Script world, ref const WayFloors floors, SiteFrame up, ref Array!Position stops) {
    generateAround(world, up);
    Row[-STAIR_LOWEST] rows;
    foreach (index, ref row; rows) {
        row = treadRowOf(world, floors, up, STAIR_LOWEST + cast(int) index);
    }
    foreach (index, row; rows) {
        int z = STAIR_LOWEST + cast(int) index;
        if (row.cells == STAIR_LANDING_CELLS) {
            if (index > 0) {
                stops.append(besideLane(world, up, row, rows[index - 1], z));
            }
            if (index + 1 < rows.length) {
                stops.append(besideLane(world, up, row, rows[index + 1], z));
            }
        } else if (row.cells > 0) {
            stops.append(standing(world, up, row.x, row.y, z));
        }
    }
    Row last = rows[$ - 1];
    Maybe!Square landing;
    float nearest = float.infinity;
    foreach (x; -BIG_HALF .. BIG_HALF) {
        foreach (y; -BIG_HALF .. BIG_HALF) {
            float dx = x + 0.5f - last.x;
            float dy = y + 0.5f - last.y;
            if (!(isWithin(x, WELL_HALF) && isWithin(y, WELL_HALF)) && dx * dx + dy * dy < nearest && heldAt(world, up, x, y, 0) != Material.none && isClearOver(world, up, x, y)) {
                nearest = dx * dx + dy * dy;
                landing = Maybe!Square.of(Square(x, y));
            }
        }
    }
    if (landing.exists) {
        stops.append(standing(world, up, landing.value.x + 0.5f, landing.value.y + 0.5f, 0));
    }
}

void vineStops(ref Script world, Vine vine, ref Array!Position stops) {
    Climb rope = climbOf(world, vine.up);
    Square landing = besideVine(vine.at, 1);
    stops.append(standing(world, vine.up, landing.x + 0.5f, landing.y + 0.5f, 0));
    Maybe!Square at = Maybe!Square.of(vine.at);
    int z = VINE_FOOT;
    int over = rope.total() + VINE_OVER_LANDING;
    while (at.exists && z < over) {
        if (z % VINE_STEP == 0 && z < rope.total() - VINE_TOP_BELOW) {
            stops.append(standingOnClimb(world, rope, at.value, z));
        }
        z += 1;
        at = vineNear(world, rope, at.value, z);
    }
    if (at.exists) {
        stops.append(standingOnClimb(world, rope, at.value, over));
        Square onto = besideVine(at.value, 1);
        stops.append(standing(world, rope.high(), onto.x + 0.5f, onto.y + 0.5f, 0));
    }
}

void waysWalked(ref Script world) {
    world.defaultWorld();
    WayFloors floors = WayFloors.read(world.game.loaded);
    Searched found = findWays(world, floors);
    world.check(found.stair.exists && found.vine.exists, "among %zu vertices of the open void nearest spawn: a stair %d, a vine %d", found.searched, cast(int) found.stair.exists, cast(int) found.vine.exists);
    if (!world.isFailed) {
        Array!Position stops;
        stairStops(world, floors, found.stair.value, stops);
        Stretch stair = follow(world, stops.slice());
        bool climbed = isWhole(world, stair);
        stops.clear();
        vineStops(world, found.vine.value, stops);
        Stretch vine = follow(world, stops.slice());
        bool vined = isWhole(world, vine);
        world.claim(Topic.structures, "A body goes from one storey of the void's ways to the next near spawn: it climbs a stair from under a crossing tread by tread onto the land round its well, and climbs a vine from one landing to the landing above, stepping off it there.", climbed && vined, Measure.of("vertices searched", found.searched), Measure.of("stair stops", stair.stops), Measure.of("stair stops reached", stair.reached), Measure.of("cells the stair rose", stair.rose), Measure.of("vine stops", vine.stops), Measure.of("vine stops reached", vine.reached), Measure.of("cells the vine rose", vine.rose));
        Hang hang = hangOn(world, stops.slice());
        float block = world.game.blockLength().value;
        world.claim(Topic.structures, "A vine holds a body that has taken hold of it and lets one fall that has not: a body that climbs a vine in the void and lets go of every key stays where it is on the vine, and a body put beside the same vine with no key held falls past it.", hang.held && hang.slipped < MOST_HANG_SLIP * block && hang.fell > LEAST_FALL_PAST * block, Measure.of("stops reached before letting go", hang.reached), Measure.of("blocks slipped with no key held", hang.slipped / block), Measure.of("still holding", cast(size_t) hang.held), Measure.of("blocks fallen when put beside it", hang.fell / block));
        stops.release();
    }
}

enum double MEND_SLACK = 2;

Position cellOnClimb(ref Script world, Climb rope, Square at, int z) {
    return walk.cellPosition(world, rope.frameAt(z), at.x, at.y, rope.within(z));
}

void vineCells(ref Script world, Vine vine, ref Array!Position cells) {
    Climb rope = climbOf(world, vine.up);
    Maybe!Square at = Maybe!Square.of(vine.at);
    int z = VINE_FOOT;
    while (at.exists) {
        cells.append(cellOnClimb(world, rope, at.value, z));
        z += 1;
        at = vineNear(world, rope, at.value, z);
    }
}

bool isStrandHeld(ref Script world, Position at) {
    Maybe!Material held = walk.generatedAt(world, at);
    return held.exists && (held.value == world.game.materialNamed(VINE) || held.value == world.game.materialNamed(FRUIT));
}

uint heldOf(ref Script world, const(Position)[] cells) {
    uint held = 0;
    foreach (at; cells) {
        if (isStrandHeld(world, at)) {
            held += 1;
        }
    }
    return held;
}

void vineKept(ref Script world) {
    world.defaultWorld();
    WayFloors floors = WayFloors.read(world.game.loaded);
    Searched found = findWays(world, floors);
    world.check(found.vine.exists, "no vine climbs from a vertex's landing to the landing above among %zu vertices of the open void nearest spawn", found.searched);
    if (!world.isFailed) {
        Vine vine = found.vine.value;
        Array!Position cells;
        vineCells(world, vine, cells);
        Square landing = besideVine(vine.at, 1);
        standOn(world, standing(world, vine.up, landing.x + 0.5f, landing.y + 0.5f, 0));
        Maybe!BlockSpot cut = spotAt(world.game, cells.ptr[cells.length / 2]);
        world.check(cut.exists && heldOf(world, cells.slice()) == cells.length, "the vine found is not whole where the body stands beside its foot: %u of %zu cells", heldOf(world, cells.slice()), cells.length);
        if (!world.isFailed) {
            float pace = growthPaceAt(world.game, cut.value.chunk, cut.value.cell);
            double cycle = world.game.pharmacy.habits.cycleTimeOf(world.game.materialNamed(VINE)).value / pace;
            uint samples = 0;
            uint whole = 0;
            Time start = world.time();
            while ((world.time() - start).value < cycle && !world.isFailed) {
                world.step(WILD_STEP);
                samples += 1;
                if (heldOf(world, cells.slice()) == cells.length) {
                    whole += 1;
                }
            }
            Material broken = world.game.materialAt(cut.value.chunk, cut.value.cell).value;
            world.game.world.setVoxel(cut.value.chunk, coordsOfBlock(world.game, cut.value), Material.none);
            world.game.collectBroken(world.game.inventory, cut.value.chunk, cut.value.cell, broken);
            world.step(WILD_STEP);
            bool gone = !isStrandHeld(world, cells.ptr[cells.length / 2]);
            uint left = heldOf(world, cells.slice());
            double growing = GROWN_SECONDS.value / pace;
            Time cutAt = world.time();
            Maybe!double back;
            while (!back.exists && (world.time() - cutAt).value < growing + MEND_SLACK && !world.isFailed) {
                world.step(WILD_STEP);
                if (heldOf(world, cells.slice()) == cells.length) {
                    back = Maybe!double.of((world.time() - cutAt).value);
                }
            }
            double backAfter = -1;
            if (back.exists) {
                backAfter = back.value;
            }
            bool timely = back.exists && fabs(back.value - growing) <= MEND_SLACK;
            world.claim(Topic.structures, "A climbing vine of the void's ways is kept whole: tied at its top to what no vine grows on, no cell of it dies back through a whole life cycle of the hanging vines, and a cell cut from it is gone at once and grows back one growing time later at the place's pace.", samples > 0 && whole == samples && gone && left + 1 == cells.length && timely, Measure.of("vine cells", cells.length), Measure.of("seconds watched", cycle), Measure.of("seconds it stood whole", whole), Measure.of("cells standing just after the cut", left), Measure.of("growing time at the place's pace (seconds)", growing), Measure.of("seconds until whole again", backAfter));
        }
        cells.release();
    }
}

void wayAlongView(ref Script view) {
    view.defaultWorld();
    Graph* graph = &view.game.world.graph;
    Maybe!SiteFrame seed = seedUnderSpawn(*graph, Section.structured);
    view.check(seed.exists, "no vertex under a ground vertex near spawn lies in the open void");
    if (seed.exists) {
        Maybe!SiteFrame crossing = crossingNear(view, seed.value);
        view.check(crossing.exists, "no crossing of the ways lies near spawn");
        if (crossing.exists) {
            generateAround(view, crossing.value);
            Maybe!CaveCell start = landNear(view, crossing.value);
            view.check(start.exists, "no land lies where the ways cross");
            if (start.exists) {
                Position floor = (*graph).cellFloor(start.value);
                standOn(view, liftedAlong(view, floor, (*graph).ensureGravityAt(floor).up, STAND * view.game.blockLength().value));
                GraphWalker walker = GraphWalker.make(*graph, view.game.loaded);
                foreach (edge; walker.edgesAt(crossing.value)) {
                    if (isWalkway(walker, edge)) {
                        view.look(climb.waypointTo(view, ensureVertex(*graph, walker.onwardOf(edge))).yaw, degrees(ALONG_PITCH));
                    }
                }
                walker.release();
            }
        }
    }
    view.step();
}

void wayVineView(ref Script view) {
    view.defaultWorld();
    WayFloors floors = WayFloors.read(view.game.loaded);
    Searched found = findWays(view, floors);
    view.check(found.vine.exists, "no vine climbs from a vertex's landing to the landing above among %zu vertices of the open void nearest spawn", found.searched);
    if (!view.isFailed) {
        Vine vine = found.vine.value;
        Square stand = besideVine(vine.at, VINE_LOOK_BACK);
        standOn(view, standing(view, vine.up, stand.x + 0.5f, stand.y + 0.5f, 0));
        view.look(climb.waypointTo(view, standing(view, vine.up, vine.at.x + 0.5f, vine.at.y + 0.5f, VINE_LOOK_UP)).yaw, degrees(VINE_PITCH));
    }
    view.step();
}
