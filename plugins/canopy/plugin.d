module plugins.canopy.plugin;

import contract.api : Declare, dataOf, entryOf;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.registry : Entered, Registry;
import contract.sights : Sighting;
import contract.site : Site;
import plugins.canopy.canopy : CANOPY_KIND, CANOPY_TAG, arrivalOver, canopyRoom, declareCanopyTree, resolveCanopy;
import plugins.canopy.plan : Canopy;
import plugins.grounds.grounds : WILD_TAG, declareWild;
import plugins.turtle.turtle : SKY_LOOK, Turtle;

enum uint TREE_RISE = 2;

void resolve(const(Content)* content, void* state) {
    resolveCanopy(content, stateOf!Canopy(state));
}

void world(const(Declare)* declare, Site site, const(void)* data) {
    const(Canopy)* canopy = cast(const(Canopy)*) dataOf!Entered(data).state;
    declareWild(declare, 0);
    declare.rooted(declare, WILD_TAG);
    declareCanopyTree(declare, 0, canopy);
    declare.worldLook(declare, SKY_LOOK);
    declare.openHorosphere(declare, site, CANOPY_TAG, TREE_RISE);
    Sighting arrival = arrivalOver(Turtle(&declare.api, site), *canopy);
    Turtle(&declare.api, arrival.site).entrance(arrival.stand.x, arrival.stand.y, arrival.stand.z);
}

immutable Dependency[5] NEEDS = [dependencyOn(BASE), dependencyOn("game"), dependencyOn("pharmacology"), dependencyOn("grounds"), dependencyOn("library")];
immutable Manifest MANIFEST = Manifest("canopy", FIRST_VERSION, NEEDS[], null, &resolve, null, import("plugins/canopy/settings.conf"), import("plugins/canopy/canopy.decl"), import("plugins/canopy/canopy.content"), Canopy.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "canopy", "Canopy", &world);
    registry.addRooms(registry, CANOPY_KIND, &canopyRoom, 0);
}
