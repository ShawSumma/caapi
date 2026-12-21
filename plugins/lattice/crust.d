module plugins.lattice.crust;

import core.stdc.math : fabs;
import contract.site : Box, SitePart, Span;
import plugins.lattice.boulders : isBoulderAt;
import plugins.lattice.room : QUARTERS, Rising, Room, groundIn, heightOf, isPainter, risingAt, roomOf, undersideAt;
import plugins.lattice.weave : LEAST_STRAND, Lattice, MOST_STRAND, Materials, Rule, isFruitAt;
import plugins.turtle.turtle : Drawing, Turtle, backOf, boxOf, higherOf, isWellVertex, lowerOf, mixed, roll;

enum ulong CRUST_SALT = 0x43525354;
enum ulong CRUST_PATCH_SALT = 0x43525054;
enum ulong CRUST_COLUMN_SALT = 0x4352434C;
enum ulong CRUST_LENGTH_SALT = 0x43524C4E;
enum ulong CRUST_BEARING_SALT = 0x43524252;
enum int EDGE_CLEAR = 6;
enum int VERTEX_CLEAR = 2;
enum int ROCK_OVER = 2;
enum int ROOT_WINDOW = 4;
enum double FRUIT_CLEAR = 1;
enum double MOST_STRAND_TIE = 0.9;
enum uint AXES = 3;

struct Column {
    uint axis;
    int sign;
    int u;
    int v;
}

int[AXES] cellOf(Column column, int along) {
    int[AXES] cell;
    cell[column.axis] = along;
    cell[(column.axis + 1) % AXES] = column.u;
    cell[(column.axis + 2) % AXES] = column.v;
    return cell;
}

Box cellsBetween(Column column, int from, int to) {
    int[AXES] low = cellOf(column, lowerOf(from, to));
    int[AXES] high = cellOf(column, higherOf(from, to));
    return boxOf(Span(low[0], high[0]), Span(low[1], high[1]), Span(low[2], high[2]));
}

bool isInRoom(ref const Room room, int along) {
    return along >= 0 && along < room.across;
}

bool isNearEdgeLine(int[AXES] cell) {
    uint near = 0;
    foreach (coordinate; cell) {
        if (coordinate < EDGE_CLEAR) {
            near += 1;
        }
    }
    return near >= 2;
}

bool isStrandCell(ref const Room room, double[4] ground, Column column, int along) {
    if (!isInRoom(room, along) || along < VERTEX_CLEAR || isNearEdgeLine(cellOf(column, along))) {
        return false;
    } else {
        Rising rising = risingAt(room, ground, cellOf(column, along));
        return rising.axis == column.axis && rising.sign == column.sign && rising.runnerUp < MOST_STRAND_TIE;
    }
}

bool isOpenUnder(ref const Room room, double[4] ground, double underside, Column column, int along) {
    return heightOf(room, ground, cellOf(column, along)) < underside;
}

bool isRootAt(ref const Room room, double[4] ground, double underside, Column column, int along) {
    return isOpenUnder(room, ground, underside, column, along) && !isOpenUnder(room, ground, underside, column, along + column.sign);
}

bool isOpenAt(Turtle chunk, Drawing pen, ref const Room room, double[4] ground, Column column, int along) {
    return heightOf(room, ground, cellOf(column, along)) < undersideAt(chunk, pen, room, cellOf(column, along));
}

bool isExactRoot(Turtle chunk, Drawing pen, ref const Room room, double[4] ground, Column column, int along) {
    return isOpenAt(chunk, pen, room, ground, column, along) && !isOpenAt(chunk, pen, room, ground, column, along + column.sign);
}

int exactRootNear(Turtle chunk, Drawing pen, ref const Room room, double[4] ground, Column column, int coarse) {
    int highest = lowerOf(coarse + ROOT_WINDOW, room.across - 2 - ROCK_OVER);
    int lowest = higherOf(coarse - ROOT_WINDOW, 0);
    if (column.sign < 0) {
        highest = higherOf(coarse - ROOT_WINDOW, 1 + ROCK_OVER);
        lowest = lowerOf(coarse + ROOT_WINDOW, room.across - 1);
    }
    int at = highest;
    while ((at - lowest) * column.sign >= 0 && !isExactRoot(chunk, pen, room, ground, column, at)) {
        at -= column.sign;
    }
    if ((at - lowest) * column.sign >= 0) {
        return at;
    } else {
        return -1;
    }
}

bool isRockOverClear(ref const Room room, Column column, int root) {
    int over = 1;
    while (over <= ROCK_OVER && isInRoom(room, root + over * column.sign) && !isNearEdgeLine(cellOf(column, root + over * column.sign))) {
        over += 1;
    }
    return over > ROCK_OVER;
}

