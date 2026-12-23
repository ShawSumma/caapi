module plugins.arbor.plugin;

import contract.api : entryOf;
import contract.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import contract.grounds : HorosphereForm, RisingKind;
import contract.registry : Registry;
import plugins.arbor.arbor : ARBOR_KIND, ARBOR_TAG, Arbor, KeptPlans, ROOT_SHARE, landmark, resolve, tile, treeRoom, world;
import plugins.grounds.grounds : TREE_HEIGHTS, TREE_KIND;

immutable Dependency[2] NEEDS = [dependencyOn(BASE), dependencyOn("grounds")];
immutable Manifest MANIFEST = Manifest("arbor", FIRST_VERSION, NEEDS[], null, &resolve, null, null, import("plugins/arbor/arbor.decl"), import("plugins/arbor/arbor.content"), Arbor.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "arbor", "Arbor", &world);
    RisingKind rising = {share: ROOT_SHARE, form: HorosphereForm.upright, tag: ARBOR_TAG, tile: &tile, heights: TREE_HEIGHTS};
    registry.addKind(registry, "arbor", &rising);
    registry.addLandmark(registry, "arbor", &landmark);
    registry.addRooms(registry, TREE_KIND, &treeRoom, KeptPlans.sizeof);
    registry.addRooms(registry, ARBOR_KIND, &treeRoom, KeptPlans.sizeof);
}
