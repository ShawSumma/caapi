module plugins.lattice.maze;

import core.stdc.math : asinh, floor, sqrt;
import common.look : Look, Sky;
import common.material : ByteColor, Material;
import common.worldgen.api : Api, Declare, dataOf;
import common.worldgen.grounds : Below, Risen;
import common.worldgen.site : Cover, Site, SitePart, Span;
import common.worldgen.tags : KindTag;
import plugins.lattice.weave : Lattice, Materials;
import plugins.turtle.lorentz : minkowski;
import plugins.turtle.patch : AHEAD_COLUMN, Aimed, Lifter, aimedAt;
import plugins.turtle.turtle : Drawing, FACE_CORNERS, Found, Pass, QUARTER_TURN, TIME_COLUMN, Turtle, at, between, boxOf, cornersOf, higherOf, layLamp, lowerOf, mixed, quarterHash, roll, upright;

enum ulong GATE_SALT = 0x4D47_4154;
enum ulong LEAD_SALT = 0x4D4C_4541;
enum ulong LOOP_SALT = 0x4D4C_4F4F;
enum ulong BEND_SALT = 0x4D42_454E;
enum ulong ROUGH_SALT = 0x4D52_4F55;
enum ulong STRAND_SALT = 0x4D53_5452;
enum ulong LAMP_SALT = 0x4D4C_414D;
enum ulong CHEST_SALT = 0x4D43_4845;
enum ulong SIDE_SALT = 0x4D53_4944;
enum int PITCH = 6;
enum int ROOMS = 2;
enum uint GATES = 4;
enum double RADIUS = 56;
enum double HUB = 7.5;
enum double NEARER = 0.5;
enum double GATE_LOW = 2.2;
enum double GATE_HIGH = 3.8;
enum double BEND = 0.6;
enum double PATH_HALF = 1.35;
enum double CHAMBER = 2.3;
enum double ROUNDED = 3.3;
enum double PLAZA = 5.5;
enum int HEDGE = 3;
enum double TALLER_ODDS = 0.35;
enum int SOIL = 2;
enum double LEAST_DEEP = 3;
enum double MOST_DEEP = 11;
enum double ROUGH = 1.5;
enum int PROBED = 4;
enum int LEAST_STRAND = 4;
enum int STRAND_CHOICES = 9;
enum double STRAND_ODDS = 0.04;
enum double LAMP_ODDS = 0.6;
enum double CHEST_ODDS = 0.4;
enum double CHEST_FROM = 0.6;
enum int REACH_ABOVE = 24;
enum int REACH_BELOW = 36;
enum double ROOT_STEP = 6;
enum double ROOT_INTO_EDGES = 1.5;
enum double ROOT_LOW = 1.1;
enum double ROOT_HIGH = 2.6;
enum double ROOT_WANDER = 14;
enum double SIDE_ROOT_ODDS = 0.35;
enum double SIDE_ROOT_ANGLE = 55;
enum double SIDE_ROOT_LENGTH = 6;
enum double SIDE_ROOT_LOW = 0.9;
enum double SIDE_ROOT_HIGH = 0.4;
enum double SEEN_OVER_EDGES = 11;
enum double SEEN_UNITS = 4.023;
enum double ROOTS_ASIDE_EDGES = 2.5;
enum uint FOOT_WAYS = 4;
immutable double[3] ONWARD = [0, QUARTER_TURN, -QUARTER_TURN];

Look mazeLook() {
    Sky sky = {glow: ByteColor.hex(0xe6dcb4), strength: 0.9f, glowsFrom: -12, glowsTo: 4};
    return sky.look();
}

enum Gate : ubyte {
    farX,
    farY,
    nearX,
    nearY,
}

struct Maze {
    const(Lattice)* lattice;
    Material chest;
}

struct Quarter {
    Turtle corner;
    Lifter lifter;
    ulong spot;
    ulong along;
    ulong aside;

    static Quarter of(Turtle corner) {
        return Quarter(corner, Lifter.over(corner), quarterHash(corner), corner.probeHash(SitePart.edge), corner.right().probeHash(SitePart.edge));
    }

    double fromFoot(double x, double y) const {
        return lifter.lifted(x, y, 0).fromFoot();
    }

    Quarter beyondEnd() const {
        return Quarter.of(corner.forward(1).right());
    }

    Quarter beyondStart() const {
        return Quarter.of(corner.right().forward(1).right().right());
    }
}

struct Room {
    Quarter quarter;
    int i;
    int j;
    ulong id;
    double away = 0;

