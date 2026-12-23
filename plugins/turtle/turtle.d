module plugins.turtle.turtle;

import core.stdc.math : acosh, atan2, ceil, fabs, floor;
import contract.api : Api, Structure;
import contract.grounds : Risen;
import contract.material : Material, Surface;
import contract.site : Box, ColumnCell, Cover, Down, Extent, Limb, Pen, Pull, Repeat, Rhythm, Section, Site, SitePart, Span, Spin, Spot, Turn, Turning, Weight, ZoneTurn;
import contract.tags : KindTag, RoomTag, TAG_MIX;
import plugins.turtle.lorentz : minkowski;

enum double PI = 3.14159265358979323846;
enum string SKY_LOOK = "base:sky";
enum double GOLDEN_ANGLE = 137.5;
enum double QUARTER_TURN = 90;
enum double HALF_TURN = 180;
enum double FULL_TURN = 360;
enum double RADIANS_PER_DEGREE = PI / HALF_TURN;
enum double DEGREES_PER_RADIAN = HALF_TURN / PI;
enum int TURN_TREADS = 24;
enum int STORY = 4;
enum uint MOST_ROWS = 48;
enum Rhythm EVERY_HEIGHT = Rhythm(0, 0, 0, Repeat.always);
enum uint PERCENT = 100;
enum uint FACE_CORNERS = 5;
enum uint EDGE_FACES = 4;
enum int PORT = 4;
enum ulong MIX = TAG_MIX;
enum uint MIX_SHIFT = 24;
enum uint UNIT_STEPS = 1 << 24;
enum uint UNIT_SHIFT = 40;
enum uint FOLD_SHIFT = 31;
enum size_t MOST_HASHES = 1024;
enum size_t TIME_ROW = 3;
enum size_t TIME_COLUMN = 4 * TIME_ROW;
enum int WELL_EDGES = 2;
enum int MOST_WELL_EDGES = 5;
enum int TRUNK_EDGES = 3;
enum double WELL_SLACK = 0.02;
enum double WELL_LOWEST = -1;
enum double WELL_HIGHEST = 6;
enum double VERTICAL_SLACK = 0.5;
enum double UPRIGHT_ELEVATION = 89;
enum int TREAD_DEPTH = 2;

ulong mixed()(ulong hash, ulong salt) {
    return ((hash ^ salt) * MIX) >> MIX_SHIFT;
}

double roll()(ulong hash, ulong salt) {
    return (mixed(hash, salt) % PERCENT) / cast(double) PERCENT;
}

pragma(inline, true) ulong hashed(ulong hash, ulong salt) {
    ulong value = (hash ^ salt) * MIX;
    value ^= value >> FOLD_SHIFT;
    value *= MIX;
    value ^= value >> FOLD_SHIFT;
    return value;
}

pragma(inline, true) double unitOf(ulong hash, ulong salt) {
    return (hashed(hash, salt) >> UNIT_SHIFT) / cast(double) UNIT_STEPS;
}

double between(ulong hash, ulong salt, double low, double high) {
    return low + (high - low) * unitOf(hash, salt);
}

enum Found : ubyte {
    none,
    some,
}

struct Cell {
    int x;
    int y;
}

struct Offset {
    float x;
    float y;
}

Box boxOf(Span x, Span y, Span z) {
    return Box(ColumnCell(x.low, y.low, z.low), ColumnCell(x.high, y.high, z.high));
}

Box alongLine(Span x, Span y) {
    return Box(ColumnCell(x.low, y.low, 0), ColumnCell(x.high, y.high, 0), Extent.endless);
}

int floorDiv()(int value, int divisor) {
    int quotient = value / divisor;
    if (value % divisor != 0 && (value < 0) != (divisor < 0)) {
        return quotient - 1;
    } else {
        return quotient;
    }
}

int floorMod()(int value, int divisor) {
    int remainder = value % divisor;
    if (remainder < 0) {
        return remainder + divisor;
    } else {
        return remainder;
    }
}

T lowerOf(T)(T a, T b) {
    if (a < b) {
        return a;
    } else {
        return b;
    }
}

