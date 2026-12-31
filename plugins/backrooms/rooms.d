module plugins.backrooms.rooms;

import core.stdc.stdlib : free, realloc;
import base.flags : Flags;
import base.maybe : MaybeIndex;
import base.own : Own;
import common.material : Material;
import common.worldgen.site : Box, Span, Spot;
import plugins.backrooms.levels : Biome, Hall, Level, Rooms, Tuning, Vents;
import plugins.carve.carve : Choice;
import plugins.connector.settings : Routing;
import plugins.turtle.turtle : Cell, PERCENT, SIDES, Side, Turtle, at, boxOf, clamped, floorDiv, higherOf, lowerOf, middleCell, width;

enum int SEPARATION = 3;
enum uint MAZE_CELLS = 4;
enum int MAZE_PITCH = 3;
enum int MAZE_WIDTH = 2;
enum int DOOR_WIDTH = 2;
enum int MOST_DOOR_HEIGHT = 3;
enum int LEAST_ROOM = 3;
enum int LOBBY = 5;
enum int SHAFT = 3;
enum int LIGHT_FROM = 2;
enum int LIGHT_EVERY = 4;
enum int ROOF = 1;
enum int RUNGS_OVER_FLOOR = 2;
immutable int[2] RINGS = [1, 3];
enum int LEAST_ATTACHED_WALL = 4;
enum int NOWHERE_STEPS = 2;
enum int CHAPEL_RISE = 3;
enum int PODIUMS = 5;
enum int HANGING = 2;
enum int PODIUM_SIZE = 2;
enum int MURAL_HALF_WIDTH = 2;
enum int STAIR_ROWS = 4;
enum int STAIR_DEPTH = STAIR_ROWS + 1;
enum int PILLAR_EVERY = 4;
enum int PILLAR_LIGHT = 2;
enum int POOL_RIM = 2;
enum int COURT_CROWN = 2;
enum int COURT_CROWN_DEPTH = 2;
immutable int[2] COURT_STEPS = [1, 3];
enum int GRID_OFFSET = 8;
enum int GRID_SIZE = 32;
enum size_t MOST_ROOMS = 64;
enum size_t MOST_STOPS = 32;
enum size_t LEAST_STROKES = 64;

alias MaybeLayer = MaybeIndex!uint;

enum Axis : ubyte {
    x,
    y,
}

enum WallForm : ubyte {
    standing,
    missing,
}

enum QuarterKind : ubyte {
    plain,
    lobby,
    lobbyWithShaft,
    lobbyWithDrop,
    lobbyWithWell,
}

enum FrameMark : ubyte {
    lobby,
    shaft,
    top,
    skirting,
    well,
    wellDoor,
    pitTop,
}

enum WellDoor : ubyte {
    elsewhere,
    here,
}

alias Halls = Flags!Axis;
alias Owns = Flags!Side;

immutable Axis[2] AXES = [Axis.x, Axis.y];
immutable Cell[4] MOVES = [Cell(1, 0), Cell(-1, 0), Cell(0, 1), Cell(0, -1)];

enum Plan : ubyte {
    maze,
    lobby,
    rooms,
    solid,
    rings,
    chapel,
    pillars,
    pool,
    court,
}

struct Laid {
    Plan plan;
    int pillarEvery;

    static Laid of(Plan plan) {
        return Laid(plan, PILLAR_EVERY);
    }
}

struct Region {
    Span x;
    Span y;

    Span span(Axis axis) const {
        if (axis == Axis.x) {
            return x;
        } else {
            return y;
        }
    }

    void setSpan(Axis axis, Span value) {
        if (axis == Axis.x) {
            x = value;
        } else {
            y = value;
        }
    }
}

struct Doors {
    int[2] at;
    uint count;
    WallForm form;

    static Doors one(int door) {
        return Doors([door, 0], 1);
    }

    const(int)[] slice() const return {
        return at[0 .. count];
    }
}

struct Grid {
    uint[GRID_SIZE] rows;

    bool opIndex(int x, int y) const {
        return (rows[x + GRID_OFFSET] & (1u << (y + GRID_OFFSET))) != 0;
    }

    void mark(int x, int y) {
        rows[x + GRID_OFFSET] |= 1u << (y + GRID_OFFSET);
    }
}

struct Forbid {
    uint[2] cells;

    bool has(Axis axis, int at) const {
        return (cells[axis] & (1u << (at + GRID_OFFSET))) != 0;
    }

    void mark(Axis axis, int at) {
        cells[axis] |= 1u << (at + GRID_OFFSET);
    }
}

struct Found {
    Region[MOST_ROOMS] rooms;
    size_t count;

    void add(Region region) {
        rooms[count] = region;
        count += 1;
    }

    const(Region)[] slice() const return {
        return rooms[0 .. count];
    }
}

struct Floor {
    uint layer;
    int base;
    const(Level)* held;

    ref const(Level) level() const {
        return *held;
    }

    bool isTop() const {
        return layer == 0;
    }
}

struct Backrooms {
    Rooms rooms;
    Tuning tuning;
    Own!Floor floors;

    uint floorCount() const {
        return rooms.levels.count;
    }
}

struct Quarter {
    Turtle tower;
    QuarterKind kind;
    WellDoor door;

    bool isLobby() const {
        return kind != QuarterKind.plain;
    }

    bool hasShaft() const {
        return kind == QuarterKind.lobbyWithShaft || kind == QuarterKind.lobbyWithDrop;
    }

