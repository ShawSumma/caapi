module app.farcheck;

import core.stdc.math : acos, acosh, atanh, cosh, sinh, sqrt, tan;
import common.worldgen.horospheres : Grounds, ensureGrounds;
import contract.material : Material;
import base.array : Array;
import base.numbers : clamped;
import client.texels : CHANNEL_MOST;
import common.color : srgbToLinear;
import common.worldgen.shell : MOST_SHELL_REGIONS;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import client.images : CHANGE_THRESHOLD, COMPARED_CHANNELS, channelDelta;
import base.vector3 : scaled;
import client.camera : CAMERA_FORWARD;
import client.farfield : FarColor, ShellColors;
import client.graphics.uniforms : HALF_VERTICAL_FOV;
import client.world : LocalWorld;
import common.worldgen.aggregate : shellHit;
import common.worldgen.generation : anchorMotionOf;
import common.worldgen.shell : RegionOdds, WorldShell;
import geometry.lorentz : Motion, Vec4;

enum double DECISIVE_SHARE = 0.99;
enum double DISTINCT_REGIONS = 0.1;
enum uint PAIR_GAP = 2;
enum uint SAMPLE_ROWS = 2;
enum uint PIXEL_BYTES = 4;
enum double LEAST_COLUMN = 0.45;
enum double MOST_COLUMN = 0.8;
enum double LEAST_ROW = 0.05;
enum double MOST_ROW = 0.85;

struct FarMatch {
    uint edges;
    uint edgesSeen;
    uint flats;
    uint flatsSeen;
}

struct Decided {
    uint region;
    bool isDecisive;
    double apart = 0;
    double[3] toward = 0;
}

enum double SEAM_BAND = 0.3;
enum double SEAM_LEAST_ROW = 0.4;
enum double EVEN_HALVINGS = 6;
enum double HALVING = 0.6931471805599453;
enum uint LEAST_SEAM_PIXELS = 200;

struct Zone {
    double sum = 0;
    double squares = 0;
    double scales = 0;
    uint count;

    void add(double value, double scale) {
        sum += value;
        squares += value * value;
        scales += scale;
        count += 1;
    }

    double cellSpread() const {
        return spread() / (scales / count);
    }

    double mean() const {
        return sum / count;
    }

    double spread() const {
        double average = mean();
        return sqrt(higherOf(squares / count - average * average, 0.0));
    }
}

struct Seam {
    Zone[MOST_SHELL_REGIONS] voxels;
    Zone[MOST_SHELL_REGIONS] far;
}

double luminanceAt(const(ubyte)[] pixels, size_t pixel) {
    double red = srgbToLinear(pixels[pixel * PIXEL_BYTES] / CHANNEL_MOST);
    double green = srgbToLinear(pixels[pixel * PIXEL_BYTES + 1] / CHANNEL_MOST);
    double blue = srgbToLinear(pixels[pixel * PIXEL_BYTES + 2] / CHANNEL_MOST);
    return (red + green + blue) / 3;
}

Seam farSeam(ref const LocalWorld world, const(ubyte)[] pixels, uint width, uint height, double switchAt, double cell) {
    const(WorldShell)* shell = &world.graph.structures.blueprint.shell;
    Motion!double eyeToAnchor = eyeToAnchorOf(world);
    Vec4!double eye = eyeToAnchor * Vec4!double.origin();
    double halfTall = tan(HALF_VERTICAL_FOV.value) * world.view.fieldTangentScale.value;
    double halfWide = halfTall * width / height;
    double footprint = 2 * halfTall / height;
    Seam made;
    foreach (row; cast(uint)(SEAM_LEAST_ROW * height) .. cast(uint)(MOST_ROW * height)) {
        double rising = (1 - (row + 0.5) / height * 2) * halfTall;
        foreach (column; 0 .. width) {
            Decided here = regionAt(*shell, eye, eyeToAnchor, ((column + 0.5) / width * 2 - 1) * halfWide, rising, footprint);
            if (here.isDecisive) {
                Decided beside = regionAt(*shell, eye, eyeToAnchor, ((column + 1.5) / width * 2 - 1) * halfWide, rising, footprint);
                double angle = acos(clamped(here.toward[0] * beside.toward[0] + here.toward[1] * beside.toward[1] + here.toward[2] * beside.toward[2], -1.0, 1.0));
                double cellsAcross = angle * sinh(shell.radius) / cell;
                double scale = 1;
                if (cellsAcross > 1) {
                    scale = 1 / cellsAcross;
                }
                double luminance = luminanceAt(pixels, cast(size_t) row * width + column);
                if (here.apart < switchAt && here.apart > switchAt - SEAM_BAND) {
                    made.voxels[here.region].add(luminance, scale);
                } else if (here.apart > switchAt + HALVING && here.apart < switchAt + HALVING + SEAM_BAND) {
                    made.far[here.region].add(luminance, scale);
                }
            }
        }
    }
    return made;
}

