module plugins.library.library;

import core.stdc.math : ceil, sqrt;
import contract.api : Api, Declare, dataOf;
import contract.binding : List, bound, onEdge, settingsOf;
import contract.content : Content, stateOf;
import contract.grounds : GroundKind, Heights, HorosphereForm, Risen, Thickness;
import contract.material : Material;
import contract.registry : Entered;
import contract.site : Box, Rhythm, Site, SitePart, Span, Spot;
import contract.tags : KindTag, MaybeIndex, RoomTag, kindNamed, tagNamed;
import plugins.connector.connector : Connection, connect, footTile;
import plugins.connector.settings : ConnectorMaterials = Materials, HALF_WIDTH, Routing, Style, connectorOf;
import plugins.library.bookvoid : BookVoid, VoidMaterials, VoidTuning;
import plugins.library.flights : FlightStop, LIBRARY_STORY, eachFlightStop, stairDown;
import plugins.turtle.turtle : Along, Cell, EVERY_HEIGHT, FACE_CORNERS, Rows, TURN_TREADS, Turtle, at, boxOf, cornersOf, floorDiv, higherOf, line, lowerOf, mixed, probeTaken, ringRows, roll, strongestNear, upright;

enum string LOOK = "library:look";

enum int CEILING_AT = LIBRARY_STORY - 1;
enum int HALL_STORY = 2 * LIBRARY_STORY;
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
enum int STORIES = (ROOF - BOTTOM + 1) / LIBRARY_STORY;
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
enum KindTag LIBRARY_TAG = kindNamed("library:library");
enum KindTag STACKS_TAG = kindNamed("library:stacks");
enum uint STACKS_AREA = tagNamed("library:stacks-area");
enum uint COPY_ROOM_AREA = tagNamed("library:copy-room-area");
enum uint HALL_AREA = tagNamed("library:hall-area");
enum uint ATRIUM_AREA = tagNamed("library:atrium-area");
enum size_t MOST_CHOICES = 16;
immutable Rhythm[2] WALL_BOOKS = [Rhythm(2 * LIBRARY_STORY, 2, 2), Rhythm(2 * LIBRARY_STORY, LIBRARY_STORY + 2, 2)];

enum ulong REGION_SALT = 0x5245474E;
enum ulong CENTER_SALT = 0x43484E44;
enum int CHAIN = 6;
enum int RING_OUT = 4;
enum int CROWN_OUT = 2;
enum int CROWN_UNDER = 3;
enum int LONGEST_TRAIL = 3;

enum int SIGN_HEIGHT = 2;
immutable Cell[4] MOUTH_POSTS = [Cell(6, 6), Cell(-7, 6), Cell(6, -7), Cell(-7, -7)];
enum int ROOM_ROOF = LIBRARY_STORY + 1;
enum Span DESK_SPAN = Span(-1, 0);
enum int PLATE_X = -2;
enum int EDITOR_X = -4;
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
enum double SHELF = 10.5;
enum double RIM = 12;
enum double STACK_OUT = 10;
enum double EVERYWHERE = 100;
enum int TOP_TREAD = LIBRARY_STORY;
enum int ROUTE_EDGES = 20;
enum int LAMP_SPOT = 6;
enum double WALLED_PAST_CRUST = 0.5;
immutable Spot SPAWN = Spot(10, 7, 1);

enum int MAIN_STORY = -BOTTOM / LIBRARY_STORY;
enum int ROOM_WALL = 8;
enum Span ROOM = Span(1, ROOM_WALL - 1);
enum Span ROOM_DOOR = Span(4, 5);
enum int ROOM_DOOR_TOP = 3;
enum int ROOM_HEADROOM = LIBRARY_STORY - 2;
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
    Material trail;
    Material fruit;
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
    double regionShare;
    double chandelierOdds;
    double gardenOdds;
}

struct Library {
    Materials materials;
    Tuning tuning;
    ConnectorMaterials connector;
    BookVoid books;
}

void resolveLibrary(const(Content)* content, void* state) {
    Library* library = &stateOf!Library(state);
    library.connector = connectorOf(content);
    library.materials = content.bound!Materials("library:materials");
    library.tuning = content.settingsOf!Tuning("library");
    library.books = BookVoid(content.bound!VoidMaterials("library:void-materials"), content.settingsOf!VoidTuning("library"));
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
    hall,
    stair,
    atrium,
    studies,
    lounge,
    staff,
    gallery,
}

