module plugins.library.plugin;

import core.stdc.math : ceil, sqrt;
import contract.api : Api, dataOf, entryOf;
import contract.binding : List, bound, onEdge, settingsOf;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.grounds : Heights, HorosphereForm, KindId, Risen, RisingKind;
import contract.material : Material;
import contract.registry : Entered, Registry;
import contract.site : Rhythm, Site, SitePart, Span, Spot;
import contract.tags : KindTag, MaybeIndex, RoomTag, tagNamed;
import blocks = plugins.blocks.blocks;
import plugins.connector.connector : Connection, connect, footTile;
import plugins.connector.settings : ConnectorMaterials = Materials, HALF_WIDTH, Routing, Style, connectorOf;
import plugins.turtle.turtle : Along, Cell, EVERY_HEIGHT, FACE_CORNERS, Offset, Rows, STAIR_HEADROOM, TURN_TREADS, Turtle, boxOf, cornersOf, floorDiv, floorMod, higherOf, line, lowerOf, mixed, onWedge, ringRows, roll, treadSpan, upright, wedgeRows;

enum string LOOK = "library:look";

enum int STORY = 6;
enum int CEILING_AT = STORY - 1;
enum int HALL_STORY = 2 * STORY;
enum int BOTTOM = -12;
enum int ROOF = 11;
enum int LOWEST_FLIGHT = -2;
enum int HIGHEST_FLIGHT = 0;
enum int PIER = 3;
enum int DOOR = 2;
enum int CLEAR = 6;
enum Cell LAMP = Cell(10, 4);
enum Span TABLE_X = Span(3, 8);
enum Span TABLE_Y = Span(5, 6);
enum int BALCONY = 3;
enum int DESK = 8;
enum int PARTITION = 6;
enum int STUDY_DOOR = 3;
enum Span LOUNGE_SHELF = Span(3, 8);
enum Span LOUNGE_TABLE_X = Span(4, 5);
enum Span LOUNGE_TABLE_Y = Span(9, 10);
enum Span LOCKERS_X = Span(3, 8);
enum int LOCKERS_Y = 1;
enum int LOCKER_HEIGHT = 2;
enum int COUNTER_X = 1;
enum Span COUNTER_Y = Span(4, 8);
enum int SINK_Y = 6;
enum ulong STUDY_SALT = 0x452821E6;
enum ulong LOOP_SALT = 0x38D01377;
enum ulong STATION_SALT = 0x5851F42D;
enum ulong BENCH_SALT = 0x2545F491;
enum int STORIES = (ROOF - BOTTOM + 1) / STORY;
enum int HALL_STORIES = (ROOF - BOTTOM + 1) / HALL_STORY;
immutable Cell[4] STUDY_DOORS = [Cell(PARTITION, 3), Cell(PARTITION, 9), Cell(3, PARTITION), Cell(9, PARTITION)];
immutable Cell[4] STUDY_DESKS = [Cell(2, 2), Cell(8, 2), Cell(2, 8), Cell(8, 8)];
immutable Cell[3] STUDY_LAMPS = [Cell(3, 3), Cell(3, 9), Cell(9, 9)];
immutable int[2] LOUNGE_ROWS = [3, 6];
enum double SHAFT_SHARE = 4;
enum Heights RISING_HEIGHTS = Heights(0.0, double.infinity, 1.2);
enum ulong KIND_SALT = 0x3B9ACA07;
enum ulong FLOOR_SALT = 0x7F4A7C15;
enum ulong WALL_SALT = 0x1B873593;
enum uint LIBRARY_TAG = tagNamed("library:library");
enum uint STACKS_TAG = tagNamed("library:stacks");
enum uint STACKS_AREA = tagNamed("library:stacks-area");
enum uint COPY_ROOM_AREA = tagNamed("library:copy-room-area");
enum uint HALL_AREA = tagNamed("library:hall-area");
enum uint ATRIUM_AREA = tagNamed("library:atrium-area");
enum size_t MOST_CHOICES = 16;
immutable Rhythm[2] WALL_BOOKS = [Rhythm(2 * STORY, 2, 2), Rhythm(2 * STORY, STORY + 2, 2)];

enum int SIGN_HEIGHT = 3;
immutable Cell[4] MOUTH_POSTS = [Cell(6, 6), Cell(-7, 6), Cell(6, -7), Cell(-7, -7)];
enum int ROOM_ROOF = STORY + 1;
enum Span DESK_SPAN = Span(-1, 0);
enum int PLATE_X = -2;
enum int EDITOR_X = -4;
enum int ROOM_SIGN_X = -10;
enum int ROOM_SIGN_HIGH = 4;
enum size_t SHOWN_COPIES = 4;
immutable int[SHOWN_COPIES] EXHIBIT_X = [-6, -3, 1, 4];
enum int EXHIBIT_BACK = -8;
enum int EXHIBIT_WEIGHT_Y = -7;
enum int EXHIBIT_PLACED_Y = -6;
enum Span EXHIBIT_WALK_Y = Span(-7, -5);
enum int COPIES_THAT_LOSE_WEIGHT = 1;
enum int COPIES_THAT_LOSE_PLACING = 2;
enum int COPIES_THAT_LOSE_WALKING = 3;
enum double SCENE_CRUST = 1.5;
enum Spot SCENE_ROUTE_END = Spot(2.5f, 0.5f, 1);

