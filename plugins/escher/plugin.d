module plugins.escher.plugin;

import contract.api : Declare, dataOf, entryOf;
import contract.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import contract.grounds : GroundKind, HorosphereForm;
import contract.registry : Entered, Registry;
import contract.site : Site, SitePart;
import plugins.escher.escher : ARRIVAL, CEILING_CELLS, ESCHER_TAG, Escher, LOOK, Root, edge, resolveEscher;
import plugins.turtle.turtle : Turtle, upright;

void world(const(Declare)* declare, Site site, const(void)* data) {
    Turtle at = Turtle(&declare.api, site);
    Root root = Root(at.probeHash(SitePart.vertex), cast(const(Escher)*) dataOf!Entered(data).state);
    GroundKind kind = {tag: ESCHER_TAG, form: HorosphereForm.solid};
    declare.horosphere(declare, &kind);
    declare.rooted(declare, ESCHER_TAG);
    declare.worldLook(declare, LOOK);
    declare.tileEdges(declare, &edge, &root, Root.sizeof);
    declare.edgeCeiling(declare, CEILING_CELLS);
    upright(at).entrance(ARRIVAL.x, ARRIVAL.y, ARRIVAL.z);
}

immutable Dependency[2] NEEDS = [dependencyOn(BASE), dependencyOn("tilt")];
immutable Manifest MANIFEST = Manifest("escher", FIRST_VERSION, NEEDS[], null, &resolveEscher, null, import("plugins/escher/settings.conf"), import("plugins/escher/escher.decl"), import("plugins/escher/escher.content"), Escher.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "escher", "Escher", &world);
}
