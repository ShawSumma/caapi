module plugins.worlds.finds;

import core.stdc.math : floor, sqrt;
import contract.binding : bound;
import contract.content : Content;
import contract.material : Material;
import contract.site : SitePart, Span, Spot;
import contract.tags : RoomTag, tagNamed;
import caves = plugins.caves.graph;
import plugins.caves.tables : Mouth;
import plugins.turtle.turtle : Found, Turtle, boxOf, floorDiv, higherOf, roll, upright;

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
enum uint GEODE_AREA = tagNamed("worlds:geode-area");
enum uint BUNKER_AREA = tagNamed("worlds:bunker-area");
enum uint LAB_AREA = tagNamed("worlds:lab-area");
enum uint RUIN_AREA = tagNamed("worlds:ruin-area");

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
    Material madeGround;
    double bunkerOdds;
    double labOdds;
    double geodeOdds;
    double ruinOdds;
}

FindsMaterials findsOf(const(Content)* content) {
    return content.bound!FindsMaterials("worlds:finds");
}

enum Find : ubyte {
    none,
    bunker,
    lab,
    geode,
}

Find findOf(ulong hash, ref const FindsMaterials materials) {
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

void room(Turtle up, Material wall, int bottom, int top, ref const FindsMaterials materials) {
    up.paint(materials.madeGround, boxOf(across(ROOM_HALF), across(ROOM_HALF), Span(top - FIND_BELOW, top - FIND_BELOW)));
    up.paint(wall, boxOf(across(ROOM_HALF), across(ROOM_HALF), Span(bottom - 1, top + 1)));
    up.paint(Material.none, boxOf(across(ROOM_HALF - 1), across(ROOM_HALF - 1), Span(bottom, top)));
    middle(up, materials.lamp, top + 1);
}

void bunker(Turtle up, int bottom, int top, ref const FindsMaterials materials) {
    room(up, materials.wall, bottom, top, materials);
    up.paint(materials.floor, boxOf(across(ROOM_HALF - 1), across(ROOM_HALF - 1), Span(bottom - 1, bottom - 1)));
    corners(up, materials.sieve, bottom);
    middle(up, materials.spool, bottom);
    middle(up, materials.pamphlet, bottom + 1);
}

void lab(Turtle up, int bottom, int top, ref const FindsMaterials materials) {
    room(up, materials.labWall, bottom, top, materials);
    Span band = Span(bottom + 1, top - 1);
    up.paint(materials.pane, boxOf(across(ROOM_HALF), across(PANE_HALF), band));
    up.paint(materials.pane, boxOf(across(PANE_HALF), across(ROOM_HALF), band));
    up.paint(Material.none, boxOf(across(ROOM_HALF - 1), across(ROOM_HALF - 1), band));
    corners(up, materials.lab, bottom);
    middle(up, materials.catalog, bottom);
    middle(up, materials.pamphlet, bottom + 1);
}

void geode(Turtle up, int bottom, int top, ref const FindsMaterials materials) {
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

void ruin(Turtle up, int ground, ref const FindsMaterials materials) {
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

Ruin ruinUnder(Turtle at, ref const FindsMaterials materials) {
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

void ruins(Turtle at, Turtle edge, int depth, ref const FindsMaterials materials) {
    Ruin under = ruinUnder(at, materials);
    if (under.found == Found.some && under.level == depth) {
        ruin(edge.pitchUp(), under.ground + depth * at.edgeCells(), materials);
    }
}

struct Housed {
    Find find;
    Level placed;
}

Housed rolledUnder(Turtle at, ref const FindsMaterials materials) {
    ulong hash = at.probeHash(SitePart.vertex);
    Find find = findOf(hash, materials);
    if (find != Find.none && !at.probePort() && !at.probeRising().exists) {
        int cells = at.edgeCells();
        double cover = LEAST_COVER + COVER_CHOICES * roll(hash, DEPTH_SALT);
        double topEdges = higherOf(at.probeRelief() / cells, -HIGHEST) - cover;
        return Housed(find, levelled(cast(int) floor(topEdges * cells), cells));
    } else {
        return Housed(Find.none, Level(0, 0, Found.none));
    }
}

bool isCaveVertex(Turtle vertex, ref caves.Bed bed) {
    caves.Vertex at = caves.vertexAt(vertex, vertex.openPen());
    return caves.isOpenVertex(at, bed);
}

bool isCaveFree(Turtle at, int level, ref caves.Bed bed) {
    if (bed.mouth == Mouth.none) {
        return true;
    } else {
        return !isCaveVertex(upright(at).forward(-level - 1), bed);
    }
}

bool isRoomed(Turtle at, Level placed, ref caves.Bed bed) {
    return placed.found == Found.some && isHousedAt(at, placed.top - ROOM_HEIGHT, placed.top) && isCaveFree(at, placed.level, bed);
}

Housed housedUnder(Turtle at, ref caves.Bed bed, ref const FindsMaterials materials) {
    Housed rolled = rolledUnder(at, materials);
    if (rolled.find != Find.none && isRoomed(at, rolled.placed, bed)) {
        return rolled;
    } else {
        return Housed(Find.none, rolled.placed);
    }
}

bool isWithin(double at, double low, double high) {
    return !(at < low) && at < high;
}

bool isInGeode(Spot at, int top) {
    double dz = floor(at.z) - (top + FIND_ABOVE - GEODE_RADIUS);
    if (!isWithin(dz, -GEODE_RADIUS, GEODE_RADIUS + 1)) {
        return false;
    } else {
        int half = higherOf(cast(int) floor(sqrt(cast(double)(GEODE_RADIUS * GEODE_RADIUS - dz * dz))), 1) - 1;
        return isWithin(at.x, -half, half) && isWithin(at.y, -half, half);
    }
}

RoomTag findRoomOf(Turtle ground, Turtle edge, int depth, ref caves.Bed bed, ref const FindsMaterials materials) {
    int cells = ground.edgeCells();
    Spot at = edge.pitchUp().probeSpot();
    Housed housed = rolledUnder(ground, materials);
    Ruin under = ruinUnder(ground, materials);
    Find find = Find.none;
    if (housed.placed.level == depth && isRoomed(ground, housed.placed, bed)) {
        find = housed.find;
    }
    int top = housed.placed.top + depth * cells;
    bool roomed = isWithin(at.x, -(ROOM_HALF - 1), ROOM_HALF - 1) && isWithin(at.y, -(ROOM_HALF - 1), ROOM_HALF - 1) && isWithin(at.z, top - ROOM_HEIGHT, top + 1);
    int ruinFloor = under.ground + depth * cells;
    if (find == Find.geode && isInGeode(at, top)) {
        return RoomTag.of(GEODE_AREA);
    } else if (find == Find.bunker && roomed) {
        return RoomTag.of(BUNKER_AREA);
    } else if (find == Find.lab && roomed) {
        return RoomTag.of(LAB_AREA);
    } else if (under.found == Found.some && under.level == depth && isWithin(at.x, -ROOM_HALF, ROOM_HALF) && isWithin(at.y, -ROOM_HALF, ROOM_HALF) && isWithin(at.z, ruinFloor + 1, ruinFloor + RUIN_HEIGHT)) {
        return RoomTag.of(RUIN_AREA);
    } else {
        return RoomTag.init;
    }
}

void finds(Turtle at, Turtle edge, int depth, ref caves.Bed bed, ref const FindsMaterials materials) {
    Housed housed = rolledUnder(at, materials);
    if (housed.find != Find.none && housed.placed.level == depth && isRoomed(at, housed.placed, bed)) {
        int top = housed.placed.top + depth * at.edgeCells();
        int bottom = top - ROOM_HEIGHT;
        Turtle up = edge.pitchUp();
        final switch (housed.find) {
            case Find.none:
                break;
            case Find.bunker:
                bunker(up, bottom, top, materials);
                break;
            case Find.lab:
                lab(up, bottom, top, materials);
                break;
            case Find.geode:
                geode(up, bottom, top, materials);
                break;
        }
    }
}
