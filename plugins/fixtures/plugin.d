module plugins.fixtures.plugin;

import contract.api : Api, dataOf, entryOf;
import contract.binding : bound;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.grounds : HorosphereForm, KindId, Risen, typedTile;
import contract.registry : Choices, Entered, Parameter, Registry;
import contract.site : Down, Site, SitePart, Span, Spot, Weight;
import contract.tags : KindTag;
import box = plugins.box.box;
import plugins.buildings.building : BuildingMaterials = Materials, Bound, Lot, Lots, Side, Spec, Traits;
import plugins.buildings.types : build;
import plugins.caves.tables : Caves, cavesOf;
import plugins.caves.tiles : underlie;
import plugins.connector.connector : Connection;
import plugins.connector.settings : Routing, Style;
import plugins.horospheres.horospheres : CITY_TAG, City, Horospheres, Kinds, addKinds, cityTile, resolveHorospheres;
import layout = plugins.rooms.layout;
import plugins.rooms.rooms : MaybeLayer;
import plugins.turtle.turtle : Turtle, boxOf, cornersOf, ownerAround;

enum uint RISE_EDGES = 2;
enum int CHAIN_EDGES = 4;
immutable Spot CHAIN_SPAWN = Spot(0, 4, 0);
immutable string[6] STAIR_STYLES = ["tower", "spiral", "straight", "hall", "hidden", "paired"];
immutable string[4] STAIR_FROMS = ["plain", "wild", "city", "backrooms"];
immutable string[3] STAIR_ONTOS = ["wild", "city", "backrooms"];
immutable string[2] STAIR_WAYS = ["one-way", "round-trip"];
immutable Parameter[4] STAIR_PARAMETERS = [Parameter("style", STAIR_STYLES[]), Parameter("from", STAIR_FROMS[]), Parameter("to", STAIR_ONTOS[]), Parameter("route", STAIR_WAYS[])];
enum uint HOUSE_FLOOR = 1;
enum uint TOP_FLOOR = 0;
enum int SHOWCASE_FRONT = 4;
enum double ABYSS_CRUST = 1;
enum double ABYSS_DEPTH = 3;

enum Ground : ubyte {
    plain,
    wild,
    city,
    backrooms,
}

struct Shown {
    string type;
    int stories;
}

immutable Shown[4] SHOWN = [Shown("buildings:brownstone", 5), Shown("buildings:tenement", 8), Shown("buildings:deco", 24), Shown("buildings:glass", 30)];

struct Fixtures {
    Horospheres horospheres;
    box.Palettes palettes;
    Caves caves;
    Traits[SHOWN.length] showcased;
}

void resolve(const(Content)* content, void* state) {
    Fixtures* fixtures = &stateOf!Fixtures(state);
    resolveHorospheres(content, fixtures.horospheres);
    fixtures.palettes = box.palettesOf(content);
    fixtures.caves = cavesOf(content);
    foreach (index, ref shown; SHOWN) {
        fixtures.showcased[index] = content.bound!Traits(shown.type);
    }
}

const(Fixtures)* fixturesIn(const(void)* data) {
    return cast(const(Fixtures)*) dataOf!Entered(data).state;
}

KindId kindOf(Kinds kinds, Ground ground) {
    final switch (ground) {
        case Ground.plain:
        case Ground.wild:
            return kinds.wild;
        case Ground.city:
            return kinds.city;
        case Ground.backrooms:
            return kinds.backrooms;
    }
}

static assert(STAIR_STYLES.length == Style.max + 1);
static assert(STAIR_FROMS.length == Ground.max + 1);
static assert(STAIR_ONTOS.length == Ground.max);
static assert(STAIR_WAYS.length == Routing.max);

void stair(const(Api)* api, Site site, const(void)* data) {
    const(Fixtures)* fixtures = fixturesIn(data);
    Choices choices = dataOf!Entered(data).choices;
    Style style = cast(Style) choices.picked[0];
    Ground lower = cast(Ground) choices.picked[1];
    Ground upper = cast(Ground)(choices.picked[2] + 1);
    Routing way = cast(Routing)(choices.picked[3] + 1);
    Connection how = Connection.forced(style, way, &fixtures.horospheres.city.connector);
    Kinds kinds = addKinds(api, 0, 0, &how, layout.Shaft.open, &fixtures.horospheres);
    if (lower != Ground.plain) {
        api.rooted(api, kindOf(kinds, lower));
    }
    api.openHorosphere(api, site, kindOf(kinds, upper), RISE_EDGES);
}

