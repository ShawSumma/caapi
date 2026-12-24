module common.lightfield;

import core.stdc.stdlib : free;
import contract.flags : Flags;

enum uint ROOM_BITS = 4;
enum uint ROOM_MASK = (1 << ROOM_BITS) - 1;
enum ubyte MOST_ROOM = 13;
enum uint LEVEL_BITS = 5;
enum ubyte MOST_LEVEL = (1 << LEVEL_BITS) - 1;
enum ubyte OPEN_LEVEL = MOST_LEVEL - (MOST_ROOM - 1);
enum uint GLOW_CHANNELS = 3;
static assert(MOST_ROOM <= ROOM_MASK);

immutable ChunkLight UNLIT = ChunkLight.init;

enum LightMark : ubyte {
    known,
    surrounded,
    roomQueued,
    roomLapsed,
    ringQueued,
    lightQueued,
    lightLapsed,
    relit,
}

enum LightStage : ubyte {
    room,
    ring,
    light,
}

immutable LightMark[LightStage.max + 1] QUEUED_MARKS = [
    LightStage.room: LightMark.roomQueued,
    LightStage.ring: LightMark.ringQueued,
    LightStage.light: LightMark.lightQueued,
];

struct ChunkLight {
    ushort* air;
    ushort* glow;
    ushort airFill;
    Flags!LightMark marks;
    ubyte crossed;
    ubyte lacking;

    pragma(inline, true) ushort airAt(size_t index) const {
        if (air is null) {
            return airFill;
        } else {
            return air[index];
        }
    }

    pragma(inline, true) ushort glowAt(size_t index) const {
        if (glow is null) {
            return 0;
        } else {
            return glow[index];
        }
    }

    bool isQueued() const {
        return marks.has(LightMark.roomQueued) || marks.has(LightMark.lightQueued);
    }

    bool isBringingLight() const {
        return marks.has(LightMark.known) && (marks.has(LightMark.lightQueued) || (marks.has(LightMark.surrounded) && marks.has(LightMark.roomQueued)));
    }

    bool isUnringed() const {
        return marks.has(LightMark.known) && !marks.has(LightMark.surrounded) && !isSolid();
    }

    bool isRingWanted() const {
        return isUnringed() && !marks.has(LightMark.ringQueued);
    }

    bool isRingLackingAt(uint corner) const {
        return lacking == corner && isRingWanted();
    }

    bool isSettled() const {
        return marks.has(LightMark.surrounded) && !marks.has(LightMark.relit) && !isQueued();
    }

    bool isSolid() const {
        return air is null && roomIn(airFill) == 0;
    }

    bool isLightable() const {
        return marks.has(LightMark.surrounded) || isSolid();
    }

    bool takesLight(bool glowing) const {
        return marks.has(LightMark.known) && !isSolid() && (marks.has(LightMark.surrounded) || glowing || glow !is null);
    }

    bool isOpen() const {
        return air is null && roomIn(airFill) == MOST_ROOM;
    }

    void release() {
        free(air);
        free(glow);
        air = null;
        glow = null;
    }
}

pragma(inline, true) ushort airOf(uint room, uint sky) {
    return cast(ushort)(room | sky << ROOM_BITS);
}

pragma(inline, true) uint roomIn(ushort air) {
    return air & ROOM_MASK;
}

pragma(inline, true) uint skyIn(ushort air) {
    return air >> ROOM_BITS;
}

pragma(inline, true) uint glowIn(ushort glow, uint channel) {
    return (glow >> (LEVEL_BITS * channel)) & MOST_LEVEL;
}

ushort glowOfLevels(uint red, uint green, uint blue) {
    return cast(ushort)(red | green << LEVEL_BITS | blue << (2 * LEVEL_BITS));
}
