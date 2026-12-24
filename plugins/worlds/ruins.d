module plugins.worlds.ruins;

import core.stdc.math : cos, cosh, fabs, sin, sqrt;
import contract.binding : List, bound;
import contract.content : Content;
import contract.material : Material;
import contract.site : SitePart, Span, Spot;
import plugins.lattice.boulders : canonOf;
import plugins.lattice.decks : Foot, Grid, spaceOf;
import plugins.lattice.room : QUARTERS;
import plugins.turtle.lorentz : pointAt;
import plugins.turtle.turtle : Found, PI, Turtle, backOf, between, boxOf, clamped, hashed, isPainter, lowerOf, signedKleinOf, unitOf;
import plugins.turtle.vectors : Vec, dot, noiseAt, normalized, rejected;
import plugins.worlds.temples : WAYS, Way, anchorAt, wayOf;
import plugins.worlds.tuning : Pass, Worlds;

enum ulong RUIN_SALT = 0x5255_494E;
enum ulong FORM_SALT = 0x5255_464D;
enum ulong STONE_SALT = 0x5255_5354;
enum ulong LEAN_SALT = 0x5255_4C4E;
enum ulong TOP_SALT = 0x5255_5450;
enum ulong WORN_SALT = 0x5255_574E;
enum ulong RUBBLE_SALT = 0x5255_5242;
enum ulong COLUMN_SALT = 0x5255_434C;
enum ulong COLUMN_HEIGHT_SALT = 0x5255_4348;
enum size_t MOST_RUIN_STONES = 8;
enum double LEAST_OVER = -2;
enum double MOST_OVER = 8;
enum double RUIN_REACH = 9;
enum double RUIN_HIGH = 9;
enum double FOOTING = 4;
enum double APRON = 1.2;
enum double TIED = 1e-6;
enum double TOP_SCALE = 3;
enum double TOP_ROUGHNESS = 0.9;
enum double LEAN = 0.65;
enum double WORN_SCALE = 1.4;
enum double WORN_FROM = 0.66;
enum double RUBBLE_SCALE = 1.7;
enum double RUBBLE_FROM = 0.5;
enum double RUBBLE_HIGH = 4;
enum double MOST_RUBBLE = 2;
enum double PLINTH_HALF = 1.3;
enum double PLINTH_HIGH = 1;
enum double SHARD_RADIUS = 1.3;
enum double SHARD_HIGH = 3.5;
enum double DOOR_HALF = 1.4;
enum double DOOR_HIGH = 4;
enum double HALL_ACROSS = 7;
enum double HALL_ALONG = 5.4;
enum double HALL_WALL = 1.7;
enum double HALL_LEAST = 0.6;
enum double HALL_MOST = 7.5;
enum double HALL_PLINTH = -3.6;
enum double WINDOW_AT = 4;
enum double WINDOW_HALF = 0.8;
enum double WINDOW_LOW = 2;
enum double WINDOW_HIGH = 4.5;
enum double TOWER_RADIUS = 5.8;
enum double TOWER_WALL = 1.8;
enum double TOWER_LEAST = 1;
enum double TOWER_MOST = 8.8;
enum double LEDGE_LOW = 4.6;
enum double LEDGE_HIGH = 5.6;
enum double LEDGE_INNER = 2.6;
enum uint COLUMNS = 8;
enum double RING_RADIUS = 6;
enum double RING_FLOOR = 7.8;
enum double SHAFT_RADIUS = 1.1;
enum double SHAFT_HIGH = 5.4;
enum double CAPITAL_RADIUS = 1.7;
enum double CAPITAL_HIGH = 6.4;
enum double BEAM_HALF = 1;
enum double BEAM_HIGH = 7.8;
enum double STANDING_ODDS = 0.6;
enum double LEAST_STUMP = 0.8;
enum double MOST_STUMP = 3.5;
enum double FALLEN_FROM = 0.3;
enum double FALLEN_TO = 0.75;

struct RuinStone {
    Material stone;
    Material worn;
}

struct RuinMaterials {
    List!(RuinStone, MOST_RUIN_STONES) stones;
    Material plinth;
    Material crystal;
    double odds;
}

RuinMaterials ruinsOf(const(Content)* content) {
    return content.bound!RuinMaterials("worlds:ruins");
}

enum Form : ubyte {
    hall,
    tower,
    ring,
}

enum uint FORMS = Form.max + 1;

enum Part : ubyte {
    outside,
    footing,
    stone,
    worn,
    plinth,
    crystal,
}

struct Column {
    Vec at;
    double top;
}

