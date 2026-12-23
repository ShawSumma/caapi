module plugins.ship.moons;

import core.stdc.math : atan2, ceil, floor, round, sin, sqrt;
import contract.api : Api;
import contract.grounds : Risen;
import contract.material : Material;
import contract.site : Box, Rhythm, Site, SitePart, Span;
import plugins.ship.materials : Materials;
import plugins.turtle.turtle : FACE_CORNERS, Rows, TURN_TREADS, Turtle, between, boxOf, cornersOf, discRows, higherOf, lowerOf, mixed, ringRows, roll, unitOf, upright, wedgeRows;

enum int FOOTING = 6;
enum ulong TOWER_SALT = 0x544F_5752;
enum ulong TOWER_TALL_SALT = 0x5354_4F52;
enum double TOWER_ODDS = 0.05;
enum int STORY = 5;
enum int LEAST_STORIES = 5;
enum uint STORY_CHOICES = 5;
enum int DOOR_HEIGHT = 3;
enum double FULL_TURN = 6.283185307179586;
enum double HALF_TURN = 3.141592653589793;
enum int MOST_QUARTER = 32;

struct Moon {
    const(Materials)* materials;
}

struct Lows {
    double lowest;
    double highest;
}

bool isFootAt(Turtle corner, ref const Risen risen) {
    return risen.hasRisen && corner.probeHash(SitePart.vertex) == Turtle(corner.api, risen.foot).probeHash(SitePart.vertex);
}

double reliefCellsAt(Turtle corner) {
    return corner.probeRelief();
}

Lows reliefsOf(Turtle face) {
    Lows found = Lows(double.infinity, -double.infinity);
    foreach (corner; cornersOf(face)) {
        double relief = reliefCellsAt(corner);
        found.lowest = lowerOf(found.lowest, relief);
        found.highest = higherOf(found.highest, relief);
    }
    return found;
}

bool isDry(Lows reliefs) {
    return reliefs.lowest > 0;
}

struct Heights {
    int[MOST_QUARTER][MOST_QUARTER] low;
    int[MOST_QUARTER][MOST_QUARTER] high;
    int far;

    static Heights empty(int far) {
        Heights made;
        made.far = far;
        foreach (x; 0 .. far + 1) {
            foreach (y; 0 .. far + 1) {
                made.low[x][y] = 1;
                made.high[x][y] = 0;
            }
        }
        return made;
    }

    bool isEmpty(int x, int y) const {
        return low[x][y] > high[x][y];
    }

    bool isHeld(int x, int y, int z) const {
        return low[x][y] <= z && z <= high[x][y];
    }

    void set(int x, int y, int bottom, int top) {
        low[x][y] = bottom;
        high[x][y] = top;
    }

    void clear(int x, int y) {
        low[x][y] = 1;
        high[x][y] = 0;
    }
}

void fillHeights(Turtle quarter, Material material, ref const Heights heights) {
    int bottom = int.max;
    int top = int.min;
    foreach (x; 0 .. heights.far + 1) {
        foreach (y; 0 .. heights.far + 1) {
            if (heights.low[x][y] <= heights.high[x][y]) {
                bottom = lowerOf(bottom, heights.low[x][y]);
                top = higherOf(top, heights.high[x][y]);
            }
        }
    }
    foreach (z; bottom .. top + 1) {
        foreach (y; 0 .. heights.far + 1) {
            int x = 0;
            while (x <= heights.far) {
                if (heights.isHeld(x, y, z)) {
                    int start = x;
                    while (x <= heights.far && heights.isHeld(x, y, z)) {
                        x += 1;
                    }
                    quarter.fill(material, boxOf(Span(start, x - 1), Span(y, y), Span(z, z)));
                } else {
                    x += 1;
                }
            }
        }
    }
}

struct Spot {
    double across;
    double angle;
}

Spot spotOf(int x, int y) {
    return Spot(sqrt((x + 0.5) * (x + 0.5) + (y + 0.5) * (y + 0.5)), atan2(y + 0.5, x + 0.5));
}

double lobed(double angle, double second, double fourth) {
    return 1 + second * sin(2 * angle) + fourth * sin(4 * angle);
}

double hump(double across, double radius) {
    double share = across / radius;
    if (!(share < 1)) {
        return 0;
    } else {
        return sqrt(1 - share * share);
    }
}

