module plugins.connector.dress;

import core.stdc.math : cos, fabs, floor, fmod, sin, sqrt;
import contract.material : Material;
import contract.site : Rhythm, Span;
import plugins.connector.settings : DOOR, DOOR_TOP, HALF_WIDTH, Palette;
import plugins.turtle.turtle : FULL_TURN, GOLDEN_ANGLE, HALF_TURN, RADIANS_PER_DEGREE, Rows, STORY, TURN_TREADS, Turtle, boxOf, discRows, floorMod, higherOf, lowerOf, ringRows, wedgeRows;

enum int TRUNK_HALF = HALF_WIDTH + 1;
enum Span TRUNK_COLUMN = Span(-TRUNK_HALF - 1, TRUNK_HALF);
enum double TRUNK_RADIUS = 5.5;
enum double FURROW_DEPTH = 1;
enum int FURROW_EVERY = 9;
enum int FURROW_SPAN = 6;
immutable uint[5] FURROWS = [1, 6, 11, 15, 20];
enum int BOUGH_FIRST = 12;
enum int BOUGH_EVERY = 6;
enum double BOUGH_OUT = 4.5;
enum int BOUGH_STEPS = 4;
enum double BOUGH_RADIUS = 1.6;
enum double BOUGH_TIP = 1.1;
enum double BOUGH_WANDER = 9;
enum int TWIG_LEAVES = 3;
enum int TWIG_TALL = 2;
enum int TIP_LEAVES = 4;
enum int TIP_TALL = 3;
enum int CROWN_LEAST = 14;
enum int CROWN_DEPTH = 7;
enum int CROWN_RADIUS = 9;
enum int CROWN_TALL = 6;
enum uint CROWN_LOBES = 6;
enum double LOBE_OUT = 6;
enum int LOBE_DEPTH = 9;
enum double LOBE_SWAY = 3;
enum int LOBE_LEAST = 4;
enum uint LOBE_CHOICES = 2;
enum int LOBE_TALL = 3;
enum uint ROOT_COUNT = 6;
enum int ROOT_HEIGHT = 3;
enum double ROOT_OUT = 5;
enum double ROOT_STEP = 1.2;
enum int ROOT_STEPS = 3;
enum double ROOT_RADIUS = 1.9;
enum double ROOT_TAPER = 0.4;
enum double ROOT_WANDER = 30;
enum double ROOT_DOOR_CLEAR = 45;
enum Span LAMP_WIDE = Span(-1, 0);
enum int LAMP_EVERY = 2 * STORY;

enum End : ubyte {
    lower,
    upper,
}

struct Half {
    Span z;
    int floor;
    End end;
}

Rhythm band(Half half, int row, int span) {
    final switch (half.end) {
        case End.lower:
            return Rhythm(STORY, floorMod(half.floor + row, STORY), span);
        case End.upper:
            return Rhythm(STORY, floorMod(half.floor - row - span + 1, STORY), span);
    }
}

Span roomsOf(Half half) {
    final switch (half.end) {
        case End.lower:
            return Span(half.z.low + 1, half.z.high);
        case End.upper:
            return Span(half.z.low, half.z.high - 1);
    }
}

int lengthOf(Half half) {
    return half.z.high - half.z.low;
}

Span levels(Half half, int from, int to) {
    final switch (half.end) {
        case End.lower:
            return Span(higherOf(half.z.low, half.floor + from), lowerOf(half.z.high, half.floor + to));
        case End.upper:
            return Span(higherOf(half.z.low, half.floor - to), lowerOf(half.z.high, half.floor - from));
    }
}

struct Aside {
    double x = 0;
    double y = 0;
}

Aside asideAt(double around, double reach) {
    double angle = around * RADIANS_PER_DEGREE;
    return Aside(reach * cos(angle), reach * sin(angle));
}

void disc(Turtle tower, Material material, Half half, Aside centre, double radius, int from, int to) {
    Span z = levels(half, from, to);
    if (z.low <= z.high) {
        Rows rows = discRows(tower.column(), centre.x, centre.y, radius);
        tower.fillRows(material, rows, z);
    }
}

int widthAt(int radius, int tall, int above) {
    double share = above / (tall + 0.5);
    return cast(int) floor(radius * sqrt(1 - share * share) + 0.5);
}

void blob(Turtle tower, Material material, Half half, Aside centre, int middle, int radius, int tall) {
    int from = -tall;
    while (from <= tall) {
        int wide = widthAt(radius, tall, from);
        int to = from;
        while (to < tall && widthAt(radius, tall, to + 1) == wide) {
            to += 1;
        }
        if (wide > 0) {
            disc(tower, material, half, centre, wide, middle + from, middle + to);
        }
        from = to + 1;
    }
}

