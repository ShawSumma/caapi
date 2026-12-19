module client.graphics.uniforms;

import core.stdc.math : cosh, expf, logf, powf, sinh, sinhf, tanf;
import base.numbers : clamped;
import common.worldgen.generation : anchorMotionOf;
import common.worldgen.shell : GARDEN_KINDS, Garden, HEDGE_CELLS, MOST_SHELL_REGIONS, PYRAMID_SIDE, SPONGE_SIDE, TERRACE_SIDE, NOISE_VARIANCE, WorldShell;
import client.farfield : ShellColors;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : RADIANS_PER_DEGREE, lowerOf;
import base.units : Angle, Time;
import base.vector3 : Vec3, scaled;
import client.camera : CAMERA_FORWARD;
import client.lenses : PlacedLens;
import client.graphics.frustum : FRUSTUM_PLANE_COUNT, Frustum, kleinDepthScale;
import client.graphics.matrices : MATRIX_FLOATS, determinant, flatten, matrixMultiply;
import client.graphics.voxels.drawlist : DetailStage, subPixelReach;
import client.structures : cellLengthOf;
import client.texels : OCTAVES;
import client.world : Adapting, LocalWorld, eyeGain, seenEye;
import client.farlands : LandUniforms, MOST_LAND_PLANES;
import common.worldgen.farmap : LAND_ABSENT;
import common.color : BandSeeing, COLOR_CHANNELS, ColorMatrix, Eye, SEEN_CHANNELS, srgbToLinear;
import base.units : Length;
import base.vector3 : ZERO_VECTOR;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.graph : Graph;
import common.material : ByteColor, MOST_CLEAR_MATERIALS, MaterialSet, blockTransmits, clear, clearList, clearSlotOf, has, hazy, hidden, joined, lettered, materialColors, refractions, within, without;
import common.node : ChunkLayout, ChunkSlot, ChunkState, cellIndex;
import geometry.honeycomb : Face;
import common.perception : DAYLIGHT_LEVEL, GRAIN_OCTAVES, GrainBands, Lens, SHAPE_OCTAVES, ViewEffects, lenses;
import common.raycast.graph : GraphCastHit;
import geometry.cube : Cell;
import geometry.honeycomb : CUBE_RADIUS, cubeToNode;
import geometry.lorentz : Mat4, Motion, Normal, Point, Vec4;
import plugins.api.api : Material;

enum Angle HALF_VERTICAL_FOV = Angle(cast(float)(45 * RADIANS_PER_DEGREE));
enum Time BRIGHTENING_TIME = Time(0.25f);
enum Time DARKENING_TIME = Time(1.0f);
enum float NEAR_PLANE = 1.0e-4f;

struct CommonUniforms {
    float[MATRIX_FLOATS] seeing;
    float[MATRIX_FLOATS] projection;
    float[MATRIX_FLOATS] cameraInverse;
    Normal!float[FRUSTUM_PLANE_COUNT] frustumPlanes;
    Point!float eye;
    float[4] shapeBands;
    float[4] patchBands;
    float[GRAIN_OCTAVES] grainGains;
    float[GRAIN_OCTAVES] grainScales;
    Frustum frustum;
    float depthScale;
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
    align(4 * float.sizeof) FarUniforms far;
    align(4 * float.sizeof) WaterUniforms water;
    align(4 * float.sizeof) LandUniforms lands;
}

static assert(CommonUniforms.lands.offsetof % (4 * float.sizeof) == 0);
enum uint SHADER_LAND_PLANES = 4;
static assert(MOST_LAND_PLANES == SHADER_LAND_PLANES);
enum float SHADER_LAND_ABSENT = -1024;
static assert(LAND_ABSENT == SHADER_LAND_ABSENT);

struct WaterUniforms {
    float[4][MOST_CLEAR_MATERIALS] absorptions = 0;
    float[4][MOST_CLEAR_MATERIALS] colors = 0;
    uint eyeIn;
}

static assert(CommonUniforms.water.offsetof % (4 * float.sizeof) == 0);
enum uint SHADER_CLEAR_MATERIALS = 7;
enum float BYTE_MOST = 255;
static assert(MOST_CLEAR_MATERIALS == SHADER_CLEAR_MATERIALS);

WaterUniforms waterUniforms(ref const LocalWorld world) {
    WaterUniforms made;
    float cell = cast(float) cellLengthOf(world.graph.layout);
    foreach (index, material; clearList.slice()) {
        foreach (part; 0 .. 3) {
            made.absorptions[index][part] = -logf(blockTransmits.ptr[material.id][part]) / cell;
        }
        float refraction = refractions.ptr[material.id];
        made.absorptions[index][3] = (refraction - 1) * (refraction - 1) / ((refraction + 1) * (refraction + 1));
        ByteColor color = materialColors.ptr[material.id];
        made.colors[index] = [srgbToLinear(color.red / BYTE_MOST), srgbToLinear(color.green / BYTE_MOST), srgbToLinear(color.blue / BYTE_MOST), refraction];
    }
    Maybe!Material atEye = materialAtEye(world);
    if (atEye.exists) {
        made.eyeIn = clearSlotOf(atEye.value);
    }
    return made;
}

