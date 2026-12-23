module plugins.road.plugin;

import contract.api : entryOf;
import contract.content : FIRST_VERSION, Manifest, ON_BASE;
import contract.registry : Registry;
import plugins.road.road : Materials, lookedWorld, resolve;

immutable Manifest MANIFEST = Manifest("road", FIRST_VERSION, ON_BASE[], null, &resolve, null, null, import("plugins/road/road.decl"), import("plugins/road/road.content"), Materials.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "road", "Road", &lookedWorld);
}
