module plugins.blocks.subway;

import common.material : Material;
import common.worldgen.site : Box, SitePart, Span, Spot;
import common.worldgen.tags : RoomTag, roomTag;
import plugins.blocks.blocks : District, Materials, Root, StationPalette, Streets, Tuning, districtAt, inward, isOnRiver;
import plugins.buildings.building : Shop;
import plugins.turtle.turtle : Along, CORNER_WAYS, Cell, FACE_CORNERS, Flight, PORT, Tread, Turtle, WELL_TREADS, Winding, at, boxOf, cornersOf, flightAt, floorMod, higherOf, isOnPlane, isWithin, mixed, probeTaken, roll, upright, upwardFrom, wellTreadAt;

struct SubwayTunnel {
}

struct SubwayStation {
}

struct Arcade {
}

struct PumpRoom {
}

enum ulong LINE_SALT = 0x4C494E45;
enum ulong STATION_SALT = 0x53544154;
enum ulong USE_SALT = 0x55534553;
enum ulong ENTRANCE_SALT = 0x454E5452;
enum ulong PALETTE_SALT = 0x50414C54;
enum ulong ABANDONED_SALT = 0x41424E44;
enum ulong SIGNAL_SALT = 0x5349474E;
enum ulong NICHE_SALT = 0x4E494348;
enum ulong GRAFFITI_SALT = 0x47524146;
enum ulong FLOOD_SALT = 0x464C4F4F;
enum ulong TABLET_SALT = 0x5441424C;
enum ulong RUBBLE_SALT = 0x5255424C;
enum ulong STALL_SALT = 0x5354414C;
enum RoomTag SUBWAY_AREA = roomTag!SubwayTunnel;
enum RoomTag STATION_AREA = roomTag!SubwayStation;
enum RoomTag ARCADE_AREA = roomTag!Arcade;
enum RoomTag PLANT_AREA = roomTag!PumpRoom;
enum int BED = -13;
enum int DEEPEST_DOOR = -16;
enum int PLATFORM = -10;
enum int LOFT = -5;
enum int UNDER_STREET = -2;
enum int BORE_TOP = BED + 6;
enum Span BORE_OPEN = Span(BED + 1, BORE_TOP);
enum Span BORE_WHOLE = Span(BED, BORE_TOP + 1);
enum Span HALL_OPEN = Span(BED + 1, LOFT - 1);
enum Span HALL_WHOLE = Span(BED, LOFT - 1);
enum Span LOFT_OPEN = Span(LOFT + 1, UNDER_STREET);
enum Span LOFT_WHOLE = Span(LOFT, UNDER_STREET);
enum int BORE_HALF = 3;
enum int TRACK_HALF = 2;
enum int RAIL_OUT = 1;
enum Span NICHE_ALONG = Span(3, 4);
enum int NICHE_DEPTH = 2;
enum int NICHE_HEIGHT = 3;
enum int SIGNAL_ALONG = 2;
enum int SIGNAL_RISE = 3;
enum double STOP_SHARE = 0.5;
enum Span MARKED_ALONG = Span(5, 8);
enum int GRAFFITI_LENGTH = 3;
enum Span FLOODED_ALONG = Span(0, 6);
enum int LOFT_LOW = 4;
enum Span STAIR_WIDTH = Span(8, 9);
enum int STAIR_STEPS = 4;
enum int STAIR_TREAD = 2;
enum int STAIR_END = STAIR_STEPS * STAIR_TREAD;
enum int STAIR_HEADROOM = 4;
enum int POST_TOP = 3;
enum Span DESCENT_WIDTH = Span(4, 5);
enum int DESCENT_TOP = 10;
enum int OPEN_DESCENT_STEPS = 3;
enum int HUNG_DESCENT_STEPS = 2;
enum Span TRACK_STEPS = Span(7, 8);
enum Span TABLET_ALONG = Span(6, 8);
enum Span BENCH_ALONG = Span(1, 2);
enum Span LAMP_ALONG = Span(6, 7);
enum Span RUBBLE_ALONG = Span(5, 8);
enum int BIN_ALONG = 5;
enum int PILLAR = 7;
enum int RUBBLE_PILES = 3;
enum Span STATION_STALL = Span(8, 10);
enum Span ARCADE_STALL = Span(5, 9);
enum int STALL_SPACING = 2;
enum Span PUMP = Span(4, 5);
enum Span PUMP_ALONG = Span(5, 8);
enum int PIPE_OUT = 7;
enum int DOOR_Z = PORT;
enum int DOOR_HEIGHT = 4;
enum uint MOST_ENTRANCES = 2;
enum uint ENTRANCE_STRIDE = 2;

