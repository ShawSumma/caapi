module plugins.library.bookvoid;

import core.stdc.math : sqrt;
import contract.binding : List;
import contract.material : Material;
import contract.site : Rhythm, SitePart, Span;
import plugins.lattice.lattice : Lamp, emitStar, flights, octagon, paintStar, starOf;
import plugins.lattice.weave : probeOpen;
import plugins.turtle.turtle : Axis, EVERY_HEIGHT, Found, Lie, Turtle, backOf, boxAcross, boxOf, downOf, lowerOf, mixed, near, riseOf, roll, steeperAxisOf, verticalOf;

enum size_t MOST_VOID_CHOICES = 16;
enum int SHELF_HALF = 2;
enum int SHELF_DEPTH = 2;
enum int SHELF_EVERY = 6;
enum double ASTEROID_ABOVE = 0.7;
enum double ASTEROID_BELOW = 1.3;
enum ulong CLIMB_SALT = 0x434C494D;
enum ulong SHELF_SALT = 0x53484C46;
enum ulong SHELF_LAYER_SALT = 0x53484C59;
enum ulong DECK_SALT = 0x4445434B;
enum ulong LAMP_SALT = 0x4C414D50;
enum ulong ASTEROID_SALT = 0x41535452;
enum ulong ASTEROID_SIZE_SALT = 0x4153535A;
enum ulong ASTEROID_ROCK_SALT = 0x4153524B;
immutable ulong[2] BOOK_SALTS = [0x424F4F4B, 0x424F4F32];

alias Choices = List!(Material, MOST_VOID_CHOICES);

struct VoidMaterials {
    Material shelf;
    Material step;
    Material lamp;
    Material star;
    Choices decks;
    Choices books;
    Choices rocks;
}

struct VoidTuning {
    double shelfLayer;
    double shelfKeep;
    double shelfStairOdds;
    double shelfLampOdds;
    double asteroidOdds;
    int asteroidLeast;
    int asteroidMost;
    double starOdds;
    double twinOdds;
}

struct BookVoid {
    VoidMaterials materials;
    VoidTuning tuning;
}

struct Band {
    double top;
    double bottom;
}

Material pickOf(ref const Choices choices, ulong hash, ulong salt) {
    return choices.items[mixed(hash, salt) % choices.count];
}

bool isShelfClimbed(ulong edge, ref const VoidTuning tuning) {
    return roll(edge, CLIMB_SALT) < tuning.shelfStairOdds;
}

void bookcase(Turtle start, ulong edge, ref const BookVoid books) {
    const(VoidMaterials)* materials = &books.materials;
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
    if (isShelfClimbed(edge, books.tuning)) {
        bool climbs(Turtle way) {
            return isShelfClimbed(way.probeHash(SitePart.edge), books.tuning);
        }
        flights!climbs(start, length, SHELF_HALF, materials.step, materials.shelf);
    }
}

void shelf(Turtle start, ulong edge, ref const BookVoid books) {
    const(VoidMaterials)* materials = &books.materials;
    int length = start.edgeCells();
    Axis up = steeperAxisOf(start);
    int down = downOf(start, up);
    Span wide = Span(-SHELF_HALF, SHELF_HALF - 1);
    Span along = Span(0, length - 1);
    Span body = near(down, 1, SHELF_DEPTH);
    start.fill(pickOf(materials.decks, edge, DECK_SALT), boxAcross(up, wide, near(down, 0, 0), along));
    start.fill(materials.shelf, boxAcross(up, wide, body, along));
    foreach (index, salt; BOOK_SALTS) {
        Rhythm row = Rhythm(2 * SHELF_EVERY, 1 + cast(int) index * SHELF_EVERY, SHELF_EVERY - 1);
        start.fill(pickOf(materials.books, edge, salt), boxAcross(up, wide, body, along), row);
    }
    start.fill(materials.shelf, boxAcross(up, wide, near(down, 0, SHELF_DEPTH), Span(0, 0)));
    start.fill(materials.shelf, boxAcross(up, wide, near(down, 0, SHELF_DEPTH), Span(length - 1, length - 1)));
    Lamp lamp = shelfLampOf(start, edge, up, down, books.tuning);
    if (lamp.found == Found.some) {
        start.fill(materials.lamp, lamp.box, lamp.rhythm);
    }
}

Lamp shelfLampOf(Turtle start, ulong edge, Axis up, int down, ref const VoidTuning tuning) {
    if (roll(edge, LAMP_SALT) < tuning.shelfLampOdds) {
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

Shelving shelvingOf(Turtle start, Lie lie, double abyss, ulong edge, ref const VoidTuning tuning) {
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

void shelves(Turtle start, Lie lie, double abyss, ref const BookVoid books) {
    ulong edge = start.probeHash(SitePart.edge);
    final switch (shelvingOf(start, lie, abyss, edge, books.tuning)) {
        case Shelving.none:
            break;
        case Shelving.bookcase:
            bookcase(start, edge, books);
            break;
        case Shelving.shelf:
            shelf(start, edge, books);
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

void asteroidAt(Turtle end, double height, Band band, ref const BookVoid books) {
    const(VoidTuning)* tuning = &books.tuning;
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
            lump(end, pickOf(books.materials.rocks, vertex, ASTEROID_ROCK_SALT), radius, squash);
        }
    }
}

void asteroids(Turtle start, Lie lie, Band band, ref const BookVoid books) {
    asteroidAt(start, lie.near, band, books);
    asteroidAt(backOf(start), lie.far, band, books);
}

bool isShelfLayer(Turtle start, Lie lie, double shelfLayer) {
    double below = -lowerOf(lie.near, lie.far) / start.edgeCells() - start.probeCrust();
    double shift = roll(start.probeHash(SitePart.edge), SHELF_LAYER_SALT) - 0.5;
    return below < shelfLayer + shift;
}

Lamp bookStarOf(Turtle start, Lie lie, double abyss, ref const BookVoid books) {
    return starOf(start, lie, abyss, books.tuning.starOdds, books.tuning.twinOdds, books.materials.star);
}

void bookVoid(Turtle start, Lie lie, double abyss, ref const BookVoid books) {
    if (isShelfLayer(start, lie, books.tuning.shelfLayer)) {
        shelves(start, lie, abyss, books);
    }
    asteroids(start, lie, Band(books.tuning.shelfLayer, abyss), books);
    paintStar(start, bookStarOf(start, lie, abyss, books));
}

void bookLamps(Turtle start, Lie lie, double abyss, ref const BookVoid books) {
    ulong edge = start.probeHash(SitePart.edge);
    if (roll(edge, LAMP_SALT) < books.tuning.shelfLampOdds && isShelfLayer(start, lie, books.tuning.shelfLayer) && shelvingOf(start, lie, abyss, edge, books.tuning) == Shelving.shelf) {
        Axis up = steeperAxisOf(start);
        Lamp lamp = shelfLampOf(start, edge, up, downOf(start, up), books.tuning);
        start.emit(books.materials.lamp, lamp.box, lamp.rhythm);
    }
    emitStar(start, bookStarOf(start, lie, abyss, books));
}
