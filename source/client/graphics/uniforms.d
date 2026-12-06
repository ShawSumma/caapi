module client.graphics.uniforms;

import core.stdc.math : expf, sinhf, tanf;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : RADIANS_PER_DEGREE, lowerOf;
import base.units : Angle, Time;
import base.vector3 : Vec3, scaled;
import client.camera : CAMERA_FORWARD;
import client.lenses : PlacedLens;
import client.graphics.frustum : FRUSTUM_PLANE_COUNT, Frustum, kleinDepthScale;
import client.graphics.matrices : MATRIX_FLOATS, determinant, flatten, matrixMultiply;
import client.graphics.voxels.drawlist : DetailStage;
import client.graphics.voxels.textures : OCTAVES;
import client.world : LocalWorld, fogReach;
import common.color : BandSeeing, COLOR_CHANNELS, ColorMatrix, SEEN_CHANNELS, Seen, srgbToLinear;
import common.look : Color;
import common.material : MaterialSet, clear, hazy, hidden, joined, lettered, within, without;
import common.node : ChunkLayout;
import common.perception : GRAIN_OCTAVES, GrainBands, Lens, SHAPE_OCTAVES, ViewEffects, lenses;
import common.raycast.graph : GraphCastHit;
import geometry.cube : Cell;
import geometry.honeycomb : CUBE_RADIUS, cubeToNode;
import geometry.lorentz : Mat4, Motion, Normal, Point, Vec4;
import plugins.api.api : Material;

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
    align(4 * float.sizeof) MaterialSet hazyMaterials;
    align(4 * float.sizeof) MaterialSet clearMaterials;
    align(4 * float.sizeof) LensUniforms lenses;
}

static assert(CommonUniforms.letteredMaterials.offsetof % (4 * float.sizeof) == 0);
static assert(CommonUniforms.hazyMaterials.offsetof % (4 * float.sizeof) == 0);
static assert(CommonUniforms.lenses.offsetof % (4 * float.sizeof) == 0);

enum uint LENS_CELLS = 16;
enum uint CELL_FACES = 6;
enum uint VECTOR_FLOATS = 4;
enum uint MAP_FLOATS = COLOR_CHANNELS * COLOR_CHANNELS;
enum uint MAP_VECTORS = (MAP_FLOATS + VECTOR_FLOATS - 1) / VECTOR_FLOATS;
enum uint CUBE_CORNERS = 8;
enum uint FACE_CORNERS = 4;
enum float SHARED_CORNER = 1e-4f;

struct LensUniforms {
    MaterialSet lensOnly;
    float[VECTOR_FLOATS][COLOR_CHANNELS] bodySeeing;
    float[VECTOR_FLOATS][LENS_CELLS * CELL_FACES] planes;
    float[VECTOR_FLOATS][LENS_CELLS * MAP_VECTORS] maps;
    MaterialSet[LENS_CELLS] reveals;
    uint[LENS_CELLS] elements;
    uint count;
}

struct SeenLens {
    Vec4!float[CUBE_CORNERS] corners;
    Vec4!float center;
    float coshAway;
    Material material;
}

Maybe!SeenLens seenLens(ref const LocalWorld world, PlacedLens placed, Point!float eye) {
    MaybeIndex!uint slot = world.graph.slotOf(placed.chunk.node);
    if (!slot.exists) {
        return Maybe!SeenLens.init;
    }
    MaybeIndex!uint index = world.nearby[world.published].indexOf(slot.value);
    if (!index.exists) {
        return Maybe!SeenLens.init;
    }
    ChunkLayout layout = world.graph.layout;
    uint dimension = layout.dimension;
    uint[3] cell = [placed.cell % dimension, placed.cell / dimension % dimension, placed.cell / (dimension * dimension)];
    Mat4!float toWorld = world.cachedNodes[index.value].transform.m * cubeToNode(placed.chunk.corner);
    SeenLens made;
    made.material = placed.material;
    foreach (corner; 0 .. CUBE_CORNERS) {
        float[3] grid;
        foreach (axis; 0 .. 3) {
            grid[axis] = layout.gridToCube(cell[axis] + ((corner >> axis) & 1));
        }
        made.corners[corner] = toWorld * Vec4!float([grid[0], grid[1], grid[2], 1]);
    }
    made.center = toWorld * Vec4!float([layout.cellCenterAlong(cell[0]), layout.cellCenterAlong(cell[1]), layout.cellCenterAlong(cell[2]), 1]);
    made.coshAway = made.center.toPoint().coshDistance(eye);
    return Maybe!SeenLens.of(made);
}

