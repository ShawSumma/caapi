module plugins.game.storage;

import base.array : Array;
import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import base.splitmix : SplitMix;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND, MaterialSet, has, including, materialOfNode;
import common.node : ChunkSlot;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, SLOT_COUNT, Stack;
import plugins.crafting.items : Item, itemOfNode;
import plugins.game.around : BlockSpot;
import plugins.game.found : FOUND_CORNER_SHIFT;
import plugins.game.game : Game, System;
import plugins.game.hud : Box, DIM, GOLD, Hud, LINE_CAPACITY, Panel;
import plugins.game.input : CLOSE_LABEL;
import plugins.game.itemscreen : SORT_COLUMNS;
import plugins.game.save : Reader, Remap, Section, Writer;
import plugins.game.signalscreen : openSignals;
import plugins.game.slots : clickStack, moveStack, sortOf;
import plugins.game.ui : Click, Screen, UiAction, UiKind;
import plugins.game.widgets : HINT_ROWS, WIDE_COLUMNS, acrossHint, actOn, slotGrid, stackTooltip, titledIn, windowOf;

enum uint SIGNALS_COLUMNS = 9;
enum string CHESTS_SECTION = "game:chests";

struct Chest {
    BlockSpot at;
    Inventory held;
}

enum ulong CHEST_SALT = 0x43_4845_5354;

struct Find {
    Item item;
    uint count;
    float share = 0;
}

struct ChestFinds {
    Material chest;
    uint draws;
    Array!Find finds;
}

struct Storage {
    MaterialSet containers;
    Array!ChestFinds chestFinds;
}

bool isContainer(ref const Storage storage, Material material) {
    return storage.containers.has(material);
}

void buildStorage(ref ContentGraph graph, ref Storage made) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND) && graph.number(ContentRef(node, Holder.node), "container") != 0) {
            made.containers = made.containers.including(graph.materialOfNode(node));
            ChestFinds listed = ChestFinds(graph.materialOfNode(node), cast(uint) graph.number(ContentRef(node, Holder.node), "draws"));
            foreach (edge; graph.edgesFrom(node)) {
                if (graph.isEdgeKind(edge, "finds")) {
                    listed.finds.append(findOf(graph, graph.edges.ptr[edge].to));
                }
            }
            if (listed.draws > 0 && listed.finds.length > 0) {
                made.chestFinds.append(listed);
            } else {
                listed.finds.release();
            }
        }
    }
}

Find findOf(ref ContentGraph graph, uint node) {
    ContentRef at = ContentRef(node, Holder.node);
    Find made = Find(Item.init, cast(uint) graph.number(at, "count"), cast(float) graph.number(at, "share"));
    foreach (edge; graph.edgesFrom(node)) {
        if (graph.isEdgeKind(edge, "item")) {
            made.item = itemOfNode(graph, graph.edges.ptr[edge].to).value;
        }
    }
    return made;
}

Material blockAt(ref const Game game, BlockSpot spot) {
    uint slot = game.world.graph.slotOf(spot.chunk.node).value;
    return game.world.graph.chunks.at(ChunkSlot(slot, spot.chunk.corner)).voxels.at(spot.cell);
}

void stockFound(ref const Storage storage, ref Inventory held, BlockSpot spot, Material chest) {
    const(ChestFinds)[] chestFinds = storage.chestFinds.slice();
    size_t index = 0;
    while (index < chestFinds.length && chestFinds[index].chest != chest) {
        index += 1;
    }
    if (index < chestFinds.length) {
        const(ChestFinds)* listed = &chestFinds[index];
        float total = 0;
        foreach (ref find; listed.finds.slice()) {
            total += find.share;
        }
        ulong place = (cast(ulong) spot.chunk.corner << FOUND_CORNER_SHIFT) | spot.cell;
        SplitMix draw = SplitMix(spot.chunk.node.spice() ^ CHEST_SALT ^ ((place + 1) * FIBONACCI_MULTIPLIER));
        foreach (slot; 0 .. lowerOf(listed.draws, cast(uint) SLOT_COUNT)) {
            float left = draw.roll() * total;
            size_t picked = 0;
            while (picked + 1 < listed.finds.length && !(left < listed.finds.ptr[picked].share)) {
                left -= listed.finds.ptr[picked].share;
                picked += 1;
            }
            held.slots[slot] = Stack(listed.finds.ptr[picked].item, listed.finds.ptr[picked].count);
        }
    }
}

