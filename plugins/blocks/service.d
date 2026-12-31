module plugins.blocks.service;

import base.flags : Flags;
import common.material : Material;
import common.worldgen.site : SitePart, Span, Spot;
import common.worldgen.tags : RoomTag, roomTag;
import plugins.blocks.blocks : Materials, Root, districtAt;
import plugins.blocks.subway : Arm, BED, Below, Stop, armsOf, belowOf, isBesideLine, isClosedCorner, stopOf, subwayRoomAt;
import plugins.turtle.patch : Patch, patchOf;
import plugins.turtle.turtle : CORNER_WAYS, Depth, Drawing, FACE_CORNERS, FULL_TURN, Found, HALF_TURN, QUARTER_TURN, Turtle, UPRIGHT_ELEVATION, WELL_SLACK, aroundCorner, at, between, boxOf, cornersOf, isOnPlane, isWithin, mixed, roll, upright, upwardFrom, wholeDepthOf;

struct MaintenanceWay {
}

struct BreakRoom {
}

struct CrystalHollow {
}

enum ulong DOOR_SALT = 0x444F_4F52;
enum ulong WAY_SALT = 0x5741_5953;
enum ulong ROOM_SALT = 0x524F_4F4D;
enum ulong BREACH_SALT = 0x4252_4541;
enum ulong HOLLOW_SALT = 0x484F_4C4C;
enum ulong CRYSTAL_SALT = 0x4352_5953;
enum ulong SPEAR_SALT = 0x5350_4541;
enum RoomTag SERVICE_AREA = roomTag!MaintenanceWay;
enum RoomTag BREAK_ROOM_AREA = roomTag!BreakRoom;
enum RoomTag HOLLOW_AREA = roomTag!CrystalHollow;
enum int ROOM_WALL = 6;
enum Span ROOM_INSIDE = Span(0, ROOM_WALL - 1);
enum Span ROOM_WHOLE = Span(0, ROOM_WALL);
enum Span ROOM_OPEN = Span(BED + 1, BED + 5);
enum int ROOM_CEILING = BED + 6;
enum int STOOD = BED + 1;
enum int BUNK_APART = 3;
enum Span CORNER = Span(3, ROOM_INSIDE.high);
enum Span DOOR_ALONG = Span(1, 2);
enum Span DOOR_OPEN = Span(BED + 1, BED + 3);
enum Span DOOR_DEEP = Span(ROOM_WALL, 8);
enum Span WAY_LINED = Span(0, 2);
enum Span WAY_CLEAR = Span(0, 1);
enum Span WAY_OPEN = Span(BED + 1, BED + 4);
enum int WAY_LAMP = 9;
enum int HOLLOW_MIDDLE = -31;
enum double HOLLOW_WIDE = 9;
enum double HOLLOW_TALL = 7;
enum double HOLLOW_ROUGH = 0.35;
enum int HOLLOW_LEVELS = 5;
enum Span HOLLOW_HEIGHTS = Span(HOLLOW_MIDDLE - 9, HOLLOW_MIDDLE + 9);
enum int HOLLOW_LAYERS = HOLLOW_HEIGHTS.high - HOLLOW_HEIGHTS.low + 1;
enum int MOST_ACROSS = 16;
enum double VEIN_ABOVE = 0.3;
enum double SPARK_ODDS = 0.06;
enum uint SPEARS = 7;
enum double LEAST_SPEAR = 3;
enum double MOST_SPEAR = 6;
enum double SPEAR_GIRTH = 1.2;
enum double SPEAR_TIP = 0.5;
enum double SPEAR_LEAN = 25;
enum int REACH_BELOW = 1 - HOLLOW_HEIGHTS.low;

enum Service : ubyte {
    none,
    stores,
    signals,
    workshop,
    bunks,
    breakRoom,
    breach,
}

immutable Service[3] BY_THE_TRACK = [Service.stores, Service.signals, Service.workshop];
immutable Service[6] FARTHER_IN = [Service.breakRoom, Service.breakRoom, Service.breakRoom, Service.bunks, Service.workshop, Service.stores];

enum Side : ubyte {
    ahead,
    behind,
}