enum Stop : ubyte {
    passing,
    station,
}

enum Upkeep : ubyte {
    kept,
    abandoned,
}

enum Service : ubyte {
    idle,
    running,
}

enum Use : ubyte {
    none,
    line,
    arcade,
    plant,
}

struct Five {
    ubyte bits;

    bool has(uint index) const {
        return (bits & (1u << index)) != 0;
    }

    void set(uint index) {
        bits |= cast(ubyte)(1u << index);
    }
}

struct Below {
    Use use;
    Stop stop;
    Upkeep upkeep;
    Five running;

    Service serviceAt(uint edge) const {
        if (running.has(edge)) {
            return Service.running;
        } else {
            return Service.idle;
        }
    }
}

bool isBesideLine(Turtle corner, ref const Tuning tuning) {
    return roll(corner.probeHash(SitePart.side), LINE_SALT) < tuning.lineOdds;
}

Use useWithoutLine(ulong face, ref const Tuning tuning) {
    double rolled = roll(face, USE_SALT);
    if (rolled < tuning.arcadeOdds) {
        return Use.arcade;
    } else if (rolled < tuning.arcadeOdds + tuning.plantOdds) {
        return Use.plant;
    } else {
        return Use.none;
    }
}

Below belowOf(ref const Turtle[FACE_CORNERS] corners, ref const District district, ref const Tuning tuning) {
    Below below;
    foreach (index; 0 .. FACE_CORNERS) {
        if (isBesideLine(corners[index], tuning)) {
            below.running.set((index + 1) % FACE_CORNERS);
            below.running.set((index + FACE_CORNERS - 1) % FACE_CORNERS);
        }
    }
    below.stop = stopOf(corners[0], district, tuning);
    below.upkeep = upkeepOf(corners[0], tuning);
    if (below.running.bits != 0) {
        below.use = Use.line;
    } else if (district.streets == Streets.paved) {
        below.use = useWithoutLine(corners[0].probeHash(SitePart.face), tuning);
    }
    return below;
}

Five entrancesOf(ref const Turtle[FACE_CORNERS] corners, ref const Root root) {
    Five found;
    uint count = 0;
    uint start = cast(uint)(mixed(corners[0].probeHash(SitePart.face), ENTRANCE_SALT) % FACE_CORNERS);
    foreach (step; 0 .. FACE_CORNERS) {
        uint index = (start + ENTRANCE_STRIDE * step) % FACE_CORNERS;
        if (count < MOST_ENTRANCES && !isClosedCorner(corners[index], root)) {
            found.set(index);
            count += 1;
        }
    }
    return found;
}

Stop stopOf(Turtle face, ref const District district, ref const Tuning tuning) {
    if (district.streets == Streets.paved && roll(face.probeHash(SitePart.face), STATION_SALT) < tuning.stationOdds) {
        return Stop.station;
    } else {
        return Stop.passing;
    }
}

Upkeep upkeepOf(Turtle face, ref const Tuning tuning) {
    if (roll(face.probeHash(SitePart.face), ABANDONED_SALT) < tuning.abandonedOdds) {
        return Upkeep.abandoned;
    } else {
        return Upkeep.kept;
    }
}

bool isKeptStation(Turtle face, ref const Root root) {
    return upkeepOf(face, root.tuning) == Upkeep.kept && stopOf(face, *districtAt(face, root.blocks.zoning), root.tuning) == Stop.station;
}

StationPalette paletteOf(Turtle face, Upkeep upkeep, ref const Materials materials) {
    final switch (upkeep) {
        case Upkeep.kept:
            return materials.palettes.slice()[mixed(face.probeHash(SitePart.face), PALETTE_SALT) % materials.palettes.count];
        case Upkeep.abandoned:
            return materials.abandoned;
    }
}

struct Arm {
    Turtle tower;
    Along along;
    Service service;
    ulong hash;

