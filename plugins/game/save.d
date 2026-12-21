module plugins.game.save;

import core.stdc.string : memcpy;
import base.array : Array;
import base.clock : wallSeconds;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import base.readiness : Readiness;
import base.stdio : printed;
import base.units : Length, Time;
import base.vector3 : Vec3, ZERO_VECTOR;
import common.character.controller : CharacterState;
import common.edits : BlockRecord, CellEdit, ChunkEdits;
import common.graph : Graph, NodeId, ParentList, ROOT_NODE;
import common.node : ChunkId;
import common.position : Position;
import contract.api : ENTRY;
import contract.material : Material;
import geometry.honeycomb : Corner, Face;
import geometry.lorentz : Motion;
import plugins.crafting.crafting : IdSet, Insight, Job, Recipe, Step, Taken;
import plugins.crafting.inventory : Inventory, SLOT_COUNT, Stack, isAmong;
import plugins.crafting.items : Item, ItemKind, contentNameOf, itemAt, itemCount, itemNamed;
import plugins.game.bindings : Rules;
import plugins.game.clones : Clone, CloneFrame, MOST_TAPE_CONTENTS, Tape, TapeOrigin, Taping, bringTogether, keepClone;
import plugins.game.crafts : CraftKind, Crafting, requeue;
import plugins.game.game : Beacon, Game, Label;
import plugins.game.marks : MOST_MARKS, Mark;
import plugins.game.names : worldNameOf;
import plugins.game.worldmenu : SAVE_NAME_CAPACITY, SaveEntry, SaveName, SaveState, WORLD_NAME_CAPACITY;

enum uint SAVE_MAGIC = 0x63616170;
enum uint SAVE_FORMAT = 41;
enum uint MOST_SAVED_NAMES = 1 << 16;
enum uint MOST_NAME_BYTES = 1 << 10;
enum uint WORLDGEN_VERSION = 7;
enum size_t ENTRY_CAPACITY = 32;
enum uint MOST_PATH_FACES = 1 << 16;

