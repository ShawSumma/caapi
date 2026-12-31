module plugins.worlds.homesteads;

import core.stdc.math : floor;
import common.worldgen.api : Api, dataOf;
import common.worldgen.grounds : Risen;
import common.worldgen.site : Site, SitePart, Span, Spot;
import common.worldgen.tags : RoomTag;
import caves = plugins.caves.graph;
import plugins.caves.tables : ADIT_RELIEF, ADIT_SALT;
import palace = plugins.palace.palace;
import plugins.turtle.turtle : Along, CORNER_WAYS, FACE_CORNERS, Found, Lie, Turtle, aroundCorner, backOf, cornersOf, higherOf, isWithin, laidFlat, probeBuilt, reversed, roll, settled, upright;
import plugins.turtle.vectors : Vec;
import plugins.worlds.finds : Find, rolledUnder;
import plugins.worlds.tags : CROWN_AREA, PALACE_AREA, WATCHTOWER_AREA;
import plugins.worlds.towers : hasLevelGates, isInRing, isInWatchtower, layRing, layWatchtower;
import plugins.worlds.tuning : Land;

enum ulong TOWER_SALT = 0x544F_5752;
enum ulong CROWN_SALT = 0x4352_4F57;
enum double CROWN_LEVEL = 4;
enum ulong PALACE_SALT = 0x5041_4C41;
enum double PALACE_DEEPEST = -7;
enum double PALACE_HIGHEST = 7;
enum double PALACE_DOOR_LOWEST = -0.5;
enum double TOWER_RAISED = 0.5;
enum double TOWER_HIGHEST = 2;
enum double SHELTER_SLACK = 0.5;

enum Homestead : ubyte {
    none,
    watchtower,
}

bool hasHatch(Turtle corner, ref const Land land) {
    return rolledUnder(corner, land.worlds.finds).find == Find.bunker;
}

Homestead homesteadAt(Turtle post, ref const Land land) {
    ulong hash = post.probeHash(SitePart.vertex);
    if (caves.isRolledMouth(hash, land.root)) {
        return Homestead.none;
    } else {
        double relief = post.probeRelief();
        if (relief > TOWER_RAISED && relief < TOWER_HIGHEST && roll(hash, TOWER_SALT) < land.worlds.tuning.towerOdds && !probeBuilt(post) && !isRisingAt(laidFlat(post)) && !hasAditBeside(laidFlat(post), land) && !hasHatch(laidFlat(post), land) && !isByPalace(laidFlat(post), land)) {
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
        return WATCHTOWER_AREA;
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
                    found = PALACE_AREA;
                }
            } else if (isCrownFace(quarter, land)) {
                if (isInRing(quarter, cellSpot(spot), land.worlds.towers)) {
                    found = CROWN_AREA;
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
        return caves.isRolledMouth(corner.probeHash(SitePart.vertex), land.root) || hasHatch(corner, *land) || isStoodOn(corner, *land);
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
    return roll(corner.probeHash(SitePart.vertex), ADIT_SALT) < land.worlds.built.caves.tuning.aditOdds && corner.probeRelief() >= ADIT_RELIEF;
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
    } else if (caves.isRolledMouth(vertex, land.root) || probeBuilt(corner) || hasAditBeside(corner, land) || hasHatch(corner, land)) {
        return false;
    } else {
        return homesteadAt(upright(corner), land) == Homestead.none;
    }
}

bool isFreeOn(Turtle face, ref const Land land, Footing footing) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    uint index = 0;
    while (index < FACE_CORNERS && isFreeCorner(corners[index], land, footing)) {
        index += 1;
    }
    return index == FACE_CORNERS;
}

bool isFreeFace(Turtle face, ref const Land land, Footing footing, ulong salt, double odds) {
    return roll(face.probeHash(SitePart.face), salt) < odds && isFreeOn(face, land, footing);
}

bool isCrownFace(Turtle face, ref const Land land) {
    return isFreeFace(face, land, Footing(-CROWN_LEVEL, CROWN_LEVEL), CROWN_SALT, land.worlds.tuning.crownOdds) && hasLevelGates(face) && hasOpenGates(face, land);
}

bool hasOpenGates(Turtle face, ref const Land land) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    uint index = 0;
    while (index < FACE_CORNERS && !isPalaceFace(corners[index].left(), land)) {
        index += 1;
    }
    return index == FACE_CORNERS;
}

bool isByPalace(Turtle corner, ref const Land land) {
    Turtle[CORNER_WAYS] around = aroundCorner(corner);
    uint index = 0;
    while (index < CORNER_WAYS && !isPalaceFace(around[index], land)) {
        index += 1;
    }
    return index < CORNER_WAYS;
}

bool isPalaceGround(Turtle corner, ref const Land land) {
    double relief = corner.probeRelief();
    return relief > PALACE_DEEPEST && relief < PALACE_HIGHEST && !caves.isRolledMouth(corner.probeHash(SitePart.vertex), land.root) && !probeBuilt(corner) && !hasAditBeside(corner, land) && !hasHatch(corner, land);
}

bool isPalaceGrounded(Turtle face, ref const Land land) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    uint index = 0;
    while (index < FACE_CORNERS && isPalaceGround(corners[index], land)) {
        index += 1;
    }
    return index == FACE_CORNERS;
}

