module plugins.staircases.staircases;

import core.stdc.math : asin, atanh, cosh, floor, sinh, tanh;
import plugins.api.api : Box, Down, Material, Rhythm, Span, Spot, Weight;
import plugins.api.binding : bound;
import plugins.api.content : Content;
import plugins.turtle.turtle : Drawing, HALF_TURN, PI, QUARTER_TURN, Tread, Turtle, boxOf, lowerOf, middle, treadAround, upright;

enum int FOOTING = 8;
enum int DOOR_HEIGHT = 3;
enum Weight WHOLE_WEIGHT = Weight(1, 1);
enum Span LANE = Span(0, 2);
enum float LANE_MIDDLE = 1.5f;
enum float BESIDE_LANE = -2;
enum int TREAD_DEEP = 2;

struct Materials {
    Material stone;
    Material tread;
    Material landing;
    Material glass;
    Material mist;
    Material tide;
    Material ember;
    Material water;
    Material wire;
    Material lever;
    Material signalLamp;
    Material lens;
    Material sunlight;
    Material soil;
    Material bench;
    Material beam;
    Material deck;
    Material goal;
}

__gshared Materials materials;

void resolveStaircases(const(Content)* content) {
    materials = content.bound!Materials("staircases:materials");
}

struct Seen {
    Turtle from;
    Spot stand;
    Spot toward;
}

void footing(Turtle tower, Span x, Span y) {
    tower.fill(materials.stone, boxOf(x, y, Span(-FOOTING, -1)));
}

enum int LOOP_REACH = 14;
enum int LOOP_HALF = 10;
enum int LOOP_BAND = 2;
enum int LOOP_LANDING = LOOP_REACH - LOOP_HALF;
enum Span LOOP_LANE = Span(0, 3);
enum int LOOP_STRIP = 2;
enum Span LOOP_DOOR = Span(-1, 0);
enum int LOOP_GUTTER = 3;
enum uint LOOP_LAPS = 2;
enum size_t LOOP_STOPS = 8;

int loopHalfWidth(int row) {
    int away = row;
    if (row < 0) {
        away = -row - 1;
    }
    return lowerOf(LOOP_HALF, LOOP_REACH - away);
}

bool isInLoop(int x, int row) {
    if (row < -LOOP_HALF || row >= LOOP_HALF) {
        return false;
    } else {
        int half = loopHalfWidth(row);
        return x >= -half && x < half;
    }
}

bool isLoopFace(int x, int row) {
    return !isInLoop(x, row) && (isInLoop(x - 1, row) || isInLoop(x + 1, row) || isInLoop(x, row - 1) || isInLoop(x, row + 1));
}

Seen alwaysUp(Turtle at) {
    Turtle tower = upright(at);
    int outer = LOOP_HALF + LOOP_BAND;
    int top = 2 * LOOP_HALF;
    Span wide = Span(-outer, outer - 1);
    Span walls = Span(LOOP_LANE.low - 1, LOOP_LANE.high + 1);
    Span inside = Span(-LOOP_HALF, LOOP_HALF - 1);
    Span room = Span(0, top - 1);
    Span right = Span(0, LOOP_HALF - 1);
    Span left = Span(-LOOP_HALF, -1);
    Span lower = Span(0, LOOP_HALF - 1);
    Span upper = Span(LOOP_HALF, top - 1);
    footing(tower, wide, walls);
    tower.paint(materials.stone, boxOf(wide, walls, Span(-LOOP_BAND, top + LOOP_BAND - 1)));
    tower.paint(materials.glass, boxOf(inside, Span(walls.low, walls.low), room));
    tower.paint(materials.glass, boxOf(inside, Span(walls.high, walls.high), room));
    foreach (row; -LOOP_HALF .. LOOP_HALF) {
        int half = loopHalfWidth(row);
        tower.paint(Material.none, boxOf(Span(-half, half - 1), LOOP_LANE, Span(row + LOOP_HALF, row + LOOP_HALF)));
    }
    foreach (row; -outer .. outer) {
        foreach (x; -outer .. outer) {
            if (isLoopFace(x, row)) {
                tower.paint(materials.water, boxOf(Span(x, x), Span(LOOP_GUTTER, LOOP_GUTTER), Span(row + LOOP_HALF, row + LOOP_HALF)));
            }
        }
    }
    tower.paint(Material.none, boxOf(LOOP_DOOR, Span(walls.low, walls.low), Span(0, DOOR_HEIGHT - 1)));
    tower.zone(boxOf(right, LOOP_LANE, lower), Down.zLow, WHOLE_WEIGHT);
    tower.zone(boxOf(right, LOOP_LANE, upper), Down.xHigh, WHOLE_WEIGHT);
    tower.zone(boxOf(left, LOOP_LANE, upper), Down.zHigh, WHOLE_WEIGHT);
    tower.zone(boxOf(left, LOOP_LANE, lower), Down.xLow, WHOLE_WEIGHT);
    tower.zone(boxOf(inside, LOOP_LANE, Span(0, LOOP_STRIP - 1)), Down.zLow, WHOLE_WEIGHT);
    tower.zone(boxOf(Span(LOOP_HALF - LOOP_STRIP, LOOP_HALF - 1), LOOP_LANE, room), Down.xHigh, WHOLE_WEIGHT);
    tower.zone(boxOf(inside, LOOP_LANE, Span(top - LOOP_STRIP, top - 1)), Down.zHigh, WHOLE_WEIGHT);
    tower.zone(boxOf(Span(-LOOP_HALF, LOOP_STRIP - LOOP_HALF - 1), LOOP_LANE, room), Down.xLow, WHOLE_WEIGHT);
    return Seen(tower, Spot(0, -8, 2), Spot(0, 0, 2));
}

