module app.scripts.tilt;

import core.stdc.string : memcmp;
import app.script : Script, degrees, materialNamed, named;
import app.scripts.claims : Measure, Topic, claim;
import walk = app.scripts.walk;
import base.maybe : Maybe, MaybeIndex;
import base.units : Length;
import base.vector3 : Vec3, cross, dot, magnitude, negated, scaled;
import common.character.controller : Footing, GravityShift, MovementMode, Shift, movedBy, perpendicularTo, shifted, wayTo;
import common.graph : Graph, NodeId;
import common.position : Position;
import common.worldgen.generation : Worldgen;
import common.worldgen.gravity : Gravity, ensureGravityAt;
import common.worldgen.structure : SiteFrame, forwarded, moveToLevel, rootSite, turnSite;
import contract.site : Turn;
import geometry.cube : Cell;
import geometry.lorentz : Motion, Point;
import plugins.crafting.inventory : Stack;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.beacons : sightingOfPosition;
import plugins.game.clones : Clone, toggleRecording;
import plugins.game.keys : Key;
import plugins.game.restart : placeStructure;
import plugins.game.save : SaveData, Writer, applyEdits, applyState, readGame, writeGame;

enum double TILT_SECONDS = 0.5;
enum float AGREES = 0.99f;
enum float LODESTONE_AWAY_BLOCKS = 4;

