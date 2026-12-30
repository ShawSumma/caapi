module check.parks;

import core.stdc.math : floorf;
import check.areapaths : isInArea, isOpenCell, isSolidCell;
import check.caves : Over, enterOver;
import check.claims : Measure, Topic, claim;
import climb = check.climb;
import check.quarters : Quarter, ensureQuarter;
import check.script : Script;
import walk = check.walk : standAt;
import base.array : Array;
import base.maybe : Maybe;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.site : SitePart;
import common.worldgen.structure : SiteFrame, ensureSiteHash;
import plugins.blocks.lots : PARK_AREA;
import plugins.blocks.parks : Feature, featureAt;

enum float PARK_SPOT = 6;
enum float PARK_ABOVE = 1;
enum int PATH_CELL = 11;
enum int PATH_HIGHEST = 4;
enum int PATH_LOWEST = -6;
enum int SUNK_FLOOR = -1;
enum float LEAST_DOWN = 0.5f;
enum float GATE_ACROSS = 12.3f;
enum float GATE_OUTSIDE = -4;
enum float GATE_STRIDE = 1.5f;
enum float ACROSS_PARK = 11;
enum float CELL_MIDDLE = 0.5f;

bool isInPark(ref Script world, SiteFrame column) {
    return isInArea(world, column, PARK_SPOT, PARK_SPOT, PARK_ABOVE, PARK_AREA);
}

int floorUnder(ref Script world, SiteFrame column, int x, int y) {
    int z = PATH_HIGHEST;
    while (z > PATH_LOWEST && isOpenCell(world, column, x, y, z - 1)) {
        z -= 1;
    }
    return z;
}

int pathFloor(ref Script world, SiteFrame column) {
    return floorUnder(world, column, PATH_CELL, PATH_CELL);
}

Maybe!int gateFloor(ref Script world, SiteFrame column) {
    if (pathFloor(world, column) <= SUNK_FLOOR && !isInPark(world, column) && isSolidCell(world, column, PATH_CELL, 0, 0) && isOpenCell(world, column, PATH_CELL, 0, 1)) {
        return Maybe!int.of(pathFloor(world, column));
    } else {
        return Maybe!int.init;
    }
}

void walkIn(ref Script world) {
    enterOver(world, Over.city);
    Maybe!Quarter found = ensureQuarter!gateFloor(world);
    world.check(found.exists, "no sunk park lies near the city's start");
    if (found.exists) {
        SiteFrame column = found.value.column;
        standAt(world, walk.columnPosition(world, column, GATE_ACROSS, GATE_OUTSIDE, floorUnder(world, column, cast(int) GATE_ACROSS, cast(int) GATE_OUTSIDE)));
        float street = world.altitude().value;
        bool started = world.isOnGround();
        Array!Position stops;
        float y = GATE_OUTSIDE + GATE_STRIDE;
        while (y <= ACROSS_PARK) {
            stops.append(walk.columnPosition(world, column, GATE_ACROSS, floorf(y) + CELL_MIDDLE, floorUnder(world, column, cast(int) GATE_ACROSS, cast(int) floorf(y))));
            y += GATE_STRIDE;
        }
        size_t reached = climb.followStops(world, stops.slice());
        world.wait(walk.SETTLE_SECONDS);
        float down = (street - world.altitude().value) / world.game.blockLength().value;
        world.claim(Topic.structures, "A great park of the city can lie lower than the streets around it, and is walked into: from the road through a gate between two buildings a body goes down the path to where the paths meet, without a jump.", started && reached == stops.length && world.isOnGround() && down > LEAST_DOWN, Measure.of("stops reached", reached), Measure.of("stops", stops.length), Measure.of("blocks down from the street", down));
        stops.release();
    }
}

enum size_t PARK_FACES = 1600;

struct Tally {
    uint quarters;
    uint[Feature.max + 1] kinds;
}

void parkKinds(ref Script world) {
    enterOver(world, Over.city);
    Graph* graph = &world.game.world.graph;
    Tally tally;
    Maybe!int counted(ref Script script, SiteFrame column) {
        if (isInPark(script, column)) {
            tally.quarters += 1;
            tally.kinds[featureAt(graph.view.ensureSiteHash(column, SitePart.vertex))] += 1;
        }
        return Maybe!int.init;
    }
    ensureQuarter!(counted, PARK_FACES)(world);
    uint kinds = 0;
    foreach (count; tally.kinds) {
        if (count > 0) {
            kinds += 1;
        }
    }
    world.claim(Topic.structures, "Near a city's start there are great parks, and what stands in them differs: woods, meadows, lakes, rocks, fountains, pavilions and gardens.", kinds >= Feature.max, Measure.of("quarters of park", tally.quarters), Measure.of("kinds found", kinds));
}
