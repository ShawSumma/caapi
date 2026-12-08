module plugins.connector.connector;

import core.stdc.math : atan2, cos, exp, floor, sin, sqrt;
import plugins.api.api : Api, Box, KindTag, Material, Rhythm, Risen, Site, SitePart, Span, dataOf;
import plugins.api.binding : List, Named, bound;
import plugins.api.content : Content;
import plugins.connector.course : Course, GRAND, Gate, IMPERIAL, Step, TIGHT, quartersOf;
import plugins.turtle.turtle : Drawing, FULL_TURN, GOLDEN_ANGLE, HALF_TURN, Offset, PI, QUARTER_TURN, Rows, TURN_TREADS, Turtle, boxOf, cornersOf, discRows, floorMod, higherOf, lowerOf, mixed, ringRows, wedgeRows;

enum int STORY = 4;
enum int HALF_WIDTH = 4;
enum int BROAD_HALF = 10;
enum int INNER = HALF_WIDTH - 1;
enum int FLIP_SLACK = 2;
enum int TUNNEL_GAP = 5;
enum int SPIRAL_HALF = 9;
enum int DOOR_TOP = 3;
enum int APRON = 2;
enum double FLIGHT_SLOPE = 33;
enum double FLIGHT_STEP = 2;
enum double CREST_SHARE = 0.3;
enum uint CREST_STEPS = 6;
enum double FLIGHT_SPREAD = 0.95;
enum uint MOST_FLIGHT_EDGES = 3;
enum uint MOST_FLIGHT_STEPS = 96;
enum double BLEND_EDGES = 0.14;
enum double FLIGHT_OUTER = 5.5;
enum double FLIGHT_INNER = 4;
enum double FLOOR_DOWN = 3;
enum double FLOOR_RADIUS = 1;
enum double FLOOR_LEVEL = FLOOR_DOWN - FLOOR_RADIUS;
immutable double[6] FLOOR_LANES = [-2.5, -1.5, -0.5, 0.5, 1.5, 2.5];
enum double DOOR_RUN = 8;
enum double STAND_LIFT = 1.8;
enum double DOOR_STAND_IN = 2;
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
enum int APPROACH = 6;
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
enum Span KNOT = Span(-1, 0);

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

enum Relief : ubyte {
    flat,
    rough,
}

struct Ends {
    Dress lower;
    Dress upper;
    Relief lowerRelief;
    Relief upperRelief;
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
    Relief relief;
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
    walls,
    bore,
    floors,
}

Drawing crestOf(Turtle tower, Layout layout) {
    return tower.openPen().forward((layout.base + layout.top) / 2.0).turn(QUARTER_TURN, 0).forward(CREST_SHARE * layout.top).turn(-QUARTER_TURN, 0);
}

