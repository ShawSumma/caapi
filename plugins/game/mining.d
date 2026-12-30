module plugins.game.mining;

import base.array : Array;
import base.numbers : higherOf;
import common.material : Material, MaterialSet, including;
import plugins.crafting.inventory : Inventory, SLOT_COUNT, Stack;
import plugins.crafting.items : Item, ItemKind, wareItem;
import plugins.game.facts : Fact, Facts;

struct MiningRules {
    Array!float breakSeconds;
    Array!uint miningTiers;
    Array!uint toolTiers;
    MaterialSet unbreakable;
}

void buildMining(ref const Facts facts, ref MiningRules made) {
    foreach (index, ref block; facts.blocks.slice()) {
        if (block.facts.has(Fact.unbreakable)) {
            made.unbreakable = made.unbreakable.including(Material(cast(ubyte) index));
        }
        made.breakSeconds.append(block.breakSeconds);
        made.miningTiers.append(block.tier);
    }
    foreach (ref ware; facts.wares.slice()) {
        made.toolTiers.append(ware.tier);
    }
}

uint requiredTierOf(ref const MiningRules mining, Material material) {
    return mining.miningTiers.ptr[material.id];
}

uint highestMiningTier(ref const MiningRules mining) {
    uint highest = 0;
    foreach (tier; mining.toolTiers.slice()) {
        highest = higherOf(highest, tier);
    }
    return highest;
}

uint tierOf(ref const MiningRules mining, Item item) {
    if (item.kind == ItemKind.ware) {
        return mining.toolTiers.ptr[item.ware];
    } else {
        return 0;
    }
}

Item toolInUse(ref const MiningRules mining, ref const Inventory inventory) {
    Item best = inventory.held();
    foreach (ref stack; inventory.slots[SLOT_COUNT .. $]) {
        if (!stack.isEmpty && mining.tierOf(stack.item) > mining.tierOf(best)) {
            best = stack.item;
        }
    }
    return best;
}

Stack takeUp(ref const MiningRules mining, ref Inventory into, ref Stack stack) {
    Stack worse;
    foreach (ref worn; into.slots[SLOT_COUNT .. $]) {
        if (!stack.isEmpty && mining.tierOf(worn.item) > 0 && mining.tierOf(stack.item) > mining.tierOf(worn.item)) {
            worse = worn;
            worn = stack.draw(1);
        }
    }
    return worse;
}

uint tierInUse(ref const MiningRules mining, ref const Inventory inventory) {
    return mining.tierOf(mining.toolInUse(inventory));
}

Item toolFor(ref const MiningRules mining, uint tier) {
    uint index = 0;
    while (index < mining.toolTiers.length && mining.toolTiers.ptr[index] != tier) {
        index += 1;
    }
    if (tier > 0 && index < mining.toolTiers.length) {
        return wareItem(index);
    } else {
        return Item.init;
    }
}
