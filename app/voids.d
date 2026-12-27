module app.voids;

import core.stdc.math : acos, atan2, fabs;
import core.stdc.stdio : FILE, fprintf, stderr;
import app.linked : LINKAGE;
import app.script : Script, materialNamed;
import app.scripts.claims : Ledger, Measure, Topic, claim;
import climb = app.scripts.climb;
import app.scripts.structure_caves : LEAST_TREAD_TURN, MOST_TREAD_TURN, turnBetween;
import walk = app.scripts.walk;
import app.scripts.walk : ensureVertex;
import app.trunks : CENSUS_TRUNKS, CLIMB_SETTLE_SECONDS, Climbed, LEAST_STAIR_ROWS, Row, TREAD_STAND, Trunk, TrunkClimb, WELL, climbTrunk, findTrunks, isOnTrunk, isRing, isWell;
import app.voidregions : BUILT_OF, LATTICE_MOD, MOST_PLACE_SAMPLES, RegionRule, RegionTally, Regioned, Sought, builtShareAt, kindNameOf, placeOfKind, printRegions, tallyRegions;
import app.voidsites : BoulderMaterials, Sample, heightOf, sampleVoid, seedUnderSpawn;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : RADIANS_PER_DEGREE, clamped, higherOf, lowerOf;
import base.units : Length;
import client.arguments : ExitStatus, exitStatus;
import client.structures : StructureProblem;
import client.tasks : usableWorkers;
import common.character.controller : MovementMode;
import common.graph : Graph;
import client.plugins : Worlds;
import common.content.content : contentApi;
import common.material : MaterialSet, has;
import contract.content : Content;
import common.position : Position;
import common.worldgen.generation : Worldgen;
import common.worldgen.horospheres : edgeOf;
import common.worldgen.structure : SiteFrame, forwarded, moveToLevel;
import contract.material : Material;
import plugins.game.config : ClientConfig;
import plugins.game.game : ChunkSupply, Game;
import plugins.game.restart : placeStructure;
import plugins.lattice.regions : REGION_REACH;
import plugins.lattice.weave : MOST_STAIR_TILT;
import plugins.turtle.turtle : TRUNK_EDGES;

enum size_t DEFAULT_VOID_SAMPLES = 300;
enum size_t MOST_VOID_SAMPLES = 2000;
enum int HALF = 8;
enum int SIDE = 2 * HALF;
enum int LOWEST = -9;
enum int HIGHEST = 9;
enum int LAYERS = HIGHEST - LOWEST + 1;
enum int STAIR_ROWS = 7;
enum int HEADROOM = 3;
enum int LEAST_SLAB = 16;
enum int LEAST_LANDING = 8;
enum int GAP_REACH = 2;
enum int STRAY_MOST = 3;
enum size_t SHOWN = 4;

struct Kinds {
    ubyte pole;
    ubyte girder;
    ubyte joint;
    ubyte wood;
    ubyte marble;
    ubyte brick;
    BoulderMaterials boulders;
    MaterialSet lamps;
    ubyte[BUILT_OF.length] built;

    static Kinds named(ref Game game) {
        Kinds made = Kinds(game.materialNamed("base:steel").id, game.materialNamed("base:concrete").id, game.materialNamed("base:basalt").id, game.materialNamed("base:wood-planks").id, game.materialNamed("base:marble").id, game.materialNamed("base:fired-brick").id, BoulderMaterials.read(game.loaded), game.loaded.materials.glowing);
        foreach (bit, name; BUILT_OF) {
            made.built[bit] = game.materialNamed(name).id;
        }
        return made;
    }

    bool isBoulder(ubyte id) const {
        return boulders.isBoulder(Material(id));
    }

    bool isFloor(ubyte id) const {
        return id == wood || id == marble || id == brick;
    }

    bool isLamp(ubyte id) const {
        return lamps.has(Material(id));
    }

    bool isLattice(ubyte id) const {
        return id == pole || id == girder || id == joint || isFloor(id);
    }
}