MaybeIndex!uint chestAt(ref const Game game, BlockSpot spot) {
    uint index = 0;
    while (index < game.chests.length && game.chests.ptr[index].at != spot) {
        index += 1;
    }
    if (index < game.chests.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

uint ensureChest(ref Game game, BlockSpot spot, Material material) {
    MaybeIndex!uint found = chestAt(game, spot);
    if (found.exists) {
        return found.value;
    } else {
        Chest made = Chest(spot);
        if (game.placingOf.find(spot) is null) {
            game.tables.storage.stockFound(made.held, spot, material);
        }
        game.chests.append(made);
        return cast(uint) game.chests.length - 1;
    }
}

void openChest(ref Game game) {
    BlockSpot spot = BlockSpot(game.machine, game.machineCell);
    ensureChest(game, spot, blockAt(game, spot));
    game.openAdded(&buildChest);
}

MaybeIndex!uint openedChest(ref const Game game) {
    if (game.screen == Screen.added && game.addedScreen is &buildChest) {
        return chestAt(game, BlockSpot(game.machine, game.machineCell));
    } else {
        return MaybeIndex!uint.init;
    }
}

void clickChestSlot(ref Game game, uint slot, Click click) {
    MaybeIndex!uint chest = openedChest(game);
    if (chest.exists && click == Click.quick) {
        moveStack(game.chests.ptr[chest.value].held.slots[slot], game.inventory, game.tables.worn());
    } else if (chest.exists) {
        game.clickStack(game.chests.ptr[chest.value].held.slots[slot], slot, click);
    }
}

void emptyChest(ref Game game, ref Inventory into, BlockSpot spot) {
    MaybeIndex!uint found = chestAt(game, spot);
    if (found.exists) {
        Chest kept = game.chests.ptr[found.value];
        game.chests.ptr[found.value] = game.chests.ptr[game.chests.length - 1];
        game.chests.length -= 1;
        foreach (ref stack; kept.held.slots) {
            if (!stack.isEmpty) {
                game.storeInto(into, stack);
            }
        }
    }
}

uint stacksIn(ref const Inventory held) {
    uint count = 0;
    foreach (ref stack; held.slots) {
        if (!stack.isEmpty) {
            count += 1;
        }
    }
    return count;
}

void openChestSignals(ref Game game, uint index) {
    openSignals(game);
}

void buildChest(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titledIn(hud, windowOf(hud, area, WIDE_COLUMNS), "Chest", CLOSE_LABEL, closing);
    MaybeIndex!uint found = openedChest(game);
    if (found.exists) {
        float pad = hud.padding();
        float row = hud.rowHeight();
        float wide = (content.w - 4 * pad) / 2;
        float cell = lowerOf(hud.hotbarSide(), wide / HOTBAR_SLOTS - pad);
        float signals = hud.columns(SIGNALS_COLUMNS);
        char[LINE_CAPACITY] hinted;
        Panel hint = Panel(content.x, content.y, row, content.w, HINT_ROWS);
        hud.row(hint, acrossHint(hud, hinted[]), DIM);
        Maybe!Stack hovered;
        float top = content.y + HINT_ROWS * row;
        float right = content.x + wide + 4 * pad;
        float sorting = hud.columns(SORT_COLUMNS);
        hud.clippedText(content.x, top, wide - signals - sorting - 2 * pad, "In the chest", GOLD);
        hud.button(Box(content.x + wide - signals - pad - sorting, top, sorting, row - hud.scale), "Sort", Maybe!UiAction.of(actOn(&sortOf, UiKind.chestSlot)));
        hud.button(Box(content.x + wide - signals, top, signals, row - hud.scale), "Signals", Maybe!UiAction.of(actOn(&openChestSignals, 0)));
        slotGrid(hud, game.chests.ptr[found.value].held, UiKind.chestSlot, content.x, top + row, cell, hovered);
        hud.clippedText(right, top, wide, "Your inventory", GOLD);
        slotGrid(hud, game.inventory, UiKind.slot, right, top + row, cell, hovered);
        if (hovered.exists && !hovered.value.isEmpty) {
            stackTooltip(hud, game, hovered.value);
        }
    }
}

void writeChests(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.chests.length;
    writer.put(count);
    foreach (ref chest; game.chests.slice()) {
        uint stacks = stacksIn(chest.held);
        writer.put(chest.at);
        writer.put(stacks);
        foreach (slot, ref stack; chest.held.slots) {
            if (!stack.isEmpty) {
                uint at = cast(uint) slot;
                writer.put(at);
                writer.put(stack);
            }
        }
    }
}

void readChests(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        Chest chest;
        uint stacks;
        whole = reader.take(chest.at) && reader.take(stacks) && stacks <= SLOT_COUNT;
        uint read = 0;
        while (whole && read < stacks) {
            uint at;
            Stack stack;
            whole = reader.take(at) && reader.take(stack) && at < SLOT_COUNT;
            if (whole) {
                chest.held.slots[at] = remap.stack(stack);
            }
            read += 1;
        }
        if (whole) {
            game.chests.append(chest);
        }
        taken += 1;
    }
}

void chestBroke(ref Game game, ref Inventory into, BlockSpot at, Material broken) {
    if (game.tables.storage.isContainer(broken)) {
        ensureChest(game, at, broken);
        emptyChest(game, into, at);
    }
}

immutable System CHESTS_SYSTEM = {broke: &chestBroke};
immutable Section CHESTS = Section(CHESTS_SECTION, &writeChests, &readChests);
