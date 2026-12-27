module plugins.game.areas;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.stdio : printed;
import base.units : Time;
import client.rooms : Rooms, RoomsHere;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY, targetOf;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.blueprint : Under;
import common.worldgen.gravity : isGravityKnown, nearestGround, underAt;
import contract.content : ContentRef, Holder;
import contract.tags : KindTag, RoomTag, tagNamed;
import geometry.lorentz : Point;
import plugins.game.game : Game, System;
import plugins.game.marks : START_MARK;
import plugins.game.save : Reader, Remap, Section, Writer, putName, takeName;

enum string AREA_KIND = "area";
enum string AREAS_SECTION = "game:areas";
enum string CROSSINGS_SECTION = "game:crossings";
enum uint MOST_AREA_DEPTH = 8;
enum Time AREA_SETTLE = Time(1);
enum Time AREA_QUIET = Time(10);
enum Time AREA_TOAST = Time(4);

struct AreaId {
    ushort id;
}

struct AreaKind {
    const(char)[] name;
    const(char)[] title;
    KindTag ground;
    const(char)[] under;
    Maybe!AreaId within;
    RoomTag room;
    const(char)[] near;
    MaybeIndex!uint group;
    const(char)[] groupTitle;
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

void buildAreas(ref ContentGraph graph, ref Array!AreaKind areaKinds) {
    Array!uint nodes;
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, AREA_KIND)) {
            ContentRef at = ContentRef(node, Holder.node);
            KindTag ground;
            if (graph.textAt(at, "ground").length > 0) {
                ground = KindTag.of(tagNamed(graph.textAt(at, "ground")));
            }
            AreaKind kind = AreaKind(graph.nameOf(node), graph.textAt(at, "title"), ground, graph.textAt(at, "under"), Maybe!AreaId.init, RoomTag.of(tagNamed(graph.nameOf(node))), graph.textAt(at, "near"), targetOf(graph, node, "listed"));
            if (kind.group.exists) {
                kind.groupTitle = graph.textAt(ContentRef(kind.group.value, Holder.node), "title");
            }
            if (graph.number(at, "scene") != 0) {
                kind.occurs = Occurrence.scene;
            }
            areaKinds.append(kind);
            nodes.append(node);
        }
    }
    foreach (index, node; nodes.slice()) {
        MaybeIndex!uint within = targetOf(graph, node, "within");
        if (within.exists) {
            areaKinds.ptr[index].within = areaOfNode(nodes.slice(), within.value);
        }
    }
    foreach (index, node; nodes.slice()) {
        if (areaKinds.slice().depthOf(AreaId(cast(ushort) index)) > MOST_AREA_DEPTH) {
            char[PROBLEM_CAPACITY] buffer;
            const(char)[] name = graph.nameOf(node);
            graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the area '%.*s' lies within more than %u areas, or within itself", cast(int) name.length, name.ptr, MOST_AREA_DEPTH));
            areaKinds.ptr[index].within = Maybe!AreaId.init;
        }
    }
    nodes.release();
}

Maybe!AreaId areaAt(size_t index, size_t count) {
    if (index < count) {
        return Maybe!AreaId.of(AreaId(cast(ushort) index));
    } else {
        return Maybe!AreaId.init;
    }
}

Maybe!AreaId areaOfNode(const(uint)[] nodes, uint node) {
    size_t index = 0;
    while (index < nodes.length && nodes[index] != node) {
        index += 1;
    }
    return areaAt(index, nodes.length);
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
    return kind.ground.exists && kind.ground == ground && kind.under.length == 0 && !kind.within.exists;
}

