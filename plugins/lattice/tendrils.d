module plugins.lattice.tendrils;

import core.stdc.math : acosh, fabs, sinh, sqrt;
import core.stdc.stdlib : free, malloc;
import common.material : Material;
import common.worldgen.site : Box, Cover, SitePart, Span;
import plugins.lattice.boulders : canonOf, sphereAt;
import plugins.lattice.room : Foot, Rising, Room, groundIn, risingAt, roomOf, spaceOf;
import plugins.lattice.storeys : Climb, Storey, gapOf, isWalkway, storeyOf;
import plugins.lattice.ways : Ends, TileWalker, endsAt, isClimbedAt, isHungVine, sideOf, upwardAt;
import plugins.lattice.weave : Materials, Region, WELL;
import plugins.turtle.lorentz : applied, boostAlong, inverted, minkowski, pointAt;
import plugins.turtle.turtle : Drawing, Flight, Found, Pass, Turtle, WAY_COUNT, Way, Winding, along, at, between, boxOf, clamped, eachPartRun, flightAt, higherOf, layLamp, lowerOf, mixed, quarterHash, roll, waysFrom;
import plugins.turtle.vectors : Vec, dot, length, minus, normalized, plus, rejected, scaled;

enum ulong ASIDE_SALT = 0x5445_4153;
enum ulong ASIDE_TURN_SALT = 0x5445_4154;
enum ulong FAR_SALT = 0x5445_4641;
enum ulong BEND_X_SALT = 0x5445_4258;
enum ulong BEND_Y_SALT = 0x5445_4259;
enum ulong WIDE_SALT = 0x5445_5749;
enum ulong DEEP_SALT = 0x5445_4445;
enum ulong RIM_SALT = 0x5445_5249;
enum ulong TUFT_SALT = 0x5445_5455;
enum ulong GLOW_SALT = 0x5445_474C;
enum ulong HANG_SALT = 0x5445_4841;
enum ulong HANG_LENGTH_SALT = 0x5445_484C;
enum uint SAMPLES = 16;
enum double LEAST_ASIDE = 1.5;
enum double MOST_ASIDE = 4.5;
enum double MOST_LIFT = 6;
enum double BEND = 4;
enum double LEVELED_BEND = 0.8;
enum double LEAST_WIDER = 0.7;
enum double MOST_WIDER = 1.4;
enum double FLARE = 9;
enum double LEAST_DEEP = 2;
enum double MOST_DEEP = 5;
enum double UNDER_RIM = 1.3;
enum double RIM_ROUGH = 0.8;
enum double TIGHT_FROM = 7;
enum double TIGHT_HALF = 2;
enum double TIGHT_DEEP = 0.4;
enum double TOP_LAYER = 1.3;
enum double SOIL_LAYER = 3;
enum double TRODDEN = 1.2;
enum double MARKER = 0.9;
enum double VERGE = 0.5;
enum double TUFT_ODDS = 0.16;
enum double GLOW_ODDS = 0.03;
enum double HANG_ODDS = 0.09;
enum double BLOOM_ODDS = 0.6;
enum int LEAST_HANG = 2;
enum int HANG_CHOICES = 7;
enum double VINE_AWAY = 2.5;
enum double VINE_THROUGH = 1.6;
enum double WELL_CLEAR = WELL + 0.4;
enum double STAIR_HALF = 7.4;
enum double BLOCK_REACH = 5;
enum double SLOPED = 1.5;
enum double LAND_MARGIN = 0.5;
enum double EASED = 8;
enum double MOST_TIE = 0.95;
enum int BLOCK = 4;
enum double[4] HERE = [0, 0, 0, 1];

enum Meeting : ubyte {
    free,
    byVine,
    byStair,
}

struct Crossing {
    double[4] at;
    Meeting meeting;
}

struct Tendril {
    double[4][SAMPLES + 1] points;
    double[4][SAMPLES + 1] ahead;
    double[SAMPLES + 1] heights = 0;
    double[SAMPLES + 1] slopes = 0;
    double[SAMPLES + 1] halves = 0;
    double[SAMPLES + 1] deeps = 0;
    double[SAMPLES + 1] rises = 0;
    double[SAMPLES + 1] stretches = 0;
    double[SAMPLES + 1] floors = 0;
    double[SAMPLES + 1] ceilings = 0;
}

