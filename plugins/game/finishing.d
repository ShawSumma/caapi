module plugins.game.finishing;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.stdio : printed;
import common.content.graph : ContentGraph, targetOf;
import common.finish : Finish, UNDYED, USUAL_MAKE;
import common.material : Materials, has, isFinishable;
import contract.material : Material;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : Item, ItemKind, WARE_KIND, itemOf, itemOfNode;
import plugins.game.around : BlockSpot, coordsOfBlock;
import plugins.game.game : Game;
import plugins.game.names : NAME_CAPACITY;
import plugins.game.save : Reader, Remap, Section, Writer;
import plugins.game.turning : restingForm;

enum string FINISHES_SECTION = "game:finishes";
enum uint MOST_FINISHES = 1 << 20;

struct Dyestuff {
    Item item;
    ubyte dye;
}

void buildDyestuffs(ref ContentGraph graph, ref Array!Dyestuff made) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, WARE_KIND)) {
            MaybeIndex!uint dye = targetOf(graph, node, "dyes");
            if (dye.exists) {
                made.append(Dyestuff(itemOfNode(graph, node).value, cast(ubyte)(graph.ordinalOf(dye.value) + 1)));
            }
        }
    }
}

ubyte dyeOf(ref const Game game, Item item) {
    const(Dyestuff)[] stuffs = game.tables.dyestuffs.slice();
    size_t index = 0;
    while (index < stuffs.length && stuffs[index].item != item) {
        index += 1;
    }
    if (index < stuffs.length) {
        return stuffs[index].dye;
    } else {
        return UNDYED;
    }
}

Finish finishAt(ref const Game game, BlockSpot at, Material material) {
    const(Finish)* kept = game.world.graph.finishes.at(at.chunk, at.cell);
    if (kept is null) {
        return game.loaded.materials.laid.ptr[material.id];
    } else {
        return *kept;
    }
}

Stack looseFrom(ref const Game game, BlockSpot at, Material material) {
    return Stack.ofFinish(itemOf(game.tables.turning.restingForm(material)), 1, finishAt(game, at, material));
}

void keepFinish(ref Game game, BlockSpot at, Finish finish) {
    if (!finish.isPlain() || game.world.graph.finishes.at(at.chunk, at.cell) !is null) {
        game.world.writeFinish(at.chunk, at.cell, finish);
    }
}

bool dyeStack(ref Game game, ref Stack onto, ref Stack held) {
    ubyte dye = dyeOf(game, held.item);
    if (dye == UNDYED || onto.item.kind != ItemKind.block || !game.loaded.materials.takesDye.has(onto.item.block) || onto.finish.dye == dye || onto.count > held.count) {
        return false;
    } else {
        held.draw(onto.count);
        onto.finish.dye = dye;
        return true;
    }
}

bool dyeTarget(ref Game game, Material target) {
    BlockSpot at = BlockSpot(game.machine, game.machineCell);
    Material into = game.tables.turning.restingForm(target);
    ubyte dye = dyeOf(game, game.inventory.held());
    Finish finish = finishAt(game, at, target);
    if (dye == UNDYED || !game.loaded.materials.takesDye.has(into) || finish.dye == dye) {
        return false;
    } else {
        if (into != target) {
            game.world.setVoxel(at.chunk, coordsOfBlock(game, at), into);
        }
        finish.dye = dye;
        game.world.writeFinish(at.chunk, at.cell, finish);
        game.inventory.spendHeld();
        return true;
    }
}

const(char)[] finishedName(ref const Materials materials, const(char)[] name, Finish finish, char[] buffer) {
    char[NAME_CAPACITY] made;
    char[NAME_CAPACITY] dyed;
    const(char)[] make;
    const(char)[] dye;
    if (finish.make != USUAL_MAKE && finish.make <= materials.makes.length) {
        const(char)[] title = materials.makes.ptr[finish.make - 1].title;
        make = printed(made[], "%.*s ", cast(int) title.length, title.ptr);
    }
    if (finish.dye != UNDYED && finish.dye <= materials.dyes.length) {
        const(char)[] title = materials.dyes.ptr[finish.dye - 1].title;
        dye = printed(dyed[], ", %.*s", cast(int) title.length, title.ptr);
    }
    return printed(buffer, "%.*s%.*s%.*s", cast(int) make.length, make.ptr, cast(int) name.length, name.ptr, cast(int) dye.length, dye.ptr);
}

void writeFinishes(ref const Game game, ref Writer writer) {
    writer.put(game.world.graph.finishes.total);
    foreach (ref const chunk, ref const entries; game.world.graph.finishes.chunks) {
        foreach (ref entry; entries.slice()) {
            BlockSpot at = BlockSpot(chunk, entry.cell);
            writer.put(at);
            writer.put(entry.held);
        }
    }
}

void readFinishes(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count) && count <= MOST_FINISHES;
    uint taken = 0;
    while (whole && taken < count) {
        BlockSpot at;
        Finish finish;
        whole = reader.take(at) && reader.take(finish) && finish.isKnown();
        if (whole) {
            game.world.writeFinish(at.chunk, at.cell, finish);
        }
        taken += 1;
    }
}

immutable Section FINISHES = Section(FINISHES_SECTION, &writeFinishes, &readFinishes);