struct SaveHeader {
    uint magic;
    uint format;
    uint worldgen;
    char[ENTRY_CAPACITY] entry = 0;
    char[WORLD_NAME_CAPACITY] world = 0;
    Rules rules;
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

char[ENTRY_CAPACITY] entryField() {
    char[ENTRY_CAPACITY] field = 0;
    memcpy(field.ptr, ENTRY.ptr, lowerOf(ENTRY.length, ENTRY_CAPACITY - 1));
    return field;
}

MaybeIndex!uint latestOf(const(SaveEntry)[] saves, const(char)[] world, Rules rules) {
    MaybeIndex!uint found;
    foreach (index, ref entry; saves) {
        if (entry.state == SaveState.playable && entry.worldName() == world && entry.rules == rules && (!found.exists || entry.savedAt > saves[found.value].savedAt)) {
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

struct SavedBeacon {
    uint faces;
    uint cell;
    Corner corner;
}

struct SavedPlace {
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

struct SavedTaken {
    Item item;
    ushort count;
    ubyte need;
}

struct Writer {
    Array!ubyte bytes;

    void put(T)(ref const T value) {
        bytes.appendAll((cast(const(ubyte)*) &value)[0 .. T.sizeof]);
    }

    void putAll(T)(const(T)[] values) {
        bytes.appendAll((cast(const(ubyte)*) values.ptr)[0 .. T.sizeof * values.length]);
    }
}

struct Reader {
    const(ubyte)[] bytes;
    size_t at;

    bool take(T)(ref T value) {
        if (at + T.sizeof > bytes.length) {
            return false;
        } else {
            memcpy(&value, bytes.ptr + at, T.sizeof);
            at += T.sizeof;
            return true;
        }
    }
}

struct Section {
    const(char)[] name;
    void function(ref const Game game, ref Writer writer) write;
    void function(ref Game game, const(ubyte)[] bytes, ref const Remap remap) read;
}

struct Remap {
    Array!ushort items;
    Array!(MaybeIndex!uint) upgrades;
    Array!(MaybeIndex!uint) insights;
    Array!(MaybeIndex!uint) recipes;

    Item item(Item saved) const {
        if (saved.id < items.length) {
            return Item(items.ptr[saved.id]);
        } else {
            return Item.init;
        }
    }

    Stack stack(Stack saved) const {
        Stack made = saved;
        made.item = item(saved.item);
        if (made.item.kind == ItemKind.nothing) {
            return Stack.init;
        } else {
            return made;
        }
    }

    MaybeIndex!uint recipe(uint saved) const {
        if (saved < recipes.length) {
            return recipes.ptr[saved];
        } else {
            return MaybeIndex!uint.init;
        }
    }

    Material material(Material saved) const {
        Item found = item(Item(saved.id));
        if (found.kind == ItemKind.block) {
            return found.block;
        } else {
            return Material.none;
        }
    }

    void release() {
        items.release();
        upgrades.release();
        insights.release();
        recipes.release();
    }
}

IdSet remapped(IdSet saved, const(MaybeIndex!uint)[] map) {
    IdSet made;
    foreach (index, now; map) {
        if (saved.has(cast(uint) index) && now.exists) {
            made.set(now.value);
        }
    }
    return made;
}

void putName(ref Writer writer, const(char)[] name) {
    uint length = cast(uint) name.length;
    writer.put(length);
    writer.putAll(name);
}

void putNames(T)(ref Writer writer, const(T)[] rows) {
    uint count = cast(uint) rows.length;
    writer.put(count);
    foreach (ref row; rows) {
        writer.putName(row.name);
    }
}

void putNameTables(ref Writer writer, ref const Game game) {
    uint count = game.crafting.items.itemCount();
    writer.put(count);
    foreach (index; 0 .. count) {
        Item item = game.crafting.items.itemAt(index);
        writer.put(item);
        writer.putName(game.crafting.items.contentNameOf(item));
    }
    writer.putNames(game.crafting.upgrades.slice());
    writer.putNames(game.crafting.insights.slice());
    writer.putNames(game.crafting.recipes.slice());
}

bool takeName(ref Reader reader, ref const(char)[] name) {
    uint length;
    if (!reader.take(length) || length > MOST_NAME_BYTES || reader.at + length > reader.bytes.length) {
        return false;
    } else {
        name = cast(const(char)[]) reader.bytes[reader.at .. reader.at + length];
        reader.at += length;
        return true;
    }
}

bool takeRows(T)(ref Reader reader, const(T)[] rows, ref Array!(MaybeIndex!uint) map) {
    uint count;
    if (!reader.take(count) || count > MOST_SAVED_NAMES) {
        return false;
    } else {
        foreach (_; 0 .. count) {
            const(char)[] name;
            if (!reader.takeName(name)) {
                return false;
            }
            uint index = 0;
            while (index < rows.length && rows[index].name != name) {
                index += 1;
            }
            if (index < rows.length) {
                map.append(MaybeIndex!uint.of(index));
            } else {
                map.append(MaybeIndex!uint.init);
            }
        }
        return true;
    }
}

bool takeNameTables(ref Reader reader, ref Remap remap, ref const Game game) {
    uint count;
    if (!reader.take(count) || count > MOST_SAVED_NAMES) {
        return false;
    } else {
        foreach (_; 0 .. count) {
            Item saved;
            const(char)[] name;
            if (!reader.take(saved) || !reader.takeName(name)) {
                return false;
            }
            while (remap.items.length <= saved.id) {
                remap.items.append(Item.init.id);
            }
            Maybe!Item found = game.crafting.items.itemNamed(name);
            if (found.exists) {
                remap.items.ptr[saved.id] = found.value.id;
            }
        }
        return reader.takeRows(game.crafting.upgrades.slice(), remap.upgrades) && reader.takeRows(game.crafting.insights.slice(), remap.insights) && reader.takeRows(game.crafting.recipes.slice(), remap.recipes);
    }
}

void remapData(ref SaveData data) {
    foreach (ref stack; data.inventory.slots) {
        stack = data.remap.stack(stack);
    }
    foreach (ref stack; data.aside.slots) {
        stack = data.remap.stack(stack);
    }
    foreach (ref clone; data.clones.slice()) {
        foreach (ref stack; clone.inventory.slots) {
            stack = data.remap.stack(stack);
        }
    }
    data.carried = data.remap.stack(data.carried);
    foreach (ref job; data.jobs.slice()) {
        foreach (ref stack; job.held.slots) {
            stack = data.remap.stack(stack);
        }
    }
    foreach (ref taken; data.taken.slice()) {
        taken.item = data.remap.item(taken.item);
    }
    data.owned = data.owned.remapped(data.remap.upgrades.slice());
    Array!Insight noticed;
    foreach (insight; data.noticed.slice()) {
        if (insight.id < data.remap.insights.length && data.remap.insights.ptr[insight.id].exists) {
            noticed.append(Insight(cast(ubyte) data.remap.insights.ptr[insight.id].value));
        }
    }
    data.noticed.release();
    data.noticed = noticed;
    foreach (ref edit; data.cells.slice()) {
        edit.material = data.remap.material(edit.material);
    }
}

struct SaveData {
    SaveHeader header;
    Remap remap;
    Array!Face path;
    Motion!float local;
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
    Array!SavedTaken taken;
    Array!SavedEdits chunks;
    Array!CellEdit cells;
    Array!BlockRecord records;
    Array!SavedBeacon beacons;
    Array!Face beaconPaths;
    Array!SavedPlace marks;
    Array!Face markPaths;
    Array!Label markNames;
    MaybeIndex!uint led;
    Array!Tape tapes;
    Array!SavedClone clones;
    Array!Tape cloneTapes;
    Array!SavedPlace cloneStarts;
    Array!Face clonePaths;
    Array!ubyte extra;

    void release() {
        remap.release();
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
    SaveHeader header = SaveHeader(SAVE_MAGIC, SAVE_FORMAT, WORLDGEN_VERSION, entryField());
    const(char)[] world = worldNameOf(game.world.graph.worldgen, game.loaded.palette);
    memcpy(header.world.ptr, world.ptr, lowerOf(world.length, WORLD_NAME_CAPACITY - 1));
    header.rules = game.rules;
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

void putStep(ref Writer writer, const(Recipe)[] recipes, ref const Crafting crafting) {
    const(Recipe)* recipe = &recipes[crafting.index];
    Array!SavedTaken taken;
    foreach (need, ref ingredient; recipe.needs[0 .. recipe.needed]) {
        foreach (option, item; ingredient.accepted) {
            if (crafting.taken.counts[need][option] > 0) {
                taken.append(SavedTaken(item, crafting.taken.counts[need][option], cast(ubyte) need));
            }
        }
    }
    SavedStep saved = SavedStep(crafting.left, crafting.index, crafting.job, crafting.order, cast(uint) taken.length, crafting.started, crafting.step);
    writer.put(saved);
    writer.putAll(taken.slice());
    taken.release();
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
            writer.putStep(game.crafting.recipes.slice(), crafting);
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
        writer.putName(section.name);
        writer.put(length);
        writer.putAll(part.bytes.slice());
        part.bytes.release();
    }
}

bool takeSection(ref Reader reader, ref const(char)[] name, ref const(ubyte)[] bytes) {
    uint length;
    if (!reader.takeName(name) || !reader.take(length) || reader.at + length > reader.bytes.length) {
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
        const(char)[] name;
        const(ubyte)[] bytes;
        whole = reader.takeSection(name, bytes);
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
    foreach (_; 0 .. count) {
        const(char)[] name;
        const(ubyte)[] bytes;
        reader.takeSection(name, bytes);
        foreach (ref section; game.linkage.sections) {
            if (section.name == name) {
                section.read(game, bytes, data.remap);
            }
        }
    }
}

void putPlaces(ref Writer writer, ref const Graph graph, const(Position)[] places) {
    uint count = cast(uint) places.length;
    writer.put(count);
    Array!Face path;
    foreach (place; places) {
        pathFromRoot(graph, graph.slotOf(place.node).value, path);
        SavedPlace saved = SavedPlace(cast(uint) path.length, place.local);
        writer.put(saved);
        writer.putAll(path.slice());
    }
    path.release();
}

bool readPlaces(T)(ref Reader reader, uint most, ref Array!T places, ref Array!Face paths) {
    uint count;
    bool counted = reader.take(count) && count <= most;
    if (counted) {
        foreach (_; 0 .. count) {
            T saved;
            if (!reader.take(saved) || saved.faces > MOST_PATH_FACES) {
                return false;
            }
            places.append(saved);
            foreach (face; 0 .. saved.faces) {
                Face along;
                if (!reader.take(along)) {
                    return false;
                }
                paths.append(along);
            }
        }
    }
    return counted;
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
    writer.put(tape.contents);
    writer.put(tape.contentCount);
    writer.put(tape.origin);
}

bool takeTape(ref Reader reader, ref Tape tape) {
    uint count;
    if (!reader.take(tape.start.velocity) || !reader.take(tape.startCamera) || !reader.take(tape.body) || !reader.take(tape.weight) || !reader.take(tape.copies) || !reader.take(tape.offCenter) || !reader.take(count)) {
        return false;
    } else {
        foreach (_; 0 .. count) {
            CloneFrame frame;
            if (!reader.take(frame)) {
                return false;
            }
            tape.frames.append(frame);
        }
        uint tools;
        if (!reader.take(tools)) {
            return false;
        }
        foreach (_; 0 .. tools) {
            Item tool;
            if (!reader.take(tool)) {
                return false;
            }
            tape.tools.append(tool);
        }
        return reader.take(tape.contents) && reader.take(tape.contentCount) && tape.contentCount <= MOST_TAPE_CONTENTS && reader.take(tape.origin) && tape.origin <= TapeOrigin.max;
    }
}

bool readTapes(ref Reader reader, ref SaveData data) {
    uint count;
    if (!reader.take(count)) {
        return false;
    } else {
        foreach (_; 0 .. count) {
            data.tapes.append(Tape.init);
            if (!reader.takeTape(data.tapes.ptr[data.tapes.length - 1])) {
                return false;
            }
        }
        if (!readPlaces(reader, uint.max, data.cloneStarts, data.clonePaths)) {
            return false;
        }
        foreach (_; 0 .. data.cloneStarts.length) {
            SavedClone clone;
            data.cloneTapes.append(Tape.init);
            if (!reader.take(clone) || !reader.takeTape(data.cloneTapes.ptr[data.cloneTapes.length - 1])) {
                return false;
            }
            data.clones.append(clone);
        }
        return true;
    }
}

Tape remapped(ref const Tape saved, CharacterState start, ref const Remap remap) {
    Tape made = saved.copy();
    made.start = start;
    made.start.velocity = saved.start.velocity;
    foreach (ref frame; made.frames.slice()) {
        frame.placed = remap.item(frame.placed);
    }
    made.tools.clear();
    foreach (tool; saved.tools.slice()) {
        Item now = remap.item(tool);
        if (now.kind != ItemKind.nothing) {
            made.tools.append(now);
        }
    }
    return made;
}
void writeGame(ref const Game game, ref Writer writer) {
    SaveHeader header = headerFor(game);
    writer.put(header);
    writer.putNameTables(game);
    Array!Face path;
    Position body = game.characterState.position;
    pathFromRoot(game.world.graph, game.world.graph.slotOf(body.node).value, path);
    uint faces = cast(uint) path.length;
    writer.put(faces);
    writer.putAll(path.slice());
    writer.put(body.local);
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
        writer.putAll(edits.cells.slice());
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
    writer.putPlaces(game.world.graph, places.slice());
    foreach (ref mark; game.marks.slice()) {
        writer.put(mark.name);
    }
    writer.put(game.led);
    uint tapeCount = cast(uint) game.tapes.length;
    writer.put(tapeCount);
    foreach (ref tape; game.tapes.slice()) {
        writer.putTape(tape);
    }
    places.clear();
    foreach (clone; game.clones.slice()) {
        places.append((*clone).tape.start.position);
    }
    writer.putPlaces(game.world.graph, places.slice());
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
        return "is not a caapi save";
    } else if (data.header.format != SAVE_FORMAT) {
        return "was written by another save format";
    } else if (data.header.worldgen != WORLDGEN_VERSION) {
        return "was written for another version of world generation, so its edits would not line up";
    } else if (data.header.world != headerFor(game).world) {
        return "belongs to another world";
    } else if (data.header.rules != game.rules) {
        return "was played in the other mode";
    } else {
        const(char)* problem = "is cut short in its names";
        if (reader.takeNameTables(data.remap, game)) {
            problem = readBody(reader, data);
        }
        if (problem is null) {
            remapData(data);
        }
        return problem;
    }
}

const(char)* readBody(ref Reader reader, ref SaveData data) {
    if (!readPath(reader, data)) {
        return "is cut short in the body's place";
    } else if (!reader.take(data.local) || !reader.take(data.inventory) || !reader.take(data.taping) || !reader.take(data.aside) || !reader.take(data.carried) || !reader.take(data.owned) || !readNoticed(reader, data) || !reader.take(data.time)) {
        return "is cut short in the inventory";
    } else if (!readJobs(reader, data) || !readSteps(reader, data)) {
        return "is cut short in the crafting queue";
    } else if (!readEdits(reader, data)) {
        return "is cut short in the edits";
    } else if (!readBeacons(reader, data)) {
        return "is cut short in the beacons";
    } else if (!readPlaces(reader, MOST_MARKS, data.marks, data.markPaths) || !readMarkNames(reader, data) || !reader.take(data.led) || (data.led.exists && data.led.value > data.marks.length)) {
        return "is cut short in the marks";
    } else if (!readTapes(reader, data)) {
        return "is cut short in the clones";
    } else if (!readSections(reader, data)) {
        return "is cut short in what the mods saved";
    } else {
        return null;
    }
}

bool readNoticed(ref Reader reader, ref SaveData data) {
    uint count;
    bool counted = reader.take(count) && count <= MOST_SAVED_NAMES;
    if (counted) {
        foreach (_; 0 .. count) {
            Insight insight;
            if (!reader.take(insight)) {
                return false;
            }
            data.noticed.append(insight);
        }
    }
    return counted;
}

bool readMarkNames(ref Reader reader, ref SaveData data) {
    foreach (_; 0 .. data.marks.length) {
        Label name;
        if (!reader.take(name)) {
            return false;
        }
        data.markNames.append(name);
    }
    return true;
}

bool readJobs(ref Reader reader, ref SaveData data) {
    uint count;
    bool counted = reader.take(data.lastJob) && reader.take(count);
    if (counted) {
        foreach (_; 0 .. count) {
            SavedJob saved;
            if (!reader.take(saved) || saved.stacks > SLOT_COUNT) {
                return false;
            }
            Job job = Job(saved.id);
            foreach (slot; 0 .. saved.stacks) {
                if (!reader.take(job.held.slots[slot])) {
                    return false;
                }
            }
            data.jobs.append(job);
        }
    }
    return counted;
}

bool readSteps(ref Reader reader, ref SaveData data) {
    uint count;
    bool counted = reader.take(data.lastQueued) && reader.take(count);
    if (counted) {
        foreach (_; 0 .. count) {
            SavedStep saved;
            if (!reader.take(saved)) {
                return false;
            }
            data.steps.append(saved);
            foreach (part; 0 .. saved.taken) {
                SavedTaken taken;
                if (!reader.take(taken)) {
                    return false;
                }
                data.taken.append(taken);
            }
        }
    }
    return counted;
}

bool readBeacons(ref Reader reader, ref SaveData data) {
    uint fitting = cast(uint)((reader.bytes.length - reader.at) / SavedBeacon.sizeof);
    return readPlaces(reader, fitting, data.beacons, data.beaconPaths);
}

bool readPath(ref Reader reader, ref SaveData data) {
    uint faces;
    bool counted = reader.take(faces) && faces <= MOST_PATH_FACES;
    if (counted) {
        data.path.resize(faces);
        foreach (index; 0 .. faces) {
            if (!reader.take(data.path.ptr[index])) {
                return false;
            }
        }
    }
    return counted;
}

bool readEdits(ref Reader reader, ref SaveData data) {
    uint chunkCount;
    bool counted = reader.take(chunkCount);
    if (counted) {
        foreach (_; 0 .. chunkCount) {
            SavedEdits saved;
            if (!reader.take(saved)) {
                return false;
            }
            data.chunks.append(saved);
            foreach (cell; 0 .. saved.cells) {
                CellEdit edit;
                if (!reader.take(edit)) {
                    return false;
                }
                data.cells.append(edit);
            }
            foreach (record; 0 .. saved.records) {
                BlockRecord kept;
                if (!reader.take(kept)) {
                    return false;
                }
                data.records.append(kept);
            }
        }
    }
    return counted;
}

void applyEdits(ref Game game, ref const SaveData data) {
    size_t cell = 0;
    size_t record = 0;
    foreach (saved; data.chunks.slice()) {
        ChunkId chunk = ChunkId(saved.node, saved.corner);
        foreach (_; 0 .. saved.cells) {
            CellEdit edit = data.cells.ptr[cell];
            game.world.graph.edits.record(chunk, edit.cell, edit.material);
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

bool isTakenBy(ref const Recipe recipe, SavedTaken taken) {
    return taken.need < recipe.needed && taken.item.isAmong(recipe.needs[taken.need].accepted);
}

bool isReadBack(const(Recipe)[] recipes, ref const SaveData data, ref const SavedStep saved, size_t first) {
    MaybeIndex!uint index = data.remap.recipe(saved.recipe);
    if (!index.exists) {
        return false;
    } else {
        size_t part = first;
        while (part < first + saved.taken && isTakenBy(recipes[index.value], data.taken.ptr[part])) {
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

Taken takenOf(ref const Recipe recipe, const(SavedTaken)[] parts) {
    Taken taken;
    foreach (ref part; parts) {
        uint option = 0;
        while (recipe.needs[part.need].accepted[option] != part.item) {
            option += 1;
        }
        taken.counts[part.need][option] = part.count;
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
            uint index = data.remap.recipe(saved.recipe).value;
            Crafting crafting = Crafting(takenOf(recipes[index], data.taken.slice()[first .. first + saved.taken]), saved.left, index, CraftKind.recipe, saved.started, saved.job, saved.step);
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
        game.tapes.append(remapped(saved, CharacterState.init, data.remap));
    }
    size_t walked = 0;
    foreach (index, saved; data.cloneStarts.slice()) {
        uint cloneSlot = replayed(game.world.graph, data.clonePaths.slice()[walked .. walked + saved.faces]);
        walked += saved.faces;
        const(SavedClone)* kept = &data.clones.ptr[index];
        CharacterState start = CharacterState(Position(game.world.graph.idAt(cloneSlot), saved.local), ZERO_VECTOR, kept.up, kept.up, kept.up);
        Clone* clone = keepClone(game, remapped(data.cloneTapes.ptr[index], start, data.remap), kept.id);
        clone.inventory = kept.inventory;
        clone.spool = kept.spool;
        clone.name = kept.name;
    }
    size_t along = 0;
    foreach (index, saved; data.marks.slice()) {
        uint markSlot = replayed(game.world.graph, data.markPaths.slice()[along .. along + saved.faces]);
        along += saved.faces;
        game.world.graph.reference(markSlot);
        game.marks.append(Mark(Position(game.world.graph.idAt(markSlot), saved.local), data.markNames.ptr[index]));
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
    game.led = data.led;
    uint slot = replayed(game.world.graph, data.path.slice());
    game.placeAt(Position(game.world.graph.idAt(slot), data.local), Length(0));
    if (data.taping == Taping.recording) {
        bringTogether(game, data.aside);
    }
}

