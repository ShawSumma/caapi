module app.scripts.structure_subway;

import app.script : Script, materialNamed;
import app.scripts.citysides : DOOR_RUN, DOOR_Z, Mirror, SIDED_REACH, SUBWAY_BED, SUBWAY_LOFT, SUBWAY_MIDDLE, SUBWAY_PLATFORM, SUBWAY_WALL_Z, Sided, ensureSided, floorUp, isAbandonedStation, isEntrance, isTrack, isWellDoor, mirroredCell;
import app.scripts.claims : Measure, Topic, claim;
import climb = app.scripts.climb;
import walk = app.scripts.walk;
import base.hashmap : HashMap, Present;
import base.maybe : Maybe;
import base.units : Length;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.horospheres : edgeOf;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash, forwarded, moveToLevel, rootSite, turnSite;
import contract.material : Material;
import contract.site : SitePart, Turn;
import plugins.game.keys : Key;

immutable string[2] TRACK_MATERIALS = ["base:gravel", "base:steel"];
enum float TUNNEL_LIFT = 4;

void structureCityTunnel(ref Script world) {
    world.structure("city");
    Maybe!Sided found = ensureSided!(isTrack)(world);
    world.check(found.exists, "no track runs under a street near the city's start");
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value.spot(world, 0, SUBWAY_BED + TUNNEL_LIFT, TRACK_MIDDLE), Length(0));
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        const(char)[] floor = walk.nameOf(world, below);
        float under = -world.altitude().value;
        world.claim(Topic.structures, "Subway lines run under the city's streets: a body let go over a track lands on its ballast or a rail, below the street.", world.isOnGround() && walk.isOneOf(world, below, TRACK_MATERIALS[]) && under > 0, Measure.of("standing on", floor), Measure.of("this far under the ground", under));
    }
}

enum size_t MOST_SUBWAY_STOPS = 24;
enum int STAIR_STEPS = 4;
enum int STAIR_TREAD = 2;
enum float STAIR_MIDDLE = 9;
enum float DESCENT_MIDDLE = 5;
enum float DESCENT_TOP = 10.5f;
enum float LEAST_DESCENT = 11;
enum float SUBWAY_SKIN = 0.001f;
enum float TRACK_MIDDLE = 10.5f;
enum float STEPS_MIDDLE = 8;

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

void addDescent(ref Script world, Sided end, ref Stops stops) {
    foreach (step; 1 .. STAIR_STEPS + 1) {
        stops.add(end.spot(world, (step - 0.5f) * STAIR_TREAD, 1 - step, STAIR_MIDDLE));
    }
    int loft = SUBWAY_LOFT;
    int platform = SUBWAY_PLATFORM;
    stops.add(end.spot(world, 8.5f, loft + 1, STAIR_MIDDLE));
    stops.add(end.spot(world, DESCENT_TOP, loft + 1, STAIR_MIDDLE));
    stops.add(end.spot(world, DESCENT_TOP, loft + 1, DESCENT_MIDDLE));
    foreach (step; 1 .. STAIR_STEPS + 1) {
        stops.add(end.spot(world, DESCENT_TOP + 0.5f - step * STAIR_TREAD, loft + 1 - step, DESCENT_MIDDLE));
    }
    stops.add(end.spot(world, 1.5f, platform + 1, DESCENT_MIDDLE));
    stops.add(end.spot(world, 1.5f, platform + 1, 8.5f));
    stops.add(end.spot(world, 6.5f, platform + 1, 8.5f));
    stops.add(end.spot(world, STEPS_MIDDLE, platform, 8.5f));
    stops.add(end.spot(world, STEPS_MIDDLE, platform - 1, 9.5f));
    stops.add(end.spot(world, STEPS_MIDDLE, platform - 1, TRACK_MIDDLE));
}

