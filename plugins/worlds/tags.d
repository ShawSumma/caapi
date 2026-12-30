module plugins.worlds.tags;

import common.worldgen.tags : KindTag, RoomTag, kindTag, roomTag;

struct HangingWays {
}

struct UpperVoid {
}

struct MiddleVoid {
}

struct DeepVoid {
}

struct BottomRock {
}

struct Geode {
}

struct Bunker {
}

struct BuriedLab {
}

struct Ruin {
}

struct Temple {
}

struct Watchtower {
}

struct TowerRing {
}

struct Palace {
}

enum KindTag HANGING_WAYS = kindTag!HangingWays;
enum KindTag UPPER_VOID = kindTag!UpperVoid;
enum KindTag MIDDLE_VOID = kindTag!MiddleVoid;
enum KindTag DEEP_VOID = kindTag!DeepVoid;
enum KindTag BOTTOM_ROCK = kindTag!BottomRock;
enum KindTag GEODE = kindTag!Geode;
enum KindTag BUNKER = kindTag!Bunker;
enum KindTag BURIED_LAB = kindTag!BuriedLab;
enum KindTag RUIN = kindTag!Ruin;
enum KindTag TEMPLE = kindTag!Temple;
enum KindTag WATCHTOWER = kindTag!Watchtower;
enum KindTag TOWER_RING = kindTag!TowerRing;
enum KindTag PALACE = kindTag!Palace;
enum RoomTag BOTTOM_ROCK_AREA = roomTag!BottomRock;
enum RoomTag GEODE_AREA = roomTag!Geode;
enum RoomTag BUNKER_AREA = roomTag!Bunker;
enum RoomTag LAB_AREA = roomTag!BuriedLab;
enum RoomTag RUIN_AREA = roomTag!Ruin;
enum RoomTag TEMPLE_AREA = roomTag!Temple;
enum RoomTag WATCHTOWER_AREA = roomTag!Watchtower;
enum RoomTag CROWN_AREA = roomTag!TowerRing;
enum RoomTag PALACE_AREA = roomTag!Palace;
