module app.voids;

import core.bitop : popcnt;
import core.stdc.math : acos, asinh, atan2, ceil, cosh, fabs, sqrt;
import core.stdc.stdio : FILE, fprintf, stderr;
import core.stdc.stdlib : calloc, free;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : RADIANS_PER_DEGREE, clamped, higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3;
import common.character.controller : MovementMode;
import climb = app.scripts.climb;
import client.arguments : ExitStatus, exitStatus;
import client.structures : StructureProblem, probeWorldPort;
import common.graph : Graph;
import common.material : glowing, has, materialNames;
import common.node : Chunk, ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.worldgen.generation : Worldgen;
import common.worldgen.horospheres : Fill, Grounds, ROOT, edgeOf, ensureBottomAt, ensureGrounds, ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.palette : isGroundForPlant;
import common.neighbors : isInside;
import geometry.cube : CELL_STEPS;
import plugins.pharmacology.life : sownDownOf;
import common.worldgen.structure : ColumnSpot, SiteFrame, columnPoint, edgeCells, edgeLength, ensureSiteHash, forwarded, moveToLevel, rootSite, sideAxis, siteOf, turnSite;
import geometry.honeycomb : Face;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.api.api : KindTag, Material, MaybeIndex, SitePart, Turn, tagNamed;
import plugins.api.binding : List, bound, settingsOf;
import plugins.api.content : Content, EdgeView;
import common.content.content : readApi;
import plugins.lattice.storeys : WaySettings;
import plugins.lattice.regions : Memo, Nearest, REGION_REACH, kindIndexOf, nearestOf;
import plugins.game.config : ClientConfig;
import plugins.game.game : ChunkSupply, Game, Key;
import plugins.game.restart : placeStructure;
import plugins.turtle.turtle : Found, MOST_WELL_EDGES, PORT, TRUNK_EDGES, WELL_EDGES, WELL_HIGHEST, WELL_LOWEST;
import app.script : FAILURE_CAPACITY, Script, degrees, materialNamed;
import app.scripts.structure_caves : turnBetween;
import app.scripts.claims : Measure, Place, Topic, Way, claim, passage;
import walk = app.scripts.walk;
import app.scripts.walk : ensureVertex;

enum size_t DEFAULT_VOID_SAMPLES = 300;
enum size_t MOST_VOID_SAMPLES = 2000;
enum int SEED_EDGES = 3;
enum float VOID_MARGIN_EDGES = 0.25f;
enum int HALF = 8;
enum int SIDE = 2 * HALF;
enum int LOWEST = -9;
enum int HIGHEST = 9;
enum int LAYERS = HIGHEST - LOWEST + 1;
enum int WELL = 4;
enum int CORE = 1;
enum int STAIR_ROWS = 7;
enum int LEAST_STAIR_ROWS = 5;
enum int HEADROOM = 3;
enum int LEAST_SLAB = 16;
enum int LEAST_LANDING = 8;
enum int GAP_REACH = 2;
enum int STRAY_MOST = 3;
enum double TREAD_TURN = 45;
enum double TREAD_SLACK = 15;
enum size_t SHOWN = 4;
enum uint AXES = 6;

enum string LATTICE_MATERIALS = "lattice:materials";
enum size_t MOST_DUSTS = 16;

struct BoulderMaterials {
    Material boulder;
    List!(Material, MOST_DUSTS) dusts;