    static Room of(Quarter quarter, int i, int j) {
        ulong id = mixed(quarter.spot, mixed(quarter.along, i) ^ mixed(quarter.aside, j));
        return Room(quarter, i, j, id, quarter.fromFoot((i + 0.5) * PITCH, (j + 0.5) * PITCH));
    }

    bool isInside() const {
        return away < RADIUS;
    }

    bool isHub() const {
        return away < HUB;
    }

    Room beside(Gate gate) const {
        final switch (gate) {
            case Gate.farX:
                if (i + 1 < ROOMS) {
                    return Room.of(quarter, i + 1, j);
                } else {
                    return Room.of(quarter.beyondEnd(), j, ROOMS - 1);
                }
            case Gate.farY:
                if (j + 1 < ROOMS) {
                    return Room.of(quarter, i, j + 1);
                } else {
                    return Room.of(quarter.beyondStart(), ROOMS - 1, i);
                }
            case Gate.nearX:
                if (i > 0) {
                    return Room.of(quarter, i - 1, j);
                } else {
                    return Room.of(Quarter.of(quarter.corner.right()), j, 0);
                }
            case Gate.nearY:
                if (j > 0) {
                    return Room.of(quarter, i, j - 1);
                } else {
                    return Room.of(Quarter.of(quarter.corner.left()), 0, i);
                }
        }
    }

    Room[GATES] around() const {
        return [beside(Gate.farX), beside(Gate.farY), beside(Gate.nearX), beside(Gate.nearY)];
    }

    ulong lead(ref const Room[GATES] beside) const {
        ulong best = 0;
        ulong chosen = 0;
        foreach (ref next; beside) {
            ulong rank = mixed(id ^ next.id, LEAD_SALT);
            if (next.away < away - NEARER && rank >= best) {
                best = rank;
                chosen = next.id;
            }
        }
        return chosen;
    }
}

struct Spot {
    double x = 0;
    double y = 0;
}

struct Walk {
    Room room;
    Found[GATES] open;
    Found[GATES] landed;
    Spot[GATES] gates;
    Spot middle;
    uint count;

    static Walk of(Room room, double loopOdds) {
        Walk made;
        made.room = room;
        made.middle = Spot(PITCH / 2.0 + between(room.id, mixed(room.quarter.along, BEND_SALT), -BEND, BEND), PITCH / 2.0 + between(room.id, mixed(room.quarter.aside, BEND_SALT), -BEND, BEND));
        Room[GATES] beside = room.around();
        ulong lead = room.lead(beside);
        foreach (gate, ref next; beside) {
            ulong pair = room.id ^ next.id;
            double along = between(pair, GATE_SALT, GATE_LOW, GATE_HIGH);
            made.gates[gate] = gateSpot(cast(Gate) gate, along);
            if (next.isInside) {
                made.landed[gate] = Found.some;
                if (lead == next.id || (room.isHub && next.isHub) || roll(pair, LOOP_SALT) < loopOdds || isLedBy(next, room.id)) {
                    made.open[gate] = Found.some;
                    made.count += 1;
                }
            }
        }
        return made;
    }

    bool isPath(int x, int y) const {
        double across = x + 0.5;
        double along = y + 0.5;
        bool walked = count == 1 && awayFrom(middle, across, along) < CHAMBER;
        foreach (gate; 0 .. GATES) {
            walked = walked || (open[gate] == Found.some && awayFromSegment(middle, gates[gate], across, along) < PATH_HALF);
        }
        return walked;
    }

    bool isLand(int x, int y) const {
        if (awayFrom(Spot(PITCH / 2.0, PITCH / 2.0), x + 0.5, y + 0.5) < ROUNDED) {
            return true;
        } else {
            Gate acrossGate = Gate.nearX;
            Gate alongGate = Gate.nearY;
            if (x >= PITCH / 2) {
                acrossGate = Gate.farX;
            }
            if (y >= PITCH / 2) {
                alongGate = Gate.farY;
            }
            return landed[acrossGate] == Found.some || landed[alongGate] == Found.some;
        }
    }
}

bool isLedBy(ref const Room next, ulong id) {
    Room[GATES] beside = next.around();
    return next.lead(beside) == id;
}

Spot gateSpot(Gate gate, double along) {
    final switch (gate) {
        case Gate.farX:
            return Spot(PITCH, along);
        case Gate.farY:
            return Spot(along, PITCH);
        case Gate.nearX:
            return Spot(0, along);
        case Gate.nearY:
            return Spot(along, 0);
    }
}

double awayFrom(Spot spot, double x, double y) {
    return sqrt((x - spot.x) * (x - spot.x) + (y - spot.y) * (y - spot.y));
}

