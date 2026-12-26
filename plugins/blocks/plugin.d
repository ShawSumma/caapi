module plugins.blocks.plugin;

import contract.api : entryOf;
import contract.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import contract.registry : Registry;

immutable Dependency[5] NEEDS = [dependencyOn(BASE), dependencyOn("game"), dependencyOn("buildings"), dependencyOn("caves"), dependencyOn("connector")];
immutable Manifest MANIFEST = Manifest("blocks", FIRST_VERSION, NEEDS[], null, null, null, import("plugins/blocks/settings.conf"), import("plugins/blocks/blocks.decl"), import("plugins/blocks/blocks.content"));

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
}