struct Served {
    Service room;
    Flags!Side doors;
    Flags!Side ways;
}

bool isTracked(ref const Turtle[FACE_CORNERS] corners, uint edge, ref const Root root) {
    return isBesideLine(corners[(edge + 1) % FACE_CORNERS], root.tuning) || isBesideLine(corners[(edge + FACE_CORNERS - 1) % FACE_CORNERS], root.tuning);
}

bool isTrackedAhead(Turtle corner, ref const Root root) {
    Turtle[FACE_CORNERS] corners = cornersOf(corner);
    return isTracked(corners, 0, root);
}

bool hasHall(Turtle face, ref const Root root) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    uint lines = 0;
    foreach (corner; corners) {
        if (isBesideLine(corner, root.tuning)) {
            lines += 1;
        }
    }
    return lines > 0 && stopOf(corners[0], *districtAt(corners[0], root.blocks.zoning), root.tuning) == Stop.station;
}

bool isRoomUnder(Turtle vertex, ref const Root root) {
    if (isClosedCorner(vertex, root)) {
        return false;
    } else {
        Turtle[CORNER_WAYS] quarters = aroundCorner(vertex);
        size_t index = 0;
        while (index < CORNER_WAYS && !hasHall(quarters[index], root)) {
            index += 1;
        }
        return index == CORNER_WAYS;
    }
}

bool hasTrackBeside(Turtle vertex, ref const Root root) {
    Turtle[CORNER_WAYS] quarters = aroundCorner(vertex);
    size_t index = 0;
    while (index < CORNER_WAYS && !isTrackedAhead(quarters[index], root)) {
        index += 1;
    }
    return index < CORNER_WAYS;
}

bool isDoored(Turtle vertex, ref const Root root) {
    return roll(vertex.probeHash(SitePart.vertex), DOOR_SALT) < root.tuning.serviceDoorOdds && hasTrackBeside(vertex, root) && isRoomUnder(vertex, root);
}

bool isWayAlong(Turtle corner, ref const Root root) {
    if (!(roll(corner.probeHash(SitePart.edge), WAY_SALT) < root.tuning.serviceWayOdds)) {
        return false;
    } else {
        Turtle[FACE_CORNERS] corners = cornersOf(corner);
        if (isTracked(corners, 0, root)) {
            return false;
        } else {
            return isDoored(corners[0], root) && isRoomUnder(corners[1], root) || isDoored(corners[1], root) && isRoomUnder(corners[0], root);
        }
    }
}

bool hasWay(Turtle vertex, ref const Root root) {
    Turtle[CORNER_WAYS] quarters = aroundCorner(vertex);
    size_t index = 0;
    while (index < CORNER_WAYS && !isWayAlong(quarters[index], root)) {
        index += 1;
    }
    return index < CORNER_WAYS;
}

Service serviceAt(Turtle vertex, ref const Root root) {
    ulong hash = vertex.probeHash(SitePart.vertex);
    if (isDoored(vertex, root)) {
        return BY_THE_TRACK[mixed(hash, ROOM_SALT) % BY_THE_TRACK.length];
    } else if (!hasWay(vertex, root)) {
        return Service.none;
    } else if (roll(hash, BREACH_SALT) < root.tuning.breachOdds) {
        return Service.breach;
    } else {
        return FARTHER_IN[mixed(hash, ROOM_SALT) % FARTHER_IN.length];
    }
}

Served servedIn(Turtle corner, ref const Root root) {
    Served made;
    made.room = serviceAt(corner, root);
    if (made.room != Service.none) {
        Turtle[FACE_CORNERS] corners = cornersOf(corner);
        if (isDoored(corner, root)) {
            if (isTracked(corners, 0, root)) {
                made.doors.set(Side.ahead);
            }
            if (isTracked(corners, FACE_CORNERS - 1, root)) {
                made.doors.set(Side.behind);
            }
        }
        if (isWayAlong(corner, root)) {
            made.ways.set(Side.ahead);
        }
        if (isWayAlong(corner.right(), root)) {
            made.ways.set(Side.behind);
        }
    }
    return made;
}

