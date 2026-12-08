module plugins.horospheres.tree;

import core.stdc.math : ceil, exp, fabs, fmod, sin;
import plugins.api.api : Api, Material, Risen, SitePart;
import plugins.api.binding : bound;
import plugins.api.content : Content;
import plugins.turtle.turtle : Drawing, FULL_TURN, GOLDEN_ANGLE, PI, QUARTER_TURN, Turtle, clamped, higherOf, mixed, roll;

struct Materials {
    Material bark;
    Material leaves;
}

__gshared Materials materials;

void resolveTree(const(Content)* content) {
    materials = content.bound!Materials("horospheres:tree");
}

enum double STEP = 3;
enum double THINNEST = 0.7;

enum double TRUNK_SINK = 12;
enum double TRUNK_RADIUS = 4;
enum double TRUNK_FLARE = 4;
enum double TRUNK_FLARE_HEIGHT = 4;

enum uint ROOT_COUNT = 7;
enum double ROOT_HEIGHT = 3;
enum double ROOT_LENGTH = 22;
enum double ROOT_RADIUS = 3;
enum double ROOT_TIP = 1;
enum double ROOT_DIP = 20;
enum double ROOT_DROOP = 5;
enum double ROOT_WANDER = 10;

enum uint SEGMENT_LIMBS = 4;
enum double BARE_HEIGHT = 10;
enum double LOWEST_LIMB_ANGLE = 85;
enum double HIGHEST_LIMB_ANGLE = 45;
enum double LIMB_SHARE = 0.5;
enum double LIMB_WIDTH = 0.6;

enum double SPREAD = 10;
enum double LATER_SHORTER = 0.5;
enum double LEAF_START = 0.4;
immutable LeafSize TWIG_LEAVES = LeafSize(3, 4);
immutable LeafSize TIP_LEAVES = LeafSize(3.5, 5);
enum uint MOST_CHILDREN = 8;

enum double LIMB_DRIFT = 15;

enum Trunk : ubyte {
    bare,
    climbed,
}

struct LeafSize {
    double smallest;
    double largest;
}

struct Order {
    uint children;
    double first;
    double angle;
    double length;
    double width;
    double wander;
    double elevation;
    double steer;
    double tip;
}

immutable Order[4] ORDERS = [
    Order(6, 0.3, 45, 0.55, 0.6, 5, 8, 3, 0.35),
    Order(5, 0.2, 50, 0.6, 0.6, 8, 15, 4, 0.4),
    Order(4, 0.2, 55, 0.65, 0.6, 12, 20, 5, 0.5),
    Order(0, 0, 0, 0, 0, 15, 25, 5, 0.6),
];

Drawing wandered(Drawing pen, double degrees) {
    return pen.turn(pen.pickBetween(-degrees, degrees), pen.pickBetween(-degrees, degrees));
}

Drawing steered(Drawing pen, double elevation, double rate) {
    return pen.lift(clamped(elevation - pen.rise(), -rate, rate));
}

void branch(Drawing start, double length, double radius, size_t order) {
    Order shape = ORDERS[order];
    Drawing pen = start;
    uint steps = cast(uint) higherOf(1.0, ceil(length / STEP));
    double step = length / steps;
    double tip = higherOf(THINNEST, radius * shape.tip);
    double roll = pen.pickBetween(0, FULL_TURN);
    double[MOST_CHILDREN] places;
    uint count = 0;
    if (order + 1 < ORDERS.length) {
        foreach (child; 0 .. shape.children) {
            double slot = (child + 1 - pen.pickBetween(0.2, 0.8)) / shape.children;
            places[child] = shape.first + (1 - shape.first) * slot;
        }
        count = shape.children;
    }
    uint child = 0;
    foreach (index; 0 .. steps) {
        double done = (index + 1.0) / steps;
        double from = radius + (tip - radius) * index / steps;
        double to = radius + (tip - radius) * done;
        pen = pen.limb(materials.bark, step, from, to);
        while (child < count && places[child] <= done) {
            Drawing fork = pen.roll(roll + (child + 1) * GOLDEN_ANGLE).turn(0, pen.pickBetween(shape.angle - SPREAD, shape.angle + SPREAD));
            double reach = length * shape.length * (1 - LATER_SHORTER * places[child]);
            branch(fork, reach, higherOf(THINNEST, to * shape.width), order + 1);
            child += 1;
        }
        if (order + 1 == ORDERS.length && done >= LEAF_START) {
            pen.leaves(materials.leaves, pen.pickBetween(TWIG_LEAVES.smallest, TWIG_LEAVES.largest));
        }
        pen = steered(wandered(pen, shape.wander), shape.elevation, shape.steer);
    }
    if (order + 2 >= ORDERS.length) {
        pen.leaves(materials.leaves, pen.pickBetween(TIP_LEAVES.smallest, TIP_LEAVES.largest));
    }
}

