module plugins.session.save;

import core.stdc.string : memcpy;
import base.array : Array;
import base.clock : wallSeconds;
import base.maybe : Maybe, MaybeIndex;
import base.murmur : murmurHash3;
import base.numbers : lowerOf;
import base.own : Own;
import base.readiness : Readiness;
import base.stdio : printed;
import base.units : Angle, Length, Time;
import base.vector3 : Vec3, ZERO_VECTOR;
import client.camera : Quaternion;
import common.character.controller : CharacterState;
import common.edits : BlockRecord, ChunkEdits;
import common.graph : Graph, NodeId, ParentList, ROOT_NODE;
import common.material : Material;
import common.node : BlockShape, ChunkId;
import common.position : Position;
import geometry.honeycomb : Corner, Face;
import geometry.lorentz : Motion;
import plugins.clones.clones : Clone, Tape, TapeOrigin, Taping, bringTogether, keepClone;
import plugins.controls.bindings : Rules;
import plugins.crafting.crafting : IdSet, Insight, Job, Recipe, Step, Take, Taken;
import plugins.crafting.crafts : CraftKind, Crafting, requeue;
import plugins.crafting.inventory : Inventory, SLOT_COUNT, Stack, isAmong;
import plugins.crafting.items : ItemKind, itemAt, itemCount, titleOf;
import plugins.map.areas : AreaId;
import plugins.map.beacons : Beacon;
import plugins.map.marks : MOST_MARKS, isStartMark, keepMark, markStart;
import plugins.screens.names : worldNameOf;
import plugins.session.game : Game, Label;
import plugins.session.worldmenu : SAVE_NAME_CAPACITY, SaveEntry, SaveName, SaveState, WORLD_NAME_CAPACITY;

enum uint SAVE_MAGIC = 0x63616170;
enum uint SAVE_FORMAT = 53;
enum uint WORLDGEN_VERSION = 11;
enum uint MOST_PATH_FACES = 1 << 16;
enum string SNAPSHOT_MARK = "-snapshot";

struct SaveHeader {
    uint magic;
    uint format;
    uint worldgen;
    ulong content;
    char[WORLD_NAME_CAPACITY] world = 0;
    Rules rules;
    BlockShape shape;
    Time time;
    double savedAt = 0;
}

Maybe!SaveEntry entryOf(const(char)[] name, const(ubyte)[] bytes) {
    SaveHeader header;
    if (bytes.length < SaveHeader.rules.offsetof) {
        return Maybe!SaveEntry.init;
    } else {
        memcpy(&header, bytes.ptr, lowerOf(bytes.length, SaveHeader.sizeof));
        SaveEntry made = SaveEntry(SaveName.of(name), header.world);
        if (header.magic != SAVE_MAGIC) {
            return Maybe!SaveEntry.init;
        } else if (isCurrentHeader(header, bytes.length)) {
            made.time = header.time;
            made.savedAt = header.savedAt;
            made.rules = header.rules;
            made.shape = header.shape;
            made.state = SaveState.playable;
            return Maybe!SaveEntry.of(made);
        } else {
            made.state = SaveState.otherVersion;
            return Maybe!SaveEntry.of(made);
        }
    }
}

bool isCurrentHeader(ref const SaveHeader header, size_t length) {
    return length >= SaveHeader.sizeof && header.format == SAVE_FORMAT && header.worldgen == WORLDGEN_VERSION;
}

ulong contentOf(ref const Game game) {
    Writer writer;
    foreach (index; 0 .. game.crafting.items.itemCount()) {
        writer.putAll(game.crafting.items.titleOf(game.crafting.items.itemAt(index)));
    }
    foreach (ref upgrade; game.crafting.upgrades.slice()) {
        writer.putAll(upgrade.title);
    }
    foreach (ref insight; game.crafting.insights.slice()) {
        writer.putAll(insight.title);
    }
    foreach (ref recipe; game.crafting.recipes.slice()) {
        writer.put(recipe.made);
        writer.put(recipe.station);
        uint needed = cast(uint) recipe.needs.length;
        writer.put(needed);
    }
    foreach (ref quest; game.tables.guide.quests.slice()) {
        writer.putAll(quest.title);
    }
    foreach (ref area; game.tables.areaKinds.slice()) {
        writer.putAll(area.title);
    }
    ulong made = murmurHash3(writer.bytes.slice()).first;
    writer.bytes.release();
    return made;
}

