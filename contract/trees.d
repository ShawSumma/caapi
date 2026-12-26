module contract.trees;

import core.stdc.math : ceil, cos, exp, sin;
import contract.binding : List;
import contract.material : Material;

enum uint MOST_LIMB_ORDERS = 5;
enum uint MOST_FORKS = 12;
enum double GROWN_STEP = 3;
enum double THINNEST_LIMB = 0.7;
enum double SUNK_CELLS = 2;
enum double FORK_EARLY = 0.2;
enum double FORK_LATE = 0.8;
enum double WHOLE_TURN = 360;
enum double RIGHT_ANGLE = 90;
enum double RADIANS = 3.14159265358979323846 / 180;

enum Of : ubyte {
    wood,
    leaves,
}

struct Limbs {
    uint count = 1;
    double from = 0;
    double to = 1;
    double around = 137.5;
    double angle = 0;
    double spread = 0;
    double length = 1;
    double shorter = 0;
    double width = 1;
    double tip = 1;
    double wander = 0;
    double elevation = 0;
    double steer = 0;
    double leafFrom = 0;
    double twigLeaves = 0;
    double tipLeaves = 0;
    Of made;

    bool isBent() const {
        return wander > 0 || steer > 0;
    }

    double largestLeaves() const {
        if (twigLeaves > tipLeaves) {
            return twigLeaves;
        } else {
            return tipLeaves;
        }
    }
}

struct GreatTree {
    Material wood;
    Material leaves;
    double leastTrunk = 1;
    double mostTrunk = 1;
    double girth = 1;
    double flare = 0;
    double flareHeight = 1;
    double uneven = 0;
    double endless = 0;
    double splits = 0;
    List!(Limbs, MOST_LIMB_ORDERS) limbs;
    List!(Limbs, 1) roots;

    Material of(Of made) const {
        final switch (made) {
            case Of.wood:
                return wood;
            case Of.leaves:
                return leaves;
        }
    }

    double girthAt(double above) const {
        double clear = above;
        if (clear < 0) {
            clear = 0;
        }
        return girth + flare * exp(-clear / flareHeight);
    }

    double leafReach() const {
        double widest = 0;
        foreach (ref order; limbs.items[0 .. limbs.count]) {
            if (order.largestLeaves() > widest) {
                widest = order.largestLeaves();
            }
        }
        return widest * (1 + uneven);
    }

    double limbReach(double aside) const {
        double farthest = 0;
        double length = 1;
        foreach (index, ref order; limbs.items[0 .. limbs.count]) {
            if (index > 0) {
                length *= order.length;
                double share = 1;
                if (index == 1 && !order.isBent()) {
                    share = largestCosine(order.angle - order.spread - aside, order.angle + order.spread - aside);
                }
                farthest += length * share;
            }
        }
        return farthest;
    }

    double reach() const {
        return mostTrunk * (1 + limbReach(0)) + leafReach();
    }

    double spread() const {
        return girth + mostTrunk * limbReach(RIGHT_ANGLE) + leafReach();
    }

    uint strokes() const {
        uint total = 0;
        uint bearing = 1;
        double length = mostTrunk;
        foreach (index, ref order; limbs.items[0 .. limbs.count]) {
            if (index > 0) {
                bearing *= order.count;
                length *= order.length;
            }
            uint each = stepsOf(order, length);
            if (order.twigLeaves > 0) {
                each *= 2;
            }
            total += bearing * (each + 1);
        }
        foreach (ref root; roots.items[0 .. roots.count]) {
            total += root.count * stepsOf(root, girth * root.length);
        }
        return total;
    }
}

double largestCosine(double low, double high) {
    if (low < 0 && high > 0) {
        return 1;
    } else {
        double first = cos(low * RADIANS);
        double second = cos(high * RADIANS);
        double larger = first;
        if (second > larger) {
            larger = second;
        }
        if (larger < 0) {
            larger = 0;
        }
        return larger;
    }
}

uint stepsOf(ref const Limbs shape, double length) {
    if (shape.isBent() && length > GROWN_STEP) {
        return cast(uint) ceil(length / GROWN_STEP);
    } else {
        return 1;
    }
}

double thicker(double radius) {
    if (radius < THINNEST_LIMB) {
        return THINNEST_LIMB;
    } else {
        return radius;
    }
}

double within(double value, double most) {
    if (value > most) {
        return most;
    } else if (value < -most) {
        return -most;
    } else {
        return value;
    }
}

