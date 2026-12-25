module plugins.box.box;

import core.stdc.math : floor;
import contract.binding : List, bound;
import contract.content : Content;
import contract.material : Material;
import contract.site : Rhythm, Span;
import plugins.turtle.turtle : STORY, Turtle, at, boxOf, boxesAround, centered, higherOf, lowerOf;

enum int HALF_WIDTH = 5;
enum int DOOR = STORY - 1;
enum int FOUNDATION = 3;
enum int FOOTING = 1;
enum int FOOT_REACH = HALF_WIDTH + 1;
enum Span DOOR_ROWS = centered(1);
enum int STAIR_START = 2 - HALF_WIDTH;
enum int WINDOW_INSET = 1;
enum int WINDOW_WIDTH = 2;
enum float MIDDLE_LANE = 0;
enum float ROUTE_LANE = 0.5f;
enum Rhythm FLOORS = Rhythm(STORY, 0, 1);
enum Rhythm ROOMS = Rhythm(STORY, 1, STORY - 1);
enum Rhythm WINDOW_ROW = Rhythm(STORY, STORY / 2, 1);
enum Rhythm SILL_ROW = Rhythm(STORY, STORY / 2 - 1, 1);
enum int PINNACLE = 3;
enum int LOW = -HALF_WIDTH;
enum int HIGH = HALF_WIDTH - 1;
enum int HUT_STORIES = 2;
enum int HUT_TOP = HUT_STORIES * STORY;
enum size_t MOST_PALETTES = 16;

struct Palette {
    Material wall;
    Material floor;
    Material trim;
}

struct Palettes {
    List!(Palette, MOST_PALETTES) palettes;
    Palette timber;
    Material bench;
    Material lamp;
}

Palettes palettesOf(const(Content)* content) {
    return content.bound!Palettes("box:palettes");
}

immutable int[2] SIDES = [LOW, HIGH];
immutable int[2] WINDOW_STARTS = [LOW + 1 + WINDOW_INSET, HIGH - WINDOW_INSET - WINDOW_WIDTH];

Palette palette(Turtle site, ref const Palettes palettes) {
    return palettes.palettes.items[site.pick(palettes.palettes.count)];
}

int top(Turtle site, int edges) {
    return edges * site.edgeCells() / STORY * STORY;
}

int lane(int story) {
    if (story % 2 == 0) {
        return 1 - HALF_WIDTH;
    } else {
        return HALF_WIDTH - 3;
    }
}

void shell(Turtle tower, int top, Palette palette, int foundation) {
    tower.paint(palette.wall, boxOf(Span(LOW, HIGH), Span(LOW, HIGH), Span(-foundation, top)));
    tower.paint(palette.trim, boxOf(Span(LOW, HIGH), Span(LOW, HIGH), Span(0, top)), FLOORS);
    foreach (x; SIDES) {
        foreach (y; SIDES) {
            tower.paint(palette.trim, boxOf(at(x), at(y), Span(0, top)));
        }
    }
}

void floors(Turtle tower, int top, Palette palette) {
    tower.paint(palette.floor, boxOf(Span(LOW + 1, HIGH - 1), Span(LOW + 1, HIGH - 1), Span(0, top)), FLOORS);
    tower.paint(Material.none, boxOf(Span(LOW + 1, HIGH - 1), Span(LOW + 1, HIGH - 1), Span(0, top)), ROOMS);
}

void windows(Turtle tower, int top) {
    foreach (start; WINDOW_STARTS) {
        Span window = Span(start, start + WINDOW_WIDTH - 1);
        tower.paint(Material.none, boxOf(at(LOW), window, Span(0, top - 1)), WINDOW_ROW);
        tower.paint(Material.none, boxOf(at(HIGH), window, Span(0, top - 1)), WINDOW_ROW);
        tower.paint(Material.none, boxOf(window, at(LOW), Span(0, top - 1)), WINDOW_ROW);
        tower.paint(Material.none, boxOf(window, at(HIGH), Span(0, top - 1)), WINDOW_ROW);
    }
}

void stairs(Turtle tower, int top, Palette palette) {
    int everyOtherStory = 2 * STORY;
    foreach (parity; 0 .. 2) {
        Span stairLane = Span(lane(parity), lane(parity) + 1);
        int floor = parity * STORY;
        foreach (tread; 0 .. STORY - 1) {
            int step = STAIR_START + tread;
            tower.paint(palette.floor, boxOf(at(step), stairLane, Span(0, top - 1)), Rhythm(everyOtherStory, floor + 1, tread + 1));
        }
        tower.paint(Material.none, boxOf(Span(STAIR_START - 1, STAIR_START + STORY - 2), stairLane, Span(STORY, top)), Rhythm(everyOtherStory, floor + STORY, 1));
    }
}

void merlons(Turtle tower, int z, Palette palette) {
    foreach (x; LOW .. HIGH + 1) {
        foreach (y; LOW .. HIGH + 1) {
            if ((x == LOW || x == HIGH || y == LOW || y == HIGH) && (x + y) % 2 == 0) {
                tower.paint(palette.trim, boxOf(at(x), at(y), at(z)));
            }
        }
    }
}

void sills(Turtle tower, int top, Palette palette) {
    foreach (start; WINDOW_STARTS) {
        Span window = Span(start, start + WINDOW_WIDTH - 1);
        tower.fill(palette.trim, boxOf(at(LOW - 1), window, Span(0, top - 1)), SILL_ROW);
        tower.fill(palette.trim, boxOf(at(HIGH + 1), window, Span(0, top - 1)), SILL_ROW);
        tower.fill(palette.trim, boxOf(window, at(LOW - 1), Span(0, top - 1)), SILL_ROW);
        tower.fill(palette.trim, boxOf(window, at(HIGH + 1), Span(0, top - 1)), SILL_ROW);
    }
}

