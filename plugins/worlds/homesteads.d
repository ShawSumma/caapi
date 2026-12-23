module plugins.worlds.homesteads;

import core.stdc.math : floor;
import contract.api : Api, dataOf;
import contract.grounds : Risen;
import contract.material : Material;
import contract.site : Site, SitePart, Span, Spot;
import contract.tags : RoomTag, tagNamed;
import box = plugins.box.box;
import caves = plugins.caves.graph;
import palace = plugins.palace.palace;
import plugins.turtle.turtle : FACE_CORNERS, Found, Lie, STORY, Tread, Turtle, aroundCorner, backOf, boxOf, cornersOf, higherOf, isWithin, roll, settled, upright;
import plugins.worlds.tuning : Land, Worlds;

enum ulong TOWER_SALT = 0x544F_5752;
enum ulong CROWN_SALT = 0x4352_4F57;
enum double CROWN_LEVEL = 5;
enum Span CROWN_OUTER = Span(5, 11);
enum Span CROWN_INNER = Span(6, 10);
enum Span CROWN_NEAR_LANE = Span(6, 7);
enum Span CROWN_FAR_LANE = Span(9, 10);
enum int CROWN_FLIGHT = 4;
enum int CROWN_DECK = 12;
enum int CROWN_TOP = 16;
enum int CROWN_FOOTING = 9;
enum Span CROWN_APPROACH = Span(2, 4);
enum int CROWN_LEVEL_CELLS = 6;
enum Span CROWN_DOOR = Span(7, 8);
enum int CROWN_DOOR_HEIGHT = 3;
enum Span CROWN_WALK = Span(2, 4);
enum ulong PALACE_SALT = 0x5041_4C41;
enum double PALACE_DEEPEST = -4;
enum double PALACE_HIGHEST = 4;
enum double PALACE_DOOR_LOWEST = -0.5;
enum uint GROUND_EDGES = 4;
enum double TOWER_RAISED = 0.5;
enum double TOWER_HIGHEST = 2;
enum double SHELTER_SLACK = 0.5;
enum uint WATCHTOWER_AREA = tagNamed("worlds:watchtower-area");
enum uint CROWN_AREA = tagNamed("worlds:crown-area");
enum uint PALACE_AREA = tagNamed("worlds:palace-area");

enum Homestead : ubyte {
    none,
    watchtower,
}

Homestead homesteadAt(Turtle post, ref const Land land) {
    ulong hash = post.probeHash(SitePart.vertex);
    if (land.root.blocked.contains(hash) || caves.isRolledMouth(hash, land.root) || post.probeRising().exists || post.probePort()) {
        return Homestead.none;
    } else {
        double relief = post.probeRelief();
        if (relief > TOWER_RAISED && relief < TOWER_HIGHEST && roll(hash, TOWER_SALT) < land.worlds.tuning.towerOdds && !post.probeSown() && !isRisingAt(post.rollLeft().pitchDown())) {
            return Homestead.watchtower;
        } else {
            return Homestead.none;
        }
    }
}

void watchtower(Turtle post, ref const Worlds worlds) {
    box.Palette palette = worlds.palettes.palettes.items[post.probeHash(SitePart.vertex) % worlds.palettes.palettes.count];
    int top = post.edgeCells() - 2 * STORY;
    box.tower(post, top, palette, 0);
    box.buttresses(post, top, palette, 0);
    box.door(post);
    post.paint(worlds.fixtures.watchLamp, boxOf(Span(-1, 0), Span(-1, 0), Span(top + 1, top + 1)));
    post.paint(palette.trim, boxOf(Span(box.LOW - 2, box.LOW - 2), Span(2, 2), Span(1, 1)));
    post.paint(worlds.fixtures.watchLamp, boxOf(Span(box.LOW - 2, box.LOW - 2), Span(2, 2), Span(2, 2)));
}

struct Post {
    Turtle at;
    Window window;
    Found found;
}

Post shelterOf(Turtle start, Lie lie, ref const Land land) {
    Upright at = uprightAt(start, lie);
    if (at.found == Found.some && homesteadAt(at.post, land) == Homestead.watchtower) {
        return Post(settled(at.post), at.window, Found.some);
    } else {
        return Post.init;
    }
}

Span ownHeights(Window window, int edge) {
    final switch (window) {
        case Window.above:
            return Span(0, edge - 1);
        case Window.below:
            return Span(-edge, -1);
    }
}

