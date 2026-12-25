module plugins.lattice.plugin;

import contract.api : Api, Declare, dataOf, entryOf;
import contract.content : FIRST_VERSION, Manifest, ON_BASE;
import contract.grounds : GroundKind, HorosphereForm;
import contract.registry : Entered, Registry;
import contract.site : Site, SitePart, Spot;
import contract.tags : KindTag, kindNamed;
import plugins.lattice.lattice : LOOK, REGIONS, edge, regional, resolveLattice;
import plugins.lattice.regions : Memo;
import plugins.lattice.weave : Lattice, Root;
import plugins.turtle.turtle : Lie, Pass, Turtle, upright;

enum KindTag LATTICE_TAG = kindNamed("lattice:lattice");
immutable Spot SPAWN = Spot(19, 2, -3);

void world(const(Declare)* declare, Site at, const(void)* data) {
    Turtle root = Turtle(&declare.api, at);
    const(Lattice)* tables = cast(const(Lattice)*) dataOf!Entered(data).state;
    Root lattice = Root(root.probeHash(SitePart.vertex), tables);
    GroundKind kind = {tag: LATTICE_TAG, form: HorosphereForm.bare};
    declare.horosphere(declare, &kind);
    declare.rooted(declare, LATTICE_TAG);
    declare.invertGravity(declare);
    declare.loadRadius(declare, tables.tuning.loadRadius);
    declare.worldLook(declare, LOOK);
    declare.tileEdges(declare, &edge, &lattice, Root.sizeof);
    upright(root).entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}

void voidOf(Pass pass)(const(Api)* api, Site edge, double near, double far, double abyss, ulong ground, const(void)* state, void* memo) {
    regional(Turtle(api, edge), Lie(near, far), abyss, ground, cast(const(Lattice)*) state, cast(Memo*) memo, pass);
}

immutable Manifest MANIFEST = Manifest("lattice", FIRST_VERSION, ON_BASE[], null, &resolveLattice, null, import("plugins/lattice/settings.conf"), import("plugins/lattice/lattice.decl"), import("plugins/lattice/lattice.content"), Lattice.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "lattice", "Lattice", &world);
    registry.addVoid(registry, REGIONS, &voidOf!(Pass.paint), Memo.sizeof);
    registry.addVoidLamps(registry, REGIONS, &voidOf!(Pass.lamps));
}
