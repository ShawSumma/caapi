module app.scripts.structure_lattice;

import app.caves : CaveBand, CaveCell, Ledges, VertexCount, WalkSpread, caveIndexOf, cellFloor, countVertices, standingUnder, walkFrom;
import app.script : Script, StepHook, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.structure_caves : LEAST_TREAD_TURN, MOST_TREAD_TURN, turnBetween;
import app.scripts.structure_subway : Stops, standAt;
import app.scripts.tests : apartOn;
import base.array : Array;
import base.maybe : Maybe;
import base.units : Length;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.horospheres : HorosphereId, edgeOf;
import common.worldgen.structure : ColumnSpot, SiteFrame, edgeCells, ensureSiteHash, forwarded, moveToLevel, rootSite, turnSite;
import app.voidsites : isSeen;
import core.stdc.math : ceil, fabs;
import contract.material : Material;
import contract.site : SitePart, Turn;
import plugins.game.keys : Key;
import plugins.turtle.turtle : WELL_TREADS;
import walk = app.scripts.walk : Motion;
import climb = app.scripts.climb;

enum uint MOST_SLIPS = 12;
enum float GOAL_REACHED = 0.12f;
enum CaveBand OPEN_BAND = CaveBand(-1000, 1000);

struct WalkProof {
    size_t waypoints;
    uint slips;
    float short_ = float.infinity;
}

size_t reachedIndex(ref Script world, ref const WalkSpread spread, CaveCell goal) {
    Graph* graph = &world.game.world.graph;
    size_t wanted = caveIndexOf(*graph, goal);
    size_t index = 0;
    while (index < spread.cells.length && caveIndexOf(*graph, spread.cells.ptr[index].cell) != wanted) {
        index += 1;
    }
    return index;
}

void gatherPath(ref Script world, ref const WalkSpread spread, size_t end, ref Array!Position path) {
    Graph* graph = &world.game.world.graph;
    Array!Position backward;
    size_t at = end;
    while (at != 0) {
        backward.append((*graph).cellFloor(spread.cells.ptr[at].cell));
        at = spread.cells.ptr[at].from;
    }
    path.clear();
    foreach_reverse (stop; backward.slice()) {
        path.append(stop);
    }
    backward.release();
}

WalkProof walkAlong(ref Script world, ref WalkSpread spread, size_t end, CaveBand band) {
    Graph* graph = &world.game.world.graph;
    CaveCell goal = spread.cells.ptr[end].cell;
    Array!Position path;
    gatherPath(world, spread, end, path);
    standAt(world, (*graph).cellFloor(spread.cells.ptr[0].cell));
    WalkProof proof = WalkProof(path.length);
    size_t passed = climb.followPath(world, path.slice());
    while (!world.isFailed && passed < path.length && proof.slips < MOST_SLIPS) {
        proof.slips += 1;
        world.wait(walk.SETTLE_SECONDS);
        Maybe!CaveCell here = (*graph).standingUnder(world.game.characterState.position);
        world.check(here.exists, "after slip %u the body stands on no floor", proof.slips);
        if (here.exists) {
            walkFrom(*graph, here.value, band, Ledges.taken, spread);
            size_t again = reachedIndex(world, spread, goal);
            world.check(again < spread.cells.length, "after slip %u no way leads on to the goal", proof.slips);
            if (!world.isFailed) {
                gatherPath(world, spread, again, path);
                passed = climb.followPath(world, path.slice());
            }
        }
    }
    float away = apartOn(world, world.game.characterState.position, (*graph).cellFloor(goal));
    proof.short_ = away;
    path.release();
    return proof;
}

size_t firstBeyond(ref Script world, ref const WalkSpread spread, Position start, float away) {
    Graph* graph = &world.game.world.graph;
    size_t index = 0;
    while (index < spread.cells.length && !(apartOn(world, start, (*graph).cellFloor(spread.cells.ptr[index].cell)) > away)) {
        index += 1;
    }
    return index;
}

enum size_t LEAST_PATH_WAYPOINTS = 20;

enum float LATTICE_WALK_RADIUS = 2.5f;
enum float LEAST_LATTICE_AWAY = 2;
enum double LEAST_JOINED_LEVEL = 0.9;
enum double LEAST_JOINED_BESIDE = 0.25;

