module app.scripts.ways;

import core.stdc.math : cosh, fabs;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : PI, higherOf, lowerOf;
import plugins.turtle.turtle : Found;
import base.units : Length, Time;
import base.vector3 : Vec3;
import common.character.controller : MovementMode;
import core.stdc.stdlib : calloc, free;
import common.content.content : contentApi;
import common.content.load : Loaded;
import contract.content : Content;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash, nodeToNode, turnSite;
import contract.binding : List, bound, settingsOf;
import contract.material : Material;
import contract.site : SitePart, Turn;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.pharmacology.cycles : cycleTimeOf;
import plugins.pharmacology.living : GROWN_SECONDS, growthPaceAt;
import plugins.pharmacology.state : pharmacy;
import app.scripts.wilds : WILD_STEP;
import app.script : Script, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import climb = app.scripts.climb;
import walk = app.scripts.walk;
import app.voidsites : AXES, Sample, Section, axesAt, belowCrust, isSeen, nextVertex, sampleVoid, seedUnderSpawn, planeHeightOf = heightOf;
import app.scripts.walk : ensureVertex;
import geometry.lorentz : Point;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : edgeOf;
import plugins.lattice.regions : EdgeMemo, Memo, Nearest, REGION_REACH, fadedShare, nearestOf, richnessOf, shareFrom;
import plugins.lattice.storeys : HeightMemo, Recalled, Run, STOREYS, Storey, WaySettings, isLevelEdge, isWalkway, keep, recalled, runThrough, storeyOf, WayClimb = Climb;

enum string REGIONS_NODE = "lattice:regions";
enum string VINE = "base:hangvine";
enum string FRUIT = "base:hangfruit";
enum size_t MOST_WAY_KINDS = 16;
enum size_t LANDING_SAMPLES = 400;
enum size_t SEARCH_SAMPLES = 800;
enum size_t WALK_SAMPLES = 300;
enum uint LANDING_WAYS = 8;
enum float LANDING_AWAY = 1.7f;
enum int LANDING_STEPS = 3;
enum int SMALL_HALF = 2;
enum int WELL_HALF = 4;
enum int BIG_HALF = 8;
enum int EDGE_PROBE = 8;
enum int VINE_PROBE = 4;
enum int CORE_HALF = 4;
enum int STRIP_FROM = 1;
enum int STRIP_TO = 10;
enum int STRIP_EVERY = 3;
enum int STRIP_AHEAD = 20;
enum int HIGHEST_LIFT = 4;
enum int DEEPEST_SAG = -5;
enum int STAIR_LOWEST = -8;
enum uint STAIR_LANDING_CELLS = 16;
enum int HEADROOM = 3;
enum int VINE_FOOT = 2;
enum int VINE_TOP_BELOW = 2;
enum int VINE_OVER_LANDING = 1;
enum int VINE_STEP = 4;
enum int VINE_LOOK_BACK = 3;
enum int VINE_LOOK_UP = 8;
immutable int[2] VINE_OUT = [2, -3];
immutable int[2] VINE_ASIDE = [2, -3];
enum uint LEAST_TREAD_ROWS = 5;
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

enum Toward : ubyte {
    east,
    north,
    west,
    south,
}

immutable Toward[4] TOWARDS = [Toward.east, Toward.north, Toward.west, Toward.south];

struct Square {
    int x;
    int y;
}

struct Strip {
    SiteFrame up;
    Toward toward;
    int across;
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
    Maybe!Strip strip;
    Maybe!SiteFrame stair;
    Maybe!Vine vine;
    size_t searched;
}

struct Halves {
    size_t whole;
    size_t torn;
    size_t stairs;
}

struct Trail {
    SiteFrame at;
    uint tried;
    uint ways;
}

