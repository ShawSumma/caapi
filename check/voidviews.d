module check.voidviews;

import base.array : Array;
import base.maybe : Maybe;
import base.numbers : PI;
import base.units : Length;
import check.aiming : aimAt, viewColumn;
import check.cavewalks : CaveCell, cellFloor;
import climb = check.climb;
import check.grounds : ensureMaze, liftedAlong;
import check.looking : facePitched, isSeenAround;
import check.manyhead : Tip, cutAt, forkableTip, growingOf, nearestManyhead;
import check.script : Script, degrees;
import check.strands : LEAST_CUT_STRAND, REGROW_SLACK, Strand, Wanted, breakCell, cellOf, columnOf, fruitCellOf, gatherCrustStrands, isStrandMaterial, placementAt, soughtStrand, underCrust, underStrands;
import check.trunks : Trunk, findTrunks;
import check.voidsites : Section, seedUnderSpawn;
import walk = check.walk : noclip;
import check.ways : GraphWalker, STAND, Searched, Square, Vine, besideVine, crossingNear, findWays, generateAround, landNear, standOn, standing;
import check.wilds : WILD_STEP, amongWild, busiestNear;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.material : Material;
import common.node : ChunkId;
import common.position : Position;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : HorosphereId;
import common.worldgen.structure : SiteFrame, forwarded, moveToLevel;
import plugins.controls.keys : Key;
import plugins.lattice.storeys : isWalkway;
import plugins.pharmacology.bodies : BodyAt, Branched, bodyAtOf;
import plugins.pharmacology.breeding : budOf;
import plugins.pharmacology.cycles : WildChunk, lifeTimeOf;
import plugins.pharmacology.living : GROWN_SECONDS, blockPosition;
import plugins.pharmacology.state : pharma, pharmacy;

enum Regrowth : ubyte {
    cut,
    regrown,
}

double regrowingSeconds(Regrowth regrowth, double growing) {
    final switch (regrowth) {
        case Regrowth.cut:
            return 0;
        case Regrowth.regrown:
            return growing + REGROW_SLACK;
    }
}

enum float CRUST_VIEW_BELOW = 1;
enum double CRUST_VIEW_PITCH = -89;

void crustView(ref Script view) {
    underStrands(view);
    Array!Strand found;
    gatherCrustStrands(view, found);
    view.check(found.length > 0, "no crust strand hangs near the body under the crust");
    if (!view.isFailed) {
        view.game.placeAt(blockPosition(view.game, found.ptr[0].chunk, found.ptr[0].cell), Length(0));
        noclip(view, CRUST_VIEW_BELOW, Key.sink);
        view.look(degrees(0), degrees(CRUST_VIEW_PITCH));
        view.wait(WILD_STEP.value * 2, WILD_STEP);
    }
    found.release();
    view.step();
}

enum float STRAND_VIEW_BACK = 0.5f;
enum double STRAND_VIEW_TILT = 12;

void strandCells(ref Script view, ref const Strand strand, ref Array!Placement cells) {
    columnOf(view, placementAt(view, strand.chunk, strand.cell), strand.plant.shape.cells, cells);
}

Position middleOf(ref Script view, Placement at) {
    return blockPosition(view.game, at.chunk, cellOf(view, at));
}

void strandView(Regrowth regrowth)(ref Script view) {
    underCrust(view);
    Maybe!Strand strand = soughtStrand(view, Wanted.lengthy);
    view.check(strand.exists, "no whole crust strand of %u cells or more hangs near the body", LEAST_CUT_STRAND);
    if (!view.isFailed) {
        Array!Placement cells;
        strandCells(view, strand.value, cells);
        size_t cut = cells.length / 2;
        breakCell(view, cells.ptr[cut]);
        view.wait(regrowingSeconds(regrowth, GROWN_SECONDS.value / strand.value.pace), WILD_STEP);
        view.check(isSeenAround!isStrandMaterial(view, middleOf(view, cells.ptr[cut - 1]), STRAND_VIEW_BACK), "no side of the crust strand has open air from which it is seen");
        view.look(degrees(0), degrees(STRAND_VIEW_TILT));
        cells.release();
    }
    view.step();
}