enum double WELL = 4.5;
enum double STAIR_OUT = 8.5;
enum double SHELF = 10.5;
enum double RIM = 12;
enum double EVERYWHERE = 100;
enum double ROUTE_RADIUS = 7;
enum int TOP_TREAD = STORY;
enum int ROUTE_TREADS = 20 * TURN_TREADS;
enum int LAMP_SPOT = 6;
enum double WALLED_PAST_CRUST = 0.5;
immutable Spot SPAWN = Spot(10, 7, 1);

enum int MAIN_STORY = -BOTTOM / STORY;
enum int ROOM_WALL = 8;
enum Span ROOM = Span(1, ROOM_WALL - 1);
enum Span ROOM_DOOR = Span(4, 5);
enum int ROOM_DOOR_TOP = 3;
enum int ROOM_HEADROOM = STORY - 2;
enum Cell ROOM_LAMP = Cell(4, 4);
enum int DESCENT_FROM = 2;
enum Span DESCENT_Y = Span(2, 3);
enum Span BASEMENT_ROW = Span(3, 4);
enum int PIPE_BELOW_CEILING = 1;
immutable int[2] PIPE_ROWS = [2, 7];
enum size_t MOST_ROOMS = 24;
enum size_t MOST_PIECES = 12;
enum uint PICK_STEPS = 1000;
enum ulong ROOM_SALT = 0x6C62272E;
enum ulong ROOM_PICK_SALT = 0x07BB0142;
enum ulong ROOM_LOOP_SALT = 0x62B82175;
enum ulong ROOM_DOOR_SALT = 0x6A5D39EA;

enum Level : ubyte {
    main,
    basement,
}

enum Descent : ubyte {
    none,
    down,
}

struct Piece {
    Material material;
    int x;
    int y;
    int z;
    int wide;
    int deep;
    int tall;
}

struct Room {
    @onEdge double weight = 1;
    Level level;
    Material wall;
    Material floor;
    Material light;
    Descent stair;
    List!(Piece, MOST_PIECES) pieces;
}

struct Materials {
    Material frame;
    Material ceiling;
    Material lamp;
    Material table;
    Material stair;
    Material well;
    Material partition;
    Material lounge;
    Material press;
    Material lab;
    Material bench;
    Material locker;
    Material sink;
    Material workbench;
    Material staffFloor;
    Material staffCeiling;
    Material staffWall;
    Material catalog;
    Material pipe;
    Material thread;
    Material desk;
    Material editor;
    Material plate;
    Material notice;
    Material copySign;
    Material roomSign;
    Material weight;
    Material placed;
    List!(Material, SHOWN_COPIES) tallies;
    List!(Material, MOST_CHOICES) floors;
    List!(Material, MOST_CHOICES) books;
    List!(Room, MOST_ROOMS) rooms;
}

struct Tuning {
    double riseOdds;
    double shaftOdds;
    double hallOdds;
    double stairOdds;
    double atriumOdds;
    double studyOdds;
    double loungeOdds;
    double staffOdds;
    double loopOdds;
    double arcadeOdds;
    double solidOdds;
    double stationLots;
    double pressLots;
    double labLots;
    double benchLots;
    int spiralBelow;
    double roomOdds;
    double basementRoomOdds;
    double roomLoopOdds;
}

struct Library {
    Materials materials;
    Tuning tuning;
    ConnectorMaterials connector;
}

void resolve(const(Content)* content, void* state) {
    Library* library = &stateOf!Library(state);
    library.connector = connectorOf(content);
    library.materials = content.bound!Materials("library:materials");
    library.tuning = content.settingsOf!Tuning("library");
}

const(Library)* libraryIn(const(void)* data) {
    return dataOf!(const(Library)*)(data);
}

const(Library)* enteredLibrary(const(void)* data) {
    return cast(const(Library)*) dataOf!Entered(data).state;
}

Material floorOf(ulong hash, ref const Materials materials) {
    return materials.floors.items[cast(size_t)(roll(hash, FLOOR_SALT) * materials.floors.count)];
}

Material bookOf(Turtle tower, ref const Materials materials) {
    return materials.books.items[tower.pick(materials.books.count)];
}

enum Kind : ubyte {
    gallery,
    hall,
    stair,
    atrium,
    studies,
    lounge,
    staff,
}

enum Wall : ubyte {
    door,
    arcade,
    solid,
}

enum Clearing : ubyte {
    built,
    clear,
}

struct Quarter {
    Turtle tower;
    Clearing clearing;

    bool isClear() const {
        return clearing == Clearing.clear;
    }
}

Clearing clearingAt(Turtle corner, ref const Risen risen) {
    bool clear = blocks.probeTaken(corner, risen);
    if (clear) {
        return Clearing.clear;
    } else {
        return Clearing.built;
    }
}

Kind kindOf(ulong face, ref const Tuning tuning) {
    double chance = roll(face, KIND_SALT);
    if (chance < tuning.hallOdds) {
        return Kind.hall;
    } else if (chance < tuning.hallOdds + tuning.stairOdds) {
        return Kind.stair;
    } else if (chance < tuning.hallOdds + tuning.stairOdds + tuning.atriumOdds) {
        return Kind.atrium;
    } else if (chance < tuning.hallOdds + tuning.stairOdds + tuning.atriumOdds + tuning.studyOdds) {
        return Kind.studies;
    } else if (chance < tuning.hallOdds + tuning.stairOdds + tuning.atriumOdds + tuning.studyOdds + tuning.loungeOdds) {
        return Kind.lounge;
    } else if (chance < tuning.hallOdds + tuning.stairOdds + tuning.atriumOdds + tuning.studyOdds + tuning.loungeOdds + tuning.staffOdds) {
        return Kind.staff;
    } else {
        return Kind.gallery;
    }
}

