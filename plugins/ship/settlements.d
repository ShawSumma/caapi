module plugins.ship.settlements;

import core.stdc.math : ceil, cosh;
import common.material : Material;
import common.worldgen.grounds : Risen;
import common.worldgen.site : Section, SitePart, Span;
import plugins.ship.materials : Materials;
import plugins.ship.ravines : isRavineThrough;
import plugins.turtle.patch : Lifter;
import plugins.turtle.turtle : Drawing, FULL_TURN, Turtle, at, between, boxOf, centered, lowerOf, mixed, probeFoot, quarterHash, roll, upright;

enum ulong PLOT_SALT = 0x504C_4F54;
enum ulong PLACE_SALT = 0x504C_4143;
enum ulong SHAPE_SALT = 0x5348_4150;
enum ulong HOLE_SALT = 0x484F_4C53;
enum ulong SHACK_SALT = 0x5348_434B;
enum ulong MAST_SALT = 0x4D41_5354;
enum double CITY_FROM = 6;
enum double WORN_FROM = 44;
enum double SHACKS_FROM = 57;
enum double HILLS_FROM = 82;
enum double BARREN_FROM = 97;
enum int MOST_PLOTS = 5;
enum double CITY_SPACING = 9;
enum double WORN_SPACING = 13;
enum double SHACK_SPACING = 18;
enum double CITY_ODDS = 0.85;
enum double WORN_ODDS = 0.45;
enum double SHACK_ODDS = 0.6;
enum double PLOT_JITTER = 0.15;
enum double WALL = 1.3;
enum double STORY = 4;
enum double SUNK = 9;
enum double DOOR_HALF = 0.9;
enum double DOOR_TALL = 2.8;
enum double STAIR_WIDE = 1.4;
enum int STAIR_STEPS = 4;
enum double PIERCED = 0.4;
enum uint MOST_HOLES = 7;
enum uint SHACKS_TOGETHER = 4;
enum double SHACK_APART = 5.5;
enum double SHACK_TALL = 3;
enum double POLE_TALL = 9;
enum double MAST_ODDS = 0.8;
enum int MAST_TALL = 17;
enum int MAST_TIE = 4;
enum int MAST_WIRED = 10;
enum int MAST_DIGITS = 3;
enum ulong SHRINE_SALT = 0x5348_524E;
enum double SHRINE_ODDS = 0.35;
enum int SHRINE_FROM = 3;
enum int SHRINE_TO = 7;
enum int SHRINE_HALF = 3;
enum int SHRINE_OPEN = 4;
enum int SHRINE_DEEP = 7;

enum Settled : ubyte {
    none,
    city,
    worn,
    shacks,
}

Settled settledAt(double relief) {
    if (relief < CITY_FROM || !(relief < HILLS_FROM)) {
        return Settled.none;
    } else if (relief < WORN_FROM) {
        return Settled.city;
    } else if (relief < SHACKS_FROM) {
        return Settled.worn;
    } else {
        return Settled.shacks;
    }
}

double spacingOf(Settled settled) {
    final switch (settled) {
        case Settled.none:
        case Settled.city:
            return CITY_SPACING;
        case Settled.worn:
            return WORN_SPACING;
        case Settled.shacks:
            return SHACK_SPACING;
    }
}

double oddsOf(Settled settled) {
    final switch (settled) {
        case Settled.none:
            return 0;
        case Settled.city:
            return CITY_ODDS;
        case Settled.worn:
            return WORN_ODDS;
        case Settled.shacks:
            return SHACK_ODDS;
    }
}

struct Shape {
    double half;
    double deep;
    int stories;
}

void stairs(Drawing inside, Shape shape, double floor, Material step) {
    double high = shape.half - WALL;
    double low = high - STAIR_WIDE;
    inside.limbBoxed(Material.none, STAIR_STEPS, Section(low, high, floor + STORY - 1, floor + STORY + PIERCED));
    foreach (index; 0 .. STAIR_STEPS) {
        inside.forward(index).limbBoxed(step, 1, Section(low, high, floor, floor + index + 1));
    }
}