T higherOf(T)(T a, T b) {
    if (a > b) {
        return a;
    } else {
        return b;
    }
}

T clamped(T)(T value, T low, T high) {
    if (value < low) {
        return low;
    } else if (value > high) {
        return high;
    } else {
        return value;
    }
}

struct Tread {
    Span x;
    Span y;
}

struct Switchback {
    Span near;
    Span far;
    int from;
    int treads;

    int period() const {
        return 2 * (treads + 1);
    }

    Span landing() const {
        return Span(near.low, far.high);
    }

    Span along(int tread) const {
        int low = from + TREAD_DEPTH * tread;
        return Span(low, low + TREAD_DEPTH - 1);
    }

    Span run() const {
        return Span(along(-1).low, along(treads).high);
    }

    Tread treadAt(int index) const {
        int at = floorMod(index, period());
        if (at == 0) {
            return Tread(landing(), along(-1));
        } else if (at <= treads) {
            return Tread(near, along(at - 1));
        } else if (at == treads + 1) {
            return Tread(landing(), along(treads));
        } else {
            return Tread(far, along(period() - 1 - at));
        }
    }
}

Span negated(Span span) {
    return Span(-span.high - 1, -span.low - 1);
}

Rhythm treadRhythm(int treads, int index, int descended) {
    return Rhythm(treads, floorMod(index - descended, treads), 1);
}

int middleCell(Span span) {
    return floorDiv(span.low + span.high, 2);
}

int width(Span span) {
    return span.high - span.low + 1;
}

float middle(Span span) {
    return (span.low + span.high + 1) / 2.0f;
}

bool isWithin(float at, Span span) {
    return !(at < span.low) && at < span.high + 1;
}

pragma(inline, true) double smoothed(double share) {
    return share * share * (3 - 2 * share);
}

int signOf(double value) {
    if (value < 0) {
        return -1;
    } else {
        return 1;
    }
}

struct Row {
    int y;
    Span x;
}

struct Rows {
    Row[MOST_ROWS] items;
    uint count;

    void add(int x, int y) {
        if (count > 0 && items[count - 1].y == y && items[count - 1].x.high == x - 1) {
            items[count - 1].x.high = x;
        } else {
            items[count] = Row(y, Span(x, x));
            count += 1;
        }
    }

    const(Row)[] slice() const return {
        return items[0 .. count];
    }
}

bool isInRing(int x, int y, double inner, double outer) {
    double across = x + 0.5;
    double along = y + 0.5;
    double squared = across * across + along * along;
    return squared >= inner * inner && squared < outer * outer;
}

Rows ringRows(Span column, double inner, double outer) {
    Rows rows;
    foreach (y; column.low .. column.high + 1) {
        foreach (x; column.low .. column.high + 1) {
            if (isInRing(x, y, inner, outer)) {
                rows.add(x, y);
            }
        }
    }
    return rows;
}

uint wedgeAt(int cellX, int cellY) {
    double turns = atan2(cellY + 0.5, cellX + 0.5) / (2 * PI);
    if (turns < 0) {
        turns += 1;
    }
    return lowerOf(cast(uint)(turns * TURN_TREADS), TURN_TREADS - 1);
}

Rows[TURN_TREADS] wedgeRows(Span column, double inner, double outer) {
    Rows[TURN_TREADS] wedges;
    foreach (y; column.low .. column.high + 1) {
        foreach (x; column.low .. column.high + 1) {
            if (isInRing(x, y, inner, outer)) {
                wedges[wedgeAt(x, y)].add(x, y);
            }
        }
    }
    return wedges;
}

Rows discRows(Span column, double centreX, double centreY, double radius) {
    Rows rows;
    foreach (y; column.low .. column.high + 1) {
        foreach (x; column.low .. column.high + 1) {
            double across = x + 0.5 - centreX;
            double along = y + 0.5 - centreY;
            if (across * across + along * along < radius * radius) {
                rows.add(x, y);
            }
        }
    }
    return rows;
}

enum Along : ubyte {
    x,
    y,
}

enum Side : ubyte {
    xLow,
    yLow,
    xHigh,
    yHigh,
}

