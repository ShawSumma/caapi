module plugins.crafting.items;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import common.content.graph : ContentGraph;
import common.material : ByteColor, MATERIAL_KIND, Materials, materialCount;
import contract.material : MOST_MATERIALS, Material;

enum string WARE_KIND = "ware";

struct WareInfo {
    const(char)[] name;
    ByteColor color;
}

enum ItemKind : ubyte {
    nothing,
    block,
    ware,
}

struct Item {
    ushort id;

    ItemKind kind() const {
        if (id == 0) {
            return ItemKind.nothing;
        } else if (id < MOST_MATERIALS) {
            return ItemKind.block;
        } else {
            return ItemKind.ware;
        }
    }

    Material block() const {
        assert(kind == ItemKind.block);
        return Material(cast(ubyte) id);
    }

    uint ware() const {
        assert(kind == ItemKind.ware);
        return id - MOST_MATERIALS;
    }
}

struct Items {
    Array!WareInfo wares;
    const(Materials)* materials;
    const(ContentGraph)* graph;
}

Item itemOf(Material material) {
    return Item(material.id);
}

Item wareItem(uint ware) {
    return Item(cast(ushort)(MOST_MATERIALS + ware));
}

Item itemAt(ref const Items items, uint index) {
    uint blocks = (*items.materials).materialCount();
    if (index < blocks) {
        return Item(cast(ushort) index);
    } else {
        return wareItem(index - blocks);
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

const(char)[] contentNameOf(ref const Items items, Item item) {
    final switch (item.kind) {
        case ItemKind.nothing:
            return null;
        case ItemKind.block:
            return items.materials.names.ptr[item.block.id];
        case ItemKind.ware:
            return items.wares.ptr[item.ware].name;
    }
}

Maybe!Item itemNamed(ref const Items items, const(char)[] name) {
    MaybeIndex!uint node = items.graph.nodeNamed(name);
    if (!node.exists) {
        return Maybe!Item.init;
    } else {
        return itemOfNode(*items.graph, node.value);
    }
}

Maybe!Item itemOfNode(ref const ContentGraph graph, uint node) {
    if (graph.isKind(node, MATERIAL_KIND)) {
        return Maybe!Item.of(Item(cast(ushort) graph.ordinalOf(node)));
    } else if (graph.isKind(node, WARE_KIND)) {
        return Maybe!Item.of(wareItem(graph.ordinalOf(node)));
    } else {
        return Maybe!Item.init;
    }
}
