module check.escher;

import core.stdc.math : floor;
import check.aiming : aimAt;
import check.canopy : loadAround;
import check.claims : Measure, Topic, claim;
import climb = check.climb;
import check.going : goTo;
import check.grounds : groundTagged;
import check.script : Script, StepHook, degrees;
import common.character.controller : Keeping, MovementMode;
import check.shippaths : MOST_SOWN_KEPT, MOST_SOWN_SEARCHED, SownSearch, searchSownFrom;
import check.staircases : climbedBetween;
import walk = check.walk;
import check.ways : standOn;
import check.lattice : GOAL_REACHED, OPEN_BAND, WalkProof, reachedIndex, walkAlong;
import check.cavewalks : CaveCell, HEADINGS_OF_CELL, Heading, Ledges, WalkSpread, walkFrom, caveIndexOf, cellDepth, cellFloor, downAt, isLoadedCell, isOpenCell, isStandable, standingUnder, stepped, underOf, walkedTo;
import base.array : Array;
import base.bits : Bits;
import base.maybe : Maybe;
import base.units : Length;
import base.vector3 : Vec3, dot, magnitude, minus, scaled;
import client.sights : firstCorner;
import common.graph : Graph, NodeId;
import common.material : Material;
import common.node : cellIndex;
import common.position : Position;
import common.worldgen.blueprint : Zone;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.gravity : Bearing, ensureGravityAt, gravityAt;
import common.worldgen.horospheres : Ground, HorosphereStage, ROOT, edgeOf, ensureSiteAside;
import common.worldgen.site : SitePart, Spin, Spot, Turn;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash, forwarded, moveToLevel, rootSite, turnSite;
import common.worldgen.tags : KindTag;
import geometry.honeycomb : CORNER_COUNT;
import geometry.lorentz : Point, Shift = Motion;
import plugins.backrooms.layout : PIT_ASIDE;
import plugins.chests.storage : ensureChest, stacksIn;
import plugins.controls.keys : Key;
import plugins.escher.escher : ESCHER;
import plugins.escher.plugin : escherWorld;
import plugins.grounds.tags : BACKROOMS;
import plugins.map.beacons : sightingOfPosition;
import plugins.mining.around : BlockSpot, spotAt;
import plugins.session.game : RouteWaypoint;
import stairs = plugins.staircases.staircases;
import plugins.turtle.turtle : Cell, higherOf, lowerOf;
import plugins.worlds.escherstairs : Staircase, staircaseDoor, staircaseDrop, staircaseOf;
import plugins.worlds.underground : ESCHER_DROP;

enum float ROCK_EDGES = 5;
enum float VOID_EDGES = 3;
enum float BAND = 0.5f;
enum int FLOOR_CELL = -4;
enum int CEILING_CELL = 8;

enum float ESCHER_PULL = 0.95f;

void enterEscher(ref Script world) {
    world.scene(escherWorld(&world.content.places.escher));
}

void arriveInEscher(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    goTo(world, ESCHER);
    if (!world.isFailed) {
        world.wait(walk.LANDING_SECONDS);
    }
}

Maybe!SiteFrame backroomsFootOver(ref Script world, NodeId node) {
    Maybe!SiteFrame found;
    foreach (ref risen; world.game.world.graph.horospheres.horospheres.slice()) {
        if (risen.stage != HorosphereStage.free && world.game.world.graph.horospheres.kinds.ptr[risen.kind].tag == BACKROOMS) {
            SiteFrame pit = world.game.world.graph.view.ensureSiteAside(risen.foot, risen.label, PIT_ASIDE);
            if (world.game.world.graph.idAt(pit.node) == node) {
                found = Maybe!SiteFrame.of(pit);
            }
        }
    }
    return found;
}

void inWorlds(ref Script world) {
    arriveInEscher(world);
    if (!world.isFailed) {
        Position at = world.game.characterState.position;
        Maybe!Ground ground = groundTagged(world, at, ESCHER);
        world.check(ground.exists, "the body arrived away from the Escher ground");
        if (!world.isFailed) {
            float cells = ground.value.surface.distanceTo(at.local * Point!float.origin()) / world.game.blockLength().value;
            float along = gravityAt(world.game.world.graph, at).up.dot(ground.value.surface.upAt(at.local));
            world.claim(Topic.structures, "Worlds holds the Escher world as a ground dropped a little under the backrooms: arriving there, the body stands under the Escher ground's plane, pulled along its up.", world.isOnGround() && cells < 0 && along > ESCHER_PULL, Measure.of("blocks over the Escher plane", cells), Measure.of("pull along the Escher ground's up", along));
        }
    }
}

void onlyUnderBackrooms(ref Script world) {
    arriveInEscher(world);
    if (!world.isFailed) {
        uint escherGrounds = 0;
        uint underBackrooms = 0;
        foreach (ref const node, ref dropped; world.game.world.graph.horospheres.droppedAt) {
            if (world.game.world.graph.horospheres.tagOf(dropped.horosphere) == ESCHER) {
                escherGrounds += 1;
                if (backroomsFootOver(world, node).exists) {
                    underBackrooms += 1;
                }
            }
        }
        world.claim(Topic.structures, "The Escher world lies only under the backrooms: every Escher ground there is dropped from a pit a few rooms aside of the foot of a backrooms ground, so it never lies straight below the connector.", escherGrounds > 0 && underBackrooms == escherGrounds, Measure.of("Escher grounds", escherGrounds), Measure.of("dropped from a backrooms foot", underBackrooms));
    }
}

enum float IN_HOLE = -0.5f;
enum float STAND_OVER = 1.5f;
immutable Cell PIT = Cell(-1, -1);
immutable Cell BESIDE_PIT = Cell(-6, -3);
enum double DROP_SECONDS = 6;

enum Opening : ubyte {
    open,
    filled,
}

bool isOpening(ref Script world, SiteFrame up, Cell at, int depth, Opening wanted) {
    Position cell = walk.cellPosition(world, up, at.x, at.y, depth);
    world.game.generateWithin(cell, Length(world.game.blockLength().value));
    Maybe!Material held = walk.generatedAt(world, cell);
    bool open = !held.exists || held.value == Material.none;
    final switch (wanted) {
        case Opening.open:
            return open;
        case Opening.filled:
            return !open;
    }
}

int firstAbove(ref Script world, SiteFrame up, Cell at, int from, Opening wanted) {
    int depth = from;
    while (depth < 0 && !isOpening(world, up, at, depth, wanted)) {
        depth += 1;
    }
    return depth;
}