Spot[LOOP_STOPS] loopStops() {
    float lane = LANE_MIDDLE;
    float half = LOOP_HALF;
    float top = 2 * LOOP_HALF;
    float landing = LOOP_LANDING;
    return [Spot(2 - landing, lane, 0), Spot(landing - 1, lane, 0), Spot(half, lane, half - landing + 2), Spot(half, lane, half + landing - 1), Spot(landing - 2, lane, top), Spot(1 - landing, lane, top), Spot(-half, lane, half + landing - 2), Spot(-half, lane, half - landing + 1)];
}

void alwaysUpRoute(Turtle at) {
    Turtle tower = upright(at);
    Spot[LOOP_STOPS] stops = loopStops();
    foreach (lap; 0 .. LOOP_LAPS) {
        foreach (stop; stops) {
            tower.stop(stop.x, stop.y, stop.z);
        }
    }
    tower.stop(stops[0].x, stops[0].y, stops[0].z);
    tower.entrance(0, -4, 0);
}

enum int HALL_LOW = -10;
enum int HALL_SIDE = 20;
enum int FLIGHT_RISE = 4;
enum int FLIGHT_RUN = FLIGHT_RISE * TREAD_DEEP;
enum int FLIGHT_AT = 12;
enum int FLIGHT_WIDE = 3;
enum int HALL_STRIP = 2;
enum uint AXES = 3;
enum Span HALL_DOOR = Span(6, 7);
enum Span HALL_WINDOW = Span(-6, 5);
enum Span HALL_WINDOW_HIGH = Span(4, 15);
immutable int[AXES] HALL_CORNER = [HALL_LOW, HALL_LOW, 0];

struct Flight {
    uint run;
    uint climb;
    uint wide;

    static Flight of(uint set) {
        return Flight(set, (set + 2) % AXES, (set + 1) % AXES);
    }

    Box box(Span along, Span up, Span across) const {
        Span[AXES] spans;
        spans[run] = Span(HALL_CORNER[run] + along.low, HALL_CORNER[run] + along.high);
        spans[climb] = Span(HALL_CORNER[climb] + up.low, HALL_CORNER[climb] + up.high);
        spans[wide] = Span(HALL_CORNER[wide] + across.low, HALL_CORNER[wide] + across.high);
        return boxOf(spans[0], spans[1], spans[2]);
    }

    Spot spot(float along, float up, float across) const {
        float[AXES] at;
        at[run] = HALL_CORNER[run] + along;
        at[climb] = HALL_CORNER[climb] + up;
        at[wide] = HALL_CORNER[wide] + across;
        return Spot(at[0], at[1], at[2]);
    }

    Down down() const {
        return cast(Down)(2 * climb);
    }
}

