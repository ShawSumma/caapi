module check.citysides;

import check.script : Script;
import check.walk : MOST_PORT_SITES, cellPosition, columnPosition, ensureVertex, generatedAt, waysAt;
import base.maybe : Maybe;
import base.units : Length;
import client.growing : probeWorldPort;
import client.sights : firstCorner;
import common.graph : Graph;
import common.material : Material;
import common.position : Position;
import common.worldgen.structure : SiteFrame, rootSite, siteOf;
import plugins.blocks.blocks : Materials;

enum float SIDED_REACH = 0.5f;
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
enum int LOWEST_DOOR = -16;
enum int HIGHEST_DOOR = -9;
enum int DOOR_Z = 4;
enum int DOOR_RUN = 5;
enum int RIVER_LOW = -5;
enum int RIVER_ASIDE = 2;

ref const(Materials) laidIn(return ref const Script world) {
    return world.content.places.blocks.materials;
}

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

    bool holds(ref Script world, int x, int y, int z, Material material) const {
        Maybe!Material held = generatedAt(world, cellPosition(world, site, mirroredCell(mirror, x), y, z));
        return held.exists && held.value == material;
    }

    bool isFilled(ref Script world, int x, int y, int z) const {
        Maybe!Material held = generatedAt(world, cellPosition(world, site, mirroredCell(mirror, x), y, z));
        return held.exists && held.value != Material.none;
    }
}

bool isTrack(ref Script world, Sided end) {
    return end.holds(world, 0, SUBWAY_BED, SUBWAY_TRACK_Z, laidIn(world).ballast);
}

bool isPumpRoom(ref Script world, Sided end) {
    return end.holds(world, PIPE_X, PIPE_HEIGHT, PIPE_Z, laidIn(world).pipe) && !isStation(world, end);
}

bool isArcade(ref Script world, Sided end) {
    return hasRailing(world, end) && !end.isFilled(world, SUBWAY_MIDDLE, SUBWAY_LOFT + 2, SUBWAY_MIDDLE) && end.isFilled(world, SUBWAY_MIDDLE, SUBWAY_PLATFORM + 2, SUBWAY_MIDDLE) && !isPumpRoom(world, end);
}

bool isPassing(ref Script world, Sided end) {
    return isTrack(world, end) && end.isFilled(world, SUBWAY_MIDDLE, SUBWAY_BED + 1, SUBWAY_MIDDLE);
}

bool isStation(ref Script world, Sided end) {
    return end.holds(world, SUBWAY_MIDDLE, SUBWAY_PLATFORM, SUBWAY_RIM_Z, laidIn(world).platformEdge);
}

bool isEntrance(ref Script world, Sided end) {
    return isStation(world, end) && hasRailing(world, end);
}

bool hasRailing(ref Script world, Sided end) {
    return end.holds(world, SUBWAY_RAILING_X, 0, SUBWAY_RAILING_Z, laidIn(world).entrance);
}

bool isUnderBridge(ref Script world, Sided end) {
    return end.holds(world, RIVER_ASIDE, RIVER_LOW, SUBWAY_TRACK_Z, laidIn(world).water) && !end.holds(world, SUBWAY_TRACK_Z, RIVER_LOW, RIVER_ASIDE, laidIn(world).water);
}

bool isAbandonedStation(ref Script world, Sided end) {
    return isStation(world, end) && end.holds(world, SUBWAY_MIDDLE, SUBWAY_BED + 1, SUBWAY_WALL_Z, laidIn(world).abandoned.wall);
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
    return world.game.world.graph.probeWorldPort(siteOf(end.site)) && end.holds(world, 0, SUBWAY_BED, DOOR_Z + DOOR_RUN, laidIn(world).ballast) && !end.isFilled(world, 0, floorUp(world, end, DOOR_Z), DOOR_Z);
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
