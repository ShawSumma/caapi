module plugins.connector.connector;

import core.stdc.math : acosh, asinh, atan, atan2, cos, cosh, fabs, floor, fmod, sin, sinh, sqrt, tanh;
import plugins.api.api : Api, Box, KindTag, Material, Rhythm, Risen, Section, Site, SitePart, Span, dataOf;
import plugins.api.binding : List, Named, bound;
import plugins.api.content : Content;
import plugins.connector.course : Course, GRAND, Gate, IMPERIAL, Step, TIGHT, quartersOf;
import plugins.turtle.turtle : Doorstep, Drawing, FULL_TURN, GOLDEN_ANGLE, HALF_TURN, Offset, PI, QUARTER_TURN, Rows, TREAD_DEPTH, TURN_TREADS, Turtle, boxOf, cellFrom, clamped, cornersOf, discRows, floorMod, higherOf, layDoorstep, lowerOf, mixed, ringRows, risenSpan, surfaceCell, TIME_COLUMN, TIME_ROW, wedgeRows;

enum int STORY = 4;
enum int HALF_WIDTH = 4;
enum int BROAD_HALF = 10;
enum int INNER = HALF_WIDTH - 1;
enum int FLIP_SLACK = 2;
enum int TUNNEL_GAP = 5;
enum int SPIRAL_HALF = 9;
enum int DOOR_TOP = 3;
enum int APRON = 2;
enum double FLIGHT_STEP = 2;
enum double FLIGHT_SPREAD = 2.5;
enum double FLOOR_DOWN = 3;
enum double FLOOR_RADIUS = 1;
immutable double[6] FLOOR_LANES = [-2.5, -1.5, -0.5, 0.5, 1.5, 2.5];
enum double FLOOR_LEVEL = FLOOR_DOWN - FLOOR_RADIUS;
enum double INSIDE_HALF = 3.5;
enum double HEADROOM = 6;
enum double WALL_OUT = INSIDE_HALF + FLOOR_RADIUS;
enum double CEILING_UP = HEADROOM - FLOOR_LEVEL + FLOOR_RADIUS;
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
enum uint MOST_FLIGHT_EDGES = 3;
enum uint LAMP_PIECES = 4;
enum int PAD_DEPTH = 8;
enum Span PAD_WIDTH = Span(-8, 7);
enum float DOOR_STAND = 1.5f;
enum float OUTSIDE_STAND = 0.5f;
enum int OPEN_GROUND = 0;
enum Span DOOR = Span(-1, 0);
enum Span APRON_WIDTH = Span(-2, 1);
immutable Span[2] GLASS = [Span(-3, -2), Span(1, 2)];
immutable Span[4] SLITS = [Span(-7, -6), Span(-3, -2), Span(1, 2), Span(5, 6)];
enum int SLIT_EVERY = 2 * STORY;
enum int SLIT_HEIGHT = 5;
enum size_t MOST_PALETTES = 16;
enum size_t MOST_GROUNDS = 16;
enum size_t MOST_PAIRS = 64;
enum Span WELL = Span(2, 3);
enum int WELL_CATCH = 7;
enum ulong STYLE_SALT = 0x3C6EF372;
enum int COLUMN_HALF = 2;
enum int COLUMN_LAMP_EVERY = 14;
immutable int[3] HALL_PILLAR_X = [-6, -1, 4];
immutable int[2] HALL_PILLAR_Y = [-5, 4];
enum int PILLAR_LAMP_EVERY = 11;
enum int TRUNK_HALF = HALF_WIDTH + 1;
enum Span TRUNK_COLUMN = Span(-TRUNK_HALF - 1, TRUNK_HALF);
enum double TRUNK_RADIUS = 5.5;
enum double FURROW_DEPTH = 1;
enum int FURROW_EVERY = 9;
enum int FURROW_SPAN = 6;
immutable uint[5] FURROWS = [1, 6, 11, 15, 20];
enum int BOUGH_FIRST = 12;
enum int BOUGH_EVERY = 6;
enum double BOUGH_OUT = 4.5;
enum int BOUGH_STEPS = 4;
enum double BOUGH_RADIUS = 1.6;
enum double BOUGH_TIP = 1.1;
enum double BOUGH_WANDER = 9;
enum int TWIG_LEAVES = 2;
enum int TIP_LEAVES = 3;
enum int CROWN_LEAST = 14;
enum int CROWN_DEPTH = 7;
enum int CROWN_RADIUS = 9;
enum int CROWN_TALL = 6;
enum uint CROWN_LOBES = 6;
enum double LOBE_OUT = 6;
enum int LOBE_DEPTH = 9;
enum double LOBE_SWAY = 3;
enum int LOBE_LEAST = 4;
enum uint LOBE_CHOICES = 2;
enum int LOBE_TALL = 3;
enum uint ROOT_COUNT = 6;
enum int ROOT_HEIGHT = 3;
enum double ROOT_OUT = 5;
enum double ROOT_STEP = 1.2;
enum int ROOT_STEPS = 3;
enum double ROOT_RADIUS = 1.9;
enum double ROOT_TAPER = 0.4;
enum double ROOT_WANDER = 30;
enum double ROOT_DOOR_CLEAR = 45;
enum Span KNOT = Span(-1, 0);
enum size_t YAW_COLUMN = 0;
enum size_t PITCH_COLUMN = TIME_ROW + 1;
enum size_t AHEAD_COLUMN = 2 * (TIME_ROW + 1);

enum Style : ubyte {
    tower,
    spiral,
    straight,
    hall,
    hidden,
    paired,
}

enum Dress : ubyte {
    masonry,
    trunk,
    stairwell,
    shelves,
}

enum End : ubyte {
    lower,
    upper,
}

struct Ends {
    Dress lower;
    Dress upper;
}