ushort builtOf(ref const Window window, ref const Kinds kinds) {
    ushort mask = 0;
    foreach (bit, id; kinds.built) {
        size_t index = 0;
        while (index < window.cells.length && window.cells[index] != id) {
            index += 1;
        }
        if (index < window.cells.length) {
            mask |= cast(ushort)(1 << bit);
        }
    }
    return mask;
}

struct Window {
    ubyte[SIDE * SIDE * LAYERS] cells;

    ubyte at(int x, int y, int z) const {
        return cells[((z - LOWEST) * SIDE + (y + HALF)) * SIDE + (x + HALF)];
    }

    bool isInside(int x, int y, int z) const {
        return x >= -HALF && x < HALF && y >= -HALF && y < HALF && z >= LOWEST && z <= HIGHEST;
    }
}

void readWindow(ref Script world, SiteFrame up, ref Window window) {
    world.game.generateWithin(world.game.world.graph.ensureVertex(up), world.game.blockLength());
    foreach (z; LOWEST .. HIGHEST + 1) {
        foreach (y; -HALF .. HALF) {
            foreach (x; -HALF .. HALF) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, up, x, y, z));
                ubyte id = 0;
                if (held.exists) {
                    id = held.value.id;
                }
                window.cells[((z - LOWEST) * SIDE + (y + HALF)) * SIDE + (x + HALF)] = id;
            }
        }
    }
}

Row treadRow(ref const Window window, ref const Kinds kinds, int z) {
    double sumX = 0;
    double sumY = 0;
    Row row;
    foreach (y; -WELL .. WELL) {
        foreach (x; -WELL .. WELL) {
            if (isRing(x, y) && window.at(x, y, z) == kinds.wood) {
                sumX += x + 0.5;
                sumY += y + 0.5;
                row.cells += 1;
            }
        }
    }
    row.degrees = atan2(sumY, sumX) / RADIANS_PER_DEGREE;
    if (row.cells > 0) {
        row.x = cast(float)(sumX / row.cells);
        row.y = cast(float)(sumY / row.cells);
    }
    return row;
}

bool isLandingAt(ref const Window window, ref const Kinds kinds, int x, int y) {
    return !isWell(x, y) && kinds.isFloor(window.at(x, y, 0)) && !isSolid(window.at(x, y, 1)) && !isSolid(window.at(x, y, 2)) && !isSolid(window.at(x, y, 3));
}

Maybe!Row landingNear(ref const Window window, ref const Kinds kinds, float fromX, float fromY) {
    Maybe!Row found;
    float nearest = float.infinity;
    foreach (y; -HALF .. HALF) {
        foreach (x; -HALF .. HALF) {
            float dx = x + 0.5f - fromX;
            float dy = y + 0.5f - fromY;
            if (isLandingAt(window, kinds, x, y) && dx * dx + dy * dy < nearest) {
                nearest = dx * dx + dy * dy;
                found = Maybe!Row.of(Row(1, 0, x + 0.5f, y + 0.5f));
            }
        }
    }
    return found;
}

enum float LANDING_STAND = 1.1f;

Climbed climbOnto(ref Script world, ref const Window window, ref const Kinds kinds, SiteFrame up) {
    Position[STAIR_ROWS + 3] stops;
    size_t count = 0;
    Row last;
    foreach (z; -STAIR_ROWS - 1 .. 0) {
        Row row = treadRow(window, kinds, z);
        if (row.cells > 0) {
            stops[count] = walk.columnPosition(world, up, row.x, row.y, z + TREAD_STAND);
            count += 1;
            last = row;
        }
    }
    Maybe!Row landing = landingNear(window, kinds, last.x, last.y);
    if (count < LEAST_STAIR_ROWS || !landing.exists) {
        return Climbed.untried;
    } else {
        stops[count] = walk.columnPosition(world, up, landing.value.x, landing.value.y, LANDING_STAND);
        count += 1;
        world.mode(MovementMode.noclip);
        world.game.placeAt(stops[0], Length(0));
        world.mode(MovementMode.walk);
        world.wait(CLIMB_SETTLE_SECONDS);
        size_t reached = climb.followStops(world, stops[1 .. count]);
        world.wait(CLIMB_SETTLE_SECONDS);
        world.takeFailure();
        world.releaseAll();
        if (reached + 1 == count && world.isOnGround()) {
            return Climbed.landed;
        } else {
            return Climbed.stuck;
        }
    }
}

