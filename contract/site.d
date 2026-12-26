module contract.site;

enum Turn : ubyte {
    left,
    right,
    pitchUp,
    pitchDown,
    rollLeft,
    rollRight,
}

enum SitePart : ubyte {
    vertex,
    face,
    edge,
    line,
    side,
}

struct Site {
    int level;
    uint node;
    ubyte corner;
    ubyte xSide;
    ubyte ySide;
    byte xSign;
    byte ySign;
    byte zSign;
}

struct Spot {
    float x;
    float y;
    float z;
}

struct Span {
    int low;
    int high;
}

struct ColumnCell {
    int x;
    int y;
    int z;

    ref inout(int) opIndex(size_t axis) inout return {
        if (axis == 0) {
            return x;
        } else if (axis == 1) {
            return y;
        } else {
            assert(axis == 2);
            return z;
        }
    }
}

enum Extent : ubyte {
    bounded,
    endless,
}

struct Box {
    ColumnCell low;
    ColumnCell high;
    Extent extent;
}

enum Repeat : ubyte {
    rhythmic,
    always,
}

struct Rhythm {
    int every;
    int from;
    int span;
    Repeat repeat;
}

enum Down : ubyte {
    xLow,
    xHigh,
    yLow,
    yHigh,
    zLow,
    zHigh,
}

struct Weight {
    double atLow;
    double atHigh;
}

enum Cover : ubyte {
    over,
    intoAir,
    intoSolid,
}

enum Limb : ubyte {
    solid,
    built,
    filled,
    leafy,
    overgrown,
}

enum Profile : ubyte {
    round,
    domed,
    capped,
}

enum Spin : ubyte {
    still,
    spinning,
}

enum Turning : ubyte {
    none,
    outward,
}

struct ZoneTurn {
    Turning turning;
    Down held;
    Span ramp;
}

struct Pull {
    Down down;
    Weight weight;
    Spin spin;
    ZoneTurn turn;
}

struct Pen {
    double[16] frame;
    double[4] ground;
    uint node;
}

struct Section {
    double acrossLow;
    double acrossHigh;
    double upLow;
    double upHigh;
}