void structureLatticeConnected(ref Script world) {
    world.structure("lattice");
    walk.spawn(world);
    Graph* graph = &world.game.world.graph;
    Position spawned = world.game.characterState.position;
    world.game.generateWithin(spawned, Length(LATTICE_WALK_RADIUS));
    Maybe!CaveCell start = (*graph).standingUnder(spawned);
    world.check(start.exists, "no floor under the lattice's spawn");
    if (!world.isFailed) {
        WalkSpread spread;
        walkFrom(*graph, start.value, OPEN_BAND, Ledges.taken, spread);
        size_t goal = firstBeyond(world, spread, spawned, LEAST_LATTICE_AWAY * graph.view.edgeOf());
        VertexCount vertices = countVertices(*graph, spread);
        world.claim(Topic.structures, "The lattice is connected where it starts: on foot from spawn a body gets to nearly every vertex near spawn on the level it starts on, goes by the pole stairs to more than a quarter of those a level above or below, and walks on to more than two edges away.", vertices.levelShare() > LEAST_JOINED_LEVEL && vertices.besideShare() > LEAST_JOINED_BESIDE && goal < spread.cells.length, Measure.of("vertices with footing on the starting level within 1.6 units", vertices.levelFooted), Measure.of("reached on foot", vertices.levelReached), Measure.of("a level away", vertices.besideFooted), Measure.of("of those reached", vertices.besideReached), Measure.of("vertices reached at any level", vertices.reached), Measure.of("vertices with footing at any level", vertices.footed));
        if (!world.isFailed) {
            WalkProof proof = walkAlong(world, spread, goal, OPEN_BAND);
            world.claim(Topic.structures, "A body really walks it: the character gets from spawn to a floor two edges away along the girders and decks, without noclip or flight.", proof.waypoints >= LEAST_PATH_WAYPOINTS && proof.short_ < GOAL_REACHED, Measure.of("waypoints on the first path", proof.waypoints), Measure.of("slips", proof.slips), Measure.of("ended this far from the goal", proof.short_));
        }
        spread.release();
    }
}

immutable string[3] PLATFORMS = ["base:wood-planks", "base:marble", "base:grey-brick"];

void structureLattice(ref Script world) {
    world.structure("lattice");
    walk.spawn(world);
    float standing = world.altitude().value;
    world.check(standing > 0, "standing at altitude %.4f, not below the plane gravity points away from", standing);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] name = walk.nameOf(world,world.targetMaterial());
    world.check(walk.isOneOf(world,world.targetMaterial(), PLATFORMS[]), "standing on %.*s instead of the root platform", cast(int) name.length, name.ptr);
    world.press(world.timestep.value, Key.up);
    world.step();
    world.check(!world.isOnGround(), "jumped off the platform");
    world.check(world.altitude().value > standing, "jumped to %.4f from %.4f, not away from the platform", world.altitude().value, standing);
    world.wait(walk.LANDING_SECONDS);
    world.check(world.isOnGround(), "landed back on the platform");
    world.check(fabs(world.altitude().value - standing) < walk.ALTITUDE_TOLERANCE, "landed at %.4f instead of %.4f", world.altitude().value, standing);
    world.claim(Topic.structures, "The lattice world starts the body on its root platform over the plane, and a jump from it lands back on it.", !world.isFailed, Measure.of("standing this far over the plane", standing), Measure.of("standing on", name));
}

enum uint POLE_FLIGHTS = 3;
enum size_t MOST_POLE_VERTICES = 512;
enum int POLE_JOINT_ROWS = 3;

struct PoleRead {
    uint rows;
    uint broken;
    int firstBroken;
}

bool isNearJoint(int z, int cells) {
    int along = (z % cells + cells) % cells;
    return along <= POLE_JOINT_ROWS || along >= cells - 1 - POLE_JOINT_ROWS;
}

PoleRead readPole(ref Script world, SiteFrame up, Material step, int from, int to, int cells) {
    PoleRead read;
    double[WELL_TREADS] turned = 0;
    foreach (z; from .. to + 1) {
        if (!isNearJoint(z, cells)) {
            walk.TreadSeen here = walk.treadIn(world, up, step, z);
            if (read.rows < WELL_TREADS) {
                turned[z % WELL_TREADS] = here.degrees;
            }
            if (here.cells == 0 || fabs(turnBetween(turned[z % WELL_TREADS], here.degrees)) > LEAST_TREAD_TURN) {
                if (read.broken == 0) {
                    read.firstBroken = z;
                }
                read.broken += 1;
            }
            read.rows += 1;
        }
    }
    foreach (index; 0 .. WELL_TREADS) {
        if (!isStepOn(turned[index], turned[(index + 1) % WELL_TREADS], turned[0], turned[1])) {
            read.broken += 1;
        }
    }
    return read;
}

