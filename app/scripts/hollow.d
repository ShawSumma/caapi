module app.scripts.hollow;

import core.stdc.math : acosh, cos, cosh, fabs, sin, sinh, sqrt;
import app.script : Script, degrees;
import app.scripts.claims : Measure, Topic, claim;
import climb = app.scripts.climb;
import base.maybe : Maybe;
import base.names : textFor;
import base.numbers : HALF_TURN, higherOf;
import base.splitmix : SplitMix;
import base.units : Length;
import base.vector3 : Vec3;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.gardens : Garden, GardenSpot, LEAST_GARDEN_LEVEL, MazeSpot, TERRACE_SIDE;
import common.worldgen.generation : anchorMotionOf;
import common.worldgen.horospheres : HorosphereId;
import common.worldgen.shell : HEDGE_CELLS, WorldShell;
import common.worldgen.structure : ColumnSpot, SiteFrame;
import geometry.lorentz : Motion, Normal, Point, Vec4;
import plugins.game.around : BlockSpot;
import plugins.game.keys : Key;
import walk = app.scripts.walk : STRAIGHT_DOWN_DEGREES;
import app.scripts.views : noclip;

enum float HOLLOW_CENTRE_OUT = 1.0f;

void hollowView(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    view.mode(MovementMode.noclip);
    view.game.placeAt(Position(graph.idAt(graph.anchorSlot), Motion!float.identity()), Length(0));
    noclip(view, HOLLOW_CENTRE_OUT, Key.down);
    view.look(degrees(0), degrees(20));
    view.step();
}

enum float HOLLOW_EDGE_OUT = 8.0f;
enum double HOLLOW_EDGE_PITCH = -60;
enum double HOLLOW_ABOVE_PITCH = 89;
enum float HOLLOW_ABOVE_OUT = 8.5f;

void hollowAboveView(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    view.mode(MovementMode.noclip);
    view.game.placeAt(Position(graph.idAt(graph.anchorSlot), Motion!float.identity()), Length(0));
    noclip(view, HOLLOW_ABOVE_OUT, Key.down);
    view.look(degrees(0), degrees(HOLLOW_ABOVE_PITCH));
    view.live();
    view.wait(HOLLOW_EDGE_LOAD_SECONDS);
}
enum double HOLLOW_EDGE_LOAD_SECONDS = 8;

void hollowEdgeView(double heading, double rise, double pitch = HOLLOW_EDGE_PITCH)(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    view.mode(MovementMode.noclip);
    view.game.placeAt(Position(graph.idAt(graph.anchorSlot), Motion!float.identity()), Length(0));
    view.look(degrees(heading), degrees(rise));
    noclip(view, HOLLOW_EDGE_OUT, Key.down);
    view.look(degrees(0), degrees(pitch));
    view.live();
    view.wait(HOLLOW_EDGE_LOAD_SECONDS);
}

enum uint MOST_MARK_TRIES = 1 << 20;
enum ulong MARK_SEARCH_SALT = 0x4D41_524B;
enum double MARK_CLEAR_CELLS = 6;
enum uint MARK_LAMP_RINGS = 2;

bool isLamp(ref const WorldShell shell, ref const double[3] toward) {
    return shell.isLampAt(toward);
}

bool isFountain(ref const WorldShell shell, ref const double[3] toward) {
    return shell.isFountainAt(toward);
}

Motion!float downToward(double[3] toward) {
    double[3] up = [-toward[0], -toward[1], -toward[2]];
    double[3] helper = [1, 0, 0];
    if (fabs(toward[0]) > 0.9) {
        helper = [0, 0, 1];
    }
    double along = helper[0] * up[0] + helper[1] * up[1] + helper[2] * up[2];
    double[3] side = [helper[0] - along * up[0], helper[1] - along * up[1], helper[2] - along * up[2]];
    double length = sqrt(side[0] * side[0] + side[1] * side[1] + side[2] * side[2]);
    side = [side[0] / length, side[1] / length, side[2] / length];
    double[3] ahead = [side[1] * up[2] - side[2] * up[1], side[2] * up[0] - side[0] * up[2], side[0] * up[1] - side[1] * up[0]];
    Normal!float[3] axes = [Normal!float(Vec4!float([cast(float) side[0], cast(float) side[1], cast(float) side[2], 0])), Normal!float(Vec4!float([cast(float) up[0], cast(float) up[1], cast(float) up[2], 0])), Normal!float(Vec4!float([cast(float) ahead[0], cast(float) ahead[1], cast(float) ahead[2], 0]))];
    return Motion!float.fromFrame(axes, Point!float.origin());
}