void fruitView(float back)(ref Script view) {
    underCrust(view);
    Maybe!Strand strand = soughtStrand(view, Wanted.fruiting);
    view.check(strand.exists, "no whole crust strand bearing fruit hangs near the body");
    if (!view.isFailed) {
        Array!Placement cells;
        strandCells(view, strand.value, cells);
        view.check(isSeenAround!isStrandMaterial(view, middleOf(view, fruitCellOf(view, cells)), back), "no side of the fruiting strand has open air from which its fruit is seen");
        cells.release();
    }
    view.step();
}

enum int VIEW_STALK_CELL = 2;
enum uint VIEW_TURNS = 8;
enum double VIEW_YAW = 120;
enum double VIEW_RISE = -25;
enum float VIEW_BACK = 0.4f;

bool isOrganismSeen(ref Script view, ref const Branched organism) {
    Maybe!Material seen = view.targetMaterial();
    return seen.exists && (seen.value == organism.species || seen.value == view.game.pharmacy.habits.budOf(organism.species));
}

void turnRound(ref Script view, Position centre, uint turn) {
    view.game.placeAt(centre, Length(0));
    view.look(degrees(VIEW_YAW + turn * 360.0 / VIEW_TURNS), degrees(VIEW_RISE));
    noclip(view, VIEW_BACK, Key.back);
    view.look(degrees(0), degrees(-VIEW_RISE));
    facePitched(view, centre);
    view.step();
}

void lookAtManyhead(ref Script view, ref const Branched organism) {
    Maybe!BodyAt stalk = bodyAtOf(organism, view.game.world.graph.layout.dimension, [VIEW_STALK_CELL, 0, 0]);
    view.check(stalk.exists, "the manyhead's stalk lies outside the chunks around its root");
    if (stalk.exists) {
        Position centre = blockPosition(view.game, stalk.value.chunk, stalk.value.cell);
        view.mode(MovementMode.noclip);
        turnRound(view, centre, 0);
        uint turn = 1;
        while (turn < VIEW_TURNS && !isOrganismSeen(view, organism)) {
            turnRound(view, centre, turn);
            turn += 1;
        }
        view.check(isOrganismSeen(view, organism), "the manyhead is hidden from every side %.2f away", VIEW_BACK);
    }
}

void manyheadView(ref Script view) {
    view.defaultWorld();
    Maybe!Branched organism = nearestManyhead(view);
    if (organism.exists) {
        lookAtManyhead(view, organism.value);
    }
    view.step();
}

void manyheadCutView(Regrowth regrowth)(ref Script view) {
    view.defaultWorld();
    Maybe!Branched found = nearestManyhead(view);
    if (found.exists) {
        Maybe!Tip tip = forkableTip(view, found.value);
        view.check(tip.exists, "the manyhead has no bud on a limb that may fork");
        if (tip.exists) {
            cutAt(view, tip.value.at, view.game.inventory);
            view.wait(regrowingSeconds(regrowth, growingOf(found.value)), WILD_STEP);
            lookAtManyhead(view, found.value);
        }
    }
    view.step();
}

enum float PATCH_LIFT_BLOCKS = 5;
enum double HALF_LIFE = 0.5;
enum double PATCH_PITCH = 65;

void patchView(double lives)(ref Script view) {
    amongWild(view);
    if (!view.isFailed) {
        ChunkId chunk = busiestNear(view);
        WildChunk* wild = pharma(view.game).wilds.find(chunk);
        view.game.placeAt(blockPosition(view.game, chunk, wild.plants.ptr[0].cell), Length(PATCH_LIFT_BLOCKS * view.game.blockLength().value));
        view.look(degrees(0), degrees(PATCH_PITCH));
        view.wait(lives * view.game.pharmacy.habits.lifeTimeOf(wild.plants.ptr[0].species).value, WILD_STEP);
    }
    view.step();
}

