module plugins.staircases.plugin;

import contract.api : Declare, dataOf, entryOf;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.registry : Entered, Registry;
import contract.site : Site;
import plugins.staircases.staircases : Materials, alwaysUp, alwaysUpRoute, mobius, mobiusRoute, staircasesOf, threeDowns, threeDownsRoute;
import plugins.turtle.turtle : Turtle;

enum string LOOK = "base:sky";

void resolve(const(Content)* content, void* state) {
    stateOf!Materials(state) = staircasesOf(content);
}

void rig(alias build, alias route)(const(Declare)* declare, Site site, const(void)* data) {
    Turtle at = Turtle(&declare.api, site);
    build(at, *cast(const(Materials)*) dataOf!Entered(data).state);
    route(at);
    declare.worldLook(declare, LOOK);
}

immutable Dependency[3] NEEDS = [dependencyOn(BASE), dependencyOn("game"), dependencyOn("pharmacology")];
immutable Manifest MANIFEST = Manifest("staircases", FIRST_VERSION, NEEDS[], null, &resolve, null, null, import("plugins/staircases/staircases.decl"), import("plugins/staircases/staircases.content"), Materials.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "alwaysup", "The always-up loop", &rig!(alwaysUp, alwaysUpRoute));
    registry.addDebug(registry, "threedowns", "Three downs in one hall", &rig!(threeDowns, threeDownsRoute));
    registry.addDebug(registry, "mobius", "A Mobius walkway", &rig!(mobius, mobiusRoute));
}