immutable Side[4] SIDES = [Side.xLow, Side.yLow, Side.xHigh, Side.yHigh];

Box line(Along along, Span span, Span z) {
    if (along == Along.x) {
        return boxOf(span, Span(0, 0), z);
    } else {
        return boxOf(Span(0, 0), span, z);
    }
}

void grass(Turtle face, Material material) {
    foreach (corner; cornersOf(face)) {
        Span whole = Span(0, corner.column().high);
        upright(corner).paint(material, boxOf(whole, whole, Span(-1, -1)));
    }
}

void lawn(const(Api)* api, Site face, ref const Risen risen, ref const Material material) {
    grass(Turtle(api, face), material);
}

Turtle upright(Turtle site) {
    return site.pitchUp().rollRight();
}

Turtle[FACE_CORNERS] cornersOf(Turtle face) {
    Turtle[FACE_CORNERS] corners;
    Turtle corner = face;
    foreach (index; 0 .. FACE_CORNERS) {
        corners[index] = corner;
        corner = corner.forward(1).right();
    }
    return corners;
}

ulong strongestAround(Turtle face) {
    ulong strongest = face.probeHash(SitePart.face);
    foreach (corner; cornersOf(face)) {
        strongest = higherOf(corner.left().probeHash(SitePart.face), strongest);
    }
    return strongest;
}

enum Around : ubyte {
    rolled,
    turned,
}

struct Hashed {
    Turtle[EDGE_FACES] turtles;
    ulong[EDGE_FACES] hashes;
    uint least;

    Turtle lowest() const {
        return turtles[least];
    }
}

Hashed hashedAround(Turtle start, Around way) {
    Hashed found;
    Turtle at = start;
    foreach (index; 0 .. EDGE_FACES) {
        found.turtles[index] = at;
        found.hashes[index] = at.probeHash(SitePart.face);
        if (found.hashes[index] < found.hashes[found.least]) {
            found.least = index;
        }
        if (index + 1 < EDGE_FACES) {
            final switch (way) {
                case Around.rolled:
                    at = at.rollRight();
                    break;
                case Around.turned:
                    at = at.right();
                    break;
            }
        }
    }
    return found;
}

Turtle settled(Turtle start) {
    return hashedAround(start, Around.rolled).lowest();
}

enum int WELL_TREADS = 6;
enum Span WELL_WHOLE = Span(-PORT, PORT - 1);
enum Span WELL_FIRST_LANE = Span(0, PORT - 1);
enum Span WELL_SECOND_LANE = Span(-PORT, -1);
enum Tread WELL_WALL = Tread(Span(-1, 0), Span(-TREAD_DEPTH, TREAD_DEPTH - 1));

immutable Tread[WELL_TREADS] WELL_FLIGHTS = [
    Tread(WELL_WHOLE, Span(-PORT, -TREAD_DEPTH - 1)),
    Tread(WELL_FIRST_LANE, Span(-TREAD_DEPTH, -1)),
    Tread(WELL_FIRST_LANE, Span(0, TREAD_DEPTH - 1)),
    Tread(WELL_WHOLE, Span(TREAD_DEPTH, PORT - 1)),
    Tread(WELL_SECOND_LANE, Span(0, TREAD_DEPTH - 1)),
    Tread(WELL_SECOND_LANE, Span(-TREAD_DEPTH, -1)),
];

Tread wellTreadAt(int index) {
    return WELL_FLIGHTS[floorMod(index, WELL_TREADS)];
}

enum Winding : ubyte {
    straight,
    mirrored,
}

struct Flight {
    Turtle frame;
    Winding winding;
}

Flight flightAt(Turtle foot) {
    Hashed rolls = hashedAround(foot, Around.rolled);
    uint next = (rolls.least + 1) % EDGE_FACES;
    uint previous = (rolls.least + EDGE_FACES - 1) % EDGE_FACES;
    if (rolls.hashes[next] < rolls.hashes[previous]) {
        return Flight(rolls.lowest(), Winding.mirrored);
    } else {
        return Flight(rolls.lowest(), Winding.straight);
    }
}

