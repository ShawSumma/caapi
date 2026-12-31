module client.lightpass;

import core.stdc.math : logf, roundf;
import core.stdc.stdlib : free, malloc;
import core.stdc.string : memcpy, memmove, memset;
import base.array : Array;
import base.clock : Deadline, PhaseTimes, nowMilliseconds;
import base.maybe : Maybe;
import base.numbers : clamped, higherOf, lowerOf;
import base.parallel : Executor, ParallelJob;
import base.vector3 : Vec3;
import client.meshing : paddedCellCount, paddedIndex;
import client.ranks : Ranking, Vantage, sortByRank;
import common.chunks : Cause, LightRank, LightWork;
import common.color : srgbToLinear;
import common.graph : Graph, NodeContent;
import common.lightfield : ChunkLight, GLOW_CHANNELS, LightMark, LightStage, MOST_LEVEL, MOST_ROOM, OPEN_LEVEL, QUEUED_MARKS, airOf, glowIn, glowOfLevels, roomIn, skyIn;
import common.material : ByteColor, Materials, isGlowing, isSeeThrough, materialAt, materialCount;
import common.neighbors : EVERY_SIDE, acrossBorder, borderCrossed, chunkNeighborSlot, indexIn, isOutside, needsMesh, touchChunksPast;
import common.node : Chunk, ChunkSlot, ChunkState, cellCount;
import common.worldgen.burial : isPastUnderside;
import common.worldgen.gravity : stepUpIn;
import geometry.cube : AXIS_COUNT, DIRECTIONS, Direction, Sign, beyondBoundary, boundaryOf;
import geometry.honeycomb : CORNER_COUNT, Corner, Face, faces;

enum float LIGHT_STEP = 0.85f;
enum uint CORNERS_AROUND = 1 << AXIS_COUNT;
enum float BYTE_MOST = 255;
enum uint AIR_FIELD = 0;
enum uint GLOW_FIELD = 1;
enum uint LEVEL_FIELDS = GLOW_FIELD + GLOW_CHANNELS;
enum size_t LIGHT_GRAIN = 8;
enum size_t LIGHT_BATCH = 2048;
enum size_t LEAST_TIMED_MARKS = 64;
enum double MOST_MARKING_SHARE = 0.5;
enum double LEAST_MARKING_MILLISECONDS = 0.5;
enum double RERANK_TRAVEL = 0.25;

alias Emissions = Array!(ubyte[GLOW_CHANNELS]);

struct LightMade {
    ChunkSlot slot;
    ChunkLight light;
    ubyte crossed;
    ubyte lapsed;
}

enum Surroundings : ubyte {
    whole,
    partial,
}

struct MissingNode {
    uint from;
    Maybe!Face side;

    static MissingNode across(ChunkSlot chunk, Direction direction) {
        if (direction.sign == Sign.plus) {
            return MissingNode(chunk.slot);
        } else {
            return MissingNode(chunk.slot, Maybe!Face.of(chunk.corner.faces[direction.axis]));
        }
    }
}

enum DeepBeside : ubyte {
    passedOver,
    awaited,
}

DeepBeside deepBeside(ref const Graph graph, ChunkSlot chunk) {
    if (graph.nodeAt(chunk.slot).content == NodeContent.deep && graph.isPastUnderside(chunk.slot)) {
        return DeepBeside.awaited;
    } else {
        return DeepBeside.passedOver;
    }
}

struct Around {
    DeepBeside deep;
    Array!ChunkSlot* found;
    Array!MissingNode* missing;
    Surroundings known;

    bool isGoing() const {
        return known == Surroundings.whole || found !is null || missing !is null;
    }
}

bool isPresent(ref const Graph graph, ChunkSlot chunk) {
    return graph.chunks.lightAt(chunk).marks.has(LightMark.known) || graph.chunks.at(chunk).state == ChunkState.populated;
}

uint cornerNear(ubyte dimension, Vec3!int cell) {
    uint corner = 0;
    foreach (axis; 0 .. AXIS_COUNT) {
        if (cell[axis] >= dimension / 2) {
            corner |= 1u << axis;
        }
    }
    return corner;
}

void walkAround(ref const Graph graph, ChunkSlot chunk, Vec3!int cell, ref Around around) {
    foreach (axis; 0 .. AXIS_COUNT) {
        if (around.isGoing() && isOutside(graph.layout.dimension, cell[axis])) {
            Direction direction = borderCrossed(cell, axis);
            Maybe!ChunkSlot beside = graph.chunkNeighborSlot(chunk, direction);
            if (beside.exists && isPresent(graph, beside.value)) {
                Vec3!int moved = acrossBorder(graph.layout.dimension, chunk.corner, cell, direction);
                if (around.found !is null && graph.chunks.lightAt(beside.value).isRingLackingAt(cornerNear(graph.layout.dimension, moved)) && isCornerWhole(graph, beside.value, cornerNear(graph.layout.dimension, moved))) {
                    around.found.append(beside.value);
                }
                walkAround(graph, beside.value, moved, around);
            } else if (!beside.exists || around.deep == DeepBeside.awaited || graph.nodeAt(beside.value.slot).content != NodeContent.deep) {
                around.known = Surroundings.partial;
                if (around.missing !is null) {
                    around.missing.append(MissingNode.across(chunk, direction));
                }
            }
        }
    }
}

void walkPast(ref const Graph graph, ChunkSlot chunk, uint corner, ref Around around) {
    Vec3!int cell;
    foreach (axis; 0 .. AXIS_COUNT) {
        Sign sign = Sign.minus;
        if ((corner & (1u << axis)) != 0) {
            sign = Sign.plus;
        }
        cell[axis] = beyondBoundary(graph.layout.dimension, sign);
    }
    walkAround(graph, chunk, cell, around);
}