bool isSnapshot(ref const SaveEntry entry) {
    const(char)[] name = entry.name.slice();
    size_t start = entry.worldName().length;
    return name.length > start + SNAPSHOT_MARK.length && name[start .. start + SNAPSHOT_MARK.length] == SNAPSHOT_MARK;
}

SaveName snapshotName(const(SaveEntry)[] saves, const(char)[] world) {
    char[SAVE_NAME_CAPACITY] buffer;
    return freshName(saves, printed(buffer[], "%.*s%s", cast(int) world.length, world.ptr, SNAPSHOT_MARK.ptr));
}

MaybeIndex!uint latestOf(const(SaveEntry)[] saves, const(char)[] world, Rules rules) {
    MaybeIndex!uint found;
    foreach (index, ref entry; saves) {
        if (entry.state == SaveState.playable && !isSnapshot(entry) && entry.worldName() == world && entry.rules == rules && (!found.exists || entry.savedAt > saves[found.value].savedAt)) {
            found = MaybeIndex!uint.of(cast(uint) index);
        }
    }
    return found;
}

MaybeIndex!uint indexNamed(const(SaveEntry)[] saves, const(char)[] name) {
    uint index = 0;
    while (index < saves.length && saves[index].name.slice() != name) {
        index += 1;
    }
    if (index < saves.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

SaveName freshName(const(SaveEntry)[] saves, const(char)[] world) {
    char[SAVE_NAME_CAPACITY] buffer;
    uint number = 1;
    SaveName made = SaveName.of(printed(buffer[], "%.*s-%u", cast(int) world.length, world.ptr, number));
    while (indexNamed(saves, made.slice()).exists) {
        number += 1;
        made = SaveName.of(printed(buffer[], "%.*s-%u", cast(int) world.length, world.ptr, number));
    }
    return made;
}

void sortByRecent(SaveEntry[] saves) {
    foreach (index; 1 .. saves.length) {
        SaveEntry moving = saves[index];
        size_t at = index;
        while (at > 0 && saves[at - 1].savedAt < moving.savedAt) {
            saves[at] = saves[at - 1];
            at -= 1;
        }
        saves[at] = moving;
    }
}

struct SavedEdits {
    NodeId node;
    uint cells;
    uint records;
    Corner corner;
}

struct SavedCell {
    uint cell;
    Material material;
}

struct SavedBeacon {
    uint faces;
    uint cell;
    Corner corner;
}

struct SavedPosition {
    uint faces;
    Motion!float local;
}

struct SavedClone {
    Inventory inventory;
    Maybe!Beacon spool;
    Label name;
    Vec3!float up;
    uint id;
}

struct SavedJob {
    uint id;
    uint stacks;
}

struct SavedStep {
    Time left;
    uint recipe;
    uint job;
    uint order;
    uint taken;
    Readiness started;
    Step step;
}

struct Writer {
    Array!ubyte bytes;

    void put(T)(ref const T value) {
        static if (__traits(isPOD, T)) {
            bytes.appendAll((cast(const(ubyte)*) &value)[0 .. T.sizeof]);
        } else static if (is(T == Own!E, E)) {
            put(value.count);
            putAll(value.slice());
        } else {
            foreach (ref part; value.tupleof) {
                put(part);
            }
        }
    }

    void putAll(T)(const(T)[] values) {
        static assert(__traits(isPOD, T));
        bytes.appendAll((cast(const(ubyte)*) values.ptr)[0 .. T.sizeof * values.length]);
    }
}

struct Reader {
    const(ubyte)[] bytes;
    size_t at;

    bool take(T)(ref T value) {
        static if (__traits(isPOD, T)) {
            if (at + T.sizeof > bytes.length) {
                return false;
            } else {
                memcpy(&value, bytes.ptr + at, T.sizeof);
                at += T.sizeof;
                return true;
            }
        } else static if (is(T == Own!E, E)) {
            uint count;
            if (!take(count) || count > (bytes.length - at) / E.sizeof) {
                return false;
            } else {
                value = Own!E.sized(count);
                bool whole = true;
                foreach (index; 0 .. count) {
                    whole = whole && take(value.reach(index));
                }
                return whole;
            }
        } else {
            bool whole = true;
            foreach (ref part; value.tupleof) {
                whole = whole && take(part);
            }
            return whole;
        }
    }
}

struct Section {
    void function(ref const Game game, ref Writer writer) write;
    void function(ref Game game, const(ubyte)[] bytes) read;
}

void putText(ref Writer writer, const(char)[] text) {
    uint length = cast(uint) text.length;
    writer.put(length);
    writer.putAll(text);
}

bool takeText(ref Reader reader, ref const(char)[] text) {
    uint length;
    if (!reader.take(length) || length > reader.bytes.length - reader.at) {
        return false;
    } else {
        text = cast(const(char)[]) reader.bytes[reader.at .. reader.at + length];
        reader.at += length;
        return true;
    }
}

bool takeAll(T)(ref Reader reader, uint count, ref Array!T into) {
    uint taken = 0;
    T value;
    while (taken < count && reader.take(value)) {
        into.append(value);
        taken += 1;
    }
    return taken == count;
}

struct SaveData {
    SaveHeader header;
    Array!Face path;
    Motion!float local;
    Vec3!float up;
    Quaternion heading;
    Angle pitch;
    Inventory inventory;
    Taping taping;
    Inventory aside;
    Stack carried;
    IdSet owned;
    Array!Insight noticed;
    Time time;
    uint lastJob;
    uint lastQueued;
    Array!Job jobs;
    Array!SavedStep steps;
    Array!Take taken;
    Array!SavedEdits chunks;
    Array!SavedCell cells;
    Array!BlockRecord records;
    Array!SavedBeacon beacons;
    Array!Face beaconPaths;
    Array!SavedPosition marks;
    Array!Face markPaths;
    Array!Label markNames;
    Array!Tape tapes;
    Array!SavedClone clones;
    Array!Tape cloneTapes;
    Array!SavedPosition cloneStarts;
    Array!Face clonePaths;
    Array!ubyte extra;

    void release() {
        extra.release();
        noticed.release();
        path.release();
        jobs.release();
        steps.release();
        taken.release();
        chunks.release();
        cells.release();
        records.release();
        beacons.release();
        beaconPaths.release();
        marks.release();
        markPaths.release();
        markNames.release();
        foreach (ref tape; tapes.slice()) {
            tape.release();
        }
        tapes.release();
        foreach (ref tape; cloneTapes.slice()) {
            tape.release();
        }
        cloneTapes.release();
        clones.release();
        cloneStarts.release();
        clonePaths.release();
    }
}

SaveHeader headerFor(ref const Game game) {
    SaveHeader header = SaveHeader(SAVE_MAGIC, SAVE_FORMAT, WORLDGEN_VERSION, contentOf(game));
    const(char)[] world = worldNameOf(game.world.graph.worldgen);
    memcpy(header.world.ptr, world.ptr, lowerOf(world.length, WORLD_NAME_CAPACITY - 1));
    header.rules = game.rules;
    header.shape = game.world.graph.worldgen.shape;
    header.time = game.time;
    header.savedAt = wallSeconds();
    return header;
}

void pathFromRoot(ref const Graph graph, uint slot, ref Array!Face path) {
    path.clear();
    uint at = slot;
    while (graph.idAt(at) != ROOT_NODE) {
        ParentList list = graph.parents(at);
        path.append(list.links[0].side);
        at = list.links[0].slot;
    }
    foreach (index; 0 .. path.length / 2) {
        Face swapped = path.ptr[index];
        path.ptr[index] = path.ptr[path.length - 1 - index];
        path.ptr[path.length - 1 - index] = swapped;
    }
}

void putJobs(ref Writer writer, ref const Game game) {
    writer.put(game.lastJob);
    uint count = cast(uint) game.jobs.length;
    writer.put(count);
    foreach (ref job; game.jobs.slice()) {
        SavedJob saved = SavedJob(job.id, 0);
        foreach (ref stack; job.held.slots) {
            if (!stack.isEmpty) {
                saved.stacks += 1;
            }
        }
        writer.put(saved);
        foreach (ref stack; job.held.slots) {
            if (!stack.isEmpty) {
                writer.put(stack);
            }
        }
    }
}

void putStep(ref Writer writer, ref const Crafting crafting) {
    SavedStep saved = SavedStep(crafting.left, crafting.index, crafting.job, crafting.order, cast(uint) crafting.taken.slice().length, crafting.started, crafting.step);
    writer.put(saved);
    writer.putAll(crafting.taken.slice());
}

void putSteps(ref Writer writer, ref const Game game) {
    writer.put(game.lastQueued);
    uint count = 0;
    foreach (ref crafting; game.crafts.slice()) {
        if (crafting.kind == CraftKind.recipe) {
            count += 1;
        }
    }
    writer.put(count);
    foreach (ref crafting; game.crafts.slice()) {
        if (crafting.kind == CraftKind.recipe) {
            writer.putStep(crafting);
        }
    }
}

void putSections(ref Writer writer, ref const Game game) {
    uint count = cast(uint) game.linkage.sections.length;
    writer.put(count);
    foreach (ref section; game.linkage.sections) {
        Writer part;
        section.write(game, part);
        uint length = cast(uint) part.bytes.length;
        writer.put(length);
        writer.putAll(part.bytes.slice());
        part.bytes.release();
    }
}

bool takeSection(ref Reader reader, ref const(ubyte)[] bytes) {
    uint length;
    if (!reader.take(length) || reader.at + length > reader.bytes.length) {
        return false;
    } else {
        bytes = reader.bytes[reader.at .. reader.at + length];
        reader.at += length;
        return true;
    }
}

bool readSections(ref Reader reader, ref SaveData data) {
    size_t start = reader.at;
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        const(ubyte)[] bytes;
        whole = reader.takeSection(bytes);
        taken += 1;
    }
    if (whole) {
        data.extra.appendAll(reader.bytes[start .. reader.at]);
    }
    return whole;
}

void applySections(ref Game game, ref const SaveData data) {
    Reader reader = Reader(data.extra.slice());
    uint count;
    reader.take(count);
    foreach (ref section; game.linkage.sections[0 .. lowerOf(cast(size_t) count, game.linkage.sections.length)]) {
        const(ubyte)[] bytes;
        reader.takeSection(bytes);
        section.read(game, bytes);
    }
}

void putPositions(ref Writer writer, ref const Graph graph, const(Position)[] places) {
    uint count = cast(uint) places.length;
    writer.put(count);
    Array!Face path;
    foreach (place; places) {
        pathFromRoot(graph, graph.slotOf(place.node).value, path);
        SavedPosition saved = SavedPosition(cast(uint) path.length, place.local);
        writer.put(saved);
        writer.putAll(path.slice());
    }
    path.release();
}

bool readPositions(T)(ref Reader reader, uint most, ref Array!T places, ref Array!Face paths) {
    uint count;
    bool whole = reader.take(count) && count <= most;
    uint taken = 0;
    while (whole && taken < count) {
        T saved;
        whole = reader.take(saved) && saved.faces <= MOST_PATH_FACES && reader.takeAll(saved.faces, paths);
        if (whole) {
            places.append(saved);
        }
        taken += 1;
    }
    return whole;
}

void putTape(ref Writer writer, ref const Tape tape) {
    writer.put(tape.start.velocity);
    writer.put(tape.startCamera);
    writer.put(tape.body);
    writer.put(tape.weight);
    writer.put(tape.copies);
    writer.put(tape.offCenter);
    uint count = cast(uint) tape.frames.length;
    writer.put(count);
    writer.putAll(tape.frames.slice());
    uint tools = cast(uint) tape.tools.length;
    writer.put(tools);
    writer.putAll(tape.tools.slice());
    uint contents = cast(uint) tape.contents.length;
    writer.put(contents);
    writer.putAll(tape.contents.slice());
    writer.put(tape.origin);
}

bool takeTape(ref Reader reader, ref Tape tape) {
    uint frames;
    uint tools;
    uint contents;
    bool begun = reader.take(tape.start.velocity) && reader.take(tape.startCamera) && reader.take(tape.body) && reader.take(tape.weight) && reader.take(tape.copies) && reader.take(tape.offCenter);
    bool played = begun && reader.take(frames) && reader.takeAll(frames, tape.frames) && reader.take(tools) && reader.takeAll(tools, tape.tools);
    return played && reader.take(contents) && reader.takeAll(contents, tape.contents) && reader.take(tape.origin) && tape.origin <= TapeOrigin.max;
}

bool readTapes(ref Reader reader, ref SaveData data) {
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        data.tapes.append(Tape.init);
        whole = reader.takeTape(data.tapes.ptr[data.tapes.length - 1]);
        taken += 1;
    }
    whole = whole && readPositions(reader, uint.max, data.cloneStarts, data.clonePaths);
    taken = 0;
    while (whole && taken < data.cloneStarts.length) {
        SavedClone clone;
        data.cloneTapes.append(Tape.init);
        whole = reader.take(clone) && reader.takeTape(data.cloneTapes.ptr[data.cloneTapes.length - 1]);
        data.clones.append(clone);
        taken += 1;
    }
    return whole;
}

