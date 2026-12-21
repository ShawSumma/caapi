module plugins.ship.rooms;

import contract.material : Material;
import contract.site : Rhythm, SitePart, Span;
import contract.tags : MaybeIndex;
import plugins.ship.lattice : CabinKind, Keel;
import plugins.ship.materials : Materials, Trim, trimOf;
import plugins.turtle.turtle : Turtle, boxOf;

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
    busRoom,
    gallery,
    arboretum,
    promenade,
    lounge,
    foundry,
}

enum Layout : ubyte {
    usual,
    gardened,
}

struct Placed {
    CabinKind kind;
    ubyte deck;
    ubyte within;
    Room room;
}

immutable Placed[13] GARDENED_ROOMS = [
    Placed(CabinKind.light, 2, 2, Room.gallery),
    Placed(CabinKind.light, 2, 3, Room.gallery),
    Placed(CabinKind.light, 3, 2, Room.arboretum),
    Placed(CabinKind.light, 3, 3, Room.arboretum),
    Placed(CabinKind.middle, 2, 9, Room.gallery),
    Placed(CabinKind.middle, 2, 10, Room.gallery),
    Placed(CabinKind.middle, 3, 9, Room.promenade),
    Placed(CabinKind.middle, 3, 10, Room.promenade),
    Placed(CabinKind.middle, 1, 8, Room.lounge),
    Placed(CabinKind.heavy, 1, 8, Room.lounge),
    Placed(CabinKind.heavy, 4, 8, Room.foundry),
    Placed(CabinKind.heavy, 2, 9, Room.gallery),
    Placed(CabinKind.heavy, 3, 9, Room.arboretum),
];

Layout layoutOf(Turtle site, Keel keel) {
    if (keel == Keel.grounded || site.probeHash(SitePart.line) % 2 == 0) {
        return Layout.gardened;
    } else {
        return Layout.usual;
    }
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

immutable Placed[44] ROOMS = [
    Placed(CabinKind.light, 4, 8, Room.busRoom),
    Placed(CabinKind.middle, 5, 4, Room.busRoom),
    Placed(CabinKind.heavy, 5, 7, Room.busRoom),
    Placed(CabinKind.light, 1, 0, Room.observation),
    Placed(CabinKind.light, 1, 2, Room.relay),
    Placed(CabinKind.light, 1, 3, Room.postings),
    Placed(CabinKind.light, 2, 0, Room.lavatory),
    Placed(CabinKind.light, 2, 4, Room.commons),
    Placed(CabinKind.light, 2, 7, Room.clinic),
    Placed(CabinKind.light, 2, 8, Room.galley),
    Placed(CabinKind.light, 3, 0, Room.lavatory),
    Placed(CabinKind.light, 3, 4, Room.laundry),
    Placed(CabinKind.light, 3, 7, Room.teaching),
    Placed(CabinKind.light, 3, 8, Room.portCommon),
    Placed(CabinKind.light, 4, 2, Room.trainer),
    Placed(CabinKind.light, 4, 3, Room.allocation),
    Placed(CabinKind.light, 4, 4, Room.medicalBay),
    Placed(CabinKind.light, 4, 7, Room.stores),
    Placed(CabinKind.light, 5, 2, Room.ringCommon),
    Placed(CabinKind.light, 5, 3, Room.flightDeck),
    Placed(CabinKind.middle, 1, 2, Room.council),
    Placed(CabinKind.middle, 1, 3, Room.noticeBoard),
    Placed(CabinKind.middle, 2, 0, Room.lavatory),
    Placed(CabinKind.middle, 2, 4, Room.galley),
    Placed(CabinKind.middle, 2, 7, Room.greensRacks),
    Placed(CabinKind.middle, 3, 0, Room.lavatory),
    Placed(CabinKind.middle, 3, 4, Room.laundry),
    Placed(CabinKind.middle, 3, 7, Room.teaching),
    Placed(CabinKind.middle, 3, 8, Room.machineShop),
    Placed(CabinKind.middle, 4, 2, Room.pumpHall),
    Placed(CabinKind.middle, 5, 2, Room.archiveOffice),
    Placed(CabinKind.middle, 5, 3, Room.readingRoom),
    Placed(CabinKind.middle, 5, 8, Room.deepStorage),
    Placed(CabinKind.heavy, 1, 2, Room.anchorGallery),
    Placed(CabinKind.heavy, 2, 2, Room.assemblyTrack),
    Placed(CabinKind.heavy, 2, 3, Room.assemblyTrack),
    Placed(CabinKind.heavy, 2, 4, Room.assemblyTrack),
    Placed(CabinKind.heavy, 3, 0, Room.lavatory),
    Placed(CabinKind.heavy, 3, 4, Room.galley),
    Placed(CabinKind.heavy, 4, 2, Room.gym),
    Placed(CabinKind.heavy, 4, 3, Room.gym),
    Placed(CabinKind.heavy, 5, 2, Room.waterReclaim),
    Placed(CabinKind.heavy, 5, 3, Room.stores),
    Placed(CabinKind.heavy, 5, 4, Room.stores),
];

Room roomAt(CabinKind kind, Layout layout, int deck, int within) {
    MaybeIndex!uint gardened = placedAt(GARDENED_ROOMS[], kind, deck, within);
    MaybeIndex!uint usual = placedAt(ROOMS[], kind, deck, within);
    if (layout == Layout.gardened && gardened.exists) {
        return GARDENED_ROOMS[gardened.value].room;
    } else if (usual.exists) {
        return ROOMS[usual.value].room;
    } else {
        return Room.none;
    }
}

enum ulong VALVE_LEFT_HALF = 3;
enum int VALVE_HEIGHT = 2;
enum int VALVE_ALONG = 2;
enum int BREAKERS = 3;
enum int PIVOT_FEED = 2;
enum int BREAKERS_APART = 3;
enum int BREAKER_HEIGHT = 2;
enum int PANEL_FIRST = 7;
static assert(CARD_ALONG < HANDLE_ALONG && HANDLE_ALONG < PANEL_FIRST);
enum int PANEL_LAST = 15;
enum int PLATE_HEIGHT = 3;
enum int HANDLE_ALONG = 5;
enum int CARD_ALONG = 3;
enum ulong RENUMBERED_ONE_IN = 3;

enum int AISLE = 2;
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
        put(material, Span(-x.high - 1, -x.low - 1), z, height);
    }

    void bothRows(Material material, Span x, Span z, int height, int pitch, int run) {
        row(material, x, z, height, pitch, run);
        row(material, Span(-x.high - 1, -x.low - 1), z, height, pitch, run);
    }

    void panel(Material material, Span x, Span y, Span z) {
        site.paint(material, boxOf(x, Span(floor + y.low, floor + y.high), z));
    }
}

