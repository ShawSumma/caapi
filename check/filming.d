module check.filming;

import core.stdc.math : acosh, coshf, fabs, log, sinhf, sqrt, sqrtf, tan;
import core.stdc.stdio : fflush, printf, snprintf, stdout;
import core.stdc.string : memcpy;
import base.array : Array;
import base.clock : MILLISECONDS_PER_SECOND, nowSeconds;
import base.maybe : Maybe;
import base.names : textFor;
import base.numbers : clamped, higherOf, lowerOf;
import base.units : Time;
import bindings.platform : VkExtent2D;
import caapi.content : Content;
import caapi.files : Path;
import caapi.pictures : Drawn, drawSettled;
import check.aiming : eyeOf, seenFromEye;
import check.films : FILMS, faceWays, onFace;
import check.options : Arguments, isSelected;
import check.pictures : offscreen, playing;
import check.script : NamedScript, Script, StepHook;
import walk = check.walk;
import client.arguments : ExitStatus, exitStatus;
import client.graphics.post : GRADE_CONTRAST, VIGNETTE_FROM, VIGNETTE_STRENGTH, VIGNETTE_TO;
import client.graphics.renderer : Renderer;
import client.graphics.uniforms : HALF_VERTICAL_FOV;
import client.hosting : cellLengthOf;
import client.images : RGBA_BYTES, copyAsRgba;
import client.png : writePng;
import client.system : makeDirectory, makeParentDirectories;
import client.texels : CHANNEL_MOST;
import client.world : LocalWorld;
import common.color : LUMA, srgbToLinear;
import common.graph : Graph;
import common.material : Material, isSeeThrough;
import common.node : ChunkSlot;
import common.position : Position;
import common.worldgen.horospheres : ChunkPoint, chunkPointOf;
import common.worldgen.structure : nodeToNode;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.controls.input : Controls;
import plugins.screens.hud : Hud;
import plugins.screens.markers : buildMarkers;

enum int FACE_WINDOW = 1;
enum double FACE_SHOWN_STEP = 0.01;
enum uint FACE_BORDERS_WRITTEN = 3;
enum double FACE_FRAME_STEP = 0.03;
enum double LIGHT_FRAME_STEP = 0.005;
enum uint LIGHT_STEPS_WRITTEN = 3;
enum double PATCH_CELLS = 1.4;
enum uint UNGRADE_HALVINGS = 32;

struct Frame {
    uint width;
    uint height;
    double halfTall;
    double halfWide;

    static Frame of(ref const LocalWorld world, VkExtent2D extent) {
        double halfTall = tan(HALF_VERTICAL_FOV.value) * world.view.fieldTangentScale.value;
        return Frame(extent.width, extent.height, halfTall, halfTall * extent.width / extent.height);
    }

    PixelSpot spotOf(T)(Vec4!T seen) const {
        return PixelSpot((seen.c[0] / -seen.c[2] / halfWide + 1) / 2 * width, (1 - seen.c[1] / -seen.c[2] / halfTall) / 2 * height);
    }

    bool holds(int x, int y) const {
        return x >= 0 && y >= 0 && x < width && y < height;
    }
}

struct PixelSpot {
    double column;
    double row;
}

struct AimedFace {
    Maybe!ChunkSlot eyeChunk;
    double shown = 0;
    double largestStep = 0;
    uint stage;
    uint written;
}

struct AimedPatch {
    double least = double.infinity;
    double most = 0;
    uint frames;
    uint missed;
}

struct FilmRoll {
    Renderer* renderer;
    const(char)* folder;
    Hud hud;
    Controls controls;
    Array!ubyte previous;
    Array!ubyte current;
    AimedFace face;
    AimedPatch patch;
    double light = 0;
    double largestStep = 0;
    uint taken;
    uint failures;
    uint lightStepsWritten;

    void release() {
        hud.release();
        previous.release();
        current.release();
    }
}

double linearAt(const(ubyte)[] pixels, size_t pixel, uint channel) {
    return srgbToLinear(pixels[pixel * RGBA_BYTES + channel] / CHANNEL_MOST);
}

double meanLuminanceOf(const(ubyte)[] pixels) {
    size_t count = pixels.length / RGBA_BYTES;
    double sum = 0;
    foreach (pixel; 0 .. count) {
        foreach (channel; 0 .. 3) {
            sum += LUMA[channel] * linearAt(pixels, pixel, channel);
        }
    }
    return sum / count;
}

