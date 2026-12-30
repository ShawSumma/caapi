module plugins.turtle.patch;

import core.stdc.math : acosh, asinh, atan2, atanh, fabs, sqrt;
import common.worldgen.site : SitePart;
import plugins.turtle.turtle : DEGREES_PER_RADIAN, Drawing, FACE_CORNERS, QUARTER_TURN, TIME_COLUMN, Turtle, clamped, higherOf, lorentzOf, roll, smoothed;

enum double LEAST_SLOPE = 1e-6;
enum size_t RIGHT_COLUMN = 0;
enum size_t UP_COLUMN = 4;
enum size_t AHEAD_COLUMN = 8;
enum uint MARCHED = 4;

struct Patch {
    double vertex = 0;
    double ahead = 0;
    double behind = 0;
    double face = 0;

    double at(double across, double along) const {
        double shareAcross = smoothed(across);
        double shareAlong = smoothed(along);
        double near = vertex + (ahead - vertex) * shareAcross;
        double far = behind + (face - behind) * shareAcross;
        return near + (far - near) * shareAlong;
    }

    double atCell(double x, double y, int cells) const {
        return at(x / cells, y / cells);
    }

    uint choiceAt(double x, double y, int cells, uint count) const {
        return cast(uint) clamped((atCell(x, y, cells) + 1) / 2 * count, 0.0, count - 0.5);
    }

    double linesAway(int x, int y, int cells) const {
        double middle = atCell(x + 0.5, y + 0.5, cells);
        double overX = atCell(x + 1, y + 0.5, cells) - atCell(x, y + 0.5, cells);
        double overY = atCell(x + 0.5, y + 1, cells) - atCell(x + 0.5, y, cells);
        return fabs(middle) / higherOf(sqrt(overX * overX + overY * overY), LEAST_SLOPE);
    }
}

double signedUnit(ulong hash, ulong salt) {
    return 2 * roll(hash, salt) - 1;
}

Patch patchOf(ref const Turtle[FACE_CORNERS] corners, uint index, ulong salt) {
    Turtle corner = corners[index];
    Turtle previous = corners[(index + FACE_CORNERS - 1) % FACE_CORNERS];
    return Patch(signedUnit(corner.probeHash(SitePart.vertex), salt), signedUnit(corner.probeHash(SitePart.edge), salt), signedUnit(previous.probeHash(SitePart.edge), salt), signedUnit(corner.probeHash(SitePart.face), salt));
}

enum int MOST_CHARTED = 32;

struct Chart {
    double[MOST_CHARTED] klein = 0;
    double middle = 0;
    double cell = 0;
    int cells;

    static Chart of(Turtle tower) {
        Chart made;
        made.cells = tower.edgeCells() / 2;
        made.middle = tower.gridKlein(made.cells);
        made.cell = tower.edgeLength() / tower.edgeCells();
        foreach (index; 0 .. made.cells) {
            made.klein[index] = tower.gridKlein(index + 0.5);
        }
        return made;
    }

    double fromMiddle(int x, int y) const {
        double across = klein[x];
        double along = klein[y];
        double here = 1 - across * across - along * along;
        double there = 1 - 2 * middle * middle;
        return acosh(higherOf(1.0, (1 - middle * (across + along)) / sqrt(here * there))) / cell;
    }
}

struct Lifter {
    Drawing pen;
    double cell;

    static Lifter over(Turtle corner) {
        return Lifter(corner.openPen(), corner.edgeLength() / corner.edgeCells());
    }

    Drawing lifted(double x, double y, double height) const {
        double across = pen.api.gridKlein(pen.api, x);
        double along = pen.api.gridKlein(pen.api, y);
        double away = atanh(sqrt(across * across + along * along)) / cell;
        return pen.turn(atan2(along, across) * DEGREES_PER_RADIAN, 0).forward(away).lift(QUARTER_TURN).forward(height);
    }

    Drawing leveled(double x, double y, double height) const {
        return lifted(x, y, height).lift(-QUARTER_TURN);
    }
}

struct Aimed {
    Drawing pen;
    double cells;
}

Aimed aimedAt(Drawing from, Drawing to, double cell) {
    double right = lorentzOf(from, RIGHT_COLUMN, to, TIME_COLUMN);
    double up = lorentzOf(from, UP_COLUMN, to, TIME_COLUMN);
    double ahead = lorentzOf(from, AHEAD_COLUMN, to, TIME_COLUMN);
    double level = sqrt(right * right + ahead * ahead);
    double length = asinh(sqrt(level * level + up * up)) / cell;
    return Aimed(from.turn(atan2(right, ahead) * DEGREES_PER_RADIAN, atan2(up, level) * DEGREES_PER_RADIAN), length);
}

struct Crossing {
    double x = 0;
    double y = 0;
}

struct Crossings {
    Crossing[4] items;
    uint count;

    void add(Crossing found) {
        items[count] = found;
        count += 1;
    }
}

void addCrossing(ref Crossings found, double fromX, double fromY, double from, double toX, double toY, double to) {
    if ((from < 0) != (to < 0)) {
        double share = from / (from - to);
        found.add(Crossing(fromX + (toX - fromX) * share, fromY + (toY - fromY) * share));
    }
}

void eachContour(alias visit)(ref const Patch patch, double level, int cells) {
    double step = cast(double) cells / MARCHED;
    foreach (column; 0 .. MARCHED) {
        foreach (row; 0 .. MARCHED) {
            double x = column * step;
            double y = row * step;
            double near = patch.atCell(x, y, cells) - level;
            double nearRight = patch.atCell(x + step, y, cells) - level;
            double farRight = patch.atCell(x + step, y + step, cells) - level;
            double far = patch.atCell(x, y + step, cells) - level;
            Crossings found;
            addCrossing(found, x, y, near, x + step, y, nearRight);
            addCrossing(found, x + step, y, nearRight, x + step, y + step, farRight);
            addCrossing(found, x + step, y + step, farRight, x, y + step, far);
            addCrossing(found, x, y + step, far, x, y, near);
            foreach (pair; 0 .. found.count / 2) {
                visit(found.items[2 * pair], found.items[2 * pair + 1]);
            }
        }
    }
}