struct GroundRays {
    uint grounds;
    uint pixels;
    uint hit;
    double nearest = double.infinity;
    double farthest = 0;
}

GroundRays groundRays(ref LocalWorld world, uint width, uint height) {
    Motion!double eye = world.cameraPosition.local.as!double();
    Vec4!double at = eye * Vec4!double.origin();
    Grounds grounds = world.graph.view.ensureGrounds(world.graph.slotOf(world.cameraPosition.node).value);
    double halfTall = tan(HALF_VERTICAL_FOV.value) * world.view.fieldTangentScale.value;
    double halfWide = halfTall * width / height;
    GroundRays made;
    made.grounds = grounds.count;
    foreach (row; 0 .. height) {
        double rising = (1 - (row + 0.5) / height * 2) * halfTall;
        foreach (column; 0 .. width) {
            double across = ((column + 0.5) / width * 2 - 1) * halfWide;
            Vec4!double local = Vec4!double([across + CAMERA_FORWARD.x, rising + CAMERA_FORWARD.y, CAMERA_FORWARD.z, 0]);
            double length = sqrt(local.c[0] * local.c[0] + local.c[1] * local.c[1] + local.c[2] * local.c[2]);
            local = Vec4!double([local.c[0] / length, local.c[1] / length, local.c[2] / length, 0]);
            Vec4!double toward = eye * local;
            double nearest = double.infinity;
            foreach (ground; grounds.items[0 .. grounds.count]) {
                Vec4!double normal = ground.surface.scaledNormal();
                double start = normal.minkowski(at);
                double along = normal.minkowski(toward);
                double ratio = -start / along;
                if (along != 0 && ratio > 0 && ratio < 1) {
                    nearest = lowerOf(nearest, atanh(ratio));
                }
            }
            made.pixels += 1;
            if (nearest < double.infinity) {
                made.hit += 1;
                made.nearest = lowerOf(made.nearest, nearest);
                made.farthest = higherOf(made.farthest, nearest);
            }
        }
    }
    return made;
}

enum uint MOST_SIGHT_STEPS = 1 << 16;
enum uint FOOTPRINT_RAYS = 4;
enum double SIGHT_STEP_CELLS = 0.5;
enum double SIGHT_ROLL = 0.5;

enum Struck : ubyte {
    floor,
    hedge,
    other,
    nothing,
}

struct HedgeSight {
    uint[Struck.max + 1] struck;
    uint covered;
    uint pixels;
    double elevation = 0;
    Zone[Struck.max + 1] voxels;
    Zone[Struck.max + 1] far;
    double[Struck.max + 1] footprintShares = 0;
    double farSum = 0;
    double farSquares = 0;
    Array!(double[Struck.max + 1]) pixelShares;

    double predictedSpread() const {
        double sum = 0;
        double squares = 0;
        foreach (ref shares; pixelShares.slice()) {
            double predicted = 0;
            foreach (index, share; shares) {
                if (voxels[index].count > 0) {
                    predicted += share * voxels[index].mean();
                }
            }
            sum += predicted;
            squares += predicted * predicted;
        }
        double mean = sum / pixelShares.length;
        return sqrt(higherOf(squares / pixelShares.length - mean * mean, 0.0));
    }