void hollowMarkView(alias isWanted)(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    SplitMix draw = SplitMix(MARK_SEARCH_SALT);
    Maybe!(double[3]) found;
    uint tries = 0;
    while (!found.exists && tries < MOST_MARK_TRIES) {
        double height = 2 * draw.unit() - 1;
        double turn = 2 * HALF_TURN * draw.unit();
        double across = sqrt(1 - height * height);
        double[3] toward = [across * cos(turn), height, across * sin(turn)];
        if (isWanted(*shell, toward)) {
            found = Maybe!(double[3]).of(toward);
        }
        tries += 1;
    }
    view.check(found.exists, "nothing of the wanted kind in %u directions", MOST_MARK_TRIES);
    static if (__traits(isSame, isWanted, isLamp)) {
        if (found.exists) {
            MazeSpot post = shell.spotOf(found.value[0], found.value[1], found.value[2]);
            double wall = shell.wallShare();
            if (post.within[0] < wall && post.within[1] < wall) {
                found = Maybe!(double[3]).of(shell.directionOf(post.face, [post.cell[0] + wall / 2, post.cell[1] + wall / 2]));
            }
        }
    }
    if (!view.isFailed) {
        double standing = shell.hedgeHeightAt(found.value[0], found.value[1], found.value[2], shell.wallShare());
        double depth = shell.floorAt(found.value[0], found.value[1], found.value[2]) - (standing + MARK_CLEAR_CELLS) * shell.cell;
        Position at = shellPosition(graph, found.value, depth);
        view.mode(MovementMode.noclip);
        view.game.placeAt(at, Length(0));
        static if (__traits(isSame, isWanted, isLamp)) {
            Maybe!Position lamp = walk.ensureNearest(view, view.game.characterState.position, shell.light, MARK_LAMP_RINGS);
            view.check(lamp.exists, "no generated lamp lies within %u hops of the post isLampAt names", MARK_LAMP_RINGS);
            if (lamp.exists) {
                view.game.placeAt(lamp.value, Length(MARK_CLEAR_CELLS * shell.cell));
            }
        }
        view.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES));
        view.live();
        view.wait(HOLLOW_EDGE_LOAD_SECONDS);
    }
}

Position shellPosition(Graph* graph, double[3] toward, double depth) {
    double step = depth / FEATURE_STEPS;
    Motion!float boost = Motion!float.shift(Vec3!float(0, cast(float) -step, 0));
    Position at = Position(graph.idAt(graph.anchorSlot), downToward(toward));
    foreach (taken; 0 .. FEATURE_STEPS) {
        at = graph.ensureNormalized(Position(at.node, (at.local * boost).orthonormalized()));
    }
    return at;
}

enum double TERRACE_STAND_BACK = 4;
enum uint TERRACE_LEAST_GARDEN = 16;
enum double TERRACE_EYE_CELLS = 2;
enum double TERRACE_LOOK_PITCH = 10;

enum double TERRACE_LEAST_RISE = 4;
enum double TERRACE_WALK_SHARE = 4;
enum double TERRACE_PRESS_SECONDS = 0.25;

double blocksAboveFloor(ref Script world) {
    Graph* graph = &world.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    Position at = world.game.characterState.position;
    Motion!double toAnchor = graph.ownView.anchorMotionOf(graph.slotOf(at.node).value);
    Vec4!double point = toAnchor * (at.local.as!double() * Point!double.origin()).v;
    double length = sqrt(point.c[0] * point.c[0] + point.c[1] * point.c[1] + point.c[2] * point.c[2]);
    return (shell.floorAt(point.c[0] / length, point.c[1] / length, point.c[2] / length) - acosh(point.c[3])) / shell.cell;
}

