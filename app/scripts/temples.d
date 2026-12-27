module app.scripts.temples;

import core.stdc.math : acos, atan2f, sqrt;
import app.script : Script, StepHook, degrees, materialNamed, named, recipeNamed;
import app.scripts.caves : faceToward;
import app.scripts.claims : Measure, Topic, Trip, claim, link, passage;
import claims = app.scripts.claims;
import climb = app.scripts.climb;
import app.scripts.mapkeys : clickAt, keysTo, pressKey, spotActing;
import app.scripts.savecopies : loadsBack;
import app.scripts.staircases : Climbing, bodyHook;
import app.scripts.tests : MENU_HEIGHT, MENU_WIDTH, largestDifference;
import walk = app.scripts.walk;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, dot, magnitude;
import client.growing : worldHost;
import client.sights : Corners, probeRule, sightNamed;
import client.structures : KeptSight, StructureHost;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.horospheres : ROOT, edgeOf;
import common.worldgen.structure : ColumnSpot, SiteFrame, columnPoint, edgeCells, edgeLength, forwarded, frameOf, moveToLevel, nodeToNode, rootSite, sitePlacement, turnSite;
import contract.material : Material;
import contract.sights : Sighting;
import contract.site : Turn;
import geometry.cube : Cell;
import geometry.lorentz : Motion, Point;
import plugins.crafting.crafting : Product;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, Stack;
import plugins.game.altars : NO_VOTIVE, goToMark, travelToMark;
import plugins.game.areas : MapPlace = Place, PlaceKind, Travel;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.game.bindings : Rules;
import plugins.game.crafts : craft;
import plugins.game.game : Game, RouteWaypoint;
import plugins.game.hud : Box, Hud;
import plugins.game.input : Controls, ENTER_KEY, ESCAPE_KEY;
import plugins.game.keys : Key;
import plugins.game.mapgraph : ChoiceStep, stepChoice;
import plugins.game.marks : START_MARK, toggleMark;
import plugins.game.mining : requiredTierOf, tierOf;
import plugins.game.save : Writer, writeGame;
import plugins.game.storage : chestAt, openChest, openedChest;
import plugins.game.ui : Click, Screen, UiAction, UiKind;
import plugins.turtle.vectors : Vec;
import plugins.worlds.templedesign : Layout, MOST_APPROACH, PITCH, SHAFT, STEPS, TREAD, altarSpotOf, columnX, columnY, layoutOf, offeringSpotOf, standOf;

enum string IRON_PICKAXE = "game:iron-pickaxe";
enum string TEMPLE_SIGHT = "Temple";
enum uint MOST_TEMPLE_CORNERS = 6561;

struct Seen {
    SiteFrame anchor;
    int front = 1;
    Layout layout;
    uint corners;
}

int cellsOf(ref const Graph graph) {
    return cast(int) edgeCells(graph.layout.dimension);
}

double cellLengthOf(ref const Graph graph) {
    return edgeLength(graph.layout).value / cellsOf(graph);
}

Seen seenOf(ref Graph graph, ref const Sighting sighting, uint corners) {
    Seen seen;
    seen.corners = corners;
    seen.anchor = graph.view.moveToLevel(frameOf(sighting.site), 0);
    seen.layout = layoutOf(cellsOf(graph));
    if (sighting.stand.y < sighting.toward.y) {
        seen.front = -1;
    }
    return seen;
}

void templesNear(ref Script world, size_t most, ref Array!Seen found) {
    Graph* graph = &world.game.world.graph;
    MaybeIndex!uint index = sightNamed(*graph, TEMPLE_SIGHT);
    world.check(index.exists, "no plugin declares %s", TEMPLE_SIGHT.ptr);
    if (index.exists) {
        StructureHost* host = worldHost(*graph);
        host.builder.graph = graph;
        KeptSight* kept = &host.sights.ptr[index.value];
        Corners corners = Corners.from(graph.view, rootSite(graph.anchorSlot));
        uint looked = 0;
        while (found.length < most && looked < MOST_TEMPLE_CORNERS && corners.hasNext()) {
            SiteFrame corner = corners.ensureNext(graph.view);
            looked += 1;
            Sighting seen;
            if (probeRule(host, *kept, corner, seen)) {
                found.append(seenOf(*graph, seen, looked));
            }
        }
        corners.release();
    }
}

SiteFrame besideOf(ref Graph graph, SiteFrame site, Turn toward, Turn back) {
    return graph.view.moveToLevel(graph.view.turnSite(forwarded(graph.view.turnSite(site, toward), 1), back), 0);
}

Position positionOf(ref Graph graph, ref const Seen seen, Vec at) {
    int cells = cellsOf(graph);
    double half = cells / 2.0;
    double x = at.x;
    double y = seen.front * at.y;
    SiteFrame site = seen.anchor;
    while (x >= half) {
        site = besideOf(graph, site, Turn.right, Turn.left);
        x -= cells;
    }
    while (x < -half) {
        site = besideOf(graph, site, Turn.left, Turn.right);
        x += cells;
    }
    while (y >= half) {
        site = besideOf(graph, site, Turn.pitchUp, Turn.pitchDown);
        y -= cells;
    }
    while (y < -half) {
        site = besideOf(graph, site, Turn.pitchDown, Turn.pitchUp);
        y += cells;
    }
    Point!float inSite = columnPoint(graph.layout, ColumnSpot(cast(float) x, cast(float) y, cast(float) at.z));
    Point!float inNode = sitePlacement(site, graph.layout) * inSite;
    return graph.ensureNormalized(Position(graph.idAt(site.node), Motion!float.shiftTo(inNode)));
}

Vec cellSpot(int x, int y, int z) {
    return Vec(x + 0.5, y + 0.5, z + 0.5);
}

Maybe!Seen nearestTemple(ref Script world) {
    Array!Seen found;
    templesNear(world, 1, found);
    Maybe!Seen nearest;
    if (found.length > 0) {
        nearest = Maybe!Seen.of(found.ptr[0]);
    }
    found.release();
    world.check(nearest.exists, "found no temple on the bottom rock within %u corners of the ground by the start", MOST_TEMPLE_CORNERS);
    return nearest;
}

enum double PULL_STEP = 0.5;