enum ulong HEAP_SALT = 0x4845_4150;
enum ulong SHEET_SALT = 0x5348_4554;
enum ulong TEMPLE_SALT = 0x5445_4D50;
enum ulong HOLE_SALT = 0x484F_4C45;
enum ulong PUFF_SALT = 0x5055_4646;
enum double HEAP_ODDS = 0.3;
enum double SHEET_ODDS = 0.45;
enum double CLUSTER_ODDS = 0.5;
enum double TEMPLE_ODDS = 0.1;
enum int HEAP_BASE = 38;
enum int SHEET_BASE = 46;
enum int TEMPLE_BASE = 32;
enum uint ALTITUDES = 4;
enum int ALTITUDE_STEP = 3;
enum double LEAST_HEAP = 5;
enum double HEAP_SPREAD = 9;
enum double LEAST_DOME = 3;
enum double DOME_SPREAD = 5;
enum double MOST_LOBE = 0.35;
enum uint MOST_HOLES = 3;
enum double LEAST_HOLE = 1.5;
enum double HOLE_SPREAD = 2.5;
enum uint MOST_PUFFS = 2;
enum double LEAST_PUFF = 1.5;
enum double PUFF_SPREAD = 2;
enum double SHEET_SWELL = 2;
enum int CLOUD_THICK = 3;
enum double RIM_THICK = 3;
enum double STYLOBATE = 8.5;
enum double COLONNADE = 6;
enum double COLUMN_THICK = 1.2;
enum int COLUMN_TALL = 6;
enum double ROOF_STEP = 1.5;
enum int ROOF_TIERS = 5;
enum int TEMPLE_TALL = 2 + COLUMN_TALL + 1 + ROOF_TIERS;

int altitudeOf(ulong hash, ulong salt, int base) {
    return base + ALTITUDE_STEP * cast(int)(mixed(hash, salt + 1) % ALTITUDES);
}

void puffs(ref Heights heights, ulong hash, int base) {
    int far = heights.far;
    uint count = cast(uint)(mixed(hash, PUFF_SALT) % (MOST_PUFFS + 1));
    foreach (puff; 0 .. count) {
        double radius = between(hash, PUFF_SALT + 2 + puff, LEAST_PUFF, LEAST_PUFF + PUFF_SPREAD);
        double centreX = between(hash, PUFF_SALT + 5 + puff, radius + 1, far - radius);
        double centreY = between(hash, PUFF_SALT + 8 + puff, radius + 1, far - radius);
        foreach (x; 0 .. far + 1) {
            foreach (y; 0 .. far + 1) {
                double across = sqrt((x + 0.5 - centreX) * (x + 0.5 - centreX) + (y + 0.5 - centreY) * (y + 0.5 - centreY));
                if (across < radius && heights.isEmpty(x, y)) {
                    heights.set(x, y, base, base + cast(int) round(radius * hump(across, radius)));
                } else if (across < radius) {
                    heights.set(x, y, lowerOf(heights.low[x][y], base), higherOf(heights.high[x][y], base + cast(int) round(radius * hump(across, radius))));
                }
            }
        }
    }
}

void holes(ref Heights heights, ulong hash) {
    int far = heights.far;
    uint count = cast(uint)(mixed(hash, HOLE_SALT) % (MOST_HOLES + 1));
    foreach (hole; 0 .. count) {
        double radius = between(hash, HOLE_SALT + 2 + hole, LEAST_HOLE, LEAST_HOLE + HOLE_SPREAD);
        double centreX = between(hash, HOLE_SALT + 5 + hole, radius + 1, far - radius);
        double centreY = between(hash, HOLE_SALT + 8 + hole, radius + 1, far - radius);
        foreach (x; 0 .. far + 1) {
            foreach (y; 0 .. far + 1) {
                if ((x + 0.5 - centreX) * (x + 0.5 - centreX) + (y + 0.5 - centreY) * (y + 0.5 - centreY) < radius * radius) {
                    heights.clear(x, y);
                }
            }
        }
    }
}

void heap(Turtle quarter, ulong vertex, ulong own, ref const Materials materials) {
    int far = quarter.column().high;
    Heights heights = Heights.empty(far);
    int base = altitudeOf(vertex, HEAP_SALT, HEAP_BASE);
    double radius = between(vertex, HEAP_SALT + 2, LEAST_HEAP, LEAST_HEAP + HEAP_SPREAD);
    double dome = between(vertex, HEAP_SALT + 3, LEAST_DOME, LEAST_DOME + DOME_SPREAD);
    double second = between(own, HEAP_SALT + 4, -MOST_LOBE, MOST_LOBE);
    double fourth = between(own, HEAP_SALT + 5, -MOST_LOBE, MOST_LOBE);
    foreach (x; 0 .. far + 1) {
        foreach (y; 0 .. far + 1) {
            Spot spot = spotOf(x, y);
            double edge = radius * lobed(spot.angle, second, fourth);
            if (spot.across < edge) {
                int bottom = base + cast(int) round(1 - hump(spot.across, edge));
                int top = base + 1 + cast(int) round(dome * hump(spot.across, edge) * lobed(spot.angle, fourth, second));
                heights.set(x, y, bottom, top);
            }
        }
    }
    puffs(heights, own, base + 1);
    fillHeights(quarter, materials.cloud, heights);
}

