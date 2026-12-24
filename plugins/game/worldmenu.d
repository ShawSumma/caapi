module plugins.game.worldmenu;

import core.stdc.string : memcpy;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import base.units : Time;
import client.structures : StructureProblem;
import common.node : BlockShape;
import contract.flags : Flags;
import contract.registry : Choices;
import contract.sights : SightKind;
import plugins.game.bindings : Rules;

enum MenuStage : ubyte {
    playing,
    opening,
}

enum Deleting : ubyte {
    idle,
    asked,
}

enum size_t WORLD_NAME_CAPACITY = 64;
enum size_t SAVE_NAME_CAPACITY = 48;

enum SaveState : ubyte {
    playable,
    otherVersion,
}

struct SaveName {
    char[SAVE_NAME_CAPACITY] text;
    ubyte length;

    static SaveName of(const(char)[] name) {
        SaveName made;
        made.length = cast(ubyte) lowerOf(name.length, SAVE_NAME_CAPACITY);
        memcpy(made.text.ptr, name.ptr, made.length);
        return made;
    }

    const(char)[] slice() const return {
        return text[0 .. length];
    }
}

struct SaveEntry {
    SaveName name;
    char[WORLD_NAME_CAPACITY] world;
    Time time;
    double savedAt = 0;
    Rules rules;
    SaveState state;
    BlockShape shape;

    const(char)[] worldName() const return {
        size_t length = 0;
        while (length < world.length && world[length] != 0) {
            length += 1;
        }
        return world[0 .. length];
    }
}

enum Saving : ubyte {
    enabled,
    scene,
}

enum PickKind : ubyte {
    world,
    scene,
}

struct WorldPick {
    uint index;
    PickKind kind;
    Choices choices;

    bool isSameEntry(WorldPick other) const {
        return index == other.index && kind == other.kind;
    }
}

enum uint MOST_CHOICES = 256;
enum uint DEFAULT_WORLD = 0;

struct StartTitle {
    char[WORLD_NAME_CAPACITY] text;
    ubyte length;
    SightKind kind;

    static StartTitle of(const(char)[] title, SightKind kind) {
        StartTitle made;
        made.length = cast(ubyte) lowerOf(title.length, WORLD_NAME_CAPACITY);
        memcpy(made.text.ptr, title.ptr, made.length);
        made.kind = kind;
        return made;
    }

    const(char)[] slice() const return {
        return text[0 .. length];
    }
}

enum Unfolded : ubyte {
    places,
    otherWorlds,
    scenes,
}

struct WorldMenu {
    Flags!Unfolded unfolded;
    Array!SaveEntry saves;
    Array!StartTitle starts;
    MaybeIndex!uint startAt;
    MaybeIndex!uint current;
    MaybeIndex!uint pickedSave;
    Maybe!WorldPick picked;
    Rules newRules;
    Deleting deleting;
    Saving saving;
    MenuStage stage;
    StructureProblem failure;
}