Tape startedAt(ref const Tape saved, CharacterState start) {
    Tape made = saved.copy();
    made.start = start;
    made.start.velocity = saved.start.velocity;
    return made;
}

void writeGame(ref const Game game, ref Writer writer) {
    SaveHeader header = headerFor(game);
    writer.put(header);
    Array!Face path;
    Position body = game.characterState.position;
    pathFromRoot(game.world.graph, game.world.graph.slotOf(body.node).value, path);
    uint faces = cast(uint) path.length;
    writer.put(faces);
    writer.putAll(path.slice());
    writer.put(body.local);
    writer.put(game.characterState.up);
    writer.put(game.camera.heading);
    writer.put(game.camera.pitch);
    path.release();
    writer.put(game.inventory);
    writer.put(game.taping);
    writer.put(game.aside);
    writer.put(game.carried);
    writer.put(game.owned);
    uint noticed = game.noticed.count();
    writer.put(noticed);
    writer.putAll(game.noticed.slice());
    writer.put(game.time);
    writer.putJobs(game);
    writer.putSteps(game);
    uint counted = 0;
    foreach (ref const chunk, ref const edits; game.world.graph.edits.chunks) {
        counted += 1;
    }
    writer.put(counted);
    foreach (ref const chunk, ref const edits; game.world.graph.edits.chunks) {
        SavedEdits saved = SavedEdits(chunk.node, cast(uint) edits.cells.length, cast(uint) edits.records.length, chunk.corner);
        writer.put(saved);
        foreach (ref edit; edits.cells.slice()) {
            SavedCell cell = SavedCell(edit.cell, edit.material);
            writer.put(cell);
        }
        writer.putAll(edits.records.slice());
    }
    uint beaconCount = cast(uint) game.beacons.length;
    writer.put(beaconCount);
    Array!Face beaconPath;
    foreach (beacon; game.beacons.slice()) {
        pathFromRoot(game.world.graph, game.world.graph.slotOf(beacon.chunk.node).value, beaconPath);
        SavedBeacon saved = SavedBeacon(cast(uint) beaconPath.length, beacon.cell, beacon.chunk.corner);
        writer.put(saved);
        writer.putAll(beaconPath.slice());
    }
    beaconPath.release();
    Array!Position places;
    foreach (ref mark; game.marks.slice()) {
        places.append(mark.at);
    }
    writer.putPositions(game.world.graph, places.slice());
    foreach (ref mark; game.marks.slice()) {
        writer.put(mark.name);
    }
    uint tapeCount = cast(uint) game.tapes.length;
    writer.put(tapeCount);
    foreach (ref tape; game.tapes.slice()) {
        writer.putTape(tape);
    }
    places.clear();
    foreach (clone; game.clones.slice()) {
        places.append((*clone).tape.start.position);
    }
    writer.putPositions(game.world.graph, places.slice());
    places.release();
    foreach (clone; game.clones.slice()) {
        SavedClone saved = SavedClone((*clone).inventory, (*clone).spool, (*clone).name, (*clone).tape.start.up, (*clone).id);
        writer.put(saved);
        writer.putTape((*clone).tape);
    }
    writer.putSections(game);
}