float leanBelow(ref Graph graph, SiteFrame up) {
    SiteFrame lower = graph.view.moveToLevel(forwarded(up, -1), 0);
    float rise = (heightOf(graph, up) - heightOf(graph, lower)) / graph.view.edgeOf();
    return cast(float)(acos(clamped(rise, -1.0f, 1.0f)) / RADIANS_PER_DEGREE);
}

bool isStairBetween(ref const Window window, ref const Kinds kinds, int low, int high) {
    uint rows = 0;
    foreach (z; low .. high + 1) {
        if (treadRow(window, kinds, z).cells > 0) {
            rows += 1;
        }
    }
    return rows >= LEAST_STAIR_ROWS;
}

enum Kind : ubyte {
    blockedTread,
    cappedStair,
    brokenFlight,
    wellWithoutStair,
    stairToNothing,
    slabGap,
    boulderMixed,
    stray,
}

immutable string[Kind.max + 1] KIND_NAMES = [
    Kind.blockedTread: "stair treads with a solid cell in the three above them",
    Kind.cappedStair: "stairs ending under a solid floor (top tread blocked by floor at the vertex)",
    Kind.brokenFlight: "stairs through a vertex whose flight jumps (tread rows not a step apart the same way)",
    Kind.wellWithoutStair: "floors with the stair well's hole and no stair",
    Kind.stairToNothing: "stairs arriving at a vertex with no floor and no stair on",
    Kind.slabGap: "floors with open cells between floor cells (slots, holes)",
    Kind.boulderMixed: "lattice cells touching a boulder's gabbro or regolith",
    Kind.stray: "loose pieces of at most three cells, not lamps",
];

struct Tally {
    size_t[Kind.max + 1] vertices;
    size_t[Kind.max + 1] cells;
    Array!size_t[Kind.max + 1] shown;
    size_t[256] blockers;
    size_t sampled;
    size_t occupied;
    size_t stairsBelow;
    size_t stairsAbove;
    size_t floors;
    size_t wells;
    size_t boulders;
    size_t climbed;
    size_t landed;
    Array!size_t stuck;
    Array!float landedLeans;
    Array!float stuckLeans;
    size_t floorsOnTrunks;
    Array!TrunkClimb trunks;
    uint farthest;
    float shallowest = float.infinity;
    float deepest = 0;
    RegionTally regions;

    void note(Kind kind, size_t index, size_t cells) {
        if (cells > 0) {
            vertices[kind] += 1;
            this.cells[kind] += cells;
            if (shown[kind].length < SHOWN) {
                shown[kind].append(index);
            }
        }
    }

    void release() {
        foreach (ref list; shown) {
            list.release();
        }
        stuck.release();
        landedLeans.release();
        stuckLeans.release();
        trunks.release();
        regions.release();
    }
}

bool isSolid(ubyte id) {
    return id != 0;
}

size_t blockedTreads(ref const Window window, ref const Kinds kinds, int low, int high, ref Tally tally) {
    size_t blocked = 0;
    foreach (z; low .. high + 1) {
        foreach (y; -WELL .. WELL) {
            foreach (x; -WELL .. WELL) {
                if (isRing(x, y) && window.at(x, y, z) == kinds.wood) {
                    int above = 1;
                    while (above <= HEADROOM && z + above <= HIGHEST && !isSolid(window.at(x, y, z + above))) {
                        above += 1;
                    }
                    if (above <= HEADROOM && z + above <= HIGHEST) {
                        blocked += 1;
                        tally.blockers[window.at(x, y, z + above)] += 1;
                    }
                }
            }
        }
    }
    return blocked;
}

