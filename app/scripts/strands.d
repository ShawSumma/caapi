module app.scripts.strands;

import core.stdc.math : fabs;
import app.script : Script, degrees, materialNamed;
import app.scripts.caves : descendBelowUnderside;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.views : aimAt, noclip;
import app.scripts.wilds : WILD_SETTLE_SECONDS, WILD_STEP, downAt, regenerate, settleWild;
import base.array : Array;
import base.clock : nowMilliseconds;
import base.maybe : Maybe;
import base.units : Length, Time;
import client.structures : StructureProblem;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.character.features : visitCells;
import common.edits : BlockRecord;
import common.node : ChunkId, ChunkSlot, cellCount, cellIndex;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.horospheres : ROOT, edgeOf;
import common.worldgen.lineage : Heft, Lineage;
import contract.material : Material;
import geometry.cube : DIRECTIONS, Direction;
import plugins.crafting.inventory : Stack;
import plugins.crafting.items : itemOf;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.game.game : Held;
import plugins.game.keys : Key;
import plugins.game.records : PLANTED_RECORD;
import plugins.game.restart : placeStructure;
import plugins.game.save : SaveData, Writer, applyEdits, applyState, readGame, writeGame;
import plugins.game.tags : Placer;
import plugins.pharmacology.breeding : isHanging, strandOf;
import plugins.pharmacology.cycles : Growing, Life, WildPlant, cycleTimeOf, hangingGrowingOf, lifeTimeOf;
import plugins.pharmacology.life : LIFE_REACH_BLOCKS, NearChunk, NearChunks, tendWild;
import plugins.pharmacology.living : GROWN_SECONDS, blockPosition, growthPaceAt, opposite;
import plugins.pharmacology.state : pharma, pharmacy;

enum string VINE = "base:hangvine";
enum string FRUIT = "base:hangfruit";
enum float CRUST_UNDER_EDGES = 0.25f;
enum float CRUST_ROOT_CELLS = 3;
enum double REGROW_SLACK = 2;
enum uint LEAST_CUT_STRAND = 5;
enum uint LEAST_ALONE_STRAND = 3;
enum uint MOST_WATCHED = 32;

struct Strand {
    ChunkId chunk;
    uint cell;
    WildPlant plant;
    float pace = 1;
    Growing growing;
}

Placement placementAt(ref Script world, ChunkId chunk, uint cell) {
    return Placement(chunk, coordsOfBlock(world.game, BlockSpot(chunk, cell)));
}

uint cellOf(ref Script world, Placement at) {
    return cast(uint) cellIndex(world.game.world.graph.layout.dimension, at.coords.x, at.coords.y, at.coords.z);
}

Material heldAt(ref Script world, Placement at) {
    Maybe!Material held = world.game.materialAt(at.chunk, cellOf(world, at));
    if (held.exists) {
        return held.value;
    } else {
        return Material.none;
    }
}

Maybe!Placement belowOf(ref Script world, Placement at) {
    Maybe!Held next = world.game.heldBeside(at, downAt(world, BlockSpot(at.chunk, cellOf(world, at))));
    if (next.exists) {
        return Maybe!Placement.of(next.value.at);
    } else {
        return Maybe!Placement.init;
    }
}

void columnOf(ref Script world, Placement root, uint count, ref Array!Placement cells) {
    cells.clear();
    Maybe!Placement next = Maybe!Placement.of(root);
    while (next.exists && cells.length < count) {
        cells.append(next.value);
        next = belowOf(world, next.value);
    }
}

bool isStrandMaterial(ref Script world, Material material) {
    return material == world.game.materialNamed(VINE) || material == world.game.materialNamed(FRUIT);
}

uint presentOf(ref Script world, ref const Array!Placement cells) {
    uint present = 0;
    while (present < cells.length && isStrandMaterial(world, heldAt(world, cells.ptr[present]))) {
        present += 1;
    }
    return present;
}

uint fruitsOf(ref Script world, ref const Array!Placement cells) {
    uint fruits = 0;
    foreach (at; cells.slice()) {
        if (heldAt(world, at) == world.game.materialNamed(FRUIT)) {
            fruits += 1;
        }
    }
    return fruits;
}

bool isUnderCrust(ref Script world, ChunkId chunk, uint cell) {
    Position at = blockPosition(world.game, chunk, cell);
    float depth = -world.game.world.graph.view.ensurePlaneHeight(ROOT, at);
    float underside = world.game.world.graph.view.ensureUndersideAt(ROOT, at);
    return fabs(depth - underside) < CRUST_ROOT_CELLS * world.game.blockLength().value;
}

