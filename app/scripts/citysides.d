module app.scripts.citysides;

import app.script : Script, materialNamed;
import app.scripts.walk : MOST_PORT_SITES, cellPosition, columnPosition, ensureVertex, generatedAt, waysAt;
import base.maybe : Maybe;
import base.units : Length;
import client.growing : probeWorldPort;
import client.sights : firstCorner;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.structure : SiteFrame, rootSite, siteOf;
import contract.material : Material;

enum float SIDED_REACH = 0.5f;
enum string SUBWAY_RAILING = "base:steel";
enum string SUBWAY_RIM = "base:glazed-tile";
enum int SUBWAY_RAILING_X = 3;
enum int SUBWAY_RAILING_Z = 10;
enum int SUBWAY_RIM_Z = 9;
enum int SUBWAY_MIDDLE = 6;
enum int SUBWAY_WALL_Z = 0;
enum int SUBWAY_BED = -13;
enum int SUBWAY_PLATFORM = -10;
enum int SUBWAY_LOFT = -5;
enum int SUBWAY_TRACK_Z = 10;
enum int PIPE_X = 8;
enum int PIPE_HEIGHT = -2;
enum int PIPE_Z = 7;
enum string PUMP_PIPE = "base:clay";
enum string SUBWAY_BALLAST = "base:gravel";
enum int LOWEST_DOOR = -16;
enum int HIGHEST_DOOR = -9;
enum int DOOR_Z = 4;
enum int DOOR_RUN = 5;
enum string SUBWAY_ABANDONED_WALL = "base:wet-concrete";
enum string RIVER_WATER = "base:water";
enum string PARK_PATH = "base:sandy-loam";
enum int RIVER_LOW = -5;
enum int RIVER_ASIDE = 2;
enum int PARK_EYE = 10;

enum Mirror : ubyte {
    same,
    mirrored,
}

immutable Mirror[2] MIRRORS = [Mirror.same, Mirror.mirrored];

int mirroredCell(Mirror mirror, int x) {
    final switch (mirror) {
        case Mirror.same:
            return x;
        case Mirror.mirrored:
            return -x - 1;
    }
}

float mirroredAt(Mirror mirror, float x) {
    final switch (mirror) {
        case Mirror.same:
            return x;
        case Mirror.mirrored:
            return -x;
    }
}

struct Sided {
    SiteFrame site;
    Mirror mirror;

    Position spot(ref Script world, float x, float y, float z) const {
        return columnPosition(world, site, mirroredAt(mirror, x), y, z);
    }

    bool holds(ref Script world, int x, int y, int z, string material) const {
        Maybe!Material held = generatedAt(world, cellPosition(world, site, mirroredCell(mirror, x), y, z));
        return held.exists && held.value == world.game.materialNamed(material);
    }

    bool isFilled(ref Script world, int x, int y, int z) const {
        Maybe!Material held = generatedAt(world, cellPosition(world, site, mirroredCell(mirror, x), y, z));
        return held.exists && held.value != Material.none;
    }
}

bool isTrack(ref Script world, Sided end) {
    return end.holds(world, 0, SUBWAY_BED, SUBWAY_TRACK_Z, SUBWAY_BALLAST);
}

bool isPumpRoom(ref Script world, Sided end) {
    return end.holds(world, PIPE_X, PIPE_HEIGHT, PIPE_Z, PUMP_PIPE) && !isStation(world, end);
}

bool isArcade(ref Script world, Sided end) {
    return hasRailing(world, end) && !end.isFilled(world, SUBWAY_MIDDLE, SUBWAY_LOFT + 2, SUBWAY_MIDDLE) && end.isFilled(world, SUBWAY_MIDDLE, SUBWAY_PLATFORM + 2, SUBWAY_MIDDLE) && !isPumpRoom(world, end);
}

bool isPassing(ref Script world, Sided end) {
    return isTrack(world, end) && end.isFilled(world, SUBWAY_MIDDLE, SUBWAY_BED + 1, SUBWAY_MIDDLE);
}

bool isStation(ref Script world, Sided end) {
    return end.holds(world, SUBWAY_MIDDLE, SUBWAY_PLATFORM, SUBWAY_RIM_Z, SUBWAY_RIM);
}

bool isEntrance(ref Script world, Sided end) {
    return isStation(world, end) && hasRailing(world, end);
}

bool hasRailing(ref Script world, Sided end) {
    return end.holds(world, SUBWAY_RAILING_X, 0, SUBWAY_RAILING_Z, SUBWAY_RAILING);
}

bool isUnderBridge(ref Script world, Sided end) {
    return end.holds(world, RIVER_ASIDE, RIVER_LOW, SUBWAY_TRACK_Z, RIVER_WATER) && !end.holds(world, SUBWAY_TRACK_Z, RIVER_LOW, RIVER_ASIDE, RIVER_WATER);
}

bool isParkPath(ref Script world, Sided end) {
    return end.holds(world, PARK_EYE, 0, PARK_EYE, PARK_PATH);
}

bool isAbandonedStation(ref Script world, Sided end) {
    return isStation(world, end) && end.holds(world, SUBWAY_MIDDLE, SUBWAY_BED + 1, SUBWAY_WALL_Z, SUBWAY_ABANDONED_WALL);
}

bool isKeptStation(ref Script world, Sided end) {
    return isStation(world, end) && !isAbandonedStation(world, end);
}

int floorUp(ref Script world, Sided end, int z) {
    int y = LOWEST_DOOR;
    while (y < HIGHEST_DOOR && end.isFilled(world, 0, y, z)) {
        y += 1;
    }
    return y;
}

bool isWellDoor(ref Script world, Sided end) {
    return world.game.world.graph.probeWorldPort(siteOf(end.site)) && end.holds(world, 0, SUBWAY_BED, DOOR_Z + DOOR_RUN, SUBWAY_BALLAST) && !end.isFilled(world, 0, floorUp(world, end, DOOR_Z), DOOR_Z);
}

Maybe!Sided ensureSided(alias matches)(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Maybe!Sided found;
    bool isMatched(SiteFrame site) {
        world.game.generateWithin(ensureVertex(*graph, site), Length(SIDED_REACH));
        foreach (way; waysAt(*graph, site)) {
            foreach (mirror; MIRRORS) {
                if (!found.exists && matches(world, Sided(way, mirror))) {
                    found = Maybe!Sided.of(Sided(way, mirror));
                }
            }
        }
        return found.exists;
    }
    firstCorner!isMatched(*graph, rootSite(graph.anchorSlot), MOST_PORT_SITES);
    return found;
}
