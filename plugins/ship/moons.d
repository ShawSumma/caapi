module plugins.ship.moons;

import core.stdc.math : atan2, ceil, floor, round, sin, sqrt;
import contract.api : Api;
import contract.grounds : Risen;
import contract.material : Material;
import contract.site : Box, Rhythm, Site, SitePart, Span;
import plugins.ship.arches : arches, isArchGrove;
import plugins.ship.auroras : MONU_SKIES, OCHRE_SKIES, auroras;
import plugins.ship.clouds : clouds;
import plugins.ship.materials : Materials;
import plugins.ship.towns : towns;
import plugins.turtle.turtle : FACE_CORNERS, PI, Rows, TURN_TREADS, Turtle, at, between, boxOf, centered, cornersOf, discRows, higherOf, lowerOf, mixed, probeFoot, ringRows, roll, upright, wedgeRows;

enum int FOOTING = 6;
enum ulong TOWER_SALT = 0x544F_5752;
enum ulong TOWER_TALL_SALT = 0x5354_4F52;
enum double TOWER_ODDS = 0.05;
enum int TOWER_STORY = 5;
enum int LEAST_STORIES = 5;
enum uint STORY_CHOICES = 5;
enum int DOOR_HEIGHT = 3;
enum int MOST_QUARTER = 32;

struct Moon {
    const(Materials)* materials;
}

struct Lows {
    double lowest;
    double highest;
}

bool isFootAt(Turtle corner, ref const Risen risen) {
    return risen.hasRisen && probeFoot(corner, risen);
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
                made.clear(x, y);
            }
        }
        return made;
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
                    quarter.fill(material, boxOf(Span(start, x - 1), at(y), at(z)));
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

enum ulong TEMPLE_SALT = 0x5445_4D50;
enum ulong HOLE_SALT = 0x484F_4C45;
enum double TEMPLE_ODDS = 0.1;
enum int TEMPLE_BASE = 32;
enum uint ALTITUDES = 4;
enum int ALTITUDE_STEP = 3;
enum double MOST_LOBE = 0.35;
enum uint MOST_HOLES = 3;
enum double LEAST_HOLE = 1.5;
enum double HOLE_SPREAD = 2.5;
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

void holes(ref Heights heights, ulong hash) {
    int far = heights.far;
    uint count = cast(uint)(mixed(hash, HOLE_SALT) % (MOST_HOLES + 1));
    foreach (hole; 0 .. count) {
        double radius = between(hash, HOLE_SALT + 2 + hole, LEAST_HOLE, LEAST_HOLE + HOLE_SPREAD);
        double centerX = between(hash, HOLE_SALT + 5 + hole, radius + 1, far - radius);
        double centerY = between(hash, HOLE_SALT + 8 + hole, radius + 1, far - radius);
        foreach (x; 0 .. far + 1) {
            foreach (y; 0 .. far + 1) {
                if ((x + 0.5 - centerX) * (x + 0.5 - centerX) + (y + 0.5 - centerY) * (y + 0.5 - centerY) < radius * radius) {
                    heights.clear(x, y);
                }
            }
        }
    }
}

void cloudTemple(Turtle quarter, ulong vertex, ref const Materials materials) {
    Span column = Span(0, quarter.column().high);
    int base = altitudeOf(vertex, TEMPLE_SALT, TEMPLE_BASE);
    double widest = column.high - 0.5;
    int floorLevel = base + CLOUD_THICK;
    Rows inside = discRows(column, 0, 0, widest - RIM_THICK);
    quarter.paintRows(Material.none, inside, Span(floorLevel, floorLevel + TEMPLE_TALL));
    Rows bowl = discRows(column, 0, 0, widest);
    quarter.fillRows(materials.cloud, bowl, Span(base, floorLevel - 1));
    Rows rim = ringRows(column, widest - RIM_THICK, widest);
    quarter.fillRows(materials.cloud, rim, Span(floorLevel, floorLevel + TEMPLE_TALL));
    Rows step = discRows(column, 0, 0, STYLOBATE);
    Rows platform = discRows(column, 0, 0, STYLOBATE - 1);
    quarter.paintRows(materials.templeStone, step, at(floorLevel));
    quarter.paintRows(materials.templeStone, platform, at(floorLevel + 1));
    Rows[TURN_TREADS] columns = wedgeRows(column, COLONNADE, COLONNADE + COLUMN_THICK);
    int shaft = floorLevel + 2;
    foreach (wedge; 0 .. QUARTER_WEDGES / 2) {
        quarter.paintRows(materials.templeStone, columns[2 * wedge], Span(shaft, shaft + COLUMN_TALL - 1));
    }
    Rows beam = ringRows(column, COLONNADE - 0.5, COLONNADE + COLUMN_THICK + 0.5);
    quarter.paintRows(materials.templeStone, beam, at(shaft + COLUMN_TALL));
    foreach (tier; 0 .. ROOF_TIERS) {
        Rows roof = discRows(column, 0, 0, COLONNADE + COLUMN_THICK + 0.5 - tier * ROOF_STEP);
        quarter.paintRows(materials.templeStone, roof, at(shaft + COLUMN_TALL + 1 + tier));
    }
    quarter.paint(materials.templeStone, boxOf(at(0), at(0), at(shaft)));
    quarter.paint(materials.templeFlame, boxOf(at(0), at(0), at(shaft + 1)));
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
    quarter.paintRows(materials.ringIce, ring, at(base));
}

