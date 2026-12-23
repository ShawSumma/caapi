module plugins.hollow.plugin;

import contract.api : entryOf;
import contract.content : BASE, Dependency, FIRST_VERSION, GAME, Manifest, dependencyOn;
import contract.registry : Registry;
import plugins.hollow.hollow : Hollow, resolve, world;

immutable Dependency[2] NEEDS = [dependencyOn(BASE), dependencyOn(GAME)];
immutable Manifest MANIFEST = Manifest("hollow", FIRST_VERSION, NEEDS[], null, &resolve, null, import("plugins/hollow/settings.conf"), import("plugins/hollow/hollow.decl"), import("plugins/hollow/hollow.content"), Hollow.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "hollow", "Hollow", &world);
}
