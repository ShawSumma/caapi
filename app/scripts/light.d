module app.scripts.light;

import app.script : Script, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.tests : landed;
import app.scripts.caves : CAVES_DEEP_STOP, cavesRim;
import base.units : Ratio, Time;
import common.color : Seen;
import common.material : MaterialSet;
import common.perception : Channel, ViewEffects, darkWeights, viewOf;
import core.stdc.math : fabsf;
import contract.material : Material;
import plugins.game.senses : dial, undial;
import plugins.game.ui : DialTurn;
import walk = app.scripts.walk;

enum uint DARK_TURNS = 5;
enum float GREY_AGREES = 1e-5f;

ViewEffects viewTurned(ref Script world, Channel channel, DialTurn turn) {
    foreach (_; 0 .. DARK_TURNS) {
        world.game.dial(channel, turn);
    }
    ViewEffects made = world.game.perception.viewOf(Time(0), MaterialSet.init, Ratio(1), world.game.loaded.materials);
    world.game.undial(channel);
    return made;
}

void lightNightSight(ref Script world) {
    world.defaultWorld();
    float plain = world.game.perception.viewOf(Time(0), MaterialSet.init, Ratio(1), world.game.loaded.materials).darkSight;
    float raised = world.viewTurned(Channel.nightSight, DialTurn.up).darkSight;
    float lowered = world.viewTurned(Channel.nightSight, DialTurn.down).darkSight;
    world.claim(Topic.perception, "Night sight scales the faint light that lies on every face: undialed it is as the world has it, dialed up the dark shows more and dialed down it shows less.", plain == 1 && raised > plain && lowered < plain && lowered > 0, Measure.of("dark light undialed, times", plain), Measure.of("dialed up", raised), Measure.of("dialed down", lowered));
}

void lightDarkColor(ref Script world) {
    world.defaultWorld();
    Seen weights = darkWeights();
    float plain = world.game.perception.viewOf(Time(0), MaterialSet.init, Ratio(1), world.game.loaded.materials).darkDrawn;
    float raised = world.viewTurned(Channel.darkColor, DialTurn.up).darkDrawn;
    float lowered = world.viewTurned(Channel.darkColor, DialTurn.down).darkDrawn;
    world.claim(Topic.perception, "On a face with only the faint light the colors draw toward one direction weighted to green and blue: a grey stays the same grey, red falls darker than blue, and color in the dark dialed up draws them less and dialed down draws them more, never past grey.", fabsf(weights[0] + weights[1] + weights[2] - 1) <= GREY_AGREES && weights[2] > weights[0] && weights[1] > weights[0] && raised < plain && lowered > plain && raised > 0 && lowered <= 1, Measure.of("share drawn undialed", plain), Measure.of("dialed up", raised), Measure.of("dialed down", lowered), Measure.of("weight of red", weights[0]), Measure.of("green", weights[1]), Measure.of("blue", weights[2]));
}

void lightCavesRim(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    float open = world.game.world.loadRadius();
    landed!(cavesRim)(world);
    if (!world.isFailed) {
        float rim = world.game.world.loadRadius();
        world.enterRoute(CAVES_DEEP_STOP);
        float cave = world.game.world.loadRadius();
        world.claim(Topic.world, "Under the open sky at the rim of the caves world's sinkhole the world is loaded as far around the body as on the open ground at Worlds' start; down the route in the caves under it, it is loaded within the caves' own, smaller load radius.", rim == open && cave < open, Measure.of("load radius on the ground at Worlds' start", open), Measure.of("at the sinkhole's rim", rim), Measure.of("in the caves, at the route's stop", cast(uint) CAVES_DEEP_STOP), Measure.of("load radius there", cave));
    }
}

enum float WATER_BODY_MOST = 0.8f;
enum float WATER_BODY_LEAST = 1.0f / 3;

void lightWaterClear(ref Script world) {
    import core.stdc.math : logf, powf;
    import client.hosting : cellLengthOf;
    world.plane(degrees(0));
    Material water = world.game.materialNamed("base:water");
    const(float[3])[] blockTransmits = world.game.loaded.materials.blockTransmits.slice();
    const(float)[] refractions = world.game.loaded.materials.refractions.slice();
    float cell = cast(float) cellLengthOf(world.game.world.graph.layout);
    float body = world.game.character.height.value / cell;
    float[3] halves;
    float[3] keptOverBody;
    foreach (part; 0 .. 3) {
        float kept = blockTransmits[water.id][part];
        halves[part] = logf(0.5f) / logf(kept);
        keptOverBody[part] = powf(kept, body);
    }
    float refraction = refractions[water.id];
    float reflected = (refraction - 1) * (refraction - 1) / ((refraction + 1) * (refraction + 1));
    world.claim(Topic.world, "Water is murky and blue-green: across as much water as a body is tall every colour loses more than a fifth of its light and keeps more than a third, and half the red light is gone over a shorter path than half the green, and the green before the blue.", keptOverBody[0] > WATER_BODY_LEAST && keptOverBody[2] < WATER_BODY_MOST && keptOverBody[0] < WATER_BODY_MOST && keptOverBody[1] < WATER_BODY_MOST && keptOverBody[1] > WATER_BODY_LEAST && keptOverBody[2] > WATER_BODY_LEAST && halves[0] < halves[1] && halves[1] < halves[2], Measure.of("block length, units", cell), Measure.of("body height, blocks", body), Measure.of("blocks to half the red light", halves[0]), Measure.of("green", halves[1]), Measure.of("blue", halves[2]), Measure.of("red kept across a body's height", keptOverBody[0]), Measure.of("green", keptOverBody[1]), Measure.of("blue", keptOverBody[2]), Measure.of("share reflected looking straight at its surface", reflected));
}