struct Reach {
    uint tendril;
    uint first;
    uint last;
    uint nearest;
}

struct Reaches {
    Reach[WAY_COUNT] items;
    uint count;
    double floor = double.infinity;
    double ceiling = -double.infinity;

    bool mayHoldLand(double rise) const {
        return rise >= floor && rise <= ceiling;
    }
}

struct Lying {
    double under = 0;
    double aside = 0;
    double half = 0;
    double deep = 0;

    double weight() const {
        double inward = higherOf(1 - aside / (half + RIM_ROUGH), 0.0);
        return inward * inward;
    }

    double thickness() const {
        return UNDER_RIM + deep * higherOf(1 - aside / half * (aside / half), 0.0);
    }
}

enum Part : ubyte {
    open,
    verge,
    path,
    marker,
    turf,
    soil,
    rock,
    vine,
}

bool isLand(Part part) {
    final switch (part) {
        case Part.open:
        case Part.verge:
        case Part.vine:
            return false;
        case Part.path:
        case Part.marker:
        case Part.turf:
        case Part.soil:
        case Part.rock:
            return true;
    }
}

struct Land {
    Part* parts;
    int across;

    size_t indexOf(int[3] cell) const {
        return (cast(size_t) cell[2] * across + cell[1]) * across + cell[0];
    }

    bool isWithin(int[3] cell) const {
        return cell[0] >= 0 && cell[0] < across && cell[1] >= 0 && cell[1] < across && cell[2] >= 0 && cell[2] < across;
    }

    Part at(int[3] cell) const {
        return parts[indexOf(cell)];
    }
}

struct Kept {
    Found stair;
    Vec stairX;
    Vec stairY;
    Vec[2] vines;
    uint count;

    bool isInWell(Vec spot, double cell) const {
        return stair == Found.some && fabs(spot.dot(stairX)) < WELL_CLEAR * cell && fabs(spot.dot(stairY)) < WELL_CLEAR * cell;
    }

    bool isInVine(Vec spot, Vec up, double cell) const {
        uint index = 0;
        while (index < count && !(spot.minus(vines[index]).rejected(up).length < VINE_THROUGH * cell)) {
            index += 1;
        }
        return index < count;
    }
}

struct Around {
    Tendril[WAY_COUNT] tendrils;
    uint count;
    Crossing here;
    Foot foot;
    Kept kept;
    Room room;
}

double[4] seenIn(ref const double[16] fromNode, Drawing pen, Vec offset) {
    double[16] moved = boostAlong(offset);
    return applied(fromNode, applied(pen.pen.frame, applied(moved, HERE)));
}

Crossing crossingAt(ref TileWalker walker, Turtle vertex, Drawing pen, ref const double[16] fromNode, double cell) {
    Vec up = Foot.of(pen).up;
    if (isClimbedAt(walker, vertex)) {
        Meeting meeting = Meeting.byVine;
        if (endsAt(walker, upwardAt(walker, vertex)).below.climb == Climb.stair) {
            meeting = Meeting.byStair;
        }
        return Crossing(seenIn(fromNode, pen, up.scaled(cell)), meeting);
    } else {
        ulong hash = vertex.probeHash(SitePart.vertex);
        double[16] canon = canonOf(vertex);
        Vec way = sphereAt(hash, ASIDE_SALT, ASIDE_TURN_SALT);
        Vec level = spaceOf(applied(canon, [way.x, way.y, way.z, 0])).rejected(up).normalized;
        double height = walker.heightOf(vertex);
        double lift = 0;
        Storey storey = storeyOf(height, walker.cells, walker.ways);
        if (storey.found == Found.some) {
            lift = clamped(-walker.ways.wayStoreys[storey.index] * walker.cells - height, -MOST_LIFT, MOST_LIFT);
        }
        Vec offset = level.scaled(between(hash, FAR_SALT, LEAST_ASIDE, MOST_ASIDE) * cell).plus(up.scaled(lift * cell));
        return Crossing(seenIn(fromNode, pen, offset), Meeting.free);
    }
}