    double farSpread() const {
        double mean = farSum / pixels;
        return sqrt(higherOf(farSquares / pixels - mean * mean, 0.0));
    }

    void release() {
        pixelShares.release();
    }

    double predictedFar() const {
        double made = 0;
        foreach (index, share; footprintShares) {
            if (voxels[index].count > 0) {
                made += share / pixels * voxels[index].mean();
            }
        }
        return made;
    }
    Zone besideHedge;
    Zone openFloor;
}

struct Strike {
    Struck struck;
    double[3] toward = 0;
}

bool isBesideHedge(ref const WorldShell shell, double[3] toward) {
    double[3] helper = [1, 0, 0];
    if (toward[0] * toward[0] > SIGHT_HELPER_LIMIT) {
        helper = [0, 0, 1];
    }
    double along = helper[0] * toward[0] + helper[1] * toward[1] + helper[2] * toward[2];
    double[3] first = [helper[0] - along * toward[0], helper[1] - along * toward[1], helper[2] - along * toward[2]];
    double length = sqrt(first[0] * first[0] + first[1] * first[1] + first[2] * first[2]);
    first = [first[0] / length, first[1] / length, first[2] / length];
    double[3] second = [toward[1] * first[2] - toward[2] * first[1], toward[2] * first[0] - toward[0] * first[2], toward[0] * first[1] - toward[1] * first[0]];
    double step = shell.cell / sinh(shell.radius);
    bool found = false;
    foreach (offset; 0 .. SIGHT_NEIGHBORS) {
        double[2] shift = SIGHT_SHIFTS[offset];
        double[3] at;
        foreach (axis; 0 .. 3) {
            at[axis] = toward[axis] + step * (shift[0] * first[axis] + shift[1] * second[axis]);
        }
        if (shell.hedgeHeightAt(at[0], at[1], at[2], shell.wallShare()) > 0) {
            found = true;
        }
    }
    return found;
}

enum double SIGHT_HELPER_LIMIT = 0.81;
enum uint SIGHT_NEIGHBORS = 8;
immutable double[2][SIGHT_NEIGHBORS] SIGHT_SHIFTS = [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]];

Strike struckAlong(ref const WorldShell shell, Vec4!double eye, Vec4!double along) {
    double travelled = 0;
    double[3] toward = 0;
    double inner = shell.innermost();
    double outer = shell.outermost();
    double step = SIGHT_STEP_CELLS * shell.cell;
    uint steps = 0;
    Struck made = Struck.nothing;
    bool going = true;
    while (going && steps < MOST_SIGHT_STEPS) {
        Vec4!double at = eye * cosh(travelled) + along * sinh(travelled);
        double distance = acosh(higherOf(at.c[3], 1.0));
        if (distance > outer) {
            going = false;
        } else if (distance < inner) {
            travelled += higherOf(inner - distance, step);
        } else {
            Material found = shell.materialAt(at.c[0], at.c[1], at.c[2], distance, SIGHT_ROLL);
            if (found == Material.none) {
                travelled += step;
            } else {
                going = false;
                double size = sqrt(at.c[0] * at.c[0] + at.c[1] * at.c[1] + at.c[2] * at.c[2]);
                toward = [at.c[0] / size, at.c[1] / size, at.c[2] / size];
                if (found == shell.floorMaterial) {
                    made = Struck.floor;
                } else if (found == shell.stone || found == shell.light || found == shell.water || found == shell.flower) {
                    made = Struck.other;
                } else {
                    made = Struck.hedge;
                }
            }
        }
        steps += 1;
    }
    return Strike(made, toward);
}

