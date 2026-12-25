module plugins.lattice.decks;

import core.stdc.math : asinh, fabs, sqrt;
import contract.site : Box;
import plugins.lattice.boulders : eachRun;
import plugins.lattice.room : Room, roomOf;
import plugins.turtle.lorentz : applied, inverted, minkowski, pointAt;
import plugins.turtle.turtle : Drawing, Turtle, higherOf, lowerOf;
import plugins.turtle.vectors : Vec, crossed, dot, length, normalized, rejected, squared;

enum double[4] HERE = [0, 0, 0, 1];
enum double DECK_CORE = 1.5;
enum double LAMP_RADIUS = 1.5;
enum double LAMP_DEPTH = 3;
enum double LAYER_SIDES = 1.5;
enum double MOST_SHARE_RATE = 2;
enum int BLOCKS = 3;

struct Block {
    double[4] middle;
    double reach = 0;
    double side = 0;
}

struct Grid {
    Room room;
    double[Room.centers.length + 1] lines;
    double widest = 0;
    int blockCells;

    static Grid of(Turtle chunk) {
        Grid grid;
        grid.room = roomOf(chunk);
        grid.blockCells = (grid.room.across + BLOCKS - 1) / BLOCKS;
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

    double[4] centerOf(int x, int y, int z) const {
        return pointAt(room.centers[x], room.centers[y], room.centers[z]);
    }

    Vec kleinOf(int x, int y, int z) const {
        return Vec(room.centers[x], room.centers[y], room.centers[z]);
    }

    Block blockAt(int[3] place) const {
        double[3] middle;
        double[3] far;
        double spread = 0;
        foreach (axis; 0 .. 3) {
            double low = lines[lowerOf(place[axis] * blockCells, room.across)];
            far[axis] = lines[lowerOf((place[axis] + 1) * blockCells, room.across)];
            middle[axis] = (low + far[axis]) / 2;
            spread += (far[axis] - low) * (far[axis] - low) / 4;
        }
        double stretch = 1 / (1 - far[0] * far[0] - far[1] * far[1] - far[2] * far[2]);
        return Block(pointAt(middle[0], middle[1], middle[2]), sqrt(spread) * stretch, widest * stretch);
    }
}

struct NearBlocks {
    uint bits;
    int blockCells;

    uint rowOf(int y, int z) const {
        return (bits >> ((z / blockCells * BLOCKS + y / blockCells) * BLOCKS)) & ((1u << BLOCKS) - 1);
    }