uint rankOf(Turtle corner) {
    ulong own = corner.probeHash(SitePart.face);
    uint rank = 0;
    foreach (quarter; aroundCorner(corner)[1 .. $]) {
        if (quarter.probeHash(SitePart.face) < own) {
            rank += 1;
        }
    }
    return rank;
}

void doorway(ref const Arm arm, ref const Materials materials) {
    arm.paint(materials.tunnel, Span(DOOR_DEEP.low, DOOR_DEEP.high - 1), Span(DOOR_ALONG.low - 1, DOOR_ALONG.high + 1), Span(BED, DOOR_OPEN.high + 1));
    arm.paint(Material.none, DOOR_DEEP, DOOR_ALONG, DOOR_OPEN);
}

void walkway(ref const Arm arm, ulong hash, ref const Materials materials) {
    Span onward = Span(ROOM_WALL, arm.tower.column().high);
    arm.paint(materials.tunnel, onward, WAY_LINED, Span(BED, WAY_OPEN.high + 1));
    arm.paint(Material.none, onward, WAY_CLEAR, WAY_OPEN);
    arm.paint(materials.pipe, onward, at(WAY_CLEAR.high), at(WAY_OPEN.high));
    if (hash % CORNER_WAYS == 0) {
        arm.paint(materials.boreLight, at(WAY_LAMP), at(0), at(WAY_OPEN.high + 1));
    }
}

void lockerAt(Turtle tower, ref const Materials materials) {
    tower.paint(materials.locker, boxOf(at(ROOM_INSIDE.high), at(ROOM_INSIDE.high), at(STOOD)));
}

void furnishBreakRoom(Turtle tower, uint rank, ref const Materials materials) {
    tower.paint(materials.bench, boxOf(at(0), at(0), at(STOOD)));
    tower.paint(materials.trunk, boxOf(at(2), at(0), at(STOOD)));
    if (rank == 0) {
        lockerAt(tower, materials);
        tower.paint(materials.locker, boxOf(at(ROOM_INSIDE.high - 1), at(ROOM_INSIDE.high), at(STOOD)));
    } else if (rank == 1) {
        tower.paint(materials.stove, boxOf(at(ROOM_INSIDE.high), at(ROOM_INSIDE.high), at(STOOD)));
        tower.paint(materials.pipe, boxOf(at(ROOM_INSIDE.high), at(ROOM_INSIDE.high), Span(STOOD + 1, ROOM_OPEN.high)));
    } else if (rank == 2) {
        tower.paint(materials.basin, boxOf(CORNER, at(ROOM_INSIDE.high), at(STOOD)));
        tower.paint(materials.water, boxOf(at(CORNER.low + 1), at(ROOM_INSIDE.high), at(STOOD)));
    } else {
        tower.paint(materials.pamphlet, boxOf(at(0), at(0), at(STOOD + 1)));
        tower.paint(materials.bench, boxOf(at(ROOM_INSIDE.high), CORNER, at(STOOD)));
    }
}

void furnishBunks(Turtle tower, uint rank, ref const Materials materials) {
    if (rank == 0) {
        lockerAt(tower, materials);
    } else {
        foreach (level; [STOOD, STOOD + BUNK_APART]) {
            tower.paint(materials.bench, boxOf(at(ROOM_INSIDE.high), CORNER, at(level)));
            tower.paint(materials.bedding, boxOf(at(ROOM_INSIDE.high), CORNER, at(level + 1)));
        }
    }
}

void furnishWorkshop(Turtle tower, uint rank, ref const Materials materials) {
    if (rank == 0) {
        lockerAt(tower, materials);
    } else if (rank == 1) {
        tower.paint(materials.workbench, boxOf(at(ROOM_INSIDE.high), at(ROOM_INSIDE.high), at(STOOD)));
        tower.paint(materials.bench, boxOf(at(ROOM_INSIDE.high), Span(CORNER.low, CORNER.high - 1), at(STOOD)));
    } else if (rank == 2) {
        tower.paint(materials.anvil, boxOf(at(CORNER.low + 1), at(CORNER.low + 1), at(STOOD)));
    } else {
        tower.paint(materials.pipe, boxOf(at(ROOM_INSIDE.high), CORNER, at(STOOD)));
        tower.paint(materials.frame, boxOf(at(ROOM_INSIDE.high), CORNER, at(STOOD + 1)));
    }
}

