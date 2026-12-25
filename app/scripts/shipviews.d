module app.scripts.shipviews;

import app.script : Script, degrees, materialNamed;
import climb = app.scripts.climb;
import app.scripts.moon : MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES, MoonWalker, TOWN_BASIN_RINGS, TOWN_SEARCH_EDGES, TOWN_SEARCH_RINGS, isLongCut, liftedOver, nearestAtHeight, ontoMoon, ontoMoonUnder, walkMoon;
import app.scripts.ochre : ochreTowerStair;
import app.scripts.ship : BusRoom, GARDEN_EDGES, GARDEN_KIND, GARDEN_SOIL_Y, SHIP_BUS_RISE, SHIP_BUS_X, SHIP_COMPARTMENT_X, SHIP_CORRIDOR_X, SHIP_DOOR_ALONG, SHIP_DOOR_DECK, SHIP_DOOR_EDGE, busRoomOf, pushToward, shipDeckStand;
import app.scripts.tests : BOARD_SEARCH_RINGS, DOOR_STAND_LIFT, SHIP_HEAVY, SHIP_LIGHT, ShipFoot, middleArmBeyond, otherTrunkUp, shipArm, shipGround, shipPath, trunkUpFrom;
import app.scripts.views : aimAt, noclip, viewColumn;
import walk = app.scripts.walk : SETTLE_SECONDS;
import app.trunks : Trunk, findTrunks;
import base.array : Array;
import base.maybe : Maybe;
import base.units : Angle, Length;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.climatehere : ensureHorosphereHeight;
import common.worldgen.horospheres : edgeOf;
import common.worldgen.structure : SiteFrame, forwarded, moveToLevel, turnSite;
import contract.site : Turn;
import plugins.game.air : buildAirBoard;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.bindings : Rules;
import plugins.game.clones : Use;
import plugins.game.keys : Key;
import plugins.game.screens : ScreenBuild;

enum float VENTS_LIFT_EDGES = 0.4f;
enum double VENTS_PITCH = 15;

void toxicView(ref Script view) {
    view.structure("ship");
    MoonWalker walker = ontoMoonUnder(view, trunkUpFrom(view, middleArmBeyond(view, ShipFoot.scene)));
    if (!view.isFailed) {
        walkMoon(view, walker, 1.5, 96);
        view.mode(MovementMode.noclip);
        view.game.placeAt(walker.at, Length(VENTS_LIFT_EDGES * view.game.world.graph.view.edgeOf()));
        view.look(degrees(0), degrees(VENTS_PITCH));
    }
    view.step();
}

enum float ROOFS_LIFT_EDGES = 3f;
enum double ROOFS_PITCH = 60;

void ochreRoofs(ref Script view) {
    MoonWalker walker = ontoMoon(view, 0);
    if (!view.isFailed) {
        walkMoon(view, walker, 1.5, 96);
        view.mode(MovementMode.noclip);
        view.game.placeAt(walker.at, Length(ROOFS_LIFT_EDGES * view.game.world.graph.view.edgeOf()));
        view.look(degrees(0), degrees(ROOFS_PITCH));
    }
    view.step();
}

enum double WILD_STRIDE = 1.5;
enum uint WILD_STRIDES = 96;
enum double WILD_LOAD_SECONDS = 8;

void moonWild(uint kind, float rise, double pitch)(ref Script view) {
    MoonWalker walker = ontoMoon(view, kind);
    if (!view.isFailed) {
        walkMoon(view, walker, WILD_STRIDE, WILD_STRIDES);
        view.mode(MovementMode.noclip);
        view.game.placeAt(walker.at, Length(rise * view.game.world.graph.view.edgeOf()));
        view.look(degrees(0), degrees(pitch));
        view.live();
        view.wait(WILD_LOAD_SECONDS);
    }
    view.step();
}

