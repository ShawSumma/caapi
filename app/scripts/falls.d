module app.scripts.falls;

import app.script : Script, degrees;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.tests : apartOn, dive, solidCellsAt;
import base.maybe : Maybe;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.climate : reliefBound;
import common.worldgen.climatehere : loadedClimateHere;
import common.worldgen.horospheres : BOTTOM_GAP, BOTTOM_SWING, ROOT, bottomOf, edgeOf;
import core.stdc.math : fabs;
import geometry.lorentz : Point;
import plugins.crafting.inventory : Inventory;
import walk = app.scripts.walk;

enum string ABYSS_RIG = "abyss";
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
    world.structure(ABYSS_RIG);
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

void fallsSky(string name)(ref Script world) {
    world.structure(name);
    walk.spawn(world);
    dive(world, SKY_GROUND_EDGES);
    uint solid = solidCellsAt(world, world.game.characterState.position);
    world.claim(Topic.falls, "The abstract worlds' floors are not sheets over nothing: an edge under the floor there is rock.", solid > 0, Measure.of("world", name), Measure.of("solid cells an edge under the floor", solid));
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
