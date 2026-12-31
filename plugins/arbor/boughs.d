module plugins.arbor.boughs;

import core.stdc.math : atan2, ceil, sin, sqrt;
import common.material : Material;
import common.worldgen.greattree : bough, forkedFrom;
import common.worldgen.site : Limb, Section;
import plugins.arbor.crown : Knot;
import plugins.canopy.plan : FLOOR_OVER, Materials;
import plugins.tree.tree : Painter, Rooting;
import plugins.turtle.patch : Aimed, aimedAt;
import plugins.turtle.seat : WHOLE_THICK, leveled, raisedTo;
import plugins.turtle.turtle : Drawing, FULL_TURN, PI, QUARTER_TURN, between, clamped, higherOf, mixed, roll;

enum uint PIECES = 8;
enum double MOST_BOW = 2;
enum double TRUNK_DIP = 5;
enum double STEEPEST_STAIR = 0.85;
enum double TREAD_HALF = 1.6;
enum double TREAD_OVERLAP = 0.2;
enum double CUT_OVERLAP = 0.5;
enum double TREAD_RUN = 2;
enum double HEADROOM = 4;
enum double ENTRY_HALF = 1;
enum double VINE_GIRTH = 1.2;
enum double VINE_ROOM = 1.9;
enum double VINE_OFF = 1;
enum double VINE_PIECE = 2;
enum double OVER_FLOOR = 1.5;
enum double STEEPEST_BRIDGE = 0.42;
enum double BRIDGE_ODDS = 0.6;
enum double ROPE_SAG = -1.5;
enum double ARCH_RISE = 1.3;
enum double PLANK_RUN = 1.5;
enum double RAIL_WIDE = 0.9;
enum double TWIG_CELLS = 5;
enum double TWIG_NEAR = 0.2;
enum double TWIG_FAR = 0.8;
enum ulong BOW_SALT = 0x424F_5753;
enum ulong SPIN_SALT = 0x5350_494E;
enum ulong BRIDGE_SALT = 0x4252_4944;
enum ulong BRIDGE_KIND_SALT = 0x424B_494E;

enum Pass : ubyte {
    cut,
    laid,
}

enum Half : ubyte {
    near,
    far,
}

struct Course {
    Aimed line;
    double low = 0;
    double high = 0;
    double bow = 0;
    double dip = 0;

    static Course between(ref const Knot from, ref const Knot to, double cell) {
        return Course(aimedAt(from.joint, to.joint, cell), from.altitude, to.altitude);
    }

    double rise() const {
        return high - low;
    }

    double run() const {
        return sqrt(higherOf(line.cells * line.cells - rise * rise, 1.0));
    }

    Drawing at(double share, double altitude) const {
        return raisedTo(leveled(line.pen.forward(share * line.cells)), altitude);
    }

    double altitudeAt(double share) const {
        return low + rise * share + bow * sin(PI * share) - dip * (1 - share) * (1 - share);
    }

    Drawing on(double share) const {
        return at(share, altitudeAt(share));
    }
}

bool isIn(Half half, double share) {
    final switch (half) {
        case Half.near:
            return share < 0.5;
        case Half.far:
            return !(share < 0.5);
    }
}

Course limbCourse(ref const Knot from, ref const Knot to, double cell) {
    Course course = Course.between(from, to, cell);
    if (from.life.isTrunk) {
        course.dip = TRUNK_DIP;
    } else {
        course.bow = .between(to.life.vertex, BOW_SALT, -MOST_BOW, 0);
    }
    return course;
}

void limb(ref const Course course, double thick, double thin, Half half, double cell, ref const Materials materials) {
    foreach (piece; 0 .. PIECES) {
        double begins = cast(double) piece / PIECES;
        double ends = (piece + 1.0) / PIECES;
        if (isIn(half, begins)) {
            Aimed aim = aimedAt(course.on(begins), course.on(ends), cell);
            double before = thick + (thin - thick) * begins;
            double after = thick + (thin - thick) * ends;
            aim.pen.limb(materials.limb, aim.cells, before, after);
        }
    }
}

void twig(ref const Course course, ulong hash, Half half, double cell, ref const Materials materials) {
    double share = TWIG_NEAR;
    if (half == Half.far) {
        share = TWIG_FAR;
    }
    Aimed aim = aimedAt(course.on(share), course.on(share + 1.0 / PIECES), cell);
    Painter start = Painter(aim.pen, Rooting.inLand);
    bough(forkedFrom(start, materials.twigs.limbs.slice()[1], between(hash, SPIN_SALT + half, 0, FULL_TURN)), materials.twigs, 1, TWIG_CELLS, 2);
}

double climbed(ref const Course course, double from, double to) {
    return course.rise() / higherOf(course.run() - from - to, 1.0);
}

bool isStaired(ref const Course course, double from, double to) {
    return course.dip > 0 || climbed(course, from, to) <= STEEPEST_STAIR;
}

void entry(ref const Course course, Half half, double from, double to) {
    Drawing floor;
    final switch (half) {
        case Half.near:
            floor = course.at((from - ENTRY_HALF) / course.run(), course.low + FLOOR_OVER);
            break;
        case Half.far:
            floor = course.at(1 - (to - ENTRY_HALF) / course.run(), course.high + FLOOR_OVER);
            break;
    }
    floor.limbBoxed(Material.none, HEADROOM, Section(-TREAD_HALF, TREAD_HALF, -ENTRY_HALF, ENTRY_HALF));
}