    Box box(Span across, Span reach, Span z) const {
        final switch (along) {
            case Along.x:
                return boxOf(reach, across, z);
            case Along.y:
                return boxOf(across, reach, z);
        }
    }

    void paint(Material material, Span across, Span reach, Span z) const {
        tower.paint(material, box(across, reach, z));
    }

    bool isRunning() const {
        return service == Service.running;
    }
}

int pickIn(ulong rolled, Span span) {
    return span.low + cast(int)(rolled % cast(ulong)(span.high - span.low + 1));
}

void graffiti(ref const Arm arm, Span wall, Span height, Span reach, ref const Materials materials) {
    ulong rolled = mixed(arm.hash, GRAFFITI_SALT);
    Material color = materials.graffiti.slice()[(rolled >> 16) % materials.graffiti.count];
    int z = pickIn(rolled >> 8, height);
    int from = pickIn(rolled, Span(reach.low, reach.high - GRAFFITI_LENGTH + 1));
    arm.paint(color, wall, Span(from, from + GRAFFITI_LENGTH - 1), at(z));
}

void lay(Turtle tower, ref const Arm[2] arms, Material material, int half, Span z) {
    Span across = inward(tower, 0, half - 1);
    tower.paint(material, boxOf(across, across, z));
    foreach (ref arm; arms) {
        if (arm.isRunning()) {
            arm.paint(material, across, Span(0, across.high), z);
        }
    }
}

void rail(ref const Arm arm, ref const Arm other, Material material) {
    Span across = inward(arm.tower, RAIL_OUT, RAIL_OUT);
    Span reach = across;
    if (arm.isRunning()) {
        reach.low = 0;
    }
    if (!other.isRunning()) {
        reach.high = across.high + RAIL_OUT;
    }
    arm.paint(material, across, reach, at(BED + 1));
}

void track(Turtle tower, ref const Arm[2] arms, int half, Span open, ref const Materials materials) {
    lay(tower, arms, Material.none, half, open);
    lay(tower, arms, materials.ballast, half, at(BED));
    rail(arms[0], arms[1], materials.rail);
    rail(arms[1], arms[0], materials.rail);
}

void bore(Turtle tower, ref const Arm[2] arms, Upkeep upkeep, ref const Root root) {
    lay(tower, arms, root.materials.tunnel, BORE_HALF + 1, BORE_WHOLE);
    track(tower, arms, BORE_HALF, BORE_OPEN, root.materials);
    foreach (ref arm; arms) {
        if (arm.isRunning()) {
            boreSide(arm, upkeep, root);
        }
    }
    final switch (upkeep) {
        case Upkeep.kept:
            tower.paint(root.materials.boreLight, boxOf(inward(tower, 0, 0), inward(tower, 0, 0), at(BORE_TOP)));
            break;
        case Upkeep.abandoned:
            break;
    }
}

void boreSide(ref const Arm arm, Upkeep upkeep, ref const Root root) {
    Span wall = inward(arm.tower, BORE_HALF, BORE_HALF);
    graffiti(arm, wall, Span(BED + 2, BORE_TOP), MARKED_ALONG, root.materials);
    Material signal = root.materials.go;
    if (roll(arm.hash, SIGNAL_SALT) < STOP_SHARE) {
        signal = root.materials.stop;
    }
    arm.paint(signal, wall, at(SIGNAL_ALONG), at(BED + SIGNAL_RISE));
    if (roll(arm.hash, NICHE_SALT) < root.tuning.nicheOdds) {
        Span deep = inward(arm.tower, BORE_HALF, BORE_HALF + NICHE_DEPTH - 1);
        arm.paint(root.materials.tunnel, deep, NICHE_ALONG, at(BED));
        arm.paint(Material.none, deep, NICHE_ALONG, Span(BED + 1, BED + NICHE_HEIGHT));
    }
    final switch (upkeep) {
        case Upkeep.kept:
            arm.paint(root.materials.boreLight, inward(arm.tower, 0, 0), at(0), at(BORE_TOP));
            break;
        case Upkeep.abandoned:
            break;
    }
}

