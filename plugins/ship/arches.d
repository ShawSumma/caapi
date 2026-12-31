module plugins.ship.arches;

import common.worldgen.greattree : GreatTree, Limbs, bough, forkedFrom;
import common.worldgen.site : SitePart;
import plugins.tree.tree : Painter;
import plugins.turtle.turtle : CORNER_WAYS, Drawing, FULL_TURN, GOLDEN_ANGLE, QUARTER_TURN, Turtle, aroundCorner, between, roll;

enum ulong SEED_SALT = 0x4152_4348_5345;
enum ulong SECOND_SALT = 0x4152_4348_324E;
enum ulong HEADING_SALT = 0x4152_4348_4844;
enum ulong LENGTH_SALT = 0x4152_4348_4C4E;
enum ulong LEAVES_SALT = 0x4152_4348_4C56;
enum double SEED_ODDS = 0.02;
enum int GROVE_EDGES = 2;
enum double SECOND_ODDS = 0.5;
enum double LEAST_ARCH = 60;
enum double MOST_ARCH = 120;
enum double ARCH_STEP = 3;
enum double LEAVES_AT = 72;
enum double LANDS_AT = -80;
enum double SUNK = 5;
enum double GIRTH_RISING = 3.4;
enum double GIRTH_LANDING = 1.8;
enum uint BOUGH_EVERY = 3;
enum uint BARE_STEPS = 4;
enum double BOUGH_CELLS = 14;
enum double BOUGH_WIDTH = 0.5;

bool isArchSeed()(ulong vertex) {
    return roll(vertex, SEED_SALT) < SEED_ODDS;
}

bool isNearSeed(Turtle corner, int edges) {
    if (isArchSeed(corner.probeHash(SitePart.vertex))) {
        return true;
    } else if (edges == 0) {
        return false;
    } else {
        Turtle[CORNER_WAYS] ways = aroundCorner(corner);
        uint index = 0;
        while (index < CORNER_WAYS && !isNearSeed(ways[index].forward(1).rebased(), edges - 1)) {
            index += 1;
        }
        return index < CORNER_WAYS;
    }
}

bool isArchGrove(Turtle corner) {
    return isNearSeed(corner, GROVE_EDGES);
}

void arches(Turtle corner, ref const GreatTree tree) {
    ulong vertex = corner.probeHash(SitePart.vertex);
    double heading = between(vertex, HEADING_SALT, 0, FULL_TURN);
    archLimb(corner, vertex, heading, tree);
    if (roll(vertex, SECOND_SALT) < SECOND_ODDS) {
        archLimb(corner, vertex + 1, heading + GOLDEN_ANGLE, tree);
    }
}

void archLimb(Turtle corner, ulong hash, double heading, ref const GreatTree tree) {
    double relief = corner.probeRelief();
    Drawing pen = corner.openPen().lift(QUARTER_TURN).forward(relief - SUNK).roll(heading).turn(0, QUARTER_TURN - LEAVES_AT);
    uint steps = cast(uint)(between(hash, LENGTH_SALT, LEAST_ARCH, MOST_ARCH) / ARCH_STEP);
    const(Limbs)* shape = &tree.limbs.slice()[1];
    uint index = 0;
    while (index < steps && !(index > steps / 2 && pen.height() < pen.relief() - SUNK)) {
        double before = cast(double) index / steps;
        double done = (index + 1.0) / steps;
        double girth = GIRTH_RISING + (GIRTH_LANDING - GIRTH_RISING) * before;
        if (index >= BARE_STEPS && index + BARE_STEPS < steps && index % BOUGH_EVERY == 0) {
            bough(forkedFrom(Painter(pen), *shape, between(hash, LEAVES_SALT + index, 0, FULL_TURN)), tree, 1, BOUGH_CELLS, girth * BOUGH_WIDTH);
        }
        pen = pen.limb(tree.wood, ARCH_STEP, girth, GIRTH_RISING + (GIRTH_LANDING - GIRTH_RISING) * done);
        pen = pen.lift(LEAVES_AT + (LANDS_AT - LEAVES_AT) * done - pen.rise());
        index += 1;
    }
}
