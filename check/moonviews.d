module check.moonviews;

import base.maybe : Maybe;
import base.units : Angle, Length;
import check.aiming : aimAt, viewColumn;
import check.bench : turnAt;
import check.canopy : placeBeside;
import climb = check.climb;
import check.monu : BAND_CORNERS, MastPlace, mastPiece, mastPlace;
import check.moon : MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES, MoonWalker, ensureTown, isLongCut, liftedOver, ontoMoon, ontoMoonUnder, walkMoon;
import check.ochre : Grove, findGrove, ochreTowerStair;
import check.script : Script, degrees;
import check.ship : GARDEN_EDGES, GARDEN_KIND, GARDEN_SOIL_Y, PowerRoom, SHIP_COMPARTMENT_X, SHIP_CORRIDOR_X, SHIP_DOOR_ALONG, SHIP_DOOR_DECK, SHIP_DOOR_EDGE, SHIP_LEVER_ALONG, SHIP_POWER_RISE, SHIP_POWER_X, powerBlock, powerRoomOf, pushToward, shipDeckStand, spokeFoot, tetherUp;
import check.shippaths : DOOR_STAND_LIFT, SHIP_HEAVY, SHIP_LIGHT, SHIP_MIDDLE, ShipFoot, enterShip, middleArmBeyond, otherTrunkUp, shipArm, shipGround, shipPath, trunkSpot, trunkUpFrom;
import walk = check.walk : SETTLE_SECONDS, noclip;
import client.hosting : probeRelief;
import client.sights : ensureSpot, firstCorner;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.climatehere : ensureHorosphereHeight;
import common.worldgen.horospheres : edgeOf;
import common.worldgen.site : SitePart, Spot, Turn;
import common.worldgen.structure : SiteFrame, ensureSiteHash, forwarded, moveToLevel, siteOf, turnSite;
import plugins.game.around : spotAt;
import plugins.game.bindings : Rules;
import plugins.game.clones : Use;
import plugins.game.keys : Key;
import plugins.ship.tether : CAR_ACROSS, CAR_ALONG, SHAFT_CENTER, carStop;
import plugins.ship.trunk : DOOR_HEIGHT, KEEL_FIRST_LANDING;

void overMoon(ref Script view, ref const MoonWalker walker, float edges, double pitch) {
    view.mode(MovementMode.noclip);
    view.game.placeAt(walker.at, Length(edges * view.game.world.graph.view.edgeOf()));
    view.look(degrees(0), degrees(pitch));
}

enum float VENTS_LIFT_EDGES = 0.4f;
enum double VENTS_PITCH = 15;