void dropFromBackrooms(ref Script world) {
    arriveInEscher(world);
    if (!world.isFailed) {
        Maybe!Ground escherGround = groundTagged(world, world.game.characterState.position, ESCHER);
        Maybe!SiteFrame backroomsFoot;
        foreach (ref const node, ref dropped; world.game.world.graph.horospheres.droppedAt) {
            if (escherGround.exists && dropped.horosphere == escherGround.value.horosphere) {
                backroomsFoot = backroomsFootOver(world, node);
            }
        }
        world.check(backroomsFoot.exists, "found no backrooms ground over the Escher ground");
        if (!world.isFailed) {
            SiteFrame up = world.game.world.graph.view.moveToLevel(world.game.world.graph.view.turnSite(backroomsFoot.value, Turn.pitchUp), 0);
            int bottom = -cast(int)(ESCHER_DROP * edgeCells(world.game.world.graph.layout.dimension));
            int deepest = firstAbove(world, up, BESIDE_PIT, bottom + CEILING_CELL + 1, Opening.open) - 1;
            uint blocking = 0;
            foreach (z; bottom + CEILING_CELL .. deepest + 1) {
                if (isOpening(world, up, PIT, z, Opening.filled)) {
                    blocking += 1;
                }
            }
            world.game.placeAt(walk.columnPosition(world, up, IN_HOLE, IN_HOLE, deepest + STAND_OVER), Length(0));
            world.wait(DROP_SECONDS);
            Position at = world.game.characterState.position;
            Maybe!Ground under = groundTagged(world, at, ESCHER);
            Maybe!Ground over = groundTagged(world, at, BACKROOMS);
            world.check(under.exists && under.value.horosphere == escherGround.value.horosphere && over.exists, "the drop ended away from the Escher ground or the backrooms over it");
            if (!world.isFailed) {
                float cells = under.value.surface.distanceTo(at.local * Point!float.origin()) / world.game.blockLength().value;
                float backrooms = over.value.surface.distanceTo(at.local * Point!float.origin()) / world.game.blockLength().value;
                float along = gravityAt(world.game.world.graph, at).up.dot(under.value.surface.upAt(at.local));
                world.claim(Topic.structures, "The pit at the backrooms' foot opens through the floor of their deepest level and on down through the rock, and a body that steps into it there falls into the Escher world's first room, where it stands under the Escher ground's plane.", world.isOnGround() && cells < 0 && along > ESCHER_PULL && blocking == 0, Measure.of("stands on", walk.nameOf(world, walk.lookBelow(world))), Measure.of("cell of the deepest floor beside the pit", deepest), Measure.of("filled cells in the pit from there to the first room's ceiling", blocking), Measure.of("blocks over the backrooms plane", backrooms), Measure.of("blocks over the Escher plane", cells), Measure.of("pull along the Escher ground's up", along));
            }
        }
    }
}

enum int HOLE_LOW = -4;
enum int HOLE_HIGH = 3;
enum double LADDER_SECONDS = 30;
enum float STEP_OFF_BLOCKS = 0.3f;
enum float OFF_RUNGS_BLOCKS = 0.3f;
enum double HOP_SECONDS = 0.3;
immutable Cell[4] HOLE_CORNERS = [Cell(HOLE_LOW, HOLE_LOW), Cell(HOLE_HIGH, HOLE_LOW), Cell(HOLE_LOW, HOLE_HIGH), Cell(HOLE_HIGH, HOLE_HIGH)];

int inward(int cell) {
    if (cell < 0) {
        return cell + 1;
    } else {
        return cell - 1;
    }
}

int outward(int cell) {
    if (cell < 0) {
        return cell - 2;
    } else {
        return cell + 2;
    }
}

void climbToBackrooms(ref Script world) {
    arriveInEscher(world);
    if (!world.isFailed) {
        Maybe!Ground escherGround = groundTagged(world, world.game.characterState.position, ESCHER);
        Maybe!SiteFrame backroomsFoot;
        foreach (ref const node, ref dropped; world.game.world.graph.horospheres.droppedAt) {
            if (escherGround.exists && dropped.horosphere == escherGround.value.horosphere) {
                backroomsFoot = backroomsFootOver(world, node);
            }
        }
        world.check(backroomsFoot.exists, "found no backrooms ground over the Escher ground");
        if (!world.isFailed) {
            SiteFrame up = world.game.world.graph.view.moveToLevel(world.game.world.graph.view.turnSite(backroomsFoot.value, Turn.pitchUp), 0);
            int bottom = -cast(int)(ESCHER_DROP * edgeCells(world.game.world.graph.layout.dimension));
            int deepest = firstAbove(world, up, BESIDE_PIT, bottom + CEILING_CELL + 1, Opening.open) - 1;
            int floor = bottom + FLOOR_CELL + 1;
            size_t corner = 0;
            while (corner < HOLE_CORNERS.length && !walk.isOf(ladderIn(world, up, HOLE_CORNERS[corner], floor), world.content.laid.city.ladder)) {
                corner += 1;
            }
            world.check(corner < HOLE_CORNERS.length, "no ladder stands in a corner of the pit over the first room");
            if (!world.isFailed) {
                Cell ladder = HOLE_CORNERS[corner];
                float x = inward(ladder.x) + 0.5f;
                float y = ladder.y + 0.5f;
                int missing = floor;
                while (missing < deepest && walk.isOf(ladderIn(world, up, ladder, missing), world.content.laid.city.ladder)) {
                    missing += 1;
                }
                int shut = floor;
                while (shut < deepest + 1 && isOpening(world, up, Cell(inward(ladder.x), ladder.y), shut, Opening.open)) {
                    shut += 1;
                }
                world.check(shut == deepest + 1, "the space beside the ladder is filled at %d", shut);
                world.check(missing == deepest, "the ladder ends at %d, short of the deepest floor at %d: from the first room's floor at %d", missing, deepest, floor);
                Position rung = walk.columnPosition(world, up, ladder.x + 0.5f, y, deepest + 1);
                standOn(world, walk.columnPosition(world, up, x, y, floor));
                world.look(climb.waypointTo(world, walk.columnPosition(world, up, ladder.x + 0.5f, y, floor)).yaw, degrees(0));
                world.hold(Key.forward, Key.jump);
                world.wait(HOP_SECONDS);
                world.release(Key.forward);
                double left = LADDER_SECONDS;
                while (left > 0 && !world.isFailed && climb.waypointTo(world, rung).rise.value > -STEP_OFF_BLOCKS * world.game.blockLength().value) {
                    float level = deepest + 1 - climb.waypointTo(world, rung).rise.value / world.game.blockLength().value;
                    RouteWaypoint beside = climb.waypointTo(world, walk.columnPosition(world, up, ladder.x + 0.5f, y, level));
                    world.release(Key.forward);
                    if (beside.horizontal.value > OFF_RUNGS_BLOCKS * world.game.blockLength().value) {
                        world.look(beside.yaw, degrees(0));
                        world.hold(Key.forward);
                    }
                    world.step();
                    left -= world.timestep.value;
                }
                world.release(Key.forward, Key.jump);
                world.check(left > 0, "the climb stopped %.2f blocks under the deepest floor", cast(double)(climb.waypointTo(world, rung).rise.value / world.game.blockLength().value));
                world.step();
                Position[1] off = [walk.columnPosition(world, up, x, outward(ladder.y) + 0.5f, deepest + 1)];
                size_t passed = climb.followPath(world, off[]);
                world.wait(walk.SETTLE_SECONDS);
                float over = climb.waypointTo(world, rung).rise.value / world.game.blockLength().value;
                world.claim(Topic.structures, "Nothing traps a body under the backrooms: from the floor of the Escher world's first room it climbs a ladder in the corner of the pit it fell through, up through the rock and off onto the floor of the backrooms' deepest level.", passed == off.length && world.isOnGround() && over < 1, Measure.of("seconds left of the climb", left), Measure.of("stepped off", passed), Measure.of("blocks still up to the deepest floor", over));
            }
        }
    }
}

