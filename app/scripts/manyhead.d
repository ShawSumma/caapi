module app.scripts.manyhead;

import app.script : Script, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.strands : Compared, KEPT_AWAY_UNITS, Snapshot, addChunk, regenerated, relaid, savedAndLoaded;
import app.scripts.caves : faceToward;
import app.scripts.views : noclip;
import app.scripts.walk : ensureVertex;
import app.scripts.wilds : WILD_SETTLE_SECONDS, WILD_STEP;
import app.voidregions : MOST_PLACE_SAMPLES, RegionRule, Regioned, kindNameOf;
import app.voidsites : Sample, sampleVoid, seedUnderSpawn;
import base.array : Array;
import base.clock : nowMilliseconds;
import base.maybe : Maybe;
import base.numbers : RADIANS_PER_DEGREE, higherOf, lowerOf;
import base.units : Length, Time;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.edits : BlockRecord;
import common.graph : Graph;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.worldgen.palette : isGroundForPlant;
import common.worldgen.structure : SiteFrame;
import geometry.honeycomb : Face;
import contract.material : Material;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : itemOf;
import plugins.game.around : BlockSpot, coordsOfBlock;
import plugins.game.clones : Clone, deleteClone, toggleRecording;
import plugins.game.game : RouteWaypoint;
import plugins.game.keys : Key;
import climb = app.scripts.climb;
import plugins.game.tags : Placer;
import plugins.pharmacology.branching : Body, BodyCell, MOST_LIMBS, Tissue, absolute, bodyOf, depthOf, eachCell, endOf, hasChildren, isLaidTip, planOf, stirred, tipsAtBound, tipsAtFirst;
import plugins.pharmacology.breeding : budOf, isBodyOf;
import plugins.pharmacology.bodies : BodyAt, Branched, BranchedCell, bodyAtOf, branchedAt, octantsOf, wildBranchedOf;
import plugins.pharmacology.cycles : WildChunk;
import plugins.pharmacology.life : tendWild;
import plugins.game.records : PLANTED_RECORD;
import plugins.pharmacology.living : GROWN_SECONDS, blockPosition;
import plugins.pharmacology.state : pharma, pharmacy;
import plugins.turtle.turtle : Found, PI;
import core.stdc.math : atan2;

enum string STALK = "base:manyhead";
enum string BUD = "base:manyhead-bud";
enum string ROCKS = "lattice:rocks";
enum uint LEAST_CORE_DISTANCE = 2;
enum uint MOST_BLOCKS_READ = 400;
enum uint OCTANTS = 8;
enum int VIEW_STALK_CELL = 2;
enum uint VIEW_TURNS = 8;

Maybe!ChunkId stalkChunkAround(ref Script world, SiteFrame vertex, Material stalk) {
    Graph* graph = &world.game.world.graph;
    world.game.generateWithin((*graph).ensureVertex(vertex), world.game.blockLength());
    Face[3] sides = [vertex.xSide, vertex.ySide, vertex.zSide()];
    Maybe!ChunkId found;
    foreach (octant; 0 .. OCTANTS) {
        uint node = vertex.node;
        foreach (axis; 0 .. 3) {
            if (((octant >> axis) & 1) != 0) {
                node = graph.view.ensureNeighborSlot(node, sides[axis]);
            }
        }
        const(Chunk)* chunk = graph.chunks.at(ChunkSlot(node, vertex.corner));
        if (!found.exists && chunk.state == ChunkState.populated && !chunk.voxels.isUniform()) {
            foreach (material; chunk.voxels.cells(graph.layout.dimension)) {
                if (!found.exists && material == stalk) {
                    found = Maybe!ChunkId.of(ChunkId(graph.idAt(node), vertex.corner));
                }
            }
        }
    }
    return found;
}

Maybe!ChunkId nearestStalkChunk(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Maybe!SiteFrame first = seedUnderSpawn(*graph);
    world.check(first.exists, "no vertex under a ground vertex near spawn lies in the open void");
    Maybe!ChunkId found;
    if (first.exists) {
        Array!Sample samples;
        sampleVoid(*graph, first.value, MOST_PLACE_SAMPLES, samples);
        RegionRule rule = RegionRule.make(world.game.loaded);
        Material stalk = world.game.materialNamed(STALK);
        size_t index = 0;
        uint read = 0;
        while (!found.exists && index < samples.length && read < MOST_BLOCKS_READ) {
            Sample sample = samples.ptr[index];
            Regioned region = rule.regionOf(*graph, sample.at, sample.vertex);
            if (region.kind < rule.weights.kinds.count && kindNameOf(&rule.api, region.kind, rule.weights.kinds.count) == ROCKS && region.distance <= LEAST_CORE_DISTANCE) {
                found = stalkChunkAround(world, sample.up, stalk);
                read += 1;
            }
            index += 1;
        }
        rule.release();
        samples.release();
        world.check(found.exists, "no manyhead stands on a boulder in the cores of the rocks places among the %zu vertices of the open void nearest spawn (%u blocks read)", samples.length, read);
    }
    return found;
}

