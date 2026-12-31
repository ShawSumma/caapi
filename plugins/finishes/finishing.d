module plugins.finishes.finishing;

import base.stdio : printed;
import common.color : COLOR_CHANNELS;
import common.finish : Finish, UNDYED, USUAL_MAKE;
import common.material : Material, Materials, has, isDyed;
import plugins.crafting.inventory : Stack;
import plugins.crafting.items : ItemKind, itemOf;
import plugins.mining.around : BlockSpot, coordsOfBlock;
import plugins.screens.names : NAME_CAPACITY;
import plugins.session.game : Game;
import plugins.session.save : Reader, Section, Writer;
import plugins.using.turning : restingForm;

enum uint MOST_FINISHES = 1 << 20;

ubyte dyeIn(ref const Game game, ref const Stack held) {
    if (held.item == game.crafting.dye) {
        return held.finish.dye;
    } else {
        return UNDYED;
    }
}

Stack nextDye(ref const Game game, Stack held, uint count) {
    Finish finish;
    finish.dye = cast(ubyte)(dyeIn(game, held) % game.loaded.materials.dyePlaces.length + 1);
    return Stack.ofFinish(game.crafting.dye, count, finish);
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
    ubyte dye = dyeIn(game, held);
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
    ubyte dye = dyeIn(game, game.inventory.slots[game.inventory.selected]);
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
    if (materials.isDyed(finish)) {
        dye = printed(dyed[], ", color %.1f of %u", cast(double)(materials.dyePlaces.ptr[finish.dye - 1] + 1), COLOR_CHANNELS);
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

bool isKnownFinish(ref const Materials materials, Finish finish) {
    return finish.make <= materials.makes.length && finish.dye <= materials.dyePlaces.length;
}

void readFinishes(ref Game game, const(ubyte)[] bytes) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count) && count <= MOST_FINISHES;
    uint taken = 0;
    while (whole && taken < count) {
        BlockSpot at;
        Finish finish;
        whole = reader.take(at) && reader.take(finish) && isKnownFinish(game.loaded.materials, finish);
        if (whole) {
            game.world.writeFinish(at.chunk, at.cell, finish);
        }
        taken += 1;
    }
}

immutable Section FINISHES = Section(&writeFinishes, &readFinishes);
