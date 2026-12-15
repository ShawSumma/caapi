module app.scripts.wilds;

import core.stdc.stdlib : free, malloc;
import app.script : Script, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.tests : MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES, MOON_SEA_LIFT, MoonWalker, OCHRE_LANDING_SECONDS, SHIP_LIGHT, ShipFoot, ontoMoonUnder, otherTrunkUp, quickeningMolecule, walkMoon;
import walk = app.scripts.walk;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.units : Length, Time;
import client.arrivals : generateNow;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.character.features : LocalFrame, visitCells;
import common.graph : Graph;
import common.node : Chunk, ChunkId, ChunkSlot, ChunkState, cellCount;
import common.position : Position;
import common.worldgen.horospheres : ensurePlaneHeight;
import geometry.cube : Cell, Direction;
import plugins.api.api : Material;
import plugins.game.air : PLAIN_AIR, airAt, paceOf;
import plugins.game.around : BlockSpot, coordsOfBlock;
import plugins.pharmacology.drives : catalystDrives, exhaledReach;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.life : LIFE_REACH_BLOCKS, NearChunk, NearChunks, WildChunk, blocksAwayOf, cycleTime, tendWild;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.organism : Dose, Organism;
import plugins.pharmacology.player : DOSE_SIZE, GROWN_SECONDS, LIFE_GROWINGS, blockPosition, exhaledFrom, isGroundAt, organism, pharma;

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
    Direction down;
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
            cells.append(Tracked(chunk, plant.cell, plant.species, plant.down, Origin.generated, wild.pace, materialOf(world, chunk, plant.cell)));
        }
        foreach (ref bed; wild.beds.slice()) {
            cells.append(Tracked(chunk, bed.cell, bed.species, bed.down, Origin.sown, wild.pace, materialOf(world, chunk, bed.cell)));
        }
    }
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
    return isGroundAt(world.game.heldBeside(Placement(tracked.chunk, coords), tracked.down), tracked.species);
}

