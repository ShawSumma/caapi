module base.limbo;

import core.stdc.stdlib : free;
import base.array : Array;
import base.pages : unmapPages;

enum Disposal : ubyte {
    freed,
    unmapped,
}

struct Retired {
    void* memory;
    size_t bytes;
    Disposal disposal;
}

struct Limbo {
    Array!Retired retired;
    size_t heldBytes;

    void retire(void* memory, size_t bytes) {
        if (memory !is null) {
            retired.append(Retired(memory, bytes, Disposal.freed));
            heldBytes += bytes;
        }
    }

    void retireMapped(void* memory, size_t bytes) {
        if (memory !is null) {
            retired.append(Retired(memory, bytes, Disposal.unmapped));
            heldBytes += bytes;
        }
    }

    void empty() {
        foreach (item; retired.slice()) {
            final switch (item.disposal) {
                case Disposal.freed:
                    free(item.memory);
                    break;
                case Disposal.unmapped:
                    unmapPages(item.memory, item.bytes);
                    break;
            }
        }
        retired.clear();
        heldBytes = 0;
    }

    void release() {
        empty();
        retired.release();
    }
}

__gshared Limbo limbo;
