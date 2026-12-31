module plugins.tree.tree;

import core.stdc.math : acosh, ceil, fabs, fmod, sin;
import base.maybe : MaybeIndex;
import base.own : Own;
import common.material : Material;
import common.worldgen.api : Api;
import common.worldgen.greattree : GreatTree, Limbs, bough, forkedFrom, rootsOf;
import common.worldgen.grounds : Heights, Risen;
import common.worldgen.site : Limb, Pen, Profile;
import plugins.turtle.lorentz : applied, inverted, minkowski;
import plugins.turtle.turtle : Drawing, FULL_TURN, GOLDEN_ANGLE, RADIANS_PER_DEGREE, TIME_COLUMN, TURN_TREADS, Turtle, clamped, higherOf, mixed, probeFootHash, roll;

enum Heights TREE_HEIGHTS = Heights(-double.infinity, 1.5);

enum double STEP = 3;
enum double TRUNK_SINK = 12;
enum double ROOT_HEIGHT = 3;
enum double BARE_HEIGHT = 10;
enum double OVER_STAIR = 8.5;

enum Bough : ubyte {
    limb,
    crown,
}

struct Reach {
    Own!(double[4]) points;
    Bough bough;
    double length = 0;
    double radius = 0;
    double[4] middle = 0;
    double spread = 0;

    void keep(ref const Pen site, ref const Pen pen) {
        points.add(inSite(site, pen));
    }

    void measureSpread() {
        middle = points.at(points.count / 2);
        spread = 0;
        foreach (ref point; points.slice()) {
            spread = higherOf(spread, acosh(higherOf(1.0, -minkowski(middle, point))));
        }
    }
}

struct Plan {
    Pen site;
    Own!Reach reaches;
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
    MaybeIndex!uint reach;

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
        if (reach.exists) {
            made.plan.reaches.reach(reach.value).keep(made.plan.site, made.pen.pen);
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
        made.reach = MaybeIndex!uint.of(made.plan.reaches.count);
        Reach* begun = &made.plan.reaches.reach(made.plan.reaches.count);
        begun.bough = bough;
        begun.length = length;
        begun.radius = radius;
        begun.keep(made.plan.site, made.pen.pen);
        return made;
    }

    Skipper deeper() const {
        return Skipper(pen);
    }
}

enum ulong SPLIT_SALT = 0x53504C54;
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

bool isSplitAt()(Growth growth, int index, double edge) {
    return index > segmentAbove(growth, edge) && roll(mixed(growth.tree, index), SPLIT_SALT) < growth.shape.splits;
}

double turnOverStair(double height) {
    return (height - OVER_STAIR) * FULL_TURN / TURN_TREADS;
}

struct Arc {
    double turn = 0;
    double half = 0;

    bool holds(double other) const {
        return rollsApart(turn, other) < half;
    }
}

struct Room {
    double clear = 0;
    double bareFrom = 0;
    double bareTo = 0;
    Arc vine;
    Arc rainbow;

    bool isOpenAt(double height, double turn) const {
        return !(height > bareFrom && height < bareTo) && !vine.holds(turn) && !rainbow.holds(turn);
    }
}

void crown(Hand)(Hand top, double radius, double edge, ref const GreatTree shape) {
    double spin = FULL_TURN * top.unit();
    foreach (limb; 0 .. CROWN_LIMBS) {
        Hand fork = top.towards(Bough.crown).rolled(spin + (limb + 1) * GOLDEN_ANGLE).tilted(CROWN_ANGLE);
        bough(fork, shape, 1, CROWN_LENGTH * edge, radius * shape.limbs.at(1).width);
    }
}

void splitFrom(Hand)(Hand pen, double turn, double radius, double edge, ref const GreatTree shape) {
    const(Limbs)* limbs = &shape.limbs.slice()[1];
    double length = SPLIT_LENGTH * edge;
    uint steps = cast(uint) ceil(length / STEP);
    double from = radius * SPLIT_RADIUS;
    Hand side = pen.rolled(turn).wandered(SPLIT_ANGLE, 0).begun(length, from);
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

double rollsApart(double one, double other) {
    double apart = fmod(fabs(one - other), FULL_TURN);
    if (apart > FULL_TURN / 2) {
        return FULL_TURN - apart;
    } else {
        return apart;
    }
}

void sideLimb(Hand)(Hand pen, double turn, double tilt, double clear, double radius, double edge, ref const GreatTree shape) {
    Hand fork = cleared(pen.rolled(turn).wandered(tilt, 0), clearedLimb(clear, tilt), radius, shape.wood);
    bough(fork, shape, 1, shape.limbs.at(1).length * edge * (1 - shape.limbs.at(1).shorter * pen.unit()), radius);
}

void segmentBy(Hand)(Hand foot, int index, Growth growth, double edge, ref const Room room) {
    const(GreatTree)* shape = growth.shape;
    int ground = growth.ground;
    double bottom = index * edge;
    double start = higherOf(0.0, ground - TRUNK_SINK - bottom);
    if (start < edge) {
        const(Limbs)* limbs = &shape.limbs.slice()[1];
        Hand pen = foot.towards(Bough.limb).forward(start);
        uint steps = cast(uint) ceil((edge - start) / STEP);
        double step = (edge - start) / steps;
        uint limb = 0;
        foreach (stepIndex; 0 .. steps) {
            double height = start + stepIndex * step;
            double above = bottom + height - ground;
            if (above <= ROOT_HEIGHT && above + step > ROOT_HEIGHT) {
                rootsOf(pen.deeper(), *shape, shape.girth);
            }
            pen = pen.limb(shape.wood, step, shape.girthAt(above), shape.girthAt(above + step));
            double splitTurn = turnOverStair(height + step);
            if (height < edge / 2 && height + step >= edge / 2 && isSplitAt(growth, index, edge) && room.isOpenAt(height + step, splitTurn)) {
                splitFrom(pen, splitTurn, shape.girthAt(above + step), edge, *shape);
            }
            while (limb < limbs.count && (limb + 1.0) / (limbs.count + 1) * edge <= height + step) {
                double along = (limb + 1.0) / (limbs.count + 1) * edge;
                double turn = turnOverStair(along);
                double tilt = pen.pen.pickBetween(limbs.angle - limbs.spread, limbs.angle + limbs.spread);
                if (bottom + along - ground >= BARE_HEIGHT && room.isOpenAt(along, turn)) {
                    sideLimb(pen, turn, tilt, room.clear, shape.girthAt(above + step) * limbs.width, edge, *shape);
                }
                limb += 1;
            }
        }
    }
}

void segment(Turtle base, int index, Growth growth, ref const Room room) {
    segmentBy(Painter(base.openPen()), index, growth, base.edgeCells(), room);
}

Plan* planned(Turtle base, int index, Growth growth, ref const Room room, Plan* plan) {
    *plan = Plan.init;
    plan.site = base.openPen().pen;
    segmentBy(Tracer(base.openPen(), plan), index, growth, base.edgeCells(), room);
    foreach (traced; 0 .. plan.reaches.count) {
        plan.reaches.reach(traced).measureSpread();
    }
    return plan;
}