bool isStepOn(double from, double to, double first, double second) {
    double turn = turnBetween(from, to);
    return turn * turnBetween(first, second) > 0 && fabs(turn) >= LEAST_TREAD_TURN && fabs(turn) <= MOST_TREAD_TURN;
}

bool isNearAny(ref Script world, Position at, const(Position)[] seen) {
    float edge = world.game.world.graph.view.edgeOf();
    size_t index = 0;
    while (index < seen.length && !(apartOn(world, seen[index], at) < edge / 2)) {
        index += 1;
    }
    return index < seen.length;
}

void checkPoleFlights(ref Script world, Turn along, int first, int last, uint wanted) {
    Graph* graph = &world.game.world.graph;
    Material step = world.game.materialNamed(walk.POLE_STEP);
    int cells = edgeCells(graph.layout.dimension);
    SiteFrame[MOST_POLE_VERTICES] sites;
    Position[POLE_FLIGHTS] lines;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    size_t next = 0;
    uint flights = 0;
    Array!ulong seen;
    while (flights < wanted && next < count && !world.isFailed) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        Position vertex = walk.ensureVertex(*graph, site);
        ulong hash = graph.view.ensureSiteHash(site, SitePart.vertex);
        bool fresh = !isSeen(seen.slice(), hash);
        if (fresh) {
            seen.append(hash);
        }
        if (fresh && !isNearAny(world, vertex, lines[0 .. flights])) {
            SiteFrame line = graph.view.turnSite(site, along);
            Maybe!int pair = walk.stairPairOn(world, line, step, cells, first, last);
            if (pair.exists) {
                SiteFrame foot = graph.view.moveToLevel(forwarded(line, pair.value), 0);
                PoleRead read = readPole(world, foot, step, 1, 2 * cells - 2, cells);
                world.claim(Topic.structures, "A pole stair in the lattice is one flight over the joint between two edges: read a cell at a time along the pole on both sides of the landing at the joint, the treads go round the pole's wall one step a cell, always the same way round, and each lies over the one a whole turn under it.", read.broken == 0, Measure.of("ground vertex searched", next), Measure.of("first edge of the stair, counted along the line from the ground", pair.value), Measure.of("cells read", read.rows), Measure.of("cells off the flight", read.broken), Measure.of("first off this many cells from the stair's foot", read.firstBroken), Measure.of("joint this many cells from the stair's foot", cells));
                lines[flights] = vertex;
                flights += 1;
            }
        }
        if (fresh && count + 3 <= MOST_POLE_VERTICES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    world.check(flights == wanted, "found %u pole stairs of two edges along the lines through %zu of the ground's vertices, not %u", flights, seen.length, wanted);
    seen.release();
}

void structureLatticeFlight(ref Script world) {
    world.structure("lattice");
    checkPoleFlights(world, Turn.pitchUp, 0, walk.POLE_LINE_EDGES - 1, POLE_FLIGHTS);
}

enum int VOID_FLIGHT_SPAN = 6;
enum uint VOID_FLIGHTS = 1;

void structureVoidFlight(ref Script world) {
    import app.voidsites : brokenTop;
    world.defaultWorld();
    int highest = -1 - cast(int) ceil(brokenTop(world.game.world.graph));
    checkPoleFlights(world, Turn.pitchUp, highest - VOID_FLIGHT_SPAN, highest, VOID_FLIGHTS);
}

enum float DECK_ASIDE = 1.5f;
enum float OFF_DECK_ASIDE = 6;
immutable int[6] DECK_PROBES = [6, 12, 18, 30, 36, 42];
enum int MAZE_WALK_CELLS = 47;
enum float MAZE_STOP_EVERY = 6;
enum float MAZE_STANDING = 0.12f;
enum float MAZE_FELL = 0.1f;
enum double OFF_DECK_SECONDS = 1;

bool isDeckAt(ref Script world, SiteFrame way, int z) {
    Material deck = world.game.materialNamed(walk.MAZE_DECK);
    world.game.generateWithin(walk.columnPosition(world, way, DECK_ASIDE, 0, z + 0.5f), world.game.blockLength());
    Maybe!Material over = walk.generatedAt(world, walk.columnPosition(world, way, DECK_ASIDE, 0.5f, z + 0.5f));
    Maybe!Material under = walk.generatedAt(world, walk.columnPosition(world, way, DECK_ASIDE, -0.5f, z + 0.5f));
    return (over.exists && over.value == deck) || (under.exists && under.value == deck);
}

Maybe!SiteFrame ensureMazeWalk(ref Script world, HorosphereId maze) {
    Graph* graph = &world.game.world.graph;
    SiteFrame foot = graph.horospheres.horosphere(maze).foot;
    SiteFrame[4] ways = walk.waysAt(*graph, foot);
    Maybe!SiteFrame found;
    foreach (way; ways) {
        uint decked = 0;
        foreach (z; DECK_PROBES) {
            if (isDeckAt(world, way, z)) {
                decked += 1;
            }
        }
        if (!found.exists && decked == DECK_PROBES.length) {
            found = Maybe!SiteFrame.of(way);
        }
    }
    return found;
}

float heightOver(ref Script world, HorosphereId maze) {
    return world.game.world.graph.view.ensurePlaneHeight(maze, world.game.characterState.position);
}

void structureMaze(ref Script world) {
    world.defaultWorld();
    Maybe!HorosphereId maze = walk.ensureMaze(world);
    if (!world.isFailed) {
        Maybe!SiteFrame way = ensureMazeWalk(world, maze.value);
        world.check(way.exists, "no walkway of the maze runs two edges on from its foot");
        if (!world.isFailed) {
            Graph* graph = &world.game.world.graph;
            standAt(world, walk.ensureOnMaze(*graph, way.value, ColumnSpot(DECK_ASIDE, 0, 0.5f)));
            float stood = heightOver(world, maze.value);
            bool standing = world.isOnGround() && stood > 0 && stood < MAZE_STANDING;
            world.claim(Topic.structures, "The hanging maze holds a body up: set down on a walkway, it stands on the deck just over the maze's plane.", standing, Measure.of("standing this far over the plane", stood));
            Stops stops;
            float z = MAZE_STOP_EVERY;
            while (z < MAZE_WALK_CELLS) {
                stops.add(walk.ensureOnMaze(*graph, way.value, ColumnSpot(DECK_ASIDE, 0, z + 0.5f)));
                z += MAZE_STOP_EVERY;
            }
            stops.add(walk.ensureOnMaze(*graph, way.value, ColumnSpot(DECK_ASIDE, 0, MAZE_WALK_CELLS + 0.5f)));
            Motion motion;
            walk.trackMotion(world, &motion);
            float start = world.traveled().value;
            size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
            world.wait(walk.SETTLE_SECONDS);
            world.onStep(StepHook.init);
            float walked = world.traveled().value - start;
            float edges = walked / graph.view.edgeOf();
            float after = heightOver(world, maze.value);
            Maybe!Material below = walk.lookBelow(world);
            world.claim(Topic.structures, "The hanging maze's walkways run on along the honeycomb's lines: a body walks along one from beside a vertex to beside the vertex two edges on and never leaves the deck.", reached == stops.count && motion.offGround == 0 && world.isOnGround() && walk.isMaterial(world,below, walk.MAZE_DECK) && after > 0 && after < MAZE_STANDING, Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("edges walked", edges), Measure.of("steps off the ground", motion.offGround), Measure.of("over the plane at the end", after));
            world.look(climb.waypointTo(world, walk.ensureOnMaze(*graph, way.value, ColumnSpot(OFF_DECK_ASIDE, 0, MAZE_WALK_CELLS - MAZE_STOP_EVERY))).yaw, degrees(0));
            world.press(OFF_DECK_SECONDS, Key.forward);
            world.wait(OFF_DECK_SECONDS);
            float off = heightOver(world, maze.value);
            world.claim(Topic.structures, "The hanging maze has no walls or rails: a body that walks off the side of a walkway falls below the maze's plane.", !world.isOnGround() && off < -MAZE_FELL, Measure.of("over the plane a second after stepping off", off));
        }
    }
}