struct Half {
    Span z;
    int floor;
    End end;
}

enum Routing : ubyte {
    unrouted,
    routed,
    roundTrip,
}

enum StylePick : ubyte {
    rolled,
    forced,
}

struct Connection {
    Routing routing;
    StylePick pick;
    Style style;

    static Connection rolled() {
        return Connection(Routing.unrouted, StylePick.rolled, Style.tower);
    }

    static Connection forced(Style style, Routing routing) {
        return Connection(routing, StylePick.forced, style);
    }
}

enum Bridge : ubyte {
    built,
    hidden,
    none,
}

struct Ground {
    Named tag;
    int level;
    Bridge bridge;
    Dress dress;
    int above;
    int leaving;
}

struct Pair {
    Named lower;
    Named upper;
    uint tower;
    uint spiral;
    uint straight;
    uint hall;
    uint hidden;
    uint paired;

    uint shareOf(Style style) const {
        final switch (style) {
            case Style.tower:
                return tower;
            case Style.spiral:
                return spiral;
            case Style.straight:
                return straight;
            case Style.hall:
                return hall;
            case Style.hidden:
                return hidden;
            case Style.paired:
                return paired;
        }
    }

    uint total() const {
        return tower + spiral + straight + hall + hidden + paired;
    }
}

Style styleOf(KindTag lower, uint upper, ulong vertex) {
    const(Pair)[] pairs = materials.pairs.slice();
    size_t index = 0;
    while (index < pairs.length && !(lower.exists && pairs[index].lower.tag == lower.value && pairs[index].upper.tag == upper)) {
        index += 1;
    }
    if (index == pairs.length || pairs[index].total == 0) {
        return Style.paired;
    } else {
        uint roll = cast(uint)(mixed(vertex, STYLE_SALT) % pairs[index].total);
        uint below = 0;
        uint style = 0;
        while (style < Style.max && roll >= below + pairs[index].shareOf(cast(Style) style)) {
            below += pairs[index].shareOf(cast(Style) style);
            style += 1;
        }
        return cast(Style) style;
    }
}

struct Layout {
    int base;
    int top;
    int flip;
}

enum Crossing : ubyte {
    leap,
    tunnel,
}

struct Stair {
    const(Course)* course;
    int half;
    int phase;
    int gap;
    Crossing crossing;

    int positionBelow(int layer) const {
        return layer + phase;
    }

    int positionAbove(int layer) const {
        return layer + phase - gap;
    }

    static Stair walled(Layout layout) {
        return Stair(&TIGHT, HALF_WIDTH, 0, TIGHT.period + floorMod(layout.top, 2), Crossing.leap);
    }

    static Stair open(const(Course)* course, int half, Layout layout) {
        return Stair(course, half, floorMod(course.crossing - layout.flip, course.period), TUNNEL_GAP, Crossing.tunnel);
    }

    static Stair bare() {
        return Stair(&TIGHT, HALF_WIDTH, 0, TUNNEL_GAP, Crossing.tunnel);
    }
}

Stair stairOf(Style style, Layout layout) {
    final switch (style) {
        case Style.tower:
        case Style.paired:
            return Stair.walled(layout);
        case Style.hidden:
            return Stair.bare();
        case Style.spiral:
            return Stair.open(&GRAND, SPIRAL_HALF, layout);
        case Style.straight:
            assert(false);
        case Style.hall:
            return Stair.open(&IMPERIAL, BROAD_HALF, layout);
    }
}

struct Palette {
    Material wall;
    Material trim;
    Material floor;
}

struct Materials {
    Material landing;
    Material window;
    Material light;
    Material knot;
    List!(Palette, MOST_PALETTES) palettes;
    Palette hidden;
    Palette trunk;
    Palette stairwell;
    Palette shelves;
    List!(Ground, MOST_GROUNDS) grounds;
    List!(Pair, MOST_PAIRS) pairs;
}

__gshared Materials materials;

void resolveConnector(const(Content)* content) {
    materials = content.bound!Materials("connector:materials");
}

Box cells(Span along, Span across, Span z) {
    return boxOf(Span(along.low - INNER, along.high - INNER), Span(across.low - INNER, across.high - INNER), z);
}

Box square(int half, Span z) {
    return boxOf(Span(-half, half - 1), Span(-half, half - 1), z);
}

Span riseOf(Layout layout) {
    return Span(layout.base, layout.base + layout.top);
}

Span roomOf(Layout layout) {
    return Span(layout.base + 1, layout.base + layout.top - 1);
}

void windows(Turtle tower, Span z, Rhythm rows) {
    foreach (run; GLASS) {
        tower.paint(materials.window, boxOf(Span(-HALF_WIDTH, -HALF_WIDTH), run, z), rows);
        tower.paint(materials.window, boxOf(Span(HALF_WIDTH - 1, HALF_WIDTH - 1), run, z), rows);
        tower.paint(materials.window, boxOf(run, Span(-HALF_WIDTH, -HALF_WIDTH), z), rows);
        tower.paint(materials.window, boxOf(run, Span(HALF_WIDTH - 1, HALF_WIDTH - 1), z), rows);
    }
}

void shell(Turtle tower, Palette palette, Layout layout) {
    int base = layout.base;
    int top = layout.top;
    int flip = layout.flip;
    tower.paint(palette.wall, square(HALF_WIDTH, riseOf(layout)));
    tower.paint(palette.trim, square(HALF_WIDTH, riseOf(layout)), Rhythm(STORY, floorMod(base, STORY), 1));
    windows(tower, Span(base + 1, base + flip), Rhythm(STORY, floorMod(base + 1, STORY), 2));
    windows(tower, Span(base + flip + 1, base + top - 1), Rhythm(STORY, floorMod(base + top - 2, STORY), 2));
    tower.paint(Material.none, square(INNER, roomOf(layout)));
    floors(tower, palette.floor, INNER, layout);
}

