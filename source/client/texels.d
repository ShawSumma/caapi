module client.texels;

import core.stdc.math : floorf;
import base.numbers : clamped;
import client.marks : isMarked, joinsOfColumn;
import client.meshing : WINDOWS_PER_SIDE;
import client.stencil : STENCIL_SIDE, Stencil;
import common.material : ByteColor, clear, grains, has, hazy, inks, lettered, letterings, marks, materialColors, seeThrough;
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
