module app.stress;

import core.stdc.stdio : FILE, fflush, fprintf;
import base.clock : nowMilliseconds;
import base.crash : reportHangAfter;
import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.splitmix : SplitMix;
import base.units : Angle, Length, Time;
import base.vector3 : Vec3, ZERO_VECTOR, cross, magnitude, plus, rejectAlong, scaled;
import core.stdc.math : cosf, sinf, sqrtf;
import common.character.controller : CharacterInput, perpendicularTo, regionReach;
import common.character.features : Features;
import app.linked : LINKAGE;
import client.arguments : ExitStatus, exitStatus;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import client.tasks : usableWorkers;
import client.world : Placement;
import common.character.controller : CharacterState;
import common.position : Position;
import common.worldgen.generation : Worldgen;
import common.worldgen.gravity : gravityAt;
import contract.flags : Flags;
import contract.material : Material;
import geometry.lorentz : Motion;
import plugins.crafting.inventory : STACK_LIMIT, Stack;
import plugins.crafting.items : Item, itemNamed;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.game.clones : Clone, CloneFrame, Tape, keepClone;
import plugins.game.config : ClientConfig;
import plugins.game.game : ChunkSupply, Game;
import plugins.game.keys : FrameInput, Key;
import plugins.game.restart : restartGame;
import plugins.game.tags : Placer;

enum uint STRESS_EDITS = 20000;
enum uint STRESS_BATCH = 5000;
enum uint STRESS_HANG_SECONDS = 400;
enum float STRESS_EDIT_BLOCKS = 20;
enum uint STRESS_CLONES = 243;
enum float STRESS_SPREAD = 2.4f;
enum uint STRESS_TAPE_FRAMES = 120;
enum uint STRESS_TAPE_PLACE_EVERY = 4;
enum Time STRESS_STEP = Time(1.0f / 60);
enum uint STRESS_STEPS = 120;
enum uint STRESS_COLLECT_ROUNDS = 20;
enum ulong STRESS_SALT = 0x5354_5245;
enum string STRESS_BLOCK = "base:wood-planks";
enum float STRESS_SPREAD_BLOCKS = 15;
enum float STRESS_WALK_BLOCKS = 10;
enum float STRESS_STANDING_LIFT = 1;
enum float STRESS_FALLING_LIFT = 20;
enum float STRESS_LOOK_DOWN = 0.6f;

Position offsetFrom(ref Game game, Position from, ref SplitMix rng, float blocks) {
    float reach = game.blockLength().value * blocks;
    Vec3!float offset = Vec3!float((rng.roll() * 2 - 1) * reach, (rng.roll() * 2 - 1) * reach, (rng.roll() * 2 - 1) * reach);
    return game.world.graph.ensureNormalized(Position(from.node, (from.local * Motion!float.shift(offset)).orthonormalized()));
}

struct EditTally {
    uint placed;
    uint broken;
    uint missed;
}

EditTally editAround(FILE* output, ref Game game, Position base, Item block, ref SplitMix rng) {
    EditTally tally;
    double batchStart = nowMilliseconds();
    foreach (edit; 0 .. STRESS_EDITS) {
        if (edit % STRESS_BATCH == 0 && edit > 0) {
            fprintf(output, "bench-edits player batch to %u: %.1fms, %zu edited cells kept\n", edit, nowMilliseconds() - batchStart, game.world.graph.edits.cellCount);
            fflush(output);
            batchStart = nowMilliseconds();
        }
        Position at = offsetFrom(game, base, rng, STRESS_EDIT_BLOCKS);
        game.generateWithin(at, Length(0));
        Maybe!BlockSpot spot = spotAt(game, at);
        Maybe!Material there;
        if (spot.exists) {
            there = game.materialAt(spot.value.chunk, spot.value.cell);
        }
        if (!there.exists) {
            tally.missed += 1;
        } else {
            Placement placement = Placement(spot.value.chunk, coordsOfBlock(game, spot.value));
            if (there.value == Material.none && game.world.setVoxel(placement.chunk, placement.coords, block.block)) {
                game.settlePlaced(Stack(block, 1), block.block, placement, Placer.init);
                tally.placed += 1;
            } else if (there.value != Material.none && game.world.setVoxel(placement.chunk, placement.coords, Material.none)) {
                game.collectBroken(game.inventory, spot.value.chunk, spot.value.cell, there.value);
                tally.broken += 1;
            } else {
                tally.missed += 1;
            }
        }
    }
    return tally;
}