void furnishStores(Turtle tower, uint rank, ref const Materials materials) {
    if (rank == 0) {
        lockerAt(tower, materials);
    } else if (rank == 1) {
        tower.paint(materials.ballast, boxOf(CORNER, Span(CORNER.low + 1, CORNER.high), at(STOOD)));
        tower.paint(materials.ballast, boxOf(Span(CORNER.low + 1, CORNER.high), at(CORNER.high), at(STOOD + 1)));
    } else if (rank == 2) {
        tower.paint(materials.bench, boxOf(CORNER, at(ROOM_INSIDE.high), Span(STOOD, STOOD + 1)));
    } else {
        tower.paint(materials.rail, boxOf(at(ROOM_INSIDE.high), CORNER, Span(STOOD, STOOD + 1)));
    }
}

void furnishSignals(Turtle tower, uint rank, ref const Materials materials) {
    int wall = ROOM_INSIDE.high;
    if (rank == 0) {
        tower.paint(materials.lever, boxOf(at(wall), at(CORNER.low), at(STOOD + 1)));
        tower.paint(materials.wire, boxOf(at(wall), Span(CORNER.low + 1, wall - 1), at(STOOD + 1)));
        tower.paint(materials.signalLamp, boxOf(at(wall), at(wall), at(STOOD + 1)));
        tower.paint(materials.frame, boxOf(at(wall), CORNER, at(STOOD)));
    } else if (rank == 1) {
        lockerAt(tower, materials);
    } else {
        tower.paint(materials.frame, boxOf(at(wall), CORNER, at(STOOD)));
        tower.paint(materials.go, boxOf(at(wall), at(CORNER.low), at(STOOD + 1)));
        tower.paint(materials.stop, boxOf(at(wall), at(wall), at(STOOD + 1)));
    }
}

double hollowAt(ref const Patch[HOLLOW_LEVELS] rough, int x, int y, int z, int cells) {
    double across = ((x + 0.5) * (x + 0.5) + (y + 0.5) * (y + 0.5)) / (HOLLOW_WIDE * HOLLOW_WIDE);
    double up = (z + 0.5 - HOLLOW_MIDDLE) / HOLLOW_TALL;
    double level = (z - HOLLOW_HEIGHTS.low) * (HOLLOW_LEVELS - 1.0) / HOLLOW_LAYERS;
    int below = cast(int) level;
    double low = rough[below].atCell(x + 0.5, y + 0.5, cells);
    double high = rough[below + 1].atCell(x + 0.5, y + 0.5, cells);
    return across + up * up + HOLLOW_ROUGH * (low + (high - low) * (level - below));
}

struct Hollow {
    bool[MOST_ACROSS][MOST_ACROSS][HOLLOW_LAYERS] open;
    int cells;

    bool isOpen(int x, int y, int layer) const {
        if (x >= cells || y >= cells || layer < 0 || layer >= HOLLOW_LAYERS) {
            return false;
        } else {
            return open[layer][y][x];
        }
    }

    bool isLining(int x, int y, int layer) const {
        int left = x;
        int near = y;
        if (x > 0) {
            left = x - 1;
        }
        if (y > 0) {
            near = y - 1;
        }
        return !isOpen(x, y, layer) && (isOpen(x + 1, y, layer) || isOpen(left, y, layer) || isOpen(x, y + 1, layer) || isOpen(x, near, layer) || isOpen(x, y, layer - 1) || isOpen(x, y, layer + 1));
    }
}

