module plugins.canopy.plugin;

import contract.api : Api, dataOf, entryOf;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.grounds : HorosphereForm, KindId;
import contract.registry : Entered, Registry;
import contract.site : Site, SitePart;
import contract.tags : KindTag;
import plugins.connector.connector : Connection, footTile, spreadFor;
import plugins.connector.settings : ConnectorMaterials = Materials, Routing, Style, connectorOf;
import plugins.horospheres.horospheres : WILD_TAG;
import plugins.canopy.canopy : RISER_EDGES, ARRIVAL, CANOPY_TAG, Canopy, LOOK, REACH_ABOVE, REACH_BELOW, Root, face, resolveCanopy;
import plugins.turtle.turtle : Turtle, upright;

enum double CRUST_EDGES = 1;
enum double ABYSS_EDGES = 3;

struct Plugin {
    Canopy canopy;
    ConnectorMaterials connector;
}

void resolve(const(Content)* content, void* state) {
    Plugin* plugin = &stateOf!Plugin(state);
    plugin.connector = connectorOf(content);
    resolveCanopy(content, plugin.canopy);
}

const(Plugin)* pluginIn(const(void)* data) {
    return cast(const(Plugin)*) dataOf!Entered(data).state;
}

void world(const(Api)* api, Site site, const(void)* data) {
    Turtle at = Turtle(api, site);
    Root root = Root(at.probeHash(SitePart.vertex), &pluginIn(data).canopy);
    KindId kind = api.horosphere(api, 0, HorosphereForm.bare, CANOPY_TAG, &face, &root, Root.sizeof);
    api.rooted(api, kind);
    api.tileReach(api, KindTag.init, REACH_ABOVE, REACH_BELOW);
    api.crust(api, KindTag.init, CRUST_EDGES);
    api.abyss(api, KindTag.init, ABYSS_EDGES);
    api.worldLook(api, LOOK);
    upright(at).entrance(ARRIVAL.x, ARRIVAL.y, ARRIVAL.z);
}

enum int CLIMB_AWAY = 2;
enum uint CLIMB_RISE = 5;

Connection climbOf(const(void)* data) {
    return Connection.forced(Style.paired, Routing.routed, &pluginIn(data).connector);
}

void climbRig(const(Api)* api, Site site, const(void)* data) {
    Turtle at = Turtle(api, site);
    Connection climb = climbOf(data);
    Root root = Root(0, &pluginIn(data).canopy);
    api.rooted(api, api.horosphere(api, 0, HorosphereForm.terrain, WILD_TAG, null, null, 0));
    KindId kind = api.horosphere(api, 0, HorosphereForm.bare, CANOPY_TAG, &face, &root, Root.sizeof);
    api.tileReach(api, KindTag.of(CANOPY_TAG), REACH_ABOVE, REACH_BELOW);
    api.foot(api, CANOPY_TAG, &footTile, &climb, Connection.sizeof, spreadFor(climb));
    api.openHorosphere(api, at.forward(CLIMB_AWAY).site, kind, CLIMB_RISE);
    api.worldLook(api, LOOK);
}

void riserRig(const(Api)* api, Site site, const(void)* data) {
    world(api, site, data);
    Turtle at = Turtle(api, site);
    Connection climb = climbOf(data);
    KindId riser = api.horosphere(api, 0, HorosphereForm.terrain, WILD_TAG, null, null, 0);
    api.foot(api, WILD_TAG, &footTile, &climb, Connection.sizeof, spreadFor(climb));
    api.openHorosphere(api, at.forward(CLIMB_AWAY).site, riser, RISER_EDGES);
}

immutable Dependency[3] NEEDS = [dependencyOn(BASE), dependencyOn("horospheres"), dependencyOn("connector")];
immutable Manifest MANIFEST = Manifest("canopy", FIRST_VERSION, NEEDS[], null, &resolve, null, import("plugins/canopy/settings.conf"), import("plugins/canopy/canopy.decl"), import("plugins/canopy/canopy.content"), Plugin.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "canopy", "The canopy", &world);
    registry.addDebug(registry, "canopyclimb", "Climb to the canopy", &climbRig);
    registry.addDebug(registry, "canopyriser", "Climb from the canopy to a riser", &riserRig);
}