void stairs(ref const Course course,double from, double to, Half half, ref const Materials materials) {
    double walked = course.run() - from - to;
    uint treads = cast(uint) ceil(higherOf(course.rise(), walked / TREAD_RUN));
    double deep = walked / treads / 2;
    entry(course, half, from, to);
    foreach (pass; [Pass.cut, Pass.laid]) {
        foreach (tread; 0 .. treads) {
            double along = (tread + 0.5) / treads;
            double share = (from + along * walked) / course.run();
            if (isIn(half, share)) {
                Drawing top = course.at(share, course.low + FLOOR_OVER + course.rise() * (tread + 1.0) / treads);
                final switch (pass) {
                    case Pass.cut:
                        top.limbBoxed(Material.none, HEADROOM, Section(-TREAD_HALF, TREAD_HALF, -deep - CUT_OVERLAP, deep + CUT_OVERLAP));
                        break;
                    case Pass.laid:
                        top.forward(-WHOLE_THICK).limbBoxed(materials.rail, WHOLE_THICK,Section(-TREAD_HALF, TREAD_HALF, -deep - TREAD_OVERLAP, deep + TREAD_OVERLAP));
                        break;
                }
            }
        }
    }
}

struct Climb {
    const(Course)* course;
    double off = 0;

    static Climb of(ref const Course course, double girth) {
        double lean = sin(atan2(course.rise(), course.run()));
        return Climb(&course, (girth + VINE_OFF) / lean);
    }

    Drawing at(double height) const {
        double share = clamped(height / course.rise(), 0.0, 1.0);
        Drawing on = course.on(share);
        Drawing beside = leveled(on.turn(0, QUARTER_TURN).forward(off));
        return raisedTo(beside, course.low + height);
    }
}

void vine(ref const Course course, double girth, Half half, double cell, ref const Materials materials) {
    Climb climb = Climb.of(course, girth);
    double top = course.rise() + FLOOR_OVER + OVER_FLOOR;
    double foot = FLOOR_OVER;
    uint pieces = cast(uint) ceil((top - foot) / VINE_PIECE);
    double step = (top - foot) / pieces;
    foreach (material; [Material.none, materials.vine]) {
        double wide = VINE_ROOM;
        if (material != Material.none) {
            wide = VINE_GIRTH;
        }
        foreach (piece; 0 .. pieces) {
            double begins = foot + piece * step;
            if (isIn(half, (begins + step / 2) / course.rise())) {
                Aimed aim = aimedAt(climb.at(begins), climb.at(begins + step), cell);
                aim.pen.disc(material, aim.cells, wide, wide, Limb.built);
            }
        }
    }
}

enum Bridge : ubyte {
    rope,
    timber,
}

double bridgeFloor(ref const Course course, double along) {
    return course.low + FLOOR_OVER + course.rise() * along + course.bow * sin(PI * along);
}

bool isBridged(ref const Knot one, ref const Knot other, ref const Course course, double from, double to) {
    double rise = course.rise();
    double most = STEEPEST_BRIDGE * (course.run() - from - to);
    return rise < most && -rise < most && roll(one.life.vertex ^ other.life.vertex, BRIDGE_SALT) < BRIDGE_ODDS;
}

Course bridgeCourse(ref const Knot one, ref const Knot other, double cell) {
    Course course = Course.between(one, other, cell);
    final switch (cast(Bridge)(mixed(one.life.vertex ^ other.life.vertex, BRIDGE_KIND_SALT) % (Bridge.max + 1))) {
        case Bridge.rope:
            course.bow = ROPE_SAG;
            break;
        case Bridge.timber:
            course.bow = ARCH_RISE;
            break;
    }
    return course;
}

void planked(Drawing top, double deep, ref const Materials materials) {
    Drawing under = top.forward(-WHOLE_THICK);
    under.limbBoxed(materials.plank, WHOLE_THICK, Section(-TREAD_HALF, TREAD_HALF, -deep, deep));
    under.limbBoxed(materials.rail, WHOLE_THICK + 1, Section(-TREAD_HALF - RAIL_WIDE, -TREAD_HALF, -deep, deep));
    under.limbBoxed(materials.rail, WHOLE_THICK + 1, Section(TREAD_HALF, TREAD_HALF + RAIL_WIDE, -deep, deep));
}

void bridge(ref const Course course,double from, double to, Half half, ref const Materials materials) {
    double walked = course.run() - from - to;
    if (walked > PLANK_RUN) {
        uint planks = cast(uint) ceil(walked / PLANK_RUN);
        double deep = walked / planks / 2;
        entry(course, half, from, to);
        foreach (pass; [Pass.cut, Pass.laid]) {
            foreach (plank; 0 .. planks) {
                double along = (plank + 0.5) / planks;
                double share = (from + along * walked) / course.run();
                if (isIn(half, share)) {
                    Drawing top = course.at(share, bridgeFloor(course, along));
                    final switch (pass) {
                        case Pass.cut:
                            top.limbBoxed(Material.none, HEADROOM, Section(-TREAD_HALF, TREAD_HALF, -deep - CUT_OVERLAP, deep + CUT_OVERLAP));
                            break;
                        case Pass.laid:
                            planked(top, deep + TREAD_OVERLAP, materials);
                            break;
                    }
                }
            }
        }
    }
}
