module plugins.worlds.temples;

import core.stdc.math : asinh, atan, cosh, fabs, floor, sin, sinh, sqrt, tan;
import contract.binding : List, bound;
import contract.content : Content;
import contract.material : Material;
import contract.site : Box, Down, Pen, SitePart, Span, Spot, Turn, Weight;
import plugins.turtle.lorentz : inverted, product;
import plugins.turtle.turtle : DEGREES_PER_RADIAN, Found, PI, Turtle, UPRIGHT_ELEVATION, boxOf, floorDiv, higherOf, isPainter, lowerOf, signedKleinOf, unitOf;
import plugins.turtle.vectors : Vec;
import plugins.worlds.tuning : Pass, Worlds;

enum ulong TEMPLE_SALT = 0x544D_504C;
enum ulong STONE_SALT = 0x5453_544E;
enum ulong FACING_SALT = 0x5446_4143;
enum ulong RUINED_SALT = 0x5452_554E;
enum ulong GAP_SALT = 0x5447_4150;
enum ulong GAP_LENGTH_SALT = 0x5447_4C4E;
enum ulong BREAK_SALT = 0x5442_4854;
enum size_t MOST_TEMPLE_STONES = 8;
enum uint WAYS = 6;
enum uint QUARTERS = 4;
enum uint ROLLS = 4;
enum uint AXES = 3;
enum uint ACROSS = 0;
enum uint ALONG = 1;
enum uint UP = 2;
enum int COLUMN = 1;
enum int PITCH = 3 * COLUMN;
enum int SHAFT = 5 * COLUMN;
enum int ABACUS_OUT = COLUMN;
enum int LEDGE = COLUMN;
enum int WALL = COLUMN;
enum int CORNICE_OUT = 2 * COLUMN;
enum int STEPS = 3;
enum int TREAD = 2;
enum int COURT = 2;
enum int APRON = 6;
enum int APPROACH = 4;
enum int APPROACH_HEADROOM = 3;
enum int PRONAOS = 2;
enum int DOOR_HALF = 1;
enum int DOOR_HIGH = 4;
enum int RAKE_IN = 2;
enum int RIDGE_HALF = 2;
enum int PLINTH_HALF = 1;
enum int ALTAR_FROM_WALL = 2;
enum int OFFERING_AHEAD = 2;
enum int STAND_AHEAD = 2;
enum double STAND_OVER = 1.5;
enum int DOOR_FLAME_HIGH = 2;
enum int SCONCE_HIGH = 3;
enum int LEAST_BREAK = 1;
enum int MOST_BREAK = 3;
enum int LEAST_GAP_COLUMNS = 2;
enum int MOST_GAP_COLUMNS = 3;
enum int MOST_RISE_OVER_COURT = 9;
enum double LEAST_TEMPLE_ELEVATION = 60;
enum double ANCHOR_SLACK = 0.02;
enum double NEAR_ABOVE_EDGES = 1.6;
enum double NEAR_BELOW_EDGES = 1.2;
enum Weight WHOLE_WEIGHT = Weight(1, 1);
enum size_t MOST_APPROACH = 24;
enum double TURN_PER_BODY = 15;
enum double BODY_CELLS = 2.04;
enum double PAVED_LEVEL = -STEPS;
enum uint OFFSET_HALVINGS = 24;

struct TempleStone {
    Material stone;
    Material roof;
}

struct TempleMaterials {
    List!(TempleStone, MOST_TEMPLE_STONES) stones;
    Material frieze;
    Material iron;
    Material altar;
    Material offering;
    Material flame;
    double odds;
    double ruinedOdds;
}

TempleMaterials templesOf(const(Content)* content) {
    return content.bound!TempleMaterials("worlds:temples");
}

enum Part : ubyte {
    outside,
    air,
    stone,
    frieze,
    roof,
    iron,
    altar,
    offering,
    flame,
    footing,
}

enum Way : ubyte {
    right,
    left,
    up,
    down,
    ahead,
    back,
}

enum Ruined : ubyte {
    whole,
    ruined,
}

