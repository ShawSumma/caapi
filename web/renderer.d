module web.renderer;

import core.stdc.math : lround;
import core.stdc.stdlib : free, malloc;
import base.array : Array, grownCapacity;
import base.clock : Deadline, MILLISECONDS_PER_SECOND, nowMilliseconds;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf;
import base.parallel : Help;
import base.units : Speed, Time;
import client.drawing : CUBE_VERTICES, Crosshair, HudVertex, Marker, sceneScaleFor;
import client.farlamps : FarLamp, FarLampPush;
import client.frustum : FRUSTUM_PLANE_COUNT;
import client.graphics.farscene : FarScene, LandMap, RenderPace, halfTangentOf;
import client.graphics.matrices : determinant, matrixMultiply, transformed;
import client.graphics.materialtable : TableState, Texel;
import client.graphics.scenetable : LitRun, SceneTable;
import client.graphics.uniforms : CommonUniforms, HighlightTarget, PostSettings, findHighlightTarget, postSettings;
import client.graphics.voxels.drawlist : ClearPass, CubeFrame, DrawList, DrawableRecord, INITIAL_DETAIL_CAPACITY, INITIAL_FACE_CAPACITY, ListedNode, cubeFrameTable;
import client.graphics.voxels.textures : SIGN_BYTES, SignPainter, TEXTURE_MIPS, makeGrainPixels, makeTexturePixels, materialLayers;
import client.meshing : Quad;
import client.texels : GRAIN_MIPS, GRAIN_SIDE, GRAIN_TILES, TEXTURE_SIZE;
import client.text : ATLAS_HEIGHT, ATLAS_WIDTH, GlyphAtlas;
import client.world : LocalWorld;
import common.detail : FaceDetail;
import common.graph : NodeId;
import common.material : Materials;
import common.node : ChunkLayout;
import common.signs : SignSlot, SignStore;
import common.traversal : NearbyScratch;
import common.worldgen.farmap : LAND_AZIMUTHS;
import geometry.honeycomb : CORNER_COUNT, Corner;
import geometry.lorentz : MATRIX_FLOATS, Vec4;

enum double WEB_MESH_BUDGET_MILLISECONDS = 3.0;
enum uint VERTICES_PER_FACE = 6;
enum uint WEB_INITIAL_NODE_CAPACITY = 2 ^^ 12;
enum uint UNIFORM_BLOCK_BYTES = 16384;

enum string NATIVE_VERSION_LINE = "#version 450";
enum string WEB_VERSION_LINE = "#version 300 es";
enum string SHEEN_LINE = "\n#define SHEEN";
enum string INCLUDE_START = "#include \"";

struct ShaderHeader {
    string name;
    string text;
}

immutable ShaderHeader[21] SHADER_HEADERS = [
    ShaderHeader("table.h", import("table.h")),
    ShaderHeader("daylight.h", import("daylight.h")),
    ShaderHeader("hash.h", import("hash.h")),
    ShaderHeader("materials.h", import("materials.h")),
    ShaderHeader("air.h", import("air.h")),
    ShaderHeader("water.h", import("water.h")),
    ShaderHeader("land.h", import("land.h")),
    ShaderHeader("far.h", import("far.h")),
    ShaderHeader("dither.h", import("dither.h")),
    ShaderHeader("pick.h", import("pick.h")),
    ShaderHeader("lens.h", import("lens.h")),
    ShaderHeader("scene.h", import("scene.h")),
    ShaderHeader("srgb.h", import("srgb.h")),
    ShaderHeader("detail.h", import("detail.h")),
    ShaderHeader("warp.h", import("warp.h")),
    ShaderHeader("target.h", import("target.h")),
    ShaderHeader("common.h", import("common.h")),
    ShaderHeader("draw.h", import("draw.h")),
    ShaderHeader("face.h", import("face.h")),
    ShaderHeader("clip.h", import("clip.h")),
    ShaderHeader("depth.h", import("depth.h")),
];

string headerNamed()(string name) {
    size_t index = 0;
    while (index < SHADER_HEADERS.length && SHADER_HEADERS[index].name != name) {
        index += 1;
    }
    assert(index < SHADER_HEADERS.length);
    return SHADER_HEADERS[index].text;
}

