module plugins.worlds.templesites;

import core.stdc.math : asinh, atan, cosh, fabs, floor, sin, sinh, sqrt, tan;
import contract.site : SitePart;
import plugins.turtle.turtle : DEGREES_PER_RADIAN, Depth, Found, Turtle, UPRIGHT_ELEVATION, WAYS, WAY_COUNT, Way, along, laidFlat, lowerOf, signedKleinOf, unitOf, wholeDepthOf;
import plugins.worlds.relay : Relay, rolledRelay, wayRelay;
import plugins.worlds.templedesign : APPROACH_HEADROOM, Approach, Layout, MOST_APPROACH, STEPS, TREAD, Temple, TempleMaterials, TempleStone, layoutOf;
import plugins.worlds.tuning : Worlds;

enum ulong TEMPLE_SALT = 0x544D_504C;
enum ulong STONE_SALT = 0x5453_544E;
enum ulong FACING_SALT = 0x5446_4143;
enum uint ROLLS = 4;
enum int MOST_RISE_OVER_COURT = 9;
enum double LEAST_TEMPLE_ELEVATION = 60;
enum double ANCHOR_SLACK = 0.02;
enum double TURN_PER_BODY = 15;
enum double BODY_CELLS = 2.04;
enum double PAVED_LEVEL = -STEPS;
enum uint OFFSET_HALVINGS = 24;

Way upWayOf(Turtle at) {
    Way best = Way.zPlus;
    double most = -double.infinity;
    foreach (way; WAYS) {
        double rise = along(at, way).openPen().rise();
        if (rise > most) {
            most = rise;
            best = way;
        }
    }
    return best;
}

uint settledRoll(Turtle up) {
    uint least = 0;
    ulong lowest = up.right().probeHash(SitePart.edge);
    Turtle rolled = up;
    foreach (index; 1 .. ROLLS) {
        rolled = rolled.rollRight();
        ulong hash = rolled.right().probeHash(SitePart.edge);
        if (hash < lowest) {
            lowest = hash;
            least = index;
        }
    }
    return least;
}

Turtle rolledBy(Turtle at, uint rolls) {
    Turtle made = at;
    foreach (_; 0 .. rolls) {
        made = made.rollRight();
    }
    return made;
}

bool isOverRock(Turtle at) {
    double bottom = at.probeBottom();
    if (!(bottom < double.infinity)) {
        return false;
    } else {
        double over = at.openPen().height() + bottom * at.edgeCells();
        return over >= 0 && over <= at.edgeCells() / 2;
    }
}

bool isColumnTaken(Turtle at, Turtle up) {
    double edge = at.edgeCells();
    Depth depth = wholeDepthOf(at.openPen().height(), edge, ANCHOR_SLACK * edge);
    if (depth.found == Found.none || depth.edges < 1 || !(up.openPen().rise() > UPRIGHT_ELEVATION)) {
        return false;
    } else {
        Turtle ground = laidFlat(up.forward(depth.edges));
        return ground.probePort() || ground.probeRising().exists;
    }
}

bool isTempleVertex(Turtle at, ref const Worlds worlds) {
    if (!(unitOf(at.probeHash(SitePart.vertex), TEMPLE_SALT) < worlds.temples.odds) || !isOverRock(at)) {
        return false;
    } else {
        Turtle up = along(at, upWayOf(at));
        return up.openPen().rise() > LEAST_TEMPLE_ELEVATION && !isColumnTaken(at, up) && sitingOf(rolledBy(up, settledRoll(up)), at.probeHash(SitePart.vertex)).approach.found == Found.some;
    }
}

bool isOutranking(Turtle other, ulong own, ref const Worlds worlds) {
    return other.probeHash(SitePart.vertex) < own && isTempleVertex(other, worlds);
}

bool isYielding(Turtle at, ref const Worlds worlds) {
    ulong own = at.probeHash(SitePart.vertex);
    bool yields = false;
    uint first = 0;
    while (!yields && first < WAY_COUNT) {
        Turtle near = along(at, WAYS[first]).forward(1);
        yields = isOutranking(near, own, worlds);
        uint second = 0;
        while (!yields && second < WAY_COUNT) {
            yields = isOutranking(along(near, WAYS[second]).forward(1), own, worlds);
            second += 1;
        }
        first += 1;
    }
    return yields;
}