size_t flightJumps(ref const Window window, ref const Kinds kinds) {
    size_t jumps = 0;
    double way = 0;
    Row last = treadRow(window, kinds, -STAIR_ROWS - 1);
    foreach (z; -STAIR_ROWS .. STAIR_ROWS + 1) {
        Row here = treadRow(window, kinds, z);
        if (here.cells > 0 && last.cells > 0) {
            double turn = turnBetween(last.degrees, here.degrees);
            if (way == 0) {
                way = turn;
            }
            if (!(turn * way > 0 && fabs(turn) >= LEAST_TREAD_TURN && fabs(turn) <= MOST_TREAD_TURN)) {
                jumps += 1;
            }
        } else {
            jumps += 1;
        }
        last = here;
    }
    return jumps;
}

size_t outerFloor(ref const Window window, ref const Kinds kinds) {
    size_t floor = 0;
    foreach (z; -1 .. 1) {
        foreach (y; -HALF .. HALF) {
            foreach (x; -HALF .. HALF) {
                if (!isWell(x, y) && kinds.isFloor(window.at(x, y, z))) {
                    floor += 1;
                }
            }
        }
    }
    return floor;
}

size_t wellFloor(ref const Window window, ref const Kinds kinds, int z) {
    size_t floor = 0;
    foreach (y; -WELL .. WELL) {
        foreach (x; -WELL .. WELL) {
            if (isRing(x, y) && kinds.isFloor(window.at(x, y, z))) {
                floor += 1;
            }
        }
    }
    return floor;
}

bool isFloorAt(ref const Window window, ref const Kinds kinds, int x, int y, int z) {
    return window.isInside(x, y, z) && kinds.isFloor(window.at(x, y, z));
}

bool isBetweenFloor(ref const Window window, ref const Kinds kinds, int x, int y, int z, int dx, int dy) {
    int before = 1;
    while (before <= GAP_REACH && !isFloorAt(window, kinds, x - before * dx, y - before * dy, z)) {
        before += 1;
    }
    int after = 1;
    while (after <= GAP_REACH && !isFloorAt(window, kinds, x + after * dx, y + after * dy, z)) {
        after += 1;
    }
    return before <= GAP_REACH && after <= GAP_REACH;
}

size_t slabGaps(ref const Window window, ref const Kinds kinds, bool stairs) {
    size_t gaps = 0;
    foreach (z; -1 .. 1) {
        foreach (y; -HALF .. HALF) {
            foreach (x; -HALF .. HALF) {
                if (!isSolid(window.at(x, y, z)) && !(stairs && isWell(x, y)) && (isBetweenFloor(window, kinds, x, y, z, 1, 0) || isBetweenFloor(window, kinds, x, y, z, 0, 1))) {
                    gaps += 1;
                }
            }
        }
    }
    return gaps;
}

immutable int[3][6] NEIGHBOURS = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]];

size_t boulderContacts(ref const Window window, ref const Kinds kinds) {
    size_t contacts = 0;
    foreach (z; LOWEST .. HIGHEST + 1) {
        foreach (y; -HALF .. HALF) {
            foreach (x; -HALF .. HALF) {
                if (kinds.isLattice(window.at(x, y, z))) {
                    size_t index = 0;
                    while (index < NEIGHBOURS.length && !(window.isInside(x + NEIGHBOURS[index][0], y + NEIGHBOURS[index][1], z + NEIGHBOURS[index][2]) && kinds.isBoulder(window.at(x + NEIGHBOURS[index][0], y + NEIGHBOURS[index][1], z + NEIGHBOURS[index][2])))) {
                        index += 1;
                    }
                    if (index < NEIGHBOURS.length) {
                        contacts += 1;
                    }
                }
            }
        }
    }
    return contacts;
}

size_t cellIndexOf(int x, int y, int z) {
    return ((z - LOWEST) * SIDE + (y + HALF)) * SIDE + (x + HALF);
}