    bool dropsBelow() const {
        return kind == QuarterKind.lobbyWithDrop;
    }

    bool hasWell() const {
        return kind == QuarterKind.lobbyWithWell;
    }
}

struct Stair {
    MaybeLayer upper;
    uint lower;
    int x;
    int y;

    bool isPresent() const {
        return upper.exists;
    }

    bool isOn(uint layer) const {
        return isPresent() && (upper.value == layer || lower == layer);
    }
}

struct Stroke {
    Material material;
    Box area;
}

bool isWithin(ref const Box area, int x, int y, int z) {
    return x >= area.low.x && x <= area.high.x && y >= area.low.y && y <= area.high.y && z >= area.low.z && z <= area.high.z;
}

struct Canvas {
    Stroke* strokes;
    size_t count;
    size_t room;
    int far;
    Box bounds;

    bool isBesideWedge(ref const Box area) const {
        return (area.high.x >= far || area.high.y >= far) && area.low.z <= -far - 2;
    }

    void keep(Material material, Box area) {
        if (isBesideWedge(area)) {
            if (count == room) {
                room = higherOf(2 * room, LEAST_STROKES);
                strokes = cast(Stroke*) realloc(strokes, room * Stroke.sizeof);
                assert(strokes !is null);
            }
            strokes[count] = Stroke(material, area);
            if (count == 0) {
                bounds = area;
            } else {
                bounds.low.x = lowerOf(bounds.low.x, area.low.x);
                bounds.low.y = lowerOf(bounds.low.y, area.low.y);
                bounds.low.z = lowerOf(bounds.low.z, area.low.z);
                bounds.high.x = higherOf(bounds.high.x, area.high.x);
                bounds.high.y = higherOf(bounds.high.y, area.high.y);
                bounds.high.z = higherOf(bounds.high.z, area.high.z);
            }
            count += 1;
        }
    }

    Choice choiceAtCell(int x, int y, int z) const {
        int atX = clamped(x, 0, far);
        int atY = clamped(y, 0, far);
        size_t index = count;
        if (count > 0 && !isWithin(bounds, atX, atY, z)) {
            index = 0;
        }
        while (index > 0 && !isWithin(strokes[index - 1].area, atX, atY, z)) {
            index -= 1;
        }
        if (index == 0) {
            return Choice.keep();
        } else {
            return Choice.of(strokes[index - 1].material);
        }
    }

    void release() {
        free(strokes);
        strokes = null;
        count = 0;
        room = 0;
    }
}

struct Frame {
    Turtle tower;
    Canvas* canvas;
    int base;
    int room;
    int doorHeight;
    int hallWidth;
    int far;
    int pillarEvery;
    const(Biome)* biome;
    Hall hall;
    Halls halls;
    Flags!FrameMark marks;
    int x0;
    int y0;
    Region region;
    Grid nearDoors;
    Owns owns;
    const(Backrooms)* tables;

    bool isLobby() const {
        return marks.has(FrameMark.lobby);
    }

    bool hasShaft() const {
        return marks.has(FrameMark.shaft);
    }

    bool hasWell() const {
        return marks.has(FrameMark.well);
    }

    bool hasPort() const {
        return hasShaft() || hasWell();
    }

    bool isTop() const {
        return marks.has(FrameMark.top);
    }

    bool isPitTop() const {
        return marks.has(FrameMark.pitTop);
    }

    bool hasSkirting() const {
        return marks.has(FrameMark.skirting);
    }

    bool hasWellDoor() const {
        return marks.has(FrameMark.wellDoor);
    }

    void paint(Material material, Box area) {
        tower.paint(material, area);
        canvas.keep(material, area);
    }
}

bool rollChance(ref const Frame f, double odds) {
    return f.tower.pick(PERCENT) + 1 <= odds * PERCENT;
}

Box line(Axis axis, int across, Span span, Span z) {
    if (axis == Axis.x) {
        return boxOf(at(across), span, z);
    } else {
        return boxOf(span, at(across), z);
    }
}

Axis other(Axis axis) {
    if (axis == Axis.x) {
        return Axis.y;
    } else {
        return Axis.x;
    }
}

Axis axisOf(Side side) {
    if (side == Side.xLow || side == Side.xHigh) {
        return Axis.x;
    } else {
        return Axis.y;
    }
}

bool isLow(Side side) {
    return side == Side.xLow || side == Side.yLow;
}

int edgeOn(Span span, Side side) {
    if (isLow(side)) {
        return span.low;
    } else {
        return span.high;
    }
}

Span roomZ(ref const Frame f) {
    return Span(f.base + 1, f.base + f.room);
}

int ceilingZ(ref const Frame f) {
    return f.base + f.room + 1;
}

int origin(Halls halls, Axis axis, ref const Level level) {
    if (halls.has(axis)) {
        return level.hallWidth + 1;
    } else {
        return 1;
    }
}

struct Pieces {
    Region[2] items;
    size_t count;

    void add(Region region) {
        items[count] = region;
        count += 1;
    }

    const(Region)[] slice() const return {
        return items[0 .. count];
    }
}

Pieces outsideShaft(ref const Frame f, Region area) {
    Pieces pieces;
    if (!f.hasPort()) {
        pieces.add(area);
    } else {
        if (area.x.high > SHAFT) {
            pieces.add(Region(Span(higherOf(area.x.low, SHAFT + 1), area.x.high), area.y));
        }
        if (area.x.low <= SHAFT && area.y.high > SHAFT) {
            pieces.add(Region(Span(area.x.low, lowerOf(area.x.high, SHAFT)), Span(higherOf(area.y.low, SHAFT + 1), area.y.high)));
        }
    }
    return pieces;
}

