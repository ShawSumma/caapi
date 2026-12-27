module plugins.footpath.plugin;

import contract.api : entryOf;
import contract.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import contract.registry : Registry;
import plugins.footpath.footpath : Trail, resolve, world;

immutable Dependency[2] NEEDS = [dependencyOn(BASE), dependencyOn("box")];
immutable Manifest MANIFEST = Manifest("footpath", FIRST_VERSION, NEEDS[], null, &resolve, null, null, import("plugins/footpath/footpath.decl"), import("plugins/footpath/footpath.content"), Trail.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "footpath", "Footpath", &world);
}