Tread wound(Tread tread, Winding winding) {
    final switch (winding) {
        case Winding.straight:
            return tread;
        case Winding.mirrored:
            return Tread(tread.x, negated(tread.y));
    }
}

Turtle ownerAround(Turtle corner) {
    return hashedAround(corner, Around.turned).lowest();
}

ulong strongestNear(Turtle face) {
    ulong strongest = strongestAround(face);
    foreach (corner; cornersOf(face)) {
        strongest = higherOf(strongestAround(corner.left()), strongest);
    }
    return strongest;
}

struct Hashes {
    ulong[MOST_HASHES] items;
    uint count;

    bool contains(ulong hash) const {
        uint index = 0;
        while (index < count && items[index] != hash) {
            index += 1;
        }
        return index < count;
    }

    void add(ulong hash) {
        if (!contains(hash)) {
            assert(count < MOST_HASHES);
            items[count] = hash;
            count += 1;
        }
    }
}

struct Turtle {
    const(Api)* api;
    Site site;
    Span heights = Span(int.min, int.max);

    Turtle forward(int edges) const {
        return Turtle(api, api.forward(api, site, edges));
    }

    Turtle turn(Turn how) const {
        return Turtle(api, api.turn(api, site, how));
    }

    Turtle left() const {
        return turn(Turn.left);
    }

    Turtle right() const {
        return turn(Turn.right);
    }

    Turtle pitchUp() const {
        return turn(Turn.pitchUp);
    }

    Turtle pitchDown() const {
        return turn(Turn.pitchDown);
    }

    Turtle rollLeft() const {
        return turn(Turn.rollLeft);
    }

    Turtle rollRight() const {
        return turn(Turn.rollRight);
    }

    Turtle rebased() const {
        return rollRight().rollLeft();
    }

    Span column() const {
        return api.column(api);
    }

    void fail(const(char)[] message) const {
        api.fail(api, message);
    }

    int edgeCells() const {
        return api.edgeCells(api);
    }

    uint pick(uint count) const {
        return api.pick(api, count);
    }

    int pickBetween(int low, int high) const {
        return low + cast(int) pick(high - low + 1);
    }

    bool rollPercent(uint percent) const {
        return api.pick(api, PERCENT) < percent;
    }

    double rollUnit() const {
        return api.random(api);
    }

    ulong probeHash(SitePart part) const {
        return api.probeHash(api, site, part);
    }

    Box withinHeights(Box area) const {
        Box kept = area;
        kept.low.z = higherOf(area.low.z, heights.low);
        kept.high.z = lowerOf(area.high.z, heights.high);
        return kept;
    }

    bool isWithinHeights(Box area) const {
        return area.extent == Extent.endless || area.low.z <= area.high.z;
    }

    void cover(Material material, Box area, Rhythm rhythm, Cover how) const {
        Box kept = withinHeights(area);
        if (isWithinHeights(kept)) {
            api.paint(api, site, material, kept, rhythm, how);
        }
    }

    void paint(Material material, Box area, Rhythm rhythm = EVERY_HEIGHT) const {
        cover(material, area, rhythm, Cover.over);
    }

    void fill(Material material, Box area, Rhythm rhythm = EVERY_HEIGHT) const {
        cover(material, area, rhythm, Cover.intoAir);
    }

    void replace(Material material, Box area, Rhythm rhythm = EVERY_HEIGHT) const {
        cover(material, area, rhythm, Cover.intoSolid);
    }

    void emit(Material material, Box area, Rhythm rhythm = EVERY_HEIGHT) const {
        api.emit(api, site, material, area, rhythm);
    }

    void zone(Box area, Down down, Weight weight) const {
        api.zone(api, site, area, Pull(down, weight));
    }

    void turningZone(Box area, Down down, Down held, Span ramp, Weight weight) const {
        api.zone(api, site, area, Pull(down, weight, Spin.still, ZoneTurn(Turning.outward, held, ramp)));
    }

    void spinZone(Box area, Down down, Weight weight) const {
        api.zone(api, site, area, Pull(down, weight, Spin.spinning));
    }

