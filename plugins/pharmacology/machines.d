module plugins.pharmacology.machines;

import base.array : Array;
import common.material : Material;
import plugins.crafting.inventory : Inventory;
import plugins.crafting.items : Item;

struct Machines {
    Material collectorBlock;
    Material benchBlock;
    Material catalogBlock;
    Material tapBlock;
    Item mutagenItem;
    Item doseItem;
    Item extractItem;
    Array!Item assayItems;
}

bool grantsAssay(ref const Machines machines, ref const Inventory worn) {
    const(Item)[] assayItems = machines.assayItems.slice();
    size_t index = 0;
    while (index < assayItems.length && !worn.isWearing(assayItems[index])) {
        index += 1;
    }
    return index < assayItems.length;
}