HedgeSight hedgeSight(ref const LocalWorld world, const(ubyte)[] pixels, uint width, uint height, double switchAt) {
    const(WorldShell)* shell = &world.graph.structures.blueprint.shell;
    Motion!double eyeToAnchor = eyeToAnchorOf(world);
    Vec4!double eye = eyeToAnchor * Vec4!double.origin();
    Frame frame = frameOf(world, width, height);
    double coshRadius = cosh(shell.radius);
    double sinhRadius = sinh(shell.radius);
    HedgeSight made;
    foreach (row; cast(uint)(SEAM_LEAST_ROW * height) .. cast(uint)(MOST_ROW * height)) {
        double rising = (1 - (row + 0.5) / height * 2) * frame.halfTall;
        foreach (column; 0 .. width) {
            double across = ((column + 0.5) / width * 2 - 1) * frame.halfWide;
            double length = sqrt(across * across + rising * rising + 1);
            Vec4!double local;
            local.c[0] = across / length;
            local.c[1] = rising / length;
            local.c[2] = -1 / length;
            local.c[3] = 0;
            Vec4!double along = eyeToAnchor * local;
            Maybe!(Vec4!double) hit = shellHit(*shell, eye, along);
            if (hit.exists) {
                Vec4!double at = hit.value;
                double apart = acosh(-(eye.c[0] * at.c[0] + eye.c[1] * at.c[1] + eye.c[2] * at.c[2] - eye.c[3] * at.c[3]));
                if (apart > switchAt + HALVING && apart < switchAt + HALVING + SEAM_BAND) {
                    Struck struck = struckAlong(*shell, eye, along).struck;
                    made.struck[struck] += 1;
                    double luminance = luminanceAt(pixels, cast(size_t) row * width + column);
                    made.far[struck].add(luminance, 1);
                    made.farSum += luminance;
                    made.farSquares += luminance * luminance;
                    double[Struck.max + 1] shares = 0;
                    foreach (sub; 0 .. FOOTPRINT_RAYS * FOOTPRINT_RAYS) {
                        double subAcross = ((column + (sub % FOOTPRINT_RAYS + 0.5) / FOOTPRINT_RAYS) / width * 2 - 1) * frame.halfWide;
                        double subRising = (1 - (row + (sub / FOOTPRINT_RAYS + 0.5) / FOOTPRINT_RAYS) / height * 2) * frame.halfTall;
                        double subLength = sqrt(subAcross * subAcross + subRising * subRising + 1);
                        Vec4!double subLocal;
                        subLocal.c[0] = subAcross / subLength;
                        subLocal.c[1] = subRising / subLength;
                        subLocal.c[2] = -1 / subLength;
                        subLocal.c[3] = 0;
                        Struck subStruck = struckAlong(*shell, eye, eyeToAnchor * subLocal).struck;
                        made.footprintShares[subStruck] += 1.0 / (FOOTPRINT_RAYS * FOOTPRINT_RAYS);
                        shares[subStruck] += 1.0 / (FOOTPRINT_RAYS * FOOTPRINT_RAYS);
                    }
                    made.pixelShares.append(shares);
                    if (shell.hedgeHeightAt(at.c[0], at.c[1], at.c[2], shell.wallShare()) > 0) {
                        made.covered += 1;
                    }
                    made.elevation += (coshRadius * cosh(apart) - eye.c[3]) / (sinhRadius * sinh(apart));
                    made.pixels += 1;
                } else if (apart < switchAt && apart > switchAt - SEAM_BAND) {
                    Strike strike = struckAlong(*shell, eye, along);
                    double luminance = luminanceAt(pixels, cast(size_t) row * width + column);
                    made.voxels[strike.struck].add(luminance, 1);
                    if (strike.struck == Struck.floor && isBesideHedge(*shell, strike.toward)) {
                        made.besideHedge.add(luminance, 1);
                    } else if (strike.struck == Struck.floor) {
                        made.openFloor.add(luminance, 1);
                    }
                }
            }
        }
    }
    return made;
}

enum ubyte ZONE_NONE = 0;
enum ubyte ZONE_VOXELS = 1;
enum ubyte ZONE_FAR = 2;

struct Shimmer {
    double[ZONE_FAR + 1] change = 0;
    double[ZONE_FAR + 1] raw = 0;
    uint[ZONE_FAR + 1] pixels;
    double[ZONE_FAR + 1] flicker = 0;
    uint[ZONE_FAR + 1] tracked;
    double moved = 0;
    uint skipped;
}

struct Frame {
    uint width;
    uint height;
    double halfTall;
    double halfWide;
}

