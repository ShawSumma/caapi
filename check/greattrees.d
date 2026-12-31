module check.greattrees;

import check.areatrees : TreeColumn, treeNear;
import check.canopy : inScene, loadAround, overDeck;
import check.claims : Measure, Topic, claim;
import climb = check.climb;
import check.crowns : Grown;
import check.going : goTo;
import check.library : CATALOG_LIFT, ENDLESS_SPOTS;
import check.script : Script, degrees;
import walk = check.walk;
import base.array : Array;
import base.maybe : Maybe;
import base.units : Length;
import common.character.controller : MovementMode;
import common.material : Material;
import common.position : Position;
import plugins.arbor.plugin : arborScene;
import plugins.grounds.tags : TREE;
import plugins.pharmacology.bench : mutationOddsAt;
import plugins.pharmacology.panels : buildBench;
import plugins.screens.screens : isAddedShown;

enum float LEAST_BENCH_UP = 0.9f;
enum uint ARBOR_RINGS = 2;

float oddsHere(ref Script world) {
    return world.game.mutationOddsAt(world.game.characterState.position).value;
}

void structureArborBench(ref Script world) {
    Grown grown = inScene(world);
    float below = oddsHere(world);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        Maybe!Position found = walk.ensureNearest(world, overDeck(world, grown, grown.lowest, 0, 0, 1), world.content.laid.labs.bench, ARBOR_RINGS);
        grown.release();
        world.check(found.exists, "no bench lies within %u hops of the great tree's first deck", ARBOR_RINGS);
        if (found.exists) {
            world.game.placeAt(found.value, Length(CATALOG_LIFT));
            float up = world.altitude().value;
            float aloft = oddsHere(world);
            world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
            world.interact();
            world.step();
            world.claim(Topic.structures, "A great tree's decks hold a breeding bench: the nearest one to the first deck stands high over the ground and opens where it stands.", isAddedShown(world.game, &buildBench) && up > LEAST_BENCH_UP, Measure.of("bench this far over the ground", up), Measure.of("mutation odds at the bench", aloft), Measure.of("at the foot of the tree", below));
        }
    }
}

void structureArborTop(ref Script world) {
    world.scene(arborScene(&world.content.places.arbor));
    world.mode(MovementMode.noclip);
    Material[2] grown = [world.base.oakLog, world.base.oakLeaves];
    uint present = 0;
    float missing = 0;
    const(char)[] held = "trunk";
    foreach (height; ENDLESS_SPOTS) {
        world.enterStructure(Length(height));
        world.step();
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        if (walk.isAnyOf(world.targetMaterial(), grown[])) {
            present += 1;
        } else {
            missing = height;
            held = walk.nameOf(world, world.targetMaterial());
        }
        world.look(degrees(0), degrees(-walk.STRAIGHT_DOWN_DEGREES));
    }
    world.claim(Topic.structures, "A great tree goes on without end: looking down the line of its trunk from heights up to forty units, there is trunk or leaves at every one.", present == ENDLESS_SPOTS.length, Measure.of("heights tried", ENDLESS_SPOTS.length), Measure.of("heights with trunk or leaves", present), Measure.of("highest without", missing), Measure.of("what is there", held));
}

enum int TRUNK_LOOKED_CELLS = 72;

void structureTreetrunk(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    goTo(world, TREE);
    Maybe!TreeColumn tree = treeNear(world, world.game.characterState.position);
    world.check(tree.exists, "no great tree stands where the sight of one leads");
    if (!world.isFailed) {
        uint wood = 0;
        uint gaps = 0;
        foreach (height; 0 .. TRUNK_LOOKED_CELLS) {
            Position at = walk.cellPosition(world, tree.value.base, 0, 0, tree.value.ground + height);
            world.game.generateWithin(at, world.game.blockLength());
            Maybe!Material held = walk.generatedAt(world, at);
            if (walk.isOf(held, world.base.oakLog)) {
                wood += 1;
            } else if (held == Maybe!Material.of(Material.none)) {
                gaps += 1;
            }
        }
        world.claim(Topic.structures, "A great tree of Worlds holds its trunk all the way up: along its axis there is no gap for seventy blocks over the ground, and most of it is wood.", gaps == 0 && wood * 2 > TRUNK_LOOKED_CELLS, Measure.of("blocks looked at", TRUNK_LOOKED_CELLS), Measure.of("wood", wood), Measure.of("gaps", gaps));
    }
}

Array!Position stairStops(ref Script world) {
    Array!Position stops;
    foreach (ref stop; world.game.world.graph.structures.blueprint.route.slice()) {
        stops.append(walk.columnPosition(world, stop.site, stop.spot.x, stop.spot.y, stop.spot.z));
    }
    return stops;
}

size_t climbStair(ref Script world, size_t last) {
    Array!Position stops = stairStops(world);
    world.game.placeAt(stops.ptr[0], world.game.bodyExtent() + world.game.blockLength());
    world.wait(walk.SETTLE_SECONDS);
    size_t reached = climb.followPath(world, stops.slice()[0 .. last]);
    stops.release();
    return reached;
}

enum float LEAST_CLIMBED = 3.5f;

void climbArbor(ref Script world) {
    world.scene(arborScene(&world.content.places.arbor));
    walk.spawn(world);
    size_t stops = world.game.world.graph.structures.blueprint.route.length;
    size_t reached = climbStair(world, stops);
    world.wait(walk.SETTLE_SECONDS);
    float up = world.altitude().value;
    world.claim(Topic.structures, "A body walks up the stair round a great tree from the land past deck after deck.", reached == stops && world.isOnGround() && up > LEAST_CLIMBED, Measure.of("treads", stops), Measure.of("reached", reached), Measure.of("ended this far over the land", up));
}

void stairView(size_t seen)(ref Script view) {
    view.scene(arborScene(&view.content.places.arbor));
    climbStair(view, seen);
    Array!Position stops = stairStops(view);
    view.look(climb.waypointTo(view, stops.ptr[seen + 2]).yaw, degrees(-10));
    stops.release();
    loadAround(view);
    view.step();
}
