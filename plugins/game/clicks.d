module plugins.game.clicks;

import base.maybe : Maybe;
import plugins.crafting.inventory : Cycle;
import plugins.game.bindings : Bindings, Bound;
import plugins.game.dropping : dropCarried;
import plugins.game.game : Game;
import plugins.game.hud : Hud;
import plugins.game.input : Controls;
import plugins.game.keys : Key;
import plugins.game.ui : Click, UiAction, UiKind;

enum uint RIGHT_BUTTON = 3;
enum uint WHEEL_BACK_BUTTON = 4;
enum uint WHEEL_AHEAD_BUTTON = 5;

enum Pressed : ubyte {
    button,
    wheelBack,
    wheelAhead,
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
    }
    Click click = Click.primary;
    if (button == RIGHT_BUTTON) {
        click = Click.secondary;
    } else if (controls.held.has(Key.down)) {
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
        game.apply(action.value, click);
        return Maybe!UiAction.init;
    }
}