enum Wall : ubyte {
    door,
    arcade,
    solid,
}

enum Clearing : ubyte {
    built,
    clear,
    stacks,
}

struct Quarter {
    Turtle tower;
    Clearing clearing;

    bool isBuilt() const {
        return clearing == Clearing.built;
    }
}

Clearing clearingAt(Turtle corner, ref const Risen risen) {
    if (corner.probeRising() == STACKS_TAG) {
        return Clearing.stacks;
    } else if (probeTaken(corner, risen)) {
        return Clearing.clear;
    } else {
        return Clearing.built;
    }
}

Kind kindOf(ulong face, ref const Tuning tuning) {
    double[Kind.gallery] odds = [tuning.hallOdds, tuning.stairOdds, tuning.atriumOdds, tuning.studyOdds, tuning.loungeOdds, tuning.staffOdds];
    double chance = roll(face, KIND_SALT);
    double below = odds[0];
    size_t kind = 0;
    while (kind < odds.length && !(chance < below)) {
        kind += 1;
        if (kind < odds.length) {
            below += odds[kind];
        }
    }
    return cast(Kind) kind;
}

Kind kindIn(ulong face, ulong strongest, ref const Tuning tuning) {
    if (roll(face, REGION_SALT) < tuning.regionShare) {
        return kindOf(mixed(strongest, REGION_SALT), tuning);
    } else {
        return kindOf(face, tuning);
    }
}

bool isTall(Kind kind) {
    final switch (kind) {
        case Kind.hall:
        case Kind.atrium:
            return true;
        case Kind.stair:
        case Kind.studies:
        case Kind.lounge:
        case Kind.staff:
        case Kind.gallery:
            return false;
    }
}

Kind fitted(Kind kind, Turtle face, ref const Risen risen) {
    if (!isTall(kind)) {
        return kind;
    } else {
        Turtle[FACE_CORNERS] corners = cornersOf(face);
        uint index = 0;
        while (index < FACE_CORNERS && !probeTaken(corners[index], risen)) {
            index += 1;
        }
        if (index < FACE_CORNERS) {
            return Kind.gallery;
        } else {
            return kind;
        }
    }
}

Kind kindAt(Turtle face, ref const Risen risen, ref const Tuning tuning) {
    return fitted(kindIn(face.probeHash(SitePart.face), strongestNear(face), tuning), face, risen);
}

struct Judged {
    Kind kind;
    Material floor;
}

Judged judgedAt(Turtle face, ref const Library library) {
    ulong strongest = strongestNear(face);
    Kind kind = kindIn(face.probeHash(SitePart.face), strongest, library.tuning);
    if (kind == Kind.lounge) {
        return Judged(kind, library.materials.lounge);
    } else if (kind == Kind.staff) {
        return Judged(kind, library.materials.staffFloor);
    } else {
        return Judged(kind, floorOf(strongest, library.materials));
    }
}

enum Center : ubyte {
    bare,
    chandelier,
    garden,
}

Center centerOf(ulong face, ref const Tuning tuning) {
    double chance = roll(face, CENTER_SALT);
    if (chance < tuning.chandelierOdds) {
        return Center.chandelier;
    } else if (chance < tuning.chandelierOdds + tuning.gardenOdds) {
        return Center.garden;
    } else {
        return Center.bare;
    }
}

struct Beside {
    Material alongX;
    Material alongY;
}