void endWalls(Floor room, ref const Materials materials) {
    Span column = room.site.column();
    int last = room.site.edgeCells() - 1;
    foreach (z; [0, last]) {
        room.put(materials.hull, Span(column.low + 1, -AISLE - 1), Span(z, z), FULL);
        room.put(materials.hull, Span(AISLE, column.high - 1), Span(z, z), FULL);
    }
}

void furnishRoom(Turtle site, int floor, Room which, CabinKind kind, Material spinControl, ref const Materials materials) {
    Floor room = Floor(site, floor, trimOf(kind, materials));
    int wall = site.column().high - 1;
    Span inner = Span(1, site.edgeCells() - 2);
    Span whole = Span(0, site.edgeCells() - 1);
    final switch (which) {
        case Room.none:
            break;
        case Room.observation:
            endWalls(room, materials);
            room.bothRows(room.trim.metal, Span(5, 6), Span(5, 12), LOW, 7, 1);
            room.panel(materials.stackConsole, Span(5, 5), Span(TALL, TALL), Span(5, 5));
            room.put(room.trim.furniture, Span(4, 7), Span(15, 17), LOW);
            room.both(room.trim.furniture, Span(3, wall), Span(21, 21), FULL);
            room.put(room.trim.metal, Span(-wall - 1, -wall), Span(2, 4), TALL);
            room.panel(materials.window, Span(site.column().low, site.column().low), Span(1, FULL), inner);
            break;
        case Room.relay:
            endWalls(room, materials);
            room.row(room.trim.metal, Span(wall, wall), Span(4, 19), LOW, 5, 2);
            room.row(room.trim.seat, Span(wall - 2, wall - 2), Span(4, 19), LOW, 5, 1);
            room.put(room.trim.furniture, Span(-wall - 1, -wall - 1), Span(8, 15), FULL);
            room.panel(materials.window, Span(3, 4), Span(0, 0), Span(2, 3));
            break;
        case Room.postings:
            endWalls(room, materials);
            room.put(room.trim.furniture, Span(4, 4), Span(4, 19), LOW);
            room.panel(room.trim.paper, Span(wall, wall), Span(2, 2), Span(8, 15));
            break;
        case Room.commons:
            endWalls(room, materials);
            room.both(room.trim.furniture, Span(5, 6), Span(4, 19), LOW);
            room.bothRows(room.trim.seat, Span(8, 8), Span(4, 19), LOW, 2, 1);
            room.panel(room.trim.paper, Span(wall, wall), Span(2, 3), Span(6, 17));
            break;
        case Room.clinic:
            endWalls(room, materials);
            room.row(room.trim.seat, Span(4, 4), Span(4, 17), LOW, 2, 1);
            room.row(room.trim.seat, Span(7, 7), Span(4, 17), LOW, 2, 1);
            room.put(room.trim.furniture, Span(4, 6), Span(20, 20), LOW);
            room.put(materials.hull, Span(-6, -6), inner, FULL);
            room.put(Material.none, Span(-6, -6), Span(6, 7), FULL);
            room.row(room.trim.paper, Span(-wall - 1, -wall), Span(3, 18), LOW, 6, 4);
            break;
        case Room.galley:
            endWalls(room, materials);
            room.both(room.trim.furniture, Span(wall, wall), inner, LOW);
            room.row(room.trim.metal, Span(-wall - 1, -wall - 1), Span(5, 18), TALL, 6, 2);
            room.put(room.trim.furniture, Span(4, 6), Span(8, 15), LOW);
            room.row(room.trim.seat, Span(3, 3), Span(8, 15), LOW, 2, 1);
            break;
        case Room.laundry:
            endWalls(room, materials);
            room.bothRows(room.trim.metal, Span(wall - 1, wall), Span(3, 20), TALL, 3, 2);
            room.put(room.trim.furniture, Span(4, 5), Span(9, 14), LOW);
            break;
        case Room.teaching:
            endWalls(room, materials);
            room.bothRows(room.trim.furniture, Span(4, 8), Span(6, 18), LOW, 4, 1);
            room.bothRows(room.trim.seat, Span(4, 8), Span(4, 16), LOW, 4, 1);
            room.both(materials.hull, Span(3, wall), Span(21, 21), TALL);
            break;
        case Room.portCommon:
            endWalls(room, materials);
            room.panel(materials.window, Span(site.column().low, site.column().low), Span(1, FULL), inner);
            room.row(room.trim.seat, Span(5, 6), Span(4, 19), LOW, 5, 3);
            room.panel(room.trim.paper, Span(wall, wall), Span(2, 2), Span(2, 3));
            break;
        case Room.trainer:
            endWalls(room, materials);
            room.put(room.trim.seat, Span(5, 5), Span(8, 8), LOW);
            room.put(room.trim.metal, Span(7, 7), Span(8, 8), LOW);
            room.put(room.trim.seat, Span(5, 5), Span(14, 14), LOW);
            room.put(materials.window, Span(7, 7), Span(8, 8), TALL);
            room.put(materials.window, Span(7, 7), Span(14, 14), TALL);
            break;
        case Room.allocation:
            endWalls(room, materials);
            room.row(room.trim.furniture, Span(5, 7), Span(5, 17), LOW, 6, 2);
            room.row(room.trim.furniture, Span(-wall - 1, -wall - 1), inner, FULL, 3, 2);
            break;
        case Room.medicalBay:
            endWalls(room, materials);
            room.bothRows(room.trim.paper, Span(wall - 3, wall), Span(4, 19), LOW, 6, 2);
            room.both(room.trim.metal, Span(wall, wall), Span(21, 21), TALL);
            break;
        case Room.stores:
            endWalls(room, materials);
            room.bothRows(room.trim.furniture, Span(4, 5), Span(3, 20), TALL, 4, 2);
            room.bothRows(room.trim.furniture, Span(8, wall), Span(3, 20), FULL, 4, 2);
            break;
        case Room.ringCommon:
            endWalls(room, materials);
            room.bothRows(room.trim.seat, Span(4, 4), Span(3, 20), LOW, 2, 1);
            room.bothRows(room.trim.seat, Span(7, 7), Span(3, 20), LOW, 2, 1);
            break;
        case Room.flightDeck:
            endWalls(room, materials);
            room.both(room.trim.metal, Span(3, 8), Span(20, 20), LOW);
            room.both(room.trim.seat, Span(5, 5), Span(18, 18), LOW);
            room.panel(materials.window, Span(site.column().low, site.column().low), Span(2, 2), inner);
            room.panel(materials.window, Span(site.column().high, site.column().high), Span(2, 2), inner);
            break;
        case Room.lavatory:
            endWalls(room, materials);
            room.row(room.trim.paper, Span(wall, wall), Span(4, 8), LOW, 4, 1);
            room.put(room.trim.seat, Span(4, 4), Span(12, 20), FULL);
            room.row(room.trim.metal, Span(wall, wall), Span(13, 19), FULL, 4, 1);
            room.put(room.trim.paper, Span(-wall - 1, -wall - 1), Span(11, 12), LOW);
            room.panel(materials.window, Span(-wall - 1, -wall - 1), Span(2, 3), Span(11, 12));
            Material valve = materials.valveFull;
            if (site.probeHash(SitePart.edge) % VALVE_LEFT_HALF == 0) {
                valve = materials.valveHalf;
            }
            room.panel(valve, Span(wall, wall), Span(VALVE_HEIGHT, VALVE_HEIGHT), Span(VALVE_ALONG, VALVE_ALONG));
            break;
        case Room.busRoom:
            endWalls(room, materials);
            room.panel(room.trim.metal, Span(wall, wall), Span(1, FULL), Span(CARD_ALONG - 1, PANEL_LAST));
            foreach (breaker; 0 .. BREAKERS) {
                Material form = materials.breakerClosed;
                if (breaker == PIVOT_FEED) {
                    form = materials.breakerOpen;
                }
                int along = PANEL_FIRST + 1 + breaker * BREAKERS_APART;
                room.panel(form, Span(wall, wall), Span(BREAKER_HEIGHT, BREAKER_HEIGHT), Span(along, along));
            }
            Material first = materials.plateA1;
            if (site.probeHash(SitePart.edge) % RENUMBERED_ONE_IN == 0) {
                first = materials.plateA3;
            }
            Material[BREAKERS] plates = [first, materials.plateB2, materials.plateP1];
            foreach (breaker, plate; plates) {
                int along = PANEL_FIRST + 1 + cast(int) breaker * BREAKERS_APART;
                room.panel(plate, Span(wall, wall), Span(PLATE_HEIGHT, PLATE_HEIGHT), Span(along, along));
            }
            room.panel(materials.handleRest, Span(wall, wall), Span(BREAKER_HEIGHT, BREAKER_HEIGHT), Span(HANDLE_ALONG, HANDLE_ALONG));
            room.panel(materials.busCard, Span(wall, wall), Span(BREAKER_HEIGHT, BREAKER_HEIGHT), Span(CARD_ALONG, CARD_ALONG));
            room.panel(spinControl, Span(wall, wall), Span(BREAKER_HEIGHT, BREAKER_HEIGHT), Span(CARD_ALONG - 1, CARD_ALONG - 1));
            room.panel(materials.deadLamp, Span(wall, wall), Span(1, 1), Span(PANEL_FIRST + 1, PANEL_LAST - 1));
            break;
        case Room.council:
            endWalls(room, materials);
            room.put(room.trim.furniture, Span(5, 7), Span(4, 19), LOW);
            room.row(room.trim.metal, Span(4, 4), Span(4, 19), LOW, 2, 1);
            room.row(room.trim.metal, Span(8, 8), Span(4, 19), LOW, 2, 1);
            break;
        case Room.noticeBoard:
            endWalls(room, materials);
            room.panel(room.trim.paper, Span(wall, wall), Span(2, 3), Span(5, 14));
            room.panel(materials.band, Span(wall, wall), Span(1, 3), Span(18, 20));
            room.row(room.trim.seat, Span(-wall - 1, -wall - 1), Span(4, 19), LOW, 4, 3);
            break;
        case Room.greensRacks:
            endWalls(room, materials);
            foreach (x; [Span(wall, wall), Span(-wall - 1, -wall - 1)]) {
                room.put(materials.soil, x, inner, LOW);
                Material crop = materials.crops.items[site.probeHash(SitePart.edge) % materials.crops.count];
                room.panel(crop, x, Span(2, 2), inner);
                room.row(room.trim.metal, x, inner, FULL, 7, 1);
            }
            break;
        case Room.machineShop:
            endWalls(room, materials);
            room.row(room.trim.metal, Span(4, 7), Span(4, 19), LOW, 5, 2);
            room.row(room.trim.metal, Span(4, 4), Span(4, 19), TALL, 5, 1);
            room.panel(room.trim.paper, Span(-wall - 1, -wall - 1), Span(1, 3), Span(6, 17));
            break;
        case Room.pumpHall:
            endWalls(room, materials);
            room.bothRows(room.trim.metal, Span(5, 7), Span(5, 19), TALL, 10, 4);
            room.panel(room.trim.metal, Span(6, 6), Span(FULL, FULL), inner);
            room.panel(room.trim.metal, Span(-7, -7), Span(FULL, FULL), inner);
            break;
        case Room.archiveOffice:
            endWalls(room, materials);
            room.row(room.trim.furniture, Span(5, 7), Span(7, 17), LOW, 8, 2);
            room.row(materials.window, Span(6, 6), Span(7, 17), TALL, 8, 1);
            room.row(room.trim.furniture, Span(-wall - 1, -wall - 1), inner, FULL, 2, 1);
            break;
        case Room.readingRoom:
            endWalls(room, materials);
            room.bothRows(room.trim.furniture, Span(wall, wall), Span(3, 20), FULL, 3, 2);
            room.bothRows(materials.window, Span(wall - 1, wall - 1), Span(3, 20), FULL, 3, 2);
            room.put(room.trim.furniture, Span(4, 6), Span(9, 14), LOW);
            break;
        case Room.deepStorage:
            endWalls(room, materials);
            room.bothRows(room.trim.metal, Span(4, wall), Span(3, 20), LOW, 3, 1);
            room.bothRows(room.trim.furniture, Span(4, wall), Span(4, 20), TALL, 3, 2);
            break;
        case Room.anchorGallery:
            endWalls(room, materials);
            room.panel(materials.lamp, Span(wall, wall), Span(2, 3), Span(9, 14));
            room.bothRows(room.trim.metal, Span(5, 6), Span(4, 19), LOW, 6, 4);
            break;
        case Room.assemblyTrack:
            room.panel(materials.track, Span(-wall - 1, -wall - 1), Span(0, 0), Span(0, site.edgeCells() - 1));
            room.panel(materials.track, Span(wall, wall), Span(0, 0), Span(0, site.edgeCells() - 1));
            room.row(room.trim.seat, Span(-wall - 1, -wall - 1), inner, LOW, 8, 1);
            break;
        case Room.gym:
            endWalls(room, materials);
            room.bothRows(room.trim.seat, Span(4, 7), Span(3, 20), LOW, 6, 2);
            room.bothRows(room.trim.metal, Span(wall, wall), Span(3, 20), FULL, 4, 1);
            break;
        case Room.waterReclaim:
            endWalls(room, materials);
            foreach (z; [Span(4, 9), Span(14, 19)]) {
                room.both(materials.window, Span(4, wall), z, TALL);
                room.both(materials.tank, Span(5, wall - 1), Span(z.low + 1, z.high - 1), TALL);
            }
            room.panel(room.trim.metal, Span(6, 6), Span(FULL, FULL), inner);
            break;
        case Room.gallery:
            room.put(materials.rail, Span(AISLE, AISLE), whole, LOW);
            room.row(room.trim.seat, Span(-wall - 1, -wall - 1), inner, LOW, 4, 2);
            room.row(materials.soil, Span(-wall + 1, -wall + 1), inner, LOW, 4, 1);
            break;
        case Room.arboretum:
            openAbove(room, wall, whole);
            site.paint(materials.soil, boxOf(Span(AISLE + 2, wall), Span(floor, floor), whole));
            site.paint(materials.tank, boxOf(Span(AISLE + 2, AISLE + 2), Span(floor, floor), whole));
            room.row(materials.crops.items[site.probeHash(SitePart.edge) % materials.crops.count], Span(AISLE + 3, AISLE + 3), whole, LOW, 3, 1);
            grove(room, wall - 2, Span(wall - 2 - GROVE_CROWN, wall), GROVE_TREES[], site.probeHash(SitePart.edge), materials);
            room.panel(materials.sunlight, Span(AISLE + 3, wall), Span(2 * ROOM_HEIGHT + 1, 2 * ROOM_HEIGHT + 1), Span(GROVE_LAMP, GROVE_LAMP));
            break;
        case Room.promenade:
            openAbove(room, wall, whole);
            foreach (front; 0 .. FRONTS) {
                int at = FRONT_FROM + front * FRONT_PITCH;
                Span shop = Span(at, at + FRONT_WIDTH - 1);
                room.put(room.trim.furniture, Span(wall - 2, wall - 2), shop, LOW);
                room.put(room.trim.paper, Span(wall, wall), shop, TALL + ROOM_HEIGHT);
                room.panel(materials.lamp, Span(wall - 1, wall - 1), Span(TALL + ROOM_HEIGHT, TALL + ROOM_HEIGHT), shop);
            }
            room.row(room.trim.seat, Span(AISLE + 2, AISLE + 2), whole, LOW, 6, 2);
            site.paint(materials.soil, boxOf(Span(AISLE + 3, AISLE + 3), Span(floor, floor), whole));
            room.row(materials.crops.items[site.probeHash(SitePart.edge) % materials.crops.count], Span(AISLE + 3, AISLE + 3), whole, LOW, 3, 1);
            grove(room, AISLE + 3, Span(AISLE + 2, AISLE + 4), STREET_TREES[], site.probeHash(SitePart.edge), materials);
            room.panel(materials.sunlight, Span(AISLE + 2, AISLE + 4), Span(2 * ROOM_HEIGHT + 1, 2 * ROOM_HEIGHT + 1), Span(GROVE_LAMP, GROVE_LAMP));
            break;
        case Room.lounge:
            endWalls(room, materials);
            room.panel(materials.window, Span(site.column().high, site.column().high), Span(1, FULL), inner);
            room.row(room.trim.seat, Span(wall - 2, wall - 2), inner, LOW, 3, 2);
            room.row(room.trim.furniture, Span(wall - 4, wall - 4), inner, LOW, 6, 1);
            room.row(room.trim.seat, Span(-wall - 1, -wall), inner, LOW, 5, 3);
            break;
        case Room.foundry:
            endWalls(room, materials);
            foreach (index, piece; materials.middleShop.items[0 .. materials.middleShop.count]) {
                int at = FRONT_FROM + cast(int) index * FRONT_PITCH;
                room.put(piece, Span(wall, wall), Span(at, at), LOW);
            }
            room.row(room.trim.metal, Span(-wall - 1, -wall + 1), inner, LOW, 5, 3);
            room.panel(materials.lamp, Span(wall, wall), Span(FULL, FULL), inner);
            break;
    }
}

