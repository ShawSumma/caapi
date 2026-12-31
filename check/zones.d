module check.zones;

import core.stdc.math : exp, fabs;
import base.maybe : Maybe;
import base.numbers : RADIANS_PER_DEGREE, higherOf, lowerOf;
import base.units : Length, Time;
import base.vector3 : dot, magnitude, rejectAlong;
import check.claims : Measure, Topic, claim, link;
import climb = check.climb;
import check.clone : placeSpool;
import check.scenes : SIDEWAYS_ZONE, SPUN_ZONE, ZONE_CELLS, weightWorld;
import check.script : Script, StepHook;
import check.shippaths : DOOR_STAND_LIFT, SHIP_HUB_FLOOR, ShipFoot, enterShip, shipHome;
import walk = check.walk;
import common.graph : Graph;
import common.material : Material;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : ROOT;
import common.worldgen.site : Spin;
import common.worldgen.structure : SiteFrame, rootSite;
import plugins.clones.clones : toggleRecording, writtenSpool;
import plugins.controls.keys : Key;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.mining.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.screens.hud : stackName;

enum float ZONE_STAND_CELLS = 2;
enum double ZONE_SETTLE_SECONDS = 2;
enum double ZONE_JUMP_SECONDS = 1.5;
enum float ZONE_JUMP_AGREES = 0.004f;
immutable float[3] ZONE_WEIGHTS = [0.5f, 1.4f, 2.0f];

void enterWeights(ref Script world) {
    world.scene(weightWorld(&world.content.game.base));
}

void highestHook(ref Script world, void* context) {
    float* highest = cast(float*) context;
    *highest = higherOf(*highest, world.altitude().value);
}

Position zonePosition(ref Script world, float x, float y, float z) {
    return walk.columnPosition(world, rootSite(world.game.world.graph.anchorSlot), x, y, z);
}

void zonesJump(ref Script world) {
    enterWeights(world);
    foreach (index, weight; ZONE_WEIGHTS) {
        world.game.placeAt(zonePosition(world, 0.5f, ZONE_STAND_CELLS, (index + 0.5f) * ZONE_CELLS), Length(0));
        world.wait(ZONE_SETTLE_SECONDS);
        world.check(world.isOnGround(), "not standing in zone %zu", index);
        float rest = world.altitude().value;
        float highest = rest;
        world.onStep(StepHook(&highestHook, &highest));
        world.press(world.timestep.value, Key.jump);
        world.wait(ZONE_JUMP_SECONDS);
        world.onStep(StepHook.init);
        float rose = highest - rest;
        float expected = world.game.character.jumpHeight.value / weight;
        world.claim(Topic.gravity, "In a zone that declares its weight, a jump clears the ordinary jump height divided by the weight.", fabs(rose - expected) < ZONE_JUMP_AGREES, Measure.of("weight", weight), Measure.of("rose", rose), Measure.of("jump height over weight", expected));
    }
}

void shipSpins(ref Script world) {
    enterShip(world);
    walk.spawn(world);
    world.wait(ZONE_SETTLE_SECONDS);
    uint spinning = 0;
    uint still = 0;
    foreach (ref zone; world.game.world.graph.structures.blueprint.zones.slice()) {
        if (zone.spin == Spin.spinning) {
            spinning += 1;
        } else {
            still += 1;
        }
    }
    world.claim(Topic.gravity, "The Ship spins: every zone of the trunk and the module over it that a body at its foot is near declares its down as spinning.", spinning > 0 && still == 0, Measure.of("spinning zones", spinning), Measure.of("still zones", still));
}

enum double CONDITIONING_WAIT_SECONDS = 600;
enum Time CONDITIONING_STEP = Time(0.1f);
enum double TRACK_WAIT_SECONDS = 60;
enum float SPUN_ZONE_WEIGHT = 1.4f;
enum float HEAVY_ZONE_WEIGHT = 1.8f;
enum float CONDITIONED_AGREES = 0.01f;

