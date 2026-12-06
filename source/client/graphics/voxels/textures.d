module client.graphics.voxels.textures;

import core.stdc.math : floorf;
import core.stdc.stdlib : free, malloc;
import base.numbers : clamped, higherOf;
import base.splitmix : SplitMix;
import client.marks : MARK_JOINS, isMarked, joinsOfColumn;
import client.meshing : WINDOWS_PER_SIDE;
import client.stencil : STENCIL_SIDE, Stencil;
import common.material : ByteColor, clear, grains, has, hazy, inks, lettered, letterings, marks, materialColors, materialCount, seeThrough;
import common.perception : GRAIN_FREQUENCIES, GRAIN_OCTAVES;
import plugins.api.api : Material;

enum uint TEXELS_PER_WINDOW = 16;
enum uint TEXTURE_SIZE = WINDOWS_PER_SIDE * TEXELS_PER_WINDOW;
static assert(TEXTURE_SIZE == STENCIL_SIDE);
static assert(MARK_JOINS == WINDOWS_PER_SIDE);
enum uint TEXTURE_MIPS = 9;
enum uint TEXEL_BYTES = 4;
enum uint COLOR_CHANNELS = 3;
enum ubyte TEXTURE_OPAQUE = 255;
enum ubyte TEXTURE_CLEAR = 0;
enum float GRAIN_ALPHA_SPAN = 127;
enum float CHANNEL_MOST = 255;
enum uint CORNERS_PER_TEXEL = 4;
enum ulong OCTAVE_SALT = 0x9E3779B97F4A7C15;

struct Octave {
    uint cell;
    float weight;
}

immutable Octave[GRAIN_OCTAVES] OCTAVES = [
    Octave(1, 0.2f),
    Octave(2, 0.25f),
    Octave(8, 0.3f),
    Octave(32, 0.25f),
];

static foreach (index; 0 .. GRAIN_OCTAVES) {
    static assert(2 * OCTAVES[index].cell * GRAIN_FREQUENCIES[index] == TEXELS_PER_WINDOW);
}
static assert(GRAIN_OCTAVES == TEXEL_BYTES);

uint textureLayers() {
    return materialCount() - 1;
}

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

size_t grainMipBytes(uint mip) {
    size_t side = TEXTURE_SIZE >> mip;
    return side * side * TEXEL_BYTES;
}

size_t grainMipOffset(uint mip) {
    size_t offset = 0;
    foreach (level; 0 .. mip) {
        offset += grainMipBytes(level);
    }
    return offset;
}

ubyte[] makeGrainPixels() {
    size_t bytes = grainMipOffset(TEXTURE_MIPS);
    ubyte[] pixels = (cast(ubyte*) malloc(bytes))[0 .. bytes];
    foreach (v; 0 .. TEXTURE_SIZE) {
        foreach (u; 0 .. TEXTURE_SIZE) {
            foreach (index, octave; OCTAVES) {
                float value = octaveAt(OCTAVE_SALT * (index + 1), octave.cell, u, v);
                pixels[(v * TEXTURE_SIZE + u) * TEXEL_BYTES + index] = shaded(TEXTURE_OPAQUE, (value + 1) / 2);
            }
        }
    }
    foreach (mip; 1 .. TEXTURE_MIPS) {
        uint side = TEXTURE_SIZE >> (mip - 1);
        const(ubyte)[] from = pixels[grainMipOffset(mip - 1) .. grainMipOffset(mip)];
        ubyte[] to = pixels[grainMipOffset(mip) .. grainMipOffset(mip) + grainMipBytes(mip)];
        foreach (y; 0 .. side / 2) {
            foreach (x; 0 .. side / 2) {
                foreach (channel; 0 .. TEXEL_BYTES) {
                    uint sum = 0;
                    foreach (corner; 0 .. CORNERS_PER_TEXEL) {
                        sum += from[((y * 2 + corner / 2) * side + x * 2 + corner % 2) * TEXEL_BYTES + channel];
                    }
                    to[(y * (side / 2) + x) * TEXEL_BYTES + channel] = cast(ubyte)((sum + CORNERS_PER_TEXEL / 2) / CORNERS_PER_TEXEL);
                }
            }
        }
    }
    return pixels;
}