bool isCornerWhole(ref const Graph graph, ChunkSlot chunk, uint corner) {
    Around around = Around(deepBeside(graph, chunk));
    walkPast(graph, chunk, corner, around);
    return around.known == Surroundings.whole;
}

void findAround(ref const Graph graph, ChunkSlot chunk, ref Array!ChunkSlot found) {
    Around around = Around(deepBeside(graph, chunk), &found);
    foreach (corner; 0 .. CORNERS_AROUND) {
        walkPast(graph, chunk, corner, around);
    }
}

void findMissing(ref const Graph graph, ChunkSlot chunk, ref Array!MissingNode missing) {
    Around around = Around(deepBeside(graph, chunk), null, &missing);
    foreach (corner; 0 .. CORNERS_AROUND) {
        walkPast(graph, chunk, corner, around);
    }
}

bool isSurrounded(ref const Graph graph, ChunkSlot chunk, ref ubyte lacking) {
    Around around = Around(deepBeside(graph, chunk));
    uint looked = 0;
    uint first = lacking;
    while (looked < CORNERS_AROUND && around.isGoing()) {
        lacking = cast(ubyte)((first + looked) % CORNERS_AROUND);
        walkPast(graph, chunk, lacking, around);
        looked += 1;
    }
    return around.known == Surroundings.whole;
}

struct BesideLight {
    const(ChunkLight)* held;
    ushort assumed;

    ushort airAt(size_t index) const {
        if (held is null) {
            return assumed;
        } else {
            return held.airAt(index);
        }
    }

    ushort glowAt(size_t index) const {
        if (held is null) {
            return 0;
        } else {
            return held.glowAt(index);
        }
    }

    bool isOpen() const {
        return (held is null || held.air is null) && roomIn(airAt(0)) == MOST_ROOM;
    }

    bool isGlowing() const {
        return held !is null && held.glow !is null;
    }
}

struct Besides {
    BesideLight[DIRECTIONS.length] sides;

    static Besides of(ref const Graph graph, ChunkSlot chunk) {
        Besides made;
        foreach (side, direction; DIRECTIONS) {
            made.sides[side] = lightBeside(graph, chunk, graph.chunkNeighborSlot(chunk, direction));
        }
        return made;
    }

    bool isOpen() const {
        size_t side = 0;
        while (side < sides.length && sides[side].isOpen()) {
            side += 1;
        }
        return side == sides.length;
    }

    bool isGlowing() const {
        size_t side = 0;
        while (side < sides.length && !sides[side].isGlowing()) {
            side += 1;
        }
        return side < sides.length;
    }
}

BesideLight lightBeside(ref const Graph graph, ChunkSlot chunk, Maybe!ChunkSlot beside) {
    if (beside.exists && graph.chunks.lightAt(beside.value).marks.has(LightMark.known)) {
        return BesideLight(graph.chunks.lightAt(beside.value));
    } else if (beside.exists && graph.nodeAt(beside.value.slot).content == NodeContent.deep && deepBeside(graph, chunk) == DeepBeside.passedOver) {
        return BesideLight(null, airOf(0, 0));
    } else {
        return BesideLight(null, airOf(MOST_ROOM, 0));
    }
}

void eachPast(alias visit)(ubyte dimension, Direction direction) {
    Vec3!int past;
    past[direction.axis] = beyondBoundary(dimension, direction.sign);
    foreach (j; 0 .. dimension) {
        foreach (i; 0 .. dimension) {
            past[(direction.axis + 1) % AXIS_COUNT] = i;
            past[(direction.axis + 2) % AXIS_COUNT] = j;
            visit(past);
        }
    }
}

void eachCell(alias visit)(ubyte dimension) {
    size_t index = 0;
    foreach (z; 0 .. dimension) {
        foreach (y; 0 .. dimension) {
            size_t row = paddedIndex(dimension, Vec3!int(0, y, z));
            foreach (x; 0 .. dimension) {
                visit(index, row + x);
                index += 1;
            }
        }
    }
}

void eachCellBack(alias visit)(ubyte dimension) {
    size_t index = cellCount(dimension);
    foreach_reverse (z; 0 .. dimension) {
        foreach_reverse (y; 0 .. dimension) {
            size_t row = paddedIndex(dimension, Vec3!int(0, y, z));
            foreach_reverse (x; 0 .. dimension) {
                index -= 1;
                visit(index, row + x);
            }
        }
    }
}

bool isSameAt(LightStage stage, ref const ChunkLight before, ref const ChunkLight after, size_t index) {
    if (stage == LightStage.room) {
        return roomIn(before.airAt(index)) == roomIn(after.airAt(index));
    } else {
        return before.airAt(index) == after.airAt(index) && before.glowAt(index) == after.glowAt(index);
    }
}

bool isLapsedAt(LightStage stage, ref const ChunkLight before, ref const ChunkLight after, size_t index) {
    if (stage == LightStage.room) {
        return roomIn(after.airAt(index)) > roomIn(before.airAt(index));
    } else {
        uint channel = 0;
        while (channel < GLOW_CHANNELS && glowIn(after.glowAt(index), channel) >= glowIn(before.glowAt(index), channel)) {
            channel += 1;
        }
        return channel < GLOW_CHANNELS || skyIn(after.airAt(index)) < skyIn(before.airAt(index));
    }
}

bool isUniform(ref const ChunkLight light) {
    return light.air is null && light.glow is null;
}

size_t distinctCells(ref const ChunkLight before, ref const ChunkLight after, ubyte dimension) {
    if (before.isUniform() && after.isUniform()) {
        return 1;
    } else {
        return cellCount(dimension);
    }
}

ubyte levelOf(float linear) {
    if (linear > 0) {
        return cast(ubyte) roundf(clamped(MOST_LEVEL - logf(linear) / logf(LIGHT_STEP), 0.0f, cast(float) MOST_LEVEL));
    } else {
        return 0;
    }
}