Frame frameOf(ref const LocalWorld world, uint width, uint height) {
    double halfTall = tan(HALF_VERTICAL_FOV.value) * world.view.fieldTangentScale.value;
    return Frame(width, height, halfTall, halfTall * width / height);
}

Maybe!double sampledLuminance(const(ubyte)[] pixels, Frame frame, double column, double row) {
    double x = column - 0.5;
    double y = row - 0.5;
    if (!(x >= 0) || !(y >= 0) || !(x < frame.width - 1) || !(y < frame.height - 1)) {
        return Maybe!double.init;
    } else {
        size_t left = cast(size_t) x;
        size_t top = cast(size_t) y;
        double across = x - left;
        double down = y - top;
        double upper = luminanceAt(pixels, top * frame.width + left) * (1 - across) + luminanceAt(pixels, top * frame.width + left + 1) * across;
        double lower = luminanceAt(pixels, (top + 1) * frame.width + left) * (1 - across) + luminanceAt(pixels, (top + 1) * frame.width + left + 1) * across;
        return Maybe!double.of(upper * (1 - down) + lower * down);
    }
}

void zonesOf(ref const LocalWorld world, uint width, uint height, double switchAt, ubyte[] zones) {
    const(WorldShell)* shell = &world.graph.structures.blueprint.shell;
    Motion!double eyeToAnchor = eyeToAnchorOf(world);
    Vec4!double eye = eyeToAnchor * Vec4!double.origin();
    double halfTall = tan(HALF_VERTICAL_FOV.value) * world.view.fieldTangentScale.value;
    double halfWide = halfTall * width / height;
    foreach (row; 0 .. height) {
        double rising = (1 - (row + 0.5) / height * 2) * halfTall;
        foreach (column; 0 .. width) {
            double across = ((column + 0.5) / width * 2 - 1) * halfWide;
            double length = sqrt(across * across + rising * rising + 1);
            Vec4!double local;
            local.c[0] = across / length;
            local.c[1] = rising / length;
            local.c[2] = -1 / length;
            local.c[3] = 0;
            Maybe!(Vec4!double) hit = shellHit(*shell, eye, eyeToAnchor * local);
            ubyte zone = ZONE_NONE;
            if (hit.exists && row >= SEAM_LEAST_ROW * height && row < MOST_ROW * height) {
                Vec4!double at = hit.value;
                double apart = acosh(-(eye.c[0] * at.c[0] + eye.c[1] * at.c[1] + eye.c[2] * at.c[2] - eye.c[3] * at.c[3]));
                if (apart < switchAt) {
                    zone = ZONE_VOXELS;
                } else if (apart - (shell.radius - shell.innermost()) > switchAt + HALVING || (apart > switchAt + HALVING && apart < switchAt + HALVING + SEAM_BAND)) {
                    zone = ZONE_FAR;
                }
            }
            zones[cast(size_t) row * width + column] = zone;
        }
    }
}

void unzonedOf(uint width, uint height, ubyte[] zones) {
    foreach (row; 0 .. height) {
        foreach (column; 0 .. width) {
            ubyte zone = ZONE_NONE;
            if (row >= SEAM_LEAST_ROW * height && row < MOST_ROW * height) {
                zone = ZONE_VOXELS;
            }
            zones[cast(size_t) row * width + column] = zone;
        }
    }
}