Wall wallOf(ulong edge, ref const Tuning tuning) {
    double chance = roll(edge, WALL_SALT);
    if (chance < tuning.arcadeOdds) {
        return Wall.arcade;
    } else if (chance < tuning.arcadeOdds + tuning.solidOdds) {
        return Wall.solid;
    } else {
        return Wall.door;
    }
}

void spread(ref const Quarter q, Material material, Span z, Rhythm rhythm) {
    int far = q.tower.column().high;
    if (!q.isClear()) {
        q.tower.paint(material, boxOf(Span(0, far), Span(0, far), z), rhythm);
    } else {
        if (z.low <= 0) {
            q.tower.paint(material, boxOf(Span(0, far), Span(0, far), Span(z.low, lowerOf(z.high, 0))), rhythm);
        }
        if (z.high > 0) {
            Span open = Span(higherOf(z.low, 1), z.high);
            q.tower.paint(material, boxOf(Span(HALF_WIDTH, far), Span(0, far), open), rhythm);
            q.tower.paint(material, boxOf(Span(0, HALF_WIDTH - 1), Span(HALF_WIDTH, far), open), rhythm);
        }
    }
}

void shelves(Turtle tower, Along direction, Span span, Span z, ref const Materials materials) {
    tower.paint(materials.frame, line(direction, span, z));
    foreach (along; span.low .. span.high + 1) {
        foreach (row; WALL_BOOKS) {
            tower.paint(bookOf(tower, materials), line(direction, Span(along, along), z), row);
        }
    }
}

void wall(Turtle tower, Along direction, ulong edge, ref const Library library) {
    int far = tower.column().high;
    Span rooms = Span(BOTTOM + 1, ROOF - 1);
    final switch (wallOf(edge, library.tuning)) {
        case Wall.door:
            shelves(tower, direction, Span(0, far - DOOR), rooms, library.materials);
            break;
        case Wall.arcade:
            shelves(tower, direction, Span(0, PIER - 1), rooms, library.materials);
            break;
        case Wall.solid:
            shelves(tower, direction, Span(0, far), rooms, library.materials);
            break;
    }
}

void closeEdge(Turtle tower, Along direction, ulong edge, Span z, ref const Library library) {
    if (wallOf(edge, library.tuning) == Wall.arcade) {
        shelves(tower, direction, Span(PIER, ROOM_WALL), z, library.materials);
    }
}

void stack(Turtle tower, Span x, Span y, Span z, ref const Materials materials) {
    tower.paint(materials.frame, boxOf(x, y, z), Rhythm(STORY, 1, 3));
    tower.paint(bookOf(tower, materials), boxOf(x, y, z), Rhythm(STORY, 2, 1));
}

bool isEligible(ref const Room room, Level level, int story) {
    return room.level == level && (room.stair == Descent.none || story > 0);
}

Level levelOf(int story) {
    if (story < MAIN_STORY) {
        return Level.basement;
    } else {
        return Level.main;
    }
}

double roomOddsOf(Level level, ref const Tuning tuning) {
    final switch (level) {
        case Level.main:
            return tuning.roomOdds;
        case Level.basement:
            return tuning.basementRoomOdds;
    }
}

MaybeIndex!Room roomAt(ulong hash, int story, ref const Library library) {
    Level level = levelOf(story);
    const(Room)[] rooms = library.materials.rooms.slice();
    double total = 0;
    foreach (ref room; rooms) {
        if (isEligible(room, level, story)) {
            total += room.weight;
        }
    }
    if (!(roll(hash, ROOM_SALT) < roomOddsOf(level, library.tuning)) || !(total > 0)) {
        return MaybeIndex!Room.init;
    } else {
        double left = (mixed(hash, ROOM_PICK_SALT) % PICK_STEPS) / cast(double) PICK_STEPS * total;
        uint index = 0;
        while (index < rooms.length && !(isEligible(rooms[index], level, story) && left < rooms[index].weight)) {
            if (isEligible(rooms[index], level, story)) {
                left -= rooms[index].weight;
            }
            index += 1;
        }
        if (index < rooms.length) {
            return MaybeIndex!Room.of(index);
        } else {
            return MaybeIndex!Room.init;
        }
    }
}

void descend(Turtle tower, int floor, Material stair) {
    int below = floor - STORY;
    foreach (step; 0 .. STORY - 1) {
        int x = DESCENT_FROM + step;
        int top = floor - 1 - step;
        tower.paint(Material.none, boxOf(Span(x, x), DESCENT_Y, Span(top + 1, top + ROOM_HEADROOM)));
        tower.paint(stair, boxOf(Span(x, x), DESCENT_Y, Span(below + 1, top)));
    }
    int landing = DESCENT_FROM + STORY - 1;
    tower.paint(Material.none, boxOf(Span(landing, landing), DESCENT_Y, Span(below + 1, below + ROOM_HEADROOM)));
}

