module plugins.worlds.trails;

import core.stdc.math : fabs, floor;
import common.worldgen.site : Box, SitePart, Span, Turn;
import caves = plugins.caves.graph;
import plugins.turtle.turtle : CORNER_WAYS, Drawing, Found, Lie, QUARTER_TURN, Turtle, at, boxOf, centered, mixed, negated, reversed;
import plugins.worlds.homesteads : isKeptClear, isLevel, isPalaceFace;
import plugins.worlds.tuning : Land;

enum ulong TRAIL_SALT = 0x5452_4149;
enum int TRAIL_STEPS = 3;
enum int TRAIL_SHORT = 7;
enum int TRAIL_MOUTH = 12;
enum int TRAIL_HALF = 2;
enum int TRAIL_DEEP = 2;
enum int TRAIL_OVER = 1;
enum double TRAIL_SPAN = 6;
enum int CAIRN_HEIGHT = 3;
enum int CAIRN_WIDE = 2;
enum uint LAND_PASSES = 3;

Box roadBox(Span across, Span height, Span along, Turn up, int sign) {
    Span z = height;
    if (sign < 0) {
        z = negated(height);
    }
    if (up == Turn.pitchUp) {
        return boxOf(across, z, along);
    } else {
        return boxOf(z, across, along);
    }
}

struct Skyward {
    Turn up;
    int sign;
}

Skyward skywardOf(Turtle start) {
    double sideways = start.openPen().turn(90, 0).rise();
    double pitched = start.openPen().turn(0, 90).rise();
    Turn up = Turn.pitchUp;
    double rise = pitched;
    if (fabs(sideways) > fabs(pitched)) {
        up = Turn.right;
        rise = sideways;
    }
    int sign = 1;
    if (rise < 0) {
        sign = -1;
    }
    return Skyward(up, sign);
}

Turn upOf(Turtle start) {
    return skywardOf(start).up;
}

Turtle[CORNER_WAYS] groundWaysOf(Turtle heading) {
    Turtle back = reversed(heading);
    if (upOf(heading) == Turn.pitchUp) {
        return [heading, back, heading.right(), heading.left()];
    } else {
        return [heading, back, heading.pitchUp(), heading.pitchDown()];
    }
}

struct Pointer {
    Turtle toward;
    ulong vertex;
    Found found;
}

ulong trailRank(ulong vertex) {
    return mixed(vertex, TRAIL_SALT);
}

Pointer parentOf(Turtle heading, ulong own) {
    Pointer best = Pointer(heading, own, Found.none);
    ulong highest = trailRank(own);
    foreach (way; groundWaysOf(heading)) {
        ulong next = way.forward(1).probeHash(SitePart.vertex);
        if (trailRank(next) > highest) {
            highest = trailRank(next);
            best = Pointer(way, next, Found.some);
        }
    }
    return best;
}

bool isMouthAt(Turtle at, ulong vertex, ref const caves.Root root) {
    if (!caves.isRolledMouth(vertex, root)) {
        return false;
    } else {
        caves.Vertex surface = caves.vertexAt(at, at.openPen());
        caves.Memo memo;
        caves.Bed bed = caves.Bed.ofSurface(&root, &memo);
        return caves.probeSunk(surface, vertex, bed);
    }
}

bool probeMouthBehind(Turtle heading, ulong vertex, ref const caves.Root root, int steps) {
    if (isMouthAt(heading, vertex, root)) {
        return true;
    } else if (steps == 0) {
        return false;
    } else {
        Turtle[CORNER_WAYS] ways = groundWaysOf(heading);
        uint index = 0;
        while (index < CORNER_WAYS && !probeMouthThrough(ways[index].forward(1), vertex, root, steps - 1)) {
            index += 1;
        }
        return index < CORNER_WAYS;
    }
}

bool probeMouthThrough(Turtle child, ulong vertex, ref const caves.Root root, int steps) {
    ulong childVertex = child.probeHash(SitePart.vertex);
    Pointer up = parentOf(child, childVertex);
    return up.found == Found.some && up.vertex == vertex && probeMouthBehind(child, childVertex, root, steps);
}

void trailAlong(Turtle start, Lie lie, ref const Land land) {
    if (isLevel(lie.near) && isLevel(lie.far)) {
        ulong first = start.probeHash(SitePart.vertex);
        Turtle end = start.forward(1);
        ulong second = end.probeHash(SitePart.vertex);
        Pointer up = parentOf(start, first);
        if (up.found == Found.some && up.vertex == second && probeMouthBehind(start, first, land.root, TRAIL_STEPS)) {
            layTrail(start, land);
        } else {
            Turtle back = reversed(end);
            Pointer down = parentOf(back, second);
            if (down.found == Found.some && down.vertex == first && probeMouthBehind(back, second, land.root, TRAIL_STEPS)) {
                layTrail(back, land);
            }
        }
    }
}

