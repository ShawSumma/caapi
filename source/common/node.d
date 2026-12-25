module common.node;

import core.atomic : atomicLoad, atomicOp, cas;
import core.stdc.math : coshf, floorf, logf, powf;
import core.stdc.stdlib : free, malloc;
import base.maybe : Maybe;
import base.vector3 : Vec3;
import common.graph : NodeId;
import common.material : MaterialTable = Materials, isGlowing, isSeeThrough;
import contract.material : MOST_MATERIALS, Material;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT, NODE_RADIUS, cubeScale;

enum ubyte GROUND_PART = CORNER_COUNT + FACE_COUNT;
enum ubyte RELIEF_PART = GROUND_PART + 1;
enum uint AWAITED_PARTS = RELIEF_PART + FACE_COUNT;

enum float DENSITY_EXPONENT = -4.0f / 3.0f;
enum uint FLAG_SHIFT = 56;
enum uint POINTER_BITS = 48;
enum ulong VOXEL_MASK = (1UL << POINTER_BITS) - 1;
enum ulong REMESH_BIT = 1UL << POINTER_BITS;
enum ulong LAYERED_BIT = 1UL << (POINTER_BITS + 1);
enum uint DRAWN_SHIFT = POINTER_BITS + 2;
enum ulong COARSE_DRAWN_BIT = 1UL << (POINTER_BITS + 4);
enum ulong FINE_WAITING_BIT = 1UL << (POINTER_BITS + 5);
enum ulong RESOLVING_BIT = 1UL << (POINTER_BITS + 6);
enum uint STATE_SHIFT = FLAG_SHIFT;
enum uint PREDICTED_SHIFT = FLAG_SHIFT + 2;
enum ulong FIELD_MASK = 3;
enum ulong DEFERRED_BIT = 1UL << (FLAG_SHIFT + 4);
enum ulong QUEUED_BIT = 1UL << (FLAG_SHIFT + 5);
enum ulong EDITED_BIT = 1UL << (FLAG_SHIFT + 6);
enum ulong GLOW_BIT = 1UL << (FLAG_SHIFT + 7);

struct ChunkId {
    NodeId node;
    Corner corner;

    size_t toHash() const {
        return node.toHash() + corner;
    }
}

struct ChunkSlot {
    uint slot;
    Corner corner;

    static ChunkSlot fromIndex(size_t index) {
        return ChunkSlot(cast(uint)(index / CORNER_COUNT), cast(Corner)(index % CORNER_COUNT));
    }

    size_t toHash() const {
        return cast(size_t) slot * CORNER_COUNT + corner;
    }
}

struct Awaited {
    uint slot;
    ubyte part;

    size_t toHash() const {
        return cast(size_t) slot * AWAITED_PARTS + part;
    }
}

enum Level : ubyte {
    fine,
    coarse,
}

enum uint COARSE_SCALE = 2;

enum BlockShape : ubyte {
    evenVolume,
    evenEdges,
}

float cellRatioFor(BlockShape shape, ubyte dimension) {
    final switch (shape) {
        case BlockShape.evenVolume:
            return powf(coshf(NODE_RADIUS), DENSITY_EXPONENT / dimension);
        case BlockShape.evenEdges:
            return powf(1.0f - cubeScale() * cubeScale(), 1.0f / dimension);
    }
}

struct ChunkLayout {
    float kleinToCube;
    float cellRatio;
    float cubeSpan;
    float logRatio;
    ubyte dimension;

    static ChunkLayout make(ubyte dimension, BlockShape shape) {
        float cellRatio = cellRatioFor(shape, dimension);
        return ChunkLayout(1 / cubeScale(), cellRatio, 1.0f - powf(cellRatio, dimension), logf(cellRatio), dimension);
    }

    float gridToCube(float grid) const {
        return (1.0f - powf(cellRatio, grid)) / cubeSpan;
    }

    float cubeToGrid(float cube) const {
        float remaining = 1.0f - cube * cubeSpan;
        if (remaining > 0) {
            return logf(remaining) / logRatio;
        } else {
            return float.infinity;
        }
    }

    float gridToKlein(float grid) const {
        return gridToCube(grid) / kleinToCube;
    }

    float kleinToGrid(float klein) const {
        return cubeToGrid(klein * kleinToCube);
    }