void room(Turtle tower, ref const Room made, int story, ulong hash, ulong edgeX, ulong edgeY, ref const Library library) {
    int floor = BOTTOM + story * STORY;
    Span inside = Span(floor + 1, floor + ROOM_HEADROOM);
    Span inner = Span(ROOM_WALL, ROOM_WALL);
    tower.paint(Material.none, boxOf(ROOM, ROOM, inside));
    if (made.floor != Material.none) {
        tower.paint(made.floor, boxOf(ROOM, ROOM, Span(floor, floor)));
    }
    tower.paint(made.wall, boxOf(inner, Span(0, ROOM_WALL), inside));
    tower.paint(made.wall, boxOf(Span(0, ROOM_WALL - 1), inner, inside));
    closeEdge(tower, Along.x, edgeX, inside, library);
    closeEdge(tower, Along.y, edgeY, inside, library);
    Span door = Span(floor + 1, floor + ROOM_DOOR_TOP);
    ulong first = mixed(hash, ROOM_DOOR_SALT) % 2;
    bool looped = roll(hash, ROOM_LOOP_SALT) < library.tuning.roomLoopOdds;
    if (looped || first == 0) {
        tower.paint(Material.none, boxOf(inner, ROOM_DOOR, door));
    }
    if (looped || first == 1) {
        tower.paint(Material.none, boxOf(ROOM_DOOR, inner, door));
    }
    foreach (ref piece; made.pieces.slice()) {
        Material material = piece.material;
        if (material == Material.none) {
            material = bookOf(tower, library.materials);
        }
        Span x = Span(piece.x, lowerOf(piece.x + piece.wide - 1, ROOM.high));
        Span y = Span(piece.y, lowerOf(piece.y + piece.deep - 1, ROOM.high));
        Span z = Span(floor + piece.z, lowerOf(floor + piece.z + piece.tall - 1, floor + ROOM_HEADROOM));
        tower.paint(material, boxOf(x, y, z));
    }
    if (made.light != Material.none) {
        tower.paint(made.light, boxOf(Span(ROOM_LAMP.x, ROOM_LAMP.x), Span(ROOM_LAMP.y, ROOM_LAMP.y), Span(floor + CEILING_AT, floor + CEILING_AT)));
    }
    if (made.stair == Descent.down) {
        descend(tower, floor, library.materials.stair);
    }
}

void divide(Turtle tower, Turtle corner, ref const Library library) {
    ulong hash = quarterHash(corner);
    ulong edgeX = corner.probeHash(SitePart.edge);
    ulong edgeY = corner.right().probeHash(SitePart.edge);
    foreach (story; 0 .. STORIES) {
        ulong own = mixed(hash, ROOM_SALT + story);
        MaybeIndex!Room chosen = roomAt(own, story, library);
        if (chosen.exists) {
            room(tower, library.materials.rooms.items[chosen.value], story, own, edgeX, edgeY, library);
        }
    }
}

void basement(Turtle tower, ref const Materials materials) {
    int far = tower.column().high;
    Span below = Span(BOTTOM, BOTTOM + MAIN_STORY * STORY - 1);
    stack(tower, Span(3, 7), BASEMENT_ROW, below, materials);
    foreach (row; PIPE_ROWS) {
        tower.paint(materials.pipe, boxOf(Span(1, far), Span(row, row), below), Rhythm(STORY, CEILING_AT - PIPE_BELOW_CEILING, 1));
    }
}

bool hasRooms(Kind kind, size_t index) {
    return kind == Kind.gallery || (kind == Kind.stair && index != 0);
}

ulong quarterHash(Turtle corner) {
    return corner.probeHash(SitePart.vertex) ^ corner.probeHash(SitePart.face);
}

void floors(ref const Quarter q, Kind kind, Material material, Turtle corner, ref const Library library) {
    const(Materials)* materials = &library.materials;
    Span whole = Span(BOTTOM, ROOF);
    int story = STORY;
    if (kind == Kind.hall) {
        story = HALL_STORY;
    }
    Material ceiling = materials.ceiling;
    if (kind == Kind.staff) {
        ceiling = materials.staffCeiling;
    }
    spread(q, Material.none, Span(BOTTOM + 1, ROOF - 1), EVERY_HEIGHT);
    spread(q, material, whole, Rhythm(story, 0, 1));
    spread(q, ceiling, whole, Rhythm(story, story - 1, 1));
    q.tower.paint(materials.lamp, boxOf(Span(LAMP.x, LAMP.x), Span(LAMP.y, LAMP.y), whole), Rhythm(story, story - 1, 1));
    if (kind == Kind.hall) {
        q.tower.paint(materials.table, boxOf(TABLE_X, TABLE_Y, whole), Rhythm(HALL_STORY, 1, 1));
        ulong hash = quarterHash(corner);
        foreach (floor; 0 .. HALL_STORIES) {
            if (mixed(mixed(hash, BENCH_SALT), floor) % cast(ulong) library.tuning.stationLots < library.tuning.benchLots) {
                int level = BOTTOM + floor * HALL_STORY + 1;
                q.tower.paint(materials.bench, boxOf(Span(TABLE_X.high, TABLE_X.high), Span(TABLE_Y.low, TABLE_Y.low), Span(level, level)));
            }
        }
    }
}

void atrium(ref const Quarter q, Material material, size_t index, ref const Materials materials) {
    Span whole = Span(BOTTOM, ROOF);
    int far = q.tower.column().high;
    spread(q, Material.none, Span(BOTTOM + 1, ROOF - 1), EVERY_HEIGHT);
    spread(q, material, Span(BOTTOM, BOTTOM), EVERY_HEIGHT);
    spread(q, materials.ceiling, Span(ROOF, ROOF), EVERY_HEIGHT);
    q.tower.paint(materials.lamp, boxOf(Span(LAMP.x, LAMP.x), Span(LAMP.y, LAMP.y), Span(ROOF, ROOF)));
    q.tower.paint(materials.table, boxOf(Span(DESK, far), Span(DESK, far), Span(BOTTOM + 1, BOTTOM + 1)));
    if (index == 0) {
        q.tower.paint(materials.catalog, boxOf(Span(DESK, DESK), Span(DESK, DESK), Span(BOTTOM + 1, BOTTOM + 1)));
    }
    if (!q.isClear()) {
        q.tower.paint(material, boxOf(Span(0, far), Span(0, BALCONY), whole), Rhythm(STORY, 0, 1));
        q.tower.paint(material, boxOf(Span(0, BALCONY), Span(0, far), whole), Rhythm(STORY, 0, 1));
    }
}

