module check.areabuildings;

import check.aiming : viewColumn;
import check.areapaths : CHECK_MICROSECONDS, Cost, SETTLED_SECONDS, areaOf, costAt, generatedCell, isOpenCell, isSolidCell, pathAt, pathOf, pathOn, shown, upright;
import check.caves : Over, enterOver;
import check.citysides : SUBWAY_BED, SUBWAY_MIDDLE, SUBWAY_PLATFORM, SUBWAY_TRACK_Z, Sided, ensureSided, isEntrance, isStation;
import check.claims : Measure, Topic, claim;
import check.grounds : groundsAround;
import check.library : enterLibrary;
import check.script : Script;
import walk = check.walk;
import base.array : Array;
import base.maybe : Maybe;
import base.units : Length;
import client.tilepaint : FACE_CORNERS;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.material : Material;
import common.position : Position;
import common.worldgen.generation : Worldgen;
import common.worldgen.site : Turn;
import common.worldgen.structure : SiteFrame, faceSite, forwarded, turnSite;
import common.worldgen.tags : RoomTag;
import geometry.honeycomb : Face;
import plugins.backrooms.biomes : HOUSES_AREA, MAZES_AREA, LEVEL_OFFICES_AREA = OFFICES_AREA, WORKS_AREA;
import plugins.blocks.lots : APARTMENTS_AREA, HALL_AREA, HOUSE_AREA, OFFICES_AREA, PARK_AREA, SHOP_AREA, WAREHOUSE_AREA;
import plugins.blocks.subway : STATION_AREA, SUBWAY_AREA;
import plugins.grounds.tags : CITY;
import plugins.library.tags : ATRIUM_AREA, LIBRARY, LIBRARY_HALL_AREA = HALL_AREA;
import plugins.map.areas : AreaId, AreaPath, areaPathAt;
import plugins.screens.hud : LINE_CAPACITY;
import plugins.session.game : Game;

enum float STAND_OVER = 1.5f;
enum float PLATFORM_Z = 8.5f;

bool isPassingBore(ref Script world, Sided end) {
    return end.holds(world, SUBWAY_MIDDLE, SUBWAY_BED, SUBWAY_TRACK_Z, world.content.places.blocks.materials.ballast) && !isStation(world, end);
}

AreaPath pathStandingAt(ref Script world, Position at) {
    world.mode(MovementMode.noclip);
    world.game.placeAt(at, Length(0));
    world.wait(SETTLED_SECONDS);
    return world.game.areas.current;
}

void cityPlaces(ref Script world) {
    enterOver(world, Over.city);
    Maybe!Sided station = ensureSided!isEntrance(world);
    Maybe!Sided passing = ensureSided!isPassingBore(world);
    world.check(station.exists && passing.exists, "no kept station with an entrance, or no tunnel without a station, lies under a street near the city's start");
    if (!world.isFailed) {
        float middle = SUBWAY_MIDDLE + 0.5f;
        float track = SUBWAY_TRACK_Z + 0.5f;
        AreaPath street = pathStandingAt(world, station.value.spot(world, track, STAND_OVER, track));
        AreaPath platform = pathStandingAt(world, station.value.spot(world, middle, SUBWAY_PLATFORM + STAND_OVER, PLATFORM_Z));
        AreaPath tunnel = pathStandingAt(world, passing.value.spot(world, middle, SUBWAY_BED + STAND_OVER, track));
        char[LINE_CAPACITY] streetShown;
        char[LINE_CAPACITY] platformShown;
        char[LINE_CAPACITY] tunnelShown;
        bool named = street == pathOf(world.game, CITY) && platform == pathOn(world.game, CITY, STATION_AREA) && tunnel == pathOn(world.game, CITY, SUBWAY_AREA);
        world.claim(Topic.navigation, "The city's subway is a place under its streets and a station a place in the subway: standing on a station's platform the area is city, subway, station; between the rails of a tunnel with no station it is city, subway; on the street over the station it is the city alone.", named, Measure.of("on the street", shown(world.game, street, streetShown[])), Measure.of("on the platform", shown(world.game, platform, platformShown[])), Measure.of("in the tunnel", shown(world.game, tunnel, tunnelShown[])));
    }
}

immutable RoomTag[4] LEVEL_AREAS = [LEVEL_OFFICES_AREA, HOUSES_AREA, MAZES_AREA, WORKS_AREA];
enum int LEVEL_SWEEP_TOP = 40;
enum int LEVEL_SWEEP_BOTTOM = -120;
enum float LEVEL_SWEEP_ACROSS = 6.5f;

