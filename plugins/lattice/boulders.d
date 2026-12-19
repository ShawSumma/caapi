module plugins.lattice.boulders;

import core.stdc.math : asinh, atanh, cbrt, cos, cosh, fabs, floor, pow, sin, sinh, sqrt;
import core.stdc.stdlib : calloc, free, malloc;
import plugins.api.api : Box, Material, Pen, SitePart, Span;
import plugins.lattice.crust : heightOf, undersideAt;
import plugins.lattice.lattice : HANG_CLEAR, Place, Region, Rule, Sides, Stair, Woven, axisOf, besideEach, isHung, isKept, isSamePlace, lieIn, materials, placeWith, strutOf, tuning, wovenOf;
import plugins.pharmacology.branching : AXES, Body, BodyCell, Flesh, Frame, Tissue, bodyOf, eachCell, frameOf, generatedOf, isLevelTied, placeSeedOf, placedOf, planOf, tipsAtFirst;
import plugins.turtle.turtle : Axis, Drawing, Found, Lie, PI, Turtle, between, boxOf, hashed, isWellVertex, unitOf;

enum ulong BOULDER_SALT = 0x424F554C;
enum ulong CLUSTER_SALT = 0x434C5553;
enum ulong BOULDER_SIZE_SALT = 0x424F5553;
enum ulong BOULDER_LUMP_SALT = 0x424F554C4D;
enum ulong BOULDER_MIDDLE_SALT = 0x424F554D;
enum ulong BOULDER_SHORT_SALT = 0x424F5548;
enum ulong BOULDER_NOISE_SALT = 0x424F554E;
immutable ulong[3] BOULDER_DRIFT_SALTS = [0x424F4431, 0x424F4432, 0x424F4433];
immutable ulong[4] BOULDER_TURN_SALTS = [0x424F5431, 0x424F5432, 0x424F5433, 0x424F5434];
enum ulong CRATER_COUNT_SALT = 0x43524343;
enum ulong CRATER_SALT = 0x43524154;
enum ulong CRATER_SIZE_SALT = 0x4352535A;
immutable ulong[2] CRATER_WAY_SALTS = [0x43525731, 0x43525732];
enum ulong GROWTH_SALT = 0x47524F57;
enum ulong GROWTH_PATCH_SALT = 0x47525054;
enum ulong MANYHEAD_SALT = 0x4D414E59;
enum ulong MANYHEAD_ROOT_SALT = 0x4D4E5254;
enum uint MANYHEAD_TRIES = 12;
enum int MANYHEAD_WANDER = 2;
enum uint LEAST_MANYHEAD_TIPS = 4;
enum double MOST_MANYHEAD_TIE = 0.9;
enum double GROWTH_WAVES = 1.2;
enum uint QUARTERS = 4;
enum uint WAYS = 6;
enum size_t MOST_CELLS_ACROSS = ubyte.max;
enum double SLOPE_STEP = 1e-4;
enum double MOST_TIED_SHARE = 0.999;
enum double BOULDER_MARGIN_CELLS = 1;
enum double LEAST_BOULDER_SHARE = 0.45;
enum double LEAST_CLUSTER_SHARE = 0.85;
enum double BOULDER_SIZE_SKEW = 1.5;
enum double LEAST_MIDDLE_AXIS = 0.6;
enum double LEAST_SHORT_AXIS = 0.7;
enum double LEAST_LUMPS = 0.2;
enum double MOST_LUMPS = 0.4;
enum uint LUMP_OCTAVES = 3;
enum double LUMP_WAVES = 0.7;
enum double LUMP_GAIN = 0.45;
enum double LUMP_LACUNARITY = 2;
enum double LUMP_BOUND = 1 + LUMP_GAIN + LUMP_GAIN * LUMP_GAIN;
static assert(LUMP_OCTAVES == 3);
enum uint MOST_CRATERS = 5;
enum double LEAST_CRATER = 0.3;
enum double MOST_CRATER = 0.7;
enum double CRATER_RISE = 0.3;
enum ulong DUST_SALT = 0x44555354;
enum ulong DUST_DEPTH_SALT = 0x44555344;
enum double LEAST_DUST_CELLS = 1.5;
enum double MOST_DUST_CELLS = 3.5;
enum double CRATER_DUST_CELLS = 1.5;
enum double REPOSE_DEGREES = 40;
enum double BOWL_CELLS = 1.5;
enum double NORMAL_STEP_CELLS = 0.5;
enum int DUST_REACH = 5;
static assert(DUST_REACH >= MOST_DUST_CELLS + CRATER_DUST_CELLS);
immutable double[4] SPACELIKE = [1, 1, 1, -1];
immutable uint[WAYS] WAY_AXES = [0, 0, 1, 1, 2, 2];
immutable double[WAYS] WAY_SIGNS = [1, -1, 1, -1, 1, -1];

enum Bouldered : ubyte {
    none,
    alone,
    clustered,
}

enum Want : ubyte {
    rock,
    lamps,
}

enum Stone : ubyte {
    open,
    bare,
    dusted,
}

struct Room {
    double[MOST_CELLS_ACROSS] centres;
    double[MOST_CELLS_ACROSS] slopes;
    int across;
    double reach;
    double cell;
    double edge;
}

struct Crater {
    double[3] centre;
    double radius;
}

struct Boulder {
    double[16] place;
    double[3] axes;
    double reach;
    double lumps;
    double wave;
    ulong seed;
    Crater[MOST_CRATERS] craters;
    uint craterCount;
    Found growth;
    Found manyhead;
    ulong patchSeed;
    double patchWave;
    Material dust;
    double dustCells;
}

struct Dusting {
    double[4] ground;
    double[3] up;
    double repose;
    double step;
    double bowl;
}