Material stationOf(ulong hash, size_t place, ref const Library library) {
    ulong lot = mixed(hash, place) % cast(ulong) library.tuning.stationLots;
    if (lot < library.tuning.labLots) {
        return library.materials.lab;
    } else if (lot < library.tuning.labLots + library.tuning.pressLots) {
        return library.materials.press;
    } else {
        return Material.none;
    }
}

void studies(Turtle tower, ulong hash, ref const Library library) {
    const(Materials)* materials = &library.materials;
    Span whole = Span(BOTTOM, ROOF);
    int far = tower.column().high;
    Rhythm walls = Rhythm(STORY, 1, STORY - 2);
    tower.paint(materials.partition, boxOf(Span(PARTITION, PARTITION), Span(1, far), whole), walls);
    tower.paint(materials.partition, boxOf(Span(1, far), Span(PARTITION, PARTITION), whole), walls);
    size_t closed = cast(size_t)(mixed(hash, STUDY_SALT) % STUDY_DOORS.length);
    bool looped = roll(hash, LOOP_SALT) < library.tuning.loopOdds;
    foreach (index, door; STUDY_DOORS) {
        if (looped || index != closed) {
            tower.paint(Material.none, boxOf(Span(door.x, door.x), Span(door.y, door.y), whole), Rhythm(STORY, 1, STUDY_DOOR));
        }
    }
    foreach (carrel, desk; STUDY_DESKS) {
        tower.paint(materials.table, boxOf(Span(desk.x, desk.x + 1), Span(desk.y, desk.y), whole), Rhythm(STORY, 1, 1));
        foreach (story; 0 .. STORIES) {
            Material station = stationOf(mixed(hash, STATION_SALT), story * STUDY_DESKS.length + carrel, library);
            if (station != Material.none) {
                int level = BOTTOM + story * STORY + 1;
                tower.paint(station, boxOf(Span(desk.x, desk.x), Span(desk.y, desk.y), Span(level, level)));
            }
        }
    }
    foreach (lamp; STUDY_LAMPS) {
        tower.paint(materials.lamp, boxOf(Span(lamp.x, lamp.x), Span(lamp.y, lamp.y), whole), Rhythm(STORY, CEILING_AT, 1));
    }
}

void lounge(Turtle tower, ref const Materials materials) {
    Span whole = Span(BOTTOM, ROOF);
    foreach (row; LOUNGE_ROWS) {
        tower.paint(materials.frame, boxOf(LOUNGE_SHELF, Span(row, row), whole), Rhythm(STORY, 1, 1));
        tower.paint(bookOf(tower, materials), boxOf(LOUNGE_SHELF, Span(row, row), whole), Rhythm(STORY, 2, 1));
    }
    tower.paint(materials.table, boxOf(LOUNGE_TABLE_X, LOUNGE_TABLE_Y, whole), Rhythm(STORY, 1, 1));
}

void staff(Turtle tower, ref const Materials materials) {
    Span whole = Span(BOTTOM, ROOF);
    tower.paint(materials.staffWall, boxOf(LOCKERS_X, Span(LOCKERS_Y, LOCKERS_Y), whole), Rhythm(STORY, 1, STORY - 2));
    tower.paint(materials.locker, boxOf(LOCKERS_X, Span(LOCKERS_Y, LOCKERS_Y), whole), Rhythm(STORY, 1, LOCKER_HEIGHT));
    tower.paint(materials.table, boxOf(Span(COUNTER_X, COUNTER_X), COUNTER_Y, whole), Rhythm(STORY, 1, 1));
    tower.paint(materials.sink, boxOf(Span(COUNTER_X, COUNTER_X), Span(SINK_Y, SINK_Y), whole), Rhythm(STORY, 1, 1));
    tower.paint(materials.workbench, boxOf(Span(COUNTER_X, COUNTER_X), Span(COUNTER_Y.high, COUNTER_Y.high), whole), Rhythm(STORY, 1, 1));
}

void tread(Turtle tower, int x, Span y, int top, Material stair) {
    tower.paint(stair, boxOf(Span(x, x), y, Span(top - 1, top)));
}

void stairwell(Turtle tower, Material stair) {
    Span low = Span(1, 3);
    Span high = Span(5, 7);
    foreach (flight; LOWEST_FLIGHT .. HIGHEST_FLIGHT + 1) {
        int level = flight * STORY + 1;
        tower.paint(Material.none, boxOf(Span(3, 8), Span(1, 7), Span(level + STORY - 2, level + STORY - 1)));
        foreach (step; 0 .. 2) {
            tread(tower, 3 + step, low, level + step, stair);
        }
        tower.paint(stair, boxOf(Span(5, 8), Span(1, 7), Span(level + 1, level + 2)));
        foreach (step; 0 .. 3) {
            tread(tower, 4 - step, high, level + 3 + step, stair);
        }
    }
}

