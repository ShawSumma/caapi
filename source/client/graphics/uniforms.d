module client.graphics.uniforms;

import core.stdc.math : expf, powf, sinhf, tanf;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : RADIANS_PER_DEGREE;
import base.units : Angle, Time;
import base.vector3 : Vec3, scaled;
import client.camera : CAMERA_FORWARD;
import client.graphics.frustum : FRUSTUM_PLANE_COUNT, Frustum, kleinDepthScale;
import client.graphics.matrices : MATRIX_FLOATS, determinant, flatten, matrixMultiply;
import client.world : LocalWorld, fogReach;
import common.color : ColorMatrix, SEEN_CHANNELS, Seen;
import common.look : Color;
import common.material : MaterialSet, hidden, lettered, without;
import common.node : ChunkLayout;
import common.perception : FRACTAL_BANDS;
import common.raycast.graph : GraphCastHit;
import geometry.cube : Cell;
import geometry.honeycomb : CUBE_RADIUS, cubeToNode;
import geometry.lorentz : Motion, Normal, Point, Vec4;

enum Angle HALF_VERTICAL_FOV = Angle(cast(float)(45 * RADIANS_PER_DEGREE));
enum float NEAR_PLANE = 1.0e-4f;

enum float SRGB_LINEAR_LIMIT = 0.04045f;
enum float SRGB_LINEAR_SLOPE = 12.92f;
enum float SRGB_OFFSET = 0.055f;
enum float SRGB_GAMMA = 2.4f;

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
    float[2] letteredPadding;
    MaterialSet letteredMaterials;
}

static assert(CommonUniforms.letteredMaterials.offsetof % (4 * float.sizeof) == 0);

struct PostSettings {
    float afterimage = 0;
    float[FRACTAL_BANDS] fractalGains = 0;

    bool isAmplifying() const {
        uint band = 0;
        while (band < FRACTAL_BANDS && fractalGains[band] == 0) {
            band += 1;
        }
        return band < FRACTAL_BANDS;
    }
}

struct HighlightTarget {
    float[MATRIX_FLOATS] model;
    Vec3!float low;
    Vec3!float high;
}

CommonUniforms commonUniforms(ref const LocalWorld world, LinearColor fogLinear, float widthOverHeight) {
    Frustum frustum = Frustum.fromVerticalTangent(tanf(HALF_VERTICAL_FOV.value) * world.view.fieldTangentScale.value, widthOverHeight);
    Motion!float camera = world.cameraInNearbyFrame() * Motion!float.shift(CAMERA_FORWARD.scaled(-world.view.eyeBack.value));
    float[MATRIX_FLOATS] cameraInverse = flatten(camera.inverse().m);
    float[MATRIX_FLOATS] projection = frustum.projection(NEAR_PLANE);
    Vec3!float sunward = world.sunward;
    return CommonUniforms(
        columnsOf(ColorMatrix.of(world.view.eye)),
        projection,
        cameraInverse,
        frustum.planes(),
        fogLinear,
        camera * Vec4!float([sunward.x, sunward.y, sunward.z, 1]),
        camera * Point!float.origin(),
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
        [0, 0],
        lettered,
    );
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
    settings.fractalGains = world.view.fractal;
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
    return perceived(world.fogColor, ColorMatrix.of(world.view.eye), 1 - world.view.oreSight.strength);
}

float srgbToLinear(float encoded) {
    if (encoded > SRGB_LINEAR_LIMIT) {
        return powf((encoded + SRGB_OFFSET) / (1.0f + SRGB_OFFSET), SRGB_GAMMA);
    } else {
        return encoded / SRGB_LINEAR_SLOPE;
    }
}