Maybe!Branched nearestManyhead(ref Script world) {
    Maybe!ChunkId chunk = nearestStalkChunk(world);
    Maybe!Branched found;
    if (chunk.exists) {
        Graph* graph = &world.game.world.graph;
        ubyte dimension = graph.layout.dimension;
        world.mode(MovementMode.noclip);
        world.game.placeAt(blockPosition(world.game, chunk.value, cast(uint) cellIndex(dimension, dimension / 2, dimension / 2, dimension / 2)), Length(0));
        world.wait(WILD_SETTLE_SECONDS, WILD_STEP);
        relaid(world);
        foreach (home; octantsOf(world.game, chunk.value).chunks) {
            WildChunk* wild = null;
            if (home.exists) {
                wild = pharma(world.game).wilds.find(home.value);
            }
            if (!found.exists && wild !is null && wild.branched.length > 0) {
                found = Maybe!Branched.of(wildBranchedOf(world.game, home.value, *wild, wild.branched.ptr[0]));
            }
        }
        world.check(found.exists, "the life layer took no manyhead from the chunks around the one where its stalk stands");
    }
    return found;
}

Position stalkCellOf(ref Script world, ref const Branched organism, int above) {
    Maybe!BodyAt at = bodyAtOf(organism, world.game.world.graph.layout.dimension, [above, 0, 0]);
    world.check(at.exists, "the manyhead's stalk lies outside the chunks around its root");
    if (at.exists) {
        return blockPosition(world.game, at.value.chunk, at.value.cell);
    } else {
        return blockPosition(world.game, organism.chunk, organism.cell);
    }
}

bool isOrganismSeen(ref Script view, ref const Branched organism) {
    Maybe!Material seen = view.targetMaterial();
    return seen.exists && (seen.value == organism.species || seen.value == view.game.pharmacy.habits.budOf(organism.species));
}

void lookAt(ref Script view, ref const Branched organism, double yaw, double rise, float back) {
    Position centre = stalkCellOf(view, organism, VIEW_STALK_CELL);
    view.mode(MovementMode.noclip);
    uint turn = 0;
    Found seen = Found.none;
    while (seen == Found.none && turn < VIEW_TURNS) {
        view.game.placeAt(centre, Length(0));
        view.look(degrees(yaw + turn * 360.0 / VIEW_TURNS), degrees(rise));
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(-rise));
        faceToward(view, centre);
        view.step();
        if (isOrganismSeen(view, organism)) {
            seen = Found.some;
        }
        turn += 1;
    }
    view.check(seen == Found.some, "the manyhead is hidden from every side %.2f away", back);
}

enum uint PLAN_SAMPLES = 4096;
enum int PLAN_SPAN = 32;
enum ulong PLAN_SALT = 0x504C414E;

struct PlanTally {
    uint overlapping;
    uint leastFirst = uint.max;
    uint mostFirst;
    double firstSum = 0;
    uint leastBound = uint.max;
    uint mostBound;
    double boundSum = 0;
    int highest;
    int lowest;
    int widest;
    double heightSum = 0;
    double widthSum = 0;
    uint cells;
    uint girthHits;
    uint lineHits;
    uint siblingHits;
    uint cousinHits;
    uint fanned;
    uint rounded;
    double gapSum = 0;
    double widestGap = 0;
}

enum uint ROOTED_TIPS = 4;

double largestGapOf(ref const Body body) {
    double[MOST_LIMBS] turns = 0;
    uint count = 0;
    foreach (index; 0 .. MOST_LIMBS) {
        if (isLaidTip(body, index)) {
            int[3] end = endOf(body.limbs[index]);
            double turn = atan2(cast(double) end[2], cast(double) end[1]);
            uint at = count;
            while (at > 0 && turns[at - 1] > turn) {
                turns[at] = turns[at - 1];
                at -= 1;
            }
            turns[at] = turn;
            count += 1;
        }
    }
    double largest = turns[0] + 2 * PI - turns[count - 1];
    foreach (index; 1 .. count) {
        largest = higherOf(largest, turns[index] - turns[index - 1]);
    }
    return largest;
}

bool isLimbAbove(uint upper, uint lower) {
    uint at = lower;
    while (at > upper) {
        at = (at - 1) / 2;
    }
    return at == upper;
}

