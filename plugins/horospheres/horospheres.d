module plugins.horospheres.horospheres;

import contract.api : Api;
import contract.content : Content;
import contract.grounds : Heights, HorosphereForm, KindId, Risen, typedTile;
import contract.site : Site, SitePart;
import contract.tags : KindTag, tagNamed;
import blocks = plugins.blocks.blocks;
import plugins.blocks.tiles : tileAt;
import plugins.connector.connector : Connection, footTile, spreadFor;
import plugins.connector.flight : footSpread;
import plugins.horospheres.tree : Mode, Trunk, TreeMaterials = Materials, growthOf, segment, treeOf;
import layout = plugins.rooms.layout;
import plugins.rooms.rooms : Backrooms;
import plugins.turtle.turtle : SKY_LOOK, Turtle;

struct Horospheres {
    blocks.Blocks city;
    Backrooms backrooms;
    TreeMaterials tree;
}

void resolveHorospheres(const(Content)* content, ref Horospheres tables) {
    blocks.resolveBlocks(content, tables.city);
    layout.resolveRooms(content, tables.backrooms);
    tables.tree = treeOf(content);
}

enum uint WILD_TAG = tagNamed("horospheres:wild");
enum string CITY_KIND = "horospheres:city";
enum string BACKROOMS_KIND = "horospheres:backrooms";
enum uint CITY_TAG = tagNamed(CITY_KIND);
enum uint BACKROOMS_TAG = tagNamed(BACKROOMS_KIND);
enum uint TREE_TAG = tagNamed("horospheres:tree");

struct Kinds {
    KindId wild;
    KindId city;
    KindId backrooms;
    KindId tree;
}

enum string CITY_LOOK = "horospheres:city";
enum string BACKROOMS_LOOK = "horospheres:backrooms";

enum Heights WILD_HEIGHTS = Heights(-double.infinity, double.infinity, 1.5);
enum Heights CITY_HEIGHTS = Heights(-double.infinity, 1.5, 1.4);
enum Heights BACKROOMS_HEIGHTS = Heights(0.0, double.infinity, 1.1);
enum Heights TREE_HEIGHTS = Heights(-double.infinity, 1.5);

struct City {
    Connection how;
    const(blocks.Blocks)* tables;
}

void cityTile(const(Api)* api, Site face, ref const Risen risen, ref const City city) {
    blocks.Root root = blocks.Root(0, 0, Risen.init, city.how, 0, city.tables, &city.tables.tuning);
    if (risen.hasRisen) {
        root = blocks.risenRootAt(Turtle(api, risen.foot), risen, risen.tag.value, city.how, city.tables);
    }
    tileAt(Turtle(api, face), root);
}

struct Rooms {
    Connection how;
    layout.Shaft shaft;
    const(Backrooms)* tables;
}

void backroomsTile(const(Api)* api, Site face, ref const Risen risen, ref const Rooms rooms) {
    Turtle at = Turtle(api, face);
    layout.Root root;
    root.tables = rooms.tables;
    if (risen.hasRisen) {
        root.vertex = Turtle(api, risen.foot).probeHash(SitePart.vertex);
        root.shaft = rooms.shaft;
    }
    layout.tileAt(at, root);
}

void treeTile(const(Api)* api, Site base, ref const Risen risen, ref const TreeMaterials tree) {
    segment!(Mode.paint)(Turtle(api, base), risen.segment, growthOf(api, risen, tree), Trunk.bare, 0, null, null);
}

Kinds addKinds(const(Api)* api, double odds, double treeOdds, const(Connection)* how, layout.Shaft backroomsShaft, const(Horospheres)* tables) {
    Kinds kinds;
    City city = City(*how, &tables.city);
    Rooms rooms = Rooms(*how, backroomsShaft, &tables.backrooms);
    const(blocks.Blocks)* streets = &tables.city;
    const(Backrooms)* backrooms = &tables.backrooms;
    kinds.wild = api.horosphere(api, odds, HorosphereForm.terrain, WILD_TAG, null, null, 0);
    kinds.city = api.horosphere(api, odds, HorosphereForm.solid, CITY_TAG, &typedTile!(cityTile, City), &city, City.sizeof);
    kinds.backrooms = api.horosphere(api, odds, HorosphereForm.solid, BACKROOMS_TAG, &typedTile!(backroomsTile, Rooms), &rooms, Rooms.sizeof);
    kinds.tree = api.horosphere(api, treeOdds, HorosphereForm.upright, TREE_TAG, &typedTile!(treeTile, TreeMaterials), &tables.tree, TreeMaterials.sizeof);
    api.foot(api, WILD_TAG, &footTile, how, Connection.sizeof, footSpread());
    api.foot(api, BACKROOMS_TAG, &footTile, how, Connection.sizeof, spreadFor(*how));
    api.portRule(api, KindTag.of(CITY_TAG), blocks.mostPortShare(tables.city.zoning), &blocks.portAt, &streets, streets.sizeof);
    api.portRule(api, KindTag.of(BACKROOMS_TAG), layout.mostWellShare(tables.backrooms), &layout.portAt, &backrooms, backrooms.sizeof);
    api.tileReach(api, KindTag.of(BACKROOMS_TAG), layout.reachAbove(tables.backrooms), layout.reachBelow(tables.backrooms));
    api.heights(api, KindTag.of(WILD_TAG), WILD_HEIGHTS);
    api.heights(api, KindTag.of(CITY_TAG), CITY_HEIGHTS);
    api.heights(api, KindTag.of(BACKROOMS_TAG), BACKROOMS_HEIGHTS);
    api.heights(api, KindTag.of(TREE_TAG), TREE_HEIGHTS);
    api.look(api, kinds.wild, SKY_LOOK);
    api.look(api, kinds.city, CITY_LOOK);
    api.look(api, kinds.backrooms, BACKROOMS_LOOK);
    return kinds;
}
