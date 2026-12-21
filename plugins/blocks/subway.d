module plugins.blocks.subway;

import contract.flags : Flags;
import contract.material : Material;
import contract.site : Box, Rhythm, SitePart, Span, Spot;
import contract.tags : RoomTag, tagNamed;
import plugins.blocks.blocks : AROUND, Blocks, Materials, Root, StationPalette, Tuning, probeStreet, probeTaken, reversed;
import plugins.turtle.turtle : Cell, EVERY_HEIGHT, Flight, PORT, Tread, Turtle, WELL_TREADS, boxOf, flightAt, floorMod, higherOf, isOnPlane, isWithin, lowerOf, mixed, roll, upwardFrom, wellTreadAt, wound;

enum ulong DEPTH_SALT = 0x44455054;
enum ulong STATION_SALT = 0x53544154;
enum ulong PALETTE_SALT = 0x50414C54;
enum ulong CORNER_SALT = 0x434F524E;
enum ulong ABANDONED_SALT = 0x41424E44;
enum ulong SIGNAL_SALT = 0x5349474E;
enum ulong NICHE_SALT = 0x4E494348;
enum ulong GRAFFITI_SALT = 0x47524146;
enum ulong FLOOD_SALT = 0x464C4F4F;
enum ulong TRAIN_SALT = 0x5452414E;
enum ulong TABLET_SALT = 0x5441424C;
enum ulong RUBBLE_SALT = 0x5255424C;
enum double CORNER_ODDS = 0.5;
enum uint SUBWAY_AREA = tagNamed("blocks:subway-area");
enum uint STATION_AREA = tagNamed("blocks:station-area");
enum int DEEP_BED = -12;
enum int SHALLOW_BED = -8;
enum int CROSSED_TOP = SHALLOW_BED - 1;
enum int LEVEL = 6;
enum int DEEP_PLATFORM = 1;
enum int SHALLOW_PLATFORM = 2;
enum int UNDER_STREET = -2;
enum int MEZZANINE_FLOOR = -6;
enum int SHELL_END = PORT + 1;
enum int DOOR_Z = SHELL_END - 1;
enum Span DOOR = Span(-1, 0);
enum int DOOR_HEIGHT = 4;
enum Span TRACK = Span(-2, 1);
enum Span BORE = Span(-3, 2);
enum Span BORE_SHELL = Span(-4, 3);
enum Span STATION_WALLS = Span(-6, 5);
enum Span HALL = Span(-5, 4);
enum Span STATION_ALONG = Span(6, 17);
enum Span MEZZANINE_ALONG = Span(8, 15);
enum Span MEZZANINE_LAMPS = Span(11, 12);
enum Span TRACK_LAMPS = Span(-1, 0);
enum Span ENTRANCE = Span(2, 3);
enum int ENTRANCE_TOP = 3;
enum int POST_TOP = 3;
enum Span MEZZANINE_STAIR = Span(3, 4);
enum int MEZZANINE_STEPS = 4;
enum int MEZZANINE_STAIR_TOP = 11;
immutable int[2] PILLARS = [7, 10];
immutable Span[2] PLATFORMS = [Span(2, 4), Span(-5, -3)];
immutable Span[2] RIMS = [Span(2, 2), Span(-3, -3)];
immutable Span[2] WALLS = [Span(5, 5), Span(-6, -6)];
enum int PILLAR = 3;
enum int LAMP_EVERY = 3;
enum Span BORE_LAMP = Span(11, 12);
enum Span TRANSFER = Span(3, 4);
enum int TRANSFER_TOP = 3;
enum int TRANSFER_STEPS = SHALLOW_BED - DEEP_BED;
enum int TRANSFER_LANDING = 2;
enum int HEADROOM = 4;
enum double STOP_SHARE = 0.5;
enum int SIGNAL_RISE = 3;
enum Span NICHE_ALONG = Span(15, 16);
enum int NICHE_DEPTH = 2;
enum int NICHE_HEIGHT = 3;
enum int GRAFFITI_LENGTH = 3;
enum Span CAR = Span(7, 16);
enum Span CAR_WINDOWS = Span(8, 15);
enum int CAR_FLOOR = 2;
enum int CAR_ROOF = 4;
enum Span BENCH_ALONG = Span(8, 9);
enum int BIN_ALONG = 11;
enum Span TABLET_ALONG = Span(7, 10);
enum int TABLET_RISE = 1;
enum int LETTER_EVERY = 2;
enum int RUBBLE_PILES = 3;

