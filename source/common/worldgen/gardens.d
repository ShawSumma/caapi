module common.worldgen.gardens;

import core.bitop : bsr, popcnt;
import core.stdc.math : floor;
import base.maybe : Maybe;
import base.numbers : lowerOf;

enum double FOUNTAIN_RADIUS = 3;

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