Vec clearEye(ref Script view, ref const Seen seen, Vec eye, Vec target) {
    double dx = target.x - eye.x;
    double dy = target.y - eye.y;
    double dz = target.z - eye.z;
    double length = sqrt(dx * dx + dy * dy + dz * dz);
    double along = 0;
    Vec at = eye;
    while (!view.isFailed && along < length && (isSolidAt(view, seen, at) || isSolidAt(view, seen, Vec(at.x, at.y, at.z + 1)))) {
        along += PULL_STEP;
        at = Vec(eye.x + dx * along / length, eye.y + dy * along / length, eye.z + dz * along / length);
    }
    return at;
}

void lookFrom(ref Script view, ref const Seen seen, Vec eye, Vec target) {
    Graph* graph = &view.game.world.graph;
    view.mode(MovementMode.noclip);
    view.game.placeAt(positionOf(*graph, seen, clearEye(view, seen, eye, target)), Length(0));
    view.step();
    faceToward(view, positionOf(*graph, seen, target));
    view.step();
}

enum uint TEMPLES_SOUGHT = 2;
enum uint MOST_TEMPLE_STEPS = 1500;
enum double STOP_HEIGHT = 0.5;
enum double COURT_IN = 1.5;
enum double SCAN_STEP = 0.05;
enum double SCAN_KNEE = 1.0;
enum double MOST_SCAN = 12;
enum double LOAD_MARGIN = 16;
enum double ROCK_AHEAD = 2;
enum double ROCK_RAISE = 2;
enum double MOST_FALL_SECONDS = 3;
enum uint ROUTE_STOPS = 11;

struct TempleWalk {
    int columns;
    uint reached;
    float climbed = 0;
    double gap = 0;
    double door = 0;
}

double clearRun(ref Script world, ref const Seen seen, Vec from, Vec step) {
    Graph* graph = &world.game.world.graph;
    double run = 0;
    Vec at = from;
    Maybe!Material held = walk.generatedAt(world, positionOf(*graph, seen, at));
    while (run < MOST_SCAN && held.exists && held.value == Material.none) {
        at = Vec(at.x + step.x, at.y + step.y, at.z + step.z);
        run += SCAN_STEP;
        held = walk.generatedAt(world, positionOf(*graph, seen, at));
    }
    return run;
}

double reachedWithin(ref Script world) {
    return (cellLengthOf(world.game.world.graph) - 2 * world.game.character.radius.value) / 2;
}

bool walkToStop(ref Script world, Position stop) {
    uint steps = 0;
    bool there = false;
    double within = reachedWithin(world);
    world.hold(Key.forward);
    while (!world.isFailed && !there && steps < MOST_TEMPLE_STEPS) {
        RouteWaypoint waypoint = climb.waypointTo(world, stop);
        if (world.isOnGround() && waypoint.horizontal.value < within) {
            there = true;
        } else {
            world.look(waypoint.yaw, degrees(0));
            world.step();
            steps += 1;
        }
    }
    world.release(Key.forward);
    return there;
}

void loadTemple(ref Script world, ref const Seen seen) {
    Graph* graph = &world.game.world.graph;
    world.game.generateWithin(positionOf(*graph, seen, Vec(0, 0, 0)), Length(cast(float)((seen.layout.courtY + LOAD_MARGIN) * cellLengthOf(*graph))));
}

Vec roomSpotOf(ref const Layout layout) {
    return Vec(0, layout.frontWall - 1.5, STOP_HEIGHT);
}

void standOn(ref Script world, ref const Seen seen, Vec floor) {
    world.mode(MovementMode.walk);
    world.game.placeAt(positionOf(world.game.world.graph, seen, floor), world.game.bodyExtent() + world.game.character.skin);
    world.wait(walk.SETTLE_SECONDS);
}

void standOnRock(ref Script world, ref const Seen seen, Vec rock) {
    standOn(world, seen, Vec(rock.x, rock.y, rock.z + ROCK_RAISE));
    double began = world.time.value;
    while (!world.isFailed && !world.isOnGround() && world.time.value - began < MOST_FALL_SECONDS) {
        world.step();
    }
}

Vec rockSpotOf(ref Script world, ref const Seen seen, double x, double y) {
    double z = seen.layout.top;
    while (!world.isFailed && z < seen.layout.top + seen.layout.footing && (isSolidAt(world, seen, Vec(x, y, z - 0.5)) || isSolidAt(world, seen, Vec(x, y, z + 0.5)))) {
        z += 1;
    }
    while (!world.isFailed && z > -seen.layout.footing && !isSolidAt(world, seen, Vec(x, y, z - 0.5))) {
        z -= 1;
    }
    return Vec(x, y, z);
}

Vec rockInFront(ref Script world, ref const Seen seen) {
    double y = seen.layout.courtY + 1 + MOST_APPROACH + ROCK_AHEAD;
    Vec rock = rockSpotOf(world, seen, 0, y);
    while (!world.isFailed && !(rock.z < seen.layout.top + seen.layout.footing) && y > seen.layout.courtY + 1) {
        y -= 1;
        rock = rockSpotOf(world, seen, 0, y);
    }
    return rock;
}

TempleWalk walkTemple(ref Script world, ref const Seen seen) {
    const(Layout)* layout = &seen.layout;
    TempleWalk made;
    made.columns = layout.across;
    loadTemple(world, seen);
    double pteron = layout.shaftX - 1.5;
    double around = layout.shaftY - 1.5;
    double behind = layout.backWall - 0.5;
    Vec[ROUTE_STOPS] route = [
        Vec(0, layout.baseY + COURT_IN, STOP_HEIGHT - STEPS),
        Vec(0, layout.stylobateY + 0.5, STOP_HEIGHT),
        Vec(0, around, STOP_HEIGHT),
        Vec(-pteron, around, STOP_HEIGHT),
        Vec(-pteron, behind, STOP_HEIGHT),
        Vec(pteron, behind, STOP_HEIGHT),
        Vec(pteron, around, STOP_HEIGHT),
        Vec(0, around, STOP_HEIGHT),
        Vec(0, layout.frontWall + 1.5, STOP_HEIGHT),
        roomSpotOf(*layout),
        standOf(*layout),
    ];
    made.gap = clearRun(world, seen, Vec(0, layout.shaftY + 0.5, SCAN_KNEE), Vec(SCAN_STEP, 0, 0)) + clearRun(world, seen, Vec(0, layout.shaftY + 0.5, SCAN_KNEE), Vec(-SCAN_STEP, 0, 0));
    made.door = clearRun(world, seen, Vec(0, layout.frontWall + 0.5, 0.5), Vec(0, 0, SCAN_STEP)) + 0.5;
    standOnRock(world, seen, rockInFront(world, seen));
    Climbing climbing;
    bool walking = world.isOnGround();
    foreach (index, stop; route) {
        if (walking) {
            walking = walkToStop(world, positionOf(world.game.world.graph, seen, stop));
            if (walking) {
                made.reached += 1;
            }
        }
        if (index == 0) {
            climbing = Climbing(world.game.characterState.position);
            world.onStep(StepHook(&bodyHook, &climbing));
        } else if (index == 1) {
            made.climbed = climbing.net() / world.game.blockLength().value;
        }
    }
    world.onStep(StepHook.init);
    return made;
}