void hall(Turtle tower, ref const Arm[2] arms, StationPalette palette, Upkeep upkeep, ref const Materials materials) {
    int far = tower.column().high;
    Span whole = Span(0, far);
    Span inside = Span(1, far);
    int rim = far - TRACK_HALF;
    tower.paint(palette.wall, boxOf(whole, whole, HALL_WHOLE));
    tower.paint(palette.wall, boxOf(whole, whole, at(LOFT)));
    tower.paint(Material.none, boxOf(inside, inside, HALL_OPEN));
    tower.paint(materials.platform, boxOf(inside, inside, Span(BED, PLATFORM)));
    tower.paint(palette.trim, boxOf(at(PILLAR), at(PILLAR), Span(PLATFORM + 1, LOFT - 1)));
    track(tower, arms, TRACK_HALF, HALL_OPEN, materials);
    foreach (ref arm; arms) {
        arm.paint(palette.band, at(0), Span(1, rim), at(LOFT - 1));
        if (arm.isRunning()) {
            arm.paint(materials.platformEdge, at(rim), Span(1, rim), at(PLATFORM));
        } else {
            arm.paint(materials.platformEdge, inward(tower, 0, TRACK_HALF - 1), at(rim), at(PLATFORM));
        }
    }
    foreach (ref arm; arms) {
        if (arm.isRunning()) {
            arm.paint(Material.none, at(rim), TRACK_STEPS, Span(BED + 2, PLATFORM));
            arm.paint(Material.none, at(rim - 1), TRACK_STEPS, at(PLATFORM));
        }
    }
    final switch (upkeep) {
        case Upkeep.kept:
            furnish(arms, palette, materials);
            break;
        case Upkeep.abandoned:
            litter(tower, arms, materials);
            break;
    }
}

void furnish(ref const Arm[2] arms, StationPalette palette, ref const Materials materials) {
    Span floor = at(PLATFORM + 1);
    foreach (ref arm; arms) {
        arm.paint(materials.tunnelLight, at(0), LAMP_ALONG, at(LOFT - 1));
    }
    arms[0].paint(palette.trim, at(1), at(BIN_ALONG), floor);
    arms[1].paint(materials.bench, at(1), BENCH_ALONG, floor);
    arms[1].paint(materials.tablet, at(0), TABLET_ALONG, floor);
    int letter = pickIn(mixed(arms[1].hash, TABLET_SALT), TABLET_ALONG);
    arms[1].paint(materials.letter, at(0), at(letter), floor);
}

void litter(Turtle tower, ref const Arm[2] arms, ref const Materials materials) {
    Span floor = at(PLATFORM + 1);
    foreach (pile; 0 .. RUBBLE_PILES) {
        ulong rolled = mixed(arms[0].hash, RUBBLE_SALT + pile);
        int x = pickIn(rolled >> 8, RUBBLE_ALONG);
        int y = pickIn(rolled, RUBBLE_ALONG);
        tower.paint(materials.rubble, boxOf(at(x), at(y), floor));
    }
    graffiti(arms[1], at(0), floor, TABLET_ALONG, materials);
}

void loft(Turtle tower, ref const Arm[2] arms, StationPalette palette, ref const Materials materials) {
    int far = tower.column().high;
    Span whole = Span(LOFT_LOW - 1, far);
    Span inside = Span(LOFT_LOW, far);
    tower.paint(palette.wall, boxOf(whole, whole, LOFT_WHOLE));
    tower.paint(materials.platform, boxOf(inside, inside, at(LOFT)));
    tower.paint(Material.none, boxOf(inside, inside, LOFT_OPEN));
    foreach (ref arm; arms) {
        arm.paint(palette.band, at(LOFT_LOW - 1), inside, at(UNDER_STREET));
        arm.paint(materials.tunnelLight, at(LOFT_LOW - 1), LAMP_ALONG, at(UNDER_STREET));
    }
}

void descent(ref const Arm arm, StationPalette palette, ref const Materials materials) {
    foreach (step; 1 .. STAIR_STEPS + 1) {
        int level = LOFT - step;
        int from = DESCENT_TOP - step * STAIR_TREAD;
        Span reach = Span(from, from + STAIR_TREAD - 1);
        Span filled = Span(PLATFORM + 1, level);
        if (step <= HUNG_DESCENT_STEPS) {
            filled = at(level);
        }
        arm.paint(materials.platform, DESCENT_WIDTH, reach, filled);
        if (step <= OPEN_DESCENT_STEPS) {
            arm.paint(Material.none, DESCENT_WIDTH, reach, Span(level + 1, LOFT));
        }
    }
    arm.paint(palette.trim, at(DESCENT_WIDTH.high + 1), Span(LOFT_LOW, DESCENT_TOP - 1), at(LOFT + 1));
}