enum Depth : ubyte {
    deep,
    shallow,
}

enum Stop : ubyte {
    passing,
    station,
}

enum Upkeep : ubyte {
    kept,
    abandoned,
}

enum EndMark : ubyte {
    port,
    taken,
    right,
    left,
    onward,
}

struct End {
    Turtle frame;
    Flags!EndMark marks;
    Depth across;
    const(Blocks)* blocks;

    bool isCrossed() const {
        return marks.has(EndMark.right) || marks.has(EndMark.left);
    }

    bool isClosed() const {
        return marks.has(EndMark.port) || marks.has(EndMark.taken);
    }

    bool isTransfer(Depth depth) const {
        return !isClosed() && isCrossed() && across != depth;
    }
}

End endAt(Turtle frame, ref const Root root) {
    End end;
    end.frame = frame;
    end.blocks = root.blocks;
    end.marks.put(EndMark.port, frame.probePort());
    end.marks.put(EndMark.taken, probeTaken(frame, root.risen));
    end.marks.put(EndMark.right, probeStreet(frame.right(), root));
    end.marks.put(EndMark.left, probeStreet(frame.left(), root));
    end.marks.put(EndMark.onward, probeStreet(frame.forward(-1), root));
    end.across = depthOf(frame.right(), root.tuning);
    return end;
}

int gapAt(ref const End end, EndMark mark, int gap) {
    if (end.marks.has(mark)) {
        return gap;
    } else {
        return 0;
    }
}

Depth depthOf(Turtle edge, ref const Tuning tuning) {
    if (roll(edge.probeHash(SitePart.line), DEPTH_SALT) < tuning.deepOdds) {
        return Depth.deep;
    } else {
        return Depth.shallow;
    }
}

Stop stopOf(Turtle edge, ref const Tuning tuning) {
    if (roll(edge.probeHash(SitePart.edge), STATION_SALT) < tuning.stationOdds) {
        return Stop.station;
    } else {
        return Stop.passing;
    }
}

Upkeep upkeepOf(Turtle edge, ref const Tuning tuning) {
    if (roll(edge.probeHash(SitePart.line), ABANDONED_SALT) < tuning.abandonedOdds) {
        return Upkeep.abandoned;
    } else {
        return Upkeep.kept;
    }
}

StationPalette paletteOf(Turtle edge, Upkeep upkeep, ref const Materials materials) {
    final switch (upkeep) {
        case Upkeep.kept:
            return materials.palettes.items[mixed(edge.probeHash(SitePart.line), PALETTE_SALT) % materials.palettes.count];
        case Upkeep.abandoned:
            return materials.abandoned;
    }
}

void lit(Turtle frame, Upkeep upkeep, Material light, Box area, Rhythm rhythm = EVERY_HEIGHT) {
    final switch (upkeep) {
        case Upkeep.kept:
            frame.paint(light, area, rhythm);
            break;
        case Upkeep.abandoned:
            break;
    }
}

int pickIn(ulong rolled, Span span) {
    return span.low + cast(int)(rolled % cast(ulong)(span.high - span.low + 1));
}