bool isLayerArea(ref const AreaKind kind, const(char)[] look, KindTag ground) {
    return kind.under.length > 0 && kind.under == look && kind.ground == ground;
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

Maybe!AreaId areaUnder(const(AreaKind)[] kinds, const(char)[] look, KindTag ground) {
    bool ownLayer(ref const AreaKind kind) {
        return isLayerArea(kind, look, ground);
    }
    bool anyLayer(ref const AreaKind kind) {
        return isLayerArea(kind, look, KindTag.init);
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

Maybe!AreaId areaNamed(const(AreaKind)[] kinds, const(char)[] name) {
    bool matches(ref const AreaKind kind) {
        return kind.name == name;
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
                Maybe!AreaId layer = kinds.areaUnder(under.look.name, ground);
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
            game.areas.found.append(Discovery(area, game.time, was, outer));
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
        return journeyStart(game);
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
    game.areas.target = Maybe!Place.init;
    if (game.leading.exists) {
        game.areas.target = Maybe!Place.of(Place(cast(ushort) game.leading.value, PlaceKind.mark));
    }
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
    const(AreaKind)[] areaKinds = game.tables.areaKinds.slice();
    uint count = cast(uint) game.areas.found.length;
    writer.put(count);
    foreach (ref found; game.areas.found.slice()) {
        writer.putName(areaKinds[found.area.id].name);
        writer.put(found.at);
        const(char)[] from = "";
        if (found.from.exists) {
            from = areaKinds[found.from.value.id].name;
        }
        writer.putName(from);
    }
}

void readAreas(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    const(AreaKind)[] kinds = game.tables.areaKinds.slice();
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        const(char)[] name;
        const(char)[] from;
        Time at;
        whole = reader.takeName(name) && reader.take(at) && reader.takeName(from);
        if (whole) {
            Maybe!AreaId area = kinds.areaNamed(name);
            if (area.exists && !isFound(game, area.value)) {
                game.areas.found.append(Discovery(area.value, at, kinds.areaNamed(from)));
            }
        }
        taken += 1;
    }
}

immutable System AREAS_SYSTEM = {step: &stepAreas};
immutable Section AREAS = Section(AREAS_SECTION, &writeAreas, &readAreas);

const(char)[] nameOfArea(const(AreaKind)[] kinds, Maybe!AreaId area) {
    if (area.exists) {
        return kinds[area.value.id].name;
    } else {
        return "";
    }
}

void writeCrossings(ref const Game game, ref Writer writer) {
    const(AreaKind)[] kinds = game.tables.areaKinds.slice();
    uint count = cast(uint) game.areas.crossings.length;
    writer.put(count);
    foreach (ref crossing; game.areas.crossings.slice()) {
        writer.putName(kinds[crossing.near.id].name);
        writer.putName(kinds[crossing.far.id].name);
        writer.put(crossing.count);
        writer.put(crossing.last);
    }
    uint marks = cast(uint) game.marks.length;
    writer.put(marks);
    foreach (ref mark; game.marks.slice()) {
        writer.putName(kinds.nameOfArea(mark.area));
    }
    uint found = cast(uint) game.areas.found.length;
    writer.put(found);
    foreach (ref discovery; game.areas.found.slice()) {
        writer.putName(kinds[discovery.area.id].name);
        writer.putName(kinds.nameOfArea(discovery.within));
    }
}

void readCrossings(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    const(AreaKind)[] kinds = game.tables.areaKinds.slice();
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        const(char)[] near;
        const(char)[] far;
        Crossing read;
        whole = reader.takeName(near) && reader.takeName(far) && reader.take(read.count) && reader.take(read.last);
        Maybe!AreaId one = kinds.areaNamed(near);
        Maybe!AreaId other = kinds.areaNamed(far);
        if (whole && one.exists && other.exists && one != other && !crossingIndex(game, one.value, other.value).exists) {
            Crossing kept = crossingOf(one.value, other.value);
            kept.count = read.count;
            kept.last = read.last;
            game.areas.crossings.append(kept);
        }
        taken += 1;
    }
    uint marks;
    whole = whole && reader.take(marks);
    taken = 0;
    while (whole && taken < marks) {
        const(char)[] name;
        whole = reader.takeName(name);
        if (whole && taken < game.marks.length) {
            game.marks.ptr[taken].area = kinds.areaNamed(name);
        }
        taken += 1;
    }
    uint found;
    whole = whole && reader.take(found);
    taken = 0;
    while (whole && taken < found) {
        const(char)[] name;
        const(char)[] within;
        whole = reader.takeName(name) && reader.takeName(within);
        Maybe!AreaId area = kinds.areaNamed(name);
        if (whole && area.exists && discoveryOf(game, area.value).exists) {
            game.areas.found.ptr[discoveryOf(game, area.value).value].within = kinds.areaNamed(within);
        }
        taken += 1;
    }
}

immutable Section CROSSINGS = Section(CROSSINGS_SECTION, &writeCrossings, &readCrossings);
