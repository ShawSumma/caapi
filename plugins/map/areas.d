module plugins.map.areas;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.readiness : Readiness;
import base.stdio : printed;
import base.units : Time;
import client.rooms : Rooms, RoomsHere;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.blueprint : Under;
import common.worldgen.gravity : isGravityKnown, nearestGround, underAt;
import common.worldgen.tags : KindTag, RoomTag;
import geometry.honeycomb : Face;
import geometry.lorentz : Point;
import plugins.map.marks : START_MARK;
import plugins.session.game : Game, System;
import plugins.session.save : Reader, SavedPosition, Section, Writer, putPositions, readPositions, replayed;

enum uint MOST_AREA_DEPTH = 8;
enum Time AREA_SETTLE = Time(1);
enum Time AREA_QUIET = Time(10);
enum Time AREA_TOAST = Time(4);

struct AreaId {
    ushort id;

    Maybe!AreaId around() const {
        return Maybe!AreaId.of(this);
    }
}

struct PlaceGroup {
    uint id;
    string title;

    Maybe!PlaceGroup listed() const {
        return Maybe!PlaceGroup.of(this);
    }
}

struct AreaKind {
    string title;
    Maybe!PlaceGroup listed;
    Maybe!AreaId within;
    KindTag ground;
    KindTag under;
    RoomTag room;
    KindTag sight;
    KindTag near;
    Occurrence occurs;
}

enum Occurrence : ubyte {
    anywhere,
    scene,
}

struct AreaPath {
    AreaId[MOST_AREA_DEPTH] areas;
    uint count;

    const(AreaId)[] slice() const return {
        return areas[0 .. count];
    }

    void add(AreaId area) {
        areas[count] = area;
        count += 1;
    }

    Maybe!AreaId leaf() const {
        if (count > 0) {
            return Maybe!AreaId.of(areas[count - 1]);
        } else {
            return Maybe!AreaId.init;
        }
    }
}

enum Finding : ubyte {
    revisited,
    discovered,
}

struct Toast {
    AreaPath path;
    Time at;
    Finding finding;
}

struct Discovery {
    AreaId area;
    Time at;
    Maybe!AreaId from;
    Maybe!AreaId within;
    Maybe!Position spot;
}

enum Travel : ubyte {
    walked,
    placed,
}

struct Crossing {
    AreaId near;
    AreaId far;
    uint count;
    Time last;
}

enum PlaceKind : ubyte {
    area,
    mark,
}

struct Place {
    ushort index;
    PlaceKind kind;
}

struct Seen {
    uint places;
    uint crossings;
}

struct Areas {
    Rooms rooms;
    AreaPath current;
    AreaPath candidate;
    Time candidateSince;
    Maybe!Toast toast;
    Array!Discovery found;
    Array!Crossing crossings;
    Array!(Maybe!Time) left;
    Travel travel;
    Maybe!Place chosen;
    Maybe!Place target;
    Seen seen;
    Seen fresh;
    Time shownAt;

    void leave() {
        rooms.memos.forget();
        current = AreaPath.init;
        candidate = AreaPath.init;
        candidateSince = Time(0);
        toast = Maybe!Toast.init;
        left.clear();
        travel = Travel.walked;
        chosen = Maybe!Place.init;
        target = Maybe!Place.init;
        foreach (ref discovery; found.slice()) {
            discovery.spot = Maybe!Position.init;
        }
    }

    void forget() {
        found.clear();
        crossings.clear();
        seen = Seen.init;
        fresh = Seen.init;
    }

    void forgetMark(uint index) {
        chosen = withoutMark(chosen, index);
        target = withoutMark(target, index);
    }

    void release() {
        rooms.release();
        found.release();
        crossings.release();
        left.release();
    }
}

Maybe!Place withoutMark(Maybe!Place place, uint removed) {
    if (!place.exists || place.value.kind != PlaceKind.mark || place.value.index < removed) {
        return place;
    } else if (place.value.index == removed) {
        return Maybe!Place.init;
    } else {
        return Maybe!Place.of(Place(cast(ushort)(place.value.index - 1), PlaceKind.mark));
    }
}

const(char)[] areaTitle(const(AreaKind)[] kinds, AreaId area) {
    return kinds[area.id].title;
}

Maybe!AreaId areaWithin(const(AreaKind)[] kinds, AreaId area) {
    return kinds[area.id].within;
}

AreaId addArea(ref Array!AreaKind kinds, AreaKind kind) {
    kinds.append(kind);
    AreaId made = AreaId(cast(ushort)(kinds.length - 1));
    assert(kinds.slice().depthOf(made) <= MOST_AREA_DEPTH);
    return made;
}

