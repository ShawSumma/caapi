module plugins.lattice.plugin;

import contract.api : Api, dataOf, entryOf;
import contract.content : FIRST_VERSION, Manifest, ON_BASE;
import contract.grounds : HorosphereForm, KindId;
import contract.registry : Entered, Registry;
import contract.site : Site, SitePart, Spot;
import contract.tags : tagNamed;
import plugins.lattice.lattice : LOOK, edge, regional, regionalLamps, resolveLattice;
import plugins.lattice.weave : Lattice, Root;
import plugins.turtle.turtle : Lie, Turtle, upright;

enum uint LATTICE_TAG = tagNamed("lattice:lattice");
immutable Spot SPAWN = Spot(19, 2, -3);

void world(const(Api)* api, Site at, const(void)* data) {
    Turtle root = Turtle(api, at);
    const(Lattice)* tables = cast(const(Lattice)*) dataOf!Entered(data).state;
    Root lattice = Root(root.probeHash(SitePart.vertex), tables);
    KindId kind = api.horosphere(api, 0, HorosphereForm.bare, LATTICE_TAG, null, null, 0);
    api.rooted(api, kind);
    api.invertGravity(api);
    api.loadRadius(api, tables.tuning.loadRadius);
    api.worldLook(api, LOOK);
    api.tileEdges(api, &edge, &lattice, Root.sizeof);
    upright(root).entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}

void voidOf(alias fill)(const(Api)* api, Site edge, double near, double far, double abyss, const(void)* state) {
    fill(Turtle(api, edge), Lie(near, far), abyss, cast(const(Lattice)*) state);
}

immutable Manifest MANIFEST = Manifest("lattice", FIRST_VERSION, ON_BASE[], null, &resolveLattice, null, import("plugins/lattice/settings.conf"), import("plugins/lattice/lattice.decl"), import("plugins/lattice/lattice.content"), Lattice.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "lattice", "Lattice", &world);
    registry.addVoid(registry, "lattice:regions", &voidOf!regional);
    registry.addVoidLamps(registry, "lattice:regions", &voidOf!regionalLamps);
}
