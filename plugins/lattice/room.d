module plugins.lattice.room;

import core.stdc.math : asinh, atanh, fabs;
import common.worldgen.site : Pen;
import plugins.turtle.lorentz : applied, boostTo, inverted, minkowski, pointAt;
import plugins.turtle.turtle : Drawing, Turtle;
import plugins.turtle.vectors : Vec, normalized;

enum size_t MOST_CELLS_ACROSS = ubyte.max;
enum double SLOPE_STEP = 1e-4;
enum double BOULDER_MARGIN_CELLS = 1;
struct Room {
    double[MOST_CELLS_ACROSS] centers;
    double[MOST_CELLS_ACROSS] slopes;
    int across;
    double reach;
    double cell;
    double edge;
}

struct Rising {
    uint axis;
    int sign;
    double runnerUp = 0;
}

Room roomOf(Turtle chunk) {
    Room room;
    room.across = chunk.edgeCells() / 2;
    foreach (cell; 0 .. room.across) {
        room.centers[cell] = chunk.gridKlein(cell + 0.5);
        room.slopes[cell] = (chunk.gridKlein(cell + 0.5 + SLOPE_STEP) - chunk.gridKlein(cell + 0.5 - SLOPE_STEP)) / (2 * SLOPE_STEP);
    }
    room.edge = chunk.edgeLength();
    room.cell = room.edge / chunk.edgeCells();
    room.reach = atanh(chunk.gridKlein(room.across)) - BOULDER_MARGIN_CELLS * room.cell;
    return room;
}

struct Foot {
    double[4] ground;
    Vec up;

    static Foot of(Drawing pen) {
        double[16] fromPen = inverted(pen.pen.frame);
        Foot foot = Foot(applied(fromPen, pen.pen.ground));
        foot.up = spaceOf(foot.ground).normalized;
        return foot;
    }

    double heightAt(double[4] point) const {
        return asinh(minkowski(ground, point));
    }
}

Vec spaceOf(double[4] point) {
    return Vec(point[0], point[1], point[2]);
}

double[4] groundIn(Turtle chunk) {
    Drawing pen = chunk.openPen();
    double[16] fromPen = inverted(pen.pen.frame);
    return applied(fromPen, pen.pen.ground);
}

double kleinOf(ref const Room room, int cell) {
    if (cell < 0) {
        return -room.centers[-1 - cell];
    } else {
        return room.centers[cell];
    }
}

double slopeOf(ref const Room room, int cell) {
    if (cell < 0) {
        return room.slopes[-1 - cell];
    } else {
        return room.slopes[cell];
    }
}

double[4] cellPointOf(ref const Room room, int[3] cell) {
    return pointAt(kleinOf(room, cell[0]), kleinOf(room, cell[1]), kleinOf(room, cell[2]));
}

Rising risingAt(ref const Room room, double[4] ground, int[3] cell) {
    double[3] center = [kleinOf(room, cell[0]), kleinOf(room, cell[1]), kleinOf(room, cell[2])];
    double[4] point = pointAt(center[0], center[1], center[2]);
    double along = minkowski(ground, point);
    Rising rising = Rising(0, 1);
    double steepest = 0;
    double second = 0;
    foreach (axis; 0 .. 3) {
        double kleinRate = (ground[axis] + along * point[axis] - center[axis] * (ground[3] + along * point[3])) / point[3];
        double change = kleinRate / slopeOf(room, cell[axis]);
        if (axis == 0 || fabs(change) > steepest) {
            second = steepest;
            steepest = fabs(change);
            rising.axis = axis;
            if (change > 0) {
                rising.sign = 1;
            } else {
                rising.sign = -1;
            }
        } else if (fabs(change) > second) {
            second = fabs(change);
        }
    }
    rising.runnerUp = second / steepest;
    return rising;
}

double heightOf(ref const Room room, double[4] ground, int[3] cell) {
    return asinh(minkowski(ground, cellPointOf(room, cell))) / room.cell;
}

double undersideAt(Turtle chunk, Drawing pen, ref const Room room, int[3] cell) {
    Pen there = pen.pen;
    there.frame = boostTo(applied(pen.pen.frame, cellPointOf(room, cell)));
    return -Drawing(chunk.api, there).crust() * chunk.edgeCells();
}
