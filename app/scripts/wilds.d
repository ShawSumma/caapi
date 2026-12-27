module app.scripts.wilds;

import core.stdc.stdlib : free, malloc;
import app.bouldercensus : DustTally, shareOf, tallyDustIn;
import app.script : Script, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.gene : quickeningMolecule;
import app.scripts.grounds : surfaceAlong;
import app.scripts.moon : MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES, MOON_SEA_LIFT, MoonWalker, OCHRE_LANDING_SECONDS, ontoMoonUnder, walkMoon;
import app.scripts.tests : SHIP_LIGHT, ShipFoot, otherTrunkUp;
import walk = app.scripts.walk;
import app.scripts.walk : ensureVertex;
import app.voidregions : Sought, placeOfKind;
import app.voidsites : BoulderMaterials, Section, seedUnderSpawn;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : PI, higherOf, lowerOf;
import base.units : Length, Time;
import base.vector3 : Vec3;
import client.arrivals : generateNow;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.character.features : LocalFrame, visitCells;
import common.content.content : contentApi;
import common.graph : Graph;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, cellCount;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.horospheres : Fill, Grounds, ensureGrounds;
import common.worldgen.palette : isGroundForPlant;
import common.worldgen.structure : SiteFrame;
import contract.binding : bound;
import contract.content : Content;
import contract.material : Material;
import geometry.cube : Cell, Direction;
import plugins.crafting.inventory : Stack;
import plugins.crafting.items : itemOf;
import plugins.game.air : PLAIN_AIR, airAt, paceOf;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.game.beacons : sightingOfPosition;
import plugins.game.game : Held;
import plugins.pharmacology.bodies : octantsOf;
import plugins.pharmacology.breeding : isHanging, mixtureOf;
import plugins.pharmacology.compounds : DOSE_SIZE;
import plugins.pharmacology.cycles : WildChunk, cycleTimeOf, lifeTimeOf;
import plugins.pharmacology.drives : Drives, exhaledReach;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.life : LIFE_REACH_BLOCKS, NearChunk, NearChunks, blocksAwayOf, tendWild;
import plugins.pharmacology.lifecells : downOfRising;
import plugins.pharmacology.living : GROWN_SECONDS, blockPosition, isGroundAt, opposite;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.organism : Dose, Organism;
import plugins.pharmacology.state : exhaledFrom, organism, pharma, pharmacy;

enum double WILD_SETTLE_SECONDS = 20;
enum Time WILD_STEP = Time(1);
enum uint WILD_CYCLES = 6;
enum uint LEAST_WILD_PLANTS = 10;
enum float WILD_MEAN_BAND = 0.15f;
enum float WILD_CYCLE_BAND = 0.3f;
enum float WILD_SPAN_AGREES = 0.02f;
enum uint GROUND_CHECK_EVERY = 30;

enum Origin : ubyte {
    generated,
    sown,
}

struct Tracked {
    ChunkId chunk;
    uint cell;
    Material species;
    Direction support;
    Origin origin;
    float pace = 1;
    Material last;
    Maybe!Time born;
    uint aliveSamples;
    uint deadSamples;
}

struct Watch {
    double aliveSum = 0;
    double cycleSum = 0;
    double lowestCycle = double.infinity;
    double highestCycle = 0;
    uint lowest = uint.max;
    uint highest;
    uint changes;
    uint generatedChanges;
    uint offGround;
    uint missing;
    uint spans;
    double spanShares = 0;
    double lowestShare = double.infinity;
    double highestShare = 0;
}

enum Checking : ubyte {
    alone,
    ground,
}

Material materialOf(ref Script world, ChunkId chunk, uint cell) {
    Maybe!Material held = world.game.materialAt(chunk, cell);
    if (held.exists) {
        return held.value;
    } else {
        return Material.none;
    }
}

void gatherWild(ref Script world, ref Array!Tracked cells) {
    foreach (ref const chunk, ref wild; pharma(world.game).wilds) {
        foreach (ref plant; wild.plants.slice()) {
            cells.append(Tracked(chunk, plant.cell, plant.species, plant.support, Origin.generated, wild.pace, materialOf(world, chunk, plant.cell)));
        }
        foreach (ref bed; wild.beds.slice()) {
            cells.append(Tracked(chunk, bed.cell, bed.species, bed.support, Origin.sown, wild.pace, materialOf(world, chunk, bed.cell)));
        }
    }
}

Time longestCycleOf(ref const Script world, ref const Array!Tracked cells) {
    Time longest = Time(0);
    foreach (ref tracked; cells.slice()) {
        longest = higherOf(longest, world.game.pharmacy.habits.cycleTimeOf(tracked.species));
    }
    return longest;
}

uint countOf(ref const Array!Tracked cells, Origin origin) {
    uint count = 0;
    foreach (ref tracked; cells.slice()) {
        if (tracked.origin == origin) {
            count += 1;
        }
    }
    return count;
}

float lowestPaceOf(ref const Array!Tracked cells) {
    float lowest = float.infinity;
    foreach (ref tracked; cells.slice()) {
        lowest = lowerOf(lowest, tracked.pace);
    }
    return lowest;
}

bool isStanding(ref Script world, ref const Tracked tracked) {
    Cell coords = coordsOfBlock(world.game, BlockSpot(tracked.chunk, tracked.cell));
    return world.game.loaded.palette.isGroundAt(world.game.heldBeside(Placement(tracked.chunk, coords), tracked.support), tracked.species);
}

