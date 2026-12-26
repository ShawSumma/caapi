module plugins.tree.tree;

import core.stdc.math : acosh, ceil, fabs, fmod, sin;
import contract.api : Api;
import contract.binding : bound;
import contract.content : Content;
import contract.grounds : Heights, Risen;
import contract.material : Material;
import contract.site : Limb, Pen, Profile;
import contract.trees : GreatTree, Limbs, bough, forkedFrom, rootsOf;
import plugins.turtle.lorentz : applied, inverted, minkowski;
import plugins.turtle.turtle : Drawing, FULL_TURN, GOLDEN_ANGLE, HALF_TURN, RADIANS_PER_DEGREE, TIME_COLUMN, Turtle, clamped, higherOf, mixed, probeFootHash, roll;

enum string TREE_KIND = "grounds:tree";
enum Heights TREE_HEIGHTS = Heights(-double.infinity, 1.5);

GreatTree treeOf(const(Content)* content) {
    return content.bound!GreatTree("grounds:tree");
}

enum double STEP = 3;
enum double TRUNK_SINK = 12;
enum double ROOT_HEIGHT = 3;
enum double BARE_HEIGHT = 10;
enum double LIMB_DRIFT = 15;
enum uint MOST_TRACE_POINTS = 16;
enum uint MOST_TRACED = 40;

enum Trunk : ubyte {
    bare,
    climbed,
}

enum Bough : ubyte {
    limb,
    crown,
}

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

enum Rooting : ubyte {
    inLand,
    inBuilt,
}

struct Painter {
    Drawing pen;
    Rooting rooting;

    double unit() const {
        return pen.rollUnit();
    }

    Painter forward(double cells) const {
        return Painter(pen.forward(cells), rooting);
    }

    Painter rolled(double degrees) const {
        return Painter(pen.roll(degrees), rooting);
    }

    Painter tilted(double degrees) const {
        return Painter(pen.turn(0, degrees), rooting);
    }

    Painter wandered(double yaw, double pitch) const {
        return Painter(pen.turn(yaw, pitch), rooting);
    }

    Painter steered(double elevation, double rate) const {
        return Painter(pen.lift(clamped(elevation - pen.rise(), -rate, rate)), rooting);
    }

    Painter limb(Material material, double cells, double from, double to) const {
        final switch (rooting) {
            case Rooting.inLand:
                return Painter(pen.limb(material, cells, from, to), rooting);
            case Rooting.inBuilt:
                return Painter(pen.limbBuilt(material, cells, from, to), rooting);
        }
    }

    void leafy(Material material, double cells, double radius) const {
        Limb leaves = Limb.leafy;
        if (rooting == Rooting.inBuilt) {
            leaves = Limb.overgrown;
        }
        pen.api.limb(pen.api, pen.pen, material, cells, radius, radius, leaves, Profile.round);
    }

    Painter begun(double length, double radius) const {
        return this;
    }

    Painter towards(Bough aim) const {
        return this;
    }

    Painter deeper() const {
        return this;
    }
}

struct Skipper {
    Drawing pen;

    double unit() const {
        return pen.rollUnit();
    }

    Skipper forward(double cells) const {
        return this;
    }

    Skipper rolled(double degrees) const {
        return this;
    }

    Skipper tilted(double degrees) const {
        return this;
    }

    Skipper wandered(double yaw, double pitch) const {
        return this;
    }

    Skipper steered(double elevation, double rate) const {
        return this;
    }

    Skipper limb(Material material, double cells, double from, double to) const {
        return this;
    }

    void leafy(Material material, double cells, double radius) const {
    }

    Skipper begun(double length, double radius) const {
        return this;
    }

    Skipper deeper() const {
        return this;
    }
}

struct Tracer {
    Drawing pen;
    Plan* plan;
    Bough bough;
    Reach* reach;

    Tracer movedTo(Drawing moved) const {
        Tracer made = cast(Tracer) this;
        made.pen = moved;
        return made;
    }

    double unit() const {
        return pen.rollUnit();
    }

    Tracer forward(double cells) const {
        return movedTo(pen.forward(cells));
    }

    Tracer rolled(double degrees) const {
        return movedTo(pen.roll(degrees));
    }

    Tracer tilted(double degrees) const {
        return movedTo(pen.turn(0, degrees));
    }

    Tracer wandered(double yaw, double pitch) const {
        return movedTo(pen.turn(yaw, pitch));
    }

    Tracer steered(double elevation, double rate) const {
        return movedTo(pen.lift(clamped(elevation - pen.rise(), -rate, rate)));
    }