enum double GRID_SPAN = 0.5;
enum double MOST_INSIDE_TILT = 5;
enum double LEAST_OUTSIDE_TILT = 15;
enum double OUTSIDE_BEYOND = 4;
enum double OUTSIDE_OVER = 10;

Point!float inBody(ref Graph graph, Position body, Position at) {
    Motion!float between = graph.view.nodeToNode(graph.slotOf(at.node).value, graph.slotOf(body.node).value);
    return body.local.inverse() * (between * (at.local * Point!float.origin()));
}

double tiltAt(ref Script world, ref const Seen seen, Vec at) {
    Graph* graph = &world.game.world.graph;
    standOn(world, seen, at);
    Position body = world.game.characterState.position;
    Point!float low = inBody(*graph, body, positionOf(*graph, seen, Vec(at.x, at.y, at.z - GRID_SPAN)));
    Point!float high = inBody(*graph, body, positionOf(*graph, seen, Vec(at.x, at.y, at.z + GRID_SPAN)));
    Vec3!float lowAt = low.v.spatial();
    Vec3!float highAt = high.v.spatial();
    Vec3!float rising = Vec3!float(highAt.x - lowAt.x, highAt.y - lowAt.y, highAt.z - lowAt.z);
    Vec3!float up = world.game.characterState.up;
    double cosine = dot(rising, up) / (magnitude(rising) * magnitude(up));
    if (cosine > 1) {
        cosine = 1;
    }
    return acos(cosine) * 180 / PI;
}

void walkTemples(ref Script world) {
    world.defaultWorld();
    Array!Seen found;
    templesNear(world, TEMPLES_SOUGHT, found);
    world.check(found.length == TEMPLES_SOUGHT, "found %zu temples on the bottom rock within %u corners of the ground by the start", found.length, MOST_TEMPLE_CORNERS);
    if (found.length == TEMPLES_SOUGHT) {
        float block = world.game.blockLength().value;
        float body = world.game.character.height.value / block;
        float width = 2 * world.game.character.radius.value / block;
        TempleWalk near = walkTemple(world, found.ptr[0]);
        TempleWalk far = walkTemple(world, found.ptr[1]);
        double cellBlocks = cellLengthOf(world.game.world.graph) / block;
        double gap = lowerOf(near.gap, far.gap) * cellBlocks;
        double door = lowerOf(near.door, far.door) * cellBlocks;
        world.claim(Topic.structures, "A temple on the bottom rock is walked as a Greek temple is, without a jump: from the bottom rock in front of it a body walks onto its court, up its three steps, between the two middle columns of its front, round the cella inside the colonnade, through the porch and the door to the chest before the altar, on two temples.", near.reached == ROUTE_STOPS && far.reached == ROUTE_STOPS && near.climbed > 0 && far.climbed > 0 && door > body && gap > width, Measure.of("columns across", near.columns), Measure.of("stops reached of eleven on the first", near.reached), Measure.of("blocks climbed onto its floor", near.climbed), Measure.of("stops reached on the second", far.reached), Measure.of("blocks climbed onto its floor", far.climbed), Measure.of("tightest gap between front columns at knee height in blocks", gap), Measure.of("body width in blocks", width), Measure.of("lowest doorway in blocks", door), Measure.of("body height in blocks", body));
        const(Layout)* layout = &found.ptr[0].layout;
        double inside = tiltAt(world, found.ptr[0], Vec(-(layout.shaftX - 1.5), layout.backWall - 0.5, 0));
        double outside = tiltAt(world, found.ptr[0], Vec(0.5 - layout.courtX, layout.courtY + OUTSIDE_BEYOND, OUTSIDE_OVER));
        world.link(Topic.structures, Topic.gravity, "Inside a temple's court on the bottom rock down is the down of the block grid it is built on: a body standing in the far corner of its colonnade has its up within five degrees of the grid's up, while beyond the corner of its court the bottom rock's own gravity stands more than fifteen degrees off that grid.", inside < MOST_INSIDE_TILT && outside > LEAST_OUTSIDE_TILT, Measure.of("degrees off the grid in the colonnade", inside), Measure.of("degrees off the grid beyond the court", outside));
    }
    found.release();
}

enum uint TEMPLES_CHECKED = 3;
enum double ALTAR_LOAD_CELLS = 6;
enum float TEMPLE_LEAST_EDGES = 5;

bool isHeldAt(ref Script world, ref const Seen seen, Vec at, Material wanted) {
    Maybe!Material held = walk.generatedAt(world, positionOf(world.game.world.graph, seen, at));
    return held.exists && held.value == wanted;
}

void keptAltars(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    Array!Seen found;
    templesNear(world, TEMPLES_CHECKED, found);
    uint altars = 0;
    uint irons = 0;
    float shallowest = float.infinity;
    foreach (ref seen; found.slice()) {
        const(Layout)* layout = &seen.layout;
        shallowest = lowerOf(shallowest, -graph.view.ensurePlaneHeight(ROOT, altarOf(*graph, seen)) / graph.view.edgeOf());
        world.game.generateWithin(positionOf(*graph, seen, altarSpotOf(*layout)), Length(cast(float)(ALTAR_LOAD_CELLS * cellLengthOf(*graph))));
        if (isHeldAt(world, seen, altarSpotOf(*layout), world.game.materialNamed("worlds:altar"))) {
            altars += 1;
        }
        if (isHeldAt(world, seen, cellSpot(-1, layout.altarY, 0), world.game.materialNamed("worlds:temple-iron"))) {
            irons += 1;
        }
    }
    world.claim(Topic.structures, "On the rock at the bottom, more than five edges under some of the ground vertices near spawn, stand temples, each keeping an altar on a plinth of old iron at the back of its room.", found.length > 0 && altars == found.length && irons == found.length && shallowest > TEMPLE_LEAST_EDGES, Measure.of("temples found", found.length), Measure.of("edges under the ground of the shallowest", shallowest), Measure.of("altars where their plan puts them", altars), Measure.of("iron plinths", irons));
    found.release();
}