void passage(ref const Arm arm, StationPalette palette, ref const Materials materials) {
    Span across = inward(arm.tower, 0, TRACK_HALF - 1);
    Span reach = Span(0, LOFT_LOW - 1);
    arm.paint(palette.wall, inward(arm.tower, 0, TRACK_HALF), reach, LOFT_WHOLE);
    arm.paint(materials.platform, across, reach, at(LOFT));
    arm.paint(Material.none, across, reach, LOFT_OPEN);
    arm.paint(materials.tunnelLight, inward(arm.tower, TRACK_HALF, TRACK_HALF), at(1), at(UNDER_STREET));
}

void stall(ref const Arm arm, Span reach, ref const Root root) {
    const(Shop)[] shops = root.blocks.buildings.shops.slice();
    const(Shop)* shop = &shops[mixed(arm.hash, STALL_SALT) % shops.length];
    Span shelf = Span(LOFT + 1, LOFT + 2);
    arm.paint(shop.goods, at(LOFT_LOW), reach, shelf);
    int cell = reach.low;
    while (cell <= reach.high) {
        arm.paint(shop.others, at(LOFT_LOW), at(cell), shelf);
        cell += STALL_SPACING;
    }
    arm.paint(shop.awning, at(LOFT_LOW), reach, at(UNDER_STREET));
    arm.paint(shop.counter, at(LOFT_LOW + 2), Span(reach.low + 1, reach.high), at(LOFT + 1));
}

void pump(ref const Arm arm, ref const Materials materials) {
    int far = arm.tower.column().high;
    arm.paint(materials.frame, PUMP, PUMP_ALONG, Span(LOFT + 1, LOFT + 2));
    arm.paint(materials.pipe, at(PUMP.high), at(PUMP_ALONG.low), at(UNDER_STREET));
    arm.paint(materials.pipe, at(PIPE_OUT), Span(LOFT_LOW, far), at(UNDER_STREET));
}

void entrance(ref const Arm arm, Material wall, ref const Materials materials) {
    arm.paint(wall, Span(STAIR_WIDTH.low - 1, STAIR_WIDTH.high), Span(0, LOFT_LOW - 1), LOFT_WHOLE);
    foreach (step; 1 .. STAIR_STEPS + 1) {
        Span reach = Span((step - 1) * STAIR_TREAD, step * STAIR_TREAD - 1);
        arm.paint(materials.platform, STAIR_WIDTH, reach, Span(LOFT, -step));
        arm.paint(Material.none, STAIR_WIDTH, reach, Span(1 - step, higherOf(0, STAIR_HEADROOM - step)));
    }
    arm.paint(Material.none, STAIR_WIDTH, at(STAIR_END), Span(LOFT + 1, 0));
    Span post = at(STAIR_WIDTH.high);
    Span beyond = at(STAIR_END + 1);
    arm.paint(materials.entrance, at(STAIR_WIDTH.high + 1), Span(1, STAIR_END), at(0));
    arm.paint(materials.entrance, STAIR_WIDTH, beyond, at(1));
    arm.paint(materials.entrance, post, beyond, Span(1, POST_TOP - 1));
    arm.paint(materials.tunnelLight, post, beyond, at(POST_TOP));
}

Arm[2] armsOf(ref const Turtle[FACE_CORNERS] corners, uint index, ref const Below below) {
    Turtle corner = corners[index];
    Turtle tower = upright(corner);
    ulong own = mixed(corner.probeHash(SitePart.face), corner.probeHash(SitePart.vertex));
    ulong ahead = corner.probeHash(SitePart.edge);
    ulong aside = corner.right().probeHash(SitePart.edge);
    uint before = (index + FACE_CORNERS - 1) % FACE_CORNERS;
    return [Arm(tower, Along.y, below.serviceAt(index), mixed(own, ahead)), Arm(tower, Along.x, below.serviceAt(before), mixed(own, aside))];
}