void addShimmer(ref Shimmer shimmer, const(ubyte)[] zones, Frame frame, const(ubyte)[] before, const(ubyte)[] after, Motion!double afterToBefore) {
    double moved = acosh(higherOf((afterToBefore * Vec4!double.origin()).c[3], 1.0));
    shimmer.moved = higherOf(shimmer.moved, moved);
    foreach (row; 0 .. frame.height) {
        double rising = (1 - (row + 0.5) / frame.height * 2) * frame.halfTall;
        foreach (column; 0 .. frame.width) {
            size_t pixel = cast(size_t) row * frame.width + column;
            ubyte zone = zones[pixel];
            if (zone != ZONE_NONE) {
                double across = ((column + 0.5) / frame.width * 2 - 1) * frame.halfWide;
                Vec4!double local;
                local.c[0] = across;
                local.c[1] = rising;
                local.c[2] = -1;
                local.c[3] = 0;
                Vec4!double seen = afterToBefore * local;
                Maybe!double previous;
                if (seen.c[2] < 0) {
                    double columnBefore = (seen.c[0] / -seen.c[2] / frame.halfWide + 1) / 2 * frame.width;
                    double rowBefore = (1 - seen.c[1] / -seen.c[2] / frame.halfTall) / 2 * frame.height;
                    previous = sampledLuminance(before, frame, columnBefore, rowBefore);
                }
                if (previous.exists) {
                    double now = luminanceAt(after, pixel);
                    double change = now - previous.value;
                    if (change < 0) {
                        change = -change;
                    }
                    double raw = now - luminanceAt(before, pixel);
                    if (raw < 0) {
                        raw = -raw;
                    }
                    shimmer.change[zone] += lowerOf(change, raw);
                    shimmer.raw[zone] += raw;
                    shimmer.pixels[zone] += 1;
                }
            }
        }
    }
}

Maybe!double seenThrough(const(ubyte)[] pixels, Frame frame, Motion!double toThen, double across, double rising) {
    Vec4!double local;
    local.c[0] = across;
    local.c[1] = rising;
    local.c[2] = -1;
    local.c[3] = 0;
    Vec4!double seen = toThen * local;
    if (seen.c[2] < 0) {
        double column = (seen.c[0] / -seen.c[2] / frame.halfWide + 1) / 2 * frame.width;
        double row = (1 - seen.c[1] / -seen.c[2] / frame.halfTall) / 2 * frame.height;
        return sampledLuminance(pixels, frame, column, row);
    } else {
        return Maybe!double.init;
    }
}

void addFlicker(ref Shimmer shimmer, const(ubyte)[] zones, Frame frame, const(ubyte)[] older, const(ubyte)[] before, const(ubyte)[] after, Motion!double toOlder, Motion!double toBefore) {
    foreach (row; 0 .. frame.height) {
        double rising = (1 - (row + 0.5) / frame.height * 2) * frame.halfTall;
        foreach (column; 0 .. frame.width) {
            size_t pixel = cast(size_t) row * frame.width + column;
            ubyte zone = zones[pixel];
            if (zone != ZONE_NONE) {
                double across = ((column + 0.5) / frame.width * 2 - 1) * frame.halfWide;
                Maybe!double previous = seenThrough(before, frame, toBefore, across, rising);
                Maybe!double earlier = seenThrough(older, frame, toOlder, across, rising);
                if (previous.exists && earlier.exists) {
                    double now = luminanceAt(after, pixel);
                    double tracked = now - 2 * previous.value + earlier.value;
                    if (tracked < 0) {
                        tracked = -tracked;
                    }
                    double still = now - 2 * luminanceAt(before, pixel) + luminanceAt(older, pixel);
                    if (still < 0) {
                        still = -still;
                    }
                    shimmer.flicker[zone] += lowerOf(tracked, still);
                    shimmer.tracked[zone] += 1;
                }
            }
        }
    }
}

Motion!double eyeInNodeOf(ref const LocalWorld world) {
    Motion!float camera = world.cameraInNearbyFrame() * Motion!float.shift(CAMERA_FORWARD.scaled(-world.view.eyeBack.value));
    Motion!double toNearby = world.cachedNodes[world.cameraNearbyIndex().value].transform.as!double();
    return toNearby.inverse() * camera.as!double();
}

Motion!double eyeToAnchorOf(ref const LocalWorld world) {
    Motion!double toAnchor = world.graph.ownView.anchorMotionOf(world.graph.slotOf(world.cameraPosition.node).value);
    return toAnchor * eyeInNodeOf(world);
}