struct Anchor {
    Found found;
    Way up;
    uint rolls;
    ulong vertex;
}

Anchor anchorAt(Turtle at, ref const Worlds worlds) {
    if (!isTempleVertex(at, worlds) || isYielding(at, worlds)) {
        return Anchor.init;
    } else {
        Way way = upWayOf(at);
        return Anchor(Found.some, way, settledRoll(along(at, way)), at.probeHash(SitePart.vertex));
    }
}

Relay anchorRelayOf(Relay at, Anchor anchor) {
    return rolledRelay(wayRelay(at, anchor.up), anchor.rolls);
}

int frontOf(ulong vertex) {
    if (unitOf(vertex, FACING_SALT) < 0.5) {
        return -1;
    } else {
        return 1;
    }
}

int handOf(Turtle anchor) {
    if (anchor.pitchUp().forward(1).probeHash(SitePart.vertex) < anchor.pitchDown().forward(1).probeHash(SitePart.vertex)) {
        return 1;
    } else {
        return -1;
    }
}

TempleStone stoneOf(ulong vertex, ref const TempleMaterials materials) {
    uint count = materials.stones.count;
    uint index = lowerOf(cast(uint)(unitOf(vertex, STONE_SALT) * count), count - 1);
    return materials.stones.items[index];
}

struct Bedrock {
    double middle = 0;
    double[2] across = 0;
    double[2] along = 0;
    double level = 0;
    double sideways = 0;
    double onward = 0;
    double edge = 0;
    double cell = 0;
}

double risingAlong(Turtle way, double height) {
    return cosh(height) * sin(way.openPen().rise() / DEGREES_PER_RADIAN);
}

Bedrock bedrockAround(Turtle anchor, int front) {
    Bedrock made;
    made.edge = anchor.edgeLength();
    made.cell = made.edge / anchor.edgeCells();
    double height = anchor.openPen().height() * made.cell;
    made.level = sinh(height);
    made.sideways = risingAlong(anchor.right(), height);
    made.onward = front * risingAlong(anchor.pitchUp(), height);
    made.middle = anchor.probeBottom() * made.edge;
    made.across = [anchor.left().forward(1).probeBottom() * made.edge, anchor.right().forward(1).probeBottom() * made.edge];
    double behind = anchor.pitchDown().forward(1).probeBottom() * made.edge;
    double ahead = anchor.pitchUp().forward(1).probeBottom() * made.edge;
    if (front > 0) {
        made.along = [behind, ahead];
    } else {
        made.along = [ahead, behind];
    }
    return made;
}

double sideOf(ref const double[2] pair, int at) {
    if (at < 0) {
        return pair[0];
    } else {
        return pair[1];
    }
}

double rockAt(Turtle anchor, ref const Bedrock bedrock, int x, int y) {
    int cells = anchor.edgeCells();
    int half = cells / 2;
    int block = 0;
    if (y > half) {
        block = 1;
    } else if (y < -half) {
        block = -1;
    }
    double kx = signedKleinOf(anchor, x);
    double ky = signedKleinOf(anchor, y - block * cells);
    double level = cosh(bedrock.edge) * bedrock.level + block * sinh(bedrock.edge) * bedrock.onward;
    double onward = cosh(bedrock.edge) * bedrock.onward + block * sinh(bedrock.edge) * bedrock.level;
    double depth = -asinh((level + kx * bedrock.sideways + ky * onward) / sqrt(1 - kx * kx - ky * ky));
    double bottom = bedrock.middle + (sideOf(bedrock.across, x) - bedrock.middle) * fabs(cast(double) x) / cells + (sideOf(bedrock.along, y) - bedrock.middle) * fabs(cast(double) y) / cells;
    return (depth - bottom) / bedrock.cell;
}

bool isFounded(Turtle anchor, ref const Bedrock bedrock, ref const Layout layout) {
    int[3] xs = [-layout.courtX, 0, layout.courtX];
    int[3] ys = [-layout.courtY, 0, layout.courtY + 1];
    uint held = 0;
    uint sampled = 0;
    foreach (x; xs) {
        foreach (y; ys) {
            if (x != 0 || y != 0) {
                double rock = rockAt(anchor, bedrock, x, y);
                sampled += 1;
                if (rock >= -layout.footing && rock <= MOST_RISE_OVER_COURT - STEPS) {
                    held += 1;
                }
            }
        }
    }
    return held == sampled && rockAt(anchor, bedrock, 0, layout.courtY + 1) <= 1 - STEPS && rockAt(anchor, bedrock, 0, layout.apron) >= -1 - STEPS && rockAt(anchor, bedrock, 0, layout.approach) <= layout.footing - APPROACH_HEADROOM;
}

