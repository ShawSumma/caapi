module plugins.city.plugin;

import contract.api : Api, dataOf, entryOf;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.grounds : HorosphereForm, KindId, Risen, Traced, typedTile;
import contract.registry : Entered, Registry;
import contract.site : Site, SitePart, Spot;
import contract.tags : KindTag, RoomTag;
import blocks = plugins.blocks.blocks;
import lots = plugins.blocks.lots;
import plugins.blocks.subway : subwayRoomAt;
import plugins.blocks.tiles : tile;
import plugins.connector.connector : Connection;
import plugins.horospheres.horospheres : CITY_KIND, CITY_LOOK, CITY_TAG;
import plugins.turtle.turtle : Turtle, nearEndOf;

immutable Spot SPAWN = Spot(6, 0, -0.5);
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
    KeptTiles kept;
}

void resolve(const(Content)* content, void* state) {
    blocks.resolveBlocks(content, stateOf!City(state).tables);
}

void world(const(Api)* api, Site site, const(void)* data) {
    const(City)* city = cast(const(City)*) dataOf!Entered(data).state;
    const(blocks.Blocks)* tables = &city.tables;
    Turtle at = Turtle(api, site);
    blocks.Root root = blocks.rootAt(at, tables);
    KindId kind = api.horosphere(api, 0, HorosphereForm.solid, CITY_TAG, &typedTile!(tile, blocks.Root), &root, blocks.Root.sizeof);
    api.rooted(api, kind);
    api.portRule(api, KindTag.of(CITY_TAG), blocks.mostPortShare(tables.zoning), &blocks.portAt, &tables, tables.sizeof);
    api.worldLook(api, CITY_LOOK);
    api.roomEdges(api, &cityRoom, &root, blocks.Root.sizeof);
    at.build("underground");
    at.right().entrance(SPAWN.x, SPAWN.y, SPAWN.z);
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
        return blocks.Root(0, 0, Risen.init, Connection.rolled(&tables.connector), 0, tables, &tables.tuning);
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
        lots.planTile!(lots.Planning.asking)(Turtle(api, traced.site), root, plan);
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

RoomTag buildingRoom(const(Api)* api, Site corner, const(Risen)* risen, Spot at, void* state) {
    City* city = &stateOf!City(state);
    Turtle quarter = Turtle(api, corner);
    Traced own = api.retrace(api, corner);
    blocks.Root root = rootOf(api, own, *risen, &city.tables);
    Turtle painter = quarter;
    if (!blocks.probeIsland(quarter, root)) {
        painter = lots.ownerOf(quarter);
    }
    const(lots.HeldLot)* lot = holdingsAt(api, painter, root, city.kept).find(quarter.probeHash(SitePart.face), quarter.probeHash(SitePart.vertex));
    if (lot is null) {
        return RoomTag.init;
    } else {
        return lots.buildingRoomAt(*lot, at);
    }
}

immutable Dependency[6] NEEDS = [dependencyOn(BASE), dependencyOn("buildings"), dependencyOn("connector"), dependencyOn("blocks"), dependencyOn("horospheres"), dependencyOn("caves")];
immutable Manifest MANIFEST = Manifest("city", FIRST_VERSION, NEEDS[], null, &resolve, null, null, null, null, City.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "city", "City", &world);
    registry.addRooms(registry, CITY_KIND, &buildingRoom);
}
