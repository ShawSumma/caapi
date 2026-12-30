module check.cityviews;

import core.stdc.math : floorf;
import base.maybe : Maybe;
import base.units : Length;
import check.aiming : viewColumn;
import check.areapaths : generatedCell, isInArea, isOpenCell;
import check.caves : Over, enterOver;
import check.citysides : Sided, ensureSided, isUnderBridge;
import climb = check.climb;
import check.parks : PARK_FACES, SUNK_FLOOR, isInPark, pathFloor;
import check.quarters : NEAR_FACES, Quarter, ensureQuarter;
import check.script : Script, degrees;
import check.service : SERVICE_FACES;
import common.character.controller : MovementMode;
import common.material : Material;
import common.worldgen.site : SitePart;
import common.worldgen.structure : SiteFrame, ensureSiteHash;
import plugins.blocks.lots : OFFICES_AREA;
import plugins.blocks.parks : Feature, featureAt;
import plugins.library.flights : LIBRARY_STORY;

bool isOpenFrom(alias matches, float x, float y, float z)(ref Script view, Sided end) {
    int up = cast(int) floorf(y);
    if (matches(view, end)) {
        view.game.generateWithin(end.spot(view, x, y, z), view.game.blockLength());
        return !end.isFilled(view, cast(int) floorf(x), up, cast(int) floorf(z)) && !end.isFilled(view, cast(int) floorf(x), up + 1, cast(int) floorf(z));
    } else {
        return false;
    }
}

void sidedView(alias matches, float x, float y, float z, float toX, float toY, float toZ, double pitch)(ref Script view) {
    enterOver(view, Over.city);
    Maybe!Sided found = ensureSided!(isOpenFrom!(matches, x, y, z))(view);
    view.check(found.exists, "no such place in the subway lies near the city's start");
    if (found.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(found.value.spot(view, x, y, z), Length(0));
        view.look(climb.waypointTo(view, found.value.spot(view, toX, toY, toZ)).yaw, degrees(pitch));
    }
    view.step();
}

enum int BRIDGE_WALK_Z = 8;
enum int BRIDGE_RAIL = 2;

bool isBridgeOf(alias rail)(ref Script world, Sided end) {
    return isUnderBridge(world, end) && end.holds(world, 0, BRIDGE_RAIL, BRIDGE_WALK_Z, rail(world));
}

Maybe!int featureFloor(Feature feature)(ref Script world, SiteFrame column) {
    if (featureAt(world.game.world.graph.view.ensureSiteHash(column, SitePart.vertex)) == feature && isInPark(world, column)) {
        return Maybe!int.of(pathFloor(world, column));
    } else {
        return Maybe!int.init;
    }
}

Maybe!int sunkFloor(ref Script world, SiteFrame column) {
    if (isInPark(world, column) && pathFloor(world, column) <= SUNK_FLOOR) {
        return Maybe!int.of(pathFloor(world, column));
    } else {
        return Maybe!int.init;
    }
}

bool isOpenRound(ref Script world, SiteFrame column, float x, float y, float z) {
    int cellX = cast(int) floorf(x);
    int cellY = cast(int) floorf(y);
    int cellZ = cast(int) floorf(z);
    uint blocked = 0;
    foreach (nearX; cellX - 1 .. cellX + 1) {
        foreach (nearY; cellY - 1 .. cellY + 1) {
            foreach (nearZ; cellZ .. cellZ + 2) {
                if (!isOpenCell(world, column, nearX, nearY, nearZ)) {
                    blocked += 1;
                }
            }
        }
    }
    return blocked == 0;
}

Maybe!int openFloor(alias floorIn, float x, float y, float z)(ref Script world, SiteFrame column) {
    Maybe!int floor = floorIn(world, column);
    if (floor.exists && isOpenRound(world, column, x, y, floor.value + z)) {
        return floor;
    } else {
        return Maybe!int.init;
    }
}

void parkView(alias floorIn, float x, float y, float z, float toX, float toY, double pitch)(ref Script view) {
    enterOver(view, Over.city);
    Maybe!Quarter found = ensureQuarter!(openFloor!(floorIn, x, y, z), PARK_FACES)(view);
    view.check(found.exists, "no such park with room for the eye lies near the city's start");
    if (found.exists) {
        float eye = found.value.floor + z;
        viewColumn(view, found.value.column, x, y, eye, toX, toY, eye);
        view.look(degrees(0), degrees(pitch));
        view.step();
    }
}

void serviceView(alias floorIn, float x, float y, float z, float toX, float toY, double pitch)(ref Script view) {
    enterOver(view, Over.city);
    Maybe!Quarter found = ensureQuarter!(floorIn, SERVICE_FACES)(view);
    view.check(found.exists, "no such room lies beside the subway near the city's start");
    if (found.exists) {
        viewColumn(view, found.value.column, x, y, z, toX, toY, z);
        view.look(degrees(0), degrees(pitch));
        view.step();
    }
}

enum float OFFICE_ACROSS = 5.5f;
enum float OFFICE_HEIGHT = 2.5f;
enum int LIBRARY_BOTTOM = -12;
enum int LIBRARY_STORIES = 4;
enum int RACK_X = 2;
enum int RACK_Y = 2;
enum int RACK_Z = 2;
enum int RIM_CELL = 7;
enum int RIM_Z = 3;

Maybe!int officeFloor(ref Script world, SiteFrame column) {
    if (isInArea(world, column, OFFICE_ACROSS, OFFICE_ACROSS, OFFICE_HEIGHT, OFFICES_AREA)) {
        return Maybe!int.of(0);
    } else {
        return Maybe!int.init;
    }
}

Maybe!int stockFloor(alias held)(ref Script world, SiteFrame column) {
    Maybe!Material wanted = Maybe!Material.of(held(world));
    int story = 0;
    while (story < LIBRARY_STORIES && generatedCell(world, column, RACK_X, RACK_Y, LIBRARY_BOTTOM + story * LIBRARY_STORY + RACK_Z) != wanted) {
        story += 1;
    }
    if (story < LIBRARY_STORIES) {
        return Maybe!int.of(LIBRARY_BOTTOM + story * LIBRARY_STORY);
    } else {
        return Maybe!int.init;
    }
}

Maybe!int hungFloor(alias hanging)(ref Script world, SiteFrame column) {
    if (generatedCell(world, column, RIM_CELL, RIM_CELL, RIM_Z) == Maybe!Material.of(hanging(world))) {
        return Maybe!int.of(0);
    } else {
        return Maybe!int.init;
    }
}

void quarterView(alias enter, alias floorIn, float x, float y, float z, float toX, float toY, double pitch)(ref Script view) {
    enter(view);
    Maybe!Quarter found = ensureQuarter!floorIn(view);
    view.check(found.exists, "no such room lies among the %zu faces nearest the start", NEAR_FACES);
    if (found.exists) {
        float eye = found.value.floor + z;
        viewColumn(view, found.value.column, x, y, eye, toX, toY, eye);
        view.look(degrees(0), degrees(pitch));
        view.step();
    }
}