void underCrust(ref Script world) {
    world.defaultWorld();
    world.mode(MovementMode.noclip);
    descendBelowUnderside(world, CRUST_UNDER_EDGES);
    settleWild(world);
}

bool isNearBody(ref Script world, ChunkId chunk) {
    Array!NearChunk near;
    NearChunks gatherer = NearChunks(&near);
    visitCells(world.game.world.graph, world.game.characterState.position, Length(LIFE_REACH_BLOCKS * world.game.blockLength().value), gatherer);
    size_t index = 0;
    while (index < near.length && ChunkId(world.game.world.graph.idAt(near.ptr[index].slot.slot), near.ptr[index].slot.corner) != chunk) {
        index += 1;
    }
    bool found = index < near.length;
    near.release();
    return found;
}

bool isColumnNear(ref Script world, ref const Array!Placement cells) {
    size_t index = 0;
    while (index < cells.length && isNearBody(world, cells.ptr[index].chunk)) {
        index += 1;
    }
    return index == cells.length;
}

void gatherCrustStrands(ref Script world, ref Array!Strand found) {
    foreach (ref const chunk, ref wild; pharma(world.game).wilds) {
        foreach (ref plant; wild.plants.slice()) {
            if (isHanging(world.game.pharmacy.habits,plant.species) && isUnderCrust(world, chunk, plant.cell) && isNearBody(world, chunk)) {
                found.append(Strand(chunk, plant.cell, plant, wild.pace, hangingGrowingOf(world.game, wild, chunk, plant)));
            }
        }
    }
}

bool hasLifeLeft(ref const Script world, ref const Strand strand, double growings) {
    return strand.growing.life == Life.alive && !(strand.growing.age < GROWN_SECONDS) && world.game.pharmacy.habits.lifeTimeOf(strand.plant.species).value - strand.growing.age.value > growings * GROWN_SECONDS.value;
}

enum Wanted : ubyte {
    fruiting,
    lengthy,
    alone,
}

double secondsOr(Maybe!double seconds) {
    if (seconds.exists) {
        return seconds.value;
    } else {
        return -1;
    }
}

bool isWanted(ref Script world, ref const Strand strand, Wanted wanted) {
    Array!Placement cells;
    columnOf(world, placementAt(world, strand.chunk, strand.cell), strand.plant.shape.cells, cells);
    bool whole = presentOf(world, cells) == strand.plant.shape.cells && isColumnNear(world, cells);
    uint fruits = fruitsOf(world, cells);
    cells.release();
    final switch (wanted) {
        case Wanted.fruiting:
            return hasLifeLeft(world, strand, 2) && whole && fruits > 0;
        case Wanted.lengthy:
            return hasLifeLeft(world, strand, 2) && whole && strand.plant.shape.cells >= LEAST_CUT_STRAND;
        case Wanted.alone:
            return hasLifeLeft(world, strand, 0.5) && whole && strand.plant.parentCount == 0 && strand.plant.shape.cells >= LEAST_ALONE_STRAND;
    }
}

Maybe!Strand wantedNow(ref Script world, Wanted wanted) {
    Array!Strand found;
    gatherCrustStrands(world, found);
    size_t index = 0;
    while (index < found.length && !isWanted(world, found.ptr[index], wanted)) {
        index += 1;
    }
    Maybe!Strand chosen;
    if (index < found.length) {
        chosen = Maybe!Strand.of(found.ptr[index]);
    }
    found.release();
    return chosen;
}

enum double AWAIT_EVERY = 30;

Maybe!Strand crustStrand(ref Script world, Wanted wanted) {
    Maybe!Strand chosen = wantedNow(world, wanted);
    Time start = world.time();
    while (!chosen.exists && (world.time() - start).value < world.game.pharmacy.habits.cycleTimeOf(world.game.materialNamed(VINE)).value && !world.isFailed) {
        world.wait(AWAIT_EVERY, WILD_STEP);
        chosen = wantedNow(world, wanted);
    }
    return chosen;
}

enum uint CRUST_PLACES = 16;
enum float CRUST_PLACE_APART = 1.5f;

void levelUnderCrust(ref Script world) {
    Position here = world.game.characterState.position;
    float depth = -world.game.world.graph.view.ensurePlaneHeight(ROOT, here);
    float wanted = world.game.world.graph.view.ensureUndersideAt(ROOT, here) + CRUST_UNDER_EDGES * world.game.world.graph.view.edgeOf();
    if (depth > wanted) {
        noclip(world, depth - wanted, Key.jump);
    } else {
        noclip(world, wanted - depth, Key.sink);
    }
}