    void room(Box area, RoomTag named) const {
        api.room(api, site, area, named);
    }

    Spot probeSpot() const {
        return api.probeSpot(api, site);
    }

    void paintRows(Material material, ref const Rows rows, Span z, Rhythm rhythm = EVERY_HEIGHT) const {
        foreach (row; rows.slice()) {
            paint(material, boxOf(row.x, Span(row.y, row.y), z), rhythm);
        }
    }

    void fillRows(Material material, ref const Rows rows, Span z, Rhythm rhythm = EVERY_HEIGHT) const {
        foreach (row; rows.slice()) {
            fill(material, boxOf(row.x, Span(row.y, row.y), z), rhythm);
        }
    }

    void stop(float x, float y, float z) const {
        api.stop(api, site, Spot(x, y, z));
    }

    void entrance(float x, float y, float z) const {
        api.entrance(api, site, Spot(x, y, z));
    }

    bool place(Structure structure, const(void)* data, size_t size) const {
        return api.place(api, site, structure, data, size);
    }

    bool grow(Structure structure, const(void)* data, size_t size) const {
        return api.grow(api, site, structure, data, size);
    }

    void dropGround(KindTag dropped, uint edges) const {
        api.dropGround(api, site, dropped, edges);
    }

    bool claim(SitePart part) const {
        return api.claim(api, site, part);
    }

    bool probeClaimed(SitePart part) const {
        return api.probeClaimed(api, site, part);
    }

    int probeBalance(int most) const {
        return api.probeBalance(api, site, most);
    }

    KindTag probeRising() const {
        return api.probeRising(api, site);
    }

    bool probeLowerTaken() const {
        return api.probeLowerTaken(api, site);
    }

    bool probePort() const {
        return api.probePort(api, site);
    }

    bool probeSown() const {
        Site seeded;
        return api.probeSown(api, site, &seeded);
    }

    bool probeOwns(SitePart part) const {
        return api.probeOwns(api, site, part);
    }

    double probeCrust() const {
        return api.probeCrust(api, site);
    }

    double probeRelief() const {
        return api.probeRelief(api, site);
    }

    double probeBottom() const {
        return api.probeBottom(api, site);
    }

    Drawing openPen() const {
        return Drawing(api, api.openPen(api, site));
    }

    double gridKlein(double grid) const {
        return api.gridKlein(api, grid);
    }

    double edgeLength() const {
        Drawing from = openPen();
        return acosh(-lorentzOf(from, TIME_COLUMN, from.forward(edgeCells()), TIME_COLUMN));
    }
}

bool probeFoot(Turtle corner, ref const Risen risen) {
    ulong own = corner.probeHash(SitePart.vertex);
    ulong foot = Turtle(corner.api, risen.foot).probeHash(SitePart.vertex);
    return own == foot;
}

bool probeTaken(Turtle corner, ref const Risen risen) {
    bool taken = corner.probeRising().exists;
    if (!taken && risen.hasRisen) {
        taken = probeFoot(corner, risen);
    }
    return taken;
}

double lorentzOf(Drawing a, size_t first, Drawing b, size_t second) {
    double[4] one = a.pen.frame[first .. first + 4];
    double[4] other = b.pen.frame[second .. second + 4];
    return minkowski(one, other);
}

Turtle backOf(Turtle start) {
    return start.forward(1).pitchUp().pitchUp();
}

double signedKleinOf(Turtle frame, double grid) {
    if (grid < 0) {
        return -frame.gridKlein(-grid);
    } else {
        return frame.gridKlein(grid);
    }
}

enum Axis : ubyte {
    x,
    y,
    z,
}

immutable Axis[2] CROSS = [Axis.x, Axis.y];

enum uint WAY_COUNT = 6;

enum Way : ubyte {
    zPlus,
    zMinus,
    xPlus,
    xMinus,
    yPlus,
    yMinus,
}

immutable Way[WAY_COUNT] WAYS = [Way.zPlus, Way.zMinus, Way.xPlus, Way.xMinus, Way.yPlus, Way.yMinus];