enum size_t SHIP_TETHER_FROM_END = 10;
enum size_t SHIP_CABIN_FROM_END = 65;
enum size_t SHIP_PIVOT_FROM_END = 2;
enum size_t TRUNK_VIEW_STOP = 40;
enum float SHIP_FOOT_BACK = 1.2f;
enum float SHIP_FOOT_RISE = 0.35f;
enum double SHIP_FOOT_PITCH = -5;
enum size_t SHIP_COUNCIL_EDGE = 10;
enum float SHIP_ROOM_FROM_X = -3;
enum float SHIP_ROOM_FROM_Z = 3;
enum float SHIP_ROOM_TOWARD_X = 6;
enum float SHIP_ROOM_TOWARD_Z = 14;
enum float SHIP_ROOM_Y = 5;
enum float SHIP_ROOM_LIFT = 0.03f;
enum double SHIP_ROOM_PITCH = 25;
enum double SHIP_SETTLE_SECONDS = 0.5;

void facingNext(ref Script view, size_t stop) {
    view.enterRoute(stop);
    view.wait(SHIP_SETTLE_SECONDS);
    view.look(view.needWaypoint(stop + 1).yaw, degrees(0));
    view.step();
}

void shipView(ref Script view, size_t fromEnd) {
    view.structure("ship");
    facingNext(view, view.game.world.graph.structures.blueprint.route.length - fromEnd);
}

void shipTetherView(ref Script view) {
    shipView(view, SHIP_TETHER_FROM_END);
}

void shipCabinView(ref Script view) {
    shipView(view, SHIP_CABIN_FROM_END);
}

void shipPivotView(ref Script view) {
    shipView(view, SHIP_PIVOT_FROM_END);
}

void shipFootView(ref Script view) {
    view.structure("ship");
    view.enterRoute(1);
    view.wait(SHIP_SETTLE_SECONDS);
    view.look(view.needWaypoint(2).yaw, degrees(0));
    view.mode(MovementMode.noclip);
    noclip(view, SHIP_FOOT_BACK, Key.back);
    noclip(view, SHIP_FOOT_RISE, Key.jump);
    view.look(degrees(0), degrees(SHIP_FOOT_PITCH));
    view.step();
}

void shipRoomView(ref Script view) {
    view.structure("ship");
    SiteFrame edge = shipPath(view, shipArm(view, ShipFoot.scene, 1), SHIP_COUNCIL_EDGE);
    view.game.placeAt(walk.columnPosition(view, edge, SHIP_ROOM_FROM_X, SHIP_ROOM_Y, SHIP_ROOM_FROM_Z), Length(SHIP_ROOM_LIFT));
    view.wait(SHIP_SETTLE_SECONDS);
    view.look(climb.waypointTo(view, walk.columnPosition(view, edge, SHIP_ROOM_TOWARD_X, SHIP_ROOM_Y, SHIP_ROOM_TOWARD_Z)).yaw, degrees(SHIP_ROOM_PITCH));
    view.step();
}

void trunkStairView(ref Script view) {
    view.structure("ship");
    facingNext(view, TRUNK_VIEW_STOP);
}

enum float SHIP_BUS_VIEW_X = 4.5f;
enum float SHIP_BUS_VIEW_ALONG = 9;

void shipBusView(ref Script view) {
    view.structure("ship");
    BusRoom room = busRoomOf(view);
    float stand = room.deck + 1;
    view.game.placeAt(walk.columnPosition(view, room.near, SHIP_BUS_VIEW_X, stand, SHIP_BUS_VIEW_ALONG), Length(DOOR_STAND_LIFT));
    view.wait(SETTLE_SECONDS);
    view.look(climb.waypointTo(view, walk.columnPosition(view, room.near, SHIP_BUS_X, room.deck + SHIP_BUS_RISE, SHIP_BUS_VIEW_ALONG)).yaw, degrees(0));
    view.step();
}

enum float SHIP_DOOR_VIEW_BACK = 0.2f;

