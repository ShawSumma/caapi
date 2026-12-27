module plugins.turtle.vectors;

import core.stdc.math : floor, sqrt;
import plugins.turtle.turtle : MIX, UNIT_SHIFT, UNIT_STEPS, mixedHash = mixed, smoothed;

enum ulong LATTICE_X = MIX;
enum ulong LATTICE_Y = MIX * MIX;
enum ulong LATTICE_Z = MIX * MIX * MIX;

struct Vec {
    double x = 0;
    double y = 0;
    double z = 0;
}

pragma(inline, true) Vec plus(Vec a, Vec b) {
    return Vec(a.x + b.x, a.y + b.y, a.z + b.z);
}

pragma(inline, true) Vec minus(Vec a, Vec b) {
    return Vec(a.x - b.x, a.y - b.y, a.z - b.z);
}

pragma(inline, true) Vec scaled(Vec a, double k) {
    return Vec(a.x * k, a.y * k, a.z * k);
}

pragma(inline, true) double dot(Vec a, Vec b) {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

pragma(inline, true) Vec crossed(Vec a, Vec b) {
    return Vec(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);
}

pragma(inline, true) double squared(Vec a) {
    return a.dot(a);
}

pragma(inline, true) double length(Vec a) {
    return sqrt(a.squared);
}

pragma(inline, true) Vec normalized(Vec a) {
    return a.scaled(1 / a.length);
}

pragma(inline, true) Vec rejected(Vec a, Vec unit) {
    return a.minus(unit.scaled(a.dot(unit)));
}

pragma(inline, true) Vec mixed(Vec a, Vec b, double share) {
    return a.scaled(1 - share).plus(b.scaled(share));
}

pragma(inline, true) Vec combined(Vec a, Vec b, Vec c, Vec weights) {
    return a.scaled(weights.x).plus(b.scaled(weights.y)).plus(c.scaled(weights.z));
}

ulong latticeHash(ulong seed, long x, long y, long z) {
    return mixedHash(seed ^ (x * LATTICE_X) ^ (y * LATTICE_Y) ^ (z * LATTICE_Z), seed);
}

double noiseAt(ulong seed, Vec at, double scale) {
    Vec cell = at.scaled(1 / scale);
    double fx = floor(cell.x);
    double fy = floor(cell.y);
    double fz = floor(cell.z);
    long ix = cast(long) fx;
    long iy = cast(long) fy;
    long iz = cast(long) fz;
    double sx = smoothed(cell.x - fx);
    double sy = smoothed(cell.y - fy);
    double sz = smoothed(cell.z - fz);
    double total = 0;
    foreach (corner; 0 .. 8) {
        long dx = corner & 1;
        long dy = (corner >> 1) & 1;
        long dz = (corner >> 2) & 1;
        double weight = weightOf(sx, dx) * weightOf(sy, dy) * weightOf(sz, dz);
        total += weight * ((latticeHash(seed, ix + dx, iy + dy, iz + dz) >> UNIT_SHIFT) / cast(double) UNIT_STEPS);
    }
    return total;
}

double weightOf(double share, long side) {
    if (side == 0) {
        return 1 - share;
    } else {
        return share;
    }
}
