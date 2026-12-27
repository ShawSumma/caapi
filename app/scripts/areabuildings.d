module app.scripts.areabuildings;

import app.script : Script;
import app.scripts.areapaths : CHECK_MICROSECONDS, Cost, LIBRARY_AREA, SETTLED_SECONDS, areaOf, costAt, generatedCell, isOpenCell, isSolidCell, pathAt, pathOf, shown, upright;
import app.scripts.citysides : SUBWAY_BALLAST, SUBWAY_BED, SUBWAY_MIDDLE, SUBWAY_PLATFORM, Sided, ensureSided, isEntrance, isStation;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.grounds : groundsAround;
import app.scripts.views : viewColumn;
import walk = app.scripts.walk;
import base.array : Array;
import base.maybe : Maybe;
import base.units : Length;
import client.tilepaint : FACE_CORNERS;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.generation : Worldgen;
import common.worldgen.structure : SiteFrame, faceSite, forwarded, turnSite;
import contract.material : Material;
import contract.site : Turn;
import geometry.honeycomb : Face;
import plugins.game.areas : AreaId, AreaPath, areaPathAt;
import plugins.game.game : Game;
import plugins.game.hud : LINE_CAPACITY;

enum string CITY_AREA = "grounds:city-area";
enum string SUBWAY_AREA = "blocks:subway-area";
enum string STATION_AREA = "blocks:station-area";
enum string PARK_AREA = "blocks:park-area";
enum float STAND_OVER = 1.5f;
enum float PLATFORM_Z = 8.5f;
enum int TRACK_Z = 10;

bool isPassingBore(ref Script world, Sided end) {
    return end.holds(world, SUBWAY_MIDDLE, SUBWAY_BED, TRACK_Z, SUBWAY_BALLAST) && !isStation(world, end);
}

AreaPath pathStandingAt(ref Script world, Position at) {
    world.mode(MovementMode.noclip);
    world.game.placeAt(at, Length(0));
    world.wait(SETTLED_SECONDS);
    return world.game.areas.current;
}

void cityPlaces(ref Script world) {
    world.structure("city");
    Maybe!Sided station = ensureSided!isEntrance(world);
    Maybe!Sided passing = ensureSided!isPassingBore(world);
    world.check(station.exists && passing.exists, "no kept station with an entrance, or no tunnel without a station, lies under a street near the city's start");
    if (!world.isFailed) {
        float middle = SUBWAY_MIDDLE + 0.5f;
        float track = TRACK_Z + 0.5f;
        AreaPath street = pathStandingAt(world, station.value.spot(world, track, STAND_OVER, track));
        AreaPath platform = pathStandingAt(world, station.value.spot(world, middle, SUBWAY_PLATFORM + STAND_OVER, PLATFORM_Z));
        AreaPath tunnel = pathStandingAt(world, passing.value.spot(world, middle, SUBWAY_BED + STAND_OVER, track));
        char[LINE_CAPACITY] streetShown;
        char[LINE_CAPACITY] platformShown;
        char[LINE_CAPACITY] tunnelShown;
        bool named = street == pathOf(world.game, CITY_AREA) && platform == pathOf(world.game, CITY_AREA, SUBWAY_AREA, STATION_AREA) && tunnel == pathOf(world.game, CITY_AREA, SUBWAY_AREA);
        world.claim(Topic.navigation, "The city's subway is a place under its streets and a station a place in the subway: standing on a station's platform the area is city, subway, station; between the rails of a tunnel with no station it is city, subway; on the street over the station it is the city alone.", named, Measure.of("on the street", shown(world.game, street, streetShown[])), Measure.of("on the platform", shown(world.game, platform, platformShown[])), Measure.of("in the tunnel", shown(world.game, tunnel, tunnelShown[])));
    }
}

enum string BACKROOMS_AREA = "grounds:backrooms-area";
immutable string[4] LEVEL_AREAS = ["backrooms:offices-area", "backrooms:houses-area", "backrooms:mazes-area", "backrooms:works-area"];
enum int LEVEL_SWEEP_TOP = 40;
enum int LEVEL_SWEEP_BOTTOM = -120;
enum float LEVEL_SWEEP_ACROSS = 6.5f;