void subway(ref const Turtle[FACE_CORNERS] corners, uint index, ref const Below below, Five entrances, ref const Root root) {
    Turtle corner = corners[index];
    Arm[2] arms = armsOf(corners, index, below);
    bool closed = isClosedCorner(corner, root);
    final switch (below.use) {
        case Use.none:
            break;
        case Use.line:
            if (below.stop == Stop.passing || closed) {
                bore(arms[0].tower, arms, below.upkeep, root);
            } else {
                station(corner, arms, below.upkeep, root);
            }
            flooded(arms[0], corner.probeHash(SitePart.edge), root);
            flooded(arms[1], corner.right().probeHash(SitePart.edge), root);
            break;
        case Use.arcade:
            if (!closed) {
                loft(arms[0].tower, arms, paletteOf(corner, Upkeep.kept, root.materials), root.materials);
                stall(arms[0], ARCADE_STALL, root);
            }
            break;
        case Use.plant:
            if (!closed) {
                loft(arms[0].tower, arms, root.materials.abandoned, root.materials);
                pump(arms[0], root.materials);
            }
            break;
    }
    if (entrances.has(index)) {
        entrance(arms[0], paletteOf(corner, Upkeep.kept, root.materials).wall, root.materials);
    } else if (below.use == Use.line && below.stop == Stop.station && below.upkeep == Upkeep.kept && !closed) {
        stall(arms[1], STATION_STALL, root);
    }
    if (corner.probePort()) {
        if (arms[0].isRunning()) {
            wellDoor(corner, at(0), root.materials.platform);
        }
        if (arms[1].isRunning()) {
            wellDoor(corner.right(), at(-1), root.materials.platform);
        }
    }
}

bool hasEntrances(ref const Below below) {
    final switch (below.use) {
        case Use.none:
            return false;
        case Use.line:
            return below.stop == Stop.station && below.upkeep == Upkeep.kept;
        case Use.arcade:
        case Use.plant:
            return true;
    }
}

void station(Turtle corner, ref const Arm[2] arms, Upkeep upkeep, ref const Root root) {
    StationPalette palette = paletteOf(corner, upkeep, root.materials);
    hall(arms[0].tower, arms, palette, upkeep, root.materials);
    final switch (upkeep) {
        case Upkeep.kept:
            loft(arms[0].tower, arms, palette, root.materials);
            descent(arms[0], palette, root.materials);
            if (arms[0].isRunning() && isKeptStation(corner.left(), root)) {
                passage(arms[0], palette, root.materials);
            }
            if (arms[1].isRunning() && isKeptStation(corner.right(), root)) {
                passage(arms[1], palette, root.materials);
            }
            break;
        case Upkeep.abandoned:
            break;
    }
}

void flooded(ref const Arm arm, ulong edge, ref const Root root) {
    if (arm.isRunning() && roll(edge, FLOOD_SALT) < root.tuning.floodOdds) {
        arm.paint(root.materials.water, inward(arm.tower, 0, 0), FLOODED_ALONG, at(BED + 1));
    }
}

bool isClosedCorner(Turtle corner, ref const Root root) {
    return isOnRiver(corner, root.tuning) || corner.probePort() || probeTaken(corner, root.risen);
}

RoomTag subwayRoomAt(Turtle vertex, ref const Root root) {
    RoomTag found;
    if (isOnPlane(vertex)) {
        Turtle corner = upwardFrom(vertex).pitchDown();
        uint index = 0;
        while (index < CORNER_WAYS && !found.exists) {
            found = subwayIn(corner, root);
            corner = corner.right();
            index += 1;
        }
    }
    return found;
}

RoomTag subwayIn(Turtle corner, ref const Root root) {
    Turtle tower = upright(corner);
    Spot here = tower.probeSpot();
    Span quarter = Span(0, tower.column().high);
    if (!isWithin(here.x, quarter) || !isWithin(here.y, quarter) || !isWithin(here.z, Span(BED + 1, UNDER_STREET))) {
        return RoomTag.init;
    } else {
        Turtle[FACE_CORNERS] corners = cornersOf(corner);
        Below below = belowOf(corners, *districtAt(corner, root.blocks.zoning), root.tuning);
        final switch (below.use) {
            case Use.none:
                return RoomTag.init;
            case Use.line:
                return lineRoomAt(armsOf(corners, 0, below), here, below, isClosedCorner(corner, root));
            case Use.arcade:
                return loftRoomAt(tower, here, ARCADE_AREA, isClosedCorner(corner, root));
            case Use.plant:
                return loftRoomAt(tower, here, PLANT_AREA, isClosedCorner(corner, root));
        }
    }
}