double[4] bendOf(Turtle way, ulong edge, ref const double[16] fromNode, double cell) {
    Flight flight = flightAt(way);
    Drawing middle = flight.frame.openPen().forward(way.edgeCells() / 2);
    Vec up = Foot.of(middle).up;
    double over = between(edge, BEND_Y_SALT, -BEND, BEND);
    if (flight.winding == Winding.mirrored) {
        over = -over;
    }
    Vec bend = Vec(between(edge, BEND_X_SALT, -BEND, BEND), over, 0);
    double[4] bent = seenIn(fromNode, middle, bend.minus(up.scaled(bend.dot(up) * LEVELED_BEND)).scaled(cell));
    double[4] straight = seenIn(fromNode, middle, Vec.init);
    bent[] -= straight[];
    return bent;
}

double tightnessOf(Crossing end, double cellsAway) {
    final switch (end.meeting) {
        case Meeting.free:
            return 0;
        case Meeting.byVine:
        case Meeting.byStair:
            return clamped(2 - 2 * cellsAway / TIGHT_FROM, 0.0, 1.0);
    }
}

double tightHalfOf(Crossing end) {
    final switch (end.meeting) {
        case Meeting.free:
        case Meeting.byVine:
            return TIGHT_HALF;
        case Meeting.byStair:
            return STAIR_HALF;
    }
}

Tendril tendrilOf(ref TileWalker walker, Turtle way, ref const Crossing here, ref const Foot foot, ref const double[16] fromNode, double cell, ref const Region kind) {
    Tendril made;
    ulong edge = way.probeHash(SitePart.edge);
    Crossing there = crossingAt(walker, way.forward(1), way.openPen().forward(walker.cells), fromNode, cell);
    double[4] bend = bendOf(way, edge, fromNode, cell);
    double half = kind.wayWidth / 2 * between(edge, WIDE_SALT, LEAST_WIDER, MOST_WIDER) + 0.5;
    double deep = between(edge, DEEP_SALT, LEAST_DEEP, MOST_DEEP);
    foreach (index; 0 .. SAMPLES + 1) {
        double gone = cast(double) index / SAMPLES;
        double left = 1 - gone;
        foreach (axis; 0 .. 4) {
            double control = (here.at[axis] + there.at[axis]) / 2 + 2 * bend[axis];
            made.points[index][axis] = left * left * here.at[axis] + 2 * left * gone * control + gone * gone * there.at[axis];
        }
        double size = sqrt(-minkowski(made.points[index], made.points[index]));
        foreach (axis; 0 .. 4) {
            made.points[index][axis] /= size;
        }
        made.rises[index] = minkowski(foot.ground, made.points[index]);
        made.stretches[index] = sqrt(1 + made.rises[index] * made.rises[index]);
        made.heights[index] = foot.heightAt(made.points[index]) / cell;
        made.floors[index] = sinh((made.heights[index] - UNDER_RIM - MOST_DEEP - SLOPED - LAND_MARGIN) * cell);
        made.ceilings[index] = sinh((made.heights[index] + TOP_LAYER + SLOPED + LAND_MARGIN) * cell);
        double fromHere = gone * walker.cells;
        double fromThere = left * walker.cells;
        double nearest = lowerOf(fromHere, fromThere);
        double flare = higherOf(1 - nearest / FLARE, 0.0);
        Crossing end = here;
        if (fromThere < fromHere) {
            end = there;
        }
        double tight = tightnessOf(end, nearest);
        double wide = higherOf(half, half + (kind.wayLanding + 0.5 - half) * flare * (2 - flare));
        made.halves[index] = wide + (tightHalfOf(end) - wide) * tight;
        double thick = deep + (MOST_DEEP - deep) * flare;
        made.deeps[index] = thick + (TIGHT_DEEP - thick) * tight;
    }
    foreach (index; 0 .. SAMPLES + 1) {
        uint before = index;
        uint after = index;
        if (index > 0) {
            before = index - 1;
        }
        if (index < SAMPLES) {
            after = index + 1;
        }
        double[4] step;
        foreach (axis; 0 .. 4) {
            step[axis] = made.points[after][axis] - made.points[before][axis];
        }
        double[4] point = made.points[index];
        double inward = minkowski(step, point);
        foreach (axis; 0 .. 4) {
            step[axis] += inward * point[axis];
        }
        double size = sqrt(minkowski(step, step));
        foreach (axis; 0 .. 4) {
            made.ahead[index][axis] = step[axis] / size;
        }
        made.slopes[index] = (made.heights[after] - made.heights[before]) / (size / cell);
    }
    return made;
}