Maybe!AreaId areaAt(size_t index, size_t count) {
    if (index < count) {
        return Maybe!AreaId.of(AreaId(cast(ushort) index));
    } else {
        return Maybe!AreaId.init;
    }
}

uint depthOf(const(AreaKind)[] kinds, AreaId area) {
    uint depth = 1;
    Maybe!AreaId above = kinds.areaWithin(area);
    while (above.exists && depth <= MOST_AREA_DEPTH) {
        depth += 1;
        above = kinds.areaWithin(above.value);
    }
    return depth;
}

bool isGroundArea(ref const AreaKind kind, KindTag ground) {
    return kind.ground.exists && kind.ground == ground && !kind.under.exists && !kind.within.exists;
}

bool isLayerArea(ref const AreaKind kind, KindTag layer, KindTag ground) {
    return kind.under.exists && kind.under == layer && kind.ground == ground;
}

Maybe!AreaId firstArea(alias matches)(const(AreaKind)[] kinds) {
    size_t index = 0;
    while (index < kinds.length && !matches(kinds[index])) {
        index += 1;
    }
    return areaAt(index, kinds.length);
}

Maybe!AreaId areaOfGround(const(AreaKind)[] kinds, KindTag ground) {
    bool matches(ref const AreaKind kind) {
        return isGroundArea(kind, ground);
    }
    return kinds.firstArea!matches();
}

Maybe!AreaId areaUnder(const(AreaKind)[] kinds, KindTag layer, KindTag ground) {
    bool ownLayer(ref const AreaKind kind) {
        return isLayerArea(kind, layer, ground);
    }
    bool anyLayer(ref const AreaKind kind) {
        return isLayerArea(kind, layer, KindTag.init);
    }
    Maybe!AreaId own = kinds.firstArea!ownLayer();
    if (own.exists) {
        return own;
    } else {
        return kinds.firstArea!anyLayer();
    }
}

Maybe!AreaId areaOfRoom(const(AreaKind)[] kinds, RoomTag room) {
    bool matches(ref const AreaKind kind) {
        return room.exists && kind.room == room;
    }
    return kinds.firstArea!matches();
}

AreaPath chainOf(const(AreaKind)[] kinds, AreaId leaf) {
    AreaId[MOST_AREA_DEPTH] inward;
    uint count = 0;
    Maybe!AreaId at = Maybe!AreaId.of(leaf);
    while (at.exists) {
        inward[count] = at.value;
        count += 1;
        at = kinds.areaWithin(at.value);
    }
    AreaPath path;
    while (count > 0) {
        count -= 1;
        path.add(inward[count]);
    }
    return path;
}

AreaPath areaPathAt(ref Game game, Position at) {
    const(AreaKind)[] kinds = game.tables.areaKinds.slice();
    AreaPath path;
    Graph* graph = &game.world.graph;
    uint slot = graph.slotOf(at.node).value;
    if ((*graph).isGravityKnown(slot)) {
        RoomsHere rooms = game.areas.rooms.roomsAt(*graph, at);
        Maybe!AreaId room = kinds.areaOfRoom(rooms.room);
        if (room.exists) {
            path = kinds.chainOf(room.value);
        } else {
            KindTag ground = graph.horospheres.tagOf((*graph).nearestGround(slot, at.local * Point!float.origin()).horosphere);
            Maybe!AreaId own = kinds.areaOfGround(ground);
            if (own.exists) {
                path.add(own.value);
            }
            const(Under)* under = (*graph).underAt(at);
            if (under !is null) {
                Maybe!AreaId layer = kinds.areaUnder(under.look.layer, ground);
                if (layer.exists) {
                    path.add(layer.value);
                }
            }
            Maybe!AreaId beside = kinds.areaOfRoom(rooms.beside);
            if (beside.exists) {
                path = withChain(path, kinds.chainOf(beside.value));
            }
        }
    }
    return path;
}

AreaPath withChain(AreaPath path, AreaPath chain) {
    AreaPath made = path;
    foreach (area; chain.slice()) {
        if (!isOnPath(made, area) && made.count < MOST_AREA_DEPTH) {
            made.add(area);
        }
    }
    return made;
}

bool isOnPath(ref const AreaPath path, AreaId area) {
    size_t index = 0;
    while (index < path.count && path.areas[index] != area) {
        index += 1;
    }
    return index < path.count;
}

bool isFound(ref const Game game, AreaId area) {
    return discoveryOf(game, area).exists;
}

