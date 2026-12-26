module plugins.grounds.grounds;

import contract.api : Api, Declare;
import contract.content : Content;
import contract.grounds : GroundKind, Heights, HorosphereForm, Risen, Tile, typedTile;
import contract.site : Site, SitePart;
import contract.tags : KindTag, kindNamed;
import contract.trees : GreatTree;
import layout = plugins.backrooms.layout;
import plugins.backrooms.rooms : Backrooms;
import blocks = plugins.blocks.blocks;
import plugins.blocks.lots : reachAbove;
import plugins.blocks.service : REACH_BELOW;
import plugins.blocks.tiles : tileAt;
import plugins.connector.connector : Connection, footTile, spreadFor;
import plugins.connector.flight : footSpread;
import plugins.tree.tree : TREE_HEIGHTS, TREE_KIND, Trunk, growthOf, segment, treeOf;
import plugins.turtle.turtle : SKY_LOOK, Turtle;

struct GroundTables {
    blocks.Blocks city;
    Backrooms backrooms;
    GreatTree tree;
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
enum KindTag TREE_TAG = kindNamed(TREE_KIND);

enum string CITY_LOOK = "grounds:city";
enum string BACKROOMS_LOOK = "grounds:backrooms";

enum Heights WILD_HEIGHTS = Heights(-double.infinity, double.infinity, 1.5);
enum Heights CITY_HEIGHTS = Heights(-double.infinity, 1.5, 1.4);
enum Heights BACKROOMS_HEIGHTS = Heights(0.0, double.infinity, 1.1);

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

void treeTile(const(Api)* api, Site base, ref const Risen risen, ref const(GreatTree*) tree) {
    segment(Turtle(api, base), risen.segment, growthOf(api, risen, tree), Trunk.bare, 0, null);
}

void declareWild(const(Declare)* declare, double odds) {
    GroundKind kind = {tag: WILD_TAG, form: HorosphereForm.terrain, odds: odds};
    declare.horosphere(declare, &kind);
}

void declareCity(T)(const(Declare)* declare, KindTag tag, double odds, Tile tile, ref const T data, const(blocks.Blocks)* streets) {
    GroundKind kind = {tag: tag, form: HorosphereForm.solid, odds: odds, tile: tile, data: &data, size: T.sizeof};
    declare.horosphere(declare, &kind);
    declare.portRule(declare, tag, blocks.mostPortShare(streets.zoning), &blocks.portAt, &streets, streets.sizeof);
    declare.tileReach(declare, tag, reachAbove(streets.zoning), REACH_BELOW);
}

void declareBackrooms(T)(const(Declare)* declare, double odds, Tile tile, ref const T data, const(Backrooms)* backrooms) {
    GroundKind kind = {tag: BACKROOMS_TAG, form: HorosphereForm.solid, odds: odds, tile: tile, data: &data, size: T.sizeof};
    declare.horosphere(declare, &kind);
    declare.portRule(declare, BACKROOMS_TAG, layout.mostWellShare(*backrooms), &layout.portAt, &backrooms, backrooms.sizeof);
    declare.tileReach(declare, BACKROOMS_TAG, layout.reachAbove(*backrooms), layout.reachBelow(*backrooms));
}

void addCity(const(Declare)* declare, KindTag tag, double odds, City city) {
    declareCity(declare, tag, odds, &typedTile!(cityTile, City), city, city.tables);
    declare.heights(declare, tag, CITY_HEIGHTS);
    declare.look(declare, tag, CITY_LOOK);
}

void declareTree(const(Declare)* declare, double odds, const(GreatTree)* shape) {
    GroundKind tree = {tag: TREE_TAG, form: HorosphereForm.upright, odds: odds, tile: &typedTile!(treeTile, const(GreatTree)*), data: &shape, size: shape.sizeof};
    declare.horosphere(declare, &tree);
    declare.heights(declare, TREE_TAG, TREE_HEIGHTS);
}

void addKinds(const(Declare)* declare, double odds, double treeOdds, const(Connection)* how, layout.Shaft backroomsShaft, const(GroundTables)* tables) {
    Rooms rooms = Rooms(*how, backroomsShaft, &tables.backrooms);
    declareWild(declare, odds);
    addCity(declare, CITY_TAG, odds, City(*how, &tables.city));
    declareBackrooms(declare, odds, &typedTile!(backroomsTile, Rooms), rooms, &tables.backrooms);
    declareTree(declare, treeOdds, &tables.tree);
    declare.foot(declare, WILD_TAG, &footTile, how, Connection.sizeof, footSpread());
    declare.foot(declare, BACKROOMS_TAG, &footTile, how, Connection.sizeof, spreadFor(*how));
    declare.heights(declare, WILD_TAG, WILD_HEIGHTS);
    declare.heights(declare, BACKROOMS_TAG, BACKROOMS_HEIGHTS);
    declare.look(declare, WILD_TAG, SKY_LOOK);
    declare.look(declare, BACKROOMS_TAG, BACKROOMS_LOOK);
}
