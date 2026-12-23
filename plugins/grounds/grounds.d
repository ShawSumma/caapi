module plugins.grounds.grounds;

import contract.api : Api, Declare;
import contract.content : Content;
import contract.grounds : GroundKind, Heights, HorosphereForm, Risen, typedTile;
import contract.site : Site, SitePart;
import contract.tags : KindTag, kindNamed;
import blocks = plugins.blocks.blocks;
import plugins.blocks.lots : reachAbove;
import plugins.blocks.subway : REACH_BELOW;
import plugins.blocks.tiles : tileAt;
import plugins.connector.connector : Connection, footTile, spreadFor;
import plugins.connector.flight : footSpread;
import plugins.grounds.tree : Mode, Trunk, TreeMaterials = Materials, growthOf, segment, treeOf;
import layout = plugins.backrooms.layout;
import plugins.backrooms.rooms : Backrooms;
import plugins.turtle.turtle : SKY_LOOK, Turtle;

struct GroundTables {
    blocks.Blocks city;
    Backrooms backrooms;
    TreeMaterials tree;
}

void resolveGrounds(const(Content)* content, ref GroundTables tables) {
    blocks.resolveBlocks(content, tables.city);
    layout.resolveRooms(content, tables.backrooms);
    tables.tree = treeOf(content);
}

enum KindTag WILD_TAG = kindNamed("grounds:wild");
enum string CITY_KIND = "grounds:city";
enum string BACKROOMS_KIND = "grounds:backrooms";
enum KindTag CITY_TAG = kindNamed(CITY_KIND);
enum KindTag BACKROOMS_TAG = kindNamed(BACKROOMS_KIND);
enum string TREE_KIND = "grounds:tree";
enum KindTag TREE_TAG = kindNamed(TREE_KIND);

enum string CITY_LOOK = "grounds:city";
enum string BACKROOMS_LOOK = "grounds:backrooms";

enum Heights WILD_HEIGHTS = Heights(-double.infinity, double.infinity, 1.5);
enum Heights CITY_HEIGHTS = Heights(-double.infinity, 1.5, 1.4);
enum Heights BACKROOMS_HEIGHTS = Heights(0.0, double.infinity, 1.1);
enum Heights TREE_HEIGHTS = Heights(-double.infinity, 1.5);

struct City {
    Connection how;
    const(blocks.Blocks)* tables;
}

void cityTile(const(Api)* api, Site face, ref const Risen risen, ref const City city) {
    blocks.Root root = blocks.rootless(city.how, city.tables);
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

void addCity(const(Declare)* declare, KindTag tag, double odds, City city) {
    const(blocks.Blocks)* streets = city.tables;
    GroundKind kind = {tag: tag, form: HorosphereForm.solid, odds: odds, tile: &typedTile!(cityTile, City), data: &city, size: City.sizeof};
    declare.horosphere(declare, &kind);
    declare.portRule(declare, tag, blocks.mostPortShare(streets.zoning), &blocks.portAt, &streets, streets.sizeof);
    declare.tileReach(declare, tag, reachAbove(streets.zoning), REACH_BELOW);
    declare.heights(declare, tag, CITY_HEIGHTS);
    declare.look(declare, tag, CITY_LOOK);
}

void addKinds(const(Declare)* declare, double odds, double treeOdds, const(Connection)* how, layout.Shaft backroomsShaft, const(GroundTables)* tables) {
    Rooms rooms = Rooms(*how, backroomsShaft, &tables.backrooms);
    const(Backrooms)* backrooms = &tables.backrooms;
    GroundKind wild = {tag: WILD_TAG, form: HorosphereForm.terrain, odds: odds};
    declare.horosphere(declare, &wild);
    addCity(declare, CITY_TAG, odds, City(*how, &tables.city));
    GroundKind halls = {tag: BACKROOMS_TAG, form: HorosphereForm.solid, odds: odds, tile: &typedTile!(backroomsTile, Rooms), data: &rooms, size: Rooms.sizeof};
    declare.horosphere(declare, &halls);
    GroundKind tree = {tag: TREE_TAG, form: HorosphereForm.upright, odds: treeOdds, tile: &typedTile!(treeTile, TreeMaterials), data: &tables.tree, size: TreeMaterials.sizeof};
    declare.horosphere(declare, &tree);
    declare.foot(declare, WILD_TAG, &footTile, how, Connection.sizeof, footSpread());
    declare.foot(declare, BACKROOMS_TAG, &footTile, how, Connection.sizeof, spreadFor(*how));
    declare.portRule(declare, BACKROOMS_TAG, layout.mostWellShare(tables.backrooms), &layout.portAt, &backrooms, backrooms.sizeof);
    declare.tileReach(declare, BACKROOMS_TAG, layout.reachAbove(tables.backrooms), layout.reachBelow(tables.backrooms));
    declare.heights(declare, WILD_TAG, WILD_HEIGHTS);
    declare.heights(declare, BACKROOMS_TAG, BACKROOMS_HEIGHTS);
    declare.heights(declare, TREE_TAG, TREE_HEIGHTS);
    declare.look(declare, WILD_TAG, SKY_LOOK);
    declare.look(declare, BACKROOMS_TAG, BACKROOMS_LOOK);
}