RoomTag loftRoomAt(Turtle tower, Spot here, RoomTag area, bool closed) {
    Span inside = Span(LOFT_LOW, tower.column().high);
    if (!closed && isWithin(here.x, inside) && isWithin(here.y, inside) && isWithin(here.z, LOFT_OPEN)) {
        return area;
    } else {
        return RoomTag.init;
    }
}

bool isOnTrack(ref const Arm[2] arms, Spot here, int half) {
    Span track = inward(arms[0].tower, 0, half - 1);
    bool alongFirst = isWithin(here.x, track);
    bool alongSecond = isWithin(here.y, track);
    return alongFirst && alongSecond || alongFirst && arms[0].isRunning() || alongSecond && arms[1].isRunning();
}

RoomTag lineRoomAt(Arm[2] arms, Spot here, ref const Below below, bool closed) {
    Span inside = Span(1, arms[0].tower.column().high);
    if (below.stop == Stop.passing || closed) {
        if (isWithin(here.z, BORE_OPEN) && isOnTrack(arms, here, BORE_HALF)) {
            return SUBWAY_AREA;
        } else {
            return RoomTag.init;
        }
    } else if (isWithin(here.z, HALL_OPEN)) {
        if (isOnTrack(arms, here, TRACK_HALF)) {
            return SUBWAY_AREA;
        } else if (isWithin(here.x, inside) && isWithin(here.y, inside)) {
            return STATION_AREA;
        } else {
            return RoomTag.init;
        }
    } else if (below.upkeep == Upkeep.kept) {
        return loftRoomAt(arms[0].tower, here, STATION_AREA, closed);
    } else {
        return RoomTag.init;
    }
}

Cell unwound(Cell cell, Winding winding) {
    final switch (winding) {
        case Winding.straight:
            return cell;
        case Winding.mirrored:
            return Cell(cell.x, -cell.y - 1);
    }
}

Cell doorCellOf(Flight flight, ulong street) {
    if (flight.frame.right().probeHash(SitePart.edge) == street) {
        return Cell(PORT - 1, 0);
    } else if (flight.frame.left().probeHash(SitePart.edge) == street) {
        return Cell(-PORT, -1);
    } else if (flight.frame.pitchUp().probeHash(SitePart.edge) == street) {
        return unwound(Cell(-1, PORT - 1), flight.winding);
    } else {
        return unwound(Cell(0, -PORT), flight.winding);
    }
}

bool isIn(Tread tread, Cell cell) {
    return cell.x >= tread.x.low && cell.x <= tread.x.high && cell.y >= tread.y.low && cell.y <= tread.y.high;
}

int treadFacing(Cell cell) {
    int index = 0;
    while (index < WELL_TREADS && !isIn(wellTreadAt(index), cell)) {
        index += 1;
    }
    return index;
}

int doorFloorOf(int tread, int floor) {
    int below = floorMod(tread + floor, WELL_TREADS);
    if (floor - below >= DEEPEST_DOOR) {
        return floor - below;
    } else {
        return floor + WELL_TREADS - below;
    }
}

void wellDoor(Turtle frame, Span half, Material platform) {
    int level = BED + 1;
    Turtle tower = upright(frame);
    int last = frame.column().high - BORE_HALF;
    Flight flight = flightAt(frame.pitchDown());
    int floor = doorFloorOf(treadFacing(doorCellOf(flight, frame.probeHash(SitePart.edge))), level);
    foreach (z; DOOR_Z .. last + 1) {
        if (z > DOOR_Z && floor < level) {
            floor += 1;
        } else if (z > DOOR_Z && floor > level) {
            floor -= 1;
        }
        tower.paint(platform, boxOf(at(z), half, at(floor - 1)));
        tower.paint(Material.none, boxOf(at(z), half, Span(floor, floor + DOOR_HEIGHT - 1)));
    }
}