struct Layout {
    int across;
    int along;
    int shaftX;
    int shaftY;
    int stylobateX;
    int stylobateY;
    int baseX;
    int baseY;
    int courtX;
    int courtY;
    int apron;
    int approach;
    int footing;
    int wallX;
    int inner;
    int backWall;
    int antae;
    int frontWall;
    int altarY;
    int offeringY;
    int sconceY;
    int ceiling;
    int frieze;
    int cornice;
    int roof;
    int ridge;
    int top;
    int corniceX;
    int corniceY;
    int roofX;
}

Layout layoutOf()(int cells) {
    Layout made;
    int half = cells / 2;
    int reach = half - COURT - (STEPS - 1) * TREAD - LEDGE;
    int across = (2 * reach - 1) / PITCH + 1;
    if (across % 2 == 1) {
        across -= 1;
    }
    made.across = across;
    made.along = 2 * across + 1;
    made.shaftX = (PITCH * (across - 1) + 1) / 2;
    made.shaftY = PITCH * (made.along - 1) / 2;
    made.stylobateX = made.shaftX + LEDGE;
    made.stylobateY = made.shaftY + LEDGE;
    made.baseX = made.stylobateX + (STEPS - 1) * TREAD;
    made.baseY = made.stylobateY + (STEPS - 1) * TREAD;
    made.courtX = made.baseX + COURT;
    made.courtY = made.baseY + COURT;
    made.apron = made.courtY + APRON;
    made.approach = made.apron + APPROACH;
    made.footing = half;
    made.wallX = made.shaftX - PITCH + WALL;
    made.inner = made.wallX - WALL;
    made.backWall = -(made.shaftY - COLUMN - WALL);
    made.antae = made.shaftY - PITCH;
    made.frontWall = made.antae - 1 - PRONAOS;
    made.altarY = made.backWall + ALTAR_FROM_WALL;
    made.offeringY = made.altarY + OFFERING_AHEAD;
    made.sconceY = (made.offeringY + made.frontWall) / 2;
    made.ceiling = SHAFT + COLUMN;
    made.frieze = made.ceiling + COLUMN;
    made.cornice = made.frieze + COLUMN;
    made.roof = made.cornice + COLUMN;
    made.ridge = made.roof + COLUMN;
    made.top = made.ridge + COLUMN;
    made.corniceX = made.shaftX + CORNICE_OUT;
    made.corniceY = made.shaftY + CORNICE_OUT;
    made.roofX = made.corniceX - RAKE_IN;
    return made;
}

bool isWithinX()(int x, int half) {
    return x >= -half && x < half;
}

bool isWithinY()(int y, int half) {
    return y >= -half && y <= half;
}

int columnX()(ref const Layout layout, int i) {
    return -layout.shaftX + PITCH * i;
}

int columnY()(ref const Layout layout, int j) {
    return -layout.shaftY + PITCH * j;
}

bool isRingColumn()(ref const Layout layout, int i, int j) {
    return i == 0 || i == layout.across - 1 || j == 0 || j == layout.along - 1;
}

bool isColumn()(ref const Layout layout, int i, int j) {
    return isRingColumn(layout, i, j) || (j == layout.along - 2 && (i == 1 || i == layout.across - 2));
}

Vec standOf()(ref const Layout layout) {
    return Vec(0, layout.offeringY + STAND_AHEAD + 0.5, STAND_OVER);
}

Vec altarSpotOf()(ref const Layout layout) {
    return Vec(0.5, layout.altarY + 0.5, 1.5);
}

Vec offeringSpotOf()(ref const Layout layout) {
    return Vec(0.5, layout.offeringY + 0.5, 0.5);
}

struct Collapse {
    Ruined ruined;
    int first;
    int last;
    ulong seed;
}

struct Approach {
    Found found;
    int length;
    int[MOST_APPROACH] top;
}

struct Temple {
    Approach approach;
    Found found;
    double[16] anchor;
    int front = 1;
    int cells;
    double face = 0;
    TempleStone stone;
    Layout layout;
    Collapse ruin;
    const(TempleMaterials)* materials;
}

