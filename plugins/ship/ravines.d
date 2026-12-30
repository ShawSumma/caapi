module plugins.ship.ravines;

import core.stdc.math : ceil, round, sin;
import common.material : Material;
import common.worldgen.site : SitePart, Span;
import plugins.turtle.turtle : PI, Turtle, at, boxOf, higherOf, mixed, roll;

enum ulong RAVINE_SALT = 0x5241_5649;
enum uint MOST_WAVES = 3;
enum int RAVINE_EDGES = 1;
enum int RAVINE_SWING = 2;
enum int LEAST_RAVINE_WIDTH = 1;
enum uint RAVINE_WIDTH_CHOICES = 3;
enum double RAVINE_ODDS = 0.6;

Turtle shiftedLevel(Turtle corner, int edges) {
    if (edges > 0) {
        return corner.pitchUp().forward(edges).pitchDown();
    } else {
        return corner.pitchDown().forward(-edges).pitchUp();
    }
}

ulong ravineLine(Turtle corner) {
    return shiftedLevel(corner, -RAVINE_EDGES).probeHash(SitePart.line);
}

bool isRavineLine(ulong line) {
    return roll(line, RAVINE_SALT) < RAVINE_ODDS;
}

bool isRavineThrough(Turtle corner) {
    return isRavineLine(ravineLine(corner)) || isRavineLine(ravineLine(corner.right()));
}

int wave(ulong hash, ulong salt, int along, int length, int swing) {
    uint waves = 1 + cast(uint)(mixed(hash, salt) % MOST_WAVES);
    double sign = 1;
    if (mixed(hash, salt + 1) % 2 == 0) {
        sign = -1;
    }
    return cast(int) round(sign * swing * sin(PI * waves * (along + 0.5) / length));
}

enum RavinePart : ubyte {
    floor,
    walls,
}

void ravine(Turtle level, ulong line, RavinePart part) {
    Span column = level.column();
    int length = level.edgeCells();
    foreach (along; 0 .. length) {
        int across = wave(line, RAVINE_SALT + 2, along, length, RAVINE_SWING);
        int half = LEAST_RAVINE_WIDTH + cast(int)(mixed(line, RAVINE_SALT + 4 + along / 4) % RAVINE_WIDTH_CHOICES);
        int bottom = column.low;
        if (part == RavinePart.floor) {
            bottom = column.low + 1 + cast(int)(mixed(line, RAVINE_SALT + 5 + along / 6) % 3);
        }
        level.replace(Material.none, boxOf(Span(across - half, across + half - 1), Span(bottom, column.high), at(along)));
    }
}

void ravineUp(Turtle corner, Turtle next, ulong line) {
    int cells = corner.edgeCells();
    int top = cast(int) ceil(higherOf(higherOf(corner.probeRelief(), next.probeRelief()), 0.0));
    ravine(shiftedLevel(corner, -RAVINE_EDGES), line, RavinePart.floor);
    foreach (level; 0 .. top / cells + 1) {
        if (level == 0) {
            ravine(corner, line, RavinePart.walls);
        } else {
            ravine(shiftedLevel(corner, level), line, RavinePart.walls);
        }
    }
}
