module app.trunks;

import core.stdc.math : ceil, fabs, sqrt;
import app.script : FAILURE_CAPACITY, Script, degrees, materialNamed;
import app.scripts.claims : Measure, Place, Topic, Way, claim, passage;
import climb = app.scripts.climb;
import walk = app.scripts.walk;
import app.scripts.walk : ensureVertex;
import app.voidsites : heightOf, isSeen;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.units : Length;
import client.growing : probeWorldPort;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.horospheres : ROOT, edgeOf;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash, forwarded, moveToLevel, rootSite, siteOf, turnSite;
import contract.material : Material;
import contract.site : SitePart, Turn;
import plugins.game.keys : Key;
import plugins.turtle.turtle : MOST_WELL_EDGES, PORT, TRUNK_EDGES, WELL_EDGES, WELL_HIGHEST, WELL_LOWEST;

enum int WELL = 4;
enum int CORE = 1;
enum int LEAST_STAIR_ROWS = 5;

bool isCore(int x, int y) {
    return x >= -CORE && x < CORE && y >= -CORE && y < CORE;
}

bool isWell(int x, int y) {
    return x >= -WELL && x < WELL && y >= -WELL && y < WELL;
}

bool isRing(int x, int y) {
    return isWell(x, y) && !isCore(x, y);
}

struct Row {
    uint cells;
    double degrees = 0;
    float x = 0;
    float y = 0;
}

enum Climbed : ubyte {
    untried,
    landed,
    stuck,
}

enum float TREAD_STAND = 1.1f;
enum double CLIMB_SETTLE_SECONDS = 0.5;

enum size_t MOST_TRUNK_SITES = 4096;
enum size_t CENSUS_TRUNKS = 6;
enum size_t TESTED_TRUNKS = 2;
enum double EXIT_SECONDS = 2;
enum float EXIT_REACH = 8.5f;
enum float CLEAR_OF_WELL = PORT + 1;
enum float PLANE_SLACK_CELLS = 0.5f;
enum int GENERATED_CELLS = 6;
enum uint MOST_TREAD_CELLS = 16;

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

struct ColumnRow {
    SiteFrame up;
    int z;

    bool isSolid(ref Script world, int x, int y) const {
        Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, up, x, y, z));
        return held.exists && held.value != Material.none;
    }

    ColumnRow over(ref Graph graph) const {
        if (z + 1 < edgeCells(graph.layout.dimension)) {
            return ColumnRow(up, z + 1);
        } else {
            return ColumnRow(graph.view.moveToLevel(forwarded(up, 1), 0), 0);
        }
    }
}

Row ringRow(ref Script world, SiteFrame up, int z) {
    world.game.generateWithin(walk.cellPosition(world, up, 0, 0, z), Length(GENERATED_CELLS * cellOf(world.game.world.graph)));
    ColumnRow here = ColumnRow(up, z);
    ColumnRow over = here.over(world.game.world.graph);
    double sumX = 0;
    double sumY = 0;
    Row row;
    foreach (y; -WELL .. WELL) {
        foreach (x; -WELL .. WELL) {
            if (isRing(x, y) && here.isSolid(world, x, y) && !over.isSolid(world, x, y)) {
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
    Material lamp = world.game.materialNamed(MOUTH_LAMP);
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