ubyte mostBeside(const(ubyte)* at, size_t side) {
    ubyte low = higherOf(*(at - 1), higherOf(*(at - side), *(at - side * side)));
    ubyte high = higherOf(*(at + 1), higherOf(*(at + side), *(at + side * side)));
    return higherOf(low, high);
}

ubyte leastBeside(const(ubyte)* at, size_t side) {
    ubyte low = lowerOf(*(at - 1), lowerOf(*(at - side), *(at - side * side)));
    ubyte high = lowerOf(*(at + 1), lowerOf(*(at + side), *(at + side * side)));
    return lowerOf(low, high);
}

ubyte broughtTo(const(ubyte)* at, size_t side, ptrdiff_t up) {
    ubyte brought = cast(ubyte)(higherOf(mostBeside(at, side), cast(ubyte) 1) - 1);
    if (*(at + up) >= OPEN_LEVEL) {
        return higherOf(brought, OPEN_LEVEL);
    } else {
        return brought;
    }
}

bool isGaining(const(ubyte)* field, ref const ChunkLight room, ubyte dimension, ptrdiff_t up) {
    bool gaining = false;
    foreach (direction; DIRECTIONS) {
        void test(Vec3!int past) {
            Vec3!int inside = past;
            inside[direction.axis] = boundaryOf(dimension, direction.sign);
            size_t inPadded = paddedIndex(dimension, inside);
            if (broughtTo(field + inPadded, dimension + 2, up) > field[inPadded] && roomIn(room.airAt(indexIn(dimension, inside))) != 0) {
                gaining = true;
            }
        }
        if (!gaining) {
            eachPast!test(dimension, direction);
        }
    }
    return gaining;
}

uint channelsBrought(ref const ChunkLight before, ref const Besides beside, ubyte dimension, Corner corner) {
    uint brought = 0;
    foreach (side, direction; DIRECTIONS) {
        void test(Vec3!int past) {
            ushort there = beside.sides[side].glowAt(indexIn(dimension, acrossBorder(dimension, corner, past, direction)));
            if (there != 0) {
                Vec3!int inside = past;
                inside[direction.axis] = boundaryOf(dimension, direction.sign);
                size_t index = indexIn(dimension, inside);
                if (roomIn(before.airAt(index)) != 0) {
                    foreach (channel; 0 .. GLOW_CHANNELS) {
                        brought |= cast(uint)(glowIn(there, channel) > glowIn(before.glowAt(index), channel) + 1) << channel;
                    }
                }
            }
        }
        if (beside.sides[side].isGlowing()) {
            eachPast!test(dimension, direction);
        }
    }
    return brought;
}

bool isNarrowing(ref const ChunkLight room, ref const Besides beside, ubyte dimension, Corner corner) {
    bool narrowing = false;
    foreach (side, direction; DIRECTIONS) {
        void test(Vec3!int past) {
            Vec3!int inside = past;
            inside[direction.axis] = boundaryOf(dimension, direction.sign);
            uint there = roomIn(beside.sides[side].airAt(indexIn(dimension, acrossBorder(dimension, corner, past, direction))));
            if (there + 1 < roomIn(room.airAt(indexIn(dimension, inside)))) {
                narrowing = true;
            }
        }
        if (!narrowing && !beside.sides[side].isOpen()) {
            eachPast!test(dimension, direction);
        }
    }
    return narrowing;
}

enum Openness : ubyte {
    closed,
    open,
}

struct Spreading {
    Openness* open;
    Array!uint brightened;

    void setup(ubyte dimension) {
        open = cast(Openness*) malloc(paddedCellCount(dimension));
        open[0 .. paddedCellCount(dimension)] = Openness.closed;
    }

    void release() {
        free(open);
        open = null;
        brightened.release();
    }

    void enter(ref const ChunkLight room, ubyte dimension) {
        void mark(size_t index, size_t inPadded) {
            if (roomIn(room.airAt(index)) != 0) {
                open[inPadded] = Openness.open;
            } else {
                open[inPadded] = Openness.closed;
            }
        }
        eachCell!mark(dimension);
    }

    bool brighten(ubyte* field, size_t inPadded, size_t side, ptrdiff_t up) {
        if (open[inPadded] == Openness.closed) {
            return false;
        } else {
            ubyte brought = broughtTo(field + inPadded, side, up);
            if (brought > field[inPadded]) {
                field[inPadded] = brought;
                return true;
            } else {
                return false;
            }
        }
    }

    void spread(ubyte* field, ubyte dimension, ptrdiff_t up) {
        size_t side = dimension + 2;
        ptrdiff_t[DIRECTIONS.length] steps = [1, -1, side, -side, side * side, -side * side];
        void sweep(size_t index, size_t inPadded) {
            brighten(field, inPadded, side, up);
        }
        void sweepBack(size_t index, size_t inPadded) {
            if (brighten(field, inPadded, side, up)) {
                brightened.append(cast(uint) inPadded);
            }
        }
        brightened.clear();
        eachCell!sweep(dimension);
        eachCellBack!sweepBack(dimension);
        size_t next = 0;
        while (next < brightened.length) {
            uint from = brightened.ptr[next];
            foreach (step; steps) {
                if (brighten(field, from + step, side, up)) {
                    brightened.append(cast(uint)(from + step));
                }
            }
            next += 1;
        }
    }
}

struct LightWorker {
    ubyte*[LEVEL_FIELDS] levels;
    Spreading spreading;
    ushort* airDraft;
    ushort* glowDraft;
    Array!LightMade made;
    Array!ChunkSlot around;
    Array!ChunkSlot claimed;
    Array!ChunkSlot aglow;
    Array!ChunkSlot opened;