void mazeOutside(float away, float rise, double pitch)(ref Script view) {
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

enum double ALONG_PITCH = 8;

void faceWay(ref Script view, SiteFrame crossing) {
    GraphWalker walker = GraphWalker.make(view);
    foreach (edge; walker.edgesAt(crossing)) {
        if (isWalkway(walker, edge)) {
            view.look(climb.waypointTo(view, walk.ensureVertex(view.game.world.graph, walker.onwardOf(edge))).yaw, degrees(0));
        }
    }
    walker.release();
    view.look(degrees(0), degrees(ALONG_PITCH));
}

void wayAlongView(ref Script view) {
    view.defaultWorld();
    Graph* graph = &view.game.world.graph;
    Maybe!SiteFrame seed = seedUnderSpawn(*graph, Section.structured);
    view.check(seed.exists, "no vertex under a ground vertex near spawn lies in the open void");
    if (seed.exists) {
        Maybe!SiteFrame crossing = crossingNear(view, seed.value);
        view.check(crossing.exists, "no crossing of the ways lies near spawn");
        if (crossing.exists) {
            generateAround(view, crossing.value);
            Maybe!CaveCell start = landNear(view, crossing.value);
            view.check(start.exists, "no land lies where the ways cross");
            if (start.exists) {
                Position floor = (*graph).cellFloor(start.value);
                standOn(view, liftedAlong(view, floor, (*graph).ensureGravityAt(floor).up, STAND * view.game.blockLength().value));
                faceWay(view, crossing.value);
            }
        }
    }
    view.step();
}

enum int VINE_LOOK_BACK = 3;
enum int VINE_LOOK_UP = 8;
enum double VINE_PITCH = -35;

void wayVineView(ref Script view) {
    view.defaultWorld();
    Searched found = findWays(view);
    view.check(found.vine.exists, "no vine climbs from a vertex's landing to the landing above among %zu vertices of the open void nearest spawn", found.searched);
    if (!view.isFailed) {
        Vine vine = found.vine.value;
        Square stand = besideVine(vine.at, VINE_LOOK_BACK);
        standOn(view, standing(view, vine.up, stand.x + 0.5f, stand.y + 0.5f, 0));
        view.look(climb.waypointTo(view, standing(view, vine.up, vine.at.x + 0.5f, vine.at.y + 0.5f, VINE_LOOK_UP)).yaw, degrees(VINE_PITCH));
    }
    view.step();
}

enum TrunkSight : ubyte {
    mouth,
    landing,
    crust,
}

enum float MOUTH_SEEN_X = 14;
enum float MOUTH_SEEN_Y = 8;
enum float MOUTH_SEEN_OVER = 10;
enum double MOUTH_SEEN_PITCH = 40;
enum float LANDING_SEEN_X = 10;
enum float LANDING_SEEN_Y = 6;
enum float LANDING_SEEN_Z = 4;
enum float CRUST_SEEN_ACROSS = 9;
enum float CRUST_SEEN_Z = 6;
enum double CRUST_SEEN_PITCH = -45;

SiteFrame underTrunk(ref Script view, ref const Trunk trunk, int edges) {
    return view.game.world.graph.view.moveToLevel(forwarded(trunk.up, -(trunk.top + edges)), 0);
}

void lookAtTrunk(ref Script view, ref const Trunk trunk, TrunkSight sight) {
    final switch (sight) {
        case TrunkSight.mouth:
            viewColumn(view, trunk.up, MOUTH_SEEN_X, MOUTH_SEEN_Y, trunk.ground + MOUTH_SEEN_OVER, 0, 0, trunk.ground);
            view.look(degrees(0), degrees(MOUTH_SEEN_PITCH));
            break;
        case TrunkSight.landing:
            viewColumn(view, underTrunk(view, trunk, 1), LANDING_SEEN_X, LANDING_SEEN_Y, LANDING_SEEN_Z, 0, 0, LANDING_SEEN_Z);
            break;
        case TrunkSight.crust:
            viewColumn(view, underTrunk(view, trunk, 2), CRUST_SEEN_ACROSS, CRUST_SEEN_ACROSS, CRUST_SEEN_Z, 0, 0, CRUST_SEEN_Z);
            view.look(degrees(0), degrees(CRUST_SEEN_PITCH));
            break;
    }
    view.step();
}

void trunkView(TrunkSight sight)(ref Script view) {
    view.defaultWorld();
    Array!Trunk trunks;
    findTrunks(view.game.world.graph, 1, trunks);
    view.check(trunks.length == 1, "no well near spawn reaches the void");
    if (trunks.length == 1) {
        lookAtTrunk(view, trunks.ptr[0], sight);
    }
    trunks.release();
}
