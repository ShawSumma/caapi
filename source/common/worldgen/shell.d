module common.worldgen.shell;

import core.bitop : bsf, bsr, popcnt;
import base.numbers : higherOf, lowerOf;
import core.stdc.math : atan, exp, fabs, floor, log2, sinh, sqrt, tan;
import base.array : Array;
import base.maybe : Maybe;
import plugins.api.api : Material, ShellRegion;

enum ulong SHELL_SALT = 0x5348_454C_4C;
enum uint WARP_COMPONENTS = 3;
enum uint MOST_SHELL_REGIONS = 16;
enum uint SLOPE_SALT = 8192;
enum double SLOPE_PATCHES = 8;
enum uint MAZE_SALT = 16384;
enum uint MAZE_GAP_SALT = 32768;
enum uint MAZE_HALVES = 4;
enum double HEDGE_CELLS = 2;
enum double HEDGE_RISE = 2;
enum uint LAMP_LEVEL = 4;
enum double FOUNTAIN_RADIUS = 3;
enum double FLOWER_SHARE = 0.02;
enum uint RELIEF_OCTAVES = 3;
static assert(HEDGE_CELLS * HEDGE_CELLS >= 2);
enum uint MOST_MAZE_LEVELS = 30;
enum uint MOST_WARP_OCTAVES = 30;
enum uint AXIS_Y_MIX = 0x4B2E6A19;
enum uint AXIS_Z_MIX = 0x2D9C5F83;
enum uint SALT_MIX = 0x7A3D1C65;
enum int LATTICE_BIAS = 1 << 30;
enum int MOST_LATTICE = int.max / 4;
enum uint FIRST_MIX = 0x61C8E2B7;
enum uint SECOND_MIX = 0x1F7A93D5;
enum uint VALUE_BITS = 24;
enum double VALUE_STEP = 1.0 / (1u << VALUE_BITS);
enum uint SMOOTH_SAMPLES = 4096;
enum double UNIFORM_VARIANCE = 1.0 / 3;
enum double PI = 3.14159265358979323846;
enum double SQUARE_ROOT_THREE = 1.7320508075688772;
static assert(SQUARE_ROOT_THREE * SQUARE_ROOT_THREE > 3 - 1e-15 && SQUARE_ROOT_THREE * SQUARE_ROOT_THREE < 3 + 1e-15);
enum double LOGISTIC_SCALE = PI / SQUARE_ROOT_THREE;
enum double SQUARE_ROOT_TWO = 1.4142135623730951;
static assert(SQUARE_ROOT_TWO * SQUARE_ROOT_TWO > 2 - 1e-15 && SQUARE_ROOT_TWO * SQUARE_ROOT_TWO < 2 + 1e-15);
enum double FOOTPRINT_VARIANCE = 1.0 / 12;
enum double MAZE_SIDE_ANGLE = PI / 2;
enum double POST_SILHOUETTE = 2;

double closedShareOf(uint level) {
    return 1 - (1 - 1.0 / MAZE_HALVES) / (1u << level);
}

double smoothSquareMean() {
    double sum = 0;
    foreach (sample; 0 .. SMOOTH_SAMPLES) {
        double t = (sample + 0.5) / SMOOTH_SAMPLES;
        double s = t * t * (3 - 2 * t);
        sum += s * s + (1 - s) * (1 - s);
    }
    return sum / SMOOTH_SAMPLES;
}

enum double NOISE_VARIANCE = UNIFORM_VARIANCE * smoothSquareMean() * smoothSquareMean() * smoothSquareMean();

uint latticeHash(int x, int y, int z, uint salt) {
    uint h = cast(uint)(x + LATTICE_BIAS) ^ (cast(uint)(y + LATTICE_BIAS) * AXIS_Y_MIX) ^ (cast(uint)(z + LATTICE_BIAS) * AXIS_Z_MIX) ^ (salt * SALT_MIX);
    h ^= h >> 15;
    h *= FIRST_MIX;
    h ^= h >> 13;
    h *= SECOND_MIX;
    h ^= h >> 16;
    return h;
}

double latticeValue(int x, int y, int z, uint salt) {
    return (latticeHash(x, y, z, salt) >> (32 - VALUE_BITS)) * VALUE_STEP * 2 - 1;
}