struct Rooting {
    Found found;
    int[3] signs;
    Frame frame;
    Body body;
}

struct Reaching {
    Turtle chunk;
    Drawing pen;
    double[4] ground;
    int[3] signs;
    uint up;
    int rise;
    double[3] top;
}

struct Rising {
    uint axis;
    int sign;
    double runnerUp = 0;
}

struct Solid {
    Stone* cells;
    int across;

    static Solid of(ref const Boulder boulder, ref const Room room, ref const double[16] toBoulder) {
        Solid solid = Solid(null, room.across);
        solid.cells = cast(Stone*) malloc(cast(size_t) room.across * room.across * room.across * Stone.sizeof);
        double coshReach = cosh(boulder.reach);
        foreach (z; 0 .. room.across) {
            foreach (y; 0 .. room.across) {
                foreach (x; 0 .. room.across) {
                    if (isCellInside(boulder, toBoulder, coshReach, room.centres[x], room.centres[y], room.centres[z])) {
                        solid.cells[solid.indexOf([x, y, z])] = Stone.bare;
                    } else {
                        solid.cells[solid.indexOf([x, y, z])] = Stone.open;
                    }
                }
            }
        }
        return solid;
    }

    bool isInRoom(int[3] cell) const {
        return cell[0] >= 0 && cell[0] < across && cell[1] >= 0 && cell[1] < across && cell[2] >= 0 && cell[2] < across;
    }

    size_t indexOf(int[3] cell) const {
        return (cast(size_t) cell[2] * across + cell[1]) * across + cell[0];
    }

    bool isRock(int[3] cell) const {
        return cells[indexOf(cell)] != Stone.open;
    }

    Stone at(int[3] cell) const {
        return cells[indexOf(cell)];
    }

    void release() {
        free(cells);
    }
}

struct Placed {
    Found found;
    Boulder boulder;
    Room room;
}

struct Octant {
    Turtle chunk;
    int x;
    int y;
    int z;
}

double[16] product(ref const double[16] first, ref const double[16] second) {
    double[16] made = 0;
    foreach (column; 0 .. 4) {
        foreach (row; 0 .. 4) {
            double sum = 0;
            foreach (inner; 0 .. 4) {
                sum += first[inner * 4 + row] * second[column * 4 + inner];
            }
            made[column * 4 + row] = sum;
        }
    }
    return made;
}

double[16] inverted(ref const double[16] motion) {
    double[16] made = 0;
    foreach (column; 0 .. 4) {
        foreach (row; 0 .. 4) {
            made[column * 4 + row] = SPACELIKE[row] * SPACELIKE[column] * motion[row * 4 + column];
        }
    }
    return made;
}

double[4] applied(ref const double[16] motion, double[4] point) {
    double[4] made = 0;
    foreach (row; 0 .. 4) {
        foreach (inner; 0 .. 4) {
            made[row] += motion[inner * 4 + row] * point[inner];
        }
    }
    return made;
}

double minkowski(double[4] first, double[4] second) {
    return first[0] * second[0] + first[1] * second[1] + first[2] * second[2] - first[3] * second[3];
}

double[16] boostTo(double[4] point) {
    double[16] made = 0;
    foreach (column; 0 .. 3) {
        foreach (row; 0 .. 3) {
            made[column * 4 + row] = point[row] * point[column] / (1 + point[3]);
        }
        made[column * 4 + column] += 1;
        made[column * 4 + 3] = point[column];
        made[3 * 4 + column] = point[column];
    }
    made[15] = point[3];
    return made;
}

double[16] boostAlong(double[3] drift) {
    double length = sqrt(drift[0] * drift[0] + drift[1] * drift[1] + drift[2] * drift[2]);
    double[4] point = [0, 0, 0, 1];
    if (length > 0) {
        double stretch = sinh(length) / length;
        point = [drift[0] * stretch, drift[1] * stretch, drift[2] * stretch, cosh(length)];
    }
    return boostTo(point);
}

double[3] sphereAt(ulong seed, ulong heightSalt, ulong turnSalt) {
    double height = 2 * unitOf(seed, heightSalt) - 1;
    double turn = 2 * PI * unitOf(seed, turnSalt);
    double across = sqrt(1 - height * height);
    return [across * cos(turn), across * sin(turn), height];
}

double[16] turnOf(ulong seed) {
    double[3] first = sphereAt(seed, BOULDER_TURN_SALTS[0], BOULDER_TURN_SALTS[1]);
    double[3] guess = sphereAt(seed, BOULDER_TURN_SALTS[2], BOULDER_TURN_SALTS[3]);
    double along = guess[0] * first[0] + guess[1] * first[1] + guess[2] * first[2];
    double[3] second = [guess[0] - along * first[0], guess[1] - along * first[1], guess[2] - along * first[2]];
    double length = sqrt(second[0] * second[0] + second[1] * second[1] + second[2] * second[2]);
    second = [second[0] / length, second[1] / length, second[2] / length];
    double[3] third = [first[1] * second[2] - first[2] * second[1], first[2] * second[0] - first[0] * second[2], first[0] * second[1] - first[1] * second[0]];
    double[16] made = 0;
    foreach (row; 0 .. 3) {
        made[row] = first[row];
        made[4 + row] = second[row];
        made[8 + row] = third[row];
    }
    made[15] = 1;
    return made;
}

Turtle[WAYS] waysOf(Turtle chunk) {
    return [chunk.right(), chunk.left(), chunk.pitchUp(), chunk.pitchDown(), chunk, chunk.pitchUp().pitchUp()];
}

uint leastWay(ref const ulong[WAYS] hashes, uint skipped, uint alsoSkipped) {
    uint least = WAYS;
    foreach (way; 0 .. WAYS) {
        if (WAY_AXES[way] != skipped && WAY_AXES[way] != alsoSkipped && (least == WAYS || hashes[way] < hashes[least])) {
            least = way;
        }
    }
    return least;
}