enum uint CENSUS_TEMPLES = 12;
enum string FLAME = "worlds:temple-flame";

struct Census {
    uint temples;
    uint columns;
    uint roofed;
    uint plumb;
    uint capitals;
    uint treads;
    uint open;
    uint corners;
    uint founded;
    uint flames;
    uint lit;
}

bool isSolidAt(ref Script world, ref const Seen seen, Vec at) {
    Graph* graph = &world.game.world.graph;
    Position place = positionOf(*graph, seen, at);
    world.game.generateWithin(place, Length(cast(float) cellLengthOf(*graph)));
    Maybe!Material held = walk.generatedAt(world, place);
    world.check(held.exists, "nothing was generated where a temple was sampled");
    return held.exists && held.value != Material.none;
}

bool isSolidCell(ref Script world, ref const Seen seen, int x, int y, int z) {
    return isSolidAt(world, seen, cellSpot(x, y, z));
}

immutable int[2][4] SIDES = [[1, 0], [-1, 0], [0, 1], [0, -1]];

bool isCapitalAsBuilt(ref Script world, ref const Seen seen, int x, int y) {
    uint fitting = 0;
    foreach (side; SIDES) {
        if (isSolidCell(world, seen, x + side[0], y + side[1], SHAFT) != isSolidCell(world, seen, x + PITCH * side[0], y + PITCH * side[1], 0)) {
            fitting += 1;
        }
    }
    return isSolidCell(world, seen, x, y, SHAFT) && fitting == SIDES.length;
}

void countColumn(ref Script world, ref const Seen seen, int x, int y, ref Census census) {
    census.columns += 1;
    if (isSolidCell(world, seen, x, y, seen.layout.ceiling) && isSolidCell(world, seen, x, y, seen.layout.cornice)) {
        census.roofed += 1;
    }
    uint held = 0;
    foreach (z; 0 .. SHAFT) {
        if (isSolidCell(world, seen, x, y, z)) {
            held += 1;
        }
    }
    uint bare = 0;
    foreach (z; 0 .. SHAFT - 1) {
        if (!isSolidCell(world, seen, x - 1, y, z) && !isSolidCell(world, seen, x + 1, y, z) && !isSolidCell(world, seen, x, y - 1, z) && !isSolidCell(world, seen, x, y + 1, z)) {
            bare += 1;
        }
    }
    if (held == SHAFT && bare == SHAFT - 1) {
        census.plumb += 1;
    }
    if (isCapitalAsBuilt(world, seen, x, y)) {
        census.capitals += 1;
    }
}

void countTread(ref Script world, ref const Seen seen, int x, int y, int z, ref Census census) {
    census.treads += 1;
    if (isSolidCell(world, seen, x, y, z) && !isSolidCell(world, seen, x, y, z + 1)) {
        census.open += 1;
    }
}

void countTemple(ref Script world, ref const Seen seen, ref Census census) {
    const(Layout)* layout = &seen.layout;
    census.temples += 1;
    int middle = layout.along / 2;
    int[2] flankX = [columnX(*layout, 0), columnX(*layout, layout.across - 1)];
    int[2] endY = [columnY(*layout, 0), columnY(*layout, layout.along - 1)];
    foreach (x; flankX) {
        foreach (y; endY) {
            countColumn(world, seen, x, y, census);
        }
        countColumn(world, seen, x, columnY(*layout, middle), census);
    }
    foreach (k; 0 .. STEPS) {
        int z = k - STEPS;
        int outX = layout.baseX - k * TREAD;
        int outY = layout.baseY - k * TREAD;
        countTread(world, seen, 0, outY, z, census);
        countTread(world, seen, 0, -outY, z, census);
        countTread(world, seen, -outX, 1, z, census);
        countTread(world, seen, outX - 1, 1, z, census);
    }
    int[2] cornerX = [-layout.baseX, layout.baseX - 1];
    int[2] cornerY = [-layout.baseY, layout.baseY];
    foreach (x; cornerX) {
        foreach (y; cornerY) {
            census.corners += 1;
            if (isSolidCell(world, seen, x, y, -STEPS - 1)) {
                census.founded += 1;
            }
        }
    }
    foreach (i; 0 .. layout.across - 1) {
        foreach (off; 1 .. 3) {
            census.flames += 1;
            if (walk.isMaterial(world, walk.generatedAt(world, positionOf(world.game.world.graph, seen, cellSpot(columnX(*layout, i) + off, layout.shaftY, SHAFT - 1))), FLAME)) {
                census.lit += 1;
            }
        }
    }
}

void templeCensus(ref Script world) {
    world.defaultWorld();
    Array!Seen found;
    templesNear(world, CENSUS_TEMPLES, found);
    Census census;
    foreach (ref seen; found.slice()) {
        countTemple(world, seen, census);
    }
    uint corners = 0;
    if (found.length > 0) {
        corners = found.ptr[found.length - 1].corners;
    }
    world.claim(Topic.structures, "The temples on the bottom rock near spawn stand whole and square to the block grid: every column is one block thick from its base to its top with open air on its four sides, carries the entablature and the cornice, and its capital reaches out over each side that faces no neighboring column and leaves open air toward each neighbor; every step's edge is a tread with open air over it, every corner of the lowest step stands on stone, and flames hang between the columns of the front.", census.temples > 0 && census.plumb == census.columns && census.capitals == census.columns && census.roofed == census.columns && census.open == census.treads && census.founded == census.corners && census.lit == census.flames, Measure.of("temples", census.temples), Measure.of("ground corners searched", corners), Measure.of("columns sampled", census.columns), Measure.of("under the entablature and cornice", census.roofed), Measure.of("one block thick and free on four sides", census.plumb), Measure.of("with a capital over each open side and air toward each neighbor", census.capitals), Measure.of("tread edges sampled", census.treads), Measure.of("open above", census.open), Measure.of("corners of the lowest step", census.corners), Measure.of("on stone", census.founded), Measure.of("flames between front columns sampled", census.flames), Measure.of("lit", census.lit));
    found.release();
}

enum double MINING_SECONDS = 12;
enum int PLACING_ASIDE = 2;
enum uint TOOL_SLOT = 1;

