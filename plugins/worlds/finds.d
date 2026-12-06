module plugins.worlds.finds;

import core.stdc.math : floor, sqrt;
import plugins.api.api : Material, SitePart, Span;
import plugins.api.binding : bound;
import plugins.api.content : Content;
import plugins.turtle.turtle : Found, Turtle, boxOf, floorDiv, higherOf, lowerOf, roll;

enum ulong FIND_SALT = 0x4649_4E44;
enum ulong DEPTH_SALT = 0x4445_5054;
enum double LEAST_COVER = 1.0;
enum double COVER_CHOICES = 0.5;
enum double HIGHEST = 1.5;
enum int FIND_ABOVE = 1;
enum int FIND_BELOW = 7;
enum ulong RUIN_SALT = 0x5255_494E;
enum int RUIN_FOOTING = 2;
enum int RUIN_HEIGHT = 6;
enum double ROCK_MARGIN = 0.5;
enum int ROOM_HALF = 4;
enum int ROOM_HEIGHT = 5;
enum int PANE_HALF = 1;
enum int GEODE_RADIUS = 4;
enum int BACKFILL = 2;

struct FindsMaterials {
    Material wall;
    Material floor;
    Material lamp;
    Material sieve;
    Material pamphlet;
    Material labWall;
    Material pane;
    Material lab;
    Material catalog;
    Material crystal;
    Material spool;
    Material templeStone;
    Material templeStep;
    Material templeShade;
    Material templeIron;
    Material madeGround;
    double bunkerOdds;
    double labOdds;
    double geodeOdds;
    double ruinOdds;
    double templeOdds;
}

__gshared FindsMaterials materials;

void resolveFinds(const(Content)* content) {
    materials = content.bound!FindsMaterials("worlds:finds");
}

enum Find : ubyte {
    none,
    bunker,
    lab,
    geode,
}

Find findOf(ulong hash) {
    double chance = roll(hash, FIND_SALT);
    if (chance < materials.bunkerOdds) {
        return Find.bunker;
    } else if (chance < materials.bunkerOdds + materials.labOdds) {
        return Find.lab;
    } else if (chance < materials.bunkerOdds + materials.labOdds + materials.geodeOdds) {
        return Find.geode;
    } else {
        return Find.none;
    }
}

Span across(int half) {
    return Span(-half, half - 1);
}

void corners(Turtle up, Material material, int z) {
    int far = ROOM_HALF - 2;
    foreach (x; [-far - 1, far]) {
        foreach (y; [-far - 1, far]) {
            up.paint(material, boxOf(Span(x, x), Span(y, y), Span(z, z)));
        }
    }
}

void middle(Turtle up, Material material, int z) {
    up.paint(material, boxOf(across(1), across(1), Span(z, z)));
}

void room(Turtle up, Material wall, int bottom, int top) {
    up.paint(materials.madeGround, boxOf(across(ROOM_HALF), across(ROOM_HALF), Span(top - FIND_BELOW, top - FIND_BELOW)));
    up.paint(wall, boxOf(across(ROOM_HALF), across(ROOM_HALF), Span(bottom - 1, top + 1)));
    up.paint(Material.none, boxOf(across(ROOM_HALF - 1), across(ROOM_HALF - 1), Span(bottom, top)));
    middle(up, materials.lamp, top + 1);
}

void bunker(Turtle up, int bottom, int top) {
    room(up, materials.wall, bottom, top);
    up.paint(materials.floor, boxOf(across(ROOM_HALF - 1), across(ROOM_HALF - 1), Span(bottom - 1, bottom - 1)));
    corners(up, materials.sieve, bottom);
    middle(up, materials.spool, bottom);
    middle(up, materials.pamphlet, bottom + 1);
}

void lab(Turtle up, int bottom, int top) {
    room(up, materials.labWall, bottom, top);
    Span band = Span(bottom + 1, top - 1);
    up.paint(materials.pane, boxOf(across(ROOM_HALF), across(PANE_HALF), band));
    up.paint(materials.pane, boxOf(across(PANE_HALF), across(ROOM_HALF), band));
    up.paint(Material.none, boxOf(across(ROOM_HALF - 1), across(ROOM_HALF - 1), band));
    corners(up, materials.lab, bottom);
    middle(up, materials.catalog, bottom);
    middle(up, materials.pamphlet, bottom + 1);
}

