module plugins.lattice.tags;

import common.worldgen.tags : KindTag, RoomTag, kindTag, roomTag;

struct Lattice {
}

struct Maze {
}

struct Regions {
}

struct Girders {
}

struct Gardens {
}

struct WhiteTrees {
}

struct Islands {
}

struct Rocks {
}

struct Open {
}

struct Ways {
}

enum KindTag LATTICE = kindTag!Lattice;
enum KindTag MAZE = kindTag!Maze;
enum KindTag REGIONS = kindTag!Regions;
enum RoomTag WORKS_AREA = roomTag!Girders;
enum RoomTag GARDENS_AREA = roomTag!Gardens;
enum RoomTag GROVE_AREA = roomTag!WhiteTrees;
enum RoomTag ISLANDS_AREA = roomTag!Islands;
enum RoomTag ROCKS_AREA = roomTag!Rocks;
enum RoomTag OPEN_AREA = roomTag!Open;
enum RoomTag WAYS_AREA = roomTag!Ways;