Maybe!Material ladderIn(ref Script world, SiteFrame up, Cell at, int depth) {
    Position cell = walk.cellPosition(world, up, at.x, at.y, depth);
    world.game.generateWithin(cell, Length(world.game.blockLength().value));
    return walk.generatedAt(world, cell);
}

struct Turned {
    float least = 1;
}

void turnedHook(ref Script world, void* context) {
    Turned* seen = cast(Turned*) context;
    Position at = world.game.characterState.position;
    Vec3!float ground = world.game.world.graph.stateAt(world.game.world.graph.slotOf(at.node).value).surface.upAt(at.local);
    Vec3!float floor = world.game.world.graph.ensureGravityAt(at, Bearing(Maybe!(Vec3!float).of(ground))).up;
    float along = world.game.characterState.up.dot(floor);
    seen.least = lowerOf(seen.least, along);
}

enum float STILL_UPRIGHT = 0.99f;
enum float ALOFT_CELL = 2.5f;
enum float BESIDE_WALL = -9.5f;
enum float FLIGHT_SECONDS = 3;
enum float LANE_FLOOR_X = -8.5f;
enum float LANE_FLOOR_Y = 7.5f;
enum float LANE_AWAY_X = -3.5f;

void passingBy(ref Script world) {
    enterEscher(world);
    walk.spawn(world);
    uint quarters = shaftQuarters(world);
    if (!world.isFailed) {
        int cells = edgeCells(world.game.world.graph.layout.dimension);
        int lowest = -cast(int)(ROCK_EDGES + VOID_EDGES - 1) * cells;
        Position inLowest(float x, float y, float z) {
            Across at = quartered(Across(x, y), quarters);
            return onRootLine(world, at.x, at.y, lowest + z);
        }
        Turned flown;
        world.mode(MovementMode.fly);
        world.game.placeAt(inLowest(4, LANE_Y, ALOFT_CELL), Length(0));
        world.onStep(StepHook(&turnedHook, &flown));
        flyTo(world, inLowest(BESIDE_WALL, LANE_Y, ALOFT_CELL));
        flyTo(world, inLowest(BESIDE_WALL, SHAFT_Y, ALOFT_CELL));
        flyTo(world, inLowest(4, 0, ALOFT_CELL));
        world.onStep(StepHook.init);
        world.claim(Topic.gravity, "Flying through an Escher hall turns nothing: a body that flies at its ceiling, up to the wall a staircase leads onto and along it, keeps the up it had on the floor.", flown.least > STILL_UPRIGHT, Measure.of("least of its up along the ground's up", flown.least));
        world.mode(MovementMode.walk);
        standOn(world, inLowest(LANE_AWAY_X, LANE_FLOOR_Y, FLOOR_CELL + 1));
        Turned walked;
        world.onStep(StepHook(&turnedHook, &walked));
        Position[2] past = [inLowest(LANE_FLOOR_X, LANE_FLOOR_Y, FLOOR_CELL + 1), inLowest(LANE_AWAY_X, LANE_FLOOR_Y, FLOOR_CELL + 1)];
        size_t passed = climb.followPath(world, past[0 .. 1]);
        float short_ = climb.waypointTo(world, past[0]).horizontal.value / world.game.blockLength().value;
        world.check(passed == 1, "the walk to the wall ended %.2f blocks short", cast(double) short_);
        world.press(walk.LANDING_SECONDS, Key.jump);
        passed += climb.followPath(world, past[1 .. 2]);
        world.wait(walk.SETTLE_SECONDS);
        world.onStep(StepHook.init);
        world.claim(Topic.gravity, "Walking past an Escher staircase turns nothing: a body that walks over the floor to the wall beside the corner steps, jumps there and walks away stays upright.", passed == past.length && walked.least > STILL_UPRIGHT && world.isOnGround(), Measure.of("stops passed", passed), Measure.of("blocks from the last stop", climb.waypointTo(world, past[1]).horizontal.value / world.game.blockLength().value), Measure.of("blocks up to it", climb.waypointTo(world, past[1]).rise.value / world.game.blockLength().value), Measure.of("least of its up along the ground's up", walked.least));
        fallingThrough(world, quarters);
    }
}

enum double SHAFT_FALL_SECONDS = 8;
enum float SLOWLY = 1.0f;
enum double EASING_SECONDS = 6;

void fallingThrough(ref Script world, uint quarters) {
    Across opening = quartered(Across(SHAFT_X, SHAFT_Y), quarters);
    float from = depthOf(world);
    world.game.placeAt(onRootLine(world, opening.x, opening.y, 1), Length(0));
    float over = depthOf(world);
    Turned fallen;
    world.onStep(StepHook(&turnedHook, &fallen));
    world.wait(SHAFT_FALL_SECONDS);
    world.onStep(StepHook.init);
    float under = depthOf(world);
    world.claim(Topic.gravity, "Falling through an Escher shaft turns nothing: a body dropped down it past the walls that others walk on stays upright all the way.", fallen.least > STILL_UPRIGHT && under > over + 1 && world.isOnGround(), Measure.of("edges fallen", under - over), Measure.of("least of its up along the ground's up", fallen.least), Measure.of("edges down before", from));
}