void hollowTerraceClimb(ref Script world) {
    Maybe!Position centre = standByTerrace(world);
    if (centre.exists) {
        Position terraceCentre = centre.value;
        const(WorldShell)* shell = &world.game.world.graph.structures.blueprint.shell;
        double start = blocksAboveFloor(world);
        double distance = (TERRACE_SIDE / 2.0 + TERRACE_STAND_BACK) * shell.cell;
        double walking = 0;
        double highest = start;
        uint grounded = world.isOnGround();
        uint loaded = world.isLoaded();
        float before = world.traveled().value;
        while (walking < TERRACE_WALK_SHARE * distance / world.game.character.walkSpeed.value) {
            world.look(climb.waypointTo(world, terraceCentre).yaw, degrees(0));
            walk.climbForward(world, TERRACE_PRESS_SECONDS, world.timestep, walk.ClimbGoal.timed, 0);
            walking += TERRACE_PRESS_SECONDS;
            if (world.isOnGround()) {
                highest = higherOf(highest, blocksAboveFloor(world));
            }
        }
        double rose = highest - start;
        world.claim(Topic.structures, "The hollow's Cantor terraces are a devil's staircase a body can climb: walking from the gravel beside one toward its middle, and jumping where a step stalls it, a body climbs onto the top plateau, four or more blocks above where it started.", rose >= TERRACE_LEAST_RISE, Measure.of("blocks above the floor at the start", start), Measure.of("blocks risen", rose), Measure.of("on the ground at the start", grounded), Measure.of("loaded around at the start", loaded), Measure.of("blocks walked", (world.traveled().value - before) / shell.cell));
    }
}

void hollowTerraceView(ref Script view) {
    Maybe!Position centre = standByTerrace(view);
    if (centre.exists) {
        view.look(climb.waypointTo(view, centre.value).yaw, degrees(TERRACE_LOOK_PITCH));
        view.wait(HOLLOW_EDGE_LOAD_SECONDS);
    }
}

enum double CHEST_SEARCH_UP = 0.5;
enum uint CHEST_RINGS = 2;
enum uint CHEST_DRAWS = 3;

void hollowChest(ref Script world) {
    import plugins.game.around : spotAt;
    import plugins.game.storage : chestAt, openChest, stacksIn;
    world.structure("hollow");
    Graph* graph = &world.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    SplitMix draw = SplitMix(FEATURE_SEARCH_SALT);
    Maybe!(double[3]) found;
    uint tries = 0;
    while (!found.exists && tries < MOST_MARK_TRIES) {
        double height = 2 * draw.unit() - 1;
        double turn = 2 * HALF_TURN * draw.unit();
        double across = sqrt(1 - height * height);
        double[3] toward = [across * cos(turn), height, across * sin(turn)];
        foreach (level; 0 .. TERRACE_SIDE) {
            if (!found.exists && shell.isChestAt(toward, level + CHEST_SEARCH_UP)) {
                found = Maybe!(double[3]).of(toward);
            }
        }
        tries += 1;
    }
    world.check(found.exists, "no garden chest in %u directions", MOST_MARK_TRIES);
    if (!world.isFailed) {
        double[3] toward = found.value;
        world.mode(MovementMode.noclip);
        world.game.placeAt(shellPosition(graph, toward, shell.floorAt(toward[0], toward[1], toward[2]) - MARK_CLEAR_CELLS * shell.cell), Length(0));
        Maybe!Position chest = walk.ensureNearest(world, world.game.characterState.position, shell.chest, CHEST_RINGS);
        world.check(chest.exists, "no generated chest lies within %u hops of where isChestAt names one", CHEST_RINGS);
        if (!world.isFailed) {
            Maybe!BlockSpot spot = spotAt(world.game, chest.value);
            world.check(spot.exists, "the generated chest has no block spot");
            if (!world.isFailed) {
                world.game.machine = spot.value.chunk;
                world.game.machineCell = spot.value.cell;
                openChest(world.game);
                uint held = stacksIn(world.game.chests.ptr[chestAt(world.game, spot.value).value].held);
                world.game.closeScreen();
                openChest(world.game);
                uint again = stacksIn(world.game.chests.ptr[chestAt(world.game, spot.value).value].held);
                world.claim(Topic.structures, "The deepest of the hollow's gardens each keep a chest at their heart: a generated chest there holds what was left in it the first time it is opened, and holds it still when opened again.", held == CHEST_DRAWS && again == held && world.game.chests.length == 1, Measure.of("stacks found", held), Measure.of("stacks on opening again", again));
            }
        }
    }
}

