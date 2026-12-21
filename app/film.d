module app.film;

import core.stdc.math : fabs, log, sqrt;
import core.stdc.stdio : FILE, fflush, fprintf, snprintf;
import core.stdc.string : memcpy;
import app.farcheck : Frame, frameOf;
import app.main : Arguments;
import app.script : Script, StepHook;
import app.scripts.films : faceWays, onFace;
import app.scripts.views : seenFromEye;
import app.session : PATH_CAPACITY;
import app.shots : Blocker, SettledFrame, blockerBefore, makeParentDirectories, meanLuminanceOf, withOnDemandGame;
import base.array : Array;
import base.clock : MILLISECONDS_PER_SECOND, nowSeconds;
import base.maybe : Maybe;
import base.names : textFor;
import base.numbers : clamped, higherOf, lowerOf;
import base.units : Time;
import client.arguments : ExitStatus, exitStatus;
import client.graphics.renderer : Renderer;
import client.graphics.uniforms : PostSettings, postSettings;
import client.hosting : cellLengthOf;
import client.png : writePng;
import client.system : makeDirectory;
import client.world : LocalWorld, contractionOf;
import common.color : LUMA, srgbToLinear;
import app.scripts.claims : Ledger;
import common.node : ChunkSlot;
import common.position : Position;
import common.worldgen.horospheres : ChunkPoint, chunkPointOf;
import geometry.lorentz : Point, Vec4;
import plugins.game.game : Game;

enum uint FILM_WIDTH = 1280;
enum uint FILM_HEIGHT = 720;

struct FilmRoll {
    SettledFrame frame;
    const(char)* directory;
    uint written;
    uint failures;
    double light = 0;
    float gain = 0;
    double largestStep = 0;
    double largestGainStep = 0;
    Maybe!ChunkSlot eyeChunk;
    double faceBefore = 0;
    double faceAfter = 0;
    uint faceStage;
    double largestBeforeStep = 0;
    double largestAfterStep = 0;
    uint bordersWritten;
    Array!ubyte previous;
    float leastGain = float.infinity;
    float mostGain = 0;
    double patchLeast = double.infinity;
    double patchMost = 0;
    uint patchFrames;
    uint patchMissed;
    double lastEnd = 0;
    uint unsettled;
}

enum int FACE_WINDOW = 1;
enum double FACE_SHOWN_STEP = 0.01;
enum uint FACE_BORDERS_WRITTEN = 3;
enum double FACE_FRAME_STEP = 0.03;
enum double GRADE_CONTRAST = 0.15;
enum double VIGNETTE_STRENGTH = 0.22;
enum double VIGNETTE_FROM = 0.4;
enum double VIGNETTE_TO = 0.85;
enum double PATCH_CELLS = 1.4;
enum uint UNGRADE_HALVINGS = 32;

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