void shelterAlong(Turtle start, Lie lie, ref const Land land) {
    Post post = shelterOf(start, lie, land);
    if (post.found == Found.some) {
        watchtower(Turtle(post.at.api, post.at.site, ownHeights(post.window, post.at.edgeCells())), *land.worlds);
    }
}

bool isInWatchtower(Turtle post) {
    Spot at = post.probeSpot();
    int top = post.edgeCells() - 2 * STORY;
    return isWithin(at.x, Span(box.LOW, box.HIGH)) && isWithin(at.y, Span(box.LOW, box.HIGH)) && isWithin(at.z, Span(0, top + box.PINNACLE));
}

RoomTag homesteadRoom(Turtle start, Lie lie, ref const Land land) {
    Post post = shelterOf(start, lie, land);
    if (post.found == Found.some && isInWatchtower(post.at)) {
        return RoomTag.of(WATCHTOWER_AREA);
    } else {
        return standingRoom(start, lie, land);
    }
}

RoomTag standingRoom(Turtle start, Lie lie, ref const Land land) {
    Upright at = uprightAt(start, lie);
    RoomTag found;
    if (at.found == Found.some) {
        Turtle corner = at.post.rollLeft().pitchDown();
        Turtle[GROUND_EDGES] around = aroundCorner(corner);
        uint index = 0;
        while (index < GROUND_EDGES && !found.exists) {
            Turtle quarter = around[index];
            Spot spot = upright(quarter).probeSpot();
            int far = quarter.column().high;
            if (isPalaceFace(quarter, land)) {
                if (isWithin(spot.x, Span(0, far)) && isWithin(spot.y, Span(0, far)) && isWithin(spot.z, Span(palace.FLOOR + 1, palace.CEILING - 1))) {
                    found = RoomTag.of(PALACE_AREA);
                }
            } else if (isCrownFace(quarter, land)) {
                if (isWithin(spot.x, CROWN_OUTER) && isWithin(spot.y, CROWN_OUTER) && isWithin(spot.z, Span(0, CROWN_TOP))) {
                    found = RoomTag.of(CROWN_AREA);
                }
            }
            index += 1;
        }
    }
    return found;
}

bool isKeptClear(Turtle end, ref const Land land) {
    ulong vertex = end.probeHash(SitePart.vertex);
    if (land.root.blocked.contains(vertex) || caves.isRolledMouth(vertex, land.root) || end.probeRising().exists) {
        return true;
    } else {
        bool port = end.probePort();
        return port || end.probeSown() || homesteadAt(end.pitchUp(), land) != Homestead.none;
    }
}

bool isStandingAround(Turtle corner, ref const Land land) {
    Turtle[GROUND_EDGES] around = aroundCorner(corner);
    uint index = 0;
    while (index < GROUND_EDGES && !isPalaceFace(around[index], land) && !isCrownFace(around[index], land)) {
        index += 1;
    }
    return index < GROUND_EDGES;
}

bool isClearing(const(Api)* api, Site vertex, const(Risen)* risen, const(void)* data) {
    const(Land)* land = &dataOf!Land(data);
    Turtle corner = Turtle(api, vertex);
    ulong hash = corner.probeHash(SitePart.vertex);
    if (corner.probeRising().exists || corner.probePort()) {
        return true;
    } else if (risen.hasRisen) {
        return false;
    } else {
        return land.standing.contains(hash) || caves.isRolledMouth(hash, land.root) || homesteadAt(upright(corner), *land) != Homestead.none || isStandingAround(corner, *land);
    }
}

enum Homesteads : ubyte {
    allowed,
    refused,
}

struct Footing {
    double lowest;
    double highest;
    Homesteads homesteads;
}

bool isRisingAt(Turtle corner) {
    return corner.probeRising().exists || isRisingBeside(corner);
}

bool isRisingBeside(Turtle corner) {
    Turtle[GROUND_EDGES] ways = aroundCorner(corner);
    uint index = 0;
    while (index < GROUND_EDGES && !ways[index].forward(1).probeRising().exists) {
        index += 1;
    }
    return index < GROUND_EDGES;
}

