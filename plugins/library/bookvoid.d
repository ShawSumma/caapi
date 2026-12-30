module plugins.library.bookvoid;

import base.list : List;
import common.material : Material;
import common.worldgen.site : Cover, Rhythm, SitePart, Span;
import plugins.lattice.boulders : Boulder, layLump, lumpOf;
import plugins.lattice.lattice : Lamp, flights, layStar, starOf;
import plugins.lattice.room : Room, roomOf;
import plugins.lattice.weave : probeOpen;
import plugins.turtle.turtle : Axis, EVERY_HEIGHT, Found, Lie, Pass, Turtle, at, backOf, between, boxAcross, boxOf, centered, downOf, layLamp, lowerOf, mixed, near, roll, steeperAxisOf, verticalOf;

enum size_t MOST_VOID_CHOICES = 16;
enum int SHELF_HALF = 2;
enum int SHELF_DEPTH = 2;
enum int SHELF_EVERY = 6;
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
    double shelfLayer = 3;
    double shelfKeep = 0.9;
    double shelfStairOdds = 0.25;
    double shelfLampOdds = 0.3;
    double asteroidOdds = 0.2;
    int asteroidLeast = 6;
    int asteroidMost = 18;
    double starOdds = 0.1;
    double twinOdds = 0.3;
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
    Span core = centered(SHELF_HALF);
    Span inner = centered(SHELF_HALF - 1);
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
        flights!climbs(start, length, SHELF_HALF, materials.step);
    }
}

void shelf(Turtle start, ulong edge, ref const BookVoid books, Pass pass) {
    Axis up = steeperAxisOf(start);
    int down = downOf(start, up);
    if (pass == Pass.paint) {
        paintShelf(start, edge, up, down, books.materials);
    }
    Lamp lamp = shelfLampOf(start, edge, up, down, books.tuning);
    if (lamp.found == Found.some) {
        layLamp(start, pass, books.materials.lamp, lamp.box, Cover.intoAir, lamp.rhythm);
    }
}

void paintShelf(Turtle start, ulong edge, Axis up, int down, ref const VoidMaterials materials) {
    int length = start.edgeCells();
    Span wide = centered(SHELF_HALF);
    Span along = Span(0, length - 1);
    Span body = near(down, 1, SHELF_DEPTH);
    start.fill(pickOf(materials.decks, edge, DECK_SALT), boxAcross(up, wide, near(down, 0, 0), along));
    start.fill(materials.shelf, boxAcross(up, wide, body, along));
    foreach (index, salt; BOOK_SALTS) {
        Rhythm row = Rhythm(2 * SHELF_EVERY, 1 + cast(int) index * SHELF_EVERY, SHELF_EVERY - 1);
        start.fill(pickOf(materials.books, edge, salt), boxAcross(up, wide, body, along), row);
    }
    start.fill(materials.shelf, boxAcross(up, wide, near(down, 0, SHELF_DEPTH), at(0)));
    start.fill(materials.shelf, boxAcross(up, wide, near(down, 0, SHELF_DEPTH), at(length - 1)));
}

bool isShelfLit(ulong edge, ref const VoidTuning tuning) {
    return roll(edge, LAMP_SALT) < tuning.shelfLampOdds;
}

Lamp shelfLampOf(Turtle start, ulong edge, Axis up, int down, ref const VoidTuning tuning) {
    if (isShelfLit(edge, tuning)) {
        int middle = start.edgeCells() / 2;
        return Lamp(Found.some, boxAcross(up, centered(1), near(down, SHELF_DEPTH + 1, SHELF_DEPTH + 1), at(middle)), EVERY_HEIGHT);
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

void shelves(Turtle start, ulong edge, Lie lie, double abyss, ref const BookVoid books, Pass pass) {
    final switch (shelvingOf(start, lie, abyss, edge, books.tuning)) {
        case Shelving.none:
            break;
        case Shelving.bookcase:
            if (pass == Pass.paint) {
                bookcase(start, edge, books);
            }
            break;
        case Shelving.shelf:
            shelf(start, edge, books, pass);
            break;
    }
}

void asteroidAt(Turtle end, ulong edge, double height, Band band, ref const BookVoid books) {
    const(VoidTuning)* tuning = &books.tuning;
    ulong vertex = end.probeHash(SitePart.vertex);
    if (roll(vertex, ASTEROID_SALT) < tuning.asteroidOdds) {
        double depth = -height / end.edgeCells() - end.probeCrust();
        if (depth >= band.top && depth < band.bottom) {
            Room room = roomOf(end);
            double radius = between(vertex, ASTEROID_SIZE_SALT, tuning.asteroidLeast, tuning.asteroidMost);
            Boulder boulder = lumpOf(vertex, room, lowerOf(radius * room.cell / room.reach, 1.0));
            layLump(end, edge, boulder, room, pickOf(books.materials.rocks, vertex, ASTEROID_ROCK_SALT));
        }
    }
}

void asteroids(Turtle start, ulong edge, Lie lie, Band band, ref const BookVoid books) {
    asteroidAt(start, edge, lie.near, band, books);
    asteroidAt(backOf(start), edge, lie.far, band, books);
}

bool isShelfLayer(Turtle start, Lie lie, double shelfLayer) {
    double below = -lowerOf(lie.near, lie.far) / start.edgeCells() - start.probeCrust();
    double shift = roll(start.probeHash(SitePart.edge), SHELF_LAYER_SALT) - 0.5;
    return below < shelfLayer + shift;
}

Lamp bookStarOf(Turtle start, Lie lie, double abyss, ref const BookVoid books) {
    return starOf(start, lie, abyss, books.tuning.starOdds, books.tuning.twinOdds, books.materials.star);
}

void bookVoid(Turtle start, Lie lie, double abyss, ref const BookVoid books, Pass pass) {
    ulong edge = start.probeHash(SitePart.edge);
    if ((pass == Pass.paint || isShelfLit(edge, books.tuning)) && isShelfLayer(start, lie, books.tuning.shelfLayer)) {
        shelves(start, edge, lie, abyss, books, pass);
    }
    if (pass == Pass.paint) {
        asteroids(start, edge, lie, Band(books.tuning.shelfLayer, abyss), books);
    }
    layStar(start, bookStarOf(start, lie, abyss, books), pass);
}