double balanceShift(Layout layout) {
    return 2.0 * (layout.base + layout.flip + 1) - (layout.base + layout.top);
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

double liftSign(Drawing pen) {
    if (pen.turn(1, 0).rise() > pen.rise()) {
        return 1;
    } else {
        return -1;
    }
}

Drawing besideAxis(Drawing axis, double sign, double away) {
    return axis.turn(-sign * QUARTER_TURN, 0).forward(away).turn(sign * QUARTER_TURN, 0);
}

void flightPiece(Drawing axis, double sign, Pass pass, Palette palette, Material floor, double length) {
    final switch (pass) {
        case Pass.walls:
            axis.limbBuilt(palette.wall, length, FLIGHT_OUTER, FLIGHT_OUTER);
            break;
        case Pass.bore:
            axis.limbBuilt(Material.none, length + FLIGHT_OUTER - FLIGHT_INNER, FLIGHT_INNER, FLIGHT_INNER);
            break;
        case Pass.floors:
            Drawing under = besideAxis(axis, sign, FLOOR_DOWN);
            foreach (lane; FLOOR_LANES) {
                under.turn(0, QUARTER_TURN).forward(lane).turn(0, -QUARTER_TURN).limbBuilt(floor, length, FLOOR_RADIUS, FLOOR_RADIUS);
            }
            break;
    }
}

struct Mirrored {
    Drawing upper;
    Drawing lower;

    static Mirrored of(Drawing crest) {
        return Mirrored(crest, crest.turn(HALF_TURN, 0));
    }

    Mirrored turned(double yaw) const {
        return Mirrored(upper.turn(yaw, 0), lower.turn(-yaw, 0));
    }

    double blendedRise(double blend, double shift) const {
        double own = upper.rise() * PI / HALF_TURN;
        double other = lower.rise() * PI / HALF_TURN;
        double nearer = 1 / (1 + exp((upper.height() - lower.height() + shift) / blend));
        double along = nearer * sin(own) + (1 - nearer) * sin(other);
        double lifted = nearer * cos(own) + (1 - nearer) * cos(other);
        return atan2(along, lifted) * HALF_TURN / PI;
    }

    Mirrored forward(double cells) const {
        return Mirrored(upper.forward(cells), lower.forward(cells));
    }
}

struct Curve {
    Drawing crest;
    double sign;
    double blend;
    double shift;

    Mirrored leveled(Mirrored at, double slope) const {
        return at.turned(sign * (slope - at.blendedRise(blend, shift)));
    }

    Mirrored sloped(Mirrored at, uint step) const {
        return leveled(at, -FLIGHT_SLOPE * lowerOf(step, CREST_STEPS) / CREST_STEPS);
    }
}

struct Flight {
    Drawing[MOST_FLIGHT_STEPS + 1][End.max + 1] pieces;
    uint[End.max + 1] steps;
    double sign = 1;

    void lay(Drawing crest, double blend, double shift) {
        sign = liftSign(crest);
        layEnd(End.upper, Curve(crest, sign, blend, shift));
        layEnd(End.lower, Curve(crest, sign, blend, -shift));
    }

    void layEnd(End end, Curve curve) {
        Mirrored at = Mirrored.of(curve.crest);
        while (at.upper.height() > FLOOR_LEVEL && steps[end] < MOST_FLIGHT_STEPS) {
            Mirrored piece = curve.sloped(at, steps[end]);
            pieces[end][steps[end]] = sideOf(piece, end);
            steps[end] += 1;
            at = piece.forward(FLIGHT_STEP);
        }
        pieces[end][steps[end]] = sideOf(curve.leveled(at, 0), end);
    }

    static Drawing sideOf(Mirrored at, End end) {
        final switch (end) {
            case End.upper:
                return at.upper;
            case End.lower:
                return at.lower;
        }
    }

    double signAt(End end) const {
        final switch (end) {
            case End.upper:
                return sign;
            case End.lower:
                return -sign;
        }
    }

    Drawing pieceAt(End end, uint step) const {
        return pieces[end][step];
    }

    Drawing doorAt(End end) const {
        return pieces[end][steps[end]];
    }

    void draw(Pass pass, Palette palette) const {
        foreach (end; End.min .. End.max + 1) {
            foreach (step; 0 .. steps[end]) {
                flightPiece(pieceAt(cast(End) end, step), signAt(cast(End) end), pass, palette, palette.floor, FLIGHT_STEP);
            }
            flightPiece(doorAt(cast(End) end), signAt(cast(End) end), pass, palette, materials.landing, DOOR_RUN);
        }
    }

    uint stops() const {
        return steps[End.lower] + steps[End.upper] + 4;
    }

    Drawing stopAt(uint index) const {
        uint below = steps[End.lower];
        if (index == 0) {
            return doorAt(End.lower).forward(DOOR_RUN - DOOR_STAND_IN).turn(HALF_TURN, 0);
        } else if (index == 1) {
            return doorAt(End.lower).turn(HALF_TURN, 0);
        } else if (index < below + 2) {
            return pieceAt(End.lower, below + 1 - index).turn(HALF_TURN, 0);
        } else if (index < stops() - 2) {
            return pieceAt(End.upper, index - below - 2);
        } else if (index == stops() - 2) {
            return doorAt(End.upper);
        } else {
            return doorAt(End.upper).forward(DOOR_RUN - DOOR_STAND_IN);
        }
    }
}

void standOver(Drawing axis, double sign) {
    besideAxis(axis, sign, FLOOR_LEVEL - STAND_LIFT).stop();
}

void straight(Turtle tower, Palette palette, Layout layout, Routing routing) {
    Drawing crest = crestOf(tower, layout);
    Flight flight;
    flight.lay(crest, BLEND_EDGES * tower.edgeCells(), balanceShift(layout));
    if (flight.steps[End.upper] == MOST_FLIGHT_STEPS || flight.steps[End.lower] == MOST_FLIGHT_STEPS) {
        tower.fail("a curved flight did not come down to its ground");
    }
    flight.draw(Pass.walls, palette);
    flight.draw(Pass.bore, palette);
    flight.draw(Pass.floors, palette);
    if (routing != Routing.unrouted) {
        foreach (index; 0 .. flight.stops()) {
            standOver(flight.stopAt(index), flight.signAt(End.upper));
        }
    }
    if (routing == Routing.roundTrip) {
        foreach_reverse (index; 0 .. flight.stops()) {
            standOver(flight.stopAt(index), flight.signAt(End.upper));
        }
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
        foreach (step; 0 .. ROOT_STEPS) {
            disc(tower, bark, half, asideAt(around, ROOT_OUT + step * ROOT_STEP), ROOT_RADIUS - step * ROOT_TAPER, 0, ROOT_HEIGHT - step);
        }
    }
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

void approach(Turtle door, int half, int floor, End end) {
    int most = lowerOf(APPROACH, door.column().high + 1 - half - APRON);
    foreach (away; 1 .. most + 1) {
        Span x = Span(-half - APRON - away, -half - APRON - away);
        final switch (end) {
            case End.lower:
                door.paint(Material.none, boxOf(x, APRON_WIDTH, Span(floor + away + 1, floor + away + DOOR_TOP)));
                break;
            case End.upper:
                door.paint(Material.none, boxOf(x, APRON_WIDTH, Span(floor - away - DOOR_TOP, floor - away - 1)));
                break;
        }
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

void doorway(Turtle tower, int half, int floor, Span room, Material landing) {
    Span apron = Span(-half - APRON, -half - 1);
    tower.paint(Material.none, boxOf(Span(-half, -half), DOOR, room));
    tower.paint(landing, boxOf(apron, APRON_WIDTH, Span(floor, floor)));
    tower.paint(Material.none, boxOf(apron, APRON_WIDTH, room));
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

Layout layoutOf(Turtle site, ref const Risen risen, int upper, int lower) {
    int length = risen.edges * site.edgeCells();
    int base = lower - 1;
    return Layout(base, length - upper - base, length - risen.balance - base - 1);
}

bool probeRisingAlong(Turtle site, ref const Risen risen) {
    Turtle along = towerOf(site, risen).forward(risen.edges).right();
    return along.forward(1).probeRising().exists || along.forward(2).probeRising().exists;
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

void connect(Turtle site, ref const Risen risen, uint upperTag, Connection how) {
    Ground upper = groundOf(KindTag.of(upperTag));
    Ground lower = groundOf(risen.lower);
    Connection chosen = how;
    if (upper.bridge == Bridge.hidden) {
        chosen = Connection.forced(Style.hidden, how.routing);
    }
    if (upper.bridge != Bridge.none && lower.bridge == Bridge.built) {
        bridge(site, risen, upperTag, chosen, layoutOf(site, risen, upper.level + upper.above, lower.level + lower.leaving), Ends(lower.dress, upper.dress, lower.relief, upper.relief));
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
        straight(towerOf(site, risen), palette, layout, how.routing);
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
    doorway(lowerDoor, stair.half, layout.base, Span(layout.base + 1, layout.base + DOOR_TOP), landing);
    doorway(upperDoor, stair.half, layout.base + layout.top, Span(layout.base + layout.top - DOOR_TOP, layout.base + layout.top - 1), landing);
    if (ends.lowerRelief == Relief.rough) {
        approach(lowerDoor, stair.half, layout.base, End.lower);
    }
    if (ends.upperRelief == Relief.rough) {
        approach(upperDoor, stair.half, layout.base + layout.top, End.upper);
    }
    if (how.routing != Routing.unrouted) {
        route(tower, stair, layout);
    }
    if (how.routing == Routing.roundTrip) {
        routeBack(tower, stair, layout);
    }
}
