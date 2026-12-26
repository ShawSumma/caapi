module app.scripts.areatrees;

import core.stdc.math : cos, floor, sin;
import app.script : Script;
import app.scripts.areapaths : CHECK_MICROSECONDS, Cost, areaOf, costAt, pathAt, pathOf, shown;
import app.scripts.claims : Measure, Topic, claim;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import base.numbers : PI;
import base.units : Length;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.horospheres : HorosphereRef, ensureHorospheresAt;
import common.worldgen.measure : ensureSegmentSite;
import common.worldgen.structure : SiteFrame;
import contract.tags : KindTag, tagNamed;
import plugins.game.areas : AreaPath;
import plugins.game.game : Game;
import plugins.game.hud : LINE_CAPACITY;

enum string GREAT_TREE_AREA = "grounds:great-tree-area";
enum string GREAT_TREE_SIGHT = "Great tree";
enum string DECK_AREA = "arbor:deck-area";
enum string STAIR_AREA = "arbor:stair-area";
enum uint TREE_GROUND = tagNamed("grounds:tree");
enum string BARK = "base:oak-log";
enum int LIMB_LOWEST = 11;
enum int LIMB_HIGHEST = 72;
enum int LIMB_NEAREST = 6;
enum int LIMB_FARTHEST = 9;
enum uint LIMB_TURNS = 16;
enum float BESIDE_TRUNK = 11.5f;
enum float BESIDE_OVER = 1.5f;
enum float AWAY_FROM_TRUNK = 40;
enum float AWAY_OVER = 20;

struct TreeColumn {
    SiteFrame base;
    int ground;
}

Maybe!TreeColumn treeNear(ref Script world, Position at) {
    Graph* graph = &world.game.world.graph;
    uint slot = graph.slotOf(at.node).value;
    Maybe!TreeColumn found;
    size_t count = graph.view.ensureHorospheresAt(slot).length;
    foreach (index; 0 .. count) {
        HorosphereRef near = graph.view.ensureHorospheresAt(slot)[index];
        if (!found.exists && graph.horospheres.tagOf(near.horosphere) == KindTag.of(TREE_GROUND) && graph.horospheres.isUpright(near.horosphere)) {
            found = Maybe!TreeColumn.of(TreeColumn(graph.view.ensureSegmentSite(near.horosphere, 0), graph.horospheres.horosphere(near.horosphere).ground));
        }
    }
    return found;
}

Maybe!Position limbBark(ref Script world, TreeColumn tree) {
    Maybe!Position found;
    int z = tree.ground + LIMB_LOWEST;
    while (!found.exists && z <= tree.ground + LIMB_HIGHEST) {
        world.game.generateWithin(walk.cellPosition(world, tree.base, 0, 0, z), Length(LIMB_FARTHEST * world.game.blockLength().value));
        uint turn = 0;
        while (!found.exists && turn < LIMB_TURNS) {
            double angle = turn * 2 * PI / LIMB_TURNS;
            int reach = LIMB_NEAREST;
            while (!found.exists && reach <= LIMB_FARTHEST) {
                Position cell = walk.cellPosition(world, tree.base, cast(int) floor(reach * cos(angle)), cast(int) floor(reach * sin(angle)), z);
                if (walk.isMaterial(world, walk.generatedAt(world, cell), BARK)) {
                    found = Maybe!Position.of(cell);
                }
                reach += 1;
            }
            turn += 1;
        }
        z += 1;
    }
    return found;
}

bool isInGreatTree(ref const Game game, ref const AreaPath path) {
    return path.count > 0 && path.areas[0] == areaOf(game, GREAT_TREE_AREA).value;
}

void greatTree(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    walk.goToSight(world, GREAT_TREE_SIGHT);
    Maybe!TreeColumn tree = treeNear(world, world.game.characterState.position);
    world.check(tree.exists, "no great tree stands where the sight of one leads");
    Maybe!Position limb;
    if (!world.isFailed) {
        limb = limbBark(world, tree.value);
        world.check(limb.exists, "no bark lies %d to %d cells off the great tree's axis between %d and %d cells over its ground", LIMB_NEAREST, LIMB_FARTHEST, LIMB_LOWEST, LIMB_HIGHEST);
    }
    if (!world.isFailed) {
        AreaPath spawned = pathAt(world, world.game.characterState.position);
        AreaPath inside = pathAt(world, limb.value);
        AreaPath beside = pathAt(world, walk.columnPosition(world, tree.value.base, BESIDE_TRUNK, 0.5f, tree.value.ground + BESIDE_OVER));
        AreaPath away = pathAt(world, walk.columnPosition(world, tree.value.base, AWAY_FROM_TRUNK, 0.5f, tree.value.ground + AWAY_OVER));
        char[LINE_CAPACITY] insideShown;
        char[LINE_CAPACITY] besideShown;
        char[LINE_CAPACITY] awayShown;
        char[LINE_CAPACITY] spawnShown;
        world.claim(Topic.navigation, "A great tree of Worlds is a place of its own: on the bark of one of its limbs the area is great tree, or great tree, treetop among its crown; on the ground beside its trunk and forty cells off its axis the area names no great tree.", isInGreatTree(world.game, inside) && !isInGreatTree(world.game, beside) && !isInGreatTree(world.game, away) && !isInGreatTree(world.game, spawned), Measure.of("on a limb", shown(world.game, inside, insideShown[])), Measure.of("beside the trunk", shown(world.game, beside, besideShown[])), Measure.of("forty cells off its axis", shown(world.game, away, awayShown[])), Measure.of("where the sight leads", shown(world.game, spawned, spawnShown[])));
        Cost cost = costAt(world, limb.value);
        world.claim(Topic.navigation, "Telling that the body is in the great tree costs a few microseconds a call once the tree's plan is known: on a limb of a great tree of Worlds, the least of five rounds of forty calls.", cost.place < CHECK_MICROSECONDS, Measure.of("microseconds a call", cost.place), Measure.of("places deep", cost.depth));
    }
}

void arborTree(ref Script world) {
    world.structure("arbor");
    size_t stops = world.game.world.graph.structures.blueprint.route.length;
    world.check(stops > 1, "the arbor has no route up its stair");
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.enterRoute(1);
        AreaPath foot = pathAt(world, world.game.characterState.position);
        uint stair = 0;
        uint deck = 0;
        uint other = 0;
        char[LINE_CAPACITY] otherShown = 0;
        size_t otherLength = 0;
        foreach (stop; 2 .. stops + 1) {
            world.enterRoute(stop);
            AreaPath here = pathAt(world, world.game.characterState.position);
            if (here == pathOf(world.game, GREAT_TREE_AREA, STAIR_AREA)) {
                stair += 1;
            } else if (here == pathOf(world.game, GREAT_TREE_AREA, DECK_AREA)) {
                deck += 1;
            } else {
                other += 1;
                if (otherLength == 0) {
                    otherLength = shown(world.game, here, otherShown[]).length;
                }
            }
        }
        char[LINE_CAPACITY] footShown;
        world.claim(Topic.navigation, "The arbor's climbed tree is a place: at every stop of its route up the stair round its trunk the area is great tree, tree stairs, or great tree, tree deck where the stair comes out on a deck; at the route's first stop, on the ground beside the trunk, it names no great tree.", !isInGreatTree(world.game, foot) && stair > 0 && other == 0, Measure.of("at the foot", shown(world.game, foot, footShown[])), Measure.of("stops on the stair", stair), Measure.of("stops on a deck", deck), Measure.of("stops named otherwise", other), Measure.of("first named otherwise", otherShown[0 .. otherLength]));
    }
}