Way wayOf(Axis axis, int sign) {
    final switch (axis) {
        case Axis.x:
            if (sign > 0) {
                return Way.xPlus;
            } else {
                return Way.xMinus;
            }
        case Axis.y:
            if (sign > 0) {
                return Way.yPlus;
            } else {
                return Way.yMinus;
            }
        case Axis.z:
            if (sign > 0) {
                return Way.zPlus;
            } else {
                return Way.zMinus;
            }
    }
}

Way opposite(Way way) {
    final switch (way) {
        case Way.zPlus:
            return Way.zMinus;
        case Way.zMinus:
            return Way.zPlus;
        case Way.xPlus:
            return Way.xMinus;
        case Way.xMinus:
            return Way.xPlus;
        case Way.yPlus:
            return Way.yMinus;
        case Way.yMinus:
            return Way.yPlus;
    }
}

Turtle along(Turtle frame, Way way) {
    final switch (way) {
        case Way.zPlus:
            return frame;
        case Way.zMinus:
            return frame.pitchUp().pitchUp();
        case Way.xPlus:
            return frame.right();
        case Way.xMinus:
            return frame.left();
        case Way.yPlus:
            return frame.pitchUp();
        case Way.yMinus:
            return frame.pitchDown();
    }
}

double riseOf(Turtle frame, Axis axis) {
    final switch (axis) {
        case Axis.x:
            return frame.openPen().turn(90, 0).rise();
        case Axis.y:
            return frame.openPen().turn(0, 90).rise();
        case Axis.z:
            return frame.openPen().rise();
    }
}

Axis verticalOf(Turtle frame) {
    Axis steepest = Axis.z;
    double most = fabs(riseOf(frame, Axis.z));
    foreach (axis; CROSS) {
        double rise = fabs(riseOf(frame, axis));
        if (rise > most) {
            most = rise;
            steepest = axis;
        }
    }
    return steepest;
}

Span near(int sign, int from, int to) {
    if (sign > 0) {
        return Span(from, to);
    } else {
        return Span(-to - 1, -from - 1);
    }
}

Axis steeperAxisOf(Turtle start) {
    if (fabs(riseOf(start, Axis.x)) > fabs(riseOf(start, Axis.y))) {
        return Axis.x;
    } else {
        return Axis.y;
    }
}

int downOf(Turtle start, Axis up) {
    if (riseOf(start, up) < 0) {
        return 1;
    } else {
        return -1;
    }
}

Box boxAcross(Axis up, Span wide, Span height, Span along) {
    if (up == Axis.y) {
        return boxOf(wide, height, along);
    } else {
        return boxOf(height, wide, along);
    }
}

enum uint CORNER_WAYS = 4;

Turtle[CORNER_WAYS] aroundCorner(Turtle corner) {
    return [corner, corner.right(), corner.right().right(), corner.left()];
}

enum uint FACES_AROUND = 1 + FACE_CORNERS * (CORNER_WAYS - 1);

Turtle[FACES_AROUND] facesAround(Turtle site) {
    Turtle[FACES_AROUND] faces;
    faces[0] = site;
    uint count = 1;
    foreach (corner; cornersOf(site)) {
        foreach (face; aroundCorner(corner)[1 .. $]) {
            faces[count] = face;
            count += 1;
        }
    }
    return faces;
}

Turtle[WAY_COUNT] waysFrom(Turtle end) {
    Turtle[WAY_COUNT] ways;
    foreach (way; WAYS) {
        ways[way] = along(end, way);
    }
    return ways;
}

bool isPainter(Turtle chunk, ulong edge) {
    return edge < chunk.right().probeHash(SitePart.edge) && edge < chunk.pitchUp().probeHash(SitePart.edge);
}

Turtle upwardFrom(Turtle end) {
    Turtle[WAY_COUNT] ways = waysFrom(end);
    Turtle steepest = end;
    double most = end.openPen().rise();
    foreach (way; ways[1 .. $]) {
        double rise = way.openPen().rise();
        if (rise > most) {
            most = rise;
            steepest = way;
        }
    }
    return steepest;
}

struct Lie {
    double near = 0;
    double far = 0;
}