    void setup(ubyte dimension) {
        foreach (ref field; levels) {
            field = cast(ubyte*) malloc(paddedCellCount(dimension));
        }
        spreading.setup(dimension);
        airDraft = cast(ushort*) malloc(cellCount(dimension) * ushort.sizeof);
        glowDraft = cast(ushort*) malloc(cellCount(dimension) * ushort.sizeof);
    }

    void release() {
        foreach (ref field; levels) {
            free(field);
            field = null;
        }
        spreading.release();
        free(airDraft);
        free(glowDraft);
        airDraft = null;
        glowDraft = null;
        made.release();
        around.release();
        claimed.release();
        aglow.release();
        opened.release();
    }

    void measureRoom(ref const Graph graph, ChunkSlot slot) {
        const(ChunkLight)* before = graph.chunks.lightAt(slot);
        const(Chunk)* chunk = graph.chunks.at(slot);
        bool unlit = !before.marks.has(LightMark.surrounded) && before.glow is null;
        ChunkLight after;
        if (chunk.state == ChunkState.populated && chunk.voxels.isOpaqueFill(graph.materials())) {
            if (unlit && chunk.isGlowing) {
                aglow.append(slot);
            }
            after.airFill = airOf(0, 0);
            note(LightStage.room, slot, *before, after, graph.layout.dimension);
        } else {
            Besides beside = Besides.of(graph, slot);
            if (unlit && (chunk.isGlowing || beside.isGlowing())) {
                aglow.append(slot);
            }
            if (!(isUnboundedAir(graph, chunk) && before.isOpen() && beside.isOpen()) && (before.marks.has(LightMark.roomLapsed) || isNarrowing(*before, beside, graph.layout.dimension, slot.corner))) {
                spreadRoom(graph, slot, beside);
                const(ubyte)* room = levels[AIR_FIELD];
                void keep(size_t index, size_t inPadded) {
                    airDraft[index] = airOf(room[inPadded], skyIn(before.airAt(index)));
                }
                eachCell!keep(graph.layout.dimension);
                after.air = airDraft;
                note(LightStage.room, slot, *before, after, graph.layout.dimension);
            }
        }
    }

    void spreadRoom(ref const Graph graph, ChunkSlot slot, ref const Besides beside) {
        ubyte dimension = graph.layout.dimension;
        const(Chunk)* chunk = graph.chunks.at(slot);
        const(ChunkLight)* before = graph.chunks.lightAt(slot);
        const(Materials)* materials = &graph.materials();
        bool lapsed = before.marks.has(LightMark.roomLapsed);
        ubyte* room = levels[AIR_FIELD];
        memset(room, MOST_ROOM, paddedCellCount(dimension));
        if (lapsed && chunk.state == ChunkState.populated) {
            void begin(size_t index, size_t inPadded) {
                if (!(*materials).isSeeThrough(chunk.voxels.at(index))) {
                    room[inPadded] = 0;
                }
            }
            eachCell!begin(dimension);
        } else if (lapsed) {
            void keepSolid(size_t index, size_t inPadded) {
                if (roomIn(before.airAt(index)) == 0) {
                    room[inPadded] = 0;
                }
            }
            eachCell!keepSolid(dimension);
        } else {
            void load(size_t index, size_t inPadded) {
                room[inPadded] = cast(ubyte) roomIn(before.airAt(index));
            }
            eachCell!load(dimension);
        }
        foreach (side, direction; DIRECTIONS) {
            void border(Vec3!int past) {
                room[paddedIndex(dimension, past)] = cast(ubyte) roomIn(beside.sides[side].airAt(indexIn(dimension, acrossBorder(dimension, slot.corner, past, direction))));
            }
            eachPast!border(dimension, direction);
        }
        void settle(size_t index, size_t inPadded) {
            room[inPadded] = lowerOf(room[inPadded], cast(ubyte)(leastBeside(room + inPadded, dimension + 2) + 1));
        }
        eachCell!settle(dimension);
        eachCellBack!settle(dimension);
    }

    void lookAround(ref Graph graph, ChunkSlot slot) {
        ChunkLight* light = graph.chunks.existingLight(slot);
        if (!light.isSolid() && isSurrounded(graph, slot, light.lacking)) {
            made.append(LightMade(slot));
        }
    }

    void spreadLight(ref const Graph graph, ChunkSlot slot, ref const Emissions emissions) {
        const(ChunkLight)* before = graph.chunks.lightAt(slot);
        const(Chunk)* chunk = graph.chunks.at(slot);
        ubyte dimension = graph.layout.dimension;
        Besides beside = Besides.of(graph, slot);
        bool lapsed = before.marks.has(LightMark.lightLapsed);
        ChunkLight after;
        after.airFill = before.airFill;
        after.air = cast(ushort*) before.air;
        after.glow = cast(ushort*) before.glow;
        bool changing = false;
        if (!before.isLightable()) {
            changing = false;
        } else if (before.isSolid()) {
            after.airFill = airOf(0, 0);
            changing = after.airFill != before.airFill;
        } else if (before.isOpen()) {
            after.airFill = airOf(MOST_ROOM, MOST_LEVEL);
            changing = after.airFill != before.airFill;
        } else if (spreadSky(graph, slot, beside, lapsed)) {
            const(ubyte)* sky = levels[AIR_FIELD];
            void keep(size_t index, size_t inPadded) {
                airDraft[index] = airOf(roomIn(before.airAt(index)), sky[inPadded]);
            }
            eachCell!keep(dimension);
            after.air = airDraft;
            changing = true;
        }
        if ((lapsed && (chunk.isGlowing || before.glow !is null)) || (!before.isSolid() && beside.isGlowing())) {
            if (spreadGlow(graph, slot, beside, emissions, lapsed)) {
                uint any = 0;
                void keepGlow(size_t index, size_t inPadded) {
                    glowDraft[index] = glowOfLevels(levels[GLOW_FIELD][inPadded], levels[GLOW_FIELD + 1][inPadded], levels[GLOW_FIELD + 2][inPadded]);
                    any |= glowDraft[index];
                }
                eachCell!keepGlow(dimension);
                after.glow = null;
                if (any != 0) {
                    after.glow = glowDraft;
                }
                changing = true;
            }
        }
        if (changing) {
            note(LightStage.light, slot, *before, after, dimension);
        }
    }

