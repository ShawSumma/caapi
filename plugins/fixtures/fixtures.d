module plugins.fixtures.fixtures;

import contract.api : Api, Declare, dataOf;
import contract.binding : bound;
import contract.content : Content, stateOf;
import contract.grounds : Risen, Thickness, typedTile;
import contract.registry : Choices, Entered, Parameter;
import contract.site : Down, Site, SitePart, Span, Spot, Weight;
import contract.tags : KindTag, kindNamed;
import box = plugins.box.box;
import plugins.buildings.building : Plot, Spec, Traits;
import plugins.buildings.types : build;
import plugins.caves.tables : Caves, cavesOf;
import plugins.caves.tiles : underlie;
import plugins.connector.connector : Connection;
import plugins.connector.settings : Routing, Style;
import plugins.grounds.grounds : BACKROOMS_TAG, CITY_TAG, City, GroundTables, WILD_TAG, addCity, addKinds, resolveGrounds;
import layout = plugins.backrooms.layout;
import plugins.backrooms.rooms : MaybeLayer;
import plugins.turtle.turtle : FACE_CORNERS, Side, Turtle, boxOf, cornersOf, ownerAround;

enum uint RISE_EDGES = 2;
enum int CHAIN_EDGES = 4;
immutable Spot CHAIN_SPAWN = Spot(10, 0, 0);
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

immutable Shown[4] SHOWN = [Shown("buildings:brownstone", 5), Shown("buildings:tenement", 6), Shown("buildings:deco", 19), Shown("buildings:glass", 24)];

struct Fixtures {
    GroundTables groundTables;
    box.Palettes palettes;
    Caves caves;
    Traits[SHOWN.length] showcased;
}

void resolve(const(Content)* content, void* state) {
    Fixtures* fixtures = &stateOf!Fixtures(state);
    resolveGrounds(content, fixtures.groundTables);
    fixtures.palettes = box.palettesOf(content);
    fixtures.caves = cavesOf(content);
    foreach (index, ref shown; SHOWN) {
        fixtures.showcased[index] = content.bound!Traits(shown.type);
    }
}

const(Fixtures)* fixturesIn(const(void)* data) {
    return cast(const(Fixtures)*) dataOf!Entered(data).state;
}

enum KindTag CHAINED_CITY = kindNamed("fixtures:chained-city");

KindTag kindOf(Ground ground) {
    final switch (ground) {
        case Ground.plain:
        case Ground.wild:
            return WILD_TAG;
        case Ground.city:
            return CITY_TAG;
        case Ground.backrooms:
            return BACKROOMS_TAG;
    }
}

static assert(STAIR_STYLES.length == Style.max + 1);
static assert(STAIR_FROMS.length == Ground.max + 1);
static assert(STAIR_ONTOS.length == Ground.max);
static assert(STAIR_WAYS.length == Routing.max);

void stair(const(Declare)* declare, Site site, const(void)* data) {
    const(Fixtures)* fixtures = fixturesIn(data);
    Choices choices = dataOf!Entered(data).choices;
    Style style = cast(Style) choices.picked[0];
    Ground lower = cast(Ground) choices.picked[1];
    Ground upper = cast(Ground)(choices.picked[2] + 1);
    Routing way = cast(Routing)(choices.picked[3] + 1);
    Connection how = Connection.forced(style, way, &fixtures.groundTables.city.connector);
    addKinds(declare, 0, 0, &how, layout.Shaft.open, &fixtures.groundTables);
    if (lower != Ground.plain) {
        declare.rooted(declare, kindOf(lower));
    }
    declare.openHorosphere(declare, site, kindOf(upper), RISE_EDGES);
}

void chain(const(Declare)* declare, Site site, const(void)* data) {
    const(Fixtures)* fixtures = fixturesIn(data);
    const(GroundTables)* tables = &fixtures.groundTables;
    Connection unrouted = Connection.forced(Style.tower, Routing.unrouted, &tables.city.connector);
    City routed = City(Connection.forced(Style.tower, Routing.routed, &tables.city.connector), &tables.city);
    addKinds(declare, 0, 0, &unrouted, layout.Shaft.open, tables);
    addCity(declare, CHAINED_CITY, 0, routed);
    declare.openHorosphere(declare, site, CITY_TAG, RISE_EDGES);
    Turtle along = Turtle(&declare.api, site).pitchUp().forward(RISE_EDGES).pitchUp().forward(CHAIN_EDGES);
    declare.openHorosphere(declare, along.site, CHAINED_CITY, RISE_EDGES);
    along.pitchDown().entrance(CHAIN_SPAWN.x, CHAIN_SPAWN.y, CHAIN_SPAWN.z);
}