struct Walked {
    uint deepest;
    size_t vertices;
    size_t deadEnds;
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
enum double HANG_CLEAR_CELLS = 4;
enum double LOAD_UNITS = 4;
enum size_t GRAPH_SAMPLES = 2000;
enum double MOST_VOID_SHARE = 0.5;
enum double LEAST_TOUCHED_SHARE = 0.01;
enum double LEAST_BRANCHING = 1.05;

struct RegionSettings {
    double seedOdds = 0;
    uint regionCore;
}

struct VoidVertex {
    Graph* graph;
    SiteFrame at;
}

void besideEach(alias visit)(VoidVertex vertex) {
    foreach (edge; axesAt(*vertex.graph, vertex.at)) {
        SiteFrame next = nextVertex(*vertex.graph, edge);
        visit(VoidVertex(vertex.graph, next), vertex.graph.view.ensureSiteHash(next, SitePart.vertex));
    }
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
        return nearestOf!besideEach(*regionMemo, VoidVertex(graph, vertex), vertexHashOf(vertex), REGION_REACH, regions.seedOdds);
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
        return below * cells > HANG_CLEAR_CELLS && below < ways.brokenTop;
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
    path.append(Trail(start, 0, 0));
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
                path.append(Trail(next, 0, 0));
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

Square squareToward(Toward toward, int along, int across) {
    final switch (toward) {
        case Toward.east:
            return Square(along, across);
        case Toward.north:
            return Square(across, along);
        case Toward.west:
            return Square(-1 - along, across);
        case Toward.south:
            return Square(across, -1 - along);
    }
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

bool isHalfLaid(ref Script world, ref const WayFloors floors, SiteFrame up, Toward toward) {
    bool laid = true;
    foreach (along; 0 .. SMALL_HALF) {
        foreach (across; -SMALL_HALF .. SMALL_HALF) {
            Square at = squareToward(toward, along, across);
            laid = laid && floorLayerAt(world, floors, up, at.x, at.y).exists;
        }
    }
    return laid;
}

bool isLaidToward(ref Script world, ref const WayFloors floors, SiteFrame at, uint way) {
    float cell = world.game.blockLength().value;
    Position vertex = walk.ensureVertex(world.game.world.graph, at);
    Position aside = walk.hopped(world, vertex, way * 2 * PI / LANDING_WAYS, LANDING_AWAY * cell);
    Vec3!float asideUp = world.game.world.graph.ensureGravityAt(aside).up;
    int step = -LANDING_STEPS;
    bool laid = false;
    while (!laid && step <= LANDING_STEPS) {
        Maybe!Material held = walk.generatedAt(world, walk.liftedAlong(world, aside, asideUp, step * cell / 2));
        laid = held.exists && floors.isFloor(held.value);
        step += 1;
    }
    return laid;
}

bool isLandingAt(ref Script world, ref const WayFloors floors, SiteFrame up) {
    return isHalfLaid(world, floors, up, Toward.east) && isHalfLaid(world, floors, up, Toward.west) && isHalfLaid(world, floors, up, Toward.north) && isHalfLaid(world, floors, up, Toward.south);
}

void landingsWhole(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    Maybe!SiteFrame seed = seedUnderSpawn(*graph, Section.structured);
    world.check(seed.exists, "no vertex under a ground vertex near spawn lies in the open void");
    if (seed.exists) {
        WayFloors floors = WayFloors.read(world.game.loaded);
        Array!Sample samples;
        sampleVoid(*graph, seed.value, LANDING_SAMPLES, samples, Section.structured);
        Halves halves;
        foreach (ref sample; samples.slice()) {
            generateAround(world, sample.up);
            uint whole = 0;
            uint torn = 0;
            foreach (index; 0 .. LANDING_WAYS / 2) {
                bool first = isLaidToward(world, floors, sample.up, index);
                bool second = isLaidToward(world, floors, sample.up, index + LANDING_WAYS / 2);
                if (first && second) {
                    whole += 1;
                } else if (first || second) {
                    torn += 1;
                }
            }
            if (isStairBelow(world, floors, sample.up)) {
                halves.stairs += 1;
            } else if (torn > 0) {
                halves.torn += 1;
            } else if (whole > 0) {
                halves.whole += 1;
            }
        }
        world.claim(Topic.structures, "A landing where ways meet or end in the void is laid whole and level round its vertex: among the vertices of the open void nearest spawn that no stair comes up through, none has floor to one side at the vertex's height and none to the opposite side.", halves.whole > 0 && halves.torn == 0, Measure.of("vertices read", samples.length), Measure.of("with a stair up through them", halves.stairs), Measure.of("with a whole landing", halves.whole), Measure.of("with half a landing", halves.torn));
        samples.release();
    }
}

bool isWithin(int at, int half) {
    return at >= -half && at < half;
}

bool isFloorEdge(ref Script world, ref const WayFloors floors, SiteFrame axis) {
    bool crossed = false;
    foreach (x; -CORE_HALF .. CORE_HALF) {
        foreach (y; -CORE_HALF .. CORE_HALF) {
            crossed = crossed || isFloorAt(world, floors, axis, x, y, EDGE_PROBE);
        }
    }
    return crossed;
}

bool isVineAcross(ref Script world, SiteFrame axis, int z) {
    bool crossed = false;
    foreach (x; -CORE_HALF .. CORE_HALF) {
        foreach (y; -CORE_HALF .. CORE_HALF) {
            crossed = crossed || isVineAt(world, axis, Square(x, y), z);
        }
    }
    return crossed;
}

bool isVineEdge(ref Script world, SiteFrame axis) {
    return isVineAcross(world, axis, VINE_PROBE) && isVineAcross(world, axis, edgeCells(world.game.world.graph.layout.dimension) - VINE_PROBE);
}

bool isWayEdge(ref Script world, ref const WayFloors floors, SiteFrame axis) {
    return isFloorEdge(world, floors, axis) || isVineEdge(world, axis);
}

Walked walkOn(ref Script world, ref const WayFloors floors, SiteFrame start, ref Array!ulong walked) {
    Graph* graph = &world.game.world.graph;
    Array!Trail path;
    Array!ulong seen;
    path.append(Trail(start, 0, 0));
    seen.append(graph.view.ensureSiteHash(start, SitePart.vertex));
    generateAround(world, start);
    Walked made;
    while (path.length > 0 && made.deepest < WALK_EDGES && seen.length < MOST_WALKED) {
        Trail* top = &path.ptr[path.length - 1];
        if (top.tried == AXES) {
            if (top.ways == 1) {
                made.deadEnds += 1;
            }
            path.resize(path.length - 1);
        } else {
            SiteFrame axis = axesAt(*graph, top.at)[top.tried];
            top.tried += 1;
            if (isWayEdge(world, floors, axis)) {
                top.ways += 1;
                SiteFrame next = nextVertex(*graph, axis);
                ulong vertex = graph.view.ensureSiteHash(next, SitePart.vertex);
                if (!isSeen(seen.slice(), vertex)) {
                    seen.append(vertex);
                    generateAround(world, next);
                    path.append(Trail(next, 0, 0));
                    if (path.length - 1 > made.deepest) {
                        made.deepest = cast(uint)(path.length - 1);
                    }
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

uint waysAt(ref Script world, ref const WayFloors floors, SiteFrame at) {
    uint ways = 0;
    foreach (axis; axesAt(world.game.world.graph, at)) {
        if (isWayEdge(world, floors, axis)) {
            ways += 1;
        }
    }
    return ways;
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
        WayFloors floors = WayFloors.read(world.game.loaded);
        Array!Sample samples;
        sampleVoid(*graph, seed.value, WALK_SAMPLES, samples, Section.structured);
        Array!ulong walked;
        uint starts = 0;
        uint endless = 0;
        uint deepest = 0;
        size_t vertices = 0;
        size_t largest = 0;
        size_t deadEnds = 0;
        size_t index = 0;
        while (starts < STARTS && index < samples.length) {
            Sample sample = samples.ptr[index];
            index += 1;
            if (!isSeen(walked.slice(), sample.vertex)) {
                generateAround(world, sample.at);
                if (waysAt(world, floors, sample.at) > 0) {
                    Walked made = walkOn(world, floors, sample.at, walked);
                    starts += 1;
                    vertices += made.vertices;
                    deadEnds += made.deadEnds;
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
        }
        world.claim(Topic.navigation, "Following the void's ways keeps finding a way on: from starts on separate pieces of the network near spawn, a walk along walkways, stairs and vines that turns back only at dead ends reaches thirty vertices or more from at least one of them.", starts == STARTS && largest >= LEAST_NETWORK, Measure.of("starts", starts), Measure.of("walks that went on past thirty edges", endless), Measure.of("most edges out", deepest), Measure.of("vertices reached by all the walks", vertices), Measure.of("vertices reached by the largest walk", largest), Measure.of("vertices a walk may reach", MOST_WALKED), Measure.of("dead ends the walks turned back at", deadEnds));
        walked.release();
        samples.release();
    }
}

Maybe!int floorLayerAt(ref Script world, ref const WayFloors floors, SiteFrame up, int x, int y) {
    int z = HIGHEST_LIFT;
    while (z >= DEEPEST_SAG && !isFloorAt(world, floors, up, x, y, z)) {
        z -= 1;
    }
    if (z >= DEEPEST_SAG) {
        return Maybe!int.of(z);
    } else {
        return Maybe!int.init;
    }
}

Maybe!Strip stripFrom(ref Script world, ref const WayFloors floors, SiteFrame up) {
    Maybe!Strip found;
    if (isLandingAt(world, floors, up)) {
        foreach (toward; TOWARDS) {
            foreach (across; -1 .. 1) {
                Square at = squareToward(toward, STRIP_TO, across);
                if (!found.exists && floorLayerAt(world, floors, up, at.x, at.y).exists) {
                    found = Maybe!Strip.of(Strip(up, toward, across));
                }
            }
        }
    }
    return found;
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

bool isStairBelow(ref Script world, ref const WayFloors floors, SiteFrame up) {
    uint rows = 0;
    foreach (z; STAIR_LOWEST .. 0) {
        if (treadRowOf(world, floors, up, z).cells > 0) {
            rows += 1;
        }
    }
    return rows >= LEAST_TREAD_ROWS;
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
        while (index < samples.length && !(found.strip.exists && found.stair.exists && found.vine.exists)) {
            SiteFrame up = samples.ptr[index].up;
            generateAround(world, up);
            if (!found.strip.exists) {
                found.strip = stripFrom(world, floors, up);
            }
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
        world.takeFailure();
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

void stripStops(ref Script world, ref const WayFloors floors, Strip strip, ref Array!Position stops) {
    generateAround(world, strip.up);
    int along = STRIP_FROM;
    while (along <= STRIP_TO) {
        Square at = squareToward(strip.toward, along, strip.across);
        Maybe!int layer = floorLayerAt(world, floors, strip.up, at.x, at.y);
        if (layer.exists) {
            stops.append(standing(world, strip.up, at.x + 0.5f, at.y + 0.5f, layer.value));
        }
        along += STRIP_EVERY;
    }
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
            if (!(isWithin(x, WELL_HALF) && isWithin(y, WELL_HALF)) && dx * dx + dy * dy < nearest && isFloorAt(world, floors, up, x, y, 0) && isClearOver(world, up, x, y)) {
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
    world.check(found.strip.exists && found.stair.exists && found.vine.exists, "among %zu vertices of the open void nearest spawn: a junction's walkway %d, a stair %d, a vine %d", found.searched, cast(int) found.strip.exists, cast(int) found.stair.exists, cast(int) found.vine.exists);
    if (!world.isFailed) {
        Array!Position stops;
        stripStops(world, floors, found.strip.value, stops);
        Stretch strip = follow(world, stops.slice());
        Maybe!Material under = walk.lookBelow(world);
        bool walked = isWhole(world, strip) && under.exists && floors.isFloor(under.value);
        stops.clear();
        stairStops(world, floors, found.stair.value, stops);
        Stretch stair = follow(world, stops.slice());
        bool climbed = isWhole(world, stair);
        stops.clear();
        vineStops(world, found.vine.value, stops);
        Stretch vine = follow(world, stops.slice());
        bool vined = isWhole(world, vine);
        world.claim(Topic.structures, "A body goes the void's ways near spawn: it walks from a junction's landing out along a walkway past the landing's edge without falling off, climbs a stair from under a vertex tread by tread onto the landing round its well, and climbs a vine from one vertex's landing to the landing of the vertex above, stepping off it onto the landing above.", walked && climbed && vined, Measure.of("vertices searched", found.searched), Measure.of("walkway stops", strip.stops), Measure.of("walkway stops reached", strip.reached), Measure.of("stair stops", stair.stops), Measure.of("stair stops reached", stair.reached), Measure.of("cells the stair rose", stair.rose), Measure.of("vine stops", vine.stops), Measure.of("vine stops reached", vine.reached), Measure.of("cells the vine rose", vine.rose));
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
    WayFloors floors = WayFloors.read(view.game.loaded);
    Searched found = findWays(view, floors);
    view.check(found.strip.exists, "no walkway leaves a junction's landing among %zu vertices of the open void nearest spawn", found.searched);
    if (!view.isFailed) {
        Strip strip = found.strip.value;
        Array!Position stops;
        stripStops(view, floors, strip, stops);
        view.check(stops.length > 1, "the walkway found has no floor to stand on");
        if (!view.isFailed) {
            standOn(view, stops.ptr[stops.length - 1]);
            Square ahead = squareToward(strip.toward, STRIP_AHEAD, strip.across);
            view.look(climb.waypointTo(view, standing(view, strip.up, ahead.x + 0.5f, ahead.y + 0.5f, 0)).yaw, degrees(ALONG_PITCH));
        }
        stops.release();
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
