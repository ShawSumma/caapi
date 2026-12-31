module plugins.cheats.destinations;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.stdio : printed;
import base.units : Length;
import client.sights : Arrival, Arrived, ensureSpot, searchArrivals, sightAt, sightCount, sightLeadingTo;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.gravity : ensureGravityKnown;
import common.worldgen.structure : SiteFrame, frameOf;
import common.worldgen.site : Spot;
import common.worldgen.tags : KindTag;
import plugins.controls.bindings : Rules;
import plugins.journal.guide : isBefore;
import plugins.journal.notes : NOTE_CAPACITY;
import plugins.map.areas : AreaId, AreaKind, Occurrence, areaPathAt, areaWithin;
import plugins.map.finding : arriveAtSight, firstArrivalOf, tellNotFound;
import plugins.map.marks : markStart;
import plugins.session.game : Game;

enum uint UNGROUPED = uint.max;
enum string UNGROUPED_TITLE = "More places";
enum int SEARCHED_STEP = 3;
immutable Band[3] SEARCHED_BANDS = [Band(0, 8, 729), Band(8, 56, 243), Band(56, 160, 9)];
immutable float[2][17] SEARCHED_SPOTS = [[0.5f, 0.5f], [2.5f, -2.5f], [6.5f, 6.5f], [-6.5f, -6.5f], [10.5f, -3.5f], [-3.5f, 10.5f], [-10.5f, 6.5f], [6.5f, -10.5f], [10.5f, 10.5f], [20.5f, 0.5f], [-20.5f, 0.5f], [0.5f, 20.5f], [0.5f, -20.5f], [14.5f, 14.5f], [-14.5f, -14.5f], [14.5f, -14.5f], [-14.5f, 14.5f]];

struct Band {
    int from;
    int past;
    uint columns;
}

struct Destination {
    const(char)[] title;
    const(char)[] groupTitle;
    uint group;
    uint sight;
    Maybe!AreaId searched;
}

bool isListedBefore(ref const Destination one, ref const Destination other) {
    if (one.group != other.group) {
        return one.group < other.group;
    } else {
        return isBefore(one.title, other.title);
    }
}

void keep(ref Array!Destination list, Destination made) {
    size_t at = list.length;
    list.append(made);
    while (at > 0 && isListedBefore(made, list.ptr[at - 1])) {
        list.ptr[at] = list.ptr[at - 1];
        at -= 1;
    }
    list.ptr[at] = made;
}

Maybe!AreaId groupedBy(const(AreaKind)[] kinds, AreaId area) {
    Maybe!AreaId at = Maybe!AreaId.of(area);
    while (at.exists && !kinds[at.value.id].listed.exists) {
        at = kinds.areaWithin(at.value);
    }
    return at;
}

MaybeIndex!uint sightAround(ref const Graph graph, const(AreaKind)[] kinds, AreaId area) {
    MaybeIndex!uint found;
    Maybe!AreaId at = Maybe!AreaId.of(area);
    while (at.exists && !found.exists) {
        const(AreaKind)* kind = &kinds[at.value.id];
        found = sightLeadingTo(graph, kind.sight);
        if (!found.exists) {
            found = sightLeadingTo(graph, kind.near);
        }
        at = kinds.areaWithin(at.value);
    }
    return found;
}

bool isAreaReachedBy(const(AreaKind)[] kinds, KindTag sight) {
    size_t index = 0;
    while (index < kinds.length && !(sight.exists && kinds[index].sight == sight)) {
        index += 1;
    }
    return index < kinds.length;
}

