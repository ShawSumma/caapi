module base.hashmap;

import core.atomic : MemoryOrder, atomicLoad, atomicStore;
import core.bitop : bsr;
import core.stdc.stdlib : calloc, free, malloc;
import core.stdc.string : memset;
import base.array : Readers;
import base.limbo : Limbo;
import base.numbers : GOLDEN_RATIO_BITS, higherOf, lowerOf;
import base.pages : giveBack;

enum ulong FIBONACCI_MULTIPLIER = GOLDEN_RATIO_BITS;
enum size_t TABLE_MULTIPLIER = cast(size_t)(FIBONACCI_MULTIPLIER >> (ulong.sizeof - size_t.sizeof) * 8);
enum size_t INITIAL_HASH_MAP_CAPACITY = 16;
enum size_t MIGRATED_SLOTS_PER_CHANGE = 8;
enum size_t MIGRATED_PUBLISHED_PER_CHANGE = 16;
enum size_t RELEASED_BYTES = 1 << 20;
enum size_t FULLEST_EIGHTHS = 6;
enum size_t EMPTIEST_EIGHTHS = 1;
enum size_t EIGHTHS = 8;
enum uint TAG_BITS = 7;
enum ubyte EMPTY = 0;
enum ubyte REMOVED = 1;
enum ubyte LIVE = 0x80;

enum Rebuild : ubyte {
    whole,
    stepped,
}

enum OnExisting : ubyte {
    replace,
    keep,
}

struct Present {
}

struct HashSlot(K, V) {
    K key;
    V value;
}

struct HashTable(K, V) {
    ubyte* controls;
    HashSlot!(K, V)* slots;
    size_t capacity;
    size_t used;
    size_t released;
    uint shift;

    void allocate(size_t count) {
        controls = cast(ubyte*) calloc(count, 1);
        slots = cast(HashSlot!(K, V)*) malloc(count * HashSlot!(K, V).sizeof);
        assert(controls !is null && slots !is null);
        capacity = count;
        used = 0;
        released = 0;
        shift = cast(uint)(size_t.sizeof * 8 - bsr(count));
    }

    size_t bytes() const {
        return capacity * (HashSlot!(K, V).sizeof + ubyte.sizeof);
    }

    static size_t hashOf(K key) {
        return key.toHash() * TABLE_MULTIPLIER;
    }

    ubyte tagOf(size_t hash) const {
        return cast(ubyte)(LIVE | ((hash >> (shift - TAG_BITS)) & (LIVE - 1)));
    }

    size_t homeOf(K key) const {
        return hashOf(key) >> shift;
    }

    size_t probe(K key, size_t hash) const {
        size_t mask = capacity - 1;
        ubyte tag = tagOf(hash);
        size_t index = hash >> shift;
        while (controls[index] != EMPTY && !(controls[index] == tag && slots[index].key == key)) {
            index = (index + 1) & mask;
        }
        return index;
    }

    size_t placeOf(K key, size_t hash) const {
        size_t mask = capacity - 1;
        ubyte tag = tagOf(hash);
        size_t index = hash >> shift;
        size_t buried = capacity;
        while (controls[index] != EMPTY && !(controls[index] == tag && slots[index].key == key)) {
            if (controls[index] == REMOVED && buried == capacity) {
                buried = index;
            }
            index = (index + 1) & mask;
        }
        if (controls[index] == EMPTY && buried < capacity) {
            return buried;
        } else {
            return index;
        }
    }

    inout(V)* find(K key) inout {
        if (capacity == 0) {
            return null;
        } else {
            size_t index = probe(key, hashOf(key));
            if (controls[index] == EMPTY) {
                return null;
            } else {
                return &slots[index].value;
            }
        }
    }

    void assign(K key, V value, OnExisting existing) {
        size_t hash = hashOf(key);
        size_t index = probe(key, hash);
        if (controls[index] == EMPTY) {
            controls[index] = tagOf(hash);
            slots[index] = HashSlot!(K, V)(key, value);
            used += 1;
        } else if (existing == OnExisting.replace) {
            slots[index].value = value;
        }
    }

    void erase(K key) {
        if (capacity > 0) {
            size_t mask = capacity - 1;
            size_t hole = probe(key, hashOf(key));
            if (controls[hole] != EMPTY) {
                size_t next = (hole + 1) & mask;
                while (controls[next] != EMPTY) {
                    if (((next - homeOf(slots[next].key)) & mask) >= ((next - hole) & mask)) {
                        controls[hole] = controls[next];
                        slots[hole] = slots[next];
                        hole = next;
                    }
                    next = (next + 1) & mask;
                }
                controls[hole] = EMPTY;
                used -= 1;
            }
        }
    }

    void bury(K key) {
        if (capacity > 0) {
            size_t index = probe(key, hashOf(key));
            if (controls[index] != EMPTY) {
                controls[index] = REMOVED;
            }
        }
    }

