module plugins.city.plugin;

import plugins.api.api : Api, HorosphereForm, KindId, KindTag, Registry, Risen, RoomTag, Site, SitePart, Spot, Traced, dataOf, entryOf, typedTile;
import plugins.api.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import blocks = plugins.blocks.blocks;
import plugins.connector.connector : Connection;
import plugins.horospheres.horospheres : CITY_LOOK, CITY_TAG;
import plugins.turtle.turtle : Turtle, nearEndOf;

immutable Spot SPAWN = Spot(6, 0, -0.5);
enum uint KEPT_TILES = 4;

void world(const(Api)* api, Site site, const(void)* data) {
    Turtle at = Turtle(api, site);
    blocks.Root root = blocks.rootAt(at);
    KindId kind = api.horosphere(api, 0, HorosphereForm.solid, CITY_TAG, &typedTile!(blocks.tile, blocks.Root), &root, blocks.Root.sizeof);
    api.rooted(api, kind);
    api.portRule(api, KindTag.of(CITY_TAG), blocks.mostPortShare(), &blocks.portAt, null, 0);
    api.worldLook(api, CITY_LOOK);
    api.roomEdges(api, &cityRoom, &root, blocks.Root.sizeof);
    at.build("underground");
    at.right().entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}

RoomTag cityRoom(const(Api)* api, Site edge, const(Risen)* risen, const(void)* data) {
    if (risen.hasRisen) {
        return RoomTag.init;
    } else {
        return blocks.subwayRoomAt(nearEndOf(Turtle(api, edge)), dataOf!(blocks.Root)(data));
    }
}

struct KeptTiles {
    blocks.Holdings[KEPT_TILES] items;
    uint count;
    uint next;
}

__gshared KeptTiles keptTiles;

blocks.Root rootOf(const(Api)* api, ref const Traced traced, ref const Risen risen) {
    if (traced.tile is &typedTile!(blocks.tile, blocks.Root)) {
        return dataOf!(blocks.Root)(traced.data);
    } else if (risen.hasRisen) {
        return blocks.risenRootAt(Turtle(api, risen.foot), risen, risen.tag.value, dataOf!Connection(traced.data));
    } else {
        return blocks.Root.init;
    }
}

const(blocks.Holdings)* holdingsAt(const(Api)* api, Turtle face, ref const blocks.Root root) {
    ulong hash = face.probeHash(SitePart.face);
    uint index = 0;
    while (index < keptTiles.count && keptTiles.items[index].face != hash) {
        index += 1;
    }
    if (index < keptTiles.count) {
        return &keptTiles.items[index];
    } else {
        Traced traced = api.retrace(api, face.site);
        blocks.TilePlan plan;
        blocks.planTile!(blocks.Planning.asking)(Turtle(api, traced.site), root, plan);
        blocks.Holdings* made = &keptTiles.items[keptTiles.next];
        *made = blocks.holdingsOf(plan, hash);
        keptTiles.next = (keptTiles.next + 1) % KEPT_TILES;
        if (keptTiles.count < KEPT_TILES) {
            keptTiles.count += 1;
        }
        return made;
    }
}

RoomTag buildingRoom(const(Api)* api, Site corner, const(Risen)* risen, Spot at) {
    Turtle quarter = Turtle(api, corner);
    Traced own = api.retrace(api, corner);
    blocks.Root root = rootOf(api, own, *risen);
    Turtle painter = quarter;
    if (!blocks.probeIsland(quarter, root)) {
        painter = blocks.ownerOf(quarter);
    }
    const(blocks.HeldLot)* lot = holdingsAt(api, painter, root).find(quarter.probeHash(SitePart.face), quarter.probeHash(SitePart.vertex));
    if (lot is null) {
        return RoomTag.init;
    } else {
        return blocks.buildingRoomAt(*lot, at);
    }
}

immutable Dependency[6] NEEDS = [dependencyOn(BASE), dependencyOn("buildings"), dependencyOn("connector"), dependencyOn("blocks"), dependencyOn("horospheres"), dependencyOn("caves")];
immutable Manifest MANIFEST = Manifest("city", FIRST_VERSION, NEEDS[], null, &blocks.resolveBlocks);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "city", "City", &world);
    registry.addRooms(registry, "horospheres:city", &buildingRoom);
}