bool isAltarTaken(ref Script world, ref const Seen seen, const(char)[] tool) {
    world.game.inventory.slots[TOOL_SLOT - 1] = Stack(world.game.named(tool), 1);
    world.material(TOOL_SLOT);
    world.step();
    uint before = world.game.inventory.countOf(world.game.named("worlds:altar"));
    double started = world.time.value;
    world.hold(Key.mine);
    while (!world.isFailed && world.time.value - started < MINING_SECONDS && walk.isMaterial(world, world.targetMaterial(), "worlds:altar")) {
        world.step();
    }
    world.release(Key.mine);
    world.step();
    return world.game.inventory.countOf(world.game.named("worlds:altar")) > before;
}

void takenAltar(ref Script world) {
    world.defaultWorld();
    Maybe!Seen found = nearestTemple(world);
    if (found.exists) {
        Graph* graph = &world.game.world.graph;
        const(Layout)* layout = &found.value.layout;
        loadTemple(world, found.value);
        world.game.rules = Rules.survival;
        world.game.inventory = Inventory.init;
        standOn(world, found.value, Vec(-1.5, layout.altarY + 1.5, 0));
        aimAt(world, positionOf(*graph, found.value, altarSpotOf(*layout)));
        bool copper = isAltarTaken(world, found.value, "game:copper-pickaxe");
        bool iron = isAltarTaken(world, found.value, "game:iron-pickaxe");
        bool placed = false;
        Vec setting = Vec(PLACING_ASIDE + 0.5, layout.stylobateY + 0.5, 0);
        if (iron) {
            standOn(world, found.value, Vec(0, layout.stylobateY + 0.5, 0));
            uint slot = 0;
            while (slot < HOTBAR_SLOTS && world.game.inventory.slots[slot].item != world.game.named("worlds:altar")) {
                slot += 1;
            }
            world.check(slot < HOTBAR_SLOTS, "the altar taken is not in the hotbar");
            if (slot < HOTBAR_SLOTS) {
                world.material(slot + 1);
                aimAt(world, positionOf(*graph, found.value, setting));
                placed = world.placeBlock();
                world.step();
            }
        }
        bool standing = isHeldAt(world, found.value, Vec(setting.x, setting.y, 0.5), world.game.materialNamed("worlds:altar"));
        world.claim(Topic.structures, "A temple's altar can be taken and set down elsewhere: a copper pickaxe does not break it, an iron pickaxe does and gives the altar, and the altar is set down on the temple's floor outside its colonnade.", !copper && iron && placed && standing, Measure.of("taken with a copper pickaxe", copper), Measure.of("taken with an iron pickaxe", iron), Measure.of("set down", placed), Measure.of("altar where it was set", standing));
    }
}

enum double FRONT_AWAY = 14;
enum double FRONT_EYE = 5;
enum double SIDE_AWAY = 10;
enum double SIDE_EYE = 9;
enum double FLANK_AWAY = 14;
enum double FAR_AWAY = 40;
enum double FAR_EYE = 16;
enum double LOOK_AT = 4;
enum double ROOM_BACK = 2;

enum TempleSight : ubyte {
    front,
    side,
    flank,
    room,
    far,
}

void templeView(TempleSight sight)(ref Script view) {
    view.defaultWorld();
    Maybe!Seen found = nearestTemple(view);
    if (found.exists) {
        const(Layout)* layout = &found.value.layout;
        loadTemple(view, found.value);
        Vec middle = Vec(0, 0, LOOK_AT);
        final switch (sight) {
            case TempleSight.front:
                lookFrom(view, found.value, Vec(0, layout.courtY + FRONT_AWAY, FRONT_EYE), middle);
                break;
            case TempleSight.side:
                lookFrom(view, found.value, Vec(layout.courtX + SIDE_AWAY, layout.courtY + SIDE_AWAY, SIDE_EYE), middle);
                break;
            case TempleSight.flank:
                lookFrom(view, found.value, Vec(layout.courtX + FLANK_AWAY, 0, FRONT_EYE), middle);
                break;
            case TempleSight.room:
                lookFrom(view, found.value, Vec(0, layout.frontWall - ROOM_BACK, 1.5), altarSpotOf(*layout));
                break;
            case TempleSight.far:
                lookFrom(view, found.value, Vec(layout.courtX + FAR_AWAY / 2, layout.courtY + FAR_AWAY, FAR_EYE), middle);
                break;
        }
    }
}

void loadBottomRock(ref Script world) {
    Maybe!Seen found = nearestTemple(world);
    if (found.exists) {
        Graph* graph = &world.game.world.graph;
        world.mode(MovementMode.noclip);
        world.game.placeAt(positionOf(*graph, found.value, Vec(0, found.value.layout.courtY + FRONT_AWAY, FRONT_EYE)), Length(0));
        faceToward(world, positionOf(*graph, found.value, Vec(0, 0, LOOK_AT)));
    }
}

enum string ALTAR = "worlds:altar";
enum string OFFERING_CHEST = "game:chest";
enum string TEMPLE_IRON = "worlds:temple-iron";
enum string STEEL = "base:steel";
enum string CAST_VOTIVE = "worlds:cast-votive";
enum string LAB = "pharmacology:lab";
enum string LAB_STATION = "pharmacology:lab-station";
enum string FILLING = "base:granite";
enum uint VOTIVE_TEMPLES = 3;
enum uint VOTIVES_GIVEN = 3;
enum uint HOME_MARK = START_MARK + 1;
enum uint TEMPLE_MARK = START_MARK + 2;
enum uint CAST_COUNT = 3;
enum double MARK_SETTLE_SECONDS = 1.5;
enum double CAST_WAIT_SECONDS = 12;
enum float SAME_FRAME = 1e-3f;
enum double LOOK_DOWN = 35;
enum double HALF_TURN = 180;
enum uint BLOCK_RINGS = 1;

Position altarOf(ref Graph graph, ref const Seen seen) {
    return positionOf(graph, seen, altarSpotOf(seen.layout));
}

Position offeringOf(ref Graph graph, ref const Seen seen) {
    return positionOf(graph, seen, offeringSpotOf(seen.layout));
}

void aimAt(ref Script world, Position target) {
    world.game.resetView();
    RouteWaypoint toward = climb.waypointTo(world, target);
    float eye = (world.game.bodyExtent() + world.game.camera.eyeOffset).value;
    world.look(toward.yaw, degrees(atan2f(eye - toward.rise.value, toward.horizontal.value) * 180 / PI));
    world.step();
}