void pancake(Turtle quarter, ulong vertex, ulong own, ref const Materials materials) {
    int far = quarter.column().high;
    Heights heights = Heights.empty(far);
    int base = altitudeOf(vertex, SHEET_SALT, SHEET_BASE);
    double radius = between(vertex, SHEET_SALT + 2, far - LEAST_HEAP, far + 1.5);
    double second = between(own, SHEET_SALT + 4, -MOST_LOBE, MOST_LOBE);
    double fourth = between(own, SHEET_SALT + 5, -MOST_LOBE, MOST_LOBE);
    double swell = between(own, SHEET_SALT + 6, -SHEET_SWELL, SHEET_SWELL);
    foreach (x; 0 .. far + 1) {
        foreach (y; 0 .. far + 1) {
            Spot spot = spotOf(x, y);
            if (spot.across < radius * lobed(spot.angle, second, fourth)) {
                int lifted = base + cast(int) round(swell * sin(2 * spot.angle) * hump(spot.across, radius));
                heights.set(x, y, lifted, lifted + 1);
            }
        }
    }
    holes(heights, own);
    fillHeights(quarter, materials.cloud, heights);
}

void cluster(Turtle quarter, ulong own, ref const Materials materials) {
    int far = quarter.column().high;
    Heights heights = Heights.empty(far);
    puffs(heights, own, altitudeOf(own, PUFF_SALT, HEAP_BASE));
    fillHeights(quarter, materials.cloud, heights);
}

void cloudTemple(Turtle quarter, ulong vertex, ref const Materials materials) {
    Span column = Span(0, quarter.column().high);
    int base = altitudeOf(vertex, TEMPLE_SALT, TEMPLE_BASE);
    double widest = column.high - 0.5;
    int floorLevel = base + CLOUD_THICK;
    Rows bowl = discRows(column, 0, 0, widest);
    quarter.fillRows(materials.cloud, bowl, Span(base, floorLevel - 1));
    Rows rim = ringRows(column, widest - RIM_THICK, widest);
    quarter.fillRows(materials.cloud, rim, Span(floorLevel, floorLevel + TEMPLE_TALL));
    Rows step = discRows(column, 0, 0, STYLOBATE);
    Rows platform = discRows(column, 0, 0, STYLOBATE - 1);
    quarter.paintRows(materials.templeStone, step, Span(floorLevel, floorLevel));
    quarter.paintRows(materials.templeStone, platform, Span(floorLevel + 1, floorLevel + 1));
    Rows[TURN_TREADS] columns = wedgeRows(column, COLONNADE, COLONNADE + COLUMN_THICK);
    int shaft = floorLevel + 2;
    foreach (wedge; 0 .. QUARTER_WEDGES / 2) {
        quarter.paintRows(materials.templeStone, columns[2 * wedge], Span(shaft, shaft + COLUMN_TALL - 1));
    }
    Rows beam = ringRows(column, COLONNADE - 0.5, COLONNADE + COLUMN_THICK + 0.5);
    quarter.paintRows(materials.templeStone, beam, Span(shaft + COLUMN_TALL, shaft + COLUMN_TALL));
    foreach (tier; 0 .. ROOF_TIERS) {
        Rows roof = discRows(column, 0, 0, COLONNADE + COLUMN_THICK + 0.5 - tier * ROOF_STEP);
        quarter.paintRows(materials.templeStone, roof, Span(shaft + COLUMN_TALL + 1 + tier, shaft + COLUMN_TALL + 1 + tier));
    }
    quarter.paint(materials.templeStone, boxOf(Span(0, 0), Span(0, 0), Span(shaft, shaft)));
    quarter.paint(materials.templeFlame, boxOf(Span(0, 0), Span(0, 0), Span(shaft + 1, shaft + 1)));
}

enum ulong HAZE_SALT = 0x4841_5A45;
enum double HAZE_ODDS = 0.35;
enum int HAZE_LIFT = 2;
enum double LEAST_HAZE = 6;
enum double LEAST_HAZE_THICK = 2;
enum double HAZE_THICK_SPREAD = 4;

void hazeBank(Turtle corner, ulong vertex, ulong own, ref const Materials materials) {
    Turtle quarter = upright(corner);
    int far = quarter.column().high;
    Heights heights = Heights.empty(far);
    int base = cast(int) ceil(higherOf(reliefCellsAt(corner), 0.0)) + HAZE_LIFT;
    double radius = between(vertex, HAZE_SALT + 2, LEAST_HAZE, far + 1.5);
    double thick = between(vertex, HAZE_SALT + 3, LEAST_HAZE_THICK, LEAST_HAZE_THICK + HAZE_THICK_SPREAD);
    double second = between(own, HAZE_SALT + 4, -MOST_LOBE, MOST_LOBE);
    double fourth = between(own, HAZE_SALT + 5, -MOST_LOBE, MOST_LOBE);
    foreach (x; 0 .. far + 1) {
        foreach (y; 0 .. far + 1) {
            Spot spot = spotOf(x, y);
            double edge = radius * lobed(spot.angle, second, fourth);
            if (spot.across < edge) {
                heights.set(x, y, base, base + cast(int) round(thick * hump(spot.across, edge) * lobed(spot.angle, fourth, second)));
            }
        }
    }
    holes(heights, own);
    fillHeights(quarter, materials.haze, heights);
}

