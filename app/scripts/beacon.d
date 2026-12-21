module app.scripts.beacon;

import core.stdc.math : fabs;
import app.script : Script, degrees;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.tests : AHEAD_DEGREES;
import walk = app.scripts.walk;
import base.numbers : RADIANS_PER_DEGREE;
import common.character.controller : MovementMode;
import plugins.game.beacons : BeaconSighting, sightingOf;
import plugins.game.keys : Key;

enum uint BEACON_SLOT = 9;
enum float BEACON_AWAY = 6.0f;
enum float BEACON_DISTANCE_TOLERANCE = 0.3f;
enum double BEHIND_DEGREES = 150;

void beaconHome(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.material(BEACON_SLOT);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && world.game.beacons.length == 1, "placed no beacon");
    if (!world.isFailed) {
        world.look(degrees(0), degrees(-AHEAD_DEGREES));
        float near = world.game.sightingOf(world.game.beacons.ptr[0]).distance.value;
        world.mode(MovementMode.noclip);
        world.press(BEACON_AWAY / walk.NOCLIP_SPEED, Key.back);
        world.step();
        BeaconSighting far = world.game.sightingOf(world.game.beacons.ptr[0]);
        double toward = world.game.yawToward(far.direction).value / RADIANS_PER_DEGREE;
        world.claim(Topic.navigation, "Backing straight away from a beacon, its distance grows by the distance travelled.", fabs(far.distance.value - near - BEACON_AWAY) < BEACON_DISTANCE_TOLERANCE, Measure.of("distance at first", near), Measure.of("backed away by", BEACON_AWAY), Measure.of("distance then", far.distance.value));
        world.claim(Topic.navigation, "A beacon the player backed away from still lies ahead.", fabs(toward) < 180 - BEHIND_DEGREES, Measure.of("direction off straight ahead (degrees)", toward));
        world.press(BEACON_AWAY / walk.NOCLIP_SPEED, Key.forward);
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS);
        world.look(degrees(0), degrees(AHEAD_DEGREES));
        world.check(world.breakBlock() && world.game.beacons.length == 0, "breaking the beacon left %zu beacons", world.game.beacons.length);
    }
}