Seen threeDowns(Turtle at) {
    Turtle tower = upright(at);
    int high = HALL_LOW + HALL_SIDE;
    Span shell = Span(HALL_LOW - 1, high);
    Span inside = Span(HALL_LOW, high - 1);
    footing(tower, shell, shell);
    tower.paint(materials.stone, boxOf(shell, shell, Span(-1, HALL_SIDE)));
    tower.paint(Material.none, boxOf(inside, inside, Span(0, HALL_SIDE - 1)));
    tower.paint(materials.glass, boxOf(Span(high, high), HALL_WINDOW, HALL_WINDOW_HIGH));
    tower.paint(materials.glass, boxOf(HALL_WINDOW, Span(high, high), HALL_WINDOW_HIGH));
    tower.paint(Material.none, boxOf(HALL_DOOR, Span(high, high), Span(0, DOOR_HEIGHT - 1)));
    foreach (set; 0 .. AXES) {
        Flight flight = Flight.of(set);
        foreach (step; 0 .. FLIGHT_RISE) {
            int from = FLIGHT_RUN - TREAD_DEEP * (step + 1);
            tower.paint(materials.tread, flight.box(Span(from, from + TREAD_DEEP - 1), Span(0, step), Span(FLIGHT_AT, FLIGHT_AT + FLIGHT_WIDE - 1)));
        }
    }
    foreach (set; 0 .. AXES) {
        Flight flight = Flight.of(set);
        tower.zone(flight.box(Span(0, FLIGHT_RUN + 1), Span(0, FLIGHT_RISE + 3), Span(FLIGHT_AT - 1, FLIGHT_AT + FLIGHT_WIDE)), flight.down(), WHOLE_WEIGHT);
    }
    foreach (set; 0 .. AXES) {
        Flight flight = Flight.of(set);
        Span rest = Span(HALL_STRIP, HALL_SIDE - 1);
        tower.zone(flight.box(rest, Span(0, HALL_STRIP - 1), rest), flight.down(), WHOLE_WEIGHT);
    }
    return Seen(tower, Spot(middle(HALL_DOOR), high + 1.5f, 2), Spot(middle(HALL_DOOR), high - 4, 2));
}

void threeDownsRoute(Turtle at) {
    Turtle tower = upright(at);
    int high = HALL_LOW + HALL_SIDE;
    float lane = FLIGHT_AT + FLIGHT_WIDE / 2.0f;
    tower.stop(middle(HALL_DOOR), high - 2, 0);
    foreach (set; 0 .. AXES + 1) {
        Flight flight = Flight.of(set % AXES);
        Spot foot = flight.spot(FLIGHT_RUN + 1.5f, 0, lane);
        tower.stop(foot.x, foot.y, foot.z);
        if (set < AXES) {
            Spot head = flight.spot(0, FLIGHT_RISE + 2, lane);
            tower.stop(head.x, head.y, head.z);
        }
    }
    tower.entrance(middle(HALL_DOOR), high + 1.5f, 0);
}

enum int TIMED_TREADS = 3;
enum int TIMED_LANDING = 2;
enum int FAMILIES = 3;

Seen timedStair(Turtle at) {
    Turtle tower = upright(at);
    Material[FAMILIES] families = [materials.mist, materials.tide, materials.ember];
    Span column = tower.column();
    footing(tower, column, LANE);
    int x = column.low;
    int top = 0;
    foreach (family; families) {
        foreach (step; 0 .. TIMED_TREADS) {
            tower.paint(family, boxOf(Span(x, x + TREAD_DEEP - 1), LANE, Span(top, top)));
            x += TREAD_DEEP;
            top += 1;
        }
        tower.paint(materials.landing, boxOf(Span(x, x + TIMED_LANDING - 1), LANE, Span(0, top - 1)));
        x += TIMED_LANDING;
    }
    return Seen(tower, Spot(0, -8, 3), Spot(0, 1, 4));
}

void timedStairRoute(Turtle at) {
    Turtle tower = upright(at);
    int low = tower.column().low;
    int flight = TIMED_TREADS * TREAD_DEEP + TIMED_LANDING;
    tower.stop(low + 1, BESIDE_LANE, 0);
    tower.stop(low + 1, LANE_MIDDLE, 1);
    foreach (landing; 1 .. FAMILIES + 1) {
        tower.stop(low + landing * flight - TIMED_LANDING / 2.0f, LANE_MIDDLE, landing * TIMED_TREADS);
    }
    tower.entrance(low + 1, -4, 0);
}

enum int SPLIT_HEIGHT = 6;
enum Span SPLIT_PLATFORM = Span(-12, -9);
enum int SPLIT_FROM = -8;
enum Span SPLIT_LANDING = Span(4, 11);
enum Span SPLIT_PILLAR = Span(10, 11);

