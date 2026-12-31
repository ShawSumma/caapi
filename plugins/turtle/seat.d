module plugins.turtle.seat;

import core.stdc.math : acosh, asinh, atan2, exp, sin, sqrt;
import common.material : Material;
import common.worldgen.site : Limb;
import plugins.turtle.patch : AHEAD_COLUMN, RIGHT_COLUMN;
import plugins.turtle.turtle : DEGREES_PER_RADIAN, Drawing, QUARTER_TURN, RADIANS_PER_DEGREE, TIME_COLUMN, Turtle, higherOf, lorentzOf, lowerOf;

enum double BLOCK_RADIUS = 0.88;
enum double BLOCK_SEATED = 0.8;
enum double WHOLE_THICK = 1.8;

double cellOf(Turtle at) {
    return at.edgeLength() / at.edgeCells();
}

double cellsApart(Drawing one, Drawing other, double cell) {
    return acosh(higherOf(1.0, -lorentzOf(one, TIME_COLUMN, other, TIME_COLUMN))) / cell;
}

Drawing leveled(Drawing pen) {
    double aside = sin(pen.turn(QUARTER_TURN, 0).rise() * RADIANS_PER_DEGREE);
    double over = sin(pen.turn(0, QUARTER_TURN).rise() * RADIANS_PER_DEGREE);
    Drawing righted = pen.roll(-atan2(aside, over) * DEGREES_PER_RADIAN);
    return righted.turn(0, -righted.rise());
}

Drawing raisedTo(Drawing level, double altitude) {
    return level.turn(0, QUARTER_TURN).forward(altitude - level.height());
}

double ringRadius(uint ring, double cell) {
    return acosh(exp((ring + 0.5) * cell)) / cell;
}

uint ringOf(double away, double cell) {
    uint ring = 0;
    while (ringRadius(ring, cell) < away) {
        ring += 1;
    }
    return ring;
}

void levelDisc(Drawing top, Material material, double radius, double thick, double cell) {
    foreach_reverse (ring; 0 .. ringOf(radius, cell) + 1) {
        double wide = lowerOf(radius, ringRadius(ring, cell));
        top.forward(-(ring + thick)).disc(material, thick, wide, wide, Limb.built);
    }
}

struct Seat {
    Drawing level;
    double altitude = 0;

    static Seat facing(Drawing pen) {
        Drawing level = leveled(pen);
        return Seat(level, level.height());
    }

    static Seat upright(Drawing up) {
        return Seat(up.turn(0, -QUARTER_TURN), up.height());
    }

    Drawing spot(double turn, double away, double over) const {
        Drawing lifted = raisedTo(level, altitude + over).turn(0, -QUARTER_TURN);
        Drawing out_ = lifted.turn(turn, 0).forward(away);
        return raisedTo(out_.turn(0, -out_.rise()), altitude + over);
    }

    double turnTo(Drawing other) const {
        return atan2(lorentzOf(level, RIGHT_COLUMN, other, TIME_COLUMN), lorentzOf(level, AHEAD_COLUMN, other, TIME_COLUMN)) * DEGREES_PER_RADIAN;
    }

    void block(Material material, double turn, double away, double over) const {
        spot(turn, away, over + BLOCK_SEATED).limbBuilt(material, 0, BLOCK_RADIUS, BLOCK_RADIUS);
    }
}

Drawing pointedAt(Drawing open, ref const double[4] point, double cell) {
    double level = sqrt(point[0] * point[0] + point[2] * point[2]);
    double length = asinh(sqrt(level * level + point[1] * point[1])) / cell;
    return open.turn(atan2(point[0], point[2]) * DEGREES_PER_RADIAN, atan2(point[1], level) * DEGREES_PER_RADIAN).forward(length);
}