const(char)* readGame(const(ubyte)[] bytes, ref const Game game, ref SaveData data) {
    Reader reader = Reader(bytes);
    if (!reader.take(data.header) || data.header.magic != SAVE_MAGIC) {
        return "is not a Caapi save.";
    } else if (data.header.format != SAVE_FORMAT || data.header.worldgen != WORLDGEN_VERSION || data.header.content != contentOf(game)) {
        return "was made with another version of the game and cannot be opened.";
    } else if (data.header.world != headerFor(game).world) {
        return "belongs to another world.";
    } else if (data.header.rules != game.rules) {
        return otherRules(data.header.rules);
    } else if (readBody(reader, data)) {
        return null;
    } else {
        return "is damaged and cannot be opened.";
    }
}

const(char)* otherRules(Rules saved) {
    final switch (saved) {
        case Rules.survival:
            return "is a Survival world and cannot be opened in Creative.";
        case Rules.creative:
            return "is a Creative world and cannot be opened in Survival.";
    }
}

bool readBody(ref Reader reader, ref SaveData data) {
    return readPath(reader, data) && readCharacter(reader, data) && readJobs(reader, data) && readSteps(reader, data) && readEdits(reader, data) && readBeacons(reader, data) && readMarks(reader, data) && readTapes(reader, data) && readSections(reader, data);
}

