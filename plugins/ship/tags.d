module plugins.ship.tags;

import common.worldgen.tags : KindTag, RoomTag, kindTag, roomTag;

struct Ochre {
}

struct Monu {
}

struct ToxicMoon {
}

struct WholeShip {
}

struct ShipTrunk {
}

struct ShipCable {
}

struct ShipHinge {
}

struct ShipModule {
}

struct OchreModule {
}

struct ToxicModule {
}

struct MonuModule {
}

enum KindTag OCHRE = kindTag!Ochre;
enum KindTag MONU = kindTag!Monu;
enum KindTag TOXIC = kindTag!ToxicMoon;
enum KindTag SHIP = kindTag!WholeShip;
enum KindTag SHIP_CABLE = kindTag!ShipCable;
enum KindTag SHIP_HINGE = kindTag!ShipHinge;
enum KindTag SHIP_MODULE = kindTag!ShipModule;
enum KindTag OCHRE_MODULE = kindTag!OchreModule;
enum KindTag TOXIC_MODULE = kindTag!ToxicModule;
enum KindTag MONU_MODULE = kindTag!MonuModule;
enum RoomTag TRUNK_AREA = roomTag!ShipTrunk;
enum RoomTag CABLE_AREA = roomTag!ShipCable;
enum RoomTag HINGE_AREA = roomTag!ShipHinge;
enum RoomTag MODULE_AREA = roomTag!ShipModule;
enum RoomTag OCHRE_MODULE_AREA = roomTag!OchreModule;
enum RoomTag TOXIC_MODULE_AREA = roomTag!ToxicModule;
enum RoomTag MONU_MODULE_AREA = roomTag!MonuModule;