bool isFreeCorner(Turtle corner, ref const Land land, Footing footing) {
    ulong vertex = corner.probeHash(SitePart.vertex);
    double relief = corner.probeRelief();
    if (!(relief > footing.lowest && relief < footing.highest)) {
        return false;
    } else if (land.root.blocked.contains(vertex) || caves.isRolledMouth(vertex, land.root) || corner.probeRising().exists) {
        return false;
    } else if (corner.probePort() || corner.probeSown()) {
        return false;
    } else {
        final switch (footing.homesteads) {
            case Homesteads.allowed:
                return true;
            case Homesteads.refused:
                return homesteadAt(upright(corner), land) == Homestead.none;
        }
    }
}

bool isFreeFace(Turtle face, ref const Land land, Footing footing, ulong salt, double odds) {
    if (!(roll(face.probeHash(SitePart.face), salt) < odds)) {
        return false;
    } else {
        Turtle[FACE_CORNERS] corners = cornersOf(face);
        uint index = 0;
        while (index < FACE_CORNERS && isFreeCorner(corners[index], land, footing)) {
            index += 1;
        }
        return index == FACE_CORNERS;
    }
}

bool isCrownFace(Turtle face, ref const Land land) {
    return isFreeFace(face, land, Footing(-CROWN_LEVEL, CROWN_LEVEL, Homesteads.allowed), CROWN_SALT, land.worlds.tuning.crownOdds);
}

bool isPalaceFace(Turtle face, ref const Land land) {
    if (!isFreeFace(face, land, Footing(PALACE_DEEPEST, PALACE_HIGHEST, Homesteads.refused), PALACE_SALT, land.worlds.tuning.palaceOdds)) {
        return false;
    } else {
        double highest = PALACE_DEEPEST;
        foreach (corner; cornersOf(face)) {
            highest = higherOf(highest, corner.probeRelief());
        }
        return highest > PALACE_DOOR_LOWEST;
    }
}

Tread crownTread(int step) {
    int off = step % CROWN_FLIGHT;
    bool outward = step / CROWN_FLIGHT % 2 == 0;
    if (off == CROWN_FLIGHT - 1 && outward) {
        return Tread(Span(CROWN_INNER.high, CROWN_INNER.high), CROWN_INNER);
    } else if (off == CROWN_FLIGHT - 1) {
        return Tread(Span(CROWN_INNER.low, CROWN_INNER.low), CROWN_INNER);
    } else if (outward) {
        return Tread(Span(CROWN_INNER.low + 1 + off, CROWN_INNER.low + 1 + off), CROWN_FAR_LANE);
    } else {
        return Tread(Span(CROWN_INNER.high - 1 - off, CROWN_INNER.high - 1 - off), CROWN_NEAR_LANE);
    }
}

void crownFooting(Turtle quarter, box.Palette palette) {
    quarter.fill(palette.wall, boxOf(CROWN_OUTER, CROWN_OUTER, Span(-CROWN_FOOTING, -1)));
}

void crownQuarter(Turtle quarter, box.Palette palette, Material lamp) {
    int far = quarter.column().high;
    Span outer = CROWN_OUTER;
    Span inner = CROWN_INNER;
    quarter.paint(palette.wall, boxOf(outer, outer, Span(0, CROWN_TOP)));
    quarter.paint(Material.none, boxOf(inner, inner, Span(1, CROWN_TOP - 1)));
    quarter.paint(palette.floor, boxOf(inner, inner, Span(0, 0)));
    quarter.paint(palette.floor, boxOf(inner, inner, Span(CROWN_DECK, CROWN_DECK)));
    foreach (step; 0 .. CROWN_DECK) {
        Tread tread = crownTread(step);
        quarter.paint(palette.trim, boxOf(tread.x, tread.y, Span(step + 1, step + 1)));
    }
    quarter.paint(Material.none, boxOf(Span(inner.low, inner.high - 1), CROWN_FAR_LANE, Span(CROWN_DECK, CROWN_DECK)));
    quarter.paint(Material.none, boxOf(Span(outer.low, outer.low), CROWN_DOOR, Span(1, CROWN_DOOR_HEIGHT)));
    quarter.paint(Material.none, boxOf(CROWN_APPROACH, CROWN_DOOR, Span(1, CROWN_LEVEL_CELLS)));
    Span doorway = Span(CROWN_DECK + 1, CROWN_DECK + CROWN_DOOR_HEIGHT);
    quarter.paint(Material.none, boxOf(CROWN_DOOR, Span(outer.low, outer.low), doorway));
    quarter.paint(Material.none, boxOf(Span(outer.low, outer.low), CROWN_DOOR, doorway));
    quarter.paint(palette.floor, boxOf(Span(outer.low, far), CROWN_WALK, Span(CROWN_DECK, CROWN_DECK)));
    quarter.paint(palette.floor, boxOf(CROWN_WALK, Span(outer.low, far), Span(CROWN_DECK, CROWN_DECK)));
    quarter.paint(palette.trim, boxOf(outer, outer, Span(CROWN_TOP, CROWN_TOP)));
    foreach (x; outer.low .. outer.high + 1) {
        foreach (y; outer.low .. outer.high + 1) {
            bool rim = x == outer.low || x == outer.high || y == outer.low || y == outer.high;
            if (rim && (x + y) % 2 == 0) {
                quarter.paint(palette.trim, boxOf(Span(x, x), Span(y, y), Span(CROWN_TOP + 1, CROWN_TOP + 1)));
            }
        }
    }
    quarter.paint(lamp, boxOf(Span(inner.high, inner.high), Span(inner.high, inner.high), Span(CROWN_TOP - 1, CROWN_TOP - 1)));
}