void shipDoorView(Use use)(ref Script view) {
    view.structure("ship");
    SiteFrame near = shipPath(view, shipArm(view, ShipFoot.scene, 1), SHIP_DOOR_EDGE);
    float y = shipDeckStand(SHIP_DOOR_DECK);
    Position inside = walk.columnPosition(view, near, SHIP_COMPARTMENT_X, y, SHIP_DOOR_ALONG);
    view.game.placeAt(walk.columnPosition(view, near, SHIP_CORRIDOR_X, y, SHIP_DOOR_ALONG), Length(DOOR_STAND_LIFT));
    view.wait(SETTLE_SECONDS);
    pushToward(view, inside);
    final switch (use) {
        case Use.none:
        case Use.chipping:
            break;
        case Use.used:
            view.interact();
            break;
    }
    noclip(view, SHIP_DOOR_VIEW_BACK, Key.back);
    view.look(climb.waypointTo(view, inside).yaw, degrees(0));
    view.step();
}

enum int SHIP_NUMBER_EDGE = 9;
enum float SHIP_NUMBER_CELL = 1.5f;
enum float SHIP_NUMBER_FROM = -1.5f;
enum float SHIP_NUMBER_WALL = -4.5f;

void shipNumber(ref Script view) {
    view.structure("ship");
    Graph* graph = &view.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(view, ShipFoot.scene), Turn.pitchUp);
    SiteFrame near = graph.view.moveToLevel(forwarded(up, SHIP_NUMBER_EDGE), 0);
    view.mode(MovementMode.noclip);
    view.game.placeAt(walk.columnPosition(view, near, SHIP_NUMBER_FROM, 0, SHIP_NUMBER_CELL), Length(0));
    view.wait(SETTLE_SECONDS);
    view.look(climb.waypointTo(view, walk.columnPosition(view, near, SHIP_NUMBER_WALL, 0, SHIP_NUMBER_CELL)).yaw, degrees(0));
    view.step();
}

enum float MOON_VIEW_LIFT = 0.15f;
enum double MOON_VIEW_SECONDS = 5;
enum double MOON_VIEW_PITCH = -15;
enum double MOON_VIEW_AWAY = 2;
enum uint MOON_VIEW_STRIDES = 128;
enum uint MOON_VIEW_TRIES = 4;

void moonView(uint kind)(ref Script view) {
    MoonWalker walker = ontoMoon(view, kind);
    if (!view.isFailed) {
        uint tries = 0;
        while (tries < MOON_VIEW_TRIES && (tries == 0 || !view.isOnGround())) {
            walkMoon(view, walker, MOON_VIEW_AWAY, MOON_VIEW_STRIDES);
            float over = view.game.world.graph.view.ensureHorosphereHeight(walker.moon, walker.at);
            view.game.placeAt(walker.at, Length(MOON_VIEW_LIFT - over));
            view.wait(MOON_VIEW_SECONDS);
            tries += 1;
        }
        view.check(view.isOnGround(), "none of %u places walked to over the moon gave the body somewhere to stand", MOON_VIEW_TRIES);
        view.look(degrees(0), degrees(MOON_VIEW_PITCH));
        view.step();
    }
}

void machineAt(ref Script view, Maybe!Position found, ScreenBuild screen) {
    view.check(found.exists, "found no block to open");
    if (found.exists) {
        view.game.rules = Rules.creative;
        view.mode(MovementMode.noclip);
        view.game.placeAt(found.value, Length(0));
        view.wait(SETTLE_SECONDS);
        Maybe!BlockSpot spot = spotAt(view.game, found.value);
        view.check(spot.exists, "the block found is in no loaded chunk");
        if (spot.exists) {
            view.game.machine = spot.value.chunk;
            view.game.machineCell = spot.value.cell;
            view.game.openAdded(screen);
            view.step();
        }
    }
}

void airBoardView(ref Script view) {
    MoonWalker walker = ontoMoon(view, SHIP_HEAVY);
    if (!view.isFailed) {
        machineAt(view, walk.ensureNearest(view, walker.at, view.game.materialNamed("ship:air-board"), BOARD_SEARCH_RINGS), &buildAirBoard);
    }
}

