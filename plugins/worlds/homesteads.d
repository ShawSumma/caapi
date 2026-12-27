module plugins.worlds.homesteads;

import core.stdc.math : floor;
import contract.api : Api, dataOf;
import contract.grounds : Risen;
import contract.site : Site, SitePart, Span, Spot;
import contract.tags : RoomTag, tagNamed;
import caves = plugins.caves.graph;
import plugins.caves.tables : ADIT_RELIEF, ADIT_SALT;
import palace = plugins.palace.palace;
import plugins.turtle.turtle : CORNER_WAYS, FACE_CORNERS, Found, Lie, Turtle, aroundCorner, backOf, cornersOf, higherOf, isWithin, laidFlat, probeBuilt, reversed, roll, settled, upright;
import plugins.turtle.vectors : Vec;
import plugins.worlds.towers : hasLevelGates, isInRing, isInWatchtower, layRing, layWatchtower;
import plugins.worlds.tuning : Land;

enum ulong TOWER_SALT = 0x544F_5752;
enum ulong CROWN_SALT = 0x4352_4F57;
enum double CROWN_LEVEL = 4;
enum ulong PALACE_SALT = 0x5041_4C41;
enum double PALACE_DEEPEST = -4;
enum double PALACE_HIGHEST = 4;
enum double PALACE_DOOR_LOWEST = -0.5;
enum double TOWER_RAISED = 0.5;
enum double TOWER_HIGHEST = 2;
enum double SHELTER_SLACK = 0.5;
enum uint WATCHTOWER_AREA = tagNamed("worlds:watchtower-area");
enum uint CROWN_AREA = tagNamed("worlds:tower-ring-area");
enum uint PALACE_AREA = tagNamed("worlds:palace-area");

enum Homestead : ubyte {
    none,
    watchtower,
}

Homestead homesteadAt(Turtle post, ref const Land land) {
    ulong hash = post.probeHash(SitePart.vertex);
    if (caves.isRolledMouth(hash, land.root)) {
        return Homestead.none;
    } else {
        double relief = post.probeRelief();
        if (relief > TOWER_RAISED && relief < TOWER_HIGHEST && roll(hash, TOWER_SALT) < land.worlds.tuning.towerOdds && !probeBuilt(post) && !isRisingAt(laidFlat(post)) && !hasAditBeside(laidFlat(post), land)) {
            return Homestead.watchtower;
        } else {
            return Homestead.none;
        }
    }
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
        Span heights = ownHeights(post.window, post.at.edgeCells());
        layWatchtower(Turtle(post.at.api, post.at.site, heights), heights.low, land.worlds.towers);
    }
}

Vec cellSpot(Spot spot) {
    return Vec(floor(spot.x) + 0.5, floor(spot.y) + 0.5, floor(spot.z) + 0.5);
}

RoomTag homesteadRoom(Turtle start, Lie lie, ref const Land land) {
    Post post = shelterOf(start, lie, land);
    if (post.found == Found.some && isInWatchtower(cellSpot(post.at.probeSpot()))) {
        return RoomTag.of(WATCHTOWER_AREA);
    } else {
        return standingRoom(start, lie, land);
    }
}