struct EyeCell {
    Maybe!Material found;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        ubyte dimension = graph.layout.dimension;
        foreach (x; range.low.x .. range.high.x + 1) {
            foreach (y; range.low.y .. range.high.y + 1) {
                foreach (z; range.low.z .. range.high.z + 1) {
                    if (!found.exists && graph.chunks.at(slot).state == ChunkState.populated && !(frame.cell(graph.layout, slot.corner, Vec3!int(x, y, z)).distanceTo(ZERO_VECTOR) > 0)) {
                        found = Maybe!Material.of(graph.chunks.at(slot).voxels.at(cellIndex(dimension, x, y, z)));
                    }
                }
            }
        }
    }
}

Maybe!Material materialAtEye(ref const LocalWorld world) {
    EyeCell finder;
    if (world.graph.slotOf(world.cameraPosition.node).exists) {
        visitCells(world.graph, world.cameraPosition, Length(0), finder);
    }
    return finder.found;
}

static assert(CommonUniforms.far.offsetof % (4 * float.sizeof) == 0);
enum uint SHADER_SHELL_REGIONS = 16;
static assert(MOST_SHELL_REGIONS == SHADER_SHELL_REGIONS);
enum uint SHADER_GARDEN_KINDS = 9;
static assert(GARDEN_KINDS == SHADER_GARDEN_KINDS);

struct FarUniforms {
    float[MATRIX_FLOATS] fromWorld = 0;
    float[VECTOR_FLOATS][MOST_SHELL_REGIONS] directions = 0;
    float[VECTOR_FLOATS][MOST_SHELL_REGIONS] colors = 0;
    float[VECTOR_FLOATS][MOST_SHELL_REGIONS] spreads = 0;
    float coshRadius = 0;
    float warp = 0;
    float warpFrequency = 0;
    float warpGain = 0;
    float noiseVariance = 0;
    uint octaves;
    uint regions;
    float subPixel = 0;
    float cell = 0;
    float wallShare = 0;
    float relief = 0;
    uint mazeLevels;
    float reliefAmplitude = 0;
    float reliefFrequency = 0;
    float renderScale = 1;
    float wallAspect = 0;
    align(4 * float.sizeof) float[VECTOR_FLOATS] floorColor = 0;
    float[VECTOR_FLOATS] floorSpread = 0;
    float[VECTOR_FLOATS] stoneColor = 0;
    float loaded = 0;
    float hedgeHeight = 0;
}

enum uint SHADER_GARDEN_SPONGE = 6;
enum uint SHADER_GARDEN_PYRAMID = 7;
enum uint SHADER_GARDEN_TERRACES = 8;
enum double SHADER_HEDGE_CELLS = 2;
enum double SHADER_SPONGE_HALF = 13.5;
enum double SHADER_PYRAMID_HALF = 16;
enum double SHADER_TERRACE_HALF = 13.5;
static assert(Garden.sponge == SHADER_GARDEN_SPONGE && Garden.pyramid == SHADER_GARDEN_PYRAMID && Garden.terraces == SHADER_GARDEN_TERRACES);
static assert(HEDGE_CELLS == SHADER_HEDGE_CELLS && SPONGE_SIDE == 2 * SHADER_SPONGE_HALF && PYRAMID_SIDE == 2 * SHADER_PYRAMID_HALF && TERRACE_SIDE == 2 * SHADER_TERRACE_HALF);

static assert(FarUniforms.wallAspect.offsetof == FarUniforms.renderScale.offsetof + float.sizeof);
static assert(FarUniforms.floorColor.offsetof % (4 * float.sizeof) == 0);
static assert(FarUniforms.hedgeHeight.offsetof == FarUniforms.loaded.offsetof + float.sizeof);