double ungraded(double shown) {
    double low = 0;
    double high = 1;
    foreach (_; 0 .. UNGRADE_HALVINGS) {
        double middle = (low + high) / 2;
        if ((1 - GRADE_CONTRAST) * middle + GRADE_CONTRAST * middle * middle * (3 - 2 * middle) < shown) {
            low = middle;
        } else {
            high = middle;
        }
    }
    return (low + high) / 2;
}

double vignetteAt(ref const Frame frame, int x, int y) {
    double across = (x + 0.5 - 0.5 * frame.width) / frame.height;
    double down = (y + 0.5 - 0.5 * frame.height) / frame.height;
    double share = clamped((sqrt(across * across + down * down) - VIGNETTE_FROM) / (VIGNETTE_TO - VIGNETTE_FROM), 0.0, 1.0);
    return 1 - VIGNETTE_STRENGTH * share * share * (3 - 2 * share);
}

double sceneLightAt(ref const Frame frame, const(ubyte)[] pixels, int x, int y, double vignette) {
    double light = 0;
    foreach (channel; 0 .. 3) {
        light += LUMA[channel] * ungraded(linearAt(pixels, cast(size_t) y * frame.width + x, channel) / vignette);
    }
    return light;
}

struct Blocker {
    double at = 0;
    Maybe!Material material;
}

Blocker blockerBefore(ref Script script, Position aimed) {
    Graph* graph = &script.game.world.graph;
    LocalWorld* world = &script.game.world;
    Point!float target = aimed.local * Point!float.origin();
    Point!float eye = graph.ownView.nodeToNode(graph.slotOf(world.cameraPosition.node).value, graph.slotOf(aimed.node).value) * eyeOf(*world) * Point!float.origin();
    float coshApart = eye.coshDistance(target);
    double apart = acosh(coshApart);
    Vec4!float tangent = (target.v - eye.v * coshApart) * (1 / sqrtf(coshApart * coshApart - 1));
    double step = cellLengthOf(graph.layout) / 4;
    Blocker made;
    double traveled = step;
    while (!made.material.exists && traveled < apart) {
        Point!float at = (eye.v * coshf(cast(float) traveled) + tangent * sinhf(cast(float) traveled)).toPoint();
        Maybe!Material held = walk.generatedAt(script, graph.ensureNormalized(Position(aimed.node, Motion!float.shiftTo(at))));
        if (held.exists && !graph.materials.isSeeThrough(held.value)) {
            made = Blocker(traveled, held);
        }
        traveled += step;
    }
    return made;
}

double shownAt(ref const Frame frame, const(ubyte)[] pixels, PixelSpot spot) {
    double shown = 0;
    uint count = 0;
    foreach (down; -FACE_WINDOW .. FACE_WINDOW + 1) {
        foreach (across; -FACE_WINDOW .. FACE_WINDOW + 1) {
            int x = cast(int) spot.column + across;
            int y = cast(int) spot.row + down;
            if (frame.holds(x, y)) {
                shown += sceneLightAt(frame, pixels, x, y, 1);
                count += 1;
            }
        }
    }
    return shown / higherOf(count, 1u);
}

bool isFaceChanged(ref FilmRoll roll, ref Script script, ref const Frame frame) {
    LocalWorld* world = &script.game.world;
    AimedFace* face = &roll.face;
    PixelSpot spot = frame.spotOf(seenFromEye(*world, script.aimed.value));
    double shown = shownAt(frame, roll.current.slice(), spot);
    ChunkPoint inChunk = chunkPointOf(world.cameraPosition.local * Point!float.origin());
    ChunkSlot chunk = ChunkSlot(world.graph.slotOf(world.cameraPosition.node).value, inChunk.corner);
    double step = 0;
    if (face.shown > 0 && shown > 0) {
        step = fabs(log(shown / face.shown));
    }
    bool isCrossing = face.eyeChunk.exists && face.eyeChunk.value != chunk;
    uint stage = roll.renderer.meshes.detailFill.stage;
    if (!face.eyeChunk.exists || isCrossing || step > FACE_SHOWN_STEP || stage != face.stage) {
        Blocker blocker = blockerBefore(script, script.aimed.value);
        const(char)[] hidden = walk.nameOf(script, blocker.material);
        printf("face: frame %u eye node %u chunk %u%s, detail stage %u, pixel %.0f %.0f, shown %.5f (log step %.4f), first opaque cell before the face %.*s at %.3f\n", roll.taken, chunk.slot, cast(uint) chunk.corner, textFor(isCrossing, " (crossed)", ""), stage, spot.column, spot.row, shown, step, cast(int) hidden.length, hidden.ptr, blocker.at);
    }
    face.largestStep = higherOf(face.largestStep, step);
    face.eyeChunk = Maybe!ChunkSlot.of(chunk);
    face.shown = shown;
    face.stage = stage;
    return isCrossing || step > FACE_FRAME_STEP;
}