struct Easing {
    Vec3!float last;
    float fastest = 0;
}

void easingHook(ref Script world, void* context) {
    Easing* seen = cast(Easing*) context;
    Vec3!float up = world.game.characterState.up;
    seen.fastest = higherOf(seen.fastest, up.minus(seen.last).magnitude / cast(float) world.timestep.value);
    seen.last = up;
}

void easedOut(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Vec3!float ground = world.game.characterState.up;
    Vec3!float aside = world.game.camera.heading.rotate(Vec3!float(1, 0, 0));
    world.mode(MovementMode.fly);
    world.game.characterState.up = aside;
    world.game.characterState.held = Maybe!(Vec3!float).of(aside);
    world.game.characterState.keeping = Keeping.holding;
    Easing seen = Easing(aside);
    world.onStep(StepHook(&easingHook, &seen));
    world.wait(EASING_SECONDS);
    world.onStep(StepHook.init);
    float along = world.game.characterState.up.dot(ground);
    world.claim(Topic.gravity, "A body that leaves a place that kept its down is turned back to the ground's slowly.", along > STILL_UPRIGHT && seen.fastest < SLOWLY, Measure.of("up along the ground's up at the end", along), Measure.of("fastest turn, radians a second", seen.fastest));
}

enum float BESIDE_BOX = 12.5f;
enum float UNDER_BOX = 2;
enum float ON_BANDS = 7;
enum float VOID_FLOOR = -14;
enum float FALLEN_BLOCKS = 6;

struct LowestBox {
    uint quarters;
    int level;

    Position at(ref Script world, float x, float y, float z) const {
        Across turned = quartered(Across(x, y), quarters);
        return onRootLine(world, turned.x, turned.y, level + z);
    }
}

LowestBox lowestBox(ref Script world) {
    return LowestBox(shaftQuarters(world), -cast(int)(ROCK_EDGES + VOID_EDGES - 1) * edgeCells(world.game.world.graph.layout.dimension));
}

void rainbowFromBelow(ref Script world) {
    enterEscher(world);
    walk.spawn(world);
    LowestBox box = lowestBox(world);
    if (!world.isFailed) {
        float block = world.game.blockLength().value;
        float floor = FLOOR_CELL + 1;
        Position inside = box.at(world, 8.5f, 2.5f, floor);
        world.game.placeAt(box.at(world, BESIDE_BOX, ON_BANDS, floor + 1), Length(0));
        world.wait(DROP_SECONDS);
        float fell = climb.waypointTo(world, inside).rise.value / block;
        world.game.generateWithin(world.game.characterState.position, Length(VOID_LOADED));
        Maybe!CaveCell landed = world.game.world.graph.standingUnder(world.game.characterState.position);
        Maybe!CaveCell goal = world.game.world.graph.standingUnder(box.at(world, 8.5f, 2.5f, floor + 0.5f));
        world.check(landed.exists && goal.exists && world.isOnGround(), "the body fell onto no floor, or the hall has none");
        if (!world.isFailed) {
            climbFromVoid(world, box, fell, landed.value, goal.value);
        }
    }
}

void climbFromVoid(ref Script world, LowestBox box, float fell, CaveCell landed, CaveCell goal) {
    WalkSpread spread;
    walkFrom(world.game.world.graph, landed, OPEN_BAND, Ledges.taken, spread);
    size_t end = reachedIndex(world, spread, goal);
    world.check(end < spread.cells.length, "no way on foot from where the body fell to the hall: %zu places", cast(size_t) spread.cells.length);
    if (!world.isFailed) {
        WalkProof up = walkAlong(world, spread, end, OPEN_BAND);
        Position[4] down = [box.at(world, 9, ON_BANDS, FLOOR_CELL), box.at(world, 0, ON_BANDS, VOID_FLOOR + 6), box.at(world, -9, ON_BANDS, VOID_FLOOR + 1), box.at(world, -9, UNDER_BOX, VOID_FLOOR + 0.5f)];
        size_t descended = climb.followPath(world, down[]);
        world.wait(walk.SETTLE_SECONDS);
        world.claim(Topic.structures, "Nothing traps a body under the Escher world's hanging halls: one that falls beside the lowest of them lands on the floor of the void, walks up a rainbow from there through the hall's own floor, and can walk down it again.", fell > FALLEN_BLOCKS && up.left < GOAL_REACHED && descended == down.length && world.isOnGround(), Measure.of("blocks fallen under the hall's floor", fell), Measure.of("stops up", up.waypoints), Measure.of("slips", up.slips), Measure.of("ended this far from the hall's floor", up.left), Measure.of("stops down", down.length), Measure.of("reached going down", descended), Measure.of("blocks from the foot", climb.waypointTo(world, down[$ - 1]).horizontal.value / world.game.blockLength().value), Measure.of("blocks up to it", climb.waypointTo(world, down[$ - 1]).rise.value / world.game.blockLength().value));
    }
    spread.release();
}

enum float VOID_LOADED = 2.6f;
enum float VOID_ASKED = 1.5f;
enum size_t ASKED_EVERY = 41;
enum size_t LEAST_ASKED = 100;
enum uint MOST_FALL_CELLS = 96;

Maybe!CaveCell fallenTo(ref Graph graph, CaveCell from, Heading heading) {
    Maybe!CaveCell at = stepped(graph, from, heading);
    uint fell = 0;
    while (at.exists && fell < MOST_FALL_CELLS && isOpenCell(graph, at.value) && !isStandable(graph, at.value)) {
        at = underOf(graph, at.value);
        fell += 1;
    }
    if (at.exists && isStandable(graph, at.value)) {
        return at;
    } else {
        return Maybe!CaveCell.init;
    }
}

bool isWayUp(ref Script world, CaveCell at) {
    Maybe!CaveCell under = underOf(world.game.world.graph, at);
    if (!under.exists || !isLoadedCell(world.game.world.graph, under.value)) {
        return false;
    } else {
        const(Graph)* graph = &world.game.world.graph;
        Material floor = graph.chunks.at(under.value.chunk).voxels.at(cellIndex(graph.layout.dimension, under.value.cell.x, under.value.cell.y, under.value.cell.z));
        size_t band = 0;
        while (band < world.content.laid.rainbow.bands.length && world.content.laid.rainbow.bands[band] != floor) {
            band += 1;
        }
        return band < world.content.laid.rainbow.bands.length;
    }
}

enum Until : ubyte {
    wayUp,
    everywhere,
}

