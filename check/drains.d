module check.drains;

import base.array : Array;
import base.maybe : MaybeIndex;
import check.scenes : sinkholeNear;
import common.worldgen.api : Declare;
import common.worldgen.site : Site, SitePart;
import common.worldgen.world : Entered, World;
import plugins.carve.carve : edgeHash;
import plugins.caves.caves : Tube, tubeTo;
import plugins.caves.graph : Bed, Memo, Root, Vertex, downOf, isOverVoid, isSurface, jointOf, neighborOf, probeWell;
import plugins.caves.routes : Entry, Stops, clearestBranch, helixIn, intoCave, passageStop;
import plugins.caves.tables : DRAIN_SALT, Joint, TUBE_STOPS;
import plugins.caves.tiles : isStairDrain;
import plugins.turtle.turtle : Found, Turtle, WAYS, WAY_COUNT, Way, along, roll;
import plugins.turtle.vectors : Vec;
import plugins.worlds.plugin : worldsWorld;
import plugins.worlds.tuning : Worlds;

enum uint MOST_PASSAGES = 12;
enum size_t MOST_REACHED = 400;
enum int OVER_CHUTE = 2;
immutable int[6] PASSAGE_STOPS = [0, 5, 9, 13, 17, 21];

struct Reached {
    Vertex at;
    ulong hash;
    uint from;
    uint passages;
    Way by;
}

struct WayDown {
    Array!Reached reached;
    MaybeIndex!uint chute;

    void release() {
        reached.release();
    }
}

World drainWorld(const(Worlds)* worlds) {
    return World("drain", "Drain", &enterDrain, worlds);
}

void enterDrain(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(Worlds)* worlds = cast(const(Worlds)*) entered.state;
    worldsWorld(worlds).enter(declare, site, entered);
    Root root = Root(worlds.built.caves);
    Turtle start = Turtle(&declare.api, site);
    WayDown way;
    bool leadsToChute(ref const Entry entry) {
        way.release();
        way = wayDownFrom(entry, root);
        return way.chute.exists;
    }
    Entry entry = sinkholeNear!leadsToChute(start, root);
    if (entry.found == Found.none) {
        start.fail("no sinkhole near the start leads through its caves to a chute");
    } else {
        layWayDown(entry, way, root);
    }
    way.release();
}

bool isShaftless(ref const Vertex at, ref Bed bed) {
    uint index = 0;
    while (index < WAY_COUNT && !isShaft(at, WAYS[index], bed)) {
        index += 1;
    }
    return index == WAY_COUNT;
}

bool isShaft(ref const Vertex at, Way way, ref Bed bed) {
    Vertex to = neighborOf(at, way);
    Joint joint = jointOf(at, to, way, bed);
    return joint == Joint.climb || joint == Joint.entrance;
}

enum Floor : ubyte {
    whole,
    chute,
    stair,
}

Floor floorOf(ref const Vertex at, ref Bed bed) {
    ulong edge = edgeHash(at.frame, downOf(at));
    if (!isOverVoid(at) || !(roll(edge, DRAIN_SALT) < bed.tuning.drainOdds)) {
        return Floor.whole;
    } else if (isStairDrain(edge, bed)) {
        return Floor.stair;
    } else {
        return Floor.chute;
    }
}

bool isReached(const(Reached)[] reached, ulong hash) {
    size_t index = 0;
    while (index < reached.length && reached[index].hash != hash) {
        index += 1;
    }
    return index < reached.length;
}

WayDown wayDownFrom(ref const Entry entry, ref const Root root) {
    WayDown way;
    Reached bottom;
    bottom.at = neighborOf(entry.surface, entry.down);
    bottom.hash = bottom.at.frame.probeHash(SitePart.vertex);
    way.reached.append(bottom);
    Memo memo;
    Bed bed = Bed.ofSurface(&root, &memo);
    Tube shaft = tubeTo(entry.surface, bottom.at, entry.down, Joint.entrance, bed);
    Way first = clearestBranch(entry, bottom.at, helixIn(entry, shaft), bed);
    uint next = 0;
    while (!way.chute.exists && next < way.reached.length && way.reached.length < MOST_REACHED) {
        if (way.reached.ptr[next].passages < MOST_PASSAGES) {
            spread(way, next, first, root);
        }
        next += 1;
    }
    return way;
}

void spread(ref WayDown way, uint from, Way first, ref const Root root) {
    Memo memo;
    Bed bed = Bed.ofSurface(&root, &memo);
    Reached here = way.reached.ptr[from];
    foreach (by; WAYS) {
        if (!way.chute.exists && (from > 0 || by == first)) {
            Vertex to = neighborOf(here.at, by);
            ulong hash = to.frame.probeHash(SitePart.vertex);
            if (!isSurface(to) && !isReached(way.reached.slice(), hash) && jointOf(here.at, to, by, bed) == Joint.level && probeWell(to, bed).found == Found.none && isShaftless(to, bed)) {
                Floor floor = floorOf(to, bed);
                if (floor != Floor.stair) {
                    way.reached.append(Reached(to, hash, from, here.passages + 1, by));
                }
                if (floor == Floor.chute) {
                    way.chute = MaybeIndex!uint.of(cast(uint)(way.reached.length - 1));
                }
            }
        }
    }
}

void layWayDown(ref const Entry entry, ref const WayDown way, ref const Root root) {
    uint[MOST_PASSAGES] walked;
    uint count = way.reached.ptr[way.chute.value].passages;
    uint at = way.chute.value;
    foreach_reverse (index; 0 .. count) {
        walked[index] = at;
        at = way.reached.ptr[at].from;
    }
    Memo memo;
    Bed bed = Bed.ofSurface(&root, &memo);
    Tube shaft = tubeTo(entry.surface, way.reached.ptr[0].at, entry.down, Joint.entrance, bed);
    Stops stops;
    intoCave(stops, entry, shaft, way.reached.ptr[walked[0]].by, bed);
    addPassage(stops, way.reached.ptr[0].at, way.reached.ptr[walked[0]], TUBE_STOPS[], bed);
    foreach (reached; walked[1 .. count]) {
        const(Reached)* to = &way.reached.ptr[reached];
        const(int)[] cells = PASSAGE_STOPS[];
        if (reached == way.chute.value) {
            cells = PASSAGE_STOPS[0 .. $ - 1];
        }
        addPassage(stops, way.reached.ptr[to.from].at, *to, cells, bed);
    }
    const(Vertex)* over = &way.reached.ptr[way.chute.value].at;
    Turtle chute = along(over.frame, downOf(*over));
    stops.add(chute, 0, 0, -OVER_CHUTE);
    stops.add(chute, 0, 0, chute.edgeCells() - 1);
    stops.lay();
}

void addPassage(ref Stops stops, ref const Vertex from, ref const Reached to, const(int)[] cells, ref Bed bed) {
    Tube passage = tubeTo(from, to.at, to.by, Joint.level, bed);
    Turtle tube = along(from.frame, to.by);
    foreach (cell; cells) {
        Vec at = passageStop(passage, from.up, to.by, cell, from.frame.edgeCells());
        stops.add(tube, at.x, at.y, at.z);
    }
}
