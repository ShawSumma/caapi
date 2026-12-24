module plugins.game.mining;

import base.array : Array;
import base.numbers : higherOf;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND, MaterialSet, including;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import plugins.crafting.inventory : Inventory, SLOT_COUNT, Stack;
import plugins.crafting.items : Item, ItemKind, WARE_KIND, wareItem;

struct MiningRules {
    Array!float breakSeconds;
    Array!uint miningTiers;
    Array!(const(char)[]) materialTitles;
    Array!uint toolTiers;
    MaterialSet unbreakable;
}

void buildMining(ref ContentGraph graph, ref MiningRules made) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        ContentRef at = ContentRef(node, Holder.node);
        if (graph.isKind(node, MATERIAL_KIND)) {
            if (graph.number(at, "unbreakable") > 0) {
                made.unbreakable = made.unbreakable.including(Material(cast(ubyte) made.breakSeconds.length));
            }
            made.breakSeconds.append(cast(float) graph.number(at, "break-seconds"));
            made.miningTiers.append(cast(uint) graph.number(at, "mining-tier"));
            made.materialTitles.append(graph.textAt(at, "title"));
        } else if (graph.isKind(node, WARE_KIND)) {
            made.toolTiers.append(cast(uint) graph.number(at, "mining-tier"));
        }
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
