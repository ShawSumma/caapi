module client.farfield;

import core.stdc.math : fabs, sqrt;
import core.stdc.stdlib : free, malloc;
import base.array : Array;
import base.maybe : Maybe;
import client.stencil : Stencil;
import client.texels : CHANNEL_MOST, RGB_CHANNELS, TEXEL_BYTES, TEXTURE_CLEAR, TEXTURE_SIZE, fillLayer;
import common.color : srgbToLinear;
import common.material : Materials, materialCount;
import common.worldgen.aggregate : MaterialMix, shellMix;
import common.worldgen.shell : FLOWER_SHARE, MOST_SHELL_REGIONS, WorldShell;
import contract.grounds : ShellRegion;
import contract.material : Material;
import geometry.lorentz : Motion, Vec4;

enum uint PIXEL_SIDE_RAYS = 2;
enum uint PIXEL_RAYS = PIXEL_SIDE_RAYS * PIXEL_SIDE_RAYS;
enum uint FAR_CHANNELS = 4;

struct FarColor {
    float red = 0;
    float green = 0;
    float blue = 0;

    float[FAR_CHANNELS] vector() const {
        return [red, green, blue, 0];
    }

    FarColor plus(FarColor other) const {
        return FarColor(red + other.red, green + other.green, blue + other.blue);
    }

    FarColor scaled(float share) const {
        return FarColor(red * share, green * share, blue * share);
    }
}

struct SurfaceColors {
    Array!FarColor colors;

    static SurfaceColors make(ref const Materials materials) {
        SurfaceColors made;
        size_t layerBytes = cast(size_t) TEXTURE_SIZE * TEXTURE_SIZE * TEXEL_BYTES;
        ubyte[] layer = (cast(ubyte*) malloc(layerBytes))[0 .. layerBytes];
        Stencil stencil;
        made.colors.resize(materials.materialCount());
        float[cast(size_t) CHANNEL_MOST + 1] decoded;
        foreach (value, ref linear; decoded) {
            linear = srgbToLinear(value / CHANNEL_MOST);
        }
        foreach (id; 1 .. materials.materialCount()) {
            materials.fillLayer(stencil, Material(cast(ubyte) id), layer);
            double[RGB_CHANNELS] sums = 0;
            size_t opaque = 0;
            foreach (texel; 0 .. cast(size_t) TEXTURE_SIZE * TEXTURE_SIZE) {
                if (layer[texel * TEXEL_BYTES + RGB_CHANNELS] != TEXTURE_CLEAR) {
                    foreach (channel; 0 .. RGB_CHANNELS) {
                        sums[channel] += decoded[layer[texel * TEXEL_BYTES + channel]];
                    }
                    opaque += 1;
                }
            }
            if (opaque > 0) {
                made.colors.ptr[id] = FarColor(cast(float)(sums[0] / opaque), cast(float)(sums[1] / opaque), cast(float)(sums[2] / opaque));
            }
        }
        stencil.release();
        free(layer.ptr);
        return made;
    }

    FarColor colorOf(ref const MaterialMix mix) const {
        FarColor made;
        foreach (index; 0 .. mix.count) {
            made = made.plus(colors.ptr[mix.materials[index].id].scaled(mix.shares[index]));
        }
        return made;
    }

    void release() {
        colors.release();
    }
}

FarColor spreadOf(FarColor first, FarColor second, double share) {
    double weight = sqrt(share * (1 - share));
    return FarColor(cast(float)(weight * fabs(first.red - second.red)), cast(float)(weight * fabs(first.green - second.green)), cast(float)(weight * fabs(first.blue - second.blue)));
}

FarColor regionSpread(ref const WorldShell shell, ref const SurfaceColors surfaces, uint region) {
    const(ShellRegion)* chosen = &shell.regions.ptr[region];
    return spreadOf(surfaces.colors.ptr[chosen.first.id], surfaces.colors.ptr[chosen.second.id], chosen.share);
}

FarColor regionColor(ref const WorldShell shell, ref const SurfaceColors surfaces, uint region) {
    MaterialMix mix;
    mix.add(shell.regions.ptr[region].first, shell.regions.ptr[region].share);
    mix.add(shell.regions.ptr[region].second, 1 - shell.regions.ptr[region].share);
    return surfaces.colorOf(mix);
}

struct ShellColors {
    FarColor floor;
    FarColor floorSpread;
    FarColor stone;
    FarColor[MOST_SHELL_REGIONS] colors;
    FarColor[MOST_SHELL_REGIONS] spreads;
    Maybe!uint epoch;
    size_t regions;

    void settle(ref const WorldShell shell, uint worldEpoch, ref const SurfaceColors surfaces) {
        if (!epoch.exists || epoch.value != worldEpoch || regions != shell.regions.length) {
            floor = surfaces.colors.ptr[shell.floorMaterial.id];
            stone = surfaces.colors.ptr[shell.stone.id];
            floorSpread = spreadOf(floor, surfaces.colors.ptr[shell.flower.id], FLOWER_SHARE);
            foreach (index; 0 .. shell.regions.length) {
                colors[index] = regionColor(shell, surfaces, cast(uint) index);
                spreads[index] = regionSpread(shell, surfaces, cast(uint) index);
            }
            epoch = Maybe!uint.of(worldEpoch);
            regions = shell.regions.length;
        }
    }
}

struct FarCamera {
    Motion!double eyeToAnchor;
    double halfTangentX;
    double halfTangentY;
    uint width;
    uint height;
}

struct FarImage {
    Array!float pixels;
    uint width;
    uint height;

    void render(ref const WorldShell shell, ref const SurfaceColors surfaces, ref const FarCamera view) {
        width = view.width;
        height = view.height;
        pixels.resize(cast(size_t) width * height * FAR_CHANNELS);
        Vec4!double eye = view.eyeToAnchor * Vec4!double.origin();
        Vec4!double[PIXEL_RAYS] towards;
        foreach (row; 0 .. height) {
            foreach (column; 0 .. width) {
                foreach (ray; 0 .. PIXEL_RAYS) {
                    double across = ((column + (ray % PIXEL_SIDE_RAYS + 0.5) / PIXEL_SIDE_RAYS) / width * 2 - 1) * view.halfTangentX;
                    double rising = (1 - (row + (ray / PIXEL_SIDE_RAYS + 0.5) / PIXEL_SIDE_RAYS) / height * 2) * view.halfTangentY;
                    double length = sqrt(across * across + rising * rising + 1);
                    Vec4!double local;
                    local.c[0] = across / length;
                    local.c[1] = rising / length;
                    local.c[2] = -1 / length;
                    local.c[3] = 0;
                    towards[ray] = view.eyeToAnchor * local;
                }
                MaterialMix mix = shellMix(shell, eye, towards[], 2 * view.halfTangentY / height / PIXEL_SIDE_RAYS);
                FarColor color = surfaces.colorOf(mix);
                size_t at = (cast(size_t) row * width + column) * FAR_CHANNELS;
                pixels.ptr[at] = color.red;
                pixels.ptr[at + 1] = color.green;
                pixels.ptr[at + 2] = color.blue;
                pixels.ptr[at + 3] = cast(float) mix.coverage;
            }
        }
    }

    void release() {
        pixels.release();
    }
}
