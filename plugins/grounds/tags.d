module plugins.grounds.tags;

import common.worldgen.tags : KindTag, RoomTag, kindTag, roomTag;

struct Wild {
}

struct City {
}

struct Backrooms {
}

struct Tree {
}

struct Limb {
}

struct Treetop {
}

enum KindTag WILD = kindTag!Wild;
enum KindTag CITY = kindTag!City;
enum KindTag BACKROOMS = kindTag!Backrooms;
enum KindTag TREE = kindTag!Tree;
enum RoomTag GREAT_TREE_AREA = roomTag!Limb;
enum RoomTag TREETOP_AREA = roomTag!Treetop;
