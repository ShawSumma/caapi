module plugins.connector.rainbow;

import common.material : Material, Materials;
import plugins.base.blocks : BaseBlocks, lit;
import plugins.connector.settings : RAINBOW_BANDS;
import plugins.crafting.crafting : CraftingTables, Group, Making;
import plugins.game.facts : Facts;
import plugins.game.goods : made;
import plugins.game.icons : Icon;
import plugins.game.plugin : GameContent;

enum float GLASS_GRAIN = 0.04f;
enum int GLASS_PER_MELT = 3;

struct RainbowBlocks {
    Material red;
    Material orange;
    Material green;

    Material[RAINBOW_BANDS] bandsWith(ref const BaseBlocks base) const {
        return [red, orange, base.sunlight, green, base.beadLamp, base.ringLamp];
    }
}

RainbowBlocks layRainbowBlocks(ref Materials materials) {
    RainbowBlocks blocks;
    blocks.red = materials.lit("red glass", 0xe0605a, GLASS_GRAIN);
    blocks.orange = materials.lit("orange glass", 0xe8955a, GLASS_GRAIN);
    blocks.green = materials.lit("green glass", 0x7cc47a, GLASS_GRAIN);
    return blocks;
}

void addRainbow(ref CraftingTables craft, ref Facts known, ref const GameContent game, ref const RainbowBlocks blocks) {
    foreach (glass; [blocks.red, blocks.orange, blocks.green]) {
        known.of(glass).about = "A band of a rainbow bridge. It glows, and a furnace melts it to clear glass.";
        known.of(glass).icon = Icon.made;
    }
    Group glasses = craft.blocks("glowing glass", blocks.red, blocks.orange, blocks.green);
    craft.addRecipe(Making(game.stations.furnace, 1, made(game.base.glass)), craft.need(glasses, GLASS_PER_MELT));
    craft.addRecipe(Making(game.stations.anvil, 2, made(game.blocks.beacon)), craft.need(glasses), craft.need(game.wares.copperBar));
}
