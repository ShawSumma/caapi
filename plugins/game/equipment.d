module plugins.game.equipment;

import base.array : Array;
import base.flags : Flags;
import base.maybe : MaybeIndex;
import common.material : MOST_MATERIALS;
import plugins.crafting.inventory : ALL_SLOTS, EQUIPMENT, Inventory, SLOT_COUNT, Wears;
import plugins.crafting.items : Item;
import plugins.game.facts : Facts;

enum Power : ubyte {
    kicks,
    glides,
}

struct Equipment {
    Array!Wears worn;
    Array!(Flags!Power) powers;
}

void buildEquipment(ref const Facts facts, ref Equipment made) {
    made.worn.resize(MOST_MATERIALS + facts.wares.length);
    made.powers.resize(MOST_MATERIALS + facts.wares.length);
    foreach (index, ref block; facts.blocks.slice()) {
        made.worn.ptr[index] = block.wears;
    }
    foreach (index, ref ware; facts.wares.slice()) {
        made.worn.ptr[MOST_MATERIALS + index] = ware.wears;
        made.powers.ptr[MOST_MATERIALS + index] = ware.powers;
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
