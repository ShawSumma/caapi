module client.texels;

import core.stdc.math : fabsf, floorf;
import base.numbers : clamped, higherOf;
import base.splitmix : SplitMix;
import client.marks : isMarked, joinsOfColumn;
import client.meshing : WINDOWS_PER_SIDE;
import client.stencil : STENCIL_SIDE, Stencil;
import common.material : ByteColor, clear, grains, has, hazy, inks, lettered, letterings, marks, materialColors, seeThrough;
import common.perception : GRAIN_FREQUENCIES, GRAIN_OCTAVES;
import plugins.api.api : Material;

enum uint TEXELS_PER_WINDOW = 16;
enum uint TEXTURE_SIZE = WINDOWS_PER_SIDE * TEXELS_PER_WINDOW;
static assert(TEXTURE_SIZE == STENCIL_SIDE);
enum uint TEXEL_BYTES = 4;
enum uint COLOR_CHANNELS = 3;
enum ubyte TEXTURE_OPAQUE = 255;
enum ubyte TEXTURE_CLEAR = 0;
enum float GRAIN_ALPHA_SPAN = 127;
enum float CHANNEL_MOST = 255;
enum uint WINDOW_TEXELS = TEXELS_PER_WINDOW * TEXELS_PER_WINDOW;
enum ulong OCTAVE_SALT = 0x9E3779B97F4A7C15;

struct Octave {
    uint cell;
    float weight;
}

immutable Octave[GRAIN_OCTAVES] OCTAVES = [
    Octave(1, 0.2f),
    Octave(2, 0.25f),
    Octave(4, 0.25f),
    Octave(8, 0.3f),
];

static foreach (index; 0 .. GRAIN_OCTAVES) {
    static assert(2 * OCTAVES[index].cell * GRAIN_FREQUENCIES[index] == TEXELS_PER_WINDOW);
}
static assert(GRAIN_OCTAVES == TEXEL_BYTES);

float latticeAt(ulong salt, uint u, uint v) {
    return 2 * SplitMix(salt ^ (cast(ulong) u << 20) ^ v).roll() - 1;
}

float smoothed(float share) {
    return share * share * (3 - 2 * share);
}

float octaveAt(ulong salt, uint cell, uint u, uint v) {
    uint side = TEXTURE_SIZE / cell;
    uint lowU = u / cell;
    uint lowV = v / cell;
    uint highU = (lowU + 1) % side;
    uint highV = (lowV + 1) % side;
    float acrossU = smoothed((u % cell) / cast(float) cell);
    float acrossV = smoothed((v % cell) / cast(float) cell);
    float near = latticeAt(salt, lowU, lowV) * (1 - acrossU) + latticeAt(salt, highU, lowV) * acrossU;
    float far = latticeAt(salt, lowU, highV) * (1 - acrossU) + latticeAt(salt, highU, highV) * acrossU;
    return near * (1 - acrossV) + far * acrossV;
}

ubyte grainByte(float value) {
    return cast(ubyte) floorf((value + 1) / 2 * CHANNEL_MOST + 0.5f);
}

float grainOf(ubyte channel) {
    return channel / CHANNEL_MOST * 2 - 1;
}

size_t windowTexel(uint window, uint texel) {
    uint u = window % WINDOWS_PER_SIDE * TEXELS_PER_WINDOW + texel % TEXELS_PER_WINDOW;
    uint v = window / WINDOWS_PER_SIDE * TEXELS_PER_WINDOW + texel / TEXELS_PER_WINDOW;
    return cast(size_t) v * TEXTURE_SIZE + u;
}

void fillGrain(ubyte[] pixels) {
    float[WINDOW_TEXELS] values;
    foreach (window; 0 .. WINDOWS_PER_SIDE * WINDOWS_PER_SIDE) {
        foreach (index, octave; OCTAVES) {
            float sum = 0;
            foreach (texel, ref value; values) {
                size_t at = windowTexel(window, cast(uint) texel);
                value = octaveAt(OCTAVE_SALT * (index + 1), octave.cell, cast(uint)(at % TEXTURE_SIZE), cast(uint)(at / TEXTURE_SIZE));
                sum += value;
            }
            float mean = sum / WINDOW_TEXELS;
            float peak = 1;
            foreach (value; values) {
                peak = higherOf(peak, fabsf(value - mean));
            }
            foreach (texel, value; values) {
                pixels[windowTexel(window, cast(uint) texel) * TEXEL_BYTES + index] = grainByte((value - mean) / peak);
            }
        }
    }
}

ubyte opaqueAlpha(float grain) {
    return cast(ubyte)(TEXTURE_OPAQUE - floorf(clamped(grain, 0.0f, 1.0f) * GRAIN_ALPHA_SPAN + 0.5f));
}

bool insideFrame(uint u, uint v) {
    return u >= TEXELS_PER_WINDOW && v >= TEXELS_PER_WINDOW && u < TEXTURE_SIZE - TEXELS_PER_WINDOW && v < TEXTURE_SIZE - TEXELS_PER_WINDOW;
}

float fromMiddle(uint texel) {
    return texel % TEXELS_PER_WINDOW + 0.5f - TEXELS_PER_WINDOW / 2.0f;
}

ByteColor mixed(ByteColor from, ByteColor to, float share) {
    return ByteColor(between(from.red, to.red, share), between(from.green, to.green, share), between(from.blue, to.blue, share));
}

ubyte between(ubyte from, ubyte to, float share) {
    return cast(ubyte) floorf(from + (to - from) * share + 0.5f);
}

void fillLayer(ref Stencil stencil, Material material, ubyte[] pixels) {
    ubyte alpha = opaqueAlpha(grains.ptr[material.id]);
    ByteColor color = materialColors.ptr[material.id];
    ByteColor ink = inks.ptr[material.id];
    const(ubyte)[] inked;
    if (lettered.has(material)) {
        inked = stencil.paint(letterings.ptr[material.id]);
    }
    size_t at = 0;
    foreach (v; 0 .. TEXTURE_SIZE) {
        foreach (u; 0 .. TEXTURE_SIZE) {
            ByteColor written = color;
            if (inked.length > 0) {
                written = mixed(color, ink, inked[v * TEXTURE_SIZE + u] / CHANNEL_MOST);
            } else if (isMarked(marks.ptr[material.id], joinsOfColumn(u / TEXELS_PER_WINDOW), fromMiddle(u), fromMiddle(v))) {
                written = ink;
            }
            pixels[at] = written.red;
            pixels[at + 1] = written.green;
            pixels[at + 2] = written.blue;
            pixels[at + COLOR_CHANNELS] = alpha;
            if (seeThrough.has(material) && !hazy.has(material) && !clear.has(material) && insideFrame(u, v)) {
                pixels[at + COLOR_CHANNELS] = TEXTURE_CLEAR;
            }
            at += TEXEL_BYTES;
        }
    }
}
