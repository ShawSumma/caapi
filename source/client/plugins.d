module client.plugins;

import base.array : Array;
import common.loaded : Loaded;
import common.worldgen.grounds : GroundRooms, RisingKind;
import common.worldgen.tags : KindTag;
import common.worldgen.world : World;

struct Worlds {
    Loaded loaded;
    Array!World worlds;
    Array!World scenes;
    Array!RisingKind kinds;
    Array!GroundRooms rooms;

    uint worldCount() const {
        return cast(uint) worlds.length;
    }

    uint sceneCount() const {
        return cast(uint) scenes.length;
    }

    uint listedSceneCount() const {
        uint index = 0;
        while (index < scenes.length && scenes.ptr[index].title.length > 0) {
            index += 1;
        }
        return index;
    }

    GroundRooms roomsOf(KindTag ground) const {
        size_t index = 0;
        while (index < rooms.length && rooms.ptr[index].ground != ground) {
            index += 1;
        }
        if (index < rooms.length) {
            return rooms.ptr[index];
        } else {
            return GroundRooms.init;
        }
    }

    void release() {
        loaded.release();
        worlds.release();
        scenes.release();
        kinds.release();
        rooms.release();
    }
}

const(World)* savedAs(ref const Array!World listed, const(char)[] saveName) {
    size_t index = 0;
    while (index < listed.length && listed.ptr[index].saveName != saveName) {
        index += 1;
    }
    if (index < listed.length) {
        return &listed.ptr[index];
    } else {
        return null;
    }
}