enum int GROVE_TRUNK = 5;
enum int GROVE_CROWN = 2;
enum int GROVE_LAMP = 12;
enum int FRONTS = 3;
enum int FRONT_FROM = 3;
enum int FRONT_PITCH = 7;
enum int FRONT_WIDTH = 4;
immutable int[3] GROVE_TREES = [4, 11, 18];
immutable int[4] STREET_TREES = [3, 8, 16, 21];
static assert(STREET_TREES[1] + GROVE_CROWN < GROVE_LAMP && STREET_TREES[2] - GROVE_CROWN > GROVE_LAMP);

void openAbove(Floor room, int wall, Span whole) {
    room.site.paint(Material.none, boxOf(Span(AISLE + 1, wall), Span(room.floor + ROOM_HEIGHT + 1, room.floor + ROOM_HEIGHT + 1), whole));
}

void grove(Floor room, int x, Span crown, const(int)[] alongs, ulong hash, ref const Materials materials) {
    foreach (index, along; alongs) {
        int trunk = GROVE_TRUNK - cast(int)((hash >> index) % 2);
        room.site.paint(materials.groveWood, boxOf(Span(x, x), Span(room.floor + 1, room.floor + trunk), Span(along, along)));
        room.site.paint(materials.groveLeaves, boxOf(crown, Span(room.floor + trunk, room.floor + trunk + 1), Span(along - GROVE_CROWN, along + GROVE_CROWN)));
        room.site.paint(materials.groveWood, boxOf(Span(x, x), Span(room.floor + trunk, room.floor + trunk), Span(along, along)));
    }
}