double[16] canonOf(Turtle chunk) {
    ulong[WAYS] hashes;
    foreach (index, way; waysOf(chunk)) {
        hashes[index] = way.probeHash(SitePart.edge);
    }
    uint first = leastWay(hashes, 3, 3);
    uint second = leastWay(hashes, WAY_AXES[first], 3);
    uint third = leastWay(hashes, WAY_AXES[first], WAY_AXES[second]);
    uint[3] picked = [first, second, third];
    double[16] made = 0;
    foreach (column, way; picked) {
        made[column * 4 + WAY_AXES[way]] = WAY_SIGNS[way];
    }
    made[15] = 1;
    return made;
}

bool isClusterCentre(ulong vertex, Place place) {
    return unitOf(vertex, CLUSTER_SALT) < place.kind.clusterOdds * place.share;
}

bool hasCentreBeside(Turtle end, Place place, ref const Rule rule) {
    Found found = Found.none;
    void visit(Turtle next, ulong beside) {
        if (found == Found.none && unitOf(beside, CLUSTER_SALT) < place.kind.clusterOdds) {
            Place there = placeWith(next, beside, rule);
            if (isSamePlace(there, place) && isClusterCentre(beside, there)) {
                found = Found.some;
            }
        }
    }
    besideEach!visit(end);
    return found == Found.some;
}

Bouldered boulderingOf(Turtle end, ulong vertex, Place place, ref const Rule rule) {
    if (place.kind.clusterOdds > 0 && (isClusterCentre(vertex, place) || hasCentreBeside(end, place, rule))) {
        return Bouldered.clustered;
    } else if (unitOf(vertex, BOULDER_SALT) < place.kind.boulderOdds * place.share) {
        return Bouldered.alone;
    } else {
        return Bouldered.none;
    }
}

double sizeOf(ulong vertex, Bouldered held) {
    if (held == Bouldered.clustered) {
        return between(vertex, BOULDER_SIZE_SALT, LEAST_CLUSTER_SHARE, 1);
    } else {
        return pow(LEAST_BOULDER_SHARE, 1 - pow(unitOf(vertex, BOULDER_SIZE_SALT), BOULDER_SIZE_SKEW));
    }
}

Room roomOf(Turtle chunk) {
    Room room;
    room.across = chunk.edgeCells() / 2;
    foreach (cell; 0 .. room.across) {
        room.centres[cell] = chunk.gridKlein(cell + 0.5);
        room.slopes[cell] = (chunk.gridKlein(cell + 0.5 + SLOPE_STEP) - chunk.gridKlein(cell + 0.5 - SLOPE_STEP)) / (2 * SLOPE_STEP);
    }
    room.edge = chunk.edgeLength();
    room.cell = room.edge / chunk.edgeCells();
    room.reach = atanh(chunk.gridKlein(room.across)) - BOULDER_MARGIN_CELLS * room.cell;
    return room;
}

Boulder boulderOf(ulong vertex, ref const Room room, Bouldered held, ref const Region kind) {
    Boulder boulder;
    boulder.seed = hashed(vertex, BOULDER_NOISE_SALT);
    double size = sizeOf(vertex, held);
    boulder.lumps = between(vertex, BOULDER_LUMP_SALT, LEAST_LUMPS, MOST_LUMPS);
    boulder.reach = size * room.reach;
    double longest = boulder.reach / (1 + boulder.lumps * LUMP_BOUND);
    double middle = longest * between(vertex, BOULDER_MIDDLE_SALT, LEAST_MIDDLE_AXIS, 1);
    double shortest = middle * between(vertex, BOULDER_SHORT_SALT, LEAST_SHORT_AXIS, 1);
    boulder.axes = [longest, middle, shortest];
    double mean = cbrt(longest * middle * shortest);
    boulder.wave = LUMP_WAVES / mean;
    double[3] way = sphereAt(vertex, BOULDER_DRIFT_SALTS[0], BOULDER_DRIFT_SALTS[1]);
    double drift = (room.reach - boulder.reach) * cbrt(unitOf(vertex, BOULDER_DRIFT_SALTS[2]));
    double[16] moved = boostAlong([way[0] * drift, way[1] * drift, way[2] * drift]);
    double[16] turned = turnOf(vertex);
    boulder.place = product(moved, turned);
    boulder.craterCount = cast(uint)(unitOf(vertex, CRATER_COUNT_SALT) * (MOST_CRATERS + 1));
    if (boulder.craterCount > MOST_CRATERS) {
        boulder.craterCount = MOST_CRATERS;
    }
    foreach (index; 0 .. boulder.craterCount) {
        ulong seed = hashed(vertex, CRATER_SALT + index);
        double[3] toward = sphereAt(seed, CRATER_WAY_SALTS[0], CRATER_WAY_SALTS[1]);
        double radius = mean * LEAST_CRATER * pow(MOST_CRATER / LEAST_CRATER, unitOf(seed, CRATER_SIZE_SALT));
        double surface = 1 / shapeOf(boulder, toward);
        double[3] onSurface = [toward[0] * surface, toward[1] * surface, toward[2] * surface];
        surface *= 1 + boulder.lumps * lumpsAt(boulder, onSurface);
        double beyond = surface + CRATER_RISE * radius;
        boulder.craters[index] = Crater([toward[0] * beyond, toward[1] * beyond, toward[2] * beyond], radius);
    }
    if (isGrownVertex(vertex, kind)) {
        boulder.growth = Found.some;
    }
    if (isManyheadVertex(vertex, kind)) {
        boulder.manyhead = Found.some;
    }
    boulder.patchSeed = hashed(vertex, GROWTH_PATCH_SALT);
    boulder.patchWave = GROWTH_WAVES / mean;
    boulder.dust = dustOf(vertex);
    boulder.dustCells = between(vertex, DUST_DEPTH_SALT, LEAST_DUST_CELLS, MOST_DUST_CELLS);
    return boulder;
}