void chain(const(Api)* api, Site site, const(void)* data) {
    const(Fixtures)* fixtures = fixturesIn(data);
    const(Horospheres)* horospheres = &fixtures.horospheres;
    Connection unrouted = Connection.forced(Style.tower, Routing.unrouted, &horospheres.city.connector);
    City routed = City(Connection.forced(Style.tower, Routing.routed, &horospheres.city.connector), &horospheres.city);
    Kinds kinds = addKinds(api, 0, 0, &unrouted, layout.Shaft.open, horospheres);
    KindId upper = api.horosphere(api, 0, HorosphereForm.solid, CITY_TAG, &typedTile!(cityTile, City), &routed, City.sizeof);
    api.openHorosphere(api, site, kinds.city, RISE_EDGES);
    Turtle along = Turtle(api, site).pitchUp().forward(RISE_EDGES).pitchUp().forward(CHAIN_EDGES);
    api.openHorosphere(api, along.site, upper, RISE_EDGES);
    along.entrance(CHAIN_SPAWN.x, CHAIN_SPAWN.y, CHAIN_SPAWN.z);
}

void forcedStair(const(Api)* api, Site site, uint upper, const(void)* data) {
    Turtle at = Turtle(api, site);
    Turtle stairs = at.forward(1).right();
    layout.ForcedStair forced = layout.ForcedStair(stairs.probeHash(SitePart.vertex), stairs.probeHash(SitePart.face), MaybeLayer.of(upper));
    layout.Root root = layout.Root(at.probeHash(SitePart.vertex), layout.Shaft.none, Routing.routed, forced, &fixturesIn(data).horospheres.backrooms);
    api.tile(api, &typedTile!(layout.tile, layout.Root), &root, layout.Root.sizeof);
}

void basement(const(Api)* api, Site site, const(void)* data) {
    forcedStair(api, site, HOUSE_FLOOR, data);
}

void backroomsStairs(const(Api)* api, Site site, const(void)* data) {
    forcedStair(api, site, TOP_FLOOR, data);
}

Turtle show(Turtle quarter, ref const Traits traits, int stories, const(BuildingMaterials)* materials) {
    Lot lot;
    lot.site = quarter;
    lot.bounds = [Bound.street, Bound.street, Bound.lot, Bound.lot];
    lot.front = Side.yLow;
    Lots lots;
    lots.add(lot);
    Spec spec = {stories: stories, palette: traits.palettes.items[0], front: SHOWCASE_FRONT, materials: materials};
    build(traits, lots, spec);
    return quarter.right();
}

void showcase(const(Api)* api, Site site, const(void)* data) {
    const(Fixtures)* fixtures = fixturesIn(data);
    Turtle quarter = Turtle(api, site);
    foreach (index, ref shown; SHOWN) {
        quarter = show(quarter, fixtures.showcased[index], shown.stories, &fixtures.horospheres.city.buildings);
    }
}

void hut(Turtle site, ref const box.Palettes palettes) {
    Turtle tower = site.pitchUp();
    box.hut(tower, palettes);
    box.stairRoute(tower, 0, box.HUT_TOP);
    tower.entrance(-box.HALF_WIDTH, 0, 1);
}

void hamlet(const(Api)* api, Site site, const(void)* data) {
    foreach (corner; cornersOf(Turtle(api, site))) {
        hut(corner, fixturesIn(data).palettes);
    }
}

void abyss(const(Api)* api, Site site, const(void)* data) {
    api.crust(api, KindTag.init, ABYSS_CRUST);
    api.abyss(api, KindTag.init, ABYSS_DEPTH);
}

enum int BACKGROWTH_AWAY = 2;

const(box.Palettes)* palettesIn(const(void)* data) {
    return dataOf!(const(box.Palettes)*)(data);
}

void paintsBack(const(Api)* api, Site site, const(void)* data) {
    Turtle at = Turtle(api, site);
    at.paint(palettesIn(data).timber.wall, boxOf(Span(0, 0), Span(0, 0), Span(-2 * at.edgeCells(), -1)));
}