bool isLedOut(ref Script world, CaveCell start, Until until, ref Array!CaveCell queue) {
    Graph* graph = &world.game.world.graph;
    ubyte dimension = graph.layout.dimension;
    Bits seen;
    seen.cover(cast(size_t) graph.slotCount * CORNER_COUNT * dimension * dimension * dimension);
    queue.clear();
    queue.append(start);
    seen.set(caveIndexOf(*graph, start));
    size_t next = 0;
    while (next < queue.length && !(until == Until.wayUp && isWayUp(world, queue.ptr[next]))) {
        CaveCell at = queue.ptr[next];
        Heading down = downAt(*graph, at);
        foreach (heading; HEADINGS_OF_CELL) {
            if (heading.axis != down.axis) {
                Maybe!CaveCell to = walkedTo(*graph, at, heading);
                if (!to.exists) {
                    to = fallenTo(*graph, at, heading);
                }
                if (to.exists && !seen.has(caveIndexOf(*graph, to.value))) {
                    seen.set(caveIndexOf(*graph, to.value));
                    queue.append(to.value);
                }
            }
        }
        next += 1;
    }
    seen.release();
    return next < queue.length;
}

struct Stuck {
    Position at;
    float depth = 0;
    size_t places;
}

void wayOutOfVoid(ref Script world) {
    enterEscher(world);
    walk.spawn(world);
    LowestBox box = lowestBox(world);
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        Position middle = box.at(world, 0.5f, 0.5f, 0.5f);
        world.game.generateWithin(middle, Length(VOID_LOADED));
        float edge = graph.view.edgeOf();
        Array!CaveCell reached;
        Array!CaveCell queue;
        size_t near = 0;
        size_t asked = 0;
        size_t led = 0;
        Stuck stuck = Stuck(middle);
        foreach (level; 0 .. cast(int) VOID_EDGES) {
            Maybe!CaveCell start = (*graph).standingUnder(box.at(world, 8.5f, 2.5f, level * edgeCells(graph.layout.dimension) + FLOOR_CELL + 1.5f));
            world.check(start.exists, "no floor in the hanging hall %d over the lowest", level);
            if (start.exists) {
                isLedOut(world, start.value, Until.everywhere, reached);
                foreach (at; reached.slice()) {
                    if (cellDepth(*graph, at, at.cell) > ROCK_EDGES * edge && walk.apartOn(world, middle, cellFloor(*graph, at)) < VOID_ASKED) {
                        near += 1;
                        if (near % ASKED_EVERY == 0) {
                            asked += 1;
                            if (isLedOut(world, at, Until.wayUp, queue)) {
                                led += 1;
                            } else {
                                stuck = Stuck(cellFloor(*graph, at), cellDepth(*graph, at, at.cell) / edge, queue.length);
                            }
                        }
                    }
                }
            }
        }
        reached.release();
        queue.release();
        world.claim(Topic.structures, "Nothing traps a body in the void under the Escher world: wherever it gets to on foot from the hanging halls, falls and all, it can get from there to a rainbow up into a hall.", asked > LEAST_ASKED && led == asked, Measure.of("places it gets to near the lowest hall", near), Measure.of("asked", asked), Measure.of("led to a rainbow", led), Measure.of("the last that was not, edges down", stuck.depth), Measure.of("places it leads to", stuck.places), Measure.of("away from the lowest hall", walk.apartOn(world, middle, stuck.at)));
    }
}

void rainbowBelowView(ref Script view) {
    enterEscher(view);
    walk.spawn(view);
    LowestBox box = lowestBox(view);
    if (!view.isFailed) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(box.at(view, -13, -4, -8), Length(0));
        loadAround(view);
        aimAt(view, box.at(view, 1, ON_BANDS, -9));
        view.step();
    }
}

enum float ARRIVED_BLOCKS = 1;

void flyTo(ref Script world, Position to) {
    float left = FLIGHT_SECONDS;
    world.hold(Key.forward);
    while (left > 0 && !world.isFailed && climb.waypointTo(world, to).horizontal.value > ARRIVED_BLOCKS * world.game.blockLength().value) {
        world.look(climb.waypointTo(world, to).yaw, degrees(0));
        world.step();
        left -= world.timestep.value;
    }
    world.release(Key.forward);
    world.check(left > 0, "a flight through the hall was stopped %.2f blocks short", cast(double)(climb.waypointTo(world, to).horizontal.value / world.game.blockLength().value));
}

enum float CENSUS_EDGES = 3;

void sownStaircases(ref Script world) {
    arriveInEscher(world);
    if (!world.isFailed) {
        world.game.generateWithin(world.game.characterState.position, Length(CENSUS_EDGES * world.game.world.graph.view.edgeOf()));
        uint[64] authors;
        uint found = 0;
        uint zones = 0;
        foreach (ref const Zone zone; world.game.world.graph.structures.blueprint.zones.slice()) {
            if (zone.spin == Spin.still) {
                zones += 1;
                uint seen = 0;
                while (seen < found && authors[seen] != zone.author) {
                    seen += 1;
                }
                if (seen == found && found < authors.length) {
                    authors[found] = zone.author;
                    found += 1;
                }
            }
        }
        world.claim(Topic.structures, "Staircases are sown among the Escher world's rooms: around a place under the backrooms, some room vertices hold one, each declaring its own downs.", found > 0, Measure.of("staircases", found), Measure.of("still zones", zones), Measure.of("edges generated around", CENSUS_EDGES));
    }
}

enum uint MOST_SOWN_LOOKED = MOST_SOWN_SEARCHED;

SownSearch sownStaircasesNear(ref Script world, uint wanted) {
    arriveInEscher(world);
    SownSearch found;
    if (!world.isFailed) {
        Maybe!Ground ground = groundTagged(world, world.game.characterState.position, ESCHER);
        if (ground.exists) {
            found = searchSownFrom(world, world.game.world.graph.horospheres.horosphere(ground.value.horosphere).foot, ground.value.horosphere, MOST_SOWN_LOOKED, wanted);
        }
        world.check(found.first.exists, "no staircase is sown among %u Escher vertices around the arrival", MOST_SOWN_LOOKED);
    }
    return found;
}

Maybe!SiteFrame sownOfKind(ref Script world, ref const SownSearch sown, Staircase kind) {
    uint index = 0;
    uint kept = cast(uint) lowerOf(sown.sown, MOST_SOWN_KEPT);
    while (index < kept && staircaseOf(world.game.world.graph.view.ensureSiteHash(sown.kept[index], SitePart.vertex)) != kind) {
        index += 1;
    }
    if (index < kept) {
        return Maybe!SiteFrame.of(sown.kept[index]);
    } else {
        return Maybe!SiteFrame.init;
    }
}