void seekAlongCrust(alias isHere)(ref Script world) {
    bool found = isHere();
    uint places = 1;
    while (!found && places < CRUST_PLACES && !world.isFailed) {
        noclip(world, CRUST_PLACE_APART, Key.forward);
        levelUnderCrust(world);
        settleWild(world);
        found = isHere();
        places += 1;
    }
}

Maybe!Strand soughtStrand(ref Script world, Wanted wanted) {
    Maybe!Strand chosen;
    bool isStrandHere() {
        chosen = crustStrand(world, wanted);
        return chosen.exists;
    }
    seekAlongCrust!isStrandHere(world);
    return chosen;
}

void underStrands(ref Script world) {
    underCrust(world);
    bool areStrandsHere() {
        Array!Strand found;
        gatherCrustStrands(world, found);
        bool any = found.length > 0;
        found.release();
        return any;
    }
    seekAlongCrust!areStrandsHere(world);
}

void breakCell(ref Script world, Placement at) {
    Material broken = heldAt(world, at);
    world.game.world.setVoxel(at.chunk, at.coords, Material.none);
    world.game.collectBroken(world.game.inventory, at.chunk, cellOf(world, at), broken);
}

uint vineFrom(ref Script world, ref const Array!Placement cells, uint from) {
    uint at = from;
    while (at + 1 < cells.length && heldAt(world, cells.ptr[at]) != world.game.materialNamed(VINE)) {
        at += 1;
    }
    return at;
}

Placement fruitCellOf(ref Script world, ref const Array!Placement cells) {
    size_t index = 0;
    while (index < cells.length && heldAt(world, cells.ptr[index]) != world.game.materialNamed(FRUIT)) {
        index += 1;
    }
    return cells.ptr[index];
}

void crustHangs(ref Script world) {
    underStrands(world);
    Array!Strand found;
    gatherCrustStrands(world, found);
    uint fruiting = 0;
    uint standing = 0;
    uint chunks = 0;
    foreach (ref strand; found.slice()) {
        if (strand.plant.shape.fruits != 0) {
            fruiting += 1;
        }
        Maybe!Held ceiling = world.game.heldBeside(placementAt(world, strand.chunk, strand.cell), strand.plant.support);
        if (ceiling.exists && !isStrandMaterial(world, ceiling.value.material) && ceiling.value.material != Material.none) {
            standing += 1;
        }
    }
    uint withStrands = 0;
    uint floating = 0;
    Array!NearChunk near;
    NearChunks gatherer = NearChunks(&near);
    visitCells(world.game.world.graph, world.game.characterState.position, Length(LIFE_REACH_BLOCKS * world.game.blockLength().value), gatherer);
    foreach (ref around; near.slice()) {
        ChunkId chunk = ChunkId(world.game.world.graph.idAt(around.slot.slot), around.slot.corner);
        floating += floatingIn(world, chunk);
        if (isUndersideChunk(world, around.slot)) {
            chunks += 1;
            uint index = 0;
            while (index < found.length && found.ptr[index].chunk != chunk) {
                index += 1;
            }
            if (index < found.length) {
                withStrands += 1;
            }
        }
    }
    near.release();
    double began = nowMilliseconds();
    foreach (_; 0 .. TIMED_PASSES) {
        tendWild(world.game, Time(0));
    }
    double pass = (nowMilliseconds() - began) / TIMED_PASSES;
    world.claim(Topic.plants, "Strands hang from the crust's underside in patches: just under the rock, the life layer takes strands of hanging vine rooted on the rock above them along the world's up, some bearing fruit, hanging in some of the chunks the underside crosses and not in others, and no strand cell around hangs from open air.", found.length > 0 && standing == found.length && fruiting > 0 && withStrands > 0 && withStrands < chunks && floating == 0, Measure.of("strands rooted at the underside", found.length), Measure.of("of them standing on rock", standing), Measure.of("of them laid with fruit", fruiting), Measure.of("chunks within the life layer's reach that the underside crosses", chunks), Measure.of("of them with crust strands", withStrands), Measure.of("strand cells with open air above them", floating), Measure.of("milliseconds of one life pass there", pass));
    found.release();
}

uint floatingIn(ref Script world, ChunkId chunk) {
    uint floating = 0;
    foreach (cell; 0 .. cellCount(world.game.world.graph.layout.dimension)) {
        Maybe!Material held = world.game.materialAt(chunk, cast(uint) cell);
        if (held.exists && isStrandMaterial(world, held.value)) {
            Placement at = placementAt(world, chunk, cast(uint) cell);
            Maybe!Held above = world.game.heldBeside(at, opposite(downAt(world, BlockSpot(chunk, cast(uint) cell))));
            if (above.exists && above.value.material == Material.none) {
                floating += 1;
            }
        }
    }
    return floating;
}