Position blockNear(ref Script world, Position near, string name) {
    Maybe!Position found = walk.ensureNearest(world, near, world.game.materialNamed(name), BLOCK_RINGS);
    world.check(found.exists, "no %s lies near where the temple's plan puts it", name.ptr);
    if (found.exists) {
        return found.value;
    } else {
        return near;
    }
}

void standAtAltar(ref Script world, ref const Seen seen) {
    Vec stand = standOf(seen.layout);
    standOn(world, seen, Vec(stand.x, stand.y, 0));
    aimAt(world, blockNear(world, altarOf(world.game.world.graph, seen), ALTAR));
}

const(char)[] lastNote(ref const Game game) {
    if (game.notes.length == 0) {
        return "";
    } else if (game.notes.ptr[game.notes.length - 1].length > 0) {
        return game.notes.ptr[game.notes.length - 1].written();
    } else {
        return game.notes.ptr[game.notes.length - 1].label;
    }
}

bool isSamePlace(Position one, Position other) {
    return one.node == other.node && largestDifference(one.local, other.local) < SAME_FRAME;
}

uint votives(ref Script world) {
    return world.game.inventory.countOf(world.game.tables.roles.votiveItem);
}

bool isOffering(ref Script world) {
    return world.game.screen == Screen.map && world.game.offering.exists;
}

void templeVotives(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    Array!Seen found;
    templesNear(world, VOTIVE_TEMPLES, found);
    uint chests = 0;
    uint held = 0;
    foreach (ref seen; found.slice()) {
        Position chest = offeringOf(*graph, seen);
        world.game.generateWithin(chest, Length(cast(float)(ALTAR_LOAD_CELLS * cellLengthOf(*graph))));
        Maybe!BlockSpot spot = spotAt(world.game, chest);
        if (spot.exists && walk.isMaterial(world, world.game.materialAt(spot.value.chunk, spot.value.cell), OFFERING_CHEST)) {
            chests += 1;
            world.game.machine = spot.value.chunk;
            world.game.machineCell = spot.value.cell;
            openChest(world.game);
            held += world.game.chests.ptr[chestAt(world.game, spot.value).value].held.countOf(world.game.tables.roles.votiveItem);
            world.game.closeScreen();
        }
    }
    world.claim(Topic.structures, "Each temple on the bottom rock keeps a votive: the chest before its altar holds one the first time it is opened.", found.length > 0 && chests == found.length && held == found.length, Measure.of("temples", found.length), Measure.of("chests where their plan puts them", chests), Measure.of("votives in them", held));
    found.release();
}

void minedVotive(ref Script world) {
    world.defaultWorld();
    Maybe!Seen found = nearestTemple(world);
    if (found.exists) {
        Vec stand = standOf(found.value.layout);
        loadTemple(world, found.value);
        world.game.rules = Rules.survival;
        world.game.inventory = Inventory.init;
        standOn(world, found.value, Vec(stand.x, stand.y, 0));
        aimAt(world, blockNear(world, offeringOf(world.game.world.graph, found.value), OFFERING_CHEST));
        bool aimed = walk.isMaterial(world, world.targetMaterial(), OFFERING_CHEST);
        uint chests = world.game.inventory.countOf(world.game.named(OFFERING_CHEST));
        double started = world.time.value;
        world.hold(Key.mine);
        while (!world.isFailed && world.time.value - started < MINING_SECONDS && walk.isMaterial(world, world.targetMaterial(), OFFERING_CHEST)) {
            world.step();
        }
        world.release(Key.mine);
        world.step();
        uint given = world.game.inventory.countOf(world.game.named(OFFERING_CHEST)) - chests;
        world.claim(Topic.structures, "Mining a temple's chest without opening it first gives the chest and the votive that lay in it.", aimed && given == 1 && votives(world) == 1, Measure.of("aimed at the chest", aimed), Measure.of("chests given", given), Measure.of("votives given", votives(world)));
    }
}

