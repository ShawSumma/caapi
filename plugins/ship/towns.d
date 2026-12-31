module plugins.ship.towns;

import common.material : Material;
import common.worldgen.grounds : Risen;
import common.worldgen.site : SitePart, Span;
import plugins.ship.materials : Materials;
import plugins.turtle.patch : Patch, patchOf;
import plugins.turtle.turtle : FACE_CORNERS, Facing, SIDES, Side, Turtle, at, boxOf, cornersOf, facingOf, lowerOf, middleCell, mixed, probeFoot, quarterHash, rimBoxes, roll, upright, width;

enum ulong TOWN_SALT = 0x544F_574E;
enum ulong LANE_SALT = 0x4C41_4E45;
enum ulong ALLEY_SALT = 0x414C_4C59;
enum ulong LOT_SALT = 0x4C4F_5453;
enum ulong KIND_SALT = 0x4B49_4E44;
enum ulong SQUARE_SALT = 0x5351_5541;
enum ulong POST_SALT = 0x504F_5354;
enum double TOWN_ODDS = 0.95;
enum double SQUARE_ODDS = 0.35;
enum double POST_ODDS = 0.06;
enum double LANE_HALF = 1.6;
enum double ALLEY_HALF = 1;
enum int LANE_DEEP = 3;
enum int LANE_HEAD = 4;
enum int MOST_QUARTER = 32;
enum int SQUARE_WIDE = 4;
enum uint LOT_TRIES = 24;
enum uint MOST_HOUSES = 4;
enum int LEAST_LOT = 5;
enum uint LOT_CHOICES = 4;
enum int COURTYARD_LOT = 7;
enum int TOWN_STORY = 4;
enum uint MOST_TOWN_STORIES = 2;
enum int TOWN_DOOR = 3;
enum uint LIT_ONE_IN = 2;
enum int WALK_REACH = 8;
enum int POST_TALL = 2;

enum Use : ubyte {
    open,
    lane,
    built,
}

enum HouseKind : ubyte {
    house,
    workshop,
    glasshouse,
}

immutable HouseKind[5] HOUSE_KINDS = [HouseKind.house, HouseKind.house, HouseKind.house, HouseKind.workshop, HouseKind.glasshouse];

struct Lots {
    Use[MOST_QUARTER][MOST_QUARTER] uses;
    int cells;

    bool isInside(int x, int y) const {
        return x >= 0 && y >= 0 && x < cells && y < cells;
    }

    bool isFree(Span xs, Span ys) const {
        uint taken = 0;
        foreach (x; xs.low .. xs.high + 1) {
            foreach (y; ys.low .. ys.high + 1) {
                if (isInside(x, y) && uses[x][y] != Use.open) {
                    taken += 1;
                }
            }
        }
        return taken == 0;
    }

    void take(Span xs, Span ys, Use use) {
        foreach (x; xs.low .. xs.high + 1) {
            foreach (y; ys.low .. ys.high + 1) {
                if (isInside(x, y)) {
                    uses[x][y] = use;
                }
            }
        }
    }
}

void lane(Turtle quarter, int x, int y, ref const Materials materials) {
    quarter.replace(Material.none, boxOf(at(x), at(y), Span(0, LANE_HEAD)));
    quarter.fill(materials.townPath, boxOf(at(x), at(y), Span(-LANE_DEEP, -2)));
    quarter.paint(materials.townPath, boxOf(at(x), at(y), at(-1)));
}

struct Doorway {
    int x;
    int y;
    int stepX;
    int stepY;

    static Doorway of(Span xs, Span ys, Side door) {
        final switch (door) {
            case Side.yLow:
                return Doorway(middleCell(xs), ys.low, 0, -1);
            case Side.xLow:
                return Doorway(xs.low, middleCell(ys), -1, 0);
            case Side.xHigh:
                return Doorway(xs.high, middleCell(ys), 1, 0);
            case Side.yHigh:
                return Doorway(middleCell(xs), ys.high, 0, 1);
        }
    }
}

