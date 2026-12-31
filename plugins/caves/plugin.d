module plugins.caves.plugin;

import base.array : Array;
import base.flags : Flags;
import common.material : Material, Materials, Trait;
import common.worldgen.api : Api, Declare;
import common.worldgen.grounds : GroundKind, HorosphereForm;
import common.worldgen.site : Site, SitePart;
import common.worldgen.tags : KindTag, kindTag;
import common.worldgen.world : Entered, Parameter, World;
import plugins.caves.graph : Root;
import plugins.caves.routes : Entry, enter, entryNear, flightStops, mouthNear, route;
import plugins.caves.tables : CAVE_LAYER, Caves, Entrance, OPEN_UNDER;
import plugins.caves.tiles : layCaves, tile, underlie;
import plugins.earth.blocks : COPPER_DYE, PLAIN, solid;
import plugins.map.areas : AreaKind, addArea;
import plugins.session.plugin : PlaceGroups;
import plugins.turtle.turtle : Found, Turtle;

struct CaveGround {
}

struct WellRig {
}

enum KindTag CAVE_GROUND = kindTag!CaveGround;
enum KindTag WELL_RIG = kindTag!WellRig;
enum int WELL_RIG_EDGES = 3;
immutable string[2] MOUTH_KINDS = ["sinkhole", "tunnel"];
immutable Parameter[1] MOUTH_PARAMETERS = [Parameter("kind", MOUTH_KINDS[])];
static assert(MOUTH_KINDS.length == Entrance.max);

struct CaveBlocks {
    Material selenite;
    Material quartz;
    Material malachite;
    Material pyrite;
    Material fluorite;
    Material garnet;
    Material corundum;
}

CaveBlocks layCaveBlocks(ref Materials made) {
    enum Flags!Trait CRYSTAL = Flags!Trait.of(Trait.faceted);
    enum Flags!Trait LIT_CRYSTAL = Flags!Trait.of(Trait.faceted, Trait.glows);
    CaveBlocks blocks;
    blocks.selenite = made.solid("selenite", 0xb4e2e6, 0, PLAIN, CRYSTAL);
    blocks.quartz = made.solid("quartz", 0xe4e6ea, 0, PLAIN, CRYSTAL);
    blocks.malachite = made.solid("malachite", 0x1f8f66, 0, PLAIN, CRYSTAL);
    made.addDye(COPPER_DYE, blocks.malachite);
    blocks.pyrite = made.solid("pyrite", 0xc9ac52, 0, PLAIN, CRYSTAL);
    blocks.fluorite = made.solid("fluorite", 0x9a8fe0, 0, PLAIN, LIT_CRYSTAL);
    blocks.garnet = made.solid("garnet", 0x8a1f2e, 0, PLAIN, CRYSTAL);
    blocks.corundum = made.solid("corundum", 0x3a5cc0, 0, PLAIN, CRYSTAL);
    return blocks;
}

void addCaveAreas(ref Array!AreaKind kinds, ref const PlaceGroups places) {
    AreaKind caves = {title: "Caves", listed: places.buried.listed, under: CAVE_LAYER, sight: CAVE_LAYER};
    addArea(kinds, caves);
}

World undergroundWorld(const(Caves)* caves) {
    return World("underground", "Ground with caves", &underground, caves);
}

void addCaveScenes(ref Array!World scenes, const(Caves)* caves) {
    scenes.append(undergroundWorld(caves));
    scenes.append(World("mouth", "Cave entrances", &mouthRig, caves, MOUTH_PARAMETERS[]));
    scenes.append(World("wellstair", "Stairs down a shaft", &wellStair, caves));
}

World cavesWorld(const(Caves)* caves) {
    return World("caves", "Caves", &world, caves);
}

const(Caves)* cavesIn(const(Entered)* entered) {
    return cast(const(Caves)*) entered.state;
}

void caveGround(const(Declare)* declare, ref const Caves caves) {
    GroundKind kind = {tag: CAVE_GROUND, form: HorosphereForm.terrain};
    declare.horosphere(declare, &kind);
    declare.rooted(declare, CAVE_GROUND);
    layCaves(declare, caves, KindTag.init, OPEN_UNDER);
}

void world(const(Declare)* declare, Site site, const(Entered)* entered) {
    caveGround(declare, *cavesIn(entered));
    Root root = Root(cavesIn(entered));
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

void mouthRig(const(Declare)* declare, Site site, const(Entered)* entered) {
    Entrance kind = cast(Entrance)(entered.choices.picked[0] + Entrance.gully);
    caveGround(declare, *cavesIn(entered));
    Root root = Root(cavesIn(entered));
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

void underground(const(Declare)* declare, Site site, const(Entered)* entered) {
    underlie(declare, cavesIn(entered));
}

bool everyVertex(const(Api)* api, Site vertex, double rolled, const(void)* data) {
    return true;
}

void wellStair(const(Declare)* declare, Site site, const(Entered)* entered) {
    GroundKind kind = {tag: WELL_RIG, form: HorosphereForm.solid};
    declare.horosphere(declare, &kind);
    declare.rooted(declare, WELL_RIG);
    underlie(declare, cavesIn(entered));
    declare.portRule(declare, WELL_RIG, 1, &everyVertex, null, 0);
    flightStops(Turtle(&declare.api, site).forward(1).pitchDown(), WELL_RIG_EDGES);
}
