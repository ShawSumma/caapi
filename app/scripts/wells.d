module app.scripts.wells;

import core.stdc.math : ceil;
import app.script : Script, degrees, materialNamed, named;
import app.scripts.caves : CAVES_RIM_BACK, CAVES_RIM_RISE;
import app.scripts.citysides : Sided, ensureSided;
import climb = app.scripts.climb;
import app.scripts.grounds : PoleStair, RisenGround, ensureBelowVertex, ensureLastFlat, ensurePoleStair, ensurePort, ensureRisen, ensureRisingFrom, groundsAround, reliefAtSite;
import app.scripts.structure_library : BOOK_FINDER, CopyWell, LIBRARY_GROUND, LIBRARY_WELL, copyRoomUnder, ensureCopyWell;
import app.scripts.views : SPAWN_GROUNDS, noclip, viewColumn;
import walk = app.scripts.walk : SETTLE_SECONDS, STRAIGHT_DOWN_DEGREES, ensureVertex;
import base.array : Array;
import base.maybe : Maybe;
import base.units : Length;
import base.vector3 : Vec3, plus, scaled;
import client.camera : CAMERA_FORWARD;
import client.hosting : cellLengthOf;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.horospheres : ROOT, edgeOf;
import common.worldgen.structure : ColumnSpot, SiteFrame, columnPoint, edgeCells, forwarded, groundSite, moveToLevel, sideAxis, sitePlacement, turnSite;
import contract.material : Material;
import contract.site : Cover, Turn;
import contract.tags : KindTag;
import geometry.honeycomb : CORNER_COUNT, Corner, Face;
import geometry.lorentz : Motion, Point;
import plugins.crafting.inventory : Stack;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.game.bindings : Rules;
import plugins.game.game : RouteWaypoint;
import plugins.game.keys : Key;

void libraryWell(ref Script view) {
    view.structure("library");
    view.mode(MovementMode.noclip);
    view.enterStructure(Length(-2.0f));
    view.look(degrees(0), degrees(55));
    view.step();
}

void sinkhole(ref Script view) {
    view.defaultWorld();
    Maybe!Position rim = ensureLastFlat(view);
    view.check(rim.exists, "the default world flattened no ground, so it has no sinkhole");
    if (rim.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(rim.value, Length(0));
        noclip(view, CAVES_RIM_RISE, Key.jump);
        noclip(view, CAVES_RIM_BACK, Key.back);
        view.look(degrees(0), degrees(40));
    }
    view.step();
}

void atPort(string name, float rise, float back, double pitch)(ref Script view) {
    view.structure(name);
    Maybe!Position port = ensurePort(view);
    view.check(port.exists, "found no port among the vertices nearest the root of %s", name.ptr);
    if (port.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(port.value, Length(0));
        noclip(view, rise, Key.jump);
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
    }
    view.step();
}

void inWell(ref Script view, float edges, float aside, double yaw, double pitch) {
    Maybe!Position port = ensurePort(view);
    view.check(port.exists, "found no port among the vertices nearest the world's root");
    if (port.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(port.value, Length(-edges * view.game.world.graph.view.edgeOf()));
        noclip(view, aside, Key.back);
        view.look(degrees(yaw), degrees(pitch));
    }
    view.step();
}

void downWell(string name, float edges, float aside, double yaw, double pitch)(ref Script view) {
    view.structure(name);
    inWell(view, edges, aside, yaw, pitch);
}

