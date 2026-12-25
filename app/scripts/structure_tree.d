module app.scripts.structure_tree;

import app.script : Script, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.structure_library : CATALOG_LIFT, ENDLESS_SPOTS;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import base.units : Length;
import common.character.controller : MovementMode;
import common.position : Position;
import plugins.game.keys : Key;
import plugins.game.screens : isAddedShown;
import plugins.pharmacology.bench : mutationOddsAt;
import plugins.pharmacology.panels : buildBench;

enum float ARBOR_DECK_UP = 3.2f;
enum uint ARBOR_RINGS = 3;

float oddsHere(ref Script world) {
    return world.game.mutationOddsAt(world.game.characterState.position).value;
}

void structureArborBench(ref Script world) {
    world.structure("arbor");
    world.step();
    float below = oddsHere(world);
    world.mode(MovementMode.noclip);
    world.enterStructure(Length(ARBOR_DECK_UP));
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, world.game.materialNamed("pharmacology:bench"), ARBOR_RINGS);
    world.check(found.exists, "no bench lies within %u hops of the arbor's axis %.1f up", ARBOR_RINGS, ARBOR_DECK_UP);
    if (!world.isFailed) {
        world.game.placeAt(found.value, Length(CATALOG_LIFT));
        float up = world.altitude().value;
        float aloft = oddsHere(world);
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.interact();
        world.step();
        world.claim(Topic.structures, "The arbor's decks hold a breeding bench: the nearest one to a deck stands high over the ground and opens where it stands.", isAddedShown(world.game, &buildBench) && up > ARBOR_DECK_UP / 2, Measure.of("searched from this far up the axis", ARBOR_DECK_UP), Measure.of("bench this far over the ground", up), Measure.of("mutation odds at the bench", aloft), Measure.of("at the foot of the tree", below));
    }
}

enum float TOP_ALTITUDE = 3.2f;
enum float TRUNK_CLIMB = 0.1f;
enum float NUDGE = 0.01f;
enum uint MOST_NUDGES = 200;

immutable string[2] TREE_MATERIALS = ["base:oak-wood", "base:oak-leaves"];

void approachBark(ref Script world) {
    uint nudges = 0;
    while (!world.isFailed && !walk.isOneOf(world, world.targetMaterial(), TREE_MATERIALS[]) && nudges < MOST_NUDGES) {
        world.press(NUDGE / walk.NOCLIP_SPEED, Key.forward);
        nudges += 1;
    }
    const(char)[] facing = walk.nameOf(world, world.targetMaterial());
    world.check(walk.isOneOf(world, world.targetMaterial(), TREE_MATERIALS[]), "no tree ahead at altitude %.3f, facing %.*s", world.altitude().value, cast(int) facing.length, facing.ptr);
}

enum uint ALWAYS_TRUNK = 2;

void structureArborTop(ref Script world) {
    world.structure("arbor");
    world.mode(MovementMode.noclip);
    uint present = 0;
    bool ended = false;
    bool returned = false;
    foreach (height; ENDLESS_SPOTS) {
        world.enterStructure(Length(height));
        world.step();
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        bool tree = walk.isOneOf(world, world.targetMaterial(), TREE_MATERIALS[]);
        if (tree && ended) {
            returned = true;
        } else if (tree) {
            present += 1;
        } else {
            ended = true;
        }
        world.look(degrees(0), degrees(-walk.STRAIGHT_DOWN_DEGREES));
    }
    world.claim(Topic.structures, "The arbor's tree either goes on without end or ends: looking down the line of its trunk from heights up to forty units, there is trunk or leaves at every height below where it ends and none above.", present >= ALWAYS_TRUNK && !returned, Measure.of("heights tried", ENDLESS_SPOTS.length), Measure.of("heights with trunk or leaves", present), Measure.of("ends", ended));
}

void structureTreetrunk(ref Script world) {
    world.defaultWorld();
    world.mode(MovementMode.noclip);
    approachBark(world);
    while (!world.isFailed && world.altitude().value < TOP_ALTITUDE) {
        world.press(TRUNK_CLIMB / walk.NOCLIP_SPEED, Key.jump);
        approachBark(world);
    }
    world.claim(Topic.structures, "A tree near the start of Worlds holds its trunk all the way up: rising beside it, bark or leaves are in reach at every step to more than three units up.", !world.isFailed, Measure.of("risen to", world.altitude().value));
}