double overOf(ref const Tendril tendril, uint index, double rise, double cell) {
    double climbed = (rise - tendril.rises[index]) / tendril.stretches[index];
    double bent = tendril.rises[index] / tendril.stretches[index];
    return (climbed - bent * climbed * climbed / 2) / cell;
}

double farSquared(double coshAway, double cell) {
    double past = higherOf(coshAway - 1, 0.0);
    return 2 * past * (1 - past / 6) / (cell * cell);
}

double nearestAlong(ref const Tendril tendril, ref Reach reach, double[4] point) {
    double least = -minkowski(tendril.points[reach.nearest], point);
    double onward = double.infinity;
    double back = double.infinity;
    if (reach.nearest < reach.last) {
        onward = -minkowski(tendril.points[reach.nearest + 1], point);
    }
    if (reach.nearest > reach.first) {
        back = -minkowski(tendril.points[reach.nearest - 1], point);
    }
    while (onward < least) {
        least = onward;
        reach.nearest += 1;
        onward = double.infinity;
        back = double.infinity;
        if (reach.nearest < reach.last) {
            onward = -minkowski(tendril.points[reach.nearest + 1], point);
        }
    }
    while (back < least) {
        least = back;
        reach.nearest -= 1;
        back = double.infinity;
        if (reach.nearest > reach.first) {
            back = -minkowski(tendril.points[reach.nearest - 1], point);
        }
    }
    return least;
}

Lying lyingOf(ref const Tendril tendril, ref Reach reach, double[4] point, double rise, double cell) {
    double least = nearestAlong(tendril, reach, point);
    uint nearest = reach.nearest;
    double over = overOf(tendril, nearest, rise, cell);
    double slope = tendril.slopes[nearest];
    double level = sqrt(1 - slope * slope);
    double onward = (minkowski(tendril.ahead[nearest], point) / cell - over * slope) / level;
    if ((nearest == 0 && onward < 0) || (nearest == SAMPLES && onward > 0)) {
        onward = 0;
    }
    double aside = sqrt(higherOf(farSquared(least, cell) - over * over - onward * onward, 0.0));
    return Lying(slope / level * onward - over, aside, tendril.halves[nearest], tendril.deeps[nearest]);
}

bool isSampleNear(ref const Tendril tendril, uint index, double[4] point, double rise, double cell) {
    double over = overOf(tendril, index, rise, cell);
    if (over > TOP_LAYER + SLOPED + BLOCK_REACH + EASED || over < -(UNDER_RIM + tendril.deeps[index] + SLOPED + BLOCK_REACH + EASED)) {
        return false;
    } else {
        double reach = higherOf(tendril.halves[index], tendril.deeps[index]) + RIM_ROUGH + BLOCK_REACH;
        return farSquared(-minkowski(tendril.points[index], point), cell) - over * over < reach * reach;
    }
}

Reaches reachesNear(ref const Around around, double[4] point) {
    Reaches made;
    double rise = minkowski(around.foot.ground, point);
    foreach (which; 0 .. around.count) {
        Reach reach = Reach(which, SAMPLES + 1, 0);
        foreach (index; 0 .. SAMPLES + 1) {
            if (isSampleNear(around.tendrils[which], index, point, rise, around.room.cell)) {
                reach.first = lowerOf(reach.first, index);
                reach.last = index;
            }
        }
        if (reach.first <= reach.last) {
            if (reach.first > 0) {
                reach.first -= 1;
            }
            reach.last = lowerOf(reach.last + 1, SAMPLES);
            reach.nearest = (reach.first + reach.last) / 2;
            made.items[made.count] = reach;
            made.count += 1;
            foreach (index; reach.first .. reach.last + 1) {
                made.floor = lowerOf(made.floor, around.tendrils[which].floors[index]);
                made.ceiling = higherOf(made.ceiling, around.tendrils[which].ceilings[index]);
            }
        }
    }
    return made;
}

