module plugins.lattice.bookvoid;

import core.stdc.math : sqrt;
import contract.material : Material;
import contract.site : Rhythm, SitePart, Span;
import plugins.lattice.lattice : ASTEROID_ABOVE, ASTEROID_BELOW, ASTEROID_ROCK_SALT, ASTEROID_SALT, ASTEROID_SIZE_SALT, BOOK_SALTS, Band, DECK_SALT, LAMP_SALT, Lamp, POLE_RING, SHELF_DEPTH, SHELF_EVERY, SHELF_HALF, SHELF_LAYER_SALT, SHELF_SALT, emitStar, isShelfClimbed, isShelfFlight, octagon, paintStar, pickOf, spiral, starOf;
import plugins.lattice.weave : Lattice, Materials, Tuning, probeOpen;
import plugins.turtle.turtle : Axis, EVERY_HEIGHT, Found, Lie, Turtle, backOf, boxAcross, boxOf, downOf, lowerOf, mixed, near, riseOf, roll, upOf, verticalOf;

void bookcase(Turtle start, ulong edge, ref const Lattice lattice) {
    const(Materials)* materials = &lattice.materials;
    int length = start.edgeCells();
    Span core = Span(-SHELF_HALF, SHELF_HALF - 1);
    Span inner = Span(1 - SHELF_HALF, SHELF_HALF - 2);
    Span along = Span(0, length - 1);
    start.fill(materials.shelf, boxOf(core, core, along));
    foreach (index, salt; BOOK_SALTS) {
        Material book = pickOf(materials.books, edge, salt);
        Rhythm row = Rhythm(2 * SHELF_EVERY, 1 + cast(int) index * SHELF_EVERY, SHELF_EVERY - 1);
        start.fill(book, boxOf(core, inner, along), row);
        start.fill(book, boxOf(inner, core, along), row);
    }
    if (isShelfClimbed(edge, lattice.tuning)) {
        bool climbs(Turtle way) {
            return isShelfFlight(way, lattice.tuning);
        }
        spiral!climbs(start, length, SHELF_HALF, POLE_RING, materials.step);
    }
}

void shelf(Turtle start, ulong edge, ref const Lattice lattice) {
    const(Materials)* materials = &lattice.materials;
    int length = start.edgeCells();
    Axis up = upOf(start);
    int down = downOf(start, up);
    Span wide = Span(-SHELF_HALF, SHELF_HALF - 1);
    Span along = Span(0, length - 1);
    Span body = near(down, 1, SHELF_DEPTH);
    start.fill(pickOf(materials.shelfDecks, edge, DECK_SALT), boxAcross(up, wide, near(down, 0, 0), along));
    start.fill(materials.shelf, boxAcross(up, wide, body, along));
    foreach (index, salt; BOOK_SALTS) {
        Rhythm row = Rhythm(2 * SHELF_EVERY, 1 + cast(int) index * SHELF_EVERY, SHELF_EVERY - 1);
        start.fill(pickOf(materials.books, edge, salt), boxAcross(up, wide, body, along), row);
    }
    start.fill(materials.shelf, boxAcross(up, wide, near(down, 0, SHELF_DEPTH), Span(0, 0)));
    start.fill(materials.shelf, boxAcross(up, wide, near(down, 0, SHELF_DEPTH), Span(length - 1, length - 1)));
    Lamp lamp = shelfLampOf(start, edge, up, down, lattice.tuning);
    if (lamp.found == Found.some) {
        start.fill(materials.lantern, lamp.box, lamp.rhythm);
    }
}

Lamp shelfLampOf(Turtle start, ulong edge, Axis up, int down, ref const Tuning tuning) {
    if (roll(edge, LAMP_SALT) < tuning.lampOdds) {
        int middle = start.edgeCells() / 2;
        return Lamp(Found.some, boxAcross(up, Span(-1, 0), near(down, SHELF_DEPTH + 1, SHELF_DEPTH + 1), Span(middle, middle)), EVERY_HEIGHT);
    } else {
        return Lamp.init;
    }
}

enum Shelving : ubyte {
    none,
    bookcase,
    shelf,
}

