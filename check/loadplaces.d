module check.loadplaces;

import base.maybe : Maybe;
import base.units : Length;
import check.canopy : goToCanopy, overDeck;
import check.caves : MouthKind;
import climb = check.climb;
import check.crowns : Grown;
import check.grounds : BENEATH_EDGES, Beneath, ensureUnderGround;
import check.looking : enterMouth, facePitched;
import check.script : NamedScript, Script, degrees;
import check.shippaths : Branch, DOOR_STAND_LIFT, SHIP_CABIN_MIDDLE, SHIP_DOOR_Y, SHIP_HEAVY, SHIP_LINK_EDGES, SHIP_OUT_X, SHIP_PIVOT_PROBE, SHIP_PROBE_X, SHIP_PROBE_Y, ShipFoot, TRUNK_STAND_X, onwardArm, otherTrunkUp, shipBeyond, shipGravityAt, shipGround, shipHome, shipPath, trunkSpot;
import check.temples : Seen, nearestTemple, positionOf;
import check.templeviews : FRONT_AWAY, FRONT_EYE, LOOK_AT;
import walk = check.walk;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.site : Turn;
import common.worldgen.structure : SiteFrame, edgeCells, turnSite;
import plugins.turtle.vectors : Vec;

enum uint NEAR_LINKS = 2;
enum uint FAR_LINKS = 10;
enum uint FARTHEST_LINKS = 40;
enum int TRUNK_EDGE = 2;
enum int AHEAD_EDGES = 3;
enum size_t TUNNEL_HALVES = 2;
enum int CROWN_STOREY = 4;
enum double CROWN_ASIDE = 14;

void underSpawn(ref Script world) {
    Maybe!Position window = ensureUnderGround(world, Beneath.open);
    world.check(window.exists, "no node %d and a half edges under a ground vertex near spawn is in the open void", BENEATH_EDGES);
    if (window.exists) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(window.value, Length(0));
    }
}

void bottomRock(ref Script world) {
    Maybe!Seen found = nearestTemple(world);
    if (found.exists) {
        Graph* graph = &world.game.world.graph;
        world.mode(MovementMode.noclip);
        world.game.placeAt(positionOf(*graph, found.value, Vec(0, found.value.layout.courtY + FRONT_AWAY, FRONT_EYE)), Length(0));
        facePitched(world, positionOf(*graph, found.value, Vec(0, 0, LOOK_AT)));
    }
}

void inTunnel(size_t halves)(ref Script world) {
    enterMouth!(MouthKind.tunnel)(world);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    size_t stops = world.game.world.graph.structures.blueprint.route.length;
    if (halves > 0) {
        climb.follow(world, Maybe!size_t.of((stops - 1) * halves / TUNNEL_HALVES));
    }
}

void climbing(ref Script world) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, ShipFoot.found), Turn.pitchUp);
    world.mode(MovementMode.noclip);
    world.game.placeAt(trunkSpot(world, up, TRUNK_STAND_X, TRUNK_STAND_X, TRUNK_EDGE * edgeCells(graph.layout.dimension)), Length(0));
    world.look(degrees(0), degrees(-walk.STRAIGHT_DOWN_DEGREES));
}

void trunkGround(ref Script world) {
    SiteFrame up = otherTrunkUp(world, ShipFoot.found, SHIP_HEAVY);
    world.mode(MovementMode.noclip);
    world.game.placeAt(trunkSpot(world, up, SHIP_OUT_X, SHIP_DOOR_Y, 1), Length(DOOR_STAND_LIFT));
}

void inCrown(ref Script world) {
    goToCanopy(world);
    Maybe!Grown found = Grown.near(world);
    world.check(found.exists, "no great tree stands where its canopy is");
    if (found.exists) {
        Grown grown = found.value;
        world.mode(MovementMode.noclip);
        world.game.placeAt(overDeck(world, grown, grown.lowest + CROWN_STOREY, 45, CROWN_ASIDE, 2), Length(0));
        grown.release();
    }
}

void alongShip(uint links)(ref Script world) {
    SiteFrame pivot = shipHome(world, ShipFoot.found);
    SiteFrame arm = pivot;
    foreach (link; 0 .. links) {
        uint arrived = 0;
        if (link > 0) {
            arrived = 1;
        }
        arm = onwardArm(world, pivot, cast(Branch)(link % 2), arrived);
        pivot = shipBeyond(world, arm);
        shipGravityAt(world, arm, SHIP_LINK_EDGES - 1, SHIP_PIVOT_PROBE);
    }
    SiteFrame near = shipPath(world, arm, SHIP_CABIN_MIDDLE);
    SiteFrame ahead = shipPath(world, arm, SHIP_CABIN_MIDDLE + AHEAD_EDGES);
    world.mode(MovementMode.noclip);
    world.game.placeAt(walk.columnPosition(world, near, SHIP_PROBE_X, SHIP_PROBE_Y, 0), Length(0));
    world.look(climb.waypointTo(world, walk.columnPosition(world, ahead, SHIP_PROBE_X, SHIP_PROBE_Y, 0)).yaw, degrees(0));
}

immutable NamedScript[] LOAD_PLACES = [
    NamedScript("load/under-spawn", &underSpawn),
    NamedScript("load/bottom-rock", &bottomRock),
    NamedScript("load/tunnel-mouth", &inTunnel!0),
    NamedScript("load/tunnel-inside", &inTunnel!1),
    NamedScript("load/tunnel-end", &inTunnel!TUNNEL_HALVES),
    NamedScript("load/climbing", &climbing),
    NamedScript("load/trunk-ground", &trunkGround),
    NamedScript("load/crown", &inCrown),
    NamedScript("load/links-2", &alongShip!NEAR_LINKS),
    NamedScript("load/links-10", &alongShip!FAR_LINKS),
    NamedScript("load/links-40", &alongShip!FARTHEST_LINKS),
];