Material dustOf(ulong vertex) {
    uint count = materials.dusts.count;
    uint index = cast(uint)(unitOf(vertex, DUST_SALT) * count);
    if (index > count - 1) {
        index = count - 1;
    }
    return materials.dusts.items[index];
}

double shapeOf(ref const Boulder boulder, double[3] at) {
    double x = at[0] / boulder.axes[0];
    double y = at[1] / boulder.axes[1];
    double z = at[2] / boulder.axes[2];
    return sqrt(x * x + y * y + z * z);
}

double smooth(double share) {
    return share * share * (3 - 2 * share);
}

double cornerValue(ulong seed, double x, double y, double z) {
    ulong mixed = hashed(hashed(seed, cast(ulong) cast(long) x), cast(ulong) cast(long) y);
    return 2 * unitOf(mixed, cast(ulong) cast(long) z) - 1;
}

double valueAt(ulong seed, double x, double y, double z) {
    double lowX = floor(x);
    double lowY = floor(y);
    double lowZ = floor(z);
    double sx = smooth(x - lowX);
    double sy = smooth(y - lowY);
    double sz = smooth(z - lowZ);
    double[2] planes;
    foreach (step; 0 .. 2) {
        double front = cornerValue(seed, lowX, lowY, lowZ + step) * (1 - sx) + cornerValue(seed, lowX + 1, lowY, lowZ + step) * sx;
        double back = cornerValue(seed, lowX, lowY + 1, lowZ + step) * (1 - sx) + cornerValue(seed, lowX + 1, lowY + 1, lowZ + step) * sx;
        planes[step] = front * (1 - sy) + back * sy;
    }
    return planes[0] * (1 - sz) + planes[1] * sz;
}

double lumpsAt(ref const Boulder boulder, double[3] at) {
    double total = 0;
    double amplitude = 1;
    double wave = boulder.wave;
    foreach (octave; 0 .. LUMP_OCTAVES) {
        total += amplitude * valueAt(hashed(boulder.seed, octave), at[0] * wave, at[1] * wave, at[2] * wave);
        amplitude *= LUMP_GAIN;
        wave *= LUMP_LACUNARITY;
    }
    return total;
}

bool isInCrater(ref const Boulder boulder, double[3] at) {
    uint index = 0;
    while (index < boulder.craterCount && !isInSphere(boulder.craters[index], at)) {
        index += 1;
    }
    return index < boulder.craterCount;
}

bool isInSphere(ref const Crater crater, double[3] at) {
    double x = at[0] - crater.centre[0];
    double y = at[1] - crater.centre[1];
    double z = at[2] - crater.centre[2];
    return x * x + y * y + z * z < crater.radius * crater.radius;
}

bool isInside(ref const Boulder boulder, double[3] at) {
    double shape = shapeOf(boulder, at);
    return shape < 1 + boulder.lumps * LUMP_BOUND && shape < 1 + boulder.lumps * lumpsAt(boulder, at) && !isInCrater(boulder, at);
}

double[16] boulderFrom(Turtle chunk, ref const Boulder boulder) {
    double[16] canon = canonOf(chunk);
    double[16] fromCanon = inverted(canon);
    double[16] fromBoulder = inverted(boulder.place);
    return product(fromBoulder, fromCanon);
}

double[4] pointAt(double x, double y, double z) {
    double scale = 1 / sqrt(1 - x * x - y * y - z * z);
    return [x * scale, y * scale, z * scale, scale];
}

double[3] tangentOf(double[4] point) {
    double spread = sqrt(point[0] * point[0] + point[1] * point[1] + point[2] * point[2]);
    double factor = 1;
    if (spread > 0) {
        factor = asinh(spread) / spread;
    }
    return [point[0] * factor, point[1] * factor, point[2] * factor];
}

bool isCellInside(ref const Boulder boulder, ref const double[16] toBoulder, double coshReach, double x, double y, double z) {
    double[4] point = applied(toBoulder, pointAt(x, y, z));
    if (!(point[3] < coshReach)) {
        return false;
    } else {
        return isInside(boulder, tangentOf(point));
    }
}

double[4] groundIn(Turtle chunk) {
    Drawing pen = chunk.openPen();
    double[16] fromPen = inverted(pen.pen.frame);
    return applied(fromPen, pen.pen.ground);
}

double kleinOf(ref const Room room, int cell) {
    if (cell < 0) {
        return -room.centres[-1 - cell];
    } else {
        return room.centres[cell];
    }
}

double slopeOf(ref const Room room, int cell) {
    if (cell < 0) {
        return room.slopes[-1 - cell];
    } else {
        return room.slopes[cell];
    }
}

double[4] cellPointOf(ref const Room room, int[3] cell) {
    return pointAt(kleinOf(room, cell[0]), kleinOf(room, cell[1]), kleinOf(room, cell[2]));
}

Rising risingAt(ref const Room room, double[4] ground, int[3] cell) {
    double[3] centre = [kleinOf(room, cell[0]), kleinOf(room, cell[1]), kleinOf(room, cell[2])];
    double[4] point = pointAt(centre[0], centre[1], centre[2]);
    double along = minkowski(ground, point);
    Rising rising = Rising(0, 1);
    double steepest = 0;
    double second = 0;
    foreach (axis; 0 .. 3) {
        double kleinRate = (ground[axis] + along * point[axis] - centre[axis] * (ground[3] + along * point[3])) / point[3];
        double change = kleinRate / slopeOf(room, cell[axis]);
        if (axis == 0 || fabs(change) > steepest) {
            second = steepest;
            steepest = fabs(change);
            rising.axis = axis;
            if (change > 0) {
                rising.sign = 1;
            } else {
                rising.sign = -1;
            }
        } else if (fabs(change) > second) {
            second = fabs(change);
        }
    }
    rising.runnerUp = second / steepest;
    return rising;
}

