module check.falls;

import core.stdc.math : fabs;
import base.maybe : Maybe;
import check.claims : Measure, Topic, claim;
import check.scenes : abyssWorld;
import check.script : Script;
import walk = check.walk : apartOn, dive, solidCellsAt;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.climate : reliefBound;
import common.worldgen.climatehere : ensurePlaneHeight, ensureUndersideAt, loadedClimateHere;
import common.worldgen.horospheres : BOTTOM_GAP, BOTTOM_SWING, ROOT, bottomOf, edgeOf;
import common.worldgen.world : World;
import base.array : Array;
import geometry.lorentz : Point;
import plugins.controls.keys : Key;
import plugins.crafting.inventory : Inventory;
import plugins.skies.plugin : addSkiesWorlds;

enum float DIVE_EDGES = 1.5f;
enum float PAST_BOTTOM_EDGES = 1.5f;
enum double MOST_FALL_SECONDS = 10;
enum float LANDED_SLACK = 0.3f;

float bottomHere(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Position at = world.game.characterState.position;
    uint slot = graph.slotOf(at.node).value;
    return bottomOf(graph.horospheres.crustOf(ROOT), (*graph).loadedClimateHere(slot, at.local * Point!float.origin()).over(graph.horospheres.dressOf(ROOT)));
}

double fallUntilLanded(ref Script world) {
    world.mode(MovementMode.walk);
    world.step();
    double fallen = 0;
    while (!world.isFailed && !world.isOnGround() && fallen < MOST_FALL_SECONDS) {
        world.step();
        fallen += world.timestep.value;
    }
    return fallen;
}

void fallsBottom(ref Script world) {
    world.scene(abyssWorld());
    walk.spawn(world);
    Inventory before = world.game.inventory;
    Position spawned = world.game.characterState.position;
    dive(world, DIVE_EDGES);
    float start = world.altitude().value;
    double fallen = fallUntilLanded(world);
    float landed = world.altitude().value;
    float bottom = bottomHere(world);
    float away = apartOn(world, world.game.characterState.position, spawned);
    world.claim(Topic.falls, "A world's ground does not hang over nothing: a body let go in the open under the crust falls, lands on rock where the world's bottom is, and keeps everything it held.", world.isOnGround() && landed < start && fabs(-landed - bottom) < LANDED_SLACK && world.game.inventory == before, Measure.of("let go this far under the ground", -start), Measure.of("landed this far under it", -landed), Measure.of("the bottom", bottom), Measure.of("seconds falling", fallen), Measure.of("landed this far from spawn", away));
}

enum float SKY_GROUND_EDGES = 1;

enum Sky : uint {
    terraces,
    garden,
    trellis,
}

void enterSky(ref Script world, Sky sky) {
    Array!World skies;
    skies.addSkiesWorlds(&world.content.places.skies);
    World chosen = skies.ptr[sky];
    skies.release();
    world.scene(chosen);
}

void fallsSky(Sky sky)(ref Script world) {
    enterSky(world, sky);
    walk.spawn(world);
    dive(world, SKY_GROUND_EDGES);
    uint solid = solidCellsAt(world, world.game.characterState.position);
    world.claim(Topic.falls, "The abstract worlds' floors are not sheets over nothing: an edge under the floor there is rock.", solid > 0, Measure.of("world", world.built.title), Measure.of("solid cells an edge under the floor", solid));
}

enum double WORLDS_FALL_SECONDS = 120;
enum float WORLDS_DIVE_EDGES = 0.5f;

void fallsWorlds(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Inventory before = world.game.inventory;
    Graph* graph = &world.game.world.graph;
    Position here = world.game.characterState.position;
    float under = graph.view.ensurePlaneHeight(ROOT, here) + graph.view.ensureUndersideAt(ROOT, here) + WORLDS_DIVE_EDGES * graph.view.edgeOf();
    world.mode(MovementMode.noclip);
    world.press(under / walk.NOCLIP_SPEED, Key.sink);
    float start = world.altitude().value;
    world.mode(MovementMode.walk);
    world.step();
    double fallen = 0;
    while (!world.isFailed && !world.isOnGround() && fallen < WORLDS_FALL_SECONDS) {
        world.step();
        fallen += world.timestep.value;
    }
    const(char)[] floor = walk.nameOf(world, walk.lookBelow(world));
    world.claim(Topic.falls, "In Worlds a body let go in the open under the crust below where the world starts comes to rest, on something that hangs there or on the bottom rock, and keeps everything it held.", world.isOnGround() && world.altitude().value < start && world.game.inventory == before, Measure.of("let go this far under the ground", -start), Measure.of("came to rest this far under it", -world.altitude().value), Measure.of("seconds falling", fallen), Measure.of("standing on", floor));
}

void fallsDefault(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Maybe!float abyss = world.game.world.graph.horospheres.abyssOf(ROOT);
    world.check(abyss.exists, "the default world names no bottom under its root");
    if (!world.isFailed) {
        float edge = world.game.world.graph.view.edgeOf();
        float depth = (abyss.value + BOTTOM_GAP + BOTTOM_SWING * reliefBound(world.game.loaded.palette)) / edge + PAST_BOTTOM_EDGES;
        dive(world, depth);
        uint solid = solidCellsAt(world, world.game.characterState.position);
        world.claim(Topic.falls, "The open under the default world's crust is bounded below: past its deepest bottom the world is solid rock again.", solid > 0, Measure.of("bottom (edges down)", abyss.value / edge), Measure.of("placed this many edges below the ground", depth), Measure.of("solid cells where the body is", solid));
    }
}
