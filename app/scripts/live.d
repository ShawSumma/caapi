module app.scripts.live;

import core.stdc.math : fabs;
import app.probes : UnloadedCount, isLoadedAround, probeFrameDrift, unloadedWithin;
import app.script : Script, StepHook, degrees;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.tests : ONSET_STEP_SECONDS;
import walk = app.scripts.walk;
import base.maybe : Maybe, MaybeIndex;
import base.names : textFor;
import base.numbers : lowerOf;
import base.units : Length;
import base.vector3 : Vec3, dot, scaled;
import client.streaming : Pacing;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.graph : Graph, NodeId;
import common.node : ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.worldgen.horospheres : ROOT, ensurePlaneIn;
import contract.material : Material;
import geometry.lorentz : Shift = Motion;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.keys : Key;

enum double DRIFT_CLIMB_SECONDS = 2;
enum uint DRIFT_LEGS = 6;
enum float DRIFT_LEG_DISTANCE = 1.0f;
enum Length DRIFT_RADIUS = Length(2.0f);
enum float MOST_DRIFT = 1e-3f;

void liveDrift(ref Script world) {
    world.live();
    world.mode(MovementMode.fly);
    world.press(DRIFT_CLIMB_SECONDS, Key.jump);
    foreach (leg; 0 .. DRIFT_LEGS) {
        world.press(DRIFT_LEG_DISTANCE / walk.FLY_SPEED, Key.forward);
        float drift = world.probeFrameDrift(DRIFT_RADIUS).value;
        world.claim(Topic.world, "However far the player flies, cells are drawn where they are.", drift < MOST_DRIFT, Measure.of("flown", (leg + 1) * DRIFT_LEG_DISTANCE), Measure.of("largest offset", drift));
    }
}

enum uint REMADE_CELLS = 24;

void liveRemade(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.live();
    world.mode(MovementMode.noclip);
    travel(world, Key.forward);
    Graph* graph = &world.game.world.graph;
    Position there = world.game.characterState.position;
    Vec3!float up = world.game.characterState.up;
    float block = world.game.blockLength().value;
    BlockSpot[REMADE_CELLS] spots;
    Material[REMADE_CELLS] first;
    uint kept = 0;
    foreach (index; 0 .. REMADE_CELLS) {
        Position at = (*graph).ensureNormalized(Position(there.node, (there.local * Shift!float.shift(up.scaled((cast(int) index - cast(int) REMADE_CELLS / 2) * block))).orthonormalized()));
        Maybe!BlockSpot spot = spotAt(world.game, at);
        if (spot.exists && world.game.materialAt(spot.value.chunk, spot.value.cell).exists) {
            spots[kept] = spot.value;
            first[kept] = world.game.materialAt(spot.value.chunk, spot.value.cell).value;
            kept += 1;
        }
    }
    world.check(kept > 0, "no loaded cell around the body %.0f units from the start", EDIT_AWAY);
    if (!world.isFailed) {
        travel(world, Key.back);
        double waited = 0;
        while (!world.isFailed && world.game.materialAt(spots[0].chunk, spots[0].cell).exists && waited < MOST_EVICTION_SECONDS) {
            world.wait(ONSET_STEP_SECONDS);
            waited += ONSET_STEP_SECONDS;
        }
        bool dropped = !world.game.materialAt(spots[0].chunk, spots[0].cell).exists;
        travel(world, Key.forward);
        uint missing = 0;
        double loading = 0;
        while (!world.isFailed && !world.game.materialAt(spots[kept - 1].chunk, spots[kept - 1].cell).exists && loading < MOST_EVICTION_SECONDS) {
            world.wait(ONSET_STEP_SECONDS);
            loading += ONSET_STEP_SECONDS;
        }
        uint differing = 0;
        uint solid = 0;
        foreach (index; 0 .. kept) {
            Maybe!Material again = world.game.materialAt(spots[index].chunk, spots[index].cell);
            if (!again.exists || again.value != first[index]) {
                differing += 1;
            }
            if (!again.exists) {
                missing += 1;
            }
            if (first[index] != Material.none) {
                solid += 1;
            }
        }
        world.claim(Topic.world, "Ground left far behind is dropped, and made again the same when the body comes back: on a flat world, every cell sampled in a column through the ground twelve units from the start is what it was.", dropped && differing == 0 && solid > 0 && solid < kept, Measure.of("not loaded again", missing), Measure.of("dropped while away", dropped), Measure.of("cells compared", kept), Measure.of("solid among them", solid), Measure.of("differing", differing));
    }
}

enum float HOLLOW_RADIUS = 4.5f;
enum double MOST_HOLLOW_LOAD_SECONDS = 600;

