module check.templeviews;

import core.stdc.math : sqrt;
import base.maybe : Maybe;
import base.units : Length;
import climb = check.climb;
import check.escher : BACK_LANE, FLOOR_CELL, Entry, Hall, balconyHall, enterEscher, entryAt, inHall, sownStaircasesNear, standInDeepestBox;
import check.looking : facePitched;
import check.script : Script, degrees;
import check.shippaths : SownSearch;
import check.temples : MARK_SETTLE_SECONDS, Seen, isSolidAt, loadTemple, nearestTemple, positionOf, standAtAltar;
import check.tilt : setUnderFoot;
import walk = check.walk : noclip;
import common.character.controller : MovementMode;
import common.graph : Graph;
import plugins.controls.keys : Key;
import plugins.crafting.inventory : Stack;
import plugins.map.marks : toggleMark;
import plugins.turtle.vectors : Vec;
import plugins.worlds.templedesign : Layout, altarSpotOf;

enum double PULL_STEP = 0.5;

Vec clearEye(ref Script view, ref const Seen seen, Vec eye, Vec target) {
    double dx = target.x - eye.x;
    double dy = target.y - eye.y;
    double dz = target.z - eye.z;
    double length = sqrt(dx * dx + dy * dy + dz * dz);
    double along = 0;
    Vec at = eye;
    while (!view.isFailed && along < length && (isSolidAt(view, seen, at) || isSolidAt(view, seen, Vec(at.x, at.y, at.z + 1)))) {
        along += PULL_STEP;
        at = Vec(eye.x + dx * along / length, eye.y + dy * along / length, eye.z + dz * along / length);
    }
    return at;
}

void lookFrom(ref Script view, ref const Seen seen, Vec eye, Vec target) {
    Graph* graph = &view.game.world.graph;
    view.mode(MovementMode.noclip);
    view.game.placeAt(positionOf(*graph, seen, clearEye(view, seen, eye, target)), Length(0));
    view.step();
    facePitched(view, positionOf(*graph, seen, target));
    view.step();
}

enum double FRONT_AWAY = 14;
enum double FRONT_EYE = 5;
enum double SIDE_AWAY = 10;
enum double SIDE_EYE = 9;
enum double FLANK_AWAY = 14;
enum double FAR_AWAY = 40;
enum double FAR_EYE = 16;
enum double LOOK_AT = 4;
enum double ROOM_BACK = 2;
enum double ROOM_EYE = 1.5;

enum TempleSight : ubyte {
    front,
    side,
    flank,
    room,
    far,
}

void templeView(TempleSight sight)(ref Script view) {
    view.defaultWorld();
    Maybe!Seen found = nearestTemple(view);
    if (found.exists) {
        const(Layout)* layout = &found.value.layout;
        loadTemple(view, found.value);
        Vec middle = Vec(0, 0, LOOK_AT);
        final switch (sight) {
            case TempleSight.front:
                lookFrom(view, found.value, Vec(0, layout.courtY + FRONT_AWAY, FRONT_EYE), middle);
                break;
            case TempleSight.side:
                lookFrom(view, found.value, Vec(layout.courtX + SIDE_AWAY, layout.courtY + SIDE_AWAY, SIDE_EYE), middle);
                break;
            case TempleSight.flank:
                lookFrom(view, found.value, Vec(layout.courtX + FLANK_AWAY, 0, FRONT_EYE), middle);
                break;
            case TempleSight.room:
                lookFrom(view, found.value, Vec(0, layout.frontWall - ROOM_BACK, ROOM_EYE), altarSpotOf(*layout));
                break;
            case TempleSight.far:
                lookFrom(view, found.value, Vec(layout.courtX + FAR_AWAY / 2, layout.courtY + FAR_AWAY, FAR_EYE), middle);
                break;
        }
    }
}

void votiveView(ref Script view) {
    view.defaultWorld();
    view.wait(MARK_SETTLE_SECONDS);
    view.game.toggleMark();
    Maybe!Seen found = nearestTemple(view);
    if (found.exists) {
        loadTemple(view, found.value);
        standAtAltar(view, found.value);
        view.wait(MARK_SETTLE_SECONDS);
        view.game.store(Stack(view.game.tables.roles.votiveItem, 1));
        view.interact();
    }
}

enum double STAIRCASE_PITCH = 10;

void sownStaircaseView(ref Script view) {
    SownSearch sown = sownStaircasesNear(view, 1);
    if (sown.first.exists) {
        Entry entry = entryAt(view, sown.first.value);
        view.game.placeAt(entry.start, Length(0));
        view.wait(walk.SETTLE_SECONDS);
        view.look(climb.waypointTo(view, entry.path[entry.stops - 1]).yaw, degrees(STAIRCASE_PITCH));
    }
    view.step();
}

enum double LAMP_PITCH = 50;

void beaconLit(ref Script view) {
    standInDeepestBox(view);
    setUnderFoot(view, view.blocks.beacon);
    view.wait(walk.SETTLE_SECONDS);
    view.look(degrees(0), degrees(LAMP_PITCH));
    view.step();
}

enum float OUT_OF_BOX = 1.5f;
enum float ABOVE_BOX = 0.4f;

void escherVoid(ref Script view) {
    standInDeepestBox(view);
    view.mode(MovementMode.noclip);
    noclip(view, OUT_OF_BOX, Key.back);
    noclip(view, ABOVE_BOX, Key.jump);
    view.step();
}

enum float HALL_FROM_X = -8;
enum float HALL_EYE = FLOOR_CELL + 5;

void hallView(ref Script view) {
    enterEscher(view);
    Maybe!Hall found = balconyHall(view);
    view.check(found.exists, "no Escher hall with a balcony lies near the start");
    if (found.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(inHall(view, found.value, HALL_FROM_X, BACK_LANE, HALL_EYE), Length(0));
        view.wait(walk.SETTLE_SECONDS);
        view.look(climb.waypointTo(view, inHall(view, found.value, 0, BACK_LANE, HALL_EYE)).yaw, degrees(0));
        view.step();
    }
}