void hangColumn(alias layVine, alias layFruit)(Turtle chunk, Drawing pen, ref const Room room, double[4] ground, Column column, ulong strand, ref const Lattice lattice) {
    int top = 0;
    if (column.sign > 0) {
        top = room.across - 1;
    }
    double underside = undersideAt(chunk, pen, room, cellOf(column, room.across / 2));
    int coarse = top - column.sign * (ROCK_OVER + 1);
    while (isInRoom(room, coarse) && !isRootAt(room, ground, underside, column, coarse)) {
        coarse -= column.sign;
    }
    int root = -1;
    if (isInRoom(room, coarse)) {
        root = exactRootNear(chunk, pen, room, ground, column, coarse);
    }
    if (isInRoom(room, root) && isRockOverClear(room, column, root)) {
        int length = LEAST_STRAND + cast(int)(mixed(strand, CRUST_LENGTH_SALT) % cast(ulong)(MOST_STRAND - LEAST_STRAND + 1));
        int cells = 0;
        while (cells < length && isStrandCell(room, ground, column, root - cells * column.sign)) {
            cells += 1;
        }
        if (cells > 0) {
            layVine(chunk, cellsBetween(column, root + ROCK_OVER * column.sign, root - (cells - 1) * column.sign), lattice.materials);
            if (roll(strand, CRUST_BEARING_SALT) < lattice.tuning.crustFruitOdds) {
                foreach (below; 1 .. cells) {
                    int along = root - below * column.sign;
                    if (isFruitAt(strand, below, cells) && heightOf(room, ground, cellOf(column, along)) < undersideAt(chunk, pen, room, cellOf(column, along)) - FRUIT_CLEAR) {
                        layFruit(chunk, cellsBetween(column, along, along), lattice.materials);
                    }
                }
            }
        }
    }
}

void hangOctant(alias layVine, alias layFruit)(Turtle chunk, ulong seed, ref const Lattice lattice) {
    Room room = roomOf(chunk);
    double[4] ground = groundIn(chunk);
    Drawing pen = chunk.openPen();
    int middle = room.across / 2;
    Rising rising = risingAt(room, ground, [middle, middle, middle]);
    if (rising.runnerUp < MOST_STRAND_TIE) {
        foreach (u; 0 .. room.across) {
            foreach (v; 0 .. room.across) {
                ulong strand = mixed(seed, CRUST_COLUMN_SALT + cast(ulong)(u * room.across + v));
                if (roll(strand, CRUST_COLUMN_SALT) < lattice.tuning.crustStrandOdds) {
                    hangColumn!(layVine, layFruit)(chunk, pen, room, ground, Column(rising.axis, rising.sign, u, v), strand, lattice);
                }
            }
        }
    }
}

bool isNearUnderside(Turtle end) {
    double underside = -end.probeCrust() * end.edgeCells();
    return fabs(end.openPen().height() - underside) < end.edgeCells() + MOST_STRAND;
}

bool isCrustPatch(Turtle end, ulong vertex, ref Rule rule) {
    return roll(vertex, CRUST_PATCH_SALT) < rule.lattice.tuning.crustPatchOdds && isNearUnderside(end) && !isWellVertex(end) && !isBoulderAt(end, rule);
}

void eachCrustStrand(alias layVine, alias layFruit)(Turtle start, ref Rule rule) {
    ulong edge = start.probeHash(SitePart.edge);
    Turtle[2] ends = [start, backOf(start)];
    foreach (end; ends) {
        ulong vertex = end.probeHash(SitePart.vertex);
        if (isCrustPatch(end, vertex, rule)) {
            Turtle chunk = end;
            foreach (quarter; 0 .. QUARTERS) {
                if (isPainter(chunk, edge)) {
                    hangOctant!(layVine, layFruit)(chunk, mixed(vertex, edge ^ CRUST_SALT), rule.lattice);
                }
                chunk = chunk.rollRight();
            }
        }
    }
}

void paintCrustVine(Turtle chunk, Box box, ref const Materials materials) {
    chunk.fill(materials.vine, box);
}

void paintCrustFruit(Turtle chunk, Box box, ref const Materials materials) {
    chunk.fill(materials.fruit, box);
}

void skipCrustVine(Turtle chunk, Box box, ref const Materials materials) {
}

void emitCrustFruit(Turtle chunk, Box box, ref const Materials materials) {
    chunk.emit(materials.fruit, box);
}

void crustStrands(Turtle start, ref Rule rule) {
    eachCrustStrand!(paintCrustVine, paintCrustFruit)(start, rule);
}

void crustLamps(Turtle start, ref Rule rule) {
    eachCrustStrand!(skipCrustVine, emitCrustFruit)(start, rule);
}