enum Window : ubyte {
    above,
    below,
}

struct Upright {
    Turtle post;
    Window window;
    Found found;
}

bool isLevel(double height) {
    return height > -SHELTER_SLACK && height < SHELTER_SLACK;
}

Upright uprightAt(Turtle start, Lie lie) {
    double edge = start.edgeCells();
    double near = lie.near;
    double far = lie.far;
    if (isLevel(near) && far > edge - SHELTER_SLACK) {
        return Upright(start, Window.above, Found.some);
    } else if (isLevel(far) && near > edge - SHELTER_SLACK) {
        return Upright(backOf(start), Window.above, Found.some);
    } else if (isLevel(near) && far < SHELTER_SLACK - edge) {
        return Upright(start.pitchUp().pitchUp(), Window.below, Found.some);
    } else if (isLevel(far) && near < SHELTER_SLACK - edge) {
        return Upright(start.forward(1), Window.below, Found.some);
    } else {
        return Upright(start, Window.above, Found.none);
    }
}

bool isAbove(Turtle other, double relief, ulong vertex) {
    double theirs = other.probeRelief();
    return theirs > relief || (theirs == relief && other.probeHash(SitePart.vertex) < vertex);
}

bool isDoorCorner(Turtle corner) {
    double relief = corner.probeRelief();
    ulong vertex = corner.probeHash(SitePart.vertex);
    Turtle[FACE_CORNERS] corners = cornersOf(corner);
    uint index = 1;
    while (index < FACE_CORNERS && !isAbove(corners[index], relief, vertex)) {
        index += 1;
    }
    return index == FACE_CORNERS;
}

void palaceQuarter(Turtle corner, Window window, ref const palace.Materials materials) {
    palace.Door door = palace.Door.none;
    if (isDoorCorner(corner)) {
        door = palace.Door.here;
    }
    final switch (window) {
        case Window.above:
            palace.upperQuarter(corner, door, higherOf(0, cast(int) floor(corner.probeRelief())), materials);
            break;
        case Window.below:
            palace.lowerQuarter(corner, door, materials);
            break;
    }
}

void crownAt(Turtle corner, Window window, ref const box.Palettes palettes) {
    box.Palette palette = palettes.palettes.items[corner.probeHash(SitePart.face) % palettes.palettes.count];
    final switch (window) {
        case Window.above:
            crownQuarter(upright(corner), palette, palettes.lamp);
            break;
        case Window.below:
            crownFooting(upright(corner), palette);
            break;
    }
}

void standingAt(Turtle start, Lie lie, ref const Land land) {
    Upright at = uprightAt(start, lie);
    if (at.found == Found.some) {
        Turtle corner = at.post.rollLeft().pitchDown();
        Turtle[GROUND_EDGES] around = aroundCorner(corner);
        foreach (quarter; around) {
            if (isPalaceFace(quarter, land)) {
                palaceQuarter(quarter, at.window, land.worlds.palace);
            } else if (isCrownFace(quarter, land)) {
                crownAt(quarter, at.window, land.worlds.palettes);
            }
        }
    }
}
