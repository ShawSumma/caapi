module plugins.connector.flight;

import core.stdc.math : acosh, asinh, atan, atan2, cos, cosh, fabs, floor, sin, sinh, sqrt, tanh;
import common.material : Material;
import common.worldgen.site : Section;
import plugins.connector.settings : Materials, Palette, RAINBOW_BANDS, Routing, Sea;
import plugins.turtle.turtle : DEGREES_PER_RADIAN, Drawing, HALF_TURN, QUARTER_TURN, TIME_COLUMN, TIME_ROW, TREAD_DEPTH, Turtle, clamped, higherOf, lorentzOf, lowerOf, smoothed;

enum double FLIGHT_STEP = 2;
enum double FLIGHT_SPREAD = 2.5;
enum double FLOOR_DOWN = 3;
enum double FLOOR_RADIUS = 1;
immutable double[6] FLOOR_LANES = [-2.5, -1.5, -0.5, 0.5, 1.5, 2.5];
enum double FLOOR_LEVEL = FLOOR_DOWN - FLOOR_RADIUS;
enum double INSIDE_HALF = 3.5;
enum double HEADROOM = 6;
enum double PARAPET_OUT = INSIDE_HALF + 1.5;
enum double PARAPET_HEIGHT = 1;
enum double OUTCROP_RADIUS = 6;
enum double OUTCROP_SWAY = 0.5;
enum double OUTCROP_TURN = 2.3;
enum double ARCH_HALF = 2.5;
enum double ARCH_SPRINGS = 4;
enum double BOX_OVERLAP = FLOOR_RADIUS;
enum double EDGE_LANE = INSIDE_HALF - FLOOR_RADIUS;
enum double LAMP_UP = HEADROOM - FLOOR_LEVEL;
enum double LAMP_RADIUS = 0.75;
enum double CUT_HEADROOM = 1;
enum double OUTSIDE_RUN = 2 * TREAD_DEPTH;
enum double LANDING_GAP = 1.5;
enum double LANDING_LOOK = BEND + DOOR_RUN;
enum double DOOR_RUN = 8;
enum double LONGEST_LANDING = 16;
enum double STEP_REACH = 32;
enum double BEND = 8;
enum double RAMP_RUN = 2;
enum double DOOR_APART = 1;
enum double BLOCK_SLACK = 1;
enum double FILL_EVERY = 1;
enum uint MOST_PIECES = 128;
enum uint MOST_STEPS = cast(uint)(STEP_REACH / TREAD_DEPTH);
enum uint LAMP_PIECES = 4;
enum size_t YAW_COLUMN = 0;
enum size_t PITCH_COLUMN = TIME_ROW + 1;
enum size_t AHEAD_COLUMN = 2 * (TIME_ROW + 1);

enum Pass : ubyte {
    shell,
    bore,
    floors,
    lamps,
}

double footSpread() {
    return FLIGHT_SPREAD;
}

Drawing besideAxis(Drawing axis, double sign, double away) {
    return axis.turn(-sign * QUARTER_TURN, 0).forward(away).turn(sign * QUARTER_TURN, 0);
}

enum Marking : ubyte {
    drawn,
    probed,
}

enum Knowing : ubyte {
    known,
    unknown,
}

Section around(double radius) {
    return Section(-radius, radius, -radius, radius);
}

enum uint MOST_FILLED = 2 * (LEVELLING_PIECES + MOST_LANDING_PIECES + 1 + MOST_STEPS + 1);
enum uint MOST_GAPS = MOST_FILLED * cast(uint)(FLOOR_LANES.length * higherOf(FLIGHT_STEP, cast(double) TREAD_DEPTH) / FILL_EVERY);

struct Gaps {
    double[MOST_GAPS] values = 0;
    uint count;
    uint read;

    double kept(double gap) {
        values[count] = gap;
        count += 1;
        return values[count - 1];
    }

    double next() {
        read += 1;
        return values[read - 1];
    }
}

struct Marker {
    Marking marking;
    Knowing knowing;
    Material landing;
    Material light;
    Material rock;
    Gaps* gaps;
    const(Material)[] bands;

