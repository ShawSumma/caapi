module check.looking;

import core.stdc.math : atan2f;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PRECISE_PI;
import base.units : Length;
import check.aiming : aimAt;
import check.canopy : materialAt;
import check.caves : CaveScene, MouthKind, Over, enterOver, sceneOf;
import climb = check.climb;
import check.falls : Sky, enterSky;
import grounds = check.grounds;
import check.library : LibraryScene, enterLibraryScene;
import check.rigs : vertexMarksWorld;
import check.scenes : Stairs;
import check.script : Script, degrees;
import walk = check.walk : SETTLE_SECONDS, noclip;
import client.sights : sightLeadingTo;
import common.character.controller : MovementMode;
import common.material : Material;
import common.perception : Channel, Sense;
import common.position : Position;
import common.worldgen.tags : KindTag;
import common.worldgen.world : Choices;
import plugins.arbor.plugin : arborScene;
import plugins.babel.plugin : babelScene;
import plugins.bastion.plugin : bastionScene;
import plugins.connector.settings : Routing, Style;
import plugins.controls.bindings : Rules;
import plugins.controls.keys : Key;
import plugins.crafting.inventory : Stack;
import plugins.crafting.items : itemOf;
import plugins.fixtures.plugin : hamletScene, showcaseScene;
import plugins.footpath.plugin : footpathScene;
import plugins.lattice.plugin : latticeWorld;
import plugins.lenses.senses : dial;
import plugins.map.finding : arriveAtSight, firstArrivalOf;
import plugins.palace.plugin : palaceScene;
import plugins.screens.ui : DialTurn;
import plugins.session.game : RouteWaypoint;
import plugins.tower.plugin : towerScene;
import plugins.vaults.plugin : risenVaultsScene;

void enterVertexMarks(ref Script view) {
    view.scene(vertexMarksWorld(&view.content.game.base));
}

void enterDefault(ref Script view) {
    view.defaultWorld();
}

void enterArbor(ref Script view) {
    view.scene(arborScene(&view.content.places.arbor));
}

void enterBabel(ref Script view) {
    view.scene(babelScene(&view.content.places.babel));
}

void enterBastion(ref Script view) {
    view.scene(bastionScene(&view.content.places.boxes));
}

void enterTower(ref Script view) {
    view.scene(towerScene(&view.content.places.boxes));
}

void enterHamlet(ref Script view) {
    view.scene(hamletScene(&view.content.places.boxes));
}

void enterShowcase(ref Script view) {
    view.scene(showcaseScene(&view.content.places.buildings));
}

void enterFootpath(ref Script view) {
    view.scene(footpathScene(&view.content.places.trail));
}

void enterPalace(ref Script view) {
    view.scene(palaceScene(&view.content.places.palace));
}

void enterLattice(ref Script view) {
    view.scene(latticeWorld(&view.content.places.lattice));
}

void enterRisenVaults(ref Script view) {
    view.scene(risenVaultsScene(&view.content.places.vaults));
}

void inLibraries(LibraryScene which)(ref Script view) {
    enterLibraryScene(view, which);
}

void inside(Over over)(ref Script view) {
    enterOver(view, over);
}

void inSky(Sky sky)(ref Script view) {
    enterSky(view, sky);
}

void onStairs(Style style, KindTag lower, KindTag upper, Routing routing)(ref Script view) {
    view.stairs(Stairs(style, lower, upper, routing));
}

void enterMouth(MouthKind kind)(ref Script view) {
    Choices choices;
    choices.picked[0] = kind;
    view.scene(sceneOf(view, CaveScene.mouth), choices);
}

void facePitched(ref Script view, Position target) {
    RouteWaypoint toward = climb.waypointTo(view, target);
    view.look(toward.yaw, degrees(atan2f(-toward.rise.value, toward.horizontal.value) * 180 / PRECISE_PI));
}

enum float CLEAR_LIFT = 0.2f;
enum Length CLEAR_ROOM = Length(0.15f);
enum uint MOST_CLEAR_LIFTS = 20;

bool isEyeClear(ref Script view) {
    return materialAt(view, view.game.world.cameraPosition) == Maybe!Material.of(Material.none) && view.isClearAhead(CLEAR_ROOM);
}

void liftClear(ref Script view) {
    uint lifts = 0;
    while (lifts < MOST_CLEAR_LIFTS && !isEyeClear(view)) {
        noclip(view, CLEAR_LIFT, Key.jump);
        lifts += 1;
    }
}

enum uint SEEN_NEARER = 4;
enum uint SEEN_TURNS = 8;