bool readCharacter(ref Reader reader, ref SaveData data) {
    return reader.take(data.local) && reader.take(data.up) && reader.take(data.heading) && reader.take(data.pitch) && reader.take(data.inventory) && reader.take(data.taping) && reader.take(data.aside) && reader.take(data.carried) && reader.take(data.owned) && readNoticed(reader, data) && reader.take(data.time);
}

bool readMarks(ref Reader reader, ref SaveData data) {
    return readPositions(reader, MOST_MARKS, data.marks, data.markPaths) && readMarkNames(reader, data);
}

bool readNoticed(ref Reader reader, ref SaveData data) {
    uint count;
    return reader.take(count) && reader.takeAll(count, data.noticed);
}

bool readMarkNames(ref Reader reader, ref SaveData data) {
    return reader.takeAll(cast(uint) data.marks.length, data.markNames);
}

bool readJobs(ref Reader reader, ref SaveData data) {
    uint count;
    bool whole = reader.take(data.lastJob) && reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        SavedJob saved;
        whole = reader.take(saved) && saved.stacks <= SLOT_COUNT;
        Job job = Job(saved.id);
        uint slot = 0;
        while (whole && slot < saved.stacks) {
            whole = reader.take(job.held.slots[slot]);
            slot += 1;
        }
        data.jobs.append(job);
        taken += 1;
    }
    return whole;
}