void graffiti(Turtle frame, ulong hash, int wall, Span height, Span along, ref const Materials materials) {
    ulong rolled = mixed(hash, GRAFFITI_SALT);
    Material color = materials.graffiti.items[(rolled >> 16) % materials.graffiti.count];
    int y = pickIn(rolled >> 8, height);
    int z = pickIn(rolled, Span(along.low, along.high - GRAFFITI_LENGTH + 1));
    frame.paint(color, boxOf(Span(wall, wall), Span(y, y), Span(z, z + GRAFFITI_LENGTH - 1)));
}

int bedOf(Depth depth) {
    final switch (depth) {
        case Depth.deep:
            return DEEP_BED;
        case Depth.shallow:
            return SHALLOW_BED;
    }
}

int hallTopOf(Depth depth) {
    final switch (depth) {
        case Depth.deep:
            return UNDER_STREET - 1;
        case Depth.shallow:
            return UNDER_STREET;
    }
}

int pillarTopOf(Depth depth, int z) {
    final switch (depth) {
        case Depth.deep:
            if (z >= MEZZANINE_ALONG.low && z <= MEZZANINE_ALONG.high) {
                return MEZZANINE_FLOOR - 1;
            } else {
                return hallTopOf(depth);
            }
        case Depth.shallow:
            return hallTopOf(depth);
    }
}

int platformRiseOf(Depth depth) {
    final switch (depth) {
        case Depth.deep:
            return DEEP_PLATFORM;
        case Depth.shallow:
            return SHALLOW_PLATFORM;
    }
}

int arrivalOf(Depth depth) {
    final switch (depth) {
        case Depth.deep:
            return MEZZANINE_FLOOR + 1;
        case Depth.shallow:
            return SHALLOW_BED + SHALLOW_PLATFORM + 1;
    }
}

int clearingAt(ref const End end) {
    if (end.isClosed()) {
        return SHELL_END;
    } else {
        return 0;
    }
}

int topNear(ref const End end, Depth depth, int top) {
    if (depth == Depth.deep && end.isCrossed() && end.across == Depth.shallow) {
        return CROSSED_TOP;
    } else {
        return top;
    }
}

void clearBore(Turtle edge, Span along, int bed, int top) {
    if (along.low <= along.high) {
        edge.paint(Material.none, boxOf(BORE, Span(bed + 1, top), along));
    }
}

bool isContinued(ref const End end) {
    return end.marks.has(EndMark.onward) && !end.isClosed() && !end.isCrossed() && stopOf(end.frame.forward(-1), end.blocks.tuning) == Stop.station;
}

Span stationOf(ref const End start, ref const End finish, int last) {
    Span walls = STATION_ALONG;
    if (isContinued(start)) {
        walls.low = 0;
    }
    if (isContinued(finish)) {
        walls.high = last;
    }
    return walls;
}

Span insideOf(Span walls, int last) {
    Span inside = Span(walls.low + 1, walls.high - 1);
    if (walls.low == 0) {
        inside.low = 0;
    }
    if (walls.high == last) {
        inside.high = last;
    }
    return inside;
}

