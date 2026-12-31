module check.buildings;

import check.caves : Over, enterOver;
import check.claims : Measure, Place, Topic, Trip, claim, passage;
import climb = check.climb;
import check.going : startLeadingTo;
import check.scenes : PLAIN, Stairs;
import check.script : Script, StepHook, degrees;
import walk = check.walk;
import check.zones : highestHook;
import base.maybe : Maybe, MaybeIndex;
import base.units : Length;
import common.character.controller : MovementMode;
import common.material : Material;
import common.position : Position;
import plugins.bastion.plugin : bastionScene;
import plugins.cheats.destinations : startAtDestination;
import plugins.connector.settings : Routing, Style;
import plugins.controls.keys : Key;
import plugins.fixtures.plugin : hamletScene;
import plugins.grounds.tags : BACKROOMS;
import plugins.tower.plugin : towerScene;
import plugins.vaults.plugin : risenVaultsScene;

enum uint WATCH_RINGS = 8;

bool isBuiltFloor(ref const Script world, Maybe!Material below) {
    Material[7] floors = [world.base.concrete, world.base.limeBrick, world.base.firedBrick, world.base.sandstone, world.base.woodPlanks, world.base.steel, world.base.marble];
    return walk.isAnyOf(below, floors[]);
}

void structureWatchtower(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, world.content.laid.worlds.watchLamp, WATCH_RINGS);
    float above = 0;
    if (found.exists) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(0));
        above = world.altitude().value;
    }
    world.claim(Topic.structures, "Watchtowers stand on raised ground in the default world: a watch lamp burns at one within a few hops of spawn, on the surface and not in a cave.", found.exists && above > 0, Measure.of("hops searched", WATCH_RINGS), Measure.of("lamp this far above the ground plane", above));
}

enum float VAULTS_RISE = 1.8f;
enum float HIDDEN_STAYED = 0.3f;

void structureHiddenVaults(ref Script world) {
    world.scene(risenVaultsScene(&world.content.places.vaults));
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    float start = world.altitude().value;
    Maybe!Material door = walk.lookBelow(world);
    const(char)[] doorName = walk.nameOf(world, door);
    world.claim(Topic.structures, "Nothing plain is laid at the foot of a hidden stair: the body stands on its own ground or on mist stone.", door.exists && !walk.isOf(door, world.base.concrete), Measure.of("under the lower door", doorName));
    climb.follow(world, Maybe!size_t.init);
    world.takeFailure();
    world.wait(walk.SETTLE_SECONDS);
    float undosed = world.altitude().value - start;
    world.claim(Topic.structures, "Without mist sight a body following the hidden stair to the vaults does not leave the ground it started on.", undosed < HIDDEN_STAYED, Measure.of("height gained", undosed));
}

void structureHiddenVaultsClimb(ref Script world) {
    float start = 0;
    world.scene(risenVaultsScene(&world.content.places.vaults));
    world.reveal(world.base.families.mist);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    start = world.altitude().value;
    climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    float dosed = world.altitude().value - start;
    const(char)[] floor = walk.nameOf(world, walk.lookBelow(world));
    world.claim(Topic.structures, "With mist sight a body follows the hidden stair up and stands on the vaults.", world.isOnGround() && dosed > VAULTS_RISE, Measure.of("height gained", dosed), Measure.of("standing on", floor));
    world.passage(Place.flatGround, Place.risenVaults, Trip.walked, world.isOnGround() && dosed > VAULTS_RISE);
}

immutable float[4] AXIS_HEIGHTS = [0.25f, 1.0f, 2.0f, 3.0f];

void structureAxis(ref Script world) {
    world.scene(towerScene(&world.content.places.boxes));
    world.mode(MovementMode.noclip);
    foreach (height; AXIS_HEIGHTS) {
        world.enterStructure(Length(height));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        world.check(world.targetMaterial().exists, "%.2f up the axis: no floor within reach below", height);
        world.look(degrees(0), degrees(-walk.STRAIGHT_DOWN_DEGREES));
    }
    world.claim(Topic.structures, "Up a tower's axis there is always a floor within reach below.", !world.isFailed, Measure.of("heights tried", AXIS_HEIGHTS.length));
}

enum float RISEN_BACKROOMS_ALTITUDE = 1.5f;

bool isBackroomsFloor(ref const Script world, Maybe!Material below) {
    Material[5] floors = [world.base.carpet, world.base.dampCarpet, world.base.dyedCarpet, world.base.concrete, world.base.marble];
    return walk.isAnyOf(below, floors[]);
}

bool isBackroomsCeiling(ref const Script world, Maybe!Material above) {
    Material[7] ceilings = [world.base.ceilingTile, world.base.lightPanel, world.base.concrete, world.base.plaster, world.base.limeBrick, world.base.sunlight, world.base.glass];
    return walk.isAnyOf(above, ceilings[]);
}

void checkBackroomsAround(ref Script world) {
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    Maybe!Material below = world.targetMaterial();
    world.look(degrees(0), degrees(-2 * walk.STRAIGHT_DOWN_DEGREES));
    Maybe!Material above = world.targetMaterial();
    const(char)[] floor = walk.nameOf(world,below);
    const(char)[] ceiling = walk.nameOf(world,above);
    world.check(isBackroomsFloor(world, below), "standing on %.*s instead of the backrooms' floor", cast(int) floor.length, floor.ptr);
    world.check(isBackroomsCeiling(world, above), "under %.*s instead of the backrooms' ceiling", cast(int) ceiling.length, ceiling.ptr);
}