bool readSteps(ref Reader reader, ref SaveData data) {
    uint count;
    bool whole = reader.take(data.lastQueued) && reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        SavedStep saved;
        whole = reader.take(saved) && reader.takeAll(saved.taken, data.taken);
        data.steps.append(saved);
        taken += 1;
    }
    return whole;
}

bool readBeacons(ref Reader reader, ref SaveData data) {
    uint fitting = cast(uint)((reader.bytes.length - reader.at) / SavedBeacon.sizeof);
    return readPositions(reader, fitting, data.beacons, data.beaconPaths);
}

bool readPath(ref Reader reader, ref SaveData data) {
    uint faces;
    return reader.take(faces) && faces <= MOST_PATH_FACES && reader.takeAll(faces, data.path);
}

bool readEdits(ref Reader reader, ref SaveData data) {
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        SavedEdits saved;
        whole = reader.take(saved) && reader.takeAll(saved.cells, data.cells) && reader.takeAll(saved.records, data.records);
        data.chunks.append(saved);
        taken += 1;
    }
    return whole;
}

void applyEdits(ref Game game, ref const SaveData data) {
    size_t cell = 0;
    size_t record = 0;
    foreach (saved; data.chunks.slice()) {
        ChunkId chunk = ChunkId(saved.node, saved.corner);
        foreach (_; 0 .. saved.cells) {
            SavedCell edit = data.cells.ptr[cell];
            game.world.graph.edits.record(chunk, edit.cell, edit.material, Maybe!Material.init);
            cell += 1;
        }
        foreach (_; 0 .. saved.records) {
            game.world.graph.edits.keepRecord(chunk, data.records.ptr[record]);
            record += 1;
        }
    }
}

uint replayed(ref Graph graph, const(Face)[] path) {
    uint slot = graph.slotOf(ROOT_NODE).value;
    foreach (face; path) {
        slot = graph.ensureNeighborSlot(slot, face);
    }
    return slot;
}

bool isTakenBy(ref const Recipe recipe, Take taken) {
    return taken.need < recipe.needs.length &&taken.item.isAmong(recipe.needs[taken.need].accepted);
}

bool isReadBack(const(Recipe)[] recipes, ref const SaveData data, ref const SavedStep saved, size_t first) {
    if (saved.recipe >= recipes.length) {
        return false;
    } else {
        size_t part = first;
        while (part < first + saved.taken && isTakenBy(recipes[saved.recipe], data.taken.ptr[part])) {
            part += 1;
        }
        return part == first + saved.taken;
    }
}

bool isLost(uint job, const(uint)[] lost) {
    size_t index = 0;
    while (index < lost.length && lost[index] != job) {
        index += 1;
    }
    return index < lost.length;
}

Taken takenOf(const(Take)[] parts) {
    Taken taken;
    foreach (part; parts) {
        taken.add(part);
    }
    return taken;
}