    void releaseBefore(size_t cursor) {
        if ((cursor - released) * HashSlot!(K, V).sizeof >= RELEASED_BYTES) {
            size_t edge = cursor;
            while (edge > released && controls[edge - 1] != EMPTY) {
                edge -= 1;
            }
            giveBack(slots, released * HashSlot!(K, V).sizeof, edge * HashSlot!(K, V).sizeof);
            giveBack(controls, released, edge);
            released = edge;
        }
    }

    void clear() {
        if (used > 0) {
            memset(controls, EMPTY, capacity);
        }
        used = 0;
    }

    void release() {
        free(controls);
        free(slots);
        this = HashTable.init;
    }
}

struct HashMap(K, V) {
    HashTable!(K, V) current;
    HashTable!(K, V) previous;
    HashTable!(K, V)* next;
    size_t migrated;
    size_t publishedBits;
    size_t live;
    Readers readers;
    Rebuild rebuild;
    Limbo* limbo;

    void admitReaders(Limbo* retired) {
        assert(current.capacity == 0 && publishedBits == 0);
        readers = Readers.concurrent;
        limbo = retired;
    }

    void admitSteppedReaders(Limbo* retired) {
        admitReaders(retired);
        rebuild = Rebuild.stepped;
    }

    inout(V)* find(K key) inout {
        final switch (readers) {
            case Readers.owner:
                inout(V)* found = current.find(key);
                if (found is null && previous.capacity > 0) {
                    size_t index = previous.probe(key, previous.hashOf(key));
                    if (index >= migrated && previous.controls[index] != EMPTY) {
                        found = &previous.slots[index].value;
                    }
                }
                return found;
            case Readers.concurrent:
                return cast(inout(V)*) findPublished(key);
        }
    }

    void change(alias act)(K key) {
        act(*find(key));
        if (next !is null) {
            V* moved = next.find(key);
            if (moved !is null) {
                act(*moved);
            }
        }
    }

    V* findPublished(K key) const {
        HashTable!(K, V)* table = cast(HashTable!(K, V)*) atomicLoad!(MemoryOrder.acq)(publishedBits);
        if (table is null) {
            return null;
        } else {
            size_t mask = table.capacity - 1;
            size_t hash = HashTable!(K, V).hashOf(key);
            ubyte tag = table.tagOf(hash);
            size_t index = hash >> table.shift;
            ubyte control = atomicLoad!(MemoryOrder.acq)(table.controls[index]);
            while (control != EMPTY && !(control == tag && table.slots[index].key == key)) {
                index = (index + 1) & mask;
                control = atomicLoad!(MemoryOrder.acq)(table.controls[index]);
            }
            if (control == EMPTY) {
                return null;
            } else {
                return &table.slots[index].value;
            }
        }
    }

    void insert(K key, V value) {
        final switch (readers) {
            case Readers.owner:
                if (current.capacity == 0) {
                    resize(INITIAL_HASH_MAP_CAPACITY);
                } else if ((current.used + 1) * EIGHTHS > current.capacity * FULLEST_EIGHTHS) {
                    resize(current.capacity * 2);
                }
                current.assign(key, value, OnExisting.replace);
                migrate(MIGRATED_SLOTS_PER_CHANGE);
                break;
            case Readers.concurrent:
                insertPublished(key, value);
                break;
        }
    }

    void remove(K key) {
        final switch (readers) {
            case Readers.owner:
                current.erase(key);
                previous.bury(key);
                migrate(MIGRATED_SLOTS_PER_CHANGE);
                shrinkIfSparse();
                break;
            case Readers.concurrent:
                removePublished(key);
                break;
        }
    }

    HashTable!(K, V)* published() {
        return cast(HashTable!(K, V)*) publishedBits;
    }

    void publish(HashTable!(K, V)* table) {
        atomicStore!(MemoryOrder.rel)(publishedBits, cast(size_t) table);
    }

    void insertPublished(K key, V value) {
        HashTable!(K, V)* table = published();
        if (table is null) {
            table = freshTable(live + 1);
            publish(table);
        } else if (next is null && (table.used + 1) * EIGHTHS > table.capacity * FULLEST_EIGHTHS) {
            table = startRebuild(table, live + 1);
        }
        size_t hash = HashTable!(K, V).hashOf(key);
        size_t index = table.placeOf(key, hash);
        if ((table.controls[index] & LIVE) == 0) {
            if (table.controls[index] == EMPTY) {
                table.used += 1;
            }
            table.slots[index] = HashSlot!(K, V)(key, value);
            atomicStore!(MemoryOrder.rel)(table.controls[index], table.tagOf(hash));
            live += 1;
        } else {
            table.slots[index].value = value;
        }
        if (next !is null) {
            next.assign(key, value, OnExisting.replace);
            migrateStep(table);
        }
    }

    void removePublished(K key) {
        HashTable!(K, V)* table = published();
        if (table !is null) {
            size_t index = table.probe(key, HashTable!(K, V).hashOf(key));
            if (table.controls[index] != EMPTY) {
                atomicStore!(MemoryOrder.rel)(table.controls[index], REMOVED);
                live -= 1;
                if (next is null && table.capacity > INITIAL_HASH_MAP_CAPACITY && live * EIGHTHS < table.capacity * EMPTIEST_EIGHTHS) {
                    table = startRebuild(table, live);
                }
            }
            if (next !is null) {
                next.erase(key);
                migrateStep(table);
            }
        }
    }