bool isLeftLately(ref const Game game, AreaId area) {
    return area.id < game.areas.left.length && game.areas.left.ptr[area.id].exists && game.time - game.areas.left.ptr[area.id].value < AREA_QUIET;
}

void noteLeft(ref Game game, AreaId area) {
    while (game.areas.left.length <= area.id) {
        game.areas.left.append(Maybe!Time.init);
    }
    game.areas.left.ptr[area.id] = Maybe!Time.of(game.time);
}

void stepAreas(ref Game game, Time) {
    AreaPath here = areaPathAt(game, game.characterState.position);
    if (here != game.areas.candidate) {
        game.areas.candidate = here;
        game.areas.candidateSince = game.time;
    }
    bool settled = !(game.time - game.areas.candidateSince < AREA_SETTLE);
    if (game.areas.candidate != game.areas.current && settled) {
        enterArea(game, game.areas.candidate);
    } else if (game.areas.candidate == game.areas.current && settled) {
        game.areas.travel = Travel.walked;
    }
}

void enterArea(ref Game game, AreaPath path) {
    Maybe!AreaId was = game.areas.current.leaf();
    Maybe!AreaId leaf = path.leaf();
    Finding finding = Finding.revisited;
    if (leaf.exists && !isFound(game, leaf.value)) {
        finding = Finding.discovered;
    }
    Maybe!AreaId outer;
    foreach (area; path.slice()) {
        if (!isFound(game, area)) {
            Position spot = game.characterState.position;
            game.world.graph.reference(game.world.graph.slotOf(spot.node).value);
            game.areas.found.append(Discovery(area, game.time, was, outer, Maybe!Position.of(spot)));
        }
        outer = Maybe!AreaId.of(area);
    }
    if (was.exists && was != leaf) {
        noteLeft(game, was.value);
    }
    if (game.areas.travel == Travel.walked && was.exists && leaf.exists && was != leaf) {
        noteCrossing(game, was.value, leaf.value);
    }
    if (leaf.exists && leaf != was && (finding == Finding.discovered || !isLeftLately(game, leaf.value))) {
        game.areas.toast = Maybe!Toast.of(Toast(path, game.time, finding));
    }
    if (game.marks.length > START_MARK && !was.exists && !game.marks.ptr[START_MARK].area.exists) {
        game.marks.ptr[START_MARK].area = leaf;
    }
    game.areas.current = path;
    game.areas.travel = Travel.walked;
}

Crossing crossingOf(AreaId one, AreaId other) {
    if (one.id < other.id) {
        return Crossing(one, other);
    } else {
        return Crossing(other, one);
    }
}

MaybeIndex!uint crossingIndex(ref const Game game, AreaId one, AreaId other) {
    Crossing wanted = crossingOf(one, other);
    uint index = 0;
    while (index < game.areas.crossings.length && !(game.areas.crossings.ptr[index].near == wanted.near && game.areas.crossings.ptr[index].far == wanted.far)) {
        index += 1;
    }
    return MaybeIndex!uint.within(index, game.areas.crossings.length);
}

void noteCrossing(ref Game game, AreaId from, AreaId to) {
    MaybeIndex!uint index = crossingIndex(game, from, to);
    if (index.exists) {
        game.areas.crossings.ptr[index.value].count += 1;
        game.areas.crossings.ptr[index.value].last = game.time;
    } else {
        Crossing made = crossingOf(from, to);
        made.count = 1;
        made.last = game.time;
        game.areas.crossings.append(made);
    }
}

Maybe!AreaId otherEnd(ref const Crossing crossing, AreaId end) {
    if (crossing.near == end) {
        return Maybe!AreaId.of(crossing.far);
    } else if (crossing.far == end) {
        return Maybe!AreaId.of(crossing.near);
    } else {
        return Maybe!AreaId.init;
    }
}

bool isCrossed(ref const Game game, AreaId area) {
    size_t index = 0;
    while (index < game.areas.crossings.length && !otherEnd(game.areas.crossings.ptr[index], area).exists) {
        index += 1;
    }
    return index < game.areas.crossings.length;
}