    Tracer limb(Material material, double cells, double from, double to) const {
        Tracer made = movedTo(pen.forward(cells));
        if (made.reach !is null) {
            made.reach.keep(made.plan.site, made.pen.pen);
        }
        return made;
    }

    void leafy(Material material, double cells, double radius) const {
    }

    Tracer towards(Bough aim) const {
        Tracer made = movedTo(pen);
        made.bough = aim;
        return made;
    }

    Tracer begun(double length, double radius) const {
        Tracer made = movedTo(pen);
        assert(made.plan.count < MOST_TRACED);
        made.reach = &made.plan.reaches[made.plan.count];
        made.plan.count += 1;
        *made.reach = Reach.init;
        made.reach.bough = bough;
        made.reach.length = length;
        made.reach.radius = radius;
        made.reach.keep(made.plan.site, made.pen.pen);
        return made;
    }

    Skipper deeper() const {
        return Skipper(pen);
    }
}

enum ulong END_SALT = 0x454E4454;
enum ulong END_AT_SALT = 0x454E4441;
enum ulong SPLIT_SALT = 0x53504C54;
enum ulong THIRD_SALT = 0x54485244;
enum int LOWEST_END = 4;
enum int END_CHOICES = 4;
enum double THIRD_ODDS = 0.3;
enum double SPLIT_ANGLE = 35;
enum double SPLIT_RADIUS = 0.7;
enum double SPLIT_LENGTH = 1.5;
enum double SPLIT_RISE = 70;
enum double SPLIT_STEER = 6;
enum uint SPLIT_LIMBS = 3;
enum double CROWN_LENGTH = 0.6;
enum double CROWN_ANGLE = 45;
enum uint CROWN_LIMBS = 5;

struct Growth {
    ulong tree;
    int ground;
    const(GreatTree)* shape;
}

Growth growthOf(const(Api)* api, ref const Risen risen, const(GreatTree)* shape) {
    return Growth(probeFootHash(api, risen), risen.ground, shape);
}

int segmentAbove()(Growth growth, double edge) {
    return cast(int)(growth.ground / edge);
}

bool isEnding()(Growth growth) {
    return !(roll(growth.tree, END_SALT) < growth.shape.endless);
}

int endSegment()(Growth growth, double edge) {
    return segmentAbove(growth, edge) + LOWEST_END + cast(int)(mixed(growth.tree, END_AT_SALT) % END_CHOICES);
}

bool isGrownAt()(Growth growth, int index, double edge) {
    return !isEnding(growth) || index <= endSegment(growth, edge);
}

bool isSplitAt()(Growth growth, int index, double edge) {
    return index > segmentAbove(growth, edge) && roll(mixed(growth.tree, index), SPLIT_SALT) < growth.shape.splits && !(isEnding(growth) && index >= endSegment(growth, edge));
}

bool hasThirdTrunk()(ulong salt) {
    return roll(salt, THIRD_SALT) < THIRD_ODDS;
}

double limbRoll(Trunk trunk, Drawing pen, double firstRoll, uint limb, uint limbs) {
    final switch (trunk) {
        case Trunk.bare:
            return firstRoll + (limb + 1) * GOLDEN_ANGLE;
        case Trunk.climbed:
            return limb * HALF_TURN / (limbs - 1) + pen.pickBetween(-LIMB_DRIFT, LIMB_DRIFT);
    }
}

void crown(Hand)(Hand top, double radius, double edge, ref const GreatTree shape) {
    double spin = FULL_TURN * top.unit();
    foreach (limb; 0 .. CROWN_LIMBS) {
        Hand fork = top.towards(Bough.crown).rolled(spin + (limb + 1) * GOLDEN_ANGLE).tilted(CROWN_ANGLE);
        bough(fork, shape, 1, CROWN_LENGTH * edge, radius * shape.limbs.items[1].width);
    }
}

