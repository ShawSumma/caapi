module plugins.game.storage;

import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND, MaterialSet, has, including, materialOfNode;
import plugins.api.api : Material;
import plugins.api.content : ContentRef, Holder;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, SLOT_COUNT, Stack;
import plugins.game.around : BlockSpot;
import plugins.game.game : Click, Game, Screen, UiAction, UiKind;
import plugins.game.hud : Box, DIM, GOLD, Hud;
import plugins.game.save : Reader, Remap, Section, Writer;
import plugins.game.screens : actOn, slotGrid, stackTooltip, titled;
import plugins.game.signals : openSignals;

enum uint CIRCUIT_COLUMNS = 9;
enum string CHESTS_SECTION = "game:chests";

struct Chest {
    BlockSpot at;
    Inventory held;
}

__gshared MaterialSet containers;
__gshared uint chestScreen;

bool isContainer(Material material) {
    return containers.has(material);
}

void buildStorage(ref ContentGraph graph) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND) && graph.number(ContentRef(node, Holder.node), "container") != 0) {
            containers = containers.including(graph.materialOfNode(node));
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

void openChest(ref Game game) {
    BlockSpot spot = BlockSpot(game.machine, game.machineCell);
    if (!chestAt(game, spot).exists) {
        game.chests.append(Chest(spot));
    }
    game.openMachine(chestScreen);
}

MaybeIndex!uint openedChest(ref const Game game) {
    if (game.screen == Screen.machine && game.machineScreen == chestScreen) {
        return chestAt(game, BlockSpot(game.machine, game.machineCell));
    } else {
        return MaybeIndex!uint.init;
    }
}

void clickChestSlot(ref Game game, uint slot, Click click) {
    MaybeIndex!uint chest = openedChest(game);
    if (chest.exists && click == Click.quick) {
        game.moveStack(game.chests.ptr[chest.value].held.slots[slot], game.inventory);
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

void openCircuit(ref Game game, uint index) {
    openSignals(game);
}

void buildChest(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "chest", "close", closing);
    MaybeIndex!uint found = openedChest(game);
    if (found.exists) {
        float pad = hud.padding();
        float row = hud.rowHeight();
        float wide = (content.w - 4 * pad) / 2;
        float cell = lowerOf(hud.hotbarSide(), wide / HOTBAR_SLOTS - pad);
        float circuit = hud.columns(CIRCUIT_COLUMNS);
        hud.clippedText(content.x, content.y, content.w, "click moves stacks as in your inventory; crouch click sends a stack across", DIM);
        Maybe!Stack hovered;
        float top = content.y + 2 * row;
        float right = content.x + wide + 4 * pad;
        hud.clippedText(content.x, top, wide - circuit - pad, "in the chest", GOLD);
        hud.button(Box(content.x + wide - circuit, top, circuit, row - hud.scale), "circuit", Maybe!UiAction.of(actOn(&openCircuit, 0)));
        slotGrid(hud, game.chests.ptr[found.value].held, UiKind.chestSlot, content.x, top + row, cell, hovered);
        hud.clippedText(right, top, wide, "what you have", GOLD);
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

immutable Section CHESTS = Section(CHESTS_SECTION, &writeChests, &readChests);