bool isBroken()(ref const Temple temple, int j) {
    return temple.ruin.ruined == Ruined.ruined && j >= temple.ruin.first && j <= temple.ruin.last;
}

int shaftOf()(ref const Temple temple, int i, int j) {
    if (!isBroken(temple, j)) {
        return SHAFT;
    } else {
        ulong seed = temple.ruin.seed ^ (cast(ulong)(i + 1) << 20) ^ cast(ulong)(j + 1);
        int height = LEAST_BREAK + cast(int)(unitOf(seed, BREAK_SALT) * (MOST_BREAK - LEAST_BREAK + 1));
        return lowerOf(height, MOST_BREAK);
    }
}

bool isInGap()(ref const Temple temple, int y) {
    return temple.ruin.ruined == Ruined.ruined && y >= columnY(temple.layout, temple.ruin.first) - ABACUS_OUT && y <= columnY(temple.layout, temple.ruin.last) + ABACUS_OUT;
}

bool isColumnAt()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    int i = floorDiv(x + layout.shaftX + ABACUS_OUT, PITCH);
    int j = floorDiv(y + layout.shaftY + ABACUS_OUT, PITCH);
    if (i < 0 || i >= layout.across || j < 0 || j >= layout.along || !isColumn(*layout, i, j)) {
        return false;
    } else if (z < shaftOf(temple, i, j)) {
        return x == columnX(*layout, i) && y == columnY(*layout, j);
    } else {
        return z == SHAFT && shaftOf(temple, i, j) == SHAFT && isCapitalAt(*layout, i, j, x - columnX(*layout, i), y - columnY(*layout, j));
    }
}

bool isCapitalAt()(ref const Layout layout, int i, int j, int dx, int dy) {
    return (dx == 0 || !isColumnIn(layout, i + dx, j)) && (dy == 0 || !isColumnIn(layout, i, j + dy));
}

bool isColumnIn()(ref const Layout layout, int i, int j) {
    return i >= 0 && i < layout.across && j >= 0 && j < layout.along && isColumn(layout, i, j);
}

bool isWallAt()(ref const Layout layout, int x, int y, int z) {
    if ((x == -layout.wallX || x == layout.wallX - 1) && y >= layout.backWall && y <= layout.antae) {
        return true;
    } else if (y == layout.backWall) {
        return isWithinX(x, layout.wallX);
    } else if (y == layout.frontWall) {
        return isWithinX(x, layout.inner) && !(isWithinX(x, DOOR_HALF) && z < DOOR_HIGH);
    } else {
        return false;
    }
}

bool isBetweenColumns()(ref const Temple temple, int x, int y) {
    const(Layout)* layout = &temple.layout;
    if ((x == -layout.shaftX || x == layout.shaftX - 1) && isWithinY(y, layout.shaftY) && (y + layout.shaftY) % PITCH != 0) {
        int j = (y + layout.shaftY) / PITCH;
        return !isBroken(temple, j) && !isBroken(temple, j + 1);
    } else {
        return (y == -layout.shaftY || y == layout.shaftY) && isWithinX(x, layout.shaftX) && (x + layout.shaftX) % PITCH != 0;
    }
}

bool isFlameAt()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    if (z == SHAFT - 1) {
        return isBetweenColumns(temple, x, y);
    } else if (z == DOOR_FLAME_HIGH && y == layout.frontWall + 1) {
        return x == -layout.inner || x == layout.inner - 1;
    } else if (z == SCONCE_HIGH && (y == layout.offeringY || y == layout.sconceY)) {
        return x == -layout.inner || x == layout.inner - 1;
    } else {
        return false;
    }
}

bool isTriglyphAt()(ref const Layout layout, int x, int y) {
    if ((x == -layout.shaftX || x == layout.shaftX - 1) && (y + layout.shaftY) % PITCH == 0) {
        return true;
    } else {
        return (y == -layout.shaftY || y == layout.shaftY) && (x + layout.shaftX) % PITCH == 0;
    }
}

bool isAcroterionAt()(ref const Layout layout, int x, int y) {
    return (x == -layout.corniceX || x == layout.corniceX - 1) && (y == -layout.corniceY || y == layout.corniceY);
}

