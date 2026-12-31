module check.aiming;

import core.stdc.math : atan2, sqrt;
import base.units : Angle, Length;
import base.vector3 : scaled;
import climb = check.climb;
import check.script : Script, degrees;
import walk = check.walk;
import client.camera : CAMERA_FORWARD;
import client.world : LocalWorld;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.structure : SiteFrame, nodeToNode, preciseNodeToNode;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.controls.bindings : Rules;

enum uint AIM_TRIES = 6;

Motion!float eyeOf(ref const LocalWorld world) {
    return world.cameraPosition.local * Motion!float.shift(CAMERA_FORWARD.scaled(-world.view.eyeBack.value));
}

Vec4!float seenFromEye(ref const LocalWorld world, Position at) {
    const(Graph)* graph = &world.graph;
    Point!float there = graph.ownView.nodeToNode(graph.slotOf(at.node).value, graph.slotOf(world.cameraPosition.node).value) * at.local * Point!float.origin();
    return (eyeOf(world).inverse() * there).v;
}

Vec4!double directionFromEye(ref const LocalWorld world, Position at) {
    const(Graph)* graph = &world.graph;
    Motion!double between = graph.ownView.preciseNodeToNode(graph.slotOf(at.node).value, graph.slotOf(world.cameraPosition.node).value);
    Vec4!double there = eyeOf(world).inverse().as!double() * between * at.local.as!double() * Vec4!double.origin();
    double length = sqrt(there.c[0] * there.c[0] + there.c[1] * there.c[1] + there.c[2] * there.c[2]);
    return Vec4!double([there.c[0] / length, there.c[1] / length, there.c[2] / length, 0]);
}

void viewColumn(ref Script view, SiteFrame segment, float x, float y, float z, float toX, float toY, float toZ) {
    view.game.rules = Rules.creative;
    view.mode(MovementMode.noclip);
    view.game.placeAt(walk.columnPosition(view, segment, x, y, z), Length(0));
    view.wait(walk.SETTLE_SECONDS);
    view.look(climb.waypointTo(view, walk.columnPosition(view, segment, toX, toY, toZ)).yaw, degrees(0));
    view.step();
}

void aimAt(ref Script view, Position at) {
    foreach (_; 0 .. AIM_TRIES) {
        view.step();
        Vec4!double seen = directionFromEye(view.game.world, at);
        float yaw = cast(float) atan2(seen.c[0], -seen.c[2]);
        float pitch = cast(float) atan2(seen.c[1], sqrt(seen.c[0] * seen.c[0] + seen.c[2] * seen.c[2]));
        view.look(Angle(yaw), Angle(-pitch));
    }
}