Turtle nearEndOf(Turtle edge) {
    if (edge.probeSpot().z < edge.edgeCells() / 2.0) {
        return edge;
    } else {
        return backOf(edge);
    }
}

Lie lieOf(Turtle edge) {
    return Lie(edge.openPen().height(), edge.openPen().forward(edge.edgeCells()).height());
}

bool isOnPlane(Turtle vertex) {
    return fabs(vertex.openPen().height()) < WELL_SLACK * vertex.edgeCells();
}

bool isWellGround(double relief) {
    return relief > WELL_LOWEST && relief < WELL_HIGHEST;
}

bool isLandingCrust(double crust) {
    return crust <= MOST_WELL_EDGES;
}

int landingEdges(double crust) {
    return higherOf(WELL_EDGES, cast(int) ceil(crust));
}

bool isTrunkMouth(Turtle mouth) {
    return isOnPlane(mouth) && mouth.probePort() && isWellGround(mouth.probeRelief()) && isLandingCrust(mouth.probeCrust());
}

bool isTrunkLevel(Turtle mouth, int level) {
    int top = landingEdges(mouth.probeCrust());
    return level >= top && level <= top + TRUNK_EDGES;
}

bool isWellVertex(Turtle vertex) {
    double edge = vertex.edgeCells();
    double height = vertex.openPen().height();
    int level = cast(int) floor(-height / edge + 0.5);
    if (level < 1 || fabs(height + level * edge) > WELL_SLACK * edge) {
        return false;
    } else {
        Turtle up = upwardFrom(vertex);
        if (!(up.openPen().rise() > UPRIGHT_ELEVATION)) {
            return false;
        } else {
            Turtle mouth = up.forward(level).pitchUp().pitchUp();
            return isTrunkMouth(mouth) && level <= landingEdges(mouth.probeCrust()) + TRUNK_EDGES;
        }
    }
}

bool isWellEdge(Turtle start) {
    return isWellVertex(start) && isWellVertex(start.forward(1));
}

struct WellSegment {
    Turtle mouth;
    int above;
    Found found;
}

WellSegment wellSegmentOf(Turtle start, Lie lie) {
    double edge = start.edgeCells();
    if (!(fabs(fabs(lie.far - lie.near) - edge) < VERTICAL_SLACK)) {
        return WellSegment.init;
    } else {
        Turtle down = start;
        double top = lie.near;
        if (lie.far > lie.near) {
            down = backOf(start);
            top = lie.far;
        }
        int above = cast(int) floor(-top / edge + 0.5);
        if (above < 0 || above >= MOST_WELL_EDGES + TRUNK_EDGES || fabs(top + above * edge) > WELL_SLACK * edge) {
            return WellSegment.init;
        } else {
            return WellSegment(down.forward(-above).rebased(), above, Found.some);
        }
    }
}

struct MouthAbove {
    Turtle up;
    Found found;
}

MouthAbove mouthAbove(Turtle start, Lie lie) {
    double edge = start.edgeCells();
    if (!(fabs(fabs(lie.far - lie.near) - edge) < VERTICAL_SLACK)) {
        return MouthAbove.init;
    } else {
        Turtle up = start;
        double low = lie.near;
        if (lie.far < lie.near) {
            up = backOf(start);
            low = lie.far;
        }
        if (fabs(low) < WELL_SLACK * edge) {
            return MouthAbove(up, Found.some);
        } else {
            return MouthAbove.init;
        }
    }
}

int surfaceCell(double relief) {
    return cast(int) floor(relief - 0.5);
}

Span risenSpan(int level, int rising, int from, int to) {
    if (rising > 0) {
        return Span(level + from, level + to);
    } else {
        return Span(level - to, level - from);
    }
}

int cellFrom(int plane, int rising, int fromPlane) {
    if (rising > 0) {
        return plane + fromPlane;
    } else {
        return plane - 1 - fromPlane;
    }
}

struct Doorstep {
    int wall;
    Span width;
    int level;
    int rising;
    int plane;
    int headroom;
    int least;
}

Drawing besideDoor(Turtle door, ref const Doorstep step, int away) {
    return door.openPen().forward(step.level + step.rising).turn(-QUARTER_TURN, 0).forward(step.wall + away);
}

