module plugins.game.facts;

import base.array : Array;
import base.flags : Flags;
import common.finish : UNDYED;
import common.material : Material;
import plugins.crafting.inventory : Wears;
import plugins.crafting.items : Item, ItemKind, itemOf;
import plugins.game.equipment : Power;
import plugins.game.icons : Icon;
import plugins.game.pipes : Conveys;
import plugins.game.signals : SignalPart;
import plugins.game.storage : Find;
import plugins.game.tags : Laying;

enum float USUAL_BREAK_SECONDS = 1.5f;
enum float USUAL_CARRY_SECONDS = 0.2f;
enum int SHOWS_NOTHING = -1;

enum Fact : ubyte {
    unbreakable,
    turnsTogether,
    burns,
    container,
    chips,
    snips,
    weighs,
    shields,
}

struct ProgramLine {
    string send;
    string worth;
    string when;
}

struct BlockFacts {
    string about;
    Icon icon;
    Flags!Fact facts;
    float breakSeconds = USUAL_BREAK_SECONDS;
    uint tier;
    Material turns;
    Material rests;
    Material lights;
    float conditions = 1;
    float vents = 0;
    SignalPart signal;
    float carrySeconds = USUAL_CARRY_SECONDS;
    int shows = SHOWS_NOTHING;
    Conveys conveys;
    Laying laying;
    float carSpeed = 0;
    Material rail;
    float turnSeconds = 0;
    float deflects = 0;
    Wears wears;
    const(ProgramLine)[] program;
    uint draws;
    const(Find)[] finds;
}

struct WareFacts {
    string about;
    Icon icon;
    uint tier;
    Wears wears;
    Flags!Power powers;
    ubyte dye = UNDYED;
    float baseline = 0;
    Filling filling;
}

enum Filling : ubyte {
    unneeded,
    needed,
}

struct Facts {
    Array!BlockFacts blocks;
    Array!WareFacts wares;
    Array!(Array!Find) pool;

    ref BlockFacts of(Material material) return {
        while (blocks.length <= material.id) {
            blocks.append(BlockFacts.init);
        }
        return blocks.ptr[material.id];
    }

    ref WareFacts of(Item item) return {
        while (wares.length <= item.ware) {
            wares.append(WareFacts.init);
        }
        return wares.ptr[item.ware];
    }

    void each(alias change)(const(Material)[] materials...) {
        foreach (material; materials) {
            change(of(material));
        }
    }

    void stocks(Material chest, uint draws, const(Find)[] finds...) {
        Array!Find kept;
        kept.appendAll(finds);
        pool.append(kept);
        of(chest).draws = draws;
        of(chest).finds = kept.slice();
    }

    void cover(uint materials, uint wareCount) {
        while (blocks.length < materials) {
            blocks.append(BlockFacts.init);
        }
        while (wares.length < wareCount) {
            wares.append(WareFacts.init);
        }
    }

    void release() {
        blocks.release();
        wares.release();
        foreach (ref kept; pool.slice()) {
            kept.release();
        }
        pool.release();
    }
}