double trunkRadius(double aboveGround) {
    return TRUNK_RADIUS + TRUNK_FLARE * exp(-higherOf(0.0, aboveGround) / TRUNK_FLARE_HEIGHT);
}

void roots(Drawing base) {
    double turn = base.pickBetween(0, FULL_TURN);
    uint steps = cast(uint) ceil(ROOT_LENGTH / STEP);
    foreach (root; 0 .. ROOT_COUNT) {
        double around = turn + (root + 1) * FULL_TURN / ROOT_COUNT + base.pickBetween(-ROOT_WANDER, ROOT_WANDER);
        Drawing pen = base.roll(around).turn(0, QUARTER_TURN + ROOT_DIP + base.pickBetween(-ROOT_WANDER, ROOT_WANDER));
        foreach (index; 0 .. steps) {
            double from = ROOT_RADIUS + (ROOT_TIP - ROOT_RADIUS) * index / steps;
            double to = ROOT_RADIUS + (ROOT_TIP - ROOT_RADIUS) * (index + 1.0) / steps;
            pen = wandered(pen.limb(materials.bark, STEP, from, to), ROOT_WANDER).lift(-ROOT_DROOP);
        }
    }
}

double limbRoll(Trunk trunk, Drawing pen, double firstRoll, uint limb, double along) {
    final switch (trunk) {
        case Trunk.bare:
            return firstRoll + (limb + 1) * GOLDEN_ANGLE;
        case Trunk.climbed:
            return along * FULL_TURN + FULL_TURN / 2 - QUARTER_TURN + pen.pickBetween(-LIMB_DRIFT, LIMB_DRIFT);
    }
}

enum ulong END_SALT = 0x454E4454;
enum ulong END_AT_SALT = 0x454E4441;
enum ulong SPLIT_SALT = 0x53504C54;
enum ulong THIRD_SALT = 0x54485244;
enum double END_ODDS = 0.5;
enum int LOWEST_END = 4;
enum int END_CHOICES = 4;
enum double SPLIT_ODDS = 0.12;
enum double THIRD_ODDS = 0.3;
enum double SPLIT_ANGLE = 35;
enum double SPLIT_RADIUS = 0.7;
enum double SPLIT_LENGTH = 1.5;
enum double SPLIT_RISE = 70;
enum double SPLIT_STEER = 6;
enum uint SPLIT_LIMBS = 3;
enum double CROWN_LENGTH = 0.6;
enum uint CROWN_LIMBS = 5;

struct Growth {
    ulong tree;
    int ground;
}

Growth growthOf(const(Api)* api, ref const Risen risen) {
    return Growth(Turtle(api, risen.foot).probeHash(SitePart.vertex), risen.ground);
}

int segmentAbove()(Growth growth, double edge) {
    return cast(int)(growth.ground / edge);
}

bool isEnding()(Growth growth) {
    return roll(growth.tree, END_SALT) < END_ODDS;
}

int endSegment()(Growth growth, double edge) {
    return segmentAbove(growth, edge) + LOWEST_END + cast(int)(mixed(growth.tree, END_AT_SALT) % END_CHOICES);
}

bool isGrownAt()(Growth growth, int index, double edge) {
    return !isEnding(growth) || index <= endSegment(growth, edge);
}

bool isSplitAt()(Growth growth, int index, double edge) {
    return index > segmentAbove(growth, edge) && roll(mixed(growth.tree, index), SPLIT_SALT) < SPLIT_ODDS && !(isEnding(growth) && index >= endSegment(growth, edge));
}

bool hasThirdTrunk()(ulong salt) {
    return roll(salt, THIRD_SALT) < THIRD_ODDS;
}

void crown(Drawing top, double radius, double edge) {
    double roll = top.pickBetween(0, FULL_TURN);
    foreach (limb; 0 .. CROWN_LIMBS) {
        Drawing fork = top.roll(roll + (limb + 1) * GOLDEN_ANGLE).turn(0, top.pickBetween(HIGHEST_LIMB_ANGLE - SPREAD, HIGHEST_LIMB_ANGLE + SPREAD));
        branch(fork, CROWN_LENGTH * edge, radius * LIMB_WIDTH, 0);
    }
}