void subway(Turtle edge, ref const End start, ref const End finish) {
    const(Blocks)* blocks = start.blocks;
    Depth depth = depthOf(edge, blocks.tuning);
    Stop stop = stopOf(edge, blocks.tuning);
    Upkeep upkeep = upkeepOf(edge, blocks.tuning);
    StationPalette palette = paletteOf(edge, upkeep, blocks.materials);
    int bed = bedOf(depth);
    int last = edge.edgeCells() - 1;
    Span along = Span(clearingAt(start), last - clearingAt(finish));
    Span walls = Span(higherOf(along.low, SHELL_END), lowerOf(along.high, last - SHELL_END));
    Span station = stationOf(start, finish, last);
    edge.paint(blocks.materials.tunnel, boxOf(BORE_SHELL, Span(bed, lowerOf(bed + LEVEL, UNDER_STREET)), walls));
    final switch (stop) {
        case Stop.passing:
            break;
        case Stop.station:
            hall(edge, depth, station, insideOf(station, last), palette.wall);
            break;
    }
    int top = lowerOf(bed + LEVEL - 1, UNDER_STREET);
    clearBore(edge, Span(along.low, SHELL_END - 1), bed, topNear(start, depth, top));
    clearBore(edge, walls, bed, top);
    clearBore(edge, Span(last - SHELL_END + 1, along.high), bed, topNear(finish, depth, top));
    edge.paint(blocks.materials.ballast, boxOf(BORE, Span(bed, bed), along));
    edge.paint(blocks.materials.rail, boxOf(Span(TRACK.low, TRACK.low), Span(bed + 1, bed + 1), along));
    edge.paint(blocks.materials.rail, boxOf(Span(TRACK.high, TRACK.high), Span(bed + 1, bed + 1), along));
    railCrossing(edge, start, depth, bed);
    railCrossing(reversed(edge), finish, depth, bed);
    final switch (stop) {
        case Stop.passing:
            bore(edge, depth, walls, upkeep, *blocks);
            lineEnd(start, depth);
            lineEnd(finish, depth);
            break;
        case Stop.station:
            fittings(edge, depth, insideOf(station, last), palette, upkeep, blocks.materials);
            stationEnd(start, depth, upkeep);
            stationEnd(finish, depth, upkeep);
            break;
    }
}

void railCrossing(Turtle frame, ref const End end, Depth depth, int bed) {
    if (!end.isClosed() && end.isCrossed() && end.across == depth) {
        frame.paint(end.blocks.materials.rail, boxOf(Span(TRACK.low + 1, TRACK.high - 1), Span(bed + 1, bed + 1), Span(TRACK.high, TRACK.high)));
    }
}

void bore(Turtle edge, Depth depth, Span walls, Upkeep upkeep, ref const Blocks blocks) {
    int bed = bedOf(depth);
    int top = lowerOf(bed + LEVEL - 1, UNDER_STREET);
    ulong hash = edge.probeHash(SitePart.edge);
    lit(edge, upkeep, blocks.materials.boreLight, boxOf(TRACK_LAMPS, Span(top, top), BORE_LAMP));
    Turtle[2] sides = [edge, reversed(edge)];
    foreach (frame; sides) {
        ulong side = mixed(hash, frame.probeHash(SitePart.vertex));
        graffiti(frame, side, BORE_SHELL.high, Span(bed + 1, top), walls, blocks.materials);
        Material signal = blocks.materials.go;
        if (roll(side, SIGNAL_SALT) < STOP_SHARE) {
            signal = blocks.materials.stop;
        }
        frame.paint(signal, boxOf(Span(BORE_SHELL.high, BORE_SHELL.high), Span(bed + SIGNAL_RISE, bed + SIGNAL_RISE), Span(walls.low + 1, walls.low + 1)));
        if (roll(side, NICHE_SALT) < blocks.tuning.nicheOdds) {
            niche(frame, bed, upkeep, blocks.materials);
        }
    }
    if (roll(hash, FLOOD_SALT) < blocks.tuning.floodOdds) {
        edge.paint(blocks.materials.water, boxOf(Span(TRACK.low + 1, TRACK.high - 1), Span(bed + 1, bed + 1), walls));
    } else if (roll(hash, TRAIN_SALT) < blocks.tuning.trainOdds) {
        car(edge, bed, blocks.materials);
    }
}

void niche(Turtle frame, int bed, Upkeep upkeep, ref const Materials materials) {
    Span deep = Span(BORE_SHELL.high, BORE_SHELL.high + NICHE_DEPTH - 1);
    frame.paint(materials.tunnel, boxOf(deep, Span(bed, bed), NICHE_ALONG));
    frame.paint(Material.none, boxOf(deep, Span(bed + 1, bed + NICHE_HEIGHT), NICHE_ALONG));
    lit(frame, upkeep, materials.tunnelLight, boxOf(Span(deep.high, deep.high), Span(bed + NICHE_HEIGHT + 1, bed + NICHE_HEIGHT + 1), Span(NICHE_ALONG.low, NICHE_ALONG.low)));
}