void backroomsLevels(ref Script world) {
    enterOver(world, Over.backrooms);
    SiteFrame column = upright(world.game.world.graph, walk.ensureStart(world));
    Array!AreaPath seen;
    int z = LEVEL_SWEEP_TOP;
    while (z >= LEVEL_SWEEP_BOTTOM) {
        AreaPath here = areaPathAt(world.game, walk.columnPosition(world, column, LEVEL_SWEEP_ACROSS, LEVEL_SWEEP_ACROSS, z + 0.5f));
        if (here.count > 1 && (seen.length == 0 || seen.ptr[seen.length - 1] != here)) {
            seen.append(here);
        }
        z -= 1;
    }
    uint matched = 0;
    foreach (index, ref path; seen.slice()) {
        if (index < LEVEL_AREAS.length && path == pathOf(world.game, LEVEL_AREAS[index])) {
            matched += 1;
        }
    }
    char[LINE_CAPACITY] buffer;
    const(char)[] last = "";
    if (seen.length > 0) {
        last = shown(world.game, seen.ptr[seen.length - 1], buffer[]);
    }
    world.claim(Topic.navigation, "The backrooms' levels are places in the backrooms: going down the column at the start a cell at a time, the places named within the backrooms are each level in turn and none twice, offices, houses, mazes, works.", matched == LEVEL_AREAS.length && seen.length == LEVEL_AREAS.length, Measure.of("places met going down", seen.length), Measure.of("in the levels' order", matched), Measure.of("lowest", last));
    seen.release();
}

enum size_t LEVEL_VIEW_FACES = 3;
enum float LEVEL_EYE_INSET = 0.5f;
enum int LEVEL_AIM_AHEAD = 5;

struct OpenLine {
    SiteFrame column;
    int y;
    int z;
    int from;
    int length;
}

bool isOnLevel(ref Script world, SiteFrame column, int z, RoomTag area) {
    AreaPath here = areaPathAt(world.game, walk.columnPosition(world, column, LEVEL_SWEEP_ACROSS, LEVEL_SWEEP_ACROSS, z + 0.5f));
    return here.leaf() == areaOf(world.game, area);
}

OpenLine longestIn(ref Script world, SiteFrame column, int z, OpenLine best) {
    int half = world.game.world.graph.layout.dimension;
    OpenLine longest = best;
    foreach (y; -half .. half) {
        int run = 0;
        foreach (x; -half .. half) {
            if (isOpenCell(world, column, x, y, z)) {
                run += 1;
            } else {
                run = 0;
            }
            if (run > longest.length) {
                longest = OpenLine(column, y, z, x - run + 1, run);
            }
        }
    }
    return longest;
}

void levelView(RoomTag area)(ref Script view) {
    enterOver(view, Over.backrooms);
    Graph* graph = &view.game.world.graph;
    SiteFrame start = upright(*graph, walk.ensureStart(view));
    Array!uint grounds = groundsAround(view, LEVEL_VIEW_FACES);
    OpenLine longest;
    foreach (z; LEVEL_SWEEP_BOTTOM .. LEVEL_SWEEP_TOP) {
        if (isOnLevel(view, start, z, area)) {
            foreach (ground; grounds.slice()) {
                SiteFrame corner = faceSite(ground, Face.first);
                foreach (index; 0 .. FACE_CORNERS) {
                    longest = longestIn(view, upright(*graph, corner), z, longest);
                    corner = graph.view.turnSite(forwarded(corner, 1), Turn.right);
                }
            }
        }
    }
    grounds.release();
    view.check(longest.length > 0, "nothing is open at any height of the level");
    if (!view.isFailed) {
        float across = longest.y + LEVEL_EYE_INSET;
        float eye = longest.z + LEVEL_EYE_INSET;
        float from = longest.from + LEVEL_EYE_INSET;
        viewColumn(view, longest.column, from, across, eye, from + LEVEL_AIM_AHEAD, across, eye);
    }
}

enum size_t LIBRARY_FACES = 60;
enum float QUARTER_MIDDLE = 5.5f;
enum int HALL_TABLE_Z = 1;
enum int MIDDLE_FLOOR_Z = 0;
enum int BEYOND_BALCONY = 9;

struct HallTally {
    uint quarters;
    uint halls;
    uint tabled;
    uint atria;
    uint open;
    uint plain;
    uint floored;
}

