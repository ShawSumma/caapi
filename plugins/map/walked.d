module plugins.map.walked;

import base.array : Array;
import base.hashmap : HashMap;
import base.maybe : Maybe, MaybeIndex;
import base.units : Length, Time;
import common.graph : NodeId;
import common.position : Position;
import geometry.honeycomb : Face;
import geometry.lorentz : Point;
import plugins.map.areas : Place, spotLedTo;
import plugins.map.beacons : BeaconSighting, sightingOfPosition;
import plugins.session.game : Game, System;
import plugins.session.save : Reader, SavedPosition, Section, Writer, putPositions, readPositions, replayed;

enum float CRUMB_APART = 0.2f;
enum uint UNREACHED = uint.max;

struct Crumb {
    Position at;
    MaybeIndex!uint beside;
    MaybeIndex!uint link;
}

struct Link {
    uint to;
    MaybeIndex!uint next;
}

struct Pair {
    uint one;
    uint other;
}

struct Walked {
    Array!Crumb crumbs;
    Array!Link links;
    HashMap!(NodeId, uint) first;
    MaybeIndex!uint last;
    Array!uint way;
    Array!uint before;
    Array!uint queue;
    Maybe!Place shown;
    MaybeIndex!uint shownFrom;

    void clear() {
        crumbs.clear();
        links.clear();
        first.clear();
        way.clear();
        last = MaybeIndex!uint.init;
        shown = Maybe!Place.init;
        shownFrom = MaybeIndex!uint.init;
    }

    bool isLinked(uint one, uint other) const {
        MaybeIndex!uint link = crumbs.ptr[one].link;
        while (link.exists && links.ptr[link.value].to != other) {
            link = links.ptr[link.value].next;
        }
        return link.exists;
    }

    void linkTo(uint one, uint other) {
        links.append(Link(other, crumbs.ptr[one].link));
        crumbs.ptr[one].link = MaybeIndex!uint.of(cast(uint) links.length - 1);
    }

    void join(uint one, uint other) {
        if (one != other && !isLinked(one, other)) {
            linkTo(one, other);
            linkTo(other, one);
        }
    }

    MaybeIndex!uint crumbNear(Position at, float reach) const {
        const(uint)* found = first.find(at.node);
        MaybeIndex!uint crumb;
        if (found !is null) {
            crumb = MaybeIndex!uint.of(*found);
        }
        MaybeIndex!uint nearest;
        float least = reach;
        while (crumb.exists) {
            float apart = apartIn(crumbs.ptr[crumb.value].at, at);
            if (apart < least) {
                least = apart;
                nearest = crumb;
            }
            crumb = crumbs.ptr[crumb.value].beside;
        }
        return nearest;
    }

    void findWay(uint from, uint to) {
        way.clear();
        queue.clear();
        before.resize(crumbs.length);
        before.slice()[] = UNREACHED;
        before.ptr[to] = to;
        queue.append(to);
        size_t next = 0;
        while (next < queue.length && before.ptr[from] == UNREACHED) {
            uint at = queue.ptr[next];
            next += 1;
            MaybeIndex!uint link = crumbs.ptr[at].link;
            while (link.exists) {
                uint beyond = links.ptr[link.value].to;
                if (before.ptr[beyond] == UNREACHED) {
                    before.ptr[beyond] = at;
                    queue.append(beyond);
                }
                link = links.ptr[link.value].next;
            }
        }
        if (before.ptr[from] != UNREACHED) {
            uint at = from;
            way.append(at);
            while (at != to) {
                at = before.ptr[at];
                way.append(at);
            }
        }
    }

    void release() {
        crumbs.release();
        links.release();
        first.release();
        way.release();
        before.release();
        queue.release();
    }
}

float apartIn(Position one, Position other) {
    return (one.local.inverse() * other.local * Point!float.origin()).distanceFromOrigin();
}

