module plugins.escher.plugin;

import contract.api : Api, dataOf, entryOf;
import contract.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import contract.grounds : HorosphereForm, KindId;
import contract.registry : Entered, Registry;
import contract.site : Site, SitePart;
import plugins.escher.escher : ARRIVAL, CEILING_CELLS, ESCHER_TAG, Escher, Root, edge, resolveEscher;
import plugins.turtle.turtle : Turtle, upright;

enum string LOOK = "base:sky";

void world(const(Api)* api, Site site, const(void)* data) {
    Turtle at = Turtle(api, site);
    Root root = Root(at.probeHash(SitePart.vertex), cast(const(Escher)*) dataOf!Entered(data).state);
    KindId kind = api.horosphere(api, 0, HorosphereForm.solid, ESCHER_TAG, null, null, 0);
    api.rooted(api, kind);
    api.worldLook(api, LOOK);
    api.tileEdges(api, &edge, &root, Root.sizeof);
    api.edgeCeiling(api, CEILING_CELLS);
    upright(at).entrance(ARRIVAL.x, ARRIVAL.y, ARRIVAL.z);
}

immutable Dependency[2] NEEDS = [dependencyOn(BASE), dependencyOn("tilt")];
immutable Manifest MANIFEST = Manifest("escher", FIRST_VERSION, NEEDS[], null, &resolveEscher, null, import("plugins/escher/settings.conf"), import("plugins/escher/escher.decl"), import("plugins/escher/escher.content"), Escher.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "escher", "Escher", &world);
}