void tallyPlan(ref PlanTally tally, ref const Body body) {
    ubyte[PLAN_SPAN * PLAN_SPAN * PLAN_SPAN] seen = 0;
    uint overlaps = 0;
    int high = 0;
    int wide = 0;
    void visit(BodyCell cell) {
        int[3] at = [cell.at[0] + PLAN_SPAN / 2, cell.at[1] + PLAN_SPAN / 2, cell.at[2] + PLAN_SPAN / 2];
        size_t index = (cast(size_t) at[2] * PLAN_SPAN + at[1]) * PLAN_SPAN + at[0];
        uint mark = cell.limb + 1;
        if (cell.tissue != Tissue.limb) {
            mark = ubyte.max;
        }
        if (seen[index] != 0) {
            overlaps += 1;
            uint other = seen[index] - 1;
            if (mark == ubyte.max || seen[index] == ubyte.max) {
                tally.girthHits += 1;
            } else if (isLimbAbove(other, cell.limb) || isLimbAbove(cell.limb, other)) {
                tally.lineHits += 1;
            } else if ((other - 1) / 2 == (cell.limb - 1) / 2) {
                tally.siblingHits += 1;
            } else {
                tally.cousinHits += 1;
            }
        }
        seen[index] = cast(ubyte) mark;
        tally.cells += 1;
        high = higherOf(high, cell.at[0]);
        tally.lowest = lowerOf(tally.lowest, cell.at[0]);
        wide = higherOf(wide, higherOf(absolute(cell.at[1]), absolute(cell.at[2])));
    }
    eachCell!visit(body);
    if (overlaps > 0) {
        tally.overlapping += 1;
    }
    uint first = tipsAtFirst(body);
    uint bound = tipsAtBound(body);
    if (!(first < ROOTED_TIPS)) {
        double gap = largestGapOf(body);
        tally.fanned += 1;
        tally.gapSum += gap;
        tally.widestGap = higherOf(tally.widestGap, gap);
        if (gap < PI) {
            tally.rounded += 1;
        }
    }
    tally.leastFirst = lowerOf(tally.leastFirst, first);
    tally.mostFirst = higherOf(tally.mostFirst, first);
    tally.firstSum += first;
    tally.leastBound = lowerOf(tally.leastBound, bound);
    tally.mostBound = higherOf(tally.mostBound, bound);
    tally.boundSum += bound;
    tally.highest = higherOf(tally.highest, high);
    tally.widest = higherOf(tally.widest, wide);
    tally.heightSum += high;
    tally.widthSum += wide;
}

void manyheadPlans(ref Script world) {
    PlanTally tally;
    foreach (seed; 0 .. PLAN_SAMPLES) {
        Body body = bodyOf(planOf(stirred(seed, PLAN_SALT)));
        tallyPlan(tally, body);
    }
    double count = PLAN_SAMPLES;
    world.claim(Topic.plants, "A manyhead's body plan forks to more tips than it is laid with, up to a bound set by its own lengths: its limbs shorten by the plan's share at every fork, and a fork whose two limbs would be under a cell and a half long is not made.", tally.boundSum > tally.firstSum && tally.leastFirst > 1, Measure.of("plans", PLAN_SAMPLES), Measure.of("tips laid, least", tally.leastFirst), Measure.of("mean", tally.firstSum / count), Measure.of("most", tally.mostFirst), Measure.of("tips at the bound, least", tally.leastBound), Measure.of("mean", tally.boundSum / count), Measure.of("most", tally.mostBound), Measure.of("cells a plan at the bound, mean", tally.cells / count), Measure.of("highest cell over the root, mean", tally.heightSum / count), Measure.of("most", tally.highest), Measure.of("lowest", tally.lowest), Measure.of("farthest across, mean", tally.widthSum / count), Measure.of("most", tally.widest), Measure.of("plans with limbs crossing", tally.overlapping), Measure.of("cells crossing the girth", tally.girthHits), Measure.of("a limb below it", tally.lineHits), Measure.of("a sibling", tally.siblingHits), Measure.of("another", tally.cousinHits));
    world.claim(Topic.plants, "A manyhead's heads stand round its stalk: its forks turn each pair of limbs a quarter turn from the limb they grow from, so of the plans laid with four buds or more, as every one rooted on a boulder is, nine in ten leave no gap of half a turn between neighbouring buds around the stalk.", tally.fanned > 0 && tally.rounded * 10 >= tally.fanned * 9, Measure.of("plans laid with four buds or more", tally.fanned), Measure.of("of them with every gap under half a turn", tally.rounded), Measure.of("widest gap between neighbouring buds, mean (degrees)", tally.gapSum / higherOf(tally.fanned, 1u) / RADIANS_PER_DEGREE), Measure.of("most", tally.widestGap / RADIANS_PER_DEGREE));
}

enum double REGROW_SLACK = 2;
enum uint TIMED_PASSES = 20;

struct Tip {
    BodyAt at;
    uint limb;
}

Material heldAtBody(ref Script world, BodyAt at) {
    Maybe!Material held = world.game.materialAt(at.chunk, at.cell);
    if (held.exists) {
        return held.value;
    } else {
        return Material.none;
    }
}

bool isSameAt(BodyAt first, BodyAt second) {
    return first.chunk == second.chunk && first.cell == second.cell;
}

bool isListed(ref const Array!BodyAt seen, BodyAt at) {
    size_t index = 0;
    while (index < seen.length && !isSameAt(seen.ptr[index], at)) {
        index += 1;
    }
    return index < seen.length;
}

