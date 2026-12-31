module base.own;

import core.stdc.stdlib : calloc, free;
import core.stdc.string : memcpy;
import base.numbers : higherOf;

struct Own(T) {
    size_t held;
    uint count;

    this(this) {
        if (count > 0) {
            held = laid(slice(), count);
        }
    }

    ~this() {
        static if (!__traits(isPOD, T)) {
            foreach (ref value; (cast(T*) held)[0 .. count]) {
                value = T.init;
            }
        }
        free(cast(void*) held);
    }

    static size_t laid(const(T)[] from, uint length) {
        T* made = cast(T*) calloc(length, T.sizeof);
        assert(made !is null);
        static if (__traits(isPOD, T)) {
            if (from.length > 0) {
                memcpy(made, from.ptr, from.length * T.sizeof);
            }
        } else {
            foreach (index, ref value; from) {
                made[index] = *cast(T*) &value;
            }
        }
        static if (!__traits(isZeroInit, T)) {
            foreach (ref value; made[from.length .. length]) {
                value = T.init;
            }
        }
        return cast(size_t) made;
    }

    static Own sized(uint length) {
        Own made;
        if (length > 0) {
            made.held = laid(null, length);
            made.count = length;
        }
        return made;
    }

    static Own of(const(T)[] given...) {
        Own made;
        if (given.length > 0) {
            made.held = laid(given, cast(uint) given.length);
            made.count = cast(uint) given.length;
        }
        return made;
    }

    pragma(inline, true) T at()(size_t index) const {
        if (index < count) {
            return (cast(const(T)*) held)[index];
        } else {
            return T.init;
        }
    }

    const(T)[] slice() const return {
        return (cast(const(T)*) held)[0 .. count];
    }

    ref T reach(size_t index) return {
        if (index >= count) {
            Own wider;
            wider.held = laid(slice(), cast(uint) index + 1);
            wider.count = cast(uint) index + 1;
            this = wider;
        }
        return (cast(T*) held)[index];
    }

    void add(T item) {
        reach(count) = item;
    }

    bool opEquals()(auto ref const Own other) const {
        uint most = higherOf(count, other.count);
        uint index = 0;
        while (index < most && at(index) == other.at(index)) {
            index += 1;
        }
        return index == most;
    }
}