double smoothed(double t) {
    return t * t * (3 - 2 * t);
}

double valueNoise(double x, double y, double z, uint salt) {
    double lowX = floor(x);
    double lowY = floor(y);
    double lowZ = floor(z);
    int cellX = cast(int) lowX;
    int cellY = cast(int) lowY;
    int cellZ = cast(int) lowZ;
    double sx = smoothed(x - lowX);
    double sy = smoothed(y - lowY);
    double sz = smoothed(z - lowZ);
    double sum = 0;
    foreach (corner; 0 .. 8) {
        int dx = corner & 1;
        int dy = (corner >> 1) & 1;
        int dz = (corner >> 2) & 1;
        double weight = (dx * sx + (1 - dx) * (1 - sx)) * (dy * sy + (1 - dy) * (1 - sy)) * (dz * sz + (1 - dz) * (1 - sz));
        sum += weight * latticeValue(cellX + dx, cellY + dy, cellZ + dz, salt);
    }
    return sum;
}

struct RegionOdds {
    uint first;
    uint second;
    double share;
}

enum Garden : ubyte {
    none,
    triangle,
    triangleTurned,
    triangleFlipped,
    triangleBack,
    parity,
    sponge,
    pyramid,
    terraces,
    htree,
}

Maybe!uint hTreeLevel(uint size, uint along, uint boundary, uint row) {
    int x = 2 * cast(int) boundary;
    int y = 2 * cast(int) row + 1;
    if (along == 1) {
        x = 2 * cast(int) row + 1;
        y = 2 * cast(int) boundary;
    }
    int centreX = cast(int) size;
    int centreY = cast(int) size;
    int half = cast(int) size / 2;
    uint level = 0;
    Maybe!uint found;
    while (!found.exists && half >= 2) {
        if (along == 1 && y == centreY && x > centreX - half && x < centreX + half) {
            found = Maybe!uint.of(level);
        } else if (along == 0 && (x == centreX - half || x == centreX + half) && y > centreY - half && y < centreY + half) {
            found = Maybe!uint.of(level);
        } else {
            if (x < centreX) {
                centreX -= half;
            } else {
                centreX += half;
            }
            if (y < centreY) {
                centreY -= half;
            } else {
                centreY += half;
            }
            half = half / 2;
            level += 1;
        }
    }
    return found;
}

enum int SPONGE_SIDE = 27;
enum uint SPONGE_DIGITS = 3;
enum int PYRAMID_SIDE = 32;
enum int TERRACE_SIDE = 27;
enum int TERRACE_TOP_PLACE = 9;

uint cantorSteps(int x) {
    uint made = 0;
    int place = TERRACE_TOP_PLACE;
    bool going = true;
    while (place > 0) {
        int digit = (x / place) % 3;
        made = made * 2;
        if (going && digit == 1) {
            made += 1;
            going = false;
        } else if (going && digit == 2) {
            made += 1;
        }
        place = place / 3;
    }
    return made;
}

uint terraceRise(int x) {
    return lowerOf(cantorSteps(x), cantorSteps(TERRACE_SIDE - 1 - x));
}

bool isTerraceSolid(int x, int y, int z) {
    return y < 1 + lowerOf(terraceRise(x), terraceRise(z));
}

bool isSpongeSolid(int x, int y, int z) {
    int[3] at = [x, y, z];
    bool solid = true;
    foreach (digit; 0 .. SPONGE_DIGITS) {
        uint ones = 0;
        foreach (axis; 0 .. 3) {
            if (at[axis] % 3 == 1) {
                ones += 1;
            }
            at[axis] = at[axis] / 3;
        }
        if (ones >= 2) {
            solid = false;
        }
    }
    return solid;
}

bool isPyramidSolid(int x, int y, int z) {
    return (x & y) == 0 && (y & z) == 0 && (x & z) == 0;
}

enum uint GARDEN_KINDS = Garden.max;
enum uint LEAST_GARDEN_LEVEL = 3;
enum uint MOST_GARDEN_LEVEL = 6;
enum uint GARDEN_ODDS = 6;
enum uint GARDEN_SALT = 65536;

struct GardenSpot {
    Garden kind;
    uint size;
    uint[2] local;

