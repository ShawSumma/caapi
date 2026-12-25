module plugins.canopy.plugin;

import contract.api : Declare, dataOf, entryOf;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.grounds : Thickness;
import contract.registry : Entered, Registry;
import contract.site : Site, SitePart;
import contract.tags : KindTag;
import plugins.canopy.canopy : ARRIVAL, CANOPY_TAG, Canopy, LOOK, RISER_EDGES, Root, declareCanopy, resolveCanopy;
import plugins.connector.connector : Connection, footTile, spreadFor;
import plugins.connector.settings : ConnectorMaterials = Materials, Routing, Style, connectorOf;
import plugins.grounds.grounds : WILD_TAG, declareWild;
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

void world(const(Declare)* declare, Site site, const(void)* data) {
    Turtle at = Turtle(&declare.api, site);
    declareCanopy(declare,Root(at.probeHash(SitePart.vertex), &pluginIn(data).canopy));
    declare.rooted(declare, CANOPY_TAG);
    declare.crust(declare, KindTag.init, Thickness.thick, CRUST_EDGES);
    declare.abyss(declare, KindTag.init, ABYSS_EDGES);
    declare.worldLook(declare, LOOK);
    upright(at).entrance(ARRIVAL.x, ARRIVAL.y, ARRIVAL.z);
}

enum int CLIMB_AWAY = 2;
enum uint CLIMB_RISE = 5;

Connection climbOf(const(void)* data) {
    return Connection.forced(Style.paired, Routing.routed, &pluginIn(data).connector);
}

void climbTo(const(Declare)* declare, Site site, KindTag kind, uint edges, const(void)* data) {
    Connection climb = climbOf(data);
    declare.foot(declare, kind, &footTile, &climb, Connection.sizeof, spreadFor(climb));
    declare.openHorosphere(declare, Turtle(&declare.api, site).forward(CLIMB_AWAY).site, kind, edges);
}

void climbRig(const(Declare)* declare, Site site, const(void)* data) {
    declareWild(declare, 0);
    declare.rooted(declare, WILD_TAG);
    declareCanopy(declare,Root(0, &pluginIn(data).canopy));
    climbTo(declare, site, CANOPY_TAG, CLIMB_RISE, data);
    declare.worldLook(declare, LOOK);
}

void riserRig(const(Declare)* declare, Site site, const(void)* data) {
    world(declare, site, data);
    declareWild(declare, 0);
    climbTo(declare, site, WILD_TAG, RISER_EDGES, data);
}

immutable Dependency[3] NEEDS = [dependencyOn(BASE), dependencyOn("grounds"), dependencyOn("connector")];
immutable Manifest MANIFEST = Manifest("canopy", FIRST_VERSION, NEEDS[], null, &resolve, null, import("plugins/canopy/settings.conf"), import("plugins/canopy/canopy.decl"), import("plugins/canopy/canopy.content"), Plugin.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "canopy", "Canopy", &world);
    registry.addDebug(registry, "canopyclimb", "Climb to the canopy", &climbRig);
    registry.addDebug(registry, "canopyriser", "Climb up from the canopy", &riserRig);
}
