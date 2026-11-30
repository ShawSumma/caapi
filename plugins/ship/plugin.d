module plugins.ship.plugin;

import plugins.api.api : Api, Registry, Site, entryOf;
import plugins.api.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import plugins.ship.materials : resolveMaterials;
import plugins.ship.lattice : TrunkEnds;
import plugins.ship.ship : seedShip, shipRoute, trunkEnds;
import plugins.turtle.turtle : Turtle;

enum int SCENE_AHEAD = 3;

void scene(const(Api)* api, Site site, const(void)* data) {
    Turtle ground = Turtle(api, site).forward(SCENE_AHEAD);
    TrunkEnds ends = trunkEnds(ground);
    seedShip(api, ground.site, &ends);
    shipRoute(ground);
}

immutable Dependency[4] NEEDS = [dependencyOn(BASE), dependencyOn("game"), dependencyOn("pharmacology"), dependencyOn("caves")];
immutable Manifest MANIFEST = Manifest("ship", FIRST_VERSION, NEEDS[], null, &resolveMaterials, null, null, import("plugins/ship/ship.decl"), import("plugins/ship/ship.content"));

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "ship", "The Ship", &scene);
}
