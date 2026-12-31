module common.finish;

enum uint DYE_SHIFT = 8;
enum ubyte USUAL_MAKE = 0;
enum ubyte UNDYED = 0;

struct Finish {
    ubyte make = USUAL_MAKE;
    ubyte dye = UNDYED;

    bool isPlain() const {
        return make == USUAL_MAKE && dye == UNDYED;
    }

    uint packed() const {
        return dye << DYE_SHIFT | make;
    }
}