Shelving shelvingOf(Turtle start, Lie lie, double abyss, ulong edge, ref const Tuning tuning) {
    double bottom = -abyss * start.edgeCells();
    if (roll(edge, SHELF_SALT) < tuning.shelfKeep && (lie.near > bottom || lie.far > bottom)) {
        bool open = probeOpen(start, lie.near) || probeOpen(start.forward(1), lie.far);
        if (open && verticalOf(start) == Axis.z) {
            return Shelving.bookcase;
        } else if (open) {
            return Shelving.shelf;
        } else {
            return Shelving.none;
        }
    } else {
        return Shelving.none;
    }
}

void shelves(Turtle start, Lie lie, double abyss, ref const Lattice lattice) {
    ulong edge = start.probeHash(SitePart.edge);
    final switch (shelvingOf(start, lie, abyss, edge, lattice.tuning)) {
        case Shelving.none:
            break;
        case Shelving.bookcase:
            bookcase(start, edge, lattice);
            break;
        case Shelving.shelf:
            shelf(start, edge, lattice);
            break;
    }
}

int halfAt(int radius, int reach, int level) {
    double share = cast(double) level / (reach + 1);
    return cast(int)(radius * sqrt(1 - share * share) + 0.5);
}

void lump(Turtle end, Material rock, int radius, double squash) {
    int reach = lowerOf(cast(int)(radius * squash), end.edgeCells() - 1);
    int from = 0;
    int half = radius;
    foreach (level; 1 .. reach + 1) {
        int next = halfAt(radius, reach, level);
        if (next != half) {
            octagon(end, rock, half, Span(from, level - 1));
            from = level;
            half = next;
        }
    }
    octagon(end, rock, half, Span(from, reach));
}

void asteroidAt(Turtle end, double height, Band band, ref const Lattice lattice) {
    const(Tuning)* tuning = &lattice.tuning;
    ulong vertex = end.probeHash(SitePart.vertex);
    if (roll(vertex, ASTEROID_SALT) < tuning.asteroidOdds && verticalOf(end) == Axis.z) {
        double depth = -height / end.edgeCells() - end.probeCrust();
        if (depth >= band.top && depth < band.bottom) {
            ulong sizes = tuning.asteroidMost - tuning.asteroidLeast + 1;
            int radius = tuning.asteroidLeast + cast(int)(mixed(vertex, ASTEROID_SIZE_SALT) % sizes);
            double squash = ASTEROID_BELOW;
            if (riseOf(end, Axis.z) > 0) {
                squash = ASTEROID_ABOVE;
            }
            lump(end, pickOf(lattice.materials.rocks, vertex, ASTEROID_ROCK_SALT), radius, squash);
        }
    }
}

void asteroids(Turtle start, Lie lie, Band band, ref const Lattice lattice) {
    asteroidAt(start, lie.near, band, lattice);
    asteroidAt(backOf(start), lie.far, band, lattice);
}

bool isShelfLayer(Turtle start, Lie lie, double shelfLayer) {
    double below = -lowerOf(lie.near, lie.far) / start.edgeCells() - start.probeCrust();
    double shift = roll(start.probeHash(SitePart.edge), SHELF_LAYER_SALT) - 0.5;
    return below < shelfLayer + shift;
}

void bookVoid(Turtle start, Lie lie, double shelfLayer, double abyss, ref const Lattice lattice) {
    if (isShelfLayer(start, lie, shelfLayer)) {
        shelves(start, lie, abyss, lattice);
    }
    asteroids(start, lie, Band(shelfLayer, abyss), lattice);
    paintStar(start, starOf(start, lie, abyss, lattice.tuning.starOdds, lattice.tuning.twinOdds, lattice.materials.star));
}

void bookLamps(Turtle start, Lie lie, double shelfLayer, double abyss, ref const Lattice lattice) {
    ulong edge = start.probeHash(SitePart.edge);
    if (roll(edge, LAMP_SALT) < lattice.tuning.lampOdds && isShelfLayer(start, lie, shelfLayer) && shelvingOf(start, lie, abyss, edge, lattice.tuning) == Shelving.shelf) {
        Axis up = upOf(start);
        Lamp lamp = shelfLampOf(start, edge, up, downOf(start, up), lattice.tuning);
        start.emit(lattice.materials.lantern, lamp.box, lamp.rhythm);
    }
    emitStar(start, starOf(start, lie, abyss, lattice.tuning.starOdds, lattice.tuning.twinOdds, lattice.materials.star));
}