void forcedStair(const(Declare)* declare, Site site, uint upper, const(void)* data) {
    Turtle at = Turtle(&declare.api, site);
    Turtle stairs = at.forward(1).right();
    layout.ForcedStair forced = layout.ForcedStair(stairs.probeHash(SitePart.vertex), stairs.probeHash(SitePart.face), MaybeLayer.of(upper));
    layout.Root root = layout.Root(at.probeHash(SitePart.vertex), layout.Shaft.none, Routing.routed, forced, &fixturesIn(data).groundTables.backrooms);
    declare.tile(declare, &typedTile!(layout.tile, layout.Root), &root, layout.Root.sizeof);
}

void basement(const(Declare)* declare, Site site, const(void)* data) {
    forcedStair(declare, site, HOUSE_FLOOR, data);
}

void backroomsStairs(const(Declare)* declare, Site site, const(void)* data) {
    forcedStair(declare, site, TOP_FLOOR, data);
}

void showcase(const(Api)* api, Site site, const(void)* data) {
    const(Fixtures)* fixtures = fixturesIn(data);
    Turtle[FACE_CORNERS] corners = cornersOf(Turtle(api, site));
    Span side = Span(corners[0].column().low + SHOWCASE_FRONT, corners[0].column().high - SHOWCASE_FRONT);
    foreach (index, ref shown; SHOWN) {
        const(Traits)* traits = &fixtures.showcased[index];
        Spec spec = {stories: shown.stories, story: traits.story, palette: traits.palettes.items[0], plot: Plot(side, side, Side.yHigh), seed: corners[index + 1].probeHash(SitePart.vertex), materials: &fixtures.groundTables.city.buildings};
        build(*traits, corners[index + 1], spec);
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

void abyss(const(Declare)* declare, Site site, const(void)* data) {
    declare.crust(declare, KindTag.init, Thickness.thick, ABYSS_CRUST);
    declare.abyss(declare, KindTag.init, ABYSS_DEPTH);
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

void everyPort(const(Declare)* declare, Site site, const(void)* data) {
    underlie(declare, &fixturesIn(data).caves);
    declare.portRule(declare, KindTag.init, 1, &everyVertex, null, 0);
}

bool facedVertex(const(Api)* api, Site vertex, double rolled, const(void)* data) {
    return ownerAround(Turtle(api, vertex)).probeHash(SitePart.face) % 2 == 0;
}

void facedPort(const(Declare)* declare, Site site, const(void)* data) {
    underlie(declare, &fixturesIn(data).caves);
    declare.portRule(declare, KindTag.init, 1, &facedVertex, null, 0);
}

bool rolledVertex(const(Api)* api, Site vertex, double rolled, const(void)* data) {
    return api.pick(api, 2) == 0;
}

void rolledPort(const(Declare)* declare, Site site, const(void)* data) {
    underlie(declare, &fixturesIn(data).caves);
    declare.portRule(declare, KindTag.init, 1, &rolledVertex, null, 0);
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

void twoEdges(const(Declare)* declare, Site site, const(void)* data) {
    const(Caves)* caves = &fixturesIn(data).caves;
    declare.tileEdges(declare, &markStair, &caves, caves.sizeof);
    declare.tileEdges(declare, &markLining, &caves, caves.sizeof);
}

void markVertex(const(Api)* api, Site vertex, const(Risen)* risen, const(void)* data) {
    Turtle(api, vertex).pitchUp().paint(cavesIn(data).materials.stair, boxOf(Span(0, 0), Span(0, 0), Span(0, VERTEX_MARK_CELLS - 1)));
}

void vertexMarks(const(Declare)* declare, Site site, const(void)* data) {
    const(Caves)* caves = &fixturesIn(data).caves;
    declare.tileVertices(declare, &markVertex, &caves, caves.sizeof);
}

void overreach(const(Declare)* declare, Site site, const(void)* data) {
    const(Caves)* caves = &fixturesIn(data).caves;
    declare.tile(declare, &mast, &caves, caves.sizeof);
    declare.tileReach(declare, KindTag.init, MAST_REACH, 0);
}
