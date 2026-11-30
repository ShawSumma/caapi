module plugins.game.chipping;

import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe;
import base.splitmix : SplitMix;
import base.units : Time;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND, MaterialSet, has, including, materialOfNode;
import common.node : ChunkId, cellIndex;
import geometry.cube : Cell;
import plugins.api.api : Material;
import plugins.api.content : ContentRef, Holder;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : itemOf;
import plugins.game.game : Game, Mining;

enum Time CHIP_SECONDS = Time(1);
enum uint CHIP_ODDS = 9;
enum ulong CHIP_SALT = 0x43_4849_50;
enum uint CHIP_CORNER_SHIFT = 32;

__gshared MaterialSet chippable;

bool isChippable(Material material) {
    return chippable.has(material);
}

void buildChipping(ref ContentGraph graph) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND) && graph.number(ContentRef(node, Holder.node), "chips") != 0) {
            chippable = chippable.including(graph.materialOfNode(node));
        }
    }
}

ulong chipSeed(ChunkId chunk, uint cell, uint tries) {
    ulong place = (cast(ulong) chunk.corner << CHIP_CORNER_SHIFT) | cell;
    return chunk.node.spice() ^ CHIP_SALT ^ ((place + 1) * FIBONACCI_MULTIPLIER) ^ ((cast(ulong) tries + 1) * FIBONACCI_MULTIPLIER * FIBONACCI_MULTIPLIER);
}

void chipStep(ref Game game, ref Inventory into, ref Maybe!Mining chipping, ChunkId chunk, Cell coords, Time dt) {
    uint cell = cast(uint) cellIndex(game.world.graph.layout.dimension, coords.x, coords.y, coords.z);
    Maybe!Material target = game.materialAt(chunk, cell);
    if (!target.exists || !isChippable(target.value)) {
        chipping = Maybe!Mining.init;
    } else if (!(chipping.exists && chipping.value.chunk == chunk && chipping.value.cell == coords)) {
        chipping = Maybe!Mining.of(Mining(chunk, coords, dt));
    } else {
        chipping.value.spent = chipping.value.spent + dt;
        while (chipping.value.spent >= CHIP_SECONDS) {
            chipping.value.spent = chipping.value.spent - CHIP_SECONDS;
            game.chipTries += 1;
            if (SplitMix(chipSeed(chunk, cell, game.chipTries)).next() % CHIP_ODDS == 0) {
                game.storeInto(into, Stack(itemOf(target.value), 1));
            }
        }
    }
}