void aloft(Turtle corner, ref const Materials materials) {
    ulong vertex = corner.probeHash(SitePart.vertex);
    if (isTowerAt(vertex)) {
        iceRing(upright(corner), vertex, materials);
    } else if (roll(vertex, TEMPLE_SALT) < TEMPLE_ODDS) {
        cloudTemple(upright(corner), vertex, materials);
    }
}

enum ulong RAVINE_SALT = 0x5241_5649;
enum ulong ARCH_SALT = 0x4152_4348;
enum uint MOST_WAVES = 3;
enum int RAVINE_EDGES = 1;
enum int RAVINE_SWING = 2;
enum int LEAST_RAVINE_WIDTH = 1;
enum uint RAVINE_WIDTH_CHOICES = 3;
enum double RAVINE_ODDS = 0.6;
enum double ARCH_ODDS = 0.25;
enum int ARCH_TALL = 4;
enum int ARCH_HALF = 2;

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
    return cast(int) round(sign * swing * sin(PI * waves * (along + 0.5) / length));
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
    corner.replace(Material.none, boxOf(centered(ARCH_HALF), Span(1, ARCH_TALL), Span(length / 3, 2 * length / 3)));
}

enum double TOWN_FLAT_CELLS = 2;

bool isValleyFloor(Lows reliefs) {
    return !(reliefs.lowest < 0) && reliefs.highest < TOWN_FLAT_CELLS;
}