    uint rise() const {
        uint across = local[0];
        uint along = local[1];
        uint last = size - 1;
        uint common;
        final switch (kind) {
            case Garden.none:
                return 0;
            case Garden.triangle:
                common = across & along;
                break;
            case Garden.triangleTurned:
                common = across & (last - along);
                break;
            case Garden.triangleFlipped:
                common = (last - across) & along;
                break;
            case Garden.triangleBack:
                common = (last - across) & (last - along);
                break;
            case Garden.parity:
                return popcnt(across & along);
            case Garden.sponge:
            case Garden.pyramid:
            case Garden.terraces:
            case Garden.htree:
                return 0;
        }
        if (common == 0) {
            return 0;
        } else {
            return bsr(common) + 1;
        }
    }

    bool isFilled() const {
        uint across = local[0];
        uint along = local[1];
        uint last = size - 1;
        final switch (kind) {
            case Garden.none:
                return false;
            case Garden.triangle:
                return (across & along) != 0;
            case Garden.triangleTurned:
                return (across & (last - along)) != 0;
            case Garden.triangleFlipped:
                return ((last - across) & along) != 0;
            case Garden.triangleBack:
                return ((last - across) & (last - along)) != 0;
            case Garden.parity:
                return popcnt(across & along) % 2 == 1;
            case Garden.sponge:
            case Garden.pyramid:
            case Garden.terraces:
            case Garden.htree:
                return false;
        }
    }

    bool isFeature() const {
        return kind == Garden.sponge || kind == Garden.pyramid || kind == Garden.terraces;
    }

    bool isFeatureSolid(double[2] within, double pitch, double up) const {
        int side = SPONGE_SIDE;
        if (kind == Garden.pyramid) {
            side = PYRAMID_SIDE;
        } else if (kind == Garden.terraces) {
            side = TERRACE_SIDE;
        }
        double margin = (size * pitch - side) / 2;
        int x = cast(int) floor((local[0] + within[0]) * pitch - margin);
        int z = cast(int) floor((local[1] + within[1]) * pitch - margin);
        int y = cast(int) floor(up);
        if (x < 0 || z < 0 || y < 0 || x >= side || z >= side || y >= side) {
            return false;
        } else if (kind == Garden.sponge) {
            return isSpongeSolid(x, y, z);
        } else if (kind == Garden.pyramid) {
            return isPyramidSolid(x, y, z);
        } else {
            return isTerraceSolid(x, y, z);
        }
    }
}

enum int BENCH_SEAT = cast(int) FOUNTAIN_RADIUS + 2;
enum int BENCH_HALF_LENGTH = 2;
enum double PLAZA_RADIUS = BENCH_SEAT + 3;

int outward(int cell) {
    if (cell >= 0) {
        return cell;
    } else {
        return -cell - 1;
    }
}

bool isBenchCell(int along, int across, int up) {
    if (along >= BENCH_HALF_LENGTH) {
        return false;
    } else if (across == BENCH_SEAT) {
        return up == 0;
    } else if (across == BENCH_SEAT + 1) {
        return up <= 1;
    } else {
        return false;
    }
}

struct MazeSpot {
    uint face;
    uint[2] cell;
    double[2] within;
}

struct WorldShell {
    double radius = 0;
    double thickness = 0;
    double warp = 0;
    double warpFrequency = 1;
    double warpGain = 0;
    uint octaves;
    Array!ShellRegion regions;
    Material floorMaterial;
    Material stone;
    Material light;
    Material water;
    Material flower;
    Material chest;
    double hedgeHeight = 0;
    double slope = 0;
    double slopeLength = 1;
    double cell = 0;
    uint mazeLevels;

    bool exists() const {
        return regions.length > 0;
    }

    Array!Material materials() const {
        Array!Material made;
        foreach (ref region; regions.slice()) {
            made.append(region.first);
            made.append(region.second);
        }
        made.append(floorMaterial);
        made.append(stone);
        made.append(light);
        made.append(water);
        made.append(flower);
        made.append(chest);
        return made;
    }

    double innermost() const {
        return radius - tallestHedge() * cell - reliefBound();
    }

    double outermost() const {
        return radius + reliefBound() + thickness;
    }

    double reliefBound() const {
        double made = 0;
        double amplitude = slope * cell;
        foreach (octave; 0 .. RELIEF_OCTAVES) {
            made += amplitude;
            amplitude /= 2;
        }
        return made;
    }