struct Ruin {
    Form form;
    RuinStone stone;
    ulong seed;
    Vec lean;
    Column[COLUMNS] columns;
}

struct Stand {
    Foot foot;
    Vec across;
    Vec along;
    double floor = 0;
    double cell = 0;

    Vec inRuin(double[4] point) const {
        double height = foot.heightAt(point);
        double scale = cosh(floor) / (cosh(height) * cell);
        Vec at = spaceOf(point);
        return Vec(across.dot(at) * scale, along.dot(at) * scale, (height - floor) / cell);
    }
}

double overRock(Turtle vertex) {
    return vertex.openPen().height() + vertex.probeBottom() * vertex.edgeCells();
}

bool isByTemple(Turtle vertex, ref const Worlds worlds) {
    bool taken = anchorAt(vertex, worlds).found == Found.some;
    uint index = 0;
    while (!taken && index < WAYS) {
        taken = anchorAt(wayOf(vertex, cast(Way) index).forward(1), worlds).found == Found.some;
        index += 1;
    }
    return taken;
}

bool isRuinVertex(Turtle vertex, ref const Worlds worlds) {
    if (!(vertex.probeBottom() < double.infinity) || !(unitOf(vertex.probeHash(SitePart.vertex), RUIN_SALT) < worlds.ruins.odds)) {
        return false;
    } else {
        double over = overRock(vertex);
        return over >= LEAST_OVER && over <= MOST_OVER && !isByTemple(vertex, worlds);
    }
}

Ruin ruinOf(ulong vertex, ref const RuinMaterials materials) {
    Ruin ruin;
    ruin.seed = vertex;
    ruin.form = cast(Form) lowerOf(cast(uint)(unitOf(vertex, FORM_SALT) * FORMS), FORMS - 1);
    ruin.stone = materials.stones.items[lowerOf(cast(uint)(unitOf(vertex, STONE_SALT) * materials.stones.count), materials.stones.count - 1)];
    double lean = 2 * PI * unitOf(vertex, LEAN_SALT);
    ruin.lean = Vec(cos(lean), sin(lean));
    foreach (index, ref column; ruin.columns) {
        double turn = 2 * PI * (index + 0.5) / COLUMNS;
        column.at = Vec(RING_RADIUS * cos(turn), RING_RADIUS * sin(turn));
        if (unitOf(hashed(vertex, index), COLUMN_SALT) < STANDING_ODDS) {
            column.top = CAPITAL_HIGH;
        } else {
            column.top = between(hashed(vertex, index), COLUMN_HEIGHT_SALT, LEAST_STUMP, MOST_STUMP);
        }
    }
    return ruin;
}

Stand standOf(Turtle chunk, double cell, double edge) {
    Stand stand;
    stand.foot = Foot.of(chunk.openPen());
    stand.cell = cell;
    stand.floor = -chunk.probeBottom() * edge;
    double[16] canon = canonOf(chunk);
    Vec[3] ways;
    uint upright = 0;
    foreach (index, ref way; ways) {
        way = Vec(canon[4 * index], canon[4 * index + 1], canon[4 * index + 2]);
        if (fabs(way.dot(stand.foot.up)) > fabs(ways[upright].dot(stand.foot.up)) + TIED) {
            upright = cast(uint) index;
        }
    }
    uint first = 0;
    if (upright == 0) {
        first = 1;
    }
    uint second = 3 - upright - first;
    stand.across = ways[first].rejected(stand.foot.up).normalized;
    stand.along = ways[second].rejected(stand.foot.up).rejected(stand.across).normalized;
    return stand;
}

double awayFrom(Vec at, Vec middle) {
    double x = at.x - middle.x;
    double y = at.y - middle.y;
    return sqrt(x * x + y * y);
}

double keptShare(ref const Ruin ruin, Vec at, double reach) {
    double leaning = (ruin.lean.x * at.x + ruin.lean.y * at.y) / reach;
    double rough = noiseAt(hashed(ruin.seed, TOP_SALT), Vec(at.x, at.y), TOP_SCALE) - 0.5;
    return clamped(0.5 + LEAN * leaning + TOP_ROUGHNESS * rough, 0.0, 1.0);
}

double rubbleAt(ref const Ruin ruin, Vec at, double reach) {
    double rough = noiseAt(hashed(ruin.seed, RUBBLE_SALT), Vec(at.x, at.y), RUBBLE_SCALE) - RUBBLE_FROM;
    return clamped(RUBBLE_HIGH * rough * (1 - keptShare(ruin, at, reach)), 0.0, MOST_RUBBLE);
}