struct Spans {
    Span[1] items;
    size_t count;

    const(Span)[] slice() const return {
        return items[0 .. count];
    }
}

Spans outsideLobby(ref const Frame f, int at, Span span) {
    Spans spans;
    if (!f.isLobby() || at > LOBBY) {
        spans.items[0] = span;
        spans.count = 1;
    } else if (span.high > LOBBY) {
        spans.items[0] = Span(higherOf(span.low, LOBBY + 1), span.high);
        spans.count = 1;
    }
    return spans;
}

void doorway(ref Frame f, Axis axis, int at, int door) {
    f.paint(Material.none, line(axis, at, Span(door, door + DOOR_WIDTH - 1), Span(f.base + 1, f.base + f.doorHeight)));
    foreach (along; door .. door + DOOR_WIDTH) {
        foreach (across; at - 1 .. at + 2) {
            if (axis == Axis.x) {
                f.nearDoors.mark(across, along);
            } else {
                f.nearDoors.mark(along, across);
            }
        }
    }
}

void wall(ref Frame f, Axis axis, int across, Span span, const(int)[] doors) {
    foreach (piece; outsideLobby(f, across, span).slice()) {
        f.paint(f.biome.wall, line(axis, across, piece, roomZ(f)));
        if (f.hasSkirting()) {
            f.paint(f.biome.trim, line(axis, across, piece, at(f.base + 1)));
        }
        if (f.biome.vents == Vents.some) {
            bool vented = rollChance(f, f.tables.tuning.ventOdds);
            if (vented) {
                int vent = f.tower.pickBetween(piece.low, piece.high);
                f.paint(f.tables.rooms.vent, line(axis, across, at(vent), at(f.base + f.room)));
            }
        }
    }
    foreach (door; doors) {
        doorway(f, axis, across, door);
    }
}

void slab(ref Frame f, Material material, Region area, int z) {
    foreach (piece; outsideShaft(f, area).slice()) {
        f.paint(material, boxOf(piece.x, piece.y, at(z)));
    }
}

void lid(ref Frame f, Material material, Region area, int z) {
    if ((f.isTop() && f.hasWell()) || f.isPitTop()) {
        f.paint(material, boxOf(area.x, area.y, at(z)));
    } else {
        slab(f, material, area, z);
    }
}

Pieces bands(ref const Frame f) {
    Pieces list;
    if (f.halls.has(Axis.y)) {
        list.add(Region(Span(0, f.far), Span(0, f.hallWidth - 1)));
    }
    if (f.halls.has(Axis.x)) {
        list.add(Region(Span(0, f.hallWidth - 1), Span(0, f.far)));
    }
    return list;
}

void shell(ref Frame f) {
    Region whole = Region(Span(0, f.far), Span(0, f.far));
    slab(f, f.biome.floor, whole, f.base);
    foreach (piece; outsideShaft(f, whole).slice()) {
        f.paint(Material.none, boxOf(piece.x, piece.y, roomZ(f)));
    }
    lid(f, f.biome.ceiling, whole, ceilingZ(f));
    foreach (band; bands(f).slice()) {
        slab(f, f.hall.floor, band, f.base);
        lid(f, f.hall.ceiling, band, ceilingZ(f));
    }
    if (f.isTop()) {
        lid(f, f.tables.rooms.roof, whole, ceilingZ(f) + ROOF);
        skylights(f);
        if (f.hasShaft()) {
            f.paint(f.tables.rooms.ladder, boxOf(at(SHAFT), at(SHAFT), Span(f.base, f.base + RUNGS_OVER_FLOOR)));
        }
    } else if (f.isPitTop()) {
        f.paint(Material.none, boxOf(Span(0, SHAFT), Span(0, SHAFT), Span(f.base, f.base + f.room)));
        f.paint(f.tables.rooms.ladder, boxOf(at(SHAFT), at(SHAFT), Span(f.base, f.base + RUNGS_OVER_FLOOR)));
    } else if (f.hasShaft()) {
        f.paint(Material.none, boxOf(Span(0, SHAFT), Span(0, SHAFT), Span(f.base, ceilingZ(f) + SEPARATION)));
        f.paint(f.tables.rooms.ladder, boxOf(at(SHAFT), at(SHAFT), Span(f.base, ceilingZ(f) + SEPARATION)));
    }
}

enum Span SKYLIGHT = Span(6, 8);

void skylights(ref Frame f) {
    f.paint(f.tables.rooms.window, boxOf(SKYLIGHT, SKYLIGHT, Span(ceilingZ(f), ceilingZ(f) + ROOF)));
}

int hallEdge(ref const Frame f, Axis axis) {
    if (f.halls.has(axis)) {
        return f.hallWidth;
    } else {
        return 0;
    }
}

struct PlannedWall {
    Axis axis;
    int at;
    Span span;
    Doors doors;
}

Doors wallDoors(ref const Frame f, Axis axis, Doors doors) {
    if (f.halls.has(axis)) {
        return Doors.init;
    } else {
        return doors;
    }
}

Material frameMaterial(ref const Frame f) {
    if (f.biome.trim != Material.none) {
        return f.biome.trim;
    } else {
        return f.biome.stair;
    }
}

