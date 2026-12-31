module plugins.weight.weighing;

import base.maybe : Maybe;
import base.stdio : printed;
import common.material : Material, MaterialSet, has, materialAt;
import common.position : Position;
import common.worldgen.gravity : gravityAt, isGravityKnown;
import geometry.lorentz : Motion;
import plugins.crafting.facts : Fact, Facts;
import plugins.mining.around : BlockSpot;
import plugins.session.game : Game;

void buildWeighing(ref const Facts facts, ref MaterialSet weighing) {
    foreach (index, ref block; facts.blocks.slice()) {
        if (block.facts.has(Fact.weighs)) {
            weighing.include(materialAt(index));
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