void hollowGardenAbove(Garden wanted)(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    SplitMix draw = SplitMix(FEATURE_SEARCH_SALT);
    Maybe!MazeSpot found;
    GardenSpot garden;
    uint tries = 0;
    while (!found.exists && tries < MOST_FEATURE_TRIES) {
        double height = 2 * draw.unit() - 1;
        double turn = 2 * HALF_TURN * draw.unit();
        double across = sqrt(1 - height * height);
        MazeSpot spot = shell.spotOf(across * cos(turn), height, across * sin(turn));
        garden = shell.gardenOf(spot);
        if (garden.kind == wanted && garden.size == 1u << LEAST_GARDEN_LEVEL) {
            found = Maybe!MazeSpot.of(spot);
        }
        tries += 1;
    }
    view.check(found.exists, "no smallest garden of the wanted kind in %u tries", MOST_FEATURE_TRIES);
    if (!view.isFailed) {
        double pitch = HEDGE_CELLS / shell.wallShare();
        double[2] centre;
        foreach (along; 0 .. 2) {
            centre[along] = found.value.cell[along] - garden.local[along] + garden.size / 2.0;
        }
        double[3] toward = shell.directionOf(found.value.face, centre);
        double clear = shell.wallHeight(garden.size) + garden.size * pitch / 2;
        view.mode(MovementMode.noclip);
        view.game.placeAt(shellPosition(graph, toward, shell.floorAt(toward[0], toward[1], toward[2]) - clear * shell.cell), Length(0));
        view.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES));
        view.live();
        view.wait(HOLLOW_EDGE_LOAD_SECONDS);
    }
}

Maybe!Position standByTerrace(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    SplitMix draw = SplitMix(FEATURE_SEARCH_SALT);
    Maybe!MazeSpot found;
    GardenSpot garden;
    uint tries = 0;
    while (!found.exists && tries < MOST_FEATURE_TRIES) {
        double height = 2 * draw.unit() - 1;
        double turn = 2 * HALF_TURN * draw.unit();
        double across = sqrt(1 - height * height);
        MazeSpot spot = shell.spotOf(across * cos(turn), height, across * sin(turn));
        garden = shell.gardenOf(spot);
        if (garden.kind == Garden.terraces && garden.size >= TERRACE_LEAST_GARDEN) {
            found = Maybe!MazeSpot.of(spot);
        }
        tries += 1;
    }
    view.check(found.exists, "no terrace garden in %u tries", MOST_FEATURE_TRIES);
    Maybe!Position made;
    if (!view.isFailed) {
        double pitch = HEDGE_CELLS / shell.wallShare();
        double[2] centre;
        foreach (along; 0 .. 2) {
            centre[along] = found.value.cell[along] - garden.local[along] + garden.size / 2.0;
        }
        double[2] stand = [centre[0], centre[1] + (TERRACE_SIDE / 2.0 + TERRACE_STAND_BACK) / pitch];
        double[3] standToward = shell.directionOf(found.value.face, stand);
        double[3] centreToward = shell.directionOf(found.value.face, centre);
        double standDepth = shell.floorAt(standToward[0], standToward[1], standToward[2]) - CORRIDOR_DROP_CELLS * shell.cell;
        double centreDepth = shell.floorAt(centreToward[0], centreToward[1], centreToward[2]) - TERRACE_EYE_CELLS * shell.cell;
        Position target = shellPosition(graph, centreToward, centreDepth);
        view.mode(MovementMode.noclip);
        view.game.placeAt(shellPosition(graph, standToward, standDepth), Length(0));
        view.mode(MovementMode.walk);
        view.live();
        view.wait(HOLLOW_LANDING_SECONDS);
        made = Maybe!Position.of(target);
    }
    return made;
}

enum uint MOST_FEATURE_TRIES = 4096;
enum ulong FEATURE_SEARCH_SALT = 0x4645_4154;
enum double FEATURE_ABOVE = 2;
enum uint FEATURE_STEPS = 16;
enum double FEATURE_PITCH = 70;

void hollowFeatureView(Garden wanted)(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    SplitMix draw = SplitMix(FEATURE_SEARCH_SALT);
    Maybe!(double[3]) found;
    uint tries = 0;
    while (!found.exists && tries < MOST_FEATURE_TRIES) {
        double height = 2 * draw.unit() - 1;
        double turn = 2 * HALF_TURN * draw.unit();
        double across = sqrt(1 - height * height);
        MazeSpot spot = shell.spotOf(across * cos(turn), height, across * sin(turn));
        GardenSpot garden = shell.gardenOf(spot);
        if (garden.kind == wanted) {
            double[2] centre;
            foreach (along; 0 .. 2) {
                centre[along] = spot.cell[along] - garden.local[along] + garden.size / 2.0;
            }
            found = Maybe!(double[3]).of(shell.directionOf(spot.face, centre));
        }
        tries += 1;
    }
    view.check(found.exists, "no garden of the wanted kind in %u tries", MOST_FEATURE_TRIES);
    if (!view.isFailed) {
        double depth = shell.radius - FEATURE_ABOVE;
        double step = depth / FEATURE_STEPS;
        Motion!float boost = Motion!float.shift(Vec3!float(cast(float)(step * found.value[0]), cast(float)(step * found.value[1]), cast(float)(step * found.value[2])));
        Position at = Position(graph.idAt(graph.anchorSlot), Motion!float.identity());
        foreach (taken; 0 .. FEATURE_STEPS) {
            at = graph.ensureNormalized(Position(at.node, (at.local * boost).orthonormalized()));
        }
        view.mode(MovementMode.noclip);
        view.game.placeAt(at, Length(0));
        view.look(degrees(0), degrees(FEATURE_PITCH));
        view.live();
        view.wait(HOLLOW_EDGE_LOAD_SECONDS);
    }
}