void trunk(Turtle tower, Material bark, Half half, Material knot) {
    Rows body = ringRows(TRUNK_COLUMN, 0, TRUNK_RADIUS);
    tower.paintRows(bark, body, half.z);
    Rows[TURN_TREADS] wedges = wedgeRows(TRUNK_COLUMN, TRUNK_RADIUS - FURROW_DEPTH, TRUNK_RADIUS);
    foreach (index, wedge; FURROWS) {
        tower.paintRows(knot, wedges[wedge], half.z, Rhythm(FURROW_EVERY, floorMod(half.floor + 5 * cast(int) index, FURROW_EVERY), FURROW_SPAN));
    }
}

void roots(Turtle tower, Material bark, Half half) {
    double first = tower.rollUnit() * FULL_TURN;
    foreach (root; 0 .. ROOT_COUNT) {
        double around = first + root * FULL_TURN / ROOT_COUNT + (tower.rollUnit() - 0.5) * ROOT_WANDER;
        if (!isRootAtDoor(half, around)) {
            foreach (step; 0 .. ROOT_STEPS) {
                disc(tower, bark, half, asideAt(around, ROOT_OUT + step * ROOT_STEP), ROOT_RADIUS - step * ROOT_TAPER, 0, ROOT_HEIGHT - step);
            }
        }
    }
}

bool isRootAtDoor(Half half, double around) {
    double apart = fmod(fabs(around - HALF_TURN), FULL_TURN);
    if (apart > HALF_TURN) {
        apart = FULL_TURN - apart;
    }
    return half.end == End.lower && apart < ROOT_DOOR_CLEAR;
}

void bough(Turtle tower, Palette palette, Half half, double around, int away) {
    foreach (step; 0 .. BOUGH_STEPS) {
        double radius = BOUGH_RADIUS;
        if (step >= BOUGH_STEPS / 2) {
            radius = BOUGH_TIP;
        }
        disc(tower, palette.wall, half, asideAt(around + step * BOUGH_WANDER, BOUGH_OUT + step), radius, away + step, away + step + 1);
    }
    blob(tower, palette.trim, half, asideAt(around + BOUGH_WANDER, BOUGH_OUT + BOUGH_STEPS / 2), away + BOUGH_STEPS / 2 + 1, TWIG_LEAVES, TWIG_TALL);
    blob(tower, palette.trim, half, asideAt(around + BOUGH_STEPS * BOUGH_WANDER, BOUGH_OUT + BOUGH_STEPS), away + BOUGH_STEPS + 1, TIP_LEAVES, TIP_TALL);
}

void boughs(Turtle tower, Palette palette, Half half) {
    int length = lengthOf(half);
    double around = tower.rollUnit() * FULL_TURN;
    int away = BOUGH_FIRST;
    while (away + CROWN_DEPTH < length) {
        bough(tower, palette, half, around, away);
        around += GOLDEN_ANGLE;
        away += BOUGH_EVERY;
    }
}

void crown(Turtle tower, Material leaves, Half half) {
    int length = lengthOf(half);
    if (length >= CROWN_LEAST) {
        blob(tower, leaves, half, Aside.init, length - CROWN_DEPTH, CROWN_RADIUS, CROWN_TALL);
        double first = tower.rollUnit() * FULL_TURN;
        foreach (lobe; 0 .. CROWN_LOBES) {
            double around = first + lobe * FULL_TURN / CROWN_LOBES;
            int sway = cast(int) floor((tower.rollUnit() - 0.5) * 2 * LOBE_SWAY);
            int radius = LOBE_LEAST + cast(int) tower.pick(LOBE_CHOICES);
            blob(tower, leaves, half, asideAt(around, LOBE_OUT), length - LOBE_DEPTH + sway, radius, LOBE_TALL);
        }
    }
}

void lampsInside(Turtle tower, Half half, Material light) {
    Rhythm rows = Rhythm(LAMP_EVERY, floorMod(half.floor + LAMP_EVERY / 2, LAMP_EVERY), 1);
    tower.paint(light, boxOf(LAMP_WIDE, Span(-HALF_WIDTH, -HALF_WIDTH), roomsOf(half)), rows);
    tower.paint(light, boxOf(LAMP_WIDE, Span(HALF_WIDTH - 1, HALF_WIDTH - 1), roomsOf(half)), rows);
}

void lamp(Turtle tower, Half half, Material light) {
    if (half.end == End.lower) {
        int over = half.floor + DOOR_TOP + 1;
        tower.paint(light,boxOf(Span(-TRUNK_HALF, -TRUNK_HALF), DOOR, Span(over, over)));
    }
}