void sill(ref const Quarter q, Along direction, Material own, Material other, int story, Material wood) {
    if (other != own && q.isBuilt()) {
        q.tower.paint(wood, line(direction, Span(0, q.tower.column().high), Span(BOTTOM, ROOF)), Rhythm(story, 0, 1));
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
    final switch (q.clearing) {
        case Clearing.built:
            q.tower.paint(material, boxOf(Span(0, far), Span(0, far), z), rhythm);
            break;
        case Clearing.stacks:
            Rows around = ringRows(Span(0, far), STACK_OUT, EVERYWHERE);
            q.tower.paintRows(material, around, z, rhythm);
            break;
        case Clearing.clear:
            if (z.low <= 0) {
                q.tower.paint(material, boxOf(Span(0, far), Span(0, far), Span(z.low, lowerOf(z.high, 0))), rhythm);
            }
            if (z.high > 0) {
                Span open = Span(higherOf(z.low, 1), z.high);
                q.tower.paint(material, boxOf(Span(HALF_WIDTH, far), Span(0, far), open), rhythm);
                q.tower.paint(material, boxOf(Span(0, HALF_WIDTH - 1), Span(HALF_WIDTH, far), open), rhythm);
            }
            break;
    }
}

void shelves(Turtle tower, Along direction, Span span, Span z, ref const Materials materials) {
    tower.paint(materials.frame, line(direction, span, z));
    foreach (along; span.low .. span.high + 1) {
        foreach (row; WALL_BOOKS) {
            tower.paint(bookOf(tower, materials), line(direction, at(along), z), row);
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
    tower.paint(materials.frame, boxOf(x, y, z), Rhythm(LIBRARY_STORY, 1, 3));
    tower.paint(bookOf(tower, materials), boxOf(x, y, z), Rhythm(LIBRARY_STORY, 2, 1));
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
    int below = floor - LIBRARY_STORY;
    foreach (step; 0 .. LIBRARY_STORY - 1) {
        int x = DESCENT_FROM + step;
        int top = floor - 1 - step;
        tower.paint(Material.none, boxOf(at(x), DESCENT_Y, Span(top + 1, top + ROOM_HEADROOM)));
        tower.paint(stair, boxOf(at(x), DESCENT_Y, Span(below + 1, top)));
    }
    int landing = DESCENT_FROM + LIBRARY_STORY - 1;
    tower.paint(Material.none, boxOf(at(landing), DESCENT_Y, Span(below + 1, below + ROOM_HEADROOM)));
}

void room(Turtle tower, ref const Room made, int story, ulong hash, ulong edgeX, ulong edgeY, ref const Library library) {
    int floor = BOTTOM + story * LIBRARY_STORY;
    Span inside = Span(floor + 1, floor + ROOM_HEADROOM);
    Span inner = at(ROOM_WALL);
    tower.paint(Material.none, boxOf(ROOM, ROOM, inside));
    if (made.floor != Material.none) {
        tower.paint(made.floor, boxOf(ROOM, ROOM, at(floor)));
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
        tower.paint(made.light, boxOf(at(ROOM_LAMP.x), at(ROOM_LAMP.y), at(floor + CEILING_AT)));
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
    Span below = Span(BOTTOM, BOTTOM + MAIN_STORY * LIBRARY_STORY - 1);
    stack(tower, Span(3, 7), BASEMENT_ROW, below, materials);
    foreach (row; PIPE_ROWS) {
        tower.paint(materials.pipe, boxOf(Span(1, far), at(row), below), Rhythm(LIBRARY_STORY, CEILING_AT - PIPE_BELOW_CEILING, 1));
    }
}

bool hasRooms(Kind kind, size_t index) {
    return kind == Kind.gallery || (kind == Kind.stair && index != 0);
}

ulong quarterHash(Turtle corner) {
    return corner.probeHash(SitePart.vertex) ^ corner.probeHash(SitePart.face);
}

void floors(ref const Quarter q, Kind kind, Material material, Beside beside, Turtle corner, ref const Library library) {
    const(Materials)* materials = &library.materials;
    Span whole = Span(BOTTOM, ROOF);
    int story = LIBRARY_STORY;
    if (kind == Kind.hall) {
        story = HALL_STORY;
    }
    Material ceiling = materials.ceiling;
    if (kind == Kind.staff) {
        ceiling = materials.staffCeiling;
    }
    spread(q, Material.none, Span(BOTTOM + 1, ROOF - 1), EVERY_HEIGHT);
    spread(q, material, whole, Rhythm(story, 0, 1));
    sill(q, Along.x, material, beside.alongX, story, materials.frame);
    sill(q, Along.y, material, beside.alongY, story, materials.frame);
    spread(q, ceiling, whole, Rhythm(story, story - 1, 1));
    q.tower.paint(materials.lamp, boxOf(at(LAMP.x), at(LAMP.y), whole), Rhythm(story, story - 1, 1));
    if (kind == Kind.hall) {
        q.tower.paint(materials.table, boxOf(TABLE_X, TABLE_Y, whole), Rhythm(HALL_STORY, 1, 1));
        ulong hash = quarterHash(corner);
        foreach (floor; 0 .. HALL_STORIES) {
            if (mixed(mixed(hash, BENCH_SALT), floor) % cast(ulong) library.tuning.stationLots < library.tuning.benchLots) {
                int level = BOTTOM + floor * HALL_STORY + 1;
                q.tower.paint(materials.bench, boxOf(at(TABLE_X.high), at(TABLE_Y.low), at(level)));
            }
        }
    }
}

void ring(Turtle tower, int reach, int z, Material arm, Material light) {
    int far = tower.column().high;
    Span across = Span(far - reach, far);
    Span rim = at(far - reach);
    Span middle = at(far);
    Span level = at(z);
    Span under = at(z - 1);
    tower.paint(arm, boxOf(rim, across, level));
    tower.paint(arm, boxOf(across, rim, level));
    tower.paint(arm, boxOf(across, middle, level));
    tower.paint(light, boxOf(rim, rim, under));
    tower.paint(light, boxOf(rim, middle, under));
    tower.paint(light, boxOf(middle, rim, under));
}

void hangCenter(Turtle tower, Center center, ref const Materials materials) {
    int far = tower.column().high;
    Span middle = at(far);
    int low = ROOF - CHAIN - 1;
    final switch (center) {
        case Center.bare:
            break;
        case Center.chandelier:
            tower.paint(materials.pipe, boxOf(middle, middle, Span(low, ROOF - 1)));
            ring(tower, RING_OUT, low, materials.pipe, materials.lamp);
            ring(tower, CROWN_OUT, ROOF - CROWN_UNDER, materials.pipe, materials.lamp);
            break;
        case Center.garden:
            tower.paint(materials.frame, boxOf(middle, middle, Span(low, ROOF - 1)));
            ring(tower, RING_OUT, low, materials.frame, materials.fruit);
            foreach (cell; far - RING_OUT + 1 .. far) {
                int length = 1 + cast(int) tower.pick(LONGEST_TRAIL);
                tower.paint(materials.trail, boxOf(at(far - RING_OUT), at(cell), Span(low - length, low - 1)));
                tower.paint(materials.trail, boxOf(at(cell), at(far - RING_OUT), Span(low - length, low - 1)));
            }
            break;
    }
}

void atrium(ref const Quarter q, Material material, size_t index, Center center, ref const Materials materials) {
    Span whole = Span(BOTTOM, ROOF);
    int far = q.tower.column().high;
    spread(q, Material.none, Span(BOTTOM + 1, ROOF - 1), EVERY_HEIGHT);
    spread(q, material, at(BOTTOM), EVERY_HEIGHT);
    spread(q, materials.ceiling, at(ROOF), EVERY_HEIGHT);
    q.tower.paint(materials.lamp, boxOf(at(LAMP.x), at(LAMP.y), at(ROOF)));
    q.tower.paint(materials.table, boxOf(Span(DESK, far), Span(DESK, far), at(BOTTOM + 1)));
    if (index == 0) {
        q.tower.paint(materials.catalog, boxOf(at(DESK), at(DESK), at(BOTTOM + 1)));
    }
    q.tower.paint(material, boxOf(Span(0, far), Span(0, BALCONY), whole), Rhythm(LIBRARY_STORY, 0, 1));
    q.tower.paint(material, boxOf(Span(0, BALCONY), Span(0, far), whole), Rhythm(LIBRARY_STORY, 0, 1));
    hangCenter(q.tower, center, materials);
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
    Rhythm walls = Rhythm(LIBRARY_STORY, 1, LIBRARY_STORY - 2);
    tower.paint(materials.partition, boxOf(at(PARTITION), Span(1, far), whole), walls);
    tower.paint(materials.partition, boxOf(Span(1, far), at(PARTITION), whole), walls);
    size_t closed = cast(size_t)(mixed(hash, STUDY_SALT) % STUDY_DOORS.length);
    bool looped = roll(hash, LOOP_SALT) < library.tuning.loopOdds;
    foreach (index, door; STUDY_DOORS) {
        if (looped || index != closed) {
            tower.paint(Material.none, boxOf(at(door.x), at(door.y), whole), Rhythm(LIBRARY_STORY, 1, STUDY_DOOR));
        }
    }
    foreach (carrel, desk; STUDY_DESKS) {
        tower.paint(materials.table, boxOf(Span(desk.x, desk.x + 1), at(desk.y), whole), Rhythm(LIBRARY_STORY, 1, 1));
        foreach (story; 0 .. STORIES) {
            Material station = stationOf(mixed(hash, STATION_SALT), story * STUDY_DESKS.length + carrel, library);
            if (station != Material.none) {
                int level = BOTTOM + story * LIBRARY_STORY + 1;
                tower.paint(station, boxOf(at(desk.x), at(desk.y), at(level)));
            }
        }
    }
    foreach (lamp; STUDY_LAMPS) {
        tower.paint(materials.lamp, boxOf(at(lamp.x), at(lamp.y), whole), Rhythm(LIBRARY_STORY, CEILING_AT, 1));
    }
}

void lounge(Turtle tower, ref const Materials materials) {
    Span whole = Span(BOTTOM, ROOF);
    foreach (row; LOUNGE_ROWS) {
        tower.paint(materials.frame, boxOf(LOUNGE_SHELF, at(row), whole), Rhythm(LIBRARY_STORY, 1, 1));
        tower.paint(bookOf(tower, materials), boxOf(LOUNGE_SHELF, at(row), whole), Rhythm(LIBRARY_STORY, 2, 1));
    }
    tower.paint(materials.table, boxOf(LOUNGE_TABLE_X, LOUNGE_TABLE_Y, whole), Rhythm(LIBRARY_STORY, 1, 1));
}

void staff(Turtle tower, ref const Materials materials) {
    Span whole = Span(BOTTOM, ROOF);
    tower.paint(materials.staffWall, boxOf(LOCKERS_X, at(LOCKERS_Y), whole), Rhythm(LIBRARY_STORY, 1, LIBRARY_STORY - 2));
    tower.paint(materials.locker, boxOf(LOCKERS_X, at(LOCKERS_Y), whole), Rhythm(LIBRARY_STORY, 1, LOCKER_HEIGHT));
    tower.paint(materials.table, boxOf(at(COUNTER_X), COUNTER_Y, whole), Rhythm(LIBRARY_STORY, 1, 1));
    tower.paint(materials.sink, boxOf(at(COUNTER_X), at(SINK_Y), whole), Rhythm(LIBRARY_STORY, 1, 1));
    tower.paint(materials.workbench, boxOf(at(COUNTER_X), at(COUNTER_Y.high), whole), Rhythm(LIBRARY_STORY, 1, 1));
}

void tread(Turtle tower, int x, Span y, int top, Material stair) {
    tower.paint(stair, boxOf(at(x), y, Span(top - 1, top)));
}

void stairwell(Turtle tower, Material stair) {
    Span low = Span(1, 3);
    Span high = Span(5, 7);
    foreach (flight; LOWEST_FLIGHT .. HIGHEST_FLIGHT + 1) {
        int level = flight * LIBRARY_STORY + 1;
        tower.paint(Material.none, boxOf(Span(3, 8), Span(1, 7), Span(level + LIBRARY_STORY - 2, level + LIBRARY_STORY - 1)));
        foreach (step; 0 .. 2) {
            tread(tower, 3 + step, low, level + step, stair);
        }
        tower.paint(stair, boxOf(Span(5, 8), Span(1, 7), Span(level + 1, level + 2)));
        foreach (step; 0 .. 3) {
            tread(tower, 4 - step, high, level + 3 + step, stair);
        }
    }
}

void quarter(Turtle corner, size_t index, Kind kind, Material material, Beside beside, ref const Risen risen, ref const Library library) {
    Quarter q = Quarter(upright(corner), clearingAt(corner, risen));
    if (kind == Kind.atrium) {
        atrium(q, material, index, centerOf(corner.probeHash(SitePart.face), library.tuning), library.materials);
    } else {
        floors(q, kind, material, beside, corner, library);
    }
    if (q.isBuilt()) {
        wall(q.tower, Along.x, corner.probeHash(SitePart.edge), library);
        wall(q.tower, Along.y, corner.right().probeHash(SitePart.edge), library);
        final switch (kind) {
            case Kind.stair:
                if (index == 0) {
                    stairwell(q.tower, library.materials.stair);
                }
                break;
            case Kind.studies:
                studies(q.tower, quarterHash(corner), library);
                break;
            case Kind.lounge:
                lounge(q.tower, library.materials);
                break;
            case Kind.staff:
                staff(q.tower, library.materials);
                break;
            case Kind.gallery:
                galleryShelves(q.tower, library.materials);
                break;
            case Kind.hall:
            case Kind.atrium:
                break;
        }
        if (hasRooms(kind, index)) {
            basement(q.tower, library.materials);
            divide(q.tower, corner, library);
        }
    }
}

void galleryShelves(Turtle tower, ref const Materials materials) {
    Span stories = Span(BOTTOM + 1, ROOF - 1);
    stack(tower, Span(3, 7), Span(CLEAR, CLEAR + 1), stories, materials);
    if (tower.pick(2) == 0) {
        stack(tower, Span(3, 7), Span(CLEAR + 3, CLEAR + 4), stories, materials);
    }
}

void threads(ref const Turtle[FACE_CORNERS] corners, ref const Risen risen, Material thread) {
    foreach (index; 0 .. FACE_CORNERS) {
        if (corners[index].probeRising() == STACKS_TAG) {
            Turtle before = corners[(index + FACE_CORNERS - 1) % FACE_CORNERS];
            Turtle after = corners[(index + 1) % FACE_CORNERS];
            if (before.probeRising() != STACKS_TAG && !probeTaken(before, risen)) {
                Turtle tower = upright(before);
                int far = tower.column().high;
                tower.paint(thread, boxOf(at(far), Span(0, far), at(0)));
            }
            if (after.probeRising() != STACKS_TAG && !probeTaken(after, risen)) {
                Turtle tower = upright(after);
                int far = tower.column().high;
                tower.paint(thread, boxOf(Span(0, far), at(far), at(0)));
            }
        }
    }
}

void tile(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    const(Library)* library = libraryIn(data);
    Turtle face = Turtle(api, site);
    Judged own = judgedAt(face, *library);
    own.kind = fitted(own.kind, face, *risen);
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    Material[FACE_CORNERS] over;
    foreach (index, corner; corners) {
        over[index] = judgedAt(corner.left(), *library).floor;
    }
    foreach (index, corner; corners) {
        Beside beside = Beside(over[index], over[(index + FACE_CORNERS - 1) % FACE_CORNERS]);
        quarter(corner, index, own.kind, own.floor, beside, *risen, *library);
    }
    if (own.kind != Kind.atrium) {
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
    tower.paintRows(floor, ring, z, Rhythm(LIBRARY_STORY, 0, 1));
    tower.paintRows(materials.well, well, z, Rhythm(LIBRARY_STORY, 0, 1));
    tower.paintRows(materials.ceiling, ring, z, Rhythm(LIBRARY_STORY, CEILING_AT, 1));
    immutable int[2] sides = [-LAMP_SPOT, LAMP_SPOT - 1];
    foreach (x; sides) {
        foreach (y; sides) {
            tower.paint(materials.lamp, boxOf(at(x), at(y), z), Rhythm(LIBRARY_STORY, CEILING_AT, 1));
        }
    }
}

void shelving(Turtle tower, Span z, ref const Materials materials) {
    Rows wall = ringRows(tower.column(), SHELF, RIM);
    tower.paintRows(materials.frame, wall, z);
    foreach (row; wall.slice()) {
        tower.paint(bookOf(tower, materials), boxOf(row.x, at(row.y), z), Rhythm(LIBRARY_STORY, 2, 2));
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
    tower.paint(material, boxOf(at(x), at(y), at(z)));
}

void mouthSigns(Turtle tower, ref const Materials materials) {
    foreach (post; MOUTH_POSTS) {
        block(tower, materials.frame, post.x, post.y, SIGN_HEIGHT - 1);
        block(tower, materials.notice, post.x, post.y, SIGN_HEIGHT);
    }
}

void roomShell(Turtle tower, ref const Materials materials) {
    Rows inside = ringRows(tower.column(), 0, SHELF);
    Rows roof = ringRows(tower.column(), 0, RIM);
    tower.paintRows(Material.none, inside, Span(1, ROOM_ROOF - 1));
    shelving(tower, Span(1, ROOM_ROOF - 1), materials);
    tower.paintRows(materials.ceiling, roof, at(ROOM_ROOF));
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
        tower.paint(materials.thread, boxOf(at(x), EXHIBIT_WALK_Y, at(0)));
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
    tower.paintRows(floor, ground, at(0));
    tower.paint(materials.desk, boxOf(DESK_SPAN, DESK_SPAN, at(1)));
    tower.paint(materials.plate, boxOf(at(PLATE_X), DESK_SPAN, at(2)));
    tower.paint(materials.frame, boxOf(at(PLATE_X), DESK_SPAN, at(1)));
    tower.paint(materials.editor, boxOf(at(EDITOR_X), DESK_SPAN, at(1)));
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

RoomTag hallOf(const(Api)* api, Site corner, const(Risen)* risen, Spot at, const(void)* state, void* memo) {
    const(Library)* library = &stateOf!Library(state);
    Turtle quarter = Turtle(api, corner);
    if (at.z < BOTTOM || !(at.z < ROOF + 1) || quarter.probeRising() == STACKS_TAG) {
        return RoomTag.init;
    } else {
        final switch (kindAt(quarter, *risen, library.tuning)) {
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

RoomTag roomOf(const(Api)* api, Site segment, const(Risen)* risen, Spot at, const(void)* state, void* memo) {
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
        stories(tower, STACK_OUT, Span(slab.low - bottom, slab.high - bottom), floor, materials);
    }
    int lastTread = TURN_TREADS - 1;
    if (segment == 0) {
        lastTread = TOP_TREAD;
        Rows cap = ringRows(tower.column(), 0, WELL);
        tower.paintRows(materials.ceiling, cap, at(ROOF));
    }
    if (bottom == ends.landing) {
        roomShell(tower, materials);
    }
    stairDown(tower, lastTread, materials.stair);
    if (bottom == ends.landing) {
        copyRoom(tower, floor, materials);
    }
    if (segment == 0 && ends.landing != int.min) {
        mouthSigns(tower, materials);
    }
}

void route(Turtle tower, int floors) {
    int length = tower.edgeCells();
    void stopOn(FlightStop at) {
        int segment = floorDiv(at.height, length);
        tower.forward(segment).stop(at.x, at.y, at.height - segment * length);
    }
    eachFlightStop!stopOn(0, -floors);
}

void libraryGround(const(Declare)* declare, double odds, const(Library)* library) {
    GroundKind kind = {tag: LIBRARY_TAG, form: HorosphereForm.solid, odds: odds, tile: &tile, data: &library, size: library.sizeof};
    declare.horosphere(declare, &kind);
    declare.look(declare, LIBRARY_TAG, LOOK);
    declare.tileReach(declare, LIBRARY_TAG, ROOF + 1, -BOTTOM);
}

Turtle openStacks(const(Declare)* declare, Site site, double odds, const(Library)* library) {
    GroundKind stacks = {tag: STACKS_TAG, form: HorosphereForm.sunken, odds: odds, tile: &shaft, data: &library, size: library.sizeof, under: LIBRARY_TAG};
    declare.horosphere(declare, &stacks);
    declare.openHorosphere(declare, site, STACKS_TAG, 2);
    return Turtle(&declare.api, declare.columnSite(declare, site));
}

void world(const(Declare)* declare, Site site, const(void)* data) {
    const(Library)* library = enteredLibrary(data);
    libraryGround(declare, library.tuning.riseOdds, library);
    declare.rooted(declare, LIBRARY_TAG);
    Turtle tower = openStacks(declare, site, library.tuning.shaftOdds, library);
    route(tower, ROUTE_EDGES * tower.edgeCells() / LIBRARY_STORY);
    tower.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}

void copyRoomScene(const(Declare)* declare, Site site, const(void)* data) {
    const(Library)* library = enteredLibrary(data);
    libraryGround(declare, 0, library);
    declare.rooted(declare, LIBRARY_TAG);
    declare.crust(declare, KindTag.init, Thickness.thick, SCENE_CRUST);
    Turtle tower = openStacks(declare, site, 0, library);
    declare.crust(declare, STACKS_TAG, Thickness.thick, SCENE_CRUST);
    int length = tower.edgeCells();
    int landing = endsOf(Turtle(&declare.api, site), length, library.tuning).landing;
    route(tower, -landing / LIBRARY_STORY);
    int segment = floorDiv(landing, length);
    tower.forward(segment).stop(SCENE_ROUTE_END.x, SCENE_ROUTE_END.y, SCENE_ROUTE_END.z);
    tower.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}

enum uint RIG_EDGES = 2;

void risenLibrary(const(Declare)* declare, Site site, const(void)* data) {
    const(Library)* library = enteredLibrary(data);
    Connection rig = Connection.forced(Style.paired, Routing.roundTrip, &library.connector);
    libraryGround(declare, 0, library);
    declare.foot(declare, LIBRARY_TAG, &footTile, &rig, Connection.sizeof, 0);
    declare.openHorosphere(declare, site, LIBRARY_TAG, RIG_EDGES);
}

void stackedLibraries(const(Declare)* declare, Site site, const(void)* data) {
    risenLibrary(declare, site, data);
    declare.rooted(declare, LIBRARY_TAG);
}