    void built(Drawing pen, Material material, double cells, double fromRadius, double toRadius) {
        final switch (marking) {
            case Marking.drawn:
                pen.limbBuilt(material, cells, fromRadius, toRadius);
                break;
            case Marking.probed:
                note(pen, cells, around(higherOf(fromRadius, toRadius)));
                break;
        }
    }

    void filled(Drawing pen, Material material, double cells, double fromRadius, double toRadius) {
        final switch (marking) {
            case Marking.drawn:
                pen.limbFilled(material, cells, fromRadius, toRadius);
                break;
            case Marking.probed:
                note(pen, cells, around(higherOf(fromRadius, toRadius)));
                break;
        }
    }

    void boxed(Drawing pen, Material material, double cells, Section section) {
        final switch (marking) {
            case Marking.drawn:
                pen.limbBoxed(material, cells, section);
                break;
            case Marking.probed:
                note(pen, cells, section);
                break;
        }
    }

    double gapUnder(Drawing top) {
        final switch (marking) {
            case Marking.drawn:
                return gaps.next();
            case Marking.probed:
                return gaps.kept(top.clearance());
        }
    }

    bool isUnknown() const {
        return marking == Marking.probed && knowing == Knowing.unknown;
    }

    void note(Drawing pen, double cells, Section section) {
        if (knowing == Knowing.known && !pen.isKnown(cells, section)) {
            knowing = Knowing.unknown;
        }
    }
}

void lanes(Drawing axis, double sign, Material floor, double length, ref Marker marker) {
    Drawing under = besideAxis(axis, sign, FLOOR_DOWN);
    foreach (lane; FLOOR_LANES) {
        marker.built(under.turn(0, QUARTER_TURN).forward(lane).turn(0, -QUARTER_TURN), floor, length, FLOOR_RADIUS, FLOOR_RADIUS);
    }
}

Drawing tiltedAside(Drawing axis, double tilt, double away) {
    return axis.turn(-QUARTER_TURN, 0).turn(0, tilt).forward(away).turn(0, -tilt).turn(QUARTER_TURN, 0);
}

Drawing laneAt(Drawing center, double aside, double down) {
    return tiltedAside(besideAxis(center, 1, down), QUARTER_TURN, aside);
}

Drawing towardOf(Drawing from, Drawing to) {
    double across = lorentzOf(from, YAW_COLUMN, to, TIME_COLUMN);
    double up = lorentzOf(from, PITCH_COLUMN, to, TIME_COLUMN);
    double ahead = lorentzOf(from, AHEAD_COLUMN, to, TIME_COLUMN);
    return from.turn(degreesOf(atan2(across, ahead)), degreesOf(atan2(up, sqrt(across * across + ahead * ahead))));
}

double cellsBetween(Drawing from, Drawing to, double cell) {
    return acosh(higherOf(1.0, -lorentzOf(from, TIME_COLUMN, to, TIME_COLUMN))) / cell;
}

void segmentTo(Drawing from, Drawing to, Material material, double radius, double cell, ref Marker marker) {
    marker.built(towardOf(from, to), material, cellsBetween(from, to, cell), radius, radius);
}

void laneBetween(Drawing from, Drawing to, double aside, double down, Material material, double radius, double cell, ref Marker marker) {
    segmentTo(laneAt(from, aside, down), laneAt(to, aside, down), material, radius, cell, marker);
}

Section sectionOf(double asideLow, double asideHigh, double downLow, double downHigh) {
    return Section(-downHigh, -downLow, asideLow, asideHigh);
}

struct Overlap {
    double back = 0;
    double ahead = 0;
}

enum Overlap BOTH_ENDS = Overlap(BOX_OVERLAP, BOX_OVERLAP);

void boxBetween(Drawing from, Drawing to, Material material, Section section, double cell, Overlap overlap, ref Marker marker) {
    marker.boxed(towardOf(from, to).forward(-overlap.back), material, cellsBetween(from, to, cell) + overlap.back + overlap.ahead, section);
}

double floorOverlapAt(Drawing before, Drawing joint, Drawing after) {
    if (lorentzOf(towardOf(before, joint), YAW_COLUMN, after, TIME_COLUMN) < 0) {
        return BOX_OVERLAP;
    } else {
        return 0;
    }
}