Vec axisOf(Way way) {
    final switch (way) {
        case Way.zPlus:
            return Vec(0, 0, 1);
        case Way.zMinus:
            return Vec(0, 0, -1);
        case Way.xPlus:
            return Vec(1, 0, 0);
        case Way.xMinus:
            return Vec(-1, 0, 0);
        case Way.yPlus:
            return Vec(0, 1, 0);
        case Way.yMinus:
            return Vec(0, -1, 0);
    }
}

Vec matchedAxis(Turtle chunk, Turtle way) {
    ulong wanted = way.probeHash(SitePart.edge);
    Vec found;
    foreach (index, own; waysFrom(chunk)) {
        if (own.probeHash(SitePart.edge) == wanted) {
            found = axisOf(cast(Way) index);
        }
    }
    return found;
}

struct Axes {
    Vec x;
    Vec y;
}

Axes climbAxesOf(Turtle chunk, Turtle bottom, int up) {
    Flight flight = flightAt(bottom);
    Turtle level = flight.frame.forward(up);
    return Axes(matchedAxis(chunk, along(level, Way.xPlus)), matchedAxis(chunk, along(level, sideOf(flight.winding))));
}

Vec vineAxisOf(Turtle chunk, Turtle bottom, int up, double cell) {
    Axes axes = climbAxesOf(chunk, bottom, up);
    return axes.x.plus(axes.y).scaled(VINE_AWAY * cell);
}

Kept keptAt(ref TileWalker walker, Turtle chunk, double cell) {
    Kept kept;
    if (isClimbedAt(walker, chunk)) {
        Ends ends = endsAt(walker, upwardAt(walker, chunk));
        if (ends.below.climb == Climb.stair) {
            Axes axes = climbAxesOf(chunk, ends.below.bottom, gapOf(walker.ways));
            kept.stair = Found.some;
            kept.stairX = axes.x;
            kept.stairY = axes.y;
        }
        if (isHungVine(ends.above.climb)) {
            kept.vines[kept.count] = vineAxisOf(chunk, ends.above.bottom, 0, cell);
            kept.count += 1;
        }
        if (isHungVine(ends.below.climb)) {
            kept.vines[kept.count] = vineAxisOf(chunk, ends.below.bottom, gapOf(walker.ways), cell);
            kept.count += 1;
        }
    }
    return kept;
}

void gatherAround(ref TileWalker walker, Turtle chunk, ref const Region kind, ref Around around) {
    Drawing pen = chunk.openPen();
    double[16] fromNode = inverted(pen.pen.frame);
    around.room = roomOf(chunk);
    double cell = around.room.cell;
    around.foot = Foot.of(pen);
    around.here = crossingAt(walker, chunk, pen, fromNode, cell);
    around.kept = keptAt(walker, chunk, cell);
    around.count = 0;
    foreach (way; waysFrom(chunk)) {
        if (isWalkway(walker, way)) {
            around.tendrils[around.count] = tendrilOf(walker, way, around.here, around.foot, fromNode, cell, kind);
            around.count += 1;
        }
    }
}

Part partAt(ref const Around around, ref Reaches reaches, double[4] point, ulong hash) {
    double cell = around.room.cell;
    if (around.kept.isInWell(spaceOf(point), cell)) {
        return Part.open;
    } else {
        Part part = landAt(around, reaches, point, hash);
        if (!around.kept.isInVine(spaceOf(point), around.foot.up, cell)) {
            return part;
        } else if (isLand(part)) {
            return Part.vine;
        } else {
            return Part.open;
        }
    }
}