void car(Turtle edge, int bed, ref const Materials materials) {
    Span windows = Span(bed + CAR_FLOOR + 1, bed + CAR_ROOF - 1);
    edge.paint(materials.car, boxOf(TRACK, Span(bed + CAR_FLOOR, bed + CAR_ROOF), CAR));
    edge.paint(materials.window, boxOf(Span(TRACK.low, TRACK.low), windows, CAR_WINDOWS));
    edge.paint(materials.window, boxOf(Span(TRACK.high, TRACK.high), windows, CAR_WINDOWS));
    edge.paint(Material.none, boxOf(Span(TRACK.low + 1, TRACK.high - 1), windows, Span(CAR.low + 1, CAR.high - 1)));
}

void hall(Turtle edge, Depth depth, Span walls, Span inside, Material wall) {
    int bed = bedOf(depth);
    edge.paint(wall, boxOf(STATION_WALLS, Span(bed, UNDER_STREET), walls));
    edge.paint(Material.none, boxOf(HALL, Span(bed + 1, hallTopOf(depth)), inside));
}

void fittings(Turtle edge, Depth depth, Span inside, StationPalette palette, Upkeep upkeep, ref const Materials materials) {
    int bed = bedOf(depth);
    int platform = bed + platformRiseOf(depth);
    foreach (side; PLATFORMS) {
        edge.paint(materials.platform, boxOf(side, Span(bed, platform), inside));
    }
    foreach (rim; RIMS) {
        edge.paint(materials.platformEdge, boxOf(rim, Span(platform, platform), inside));
    }
    final switch (depth) {
        case Depth.deep:
            foreach (wall; WALLS) {
                edge.paint(palette.band, boxOf(wall, Span(bed + 4, bed + 4), inside));
                edge.paint(palette.band, boxOf(wall, Span(MEZZANINE_FLOOR + 2, MEZZANINE_FLOOR + 2), inside));
            }
            edge.paint(materials.stationCeiling, boxOf(HALL, Span(UNDER_STREET, UNDER_STREET), inside));
            lit(edge, upkeep, materials.tunnelLight, boxOf(TRACK_LAMPS, Span(UNDER_STREET, UNDER_STREET), inside), Rhythm(LAMP_EVERY, inside.low, 1));
            edge.paint(materials.mezzanine, boxOf(HALL, Span(MEZZANINE_FLOOR, MEZZANINE_FLOOR), MEZZANINE_ALONG));
            lit(edge, upkeep, materials.tunnelLight, boxOf(TRACK_LAMPS, Span(MEZZANINE_FLOOR, MEZZANINE_FLOOR), MEZZANINE_LAMPS));
            break;
        case Depth.shallow:
            foreach (wall; WALLS) {
                edge.paint(palette.band, boxOf(wall, Span(platform + 2, platform + 2), inside));
                lit(edge, upkeep, materials.tunnelLight, boxOf(wall, Span(UNDER_STREET, UNDER_STREET), inside), Rhythm(LAMP_EVERY, inside.low, 1));
            }
            break;
    }
    stationHalf(edge, depth, palette, upkeep, materials);
    stationHalf(reversed(edge), depth, palette, upkeep, materials);
}

void furnish(Turtle frame, Depth depth, StationPalette palette, ref const Materials materials) {
    int standing = bedOf(depth) + platformRiseOf(depth) + 1;
    frame.paint(materials.bench, boxOf(Span(PILLAR, PILLAR), Span(standing, standing), BENCH_ALONG));
    frame.paint(palette.trim, boxOf(Span(PILLAR, PILLAR), Span(standing, standing), Span(BIN_ALONG, BIN_ALONG)));
    int wall = WALLS[0].low;
    Span rows = Span(standing + TABLET_RISE, standing + TABLET_RISE + 1);
    frame.paint(materials.tablet, boxOf(Span(wall, wall), rows, TABLET_ALONG));
    ulong rolled = mixed(frame.probeHash(SitePart.edge), TABLET_SALT);
    int y = pickIn(rolled >> 8, rows);
    frame.paint(materials.letter, boxOf(Span(wall, wall), Span(y, y), TABLET_ALONG), Rhythm(LETTER_EVERY, pickIn(rolled, Span(0, LETTER_EVERY - 1)), 1));
}