void floorBetween(Drawing from, Drawing to, Material floor, Material edge, double cell, Overlap overlap, ref Marker marker) {
    boxBetween(from, to, floor, sectionOf(-INSIDE_HALF, INSIDE_HALF, FLOOR_DOWN - FLOOR_RADIUS, FLOOR_DOWN + FLOOR_RADIUS), cell, overlap, marker);
    boxBetween(from, to, edge, sectionOf(-INSIDE_HALF, -EDGE_LANE, FLOOR_DOWN - FLOOR_RADIUS, FLOOR_DOWN + FLOOR_RADIUS), cell, overlap, marker);
    boxBetween(from, to, edge, sectionOf(EDGE_LANE, INSIDE_HALF, FLOOR_DOWN - FLOOR_RADIUS, FLOOR_DOWN + FLOOR_RADIUS), cell, overlap, marker);
}

enum double BAND_WIDTH = 2 * INSIDE_HALF / RAINBOW_BANDS;

void bandsBetween(Drawing from, Drawing to, double cell, double outward, ref Marker marker) {
    foreach (index, band; marker.bands) {
        double low = index * BAND_WIDTH - INSIDE_HALF;
        if (outward < 0) {
            low = -low - BAND_WIDTH;
        }
        boxBetween(from, to, band, sectionOf(low, low + BAND_WIDTH, FLOOR_DOWN - FLOOR_RADIUS, FLOOR_DOWN + FLOOR_RADIUS), cell, Overlap.init, marker);
    }
}

void troughBetween(Drawing from, Drawing to, Material wall, double cell, ref Marker marker) {
    boxBetween(from, to, wall, sectionOf(-PARAPET_OUT, PARAPET_OUT, FLOOR_LEVEL - PARAPET_HEIGHT, FLOOR_DOWN + FLOOR_RADIUS), cell, BOTH_ENDS, marker);
}

double outcropRadius(uint index) {
    return OUTCROP_RADIUS + OUTCROP_SWAY * sin(index * OUTCROP_TURN);
}

void outcropBetween(Drawing from, Drawing to, uint index, double cell, ref Marker marker) {
    marker.built(towardOf(from, to), marker.rock, cellsBetween(from, to, cell), outcropRadius(index), outcropRadius(index + 1));
}

double outerReach() {
    return OUTCROP_RADIUS + OUTCROP_SWAY;
}

void boreBetween(Drawing from, Drawing to, double cell, ref Marker marker) {
    boxBetween(from, to, Material.none, sectionOf(-INSIDE_HALF, INSIDE_HALF, FLOOR_LEVEL - HEADROOM, FLOOR_LEVEL), cell, BOTH_ENDS, marker);
}

void archBetween(Drawing from, Drawing to, double cell, ref Marker marker) {
    boxBetween(from, to, Material.none, sectionOf(-INSIDE_HALF, INSIDE_HALF, FLOOR_LEVEL - ARCH_SPRINGS, FLOOR_LEVEL), cell, BOTH_ENDS, marker);
    boxBetween(from, to, Material.none, sectionOf(-ARCH_HALF, ARCH_HALF, FLOOR_LEVEL - HEADROOM, FLOOR_LEVEL), cell, BOTH_ENDS, marker);
}

void parapetLamps(Drawing from, Drawing to, double cell, ref Marker marker) {
    laneBetween(from, to, -INSIDE_HALF - LAMP_RADIUS, FLOOR_LEVEL - LAMP_RADIUS, marker.light, LAMP_RADIUS, cell, marker);
    laneBetween(from, to, INSIDE_HALF + LAMP_RADIUS, FLOOR_LEVEL - LAMP_RADIUS, marker.light, LAMP_RADIUS, cell, marker);
}

double heightOver(Drawing ground, Drawing at, double cell) {
    return asinh(lorentzOf(ground, AHEAD_COLUMN, at, TIME_COLUMN)) / cell;
}

double axisDistance(Drawing foot, Drawing at) {
    double along = lorentzOf(foot, TIME_COLUMN, at, TIME_COLUMN);
    double aside = lorentzOf(foot, AHEAD_COLUMN, at, TIME_COLUMN);
    return acosh(sqrt(higherOf(1.0, along * along - aside * aside)));
}

