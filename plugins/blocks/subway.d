module plugins.blocks.subway;

import contract.material : Material;
import contract.site : Box, SitePart, Span, Spot;
import contract.tags : RoomTag, tagNamed;
import plugins.blocks.blocks : AROUND, Materials, Root, StationPalette, Tuning, bend, inward;
import plugins.turtle.turtle : Along, Cell, Flight, PORT, Tread, Turtle, WELL_TREADS, Winding, boxOf, flightAt, floorMod, higherOf, isOnPlane, isWithin, mixed, probeTaken, roll, upright, upwardFrom, wellTreadAt;

enum ulong STATION_SALT = 0x53544154;
enum ulong PALETTE_SALT = 0x50414C54;
enum ulong ABANDONED_SALT = 0x41424E44;
enum ulong SIGNAL_SALT = 0x5349474E;
enum ulong NICHE_SALT = 0x4E494348;
enum ulong GRAFFITI_SALT = 0x47524146;
enum ulong FLOOD_SALT = 0x464C4F4F;
enum ulong TABLET_SALT = 0x5441424C;
enum ulong RUBBLE_SALT = 0x5255424C;
enum uint SUBWAY_AREA = tagNamed("blocks:subway-area");
enum uint STATION_AREA = tagNamed("blocks:station-area");
enum int BED = -8;
enum int DEEPEST_DOOR = -11;
enum int REACH_BELOW = 1 - DEEPEST_DOOR;
enum int PLATFORM = -5;
enum int UNDER_STREET = -2;
enum Span OPEN = Span(BED + 1, UNDER_STREET);
enum Span WHOLE = Span(BED, UNDER_STREET);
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
enum int HALL_LOW = 4;
enum Span STAIR_WIDTH = Span(8, 9);
enum int STAIR_STEPS = 4;
enum int STAIR_TREAD = 2;
enum int STAIR_END = STAIR_STEPS * STAIR_TREAD;
enum int STAIR_HEADROOM = 4;
enum int POST_TOP = 3;
enum Span TRACK_STEPS = Span(4, 5);
enum Span TABLET_ALONG = Span(5, 8);
enum Span BENCH_ALONG = Span(5, 6);
enum int BIN_ALONG = 4;
enum int PILLAR = 6;
enum int RUBBLE_PILES = 3;
enum int DOOR_Z = PORT;
enum int DOOR_HEIGHT = 4;

enum Stop : ubyte {
    passing,
    station,
}

enum Upkeep : ubyte {
    kept,
    abandoned,
}

