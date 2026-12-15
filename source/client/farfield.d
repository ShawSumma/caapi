module client.farfield;

import core.stdc.math : ceil, fabs, floor, sqrt;
import plugins.api.api : ShellRegion;
import core.stdc.stdlib : free, malloc;
import base.array : Array;
import base.maybe : Maybe;
import base.splitmix : SplitMix;
import base.hashmap : FIBONACCI_MULTIPLIER;
import client.meshing : SKY_FACINGS, SKY_RAYS, SKY_RINGS, SkyRay, SkyTally, albedoOf, facingOf, fillSkyRays, isQuickRay;
import common.settings : CHUNK_DIMENSION;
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
enum double GATHER_REACH_CELLS = CHUNK_DIMENSION;

struct FacingStep {
    double alongNormal = 0;
    double alongView = 0;
    double open = 0;
    double normalSquare = 0;
}

struct FacingSums {
    double[3] sums = 0;
    double opens = 0;
    double square = 0;
    double weights = 0;

    FacingStep finished(double cosine) const {
        double sine = sqrt(1 - cosine * cosine);
        FacingStep made;
        if (sine > 0) {
            made.alongView = sums[0] / weights / sine;
        }
        made.alongNormal = sums[2] / weights - made.alongView * cosine;
        made.open = opens / weights;
        made.normalSquare = square / weights;
        return made;
    }
}

struct FacingTables {
    FacingStep[FACING_STEPS] floor;
    FacingStep[FACING_STEPS] hedge;
}

struct Albedos {
    double floor = 0;
    double hedge = 0;

    double of(Solid kind) const {
        if (kind == Solid.floor) {
            return floor;
        } else {
            return hedge;
        }
    }
}

struct CornerGathers {
    Array!(Maybe!float) values;
    SkyRay[SKY_RAYS] rays;
    int low;
    int side;

    void begin(int reach) {
        fillSkyRays(SKY_RINGS, rays[]);
        low = -reach - 1;
        side = 2 * reach + 3;
        values.resize(cast(size_t) side * side * side * SKY_FACINGS);
    }

    void clear() {
        foreach (ref value; values.slice()) {
            value = Maybe!float.init;
        }
    }

    double at(ref const Frame frame, ref const Albedos albedos, int[3] point, uint axis, int sign) {
        size_t index = 0;
        foreach_reverse (each; 0 .. 3) {
            index = index * side + (point[each] - low);
        }
        index = index * SKY_FACINGS + facingOf(axis, sign);
        if (!values.ptr[index].exists) {
            values.ptr[index] = Maybe!float.of(cast(float) gatherAt(frame, albedos, rays[], point, axis, sign));
        }
        return values.ptr[index].value;
    }

    void release() {
        values.release();
    }
}

double gatherAt(ref const Frame frame, ref const Albedos albedos, const(SkyRay)[] rays, int[3] point, uint axis, int sign) {
    SkyTally tally;
    foreach (index, ref ray; rays) {
        if (isQuickRay(index)) {
            castGather(frame, albedos, point, axis, sign, ray, tally);
        }
    }
    if (tally.escaped > 0 && tally.escaped < tally.rays) {
        foreach (index, ref ray; rays) {
            if (!isQuickRay(index)) {
                castGather(frame, albedos, point, axis, sign, ray, tally);
            }
        }
    }
    return tally.light();
}

void castGather(ref const Frame frame, ref const Albedos albedos, int[3] point, uint axis, int sign, ref const SkyRay ray, ref SkyTally tally) {
    double diagonal = sqrt(0.5);
    double[3] direction;
    direction[axis] = sign * ray.along;
    direction[(axis + 1) % 3] = (ray.across + ray.beside) * diagonal;
    direction[(axis + 2) % 3] = (ray.across - ray.beside) * diagonal;
    tally.sky += 1;
    tally.rays += 1;
    Solid struck = struckAlong(frame, point, direction);
    if (struck == Solid.air) {
        tally.seen += 1;
        tally.escaped += 1;
    } else {
        tally.reflected += albedos.of(struck);
        tally.struck += 1;
    }
}

