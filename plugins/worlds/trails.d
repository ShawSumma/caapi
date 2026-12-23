module plugins.worlds.trails;

import core.stdc.math : fabs, floor;
import contract.site : Box, SitePart, Span, Turn;
import caves = plugins.caves.graph;
import plugins.turtle.turtle : Found, Lie, Turtle, boxOf, mixed;
import plugins.worlds.homesteads : GROUND_EDGES, isKeptClear, isLevel, isPalaceFace;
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

Box roadBox(Span across, Span height, Span along, Turn up, int sign) {
    Span z = height;
    if (sign < 0) {
        z = Span(-height.high - 1, -height.low - 1);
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

Turtle[GROUND_EDGES] groundWaysOf(Turtle heading) {
    Turtle back = heading.pitchUp().pitchUp();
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
        Turtle[GROUND_EDGES] ways = groundWaysOf(heading);
        uint index = 0;
        while (index < GROUND_EDGES && !probeMouthThrough(ways[index].forward(1), vertex, root, steps - 1)) {
            index += 1;
        }
        return index < GROUND_EDGES;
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
            Pointer down = parentOf(end.pitchUp().pitchUp(), second);
            if (down.found == Found.some && down.vertex == first && probeMouthBehind(end.pitchUp().pitchUp(), second, land.root, TRAIL_STEPS)) {
                layTrail(end.pitchUp().pitchUp(), land);
            }
        }
    }
}

bool isTrailGround(double relief) {
    return relief > -TRAIL_SPAN && relief < TRAIL_SPAN;
}

void layTrail(Turtle from, ref const Land land) {
    if (isTrailGround(from.probeRelief()) && isTrailGround(from.forward(1).probeRelief()) && !isBesidePalace(from, land)) {
        paintTrail(from, land);
    }
}

void paintTrail(Turtle from, ref const Land land) {
    int length = from.edgeCells();
    Turtle to = from.forward(1);
    int low = TRAIL_SHORT;
    if (isMouthAt(from, from.probeHash(SitePart.vertex), land.root)) {
        low = TRAIL_MOUTH;
    }
    int high = length - 1;
    if (isMouthAt(to, to.probeHash(SitePart.vertex), land.root)) {
        high = length - 1 - TRAIL_MOUTH;
    } else if (isKeptClear(to, land)) {
        high = length - 1 - TRAIL_SHORT;
    }
    double rising = to.probeRelief() - from.probeRelief();
    double base = from.probeRelief();
    Skyward sky = skywardOf(from);
    Turn up = sky.up;
    int sign = sky.sign;
    Span wide = Span(-TRAIL_HALF, TRAIL_HALF - 1);
    foreach (at; low .. high + 1) {
        int ground = cast(int) floor(base + rising * at / length);
        from.replace(land.worlds.fixtures.trail, roadBox(wide, Span(ground - TRAIL_DEEP, ground + TRAIL_OVER), Span(at, at), up, sign));
    }
    Pointer onward = parentOf(to, to.probeHash(SitePart.vertex));
    if (onward.found == Found.none) {
        int top = cast(int) floor(base + rising);
        from.paint(land.worlds.fixtures.cairn, roadBox(Span(-1, 0), Span(top, top + CAIRN_HEIGHT - 1), Span(length - 3, length - 2), up, sign));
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
