module plugins.caves.plugin;

import contract.api : Api, Declare, dataOf, entryOf;
import contract.content : FIRST_VERSION, Manifest, ON_BASE;
import contract.grounds : GroundKind, HorosphereForm;
import contract.registry : Entered, Parameter, Registry;
import contract.site : Site, SitePart;
import contract.tags : KindTag, kindNamed;
import plugins.caves.graph : Root;
import plugins.caves.routes : Entry, enter, entryNear, flightStops, mouthNear, route;
import plugins.caves.tables : Caves, Entrance, NAME, OPEN_UNDER, resolveCaves;
import plugins.caves.tiles : layCaves, tile, underlie;
import plugins.turtle.turtle : Found, Turtle;

immutable string[2] MOUTH_KINDS = ["sinkhole", "tunnel"];
immutable Parameter[1] MOUTH_PARAMETERS = [Parameter("kind", MOUTH_KINDS[])];
static assert(MOUTH_KINDS.length == Entrance.max);

enum KindTag CAVE_TAG = kindNamed("caves:caves");
enum KindTag WELL_RIG_TAG = kindNamed("caves:well-rig");
enum int WELL_RIG_EDGES = 3;

const(Caves)* cavesIn(const(void)* data) {
    return cast(const(Caves)*) dataOf!Entered(data).state;
}

void caveGround(const(Declare)* declare, ref const Caves caves) {
    GroundKind kind = {tag: CAVE_TAG, form: HorosphereForm.terrain};
    declare.horosphere(declare, &kind);
    declare.rooted(declare, CAVE_TAG);
    layCaves(declare, caves, KindTag.init, OPEN_UNDER);
}

void world(const(Declare)* declare, Site site, const(void)* data) {
    caveGround(declare, *cavesIn(data));
    Root root = Root(cavesIn(data));
    Turtle at = Turtle(&declare.api, site);
    Entry entry = entryNear(at, root);
    if (entry.found == Found.none) {
        at.fail("no sinkhole near the root opens into a branching cave");
    } else {
        root.spawn = entry.surface.frame.probeHash(SitePart.vertex);
        declare.tileEdges(declare, &tile, &root, Root.sizeof);
        declare.flatten(declare, entry.surface.frame.site);
        route(entry, root);
        enter(entry, root);
    }
}

void mouthRig(const(Declare)* declare, Site site, const(void)* data) {
    Entrance kind = cast(Entrance)(dataOf!Entered(data).choices.picked[0] + Entrance.gully);
    caveGround(declare, *cavesIn(data));
    Root root = Root(cavesIn(data));
    Turtle at = Turtle(&declare.api, site);
    Entry entry = mouthNear(at, root, kind);
    if (entry.found == Found.none) {
        at.fail("no entrance of this kind near the root leads into a cave");
    } else {
        root.spawn = entry.surface.frame.probeHash(SitePart.vertex);
        declare.tileEdges(declare, &tile, &root, Root.sizeof);
        if (kind != Entrance.adit) {
            declare.flatten(declare, entry.surface.frame.site);
        }
        route(entry, root);
        enter(entry, root);
    }
}

void underground(const(Declare)* declare, Site site, const(void)* data) {
    underlie(declare, cavesIn(data));
}

bool everyVertex(const(Api)* api, Site vertex, double rolled, const(void)* data) {
    return true;
}

void wellStair(const(Declare)* declare, Site site, const(void)* data) {
    GroundKind kind = {tag: WELL_RIG_TAG, form: HorosphereForm.solid};
    declare.horosphere(declare, &kind);
    declare.rooted(declare, WELL_RIG_TAG);
    underlie(declare, cavesIn(data));
    declare.portRule(declare, WELL_RIG_TAG, 1, &everyVertex, null, 0);
    flightStops(Turtle(&declare.api, site).forward(1).pitchDown(), WELL_RIG_EDGES);
}

immutable Manifest MANIFEST = Manifest(NAME, FIRST_VERSION, ON_BASE[], null, &resolveCaves, null, import("plugins/caves/settings.conf"), import("plugins/caves/caves.decl"), import("plugins/caves/caves.content"), Caves.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "caves", "Caves", &world);
    registry.addDebug(registry, "underground", "Ground with caves", &underground);
    registry.addParametric(registry, "mouth", "Cave entrances", &mouthRig, MOUTH_PARAMETERS[]);
    registry.addDebug(registry, "wellstair", "Stairs down a shaft", &wellStair);
}