enum int ENTRY_DROP = -1 - FLOOR_CELL;
enum float INSIDE_DOOR = 2;
enum float TREAD_STEPS = 2;
enum float ENTRY_CLIMB_SHARE = 1;
enum float ENTRY_CLIMB_SLACK = 0.5f;

immutable string[Staircase.max + 1] STAIRCASE_NAMES = [Staircase.alwaysUp: "an always-up loop", Staircase.mobius: "a Mobius walkway", Staircase.threeDowns: "a hall of three downs"];

void intoStaircase(ref Script world) {
    SownSearch sown = sownStaircasesNear(world, MOST_SOWN_KEPT);
    foreach (kind; [Staircase.alwaysUp, Staircase.mobius, Staircase.threeDowns]) {
        Maybe!SiteFrame site = sownOfKind(world, sown, kind);
        world.check(site.exists, "found not even %s among the %u staircases sown near the Escher arrival", STAIRCASE_NAMES[kind].ptr, cast(uint) lowerOf(sown.sown, MOST_SOWN_KEPT));
        if (!world.isFailed) {
            Entry entry = entryAt(world, site.value);
            float block = world.game.blockLength().value;
            world.game.placeAt(entry.start, Length(0));
            world.wait(walk.SETTLE_SECONDS);
            float upright = riseAlong(world, entry.up);
            float aligned = upDotWith(world, ESCHER);
            float backrooms = upDotWith(world, BACKROOMS);
            world.claim(Topic.gravity, "Gravity in the Escher world is its own ground's away from the first room too: at a sown staircase's room, where the backrooms' up has turned away from the Escher ground's, a standing body is pulled along the Escher ground's up, and the staircase stands upright in it.", world.isOnGround() && aligned > ESCHER_PULL && backrooms < ESCHER_PULL && upright > 1, Measure.of("staircase", STAIRCASE_NAMES[kind]), Measure.of("body's up along the Escher ground's up", aligned), Measure.of("along the backrooms' up", backrooms), Measure.of("blocks the Escher ground's up rises per cell of the staircase's up", upright));
            Position start = world.game.characterState.position;
            size_t passed = climb.followPath(world, entry.path[0 .. entry.stops]);
            world.wait(walk.SETTLE_SECONDS);
            float climbed = climbedBetween(world, start, world.game.characterState.position, world.game.characterState.up) / block;
            float wanted = (entry.stops - 1) * ENTRY_CLIMB_SHARE;
            world.claim(Topic.structures, "Each kind of staircase sown in the Escher world opens onto the Escher passages at its vertex: a body walks from the room's floor (up the entry steps where the staircase's floor is higher) through the door onto the staircase's own floor.", passed == entry.stops && world.isOnGround() && climbed > wanted - ENTRY_CLIMB_SLACK, Measure.of("staircase", STAIRCASE_NAMES[kind]), Measure.of("stops passed", passed), Measure.of("stops on the way", entry.stops), Measure.of("blocks climbed", climbed), Measure.of("blocks of entry steps", entry.stops - 1));
        }
    }
}

enum size_t HALL_STOPS = 2 * 3 + 1;
enum float HALL_CLOSES = 1.5f;

void threeDownsInEscher(ref Script world) {
    SownSearch sown = sownStaircasesNear(world, MOST_SOWN_KEPT);
    Maybe!SiteFrame site = sownOfKind(world, sown, Staircase.threeDowns);
    world.check(site.exists, "found no hall of three downs among the %u staircases sown near the Escher arrival", cast(uint) lowerOf(sown.sown, MOST_SOWN_KEPT));
    if (!world.isFailed) {
        Entry entry = entryAt(world, site.value);
        world.game.placeAt(entry.start, Length(0));
        world.wait(walk.SETTLE_SECONDS);
        size_t entered = climb.followPath(world, entry.path[0 .. entry.stops]);
        int floor = FLOOR_CELL + 1;
        float lane = stairs.FLIGHT_AT + stairs.FLIGHT_WIDE / 2.0f;
        Position[HALL_STOPS] stops;
        size_t count = 0;
        foreach (set; 0 .. stairs.AXES + 1) {
            stairs.Flight flight = stairs.Flight.of(set % stairs.AXES, floor);
            Spot foot = flight.spot(stairs.FLIGHT_RUN + 1.5f, 0, lane);
            stops[count] = walk.columnPosition(world, entry.up, foot.x, foot.y, foot.z);
            count += 1;
            if (set < stairs.AXES) {
                Spot head = flight.spot(0, stairs.FLIGHT_RISE + 2, lane);
                stops[count] = walk.columnPosition(world, entry.up, head.x, head.y, head.z);
                count += 1;
            }
        }
        size_t passed = climb.followPath(world, stops[0 .. count]);
        world.wait(walk.SETTLE_SECONDS);
        double gap = world.game.sightingOfPosition(stops[0]).distance.value / world.game.blockLength().value;
        world.claim(Topic.structures, "A hall of three downs sown in the Escher world can be walked there: entered from the Escher passage, a body walks from the foot to the head of each of its three stair sets in turn and the last sets it down at the foot of the first.", entered == entry.stops && passed == count && world.isOnGround() && gap < HALL_CLOSES, Measure.of("entry stops passed", entered), Measure.of("hall stops passed", passed), Measure.of("hall stops", count), Measure.of("blocks from the first foot at the end", gap));
    }
}

struct Entry {
    Position start;
    SiteFrame up;
    Position[ENTRY_DROP + 1] path;
    uint stops;
}

float upDotWith(ref Script world, KindTag tag) {
    Position at = world.game.characterState.position;
    Maybe!Ground ground = groundTagged(world, at, tag);
    if (ground.exists) {
        return world.game.characterState.up.dot(ground.value.surface.upAt(at.local));
    } else {
        return float.nan;
    }
}

float riseAlong(ref Script world, SiteFrame frame) {
    SiteFrame level = world.game.world.graph.view.moveToLevel(frame, 0);
    Position low = walk.columnPosition(world, level, 0, 0, 1);
    Position high = walk.columnPosition(world, level, 0, 0, 2);
    Maybe!Ground ground = groundTagged(world, high, ESCHER);
    if (ground.exists) {
        return climbedBetween(world, low, high, ground.value.surface.upAt(high.local)) / world.game.blockLength().value;
    } else {
        return float.nan;
    }
}