bool isTowerAt(ulong vertex) {
    return roll(vertex, TOWER_SALT) < TOWER_ODDS;
}

enum ulong RING_SALT = 0x5249_4E47;
enum int RING_BASE = 30;
enum double RING_INNER = 9;
enum double RING_WIDE = 2.5;

void iceRing(Turtle quarter, ulong vertex, ref const Materials materials) {
    Rows ring = ringRows(Span(0, quarter.column().high), RING_INNER, RING_INNER + RING_WIDE);
    int base = altitudeOf(vertex, RING_SALT, RING_BASE);
    quarter.fillRows(materials.ringIce, ring, Span(base, base));
}

void clouds(Turtle corner, ulong faceHash, ref const Materials materials) {
    ulong vertex = corner.probeHash(SitePart.vertex);
    ulong own = vertex ^ faceHash;
    Turtle quarter = upright(corner);
    if (isTowerAt(vertex)) {
        iceRing(quarter, vertex, materials);
    } else if (roll(vertex, TEMPLE_SALT) < TEMPLE_ODDS) {
        cloudTemple(quarter, vertex, materials);
    } else if (!isTowerAt(vertex) && roll(vertex, HEAP_SALT) < HEAP_ODDS) {
        heap(quarter, vertex, own, materials);
    } else if (!isTowerAt(vertex) && roll(vertex, SHEET_SALT) < SHEET_ODDS) {
        pancake(quarter, vertex, own, materials);
    } else if (!isTowerAt(vertex) && roll(own, PUFF_SALT) < CLUSTER_ODDS) {
        cluster(quarter, own, materials);
    }
}

enum ulong AURORA_SALT = 0x4155_524F;
enum ulong RAVINE_SALT = 0x5241_5649;
enum ulong ARCH_SALT = 0x4152_4348;
enum int SKY_EDGES = 2;
enum uint MOST_WAVES = 3;
enum int CURTAIN_SWING = 4;
enum int CURTAIN_SAG = 3;
enum int LEAST_CURTAIN = 8;
enum uint CURTAIN_CHOICES = 8;
enum int FRINGE = 2;
enum int RAVINE_EDGES = 1;
enum int RAVINE_SWING = 2;
enum int LEAST_RAVINE_WIDTH = 1;
enum uint RAVINE_WIDTH_CHOICES = 3;
enum double RAVINE_ODDS = 0.6;
enum double ARCH_ODDS = 0.25;
enum int ARCH_TALL = 4;
enum int ARCH_HALF = 2;

struct Sky {
    double odds;
}

immutable Sky OCHRE_SKY = Sky(0.08);
immutable Sky MONU_SKY = Sky(0.45);

bool isLeadingEdge(Turtle[FACE_CORNERS] corners, uint index) {
    return corners[index].probeHash(SitePart.vertex) < corners[(index + 1) % FACE_CORNERS].probeHash(SitePart.vertex);
}

Turtle shiftedLevel(Turtle corner, int edges) {
    if (edges > 0) {
        return corner.pitchUp().forward(edges).pitchDown();
    } else {
        return corner.pitchDown().forward(-edges).pitchUp();
    }
}

int wave(ulong hash, ulong salt, int along, int length, int swing) {
    uint waves = 1 + cast(uint)(mixed(hash, salt) % MOST_WAVES);
    double sign = 1;
    if (mixed(hash, salt + 1) % 2 == 0) {
        sign = -1;
    }
    return cast(int) round(sign * swing * sin(HALF_TURN * waves * (along + 0.5) / length));
}

void curtain(Turtle sky, ulong line, ref const Materials materials) {
    Span column = sky.column();
    int length = sky.edgeCells();
    int tall = LEAST_CURTAIN + cast(int)(mixed(line, AURORA_SALT + 2) % CURTAIN_CHOICES);
    Material body = materials.auroras.items[0];
    Material fringe = materials.auroras.items[1 + mixed(line, AURORA_SALT + 3) % (materials.auroras.count - 1)];
    int before = wave(line, AURORA_SALT + 4, 0, length, CURTAIN_SWING);
    foreach (along; 0 .. length) {
        int across = wave(line, AURORA_SALT + 4, along, length, CURTAIN_SWING);
        int bottom = column.low + 1 + wave(line, AURORA_SALT + 6, along, length, CURTAIN_SAG) + CURTAIN_SAG;
        int top = lowerOf(bottom + tall, column.high - 1);
        Span x = Span(lowerOf(before, across), higherOf(before, across));
        before = across;
        sky.fill(body, boxOf(x, Span(bottom, top - FRINGE), Span(along, along)));
        sky.fill(fringe, boxOf(x, Span(top - FRINGE + 1, top), Span(along, along)));
    }
}

void auroras(Turtle face, Sky sky, ref const Materials materials) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    foreach (index, corner; corners) {
        if (isLeadingEdge(corners, cast(uint) index)) {
            Turtle up = shiftedLevel(corner, SKY_EDGES);
            ulong line = up.probeHash(SitePart.line);
            if (roll(line, AURORA_SALT) < sky.odds) {
                curtain(up, line, materials);
            }
        }
    }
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
        level.replace(Material.none, boxOf(Span(across - half, across + half - 1), Span(bottom, column.high), Span(along, along)));
    }
}

