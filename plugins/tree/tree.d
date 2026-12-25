module plugins.tree.tree;

import core.stdc.math : acosh, ceil, exp, fabs, fmod, sin;
import contract.api : Api;
import contract.binding : bound;
import contract.content : Content;
import contract.grounds : Heights, Risen;
import contract.material : Material;
import contract.site : Pen;
import plugins.turtle.lorentz : applied, inverted, minkowski;
import plugins.turtle.turtle : Drawing, FULL_TURN, GOLDEN_ANGLE, HALF_TURN, QUARTER_TURN, RADIANS_PER_DEGREE, TIME_COLUMN, Turtle, clamped, higherOf, mixed, probeFootHash, roll;

enum string TREE_KIND = "grounds:tree";
enum Heights TREE_HEIGHTS = Heights(-double.infinity, 1.5);

struct Materials {
    Material bark;
    Material leaves;
}

Materials treeOf(const(Content)* content) {
    return content.bound!Materials("grounds:tree");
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

enum uint MOST_TRACE_POINTS = 16;
enum uint MOST_TRACED = 40;

enum Trunk : ubyte {
    bare,
    climbed,
}

enum Mode : ubyte {
    paint,
    trace,
    skip,
}

enum Bough : ubyte {
    limb,
    crown,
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

struct Reach {
    double[4][MOST_TRACE_POINTS] points;
    uint count;
    Bough bough;
    double length;
    double radius;
    uint middle;
    double spread = 0;

    void keep(ref const Pen site, ref const Pen pen) {
        if (count < MOST_TRACE_POINTS) {
            points[count] = inSite(site, pen);
            count += 1;
        }
    }

    void measureSpread() {
        middle = count / 2;
        spread = 0;
        foreach (ref point; points[0 .. count]) {
            spread = higherOf(spread, acosh(higherOf(1.0, -minkowski(points[middle], point))));
        }
    }
}

struct Plan {
    Pen site;
    Reach[MOST_TRACED] reaches;
    uint count;

    const(Reach)[] slice() const return {
        return reaches[0 .. count];
    }
}

double siteDistance(ref const double[4] point) {
    return acosh(higherOf(1.0, point[3]));
}

double[4] inSite(ref const Pen site, ref const Pen pen) {
    double[16] fromSite = inverted(site.frame);
    double[4] at = pen.frame[TIME_COLUMN .. TIME_COLUMN + 4];
    return applied(fromSite, at);
}

Reach* begun(Mode mode)(Plan* plan, Drawing pen, Bough bough, double length, double radius) {
    static if (mode == Mode.trace) {
        assert(plan.count < MOST_TRACED);
        Reach* made = &plan.reaches[plan.count];
        plan.count += 1;
        *made = Reach.init;
        made.bough = bough;
        made.length = length;
        made.radius = radius;
        made.keep(plan.site, pen.pen);
        return made;
    } else {
        return null;
    }
}

void kept(Mode mode)(Plan* plan, Reach* reach, Drawing pen) {
    static if (mode == Mode.trace) {
        reach.keep(plan.site, pen.pen);
    }
}

Mode beneath(Mode mode) {
    if (mode == Mode.paint) {
        return Mode.paint;
    } else {
        return Mode.skip;
    }
}

Drawing drawn(Mode mode)(Drawing pen, Material material, double cells, double from, double to) {
    static if (mode == Mode.paint) {
        return pen.limb(material, cells, from, to);
    } else static if (mode == Mode.trace) {
        return pen.forward(cells);
    } else {
        return pen;
    }
}

Drawing rolled(Mode mode)(Drawing pen, double degrees) {
    static if (mode == Mode.skip) {
        return pen;
    } else {
        return pen.roll(degrees);
    }
}

Drawing tilted(Mode mode)(Drawing pen, double degrees) {
    static if (mode == Mode.skip) {
        return pen;
    } else {
        return pen.turn(0, degrees);
    }
}

Drawing lifted(Mode mode)(Drawing pen, double degrees) {
    static if (mode == Mode.skip) {
        return pen;
    } else {
        return pen.lift(degrees);
    }
}

void leafed(Mode mode)(Drawing pen, double radius, Material leaves) {
    static if (mode == Mode.paint) {
        pen.leaves(leaves, radius);
    }
}

Drawing wandered(Mode mode)(Drawing pen, double degrees) {
    double yaw = pen.pickBetween(-degrees, degrees);
    double pitch = pen.pickBetween(-degrees, degrees);
    static if (mode == Mode.skip) {
        return pen;
    } else {
        return pen.turn(yaw, pitch);
    }
}

Drawing steered(Mode mode)(Drawing pen, double elevation, double rate) {
    static if (mode == Mode.skip) {
        return pen;
    } else {
        return pen.lift(clamped(elevation - pen.rise(), -rate, rate));
    }
}

void branch(Mode mode)(Drawing start, double length, double radius, size_t order, Plan* plan, Bough bough, Materials materials) {
    Order shape = ORDERS[order];
    Drawing pen = start;
    uint steps = cast(uint) higherOf(1.0, ceil(length / STEP));
    double step = length / steps;
    double tip = higherOf(THINNEST, radius * shape.tip);
    double spin = pen.pickBetween(0, FULL_TURN);
    double[MOST_CHILDREN] places;
    uint count = 0;
    if (order + 1 < ORDERS.length) {
        foreach (child; 0 .. shape.children) {
            double slot = (child + 1 - pen.pickBetween(0.2, 0.8)) / shape.children;
            places[child] = shape.first + (1 - shape.first) * slot;
        }
        count = shape.children;
    }
    Reach* traced = begun!mode(plan, pen, bough, length, radius);
    uint child = 0;
    foreach (index; 0 .. steps) {
        double done = (index + 1.0) / steps;
        double from = radius + (tip - radius) * index / steps;
        double to = radius + (tip - radius) * done;
        pen = drawn!mode(pen, materials.bark, step, from, to);
        kept!mode(plan, traced, pen);
        while (child < count && places[child] <= done) {
            Drawing fork = tilted!mode(rolled!mode(pen, spin + (child + 1) * GOLDEN_ANGLE), pen.pickBetween(shape.angle - SPREAD, shape.angle + SPREAD));
            double reach = length * shape.length * (1 - LATER_SHORTER * places[child]);
            branch!(beneath(mode))(fork, reach, higherOf(THINNEST, to * shape.width), order + 1, plan, bough, materials);
            child += 1;
        }
        if (order + 1 == ORDERS.length && done >= LEAF_START) {
            leafed!mode(pen, pen.pickBetween(TWIG_LEAVES.smallest, TWIG_LEAVES.largest), materials.leaves);
        }
        pen = steered!mode(wandered!mode(pen, shape.wander), shape.elevation, shape.steer);
    }
    if (order + 2 >= ORDERS.length) {
        leafed!mode(pen, pen.pickBetween(TIP_LEAVES.smallest, TIP_LEAVES.largest), materials.leaves);
    }
}

double trunkRadius(double aboveGround) {
    return TRUNK_RADIUS + TRUNK_FLARE * exp(-higherOf(0.0, aboveGround) / TRUNK_FLARE_HEIGHT);
}

void roots(Mode mode)(Drawing base, Material bark) {
    double turn = base.pickBetween(0, FULL_TURN);
    uint steps = cast(uint) ceil(ROOT_LENGTH / STEP);
    foreach (root; 0 .. ROOT_COUNT) {
        double around = turn + (root + 1) * FULL_TURN / ROOT_COUNT + base.pickBetween(-ROOT_WANDER, ROOT_WANDER);
        Drawing pen = tilted!mode(rolled!mode(base, around), QUARTER_TURN + ROOT_DIP + base.pickBetween(-ROOT_WANDER, ROOT_WANDER));
        foreach (index; 0 .. steps) {
            double from = ROOT_RADIUS + (ROOT_TIP - ROOT_RADIUS) * index / steps;
            double to = ROOT_RADIUS + (ROOT_TIP - ROOT_RADIUS) * (index + 1.0) / steps;
            pen = lifted!mode(wandered!mode(drawn!mode(pen, bark, STEP, from, to), ROOT_WANDER), -ROOT_DROOP);
        }
    }
}

double limbRoll(Trunk trunk, Drawing pen, double firstRoll, uint limb) {
    final switch (trunk) {
        case Trunk.bare:
            return firstRoll + (limb + 1) * GOLDEN_ANGLE;
        case Trunk.climbed:
            return limb * HALF_TURN / (SEGMENT_LIMBS - 1) + pen.pickBetween(-LIMB_DRIFT, LIMB_DRIFT);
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
    Materials materials;
}

Growth growthOf(const(Api)* api, ref const Risen risen, Materials materials) {
    return Growth(probeFootHash(api, risen), risen.ground, materials);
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

void crown(Mode mode)(Drawing top, double radius, double edge, Plan* plan, Materials materials) {
    double spin = top.pickBetween(0, FULL_TURN);
    foreach (limb; 0 .. CROWN_LIMBS) {
        Drawing fork = tilted!mode(rolled!mode(top, spin + (limb + 1) * GOLDEN_ANGLE), top.pickBetween(HIGHEST_LIMB_ANGLE - SPREAD, HIGHEST_LIMB_ANGLE + SPREAD));
        branch!mode(fork, CROWN_LENGTH * edge, radius * LIMB_WIDTH, 0, plan, Bough.crown, materials);
    }
}

void splitFrom(Mode mode)(Drawing pen, double radius, double edge, ulong salt, Plan* plan, Materials materials) {
    uint trunks = 1;
    if (hasThirdTrunk(salt)) {
        trunks = 2;
    }
    double spin = pen.pickBetween(0, FULL_TURN);
    foreach (other; 0 .. trunks) {
        Drawing side = tilted!mode(rolled!mode(pen, spin + other * FULL_TURN / trunks), SPLIT_ANGLE);
        double length = SPLIT_LENGTH * edge;
        uint steps = cast(uint) ceil(length / STEP);
        double step = length / steps;
        double from = radius * SPLIT_RADIUS;
        Reach* traced = begun!mode(plan, side, Bough.limb, length, from);
        uint limb = 0;
        foreach (index; 0 .. steps) {
            double to = from * (1 - 0.5 * (index + 1.0) / steps);
            double was = from * (1 - 0.5 * cast(double) index / steps);
            side = steered!mode(drawn!mode(side, materials.bark, step, was, to), SPLIT_RISE, SPLIT_STEER);
            kept!mode(plan, traced, side);
            while (limb < SPLIT_LIMBS && (limb + 1.0) / (SPLIT_LIMBS + 1) <= (index + 1.0) / steps) {
                Drawing fork = tilted!mode(rolled!mode(side, (limb + 1) * GOLDEN_ANGLE), side.pickBetween(LOWEST_LIMB_ANGLE - SPREAD, LOWEST_LIMB_ANGLE));
                branch!mode(fork, LIMB_SHARE * edge * (1 - LATER_SHORTER * side.rollUnit()), to * LIMB_WIDTH, 0, plan, Bough.limb, materials);
                limb += 1;
            }
        }
        crown!mode(side, from / 2, edge, plan, materials);
    }
}

double clearedLimb(double clear, double degrees) {
    return clear / sin(degrees * RADIANS_PER_DEGREE);
}

Drawing cleared(Mode mode)(Drawing fork, double length, double radius, Plan* plan, Material bark) {
    static if (mode == Mode.trace) {
        Reach* traced = begun!mode(plan, fork, Bough.limb, length, radius);
        double along = STEP;
        while (along < length) {
            kept!mode(plan, traced, fork.forward(along));
            along += STEP;
        }
        Drawing end = fork.forward(length);
        kept!mode(plan, traced, end);
        return end;
    } else {
        return drawn!mode(fork, bark, length, radius, radius);
    }
}

enum double KEEP_CLEAR = 40;

bool isRollKept(double limb, const(double)[] keptRolls) {
    size_t index = 0;
    while (index < keptRolls.length && !(rollsApart(limb, keptRolls[index]) < KEEP_CLEAR)) {
        index += 1;
    }
    return index < keptRolls.length;
}

double rollsApart(double one, double other) {
    double apart = fmod(fabs(one - other), FULL_TURN);
    if (apart > FULL_TURN / 2) {
        return FULL_TURN - apart;
    } else {
        return apart;
    }
}

void segment(Mode mode)(Turtle base, int index, Growth growth, Trunk trunk, double clear, const(double)[] keptRolls, Plan* plan) {
    int ground = growth.ground;
    Materials materials = growth.materials;
    double edge = base.edgeCells();
    double bottom = index * edge;
    double start = higherOf(0.0, ground - TRUNK_SINK - bottom);
    if (start < edge && isGrownAt(growth, index, edge)) {
        Drawing pen = base.openPen().forward(start);
        uint steps = cast(uint) ceil((edge - start) / STEP);
        double step = (edge - start) / steps;
        double spin = pen.pickBetween(0, FULL_TURN);
        uint limb = 0;
        foreach (stepIndex; 0 .. steps) {
            double height = start + stepIndex * step;
            double above = bottom + height - ground;
            if (above <= ROOT_HEIGHT && above + step > ROOT_HEIGHT) {
                roots!(beneath(mode))(pen, materials.bark);
            }
            pen = drawn!mode(pen, materials.bark, step, trunkRadius(above), trunkRadius(above + step));
            if (height < edge / 2 && height + step >= edge / 2 && isSplitAt(growth, index, edge)) {
                splitFrom!mode(pen, trunkRadius(above + step), edge, mixed(growth.tree, index), plan, materials);
            }
            while (limb < SEGMENT_LIMBS && (limb + 1.0) / (SEGMENT_LIMBS + 1) * edge <= height + step) {
                double along = (limb + 1.0) / (SEGMENT_LIMBS + 1);
                if (bottom + along * edge - ground >= BARE_HEIGHT) {
                    double angle = LOWEST_LIMB_ANGLE + (HIGHEST_LIMB_ANGLE - LOWEST_LIMB_ANGLE) * pen.rollUnit();
                    double tilt = pen.pickBetween(angle - SPREAD, angle + SPREAD);
                    double limbTurn = limbRoll(trunk, pen, spin, limb);
                    if (!isRollKept(limbTurn, keptRolls)) {
                        Drawing fork = tilted!mode(rolled!mode(pen, limbTurn), tilt);
                        double radius = trunkRadius(above + step) * LIMB_WIDTH;
                        if (clear > 0) {
                            fork = cleared!mode(fork, clearedLimb(clear, tilt), radius, plan, materials.bark);
                        }
                        branch!mode(fork, LIMB_SHARE * edge * (1 - LATER_SHORTER * pen.rollUnit()), radius, 0, plan, Bough.limb, materials);
                    }
                }
                limb += 1;
            }
        }
        if (isEnding(growth) && index == endSegment(growth, edge)) {
            crown!mode(pen, trunkRadius(bottom + edge - ground), edge, plan, materials);
        }
    }
}

Plan* planned(Turtle base, int index, Growth growth, Trunk trunk, double clear, const(double)[] keptRolls, Plan* plan) {
    *plan = Plan.init;
    plan.site = base.openPen().pen;
    segment!(Mode.trace)(base, index, growth, trunk, clear, keptRolls, plan);
    foreach (ref reach; plan.reaches[0 .. plan.count]) {
        reach.measureSpread();
    }
    return plan;
}