enum uint TIMED_PASSES = 20;

bool isUndersideChunk(ref Script world, ChunkSlot slot) {
    ChunkId chunk = ChunkId(world.game.world.graph.idAt(slot.slot), slot.corner);
    ubyte dimension = world.game.world.graph.layout.dimension;
    uint middle = cast(uint) cellIndex(dimension, dimension / 2, dimension / 2, dimension / 2);
    Position at = blockPosition(world.game, chunk, middle);
    float depth = -world.game.world.graph.view.ensurePlaneHeight(ROOT, at);
    float underside = world.game.world.graph.view.ensureUndersideAt(ROOT, at);
    return fabs(depth - underside) < dimension * world.game.blockLength().value / 2;
}

void fruitRegrows(ref Script world) {
    underCrust(world);
    Maybe!Strand strand = soughtStrand(world, Wanted.fruiting);
    world.check(strand.exists, "no whole crust strand bearing fruit with two growing times of life left hung near the body through a life cycle");
    if (!world.isFailed) {
        Array!Placement cells;
        columnOf(world, placementAt(world, strand.value.chunk, strand.value.cell), strand.value.plant.shape.cells, cells);
        Placement fruit = fruitCellOf(world, cells);
        world.game.inventory.slots[0] = Stack.init;
        world.material(1);
        breakCell(world, fruit);
        Stack held = world.game.inventory.slots[0];
        bool gained = !held.isEmpty && held.item == itemOf(world.game.materialNamed(FRUIT)) && held.genes.exists;
        Material left = heldAt(world, fruit);
        uint below = presentOf(world, cells);
        Time picked = world.time();
        double growing = GROWN_SECONDS.value / strand.value.pace;
        Maybe!double back;
        uint other = 0;
        while (!back.exists && (world.time() - picked).value < growing + REGROW_SLACK) {
            world.step(WILD_STEP);
            Material now = heldAt(world, fruit);
            if (now == world.game.materialNamed(FRUIT)) {
                back = Maybe!double.of((world.time() - picked).value);
            } else if (now != world.game.materialNamed(VINE)) {
                other += 1;
            }
        }
        world.claim(Topic.plants, "A picked fruit grows back: picked from a strand under the crust it goes into the inventory with genes, the cell stays vine with the strand below it whole, and the fruit is there again one growing time later at the place's pace, not before.", gained && left == world.game.materialNamed(VINE) && below == cells.length && other == 0 && back.exists && fabs(back.value - growing) <= REGROW_SLACK, Measure.of("strand cells", cells.length), Measure.of("cells standing just after the pick", below), Measure.of("growing time at the place's pace (seconds)", growing), Measure.of("seconds until the fruit was back", secondsOr(back)),Measure.of("seconds the cell was neither vine nor fruit", other));
        cells.release();
    }
}

void cutRegrows(ref Script world) {
    underCrust(world);
    Maybe!Strand strand = soughtStrand(world, Wanted.lengthy);
    world.check(strand.exists, "no whole crust strand of %u cells or more with two growing times of life left hangs near the body", LEAST_CUT_STRAND);
    if (!world.isFailed) {
        Array!Placement cells;
        columnOf(world, placementAt(world, strand.value.chunk, strand.value.cell), strand.value.plant.shape.cells, cells);
        Material[MOST_WATCHED] before;
        foreach (index, at; cells.slice()) {
            before[index] = heldAt(world, at);
        }
        uint cut = vineFrom(world, cells, cast(uint) cells.length / 2);
        breakCell(world, cells.ptr[cut]);
        uint stump = presentOf(world, cells);
        Time cutAt = world.time();
        double growing = GROWN_SECONDS.value / strand.value.pace;
        world.wait(growing / 2, WILD_STEP);
        uint half = presentOf(world, cells);
        Maybe!double whole;
        while (!whole.exists && (world.time() - cutAt).value < growing + REGROW_SLACK) {
            world.step(WILD_STEP);
            if (presentOf(world, cells) == cells.length) {
                whole = Maybe!double.of((world.time() - cutAt).value);
            }
        }
        world.wait(REGROW_SLACK, WILD_STEP);
        uint same = 0;
        foreach (index, at; cells.slice()) {
            if (heldAt(world, at) == before[index]) {
                same += 1;
            }
        }
        world.claim(Topic.plants, "A strand cut part-way grows back down to its old length: the cells below the cut fall at once, half a growing time later the stump has grown part of the way, and one growing time after the cut it is whole again with its fruit where it was.", stump == cut && half > cut && half < cells.length && whole.exists && fabs(whole.value - growing) <= REGROW_SLACK && same == cells.length, Measure.of("strand cells", cells.length), Measure.of("cut at this many cells down", cut), Measure.of("cells standing just after", stump), Measure.of("half a growing time later", half), Measure.of("seconds until whole", secondsOr(whole)),Measure.of("growing time at the place's pace (seconds)", growing), Measure.of("cells as they were before the cut", same));
        cells.release();
    }
}