size_t strayCells(ref const Window window, ref const Kinds kinds) {
    bool[SIDE * SIDE * LAYERS] seen;
    int[3][SIDE * SIDE * LAYERS] queue;
    size_t strays = 0;
    foreach (z; LOWEST .. HIGHEST + 1) {
        foreach (y; -HALF .. HALF) {
            foreach (x; -HALF .. HALF) {
                ubyte id = window.at(x, y, z);
                if (isSolid(id) && !kinds.isLamp(id) && !seen[cellIndexOf(x, y, z)]) {
                    size_t count = 1;
                    size_t head = 0;
                    bool bordered = false;
                    queue[0] = [x, y, z];
                    seen[cellIndexOf(x, y, z)] = true;
                    while (head < count) {
                        int[3] at = queue[head];
                        head += 1;
                        foreach (step; NEIGHBOURS) {
                            int nx = at[0] + step[0];
                            int ny = at[1] + step[1];
                            int nz = at[2] + step[2];
                            if (!window.isInside(nx, ny, nz)) {
                                bordered = true;
                            } else if (isSolid(window.at(nx, ny, nz)) && !seen[cellIndexOf(nx, ny, nz)]) {
                                seen[cellIndexOf(nx, ny, nz)] = true;
                                queue[count] = [nx, ny, nz];
                                count += 1;
                            }
                        }
                    }
                    if (!bordered && count <= STRAY_MOST) {
                        strays += count;
                    }
                }
            }
        }
    }
    return strays;
}

size_t piecesIn(ref const Window window) {
    bool[SIDE * SIDE * LAYERS] seen;
    int[3][SIDE * SIDE * LAYERS] queue;
    size_t pieces = 0;
    foreach (z; LOWEST .. HIGHEST + 1) {
        foreach (y; -HALF .. HALF) {
            foreach (x; -HALF .. HALF) {
                if (isSolid(window.at(x, y, z)) && !seen[cellIndexOf(x, y, z)]) {
                    pieces += 1;
                    size_t count = 1;
                    size_t head = 0;
                    queue[0] = [x, y, z];
                    seen[cellIndexOf(x, y, z)] = true;
                    while (head < count) {
                        int[3] at = queue[head];
                        head += 1;
                        foreach (step; NEIGHBOURS) {
                            int nx = at[0] + step[0];
                            int ny = at[1] + step[1];
                            int nz = at[2] + step[2];
                            if (window.isInside(nx, ny, nz) && isSolid(window.at(nx, ny, nz)) && !seen[cellIndexOf(nx, ny, nz)]) {
                                seen[cellIndexOf(nx, ny, nz)] = true;
                                queue[count] = [nx, ny, nz];
                                count += 1;
                            }
                        }
                    }
                }
            }
        }
    }
    return pieces;
}

