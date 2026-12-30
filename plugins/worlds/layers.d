module plugins.worlds.layers;

import common.look : Look, Sky;
import common.material : ByteColor;
import common.worldgen.tags : KindTag;
import plugins.grounds.tags : BACKROOMS, CITY, WILD;
import plugins.skies.garden : GARDEN;
import plugins.skies.terraces : TERRACES;
import plugins.skies.trellis : TRELLIS;
import plugins.vaults.tags : VAULTS;
import plugins.worlds.tags : DEEP_VOID, HANGING_WAYS, MIDDLE_VOID, UPPER_VOID;

enum Darkness : ubyte {
    open,
    sealed,
}

enum GroundCrust : ubyte {
    none,
    risen,
}

struct GroundRule {
    KindTag tag;
    Darkness under;
    GroundCrust crust;
}

immutable GroundRule[7] GROUND_RULES = [
    GroundRule(WILD, Darkness.open, GroundCrust.risen),
    GroundRule(CITY, Darkness.sealed),
    GroundRule(BACKROOMS, Darkness.sealed),
    GroundRule(VAULTS, Darkness.sealed, GroundCrust.risen),
    GroundRule(TERRACES, Darkness.sealed, GroundCrust.risen),
    GroundRule(GARDEN, Darkness.sealed, GroundCrust.risen),
    GroundRule(TRELLIS, Darkness.sealed, GroundCrust.risen),
];

struct VoidLayer {
    double until;
    KindTag tag;
    double loadRadius;
    string title;
}

struct BottomLayer {
    double within;
    double loadRadius;
}

immutable VoidLayer[4] VOID_LAYERS = [
    VoidLayer(5, HANGING_WAYS, 4.023, "Hanging ways"),
    VoidLayer(8, UPPER_VOID, 4.023, "Upper void"),
    VoidLayer(10, MIDDLE_VOID, 3.455, "Middle void"),
    VoidLayer(100, DEEP_VOID, 2.887, "Deep void"),
];

immutable BottomLayer[2] BOTTOM_LAYERS = [BottomLayer(3.4, 4.3), BottomLayer(1.1, 5.1)];

Look voidLook(KindTag layer) {
    Sky sky;
    if (layer == HANGING_WAYS) {
        sky.glow = ByteColor.hex(0x7d86b8);
        sky.strength = 0.8f;
        sky.glowsFrom = -15;
        sky.glowsTo = -4.5f;
    }
    return sky.look().over(layer);
}
