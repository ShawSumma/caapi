module app.scripts.structure_subway;

import common.graph : Graph;
import common.character.controller : MovementMode;
import common.position : Position;
import common.worldgen.horospheres : edgeOf;
import common.worldgen.structure : edgeCells;
import app.script : Script, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import base.maybe : Maybe;
import base.units : Length;
import contract.material : Material;
import plugins.game.keys : Key;
import walk = app.scripts.walk;
import climb = app.scripts.climb;

enum string TUNNEL_MATERIAL = "base:gravel";
immutable string[2] TRACK_MATERIALS = ["base:gravel", "base:steel"];
enum uint TUNNEL_RINGS = 3;
enum float TUNNEL_LIFT = 0.12f;

void structureCityTunnel(ref Script world) {
    world.structure("city");
    walk.spawn(world);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, world.game.materialNamed(TUNNEL_MATERIAL), TUNNEL_RINGS);
    world.check(found.exists, "no track bed lies within %u hops of the city's start", TUNNEL_RINGS);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(TUNNEL_LIFT));
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        const(char)[] floor = walk.nameOf(world,below);
        float under = -world.altitude().value;
        world.claim(Topic.structures, "Subway lines run under the city's streets: a body let go over a track lands on its ballast or a rail, below the street.", world.isOnGround() && walk.isOneOf(world,below, TRACK_MATERIALS[]) && under > 0, Measure.of("standing on", floor), Measure.of("this far under the ground", under));
    }
}

enum string PLATFORM_EDGE = "base:pollen";
enum string MEZZANINE_MATERIAL = "base:ceiling-tile";
enum uint SUBWAY_RINGS = 4;
enum float PLATFORM_LIFT = 0.05f;

float standOn(ref Script world, Position at) {
    world.mode(MovementMode.noclip);
    world.game.placeAt(at, Length(PLATFORM_LIFT));
    world.mode(MovementMode.walk);
    world.wait(walk.LANDING_SECONDS);
    return -world.altitude().value;
}

bool isStandingOn(ref Script world, string material) {
    return world.isOnGround() && walk.isMaterial(world,walk.lookBelow(world), material);
}

void structureSubwayStation(ref Script world) {
    world.structure("city");
    walk.spawn(world);
    Maybe!Position rim = walk.ensureNearest(world, world.game.characterState.position, world.game.materialNamed(PLATFORM_EDGE), SUBWAY_RINGS);
    world.check(rim.exists, "no platform's edge lies within %u hops of the city's start", SUBWAY_RINGS);
    if (!world.isFailed) {
        Maybe!Position track = walk.ensureNearest(world, rim.value, world.game.materialNamed(TUNNEL_MATERIAL), 0);
        float bed = -float.infinity;
        if (track.exists) {
            bed = depthAt(world, track.value);
        }
        float edge = depthAt(world, rim.value);
        float platform = standOn(world, rim.value);
        bool onPlatform = isStandingOn(world, PLATFORM_EDGE);
        world.claim(Topic.structures, "A subway station has platforms above its track: a body set down on a platform's edge stands on it below the street, and the edge lies higher than the ballast of the track beside it.", onPlatform && platform > 0 && edge < bed, Measure.of("standing this far under the street", platform), Measure.of("platform's edge this far under it", edge), Measure.of("ballast this far under it", bed));
    }
}

float depthAt(ref Script world, Position at) {
    world.mode(MovementMode.noclip);
    world.game.placeAt(at, Length(0));
    return -world.altitude().value;
}