void census(ref Script world, ref const Kinds kinds, ref Tally tally, Maybe!SiteFrame seed, size_t most, size_t trunks) {
    Graph* graph = &world.game.world.graph;
    world.check(seed.exists, "no such place lies in the open void under spawn");
    if (seed.exists) {
        Array!Sample samples;
        sampleVoid(*graph, seed.value, most, samples);
        RegionRule rule = RegionRule.make(world.game.loaded);
        Array!Regioned regioned;
        foreach (ref sample; samples.slice()) {
            regioned.append(rule.regionOf(*graph, sample.at, sample.vertex));
        }
        tally.regions.kinds = rule.weights.kinds.count;
        tally.regions.seedOdds = rule.seedOdds;
        rule.release();
        Array!ushort masks;
        Window window;
        foreach (index, ref sample; samples.slice()) {
            readWindow(world, sample.up, window);
            masks.append(builtOf(window, kinds));
            uint kind = regioned.ptr[index].kind;
            tally.regions.vertices[kind] += 1;
            tally.regions.pieces[kind] += piecesIn(window);
            tally.sampled += 1;
            tally.farthest = higherOf(tally.farthest, sample.edges);
            tally.shallowest = lowerOf(tally.shallowest, sample.below);
            tally.deepest = higherOf(tally.deepest, sample.below);
            size_t solid = 0;
            foreach (id; window.cells) {
                if (isSolid(id) && !kinds.isLamp(id)) {
                    solid += 1;
                }
            }
            if (solid > 0) {
                tally.occupied += 1;
            }
            tally.regions.solid[kind] += solid;
            bool below = isStairBetween(window, kinds, -STAIR_ROWS - 1, -2);
            bool above = isStairBetween(window, kinds, 1, STAIR_ROWS);
            size_t outer = outerFloor(window, kinds);
            size_t over = wellFloor(window, kinds, 0);
            size_t inner = wellFloor(window, kinds, -1) + over;
            if (below) {
                tally.stairsBelow += 1;
            }
            if (above) {
                tally.stairsAbove += 1;
            }
            if (outer >= LEAST_SLAB) {
                tally.floors += 1;
            }
            if (outer >= LEAST_SLAB && isOnTrunk(*graph, sample.up)) {
                tally.floorsOnTrunks += 1;
            }
            if (outer >= LEAST_SLAB && inner == 0) {
                tally.wells += 1;
            }
            size_t blocked = 0;
            if (below) {
                blocked += blockedTreads(window, kinds, -STAIR_ROWS - 1, -2, tally);
            }
            if (above) {
                blocked += blockedTreads(window, kinds, 1, HIGHEST - 1, tally);
            }
            tally.note(Kind.blockedTread, index, blocked);
            if (below && !above) {
                tally.note(Kind.cappedStair, index, over);
            }
            if (below && above) {
                tally.note(Kind.brokenFlight, index, flightJumps(window, kinds));
            }
            if (!below && !above && outer >= LEAST_SLAB && inner == 0) {
                tally.note(Kind.wellWithoutStair, index, 1);
            }
            if (below && !above && outer < LEAST_LANDING) {
                tally.note(Kind.stairToNothing, index, 1);
            }
            tally.note(Kind.slabGap, index, slabGaps(window, kinds, below || above || (outer >= LEAST_SLAB && inner == 0)));
            size_t rock = 0;
            foreach (id; window.cells) {
                if (kinds.isBoulder(id)) {
                    rock += 1;
                }
            }
            if (rock > 0) {
                tally.boulders += 1;
            }
            tally.note(Kind.boulderMixed, index, boulderContacts(window, kinds));
            tally.note(Kind.stray, index, strayCells(window, kinds));
            if (below) {
                final switch (climbOnto(world, window, kinds, sample.up)) {
                    case Climbed.untried:
                        break;
                    case Climbed.landed:
                        tally.climbed += 1;
                        tally.landed += 1;
                        tally.landedLeans.append(leanBelow(*graph, sample.up));
                        break;
                    case Climbed.stuck:
                        tally.climbed += 1;
                        tally.stuck.append(index);
                        tally.stuckLeans.append(leanBelow(*graph, sample.up));
                        break;
                }
            }
        }
        tallyRegions(*graph, samples.slice(), regioned.slice(), masks.slice(), tally.regions);
        masks.release();
        regioned.release();
        samples.release();
        Array!Trunk found;
        findTrunks(*graph, trunks, found);
        foreach (ref trunk; found.slice()) {
            tally.trunks.append(climbTrunk(world, trunk));
        }
        found.release();
    }
}

enum size_t TESTED_SAMPLES = 160;
enum string GIRDERS_REGION = "lattice:works";
enum size_t MOST_GAPPED_SHARE = 10;
enum double LEAST_BUILT_CONTRAST = 0.1;
enum size_t FAR_RING = 3;
static assert(FAR_RING <= REGION_REACH);

enum size_t STAIR_PLACES = 60;
enum string CORE_SETTING = "region-core";
immutable string[2] STAIR_REGIONS = [GIRDERS_REGION, "lattice:gardens"];

struct StairTally {
    size_t places;
    size_t walked;
    size_t landed;
}

bool isInStairRegion(ref const RegionRule rule, Regioned region) {
    const(char)[] name = kindNameOf(&rule.api, region.kind, rule.weights.kinds.count);
    return region.distance <= rule.api.setting(&rule.api, LATTICE_MOD, CORE_SETTING) && (name == STAIR_REGIONS[0] || name == STAIR_REGIONS[1]);
}

