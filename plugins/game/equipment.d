module plugins.game.equipment;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.names : enumNamed;
import common.content.graph : ContentGraph;
import contract.content : ContentRef, Holder;
import contract.flags : Flags;
import plugins.crafting.inventory : ALL_SLOTS, EQUIPMENT, Inventory, SLOT_COUNT, Wears;
import plugins.crafting.items : Item, itemOfNode;

enum Power : ubyte {
    kicks,
    glides,
}

struct Equipment {
    Array!Wears worn;
    Array!(Flags!Power) powers;
}

void buildEquipment(ref ContentGraph graph, ref Equipment made) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        Maybe!Item item = itemOfNode(graph, node);
        if (item.exists) {
            while (made.worn.length <= item.value.id) {
                made.worn.append(Wears.nothing);
                made.powers.append(Flags!Power.init);
            }
            ContentRef at = ContentRef(node, Holder.node);
            Maybe!Wears worn = enumNamed!Wears(graph.textAt(at, "equips"));
            if (worn.exists) {
                made.worn.ptr[item.value.id] = worn.value;
            }
            if (graph.numberOr(at, "kicks", 0) != 0) {
                made.powers.ptr[item.value.id].set(Power.kicks);
            }
            if (graph.numberOr(at, "glides", 0) != 0) {
                made.powers.ptr[item.value.id].set(Power.glides);
            }
        }
    }
}

MaybeIndex!uint slotGiving(ref const Equipment equipment, ref const Inventory carrying, Power power) {
    const(Flags!Power)[] powers = equipment.powers.slice();
    uint slot = SLOT_COUNT;
    while (slot < ALL_SLOTS && (carrying.slots[slot].isEmpty || !powers[carrying.slots[slot].item.id].has(power))) {
        slot += 1;
    }
    if (slot < ALL_SLOTS) {
        return MaybeIndex!uint.of(slot);
    } else {
        return MaybeIndex!uint.init;
    }
}

bool hasPower(ref const Equipment equipment, ref const Inventory carrying, Power power) {
    return equipment.slotGiving(carrying, power).exists;
}

string slotTitle(uint slot) {
    final switch (EQUIPMENT[slot - SLOT_COUNT]) {
        case Wears.nothing:
            return "";
        case Wears.tool:
            return "Tool slot, for a pickaxe";
        case Wears.frame:
            return "Frame slot, for gear that moves you";
        case Wears.instrument:
            return "Instrument slot";
    }
}
