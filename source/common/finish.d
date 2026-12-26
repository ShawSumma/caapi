module common.finish;

enum uint MAKE_BITS = 5;
enum uint DYE_BITS = 3;
enum uint MAKE_SLOTS = 1 << MAKE_BITS;
enum uint DYE_SLOTS = 1 << DYE_BITS;
enum ubyte USUAL_MAKE = 0;
enum ubyte UNDYED = 0;

struct Finish {
    ubyte make = USUAL_MAKE;
    ubyte dye = UNDYED;

    bool isPlain() const {
        return make == USUAL_MAKE && dye == UNDYED;
    }

    uint packed() const {
        return dye << MAKE_BITS | make;
    }

    bool isKnown() const {
        return make < MAKE_SLOTS && dye < DYE_SLOTS;
    }
}