void structureSubwayMezzanine(ref Script world) {
    world.structure("city");
    walk.spawn(world);
    Maybe!Position mezzanine = walk.ensureNearest(world, world.game.characterState.position, world.game.materialNamed(MEZZANINE_MATERIAL), SUBWAY_RINGS);
    world.check(mezzanine.exists, "no mezzanine lies within %u hops of the city's start", SUBWAY_RINGS);
    if (!world.isFailed) {
        Maybe!Position rim = walk.ensureNearest(world, mezzanine.value, world.game.materialNamed(PLATFORM_EDGE), 0);
        float concourse = standOn(world, mezzanine.value);
        bool onConcourse = isStandingOn(world, MEZZANINE_MATERIAL);
        float platform = -float.infinity;
        if (rim.exists) {
            platform = standOn(world, rim.value);
        }
        world.claim(Topic.structures, "A deep subway station has a mezzanine between its platforms and the street: a body set down on a mezzanine floor stands on it below the street and above the nearest platform.", onConcourse && concourse > 0 && concourse < platform, Measure.of("mezzanine this far under the street", concourse), Measure.of("platform this far under the street", platform));
    }
}

enum size_t MOST_SUBWAY_STOPS = 24;
enum int ENTRANCE_STEPS = 6;
enum int MEZZANINE_STEPS = 4;
enum int TRANSFER_STEPS = 4;
enum int TRANSFER_START_X = 8;
enum int MOST_HEADROOM = 12;
enum int LEAST_HEADROOM = 4;
enum int PLATFORM_RISE = 2;
enum float LEAST_ENTRANCE_DESCENT = 10;
enum float LEAST_TRANSFER_DESCENT = 3;
enum float SUBWAY_SKIN = 0.001f;
immutable string[2] PLATFORM_MATERIALS = ["base:concrete", "base:pollen"];
immutable string[2] DEEP_FLOORS = ["base:gravel", "base:steel"];

struct Stops {
    Position[MOST_SUBWAY_STOPS] items;
    size_t count;

    void add(Position stop) {
        assert(count < MOST_SUBWAY_STOPS);
        items[count] = stop;
        count += 1;
    }
}

float cellsDown(ref Script world, float from) {
    Graph* graph = &world.game.world.graph;
    return (from - world.altitude().value) / (graph.view.edgeOf() / edgeCells(graph.layout.dimension));
}

void standAt(ref Script world, Position floor) {
    world.mode(MovementMode.noclip);
    world.game.placeAt(floor, Length(world.game.bodyExtent().value + SUBWAY_SKIN));
    world.mode(MovementMode.walk);
    world.wait(walk.SETTLE_SECONDS);
}

void structureSubwayWalk(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(walk.isDeepEntrance)(world);
    world.check(found.exists, "no deep station near the city's start has a street entrance");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        Stops stops;
        foreach (step; 1 .. ENTRANCE_STEPS + 1) {
            stops.add(end.spot(world, 3, 1 - step, 3.5f + step));
        }
        stops.add(end.spot(world, 3, -ENTRANCE_STEPS + 1, 4.5f + ENTRANCE_STEPS));
        stops.add(end.spot(world, 4, -ENTRANCE_STEPS + 1, 5.5f + ENTRANCE_STEPS));
        foreach (step; 1 .. MEZZANINE_STEPS + 1) {
            stops.add(end.spot(world, 4, -ENTRANCE_STEPS + 1 - step, 11.5f + step));
        }
        stops.add(end.spot(world, 4, -ENTRANCE_STEPS - MEZZANINE_STEPS, 12.5f + MEZZANINE_STEPS));
        standAt(world, end.spot(world, 3, 1, 2.5f));
        float street = world.altitude().value;
        bool started = world.isOnGround();
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        float down = cellsDown(world, street);
        world.claim(Topic.structures, "A deep subway station is reached on foot from the street: from the sidewalk a body walks down the street entrance's stair to the mezzanine, across it and down the mezzanine's stair onto a platform.", started && reached == stops.count && world.isOnGround() && walk.isOneOf(world,below, PLATFORM_MATERIALS[]) && down >= LEAST_ENTRANCE_DESCENT, Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("cells walked down", down), Measure.of("standing on", walk.nameOf(world,below)));
    }
}

bool isWalkableTransfer(ref Script world, walk.Sided end) {
    return walk.isTransfer(world, end) && end.holds(world, TRANSFER_START_X, walk.SUBWAY_TRANSFER_Y, 0, "base:gravel");
}

