module check.canopyclimb;

import check.areapaths : pathAt, pathOf, shown;
import check.canopy : Crown, LEAST_CLEAR_EDGES, crownNear, loadAround, underFeet;
import check.claims : Measure, Topic, claim;
import check.going : goTo;
import check.script : Script;
import walk = check.walk;
import base.maybe : Maybe;
import plugins.canopy.canopy : CANOPY, CANOPY_AREA;
import plugins.game.areas : AreaPath;
import plugins.game.hud : LINE_CAPACITY;

void goToCanopy(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Maybe!Crown atStart = crownNear(world);
    world.check(!atStart.exists, "a canopy tree stands by the start of Worlds");
    goTo(world, CANOPY);
}

void inWorlds(ref Script view) {
    goToCanopy(view);
    if (!view.isFailed) {
        view.wait(walk.LANDING_SECONDS);
        loadAround(view);
        view.step();
    }
}

void foundInWorlds(ref Script world) {
    goToCanopy(world);
    if (!world.isFailed) {
        world.wait(walk.LANDING_SECONDS);
        float up = world.altitude().value / world.game.blockLength().value;
        AreaPath here = pathAt(world, world.game.characterState.position);
        char[LINE_CAPACITY] hereShown;
        world.claim(Topic.structures, "Canopies hang in some of the great trees of Worlds, and none by the start: arriving at the nearest, the body stands on an island high over the land, and the place is a great tree's canopy.", world.isOnGround() && up > LEAST_CLEAR_EDGES * 24 && here == pathOf(world.game, CANOPY_AREA), Measure.of("blocks over the land's plane", up), Measure.of("stands on", walk.nameOf(world, underFeet(world))), Measure.of("place", shown(world.game, here, hereShown[])));
    }
}
