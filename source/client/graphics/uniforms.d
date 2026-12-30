module client.graphics.uniforms;

import core.stdc.math : cosh, expf, logf, sinh, sinhf, tanf;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : RADIANS_PER_DEGREE, clamped, lowerOf;
import base.units : Angle, Length, Time;
import base.vector3 : Vec3, ZERO_VECTOR, scaled;
import client.camera : CAMERA_FORWARD;
import client.farfield : ShellColors;
import client.farlands : LandUniforms;
import client.frustum : FRUSTUM_PLANE_COUNT, Frustum, kleinDepthScale;
import client.graphics.matrices : determinant, matrixMultiply;
import client.graphics.voxels.drawlist : DetailStage, subPixelReach;
import client.hosting : cellLengthOf;
import client.lenses : PlacedLens;
import client.texels : OCTAVES, Subpixels;
import client.world : LocalWorld;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.color : BandSeeing, COLOR_CHANNELS, ColorMatrix, SEEN_CHANNELS, Seen, srgbToLinear;
import common.detail : DetailSampler;
import common.finish : DYE_SLOTS, MAKE_SLOTS;
import common.graph : Graph;
import common.material : ByteColor, MOST_CLEAR_MATERIALS, MOST_MATERIALS, Material, MaterialSet, Materials, Tint, clearSlotOf, has, joined, within, without;
import common.node : ChunkLayout, ChunkSlot, ChunkState, cellIndex;
import common.perception : GRAIN_OCTAVES, GrainBands, Lens, SHAPE_OCTAVES, ViewEffects, darkWeights;
import common.raycast.graph : GraphCastHit;
import common.worldgen.generation : anchorMotionOf;
import common.worldgen.shell : MOST_SHELL_REGIONS, NOISE_VARIANCE, WorldShell;
import geometry.honeycomb : CUBE_RADIUS, Face, cubeScale, cubeToNode;
import geometry.lorentz : MATRIX_FLOATS, Mat4, Motion, Normal, Point, Vec4, flatten;

enum Angle HALF_VERTICAL_FOV = Angle(cast(float)(45 * RADIANS_PER_DEGREE));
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
    float[VECTOR_FLOATS] darkLook;
    Frustum halfTangents;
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
    float darkSight;
    float subpixels;
    uint subpixelFit;
    float cubeScale;
    align(4 * float.sizeof) MaterialSet hazyMaterials;
    align(4 * float.sizeof) MaterialSet clearMaterials;
    align(4 * float.sizeof) MaterialSet facetedMaterials;
    align(4 * float.sizeof) LensUniforms lenses;
    align(4 * float.sizeof) FarUniforms far;
    align(4 * float.sizeof) WaterUniforms water;
    align(4 * float.sizeof) LandUniforms lands;
    uint[MOST_MATERIALS] noises;
    float[VECTOR_FLOATS][MAKE_SLOTS] makeTints;
    float[VECTOR_FLOATS][DYE_SLOTS] dyeTints;
}

static assert(CommonUniforms.makeTints.offsetof % (4 * float.sizeof) == 0);

void layTints(uint slots)(const(Tint)[] tints, ref float[VECTOR_FLOATS][slots] made) {
    foreach (ref tint; made) {
        tint = 1;
    }
    foreach (index, ref tint; tints) {
        made[index + 1] = [tint.light[0], tint.light[1], tint.light[2], 1];
    }
}

static assert(CommonUniforms.lands.offsetof % (4 * float.sizeof) == 0);

struct WaterUniforms {
    float[4][MOST_CLEAR_MATERIALS] absorptions = 0;
    float[4][MOST_CLEAR_MATERIALS] colors = 0;
    uint eye;
}

static assert(CommonUniforms.water.offsetof % (4 * float.sizeof) == 0);
enum float BYTE_MOST = 255;