void structureSubwayTransfer(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(isWalkableTransfer)(world);
    world.check(found.exists, "no transfer from a shallow line to a deep one lies near the city's start");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        int shallow = walk.SUBWAY_TRANSFER_Y + 1;
        Stops stops;
        stops.add(end.spot(world, 4, shallow, 0.5f));
        stops.add(end.spot(world, 4, shallow, 3.5f));
        foreach (step; 1 .. TRANSFER_STEPS + 1) {
            stops.add(end.spot(world, 4, shallow - step, 3.5f + step));
        }
        stops.add(end.spot(world, 4, shallow - TRANSFER_STEPS, 5.5f + TRANSFER_STEPS));
        stops.add(end.spot(world, 0, shallow - TRANSFER_STEPS, 5.5f + TRANSFER_STEPS));
        standAt(world, end.spot(world, TRANSFER_START_X, shallow, 0.5f));
        float bore = world.altitude().value;
        bool started = world.isOnGround();
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        float down = cellsDown(world, bore);
        world.claim(Topic.structures, "A transfer joins a shallow subway line to the deep line it crosses: a body walks from the shallow line's track down the passage's stair and onto the deep line's track.", started && reached == stops.count && world.isOnGround() && walk.isOneOf(world,below, DEEP_FLOORS[]) && down >= LEAST_TRANSFER_DESCENT, Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("cells walked down", down), Measure.of("standing on", walk.nameOf(world,below)));
    }
}

enum double INTO_SHAFT_SECONDS = 0.15;
enum float MOST_DOOR_DROP = 1.5f;
enum string CITY_WELL_STAIR = "base:steel";

void structureSubwayWell(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(walk.isWellDoor)(world);
    world.check(found.exists, "no subway line near the city's start ends at a port with a doorway");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        int door = walk.floorUp(world, end, walk.DOOR_Z);
        bool level = end.holds(world, 0, door - 1, walk.DOOR_Z - 1, CITY_WELL_STAIR) || end.holds(world, -1, door - 1, walk.DOOR_Z - 1, CITY_WELL_STAIR);
        Stops stops;
        foreach_reverse (z; walk.DOOR_Z .. walk.DOOR_Z + walk.DOOR_RUN) {
            stops.add(end.spot(world, 0, walk.floorUp(world, end, z), z + 0.5f));
        }
        standAt(world, end.spot(world, 0, walk.floorUp(world, end, walk.DOOR_Z + walk.DOOR_RUN), walk.DOOR_Z + walk.DOOR_RUN + 0.5f));
        bool started = world.isOnGround();
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        float atDoor = world.altitude().value;
        world.hold(Key.forward);
        world.wait(INTO_SHAFT_SECONDS);
        world.release(Key.forward);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        float dropped = cellsDown(world, atDoor);
        world.claim(Topic.structures, "Where a subway line ends short of a port, a doorway leads from its track into the well's shaft, level with a tread of the well's stair: a body walks from the track through the doorway onto the stair without falling.", started && level && reached == stops.count && world.isOnGround() && walk.isMaterial(world,below, CITY_WELL_STAIR) && dropped < MOST_DOOR_DROP, Measure.of("doorway's floor (cells under the road)", -door), Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("cells dropped past the doorway", dropped), Measure.of("standing on", walk.nameOf(world,below)));
    }
}

int firstSolidDown(ref Script world, walk.Sided end, int x, int from, int z) {
    int y = from;
    while (y > from - MOST_HEADROOM && !end.isFilled(world, x, y, z)) {
        y -= 1;
    }
    return y;
}