void watchWild(ref Script world, ref Array!Tracked cells, ref Watch watch, Checking checking) {
    uint alive = 0;
    float life = (GROWN_SECONDS * LIFE_GROWINGS).value;
    foreach (ref tracked; cells.slice()) {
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
                    } else if (tracked.born.exists) {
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
    ulong perCycle = cast(ulong)(cycleTime().value / lowestPaceOf(cells) / WILD_STEP.value);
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

void patch(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    settleWild(world);
    Array!Tracked cells;
    gatherWild(world, cells);
    uint generated = countOf(cells, Origin.generated);
    world.check(generated >= LEAST_WILD_PLANTS, "only %u wild plants were found around Worlds' start", generated);
    if (!world.isFailed) {
        Watch watch;
        double seconds = WILD_CYCLES * cycleTime().value / lowestPaceOf(cells);
        ulong samples = cast(ulong)(seconds / WILD_STEP.value);
        watchFor(world, cells, watch, seconds);
        float mean = cast(float)(watch.aliveSum / (cast(double) samples * generated));
        float lowest = cast(float)(watch.lowestCycle / generated);
        float highest = cast(float)(watch.highestCycle / generated);
        uint gone = seenDeadOf(cells, Origin.generated);
        uint sown = seenAliveOf(cells, Origin.sown);
        world.claim(Topic.plants, "Wild plants live and die where they stand: around Worlds' start over six of their life cycles, plants that generation laid die away and new ones come up on the free ground beside them, the count standing, averaged over each cycle, staying near what generation laid, and every one standing on ground its kind grows on.", watch.missing == 0 && gone > 0 && sown > 0 && watch.offGround == 0 && mean > 1 - WILD_MEAN_BAND && mean < 1 + WILD_MEAN_BAND && lowest > 1 - WILD_CYCLE_BAND && highest < 1 + WILD_CYCLE_BAND, Measure.of("plants generation laid", generated), Measure.of("free cells beside them", countOf(cells, Origin.sown)), Measure.of("seconds watched", seconds), Measure.of("laid plants seen dead", gone), Measure.of("plants seen come up beside them", sown), Measure.of("mean standing against laid", mean), Measure.of("least cycle's mean", lowest), Measure.of("most cycle's mean", highest), Measure.of("fewest standing at once", watch.lowest), Measure.of("most at once", watch.highest), Measure.of("standing on other ground", watch.offGround));
        float life = (GROWN_SECONDS * LIFE_GROWINGS).value;
        float meanShare = cast(float)(watch.spanShares / watch.spans);
        world.claim(Topic.plants, "A wild plant lives as long as a planted one, two growing times at its place's pace: every life watched from coming up to dying, times the pace, is that long.", watch.spans > 0 && watch.lowestShare > 1 - WILD_SPAN_AGREES && watch.highestShare < 1 + WILD_SPAN_AGREES, Measure.of("lives watched whole", watch.spans), Measure.of("a life at plain pace (seconds)", life), Measure.of("pace there", lowestPaceOf(cells)), Measure.of("mean life times pace, against that", meanShare), Measure.of("shortest", cast(float) watch.lowestShare), Measure.of("longest", cast(float) watch.highestShare));
    }
    cells.release();
}

ChunkId busiestOf(ref Script world) {
    ChunkId busiest;
    size_t most = 0;
    foreach (ref const chunk, ref wild; pharma(world.game).wilds) {
        if (wild.plants.length + wild.beds.length > most) {
            most = wild.plants.length + wild.beds.length;
            busiest = chunk;
        }
    }
    return busiest;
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
    world.defaultWorld();
    walk.spawn(world);
    settleWild(world);
    Position home = world.game.characterState.position;
    world.wait(RELOAD_LIVED_SECONDS, WILD_STEP);
    ChunkId chunk = busiestOf(world);
    world.check(pharma(world.game).wilds.find(chunk) !is null, "no wild plants live around Worlds' start");
    if (!world.isFailed) {
        Reloaded stayed = reloaded(world, chunk);
        world.game.placeAt(home, Length(RELOAD_AWAY_HEIGHT));
        world.wait(RELOAD_AWAY_SECONDS, WILD_STEP);
        float away = world.game.sightingOfPlace(home).distance.value / world.game.blockLength().value;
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
enum double HALF_LIFE_SECONDS = (GROWN_SECONDS * LIFE_GROWINGS).value / 2;
enum double PATCH_PITCH = 65;

void patchView(double later)(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    settleWild(view);
    ChunkId chunk = busiestOf(view);
    WildChunk* wild = pharma(view.game).wilds.find(chunk);
    view.check(wild !is null, "no wild plants live around Worlds' start");
    if (!view.isFailed) {
        view.game.placeAt(blockPosition(view.game, chunk, wild.plants.ptr[0].cell), Length(PATCH_LIFT_BLOCKS * view.game.blockLength().value));
        view.look(degrees(0), degrees(PATCH_PITCH));
        view.wait(later, WILD_STEP);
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

Material editedTo(ref const Tracked tracked, Edit edit) {
    final switch (edit) {
        case Edit.breaking:
            return Material.none;
        case Edit.covering:
            return materialNamed(PLACED_BLOCK);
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
        Material placed = editedTo(*tracked, edit);
        world.game.world.setVoxel(tracked.chunk, coordsOfBlock(world.game, BlockSpot(tracked.chunk, tracked.cell)), placed);
        return Maybe!Edited.of(Edited(tracked.chunk, tracked.cell, placed));
    } else {
        return Maybe!Edited.init;
    }
}

void edits(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    settleWild(world);
    Array!Tracked cells;
    gatherWild(world, cells);
    Maybe!Edited broken = editOne(world, cells, Edit.breaking);
    Maybe!Edited covered = editOne(world, cells, Edit.covering);
    Maybe!Edited planted = editOne(world, cells, Edit.planting);
    world.check(broken.exists && covered.exists && planted.exists, "around Worlds' start there is no standing wild plant, no dead one, or no free cell beside one to edit");
    if (!world.isFailed) {
        Watch watch;
        uint kept = 0;
        uint samples = 0;
        double seconds = 2 * cycleTime().value / lowestPaceOf(cells);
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
        watchFor(world, cells, watch, 2 * cycleTime().value / pace);
        float life = (GROWN_SECONDS * LIFE_GROWINGS).value;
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
            plants.ptr[index].gained += airAt(world.game, at).pressure * exhaledFrom(world.game, blocksAwayOfTracked(world, tracked, chunks)) * WILD_STEP.value;
        }
    }
}

void watchQuickened(ref Script world, ref Array!Tracked cells, ref Array!Quickening chunks, ref Array!Quickened plants, ref Advances advances, double seconds, Maybe!Molecule dose) {
    float life = (GROWN_SECONDS * LIFE_GROWINGS).value;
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
                double seen = life - (world.time() - tracked.born.value).value * tracked.pace;
                double predicted = plant.gained - plant.bornGain;
                double apart = higherOf(seen - predicted, predicted - seen);
                advances.lives += 1;
                advances.feltLived += advances.felt - plant.bornFelt;
                advances.seen += seen;
                advances.predicted += predicted;
                advances.mostApart = higherOf(advances.mostApart, apart);
                if (apart > 2 * tracked.pace * WILD_STEP.value + QUICKENED_AGREES * predicted) {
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
        if (tracked.origin == Origin.generated && index < chunks.length && blocksAwayOf(world.game, chunks.ptr[index].frame, tracked.chunk, tracked.cell) < exhaledReach()) {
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

void quickened(ref Script world) {
    standOnOchre(world);
    Organism* body = &organism(world.game);
    size_t receptor = 0;
    while (receptor < body.receptors.length && !catalystDrives.ptr[0].isOn(body.receptors.ptr[receptor])) {
        receptor += 1;
    }
    world.check(catalystDrives.length > 0 && receptor < body.receptors.length, "no receptor of the body drives what it breathes out");
    Array!Tracked cells;
    Array!Quickening chunks;
    gatherWild(world, cells);
    gatherQuickenings(world, chunks);
    keepNearChunks(world, cells, chunks);
    world.check(countOf(cells, Origin.generated) > 0, "no wild plant grows within the reach of the body's breath where it stands on the Ochre");
    if (!world.isFailed) {
        double seconds = cycleTime().value / lowestPaceOf(cells);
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