double awayFromSegment(Spot from, Spot to, double x, double y) {
    double overX = to.x - from.x;
    double overY = to.y - from.y;
    double share = ((x - from.x) * overX + (y - from.y) * overY) / (overX * overX + overY * overY);
    share = lowerOf(higherOf(share, 0.0), 1.0);
    return awayFrom(Spot(from.x + share * overX, from.y + share * overY), x, y);
}

struct Slope {
    double[PROBED + 1][PROBED + 1] away;
    double step = 0;

    static Slope of(ref const Quarter quarter, int cells) {
        Slope made;
        made.step = cast(double) cells / PROBED;
        foreach (row; 0 .. PROBED + 1) {
            foreach (column; 0 .. PROBED + 1) {
                made.away[row][column] = quarter.fromFoot(column * made.step, row * made.step);
            }
        }
        return made;
    }

    double at(double x, double y) const {
        int column = lowerOf(cast(int)(x / step), PROBED - 1);
        int row = lowerOf(cast(int)(y / step), PROBED - 1);
        double across = x / step - column;
        double along = y / step - row;
        double near = away[row][column] + (away[row][column + 1] - away[row][column]) * across;
        double far = away[row + 1][column] + (away[row + 1][column + 1] - away[row + 1][column]) * across;
        return near + (far - near) * along;
    }
}

struct Column {
    int x;
    int y;
    ulong hash;
    int bottom;
}

int bottomAt(double away, ulong hash) {
    double share = higherOf(1 - away / RADIUS * (away / RADIUS), 0.0);
    return -cast(int) floor(LEAST_DEEP + (MOST_DEEP - LEAST_DEEP) * share + ROUGH * roll(hash, ROUGH_SALT));
}

void ground(Turtle tower, ref const Column column, bool walked, ref const Materials materials) {
    Material top = materials.turf;
    if (walked) {
        top = materials.mazePath;
    }
    tower.paint(top, boxOf(at(column.x), at(column.y), at(-1)));
    tower.paint(materials.soil, boxOf(at(column.x), at(column.y), Span(-1 - SOIL, -2)));
    if (column.bottom < -1 - SOIL) {
        tower.paint(materials.island, boxOf(at(column.x), at(column.y), Span(column.bottom, -2 - SOIL)));
    }
    if (!walked) {
        int tall = HEDGE;
        if (roll(column.hash, LAMP_SALT) < TALLER_ODDS) {
            tall += 1;
        }
        tower.paint(materials.hedge, boxOf(at(column.x), at(column.y), Span(0, tall - 1)));
    }
}

void strand(Turtle tower, ref const Column column, ref const Materials materials, Pass pass) {
    if (roll(column.hash, STRAND_SALT) < STRAND_ODDS) {
        int end = column.bottom - LEAST_STRAND - cast(int)(mixed(column.hash, STRAND_SALT) % STRAND_CHOICES);
        if (pass == Pass.paint) {
            tower.paint(materials.vine, boxOf(at(column.x), at(column.y), Span(end + 1, column.bottom - 1)));
        }
        layLamp(tower, pass, materials.fruit, boxOf(at(column.x), at(column.y), at(end)), Cover.over);
    }
}

void prize(Turtle tower, ref const Walk walk, ref const Maze maze, Pass pass) {
    Span x = at(walk.room.i * PITCH + cast(int) walk.middle.x);
    Span y = at(walk.room.j * PITCH + cast(int) walk.middle.y);
    if (walk.room.away > CHEST_FROM * RADIUS && roll(walk.room.id, CHEST_SALT) < CHEST_ODDS) {
        if (pass == Pass.paint) {
            tower.paint(maze.chest, boxOf(x, y, at(0)));
        }
    } else {
        layLamp(tower, pass, maze.lattice.materials.wayLamp, boxOf(x, y, at(-1)), Cover.over);
    }
}