    bool meets(double nearest, double farthest) const {
        return exists() && farthest >= innermost() && nearest < outermost();
    }

    double floorAt(double x, double y, double z) const {
        double frequency = sinh(radius) / (slopeLength * cell);
        double amplitude = slope * cell;
        double made = radius;
        foreach (octave; 0 .. RELIEF_OCTAVES) {
            made += amplitude * valueNoise(x * frequency, y * frequency, z * frequency, SLOPE_SALT + octave);
            frequency *= 2;
            amplitude /= 2;
        }
        return made;
    }

    double tallestHedge() const {
        return hedgeHeight + HEDGE_RISE * (mazeLevels + MOST_GARDEN_LEVEL);
    }

    double wallHeight(uint boundary) const {
        uint side = 1u << mazeLevels;
        if (boundary == 0 || boundary == side) {
            return hedgeHeight + HEDGE_RISE * mazeLevels;
        } else {
            return hedgeHeight + HEDGE_RISE * bsf(boundary);
        }
    }

    double boundaryShareOf(uint level) const {
        uint side = 1u << mazeLevels;
        return cast(double)(side >> (level + 1)) / (side - 1);
    }

    double closedShare() const {
        double made = 0;
        foreach (level; 0 .. mazeLevels) {
            made += boundaryShareOf(level) * closedShareOf(level);
        }
        return made;
    }

    double coverShare() const {
        double wall = wallShare();
        return wall * wall + 2 * wall * (1 - wall) * closedShare();
    }

    double standingWallHeight() const {
        double made = 0;
        foreach (level; 0 .. mazeLevels) {
            made += boundaryShareOf(level) * closedShareOf(level) * wallHeight(1u << level);
        }
        return made;
    }

    double meanWallHeight() const {
        return standingWallHeight() / closedShare();
    }

    double sideAspect() const {
        double wall = wallShare();
        double posts = 0;
        foreach (level; 0 .. mazeLevels) {
            foreach (other; 0 .. mazeLevels) {
                posts += boundaryShareOf(level) * boundaryShareOf(other) * higherOf(wallHeight(1u << level), wallHeight(1u << other));
            }
        }
        return (2 * wall * (1 - wall) * standingWallHeight() + POST_SILHOUETTE * wall * wall * posts) / (HEDGE_CELLS * coverShare());
    }

    MazeSpot spotOf(double x, double y, double z) const {
        double[3] toward = [x, y, z];
        uint axis = 0;
        foreach (index; 1 .. 3) {
            if (fabs(toward[index]) > fabs(toward[axis])) {
                axis = index;
            }
        }
        MazeSpot made;
        made.face = axis * 2;
        if (toward[axis] < 0) {
            made.face += 1;
        }
        uint side = 1u << mazeLevels;
        foreach (along; 0 .. 2) {
            double across = atan(toward[(axis + 1 + along) % 3] / fabs(toward[axis])) * 4 / PI;
            double scaled = (across + 1) / 2 * side;
            double low = floor(scaled);
            if (low < 0) {
                low = 0;
            } else if (low > side - 1) {
                low = side - 1;
            }
            made.cell[along] = cast(uint) low;
            made.within[along] = scaled - low;
        }
        return made;
    }

    bool isWallAt(uint face, uint along, uint boundary, uint row) const {
        uint side = 1u << mazeLevels;
        if (boundary == 0 || boundary == side) {
            return row != side / 2;
        } else {
            uint level = bsf(boundary);
            uint size = 2u << level;
            uint[2] block;
            block[along] = boundary >> (level + 1);
            block[1 - along] = row / size;
            uint half = 0;
            if (row % size >= size / 2) {
                half = 1;
            }
            uint closed = latticeHash(cast(int) block[0], cast(int) block[1], cast(int) face, MAZE_SALT + level) % MAZE_HALVES;
            if (closed == along * 2 + half) {
                return true;
            } else {
                uint gap = latticeHash(cast(int) block[0], cast(int) block[1], cast(int) face, MAZE_GAP_SALT + level * MAZE_HALVES + along * 2 + half) % (size / 2);
                return row % (size / 2) != gap;
            }
        }
    }