string expanded()(string source) {
    string result;
    size_t start = 0;
    while (start < source.length) {
        size_t end = start;
        while (end < source.length && source[end] != '\n') {
            end += 1;
        }
        string line = source[start .. end];
        if (line.length > INCLUDE_START.length && line[0 .. INCLUDE_START.length] == INCLUDE_START) {
            result ~= expanded(headerNamed(line[INCLUDE_START.length .. $ - 1]));
        } else {
            result ~= line;
            result ~= "\n";
        }
        start = end + 1;
    }
    return result;
}

string webShader()(string source) {
    return WEB_VERSION_LINE ~ expanded(source[NATIVE_VERSION_LINE.length .. $]);
}

string sheenShader()(string source) {
    return WEB_VERSION_LINE ~ SHEEN_LINE ~ expanded(source[NATIVE_VERSION_LINE.length .. $]);
}

enum Program : uint {
    voxels,
    highlight,
    marker,
    compose,
    crosshair,
    hud,
    present,
    post,
    farLamp,
    glare,
    veil,
    sheen,
}

struct ProgramSource {
    string vertex;
    string fragment;
}

immutable ProgramSource[Program.max + 1] PROGRAM_SOURCES = [
    Program.voxels: ProgramSource(webShader(import("voxels.vert")), webShader(import("voxels.frag"))),
    Program.highlight: ProgramSource(webShader(import("highlight.vert")), webShader(import("highlight.frag"))),
    Program.marker: ProgramSource(webShader(import("marker.vert")), webShader(import("marker.frag"))),
    Program.compose: ProgramSource(webShader(import("fullscreen.vert")), webShader(import("compose.frag"))),
    Program.crosshair: ProgramSource(webShader(import("crosshair.vert")), webShader(import("crosshair.frag"))),
    Program.hud: ProgramSource(webShader(import("hud.vert")), webShader(import("hud.frag"))),
    Program.present: ProgramSource(webShader(import("fullscreen.vert")), webShader(import("present.frag"))),
    Program.post: ProgramSource(webShader(import("fullscreen.vert")), webShader(import("post.frag"))),
    Program.farLamp: ProgramSource(webShader(import("farlamp.vert")), webShader(import("farlamp.frag"))),
    Program.glare: ProgramSource(webShader(import("fullscreen.vert")), webShader(import("glare.frag"))),
    Program.veil: ProgramSource(webShader(import("fullscreen.vert")), webShader(import("veil.frag"))),
    Program.sheen: ProgramSource(webShader(import("voxels.vert")), sheenShader(import("voxels.frag"))),
];

static assert(CommonUniforms.sizeof <= UNIFORM_BLOCK_BYTES);

struct VisibleChunk {
    float[MATRIX_FLOATS] transform;
    uint firstVertex;
    uint vertexCount;
    float reversed;
    uint detailStart;
    LitRun lit;
}

static assert(VisibleChunk.sizeof == 22 * float.sizeof);

extern (C) nothrow @nogc {
    void web_gl_program(uint program, const(char)* vertex, uint vertexLength, const(char)* fragment, uint fragmentLength);
    void web_gl_setup(const(ubyte)* pixels, uint size, uint mips, uint layers, const(ubyte)* grain, uint grainSize, uint grainMips, uint grainLayers, uint faceCapacity);
    void web_gl_sign(const(ubyte)* pixels, uint size, uint mips, uint layer);
    void web_gl_sign_layers(const(ubyte)* pixels, uint size, uint mips, uint layers);
    void web_gl_grow_faces(uint capacity);
    void web_gl_upload_faces(uint offset, uint count, const(Quad)* faces);
    void web_gl_resize_details(uint capacity);
    void web_gl_upload_details(uint offset, uint count, const(FaceDetail)* details);
    void web_gl_begin(const(CommonUniforms)* uniforms, uint bytes);
    void web_gl_voxels(const(VisibleChunk)* chunks, uint count, uint dimension, float cellRatio, uint clearPass);
    void web_gl_materials(const(Texel)* texels, uint count);
    void web_gl_scene(const(Texel)* texels, uint count);
    void web_gl_compose();
    void web_gl_highlight(const(HighlightTarget)* target);
    void web_gl_marker(const(Marker)* marker, uint count);
    void web_gl_finish(float widthOverHeight, Crosshair aimed, const(HudVertex)* hud, uint hudVertices, const(PostSettings)* settings);
    void web_gl_hud_only(const(HudVertex)* hud, uint hudVertices);
    void web_gl_atlas(const(ubyte)* pixels, uint width, uint height);
    void web_gl_scale(float scale);
    void web_gl_far_lamps(const(FarLamp)* lamps, uint from, uint count);
    void web_gl_far_lamp_draw(uint count, const(FarLampPush)* push);
    void web_gl_land_map(const(float[4])* texels, uint width, uint height);
}