enum RavinePart : ubyte {
    floor,
    walls,
}

void ravineUp(Turtle corner, Turtle next, ulong line) {
    int cells = corner.edgeCells();
    int top = cast(int) ceil(higherOf(higherOf(reliefCellsAt(corner), reliefCellsAt(next)), 0.0));
    ravine(shiftedLevel(corner, -RAVINE_EDGES), line, RavinePart.floor);
    foreach (level; 0 .. top / cells + 1) {
        if (level == 0) {
            ravine(corner, line, RavinePart.walls);
        } else {
            ravine(shiftedLevel(corner, level), line, RavinePart.walls);
        }
    }
}

void arch(Turtle corner) {
    int length = corner.edgeCells();
    corner.replace(Material.none, boxOf(Span(-ARCH_HALF, ARCH_HALF - 1), Span(1, ARCH_TALL), Span(length / 3, 2 * length / 3)));
}

enum ulong TOWN_SALT = 0x544F_574E;
enum double TOWN_ODDS = 0.6;
enum double TOWN_FLAT_CELLS = 2;
enum int STREET = 2;
enum int LEAST_LOT = 4;
enum uint LOT_CHOICES = 4;
enum int TOWN_STORY = 4;
enum uint MOST_TOWN_STORIES = 3;
enum int TOWN_DOOR = 3;
enum uint LIT_ONE_IN = 4;
enum ulong COURTYARD_SALT = 0x434F_5552;
enum ulong SQUARE_SALT = 0x5351_5541;
enum int COURTYARD_LOT = 6;
enum double COURTYARD_ODDS = 0.45;
enum double SQUARE_ODDS = 0.35;

bool isValleyFloor(Lows reliefs) {
    return !(reliefs.lowest < 0) && reliefs.highest < TOWN_FLAT_CELLS;
}

void house(Turtle quarter, Span xs, Span ys, ulong hash, ref const Materials materials) {
    int stories = 1 + cast(int)(mixed(hash, TOWN_SALT) % MOST_TOWN_STORIES);
    int top = stories * TOWN_STORY;
    Span inX = Span(xs.low + 1, xs.high - 1);
    Span inY = Span(ys.low + 1, ys.high - 1);
    quarter.fill(materials.townWall, boxOf(xs, ys, Span(-2, -1)));
    quarter.paint(materials.townWall, boxOf(xs, ys, Span(0, top - 1)));
    quarter.paint(Material.none, boxOf(inX, inY, Span(0, top - 1)));
    quarter.paint(materials.townRoof, boxOf(xs, ys, Span(top, top)));
    quarter.paint(materials.townWall, boxOf(xs, Span(ys.low, ys.low), Span(top + 1, top + 1)));
    quarter.paint(materials.townWall, boxOf(xs, Span(ys.high, ys.high), Span(top + 1, top + 1)));
    quarter.paint(materials.townWall, boxOf(Span(xs.low, xs.low), ys, Span(top + 1, top + 1)));
    quarter.paint(materials.townWall, boxOf(Span(xs.high, xs.high), ys, Span(top + 1, top + 1)));
    int door = (xs.low + xs.high) / 2;
    quarter.paint(Material.none, boxOf(Span(door, door), Span(ys.low, ys.low), Span(0, TOWN_DOOR - 1)));
    foreach (story; 0 .. stories) {
        int sill = story * TOWN_STORY + 2;
        Material pane = Material.none;
        if (mixed(hash, TOWN_SALT + 1 + story) % LIT_ONE_IN == 0) {
            pane = materials.lamp;
        }
        quarter.paint(pane, boxOf(Span(door, door), Span(ys.high, ys.high), Span(sill, sill)));
        quarter.paint(pane, boxOf(Span(xs.low, xs.low), Span((ys.low + ys.high) / 2, (ys.low + ys.high) / 2), Span(sill, sill)));
    }
    int steps = lowerOf(top, inX.high - inX.low + 1);
    foreach (step; 0 .. steps) {
        quarter.paint(materials.townRoof, boxOf(Span(inX.low + step, inX.low + step), Span(inY.high, inY.high), Span(step, step)));
    }
    if (steps == top) {
        quarter.paint(Material.none, boxOf(Span(inX.low + top - 2, inX.low + top - 1), Span(inY.high, inY.high), Span(top, top)));
    }
}