    bool spreadSky(ref const Graph graph, ChunkSlot slot, ref const Besides beside, bool lapsed) {
        ubyte dimension = graph.layout.dimension;
        const(ChunkLight)* before = graph.chunks.lightAt(slot);
        ubyte* sky = levels[AIR_FIELD];
        memset(sky, 0, paddedCellCount(dimension));
        void begin(size_t index, size_t inPadded) {
            if (roomIn(before.airAt(index)) == MOST_ROOM) {
                sky[inPadded] = MOST_LEVEL;
            } else if (!lapsed) {
                sky[inPadded] = cast(ubyte) skyIn(before.airAt(index));
            }
        }
        eachCell!begin(dimension);
        foreach (side, direction; DIRECTIONS) {
            void border(Vec3!int past) {
                sky[paddedIndex(dimension, past)] = cast(ubyte) skyIn(beside.sides[side].airAt(indexIn(dimension, acrossBorder(dimension, slot.corner, past, direction))));
            }
            eachPast!border(dimension, direction);
        }
        ptrdiff_t up = cast(ptrdiff_t) paddedIndex(dimension, graph.stepUpIn(slot)) - cast(ptrdiff_t) paddedIndex(dimension, Vec3!int(0, 0, 0));
        if (lapsed || isGaining(sky, *before, dimension, up)) {
            spreading.enter(*before, dimension);
            spreading.spread(sky, dimension, up);
            return true;
        } else {
            return false;
        }
    }

    bool spreadGlow(ref const Graph graph, ChunkSlot slot, ref const Besides beside, ref const Emissions emissions, bool lapsed) {
        uint brought = (1u << GLOW_CHANNELS) - 1;
        if (!lapsed) {
            brought = channelsBrought(*graph.chunks.lightAt(slot), beside, graph.layout.dimension, slot.corner);
        }
        if (brought != 0) {
            spreadChannels(graph, slot, beside, emissions, lapsed, brought);
        }
        return brought != 0;
    }

    void spreadChannels(ref const Graph graph, ChunkSlot slot, ref const Besides beside, ref const Emissions emissions, bool lapsed, uint brought) {
        ubyte dimension = graph.layout.dimension;
        const(Chunk)* chunk = graph.chunks.at(slot);
        const(ChunkLight)* before = graph.chunks.lightAt(slot);
        spreading.enter(*before, dimension);
        foreach (channel; 0 .. GLOW_CHANNELS) {
            ubyte* field = levels[GLOW_FIELD + channel];
            ubyte brightest = 0;
            memset(field, 0, paddedCellCount(dimension));
            if (lapsed && chunk.isGlowing) {
                void emit(size_t index, size_t inPadded) {
                    field[inPadded] = emissions.ptr[chunk.voxels.at(index).id][channel];
                    brightest = higherOf(brightest, field[inPadded]);
                }
                eachCell!emit(dimension);
            } else if (!lapsed) {
                void load(size_t index, size_t inPadded) {
                    field[inPadded] = cast(ubyte) glowIn(before.glowAt(index), channel);
                }
                eachCell!load(dimension);
            }
            if ((brought & (1u << channel)) != 0) {
                foreach (side, direction; DIRECTIONS) {
                    void border(Vec3!int past) {
                        ubyte level = cast(ubyte) glowIn(beside.sides[side].glowAt(indexIn(dimension, acrossBorder(dimension, slot.corner, past, direction))), channel);
                        field[paddedIndex(dimension, past)] = level;
                        brightest = higherOf(brightest, level);
                    }
                    if (beside.sides[side].isGlowing()) {
                        eachPast!border(dimension, direction);
                    }
                }
                if (brightest > 1) {
                    spreading.spread(field, dimension, 0);
                }
            }
        }
    }

    void note(LightStage stage, ChunkSlot slot, ref const ChunkLight before, ref const ChunkLight after, ubyte dimension) {
        size_t count = distinctCells(before, after, dimension);
        size_t index = 0;
        while (index < count && isSameAt(stage, before, after, index)) {
            index += 1;
        }
        if (index < count) {
            LightMade found = LightMade(slot);
            if (count == 1) {
                found.crossed = EVERY_SIDE;
                if (isLapsedAt(stage, before, after, 0)) {
                    found.lapsed = EVERY_SIDE;
                }
            }
            foreach (side, direction; DIRECTIONS) {
                void compare(Vec3!int past) {
                    Vec3!int inside = past;
                    inside[direction.axis] = boundaryOf(dimension, direction.sign);
                    size_t cell = indexIn(dimension, inside);
                    if (!isSameAt(stage, before, after, cell)) {
                        found.crossed |= 1u << side;
                        if (isLapsedAt(stage, before, after, cell)) {
                            found.lapsed |= 1u << side;
                        }
                    }
                }
                if (count > 1) {
                    eachPast!compare(dimension, direction);
                }
            }
            found.light = kept(after, dimension);
            made.append(found);
        }
    }
}

ushort* copied(const(ushort)* cells, ubyte dimension) {
    size_t bytes = cellCount(dimension) * ushort.sizeof;
    ushort* made = cast(ushort*) malloc(bytes);
    memcpy(made, cells, bytes);
    return made;
}

ChunkLight kept(ref const ChunkLight draft, ubyte dimension) {
    ChunkLight made;
    made.airFill = draft.airAt(0);
    if (draft.air !is null) {
        size_t count = cellCount(dimension);
        size_t index = 1;
        while (index < count && draft.air[index] == draft.air[0]) {
            index += 1;
        }
        if (index < count) {
            made.air = copied(draft.air, dimension);
        }
    }
    if (draft.glow !is null) {
        made.glow = copied(draft.glow, dimension);
    }
    return made;
}

