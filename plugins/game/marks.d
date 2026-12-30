module plugins.game.marks;

import base.maybe : Maybe, MaybeIndex;
import base.units : Length;
import common.position : Position;
import plugins.game.areas : AreaId, Place, PlaceKind, spotLedTo;
import plugins.game.beacons : BeaconSighting, sightingOfPosition;
import plugins.game.game : Game;
import plugins.game.naming : Label, Naming;
import plugins.game.notes : Note, NoteKind;

enum Length MARK_REACH = Length(0.2f);
enum uint MOST_MARKS = 27;
enum uint START_MARK = 0;
enum string START_TITLE = "Where the world starts";

struct Mark {
    Position at;
    Label name;
    Maybe!AreaId area;
}

bool isStartMark(uint mark) {
    return mark == START_MARK;
}

Maybe!BeaconSighting route(ref const Game game) {
    Maybe!Position ledTo = spotLedTo(game);
    if (game.leading.exists) {
        ledTo = Maybe!Position.of(game.marks.ptr[game.leading.value].at);
    }
    if (!ledTo.exists) {
        return Maybe!BeaconSighting.init;
    } else {
        return Maybe!BeaconSighting.of(game.sightingOfPosition(ledTo.value));
    }
}

MaybeIndex!uint markWithin(ref const Game game, Length reach) {
    uint index = START_MARK + 1;
    while (index < game.marks.length && game.sightingOfPosition(game.marks.ptr[index].at).distance > reach) {
        index += 1;
    }
    if (index < game.marks.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

void removeMark(ref Game game, uint index) {
    assert(!isStartMark(index));
    game.world.graph.unreference(game.world.graph.slotOf(game.marks.ptr[index].at.node).value);
    foreach (later; index + 1 .. game.marks.length) {
        game.marks.ptr[later - 1] = game.marks.ptr[later];
    }
    game.marks.length -= 1;
    game.areas.forgetMark(index);
    if (game.leading == MaybeIndex!uint.of(index)) {
        game.leading = MaybeIndex!uint.init;
    } else if (game.leading.exists && game.leading.value > index) {
        game.leading = MaybeIndex!uint.of(game.leading.value - 1);
    }
    game.naming = Maybe!Naming.init;
    Note made = {kind: NoteKind.unmarked, amount: index};
    game.post(made);
}

void toggleMark(ref Game game) {
    MaybeIndex!uint near = game.markWithin(MARK_REACH);
    if (near.exists) {
        game.removeMark(near.value);
    } else if (game.marks.length < MOST_MARKS) {
        Note made = {kind: NoteKind.marked, amount: game.marks.length};
        game.keepMark(game.characterState.position, game.areas.current.leaf());
        game.post(made);
    } else {
        Note made = {kind: NoteKind.marksFull, amount: MOST_MARKS - 1};
        game.post(made);
    }
}

void keepMark(ref Game game, Position at, Maybe!AreaId area) {
    game.world.graph.reference(game.world.graph.slotOf(at.node).value);
    game.marks.append(Mark(at, Label.init, area));
}

void leadToNextMark(ref Game game) {
    uint next = 0;
    if (game.leading.exists) {
        next = game.leading.value + 1;
    }
    if (next < game.marks.length) {
        game.leadTo(MaybeIndex!uint.of(next));
    } else {
        game.leadTo(MaybeIndex!uint.init);
    }
}

void leadTo(ref Game game, MaybeIndex!uint mark) {
    game.leading = mark;
    game.areas.target = Maybe!Place.init;
    Note made = {kind: NoteKind.leading};
    if (mark.exists) {
        game.areas.target = Maybe!Place.of(Place(cast(ushort) mark.value, PlaceKind.mark));
        made.amount = mark.value;
        made.code = 1;
    }
    game.post(made);
}

void markStart(ref Game game, Position at) {
    if (game.marks.length == 0) {
        game.keepMark(at, Maybe!AreaId.init);
    } else {
        game.world.graph.reference(game.world.graph.slotOf(at.node).value);
        game.world.graph.unreference(game.world.graph.slotOf(game.marks.ptr[START_MARK].at.node).value);
        game.marks.ptr[START_MARK] = Mark(at);
    }
}