void inStack(string name, float edges, string floor, float lift, float back, double pitch)(ref Script view) {
    view.structure(name);
    Maybe!Position port = ensurePort(view);
    view.check(port.exists, "found no port among the vertices nearest the root of %s", name.ptr);
    if (port.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(port.value, Length(-edges * view.game.world.graph.view.edgeOf()));
        Maybe!Position found = walk.nearestAround(view, view.game.characterState.position, view.game.materialNamed(floor));
        view.check(found.exists, "no %s lies within %.2f of the well %.2f edges down in %s", floor.ptr, walk.SEARCH_REACH, edges, name.ptr);
        if (found.exists) {
            view.game.placeAt(found.value, Length(lift));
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
immutable string[2] TANK_MARK_BLOCKS = ["base:marble", "base:wool-carpet"];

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

void waterTank(float rise, float back, double yaw, double pitch)(ref Script view) {
    view.plane(degrees(0));
    walk.spawn(view);
    view.game.rules = Rules.creative;
    view.game.generateWithin(view.game.characterState.position, Length(TANK_REACH));
    Material water = view.game.materialNamed("base:water");
    float ahead = -TANK_BEHIND;
    while (ahead <= TANK_AHEAD) {
        float right = -TANK_HALF_WIDE;
        while (right <= TANK_HALF_WIDE) {
            float up = TANK_TOP;
            while (up >= TANK_BOTTOM) {
                layAt(view, besideCamera(view, right, up, ahead), water, Cover.intoAir);
                up -= TANK_SAMPLE;
            }
            right += TANK_SAMPLE;
        }
        ahead += TANK_SAMPLE;
    }
    foreach (mark; TANK_MARKS) {
        foreach (index, block; TANK_MARK_BLOCKS) {
            float side = TANK_MARK_ASIDE * (2.0f * index - 1);
            layAt(view, besideCamera(view, side, 0, mark), view.game.materialNamed(block), Cover.over);
            layAt(view, besideCamera(view, side, -1, mark), view.game.materialNamed(block), Cover.over);
        }
    }
    view.mode(MovementMode.noclip);
    float cell = cast(float) cellLengthOf(view.game.world.graph.layout);
    if (rise > 0) {
        noclip(view, rise * cell, Key.jump);
    }
    if (back < 0) {
        noclip(view, -back * cell, Key.back);
    }
    view.look(degrees(yaw), degrees(pitch));
    view.wait(SETTLE_SECONDS);
}

Maybe!SiteFrame deepestGround(ref Script view) {
    Graph* graph = &view.game.world.graph;
    Array!uint grounds = groundsAround(view, SPAWN_GROUNDS);
    Maybe!SiteFrame found;
    float lowest = view.game.loaded.palette.shape.waterLevel;
    foreach (ground; grounds.slice()) {
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            if (sideAxis(corner, Face.first) < 3) {
                SiteFrame site = groundSite(ground, corner, Face.first);
                float relief = reliefAtSite(*graph, site);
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
        view.game.placeAt(view.game.world.graph.ensureVertex(lake.value), Length(view.game.loaded.palette.shape.waterLevel + over));
        view.look(degrees(yaw), degrees(pitch));
    }
    view.wait(SETTLE_SECONDS);
}

void downWildWell(float edges, float aside, double pitch)(ref Script view) {
    view.defaultWorld();
    inWell(view, edges, aside, 0, pitch);
}

enum float SIGN_DROP = 0.08f;

void signAtPort(string name, string material, double yaw, float back, double pitch)(ref Script view) {
    view.structure(name);
    Maybe!Position port = ensurePort(view);
    view.check(port.exists, "found no port among the vertices nearest the root of %s", name.ptr);
    if (port.exists) {
        Maybe!Position sign = walk.nearestAround(view, port.value, view.game.materialNamed(material));
        view.check(sign.exists, "no %s lies within %.2f of the port of %s", material.ptr, walk.SEARCH_REACH, name.ptr);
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

enum float CATALOG_DROP = 0.45f;
enum uint CATALOG_HOPS = 12;

void catalogDesk(ref Script view) {
    view.structure("library");
    view.mode(MovementMode.noclip);
    noclip(view, CATALOG_DROP, Key.sink);
    Maybe!Position found = walk.ensureNearest(view, view.game.characterState.position, view.game.materialNamed(BOOK_FINDER), CATALOG_HOPS);
    view.check(found.exists, "no book finder stands within %u hops of the library's start", CATALOG_HOPS);
    if (found.exists) {
        view.game.store(Stack(view.game.named("pharmacology:assay-kit"), 1));
        view.game.placeAt(found.value, Length(0.06f));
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
    view.defaultWorld();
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
    view.check(next.exists, "the default world laid %zu route stops under the ground, too few to reach the shaft on its route down", under);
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

void areaToast(ref Script view) {
    view.defaultWorld();
    Maybe!CopyWell well = ensureCopyWell(view);
    Maybe!int depth;
    if (!view.isFailed) {
        depth = copyRoomUnder(view, well.value.up);
        view.check(depth.exists, "no collating desk stands under the library's well");
    }
    if (!view.isFailed) {
        Graph* graph = &view.game.world.graph;
        SiteFrame room = graph.view.moveToLevel(forwarded(well.value.up, -depth.value), 0);
        view.mode(MovementMode.walk);
        view.game.placeAt(walk.columnPosition(view, room, COPY_ROOM_VIEW_X, COPY_ROOM_VIEW_Y, 1), view.game.bodyExtent() + view.game.character.skin);
        view.wait(AREA_TOAST_SECONDS);
        RouteWaypoint toward = climb.waypointTo(view, walk.columnPosition(view, room, 0, 0, COPY_ROOM_VIEW_Z));
        view.look(toward.yaw, degrees(0));
        view.step();
    }
}

void copyRoomView(ref Script view) {
    view.defaultWorld();
    Maybe!CopyWell well = ensureCopyWell(view);
    if (!view.isFailed) {
        Maybe!int depth = copyRoomUnder(view, well.value.up);
        view.check(depth.exists, "no copy room lies under the well");
        if (depth.exists) {
            Graph* graph = &view.game.world.graph;
            SiteFrame room = graph.view.moveToLevel(forwarded(well.value.up, -depth.value), 0);
            viewColumn(view, room, COPY_ROOM_VIEW_X, COPY_ROOM_VIEW_Y, COPY_ROOM_VIEW_Z, 0, -9, COPY_ROOM_VIEW_Z);
            view.step();
        }
    }
}

void copyRoomCopies(ref Script view) {
    view.structure("copyroom");
    view.enterRoute();
    view.wait(SETTLE_SECONDS);
    climb.follow(view, Maybe!size_t.init);
    Maybe!Position desk = walk.nearestAround(view, view.game.characterState.position, view.game.materialNamed("game:collating-desk"));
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
enum float LIBRARY_DROP = 0.5f;
enum float LIBRARY_AWAY_DROP = 3.25f;
enum float LIBRARY_FAR_DROP = 6;
enum float WELL_WALLED = 0.5f;
enum float WELL_SPIRAL_BELOW = 1;
enum float WELL_ABOVE_LANDING = 0.3f;
enum float WELL_BACK = 1.2f;
enum double LIBRARY_VOID_PITCH = 10;
enum double LIBRARY_UP_PITCH = -60;
enum double WELL_BOTTOM_PITCH = -15;

void libraryVoid(float drop, double pitch)(ref Script view) {
    view.defaultWorld();
    Maybe!RisenGround library = ensureRisen(view, LIBRARY_GROUND);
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
    Maybe!RisenGround library = ensureRisen(view, LIBRARY_GROUND);
    if (library.exists) {
        Maybe!SiteFrame well = ensureRisingFrom(view, library.value.foot, library.value.ground, KindTag.of(LIBRARY_WELL));
        view.check(well.exists, "no well sinks among the library's vertices searched from its foot");
        if (well.exists) {
            Graph* graph = &view.game.world.graph;
            SiteFrame up = graph.view.turnSite(well.value, Turn.pitchUp);
            Point!float top = sitePlacement(up, graph.layout) * Point!float.origin();
            float crust = graph.view.ensureUndersideAt(library.value.ground, (*graph).ensureNormalized(Position(graph.idAt(up.node), Motion!float.shiftTo(top)))) / graph.view.edgeOf();
            float cells = edgeCells(graph.layout.dimension) * (ceil(crust + WELL_WALLED) + WELL_SPIRAL_BELOW - WELL_ABOVE_LANDING);
            Point!float spot = sitePlacement(up, graph.layout) * columnPoint(graph.layout, ColumnSpot(0, 0, -cells));
            view.mode(MovementMode.noclip);
            view.game.placeAt((*graph).ensureNormalized(Position(graph.idAt(up.node), Motion!float.shiftTo(spot))), Length(0));
            noclip(view, WELL_BACK, Key.back);
            view.look(degrees(0), degrees(WELL_BOTTOM_PITCH));
        }
    }
    view.step();
}

void sidedView(alias matches, float x, float y, float z, float toX, float toY, float toZ, double pitch)(ref Script view) {
    view.structure("city");
    Maybe!Sided found = ensureSided!(matches)(view);
    view.check(found.exists, "no such place in the subway lies near the city's start");
    if (found.exists) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(found.value.spot(view, x, y, z), Length(0));
        view.look(climb.waypointTo(view, found.value.spot(view, toX, toY, toZ)).yaw, degrees(pitch));
    }
    view.step();
}

enum float POLE_BACK = 0.5f;
enum int POLE_BELOW = 8;
enum double POLE_PITCH = 0;

void poleStair(ref Script view) {
    view.structure("lattice");
    Maybe!PoleStair stair = ensurePoleStair(view);
    view.check(stair.exists, "no pole stair of two edges stands on the lines through the lattice's vertices near its start");
    if (stair.exists) {
        int cells = edgeCells(view.game.world.graph.layout.dimension);
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.columnPosition(view, stair.value.line, 0, 0, (stair.value.edge + 1) * cells - POLE_BELOW), Length(0));
        noclip(view, POLE_BACK, Key.back);
        view.look(degrees(0), degrees(POLE_PITCH));
    }
    view.step();
}