void threshold(ref Frame f, Axis axis, int across, int door) {
    Material frame = frameMaterial(f);
    Span opening = Span(f.base + 1, f.base + f.doorHeight);
    int lintel = f.base + f.doorHeight + 1;
    f.paint(frame, line(axis, across, at(door - 1), opening));
    f.paint(frame, line(axis, across, at(door + DOOR_WIDTH), opening));
    f.paint(frame, line(axis, across, Span(door - 1, door + DOOR_WIDTH), at(lintel)));
}

Forbid walls(ref Frame f, ref const Doors[4] lines, Owns borders) {
    int fromX = hallEdge(f, Axis.x);
    int fromY = hallEdge(f, Axis.y);
    PlannedWall[4] sides;
    sides[Side.yLow] = PlannedWall(Axis.y, fromY, Span(fromX, f.far), wallDoors(f, Axis.y, lines[Side.yLow]));
    sides[Side.xLow] = PlannedWall(Axis.x, fromX, Span(fromY, f.far), wallDoors(f, Axis.x, lines[Side.xLow]));
    sides[Side.xHigh] = PlannedWall(Axis.x, f.far, Span(fromY, f.far), lines[Side.xHigh]);
    sides[Side.yHigh] = PlannedWall(Axis.y, f.far, Span(fromX, f.far), lines[Side.yHigh]);
    Forbid forbid;
    foreach (side; SIDES) {
        PlannedWall planned = sides[side];
        if (planned.doors.form == WallForm.standing) {
            wall(f, planned.axis, planned.at, planned.span, planned.doors.slice());
            foreach (door; planned.doors.slice()) {
                forbid.mark(other(planned.axis), door);
                forbid.mark(other(planned.axis), door + 1);
                if (borders.has(side)) {
                    threshold(f, planned.axis, planned.at, door);
                }
            }
        }
    }
    return forbid;
}

void split(ref Frame f, Region region, Forbid forbid, ref Found found, int depth) {
    Axis[2] axes;
    uint axisCount = 0;
    foreach (axis; AXES) {
        if (width(region.span(axis)) >= 2 * LEAST_ROOM + 1) {
            axes[axisCount] = axis;
            axisCount += 1;
        }
    }
    bool big = rollChance(f, f.biome.big * lowerOf(depth, 1));
    if (big || axisCount == 0) {
        found.add(region);
    } else {
        Axis axis = axes[f.tower.pick(axisCount)];
        if (axisCount == 2 && width(region.x) > width(region.y)) {
            axis = Axis.x;
        } else if (axisCount == 2 && width(region.x) < width(region.y)) {
            axis = Axis.y;
        }
        Span span = region.span(axis);
        int[GRID_SIZE] candidates;
        uint candidateCount = 0;
        foreach (at; span.low + LEAST_ROOM .. span.high - LEAST_ROOM + 1) {
            if (!forbid.has(axis, at)) {
                candidates[candidateCount] = at;
                candidateCount += 1;
            }
        }
        if (candidateCount == 0) {
            found.add(region);
        } else {
            int at = candidates[f.tower.pick(candidateCount)];
            Span along = region.span(other(axis));
            Forbid inner = forbid;
            bool open = rollChance(f, f.biome.open);
            if (!open) {
                int door = f.tower.pickBetween(along.low, along.high - DOOR_WIDTH + 1);
                int[1] doors = [door];
                wall(f, axis, at, along, doors[]);
                inner.mark(other(axis), door);
                inner.mark(other(axis), door + 1);
            }
            Region low = region;
            Region high = region;
            low.setSpan(axis, Span(span.low, at - 1));
            high.setSpan(axis, Span(at + 1, span.high));
            split(f, low, inner, found, depth + 1);
            split(f, high, inner, found, depth + 1);
        }
    }
}

void hallDoors(ref Frame f, ref const Found found) {
    foreach (room; found.slice()) {
        if (f.halls.has(Axis.y) && room.y.low == f.y0) {
            bool door = rollChance(f, f.biome.hallDoors);
            if (door) {
                doorway(f, Axis.y, f.hallWidth, f.tower.pickBetween(room.x.low, room.x.high - DOOR_WIDTH + 1));
            }
        }
        if (f.halls.has(Axis.x) && room.x.low == f.x0) {
            bool door = rollChance(f, f.biome.hallDoors);
            if (door) {
                doorway(f, Axis.x, f.hallWidth, f.tower.pickBetween(room.y.low, room.y.high - DOOR_WIDTH + 1));
            }
        }
    }
}

bool isShaft(ref const Frame f, int x, int y) {
    return f.hasPort() && x <= SHAFT && y <= SHAFT;
}

void light(ref Frame f, Material material, int x, int y) {
    if (material != Material.none && !isShaft(f, x, y)) {
        f.paint(material, boxOf(at(x), at(y), at(ceilingZ(f))));
    }
}

Span sideSpan(Region room, Side side) {
    if (axisOf(side) == Axis.x) {
        return room.y;
    } else {
        return room.x;
    }
}

void boxes(ref Frame f, Region room) {
    stack(f, room, f.biome.boxes, 2, lowerOf(f.biome.boxHeight, f.room));
}