void ceilingCut(ref Script world) {
    underCrust(world);
    Maybe!Strand strand = soughtStrand(world, Wanted.alone);
    world.check(strand.exists, "no whole crust strand without a strand beside it hangs near the body");
    if (!world.isFailed) {
        Array!Placement cells;
        columnOf(world, placementAt(world, strand.value.chunk, strand.value.cell), strand.value.plant.shape.cells, cells);
        breakCell(world, cells.ptr[0]);
        uint after = presentOf(world, cells);
        double cycle = world.game.pharmacy.habits.cycleTimeOf(strand.value.plant.species).value / strand.value.pace;
        uint seen = 0;
        uint samples = 0;
        Time start = world.time();
        while ((world.time() - start).value < cycle) {
            world.step(WILD_STEP);
            samples += 1;
            if (presentOf(world, cells) > 0) {
                seen += 1;
            }
        }
        world.claim(Topic.plants, "A strand cut at the ceiling is gone: with no strand hanging beside it to spread back, nothing of it grows under the rock again through a whole life cycle.", after == 0 && seen == 0, Measure.of("strand cells", cells.length), Measure.of("cells standing just after the cut", after), Measure.of("seconds watched", cycle), Measure.of("seconds any of it stood", seen));
        cells.release();
    }
}

Maybe!Placement plantingSpot(ref Script world, uint room) {
    Maybe!Placement found;
    foreach (ref const chunk, ref wild; pharma(world.game).wilds) {
        foreach (ref plant; wild.plants.slice()) {
            if (!found.exists && isHanging(world.game.pharmacy.habits,plant.species) && isUnderCrust(world, chunk, plant.cell)) {
                found = besideRoot(world, placementAt(world, chunk, plant.cell), plant.support, room);
            }
        }
        foreach (ref bed; wild.beds.slice()) {
            Placement at = placementAt(world, chunk, bed.cell);
            if (!found.exists && isHanging(world.game.pharmacy.habits,bed.species) && isUnderCrust(world, chunk, bed.cell) && heldAt(world, at) == Material.none && isCrossingRoom(world, at, bed.support, room)) {
                found = Maybe!Placement.of(at);
            }
        }
    }
    return found;
}

Maybe!Placement besideRoot(ref Script world, Placement root, Direction support, uint room) {
    Maybe!Placement found;
    foreach (side; DIRECTIONS) {
        Maybe!Held beside = world.game.heldBeside(root, side);
        if (!found.exists && side.axis != support.axis && beside.exists && beside.value.material == Material.none && isCrossingRoom(world, beside.value.at, support, room)) {
            found = Maybe!Placement.of(beside.value.at);
        }
    }
    return found;
}

bool isCrossingRoom(ref Script world, Placement at, Direction support, uint room) {
    Maybe!Held ceiling = world.game.heldBeside(at, support);
    Array!Placement cells;
    columnOf(world, at, room, cells);
    uint open = 0;
    uint crossed = 0;
    foreach (index, cell; cells.slice()) {
        if (heldAt(world, cell) == Material.none) {
            open += 1;
        }
        if (cell.chunk != at.chunk && index < strandOf(world.game.pharmacy.habits,world.game.materialNamed(VINE)).leastCells) {
            crossed += 1;
        }
    }
    bool fits = ceiling.exists && ceiling.value.material != Material.none && !isStrandMaterial(world, ceiling.value.material) && open == room && cells.length == room && crossed > 0 && isColumnNear(world, cells);
    cells.release();
    return fits;
}

enum uint PLANTED_ROOM = 14;
immutable Lineage PLANTED_GENES = Lineage([0x51, 0x52, 0x53, 0x54]);
enum Heft PLANTED_BRED = Heft(10);