bool isInFrustum(ref const CommonUniforms uniforms, Vec4!float center) {
    uint plane = 0;
    while (plane < FRUSTUM_PLANE_COUNT && !(uniforms.frustumPlanes[plane].minkowski(center) < -uniforms.cullSinhRadius)) {
        plane += 1;
    }
    return plane == FRUSTUM_PLANE_COUNT;
}

struct WebMeshes {
    mixin DrawList;

    CubeFrame[CORNER_COUNT] cubeFrames;
    Array!(float[MATRIX_FLOATS]) nodes;
    ubyte dimension;

    void setup(ubyte chunkDimension) {
        dimension = chunkDimension;
        cubeFrames = cubeFrameTable();
        allocator.grow(INITIAL_FACE_CAPACITY);
        replaceNodes(WEB_INITIAL_NODE_CAPACITY);
    }

    void growNodes(uint capacity) {
        nodes.resize(capacity);
    }

    uint nodeCapacity() const {
        return cast(uint) nodes.length;
    }

    void storeNode(uint render, float[MATRIX_FLOATS] matrix) {
        nodes.ptr[render] = matrix;
    }

    void storeDrawableNode(uint drawable, ListedNode node) {
    }

    void storeDrawable(uint drawable, DrawableRecord record) {
    }

    void makeDrawableRoom() {
    }

    void applyBatch(ref const NearbyScratch nearby) {
        applyRecords(nearby);
    }

    void uploadFaces(const(Quad)[] meshed, uint offset) {
        web_gl_upload_faces(offset, cast(uint) meshed.length, meshed.ptr);
    }

    void uploadDetails(const(FaceDetail)[] details, uint offset) {
        web_gl_upload_details(offset, cast(uint) details.length, details.ptr);
    }

    void prepareDetails() {
        if (detailAllocator.capacity == 0) {
            web_gl_resize_details(INITIAL_DETAIL_CAPACITY);
            detailAllocator.grow(INITIAL_DETAIL_CAPACITY);
        }
    }

    void growDetails(uint needed) {
        uint capacity = cast(uint) grownCapacity(detailAllocator.capacity, detailAllocator.capacity + needed);
        web_gl_resize_details(capacity);
        detailAllocator.grow(capacity);
    }

    void growFaces(uint needed) {
        uint capacity = cast(uint) grownCapacity(allocator.capacity, allocator.capacity + needed);
        web_gl_grow_faces(capacity);
        allocator.grow(capacity);
    }

    void collectVisible(ref const CommonUniforms uniforms, ref SceneTable scene, ref Array!VisibleChunk visible, ref Array!uint blendedAt) const {
        visible.clear();
        blendedAt.clear();
        foreach (drawable, record; drawableRecords.slice()) {
            if (record.node.isListed && record.faceCount > 0) {
                const(float[MATRIX_FLOATS])* node = &nodes.ptr[record.node.index];
                const(CubeFrame)* frame = &cubeFrames[record.corner];
                Vec4!float center = transformed(*node, frame.center.v);
                if (isInFrustum(uniforms, transformed(uniforms.cameraInverse, center))) {
                    float[MATRIX_FLOATS] transform = matrixMultiply(*node, frame.cubeToNode);
                    float reversed = 0;
                    if (uniforms.viewParity * determinant(transform) < 0) {
                        reversed = 1;
                    }
                    if (chunks.at(drawableChunks.ptr[drawable]).marks.has(ChunkMark.blended)) {
                        blendedAt.append(cast(uint) visible.length);
                    }
                    visible.append(VisibleChunk(transform, record.faceOffset * VERTICES_PER_FACE, record.faceCount * VERTICES_PER_FACE, reversed, record.detailStart, scene.litRunAt(center)));
                }
            }
        }
    }
}