void tipsOf(ref Script world, ref const Branched organism, ref Array!Tip tips) {
    ubyte dimension = world.game.world.graph.layout.dimension;
    Material bud = world.game.pharmacy.habits.budOf(organism.species);
    Array!BodyAt seen;
    tips.clear();
    void visit(BodyCell cell) {
        Maybe!BodyAt at = bodyAtOf(organism, dimension, cell.at);
        if (at.exists && !isListed(seen, at.value)) {
            seen.append(at.value);
            if (cell.tissue == Tissue.limb && heldAtBody(world, at.value) == bud) {
                tips.append(Tip(at.value, cell.limb));
            }
        }
    }
    eachCell!visit(organism.body);
    seen.release();
}

uint fleshOf(ref Script world, ref const Branched organism) {
    ubyte dimension = world.game.world.graph.layout.dimension;
    Array!BodyAt seen;
    uint flesh = 0;
    void visit(BodyCell cell) {
        Maybe!BodyAt at = bodyAtOf(organism, dimension, cell.at);
        if (at.exists && !isListed(seen, at.value)) {
            seen.append(at.value);
            if (world.game.pharmacy.habits.isBodyOf(organism.species, heldAtBody(world, at.value))) {
                flesh += 1;
            }
        }
    }
    eachCell!visit(organism.body);
    seen.release();
    return flesh;
}

uint boundBudsOf(ref Script world, ref const Branched organism) {
    ubyte dimension = world.game.world.graph.layout.dimension;
    Array!BodyAt seen;
    uint buds = 0;
    void visit(BodyCell cell) {
        Maybe!BodyAt at = bodyAtOf(organism, dimension, cell.at);
        if (at.exists && !isListed(seen, at.value)) {
            seen.append(at.value);
            if (cell.tissue == Tissue.limb && !hasChildren(organism.body, cell.limb) && cell.step == organism.body.limbs[cell.limb].cells - 1) {
                buds += 1;
            }
        }
    }
    eachCell!visit(organism.body);
    seen.release();
    return buds;
}

void cutAt(ref Script world, BodyAt at, ref Inventory into) {
    Material broken = heldAtBody(world, at);
    world.game.world.setVoxel(at.chunk, coordsOfBlock(world.game, BlockSpot(at.chunk, at.cell)), Material.none);
    world.game.collectBroken(into, at.chunk, at.cell, broken);
}

Maybe!BodyAt endAt(ref Script world, ref const Branched organism, uint limb) {
    return bodyAtOf(organism, world.game.world.graph.layout.dimension, endOf(organism.body.limbs[limb]));
}

double growingOf(ref const Branched organism) {
    return GROWN_SECONDS.value / organism.pace;
}

Maybe!Tip forkableTip(ref Script world, ref const Branched organism) {
    Array!Tip tips;
    tipsOf(world, organism, tips);
    size_t index = 0;
    while (index < tips.length && !(hasChildren(organism.body, tips.ptr[index].limb) && endAt(world, organism, 2 * tips.ptr[index].limb + 1).exists && endAt(world, organism, 2 * tips.ptr[index].limb + 2).exists)) {
        index += 1;
    }
    Maybe!Tip found;
    if (index < tips.length) {
        found = Maybe!Tip.of(tips.ptr[index]);
    }
    tips.release();
    return found;
}

uint budsAt(ref Script world, ref const Branched organism, uint limb) {
    uint buds = 0;
    foreach (child; 2 * limb + 1 .. 2 * limb + 3) {
        Maybe!BodyAt end = endAt(world, organism, child);
        if (end.exists && heldAtBody(world, end.value) == world.game.pharmacy.habits.budOf(organism.species)) {
            buds += 1;
        }
    }
    return buds;
}

void tipCut(ref Script world) {
    world.defaultWorld();
    Maybe!Branched found = nearestManyhead(world);
    Maybe!Tip tip;
    if (found.exists) {
        tip = forkableTip(world, found.value);
        world.check(tip.exists, "the manyhead has no bud on a limb that may fork");
    }
    if (!world.isFailed) {
        Branched organism = found.value;
        double began = nowMilliseconds();
        foreach (_; 0 .. TIMED_PASSES) {
            tendWild(world.game, Time(0));
        }
        double pass = (nowMilliseconds() - began) / TIMED_PASSES;
        world.game.inventory.slots[0] = Stack.init;
        world.material(1);
        cutAt(world, tip.value.at, world.game.inventory);
        Stack held = world.game.inventory.slots[0];
        bool gained = !held.isEmpty && held.item == itemOf(world.game.pharmacy.habits.budOf(organism.species)) && held.genes.exists;
        Material left = heldAtBody(world, tip.value.at);
        Time cutAt = world.time();
        double growing = growingOf(organism);
        world.wait(growing / 2, WILD_STEP);
        uint half = budsAt(world, organism, tip.value.limb);
        Maybe!double both;
        while (!both.exists && (world.time() - cutAt).value < growing + REGROW_SLACK) {
            world.step(WILD_STEP);
            if (budsAt(world, organism, tip.value.limb) == 2) {
                both = Maybe!double.of((world.time() - cutAt).value);
            }
        }
        Material where = heldAtBody(world, tip.value.at);
        int depth = depthOf(tip.value.limb);
        world.claim(Topic.plants, "A manyhead's cut bud is harvested and two shorter limbs grow where it was: the bud goes into the inventory with genes, and one growing time after the cut, not half a growing time, the limb has grown back and forked in two, each new limb shorter and ending in a bud.", gained && left == Material.none && half < 2 && both.exists && both.value > growing / 2 && both.value <= growing + REGROW_SLACK && where == organism.species && organism.body.limbs[2 * tip.value.limb + 1].tenths < organism.body.limbs[tip.value.limb].tenths && organism.body.limbs[2 * tip.value.limb + 2].tenths < organism.body.limbs[tip.value.limb].tenths, Measure.of("forks from the root to the cut bud", depth), Measure.of("growing time at the place's pace (seconds)", growing), Measure.of("buds at the new limbs' ends half a growing time after", half), Measure.of("seconds until both stood", secondsOr(both)), Measure.of("cut limb's length (cells)", organism.body.limbs[tip.value.limb].cells), Measure.of("new limbs' lengths", organism.body.limbs[2 * tip.value.limb + 1].cells), Measure.of("and", organism.body.limbs[2 * tip.value.limb + 2].cells), Measure.of("milliseconds of one life pass beside it", pass));
    }
}