Part landAt(ref const Around around, ref Reaches reaches, double[4] point, ulong hash) {
    double cell = around.room.cell;
    double rise = minkowski(around.foot.ground, point);
    double rough = (roll(hash, RIM_SALT) - 0.5) * RIM_ROUGH;
    double weights = 0;
    double weighed = 0;
    double thickness = 0;
    bool trodden = false;
    bool verge = false;
    foreach (ref reach; reaches.items[0 .. reaches.count]) {
        Lying lying = lyingOf(around.tendrils[reach.tendril], reach, point, rise, cell);
        double weight = lying.weight;
        weights += weight;
        weighed += weight * lying.under;
        if (lying.aside < lying.half + rough) {
            thickness = higherOf(thickness, lying.thickness);
            trodden = trodden || lying.aside < TRODDEN + rough;
            verge = verge || lying.aside > VERGE * lying.half;
        }
    }
    double under = weighed / weights;
    if (verge && !(under > 0) && under > -TOP_LAYER) {
        return Part.verge;
    } else if (!(under > 0 && under < thickness)) {
        return Part.open;
    } else if (under > SOIL_LAYER) {
        return Part.rock;
    } else if (under > TOP_LAYER) {
        return Part.soil;
    } else if (trodden && around.here.meeting == Meeting.free && acosh(higherOf(-minkowski(around.here.at, point), 1.0)) < (MARKER + TOP_LAYER / 2) * cell) {
        return Part.marker;
    } else if (trodden) {
        return Part.path;
    } else {
        return Part.turf;
    }
}

ulong cellHash(ulong seed, int[3] cell) {
    return mixed(seed, (cast(ulong) cell[2] << 16) | (cast(ulong) cell[1] << 8) | cast(ulong) cell[0]);
}

void fillBlock(ref const Around around, ref Land land, int[3] first, ulong seed) {
    const(Room)* room = &around.room;
    int[3] middle = [lowerOf(first[0] + BLOCK / 2, room.across - 1), lowerOf(first[1] + BLOCK / 2, room.across - 1), lowerOf(first[2] + BLOCK / 2, room.across - 1)];
    Reaches reaches = reachesNear(around, pointAt(room.centers[middle[0]], room.centers[middle[1]], room.centers[middle[2]]));
    foreach (z; first[2] .. lowerOf(first[2] + BLOCK, room.across)) {
        foreach (y; first[1] .. lowerOf(first[1] + BLOCK, room.across)) {
            foreach (x; first[0] .. lowerOf(first[0] + BLOCK, room.across)) {
                Part part = Part.open;
                if (reaches.count > 0) {
                    double[4] point = pointAt(room.centers[x], room.centers[y], room.centers[z]);
                    if (reaches.mayHoldLand(minkowski(around.foot.ground, point))) {
                        part = partAt(around, reaches, point, cellHash(seed, [x, y, z]));
                    }
                }
                land.parts[land.indexOf([x, y, z])] = part;
            }
        }
    }
}

Material materialOf(Part part, ref const Region kind, ref const Materials materials) {
    final switch (part) {
        case Part.open:
        case Part.verge:
            return Material.none;
        case Part.path:
            return kind.wayFloor;
        case Part.marker:
            return materials.wayLamp;
        case Part.turf:
            return kind.wayTurf;
        case Part.soil:
            return kind.waySoil;
        case Part.rock:
            return kind.wayRock;
        case Part.vine:
            return materials.vine;
    }
}

bool isSprouting(ulong hash, ref const Region kind, Pass pass) {
    return roll(hash, GLOW_SALT) < GLOW_ODDS || (pass == Pass.paint && kind.wayTufts.count > 0 && roll(hash, TUFT_SALT) < TUFT_ODDS);
}

void growOver(Turtle chunk, ref const Land land, int[3] cell, int[3] below, ulong hash, ref const Region kind, Pass pass) {
    if (land.isWithin(below) && land.at(below) == Part.turf) {
        Box box = boxOf(at(cell[0]), at(cell[1]), at(cell[2]));
        if (roll(hash, GLOW_SALT) < GLOW_ODDS) {
            layLamp(chunk, pass, kind.wayGlow, box, Cover.intoAir);
        } else if (pass == Pass.paint && kind.wayTufts.count > 0 && roll(hash, TUFT_SALT) < TUFT_ODDS) {
            chunk.fill(kind.wayTufts.slice()[hash % kind.wayTufts.count], box);
        }
    }
}