int walkOf(ref const Lots lots, Doorway door) {
    int steps = 1;
    while (steps < WALK_REACH && lots.isInside(door.x + steps * door.stepX, door.y + steps * door.stepY) && lots.uses[door.x + steps * door.stepX][door.y + steps * door.stepY] == Use.open) {
        steps += 1;
    }
    if (lots.isInside(door.x + steps * door.stepX, door.y + steps * door.stepY) && lots.uses[door.x + steps * door.stepX][door.y + steps * door.stepY] == Use.lane) {
        return steps;
    } else {
        return WALK_REACH;
    }
}

Side doorSide(ref const Lots lots, Span xs, Span ys, ulong hash) {
    Side best = SIDES[hash % SIDES.length];
    int nearest = WALK_REACH;
    foreach (side; SIDES) {
        int walk = walkOf(lots, Doorway.of(xs, ys, side));
        if (walk < nearest) {
            nearest = walk;
            best = side;
        }
    }
    return best;
}

void furnish(ref const Facing facing, HouseKind kind, ulong hash, ref const Materials materials) {
    int right = facing.xs.high - 1;
    int front = facing.ys.low + 1;
    final switch (kind) {
        case HouseKind.house:
            facing.frame.paint(materials.furniture, boxOf(at(right), at(front), at(0)));
            facing.frame.paint(materials.seat, boxOf(at(right), at(front + 1), at(0)));
            break;
        case HouseKind.workshop:
            facing.frame.paint(materials.middleShop.slice()[hash % materials.middleShop.count], boxOf(at(right), at(front), at(0)));
            facing.frame.paint(materials.townChest, boxOf(at(right), at(front + 1), at(0)));
            break;
        case HouseKind.glasshouse:
            Span bedX = Span(facing.xs.low + 1, right);
            Span bedY = Span(front + 2, facing.ys.high - 1);
            if (bedY.low <= bedY.high) {
                facing.frame.paint(materials.soil, boxOf(bedX, bedY, at(-1)));
                facing.frame.paint(materials.crops.slice()[hash % materials.crops.count], boxOf(bedX, bedY, at(0)));
            }
            break;
    }
}

void house(Facing facing, ulong hash, ref const Materials materials) {
    Turtle quarter = facing.frame;
    Span xs = facing.xs;
    Span ys = facing.ys;
    HouseKind kind = HOUSE_KINDS[mixed(hash, KIND_SALT) % HOUSE_KINDS.length];
    Material wall = materials.townWall;
    Material roof = materials.townRoof;
    int stories = 1 + cast(int)(mixed(hash, TOWN_SALT) % MOST_TOWN_STORIES);
    if (kind == HouseKind.glasshouse) {
        wall = materials.pane;
        roof = materials.pane;
        stories = 1;
    }
    int top = stories * TOWN_STORY;
    Span inX = Span(xs.low + 1, xs.high - 1);
    Span inY = Span(ys.low + 1, ys.high - 1);
    quarter.fill(materials.townWall, boxOf(xs, ys, Span(-LANE_DEEP, -2)));
    quarter.paint(materials.townRoof, boxOf(xs, ys, at(-1)));
    quarter.paint(wall, boxOf(xs, ys, Span(0, top - 1)));
    quarter.paint(Material.none, boxOf(inX, inY, Span(0, top - 1)));
    quarter.paint(roof, boxOf(xs, ys, at(top)));
    foreach (box; rimBoxes(xs, ys, at(top + 1))) {
        quarter.paint(wall, box);
    }
    int door = middleCell(xs);
    quarter.paint(materials.door, boxOf(at(door), at(ys.low), Span(0, TOWN_DOOR - 1)));
    foreach (story; 0 .. stories) {
        int sill = story * TOWN_STORY + 2;
        Material pane = materials.pane;
        if (mixed(hash, TOWN_SALT + 1 + story) % LIT_ONE_IN == 0) {
            pane = materials.lamp;
        }
        quarter.paint(pane, boxOf(at(door), at(ys.high), at(sill)));
        quarter.paint(pane, boxOf(at(xs.low), at(middleCell(ys)), at(sill)));
        quarter.paint(pane, boxOf(at(xs.high), at(middleCell(ys)), at(sill)));
    }
    if (kind != HouseKind.glasshouse) {
        int steps = lowerOf(top, width(inX));
        foreach (step; 0 .. steps) {
            quarter.paint(materials.townRoof, boxOf(at(inX.low + step), at(inY.high), at(step)));
        }
        if (steps == top) {
            quarter.paint(Material.none, boxOf(Span(inX.low + top - 2, inX.low + top - 1), at(inY.high), at(top)));
        }
    }
    furnish(facing, kind, hash, materials);
}

