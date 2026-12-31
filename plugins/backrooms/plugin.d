module plugins.backrooms.plugin;

import base.array : Array;
import common.material : Material;
import common.worldgen.api : Declare;
import common.worldgen.grounds : GroundRooms, MemoKind, typedTile;
import common.worldgen.site : Site, SitePart, Spot;
import common.worldgen.world : Entered, World;
import plugins.backrooms.biomes : HOUSES_AREA, MAZES_AREA, OFFICES_AREA, WORKS_AREA, backroomsRooms;
import layout = plugins.backrooms.layout;
import plugins.backrooms.rooms : Backrooms;
import plugins.caves.plugin : undergroundWorld;
import plugins.caves.tables : Caves;
import plugins.connector.settings : Bridge, Dress, Ground;
import plugins.earth.blocks : BaseBlocks;
import plugins.grounds.grounds : backroomsLook, declareBackrooms;
import plugins.grounds.tags : BACKROOMS;
import plugins.map.areas : AreaId, AreaKind, addArea;
import plugins.turtle.turtle : Turtle, upright;

enum int BACKROOMS_LEVEL = -1;

struct BackroomsWorld {
    const(Backrooms)* tables;
    World under;
}

Ground backroomsGround() {
    return Ground(BACKROOMS, BACKROOMS_LEVEL, Bridge.built, Dress.stairwell);
}

void backroomsFrom(ref Backrooms into, ref const BaseBlocks base, Material ladder) {
    into.rooms = backroomsRooms(base);
    into.rooms.ladder = ladder;
    layout.stackFloors(into);
}

void addBackroomsAreas(ref Array!AreaKind kinds, AreaId backrooms) {
    AreaKind offices = {title: "Endless offices", within: backrooms.around, room: OFFICES_AREA};
    addArea(kinds, offices);
    AreaKind houses = {title: "Endless houses", within: backrooms.around, room: HOUSES_AREA};
    addArea(kinds, houses);
    AreaKind mazes = {title: "Mazes", within: backrooms.around, room: MAZES_AREA};
    addArea(kinds, mazes);
    AreaKind works = {title: "Machine rooms", within: backrooms.around, room: WORKS_AREA};
    addArea(kinds, works);
}

BackroomsWorld backroomsOver(const(Backrooms)* tables, const(Caves)* caves) {
    return BackroomsWorld(tables, undergroundWorld(caves));
}

World backroomsWorld(const(BackroomsWorld)* state) {
    return World("backrooms", "Backrooms", &world, state);
}

GroundRooms backroomsAreaRooms(const(Backrooms)* tables) {
    return GroundRooms(BACKROOMS, &layout.roomOf, MemoKind.init, tables);
}

void world(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(BackroomsWorld)* state = cast(const(BackroomsWorld)*) entered.state;
    const(Backrooms)* tables = state.tables;
    Turtle at = Turtle(&declare.api, site);
    layout.Root root = layout.Root(at.probeHash(SitePart.vertex));
    root.tables = tables;
    declareBackrooms(declare, 0, &typedTile!(layout.tile, layout.Root), root, tables);
    declare.rooted(declare, BACKROOMS);
    declare.worldLook(declare, backroomsLook());
    declare.build(declare, &state.under, site);
    Spot door = layout.onFloor(layout.DOOR, *tables);
    upright(at).entrance(door.x, door.y, door.z);
}