void litter(Turtle frame, Depth depth, ref const Materials materials) {
    int standing = bedOf(depth) + platformRiseOf(depth) + 1;
    ulong hash = frame.probeHash(SitePart.vertex);
    Span inside = Span(STATION_ALONG.low + 1, STATION_ALONG.high - 1);
    foreach (pile; 0 .. RUBBLE_PILES) {
        ulong rolled = mixed(hash, RUBBLE_SALT + pile);
        int x = pickIn(rolled >> 8, Span(PLATFORMS[0].low, PILLAR));
        int z = pickIn(rolled, inside);
        frame.paint(materials.rubble, boxOf(Span(x, x), Span(standing, standing), Span(z, z)));
    }
    graffiti(frame, hash, WALLS[0].low, Span(standing, standing + TABLET_RISE + 1), inside, materials);
}

void stationHalf(Turtle frame, Depth depth, StationPalette palette, Upkeep upkeep, ref const Materials materials) {
    int bed = bedOf(depth);
    final switch (upkeep) {
        case Upkeep.kept:
            furnish(frame, depth, palette, materials);
            break;
        case Upkeep.abandoned:
            litter(frame, depth, materials);
            break;
    }
    foreach (z; PILLARS) {
        frame.paint(palette.trim, boxOf(Span(PILLAR, PILLAR), Span(bed + platformRiseOf(depth) + 1, pillarTopOf(depth, z)), Span(z, z)));
    }
    final switch (depth) {
        case Depth.deep:
            Span opening = Span(MEZZANINE_STAIR_TOP + 1, MEZZANINE_STAIR_TOP + MEZZANINE_STEPS);
            frame.paint(Material.none, boxOf(MEZZANINE_STAIR, Span(MEZZANINE_FLOOR, MEZZANINE_FLOOR), opening));
            foreach (step; 1 .. MEZZANINE_STEPS + 1) {
                int z = MEZZANINE_STAIR_TOP + step;
                frame.paint(materials.platform, boxOf(MEZZANINE_STAIR, Span(bed + 2, MEZZANINE_FLOOR - step), Span(z, z)));
            }
            frame.paint(materials.railing, boxOf(Span(MEZZANINE_STAIR.low - 1, MEZZANINE_STAIR.low - 1), Span(MEZZANINE_FLOOR + 1, MEZZANINE_FLOOR + 1), opening));
            break;
        case Depth.shallow:
            break;
    }
}

RoomTag subwayRoomAt(Turtle vertex, ref const Root root) {
    RoomTag found;
    if (isOnPlane(vertex)) {
        Turtle edge = upwardFrom(vertex).pitchDown();
        uint index = 0;
        while (index < AROUND && !found.exists) {
            found = subwayAlong(edge, root);
            edge = edge.right();
            index += 1;
        }
    }
    return found;
}

RoomTag subwayAlong(Turtle edge, ref const Root root) {
    Spot at = edge.probeSpot();
    int half = edge.edgeCells() / 2;
    if (!isWithin(at.x, STATION_WALLS) || !isWithin(at.y, Span(DEEP_BED, UNDER_STREET)) || !isWithin(at.z, Span(0, half)) || !probeStreet(edge, root)) {
        return RoomTag.init;
    } else {
        Depth depth = depthOf(edge, root.tuning);
        int bed = bedOf(depth);
        int last = edge.edgeCells() - 1;
        End start = endAt(edge, root);
        End finish = endAt(reversed(edge), root);
        if (stopOf(edge, root.tuning) == Stop.station && isWithin(at.x, HALL) && isWithin(at.y, Span(bed + 1, hallTopOf(depth))) && isWithin(at.z, stationOf(start, finish, last))) {
            return RoomTag.of(STATION_AREA);
        } else if (isWithin(at.x, BORE) && isWithin(at.y, Span(bed + 1, lowerOf(bed + LEVEL - 1, UNDER_STREET)))) {
            return RoomTag.of(SUBWAY_AREA);
        } else {
            return RoomTag.init;
        }
    }
}