void plantedGrows(ref Script world) {
    underCrust(world);
    Maybe!Placement spot;
    bool isRoomHere() {
        spot = plantingSpot(world, PLANTED_ROOM);
        return spot.exists;
    }
    seekAlongCrust!isRoomHere(world);
    world.check(spot.exists, "no free cell beside a crust strand's root has %u open cells under it crossing into another chunk", PLANTED_ROOM);
    if (!world.isFailed) {
        Material vine = world.game.materialNamed(VINE);
        world.game.world.setVoxel(spot.value.chunk, spot.value.coords, vine);
        world.game.settlePlaced(Stack.ofLiving(itemOf(vine), 1, PLANTED_GENES, PLANTED_BRED), vine, spot.value, Placer.init);
        BlockRecord* record = world.game.world.graph.edits.recordAt(spot.value.chunk, cellOf(world, spot.value));
        bool planted = record !is null && record.tag == PLANTED_RECORD;
        Array!Placement cells;
        columnOf(world, spot.value, PLANTED_ROOM, cells);
        double growing = GROWN_SECONDS.value / paceAtCell(world, spot.value);
        world.wait(growing / 2, WILD_STEP);
        uint half = presentOf(world, cells);
        uint halfFruits = fruitsOf(world, cells);
        world.wait(growing / 2 + REGROW_SLACK, WILD_STEP);
        uint grown = presentOf(world, cells);
        uint crossed = 0;
        foreach (index; 0 .. grown) {
            if (cells.ptr[index].chunk != spot.value.chunk) {
                crossed += 1;
            }
        }
        Material tip = Material.none;
        if (grown > 0) {
            tip = heldAt(world, cells.ptr[grown - 1]);
        }
        uint least = strandOf(world.game.pharmacy.habits,vine).leastCells;
        uint most = strandOf(world.game.pharmacy.habits,vine).mostCells;
        world.claim(Topic.plants, "A vine planted under the crust grows down by the wild strands' rules: half a growing time after planting it hangs part of its length with no fruit, and a growing time after it hangs its whole length, ripe fruit at its tip, on down across the border into the next chunk.", planted && half > 1 && half < grown && halfFruits == 0 && grown >= least && grown <= most && tip == world.game.materialNamed(FRUIT) && crossed > 0, Measure.of("cells hanging half a growing time after planting", half), Measure.of("fruit then", halfFruits), Measure.of("cells a growing time after", grown), Measure.of("of them in the next chunk", crossed), Measure.of("fewest cells a strand grows", least), Measure.of("most", most));
        cells.release();
    }
}

float paceAtCell(ref Script world, Placement at) {
    return growthPaceAt(world.game, at.chunk, cellOf(world, at));
}

enum uint EDIT_BELOW_CUT = 2;
enum string EDIT_BLOCK = "base:wood-planks";

void strandEdits(ref Script world) {
    underCrust(world);
    Maybe!Strand strand = soughtStrand(world, Wanted.lengthy);
    world.check(strand.exists, "no whole crust strand of %u cells or more with two growing times of life left hangs near the body", LEAST_CUT_STRAND);
    if (!world.isFailed) {
        Array!Placement cells;
        columnOf(world, placementAt(world, strand.value.chunk, strand.value.cell), strand.value.plant.shape.cells, cells);
        uint cut = vineFrom(world, cells, 1);
        uint block = cut + EDIT_BELOW_CUT;
        world.check(block < cells.length, "the crust strand has no vine high enough to cut with room under it for a block");
        if (!world.isFailed) {
            breakCell(world, cells.ptr[cut]);
            Material planks = world.game.materialNamed(EDIT_BLOCK);
            world.game.world.setVoxel(cells.ptr[block].chunk, cells.ptr[block].coords, planks);
            world.wait(GROWN_SECONDS.value / strand.value.pace + REGROW_SLACK, WILD_STEP);
            uint below = 0;
            foreach (at; cells.slice()[block + 1 .. $]) {
                if (isStrandMaterial(world, heldAt(world, at))) {
                    below += 1;
                }
            }
            uint present = presentOf(world, cells);
            world.claim(Topic.plants, "A block set in a strand's way is kept and stops it: planks laid two cells under where a strand was cut stay there a growing time later, the strand has grown back down to them, and nothing of it hangs past them.", heldAt(world, cells.ptr[block]) == planks && present == block && below == 0, Measure.of("strand cells", cells.length), Measure.of("cut at this many cells down", cut), Measure.of("planks this many cells down", block), Measure.of("cells grown back above them", present), Measure.of("strand cells past them", below));
        }
        cells.release();
    }
}

struct Snapshot {
    Array!ChunkId chunks;
    Array!Material cells;

    void release() {
        chunks.release();
        cells.release();
    }
}

void addChunk(ref Array!ChunkId chunks, ChunkId chunk) {
    size_t index = 0;
    while (index < chunks.length && chunks.ptr[index] != chunk) {
        index += 1;
    }
    if (index == chunks.length) {
        chunks.append(chunk);
    }
}