void courtyardHouse(Turtle quarter, Span xs, Span ys, ref const Materials materials) {
    Span court = Span(xs.low + 2, xs.high - 2);
    Span courtY = Span(ys.low + 2, ys.high - 2);
    quarter.fill(materials.townWall, boxOf(xs, ys, Span(-2, -1)));
    quarter.paint(materials.townWall, boxOf(xs, ys, Span(0, TOWN_STORY - 1)));
    quarter.paint(Material.none, boxOf(Span(xs.low + 1, xs.high - 1), Span(ys.low + 1, ys.high - 1), Span(0, TOWN_STORY - 1)));
    quarter.paint(materials.townRoof, boxOf(xs, ys, Span(TOWN_STORY, TOWN_STORY)));
    quarter.paint(Material.none, boxOf(court, courtY, Span(TOWN_STORY, TOWN_STORY)));
    int[2] postXs = [court.low, court.high];
    int[2] postYs = [courtY.low, courtY.high];
    foreach (x; postXs) {
        foreach (y; postYs) {
            quarter.paint(materials.townWall, boxOf(Span(x, x), Span(y, y), Span(0, TOWN_STORY - 1)));
        }
    }
    int middleX = (court.low + court.high) / 2;
    int middleY = (courtY.low + courtY.high) / 2;
    quarter.paint(materials.tank, boxOf(Span(middleX, middleX), Span(middleY, middleY), Span(-1, -1)));
    int door = (xs.low + xs.high) / 2;
    quarter.paint(Material.none, boxOf(Span(door, door), Span(ys.low, ys.low), Span(0, TOWN_DOOR - 1)));
    quarter.paint(materials.townWall, boxOf(xs, Span(ys.low, ys.low), Span(TOWN_STORY + 1, TOWN_STORY + 1)));
    quarter.paint(materials.townWall, boxOf(xs, Span(ys.high, ys.high), Span(TOWN_STORY + 1, TOWN_STORY + 1)));
    quarter.paint(materials.townWall, boxOf(Span(xs.low, xs.low), ys, Span(TOWN_STORY + 1, TOWN_STORY + 1)));
    quarter.paint(materials.townWall, boxOf(Span(xs.high, xs.high), ys, Span(TOWN_STORY + 1, TOWN_STORY + 1)));
}

void square(Turtle quarter, Span xs, Span ys, ref const Materials materials) {
    quarter.paint(materials.townRoof, boxOf(xs, ys, Span(-1, -1)));
    quarter.paint(Material.none, boxOf(xs, ys, Span(0, TOWN_STORY)));
    quarter.paint(materials.tank, boxOf(Span(0, 0), Span(0, 0), Span(-2, -1)));
    quarter.paint(materials.townWall, boxOf(Span(1, 1), Span(0, 1), Span(0, 0)));
    quarter.paint(materials.townWall, boxOf(Span(0, 0), Span(1, 1), Span(0, 0)));
}

int lotEnd(int start, int far, ulong hash) {
    return lowerOf(start + LEAST_LOT - 1 + cast(int)(hash % LOT_CHOICES), far - 1);
}

bool isCourtyardLot(Span xs, Span ys, ulong hash) {
    return xs.high - xs.low + 1 >= COURTYARD_LOT && ys.high - ys.low + 1 >= COURTYARD_LOT && roll(hash, COURTYARD_SALT) < COURTYARD_ODDS;
}

void town(Turtle quarter, ulong hash, ulong vertex, ref const Materials materials) {
    int far = quarter.column().high;
    int x = STREET;
    uint row = 0;
    while (x + LEAST_LOT - 1 < far) {
        int xEnd = lotEnd(x, far, mixed(hash, row));
        int y = STREET;
        uint lot = 0;
        while (y + LEAST_LOT - 1 < far) {
            int yEnd = lotEnd(y, far, mixed(hash, row * LOT_CHOICES * 8 + lot + 1));
            ulong own = mixed(hash, row * 97 + lot);
            if (row == 0 && lot == 0 && roll(vertex, SQUARE_SALT) < SQUARE_ODDS) {
                square(quarter, Span(0, xEnd), Span(0, yEnd), materials);
            } else if (isCourtyardLot(Span(x, xEnd), Span(y, yEnd), own)) {
                courtyardHouse(quarter, Span(x, xEnd), Span(y, yEnd), materials);
            } else {
                house(quarter, Span(x, xEnd), Span(y, yEnd), own, materials);
            }
            y = yEnd + 2;
            lot += 1;
        }
        x = xEnd + 2;
        row += 1;
    }
}

void towns(Turtle face, ref const Risen risen, ref const Materials materials) {
    ulong hash = face.probeHash(SitePart.face);
    if (roll(hash, TOWN_SALT) < TOWN_ODDS && isValleyFloor(reliefsOf(face))) {
        foreach (corner; cornersOf(face)) {
            if (!isFootAt(corner, risen)) {
                ulong vertex = corner.probeHash(SitePart.vertex);
                town(upright(corner), vertex ^ hash, vertex, materials);
            }
        }
    }
}

