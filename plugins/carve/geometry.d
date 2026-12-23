module plugins.carve.geometry;

import core.stdc.math : floor, sqrt;
import plugins.turtle.turtle : FACE_CORNERS, Turtle, floorDiv, upright;
import plugins.turtle.vectors : Vec;

enum int QUARTER = 12;
enum int UPPER_COLUMN_EDGES = 3;
enum int UPPER_COLUMN_REACH = UPPER_COLUMN_EDGES * 2 * QUARTER;

struct Space {
    double klein = 0;
    double coshEdge = 0;
    double sinhEdge = 0;
    double apothem = 0;
    double[QUARTER] centers = 0;
    double[2 * QUARTER + 1] sinhs = 0;
}

struct Point {
    double x = 0;
    double y = 0;
    double z = 0;
    double t = 0;
}

struct Folded {
    double x = 0;
    double y = 0;
    double t = 0;
    uint edgeA;
    uint edgeB;
    uint flips;
}

Space spaceOf()(Turtle at) {
    Space made;
    double k = at.gridKlein(QUARTER);
    made.klein = k;
    made.coshEdge = (1 + k * k) / (1 - k * k);
    made.sinhEdge = 2 * k / (1 - k * k);
    foreach (index; 0 .. QUARTER) {
        made.centers[index] = at.gridKlein(index + 0.5);
    }
    foreach (index; 0 .. QUARTER + 1) {
        double near = at.gridKlein(index);
        made.sinhs[index] = near / sqrt(1 - near * near);
    }
    foreach (index; QUARTER + 1 .. 2 * QUARTER + 1) {
        double back = at.gridKlein(2 * QUARTER - index);
        double scale = 1 / sqrt(1 - back * back);
        made.sinhs[index] = made.sinhEdge * scale - made.coshEdge * back * scale;
    }
    made.apothem = signedGrid(made, k / sqrt(1 - 2 * k * k));
    return made;
}

double signedGrid()(ref const Space space, double sinh) {
    if (sinh < 0) {
        return -signedGrid(space, -sinh);
    } else {
        uint last = 2 * QUARTER;
        uint index = 0;
        uint end = last;
        while (index < end) {
            uint middle = (index + end) / 2;
            if (sinh < space.sinhs[middle + 1]) {
                end = middle;
            } else {
                index = middle + 1;
            }
        }
        if (index == last) {
            return last + (sinh - space.sinhs[last]) / (space.sinhs[last] - space.sinhs[last - 1]);
        } else {
            return index + (sinh - space.sinhs[index]) / (space.sinhs[index + 1] - space.sinhs[index]);
        }
    }
}

double kleinGrid()(ref const Space space, double klein) {
    return signedGrid(space, klein / sqrt(1 - klein * klein));
}

Point raised()(ref const Space space, Point p, int sign) {
    return Point(p.x, p.y, p.z * space.coshEdge + sign * p.t * space.sinhEdge, sign * p.z * space.sinhEdge + p.t * space.coshEdge);
}

double kleinOf()(ref const Space space, int index) {
    if (index < 0) {
        return -space.centers[-1 - index];
    } else {
        return space.centers[index];
    }
}

Point columnPointOf()(ref const Space space, int x, int y, int z) {
    int segment = floorDiv(z, 2 * QUARTER);
    int local = z - segment * 2 * QUARTER;
    int level = segment;
    double rise = 0;
    if (local < QUARTER) {
        rise = space.centers[local];
    } else {
        rise = -space.centers[2 * QUARTER - 1 - local];
        level = segment + 1;
    }
    double kx = kleinOf(space, x);
    double ky = kleinOf(space, y);
    double scale = 1 / sqrt(1 - kx * kx - ky * ky - rise * rise);
    Point made = Point(kx * scale, ky * scale, rise * scale, scale);
    while (level > 0) {
        made = raised(space, made, 1);
        level -= 1;
    }
    while (level < 0) {
        made = raised(space, made, -1);
        level += 1;
    }
    return made;
}

Vec columnPlaceOf()(ref const Space space, Point p) {
    Point at = p;
    int level = 0;
    while (at.z < -space.klein * at.t) {
        at = raised(space, at, 1);
        level -= 1;
    }
    return Vec(kleinGrid(space, at.x / at.t), kleinGrid(space, at.y / at.t), level * 2 * QUARTER + kleinGrid(space, at.z / at.t));
}

int layerOf()(ref const Space space, Point p) {
    if (p.z < space.klein * p.t) {
        return cast(int) floor(kleinGrid(space, p.z / p.t));
    } else {
        Point lowered = raised(space, p, -1);
        return 2 * QUARTER + cast(int) floor(kleinGrid(space, lowered.z / lowered.t));
    }
}

Turtle upperColumn()(Turtle corner) {
    return upright(corner).forward(1).right().forward(1).pitchUp();
}

Point fromUpper()(ref const Space space, Point p) {
    Point first = raised(space, Point(p.x, p.z, -p.y, p.t), 1);
    return raised(space, Point(first.z, first.y, -first.x, first.t), 1);
}

Turtle lowerColumn()(Turtle corner) {
    return upright(corner).pitchUp().pitchUp().forward(1).right().forward(1).pitchDown().rollRight();
}

Point fromLower()(ref const Space space, Point p) {
    Point first = raised(space, Point(p.y, -p.z, -p.x, p.t), 1);
    Point second = raised(space, Point(first.z, first.y, -first.x, first.t), 1);
    return Point(second.x, -second.y, -second.z, second.t);
}

double acrossOf()(ref const Space space, double along, double t) {
    return (along - space.klein * t) / sqrt(1 - space.klein * space.klein);
}

Folded foldedOf()(ref const Space space, double x, double y, double t, uint quarter) {
    double k = space.klein;
    double normal = 1 / sqrt(1 - k * k);
    Folded made = Folded(x, y, t, (quarter + FACE_CORNERS - 1) % FACE_CORNERS, quarter);
    uint round = 0;
    while (round < FACE_CORNERS && (acrossOf(space, made.x, made.t) > 0 || acrossOf(space, made.y, made.t) > 0)) {
        double acrossX = acrossOf(space, made.x, made.t);
        if (acrossX > 0) {
            made.x -= 2 * acrossX * normal;
            made.t -= 2 * acrossX * k * normal;
            made.edgeA = (2 * made.edgeB + FACE_CORNERS - made.edgeA) % FACE_CORNERS;
        } else {
            double acrossY = acrossOf(space, made.y, made.t);
            made.y -= 2 * acrossY * normal;
            made.t -= 2 * acrossY * k * normal;
            made.edgeB = (2 * made.edgeA + FACE_CORNERS - made.edgeB) % FACE_CORNERS;
        }
        made.flips += 1;
        round += 1;
    }
    return made;
}