Tape busyTape(ref Game game, Angle heading) {
    Tape tape = Tape(game.characterState, game.camera, game.character);
    Flags!Key walking;
    walking.set(Key.forward);
    walking.set(Key.mine);
    foreach (frame; 0 .. STRESS_TAPE_FRAMES) {
        Angle pitch = Angle(0);
        Angle yaw = Angle(0);
        if (frame == 0) {
            pitch = Angle(STRESS_LOOK_DOWN);
            yaw = heading;
        }
        CloneFrame made = CloneFrame(STRESS_STEP, yaw, pitch, walking);
        if (frame % STRESS_TAPE_PLACE_EVERY == 0) {
            made.placed = game.crafting.items.itemNamed(STRESS_BLOCK).value;
        }
        tape.frames.append(made);
    }
    return tape;
}

ulong digestOf(ulong digest, ref const CharacterState state) {
    ulong folded = digest;
    folded = folded * FIBONACCI_MULTIPLIER + state.position.node.toHash();
    foreach (column; state.position.local.m.c) {
        foreach (value; column) {
            folded = folded * FIBONACCI_MULTIPLIER + *cast(const(uint)*) &value;
        }
    }
    foreach (axis; 0 .. 3) {
        float speed = state.velocity[axis];
        folded = folded * FIBONACCI_MULTIPLIER + *cast(const(uint)*) &speed;
    }
    return folded;
}

ulong bodiesDigest(ref const Game game) {
    ulong digest = digestOf(0, game.characterState);
    foreach (clone; game.clones.slice()) {
        digest = digestOf(digest, clone.state);
    }
    return digest;
}

Position spreadStart(ref Game game, uint index, float lift) {
    CharacterState home = game.characterState;
    Vec3!float up = home.up;
    Vec3!float across = perpendicularTo(up).rejectAlong(up);
    across = across.scaled(1.0f / across.magnitude);
    Vec3!float other = up.cross(across);
    float block = game.blockLength().value;
    float radius = sqrtf(cast(float) index / STRESS_CLONES) * STRESS_SPREAD_BLOCKS * block;
    float angle = index * STRESS_SPREAD;
    Vec3!float offset = across.scaled(cosf(angle) * radius).plus(other.scaled(sinf(angle) * radius)).plus(up.scaled(block * lift));
    return game.world.graph.ensureNormalized(Position(home.position.node, (home.position.local * Motion!float.shift(offset)).orthonormalized()));
}

void runClones(FILE* output, ref Game game, Item block, const(char)* scene, float lift) {
    size_t cellsBefore = game.world.graph.edits.cellCount;
    game.generateWithin(game.characterState.position, Length(game.blockLength().value * (STRESS_SPREAD_BLOCKS + STRESS_WALK_BLOCKS)));
    CharacterState home = game.characterState;
    foreach (index; 0 .. STRESS_CLONES) {
        Tape tape = busyTape(game, Angle(index * STRESS_SPREAD));
        tape.start = CharacterState(spreadStart(game, index, lift), ZERO_VECTOR, home.groundNormal, home.up, home.pull);
        Clone* made = keepClone(game, tape, index + 1);
        game.storeInto(made.inventory, Stack(block, STACK_LIMIT));
    }
    double worst = 0;
    double total = 0;
    foreach (step; 0 .. STRESS_STEPS) {
        double stepStart = nowMilliseconds();
        game.step(FrameInput.init, STRESS_STEP);
        double took = nowMilliseconds() - stepStart;
        total += took;
        worst = higherOf(worst, took);
    }
    fprintf(output, "bench-edits clones %s: %u clones, %u steps avg=%.3fms worst=%.3fms, %zu cells edited by clones, %zu placings kept, bodies digest %016llx\n", scene, STRESS_CLONES, STRESS_STEPS, total / STRESS_STEPS, worst, game.world.graph.edits.cellCount - cellsBefore, game.placings.length, bodiesDigest(game));
    timeCollects(output, game, scene);
    fflush(output);
}