double patchAt(ref const Boulder boulder, ref const double[16] toBoulder, ref const Room room, int[3] cell) {
    double[3] at = tangentOf(applied(toBoulder, pointAt(room.centres[cell[0]], room.centres[cell[1]], room.centres[cell[2]])));
    return valueAt(boulder.patchSeed, at[0] * boulder.patchWave, at[1] * boulder.patchWave, at[2] * boulder.patchWave);
}

double[3] normalized(double[3] way) {
    double length = sqrt(way[0] * way[0] + way[1] * way[1] + way[2] * way[2]);
    return [way[0] / length, way[1] / length, way[2] / length];
}

Dusting dustingOf(Turtle chunk, ref const Room room, ref const double[16] toBoulder) {
    double[4] ground = groundIn(chunk);
    double[4] lifted = applied(toBoulder, ground);
    return Dusting(ground, normalized([lifted[0], lifted[1], lifted[2]]), cos(REPOSE_DEGREES * PI / 180), NORMAL_STEP_CELLS * room.cell, BOWL_CELLS * room.cell);
}

double fieldAt(ref const Boulder boulder, double[3] at) {
    return shapeOf(boulder, at) - (1 + boulder.lumps * lumpsAt(boulder, at));
}

bool isNearSphere(ref const Crater crater, double[3] at, double reach) {
    double x = at[0] - crater.centre[0];
    double y = at[1] - crater.centre[1];
    double z = at[2] - crater.centre[2];
    double radius = crater.radius + reach;
    return x * x + y * y + z * z < radius * radius;
}

uint bowlAt(ref const Boulder boulder, double[3] at, double reach) {
    uint index = 0;
    while (index < boulder.craterCount && !isNearSphere(boulder.craters[index], at, reach)) {
        index += 1;
    }
    return index;
}

double[3] normalAt(ref const Boulder boulder, double[3] at, double step, uint bowl) {
    double[3] made = 0;
    if (bowl < boulder.craterCount) {
        foreach (axis; 0 .. 3) {
            made[axis] = boulder.craters[bowl].centre[axis] - at[axis];
        }
    } else {
        foreach (axis; 0 .. 3) {
            double[3] ahead = at;
            double[3] behind = at;
            ahead[axis] += step;
            behind[axis] -= step;
            made[axis] = fieldAt(boulder, ahead) - fieldAt(boulder, behind);
        }
    }
    return normalized(made);
}

double dustCellsAt(ref const Boulder boulder, ref const Dusting dusting, double[3] at) {
    uint bowl = bowlAt(boulder, at, dusting.bowl);
    double[3] normal = normalAt(boulder, at, dusting.step, bowl);
    double facing = normal[0] * dusting.up[0] + normal[1] * dusting.up[1] + normal[2] * dusting.up[2];
    double deep = boulder.dustCells;
    if (bowl < boulder.craterCount) {
        deep += CRATER_DUST_CELLS;
    }
    if (!(facing > dusting.repose)) {
        return 0;
    } else {
        return deep * (facing - dusting.repose) / (1 - dusting.repose);
    }
}

bool isRockAt(ref const Solid solid, ref const Boulder boulder, ref const Room room, ref const double[16] toBoulder, int[3] cell) {
    if (solid.isInRoom(cell)) {
        return solid.isRock(cell);
    } else if (isInBlock(room, cell)) {
        return isRockIn(boulder, toBoulder, room, cell);
    } else {
        return false;
    }
}

bool isDustAt(ref const Solid solid, ref const Boulder boulder, ref const Room room, ref const double[16] toBoulder, ref const Dusting dusting, int[3] cell) {
    Rising rising = risingAt(room, dusting.ground, cell);
    int[3] at = cell;
    int depth = 0;
    Found open = Found.none;
    while (open == Found.none && depth < DUST_REACH) {
        at[rising.axis] += rising.sign;
        if (isRockAt(solid, boulder, room, toBoulder, at)) {
            depth += 1;
        } else {
            open = Found.some;
        }
    }
    if (open == Found.none) {
        return false;
    } else {
        int[3] top = at;
        top[rising.axis] -= rising.sign;
        return depth < dustCellsAt(boulder, dusting, tangentOf(applied(toBoulder, cellPointOf(room, top))));
    }
}

void dustOver(ref Solid solid, Turtle chunk, ref const Boulder boulder, ref const Room room, ref const double[16] toBoulder) {
    Dusting dusting = dustingOf(chunk, room, toBoulder);
    foreach (z; 0 .. room.across) {
        foreach (y; 0 .. room.across) {
            foreach (x; 0 .. room.across) {
                if (solid.isRock([x, y, z]) && isDustAt(solid, boulder, room, toBoulder, dusting, [x, y, z])) {
                    solid.cells[solid.indexOf([x, y, z])] = Stone.dusted;
                }
            }
        }
    }
}

bool isBareTopAt(ref const Boulder boulder, ref const Room room, ref const double[16] toBoulder, ref const Solid solid, double[4] ground, int[3] cell) {
    if (!solid.isInRoom(cell) || solid.isRock(cell)) {
        return false;
    } else {
        Rising rising = risingAt(room, ground, cell);
        int[3] below = cell;
        below[rising.axis] -= rising.sign;
        return rising.runnerUp < MOST_TIED_SHARE && solid.isInRoom(below) && solid.isRock(below) && patchAt(boulder, toBoulder, room, cell) > 1 - 2 * tuning.growthCover;
    }
}