double secondsOr(Maybe!double seconds) {
    if (seconds.exists) {
        return seconds.value;
    } else {
        return -1;
    }
}

void cutEveryBud(ref Script world, ref const Branched organism, ref uint forkable) {
    Array!Tip tips;
    tipsOf(world, organism, tips);
    forkable = 0;
    foreach (ref tip; tips.slice()) {
        if (hasChildren(organism.body, tip.limb)) {
            forkable += 1;
        }
        cutAt(world, tip.at, world.game.inventory);
    }
    tips.release();
}

uint budCountOf(ref Script world, ref const Branched organism) {
    Array!Tip tips;
    tipsOf(world, organism, tips);
    uint count = cast(uint) tips.length;
    tips.release();
    return count;
}

void boundCut(ref Script world) {
    world.defaultWorld();
    Maybe!Branched found = nearestManyhead(world);
    if (!world.isFailed) {
        Branched organism = found.value;
        double growing = growingOf(organism);
        uint laid = budCountOf(world, organism);
        uint forkable = 0;
        cutEveryBud(world, organism, forkable);
        world.wait(growing + REGROW_SLACK, WILD_STEP);
        uint first = budCountOf(world, organism);
        uint again = 0;
        cutEveryBud(world, organism, again);
        world.wait(growing + REGROW_SLACK, WILD_STEP);
        uint second = budCountOf(world, organism);
        uint bound = boundBudsOf(world, organism);
        world.claim(Topic.plants, "Cutting a manyhead's buds multiplies them only up to a bound its body sets: every limb shortens at each fork, so once the new limbs would be under a cell and a half long a cut bud grows back as one; after every bud is cut once the buds stand at that bound, and cutting them all again leaves them as many.", laid > 0 && forkable > 0 && first > laid && first == bound && again == 0 && second == bound, Measure.of("buds laid", laid), Measure.of("of them on limbs that may fork", forkable), Measure.of("buds a growing time after cutting every one", first), Measure.of("the bound its body plan sets (leaves of its plan)", bound), Measure.of("buds that could still fork at the second cut", again), Measure.of("buds a growing time after cutting every one again", second), Measure.of("growing time at the place's pace (seconds)", growing));
    }
}

void rootCut(ref Script world) {
    world.defaultWorld();
    Maybe!Branched found = nearestManyhead(world);
    if (!world.isFailed) {
        Branched organism = found.value;
        uint before = fleshOf(world, organism);
        Maybe!BodyAt root = bodyAtOf(organism, world.game.world.graph.layout.dimension, [0, 0, 0]);
        cutAt(world, root.value, world.game.inventory);
        uint after = fleshOf(world, organism);
        world.wait(growingOf(organism) + REGROW_SLACK, WILD_STEP);
        uint later = fleshOf(world, organism);
        world.claim(Topic.plants, "Cutting a manyhead at its root kills all of it: every cell of its body falls at once and none grows back through a growing time.", before > 0 && after == 0 && later == 0, Measure.of("cells of its body before", before), Measure.of("just after the root was cut", after), Measure.of("a growing time later", later));
    }
}

Maybe!Placement plantingSpot(ref Script world, ref const Branched organism, int room) {
    int reach = world.game.world.graph.layout.dimension;
    Maybe!Placement found;
    foreach (above; -reach .. reach) {
        foreach (a; -reach .. reach) {
            foreach (b; -reach .. reach) {
                int[3] at = [above, a, b];
                if (!found.exists && absolute(above) + absolute(a) + absolute(b) >= PLANTED_APART && isGroundUnder(world, organism, at) && isOpenColumn(world, organism, at, room)) {
                    BodyAt spot = bodyCellAt(world, organism, at).value;
                    found = Maybe!Placement.of(Placement(spot.chunk, coordsOfBlock(world.game, BlockSpot(spot.chunk, spot.cell))));
                }
            }
        }
    }
    return found;
}