void splitFrom(Drawing pen, double radius, double edge, ulong salt) {
    uint trunks = 1;
    if (hasThirdTrunk(salt)) {
        trunks = 2;
    }
    double roll = pen.pickBetween(0, FULL_TURN);
    foreach (other; 0 .. trunks) {
        Drawing side = pen.roll(roll + other * FULL_TURN / trunks).turn(0, SPLIT_ANGLE);
        double length = SPLIT_LENGTH * edge;
        uint steps = cast(uint) ceil(length / STEP);
        double step = length / steps;
        double from = radius * SPLIT_RADIUS;
        uint limb = 0;
        foreach (index; 0 .. steps) {
            double to = from * (1 - 0.5 * (index + 1.0) / steps);
            double was = from * (1 - 0.5 * cast(double) index / steps);
            side = steered(side.limb(materials.bark, step, was, to), SPLIT_RISE, SPLIT_STEER);
            while (limb < SPLIT_LIMBS && (limb + 1.0) / (SPLIT_LIMBS + 1) <= (index + 1.0) / steps) {
                Drawing fork = side.roll((limb + 1) * GOLDEN_ANGLE).turn(0, side.pickBetween(LOWEST_LIMB_ANGLE - SPREAD, LOWEST_LIMB_ANGLE));
                branch(fork, LIMB_SHARE * edge * (1 - LATER_SHORTER * side.rollUnit()), to * LIMB_WIDTH, 0);
                limb += 1;
            }
        }
        crown(side, from / 2, edge);
    }
}

double clearedLimb(double clear, double degrees) {
    return clear / sin(degrees * PI / FULL_TURN * 2);
}

enum double KEEP_CLEAR = 40;

bool isRollKept(double limb, const(double)[] keptRolls) {
    foreach (kept; keptRolls) {
        double apart = fmod(fabs(limb - kept), FULL_TURN);
        if (apart > FULL_TURN / 2) {
            apart = FULL_TURN - apart;
        }
        if (apart < KEEP_CLEAR) {
            return true;
        }
    }
    return false;
}

void segment(Turtle base, int index, Growth growth, Trunk trunk, double clear, const(double)[] keptRolls) {
    int ground = growth.ground;
    double edge = base.edgeCells();
    double bottom = index * edge;
    double start = higherOf(0.0, ground - TRUNK_SINK - bottom);
    if (start < edge && isGrownAt(growth, index, edge)) {
        Drawing pen = base.openPen().forward(start);
        uint steps = cast(uint) ceil((edge - start) / STEP);
        double step = (edge - start) / steps;
        double roll = pen.pickBetween(0, FULL_TURN);
        uint limb = 0;
        foreach (stepIndex; 0 .. steps) {
            double height = start + stepIndex * step;
            double above = bottom + height - ground;
            if (above <= ROOT_HEIGHT && above + step > ROOT_HEIGHT) {
                roots(pen);
            }
            pen = pen.limb(materials.bark, step, trunkRadius(above), trunkRadius(above + step));
            if (height < edge / 2 && height + step >= edge / 2 && isSplitAt(growth, index, edge)) {
                splitFrom(pen, trunkRadius(above + step), edge, mixed(growth.tree, index));
            }
            while (limb < SEGMENT_LIMBS && (limb + 1.0) / (SEGMENT_LIMBS + 1) * edge <= height + step) {
                double along = (limb + 1.0) / (SEGMENT_LIMBS + 1);
                if (bottom + along * edge - ground >= BARE_HEIGHT) {
                    double angle = LOWEST_LIMB_ANGLE + (HIGHEST_LIMB_ANGLE - LOWEST_LIMB_ANGLE) * pen.rollUnit();
                    double tilt = pen.pickBetween(angle - SPREAD, angle + SPREAD);
                    double limbTurn = limbRoll(trunk, pen, roll, limb, along);
                    if (!isRollKept(limbTurn, keptRolls)) {
                        Drawing fork = pen.roll(limbTurn).turn(0, tilt);
                        double radius = trunkRadius(above + step) * LIMB_WIDTH;
                        if (clear > 0) {
                            fork = fork.limb(materials.bark, clearedLimb(clear, tilt), radius, radius);
                        }
                        branch(fork, LIMB_SHARE * edge * (1 - LATER_SHORTER * pen.rollUnit()), radius, 0);
                    }
                }
                limb += 1;
            }
        }
        if (isEnding(growth) && index == endSegment(growth, edge)) {
            crown(pen, trunkRadius(bottom + edge - ground), edge);
        }
    }
}