bool isOpenStation(Turtle edge, ref const Tuning tuning) {
    return stopOf(edge, tuning) == Stop.station && upkeepOf(edge, tuning) == Upkeep.kept;
}

bool isStationBeside(ref const End end) {
    return (end.marks.has(EndMark.right) && isOpenStation(end.frame.right(), end.blocks.tuning)) || (end.marks.has(EndMark.left) && isOpenStation(end.frame.left(), end.blocks.tuning));
}

bool isCornerYielded(ref const End end, Depth depth) {
    if (!end.isCrossed() || end.across != depth || !isStationBeside(end)) {
        return false;
    } else {
        ulong own = end.frame.probeHash(SitePart.line);
        ulong across = end.frame.right().probeHash(SitePart.line);
        if (roll(end.frame.probeHash(SitePart.vertex), CORNER_SALT) < CORNER_ODDS) {
            return own > across;
        } else {
            return own < across;
        }
    }
}

void stationEnd(ref const End end, Depth depth, Upkeep upkeep) {
    final switch (upkeep) {
        case Upkeep.kept:
            if (!end.isClosed() && !end.isTransfer(depth) && !isCornerYielded(end, depth)) {
                entrance(end.frame, depth, end.blocks.materials);
            }
            break;
        case Upkeep.abandoned:
            break;
    }
}

void entrance(Turtle frame, Depth depth, ref const Materials materials) {
    int arrival = arrivalOf(depth);
    int steps = 1 - arrival;
    foreach (step; 1 .. steps + 1) {
        int z = ENTRANCE_TOP + step;
        frame.paint(materials.platform, boxOf(ENTRANCE, Span(arrival - 1, -step), Span(z, z)));
        frame.paint(Material.none, boxOf(ENTRANCE, Span(1 - step, 0), Span(z, z)));
    }
    int beyond = ENTRANCE_TOP + steps + 1;
    frame.paint(materials.entrance, boxOf(Span(ENTRANCE.low - 1, ENTRANCE.low - 1), Span(0, 0), Span(ENTRANCE_TOP + 1, beyond - 1)));
    frame.paint(materials.entrance, boxOf(Span(ENTRANCE.high + 1, ENTRANCE.high + 1), Span(1, 1), Span(ENTRANCE_TOP, beyond)));
    frame.paint(materials.entrance, boxOf(ENTRANCE, Span(1, 1), Span(beyond, beyond)));
    frame.paint(materials.entrance, boxOf(Span(ENTRANCE.high + 1, ENTRANCE.high + 1), Span(1, POST_TOP - 1), Span(ENTRANCE_TOP, ENTRANCE_TOP)));
    frame.paint(materials.tunnelLight, boxOf(Span(ENTRANCE.high + 1, ENTRANCE.high + 1), Span(POST_TOP, POST_TOP), Span(ENTRANCE_TOP, ENTRANCE_TOP)));
}

Cell doorCellOf(Turtle down, ulong street) {
    if (down.right().probeHash(SitePart.edge) == street) {
        return Cell(PORT - 1, 0);
    } else if (down.left().probeHash(SitePart.edge) == street) {
        return Cell(-PORT, -1);
    } else if (down.pitchUp().probeHash(SitePart.edge) == street) {
        return Cell(-1, PORT - 1);
    } else {
        return Cell(0, -PORT);
    }
}

