module check.scenes;

import caapi.content : Content;
import common.material : Material;
import common.worldgen.api : Api, Declare, dataOf;
import common.worldgen.grounds : GroundKind, HorosphereForm, Risen, Thickness, typedTile;
import common.worldgen.site : Down, Pull, Site, SitePart, Span, Spin, Weight;
import common.worldgen.tags : KindTag, kindTag;
import common.worldgen.world : Entered, World;
import plugins.backrooms.layout : BackroomsRoot = Root, ForcedStair, Shaft, backroomsTile = tile;
import plugins.backrooms.rooms : Backrooms, MaybeLayer;
import plugins.base.blocks : BaseBlocks;
import plugins.blocks.blocks : Blocks;
import plugins.caves.graph : Bed, Memo, Root, Vertex, entranceOf, vertexAt;
import plugins.caves.routes : Entry, entryAt, route;
import plugins.caves.tables : Entrance, MOST_ADIT_SITES;
import plugins.connector.connector : Connection;
import plugins.connector.settings : Routing, Style;
import plugins.grounds.grounds : City, GroundTables, addKinds, cityTile, declareBackrooms, declareCity;
import plugins.grounds.tags : BACKROOMS, CITY;
import plugins.turtle.turtle : Found, Turtle, at, boxOf, cornersOf, laidFlat, reversed, upright;
import plugins.worlds.plugin : worldsWorld;
import plugins.worlds.tuning : Worlds;

enum KindTag PLAIN = KindTag.init;
enum uint RISEN_EDGES = 2;

struct Stairs {
    Style style;
    KindTag lower;
    KindTag upper;
    Routing routing;
}

struct StairScene {
    Stairs stairs;
    const(GroundTables)* grounds;
}

StairScene stairSceneOf(ref const Content content, Stairs stairs) {
    return StairScene(stairs, &content.places.worlds.groundTables);
}

World stairWorld(const(StairScene)* scene) {
    return World("stair", "Stair", &enterStairs, scene);
}

enum int ZONE_CELLS = 24;
enum uint ZONE_COUNT = 5;
enum uint SPUN_ZONE = 1;
enum uint SIDEWAYS_ZONE = 4;
enum int ZONE_TALL = 11;
enum Span ZONE_ACROSS = Span(-8, 7);
enum Span ZONE_WALL = Span(-10, -9);
immutable Pull[ZONE_COUNT] ZONE_PULLS = [
    Pull(Down.yLow, Weight(0.5, 0.5)),
    SPUN_ZONE: Pull(Down.yLow, Weight(1.4, 1.4), Spin.spinning),
    Pull(Down.yLow, Weight(2, 2)),
    Pull(Down.yLow, Weight(1, 1.4)),
    SIDEWAYS_ZONE: Pull(Down.xLow, Weight(1, 1)),
];

World weightWorld(const(BaseBlocks)* base) {
    return World("weights", "Weights", &enterWeights, base);
}

void enterWeights(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(BaseBlocks)* base = cast(const(BaseBlocks)*) entered.state;
    Turtle start = Turtle(&declare.api, site);
    foreach (edge; 0 .. ZONE_COUNT) {
        declare.flatten(declare, start.forward(edge).site);
    }
    Span along = Span(0, ZONE_COUNT * ZONE_CELLS - 1);
    start.paint(Material.none, boxOf(ZONE_ACROSS, Span(0, ZONE_TALL), along));
    start.paint(base.concrete, boxOf(ZONE_ACROSS, at(-1), along));
    foreach (index, pull; ZONE_PULLS) {
        Span cells = Span(cast(int) index * ZONE_CELLS, (cast(int) index + 1) * ZONE_CELLS - 1);
        declare.api.zone(&declare.api, start.site, boxOf(ZONE_ACROSS, Span(-1, ZONE_TALL), cells), pull);
    }
    Span sideways = Span(SIDEWAYS_ZONE * ZONE_CELLS, (SIDEWAYS_ZONE + 1) * ZONE_CELLS - 1);
    start.paint(base.concrete, boxOf(ZONE_WALL, Span(-1, ZONE_TALL), sideways));
}

enum double ABYSS_CRUST_EDGES = 1;
enum double ABYSS_EDGES = 4;

struct AbyssGround {
}

World abyssWorld() {
    return World("abyss", "Abyss", &enterAbyss, null);
}

void enterAbyss(const(Declare)* declare, Site site, const(Entered)* entered) {
    GroundKind land = {tag: kindTag!AbyssGround, form: HorosphereForm.terrain};
    declare.horosphere(declare, &land);
    declare.rooted(declare, land.tag);
    declare.crust(declare, KindTag.init, Thickness.thick, ABYSS_CRUST_EDGES);
    declare.abyss(declare, KindTag.init, ABYSS_EDGES);
}

World wayInWorld(const(Worlds)* worlds) {
    return World("wayin", "Way in", &enterWayIn, worlds);
}

