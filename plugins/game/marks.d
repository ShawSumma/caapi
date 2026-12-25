module plugins.game.marks;

import base.maybe : Maybe, MaybeIndex;
import base.units : Length;
import common.position : Position;
import plugins.game.areas : AreaId;
import plugins.game.beacons : BeaconSighting, sightingOfPosition;
import plugins.game.game : Game;
import plugins.game.naming : Label, Naming;
import plugins.game.notes : Note, NoteKind;

enum Length MARK_REACH = Length(0.2f);
enum uint MOST_MARKS = 27;

struct Mark {
    Position at;
    Label name;
    Maybe!AreaId area;
}

Maybe!Position goalPosition(ref const Game game, uint index) {
    if (index == 0) {
        return game.home;
    } else {
        return Maybe!Position.of(game.marks.ptr[index - 1].at);
    }
}

Maybe!Position ledTo(ref const Game game) {
    if (game.led.exists) {
        return game.goalPosition(game.led.value);
    } else {
        return Maybe!Position.init;
    }
}

Maybe!BeaconSighting route(ref const Game game) {
    Maybe!Position target = game.ledTo();
    if (!target.exists) {
        return Maybe!BeaconSighting.init;
    } else {
        return Maybe!BeaconSighting.of(game.sightingOfPosition(target.value));
    }
}

MaybeIndex!uint markWithin(ref const Game game, Length reach) {
    uint index = 0;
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
    game.world.graph.unreference(game.world.graph.slotOf(game.marks.ptr[index].at.node).value);
    foreach (later; index + 1 .. game.marks.length) {
        game.marks.ptr[later - 1] = game.marks.ptr[later];
    }
    game.marks.length -= 1;
    game.areas.forgetMark(index);
    if (game.led == MaybeIndex!uint.of(index + 1)) {
        game.led = MaybeIndex!uint.init;
    } else if (game.led.exists && game.led.value > index + 1) {
        game.led = MaybeIndex!uint.of(game.led.value - 1);
    }
    game.naming = Maybe!Naming.init;
    Note made = {kind: NoteKind.unmarked, amount: index + 1};
    game.post(made);
}

void toggleMark(ref Game game) {
    MaybeIndex!uint near = game.markWithin(MARK_REACH);
    if (near.exists) {
        game.removeMark(near.value);
    } else if (game.marks.length < MOST_MARKS) {
        game.keepMark(game.characterState.position, game.areas.current.leaf());
        Note made = {kind: NoteKind.marked, amount: game.marks.length};
        game.post(made);
    } else {
        Note made = {kind: NoteKind.marksFull, amount: MOST_MARKS};
        game.post(made);
    }
}

void keepMark(ref Game game, Position at, Maybe!AreaId area) {
    game.world.graph.reference(game.world.graph.slotOf(at.node).value);
    game.marks.append(Mark(at, Label.init, area));
}

void leadToNextMark(ref Game game) {
    if (!game.led.exists) {
        game.leadTo(MaybeIndex!uint.of(0));
    } else if (game.led.value < game.marks.length) {
        game.leadTo(MaybeIndex!uint.of(game.led.value + 1));
    } else {
        game.leadTo(MaybeIndex!uint.init);
    }
}

void leadTo(ref Game game, MaybeIndex!uint goal) {
    game.led = goal;
    Note made = {kind: NoteKind.leading};
    if (goal.exists) {
        made.amount = goal.value;
        made.code = 1;
    }
    game.post(made);
}

void keepHome(ref Game game, Position at) {
    if (game.home.exists) {
        game.world.graph.unreference(game.world.graph.slotOf(game.home.value.node).value);
    }
    game.world.graph.reference(game.world.graph.slotOf(at.node).value);
    game.home = Maybe!Position.of(at);
}
