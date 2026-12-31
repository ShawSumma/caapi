module check.wellviews;

import core.stdc.math : ceil;
import base.array : Array;
import base.maybe : Maybe;
import base.units : Length;
import base.vector3 : Vec3, plus, scaled;
import check.aiming : viewColumn;
import climb = check.climb;
import check.grounds : PoleStair, RisenGround, ensureBelowVertex, ensurePoleStair, ensurePort, ensureRisen, ensureRisingFrom, groundsAround, reliefAtSite;
import check.library : CATALOG_LIFT, CopyWell, LibraryScene, copyRoomUnder, enterLibrary, enterLibraryScene, ensureBookFinder, ensureCopyWell;
import check.looking : checkFound, enterLattice;
import check.scenes : wayInWorld;
import check.script : Script, degrees;
import check.skyviews : SPAWN_GROUNDS;
import walk = check.walk : SETTLE_SECONDS, STRAIGHT_DOWN_DEGREES, noclip;
import client.camera : CAMERA_FORWARD;
import client.hosting : cellLengthOf;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.material : Material;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.horospheres : ROOT, edgeOf;
import common.worldgen.site : Cover, Turn;
import common.worldgen.structure : SiteFrame, edgeCells, forwarded, groundSite, moveToLevel, sideAxis, turnSite;
import geometry.honeycomb : CORNER_COUNT, Corner, Face;
import geometry.lorentz : Motion;
import plugins.controls.bindings : Rules;
import plugins.controls.keys : Key;
import plugins.crafting.inventory : Stack;
import plugins.library.tags : LIBRARY, STACKS;
import plugins.mining.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.session.game : RouteWaypoint;

void atPort(alias enter, float rise, float back, double pitch)(ref Script view) {
    enter(view);
    Maybe!Position port = ensurePort(view);
    view.check(port.exists, "found no port among the vertices nearest the world's root");
    if (port.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(port.value, Length(0));
        noclip(view, rise, Key.jump);
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
    }
    view.step();
}

bool isDownWell(ref Script view, float edges) {
    Maybe!Position port = ensurePort(view);
    view.check(port.exists, "found no port among the vertices nearest the world's root");
    if (port.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(port.value, Length(-edges * view.game.world.graph.view.edgeOf()));
    }
    return port.exists;
}

void downWell(alias enter, float edges, float aside, double yaw, double pitch)(ref Script view) {
    enter(view);
    if (isDownWell(view, edges)) {
        noclip(view, aside, Key.back);
        view.look(degrees(yaw), degrees(pitch));
    }
    view.step();
}

void inStack(alias enter, float edges, alias block, float lift, float back, double pitch)(ref Script view) {
    enter(view);
    if (isDownWell(view, edges)) {
        Material wanted = block(view);
        Maybe!Position found = walk.nearestAround(view, view.game.characterState.position, wanted);
        checkFound(view, found.exists, wanted);
        if (found.exists) {
            view.game.placeAt(found.value, Length(lift));
            noclip(view, back, Key.back);
            view.look(degrees(0), degrees(pitch));
        }
    }
    view.step();
}

enum float SIGN_DROP = 0.08f;

void signAtPort(alias enter, alias block, double yaw, float back, double pitch)(ref Script view) {
    enter(view);
    Maybe!Position port = ensurePort(view);
    view.check(port.exists, "found no port among the vertices nearest the world's root");
    if (port.exists) {
        Material wanted = block(view);
        Maybe!Position sign = walk.nearestAround(view, port.value, wanted);
        checkFound(view, sign.exists, wanted);
        if (sign.exists) {
            view.mode(MovementMode.noclip);
            view.game.placeAt(sign.value, Length(0));
            noclip(view, SIGN_DROP, Key.sink);
            view.look(degrees(yaw), degrees(0));
            noclip(view, back, Key.back);
            view.look(degrees(0), degrees(pitch));
        }
    }
    view.step();
}