void quarterOf(Turtle corner, ref const Maze maze, Pass pass) {
    Quarter quarter = Quarter.of(corner);
    Turtle tower = upright(corner);
    int cells = tower.column().high + 1;
    Slope slope = Slope.of(quarter, cells);
    uint inside = 0;
    foreach (i; 0 .. ROOMS) {
        foreach (j; 0 .. ROOMS) {
            Room room = Room.of(quarter, i, j);
            if (room.isInside) {
                inside += 1;
                Walk walk = Walk.of(room, maze.lattice.tuning.mazeLoopOdds);
                foreach (y; 0 .. PITCH) {
                    foreach (x; 0 .. PITCH) {
                        if (walk.isLand(x, y)) {
                            int acrossAll = i * PITCH + x;
                            int alongAll = j * PITCH + y;
                            ulong hash = mixed(room.id, mixed(quarter.along, x) ^ mixed(quarter.aside, y));
                            Column column = Column(acrossAll, alongAll, hash, bottomAt(slope.at(acrossAll + 0.5, alongAll + 0.5), hash));
                            if (pass == Pass.paint) {
                                bool walked = walk.isPath(x, y) || (room.isHub && awayFrom(Spot.init, acrossAll + 0.5, alongAll + 0.5) < PLAZA);
                                ground(tower, column, walked, maze.lattice.materials);
                            }
                            strand(tower, column, maze.lattice.materials, pass);
                        }
                    }
                }
                if (walk.count == 1) {
                    prize(tower, walk, maze, pass);
                }
            }
        }
    }
    if (inside == ROOMS * ROOMS && roll(quarter.spot, LAMP_SALT) < LAMP_ODDS) {
        Span between = Span(PITCH - 1, PITCH);
        layLamp(tower, pass, maze.lattice.materials.wayLamp, boxOf(between, between, at(HEDGE)), Cover.over);
    }
}

void maze(Pass pass)(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle face = Turtle(api, site);
    if (face.openPen().fromFoot() < RADIUS + 2 * face.edgeCells()) {
        foreach (corner; cornersOf(face)) {
            quarterOf(corner, dataOf!Maze(data), pass);
        }
    }
}

struct Overhead {
    Drawing top;
    double cell = 0;

    static Overhead of(Turtle foot, int edges) {
        return Overhead(upright(foot).openPen().forward(edges * foot.edgeCells()), foot.edgeLength() / foot.edgeCells());
    }

    double deepAt(Drawing pen) const {
        double[4] normal = top.pen.frame[AHEAD_COLUMN .. AHEAD_COLUMN + 4];
        double[4] point = pen.pen.frame[TIME_COLUMN .. TIME_COLUMN + 4];
        return asinh(-minkowski(normal, point)) / cell;
    }

    Drawing over(Drawing pen) const {
        double[4] normal = top.pen.frame[AHEAD_COLUMN .. AHEAD_COLUMN + 4];
        double[4] point = pen.pen.frame[TIME_COLUMN .. TIME_COLUMN + 4];
        double height = minkowski(normal, point);
        double size = sqrt(1 + height * height);
        Drawing made = pen;
        foreach (axis; 0 .. 4) {
            made.pen.frame[TIME_COLUMN + axis] = (point[axis] - height * normal[axis]) / size;
        }
        return made;
    }
}

void hangingRoot(Drawing from, ref const Overhead overhead, double into, Material wood) {
    double deep = overhead.deepAt(from);
    Drawing target = overhead.over(from);
    Drawing pen = from;
    double left = deep - into;
    while (left > 0) {
        double share = 1 - left / deep;
        double radius = ROOT_LOW + (ROOT_HIGH - ROOT_LOW) * share;
        Aimed aim = aimedAt(pen, target, overhead.cell);
        pen = aim.pen.turn(pen.pickBetween(-ROOT_WANDER, ROOT_WANDER), pen.pickBetween(-ROOT_WANDER, ROOT_WANDER)).limb(wood, ROOT_STEP, radius, radius + 0.1);
        if (pen.rollUnit() < SIDE_ROOT_ODDS) {
            pen.roll(pen.pickBetween(-2 * QUARTER_TURN, 2 * QUARTER_TURN)).turn(0, SIDE_ROOT_ANGLE).limb(wood, SIDE_ROOT_LENGTH, SIDE_ROOT_LOW, SIDE_ROOT_HIGH);
        }
        left -= ROOT_STEP;
    }
}

void mazeRoots(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    const(Lattice)* lattice = dataOf!Maze(data).lattice;
    Turtle foot = Turtle(api, site);
    int cells = foot.edgeCells();
    Overhead overhead = Overhead.of(foot, risen.edges);
    double into = ROOT_INTO_EDGES * cells;
    foreach (side; 0 .. FOOT_WAYS) {
        Drawing first = foot.openPen().turn(side * QUARTER_TURN, 0).forward(cells);
        hangingRoot(first, overhead, into, lattice.materials.root);
        foreach (turned; ONWARD) {
            hangingRoot(first.turn(turned, 0).forward(cells), overhead, into, lattice.materials.root);
        }
    }
}

double rootSpread(int edges) {
    return ROOTS_ASIDE_EDGES / edges;
}

void hangMaze(const(Declare)* declare, KindTag ground, double abyssEdges) {
    declare.tileReach(declare, ground, REACH_ABOVE, REACH_BELOW);
    declare.abyss(declare, ground, abyssEdges);
    declare.under(declare, ground, mazeLook(), Below.withinBottom, abyssEdges + SEEN_OVER_EDGES, SEEN_UNITS);
}