void courtyardHouse(Facing facing, ref const Materials materials) {
    Turtle quarter = facing.frame;
    Span xs = facing.xs;
    Span ys = facing.ys;
    Span court = Span(xs.low + 2, xs.high - 2);
    Span courtY = Span(ys.low + 2, ys.high - 2);
    quarter.fill(materials.townWall, boxOf(xs, ys, Span(-LANE_DEEP, -2)));
    quarter.paint(materials.townRoof, boxOf(xs, ys, at(-1)));
    quarter.paint(materials.townWall, boxOf(xs, ys, Span(0, TOWN_STORY - 1)));
    quarter.paint(Material.none, boxOf(Span(xs.low + 1, xs.high - 1), Span(ys.low + 1, ys.high - 1), Span(0, TOWN_STORY - 1)));
    quarter.paint(materials.townRoof, boxOf(xs, ys, at(TOWN_STORY)));
    quarter.paint(Material.none, boxOf(court, courtY, at(TOWN_STORY)));
    int[2] postXs = [court.low, court.high];
    int[2] postYs = [courtY.low, courtY.high];
    foreach (x; postXs) {
        foreach (y; postYs) {
            quarter.paint(materials.townWall, boxOf(at(x), at(y), Span(0, TOWN_STORY - 1)));
        }
    }
    quarter.replace(Material.none, boxOf(court, courtY, Span(TOWN_STORY + 1, 2 * TOWN_STORY)));
    quarter.paint(materials.tank, boxOf(at(middleCell(court)), at(middleCell(courtY)), at(-1)));
    quarter.paint(materials.door, boxOf(at(middleCell(xs)), at(ys.low), Span(0, TOWN_DOOR - 1)));
    foreach (box; rimBoxes(xs, ys, at(TOWN_STORY + 1))) {
        quarter.paint(materials.townWall, box);
    }
}

void square(Turtle quarter, ref const Materials materials) {
    Span whole = Span(0, SQUARE_WIDE - 1);
    quarter.fill(materials.townPath, boxOf(whole, whole, Span(-LANE_DEEP, -2)));
    quarter.paint(materials.townRoof, boxOf(whole, whole, at(-1)));
    quarter.replace(Material.none, boxOf(whole, whole, Span(0, 2 * TOWN_STORY)));
    quarter.paint(materials.tank, boxOf(at(0), at(0), Span(-2, -1)));
    quarter.paint(materials.townWall, boxOf(at(1), Span(0, 1), at(0)));
    quarter.paint(materials.townWall, boxOf(at(0), at(1), at(0)));
}

void lampPost(Turtle quarter, int x, int y, ref const Materials materials) {
    quarter.paint(materials.townWall, boxOf(at(x), at(y), Span(0, POST_TALL - 1)));
    quarter.paint(materials.lamp, boxOf(at(x), at(y), at(POST_TALL)));
}

