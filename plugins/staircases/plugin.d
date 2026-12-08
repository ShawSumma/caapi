module plugins.staircases.plugin;

import plugins.api.api : Api, Registry, Site, entryOf;
import plugins.api.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import plugins.staircases.staircases : alwaysUp, alwaysUpRoute, mobius, mobiusRoute, resolveStaircases, threeDowns, threeDownsRoute;
import plugins.turtle.turtle : Turtle;

enum string LOOK = "base:sky";

void rig(alias build, alias route)(const(Api)* api, Site site, const(void)* data) {
    Turtle at = Turtle(api, site);
    build(at);
    route(at);
    api.worldLook(api, LOOK);
}

immutable Dependency[3] NEEDS = [dependencyOn(BASE), dependencyOn("game"), dependencyOn("pharmacology")];
immutable Manifest MANIFEST = Manifest("staircases", FIRST_VERSION, NEEDS[], null, &resolveStaircases, null, null, import("plugins/staircases/staircases.decl"), import("plugins/staircases/staircases.content"));

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "alwaysup", "The always-up loop", &rig!(alwaysUp, alwaysUpRoute));
    registry.addDebug(registry, "threedowns", "Three downs in one hall", &rig!(threeDowns, threeDownsRoute));
    registry.addDebug(registry, "mobius", "A Mobius walkway", &rig!(mobius, mobiusRoute));
}
