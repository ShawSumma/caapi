module plugins.connector.dress;

import common.material : Material;
import common.worldgen.greattree : GreatTree, Limbs, bough, forkedFrom, rootsOf;
import common.worldgen.site : Rhythm, Span;
import plugins.connector.settings : HALF_WIDTH;
import plugins.tree.tree : Painter;
import plugins.turtle.turtle : Drawing, FULL_TURN, HALF_TURN, Rows, STORY, TURN_TREADS, Turtle, at, boxOf, floorMod, ringRows, wedgeRows;

enum int TRUNK_HALF = HALF_WIDTH + 1;
enum Span TRUNK_COLUMN = Span(-TRUNK_HALF - 1, TRUNK_HALF);
enum double FURROW_DEPTH = 1;
enum int FURROW_EVERY = 9;
enum int FURROW_SPAN = 6;
immutable uint[5] FURROWS = [1, 6, 11, 15, 20];
enum int ROOT_HEIGHT = 2;
enum int BOUGH_FIRST = 9;
enum int BOUGH_EVERY = 4;
enum int LEAST_GROWN = 14;
enum Span LAMP_WIDE = Span(-1, 0);
enum int LAMP_EVERY = 2 * STORY;

enum End : ubyte {
    lower,
    upper,
}

struct Half {
    Span z;
    int floor;
    End end;
}

Rhythm band(Half half, int row, int span) {
    final switch (half.end) {
        case End.lower:
            return Rhythm(STORY, floorMod(half.floor + row, STORY), span);
        case End.upper:
            return Rhythm(STORY, floorMod(half.floor - row - span + 1, STORY), span);
    }
}

Span roomsOf(Half half) {
    final switch (half.end) {
        case End.lower:
            return Span(half.z.low + 1, half.z.high);
        case End.upper:
            return Span(half.z.low, half.z.high - 1);
    }
}

int lengthOf(Half half) {
    return half.z.high - half.z.low;
}

void trunk(Turtle tower, Half half, ref const GreatTree tree) {
    Rows body = ringRows(TRUNK_COLUMN, 0, tree.girth);
    tower.paintRows(tree.wood, body, half.z);
    Rows[TURN_TREADS] wedges = wedgeRows(TRUNK_COLUMN, tree.girth - FURROW_DEPTH, tree.girth);
    foreach (index, wedge; FURROWS) {
        tower.paintRows(Material.none, wedges[wedge], half.z, Rhythm(FURROW_EVERY, floorMod(half.floor + 5 * cast(int) index, FURROW_EVERY), FURROW_SPAN));
    }
}

Drawing growingFrom(Turtle tower, Half half) {
    final switch (half.end) {
        case End.lower:
            return tower.openPen().forward(half.floor);
        case End.upper:
            return tower.openPen().forward(half.floor + 1).turn(0, HALF_TURN);
    }
}

void boughs(Turtle tower, Half half, ref const GreatTree tree) {
    int length = lengthOf(half);
    if (length >= LEAST_GROWN) {
        Painter foot = Painter(growingFrom(tower, half));
        rootsOf(foot.forward(ROOT_HEIGHT), tree, tree.girth);
        const(Limbs)* limbs = &tree.limbs.slice()[1];
        double around = foot.unit() * FULL_TURN;
        int away = BOUGH_FIRST;
        while (away < length) {
            double shorter = limbs.shorter * (away - BOUGH_FIRST) / (length - BOUGH_FIRST);
            bough(forkedFrom(foot.forward(away), *limbs, around), tree, 1, limbs.length * tower.edgeCells() * (1 - shorter), tree.girth * limbs.width * (1 - shorter));
            around += limbs.around;
            away += BOUGH_EVERY;
        }
    }
}

void lampsInside(Turtle tower, Half half, Material light) {
    Rhythm rows = Rhythm(LAMP_EVERY, floorMod(half.floor + LAMP_EVERY / 2, LAMP_EVERY), 1);
    tower.paint(light, boxOf(LAMP_WIDE, at(-HALF_WIDTH), roomsOf(half)), rows);
    tower.paint(light, boxOf(LAMP_WIDE, at(HALF_WIDTH - 1), roomsOf(half)), rows);
}
