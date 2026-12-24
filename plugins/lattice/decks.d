module plugins.lattice.decks;

import core.stdc.math : asinh, fabs;
import contract.site : Box;
import plugins.lattice.boulders : eachRun;
import plugins.lattice.room : Room, roomOf;
import plugins.turtle.lorentz : applied, inverted, minkowski, pointAt;
import plugins.turtle.turtle : Drawing, Turtle, higherOf;
import plugins.turtle.vectors : Vec, crossed, dot, length, normalized, rejected;

enum double[4] HERE = [0, 0, 0, 1];
enum double DECK_CORE = 1.5;
enum double LAMP_RADIUS = 1.5;
enum double MOST_SHARE_RATE = 2;

struct Grid {
    Room room;
    double[Room.centres.length + 1] lines;
    double widest = 0;

    static Grid of(Turtle chunk) {
        Grid grid;
        grid.room = roomOf(chunk);
        grid.lines[0] = chunk.gridKlein(0);
        foreach (cell; 0 .. grid.room.across) {
            grid.lines[cell + 1] = chunk.gridKlein(cell + 1);
            grid.widest = higherOf(grid.widest, grid.lines[cell + 1] - grid.lines[cell]);
        }
        return grid;
    }

    double longestSideAt(int x, int y, int z) const {
        return widest / (1 - lines[x + 1] * lines[x + 1] - lines[y + 1] * lines[y + 1] - lines[z + 1] * lines[z + 1]);
    }

    double[4] centreOf(int x, int y, int z) const {
        return pointAt(room.centres[x], room.centres[y], room.centres[z]);
    }
}

Vec spaceOf(double[4] point) {
    return Vec(point[0], point[1], point[2]);
}

struct Foot {
    double[4] ground;
    double level = 0;
    Vec up;

    static Foot of(Drawing pen) {
        double[16] fromPen = inverted(pen.pen.frame);
        Foot foot = Foot(applied(fromPen, pen.pen.ground));
        foot.level = foot.heightAt(HERE);
        foot.up = spaceOf(foot.ground).normalized;
        return foot;
    }

    double heightAt(double[4] point) const {
        return asinh(minkowski(ground, point));
    }

    double aboveAt(double[4] point) const {
        return heightAt(point) - level;
    }

    double steepest() const {
        return 1;
    }

    double awayAt(double[4] point) const {
        return spaceOf(point).rejected(up).length;
    }

    Vec towards(double[4] point) const {
        return spaceOf(point).rejected(up).normalized;
    }
}

struct Path {
    Foot foot;
    Vec ahead;
    Vec across;
    double[4] back;
    double climb = 0;

    static Path of(Turtle chunk) {
        Drawing pen = chunk.openPen();
        Drawing beyond = pen.forward(chunk.edgeCells());
        double[16] fromPen = inverted(pen.pen.frame);
        double[16] fromBeyond = inverted(beyond.pen.frame);
        double[4] start = pen.pen.frame[12 .. 16];
        double[4] end = beyond.pen.frame[12 .. 16];
        end = applied(fromPen, end);
        Foot far = Foot.of(beyond);
        Vec home = far.towards(applied(fromBeyond, start));
        Path path;
        path.foot = Foot.of(pen);
        path.ahead = path.foot.towards(end);
        path.across = path.ahead.crossed(path.foot.up);
        path.back = applied(fromPen, applied(beyond.pen.frame, [home.x, home.y, home.z, 0]));
        path.climb = path.foot.aboveAt(end);
        return path;
    }

    double asideAt(double[4] point) const {
        return fabs(across.dot(spaceOf(point)));
    }

    double shareAt(double[4] point) const {
        double gone = ahead.dot(spaceOf(point));
        return gone / (gone + minkowski(back, point));
    }

    double aboveAt(double[4] point) const {
        return foot.aboveAt(point) - shareAt(point) * climb;
    }

    double steepest() const {
        return 1 + MOST_SHARE_RATE * fabs(climb);
    }
}

bool isInLayer(Surface)(ref const Grid grid, ref const Surface surface, double[4] point, int x, int y, int z) {
    double off = fabs(surface.aboveAt(point));
    return off <= 1.5 * surface.steepest() * grid.longestSideAt(x, y, z) && off <= halfThicknessAt(grid, surface, x, y, z);
}

double halfThicknessAt(Surface)(ref const Grid grid, ref const Surface surface, int x, int y, int z) {
    const(Room)* room = &grid.room;
    double alongX = surface.aboveAt(pointAt(grid.lines[x + 1], room.centres[y], room.centres[z])) - surface.aboveAt(pointAt(grid.lines[x], room.centres[y], room.centres[z]));
    double alongY = surface.aboveAt(pointAt(room.centres[x], grid.lines[y + 1], room.centres[z])) - surface.aboveAt(pointAt(room.centres[x], grid.lines[y], room.centres[z]));
    double alongZ = surface.aboveAt(pointAt(room.centres[x], room.centres[y], grid.lines[z + 1])) - surface.aboveAt(pointAt(room.centres[x], room.centres[y], grid.lines[z]));
    return (fabs(alongX) + fabs(alongY) + fabs(alongZ)) / 2;
}

void eachDeckRun(alias lay)(Turtle chunk, ref const Grid grid, double width, int from) {
    Path path = Path.of(chunk);
    double cell = grid.room.cell;
    bool isDeck(int x, int y, int z) {
        double[4] point = grid.centreOf(x, y, z);
        if (z < from || path.asideAt(point) >= width / 2 * cell || path.foot.awayAt(point) < DECK_CORE * cell) {
            return false;
        } else {
            return path.shareAt(point) > 0 && isInLayer(grid, path, point, x, y, z);
        }
    }
    eachRun!(isDeck, lay)(grid.room);
}

void eachLandingRun(alias lay)(Turtle chunk, ref const Grid grid, double radius) {
    Foot foot = Foot.of(chunk.openPen());
    bool isLanding(int x, int y, int z) {
        double[4] point = grid.centreOf(x, y, z);
        return foot.awayAt(point) < radius * grid.room.cell && isInLayer(grid, foot, point, x, y, z);
    }
    eachRun!(isLanding, lay)(grid.room);
}

void eachLampRun(alias lay)(Turtle chunk, ref const Grid grid) {
    Foot foot = Foot.of(chunk.openPen());
    bool isLamp(int x, int y, int z) {
        double[4] point = grid.centreOf(x, y, z);
        if (foot.awayAt(point) >= LAMP_RADIUS * grid.room.cell) {
            return false;
        } else {
            double half = halfThicknessAt(grid, foot, x, y, z);
            double below = -foot.aboveAt(point);
            return below > half && below <= 3 * half;
        }
    }
    eachRun!(isLamp, lay)(grid.room);
}