bool isDrumAt()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    int outward = layout.stylobateX + TREAD;
    if (temple.ruin.ruined == Ruined.whole || z != -1 || !(x == -outward || x == outward - 1) || (y + layout.shaftY) % PITCH != 0) {
        return false;
    } else {
        return isBroken(temple, (y + layout.shaftY) / PITCH);
    }
}

Part stepPart()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    int inset = (z + STEPS) * TREAD;
    if (isWithinX(x, layout.baseX - inset) && isWithinY(y, layout.baseY - inset)) {
        return Part.stone;
    } else if (isDrumAt(temple, x, y, z)) {
        return Part.stone;
    } else {
        return Part.air;
    }
}

Part lowerPart()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    if (isColumnAt(temple, x, y, z) || isWallAt(*layout, x, y, z)) {
        return Part.stone;
    } else if (z == 0 && y == layout.altarY && isWithinX(x, PLINTH_HALF)) {
        return Part.iron;
    } else if (z == 1 && y == layout.altarY && x == 0) {
        return Part.altar;
    } else if (z == 0 && y == layout.offeringY && x == 0) {
        return Part.offering;
    } else if (isFlameAt(temple, x, y, z)) {
        return Part.flame;
    } else {
        return Part.air;
    }
}

Part upperPart()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    if (isInGap(temple, y)) {
        return Part.air;
    } else if (z < layout.cornice) {
        if (!isWithinX(x, layout.shaftX) || !isWithinY(y, layout.shaftY)) {
            return Part.air;
        } else if (z == layout.frieze && isTriglyphAt(*layout, x, y)) {
            return Part.frieze;
        } else {
            return Part.stone;
        }
    } else if (z == layout.cornice) {
        if (isWithinX(x, layout.corniceX) && isWithinY(y, layout.corniceY)) {
            return Part.stone;
        } else {
            return Part.air;
        }
    } else if (z == layout.roof && isAcroterionAt(*layout, x, y)) {
        return Part.flame;
    } else {
        int half = layout.roofX;
        if (z == layout.ridge) {
            half = RIDGE_HALF;
        }
        if (!isWithinX(x, half) || !isWithinY(y, layout.corniceY)) {
            return Part.air;
        } else if (y == -layout.corniceY || y == layout.corniceY) {
            return Part.stone;
        } else {
            return Part.roof;
        }
    }
}

Part partAt()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    if (z < -layout.footing || z >= layout.top) {
        return Part.outside;
    } else if (isWithinX(x, layout.courtX) && isWithinY(y, layout.courtY)) {
        return courtPart(temple, x, y, z);
    } else if (isWithinX(x, layout.baseX) && y > layout.courtY && y <= layout.courtY + temple.approach.length) {
        return approachPart(temple.approach.top[y - layout.courtY - 1], z);
    } else {
        return Part.outside;
    }
}

Part approachPart()(int top, int z) {
    if (z < top - 1) {
        return Part.footing;
    } else if (z < top) {
        return Part.stone;
    } else if (z < top + APPROACH_HEADROOM) {
        return Part.air;
    } else {
        return Part.outside;
    }
}

Part pavedPart()(int z) {
    if (z < -STEPS - 1) {
        return Part.footing;
    } else if (z < -STEPS) {
        return Part.stone;
    } else {
        return Part.outside;
    }
}

Part courtPart()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    if (z < -STEPS) {
        return pavedPart(z);
    } else if (z < 0) {
        return stepPart(temple, x, y, z);
    } else if (z < layout.ceiling) {
        return lowerPart(temple, x, y, z);
    } else {
        return upperPart(temple, x, y, z);
    }
}

struct Relay {
    Turtle at;
    double[16] toStart;
}

immutable double[16] IDENTITY = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
immutable double[16][Turn.max + 1] TURNED = [
    Turn.left: [0, 0, 1, 0, 0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 0, 1],
    Turn.right: [0, 0, -1, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1],
    Turn.pitchUp: [1, 0, 0, 0, 0, 0, -1, 0, 0, 1, 0, 0, 0, 0, 0, 1],
    Turn.pitchDown: [1, 0, 0, 0, 0, 0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1],
    Turn.rollLeft: [0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],
    Turn.rollRight: [0, -1, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],
];