struct LightPass {
    Array!LightWorker workers;
    Array!ChunkSlot taken;
    Ranking ranking;
    Emissions emissions;
    Graph* graph;
    LightStage stage;
    PhaseTimes times;
    double rankedTravel = 0;
    double markingMs = 0;
    double msPerMarked = 0;
    ulong[LightStage.max + 1] solved;
    ulong[LightStage.max + 1] changed;

    void settle(ref Graph target, Executor executor, Deadline deadline, Vantage vantage) {
        if (!target.chunks.isLit()) {
            double start = nowMilliseconds();
            prepare(target, executor.workers());
            unrankMoved(target, vantage.travel);
            double most = mostMarkingFrom(deadline, start);
            bool going = true;
            while (going) {
                run(target, executor, deadline, vantage);
                target.pumpAhead(executor);
                going = !target.chunks.isLightSettled() && !deadline.hasPassed(nowMilliseconds() + lowerOf(target.chunks.relit.length * msPerMarked, most));
            }
            double spreadDone = nowMilliseconds();
            markRelit(target, executor, markingDeadline(deadline, spreadDone), vantage);
            double ended = nowMilliseconds();
            markingMs += ended - spreadDone;
            times.add(ended - start);
        }
    }

    double mostMarkingFrom(Deadline deadline, double start) const {
        if (deadline.milliseconds.exists) {
            return higherOf(deadline.milliseconds.value - start, 0.0) * MOST_MARKING_SHARE;
        } else {
            return 0;
        }
    }

    Deadline markingDeadline(Deadline deadline, double now) const {
        if (deadline.milliseconds.exists) {
            return Deadline.at(higherOf(deadline.milliseconds.value, now + LEAST_MARKING_MILLISECONDS));
        } else {
            return Deadline.init;
        }
    }

    void prepare(ref Graph target, uint count) {
        graph = &target;
        if (workers.length == 0) {
            const(Materials)* materials = &target.materials();
            emissions.resize((*materials).materialCount());
            foreach (index; 0 .. (*materials).materialCount()) {
                if ((*materials).isGlowing(materialAt(index))) {
                    ByteColor color = materials.colors.ptr[index];
                    emissions.ptr[index] = [levelOf(srgbToLinear(color.red / BYTE_MOST)), levelOf(srgbToLinear(color.green / BYTE_MOST)), levelOf(srgbToLinear(color.blue / BYTE_MOST))];
                }
            }
        }
        while (workers.length < count) {
            workers.append(LightWorker.init);
            workers.ptr[workers.length - 1].setup(target.layout.dimension);
        }
    }

    void settleBuried(ref Graph target, Executor executor) {
        if (target.chunks.buried.length > 0) {
            BurialJob context = BurialJob(&target, &this);
            ParallelJob job = ParallelJob(&burialJob, &context, Deadline.init, target.chunks.buried.length);
            executor.run(&job);
            target.chunks.buried.clear();
            foreach (ref worker; workers.slice()) {
                foreach (beside; worker.around.slice()) {
                    target.chunks.queueRoom(beside);
                }
                foreach (chunk; worker.opened.slice()) {
                    target.chunks.remeasureRoom(chunk);
                }
                target.queueRings(worker.claimed.slice());
                worker.opened.clear();
                worker.around.clear();
                worker.claimed.clear();
            }
        }
    }

    void unrankMoved(ref Graph target, double travel) {
        if (travel - rankedTravel >= RERANK_TRAVEL) {
            foreach (ref work; target.chunks.ranked[LightRank.closest .. $]) {
                foreach (index, ref queue; work.queues) {
                    target.chunks.unranked.queues[index].appendAll(queue.slice());
                    queue.clear();
                }
            }
            rankedTravel = travel;
        }
    }

    void rankWork(ref Graph target, Vantage vantage) {
        foreach (index, ref queue; target.chunks.unranked.queues) {
            foreach (slot; queue.slice()) {
                target.chunks.ranked[vantage.lightRankOf(slot)].queues[index].append(slot);
            }
            queue.clear();
        }
    }

    void run(ref Graph target, Executor executor, Deadline deadline, Vantage vantage) {
        settleBuried(target, executor);
        rankWork(target, vantage);
        size_t rank = 0;
        while (rank < target.chunks.ranked.length && target.chunks.ranked[rank].length == 0) {
            rank += 1;
        }
        if (rank < target.chunks.ranked.length) {
            LightWork* first = &target.chunks.ranked[rank];
            stage = first.firstStage();
            if (rank == LightRank.player) {
                target.chunks.lighting = Cause.player;
            }
            work(target, first.queues[stage], executor, deadline);
            target.chunks.lighting = Cause.loading;
        }
    }

    size_t claim(ref Graph target, ref const Array!ChunkSlot queue) {
        size_t read = 0;
        taken.clear();
        while (read < queue.length && taken.length < LIGHT_BATCH) {
            if (target.chunks.claimStage(queue.ptr[read], stage)) {
                taken.append(queue.ptr[read]);
            }
            read += 1;
        }
        return read;
    }

    void putBack(ref Graph target, ref Array!ChunkSlot queue, size_t read, const(ChunkSlot)[] left) {
        memmove(queue.ptr + left.length, queue.ptr + read, (queue.length - read) * ChunkSlot.sizeof);
        queue.length = queue.length - read + left.length;
        foreach (index, slot; left) {
            queue.ptr[index] = slot;
            target.chunks.existingLight(slot).marks.set(QUEUED_MARKS[stage]);
        }
    }