    GardenSpot gardenOf(ref const MazeSpot spot) const {
        GardenSpot made;
        uint level = MOST_GARDEN_LEVEL;
        while (made.kind == Garden.none && level >= LEAST_GARDEN_LEVEL && level < mazeLevels) {
            uint hash = latticeHash(cast(int)(spot.cell[0] >> level), cast(int)(spot.cell[1] >> level), cast(int) spot.face, GARDEN_SALT + level);
            if (hash % GARDEN_ODDS == 0) {
                made.kind = cast(Garden)(1 + (hash / GARDEN_ODDS) % GARDEN_KINDS);
                made.size = 1u << level;
                made.local = [spot.cell[0] & (made.size - 1), spot.cell[1] & (made.size - 1)];
            }
            level -= 1;
        }
        return made;
    }

    double hedgeHeightAt(double x, double y, double z, double wall) const {
        MazeSpot spot = spotOf(x, y, z);
        uint side = 1u << mazeLevels;
        GardenSpot garden = gardenOf(spot);
        bool[2] low = [spot.within[0] < wall, spot.within[1] < wall];
        bool[2] high = [spot.cell[0] == side - 1 && spot.within[0] > 1 - wall, spot.cell[1] == side - 1 && spot.within[1] > 1 - wall];
        double made = 0;
        if (garden.isFilled() && !isInPlaza(spot, garden)) {
            made = hedgeHeight + HEDGE_RISE * garden.rise();
        }
        foreach (along; 0 .. 2) {
            bool isOutline = garden.kind == Garden.none || garden.local[along] == 0;
            Maybe!uint branch;
            if (garden.kind == Garden.htree && low[along]) {
                branch = hTreeLevel(garden.size, along, garden.local[along], garden.local[1 - along]);
            }
            if (low[along] && isOutline && isWallAt(spot.face, along, spot.cell[along], spot.cell[1 - along])) {
                made = higherOf(made, wallHeight(spot.cell[along]));
            } else if (branch.exists) {
                made = higherOf(made, hedgeHeight + HEDGE_RISE * (bsr(garden.size) - 1 - branch.value));
            } else if (high[along] && isWallAt(spot.face, along, side, spot.cell[1 - along])) {
                made = higherOf(made, wallHeight(side));
            }
        }
        if ((low[0] || high[0]) && (low[1] || high[1]) && isPostStanding(garden, high)) {
            uint across = spot.cell[0];
            uint along = spot.cell[1];
            if (high[0]) {
                across = side;
            }
            if (high[1]) {
                along = side;
            }
            made = higherOf(made, higherOf(wallHeight(across), wallHeight(along)));
        }
        return made;
    }

    bool isPostStanding(ref const GardenSpot garden, bool[2] high) const {
        return garden.kind == Garden.none || garden.local[0] == 0 || garden.local[1] == 0 || high[0] || high[1];
    }

    double[3] directionOf(uint face, double[2] at) const {
        uint axis = face / 2;
        double[3] made;
        made[axis] = 1;
        if (face % 2 == 1) {
            made[axis] = -1;
        }
        foreach (along; 0 .. 2) {
            made[(axis + 1 + along) % 3] = tan((at[along] / (1u << mazeLevels) * 2 - 1) * PI / 4);
        }
        double length = sqrt(made[0] * made[0] + made[1] * made[1] + made[2] * made[2]);
        foreach (index; 0 .. 3) {
            made[index] = made[index] / length;
        }
        return made;
    }

    bool isLampAt(ref const double[3] toward) const {
        MazeSpot spot = spotOf(toward[0], toward[1], toward[2]);
        double wall = wallShare();
        uint side = 1u << mazeLevels;
        bool[2] high = [spot.cell[0] == side - 1 && spot.within[0] > 1 - wall, spot.cell[1] == side - 1 && spot.within[1] > 1 - wall];
        GardenSpot garden = gardenOf(spot);
        if ((spot.within[0] < wall || high[0]) && (spot.within[1] < wall || high[1]) && isPostStanding(garden, high)) {
            uint across = spot.cell[0];
            uint along = spot.cell[1];
            if (high[0]) {
                across = side;
            }
            if (high[1]) {
                along = side;
            }
            return lowerOf(wallHeight(across), wallHeight(along)) >= hedgeHeight + HEDGE_RISE * LAMP_LEVEL;
        } else {
            return false;
        }
    }