void stack(ref Frame f, Region room, Material material, int least, int most) {
    Side side = SIDES[f.tower.pick(SIDES.length)];
    Span span = sideSpan(room, side);
    if (width(span) >= LEAST_ATTACHED_WALL) {
        int from = f.tower.pickBetween(span.low, span.high - 1);
        Cell[2] cells;
        foreach (step; 0 .. 2) {
            int x = from + step;
            int y = from + step;
            if (axisOf(side) == Axis.x) {
                x = edgeOn(room.x, side);
            } else {
                y = edgeOn(room.y, side);
            }
            cells[step] = Cell(x, y);
        }
        if (!f.nearDoors[cells[0].x, cells[0].y] && !f.nearDoors[cells[1].x, cells[1].y]) {
            int top = f.base + f.tower.pickBetween(least, most);
            foreach (cell; cells) {
                f.paint(material, boxOf(at(cell.x), at(cell.y), Span(f.base + 1, top)));
            }
        }
    }
}

void shelves(ref Frame f, Region room) {
    if (width(room.x) >= 5 && width(room.y) >= 5) {
        int y = room.y.low + 1;
        while (y <= room.y.high - 1) {
            f.paint(f.biome.shelf, boxOf(Span(room.x.low + 1, room.x.high - 1), at(y), Span(f.base + 1, f.base + f.doorHeight)));
            y += 2;
        }
    }
}

void furnish(ref Frame f, ref const Found found) {
    hallDoors(f, found);
    foreach (room; found.slice()) {
        if (f.biome.roomFloors.count > 0) {
            f.paint(f.biome.roomFloors.at(f.tower.pick(f.biome.roomFloors.count)), boxOf(room.x, room.y, at(f.base)));
        }
        light(f, f.biome.light, middleCell(room.x), middleCell(room.y));
        if (f.biome.damp != Material.none) {
            bool damp = rollChance(f, f.tables.tuning.dampOdds);
            if (damp) {
                int x = f.tower.pickBetween(room.x.low, room.x.high - 1);
                int y = f.tower.pickBetween(room.y.low, room.y.high - 1);
                f.paint(f.biome.damp, boxOf(Span(x, x + 1), Span(y, y + 1), at(f.base)));
            }
        }
        if (f.biome.shelf != Material.none) {
            shelves(f, room);
        }
        if (f.biome.boxes != Material.none) {
            bool boxed = rollChance(f, f.biome.boxOdds);
            if (boxed) {
                boxes(f, room);
            }
        }
        foreach (ref use; f.biome.uses.slice()) {
            bool stocked = rollChance(f, use.odds);
            if (stocked) {
                stack(f, room, use.material, use.height, lowerOf(use.height, f.room));
            }
        }
    }
    foreach (band; bands(f).slice()) {
        int at = LIGHT_FROM;
        while (at <= f.far) {
            if (band.x.high == f.far) {
                light(f, f.hall.light, at, 0);
            } else {
                light(f, f.hall.light, 0, at);
            }
            at += LIGHT_EVERY;
        }
    }
}

Span mazeSpan(ref const Frame f, int index) {
    int low = index * MAZE_PITCH + 1;
    int high = low + MAZE_WIDTH - 1;
    return Span(low, lowerOf(high, f.far));
}

Region mazeGap(ref const Frame f, Axis axis, int i, int j) {
    return lineRegion(axis, (i + 1) * MAZE_PITCH, mazeSpan(f, j));
}

Region lineRegion(Axis axis, int across, Span span) {
    if (axis == Axis.x) {
        return Region(at(across), span);
    } else {
        return Region(span, at(across));
    }
}

void carveOutsideShaft(ref Frame f, Region area) {
    foreach (piece; outsideShaft(f, area).slice()) {
        f.paint(Material.none, boxOf(piece.x, piece.y, roomZ(f)));
    }
}

uint mazeKey(int i, int j) {
    return i * MAZE_CELLS + j;
}

struct Maze {
    uint[MAZE_CELLS * MAZE_CELLS] exits;

    void open(ref Frame f, Cell a, Cell b) {
        exits[mazeKey(a.x, a.y)] += 1;
        exits[mazeKey(b.x, b.y)] += 1;
        if (a.x != b.x) {
            carveOutsideShaft(f, mazeGap(f, Axis.x, lowerOf(a.x, b.x), a.y));
        } else {
            carveOutsideShaft(f, mazeGap(f, Axis.y, lowerOf(a.y, b.y), a.x));
        }
    }
}