    void work(ref Graph target, ref Array!ChunkSlot queue, Executor executor, Deadline deadline) {
        size_t read = claim(target, queue);
        ParallelJob job = ParallelJob(&lightJob, &this, deadline, taken.length, LIGHT_GRAIN);
        executor.run(&job);
        putBack(target, queue, read, taken.slice()[job.count .. $]);
        foreach (slot; taken.slice()[0 .. job.count]) {
            if (target.chunks.has(slot.slot)) {
                clearMarks(*target.chunks.existingLight(slot));
            }
        }
        solved[stage] += job.count;
        foreach (ref worker; workers.slice()) {
            changed[stage] += worker.made.length;
            foreach (ref made; worker.made.slice()) {
                store(target, made);
            }
            foreach (slot; worker.aglow.slice()) {
                if (target.chunks.at(slot).isGlowing) {
                    target.chunks.relight(slot);
                } else {
                    target.chunks.queueLight(slot);
                }
            }
            worker.aglow.clear();
            worker.made.clear();
        }
    }

    void clearMarks(ref ChunkLight light) const {
        final switch (stage) {
            case LightStage.room:
                light.marks.clear(LightMark.roomLapsed);
                break;
            case LightStage.ring:
                break;
            case LightStage.light:
                light.marks.clear(LightMark.lightLapsed);
                break;
        }
    }

    void store(ref Graph target, ref LightMade made) {
        ChunkLight* held = target.chunks.existingLight(made.slot);
        final switch (stage) {
            case LightStage.room:
                bool wasSolid = held.isSolid();
                free(held.air);
                held.air = made.light.air;
                held.airFill = made.light.airFill;
                if (held.marks.has(LightMark.surrounded)) {
                    target.chunks.relight(made.slot);
                } else if (wasSolid) {
                    target.chunks.queueRing(made.slot);
                }
                foreach (side, direction; DIRECTIONS) {
                    if ((made.crossed & (1u << side)) != 0) {
                        remeasureBeside(target, target.chunkNeighborSlot(made.slot, direction), (made.lapsed & (1u << side)) != 0);
                    }
                }
                break;
            case LightStage.ring:
                held.marks.set(LightMark.surrounded);
                held.crossed = EVERY_SIDE;
                noteRelit(target, made.slot);
                target.chunks.relight(made.slot);
                break;
            case LightStage.light:
                made.light.marks = held.marks;
                made.light.crossed = held.crossed | made.crossed;
                made.light.lacking = held.lacking;
                held.release();
                *held = made.light;
                noteRelit(target, made.slot);
                foreach (side, direction; DIRECTIONS) {
                    if ((made.crossed & (1u << side)) != 0) {
                        relightBeside(target, target.chunkNeighborSlot(made.slot, direction), held.glow !is null, (made.lapsed & (1u << side)) != 0);
                    }
                }
                break;
        }
    }

    void noteRelit(ref Graph target, ChunkSlot chunk) {
        ChunkLight* light = target.chunks.existingLight(chunk);
        if (!light.marks.has(LightMark.relit)) {
            light.marks.set(LightMark.relit);
            target.chunks.relit.append(chunk);
        }
    }

    void remeasureBeside(ref Graph target, Maybe!ChunkSlot beside, bool lapsed) {
        if (beside.exists && target.chunks.lightAt(beside.value).marks.has(LightMark.known) && !target.chunks.lightAt(beside.value).isSolid()) {
            if (lapsed) {
                target.chunks.remeasureRoom(beside.value);
            } else {
                target.chunks.queueRoom(beside.value);
            }
        }
    }

    void relightBeside(ref Graph target, Maybe!ChunkSlot beside, bool glowing, bool lapsed) {
        if (beside.exists && target.chunks.lightAt(beside.value).takesLight(glowing)) {
            if (lapsed) {
                target.chunks.relight(beside.value);
            } else {
                target.chunks.queueLight(beside.value);
            }
        }
    }

    void markRelit(ref Graph target, Executor executor, Deadline deadline, Vantage vantage) {
        uint rankOf(ChunkSlot slot) {
            return vantage.rankOf(slot);
        }
        double start = nowMilliseconds();
        size_t kept = 0;
        taken.clear();
        foreach (slot; target.chunks.relit.slice()) {
            const(ChunkLight)* light = target.chunks.lightAt(slot);
            if (light.marks.has(LightMark.relit) && light.isQueued()) {
                target.chunks.relit.ptr[kept] = slot;
                kept += 1;
            } else if (light.marks.has(LightMark.relit)) {
                target.chunks.existingLight(slot).marks.clear(LightMark.relit);
                taken.append(slot);
            }
        }
        target.chunks.relit.length = kept;
        sortByRank!rankOf(ranking, taken.slice());
        RelitJob context = RelitJob(&target, &this);
        ParallelJob job = ParallelJob(&relitJob, &context, deadline, taken.length, LIGHT_GRAIN);
        executor.run(&job);
        foreach (slot; taken.slice()[job.count .. $]) {
            noteRelit(target, slot);
        }
        foreach (ref worker; workers.slice()) {
            foreach (slot; worker.claimed.slice()) {
                target.chunks.existing(slot).unmarkFineWaiting();
            }
            target.chunks.changed.appendAll(worker.claimed.slice());
            worker.claimed.clear();
        }
        if (job.count >= LEAST_TIMED_MARKS) {
            msPerMarked = (nowMilliseconds() - start) / job.count;
        }
    }

    void release() {
        foreach (ref worker; workers.slice()) {
            worker.release();
        }
        workers.release();
        taken.release();
        ranking.release();
        emissions.release();
    }
}

struct BurialJob {
    const(Graph)* graph;
    LightPass* pass;
}

