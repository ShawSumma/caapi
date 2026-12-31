module check.farrock;

import core.stdc.math : fabs, log, sqrt;
import check.script : Script;
import check.walk : SETTLE_SECONDS, noclip;
import base.maybe : Maybe, MaybeIndex;
import base.vector3 : Vec3;
import client.farfield : SurfaceColors;
import client.farlands : FarLands, LandPlanes, LandUniforms, landPlanesAt;
import client.world : LocalWorld;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.climatehere : ensureBottomAt, ensurePlaneHeight;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : ROOT;
import geometry.lorentz : Motion, Vec4;
import plugins.controls.keys : Key;

enum float ROCK_OVER = 3;
enum double ROCK_AGREES = 0.05;
enum double ROCK_LEAST_FACING = 1e-6;

Maybe!double rockMeeting(ref const LandUniforms lands, uint entry, Vec4!double eye, Vec4!double toward) {
    Vec4!double horosphere = Vec4!double([lands.normals[entry][0], lands.normals[entry][1], lands.normals[entry][2], lands.normals[entry][3]]);
    double over = -horosphere.minkowski(eye);
    double rising = -horosphere.minkowski(toward);
    double inside = 1 - (over * over - rising * rising);
    if (inside < 0) {
        return Maybe!double.init;
    } else {
        double near = (over - rising) / (1 + sqrt(inside));
        double far = (1 + sqrt(inside)) / (over + rising);
        if (near > 1) {
            return Maybe!double.of(log(near));
        } else if (over + rising > ROCK_LEAST_FACING * over && far > 1) {
            return Maybe!double.of(log(far));
        } else {
            return Maybe!double.init;
        }
    }
}

double metOr(Maybe!double met) {
    if (met.exists) {
        return met.value;
    } else {
        return -1;
    }
}

void farRock(ref Script world) {
    world.defaultWorld();
    world.mode(MovementMode.noclip);
    Graph* graph = &world.game.world.graph;
    Position start = world.game.characterState.position;
    float bottom = graph.view.ensureBottomAt(ROOT, start);
    world.check(bottom < float.infinity, "no bottom rock lies under the start");
    if (!world.isFailed) {
        noclip(world, graph.view.ensurePlaneHeight(ROOT, start) + bottom - ROCK_OVER, Key.sink);
        world.live();
        world.wait(SETTLE_SECONDS);
        LocalWorld* local = &world.game.world;
        Position camera = local.cameraPosition;
        MaybeIndex!uint near = local.cameraNearbyIndex();
        world.check(near.exists, "the camera's node is not in the nearby set");
        if (!world.isFailed) {
            Motion!double toNearby = local.nearby[local.published].nodes.ptr[near.value].transform.as!double();
            LandPlanes planes = landPlanesAt(*local, camera, toNearby);
            FarLands lands;
            SurfaceColors surfaces = SurfaceColors.make(local.graph.materials);
            LandUniforms made = lands.uniformsOf(*local, planes, surfaces);
            bool listed = planes.count < made.normals.length && ((made.mapped >> planes.count) & 1) == 1 && made.unders[planes.count][3] > 0;
            double over = graph.view.ensureBottomAt(ROOT, camera) + graph.view.ensurePlaneHeight(ROOT, camera);
            Vec3!float up = (*graph).ensureGravityAt(camera).up;
            Vec4!double down = toNearby * (camera.local.as!double() * Vec4!double([-up.x, -up.y, -up.z, 0]));
            Maybe!double below;
            Maybe!double above;
            if (listed) {
                below = rockMeeting(made, planes.count, planes.eye, down);
                above = rockMeeting(made, planes.count, planes.eye, down * -1.0);
            }
            world.check(listed && below.exists && fabs(below.value - over) < ROCK_AGREES && !above.exists, "%.3f units over the bottom rock the far rock is met %.3f down and %.3f up, -1 for none, past %u land planes", over, metOr(below), metOr(above), planes.count);
            lands.release();
            surfaces.release();
        }
    }
}
