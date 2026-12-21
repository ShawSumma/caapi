module client.texels;

import core.stdc.math : floorf, sqrtf;
import base.numbers : GOLDEN_RATIO_BITS, clamped, lowerOf;
import base.splitmix : SplitMix;
import client.marks : isMarked, joinsOfColumn;
import client.meshing : GRAIN_VARIANT_BITS, WINDOWS_PER_SIDE;
import client.stencil : STENCIL_SIDE, Stencil;
import common.material : ByteColor, Materials, has;
import common.perception : GRAIN_FREQUENCIES, GRAIN_OCTAVES;
import contract.material : Material;

enum uint TEXELS_PER_WINDOW = 16;
enum uint TEXTURE_SIZE = WINDOWS_PER_SIDE * TEXELS_PER_WINDOW;
static assert(TEXTURE_SIZE == STENCIL_SIDE);
enum uint TEXEL_BYTES = 4;
enum uint RGB_CHANNELS = 3;
enum ubyte TEXTURE_OPAQUE = 255;
enum ubyte TEXTURE_CLEAR = 0;
enum float GRAIN_ALPHA_SPAN = 127;
enum float CHANNEL_MOST = 255;
enum ulong OCTAVE_SALT = GOLDEN_RATIO_BITS;
enum ulong CORNER_SALT = 0xC2B2AE3D27D4EB4F;
enum ulong EDGE_SALT = 0x165667B19E3779F9;
enum uint TILE_SHIFT = 40;
enum uint GRAIN_INTERVALS = 16;
enum uint GRAIN_SIDE = GRAIN_INTERVALS + 1;
enum uint GRAIN_TILES = WINDOWS_PER_SIDE * WINDOWS_PER_SIDE;
enum uint GRAIN_MIPS = 5;
static assert(GRAIN_SIDE >> (GRAIN_MIPS - 1) == 1);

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
    static assert(2 * OCTAVES[index].cell * GRAIN_FREQUENCIES[index] == GRAIN_INTERVALS);
}
static assert(GRAIN_OCTAVES == TEXEL_BYTES);

float latticeAt(ulong salt, uint u, uint v) {
    return 2 * SplitMix(salt ^ (cast(ulong) u << 20) ^ v).roll() - 1;
}

float smoothed(float share) {
    return share * share * (3 - 2 * share);
}

ubyte grainByte(float value) {
    return cast(ubyte) floorf((value + 1) / 2 * CHANNEL_MOST + 0.5f);
}

float grainOf(ubyte channel) {
    return channel / CHANNEL_MOST * 2 - 1;
}

uint cornerColorOf(uint tile, uint u, uint v, uint last) {
    return (tile >> (GRAIN_VARIANT_BITS + u / last + 2 * (v / last))) & 1;
}

bool isOnRim(uint index, uint last) {
    return index == 0 || index == last;
}

float cornerLattice(uint octave, uint color) {
    float made = (2.0f * color - 1) / sqrtf(3);
    if (latticeAt(CORNER_SALT, octave, 0) < 0) {
        return -made;
    } else {
        return made;
    }
}

float edgeLattice(uint octave, uint start, uint end, uint along) {
    if (start == 0) {
        return latticeAt(EDGE_SALT * (octave + 1), end, along);
    } else {
        return -latticeAt(EDGE_SALT * (octave + 1), 1 - end, along);
    }
}

float interiorLattice(uint octave, uint tile, uint u, uint v) {
    uint flipped = tile ^ (GRAIN_TILES - 1);
    if (tile < flipped) {
        return latticeAt(OCTAVE_SALT * (octave + 1) ^ (cast(ulong) tile << TILE_SHIFT), u, v);
    } else {
        return -latticeAt(OCTAVE_SALT * (octave + 1) ^ (cast(ulong) flipped << TILE_SHIFT), u, v);
    }
}

float latticeOf(uint octave, uint tile, uint u, uint v, uint last) {
    if (isOnRim(u, last) && isOnRim(v, last)) {
        return cornerLattice(octave, cornerColorOf(tile, u, v, last));
    } else if (isOnRim(u, last)) {
        return edgeLattice(octave, cornerColorOf(tile, u, 0, last), cornerColorOf(tile, u, last, last), v);
    } else if (isOnRim(v, last)) {
        return edgeLattice(octave, cornerColorOf(tile, 0, v, last), cornerColorOf(tile, last, v, last), u);
    } else {
        return interiorLattice(octave, tile, u, v);
    }
}

