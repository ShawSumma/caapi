module plugins.staircases.staircases;

import common.material : Material;
import common.worldgen.site : Box, Down, Span, Spot;
import common.worldgen.tags : RoomTag, roomTag;
import plugins.turtle.turtle : Turtle, at, boxOf, centered, higherOf, lowerOf, middle, upright;

struct EndlessStairs {
}

struct GravityHall {
}

struct MobiusWalkway {
}

enum int FOOTING = 8;
enum int DOOR_HEIGHT = 3;
enum Span LANE = Span(0, 2);
enum float LANE_MIDDLE = 1.5f;
enum float BESIDE_LANE = -2;
enum int TREAD_DEEP = 2;
enum RoomTag LOOP_AREA = roomTag!EndlessStairs;
enum RoomTag HALL_AREA = roomTag!GravityHall;
enum RoomTag MOBIUS_AREA = roomTag!MobiusWalkway;

struct Materials {
    Material stone;
    Material tread;
    Material glass;
    Material water;
    Material wire;
    Material lever;
    Material signalLamp;
    Material deck;
}

struct Door {
    Span x;
    int wall;
    int outward;
}

struct Seen {
    Turtle from;
    Spot stand;
    Spot toward;
    Door door;
}

enum int ENTRY_HEADROOM = 4;

void entryDown(ref const Seen seen, int drop, ref const Materials materials) {
    foreach (step; 1 .. drop + 1) {
        int near = seen.door.wall + seen.door.outward * (TREAD_DEEP * step - 1);
        int far = seen.door.wall + seen.door.outward * TREAD_DEEP * step;
        Span y = Span(lowerOf(near, far), higherOf(near, far));
        int top = -1 - step;
        seen.from.paint(materials.stone, boxOf(seen.door.x, y, Span(-1 - drop, top)));
        seen.from.paint(Material.none, boxOf(seen.door.x, y, Span(top + 1, top + ENTRY_HEADROOM)));
    }
    int landing = seen.door.wall + seen.door.outward * TREAD_DEEP * drop;
    Span y = Span(lowerOf(landing - seen.door.outward, landing), higherOf(landing - seen.door.outward, landing));
    Span x = Span(lowerOf(0, seen.door.x.low), higherOf(-1, seen.door.x.high));
    seen.from.paint(Material.none, boxOf(x, y, Span(-drop, ENTRY_HEADROOM - 1 - drop)));
}