WaterUniforms waterUniforms(ref const LocalWorld world) {
    WaterUniforms made;
    float cell = cast(float) cellLengthOf(world.graph.layout);
    const(Materials)* materials = &world.graph.materials();
    foreach (index, material; materials.clearList.slice()) {
        foreach (part; 0 .. 3) {
            made.absorptions[index][part] = -logf(materials.blockTransmits.ptr[material.id][part]) / cell;
        }
        float refraction = materials.refractions.ptr[material.id];
        made.absorptions[index][3] = (refraction - 1) * (refraction - 1) / ((refraction + 1) * (refraction + 1));
        ByteColor color = materials.colors.ptr[material.id];
        made.colors[index] = [srgbToLinear(color.red / BYTE_MOST), srgbToLinear(color.green / BYTE_MOST), srgbToLinear(color.blue / BYTE_MOST), refraction];
    }
    Maybe!Material atEye = materialAtEye(world);
    if (atEye.exists) {
        made.eye = (*materials).clearSlotOf(atEye.value);
    }
    return made;
}

uint[MOST_MATERIALS] layerNoises(ref const Materials materials) {
    uint[MOST_MATERIALS] made;
    foreach (layer, noise; materials.noises.slice()[1 .. $]) {
        made[layer] = noise;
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
        made.floorColor = colors.floor.vector();
        made.stoneColor = colors.stone.vector();
        made.floorSpread = colors.floorSpread.vector();
        made.subPixel = subPixelReach(made.cell, pixelsTall, HALF_VERTICAL_FOV.value);
        foreach (index, ref region; shell.regions.slice()) {
            foreach (axis; 0 .. 3) {
                made.directions[index][axis] = cast(float) region.direction[axis];
            }
            made.colors[index] = colors.colors[index].vector();
            made.spreads[index] = colors.spreads[index].vector();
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

static assert(CommonUniforms.hazyMaterials.offsetof % (4 * float.sizeof) == 0);
static assert(CommonUniforms.lenses.offsetof % (4 * float.sizeof) == 0);

enum uint LENS_CELLS = 16;
enum uint CELL_FACES = 6;
enum uint VECTOR_FLOATS = 4;
enum uint MAP_FLOATS = COLOR_CHANNELS * COLOR_CHANNELS;
enum uint MAP_VECTORS = (MAP_FLOATS + VECTOR_FLOATS - 1) / VECTOR_FLOATS;
enum uint CUBE_CORNERS = 8;
enum uint CELL_FACE_CORNERS = 4;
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
    } else {
        MaybeIndex!uint index = world.nearby[world.published].indexOf(slot.value);
        if (!index.exists) {
            return Maybe!SeenLens.init;
        } else {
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
    }
}

Vec4!float spannedBy(Vec4!float a, Vec4!float b, Vec4!float c) {
    Mat4!float under;
    foreach (axis; 0 .. 4) {
        under.c[axis][1] = a.c[axis];
        under.c[axis][2] = b.c[axis];
        under.c[axis][3] = c.c[axis];
    }
    float[4] made;
    foreach (skipped; 0 .. 4) {
        if (skipped % 2 == 0) {
            made[skipped] = under.minor(skipped);
        } else {
            made[skipped] = -under.minor(skipped);
        }
    }
    return Vec4!float(made);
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
    if (plane.dot(lens.center) < 0) {
        return -plane;
    } else {
        return plane;
    }
}

bool isSameCorner(Vec4!float a, Vec4!float b) {
    Vec4!float apart = a * (1 / a.c[3]) - b * (1 / b.c[3]);
    return apart.dot(apart) < SHARED_CORNER * SHARED_CORNER;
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
    return a.material == b.material && met == CELL_FACE_CORNERS;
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
        const(Lens)* lens = &world.graph.loaded.lenses.lenses.ptr[nearest[cell].material.id];
        foreach (band; 0 .. COLOR_CHANNELS) {
            foreach (row; 0 .. COLOR_CHANNELS) {
                uint at = band * COLOR_CHANNELS + row;
                made.maps[cell * MAP_VECTORS + at / VECTOR_FLOATS][at % VECTOR_FLOATS] = lens.map.columns[band][row];
            }
        }
        made.reveals[cell] = lens.reveals;
        revealed = revealed.joined(lens.reveals);
    }
    made.lensOnly = world.graph.materials.hidden.without(world.view.visible).within(revealed);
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
            made.shapes[octave] = view.bend.bands.added[octave];
            made.patches[octave] = view.patches.added[octave];
        }
        made.shapes[SHAPE_OCTAVES] = view.bend.reach;
        made.patches[SHAPE_OCTAVES] = view.patchDistance;
        made.shown = 1;
    }
    return made;
}