enum float MAST_VIEW_BACK = -11.5f;
enum float MAST_VIEW_ASIDE = -11.5f;
enum float MAST_VIEW_HEIGHT = 20;
enum float MAST_VIEW_AT = 12;
enum double MAST_VIEW_PITCH = 10;

void mastView(ref Script view) {
    view.structure("ship");
    SiteFrame up = otherTrunkUp(view, ShipFoot.scene, SHIP_HEAVY);
    view.game.rules = Rules.creative;
    view.mode(MovementMode.noclip);
    view.game.placeAt(walk.columnPosition(view, up, MAST_VIEW_BACK, MAST_VIEW_ASIDE, MAST_VIEW_HEIGHT), Length(0));
    view.wait(MOON_VIEW_SECONDS);
    view.look(climb.waypointTo(view, walk.columnPosition(view, up, 0, 0, MAST_VIEW_AT)).yaw, degrees(MAST_VIEW_PITCH));
    view.step();
}

enum TrunkSight : ubyte {
    mouth,
    landing,
    crust,
}

enum float MOUTH_SEEN_X = 14;
enum float MOUTH_SEEN_Y = 8;
enum float MOUTH_SEEN_OVER = 10;
enum double MOUTH_SEEN_PITCH = 40;
enum float LANDING_SEEN_X = 10;
enum float LANDING_SEEN_Y = 6;
enum float LANDING_SEEN_Z = 4;
enum float CRUST_SEEN_ACROSS = 9;
enum float CRUST_SEEN_Z = 6;
enum double CRUST_SEEN_PITCH = -45;

void trunkView(TrunkSight sight)(ref Script view) {
    view.defaultWorld();
    Array!Trunk trunks;
    findTrunks(view.game.world.graph, 1, trunks);
    view.check(trunks.length == 1, "no well near spawn reaches the void");
    if (trunks.length == 1) {
        Trunk trunk = trunks.ptr[0];
        Graph* graph = &view.game.world.graph;
        final switch (sight) {
            case TrunkSight.mouth:
                viewColumn(view, trunk.up, MOUTH_SEEN_X, MOUTH_SEEN_Y, trunk.ground + MOUTH_SEEN_OVER, 0, 0, trunk.ground);
                view.look(degrees(0), degrees(MOUTH_SEEN_PITCH));
                break;
            case TrunkSight.landing:
                SiteFrame level = graph.view.moveToLevel(forwarded(trunk.up, -(trunk.top + 1)), 0);
                viewColumn(view, level, LANDING_SEEN_X, LANDING_SEEN_Y, LANDING_SEEN_Z, 0, 0, LANDING_SEEN_Z);
                break;
            case TrunkSight.crust:
                SiteFrame below = graph.view.moveToLevel(forwarded(trunk.up, -(trunk.top + 2)), 0);
                viewColumn(view, below, CRUST_SEEN_ACROSS, CRUST_SEEN_ACROSS, CRUST_SEEN_Z, 0, 0, CRUST_SEEN_Z);
                view.look(degrees(0), degrees(CRUST_SEEN_PITCH));
                break;
        }
        view.step();
    }
    trunks.release();
}

void ochreTower(Angle turned)(ref Script view) {
    ochreTowerStair(view);
    view.look(turned, degrees(0));
    view.step();
}

enum float COURT_OVER_BASIN = 2.5f;
enum double COURT_LOOK_DOWN = 25;

