module plugins.caves.plugin;

import contract.api : Api, dataOf, entryOf;
import contract.content : FIRST_VERSION, Manifest, ON_BASE;
import contract.grounds : HorosphereForm, KindId;
import contract.registry : Entered, Parameter, Registry;
import contract.site : Site, SitePart;
import contract.tags : KindTag, tagNamed;
import plugins.caves.graph : Root;
import plugins.caves.routes : Entry, enter, entryNear, flightStops, mouthNear, route;
import plugins.caves.tables : Caves, Entrance, LOOK, NAME, OPEN_UNDER, WellShape, resolveCaves;
import plugins.caves.tiles : layCaves, tile, underlie;
import plugins.turtle.turtle : Found, Turtle;

immutable string[4] MOUTH_KINDS = ["stair", "pit", "gully", "adit"];
immutable Parameter[1] MOUTH_PARAMETERS = [Parameter("kind", MOUTH_KINDS[])];
static assert(MOUTH_KINDS.length == Entrance.max);

enum uint CAVE_TAG = tagNamed("caves:caves");
enum uint WELL_RIG_TAG = tagNamed("caves:well-rig");
enum int WELL_RIG_EDGES = 3;

const(Caves)* cavesIn(const(void)* data) {
    return cast(const(Caves)*) dataOf!Entered(data).state;
}

void caveGround(const(Api)* api, ref const Caves caves) {
    KindId kind = api.horosphere(api, 0, HorosphereForm.terrain, CAVE_TAG, null, null, 0);
    api.rooted(api, kind);
    api.look(api, kind, LOOK);
    api.worldLook(api, LOOK);
    layCaves(api, caves, KindTag.init, OPEN_UNDER);
}

void world(const(Api)* api, Site site, const(void)* data) {
    caveGround(api, *cavesIn(data));
    Root root = Root(cavesIn(data));
    Entry entry = entryNear(Turtle(api, site), root);
    if (entry.found == Found.none) {
        api.fail(api, "no sinkhole near the root opens into a branching cave");
    } else {
        root.spawn = entry.surface.frame.probeHash(SitePart.vertex);
        api.tileEdges(api, &tile, &root, Root.sizeof);
        api.flatten(api, entry.surface.frame.site);
        route(entry, root);
        enter(entry, root);
    }
}

void mouthRig(const(Api)* api, Site site, const(void)* data) {
    Entrance kind = cast(Entrance)(dataOf!Entered(data).choices.picked[0] + Entrance.stair);
    caveGround(api, *cavesIn(data));
    Root root = Root(cavesIn(data));
    root.spawnKind = kind;
    Entry entry = mouthNear(Turtle(api, site), root, kind);
    if (entry.found == Found.none) {
        api.fail(api, "no entrance of this kind near the root leads into a cave");
    } else {
        root.spawn = entry.surface.frame.probeHash(SitePart.vertex);
        api.tileEdges(api, &tile, &root, Root.sizeof);
        if (kind != Entrance.adit) {
            api.flatten(api, entry.surface.frame.site);
        }
        route(entry, root);
        enter(entry, root);
    }
}

void underground(const(Api)* api, Site site, const(void)* data) {
    underlie(api, cavesIn(data));
}

bool everyVertex(const(Api)* api, Site vertex, double rolled, const(void)* data) {
    return true;
}

void wellStair(const(Api)* api, Site site, const(void)* data) {
    KindId kind = api.horosphere(api, 0, HorosphereForm.solid, WELL_RIG_TAG, null, null, 0);
    api.rooted(api, kind);
    underlie(api, cavesIn(data));
    api.portRule(api, KindTag.of(WELL_RIG_TAG), 1, &everyVertex, null, 0);
    flightStops(Turtle(api, site).forward(1).pitchDown(), WellShape.spiral, WELL_RIG_EDGES);
}

immutable Manifest MANIFEST = Manifest(NAME, FIRST_VERSION, ON_BASE[], null, &resolveCaves, null, import("plugins/caves/settings.conf"), import("plugins/caves/caves.decl"), import("plugins/caves/caves.content"), Caves.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "caves", "Caves", &world);
    registry.addDebug(registry, "underground", "Caves below", &underground);
    registry.addParametric(registry, "mouth", "Cave mouths", &mouthRig, MOUTH_PARAMETERS[]);
    registry.addDebug(registry, "wellstair", "Well stair", &wellStair);
}
