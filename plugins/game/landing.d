module plugins.game.landing;

import core.stdc.math : fabsf;
import common.character.controller : Footing, MovementMode;
import common.worldgen.horospheres : Hold, ROOT, ensureHorospheresAt;
import geometry.lorentz : Point;
import plugins.api.api : KindTag;
import plugins.crafting.crafting : Insight, Trigger, Upgrade, insights, upgrades;
import plugins.game.game : Game, Note, NoteKind, extensions;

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

Earning earningOf(ref const Game game, Upgrade upgrade) {
    Earning earning;
    foreach (index, ref rule; insights()) {
        if (rule.earns.exists && rule.earns.value == upgrade) {
            earning.needed += 1;
            if (game.noticed.has(cast(uint) index)) {
                earning.done += 1;
            }
        }
    }
    return earning;
}

void grantEarned(ref Game game, Upgrade upgrade) {
    Earning earning = earningOf(game, upgrade);
    if (earning.needed > 0 && earning.done == earning.needed && !game.owned.has(upgrade.id)) {
        game.owned.set(upgrade.id);
        foreach (ref extension; extensions.slice()) {
            extension.upgraded(game);
        }
        Note made = {kind: NoteKind.upgraded, label: upgrades()[upgrade.id].title};
        game.post(made);
    }
}
