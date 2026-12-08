module plugins.canopy.plugin;

import plugins.api.api : Api, HorosphereForm, KindId, KindTag, Registry, Site, SitePart, entryOf;
import plugins.api.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import plugins.connector.connector : Connection, Routing, Style, footTile, resolveConnector, spreadFor;
import plugins.horospheres.horospheres : WILD_TAG;
import plugins.canopy.canopy : RISER_EDGES, ARRIVAL, CANOPY_TAG, LOOK, REACH_ABOVE, REACH_BELOW, Root, face, resolveCanopy, tuning;
import plugins.turtle.turtle : Turtle, upright;

enum double CRUST_EDGES = 1;
enum double ABYSS_EDGES = 3;

void world(const(Api)* api, Site site, const(void)* data) {
    Turtle at = Turtle(api, site);
    Root root = Root(at.probeHash(SitePart.vertex));
    KindId kind = api.horosphere(api, 0, HorosphereForm.bare, CANOPY_TAG, &face, &root, Root.sizeof);
    api.rooted(api, kind);
    api.tileReach(api, KindTag.init, REACH_ABOVE, REACH_BELOW);
    api.crust(api, KindTag.init, CRUST_EDGES);
    api.abyss(api, KindTag.init, ABYSS_EDGES);
    api.worldLook(api, LOOK);
    api.fog(api, tuning.fog);
    upright(at).entrance(ARRIVAL.x, ARRIVAL.y, ARRIVAL.z);
}

enum int CLIMB_AWAY = 2;
enum uint CLIMB_RISE = 5;
immutable Connection CLIMB = Connection.forced(Style.paired, Routing.routed);

void climbRig(const(Api)* api, Site site, const(void)* data) {
    Turtle at = Turtle(api, site);
    api.rooted(api, api.horosphere(api, 0, HorosphereForm.terrain, WILD_TAG, null, null, 0));
    KindId kind = api.horosphere(api, 0, HorosphereForm.bare, CANOPY_TAG, &face, null, 0);
    api.tileReach(api, KindTag.of(CANOPY_TAG), REACH_ABOVE, REACH_BELOW);
    api.foot(api, CANOPY_TAG, &footTile, &CLIMB, Connection.sizeof, spreadFor(CLIMB));
    api.openHorosphere(api, at.forward(CLIMB_AWAY).site, kind, CLIMB_RISE);
    api.worldLook(api, LOOK);
}

void riserRig(const(Api)* api, Site site, const(void)* data) {
    world(api, site, data);
    Turtle at = Turtle(api, site);
    KindId riser = api.horosphere(api, 0, HorosphereForm.terrain, WILD_TAG, null, null, 0);
    api.foot(api, WILD_TAG, &footTile, &CLIMB, Connection.sizeof, spreadFor(CLIMB));
    api.openHorosphere(api, at.forward(CLIMB_AWAY).site, riser, RISER_EDGES);
}

void resolve(const(Content)* content) {
    resolveConnector(content);
    resolveCanopy(content);
}

immutable Dependency[3] NEEDS = [dependencyOn(BASE), dependencyOn("horospheres"), dependencyOn("connector")];
immutable Manifest MANIFEST = Manifest("canopy", FIRST_VERSION, NEEDS[], null, &resolve, null, import("plugins/canopy/settings.conf"), import("plugins/canopy/canopy.decl"), import("plugins/canopy/canopy.content"));

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "canopy", "The canopy", &world);
    registry.addDebug(registry, "canopyclimb", "Climb to the canopy", &climbRig);
    registry.addDebug(registry, "canopyriser", "Climb from the canopy to a riser", &riserRig);
}
