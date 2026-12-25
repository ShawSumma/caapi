module plugins.city.city;

import contract.api : Api, Declare, dataOf;
import contract.content : Content, stateOf;
import contract.grounds : Risen, Traced, typedTile;
import contract.registry : Entered;
import contract.site : Site, SitePart, Spot;
import contract.tags : RoomTag;
import blocks = plugins.blocks.blocks;
import lots = plugins.blocks.lots;
import plugins.blocks.subway : subwayRoomAt;
import plugins.blocks.tiles : tile;
import plugins.connector.connector : Connection;
import plugins.grounds.grounds : CITY_LOOK, CITY_TAG, declareCity;
import plugins.turtle.turtle : FACE_CORNERS, Recent, Turtle, cornersOf, nearEndOf, recentIn;

immutable Spot SPAWN = Spot(10.8, 0, 0);
enum uint KEPT_TILES = 4;

struct KeptTile {
    lots.Holdings held;
    blocks.Root root;
}

alias KeptTiles = Recent!(KeptTile, KEPT_TILES);

struct City {
    blocks.Blocks tables;
}

void resolve(const(Content)* content, void* state) {
    blocks.resolveBlocks(content, stateOf!City(state).tables);
}

void world(const(Declare)* declare, Site site, const(void)* data) {
    const(City)* city = cast(const(City)*) dataOf!Entered(data).state;
    const(blocks.Blocks)* tables = &city.tables;
    Turtle at = Turtle(&declare.api, site);
    blocks.Root root = blocks.rootAt(at, tables);
    declareCity(declare, CITY_TAG, 0, &typedTile!(tile, blocks.Root), root, tables);
    declare.rooted(declare, CITY_TAG);
    declare.worldLook(declare, CITY_LOOK);
    declare.roomEdges(declare, &cityRoom, &root, blocks.Root.sizeof);
    declare.build(declare, "underground", site);
    at.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}

RoomTag cityRoom(const(Api)* api, Site edge, const(Risen)* risen, const(void)* data) {
    if (risen.hasRisen) {
        return RoomTag.init;
    } else {
        return subwayRoomAt(nearEndOf(Turtle(api, edge)), dataOf!(blocks.Root)(data));
    }
}

blocks.Root rootOf(const(Api)* api, ref const Traced traced, ref const Risen risen, const(blocks.Blocks)* tables) {
    if (traced.tile is &typedTile!(tile, blocks.Root)) {
        return dataOf!(blocks.Root)(traced.data);
    } else if (risen.hasRisen) {
        return blocks.risenRootAt(Turtle(api, risen.foot), risen, risen.tag.value, Connection.rolled(&tables.connector), tables);
    } else {
        return blocks.rootless(Connection.rolled(&tables.connector), tables);
    }
}

const(lots.Holdings)* holdingsAt(const(Api)* api, Turtle face, ref const blocks.Root root, ref KeptTiles kept) {
    ulong hash = face.probeHash(SitePart.face);
    bool isSame(ref const KeptTile tile) {
        return tile.held.face == hash && tile.root == root;
    }
    const(KeptTile)* known = recentIn!isSame(kept);
    if (known !is null) {
        return &known.held;
    } else {
        Traced traced = api.retrace(api, face.site);
        lots.TilePlan plan;
        Turtle[FACE_CORNERS] corners = cornersOf(Turtle(api, traced.site));
        lots.planTile!(lots.Planning.asking)(corners, *blocks.districtAt(corners[0], root.blocks.zoning), root, plan);
        KeptTile* made = kept.take();
        made.held = lots.holdingsOf(plan, hash);
        made.root = root;
        return &made.held;
    }
}

RoomTag buildingRoom(const(Api)* api, Site corner, const(Risen)* risen, Spot at, const(void)* state, void* memo) {
    Turtle quarter = Turtle(api, corner);
    Traced own = api.retrace(api, corner);
    blocks.Root root = rootOf(api, own, *risen, &stateOf!City(state).tables);
    const(lots.HeldLot)* lot = holdingsAt(api, lots.ownerOf(quarter), root, *cast(KeptTiles*) memo).find(quarter.probeHash(SitePart.vertex));
    if (lot is null) {
        return RoomTag.init;
    } else {
        return lots.buildingRoomAt(*lot, quarter, at);
    }
}
