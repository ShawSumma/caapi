module plugins.bastion.plugin;

import contract.api : entryOf;
import contract.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import contract.registry : Registry;
import plugins.bastion.bastion : resolve, world;
import plugins.box.box : Palettes;

immutable Dependency[2] NEEDS = [dependencyOn(BASE), dependencyOn("box")];
immutable Manifest MANIFEST = Manifest("bastion", FIRST_VERSION, NEEDS[], null, &resolve, null, null, null, null, Palettes.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "bastion", "Bastion", &world);
}