uint keepCrumb(ref Game game, Position at) {
    Walked* walked = &game.walked;
    uint made = cast(uint) walked.crumbs.length;
    const(uint)* found = walked.first.find(at.node);
    Crumb crumb = Crumb(at);
    if (found !is null) {
        crumb.beside = MaybeIndex!uint.of(*found);
    } else {
        game.world.graph.reference(game.world.graph.slotOf(at.node).value);
    }
    walked.first.insert(at.node, made);
    walked.crumbs.append(crumb);
    return made;
}

void stepWalked(ref Game game, Time) {
    Walked* walked = &game.walked;
    Position here = game.characterState.position;
    MaybeIndex!uint near = walked.crumbNear(here, CRUMB_APART);
    uint now = 0;
    if (near.exists) {
        now = near.value;
    } else {
        now = keepCrumb(game, here);
    }
    if (walked.last.exists) {
        walked.join(walked.last.value, now);
    }
    walked.last = MaybeIndex!uint.of(now);
    settleWay(game);
}

void settleWay(ref Game game) {
    Walked* walked = &game.walked;
    if (walked.shown != game.areas.target || walked.shownFrom != walked.last) {
        walked.shown = game.areas.target;
        walked.shownFrom = walked.last;
        walked.way.clear();
        Maybe!Position goal = spotLedTo(game);
        if (goal.exists && walked.last.exists) {
            MaybeIndex!uint end = walked.crumbNear(goal.value, float.infinity);
            if (end.exists) {
                walked.findWay(walked.last.value, end.value);
            }
        }
    }
}

bool isWalkedWay(ref const Game game) {
    return game.walked.way.length > 0;
}

const(uint)[] wayAhead(ref const Game game) {
    const(uint)[] way = game.walked.way.slice();
    if (way.length > 1) {
        return way[1 .. $];
    } else {
        return way[0 .. 0];
    }
}

Maybe!BeaconSighting route(ref const Game game) {
    Maybe!Position goal = spotLedTo(game);
    if (!goal.exists) {
        return Maybe!BeaconSighting.init;
    } else {
        const(uint)[] ahead = wayAhead(game);
        if (ahead.length == 0) {
            return Maybe!BeaconSighting.of(game.sightingOfPosition(goal.value));
        } else {
            BeaconSighting next = game.sightingOfPosition(game.walked.crumbs.ptr[ahead[0]].at);
            next.distance = next.distance + Length(CRUMB_APART) * cast(float) ahead.length;
            return Maybe!BeaconSighting.of(next);
        }
    }
}

immutable System WALKED_SYSTEM = {step: &stepWalked};

void writeWalked(ref const Game game, ref Writer writer) {
    Array!Position places;
    foreach (ref crumb; game.walked.crumbs.slice()) {
        places.append(crumb.at);
    }
    writer.putPositions(game.world.graph, places.slice());
    places.release();
    uint count = cast(uint) game.walked.links.length / 2;
    writer.put(count);
    foreach (index, ref crumb; game.walked.crumbs.slice()) {
        MaybeIndex!uint link = crumb.link;
        while (link.exists) {
            Pair pair = Pair(cast(uint) index,game.walked.links.ptr[link.value].to);
            if (pair.one < pair.other) {
                writer.put(pair);
            }
            link = game.walked.links.ptr[link.value].next;
        }
    }
}

void readWalked(ref Game game, const(ubyte)[] bytes) {
    Reader reader = Reader(bytes);
    Array!SavedPosition places;
    Array!Face paths;
    game.walked.clear();
    bool whole = readPositions(reader, uint.max, places, paths);
    size_t along = 0;
    if (whole) {
        foreach (saved; places.slice()) {
            uint slot = replayed(game.world.graph, paths.slice()[along .. along + saved.faces]);
            keepCrumb(game, Position(game.world.graph.idAt(slot), saved.local));
            along += saved.faces;
        }
    }
    uint count;
    whole = whole && reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        Pair pair;
        whole = reader.take(pair) && pair.one < game.walked.crumbs.length && pair.other < game.walked.crumbs.length;
        if (whole) {
            game.walked.join(pair.one, pair.other);
        }
        taken += 1;
    }
    places.release();
    paths.release();
}

immutable Section WALKED = Section(&writeWalked, &readWalked);