void maze(ref Frame f, ref const Doors[4] lines) {
    int cells = MAZE_CELLS;
    foreach (piece; outsideShaft(f, Region(Span(0, f.far), Span(0, f.far))).slice()) {
        f.paint(f.biome.wall, boxOf(piece.x, piece.y, roomZ(f)));
    }
    foreach (i; 0 .. cells) {
        foreach (j; 0 .. cells) {
            carveOutsideShaft(f, Region(mazeSpan(f, i), mazeSpan(f, j)));
        }
    }
    Maze carved;
    uint visited = 1u << mazeKey(0, 0);
    Cell[MAZE_CELLS * MAZE_CELLS] trail;
    size_t depth = 1;
    while (depth > 0) {
        Cell at = trail[depth - 1];
        Cell[4] moves;
        uint moveCount = 0;
        foreach (move; MOVES) {
            int i = at.x + move.x;
            int j = at.y + move.y;
            if (i >= 0 && i < cells && j >= 0 && j < cells && (visited & (1u << mazeKey(i, j))) == 0) {
                moves[moveCount] = Cell(i, j);
                moveCount += 1;
            }
        }
        if (moveCount == 0) {
            depth -= 1;
        } else {
            Cell chosen = moves[f.tower.pick(moveCount)];
            visited |= 1u << mazeKey(chosen.x, chosen.y);
            carved.open(f, at, chosen);
            trail[depth] = chosen;
            depth += 1;
        }
    }
    foreach (i; 0 .. cells - 1) {
        foreach (j; 0 .. cells) {
            bool loopAcross = rollChance(f, f.tables.tuning.mazeLoopOdds);
            if (loopAcross) {
                carved.open(f, Cell(i, j), Cell(i + 1, j));
            }
            bool loopAlong = rollChance(f, f.tables.tuning.mazeLoopOdds);
            if (loopAlong) {
                carved.open(f, Cell(j, i), Cell(j, i + 1));
            }
        }
    }
    bool roomy = rollChance(f, f.tables.tuning.mazeRoomOdds);
    if (roomy) {
        int i = f.tower.pickBetween(0, cells - 2);
        int j = f.tower.pickBetween(0, cells - 2);
        carveOutsideShaft(f, Region(Span(mazeSpan(f, i).low, mazeSpan(f, i + 1).high), Span(mazeSpan(f, j).low, mazeSpan(f, j + 1).high)));
    }
    foreach (side; SIDES) {
        Axis axis = axisOf(side);
        if (isLow(side) || f.owns.has(side)) {
            int at = 0;
            if (!isLow(side)) {
                at = f.far;
                f.paint(f.biome.wall, line(axis, at, Span(0, f.far), roomZ(f)));
            }
            foreach (slot; lines[side].slice()) {
                carveOutsideShaft(f, lineRegion(axis, at, mazeSpan(f, slot)));
            }
        }
    }
    foreach (i; 0 .. cells) {
        foreach (j; 0 .. cells) {
            Span x = mazeSpan(f, i);
            Span y = mazeSpan(f, j);
            bool lit = rollChance(f, f.tables.tuning.mazeLightOdds);
            if (lit) {
                light(f, f.biome.light, x.low, y.low);
            }
            if (carved.exits[mazeKey(i, j)] == 1 && !isShaft(f, x.low, y.low)) {
                bool nowhere = rollChance(f, f.biome.nowhere);
                if (nowhere) {
                    foreach (step; 1 .. NOWHERE_STEPS + 1) {
                        f.paint(f.biome.stair, boxOf(at(x.low + step - 1), y, Span(f.base + 1, f.base + step)));
                    }
                }
            }
        }
    }
}

int chapelTop(ref const Frame f) {
    if (f.isTop()) {
        return ceilingZ(f);
    } else {
        return ceilingZ(f) + CHAPEL_RISE;
    }
}

void chapel(ref Frame f) {
    Region region = f.region;
    int depth = SEPARATION;
    int floor = f.base - depth;
    int top = chapelTop(f);
    Region around = Region(Span(region.x.low - 1, region.x.high + 1), Span(region.y.low - 1, region.y.high + 1));
    f.paint(f.biome.wall, boxOf(around.x, around.y, Span(floor, f.base)));
    f.paint(f.biome.wall, boxOf(around.x, around.y, Span(ceilingZ(f), top)));
    f.paint(Material.none, boxOf(region.x, region.y, Span(floor + 1, top - 1)));
    f.paint(f.biome.floor, boxOf(region.x, region.y, at(floor)));
    f.paint(f.biome.ceiling, boxOf(region.x, region.y, at(top)));
    const(Rooms)* rooms = &f.tables.rooms;
    f.paint(rooms.roof, boxOf(around.x, around.y, at(top + ROOF)));
    Span steps = Span(region.y.low, region.y.low + 1);
    foreach (step; 1 .. depth) {
        int x = region.x.low + step - 1;
        f.paint(f.biome.stair, boxOf(at(x), steps, Span(floor + 1, f.base - step)));
    }
    foreach (_; 0 .. PODIUMS) {
        int x = f.tower.pickBetween(region.x.low + depth, region.x.high - PODIUM_SIZE + 1);
        int y = f.tower.pickBetween(region.y.low + 2, region.y.high - PODIUM_SIZE + 1);
        f.paint(f.biome.wall, boxOf(Span(x, x + PODIUM_SIZE - 1), Span(y, y + PODIUM_SIZE - 1), Span(floor + 1, floor + f.tower.pickBetween(1, depth + 2))));
    }
    foreach (_; 0 .. HANGING) {
        int x = f.tower.pickBetween(region.x.low + 1, region.x.high - PODIUM_SIZE + 1);
        int y = f.tower.pickBetween(region.y.low + 2, region.y.high - PODIUM_SIZE + 1);
        f.paint(f.biome.wall, boxOf(Span(x, x + PODIUM_SIZE - 1), Span(y, y + PODIUM_SIZE - 1), Span(top - f.tower.pickBetween(1, CHAPEL_RISE), top - 1)));
    }
    Span windowX = Span(middleCell(region.x), middleCell(region.x) + 1);
    Span windowY = Span(middleCell(region.y), middleCell(region.y) + 1);
    if (f.isTop()) {
        f.paint(rooms.sunlight, boxOf(windowX, windowY, at(top)));
    } else {
        f.paint(rooms.window, boxOf(windowX, windowY, at(top)));
        f.paint(rooms.sunlight, boxOf(windowX, windowY, at(top + ROOF)));
    }
    f.paint(rooms.sunlight, boxOf(windowX, windowY, at(floor)));
    int farWall = region.y.high + 1;
    Span mural = Span(middleCell(region.x) - MURAL_HALF_WIDTH, middleCell(region.x) + MURAL_HALF_WIDTH);
    f.paint(rooms.mural, boxOf(mural, at(farWall), Span(f.base + 1, f.base + f.room)));
    f.paint(rooms.muralLine, boxOf(mural, at(farWall), at(f.base + 2)));
    f.paint(rooms.muralLine, boxOf(at(middleCell(region.x)), at(farWall), Span(f.base + 1, f.base + f.room)));
}