void liveHollow(ref Script world) {
    world.structure("hollow");
    world.game.world.renderRadius = HOLLOW_RADIUS;
    world.live();
    world.game.pacing = Pacing.budgeted;
    double waited = 0;
    do {
        world.wait(ONSET_STEP_SECONDS);
        waited += ONSET_STEP_SECONDS;
    } while (!world.isFailed && !world.game.world.isWorldgenSettled() && waited < MOST_HOLLOW_LOAD_SECONDS);
    world.claim(Topic.world, "A world with nothing to paint finishes loading: around a body standing in the hollow everything in reach is made.", world.game.world.isWorldgenSettled(), Measure.of("seconds of play waited", waited), Measure.of("nodes in reach", world.game.world.cachedNodes.length), Measure.of("scanned", world.game.world.streamer.scanCursor), Measure.of("waiting on a building", world.game.world.streamer.waiting.length), Measure.of("being made", world.game.world.streamer.inFlight), Measure.of("light worked out", world.game.world.graph.chunks.isLit()), Measure.of("reach cut by", world.game.world.radiusCut));
}

enum float EDIT_AWAY = 12.0f;
enum float EDIT_RISE = 0.5f;
enum double EDIT_LOAD_SECONDS = 3;
enum double EDIT_AHEAD_DEGREES = 30;
enum double MOST_EVICTION_SECONDS = 30;

void travel(ref Script world, Key along) {
    world.press(EDIT_RISE / walk.NOCLIP_SPEED, Key.jump);
    world.press(EDIT_AWAY / walk.NOCLIP_SPEED, along);
    world.press(EDIT_RISE / walk.NOCLIP_SPEED, Key.sink);
    world.wait(EDIT_LOAD_SECONDS);
}

Maybe!Material storedAt(ref Script world, Placement placement) {
    const(Graph)* graph = &world.game.world.graph;
    MaybeIndex!uint slot = graph.slotOf(placement.chunk.node);
    if (slot.exists && graph.chunks.at(ChunkSlot(slot.value, placement.chunk.corner)).state == ChunkState.populated) {
        return Maybe!Material.of(graph.chunks.at(ChunkSlot(slot.value, placement.chunk.corner)).voxels.at(cellIndex(graph.layout.dimension, placement.coords.x, placement.coords.y, placement.coords.z)));
    } else {
        return Maybe!Material.init;
    }
}

void liveEditKept(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.live();
    world.mode(MovementMode.noclip);
    travel(world, Key.forward);
    world.look(degrees(0), degrees(EDIT_AHEAD_DEGREES));
    Maybe!Placement target = world.game.world.placementTarget();
    world.check(target.exists && world.placeBlock(), "could not place the block to keep");
    if (!world.isFailed) {
        NodeId edited = target.value.chunk.node;
        Maybe!Material placed = world.targetMaterial();
        world.look(degrees(0), degrees(-EDIT_AHEAD_DEGREES));
        travel(world, Key.back);
        double waited = 0;
        while (!world.isFailed && world.game.world.graph.slotOf(edited).exists && waited < MOST_EVICTION_SECONDS) {
            world.wait(ONSET_STEP_SECONDS);
            waited += ONSET_STEP_SECONDS;
        }
        world.check(!world.game.world.graph.slotOf(edited).exists, "the edited node is still loaded %.0f s after going %.0f back toward the root, so nothing was evicted", MOST_EVICTION_SECONDS, EDIT_AWAY);
        travel(world, Key.forward);
        Maybe!Material back = storedAt(world, target.value);
        const(char)[] before = walk.nameOf(world, placed);
        const(char)[] after = walk.nameOf(world, back);
        world.claim(Topic.world, "A block the player placed is still there after its cell was dropped and made again.", placed.exists && back.exists && back.value == placed.value, Measure.of("placed", before), Measure.of("found afterwards", after));
    }
}

enum double FAR_CLIMB_SECONDS = 2;
enum uint FAR_LEGS = 8;
enum float FAR_LEG_DISTANCE = 4.0f;
enum float ALTITUDE_DRIFT = 0.01f;
enum float MOST_PROBE_DEPTH = 2.0f;
enum double AWAY_FROM_TREE_DEGREES = 180;
enum Length CLOSE = Length(0.5f);

struct Probe {
    Maybe!Material below;
    float depth = 0;
}

Probe groundBelow(ref Script world) {
    uint mostSteps = cast(uint)(MOST_PROBE_DEPTH / (walk.NOCLIP_SPEED * world.timestep.value) + 0.999f);
    Maybe!Material below = walk.lookBelow(world);
    uint steps = 0;
    world.hold(Key.sink);
    while (!world.isFailed && !below.exists && steps < mostSteps) {
        world.step();
        steps += 1;
        below = walk.lookBelow(world);
    }
    world.release(Key.sink);
    world.hold(Key.jump);
    foreach (_; 0 .. steps) {
        world.step();
    }
    world.release(Key.jump);
    return Probe(below, steps * walk.NOCLIP_SPEED * world.timestep.value);
}

