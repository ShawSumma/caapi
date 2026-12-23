module plugins.fixtures.plugin;

import contract.api : asWorld, entryOf;
import contract.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import contract.registry : Registry;
import plugins.fixtures.fixtures : Fixtures, STAIR_PARAMETERS, abyss, backgrowth, backroomsStairs, basement, chain, cousins, everyPort, facedPort, hamlet, inlay, overreach, resolve, rolledPort, showcase, stair, twoEdges, vertexMarks, weights;

immutable Dependency[8] NEEDS = [dependencyOn(BASE), dependencyOn("buildings"), dependencyOn("connector"), dependencyOn("blocks"), dependencyOn("backrooms"), dependencyOn("grounds"), dependencyOn("box"), dependencyOn("caves")];
immutable Manifest MANIFEST = Manifest("fixtures", FIRST_VERSION, NEEDS[], null, &resolve, null, null, null, null, Fixtures.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addParametric(registry, "stair", "Stairs", &stair, STAIR_PARAMETERS[]);
    registry.addDebug(registry, "chain", "City chain", &chain);
    registry.addDebug(registry, "basement", "Basement stair", &basement);
    registry.addDebug(registry, "backroomsstairs", "Room stairs", &backroomsStairs);
    registry.addDebug(registry, "showcase", "Buildings", &asWorld!showcase);
    registry.addDebug(registry, "hamlet", "Hamlet", &asWorld!hamlet);
    registry.addDebug(registry, "abyss", "Abyss", &abyss);
    registry.addDebug(registry, "weights", "Weights", &asWorld!weights);
    registry.addRefused(registry, "backgrowth", &asWorld!backgrowth);
    registry.addDebug(registry, "cousins", "Grown on placed", &asWorld!cousins);
    registry.addDebug(registry, "inlay", "Inlaid stair", &asWorld!inlay);
    registry.addDebug(registry, "everyport", "Every well", &everyPort);
    registry.addRefused(registry, "rolledport", &rolledPort);
    registry.addDebug(registry, "facedport", "Wells by face", &facedPort);
    registry.addRefused(registry, "overreach", &overreach);
    registry.addDebug(registry, "twoedges", "Two edge tiles", &twoEdges);
    registry.addDebug(registry, "vertexmarks", "Vertex marks", &vertexMarks);
}