Decided regionAt(ref const WorldShell shell, Vec4!double eye, ref const Motion!double eyeToAnchor, double across, double rising, double footprint) {
    double length = sqrt(across * across + rising * rising + 1);
    Vec4!double local;
    local.c[0] = across / length;
    local.c[1] = rising / length;
    local.c[2] = -1 / length;
    local.c[3] = 0;
    Maybe!(Vec4!double) hit = shellHit(shell, eye, eyeToAnchor * local);
    if (!hit.exists) {
        return Decided(0, false);
    } else {
        Vec4!double at = hit.value;
        double size = sqrt(at.c[0] * at.c[0] + at.c[1] * at.c[1] + at.c[2] * at.c[2]);
        RegionOdds odds = shell.oddsAt(at.c[0] / size, at.c[1] / size, at.c[2] / size, footprint);
        double apart = acosh(-(eye.c[0] * at.c[0] + eye.c[1] * at.c[1] + eye.c[2] * at.c[2] - eye.c[3] * at.c[3]));
        double[3] toward = [at.c[0] / size, at.c[1] / size, at.c[2] / size];
        if (odds.share > DECISIVE_SHARE) {
            return Decided(odds.first, true, apart, toward);
        } else if (odds.share < 1 - DECISIVE_SHARE) {
            return Decided(odds.second, true, apart, toward);
        } else {
            return Decided(0, false, apart, toward);
        }
    }
}

double colorApart(FarColor a, FarColor b) {
    double red = a.red - b.red;
    double green = a.green - b.green;
    double blue = a.blue - b.blue;
    double size = sqrt(a.red * a.red + a.green * a.green + a.blue * a.blue) + sqrt(b.red * b.red + b.green * b.green + b.blue * b.blue);
    return 2 * sqrt(red * red + green * green + blue * blue) / size;
}

bool isChanged(const(ubyte)[] pixels, size_t first, size_t second) {
    int largest = 0;
    foreach (channel; 0 .. COMPARED_CHANNELS) {
        largest = higherOf(largest, channelDelta(pixels[first * PIXEL_BYTES + channel], pixels[second * PIXEL_BYTES + channel]));
    }
    return largest > CHANGE_THRESHOLD;
}

FarMatch farMatch(ref const LocalWorld world, ref const ShellColors colors, const(ubyte)[] pixels, uint width, uint height, double switchAt) {
    const(WorldShell)* shell = &world.graph.structures.blueprint.shell;
    Motion!double eyeToAnchor = eyeToAnchorOf(world);
    Vec4!double eye = eyeToAnchor * Vec4!double.origin();
    double halfTall = tan(HALF_VERTICAL_FOV.value) * world.view.fieldTangentScale.value;
    double halfWide = halfTall * width / height;
    double footprint = 2 * halfTall / height;
    FarMatch made;
    uint firstRow = cast(uint)(LEAST_ROW * height);
    uint lastRow = cast(uint)(MOST_ROW * height);
    uint firstColumn = cast(uint)(LEAST_COLUMN * width);
    uint lastColumn = cast(uint)(MOST_COLUMN * width);
    for (uint row = firstRow; row < lastRow; row += SAMPLE_ROWS) {
        double rising = (1 - (row + 0.5) / height * 2) * halfTall;
        for (uint column = firstColumn; column + PAIR_GAP < lastColumn; column += 1) {
            Decided left = regionAt(*shell, eye, eyeToAnchor, ((column + 0.5) / width * 2 - 1) * halfWide, rising, footprint);
            Decided right = regionAt(*shell, eye, eyeToAnchor, ((column + PAIR_GAP + 0.5) / width * 2 - 1) * halfWide, rising, footprint);
            if (left.isDecisive && right.isDecisive && left.apart > switchAt + EVEN_HALVINGS * HALVING && right.apart > switchAt + EVEN_HALVINGS * HALVING) {
                bool changed = isChanged(pixels, cast(size_t) row * width + column, cast(size_t) row * width + column + PAIR_GAP);
                if (left.region == right.region) {
                    made.flats += 1;
                    if (!changed) {
                        made.flatsSeen += 1;
                    }
                } else if (colorApart(colors.colors[left.region], colors.colors[right.region]) > DISTINCT_REGIONS) {
                    made.edges += 1;
                    if (changed) {
                        made.edgesSeen += 1;
                    }
                }
            }
        }
    }
    return made;
}