void backgrowth(const(Api)* api, Site site, const(void)* data) {
    const(box.Palettes)* palettes = &fixturesIn(data).palettes;
    Turtle ahead = Turtle(api, site).forward(BACKGROWTH_AWAY);
    if (!ahead.grow(&paintsBack, &palettes, palettes.sizeof)) {
        ahead.fail("the rig could not grow its structure");
    }
}

enum int COUSINS_AWAY = 10;
enum int COUSINS_APART = 8;
enum int COUSINS_SHARED = 2;

void cousinGrown(const(Api)* api, Site site, const(void)* data) {
    Turtle at = Turtle(api, site);
    Span column = at.column();
    Span ahead = Span(0, COUSINS_APART * at.edgeCells() - 1);
    at.paint(palettesIn(data).timber.wall, boxOf(column, column, ahead));
    at.zone(boxOf(column, column, ahead), Down.yLow, Weight(0.5, 0.5));
}

void cousinPlaced(const(Api)* api, Site site, const(void)* data) {
    Turtle at = Turtle(api, site);
    Span column = at.column();
    Span back = Span(-COUSINS_SHARED * at.edgeCells(), -1);
    at.paint(palettesIn(data).lamp, boxOf(column, column, back));
    at.zone(boxOf(column, column, back), Down.yLow, Weight(1.5, 1.5));
}

void cousins(const(Api)* api, Site site, const(void)* data) {
    const(box.Palettes)* palettes = &fixturesIn(data).palettes;
    Turtle near = Turtle(api, site).forward(COUSINS_AWAY);
    if (!near.grow(&cousinGrown, &palettes, palettes.sizeof)) {
        near.fail("the rig could not grow its structure");
    }
    near.forward(COUSINS_APART).place(&cousinPlaced, &palettes, palettes.sizeof);
}

enum int ZONE_LENGTH = 24;
enum int WEIGHT_WALL = 2;
immutable Spot WEIGHTS_SPAWN = Spot(0, 3, 3);
immutable Weight[4] LEVEL_ZONES = [Weight(0.5, 0.5), Weight(1.4, 1.4), Weight(2, 2), Weight(1, 1.4)];

void weights(const(Api)* api, Site site, const(void)* data) {
    Turtle along = Turtle(api, site);
    Span column = along.column();
    Span across = Span(column.low, column.high);
    Span above = Span(0, column.high);
    foreach (index, weight; LEVEL_ZONES) {
        int start = cast(int) index * ZONE_LENGTH;
        along.spinZone(boxOf(across, above, Span(start, start + ZONE_LENGTH - 1)), Down.yLow, weight);
    }
    int start = cast(int) LEVEL_ZONES.length * ZONE_LENGTH;
    Span last = Span(start, start + ZONE_LENGTH - 1);
    along.zone(boxOf(across, above, last), Down.xLow, Weight(1, 1));
    along.paint(fixturesIn(data).palettes.timber.wall, boxOf(Span(column.low, column.low + WEIGHT_WALL - 1), above, last));
    along.entrance(WEIGHTS_SPAWN.x, WEIGHTS_SPAWN.y, WEIGHTS_SPAWN.z);
}

enum Span INLAY_ACROSS = Span(-2, 1);
enum Span INLAY_HEIGHTS = Span(-3, 3);
enum Span MAST_ACROSS = Span(0, 3);
enum double MAST_REACH = 6;
enum int MAST_EDGES = 4;
enum int VERTEX_MARK_CELLS = 4;

bool everyVertex(const(Api)* api, Site vertex, double rolled, const(void)* data) {
    return true;
}

void everyPort(const(Api)* api, Site site, const(void)* data) {
    underlie(api, &fixturesIn(data).caves);
    api.portRule(api, KindTag.init, 1, &everyVertex, null, 0);
}

bool facedVertex(const(Api)* api, Site vertex, double rolled, const(void)* data) {
    return ownerAround(Turtle(api, vertex)).probeHash(SitePart.face) % 2 == 0;
}

void facedPort(const(Api)* api, Site site, const(void)* data) {
    underlie(api, &fixturesIn(data).caves);
    api.portRule(api, KindTag.init, 1, &facedVertex, null, 0);
}