Solid struckAlong(ref const Frame frame, int[3] from, double[3] direction) {
    int[3] cell;
    int[3] signs;
    double[3] next;
    double[3] apart;
    foreach (axis; 0 .. 3) {
        if (direction[axis] > 0) {
            signs[axis] = 1;
            cell[axis] = from[axis];
        } else {
            signs[axis] = -1;
            cell[axis] = from[axis] - 1;
        }
        apart[axis] = 1 / fabs(direction[axis]);
        next[axis] = apart[axis];
    }
    Solid struck = frame.solidAt(cell[0], cell[1], cell[2]);
    double along = 0;
    while (struck == Solid.air && along < GATHER_REACH_CELLS) {
        uint nearest = 0;
        foreach (axis; 1 .. 3) {
            if (next[axis] < next[nearest]) {
                nearest = axis;
            }
        }
        along = next[nearest];
        if (along < GATHER_REACH_CELLS) {
            cell[nearest] += signs[nearest];
            next[nearest] += apart[nearest];
            struck = frame.solidAt(cell[0], cell[1], cell[2]);
        }
    }
    return struck;
}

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

double stepCosine(uint step) {
    return cast(double) step / (FACING_STEPS - 1);
}

FacingTables facingTables(Walls walls, Albedos albedos) {
    double[3] normal = [0, 0, 1];
    double[3][FACING_STEPS] views;
    foreach (step; 0 .. FACING_STEPS) {
        double cosine = stepCosine(step);
        views[step] = [sqrt(1 - cosine * cosine), 0, cosine];
    }
    SplitMix draw = SplitMix(FACING_SALT);
    FacingSums[FACING_STEPS] floors;
    FacingSums[FACING_STEPS] hedges;
    int reach = FACING_REACH + cast(int) ceil(walls.height);
    CornerGathers gathers;
    gathers.begin(reach);
    foreach (sample; 0 .. FACING_FRAMES) {
        Frame frame = randomFrame(draw, normal);
        frame.walls = walls;
        if (walls.pitch > 0) {
            frame.phase = [draw.unit() * walls.pitch, draw.unit() * walls.pitch];
            frame.seed = draw.next();
        }
        gathers.clear();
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
                    Solid kind = frame.solidAt(x, y, z);
                    if (kind != Solid.air && across < FACING_REACH * FACING_REACH) {
                        FacingSums[] sums = floors[];
                        if (kind == Solid.hedge) {
                            sums = hedges[];
                        }
                        foreach (axis; 0 .. 3) {
                            foreach (sign; [-1, 1]) {
                                int[3] outside = [x, y, z];
                                outside[axis] += sign;
                                if (!frame.isSolidAt(outside)) {
                                    addFace(sums, views, frame, gathers, albedos, [x, y, z], axis, sign);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    gathers.release();
    FacingTables made;
    foreach (step; 0 .. FACING_STEPS) {
        made.floor[step] = floors[step].finished(stepCosine(step));
        made.hedge[step] = hedges[step].finished(stepCosine(step));
    }
    return made;
}

void addFace(FacingSums[] sums, ref const double[3][FACING_STEPS] views, ref const Frame frame, ref CornerGathers gathers, ref const Albedos albedos, int[3] cell, uint axis, int sign) {
    double[3] outward;
    foreach (world; 0 .. 3) {
        outward[world] = sign * frame.axes[axis][world];
    }
    uint first = (axis + 1) % 3;
    uint second = (axis + 2) % 3;
    double open = 0;
    foreach (corner; 0 .. FACE_CORNERS) {
        int[3] point = cell;
        if (sign > 0) {
            point[axis] += 1;
        }
        point[first] += corner & 1;
        point[second] += corner >> 1;
        open += gathers.at(frame, albedos, point, axis, sign) / FACE_CORNERS;
    }
    foreach (step; 0 .. FACING_STEPS) {
        double seen = dotOf(outward, views[step]);
        if (seen > 0) {
            FacingSums* into = &sums[step];
            into.square += seen * outward[2] * outward[2];
            into.opens += seen * open;
            foreach (world; 0 .. 3) {
                into.sums[world] += seen * outward[world];
            }
            into.weights += seen;
        }
    }
}

Albedos albedosOf(ref const WorldShell shell) {
    Albedos made;
    made.floor = albedoOf(shell.floorMaterial);
    foreach (ref region; shell.regions.slice()) {
        made.hedge += (region.share * albedoOf(region.first) + (1 - region.share) * albedoOf(region.second)) / shell.regions.length;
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
            FacingTables tables = facingTables(walls, albedosOf(shell));
            facing = tables.floor;
            hedgeFacing = tables.hedge;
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