struct HighlightTarget {
    Vec4!float[CUBE_CORNERS] corners;
}

CommonUniforms commonUniforms(ref const LocalWorld world, uint pixelsWide, uint pixelsTall, float renderScale, DetailStage stage, ref const ShellColors shellColors, Subpixels subpixels) {
    float widthOverHeight = cast(float) pixelsWide / cast(float) pixelsTall;
    DetailUniforms detail = detailUniforms(world.view, stage);
    Frustum frustum = Frustum.fromVerticalTangent(tanf(HALF_VERTICAL_FOV.value) * world.view.fieldTangentScale.value, widthOverHeight);
    Motion!float camera = world.cameraInNearbyFrame() * Motion!float.shift(CAMERA_FORWARD.scaled(-world.view.eyeBack.value));
    float[MATRIX_FLOATS] cameraInverse = flatten(camera.inverse().m);
    float[MATRIX_FLOATS] projection = frustum.projection(NEAR_PLANE);
    return CommonUniforms(
        columnsOf(ColorMatrix.of(world.view.eye, world.view.spectrum)),
        projection,
        cameraInverse,
        frustum.drawnPlanes(world.view.warp.strength, world.cameraUp, world.view.flatten),
        camera * Point!float.origin(),
        detail.shapes,
        detail.patches,
        weightedGrain(world.view.grain),
        world.view.grain.scales,
        darkLookOf(world.view),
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
        world.view.shapeSight(),
        world.view.sought.rim,
        world.view.darkSight,
        subpixels.perEdge,
        subpixels.fit,
        cubeScale(),
        world.graph.materials.hazy,
        world.graph.materials.clear,
        world.graph.materials.faceted,
        lensUniforms(world, camera * Point!float.origin()),
        farUniforms(world, shellColors, pixelsTall, renderScale),
    );
}

float[VECTOR_FLOATS] darkLookOf(ref const ViewEffects view) {
    Seen weights = darkWeights();
    return [weights[0], weights[1], weights[2], view.darkDrawn];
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
            made[column * VECTOR_FLOATS + row] = seeing.columns[column][row];
        }
    }
    return made;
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
            return Maybe!HighlightTarget.of(outlined(world, hit.value, world.cachedNodes[index.value].transform.m * hit.value.chunk.corner.cubeToNode));
        }
    }
}

HighlightTarget outlined(ref const LocalWorld world, GraphCastHit hit, Mat4!float toWorld) {
    ChunkLayout layout = world.graph.layout;
    DetailSampler shaper;
    if (!world.view.bend.isPlain()) {
        shaper.setupShape();
        shaper.begin(world.graph, ChunkSlot(world.graph.slotOf(hit.chunk.node).value, hit.chunk.corner));
    }
    HighlightTarget made;
    foreach (corner; 0 .. CUBE_CORNERS) {
        Vec3!int vertex = hit.voxelCoords.as!int();
        foreach (axis; 0 .. 3) {
            vertex[axis] += (corner >> axis) & 1;
        }
        if (world.view.bend.isPlain()) {
            made.corners[corner] = toWorld * Vec4!float([layout.gridToCube(vertex.x), layout.gridToCube(vertex.y), layout.gridToCube(vertex.z), 1]);
        } else {
            made.corners[corner] = toWorld * shaper.bentCorner(vertex, world.view.bend);
        }
    }
    shaper.release();
    return made;
}

float parityOf(float value) {
    if (value < 0) {
        return -1.0f;
    } else {
        return 1.0f;
    }
}

MaterialSet unseenMaterials(ref const LocalWorld world, ref const CommonUniforms uniforms) {
    return world.graph.materials.hidden.without(world.view.visible).without(uniforms.lenses.lensOnly);
}