void monuCourt(ref Script view) {
    MoonWalker walker = ontoMoon(view, SHIP_HEAVY);
    Maybe!Position basin;
    if (!view.isFailed) {
        walkMoon(view, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        Maybe!Position wall = nearestAtHeight(view, walker, TOWN_SEARCH_EDGES, "base:steel", TOWN_SEARCH_RINGS);
        if (wall.exists) {
            basin = walk.ensureNearest(view, wall.value, view.game.materialNamed("base:water"), TOWN_BASIN_RINGS);
        }
    }
    view.check(basin.exists, "no basin of a Monu town found");
    if (!view.isFailed) {
        view.game.rules = Rules.creative;
        view.game.placeAt(liftedOver(view, basin.value, COURT_OVER_BASIN), Length(0));
        view.mode(MovementMode.noclip);
        view.look(degrees(0), degrees(COURT_LOOK_DOWN));
        view.step();
    }
}

enum uint CUT_SOUNDINGS = 600;
enum double CUT_APART = 0.25;
enum uint CUT_STRIDES = 8;
enum float CUT_VIEW_LIFT = 0.3f;
enum double CUT_VIEW_PITCH = 60;

void monuCut(ref Script view) {
    MoonWalker walker = ontoMoon(view, SHIP_HEAVY);
    bool found = false;
    uint sounded = 0;
    if (!view.isFailed) {
        walkMoon(view, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        while (!found && sounded < CUT_SOUNDINGS) {
            walkMoon(view, walker, CUT_APART, CUT_STRIDES);
            found = isLongCut(view, walker);
            sounded += 1;
        }
    }
    view.check(found, "no ravine lies along %u soundings of a Monu", CUT_SOUNDINGS);
    if (found) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(walker.at, Length(CUT_VIEW_LIFT));
        view.look(degrees(0), degrees(CUT_VIEW_PITCH));
    }
    view.step();
}

enum float GARDEN_VIEW_X = 4.5f;
enum float GARDEN_VIEW_RISE = 2;
enum float GARDEN_VIEW_FROM = 2;
enum float GARDEN_VIEW_TO = 20;

void shipGardenView(ref Script view) {
    view.structure("ship");
    SiteFrame arm = shipArm(view, ShipFoot.scene, GARDEN_KIND);
    if (!view.isFailed) {
        SiteFrame along = shipPath(view, arm, GARDEN_EDGES[0]);
        float y = GARDEN_SOIL_Y + GARDEN_VIEW_RISE;
        viewColumn(view, along, GARDEN_VIEW_X, y, GARDEN_VIEW_FROM, GARDEN_VIEW_X, y, GARDEN_VIEW_TO);
    }
}

enum float CABIN_VIEW_RISE = 1.5f;
enum float CABIN_VIEW_IN = 0.5f;

void shipCabinOf(uint kind)(ref Script view) {
    view.structure("ship");
    SiteFrame arm = shipArm(view, ShipFoot.scene, kind);
    if (!view.isFailed) {
        SiteFrame along = shipPath(view, arm, SHIP_DOOR_EDGE);
        viewColumn(view, along, SHIP_CORRIDOR_X, SHIP_DOOR_DECK + CABIN_VIEW_RISE, GARDEN_VIEW_FROM + CABIN_VIEW_IN, SHIP_CORRIDOR_X, SHIP_DOOR_DECK + CABIN_VIEW_RISE, GARDEN_VIEW_TO);
    }
}

enum float MOON_RIM_RISE_EDGES = 3;

void moonRimView(ref Script view) {
    view.structure("ship");
    MoonWalker monu = ontoMoonUnder(view, otherTrunkUp(view, ShipFoot.scene, SHIP_HEAVY));
    if (!view.isFailed) {
        Position seen = monu.at;
        MoonWalker ochre = ontoMoonUnder(view, otherTrunkUp(view, ShipFoot.scene, SHIP_LIGHT));
        if (!view.isFailed) {
            view.mode(MovementMode.noclip);
            view.game.placeAt(ochre.at, Length(MOON_RIM_RISE_EDGES * view.game.world.graph.view.edgeOf()));
            view.check(view.game.world.graph.slotOf(seen.node).exists, "the spot on the Monu by its trunk was dropped once the body stood over the Ochre");
            if (!view.isFailed) {
                aimAt(view, seen);
            }
        }
    }
    view.step();
}