void structureBackrooms(ref Script world) {
    world.stairs(Stairs(Style.tower, PLAIN, BACKROOMS, Routing.routed));
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.altitude().value < RISEN_BACKROOMS_ALTITUDE, "starting on the ground, %.3f up", world.altitude().value);
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints", reached);
    world.check(world.isOnGround(), "standing in the backrooms");
    world.check(world.altitude().value > RISEN_BACKROOMS_ALTITUDE, "ended only %.3f above the ground", world.altitude().value);
    checkBackroomsAround(world);
    world.claim(Topic.structures, "Backrooms risen over the land are reached by the stair tower: a body that climbs it from the ground ends standing in the backrooms, well above the ground.", !world.isFailed, Measure.of("waypoints followed", reached), Measure.of("ended this far over the ground", world.altitude().value));
}

void structureBackroomsWorld(ref Script world) {
    enterOver(world, Over.backrooms);
    walk.spawn(world);
    checkBackroomsAround(world);
    world.claim(Topic.structures, "The backrooms world starts the body standing in the backrooms.", !world.isFailed);
}

void structureBackroomsInWorlds(ref Script world) {
    world.defaultWorld();
    MaybeIndex!uint backrooms = startLeadingTo(world, BACKROOMS);
    world.check(backrooms.exists && startAtDestination(world.game, backrooms.value), "Worlds lists no start in the backrooms, or does not find it");
    if (!world.isFailed) {
        world.wait(walk.LANDING_SECONDS);
        world.check(world.isOnGround(), "not standing where Worlds started in the backrooms");
        checkBackroomsAround(world);
        world.claim(Topic.structures, "Worlds started at the backrooms starts the body inside them, as the backrooms world does: standing on a backrooms floor under a backrooms ceiling, not on their roof.", !world.isFailed);
    }
}

enum double CROWN_WALK_SECONDS = 6;
enum float CROWN_LEAST_WALKED = 0.9f;

void structureBastion(ref Script world) {
    world.scene(bastionScene(&world.content.places.boxes));
    walk.spawn(world);
    float ground = world.altitude().value;
    float start = world.traveled().value;
    world.press(CROWN_WALK_SECONDS, Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    float walked = world.traveled().value - start;
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    Maybe!Material below = world.targetMaterial();
    const(char)[] name = walk.nameOf(world,below);
    world.check(world.isOnGround(), "standing in the hall");
    world.check(walked >= CROWN_LEAST_WALKED * walk.SPEED * CROWN_WALK_SECONDS, "walked only %.3f toward the hall door", walked);
    world.check(world.altitude().value - ground > walk.LEAST_BLOCK_EDGE / 2, "rose %.3f, not over the door's threshold", world.altitude().value - ground);
    world.check(isBuiltFloor(world, below), "standing on %.*s instead of the hall floor", cast(int) name.length, name.ptr);
    world.claim(Topic.structures, "The bastion's hall is walked into from where the body starts: over its threshold and onto its floor.", !world.isFailed, Measure.of("walked", walked), Measure.of("standing on", name));
}

enum size_t HUTS = 5;
enum size_t STOPS_PER_HUT = 14;
enum double HAMLET_WALK_SECONDS = 6;

void structureHamlet(ref Script world) {
    world.scene(hamletScene(&world.content.places.boxes));
    world.check(world.routeWaypoint(HUTS * STOPS_PER_HUT).exists, "every hut added its stair route");
    world.check(!world.routeWaypoint(HUTS * STOPS_PER_HUT + 1).exists, "and nothing else did");
    walk.spawn(world);
    float ground = world.altitude().value;
    world.press(HAMLET_WALK_SECONDS, Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] name = walk.nameOf(world,world.targetMaterial());
    world.check(walk.isOf(world.targetMaterial(), world.base.woodPlanks), "standing on %.*s instead of the first hut's floor", cast(int) name.length, name.ptr);
    world.check(world.altitude().value - ground > walk.LEAST_BLOCK_EDGE / 2, "stepped over the hut's threshold");
    world.claim(Topic.structures, "A hamlet has a stair route for each of its huts and nothing else, and its first hut is walked into from the start.", !world.isFailed, Measure.of("huts", HUTS), Measure.of("standing on", name));
}

enum double TOWER_WALK_SECONDS = 20;
enum float TOWER_MOST_WALKED_FRACTION = 0.8f;

void structureTower(ref Script world) {
    world.scene(towerScene(&world.content.places.boxes));
    walk.spawn(world);
    float start = world.traveled().value;
    float ground = world.altitude().value;
    float highest = ground;
    world.onStep(StepHook(&highestHook, &highest));
    world.press(TOWER_WALK_SECONDS, Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    world.onStep(StepHook.init);
    float walked = world.traveled().value - start;
    float free = walk.SPEED * TOWER_WALK_SECONDS;
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    Maybe!Material below = world.targetMaterial();
    const(char)[] name = walk.nameOf(world,below);
    world.check(world.isOnGround(), "standing inside the tower");
    world.check(world.altitude().value - ground > walk.LEAST_BLOCK_EDGE / 2, "rose %.3f, not onto the ground floor through the door", world.altitude().value - ground);
    world.check(highest - ground < walk.MOST_BLOCK_EDGE, "climbed %.3f, more than the door's threshold", highest - ground);
    world.check(walked < TOWER_MOST_WALKED_FRACTION * free, "walked %.3f of %.3f without reaching the far wall", walked, free);
    world.check(isBuiltFloor(world, below), "standing on %.*s instead of the ground floor", cast(int) name.length, name.ptr);
    world.claim(Topic.structures, "A tower's door is walked through onto its ground floor, over a threshold no higher than a block, and its far wall stops the walk.", !world.isFailed, Measure.of("walked", walked), Measure.of("highest over the ground", highest - ground), Measure.of("standing on", name));
}
