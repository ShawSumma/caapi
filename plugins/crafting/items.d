module plugins.crafting.items;

import base.array : Array;
import common.material : ByteColor, MATERIAL_NUMBERS, Material, Materials, materialAt, materialCount;

struct WareInfo {
    string title;
    ByteColor color;
}

enum ItemKind : ubyte {
    nothing,
    block,
    ware,
}

struct Item {
    uint id;

    ItemKind kind() const {
        if (id == 0) {
            return ItemKind.nothing;
        } else if (id < MATERIAL_NUMBERS) {
            return ItemKind.block;
        } else {
            return ItemKind.ware;
        }
    }

    Material block() const {
        assert(kind == ItemKind.block);
        return materialAt(id);
    }

    uint ware() const {
        assert(kind == ItemKind.ware);
        return id - MATERIAL_NUMBERS;
    }
}

struct Items {
    Array!WareInfo wares;
    const(Materials)* materials;

    Item add(string title, ByteColor color) {
        wares.append(WareInfo(title, color));
        return wareItem(cast(uint) wares.length - 1);
    }
}

Item itemOf(Material material) {
    return Item(material.id);
}

Item wareItem(uint ware) {
    return Item(MATERIAL_NUMBERS + ware);
}

Item itemAt(ref const Items items, uint index) {
    uint blocks = (*items.materials).materialCount();
    if (index < blocks) {
        return Item(index);
    } else {
        return wareItem(index - blocks);
    }
}

struct PerItem(T) {
    Array!T blocks;
    Array!T wares;

    T at(Item item) const {
        final switch (item.kind) {
            case ItemKind.nothing:
                return T.init;
            case ItemKind.block:
                return blocks.ptr[item.block.id];
            case ItemKind.ware:
                return wares.ptr[item.ware];
        }
    }

    void release() {
        blocks.release();
        wares.release();
    }
}

uint itemCount(ref const Items items) {
    return (*items.materials).materialCount() + cast(uint) items.wares.length;
}

ByteColor colorOf(ref const Items items, Item item) {
    final switch (item.kind) {
        case ItemKind.nothing:
            return ByteColor(0, 0, 0);
        case ItemKind.block:
            return items.materials.colors.ptr[item.block.id];
        case ItemKind.ware:
            return items.wares.ptr[item.ware].color;
    }
}

Material placedBlock(Item item) {
    if (item.kind == ItemKind.block) {
        return item.block;
    } else {
        return Material.none;
    }
}

string titleOf(ref const Items items, Item item) {
    final switch (item.kind) {
        case ItemKind.nothing:
            return "nothing";
        case ItemKind.block:
            return items.materials.titles.ptr[item.block.id];
        case ItemKind.ware:
            return items.wares.ptr[item.ware].title;
    }
}