Seen convexConcave(Turtle at) {
    Turtle tower = upright(at);
    footing(tower, tower.column(), LANE);
    tower.paint(materials.stone, boxOf(SPLIT_PLATFORM, LANE, Span(0, SPLIT_HEIGHT - 1)));
    foreach (step; 0 .. SPLIT_HEIGHT - 1) {
        int from = LANE.low - TREAD_DEEP * (step + 1);
        tower.paint(materials.tread, boxOf(SPLIT_PLATFORM, Span(from, from + TREAD_DEEP - 1), Span(0, SPLIT_HEIGHT - 2 - step)));
    }
    foreach (step; 0 .. SPLIT_HEIGHT) {
        int from = SPLIT_FROM + TREAD_DEEP * step;
        Span tread = Span(from, from + TREAD_DEEP - 1);
        tower.paint(materials.mist, boxOf(tread, LANE, Span(SPLIT_HEIGHT + step, SPLIT_HEIGHT + step)));
        if (step < SPLIT_HEIGHT - 1) {
            tower.paint(materials.tide, boxOf(tread, LANE, Span(SPLIT_HEIGHT - 2 - step, SPLIT_HEIGHT - 2 - step)));
        }
    }
    tower.paint(materials.landing, boxOf(SPLIT_LANDING, LANE, Span(2 * SPLIT_HEIGHT - 1, 2 * SPLIT_HEIGHT - 1)));
    tower.paint(materials.stone, boxOf(SPLIT_PILLAR, LANE, Span(0, 2 * SPLIT_HEIGHT - 2)));
    tower.paint(materials.goal, boxOf(Span(SPLIT_LANDING.low, SPLIT_PILLAR.low - 1), LANE, Span(-1, -1)));
    return Seen(tower, Spot(0, -8, SPLIT_HEIGHT), Spot(0, 1, SPLIT_HEIGHT));
}

void convexConcaveRoute(Turtle at) {
    Turtle tower = upright(at);
    float platform = middle(SPLIT_PLATFORM);
    float landing = SPLIT_LANDING.low + 2.5f;
    float foot = LANE.low - TREAD_DEEP * (SPLIT_HEIGHT - 1) - 1.5f;
    tower.stop(platform, foot, 0);
    tower.stop(platform, LANE_MIDDLE, SPLIT_HEIGHT);
    tower.stop(landing, LANE_MIDDLE, 2 * SPLIT_HEIGHT);
    tower.stop(landing, LANE_MIDDLE, 0);
    tower.entrance(platform, foot, 0);
}

enum int SOBER_DECK = 4;
enum Span SOBER_PIER = Span(-4, -3);
enum Span SOBER_FLOOR = Span(-2, 3);
enum int SOBER_END = 4;
enum int SOBER_WALL = 5;
enum Span SOBER_GOAL = Span(6, 10);
enum int SOBER_ROOM = 3;

Seen soberStair(Turtle at) {
    Turtle tower = upright(at);
    Span column = tower.column();
    Span walls = Span(LANE.low - 1, LANE.high + 1);
    Span under = Span(SOBER_FLOOR.low, column.high);
    footing(tower, column, walls);
    foreach (step; 0 .. SOBER_DECK) {
        int from = column.low + TREAD_DEEP * step;
        tower.paint(materials.tread, boxOf(Span(from, from + TREAD_DEEP - 1), LANE, Span(0, step)));
    }
    tower.paint(materials.stone, boxOf(SOBER_PIER, LANE, Span(0, SOBER_DECK - 1)));
    tower.paint(materials.stone, boxOf(under, walls, Span(0, SOBER_DECK - 1)));
    tower.paint(Material.none, boxOf(Span(SOBER_FLOOR.low, SOBER_GOAL.high), LANE, Span(0, SOBER_ROOM - 1)));
    tower.paint(Material.none, boxOf(SOBER_FLOOR, LANE, Span(SOBER_ROOM, SOBER_DECK - 1)));
    tower.paint(materials.mist, boxOf(SOBER_FLOOR, LANE, Span(SOBER_DECK - 1, SOBER_DECK - 1)));
    tower.paint(materials.mist, boxOf(Span(SOBER_WALL, SOBER_WALL), LANE, Span(0, SOBER_ROOM - 1)));
    tower.paint(materials.stone, boxOf(Span(SOBER_END, SOBER_END), LANE, Span(SOBER_DECK, SOBER_DECK + SOBER_ROOM - 1)));
    tower.paint(materials.sunlight, boxOf(Span(SOBER_END, SOBER_END), Span(1, 1), Span(SOBER_DECK + 1, SOBER_DECK + 1)));
    tower.paint(materials.goal, boxOf(SOBER_GOAL, LANE, Span(-1, -1)));
    return Seen(tower, Spot(0, -8, SOBER_DECK), Spot(0, 1, SOBER_DECK));
}

