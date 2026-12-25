module app.scripts.hidden;

import app.script : Script, materialNamed;
import app.scripts.claims : Measure, Topic, link;
import climb = app.scripts.climb;
import app.scripts.tests : HIDDEN_RISE, HIDDEN_STAIR;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import common.character.controller : MovementMode;
import common.material : has;
import plugins.game.keys : Key;

enum size_t INSIDE_STOP = 7;
enum float SINK_INTO_TREAD = 0.03f;

void hiddenClimb(ref Script world) {
    world.structure(HIDDEN_STAIR);
    world.perceive("base:mist-sight");
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing at the foot of the revealed stair");
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints on the revealed stair", reached);
    world.link(Topic.perception, Topic.movement, "A stair of hidden blocks can be climbed while perception reveals them.", world.isOnGround() && world.altitude().value > HIDDEN_RISE, Measure.of("climbed to", world.altitude().value));
}

void hiddenUnrevealed(ref Script world) {
    world.structure(HIDDEN_STAIR);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    climb.follow(world, Maybe!size_t.init);
    bool stuck = world.takeFailure();
    world.check(stuck, "walked the whole route of a stair that is not revealed");
    world.link(Topic.perception, Topic.movement, "Hidden blocks that are not revealed do not hold the body up.", world.altitude().value < HIDDEN_RISE, Measure.of("rose to", world.altitude().value));
}

void hiddenRevealInside(ref Script world) {
    world.structure(HIDDEN_STAIR);
    world.perceive("base:mist-sight");
    world.enterRoute(INSIDE_STOP);
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on a revealed tread");
    world.perceive("plain");
    world.mode(MovementMode.noclip);
    world.press(SINK_INTO_TREAD / walk.NOCLIP_SPEED, Key.sink);
    world.perceive("base:mist-sight");
    world.link(Topic.perception, Topic.movement, "Hidden blocks that are revealed while the body is inside them stay passable.", !world.game.reveal.touchable.has(world.game.materialNamed("base:mist-stone")));
    world.mode(MovementMode.walk);
    world.wait(walk.LANDING_SECONDS);
    world.check(world.isOnGround(), "did not land after falling out of the stair");
    world.link(Topic.perception, Topic.movement, "Revealed hidden blocks turn solid once the body is no longer inside them.", world.game.reveal.touchable.has(world.game.materialNamed("base:mist-stone")));
}