void hangUnder(Turtle chunk, ref const Land land, int[3] cell, ref const Rising rising, ulong hash, ref const Region kind, Pass pass) {
    if (roll(hash, HANG_SALT) < HANG_ODDS) {
        int most = LEAST_HANG + cast(int)(mixed(hash, HANG_LENGTH_SALT) % HANG_CHOICES);
        int[3] next = cell;
        next[rising.axis] -= rising.sign;
        int hung = 0;
        int[3] last = cell;
        while (hung < most && land.isWithin(next) && land.at(next) == Part.open) {
            last = next;
            hung += 1;
            next[rising.axis] -= rising.sign;
        }
        if (hung > 0) {
            int[3] first = cell;
            first[rising.axis] -= rising.sign;
            if (pass == Pass.paint) {
                chunk.fill(kind.wayHang, boxOf(spanOf(first[0], last[0]), spanOf(first[1], last[1]), spanOf(first[2], last[2])));
            }
            if (hung == most && roll(hash, HANG_LENGTH_SALT) < BLOOM_ODDS) {
                layLamp(chunk, pass, kind.wayBloom, boxOf(at(last[0]), at(last[1]), at(last[2])), Cover.over);
            }
        }
    }
}

Span spanOf(int one, int other) {
    return Span(lowerOf(one, other), higherOf(one, other));
}

void layPlants(Turtle chunk, ref const Around around, ref const Land land, ulong seed, ref const Region kind, Pass pass) {
    double[4] ground = groundIn(chunk);
    foreach (z; 0 .. land.across) {
        foreach (y; 0 .. land.across) {
            foreach (x; 0 .. land.across) {
                int[3] cell = [x, y, z];
                Part part = land.at(cell);
                if ((part == Part.verge && isSprouting(cellHash(seed, cell), kind, pass)) || (isLand(part) && roll(cellHash(seed, cell), HANG_SALT) < HANG_ODDS)) {
                    Rising rising = risingAt(around.room, ground, cell);
                    if (rising.runnerUp < MOST_TIE && part == Part.verge) {
                        int[3] below = cell;
                        below[rising.axis] -= rising.sign;
                        growOver(chunk, land, cell, below, cellHash(seed, cell), kind, pass);
                    } else if (rising.runnerUp < MOST_TIE && isLand(part)) {
                        hangUnder(chunk, land, cell, rising, cellHash(seed, cell), kind, pass);
                    }
                }
            }
        }
    }
}

void layTendrils(ref TileWalker walker, Turtle chunk, ulong edge, ref const Region kind, ref const Materials materials, Pass pass) {
    Around around;
    gatherAround(walker, chunk, kind, around);
    int across = around.room.across;
    ulong seed = mixed(quarterHash(chunk), edge);
    Land land = Land(cast(Part*) malloc(cast(size_t) across * across * across * Part.sizeof), across);
    int z = 0;
    while (z < across) {
        int y = 0;
        while (y < across) {
            int x = 0;
            while (x < across) {
                fillBlock(around, land, [x, y, z], seed);
                x += BLOCK;
            }
            y += BLOCK;
        }
        z += BLOCK;
    }
    Part shownAt(int x, int y, int z) {
        Part part = land.at([x, y, z]);
        if (isLand(part) || part == Part.vine) {
            return part;
        } else {
            return Part.open;
        }
    }
    void layPart(Part part, Box box) {
        if (part == Part.marker) {
            layLamp(chunk, pass, materials.wayLamp, box, Cover.intoAir);
        } else if (pass == Pass.paint) {
            chunk.fill(materialOf(part, kind, materials), box);
        }
    }
    eachPartRun!(shownAt, layPart)(across, Part.open);
    layPlants(chunk, around, land, seed, kind, pass);
    free(land.parts);
}