StairTally walkStairs(ref Script world, ref const Kinds kinds) {
    Graph* graph = &world.game.world.graph;
    Maybe!SiteFrame seed = seedUnderSpawn(*graph);
    world.check(seed.exists, "no vertex under a ground vertex near spawn lies in the open void");
    StairTally tally;
    if (seed.exists) {
        Array!Sample samples;
        sampleVoid(*graph, seed.value, MOST_PLACE_SAMPLES, samples);
        RegionRule rule = RegionRule.make(world.game.loaded);
        Window window;
        size_t index = 0;
        while (index < samples.length && tally.places < STAIR_PLACES) {
            Sample sample = samples.ptr[index];
            index += 1;
            if (leanBelow(*graph, sample.up) <= MOST_STAIR_TILT && isInStairRegion(rule, rule.regionOf(*graph, sample.at, sample.vertex))) {
                tally.places += 1;
                readWindow(world, sample.up, window);
                if (isStairBetween(window, kinds, -STAIR_ROWS - 1, -2)) {
                    final switch (climbOnto(world, window, kinds, sample.up)) {
                        case Climbed.untried:
                            break;
                        case Climbed.landed:
                            tally.walked += 1;
                            tally.landed += 1;
                            break;
                        case Climbed.stuck:
                            tally.walked += 1;
                            break;
                    }
                }
            }
        }
        rule.release();
        samples.release();
    }
    return tally;
}

void voidStairs(ref Script world) {
    world.defaultWorld();
    Kinds kinds = Kinds.named(world.game);
    StairTally stairs = walkStairs(world, kinds);
    world.claim(Topic.structures, "Most pole stairs in the void under the default world can be climbed: where an upright pole runs through the thick of the girders and hanging gardens nearest spawn, a body set on a stair's lowest tread near a vertex and walked up it tread by tread steps off onto the floor at the vertex.", stairs.walked > 0 && stairs.landed * 2 > stairs.walked, Measure.of("upright edges looked at", stairs.places), Measure.of("stairs walked", stairs.walked), Measure.of("reached the floor", stairs.landed));
    Tally tally;
    census(world, kinds, tally, placeOfKind(world.game.world.graph, world.game.loaded, GIRDERS_REGION, Sought.border), TESTED_SAMPLES, 0);
    world.claim(Topic.structures, "A floor laid at a vertex of the void's lattice is whole: fewer than one in ten has open cells between its floor cells.", tally.floors > 0 && tally.vertices[Kind.slabGap] * MOST_GAPPED_SHARE < tally.floors, Measure.of("floors", tally.floors), Measure.of("floors with gaps", tally.vertices[Kind.slabGap]), Measure.of("open cells between floor cells", tally.cells[Kind.slabGap]));
    double near = builtShareAt(tally.regions, 1);
    double far = builtShareAt(tally.regions, FAR_RING);
    world.claim(Topic.structures, "The void under the default world is made of places, each built of its own things: around the edge of the girders nearest spawn, what is built one edge apart is more alike than what is built three edges apart.", tally.regions.builtPairs[1] > 0 && tally.regions.builtPairs[FAR_RING] > 0 && near > far + LEAST_BUILT_CONTRAST, Measure.of("share of materials held in common one edge apart", near), Measure.of("three edges apart", far), Measure.of("pairs one edge apart", tally.regions.builtPairs[1]), Measure.of("pairs three edges apart", tally.regions.builtPairs[FAR_RING]));
    tally.release();
}