void soberStairRoute(Turtle at) {
    Turtle tower = upright(at);
    int low = tower.column().low;
    tower.stop(low + 1, BESIDE_LANE, 0);
    tower.stop(low + 1, LANE_MIDDLE, 1);
    tower.stop(middle(SOBER_PIER), LANE_MIDDLE, SOBER_DECK);
    tower.stop(SOBER_FLOOR.high + 0.5f, LANE_MIDDLE, SOBER_DECK);
    tower.stop(middle(SOBER_GOAL), LANE_MIDDLE, 0);
    tower.entrance(low + 1, -4, 0);
}

enum int BACKWARD_TREADS = 8;
enum int BACKWARD_FROM = -9;
enum int BACKWARD_LENS = -11;
enum Span BACKWARD_LANDING = Span(7, 11);
enum Span BACKWARD_PILLAR = Span(10, 11);

Seen backwardStair(Turtle at) {
    Turtle tower = upright(at);
    footing(tower, tower.column(), LANE);
    tower.paint(materials.stone, boxOf(Span(BACKWARD_LENS, BACKWARD_LENS), Span(1, 1), Span(0, 0)));
    tower.paint(materials.lens, boxOf(Span(BACKWARD_LENS, BACKWARD_LENS), Span(1, 1), Span(1, 1)));
    foreach (step; 0 .. BACKWARD_TREADS) {
        int from = BACKWARD_FROM + TREAD_DEEP * step;
        tower.paint(materials.mist, boxOf(Span(from, from + TREAD_DEEP - 1), LANE, Span(step, step)));
    }
    tower.paint(materials.landing, boxOf(BACKWARD_LANDING, LANE, Span(BACKWARD_TREADS - 1, BACKWARD_TREADS - 1)));
    tower.paint(materials.stone, boxOf(BACKWARD_PILLAR, LANE, Span(0, BACKWARD_TREADS - 2)));
    return Seen(tower, Spot(BACKWARD_LENS, -6, 2), Spot(BACKWARD_LENS + 2, 1, 2));
}

void backwardStairRoute(Turtle at) {
    Turtle tower = upright(at);
    tower.stop(BACKWARD_FROM + 0.5f, BESIDE_LANE, 0);
    tower.stop(BACKWARD_FROM + 0.5f, LANE_MIDDLE, 1);
    tower.stop(BACKWARD_LANDING.low + 2, LANE_MIDDLE, BACKWARD_TREADS);
    tower.entrance(BACKWARD_FROM, -4, 0);
}

enum double BEAM_RADIUS = 1.5;

struct Beam {
    double edge;
    double low;
    int cells;

    double riseOver(double along) const {
        return atanh(tanh(low) * cosh(along));
    }

    double lengthTo(double along) const {
        return atanh(tanh(along) * cosh(low));
    }

    double slopeAt(double along) const {
        return asin(sinh(along) * sinh(low)) * HALF_TURN / PI;
    }

    double inCells(double units) const {
        return units * cells / edge;
    }

    double cellsOver(int edges) const {
        return inCells(riseOver(edges * edge));
    }

    int topOver(int edges) const {
        return cast(int) floor(cellsOver(edges) + BEAM_RADIUS + 0.5);
    }
}

Drawing over(Turtle vertex, double cells) {
    int edge = vertex.edgeCells();
    int whole = cast(int) floor(cells / edge);
    return vertex.pitchUp().forward(whole).openPen().forward(cells - whole * edge).turn(0, -QUARTER_TURN);
}

void span(Turtle low, ref const Beam beam, int from) {
    double near = from * beam.edge;
    double far = near + beam.edge;
    double half = beam.inCells(beam.lengthTo(far) - beam.lengthTo(near)) / 2;
    Drawing outward = over(low.forward(from), beam.cellsOver(from)).turn(0, beam.slopeAt(near));
    outward.limbBuilt(materials.beam, half, BEAM_RADIUS, BEAM_RADIUS);
    Drawing back = over(low.forward(from + 1), beam.cellsOver(from + 1)).turn(HALF_TURN, 0).turn(0, -beam.slopeAt(far));
    back.limbBuilt(materials.beam, half, BEAM_RADIUS, BEAM_RADIUS);
}