enum float STRAIGHT_PULL = 0.9999f;
enum uint LEAST_STRAIGHT_LEGS = FAR_LEGS / 2;

void pullHook(ref Script world, void* context) {
    float* least = cast(float*) context;
    Graph* graph = &world.game.world.graph;
    Position at = world.game.characterState.position;
    *least = lowerOf(*least, world.game.characterState.up.dot(graph.view.ensurePlaneIn(ROOT, graph.slotOf(at.node).value).upAt(at.local)));
}

void liveFar(ref Script world) {
    world.live();
    world.look(degrees(AWAY_FROM_TREE_DEGREES), degrees(0));
    world.mode(MovementMode.fly);
    world.press(FAR_CLIMB_SECONDS, Key.jump);
    world.mode(MovementMode.noclip);
    uint straight = 0;
    foreach (leg; 0 .. FAR_LEGS) {
        float start = world.altitude().value;
        float pull = 1;
        world.onStep(StepHook(&pullHook, &pull));
        world.press(FAR_LEG_DISTANCE / walk.NOCLIP_SPEED, Key.forward);
        world.onStep(StepHook.init);
        float altitude = world.altitude().value;
        UnloadedCount unloaded = world.unloadedWithin(CLOSE);
        Probe probe = groundBelow(world);
        world.check((pull < STRAIGHT_PULL || fabs(altitude - start) < ALTITUDE_DRIFT) && probe.below.exists, "after %.0f units: altitude %.3f from %.3f, the pull straight down to a cosine of %.6f, %u fresh %u generating %u nodes missing, %s below within %.2f", (leg + 1) * FAR_LEG_DISTANCE, altitude, start, pull, unloaded.fresh, unloaded.generating, unloaded.missingNodes, textFor(probe.below.exists, "something", "nothing"), probe.depth);
        if (!(pull < STRAIGHT_PULL)) {
            straight += 1;
        }
    }
    world.link(Topic.movement, Topic.world, "Flying far and fast over Worlds, there is always ground loaded below the body, and it holds its height wherever nothing it passes bends the pull.", !world.isFailed && straight >= LEAST_STRAIGHT_LEGS, Measure.of("legs flown", FAR_LEGS), Measure.of("of them with the pull straight down", straight), Measure.of("each this long", FAR_LEG_DISTANCE));
}

enum uint FLY_SECONDS = 40;
enum uint NOCLIP_SECONDS = 30;
enum float LEAST_FLY_FRACTION = 0.9f;
enum double FLY_CLIMB_SECONDS = 5;

void checkClose(ref Script world, const(char)* what, uint second) {
    UnloadedCount unloaded = world.unloadedWithin(CLOSE);
    world.check(unloaded.fresh + unloaded.dropped == 0, "%s, second %u: %u fresh and %u dropped chunks right around the body (%u generating, %u waiting for a building, %u nodes missing)", what, second, unloaded.fresh, unloaded.dropped, unloaded.generating, unloaded.awaitingBuilding, unloaded.missingNodes);
}

void liveFly(ref Script world) {
    world.live();
    world.look(degrees(AWAY_FROM_TREE_DEGREES), degrees(0));
    world.mode(MovementMode.fly);
    world.press(FLY_CLIMB_SECONDS, Key.jump);
    foreach (second; 1 .. FLY_SECONDS + 1) {
        float before = world.traveled().value;
        world.press(1, Key.forward);
        float flown = world.traveled().value - before;
        world.check(flown >= LEAST_FLY_FRACTION * walk.FLY_SPEED, "flew %.3f in second %u, %s at altitude %.3f", flown, second, textFor(world.isLoaded(), "loaded", "not loaded"), world.altitude().value);
        checkClose(world, "flying", second);
    }
    world.mode(MovementMode.walk);
    world.wait(walk.LANDING_SECONDS);
    world.check(world.isLoaded(), "landed where the world is loaded");
    world.mode(MovementMode.noclip);
    foreach (second; 1 .. NOCLIP_SECONDS + 1) {
        float before = world.traveled().value;
        world.press(1, Key.forward);
        world.check(world.traveled().value - before >= LEAST_FLY_FRACTION * walk.NOCLIP_SPEED, "noclip moved %.3f in second %u", world.traveled().value - before, second);
        checkClose(world, "noclip", second);
    }
    world.link(Topic.movement, Topic.world, "Flying, and then noclipping, the world keeps up: every second the body covers nearly its full speed, and the chunks right around it are never missing.", !world.isFailed, Measure.of("seconds flown", FLY_SECONDS), Measure.of("seconds noclipped", NOCLIP_SECONDS));
}