Stop stopOf(Turtle face, ref const Tuning tuning) {
    if (roll(face.probeHash(SitePart.face), STATION_SALT) < tuning.stationOdds) {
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

StationPalette paletteOf(Turtle face, Upkeep upkeep, ref const Materials materials) {
    final switch (upkeep) {
        case Upkeep.kept:
            return materials.palettes.items[mixed(face.probeHash(SitePart.face), PALETTE_SALT) % materials.palettes.count];
        case Upkeep.abandoned:
            return materials.abandoned;
    }
}

struct Arm {
    Turtle tower;
    Along along;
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
}

int pickIn(ulong rolled, Span span) {
    return span.low + cast(int)(rolled % cast(ulong)(span.high - span.low + 1));
}

void graffiti(ref const Arm arm, Span wall, Span height, Span reach, ref const Materials materials) {
    ulong rolled = mixed(arm.hash, GRAFFITI_SALT);
    Material color = materials.graffiti.items[(rolled >> 16) % materials.graffiti.count];
    int z = pickIn(rolled >> 8, height);
    int from = pickIn(rolled, Span(reach.low, reach.high - GRAFFITI_LENGTH + 1));
    arm.paint(color, wall, Span(from, from + GRAFFITI_LENGTH - 1), Span(z, z));
}

void track(Turtle tower, int half, ref const Materials materials) {
    bend(tower, Material.none, inward(tower, 0, half - 1), OPEN);
    bend(tower, materials.ballast, inward(tower, 0, half - 1), Span(BED, BED));
    bend(tower, materials.rail, inward(tower, RAIL_OUT, RAIL_OUT), Span(BED + 1, BED + 1));
}

void bore(Turtle tower, ref const Arm[2] arms, Upkeep upkeep, ref const Root root) {
    Span wall = inward(tower, BORE_HALF, BORE_HALF);
    bend(tower, root.materials.tunnel, inward(tower, 0, BORE_HALF), WHOLE);
    track(tower, BORE_HALF, root.materials);
    foreach (ref arm; arms) {
        graffiti(arm, wall, Span(BED + 2, UNDER_STREET), MARKED_ALONG, root.materials);
        Material signal = root.materials.go;
        if (roll(arm.hash, SIGNAL_SALT) < STOP_SHARE) {
            signal = root.materials.stop;
        }
        arm.paint(signal, wall, Span(SIGNAL_ALONG, SIGNAL_ALONG), Span(BED + SIGNAL_RISE, BED + SIGNAL_RISE));
        if (roll(arm.hash, NICHE_SALT) < root.tuning.nicheOdds) {
            Span deep = inward(tower, BORE_HALF, BORE_HALF + NICHE_DEPTH - 1);
            arm.paint(root.materials.tunnel, deep, NICHE_ALONG, Span(BED, BED));
            arm.paint(Material.none, deep, NICHE_ALONG, Span(BED + 1, BED + NICHE_HEIGHT));
        }
    }
    final switch (upkeep) {
        case Upkeep.kept:
            foreach (ref arm; arms) {
                arm.paint(root.materials.boreLight, inward(tower, 0, 0), Span(0, 0), Span(UNDER_STREET, UNDER_STREET));
            }
            tower.paint(root.materials.boreLight, boxOf(inward(tower, 0, 0), inward(tower, 0, 0), Span(UNDER_STREET, UNDER_STREET)));
            break;
        case Upkeep.abandoned:
            break;
    }
}

void hall(Turtle tower, ref const Arm[2] arms, StationPalette palette, Upkeep upkeep, ref const Materials materials) {
    int far = tower.column().high;
    Span wall = Span(HALL_LOW - 1, HALL_LOW - 1);
    Span platform = Span(HALL_LOW, far - TRACK_HALF);
    Span rim = Span(platform.high, platform.high);
    Span standing = Span(PLATFORM + 1, UNDER_STREET);
    tower.paint(palette.wall, boxOf(Span(wall.low, far), Span(wall.low, far), WHOLE));
    bend(tower, palette.wall, Span(STAIR_WIDTH.low - 1, far), WHOLE);
    tower.paint(Material.none, boxOf(Span(HALL_LOW, far), Span(HALL_LOW, far), OPEN));
    tower.paint(materials.platform, boxOf(platform, platform, Span(BED, PLATFORM)));
    tower.paint(palette.trim, boxOf(Span(PILLAR, PILLAR), Span(PILLAR, PILLAR), standing));
    track(tower, TRACK_HALF, materials);
    foreach (ref arm; arms) {
        arm.paint(materials.platformEdge, rim, platform, Span(PLATFORM, PLATFORM));
        arm.paint(palette.band, wall, platform, Span(UNDER_STREET, UNDER_STREET));
    }
    arms[1].paint(Material.none, rim, TRACK_STEPS, Span(BED + 2, PLATFORM));
    arms[1].paint(Material.none, Span(rim.low - 1, rim.low - 1), TRACK_STEPS, Span(PLATFORM, PLATFORM));
    final switch (upkeep) {
        case Upkeep.kept:
            furnish(arms, wall, palette, materials);
            break;
        case Upkeep.abandoned:
            litter(tower, arms, wall, materials);
            break;
    }
}

void furnish(ref const Arm[2] arms, Span wall, StationPalette palette, ref const Materials materials) {
    Span floor = Span(PLATFORM + 1, PLATFORM + 1);
    Span beside = Span(HALL_LOW, HALL_LOW);
    foreach (ref arm; arms) {
        arm.paint(materials.tunnelLight, wall, BENCH_ALONG, Span(UNDER_STREET, UNDER_STREET));
    }
    arms[0].paint(materials.bench, beside, BENCH_ALONG, floor);
    arms[0].paint(palette.trim, beside, Span(BIN_ALONG, BIN_ALONG), floor);
    arms[1].paint(materials.tablet, wall, TABLET_ALONG, floor);
    int letter = pickIn(mixed(arms[1].hash, TABLET_SALT), TABLET_ALONG);
    arms[1].paint(materials.letter, wall, Span(letter, letter), floor);
}

void litter(Turtle tower, ref const Arm[2] arms, Span wall, ref const Materials materials) {
    Span floor = Span(PLATFORM + 1, PLATFORM + 1);
    foreach (pile; 0 .. RUBBLE_PILES) {
        ulong rolled = mixed(arms[0].hash, RUBBLE_SALT + pile);
        int x = pickIn(rolled >> 8, TABLET_ALONG);
        int y = pickIn(rolled, TABLET_ALONG);
        tower.paint(materials.rubble, boxOf(Span(x, x), Span(y, y), floor));
    }
    graffiti(arms[1], wall, floor, TABLET_ALONG, materials);
}

void entrance(ref const Arm arm, ref const Materials materials) {
    foreach (step; 1 .. STAIR_STEPS + 1) {
        Span reach = Span((step - 1) * STAIR_TREAD, step * STAIR_TREAD - 1);
        arm.paint(materials.platform, STAIR_WIDTH, reach, Span(BED, -step));
        arm.paint(Material.none, STAIR_WIDTH, reach, Span(1 - step, higherOf(0, STAIR_HEADROOM - step)));
    }
    arm.paint(Material.none, STAIR_WIDTH, Span(STAIR_END, STAIR_END), Span(PLATFORM + 1, 0));
    Span rail = Span(STAIR_WIDTH.high + 1, STAIR_WIDTH.high + 1);
    Span post = Span(STAIR_WIDTH.high, STAIR_WIDTH.high);
    Span beyond = Span(STAIR_END + 1, STAIR_END + 1);
    arm.paint(materials.entrance, rail, Span(1, STAIR_END), Span(0, 0));
    arm.paint(materials.entrance, STAIR_WIDTH, beyond, Span(1, 1));
    arm.paint(materials.entrance, post, beyond, Span(1, POST_TOP - 1));
    arm.paint(materials.tunnelLight, post, beyond, Span(POST_TOP, POST_TOP));
}

void subway(Turtle corner, Stop stop, ref const Root root) {
    Turtle tower = upright(corner);
    Upkeep upkeep = upkeepOf(corner, root.tuning);
    ulong own = mixed(corner.probeHash(SitePart.face), corner.probeHash(SitePart.vertex));
    ulong ahead = corner.probeHash(SitePart.edge);
    ulong aside = corner.right().probeHash(SitePart.edge);
    Arm[2] arms = [Arm(tower, Along.y, mixed(own, ahead)), Arm(tower, Along.x, mixed(own, aside))];
    bool port = corner.probePort();
    if (stop == Stop.passing || port || probeTaken(corner, root.risen)) {
        bore(tower, arms, upkeep, root);
    } else {
        hall(tower, arms, paletteOf(corner, upkeep, root.materials), upkeep, root.materials);
        final switch (upkeep) {
            case Upkeep.kept:
                entrance(arms[0], root.materials);
                break;
            case Upkeep.abandoned:
                break;
        }
    }
    if (roll(ahead, FLOOD_SALT) < root.tuning.floodOdds) {
        flood(arms[0], root.materials);
    }
    if (roll(aside, FLOOD_SALT) < root.tuning.floodOdds) {
        flood(arms[1], root.materials);
    }
    if (port) {
        wellDoor(corner, Span(0, 0), root.materials.platform);
        wellDoor(corner.right(), Span(-1, -1), root.materials.platform);
    }
}

void flood(ref const Arm arm, ref const Materials materials) {
    arm.paint(materials.water, inward(arm.tower, 0, 0), FLOODED_ALONG, Span(BED + 1, BED + 1));
}

bool isClosedCorner(Turtle corner, ref const Root root) {
    return corner.probePort() || probeTaken(corner, root.risen);
}

RoomTag subwayRoomAt(Turtle vertex, ref const Root root) {
    RoomTag found;
    if (isOnPlane(vertex)) {
        Turtle corner = upwardFrom(vertex).pitchDown();
        uint index = 0;
        while (index < AROUND && !found.exists) {
            found = subwayIn(corner, root);
            corner = corner.right();
            index += 1;
        }
    }
    return found;
}

RoomTag subwayIn(Turtle corner, ref const Root root) {
    Turtle tower = upright(corner);
    Spot at = tower.probeSpot();
    int far = tower.column().high;
    Span quarter = Span(0, far);
    if (!isWithin(at.x, quarter) || !isWithin(at.y, quarter) || !isWithin(at.z, OPEN)) {
        return RoomTag.init;
    } else {
        float out_ = higherOf(at.x, at.y);
        if (stopOf(corner, root.tuning) == Stop.station && !isClosedCorner(corner, root)) {
            Span inside = Span(HALL_LOW, far);
            if (isWithin(at.x, inside) && isWithin(at.y, inside)) {
                return RoomTag.of(STATION_AREA);
            } else if (isWithin(out_, inward(tower, 0, TRACK_HALF - 1))) {
                return RoomTag.of(SUBWAY_AREA);
            } else {
                return RoomTag.init;
            }
        } else if (isWithin(out_, inward(tower, 0, BORE_HALF - 1))) {
            return RoomTag.of(SUBWAY_AREA);
        } else {
            return RoomTag.init;
        }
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
    int last = frame.column().high - BORE_HALF;
    Flight flight = flightAt(frame.pitchDown());
    int floor = doorFloorOf(treadFacing(doorCellOf(flight, frame.probeHash(SitePart.edge))), level);
    foreach (z; DOOR_Z .. last + 1) {
        if (z > DOOR_Z && floor < level) {
            floor += 1;
        } else if (z > DOOR_Z && floor > level) {
            floor -= 1;
        }
        frame.paint(platform, boxOf(half, Span(floor - 1, floor - 1), Span(z, z)));
        frame.paint(Material.none, boxOf(half, Span(floor, floor + DOOR_HEIGHT - 1), Span(z, z)));
    }
}