double apartFrom(double middle, double away, double unit) {
    return middle + away * (2 * unit - 1);
}

struct Forks {
    double[MOST_FORKS] places;
    uint count;
    double spin = 0;

    static Forks of(Pen)(Pen pen, ref const GreatTree tree, uint order) {
        Forks made;
        if (order < tree.limbs.count) {
            const(Limbs)* shape = &tree.limbs.items[order];
            made.spin = WHOLE_TURN * pen.unit();
            made.count = shape.count;
            foreach (fork; 0 .. shape.count) {
                double early = FORK_EARLY + (FORK_LATE - FORK_EARLY) * pen.unit();
                made.places[fork] = shape.from + (shape.to - shape.from) * (fork + 1 - early) / shape.count;
            }
        }
        return made;
    }
}

Pen forkedFrom(Pen)(Pen pen, ref const Limbs shape, double around) {
    return pen.rolled(around).tilted(apartFrom(shape.angle, shape.spread, pen.unit()));
}

Pen bentBy(Pen)(Pen pen, ref const Limbs shape) {
    if (!shape.isBent()) {
        return pen;
    } else {
        double yaw = apartFrom(0, shape.wander, pen.unit());
        double pitch = apartFrom(0, shape.wander, pen.unit());
        return pen.wandered(yaw, pitch).steered(shape.elevation, shape.steer);
    }
}

void bough(Pen)(Pen start, ref const GreatTree tree, uint order, double length, double radius) {
    const(Limbs)* shape = &tree.limbs.items[order];
    uint steps = stepsOf(*shape, length);
    double tip = thicker(radius * shape.tip);
    Forks forks = Forks.of(start, tree, order + 1);
    uint fork = 0;
    Pen pen = start.begun(length, radius);
    foreach (index; 0 .. steps) {
        double before = cast(double) index / steps;
        double done = (index + 1.0) / steps;
        Pen from = pen;
        pen = pen.limb(tree.of(shape.made), length / steps, radius + (tip - radius) * before, radius + (tip - radius) * done);
        if (shape.twigLeaves > 0 && done > shape.leafFrom) {
            double bare = 0;
            if (before < shape.leafFrom) {
                bare = shape.leafFrom - before;
            }
            from.forward(bare * length).leafy(tree.leaves, (done - before - bare) * length, apartFrom(shape.twigLeaves, shape.twigLeaves * tree.uneven, pen.unit()));
        }
        while (fork < forks.count && !(forks.places[fork] > done)) {
            const(Limbs)* next = &tree.limbs.items[order + 1];
            double place = forks.places[fork];
            fork += 1;
            typeof(from.deeper()) side = forkedFrom(from.forward((place - before) * length).deeper(), *next, forks.spin + fork * next.around);
            bough(side, tree, order + 1, length * next.length * (1 - next.shorter * place), thicker((radius + (tip - radius) * place) * next.width));
        }
        pen = bentBy(pen, *shape);
    }
    if (shape.tipLeaves > 0) {
        pen.leafy(tree.leaves, 0, apartFrom(shape.tipLeaves, shape.tipLeaves * tree.uneven, pen.unit()));
    }
}

void rootsOf(Pen)(Pen base, ref const GreatTree tree, double radius) {
    foreach (ref shape; tree.roots.items[0 .. tree.roots.count]) {
        double spin = WHOLE_TURN * base.unit();
        double length = radius * shape.length;
        uint steps = stepsOf(shape, length);
        foreach (root; 0 .. shape.count) {
            Pen pen = forkedFrom(base, shape, spin + root * shape.around);
            foreach (index; 0 .. steps) {
                double from = radius * shape.width * (1 + (shape.tip - 1) * index / steps);
                double to = radius * shape.width * (1 + (shape.tip - 1) * (index + 1) / steps);
                pen = bentBy(pen.limb(tree.of(shape.made), length / steps, thicker(from), thicker(to)), shape);
            }
        }
    }
}

void grownTree(Pen)(Pen foot, ref const GreatTree tree) {
    double trunk = tree.leastTrunk + (tree.mostTrunk - tree.leastTrunk) * foot.unit();
    rootsOf(foot, tree, tree.girth);
    if (tree.flare > 0) {
        foot.forward(-SUNK_CELLS).limb(tree.wood, SUNK_CELLS + tree.flareHeight, tree.girth + tree.flare, tree.girth);
    }
    bough(foot.forward(-SUNK_CELLS), tree, 0, trunk + SUNK_CELLS, tree.girth);
}