void timeCollects(FILE* output, ref Game game, const(char)* scene) {
    Features features;
    size_t quads = 0;
    size_t collects = 0;
    double start = nowMilliseconds();
    foreach (round; 0 .. STRESS_COLLECT_ROUNDS) {
        foreach (ref clone; game.clones.slice()) {
            features.collect(game.world.graph, clone.state.position, regionReach(game.character), game.character.solid);
            quads += features.quads.length;
            collects += 1;
        }
    }
    double took = nowMilliseconds() - start;
    features.release();
    fprintf(output, "bench-edits features %s: %zu collects, %.2fus each, %.1f quads each\n", scene, collects, 1000 * took / collects, cast(double) quads / collects);
    float pulls = 0;
    double pullStart = nowMilliseconds();
    foreach (round; 0 .. STRESS_COLLECT_ROUNDS) {
        foreach (ref clone; game.clones.slice()) {
            pulls += game.world.graph.gravityAt(clone.state.position).strength;
        }
    }
    fprintf(output, "bench-edits gravity %s: %zu readings, %.2fus each, %.1f summed\n", scene, collects, 1000 * (nowMilliseconds() - pullStart) / collects, pulls);
    ulong digest = 0;
    double walkStart = nowMilliseconds();
    foreach (round; 0 .. STRESS_COLLECT_ROUNDS) {
        foreach (ref clone; game.clones.slice()) {
            CharacterState state = clone.state;
            CharacterInput input;
            input.movement = perpendicularTo(state.up).rejectAlong(state.up);
            state.runStep(game.character, game.world.graph, input, STRESS_STEP);
            digest = digestOf(digest, state);
        }
    }
    fprintf(output, "bench-edits walks %s: %zu body steps, %.2fus each, digest %016llx\n", scene, collects, 1000 * (nowMilliseconds() - walkStart) / collects, digest);
}

StructureProblem startedGame(ref Game game, Worlds* worlds, Worldgen worldgen) {
    game = Game.make(worldgen, ClientConfig.make(LINKAGE.extras).reach, worlds, &LINKAGE, usableWorkers());
    game.supply = ChunkSupply.onDemand;
    return restartGame(game, worldgen);
}

ExitStatus benchEdits(FILE* output, Worlds* worlds, Worldgen worldgen) {
    reportHangAfter(STRESS_HANG_SECONDS);
    Game ground;
    StructureProblem problem = startedGame(ground, worlds, worldgen);
    Item block = ground.crafting.items.itemNamed(STRESS_BLOCK).value;
    if (!problem.isPresent) {
        runClones(output, ground, block, "on open ground", STRESS_STANDING_LIFT);
    }
    ground.release();
    Game falling;
    if (!problem.isPresent) {
        problem = startedGame(falling, worlds, worldgen);
    }
    if (!problem.isPresent) {
        runClones(output, falling, block, "falling from high above", STRESS_FALLING_LIFT);
    }
    falling.release();
    Game built;
    if (!problem.isPresent) {
        problem = startedGame(built, worlds, worldgen);
    }
    if (!problem.isPresent) {
        SplitMix rng = SplitMix(STRESS_SALT);
        double editStart = nowMilliseconds();
        EditTally tally = editAround(output, built, built.characterState.position, block, rng);
        double editMs = nowMilliseconds() - editStart;
        fprintf(output, "bench-edits player: %u placed, %u broken, %u missed in %.1fms (%.3fus each), %zu edited cells kept, %zu placings kept\n", tally.placed, tally.broken, tally.missed, editMs, 1000 * editMs / STRESS_EDITS, built.world.graph.edits.cellCount, built.placings.length);
        runClones(output, built, block, "in the player's clutter", STRESS_STANDING_LIFT);
    }
    built.release();
    return exitStatus(!problem.isPresent);
}
