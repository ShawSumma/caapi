module plugins.canopy.limbs;

import core.stdc.math : sin;
import common.worldgen.greattree : GreatTree, Limbs, bough, forkedFrom;
import plugins.canopy.plan : Joint, Materials, raised;
import plugins.tree.tree : Painter;
import plugins.turtle.patch : Aimed, aimedAt;
import plugins.turtle.turtle : Drawing, FULL_TURN, GOLDEN_ANGLE, PI, QUARTER_TURN, between;

enum uint LIMB_PIECES = 4;
enum double LIMB_WANDERS = 5;
enum double LIMB_BOWS = 2.5;
enum double LIMB_OVERLAP = 0.6;
enum ulong WANDER_SALT = 0x5741_4E44;
enum ulong BOW_SALT = 0x424F_5753;
enum ulong SPIN_SALT = 0x5350_494E;
enum ulong LONG_SALT = 0x4C4F_4E47;
enum double SIDE_FROM = 0.55;
enum double SIDE_WIDTH = 0.55;
enum double LEAST_SIDE = 0.6;
enum double SIDE_CELLS = 15;

struct Curve {
    Drawing start;
    double cells = 0;
    double fromHeight = 0;
    double toHeight = 0;
    double aside = 0;
    double bow = 0;

    static Curve of(ref const Joint from, ref const Joint to, ulong hash, double cell) {
        Aimed line = aimedAt(from.seat, to.seat, cell);
        return Curve(line.pen, line.cells, from.height, to.height, between(hash, WANDER_SALT, -LIMB_WANDERS, LIMB_WANDERS), between(hash, BOW_SALT, 0, LIMB_BOWS));
    }

    Drawing at(double share) const {
        double swing = sin(PI * share);
        return raised(start.forward(share * cells).turn(QUARTER_TURN, 0).forward(aside * swing), fromHeight + (toHeight - fromHeight) * share + bow * swing);
    }
}

void limb(Joint from, Joint to, ulong hash, double cell, ref const Materials materials) {
    Curve curve = Curve.of(from, to, hash, cell);
    Drawing pen = curve.at(0);
    double spin = between(hash, SPIN_SALT, 0, FULL_TURN);
    foreach (piece; 0 .. LIMB_PIECES) {
        double done = (piece + 1.0) / LIMB_PIECES;
        Drawing next = curve.at(done);
        Aimed aim = aimedAt(pen, next, cell);
        double before = from.girth + (to.girth - from.girth) * piece / LIMB_PIECES;
        double after = from.girth + (to.girth - from.girth) * done;
        aim.pen.limbFilled(materials.limb, aim.cells + LIMB_OVERLAP, before, after);
        if (piece > 0) {
            side(aim, spin + piece * GOLDEN_ANGLE, before, between(hash, LONG_SALT + piece, LEAST_SIDE, 1), materials.crown);
        }
        pen = next;
    }
}

void side(Aimed along, double around, double girth, double share, ref const GreatTree tree) {
    const(Limbs)* shape = &tree.limbs.slice()[1];
    Painter start = Painter(along.pen.forward(along.cells * SIDE_FROM));
    bough(forkedFrom(start, *shape, around), tree, 1, SIDE_CELLS * share, girth * SIDE_WIDTH);
}