bool isGroundUnder(ref Script world, ref const Branched organism, int[3] at) {
    Maybe!BodyAt below = bodyCellAt(world, organism, [at[0] - 1, at[1], at[2]]);
    return below.exists && world.game.loaded.palette.isGroundForPlant(organism.species, heldAtBody(world, below.value));
}

bool isOpenColumn(ref Script world, ref const Branched organism, int[3] from, int room) {
    int open = 0;
    while (open < room && isOpenAt(world, organism, [from[0] + open, from[1], from[2]])) {
        open += 1;
    }
    return open == room;
}

void plantedGrows(ref Script world) {
    world.defaultWorld();
    Maybe!Branched found = nearestManyhead(world);
    Maybe!Tip tip;
    Maybe!Placement spot;
    if (found.exists) {
        tip = forkableTip(world, found.value);
        spot = plantingSpot(world, found.value, PLANTED_ROOM);
        world.check(tip.exists && spot.exists, "the manyhead has no bud to cut, or its boulder no open rock to plant on");
    }
    if (!world.isFailed) {
        Branched organism = found.value;
        Material bud = world.game.pharmacy.habits.budOf(organism.species);
        world.game.inventory.slots[0] = Stack.init;
        world.material(1);
        cutAt(world, tip.value.at, world.game.inventory);
        Stack harvested = world.game.inventory.slots[0].front();
        world.game.world.setVoxel(spot.value.chunk, spot.value.coords, bud);
        world.game.settlePlaced(harvested, bud, spot.value, Placer.init);
        uint cell = cast(uint) cellIndex(world.game.world.graph.layout.dimension, spot.value.coords.x, spot.value.coords.y, spot.value.coords.z);
        BlockRecord* record = world.game.world.graph.edits.recordAt(spot.value.chunk, cell);
        bool rooted = record !is null && record.tag == PLANTED_RECORD && heldAtBody(world, BodyAt(spot.value.chunk, cell)) == organism.species && harvested.genes.exists && record.lineage == harvested.genes.value;
        Maybe!BranchedCell planted = branchedAt(world.game, spot.value.chunk, cell, organism.species);
        world.check(planted.exists, "the planted bud did not take root as a manyhead");
        if (!world.isFailed) {
            Branched young = planted.value.organism;
            double growing = growingOf(young);
            world.wait(growing / 2, WILD_STEP);
            uint half = fleshOf(world, young);
            uint halfBuds = budCountOf(world, young);
            world.wait(growing / 2 + REGROW_SLACK, WILD_STEP);
            uint grown = fleshOf(world, young);
            uint buds = budCountOf(world, young);
            Maybe!BodyAt top = endAt(world, young, 0);
            bool tipped = top.exists && heldAtBody(world, top.value) == bud;
            world.claim(Topic.plants, "A manyhead's bud planted on the rock its kind grows on takes root and grows a new small one by the same rules: half a growing time after planting its stalk stands part of its length with no bud, and a growing time after it stands whole with one bud at its tip, its shape drawn from the bud's own genes.", rooted && half > 1 && halfBuds == 0 && grown > half && buds == 1 && tipped, Measure.of("cells half a growing time after planting", half), Measure.of("buds then", halfBuds), Measure.of("cells a growing time after", grown), Measure.of("buds then", buds), Measure.of("its stalk's length from its genes (cells)", young.body.limbs[0].cells), Measure.of("the bound its genes set (buds)", tipsAtBound(young.body)));
        }
    }
}

enum int PLANTED_ROOM = 8;
enum int PLANTED_APART = 6;
enum int STANDING_ROOM = 3;
enum int LEAST_STAND_APART = 1;
enum int MOST_STAND_APART = 5;
enum int MOST_BUD_OVER_FEET = 2;
enum string FLOOR = "base:wood-planks";
enum uint MOST_STANDS = 24;
enum double STAND_SECONDS = 0.5;
enum double CLONE_SECONDS = 2;
enum uint MOST_CLONE_STEPS = 240;

Maybe!BodyAt bodyCellAt(ref Script world, ref const Branched organism, int[3] at) {
    return bodyAtOf(organism, world.game.world.graph.layout.dimension, at);
}

bool isOpenAt(ref Script world, ref const Branched organism, int[3] at) {
    Maybe!BodyAt spot = bodyCellAt(world, organism, at);
    if (!spot.exists) {
        return false;
    } else {
        Maybe!Material held = world.game.materialAt(spot.value.chunk, spot.value.cell);
        return held.exists && held.value == Material.none;
    }
}

bool isPlanCell(ref const Branched organism, int[3] wanted) {
    bool found = false;
    void visit(BodyCell cell) {
        if (cell.at[0] == wanted[0] && cell.at[1] == wanted[1] && cell.at[2] == wanted[2]) {
            found = true;
        }
    }
    eachCell!visit(organism.body);
    return found;
}