bool isGrowthAt(ref const Boulder boulder, ref const Room room, ref const double[16] toBoulder, ref const Solid solid, double[4] ground, int[3] cell) {
    if (!isBareTopAt(boulder, room, toBoulder, solid, ground, cell)) {
        return false;
    } else {
        Rising rising = risingAt(room, ground, cell);
        int[3] above = cell;
        above[rising.axis] += rising.sign;
        return solid.isInRoom(above) && !solid.isRock(above) && !isBareTopAt(boulder, room, toBoulder, solid, ground, above);
    }
}

void eachRun(alias isFilled, alias lay)(ref const Room room) {
    foreach (z; 0 .. room.across) {
        foreach (y; 0 .. room.across) {
            Found open = Found.none;
            int first = 0;
            foreach (x; 0 .. room.across + 1) {
                bool inside = x < room.across && isFilled(x, y, z);
                if (inside && open == Found.none) {
                    open = Found.some;
                    first = x;
                } else if (!inside && open == Found.some) {
                    open = Found.none;
                    lay(boxOf(Span(first, x - 1), Span(y, y), Span(z, z)));
                }
            }
        }
    }
}

void eachGrowth(alias lay)(Turtle chunk, ref const Boulder boulder, ref const Room room, ref const double[16] toBoulder, ref const Solid solid) {
    if (boulder.growth == Found.some) {
        double[4] ground = groundIn(chunk);
        bool isGrown(int x, int y, int z) {
            return isGrowthAt(boulder, room, toBoulder, solid, ground, [x, y, z]);
        }
        eachRun!(isGrown, lay)(room);
    }
}

bool isAfloat(Turtle chunk, ref const Boulder boulder, ref const Room room, ref const Rule rule) {
    Drawing vertex = chunk.openPen();
    double[16] canon = canonOf(chunk);
    double[16] inCanon = product(canon, boulder.place);
    double[16] placed = product(vertex.pen.frame, inCanon);
    double[4] middle = [placed[12], placed[13], placed[14], placed[15]];
    double[4] ground = vertex.pen.ground;
    double rise = minkowski(ground, middle);
    double sunk = asinh(rise);
    double level = cosh(sunk);
    double height = sunk + rule.drop * room.edge;
    double[4] top = 0;
    foreach (axis; 0 .. 4) {
        top[axis] = cosh(boulder.reach) * middle[axis] + sinh(boulder.reach) * (ground[axis] + rise * middle[axis]) / level;
    }
    Pen above = vertex.pen;
    above.frame = boostTo(top);
    double crust = Drawing(chunk.api, above).crust();
    double clear = HANG_CLEAR * room.cell;
    return height + boulder.reach + crust * room.edge + clear <= 0 && height - boulder.reach + rule.abyss * room.edge - clear >= 0;
}

bool isStairWay(Turtle way, ref const Rule rule) {
    Woven woven = wovenOf(way, rule);
    return woven.found == Found.some && isKept(way, woven) && axisOf(way) == Axis.z && strutOf(way, *woven.weave, rule, Axis.z, way.edgeCells()).stair == Stair.spiral && isHung(way, lieIn(way, rule), rule.abyss);
}

bool hasStairAt(Turtle chunk, ref const Rule rule) {
    Turtle[WAYS] ways = waysOf(chunk);
    uint index = 0;
    while (index < WAYS && !isStairWay(ways[index], rule)) {
        index += 1;
    }
    return index < WAYS;
}

Placed placedAt(Turtle end, ref const Rule rule) {
    ulong vertex = end.probeHash(SitePart.vertex);
    return placedOf(end, vertex, placeWith(end, vertex, rule), rule);
}

Placed placedOf(Turtle end, ulong vertex, Place place, ref const Rule rule) {
    Bouldered held = boulderingOf(end, vertex, place, rule);
    if (held == Bouldered.none || isWellVertex(end) || hasStairAt(end, rule)) {
        return Placed.init;
    } else {
        Room room = roomOf(end);
        Boulder boulder = boulderOf(vertex, room, held, *place.kind);
        if (isAfloat(end, boulder, room, rule)) {
            return Placed(Found.some, boulder, room);
        } else {
            return Placed.init;
        }
    }
}

bool isPainter(Turtle chunk, ulong edge) {
    return edge < chunk.right().probeHash(SitePart.edge) && edge < chunk.pitchUp().probeHash(SitePart.edge);
}

void paintChunk(Turtle chunk, ref const Boulder boulder, ref const Room room) {
    double[16] toBoulder = boulderFrom(chunk, boulder);
    Solid solid = Solid.of(boulder, room, toBoulder);
    dustOver(solid, chunk, boulder, room, toBoulder);
    bool isBare(int x, int y, int z) {
        return solid.at([x, y, z]) == Stone.bare;
    }
    bool isDusted(int x, int y, int z) {
        return solid.at([x, y, z]) == Stone.dusted;
    }
    void layRock(Box box) {
        chunk.fill(materials.boulder, box);
    }
    void layDust(Box box) {
        chunk.fill(boulder.dust, box);
    }
    void layGrowth(Box box) {
        chunk.fill(materials.growth, box);
    }
    void layManyhead(Flesh flesh, Box box) {
        final switch (flesh) {
            case Flesh.none:
                break;
            case Flesh.stalk:
                chunk.fill(materials.manyhead, box);
                break;
            case Flesh.bud:
                chunk.fill(materials.manyheadBud, box);
                break;
        }
    }
    eachRun!(isBare, layRock)(room);
    eachRun!(isDusted, layDust)(room);
    eachGrowth!layGrowth(chunk, boulder, room, toBoulder, solid);
    Rooting rooting = rootingOf(chunk, boulder, room, toBoulder);
    eachManyhead!layManyhead(rooting, room);
    solid.release();
}

