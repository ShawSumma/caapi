module plugins.controls.clicks;

import base.maybe : Maybe;
import plugins.controls.bindings : Bindings, Bound;
import plugins.controls.input : Controls;
import plugins.controls.keys : Key;
import plugins.crafting.dropping : dropCarried;
import plugins.crafting.inventory : Cycle;
import plugins.crafting.slots : dragOver, isSlotKind, sortUnder;
import plugins.screens.hud : Dragging, Hud;
import plugins.screens.ui : Click, UiAction, UiKind;
import plugins.session.game : Game;

enum uint MIDDLE_BUTTON = 2;
enum uint RIGHT_BUTTON = 3;
enum uint WHEEL_BACK_BUTTON = 4;
enum uint WHEEL_AHEAD_BUTTON = 5;

enum Pressed : ubyte {
    button,
    wheelBack,
    wheelAhead,
    middle,
}

struct HudClick {
    Pressed pressed;
    Click click;
}

HudClick hudClickOf(uint button, ref const Controls controls) {
    Pressed pressed = Pressed.button;
    if (button == WHEEL_BACK_BUTTON) {
        pressed = Pressed.wheelBack;
    } else if (button == WHEEL_AHEAD_BUTTON) {
        pressed = Pressed.wheelAhead;
    } else if (button == MIDDLE_BUTTON) {
        pressed = Pressed.middle;
    }
    Click click = Click.primary;
    if (button == RIGHT_BUTTON) {
        click = Click.secondary;
    } else if (controls.held.has(Key.sink)) {
        click = Click.quick;
    }
    return HudClick(pressed, click);
}

Maybe!UiAction clickHud(ref Game game, ref Hud hud, ref Controls controls, HudClick clicked) {
    final switch (clicked.pressed) {
        case Pressed.wheelBack:
            hud.wheel(game, Cycle.back);
            return Maybe!UiAction.init;
        case Pressed.wheelAhead:
            hud.wheel(game, Cycle.ahead);
            return Maybe!UiAction.init;
        case Pressed.middle:
            sortUnder(game, hud.actionAt());
            return Maybe!UiAction.init;
        case Pressed.button:
            return clickButton(game, hud, controls, clicked.click);
    }
}

Maybe!UiAction clickButton(ref Game game, ref Hud hud, ref Controls controls, Click click) {
    Maybe!UiAction action = hud.actionAt();
    if (!action.exists) {
        hud.grab();
        if (!game.carried.isEmpty && !hud.isOverWindow()) {
            dropCarried(game);
        }
        return action;
    } else if (action.value.kind == UiKind.rebind) {
        controls.awaiting = Maybe!Bound.of(Bound(cast(ubyte) action.value.index));
        return Maybe!UiAction.init;
    } else if (action.value.kind == UiKind.resetBindings) {
        controls.bindings = Bindings.defaults(game.linkage.extras);
        return action;
    } else if (action.value.kind == UiKind.continueSave || action.value.kind == UiKind.startWorld || action.value.kind == UiKind.deleteSave || action.value.kind == UiKind.setting) {
        return action;
    } else {
        if (isSlotKind(action.value.kind)) {
            hud.dragging = Maybe!Dragging.of(Dragging(action.value, click));
        }
        game.apply(action.value, click);
        return Maybe!UiAction.init;
    }
}

void pointHud(ref Game game, ref Hud hud, float x, float y) {
    hud.pointAt(x, y);
    Maybe!UiAction under = hud.actionAt();
    if (hud.dragging.exists && under.exists && isSlotKind(under.value.kind) && under.value != hud.dragging.value.last) {
        hud.dragging.value.last = under.value;
        dragOver(game, under.value, hud.dragging.value.click);
    }
}