void footing(Turtle tower, Span x, Span y, int floor, ref const Materials materials) {
    tower.fill(materials.stone, boxOf(x, y, Span(floor - FOOTING, floor - 1)));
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

Seen alwaysUp(Turtle site, ref const Materials materials) {
    Turtle tower = upright(site);
    int outer = LOOP_HALF + LOOP_BAND;
    int top = 2 * LOOP_HALF;
    Span wide = centered(outer);
    Span walls = Span(LOOP_LANE.low - 1, LOOP_LANE.high + 1);
    Span inside = centered(LOOP_HALF);
    Span room = Span(0, top - 1);
    footing(tower, wide, walls, 0, materials);
    tower.paint(materials.stone, boxOf(wide, walls, Span(-LOOP_BAND, top + LOOP_BAND - 1)));
    tower.paint(materials.glass, boxOf(inside, at(walls.low), room));
    tower.paint(materials.glass, boxOf(inside, at(walls.high), room));
    foreach (row; -LOOP_HALF .. LOOP_HALF) {
        int half = loopHalfWidth(row);
        tower.paint(Material.none, boxOf(centered(half), LOOP_LANE, at(row + LOOP_HALF)));
    }
    foreach (row; -outer .. outer) {
        foreach (x; -outer .. outer) {
            if (isLoopFace(x, row)) {
                tower.paint(materials.water, boxOf(at(x), at(LOOP_GUTTER), at(row + LOOP_HALF)));
            }
        }
    }
    tower.paint(Material.none, boxOf(LOOP_DOOR, at(walls.low), Span(0, DOOR_HEIGHT - 1)));
    tower.room(boxOf(inside, LOOP_LANE, room), LOOP_AREA);
    tower.keepZone(boxOf(inside, LOOP_LANE, room));
    tower.stairZone(boxOf(inside, LOOP_LANE, Span(0, LOOP_STRIP - 1)), Down.zLow);
    tower.stairZone(boxOf(Span(LOOP_HALF - LOOP_STRIP, LOOP_HALF - 1), LOOP_LANE, room), Down.xHigh);
    tower.stairZone(boxOf(inside, LOOP_LANE, Span(top - LOOP_STRIP, top - 1)), Down.zHigh);
    tower.stairZone(boxOf(Span(-LOOP_HALF, LOOP_STRIP - LOOP_HALF - 1), LOOP_LANE, room), Down.xLow);
    return Seen(tower, Spot(0, -8, 2), Spot(0, 0, 2), ALWAYS_UP_DOOR);
}

Spot[LOOP_STOPS] loopStops() {
    float lane = LANE_MIDDLE;
    float half = LOOP_HALF;
    float top = 2 * LOOP_HALF;
    float landing = LOOP_LANDING;
    return [Spot(2 - landing, lane, 0), Spot(landing - 1, lane, 0), Spot(half, lane, half - landing + 2), Spot(half, lane, half + landing - 1), Spot(landing - 2, lane, top), Spot(1 - landing, lane, top), Spot(-half, lane, half + landing - 2), Spot(-half, lane, half - landing + 1)];
}

void alwaysUpRoute(Turtle site) {
    Turtle tower = upright(site);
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
enum int OVER_JUMP = 3;
enum uint AXES = 3;
enum uint UPWARD = 2;
enum Span HALL_DOOR = Span(6, 7);
enum Span HALL_WINDOW = Span(-6, 5);
enum Span HALL_WINDOW_HIGH = Span(4, 15);

struct Flight {
    uint run;
    uint climb;
    uint wide;
    int[AXES] corner;

    static Flight of()(uint set, int floor) {
        return Flight(set, (set + 2) % AXES, (set + 1) % AXES, [HALL_LOW, HALL_LOW, floor]);
    }

    Box box(Span along, Span up, Span across) const {
        Span[AXES] spans;
        spans[run] = Span(corner[run] + along.low, corner[run] + along.high);
        spans[climb] = Span(corner[climb] + up.low, corner[climb] + up.high);
        spans[wide] = Span(corner[wide] + across.low, corner[wide] + across.high);
        return boxOf(spans[0], spans[1], spans[2]);
    }

    Spot spot()(float along, float up, float across) const {
        float[AXES] at;
        at[run] = corner[run] + along;
        at[climb] = corner[climb] + up;
        at[wide] = corner[wide] + across;
        return Spot(at[0], at[1], at[2]);
    }

    Down down() const {
        return cast(Down)(2 * climb);
    }

    Span restOf(uint axis) const {
        if (axis == UPWARD) {
            return Span(OVER_JUMP, HALL_SIDE - 1);
        } else {
            return Span(HALL_STRIP, HALL_SIDE - 1);
        }
    }
}

Seen threeDowns(Turtle site, ref const Materials materials) {
    return threeDownsAt(site, 0, HALL_DOOR, materials);
}

Seen threeDownsAt(Turtle site, int floor, Span door, ref const Materials materials) {
    Turtle tower = upright(site);
    int high = HALL_LOW + HALL_SIDE;
    Span shell = Span(HALL_LOW - 1, high);
    Span inside = Span(HALL_LOW, high - 1);
    footing(tower, shell, shell, floor, materials);
    tower.paint(materials.stone, boxOf(shell, shell, Span(floor - 1, floor + HALL_SIDE)));
    tower.paint(Material.none, boxOf(inside, inside, Span(floor, floor + HALL_SIDE - 1)));
    tower.paint(materials.glass, boxOf(at(high), HALL_WINDOW, Span(floor + HALL_WINDOW_HIGH.low, floor + HALL_WINDOW_HIGH.high)));
    tower.paint(materials.glass, boxOf(HALL_WINDOW, at(high), Span(floor + HALL_WINDOW_HIGH.low, floor + HALL_WINDOW_HIGH.high)));
    tower.paint(Material.none, boxOf(door, at(high), Span(floor, floor + DOOR_HEIGHT - 1)));
    tower.room(boxOf(inside, inside, Span(floor, floor + HALL_SIDE - 1)), HALL_AREA);
    foreach (set; 0 .. AXES) {
        Flight flight = Flight.of(set, floor);
        foreach (step; 0 .. FLIGHT_RISE) {
            int from = FLIGHT_RUN - TREAD_DEEP * (step + 1);
            tower.paint(materials.tread, flight.box(Span(from, from + TREAD_DEEP - 1), Span(0, step), Span(FLIGHT_AT, FLIGHT_AT + FLIGHT_WIDE - 1)));
        }
    }
    tower.keepZone(boxOf(inside, inside, Span(floor, floor + HALL_SIDE - 1)));
    foreach (set; 0 .. AXES) {
        Flight flight = Flight.of(set, floor);
        tower.stairZone(flight.box(flight.restOf(flight.run), Span(0, HALL_STRIP - 1), flight.restOf(flight.wide)), flight.down());
    }
    return Seen(tower, Spot(middle(door), high + 1.5f, floor + 2), Spot(middle(door), high - 4, floor + 2), Door(door, high, 1));
}

void threeDownsRoute(Turtle site) {
    Turtle tower = upright(site);
    int high = HALL_LOW + HALL_SIDE;
    float lane = FLIGHT_AT + FLIGHT_WIDE / 2.0f;
    tower.stop(middle(HALL_DOOR), high - 2, 0);
    foreach (set; 0 .. AXES + 1) {
        Flight flight = Flight.of(set % AXES, 0);
        Spot foot = flight.spot(FLIGHT_RUN + 1.5f, 0, lane);
        tower.stop(foot.x, foot.y, foot.z);
        if (set < AXES) {
            Spot head = flight.spot(0, FLIGHT_RISE + 2, lane);
            tower.stop(head.x, head.y, head.z);
        }
    }
    tower.entrance(middle(HALL_DOOR), high + 1.5f, 0);
}

enum int PLATE_END = -6;
enum int PLATE_CELL = 7;
enum int MOBIUS_CEILING = 15;
enum int MOBIUS_CORNER = 3;
enum int MOBIUS_STRIP = 2;
enum Span MOBIUS_DOOR = Span(-1, 0);
enum int MOBIUS_WIRE = 2;
enum int MOBIUS_LEVER = 0;
enum int MOBIUS_LAMP = 2;

Seen mobius(Turtle site, ref const Materials materials) {
    Turtle tower = upright(site);
    Span column = tower.column();
    Span walls = Span(LANE.low - 1, LANE.high + 1);
    Span inside = Span(column.low + 1, column.high - 1);
    Span tall = Span(0, MOBIUS_CEILING - 1);
    Span plate = Span(PLATE_END, inside.high);
    footing(tower, column, walls, 0, materials);
    tower.paint(materials.stone, boxOf(column, walls, Span(-1, MOBIUS_CEILING)));
    tower.paint(materials.glass, boxOf(inside, at(walls.low), tall));
    tower.paint(materials.glass, boxOf(inside, at(walls.high), tall));
    tower.paint(Material.none, boxOf(inside, LANE, tall));
    tower.paint(materials.deck, boxOf(plate, LANE, at(PLATE_CELL)));
    tower.paint(materials.wire, boxOf(plate, at(MOBIUS_WIRE), at(PLATE_CELL)));
    foreach (step; 0 .. MOBIUS_CORNER) {
        Span under = Span(inside.high - MOBIUS_CORNER + 1 + step, inside.high);
        foreach (row; [step, PLATE_CELL - 1 - step, PLATE_CELL + 1 + step, MOBIUS_CEILING - 1 - step]) {
            tower.paint(materials.tread, boxOf(under, LANE, at(row)));
        }
    }
    tower.paint(materials.lever, boxOf(at(MOBIUS_LEVER), at(walls.high), at(PLATE_CELL)));
    tower.paint(materials.signalLamp, boxOf(at(MOBIUS_LAMP), at(walls.high), at(PLATE_CELL)));
    tower.paint(Material.none, boxOf(MOBIUS_DOOR, at(walls.low), Span(0, DOOR_HEIGHT - 1)));
    tower.room(boxOf(inside, LANE, tall), MOBIUS_AREA);
    tower.keepZone(boxOf(inside, LANE, tall));
    tower.stairZone(boxOf(Span(inside.high - MOBIUS_STRIP + 1, inside.high), LANE, tall), Down.xHigh);
    tower.stairZone(boxOf(plate, LANE, Span(0, MOBIUS_STRIP - 1)), Down.zLow);
    tower.stairZone(boxOf(plate, LANE, Span(PLATE_CELL - MOBIUS_STRIP, PLATE_CELL - 1)), Down.zHigh);
    tower.stairZone(boxOf(plate, LANE, Span(PLATE_CELL + 1, PLATE_CELL + MOBIUS_STRIP)), Down.zLow);
    tower.stairZone(boxOf(plate, LANE, Span(MOBIUS_CEILING - MOBIUS_STRIP, MOBIUS_CEILING - 1)), Down.zHigh);
    return Seen(tower, Spot(0, -8, PLATE_CELL), Spot(0, 1, PLATE_CELL), MOBIUS_ENTRY);
}

enum Door ALWAYS_UP_DOOR = Door(LOOP_DOOR, LOOP_LANE.low - 1, -1);
enum Door MOBIUS_ENTRY = Door(MOBIUS_DOOR, LANE.low - 1, -1);

void mobiusRoute(Turtle site) {
    Turtle tower = upright(site);
    float top = PLATE_CELL + 1;
    float under = PLATE_CELL;
    float wall = tower.column().high;
    float well = PLATE_END - 2.5f;
    float foot = wall - 2 * MOBIUS_CORNER;
    tower.stop(0, LANE_MIDDLE, top);
    tower.stop(well, LANE_MIDDLE, 0);
    tower.stop(foot, LANE_MIDDLE, 0);
    tower.stop(wall, LANE_MIDDLE, PLATE_CELL / 2.0f);
    tower.stop(foot, LANE_MIDDLE, under);
    tower.stop(0, LANE_MIDDLE, under);
    tower.stop(well, LANE_MIDDLE, MOBIUS_CEILING);
    tower.stop(foot, LANE_MIDDLE, MOBIUS_CEILING);
    tower.stop(wall, LANE_MIDDLE, (top + MOBIUS_CEILING) / 2);
    tower.stop(foot, LANE_MIDDLE, top);
    tower.stop(0, LANE_MIDDLE, top);
    tower.entrance(middle(MOBIUS_DOOR), -4, 0);
}