void emitChunk(Turtle chunk, ref const Boulder boulder, ref const Room room) {
    double[16] toBoulder = boulderFrom(chunk, boulder);
    Solid solid = Solid.of(boulder, room, toBoulder);
    void emitGrowth(Box box) {
        chunk.emit(materials.growth, box);
    }
    void emitBud(Flesh flesh, Box box) {
        if (flesh == Flesh.bud) {
            chunk.emit(materials.manyheadBud, box);
        }
    }
    eachGrowth!emitGrowth(chunk, boulder, room, toBoulder, solid);
    Rooting rooting = rootingOf(chunk, boulder, room, toBoulder);
    eachManyhead!emitBud(rooting, room);
    solid.release();
}

double[4] topOf(ref const Boulder boulder, ref const double[16] toBoulder, double[4] ground) {
    double[16] fromBoulder = inverted(toBoulder);
    double[4] centre = applied(fromBoulder, [0, 0, 0, 1]);
    double along = minkowski(ground, centre);
    double[4] tangent = 0;
    foreach (axis; 0 .. 4) {
        tangent[axis] = ground[axis] + along * centre[axis];
    }
    double size = sqrt(minkowski(tangent, tangent));
    double[4] top = 0;
    foreach (axis; 0 .. 4) {
        top[axis] = cosh(boulder.reach) * centre[axis] + sinh(boulder.reach) * tangent[axis] / size;
    }
    return top;
}

int cellNear(ref const Room room, double klein) {
    int nearest = 0;
    foreach (cell; 0 .. room.across) {
        if (fabs(room.centres[cell] - klein) < fabs(room.centres[nearest] - klein)) {
            nearest = cell;
        }
    }
    return nearest;
}

int signOf(double value) {
    if (value < 0) {
        return -1;
    } else {
        return 1;
    }
}

int[3] reflected(int[3] signs, int[3] cell) {
    int[3] made = cell;
    foreach (axis; 0 .. 3) {
        if (signs[axis] < 0) {
            made[axis] = -1 - cell[axis];
        }
    }
    return made;
}

bool isInBlock(ref const Room room, int[3] cell) {
    return cell[0] >= -room.across && cell[0] < room.across && cell[1] >= -room.across && cell[1] < room.across && cell[2] >= -room.across && cell[2] < room.across;
}

bool isInOctant(ref const Room room, int[3] cell) {
    return cell[0] >= 0 && cell[0] < room.across && cell[1] >= 0 && cell[1] < room.across && cell[2] >= 0 && cell[2] < room.across;
}

bool isRockIn(ref const Boulder boulder, ref const double[16] toBoulder, ref const Room room, int[3] cell) {
    return isCellInside(boulder, toBoulder, cosh(boulder.reach), kleinOf(room, cell[0]), kleinOf(room, cell[1]), kleinOf(room, cell[2]));
}

Rooting rootingOf(Turtle chunk, ref const Boulder boulder, ref const Room room, ref const double[16] toBoulder) {
    Rooting made;
    if (boulder.manyhead == Found.some) {
        double[4] ground = groundIn(chunk);
        double[4] top = topOf(boulder, toBoulder, ground);
        int[3] signs = [signOf(top[0]), signOf(top[1]), signOf(top[2])];
        int[3] near = [cellNear(room, fabs(top[0] / top[3])), cellNear(room, fabs(top[1] / top[3])), cellNear(room, fabs(top[2] / top[3]))];
        Rising rising = risingAt(room, ground, reflected(signs, near));
        if (rising.runnerUp < MOST_MANYHEAD_TIE) {
            Drawing pen = chunk.openPen();
            Reaching reaching = Reaching(chunk, pen, ground, signs, rising.axis, rising.sign * signs[rising.axis], [fabs(top[0] / top[3]), fabs(top[1] / top[3]), fabs(top[2] / top[3])]);
            uint attempt = 0;
            while (made.found == Found.none && attempt < MANYHEAD_TRIES) {
                made = rootingTried(reaching, boulder, room, toBoulder, near, hashed(boulder.seed, MANYHEAD_ROOT_SALT + attempt));
                attempt += 1;
            }
        }
    }
    return made;
}

int besideNear(ref const Room room, int near, ulong seed) {
    int shifted = near - MANYHEAD_WANDER + cast(int)(seed % cast(ulong)(2 * MANYHEAD_WANDER + 1));
    if (shifted < 0) {
        return 0;
    } else if (shifted > room.across - 1) {
        return room.across - 1;
    } else {
        return shifted;
    }
}

Rooting rootingTried(ref const Reaching reaching, ref const Boulder boulder, ref const Room room, ref const double[16] toBoulder, int[3] near, ulong seed) {
    uint up = reaching.up;
    uint first = (up + 1) % AXES;
    uint second = (up + 2) % AXES;
    if (reaching.top[second] < reaching.top[first]) {
        first = (up + 2) % AXES;
        second = (up + 1) % AXES;
    }
    int[3] root;
    root[first] = besideNear(room, near[first], hashed(seed, 1));
    root[second] = besideNear(room, near[second], hashed(seed, 2));
    int along = room.across - 1;
    if (reaching.rise < 0) {
        along = 0;
    }
    root[up] = along;
    while (along >= 0 && along < room.across && !isRockIn(boulder, toBoulder, room, reflected(reaching.signs, root))) {
        along -= reaching.rise;
        root[up] = along;
    }
    root[up] = along + reaching.rise;
    if (along < 0 || along >= room.across || root[up] < 0 || root[up] >= room.across) {
        return Rooting.init;
    } else {
        Rising rising = risingAt(room, reaching.ground, reflected(reaching.signs, root));
        Frame frame = frameOf(root, up, reaching.rise);
        if (rising.axis != up || rising.sign * reaching.signs[up] != reaching.rise || !(rising.runnerUp < MOST_MANYHEAD_TIE) || isLevelTied(frame)) {
            return Rooting.init;
        } else {
            Body body = bodyOf(planOf(placeSeedOf(frame)));
            if (!(tipsAtFirst(body) < LEAST_MANYHEAD_TIPS) && isFitting(reaching, boulder, room, toBoulder, frame, body)) {
                return Rooting(Found.some, reaching.signs, frame, body);
            } else {
                return Rooting.init;
            }
        }
    }
}