bool printFace(ref FilmRoll roll, Position face, const(ubyte)[] pixels, float gain) {
    LocalWorld* world = &roll.frame.game.world;
    Vec4!float seen = seenFromEye(*world, face);
    Frame shape = frameOf(*world, FILM_WIDTH, FILM_HEIGHT);
    int column = cast(int)((seen.c[0] / -seen.c[2] / shape.halfWide + 1) / 2 * FILM_WIDTH);
    int row = cast(int)((1 - seen.c[1] / -seen.c[2] / shape.halfTall) / 2 * FILM_HEIGHT);
    double shown = 0;
    uint count = 0;
    foreach (down; -FACE_WINDOW .. FACE_WINDOW + 1) {
        foreach (across; -FACE_WINDOW .. FACE_WINDOW + 1) {
            int x = column + across;
            int y = row + down;
            if (x >= 0 && y >= 0 && x < FILM_WIDTH && y < FILM_HEIGHT) {
                foreach (channel; 0 .. 3) {
                    shown += LUMA[channel] * ungraded(srgbToLinear(pixels[(cast(size_t) y * FILM_WIDTH + x) * 4 + channel] / 255.0));
                }
                count += 1;
            }
        }
    }
    shown /= higherOf(count, 1u);
    Position eye = world.cameraPosition;
    ChunkPoint inChunk = chunkPointOf(eye.local * Point!float.origin());
    ChunkSlot chunk = ChunkSlot(world.graph.slotOf(eye.node).value, inChunk.corner);
    double before = shown / gain;
    double beforeStep = 0;
    double afterStep = 0;
    bool isCrossing = roll.eyeChunk.exists && roll.eyeChunk.value != chunk;
    if (roll.eyeChunk.exists && shown > 0 && roll.faceAfter > 0) {
        beforeStep = fabs(log(before / roll.faceBefore));
        afterStep = fabs(log(shown / roll.faceAfter));
    }
    roll.largestBeforeStep = higherOf(roll.largestBeforeStep, beforeStep);
    roll.largestAfterStep = higherOf(roll.largestAfterStep, afterStep);
    uint stage = roll.frame.renderer.meshes.detailFill.stage;
    if (!roll.eyeChunk.exists || isCrossing || beforeStep > FACE_SHOWN_STEP || stage != roll.faceStage) {
        Blocker blocker = blockerBefore(*world, face);
        const(char)[] hidden = "nothing";
        if (blocker.material.exists) {
            hidden = world.graph.materials().names.ptr[blocker.material.value.id];
        }
        fprintf(roll.frame.report, "face: frame %u eye node %u chunk %u cell %.2f %.2f %.2f%s, detail stage %u, pixel %d %d, after gain %.5f (log step %.4f), before gain %.5f (log step %.4f), gain %.4f, first opaque cell before the face %.*s at %.3f\n", roll.written, chunk.slot, cast(uint) chunk.corner, world.graph.layout.cubeToGrid(inChunk.coords[0]), world.graph.layout.cubeToGrid(inChunk.coords[1]), world.graph.layout.cubeToGrid(inChunk.coords[2]), textFor(isCrossing, " (crossed)", ""), stage, column, row, shown, afterStep, before, beforeStep, cast(double) gain, cast(int) hidden.length, hidden.ptr, blocker.at);
    }
    roll.eyeChunk = Maybe!ChunkSlot.of(chunk);
    roll.faceBefore = before;
    roll.faceAfter = shown;
    roll.faceStage = stage;
    return isCrossing || beforeStep > FACE_FRAME_STEP;
}

double vignetteAt(int x, int y) {
    double across = (x + 0.5 - 0.5 * FILM_WIDTH) / FILM_HEIGHT;
    double down = (y + 0.5 - 0.5 * FILM_HEIGHT) / FILM_HEIGHT;
    double share = clamped((sqrt(across * across + down * down) - VIGNETTE_FROM) / (VIGNETTE_TO - VIGNETTE_FROM), 0.0, 1.0);
    return 1 - VIGNETTE_STRENGTH * share * share * (3 - 2 * share);
}

Maybe!double patchOf(ref const LocalWorld world, Position face, const(ubyte)[] pixels) {
    Vec4!double[2] ways = faceWays(world.graph, face);
    double reach = PATCH_CELLS * cellLengthOf(world.graph.layout);
    Frame shape = frameOf(world, FILM_WIDTH, FILM_HEIGHT);
    double[2][4] corners;
    bool ahead = true;
    foreach (corner; 0 .. 4) {
        double u = reach;
        double v = reach;
        if (corner == 1 || corner == 2) {
            u = -reach;
        }
        if (corner >= 2) {
            v = -reach;
        }
        Vec4!float seen = seenFromEye(world, onFace(face, ways, u, v));
        ahead = ahead && seen.c[2] < 0;
        corners[corner] = [(seen.c[0] / -seen.c[2] / shape.halfWide + 1) / 2 * FILM_WIDTH, (1 - seen.c[1] / -seen.c[2] / shape.halfTall) / 2 * FILM_HEIGHT];
    }
    double[2] low = corners[0];
    double[2] high = corners[0];
    foreach (corner; corners) {
        foreach (axis; 0 .. 2) {
            low[axis] = lowerOf(low[axis], corner[axis]);
            high[axis] = higherOf(high[axis], corner[axis]);
        }
    }
    Maybe!double made;
    if (ahead && low[0] >= 0 && low[1] >= 0 && high[0] < FILM_WIDTH && high[1] < FILM_HEIGHT) {
        double sum = 0;
        uint count = 0;
        foreach (y; cast(int) low[1] .. cast(int) high[1] + 1) {
            foreach (x; cast(int) low[0] .. cast(int) high[0] + 1) {
                if (isInsideQuad(corners, x + 0.5, y + 0.5)) {
                    foreach (channel; 0 .. 3) {
                        sum += LUMA[channel] * ungraded(srgbToLinear(pixels[(cast(size_t) y * FILM_WIDTH + x) * 4 + channel] / 255.0) / vignetteAt(x, y));
                    }
                    count += 1;
                }
            }
        }
        if (count > 0) {
            made = Maybe!double.of(sum / count);
        }
    }
    return made;
}