    bool isAmong(int x, int y, int z) const {
        return (rowOf(y, z) & (1u << (x / blockCells))) != 0;
    }
}

NearBlocks nearBlocks(alias isNear)(ref const Grid grid) {
    NearBlocks made = NearBlocks(0, grid.blockCells);
    foreach (z; 0 .. BLOCKS) {
        foreach (y; 0 .. BLOCKS) {
            foreach (x; 0 .. BLOCKS) {
                Block block = grid.blockAt([x, y, z]);
                if (isNear(block)) {
                    made.bits |= 1u << ((z * BLOCKS + y) * BLOCKS + x);
                }
            }
        }
    }
    return made;
}

Vec spaceOf(double[4] point) {
    return Vec(point[0], point[1], point[2]);
}

bool isWithinReach(double sinhAway, double sinhMost, double reach) {
    return asinh(sinhAway) - reach < asinh(sinhMost);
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

bool isLayerNear(Surface)(ref const Surface surface, ref const Block block, double sides) {
    return fabs(surface.aboveAt(block.middle)) <= surface.steepest() * (block.reach + sides * block.side);
}

bool isInLayer(Surface)(ref const Grid grid, ref const Surface surface, double[4] point, int x, int y, int z) {
    double off = fabs(surface.aboveAt(point));
    return off <= LAYER_SIDES * surface.steepest() * grid.longestSideAt(x, y, z) && off <= halfThicknessAt(grid, surface, x, y, z);
}

double halfThicknessAt(Surface)(ref const Grid grid, ref const Surface surface, int x, int y, int z) {
    const(Room)* room = &grid.room;
    double alongX = surface.aboveAt(pointAt(grid.lines[x + 1], room.centers[y], room.centers[z])) - surface.aboveAt(pointAt(grid.lines[x], room.centers[y], room.centers[z]));
    double alongY = surface.aboveAt(pointAt(room.centers[x], grid.lines[y + 1], room.centers[z])) - surface.aboveAt(pointAt(room.centers[x], grid.lines[y], room.centers[z]));
    double alongZ = surface.aboveAt(pointAt(room.centers[x], room.centers[y], grid.lines[z + 1])) - surface.aboveAt(pointAt(room.centers[x], room.centers[y], grid.lines[z]));
    return (fabs(alongX) + fabs(alongY) + fabs(alongZ)) / 2;
}

void eachNearRun(alias isFilled, alias lay)(ref const Grid grid, NearBlocks near) {
    bool isFilledNear(int x, int y, int z) {
        return near.isAmong(x, y, z) && isFilled(x, y, z);
    }
    bool isBlankRow(int y, int z) {
        return near.rowOf(y, z) == 0;
    }
    eachRun!(isFilledNear, lay, isBlankRow)(grid.room);
}

void eachDeckRun(alias lay)(Turtle chunk, ref const Grid grid, double width, int from) {
    Path path = Path.of(chunk);
    double cell = grid.room.cell;
    double half = width / 2 * cell;
    bool isNear(ref const Block block) {
        return isWithinReach(path.asideAt(block.middle), half, block.reach) && isLayerNear(path, block, LAYER_SIDES);
    }
    bool isDeck(int x, int y, int z) {
        if (z < from || fabs(path.across.dot(grid.kleinOf(x, y, z))) >= half) {
            return false;
        } else {
            double[4] point = grid.centerOf(x, y, z);
            return path.asideAt(point) < half && !(path.foot.awayAt(point) < DECK_CORE * cell) && path.shareAt(point) > 0 && isInLayer(grid, path, point, x, y, z);
        }
    }
    eachNearRun!(isDeck, lay)(grid, nearBlocks!isNear(grid));
}

void eachLandingRun(alias lay)(Turtle chunk, ref const Grid grid, double radius) {
    Foot foot = Foot.of(chunk.openPen());
    double most = radius * grid.room.cell;
    bool isNear(ref const Block block) {
        return isWithinReach(foot.awayAt(block.middle), most, block.reach) && isLayerNear(foot, block, LAYER_SIDES);
    }
    bool isLanding(int x, int y, int z) {
        if (grid.kleinOf(x, y, z).rejected(foot.up).squared >= most * most) {
            return false;
        } else {
            double[4] point = grid.centerOf(x, y, z);
            return foot.awayAt(point) < most && isInLayer(grid, foot, point, x, y, z);
        }
    }
    eachNearRun!(isLanding, lay)(grid, nearBlocks!isNear(grid));
}

void eachLampRun(alias lay)(Turtle chunk, ref const Grid grid) {
    Foot foot = Foot.of(chunk.openPen());
    bool isNear(ref const Block block) {
        return isWithinReach(foot.awayAt(block.middle), LAMP_RADIUS * grid.room.cell, block.reach) && isLayerNear(foot, block, LAMP_DEPTH * LAYER_SIDES);
    }
    bool isLamp(int x, int y, int z) {
        double[4] point = grid.centerOf(x, y, z);
        if (foot.awayAt(point) >= LAMP_RADIUS * grid.room.cell) {
            return false;
        } else {
            double half = halfThicknessAt(grid, foot, x, y, z);
            double below = -foot.aboveAt(point);
            return below > half && below <= LAMP_DEPTH * half;
        }
    }
    eachNearRun!(isLamp, lay)(grid, nearBlocks!isNear(grid));
}