void quarter(Turtle corner, size_t index, Kind kind, Material material, ref const Risen risen, ref const Library library) {
    KindTag rising = corner.probeRising();
    if (rising != KindTag.of(STACKS_TAG)) {
        Quarter q = Quarter(upright(corner), clearingAt(corner, risen));
        if (kind == Kind.atrium) {
            atrium(q, material, index, library.materials);
        } else {
            floors(q, kind, material, corner, library);
        }
        if (!q.isClear()) {
            wall(q.tower, Along.x, corner.probeHash(SitePart.edge), library);
            wall(q.tower, Along.y, corner.right().probeHash(SitePart.edge), library);
        }
        if (kind == Kind.stair && index == 0 && !q.isClear()) {
            stairwell(q.tower, library.materials.stair);
        } else if (kind == Kind.studies && !q.isClear()) {
            studies(q.tower, quarterHash(corner), library);
        } else if (kind == Kind.lounge && !q.isClear()) {
            lounge(q.tower, library.materials);
        } else if (kind == Kind.staff && !q.isClear()) {
            staff(q.tower, library.materials);
        } else if (kind == Kind.gallery) {
            Span stories = Span(BOTTOM + 1, ROOF - 1);
            stack(q.tower, Span(3, 7), Span(CLEAR, CLEAR + 1), stories, library.materials);
            uint second = q.tower.pick(2);
            if (second == 0) {
                stack(q.tower, Span(3, 7), Span(CLEAR + 3, CLEAR + 4), stories, library.materials);
            }
        }
        if (hasRooms(kind, index) && !q.isClear()) {
            basement(q.tower, library.materials);
            divide(q.tower, corner, library);
        }
    }
}

void threads(ref const Turtle[FACE_CORNERS] corners, ref const Risen risen, Material thread) {
    KindTag stacks = KindTag.of(STACKS_TAG);
    foreach (index; 0 .. FACE_CORNERS) {
        if (corners[index].probeRising() == stacks) {
            Turtle before = corners[(index + FACE_CORNERS - 1) % FACE_CORNERS];
            Turtle after = corners[(index + 1) % FACE_CORNERS];
            if (before.probeRising() != stacks && !blocks.probeTaken(before, risen)) {
                Turtle tower = upright(before);
                int far = tower.column().high;
                tower.paint(thread, boxOf(Span(far, far), Span(0, far), Span(0, 0)));
            }
            if (after.probeRising() != stacks && !blocks.probeTaken(after, risen)) {
                Turtle tower = upright(after);
                int far = tower.column().high;
                tower.paint(thread, boxOf(Span(0, far), Span(far, far), Span(0, 0)));
            }
        }
    }
}

void tile(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    const(Library)* library = libraryIn(data);
    Turtle face = Turtle(api, site);
    ulong hash = face.probeHash(SitePart.face);
    Kind kind = kindOf(hash, library.tuning);
    Material material = floorOf(hash, library.materials);
    if (kind == Kind.lounge) {
        material = library.materials.lounge;
    } else if (kind == Kind.staff) {
        material = library.materials.staffFloor;
    }
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    foreach (index, corner; corners) {
        quarter(corner, index, kind, material, *risen, *library);
    }
    if (kind != Kind.atrium) {
        threads(corners, *risen, library.materials.thread);
    }
}

void foot(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    connect(Turtle(api, site), *risen, risen.tag.value, Connection.rolled(&libraryIn(data).connector));
}

void stories(Turtle tower, double outer, Span z, Material floor, ref const Materials materials) {
    Rows ring = ringRows(tower.column(), WELL, outer);
    Rows well = ringRows(tower.column(), 0, WELL);
    tower.paintRows(Material.none, ring, z);
    tower.paintRows(Material.none, well, z);
    tower.paintRows(floor, ring, z, Rhythm(STORY, 0, 1));
    tower.paintRows(materials.well, well, z, Rhythm(STORY, 0, 1));
    tower.paintRows(materials.ceiling, ring, z, Rhythm(STORY, CEILING_AT, 1));
    immutable int[2] sides = [-LAMP_SPOT, LAMP_SPOT - 1];
    foreach (x; sides) {
        foreach (y; sides) {
            tower.paint(materials.lamp, boxOf(Span(x, x), Span(y, y), z), Rhythm(STORY, CEILING_AT, 1));
        }
    }
}

void shelving(Turtle tower, Span z, ref const Materials materials) {
    Rows wall = ringRows(tower.column(), SHELF, RIM);
    tower.paintRows(materials.frame, wall, z);
    foreach (row; wall.slice()) {
        tower.paint(bookOf(tower, materials), boxOf(row.x, Span(row.y, row.y), z), Rhythm(STORY, 2, 2));
    }
}

void descent(Turtle tower, int lastTread, Material stair) {
    Rows[TURN_TREADS] treads = wedgeRows(tower.column(), WELL, STAIR_OUT);
    foreach (at; -STAIR_HEADROOM .. lastTread + 1) {
        Rows* wedge = &treads[floorMod(at, TURN_TREADS)];
        tower.clearOver(*wedge, at);
        if (at >= 0) {
            tower.paintRows(stair, *wedge, treadSpan(at));
        }
    }
}

struct Ends {
    int walls;
    int landing;
}

Ends endsOf(Turtle foot, int length, ref const Tuning tuning) {
    double crust = foot.probeCrust();
    if (!(crust < double.infinity)) {
        return Ends(int.min, int.min);
    } else {
        int walls = -cast(int) ceil((crust + WALLED_PAST_CRUST) * length);
        return Ends(walls, (floorDiv(walls, length) - tuning.spiralBelow) * length);
    }
}

void block(Turtle tower, Material material, int x, int y, int z) {
    tower.paint(material, boxOf(Span(x, x), Span(y, y), Span(z, z)));
}

