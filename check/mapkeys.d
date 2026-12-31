module check.mapkeys;

import check.script : Script;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import plugins.controls.bindings : ACTIONS, Action;
import plugins.controls.clicks : HudClick, Pressed, clickHud;
import plugins.controls.input : Controls;
import plugins.controls.keys : KeyStroke;
import plugins.map.areas : Place;
import plugins.map.mapgraph : MapGraph, graphOf;
import plugins.screens.hud : Box, Hud;
import plugins.screens.ui : Act, Click, UiKind;

Place chosenPlace(ref Script world) {
    MapGraph graph = graphOf(world.game);
    Place chosen = graph.chosen.value;
    graph.release();
    return chosen;
}

void pressKey(ref Script world, ref Controls controls, string name) {
    controls.keyDown(world.game, name, KeyStroke.first);
    controls.keyUp(world.game, name);
}

void clickAt(ref Script world, ref Hud hud, ref Controls controls, Box box) {
    hud.pointAt(box.x + box.w / 2, box.y + box.h / 2);
    clickHud(world.game, hud, controls, HudClick(Pressed.button, Click.primary));
}

Maybe!Box spotActing(ref const Hud hud, Act act, uint index) {
    Maybe!Box found;
    foreach (ref spot; hud.hotspots.slice()) {
        if (spot.action.kind == UiKind.act && spot.action.act is act && spot.action.index == index) {
            found = Maybe!Box.of(spot.box);
        }
    }
    return found;
}

immutable Action[4] CHOICE_ACTIONS = [Action.forward, Action.back, Action.left, Action.right];

struct KeyStep {
    Place place;
    uint parent;
    Action action;
}

bool isStepped(const(KeyStep)[] steps, Place place) {
    size_t index = 0;
    while (index < steps.length && steps[index].place != place) {
        index += 1;
    }
    return index < steps.length;
}

MaybeIndex!uint keySteps(ref Script world, ref Controls controls, Maybe!Place goal, ref Array!KeyStep steps) {
    Place start = chosenPlace(world);
    steps.append(KeyStep(start, 0, Action.forward));
    uint next = 0;
    while (next < steps.length && !(goal.exists && steps.ptr[next].place == goal.value)) {
        foreach (action; CHOICE_ACTIONS) {
            world.game.areas.chosen = Maybe!Place.of(steps.ptr[next].place);
            pressKey(world, controls, ACTIONS[action].key);
            Place reached = chosenPlace(world);
            if (!isStepped(steps.slice(), reached)) {
                steps.append(KeyStep(reached, next, action));
            }
        }
        next += 1;
    }
    world.game.areas.chosen = Maybe!Place.of(start);
    return MaybeIndex!uint.within(next, steps.length);
}

size_t reachedByKeys(ref Script world, ref Controls controls) {
    Array!KeyStep steps;
    keySteps(world, controls, Maybe!Place.init, steps);
    size_t reached = steps.length;
    steps.release();
    return reached;
}

uint keysTo(ref Script world, ref Controls controls, Place goal) {
    Array!KeyStep steps;
    MaybeIndex!uint found = keySteps(world, controls, Maybe!Place.of(goal), steps);
    Array!Action presses;
    if (found.exists) {
        uint at = found.value;
        while (at != 0) {
            presses.append(steps.ptr[at].action);
            at = steps.ptr[at].parent;
        }
    }
    size_t index = presses.length;
    while (index > 0) {
        index -= 1;
        pressKey(world, controls, ACTIONS[presses.ptr[index]].key);
    }
    uint pressed = cast(uint) presses.length;
    steps.release();
    presses.release();
    return pressed;
}