void structureSubwayWalk(ref Script world) {
    world.structure("city");
    Maybe!Sided found = ensureSided!(isEntrance)(world);
    world.check(found.exists, "no station near the city's start has a street entrance");
    if (!world.isFailed) {
        Sided end = found.value;
        Stops stops;
        addDescent(world, end, stops);
        standAt(world, end.spot(world, -1.5f, 1, STAIR_MIDDLE));
        float street = world.altitude().value;
        bool started = world.isOnGround();
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        float down = cellsDown(world, street);
        world.claim(Topic.structures, "A subway station is reached on foot from the street: from the sidewalk a body walks down the entrance's stair into the concourse, down a second stair onto the platform, and down the platform's steps onto the track.", started && reached == stops.count && world.isOnGround() && walk.isOneOf(world, below, TRACK_MATERIALS[]) && down >= LEAST_DESCENT, Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("cells walked down", down), Measure.of("standing on", walk.nameOf(world, below)));
    }
}

void structureSubwayReturn(ref Script world) {
    world.structure("city");
    Maybe!Sided found = ensureSided!(isEntrance)(world);
    world.check(found.exists, "no station near the city's start has a street entrance");
    if (!world.isFailed) {
        Sided end = found.value;
        Stops down;
        addDescent(world, end, down);
        Stops stops;
        foreach_reverse (stop; down.items[0 .. down.count - 1]) {
            stops.add(stop);
        }
        stops.add(end.spot(world, -1.5f, 1, STAIR_MIDDLE));
        standAt(world, down.items[down.count - 1]);
        bool started = world.isOnGround();
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        world.wait(walk.SETTLE_SECONDS);
        world.claim(Topic.structures, "Nobody is trapped on the track: from it a body climbs the platform's steps, the stair to the concourse and the entrance's stair back to the street.", started && reached == stops.count && world.isOnGround() && world.altitude().value > 0, Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("altitude at the end", world.altitude().value));
    }
}

enum uint LINE_FACES = 80;
enum uint FACE_EDGES = 5;
enum size_t MOST_LINE_SITES = 512;
enum float LINE_REACH = 0.8f;

struct FaceKey {
    ulong face;

    size_t toHash() const {
        return cast(size_t) face;
    }
}

uint tracksUnder(ref Script world, SiteFrame corner) {
    Graph* graph = &world.game.world.graph;
    uint tracks = 0;
    foreach (_; 0 .. FACE_EDGES) {
        world.game.generateWithin(walk.ensureVertex(*graph, corner), Length(LINE_REACH));
        if (isTrack(world, Sided(corner, Mirror.same))) {
            tracks += 1;
        }
        corner = graph.view.moveToLevel(graph.view.turnSite(forwarded(corner, 1), Turn.right), 0);
    }
    return tracks;
}

void structureSubwayLines(ref Script world) {
    world.structure("city");
    Graph* graph = &world.game.world.graph;
    SiteFrame[MOST_LINE_SITES] sites;
    HashMap!(FaceKey, Present) seen;
    sites[0] = graph.view.moveToLevel(rootSite(graph.anchorSlot), 0);
    size_t count = 1;
    size_t next = 0;
    uint faces = 0;
    uint[FACE_EDGES + 1] having;
    while (faces < LINE_FACES && next < count) {
        SiteFrame site = sites[next];
        next += 1;
        FaceKey face = FaceKey(graph.view.ensureSiteHash(site, SitePart.face));
        if (seen.find(face) is null) {
            seen.insert(face, Present.init);
            having[tracksUnder(world, site)] += 1;
            faces += 1;
            SiteFrame corner = site;
            foreach (_; 0 .. FACE_EDGES) {
                if (count < sites.length) {
                    sites[count] = graph.view.moveToLevel(graph.view.turnSite(corner, Turn.left), 0);
                    count += 1;
                }
                corner = graph.view.moveToLevel(graph.view.turnSite(forwarded(corner, 1), Turn.right), 0);
            }
        }
    }
    seen.release();
    uint joined = having[3] + having[4] + having[5];
    world.claim(Topic.structures, "The subway is lines, not a web: a track that comes in under a crossing always goes on, at more than two crossings in three straight through to one other street and only at the rest to more.", faces == LINE_FACES && having[1] == 0 && having[2] > 2 * joined && joined > 0 && having[0] > 0, Measure.of("crossings", faces), Measure.of("with no track", having[0]), Measure.of("where a track ends", having[1]), Measure.of("on a line", having[2]), Measure.of("where three meet", having[3]), Measure.of("where four meet", having[4]), Measure.of("where five meet", having[5]));
}