void votiveRules(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.game.rules = Rules.survival;
    world.game.inventory = Inventory.init;
    world.wait(MARK_SETTLE_SECONDS);
    Position home = world.game.characterState.position;
    Maybe!Seen found = nearestTemple(world);
    if (found.exists) {
        Seen seen = found.value;
        Controls controls = Controls.make(world.game.linkage.extras);
        loadTemple(world, seen);
        standAtAltar(world, seen);
        Position atAltar = world.game.characterState.position;
        bool aimed = walk.isMaterial(world, world.targetMaterial(), ALTAR);
        world.interact();
        bool told = world.game.screen == Screen.none && lastNote(world.game) == NO_VOTIVE;
        world.game.store(Stack(world.game.tables.roles.votiveItem, VOTIVES_GIVEN));
        world.interact();
        bool toStart = isOffering(world) && world.game.areas.chosen == Maybe!MapPlace.of(MapPlace(START_MARK, PlaceKind.mark));
        pressKey(world, controls, ESCAPE_KEY);
        world.claim(Topic.navigation, "An altar says what it needs: used with no votive carried it says so and where temples keep them. With a votive it always offers the way back to where the world starts, though no place was marked.", aimed && told && toStart && isSamePlace(world.game.characterState.position, atAltar), Measure.of("aimed at the altar", aimed), Measure.of("told it needs a votive", told), Measure.of("offered the start", toStart), Measure.of("votives kept", votives(world)));
        world.game.placeAt(home, Length(0));
        world.wait(MARK_SETTLE_SECONDS);
        world.game.toggleMark();
        standAtAltar(world, seen);
        world.wait(MARK_SETTLE_SECONDS);
        world.game.toggleMark();
        atAltar = world.game.characterState.position;
        world.look(degrees(HALF_TURN), degrees(LOOK_DOWN));
        world.step();
        const(char)[] floor = walk.nameOf(world, world.targetMaterial());
        world.interact();
        bool offersStart = floor != ALTAR && isOffering(world) && world.game.areas.chosen == Maybe!MapPlace.of(MapPlace(START_MARK, PlaceKind.mark));
        stepChoice(world.game, ChoiceStep.down);
        bool onlyStart = world.game.areas.chosen == Maybe!MapPlace.of(MapPlace(START_MARK, PlaceKind.mark)) && !travelToMark(world.game, HOME_MARK) && isOffering(world);
        pressKey(world, controls, ESCAPE_KEY);
        world.claim(Topic.navigation, "Away from an altar a votive in the hand offers the start and nothing else: used on a temple's floor it asks before it is spent, the choice cannot be moved to a mark, a mark is refused, and Esc keeps the votive and leaves the body where it was.", offersStart && onlyStart && votives(world) == VOTIVES_GIVEN && isSamePlace(world.game.characterState.position, atAltar), Measure.of("used on", floor), Measure.of("offered the start", offersStart), Measure.of("only the start", onlyStart), Measure.of("votives", votives(world)));
        aimAt(world, blockNear(world, altarOf(world.game.world.graph, seen), ALTAR));
        world.interact();
        bool offered = isOffering(world) && world.game.areas.chosen == Maybe!MapPlace.of(MapPlace(0, PlaceKind.mark));
        pressKey(world, controls, ESCAPE_KEY);
        bool kept = world.game.screen == Screen.none && !world.game.offering.exists && votives(world) == VOTIVES_GIVEN && isSamePlace(world.game.characterState.position, atAltar);
        world.claim(Topic.navigation, "Used with a votive carried, an altar lists the marks with the first one chosen, and Esc closes it again with nothing spent and the body where it was.", offered && kept, Measure.of("offered the marks", offered), Measure.of("votives after Esc", votives(world)));
        Position homeMark = world.game.marks.ptr[HOME_MARK].at;
        world.game.generateWithin(homeMark, world.game.bodyReach());
        Maybe!BlockSpot spot = spotAt(world.game, homeMark);
        world.check(spot.exists, "the mark made at the start lies in no loaded chunk");
        if (!world.isFailed) {
            Cell cell = coordsOfBlock(world.game, spot.value);
            world.game.world.setVoxel(spot.value.chunk, cell, world.game.materialNamed(FILLING));
            world.interact();
            keysTo(world, controls, MapPlace(HOME_MARK, PlaceKind.mark));
            pressKey(world, controls, ENTER_KEY);
            bool refused = isOffering(world) && votives(world) == VOTIVES_GIVEN && isSamePlace(world.game.characterState.position, atAltar);
            pressKey(world, controls, ESCAPE_KEY);
            world.game.world.setVoxel(spot.value.chunk, cell, Material.none);
            world.claim(Topic.navigation, "A mark whose spot blocks now fill is refused before anything is spent: chosen at the altar, the body stays where it is and keeps every votive.", refused, Measure.of("votives", votives(world)));
            Writer writer;
            writeGame(world.game, writer);
            if (loadsBack(world, writer)) {
                bool saved = votives(world) == VOTIVES_GIVEN && world.game.marks.length == 3 && isSamePlace(world.game.marks.ptr[HOME_MARK].at, homeMark);
                world.link(Topic.navigation, Topic.saves, "Votives and marks are kept in the save: loaded back between visits to an altar, the votives carried and the marks are the same.", saved, Measure.of("votives", votives(world)), Measure.of("marks", world.game.marks.length));
            }
            writer.bytes.release();
            seen = nearestTemple(world).value;
            loadTemple(world, seen);
            standAtAltar(world, seen);
            size_t crossings = world.game.areas.crossings.length;
            world.interact();
            keysTo(world, controls, MapPlace(HOME_MARK, PlaceKind.mark));
            pressKey(world, controls, ENTER_KEY);
            bool there = isSamePlace(world.game.characterState.position, world.game.marks.ptr[HOME_MARK].at);
            bool spent = votives(world) == VOTIVES_GIVEN - 1 && world.game.screen == Screen.none && world.game.areas.travel == Travel.placed;
            world.wait(MARK_SETTLE_SECONDS);
            bool placeThere = world.game.areas.current.leaf() == world.game.marks.ptr[HOME_MARK].area;
            world.claim(Topic.navigation, "Chosen with Enter at a temple's altar, a mark takes the body there and one votive is spent: the body stands in the mark's node at the mark's frame, the map is closed, the place there is the mark's own, and no crossing is added, since the body was put there.", there && spent && placeThere && world.game.areas.crossings.length == crossings, Measure.of("at the mark", there), Measure.of("votives left", votives(world)), Measure.of("in the mark's place", placeThere), Measure.of("crossings added", world.game.areas.crossings.length - crossings));
            builtAltar(world, controls);
        }
    }
}

void builtAltar(ref Script world, ref Controls controls) {
    world.game.store(Stack(world.game.named(ALTAR), 1));
    uint slot = 0;
    while (slot < HOTBAR_SLOTS && world.game.inventory.slots[slot].item != world.game.named(ALTAR)) {
        slot += 1;
    }
    world.check(slot < HOTBAR_SLOTS, "the altar given is not in the hotbar");
    if (!world.isFailed) {
        world.material(slot + 1);
        world.game.resetView();
        world.look(degrees(0), degrees(LOOK_DOWN));
        world.step();
        bool placed = world.placeBlock();
        world.step();
        bool aimed = walk.isMaterial(world, world.targetMaterial(), ALTAR);
        world.interact();
        bool offered = isOffering(world);
        MapPlace home = MapPlace(START_MARK, PlaceKind.mark);
        MapPlace temple = MapPlace(TEMPLE_MARK, PlaceKind.mark);
        bool first = world.game.areas.chosen == Maybe!MapPlace.of(home);
        uint pressed = keysTo(world, controls, temple);
        bool keyed = world.game.areas.chosen == Maybe!MapPlace.of(temple);
        keysTo(world, controls, home);
        bool keyedBack = world.game.areas.chosen == Maybe!MapPlace.of(home);
        world.claim(Topic.screens, "At an altar the marks are chosen with the movement keys as on the map: opened with the start of the world chosen, the keys move the choice to the temple's mark and back.", offered && first && keyed && keyedBack, Measure.of("keys pressed to the temple's mark", pressed), Measure.of("reached it", keyed), Measure.of("came back", keyedBack));
        Hud hud;
        hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
        Maybe!Box go = spotActing(hud, &goToMark, TEMPLE_MARK);
        if (go.exists) {
            clickAt(world, hud, controls, go.value);
        }
        hud.release();
        bool there = isSamePlace(world.game.characterState.position, world.game.marks.ptr[TEMPLE_MARK].at);
        world.claim(Topic.navigation, "An altar set down away from any temple works as a temple's does: placed near the start of Worlds and used with a votive, one click on the temple's mark in its list takes the body back to the temple and spends one votive.", placed && aimed && offered && go.exists && there && votives(world) == VOTIVES_GIVEN - 2, Measure.of("altar set down", placed), Measure.of("mark listed", go.exists), Measure.of("at the temple's mark", there), Measure.of("votives left", votives(world)), Measure.of("last said", lastNote(world.game)));
    }
}