struct Quad {
    PixelSpot[4] corners;
    uint ahead;

    static Quad around(ref const LocalWorld world, ref const Frame frame, Position face) {
        static immutable double[2][4] SIGNS = [[1, 1], [-1, 1], [-1, -1], [1, -1]];
        Vec4!double[2] ways = faceWays(world.graph, face);
        double reach = PATCH_CELLS * cellLengthOf(world.graph.layout);
        Quad made;
        foreach (corner, signs; SIGNS) {
            Vec4!float seen = seenFromEye(world, onFace(face, ways, signs[0] * reach, signs[1] * reach));
            if (seen.c[2] < 0) {
                made.ahead += 1;
            }
            made.corners[corner] = frame.spotOf(seen);
        }
        return made;
    }

    bool holds(double x, double y) const {
        uint positive = 0;
        uint negative = 0;
        foreach (index, from; corners) {
            PixelSpot to = corners[(index + 1) % corners.length];
            double side = (to.column - from.column) * (y - from.row) - (to.row - from.row) * (x - from.column);
            if (side > 0) {
                positive += 1;
            } else if (side < 0) {
                negative += 1;
            }
        }
        return positive == 0 || negative == 0;
    }
}

Maybe!double patchOf(ref const LocalWorld world, ref const Frame frame, Position face, const(ubyte)[] pixels) {
    Quad quad = Quad.around(world, frame, face);
    PixelSpot low = quad.corners[0];
    PixelSpot high = quad.corners[0];
    foreach (corner; quad.corners) {
        low = PixelSpot(lowerOf(low.column, corner.column), lowerOf(low.row, corner.row));
        high = PixelSpot(higherOf(high.column, corner.column), higherOf(high.row, corner.row));
    }
    double sum = 0;
    uint count = 0;
    if (quad.ahead == quad.corners.length && low.column >= 0 && low.row >= 0 && high.column < frame.width && high.row < frame.height) {
        foreach (y; cast(int) low.row .. cast(int) high.row + 1) {
            foreach (x; cast(int) low.column .. cast(int) high.column + 1) {
                if (quad.holds(x + 0.5, y + 0.5)) {
                    sum += sceneLightAt(frame, pixels, x, y, vignetteAt(frame, x, y));
                    count += 1;
                }
            }
        }
    }
    if (count > 0) {
        return Maybe!double.of(sum / count);
    } else {
        return Maybe!double.init;
    }
}

void measureAimed(ref FilmRoll roll, ref Script script, double lightStep) {
    Frame frame = Frame.of(script.game.world, roll.renderer.swapchain.extent);
    Maybe!double patch = patchOf(script.game.world, frame, script.aimed.value, roll.current.slice());
    if (patch.exists) {
        roll.patch.least = lowerOf(roll.patch.least, patch.value);
        roll.patch.most = higherOf(roll.patch.most, patch.value);
        roll.patch.frames += 1;
    } else {
        roll.patch.missed += 1;
    }
    bool faceKept = isFaceChanged(roll, script, frame) && roll.face.written < FACE_BORDERS_WRITTEN;
    bool lightKept = lightStep > LIGHT_FRAME_STEP && roll.lightStepsWritten < LIGHT_STEPS_WRITTEN;
    if (faceKept) {
        roll.face.written += 1;
    }
    if (lightKept) {
        roll.lightStepsWritten += 1;
    }
    if (faceKept || lightKept) {
        if (roll.previous.length > 0) {
            writeFrame(roll, roll.previous.slice(), roll.taken - 1);
        }
        writeFrame(roll, roll.current.slice(), roll.taken);
    }
}