enum double INTO_SHAFT_SECONDS = 0.15;
enum float DOORWAY_STAND = 0.3f;
enum float BESIDE_SEAM = 0.5f;
enum float MOST_DOOR_DROP = 1.5f;
enum string CITY_WELL_STAIR = "base:steel";

void structureSubwayWell(ref Script world) {
    world.structure("city");
    Maybe!Sided found = ensureSided!(isWellDoor)(world);
    world.check(found.exists, "no port near the city's start has a doorway to the subway");
    if (!world.isFailed) {
        Sided end = found.value;
        int door = floorUp(world, end, DOOR_Z);
        float half = BESIDE_SEAM;
        if (!end.holds(world, 0, door - 1, DOOR_Z - 1, CITY_WELL_STAIR)) {
            half = -BESIDE_SEAM;
        }
        bool level = end.holds(world, 0, door - 1, DOOR_Z - 1, CITY_WELL_STAIR) || end.holds(world, -1, door - 1, DOOR_Z - 1, CITY_WELL_STAIR);
        Stops stops;
        foreach_reverse (z; DOOR_Z .. DOOR_Z + DOOR_RUN) {
            stops.add(end.spot(world, half, floorUp(world, end, z), z + DOORWAY_STAND));
        }
        standAt(world, end.spot(world, 0, SUBWAY_BED + 2, TRACK_MIDDLE));
        bool started = world.isOnGround();
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        float atDoor = world.altitude().value;
        world.hold(Key.forward);
        world.wait(INTO_SHAFT_SECONDS);
        world.release(Key.forward);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        float dropped = cellsDown(world, atDoor);
        world.claim(Topic.structures, "At a port a passage leads from the subway's track into the well's shaft, level with a tread of the well's stair: a body walks from the track through the doorway onto the stair without falling.", started && level && reached == stops.count && world.isOnGround() && walk.isMaterial(world, below, CITY_WELL_STAIR) && dropped < MOST_DOOR_DROP, Measure.of("doorway's floor (cells under the road)", -door), Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("cells dropped past the doorway", dropped), Measure.of("standing on", walk.nameOf(world, below)));
    }
}

enum string HALL_LAMP = "base:light-panel";
enum int HALL_LAST = 11;

struct HallCount {
    uint cells;
    uint seen;
    uint lamps;
}

HallCount hallLamps(ref Script world, Sided end) {
    Material lamp = world.game.materialNamed(HALL_LAMP);
    HallCount hall;
    foreach (z; SUBWAY_WALL_Z .. HALL_LAST + 1) {
        foreach (x; SUBWAY_WALL_Z .. HALL_LAST + 1) {
            foreach (y; SUBWAY_BED .. 0) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, end.site, mirroredCell(end.mirror, x), y, z));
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
    Maybe!Sided found = ensureSided!(isAbandonedStation)(world);
    world.check(found.exists, "no abandoned station lies near the city's start");
    if (!world.isFailed) {
        Sided end = found.value;
        world.game.generateWithin(end.spot(world, SUBWAY_MIDDLE, SUBWAY_BED, SUBWAY_MIDDLE), Length(SIDED_REACH));
        HallCount hall = hallLamps(world, end);
        uint entrances = 0;
        if (isEntrance(world, end)) {
            entrances = 1;
        }
        world.claim(Topic.structures, "An abandoned subway station is dark and shut: no lamp hangs in its hall and no stair comes down to it from the street.", hall.seen == hall.cells && hall.lamps == 0 && entrances == 0, Measure.of("cells of the hall seen", hall.seen), Measure.of("cells of the hall", hall.cells), Measure.of("lamps", hall.lamps), Measure.of("entrances at its corner", entrances));
    }
}