    Vec3!float cellCenter(Vec3!int cell) const {
        return Vec3!float(cellCenterAlong(cell.x), cellCenterAlong(cell.y), cellCenterAlong(cell.z));
    }

    float cellCenterAlong(int cell) const {
        return gridToCube(cell + 0.5f);
    }

    Maybe!int kleinToCell(float klein) const {
        float grid = floorf(kleinToGrid(klein));
        if (grid >= 0.0f && grid < cast(float) dimension) {
            return Maybe!int.of(cast(int) grid);
        } else {
            return Maybe!int.init;
        }
    }
}

size_t cellCount(ubyte dimension) {
    return cast(size_t) dimension * dimension * dimension;
}

pragma(inline, true) size_t cellIndex(ubyte dimension, uint x, uint y, uint z) {
    return x + dimension * (y + cast(size_t) dimension * z);
}

struct Voxels {
    size_t bits;

    static Voxels filled(Material material) {
        return Voxels(material.id);
    }

    pragma(inline, true) bool isUniform() const {
        return bits < MOST_MATERIALS;
    }

    bool isFilledWith(Material material) const {
        return bits == material.id;
    }

    bool isOpaqueFill(ref const MaterialTable materials) const {
        return isUniform() && !materials.isSeeThrough(Material(cast(ubyte) bits));
    }

    Material fill() const {
        assert(isUniform());
        return Material(cast(ubyte) bits);
    }

    pragma(inline, true) Material at(size_t index) const {
        if (isUniform()) {
            return Material(cast(ubyte) bits);
        } else {
            return (cast(const(Material)*) bits)[index];
        }
    }

    const(Material)[] cells(ubyte dimension) const {
        assert(!isUniform());
        return (cast(const(Material)*) bits)[0 .. cellCount(dimension)];
    }

    Material[] toDense(ubyte dimension) {
        size_t count = cellCount(dimension);
        if (isUniform()) {
            Material* memory = cast(Material*) malloc(count);
            memory[0 .. count] = Material(cast(ubyte) bits);
            bits = cast(size_t) memory;
        }
        return (cast(Material*) bits)[0 .. count];
    }

    void compress(ubyte dimension) {
        if (!isUniform()) {
            const(Material)[] all = cells(dimension);
            size_t index = 1;
            while (index < all.length && all[index] == all[0]) {
                index += 1;
            }
            if (index == all.length) {
                Material first = all[0];
                release();
                bits = first.id;
            }
        }
    }

    void release() {
        if (!isUniform()) {
            free(cast(void*) bits);
            bits = Material.none.id;
        }
    }
}

enum ChunkState : ubyte {
    fresh,
    generating,
    populated,
    dropped,
}

enum Occupancy : ubyte {
    unknown,
    full,
    empty,
}

enum Glow : ubyte {
    none,
    shown,
}

Glow glowOf(ref const MaterialTable materials, const(Voxels) voxels, ubyte dimension) {
    size_t count = 1;
    if (!voxels.isUniform()) {
        count = cellCount(dimension);
    }
    size_t index = 0;
    while (index < count && !materials.isGlowing(voxels.at(index))) {
        index += 1;
    }
    if (index < count) {
        return Glow.shown;
    } else {
        return Glow.none;
    }
}

enum Materials : ubyte {
    resolved,
    deferred,
}

enum Drawn : ubyte {
    none,
    partial,
    whole,
    lost,
}

struct Chunk {
    ulong word;

    pragma(inline, true) const(Voxels) voxels() const {
        return Voxels(cast(size_t)(word & VOXEL_MASK));
    }

    void voxels(Voxels value) {
        assert((value.bits & ~VOXEL_MASK) == 0);
        word = (word & ~VOXEL_MASK) | value.bits;
    }

    void releaseVoxels() {
        Voxels held = voxels;
        held.release();
        voxels = held;
    }

    Material[] denseVoxels(ubyte dimension) {
        Voxels held = voxels;
        Material[] cells = held.toDense(dimension);
        voxels = held;
        return cells;
    }

    pragma(inline, true) ChunkState state() const {
        return cast(ChunkState)((word >> STATE_SHIFT) & FIELD_MASK);
    }

    void state(ChunkState value) {
        word = (word & ~(FIELD_MASK << STATE_SHIFT)) | (cast(ulong) value << STATE_SHIFT);
    }

