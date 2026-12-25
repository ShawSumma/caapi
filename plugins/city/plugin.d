module plugins.city.plugin;

import contract.api : entryOf;
import contract.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import contract.registry : Registry;
import plugins.city.city : City, KeptTiles, buildingRoom, resolve, world;
import plugins.grounds.grounds : CITY_KIND;

immutable Dependency[6] NEEDS = [dependencyOn(BASE), dependencyOn("buildings"), dependencyOn("connector"), dependencyOn("blocks"), dependencyOn("grounds"), dependencyOn("caves")];
immutable Manifest MANIFEST = Manifest("city", FIRST_VERSION, NEEDS[], null, &resolve, null, null, null, null, City.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "city", "City", &world);
    registry.addRooms(registry, CITY_KIND, &buildingRoom, KeptTiles.sizeof);
}
