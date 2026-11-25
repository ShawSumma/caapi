module plugins.planet.finds;

import core.stdc.math : floor, sqrt;
import plugins.api.api : Material, SitePart, Span;
import plugins.api.binding : bound;
import plugins.api.content : Content;
import plugins.turtle.turtle : Found, Turtle, boxOf, floorDiv, higherOf, roll;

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
    double bunkerOdds;
    double labOdds;
    double geodeOdds;
    double ruinOdds;
}

__gshared FindsMaterials materials;

void resolveFinds(const(Content)* content) {
    materials = content.bound!FindsMaterials("planet:finds");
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
    up.fill(materials.wall, boxOf(across(ROOM_HALF), across(ROOM_HALF), Span(ground - RUIN_FOOTING, ground)));
    foreach (z; ground + 1 .. ground + RUIN_HEIGHT) {
        corners(up, materials.wall, z);
    }
    up.fill(materials.wall, boxOf(across(ROOM_HALF), across(ROOM_HALF), Span(ground + RUIN_HEIGHT, ground + RUIN_HEIGHT)));
    middle(up, materials.lamp, ground + RUIN_HEIGHT - 1);
    middle(up, materials.crystal, ground + 1);
}

void ruins(Turtle at, Turtle edge, int depth) {
    ulong hash = at.probeHash(SitePart.vertex);
    double bottom = at.probeBottom();
    if (roll(hash, RUIN_SALT) < materials.ruinOdds && bottom < double.infinity && !at.probePort() && !at.probeRising().exists) {
        int cells = at.edgeCells();
        int ground = cast(int) floor(-bottom * cells);
        int low = ground - RUIN_FOOTING;
        int high = ground + RUIN_HEIGHT;
        if (low >= -(depth + 1) * cells && high <= -depth * cells - 1) {
            ruin(edge.pitchUp(), ground + depth * cells);
        }
    }
}

void finds(Turtle at, Turtle edge, int depth) {
    ulong hash = at.probeHash(SitePart.vertex);
    Find find = findOf(hash);
    if (find != Find.none && !at.probePort() && !at.probeRising().exists) {
        int cells = at.edgeCells();
        double cover = LEAST_COVER + COVER_CHOICES * roll(hash, DEPTH_SALT);
        double topEdges = higherOf(at.probeRelief(), -HIGHEST) - cover;
        Level placed = levelled(cast(int) floor(topEdges * cells), cells);
        int top = placed.top + depth * cells;
        int bottom = top - ROOM_HEIGHT;
        if (placed.found == Found.some && placed.level == depth && isHousedAt(at, placed.top - ROOM_HEIGHT, placed.top)) {
            Turtle up = edge.pitchUp();
            final switch (find) {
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
}