    bool isFountainAt(ref const double[3] toward) const {
        MazeSpot spot = spotOf(toward[0], toward[1], toward[2]);
        GardenSpot garden = gardenOf(spot);
        if (garden.kind < Garden.triangle || garden.kind > Garden.triangleBack) {
            return false;
        } else {
            double[2] at = blocksFromCentre(spot, garden);
            return at[0] * at[0] + at[1] * at[1] < FOUNTAIN_RADIUS * FOUNTAIN_RADIUS;
        }
    }

    double[2] blocksFromCentre(ref const MazeSpot spot, ref const GardenSpot garden) const {
        double pitch = HEDGE_CELLS / wallShare();
        double half = garden.size * pitch / 2;
        return [(garden.local[0] + spot.within[0]) * pitch - half, (garden.local[1] + spot.within[1]) * pitch - half];
    }

    bool isInPlaza(ref const MazeSpot spot, ref const GardenSpot garden) const {
        if (garden.kind < Garden.triangle || garden.kind > Garden.triangleBack) {
            return false;
        } else {
            double[2] at = blocksFromCentre(spot, garden);
            return at[0] * at[0] + at[1] * at[1] < PLAZA_RADIUS * PLAZA_RADIUS;
        }
    }

    bool isChestAt(ref const double[3] toward, double up) const {
        MazeSpot spot = spotOf(toward[0], toward[1], toward[2]);
        GardenSpot garden = gardenOf(spot);
        if (garden.size != 1u << MOST_GARDEN_LEVEL || garden.kind == Garden.none || (garden.kind >= Garden.triangle && garden.kind <= Garden.triangleBack)) {
            return false;
        } else {
            double[2] at = blocksFromCentre(spot, garden);
            int level = 0;
            if (garden.kind == Garden.terraces) {
                level = 1 + terraceRise(TERRACE_SIDE / 2);
            }
            return outward(cast(int) floor(at[0])) == 0 && outward(cast(int) floor(at[1])) == 0 && floor(up) == level;
        }
    }

    bool isBenchAt(ref const double[3] toward, double up) const {
        MazeSpot spot = spotOf(toward[0], toward[1], toward[2]);
        GardenSpot garden = gardenOf(spot);
        if (garden.kind < Garden.triangle || garden.kind > Garden.triangleBack) {
            return false;
        } else {
            double[2] at = blocksFromCentre(spot, garden);
            int x = outward(cast(int) floor(at[0]));
            int z = outward(cast(int) floor(at[1]));
            int y = cast(int) floor(up);
            return isBenchCell(x, z, y) || isBenchCell(z, x, y);
        }
    }

    bool isFeatureAt(ref const double[3] toward, double up) const {
        MazeSpot spot = spotOf(toward[0], toward[1], toward[2]);
        GardenSpot garden = gardenOf(spot);
        return garden.isFeature() && garden.isFeatureSolid(spot.within, HEDGE_CELLS / wallShare(), up);
    }

    double wallShare() const {
        return HEDGE_CELLS * cell * (1u << mazeLevels) / (sinh(radius) * MAZE_SIDE_ANGLE);
    }

    Material materialAt(double x, double y, double z, double distance, double roll) const {
        double length = sqrt(x * x + y * y + z * z);
        double[3] toward = [x / length, y / length, z / length];
        double ground = floorAt(toward[0], toward[1], toward[2]);
        if (distance >= ground + thickness || distance < ground - tallestHedge() * cell) {
            return Material.none;
        } else if (distance >= ground) {
            if (distance < ground + cell && isFountainAt(toward)) {
                return water;
            } else {
                return floorMaterial;
            }
        } else if (isChestAt(toward, (ground - distance) / cell)) {
            return chest;
        } else if (isFeatureAt(toward, (ground - distance) / cell) || isBenchAt(toward, (ground - distance) / cell)) {
            return stone;
        } else {
            double tall = hedgeHeightAt(toward[0], toward[1], toward[2], wallShare());
            if (tall > 0 && distance >= ground - tall * cell) {
                if (distance < ground - (tall - 1) * cell && isLampAt(toward)) {
                    return light;
                } else {
                    return materialOf(regionOf(toward[0], toward[1], toward[2]), roll);
                }
            } else if (tall == 0 && distance >= ground - cell && roll < FLOWER_SHARE) {
                return flower;
            } else {
                return Material.none;
            }
        }
    }

