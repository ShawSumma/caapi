module plugins.game.landing;

import core.stdc.math : fabsf;
import base.array : Array;
import base.numbers : lowerOf;
import base.units : Time;
import common.character.controller : Footing, MovementMode;
import common.content.graph : ContentGraph;
import common.worldgen.gravity : Hold;
import common.worldgen.horospheres : ROOT, ensureHorospheresAt;
import geometry.lorentz : Point;
import client.sights : sightAt, sightCount;
import contract.sights : Sight, SightKind;
import contract.tags : KindTag;
import plugins.crafting.crafting : Insight, InsightRule, Product, Reward, Trigger, UPGRADE_KIND, nodeRef;
import plugins.crafting.inventory : Stack;
import plugins.game.bindings : Rules;
import plugins.game.crafts : grant;
import plugins.game.game : Game, System;
import plugins.game.notes : Note, NoteKind;
import plugins.game.save : Reader, Remap, Section, Writer;

enum string PLACES_SECTION = "game:places";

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
    const(InsightRule)[] insights = game.crafting.insights.slice();
    size_t index = 0;
    while (index < insights.length && !(insights[index].trigger == Trigger.landed && !game.noticed.has(cast(uint) index))) {
        index += 1;
    }
    return index < insights.length;
}

bool isStandingOut(ref const Game game) {
    return game.mode == MovementMode.walk && game.characterState.footing == Footing.grounded && game.characterState.hold == Hold.pulled;
}

uint placeCount(ref const Game game) {
    uint count = 0;
    foreach (index; 0 .. sightCount(game.world.graph)) {
        if (sightAt(game.world.graph, index).kind == SightKind.ground) {
            count += 1;
        }
    }
    return count;
}

bool isReached(ref const Game game, KindTag ground) {
    size_t index = 0;
    while (index < game.reached.length && KindTag.of(game.reached.ptr[index]) != ground) {
        index += 1;
    }
    return index < game.reached.length;
}

bool isPlaceLeft(ref const Game game) {
    return game.rules == Rules.survival && game.reached.length < placeCount(game);
}

void reachPlace(ref Game game, KindTag under) {
    foreach (index; 0 .. sightCount(game.world.graph)) {
        const(Sight)* sight = &sightAt(game.world.graph, index);
        if (sight.kind == SightKind.ground && sight.ground == under && under.exists && !isReached(game, under)) {
            game.reached.append(under.value);
            Note told = {kind: NoteKind.reached, label: sight.title};
            game.post(told);
        }
    }
}

void noticeStanding(ref Game game, Time) {
    if (isStandingOut(game) && (isLandfallLeft(game) || isPlaceLeft(game))) {
        KindTag under = nearestGroundTag(game);
        foreach (index, ref rule; game.crafting.insights.slice()) {
            if (rule.trigger == Trigger.landed && under == KindTag.of(rule.ground)) {
                game.learn(Insight(cast(ubyte) index));
            }
        }
        if (isPlaceLeft(game)) {
            reachPlace(game, under);
        }
    }
}

void writePlaces(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.reached.length;
    writer.put(count);
    writer.putAll(game.reached.slice());
}

void readPlaces(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        uint tag;
        whole = reader.take(tag);
        if (whole) {
            game.reached.append(tag);
        }
        taken += 1;
    }
}

immutable System LANDING_SYSTEM = {step: &noticeStanding};
immutable Section PLACES = Section(PLACES_SECTION, &writePlaces, &readPlaces);

struct Earning {
    uint done;
    uint needed;
}

void buildEarnings(ref ContentGraph graph, ref Array!uint enoughFor) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, UPGRADE_KIND)) {
            enoughFor.append(cast(uint) graph.number(nodeRef(node), "enough"));
        }
    }
}

uint enoughOf(ref const Game game, Reward reward) {
    final switch (reward.product) {
        case Product.item:
            return 0;
        case Product.upgrade:
            return game.tables.enoughFor.ptr[reward.upgrade.id];
    }
}

Earning earningOf(ref const Game game, Reward reward) {
    Earning earning;
    foreach (index, ref rule; game.crafting.insights.slice()) {
        if (rule.earns.exists && rule.earns.value == reward) {
            earning.needed += 1;
            if (game.noticed.has(cast(uint) index)) {
                earning.done += 1;
            }
        }
    }
    if (game.enoughOf(reward) > 0) {
        earning.needed = lowerOf(earning.needed, game.enoughOf(reward));
        earning.done = lowerOf(earning.done, earning.needed);
    }
    return earning;
}

bool isFirstEarning(ref const Game game, uint insight) {
    const(InsightRule)[] insights = game.crafting.insights.slice();
    Reward reward = insights[insight].earns.value;
    uint index = 0;
    while (index < insight && !(insights[index].earns.exists && insights[index].earns.value == reward)) {
        index += 1;
    }
    return index == insight;
}

void grantEarned(ref Game game, Reward reward) {
    Earning earning = earningOf(game, reward);
    if (earning.needed > 0 && earning.done == earning.needed) {
        game.grant(reward, Stack(reward.item, 1));
    }
}