    ChunkState loadState() const {
        return cast(ChunkState)((atomicLoad(*cast(const(shared(ulong))*) &word) >> STATE_SHIFT) & FIELD_MASK);
    }

    bool casState(ChunkState expected, ChunkState wanted) {
        ulong seen = atomicLoad(*cast(shared(ulong)*) &word);
        while (((seen >> STATE_SHIFT) & FIELD_MASK) == expected && !cas(cast(shared(ulong)*) &word, seen, (seen & ~(FIELD_MASK << STATE_SHIFT)) | (cast(ulong) wanted << STATE_SHIFT))) {
            seen = atomicLoad(*cast(shared(ulong)*) &word);
        }
        return ((seen >> STATE_SHIFT) & FIELD_MASK) == expected;
    }

    Occupancy predicted() const {
        return cast(Occupancy)((word >> PREDICTED_SHIFT) & FIELD_MASK);
    }

    void predicted(Occupancy value) {
        word = (word & ~(FIELD_MASK << PREDICTED_SHIFT)) | (cast(ulong) value << PREDICTED_SHIFT);
    }

    bool hasDeferredMaterials() const {
        return (word & DEFERRED_BIT) != 0;
    }

    void materials(Materials value) {
        if (value == Materials.deferred) {
            word |= DEFERRED_BIT;
        } else {
            word &= ~DEFERRED_BIT;
        }
    }

    bool isResolving() const {
        return (word & RESOLVING_BIT) != 0;
    }

    void markResolving() {
        word |= RESOLVING_BIT;
    }

    void unmarkResolving() {
        word &= ~RESOLVING_BIT;
    }

    bool isQueued() const {
        return (word & QUEUED_BIT) != 0;
    }

    void markQueued() {
        word |= QUEUED_BIT;
    }

    void unmarkQueued() {
        word &= ~QUEUED_BIT;
    }

    bool isFineWaiting() const {
        return (word & FINE_WAITING_BIT) != 0;
    }

    void markFineWaiting() {
        word |= FINE_WAITING_BIT;
    }

    void unmarkFineWaiting() {
        word &= ~FINE_WAITING_BIT;
    }

    bool claimQueued() {
        ulong seen = atomicLoad(*cast(shared(ulong)*) &word);
        while ((seen & QUEUED_BIT) == 0 && !cas(cast(shared(ulong)*) &word, seen, seen | QUEUED_BIT)) {
            seen = atomicLoad(*cast(shared(ulong)*) &word);
        }
        return (seen & QUEUED_BIT) == 0;
    }

    Drawn drawn() const {
        return cast(Drawn)((word >> DRAWN_SHIFT) & FIELD_MASK);
    }

    Level drawnLevel() const {
        if ((word & COARSE_DRAWN_BIT) != 0) {
            return Level.coarse;
        } else {
            return Level.fine;
        }
    }

    void drawnLevel(Level value) {
        if (value == Level.coarse) {
            word |= COARSE_DRAWN_BIT;
        } else {
            word &= ~COARSE_DRAWN_BIT;
        }
    }

    void drawn(Drawn value) {
        word = (word & ~(FIELD_MASK << DRAWN_SHIFT)) | (cast(ulong) value << DRAWN_SHIFT);
    }

    bool isGlowing() const {
        return (word & GLOW_BIT) != 0;
    }

    void glow(Glow value) {
        if (value == Glow.shown) {
            word |= GLOW_BIT;
        } else {
            word &= ~GLOW_BIT;
        }
    }

    bool isEdited() const {
        return (word & EDITED_BIT) != 0;
    }

    bool isLayered() const {
        return (word & LAYERED_BIT) != 0;
    }

    void markLayered() {
        word |= LAYERED_BIT;
    }

    void unmarkLayered() {
        word &= ~LAYERED_BIT;
    }

    void markEdited() {
        word |= EDITED_BIT;
    }

    void markRemesh() {
        atomicOp!"|="(*cast(shared(ulong)*) &word, REMESH_BIT);
    }

    bool takeRemesh() {
        ulong seen = atomicLoad(*cast(shared(ulong)*) &word);
        while ((seen & REMESH_BIT) != 0 && !cas(cast(shared(ulong)*) &word, seen, seen & ~REMESH_BIT)) {
            seen = atomicLoad(*cast(shared(ulong)*) &word);
        }
        return (seen & REMESH_BIT) != 0;
    }
}

static assert(Chunk.sizeof == 8);