Relay relayFrom(Turtle start) {
    return Relay(start, IDENTITY);
}

Relay turned(Relay from, Turn turn) {
    Turtle next = from.at.turn(turn);
    Pen before = from.at.openPen().pen;
    Pen after = next.openPen().pen;
    if (before.node == after.node) {
        return Relay(next, from.toStart);
    } else {
        double[16] permuted = product(before.frame, TURNED[turn]);
        double[16] back = inverted(after.frame);
        double[16] across = product(permuted, back);
        return Relay(next, product(from.toStart, across));
    }
}

Relay forwarded(Relay from, int edges) {
    return Relay(from.at.forward(edges), from.toStart);
}

double[16] frameIn(Relay relay) {
    return product(relay.toStart, relay.at.openPen().pen.frame);
}

Turtle wayOf(Turtle at, Way way) {
    final switch (way) {
        case Way.right:
            return at.right();
        case Way.left:
            return at.left();
        case Way.up:
            return at.pitchUp();
        case Way.down:
            return at.pitchDown();
        case Way.ahead:
            return at;
        case Way.back:
            return at.pitchUp().pitchUp();
    }
}

Relay wayRelay(Relay at, Way way) {
    final switch (way) {
        case Way.right:
            return turned(at, Turn.right);
        case Way.left:
            return turned(at, Turn.left);
        case Way.up:
            return turned(at, Turn.pitchUp);
        case Way.down:
            return turned(at, Turn.pitchDown);
        case Way.ahead:
            return at;
        case Way.back:
            return turned(turned(at, Turn.pitchUp), Turn.pitchUp);
    }
}