void listDestinations(ref const Graph graph, const(AreaKind)[] kinds, ref Array!Destination list) {
    foreach (index, ref kind; kinds) {
        AreaId area = AreaId(cast(ushort) index);
        Maybe!AreaId grouped = kinds.groupedBy(area);
        MaybeIndex!uint sight = sightAround(graph, kinds, area);
        if (kind.occurs == Occurrence.anywhere && grouped.exists && sight.exists) {
            Destination made = Destination(kind.title, kinds[grouped.value.id].listed.value.title, kinds[grouped.value.id].listed.value.id, sight.value);
            if (sightAt(graph, sight.value).leads != kind.sight) {
                made.searched = Maybe!AreaId.of(area);
            }
            list.keep(made);
        }
    }
    foreach (index; 0 .. sightCount(graph)) {
        if (!isAreaReachedBy(kinds, sightAt(graph, index).leads)) {
            list.keep(Destination(sightAt(graph, index).title, UNGROUPED_TITLE, UNGROUPED, index));
        }
    }
}

MaybeIndex!uint destinationTitled(ref const Game game, const(char)[] title) {
    Array!Destination list;
    listDestinations(game.world.graph, game.tables.areaKinds.slice(), list);
    uint index = 0;
    while (index < list.length && list.ptr[index].title != title) {
        index += 1;
    }
    MaybeIndex!uint found = MaybeIndex!uint.within(index, list.length);
    list.release();
    return found;
}

bool isStandingIn(ref Game game, Position at, AreaId area) {
    game.world.graph.ensureGravityKnown(at);
    if (areaPathAt(game, at).leaf() != Maybe!AreaId.of(area)) {
        return false;
    } else {
        game.placeAt(at, Length(0));
        game.generateWithin(at, game.bodyReach());
        return !game.isBodyInside(game.character.solid);
    }
}

bool arriveInArea(ref Game game, uint sight, AreaId area) {
    Position before = game.characterState.position;
    bool found = false;
    game.world.joinAhead();
    size_t spot = 0;
    size_t band = 0;
    bool isInColumn(Arrived arrived) {
        SiteFrame column = frameOf(arrived.column);
        int step = 2 * SEARCHED_BANDS[band].from;
        while (step < 2 * SEARCHED_BANDS[band].past && !found) {
            int off = (step + 1) / 2 * SEARCHED_STEP;
            if (step % 2 == 0) {
                off = -off;
            }
            found = isStandingIn(game, ensureSpot(game.world.graph, column, Spot(SEARCHED_SPOTS[spot][0], SEARCHED_SPOTS[spot][1], arrived.height + off + spot % SEARCHED_STEP)), area);
            step += 1;
        }
        return found;
    }
    while (spot < SEARCHED_SPOTS.length && !found) {
        searchArrivals!isInColumn(game.world.graph, sight, firstArrivalOf(game, sight), SEARCHED_BANDS[band].columns);
        band += 1;
        if (band == SEARCHED_BANDS.length) {
            band = 0;
            spot += 1;
        }
    }
    const(char)[] title = game.tables.areaKinds.ptr[area.id].title;
    if (found) {
        char[NOTE_CAPACITY] buffer;
        game.mode = MovementMode.fly;
        game.write(0, printed(buffer[], "%.*s.", cast(int) title.length, title.ptr));
    } else {
        game.placeAt(before, Length(0));
        tellNotFound(game, title);
    }
    return found;
}

bool arriveAtDestination(ref Game game, uint index) {
    Array!Destination list;
    listDestinations(game.world.graph, game.tables.areaKinds.slice(), list);
    Maybe!Destination to;
    if (index < list.length) {
        to = Maybe!Destination.of(list.ptr[index]);
    }
    list.release();
    if (!to.exists) {
        return false;
    } else if (to.value.searched.exists) {
        return arriveInArea(game, to.value.sight, to.value.searched.value);
    } else {
        return arriveAtSight(game, to.value.sight, firstArrivalOf(game, to.value.sight));
    }
}

bool goToDestination(ref Game game, uint index) {
    return game.rules == Rules.creative && arriveAtDestination(game, index);
}

bool startAtDestination(ref Game game, uint index) {
    bool arrived = arriveAtDestination(game, index);
    if (arrived) {
        game.mode = MovementMode.walk;
        game.markStart(game.characterState.position);
    }
    return arrived;
}