bool isSeenFrom(alias isWanted)(ref Script view, Position focus, uint turn, float back) {
    view.game.placeAt(focus, Length(0));
    view.look(degrees(turn * 360.0 / SEEN_TURNS), degrees(0));
    noclip(view, back, Key.back);
    aimAt(view, focus);
    view.step();
    Maybe!Material seen = view.targetMaterial();
    return materialAt(view, view.game.characterState.position) == Maybe!Material.of(Material.none) && seen.exists && isWanted(view, seen.value);
}

bool isSeenAround(alias isWanted)(ref Script view, Position focus, float back) {
    uint tried = 0;
    while (tried < SEEN_TURNS * SEEN_NEARER && !isSeenFrom!isWanted(view, focus, tried % SEEN_TURNS, back * (SEEN_NEARER - tried / SEEN_TURNS) / SEEN_NEARER)) {
        tried += 1;
    }
    return tried < SEEN_TURNS * SEEN_NEARER;
}

void looking(alias enter, double yaw, double pitch)(ref Script view) {
    enter(view);
    view.look(degrees(yaw), degrees(pitch));
    view.step();
}

void lookingHere(double pitch)(ref Script view) {
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void rising(alias enter, float ahead, float rise, double pitch)(ref Script view) {
    enter(view);
    view.mode(MovementMode.noclip);
    if (ahead > 0) {
        noclip(view, ahead, Key.forward);
    }
    if (rise > 0) {
        noclip(view, rise, Key.jump);
    }
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void sunk(alias enter, float down, float ahead, double pitch)(ref Script view) {
    enter(view);
    view.mode(MovementMode.noclip);
    noclip(view, ahead, Key.forward);
    noclip(view, down, Key.sink);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void backedOut(alias enter, float back, double pitch)(ref Script view) {
    enter(view);
    view.mode(MovementMode.noclip);
    noclip(view, back, Key.back);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void checkFound(ref Script view, bool found, Material wanted) {
    const(char)[] name = walk.nameOf(view, Maybe!Material.of(wanted));
    view.check(found, "found no %.*s near where the view looks for it", cast(int) name.length, name.ptr);
}

void above(alias enter, alias block, uint rings, float lift, double pitch)(ref Script view) {
    enter(view);
    walk.spawn(view);
    Material wanted = block(view);
    Maybe!Position found = walk.ensureNearest(view, view.game.characterState.position, wanted, rings);
    checkFound(view, found.exists, wanted);
    if (!view.isFailed) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(found.value, Length(lift));
        view.look(degrees(0), degrees(pitch));
        view.step();
    }
}

void backedFrom(alias enter, alias block, uint rings, float lift, float back, double pitch, float drop = 0, double yaw = 0)(ref Script view) {
    enter(view);
    walk.spawn(view);
    if (drop > 0) {
        view.mode(MovementMode.noclip);
        noclip(view, drop, Key.sink);
    }
    Material wanted = block(view);
    Maybe!Position found = walk.ensureNearest(view, view.game.characterState.position, wanted, rings);
    checkFound(view, found.exists, wanted);
    if (!view.isFailed) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(found.value, Length(lift));
        view.look(degrees(yaw), degrees(0));
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
        view.step();
    }
}

void defaultPort(float lift, float back, double pitch)(ref Script view) {
    view.defaultWorld();
    Maybe!Position port = grounds.ensurePort(view);
    view.check(port.exists, "found no port near where the default world starts");
    if (!view.isFailed) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(port.value, Length(lift));
        noclip(view, back, Key.back);
        view.look(degrees(0), degrees(pitch));
        view.step();
    }
}

void atSight(KindTag place, double yaw, double pitch)(ref Script view) {
    view.defaultWorld();
    MaybeIndex!uint index = sightLeadingTo(view.game.world.graph, place);
    view.check(index.exists, "the default world declares no sight that leads there");
    if (!view.isFailed) {
        view.check(arriveAtSight(view.game, index.value, firstArrivalOf(view.game, index.value)), "found no such place");
        view.look(degrees(yaw), degrees(pitch));
    }
    view.step();
}

enum double SET_DOWN_SECONDS = 0.5;
enum uint SET_DOWN_TURNS = 12;

void setDown(alias enter, alias block, double pitch)(ref Script view) {
    enter(view);
    view.game.rules = Rules.creative;
    walk.spawn(view);
    view.look(degrees(0), degrees(pitch));
    view.game.inventory.slots[0] = Stack(itemOf(block(view)), 1);
    view.material(1);
    view.wait(SET_DOWN_SECONDS);
    uint turned = 0;
    bool isDown = view.interact();
    while (turned < SET_DOWN_TURNS && !isDown) {
        view.look(degrees(360.0 / SET_DOWN_TURNS), degrees(0));
        view.step();
        isDown = view.interact();
        turned += 1;
    }
    view.check(isDown, "could not set the block down");
    view.wait(SET_DOWN_SECONDS);
}

void around(double yaw)(ref Script view) {
    view.mode(MovementMode.noclip);
    noclip(view, 0.5f, Key.jump);
    view.look(degrees(yaw), degrees(10));
    view.step();
}

void standing(double yaw)(ref Script view) {
    view.look(degrees(yaw), degrees(0));
    view.step();
}

void besideAxis(alias enter, float height, float away, double pitch)(ref Script view) {
    enter(view);
    view.mode(MovementMode.noclip);
    view.enterStructure(Length(height));
    noclip(view, away, Key.back);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void followRoute(ref Script view, Maybe!size_t last) {
    view.enterRoute();
    view.wait(SETTLE_SECONDS);
    climb.follow(view, last);
    view.wait(SETTLE_SECONDS);
}

void towardWaypoint(alias enter, size_t number, double pitch)(ref Script view) {
    enter(view);
    view.enterRoute();
    view.wait(SETTLE_SECONDS);
    view.look(view.needWaypoint(number).yaw, degrees(pitch));
    view.step();
}

void atRouteStart(alias enter, double yaw, double pitch)(ref Script view) {
    enter(view);
    view.enterRoute();
    view.wait(SETTLE_SECONDS);
    view.look(degrees(yaw), degrees(pitch));
    view.step();
}

void routeEnd(alias enter, Maybe!size_t last, double pitch)(ref Script view) {
    enter(view);
    followRoute(view, last);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void alongRoute(alias enter, size_t last, double pitch)(ref Script view) {
    enter(view);
    followRoute(view, Maybe!size_t.of(last));
    view.look(view.needWaypoint(last + 1).yaw, degrees(pitch));
    view.step();
}

enum float LANDING_BACK = 0.35f;
enum float LANDING_RISE = 0.12f;

void landing(alias enter, size_t legs)(ref Script view) {
    enter(view);
    view.reveal(view.base.families.mist);
    view.enterRoute(view.game.world.graph.structures.blueprint.route.length / legs);
    view.mode(MovementMode.noclip);
    noclip(view, LANDING_RISE, Key.jump);
    noclip(view, LANDING_BACK, Key.back);
    view.look(degrees(0), degrees(5));
    view.step();
}

void fromRouteStart(alias enter, float rise, float back, double pitch)(ref Script view) {
    enter(view);
    view.enterRoute();
    view.mode(MovementMode.noclip);
    if (rise > 0) {
        noclip(view, rise, Key.jump);
    }
    noclip(view, back, Key.back);
    view.look(degrees(0), degrees(pitch));
    view.step();
}

void connectorFromAside(alias enter)(ref Script view) {
    fromRouteStart!(enter, 0.5f, 1.1f, -15)(view);
}

void connectorFoot(alias enter, float back, float rise)(ref Script view) {
    fromRouteStart!(enter, rise, back, 0)(view);
}

void behindRoute(alias enter)(ref Script view) {
    fromRouteStart!(enter, 0, 1.2f, -40)(view);
}

void revealed(alias enter)(ref Script view) {
    enter(view);
    view.reveal(view.base.families.mist);
}

struct Way {
    Channel channel;
    float toward;
}

void perceiving(Way way, double pitch)(ref Script view) {
    view.perceiveMoving(Sense.of(way.channel), way.toward);
    lookingHere!pitch(view);
}

void dialTurns(ref Script view, Channel channel, int turns) {
    int left = turns;
    while (left > 0) {
        view.game.dial(channel, DialTurn.up);
        left -= 1;
    }
    while (left < 0) {
        view.game.dial(channel, DialTurn.down);
        left += 1;
    }
    view.step();
}

void overLand(ref Script view) {
    view.mode(MovementMode.noclip);
    noclip(view, 0.4f, Key.jump);
    view.look(degrees(0), degrees(15));
    view.wait(2);
}

void shaped(Way way)(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.perceiveMoving(Sense.of(way.channel), way.toward);
    overLand(view);
}

void unshaped(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    overLand(view);
}

void tunedShape(alias look, Channel channel, int turns)(ref Script view) {
    look(view);
    dialTurns(view, channel, turns);
}

void oreSightView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    view.perceiveMoving(Sense.of(Channel.oreSight), 1);
    view.mode(MovementMode.noclip);
    noclip(view, 0.8f, Key.sink);
    view.look(degrees(0), degrees(20));
    view.wait(1);
}

void cityBlock(ref Script view) {
    enterOver(view, Over.city);
    view.mode(MovementMode.noclip);
    view.look(degrees(90), degrees(0));
    noclip(view, 0.3f, Key.back);
    noclip(view, 0.3f, Key.jump);
    view.look(degrees(0), degrees(20));
    liftClear(view);
    view.step();
}

void cityShaped(Way way)(ref Script view) {
    cityBlock(view);
    view.perceiveMoving(Sense.of(way.channel), way.toward);
    view.step();
}
