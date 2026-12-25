module client.graphics.voxels.textures;

import core.stdc.stdlib : free, malloc;
import base.numbers : higherOf;
import client.lettering : Lettering;
import client.marks : MARK_JOINS;
import client.meshing : WINDOWS_PER_SIDE;
import client.texels : RGB_CHANNELS, TEXEL_BYTES, TEXTURE_CLEAR, TEXTURE_SIZE, fillGrain, fillLayer, grainBytes;
import common.material : Materials, has, materialCount;
import contract.material : Material;

static assert(MARK_JOINS == WINDOWS_PER_SIDE);
enum uint TEXTURE_MIPS = 9;
enum uint CORNERS_PER_TEXEL = 4;

uint textureLayers(ref const Materials materials) {
    return materials.materialCount() - 1;
}

ubyte[] makeGrainPixels() {
    size_t bytes = grainBytes();
    ubyte[] pixels = (cast(ubyte*) malloc(bytes))[0 .. bytes];
    fillGrain(pixels);
    return pixels;
}

size_t mipBytes(ref const Materials materials, uint mip) {
    size_t side = TEXTURE_SIZE >> mip;
    return side * side * TEXEL_BYTES * materials.textureLayers();
}

size_t mipOffset(ref const Materials materials, uint mip) {
    size_t offset = 0;
    foreach (level; 0 .. mip) {
        offset += materials.mipBytes(level);
    }
    return offset;
}

size_t textureBytes(ref const Materials materials) {
    return materials.mipOffset(TEXTURE_MIPS);
}

void fillFirstMip(ref const Materials materials, ubyte[] pixels) {
    size_t layerBytes = cast(size_t) TEXTURE_SIZE * TEXTURE_SIZE * TEXEL_BYTES;
    Lettering lettering;
    foreach (layer; 0 .. materials.textureLayers()) {
        Material material = Material(cast(ubyte)(layer + 1));
        ubyte[] texels = pixels[layer * layerBytes .. (layer + 1) * layerBytes];
        materials.fillLayer(material, texels);
        if (materials.lettered.has(material)) {
            lettering.write(materials.letterings.ptr[material.id], materials.inks.ptr[material.id], texels);
        }
    }
    lettering.release();
}

void downsample(uint layers, const(ubyte)[] from, ubyte[] to, uint side) {
    foreach (layer; 0 .. layers) {
        foreach (y; 0 .. side / 2) {
            foreach (x; 0 .. side / 2) {
                uint[RGB_CHANNELS] sum = 0;
                uint opaque = 0;
                ubyte alpha = TEXTURE_CLEAR;
                foreach (corner; 0 .. CORNERS_PER_TEXEL) {
                    size_t source = (layer * side * side + (y * 2 + corner / 2) * side + x * 2 + corner % 2) * TEXEL_BYTES;
                    if (from[source + RGB_CHANNELS] != TEXTURE_CLEAR) {
                        foreach (channel; 0 .. RGB_CHANNELS) {
                            sum[channel] += from[source + channel];
                        }
                        opaque += 1;
                    }
                    alpha = higherOf(alpha, from[source + RGB_CHANNELS]);
                }
                size_t target = (layer * (side / 2) * (side / 2) + y * (side / 2) + x) * TEXEL_BYTES;
                foreach (channel; 0 .. RGB_CHANNELS) {
                    to[target + channel] = cast(ubyte)(sum[channel] / higherOf(opaque, 1u));
                }
                to[target + RGB_CHANNELS] = alpha;
            }
        }
    }
}

ubyte[] makeTexturePixels(ref const Materials materials) {
    size_t bytes = materials.textureBytes();
    ubyte[] pixels = (cast(ubyte*) malloc(bytes))[0 .. bytes];
    materials.fillFirstMip(pixels);
    foreach (mip; 1 .. TEXTURE_MIPS) {
        downsample(materials.textureLayers(), pixels[materials.mipOffset(mip - 1) .. materials.mipOffset(mip)], pixels[materials.mipOffset(mip) .. materials.mipOffset(mip) + materials.mipBytes(mip)], TEXTURE_SIZE >> (mip - 1));
    }
    return pixels;
}