Entry entryAt(ref Script world, SiteFrame site) {
    SiteFrame up = world.game.world.graph.view.moveToLevel(world.game.world.graph.view.turnSite(world.game.world.graph.view.turnSite(site, Turn.pitchUp), Turn.rollRight), 0);
    ulong vertex = world.game.world.graph.view.ensureSiteHash(site, SitePart.vertex);
    stairs.Door door = staircaseDoor(vertex);
    int drop = staircaseDrop(vertex);
    float sill = FLOOR_CELL + 1 + drop;
    float x = (door.x.low + door.x.high + 1) / 2.0f;
    Position goal = walk.columnPosition(world, up, x, door.wall + 0.5f - door.outward * INSIDE_DOOR, sill);
    float away = higherOf(TREAD_STEPS * drop, 1.0f);
    Position start = walk.columnPosition(world, up, x, door.wall + 0.5f + door.outward * away, FLOOR_CELL + 2.5f);
    Entry entry = Entry(start, up);
    foreach (index; 0 .. drop) {
        int tread = drop - 1 - index;
        float along = door.wall + 0.5f + door.outward * higherOf(0.0f, TREAD_STEPS * tread - 0.5f);
        entry.path[index] = walk.columnPosition(world, up, x, along, sill - tread);
    }
    entry.path[drop] = goal;
    entry.stops = drop + 1;
    return entry;
}

float depthOf(ref Script world) {
    return -world.game.world.graph.view.ensurePlaneHeight(ROOT, world.game.characterState.position) / world.game.world.graph.view.edgeOf();
}

enum float BOX_STAND_X = 4.5f;
enum float BOX_STAND_OVER = 1.5f;

void standInDeepestBox(ref Script world) {
    enterEscher(world);
    walk.spawn(world);
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    float deepest = -(ROCK_EDGES + VOID_EDGES - 1) * cells + FLOOR_CELL + BOX_STAND_OVER;
    world.game.placeAt(onRootLine(world, BOX_STAND_X, 0.5f, deepest), Length(0));
    world.wait(walk.SETTLE_SECONDS);
}

void descend(ref Script world) {
    standInDeepestBox(world);
    float depth = depthOf(world);
    world.claim(Topic.structures, "In the Escher world the shaft under the room the body starts in runs through a room on every level of the rock into the void beneath it, down to a floating box a body stands in.", world.isOnGround() && depth > ROCK_EDGES - BAND && depth < ROCK_EDGES + VOID_EDGES - BAND, Measure.of("edges down", depth));
}

SiteFrame rootLine(ref Script world) {
    return world.game.world.graph.view.turnSite(walk.ensureStart(world), Turn.pitchUp);
}

Position onRootLine(ref Script world, float x, float y, float z) {
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    int edge = cast(int) floor(z / cells + 0.5f);
    SiteFrame site = world.game.world.graph.view.moveToLevel(forwarded(rootLine(world), edge), 0);
    return walk.columnPosition(world, site, x, y, z - edge * cells);
}

enum uint HALL_SITES = 600;
enum float TREAD_FROM = -9;
enum float BACK_LANE = -8;
enum float SIDE_LANE = 8;
enum int BALCONY_RISE = 4;

struct Hall {
    SiteFrame column;
    uint quarters;
}

Position inHall(ref Script world, ref const Hall hall, float x, float y, float z) {
    Across at = quartered(Across(x, y), hall.quarters);
    return walk.columnPosition(world, hall.column, at.x, at.y, z);
}

bool isInHall(ref Script world, ref const Hall hall, float x, float y, int z, Material wanted) {
    Position at = inHall(world, hall, x, y, z + 0.5f);
    world.game.generateWithin(at, Length(0));
    return walk.isOf(walk.generatedAt(world, at), wanted);
}

bool isHallFilled(ref Script world, ref const Hall hall, float x, float y, int z) {
    Maybe!Material held = walk.generatedAt(world, inHall(world, hall, x, y, z + 0.5f));
    return held.exists && held.value != Material.none;
}

bool isDecked(ref Script world, ref const Hall hall) {
    int deck = FLOOR_CELL + BALCONY_RISE;
    return isHallFilled(world, hall, 0.5f, BACK_LANE, deck) && !isHallFilled(world, hall, 0.5f, BACK_LANE, deck - 1) && !isHallFilled(world, hall, 0.5f, BACK_LANE, deck + 2) && isHallFilled(world, hall, SIDE_LANE, 0.5f, deck);
}

Maybe!Hall balconyHall(ref Script world) {
    Maybe!Hall found;
    bool isBalconied(SiteFrame site) {
        foreach (level; 0 .. cast(int) ROCK_EDGES) {
            SiteFrame up = world.game.world.graph.view.moveToLevel(forwarded(world.game.world.graph.view.turnSite(site, Turn.pitchUp), -level), 0);
            foreach (quarters; 0 .. 2 * QUARTERS) {
                Hall hall = Hall(up, quarters);
                if (!found.exists && isInHall(world, hall, TREAD_FROM, BACK_LANE, FLOOR_CELL + 1, world.content.places.escher.materials.tread) && isInHall(world, hall, SIDE_LANE, -TREAD_FROM, FLOOR_CELL + 1, world.content.places.escher.materials.tread) && isDecked(world, hall)) {
                    found = Maybe!Hall.of(hall);
                }
            }
        }
        return found.exists;
    }
    firstCorner!isBalconied(world.game.world.graph, rootSite(world.game.world.graph.anchorSlot), HALL_SITES);
    return found;
}

void overBalcony(ref Script world) {
    enterEscher(world);
    Maybe!Hall found = balconyHall(world);
    world.check(found.exists, "no Escher hall with a balcony lies near the start");
    if (found.exists) {
        Hall hall = found.value;
        float floor = FLOOR_CELL + 1;
        standOn(world, inHall(world, hall, -3, -4, floor));
        world.game.placeAt(inHall(world, hall, -9, -5, floor + 1), Length(0));
        world.wait(walk.SETTLE_SECONDS);
        Position[8] stops = [inHall(world, hall, -9, BACK_LANE, floor + 1), inHall(world, hall, -5, BACK_LANE, floor + 3), inHall(world, hall, -1, BACK_LANE, floor + BALCONY_RISE), inHall(world, hall, SIDE_LANE, BACK_LANE, floor + BALCONY_RISE), inHall(world, hall, SIDE_LANE, 0, floor + BALCONY_RISE), inHall(world, hall, SIDE_LANE, 5, floor + 3), inHall(world, hall, SIDE_LANE, 8.5f, floor + 1), inHall(world, hall, 4, 8.5f, floor)];
        size_t reached = climb.followPath(world, stops[]);
        world.wait(walk.SETTLE_SECONDS);
        world.claim(Topic.structures, "A stair in an Escher hall leads somewhere: a body walks up it onto a balcony, along two walls of the hall and over a doorway, and down the stair at its other end.", reached == stops.length && world.isOnGround(), Measure.of("stops", stops.length), Measure.of("stops reached", reached), Measure.of("blocks away from the next", climb.waypointTo(world, stops[lowerOf(reached, stops.length - 1)]).horizontal.value / world.game.blockLength().value), Measure.of("blocks up to it", climb.waypointTo(world, stops[lowerOf(reached, stops.length - 1)]).rise.value / world.game.blockLength().value));
    }
}

