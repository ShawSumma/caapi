module plugins.skies.plugin;

import contract.api : entryOf;
import contract.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import contract.grounds : HorosphereForm, RisingKind;
import contract.registry : Registry;
import plugins.connector.flight : footSpread;
import plugins.skies.skies : GARDEN_HEIGHTS, GARDEN_LOOK, GARDEN_TAG, REACH_ABOVE, REACH_BELOW, RISING_SHARE, Skies, TERRACES_HEIGHTS, TERRACES_LOOK, TERRACES_TAG, TRELLIS_HEIGHTS, TRELLIS_LOOK, TRELLIS_TAG, foot, garden, resolve, risenTile, terraces, trellis, world;

immutable Dependency[2] NEEDS = [dependencyOn(BASE), dependencyOn("connector")];
immutable Manifest MANIFEST = Manifest("skies", FIRST_VERSION, NEEDS[], null, &resolve, null, import("plugins/skies/settings.conf"), import("plugins/skies/skies.decl"), import("plugins/skies/skies.content"), Skies.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "terraces", "Terraces", &world!(terraces, TERRACES_TAG, TERRACES_LOOK));
    registry.add(registry, "garden", "Sky garden", &world!(garden, GARDEN_TAG, GARDEN_LOOK));
    registry.add(registry, "trellis", "Trellis", &world!(trellis, TRELLIS_TAG, TRELLIS_LOOK));
    RisingKind rising = {share: RISING_SHARE, form: HorosphereForm.solid, tag: TERRACES_TAG, tile: &risenTile!terraces, look: TERRACES_LOOK, cellsAbove: REACH_ABOVE, cellsBelow: REACH_BELOW, foot: &foot, heights: TERRACES_HEIGHTS, footSpread: footSpread()};
    registry.addKind(registry, "zenith-terraces", &rising);
    rising.tag = GARDEN_TAG;
    rising.tile = &risenTile!garden;
    rising.look = GARDEN_LOOK;
    rising.heights = GARDEN_HEIGHTS;
    registry.addKind(registry, "zenith-garden", &rising);
    rising.tag = TRELLIS_TAG;
    rising.tile = &risenTile!trellis;
    rising.look = TRELLIS_LOOK;
    rising.heights = TRELLIS_HEIGHTS;
    registry.addKind(registry, "zenith-trellis", &rising);
}