void libraryHalls(ref Script world) {
    enterLibrary(world);
    Graph* graph = &world.game.world.graph;
    Array!uint grounds = groundsAround(world, LIBRARY_FACES);
    HallTally tally;
    foreach (ground; grounds.slice()) {
        SiteFrame corner = faceSite(ground, Face.first);
        foreach (index; 0 .. FACE_CORNERS) {
            SiteFrame column = upright(*graph, corner);
            int middle = cast(int) QUARTER_MIDDLE;
            world.game.generateWithin(walk.cellPosition(world, column, middle, middle, MIDDLE_FLOOR_Z), world.game.blockLength());
            AreaPath here = areaPathAt(world.game, walk.columnPosition(world, column, QUARTER_MIDDLE, QUARTER_MIDDLE, HALL_TABLE_Z + 1.5f));
            bool table = walk.isOf(walk.generatedAt(world, walk.cellPosition(world, column, middle, middle, HALL_TABLE_Z)), world.content.places.library.materials.table);
            Maybe!Material floor = walk.generatedAt(world, walk.cellPosition(world, column, BEYOND_BALCONY, BEYOND_BALCONY, MIDDLE_FLOOR_Z));
            bool open = floor.exists && floor.value == Material.none;
            tally.quarters += 1;
            if (here == pathOf(world.game, LIBRARY_HALL_AREA)) {
                tally.halls += 1;
                if (table) {
                    tally.tabled += 1;
                }
            } else if (here == pathOf(world.game, ATRIUM_AREA)) {
                tally.atria += 1;
                if (open) {
                    tally.open += 1;
                }
            } else if (here == pathOf(world.game, LIBRARY)) {
                tally.plain += 1;
                if (!table && !open) {
                    tally.floored += 1;
                }
            }
            corner = graph.view.turnSite(forwarded(corner, 1), Turn.right);
        }
    }
    grounds.release();
    world.claim(Topic.navigation, "The library's reading halls and atria are places in the library, told by the face its quarter belongs to: over the quarters of the faces nearest the library's start, where the area says reading hall the hall's long table stands at the quarter's middle a cell over the floor, where it says atrium the quarter is open through the floor between its stories, and everywhere else it says library alone over a floor with no such table.", tally.halls > 0 && tally.atria > 0 && tally.tabled == tally.halls && tally.open == tally.atria && tally.floored == tally.plain && tally.halls + tally.atria + tally.plain == tally.quarters, Measure.of("quarters", tally.quarters), Measure.of("reading hall", tally.halls), Measure.of("of them with the table", tally.tabled), Measure.of("atrium", tally.atria), Measure.of("of them open", tally.open), Measure.of("library alone", tally.plain), Measure.of("of them floored, no table", tally.floored));
}

immutable RoomTag[6] BUILDING_AREAS = [HOUSE_AREA, APARTMENTS_AREA, SHOP_AREA, OFFICES_AREA, HALL_AREA, WAREHOUSE_AREA];
enum size_t BUILDING_FACES = 60;
enum int ROOM_CELL = 2;
enum int ROOM_FLOOR_Z = 2;
immutable int[2] CEILINGS_Z = [5, 6];
enum int SKY_Z = 24;
enum int STREET_CELL = 11;
enum float CELL_MIDDLE = 0.5f;

struct BuildingTally {
    uint rooms;
    uint named;
    uint open;
    uint plain;
    uint park;
    Maybe!Position first;
    AreaPath otherwise;
    uint otherwiseAt;
}

bool isBuildingPath(ref const Game game, ref const AreaPath path) {
    size_t index = 0;
    while (index < BUILDING_AREAS.length && path != pathOf(game, BUILDING_AREAS[index])) {
        index += 1;
    }
    return index < BUILDING_AREAS.length;
}

bool isRoomAt(ref Script world, SiteFrame column, int cell) {
    Material[2] streetTree = [world.base.oakLog, world.base.oakLeaves];
    bool covered = false;
    foreach (z; CEILINGS_Z) {
        covered = covered || (isSolidCell(world, column, cell, cell, z) && !walk.isAnyOf(generatedCell(world, column, cell, cell, z), streetTree[]));
    }
    return covered && isOpenCell(world, column, cell, cell, ROOM_FLOOR_Z);
}

bool isUnderSky(ref Script world, SiteFrame column, int cell) {
    int z = ROOM_FLOOR_Z;
    while (z < SKY_Z && isOpenCell(world, column, cell, cell, z)) {
        z += 1;
    }
    return z == SKY_Z;
}

