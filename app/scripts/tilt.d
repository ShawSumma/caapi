module app.scripts.tilt;

import base.maybe : Maybe;
import base.units : Length;
import base.vector3 : Vec3, cross, dot, magnitude, negated, scaled;
import common.character.controller : GravityShift, Shift, movedBy, perpendicularTo, shifted;
import common.position : Position;
import common.worldgen.horospheres : Gravity, ensureGravityAt;
import geometry.cube : Cell;
import app.script : Script, degrees, materialNamed, named;
import plugins.crafting.inventory : Stack;
import app.scripts.claims : Measure, Topic, claim;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.clones : toggleRecording;
import plugins.game.game : Key;
import common.worldgen.generation : Worldgen;
import plugins.game.restart : placeStructure;
import plugins.game.save : SaveData, Writer, applyEdits, applyState, readGame, writeGame;
import walk = app.scripts.walk;

enum double TILT_SECONDS = 0.5;
enum float AGREES = 0.99f;
enum float LODESTONE_AWAY_BLOCKS = 4;

bool setUnderFoot(ref Script world, string material) {
    Maybe!BlockSpot under = spotAt(world.game, world.game.underFoot());
    if (under.exists) {
        ubyte dimension = world.game.world.graph.layout.dimension;
        uint cell = under.value.cell;
        world.game.world.setVoxel(under.value.chunk, Cell(cast(ubyte)(cell % dimension), cast(ubyte)(cell / dimension % dimension), cast(ubyte)(cell / (dimension * dimension))), materialNamed(material));
    }
    return under.exists;
}

enum double STEP_SECONDS = 0.4;
enum double RECORDED_SECONDS = 1;

void stepOffAndOn(ref Script world, double seconds) {
    world.press(seconds, Key.forward);
    world.press(seconds, Key.back);
    world.wait(TILT_SECONDS);
}

void standOnPlane(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.wait(walk.SETTLE_SECONDS);
}

void flip(ref Script world) {
    standOnPlane(world);
    Vec3!float before = world.game.characterState.up;
    float ground = world.altitude().value;
    world.check(setUnderFoot(world, "tilt:flip-plate"), "found no block under the body to make a flip plate");
    world.wait(TILT_SECONDS);
    GravityShift shift = world.game.characterState.shift;
    float risen = world.altitude().value - ground;
    world.claim(Topic.gravity, "A body standing on a block that becomes a flip plate has its down turned over and falls away from the plate.", shift.kind == Shift.held && shift.up.dot(before) < -AGREES && risen > 0, Measure.of("up after against up before", shift.up.dot(before)), Measure.of("risen off the plate", risen));
}

void ground(ref Script world) {
    standOnPlane(world);
    world.game.characterState.shift = GravityShift(world.game.characterState.up, Position.init, Shift.held);
    world.check(setUnderFoot(world, "tilt:grounding-plate"), "found no block under the body to make a grounding plate");
    stepOffAndOn(world, STEP_SECONDS);
    world.claim(Topic.gravity, "A grounding plate gives a body that walks onto it the world's own down again.", world.game.characterState.shift.kind == Shift.none, Measure.of("shift left", cast(int) world.game.characterState.shift.kind));
}

void saved(ref Script world) {
    standOnPlane(world);
    Vec3!float side = perpendicularTo(world.game.characterState.up);
    toggleRecording(world.game);
    world.wait(RECORDED_SECONDS);
    toggleRecording(world.game);
    world.check(world.game.clones.length > 0, "recording made no clone");
    world.game.characterState.shift = GravityShift(side, Position.init, Shift.held);
    if (!world.isFailed) {
        world.game.clones.ptr[0].state.shift = GravityShift(side, Position.init, Shift.held);
    }
    Writer writer;
    writeGame(world.game, writer);
    SaveData data;
    const(char)* problem = readGame(writer.bytes.slice(), world.game, data);
    world.check(problem is null, "a save with a turned down does not read back: it %s", problem);
    if (!world.isFailed) {
        Worldgen same = world.game.world.graph.worldgen;
        world.game.rebuildWorld(same);
        world.game.startOver();
        applyEdits(world.game, data);
        world.check(!placeStructure(world.game).isPresent, "the world did not start again to load the save into");
        applyState(world.game, data);
        GravityShift back = world.game.characterState.shift;
        world.claim(Topic.saves, "A body's turned down is in the save and comes back with it.", back.kind == Shift.held && back.up.dot(side) > AGREES, Measure.of("up kept against up saved", back.up.dot(side)));
        bool cloned = world.game.clones.length > 0 && world.game.clones.ptr[0].state.shift.kind == Shift.held;
        world.claim(Topic.saves, "A clone's turned down is in the save as well and comes back with the clone.", cloned, Measure.of("clones back", cast(int) world.game.clones.length));
    }
    data.release();
    writer.bytes.release();
}

void plumb(ref Script world) {
    standOnPlane(world);
    world.game.inventory.slots[0] = Stack(named("tilt:plumb"), 1);
    world.material(1);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    world.interact();
    world.step();
    GravityShift shift = world.game.characterState.shift;
    world.claim(Topic.gravity, "Using a plumb on a block points the body's down at that block.", shift.kind == Shift.toward, Measure.of("kind of shift", cast(int) shift.kind));
}

struct Held {
    GravityShift shift;
    float pointing = 0;
}

Held steppedOnto(ref Script world, string plate) {
    standOnPlane(world);
    world.check(setUnderFoot(world, plate), "found no block under the body to make a %s", plate.ptr);
    stepOffAndOn(world, STEP_SECONDS);
    GravityShift shift = world.game.characterState.shift;
    Position here = world.game.characterState.position;
    Vec3!float up = world.game.characterState.up;
    Vec3!float aside = perpendicularTo(up).cross(up);
    aside = aside.scaled(1 / aside.magnitude);
    Position away = world.game.world.graph.movedBy(here, aside.scaled(LODESTONE_AWAY_BLOCKS * world.game.blockLength().value));
    Gravity there = world.game.world.graph.shifted(world.game.world.graph.ensureGravityAt(away), shift, away);
    return Held(shift, there.up.dot(aside));
}

void lodestone(ref Script world) {
    Held held = steppedOnto(world, "tilt:lodestone");
    world.claim(Topic.gravity, "A lodestone a body has stepped onto keeps pulling it toward itself from wherever it goes: four blocks to one side, down points back at the stone.", held.shift.kind == Shift.toward && held.pointing > 0, Measure.of("up along the way out", held.pointing));
}

void repeller(ref Script world) {
    Held held = steppedOnto(world, "tilt:repeller");
    world.claim(Topic.gravity, "A repeller a body has stepped onto keeps pushing it away from itself from wherever it goes: four blocks to one side, down points away from the stone.", held.shift.kind == Shift.away && held.pointing < 0, Measure.of("up along the way out", held.pointing));
}
