module plugins.fixtures.plugin;

import contract.api : asWorld, entryOf;
import contract.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import contract.registry : Registry;
import plugins.fixtures.fixtures : Fixtures, STAIR_PARAMETERS, abyss, backgrowth, backroomsStairs, basement, chain, cousins, everyPort, facedPort, hamlet, inlay, overreach, resolve, rolledPort, showcase, stair, twoEdges, vertexMarks, weights;

immutable Dependency[8] NEEDS = [dependencyOn(BASE), dependencyOn("buildings"), dependencyOn("connector"), dependencyOn("blocks"), dependencyOn("backrooms"), dependencyOn("grounds"), dependencyOn("box"), dependencyOn("caves")];
immutable Manifest MANIFEST = Manifest("fixtures", FIRST_VERSION, NEEDS[], null, &resolve, null, null, null, null, Fixtures.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addParametric(registry, "stair", null, &stair, STAIR_PARAMETERS[]);
    registry.addDebug(registry, "chain", null, &chain);
    registry.addDebug(registry, "basement", null, &basement);
    registry.addDebug(registry, "backroomsstairs", null, &backroomsStairs);
    registry.addDebug(registry, "showcase", "Buildings", &asWorld!showcase);
    registry.addDebug(registry, "hamlet", "Hamlet", &asWorld!hamlet);
    registry.addDebug(registry, "abyss", null, &abyss);
    registry.addDebug(registry, "weights", null, &asWorld!weights);
    registry.addRefused(registry, "backgrowth", &asWorld!backgrowth);
    registry.addDebug(registry, "cousins", null, &asWorld!cousins);
    registry.addDebug(registry, "inlay", null, &asWorld!inlay);
    registry.addDebug(registry, "everyport", null, &everyPort);
    registry.addRefused(registry, "rolledport", &rolledPort);
    registry.addDebug(registry, "facedport", null, &facedPort);
    registry.addRefused(registry, "overreach", &overreach);
    registry.addDebug(registry, "twoedges", null, &twoEdges);
    registry.addDebug(registry, "vertexmarks", null, &vertexMarks);
}