void structureShallowPlatform(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(walk.isShallowStation)(world);
    world.check(found.exists, "no shallow station lies near the city's start");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        int floor = walk.SHALLOW_RIM + 1;
        int headroom = 0;
        while (headroom < MOST_HEADROOM && !end.isFilled(world, 4, floor + headroom, walk.SUBWAY_MIDDLE)) {
            headroom += 1;
        }
        int rise = firstSolidDown(world, end, 4, floor, walk.SUBWAY_MIDDLE) - firstSolidDown(world, end, 0, floor, walk.SUBWAY_MIDDLE);
        Stops stops;
        stops.add(end.spot(world, 4.5f, floor, 16.5f));
        standAt(world, end.spot(world, 4.5f, floor, 7.5f));
        bool stood = world.isOnGround();
        float start = world.traveled().value;
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        world.claim(Topic.structures, "A shallow subway platform stands two cells over the ballast with at least four cells clear over it under the street, and a body set on it stands and walks its length.", headroom >= LEAST_HEADROOM && rise == PLATFORM_RISE && stood && reached == stops.count && world.isOnGround() && walk.isOneOf(world,below, PLATFORM_MATERIALS[]), Measure.of("cells clear over the platform", headroom), Measure.of("platform over the ballast (cells)", rise), Measure.of("walked", world.traveled().value - start), Measure.of("standing on", walk.nameOf(world,below)));
    }
}

enum string HALL_LAMP = "base:light-panel";
enum int HALL_LOW_X = -6;
enum int HALL_HIGH_X = 5;
enum int HALL_TOP = -2;
enum int HALL_FIRST_Z = 6;
enum int HALL_LAST_Z = 17;

struct HallCount {
    uint cells;
    uint seen;
    uint lamps;
}

HallCount hallLamps(ref Script world, walk.Sided end, int bed) {
    Material lamp = world.game.materialNamed(HALL_LAMP);
    HallCount hall;
    foreach (z; HALL_FIRST_Z .. HALL_LAST_Z + 1) {
        foreach (x; HALL_LOW_X .. HALL_HIGH_X + 1) {
            foreach (y; bed .. HALL_TOP + 1) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, end.site, walk.mirroredCell(end.mirror, x), y, z));
                hall.cells += 1;
                if (held.exists) {
                    hall.seen += 1;
                    if (held.value == lamp) {
                        hall.lamps += 1;
                    }
                }
            }
        }
    }
    return hall;
}

void structureSubwayAbandoned(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(walk.isAbandonedStation)(world);
    world.check(found.exists, "no station of an abandoned line lies near the city's start");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        int bed = walk.SHALLOW_BALLAST;
        if (walk.isStation(world, end, walk.DEEP_RIM)) {
            bed = walk.LOWEST_BORE;
        }
        world.game.generateWithin(end.spot(world, 0, bed, walk.SUBWAY_MIDDLE), Length(walk.SIDED_REACH));
        HallCount hall = hallLamps(world, end, bed);
        uint entrances = 0;
        if (walk.isEntrance(world, end)) {
            entrances = 1;
        }
        world.claim(Topic.structures, "A station on an abandoned subway line is dark and shut: no lamp hangs in its hall and no stair comes down to it from the street.", hall.seen == hall.cells && hall.lamps == 0 && entrances == 0, Measure.of("cells of the hall seen", hall.seen), Measure.of("cells of the hall", hall.cells), Measure.of("lamps", hall.lamps), Measure.of("entrances at its end", entrances));
    }
}

enum int THROUGH_CELLS = 10;
enum int JOINT_CELLS = 4;
enum int BORE_CLEAR = 4;
enum string RAIL_MATERIAL = "base:steel";
immutable int[4] TRACK_CELLS = [-2, -1, 0, 1];
immutable int[2] RAIL_CELLS = [-2, 1];
immutable int[2] RIM_CELLS = [-3, 2];

struct Line {
    int bed;
    int rim;
}

Line lineOf(ref Script world, walk.Sided end) {
    if (end.holds(world, walk.SUBWAY_RIM_X, walk.DEEP_RIM, 1, walk.SUBWAY_RIM)) {
        return Line(walk.LOWEST_BORE, walk.DEEP_RIM);
    } else {
        return Line(walk.SHALLOW_BALLAST, walk.SHALLOW_RIM);
    }
}

bool isRailCell(ref Script world, walk.Sided end, int x, int y, int z, int bed) {
    return y == bed + 1 && (x == RAIL_CELLS[0] || x == RAIL_CELLS[1]) && end.holds(world, x, y, z, RAIL_MATERIAL);
}