void rings(ref Frame f) {
    foreach (inset; RINGS) {
        Span x = Span(f.region.x.low + inset, f.region.x.high - inset);
        Span y = Span(f.region.y.low + inset, f.region.y.high - inset);
        if (width(x) >= 3 && width(y) >= 3) {
            f.paint(f.biome.wall, boxOf(x, y, roomZ(f)));
            f.paint(Material.none, boxOf(Span(x.low + 1, x.high - 1), Span(y.low + 1, y.high - 1), roomZ(f)));
            Side side = SIDES[f.tower.pick(SIDES.length)];
            Axis axis = axisOf(side);
            int at = x.low;
            if (side == Side.xHigh) {
                at = x.high;
            } else if (side == Side.yLow) {
                at = y.low;
            } else if (side == Side.yHigh) {
                at = y.high;
            }
            Span along = x;
            if (axis == Axis.x) {
                along = y;
            }
            if (width(along) >= DOOR_WIDTH + 2) {
                f.paint(Material.none, line(axis, at, Span(along.low + 1, along.low + DOOR_WIDTH), Span(f.base + 1, f.base + f.doorHeight)));
            }
        }
    }
}

void pillars(ref Frame f) {
    int x = f.region.x.low + 1;
    while (x < f.region.x.high) {
        int y = f.region.y.low + 1;
        while (y < f.region.y.high) {
            f.paint(f.biome.wall, boxOf(at(x), at(y), roomZ(f)));
            if (x + PILLAR_LIGHT < f.region.x.high && y + PILLAR_LIGHT < f.region.y.high) {
                light(f, f.biome.light, x + PILLAR_LIGHT, y + PILLAR_LIGHT);
            }
            y += f.pillarEvery;
        }
        x += f.pillarEvery;
    }
}

void pool(ref Frame f) {
    Span x = Span(f.region.x.low + POOL_RIM, f.region.x.high - POOL_RIM);
    Span y = Span(f.region.y.low + POOL_RIM, f.region.y.high - POOL_RIM);
    if (width(x) >= 2 && width(y) >= 2) {
        f.paint(f.tables.rooms.water, boxOf(x, y, at(f.base)));
        f.paint(f.biome.floor, boxOf(x, y, at(f.base - 1)));
    }
}

void court(ref Frame f) {
    Span x = f.region.x;
    Span y = f.region.y;
    int treeX = middleCell(x);
    int treeY = middleCell(y);
    const(Rooms)* rooms = &f.tables.rooms;
    int lampX = x.low + LIGHT_FROM;
    while (lampX <= x.high) {
        int lampY = y.low + LIGHT_FROM;
        while (lampY <= y.high) {
            light(f, f.biome.light, lampX, lampY);
            lampY += LIGHT_EVERY;
        }
        lampX += LIGHT_EVERY;
    }
    int lawn = f.base - cast(int) COURT_STEPS.length;
    f.paint(rooms.lawn, boxOf(x, y, Span(lawn, f.base)));
    foreach (step, inset; COURT_STEPS) {
        int cleared = f.base - cast(int) step;
        f.paint(Material.none, boxOf(Span(x.low + inset, x.high - inset), Span(y.low + inset, y.high - inset), at(cleared)));
    }
    int reach = lowerOf(COURT_CROWN, (lowerOf(width(x), width(y)) - 1) / 2);
    int crown = f.base + f.room;
    Span wideX = Span(treeX - reach, treeX + reach);
    Span wideY = Span(treeY - reach, treeY + reach);
    Span narrowX = Span(treeX - reach + 1, treeX + reach - 1);
    Span narrowY = Span(treeY - reach + 1, treeY + reach - 1);
    Span broad = Span(crown - COURT_CROWN_DEPTH, crown - 1);
    f.paint(rooms.leaves, boxOf(wideX, narrowY, broad));
    f.paint(rooms.leaves, boxOf(narrowX, wideY, broad));
    f.paint(rooms.leaves, boxOf(narrowX, narrowY, at(crown)));
    f.paint(rooms.trunk, boxOf(at(treeX), at(treeY), Span(lawn + 1, crown - 1)));
}

void opened(ref Frame f, Plan plan) {
    if (plan == Plan.rings) {
        rings(f);
    }
    Found whole;
    whole.add(f.region);
    furnish(f, whole);
    if (plan == Plan.pillars) {
        pillars(f);
    } else if (plan == Plan.pool) {
        pool(f);
    } else if (plan == Plan.court) {
        court(f);
    }
}