bool wayBetween(ref const Game game, AreaId from, AreaId to, ref Array!AreaId way) {
    way.clear();
    Array!(Maybe!AreaId) before;
    before.resize(game.tables.areaKinds.length);
    Array!AreaId queue;
    queue.append(from);
    before.ptr[from.id] = Maybe!AreaId.of(from);
    size_t next = 0;
    while (next < queue.length && !before.ptr[to.id].exists) {
        AreaId at = queue.ptr[next];
        next += 1;
        foreach (ref crossing; game.areas.crossings.slice()) {
            Maybe!AreaId beyond = otherEnd(crossing, at);
            if (beyond.exists && !before.ptr[beyond.value.id].exists) {
                before.ptr[beyond.value.id] = Maybe!AreaId.of(at);
                queue.append(beyond.value);
            }
        }
    }
    bool joined = before.ptr[to.id].exists;
    if (joined) {
        AreaId at = to;
        way.append(at);
        while (at != from) {
            at = before.ptr[at.id].value;
            way.append(at);
        }
        foreach (index; 0 .. way.length / 2) {
            AreaId swapped = way.ptr[index];
            way.ptr[index] = way.ptr[way.length - 1 - index];
            way.ptr[way.length - 1 - index] = swapped;
        }
    }
    before.release();
    queue.release();
    return joined;
}

MaybeIndex!uint discoveryOf(ref const Game game, AreaId area) {
    uint index = 0;
    while (index < game.areas.found.length && game.areas.found.ptr[index].area != area) {
        index += 1;
    }
    return MaybeIndex!uint.within(index, game.areas.found.length);
}

Maybe!AreaId foundWithin(ref const Game game, AreaId area) {
    MaybeIndex!uint found = discoveryOf(game, area);
    if (found.exists) {
        return game.areas.found.ptr[found.value].within;
    } else {
        return Maybe!AreaId.init;
    }
}

AreaPath foundPathOf(ref const Game game, AreaId leaf) {
    AreaId[MOST_AREA_DEPTH] inward;
    uint count = 0;
    Maybe!AreaId at = Maybe!AreaId.of(leaf);
    while (at.exists && count < MOST_AREA_DEPTH) {
        inward[count] = at.value;
        count += 1;
        at = foundWithin(game, at.value);
    }
    AreaPath path;
    while (count > 0) {
        count -= 1;
        path.add(inward[count]);
    }
    return path;
}

Maybe!AreaId areaOfPlace(ref const Game game, Place place) {
    final switch (place.kind) {
        case PlaceKind.area:
            return Maybe!AreaId.of(AreaId(place.index));
        case PlaceKind.mark:
            return game.marks.ptr[place.index].area;
    }
}

Maybe!AreaId journeyStart(ref const Game game) {
    if (game.areas.found.length > 0) {
        return Maybe!AreaId.of(game.areas.found.ptr[0].area);
    } else {
        return Maybe!AreaId.init;
    }
}

Maybe!AreaId targetArea(ref const Game game) {
    if (game.areas.target.exists) {
        return areaOfPlace(game, game.areas.target.value);
    } else {
        return Maybe!AreaId.init;
    }
}

Maybe!AreaId areaLedTo(ref const Game game) {
    Maybe!Place target = game.areas.target;
    if (!target.exists || target.value.kind != PlaceKind.area || isOnPath(game.areas.current, AreaId(target.value.index))) {
        return Maybe!AreaId.init;
    } else {
        return Maybe!AreaId.of(AreaId(target.value.index));
    }
}

MaybeIndex!uint markLedTo(ref const Game game) {
    Maybe!Place target = game.areas.target;
    if (target.exists && target.value.kind == PlaceKind.mark) {
        return MaybeIndex!uint.of(target.value.index);
    } else {
        return MaybeIndex!uint.init;
    }
}

Maybe!Position spotLedTo(ref const Game game) {
    MaybeIndex!uint mark = markLedTo(game);
    Maybe!AreaId area = areaLedTo(game);
    if (mark.exists) {
        return Maybe!Position.of(game.marks.ptr[mark.value].at);
    } else if (area.exists && isFound(game, area.value)) {
        return game.areas.found.ptr[discoveryOf(game, area.value).value].spot;
    } else {
        return Maybe!Position.init;
    }
}

Seen seenNow(ref const Game game) {
    return Seen(cast(uint) game.areas.found.length, cast(uint) game.areas.crossings.length);
}

bool hasUnseen(ref const Game game) {
    return game.areas.found.length > game.areas.seen.places || game.areas.crossings.length > game.areas.seen.crossings;
}

void openedMap(ref Game game) {
    game.areas.fresh = game.areas.seen;
    game.areas.seen = seenNow(game);
    game.areas.shownAt = game.time;
    Maybe!AreaId here = game.areas.current.leaf();
    if (here.exists) {
        game.areas.chosen = Maybe!Place.of(Place(here.value.id, PlaceKind.area));
    } else {
        game.areas.chosen = Maybe!Place.init;
    }
}

void closedMap(ref Game game) {
    game.areas.seen = seenNow(game);
}