bool isStandCandidate(ref Script world, ref const Branched organism, int[3] at) {
    bool open = true;
    foreach (above; 0 .. STANDING_ROOM) {
        open = open && isOpenAt(world, organism, [at[0] + above, at[1], at[2]]);
    }
    Maybe!BodyAt below = bodyCellAt(world, organism, [at[0] - 1, at[1], at[2]]);
    return open && below.exists && !world.game.pharmacy.habits.isBodyOf(organism.species, heldAtBody(world, below.value));
}

void layFloor(ref Script world, ref const Branched organism, int[3] at, ref Array!BodyAt laid) {
    Material floor = world.game.materialNamed(FLOOR);
    foreach (a; -1 .. 2) {
        foreach (b; -1 .. 2) {
            int[3] cell = [at[0] - 1, at[1] + a, at[2] + b];
            if (isOpenAt(world, organism, cell) && !isPlanCell(organism, cell)) {
                BodyAt spot = bodyCellAt(world, organism, cell).value;
                world.game.world.setVoxel(spot.chunk, coordsOfBlock(world.game, BlockSpot(spot.chunk, spot.cell)), floor);
                laid.append(spot);
            }
        }
    }
}

void takeUpFloor(ref Script world, ref Array!BodyAt laid) {
    foreach (ref spot; laid.slice()) {
        world.game.world.setVoxel(spot.chunk, coordsOfBlock(world.game, BlockSpot(spot.chunk, spot.cell)), Material.none);
    }
    laid.clear();
}

bool isFacingFrom(ref Script world, BodyAt at, Position bud, Material wanted) {
    world.mode(MovementMode.walk);
    world.game.placeAt(blockPosition(world.game, at.chunk, at.cell), world.game.bodyExtent() + world.game.character.skin);
    world.wait(STAND_SECONDS);
    RouteWaypoint toward = climb.waypointTo(world, bud);
    double pitch = atan2(-cast(double)(toward.rise.value - world.game.character.eyeHeight.value), cast(double) toward.horizontal.value) / RADIANS_PER_DEGREE;
    world.look(toward.yaw, degrees(pitch));
    world.step();
    Maybe!Material seen = world.targetMaterial();
    if (seen.exists && seen.value == wanted) {
        return true;
    } else {
        world.look(degrees(0), degrees(-pitch));
        return false;
    }
}

bool standFacing(ref Script world, ref const Branched organism, int budHeight, Position bud, Material wanted) {
    uint tried = 0;
    Found facing = Found.none;
    Array!BodyAt laid;
    foreach (apart; LEAST_STAND_APART .. MOST_STAND_APART + 1) {
        foreach (above; budHeight - MOST_BUD_OVER_FEET .. budHeight + 1) {
            foreach (a; -apart .. apart + 1) {
                foreach (b; -apart .. apart + 1) {
                    int[3] at = [above, a, b];
                    if (facing == Found.none && tried < MOST_STANDS && higherOf(absolute(a), absolute(b)) == apart && isStandCandidate(world, organism, at)) {
                        tried += 1;
                        layFloor(world, organism, at, laid);
                        if (isFacingFrom(world, bodyCellAt(world, organism, at).value, bud, wanted)) {
                            facing = Found.some;
                        } else {
                            takeUpFloor(world, laid);
                        }
                    }
                }
            }
        }
    }
    laid.release();
    return facing == Found.some;
}

void cloneCut(ref Script world) {
    world.defaultWorld();
    Maybe!Branched found = nearestManyhead(world);
    Maybe!Tip tip;
    if (found.exists) {
        tip = forkableTip(world, found.value);
        world.check(tip.exists, "the manyhead has no bud on a limb that may fork");
    }
    if (!world.isFailed) {
        Branched organism = found.value;
        Material bud = world.game.pharmacy.habits.budOf(organism.species);
        Position budAt = blockPosition(world.game, tip.value.at.chunk, tip.value.at.cell);
        int budHeight = endOf(organism.body.limbs[tip.value.limb])[0];
        Position watching = world.game.characterState.position;
        world.check(standFacing(world, organism, budHeight, budAt, bud), "from no floor laid beside the manyhead does a body look at its bud");
        if (!world.isFailed) {
            world.game.toggleRecording();
            world.wait(CLONE_SECONDS);
            world.game.toggleRecording();
            Clone* clone = world.game.clones.ptr[world.game.clones.length - 1];
            clone.inventory = Inventory.init;
            foreach (ref frame; clone.tape.frames.slice()) {
                frame.held.set(Key.mine);
            }
            uint steps = 0;
            while (steps < MOST_CLONE_STEPS && heldAtBody(world, tip.value.at) == bud) {
                world.step();
                steps += 1;
            }
            Stack held = Stack.init;
            foreach (ref stack; clone.inventory.slots) {
                if (!stack.isEmpty && stack.item == itemOf(bud)) {
                    held = stack;
                }
            }
            bool gained = !held.isEmpty && held.genes.exists;
            deleteClone(world.game, clone.id);
            world.mode(MovementMode.noclip);
            world.game.placeAt(watching, Length(0));
            Time cutAt = world.time();
            double growing = growingOf(organism);
            world.wait(growing + REGROW_SLACK, WILD_STEP);
            uint buds = budsAt(world, organism, tip.value.limb);
            world.link(Topic.clones, Topic.plants, "A clone's cut of a manyhead's bud counts as the player's: replaying a tape that holds the break key on a bud, the clone harvests it with genes into its own inventory, and a growing time later two limbs with buds stand where it was.", steps < MOST_CLONE_STEPS && gained && buds == 2, Measure.of("steps until the clone's cut", steps), Measure.of("buds at the new limbs' ends a growing time later", buds), Measure.of("seconds watched", (world.time() - cutAt).value));
        }
    }
}

