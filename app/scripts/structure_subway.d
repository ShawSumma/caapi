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

enum size_t MOST_SUBWAY_STOPS = 24;
enum int STAIR_STEPS = 4;
enum int STAIR_TREAD = 2;
enum float STAIR_MIDDLE = 9;
enum float LEAST_DESCENT = 7;
enum float SUBWAY_SKIN = 0.001f;
enum float TRACK_MIDDLE = 10.5f;
enum float STEPS_MIDDLE = 5;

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

void addDescent(ref Script world, walk.Sided end, ref Stops stops) {
    foreach (step; 1 .. STAIR_STEPS + 1) {
        stops.add(end.spot(world, (step - 0.5f) * STAIR_TREAD, 1 - step, STAIR_MIDDLE));
    }
    int platform = walk.SUBWAY_PLATFORM;
    stops.add(end.spot(world, 8.5f, platform + 1, 8.5f));
    stops.add(end.spot(world, 7.5f, platform + 1, 7.5f));
    stops.add(end.spot(world, 7.5f, platform + 1, STEPS_MIDDLE));
    stops.add(end.spot(world, 8.5f, platform, STEPS_MIDDLE));
    stops.add(end.spot(world, 9.5f, platform - 1, STEPS_MIDDLE));
    stops.add(end.spot(world, TRACK_MIDDLE, platform - 1, STEPS_MIDDLE));
}

void structureSubwayWalk(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(walk.isEntrance)(world);
    world.check(found.exists, "no station near the city's start has a street entrance");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        Stops stops;
        addDescent(world, end, stops);
        standAt(world, end.spot(world, -1.5f, 1, STAIR_MIDDLE));
        float street = world.altitude().value;
        bool started = world.isOnGround();
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        float down = cellsDown(world, street);
        world.claim(Topic.structures, "A subway station is reached on foot from the street: from the sidewalk a body walks down the entrance's stair onto the platform, and down the platform's steps onto the track.", started && reached == stops.count && world.isOnGround() && walk.isOneOf(world,below, TRACK_MATERIALS[]) && down >= LEAST_DESCENT, Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("cells walked down", down), Measure.of("standing on", walk.nameOf(world,below)));
    }
}

void structureSubwayReturn(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(walk.isEntrance)(world);
    world.check(found.exists, "no station near the city's start has a street entrance");
    if (!world.isFailed) {
        walk.Sided end = found.value;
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
        world.claim(Topic.structures, "Nobody is trapped on the track: from it a body climbs the platform's steps and the entrance's stair back to the street.", started && reached == stops.count && world.isOnGround() && world.altitude().value > 0, Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("altitude at the end", world.altitude().value));
    }
}

void structureSubwayAround(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(walk.isEntrance)(world);
    world.check(found.exists, "no station near the city's start has a street entrance");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        int floor = walk.SUBWAY_BED + 2;
        float out_ = TRACK_MIDDLE;
        Stops stops;
        stops.add(end.spot(world, out_, floor, out_));
        stops.add(end.spot(world, out_, floor, 0));
        stops.add(end.spot(world, out_, floor, -out_));
        stops.add(end.spot(world, 0, floor, -out_));
        stops.add(end.spot(world, -out_, floor, -out_));
        stops.add(end.spot(world, -out_, floor, 0));
        stops.add(end.spot(world, -out_, floor, out_));
        stops.add(end.spot(world, 0, floor, out_));
        standAt(world, end.spot(world, 0, floor, out_));
        bool started = world.isOnGround();
        float start = world.traveled().value;
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        world.wait(walk.SETTLE_SECONDS);
        world.claim(Topic.structures, "The subway's lines join: along the tracks a body walks right round a city block, through the junctions under four faces and the four tunnels between them, back to where it began.", started && reached == stops.count && world.isOnGround(), Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("walked", world.traveled().value - start));
    }
}

enum double INTO_SHAFT_SECONDS = 0.15;
enum float DOORWAY_STAND = 0.3f;
enum float BESIDE_SEAM = 0.5f;
enum float MOST_DOOR_DROP = 1.5f;
enum string CITY_WELL_STAIR = "base:steel";

void structureSubwayWell(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) found = walk.ensureSided!(walk.isWellDoor)(world);
    world.check(found.exists, "no port near the city's start has a doorway to the subway");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        int door = walk.floorUp(world, end, walk.DOOR_Z);
        float half = BESIDE_SEAM;
        if (!end.holds(world, 0, door - 1, walk.DOOR_Z - 1, CITY_WELL_STAIR)) {
            half = -BESIDE_SEAM;
        }
        bool level = end.holds(world, 0, door - 1, walk.DOOR_Z - 1, CITY_WELL_STAIR) || end.holds(world, -1, door - 1, walk.DOOR_Z - 1, CITY_WELL_STAIR);
        Stops stops;
        foreach_reverse (z; walk.DOOR_Z .. walk.DOOR_Z + walk.DOOR_RUN) {
            stops.add(end.spot(world, half,walk.floorUp(world, end, z), z + DOORWAY_STAND));
        }
        standAt(world, end.spot(world, 0, walk.SUBWAY_BED + 2, TRACK_MIDDLE));
        bool started = world.isOnGround();
        size_t reached = climb.followStops(world, stops.items[0 .. stops.count]);
        float atDoor = world.altitude().value;
        world.hold(Key.forward);
        world.wait(INTO_SHAFT_SECONDS);
        world.release(Key.forward);
        world.wait(walk.SETTLE_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        float dropped = cellsDown(world, atDoor);
        world.claim(Topic.structures, "At a port a passage leads from the subway's track into the well's shaft, level with a tread of the well's stair: a body walks from the track through the doorway onto the stair without falling.", started && level && reached == stops.count && world.isOnGround() && walk.isMaterial(world,below, CITY_WELL_STAIR) && dropped < MOST_DOOR_DROP, Measure.of("doorway's floor (cells under the road)", -door), Measure.of("stops reached", reached), Measure.of("stops", stops.count), Measure.of("cells dropped past the doorway", dropped), Measure.of("standing on", walk.nameOf(world,below)));
    }
}

enum string HALL_LAMP = "base:light-panel";
enum int HALL_LAST = 11;

struct HallCount {
    uint cells;
    uint seen;
    uint lamps;
}

HallCount hallLamps(ref Script world, walk.Sided end) {
    Material lamp = world.game.materialNamed(HALL_LAMP);
    HallCount hall;
    foreach (z; walk.SUBWAY_WALL_Z .. HALL_LAST + 1) {
        foreach (x; walk.SUBWAY_WALL_Z .. HALL_LAST + 1) {
            foreach (y; walk.SUBWAY_BED .. 0) {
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
    world.check(found.exists, "no abandoned station lies near the city's start");
    if (!world.isFailed) {
        walk.Sided end = found.value;
        world.game.generateWithin(end.spot(world, walk.SUBWAY_MIDDLE, walk.SUBWAY_BED, walk.SUBWAY_MIDDLE), Length(walk.SIDED_REACH));
        HallCount hall = hallLamps(world, end);
        uint entrances = 0;
        if (walk.isEntrance(world, end)) {
            entrances = 1;
        }
        world.claim(Topic.structures, "An abandoned subway station is dark and shut: no lamp hangs in its hall and no stair comes down to it from the street.", hall.seen == hall.cells && hall.lamps == 0 && entrances == 0, Measure.of("cells of the hall seen", hall.seen), Measure.of("cells of the hall", hall.cells), Measure.of("lamps", hall.lamps), Measure.of("entrances at its corner", entrances));
    }
}