enum double CORRIDOR_DROP_CELLS = 3;
enum double CORRIDOR_WALK_SECONDS = 2;
enum double CORRIDOR_HEAD_CELLS = 4;
enum double CORRIDOR_LEAST_WALK = 0.1;

double coshApart(Vec4!double a, Vec4!double b) {
    double first = sqrt(a.c[0] * a.c[0] + a.c[1] * a.c[1] + a.c[2] * a.c[2]);
    double second = sqrt(b.c[0] * b.c[0] + b.c[1] * b.c[1] + b.c[2] * b.c[2]);
    double turn = (a.c[0] * b.c[0] + a.c[1] * b.c[1] + a.c[2] * b.c[2]) / (first * second);
    double near = acosh(a.c[3]);
    double far = acosh(b.c[3]);
    return cosh(near) * cosh(far) - sinh(near) * sinh(far) * turn;
}

Position walkedOut(Graph* graph, double[3] toward, double depth) {
    double step = depth / FEATURE_STEPS;
    Motion!float boost = Motion!float.shift(Vec3!float(cast(float)(step * toward[0]), cast(float)(step * toward[1]), cast(float)(step * toward[2])));
    Position at = Position(graph.idAt(graph.anchorSlot), Motion!float.identity());
    foreach (taken; 0 .. FEATURE_STEPS) {
        at = graph.ensureNormalized(Position(at.node, (at.local * boost).orthonormalized()));
    }
    return at;
}

struct Corridor {
    double[3] middle;
    double[3] onward;
}

Maybe!Corridor openCorridorOf(ref const WorldShell shell) {
    SplitMix draw = SplitMix(FEATURE_SEARCH_SALT);
    Maybe!Corridor found;
    uint tries = 0;
    while (!found.exists && tries < MOST_FEATURE_TRIES) {
        double height = 2 * draw.unit() - 1;
        double turn = 2 * HALF_TURN * draw.unit();
        double across = sqrt(1 - height * height);
        MazeSpot spot = shell.spotOf(across * cos(turn), height, across * sin(turn));
        double[3] middle = shell.directionOf(spot.face, [spot.cell[0] + 0.5, spot.cell[1] + 0.5]);
        uint side = 1u << shell.mazeLevels;
        if (shell.hedgeHeightAt(middle[0], middle[1], middle[2], shell.wallShare()) == 0 && shell.gardenOf(spot).kind == Garden.none && spot.cell[0] + 2 < side && !shell.isWallAt(spot.face, 0, spot.cell[0] + 1, spot.cell[1])) {
            found = Maybe!Corridor.of(Corridor(middle, shell.directionOf(spot.face, [spot.cell[0] + 1.5, spot.cell[1] + 0.5])));
        }
        tries += 1;
    }
    return found;
}

void standInCorridor(ref Script view, ref const Corridor corridor) {
    Graph* graph = &view.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    double ground = shell.floorAt(corridor.middle[0], corridor.middle[1], corridor.middle[2]);
    view.mode(MovementMode.noclip);
    view.game.placeAt(walkedOut(graph, corridor.middle, ground - CORRIDOR_DROP_CELLS * shell.cell), Length(0));
    view.mode(MovementMode.walk);
    view.live();
    view.wait(HOLLOW_LANDING_SECONDS);
}

