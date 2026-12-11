module client.farfield;

import core.stdc.math : ceil, fabs, floor, sqrt;
import plugins.api.api : ShellRegion;
import core.stdc.stdlib : free, malloc;
import base.array : Array;
import base.maybe : Maybe;
import base.splitmix : SplitMix;
import base.hashmap : FIBONACCI_MULTIPLIER;
import client.meshing : CornerCell, OCCLUSION_LEVELS, cornerOcclusion;
import plugins.api.flags : Flags;
import client.stencil : Stencil;
import client.texels : CHANNEL_MOST, COLOR_CHANNELS, TEXEL_BYTES, TEXTURE_CLEAR, TEXTURE_SIZE, fillLayer;
import common.color : srgbToLinear;
import common.material : materialCount;
import common.worldgen.aggregate : MaterialMix, shellMix;
import common.worldgen.shell : FLOWER_SHARE, HEDGE_CELLS, MOST_SHELL_REGIONS, WorldShell;
import geometry.lorentz : Motion, Vec4;
import plugins.api.api : Material;

enum uint PIXEL_SIDE_RAYS = 2;
enum uint PIXEL_RAYS = PIXEL_SIDE_RAYS * PIXEL_SIDE_RAYS;
enum uint FAR_CHANNELS = 4;

struct FarColor {
    float red = 0;
    float green = 0;
    float blue = 0;
}

struct SurfaceColors {
    Array!FarColor colors;

    static SurfaceColors make() {
        SurfaceColors made;
        size_t layerBytes = cast(size_t) TEXTURE_SIZE * TEXTURE_SIZE * TEXEL_BYTES;
        ubyte[] layer = (cast(ubyte*) malloc(layerBytes))[0 .. layerBytes];
        Stencil stencil;
        made.colors.resize(materialCount());
        foreach (id; 1 .. materialCount()) {
            fillLayer(stencil, Material(cast(ubyte) id), layer);
            double[COLOR_CHANNELS] sums = 0;
            size_t opaque = 0;
            foreach (texel; 0 .. cast(size_t) TEXTURE_SIZE * TEXTURE_SIZE) {
                if (layer[texel * TEXEL_BYTES + COLOR_CHANNELS] != TEXTURE_CLEAR) {
                    foreach (channel; 0 .. COLOR_CHANNELS) {
                        sums[channel] += layer[texel * TEXEL_BYTES + channel];
                    }
                    opaque += 1;
                }
            }
            if (opaque > 0) {
                made.colors.ptr[id] = FarColor(srgbToLinear(cast(float)(sums[0] / opaque / CHANNEL_MOST)), srgbToLinear(cast(float)(sums[1] / opaque / CHANNEL_MOST)), srgbToLinear(cast(float)(sums[2] / opaque / CHANNEL_MOST)));
            }
        }
        stencil.release();
        free(layer.ptr);
        return made;
    }

