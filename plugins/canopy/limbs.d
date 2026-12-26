module plugins.canopy.limbs;

import core.stdc.math : sin;
import contract.api : Api;
import contract.grounds : Risen;
import contract.material : Material;
import contract.site : Site, Span;
import contract.trees : GreatTree, Limbs, bough, forkedFrom, rootsOf;
import plugins.canopy.plan : Joint, Materials, raised;
import plugins.tree.tree : Painter;
import plugins.turtle.patch : Aimed, aimedAt;
import plugins.turtle.turtle : Drawing, FULL_TURN, GOLDEN_ANGLE, PI, QUARTER_TURN, Turtle, between, boxOf;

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
enum double TUFT_RISE = 3;
enum double TUFT_RADIUS = 5;
enum uint TUFTS = 4;
enum double TUFT_ASIDE = 6;
enum int TRUNK_SEGMENTS = 9;
enum int ROOTED_SEGMENT = -8;
enum double TRUNK_TOP = 14;
enum double TRUNK_TOP_SHARE = 0.75;
enum double TRUNK_WIDENS = 0.2;
enum Span SHAFT = Span(-1, 0);
enum int CLEFT_LOW = 4;
enum int CLEFT_HIGH = 22;
enum double OUT_FROM = 3;
enum double OUT_TURN = 45;
enum double OUT_TILT = 13;
enum double OUT_CELLS = 30;
enum double OUT_HEAD = 4;
enum double OUT_GIRTH = 1.6;
enum double GREAT_LIMB_LOW = 3;
enum double GREAT_LIMB_GAP = 3;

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

void limb(ref const Joint from, ref const Joint to, ulong hash, double cell, ref const Materials materials) {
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
    const(Limbs)* shape = &tree.limbs.items[1];
    Painter start = Painter(along.pen.forward(along.cells * SIDE_FROM));
    bough(forkedFrom(start, *shape, around), tree, 1, SIDE_CELLS * share, girth * SIDE_WIDTH);
}

void tufts(ref const Joint joint, ulong hash, ref const Materials materials) {
    foreach (tuft; 0 .. TUFTS) {
        double turn = between(hash, SPIN_SALT + tuft, 0, FULL_TURN);
        double away = between(hash, LONG_SALT + tuft, 0, TUFT_ASIDE);
        raised(joint.seat.turn(turn, 0).forward(away), joint.height + TUFT_RISE).leaves(materials.leaves, between(hash, BOW_SALT + tuft, TUFT_RADIUS / 2, TUFT_RADIUS));
    }
}

double trunkGirth(ref const GreatTree tree, double depth, double edge) {
    return tree.girth + TRUNK_WIDENS * depth / edge;
}

void trunkTile(const(Api)* api, Site base, ref const Risen risen, ref const(Materials*) materials) {
    const(GreatTree)* tree = &materials.trunk;
    Turtle tower = Turtle(api, base);
    double edge = tower.edgeCells();
    double depth = -risen.segment * edge;
    Painter foot = Painter(tower.openPen());
    if (risen.segment == 0) {
        foot.limb(tree.wood, TRUNK_TOP, tree.girth, tree.girth * TRUNK_TOP_SHARE);
        wayOut(tower, *materials);
    } else if (risen.segment >= -TRUNK_SEGMENTS) {
        foot.limb(tree.wood, edge, trunkGirth(*tree, depth, edge), trunkGirth(*tree, depth - edge, edge));
        const(Limbs)* shape = &tree.limbs.items[1];
        uint count = shape.count >> (-risen.segment - 1);
        double spin = foot.unit() * FULL_TURN;
        foreach (index; 0 .. count) {
            Painter from = foot.forward(edge - GREAT_LIMB_LOW - index * GREAT_LIMB_GAP);
            bough(forkedFrom(from, *shape, spin + index * shape.around), *tree, 1, shape.length * edge * (1 - shape.shorter * foot.unit()), tree.girth * shape.width);
        }
        if (risen.segment == ROOTED_SEGMENT) {
            rootsOf(foot, *tree, trunkGirth(*tree, depth, edge));
        }
        shaft(tower, risen.segment, *materials);
    }
}

void shaft(Turtle tower, int segment, ref const Materials materials) {
    tower.paint(materials.vine, boxOf(SHAFT, SHAFT, Span(0, tower.edgeCells() - 1)));
    if (segment == -TRUNK_SEGMENTS) {
        tower.paint(Material.none, boxOf(Span(SHAFT.high + 1, tower.column().high), SHAFT, Span(CLEFT_LOW, CLEFT_HIGH)));
    }
}

void wayOut(Turtle tower, ref const Materials materials) {
    Drawing pen = tower.openPen().forward(-OUT_FROM).roll(OUT_TURN).turn(0, OUT_TILT);
    pen.limbBuilt(materials.vine, OUT_CELLS, OUT_GIRTH, OUT_GIRTH).limbBuilt(Material.none, OUT_HEAD, OUT_GIRTH, OUT_GIRTH);
}
