module plugins.crafting.equipment;

import base.flags : Flags;
import base.maybe : MaybeIndex;
import plugins.crafting.facts : Facts;
import plugins.crafting.inventory : ALL_SLOTS, EQUIPMENT, Inventory, SLOT_COUNT, Wears;
import plugins.crafting.items : Item, PerItem;

enum Power : ubyte {
    kicks,
    glides,
}

struct Equipment {
    PerItem!Wears worn;
    PerItem!(Flags!Power) powers;
}

void buildEquipment(ref const Facts facts, ref Equipment made) {
    foreach (ref block; facts.blocks.slice()) {
        made.worn.blocks.append(block.wears);
        made.powers.blocks.append(Flags!Power.init);
    }
    foreach (ref ware; facts.wares.slice()) {
        made.worn.wares.append(ware.wears);
        made.powers.wares.append(ware.powers);
    }
}

MaybeIndex!uint slotGiving(ref const Equipment equipment, ref const Inventory carrying, Power power) {
    uint slot = SLOT_COUNT;
    while (slot < ALL_SLOTS && (carrying.slots[slot].isEmpty || !equipment.powers.at(carrying.slots[slot].item).has(power))) {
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