void hollowCorridorView(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    Maybe!Corridor corridor = openCorridorOf(*shell);
    view.check(corridor.exists, "no open corridor cell in %u tries", MOST_FEATURE_TRIES);
    if (!view.isFailed) {
        Corridor chosen = corridor.value;
        double[3] toward = chosen.middle;
        double[3] onward = chosen.onward;
        standInCorridor(view, chosen);
        Position start = view.game.world.cameraPosition;
        Vec4!double from = graph.ownView.anchorMotionOf(graph.slotOf(start.node).value) * start.local.as!double() * Vec4!double.origin();
        double onwardGround = shell.floorAt(onward[0], onward[1], onward[2]);
        view.look(climb.waypointTo(view, walkedOut(graph, onward, onwardGround - CORRIDOR_DROP_CELLS * shell.cell)).yaw, degrees(0));
        view.press(CORRIDOR_WALK_SECONDS, Key.forward);
        view.step();
        Position reached = view.game.world.cameraPosition;
        Vec4!double to = graph.ownView.anchorMotionOf(graph.slotOf(reached.node).value) * reached.local.as!double() * Vec4!double.origin();
        double walked = acosh(higherOf(coshApart(from, to), 1.0));
        view.check(walked > CORRIDOR_LEAST_WALK, "the body walked %.3f along the corridor", walked);
        double apart = acosh((graph.ownView.anchorMotionOf(graph.slotOf(view.game.characterState.position.node).value) * view.game.characterState.position.local.as!double() * Vec4!double.origin()).c[3]);
        double floorHere = shell.floorAt(toward[0], toward[1], toward[2]);
        view.check(apart < floorHere + shell.thickness && apart > floorHere - (shell.tallestHedge() + CORRIDOR_HEAD_CELLS) * shell.cell, "the body is %.2f out, not on the maze floor near %.2f", apart, floorHere);
    }
}

enum double HOLLOW_LANDING_SECONDS = 3;

void hollowMazeView(ref Script view) {
    view.structure("hollow");
    Graph* graph = &view.game.world.graph;
    const(WorldShell)* shell = &graph.structures.blueprint.shell;
    Maybe!Corridor corridor = openCorridorOf(*shell);
    view.check(corridor.exists, "no open corridor cell in %u tries", MOST_FEATURE_TRIES);
    if (!view.isFailed) {
        standInCorridor(view, corridor.value);
        double[3] onward = corridor.value.onward;
        double ground = shell.floorAt(onward[0], onward[1], onward[2]);
        view.look(climb.waypointTo(view, walkedOut(graph, onward, ground - CORRIDOR_DROP_CELLS * shell.cell)).yaw, degrees(0));
        view.step();
    }
}

enum float MAZE_STAND = 0.12f;
enum double MAZE_PITCH = -12;
enum float MAZE_OVER = 0.5f;
enum double MAZE_OVER_PITCH = 70;

void mazeWalk(ref Script view) {
    view.defaultWorld();
    Maybe!HorosphereId maze = walk.ensureMaze(view);
    if (maze.exists) {
        Maybe!Position found = walk.ensureMazeDeck(view, maze.value);
        view.check(found.exists, "no walkway runs along an edge from the maze's foot");
        if (found.exists) {
            view.mode(MovementMode.noclip);
            view.game.placeAt(found.value, Length(MAZE_STAND));
            view.mode(MovementMode.walk);
            view.wait(walk.LANDING_SECONDS);
            float height = view.game.world.graph.view.ensurePlaneHeight(maze.value, view.game.characterState.position);
            view.check(view.isOnGround() && height > 0 && height < MAZE_STAND, "the body set down on a walkway of the maze is %.3f over the maze's plane, %s", height, textFor(view.isOnGround(), "standing", "not standing"));
            view.look(degrees(0), degrees(MAZE_PITCH));
        }
    }
    view.step();}

void mazeFrom(float x, float y, float z, float toX, float toZ, double pitch)(ref Script view) {
    view.defaultWorld();
    Maybe!HorosphereId maze = walk.ensureMaze(view);
    if (maze.exists) {
        Graph* graph = &view.game.world.graph;
        SiteFrame foot = graph.horospheres.horosphere(maze.value).foot;
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.ensureOnMaze(*graph, foot, ColumnSpot(x, y, z)), Length(0));
        view.look(climb.waypointTo(view, walk.ensureOnMaze(*graph, foot, ColumnSpot(toX, 0, toZ))).yaw, degrees(pitch));
    }
    view.step();}

void mazeAbove(ref Script view) {
    view.defaultWorld();
    Maybe!HorosphereId maze = walk.ensureMaze(view);
    if (maze.exists) {
        Graph* graph = &view.game.world.graph;
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.ensureOnMaze(*graph, graph.horospheres.horosphere(maze.value).foot, ColumnSpot(3, 0, 3)), Length(MAZE_OVER));
        view.look(degrees(0), degrees(MAZE_OVER_PITCH));
    }
    view.step();}