double tiltAt(Turtle anchor, ref const Bedrock bedrock, int y) {
    double rise = (rockAt(anchor, bedrock, 0, y + 1) - rockAt(anchor, bedrock, 0, y - 1)) / 2;
    return atan(rise) * DEGREES_PER_RADIAN;
}

double slopeOf(double turn, int length, int step, double offset) {
    return tan((turn * (step + 0.5) / length + offset) / DEGREES_PER_RADIAN);
}

double riseOver(double turn, int length, double offset) {
    double rise = 0;
    foreach (step; 0 .. length) {
        rise += slopeOf(turn, length, step, offset);
    }
    return rise;
}

Approach approachOver(Turtle anchor, ref const Bedrock bedrock, int first, int length) {
    Approach made;
    double turn = tiltAt(anchor, bedrock, first + length);
    double walked = atan(1.0 / TREAD) * DEGREES_PER_RADIAN;
    double wanted = rockAt(anchor, bedrock, 0, first + length) - PAVED_LEVEL;
    if (turn > 0 && turn * BODY_CELLS / length <= TURN_PER_BODY && riseOver(turn, length, -walked) <= wanted && riseOver(turn, length, walked) >= wanted) {
        double low = -walked;
        double high = walked;
        foreach (_; 0 .. OFFSET_HALVINGS) {
            double middle = (low + high) / 2;
            if (riseOver(turn, length, middle) < wanted) {
                low = middle;
            } else {
                high = middle;
            }
        }
        double offset = (low + high) / 2;
        double level = PAVED_LEVEL;
        foreach (step; 0 .. length) {
            made.top[step] = cast(int) floor(level + 0.5);
            level += slopeOf(turn, length, step, offset);
        }
        made.found = Found.some;
        made.length = length;
    }
    return made;
}

Approach approachOf(Turtle anchor, ref const Bedrock bedrock, ref const Layout layout) {
    int first = layout.courtY + 1;
    int last = lowerOf(anchor.edgeCells() + anchor.edgeCells() / 2, first + cast(int) MOST_APPROACH);
    Approach made;
    int length = 1;
    while (made.found == Found.none && first + length <= last) {
        made = approachOver(anchor, bedrock, first, length);
        length += 1;
    }
    return made;
}

Approach foundedApproach(Turtle anchor, ref const Layout layout, int front) {
    Bedrock bedrock = bedrockAround(anchor, front);
    if (isFounded(anchor, bedrock, layout)) {
        return approachOf(anchor, bedrock, layout);
    } else {
        return Approach.init;
    }
}

struct Siting {
    Layout layout;
    Approach approach;
    int front = 1;
}

Siting sitingOf(Turtle anchor, ulong vertex) {
    Siting made;
    int cells = anchor.edgeCells();
    made.layout = layoutOf(cells);
    if (made.layout.across > 0 && made.layout.top <= cells / 2 && made.layout.approach < cells + cells / 2) {
        made.front = frontOf(vertex) * handOf(anchor);
        made.approach = foundedApproach(anchor, made.layout, made.front);
        if (made.approach.found == Found.none) {
            made.front = -made.front;
            made.approach = foundedApproach(anchor, made.layout, made.front);
        }
    }
    return made;
}

Temple planOf(Turtle anchor, Anchor found, double[16] frame, ref const Worlds worlds) {
    Temple made;
    Siting siting = sitingOf(anchor, found.vertex);
    if (siting.approach.found == Found.some) {
        int cells = anchor.edgeCells();
        made.found = Found.some;
        made.approach = siting.approach;
        made.anchor = frame;
        made.front = siting.front;
        made.cells = cells;
        made.face = anchor.gridKlein(cells / 2);
        made.stone = stoneOf(found.vertex, worlds.temples);
        made.layout = siting.layout;
        made.materials = &worlds.temples;
    }
    return made;
}
