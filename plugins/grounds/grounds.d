module plugins.grounds.grounds;

import common.look : Look, Sky;
import common.material : ByteColor;
import common.worldgen.api : Api, Declare;
import common.worldgen.greattree : GreatTree;
import common.worldgen.grounds : GroundKind, Heights, HorosphereForm, Risen, Tile, typedTile;
import common.worldgen.site : Site, SitePart;
import common.worldgen.tags : KindTag;
import plugins.base.terrain : skyLook;
import layout = plugins.backrooms.layout;
import plugins.backrooms.rooms : Backrooms;
import blocks = plugins.blocks.blocks;
import plugins.blocks.lots : reachAbove;
import plugins.blocks.service : REACH_BELOW;
import plugins.blocks.tiles : tileAt;
import plugins.connector.connector : Connection, footTile, spreadFor;
import plugins.connector.flight : footSpread;
import plugins.grounds.tags : BACKROOMS, CITY, TREE, WILD;
import plugins.tree.tree : TREE_HEIGHTS, Trunk, growthOf, segment;
import plugins.turtle.turtle : Turtle;

struct GroundTables {
    const(blocks.Blocks)* city;
    const(Backrooms)* backrooms;
    GreatTree tree;
}

Look cityLook() {
    Sky sky = {glow: ByteColor.hex(0xc2d2ea), strength: 0.875f};
    return sky.look();
}

Look backroomsLook() {
    Sky sky = {glow: ByteColor.hex(0xf2e2a8), strength: 1.2f, glowsFrom: -4, glowsTo: 3};
    return sky.look();
}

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
        root = blocks.risenRootAt(Turtle(api, risen.foot), risen, risen.tag, city.how, city.tables);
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
    GroundKind kind = {tag: WILD, form: HorosphereForm.terrain, odds: odds};
    declare.horosphere(declare, &kind);
}

void declareCity(T)(const(Declare)* declare, KindTag tag, double odds, Tile tile, ref const T data, const(blocks.Blocks)* streets) {
    GroundKind kind = {tag: tag, form: HorosphereForm.solid, odds: odds, tile: tile, data: &data, size: T.sizeof};
    declare.horosphere(declare, &kind);
    declare.portRule(declare, tag, blocks.mostPortShare(streets.zoning), &blocks.portAt, &streets, streets.sizeof);
    declare.tileReach(declare, tag, reachAbove(streets.zoning), REACH_BELOW);
}

void declareBackrooms(T)(const(Declare)* declare, double odds, Tile tile, ref const T data, const(Backrooms)* backrooms) {
    GroundKind kind = {tag: BACKROOMS, form: HorosphereForm.solid, odds: odds, tile: tile, data: &data, size: T.sizeof};
    declare.horosphere(declare, &kind);
    declare.portRule(declare, BACKROOMS, layout.mostWellShare(*backrooms), &layout.portAt, &backrooms, backrooms.sizeof);
    declare.tileReach(declare, BACKROOMS, layout.reachAbove(*backrooms), layout.reachBelow(*backrooms));
}

void addCity(const(Declare)* declare, KindTag tag, double odds, City city) {
    declareCity(declare, tag, odds, &typedTile!(cityTile, City), city, city.tables);
    declare.heights(declare, tag, CITY_HEIGHTS);
    declare.look(declare, tag, cityLook());
}

void declareTree(const(Declare)* declare, double odds, const(GreatTree)* shape) {
    GroundKind tree = {tag: TREE, form: HorosphereForm.upright, odds: odds, tile: &typedTile!(treeTile, const(GreatTree)*), data: &shape, size: shape.sizeof};
    declare.horosphere(declare, &tree);
    declare.heights(declare, TREE, TREE_HEIGHTS);
}

void addKinds(const(Declare)* declare, double odds, double treeOdds, const(Connection)* how, layout.Shaft backroomsShaft, const(GroundTables)* tables) {
    Rooms rooms = Rooms(*how, backroomsShaft, tables.backrooms);
    declareWild(declare, odds);
    addCity(declare, CITY, odds, City(*how, tables.city));
    declareBackrooms(declare, odds, &typedTile!(backroomsTile, Rooms), rooms, tables.backrooms);
    declareTree(declare, treeOdds, &tables.tree);
    declare.foot(declare, WILD, &footTile, how, Connection.sizeof, footSpread());
    declare.foot(declare, BACKROOMS, &footTile, how, Connection.sizeof, spreadFor(*how));
    declare.heights(declare, WILD, WILD_HEIGHTS);
    declare.heights(declare, BACKROOMS, BACKROOMS_HEIGHTS);
    declare.look(declare, WILD, skyLook());
    declare.look(declare, BACKROOMS, backroomsLook());
}
