module check.shimmer;

import core.stdc.math : acosh, fabs;
import core.stdc.stdio : FILE, fprintf, stderr;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.units : Angle;
import bindings.platform : VkExtent2D;
import caapi.content : Content;
import caapi.pictures : Drawn, drawSettled;
import check.aiming : eyeOf;
import check.filming : Frame, PixelSpot, linearAt;
import check.options : Arguments;
import check.pictures : offscreen, playing;
import check.script : Script;
import check.tools : viewNamed;
import check.views : VIEWS;
import client.arguments : ExitStatus, exitStatus, sliceOf;
import client.graphics.renderer : Renderer;
import client.images : copyAsRgba;
import common.color : LUMA;
import common.graph : NodeId;
import geometry.lorentz : Motion, Vec4;
import plugins.controls.input : Controls;
import plugins.screens.hud : Hud;
import plugins.screens.markers : buildMarkers;

enum uint SHIMMER_FRAMES = 8;
enum Angle SHIMMER_TURN = Angle(0.002f);
enum double SHIMMER_LEAST_ROW = 0.4;
enum double SHIMMER_MOST_ROW = 0.85;

struct Shot {
    Array!ubyte pixels;
    Motion!double eye;
    NodeId node;
}

struct Shimmer {
    double change = 0;
    double raw = 0;
    double flicker = 0;
    double moved = 0;
    uint pixels;
    uint tracked;
    uint skipped;
}

struct Ray {
    size_t pixel;
    Vec4!double toward;
}

double luminanceAt(const(ubyte)[] pixels, size_t pixel) {
    double light = 0;
    foreach (channel; 0 .. 3) {
        light += LUMA[channel] * linearAt(pixels, pixel, channel);
    }
    return light;
}

Maybe!double sampledLuminance(const(ubyte)[] pixels, ref const Frame frame, PixelSpot spot) {
    double x = spot.column - 0.5;
    double y = spot.row - 0.5;
    if (!(x >= 0) || !(y >= 0) || !(x < frame.width - 1) || !(y < frame.height - 1)) {
        return Maybe!double.init;
    } else {
        size_t left = cast(size_t) x;
        size_t top = cast(size_t) y;
        double across = x - left;
        double down = y - top;
        double upper = luminanceAt(pixels, top * frame.width + left) * (1 - across) + luminanceAt(pixels, top * frame.width + left + 1) * across;
        double lower = luminanceAt(pixels, (top + 1) * frame.width + left) * (1 - across) + luminanceAt(pixels, (top + 1) * frame.width + left + 1) * across;
        return Maybe!double.of(upper * (1 - down) + lower * down);
    }
}

Maybe!double seenThrough(ref const Shot then, ref const Frame frame, Motion!double toThen, Vec4!double toward) {
    Vec4!double seen = toThen * toward;
    if (seen.c[2] < 0) {
        return sampledLuminance(then.pixels.slice(), frame, frame.spotOf(seen));
    } else {
        return Maybe!double.init;
    }
}

void eachRay(alias visit)(ref const Frame frame) {
    foreach (row; cast(uint)(SHIMMER_LEAST_ROW * frame.height) .. cast(uint)(SHIMMER_MOST_ROW * frame.height)) {
        double rising = (1 - (row + 0.5) / frame.height * 2) * frame.halfTall;
        foreach (column; 0 .. frame.width) {
            double across = ((column + 0.5) / frame.width * 2 - 1) * frame.halfWide;
            visit(Ray(cast(size_t) row * frame.width + column, Vec4!double([across, rising, -1, 0])));
        }
    }
}

void addShimmer(ref Shimmer shimmer, ref const Frame frame, ref const Shot before, ref const Shot after) {
    Motion!double toBefore = before.eye.inverse() * after.eye;
    shimmer.moved = higherOf(shimmer.moved, acosh(higherOf((toBefore * Vec4!double.origin()).c[3], 1.0)));
    void add(Ray ray) {
        Maybe!double previous = seenThrough(before, frame, toBefore, ray.toward);
        if (previous.exists) {
            double now = luminanceAt(after.pixels.slice(), ray.pixel);
            double raw = fabs(now - luminanceAt(before.pixels.slice(), ray.pixel));
            shimmer.change += lowerOf(fabs(now - previous.value), raw);
            shimmer.raw += raw;
            shimmer.pixels += 1;
        }
    }
    eachRay!add(frame);
}