double eased(double share) {
    return smoothed(clamped(share, 0.0, 1.0));
}

double degreesOf(double radians) {
    return radians * DEGREES_PER_RADIAN;
}

double levellingSlope(double slope, uint piece) {
    return slope * (1 - eased((piece + 0.5) * FLIGHT_STEP / BEND));
}

double levelDrop(double slope) {
    double drop = 0;
    foreach (piece; 0 .. LEVELLING_PIECES) {
        drop += FLIGHT_STEP * sin(levellingSlope(slope, piece));
    }
    return drop;
}

enum Lay : ubyte {
    flight,
    landing,
}

enum Phase : ubyte {
    easing,
    landed,
    blocked,
}

struct Piece {
    Drawing at;
    Lay lay;
}

struct Station {
    double height = 0;
    double away = 0;
    double slope = 0;
}

Station onward(Station from, double slope, double run) {
    double fall = sin(slope) * run;
    return Station(from.height - fall, from.away + cos(slope) * run / cosh(from.height - fall / 2), slope);
}

double steepest() {
    return atan(1 / RAMP_RUN);
}

Station crestOver(double half) {
    double across = RAMP_RUN / tanh(half);
    double height = asinh(sqrt(1 + across * across) * sinh(half));
    return Station(height, asinh(across / cosh(height)), steepest());
}

enum Footing : ubyte {
    near,
    far,
}

struct Steps {
    uint count;
    double fall = 1;
    Footing footing;
}

double floorOverLand(Drawing axis) {
    return besideAxis(axis, 1, FLOOR_LEVEL).overLand();
}

Steps stepsFrom(Drawing end) {
    double off = lowerOf(floorOverLand(end), floorOverLand(end.forward(OUTSIDE_RUN)));
    if (!(fabs(off) <= MOST_STEPS)) {
        return Steps(0, 1, Footing.far);
    } else if (!(fabs(off) > 1)) {
        return Steps.init;
    } else if (off > 0) {
        return Steps(cast(uint) floor(off + 0.5), 1);
    } else {
        return Steps(cast(uint) floor(-off + 0.5), -1);
    }
}

bool isSteppedOff(Drawing end, Steps steps) {
    Drawing last = besideAxis(end, 1, steps.count * steps.fall);
    uint beyond = 1;
    while (beyond <= OUTSIDE_RUN / TREAD_DEPTH && fabs(floorOverLand(last.forward((steps.count + beyond) * TREAD_DEPTH))) <= beyond) {
        beyond += 1;
    }
    return beyond > OUTSIDE_RUN / TREAD_DEPTH;
}

void fillUnder(Drawing axis, Material material, double length, double most, ref Marker marker) {
    Drawing under = besideAxis(axis, 1, FLOOR_DOWN);
    double along = FILL_EVERY / 2;
    while (along < length) {
        foreach (lane; FLOOR_LANES) {
            Drawing top = under.forward(along).turn(0, QUARTER_TURN).forward(lane).turn(0, -QUARTER_TURN);
            double gap = marker.gapUnder(top);
            if (gap < most) {
                marker.filled(top.turn(-QUARTER_TURN, 0), material, gap + FLOOR_RADIUS, FLOOR_RADIUS, FLOOR_RADIUS);
            }
        }
        along += FILL_EVERY;
    }
}

void cutOver(Drawing tread, ref Marker marker) {
    Drawing middle = tread.forward(TREAD_DEPTH / 2.0);
    double over = middle.overLand();
    if (over < CUT_HEADROOM) {
        marker.built(middle.turn(QUARTER_TURN, 0), Material.none, CUT_HEADROOM - over, INSIDE_HALF, INSIDE_HALF);
    }
}

void drawSteps(ref const Sweep sweep, Palette palette, Pass pass, double most, ref Marker marker) {
    Drawing end = sweep.end();
    Steps steps = sweep.steps;
    foreach (step; 0 .. steps.count + 1) {
        Drawing tread = besideAxis(end.forward(step * TREAD_DEPTH), 1, step * steps.fall);
        final switch (pass) {
            case Pass.bore:
                marker.built(tread, Material.none, TREAD_DEPTH, FLOOR_LEVEL, FLOOR_LEVEL);
                cutOver(tread, marker);
                break;
            case Pass.shell:
                fillUnder(tread, marker.rock, TREAD_DEPTH, most, marker);
                break;
            case Pass.floors:
                lanes(tread, 1, marker.landing, TREAD_DEPTH, marker);
                break;
            case Pass.lamps:
                break;
        }
    }
}