bool isTrailGround(double relief) {
    return relief > -TRAIL_SPAN && relief < TRAIL_SPAN;
}

bool canCarryTrail(Turtle from, ref const Land land) {
    return isTrailGround(from.probeRelief()) && isTrailGround(from.forward(1).probeRelief()) && !isBesidePalace(from, land);
}

void layTrail(Turtle from, ref const Land land) {
    if (canCarryTrail(from, land)) {
        paintTrail(from, land);
    }
}

bool isBare(Turtle at, ulong vertex, ref const Land land) {
    if (caves.isRolledMouth(vertex, land.root)) {
        return !isMouthAt(at, vertex, land.root);
    } else {
        return !isKeptClear(groundAlong(at), land);
    }
}

bool isTrailOnward(Turtle at, ulong vertex, ref const Land land) {
    Pointer onward = parentOf(at, vertex);
    return onward.found == Found.some && canCarryTrail(onward.toward, land) && probeMouthBehind(at, vertex, land.root, TRAIL_STEPS);
}

bool isTrailInto(Turtle way, ulong vertex, ref const Land land) {
    Turtle child = way.forward(1);
    ulong childVertex = child.probeHash(SitePart.vertex);
    return parentOf(child, childVertex).vertex == vertex && isTrailOnward(child, childVertex, land);
}

bool isTrailBegun(Turtle at, ulong vertex, ref const Land land) {
    Turtle[CORNER_WAYS] ways = groundWaysOf(at);
    uint index = 0;
    while (index < CORNER_WAYS && !isTrailInto(ways[index], vertex, land)) {
        index += 1;
    }
    return index == CORNER_WAYS;
}

Drawing skywardFrom(Drawing pen, Skyward sky) {
    if (sky.up == Turn.pitchUp) {
        return pen.turn(0, sky.sign * QUARTER_TURN);
    } else {
        return pen.turn(sky.sign * QUARTER_TURN, 0);
    }
}

int landAlong(Turtle from, Skyward sky, int cell) {
    Drawing rising = skywardFrom(from.openPen().forward(cell + 0.5), sky);
    double height = 0;
    foreach (_; 0 .. LAND_PASSES) {
        height -= rising.forward(height).overLand();
    }
    return cast(int) floor(height);
}

void layCairn(Turtle from, Skyward sky, int cell, ref const Land land) {
    int foot = landAlong(from, sky, cell);
    from.paint(land.worlds.fixtures.cairn, roadBox(centered(1), Span(foot, foot + CAIRN_HEIGHT - 1), Span(cell, cell + 1), sky.up, sky.sign));
}

void paintTrail(Turtle from, ref const Land land) {
    int length = from.edgeCells();
    Turtle to = from.forward(1);
    ulong first = from.probeHash(SitePart.vertex);
    ulong last = to.probeHash(SitePart.vertex);
    bool bare = isBare(from, first, land);
    bool begun = bare && isTrailBegun(from, first, land);
    int low = TRAIL_SHORT;
    if (isMouthAt(from, first, land.root)) {
        low = TRAIL_MOUTH;
    } else if (bare && !begun) {
        low = 0;
    }
    int high = length - 1;
    if (isMouthAt(to, last, land.root)) {
        high = length - 1 - TRAIL_MOUTH;
    } else if (isKeptClear(groundAlong(to), land)) {
        high = length - 1 - TRAIL_SHORT;
    }
    Skyward sky = skywardOf(from);
    Span wide = centered(TRAIL_HALF);
    foreach (cell; low .. high + 1) {
        int ground = landAlong(from, sky, cell);
        from.replace(land.worlds.fixtures.trail, roadBox(wide, Span(ground - TRAIL_DEEP, ground + TRAIL_OVER), at(cell), sky.up, sky.sign));
    }
    if (begun) {
        layCairn(from, sky, TRAIL_SHORT - CAIRN_WIDE, land);
    }
    if (isBare(to, last, land) && !isTrailOnward(to, last, land)) {
        layCairn(from, sky, length - 1 - CAIRN_WIDE, land);
    }
}

Turtle groundAlong(Turtle start) {
    if (upOf(start) == Turn.pitchUp) {
        return start;
    } else {
        return start.rollRight();
    }
}

bool isBesidePalace(Turtle start, ref const Land land) {
    Turtle ground = groundAlong(start);
    return isPalaceFace(ground, land) || isPalaceFace(ground.left(), land);
}
