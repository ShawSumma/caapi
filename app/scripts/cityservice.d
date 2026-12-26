module app.scripts.cityservice;

import app.script : Script, degrees;
import app.scripts.areapaths : areaOf, isOpenCell, isSolidCell, pathAt;
import app.scripts.claims : Measure, Topic, claim;
import climb = app.scripts.climb;
import app.scripts.closeups : Quarter, ensureQuarter;
import app.scripts.structure_subway : standAt;
import app.scripts.views : viewColumn;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import base.units : Length;
import common.character.controller : MovementMode;
import common.position : Position;
import common.worldgen.structure : SiteFrame;
import plugins.game.areas : AreaId;
import plugins.game.keys : Key;

enum string SERVICE_AREA = "blocks:service-area";
enum string BREAK_ROOM_AREA = "blocks:break-room-area";
enum string HOLLOW_AREA = "blocks:crystal-hollow-area";
enum string SUBWAY_AREA = "blocks:subway-area";
enum size_t SERVICE_FACES = 3000;
enum int ROOM_FLOOR = -12;
enum float ROOM_AT = 2.5f;
enum float ROOM_HIGH = -11;
enum float TRACK_AT = 10.5f;
enum float DOOR_AT = 2;
enum float HOLLOW_AT = -31;
enum int DOOR_CELL = 6;
enum int DOOR_ALONG = 2;
enum int WAY_CELL = 7;

bool isIn(ref Script world, SiteFrame column, float x, float y, float z, string area) {
    return pathAt(world, walk.columnPosition(world, column, x, y, z)).leaf() == Maybe!AreaId.of(areaOf(world.game, area).value);
}

bool isRoom(ref Script world, SiteFrame column) {
    return isIn(world, column, ROOM_AT, ROOM_AT, ROOM_HIGH, SERVICE_AREA) || isIn(world, column, ROOM_AT, ROOM_AT, ROOM_HIGH, BREAK_ROOM_AREA);
}

Maybe!int floorIf(bool wanted) {
    if (wanted) {
        return Maybe!int.of(ROOM_FLOOR);
    } else {
        return Maybe!int.init;
    }
}

Maybe!int doorFloor(ref Script world, SiteFrame column) {
    return floorIf(isRoom(world, column) && isOpenCell(world, column, DOOR_CELL, DOOR_ALONG, ROOM_FLOOR) && isIn(world, column, TRACK_AT, DOOR_AT, ROOM_HIGH, SUBWAY_AREA));
}

Maybe!int breakRoomFloor(ref Script world, SiteFrame column) {
    return floorIf(isIn(world, column, ROOM_AT, ROOM_AT, ROOM_HIGH, BREAK_ROOM_AREA));
}

Maybe!int wayFloor(ref Script world, SiteFrame column) {
    return floorIf(isRoom(world, column) && isOpenCell(world, column, WAY_CELL, 0, ROOM_FLOOR) && isOpenCell(world, column, WAY_CELL, 1, ROOM_FLOOR) && isSolidCell(world, column, WAY_CELL, 2, ROOM_FLOOR));
}

Maybe!int breachFloor(ref Script world, SiteFrame column) {
    return floorIf(isRoom(world, column) && isIn(world, column, ROOM_AT, ROOM_AT, HOLLOW_AT, HOLLOW_AREA));
}

void serviceView(alias floorIn, float x, float y, float z, float toX, float toY, double pitch)(ref Script view) {
    view.structure("city");
    Maybe!Quarter found = ensureQuarter!(floorIn, SERVICE_FACES)(view);
    view.check(found.exists, "no such room lies beside the subway near the city's start");
    if (found.exists) {
        viewColumn(view, found.value.column, x, y, z, toX, toY, z);
        view.look(degrees(0), degrees(pitch));
        view.step();
    }
}

void intoRoom(ref Script world) {
    world.structure("city");
    Maybe!Quarter found = ensureQuarter!(doorFloor, SERVICE_FACES)(world);
    world.check(found.exists, "no door leads from a track to a service room near the city's start");
    if (found.exists) {
        SiteFrame column = found.value.column;
        standAt(world, walk.columnPosition(world, column, TRACK_AT, DOOR_AT, ROOM_FLOOR + 1));
        Position[3] stops = [walk.columnPosition(world, column, 7, DOOR_AT, ROOM_FLOOR), walk.columnPosition(world, column, 5, DOOR_AT, ROOM_FLOOR), walk.columnPosition(world, column, ROOM_AT, ROOM_AT, ROOM_FLOOR)];
        size_t reached = climb.followStops(world, stops[]);
        world.claim(Topic.structures, "Some niches beside the subway track are doors: a body walks from the track through one into a room of the people who keep the trains running.", reached == stops.length && world.isOnGround(), Measure.of("stops reached", reached), Measure.of("stops", stops.length));
    }
}

void roomsFound(ref Script world) {
    world.structure("city");
    world.claim(Topic.structures, "Walkways lead on from the rooms beside the track, and to break rooms.", ensureQuarter!(wayFloor, SERVICE_FACES)(world).exists && ensureQuarter!(breakRoomFloor, SERVICE_FACES)(world).exists);
}

enum double CLIMB_SECONDS = 1;
enum uint MOST_CLIMBS = 40;
enum double OFF_SECONDS = 0.5;

void outOfHollow(ref Script world) {
    world.structure("city");
    Maybe!Quarter found = ensureQuarter!(breachFloor, SERVICE_FACES)(world);
    world.check(found.exists, "no service room near the city's start has broken through into a hollow");
    if (found.exists) {
        SiteFrame column = found.value.column;
        world.mode(MovementMode.noclip);
        world.game.placeAt(walk.columnPosition(world, column, 0.5f, 0.5f, HOLLOW_AT), Length(0));
        world.mode(MovementMode.walk);
        float start = world.altitude().value;
        float block = world.game.blockLength().value;
        uint climbs = 0;
        world.hold(Key.jump);
        while (climbs < MOST_CLIMBS && world.altitude().value < ROOM_FLOOR * block) {
            world.wait(CLIMB_SECONDS / 4);
            climbs += 1;
        }
        world.hold(Key.forward);
        world.wait(OFF_SECONDS);
        world.release(Key.jump);
        world.wait(OFF_SECONDS);
        world.release(Key.forward);
        world.wait(walk.SETTLE_SECONDS);
        world.claim(Topic.structures, "Very rarely a service room under the city has broken through into a crystal hollow, and its ladder is climbed from the hollow back up into the room.", world.isOnGround() && world.altitude().value > ROOM_FLOOR * block, Measure.of("began at", start), Measure.of("ended at", world.altitude().value));
    }
}
