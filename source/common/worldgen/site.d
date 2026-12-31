module common.worldgen.site;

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

enum SitePart : ubyte {
    vertex,
    face,
    edge,
    line,
    side,
}

enum Turn : ubyte {
    left,
    right,
    pitchUp,
    pitchDown,
    rollLeft,
    rollRight,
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
        assert(axis < ColumnCell.sizeof / int.sizeof);
        return (&x)[axis];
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

enum Cover : ubyte {
    over,
    intoAir,
    intoSolid,
}

struct Spot {
    float x = 0;
    float y = 0;
    float z = 0;
}

struct Pen {
    double[16] frame = 0;
    double[4] ground = 0;
    uint node;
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

struct Section {
    double acrossLow = 0;
    double acrossHigh = 0;
    double upLow = 0;
    double upHigh = 0;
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
    double atLow = 0;
    double atHigh = 0;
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

enum PullRule : ubyte {
    inside,
    keeping,
    standing,
}

struct Pull {
    Down down;
    Weight weight;
    Spin spin;
    ZoneTurn turn;
    PullRule rule;
}