enum Stepping : ubyte {
    open,
    blocked,
}

enum Recording : ubyte {
    kept,
    probed,
}

enum uint LEVELLING_PIECES = cast(uint)(BEND / FLIGHT_STEP);
enum uint LANDING_PIECES = cast(uint)(DOOR_RUN / FLIGHT_STEP);
enum uint MOST_LANDING_PIECES = cast(uint)(LONGEST_LANDING / FLIGHT_STEP);

struct Grounding {
    Drawing foot;
    Drawing other;
    double outward = 0;
    double cell = 0;
    double edge = 0;
    double reach = 0;
    double waterLevel = 0;

    bool isDryAt(Drawing at) const {
        return at.relief() > waterLevel;
    }

    Drawing pointAt(double height, double away) const {
        return foot.turn(outward, 0).forward(away / cell).turn(-outward, 0).forward(height / cell);
    }

    Drawing floorAt(Station station) const {
        Drawing level = pointAt(station.height, station.away);
        if (outward > 0) {
            return level.turn(QUARTER_TURN + degreesOf(station.slope), 0).roll(HALF_TURN);
        } else {
            return level.turn(-QUARTER_TURN - degreesOf(station.slope), 0);
        }
    }

    Drawing centerAt(Station station) const {
        return besideAxis(floorAt(station), -1, FLOOR_LEVEL);
    }

    bool isWithinReach(Drawing at) const {
        return axisDistance(foot, at) + (outerReach() + FLIGHT_STEP) * cell <= reach;
    }

    bool isBlockedAt(Drawing at) const {
        double open = at.clearance();
        double lowest = lowerOf(heightOver(foot, at, cell), heightOver(other, at, cell));
        return open < lowest - BLOCK_SLACK && open < lowest - higherOf(0.0, at.relief()) - BLOCK_SLACK;
    }

    bool isNearerOwn(Drawing at) const {
        return heightOver(other, at, cell) - heightOver(foot, at, cell) >= DOOR_APART * edge;
    }
}

struct Landing {
    Station door;
    Stepping stepping;
}

struct Stride {
    Stepping stepping;
    double over = 0;
}

bool isNearLand(Station station, double over) {
    return over <= levelDrop(station.slope) + LANDING_LOOK;
}

struct Sweep {
    Piece[MOST_PIECES] pieces;
    uint count;
    Phase ended;
    Steps steps;
    Grounding ground;

    void add(Station station, Lay lay) {
        pieces[count] = Piece(ground.centerAt(station), lay);
        count += 1;
    }

    Stride strideTo(Station station) const {
        Drawing at = ground.centerAt(station);
        if (!ground.isWithinReach(at) || ground.isBlockedAt(at)) {
            return Stride(Stepping.blocked);
        } else {
            double over = floorOverLand(at);
            if (over < 0) {
                return Stride(Stepping.blocked);
            } else {
                return Stride(Stepping.open, over);
            }
        }
    }

    Stepping levellingTo(Station station) const {
        Drawing at = ground.centerAt(station);
        double most = MOST_STEPS;
        if (!ground.isWithinReach(at) || ground.isBlockedAt(at) || floorOverLand(at) < -most) {
            return Stepping.blocked;
        } else {
            return Stepping.open;
        }
    }

    Landing landFrom(Station from, Recording recording) {
        Station going = from;
        Stepping stepping = Stepping.open;
        uint piece = 0;
        while (piece < LEVELLING_PIECES && stepping == Stepping.open) {
            if (recording == Recording.kept) {
                add(going, Lay.flight);
            }
            going = onward(going, levellingSlope(from.slope, piece), FLIGHT_STEP * ground.cell);
            stepping = levellingTo(going);
            piece += 1;
        }
        piece = 0;
        while (stepping == Stepping.open && (piece < LANDING_PIECES || (piece < MOST_LANDING_PIECES && !isDoorAt(ground.centerAt(going))))) {
            if (recording == Recording.kept) {
                add(going, Lay.landing);
            }
            going = onward(going, 0, FLIGHT_STEP * ground.cell);
            stepping = levellingTo(going);
            piece += 1;
        }
        if (recording == Recording.kept) {
            add(going, Lay.landing);
        }
        return Landing(going, stepping);
    }