void restoreQueue(ref Game game, ref const SaveData data, ref Array!uint lost) {
    const(Recipe)[] recipes = game.crafting.recipes.slice();
    size_t first = 0;
    foreach (ref saved; data.steps.slice()) {
        if (!isReadBack(recipes, data, saved, first)) {
            lost.append(saved.job);
        }
        first += saved.taken;
    }
    foreach (ref job; data.jobs.slice()) {
        if (!isLost(job.id, lost.slice())) {
            game.jobs.append(job);
        }
    }
    first = 0;
    foreach (ref saved; data.steps.slice()) {
        if (!isLost(saved.job, lost.slice())) {
            Crafting crafting = Crafting(takenOf(data.taken.slice()[first .. first + saved.taken]),saved.left, saved.recipe, CraftKind.recipe, saved.started, saved.job, saved.step);
            crafting.order = saved.order;
            game.requeue(crafting);
        }
        first += saved.taken;
    }
    game.lastJob = data.lastJob;
    game.lastQueued = data.lastQueued;
}

void returnLost(ref Game game, ref const SaveData data, const(uint)[] lost) {
    foreach (ref job; data.jobs.slice()) {
        if (isLost(job.id, lost)) {
            foreach (ref stack; job.held.slots) {
                if (!stack.isEmpty) {
                    game.store(stack);
                }
            }
        }
    }
    size_t first = 0;
    foreach (ref saved; data.steps.slice()) {
        if (isLost(saved.job, lost)) {
            foreach (ref part; data.taken.slice()[first .. first + saved.taken]) {
                if (part.item.kind != ItemKind.nothing) {
                    game.store(Stack(part.item, part.count));
                }
            }
        }
        first += saved.taken;
    }
}

void applyState(ref Game game, ref const SaveData data) {
    game.inventory = data.inventory;
    game.owned = data.owned;
    game.noticed.clear();
    foreach (insight; data.noticed.slice()) {
        game.noticed.add(insight);
    }
    game.time = data.time;
    foreach (ref saved; data.tapes.slice()) {
        game.tapes.append(startedAt(saved, CharacterState.init));
    }
    size_t walked = 0;
    foreach (index, saved; data.cloneStarts.slice()) {
        uint cloneSlot = replayed(game.world.graph, data.clonePaths.slice()[walked .. walked + saved.faces]);
        walked += saved.faces;
        const(SavedClone)* kept = &data.clones.ptr[index];
        CharacterState start = CharacterState(Position(game.world.graph.idAt(cloneSlot), saved.local), ZERO_VECTOR, kept.up, kept.up, kept.up);
        Clone* clone = keepClone(game, startedAt(data.cloneTapes.ptr[index], start), kept.id);
        clone.inventory = kept.inventory;
        clone.spool = kept.spool;
        clone.name = kept.name;
    }
    size_t along = 0;
    foreach (index, saved; data.marks.slice()) {
        uint markSlot = replayed(game.world.graph, data.markPaths.slice()[along .. along + saved.faces]);
        along += saved.faces;
        Position marked = Position(game.world.graph.idAt(markSlot), saved.local);
        if (isStartMark(cast(uint) index)) {
            game.markStart(marked);
        } else {
            game.keepMark(marked, Maybe!AreaId.init);
        }
        game.marks.ptr[index].name = data.markNames.ptr[index];
    }
    Array!uint lost;
    restoreQueue(game, data, lost);
    applySections(game, data);
    returnLost(game, data, lost.slice());
    lost.release();
    if (!data.carried.isEmpty) {
        game.store(data.carried);
    }
    size_t first = 0;
    foreach (saved; data.beacons.slice()) {
        uint beaconSlot = replayed(game.world.graph, data.beaconPaths.slice()[first .. first + saved.faces]);
        first += saved.faces;
        game.world.graph.reference(beaconSlot);
        game.beacons.append(Beacon(ChunkId(game.world.graph.idAt(beaconSlot), saved.corner), saved.cell));
    }
    uint slot = replayed(game.world.graph, data.path.slice());
    game.placeAt(Position(game.world.graph.idAt(slot), data.local), Length(0));
    game.characterState.up = data.up;
    game.camera.heading = data.heading;
    game.camera.pitch = data.pitch;
    game.followBody();
    game.updateView();
    if (data.taping == Taping.recording) {
        bringTogether(game, data.aside);
    }
}