FarUniforms farUniforms(ref const LocalWorld world, ref const ShellColors colors, uint pixelsTall, float renderScale) {
    FarUniforms made;
    made.renderScale = renderScale;
    made.loaded = cast(float) world.loadRadius();
    Motion!double nearbyToNode = world.cachedNodes[world.cameraNearbyIndex().value].transform.as!double();
    Motion!double nodeToAnchor = world.graph.ownView.anchorMotionOf(world.graph.slotOf(world.cameraPosition.node).value);
    made.fromWorld = flatten((nodeToAnchor * nearbyToNode.inverse()).as!float().m);
    const(WorldShell)* shell = &world.graph.structures.blueprint.shell;
    if (shell.exists) {
        made.cell = cast(float) cellLengthOf(world.graph.layout);
        made.wallShare = cast(float) shell.wallShare();
        made.wallAspect = cast(float) shell.sideAspect();
        made.mazeLevels = shell.mazeLevels;
        made.reliefAmplitude = cast(float)(shell.slope * shell.cell);
        made.reliefFrequency = cast(float)(sinh(shell.radius) / (shell.slopeLength * shell.cell));
        made.relief = cast(float)(shell.radius - shell.innermost() + shell.cell);
        made.hedgeHeight = cast(float) shell.hedgeHeight;
        made.floorColor[0] = colors.floor.red;
        made.floorColor[1] = colors.floor.green;
        made.floorColor[2] = colors.floor.blue;
        made.stoneColor[0] = colors.stone.red;
        made.stoneColor[1] = colors.stone.green;
        made.stoneColor[2] = colors.stone.blue;
        made.floorSpread[0] = colors.floorSpread.red;
        made.floorSpread[1] = colors.floorSpread.green;
        made.floorSpread[2] = colors.floorSpread.blue;
        made.subPixel = subPixelReach(made.cell, pixelsTall, HALF_VERTICAL_FOV.value);
        foreach (index, ref region; shell.regions.slice()) {
            foreach (axis; 0 .. 3) {
                made.directions[index][axis] = cast(float) region.direction[axis];
            }
            made.colors[index][0] = colors.colors[index].red;
            made.colors[index][1] = colors.colors[index].green;
            made.colors[index][2] = colors.colors[index].blue;
            made.spreads[index][0] = colors.spreads[index].red;
            made.spreads[index][1] = colors.spreads[index].green;
            made.spreads[index][2] = colors.spreads[index].blue;
        }
        made.coshRadius = cast(float) cosh(shell.radius);
        made.warp = cast(float) shell.warp;
        made.warpFrequency = cast(float) shell.warpFrequency;
        made.warpGain = cast(float) shell.warpGain;
        made.noiseVariance = cast(float) NOISE_VARIANCE;
        made.octaves = shell.octaves;
        made.regions = cast(uint) shell.regions.length;
    }
    return made;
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
    Eye seeing = seenEye(world);
    BandSeeing body = BandSeeing.of(seeing, world.view.spectrum);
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
    float gain = 1;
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

CommonUniforms commonUniforms(ref const LocalWorld world, uint pixelsWide, uint pixelsTall, float renderScale, DetailStage stage, ref const ShellColors shellColors) {
    float widthOverHeight = cast(float) pixelsWide / cast(float) pixelsTall;
    DetailUniforms detail = detailUniforms(world.view, stage);
    Frustum frustum = Frustum.fromVerticalTangent(tanf(HALF_VERTICAL_FOV.value) * world.view.fieldTangentScale.value, widthOverHeight);
    Motion!float camera = world.cameraInNearbyFrame() * Motion!float.shift(CAMERA_FORWARD.scaled(-world.view.eyeBack.value));
    float[MATRIX_FLOATS] cameraInverse = flatten(camera.inverse().m);
    float[MATRIX_FLOATS] projection = frustum.projection(NEAR_PLANE);
    Eye seeing = seenEye(world);
    return CommonUniforms(
        columnsOf(ColorMatrix.of(seeing, world.view.spectrum)),
        projection,
        cameraInverse,
        frustum.planes(),
        camera * Point!float.origin(),
        detail.shapes,
        detail.patches,
        weightedGrain(world.view.grain),
        world.view.grain.scales,
        frustum,
        kleinDepthScale(NEAR_PLANE),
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
        farUniforms(world, shellColors, pixelsTall, renderScale),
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

PostSettings postSettings(ref const LocalWorld world, Time frame) {
    PostSettings settings;
    if (world.view.afterimageTime.value > 0) {
        settings.afterimage = expf(-frame.value / world.view.afterimageTime.value);
    }
    if (world.adaptedLight.exists && world.view.mostGain > 1) {
        settings.gain = eyeGain(world.adaptedLight.value, world.view.mostGain);
    }
    return settings;
}

void adaptEye(ref LocalWorld world, float arriving, Time frame) {
    float target = lowerOf(arriving, DAYLIGHT_LEVEL);
    if (!world.adaptedLight.exists || world.adapting == Adapting.placed) {
        world.adaptedLight = Maybe!float.of(target);
        world.adapting = Adapting.following;
    } else {
        Time settling = DARKENING_TIME;
        if (target > world.adaptedLight.value) {
            settling = BRIGHTENING_TIME;
        }
        float kept = expf(-frame.value / settling.value);
        world.adaptedLight = Maybe!float.of(target * powf(world.adaptedLight.value / target, kept));
    }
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

MaterialSet unseenMaterials(ref const LocalWorld world, ref const CommonUniforms uniforms) {
    return hidden.without(world.view.visible).without(uniforms.lenses.lensOnly);
}
