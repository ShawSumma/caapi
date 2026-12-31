module plugins.ship.rooms;

import base.maybe : MaybeIndex;
import common.material : Material;
import common.worldgen.site : Rhythm, SitePart, Span;
import plugins.ship.materials : Materials, Trim, trimOf;
import plugins.ship.plan : CabinKind, DeckUse;
import plugins.turtle.turtle : Turtle, at, boxOf, centered, negated;

enum Room : ubyte {
    none,
    observation,
    relay,
    postings,
    commons,
    clinic,
    galley,
    laundry,
    teaching,
    portCommon,
    trainer,
    allocation,
    medicalBay,
    stores,
    ringCommon,
    flightDeck,
    lavatory,
    council,
    noticeBoard,
    greensRacks,
    machineShop,
    pumpHall,
    archiveOffice,
    readingRoom,
    deepStorage,
    anchorGallery,
    assemblyTrack,
    gym,
    waterReclaim,
    powerRoom,
    lounge,
    foundry,
    laboratory,
    workshop,
    landing,
}

enum size_t ROOM_SIGNS = Room.max + 1;

struct Placed {
    CabinKind kind;
    ubyte deck;
    ubyte within;
    Room room;
}

MaybeIndex!uint placedAt(const(Placed)[] rows, CabinKind kind, int deck, int within) {
    uint index = 0;
    while (index < rows.length && !(rows[index].kind == kind && rows[index].deck == deck && rows[index].within == within)) {
        index += 1;
    }
    if (index < rows.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

immutable Placed[42] ROOMS = [
    Placed(CabinKind.light, 4, 5, Room.laboratory),
    Placed(CabinKind.middle, 4, 5, Room.workshop),
    Placed(CabinKind.light, 4, 8, Room.powerRoom),
    Placed(CabinKind.middle, 4, 4, Room.powerRoom),
    Placed(CabinKind.heavy, 3, 7, Room.powerRoom),
    Placed(CabinKind.light, 1, 0, Room.observation),
    Placed(CabinKind.light, 1, 2, Room.relay),
    Placed(CabinKind.light, 1, 5, Room.postings),
    Placed(CabinKind.light, 2, 0, Room.lavatory),
    Placed(CabinKind.light, 2, 2, Room.commons),
    Placed(CabinKind.light, 2, 8, Room.galley),
    Placed(CabinKind.light, 3, 0, Room.lavatory),
    Placed(CabinKind.light, 3, 2, Room.laundry),
    Placed(CabinKind.light, 3, 7, Room.teaching),
    Placed(CabinKind.light, 4, 2, Room.trainer),
    Placed(CabinKind.light, 4, 7, Room.stores),
    Placed(CabinKind.light, 4, 9, Room.allocation),
    Placed(CabinKind.light, 4, 10, Room.medicalBay),
    Placed(CabinKind.light, 5, 2, Room.ringCommon),
    Placed(CabinKind.light, 5, 7, Room.flightDeck),
    Placed(CabinKind.middle, 1, 2, Room.council),
    Placed(CabinKind.middle, 1, 3, Room.noticeBoard),
    Placed(CabinKind.middle, 1, 8, Room.lounge),
    Placed(CabinKind.middle, 2, 0, Room.lavatory),
    Placed(CabinKind.middle, 2, 4, Room.galley),
    Placed(CabinKind.middle, 2, 7, Room.greensRacks),
    Placed(CabinKind.middle, 3, 0, Room.lavatory),
    Placed(CabinKind.middle, 3, 4, Room.laundry),
    Placed(CabinKind.middle, 3, 7, Room.teaching),
    Placed(CabinKind.middle, 4, 2, Room.pumpHall),
    Placed(CabinKind.middle, 4, 3, Room.archiveOffice),
    Placed(CabinKind.middle, 4, 8, Room.deepStorage),
    Placed(CabinKind.heavy, 1, 2, Room.anchorGallery),
    Placed(CabinKind.heavy, 1, 4, Room.galley),
    Placed(CabinKind.heavy, 2, 0, Room.lavatory),
    Placed(CabinKind.heavy, 2, 2, Room.assemblyTrack),
    Placed(CabinKind.heavy, 2, 3, Room.assemblyTrack),
    Placed(CabinKind.heavy, 2, 5, Room.foundry),
    Placed(CabinKind.heavy, 2, 7, Room.gym),
    Placed(CabinKind.heavy, 3, 2, Room.waterReclaim),
    Placed(CabinKind.heavy, 3, 3, Room.stores),
    Placed(CabinKind.heavy, 3, 10, Room.pumpHall),
];

Room roomAt(CabinKind kind, int deck, int within) {
    MaybeIndex!uint placed = placedAt(ROOMS[], kind, deck, within);
    if (placed.exists) {
        return ROOMS[placed.value].room;
    } else {
        return Room.none;
    }
}

immutable Room[7] MEETING_ROOMS = [Room.lounge, Room.commons, Room.greensRacks, Room.readingRoom, Room.postings, Room.council, Room.portCommon];
immutable Room[7] WORKING_ROOMS = [Room.clinic, Room.machineShop, Room.medicalBay, Room.allocation, Room.gym, Room.pumpHall, Room.trainer];
immutable Room[5] STORING_ROOMS = [Room.stores, Room.archiveOffice, Room.waterReclaim, Room.deepStorage, Room.laundry];

Room pickedOf(const(Room)[] rooms, ulong cabin, int within) {
    return rooms[cast(size_t)((cabin + within) % rooms.length)];
}

Room roomByUse(DeckUse use, int within, ulong cabin) {
    final switch (use) {
        case DeckUse.meeting:
            return pickedOf(MEETING_ROOMS[], cabin, within);
        case DeckUse.housing:
            return Room.none;
        case DeckUse.working:
            return pickedOf(WORKING_ROOMS[], cabin, within);
        case DeckUse.storing:
            return pickedOf(STORING_ROOMS[], cabin, within);
    }
}

enum int CIRCUIT_HEIGHT = 2;
enum int SPIN_ALONG = 3;
enum int LEVER_ALONG = 6;
enum int LAMPS_FROM = 9;
enum int CIRCUIT_LAST = 18;

enum int AISLE = 2;
enum int CORRIDOR_HALF = 3;
enum Span EVEN_DOOR = Span(-3, -2);
enum int ROOM_HEIGHT = 3;
enum int LOW = 1;
enum int TALL = 2;
enum int FULL = ROOM_HEIGHT;

struct Floor {
    Turtle site;
    int floor;
    Trim trim;

    Span rise(int height) {
        return Span(floor + 1, floor + height);
    }

    void put(Material material, Span x, Span z, int height) {
        site.paint(material, boxOf(x, rise(height), z));
    }

    void row(Material material, Span x, Span z, int height, int pitch, int run) {
        site.paint(material, boxOf(x, rise(height), z), Rhythm(pitch, 0, run));
    }

    void both(Material material, Span x, Span z, int height) {
        put(material, x, z, height);
        put(material, negated(x), z, height);
    }

    void bothRows(Material material, Span x, Span z, int height, int pitch, int run) {
        row(material, x, z, height, pitch, run);
        row(material, negated(x), z, height, pitch, run);
    }

    void panel(Material material, Span x, Span y, Span z) {
        site.paint(material, boxOf(x, Span(floor + y.low, floor + y.high), z));
    }
}

void endWalls(Floor room, ref const Materials materials) {
    Span column = room.site.column();
    int last = room.site.edgeCells() - 1;
    foreach (z; [0, last]) {
        foreach (x; [Span(column.low + 1, -AISLE - 1), Span(AISLE, column.high - 1)]) {
            room.put(room.trim.paper, x, at(z), FULL);
            room.put(room.trim.furniture, x, at(z), LOW);
        }
        foreach (x; [at(-AISLE - 1), at(AISLE)]) {
            room.put(room.trim.metal, x, at(z), FULL);
        }
    }
    Material crop = cropOf(room, materials);
    Span along = Span(1, last - 1);
    foreach (x; [at(column.low + 1), at(column.high - 1)]) {
        room.site.paint(room.trim.metal, boxOf(x, room.rise(FULL), along), Rhythm(RIB_EVERY, RIB_FROM, 1));
        room.site.paint(room.trim.seat, boxOf(x, room.rise(LOW), along), Rhythm(RIB_EVERY, BENCH_FROM, BENCH_RUN));
        room.site.paint(crop, boxOf(x, room.rise(TALL), along), Rhythm(RIB_EVERY, POT_FROM, 1));
        room.site.paint(materials.soil, boxOf(x, room.rise(LOW), along), Rhythm(RIB_EVERY, POT_FROM, 1));
    }
}

Span doorOf(int border) {
    if (border % 2 == 0) {
        return EVEN_DOOR;
    } else {
        return negated(EVEN_DOOR);
    }
}

void doorway(Floor room, int z, Span door) {
    room.put(room.trim.paper, centered(CORRIDOR_HALF), at(z), FULL);
    room.put(Material.none, door, at(z), FULL);
}

void staggeredDoors(Floor room, int within) {
    doorway(room, 0, doorOf(within));
    doorway(room, room.site.edgeCells() - 1, doorOf(within + 1));
}

bool isShop(Room room) {
    return room == Room.laboratory || room == Room.workshop;
}

bool hasDoors(Room room) {
    return room != Room.landing && room != Room.assemblyTrack && !isShop(room);
}

int besideDoor(Span door) {
    if (door.low < 0) {
        return door.high + 1;
    } else {
        return door.low - 1;
    }
}

void doorSign(Floor room, int z, Span door, Room beyond, ref const Materials materials) {
    room.panel(materials.roomSigns.slice()[beyond], at(besideDoor(door)), at(TALL), at(z));
}

void shopFloor(Floor room, const(Material)[] pieces, ref const Materials materials) {
    foreach (index, piece; pieces) {
        room.put(piece, at(SHOP_X), at(SHOP_START + cast(int) index * SHOP_SPACING), LOW);
    }
    Span along = Span(0, room.site.edgeCells() - 1);
    int wall = room.site.column().high - 1;
    room.site.paint(materials.locker, boxOf(at(wall), room.rise(TALL), along), Rhythm(SHOP_SPACING, SHOP_START, SHOP_LOCKERS));
    room.site.paint(room.trim.furniture, boxOf(Span(SHOP_COUNTER, SHOP_COUNTER + 1), room.rise(LOW), along), Rhythm(COUNTER_EVERY, SHOP_START, SHOP_SPACING));
    room.site.paint(room.trim.seat, boxOf(at(SHOP_COUNTER + 2), room.rise(LOW), along), Rhythm(COUNTER_EVERY, SHOP_START + 1, SHOP_LOCKERS));
}

enum int COUNTER_EVERY = 8;
enum int SHOP_X = -6;
enum int SHOP_START = 4;
enum int SHOP_SPACING = 5;
enum int SHOP_LOCKERS = 2;
enum int SHOP_COUNTER = 5;

Material cropOf(Floor room, ref const Materials materials) {
    return materials.crops.slice()[room.site.probeHash(SitePart.edge) % materials.crops.count];
}

void furnishRoom(Turtle site, int floor, Room which, CabinKind kind, Material spinControl, ref const Materials materials) {
    Floor room = Floor(site, floor, trimOf(kind, materials));
    int wall = site.column().high - 1;
    Span inner = Span(1, site.edgeCells() - 2);
    final switch (which) {
        case Room.none:
            break;
        case Room.observation:
            endWalls(room, materials);
            room.bothRows(room.trim.metal, Span(5, 6), Span(5, 12), LOW, 7, 1);
            room.put(room.trim.furniture, Span(4, 7), Span(15, 17), LOW);
            room.both(room.trim.furniture, Span(3, wall), at(21), FULL);
            room.put(room.trim.metal, Span(-wall - 1, -wall), Span(2, 4), TALL);
            room.panel(materials.window, at(site.column().low), Span(1, FULL), inner);
            room.row(room.trim.seat, at(-wall + 1), Span(6, 19), LOW, 5, 3);
            planters(room, at(-wall - 1), Span(6, 19), materials);
            room.panel(materials.pamphlet, at(5), at(TALL), at(16));
            break;
        case Room.relay:
            endWalls(room, materials);
            room.row(room.trim.metal, at(wall), Span(4, 19), LOW, 5, 2);
            room.row(room.trim.seat, at(wall - 2), Span(4, 19), LOW, 5, 1);
            room.put(room.trim.furniture, at(-wall - 1), Span(8, 15), FULL);
            room.panel(materials.window, Span(3, 4), at(0), Span(2, 3));
            break;
        case Room.postings:
            endWalls(room, materials);
            room.put(room.trim.furniture, at(4), Span(4, 19), LOW);
            room.panel(room.trim.paper, at(wall), at(2), Span(8, 15));
            room.row(materials.pamphlet, at(4), Span(5, 18), TALL, 6, 1);
            room.row(room.trim.furniture, at(4), Span(5, 18), LOW, 6, 1);
            room.row(materials.locker, at(-wall - 1), Span(3, 20), TALL, 3, 2);
            room.row(room.trim.seat, at(-7), Span(5, 18), LOW, 4, 3);
            break;
        case Room.commons:
            endWalls(room, materials);
            room.both(room.trim.furniture, Span(5, 6), Span(4, 19), LOW);
            room.bothRows(room.trim.seat, at(8), Span(4, 19), LOW, 2, 1);
            room.panel(room.trim.paper, at(wall), Span(2, 3), Span(6, 17));
            room.panel(materials.pamphlet, at(5), at(TALL), at(8));
            room.panel(materials.pamphlet, at(-6), at(TALL), at(14));
            planters(room, at(-wall - 1), Span(4, 19), materials);
            break;
        case Room.clinic:
            endWalls(room, materials);
            room.row(room.trim.seat, at(4), Span(4, 17), LOW, 2, 1);
            room.row(room.trim.seat, at(7), Span(4, 17), LOW, 2, 1);
            room.put(room.trim.furniture, Span(4, 6), at(20), LOW);
            room.put(materials.hull, at(-6), inner, FULL);
            room.put(Material.none, at(-6), Span(6, 7), FULL);
            room.row(room.trim.paper, Span(-wall - 1, -wall), Span(3, 18), LOW, 6, 4);
            stations(room, materials.lightShop.slice(), wall, 9);
            break;
        case Room.galley:
            endWalls(room, materials);
            room.both(room.trim.furniture, at(wall), inner, LOW);
            room.row(room.trim.metal, at(-wall - 1), Span(5, 18), TALL, 6, 2);
            room.put(room.trim.furniture, Span(4, 6), Span(8, 15), LOW);
            room.row(room.trim.seat, at(3), Span(8, 15), LOW, 2, 1);
            room.put(materials.middleShop.at(1), at(wall), at(6), LOW);
            room.put(materials.tank, at(wall), Span(10, 12), LOW);
            room.row(materials.locker, at(wall), Span(16, 21), LOW, 2, 1);
            break;
        case Room.laundry:
            endWalls(room, materials);
            room.bothRows(room.trim.metal, Span(wall - 1, wall), Span(3, 20), TALL, 3, 2);
            room.put(room.trim.furniture, Span(4, 5), Span(9, 14), LOW);
            room.put(materials.window, Span(-7, -5), Span(8, 15), LOW);
            room.put(materials.tank, at(-6), Span(9, 14), LOW);
            room.put(room.trim.seat, Span(4, 5), Span(9, 10), TALL);
            break;
        case Room.teaching:
            endWalls(room, materials);
            room.bothRows(room.trim.furniture, Span(4, 8), Span(6, 18), LOW, 4, 1);
            room.bothRows(room.trim.seat, Span(4, 8), Span(4, 16), LOW, 4, 1);
            room.both(materials.hull, Span(3, wall), at(21), TALL);
            break;
        case Room.portCommon:
            endWalls(room, materials);
            room.panel(materials.window, at(site.column().low), Span(1, FULL), inner);
            room.row(room.trim.seat, Span(5, 6), Span(4, 19), LOW, 5, 3);
            room.panel(room.trim.paper, at(wall), at(2), Span(2, 3));
            break;
        case Room.trainer:
            endWalls(room, materials);
            room.put(room.trim.seat, at(5), at(8), LOW);
            room.put(room.trim.metal, at(7), at(8), LOW);
            room.put(room.trim.seat, at(5), at(14), LOW);
            room.put(materials.window, at(7), at(8), TALL);
            room.put(materials.window, at(7), at(14), TALL);
            site.paint(materials.track, boxOf(Span(-wall, -5), at(floor), inner));
            room.row(room.trim.metal, at(-wall - 1), inner, TALL, 5, 1);
            room.row(room.trim.seat, at(wall), Span(4, 19), LOW, 5, 3);
            break;
        case Room.allocation:
            endWalls(room, materials);
            room.row(room.trim.furniture, Span(5, 7), Span(5, 17), LOW, 6, 2);
            room.row(room.trim.furniture, at(-wall - 1), inner, FULL, 3, 2);
            room.row(materials.locker, at(-wall - 1), inner, LOW, 3, 2);
            room.row(room.trim.seat, at(6), Span(8, 17), LOW, 6, 1);
            room.row(materials.locker, at(wall), Span(4, 19), TALL, 5, 2);
            break;
        case Room.medicalBay:
            endWalls(room, materials);
            room.bothRows(room.trim.paper, Span(wall - 3, wall), Span(4, 19), LOW, 6, 2);
            room.both(room.trim.metal, at(wall), at(21), TALL);
            room.bothRows(room.trim.seat, at(wall), Span(4, 19), TALL, 6, 1);
            room.bothRows(materials.locker, at(wall), Span(7, 19), LOW, 6, 1);
            stations(room, materials.lightShop.slice(), 4, 3);
            break;
        case Room.stores:
            endWalls(room, materials);
            room.bothRows(room.trim.furniture, Span(4, 5), Span(3, 20), TALL, 4, 2);
            room.bothRows(room.trim.furniture, Span(8, wall), Span(3, 20), FULL, 4, 2);
            room.bothRows(materials.locker, at(8), Span(3, 20), LOW, 4, 1);
            room.bothRows(materials.locker, at(5), Span(4, 20), TALL, 4, 1);
            break;
        case Room.ringCommon:
            endWalls(room, materials);
            room.bothRows(room.trim.seat, at(4), Span(3, 20), LOW, 2, 1);
            room.bothRows(room.trim.seat, at(7), Span(3, 20), LOW, 2, 1);
            break;
        case Room.flightDeck:
            endWalls(room, materials);
            room.both(room.trim.metal, Span(3, 8), at(20), LOW);
            room.both(room.trim.seat, at(5), at(18), LOW);
            room.panel(materials.window, at(site.column().low), at(2), inner);
            room.panel(materials.window, at(site.column().high), at(2), inner);
            break;
        case Room.lavatory:
            endWalls(room, materials);
            room.row(room.trim.paper, at(wall), Span(4, 8), LOW, 4, 1);
            room.put(room.trim.seat, at(4), Span(12, 20), FULL);
            room.row(room.trim.metal, at(wall), Span(13, 19), FULL, 4, 1);
            room.put(room.trim.paper, at(-wall - 1), Span(11, 12), LOW);
            room.panel(materials.window, at(-wall - 1), Span(2, 3), Span(11, 12));
            break;
        case Room.powerRoom:
            endWalls(room, materials);
            room.panel(room.trim.metal, at(wall), Span(1, FULL), Span(SPIN_ALONG, CIRCUIT_LAST + 1));
            room.panel(spinControl, at(wall), at(CIRCUIT_HEIGHT), at(SPIN_ALONG));
            room.panel(materials.lever, at(wall), at(CIRCUIT_HEIGHT), at(LEVER_ALONG));
            room.panel(materials.wire, at(wall), at(CIRCUIT_HEIGHT), Span(LEVER_ALONG + 1, CIRCUIT_LAST));
            room.panel(materials.signalLamp, at(wall), at(CIRCUIT_HEIGHT - 1), Span(LAMPS_FROM, CIRCUIT_LAST));
            room.panel(materials.signalLamp, at(wall), at(CIRCUIT_HEIGHT + 1), Span(LAMPS_FROM, CIRCUIT_LAST));
            break;
        case Room.council:
            endWalls(room, materials);
            room.put(room.trim.furniture, Span(5, 7), Span(4, 19), LOW);
            room.row(room.trim.metal, at(4), Span(4, 19), LOW, 2, 1);
            room.row(room.trim.metal, at(8), Span(4, 19), LOW, 2, 1);
            room.row(materials.pamphlet, at(6), Span(4, 19), TALL, 6, 1);
            room.row(room.trim.furniture, at(6), Span(4, 19), LOW, 6, 1);
            room.row(room.trim.furniture, at(-7), Span(4, 19), TALL, 5, 3);
            break;
        case Room.noticeBoard:
            endWalls(room, materials);
            room.panel(room.trim.paper, at(wall), Span(2, 3), Span(5, 14));
            room.panel(materials.band, at(wall), Span(1, 3), Span(18, 20));
            room.row(room.trim.seat, at(-wall - 1), Span(4, 19), LOW, 4, 3);
            break;
        case Room.greensRacks:
            endWalls(room, materials);
            foreach (x; [at(wall), at(-wall - 1)]) {
                room.put(materials.soil, x, inner, LOW);
                room.panel(cropOf(room, materials), x, at(2), inner);
                room.row(room.trim.metal, x, inner, FULL, 7, 1);
            }
            break;
        case Room.machineShop:
            endWalls(room, materials);
            room.row(room.trim.metal, Span(4, 7), Span(4, 19), LOW, 5, 2);
            room.row(room.trim.metal, at(4), Span(4, 19), TALL, 5, 1);
            room.panel(room.trim.paper, at(-wall - 1), Span(1, 3), Span(6, 17));
            stations(room, materials.middleShop.slice(), -8, 5);
            room.row(materials.locker, at(wall), Span(4, 19), LOW, 4, 2);
            break;
        case Room.pumpHall:
            endWalls(room, materials);
            room.bothRows(room.trim.metal, Span(5, 7), Span(5, 19), TALL, 10, 4);
            room.bothRows(materials.tank, at(6), Span(6, 18), TALL, 10, 2);
            room.bothRows(materials.window, at(4), Span(6, 18), TALL, 10, 2);
            room.panel(room.trim.metal, at(6), at(FULL), inner);
            room.panel(room.trim.metal, at(-7), at(FULL), inner);
            room.both(materials.lever, at(wall), at(12), LOW);
            room.bothRows(room.trim.metal, at(wall), inner, FULL, 7, 1);
            break;
        case Room.archiveOffice:
            endWalls(room, materials);
            room.row(room.trim.furniture, Span(5, 7), Span(7, 17), LOW, 8, 2);
            room.row(materials.window, at(6), Span(7, 17), TALL, 8, 1);
            room.row(room.trim.furniture, at(-wall - 1), inner, FULL, 2, 1);
            room.row(materials.pamphlet, at(5), Span(7, 17), TALL, 8, 1);
            room.row(room.trim.furniture, at(5), Span(7, 17), LOW, 8, 1);
            room.row(room.trim.seat, at(8), Span(7, 17), LOW, 8, 1);
            room.row(room.trim.furniture, Span(-8, -7), inner, TALL, 5, 3);
            room.row(materials.locker, at(wall), Span(4, 19), TALL, 5, 2);
            break;
        case Room.readingRoom:
            endWalls(room, materials);
            room.bothRows(room.trim.furniture, at(wall), Span(3, 20), FULL, 3, 2);
            room.bothRows(materials.window, at(wall - 1), Span(3, 20), FULL, 3, 2);
            room.put(room.trim.furniture, Span(4, 6), Span(9, 14), LOW);
            room.row(room.trim.seat, at(7), Span(9, 14), LOW, 2, 1);
            room.panel(materials.pamphlet, at(5), at(TALL), at(10));
            room.put(materials.lightShop.slice()[$ - 1], at(-6), at(11), LOW);
            room.row(room.trim.seat, at(-5), Span(4, 19), LOW, 5, 2);
            break;
        case Room.deepStorage:
            endWalls(room, materials);
            room.bothRows(room.trim.metal, Span(4, wall), Span(3, 20), LOW, 3, 1);
            room.bothRows(room.trim.furniture, Span(4, wall), Span(4, 20), TALL, 3, 2);
            room.bothRows(materials.locker, at(4), Span(4, 20), LOW, 3, 1);
            break;
        case Room.laboratory:
            shopFloor(room, materials.lightShop.slice(), materials);
            break;
        case Room.workshop:
            shopFloor(room, materials.middleShop.slice(), materials);
            break;
        case Room.landing:
            Span beside = Span(LANDING_FROM, LANDING_TO);
            planters(room, at(-wall - 1), beside, materials);
            planters(room, at(wall), beside, materials);
            room.put(room.trim.furniture, at(-wall + 1), at(LANDING_TO), LOW);
            room.panel(materials.pamphlet, at(-wall + 1), at(TALL), at(LANDING_TO));
            break;
        case Room.anchorGallery:
            endWalls(room, materials);
            room.panel(materials.lamp, at(wall), Span(2, 3), Span(9, 14));
            room.bothRows(room.trim.metal, Span(5, 6), Span(4, 19), LOW, 6, 4);
            break;
        case Room.assemblyTrack:
            room.panel(materials.track, at(-wall - 1), at(0), Span(0, site.edgeCells() - 1));
            room.panel(materials.track, at(wall), at(0), Span(0, site.edgeCells() - 1));
            room.bothRows(room.trim.furniture, Span(5, 8), inner, LOW, 8, 6);
            room.bothRows(materials.hull, Span(6, 7), inner, TALL, 8, 4);
            room.bothRows(materials.window, at(6), inner, FULL, 8, 2);
            gantry(room, SIGNS_ALONG);
            room.panel(materials.lamp, centered(CORRIDOR_HALF), at(SIGN_OVERHEAD), at(SIGNS_ALONG));
            break;
        case Room.gym:
            endWalls(room, materials);
            room.bothRows(room.trim.seat, Span(4, 7), Span(3, 20), LOW, 6, 2);
            room.bothRows(room.trim.metal, at(wall), Span(3, 20), FULL, 4, 1);
            break;
        case Room.waterReclaim:
            endWalls(room, materials);
            foreach (z; [Span(4, 9), Span(14, 19)]) {
                room.both(materials.window, Span(4, wall), z, TALL);
                room.both(materials.tank, Span(5, wall - 1), Span(z.low + 1, z.high - 1), TALL);
            }
            room.panel(room.trim.metal, at(6), at(FULL), inner);
            break;
        case Room.lounge:
            endWalls(room, materials);
            room.panel(materials.window, at(site.column().high), Span(1, FULL), inner);
            room.row(room.trim.seat, at(wall - 2), inner, LOW, 3, 2);
            room.row(room.trim.furniture, at(wall - 4), inner, LOW, 6, 1);
            room.row(room.trim.seat, Span(-wall - 1, -wall), inner, LOW, 5, 3);
            planters(room, at(-6), Span(5, 18), materials);
            room.panel(materials.pamphlet, at(wall - 4), at(TALL), at(6));
            break;
        case Room.foundry:
            endWalls(room, materials);
            foreach (index, piece; materials.middleShop.slice()) {
                room.put(piece, at(wall), at(FRONT_FROM + cast(int) index * FRONT_PITCH), LOW);
            }
            room.row(room.trim.metal, Span(-wall - 1, -wall + 1), inner, LOW, 5, 3);
            room.panel(materials.lamp, at(wall), at(FULL), inner);
            break;
    }
}

enum int RIB_EVERY = 8;
enum int RIB_FROM = 7;
enum int BENCH_FROM = 1;
enum int BENCH_RUN = 3;
enum int POT_FROM = 5;
enum int LANDING_FROM = 20;
enum int LANDING_TO = 22;
enum int PLANTER_EVERY = 5;
enum int PLANTER_RUN = 2;

void planters(Floor room, Span x, Span z, ref const Materials materials) {
    room.row(cropOf(room, materials), x, z, TALL, PLANTER_EVERY, PLANTER_RUN);
    room.row(materials.soil, x, z, LOW, PLANTER_EVERY, PLANTER_RUN);
}

void stations(Floor room, const(Material)[] pieces, int x, int from) {
    foreach (index, piece; pieces) {
        room.put(piece, at(x), at(from + cast(int) index * FRONT_WIDTH), LOW);
    }
}

enum int FRONT_FROM = 3;
enum int FRONT_PITCH = 7;
enum int FRONT_WIDTH = 4;

enum int SIGN_OVERHEAD = 5;
enum int SIGN_BESIDE = 3;
enum int SIGNS_ALONG = 12;
enum int SIGN_ASIDE = 3;
enum int GANTRY_OUT = 5;

void hungSign(Turtle site, Material sign, int x, int height, int along) {
    site.paint(sign, boxOf(at(x), at(height), at(along)));
}

void gantry(Floor room, int along) {
    room.both(room.trim.metal, at(GANTRY_OUT), at(along), SIGN_OVERHEAD);
    room.panel(room.trim.metal, centered(GANTRY_OUT + 1), at(SIGN_OVERHEAD + 1), at(along));
}