void printTally(FILE* output, ref Game game, ref const Tally tally) {
    const(char)[][] names = game.loaded.materials.names.slice();
    fprintf(output, "void-census: %zu vertices sampled in the open void under spawn, at most %u edges from the first, %.2f to %.2f edges under the crust; %zu holding anything but lamps; stairs below %zu, above %zu; floors %zu, of them with an open well %zu; boulders in the window %zu\n", tally.sampled, tally.farthest, cast(double) tally.shallowest, cast(double) tally.deepest, tally.occupied, tally.stairsBelow, tally.stairsAbove, tally.floors, tally.wells, tally.boulders);
    foreach (kind; 0 .. Kind.max + 1) {
        fprintf(output, "  %s: %zu vertices, %zu cells; samples", KIND_NAMES[kind].ptr, tally.vertices[kind], tally.cells[kind]);
        foreach (index; tally.shown[kind].slice()) {
            fprintf(output, " %zu", index);
        }
        fprintf(output, "\n");
    }
    fprintf(output, "  a body set on a stair's lowest tread in the window and walked up it tread by tread onto the nearest floor at the top: %zu of %zu reached the floor; stuck at samples", tally.landed, tally.climbed);
    foreach (index; tally.stuck.slice()) {
        fprintf(output, " %zu", index);
    }
    fprintf(output, "\n");
    fprintf(output, "  what blocks a tread's headroom:");
    foreach (id, count; tally.blockers) {
        if (count > 0) {
            const(char)[] name = names[id];
            fprintf(output, " %.*s x%zu", cast(int) name.length, name.ptr, count);
        }
    }
    fprintf(output, "\n");
    printLeans(output, "  lean from gravity of the edge under each stair that was climbed onto its floor, degrees:", tally.landedLeans.slice());
    printLeans(output, "  lean of the edge under each stair the body was stuck on:", tally.stuckLeans.slice());
    fprintf(output, "  floors on a well's trunk: %zu of %zu floors\n", tally.floorsOnTrunks, tally.floors);
    Content api = contentApi(game.loaded);
    printRegions(output, &api, tally.regions);
    fprintf(output, "  wells near spawn whose trunk reaches the void, each climbed from its lowest landing to the ground: %zu\n", tally.trunks.length);
    foreach (index, ref climbed; tally.trunks.slice()) {
        fprintf(output, "    trunk %zu (landing %d edges down, ground %d cells over the plane, %zu ground vertices searched): %s, %zu of %zu treads, %.1f s, rose %.0f cells, ends %.1f cells from the axis and %.1f over the plane %s\n", index, climbed.top, climbed.ground, climbed.searched, climbedName(climbed.climbed).ptr, climbed.reached, climbed.stops, climbed.seconds, cast(double) climbed.cells, cast(double) climbed.across, cast(double) climbed.over, climbed.cause.ptr);
        fprintf(output, "      stuck going to row %d over the vertex %d edges down; rows by edge down from the mouth, tread/empty/full (filler):", climbed.stuckRow, climbed.stuckDepth);
        foreach (level; 0 .. climbed.top + TRUNK_EDGES + 1) {
            const(char)[] filler = names[climbed.filler[level].id];
            fprintf(output, " %d:%u/%u/%u(%.*s)", level, climbed.treads[level], climbed.empty[level], climbed.full[level], cast(int) filler.length, filler.ptr);
        }
        fprintf(output, "\n");
    }
}

string climbedName(Climbed climbed) {
    final switch (climbed) {
        case Climbed.untried:
            return "no stair found";
        case Climbed.landed:
            return "out on the ground";
        case Climbed.stuck:
            return "stuck";
    }
}

void printLeans(FILE* output, const(char)* title, const(float)[] leans) {
    fprintf(output, "%s", title);
    foreach (lean; leans) {
        fprintf(output, " %.0f", cast(double) lean);
    }
    fprintf(output, "\n");
}

ExitStatus printVoidCensus(FILE* output, Worlds* worlds, Worldgen worldgen, Maybe!float samples) {
    ClientConfig config;
    Game game = Game.make(worldgen, config.reach, worlds, &LINKAGE, usableWorkers());
    game.supply = ChunkSupply.onDemand;
    StructureProblem problem = game.placeStructure();
    bool done = false;
    if (problem.isPresent) {
        fprintf(stderr, "%s\n", problem.text.ptr);
    } else {
        size_t most = DEFAULT_VOID_SAMPLES;
        if (samples.exists && samples.value >= 1 && samples.value <= MOST_VOID_SAMPLES) {
            most = cast(size_t) samples.value;
        }
        Ledger ledger;
        Script script = Script.make(&game, stderr, &ledger);
        Kinds kinds = Kinds.named(game);
        Tally tally;
        census(script, kinds, tally, seedUnderSpawn(game.world.graph), most, CENSUS_TRUNKS);
        if (script.isFailed) {
            fprintf(output, "void-census: %s\n", script.failure.ptr);
        } else {
            printTally(output, game, tally);
            done = true;
        }
        tally.release();
        ledger.release();
    }
    game.release();
    return exitStatus(done);
}