void watchWild(ref Script world, ref Array!Tracked cells, ref Watch watch, Checking checking) {
    uint alive = 0;
    foreach (ref tracked; cells.slice()) {
        float life = world.game.pharmacy.habits.lifeTimeOf(tracked.species).value;
        Maybe!Material held = world.game.materialAt(tracked.chunk, tracked.cell);
        if (!held.exists) {
            watch.missing += 1;
        } else {
            Material now = held.value;
            if (now == tracked.species) {
                alive += 1;
                tracked.aliveSamples += 1;
                if (checking == Checking.ground && !isStanding(world, tracked)) {
                    watch.offGround += 1;
                }
            } else {
                tracked.deadSamples += 1;
            }
            if (now != tracked.last) {
                watch.changes += 1;
                if (tracked.origin == Origin.generated) {
                    watch.generatedChanges += 1;
                    if (now == tracked.species) {
                        tracked.born = Maybe!Time.of(world.time());
                    } else if (tracked.born.exists && !isHanging(world.game.pharmacy.habits, tracked.species)) {
                        double share = (world.time() - tracked.born.value).value * tracked.pace / life;
                        watch.spans += 1;
                        watch.spanShares += share;
                        watch.lowestShare = lowerOf(watch.lowestShare, share);
                        watch.highestShare = higherOf(watch.highestShare, share);
                    }
                }
            }
            tracked.last = now;
        }
    }
    watch.aliveSum += alive;
    watch.cycleSum += alive;
    watch.lowest = lowerOf(watch.lowest, alive);
    watch.highest = higherOf(watch.highest, alive);
}

void closeCycle(ref Watch watch, ulong samples) {
    double mean = watch.cycleSum / samples;
    watch.lowestCycle = lowerOf(watch.lowestCycle, mean);
    watch.highestCycle = higherOf(watch.highestCycle, mean);
    watch.cycleSum = 0;
}

uint seenDeadOf(ref const Array!Tracked cells, Origin origin) {
    uint count = 0;
    foreach (ref tracked; cells.slice()) {
        if (tracked.origin == origin && tracked.deadSamples > 0) {
            count += 1;
        }
    }
    return count;
}

uint seenAliveOf(ref const Array!Tracked cells, Origin origin) {
    uint count = 0;
    foreach (ref tracked; cells.slice()) {
        if (tracked.origin == origin && tracked.aliveSamples > 0) {
            count += 1;
        }
    }
    return count;
}

void settleWild(ref Script world) {
    world.mode(MovementMode.noclip);
    world.wait(WILD_SETTLE_SECONDS, WILD_STEP);
}

void watchFor(ref Script world, ref Array!Tracked cells, ref Watch watch, double seconds) {
    ulong samples = cast(ulong)(seconds / WILD_STEP.value);
    ulong perCycle = cast(ulong)(longestCycleOf(world, cells).value / lowestPaceOf(cells) / WILD_STEP.value);
    foreach (sample; 0 .. samples) {
        world.step(WILD_STEP);
        if (sample % GROUND_CHECK_EVERY == 0) {
            watchWild(world, cells, watch, Checking.ground);
        } else {
            watchWild(world, cells, watch, Checking.alone);
        }
        if ((sample + 1) % perCycle == 0) {
            closeCycle(watch, perCycle);
        }
    }
}

enum uint WILD_RINGS = 6;
enum uint WILD_WAYS = 6;
enum float WILD_RING = 1.2f;
enum float WILD_LIFT_BLOCKS = 1;

void gatherWildNear(ref Script world, ref Array!Tracked cells) {
    Array!Quickening near;
    gatherQuickenings(world, near);
    Array!Tracked every;
    gatherWild(world, every);
    foreach (ref tracked; every.slice()) {
        if (quickeningIndexOf(near, tracked.chunk) < near.length) {
            cells.append(tracked);
        }
    }
    every.release();
    near.release();
}

uint wildAround(ref Script world) {
    settleWild(world);
    Array!Tracked cells;
    gatherWildNear(world, cells);
    uint count = countOf(cells, Origin.generated);
    cells.release();
    return count;
}

void amongWild(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Position start = walk.ensureStartVertex(world);
    uint count = wildAround(world);
    uint looked = 0;
    while (count < LEAST_WILD_PLANTS && looked < WILD_RINGS * WILD_WAYS && !world.isFailed) {
        Position spot = walk.hopped(world, start, looked % WILD_WAYS * 2 * PI / WILD_WAYS, (1 + looked / WILD_WAYS) * WILD_RING);
        float ground = surfaceAlong(world, spot, 0);
        world.game.placeAt(spot, Length(ground + WILD_LIFT_BLOCKS * world.game.blockLength().value));
        count = wildAround(world);
        looked += 1;
    }
    world.check(count >= LEAST_WILD_PLANTS, "no place with %u wild plants was found within %.1f of Worlds' start", LEAST_WILD_PLANTS, cast(double) WILD_RINGS * WILD_RING);
}