bool isInsideQuad(ref const double[2][4] corners, double x, double y) {
    uint positive = 0;
    uint negative = 0;
    foreach (corner; 0 .. 4) {
        const(double[2]) from = corners[corner];
        const(double[2]) to = corners[(corner + 1) % 4];
        double side = (to[0] - from[0]) * (y - from[1]) - (to[1] - from[1]) * (x - from[0]);
        if (side > 0) {
            positive += 1;
        } else if (side < 0) {
            negative += 1;
        }
    }
    return positive == 0 || negative == 0;
}

void filmFrame(ref Script script, void* context) {
    FilmRoll* roll = cast(FilmRoll*) context;
    double start = nowSeconds();
    double stepMs = 0;
    if (roll.lastEnd > 0) {
        stepMs = (start - roll.lastEnd) * MILLISECONDS_PER_SECOND;
    }
    ExitStatus settled = roll.frame.render(script.timestep);
    double rendered = nowSeconds();
    if (settled != ExitStatus.ok) {
        roll.failures += 1;
        roll.unsettled += 1;
    }
    const(ubyte)[] pixels = roll.frame.renderer.capture();
    double captured = nowSeconds();
    double light = meanLuminanceOf(pixels, FILM_WIDTH, FILM_HEIGHT);
    double measured = nowSeconds();
    LocalWorld* world = &roll.frame.game.world;
    PostSettings settings = postSettings(*world, Time(0));
    float gain = settings.gain;
    double step = 0;
    double gainStep = 0;
    if (roll.written > 0) {
        step = fabs(light - roll.light);
        gainStep = fabs(log(gain / roll.gain));
    }
    roll.largestStep = higherOf(roll.largestStep, step);
    roll.largestGainStep = higherOf(roll.largestGainStep, gainStep);
    roll.light = light;
    roll.gain = gain;
    roll.leastGain = lowerOf(roll.leastGain, gain);
    roll.mostGain = higherOf(roll.mostGain, gain);
    double adapted = -1;
    if (world.adaptedLight.exists) {
        adapted = world.adaptedLight.value;
    }
    fprintf(roll.frame.report, "film: frame %u mean luminance %.4f (change from the frame before %.4f), eye's gain %.3f (log change %.4f), its directions drawn together %.3f, eye adapted to light %.4f; step %.2fms, settle %.2fms, %u renders %.2fms, gpu %.2fms, capture %.2fms, luminance %.2fms, eye %.2fms", roll.written, light, step, cast(double) gain, gainStep, cast(double) contractionOf(*world), adapted, stepMs, roll.frame.settleMs, roll.frame.frames, roll.frame.drawMs, roll.frame.renderer.frameTimes.gpu.frameMs, (captured - rendered) * MILLISECONDS_PER_SECOND, (measured - captured) * MILLISECONDS_PER_SECOND, (nowSeconds() - measured) * MILLISECONDS_PER_SECOND);
    if (script.aimed.exists) {
        Maybe!double patch = patchOf(*world, script.aimed.value, pixels);
        if (patch.exists) {
            roll.patchLeast = lowerOf(roll.patchLeast, patch.value);
            roll.patchMost = higherOf(roll.patchMost, patch.value);
            roll.patchFrames += 1;
            fprintf(roll.frame.report, ", aimed patch %.4f\n", patch.value);
        } else {
            roll.patchMissed += 1;
            fprintf(roll.frame.report, ", aimed patch out of the picture\n");
        }
        if (printFace(*roll, script.aimed.value, pixels, gain) && roll.bordersWritten < FACE_BORDERS_WRITTEN) {
            writeFilmFrame(*roll, roll.previous.slice(), roll.written - 1);
            writeFilmFrame(*roll, pixels, roll.written);
            roll.bordersWritten += 1;
        }
        roll.previous.resize(pixels.length);
        memcpy(roll.previous.ptr, pixels.ptr, pixels.length);
    } else {
        fprintf(roll.frame.report, "\n");
        writeFilmFrame(*roll, pixels, roll.written);
    }
    roll.written += 1;
    roll.lastEnd = nowSeconds();
}