enum float TANK_BEHIND = 4;
enum float TANK_AHEAD = 40;
enum float TANK_HALF_WIDE = 4;
enum float TANK_TOP = 3;
enum float TANK_BOTTOM = -12;
enum float TANK_SAMPLE = 0.25f;
enum float TANK_REACH = 2.5f;
enum float TANK_MARK_ASIDE = 1.5f;
immutable float[5] TANK_MARKS = [2, 4, 8, 16, 32];

Position besideCamera(ref Script view, float right, float up, float ahead) {
    float cell = cast(float) cellLengthOf(view.game.world.graph.layout);
    Position camera = view.game.world.cameraPosition;
    Vec3!float shifted = Vec3!float(right * cell, up * cell, 0).plus(CAMERA_FORWARD.scaled(ahead * cell));
    return view.game.world.graph.ensureNormalized(Position(camera.node, (camera.local * Motion!float.shift(shifted)).orthonormalized()));
}

void layAt(ref Script view, Position at, Material material, Cover cover) {
    Maybe!BlockSpot spot = spotAt(view.game, at);
    if (spot.exists) {
        Placement placement = Placement(spot.value.chunk, coordsOfBlock(view.game, spot.value));
        if (cover == Cover.over || view.game.world.isEmptyAt(placement)) {
            view.game.world.setVoxel(placement.chunk, placement.coords, material);
        }
    }
}

void waterTank(float rise, float back, double pitch)(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.game.rules = Rules.creative;
    view.game.generateWithin(view.game.characterState.position, Length(TANK_REACH));
    float ahead = -TANK_BEHIND;
    while (ahead <= TANK_AHEAD) {
        float right = -TANK_HALF_WIDE;
        while (right <= TANK_HALF_WIDE) {
            float up = TANK_TOP;
            while (up >= TANK_BOTTOM) {
                layAt(view, besideCamera(view, right, up, ahead), view.base.water, Cover.intoAir);
                up -= TANK_SAMPLE;
            }
            right += TANK_SAMPLE;
        }
        ahead += TANK_SAMPLE;
    }
    Material[2] marks = [view.base.marble, view.base.dyedCarpet];
    foreach (mark; TANK_MARKS) {
        foreach (index, block; marks) {
            float side = TANK_MARK_ASIDE * (2.0f * index - 1);
            layAt(view, besideCamera(view, side, 0, mark), block, Cover.over);
            layAt(view, besideCamera(view, side, -1, mark), block, Cover.over);
        }
    }
    view.mode(MovementMode.noclip);
    float cell = cast(float) cellLengthOf(view.game.world.graph.layout);
    if (rise > 0) {
        noclip(view, rise * cell, Key.jump);
    }
    if (back > 0) {
        noclip(view, back * cell, Key.back);
    }
    view.look(degrees(0), degrees(pitch));
    view.wait(SETTLE_SECONDS);
}

Maybe!SiteFrame deepestGround(ref Script view) {
    Array!uint grounds = groundsAround(view, SPAWN_GROUNDS);
    Maybe!SiteFrame found;
    float lowest = view.game.loaded.palette.shape.waterLevel;
    foreach (ground; grounds.slice()) {
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            if (sideAxis(corner, Face.first) < 3) {
                SiteFrame site = groundSite(ground, corner, Face.first);
                float relief = reliefAtSite(view.game.world.graph, site);
                if (relief < lowest) {
                    lowest = relief;
                    found = Maybe!SiteFrame.of(site);
                }
            }
        }
    }
    grounds.release();
    return found;
}

void lakeView(float over, double yaw, double pitch)(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    Maybe!SiteFrame lake = deepestGround(view);
    view.check(lake.exists, "no ground vertex among the %zu grounds around spawn lies under the water level", SPAWN_GROUNDS);
    if (lake.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.ensureVertex(view.game.world.graph, lake.value), Length(view.game.loaded.palette.shape.waterLevel + over));
        view.look(degrees(yaw), degrees(pitch));
    }
    view.wait(SETTLE_SECONDS);
}