    bool isLandingFrom(Station station, double gap) {
        if (!hasDoorWithin(station, gap)) {
            return false;
        } else {
            Landing probe = landFrom(station, Recording.probed);
            Drawing door = ground.centerAt(probe.door);
            return probe.stepping == Stepping.open && floorOverLand(door) <= gap && ground.isNearerOwn(door) && isDoorAt(door);
        }
    }

    bool hasDoorWithin(Station from, double gap) const {
        Station going = from;
        foreach (piece; 0 .. LEVELLING_PIECES) {
            going = onward(going, levellingSlope(from.slope, piece), FLIGHT_STEP * ground.cell);
        }
        foreach (_; 0 .. LANDING_PIECES) {
            going = onward(going, 0, FLIGHT_STEP * ground.cell);
        }
        uint piece = LANDING_PIECES;
        while (piece <= MOST_LANDING_PIECES && !isLowDoor(ground.centerAt(going), gap)) {
            going = onward(going, 0, FLIGHT_STEP * ground.cell);
            piece += 1;
        }
        return piece <= MOST_LANDING_PIECES;
    }

    bool isLowDoor(Drawing door, double gap) const {
        return ground.isWithinReach(door) && ground.isNearerOwn(door) && floorOverLand(door) <= gap;
    }

    bool isDoorAt(Drawing door) const {
        Steps leaving = stepsFrom(door);
        return leaving.footing == Footing.near && ground.isWithinReach(door.forward((leaving.count + 1) * TREAD_DEPTH)) && ground.isDryAt(door.forward(leaving.count * TREAD_DEPTH + OUTSIDE_RUN)) && isSteppedOff(door, leaving);
    }

    void sweepFrom(Grounding chosen, Station crest) {
        ground = chosen;
        Station going = crest;
        ended = Phase.easing;
        Stride here = strideTo(going);
        if (here.stepping == Stepping.blocked) {
            ended = Phase.blocked;
        }
        while (ended == Phase.easing) {
            if (count + LEVELLING_PIECES + MOST_LANDING_PIECES + 1 >= MOST_PIECES) {
                ended = Phase.blocked;
            } else if (isNearLand(going, here.over) && isLandingFrom(going, LANDING_GAP)) {
                landFrom(going, Recording.kept);
                ended = Phase.landed;
            } else {
                Station next = onward(going, going.slope, FLIGHT_STEP * ground.cell);
                Stride ahead = strideTo(next);
                if (ahead.stepping == Stepping.open) {
                    add(going, Lay.flight);
                    going = next;
                    here = ahead;
                } else if (isLandingFrom(going, MOST_STEPS)) {
                    landFrom(going, Recording.kept);
                    ended = Phase.landed;
                } else {
                    ended = Phase.blocked;
                }
            }
        }
        if (ended == Phase.landed) {
            steps = stepsFrom(end());
        }
    }

    Drawing end() const {
        return pieces[count - 1].at;
    }

    bool isLanded() const {
        return ended == Phase.landed && steps.footing == Footing.near;
    }

    int edgesPast() const {
        return cast(int) floor(axisDistance(ground.foot, end()) / (ground.cell * ground.edge)) + 1;
    }
}

struct Sweeps {
    Sweep lower;
    Sweep upper;

    bool isLanded() const {
        return lower.isLanded() && upper.isLanded();
    }
}

double cellOf(Turtle tower) {
    return tower.edgeLength() / tower.edgeCells();
}

