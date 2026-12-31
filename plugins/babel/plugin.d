module plugins.babel.plugin;

import common.worldgen.world : World;
import plugins.babel.babel : Materials, world;
import plugins.crafting.crafting : CraftingTables, InsightRule;
import plugins.session.plugin : GameContent;

void addBabel(ref CraftingTables craft, ref const GameContent game) {
    craft.addInsight(InsightRule.reading("Where maps work", "On some high floors, walking the same distance 4 times with 4 right turns brings you back to where you started. Almost everywhere else it does not.", game.groups.pamphlets));
}

Materials babelMaterials(ref const GameContent game) {
    Materials materials = {wall: game.base.sandstone, step: game.base.ferricSandstone, band: game.base.marble, light: game.base.lightPanel, plaza: game.base.granite, lawn: game.base.grass, reading: game.blocks.pamphlet};
    return materials;
}

World babelScene(const(Materials)* materials) {
    return World("babel", "Babel", &world, materials);
}