void house(Drawing back, ulong hash, Shape shape, ref const Materials materials) {
    double top = shape.stories * STORY;
    double inner = shape.half - WALL;
    back.limbBoxed(materials.townWall, shape.deep, Section(-shape.half, shape.half, -SUNK, top - 1));
    back.limbBoxed(materials.townRoof, shape.deep, Section(-shape.half, shape.half, top - 1, top));
    Drawing inside = back.forward(WALL);
    foreach (story; 0 .. shape.stories) {
        double floor = story * STORY;
        Material pane = materials.pane;
        if (roll(hash, SHAPE_SALT + 8 + story) < 0.5) {
            pane = materials.lamp;
        }
        back.forward(shape.deep / 2).limbBoxed(pane, 1, Section(-shape.half, shape.half, floor + 1, floor + 2));
        inside.limbBoxed(Material.none, shape.deep - 2 * WALL, Section(-inner, inner, floor, floor + STORY - 1));
    }
    foreach (story; 0 .. shape.stories) {
        stairs(inside, shape, story * STORY, materials.townRoof);
    }
    back.forward(-PIERCED).limbBoxed(Material.none, WALL + 2 * PIERCED, Section(-DOOR_HALF, DOOR_HALF, 0, DOOR_TALL));
}

void ruin(Drawing back, ulong hash, Shape shape) {
    uint holes = 2 + cast(uint)(mixed(hash, HOLE_SALT) % (MOST_HOLES - 1));
    foreach (hole; 0 .. holes) {
        double along = between(hash, HOLE_SALT + 1 + 4 * hole, 0, shape.deep - 2);
        double across = between(hash, HOLE_SALT + 2 + 4 * hole, -shape.half, shape.half - 2);
        double up = between(hash, HOLE_SALT + 3 + 4 * hole, 1, shape.stories * STORY - 1);
        back.forward(along).limbBoxed(Material.none, 2.5, Section(across, across + 2.5, up, up + 2));
    }
}

void shack(Drawing back, ulong hash, ref const Materials materials) {
    double half = between(hash, SHACK_SALT, 1.9, 2.6);
    double deep = between(hash, SHACK_SALT + 1, 4.4, 5.6);
    Material wall = materials.shackWalls.slice()[mixed(hash, SHACK_SALT + 2) % materials.shackWalls.count];
    Material roof = materials.shackWalls.slice()[mixed(hash, SHACK_SALT + 3) % materials.shackWalls.count];
    back.limbBoxed(wall, deep, Section(-half, half, -SUNK / 2, SHACK_TALL));
    back.limbBoxed(roof, deep, Section(-half, half, SHACK_TALL, SHACK_TALL + 1));
    back.forward(WALL).limbBoxed(Material.none, deep - 2 * WALL, Section(WALL - half, half - WALL, 0, SHACK_TALL));
    back.forward(-PIERCED).limbBoxed(Material.none, WALL + 2 * PIERCED, Section(-DOOR_HALF, DOOR_HALF, 0, DOOR_TALL));
}

void shacks(Drawing middle, ulong hash, ref const Materials materials) {
    uint count = 1 + cast(uint)(mixed(hash, SHACK_SALT + 4) % SHACKS_TOGETHER);
    foreach (index; 0 .. count) {
        Drawing toward = middle.turn(FULL_TURN * index / SHACKS_TOGETHER, 0).forward(SHACK_APART / 2);
        shack(toward, mixed(hash, index), materials);
    }
    middle.limbBoxed(materials.townWall, 1, Section(-0.5, 0.5, -1, POLE_TALL));
    middle.limbBoxed(materials.lamp, 1, Section(-0.5, 0.5, POLE_TALL, POLE_TALL + 1));
}

void plot(Drawing ground, Settled settled, ulong hash, ref const Materials materials) {
    Drawing middle = ground.turn(between(hash, PLACE_SALT, 0, FULL_TURN), 0);
    Shape shape = Shape(between(hash, SHAPE_SALT, 3.2, 4.4), between(hash, SHAPE_SALT + 1, 7, 9), 1 + cast(int)(mixed(hash, SHAPE_SALT + 2) % 4));
    final switch (settled) {
        case Settled.none:
            break;
        case Settled.city:
            house(middle.forward(-shape.deep / 2), hash, shape, materials);
            break;
        case Settled.worn:
            shape.stories = lowerOf(shape.stories, 2);
            Drawing back = middle.forward(-shape.deep / 2);
            house(back, hash, shape, materials);
            ruin(back, hash, shape);
            break;
        case Settled.shacks:
            shacks(middle, hash, materials);
            break;
    }
}