void takeFrame(ref Script script, void* context) {
    FilmRoll* roll = cast(FilmRoll*) context;
    VkExtent2D extent = roll.renderer.swapchain.extent;
    double start = nowSeconds();
    roll.hud.buildMarkers(script.game);
    roll.hud.build(script.game, roll.controls, extent.width, extent.height);
    if (drawSettled(*roll.renderer, script.game, roll.hud, script.timestep) != Drawn.whole) {
        roll.failures += 1;
        printf("film: frame %u is not whole\n", roll.taken);
    }
    const(ubyte)[] image = roll.renderer.capture();
    roll.current.resize(image.length);
    copyAsRgba(roll.current.slice(), image, roll.renderer.capturedOrder());
    double light = meanLuminanceOf(roll.current.slice());
    double step = 0;
    if (roll.previous.length > 0) {
        step = fabs(light - roll.light);
    }
    roll.largestStep = higherOf(roll.largestStep, step);
    roll.light = light;
    printf("film: frame %u mean luminance %.4f (change %.4f), drawn in %.1fms, gpu %.2fms\n", roll.taken, light, step, (nowSeconds() - start) * MILLISECONDS_PER_SECOND, roll.renderer.frameTimes.gpu.frameMs);
    if (script.aimed.exists) {
        measureAimed(*roll, script, step);
    } else {
        writeFrame(*roll, roll.current.slice(), roll.taken);
    }
    roll.previous.resize(roll.current.length);
    memcpy(roll.previous.ptr, roll.current.ptr, roll.current.length);
    roll.taken += 1;
}

void writeFrame(ref FilmRoll roll, const(ubyte)[] pixels, uint number) {
    Path path = 0;
    snprintf(path.ptr, path.length, "%s/frame%05u.png", roll.folder, number);
    if (!writePng(path.ptr, roll.renderer.swapchain.extent.width, roll.renderer.swapchain.extent.height, pixels)) {
        printf("Could not write %s\n", path.ptr);
        roll.failures += 1;
    }
}

void printAimed(ref const FilmRoll roll) {
    if (roll.patch.frames > 0) {
        printf("film: the aimed patch ranged %.4f to %.4f over the %u frames it was in the picture (most over least less one %.4f), out of the picture in %u\n", roll.patch.least, roll.patch.most, roll.patch.frames, roll.patch.most / roll.patch.least - 1, roll.patch.missed);
    }
    if (roll.face.eyeChunk.exists) {
        printf("film: largest log step between frames of the aimed face %.4f\n", roll.face.largestStep);
    }
}

ExitStatus takeShot(Content* content, ref FilmRoll roll, ref const NamedScript shot) {
    uint before = roll.taken;
    roll.face = AimedFace.init;
    roll.patch = AimedPatch.init;
    roll.previous.clear();
    ExitStatus rolling(ref Script script) {
        script.camera = StepHook(&takeFrame, &roll);
        return script.run(shot.run);
    }
    ExitStatus status = playing!rolling(content);
    printAimed(roll);
    printf("%.*s: %u frames\n", cast(int) shot.name.length, shot.name.ptr, roll.taken - before);
    fflush(stdout);
    return status;
}

ExitStatus takeFilm(Content* content, ref const Arguments arguments) {
    makeParentDirectories(arguments.filmFolder);
    makeDirectory(arguments.filmFolder);
    ExitStatus shoot(ref Renderer renderer) {
        FilmRoll roll;
        roll.renderer = &renderer;
        roll.folder = arguments.filmFolder;
        roll.controls = Controls.make(content.linkage.extras);
        foreach (ref shot; FILMS) {
            if (isSelected(shot.name, arguments.prefixes.slice()) && takeShot(content, roll, shot) != ExitStatus.ok) {
                roll.failures += 1;
            }
        }
        printf("film: %u frames in %s, %u failures, largest change of mean luminance between frames %.4f\n", roll.taken, arguments.filmFolder, roll.failures, roll.largestStep);
        ExitStatus status = exitStatus(roll.failures == 0 && roll.taken > 0);
        roll.release();
        return status;
    }
    return offscreen!shoot(content, VkExtent2D(arguments.width, arguments.height));
}