void monuSteps(const(Api)* api, Site site, ref const Risen risen, ref const Moon moon) {
    Turtle face = Turtle(api, site);
    auroras(face, MONU_SKIES[], *moon.materials);
    if (isValleyFloor(reliefsOf(face))) {
        towns(face, risen, *moon.materials);
    }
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
                quarter.fill(materials.sulfurCrust, boxOf(at(x), at(y), Span(low, top)));
                if (across < throat && live) {
                    quarter.paint(materials.ventFire, boxOf(at(x), at(y), Span(top - 1, top)));
                } else if (across < throat) {
                    quarter.paint(Material.none, boxOf(at(x), at(y), Span(top - 1, top)));
                } else if (roll(mixed(hash, cast(ulong)(x * (far + 1) + y)), BLOOM_SALT) < BLOOM_ODDS) {
                    quarter.fill(materials.ventBloom, boxOf(at(x), at(y), at(top + 1)));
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

immutable double[TOWER_STORY] BEAD = [2, 1, 0, 0, 1];
enum double SHELL = 1.5;
enum uint FLIGHT_TREADS = TOWER_STORY - 1;
enum int FLIGHT_FROM = 1;
enum Span FLIGHT_LANE = Span(2, 3);
enum uint QUARTER_WEDGES = TURN_TREADS / 4;
enum double FINIAL = 2.5;
enum int FINIAL_TALL = 3;
enum uint ROOM_KINDS = 4;
enum int TOWER_CROWN = FINIAL_TALL + 2;
enum int MOST_TOWER_TOP = 58;

Rhythm onStory(int floorLevel, int within) {
    return Rhythm(TOWER_STORY, (floorLevel + within) % TOWER_STORY, 1);
}

void furnishStory(Turtle quarter, ulong spot, int level, ref const Materials materials) {
    Box stand = boxOf(at(1), at(1), at(level + 1));
    Box over = boxOf(at(1), at(1), at(level + 2));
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
    int roof = floorLevel + stories * TOWER_STORY;
    Span rise = Span(floorLevel, roof - 1);
    Rows footing = discRows(column, 0, 0, widest - BEAD[0]);
    quarter.fillRows(materials.towerStone, footing, Span(low, floorLevel));
    foreach (within; 0 .. TOWER_STORY) {
        Rows hollow = discRows(column, 0, 0, widest - BEAD[within] - SHELL);
        Rows wall = ringRows(column, widest - BEAD[within] - SHELL, widest - BEAD[within]);
        quarter.paintRows(Material.none, hollow, rise, onStory(floorLevel, cast(int) within));
        quarter.paintRows(materials.towerStone, wall, rise, onStory(floorLevel, cast(int) within));
    }
    Rows room = discRows(column, 0, 0, core);
    quarter.paintRows(materials.towerStone, room, Span(floorLevel, roof), onStory(floorLevel, 0));
    foreach (tread; 0 .. FLIGHT_TREADS) {
        Box step = boxOf(at(FLIGHT_FROM + tread), FLIGHT_LANE, rise);
        quarter.paint(materials.towerStone, step, onStory(floorLevel, cast(int) tread + 1));
        quarter.paint(Material.none, boxOf(at(FLIGHT_FROM + tread), FLIGHT_LANE, Span(floorLevel + TOWER_STORY, roof)), onStory(floorLevel, 0));
    }
    Rows[TURN_TREADS] skin = wedgeRows(column, widest - SHELL, widest);
    foreach (wedge; QUARTER_WEDGES / 2 - 1 .. QUARTER_WEDGES / 2 + 1) {
        quarter.paintRows(materials.pane, skin[wedge], Span(floorLevel + TOWER_STORY, roof - 1), onStory(floorLevel, TOWER_STORY / 2));
    }
    Rows[TURN_TREADS] sill = wedgeRows(column, core, widest);
    foreach (wedge; QUARTER_WEDGES / 2 - 1 .. QUARTER_WEDGES / 2 + 1) {
        quarter.paintRows(Material.none, sill[wedge], Span(floorLevel + 1, floorLevel + DOOR_HEIGHT));
    }
    foreach (story; 0 .. stories) {
        furnishStory(quarter, spot, floorLevel + story * TOWER_STORY, materials);
    }
    Rows clear = discRows(column, 0, 0, widest);
    quarter.paintRows(Material.none, clear, Span(roof + 1, roof + TOWER_CROWN + DOOR_HEIGHT));
    Rows parapet = ringRows(column, widest - BEAD[0] - SHELL, widest - BEAD[0]);
    quarter.paintRows(materials.towerStone, parapet, Span(roof, roof + 1));
    Rows finial = discRows(column, 0, 0, FINIAL);
    quarter.paintRows(materials.towerStone, finial, Span(roof + 1, roof + FINIAL_TALL));
    quarter.paint(materials.lamp, boxOf(at(0), at(0), at(roof + FINIAL_TALL + 1)));
    quarter.paint(materials.roofChest, boxOf(at(0), at(0), at(roof + FINIAL_TALL + 2)));
}

void ochreHeights(const(Api)* api, Site site, ref const Risen risen, ref const Moon moon) {
    Turtle face = Turtle(api, site);
    auroras(face, OCHRE_SKIES[], *moon.materials);
    clouds(face, moon.materials.cloud);
    ulong hash = face.probeHash(SitePart.face);
    Lows reliefs = reliefsOf(face);
    int low = cast(int) floor(reliefs.lowest) - FOOTING;
    foreach (corner; cornersOf(face)) {
        aloft(corner, *moon.materials);
        ulong vertex = corner.probeHash(SitePart.vertex);
        if (!isFootAt(corner, risen) && !isTowerAt(vertex) && roll(vertex, HAZE_SALT) < HAZE_ODDS) {
            hazeBank(corner, vertex, vertex ^ hash, *moon.materials);
        }
        if (corner.probeOwns(SitePart.vertex) && corner.probeRelief() > 0 && !isFootAt(corner, risen) && !isTowerAt(vertex) && isArchGrove(corner)) {
            arches(corner, moon.materials.arch);
        }
    }
    foreach (corner; cornersOf(face)) {
        ulong vertex = corner.probeHash(SitePart.vertex);
        if (!isFootAt(corner, risen) && isTowerAt(vertex)) {
            int floorLevel = cast(int) ceil(higherOf(reliefCellsAt(corner), 0.0));
            int stories = lowerOf(LEAST_STORIES + cast(int)(mixed(vertex, TOWER_TALL_SALT) % STORY_CHOICES), (MOST_TOWER_TOP - TOWER_CROWN - floorLevel) / TOWER_STORY);
            if (stories >= LEAST_STORIES) {
                tower(upright(corner), vertex ^ hash, low, floorLevel, stories, *moon.materials);
            }
        }
    }
}