void hollow(ref const Turtle[FACE_CORNERS] corners, uint index, uint rank, ref const Materials materials) {
    Turtle corner = corners[index];
    Turtle tower = upright(corner);
    ulong vertex = corner.probeHash(SitePart.vertex);
    ulong own = mixed(vertex, corner.probeHash(SitePart.face));
    Material main = materials.crystals.slice()[mixed(vertex, CRYSTAL_SALT) % materials.crystals.count];
    Patch[HOLLOW_LEVELS] rough;
    foreach (level; 0 .. HOLLOW_LEVELS) {
        rough[level] = patchOf(corners, index, HOLLOW_SALT + level);
    }
    Patch veins = patchOf(corners, index, CRYSTAL_SALT);
    Hollow made;
    made.cells = tower.column().high + 1;
    foreach (layer; 0 .. HOLLOW_LAYERS) {
        foreach (y; 0 .. made.cells) {
            foreach (x; 0 .. made.cells) {
                made.open[layer][y][x] = hollowAt(rough, x, y, HOLLOW_HEIGHTS.low + layer, made.cells) < 1;
            }
        }
    }
    foreach (layer; 0 .. HOLLOW_LAYERS) {
        int z = HOLLOW_HEIGHTS.low + layer;
        foreach (y; 0 .. made.cells) {
            foreach (x; 0 .. made.cells) {
                if (made.isOpen(x, y, layer)) {
                    tower.paint(Material.none, boxOf(at(x), at(y), at(z)));
                } else if (made.isLining(x, y, layer)) {
                    if (roll(mixed(own, (layer * MOST_ACROSS + y) * MOST_ACROSS + x), CRYSTAL_SALT) < SPARK_ODDS) {
                        tower.paint(materials.crystals.slice()[mixed(own, layer + x * y) % materials.crystals.count], boxOf(at(x), at(y), at(z)));
                    } else if (veins.atCell(x + 0.5, y + 0.5, made.cells) + rough[layer * (HOLLOW_LEVELS - 1) / HOLLOW_LAYERS].atCell(y + 0.5, x + 0.5, made.cells) > VEIN_ABOVE) {
                        tower.paint(main, boxOf(at(x), at(y), at(z)));
                    }
                }
            }
        }
    }
    int floor = 0;
    while (!made.isOpen(0, 0, floor)) {
        floor += 1;
    }
    tower.paint(Material.none, boxOf(Span(0, 1), Span(0, 1), Span(HOLLOW_MIDDLE, STOOD + 1)));
    tower.paint(materials.ladder, boxOf(at(0), at(0), Span(HOLLOW_HEIGHTS.low + floor, STOOD + 1)));
    if (rank == 0) {
        spears(corner, vertex, materials);
    }
}

void spears(Turtle corner, ulong vertex, ref const Materials materials) {
    Drawing middle = corner.openPen().turn(0, -QUARTER_TURN).forward(-HOLLOW_MIDDLE);
    foreach (spear; 0 .. SPEARS) {
        ulong own = mixed(vertex, SPEAR_SALT + spear);
        double around = FULL_TURN * spear / SPEARS + between(own, 1, -SPEAR_LEAN, SPEAR_LEAN);
        Drawing root = middle.roll(around).turn(0, QUARTER_TURN + between(own, 2, -SPEAR_LEAN, SPEAR_LEAN)).forward(HOLLOW_WIDE);
        Drawing inward = root.turn(HALF_TURN + between(own, 3, -SPEAR_LEAN, SPEAR_LEAN), between(own, 4, -SPEAR_LEAN, SPEAR_LEAN));
        inward.limbBuilt(materials.crystals.slice()[mixed(own, CRYSTAL_SALT) % materials.crystals.count], between(own, 5, LEAST_SPEAR, MOST_SPEAR), SPEAR_GIRTH, SPEAR_TIP);
    }
}

