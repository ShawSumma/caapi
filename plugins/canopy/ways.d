module plugins.canopy.ways;

import core.stdc.math : ceil, sin;
import common.material : Material;
import common.worldgen.site : Limb, Section;
import plugins.canopy.islets : Ground;
import plugins.canopy.plan : Islet, Materials, isBuilt, raised;
import plugins.turtle.patch : Aimed, aimedAt;
import plugins.turtle.turtle : Drawing, HALF_TURN, PI, QUARTER_TURN, higherOf, mixed;

enum double WAY_PIECE = 2;
enum double PIECE_OVERLAP = 0.6;
enum double WAY_HALF = 1.5;
enum double WAY_HEAD = 4;
enum double JUMPED_HEAD = 8;
enum double FROM_SHARE = 0.6;
enum double FROM_BUILT = 7.5;
enum double RIM_SHARE = 1.15;
enum double ROPE_SAG = 1.6;
enum double ROPE_THICK = 1;
enum double BOUGH_GIRTH = 2.3;
enum double STONE_EVERY = 4.4;
enum double STONE_RADIUS = 1.8;
enum double STONE_DEEP = 1.6;
enum double ARCH_RISE = 1.2;
enum uint LANTERN_EVERY = 4;
enum double POST_TALL = 2;
enum double POST_GIRTH = 0.72;
enum ulong WAY_SALT = 0x5741_5953;

enum WayKind : ubyte {
    rope,
    bough,
    stones,
    timber,
}

struct End {
    Ground ground;
    double within = 0;
    double rim = 0;

    static End of(Ground ground, ref const Islet islet) {
        double from = islet.radius * FROM_SHARE;
        if (isBuilt(islet.use)) {
            from = higherOf(from, FROM_BUILT);
        }
        return End(ground, from / ground.stretch, higherOf(from, islet.radius * RIM_SHARE) / ground.stretch);
    }
}

struct Course {
    Drawing start;
    double cells = 0;
    double from = 0;
    double rise = 0;
    double bend = 0;
    double leaves = 0;
    double lands = 1;

    bool isOverGap(double share) const {
        return share > leaves && share < lands;
    }

    Drawing at(double share) const {
        return raised(start.forward(share * cells), from + rise * share + bend * sin(PI * share)).turn(0, -QUARTER_TURN);
    }
}

WayKind wayKind()(ulong hash) {
    return cast(WayKind)(mixed(hash, WAY_SALT) % (WayKind.max + 1));
}

double bendOf(WayKind kind) {
    final switch (kind) {
        case WayKind.rope:
            return -ROPE_SAG;
        case WayKind.bough:
        case WayKind.stones:
            return 0;
        case WayKind.timber:
            return ARCH_RISE;
    }
}

double headOf(WayKind kind) {
    final switch (kind) {
        case WayKind.rope:
        case WayKind.bough:
        case WayKind.timber:
            return WAY_HEAD;
        case WayKind.stones:
            return JUMPED_HEAD;
    }
}

Material floorOf(WayKind kind, ref const Materials materials) {
    final switch (kind) {
        case WayKind.rope:
        case WayKind.timber:
            return materials.plank;
        case WayKind.bough:
            return materials.limb;
        case WayKind.stones:
            return materials.turf;
    }
}

void way(End from, End to, ulong hash, double cell, ref const Materials materials) {
    Aimed line = aimedAt(from.ground.seat, to.ground.seat, cell);
    Course course = Course(line.pen.forward(from.within), line.cells - from.within - to.within, from.ground.surface, to.ground.surface - from.ground.surface);
    if (course.cells > WAY_PIECE) {
        WayKind kind = wayKind(hash);
        course.bend = bendOf(kind);
        course.leaves = (from.rim - from.within) / course.cells;
        course.lands = 1 - (to.rim - to.within) / course.cells;
        double length = course.cells * from.ground.stretch;
        opened(course, cast(uint) ceil(length / WAY_PIECE), headOf(kind), cell);
        laid(course, cast(uint) ceil(length / WAY_PIECE), kind, cell, materials);
        if (kind == WayKind.stones && course.lands > course.leaves) {
            stones(course, cast(uint) ceil(length * (course.lands - course.leaves) / STONE_EVERY), materials);
        }
    }
}

void opened(ref const Course course, uint pieces, double head, double cell) {
    foreach (piece; 0 .. pieces) {
        Aimed aim = aimedAt(course.at(cast(double) piece / pieces), course.at((piece + 1.0) / pieces), cell);
        aim.pen.limbBoxed(Material.none, aim.cells + PIECE_OVERLAP, Section(-WAY_HALF, WAY_HALF, 0, head));
    }
}

void laid(ref const Course course, uint pieces, WayKind kind, double cell, ref const Materials materials) {
    foreach (piece; 0 .. pieces) {
        Aimed aim = aimedAt(course.at(cast(double) piece / pieces), course.at((piece + 1.0) / pieces), cell);
        double length = aim.cells + PIECE_OVERLAP;
        bool over = course.isOverGap((piece + 0.5) / pieces);
        if (over) {
            besideFloor(aim.pen, length, kind, piece, materials);
        }
        if (!over || kind != WayKind.stones) {
            aim.pen.limbBoxed(floorOf(kind, materials), length, Section(-WAY_HALF, WAY_HALF, -1, 0));
        }
    }
}

void besideFloor(Drawing pen, double length, WayKind kind, uint piece, ref const Materials materials) {
    final switch (kind) {
        case WayKind.rope:
            rails(pen, length, materials.vine);
            break;
        case WayKind.bough:
            pen.turn(0, QUARTER_TURN).forward(-BOUGH_GIRTH).turn(0, -QUARTER_TURN).limbFilled(materials.limb, length, BOUGH_GIRTH, BOUGH_GIRTH);
            break;
        case WayKind.stones:
            break;
        case WayKind.timber:
            rails(pen, length, materials.rail);
            if (piece % LANTERN_EVERY == LANTERN_EVERY / 2) {
                lamps(pen, materials);
            }
            break;
    }
}

void rails(Drawing pen, double length, Material rail) {
    pen.limbBoxed(rail, length, Section(-WAY_HALF - ROPE_THICK, -WAY_HALF, -1, 1));
    pen.limbBoxed(rail, length, Section(WAY_HALF, WAY_HALF + ROPE_THICK, -1, 1));
}

void lamps(Drawing pen, ref const Materials materials) {
    foreach (index; 0 .. 2) {
        Drawing foot = pen.turn(QUARTER_TURN + index * HALF_TURN, 0).forward(WAY_HALF + ROPE_THICK / 2).turn(0, QUARTER_TURN);
        Drawing top = foot.limbBuilt(materials.rail, POST_TALL, POST_GIRTH, POST_GIRTH);
        top.limbBuilt(materials.lantern, 0, POST_GIRTH, POST_GIRTH);
    }
}

void stones(ref const Course course, uint count, ref const Materials materials) {
    foreach (index; 0 .. count + 1) {
        Drawing top = course.at(course.leaves + (course.lands - course.leaves) * index / count).turn(0, QUARTER_TURN);
        top.forward(-1).disc(materials.turf, 1, STONE_RADIUS, STONE_RADIUS, Limb.built);
        top.forward(-1).turn(0, HALF_TURN).dome(materials.stone, STONE_RADIUS, STONE_DEEP, Limb.built);
    }
}
