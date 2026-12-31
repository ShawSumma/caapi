module plugins.tilt.plugin;

import common.material : Material, Materials;
import plugins.crafting.crafting : CraftingTables, Making;
import plugins.crafting.facts : Fact, Facts;
import plugins.crafting.goods : made, ware;
import plugins.crafting.properties : marks, tells;
import plugins.earth.blocks : lit;
import plugins.session.plugin : GameContent;
import plugins.tilt.tilt : Tilt, TiltTables;

struct TiltBlocks {
    Material groundingPlate;
    Material flipPlate;
    Material turnPlate;
    Material lodestone;
    Material repeller;
}

TiltBlocks layTiltBlocks(ref Materials materials) {
    enum float PLATE_GRAIN = 0.04f;
    TiltBlocks blocks;
    blocks.groundingPlate = materials.lit("grounding plate", 0x8a8c90, PLATE_GRAIN);
    blocks.flipPlate = materials.lit("flip plate", 0x7a5ab4, PLATE_GRAIN);
    blocks.turnPlate = materials.lit("turn plate", 0xc88a28, PLATE_GRAIN);
    blocks.lodestone = materials.lit("lodestone", 0x3c4650, PLATE_GRAIN);
    blocks.repeller = materials.lit("repeller", 0xb4dce6, PLATE_GRAIN);
    return blocks;
}

void addTilt(ref CraftingTables craft, ref Facts known, ref TiltTables tables, ref const GameContent game, ref const TiltBlocks blocks) {
    known.marks(Fact.unbreakable, blocks.groundingPlate, blocks.flipPlate, blocks.turnPlate, blocks.lodestone, blocks.repeller);
    known.tells("Step on it to reset gravity to normal.", blocks.groundingPlate);
    known.tells("Step on it to turn gravity upside down. You fall to the ceiling.", blocks.flipPlate);
    known.tells("Walk onto it and the wall ahead becomes the floor.", blocks.turnPlate);
    known.tells("Step on it and down points at it, wherever you go. Step on a grounding plate to reset it.", blocks.lodestone);
    known.tells("Step on it and down points away from it, wherever you go. Step on a grounding plate to reset it.", blocks.repeller);
    tables.tilts.reach(blocks.groundingPlate.id) = Tilt.restore;
    tables.tilts.reach(blocks.flipPlate.id) = Tilt.flip;
    tables.tilts.reach(blocks.turnPlate.id) = Tilt.quarter;
    tables.tilts.reach(blocks.lodestone.id) = Tilt.toward;
    tables.tilts.reach(blocks.repeller.id) = Tilt.away;
    tables.plumbItem = craft.ware("plumb", 0x4a5560);
    known.of(tables.plumbItem).about = "Use it on a block and down points at that block, wherever you go. Step on a grounding plate to reset it.";
    craft.addRecipe(Making(game.stations.anvil, 3, made(tables.plumbItem)), craft.need(game.wares.ironBar, 3));
}
