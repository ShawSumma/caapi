module client.graphics.uniforms;

import core.stdc.math : expf, sinhf, tanf;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : RADIANS_PER_DEGREE;
import base.units : Angle, Time;
import base.vector3 : Vec3, scaled;
import client.camera : CAMERA_FORWARD;
import client.graphics.frustum : FRUSTUM_PLANE_COUNT, Frustum, kleinDepthScale;
import client.graphics.matrices : MATRIX_FLOATS, determinant, flatten, matrixMultiply;
import client.graphics.voxels.drawlist : DetailStage;
import client.graphics.voxels.textures : OCTAVES;
import client.world : LocalWorld, fogReach;
import common.color : ColorMatrix, SEEN_CHANNELS, Seen, srgbToLinear;
import common.look : Color;
import common.material : MaterialSet, hidden, lettered, without;
import common.node : ChunkLayout;
import common.perception : GRAIN_OCTAVES, GrainBands, SHAPE_OCTAVES, ViewEffects;
import common.raycast.graph : GraphCastHit;
import geometry.cube : Cell;
import geometry.honeycomb : CUBE_RADIUS, cubeToNode;
import geometry.lorentz : Motion, Normal, Point, Vec4;

enum Angle HALF_VERTICAL_FOV = Angle(cast(float)(45 * RADIANS_PER_DEGREE));
enum float NEAR_PLANE = 1.0e-4f;

struct LinearColor {
    float red;
    float green;
    float blue;
    float alpha;
}

struct CommonUniforms {
    float[MATRIX_FLOATS] seeing;
    float[MATRIX_FLOATS] projection;
    float[MATRIX_FLOATS] cameraInverse;
    Normal!float[FRUSTUM_PLANE_COUNT] frustumPlanes;
    LinearColor fogColor;
    Vec4!float sun;
    Point!float eye;
    float[4] shapeBands;
    float[4] patchBands;
    float[GRAIN_OCTAVES] grainGains;
    float[GRAIN_OCTAVES] grainScales;
    Frustum frustum;
    float depthScale;
    float fogReach;
    float fogSharpness;
    float viewParity;
    float cullSinhRadius;
    float warpStrength;
    float warpSeconds;
    float warpFrequency;
    float warpRateUp;
    float warpRateAcross;
    float sight;
    float sightGrey;
    float starOdds;
    float starCells;
    float textureSharpen;
    float textureSharpenScale;
    float flattenShare;
    Vec3!float up;
    float sunAway;
    float cornerPower;
    float soughtHueSpread;
    float soughtHueRate;
    float detailShown;
    float shapeDistance;
    float markRim;
    align(4 * float.sizeof) MaterialSet letteredMaterials;
}

static assert(CommonUniforms.letteredMaterials.offsetof % (4 * float.sizeof) == 0);

struct PostSettings {
    float afterimage = 0;
}

struct DetailUniforms {
    float[4] shapes = 0;
    float[4] patches = 0;
    float shown = 0;
}

DetailUniforms detailUniforms(ref const ViewEffects view, DetailStage stage) {
    DetailUniforms made;
    if (stage == DetailStage.shown && view.wantsSurfaceDetail()) {
        foreach (octave; 0 .. SHAPE_OCTAVES) {
            made.shapes[octave] = view.shapes.added[octave];
            made.patches[octave] = view.patches.added[octave];
        }
        made.shapes[SHAPE_OCTAVES] = view.shapeReach;
        made.patches[SHAPE_OCTAVES] = view.patchDistance;
        made.shown = 1;
    }
    return made;
}

struct HighlightTarget {
    float[MATRIX_FLOATS] model;
    Vec3!float low;
    Vec3!float high;
}

