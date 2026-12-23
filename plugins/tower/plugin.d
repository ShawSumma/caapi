module plugins.tower.plugin;

import contract.api : asWorld, entryOf;
import contract.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import contract.registry : Registry;
import plugins.box.box : Palettes;
import plugins.tower.tower : landmark, resolve, world;

immutable Dependency[2] NEEDS = [dependencyOn(BASE), dependencyOn("box")];
immutable Manifest MANIFEST = Manifest("tower", FIRST_VERSION, NEEDS[], null, &resolve, null, null, null, null, Palettes.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "tower", "Tower", &world);
    registry.addLandmark(registry, "tower", &asWorld!landmark);
}