void backroomsLevels(ref Script world) {
    world.structure("backrooms");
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
        if (index < LEVEL_AREAS.length && path == pathOf(world.game, BACKROOMS_AREA, LEVEL_AREAS[index])) {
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

bool isOnLevel(ref Script world, SiteFrame column, int z, string area) {
    AreaPath here = areaPathAt(world.game, walk.columnPosition(world, column, LEVEL_SWEEP_ACROSS, LEVEL_SWEEP_ACROSS, z + 0.5f));
    return here.leaf() == Maybe!AreaId.of(areaOf(world.game, area).value);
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

void levelView(string area)(ref Script view) {
    view.structure("backrooms");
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
    view.check(longest.length > 0, "nothing is open at any height the backrooms name %s", area.ptr);
    if (!view.isFailed) {
        float across = longest.y + LEVEL_EYE_INSET;
        float eye = longest.z + LEVEL_EYE_INSET;
        float from = longest.from + LEVEL_EYE_INSET;
        viewColumn(view, longest.column, from, across, eye, from + LEVEL_AIM_AHEAD, across, eye);
    }
}

enum string LIBRARY_HALL_AREA = "library:hall-area";
enum string ATRIUM_AREA = "library:atrium-area";
enum size_t LIBRARY_FACES = 60;
enum float QUARTER_MIDDLE = 5.5f;
enum int HALL_TABLE_Z = 1;
enum int MIDDLE_FLOOR_Z = 0;
enum int BEYOND_BALCONY = 9;
enum string HALL_TABLE = "base:wood-planks";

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
    world.structure("library");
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
            bool table = walk.isMaterial(world, walk.generatedAt(world, walk.cellPosition(world, column, middle, middle, HALL_TABLE_Z)), HALL_TABLE);
            Maybe!Material floor = walk.generatedAt(world, walk.cellPosition(world, column, BEYOND_BALCONY, BEYOND_BALCONY, MIDDLE_FLOOR_Z));
            bool open = floor.exists && floor.value == Material.none;
            tally.quarters += 1;
            if (here == pathOf(world.game, LIBRARY_AREA, LIBRARY_HALL_AREA)) {
                tally.halls += 1;
                if (table) {
                    tally.tabled += 1;
                }
            } else if (here == pathOf(world.game, LIBRARY_AREA, ATRIUM_AREA)) {
                tally.atria += 1;
                if (open) {
                    tally.open += 1;
                }
            } else if (here == pathOf(world.game, LIBRARY_AREA)) {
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

immutable string[6] BUILDING_AREAS = ["blocks:house-area", "blocks:apartments-area", "blocks:shop-area", "blocks:offices-area", "blocks:hall-area", "blocks:warehouse-area"];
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
    if (path.count != 2 || path.areas[0] != areaOf(game, CITY_AREA).value) {
        return false;
    } else {
        size_t index = 0;
        while (index < BUILDING_AREAS.length && path.areas[1] != areaOf(game, BUILDING_AREAS[index]).value) {
            index += 1;
        }
        return index < BUILDING_AREAS.length;
    }
}

immutable string[2] STREET_TREE = ["base:oak-log", "base:oak-leaves"];

bool isRoomAt(ref Script world, SiteFrame column, int cell) {
    bool covered = false;
    foreach (z; CEILINGS_Z) {
        covered = covered || (isSolidCell(world, column, cell, cell, z) && !walk.isOneOf(world, generatedCell(world, column, cell, cell, z), STREET_TREE[]));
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
        if (here == pathOf(world.game, CITY_AREA)) {
            tally.plain += 1;
        } else if (here == pathOf(world.game, CITY_AREA, PARK_AREA)) {
            tally.park += 1;
        }
    }
}

size_t memoBytesKept(ref const Game game) {
    size_t kept = 0;
    foreach (ref memo; game.areas.rooms.memos.items.slice()) {
        foreach (held; cast(const(ubyte)[]) memo.bytes[0 .. memo.size]) {
            if (held != 0) {
                kept += 1;
            }
        }
    }
    return kept;
}

void roomsForgotten(ref Script world) {
    world.structure("city");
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
    world.structure("city");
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