void burialJob(void* context, size_t index, uint worker) {
    BurialJob* job = cast(BurialJob*) context;
    LightWorker* output = &job.pass.workers.ptr[worker];
    uint slot = job.graph.chunks.buried.ptr[index];
    if (job.graph.isLive(slot)) {
        foreach (corner; 0 .. CORNER_COUNT) {
            ChunkSlot chunk = ChunkSlot(slot, cast(Corner) corner);
            findAround(*job.graph, chunk, output.claimed);
            if (job.graph.chunks.lightAt(chunk).marks.has(LightMark.known) && deepBeside(*job.graph, chunk) == DeepBeside.awaited) {
                output.opened.append(chunk);
            }
            foreach (direction; DIRECTIONS) {
                Maybe!ChunkSlot beside = (*job.graph).chunkNeighborSlot(chunk, direction);
                if (beside.exists && beside.value.slot != slot && job.graph.chunks.lightAt(beside.value).marks.has(LightMark.known)) {
                    output.around.append(beside.value);
                }
            }
        }
    }
}

struct RelitJob {
    Graph* graph;
    LightPass* pass;
}

void relitJob(void* context, size_t index, uint worker) {
    RelitJob* job = cast(RelitJob*) context;
    LightWorker* output = &job.pass.workers.ptr[worker];
    ChunkSlot slot = job.pass.taken.ptr[index];
    output.around.append(slot);
    ChunkLight* light = job.graph.chunks.existingLight(slot);
    (*job.graph).touchChunksPast(slot, light.crossed, output.around);
    light.crossed = 0;
    foreach (holder; output.around.slice()) {
        if (!job.graph.chunks.at(holder).isQueued && (*job.graph).needsMesh(holder)) {
            bool claimed = job.graph.chunks.existing(holder).claimQueued();
            if (claimed) {
                output.claimed.append(holder);
            }
        }
    }
    output.around.clear();
}

void lightJob(void* context, size_t index, uint worker) {
    LightPass* pass = cast(LightPass*) context;
    ChunkSlot slot = pass.taken.ptr[index];
    LightWorker* output = &pass.workers.ptr[worker];
    if (pass.graph.chunks.lightAt(slot).marks.has(LightMark.known)) {
        final switch (pass.stage) {
            case LightStage.room:
                output.measureRoom(*pass.graph, slot);
                break;
            case LightStage.ring:
                output.lookAround(*pass.graph, slot);
                break;
            case LightStage.light:
                output.spreadLight(*pass.graph, slot, pass.emissions);
                break;
        }
    }
}

void beginLight(ref Graph graph, ChunkSlot chunk) {
    ChunkLight* light = graph.chunks.existingLight(chunk);
    light.release();
    *light = ChunkLight.init;
    light.airFill = airOf(MOST_ROOM, 0);
    light.marks.set(LightMark.known);
    light.marks.set(LightMark.ringQueued);
}

bool takeRinged(ref Graph graph, ChunkSlot chunk) {
    ChunkLight* light = graph.chunks.existingLight(chunk);
    light.marks.clear(LightMark.ringQueued);
    return !graph.chunks.at(chunk).voxels.isOpaqueFill(graph.materials()) && isSurrounded(graph, chunk, light.lacking);
}

bool isInOpenAir(ref const Graph graph, ChunkSlot chunk) {
    if (graph.nodeAt(chunk.slot).content == NodeContent.deep || !isUnboundedAir(graph, graph.chunks.at(chunk))) {
        return false;
    } else {
        Besides beside = Besides.of(graph, chunk);
        return beside.isOpen() && !beside.isGlowing();
    }
}

bool isUnboundedAir(ref const Graph graph, const(Chunk)* chunk) {
    return chunk.state == ChunkState.populated && chunk.voxels.isUniform() && graph.materials().isSeeThrough(chunk.voxels.fill);
}

void measureFresh(ref Graph graph, ChunkSlot chunk) {
    bool opaque = graph.chunks.at(chunk).voxels.isOpaqueFill(graph.materials());
    graph.chunks.remeasureRoom(chunk);
    if (opaque && graph.chunks.at(chunk).isGlowing) {
        graph.chunks.relight(chunk);
    } else if (!opaque && graph.nodeAt(chunk.slot).content == NodeContent.deep) {
        remeasureAround(graph, chunk);
    }
}

void remeasureAround(ref Graph graph, ChunkSlot chunk) {
    foreach (direction; DIRECTIONS) {
        Maybe!ChunkSlot beside = graph.chunkNeighborSlot(chunk, direction);
        if (beside.exists && graph.chunks.lightAt(beside.value).marks.has(LightMark.known) && deepBeside(graph, beside.value) == DeepBeside.passedOver) {
            graph.chunks.remeasureRoom(beside.value);
        }
    }
}

void lapseLight(ref Graph graph, ChunkSlot chunk) {
    graph.chunks.remeasureRoom(chunk);
    graph.chunks.queueRing(chunk);
    if (graph.chunks.at(chunk).isGlowing || graph.chunks.lightAt(chunk).glow !is null) {
        graph.chunks.relight(chunk);
    }
}

void lapseLightBy(ref Graph graph, ChunkSlot chunk, Cause cause) {
    graph.chunks.lighting = cause;
    graph.lapseLight(chunk);
    graph.chunks.lighting = Cause.loading;
}

void queueRings(ref Graph graph, const(ChunkSlot)[] chunks) {
    foreach (chunk; chunks) {
        if (graph.chunks.has(chunk.slot)) {
            graph.chunks.queueRing(chunk);
        }
    }
}

bool isLightAwaited(ref const Graph graph, ChunkSlot chunk) {
    size_t side = 0;
    while (side < DIRECTIONS.length && !isAwaitedBeside(graph, graph.chunkNeighborSlot(chunk, DIRECTIONS[side]))) {
        side += 1;
    }
    return side < DIRECTIONS.length || graph.chunks.lightAt(chunk).isQueued();
}

bool isAwaitedBeside(ref const Graph graph, Maybe!ChunkSlot beside) {
    return beside.exists && graph.chunks.lightAt(beside.value).isBringingLight();
}