bool isIn(Tread tread, Cell cell) {
    return cell.x >= tread.x.low && cell.x <= tread.x.high && cell.y >= tread.y.low && cell.y <= tread.y.high;
}

int treadFacing(Flight flight, Cell cell) {
    int index = 0;
    while (index < WELL_TREADS && !isIn(wound(wellTreadAt(index), flight.winding), cell)) {
        index += 1;
    }
    return index;
}

int doorFloorOf(int tread, int bore) {
    int below = floorMod(tread + bore, WELL_TREADS);
    if (bore - below >= DEEP_BED) {
        return bore - below;
    } else {
        return bore + WELL_TREADS - below;
    }
}

void wellDoor(Turtle frame, Depth depth, Material platform) {
    int bore = bedOf(depth) + 1;
    Flight flight = flightAt(frame.pitchDown());
    int door = doorFloorOf(treadFacing(flight, doorCellOf(flight.frame, frame.probeHash(SitePart.edge))), bore);
    frame.paint(Material.none, boxOf(DOOR, Span(door, door + DOOR_HEIGHT - 1), Span(DOOR_Z, DOOR_Z)));
    int step = 1;
    int floor = door;
    while (floor != bore) {
        if (floor > bore) {
            floor -= 1;
        } else {
            floor += 1;
        }
        int z = DOOR_Z + step;
        if (floor > bore) {
            frame.paint(platform, boxOf(DOOR, Span(bore, floor - 1), Span(z, z)));
        }
        frame.paint(Material.none, boxOf(DOOR, Span(floor, floor + DOOR_HEIGHT - 1), Span(z, z)));
        step += 1;
    }
}

void lineEnd(ref const End end, Depth depth) {
    const(Materials)* materials = &end.blocks.materials;
    if (end.isTransfer(depth)) {
        final switch (depth) {
            case Depth.deep:
                transfer(end.frame, *materials);
                break;
            case Depth.shallow:
                break;
        }
    } else if (end.marks.has(EndMark.port)) {
        wellDoor(end.frame, depth, materials.platform);
    } else if (!end.isClosed() && !end.isCrossed() && !end.marks.has(EndMark.onward)) {
        int bed = bedOf(depth);
        end.frame.paint(materials.pillar, boxOf(TRACK, Span(bed + 1, bed + 2), Span(1, 1)));
    }
}

void transfer(Turtle frame, ref const Materials materials) {
    int bottom = TRANSFER_TOP + TRANSFER_STEPS;
    frame.paint(materials.stationWall, boxOf(Span(TRANSFER.low, TRANSFER.high + 1), Span(DEEP_BED, UNDER_STREET), Span(TRANSFER_TOP, bottom + TRANSFER_LANDING + 1)));
    frame.paint(materials.tunnelLight, boxOf(Span(TRANSFER.high + 1, TRANSFER.high + 1), Span(SHALLOW_BED - 1, SHALLOW_BED - 1), Span(bottom - 2, bottom - 2)));
    frame.paint(materials.transfer, boxOf(TRANSFER, Span(SHALLOW_BED, SHALLOW_BED), Span(0, TRANSFER_TOP)));
    frame.paint(Material.none, boxOf(TRANSFER, Span(SHALLOW_BED + 1, SHALLOW_BED + HEADROOM), Span(0, TRANSFER_TOP)));
    foreach (step; 1 .. TRANSFER_STEPS + 1) {
        int z = TRANSFER_TOP + step;
        int top = SHALLOW_BED - step;
        if (top > DEEP_BED) {
            frame.paint(materials.transfer, boxOf(TRANSFER, Span(DEEP_BED + 1, top), Span(z, z)));
        }
        frame.paint(Material.none, boxOf(TRANSFER, Span(top + 1, top + HEADROOM), Span(z, z)));
    }
    frame.paint(Material.none, boxOf(TRANSFER, Span(DEEP_BED + 1, DEEP_BED + HEADROOM), Span(bottom + 1, bottom + TRANSFER_LANDING)));
}
