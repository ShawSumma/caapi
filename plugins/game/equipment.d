module plugins.game.equipment;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.names : enumNamed;
import common.content.graph : ContentGraph;
import plugins.api.content : ContentRef, Holder;
import plugins.api.flags : Flags;
import plugins.crafting.inventory : ALL_SLOTS, EQUIPMENT, Inventory, SLOT_COUNT, Wears, wornAs;
import plugins.crafting.items : Item, itemOfNode;

enum Power : ubyte {
    kicks,
    glides,
}

__gshared Array!(Flags!Power) powers;

void buildEquipment(ref ContentGraph graph) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        Maybe!Item item = itemOfNode(node);
        if (item.exists) {
            while (wornAs.length <= item.value.id) {
                wornAs.append(Wears.nothing);
                powers.append(Flags!Power.init);
            }
            ContentRef at = ContentRef(node, Holder.node);
            Maybe!Wears worn = enumNamed!Wears(graph.textAt(at, "equips"));
            if (worn.exists) {
                wornAs.ptr[item.value.id] = worn.value;
            }
            if (graph.numberOr(at, "kicks", 0) != 0) {
                powers.ptr[item.value.id].set(Power.kicks);
            }
            if (graph.numberOr(at, "glides", 0) != 0) {
                powers.ptr[item.value.id].set(Power.glides);
            }
        }
    }
}

MaybeIndex!uint slotGiving(ref const Inventory carrying, Power power) {
    uint slot = SLOT_COUNT;
    while (slot < ALL_SLOTS && (carrying.slots[slot].isEmpty || !powers.ptr[carrying.slots[slot].item.id].has(power))) {
        slot += 1;
    }
    if (slot < ALL_SLOTS) {
        return MaybeIndex!uint.of(slot);
    } else {
        return MaybeIndex!uint.init;
    }
}

bool hasPower(ref const Inventory carrying, Power power) {
    return slotGiving(carrying, power).exists;
}

string slotTitle(uint slot) {
    final switch (EQUIPMENT[slot - SLOT_COUNT]) {
        case Wears.nothing:
            return "";
        case Wears.tool:
            return "tool";
        case Wears.frame:
            return "frame";
        case Wears.instrument:
            return "instrument";
    }
}