void settle(Turtle corner, ref const Risen risen, ref const Materials materials) {
    double relief = corner.probeRelief();
    Settled settled = settledAt(relief);
    if (settled != Settled.none && !(risen.hasRisen && probeFoot(corner, risen))) {
        Lifter lifter = Lifter.over(corner);
        double cells = corner.edgeCells() / 2;
        int plots = lowerOf(MOST_PLOTS, cast(int) ceil(cells * cosh(relief * lifter.cell) / spacingOf(settled)));
        ulong own = quarterHash(corner);
        foreach (index; 0 .. plots * plots) {
            ulong hash = mixed(own, PLOT_SALT + index);
            double x = (index % plots + 0.5 + between(hash, PLACE_SALT + 1, -PLOT_JITTER, PLOT_JITTER)) * cells / plots;
            double y = (index / plots + 0.5 + between(hash, PLACE_SALT + 2, -PLOT_JITTER, PLOT_JITTER)) * cells / plots;
            double here = lifter.leveled(x, y, 0).relief();
            Settled band = settledAt(here);
            if (roll(hash, PLOT_SALT) < oddsOf(band)) {
                plot(lifter.leveled(x, y, here), band, hash, materials);
            }
        }
    }
}

bool isMastAt(Turtle corner, double relief) {
    return !(relief < BARREN_FROM) && corner.probeOwns(SitePart.vertex) && roll(corner.probeHash(SitePart.vertex), MAST_SALT) < MAST_ODDS && !isRavineThrough(corner);
}

void mast(Turtle corner, double relief, ref const Materials materials) {
    Turtle tower = upright(corner);
    int foot = cast(int) ceil(relief);
    immutable int[2] sides = [-1, 1];
    foreach (x; sides) {
        foreach (y; sides) {
            tower.paint(materials.metal, boxOf(at(x), at(y), Span(foot - MAST_TIE, foot + MAST_TALL)));
        }
        foreach (tie; 1 .. MAST_TALL / MAST_TIE + 1) {
            tower.paint(materials.metal, boxOf(at(0), at(x), at(foot + tie * MAST_TIE)));
        }
    }
    tower.paint(materials.metal, boxOf(at(0), at(0), Span(foot - MAST_TIE, foot - 1)));
    tower.paint(materials.lever, boxOf(at(0), at(0), at(foot)));
    tower.paint(materials.wire, boxOf(at(0), at(0), Span(foot + 1, foot + MAST_WIRED)));
    tower.paint(materials.mastCounter, boxOf(at(0), at(0), at(foot + 2)));
    foreach (digit; 0 .. MAST_DIGITS) {
        tower.paint(materials.mastDigits.at(digit), boxOf(at(1), at(0), at(foot + 5 + digit)));
    }
    tower.paint(materials.mastLamp, boxOf(at(0), at(0), at(foot + MAST_WIRED + 1)));
    tower.paint(materials.metal, boxOf(at(0), at(0), Span(foot + MAST_WIRED + 2, foot + MAST_TALL + MAST_TIE)));
}

bool isShrineRolled()(ulong vertex, double relief) {
    return !(relief < HILLS_FROM) && roll(vertex, SHRINE_SALT) < SHRINE_ODDS;
}

bool isShrineAt(Turtle corner, double relief) {
    return corner.probeOwns(SitePart.vertex) && isShrineRolled(corner.probeHash(SitePart.vertex), relief) && !isRavineThrough(corner);
}

void shrine(Turtle corner, double relief, ref const Materials materials) {
    Turtle tower = upright(corner);
    int foot = cast(int) ceil(relief);
    Span across = Span(SHRINE_FROM, SHRINE_TO);
    Span aside = centered(SHRINE_HALF);
    tower.paint(Material.none, boxOf(across, aside, Span(foot, foot + SHRINE_OPEN)));
    tower.paint(materials.mastStone, boxOf(across, aside, at(foot - 1)));
    tower.fill(materials.mastStone, boxOf(across, aside, Span(foot - SHRINE_DEEP, foot - 2)));
    tower.paint(materials.moonAltar, boxOf(at(SHRINE_TO), at(1), at(foot)));
    tower.paint(materials.moonOffering, boxOf(at(SHRINE_TO), at(-2), at(foot)));
    tower.paint(materials.lamp, boxOf(at(SHRINE_TO), Span(-1, 0), at(foot - 1)));
}

void settlements(Turtle corner, ref const Risen risen, ref const Materials materials) {
    settle(corner, risen, materials);
    double relief = corner.probeRelief();
    if (!(risen.hasRisen && probeFoot(corner, risen))) {
        if (isMastAt(corner, relief)) {
            mast(corner, relief, materials);
        }
        if (isShrineAt(corner, relief)) {
            shrine(corner, relief, materials);
        }
    }
}
