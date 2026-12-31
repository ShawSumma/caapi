module check.hidden;

import base.maybe : Maybe;
import check.claims : Measure, Topic, link;
import climb = check.climb;
import check.scenes : PLAIN, Stairs;
import check.script : Script;
import walk = check.walk;
import common.character.controller : MovementMode;
import common.material : has;
import plugins.connector.settings : Routing, Style;
import plugins.controls.keys : Key;
import plugins.grounds.tags : CITY;

enum float HIDDEN_RISE = 1.5f;
enum Stairs HIDDEN_STAIR = Stairs(Style.hidden, PLAIN, CITY, Routing.routed);
enum size_t INSIDE_STOP = 7;
enum float SINK_INTO_TREAD = 0.03f;

void hiddenClimb(ref Script world) {
    world.stairs(HIDDEN_STAIR);
    world.reveal(world.base.families.mist);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing at the foot of the revealed stair");
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints on the revealed stair", reached);
    world.link(Topic.perception, Topic.movement, "A stair of hidden blocks can be climbed while perception reveals them.", world.isOnGround() && world.altitude().value > HIDDEN_RISE, Measure.of("climbed to", world.altitude().value));
}

void hiddenUnrevealed(ref Script world) {
    world.stairs(HIDDEN_STAIR);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    climb.follow(world, Maybe!size_t.init);
    bool stuck = world.takeFailure();
    world.check(stuck, "walked the whole route of a stair that is not revealed");
    world.link(Topic.perception, Topic.movement, "Hidden blocks that are not revealed do not hold the body up.", world.altitude().value < HIDDEN_RISE, Measure.of("rose to", world.altitude().value));
}

void hiddenRevealInside(ref Script world) {
    world.stairs(HIDDEN_STAIR);
    world.reveal(world.base.families.mist);
    world.enterRoute(INSIDE_STOP);
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on a revealed tread");
    world.seePlainly();
    world.mode(MovementMode.noclip);
    world.press(SINK_INTO_TREAD / walk.NOCLIP_SPEED, Key.sink);
    world.reveal(world.base.families.mist);
    world.link(Topic.perception, Topic.movement, "Hidden blocks that are revealed while the body is inside them stay passable.", !world.game.reveal.touchable.has(world.base.mistStone));
    world.mode(MovementMode.walk);
    world.wait(walk.LANDING_SECONDS);
    world.check(world.isOnGround(), "did not land after falling out of the stair");
    world.link(Topic.perception, Topic.movement, "Revealed hidden blocks turn solid once the body is no longer inside them.", world.game.reveal.touchable.has(world.base.mistStone));
}