void addFlicker(ref Shimmer shimmer, ref const Frame frame, ref const Shot older, ref const Shot before, ref const Shot after) {
    Motion!double toBefore = before.eye.inverse() * after.eye;
    Motion!double toOlder = older.eye.inverse() * after.eye;
    void add(Ray ray) {
        Maybe!double previous = seenThrough(before, frame, toBefore, ray.toward);
        Maybe!double earlier = seenThrough(older, frame, toOlder, ray.toward);
        if (previous.exists && earlier.exists) {
            double now = luminanceAt(after.pixels.slice(), ray.pixel);
            double still = now - 2 * luminanceAt(before.pixels.slice(), ray.pixel) + luminanceAt(older.pixels.slice(), ray.pixel);
            shimmer.flicker += lowerOf(fabs(now - 2 * previous.value + earlier.value), fabs(still));
            shimmer.tracked += 1;
        }
    }
    eachRay!add(frame);
}

Drawn takeShot(ref Renderer renderer, ref Script script, ref Hud hud, ref const Controls controls, ref Shot shot) {
    VkExtent2D extent = renderer.swapchain.extent;
    hud.buildMarkers(script.game);
    hud.build(script.game, controls, extent.width, extent.height);
    Drawn drawn = drawSettled(renderer, script.game, hud, script.timestep);
    const(ubyte)[] image = renderer.capture();
    shot.pixels.resize(image.length);
    copyAsRgba(shot.pixels.slice(), image, renderer.capturedOrder());
    shot.eye = eyeOf(script.game.world).as!double();
    shot.node = script.game.world.cameraPosition.node;
    return drawn;
}

ExitStatus turnThrough(ref Renderer renderer, ref Script script, FILE* output) {
    Hud hud;
    Controls controls = Controls.make(script.game.linkage.extras);
    Frame frame = Frame.of(script.game.world, renderer.swapchain.extent);
    Shot[SHIMMER_FRAMES + 1] shots;
    Shimmer shimmer;
    uint unfinished = 0;
    foreach (index, ref shot; shots) {
        if (index > 0) {
            script.look(SHIMMER_TURN, Angle(0));
            script.step();
        }
        if (takeShot(renderer, script, hud, controls, shot) != Drawn.whole) {
            unfinished += 1;
        }
        if (index > 0 && shots[index - 1].node != shot.node) {
            shimmer.skipped += 1;
        } else if (index > 0) {
            addShimmer(shimmer, frame, shots[index - 1], shot);
            if (index > 1 && shots[index - 2].node == shot.node) {
                addFlicker(shimmer, frame, shots[index - 2], shots[index - 1], shot);
            }
        }
    }
    foreach (ref shot; shots) {
        shot.pixels.release();
    }
    hud.release();
    fprintf(output, "shimmer: turning %.4f rad a frame over %u frames, %u of them skipped, the eye moved at most %.6f\n", cast(double) SHIMMER_TURN.value, SHIMMER_FRAMES, shimmer.skipped, shimmer.moved);
    fprintf(output, "shimmer: change of a pixel's luminance a frame that neither the turn nor the screen explains %.5f, unturned %.5f, over %u pixels\n", shimmer.change / higherOf(shimmer.pixels, 1u), shimmer.raw / higherOf(shimmer.pixels, 1u), shimmer.pixels);
    fprintf(output, "shimmer: second difference along a pixel's track over three frames %.5f, over %u pixels\n", shimmer.flicker / higherOf(shimmer.tracked, 1u), shimmer.tracked);
    return exitStatus(unfinished == 0 && shimmer.tracked > 0);
}

ExitStatus measureShimmer(Content* content, ref const Arguments arguments, FILE* output) {
    MaybeIndex!uint view = viewNamed(sliceOf(arguments.prefixes.ptr[0]));
    if (!view.exists) {
        fprintf(stderr, "Unknown view %s\n", arguments.prefixes.ptr[0]);
        return ExitStatus.usage;
    } else {
        ExitStatus show(ref Renderer renderer) {
            ExitStatus play(ref Script script) {
                ExitStatus ran = script.run(VIEWS[view.value].run);
                if (ran == ExitStatus.ok) {
                    ran = turnThrough(renderer, script, output);
                }
                return ran;
            }
            return playing!play(content);
        }
        return offscreen!show(content, VkExtent2D(arguments.width, arguments.height));
    }
}