ubyte opaqueAlpha(float grain) {
    return cast(ubyte)(TEXTURE_OPAQUE - floorf(clamped(grain, 0.0f, 1.0f) * GRAIN_ALPHA_SPAN + 0.5f));
}

bool insideFrame(uint u, uint v) {
    return u >= TEXELS_PER_WINDOW && v >= TEXELS_PER_WINDOW && u < TEXTURE_SIZE - TEXELS_PER_WINDOW && v < TEXTURE_SIZE - TEXELS_PER_WINDOW;
}

size_t mipBytes(uint mip) {
    size_t side = TEXTURE_SIZE >> mip;
    return side * side * TEXEL_BYTES * textureLayers();
}

size_t mipOffset(uint mip) {
    size_t offset = 0;
    foreach (level; 0 .. mip) {
        offset += mipBytes(level);
    }
    return offset;
}

size_t textureBytes() {
    return mipOffset(TEXTURE_MIPS);
}

ubyte shaded(ubyte channel, float shade) {
    return cast(ubyte) clamped(floorf(channel * shade + 0.5f), 0.0f, CHANNEL_MOST);
}

void fillFirstMip(ubyte[] pixels) {
    Stencil stencil;
    size_t at = 0;
    foreach (layer; 0 .. textureLayers()) {
        Material material = Material(cast(ubyte)(layer + 1));
        ubyte alpha = opaqueAlpha(grains.ptr[material.id]);
        ByteColor color = materialColors.ptr[material.id];
        ByteColor ink = inks.ptr[material.id];
        const(ubyte)[] inked;
        if (lettered.has(material)) {
            inked = stencil.paint(letterings.ptr[material.id]);
        }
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
    stencil.release();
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

void downsample(const(ubyte)[] from, ubyte[] to, uint side) {
    foreach (layer; 0 .. textureLayers()) {
        foreach (y; 0 .. side / 2) {
            foreach (x; 0 .. side / 2) {
                uint[COLOR_CHANNELS] sum = 0;
                uint opaque = 0;
                ubyte alpha = TEXTURE_CLEAR;
                foreach (corner; 0 .. CORNERS_PER_TEXEL) {
                    size_t source = (layer * side * side + (y * 2 + corner / 2) * side + x * 2 + corner % 2) * TEXEL_BYTES;
                    if (from[source + COLOR_CHANNELS] != TEXTURE_CLEAR) {
                        foreach (channel; 0 .. COLOR_CHANNELS) {
                            sum[channel] += from[source + channel];
                        }
                        opaque += 1;
                    }
                    alpha = higherOf(alpha, from[source + COLOR_CHANNELS]);
                }
                size_t target = (layer * (side / 2) * (side / 2) + y * (side / 2) + x) * TEXEL_BYTES;
                foreach (channel; 0 .. COLOR_CHANNELS) {
                    to[target + channel] = cast(ubyte)(sum[channel] / higherOf(opaque, 1u));
                }
                to[target + COLOR_CHANNELS] = alpha;
            }
        }
    }
}

ubyte[] makeTexturePixels() {
    ubyte[] pixels = (cast(ubyte*) malloc(textureBytes()))[0 .. textureBytes()];
    fillFirstMip(pixels);
    foreach (mip; 1 .. TEXTURE_MIPS) {
        downsample(pixels[mipOffset(mip - 1) .. mipOffset(mip)], pixels[mipOffset(mip) .. mipOffset(mip) + mipBytes(mip)], TEXTURE_SIZE >> (mip - 1));
    }
    return pixels;
}