bool isPalaceRolled(ulong face, ref const Land land) {
    return roll(face, PALACE_SALT) < land.worlds.tuning.palaceOdds;
}

bool hasRival(Turtle around, ulong middle, ref const Land land) {
    Turtle[FACE_CORNERS] corners = cornersOf(around);
    uint index = 0;
    bool rivalled = false;
    while (index < FACE_CORNERS && !rivalled) {
        ulong other = corners[index].left().probeHash(SitePart.face);
        rivalled = other < middle && isPalaceRolled(other, land);
        index += 1;
    }
    ulong own = around.probeHash(SitePart.face);
    return rivalled || (own < middle && isPalaceRolled(own, land));
}

bool hasRivalAround(Turtle face, ulong middle, ref const Land land) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    uint index = 0;
    while (index < FACE_CORNERS && !hasRival(corners[index].left(), middle, land)) {
        index += 1;
    }
    return index < FACE_CORNERS;
}

double highestCorner(Turtle face) {
    double highest = -double.infinity;
    foreach (corner; cornersOf(face)) {
        highest = higherOf(highest, corner.probeRelief());
    }
    return highest;
}

bool isPalaceMiddle(Turtle face, ref const Land land) {
    ulong middle = face.probeHash(SitePart.face);
    if (!isPalaceRolled(middle, land) || hasRivalAround(face, middle, land) || !isPalaceGrounded(face, land)) {
        return false;
    } else {
        Turtle[FACE_CORNERS] corners = cornersOf(face);
        double highest = -double.infinity;
        uint index = 0;
        while (index < FACE_CORNERS && isPalaceGrounded(corners[index].left(), land)) {
            highest = higherOf(highest, highestCorner(corners[index].left()));
            index += 1;
        }
        return index == FACE_CORNERS && highest > PALACE_DOOR_LOWEST;
    }
}

struct PalaceOver {
    ulong middle;
    palace.Hall hall;
    Found found;
}

PalaceOver palaceOver(Turtle face, ref const Land land) {
    if (isPalaceMiddle(face, land)) {
        return PalaceOver(face.probeHash(SitePart.face), palace.Hall.middle, Found.some);
    } else {
        Turtle[FACE_CORNERS] corners = cornersOf(face);
        uint index = 0;
        while (index < FACE_CORNERS && !isPalaceMiddle(corners[index].left(), land)) {
            index += 1;
        }
        if (index < FACE_CORNERS) {
            return PalaceOver(corners[index].left().probeHash(SitePart.face), palace.Hall.around, Found.some);
        } else {
            return PalaceOver.init;
        }
    }
}

bool isPalaceFace(Turtle face, ref const Land land) {
    return palaceOver(face, land).found == Found.some;
}

bool isOutside(Turtle across, ref const PalaceOver over, ref const Land land) {
    PalaceOver beyond = palaceOver(across, land);
    return beyond.found == Found.none || beyond.middle != over.middle;
}

bool isPalaceDoor(Turtle corner, ref const Land land) {
    PalaceOver over = palaceOver(corner, land);
    return over.found == Found.some && over.hall == palace.Hall.around && isDoorCorner(corner) && corner.probeRelief() > PALACE_DOOR_LOWEST && isOutside(corner.left(), over, land);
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
    if (!(highestCorner(corner) > PALACE_DOOR_LOWEST)) {
        return palace.Door.none;
    } else if (isDoorCorner(corner)) {
        return palace.Door.here;
    } else if (isDoorCorner(corners[1])) {
        return palace.Door.next;
    } else if (isDoorCorner(corners[FACE_CORNERS - 1])) {
        return palace.Door.previous;
    } else {
        return palace.Door.none;
    }
}

palace.Standing standingOf(Turtle corner, ref const PalaceOver over, ref const Land land) {
    palace.Standing made = palace.Standing(over.hall);
    made.land = higherOf(0, cast(int) floor(corner.probeRelief()));
    final switch (over.hall) {
        case palace.Hall.middle:
            break;
        case palace.Hall.around:
            made.door = doorAround(corner);
            made.outer.put(Along.x, isOutside(corner.left(), over, land));
            made.outer.put(Along.y, isOutside(corner.right(), over, land));
            break;
    }
    return made;
}

void palaceQuarter(Turtle corner, ref const PalaceOver over, Window window, ref const Land land) {
    palace.Standing standing = standingOf(corner, over, land);
    final switch (window) {
        case Window.above:
            palace.upperQuarter(corner, standing, *land.worlds.built.palace);
            break;
        case Window.below:
            palace.lowerQuarter(corner, standing, *land.worlds.built.palace);
            break;
    }
}

void standingAt(Turtle start, Lie lie, ref const Land land) {
    Upright at = uprightAt(start, lie);
    if (at.found == Found.some) {
        foreach (quarter; aroundCorner(laidFlat(at.post))) {
            PalaceOver over = palaceOver(quarter, land);
            if (over.found == Found.some) {
                palaceQuarter(quarter, over, at.window, land);
            } else if (isCrownFace(quarter, land)) {
                layRing(quarter, ownHeights(at.window, quarter.edgeCells()).low, land.worlds.towers);
            }
        }
    }
}
