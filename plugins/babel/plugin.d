module plugins.babel.plugin;

import contract.api : entryOf;
import contract.content : FIRST_VERSION, Manifest, ON_BASE;
import contract.registry : Registry;
import plugins.babel.babel : Materials, resolve, world;

immutable Manifest MANIFEST = Manifest("babel", FIRST_VERSION, ON_BASE[], null, &resolve, null, null, import("plugins/babel/babel.decl"), import("plugins/babel/babel.content"), Materials.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "babel", "Babel", &world);
}
