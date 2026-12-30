module plugins.library.tags;

import common.worldgen.tags : KindTag, RoomTag, kindTag, roomTag;

struct Library {
}

struct Stacks {
}

struct Books {
}

struct EndlessLibrary {
}

struct CopyRoom {
}

struct ReadingHall {
}

struct Atrium {
}

enum KindTag LIBRARY = kindTag!Library;
enum KindTag STACKS = kindTag!Stacks;
enum KindTag BOOKS = kindTag!Books;
enum KindTag ENDLESS_LIBRARY = kindTag!EndlessLibrary;
enum KindTag COPY_ROOM = kindTag!CopyRoom;
enum RoomTag STACKS_AREA = roomTag!Stacks;
enum RoomTag COPY_ROOM_AREA = roomTag!CopyRoom;
enum RoomTag HALL_AREA = roomTag!ReadingHall;
enum RoomTag ATRIUM_AREA = roomTag!Atrium;