enum int LONG_TREADS = 40;
enum int LONG_EDGES = 2;
enum int MOST_SHORT_TREADS = 10;
enum Span SHORT_LANE = Span(-1, 1);
enum int SPIRAL_INNER = 1;
enum int SPIRAL_WIDTH = 3;
enum int SPIRAL_SIDES = 1;
enum int SPIRAL_TURN = 4 * (SPIRAL_SIDES + 1);
enum int SPIRAL_PHASE = 3;
enum int SPIRAL_HEADROOM = 4;

Beam longBeam(Turtle line) {
    int cells = line.edgeCells();
    double edge = line.edgeLength();
    double top = (LONG_TREADS - BEAM_RADIUS) * edge / cells;
    return Beam(edge, atanh(tanh(top) / cosh(LONG_EDGES * edge)), cells);
}

int shortTreads(ref const Beam beam) {
    return lowerOf(beam.topOver(0), MOST_SHORT_TREADS);
}

Tread spiralTread(int index) {
    return treadAround(SPIRAL_INNER, SPIRAL_WIDTH, SPIRAL_SIDES, index + SPIRAL_PHASE);
}

void longStair(Turtle tower) {
    int reach = SPIRAL_INNER + SPIRAL_WIDTH;
    Span ring = Span(-reach, reach - 1);
    Span post = Span(-SPIRAL_INNER, SPIRAL_INNER - 1);
    footing(tower, ring, ring);
    tower.paint(Material.none, boxOf(ring, ring, Span(0, LONG_TREADS - SPIRAL_HEADROOM)));
    foreach (index; 0 .. SPIRAL_TURN) {
        Tread tread = spiralTread(index);
        tower.paint(materials.tread, boxOf(tread.x, tread.y, Span(0, LONG_TREADS - 1)), Rhythm(SPIRAL_TURN, index, 1));
    }
    tower.paint(materials.stone, boxOf(post, post, Span(0, LONG_TREADS - SPIRAL_HEADROOM)));
}

Seen longShort(Turtle at) {
    Turtle line = at.left().left();
    Beam beam = longBeam(line);
    foreach (from; 0 .. LONG_EDGES) {
        span(line, beam, from);
    }
    int treads = shortTreads(beam);
    foreach (step; 0 .. treads) {
        int from = -TREAD_DEEP * (treads - step);
        line.paint(materials.tread, boxOf(SHORT_LANE, Span(0, step), Span(from, from + TREAD_DEEP - 1)));
    }
    longStair(upright(line.forward(LONG_EDGES)));
    return Seen(line, Spot(9, 2, -6), Spot(0, 4, 6));
}

void longShortRoute(Turtle at) {
    Turtle line = at.left().left();
    Beam beam = longBeam(line);
    int treads = shortTreads(beam);
    Turtle tower = upright(line.forward(LONG_EDGES));
    line.stop(0, 0, -TREAD_DEEP * treads - 1.5f);
    line.stop(0, treads, -1);
    line.forward(1).stop(0, cast(float)(beam.cellsOver(1) + BEAM_RADIUS), 0);
    foreach_reverse (index; 0 .. LONG_TREADS) {
        Tread tread = spiralTread(index);
        int stand = index + 1;
        tower.forward(stand / beam.cells).stop(middle(tread.x), middle(tread.y), stand % beam.cells);
    }
    line.entrance(0, 0, -TREAD_DEEP * treads - 4);
}

enum int BRIDGE_LOW = 5;
enum Span BRIDGE_TOWER = Span(-2, 4);
enum Span BRIDGE_DECK = Span(2, 4);
enum int BRIDGE_DEEP = 4;
enum float BRIDGE_WALK = 1;
enum float DECK_WALK = 3.5f;

Beam bridgeBeam(Turtle line) {
    int cells = line.edgeCells();
    double edge = line.edgeLength();
    return Beam(edge, BRIDGE_LOW * edge / cells, cells);
}

