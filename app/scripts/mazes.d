module app.scripts.mazes;

import app.caves : CaveCell, Ledges, WalkSpread, cellFloor, isBroad, isStandable, overOf, standingUnder, walkFrom;
import app.script : Script, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import climb = app.scripts.climb;
import app.scripts.grounds : MAZE_DECK, ensureMaze, ensureMazeSite, liftedAlong;
import app.scripts.structure_lattice : GOAL_REACHED, OPEN_BAND, WalkProof, walkAlong;
import app.scripts.structure_subway : standAt;
import app.scripts.tests : apartOn;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import base.numbers : PI, higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, dot;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.node : ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : HorosphereId, ensurePlaneIn;
import common.worldgen.structure : SiteFrame, edgeCells, forwarded, moveToLevel, turnSite;
import contract.material : Material;
import contract.site : Turn;
import geometry.honeycomb : CORNER_COUNT;
import plugins.game.keys : Key;

enum string LADDER = "blocks:ladder";
enum string CHEST = "game:chest";
enum float WHOLE_MAZE = 3.3f;
enum float HUB_ASIDE = 2.5f;
enum float LEAST_FAR = 2.0f;
enum float HEAD = 0.09f;
enum float LEAST_AGREEING = 0.99f;
enum double LEAST_REACHED = 0.995;
enum size_t LEAST_PATH_CELLS = 2000;
enum size_t LEAST_CHESTS = 3;
enum double CLIMB_SECONDS = 4;
enum float LEAST_CLIMBED = 0.3f;
enum int LADDER_FROM = 2;

struct PathCount {
    size_t paths;
    size_t chests;
}