void patch(ref Script world) {
    amongWild(world);
    Array!Tracked cells;
    gatherWildNear(world, cells);
    uint generated = countOf(cells, Origin.generated);
    if (!world.isFailed) {
        Watch watch;
        double seconds = WILD_CYCLES * longestCycleOf(world, cells).value / lowestPaceOf(cells);
        ulong samples = cast(ulong)(seconds / WILD_STEP.value);
        watchFor(world, cells, watch, seconds);
        float mean = cast(float)(watch.aliveSum / (cast(double) samples * generated));
        float lowest = cast(float)(watch.lowestCycle / generated);
        float highest = cast(float)(watch.highestCycle / generated);
        uint gone = seenDeadOf(cells, Origin.generated);
        uint sown = seenAliveOf(cells, Origin.sown);
        world.claim(Topic.plants, "Wild plants live and die where they stand: in a patch of them in Worlds' wilds, over six of their life cycles, plants that generation laid die away and new ones come up on the free ground beside them, the count standing, averaged over each cycle, staying near what generation laid, and every one standing on ground its kind grows on.", watch.missing == 0 && gone > 0 && sown > 0 && watch.offGround == 0 && mean > 1 - WILD_MEAN_BAND && mean < 1 + WILD_MEAN_BAND && lowest > 1 - WILD_CYCLE_BAND && highest < 1 + WILD_CYCLE_BAND, Measure.of("plants generation laid", generated), Measure.of("free cells beside them", countOf(cells, Origin.sown)), Measure.of("seconds watched", seconds), Measure.of("laid plants seen dead", gone), Measure.of("plants seen come up beside them", sown), Measure.of("mean standing against laid", mean), Measure.of("least cycle's mean", lowest), Measure.of("most cycle's mean", highest), Measure.of("fewest standing at once", watch.lowest), Measure.of("most at once", watch.highest), Measure.of("standing on other ground", watch.offGround));
        float life = world.game.pharmacy.habits.lifeTimeOf(cells.ptr[0].species).value;
        float meanShare = cast(float)(watch.spanShares / watch.spans);
        world.claim(Topic.plants, "A wild plant that stands on the ground lives as long as a planted one, two growing times at its place's pace: every life watched from coming up to dying, times the pace, is that long.", watch.spans > 0 && watch.lowestShare > 1 - WILD_SPAN_AGREES && watch.highestShare < 1 + WILD_SPAN_AGREES, Measure.of("lives watched whole", watch.spans), Measure.of("a life at plain pace (seconds)", life), Measure.of("pace there", lowestPaceOf(cells)), Measure.of("mean life times pace, against that", meanShare), Measure.of("shortest", cast(float) watch.lowestShare), Measure.of("longest", cast(float) watch.highestShare));
    }
    cells.release();
}

struct Copied {
    Material[] cells;

    void release() {
        free(cells.ptr);
        cells = null;
    }
}

Copied copiedOf(ref Script world, ChunkId chunk) {
    Graph* graph = &world.game.world.graph;
    size_t count = cellCount(graph.layout.dimension);
    Copied copy = Copied((cast(Material*) malloc(count))[0 .. count]);
    const(Chunk)* held = graph.chunks.at(ChunkSlot(graph.slotOf(chunk.node).value, chunk.corner));
    foreach (index; 0 .. count) {
        copy.cells[index] = held.voxels.at(index);
    }
    return copy;
}

uint differingOf(ref const Copied first, ref const Copied second) {
    uint differing = 0;
    foreach (index, material; first.cells) {
        if (second.cells[index] != material) {
            differing += 1;
        }
    }
    return differing;
}

void regenerate(ref Script world, ChunkId chunk) {
    Graph* graph = &world.game.world.graph;
    ChunkSlot slot = ChunkSlot(graph.slotOf(chunk.node).value, chunk.corner);
    Chunk* kept = graph.chunks.existing(slot);
    kept.releaseVoxels();
    kept.state = ChunkState.fresh;
    (*graph).generateNow(slot);
}

struct Reloaded {
    uint layered;
    uint differing;
}

Reloaded reloaded(ref Script world, ChunkId chunk) {
    tendWild(world.game, Time(0));
    Copied lived = copiedOf(world, chunk);
    regenerate(world, chunk);
    Copied generated = copiedOf(world, chunk);
    tendWild(world.game, Time(0));
    Copied again = copiedOf(world, chunk);
    Reloaded made = Reloaded(differingOf(lived, generated), differingOf(lived, again));
    lived.release();
    generated.release();
    again.release();
    return made;
}

enum double RELOAD_LIVED_SECONDS = 700;
enum double RELOAD_AWAY_SECONDS = 500;
enum float RELOAD_AWAY_HEIGHT = 2;