bool isFitting(ref const Reaching reaching, ref const Boulder boulder, ref const Room room, ref const double[16] toBoulder, ref const Frame frame, ref const Body body) {
    Found clash = Found.none;
    void place(BodyCell cell) {
        int[3] at = placedOf(frame, cell.at);
        if (clash == Found.none && (!isInBlock(room, at) || (cell.tissue != Tissue.girth && isRockIn(boulder, toBoulder, room, reflected(reaching.signs, at))))) {
            clash = Found.some;
        }
    }
    eachCell!place(body);
    void open(BodyCell cell) {
        int[3] at = reflected(reaching.signs, placedOf(frame, cell.at));
        if (clash == Found.none && cell.tissue != Tissue.girth && !(heightOf(room, reaching.ground, at) < undersideAt(reaching.chunk, reaching.pen, room, at))) {
            clash = Found.some;
        }
    }
    if (clash == Found.none) {
        eachCell!open(body);
    }
    return clash == Found.none;
}

void eachManyhead(alias lay)(ref const Rooting rooting, ref const Room room) {
    if (rooting.found == Found.some) {
        int side = 2 * room.across;
        ubyte* claimed = cast(ubyte*) calloc(cast(size_t) side * side * side, 1);
        void visit(BodyCell cell) {
            int[3] at = placedOf(rooting.frame, cell.at);
            size_t index = (cast(size_t)(at[2] + room.across) * side + (at[1] + room.across)) * side + (at[0] + room.across);
            int[3] own = reflected(rooting.signs, at);
            if (claimed[index] == 0) {
                claimed[index] = 1;
                if (isInOctant(room, own)) {
                    lay(generatedOf(rooting.body, cell), boxOf(Span(own[0], own[0]), Span(own[1], own[1]), Span(own[2], own[2])));
                }
            }
        }
        eachCell!visit(rooting.body);
        free(claimed);
    }
}

Turtle backOf(Turtle start) {
    return start.forward(1).pitchUp().pitchUp();
}

bool isWanted(ulong vertex, ref const Region kind, Want want) {
    final switch (want) {
        case Want.rock:
            return kind.boulderOdds > 0 || kind.clusterOdds > 0;
        case Want.lamps:
            return (isGrownVertex(vertex, kind) || isManyheadVertex(vertex, kind)) && (kind.boulderOdds > 0 || kind.clusterOdds > 0);
    }
}

void eachPainted(alias work)(Turtle start, ref const Rule rule, ref const Sides sides, Want want) {
    ulong edge = start.probeHash(SitePart.edge);
    Turtle[2] ends = [start, backOf(start)];
    foreach (index, end; ends) {
        ulong vertex = end.probeHash(SitePart.vertex);
        if (isWanted(vertex, *sides.ends[index].kind, want)) {
            Placed placed = placedOf(end, vertex, sides.ends[index], rule);
            if (placed.found == Found.some) {
                Turtle chunk = end;
                foreach (quarter; 0 .. QUARTERS) {
                    if (isPainter(chunk, edge)) {
                        work(chunk, placed.boulder, placed.room);
                    }
                    chunk = chunk.rollRight();
                }
            }
        }
    }
}

bool isGrownVertex(ulong vertex, ref const Region kind) {
    return unitOf(vertex, GROWTH_SALT) < kind.growthOdds;
}

bool isManyheadVertex(ulong vertex, ref const Region kind) {
    return !isGrownVertex(vertex, kind) && unitOf(vertex, MANYHEAD_SALT) < kind.manyheadOdds;
}

void boulders(Turtle start, ref const Rule rule, ref const Sides sides) {
    eachPainted!paintChunk(start, rule, sides, Want.rock);
}

void boulderLamps(Turtle start, ref const Rule rule, ref const Sides sides) {
    eachPainted!emitChunk(start, rule, sides, Want.lamps);
}

bool isBoulderAt(Turtle end, ref const Rule rule) {
    return placedAt(end, rule).found == Found.some;
}

Octant octantOf(Turtle start, int x, int y, int z) {
    int across = start.edgeCells() / 2;
    Turtle base = start;
    int baseY = y;
    int baseZ = z;
    if (z >= across) {
        base = backOf(start);
        baseY = -1 - y;
        baseZ = 2 * across - 1 - z;
    }
    if (x >= 0 && baseY >= 0) {
        return Octant(base, x, baseY, baseZ);
    } else if (x >= 0) {
        return Octant(base.rollRight(), -1 - baseY, x, baseZ);
    } else if (baseY < 0) {
        return Octant(base.rollRight().rollRight(), -1 - x, -1 - baseY, baseZ);
    } else {
        return Octant(base.rollLeft(), baseY, -1 - x, baseZ);
    }
}

bool isInBoulder(Turtle start, int x, int y, int z, ref const Rule rule) {
    Octant octant = octantOf(start, x, y, z);
    Placed placed = placedAt(octant.chunk, rule);
    if (placed.found == Found.none) {
        return false;
    } else {
        double[16] toBoulder = boulderFrom(octant.chunk, placed.boulder);
        return isCellInside(placed.boulder, toBoulder, cosh(placed.boulder.reach), placed.room.centres[octant.x], placed.room.centres[octant.y], placed.room.centres[octant.z]);
    }
}