Way upWayOf(Turtle at) {
    Way best = Way.ahead;
    double most = -double.infinity;
    foreach (index; 0 .. WAYS) {
        Way way = cast(Way) index;
        double rise = wayOf(at, way).openPen().rise();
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

Relay rolledRelay(Relay at, uint rolls) {
    Relay made = at;
    foreach (_; 0 .. rolls) {
        made = turned(made, Turn.rollRight);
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
    double levels = -at.openPen().height() / at.edgeCells();
    int depth = cast(int) floor(levels + 0.5);
    if (depth < 1 || !(fabs(levels - depth) < ANCHOR_SLACK) || !(up.openPen().rise() > UPRIGHT_ELEVATION)) {
        return false;
    } else {
        Turtle ground = up.forward(depth).rollLeft().pitchDown();
        return ground.probePort() || ground.probeRising().exists;
    }
}

bool isTempleVertex(Turtle at, ref const Worlds worlds) {
    if (!(unitOf(at.probeHash(SitePart.vertex), TEMPLE_SALT) < worlds.temples.odds) || !isOverRock(at)) {
        return false;
    } else {
        Turtle up = wayOf(at, upWayOf(at));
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
    while (!yields && first < WAYS) {
        Turtle near = wayOf(at, cast(Way) first).forward(1);
        yields = isOutranking(near, own, worlds);
        uint second = 0;
        while (!yields && second < WAYS) {
            yields = isOutranking(wayOf(near, cast(Way) second).forward(1), own, worlds);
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
        return Anchor(Found.some, way, settledRoll(wayOf(at, way)), at.probeHash(SitePart.vertex));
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

Collapse ruinOf(ulong vertex, ref const Layout layout, ref const TempleMaterials materials) {
    Collapse made;
    made.seed = vertex;
    if (unitOf(vertex, RUINED_SALT) < materials.ruinedOdds) {
        made.ruined = Ruined.ruined;
        int count = lowerOf(LEAST_GAP_COLUMNS + cast(int)(unitOf(vertex, GAP_LENGTH_SALT) * (MOST_GAP_COLUMNS - LEAST_GAP_COLUMNS + 1)), MOST_GAP_COLUMNS);
        int room = layout.along - 1 - count;
        made.first = 1 + lowerOf(cast(int)(unitOf(vertex, GAP_SALT) * room), room - 1);
        made.last = made.first + count - 1;
    }
    return made;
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
        made.ruin = ruinOf(found.vertex, siting.layout, worlds.temples);
        made.materials = &worlds.temples;
    }
    return made;
}

struct Axes {
    int[AXES] design;
    int[AXES] sign;
    int[AXES] offset;
}

struct Mapped {
    Found found;
    Axes axes;
}

Mapped mappedOf(ref const Temple temple, double[16] frame) {
    double[16] fromAnchor = inverted(temple.anchor);
    double[16] toAnchor = product(fromAnchor, frame);
    int[AXES] block = 0;
    foreach (axis; 0 .. AXES) {
        double klein = toAnchor[12 + axis] / toAnchor[15];
        if (klein > temple.face) {
            block[axis] = 1;
        } else if (klein < -temple.face) {
            block[axis] = -1;
        }
    }
    Mapped made;
    if (block[ACROSS] == 0 && block[UP] == 0) {
        made.found = Found.some;
        made.axes.offset[ALONG] = temple.front * block[ALONG] * temple.cells;
        foreach (column; 0 .. AXES) {
            uint along = 0;
            foreach (axis; 1 .. AXES) {
                if (fabs(toAnchor[column * 4 + axis]) > fabs(toAnchor[column * 4 + along])) {
                    along = axis;
                }
            }
            int sign = 1;
            if (toAnchor[column * 4 + along] < 0) {
                sign = -1;
            }
            if (along == ALONG) {
                sign *= temple.front;
            }
            made.axes.design[column] = along;
            made.axes.sign[column] = sign;
        }
    }
    return made;
}

int[AXES] designOf(ref const Axes axes, int[AXES] cell) {
    int[AXES] made = 0;
    foreach (column; 0 .. AXES) {
        int along = axes.design[column];
        if (axes.sign[column] > 0) {
            made[along] = axes.offset[along] + cell[column];
        } else {
            made[along] = axes.offset[along] - 1 - cell[column];
        }
    }
    return made;
}

Down downOf(ref const Axes axes) {
    uint column = 0;
    while (column < AXES && axes.design[column] != UP) {
        column += 1;
    }
    if (axes.sign[column] > 0) {
        return cast(Down)(2 * column);
    } else {
        return cast(Down)(2 * column + 1);
    }
}

Material materialOf(ref const Temple temple, Part part) {
    final switch (part) {
        case Part.outside:
        case Part.air:
            return Material.none;
        case Part.stone:
        case Part.footing:
            return temple.stone.stone;
        case Part.frieze:
            return temple.materials.frieze;
        case Part.roof:
            return temple.stone.roof;
        case Part.iron:
            return temple.materials.iron;
        case Part.altar:
            return temple.materials.altar;
        case Part.offering:
            return temple.materials.offering;
        case Part.flame:
            return temple.materials.flame;
    }
}

Part laidIn(Part part, Pass pass) {
    final switch (pass) {
        case Pass.paint:
            return part;
        case Pass.lamps:
            if (part == Part.flame) {
                return part;
            } else {
                return Part.outside;
            }
    }
}

void layPart(Turtle chunk, ref const Temple temple, Part part, Box box, Pass pass) {
    final switch (pass) {
        case Pass.paint:
            if (part == Part.footing) {
                chunk.fill(materialOf(temple, part), box);
            } else if (part != Part.outside) {
                chunk.paint(materialOf(temple, part), box);
            }
            break;
        case Pass.lamps:
            if (part == Part.flame) {
                chunk.emit(materialOf(temple, part), box);
            }
            break;
    }
}

void layChunk(Turtle chunk, ref const Temple temple, ref const Axes axes, Pass pass) {
    int across = chunk.edgeCells() / 2;
    foreach (z; 0 .. across) {
        foreach (y; 0 .. across) {
            Part open = Part.outside;
            int first = 0;
            foreach (x; 0 .. across + 1) {
                Part part = Part.outside;
                if (x < across) {
                    int[AXES] at = designOf(axes, [x, y, z]);
                    part = laidIn(partAt(temple, at[ACROSS], at[ALONG], at[UP]), pass);
                }
                if (part != open) {
                    if (open != Part.outside) {
                        layPart(chunk, temple, open, boxOf(Span(first, x - 1), Span(y, y), Span(z, z)), pass);
                    }
                    open = part;
                    first = x;
                }
            }
        }
    }
}

void declareZone(Turtle chunk, ref const Temple temple, ref const Axes axes) {
    const(Layout)* layout = &temple.layout;
    int highest = temple.cells / 2 - 1;
    zoneOver(chunk, axes, [-layout.courtX, -layout.courtY, -layout.footing], [layout.courtX - 1, layout.courtY, highest]);
    int[AXES] near = [-layout.baseX, layout.courtY + 1, -layout.footing];
    int[AXES] far = [layout.baseX - 1, layout.courtY + temple.approach.length, highest];
    Covered approach = boxOver(chunk, axes, near, far);
    if (approach.found == Found.some) {
        uint ramp = columnAlong(axes, ALONG);
        Down held = cast(Down)(2 * ramp);
        if (axes.sign[ramp] < 0) {
            held = cast(Down)(2 * ramp + 1);
        }
        chunk.turningZone(approach.box, downOf(axes), held, mappedSpan(axes, ramp, near[ALONG], far[ALONG]), WHOLE_WEIGHT);
    }
}

uint columnAlong(ref const Axes axes, uint design) {
    uint column = 0;
    while (column < AXES && axes.design[column] != design) {
        column += 1;
    }
    return column;
}

Span mappedSpan(ref const Axes axes, uint column, int low, int high) {
    int along = axes.design[column];
    int from = low - axes.offset[along];
    int to = high - axes.offset[along];
    if (axes.sign[column] < 0) {
        return Span(-1 - to, -1 - from);
    } else {
        return Span(from, to);
    }
}

struct Covered {
    Found found;
    Box box;
}

Covered boxOver(Turtle chunk, ref const Axes axes, int[AXES] low, int[AXES] high) {
    int across = chunk.edgeCells() / 2;
    Span[AXES] spans;
    uint open = 0;
    foreach (column; 0 .. AXES) {
        int along = axes.design[column];
        Span mapped = mappedSpan(axes, column, low[along], high[along]);
        spans[column] = Span(higherOf(mapped.low, 0), lowerOf(mapped.high, across - 1));
        if (spans[column].low <= spans[column].high) {
            open += 1;
        }
    }
    if (open == AXES) {
        return Covered(Found.some, boxOf(spans[0], spans[1], spans[2]));
    } else {
        return Covered.init;
    }
}

void zoneOver(Turtle chunk, ref const Axes axes, int[AXES] low, int[AXES] high) {
    Covered covered = boxOver(chunk, axes, low, high);
    if (covered.found == Found.some) {
        chunk.zone(covered.box, downOf(axes), WHOLE_WEIGHT);
    }
}

Relay backRelay(Relay start) {
    return turned(turned(forwarded(start, 1), Turn.pitchUp), Turn.pitchUp);
}

bool isNearBottom(Turtle end) {
    double depth = -end.openPen().height() / end.edgeCells();
    double bottom = end.probeBottom();
    return bottom < double.infinity && depth - bottom <= NEAR_BELOW_EDGES && bottom - depth <= NEAR_ABOVE_EDGES;
}

void paintAround(Relay end, ulong edge, Relay found, Anchor anchor, Pass pass, ref const Worlds worlds) {
    Relay relay = anchorRelayOf(found, anchor);
    Temple temple = planOf(relay.at, anchor, frameIn(relay), worlds);
    if (temple.found == Found.some) {
        Relay chunk = end;
        foreach (quarter; 0 .. QUARTERS) {
            if (isPainter(chunk.at, edge)) {
                Mapped mapped = mappedOf(temple, frameIn(chunk));
                if (mapped.found == Found.some) {
                    layChunk(chunk.at, temple, mapped.axes, pass);
                    final switch (pass) {
                        case Pass.paint:
                            declareZone(chunk.at, temple, mapped.axes);
                            break;
                        case Pass.lamps:
                            break;
                    }
                }
            }
            chunk = turned(chunk, Turn.rollRight);
        }
    }
}

void templesAt(Relay end, ulong edge, Pass pass, ref const Worlds worlds) {
    Turtle at = end.at;
    Anchor here = anchorAt(at, worlds);
    if (here.found == Found.some) {
        paintAround(end, edge, end, here, pass, worlds);
    }
    foreach (index; 0 .. WAYS) {
        Way outward = cast(Way) index;
        Anchor beside = anchorAt(wayOf(at, outward).forward(1), worlds);
        if (beside.found == Found.some) {
            paintAround(end, edge, forwarded(wayRelay(end, outward), 1), beside, pass, worlds);
        }
    }
}

void temples(Turtle start, Pass pass, ref const Worlds worlds) {
    ulong edge = start.probeHash(SitePart.edge);
    Relay first = relayFrom(start);
    Relay[2] ends = [first, backRelay(first)];
    foreach (end; ends) {
        if (isNearBottom(end.at)) {
            templesAt(end, edge, pass, worlds);
        }
    }
}

Vec bodyIn(Turtle anchor, ref const Temple temple) {
    Spot spot = anchor.probeSpot();
    double half = temple.cells / 2.0;
    if (spot.y >= half) {
        Spot beyond = anchor.pitchUp().forward(1).pitchDown().probeSpot();
        return Vec(beyond.x, temple.front * (beyond.y + temple.cells), beyond.z);
    } else if (spot.y < -half) {
        Spot behind = anchor.pitchDown().forward(1).pitchUp().probeSpot();
        return Vec(behind.x, temple.front * (behind.y - temple.cells), behind.z);
    } else {
        return Vec(spot.x, temple.front * spot.y, spot.z);
    }
}

bool isWithinTemple(Relay found, Anchor anchor, ref const Worlds worlds) {
    Relay relay = anchorRelayOf(found, anchor);
    Temple temple = planOf(relay.at, anchor, frameIn(relay), worlds);
    if (temple.found != Found.some) {
        return false;
    } else {
        const(Layout)* layout = &temple.layout;
        Vec at = bodyIn(relay.at, temple);
        return at.x >= -layout.baseX && at.x < layout.baseX && at.y >= -layout.baseY && at.y < layout.baseY + 1 && at.z >= -STEPS && at.z < layout.top;
    }
}

bool isInTemple(Turtle vertex, ref const Worlds worlds) {
    if (!isNearBottom(vertex)) {
        return false;
    } else {
        Relay start = relayFrom(vertex);
        Anchor here = anchorAt(vertex, worlds);
        bool inside = here.found == Found.some && isWithinTemple(start, here, worlds);
        uint index = 0;
        while (!inside && index < WAYS) {
            Way outward = cast(Way) index;
            Anchor beside = anchorAt(wayOf(vertex, outward).forward(1), worlds);
            inside = beside.found == Found.some && isWithinTemple(forwarded(wayRelay(start, outward), 1), beside, worlds);
            index += 1;
        }
        return inside;
    }
}

struct Placed {
    Found found;
    Turtle anchor;
    Temple temple;
}

Placed placedUnder(Turtle ground, ref const Worlds worlds) {
    double bottom = ground.probeBottom();
    if (!(bottom < double.infinity)) {
        return Placed.init;
    } else {
        Turtle at = ground.pitchUp().rollRight().forward(-cast(int) floor(bottom)).rebased();
        Anchor found = anchorAt(at, worlds);
        if (found.found == Found.none) {
            return Placed.init;
        } else {
            Turtle anchor = rolledBy(wayOf(at, found.up), found.rolls);
            Temple temple = planOf(anchor, found, anchor.openPen().pen.frame, worlds);
            if (temple.found == Found.some) {
                return Placed(Found.some, anchor, temple);
            } else {
                return Placed.init;
            }
        }
    }
}

Spot columnSpotOf(ref const Temple temple, Vec at) {
    return Spot(cast(float) at.x, cast(float)(temple.front * at.y), cast(float) at.z);
}