    FarColor colorOf(ref const MaterialMix mix) const {
        FarColor made;
        foreach (index; 0 .. mix.count) {
            FarColor own = colors.ptr[mix.materials[index].id];
            made.red += own.red * mix.shares[index];
            made.green += own.green * mix.shares[index];
            made.blue += own.blue * mix.shares[index];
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

enum uint FACING_STEPS = 8;
enum uint FACING_FRAMES = 256;
enum ulong FACING_SALT = 0x4641_4345_5453;

enum uint FACING_MOMENTS = 4;

struct FacingStep {
    double[OCCLUSION_KINDS] share = 0;
    double[OCCLUSION_KINDS] alongNormal = 0;
    double[OCCLUSION_KINDS] alongView = 0;
    double[FACING_MOMENTS] moments = 0;
}

enum uint OCCLUSION_KINDS = OCCLUSION_LEVELS + 1;
enum int FACING_REACH = 6;
enum uint FACE_CORNERS = 4;

struct Walls {
    double pitch = 0;
    double thickness = 0;
    double height = 0;
    double closed = 1;
}

enum ulong WALL_PIECE_SALT = 0x5049_4543_45;

enum Solid : ubyte {
    air,
    floor,
    hedge,
}

struct Frame {
    double[3][3] axes;
    double[3] inward;
    double[2] phase = 0;
    Walls walls;
    ulong seed;

    Solid solidAt(int x, int y, int z) const {
        double[3] center = [x + 0.5, y + 0.5, z + 0.5];
        double depth = center[0] * inward[0] + center[1] * inward[1] + center[2] * inward[2];
        if (depth < 0) {
            return Solid.floor;
        } else if (depth < walls.height && (isOnWall(center, 0) || isOnWall(center, 1))) {
            return Solid.hedge;
        } else {
            return Solid.air;
        }
    }

    bool isOnWall(ref const double[3] center, uint along) const {
        uint other = 1 - along;
        double across = center[0] * axes[0][along] + center[1] * axes[1][along] + center[2] * axes[2][along] + phase[along];
        double length = center[0] * axes[0][other] + center[1] * axes[1][other] + center[2] * axes[2][other] + phase[other];
        double wall = floor(across / walls.pitch);
        double piece = floor(length / walls.pitch);
        double place = across - wall * walls.pitch;
        SplitMix draw = SplitMix(seed ^ WALL_PIECE_SALT ^ (cast(ulong) cast(long) wall * FIBONACCI_MULTIPLIER) ^ (cast(ulong) cast(long) piece * FIBONACCI_MULTIPLIER * FIBONACCI_MULTIPLIER) ^ along);
        return place < walls.thickness && draw.unit() < walls.closed;
    }

    bool isSolid(int x, int y, int z) const {
        return solidAt(x, y, z) != Solid.air;
    }

    bool isSolidAt(int[3] cell) const {
        return isSolid(cell[0], cell[1], cell[2]);
    }
}

uint cornerLevel(ref const Frame frame, int[3] outside, uint first, int firstSign, uint second, int secondSign) {
    Flags!CornerCell occupied;
    int[3] edgeB = outside;
    edgeB[first] += firstSign;
    int[3] edgeC = outside;
    edgeC[second] += secondSign;
    int[3] diagonal = edgeB;
    diagonal[second] += secondSign;
    occupied.put(CornerCell.edgeB, frame.isSolidAt(edgeB));
    occupied.put(CornerCell.edgeC, frame.isSolidAt(edgeC));
    occupied.put(CornerCell.diagonal, frame.isSolidAt(diagonal));
    return cornerOcclusion(occupied);
}

double[3] isotropicUnit(ref SplitMix draw) {
    double[3] made;
    double length = 2;
    while (length > 1 || length == 0) {
        foreach (axis; 0 .. 3) {
            made[axis] = 2 * draw.unit() - 1;
        }
        length = made[0] * made[0] + made[1] * made[1] + made[2] * made[2];
    }
    length = sqrt(length);
    foreach (axis; 0 .. 3) {
        made[axis] = made[axis] / length;
    }
    return made;
}

double dotOf(ref const double[3] a, ref const double[3] b) {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

Frame randomFrame(ref SplitMix draw, ref const double[3] normal) {
    Frame made;
    made.axes[0] = isotropicUnit(draw);
    double[3] second = isotropicUnit(draw);
    double along = dotOf(second, made.axes[0]);
    foreach (axis; 0 .. 3) {
        second[axis] -= along * made.axes[0][axis];
    }
    double length = sqrt(dotOf(second, second));
    foreach (axis; 0 .. 3) {
        made.axes[1][axis] = second[axis] / length;
    }
    made.axes[2] = [made.axes[0][1] * made.axes[1][2] - made.axes[0][2] * made.axes[1][1], made.axes[0][2] * made.axes[1][0] - made.axes[0][0] * made.axes[1][2], made.axes[0][0] * made.axes[1][1] - made.axes[0][1] * made.axes[1][0]];
    foreach (axis; 0 .. 3) {
        made.inward[axis] = dotOf(made.axes[axis], normal);
    }
    return made;
}

FacingStep facingAt(double cosine, Walls walls, Solid kind) {
    double[3] normal = [0, 0, 1];
    double sine = sqrt(1 - cosine * cosine);
    double[3] view = [sine, 0, cosine];
    SplitMix draw = SplitMix(FACING_SALT);
    double[OCCLUSION_KINDS] shares = 0;
    double[3][OCCLUSION_KINDS] sums;
    foreach (ref sum; sums) {
        sum = 0;
    }    double weights = 0;
    double[FACING_MOMENTS] moments = 0;
    int reach = FACING_REACH + cast(int) ceil(walls.height);
    foreach (sample; 0 .. FACING_FRAMES) {
        Frame frame = randomFrame(draw, normal);
        frame.walls = walls;
        if (walls.pitch > 0) {
            frame.phase = [draw.unit() * walls.pitch, draw.unit() * walls.pitch];
            frame.seed = draw.next();
        }
        foreach (x; -reach .. reach + 1) {
            foreach (y; -reach .. reach + 1) {
                foreach (z; -reach .. reach + 1) {
                    double across = 0;
                    double[3] center = [x + 0.5, y + 0.5, z + 0.5];
                    double depth = dotOf(center, frame.inward);
                    foreach (axis; 0 .. 3) {
                        double off = center[axis] - depth * frame.inward[axis];
                        across += off * off;
                    }
                    if (frame.solidAt(x, y, z) == kind && across < FACING_REACH * FACING_REACH) {
                        foreach (axis; 0 .. 3) {
                            foreach (sign; [-1, 1]) {
                                int[3] outside = [x, y, z];
                                outside[axis] += sign;
                                if (!frame.isSolidAt(outside)) {
                                    double[3] outward;
                                    foreach (world; 0 .. 3) {
                                        outward[world] = sign * frame.axes[axis][world];
                                    }
                                    double seen = dotOf(outward, view);
                                    if (seen > 0) {
                                        moments[0] += seen * outward[2] * outward[2];
                                        moments[1] += seen * outward[0] * outward[0];
                                        moments[2] += seen * outward[1] * outward[1];
                                        moments[3] += seen * outward[2] * outward[0];
                                        uint first = (axis + 1) % 3;
                                        uint second = (axis + 2) % 3;
                                        foreach (corner; 0 .. FACE_CORNERS) {
                                            uint level = cornerLevel(frame, outside, first, 2 * cast(int)(corner & 1) - 1, second, 2 * cast(int)(corner >> 1) - 1);
                                            shares[level] += seen / FACE_CORNERS;
                                            foreach (world; 0 .. 3) {
                                                sums[level][world] += seen / FACE_CORNERS * outward[world];
                                            }                                        }
                                        weights += seen;
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    FacingStep made;
    foreach (level; 0 .. OCCLUSION_KINDS) {
        made.share[level] = shares[level] / weights;
        double alongView = 0;
        if (sine > 0) {
            alongView = sums[level][0] / weights / sine;
        }
        made.alongView[level] = alongView;
        made.alongNormal[level] = sums[level][2] / weights - alongView * cosine;    }
    foreach (index; 0 .. FACING_MOMENTS) {
        made.moments[index] = moments[index] / weights;
    }
    return made;
}

struct ShellColors {
    FarColor floor;
    FarColor floorSpread;
    FarColor stone;
    FarColor[MOST_SHELL_REGIONS] colors;
    FarColor[MOST_SHELL_REGIONS] spreads;
    FacingStep[FACING_STEPS] facing;
    FacingStep[FACING_STEPS] hedgeFacing;
    Maybe!uint epoch;
    size_t regions;

    void settle(ref const WorldShell shell, uint worldEpoch) {
        if (!epoch.exists || epoch.value != worldEpoch || regions != shell.regions.length) {
            double side = 1u << shell.mazeLevels;
            Walls walls = Walls(HEDGE_CELLS / shell.wallShare(), HEDGE_CELLS, shell.meanWallHeight(), 1 - (side * side - 1) / (2 * side * (side - 1)));
            foreach (step; 0 .. FACING_STEPS) {
                facing[step] = facingAt(cast(double) step / (FACING_STEPS - 1), walls, Solid.floor);
                hedgeFacing[step] = facingAt(cast(double) step / (FACING_STEPS - 1), walls, Solid.hedge);
            }
            SurfaceColors surfaces = SurfaceColors.make();
            floor = surfaces.colors.ptr[shell.floorMaterial.id];
            stone = surfaces.colors.ptr[shell.stone.id];
            floorSpread = spreadOf(floor, surfaces.colors.ptr[shell.flower.id], FLOWER_SHARE);
            foreach (index; 0 .. shell.regions.length) {
                colors[index] = regionColor(shell, surfaces, cast(uint) index);
                spreads[index] = regionSpread(shell, surfaces, cast(uint) index);
            }
            surfaces.release();
            epoch = Maybe!uint.of(worldEpoch);
            regions = shell.regions.length;
        }
    }
}

struct FarView {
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

    void render(ref const WorldShell shell, ref const SurfaceColors surfaces, ref const FarView view) {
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