    double amplitudeOf(uint octave) const {
        double made = warp;
        foreach (_; 0 .. octave) {
            made = made * warpGain;
        }
        return made;
    }

    double frequencyOf(uint octave) const {
        return warpFrequency * (1u << octave);
    }

    double[3] warped(double x, double y, double z, double footprint) const {
        double[3] made = [x, y, z];
        foreach (octave; 0 .. octaves) {
            double kept = keptShare(octave, footprint);
            if (kept > 0) {
                double frequency = frequencyOf(octave);
                double amplitude = amplitudeOf(octave) * kept;
                foreach (component; 0 .. WARP_COMPONENTS) {
                    made[component] += amplitude * valueNoise(x * frequency, y * frequency, z * frequency, octave * WARP_COMPONENTS + component);
                }
            }
        }
        return made;
    }

    double keptShare(uint octave, double footprint) const {
        if (footprint == 0) {
            return 1;
        } else {
            double share = log2(1 / (frequencyOf(octave) * footprint));
            if (share < 0) {
                return 0;
            } else if (share > 1) {
                return 1;
            } else {
                return share;
            }
        }
    }

    double spreadOf(double footprint) const {
        double variance = footprint * footprint * FOOTPRINT_VARIANCE;
        foreach (octave; 0 .. octaves) {
            double left = (1 - keptShare(octave, footprint)) * amplitudeOf(octave);
            variance += left * left * NOISE_VARIANCE;
        }
        return sqrt(variance);
    }

    double alongRegion(uint region, ref const double[3] toward) const {
        const(double)[] direction = regions.ptr[region].direction[];
        return direction[0] * toward[0] + direction[1] * toward[1] + direction[2] * toward[2];
    }

    uint regionOf(double x, double y, double z) const {
        double length = sqrt(x * x + y * y + z * z);
        double[3] toward = warped(x / length, y / length, z / length, 0);
        uint best = 0;
        foreach (index; 1 .. cast(uint) regions.length) {
            if (alongRegion(index, toward) > alongRegion(best, toward)) {
                best = index;
            }
        }
        return best;
    }

    RegionOdds oddsAt(double x, double y, double z, double footprint) const {
        double[3] toward = warped(x, y, z, footprint);
        uint first = 0;
        uint second = 0;
        foreach (index; 1 .. cast(uint) regions.length) {
            if (alongRegion(index, toward) > alongRegion(first, toward)) {
                second = first;
                first = index;
            } else if (second == first || alongRegion(index, toward) > alongRegion(second, toward)) {
                second = index;
            }
        }
        RegionOdds made = RegionOdds(first, second, 1);
        if (second != first) {
            double[3] apart;
            foreach (axis; 0 .. 3) {
                apart[axis] = regions.ptr[first].direction[axis] - regions.ptr[second].direction[axis];
            }
            double lead = alongRegion(first, toward) - alongRegion(second, toward);
            double spread = sqrt(apart[0] * apart[0] + apart[1] * apart[1] + apart[2] * apart[2]) * spreadOf(footprint);
            made.share = 1 / (1 + exp(-LOGISTIC_SCALE * lead / spread));
        }
        return made;
    }

    Material materialOf(uint region, double roll) const {
        const(ShellRegion)* chosen = &regions.ptr[region];
        if (roll < chosen.share) {
            return chosen.first;
        } else {
            return chosen.second;
        }
    }

    void release() {
        regions.release();
    }
}

uint mazeLevelsOf(double radius, double pitchLength) {
    double cells = MAZE_SIDE_ANGLE * sinh(radius) / pitchLength;
    uint made = 0;
    while (made < MOST_MAZE_LEVELS && (1u << (made + 1)) <= cells * SQUARE_ROOT_TWO) {
        made += 1;
    }
    return made;
}

uint warpOctaves(double frequency, double radius, double cellLength) {
    uint made = 0;
    double wavelength = sinh(radius) / frequency;
    while (made < MOST_WARP_OCTAVES && frequency * (1u << made) < MOST_LATTICE && wavelength > cellLength) {
        made += 1;
        wavelength = wavelength / 2;
    }
    return made;
}
