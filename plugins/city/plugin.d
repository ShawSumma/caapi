module plugins.city.plugin;

import common.worldgen.grounds : GroundRooms, MemoKind;
import common.worldgen.world : World;
import plugins.blocks.blocks : Blocks;
import plugins.caves.plugin : undergroundWorld;
import plugins.caves.tables : Caves;
import plugins.city.city : City, KeptTiles, buildingRoom, world;
import plugins.grounds.tags : CITY;

City cityOver(const(Blocks)* tables, const(Caves)* caves) {
    return City(tables, undergroundWorld(caves));
}

World cityWorld(const(City)* state) {
    return World("city", "City", &world, state);
}

GroundRooms cityRooms(const(Blocks)* tables) {
    return GroundRooms(CITY, &buildingRoom, MemoKind.of!KeptTiles, tables);
}