void reload(ref Script world) {
    amongWild(world);
    Position home = world.game.characterState.position;
    world.wait(RELOAD_LIVED_SECONDS, WILD_STEP);
    ChunkId chunk = busiestNear(world);
    if (!world.isFailed) {
        Reloaded stayed = reloaded(world, chunk);
        world.game.placeAt(home, Length(RELOAD_AWAY_HEIGHT));
        world.wait(RELOAD_AWAY_SECONDS, WILD_STEP);
        float away = world.game.sightingOfPosition(home).distance.value / world.game.blockLength().value;
        world.game.placeAt(home, Length(0));
        world.wait(WILD_SETTLE_SECONDS, WILD_STEP);
        world.check(world.game.world.graph.slotOf(chunk.node).exists, "the watched chunk's node is not loaded again after coming back");
        if (!world.isFailed) {
            Reloaded returned = reloaded(world, chunk);
            world.claim(Topic.plants, "Wild life is a function of place and time: a chunk of wild plants dropped and generated again shows the same cells at the same time, whether the body stood beside it all along or was away and came back.", stayed.layered > 0 && stayed.differing == 0 && returned.layered > 0 && returned.differing == 0, Measure.of("cells life had changed from what generation laid, body beside", stayed.layered), Measure.of("cells differing after generating again", stayed.differing), Measure.of("blocks away in between", away), Measure.of("seconds away", RELOAD_AWAY_SECONDS), Measure.of("cells life had changed, after coming back", returned.layered), Measure.of("differing after generating again", returned.differing));
        }
    }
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

enum string PLACED_BLOCK = "base:wood-planks";

struct Edited {
    ChunkId chunk;
    uint cell;
    Material kept;
}

enum Edit : ubyte {
    breaking,
    covering,
    planting,
}

bool isEditable(ref Script world, ref const Tracked tracked, Edit edit) {
    final switch (edit) {
        case Edit.breaking:
            return tracked.origin == Origin.generated && tracked.last == tracked.species;
        case Edit.covering:
            return tracked.origin == Origin.generated && tracked.last == Material.none && isStanding(world, tracked);
        case Edit.planting:
            return tracked.origin == Origin.sown && tracked.last == Material.none && isStanding(world, tracked);
    }
}

Material editedTo(ref const Script world, ref const Tracked tracked, Edit edit) {
    final switch (edit) {
        case Edit.breaking:
            return Material.none;
        case Edit.covering:
            return world.game.materialNamed(PLACED_BLOCK);
        case Edit.planting:
            return tracked.species;
    }
}

Maybe!Edited editOne(ref Script world, ref const Array!Tracked cells, Edit edit) {
    size_t index = 0;
    while (index < cells.length && !isEditable(world, cells.ptr[index], edit)) {
        index += 1;
    }
    if (index < cells.length) {
        const(Tracked)* tracked = &cells.ptr[index];
        Material placed = editedTo(world, *tracked, edit);
        world.game.world.setVoxel(tracked.chunk, coordsOfBlock(world.game, BlockSpot(tracked.chunk, tracked.cell)), placed);
        return Maybe!Edited.of(Edited(tracked.chunk, tracked.cell, placed));
    } else {
        return Maybe!Edited.init;
    }
}

void edits(ref Script world) {
    amongWild(world);
    Array!Tracked cells;
    gatherWildNear(world, cells);
    Maybe!Edited broken = editOne(world, cells, Edit.breaking);
    Maybe!Edited covered = editOne(world, cells, Edit.covering);
    Maybe!Edited planted = editOne(world, cells, Edit.planting);
    world.check(broken.exists && covered.exists && planted.exists, "in the patch of wild plants there is no standing one, no dead one, or no free cell beside one to edit");
    if (!world.isFailed) {
        Watch watch;
        uint kept = 0;
        uint samples = 0;
        double seconds = 2 * longestCycleOf(world, cells).value / lowestPaceOf(cells);
        ulong steps = cast(ulong)(seconds / WILD_STEP.value);
        foreach (step; 0 .. steps) {
            world.step(WILD_STEP);
            watchWild(world, cells, watch, Checking.alone);
            foreach (edited; [broken.value, covered.value, planted.value]) {
                if (materialOf(world, edited.chunk, edited.cell) == edited.kept) {
                    kept += 1;
                }
                samples += 1;
            }
        }
        world.claim(Topic.plants, "What the player does to a wild cell stays: a wild plant broken, planks laid where a wild plant had died and a plant set on free ground beside one keep as they were through two life cycles, while the wild cells around them come and go.", kept == samples && watch.changes > 0, Measure.of("edited cells watched, times seconds", samples), Measure.of("kept as edited", kept), Measure.of("changes of the wild cells around", watch.changes));
    }
    cells.release();
}

enum string ROCK_GROWTH = "base:rockglow";
enum string ROCKS_REGION = "lattice:rocks";
enum uint GROWTH_RINGS = 4;
enum float GROWTH_LIFT = 0.1f;
enum uint GROWTH_CYCLES = 2;

struct GrowthCount {
    uint chunks;
    uint generated;
    uint standing;
}

Maybe!Position nearestGrowth(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Maybe!SiteFrame rocks = placeOfKind(*graph, world.game.loaded, ROCKS_REGION, Sought.seed);
    world.check(rocks.exists, "no floating rocks lie in the void under spawn");
    Maybe!Position found;
    if (rocks.exists) {
        found = walk.ensureNearest(world, (*graph).ensureVertex(rocks.value), world.game.materialNamed(ROCK_GROWTH), GROWTH_RINGS);
        world.check(found.exists, "no %s grows within %u hops of the middle of the nearest floating rocks", ROCK_GROWTH.ptr, GROWTH_RINGS);
    }
    return found;
}

uint cellsOf(ref Script world, ChunkSlot slot, Material species) {
    const(Chunk)* held = world.game.world.graph.chunks.at(slot);
    uint count = 0;
    if (!held.voxels.isUniform()) {
        foreach (material; held.voxels.cells(world.game.world.graph.layout.dimension)) {
            if (material == species) {
                count += 1;
            }
        }
    }
    return count;
}

ChunkId busiestNear(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Array!NearChunk near;
    NearChunks gatherer = NearChunks(&near);
    visitCells(*graph, world.game.characterState.position, Length(LIFE_REACH_BLOCKS * world.game.blockLength().value), gatherer);
    ChunkId busiest;
    size_t most = 0;
    foreach (ref found; near.slice()) {
        ChunkId chunk = ChunkId(graph.idAt(found.slot.slot), found.slot.corner);
        WildChunk* wild = pharma(world.game).wilds.find(chunk);
        if (wild !is null && wild.plants.length + wild.beds.length > most) {
            most = wild.plants.length + wild.beds.length;
            busiest = chunk;
        }
    }
    near.release();
    return busiest;
}

enum double LEAST_TOP_DUST = 1.0 / 7;
enum double UNDER_DUST_RATIO = 4;

DustTally dustAround(ref Script world, Position growth) {
    Graph* graph = &world.game.world.graph;
    BoulderMaterials boulders = BoulderMaterials.read(world.game.loaded);
    DustTally tally;
    Maybe!BlockSpot spot = spotAt(world.game, growth);
    if (spot.exists) {
        foreach (octant; octantsOf(world.game, spot.value.chunk).chunks) {
            if (octant.exists && graph.slotOf(octant.value.node).exists) {
                tallyDustIn(world, ChunkSlot(graph.slotOf(octant.value.node).value, octant.value.corner), boulders, tally);
            }
        }
    }
    return tally;
}

GrowthCount growthAround(ref Script world, Material species) {
    Graph* graph = &world.game.world.graph;
    Array!NearChunk near;
    NearChunks gatherer = NearChunks(&near);
    visitCells(*graph, world.game.characterState.position, Length(LIFE_REACH_BLOCKS * world.game.blockLength().value), gatherer);
    GrowthCount count;
    foreach (ref found; near.slice()) {
        ChunkId chunk = ChunkId(graph.idAt(found.slot.slot), found.slot.corner);
        WildChunk* wild = pharma(world.game).wilds.find(chunk);
        count.chunks += 1;
        if (wild !is null) {
            foreach (ref plant; wild.plants.slice()) {
                if (plant.species == species) {
                    count.standing += 1;
                }
            }
            regenerate(world, chunk);
        }
        count.generated += cellsOf(world, found.slot, species);
    }
    tendWild(world.game, Time(0));
    near.release();
    return count;
}

void voidGrowth(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    settleWild(world);
    Material growth = world.game.materialNamed(ROCK_GROWTH);
    GrowthCount surface = growthAround(world, growth);
    Maybe!Position found = nearestGrowth(world);
    if (!world.isFailed) {
        world.game.placeAt(found.value, Length(GROWTH_LIFT));
        settleWild(world);
        GrowthCount rocks = growthAround(world, growth);
        world.claim(Topic.plants, "Rock growth grows on the tops of the boulders in the void and nowhere else: around a grown boulder every growth cell generated stands on the boulder's gabbro or regolith along the world's down, so the wild life takes each as a plant, and none is generated around Worlds' start.", surface.chunks > 0 && surface.generated == 0 && rocks.generated > 0 && rocks.standing == rocks.generated, Measure.of("chunks read around Worlds' start", surface.chunks), Measure.of("growth cells generated there", surface.generated), Measure.of("chunks read around the boulder", rocks.chunks), Measure.of("growth cells generated there", rocks.generated), Measure.of("of them standing on gabbro or regolith, taken as wild plants", rocks.standing));
        DustTally dust = dustAround(world, found.value);
        double topShare = shareOf(dust.dustyTops, dust.tops);
        double underShare = shareOf(dust.dustyUnders, dust.unders);
        world.claim(Topic.structures, "A boulder in the void wears pale regolith on its tops and bare dark gabbro on its steep sides and undersides: in the eight chunks around a grown boulder's vertex, more than one in seven of the boulder cells with no boulder above them along the world's down are regolith, and of those with no boulder below them, under a quarter of that share.", dust.tops > 0 && dust.unders > 0 && topShare > LEAST_TOP_DUST && underShare * UNDER_DUST_RATIO < topShare, Measure.of("boulder cells open above", dust.tops), Measure.of("regolith among them", dust.dustyTops), Measure.of("share", topShare), Measure.of("boulder cells open below", dust.unders), Measure.of("regolith among them", dust.dustyUnders), Measure.of("share", underShare));
        Array!Tracked gathered;
        gatherWild(world, gathered);
        Array!Tracked cells;
        foreach (ref tracked; gathered.slice()) {
            if (tracked.species == growth) {
                cells.append(tracked);
            }
        }
        gathered.release();
        Watch watch;
        double seconds = GROWTH_CYCLES * longestCycleOf(world, cells).value / lowestPaceOf(cells);
        watchFor(world, cells, watch, seconds);
        uint gone = seenDeadOf(cells, Origin.generated);
        uint sown = seenAliveOf(cells, Origin.sown);
        world.claim(Topic.plants, "Rock growth lives by the wild plants' rules: over two life cycles in the void, growth that generation laid dies away and new growth comes up on the free rock beside it, every one standing on gabbro or regolith.", watch.missing == 0 && gone > 0 && sown > 0 && watch.offGround == 0, Measure.of("growth generation laid", countOf(cells, Origin.generated)), Measure.of("free cells beside it", countOf(cells, Origin.sown)), Measure.of("seconds watched", seconds), Measure.of("laid growth seen dead", gone), Measure.of("growth seen come up beside it", sown), Measure.of("fewest standing at once", watch.lowest), Measure.of("most at once", watch.highest), Measure.of("standing on other ground", watch.offGround));
        Position home = world.game.characterState.position;
        ChunkId chunk = busiestNear(world);
        Reloaded stayed = reloaded(world, chunk);
        world.game.placeAt(home, Length(RELOAD_AWAY_HEIGHT));
        world.wait(RELOAD_AWAY_SECONDS, WILD_STEP);
        float away = world.game.sightingOfPosition(home).distance.value / world.game.blockLength().value;
        world.game.placeAt(home, Length(0));
        world.wait(WILD_SETTLE_SECONDS, WILD_STEP);
        world.check(world.game.world.graph.slotOf(chunk.node).exists, "the watched chunk's node is not loaded again after coming back");
        if (!world.isFailed) {
            Reloaded returned = reloaded(world, chunk);
            world.claim(Topic.plants, "Rock growth is a function of place and time like other wild life: a chunk of it dropped and generated again shows the same cells at the same time, whether the body stayed by the boulder or was away and came back.", stayed.layered > 0 && stayed.differing == 0 && returned.layered > 0 && returned.differing == 0, Measure.of("cells life had changed from what generation laid, body beside", stayed.layered), Measure.of("cells differing after generating again", stayed.differing), Measure.of("blocks away in between", away), Measure.of("cells life had changed, after coming back", returned.layered), Measure.of("differing after generating again", returned.differing));
        }
        cells.release();
    }
}

void voidHarvest(ref Script world) {
    world.defaultWorld();
    Maybe!Position found = nearestGrowth(world);
    if (!world.isFailed) {
        Material growth = world.game.materialNamed(ROCK_GROWTH);
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(GROWTH_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.game.inventory.slots[0] = Stack.init;
        world.material(1);
        world.step();
        Maybe!Material aimed = world.targetMaterial();
        bool broken = world.breakBlock();
        world.step();
        Stack held = world.game.inventory.slots[0];
        bool gained = !held.isEmpty && held.item == itemOf(growth) && held.genes.exists;
        uint before = organism(world.game).body.count;
        uint compounds = 0;
        bool eaten = false;
        if (gained) {
            compounds = world.game.pharmacy.habits.mixtureOf(growth, held.genes.value).count;
            eaten = world.eat();
        }
        uint after = organism(world.game).body.count;
        world.claim(Topic.plants, "Rock growth is picked like any wild plant: broken, it goes into the inventory with genes of its own, and eaten it puts the compounds its genes make into the body.", aimed.exists && aimed.value == growth && broken && gained && eaten && after > before, Measure.of("compounds its genes make", compounds), Measure.of("compounds in the body before eating", before), Measure.of("after", after));
    }
}

enum string HANGING_FRUIT = "base:hangfruit";
enum string HANGING_VINE = "base:hangvine";
enum string LATTICE_MATERIALS = "lattice:materials";
enum uint MOST_STRAND_CELLS = 32;

struct VineTie {
    Material tie;
}

struct Strand {
    uint above;
    uint below;
    Material ceiling;
    Material under;
}

Direction downAt(ref Script world, BlockSpot spot) {
    Graph* graph = &world.game.world.graph;
    Grounds grounds = graph.view.ensureGrounds(graph.slotOf(spot.chunk.node).value);
    Cell coords = coordsOfBlock(world.game, spot);
    uint index = 0;
    while (grounds.items[index].fill != Fill.terrain) {
        index += 1;
    }
    return downOfRising(grounds.items[index].surface.risingNeighbor(spot.chunk.corner, graph.layout, Vec3!int(coords.x, coords.y, coords.z)));
}

bool isStrandCell(ref const Script world, Material material) {
    return material == world.game.materialNamed(HANGING_VINE) || material == world.game.materialNamed(HANGING_FRUIT);
}

uint walkStrand(ref Script world, Placement from, Direction way, ref Material ended) {
    uint count = 0;
    Maybe!Held held = world.game.heldBeside(from, way);
    while (held.exists && world.isStrandCell(held.value.material) && count < MOST_STRAND_CELLS) {
        count += 1;
        held = world.game.heldBeside(held.value.at, way);
    }
    if (held.exists) {
        ended = held.value.material;
    }
    return count;
}

void voidFruit(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    Maybe!SiteFrame seed = seedUnderSpawn(*graph, Section.structured);
    world.check(seed.exists, "no vertex under a ground vertex near spawn lies in the open void");
    Maybe!Position found;
    if (seed.exists) {
        found = walk.ensureNearest(world, (*graph).ensureVertex(seed.value), world.game.materialNamed(HANGING_FRUIT), GROWTH_RINGS);
        world.check(found.exists, "no %s hangs within %u hops of the open void under spawn", HANGING_FRUIT.ptr, GROWTH_RINGS);
    }
    if (!world.isFailed) {
        Material fruit = world.game.materialNamed(HANGING_FRUIT);
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(GROWTH_LIFT));
        world.step();
        Maybe!BlockSpot spot = spotAt(world.game, found.value);
        world.check(spot.exists && materialOf(world, spot.value.chunk, spot.value.cell) == fruit, "the fruit found lies in no loaded chunk");
        if (!world.isFailed) {
            Direction down = downAt(world, spot.value);
            Placement at = Placement(spot.value.chunk, coordsOfBlock(world.game, spot.value));
            Strand strand;
            strand.above = walkStrand(world, at, opposite(down), strand.ceiling);
            strand.below = walkStrand(world, at, down, strand.under);
            Content api = contentApi(world.game.loaded);
            Material tie = bound!VineTie(&api, LATTICE_MATERIALS).tie;
            world.claim(Topic.plants, "Hanging vines grow down from what is overhead in the void, platforms and the crust's rock, and the climbing vines of the void's ways hang from the ties at their tops: from a fruit, the cells above along the world's up are vine and fruit up to a block the vine grows on or a way's tie, and the cells below end in open air.", (world.game.loaded.palette.isGroundForPlant(world.game.materialNamed(HANGING_VINE), strand.ceiling) || strand.ceiling == tie) && strand.under == Material.none, Measure.of("strand cells above the fruit", strand.above), Measure.of("strand cells below it", strand.below), Measure.of("overhead", walk.nameOf(world, Maybe!Material.of(strand.ceiling))));
            world.game.inventory.slots[0] = Stack.init;
            world.material(1);
            world.game.world.setVoxel(spot.value.chunk, at.coords, Material.none);
            world.game.collectBroken(world.game.inventory, spot.value.chunk, spot.value.cell, fruit);
            Stack held = world.game.inventory.slots[0];
            bool gained = !held.isEmpty && held.item == itemOf(fruit) && held.genes.exists;
            uint before = organism(world.game).body.count;
            uint compounds = 0;
            bool eaten = false;
            if (gained) {
                compounds = world.game.pharmacy.habits.mixtureOf(fruit, held.genes.value).count;
                eaten = world.eat();
            }
            uint after = organism(world.game).body.count;
            world.claim(Topic.plants, "A hanging fruit is picked by the harvest rules: broken, it goes into the inventory with genes of its own, and eaten it puts the compounds its genes make into the body.", gained && eaten && after > before, Measure.of("compounds its genes make", compounds), Measure.of("compounds in the body before eating", before), Measure.of("after", after));
        }
    }
}

void standOnOchre(ref Script world) {
    world.structure("ship");
    MoonWalker ochre = ontoMoonUnder(world, otherTrunkUp(world, ShipFoot.scene, SHIP_LIGHT));
    if (!world.isFailed) {
        walkMoon(world, ochre, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        float over = world.game.world.graph.view.ensurePlaneHeight(ochre.moon, ochre.at);
        world.game.placeAt(ochre.at, Length(world.game.altitude.value - over + MOON_SEA_LIFT));
        world.wait(OCHRE_LANDING_SECONDS);
        settleWild(world);
    }
}

void ochrePace(ref Script world) {
    standOnOchre(world);
    Array!Tracked cells;
    gatherWild(world, cells);
    uint generated = countOf(cells, Origin.generated);
    world.check(generated > 0, "no wild plants grow where the body stands on the Ochre");
    if (!world.isFailed) {
        Watch watch;
        float pace = lowestPaceOf(cells);
        watchFor(world, cells, watch, 2 * longestCycleOf(world, cells).value / pace);
        float life = world.game.pharmacy.habits.lifeTimeOf(cells.ptr[0].species).value;
        float plain = paceOf(PLAIN_AIR);
        float lived = cast(float)(watch.spanShares / watch.spans) * life / pace;
        float ratio = (life / plain) / lived;
        world.link(Topic.air, Topic.plants, "On an Ochre wild plants live and die faster than in plain air by the ratio of the two airs' paces: a wild life watched there from coming up to dying is a plain-air life divided by the Ochre's pace.", watch.spans > 0 && pace > plain && watch.lowestShare > 1 - WILD_SPAN_AGREES && watch.highestShare < 1 + WILD_SPAN_AGREES, Measure.of("wild plants laid around the body", generated), Measure.of("lives watched whole", watch.spans), Measure.of("pace on the Ochre", pace), Measure.of("pace of plain air", plain), Measure.of("mean life watched (seconds)", lived), Measure.of("a plain-air life (seconds)", life / plain), Measure.of("plain life over the Ochre's", ratio), Measure.of("shortest life times pace, against two growing times", cast(float) watch.lowestShare), Measure.of("longest", cast(float) watch.highestShare));
    }
    cells.release();
}

enum double QUICKENING_REDOSE = 15;
enum float QUICKENED_AGREES = 0.05f;
enum float QUICKENED_SUM_AGREES = 0.1f;
enum double WILD_NEAREST_QUICKER = 2;

struct Quickening {
    ChunkId chunk;
    LocalFrame frame;
}

struct Quickened {
    float blocksAway = 0;
    double gained = 0;
    double bornGain = 0;
    double bornFelt = 0;
    double mostGain = 0;
    uint lives;
    double seen = 0;
    double predicted = 0;
    double felt = 0;
}

struct Advances {
    uint lives;
    uint outside;
    double seen = 0;
    double predicted = 0;
    double mostApart = 0;
    float mostBreathed = 0;
    double felt = 0;
    double feltLived = 0;
}

void gatherQuickenings(ref Script world, ref Array!Quickening chunks) {
    Graph* graph = &world.game.world.graph;
    Array!NearChunk near;
    NearChunks gatherer = NearChunks(&near);
    visitCells(*graph, world.game.characterState.position, Length(LIFE_REACH_BLOCKS * world.game.blockLength().value), gatherer);
    foreach (ref found; near.slice()) {
        chunks.append(Quickening(ChunkId(graph.idAt(found.slot.slot), found.slot.corner), found.frame));
    }
    near.release();
}

size_t quickeningIndexOf(ref Array!Quickening chunks, ChunkId chunk) {
    size_t index = 0;
    while (index < chunks.length && chunks.ptr[index].chunk != chunk) {
        index += 1;
    }
    return index;
}

float blocksAwayOfTracked(ref Script world, ref const Tracked tracked, ref Array!Quickening chunks) {
    return blocksAwayOf(world.game, chunks.ptr[quickeningIndexOf(chunks, tracked.chunk)].frame, tracked.chunk, tracked.cell);
}

void gainQuickening(ref Script world, ref Array!Tracked cells, ref Array!Quickening chunks, ref Array!Quickened plants) {
    foreach (index, ref tracked; cells.slice()) {
        if (tracked.origin == Origin.generated) {
            Position at = blockPosition(world.game, tracked.chunk, tracked.cell);
            double gain = airAt(world.game, at).pressure * exhaledFrom(world.game, blocksAwayOfTracked(world, tracked, chunks)) * WILD_STEP.value;
            plants.ptr[index].gained += gain;
            plants.ptr[index].mostGain = higherOf(plants.ptr[index].mostGain, gain);
        }
    }
}

void watchQuickened(ref Script world, ref Array!Tracked cells, ref Array!Quickening chunks, ref Array!Quickened plants, ref Advances advances, double seconds, Maybe!Molecule dose) {
    double sinceDose = QUICKENING_REDOSE;
    ulong steps = cast(ulong)(seconds / WILD_STEP.value);
    foreach (step; 0 .. steps) {
        if (dose.exists && sinceDose >= QUICKENING_REDOSE) {
            organism(world.game).dose(Dose(dose.value, DOSE_SIZE, Route.injected));
            sinceDose = 0;
        }
        advances.mostBreathed = higherOf(advances.mostBreathed, exhaledFrom(world.game, 0));
        if (exhaledFrom(world.game, 0) > 0) {
            advances.felt += WILD_STEP.value;
        }
        gainQuickening(world, cells, chunks, plants);
        world.step(WILD_STEP);
        sinceDose += WILD_STEP.value;
        foreach (index, ref tracked; cells.slice()) {
            Material now = materialOf(world, tracked.chunk, tracked.cell);
            Quickened* plant = &plants.ptr[index];
            if (tracked.origin == Origin.generated && now != tracked.last && now == tracked.species) {
                tracked.born = Maybe!Time.of(world.time());
                plant.bornGain = plant.gained;
                plant.bornFelt = advances.felt;
            } else if (tracked.origin == Origin.generated && now != tracked.last && tracked.born.exists && dose.exists) {
                double seen = world.game.pharmacy.habits.lifeTimeOf(tracked.species).value - (world.time() - tracked.born.value).value * tracked.pace;
                double predicted = plant.gained - plant.bornGain;
                double apart = higherOf(seen - predicted, predicted - seen);
                advances.lives += 1;
                advances.feltLived += advances.felt - plant.bornFelt;
                advances.seen += seen;
                advances.predicted += predicted;
                advances.mostApart = higherOf(advances.mostApart, apart);
                if (apart > 2 * tracked.pace * WILD_STEP.value + plant.mostGain + QUICKENED_AGREES * predicted) {
                    advances.outside += 1;
                }
                plant.lives += 1;
                plant.seen += seen;
                plant.predicted += predicted;
                plant.felt += advances.felt - plant.bornFelt;
            }
            tracked.last = now;
        }
    }
}

size_t nearestQuickenedOf(ref const Array!Tracked cells, ref const Array!Quickened plants) {
    size_t nearest = cells.length;
    foreach (index, ref plant; plants.slice()) {
        if (cells.ptr[index].origin == Origin.generated && plant.lives > 0 && plant.felt > 0 && (nearest == cells.length || plant.blocksAway < plants.ptr[nearest].blocksAway)) {
            nearest = index;
        }
    }
    return nearest;
}

void keepNearChunks(ref Script world, ref Array!Tracked cells, ref Array!Quickening chunks) {
    Array!ChunkId near;
    foreach (ref tracked; cells.slice()) {
        size_t index = quickeningIndexOf(chunks, tracked.chunk);
        if (tracked.origin == Origin.generated && index < chunks.length && blocksAwayOf(world.game, chunks.ptr[index].frame, tracked.chunk, tracked.cell) < world.game.pharmacy.drives.exhaledReach()) {
            near.append(tracked.chunk);
        }
    }
    Array!Tracked kept;
    foreach (ref tracked; cells.slice()) {
        size_t index = 0;
        while (index < near.length && near.ptr[index] != tracked.chunk) {
            index += 1;
        }
        if (index < near.length) {
            kept.append(tracked);
        }
    }
    cells.release();
    cells = kept;
    near.release();
}

void standByWild(ref Script world) {
    Array!Tracked cells;
    gatherWild(world, cells);
    Maybe!Position nearest;
    float least = float.infinity;
    foreach (ref tracked; cells.slice()) {
        if (tracked.origin == Origin.generated) {
            Position at = blockPosition(world.game, tracked.chunk, tracked.cell);
            float away = world.game.sightingOfPosition(at).distance.value;
            if (away < least) {
                least = away;
                nearest = Maybe!Position.of(at);
            }
        }
    }
    cells.release();
    world.check(nearest.exists, "no wild plant grows where the body lands on the Ochre");
    if (nearest.exists) {
        world.game.placeAt(nearest.value, world.game.blockLength());
        settleWild(world);
    }
}

void quickened(ref Script world) {
    standOnOchre(world);
    standByWild(world);
    Organism* body = &organism(world.game);
    const(Drives)* drives = &world.game.pharmacy.drives;
    size_t receptor = 0;
    while (receptor < body.receptors.length && !drives.catalysts.ptr[0].isOn(body.receptors.ptr[receptor])) {
        receptor += 1;
    }
    world.check(drives.catalysts.length > 0 && receptor < body.receptors.length, "no receptor of the body drives what it breathes out");
    Array!Tracked cells;
    Array!Quickening chunks;
    gatherWild(world, cells);
    gatherQuickenings(world, chunks);
    keepNearChunks(world, cells, chunks);
    world.check(countOf(cells, Origin.generated) > 0, "no wild plant grows within the reach of the body's breath where it stands on the Ochre");
    if (!world.isFailed) {
        double seconds = longestCycleOf(world, cells).value / lowestPaceOf(cells);
        float pace = lowestPaceOf(cells);
        Array!Quickened plants;
        foreach (ref tracked; cells.slice()) {
            Quickened plant;
            plant.blocksAway = blocksAwayOfTracked(world, tracked, chunks);
            plants.append(plant);
        }
        Advances plain;
        Advances quick;
        watchQuickened(world, cells, chunks, plants, plain, seconds, Maybe!Molecule.init);
        watchQuickened(world, cells, chunks, plants, quick, seconds, Maybe!Molecule.of(quickeningMolecule(*body, receptor)));
        size_t nearest = nearestQuickenedOf(cells, plants);
        world.check(nearest < cells.length, "no wild plant near the dosed body ended a life it had lived while the drug was felt");
        if (!world.isFailed) {
            Quickened* near = &plants.ptr[nearest];
            double nearSeen = 1 + near.seen / (pace * near.felt);
            double nearPredicted = 1 + near.predicted / (pace * near.felt);
            world.link(Topic.body, Topic.plants, "A body breathing out catalysis quickens each wild plant around it as it quickens a planted one at the same distance: while the drug is felt every wild life near the dosed body ends sooner by the growth the catalysis breathed out at that plant added, so the nearest wild plant runs several times its place's pace.", quick.lives > 0 && quick.seen > 0 && quick.feltLived > 0 && quick.outside == 0 && nearSeen > WILD_NEAREST_QUICKER && quick.seen > quick.predicted * (1 - QUICKENED_SUM_AGREES) && quick.seen < quick.predicted * (1 + QUICKENED_SUM_AGREES), Measure.of("wild plants laid in the chunks within its breath", countOf(cells, Origin.generated)), Measure.of("pace of the place", pace), Measure.of("lives ended near the dosed body", quick.lives), Measure.of("lives off their own plant's prediction by more than the allowance", quick.outside), Measure.of("seconds the drug was felt", quick.felt), Measure.of("nearest wild plant's blocks from the body", near.blocksAway), Measure.of("its pace while the drug was felt, against the place's", nearSeen), Measure.of("predicted from the catalysis at it", nearPredicted), Measure.of("growth they were ahead of the place's pace (pace-seconds, summed)", quick.seen), Measure.of("growth the breathed catalysis gives (summed)", quick.predicted), Measure.of("their pace while the drug was felt, against the place's", 1 + quick.seen / (pace * quick.feltLived)), Measure.of("largest difference for one life (pace-seconds)", quick.mostApart), Measure.of("most catalysis breathed out", quick.mostBreathed));
        }
        plants.release();
    }
    chunks.release();
    cells.release();
}