struct WebRenderer {
    WebMeshes meshes;
    Array!VisibleChunk visible;
    Array!VisibleChunk blended;
    Array!uint blendedAt;
    uint width;
    uint height;
    Maybe!uint worldEpoch;
    Maybe!uint uploadedAtlas;
    uint backlog;
    Maybe!double previousFrame;
    FarScene far;
    double updateMilliseconds = 0;
    SignPainter signPainter;
    ubyte* signPixels;

    void growSigns(ref const Materials materials, const(SignSlot)[] slots) {
        ubyte[] pixels = signPainter.makeLayers(materials, slots);
        web_gl_sign_layers(pixels.ptr, TEXTURE_SIZE, TEXTURE_MIPS, signPainter.layers());
        free(pixels.ptr);
    }

    void uploadSign(ref const Materials materials, ref const SignStore signs) {
        if (signPainter.isOutgrown(signs)) {
            growSigns(materials, signs.slots.slice());
        }
        MaybeIndex!uint slot = signPainter.next(signs);
        if (slot.exists) {
            signPainter.paint(materials, signs, slot.value, signPixels[0 .. SIGN_BYTES]);
            web_gl_sign(signPixels, TEXTURE_SIZE, TEXTURE_MIPS, slot.value);
        }
    }

    void setup(ubyte chunkDimension, uint pixelsWide, uint pixelsHigh, ref const Materials materials) {
        width = pixelsWide;
        height = pixelsHigh;
        meshes.setup(chunkDimension);
        far.setup(materials);
        foreach (index, source; PROGRAM_SOURCES) {
            web_gl_program(cast(uint) index, source.vertex.ptr, cast(uint) source.vertex.length, source.fragment.ptr, cast(uint) source.fragment.length);
        }
        ubyte[] pixels = materials.makeTexturePixels();
        ubyte[] grain = makeGrainPixels();
        web_gl_setup(pixels.ptr, TEXTURE_SIZE, TEXTURE_MIPS, materials.materialLayers(), grain.ptr, GRAIN_SIDE, GRAIN_MIPS, GRAIN_TILES, meshes.allocator.capacity);
        free(pixels.ptr);
        free(grain.ptr);
        growSigns(materials, null);
        signPixels = cast(ubyte*) malloc(SIGN_BYTES);
    }

    void resize(uint pixelsWide, uint pixelsHigh) {
        width = pixelsWide;
        height = pixelsHigh;
    }

    float aspect() const {
        return cast(float) width / cast(float) height;
    }

    void updateChunks(ref LocalWorld world) {
        Maybe!uint epoch = Maybe!uint.of(world.epoch);
        if (epoch != worldEpoch) {
            meshes.forgetWorld();
            signPainter.forget();
            worldEpoch = epoch;
        }
        meshes.forget(world.unloaded.slice());
        world.unloaded.clear();
        meshes.list(world.nearby[world.published], world.listVersion);
        meshes.settleDetail(world);
        meshes.settleFine(world, height);
        meshChanged(world);
    }

    void meshChanged(ref LocalWorld world) {
        if (world.graph.chunks.hasChanges()) {
            meshes.batch.sort(world);
            meshes.batch.begin(world, world.streamer.pool.participants(), meshes.dimension, Deadline.at(nowMilliseconds() + world.meshMilliseconds(WEB_MESH_BUDGET_MILLISECONDS)), Help.given);
            world.streamer.runParallel(&meshes.batch.job);
            meshes.batch.settle(world.graph, world.streamer, world.listVersion);
            meshes.applyJoined(world.nearby[world.published]);
            far.hideDrawn(world, meshes);
        }
        backlog = cast(uint) world.graph.chunks.pending().length;
        world.settleMeshing(backlog);
    }