void room(ref const Turtle[FACE_CORNERS] corners, uint index, Service kind, ref const Materials materials) {
    Turtle corner = corners[index];
    Turtle tower = upright(corner);
    uint rank = rankOf(corner);
    tower.paint(materials.tunnel, boxOf(ROOM_WHOLE, ROOM_WHOLE, Span(BED, ROOM_CEILING)));
    tower.paint(Material.none, boxOf(ROOM_INSIDE, ROOM_INSIDE, ROOM_OPEN));
    final switch (kind) {
        case Service.none:
            break;
        case Service.stores:
            furnishStores(tower, rank, materials);
            break;
        case Service.signals:
            furnishSignals(tower, rank, materials);
            break;
        case Service.workshop:
            furnishWorkshop(tower, rank, materials);
            break;
        case Service.bunks:
            furnishBunks(tower, rank, materials);
            break;
        case Service.breakRoom:
            tower.paint(materials.platform, boxOf(ROOM_INSIDE, ROOM_INSIDE, at(BED)));
            furnishBreakRoom(tower, rank, materials);
            break;
        case Service.breach:
            tower.paint(materials.rubble, boxOf(Span(2, 3), Span(0, 1 + rank), at(BED)));
            tower.paint(materials.rubble, boxOf(at(CORNER.high), Span(CORNER.high - rank % 2, CORNER.high), at(STOOD)));
            break;
    }
    if (kind != Service.breach) {
        tower.paint(materials.tunnelLight, boxOf(at(0), at(0), at(ROOM_CEILING)));
    } else {
        hollow(corners, index, rank, materials);
    }
}

void service(ref const Turtle[FACE_CORNERS] corners, uint index, ref const Below below, ref const Root root) {
    Turtle corner = corners[index];
    Served served = servedIn(corner, root);
    if (served.room != Service.none) {
        Arm[2] arms = armsOf(corners, index, below);
        room(corners, index, served.room, root.materials);
        foreach (side, ref arm; arms) {
            if (served.doors.has(cast(Side) side)) {
                doorway(arm, root.materials);
            }
        }
        foreach (side, ref arm; arms) {
            if (served.ways.has(cast(Side) side)) {
                walkway(arm, arm.hash, root.materials);
            }
        }
    }
}

RoomTag serviceRoomIn(Turtle corner, ref const Root root) {
    Turtle tower = upright(corner);
    Spot here = tower.probeSpot();
    Span quarter = Span(0, tower.column().high);
    if (!isWithin(here.x, quarter) || !isWithin(here.y, quarter) || !isWithin(here.z, ROOM_OPEN)) {
        return RoomTag.init;
    } else {
        Served served = servedIn(corner, root);
        bool roomed = isWithin(here.x, ROOM_INSIDE) && isWithin(here.y, ROOM_INSIDE);
        bool walked = served.ways.has(Side.ahead) && isWithin(here.y, WAY_CLEAR) || served.ways.has(Side.behind) && isWithin(here.x, WAY_CLEAR);
        if (served.room == Service.none) {
            return RoomTag.init;
        } else if (roomed && served.room == Service.breakRoom) {
            return BREAK_ROOM_AREA;
        } else if (roomed || walked) {
            return SERVICE_AREA;
        } else {
            return RoomTag.init;
        }
    }
}

RoomTag belowRoomAt(Turtle vertex, ref const Root root) {
    RoomTag found = subwayRoomAt(vertex, root);
    if (isOnPlane(vertex)) {
        Turtle corner = upwardFrom(vertex).pitchDown();
        uint index = 0;
        while (index < CORNER_WAYS && !found.exists) {
            found = serviceRoomIn(corner, root);
            corner = corner.right();
            index += 1;
        }
        return found;
    } else {
        return hollowRoomAt(vertex, root);
    }
}

RoomTag hollowRoomAt(Turtle vertex, ref const Root root) {
    int edge = vertex.edgeCells();
    Depth depth = wholeDepthOf(vertex.openPen().height(), edge, WELL_SLACK * edge);
    if (depth.found == Found.none || depth.edges < 1 || depth.edges * edge + HOLLOW_HEIGHTS.low > edge) {
        return RoomTag.init;
    } else {
        Turtle up = upwardFrom(vertex);
        Spot here = up.probeSpot();
        double away = here.x * here.x + here.y * here.y;
        if (up.openPen().rise() > UPRIGHT_ELEVATION && isWithin(here.z - depth.edges * edge, HOLLOW_HEIGHTS) && away < HOLLOW_WIDE * HOLLOW_WIDE && serviceAt(up.forward(depth.edges).pitchDown(), root) == Service.breach) {
            return HOLLOW_AREA;
        } else {
            return RoomTag.init;
        }
    }
}