void toxicView(ref Script view) {
    enterShip(view);
    MoonWalker walker = ontoMoonUnder(view, trunkUpFrom(view, middleArmBeyond(view, ShipFoot.scene)));
    if (!view.isFailed) {
        walkMoon(view, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        overMoon(view, walker, VENTS_LIFT_EDGES, VENTS_PITCH);
    }
    view.step();
}

enum float ROOFS_LIFT_EDGES = 3;
enum double ROOFS_PITCH = 60;

void ochreRoofs(ref Script view) {
    MoonWalker walker = ontoMoon(view, SHIP_LIGHT);
    if (!view.isFailed) {
        walkMoon(view, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        overMoon(view, walker, ROOFS_LIFT_EDGES, ROOFS_PITCH);
    }
    view.step();
}

enum double WILD_LOAD_SECONDS = 8;
enum double WILD_APART = 0.5;

void moonWild(uint kind, float rise, double pitch)(ref Script view) {
    MoonWalker walker = ontoMoon(view, kind);
    if (!view.isFailed) {
        walkMoon(view, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        overMoon(view, walker, rise, pitch);
        uint moved = 0;
        while (moved < MOON_VIEW_TRIES && walk.solidCellsAt(view, view.game.characterState.position) > 0) {
            walkMoon(view, walker, WILD_APART, MOON_VIEW_STRIDES);
            view.game.placeAt(walker.at, Length(rise * view.game.world.graph.view.edgeOf()));
            moved += 1;
        }
        view.live();
        view.wait(WILD_LOAD_SECONDS);
    }
    view.step();
}

enum double GROVE_LOAD_SECONDS = 6;

void ochreGrove(float over, float away, float toward)(ref Script view) {
    Grove grove = findGrove(view);
    if (grove.found) {
        Graph* graph = &view.game.world.graph;
        placeBeside(view, (*graph).ensureSpot(grove.up, Spot(0, 0, grove.relief + over)), (*graph).ensureSpot(grove.up, Spot(1, 1, grove.relief + over)), away);
        aimAt(view, (*graph).ensureSpot(grove.up, Spot(0, 0, grove.relief + toward)));
        view.live();
        view.wait(GROVE_LOAD_SECONDS);
        view.step();
    }
}

void ochreTower(double turned)(ref Script view) {
    ochreTowerStair(view);
    view.look(degrees(turned), degrees(0));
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

enum float MOON_RIM_RISE_EDGES = 3;

void moonRimView(ref Script view) {
    enterShip(view);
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

void monuTown(float over, double pitch)(ref Script view) {
    MoonWalker walker = ontoMoon(view, SHIP_HEAVY);
    Maybe!Position basin = ensureTown(view, walker).basin;
    view.check(basin.exists, "no basin of a Monu town found");
    if (!view.isFailed) {
        view.game.rules = Rules.creative;
        view.game.placeAt(liftedOver(view, basin.value, over), Length(0));
        view.mode(MovementMode.noclip);
        view.look(degrees(0), degrees(pitch));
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

enum double BAND_LOAD_SECONDS = 6;
immutable float[2][4] BAND_SIDES = [[1, 1], [-1, 1], [-1, -1], [1, -1]];

void bandView(float low, float high, float away, float over, float toward)(ref Script view) {
    MoonWalker walker = ontoMoon(view, SHIP_HEAVY);
    if (!view.isFailed) {
        Graph* graph = &view.game.world.graph;
        SiteFrame foot = graph.horospheres.horosphere(walker.moon).foot;
        ulong footHash = graph.view.ensureSiteHash(foot, SitePart.vertex);
        float relief = 0;
        bool isWithinBand(SiteFrame corner) {
            relief = cast(float) graph.view.probeRelief(siteOf(corner), walker.moon);
            return !(relief < low) && relief < high && graph.view.ensureSiteHash(corner, SitePart.vertex) != footHash;
        }
        Maybe!SiteFrame corner = firstCorner!isWithinBand(*graph, foot, BAND_CORNERS);
        view.check(corner.exists, "no vertex of a Monu lies in the band looked for");
        if (corner.exists) {
            SiteFrame up = graph.view.turnSite(corner.value, Turn.pitchUp);
            view.game.rules = Rules.creative;
            view.mode(MovementMode.noclip);
            uint side = 0;
            while (side < BAND_SIDES.length && (side == 0 || walk.solidCellsAt(view, view.game.characterState.position) > 0)) {
                Position from = (*graph).ensureSpot(up, Spot(BAND_SIDES[side][0] * away, BAND_SIDES[side][1] * away, relief + over));
                view.game.generateWithin(from, view.game.bodyReach());
                view.game.placeAt(from, Length(0));
                side += 1;
            }
            aimAt(view, (*graph).ensureSpot(up, Spot(0, 0, relief + toward)));
            view.live();
            view.wait(BAND_LOAD_SECONDS);
        }
    }
    view.step();
}

enum Spot MAST_SEEN_FROM = Spot(9, 2, 5);
enum float MAST_SEEN_AT = 7;

void mastCloseView(ref Script view) {
    MastPlace mast = mastPlace(view);
    if (!view.isFailed) {
        Maybe!Position lever = mastPiece(view, mast, view.blocks.lever);
        if (lever.exists) {
            turnAt(view, spotAt(view.game, lever.value).value);
        }
        Graph* graph = &view.game.world.graph;
        view.game.rules = Rules.creative;
        view.mode(MovementMode.noclip);
        view.game.placeAt((*graph).ensureSpot(mast.up, Spot(MAST_SEEN_FROM.x, MAST_SEEN_FROM.y, mast.foot + MAST_SEEN_FROM.z)), Length(0));
        aimAt(view, (*graph).ensureSpot(mast.up, Spot(0, 0, mast.foot + MAST_SEEN_AT)));
        view.wait(BAND_LOAD_SECONDS);
    }
    view.step();
}

enum float MAST_VIEW_BACK = -11.5f;
enum float MAST_VIEW_ASIDE = -11.5f;
enum float MAST_VIEW_HEIGHT = 20;
enum float MAST_VIEW_AT = 12;
enum double MAST_VIEW_PITCH = 10;

void mastView(ref Script view) {
    enterShip(view);
    SiteFrame up = otherTrunkUp(view, ShipFoot.scene, SHIP_HEAVY);
    view.game.rules = Rules.creative;
    view.mode(MovementMode.noclip);
    view.game.placeAt(walk.columnPosition(view, up, MAST_VIEW_BACK, MAST_VIEW_ASIDE, MAST_VIEW_HEIGHT), Length(0));
    view.wait(MOON_VIEW_SECONDS);
    view.look(climb.waypointTo(view, walk.columnPosition(view, up, 0, 0, MAST_VIEW_AT)).yaw, degrees(MAST_VIEW_PITCH));
    view.step();
}

enum size_t SHIP_TETHER_FROM_END = 10;
enum size_t SHIP_CABIN_FROM_END = 65;
enum size_t SHIP_PIVOT_FROM_END = 2;
enum size_t TRUNK_VIEW_STOP = 40;
enum double SHIP_SETTLE_SECONDS = 0.5;

void facingNext(ref Script view, size_t stop) {
    view.enterRoute(stop);
    view.wait(SHIP_SETTLE_SECONDS);
    view.look(view.needWaypoint(stop + 1).yaw, degrees(0));
    view.step();
}

void shipFromEnd(size_t stops)(ref Script view) {
    enterShip(view);
    facingNext(view, view.game.world.graph.structures.blueprint.route.length - stops);
}

void trunkStairView(ref Script view) {
    enterShip(view);
    facingNext(view, TRUNK_VIEW_STOP);
}

enum float SHIP_FOOT_BACK = 1.2f;
enum float SHIP_FOOT_RISE = 0.35f;
enum double SHIP_FOOT_PITCH = -5;

void shipFootView(ref Script view) {
    enterShip(view);
    facingNext(view, 1);
    view.mode(MovementMode.noclip);
    noclip(view, SHIP_FOOT_BACK, Key.back);
    noclip(view, SHIP_FOOT_RISE, Key.jump);
    view.look(degrees(0), degrees(SHIP_FOOT_PITCH));
    view.step();
}

enum int SHIP_COUNCIL_EDGE = 10;
enum float SHIP_ROOM_FROM_X = -3;
enum float SHIP_ROOM_FROM_Z = 3;
enum float SHIP_ROOM_TOWARD_X = 6;
enum float SHIP_ROOM_TOWARD_Z = 14;
enum float SHIP_ROOM_Y = 5;
enum float SHIP_ROOM_LIFT = 0.03f;
enum double SHIP_ROOM_PITCH = 25;

void shipRoomView(ref Script view) {
    enterShip(view);
    SiteFrame edge = shipPath(view, shipArm(view, ShipFoot.scene, SHIP_MIDDLE), SHIP_COUNCIL_EDGE);
    view.game.placeAt(walk.columnPosition(view, edge, SHIP_ROOM_FROM_X, SHIP_ROOM_Y, SHIP_ROOM_FROM_Z), Length(SHIP_ROOM_LIFT));
    view.wait(SHIP_SETTLE_SECONDS);
    view.look(climb.waypointTo(view, walk.columnPosition(view, edge, SHIP_ROOM_TOWARD_X, SHIP_ROOM_Y, SHIP_ROOM_TOWARD_Z)).yaw, degrees(SHIP_ROOM_PITCH));
    view.step();
}

enum float ACROSS_EYE = 1.6f;
enum float ACROSS_AT = 0.5f;
enum float ACROSS_FROM_X = -1;
enum float ACROSS_FROM_Z = 2.5f;
enum float ACROSS_TO_X = 8;
enum float ACROSS_TO_Z = 15;

void shipAcross(uint kind, int deck, int edge)(ref Script view) {
    enterShip(view);
    SiteFrame along = shipPath(view, shipArm(view, ShipFoot.scene, kind), edge);
    if (!view.isFailed) {
        float floor = shipDeckStand(deck);
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.columnPosition(view, along, ACROSS_FROM_X, floor + ACROSS_EYE, ACROSS_FROM_Z), Length(0));
        view.step();
        aimAt(view, walk.columnPosition(view, along, ACROSS_TO_X, floor + ACROSS_AT, ACROSS_TO_Z));
        view.step();
    }
}

enum float CAR_VIEW_OUT = 2;
enum float CAR_VIEW_ASIDE = 3;
enum int CAR_VIEW_UNDER = 3;

void carStopView(ref Script view) {
    enterShip(view);
    SiteFrame up = tetherUp(view, shipArm(view, ShipFoot.scene, SHIP_MIDDLE));
    if (!view.isFailed) {
        int stop = carStop(spokeFoot(view.game.world.graph.layout.dimension, 1) - 1 - DOOR_HEIGHT, -1);
        float along = SHAFT_CENTER + CAR_ALONG + 0.5f;
        view.game.rules = Rules.creative;
        view.mode(MovementMode.noclip);
        view.game.placeAt(trunkSpot(view, up, CAR_ACROSS - CAR_VIEW_OUT, along + CAR_VIEW_ASIDE, stop - CAR_VIEW_UNDER), Length(0));
        view.wait(SHIP_SETTLE_SECONDS);
        aimAt(view, trunkSpot(view, up, CAR_ACROSS + 1.5f, along, stop));
        view.step();
    }
}

enum float SHIP_POWER_VIEW_X = 4.5f;
enum float SHIP_POWER_VIEW_ALONG = 9;

void shipPowerView(ref Script view) {
    enterShip(view);
    PowerRoom room = powerRoomOf(view);
    turnAt(view, powerBlock(view, room, SHIP_POWER_RISE, SHIP_LEVER_ALONG));
    view.game.placeAt(walk.columnPosition(view, room.near, SHIP_POWER_VIEW_X, room.deck + 1, SHIP_POWER_VIEW_ALONG), Length(DOOR_STAND_LIFT));
    view.wait(SETTLE_SECONDS);
    view.look(climb.waypointTo(view, walk.columnPosition(view, room.near, SHIP_POWER_X, room.deck + SHIP_POWER_RISE, SHIP_POWER_VIEW_ALONG)).yaw, degrees(0));
    view.step();
}

enum float SHIP_DOOR_VIEW_BACK = 0.2f;

void shipDoorView(Use use)(ref Script view) {
    enterShip(view);
    SiteFrame near = shipPath(view, shipArm(view, ShipFoot.scene, SHIP_MIDDLE), SHIP_DOOR_EDGE);
    float y = shipDeckStand(SHIP_DOOR_DECK);
    Position inside = walk.columnPosition(view, near, SHIP_COMPARTMENT_X, y, SHIP_DOOR_ALONG);
    view.game.placeAt(walk.columnPosition(view, near, SHIP_CORRIDOR_X, y, SHIP_DOOR_ALONG), Length(DOOR_STAND_LIFT));
    view.wait(SETTLE_SECONDS);
    pushToward(view, inside);
    if (use == Use.used) {
        view.interact();
    }
    noclip(view, SHIP_DOOR_VIEW_BACK, Key.back);
    view.look(climb.waypointTo(view, inside).yaw, degrees(0));
    view.step();
}

enum int SHIP_NUMBER_EDGE = KEEL_FIRST_LANDING;
enum float SHIP_NUMBER_CELL = 1.5f;
enum float SHIP_NUMBER_FROM = -1.5f;
enum float SHIP_NUMBER_WALL = -4.5f;

void shipNumber(ref Script view) {
    enterShip(view);
    Graph* graph = &view.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(view, ShipFoot.scene), Turn.pitchUp);
    SiteFrame near = graph.view.moveToLevel(forwarded(up, SHIP_NUMBER_EDGE), 0);
    view.mode(MovementMode.noclip);
    view.game.placeAt(walk.columnPosition(view, near, SHIP_NUMBER_FROM, 0, SHIP_NUMBER_CELL), Length(0));
    view.wait(SETTLE_SECONDS);
    view.look(climb.waypointTo(view, walk.columnPosition(view, near, SHIP_NUMBER_WALL, 0, SHIP_NUMBER_CELL)).yaw, degrees(0));
    view.step();
}

enum float GARDEN_VIEW_X = 4.5f;
enum float GARDEN_VIEW_RISE = 2;
enum float GARDEN_VIEW_FROM = 2;
enum float GARDEN_VIEW_TO = 20;

void shipGardenView(ref Script view) {
    enterShip(view);
    SiteFrame arm = shipArm(view, ShipFoot.scene, GARDEN_KIND);
    if (!view.isFailed) {
        float y = GARDEN_SOIL_Y + GARDEN_VIEW_RISE;
        viewColumn(view, shipPath(view, arm, GARDEN_EDGES[0]), GARDEN_VIEW_X, y, GARDEN_VIEW_FROM, GARDEN_VIEW_X, y, GARDEN_VIEW_TO);
    }
}

enum float CABIN_VIEW_RISE = 1.5f;
enum float CABIN_VIEW_FROM = 2.5f;

void shipCabinOf(uint kind)(ref Script view) {
    enterShip(view);
    SiteFrame arm = shipArm(view, ShipFoot.scene, kind);
    if (!view.isFailed) {
        float y = SHIP_DOOR_DECK + CABIN_VIEW_RISE;
        viewColumn(view, shipPath(view, arm, SHIP_DOOR_EDGE), SHIP_CORRIDOR_X, y, CABIN_VIEW_FROM, SHIP_CORRIDOR_X, y, GARDEN_VIEW_TO);
    }
}