void floors(Turtle tower, Material material, int half, Layout layout) {
    tower.paint(material, square(half, Span(layout.base, layout.base)));
    tower.paint(material, square(half, Span(layout.base + layout.top, layout.base + layout.top)));
}

void deck(Turtle tower, Palette palette, int half, Layout layout) {
    tower.paint(Material.none, square(half, roomOf(layout)));
    floors(tower, palette.floor, half, layout);
}

void core(Turtle tower, Material material, Material band, Layout layout) {
    tower.paint(material, cells(WELL, WELL, riseOf(layout)));
    tower.paint(band, cells(WELL, WELL, riseOf(layout)), Rhythm(TIGHT.period, floorMod(layout.base, TIGHT.period), 1));
}

void ring(Turtle tower, Material material, int half, Span z, Rhythm rows) {
    tower.paint(material, boxOf(Span(-half, half - 1), Span(-half, -half), z), rows);
    tower.paint(material, boxOf(Span(-half, half - 1), Span(half - 1, half - 1), z), rows);
    tower.paint(material, boxOf(Span(-half, -half), Span(-half, half - 1), z), rows);
    tower.paint(material, boxOf(Span(half - 1, half - 1), Span(-half, half - 1), z), rows);
}

void spiral(Turtle tower, Palette palette, Layout layout) {
    tower.paint(Material.none, square(SPIRAL_HALF, roomOf(layout)));
    tower.paint(palette.wall, square(COLUMN_HALF, riseOf(layout)));
    ring(tower, materials.light, COLUMN_HALF, roomOf(layout), Rhythm(COLUMN_LAMP_EVERY, floorMod(layout.base + COLUMN_LAMP_EVERY / 2, COLUMN_LAMP_EVERY), 1));
}

void post(Turtle tower, Palette palette, int x, int y, Layout layout) {
    tower.paint(palette.trim, boxOf(Span(x, x), Span(y, y), riseOf(layout)));
    tower.paint(materials.light, boxOf(Span(x, x), Span(y, y), roomOf(layout)), Rhythm(PILLAR_LAMP_EVERY, floorMod(layout.base + PILLAR_LAMP_EVERY / 2, PILLAR_LAMP_EVERY), 1));
}

enum Pass : ubyte {
    shell,
    bore,
    floors,
    lamps,
}

double footSpread() {
    return FLIGHT_SPREAD;
}