enum uint CHEST_RINGS = 6;
enum float LEVEL_DOWN_CELLS = 1;

void balconyChest(ref Script world) {
    enterEscher(world);
    walk.spawn(world);
    Maybe!Position chest = walk.ensureNearest(world, world.game.characterState.position, world.content.laid.escher.balconyChest, CHEST_RINGS);
    world.check(chest.exists, "no chest stands on a balcony within %u hops of the Escher world's start", CHEST_RINGS);
    if (chest.exists) {
        BlockSpot spot = spotAt(world.game, chest.value).value;
        Vec3!float up = world.game.world.graph.ensureGravityAt(chest.value).up;
        Position under = world.game.world.graph.ensureNormalized(Position(chest.value.node, (chest.value.local * Shift!float.shift(up.scaled(-LEVEL_DOWN_CELLS * world.game.blockLength().value))).orthonormalized()));
        Maybe!Material deck = walk.generatedAt(world, under);
        uint held = stacksIn(world.game.chests.ptr[ensureChest(world.game, spot, world.content.laid.escher.balconyChest)].held);
        world.claim(Topic.structures, "Escher's balconies have something to find: on the deck in the far corner of about half of them stands a chest with something in it.", held > 0 && deck.exists && deck.value != Material.none, Measure.of("stacks in the nearest one", held), Measure.of("stands on", walk.nameOf(world, deck)));
    }
}

void axisOpen(ref Script world) {
    enterEscher(world);
    walk.spawn(world);
    checkAxisOpen(world);
}

enum uint QUARTERS = 4;
enum float FACE_X = -10;
enum float IN_WALL = 0.5f;
enum float SHAFT_X = -7.5f;
enum float SHAFT_Y = 8;
enum float LANE_Y = 4;
enum float OVER_FACE = 0.1f;

struct Across {
    float x;
    float y;
}

Across quartered(Across at, uint quarters) {
    Across turned = at;
    if (quarters >= QUARTERS) {
        turned.y = -turned.y;
    }
    foreach (_; 0 .. quarters % QUARTERS) {
        turned = Across(-turned.y, turned.x);
    }
    return turned;
}

bool isHeldOnLine(ref Script world, float x, float y, int z) {
    Position at = onRootLine(world, x, y, z + 0.5f);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    Maybe!Material held = walk.generatedAt(world, at);
    return held.exists && held.value != Material.none;
}

uint shaftQuarters(ref Script world) {
    uint quarters = 0;
    while (quarters < 2 * QUARTERS && !isShaftIn(world, quarters)) {
        quarters += 1;
    }
    world.check(quarters < 2 * QUARTERS, "the first room's floor opens on no shaft beside corner steps");
    return quarters;
}

bool isShaftIn(ref Script world, uint quarters) {
    return !isHeldInQuarter(world, Across(SHAFT_X, SHAFT_Y), quarters, FLOOR_CELL) && isHeldInQuarter(world, Across(FACE_X + IN_WALL, LANE_Y), quarters, FLOOR_CELL + 1);
}

bool isHeldInQuarter(ref Script world, Across at, uint quarters, int z) {
    Across turned = quartered(at, quarters);
    return isHeldOnLine(world, turned.x, turned.y, z);
}

void checkAxisOpen(ref Script world) {
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    int lowest = -cast(int)(ROCK_EDGES + VOID_EDGES - 1) * cells + FLOOR_CELL;
    uint quarters = shaftQuarters(world);
    if (!world.isFailed) {
        uint heights = 0;
        uint walled = 0;
        uint blocked = 0;
        int first = 0;
        foreach (z; lowest + 1 .. FLOOR_CELL + 1) {
            heights += 1;
            if (isHeldInQuarter(world, Across(FACE_X - IN_WALL, SHAFT_Y), quarters, z)) {
                walled += 1;
            }
            if (isHeldInQuarter(world, Across(SHAFT_X, SHAFT_Y), quarters, z)) {
                if (blocked == 0) {
                    first = z;
                }
                blocked += 1;
            }
        }
        world.claim(Topic.structures, "The shaft under the Escher world's first room is open from the first room's floor to the floor of the deepest box, and the wall a body walks along it is unbroken all that way.", walled == heights && blocked == 0, Measure.of("cells of height", heights), Measure.of("with the wall", walled), Measure.of("blocked", blocked), Measure.of("first blocked", first));
    }
}

void ascend(ref Script world) {
    enterEscher(world);
    walk.spawn(world);
    uint quarters = shaftQuarters(world);
    if (!world.isFailed) {
        int cells = edgeCells(world.game.world.graph.layout.dimension);
        float wall = FACE_X + OVER_FACE;
        Spot[10] way = [
            Spot(-4.5, LANE_Y, -cells - 2.9),
            Spot(-6.5, LANE_Y, -cells - 1.9),
            Spot(-7.5, LANE_Y, -cells - 0.9),
            Spot(wall, LANE_Y, -cells + 2.5),
            Spot(wall, SHAFT_Y, -cells + 4.5),
            Spot(wall, SHAFT_Y, 2.5),
            Spot(wall, LANE_Y, 2.5),
            Spot(-7.5, LANE_Y, -0.9),
            Spot(-6.5, LANE_Y, -1.9),
            Spot(-4.5, LANE_Y, -2.9),
        ];
        Position[way.length] stops;
        foreach (index, spot; way) {
            Across at = quartered(Across(cast(float) spot.x, cast(float) spot.y), quarters);
            stops[index] = onRootLine(world, at.x, at.y, cast(float) spot.z);
        }
        standOn(world, stops[0]);
        size_t passed = 1 + climb.followPath(world, stops[1 .. $]);
        world.wait(walk.SETTLE_SECONDS);
        float to = depthOf(world);
        world.claim(Topic.structures, "A body walks up an Escher shaft: from the floor of the room under the first room it goes over the corner steps onto the wall, along the wall through the shaft with the wall for its floor, and over the corner steps onto the first room's floor, a whole edge higher.", passed == stops.length && world.isOnGround() && to < BAND, Measure.of("stops", stops.length), Measure.of("stops reached", passed), Measure.of("edges down at the end", to));
    }
}