int riseBeside(Turtle door, ref const Doorstep step, int away) {
    double relief = besideDoor(door, step, away).relief();
    return (cellFrom(step.plane, step.rising, surfaceCell(relief)) - step.level) * step.rising;
}

int doorstepRun(int rise, int least, int room) {
    return lowerOf(higherOf(least, TREAD_DEPTH * (1 + higherOf(rise, -rise))), room);
}

int doorstepHeight(int rise, int away, int run) {
    int treads = (run - 1) / TREAD_DEPTH;
    if (treads == 0) {
        return 0;
    } else {
        return cast(int) floor(cast(double) rise * ((away - 1) / TREAD_DEPTH) / treads + 0.5);
    }
}

void layDoorstep(Turtle door, Doorstep step, Material landing) {
    int room = -door.column().low - step.wall;
    int rise = riseBeside(door, step, step.least);
    int run = doorstepRun(rise, step.least, room);
    if (run != step.least) {
        rise = riseBeside(door, step, run);
        run = doorstepRun(rise, step.least, room);
    }
    int deepest = lowerOf(0, rise) - 1;
    Material soil = besideDoor(door, step, run).surface().soil;
    foreach (away; 1 .. run + 1) {
        int height = doorstepHeight(rise, away, run);
        Span x = Span(-step.wall - away, -step.wall - away);
        door.paint(landing, boxOf(x, step.width, risenSpan(step.level, step.rising, height, height)));
        door.paint(Material.none, boxOf(x, step.width, risenSpan(step.level, step.rising, height + 1, height + step.headroom)));
        if (deepest < height) {
            door.fill(soil, boxOf(x, step.width, risenSpan(step.level, step.rising, deepest, height - 1)));
        }
    }
}

struct Drawing {
    const(Api)* api;
    Pen pen;

    Drawing forward(double cells) const {
        return Drawing(api, api.penForward(api, pen, cells));
    }

    Drawing turn(double yaw, double pitch) const {
        return Drawing(api, api.penTurn(api, pen, yaw, pitch));
    }

    Drawing roll(double degrees) const {
        return Drawing(api, api.penRoll(api, pen, degrees));
    }

    Drawing lift(double degrees) const {
        return Drawing(api, api.penLift(api, pen, degrees));
    }

    Drawing level() const {
        return Drawing(api, api.penLevel(api, pen));
    }

    double rise() const {
        return api.penRise(api, pen);
    }

    double height() const {
        return api.penHeight(api, pen);
    }

    double clearance() const {
        return api.penClearance(api, pen);
    }

    double relief() const {
        return api.penRelief(api, pen);
    }

    double crust() const {
        return api.penCrust(api, pen);
    }

    Surface surface() const {
        return api.penSurface(api, pen);
    }

    double overLand() const {
        return api.penOverLand(api, pen);
    }

    Drawing limb(Material material, double cells, double fromRadius, double toRadius) const {
        api.limb(api, pen, material, cells, fromRadius, toRadius, Limb.solid);
        return forward(cells);
    }

    Drawing limbBuilt(Material material, double cells, double fromRadius, double toRadius) const {
        api.limb(api, pen, material, cells, fromRadius, toRadius, Limb.built);
        return forward(cells);
    }

    Drawing limbFilled(Material material, double cells, double fromRadius, double toRadius) const {
        api.limb(api, pen, material, cells, fromRadius, toRadius, Limb.filled);
        return forward(cells);
    }

    Drawing limbBoxed(Material material, double cells, Section section) const {
        api.limbBoxed(api, pen, material, cells, section);
        return forward(cells);
    }

    bool isKnown(double cells, Section section) const {
        return api.penKnown(api, pen, cells, section);
    }

    void stop() const {
        api.penStop(api, pen);
    }

    void leaves(Material material, double radius) const {
        api.limb(api, pen, material, 0, radius, radius, Limb.leafy);
    }

    double rollUnit() const {
        return api.random(api);
    }

    double pickBetween(double low, double high) const {
        return low + (high - low) * rollUnit();
    }
}