enum double KEPT_SHARE = 0.3;
enum string IN_THE_WAY = "base:wood-planks";

void manyheadKept(ref Script world) {
    world.defaultWorld();
    Maybe!Branched found = nearestManyhead(world);
    Maybe!Tip tip;
    if (found.exists) {
        tip = forkableTip(world, found.value);
        world.check(tip.exists, "the manyhead has no bud on a limb that may fork");
    }
    if (!world.isFailed) {
        Branched organism = found.value;
        uint limb = tip.value.limb;
        Snapshot watched;
        foreach (octant; organism.octants.chunks) {
            if (octant.exists) {
                addChunk(watched.chunks, octant.value);
            }
        }
        cutAt(world, tip.value.at, world.game.inventory);
        Maybe!BodyAt blocked = bodyAtOf(organism, world.game.world.graph.layout.dimension, organism.body.limbs[2 * limb + 1].start);
        Material planks = world.game.materialNamed(IN_THE_WAY);
        world.game.world.setVoxel(blocked.value.chunk, coordsOfBlock(world.game, BlockSpot(blocked.value.chunk, blocked.value.cell)), planks);
        double growing = growingOf(organism);
        world.wait(KEPT_SHARE * growing, WILD_STEP);
        Compared stayed = regenerated(world, watched);
        Position home = world.game.characterState.position;
        world.game.placeAt(home, Length(KEPT_AWAY_UNITS));
        world.wait(KEPT_SHARE * growing, WILD_STEP);
        world.game.placeAt(home, Length(0));
        world.wait(WILD_SETTLE_SECONDS, WILD_STEP);
        Compared returned = regenerated(world, watched);
        world.wait(KEPT_SHARE * growing, WILD_STEP);
        uint loaded = savedAndLoaded(world, watched);
        world.wait(growing, WILD_STEP);
        relaid(world);
        Maybe!BodyAt barred = endAt(world, organism, 2 * limb + 1);
        Maybe!BodyAt open = endAt(world, organism, 2 * limb + 2);
        bool kept = heldAtBody(world, blocked.value) == planks;
        bool stopped = barred.exists && heldAtBody(world, barred.value) == Material.none;
        bool grew = open.exists && heldAtBody(world, open.value) == world.game.pharmacy.habits.budOf(organism.species);
        world.claim(Topic.plants, "A manyhead is a function of place, time and its recorded cuts, and edits in its way are kept: with a bud cut and planks set where one new limb would start, its chunks dropped and generated again show the same cells at the same time as the life the body watched, after the body was away and came back and after the game was saved and loaded, and a growing time on the planks still stand, the barred limb has not grown past them and the other has its bud.", !world.isFailed && stayed.lived > 0 && stayed.differing == 0 && returned.lived > 0 && returned.differing == 0 && loaded == 0 && kept && stopped && grew, Measure.of("chunks watched", watched.chunks.length), Measure.of("cells life had changed from generation, body beside", stayed.lived), Measure.of("differing after generating again", stayed.differing), Measure.of("cells life had changed, after coming back", returned.lived), Measure.of("differing after generating again", returned.differing), Measure.of("cells differing after saving and loading", loaded));
        watched.release();
    }
}

void manyheadCutView(Regrowth regrowth)(ref Script view) {
    view.defaultWorld();
    Maybe!Branched found = nearestManyhead(view);
    Maybe!Tip tip;
    if (found.exists) {
        tip = forkableTip(view, found.value);
        view.check(tip.exists, "the manyhead has no bud on a limb that may fork");
    }
    if (!view.isFailed) {
        cutAt(view, tip.value.at, view.game.inventory);
        final switch (regrowth) {
            case Regrowth.cut:
                break;
            case Regrowth.regrown:
                view.wait(growingOf(found.value) + REGROW_SLACK, WILD_STEP);
                break;
        }
        lookAt(view, found.value, VIEW_YAW, VIEW_RISE, VIEW_BACK);
    }
    view.step();
}

enum Regrowth : ubyte {
    cut,
    regrown,
}

enum double VIEW_YAW = 120;
enum double VIEW_RISE = -25;
enum float VIEW_BACK = 0.4f;

void manyheadView(double yaw, double rise, float back)(ref Script view) {
    view.defaultWorld();
    Maybe!Branched organism = nearestManyhead(view);
    if (organism.exists) {
        lookAt(view, organism.value, yaw, rise, back);
    }
    view.step();
}