void snapshotOf(ref Script world, ref Snapshot snapshot) {
    snapshot.cells.clear();
    foreach (chunk; snapshot.chunks.slice()) {
        foreach (cell; 0 .. cellCount(world.game.world.graph.layout.dimension)) {
            Maybe!Material held = world.game.materialAt(chunk, cast(uint) cell);
            if (held.exists) {
                snapshot.cells.append(held.value);
            } else {
                snapshot.cells.append(Material(ubyte.max));
            }
        }
    }
}

uint differingFrom(ref const Snapshot first, ref const Snapshot second) {
    uint differing = 0;
    foreach (index, material; first.cells.slice()) {
        if (second.cells.ptr[index] != material) {
            differing += 1;
        }
    }
    return differing;
}

uint uncapturedNear(ref Script world) {
    Array!NearChunk near;
    NearChunks gatherer = NearChunks(&near);
    visitCells(world.game.world.graph, world.game.characterState.position, Length(LIFE_REACH_BLOCKS * world.game.blockLength().value), gatherer);
    uint left = 0;
    foreach (ref around; near.slice()) {
        if (!world.game.world.graph.chunks.at(around.slot).isLayered) {
            left += 1;
        }
    }
    near.release();
    return left;
}

void relaid(ref Script world) {
    tendWild(world.game, Time(0));
    while (uncapturedNear(world) > 0) {
        tendWild(world.game, Time(0));
    }
    tendWild(world.game, Time(0));
}

struct Compared {
    uint lived;
    uint differing;
}

Compared regenerated(ref Script world, ref Snapshot watched) {
    relaid(world);
    Snapshot lived;
    lived.chunks.appendAll(watched.chunks.slice());
    snapshotOf(world, lived);
    foreach (chunk; watched.chunks.slice()) {
        regenerate(world, chunk);
    }
    Snapshot generated;
    generated.chunks.appendAll(watched.chunks.slice());
    snapshotOf(world, generated);
    relaid(world);
    Snapshot again;
    again.chunks.appendAll(watched.chunks.slice());
    snapshotOf(world, again);
    Compared made = Compared(differingFrom(lived, generated), differingFrom(lived, again));
    lived.release();
    generated.release();
    again.release();
    return made;
}

enum double KEPT_LATER = 0.3;
enum float KEPT_AWAY_UNITS = 2;
enum float KEPT_RELOAD_REACH = 1.6f;

uint savedAndLoaded(ref Script world, ref Snapshot watched) {
    relaid(world);
    Snapshot lived;
    lived.chunks.appendAll(watched.chunks.slice());
    snapshotOf(world, lived);
    Writer writer;
    writeGame(world.game, writer);
    world.game.rebuildWorld(world.game.world.graph.worldgen);
    world.game.startOver();
    SaveData data;
    const(char)* problem = readGame(writer.bytes.slice(), world.game, data);
    world.check(problem is null, "the save could not be read back: it %s", problem);
    uint differing = 0;
    if (problem is null) {
        applyEdits(world.game, data);
        StructureProblem placed = placeStructure(world.game);
        world.check(!placed.isPresent, "the world could not be placed again after loading");
        applyState(world.game, data);
        world.game.generateWithin(world.game.characterState.position, Length(KEPT_RELOAD_REACH));
        relaid(world);
        Snapshot loaded;
        loaded.chunks.appendAll(watched.chunks.slice());
        snapshotOf(world, loaded);
        differing = differingFrom(lived, loaded);
        loaded.release();
    }
    data.release();
    writer.bytes.release();
    lived.release();
    return differing;
}