double spreadFor(ref const Connection how) {
    if (how.pick == StylePick.forced && how.style == Style.straight) {
        return FLIGHT_SPREAD;
    } else {
        return 0;
    }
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

struct Marker {
    Marking marking;
    Knowing knowing;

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

Drawing laneAt(Drawing centre, double aside, double down) {
    return tiltedAside(besideAxis(centre, 1, down), QUARTER_TURN, aside);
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

void shellBetween(Drawing from, Drawing to, Material wall, double cell, ref Marker marker) {
    boxBetween(from, to, wall, sectionOf(-WALL_OUT - FLOOR_RADIUS, WALL_OUT + FLOOR_RADIUS, -CEILING_UP - FLOOR_RADIUS, FLOOR_DOWN + FLOOR_RADIUS), cell, BOTH_ENDS, marker);
}

double outerReach() {
    return sqrt(WALL_OUT * WALL_OUT + CEILING_UP * CEILING_UP) + FLOOR_RADIUS;
}

void boreBetween(Drawing from, Drawing to, double cell, ref Marker marker) {
    boxBetween(from, to, Material.none, sectionOf(-INSIDE_HALF, INSIDE_HALF, FLOOR_LEVEL - HEADROOM, FLOOR_LEVEL), cell, BOTH_ENDS, marker);
}

int risingOf(End end) {
    final switch (end) {
        case End.lower:
            return 1;
        case End.upper:
            return -1;
    }
}

Span upward(int level, End end, int from, int to) {
    return risenSpan(level, risingOf(end), from, to);
}

void fitDoor(Turtle door, int half, int level, End end, int plane, Material landing) {
    door.paint(Material.none, boxOf(Span(-half, -half), DOOR, upward(level, end, 1, DOOR_TOP)));
    layDoorstep(door, Doorstep(half, APRON_WIDTH, level, risingOf(end), plane, DOOR_TOP, APRON), landing);
}

void footing(Turtle tower, Material material, int half, int level, End end) {
    tower.fill(material, square(half, upward(level, end, -(half + APRON), -1)));
}

Layout layoutOf(Turtle site, ref const Risen risen, int upper, int lower) {
    int length = risen.edges * site.edgeCells();
    Drawing foot = towerOf(site, risen).openPen();
    int base = cellFrom(0, 1, surfaceCell(foot.relief())) + lower;
    int top = cellFrom(length, -1, surfaceCell(foot.forward(length).relief())) - upper - base;
    return Layout(base, top, length - risen.balance - base - 1);
}

double lorentzOf(Drawing a, size_t first, Drawing b, size_t second) {
    double product = -a.pen.frame[first + TIME_ROW] * b.pen.frame[second + TIME_ROW];
    foreach (row; 0 .. TIME_ROW) {
        product += a.pen.frame[first + row] * b.pen.frame[second + row];
    }
    return product;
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
    double kept = clamped(share, 0.0, 1.0);
    return kept * kept * (3 - 2 * kept);
}

double degreesOf(double radians) {
    return radians * HALF_TURN / PI;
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
            double gap = top.clearance();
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
                fillUnder(tread, palette.wall, TREAD_DEPTH, most, marker);
                break;
            case Pass.floors:
                lanes(tread, 1, materials.landing, TREAD_DEPTH, marker);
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

    Drawing centreAt(Station station) const {
        return besideAxis(floorAt(station), -1, FLOOR_LEVEL);
    }

    bool isWithinReach(Drawing at) const {
        return axisDistance(foot, at) + (outerReach() + FLIGHT_STEP) * cell <= reach;
    }

    bool isBlockedAt(Drawing at) const {
        return at.clearance() < lowerOf(heightOver(foot, at, cell), heightOver(other, at, cell)) - higherOf(0.0, at.relief()) - BLOCK_SLACK;
    }

    bool isNearerOwn(Drawing at) const {
        return heightOver(other, at, cell) - heightOver(foot, at, cell) >= DOOR_APART * edge;
    }
}

struct Landing {
    Station door;
    Stepping stepping;
}

struct Sweep {
    Piece[MOST_PIECES] pieces;
    uint count;
    Phase ended;
    Steps steps;
    Grounding ground;

    void add(Station station, Lay lay) {
        pieces[count] = Piece(ground.centreAt(station), lay);
        count += 1;
    }

    Stepping steppingTo(Station station) const {
        Drawing at = ground.centreAt(station);
        if (!ground.isWithinReach(at) || ground.isBlockedAt(at) || floorOverLand(at) < 0) {
            return Stepping.blocked;
        } else {
            return Stepping.open;
        }
    }

    Stepping levellingTo(Station station) const {
        Drawing at = ground.centreAt(station);
        double most = MOST_STEPS;
        if (!ground.isWithinReach(at) || ground.isBlockedAt(at) || floorOverLand(at) < -most) {
            return Stepping.blocked;
        } else {
            return Stepping.open;
        }
    }

    bool isNearLand(Station station) const {
        return floorOverLand(ground.centreAt(station)) <= levelDrop(station.slope) + LANDING_LOOK;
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
        while (stepping == Stepping.open && (piece < LANDING_PIECES || (piece < MOST_LANDING_PIECES && !isDoorAt(ground.centreAt(going))))) {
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
        Landing probe = landFrom(station, Recording.probed);
        Drawing door = ground.centreAt(probe.door);
        return probe.stepping == Stepping.open && floorOverLand(door) <= gap && ground.isNearerOwn(door) && isDoorAt(door);
    }

    bool isDoorAt(Drawing door) const {
        Steps leaving = stepsFrom(door);
        return leaving.footing == Footing.near && ground.isWithinReach(door.forward((leaving.count + 1) * TREAD_DEPTH)) && isSteppedOff(door, leaving);
    }

    void sweepFrom(Grounding chosen, Station crest) {
        ground = chosen;
        Station going = crest;
        ended = Phase.easing;
        if (steppingTo(going) == Stepping.blocked) {
            ended = Phase.blocked;
        }
        while (ended == Phase.easing) {
            if (count + LEVELLING_PIECES + MOST_LANDING_PIECES + 1 >= MOST_PIECES) {
                ended = Phase.blocked;
            } else if (isNearLand(going) && isLandingFrom(going, LANDING_GAP)) {
                landFrom(going, Recording.kept);
                ended = Phase.landed;
            } else {
                Station next = onward(going, going.slope, FLIGHT_STEP * ground.cell);
                if (steppingTo(next) == Stepping.open) {
                    add(going, Lay.flight);
                    going = next;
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

void sweepsOf(Turtle tower, int plane, ref Sweeps sweeps) {
    double cell = cellOf(tower);
    double reach = footSpread() * plane * cell;
    Drawing lower = tower.openPen();
    Drawing upper = tower.openPen().forward(plane).turn(HALF_TURN, 0);
    Station crest = crestOver(plane * cell / 2);
    sweeps.lower.sweepFrom(Grounding(lower, upper, QUARTER_TURN, cell, tower.edgeCells(), reach), crest);
    sweeps.upper.sweepFrom(Grounding(upper, lower, -QUARTER_TURN, cell, tower.edgeCells(), reach), crest);
}

void drawPiece(ref const Sweep sweep, uint index, Pass pass, Palette palette, double most, ref Marker marker) {
    Piece piece = sweep.pieces[index];
    Drawing next = sweep.pieces[index + 1].at;
    double cell = sweep.ground.cell;
    final switch (pass) {
        case Pass.bore:
            boreBetween(piece.at, next, cell, marker);
            break;
        case Pass.shell:
            shellBetween(piece.at, next, palette.wall, cell, marker);
            if (piece.lay == Lay.landing) {
                fillUnder(piece.at, palette.wall, FLIGHT_STEP, most, marker);
            }
            break;
        case Pass.floors:
            Overlap overlap;
            if (piece.lay == Lay.landing) {
                floorBetween(piece.at, next, materials.landing, palette.trim, cell, overlap, marker);
            } else {
                floorBetween(piece.at, next, palette.floor, palette.trim, cell, overlap, marker);
            }
            break;
        case Pass.lamps:
            if (index % LAMP_PIECES == 0) {
                laneBetween(piece.at, next, 0, -LAMP_UP, materials.light, LAMP_RADIUS, cell, marker);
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
    foreach (pass; Pass.min .. Pass.max + 1) {
        foreach (index; 0 .. sweeps.lower.count - 1) {
            drawPiece(sweeps.lower, index, cast(Pass) pass, palette, most, marker);
        }
        foreach (index; 0 .. sweeps.upper.count - 1) {
            drawPiece(sweeps.upper, index, cast(Pass) pass, palette, most, marker);
        }
        drawSteps(sweeps.lower, palette, cast(Pass) pass, most, marker);
        drawSteps(sweeps.upper, palette, cast(Pass) pass, most, marker);
    }
}

bool isKnownThrough(Palette palette, ref const Sweeps sweeps) {
    Marker probing = Marker(Marking.probed);
    mark(palette, sweeps, probing);
    return probing.knowing == Knowing.known;
}

void sweep(Palette palette, ref const Sweeps sweeps, Routing routing) {
    Marker drawing = Marker(Marking.drawn);
    mark(palette, sweeps, drawing);
    if (routing != Routing.unrouted) {
        routeSweeps(sweeps.lower, sweeps.upper);
    }
    if (routing == Routing.roundTrip) {
        routeSweeps(sweeps.upper, sweeps.lower);
    }
}

void slits(Turtle tower, Span z, Rhythm rows) {
    foreach (run; SLITS) {
        tower.paint(materials.window, boxOf(Span(-BROAD_HALF, -BROAD_HALF), run, z), rows);
        tower.paint(materials.window, boxOf(Span(BROAD_HALF - 1, BROAD_HALF - 1), run, z), rows);
        tower.paint(materials.window, boxOf(run, Span(-BROAD_HALF, -BROAD_HALF), z), rows);
        tower.paint(materials.window, boxOf(run, Span(BROAD_HALF - 1, BROAD_HALF - 1), z), rows);
    }
}

void hall(Turtle tower, Palette palette, Layout layout) {
    int base = layout.base;
    int top = layout.top;
    int flip = layout.flip;
    tower.paint(palette.wall, square(BROAD_HALF, riseOf(layout)));
    tower.paint(palette.trim, square(BROAD_HALF, riseOf(layout)), Rhythm(SLIT_EVERY, floorMod(base, SLIT_EVERY), 1));
    slits(tower, Span(base + 1, base + flip), Rhythm(SLIT_EVERY, floorMod(base + 2, SLIT_EVERY), SLIT_HEIGHT));
    slits(tower, Span(base + flip + 1, base + top - 1), Rhythm(SLIT_EVERY, floorMod(base + top - 1 - SLIT_HEIGHT, SLIT_EVERY), SLIT_HEIGHT));
    deck(tower, palette, BROAD_HALF - 1, layout);
    foreach (x; HALL_PILLAR_X) {
        foreach (y; HALL_PILLAR_Y) {
            post(tower, palette, x, y, layout);
        }
    }
}

Half lowerHalf(Layout layout) {
    return Half(Span(layout.base, layout.base + layout.flip), layout.base, End.lower);
}

Half upperHalf(Layout layout) {
    return Half(Span(layout.base + layout.flip + 1, layout.base + layout.top), layout.base + layout.top, End.upper);
}

Rhythm band(Half half, int row, int span) {
    final switch (half.end) {
        case End.lower:
            return Rhythm(STORY, floorMod(half.floor + row, STORY), span);
        case End.upper:
            return Rhythm(STORY, floorMod(half.floor - row - span + 1, STORY), span);
    }
}

Span roomsOf(Half half) {
    final switch (half.end) {
        case End.lower:
            return Span(half.z.low + 1, half.z.high);
        case End.upper:
            return Span(half.z.low, half.z.high - 1);
    }
}

int lengthOf(Half half) {
    return half.z.high - half.z.low;
}

Span levels(Half half, int from, int to) {
    final switch (half.end) {
        case End.lower:
            return Span(higherOf(half.z.low, half.floor + from), lowerOf(half.z.high, half.floor + to));
        case End.upper:
            return Span(higherOf(half.z.low, half.floor - to), lowerOf(half.z.high, half.floor - from));
    }
}

struct Aside {
    double x = 0;
    double y = 0;
}

Aside asideAt(double around, double reach) {
    double angle = around * PI / HALF_TURN;
    return Aside(reach * cos(angle), reach * sin(angle));
}

void disc(Turtle tower, Material material, Half half, Aside centre, double radius, int from, int to) {
    Span z = levels(half, from, to);
    if (z.low <= z.high) {
        Rows rows = discRows(tower.column(), centre.x, centre.y, radius);
        tower.fillRows(material, rows, z);
    }
}

int widthAt(int radius, int tall, int above) {
    double share = above / (tall + 0.5);
    return cast(int) floor(radius * sqrt(1 - share * share) + 0.5);
}

void blob(Turtle tower, Material material, Half half, Aside centre, int middle, int radius, int tall) {
    int from = -tall;
    while (from <= tall) {
        int wide = widthAt(radius, tall, from);
        int to = from;
        while (to < tall && widthAt(radius, tall, to + 1) == wide) {
            to += 1;
        }
        if (wide > 0) {
            disc(tower, material, half, centre, wide, middle + from, middle + to);
        }
        from = to + 1;
    }
}

void trunk(Turtle tower, Material bark, Half half) {
    Rows body = ringRows(TRUNK_COLUMN, 0, TRUNK_RADIUS);
    tower.paintRows(bark, body, half.z);
    Rows[TURN_TREADS] wedges = wedgeRows(TRUNK_COLUMN, TRUNK_RADIUS - FURROW_DEPTH, TRUNK_RADIUS);
    foreach (index, wedge; FURROWS) {
        tower.paintRows(materials.knot, wedges[wedge], half.z, Rhythm(FURROW_EVERY, floorMod(half.floor + 5 * cast(int) index, FURROW_EVERY), FURROW_SPAN));
    }
}

void roots(Turtle tower, Material bark, Half half) {
    double first = tower.rollUnit() * FULL_TURN;
    foreach (root; 0 .. ROOT_COUNT) {
        double around = first + root * FULL_TURN / ROOT_COUNT + (tower.rollUnit() - 0.5) * ROOT_WANDER;
        if (!isRootAtDoor(half, around)) {
            foreach (step; 0 .. ROOT_STEPS) {
                disc(tower, bark, half, asideAt(around, ROOT_OUT + step * ROOT_STEP), ROOT_RADIUS - step * ROOT_TAPER, 0, ROOT_HEIGHT - step);
            }
        }
    }
}

bool isRootAtDoor(Half half, double around) {
    double apart = fmod(fabs(around - HALF_TURN), FULL_TURN);
    if (apart > HALF_TURN) {
        apart = FULL_TURN - apart;
    }
    return half.end == End.lower && apart < ROOT_DOOR_CLEAR;
}

void bough(Turtle tower, Palette palette, Half half, double around, int away) {
    foreach (step; 0 .. BOUGH_STEPS) {
        double radius = BOUGH_RADIUS;
        if (step >= BOUGH_STEPS / 2) {
            radius = BOUGH_TIP;
        }
        disc(tower, palette.wall, half, asideAt(around + step * BOUGH_WANDER, BOUGH_OUT + step), radius, away + step, away + step + 1);
    }
    blob(tower, palette.trim, half, asideAt(around + BOUGH_WANDER, BOUGH_OUT + BOUGH_STEPS / 2), away + BOUGH_STEPS / 2 + 1, TWIG_LEAVES, 1);
    blob(tower, palette.trim, half, asideAt(around + BOUGH_STEPS * BOUGH_WANDER, BOUGH_OUT + BOUGH_STEPS), away + BOUGH_STEPS + 1, TIP_LEAVES, 2);
}

void boughs(Turtle tower, Palette palette, Half half) {
    int length = lengthOf(half);
    double around = tower.rollUnit() * FULL_TURN;
    int away = BOUGH_FIRST;
    while (away + CROWN_DEPTH < length) {
        bough(tower, palette, half, around, away);
        around += GOLDEN_ANGLE;
        away += BOUGH_EVERY;
    }
}

void crown(Turtle tower, Material leaves, Half half) {
    int length = lengthOf(half);
    if (length >= CROWN_LEAST) {
        blob(tower, leaves, half, Aside.init, length - CROWN_DEPTH, CROWN_RADIUS, CROWN_TALL);
        double first = tower.rollUnit() * FULL_TURN;
        foreach (lobe; 0 .. CROWN_LOBES) {
            double around = first + lobe * FULL_TURN / CROWN_LOBES;
            int sway = cast(int) floor((tower.rollUnit() - 0.5) * 2 * LOBE_SWAY);
            int radius = LOBE_LEAST + cast(int) tower.pick(LOBE_CHOICES);
            blob(tower, leaves, half, asideAt(around, LOBE_OUT), length - LOBE_DEPTH + sway, radius, LOBE_TALL);
        }
    }
}

void knots(Turtle tower, Span z, Rhythm rows) {
    tower.paint(Material.none, boxOf(KNOT, Span(-TRUNK_HALF, -HALF_WIDTH), z), rows);
    tower.paint(Material.none, boxOf(KNOT, Span(HALF_WIDTH - 1, TRUNK_HALF - 1), z), rows);
}

void lamp(Turtle tower, Half half) {
    if (half.end == End.lower) {
        int over = half.floor + DOOR_TOP + 1;
        tower.paint(materials.light, boxOf(Span(-TRUNK_HALF, -TRUNK_HALF), DOOR, Span(over, over)));
    }
}

void dress(Turtle tower, Dress dress, Palette palette, Half half) {
    final switch (dress) {
        case Dress.masonry:
            tower.paint(palette.wall, square(HALF_WIDTH, half.z));
            tower.paint(palette.trim, square(HALF_WIDTH, half.z), band(half, 0, 1));
            windows(tower, roomsOf(half), band(half, 1, 2));
            break;
        case Dress.trunk:
            crown(tower, palette.trim, half);
            boughs(tower, palette, half);
            roots(tower, palette.wall, half);
            trunk(tower, palette.wall, half);
            knots(tower, roomsOf(half), band(half, 1, 2));
            lamp(tower, half);
            break;
        case Dress.stairwell:
            tower.paint(palette.wall, square(HALF_WIDTH, half.z));
            tower.paint(palette.trim, square(HALF_WIDTH, half.z), band(half, STORY - 1, 1));
            break;
        case Dress.shelves:
            tower.paint(palette.wall, square(HALF_WIDTH, half.z));
            tower.paint(palette.trim, square(HALF_WIDTH, half.z), band(half, 1, 2));
            break;
    }
}

void paired(Turtle tower, Ends ends, Palette lower, Palette upper, Layout layout) {
    dress(tower, ends.lower, lower, lowerHalf(layout));
    dress(tower, ends.upper, upper, upperHalf(layout));
    tower.paint(Material.none, square(INNER, roomOf(layout)));
    tower.paint(lower.floor, square(INNER, Span(layout.base, layout.base)));
    tower.paint(upper.floor, square(INNER, Span(layout.base + layout.top, layout.base + layout.top)));
}

Palette dressedIn(Dress dress, Palette masonry) {
    final switch (dress) {
        case Dress.masonry:
            return masonry;
        case Dress.trunk:
            return materials.trunk;
        case Dress.stairwell:
            return materials.stairwell;
        case Dress.shelves:
            return materials.shelves;
    }
}

int firstPastFlip(Layout layout, int layer, int period) {
    return layout.flip + 1 + floorMod(layer - layout.flip - 1, period);
}

int lastBeforeFlip(Layout layout, int layer, int period) {
    return layout.flip - floorMod(layout.flip - layer, period);
}

void climb(Turtle tower, Stair stair, Material lower, Material upper, Layout layout) {
    int base = layout.base;
    int top = layout.top;
    int period = stair.course.period;
    foreach (position; 0 .. period) {
        const(Step)* step = &stair.course.steps[position];
        int below = position - stair.phase;
        int above = below + stair.gap;
        int last = lastBeforeFlip(layout, below, period);
        int first = firstPastFlip(layout, above, period);
        foreach (part; step.parts[0 .. step.partCount]) {
            if (last >= 0) {
                tower.paint(lower, boxOf(part.x, part.y, Span(base, base + last)), Rhythm(period, floorMod(base + below - 1, period), 2));
            }
            if (first <= top) {
                tower.paint(upper, boxOf(part.x, part.y, Span(base + first, base + top)), Rhythm(period, floorMod(base + above, period), 2));
            }
        }
    }
}

void pad(Turtle door, int half, int floor, Material material) {
    door.paint(material, boxOf(Span(-half, -half + PAD_DEPTH - 1), PAD_WIDTH, Span(floor, floor)));
}

struct Landfall {
    int position;
    int gate;
    Turtle door;
}

Turtle facing(Turtle tower, Gate gate) {
    Turtle door = tower;
    foreach (_; 0 .. quartersOf(gate)) {
        door = door.rollRight();
    }
    return door;
}

Landfall lowerLandfall(Turtle tower, Stair stair) {
    int position = stair.positionBelow(0);
    int gate = position;
    while (stair.course.stepAt(gate).gate == Gate.none) {
        gate -= 1;
    }
    return Landfall(position, gate, facing(tower, stair.course.stepAt(gate).gate));
}

Landfall upperLandfall(Turtle tower, Stair stair, Layout layout) {
    int position = stair.positionAbove(layout.top);
    int gate = position;
    while (stair.course.stepAt(gate).gate == Gate.none) {
        gate += 1;
    }
    return Landfall(position, gate, facing(tower, stair.course.stepAt(gate).gate));
}

void walkOn(Turtle tower, ref const Step step, int z) {
    foreach (at; step.walk[0 .. step.walkCount]) {
        tower.stop(at.x, at.y, z);
    }
}

void walkBack(Turtle tower, ref const Step step, int z) {
    foreach_reverse (at; step.walk[0 .. step.walkCount]) {
        tower.stop(at.x, at.y, z);
    }
}

void stopAt(Turtle tower, Offset at, int z) {
    tower.stop(at.x, at.y, z);
}

int highestBelow(Layout layout) {
    return layout.flip - FLIP_SLACK;
}

int firstAbove(Stair stair, Layout layout) {
    return firstPastFlip(layout, highestBelow(layout) + 1 + stair.gap, stair.course.period);
}

int lowestReturn(Stair stair, Layout layout) {
    final switch (stair.crossing) {
        case Crossing.leap:
            return layout.flip + FLIP_SLACK + 1;
        case Crossing.tunnel:
            return firstAbove(stair, layout) + 1;
    }
}

int resumedBelow(Stair stair, Layout layout) {
    final switch (stair.crossing) {
        case Crossing.leap:
            return lastBeforeFlip(layout, layout.flip + FLIP_SLACK - stair.gap, stair.course.period);
        case Crossing.tunnel:
            return highestBelow(layout) - 1;
    }
}

void route(Turtle tower, Stair stair, Layout layout) {
    const(Course)* course = stair.course;
    int base = layout.base;
    int top = layout.top;
    Landfall start = lowerLandfall(tower, stair);
    start.door.stop(-stair.half - DOOR_STAND, 0, base + 1);
    start.door.stop(DOOR_STAND - stair.half, 0, base + 1);
    stopAt(tower, course.stepAt(start.gate).departure(), base + 1);
    foreach (position; start.gate + 1 .. start.position + 1) {
        walkOn(tower, course.stepAt(position), base + 1);
    }
    foreach (layer; 1 .. highestBelow(layout) + 1) {
        walkOn(tower, course.stepAt(stair.positionBelow(layer)), base + layer + 1);
    }
    foreach (layer; firstAbove(stair, layout) .. top + 1) {
        walkOn(tower, course.stepAt(stair.positionAbove(layer)), base + layer);
    }
    Landfall end = upperLandfall(tower, stair, layout);
    foreach (position; end.position + 1 .. end.gate) {
        walkOn(tower, course.stepAt(position), base + top);
    }
    if (end.gate != end.position) {
        stopAt(tower, course.stepAt(end.gate).arrival(), base + top);
    }
    end.door.stop(DOOR_STAND - stair.half, 0, base + top);
    end.door.stop(-stair.half - OUTSIDE_STAND, 0, base + top);
}

void routeBack(Turtle tower, Stair stair, Layout layout) {
    const(Course)* course = stair.course;
    int base = layout.base;
    int top = layout.top;
    Landfall end = upperLandfall(tower, stair, layout);
    end.door.stop(DOOR_STAND - stair.half, 0, base + top);
    if (end.gate != end.position) {
        stopAt(tower, course.stepAt(end.gate).arrival(), base + top);
    }
    foreach_reverse (position; end.position + 1 .. end.gate) {
        walkBack(tower, course.stepAt(position), base + top);
    }
    int lowest = lowestReturn(stair, layout);
    foreach_reverse (layer; lowest .. top + 1) {
        walkBack(tower, course.stepAt(stair.positionAbove(layer)), base + layer);
    }
    foreach_reverse (layer; 1 .. resumedBelow(stair, layout) + 1) {
        walkBack(tower, course.stepAt(stair.positionBelow(layer)), base + layer + 1);
    }
    Landfall start = lowerLandfall(tower, stair);
    foreach_reverse (position; start.gate + 1 .. start.position + 1) {
        walkBack(tower, course.stepAt(position), base + 1);
    }
    stopAt(tower, course.stepAt(start.gate).departure(), base + 1);
    start.door.stop(DOOR_STAND - stair.half, 0, base + 1);
    start.door.stop(-stair.half - DOOR_STAND, 0, base + 1);
}

Ground groundOf(KindTag tag) {
    const(Ground)[] grounds = materials.grounds.slice();
    size_t index = 0;
    while (index < grounds.length && !(tag.exists && grounds[index].tag.tag == tag.value)) {
        index += 1;
    }
    if (index < grounds.length) {
        return grounds[index];
    } else {
        return Ground(Named.init, OPEN_GROUND, Bridge.built);
    }
}

Style chosenStyle(Turtle site, ref const Risen risen, uint upperTag, Connection how) {
    if (how.pick == StylePick.forced) {
        return how.style;
    } else {
        Style rolled = styleOf(risen.lower, upperTag, site.probeHash(SitePart.vertex));
        if (rolled == Style.straight && (risen.edges > MOST_FLIGHT_EDGES || probeRisingAlong(site, risen))) {
            return Style.spiral;
        } else {
            return rolled;
        }
    }
}

bool probeRisingAlong(Turtle site, ref const Risen risen) {
    Turtle along = towerOf(site, risen).forward(risen.edges).right();
    return along.forward(1).probeRising().exists || along.forward(2).probeRising().exists;
}

bool hasRoomToClimb(Layout layout) {
    return layout.flip >= 1 && layout.flip <= layout.top - 2;
}

void connect(Turtle site, ref const Risen risen, uint upperTag, Connection how) {
    Ground upper = groundOf(KindTag.of(upperTag));
    Ground lower = groundOf(risen.lower);
    Connection chosen = how;
    if (upper.bridge == Bridge.hidden) {
        chosen = Connection.forced(Style.hidden, how.routing);
    }
    if (upper.bridge != Bridge.none && lower.bridge == Bridge.built) {
        Layout layout = layoutOf(site, risen, upper.level + upper.above, lower.level + lower.leaving);
        if (hasRoomToClimb(layout)) {
            bridge(site, risen, upperTag, chosen, layout, Ends(lower.dress, upper.dress));
        }
    }
}

bool probeOwnsFoot(Turtle face, ref const Risen risen) {
    ulong foot = Turtle(face.api, risen.foot).probeHash(SitePart.vertex);
    foreach (corner; cornersOf(face)) {
        if (corner.probeHash(SitePart.vertex) == foot && corner.probeOwns(SitePart.vertex)) {
            return true;
        }
    }
    return false;
}

void footTile(const(Api)* api, Site foot, const(Risen)* risen, const(void)* data) {
    connect(Turtle(api, foot), *risen, risen.tag.value, dataOf!Connection(data));
}

Turtle towerOf(Turtle site, ref const Risen risen) {
    return site.pitchUp().rollRight().forward(risen.edges).pitchUp().pitchUp().rollRight();
}

void bridge(Turtle site, ref const Risen risen, uint upperTag, Connection how, Layout layout, Ends ends) {
    Style style = chosenStyle(site, risen, upperTag, how);
    Palette palette = materials.palettes.items[site.pick(materials.palettes.count)];
    if (style == Style.straight) {
        Sweeps sweeps;
        sweepsOf(towerOf(site, risen), risen.edges * site.edgeCells(), sweeps);
        if (sweeps.isLanded() && isKnownThrough(palette, sweeps)) {
            sweep(palette, sweeps, how.routing);
        } else {
            climbingBridge(site, risen, Style.spiral, palette, how, layout, ends);
        }
    } else {
        climbingBridge(site, risen, style, palette, how, layout, ends);
    }
}

void climbingBridge(Turtle site, ref const Risen risen, Style style, Palette chosen, Connection how, Layout layout, Ends ends) {
    Palette palette = chosen;
    if (style == Style.hidden) {
        palette = materials.hidden;
    }
    Palette above = palette;
    if (style == Style.paired) {
        above = dressedIn(ends.upper, materials.palettes.items[site.pick(materials.palettes.count)]);
        palette = dressedIn(ends.lower, palette);
    }
    Stair stair = stairOf(style, layout);
    Turtle tower = towerOf(site, risen);
    int plane = risen.edges * site.edgeCells();
    if (plane < layout.base + layout.top) {
        tower.paint(Material.none, square(stair.half, Span(plane, layout.base + layout.top - 1)));
    }
    final switch (style) {
        case Style.tower:
            shell(tower, palette, layout);
            break;
        case Style.spiral:
            spiral(tower, palette, layout);
            floors(tower, palette.floor, SPIRAL_HALF, layout);
            break;
        case Style.straight:
            assert(false);
        case Style.hall:
            hall(tower, palette, layout);
            break;
        case Style.hidden:
            tower.paint(palette.wall, square(stair.half, riseOf(layout)));
            deck(tower, palette, stair.half - 1, layout);
            break;
        case Style.paired:
            paired(tower, ends, palette, above, layout);
            break;
    }
    climb(tower, stair, palette.floor, above.floor, layout);
    if (stair.course is &TIGHT) {
        tower.paint(above.floor, cells(WELL, WELL, Span(layout.base + layout.flip + WELL_CATCH, layout.base + layout.flip + WELL_CATCH + 1)));
    }
    if (style == Style.hidden) {
        core(tower, palette.trim, palette.trim, layout);
    }
    Material landing = materials.landing;
    if (style == Style.hidden) {
        landing = palette.floor;
    }
    Turtle lowerDoor = lowerLandfall(tower, stair).door;
    Turtle upperDoor = upperLandfall(tower, stair, layout).door;
    if (style == Style.spiral) {
        pad(lowerDoor, stair.half, layout.base, palette.floor);
        pad(upperDoor, stair.half, layout.base + layout.top, above.floor);
    }
    footing(tower, palette.wall, stair.half, layout.base, End.lower);
    footing(tower, above.wall, stair.half, layout.base + layout.top, End.upper);
    fitDoor(lowerDoor, stair.half, layout.base, End.lower, 0, landing);
    fitDoor(upperDoor, stair.half, layout.base + layout.top, End.upper, plane, landing);
    if (how.routing != Routing.unrouted) {
        route(tower, stair, layout);
    }
    if (how.routing == Routing.roundTrip) {
        routeBack(tower, stair, layout);
    }
}