CommonUniforms commonUniforms(ref const LocalWorld world, LinearColor fogLinear, float widthOverHeight, DetailStage stage) {
    DetailUniforms detail = detailUniforms(world.view, stage);
    Frustum frustum = Frustum.fromVerticalTangent(tanf(HALF_VERTICAL_FOV.value) * world.view.fieldTangentScale.value, widthOverHeight);
    Motion!float camera = world.cameraInNearbyFrame() * Motion!float.shift(CAMERA_FORWARD.scaled(-world.view.eyeBack.value));
    float[MATRIX_FLOATS] cameraInverse = flatten(camera.inverse().m);
    float[MATRIX_FLOATS] projection = frustum.projection(NEAR_PLANE);
    Vec3!float sunward = world.sunward;
    return CommonUniforms(
        columnsOf(ColorMatrix.of(world.view.eye, world.view.spectrum)),
        projection,
        cameraInverse,
        frustum.planes(),
        fogLinear,
        camera * Vec4!float([sunward.x, sunward.y, sunward.z, 1]),
        camera * Point!float.origin(),
        detail.shapes,
        detail.patches,
        weightedGrain(world.view.grain),
        world.view.grain.scales,
        frustum,
        kleinDepthScale(NEAR_PLANE),
        fogReach(world.viewRadius()) * world.view.fogShare.value,
        world.view.fogSharpness,
        parityOf(determinant(matrixMultiply(projection, cameraInverse))),
        sinhf(CUBE_RADIUS),
        world.view.warp.strength,
        world.view.warpSeconds.value,
        world.view.warp.frequency,
        world.view.warp.rateUp,
        world.view.warp.rateAcross,
        world.view.oreSight.strength,
        world.view.oreSight.grey,
        world.view.oreSight.starOdds,
        world.view.oreSight.starCells,
        world.view.sharpening.amount,
        world.view.sharpening.scale,
        world.view.flatten,
        world.cameraUp,
        world.view.shading.sunAway,
        world.view.shading.cornerPower,
        world.view.sought.perUnit,
        world.view.sought.perSecond,
        detail.shown,
        world.view.shapeDistance,
        world.view.sought.rim,
        lettered,
    );
}

float[GRAIN_OCTAVES] weightedGrain(ref const GrainBands grain) {
    float[GRAIN_OCTAVES] made = 0;
    foreach (octave; 0 .. GRAIN_OCTAVES) {
        made[octave] = OCTAVES[octave].weight * grain.gains[octave];
    }
    return made;
}

float[MATRIX_FLOATS] columnsOf(ColorMatrix seeing) {
    float[MATRIX_FLOATS] made = 0;
    foreach (column; 0 .. SEEN_CHANNELS) {
        foreach (row; 0 .. SEEN_CHANNELS) {
            made[column * 4 + row] = seeing.columns[column][row];
        }
    }
    return made;
}

LinearColor perceived(Color color, ColorMatrix seeing, float kept) {
    LinearColor plain = linearOf(color);
    Seen seen = seeing.seen([plain.red, plain.green, plain.blue]);
    return LinearColor(seen[0] * kept, seen[1] * kept, seen[2] * kept, 1);
}

PostSettings postSettings(ref const LocalWorld world, Time frame) {
    PostSettings settings;
    if (world.view.afterimageTime.value > 0) {
        settings.afterimage = expf(-frame.value / world.view.afterimageTime.value);
    }
    return settings;
}

Maybe!HighlightTarget findHighlightTarget(ref const LocalWorld world) {
    Maybe!GraphCastHit hit = world.castCenterRay();
    if (!hit.exists) {
        return Maybe!HighlightTarget.init;
    } else {
        MaybeIndex!uint index = world.nearby[world.published].indexOf(world.graph.slotOf(hit.value.chunk.node).value);
        if (!index.exists) {
            return Maybe!HighlightTarget.init;
        } else {
            ChunkLayout layout = world.graph.layout;
            float[MATRIX_FLOATS] chunkToWorld = matrixMultiply(flatten(world.cachedNodes[index.value].transform.m), flatten(hit.value.chunk.corner.cubeToNode));
            Cell cell = hit.value.voxelCoords;
            Vec3!float low = Vec3!float(layout.gridToCube(cell.x), layout.gridToCube(cell.y), layout.gridToCube(cell.z));
            Vec3!float high = Vec3!float(layout.gridToCube(cell.x + 1), layout.gridToCube(cell.y + 1), layout.gridToCube(cell.z + 1));
            return Maybe!HighlightTarget.of(HighlightTarget(chunkToWorld, low, high));
        }
    }
}

float parityOf(float value) {
    if (value < 0) {
        return -1.0f;
    } else {
        return 1.0f;
    }
}

LinearColor linearOf(Color color) {
    return LinearColor(srgbToLinear(color.red), srgbToLinear(color.green), srgbToLinear(color.blue), 1);
}

MaterialSet unseenMaterials(ref const LocalWorld world) {
    return hidden.without(world.view.visible);
}

LinearColor perceivedFog(ref const LocalWorld world) {
    return perceived(world.fogColor, ColorMatrix.of(world.view.eye, world.view.spectrum), 1 - world.view.oreSight.strength);
}
