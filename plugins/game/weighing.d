module plugins.game.weighing;

import base.maybe : Maybe;
import base.stdio : printed;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND, MaterialSet, has, including, materialOfNode;
import common.position : Position;
import common.worldgen.gravity : gravityAt, isGravityKnown;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import geometry.lorentz : Motion;
import plugins.game.around : BlockSpot;
import plugins.game.game : Game;

void buildWeighing(ref ContentGraph graph, ref MaterialSet weighing) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND) && graph.number(ContentRef(node, Holder.node), "weighs") != 0) {
            weighing = weighing.including(graph.materialOfNode(node));
        }
    }
}

bool isWeighing(ref const Game game, Material material) {
    return game.tables.weighing.has(material);
}

Maybe!float weightAt(ref const Game game, BlockSpot spot) {
    uint slot = game.world.graph.slotOf(spot.chunk.node).value;
    if (game.world.graph.isGravityKnown(slot)) {
        return Maybe!float.of(game.world.graph.gravityAt(Position(spot.chunk.node, Motion!float.shiftTo(game.blockCenter(spot.chunk, spot.cell)))).strength);
    } else {
        return Maybe!float.init;
    }
}

const(char)[] weightText(ref const Game game, BlockSpot spot, char[] buffer) {
    Maybe!float weight = weightAt(game, spot);
    if (weight.exists) {
        return printed(buffer, "Gravity here: %.2f g", cast(double) weight.value);
    } else {
        return printed(buffer, "Gravity here: not measured yet");
    }
}