bool rolledVertex(const(Api)* api, Site vertex, double rolled, const(void)* data) {
    return api.pick(api, 2) == 0;
}

void rolledPort(const(Api)* api, Site site, const(void)* data) {
    underlie(api, &fixturesIn(data).caves);
    api.portRule(api, KindTag.init, 1, &rolledVertex, null, 0);
}

const(Caves)* cavesIn(const(void)* data) {
    return dataOf!(const(Caves)*)(data);
}

void inlay(const(Api)* api, Site site, const(void)* data) {
    Turtle(api, site).pitchUp().replace(fixturesIn(data).caves.materials.stair, boxOf(INLAY_ACROSS, INLAY_ACROSS, INLAY_HEIGHTS));
}

void mast(const(Api)* api, Site face, const(Risen)* risen, const(void)* data) {
    Turtle(api, face).pitchUp().paint(cavesIn(data).materials.stair, boxOf(MAST_ACROSS, MAST_ACROSS, Span(0, MAST_EDGES * api.edgeCells(api))));
}

void markStair(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle(api, site).paint(cavesIn(data).materials.stair, boxOf(Span(0, 0), Span(0, 0), Span(0, 0)));
}

void markLining(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle(api, site).paint(cavesIn(data).materials.lining, boxOf(Span(1, 1), Span(0, 0), Span(0, 0)));
}

void twoEdges(const(Api)* api, Site site, const(void)* data) {
    const(Caves)* caves = &fixturesIn(data).caves;
    api.tileEdges(api, &markStair, &caves, caves.sizeof);
    api.tileEdges(api, &markLining, &caves, caves.sizeof);
}

void markVertex(const(Api)* api, Site vertex, const(Risen)* risen, const(void)* data) {
    Turtle(api, vertex).pitchUp().paint(cavesIn(data).materials.stair, boxOf(Span(0, 0), Span(0, 0), Span(0, VERTEX_MARK_CELLS - 1)));
}

void vertexMarks(const(Api)* api, Site site, const(void)* data) {
    const(Caves)* caves = &fixturesIn(data).caves;
    api.tileVertices(api, &markVertex, &caves, caves.sizeof);
}

void overreach(const(Api)* api, Site site, const(void)* data) {
    const(Caves)* caves = &fixturesIn(data).caves;
    api.tile(api, &mast, &caves, caves.sizeof);
    api.tileReach(api, KindTag.init, MAST_REACH, 0);
}

immutable Dependency[8] NEEDS = [dependencyOn(BASE), dependencyOn("buildings"), dependencyOn("connector"), dependencyOn("blocks"), dependencyOn("rooms"), dependencyOn("horospheres"), dependencyOn("box"), dependencyOn("caves")];
immutable Manifest MANIFEST = Manifest("fixtures", FIRST_VERSION, NEEDS[], null, &resolve, null, null, null, null, Fixtures.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addParametric(registry, "stair", "Stairs", &stair, STAIR_PARAMETERS[]);
    registry.addDebug(registry, "chain", "City chain", &chain);
    registry.addDebug(registry, "basement", "Basement stair", &basement);
    registry.addDebug(registry, "backroomsstairs", "Room stairs", &backroomsStairs);
    registry.addDebug(registry, "showcase", "Buildings", &showcase);
    registry.addDebug(registry, "hamlet", "Hamlet", &hamlet);
    registry.addDebug(registry, "abyss", "Abyss", &abyss);
    registry.addDebug(registry, "weights", "Weights", &weights);
    registry.addRefused(registry, "backgrowth", &backgrowth);
    registry.addDebug(registry, "cousins", "Grown on placed", &cousins);
    registry.addDebug(registry, "inlay", "Inlaid stair", &inlay);
    registry.addDebug(registry, "everyport", "Every well", &everyPort);
    registry.addRefused(registry, "rolledport", &rolledPort);
    registry.addDebug(registry, "facedport", "Wells by face", &facedPort);
    registry.addRefused(registry, "overreach", &overreach);
    registry.addDebug(registry, "twoedges", "Two edge tiles", &twoEdges);
    registry.addDebug(registry, "vertexmarks", "Vertex marks", &vertexMarks);
}