void votiveEarned(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.game.rules = Rules.survival;
    world.game.inventory = Inventory.init;
    world.wait(MARK_SETTLE_SECONDS);
    Maybe!Seen found = nearestTemple(world);
    if (found.exists) {
        Seen seen = found.value;
        Graph* graph = &world.game.world.graph;
        TempleWalk walked = walkTemple(world, seen);
        aimAt(world, blockNear(world, offeringOf(*graph, seen), OFFERING_CHEST));
        const(char)[] seenFirst = walk.nameOf(world, world.targetMaterial());
        bool opened = world.interact() && openedChest(world.game).exists;
        if (opened) {
            uint chest = openedChest(world.game).value;
            uint slot = 0;
            while (slot < HOTBAR_SLOTS && world.game.chests.ptr[chest].held.slots[slot].item != world.game.tables.roles.votiveItem) {
                slot += 1;
            }
            if (slot < HOTBAR_SLOTS) {
                UiAction take = {kind: UiKind.chestSlot, index: slot};
                world.game.apply(take, Click.quick);
            }
            world.game.closeScreen();
        }
        uint taken = votives(world);
        aimAt(world, blockNear(world, altarOf(*graph, seen), ALTAR));
        const(char)[] seenNext = walk.nameOf(world, world.targetMaterial());
        Controls controls = Controls.make(world.game.linkage.extras);
        world.interact();
        pressKey(world, controls, ENTER_KEY);
        bool home = isSamePlace(world.game.characterState.position, world.game.marks.ptr[START_MARK].at);
        world.claim(Topic.navigation, "In survival a votive is earned on the bottom rock and takes the body back to the start, though it marked nothing: a body walks from the bottom rock onto a temple's court, up its steps and through its door to the chest before the altar, opens it, takes the votive, lays it on the altar and stands where the world starts, the votive spent.", walked.reached == ROUTE_STOPS && opened && taken == 1 && home && votives(world) == 0, Measure.of("stops reached of eleven", walked.reached), Measure.of("looked at first", seenFirst), Measure.of("chest opened", opened), Measure.of("votives taken", taken), Measure.of("looked at next", seenNext), Measure.of("last said", lastNote(world.game)), Measure.of("at the mark", home), Measure.of("votives left", votives(world)));
        world.passage(claims.Place.bottomTemple, claims.Place.worldStart, Trip.votive, home);
    }
}

enum string FAR_FROM_HOME = "Endless library";

void votiveInHand(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.wait(MARK_SETTLE_SECONDS);
    walk.goToSight(world, FAR_FROM_HOME);
    if (!world.isFailed) {
        Controls controls = Controls.make(world.game.linkage.extras);
        world.game.rules = Rules.survival;
        world.game.mode = MovementMode.walk;
        world.game.inventory = Inventory.init;
        world.game.inventory.slots[0] = Stack(world.game.tables.roles.votiveItem, 1);
        world.material(1);
        world.step();
        size_t marks = world.game.marks.length;
        world.interact();
        bool offered = isOffering(world);
        pressKey(world, controls, ENTER_KEY);
        bool home = isSamePlace(world.game.characterState.position, world.game.marks.ptr[START_MARK].at);
        world.claim(Topic.navigation, "A votive takes a body home from anywhere, with no altar near and no place ever marked: held and used while falling through the endless library, it offers the start, and Enter puts the body where the world starts and spends it.", marks == START_MARK + 1 && offered && home && votives(world) == 0, Measure.of("marks, the start among them", marks), Measure.of("offered the start", offered), Measure.of("at the start", home), Measure.of("votives left", votives(world)));
    }
}

void castVotive(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.survival;
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(world.game.named(TEMPLE_IRON), CAST_COUNT);
    world.game.inventory.slots[1] = Stack(world.game.named(STEEL), CAST_COUNT);
    world.game.inventory.slots[2] = Stack(world.game.named(LAB), 1);
    uint recipe = world.game.recipeNamed(CAST_VOTIVE);
    bool queued = world.game.craft(recipe);
    world.wait(CAST_WAIT_SECONDS);
    uint early = votives(world);
    world.material(3);
    world.look(degrees(0), degrees(LOOK_DOWN));
    world.step();
    bool placed = world.placeBlock();
    world.step();
    bool aimed = walk.isMaterial(world, world.targetMaterial(), LAB);
    world.interact();
    bool used = world.game.screen == Screen.station;
    world.game.closeScreen();
    world.wait(CAST_WAIT_SECONDS);
    uint makers = 0;
    foreach (ref made; world.game.crafting.recipes.slice()) {
        if (made.made.product == Product.item && made.made.item == world.game.named(TEMPLE_IRON)) {
            makers += 1;
        }
    }
    bool atLab = world.game.crafting.stations.ptr[world.game.crafting.recipes.ptr[recipe].station.id].name == LAB_STATION;
    uint steelTier = world.game.tables.mining.requiredTierOf(world.game.materialNamed(STEEL));
    uint ironTier = world.game.tables.mining.tierOf(world.game.named(IRON_PICKAXE));
    world.claim(Topic.crafting, "A votive is cast at a lab from three temple iron and three steel: queued with them carried and no lab beside the body nothing is made, beside a lab one is; no recipe makes temple iron, which lies only in the temples on the bottom rock, and steel is mined only with an iron pickaxe or a better one.", queued && early == 0 && placed && aimed && used && votives(world) == 1 && makers == 0 && atLab && steelTier == ironTier, Measure.of("made with no lab", early), Measure.of("lab set down", placed), Measure.of("lab used", used), Measure.of("made beside a lab", votives(world)), Measure.of("recipes that make temple iron", makers), Measure.of("tier steel needs", steelTier), Measure.of("tier of an iron pickaxe", ironTier));
}

void votiveView(ref Script view) {
    view.defaultWorld();
    view.wait(MARK_SETTLE_SECONDS);
    view.game.toggleMark();
    Maybe!Seen found = nearestTemple(view);
    if (found.exists) {
        loadTemple(view, found.value);
        standAtAltar(view, found.value);
        view.wait(MARK_SETTLE_SECONDS);
        view.game.store(Stack(view.game.tables.roles.votiveItem, 1));
        view.interact();
    }
}