uint blockedOverTrack(ref Script world, walk.Sided end, int bed, int from, int to) {
    uint blocked = 0;
    foreach (z; from .. to) {
        foreach (x; TRACK_CELLS) {
            foreach (y; bed + 1 .. bed + 1 + BORE_CLEAR) {
                if (end.isFilled(world, x, y, z) && !isRailCell(world, end, x, y, z, bed)) {
                    blocked += 1;
                }
            }
        }
    }
    return blocked;
}

uint rimsMissing(ref Script world, walk.Sided end, int rim, int from, int to) {
    uint missing = 0;
    foreach (z; from .. to) {
        foreach (x; RIM_CELLS) {
            if (!end.holds(world, x, rim, z, walk.SUBWAY_RIM)) {
                missing += 1;
            }
        }
    }
    return missing;
}

void structureSubwayThrough(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(walk.isContinuedStation)(world);
    world.check(found.exists, "no station near the city's start continues across a vertex");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        Line line = lineOf(world, end);
        int bed = line.bed;
        uint blocked = blockedOverTrack(world, end, bed, -THROUGH_CELLS, THROUGH_CELLS);
        uint missing = rimsMissing(world, end, line.rim, -JOINT_CELLS, JOINT_CELLS);
        Stops stops;
        stops.add(end.spot(world, 0, bed + 1, 0.5f));
        stops.add(end.spot(world, 0, bed + 1, 0.5f - THROUGH_CELLS));
        standAt(world, end.spot(world, 0, bed + 1, THROUGH_CELLS - 0.5f));
        bool started = world.isOnGround();
        float start = world.traveled().value;
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        world.claim(Topic.structures, "A station that continues across a vertex is whole through the joint: for ten cells either side of it nothing but the line's own two rails stands in the four cells over the ballast, both platform edges run unbroken for the four cells either side of it, short of the entrances' stairs, and a body walks the track bed from one edge into the next.", blocked == 0 && missing == 0 && started && reached == stops.count && world.isOnGround() && walk.isOneOf(world,below, DEEP_FLOORS[]), Measure.of("cells blocked over the track", blocked), Measure.of("platform edge cells missing", missing), Measure.of("ballast (cells under the road)", -bed), Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("walked", world.traveled().value - start), Measure.of("standing on", walk.nameOf(world,below)));
    }
}

enum int UNDER_CELLS = 10;
enum int UNDER_AT = 2;

bool isDeepCrossing(ref Script world, walk.Sided end) {
    return isWalkableTransfer(world, end) && end.holds(world, 0, walk.LOWEST_BORE, -UNDER_CELLS, "base:gravel");
}

void structureSubwayUnder(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(isDeepCrossing)(world);
    world.check(found.exists, "no deep line near the city's start runs on under a shallow one");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        int floor = walk.LOWEST_BORE + 1;
        int headroom = 0;
        while (headroom < MOST_HEADROOM && !end.isFilled(world, 0, floor + headroom, UNDER_AT)) {
            headroom += 1;
        }
        bool roofed = end.holds(world, 0, walk.SHALLOW_BALLAST, UNDER_AT, "base:gravel");
        Stops stops;
        stops.add(end.spot(world, 0, floor, 0.5f));
        stops.add(end.spot(world, 0, floor, 0.5f - UNDER_CELLS));
        standAt(world, end.spot(world, 0, floor, UNDER_CELLS - 0.5f));
        bool started = world.isOnGround();
        float start = world.traveled().value;
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        world.claim(Topic.structures, "Where a deep subway line passes under a shallow one its bore stays walkable: under the shallow line's ballast a body walks the deep track bed through the crossing from one edge into the next.", roofed && started && reached == stops.count && world.isOnGround() && walk.isOneOf(world,below, DEEP_FLOORS[]), Measure.of("cells clear over the deep ballast at the crossing", headroom), Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("walked", world.traveled().value - start), Measure.of("standing on", walk.nameOf(world,below)));
    }
}