void writeFilmFrame(ref FilmRoll roll, const(ubyte)[] pixels, uint index) {
    char[PATH_CAPACITY] path;
    snprintf(path.ptr, path.length, "%s/frame%05u.png", roll.directory, index);
    ExitStatus written = exitStatus(writePng(path.ptr, FILM_WIDTH, FILM_HEIGHT, pixels));
    if (written != ExitStatus.ok) {
        fprintf(roll.frame.report, "film: could not write %s\n", path.ptr);
        roll.failures += 1;
    }
}

ExitStatus renderFilm(Arguments arguments) {
    makeParentDirectories(arguments.filmPath);
    makeDirectory(arguments.filmPath);
    ExitStatus work(FILE* report, ref Renderer renderer, ref Game game) {
        return filmShots(arguments, report, renderer, game);
    }
    return withOnDemandGame!work(arguments, FILM_WIDTH, FILM_HEIGHT);
}

ExitStatus filmShots(Arguments arguments, FILE* report, ref Renderer renderer, ref Game game) {
    FilmRoll roll = FilmRoll(SettledFrame.of(renderer, game, report, FILM_WIDTH, FILM_HEIGHT), arguments.filmPath);
    Ledger ledger;
    foreach (ref shot; arguments.film.shots) {
        size_t before = roll.written;
        Script script = Script.make(&game, report, &ledger);
        script.camera = StepHook(&filmFrame, &roll);
        ExitStatus ran = script.run(shot.run);
        if (ran != ExitStatus.ok) {
            roll.failures += 1;
        }
        fprintf(report, "%.*s: %zu frames\n", cast(int) shot.name.length, shot.name.ptr, roll.written - before);
        fflush(report);
    }
    fprintf(report, "film: %u frames in %s; largest change of mean luminance between frames %.4f, of the eye's gain (log) %.4f; the eye's gain ranged %.4f to %.4f\n", roll.written, arguments.filmPath, roll.largestStep, roll.largestGainStep, cast(double) roll.leastGain, cast(double) roll.mostGain);
    fprintf(report, "film: %u frames made no settle progress\n", roll.unsettled);
    if (roll.patchFrames > 0 || roll.patchMissed > 0) {
        fprintf(report, "film: the aimed patch ranged %.4f to %.4f over the %u frames it was in the picture (most over least less one %.4f), out of the picture in %u\n", roll.patchLeast, roll.patchMost, roll.patchFrames, roll.patchMost / roll.patchLeast - 1, roll.patchMissed);
    }
    if (roll.eyeChunk.exists) {
        fprintf(report, "face: largest log step between frames of the aimed face before the gain %.4f, after it %.4f\n", roll.largestBeforeStep, roll.largestAfterStep);
    }
    ledger.release();
    roll.previous.release();
    roll.frame.release();
    return exitStatus(roll.failures == 0);
}