void geode(Turtle up, int bottom, int top) {
    int middle = top + FIND_ABOVE - GEODE_RADIUS;
    foreach (z; -GEODE_RADIUS .. GEODE_RADIUS + 1) {
        int half = higherOf(cast(int) floor(sqrt(cast(double)(GEODE_RADIUS * GEODE_RADIUS - z * z))), 1);
        up.paint(materials.crystal, boxOf(across(half), across(half), Span(middle + z, middle + z)));
        if (half > 1) {
            up.paint(Material.none, boxOf(across(half - 1), across(half - 1), Span(middle + z, middle + z)));
        }
    }
}

bool isHousedAt(Turtle at, int bottom, int top) {
    double cells = at.edgeCells();
    return bottom - 1 > -(at.probeCrust() - ROCK_MARGIN) * cells && top + 1 < 0;
}

struct Level {
    int top;
    int level;
    Found found;
}

Level levelled(int top, int cells) {
    int high = top + FIND_ABOVE;
    int low = top - FIND_BELOW;
    int level = floorDiv(-(low + high) / 2 - 1, cells);
    int ceiling = -level * cells - 1;
    int floorCell = -(level + 1) * cells;
    if (level < 0 || high - low + 1 > cells) {
        return Level(top, level, Found.none);
    } else if (high > ceiling) {
        return Level(top - (high - ceiling), level, Found.some);
    } else if (low < floorCell) {
        return Level(top + (floorCell - low), level, Found.some);
    } else {
        return Level(top, level, Found.some);
    }
}

void ruin(Turtle up, int ground) {
    up.fill(materials.madeGround, boxOf(across(ROOM_HALF + BACKFILL), across(ROOM_HALF + BACKFILL), Span(ground - RUIN_FOOTING, ground - 1)));
    up.fill(materials.wall, boxOf(across(ROOM_HALF), across(ROOM_HALF), Span(ground - RUIN_FOOTING, ground)));
    foreach (z; ground + 1 .. ground + RUIN_HEIGHT) {
        corners(up, materials.wall, z);
    }
    up.fill(materials.wall, boxOf(across(ROOM_HALF), across(ROOM_HALF), Span(ground + RUIN_HEIGHT, ground + RUIN_HEIGHT)));
    middle(up, materials.lamp, ground + RUIN_HEIGHT - 1);
    middle(up, materials.crystal, ground + 1);
}

struct Ruin {
    int ground;
    int level;
    Found found;
}

Ruin ruinUnder(Turtle at) {
    ulong hash = at.probeHash(SitePart.vertex);
    double bottom = at.probeBottom();
    if (roll(hash, RUIN_SALT) < materials.ruinOdds && bottom < double.infinity && !at.probePort() && !at.probeRising().exists) {
        int cells = at.edgeCells();
        int ground = cast(int) floor(-bottom * cells);
        int level = floorDiv(-(ground + RUIN_HEIGHT) - 1, cells);
        if (ground - RUIN_FOOTING >= -(level + 1) * cells) {
            return Ruin(ground, level, Found.some);
        } else {
            return Ruin(ground, level, Found.none);
        }
    } else {
        return Ruin(0, 0, Found.none);
    }
}

void ruins(Turtle at, Turtle edge, int depth) {
    Ruin under = ruinUnder(at);
    if (under.found == Found.some && under.level == depth) {
        ruin(edge.pitchUp(), under.ground + depth * at.edgeCells());
    }
}

enum int TEMPLE_BASE = 8;
enum int TEMPLE_STEPS = 2;
enum int TEMPLE_COLONNADE = TEMPLE_BASE - TEMPLE_STEPS;
enum int COLUMN_EVERY = 3;
enum int CELLA_HALF = 3;
enum int TEMPLE_COLUMNS = 5;
enum int GABLE_STEPS = 2;
enum int TEMPLE_RISE = TEMPLE_COLUMNS + 1 + GABLE_STEPS;
enum int DOOR_WIDE = 1;
enum int DOOR_HIGH = 3;

Ruin templeUnder(Turtle at) {
    ulong hash = at.probeHash(SitePart.vertex);
    double bottom = at.probeBottom();
    double rolled = roll(hash, RUIN_SALT);
    if (rolled >= materials.ruinOdds && rolled < materials.ruinOdds + materials.templeOdds && bottom < double.infinity && !at.probePort() && !at.probeRising().exists) {
        int cells = at.edgeCells();
        int ground = cast(int) floor(-bottom * cells);
        int level = floorDiv(-ground - 1, cells);
        int sunk = lowerOf(ground, -level * cells - 1 - TEMPLE_RISE);
        if (sunk - TEMPLE_STEPS >= -(level + 1) * cells) {
            return Ruin(sunk, level, Found.some);
        } else {
            return Ruin(sunk, level, Found.none);
        }
    } else {
        return Ruin(0, 0, Found.none);
    }
}

