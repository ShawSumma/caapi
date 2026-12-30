module client.graphics.voxels.textures;

import core.stdc.stdlib : free, malloc;
import base.maybe : MaybeIndex;
import base.numbers : higherOf;
import client.lettering : LetterRoom, Lettering;
import client.marks : MARK_JOINS;
import client.meshing : WINDOWS_PER_SIDE;
import client.texels : RGB_CHANNELS, TEXEL_BYTES, TEXTURE_CLEAR, TEXTURE_SIZE, fillGrain, fillLayer, grainBytes;
import common.material : Material, Materials, has, materialCount;
import common.signs : SIGN_SLOTS, SignStore, SignText;

static assert(MARK_JOINS == WINDOWS_PER_SIDE);
enum uint TEXTURE_MIPS = 9;
enum uint CORNERS_PER_TEXEL = 4;
enum uint ONE_LAYER = 1;
enum size_t SIGN_BYTES = layeredBytes(ONE_LAYER);

uint materialLayers(ref const Materials materials) {
    return materials.materialCount() - 1;
}

uint textureLayers(ref const Materials materials) {
    return materials.materialLayers() + SIGN_SLOTS;
}

ubyte[] makeGrainPixels() {
    size_t bytes = grainBytes();
    ubyte[] pixels = (cast(ubyte*) malloc(bytes))[0 .. bytes];
    fillGrain(pixels);
    return pixels;
}

size_t mipBytes(uint layers, uint mip) {
    size_t side = TEXTURE_SIZE >> mip;
    return side * side * TEXEL_BYTES * layers;
}

size_t mipOffset(uint layers, uint mip) {
    size_t offset = 0;
    foreach (level; 0 .. mip) {
        offset += mipBytes(layers, level);
    }
    return offset;
}

size_t layeredBytes(uint layers) {
    return mipOffset(layers, TEXTURE_MIPS);
}

void fillFirstMip(ref const Materials materials, ubyte[] pixels) {
    size_t layerBytes = mipBytes(ONE_LAYER, 0);
    Lettering lettering;
    foreach (layer; 0 .. materials.materialLayers()) {
        Material material = Material(cast(ubyte)(layer + 1));
        ubyte[] texels = pixels[layer * layerBytes .. (layer + 1) * layerBytes];
        materials.fillLayer(material, texels);
        if (materials.lettered.has(material)) {
            lettering.write(materials.letterings.ptr[material.id], materials.inks.ptr[material.id], LetterRoom.on(materials, material), texels);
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

void fillMips(uint layers, ubyte[] pixels) {
    foreach (mip; 1 .. TEXTURE_MIPS) {
        downsample(layers, pixels[mipOffset(layers, mip - 1) .. mipOffset(layers, mip)], pixels[mipOffset(layers, mip) .. mipOffset(layers, mip + 1)], TEXTURE_SIZE >> (mip - 1));
    }
}

ubyte[] makeTexturePixels(ref const Materials materials) {
    size_t bytes = layeredBytes(materials.materialLayers());
    ubyte[] pixels = (cast(ubyte*) malloc(bytes))[0 .. bytes];
    materials.fillFirstMip(pixels);
    fillMips(materials.materialLayers(), pixels);
    return pixels;
}

struct SignPainter {
    uint[SIGN_SLOTS] painted;
    Lettering lettering;

    MaybeIndex!uint next(ref const SignStore signs) {
        uint slot = 0;
        while (slot < SIGN_SLOTS && (signs.slots[slot].uses == 0 || signs.slots[slot].revision == painted[slot])) {
            slot += 1;
        }
        return MaybeIndex!uint.within(slot, SIGN_SLOTS);
    }

    void paint(ref const Materials materials, ref const SignStore signs, uint slot, ubyte[] pixels) {
        const(SignText)* shown = &signs.slots[slot].shown;
        ubyte[] texels = pixels[0 .. mipBytes(ONE_LAYER, 0)];
        materials.fillLayer(shown.material, texels);
        lettering.write((*shown).slice(), materials.inks.ptr[shown.material.id], LetterRoom.on(materials, shown.material), texels);
        fillMips(ONE_LAYER, pixels);
        painted[slot] = signs.slots[slot].revision;
    }

    void forget() {
        painted = 0;
    }

    void release() {
        lettering.release();
    }
}