void monuSteps(const(Api)* api, Site site, ref const Risen risen, ref const Moon moon) {
    Turtle face = Turtle(api, site);
    auroras(face, MONU_SKY, *moon.materials);
    towns(face, risen, *moon.materials);
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    foreach (index, corner; corners) {
        if (isLeadingEdge(corners, cast(uint) index) && !isFootAt(corner, risen)) {
            ulong line = shiftedLevel(corner, -RAVINE_EDGES).probeHash(SitePart.line);
            Turtle next = corners[(index + 1) % FACE_CORNERS];
            if (roll(line, RAVINE_SALT) < RAVINE_ODDS && !(higherOf(reliefCellsAt(corner), reliefCellsAt(next)) < TOWN_FLAT_CELLS)) {
                ravineUp(corner, next, line);
            }
            if (roll(corner.probeHash(SitePart.edge), ARCH_SALT) < ARCH_ODDS) {
                arch(corner);
            }
        }
    }
}

enum ulong VENT_SALT = 0x5645_4E54;
enum ulong VENT_TALL_SALT = 0x5654_414C;
enum ulong VENT_LIVE_SALT = 0x564C_4956;
enum double VENT_ODDS = 0.3;
enum double LIVE_VENT_ODDS = 0.5;
enum int LEAST_VENT = 2;
enum uint VENT_CHOICES = 6;
enum int CALDERA_FROM = 6;
enum double CALDERA_THROAT = 3.5;
enum double VENT_SLOPE = 1.5;
enum double VENT_THROAT = 1.5;
enum ulong BLOOM_SALT = 0x424C_4F4D;
enum double BLOOM_ODDS = 0.15;

void vent(Turtle corner, int low, ref const Materials materials) {
    ulong hash = corner.probeHash(SitePart.vertex);
    Turtle quarter = upright(corner);
    int far = quarter.column().high;
    int base = cast(int) ceil(reliefCellsAt(corner));
    int tall = LEAST_VENT + cast(int)(mixed(hash, VENT_TALL_SALT) % VENT_CHOICES);
    bool live = roll(hash, VENT_LIVE_SALT) < LIVE_VENT_ODDS;
    double throat = VENT_THROAT;
    if (tall >= CALDERA_FROM) {
        throat = CALDERA_THROAT;
    }
    foreach (x; 0 .. far + 1) {
        foreach (y; 0 .. far + 1) {
            double across = sqrt((x + 0.5) * (x + 0.5) + (y + 0.5) * (y + 0.5));
            int top = base + cast(int) floor(tall - across / VENT_SLOPE);
            if (top >= base) {
                quarter.fill(materials.sulfurCrust, boxOf(Span(x, x), Span(y, y), Span(low, top)));
                if (across < throat && live) {
                    quarter.paint(materials.ventFire, boxOf(Span(x, x), Span(y, y), Span(top - 1, top)));
                } else if (across < throat) {
                    quarter.paint(Material.none, boxOf(Span(x, x), Span(y, y), Span(top - 1, top)));
                } else if (roll(mixed(hash, cast(ulong)(x * (far + 1) + y)), BLOOM_SALT) < BLOOM_ODDS) {
                    quarter.fill(materials.ventBloom, boxOf(Span(x, x), Span(y, y), Span(top + 1, top + 1)));
                }
            }
        }
    }
}

void toxicVents(const(Api)* api, Site site, ref const Risen risen, ref const Moon moon) {
    Turtle face = Turtle(api, site);
    Lows reliefs = reliefsOf(face);
    int low = cast(int) floor(reliefs.lowest) - FOOTING;
    if (isDry(reliefs)) {
        foreach (corner; cornersOf(face)) {
            if (!isFootAt(corner, risen) && roll(corner.probeHash(SitePart.vertex), VENT_SALT) < VENT_ODDS) {
                vent(corner, low, *moon.materials);
            }
        }
    }
}

immutable double[STORY] BEAD = [2, 1, 0, 0, 1];
enum double SHELL = 1.5;
enum uint FLIGHT_TREADS = STORY - 1;
enum int FLIGHT_FROM = 1;
enum Span FLIGHT_LANE = Span(2, 3);
enum uint QUARTER_WEDGES = TURN_TREADS / 4;
enum double FINIAL = 2.5;
enum int FINIAL_TALL = 3;
enum uint ROOM_KINDS = 4;
enum int TOWER_CROWN = FINIAL_TALL + 2;
enum int MOST_TOWER_TOP = SHEET_BASE + ALTITUDE_STEP * (ALTITUDES - 1) + cast(int) SHEET_SWELL + 1;

Rhythm onStory(int floorLevel, int within) {
    return Rhythm(STORY, (floorLevel + within) % STORY, 1);
}

void furnishStory(Turtle quarter, ulong spot, int level, ref const Materials materials) {
    Box stand = boxOf(Span(1, 1), Span(1, 1), Span(level + 1, level + 1));
    Box over = boxOf(Span(1, 1), Span(1, 1), Span(level + 2, level + 2));
    uint kind = cast(uint)(mixed(spot, cast(ulong) level) % ROOM_KINDS);
    if (kind == 0) {
        quarter.paint(materials.soil, stand);
        quarter.paint(materials.crops.items[mixed(spot, cast(ulong) level + 1) % materials.crops.count], over);
    } else if (kind == 1) {
        quarter.paint(materials.lightShop.items[mixed(spot, cast(ulong) level + 1) % materials.lightShop.count], stand);
    } else if (kind == 2) {
        quarter.paint(materials.furniture, stand);
        quarter.paint(materials.lamp, over);
    }
}