void ledge(Turtle tower, Material material, int jut, Span z) {
    Span outer = Span(LOW - jut, HIGH + jut);
    Span inner = Span(LOW, HIGH);
    foreach (box; boxesAround(outer, outer, inner, inner, z)) {
        tower.fill(material, box);
    }
}

void pinnacles(Turtle tower, int z, Palette palette) {
    foreach (x; SIDES) {
        foreach (y; SIDES) {
            tower.paint(palette.trim, boxOf(at(x), at(y), Span(z, z + PINNACLE - 1)));
        }
    }
}

struct Land {
    double center = 0;
    double[4] sides = 0;
}

Land landAround(Turtle tower) {
    double base = tower.openPen().height();
    Turtle[4] ways = [tower.right(), tower.left(), tower.pitchUp(), tower.pitchDown()];
    Land made;
    made.center = tower.probeRelief() - base;
    foreach (index, way; ways) {
        made.sides[index] = way.forward(1).probeRelief() - base;
    }
    return made;
}

double lowestUnder(Turtle tower, ref const Land land) {
    double share = FOOT_REACH / cast(double) tower.edgeCells();
    double across = lowerOf(0.0, lowerOf(land.sides[0], land.sides[1]) - land.center);
    double along = lowerOf(0.0, lowerOf(land.sides[2], land.sides[3]) - land.center);
    return land.center + (across + along) * share;
}

int footingOf(Turtle tower, ref const Land land, int least) {
    return higherOf(least, FOOTING - cast(int) floor(lowestUnder(tower, land)));
}

void approach(Turtle tower, ref const Land land, Palette palette) {
    double outside = land.center + (land.sides[1] - land.center) * FOOT_REACH / cast(double) tower.edgeCells();
    int ground = cast(int) floor(outside);
    int most = tower.column().high - HALF_WIDTH;
    if (ground < 0) {
        foreach (step; 1 .. lowerOf(-ground, most + 1)) {
            int x = LOW - 1 - step;
            tower.fill(palette.trim, boxOf(at(x), DOOR_ROWS, Span(ground - 1, -step - 1)));
        }
    } else {
        foreach (step; 1 .. lowerOf(ground, most) + 1) {
            int x = LOW - 1 - step;
            tower.fill(palette.trim, boxOf(at(x), DOOR_ROWS, at(step - 1)));
            tower.paint(Material.none, boxOf(at(x), DOOR_ROWS, Span(step, step + DOOR - 1)));
        }
    }
}

void buttresses(Turtle tower, int top, Palette palette, int foundation = FOUNDATION) {
    Land land = landAround(tower);
    int depth = footingOf(tower, land, foundation);
    immutable Span[2] corners = [Span(LOW - 1, LOW), Span(HIGH, HIGH + 1)];
    foreach (x; corners) {
        foreach (y; corners) {
            tower.fill(palette.trim, boxOf(x, y, Span(-depth, top / 2)));
        }
    }
    ledge(tower, palette.wall, 1, Span(-depth, 0));
    approach(tower, land, palette);
}

void roof(Turtle tower, int z, Palette palette) {
    foreach (step; 0 .. HALF_WIDTH + 1) {
        int half = HALF_WIDTH + 1 - step;
        tower.paint(palette.trim, boxOf(centered(half), centered(half), at(z + step)));
    }
}

void stories(Turtle up, int top, Palette palette, int foundation) {
    shell(up, top, palette, foundation);
    floors(up, top, palette);
    windows(up, top);
    sills(up, top, palette);
    stairs(up, top, palette);
}

void tower(Turtle up, int top, Palette palette, int foundation = FOUNDATION) {
    Land land = landAround(up);
    stories(up, top, palette, footingOf(up, land, foundation));
    ledge(up, palette.trim, 1, at(top));
    merlons(up, top + 1, palette);
    pinnacles(up, top + 1, palette);
}

void door(Turtle tower) {
    tower.paint(Material.none, boxOf(at(LOW), centered(1), Span(1, DOOR)));
    tower.paint(Material.none, boxOf(at(LOW - 1), centered(1), Span(0, DOOR)));
}

void hut(Turtle up, ref const Palettes palettes) {
    stories(up, HUT_TOP, palettes.timber, FOUNDATION);
    roof(up, HUT_TOP + 1, palettes.timber);
    door(up);
    up.paint(palettes.bench, boxOf(at(HIGH - 1), at(0), at(1)));
    up.paint(palettes.lamp, boxOf(at(HIGH - 1), at(-1), at(DOOR)));
}

void stairRoute(Turtle tower, int firstFloor, int top) {
    float approach = STAIR_START - 0.5f;
    float landing = STAIR_START + STORY - 0.5f;
    int floor = firstFloor;
    while (floor < top) {
        float stairLane = lane(floor / STORY) + 1;
        tower.stop(approach, MIDDLE_LANE, floor + 1);
        tower.stop(approach, stairLane, floor + 1);
        foreach (tread; 0 .. STORY - 1) {
            tower.stop(STAIR_START + tread + 0.5f, stairLane, floor + tread + 2);
        }
        tower.stop(landing, stairLane, floor + STORY + 1);
        tower.stop(landing, MIDDLE_LANE, floor + STORY + 1);
        floor += STORY;
    }
}