void mouthSigns(Turtle tower, ref const Materials materials) {
    foreach (post; MOUTH_POSTS) {
        block(tower, materials.notice, post.x, post.y, SIGN_HEIGHT - 2);
        block(tower, materials.roomSign, post.x, post.y, SIGN_HEIGHT - 1);
        block(tower, materials.copySign, post.x, post.y, SIGN_HEIGHT);
    }
}

void roomShell(Turtle tower, ref const Materials materials) {
    Rows inside = ringRows(tower.column(), 0, SHELF);
    Rows roof = ringRows(tower.column(), 0, RIM);
    tower.paintRows(Material.none, inside, Span(1, ROOM_ROOF - 1));
    shelving(tower, Span(1, ROOM_ROOF - 1), materials);
    tower.paintRows(materials.ceiling, roof, Span(ROOM_ROOF, ROOM_ROOF));
    immutable int[2] sides = [-LAMP_SPOT, LAMP_SPOT - 1];
    foreach (x; sides) {
        foreach (y; sides) {
            block(tower, materials.lamp, x, y, ROOM_ROOF);
        }
    }
    block(tower, materials.lamp, 0, 0, ROOM_ROOF);
}

void exhibit(Turtle tower, int copies, ref const Materials materials) {
    int x = EXHIBIT_X[copies];
    block(tower, materials.partition, x, EXHIBIT_BACK, 1);
    block(tower, materials.tallies.items[copies], x, EXHIBIT_BACK, 2);
    if (copies < COPIES_THAT_LOSE_WALKING) {
        tower.paint(materials.thread, boxOf(Span(x, x), EXHIBIT_WALK_Y, Span(0, 0)));
    }
    if (copies < COPIES_THAT_LOSE_PLACING) {
        block(tower, materials.placed, x, EXHIBIT_PLACED_Y, 1);
    }
    if (copies < COPIES_THAT_LOSE_WEIGHT) {
        block(tower, materials.weight, x, EXHIBIT_WEIGHT_Y, 1);
    }
}

void copyRoom(Turtle tower, Material floor, ref const Materials materials) {
    Rows ground = ringRows(tower.column(), 0, RIM);
    tower.paintRows(floor, ground, Span(0, 0));
    tower.paint(materials.desk, boxOf(DESK_SPAN, DESK_SPAN, Span(1, 1)));
    tower.paint(materials.plate, boxOf(Span(PLATE_X, PLATE_X), DESK_SPAN, Span(2, 2)));
    tower.paint(materials.frame, boxOf(Span(PLATE_X, PLATE_X), DESK_SPAN, Span(1, 1)));
    tower.paint(materials.editor, boxOf(Span(EDITOR_X, EDITOR_X), DESK_SPAN, Span(1, 1)));
    tower.paint(materials.copySign, boxOf(Span(ROOM_SIGN_X, ROOM_SIGN_X), DESK_SPAN, Span(ROOM_SIGN_HIGH, ROOM_SIGN_HIGH)));
    tower.paint(materials.roomSign, boxOf(Span(ROOM_SIGN_X, ROOM_SIGN_X), DESK_SPAN, Span(ROOM_SIGN_HIGH - 1, ROOM_SIGN_HIGH - 1)));
    foreach (copies; 0 .. cast(int) SHOWN_COPIES) {
        exhibit(tower, copies, materials);
    }
}

void shaft(const(Api)* api, Site base, const(Risen)* risen, const(void)* data) {
    const(Library)* library = libraryIn(data);
    Turtle tower = Turtle(api, base);
    int length = tower.edgeCells();
    int bottom = risen.segment * length;
    Turtle foot = Turtle(api, risen.foot);
    Ends ends = endsOf(foot, length, library.tuning);
    if (bottom >= ends.landing) {
        stacksDown(tower, risen.segment, length, ends, floorOf(foot.probeHash(SitePart.vertex), library.materials), library.materials);
    }
}

RoomTag hallOf(const(Api)* api, Site corner, const(Risen)* risen, Spot at, void* state) {
    const(Library)* library = &stateOf!Library(state);
    Turtle quarter = Turtle(api, corner);
    if (at.z < BOTTOM || !(at.z < ROOF + 1) || quarter.probeRising() == KindTag.of(STACKS_TAG)) {
        return RoomTag.init;
    } else {
        final switch (kindOf(quarter.probeHash(SitePart.face), library.tuning)) {
            case Kind.hall:
                return RoomTag.of(HALL_AREA);
            case Kind.atrium:
                return RoomTag.of(ATRIUM_AREA);
            case Kind.gallery:
            case Kind.stair:
            case Kind.studies:
            case Kind.lounge:
            case Kind.staff:
                return RoomTag.init;
        }
    }
}

RoomTag roomOf(const(Api)* api, Site segment, const(Risen)* risen, Spot at, void* state) {
    int length = Turtle(api, segment).edgeCells();
    Ends ends = endsOf(Turtle(api, risen.foot), length, stateOf!Library(state).tuning);
    int bottom = risen.segment * length;
    double across = sqrt(at.x * at.x + at.y * at.y);
    if (bottom == ends.landing && at.z >= 1 && at.z < ROOM_ROOF && across < SHELF) {
        return RoomTag.of(COPY_ROOM_AREA);
    } else if (bottom + at.z >= ends.landing && bottom + at.z < BOTTOM && across < RIM) {
        return RoomTag.of(STACKS_AREA);
    } else {
        return RoomTag.init;
    }
}