PathCount countPaths(ref Script world, Position middle) {
    Graph* graph = &world.game.world.graph;
    Material path = world.game.materialNamed(MAZE_DECK);
    Material chest = world.game.materialNamed(CHEST);
    ubyte dimension = graph.layout.dimension;
    PathCount count;
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        ChunkSlot slot = ChunkSlot.fromIndex(index);
        if (graph.chunks.at(slot).state == ChunkState.populated && !graph.chunks.at(slot).voxels.isUniform()) {
            foreach (x; 0 .. dimension) {
                foreach (y; 0 .. dimension) {
                    foreach (z; 0 .. dimension) {
                        Material held = graph.chunks.at(slot).voxels.at(cellIndex(dimension, x, y, z));
                        if (held == path || held == chest) {
                            CaveCell at = CaveCell(slot, Vec3!int(x, y, z));
                            if (apartOn(world, middle, (*graph).cellFloor(at)) < WHOLE_MAZE) {
                                if (held == chest) {
                                    count.chests += 1;
                                } else if (isPathUnder(*graph, at)) {
                                    count.paths += 1;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return count;
}

bool isPathUnder(ref Graph graph, CaveCell at) {
    Maybe!CaveCell over = overOf(graph, at);
    return over.exists && isStandable(graph, over.value);
}

Position lowestRung(ref Script world, SiteFrame foot) {
    Material ladder = world.game.materialNamed(LADDER);
    Position found = walk.columnPosition(world, foot, 0, LADDER_FROM + 0.5f, 0);
    world.game.generateWithin(found, Length(3 * world.game.blockLength().value));
    foreach (x; -1 .. 1) {
        foreach (z; -1 .. 1) {
            Position at = walk.cellPosition(world, foot, x, LADDER_FROM, z);
            Maybe!Material held = walk.generatedAt(world, at);
            if (held.exists && held.value == ladder) {
                found = at;
            }
        }
    }
    return found;
}

size_t rungsBelow(ref Script world, SiteFrame site) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(site, Turn.pitchUp);
    Material ladder = world.game.materialNamed(LADDER);
    int cells = edgeCells(graph.layout.dimension);
    size_t rungs = 0;
    int down = 1;
    bool going = true;
    while (going) {
        SiteFrame level = graph.view.moveToLevel(forwarded(up, -((down + cells - 1) / cells)), 0);
        int z = (cells - down % cells) % cells;
        world.game.generateWithin(walk.columnPosition(world, level, 0, 0, z + 0.5f), Length(3 * world.game.blockLength().value));
        going = false;
        foreach (x; -1 .. 1) {
            foreach (y; -1 .. 1) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, level, x, y, z));
                going = going || (held.exists && held.value == ladder);
            }
        }
        if (going) {
            rungs += 1;
            down += 1;
        }
    }
    return rungs;
}

float leastAgreeing(ref Script world, HorosphereId maze, ref const WalkSpread spread) {
    Graph* graph = &world.game.world.graph;
    float least = 1;
    foreach (ref walked; spread.cells.slice()) {
        Position floor = (*graph).cellFloor(walked.cell);
        Vec3!float up = graph.view.ensurePlaneIn(maze, graph.slotOf(floor.node).value).upAt(floor.local);
        least = lowerOf(least, (*graph).ensureGravityAt(floor).up.dot(up));
        Position head = liftedAlong(world, floor, up, 2 * HEAD);
        Vec3!float over = graph.view.ensurePlaneIn(maze, graph.slotOf(head.node).value).upAt(head.local);
        least = lowerOf(least, (*graph).ensureGravityAt(head).up.dot(over));
    }
    return least;
}

void walkMaze(ref Script world) {
    world.defaultWorld();
    Maybe!HorosphereId maze = ensureMaze(world);
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        SiteFrame foot = graph.horospheres.horosphere(maze.value).foot;
        Position middle = walk.ensureVertex(*graph, foot);
        Position stand = walk.columnPosition(world, foot, HUB_ASIDE, 0.5f, HUB_ASIDE);
        world.game.generateWithin(middle, Length(WHOLE_MAZE));
        standAt(world, stand);
        Maybe!CaveCell start = (*graph).standingUnder(world.game.characterState.position);
        world.check(start.exists && world.isOnGround(), "no path at the foot of the maze's ladder");
        if (!world.isFailed) {
            WalkSpread spread;
            walkFrom(*graph, start.value, OPEN_BAND, Ledges.taken, spread);
            PathCount count = countPaths(world, middle);
            size_t farthest = 0;
            float far = 0;
            foreach (index, ref walked; spread.cells.slice()) {
                float away = apartOn(world, middle, (*graph).cellFloor(walked.cell));
                if (away > far && isBroad(*graph, walked.cell)) {
                    far = away;
                    farthest = index;
                }
            }
            double share = cast(double) spread.cells.length / higherOf(count.paths, cast(size_t) 1);
            world.claim(Topic.structures, "Every path of the hanging maze leads on from its middle: a body can walk to all of them on foot, out to its rim, and chests stand in its dead ends.", count.paths > LEAST_PATH_CELLS && share > LEAST_REACHED && far > LEAST_FAR && count.chests >= LEAST_CHESTS, Measure.of("path cells", count.paths), Measure.of("cells reached on foot", spread.cells.length), Measure.of("the farthest this far from the middle", far), Measure.of("chests", count.chests));
            float least = leastAgreeing(world, maze.value, spread);
            world.claim(Topic.gravity, "The pull in the hanging maze is straight down onto its paths everywhere, at the feet and over the head.", least > LEAST_AGREEING, Measure.of("least cosine of the pull with straight down", least));
            WalkProof proof = walkAlong(world, spread, farthest, OPEN_BAND);
            world.wait(walk.SETTLE_SECONDS);
            world.claim(Topic.structures, "A body walks from the middle of the hanging maze to the end of its farthest path.", !world.isFailed && world.isOnGround() && proof.left < GOAL_REACHED, Measure.of("waypoints", proof.waypoints), Measure.of("slips", proof.slips), Measure.of("ended this far from the end", proof.left), Measure.of("standing there", world.isOnGround()), Measure.of("on", walk.nameOf(world, walk.lookBelow(world))));
            spread.release();
        }
    }
}

void climbMazeLadder(ref Script world) {
    world.defaultWorld();
    Maybe!HorosphereId maze = ensureMaze(world);
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        int edges = graph.horospheres.horosphere(maze.value).edges;
        size_t rungs = rungsBelow(world, ensureMazeSite(world).value);
        SiteFrame foot = graph.horospheres.horosphere(maze.value).foot;
        Position bottom = lowestRung(world, foot);
        world.mode(MovementMode.noclip);
        world.game.placeAt(bottom, Length(0));
        world.mode(MovementMode.walk);
        world.hold(Key.jump);
        world.wait(CLIMB_SECONDS);
        world.releaseAll();
        float climbed = apartOn(world, bottom, world.game.characterState.position);
        world.claim(Topic.structures, "A ladder runs unbroken from the ground of the wilds down to the middle of the hanging maze, and a body climbs it.", rungs >= edges * edgeCells(graph.layout.dimension) - 1 && climbed > LEAST_CLIMBED, Measure.of("rungs", rungs), Measure.of("edges down", edges), Measure.of("climbed in four seconds", climbed));
    }
}

void outside(float away, float rise, double pitch)(ref Script view) {
    view.defaultWorld();
    Maybe!HorosphereId maze = ensureMaze(view);
    if (maze.exists) {
        Graph* graph = &view.game.world.graph;
        Position middle = walk.ensureVertex(*graph, graph.horospheres.horosphere(maze.value).foot);
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.hopped(view, middle, PI / 4, away), Length(rise));
        view.look(climb.waypointTo(view, middle).yaw, degrees(pitch));
    }
    view.step();
}
