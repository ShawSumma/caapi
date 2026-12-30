module check.demo;

import check.caves : Over, enterOver;
import check.claims : Measure, Topic, claim;
import check.script : Script, degrees;
import walk = check.walk;
import base.numbers : RADIANS_PER_DEGREE, higherOf, lowerOf;
import base.vector3 : Vec3;
import client.camera : CAMERA_FORWARD;
import common.character.controller : MovementMode;
import common.position : Position;
import core.stdc.math : acos, fabs;
import geometry.lorentz : Point, Vec4;
import plugins.game.disk : DiskReach;
import plugins.game.keys : Key;

enum float PENTAGON_SIDE = 1.0613f;
enum uint PENTAGON_SIDES = 5;
enum double QUARTER_TURN = 90;
enum double QUARTER_TOLERANCE = 3;
enum double STRAIGHT_TOLERANCE = 0.5;
enum float CLOSED_SHARE = 0.25f;

Vec4!float facingAt(ref Script world, Position at) {
    Vec3!float forward = world.game.camera.heading.rotate(CAMERA_FORWARD);
    return at.local * Vec4!float([forward.x, forward.y, forward.z, 0]);
}

float pentagonLap(ref Script world) {
    world.look(degrees(0), degrees(0));
    world.resetCompass();
    float before = world.compassOff().value;
    foreach (_; 0 .. PENTAGON_SIDES) {
        world.press(PENTAGON_SIDE / walk.NOCLIP_SPEED, Key.forward);
        world.look(degrees(QUARTER_TURN), degrees(0));
    }
    world.step();
    return world.compassOff().value - before;
}

void demoHolonomy(ref Script world) {
    world.plane(degrees(0));
    world.mode(MovementMode.noclip);
    world.resetCompass();
    world.press(0.2f / walk.NOCLIP_SPEED, Key.forward);
    double straight = world.compassOff().value / RADIANS_PER_DEGREE;
    world.claim(Topic.navigation, "Going straight ahead does not turn the compass.", fabs(straight) < STRAIGHT_TOLERANCE, Measure.of("compass turned by (degrees)",straight));
    Position start = world.game.characterState.position;
    Vec4!float first = facingAt(world, start);
    double off = pentagonLap(world) / RADIANS_PER_DEGREE;
    Position end = world.game.characterState.position;
    float apart = (end.local * Point!float.origin()).distance(start.local * Point!float.origin());
    double facing = acos(higherOf(lowerOf(first.minkowski(facingAt(world, end)), 1.0f), -1.0f)) / RADIANS_PER_DEGREE;
    world.claim(Topic.space, "A walk of five equal legs with a right turn after each ends where it began. In flat space it would take four.", end.node == start.node && apart < CLOSED_SHARE * PENTAGON_SIDE, Measure.of("leg length", PENTAGON_SIDE), Measure.of("ended this far from its start", apart));
    world.claim(Topic.space, "After those five legs and five right turns, a turn and a quarter in all, the walker faces the way it first faced.", end.node == start.node && facing < QUARTER_TOLERANCE, Measure.of("facing off its first direction (degrees)", facing));
    world.claim(Topic.navigation, "The compass holds the direction it was set to while the player turns: after five right turns it reads a quarter turn off.", fabs(fabs(off) - QUARTER_TURN) < QUARTER_TOLERANCE, Measure.of("compass turned by (degrees)",off));
}

enum double GROWTH_SECONDS = 3;
enum uint GROWTH_FIRST_STEP = 2;
enum uint GROWTH_LAST_STEP = 5;
enum double LEAST_GROWTH = 2;

void demoGrowth(ref Script world) {
    enterOver(world, Over.city);
    world.live();
    world.wait(GROWTH_SECONDS);
    DiskReach growth;
    growth.update(world.game.world);
    foreach (step; GROWTH_FIRST_STEP .. GROWTH_LAST_STEP + 1) {
        double rate = cast(double) growth.within[step] / growth.within[step - 1];
        world.claim(Topic.space, "Each further step through the honeycomb more than doubles the number of cells within reach.", rate > LEAST_GROWTH, Measure.of("steps", step), Measure.of("cells within them", growth.within[step]), Measure.of("cells within one step fewer", growth.within[step - 1]), Measure.of("growth", rate));
    }
    growth.release();
}