void stacksDown(Turtle tower, int segment, int length, Ends ends, Material floor, ref const Materials materials) {
    int bottom = segment * length;
    int top = lowerOf(ROOF, bottom + length - 1);
    Span deep = Span(higherOf(bottom, ends.walls), lowerOf(BOTTOM - 1, top));
    Span slab = Span(higherOf(BOTTOM, bottom), top);
    if (deep.low <= deep.high) {
        Span z = Span(deep.low - bottom, deep.high - bottom);
        stories(tower, SHELF, z, floor, materials);
        shelving(tower, z, materials);
    }
    if (slab.low <= slab.high) {
        stories(tower, EVERYWHERE, Span(slab.low - bottom, slab.high - bottom), floor, materials);
    }
    int lastTread = TURN_TREADS - 1;
    if (segment == 0) {
        lastTread = TOP_TREAD;
        Rows cap = ringRows(tower.column(), 0, WELL);
        tower.paintRows(materials.ceiling, cap, Span(ROOF, ROOF));
    }
    if (bottom == ends.landing) {
        roomShell(tower, materials);
    }
    descent(tower, lastTread, materials.stair);
    if (bottom == ends.landing) {
        copyRoom(tower, floor, materials);
    }
    if (segment == 0 && ends.landing != int.min) {
        mouthSigns(tower, materials);
    }
}

void route(Turtle tower, int treads) {
    foreach (index; 0 .. treads + 1) {
        int segment = floorDiv(-index, TURN_TREADS);
        Offset at = onWedge(-index, ROUTE_RADIUS);
        tower.forward(segment).stop(at.x, at.y, 1 - index - segment * TURN_TREADS);
    }
}

void world(const(Api)* api, Site site, const(void)* data) {
    const(Library)* library = enteredLibrary(data);
    Turtle at = Turtle(api, site);
    KindId kind = api.horosphere(api, library.tuning.riseOdds, HorosphereForm.solid, LIBRARY_TAG, &tile, &library, library.sizeof);
    api.rooted(api, kind);
    api.look(api, kind, LOOK);
    api.tileReach(api, KindTag.of(LIBRARY_TAG), ROOF + 1, -BOTTOM);
    KindId stacks = api.sunken(api, library.tuning.shaftOdds, LIBRARY_TAG, STACKS_TAG, &shaft, &library, library.sizeof);
    api.openHorosphere(api, site, stacks, 2);
    Turtle tower = at.columnSite();
    route(tower, ROUTE_TREADS);
    tower.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}

void copyRoomScene(const(Api)* api, Site site, const(void)* data) {
    const(Library)* library = enteredLibrary(data);
    Turtle at = Turtle(api, site);
    KindId kind = api.horosphere(api, 0, HorosphereForm.solid, LIBRARY_TAG, &tile, &library, library.sizeof);
    api.rooted(api, kind);
    api.look(api, kind, LOOK);
    api.tileReach(api, KindTag.of(LIBRARY_TAG), ROOF + 1, -BOTTOM);
    KindId stacks = api.sunken(api, 0, LIBRARY_TAG, STACKS_TAG, &shaft, &library, library.sizeof);
    api.crust(api, KindTag.init, SCENE_CRUST);
    api.crust(api, KindTag.of(STACKS_TAG), SCENE_CRUST);
    api.openHorosphere(api, site, stacks, 2);
    Turtle tower = at.columnSite();
    int length = tower.edgeCells();
    int landing = endsOf(at, length, library.tuning).landing;
    route(tower, -landing);
    int segment = floorDiv(landing, length);
    tower.forward(segment).stop(SCENE_ROUTE_END.x, SCENE_ROUTE_END.y, SCENE_ROUTE_END.z);
    tower.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}

enum uint RIG_EDGES = 2;

void risenLibrary(const(Api)* api, Site site, const(void)* data) {
    const(Library)* library = enteredLibrary(data);
    Connection rig = Connection.forced(Style.paired, Routing.routed, &library.connector);
    KindId kind = api.horosphere(api, 0, HorosphereForm.solid, LIBRARY_TAG, &tile, &library, library.sizeof);
    api.foot(api, LIBRARY_TAG, &footTile, &rig, Connection.sizeof, 0);
    api.look(api, kind, LOOK);
    api.tileReach(api, KindTag.of(LIBRARY_TAG), ROOF + 1, -BOTTOM);
    api.openHorosphere(api, site, kind, RIG_EDGES);
}

immutable Dependency[2] NEEDS = [dependencyOn(BASE), dependencyOn("connector")];
immutable Manifest MANIFEST = Manifest("library", FIRST_VERSION, NEEDS[], null, &resolve, null, import("plugins/library/settings.conf"), import("plugins/library/library.decl"), import("plugins/library/library.content"), Library.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "library", "Library", &world);
    registry.addDebug(registry, "risenlibrary", "Risen library", &risenLibrary);
    registry.addDebug(registry, "copyroom", "Library's end", &copyRoomScene);
    RisingKind rising = {share: 1, form: HorosphereForm.solid, tag: LIBRARY_TAG, tile: &tile, look: LOOK, above: ROOF + 1, below: -BOTTOM, foot: &foot, heights: RISING_HEIGHTS};
    registry.addKind(registry, "library", &rising);
    RisingKind stacks = {share: SHAFT_SHARE, form: HorosphereForm.sunken, tag: STACKS_TAG, tile: &shaft, look: LOOK, under: LIBRARY_TAG};
    registry.addKind(registry, "librarystacks", &stacks);
    registry.addRooms(registry, "library:stacks", &roomOf);
    registry.addRooms(registry, "library:library", &hallOf);
}