Vec4!float spannedBy(Vec4!float a, Vec4!float b, Vec4!float c) {
    float[4] made;
    foreach (skipped; 0 .. 4) {
        uint[3] kept;
        uint count = 0;
        foreach (axis; 0 .. 4) {
            if (axis != skipped) {
                kept[count] = axis;
                count += 1;
            }
        }
        float minor = a.c[kept[0]] * (b.c[kept[1]] * c.c[kept[2]] - b.c[kept[2]] * c.c[kept[1]]) - a.c[kept[1]] * (b.c[kept[0]] * c.c[kept[2]] - b.c[kept[2]] * c.c[kept[0]]) + a.c[kept[2]] * (b.c[kept[0]] * c.c[kept[1]] - b.c[kept[1]] * c.c[kept[0]]);
        if (skipped % 2 == 0) {
            made[skipped] = minor;
        } else {
            made[skipped] = -minor;
        }
    }
    return Vec4!float(made);
}

float euclidean(Vec4!float a, Vec4!float b) {
    return a.c[0] * b.c[0] + a.c[1] * b.c[1] + a.c[2] * b.c[2] + a.c[3] * b.c[3];
}

Vec4!float facePlane(ref const SeenLens lens, uint axis, uint side) {
    Vec4!float[4] on;
    uint count = 0;
    foreach (corner; 0 .. CUBE_CORNERS) {
        if (((corner >> axis) & 1) == side) {
            on[count] = lens.corners[corner];
            count += 1;
        }
    }
    Vec4!float plane = spannedBy(on[0], on[1], on[3]);
    if (euclidean(plane, lens.center) < 0) {
        return -plane;
    } else {
        return plane;
    }
}

bool isSameCorner(Vec4!float a, Vec4!float b) {
    Vec4!float apart = a * (1 / a.c[3]) - b * (1 / b.c[3]);
    return euclidean(apart, apart) < SHARED_CORNER * SHARED_CORNER;
}

bool isTouching(ref const SeenLens a, ref const SeenLens b) {
    uint met = 0;
    foreach (corner; a.corners) {
        foreach (other; b.corners) {
            if (isSameCorner(corner, other)) {
                met += 1;
            }
        }
    }
    return a.material == b.material && met == FACE_CORNERS;
}

uint rootOf(ref const uint[LENS_CELLS] elements, uint cell) {
    uint at = cell;
    while (elements[at] != at) {
        at = elements[at];
    }
    return at;
}

LensUniforms lensUniforms(ref const LocalWorld world, Point!float eye) {
    LensUniforms made;
    SeenLens[LENS_CELLS] nearest;
    uint count = 0;
    foreach (placed; world.lenses.placed.slice()) {
        Maybe!SeenLens seen = seenLens(world, placed, eye);
        if (seen.exists && (count < LENS_CELLS || seen.value.coshAway < nearest[count - 1].coshAway)) {
            uint at = lowerOf(count, LENS_CELLS - 1);
            while (at > 0 && nearest[at - 1].coshAway > seen.value.coshAway) {
                nearest[at] = nearest[at - 1];
                at -= 1;
            }
            nearest[at] = seen.value;
            count = lowerOf(count + 1, LENS_CELLS);
        }
    }
    BandSeeing body = BandSeeing.of(world.view.eye, world.view.spectrum);
    foreach (band; 0 .. COLOR_CHANNELS) {
        made.bodySeeing[band][0 .. SEEN_CHANNELS] = body.columns[band];
    }
    foreach (cell; 0 .. count) {
        made.elements[cell] = cell;
        foreach (other; 0 .. cell) {
            if (isTouching(nearest[cell], nearest[other])) {
                made.elements[rootOf(made.elements, cell)] = rootOf(made.elements, other);
            }
        }
    }
    MaterialSet revealed;
    foreach (cell; 0 .. count) {
        made.elements[cell] = rootOf(made.elements, cell);
        foreach (axis; 0 .. 3) {
            foreach (side; 0 .. 2) {
                made.planes[cell * CELL_FACES + axis * 2 + side] = facePlane(nearest[cell], axis, side).c;
            }
        }
        const(Lens)* lens = &lenses.ptr[nearest[cell].material.id];
        foreach (band; 0 .. COLOR_CHANNELS) {
            foreach (row; 0 .. COLOR_CHANNELS) {
                uint at = band * COLOR_CHANNELS + row;
                made.maps[cell * MAP_VECTORS + at / VECTOR_FLOATS][at % VECTOR_FLOATS] = lens.map.columns[band][row];
            }
        }
        made.reveals[cell] = lens.reveals;
        revealed = revealed.joined(lens.reveals);
    }
    made.lensOnly = hidden.without(world.view.visible).within(revealed);
    made.count = count;
    return made;
}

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
        hazy,
        clear,
        lensUniforms(world, camera * Point!float.origin()),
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

MaterialSet unseenMaterials(ref const LocalWorld world, ref const CommonUniforms uniforms) {
    return hidden.without(world.view.visible).without(uniforms.lenses.lensOnly);
}

LinearColor perceivedFog(ref const LocalWorld world) {
    return perceived(world.fogColor, ColorMatrix.of(world.view.eye, world.view.spectrum), 1 - world.view.oreSight.strength);
}