void splitFrom(Hand)(Hand pen, double radius, double edge, ulong salt, ref const GreatTree shape) {
    const(Limbs)* limbs = &shape.limbs.items[1];
    uint trunks = 1;
    if (hasThirdTrunk(salt)) {
        trunks = 2;
    }
    double spin = FULL_TURN * pen.unit();
    foreach (other; 0 .. trunks) {
        double length = SPLIT_LENGTH * edge;
        uint steps = cast(uint) ceil(length / STEP);
        double from = radius * SPLIT_RADIUS;
        Hand side = pen.rolled(spin + other * FULL_TURN / trunks).tilted(SPLIT_ANGLE).begun(length, from);
        uint limb = 0;
        foreach (index; 0 .. steps) {
            double was = from * (1 - 0.5 * cast(double) index / steps);
            double to = from * (1 - 0.5 * (index + 1.0) / steps);
            side = side.limb(shape.wood, length / steps, was, to).steered(SPLIT_RISE, SPLIT_STEER);
            while (limb < SPLIT_LIMBS && (limb + 1.0) / (SPLIT_LIMBS + 1) <= (index + 1.0) / steps) {
                limb += 1;
                bough(forkedFrom(side, *limbs, limb * limbs.around), shape, 1, limbs.length * edge * (1 - limbs.shorter * side.unit()), to * limbs.width);
            }
        }
        crown(side, from / 2, edge, shape);
    }
}

double clearedLimb(double clear, double degrees) {
    return clear / sin(degrees * RADIANS_PER_DEGREE);
}

Hand cleared(Hand)(Hand fork, double length, double radius, Material bark) {
    Hand pen = fork.begun(length, radius);
    uint steps = cast(uint) ceil(length / STEP);
    foreach (_; 0 .. steps) {
        pen = pen.limb(bark, length / steps, radius, radius);
    }
    return pen;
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

void sideLimb(Hand)(Hand pen, double turn, double tilt, double clear, double radius, double edge, ref const GreatTree shape) {
    Hand fork = pen.rolled(turn).tilted(tilt);
    if (clear > 0) {
        fork = cleared(fork, clearedLimb(clear, tilt), radius, shape.wood);
    }
    bough(fork, shape, 1, shape.limbs.items[1].length * edge * (1 - shape.limbs.items[1].shorter * pen.unit()), radius);
}

void segmentBy(Hand)(Hand foot, int index, Growth growth, double edge, Trunk trunk, double clear, const(double)[] keptRolls) {
    const(GreatTree)* shape = growth.shape;
    int ground = growth.ground;
    double bottom = index * edge;
    double start = higherOf(0.0, ground - TRUNK_SINK - bottom);
    if (start < edge && isGrownAt(growth, index, edge)) {
        const(Limbs)* limbs = &shape.limbs.items[1];
        Hand pen = foot.towards(Bough.limb).forward(start);
        uint steps = cast(uint) ceil((edge - start) / STEP);
        double step = (edge - start) / steps;
        double spin = FULL_TURN * pen.unit();
        uint limb = 0;
        foreach (stepIndex; 0 .. steps) {
            double height = start + stepIndex * step;
            double above = bottom + height - ground;
            if (above <= ROOT_HEIGHT && above + step > ROOT_HEIGHT) {
                rootsOf(pen.deeper(), *shape, shape.girth);
            }
            pen = pen.limb(shape.wood, step, shape.girthAt(above), shape.girthAt(above + step));
            if (height < edge / 2 && height + step >= edge / 2 && isSplitAt(growth, index, edge)) {
                splitFrom(pen, shape.girthAt(above + step), edge, mixed(growth.tree, index), *shape);
            }
            while (limb < limbs.count && (limb + 1.0) / (limbs.count + 1) * edge <= height + step) {
                double along = (limb + 1.0) / (limbs.count + 1);
                if (bottom + along * edge - ground >= BARE_HEIGHT) {
                    double tilt = pen.pen.pickBetween(limbs.angle - limbs.spread, limbs.angle + limbs.spread);
                    double limbTurn = limbRoll(trunk, pen.pen, spin, limb, limbs.count);
                    if (!isRollKept(limbTurn, keptRolls)) {
                        sideLimb(pen, limbTurn, tilt, clear, shape.girthAt(above + step) * limbs.width, edge, *shape);
                    }
                }
                limb += 1;
            }
        }
        if (isEnding(growth) && index == endSegment(growth, edge)) {
            crown(pen, shape.girthAt(bottom + edge - ground), edge, *shape);
        }
    }
}

void segment(Turtle base, int index, Growth growth, Trunk trunk, double clear, const(double)[] keptRolls) {
    segmentBy(Painter(base.openPen()), index, growth, base.edgeCells(), trunk, clear, keptRolls);
}

Plan* planned(Turtle base, int index, Growth growth, Trunk trunk, double clear, const(double)[] keptRolls, Plan* plan) {
    *plan = Plan.init;
    plan.site = base.openPen().pen;
    segmentBy(Tracer(base.openPen(), plan), index, growth, base.edgeCells(), trunk, clear, keptRolls);
    foreach (ref reach; plan.reaches[0 .. plan.count]) {
        reach.measureSpread();
    }
    return plan;
}