bool setUnderFoot(ref Script world, string material) {
    Maybe!BlockSpot under = spotAt(world.game, world.game.underFoot());
    if (under.exists) {
        ubyte dimension = world.game.world.graph.layout.dimension;
        uint cell = under.value.cell;
        world.game.world.setVoxel(under.value.chunk, Cell(cast(ubyte)(cell % dimension), cast(ubyte)(cell / dimension % dimension), cast(ubyte)(cell / (dimension * dimension))), world.game.materialNamed(material));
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

void reload(ref Script world) {
    Writer writer;
    writeGame(world.game, writer);
    SaveData data;
    const(char)* problem = readGame(writer.bytes.slice(), world.game, data);
    world.check(problem is null, "the save does not read back: it %s", problem);
    if (!world.isFailed) {
        Worldgen same = world.game.world.graph.worldgen;
        world.game.rebuildWorld(same);
        world.game.startOver();
        applyEdits(world.game, data);
        world.check(!placeStructure(world.game).isPresent, "the world did not start again to load the save into");
        applyState(world.game, data);
    }
    data.release();
    writer.bytes.release();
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
        reload(world);
    }
    if (!world.isFailed) {
        GravityShift back = world.game.characterState.shift;
        world.claim(Topic.saves, "A body's turned down is in the save and comes back with it.", back.kind == Shift.held && back.up.dot(side) > AGREES, Measure.of("up kept against up saved", back.up.dot(side)));
        bool cloned = world.game.clones.length > 0 && world.game.clones.ptr[0].state.shift.kind == Shift.held;
        world.claim(Topic.saves, "A clone's turned down is in the save as well and comes back with the clone.", cloned, Measure.of("clones back", cast(int) world.game.clones.length));
    }
}

void plumb(ref Script world) {
    standOnPlane(world);
    world.game.inventory.slots[0] = Stack(world.game.named("tilt:plumb"), 1);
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

enum int UNLOADED_CLONE_EDGES = 12;
enum Length UNLOADED_CLONE_LIFT = Length(0.3f);
enum double UNLOADED_CLONE_SETTLE_SECONDS = 2;
enum double UNLOADED_CLONE_WATCH_SECONDS = 15;
enum uint UNLOADED_CLONE_TAPE_SECONDS = 60;

bool isCloneUnloaded(ref const Script world) {
    return world.game.clones.length > 0 && !world.game.world.graph.slotOf(world.game.clones.ptr[0].state.position.node).exists;
}

void unloadedClone(ref Script world) {
    world.plane(degrees(0));
    world.live();
    world.mode(MovementMode.noclip);
    world.wait(UNLOADED_CLONE_SETTLE_SECONDS);
    toggleRecording(world.game);
    world.wait(RECORDED_SECONDS);
    toggleRecording(world.game);
    world.check(world.game.clones.length == 1, "recording made %zu clones, not one", world.game.clones.length);
    if (!world.isFailed) {
        Clone* clone = world.game.clones.ptr[0];
        clone.tape.retime(UNLOADED_CLONE_TAPE_SECONDS);
        Graph* graph = &world.game.world.graph;
        SiteFrame start = rootSite(graph.anchorSlot);
        SiteFrame away = graph.view.moveToLevel(forwarded(start, UNLOADED_CLONE_EDGES), 0);
        world.game.placeAt(world.game.ensureSitePosition(away, Point!float.origin()), UNLOADED_CLONE_LIFT);
        world.wait(UNLOADED_CLONE_SETTLE_SECONDS);
        clone.state = world.game.characterState;
        world.wait(UNLOADED_CLONE_SETTLE_SECONDS);
        world.check(clone.state.footing == Footing.grounded, "the clone put %d edges away did not come to stand on the ground there", UNLOADED_CLONE_EDGES);
        world.game.placeAt(world.game.ensureSitePosition(start, Point!float.origin()), UNLOADED_CLONE_LIFT);
        double until = world.time().value + UNLOADED_CLONE_WATCH_SECONDS;
        while (!world.isFailed && world.time().value < until && !isCloneUnloaded(world)) {
            world.step();
        }
        world.check(isCloneUnloaded(world), "the place of the clone %d edges away was not unloaded in %.0f seconds back at the start", UNLOADED_CLONE_EDGES, UNLOADED_CLONE_WATCH_SECONDS);
        world.wait(UNLOADED_CLONE_SETTLE_SECONDS);
        world.check(world.game.clones.length == 1 && clone.state.footing == Footing.grounded, "the clone standing where the world unloaded was not kept as it stood");
    }
}

enum int STONE_EDGES = 4;
enum int FAR_FROM_STONE_EDGES = 12;
enum double STONE_WATCH_SECONDS = 15;

bool isPlaceLoaded(ref const Script world, NodeId node) {
    MaybeIndex!uint slot = world.game.world.graph.slotOf(node);
    return slot.exists && world.game.world.graph.chunks.has(slot.value);
}

bool isTowardOf(GravityShift shift, Position target) {
    return shift.kind == Shift.toward && shift.target.node == target.node && memcmp(&shift.target.local, &target.local, Motion!float.sizeof) == 0;
}

Vec3!float pullOf(ref const Script world) {
    Vec3!float pull = world.game.characterState.pull;
    return pull.scaled(1 / pull.magnitude);
}

void startLive(ref Script world) {
    world.plane(degrees(0));
    world.live();
    world.wait(UNLOADED_CLONE_SETTLE_SECONDS);
}

GravityShift ensureStoneAway(ref Script world) {
    Graph* graph = &world.game.world.graph;
    SiteFrame stone = graph.view.moveToLevel(forwarded(rootSite(graph.anchorSlot), STONE_EDGES), 0);
    world.game.placeAt(world.game.ensureSitePosition(stone, Point!float.origin()), UNLOADED_CLONE_LIFT);
    world.wait(UNLOADED_CLONE_SETTLE_SECONDS);
    world.check(world.isOnGround() && setUnderFoot(world, "tilt:lodestone"), "the body put %d edges away did not come to stand on a block to make a lodestone of", STONE_EDGES);
    stepOffAndOn(world, STEP_SECONDS);
    GravityShift shift = world.game.characterState.shift;
    world.check(shift.kind == Shift.toward, "stepping onto the lodestone %d edges away did not point down at it", STONE_EDGES);
    return shift;
}

void goFarFromStone(ref Script world) {
    Graph* graph = &world.game.world.graph;
    world.mode(MovementMode.noclip);
    SiteFrame far = graph.view.moveToLevel(forwarded(graph.view.turnSite(rootSite(graph.anchorSlot), Turn.left), FAR_FROM_STONE_EDGES), 0);
    world.game.placeAt(world.game.ensureSitePosition(far, Point!float.origin()), UNLOADED_CLONE_LIFT);
    world.step();
}

void waitStoneUnloaded(ref Script world, NodeId stone) {
    double until = world.time().value + STONE_WATCH_SECONDS;
    while (!world.isFailed && world.time().value < until && world.game.world.graph.slotOf(stone).exists) {
        world.step();
    }
    world.check(!isPlaceLoaded(world, stone), "the world did not unload the stone's place in %.0f seconds with the body far away", STONE_WATCH_SECONDS);
}

void unloadedStone(ref Script world) {
    startLive(world);
    GravityShift shift = ensureStoneAway(world);
    if (!world.isFailed) {
        NodeId stone = shift.target.node;
        goFarFromStone(world);
        float apart = world.game.sightingOfPosition(shift.target).distance.value;
        Vec3!float before = pullOf(world);
        waitStoneUnloaded(world, stone);
        world.step();
        bool kept = world.game.world.graph.slotOf(stone).exists;
        Vec3!float unloaded = pullOf(world);
        float plain = world.game.world.graph.ensureGravityAt(world.game.characterState.position).up.dot(before);
        world.claim(Topic.gravity, "A lodestone keeps pulling a body that has gone far from it: once the world has unloaded the stone's place, down still points where it pointed before, at the stone and not along the world's own down.", kept && unloaded.dot(before) > AGREES && plain < AGREES, Measure.of("units from the stone", apart), Measure.of("pull after the unloading against before", unloaded.dot(before)), Measure.of("world's own up there against the pull", plain), Measure.of("stone's node kept", kept));
        reload(world);
        if (!world.isFailed) {
            GravityShift back = world.game.characterState.shift;
            Vec3!float loaded = pullOf(world);
            world.step();
            Vec3!float stepped = pullOf(world);
            bool same = isTowardOf(back, shift.target);
            world.claim(Topic.saves, "A lodestone's pull is in the save: saved far from the stone while its place is unloaded, the game loads with down pointing at the stone as it did before the save.", same && loaded.dot(before) > AGREES && stepped.dot(before) > AGREES, Measure.of("same stone", same), Measure.of("pull on loading against before", loaded.dot(before)), Measure.of("pull a step later against before", stepped.dot(before)));
        }
    }
}

void unloadedCloneStone(ref Script world) {
    startLive(world);
    world.mode(MovementMode.noclip);
    toggleRecording(world.game);
    world.wait(RECORDED_SECONDS);
    toggleRecording(world.game);
    world.check(world.game.clones.length == 1, "recording made %zu clones, not one", world.game.clones.length);
    world.mode(MovementMode.walk);
    GravityShift shift;
    if (!world.isFailed) {
        shift = ensureStoneAway(world);
    }
    if (!world.isFailed) {
        Clone* clone = world.game.clones.ptr[0];
        clone.state.shift = shift;
        clone.tape.start.shift = shift;
        world.game.characterState.shift = GravityShift.init;
        Graph* graph = &world.game.world.graph;
        Vec3!float before = (*graph).wayTo(clone.tape.start.position, shift.target).value;
        NodeId stone = shift.target.node;
        goFarFromStone(world);
        waitStoneUnloaded(world, stone);
        bool kept = graph.slotOf(stone).exists;
        if (!world.isFailed) {
            reload(world);
        }
        if (!world.isFailed) {
            world.check(world.game.clones.length == 1, "%zu clones came back from the save, not one", world.game.clones.length);
        }
        if (!world.isFailed) {
            Clone* back = world.game.clones.ptr[0];
            bool standing = isTowardOf(back.state.shift, shift.target);
            bool starting = isTowardOf(back.tape.start.shift, shift.target);
            Maybe!(Vec3!float) way = world.game.world.graph.wayTo(back.tape.start.position, back.tape.start.shift.target);
            float agrees = 0;
            if (way.exists) {
                agrees = way.value.dot(before);
            }
            world.claim(Topic.saves, "A clone's lodestone pull is kept while the body is far from the stone, and the save holds it twice: where the clone's down points now, and where it points each time its loop starts again, which still points at the stone from the loop's start.", kept && standing && starting && agrees > AGREES, Measure.of("stone's node kept while far", kept), Measure.of("down now kept", standing), Measure.of("down at the loop's start kept", starting), Measure.of("way to the stone from the loop's start against before", agrees));
        }
    }
}

void lodestone(ref Script world) {
    Held held = steppedOnto(world, "tilt:lodestone");
    world.claim(Topic.gravity, "A lodestone a body has stepped onto keeps pulling it toward itself from wherever it goes: four blocks to one side, down points back at the stone.", held.shift.kind == Shift.toward && held.pointing > 0, Measure.of("up along the way out", held.pointing));
}

void repeller(ref Script world) {
    Held held = steppedOnto(world, "tilt:repeller");
    world.claim(Topic.gravity, "A repeller a body has stepped onto keeps pushing it away from itself from wherever it goes: four blocks to one side, down points away from the stone.", held.shift.kind == Shift.away && held.pointing < 0, Measure.of("up along the way out", held.pointing));
}
