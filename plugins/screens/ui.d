module plugins.screens.ui;

import plugins.crafting.crafts : MOST_CRAFTS_AT_ONCE;
import plugins.session.game : Game;

enum uint FEW_CRAFTS = 3;

enum Screen : ubyte {
    none,
    inventory,
    added,
    catalog,
    station,
    journal,
    menu,
    controls,
    newWorld,
    cheats,
    map,
    clones,
    clone,
    senses,
    settings,
    guide,
}

enum DialTurn : ubyte {
    down,
    up,
}

enum Click : ubyte {
    primary,
    secondary,
    quick,
}

uint craftsFor(Click click) {
    final switch (click) {
        case Click.primary:
            return 1;
        case Click.secondary:
            return FEW_CRAFTS;
        case Click.quick:
            return MOST_CRAFTS_AT_ONCE;
    }
}

enum UiKind : ubyte {
    slot,
    craft,
    cancelCraft,
    close,
    rebind,
    resetBindings,
    takeItem,
    open,
    pickSave,
    continueSave,
    askDelete,
    deleteSave,
    pickWorld,
    pickScene,
    pickChoice,
    pickRules,
    pickStart,
    startWorld,
    act,
    cloneSlot,
    chestSlot,
    setting,
    trashSlot,
}

alias Act = void function(ref Game game, uint index);

struct UiAction {
    uint index;
    UiKind kind;
    Act act;
}