void strandsKept(ref Script world) {
    underCrust(world);
    Maybe!Strand strand;
    Maybe!Placement spot;
    bool areBothHere() {
        strand = crustStrand(world, Wanted.fruiting);
        spot = plantingSpot(world, PLANTED_ROOM);
        return strand.exists && spot.exists;
    }
    seekAlongCrust!areBothHere(world);
    world.check(strand.exists && spot.exists, "no whole crust strand bearing fruit with life left, or no free cell under the crust to plant in, near the body");
    if (!world.isFailed) {
        Snapshot watched;
        Array!Placement cells;
        columnOf(world, placementAt(world, strand.value.chunk, strand.value.cell), strand.value.plant.shape.cells, cells);
        foreach (at; cells.slice()) {
            addChunk(watched.chunks, at.chunk);
        }
        breakCell(world, fruitCellOf(world, cells));
        breakCell(world, cells.ptr[vineFrom(world, cells, 1)]);
        Material vine = world.game.materialNamed(VINE);
        world.game.world.setVoxel(spot.value.chunk, spot.value.coords, vine);
        world.game.settlePlaced(Stack.ofLiving(itemOf(vine), 1, PLANTED_GENES, PLANTED_BRED), vine, spot.value, Placer.init);
        columnOf(world, spot.value, PLANTED_ROOM, cells);
        foreach (at; cells.slice()) {
            addChunk(watched.chunks, at.chunk);
        }
        double growing = GROWN_SECONDS.value / strand.value.pace;
        world.wait(KEPT_LATER * growing, WILD_STEP);
        Compared stayed = regenerated(world, watched);
        Position home = world.game.characterState.position;
        world.game.placeAt(home, Length(KEPT_AWAY_UNITS));
        world.wait(KEPT_LATER * growing, WILD_STEP);
        world.game.placeAt(home, Length(0));
        world.wait(WILD_SETTLE_SECONDS, WILD_STEP);
        Compared returned = regenerated(world, watched);
        world.wait(KEPT_LATER * growing, WILD_STEP);
        uint loaded = savedAndLoaded(world, watched);
        world.claim(Topic.plants, "Hanging plants are a function of place and time: with a fruit picked, a strand cut and a vine planted across a chunk border, the chunks they hang in, dropped and generated again, show the same cells at the same time as the life the body watched, after it was away and came back, and after the game was saved and loaded.", !world.isFailed && stayed.lived > 0 && stayed.differing == 0 && returned.lived > 0 && returned.differing == 0 && loaded == 0,Measure.of("chunks watched", watched.chunks.length), Measure.of("cells life had changed from generation, body beside", stayed.lived), Measure.of("differing after generating again", stayed.differing), Measure.of("cells life had changed, after coming back", returned.lived), Measure.of("differing after generating again", returned.differing), Measure.of("cells differing after saving and loading", loaded));
        cells.release();
        watched.release();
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

void strandView(bool regrown)(ref Script view) {
    underCrust(view);
    Maybe!Strand strand = soughtStrand(view, Wanted.lengthy);
    view.check(strand.exists, "no whole crust strand of %u cells or more hangs near the body", LEAST_CUT_STRAND);
    if (!view.isFailed) {
        Array!Placement cells;
        columnOf(view, placementAt(view, strand.value.chunk, strand.value.cell), strand.value.plant.shape.cells, cells);
        uint cut = cast(uint) cells.length / 2;
        breakCell(view, cells.ptr[cut]);
        if (regrown) {
            view.wait(GROWN_SECONDS.value / strand.value.pace + REGROW_SLACK, Time(1));
        }
        Position above = blockPosition(view.game, cells.ptr[cut - 1].chunk, cellOf(view, cells.ptr[cut - 1]));
        view.check(isSeenAround(view, above, STRAND_VIEW_BACK), "no side of the crust strand has open air from which it is seen");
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
        columnOf(view, placementAt(view, strand.value.chunk, strand.value.cell), strand.value.plant.shape.cells, cells);
        Placement fruit = fruitCellOf(view, cells);
        Position focus = blockPosition(view.game, fruit.chunk, cellOf(view, fruit));
        view.check(isSeenAround(view, focus, back), "no side of the fruiting strand has open air from which its fruit is seen");
        cells.release();
    }
    view.step();
}

enum uint STRAND_VIEW_NEARER = 4;

bool isSeenAround(ref Script view, Position focus, float back) {
    uint tried = 0;
    while (tried < STRAND_VIEW_TURNS * STRAND_VIEW_NEARER && !isSeenFrom(view, focus, tried % STRAND_VIEW_TURNS, back * (STRAND_VIEW_NEARER - tried / STRAND_VIEW_TURNS) / STRAND_VIEW_NEARER)) {
        tried += 1;
    }
    return tried < STRAND_VIEW_TURNS * STRAND_VIEW_NEARER;
}

bool isSeenFrom(ref Script view, Position focus, uint turn, float back) {
    view.game.placeAt(focus, Length(0));
    view.look(degrees(turn * 360.0 / STRAND_VIEW_TURNS), degrees(0));
    noclip(view, back, Key.back);
    aimAt(view, focus);
    view.step();
    Maybe!Material seen = view.targetMaterial();
    return heldAtEye(view) == Material.none && seen.exists && isStrandMaterial(view, seen.value);
}

Material heldAtEye(ref Script view) {
    Maybe!BlockSpot spot = spotAt(view.game, view.game.characterState.position);
    if (spot.exists) {
        return heldAt(view, placementAt(view, spot.value.chunk, spot.value.cell));
    } else {
        return Material.none;
    }
}

enum uint STRAND_VIEW_TURNS = 8;
enum float STRAND_VIEW_BACK = 0.5f;
enum double STRAND_VIEW_TILT = 12;
