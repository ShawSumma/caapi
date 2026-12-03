module plugins.game.landing;

import core.stdc.math : fabsf;
import common.character.controller : Footing, MovementMode;
import common.worldgen.horospheres : Hold, ROOT, ensureHorospheresAt;
import geometry.lorentz : Point;
import plugins.api.api : KindTag;
import plugins.crafting.crafting : Insight, Reward, Trigger, insights;
import plugins.game.game : Game;

KindTag nearestGroundTag(ref Game game) {
    uint slot = game.world.graph.slotOf(game.characterState.position.node).value;
    Point!float body = game.characterState.position.local * Point!float.origin();
    float nearest = fabsf(game.world.graph.view.ensureState(slot).surface.distanceTo(body));
    KindTag tag = game.world.graph.horospheres.tagOf(ROOT);
    foreach (near; game.world.graph.view.ensureHorospheresAt(slot)) {
        float distance = fabsf(near.plane.distanceTo(body));
        if (!game.world.graph.horospheres.isUpright(near.horosphere) && distance < nearest) {
            nearest = distance;
            tag = game.world.graph.horospheres.tagOf(near.horosphere);
        }
    }
    return tag;
}

bool isLandfallLeft(ref const Game game) {
    size_t index = 0;
    while (index < insights().length && !(insights()[index].trigger == Trigger.landed && !game.noticed.has(cast(uint) index))) {
        index += 1;
    }
    return index < insights().length;
}

bool isStandingOut(ref const Game game) {
    return game.mode == MovementMode.walk && game.characterState.footing == Footing.grounded && game.characterState.hold == Hold.pulled;
}

void noticeLanding(ref Game game) {
    if (isStandingOut(game) && isLandfallLeft(game)) {
        KindTag under = nearestGroundTag(game);
        foreach (index, ref rule; insights()) {
            if (rule.trigger == Trigger.landed && under == KindTag.of(rule.ground)) {
                game.learn(Insight(cast(ubyte) index));
            }
        }
    }
}

struct Earning {
    uint done;
    uint needed;
}

Earning earningOf(ref const Game game, Reward reward) {
    Earning earning;
    foreach (index, ref rule; insights()) {
        if (rule.earns.exists && rule.earns.value == reward) {
            earning.needed += 1;
            if (game.noticed.has(cast(uint) index)) {
                earning.done += 1;
            }
        }
    }
    return earning;
}

bool isFirstEarning(uint insight) {
    Reward reward = insights()[insight].earns.value;
    uint index = 0;
    while (index < insight && !(insights()[index].earns.exists && insights()[index].earns.value == reward)) {
        index += 1;
    }
    return index == insight;
}

void grantEarned(ref Game game, Reward reward) {
    Earning earning = earningOf(game, reward);
    if (earning.needed > 0 && earning.done == earning.needed) {
        game.grant(reward, 1);
    }
}