bool isColumnSpot(int along) {
    return (along + TEMPLE_COLONNADE) % COLUMN_EVERY == 0;
}

void temple(Turtle up, int ground) {
    foreach (step; 0 .. TEMPLE_STEPS) {
        int half = TEMPLE_BASE - step;
        up.fill(materials.templeStep, boxOf(across(half), across(half), Span(ground - TEMPLE_STEPS, ground - TEMPLE_STEPS + step)));
    }
    int top = ground + TEMPLE_COLUMNS;
    Span shafts = Span(ground + 1, top);
    int edge = TEMPLE_COLONNADE - 1;
    foreach (along; -TEMPLE_COLONNADE .. TEMPLE_COLONNADE) {
        if (isColumnSpot(along)) {
            foreach (side; [-TEMPLE_COLONNADE, edge]) {
                up.paint(materials.templeStone, boxOf(Span(along, along), Span(side, side), shafts));
                up.paint(materials.templeStone, boxOf(Span(side, side), Span(along, along), shafts));
            }
        }
    }
    up.paint(materials.templeStone, boxOf(across(CELLA_HALF), across(CELLA_HALF), shafts));
    up.paint(Material.none, boxOf(across(CELLA_HALF - 1), across(CELLA_HALF - 1), Span(ground + 1, top - 1)));
    up.paint(Material.none, boxOf(Span(-CELLA_HALF, -CELLA_HALF), across(DOOR_WIDE), Span(ground + 1, ground + DOOR_HIGH)));
    up.paint(materials.templeShade, boxOf(across(TEMPLE_COLONNADE), across(TEMPLE_COLONNADE), Span(top + 1, top + 1)));
    foreach (step; 1 .. GABLE_STEPS + 1) {
        up.paint(materials.templeStone, boxOf(across(TEMPLE_COLONNADE), across(TEMPLE_COLONNADE - 2 * step + 1), Span(top + 1 + step, top + 1 + step)));
    }
    up.paint(materials.templeIron, boxOf(across(1), across(1), Span(ground + 1, ground + 1)));
    up.paint(materials.lamp, boxOf(Span(CELLA_HALF - 2, CELLA_HALF - 2), Span(CELLA_HALF - 2, CELLA_HALF - 2), Span(top - 1, top - 1)));
}

void temples(Turtle at, Turtle edge, int depth) {
    Ruin under = templeUnder(at);
    if (under.found == Found.some && under.level == depth) {
        temple(edge.pitchUp(), under.ground + depth * at.edgeCells());
    }
}

struct Housed {
    Find find;
    Level placed;
}

Housed rolledUnder(Turtle at) {
    ulong hash = at.probeHash(SitePart.vertex);
    Find find = findOf(hash);
    if (find != Find.none && !at.probePort() && !at.probeRising().exists) {
        int cells = at.edgeCells();
        double cover = LEAST_COVER + COVER_CHOICES * roll(hash, DEPTH_SALT);
        double topEdges = higherOf(at.probeRelief(), -HIGHEST) - cover;
        return Housed(find, levelled(cast(int) floor(topEdges * cells), cells));
    } else {
        return Housed(Find.none, Level(0, 0, Found.none));
    }
}

bool isRoomed(Turtle at, Level placed) {
    return placed.found == Found.some && isHousedAt(at, placed.top - ROOM_HEIGHT, placed.top);
}

Housed housedUnder(Turtle at) {
    Housed rolled = rolledUnder(at);
    if (rolled.find != Find.none && isRoomed(at, rolled.placed)) {
        return rolled;
    } else {
        return Housed(Find.none, rolled.placed);
    }
}

void finds(Turtle at, Turtle edge, int depth) {
    Housed housed = rolledUnder(at);
    if (housed.find != Find.none && housed.placed.level == depth && isRoomed(at, housed.placed)) {
        int top = housed.placed.top + depth * at.edgeCells();
        int bottom = top - ROOM_HEIGHT;
        Turtle up = edge.pitchUp();
        final switch (housed.find) {
            case Find.none:
                break;
            case Find.bunker:
                bunker(up, bottom, top);
                break;
            case Find.lab:
                lab(up, bottom, top);
                break;
            case Find.geode:
                geode(up, bottom, top);
                break;
        }
    }
}