void catalogDesk(ref Script view) {
    enterLibrary(view);
    view.mode(MovementMode.noclip);
    Maybe!Position found = ensureBookFinder(view);
    if (found.exists) {
        view.game.store(Stack(view.content.pharmacy.machines.assayItems.ptr[0], 1));
        view.game.placeAt(found.value, Length(CATALOG_LIFT));
        view.look(degrees(0), degrees(STRAIGHT_DOWN_DEGREES));
        view.interact();
        view.step();
    }
}

enum size_t SHAFT_TOP_STOP = 4;
enum float SHAFT_TOP_BELOW_EDGES = 0.5f;
enum float SHAFT_TOP_LIFT = 0.12f;
enum float SHAFT_TOP_BACK = 0.1f;
enum double SHAFT_TOP_PITCH = -60;

void routeShaftTop(ref Script view) {
    view.scene(wayInWorld(&view.content.places.worlds));
    Graph* graph = &view.game.world.graph;
    float edge = graph.view.edgeOf();
    size_t under = 0;
    Maybe!Position at;
    Maybe!Position next;
    foreach (stop; graph.structures.blueprint.route.slice()) {
        Position here = walk.columnPosition(view, stop.site, stop.spot.x, stop.spot.y, stop.spot.z);
        if (graph.view.ensurePlaneHeight(ROOT, here) < -SHAFT_TOP_BELOW_EDGES * edge) {
            if (under == SHAFT_TOP_STOP) {
                at = Maybe!Position.of(here);
            } else if (under == SHAFT_TOP_STOP + 1) {
                next = Maybe!Position.of(here);
            }
            under += 1;
        }
    }
    view.check(next.exists, "the scene with a way down laid %zu route stops under the ground, too few to reach the shaft on its route down", under);
    if (!view.isFailed) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(at.value, Length(SHAFT_TOP_LIFT));
        RouteWaypoint toward = climb.waypointTo(view, next.value);
        view.look(toward.yaw, degrees(0));
        noclip(view, SHAFT_TOP_BACK, Key.back);
        view.look(degrees(0), degrees(SHAFT_TOP_PITCH));
    }
    view.step();
}

enum float COPY_ROOM_VIEW_X = -4;
enum float COPY_ROOM_VIEW_Y = 5.5f;
enum float COPY_ROOM_VIEW_Z = 3.5f;
enum float MOUTH_VIEW_X = 10.5f;
enum float MOUTH_VIEW_Y = 9.5f;
enum float MOUTH_VIEW_Z = 3;
enum double AREA_TOAST_SECONDS = 1.5;

Maybe!SiteFrame copyRoom(ref Script view) {
    view.defaultWorld();
    Maybe!CopyWell well = ensureCopyWell(view);
    Maybe!SiteFrame room;
    if (!view.isFailed) {
        Maybe!int depth = copyRoomUnder(view, well.value.up);
        view.check(depth.exists, "no collating desk stands under the library's well");
        if (depth.exists) {
            room = Maybe!SiteFrame.of(view.game.world.graph.view.moveToLevel(forwarded(well.value.up, -depth.value), 0));
        }
    }
    return room;
}

void areaToast(ref Script view) {
    Maybe!SiteFrame room = copyRoom(view);
    if (room.exists) {
        view.mode(MovementMode.walk);
        view.game.placeAt(walk.columnPosition(view, room.value, COPY_ROOM_VIEW_X, COPY_ROOM_VIEW_Y, 1), view.game.bodyExtent() + view.game.character.skin);
        view.wait(AREA_TOAST_SECONDS);
        view.look(climb.waypointTo(view, walk.columnPosition(view, room.value, 0, 0, COPY_ROOM_VIEW_Z)).yaw, degrees(0));
        view.step();
    }
}

void copyRoomView(ref Script view) {
    Maybe!SiteFrame room = copyRoom(view);
    if (room.exists) {
        viewColumn(view, room.value, COPY_ROOM_VIEW_X, COPY_ROOM_VIEW_Y, COPY_ROOM_VIEW_Z, 0, -9, COPY_ROOM_VIEW_Z);
        view.step();
    }
}