RoomTag standingRoom(Turtle start, Lie lie, ref const Land land) {
    Upright at = uprightAt(start, lie);
    RoomTag found;
    if (at.found == Found.some) {
        Turtle[CORNER_WAYS] around = aroundCorner(laidFlat(at.post));
        uint index = 0;
        while (index < CORNER_WAYS && !found.exists) {
            Turtle quarter = around[index];
            Spot spot = upright(quarter).probeSpot();
            int far = quarter.column().high;
            if (isPalaceFace(quarter, land)) {
                if (isWithin(spot.x, Span(0, far)) && isWithin(spot.y, Span(0, far)) && isWithin(spot.z, Span(palace.FLOOR + 1, palace.CEILING - 1))) {
                    found = RoomTag.of(PALACE_AREA);
                }
            } else if (isCrownFace(quarter, land)) {
                if (isInRing(quarter, cellSpot(spot), land.worlds.towers)) {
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
    return caves.isRolledMouth(vertex, land.root) || probeBuilt(end) || homesteadAt(end.pitchUp(), land) != Homestead.none;
}

bool isStandingAround(Turtle corner, ref const Land land) {
    Turtle[CORNER_WAYS] around = aroundCorner(corner);
    uint index = 0;
    while (index < CORNER_WAYS && !isPalaceFace(around[index], land) && !isCrownFace(around[index], land)) {
        index += 1;
    }
    return index < CORNER_WAYS;
}

bool isStoodOn(Turtle corner, ref const Land land) {
    return homesteadAt(upright(corner), land) != Homestead.none || isStandingAround(corner, land);
}

bool isClearing(const(Api)* api, Site vertex, const(Risen)* risen, const(void)* data) {
    const(Land)* land = &dataOf!Land(data);
    Turtle corner = Turtle(api, vertex);
    if (corner.probeRising().exists || corner.probePort()) {
        return true;
    } else if (risen.hasRisen) {
        return false;
    } else {
        return caves.isRolledMouth(corner.probeHash(SitePart.vertex), land.root) || isStoodOn(corner, *land);
    }
}

struct Footing {
    double lowest;
    double highest;
}

bool isRisingAt(Turtle corner) {
    return corner.probeRising().exists || isRisingBeside(corner);
}

bool isRisingBeside(Turtle corner) {
    Turtle[CORNER_WAYS] ways = aroundCorner(corner);
    uint index = 0;
    while (index < CORNER_WAYS && !ways[index].forward(1).probeRising().exists) {
        index += 1;
    }
    return index < CORNER_WAYS;
}

bool isAditAt(Turtle corner, ref const Land land) {
    return roll(corner.probeHash(SitePart.vertex), ADIT_SALT) < land.worlds.caves.tuning.aditOdds && corner.probeRelief() >= ADIT_RELIEF;
}

bool hasAditBeside(Turtle corner, ref const Land land) {
    Turtle[CORNER_WAYS] ways = aroundCorner(corner);
    uint index = 0;
    while (index < CORNER_WAYS && !isAditAt(ways[index].forward(1), land)) {
        index += 1;
    }
    return index < CORNER_WAYS;
}

bool isFreeCorner(Turtle corner, ref const Land land, Footing footing) {
    ulong vertex = corner.probeHash(SitePart.vertex);
    double relief = corner.probeRelief();
    if (!(relief > footing.lowest && relief < footing.highest)) {
        return false;
    } else if (caves.isRolledMouth(vertex, land.root) || probeBuilt(corner) || hasAditBeside(corner, land)) {
        return false;
    } else {
        return homesteadAt(upright(corner), land) == Homestead.none;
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
    return isFreeFace(face, land, Footing(-CROWN_LEVEL, CROWN_LEVEL), CROWN_SALT, land.worlds.tuning.crownOdds) && hasLevelGates(face);
}

bool isPalaceFace(Turtle face, ref const Land land) {
    if (!isFreeFace(face, land, Footing(PALACE_DEEPEST, PALACE_HIGHEST), PALACE_SALT, land.worlds.tuning.palaceOdds)) {
        return false;
    } else {
        double highest = PALACE_DEEPEST;
        foreach (corner; cornersOf(face)) {
            highest = higherOf(highest, corner.probeRelief());
        }
        return highest > PALACE_DOOR_LOWEST;
    }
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
        return Upright(reversed(start), Window.below, Found.some);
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

palace.Door doorAround(Turtle corner) {
    Turtle[FACE_CORNERS] corners = cornersOf(corner);
    if (isDoorCorner(corner)) {
        return palace.Door.here;
    } else if (isDoorCorner(corners[1])) {
        return palace.Door.next;
    } else if (isDoorCorner(corners[FACE_CORNERS - 1])) {
        return palace.Door.previous;
    } else {
        return palace.Door.none;
    }
}

void palaceQuarter(Turtle corner, Window window, ref const palace.Materials materials) {
    palace.Door door = doorAround(corner);
    final switch (window) {
        case Window.above:
            palace.upperQuarter(corner, door, higherOf(0, cast(int) floor(corner.probeRelief())), materials);
            break;
        case Window.below:
            palace.lowerQuarter(corner, door, materials);
            break;
    }
}

void standingAt(Turtle start, Lie lie, ref const Land land) {
    Upright at = uprightAt(start, lie);
    if (at.found == Found.some) {
        foreach (quarter; aroundCorner(laidFlat(at.post))) {
            if (isPalaceFace(quarter, land)) {
                palaceQuarter(quarter, at.window, land.worlds.palace);
            } else if (isCrownFace(quarter, land)) {
                layRing(quarter, ownHeights(at.window, quarter.edgeCells()).low, land.worlds.towers);
            }
        }
    }
}