void lots(Turtle quarter, ref Lots lots, ulong hash, ref const Materials materials) {
    int far = lots.cells - 1;
    uint built = 0;
    uint tried = 0;
    while (tried < LOT_TRIES && built < MOST_HOUSES) {
        ulong own = mixed(hash, LOT_SALT + tried);
        int wide = LEAST_LOT + cast(int)(mixed(own, 1) % LOT_CHOICES);
        int deep = LEAST_LOT + cast(int)(mixed(own, 2) % LOT_CHOICES);
        int x = 1 + cast(int)(mixed(own, 3) % (far - wide));
        int y = 1 + cast(int)(mixed(own, 4) % (far - deep));
        Span xs = Span(x, x + wide - 1);
        Span ys = Span(y, y + deep - 1);
        if (lots.isFree(xs, ys)) {
            Side side = doorSide(lots, xs, ys, own);
            Doorway door = Doorway.of(xs, ys, side);
            int walk = walkOf(lots, door);
            Facing facing = facingOf(quarter, xs, ys, side);
            if (wide >= COURTYARD_LOT && deep >= COURTYARD_LOT) {
                courtyardHouse(facing, materials);
            } else {
                house(facing, own, materials);
            }
            lots.take(Span(xs.low - 1, xs.high + 1), Span(ys.low - 1, ys.high + 1), Use.built);
            if (walk < WALK_REACH) {
                foreach (step; 1 .. walk) {
                    lane(quarter, door.x + step * door.stepX, door.y + step * door.stepY, materials);
                    lots.uses[door.x + step * door.stepX][door.y + step * door.stepY] = Use.lane;
                }
            }
            built += 1;
        }
        tried += 1;
    }
}

Lots lanesIn(Patch wide, Patch narrow, int cells) {
    Lots made;
    made.cells = cells;
    foreach (x; 0 .. cells) {
        foreach (y; 0 .. cells) {
            if (wide.linesAway(x, y, cells) < LANE_HALF || narrow.linesAway(x, y, cells) < ALLEY_HALF) {
                made.uses[x][y] = Use.lane;
            }
        }
    }
    return made;
}

void posts(Turtle quarter, ref const Lots lots, ulong hash, ref const Materials materials) {
    foreach (x; 1 .. lots.cells - 1) {
        foreach (y; 1 .. lots.cells - 1) {
            bool beside = lots.uses[x - 1][y] == Use.lane || lots.uses[x + 1][y] == Use.lane || lots.uses[x][y - 1] == Use.lane || lots.uses[x][y + 1] == Use.lane;
            if (lots.uses[x][y] == Use.open && beside && roll(mixed(hash, x * lots.cells + y), POST_SALT) < POST_ODDS) {
                lampPost(quarter, x, y, materials);
            }
        }
    }
}

void towns(Turtle face, ref const Risen risen, ref const Materials materials) {
    ulong hash = face.probeHash(SitePart.face);
    int cells = face.edgeCells() / 2;
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    foreach (index; 0 .. FACE_CORNERS) {
        Turtle corner = corners[index];
        ulong vertex = corner.probeHash(SitePart.vertex);
        Turtle quarter = upright(corner);
        if (!(risen.hasRisen && probeFoot(corner, risen))) {
            Lots plan = lanesIn(patchOf(corners, index, LANE_SALT), patchOf(corners, index, ALLEY_SALT), cells);
            foreach (x; 0 .. cells) {
                foreach (y; 0 .. cells) {
                    if (plan.uses[x][y] == Use.lane) {
                        lane(quarter, x, y, materials);
                    }
                }
            }
            if (roll(hash, TOWN_SALT) < TOWN_ODDS) {
                if (roll(vertex, SQUARE_SALT) < SQUARE_ODDS) {
                    square(quarter, materials);
                    plan.take(Span(0, SQUARE_WIDE - 1), Span(0, SQUARE_WIDE - 1), Use.lane);
                }
                lots(quarter, plan, quarterHash(corner), materials);
                posts(quarter, plan, quarterHash(corner), materials);
            }
        }
    }
}