void tallyBuildingAt(ref Script world, ref BuildingTally tally, SiteFrame column, int cell) {
    world.game.generateWithin(walk.cellPosition(world, column, cell, cell, ROOM_FLOOR_Z), Length(SKY_Z * world.game.blockLength().value));
    Position standing = walk.columnPosition(world, column, cell + CELL_MIDDLE, cell + CELL_MIDDLE, ROOM_FLOOR_Z + CELL_MIDDLE);
    if (isRoomAt(world, column, cell)) {
        tally.rooms += 1;
        AreaPath here = pathAt(world, standing);
        if (isBuildingPath(world.game, here)) {
            tally.named += 1;
        } else if (tally.otherwiseAt == 0) {
            tally.otherwise = here;
            tally.otherwiseAt = tally.rooms;
        }
        if (!tally.first.exists) {
            tally.first = Maybe!Position.of(standing);
        }
    } else if (isUnderSky(world, column, cell)) {
        tally.open += 1;
        AreaPath here = pathAt(world, standing);
        if (here == pathOf(world.game, CITY)) {
            tally.plain += 1;
        } else if (here == pathOf(world.game, PARK_AREA)) {
            tally.park += 1;
        }
    }
}

size_t memoBytesKept(ref const Game game) {
    size_t kept = 0;
    foreach (ref memo; game.areas.rooms.memos.items.slice()) {
        foreach (held; cast(const(ubyte)[]) memo.bytes[0 .. memo.kind.bytes]) {
            if (held != 0) {
                kept += 1;
            }
        }
    }
    return kept;
}

void roomsForgotten(ref Script world) {
    enterOver(world, Over.city);
    SiteFrame column = upright(world.game.world.graph, walk.ensureStart(world));
    pathAt(world, walk.columnPosition(world, column, ROOM_CELL + CELL_MIDDLE, ROOM_CELL + CELL_MIDDLE, ROOM_FLOOR_Z + CELL_MIDDLE));
    size_t asked = memoBytesKept(world.game);
    Worldgen same = world.game.world.graph.worldgen;
    world.game.rebuildWorld(same);
    size_t left = memoBytesKept(world.game);
    world.check(asked > 0, "asking for a room of the city kept nothing for the next call");
    world.check(left == 0, "%zu bytes that the room rules kept from the last world were still there in the next", left);
}

void cityBuildings(ref Script world) {
    enterOver(world, Over.city);
    Graph* graph = &world.game.world.graph;
    Array!uint grounds = groundsAround(world, BUILDING_FACES);
    BuildingTally tally;
    foreach (ground; grounds.slice()) {
        SiteFrame corner = faceSite(ground, Face.first);
        foreach (index; 0 .. FACE_CORNERS) {
            SiteFrame column = upright(*graph, corner);
            tallyBuildingAt(world, tally, column, ROOM_CELL);
            tallyBuildingAt(world, tally, column, STREET_CELL);
            corner = graph.view.turnSite(forwarded(corner, 1), Turn.right);
        }
    }
    grounds.release();
    char[LINE_CAPACITY] otherwise;
    world.claim(Topic.navigation, "The city's buildings are places in the city named by their use: over the quarters of the faces nearest the city's start, wherever the body stands in a room on a building's ground story, under the floor of the story above, the area is city, then house, apartments, shop, offices, hall or warehouse; wherever it stands with open sky over it the area is the city alone, or the city park it stands in.", tally.rooms > 0 && tally.named == tally.rooms && tally.plain > 0 && tally.plain + tally.park == tally.open, Measure.of("standing in a room", tally.rooms), Measure.of("named by a building's use", tally.named), Measure.of("first room named otherwise", tally.otherwiseAt), Measure.of("as", shown(world.game, tally.otherwise, otherwise[])), Measure.of("standing under open sky", tally.open), Measure.of("named the city alone", tally.plain), Measure.of("named a city park", tally.park));
    if (tally.first.exists) {
        Cost cost = costAt(world, tally.first.value);
        world.claim(Topic.navigation, "Telling which building the body is in costs a few microseconds a call once the plan of the lots around it is known: in the first building room found by the city's start, the least of five rounds of forty calls.", cost.place < CHECK_MICROSECONDS, Measure.of("microseconds a call", cost.place), Measure.of("places deep", cost.depth));
    }
}