    void uploadAtlas(ref const GlyphAtlas atlas) {
        if (uploadedAtlas != Maybe!uint.of(atlas.revision)) {
            web_gl_atlas(atlas.pixels.ptr, ATLAS_WIDTH, ATLAS_HEIGHT);
            uploadedAtlas = Maybe!uint.of(atlas.revision);
        }
    }

    void renderHudOnly(const(HudVertex)[] hudVertices, ref const GlyphAtlas atlas) {
        uploadAtlas(atlas);
        web_gl_hud_only(hudVertices.ptr, cast(uint) hudVertices.length);
    }

    void render(ref LocalWorld world, const(HudVertex)[] hudVertices, const(Marker)[] markers, Crosshair crosshair, ref const GlyphAtlas atlas, float renderScale, Speed walkSpeed) {
        uploadAtlas(atlas);
        float scale = sceneScaleFor(renderScale, width, height);
        web_gl_scale(scale);
        world.lenses.refresh(world.graph.loaded.lenses, world.graph.edits);
        size_t unloadedCount = world.unloaded.length;
        double updateStart = nowMilliseconds();
        updateChunks(world);
        uploadSign(world.graph.materials(), world.graph.signs);
        updateMilliseconds = nowMilliseconds() - updateStart;
        CommonUniforms uniforms;
        LandMap lands = far.prepare(world, meshes, width, height, scale, walkSpeed, RenderPace.paced, uniforms);
        if (lands == LandMap.changed) {
            web_gl_land_map(far.placed.texels.ptr, LAND_AZIMUTHS, cast(uint)(far.placed.texels.length / LAND_AZIMUTHS));
        }
        far.settleLamps(world, meshes, unloadedCount);
        if (far.lamps.changedFrom < far.lamps.lamps.length) {
            web_gl_far_lamps(far.lamps.lamps.ptr, cast(uint) far.lamps.changedFrom, cast(uint) far.lamps.lamps.length);
        }
        far.lamps.changedFrom = far.lamps.lamps.length;
        uint sceneTall = higherOf(cast(uint) lround(height * scale), 1u);
        FarLampPush lampPush = far.lamps.pushFor(halfTangentOf(world), sceneTall);
        meshes.collectVisible(uniforms, far.scene, visible, blendedAt);
        uniforms.litRowsFrom = far.scene.layRows();
        web_gl_scene(far.scene.texels.ptr, cast(uint) far.scene.texels.length);
        blended.clear();
        foreach (at; blendedAt.slice()) {
            blended.append(visible.ptr[at]);
        }
        web_gl_begin(&uniforms, CommonUniforms.sizeof);
        if (far.tableState == TableState.changed) {
            web_gl_materials(far.table.texels.ptr, cast(uint) far.table.texels.length);
        }
        ChunkLayout layout = world.graph.layout;
        web_gl_voxels(visible.ptr, cast(uint) visible.length, layout.dimension, layout.cellRatio, ClearPass.solid);
        if (far.lamps.lamps.length > 0) {
            web_gl_far_lamp_draw(cast(uint) far.lamps.lamps.length, &lampPush);
        }
        web_gl_voxels(blended.ptr, cast(uint) blended.length, layout.dimension, layout.cellRatio, ClearPass.absorbing);
        web_gl_compose();
        web_gl_voxels(blended.ptr, cast(uint) blended.length, layout.dimension, layout.cellRatio, ClearPass.reflecting);
        Maybe!HighlightTarget target = world.findHighlightTarget();
        if (target.exists) {
            HighlightTarget aimed = target.value;
            web_gl_highlight(&aimed);
        }
        foreach (ref marker; markers) {
            web_gl_marker(&marker, CUBE_VERTICES);
        }
        double now = nowMilliseconds();
        Time frame = Time(0);
        if (previousFrame.exists) {
            frame = Time(cast(float)((now - previousFrame.value) / MILLISECONDS_PER_SECOND));
        }
        previousFrame = Maybe!double.of(now);
        PostSettings settings = postSettings(world, frame);
        web_gl_finish(aspect(), crosshair, hudVertices.ptr, cast(uint) hudVertices.length, &settings);
        far.lamps.rideAhead(world);
    }
}