const(char)[] pathText(const(AreaKind)[] kinds, const(AreaId)[] path, char[] buffer) {
    size_t length = 0;
    foreach (index, area; path) {
        const(char)[] separator = "";
        if (index > 0) {
            separator = ", ";
        }
        const(char)[] title = kinds.areaTitle(area);
        length += printed(buffer[length .. $], "%.*s%.*s", cast(int) separator.length, separator.ptr, cast(int) title.length, title.ptr).length;
    }
    return buffer[0 .. length];
}

void writeAreas(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.areas.found.length;
    writer.put(count);
    Array!Position spots;
    foreach (ref found; game.areas.found.slice()) {
        writer.put(found.area);
        writer.put(found.at);
        writer.put(found.from);
        Readiness spotted = Readiness.pending;
        if (found.spot.exists) {
            spotted = Readiness.ready;
            spots.append(found.spot.value);
        }
        writer.put(spotted);
    }
    writer.putPositions(game.world.graph, spots.slice());
    spots.release();
    writer.put(game.areas.target);
}

bool isPlaceKept(ref const Game game, Place place) {
    final switch (place.kind) {
        case PlaceKind.area:
            return place.index < game.tables.areaKinds.length;
        case PlaceKind.mark:
            return place.index < game.marks.length;
    }
}

void readAreas(ref Game game, const(ubyte)[] bytes) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    Array!(MaybeIndex!uint) spotted;
    while (whole && taken < count) {
        AreaId area;
        Maybe!AreaId from;
        Time at;
        Readiness spot;
        whole = reader.take(area) && reader.take(at) && reader.take(from) && reader.take(spot) && area.id < game.tables.areaKinds.length;
        if (whole) {
            MaybeIndex!uint index;
            if (!isFound(game, area)) {
                index = MaybeIndex!uint.of(cast(uint) game.areas.found.length);
                game.areas.found.append(Discovery(area, at, from));
            }
            if (spot == Readiness.ready) {
                spotted.append(index);
            }
        }
        taken += 1;
    }
    Array!SavedPosition spots;
    Array!Face paths;
    whole = whole && readPositions(reader, cast(uint) spotted.length, spots, paths) && spots.length == spotted.length;
    size_t along = 0;
    foreach (index, saved; spots.slice()) {
        if (whole && spotted.ptr[index].exists) {
            uint slot = replayed(game.world.graph, paths.slice()[along .. along + saved.faces]);
            game.world.graph.reference(slot);
            game.areas.found.ptr[spotted.ptr[index].value].spot = Maybe!Position.of(Position(game.world.graph.idAt(slot), saved.local));
        }
        along += saved.faces;
    }
    spotted.release();
    spots.release();
    paths.release();
    Maybe!Place target;
    whole = whole && reader.take(target);
    if (whole && target.exists && isPlaceKept(game, target.value)) {
        game.areas.target = target;
    }
}

immutable System AREAS_SYSTEM = {step: &stepAreas};
immutable Section AREAS = Section(&writeAreas, &readAreas);

void writeCrossings(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.areas.crossings.length;
    writer.put(count);
    writer.putAll(game.areas.crossings.slice());
    uint marks = cast(uint) game.marks.length;
    writer.put(marks);
    foreach (ref mark; game.marks.slice()) {
        writer.put(mark.area);
    }
    uint found = cast(uint) game.areas.found.length;
    writer.put(found);
    foreach (ref discovery; game.areas.found.slice()) {
        writer.put(discovery.area);
        writer.put(discovery.within);
    }
}

void readCrossings(ref Game game, const(ubyte)[] bytes) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        Crossing read;
        whole = reader.take(read) && read.near.id < game.tables.areaKinds.length && read.far.id < game.tables.areaKinds.length;
        if (whole && !crossingIndex(game, read.near, read.far).exists) {
            game.areas.crossings.append(read);
        }
        taken += 1;
    }
    uint marks;
    whole = whole && reader.take(marks);
    taken = 0;
    while (whole && taken < marks) {
        Maybe!AreaId area;
        whole = reader.take(area);
        if (whole && taken < game.marks.length) {
            game.marks.ptr[taken].area = area;
        }
        taken += 1;
    }
    uint found;
    whole = whole && reader.take(found);
    taken = 0;
    while (whole && taken < found) {
        AreaId area;
        Maybe!AreaId within;
        whole = reader.take(area) && reader.take(within);
        if (whole && discoveryOf(game, area).exists) {
            game.areas.found.ptr[discoveryOf(game, area).value].within = within;
        }
        taken += 1;
    }
}

immutable Section CROSSINGS = Section(&writeCrossings, &readCrossings);
