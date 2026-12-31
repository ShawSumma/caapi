module plugins.connector.rainbow;

import base.flags : Flags;
import base.maybe : Maybe;
import common.color : Beyond, COLOR_CHANNELS, Spectrum, beyondPart, lightAround, seenPart;
import common.material : Material, Materials, Substance, Trait, encodedOf;
import plugins.connector.settings : RAINBOW_BANDS;
import plugins.crafting.crafting : CraftingTables, Group, Making;
import plugins.crafting.facts : Facts;
import plugins.crafting.goods : made;
import plugins.screens.icons : Icon;
import plugins.session.plugin : GameContent;

enum int BANDS_PER_WATER = 3;

struct RainbowBlocks {
    Material[RAINBOW_BANDS] bands;
}

RainbowBlocks layRainbowBlocks(ref Materials materials) {
    RainbowBlocks blocks;
    foreach (index, ref band; blocks.bands) {
        Spectrum bent = lightAround(cast(float) index / (RAINBOW_BANDS - 1) * (COLOR_CHANNELS - 1));
        Substance mist = {title: "rainbow", color: encodedOf(seenPart(bent)), beyond: Maybe!Beyond.of(beyondPart(bent)), traits: Flags!Trait.of(Trait.hazy)};
        band = materials.add(mist);
    }
    return blocks;
}

void addRainbow(ref CraftingTables craft, ref Facts known, ref const GameContent game, ref const RainbowBlocks blocks) {
    foreach (band; blocks.bands) {
        known.of(band).about = "A band of a rainbow. You see through it, and it holds you up.";
        known.of(band).icon = Icon.made;
    }
    Group mist = craft.blocks("rainbow",blocks.bands[]);
    craft.addRecipe(Making(game.stations.workbench, 1, made(game.base.water)), craft.need(mist, BANDS_PER_WATER));
    craft.addRecipe(Making(game.stations.anvil, 2, made(game.blocks.beacon)), craft.need(mist), craft.need(game.wares.copperBar));
}
