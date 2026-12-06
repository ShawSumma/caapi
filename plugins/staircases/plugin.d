module plugins.staircases.plugin;

import plugins.api.api : Api, Registry, Sight, SightKind, Sighting, Site, entryOf;
import plugins.api.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import plugins.staircases.staircases : Seen, alwaysUp, alwaysUpRoute, backwardStair, backwardStairRoute, breedingStair, breedingStairRoute, bridge, bridgeRoute, convexConcave, convexConcaveRoute, longShort, longShortRoute, mobius, mobiusRoute, resolveStaircases, soberStair, soberStairRoute, threeDowns, threeDownsRoute, timedStair, timedStairRoute;
import plugins.turtle.turtle : Turtle;

enum string LOOK = "base:sky";

void rig(alias build, alias route)(const(Api)* api, Site site, const(void)* data) {
    Turtle at = Turtle(api, site);
    build(at);
    route(at);
    api.worldLook(api, LOOK);
}

void landmark(alias build, string title)(const(Api)* api, Site site, const(void)* data) {
    Seen seen = build(Turtle(api, site));
    Sight sight = {title: title, kind: SightKind.place, at: Sighting(seen.from.site, seen.stand, seen.toward)};
    api.sight(api, &sight);
}

immutable Dependency[3] NEEDS = [dependencyOn(BASE), dependencyOn("game"), dependencyOn("pharmacology")];
immutable Manifest MANIFEST = Manifest("staircases", FIRST_VERSION, NEEDS[], null, &resolveStaircases, null, null, import("plugins/staircases/staircases.decl"), import("plugins/staircases/staircases.content"));

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "alwaysup", "The always-up loop", &rig!(alwaysUp, alwaysUpRoute));
    registry.addDebug(registry, "threedowns", "Three downs in one hall", &rig!(threeDowns, threeDownsRoute));
    registry.addDebug(registry, "timedstair", "The timed stair", &rig!(timedStair, timedStairRoute));
    registry.addDebug(registry, "convexconcave", "Convex and concave", &rig!(convexConcave, convexConcaveRoute));
    registry.addDebug(registry, "soberstair", "A stair for the sober", &rig!(soberStair, soberStairRoute));
    registry.addDebug(registry, "backwardstair", "The stair you climb backwards", &rig!(backwardStair, backwardStairRoute));
    registry.addDebug(registry, "longshort", "Long stair, short stair", &rig!(longShort, longShortRoute));
    registry.addDebug(registry, "saggingbridge", "The sagging bridge", &rig!(bridge, bridgeRoute));
    registry.addDebug(registry, "mobius", "A Mobius walkway", &rig!(mobius, mobiusRoute));
    registry.addDebug(registry, "breedingstair", "The breeding stair", &rig!(breedingStair, breedingStairRoute));
    registry.addLandmark(registry, "alwaysup", &landmark!(alwaysUp, "the always-up loop"));
    registry.addLandmark(registry, "threedowns", &landmark!(threeDowns, "three downs in one hall"));
    registry.addLandmark(registry, "timedstair", &landmark!(timedStair, "the timed stair"));
    registry.addLandmark(registry, "convexconcave", &landmark!(convexConcave, "convex and concave"));
    registry.addLandmark(registry, "soberstair", &landmark!(soberStair, "a stair for the sober"));
    registry.addLandmark(registry, "backwardstair", &landmark!(backwardStair, "the stair you climb backwards"));
    registry.addLandmark(registry, "longshort", &landmark!(longShort, "long stair, short stair"));
    registry.addLandmark(registry, "saggingbridge", &landmark!(bridge, "the sagging bridge"));
    registry.addLandmark(registry, "mobius", &landmark!(mobius, "a Mobius walkway"));
    registry.addLandmark(registry, "breedingstair", &landmark!(breedingStair, "the breeding stair"));
}