void stairs(ref Frame lower, ref Frame upper, Stair stair, Routing routing) {
    int rise = upper.base - lower.base;
    int x0 = stair.x;
    int y0 = stair.y;
    int first = floorDiv(rise + 2, 2);
    Span lowRows = Span(y0, y0 + 1);
    Span highRows = Span(y0 + 2, y0 + 3);
    Spot[MOST_STOPS] stops;
    size_t count = 0;
    void stop(float x, float y, float z) {
        stops[count] = Spot(x, y, z);
        count += 1;
    }
    void tread(Span x, Span rows, int height) {
        lower.paint(lower.biome.stair, boxOf(x, rows, at(lower.base + height)));
    }
    void enclose(Span x, Span y) {
        upper.paint(upper.biome.wall, boxOf(x, y, Span(upper.base + 1, upper.base + upper.room)));
    }
    lower.paint(Material.none, boxOf(Span(x0, x0 + first + 1), Span(y0, y0 + STAIR_ROWS - 1), Span(lower.base + 1, upper.base)));
    stop(x0 + 0.5f, y0 + 3, lower.base + 1);
    foreach (height; 1 .. first + 1) {
        tread(at(x0 + height - 1), lowRows, height);
        stop(x0 + height - 0.5f, y0 + 1, lower.base + height + 1);
    }
    tread(Span(x0 + first, x0 + first + 1), Span(y0, y0 + STAIR_ROWS - 1), first);
    stop(x0 + first + 1, y0 + 1, lower.base + first + 1);
    stop(x0 + first + 1, y0 + 3, lower.base + first + 1);
    foreach (height; first + 1 .. rise + 1) {
        int x = x0 + 2 * first - height;
        tread(at(x), highRows, height);
        stop(x + 0.5f, y0 + 3, lower.base + height + 1);
    }
    int arrival = x0 + 2 * first - rise - 1;
    if (arrival >= x0) {
        upper.paint(upper.biome.floor, boxOf(Span(x0, arrival), highRows, at(upper.base)));
    }
    enclose(at(x0), lowRows);
    enclose(Span(x0 + 1, x0 + first + 1), at(y0 + STAIR_ROWS));
    enclose(at(x0 + first + 2), Span(y0, y0 + STAIR_ROWS - 1));
    stop(x0 + 0.5f, y0 + 3, upper.base + 1);
    stop(x0 + 0.5f, y0 + STAIR_ROWS + 0.5f, upper.base + 1);
    if (routing == Routing.routed) {
        foreach (spot; stops[0 .. count]) {
            lower.tower.stop(spot.x, spot.y, spot.z);
        }
    }
}

Frame frameOf(ref const Quarter q, Halls halls, Floor floor, const(Biome)* biome, ref const Stair stair, Laid laid, Owns owns, Canvas* canvas, const(Backrooms)* tables) {
    const(Level)* level = &floor.level();
    int far = q.tower.column().high;
    int x0 = origin(halls, Axis.x, *level);
    int y0 = origin(halls, Axis.y, *level);
    int regionY = y0;
    if (stair.isOn(floor.layer)) {
        regionY = stair.y + STAIR_DEPTH;
    }
    Frame f;
    f.tower = q.tower;
    f.canvas = canvas;
    f.base = floor.base;
    f.room = level.room;
    f.doorHeight = lowerOf(MOST_DOOR_HEIGHT, level.room);
    f.hallWidth = level.hallWidth;
    f.far = far;
    f.pillarEvery = laid.pillarEvery;
    f.biome = biome;
    f.hall = level.hall;
    f.halls = halls;
    f.marks.put(FrameMark.lobby, laid.plan == Plan.lobby);
    f.marks.put(FrameMark.shaft, q.hasShaft() && (!level.isMaze() || q.dropsBelow()));
    f.marks.put(FrameMark.well, q.hasWell());
    f.marks.put(FrameMark.wellDoor, q.door == WellDoor.here);
    f.marks.put(FrameMark.top, floor.isTop());
    f.x0 = x0;
    f.y0 = y0;
    f.region = Region(Span(x0, far - 1), Span(regionY, far - 1));
    f.owns = owns;
    f.tables = tables;
    if (biome.trim != Material.none) {
        bool skirted = rollChance(f, tables.tuning.skirtingOdds);
        f.marks.put(FrameMark.skirting, skirted);
    }
    return f;
}

void stairwell(ref Frame f) {
    int wall = SHAFT + 1;
    Span side = Span(0, wall);
    f.paint(f.biome.wall, line(Axis.x, wall, side, roomZ(f)));
    f.paint(f.biome.wall, line(Axis.y, wall, side, roomZ(f)));
    if (f.hasWellDoor()) {
        Span door = Span(1, DOOR_WIDTH);
        int lintel = f.base + f.doorHeight + 1;
        f.paint(Material.none, line(Axis.x, wall, door, Span(f.base + 1, f.base + f.doorHeight)));
        f.paint(f.tables.rooms.sign, line(Axis.x, wall, door, at(lintel)));
    }
}

void paintFloor(ref Frame f, ref const Doors[4] lines, Plan plan, Owns borders) {
    shell(f);
    if (plan == Plan.maze) {
        maze(f, lines);
    } else {
        Forbid forbid = walls(f, lines, borders);
        if (plan == Plan.lobby) {
            light(f, f.biome.light, f.far - 2, f.far - 2);
            if (f.hasWell()) {
                stairwell(f);
            }
        } else if (plan == Plan.solid) {
            f.paint(f.biome.wall, boxOf(f.region.x, f.region.y, roomZ(f)));
        } else if (plan == Plan.chapel) {
            chapel(f);
        } else if (plan != Plan.rooms) {
            opened(f, plan);
        } else {
            Found found;
            split(f, f.region, forbid, found, 0);
            furnish(f, found);
        }
    }
}