bool isDoorAt(Vec at) {
    return at.y > 0 && fabs(at.x) < DOOR_HALF && at.z < DOOR_HIGH;
}

bool isInHall(Vec at, double margin) {
    return fabs(at.x) < HALL_ACROSS + margin && fabs(at.y) < HALL_ALONG + margin;
}

bool isWindowAt(Vec at) {
    return fabs(fabs(at.x) - WINDOW_AT) < WINDOW_HALF && at.z >= WINDOW_LOW && at.z < WINDOW_HIGH;
}

bool isHallWall(ref const Ruin ruin, Vec at) {
    return isInHall(at, 0) && !isInHall(at, -HALL_WALL) && !isDoorAt(at) && !isWindowAt(at) && at.z < HALL_LEAST + (HALL_MOST - HALL_LEAST) * keptShare(ruin, at, HALL_ACROSS);
}

bool isTowerWall(ref const Ruin ruin, Vec at) {
    double away = awayFrom(at, Vec.init);
    double top = TOWER_LEAST + (TOWER_MOST - TOWER_LEAST) * keptShare(ruin, at, TOWER_RADIUS);
    if (away >= TOWER_RADIUS || at.z >= top) {
        return false;
    } else if (away >= TOWER_RADIUS - TOWER_WALL) {
        return !isDoorAt(at);
    } else {
        return away >= LEDGE_INNER && at.z >= LEDGE_LOW && at.z < LEDGE_HIGH;
    }
}

bool isStanding(ref const Column column) {
    return column.top >= CAPITAL_HIGH;
}

double shareAlong(Vec at, ref const Column from, ref const Column to) {
    double x = to.at.x - from.at.x;
    double y = to.at.y - from.at.y;
    return ((at.x - from.at.x) * x + (at.y - from.at.y) * y) / (x * x + y * y);
}

bool isBetween(Vec at, ref const Column from, ref const Column to) {
    double share = shareAlong(at, from, to);
    double height = 0;
    double least = 0;
    double most = 1;
    if (isStanding(from) && isStanding(to)) {
        return share >= least && share <= most && at.z >= CAPITAL_HIGH && at.z < BEAM_HIGH && awayFromLine(at, from, to, share) < BEAM_HALF;
    } else if (!isStanding(from)) {
        height = at.z - SHAFT_RADIUS;
        double aside = awayFromLine(at, from, to, share);
        return share >= FALLEN_FROM && share <= FALLEN_TO && aside * aside + height * height < SHAFT_RADIUS * SHAFT_RADIUS;
    } else {
        return false;
    }
}

double awayFromLine(Vec at, ref const Column from, ref const Column to, double share) {
    return awayFrom(at, Vec(from.at.x + share * (to.at.x - from.at.x), from.at.y + share * (to.at.y - from.at.y)));
}

bool isRingStone(ref const Ruin ruin, Vec at) {
    bool stone = false;
    foreach (index, ref column; ruin.columns) {
        double away = awayFrom(at, column.at);
        stone = stone || (away < SHAFT_RADIUS && at.z < column.top) || (isStanding(column) && away < CAPITAL_RADIUS && at.z >= SHAFT_HIGH && at.z < CAPITAL_HIGH) || isBetween(at, column, ruin.columns[(index + 1) % COLUMNS]);
    }
    return stone;
}

double reachOf(Form form) {
    final switch (form) {
        case Form.hall:
            return HALL_ACROSS;
        case Form.tower:
            return TOWER_RADIUS;
        case Form.ring:
            return RING_FLOOR;
    }
}

Vec middleOf(Form form) {
    final switch (form) {
        case Form.hall:
            return Vec(HALL_PLINTH, 0);
        case Form.tower:
        case Form.ring:
            return Vec.init;
    }
}

bool isFloored(Form form, Vec at) {
    final switch (form) {
        case Form.hall:
            return isInHall(at, APRON);
        case Form.tower:
            return awayFrom(at, Vec.init) < TOWER_RADIUS + APRON;
        case Form.ring:
            return awayFrom(at, Vec.init) < RING_FLOOR;
    }
}

bool isBuilt(ref const Ruin ruin, Vec at) {
    final switch (ruin.form) {
        case Form.hall:
            return isHallWall(ruin, at);
        case Form.tower:
            return isTowerWall(ruin, at);
        case Form.ring:
            return isRingStone(ruin, at);
    }
}

Part stoneAt(ref const Ruin ruin, Vec at) {
    if (noiseAt(hashed(ruin.seed, WORN_SALT), at, WORN_SCALE) > WORN_FROM) {
        return Part.worn;
    } else {
        return Part.stone;
    }
}