void tower(Turtle quarter, ulong spot, int low, int floorLevel, int stories, ref const Materials materials) {
    Span column = Span(0, quarter.column().high);
    double widest = column.high - 1;
    double core = widest - BEAD[0] - SHELL;
    int roof = floorLevel + stories * STORY;
    Span rise = Span(floorLevel, roof - 1);
    Rows footing = discRows(column, 0, 0, widest - BEAD[0]);
    quarter.fillRows(materials.towerStone, footing, Span(low, floorLevel));
    foreach (within; 0 .. STORY) {
        Rows hollow = discRows(column, 0, 0, widest - BEAD[within] - SHELL);
        Rows wall = ringRows(column, widest - BEAD[within] - SHELL, widest - BEAD[within]);
        quarter.paintRows(Material.none, hollow, rise, onStory(floorLevel, cast(int) within));
        quarter.paintRows(materials.towerStone, wall, rise, onStory(floorLevel, cast(int) within));
    }
    Rows room = discRows(column, 0, 0, core);
    quarter.paintRows(materials.towerStone, room, Span(floorLevel, roof), onStory(floorLevel, 0));
    foreach (tread; 0 .. FLIGHT_TREADS) {
        Box step = boxOf(Span(FLIGHT_FROM + tread, FLIGHT_FROM + tread), FLIGHT_LANE, rise);
        quarter.paint(materials.towerStone, step, onStory(floorLevel, cast(int) tread + 1));
        quarter.paint(Material.none, boxOf(Span(FLIGHT_FROM + tread, FLIGHT_FROM + tread), FLIGHT_LANE, Span(floorLevel + STORY, roof)), onStory(floorLevel, 0));
    }
    Rows[TURN_TREADS] skin = wedgeRows(column, widest - SHELL, widest);
    foreach (wedge; QUARTER_WEDGES / 2 - 1 .. QUARTER_WEDGES / 2 + 1) {
        quarter.paintRows(materials.pane, skin[wedge], Span(floorLevel + STORY, roof - 1), onStory(floorLevel, STORY / 2));
    }
    Rows[TURN_TREADS] sill = wedgeRows(column, core, widest);
    foreach (wedge; QUARTER_WEDGES / 2 - 1 .. QUARTER_WEDGES / 2 + 1) {
        quarter.paintRows(Material.none, sill[wedge], Span(floorLevel + 1, floorLevel + DOOR_HEIGHT));
    }
    foreach (story; 0 .. stories) {
        furnishStory(quarter, spot, floorLevel + story * STORY, materials);
    }
    Rows parapet = ringRows(column, widest - BEAD[0] - SHELL, widest - BEAD[0]);
    quarter.paintRows(materials.towerStone, parapet, Span(roof, roof + 1));
    Rows finial = discRows(column, 0, 0, FINIAL);
    quarter.paintRows(materials.towerStone, finial, Span(roof + 1, roof + FINIAL_TALL));
    quarter.paint(materials.lamp, boxOf(Span(0, 0), Span(0, 0), Span(roof + FINIAL_TALL + 1, roof + FINIAL_TALL + 1)));
    quarter.paint(materials.kickFrame, boxOf(Span(0, 0), Span(0, 0), Span(roof + FINIAL_TALL + 2, roof + FINIAL_TALL + 2)));
}

void ochreHeights(const(Api)* api, Site site, ref const Risen risen, ref const Moon moon) {
    Turtle face = Turtle(api, site);
    auroras(face, OCHRE_SKY, *moon.materials);
    ulong hash = face.probeHash(SitePart.face);
    Lows reliefs = reliefsOf(face);
    int low = cast(int) floor(reliefs.lowest) - FOOTING;
    foreach (corner; cornersOf(face)) {
        clouds(corner, hash, *moon.materials);
        ulong vertex = corner.probeHash(SitePart.vertex);
        if (!isFootAt(corner, risen) && !isTowerAt(vertex) && roll(vertex, HAZE_SALT) < HAZE_ODDS) {
            hazeBank(corner, vertex, vertex ^ hash, *moon.materials);
        }
    }
    foreach (corner; cornersOf(face)) {
        ulong vertex = corner.probeHash(SitePart.vertex);
        if (!isFootAt(corner, risen) && isTowerAt(vertex)) {
            int floorLevel = cast(int) ceil(higherOf(reliefCellsAt(corner), 0.0));
            int stories = lowerOf(LEAST_STORIES + cast(int)(mixed(vertex, TOWER_TALL_SALT) % STORY_CHOICES), (MOST_TOWER_TOP - TOWER_CROWN - floorLevel) / STORY);
            if (stories >= LEAST_STORIES) {
                tower(upright(corner), vertex ^ hash, low, floorLevel, stories, *moon.materials);
            }
        }
    }
}
