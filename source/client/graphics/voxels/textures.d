module client.graphics.voxels.textures;

import core.stdc.stdlib : free, malloc;
import base.numbers : higherOf;
import client.marks : MARK_JOINS;
import client.meshing : WINDOWS_PER_SIDE;
import client.stencil : Stencil;
import client.texels : COLOR_CHANNELS, TEXEL_BYTES, TEXTURE_CLEAR, TEXTURE_SIZE, fillGrain, fillLayer, grainBytes;
import common.material : materialCount;
import plugins.api.api : Material;

static assert(MARK_JOINS == WINDOWS_PER_SIDE);
enum uint TEXTURE_MIPS = 9;
enum uint CORNERS_PER_TEXEL = 4;

uint textureLayers() {
    return materialCount() - 1;
}

ubyte[] makeGrainPixels() {
    size_t bytes = grainBytes();
    ubyte[] pixels = (cast(ubyte*) malloc(bytes))[0 .. bytes];
    fillGrain(pixels);
    return pixels;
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

void fillFirstMip(ubyte[] pixels) {
    Stencil stencil;
    size_t layerBytes = cast(size_t) TEXTURE_SIZE * TEXTURE_SIZE * TEXEL_BYTES;
    foreach (layer; 0 .. textureLayers()) {
        fillLayer(stencil, Material(cast(ubyte)(layer + 1)), pixels[layer * layerBytes .. (layer + 1) * layerBytes]);
    }
    stencil.release();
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