void copyRoomCopies(ref Script view) {
    enterLibraryScene(view, LibraryScene.copyRoom);
    view.enterRoute();
    view.wait(SETTLE_SECONDS);
    climb.follow(view, Maybe!size_t.init);
    Maybe!Position desk = walk.nearestAround(view, view.game.characterState.position, view.blocks.collatingDesk);
    view.check(desk.exists, "no desk lies where the stair ends");
    if (!view.isFailed) {
        view.look(climb.waypointTo(view, desk.value).yaw, degrees(0));
        view.look(degrees(65), degrees(0));
        view.step();
    }
}

void wellMouth(ref Script view) {
    view.defaultWorld();
    Maybe!CopyWell well = ensureCopyWell(view);
    if (!view.isFailed) {
        SiteFrame mouth = view.game.world.graph.view.moveToLevel(well.value.up, 0);
        viewColumn(view, mouth, MOUTH_VIEW_X, MOUTH_VIEW_Y, MOUTH_VIEW_Z, 6.5f, 6.5f, MOUTH_VIEW_Z);
    }
}

enum int LIBRARY_AWAY_EDGES = 5;
enum int LIBRARY_BELOW_EDGES = 2;
enum float WELL_WALLED = 0.5f;
enum float WELL_SPIRAL_BELOW = 1;
enum float WELL_ABOVE_LANDING = 0.3f;
enum float WELL_BACK = 1.2f;
enum double WELL_BOTTOM_PITCH = -15;

void libraryVoid(float drop, double pitch)(ref Script view) {
    view.defaultWorld();
    Maybe!RisenGround library = ensureRisen(view, LIBRARY);
    if (library.exists) {
        Graph* graph = &view.game.world.graph;
        SiteFrame away = graph.view.moveToLevel(forwarded(library.value.foot, LIBRARY_AWAY_EDGES), 0);
        view.mode(MovementMode.noclip);
        view.game.placeAt(ensureBelowVertex(*graph, away, LIBRARY_BELOW_EDGES), Length(0));
        noclip(view, drop, Key.sink);
        view.look(degrees(0), degrees(pitch));
    }
    view.step();
}

void wellBottom(ref Script view) {
    view.defaultWorld();
    Maybe!RisenGround library = ensureRisen(view, LIBRARY);
    if (library.exists) {
        Maybe!SiteFrame well = ensureRisingFrom(view, library.value.foot, library.value.ground, STACKS);
        view.check(well.exists, "no well sinks among the library's vertices searched from its foot");
        if (well.exists) {
            Graph* graph = &view.game.world.graph;
            SiteFrame up = graph.view.turnSite(well.value, Turn.pitchUp);
            float crust = graph.view.ensureUndersideAt(library.value.ground, walk.ensureVertex(*graph, up)) / graph.view.edgeOf();
            float cells = edgeCells(graph.layout.dimension) * (ceil(crust + WELL_WALLED) + WELL_SPIRAL_BELOW - WELL_ABOVE_LANDING);
            view.mode(MovementMode.noclip);
            view.game.placeAt(walk.columnPosition(view, up, 0, 0, -cells), Length(0));
            noclip(view, WELL_BACK, Key.back);
            view.look(degrees(0), degrees(WELL_BOTTOM_PITCH));
        }
    }
    view.step();
}

enum float POLE_BACK = 0.5f;
enum int POLE_BELOW = 8;

void poleStair(ref Script view) {
    enterLattice(view);
    Maybe!PoleStair stair = ensurePoleStair(view);
    view.check(stair.exists, "no pole stair of two edges stands on the lines through the lattice's vertices near its start");
    if (stair.exists) {
        int cells = edgeCells(view.game.world.graph.layout.dimension);
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.columnPosition(view, stair.value.line, 0, 0, (stair.value.edge + 1) * cells - POLE_BELOW), Length(0));
        noclip(view, POLE_BACK, Key.back);
    }
    view.step();
}