void sweepsOf(Turtle tower, int plane, Sea sea, ref Sweeps sweeps) {
    double cell = cellOf(tower);
    double waterLevel = sea.waterLevel / cell;
    double reach = footSpread() * plane * cell;
    Drawing lower = tower.openPen();
    Drawing upper = tower.openPen().forward(plane).turn(HALF_TURN, 0);
    Station crest = crestOver(plane * cell / 2);
    sweeps.lower.sweepFrom(Grounding(lower, upper, QUARTER_TURN, cell, tower.edgeCells(), reach, waterLevel), crest);
    if (sweeps.lower.isLanded()) {
        sweeps.upper.sweepFrom(Grounding(upper, lower, -QUARTER_TURN, cell, tower.edgeCells(), reach, waterLevel), crest);
    }
}

void drawPiece(ref const Sweep sweep, uint index, Pass pass, Palette palette, double most, ref Marker marker) {
    Piece piece = sweep.pieces[index];
    Drawing next = sweep.pieces[index + 1].at;
    double cell = sweep.ground.cell;
    final switch (pass) {
        case Pass.bore:
            if (piece.lay == Lay.landing) {
                archBetween(piece.at, next, cell, marker);
            } else {
                boreBetween(piece.at, next, cell, marker);
            }
            break;
        case Pass.shell:
            if (piece.lay == Lay.landing) {
                outcropBetween(piece.at, next, index, cell, marker);
                fillUnder(piece.at, marker.rock, FLIGHT_STEP, most, marker);
            } else {
                troughBetween(piece.at, next, palette.wall, cell, marker);
            }
            break;
        case Pass.floors:
            Overlap overlap;
            if (piece.lay == Lay.landing) {
                floorBetween(piece.at, next, marker.landing, palette.trim, cell, overlap, marker);
            } else {
                floorBetween(piece.at, next, palette.floor, palette.trim, cell, overlap, marker);
                bandsBetween(piece.at, next, cell, sweep.ground.outward, marker);
            }
            break;
        case Pass.lamps:
            if (index % LAMP_PIECES == 0 && piece.lay == Lay.landing) {
                laneBetween(piece.at, next, 0, -LAMP_UP, marker.light, LAMP_RADIUS, cell, marker);
            } else if (index % LAMP_PIECES == 0) {
                parapetLamps(piece.at, next, cell, marker);
            }
            break;
    }
}

void standOver(Drawing axis) {
    besideAxis(axis, 1, FLOOR_LEVEL).stop();
}

void routeSweeps(ref const Sweep from, ref const Sweep to) {
    foreach_reverse (index; 0 .. from.count) {
        standOver(from.pieces[index].at);
    }
    foreach (index; 1 .. to.count) {
        standOver(to.pieces[index].at);
    }
}

void mark(Palette palette, ref const Sweeps sweeps, ref Marker marker) {
    double most = MOST_STEPS;
    uint pass = Pass.min;
    while (pass <= Pass.max && !marker.isUnknown()) {
        markPass(palette, sweeps, cast(Pass) pass, most, marker);
        pass += 1;
    }
}

void markPass(Palette palette, ref const Sweeps sweeps, Pass pass, double most, ref Marker marker) {
    markPieces(sweeps.lower, pass, palette, most, marker);
    markPieces(sweeps.upper, pass, palette, most, marker);
    drawSteps(sweeps.lower, palette, pass, most, marker);
    drawSteps(sweeps.upper, palette, pass, most, marker);
}

void markPieces(ref const Sweep sweep, Pass pass, Palette palette, double most, ref Marker marker) {
    uint index = 0;
    while (index + 1 < sweep.count && !marker.isUnknown()) {
        drawPiece(sweep, index, pass, palette, most, marker);
        index += 1;
    }
}

bool isKnownThrough(Palette palette, ref const Sweeps sweeps, ref Gaps gaps) {
    Marker probing = Marker(Marking.probed);
    probing.gaps = &gaps;
    mark(palette, sweeps, probing);
    return probing.knowing == Knowing.known;
}

void sweep(Palette palette, const(Material)[] bands, ref const Sweeps sweeps, ref Gaps gaps, Routing routing, ref const Materials materials) {
    Marker drawing = Marker(Marking.drawn, Knowing.known, materials.landing, materials.light, materials.rock, &gaps, bands);
    mark(palette, sweeps, drawing);
    if (routing != Routing.unrouted) {
        routeSweeps(sweeps.lower, sweeps.upper);
    }
    if (routing == Routing.roundTrip) {
        routeSweeps(sweeps.upper, sweeps.lower);
    }
}
