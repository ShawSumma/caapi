module check.greattrees;

import check.areatrees : TreeColumn, treeNear;
import check.claims : Measure, Topic, claim;
import check.going : goTo;
import check.library : CATALOG_LIFT, ENDLESS_SPOTS;
import check.script : Script, degrees;
import walk = check.walk;
import base.maybe : Maybe;
import base.units : Length;
import common.character.controller : MovementMode;
import common.material : Material;
import common.position : Position;
import plugins.arbor.plugin : arborScene;
import plugins.game.screens : isAddedShown;
import plugins.grounds.tags : TREE;
import plugins.pharmacology.bench : mutationOddsAt;
import plugins.pharmacology.panels : buildBench;

enum float ARBOR_DECK_UP = 3.2f;
enum uint ARBOR_RINGS = 3;

float oddsHere(ref Script world) {
    return world.game.mutationOddsAt(world.game.characterState.position).value;
}

void structureArborBench(ref Script world) {
    world.scene(arborScene(&world.content.places.arbor));
    world.step();
    float below = oddsHere(world);
    world.mode(MovementMode.noclip);
    world.enterStructure(Length(ARBOR_DECK_UP));
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, world.content.laid.labs.bench, ARBOR_RINGS);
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

enum int TRUNK_LOOKED_CELLS = 72;
enum uint ALWAYS_TRUNK = 2;

void structureArborTop(ref Script world) {
    world.scene(arborScene(&world.content.places.arbor));
    world.mode(MovementMode.noclip);
    Material[2] grown = [world.base.oakLog, world.base.oakLeaves];
    uint present = 0;
    bool ended = false;
    bool returned = false;
    foreach (height; ENDLESS_SPOTS) {
        world.enterStructure(Length(height));
        world.step();
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        bool tree = walk.isAnyOf(world.targetMaterial(), grown[]);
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
