module plugins.vaults.plugin;

import contract.api : entryOf;
import contract.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import contract.grounds : HorosphereForm, RisingKind;
import contract.registry : Registry;
import plugins.carve.geometry : UPPER_COLUMN_REACH;
import plugins.vaults.vaults : CRYPT_BELOW, LOOK, RISING_HEIGHTS, RISING_SHARE, VAULT_TAG, Vaults, foot, hall, portAt, portShare, resolve, risenVaults, world;

immutable Dependency[3] NEEDS = [dependencyOn(BASE), dependencyOn("connector"), dependencyOn("caves")];
immutable Manifest MANIFEST = Manifest("vaults", FIRST_VERSION, NEEDS[], null, &resolve, null, import("plugins/vaults/settings.conf"), import("plugins/vaults/vaults.decl"), import("plugins/vaults/vaults.content"), Vaults.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "vaults", "Vaults", &world);
    registry.addDebug(registry, "risenvaults", "Vaults in the sky", &risenVaults);
    RisingKind rising = {share: RISING_SHARE, form: HorosphereForm.solid, tag: VAULT_TAG, tile: &hall, look: LOOK, mostPorts: &portShare, ports: &portAt, cellsAbove: UPPER_COLUMN_REACH, cellsBelow: CRYPT_BELOW, foot: &foot, heights: RISING_HEIGHTS};
    registry.addKind(registry, "vaults", &rising);
}