Part partAt(ref const Ruin ruin, Vec at) {
    Vec middle = middleOf(ruin.form);
    double away = awayFrom(at, middle);
    if (!isFloored(ruin.form, at) || at.z < -FOOTING || at.z >= RUIN_HIGH) {
        return Part.outside;
    } else if (at.z < 0) {
        return Part.footing;
    } else if (at.z < PLINTH_HIGH && fabs(at.x - middle.x) < PLINTH_HALF && fabs(at.y - middle.y) < PLINTH_HALF) {
        return Part.plinth;
    } else if (at.z >= PLINTH_HIGH && away < SHARD_RADIUS * (1 - (at.z - PLINTH_HIGH) / SHARD_HIGH)) {
        return Part.crystal;
    } else if (isBuilt(ruin, at) || (away > 2 * PLINTH_HALF && at.z < rubbleAt(ruin, at, reachOf(ruin.form)))) {
        return stoneAt(ruin, at);
    } else {
        return Part.outside;
    }
}

Part laidIn(Part part, Pass pass) {
    final switch (pass) {
        case Pass.paint:
            return part;
        case Pass.lamps:
            if (part == Part.crystal) {
                return part;
            } else {
                return Part.outside;
            }
    }
}

Material materialOf(ref const Ruin ruin, Part part, ref const RuinMaterials materials) {
    final switch (part) {
        case Part.outside:
            return Material.none;
        case Part.footing:
        case Part.stone:
            return ruin.stone.stone;
        case Part.worn:
            return ruin.stone.worn;
        case Part.plinth:
            return materials.plinth;
        case Part.crystal:
            return materials.crystal;
    }
}

void layRun(Turtle chunk, ref const Ruin ruin, Part part, Span x, int y, int z, Pass pass, ref const RuinMaterials materials) {
    Material material = materialOf(ruin, part, materials);
    final switch (pass) {
        case Pass.paint:
            final switch (part) {
                case Part.outside:
                    break;
                case Part.stone:
                case Part.worn:
                    chunk.fill(material, boxOf(x, Span(y, y), Span(z, z)));
                    break;
                case Part.footing:
                case Part.plinth:
                case Part.crystal:
                    chunk.paint(material, boxOf(x, Span(y, y), Span(z, z)));
                    break;
            }
            break;
        case Pass.lamps:
            if (part == Part.crystal) {
                chunk.emit(material, boxOf(x, Span(y, y), Span(z, z)));
            }
            break;
    }
}

void layOctant(Turtle chunk, ref const Ruin ruin, Pass pass, ref const RuinMaterials materials) {
    Grid grid = Grid.of(chunk);
    Stand stand = standOf(chunk, grid.room.cell, grid.room.edge);
    int across = grid.room.across;
    foreach (z; 0 .. across) {
        foreach (y; 0 .. across) {
            Part open = Part.outside;
            int first = 0;
            foreach (x; 0 .. across + 1) {
                Part part = Part.outside;
                if (x < across) {
                    part = laidIn(partAt(ruin, stand.inRuin(grid.centreOf(x, y, z))), pass);
                }
                if (part != open) {
                    layRun(chunk, ruin, open, Span(first, x - 1), y, z, pass, materials);
                    open = part;
                    first = x;
                }
            }
        }
    }
}

void ruins(Turtle start, Pass pass, ref const Worlds worlds) {
    ulong edge = start.probeHash(SitePart.edge);
    Turtle[2] ends = [start, backOf(start)];
    foreach (end; ends) {
        if (isRuinVertex(end, worlds)) {
            Ruin ruin = ruinOf(end.probeHash(SitePart.vertex), worlds.ruins);
            Turtle chunk = end;
            foreach (quarter; 0 .. QUARTERS) {
                if (isPainter(chunk, edge)) {
                    layOctant(chunk, ruin, pass, worlds.ruins);
                }
                chunk = chunk.rollRight();
            }
        }
    }
}

bool isInRuin(Turtle vertex, ref const Worlds worlds) {
    if (!isRuinVertex(vertex, worlds)) {
        return false;
    } else {
        Grid grid = Grid.of(vertex);
        Stand stand = standOf(vertex, grid.room.cell, grid.room.edge);
        Spot spot = vertex.probeSpot();
        Vec at = stand.inRuin(pointAt(signedKleinOf(vertex, spot.x), signedKleinOf(vertex, spot.y), signedKleinOf(vertex, spot.z)));
        return awayFrom(at, Vec.init) < RUIN_REACH && at.z >= -1 && at.z < RUIN_HIGH;
    }
}
