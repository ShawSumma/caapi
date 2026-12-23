module plugins.ship.plugin;

import contract.api : Declare, dataOf, entryOf;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.registry : Entered, Registry;
import contract.site : Site;
import plugins.ship.lattice : TrunkEnds;
import plugins.ship.materials : Materials, shipOf;
import plugins.ship.ship : seedShip, shipRoute, trunkEnds;
import plugins.turtle.turtle : Turtle;

enum int SCENE_AHEAD = 3;

void resolve(const(Content)* content, void* state) {
    stateOf!Materials(state) = shipOf(content);
}

void scene(const(Declare)* declare, Site site, const(void)* data) {
    Turtle ground = Turtle(&declare.api, site).forward(SCENE_AHEAD);
    TrunkEnds ends = trunkEnds(declare, cast(const(Materials)*) dataOf!Entered(data).state);
    seedShip(&declare.api, ground.site, &ends);
    shipRoute(ground);
}

immutable Dependency[4] NEEDS = [dependencyOn(BASE), dependencyOn("game"), dependencyOn("pharmacology"), dependencyOn("caves")];
immutable Manifest MANIFEST = Manifest("ship", FIRST_VERSION, NEEDS[], null, &resolve, null, null, import("plugins/ship/ship.decl"), import("plugins/ship/ship.content"), Materials.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "ship", "The Ship", &scene);
}
