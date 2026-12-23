module plugins.babel.plugin;

import contract.api : entryOf;
import contract.content : FIRST_VERSION, Manifest, ON_BASE;
import contract.grounds : HorosphereForm, RisingKind;
import contract.registry : Registry;
import plugins.babel.babel : COLUMN_SHARE, COLUMN_TAG, Materials, column, landmark, resolve, world;

immutable Manifest MANIFEST = Manifest("babel", FIRST_VERSION, ON_BASE[], null, &resolve, null, null, import("plugins/babel/babel.decl"), import("plugins/babel/babel.content"), Materials.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "babel", "Babel", &world);
    RisingKind rising = RisingKind(COLUMN_SHARE, HorosphereForm.upright, COLUMN_TAG, &column);
    registry.addKind(registry, "babel", &rising);
    registry.addLandmark(registry, "babel", &landmark);
}