Seen bridge(Turtle at) {
    Turtle line = at.left().left();
    Turtle mid = line.forward(1);
    Turtle far = line.forward(2);
    Beam beam = bridgeBeam(line);
    int top = beam.topOver(1);
    span(mid, beam, 0);
    span(mid.left().left(), beam, 0);
    foreach (step; 0 .. top) {
        int from = -BRIDGE_DEEP - TREAD_DEEP * (top - step);
        line.paint(materials.tread, boxOf(BRIDGE_TOWER, Span(0, step), Span(from, from + TREAD_DEEP - 1)));
    }
    line.paint(materials.stone, boxOf(BRIDGE_TOWER, Span(0, top - 1), Span(-BRIDGE_DEEP, -1)));
    far.paint(materials.stone, boxOf(BRIDGE_TOWER, Span(0, top - 1), Span(0, BRIDGE_DEEP - 1)));
    line.paint(materials.deck, boxOf(BRIDGE_DECK, Span(top - 1, top - 1), Span(0, beam.cells - 1)));
    mid.paint(materials.deck, boxOf(BRIDGE_DECK, Span(top - 1, top - 1), Span(0, beam.cells - 1)));
    return Seen(mid, Spot(11, 2, 0), Spot(0, BRIDGE_LOW, 0));
}

void bridgeRoute(Turtle at) {
    Turtle line = at.left().left();
    Turtle mid = line.forward(1);
    Turtle far = line.forward(2);
    Beam beam = bridgeBeam(line);
    int top = beam.topOver(1);
    float half = beam.cells / 2.0f;
    line.stop(BRIDGE_WALK, 0, -BRIDGE_DEEP - TREAD_DEEP * top - 1.5f);
    line.stop(BRIDGE_WALK, top, -BRIDGE_DEEP / 2.0f);
    mid.stop(0, cast(float)(BRIDGE_LOW + BEAM_RADIUS), 0);
    far.stop(BRIDGE_WALK, top, BRIDGE_DEEP / 2.0f);
    far.stop(DECK_WALK, top, BRIDGE_DEEP / 2.0f);
    mid.stop(DECK_WALK, top, half);
    mid.stop(DECK_WALK, top, 0);
    mid.stop(DECK_WALK, top, -half);
    line.stop(DECK_WALK, top, 1);
    line.stop(BRIDGE_WALK, top, -BRIDGE_DEEP / 2.0f);
    line.entrance(BRIDGE_WALK, 0, -BRIDGE_DEEP - TREAD_DEEP * top - 4);
}

enum Span PLATE = Span(-8, 7);
enum int PLATE_CELL = 5;
enum int MOBIUS_CEILING = 10;
enum Span MOBIUS_ROOF = Span(-11, -4);
enum Span MOBIUS_WELL = Span(-11, -9);
enum Span MOBIUS_DOOR = Span(9, 10);
enum int MOBIUS_WIRE = 2;
enum int MOBIUS_LEVER = 0;
enum int MOBIUS_LAMP = 2;

Seen mobius(Turtle at) {
    Turtle tower = upright(at);
    Span column = tower.column();
    Span walls = Span(LANE.low - 1, LANE.high + 1);
    Span inside = Span(column.low + 1, column.high - 1);
    Span tall = Span(0, MOBIUS_CEILING);
    footing(tower, column, walls);
    tower.paint(materials.stone, boxOf(column, walls, Span(-1, MOBIUS_CEILING)));
    tower.paint(materials.glass, boxOf(inside, Span(walls.low, walls.low), tall));
    tower.paint(materials.glass, boxOf(inside, Span(walls.high, walls.high), tall));
    tower.paint(Material.none, boxOf(inside, LANE, tall));
    tower.paint(materials.stone, boxOf(MOBIUS_ROOF, LANE, Span(MOBIUS_CEILING, MOBIUS_CEILING)));
    tower.paint(materials.deck, boxOf(PLATE, LANE, Span(PLATE_CELL, PLATE_CELL)));
    tower.paint(materials.wire, boxOf(PLATE, Span(MOBIUS_WIRE, MOBIUS_WIRE), Span(PLATE_CELL, PLATE_CELL)));
    tower.paint(materials.lever, boxOf(Span(MOBIUS_LEVER, MOBIUS_LEVER), Span(walls.high, walls.high), Span(PLATE_CELL, PLATE_CELL)));
    tower.paint(materials.signalLamp, boxOf(Span(MOBIUS_LAMP, MOBIUS_LAMP), Span(walls.high, walls.high), Span(PLATE_CELL, PLATE_CELL)));
    tower.paint(Material.none, boxOf(MOBIUS_DOOR, Span(walls.low, walls.low), Span(0, DOOR_HEIGHT - 1)));
    tower.zone(boxOf(Span(MOBIUS_WELL.low, PLATE.high), LANE, Span(0, PLATE_CELL - 1)), Down.zHigh, WHOLE_WEIGHT);
    tower.zone(boxOf(MOBIUS_WELL, LANE, Span(PLATE_CELL, MOBIUS_CEILING - 1)), Down.zHigh, WHOLE_WEIGHT);
    return Seen(tower, Spot(0, -8, PLATE_CELL), Spot(0, 1, PLATE_CELL));
}

