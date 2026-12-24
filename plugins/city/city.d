module plugins.city.city;

import contract.api : Api, Declare, dataOf;
import contract.content : Content, stateOf;
import contract.grounds : GroundKind, HorosphereForm, Risen, Traced, typedTile;
import contract.registry : Entered;
import contract.site : Site, SitePart, Spot;
import contract.tags : RoomTag;
import blocks = plugins.blocks.blocks;
import lots = plugins.blocks.lots;
import plugins.blocks.subway : subwayRoomAt;
import plugins.blocks.tiles : tile;
import plugins.connector.connector : Connection;
import plugins.grounds.grounds : CITY_LOOK, CITY_TAG;
import plugins.turtle.turtle : FACE_CORNERS, Turtle, cornersOf, nearEndOf;

immutable Spot SPAWN = Spot(10.8, 0, 0);
enum uint KEPT_TILES = 4;

struct KeptTiles {
    lots.Holdings[KEPT_TILES] items;
    blocks.Root[KEPT_TILES] roots;
    uint count;
    uint next;

    bool holds(uint index, ulong face, ref const blocks.Root root) const {
        return items[index].face == face && roots[index] == root;
    }
}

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
    GroundKind kind = {tag: CITY_TAG, form: HorosphereForm.solid, tile: &typedTile!(tile, blocks.Root), data: &root, size: blocks.Root.sizeof};
    declare.horosphere(declare, &kind);
    declare.rooted(declare, CITY_TAG);
    declare.portRule(declare, CITY_TAG, blocks.mostPortShare(tables.zoning), &blocks.portAt, &tables, tables.sizeof);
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
    uint index = 0;
    while (index < kept.count && !kept.holds(index, hash, root)) {
        index += 1;
    }
    if (index < kept.count) {
        return &kept.items[index];
    } else {
        Traced traced = api.retrace(api, face.site);
        lots.TilePlan plan;
        Turtle[FACE_CORNERS] corners = cornersOf(Turtle(api, traced.site));
        lots.planTile!(lots.Planning.asking)(corners, *blocks.districtAt(corners[0], root.blocks.zoning), root, plan);
        lots.Holdings* made = &kept.items[kept.next];
        *made = lots.holdingsOf(plan, hash);
        kept.roots[kept.next] = root;
        kept.next = (kept.next + 1) % KEPT_TILES;
        if (kept.count < KEPT_TILES) {
            kept.count += 1;
        }
        return made;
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