    static BoulderMaterials read() {
        return bound!BoulderMaterials(&readApi, LATTICE_MATERIALS);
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

struct Kinds {
    ubyte pole;
    ubyte girder;
    ubyte joint;
    ubyte wood;
    ubyte marble;
    ubyte brick;
    BoulderMaterials boulders;

    static Kinds named() {
        return Kinds(materialNamed("base:steel").id, materialNamed("base:concrete").id, materialNamed("base:basalt").id, materialNamed("base:wood-planks").id, materialNamed("base:marble").id, materialNamed("base:grey-brick").id, BoulderMaterials.read());
    }

    bool isBoulder(ubyte id) const {
        return boulders.isBoulder(Material(id));
    }

    bool isFloor(ubyte id) const {
        return id == wood || id == marble || id == brick;
    }

    bool isLamp(ubyte id) const {
        return glowing.has(Material(id));
    }

    bool isLattice(ubyte id) const {
        return id == pole || id == girder || id == joint || isFloor(id);
    }
}

immutable string[16] BUILT_OF = ["base:steel", "base:concrete", "base:wood-planks", "base:marble", "base:grey-brick", "base:andesite", "base:grass", "base:granite", "base:hangvine", "base:oak-leaves", "base:red-sandstone", "base:rockglow", "base:ring-lamp", "base:bead-lamp", "base:light-panel", "base:sunlight"];

ushort builtOf(ref const Window window) {
    ushort mask = 0;
    foreach (bit, name; BUILT_OF) {
        ubyte id = materialNamed(name).id;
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

double sharedBuild(ushort first, ushort second) {
    return cast(double) popcnt(first & second) / popcnt(first | second);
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

bool isCore(int x, int y) {
    return x >= -CORE && x < CORE && y >= -CORE && y < CORE;
}

bool isWell(int x, int y) {
    return x >= -WELL && x < WELL && y >= -WELL && y < WELL;
}

bool isRing(int x, int y) {
    return isWell(x, y) && !isCore(x, y);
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

double brokenTop() {
    return settingsOf!WaySettings(&readApi, "lattice").brokenTop;
}

bool isInSection(ref Graph graph, SiteFrame site, Section section) {
    float depth = belowCrust(graph, site);
    final switch (section) {
        case Section.structured:
            return depth < brokenTop();
        case Section.broken:
            return depth > brokenTop();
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
            return cast(int) ceil(brokenTop()) + SEED_EDGES;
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
        SiteFrame below = graph.view.moveToLevel(forwarded(graph.view.turnSite(site, Turn.pitchUp), -seedEdgesOf(section)), 0);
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

struct Row {
    uint cells;
    double degrees = 0;
    float x = 0;
    float y = 0;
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

enum Climbed : ubyte {
    untried,
    landed,
    stuck,
}

enum float TREAD_STAND = 1.1f;
enum float LANDING_STAND = 1.1f;
enum double CLIMB_SETTLE_SECONDS = 0.5;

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

enum size_t MOST_TRUNK_SITES = 4096;
enum size_t CENSUS_TRUNKS = 6;
enum size_t TESTED_TRUNKS = 2;
enum double EXIT_SECONDS = 2;
enum float EXIT_REACH = 8.5f;
enum float CLEAR_OF_WELL = PORT + 1;
enum float PLANE_SLACK_CELLS = 0.5f;
enum int GENERATED_CELLS = 6;
enum uint MOST_TREAD_CELLS = 12;

struct Trunk {
    SiteFrame up;
    int top;
    int ground;
    size_t searched;
    float outX = EXIT_REACH;
    float outY = 0;
}

struct TrunkClimb {
    size_t stops;
    size_t reached;
    double seconds = 0;
    float cells = 0;
    float across = 0;
    float over = 0;
    Climbed climbed;
    int top;
    int ground;
    size_t searched;
    uint[MOST_LEVELS] treads;
    uint[MOST_LEVELS] empty;
    uint[MOST_LEVELS] full;
    Material[MOST_LEVELS] filler;
    int stuckDepth = -1;
    int stuckRow;
    char[FAILURE_CAPACITY] cause = 0;
}

const(char)[] causeOf(return ref const TrunkClimb climbed) {
    size_t length = 0;
    while (length < climbed.cause.length && climbed.cause[length] != 0) {
        length += 1;
    }
    return climbed.cause[0 .. length];
}

float cellOf(ref Graph graph) {
    return graph.view.edgeOf() / edgeCells(graph.layout.dimension);
}

Maybe!Trunk trunkUp(ref Graph graph, SiteFrame up, size_t searched) {
    if (!graph.probeWorldPort(siteOf(up))) {
        return Maybe!Trunk.init;
    } else {
        float crust = graph.view.ensureUndersideAt(ROOT, graph.ensureVertex(up)) / graph.view.edgeOf();
        float relief = walk.reliefAtSite(graph, up) / cellOf(graph);
        if (crust <= MOST_WELL_EDGES && relief > WELL_LOWEST && relief < WELL_HIGHEST) {
            return Maybe!Trunk.of(Trunk(up, higherOf(WELL_EDGES, cast(int) ceil(crust)), cast(int) ceil(relief), searched));
        } else {
            return Maybe!Trunk.init;
        }
    }
}

void findTrunks(ref Graph graph, size_t wanted, ref Array!Trunk trunks) {
    Array!SiteFrame sites;
    Array!ulong seen;
    sites.append(rootSite(graph.anchorSlot));
    size_t next = 0;
    while (trunks.length < wanted && next < sites.length) {
        SiteFrame site = graph.view.moveToLevel(sites.ptr[next], 0);
        next += 1;
        ulong vertex = graph.view.ensureSiteHash(site, SitePart.vertex);
        if (!isSeen(seen.slice(), vertex)) {
            seen.append(vertex);
            Maybe!Trunk found = trunkUp(graph, graph.view.turnSite(site, Turn.pitchUp), seen.length);
            if (found.exists) {
                trunks.append(found.value);
            }
            if (sites.length + 3 <= MOST_TRUNK_SITES) {
                SiteFrame ahead = forwarded(site, 1);
                sites.append(ahead);
                sites.append(graph.view.turnSite(ahead, Turn.left));
                sites.append(graph.view.turnSite(ahead, Turn.right));
            }
        }
    }
    sites.release();
    seen.release();
}

bool isOnTrunk(ref Graph graph, SiteFrame up) {
    float edge = graph.view.edgeOf();
    int level = cast(int)(-heightOf(graph, up) / edge + 0.5f);
    SiteFrame mouth = graph.view.moveToLevel(forwarded(up, level), 0);
    if (level < WELL_EDGES || fabs(heightOf(graph, mouth)) > PLANE_SLACK_CELLS * cellOf(graph)) {
        return false;
    } else {
        Maybe!Trunk trunk = trunkUp(graph, mouth, 0);
        return trunk.exists && level >= trunk.value.top && level <= trunk.value.top + TRUNK_EDGES;
    }
}

Row ringRow(ref Script world, SiteFrame up, int z) {
    world.game.generateWithin(walk.cellPosition(world, up, 0, 0, z), Length(GENERATED_CELLS * cellOf(world.game.world.graph)));
    double sumX = 0;
    double sumY = 0;
    Row row;
    foreach (y; -WELL .. WELL) {
        foreach (x; -WELL .. WELL) {
            Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, up, x, y, z));
            if (isRing(x, y) && held.exists && held.value != Material.none) {
                sumX += x + 0.5;
                sumY += y + 0.5;
                row.cells += 1;
            }
        }
    }
    if (row.cells > 0) {
        row.x = cast(float)(sumX / row.cells);
        row.y = cast(float)(sumY / row.cells);
    }
    return row;
}

enum size_t MOST_LEVELS = MOST_WELL_EDGES + TRUNK_EDGES + 1;

struct LevelRows {
    uint[MOST_LEVELS] treads;
    uint[MOST_LEVELS] empty;
    uint[MOST_LEVELS] full;
    Material[MOST_LEVELS] filler;
    Array!int depths;
    Array!int rows;

    void release() {
        depths.release();
        rows.release();
    }
}

void trunkStops(ref Script world, ref Trunk trunk, ref Array!Position stops, ref LevelRows rows) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    int bottom = trunk.top + TRUNK_EDGES;
    int depth = bottom;
    while (depth >= 0) {
        SiteFrame level = graph.view.moveToLevel(forwarded(trunk.up, -depth), 0);
        int first = 0;
        if (depth == bottom) {
            first = 1;
        }
        int last = cells - 1;
        if (depth == 0) {
            last = trunk.ground - 1;
        }
        foreach (z; first .. last + 1) {
            Row row = ringRow(world, level, z);
            if (row.cells > 0 && row.cells <= MOST_TREAD_CELLS) {
                stops.append(walk.columnPosition(world, level, row.x, row.y, z + TREAD_STAND));
                float reach = sqrt(row.x * row.x + row.y * row.y);
                if (depth == 0 && reach > 0) {
                    trunk.outX = row.x * EXIT_REACH / reach;
                    trunk.outY = row.y * EXIT_REACH / reach;
                }
                rows.treads[depth] += 1;
                rows.depths.append(depth);
                rows.rows.append(z);
            } else if (row.cells == 0) {
                rows.empty[depth] += 1;
            } else {
                rows.full[depth] += 1;
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, level, 2, 2, z));
                if (held.exists) {
                    rows.filler[depth] = held.value;
                }
            }
        }
        depth -= 1;
    }
}

float overPlane(ref Script world) {
    Graph* graph = &world.game.world.graph;
    return graph.view.ensurePlaneHeight(ROOT, world.game.characterState.position) / cellOf(*graph);
}

void standAt(ref Script world, Position at) {
    world.mode(MovementMode.noclip);
    world.game.placeAt(at, world.game.blockLength());
    world.mode(MovementMode.walk);
    world.wait(CLIMB_SETTLE_SECONDS);
}

Position exitOf(ref Script world, ref const Trunk trunk) {
    return walk.columnPosition(world, trunk.up, trunk.outX, trunk.outY, trunk.ground + TREAD_STAND);
}

TrunkClimb climbFrom(ref Script world, ref const Trunk trunk, const(Position)[] stops) {
    TrunkClimb made;
    made.stops = stops.length;
    float from = overPlane(world);
    double start = world.time().value;
    made.reached = climb.followStops(world, stops);
    made.seconds = world.time().value - start;
    if (made.reached == stops.length) {
        world.look(climb.waypointTo(world, exitOf(world, trunk)).yaw, degrees(0));
        world.press(EXIT_SECONDS, Key.forward);
        world.wait(CLIMB_SETTLE_SECONDS);
    }
    made.cause = world.failure;
    world.takeFailure();
    world.releaseAll();
    made.over = overPlane(world);
    made.cells = made.over - from;
    made.across = climb.waypointTo(world, world.game.world.graph.ensureVertex(trunk.up)).horizontal.value / cellOf(world.game.world.graph);
    if (made.reached == stops.length && world.isOnGround() && made.across > CLEAR_OF_WELL && made.over > -PLANE_SLACK_CELLS) {
        made.climbed = Climbed.landed;
    } else {
        made.climbed = Climbed.stuck;
    }
    return made;
}

TrunkClimb climbTrunk(ref Script world, ref const Trunk found) {
    Array!Position stops;
    LevelRows rows;
    Trunk trunk = found;
    trunkStops(world, trunk, stops, rows);
    TrunkClimb made;
    made.stops = stops.length;
    if (stops.length >= LEAST_STAIR_ROWS) {
        standAt(world, stops.ptr[0]);
        made = climbFrom(world, trunk, stops.slice()[1 .. $]);
    }
    made.top = trunk.top;
    made.ground = trunk.ground;
    made.searched = trunk.searched;
    made.treads = rows.treads;
    made.empty = rows.empty;
    made.full = rows.full;
    made.filler = rows.filler;
    if (made.climbed == Climbed.stuck && made.reached + 1 < stops.length) {
        made.stuckDepth = rows.depths.ptr[made.reached + 1];
        made.stuckRow = rows.rows.ptr[made.reached + 1];
    }
    rows.release();
    stops.release();
    return made;
}

struct Descent {
    size_t stops;
    size_t reached;
    float cells = 0;
}

Descent descendTrunk(ref Script world, ref const Trunk trunk, const(Position)[] stops) {
    Descent made;
    made.stops = stops.length;
    standAt(world, stops[$ - 1]);
    float from = overPlane(world);
    Array!Position down;
    size_t index = stops.length - 1;
    while (index > 0) {
        index -= 1;
        down.append(stops[index]);
    }
    made.reached = 1 + climb.followStops(world, down.slice());
    world.takeFailure();
    world.releaseAll();
    world.wait(CLIMB_SETTLE_SECONDS);
    made.cells = from - overPlane(world);
    down.release();
    return made;
}

size_t markedCells(ref Script world, ref const Trunk trunk) {
    Material lamp = materialNamed(MOUTH_LAMP);
    size_t found = 0;
    foreach (z; trunk.ground .. trunk.ground + MARK_ROWS) {
        world.game.generateWithin(walk.cellPosition(world, trunk.up, 0, 0, z), Length(MARK_REACH * cellOf(world.game.world.graph)));
        foreach (y; -MARK_REACH .. MARK_REACH) {
            foreach (x; -MARK_REACH .. MARK_REACH) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, trunk.up, x, y, z));
                if (held.exists && held.value == lamp) {
                    found += 1;
                }
            }
        }
    }
    return found;
}

enum string MOUTH_LAMP = "worlds:watch-lamp";
enum int MARK_ROWS = 6;
enum int MARK_REACH = 8;

void voidClimb(ref Script world) {
    world.defaultWorld();
    Array!Trunk trunks;
    findTrunks(world.game.world.graph, TESTED_TRUNKS, trunks);
    world.check(trunks.length == TESTED_TRUNKS, "found %zu wells near spawn that reach the void, not %zu", trunks.length, TESTED_TRUNKS);
    size_t climbedOut = 0;
    TrunkClimb first;
    foreach (index, ref trunk; trunks.slice()) {
        TrunkClimb made = climbTrunk(world, trunk);
        if (index == 0) {
            first = made;
        }
        if (made.climbed == Climbed.landed) {
            climbedOut += 1;
        }
    }
    world.claim(Topic.structures, "A well whose rock ends within five edges goes on down as a stair trunk through the void under the crust: a body set on the trunk's lowest landing, three edges under the well's foot, climbs it tread by tread, up through the well and out at the mouth onto the ground beside it.", trunks.length > 0 && climbedOut == trunks.length, Measure.of("trunks climbed", trunks.length), Measure.of("came out on the ground", climbedOut), Measure.of("treads on the first", first.stops), Measure.of("cells it rose", first.cells), Measure.of("seconds", first.seconds), Measure.of("cells from the well's axis at the end", first.across));
    trunks.release();
}

void voidWay(ref Script world) {
    world.defaultWorld();
    Array!Trunk trunks;
    findTrunks(world.game.world.graph, 1, trunks);
    world.check(trunks.length == 1, "no well near spawn reaches the void");
    if (!world.isFailed) {
        Trunk trunk = trunks.ptr[0];
        world.claim(Topic.navigation, "Near where Worlds starts there is a well that leads into the void under the crust: among the ground vertices nearest the start, one holds a port whose rock ends within five edges.", trunk.searched > 0, Measure.of("ground vertices searched", trunk.searched), Measure.of("well's landing this many edges down", trunk.top));
        size_t lamps = markedCells(world, trunk);
        world.claim(Topic.navigation, "A well that leads into the void is marked on the ground: a watch lamp stands on a stone post beside its mouth.", lamps > 0, Measure.of("watch lamp cells over the mouth", lamps));
    }
    if (!world.isFailed) {
        Trunk trunk = trunks.ptr[0];
        Array!Position stops;
        LevelRows rows;
        trunkStops(world, trunk, stops, rows);
        rows.release();
        Descent down = descendTrunk(world, trunk, stops.slice());
        bool bottomed = down.reached == stops.length && world.isOnGround();
        TrunkClimb up = climbFrom(world, trunk, stops.slice()[1 .. $]);
        world.claim(Topic.structures, "A body walks from beside a well's mouth near the start down the well and its trunk to the trunk's foot in the void, and climbs back up and out onto the ground.", bottomed && up.climbed == Climbed.landed, Measure.of("treads", stops.length), Measure.of("treads walked down", down.reached), Measure.of("cells descended", down.cells), Measure.of("treads climbed", up.reached), Measure.of("seconds climbing", up.seconds), Measure.of("cells over the ground plane at the end", up.over), Measure.of("cells from the well's axis at the end", up.across), Measure.of("stuck", causeOf(up)));
        world.passage(Place.wellMouth, Place.voidLattice, Way.walked, bottomed);
        world.passage(Place.voidLattice, Place.wellMouth, Way.walked, up.climbed == Climbed.landed);
        stops.release();
    }
    trunks.release();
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
    Kind.brokenFlight: "stairs through a vertex whose flight jumps (tread rows not 45 degrees apart the same way)",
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
            if (!(turn * way > 0 && fabs(fabs(turn) - TREAD_TURN) <= TREAD_SLACK)) {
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
    RegionWeights weights;
    double seedOdds = 0;

    static RegionRule make() {
        RegionRule rule;
        rule.memo = cast(Memo*) calloc(1, Memo.sizeof);
        rule.weights = bound!RegionWeights(&readApi, REGIONS_NODE);
        rule.seedOdds = readApi.setting(&readApi, LATTICE_MOD, SEED_SETTING);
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

const(char)[] kindNameOf(uint kind, uint count) {
    MaybeIndex!Content node = readApi.find(&readApi, REGIONS_NODE);
    const(char)[] name = "";
    if (node.exists) {
        uint listed = 0;
        foreach (index; 0 .. readApi.edgeCount(&readApi, node.value)) {
            EdgeView edge = readApi.edgeAt(&readApi, node.value, index);
            if (edge.kind == KINDS_EDGE) {
                if (listed == kind) {
                    name = readApi.nameOf(&readApi, edge.to);
                }
                listed += 1;
            } else if (edge.kind == BETWEEN_EDGE && kind == count) {
                name = readApi.nameOf(&readApi, edge.to);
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

Maybe!SiteFrame placeOfKind(ref Graph graph, const(char)[] wanted, Sought sought) {
    Maybe!SiteFrame first = seedUnderSpawn(graph);
    Maybe!SiteFrame found;
    if (first.exists) {
        Array!Sample samples;
        sampleVoid(graph, first.value, MOST_PLACE_SAMPLES, samples);
        RegionRule rule = RegionRule.make();
        size_t index = 0;
        while (!found.exists && index < samples.length) {
            Sample sample = samples.ptr[index];
            Regioned region = rule.regionOf(graph, sample.at, sample.vertex);
            if (region.kind < rule.weights.kinds.count && (wanted.length == 0 || kindNameOf(region.kind, rule.weights.kinds.count) == wanted) && isSought(graph, rule, sample, region, sought)) {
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

void printRegions(FILE* output, ref const RegionTally tally) {
    size_t sampled = 0;
    foreach (count; tally.vertices) {
        sampled += count;
    }
    sampled = higherOf(sampled, cast(size_t) 1);
    fprintf(output, "  regions, by the painter's rule (a vertex belongs to the nearest seed within %d edges, seeds %.4f of vertices, the kind picked from the seed): of the vertices sampled, by kind: share, pieces (bodies of solid cells) in the window, solid cells in the window\n", REGION_REACH, tally.seedOdds);
    foreach (kind; 0 .. tally.kinds + 1) {
        const(char)[] name = kindNameOf(kind, tally.kinds);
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

void census(ref Script world, ref const Kinds kinds, ref Tally tally, size_t most, size_t trunks) {
    Graph* graph = &world.game.world.graph;
    Maybe!SiteFrame seed = seedUnderSpawn(*graph);
    world.check(seed.exists, "no vertex %d edges under a ground vertex near spawn lies in the open void", SEED_EDGES);
    if (seed.exists) {
        Array!Sample samples;
        sampleVoid(*graph, seed.value, most, samples);
        RegionRule rule = RegionRule.make();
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
            masks.append(builtOf(window));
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
enum size_t MOST_GAPPED_SHARE = 10;
enum double LEAST_BUILT_CONTRAST = 0.1;
enum size_t FAR_RING = 3;
static assert(FAR_RING <= REGION_REACH);

void voidStairs(ref Script world) {
    world.defaultWorld();
    Kinds kinds = Kinds.named();
    Tally tally;
    census(world, kinds, tally, TESTED_SAMPLES, 0);
    world.claim(Topic.structures, "Most pole stairs in the void under the default world can be climbed: a body set on a stair's lowest tread near a vertex and walked up it tread by tread steps off onto the floor at the vertex.", tally.climbed > 0 && tally.landed * 2 > tally.climbed, Measure.of("vertices sampled", tally.sampled), Measure.of("stairs walked", tally.climbed), Measure.of("reached the floor", tally.landed), Measure.of("stairs ending under a floor", tally.vertices[Kind.cappedStair]));
    world.claim(Topic.structures, "A floor laid at a vertex of the void's lattice is whole: fewer than one in ten has open cells between its floor cells.", tally.floors > 0 && tally.vertices[Kind.slabGap] * MOST_GAPPED_SHARE < tally.floors, Measure.of("floors", tally.floors), Measure.of("floors with gaps", tally.vertices[Kind.slabGap]), Measure.of("open cells between floor cells", tally.cells[Kind.slabGap]));
    double near = builtShareAt(tally.regions, 1);
    double far = builtShareAt(tally.regions, FAR_RING);
    world.claim(Topic.structures, "The void under the default world is made of places, each built of its own things: around the vertices nearest the open void under spawn, what is built one edge apart is more alike than what is built three edges apart.", tally.regions.builtPairs[1] > 0 && tally.regions.builtPairs[FAR_RING] > 0 && near > far + LEAST_BUILT_CONTRAST, Measure.of("share of materials held in common one edge apart", near), Measure.of("three edges apart", far), Measure.of("pairs one edge apart", tally.regions.builtPairs[1]), Measure.of("pairs three edges apart", tally.regions.builtPairs[FAR_RING]));
    tally.release();
}

void printTally(FILE* output, ref const Tally tally) {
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
            const(char)[] name = materialNames.ptr[id];
            fprintf(output, " %.*s x%zu", cast(int) name.length, name.ptr, count);
        }
    }
    fprintf(output, "\n");
    printLeans(output, "  lean from gravity of the edge under each stair that was climbed onto its floor, degrees:", tally.landedLeans.slice());
    printLeans(output, "  lean of the edge under each stair the body was stuck on:", tally.stuckLeans.slice());
    fprintf(output, "  floors on a well's trunk: %zu of %zu floors\n", tally.floorsOnTrunks, tally.floors);
    printRegions(output, tally.regions);
    fprintf(output, "  wells near spawn whose trunk reaches the void, each climbed from its lowest landing to the ground: %zu\n", tally.trunks.length);
    foreach (index, ref climbed; tally.trunks.slice()) {
        fprintf(output, "    trunk %zu (landing %d edges down, ground %d cells over the plane, %zu ground vertices searched): %s, %zu of %zu treads, %.1f s, rose %.0f cells, ends %.1f cells from the axis and %.1f over the plane %s\n", index, climbed.top, climbed.ground, climbed.searched, climbedName(climbed.climbed).ptr, climbed.reached, climbed.stops, climbed.seconds, cast(double) climbed.cells, cast(double) climbed.across, cast(double) climbed.over, climbed.cause.ptr);
        fprintf(output, "      stuck going to row %d over the vertex %d edges down; rows by edge down from the mouth, tread/empty/full (filler):", climbed.stuckRow, climbed.stuckDepth);
        foreach (level; 0 .. climbed.top + TRUNK_EDGES + 1) {
            const(char)[] filler = materialNames.ptr[climbed.filler[level].id];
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

ExitStatus printVoidCensus(FILE* output, Worldgen worldgen, Maybe!float samples) {
    ClientConfig config;
    Game game = Game.make(worldgen, config.reach);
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
        Script script = Script.make(&game, stderr);
        Kinds kinds = Kinds.named();
        Tally tally;
        census(script, kinds, tally, most, CENSUS_TRUNKS);
        if (script.isFailed) {
            fprintf(output, "void-census: %s\n", script.failure.ptr);
        } else {
            printTally(output, tally);
            done = true;
        }
        tally.release();
    }
    game.release();
    return exitStatus(done);
}

enum size_t DEFAULT_BOULDER_SAMPLES = 100;
enum size_t MOST_BOULDER_SAMPLES = 200;
enum size_t MOST_BOULDER_VERTICES = 8000;
enum uint POWER_STEPS = 64;
enum double CELL_MOMENT = 12;
enum uint REACH_BINS = 8;
enum double REACH_BIN = 0.075;
enum uint RADIUS_HALVINGS = 40;
enum float BLOCK_CLEAR_EDGES = 1.25f;
enum size_t LEAST_MEASURED_CELLS = 64;
enum uint LIBRARY_TAG = tagNamed("library:library");
immutable int[3][6] STEPS = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]];

enum Held : ubyte {
    open,
    rock,
    solid,
    unread,
}

struct Block {
    int half;
    Array!Held cells;
    Array!(Vec4!double) points;

    int side() const {
        return 2 * half;
    }

    bool isInside(int x, int y, int z) const {
        return x >= -half && x < half && y >= -half && y < half && z >= -half && z < half;
    }

    size_t indexOf(int x, int y, int z) const {
        return (cast(size_t)(z + half) * side + (y + half)) * side + (x + half);
    }

    Vec3!int cellAt(size_t index) const {
        return Vec3!int(cast(int)(index % side) - half, cast(int)(index / side % side) - half, cast(int)(index / (side * side)) - half);
    }

    void release() {
        cells.release();
        points.release();
    }
}

struct BoulderShape {
    size_t cells;
    size_t surface;
    double reach = 0;
    double elongation = 0;
    double boxShare = 0;
    double faceShare = 0;
}

struct FoundBoulder {
    SiteFrame vertex;
    Vec4!double centre;
    BoulderShape shape;
    BoulderShape sphere;
    size_t touching;
    size_t atBoundary;
    size_t unread;
    size_t pieces;
    size_t cutBodies;
    size_t acrossFaces;
    size_t besideFaces;
}

size_t changesAcross(ref const Block block, const(bool)[] chosen, uint axis, int low) {
    size_t changes = 0;
    foreach (first; -block.half .. block.half) {
        foreach (second; -block.half .. block.half) {
            int[3] near = [first, second, low];
            int[3] far = [first, second, low + 1];
            near[axis] = low;
            far[axis] = low + 1;
            near[(axis + 1) % 3] = first;
            far[(axis + 1) % 3] = first;
            near[(axis + 2) % 3] = second;
            far[(axis + 2) % 3] = second;
            if (chosen[block.indexOf(near[0], near[1], near[2])] != chosen[block.indexOf(far[0], far[1], far[2])]) {
                changes += 1;
            }
        }
    }
    return changes;
}

int distanceFrom(int cell) {
    if (cell >= 0) {
        return cell;
    } else {
        return -1 - cell;
    }
}

Block readBlock(ref Script world, SiteFrame vertex, ref const BoulderMaterials rocks) {
    Graph* graph = &world.game.world.graph;
    world.game.generateWithin((*graph).ensureVertex(vertex), world.game.blockLength());
    Block block;
    block.half = graph.layout.dimension;
    Face[3] sides = [vertex.xSide, vertex.ySide, vertex.zSide()];
    byte[3] signs = [vertex.xSign, vertex.ySign, vertex.zSign];
    foreach (z; -block.half .. block.half) {
        foreach (y; -block.half .. block.half) {
            foreach (x; -block.half .. block.half) {
                int[3] along = [x, y, z];
                int[3] cell;
                uint node = vertex.node;
                foreach (axis; 0 .. 3) {
                    if ((along[axis] < 0) != (signs[axis] < 0)) {
                        node = graph.view.ensureNeighborSlot(node, sides[axis]);
                    }
                    cell[sideAxis(vertex.corner, sides[axis])] = distanceFrom(along[axis]);
                }
                const(Chunk)* chunk = graph.chunks.at(ChunkSlot(node, vertex.corner));
                Held held = Held.unread;
                if (chunk.state == ChunkState.populated) {
                    Material material = chunk.voxels.at(cellIndex(graph.layout.dimension, cell[0], cell[1], cell[2]));
                    held = heldOf(material, rocks);
                }
                block.cells.append(held);
                block.points.append(columnPoint(graph.layout, ColumnSpot(x + 0.5f, y + 0.5f, z + 0.5f)).v.as!double());
            }
        }
    }
    return block;
}

Held heldOf(Material material, ref const BoulderMaterials rocks) {
    if (rocks.isBoulder(material)) {
        return Held.rock;
    } else if (material == Material.none) {
        return Held.open;
    } else {
        return Held.solid;
    }
}

uint rootOf(ref Array!uint parents, uint cell) {
    uint at = cell;
    while (parents.ptr[at] != at) {
        parents.ptr[at] = parents.ptr[parents.ptr[at]];
        at = parents.ptr[at];
    }
    return at;
}

Maybe!size_t besideOf(ref const Block block, size_t index, int[3] step) {
    Vec3!int cell = block.cellAt(index);
    int x = cell.x + step[0];
    int y = cell.y + step[1];
    int z = cell.z + step[2];
    if (block.isInside(x, y, z)) {
        return Maybe!size_t.of(block.indexOf(x, y, z));
    } else {
        return Maybe!size_t.init;
    }
}

FoundBoulder boulderIn(ref const Block block, SiteFrame vertex, double cell) {
    FoundBoulder found;
    found.vertex = vertex;
    Array!uint parents;
    parents.resize(block.cells.length);
    foreach (index; 0 .. cast(uint) block.cells.length) {
        parents.ptr[index] = index;
    }
    foreach (index; 0 .. block.cells.length) {
        if (block.cells.ptr[index] == Held.rock) {
            foreach (step; STEPS) {
                Maybe!size_t beside = besideOf(block, index, step);
                if (beside.exists && block.cells.ptr[beside.value] == Held.rock) {
                    parents.ptr[rootOf(parents, cast(uint) beside.value)] = rootOf(parents, cast(uint) index);
                }
            }
        }
    }
    Array!uint sizes;
    sizes.resize(block.cells.length);
    sizes.slice()[] = 0;
    Array!Held reached;
    reached.resize(block.cells.length);
    reached.slice()[] = Held.open;
    foreach (index; 0 .. cast(uint) block.cells.length) {
        if (block.cells.ptr[index] == Held.rock) {
            uint root = rootOf(parents, index);
            sizes.ptr[root] += 1;
            foreach (step; STEPS) {
                if (!besideOf(block, index, step).exists) {
                    reached.ptr[root] = Held.solid;
                }
            }
        }
    }
    Maybe!uint largest;
    foreach (index; 0 .. cast(uint) block.cells.length) {
        if (block.cells.ptr[index] == Held.rock && rootOf(parents, index) == index) {
            if (reached.ptr[index] == Held.solid) {
                found.cutBodies += 1;
            } else {
                found.pieces += 1;
                if (!largest.exists || sizes.ptr[index] > sizes.ptr[largest.value]) {
                    largest = Maybe!uint.of(index);
                }
            }
        }
    }
    reached.release();
    if (largest.exists) {
        Array!bool inBoulder;
        inBoulder.resize(block.cells.length);
        foreach (index; 0 .. cast(uint) block.cells.length) {
            inBoulder.ptr[index] = block.cells.ptr[index] == Held.rock && rootOf(parents, index) == largest.value;
        }
        found.shape = shapeIn(block, inBoulder.slice(), cell);
        found.centre = centroidIn(block, inBoulder.slice());
        foreach (index; 0 .. block.cells.length) {
            if (inBoulder.ptr[index]) {
                foreach (step; STEPS) {
                    Maybe!size_t beside = besideOf(block, index, step);
                    if (!beside.exists) {
                        found.atBoundary += 1;
                    } else if (block.cells.ptr[beside.value] == Held.solid) {
                        found.touching += 1;
                    } else if (block.cells.ptr[beside.value] == Held.unread) {
                        found.unread += 1;
                    }
                }
            }
        }
        found.sphere = sphereLike(block, found.centre, found.shape.cells, cell);
        foreach (axis; 0 .. 3) {
            found.acrossFaces += changesAcross(block, inBoulder.slice(), axis, -1);
            found.besideFaces += changesAcross(block, inBoulder.slice(), axis, -2) + changesAcross(block, inBoulder.slice(), axis, 0);
        }
        inBoulder.release();
    }
    parents.release();
    sizes.release();
    return found;
}

Vec4!double centroidIn(ref const Block block, const(bool)[] chosen) {
    Vec4!double sum;
    foreach (index, isChosen; chosen) {
        if (isChosen) {
            sum = sum + block.points.ptr[index];
        }
    }
    return sum.toPoint().v;
}

size_t countWithin(ref const Block block, Vec4!double centre, double coshRadius) {
    size_t count = 0;
    foreach (point; block.points.slice()) {
        if (-point.minkowski(centre) < coshRadius) {
            count += 1;
        }
    }
    return count;
}

BoulderShape sphereLike(ref const Block block, Vec4!double centre, size_t cells, double cell) {
    double least = 1;
    double most = cosh(cast(double) block.half * cell * 2);
    foreach (_; 0 .. RADIUS_HALVINGS) {
        double middle = (least + most) / 2;
        if (countWithin(block, centre, middle) < cells) {
            least = middle;
        } else {
            most = middle;
        }
    }
    Array!bool inSphere;
    inSphere.resize(block.cells.length);
    foreach (index, point; block.points.slice()) {
        inSphere.ptr[index] = -point.minkowski(centre) < most;
    }
    BoulderShape shape = shapeIn(block, inSphere.slice(), cell);
    inSphere.release();
    return shape;
}

bool isBlockInVoid(ref Graph graph, SiteFrame vertex) {
    Position at = graph.ensureVertex(vertex);
    float depth = -graph.view.ensurePlaneHeight(ROOT, at);
    float margin = BLOCK_CLEAR_EDGES * graph.view.edgeOf();
    return depth - margin > graph.view.ensureUndersideAt(ROOT, at) && depth + margin < graph.view.ensureBottomAt(ROOT, at);
}

bool isUnderLibrary(ref Graph graph, uint slot) {
    Grounds grounds = graph.view.ensureGrounds(slot);
    uint index = 0;
    while (index < grounds.count && graph.horospheres.tagOf(grounds.items[index].horosphere) != KindTag.of(LIBRARY_TAG)) {
        index += 1;
    }
    return index < grounds.count;
}

struct GrowthTally {
    size_t cells;
    size_t taken;
    size_t across;
    size_t offRock;
    size_t covered;
    size_t[256] coveredBy;
}

void tallyGrowth(ref Script world, SiteFrame vertex, Material growth, ref GrowthTally tally) {
    Graph* graph = &world.game.world.graph;
    ubyte dimension = graph.layout.dimension;
    Face[3] sides = [vertex.xSide, vertex.ySide, vertex.zSide()];
    foreach (octant; 0 .. 8) {
        uint node = vertex.node;
        foreach (axis; 0 .. 3) {
            if (((octant >> axis) & 1) != 0) {
                node = graph.view.ensureNeighborSlot(node, sides[axis]);
            }
        }
        ChunkSlot slot = ChunkSlot(node, vertex.corner);
        const(Chunk)* chunk = graph.chunks.at(slot);
        if (chunk.state == ChunkState.populated && !chunk.voxels.isUniform()) {
            Grounds grounds = graph.view.ensureGrounds(node);
            const(Material)[] cells = chunk.voxels.cells(dimension);
            foreach (index, material; cells) {
                if (material == growth) {
                    tally.cells += 1;
                    if (sownDownOf(world.game, grounds, slot, cells, cast(uint) index).exists) {
                        tally.taken += 1;
                    } else {
                        uint terrain = 0;
                        while (grounds.items[terrain].fill != Fill.terrain) {
                            terrain += 1;
                        }
                        Vec3!int at = Vec3!int(cast(int)(index % dimension), cast(int)(index / dimension % dimension), cast(int)(index / (dimension * dimension)));
                        Vec3!int up = CELL_STEPS[grounds.items[terrain].surface.risingNeighbor(vertex.corner, graph.layout, at)];
                        Vec3!int below = Vec3!int(at.x - up.x, at.y - up.y, at.z - up.z);
                        Vec3!int above = Vec3!int(at.x + up.x, at.y + up.y, at.z + up.z);
                        if (!isInside(dimension, below) || !isInside(dimension, above)) {
                            tally.across += 1;
                        } else if (!isGroundForPlant(growth, cells[cellIndex(dimension, below.x, below.y, below.z)])) {
                            tally.offRock += 1;
                        } else {
                            tally.covered += 1;
                            tally.coveredBy[cells[cellIndex(dimension, above.x, above.y, above.z)].id] += 1;
                        }
                    }
                }
            }
        }
    }
}

struct DustTally {
    size_t tops;
    size_t dustyTops;
    size_t unders;
    size_t dustyUnders;
    size_t[256] byDust;

    void add(ref const DustTally other) {
        tops += other.tops;
        dustyTops += other.dustyTops;
        unders += other.unders;
        dustyUnders += other.dustyUnders;
        foreach (id, count; other.byDust) {
            byDust[id] += count;
        }
    }

    ubyte mostDust() const {
        ubyte most = 0;
        foreach (id, count; byDust) {
            if (count > byDust[most]) {
                most = cast(ubyte) id;
            }
        }
        return most;
    }
}

void tallyDustIn(ref Script world, ChunkSlot slot, ref const BoulderMaterials rocks, ref DustTally tally) {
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
            if (rocks.isBoulder(material)) {
                Vec3!int at = Vec3!int(cast(int)(index % dimension), cast(int)(index / dimension % dimension), cast(int)(index / (dimension * dimension)));
                Vec3!int up = CELL_STEPS[grounds.items[terrain].surface.risingNeighbor(slot.corner, graph.layout, at)];
                Vec3!int below = Vec3!int(at.x - up.x, at.y - up.y, at.z - up.z);
                Vec3!int above = Vec3!int(at.x + up.x, at.y + up.y, at.z + up.z);
                if (isInside(dimension, above) && !rocks.isBoulder(cells[cellIndex(dimension, above.x, above.y, above.z)])) {
                    tally.tops += 1;
                    if (rocks.isDust(material)) {
                        tally.dustyTops += 1;
                        tally.byDust[material.id] += 1;
                    }
                }
                if (isInside(dimension, below) && !rocks.isBoulder(cells[cellIndex(dimension, below.x, below.y, below.z)])) {
                    tally.unders += 1;
                    if (rocks.isDust(material)) {
                        tally.dustyUnders += 1;
                    }
                }
            }
        }
    }
}

void tallyDust(ref Script world, SiteFrame vertex, ref const BoulderMaterials rocks, ref DustTally tally) {
    Graph* graph = &world.game.world.graph;
    Face[3] sides = [vertex.xSide, vertex.ySide, vertex.zSide()];
    foreach (octant; 0 .. 8) {
        uint node = vertex.node;
        foreach (axis; 0 .. 3) {
            if (((octant >> axis) & 1) != 0) {
                node = graph.view.ensureNeighborSlot(node, sides[axis]);
            }
        }
        tallyDustIn(world, ChunkSlot(node, vertex.corner), rocks, tally);
    }
}

size_t searchBoulders(ref Script world, size_t most, ref Array!FoundBoulder found) {
    Graph* graph = &world.game.world.graph;
    BoulderMaterials rocks = BoulderMaterials.read();
    double cell = edgeLength(graph.layout).value / (2 * graph.layout.dimension);
    Maybe!SiteFrame seed = seedUnderSpawn(*graph);
    world.check(seed.exists, "no vertex %d edges under a ground vertex near spawn lies in the open void", SEED_EDGES);
    size_t visited = 0;
    if (seed.exists) {
        Array!Sample samples;
        sampleVoid(*graph, seed.value, MOST_BOULDER_VERTICES, samples);
        size_t index = 0;
        while (index < samples.length && found.length < most) {
            SiteFrame vertex = samples.ptr[index].up;
            if (!isUnderLibrary(*graph, vertex.node) && isBlockInVoid(*graph, vertex)) {
                visited += 1;
                Block block = readBlock(world, vertex, rocks);
                FoundBoulder boulder = boulderIn(block, vertex, cell);
                if (boulder.shape.cells > 0) {
                    found.append(boulder);
                }
                block.release();
            }
            index += 1;
        }
        samples.release();
    }
    return visited;
}

Vec3!double tangentOf(ref const Motion!double toCentre, Vec4!double point) {
    Vec4!double moved = toCentre * point;
    double spread = sqrt(moved.c[0] * moved.c[0] + moved.c[1] * moved.c[1] + moved.c[2] * moved.c[2]);
    double factor = 1;
    if (spread > 0) {
        factor = asinh(spread) / spread;
    }
    return Vec3!double(moved.c[0] * factor, moved.c[1] * factor, moved.c[2] * factor);
}

double[3] timesInertia(ref const double[3][3] inertia, double[3] axis) {
    double[3] made = 0;
    foreach (row; 0 .. 3) {
        foreach (column; 0 .. 3) {
            made[row] += inertia[row][column] * axis[column];
        }
    }
    return made;
}

double largestRoot(ref const double[3][3] inertia, ref double[3] axis) {
    double[3] guess = [1, 0.5, 0.25];
    double root = 0;
    foreach (_; 0 .. POWER_STEPS) {
        double[3] next = timesInertia(inertia, guess);
        root = sqrt(next[0] * next[0] + next[1] * next[1] + next[2] * next[2]);
        if (root > 0) {
            guess = [next[0] / root, next[1] / root, next[2] / root];
        }
    }
    axis = guess;
    return root;
}

double elongationOf(const(Vec3!double)[] spots, double cell) {
    double[3][3] inertia = 0;
    foreach (axis; 0 .. 3) {
        inertia[axis][axis] = cell * cell / CELL_MOMENT;
    }
    foreach (spot; spots) {
        double[3] at = [spot.x, spot.y, spot.z];
        foreach (row; 0 .. 3) {
            foreach (column; 0 .. 3) {
                inertia[row][column] += at[row] * at[column] / spots.length;
            }
        }
    }
    double trace = inertia[0][0] + inertia[1][1] + inertia[2][2];
    double[3] first;
    double largest = largestRoot(inertia, first);
    foreach (row; 0 .. 3) {
        foreach (column; 0 .. 3) {
            inertia[row][column] -= largest * first[row] * first[column];
        }
    }
    double[3] second;
    double middle = largestRoot(inertia, second);
    double smallest = trace - largest - middle;
    return sqrt(largest / higherOf(smallest, double.min_normal));
}

bool isSurfaceIn(ref const Block block, const(bool)[] chosen, size_t index) {
    uint open = 0;
    foreach (step; STEPS) {
        Maybe!size_t beside = besideOf(block, index, step);
        if (!beside.exists || !chosen[beside.value]) {
            open += 1;
        }
    }
    return open > 0;
}

BoulderShape shapeIn(ref const Block block, const(bool)[] chosen, double cell) {
    BoulderShape shape;
    Vec4!double centre = centroidIn(block, chosen);
    Motion!double toCentre = Motion!double.shiftTo(Point!double(centre)).inverse();
    Array!(Vec3!double) spots;
    int[3] least = [block.half, block.half, block.half];
    int[3] most = [-block.half, -block.half, -block.half];
    foreach (index, isChosen; chosen) {
        if (isChosen) {
            shape.cells += 1;
            Vec3!double spot = tangentOf(toCentre, block.points.ptr[index]);
            spots.append(spot);
            shape.reach = higherOf(shape.reach, sqrt(spot.x * spot.x + spot.y * spot.y + spot.z * spot.z));
            Vec3!int at = block.cellAt(index);
            int[3] along = [at.x, at.y, at.z];
            foreach (axis; 0 .. 3) {
                least[axis] = lowerOf(least[axis], along[axis]);
                most[axis] = higherOf(most[axis], along[axis]);
            }
        }
    }
    shape.elongation = elongationOf(spots.slice(), cell);
    spots.release();
    size_t[6] faces;
    size_t onBox = 0;
    foreach (index, isChosen; chosen) {
        if (isChosen && isSurfaceIn(block, chosen, index)) {
            shape.surface += 1;
            Vec3!int at = block.cellAt(index);
            int[3] along = [at.x, at.y, at.z];
            uint touched = 0;
            foreach (axis; 0 .. 3) {
                if (along[axis] == least[axis]) {
                    faces[2 * axis] += 1;
                    touched += 1;
                }
                if (along[axis] == most[axis]) {
                    faces[2 * axis + 1] += 1;
                    touched += 1;
                }
            }
            if (touched > 0) {
                onBox += 1;
            }
        }
    }
    size_t largest = 0;
    foreach (count; faces) {
        largest = higherOf(largest, count);
    }
    if (shape.surface > 0) {
        shape.boxShare = cast(double) onBox / shape.surface;
        shape.faceShare = cast(double) largest / shape.surface;
    }
    return shape;
}

struct BoulderTally {
    size_t visited;
    size_t boulders;
    size_t measured;
    size_t[REACH_BINS] reaches;
    size_t leastCells = size_t.max;
    size_t mostCells;
    size_t allCells;
    double elongations = 0;
    double mostElongation = 0;
    size_t elongated;
    double boxShares = 0;
    double mostBox = 0;
    double faceShares = 0;
    double mostFace = 0;
    double leastReach = double.infinity;
    double mostReach = 0;
    double sphereBoxShares = 0;
    double sphereFaceShares = 0;
    double mostOverSphere = -1;
    size_t touching;
    size_t touchingCells;
    size_t atBoundary;
    size_t unread;
    size_t broken;
    size_t acrossFaces;
    size_t besideFaces;
    size_t cutBodies;
    uint across;
    double cell = 0;
    GrowthTally growth;
    DustTally dust;
    size_t[256] dustedBoulders;
    size_t bareBoulders;

    void addDust(ref const DustTally own) {
        dust.add(own);
        if (own.dustyTops == 0) {
            bareBoulders += 1;
        } else {
            dustedBoulders[own.mostDust()] += 1;
        }
    }

    void add(ref const FoundBoulder boulder) {
        BoulderShape shape = boulder.shape;
        boulders += 1;
        if (shape.cells >= LEAST_MEASURED_CELLS) {
            measured += 1;
            boxShares += shape.boxShare;
            mostBox = higherOf(mostBox, shape.boxShare);
            faceShares += shape.faceShare;
            mostFace = higherOf(mostFace, shape.faceShare);
            sphereBoxShares += boulder.sphere.boxShare;
            sphereFaceShares += boulder.sphere.faceShare;
            mostOverSphere = higherOf(mostOverSphere, shape.boxShare - boulder.sphere.boxShare);
        }
        reaches[lowerOf(cast(size_t)(shape.reach / REACH_BIN), cast(size_t)(REACH_BINS - 1))] += 1;
        leastCells = lowerOf(leastCells, shape.cells);
        mostCells = higherOf(mostCells, shape.cells);
        allCells += shape.cells;
        elongations += shape.elongation;
        mostElongation = higherOf(mostElongation, shape.elongation);
        if (shape.elongation > ELONGATED) {
            elongated += 1;
        }
        leastReach = lowerOf(leastReach, shape.reach);
        mostReach = higherOf(mostReach, shape.reach);
        if (boulder.touching > 0) {
            touching += 1;
            touchingCells += boulder.touching;
        }
        atBoundary += boulder.atBoundary;
        unread += boulder.unread;
        acrossFaces += boulder.acrossFaces;
        besideFaces += boulder.besideFaces;
        cutBodies += boulder.cutBodies;
        if (boulder.pieces > 1) {
            broken += 1;
        }
    }
}

enum double ELONGATED = 1.5;

BoulderTally tallyBoulders(ref Script world, size_t most) {
    Array!FoundBoulder found;
    BoulderTally tally;
    tally.visited = searchBoulders(world, most, found);
    tally.across = 2 * world.game.world.graph.layout.dimension;
    tally.cell = edgeLength(world.game.world.graph.layout).value / tally.across;
    BoulderMaterials rocks = BoulderMaterials.read();
    Material growth = materialNamed("base:rockglow");
    foreach (ref boulder; found.slice()) {
        tally.add(boulder);
        tallyGrowth(world, boulder.vertex, growth, tally.growth);
        DustTally own;
        tallyDust(world, boulder.vertex, rocks, own);
        tally.addDust(own);
    }
    found.release();
    return tally;
}

void printBoulderTally(FILE* output, ref const BoulderTally tally) {
    size_t count = higherOf(tally.boulders, cast(size_t) 1);
    fprintf(output, "boulder-census: %zu vertices of the open void under spawn read (the block of cells around each, %u across), nearest first, leaving out vertices under a library and those whose block reaches within %.2f edges of the crust's underside or the bottom; %zu holding a boulder; a cell along an edge is %.4f units\n", tally.visited, tally.across, cast(double) BLOCK_CLEAR_EDGES, tally.boulders, tally.cell);
    fprintf(output, "  cells a boulder: least %zu, mean %.0f, most %zu; reach from its centre: least %.3f, most %.3f units (%.1f to %.1f cells along an edge)\n", tally.leastCells, cast(double) tally.allCells / count, tally.mostCells, tally.leastReach, tally.mostReach, tally.leastReach / tally.cell, tally.mostReach / tally.cell);
    fprintf(output, "  boulders by reach, bins of %.3f units:", REACH_BIN);
    foreach (bin, reached; tally.reaches) {
        fprintf(output, " %.3f-%.3f: %zu", bin * REACH_BIN, (bin + 1) * REACH_BIN, reached);
    }
    fprintf(output, "\n");
    fprintf(output, "  elongation (root of the largest over the smallest principal moment): mean %.2f, most %.2f; %zu of %zu over %.1f\n", tally.elongations / count, tally.mostElongation, tally.elongated, tally.boulders, ELONGATED);
    size_t measured = higherOf(tally.measured, cast(size_t) 1);
    fprintf(output, "  of the %zu boulders of at least %zu cells, surface cells on the faces of the boulder's bounding box in the block's grid: mean %.3f, most %.3f (a box squared to the grid: 1); a ball of the same cells about the same centre in the same grid: mean %.3f; most a boulder exceeds its ball by %.3f\n", tally.measured, LEAST_MEASURED_CELLS, tally.boxShares / measured, tally.mostBox, tally.sphereBoxShares / measured, tally.mostOverSphere);
    fprintf(output, "  surface cells on the largest single face of that box: mean %.3f, most %.3f (a cube: 1/6); the ball: mean %.3f\n", tally.faceShares / measured, tally.mostFace, tally.sphereFaceShares / measured);
    fprintf(output, "  boulders with a cell beside a solid block of another material: %zu (%zu sides); sides of boulder cells on the block's boundary: %zu; sides beside a cell not generated: %zu; blocks holding more than one whole body of boulder material: %zu; bodies of it cut by the blocks' boundaries, left out as not a boulder: %zu\n", tally.touching, tally.touchingCells, tally.atBoundary, tally.unread, tally.broken, tally.cutBodies);
    fprintf(output, "  neighbouring cells of which one is boulder and one is not, across the three node faces through each vertex: %zu; across the planes a cell to either side of them, per plane: %.1f\n", tally.acrossFaces, tally.besideFaces / 2.0);
    GrowthTally growth = tally.growth;
    fprintf(output, "  rock growth in the blocks read: %zu cells; taken by the wild life as standing on gabbro or regolith along the world's down: %zu; not taken: the cell below or above in another chunk %zu, the cell below not ground it grows on %zu, below its ground but the cell above not open %zu", growth.cells, growth.taken, growth.across, growth.offRock, growth.covered);
    foreach (id, covers; growth.coveredBy) {
        if (covers > 0) {
            const(char)[] name = materialNames.ptr[id];
            fprintf(output, " %.*s x%zu", cast(int) name.length, name.ptr, covers);
        }
    }
    fprintf(output, "\n");
    DustTally dust = tally.dust;
    fprintf(output, "  regolith: of the boulder cells whose next cell up along the world's down is not boulder %zu, regolith %zu (%.3f); of those whose next cell down is not boulder %zu, regolith %zu (%.3f); boulders with no regolith on top %zu; boulders by the regolith most of their top wears:", dust.tops, dust.dustyTops, shareOf(dust.dustyTops, dust.tops), dust.unders, dust.dustyUnders, shareOf(dust.dustyUnders, dust.unders), tally.bareBoulders);
    foreach (id, boulders; tally.dustedBoulders) {
        if (boulders > 0) {
            const(char)[] name = materialNames.ptr[id];
            fprintf(output, " %.*s x%zu (%zu top cells)", cast(int) name.length, name.ptr, boulders, dust.byDust[id]);
        }
    }
    fprintf(output, "\n");
}

double shareOf(size_t part, size_t whole) {
    return cast(double) part / higherOf(whole, cast(size_t) 1);
}

ExitStatus printBoulderCensus(FILE* output, Worldgen worldgen, Maybe!float samples) {
    ClientConfig config;
    Game game = Game.make(worldgen, config.reach);
    game.supply = ChunkSupply.onDemand;
    StructureProblem problem = game.placeStructure();
    bool done = false;
    if (problem.isPresent) {
        fprintf(stderr, "%s\n", problem.text.ptr);
    } else {
        size_t most = DEFAULT_BOULDER_SAMPLES;
        if (samples.exists && samples.value >= 1 && samples.value <= MOST_BOULDER_SAMPLES) {
            most = cast(size_t) samples.value;
        }
        Script script = Script.make(&game, stderr);
        BoulderTally tally = tallyBoulders(script, most);
        if (script.isFailed) {
            fprintf(output, "boulder-census: %s\n", script.failure.ptr);
        } else {
            printBoulderTally(output, tally);
            done = true;
        }
    }
    game.release();
    return exitStatus(done);
}