float octaveAt(uint octave, uint tile, float x, float y) {
    uint cell = OCTAVES[octave].cell;
    uint last = GRAIN_INTERVALS / cell;
    float u = x / cell;
    float v = y / cell;
    uint lowU = lowerOf(cast(uint) u, last - 1);
    uint lowV = lowerOf(cast(uint) v, last - 1);
    float acrossU = smoothed(u - lowU);
    float acrossV = smoothed(v - lowV);
    float near = latticeOf(octave, tile, lowU, lowV, last) * (1 - acrossU) + latticeOf(octave, tile, lowU + 1, lowV, last) * acrossU;
    float far = latticeOf(octave, tile, lowU, lowV + 1, last) * (1 - acrossU) + latticeOf(octave, tile, lowU + 1, lowV + 1, last) * acrossU;
    return near * (1 - acrossV) + far * acrossV;
}

bool isResolved(uint octave, uint side) {
    return GRAIN_INTERVALS / OCTAVES[octave].cell < side;
}

size_t grainTexels(uint mip) {
    size_t side = GRAIN_SIDE >> mip;
    return side * side * GRAIN_TILES;
}

size_t grainBytes() {
    size_t made = 0;
    foreach (mip; 0 .. GRAIN_MIPS) {
        made += grainTexels(mip) * TEXEL_BYTES;
    }
    return made;
}

size_t grainTexelAt(uint mip, uint tile, uint x, uint y) {
    size_t made = 0;
    foreach (level; 0 .. mip) {
        made += grainTexels(level);
    }
    uint side = GRAIN_SIDE >> mip;
    return made + (cast(size_t) tile * side + y) * side + x;
}

void fillGrain(ubyte[] pixels) {
    foreach (mip; 0 .. GRAIN_MIPS) {
        uint side = GRAIN_SIDE >> mip;
        foreach (tile; 0 .. GRAIN_TILES) {
            foreach (y; 0 .. side) {
                foreach (x; 0 .. side) {
                    size_t at = grainTexelAt(mip, tile, x, y) * TEXEL_BYTES;
                    foreach (octave; 0 .. GRAIN_OCTAVES) {
                        float value = 0;
                        if (isResolved(octave, side)) {
                            value = octaveAt(octave, tile, x * GRAIN_INTERVALS / cast(float)(side - 1), y * GRAIN_INTERVALS / cast(float)(side - 1));
                        }
                        pixels[at + octave] = grainByte(value);
                    }
                }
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

void fillLayer(ref const Materials materials, ref Stencil stencil, Material material, ubyte[] pixels) {
    ubyte alpha = opaqueAlpha(materials.grains.ptr[material.id]);
    ByteColor color = materials.colors.ptr[material.id];
    ByteColor ink = materials.inks.ptr[material.id];
    const(ubyte)[] inked;
    if (materials.lettered.has(material)) {
        inked = stencil.paint(materials.letterings.ptr[material.id]);
    }
    size_t at = 0;
    foreach (v; 0 .. TEXTURE_SIZE) {
        foreach (u; 0 .. TEXTURE_SIZE) {
            ByteColor written = color;
            if (inked.length > 0) {
                written = mixed(color, ink, inked[v * TEXTURE_SIZE + u] / CHANNEL_MOST);
            } else if (isMarked(materials.marks.ptr[material.id],joinsOfColumn(u / TEXELS_PER_WINDOW), fromMiddle(u), fromMiddle(v))) {
                written = ink;
            }
            pixels[at] = written.red;
            pixels[at + 1] = written.green;
            pixels[at + 2] = written.blue;
            pixels[at + RGB_CHANNELS] = alpha;
            if (materials.seeThrough.has(material) && !materials.hazy.has(material) && !materials.clear.has(material) && insideFrame(u, v)) {
                pixels[at + RGB_CHANNELS] = TEXTURE_CLEAR;
            }
            at += TEXEL_BYTES;
        }
    }
}
