module base.array;

import core.atomic : MemoryOrder, atomicLoad, atomicStore;
import core.stdc.stdlib : free, malloc, realloc;
import core.stdc.string : memcpy, memset;
import base.limbo : Limbo;

enum size_t LEAST_CAPACITY = 8;

enum Readers : ubyte {
    owner,
    concurrent,
}

size_t grownCapacity(size_t current, size_t needed) {
    if (current * 2 > needed) {
        return current * 2;
    } else if (needed < LEAST_CAPACITY) {
        return LEAST_CAPACITY;
    } else {
        return needed;
    }
}

struct Array(T) {
    T* ptr;
    size_t length;
    size_t capacity;
    Readers readers;
    Limbo* limbo;

    void admitReaders(Limbo* retired) {
        readers = Readers.concurrent;
        limbo = retired;
    }

    void reserve(size_t wanted) {
        if (wanted > capacity) {
            moveTo(grownCapacity(capacity, wanted));
        }
    }

    void moveTo(size_t count) {
        final switch (readers) {
            case Readers.owner:
                ptr = cast(T*) realloc(ptr, count * T.sizeof);
                assert(ptr !is null);
                break;
            case Readers.concurrent:
                T* moved = cast(T*) malloc(count * T.sizeof);
                assert(moved !is null);
                if (length > 0) {
                    memcpy(moved, ptr, length * T.sizeof);
                }
                T* old = ptr;
                atomicStore!(MemoryOrder.rel)(*cast(size_t*) &ptr, cast(size_t) moved);
                limbo.retire(old, capacity * T.sizeof);
                break;
        }
        capacity = count;
    }

    void publishLength(size_t count) {
        final switch (readers) {
            case Readers.owner:
                length = count;
                break;
            case Readers.concurrent:
                atomicStore!(MemoryOrder.rel)(length, count);
                break;
        }
    }

    void append(T value) {
        reserve(length + 1);
        static if (__traits(isPOD, T)) {
            ptr[length] = value;
        } else {
            memset(ptr + length, 0, T.sizeof);
            ptr[length] = value;
        }
        publishLength(length + 1);
    }

    void appendAll()(const(T)[] values) {
        static assert(__traits(isPOD, T));
        reserve(length + values.length);
        memcpy(ptr + length, values.ptr, values.length * T.sizeof);
        publishLength(length + values.length);
    }

    void resize(size_t newLength) {
        reserve(newLength);
        if (newLength > length) {
            memset(ptr + length, 0, (newLength - length) * T.sizeof);
        }
        publishLength(newLength);
    }

    void clear() {
        dropAll();
        length = 0;
    }

    void dropAll() {
        static if (!__traits(isPOD, T)) {
            foreach (ref value; ptr[0 .. length]) {
                value = T.init;
            }
        }
    }

    void removeAt(size_t index) {
        foreach (later; index + 1 .. length) {
            ptr[later - 1] = ptr[later];
        }
        static if (!__traits(isPOD, T)) {
            ptr[length - 1] = T.init;
        }
        length -= 1;
    }

    void shrink() {
        if (length == 0) {
            release();
        } else if (length < capacity) {
            moveTo(length);
        }
    }

    inout(T)[] slice() inout {
        final switch (readers) {
            case Readers.owner:
                return ptr[0 .. length];
            case Readers.concurrent:
                size_t count = atomicLoad!(MemoryOrder.acq)(*cast(const(size_t)*) &length);
                inout(T)* at = cast(inout(T)*) atomicLoad!(MemoryOrder.acq)(*cast(const(size_t)*) &ptr);
                return at[0 .. count];
        }
    }

    void release() {
        final switch (readers) {
            case Readers.owner:
                dropAll();
                free(ptr);
                break;
            case Readers.concurrent:
                limbo.retire(ptr, capacity * T.sizeof);
                break;
        }
        ptr = null;
        length = 0;
        capacity = 0;
    }
}