    HashTable!(K, V)* startRebuild(HashTable!(K, V)* table, size_t expected) {
        next = freshTable(expected);
        migrated = 0;
        final switch (rebuild) {
            case Rebuild.whole:
                migratePublished(table, table.capacity);
                return published();
            case Rebuild.stepped:
                return table;
        }
    }

    void migrateStep(HashTable!(K, V)* table) {
        migratePublished(table, MIGRATED_PUBLISHED_PER_CHANGE * higherOf(table.capacity / next.capacity, size_t(1)));
    }

    static HashTable!(K, V)* freshTable(size_t expected) {
        size_t capacity = INITIAL_HASH_MAP_CAPACITY;
        while (capacity * FULLEST_EIGHTHS < expected * EIGHTHS * 2) {
            capacity *= 2;
        }
        HashTable!(K, V)* made = cast(HashTable!(K, V)*) malloc(HashTable!(K, V).sizeof);
        assert(made !is null);
        *made = HashTable!(K, V).init;
        made.allocate(capacity);
        return made;
    }

    void migratePublished(HashTable!(K, V)* table, size_t count) {
        size_t end = lowerOf(migrated + count, table.capacity);
        foreach (index; migrated .. end) {
            if ((table.controls[index] & LIVE) != 0) {
                next.assign(table.slots[index].key, table.slots[index].value, OnExisting.keep);
            }
        }
        migrated = end;
        if (migrated == table.capacity) {
            publish(next);
            retireTable(table);
            next = null;
            migrated = 0;
        }
    }

    void retireTable(HashTable!(K, V)* table) {
        limbo.retire(table.controls, table.capacity);
        limbo.retire(table.slots, table.capacity * HashSlot!(K, V).sizeof);
        limbo.retire(table, HashTable!(K, V).sizeof);
    }

    static void freeTable(HashTable!(K, V)* table) {
        if (table !is null) {
            table.release();
            free(table);
        }
    }

    pragma(inline, false) void shrinkIfSparse() {
        if (previous.capacity == 0 && current.capacity > INITIAL_HASH_MAP_CAPACITY && current.used * EIGHTHS < current.capacity * EMPTIEST_EIGHTHS) {
            resize(current.capacity / 2);
        }
    }

    void clear() {
        final switch (readers) {
            case Readers.owner:
                current.clear();
                previous.release();
                break;
            case Readers.concurrent:
                HashTable!(K, V)* table = published();
                if (table !is null) {
                    publish(null);
                    retireTable(table);
                }
                freeTable(next);
                next = null;
                live = 0;
                break;
        }
        migrated = 0;
    }

    void resize(size_t capacity) {
        migrate(previous.capacity);
        previous = current;
        current.allocate(capacity);
        migrated = 0;
    }

    void migrate(size_t count) {
        size_t end = lowerOf(migrated + count, previous.capacity);
        foreach (index; migrated .. end) {
            if ((previous.controls[index] & LIVE) != 0) {
                current.assign(previous.slots[index].key, previous.slots[index].value, OnExisting.keep);
            }
        }
        migrated = end;
        if (previous.capacity > 0 && migrated == previous.capacity) {
            previous.release();
            migrated = 0;
        } else {
            previous.releaseBefore(migrated);
        }
    }

    int opApply(scope int delegate(ref const K, ref V) visit) {
        return visitLive(this, visit);
    }

    int opApply(scope int delegate(ref const K, ref const V) visit) const {
        return visitLive(this, visit);
    }

    void release() {
        freeTable(published());
        publishedBits = 0;
        freeTable(next);
        next = null;
        live = 0;
        current.release();
        previous.release();
        migrated = 0;
    }
}

int visitLive(M, D)(ref M map, D visit) {
    final switch (map.readers) {
        case Readers.owner:
            return visitOwned(map, visit);
        case Readers.concurrent:
            return visitPublished(map, visit);
    }
}

int visitPublished(M, D)(ref M map, D visit) {
    int result = 0;
    typeof(map.current)* table = cast(typeof(map.current)*) map.publishedBits;
    if (table !is null) {
        foreach (index; 0 .. table.capacity) {
            if (result == 0 && (table.controls[index] & LIVE) != 0) {
                result = visit(table.slots[index].key, table.slots[index].value);
            }
        }
    }
    return result;
}

int visitOwned(M, D)(ref M map, D visit) {
    int result = 0;
    foreach (index; 0 .. map.current.capacity) {
        if (result == 0 && (map.current.controls[index] & LIVE) != 0) {
            result = visit(map.current.slots[index].key, map.current.slots[index].value);
        }
    }
    foreach (index; map.migrated .. map.previous.capacity) {
        if (result == 0 && (map.previous.controls[index] & LIVE) != 0 && map.current.find(map.previous.slots[index].key) is null) {
            result = visit(map.previous.slots[index].key, map.previous.slots[index].value);
        }
    }
    return result;
}