void mobiusRoute(Turtle at) {
    Turtle tower = upright(at);
    float top = PLATE_CELL + 1;
    float under = PLATE_CELL;
    float well = middle(MOBIUS_WELL);
    tower.stop(0, LANE_MIDDLE, top);
    tower.stop(PLATE.high + 0.5f, LANE_MIDDLE, top);
    tower.stop(PLATE.high + 2, LANE_MIDDLE, 0);
    tower.stop(PLATE.high - 2, LANE_MIDDLE, under);
    tower.stop(0, LANE_MIDDLE, under);
    tower.stop(PLATE.low, LANE_MIDDLE, under);
    tower.stop(well, LANE_MIDDLE, MOBIUS_CEILING);
    tower.stop(PLATE.low + 2, LANE_MIDDLE, top);
    tower.stop(0, LANE_MIDDLE, top);
    tower.entrance(middle(MOBIUS_DOOR), -4, 0);
}

enum int STOREY = 6;
enum int STOREYS = 3;
enum Span BREED_NEAR = Span(0, 2);
enum Span BREED_FAR = Span(3, 5);
enum Span BREED_WIDE = Span(0, 5);
enum Span BREED_LOW_END = Span(-12, -7);
enum Span BREED_HIGH_END = Span(6, 11);
enum int BREED_FROM = -6;
enum double LIGHTER = 0.1;

Span breedEnd(int landing) {
    if (landing % 2 == 0) {
        return BREED_LOW_END;
    } else {
        return BREED_HIGH_END;
    }
}

int breedOuter(int landing) {
    if (landing % 2 == 0) {
        return BREED_LOW_END.low;
    } else {
        return BREED_HIGH_END.high;
    }
}

Seen breedingStair(Turtle at) {
    Turtle tower = upright(at);
    Span column = tower.column();
    footing(tower, column, BREED_WIDE);
    foreach (flight; 0 .. STOREYS) {
        foreach (step; 0 .. STOREY) {
            int cell = STOREY * flight + step;
            if (flight % 2 == 0) {
                int from = BREED_FROM + TREAD_DEEP * step;
                tower.paint(materials.tread, boxOf(Span(from, from + TREAD_DEEP - 1), BREED_NEAR, Span(cell, cell)));
            } else {
                int from = BREED_HIGH_END.low - TREAD_DEEP * (step + 1);
                tower.paint(materials.tread, boxOf(Span(from, from + TREAD_DEEP - 1), BREED_FAR, Span(cell, cell)));
            }
        }
    }
    foreach (landing; 0 .. STOREYS + 1) {
        int level = STOREY * landing;
        int outer = breedOuter(landing);
        if (landing > 0) {
            tower.paint(materials.landing, boxOf(breedEnd(landing), BREED_WIDE, Span(level - 1, level - 1)));
        }
        tower.paint(materials.soil, boxOf(Span(outer, outer), Span(BREED_WIDE.low, BREED_WIDE.low), Span(level, level)));
        tower.paint(materials.bench, boxOf(Span(outer, outer), Span(BREED_WIDE.high, BREED_WIDE.high), Span(level, level)));
    }
    int top = STOREY * (STOREYS + 1);
    tower.zone(boxOf(column, BREED_WIDE, Span(0, top - 1)), Down.zLow, Weight(1, 1 - LIGHTER * (STOREYS + 1)));
    return Seen(tower, Spot(0, -8, STOREY), Spot(0, 1, STOREY));
}

void breedingStairRoute(Turtle at) {
    Turtle tower = upright(at);
    float near = middle(BREED_NEAR);
    float far = middle(BREED_FAR);
    tower.stop(middle(BREED_LOW_END), near, 0);
    foreach (landing; 1 .. STOREYS + 1) {
        float end = middle(breedEnd(landing));
        float arrives = near;
        float leaves = far;
        if (landing % 2 == 0) {
            arrives = far;
            leaves = near;
        }
        tower.stop(end, arrives, STOREY * landing);
        if (landing < STOREYS) {
            tower.stop(end, leaves, STOREY * landing);
        }
    }
    tower.entrance(middle(BREED_LOW_END), -4, 0);
}