float conditionedAfter(ref Script world, double seconds) {
    world.wait(seconds, CONDITIONING_STEP);
    return world.game.conditioning.at(SPUN_ZONE_WEIGHT);
}

void bodyConditioning(ref Script world) {
    enterWeights(world);
    Position stand = zonePosition(world, 0.5f, ZONE_STAND_CELLS, (SPUN_ZONE + 0.5f) * ZONE_CELLS);
    world.game.placeAt(stand, Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    Material granite = world.base.granite;
    Time slow = world.game.breakTimeOf(granite);
    float used = conditionedAfter(world, CONDITIONING_WAIT_SECONDS);
    Time quicker = world.game.breakTimeOf(granite);
    float expected = 1 - cast(float) exp(-world.game.time.value / 480);
    float elsewhere = world.game.conditioning.at(HEAVY_ZONE_WEIGHT);
    world.claim(Topic.gravity, "A body gets used to the weight it stands under, and another weight is still new to it.", used > 0.5f && elsewhere == 0, Measure.of("used to 1.4 after ten minutes", used), Measure.of("used to 1.8", elsewhere));
    world.link(Topic.gravity, Topic.blocks, "In a spun place heavier than a ground, mining is slow until the body is used to the weight.", quicker < slow, Measure.of("seconds for granite at first", slow.value), Measure.of("ten minutes on", quicker.value));
    world.check(fabs(used - expected) < CONDITIONED_AGREES, "after %.0f seconds the body is %.3f used to the weight, and the time says %.3f", cast(double) world.game.time.value, cast(double) used, cast(double) expected);
    float bare = gainedStanding(world, stand);
    Maybe!BlockSpot floor = spotAt(world.game, world.game.underFoot());
    world.check(floor.exists, "found no block under the standing body");
    if (!world.isFailed) {
        world.game.world.setVoxel(floor.value.chunk, coordsOfBlock(world.game, floor.value), world.content.laid.ship.track);
        float tracked = gainedStanding(world, stand);
        world.claim(Topic.gravity, "The assembly deck's track builds that sooner than a bare deck does.", tracked > bare * 2, Measure.of("share of what was left gained on bare floor", bare), Measure.of("on the track", tracked));
    }
}

float gainedStanding(ref Script world, Position stand) {
    world.game.placeAt(stand, Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    float before = world.game.conditioning.at(SPUN_ZONE_WEIGHT);
    float after = conditionedAfter(world, TRACK_WAIT_SECONDS);
    return (after - before) / (1 - before);
}

enum float SPOOL_WEIGHT_AGREES = 0.002f;
enum string SPOOL_NAMED_AT = "made at 1.4 g";
enum size_t SPOOL_NAME_CAPACITY = 128;
enum double SPOOL_RECORD_SECONDS = 0.5;

void zonesSpool(ref Script world) {
    enterWeights(world);
    world.game.placeAt(zonePosition(world, 0.5f, ZONE_STAND_CELLS, (SPUN_ZONE + 0.5f) * ZONE_CELLS), Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    world.game.inventory = Inventory.init;
    world.game.store(Stack(world.game.tables.roles.spoolItem, 1));
    world.game.toggleRecording();
    world.wait(SPOOL_RECORD_SECONDS);
    world.game.toggleRecording();
    uint slot = 0;
    while (slot < world.game.inventory.slots.length && !world.game.inventory.slots[slot].tape.exists) {
        slot += 1;
    }
    world.check(slot < world.game.inventory.slots.length && world.game.tapes.length == 1, "recording with a blank spool in hand did not write a spool");
    if (!world.isFailed) {
        char[SPOOL_NAME_CAPACITY] buffer;
        const(char)[] name = stackName(world.game, world.game.inventory.slots[slot], buffer[]);
        float weight = world.game.tapes.ptr[0].weight.value.value;
        bool named = name.length >= SPOOL_NAMED_AT.length && name[$ - SPOOL_NAMED_AT.length .. $] == SPOOL_NAMED_AT;
        world.link(Topic.gravity, Topic.clones, "A spool says what weight its recording was made at.", fabs(weight - SPUN_ZONE_WEIGHT) < SPOOL_WEIGHT_AGREES && named, Measure.of("weight kept", weight), Measure.of("name", name));
    }
}

enum float WALL_STAND_X = -6.5f;
enum float WALL_STAND_Y = 6;
enum float WALL_ALONG_SHARE = 0.25f;
enum float LEAST_WALL_ALTITUDE = 0.15f;
enum float MOST_WALL_ALTITUDE = 0.4f;
enum double MOST_ZONE_TILT = 3;

void zonesWall(ref Script world) {
    enterWeights(world);
    world.game.placeAt(zonePosition(world, WALL_STAND_X, WALL_STAND_Y, (SIDEWAYS_ZONE + WALL_ALONG_SHARE) * ZONE_CELLS), Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    float altitude = world.altitude().value;
    double tilt = world.floorTilt().value / RADIANS_PER_DEGREE;
    world.claim(Topic.gravity, "A zone's declared down holds the body: where it points sideways, a body stands on a wall, upright to it and well above the ground below.", world.isOnGround() && altitude > LEAST_WALL_ALTITUDE && altitude < MOST_WALL_ALTITUDE && tilt < MOST_ZONE_TILT, Measure.of("above the ground", altitude), Measure.of("floor tilt in degrees", tilt));
}

enum uint RAMP_ZONE = 3;
enum uint RAMP_SAMPLES = 8;
enum float RAMP_AGREES = 0.02f;

void zonesRamp(ref Script world) {
    enterWeights(world);
    float worst = 0;
    foreach (sample; 0 .. RAMP_SAMPLES) {
        float share = (sample + 0.5f) / RAMP_SAMPLES;
        Position at = zonePosition(world, 0.5f, ZONE_STAND_CELLS, (RAMP_ZONE + share) * ZONE_CELLS);
        float strength = world.game.world.graph.ensureGravityAt(at).strength;
        worst = higherOf(worst, cast(float) fabs(strength - (1 + 0.4f * share)));
    }
    world.claim(Topic.gravity, "A zone's weight can change evenly along it, from one end to the other.", worst < RAMP_AGREES, Measure.of("farthest from an even change", worst), Measure.of("places measured", RAMP_SAMPLES));
}

enum float FLOAT_STAND_ALONG = 6;
enum double FLOAT_SETTLE_SECONDS = 8;
enum double FLOAT_PUSH_SECONDS = 0.5;
enum double FLOAT_STEER_SECONDS = 0.2;
enum double FLOAT_WALK_SECONDS = 0.3;
enum double FLOAT_STOP_SECONDS = 0.5;
enum float FLOAT_LEAST_RISE = 0.03f;
enum float FLOAT_STILL = 0.01f;
enum float FLOAT_SPEED_SLACK = 0.002f;
enum float FLOAT_LEAST_WALKED = 0.15f;

float driftOf(ref Script world) {
    return world.game.characterState.velocity.rejectAlong(world.game.characterState.up).magnitude;
}

void zonesFloat(ref Script world) {
    enterShip(world);
    Graph* graph = &world.game.world.graph;
    SiteFrame pivot = shipHome(world, ShipFoot.scene);
    world.game.placeAt(walk.columnPosition(world, pivot, 0, SHIP_HUB_FLOOR + 1, FLOAT_STAND_ALONG), Length(DOOR_STAND_LIFT));
    world.wait(FLOAT_SETTLE_SECONDS);
    float weight = (*graph).ensureGravityAt(world.game.characterState.position).strength;
    world.check(world.isOnGround(), "not settled on the pivot's floor");
    world.hold(Key.forward);
    world.wait(FLOAT_WALK_SECONDS);
    float walked = driftOf(world);
    world.releaseAll();
    world.wait(FLOAT_STOP_SECONDS);
    float stopped = driftOf(world);
    world.claim(Topic.movement, "Where weight is under a tenth of a ground's, a body next to a surface moves at walking pace and stops when it lets go of the keys.", weight < 0.1f && walked > FLOAT_LEAST_WALKED && stopped < FLOAT_STILL, Measure.of("weight", weight), Measure.of("speed holding forward", walked), Measure.of("speed after letting go", stopped));
    Position floor = world.game.characterState.position;
    world.game.placeAt(floor, Length(0));
    world.wait(FLOAT_SETTLE_SECONDS);
    world.press(FLOAT_PUSH_SECONDS, Key.jump);
    world.wait(FLOAT_STEER_SECONDS);
    float coasted = driftOf(world);
    world.game.placeAt(floor, Length(0));
    world.wait(FLOAT_SETTLE_SECONDS);
    world.press(FLOAT_PUSH_SECONDS, Key.jump);
    float released = -climb.waypointTo(world, floor).rise.value;
    float rising = world.game.characterState.velocity.dot(world.game.characterState.up);
    world.press(FLOAT_STEER_SECONDS, Key.right);
    float steered = driftOf(world);
    float carried = -climb.waypointTo(world, floor).rise.value;
    world.claim(Topic.movement, "Where weight is under a tenth of a ground's, pushing up from a surface sends a body drifting: out of reach of everything it keeps going the way it left and the keys change nothing.", rising > 0 && released > world.game.character.gripReach.value && carried - released > FLOAT_LEAST_RISE && fabs(steered - coasted) < FLOAT_SPEED_SLACK, Measure.of("height when the key was let go", released), Measure.of("height after steering", carried), Measure.of("speed up when let go", rising), Measure.of("speed across with a key held", steered), Measure.of("speed across with none", coasted));
}

enum uint HEAVY_ZONE = 1;
enum uint LIGHT_ZONE = 0;
enum double JUMP_RECORD_LEAD = 0.6;
enum double JUMP_RECORD_TAIL = 1;
enum float LEAST_JUMP_GAIN = 2;

void zonesClone(ref Script world) {
    enterWeights(world);
    world.game.inventory = Inventory.init;
    world.game.store(Stack(world.game.tables.roles.spoolItem, 1));
    world.game.placeAt(zonePosition(world, 0.5f, ZONE_STAND_CELLS, (HEAVY_ZONE + 0.5f) * ZONE_CELLS), Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    float ground = world.altitude().value;
    float highest = ground;
    world.game.toggleRecording();
    world.wait(JUMP_RECORD_LEAD);
    world.onStep(StepHook(&highestHook, &highest));
    world.press(world.timestep.value, Key.jump);
    world.wait(JUMP_RECORD_TAIL);
    world.onStep(StepHook.init);
    world.game.toggleRecording();
    float recorded = highest - ground;
    world.game.placeAt(zonePosition(world, 0.5f, ZONE_STAND_CELLS, (LIGHT_ZONE + 0.5f) * ZONE_CELLS), Length(0));
    world.wait(ZONE_SETTLE_SECONDS);
    world.check(placeSpool(world, world.game.writtenSpool(0)) && world.game.clones.length == 1, "could not set the spool down in the light zone");
    if (!world.isFailed) {
        float lowest = float.infinity;
        float top = -float.infinity;
        double loop = world.game.clones.ptr[0].tape.duration().value;
        double started = world.time.value;
        while (world.time.value - started < loop - world.timestep.value && !world.isFailed) {
            world.step();
            Graph* graph = &world.game.world.graph;
            float height = graph.view.ensurePlaneHeight(ROOT, world.game.clones.ptr[0].state.position);
            if (world.time.value - started > JUMP_RECORD_LEAD / 2) {
                lowest = lowerOf(lowest, height);
                top = higherOf(top, height);
            }
        }
        float replayed = top - lowest;
        world.link(Topic.gravity, Topic.clones, "A clone replays under the weight where it plays: a jump recorded where weight is heavy goes higher where it is light.", replayed > recorded * LEAST_JUMP_GAIN, Measure.of("rose while recording at 1.4", recorded), Measure.of("rose replayed at 0.5", replayed));
    }
}