void enterWayIn(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(Worlds)* worlds = cast(const(Worlds)*) entered.state;
    worldsWorld(worlds).enter(declare, site, entered);
    Root root = Root(worlds.built.caves);
    Turtle start = Turtle(&declare.api, site);
    Entry entry = sinkholeNear!isAnyEntry(start, root);
    if (entry.found == Found.none) {
        start.fail("no sinkhole near the start opens into a branching cave");
    } else {
        route(entry, root);
    }
}

bool isSinkhole(Turtle frame, ref const Root root) {
    Memo memo;
    Bed bed = Bed.ofSurface(&root, &memo);
    Vertex at = vertexAt(frame, frame.openPen());
    return entranceOf(at, bed) == Entrance.gully;
}

bool isAnyEntry(ref const Entry entry) {
    return true;
}

Entry sinkholeNear(alias isWanted)(Turtle start, ref const Root root) {
    Turtle[MOST_ADIT_SITES] sites;
    sites[0] = start;
    uint count = 1;
    uint next = 0;
    Entry found;
    while (found.found == Found.none && next < count) {
        if (isSinkhole(sites[next], root)) {
            found = entryAt(sites[next], root);
            if (found.found == Found.some && !isWanted(found)) {
                found.found = Found.none;
            }
        }
        if (count + 3 <= MOST_ADIT_SITES) {
            Turtle ahead = sites[next].forward(1);
            sites[count] = ahead;
            sites[count + 1] = ahead.left();
            sites[count + 2] = ahead.right();
            count += 3;
        }
        next += 1;
    }
    return found;
}

struct MarkedGround {
}

World twoEdgesWorld(const(BaseBlocks)* base) {
    return World("twoedges", "Two edges", &enterTwoEdges, base);
}

void enterTwoEdges(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(BaseBlocks)* base = cast(const(BaseBlocks)*) entered.state;
    GroundKind land = {tag: kindTag!MarkedGround, form: HorosphereForm.terrain};
    declare.horosphere(declare, &land);
    declare.rooted(declare, land.tag);
    declare.tileEdges(declare, &markEdge!(-1), &base.limestone, Material.sizeof);
    declare.tileEdges(declare, &markEdge!1, &base.firedBrick, Material.sizeof);
}

void markEdge(int aside)(const(Api)* api, Site edge, const(Risen)* risen, const(void)* data) {
    Turtle(api, edge).paint(dataOf!Material(data), boxOf(at(aside), at(0), at(0)));
}

enum int CHAIN_APART = 3;
enum float CHAIN_START = 9;

struct ChainedCities {
    City first;
    City second;
}

void chainedTile(const(Api)* api, Site face, ref const Risen risen, ref const ChainedCities cities) {
    if (risen.lower == CITY) {
        cityTile(api, face, risen, cities.second);
    } else {
        cityTile(api, face, risen, cities.first);
    }
}

World chainWorld(const(Blocks)* city) {
    return World("chain", "Chain", &enterChain, city);
}

void enterChain(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(Blocks)* city = cast(const(Blocks)*) entered.state;
    ChainedCities cities;
    cities.first = City(Connection.forced(Style.tower, Routing.unrouted, &city.connector), city);
    cities.second = City(Connection.forced(Style.tower, Routing.routed, &city.connector), city);
    declareCity(declare, CITY, 0, &typedTile!(chainedTile, ChainedCities), cities, city);
    declare.openHorosphere(declare, site, CITY, RISEN_EDGES);
    Turtle over = laidFlat(reversed(upright(Turtle(&declare.api, site)).forward(RISEN_EDGES)).rollRight());
    Turtle second = over.forward(CHAIN_APART);
    declare.openHorosphere(declare, second.site, CITY, RISEN_EDGES);
    upright(second).entrance(CHAIN_START, CHAIN_START, 0);
}

enum uint STAIR_CORNER = 2;

struct BackroomsStairs {
    const(Backrooms)* tables;
    uint upper;
}

World backroomsStairWorld(const(BackroomsStairs)* stairs) {
    return World("backroomsstairs", "Stairs in the backrooms", &enterBackroomsStairs, stairs);
}

void enterBackroomsStairs(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(BackroomsStairs)* stairs = cast(const(BackroomsStairs)*) entered.state;
    Turtle start = Turtle(&declare.api, site);
    Turtle corner = cornersOf(start)[STAIR_CORNER];
    BackroomsRoot root;
    root.vertex = start.probeHash(SitePart.vertex);
    root.routing = Routing.routed;
    root.forced = ForcedStair(corner.probeHash(SitePart.vertex), corner.probeHash(SitePart.face), MaybeLayer.of(stairs.upper));
    root.tables = stairs.tables;
    declareBackrooms(declare, 0, &typedTile!(backroomsTile, BackroomsRoot), root, stairs.tables);
    declare.rooted(declare, BACKROOMS);
}

void enterStairs(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(StairScene)* scene = cast(const(StairScene)*) entered.state;
    Connection how = Connection.forced(scene.stairs.style, scene.stairs.routing, &scene.grounds.city.connector);
    addKinds(declare, 0, 0, &how, Shaft.open, scene.grounds);
    if (scene.stairs.lower.exists) {
        declare.rooted(declare, scene.stairs.lower);
    }
    declare.openHorosphere(declare, site, scene.stairs.upper, RISEN_EDGES);
}
