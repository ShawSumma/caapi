module plugins.lenses.senses;

import core.stdc.math : fabsf;
import base.numbers : higherOf, lowerOf;
import base.units : Ratio;
import common.material : MaterialSet, isEmpty, joined, within;
import common.perception : Channel, DIALS, Perception, joinedWith;
import plugins.crafting.crafting : IdSet;
import plugins.journal.notes : Note, NoteKind;
import plugins.screens.ui : DialTurn;
import plugins.session.game : Game;

struct WayOfSeeing {
    string title;
    Perception seen;
}

void settleReveal(ref Game game) {
    MaterialSet before = game.reveal.revealed;
    game.reveal.update(game.perception, game.loaded.materials);
    foreach (index, ref family; game.loaded.materials.families.slice()) {
        bool was = !family.members.within(before).isEmpty;
        bool now = !family.members.within(game.reveal.revealed).isEmpty;
        if (now && !was) {
            Note made = {kind: NoteKind.revealed, family: cast(uint) index};
            game.post(made);
            game.noticeRevealing(cast(uint) index);
        } else if (was && !now) {
            Note made = {kind: NoteKind.faded, family: cast(uint) index};
            game.post(made);
        }
    }
    foreach (ref family; game.loaded.materials.families.slice()) {
        if (!family.members.within(game.reveal.revealed).isEmpty && family.members.within(game.reveal.touchable).isEmpty && !game.isBodyInside(family.members)) {
            game.reveal.touchable = game.reveal.touchable.joined(family.members);
        }
    }
}

Perception sensed(ref const Game game) {
    Perception felt;
    foreach (index, ref way; game.tables.waysOfSeeing.slice()) {
        if (game.seeing.has(cast(uint) index)) {
            felt = felt.joinedWith(way.seen);
        }
    }
    foreach (extension; game.linkage.extensions) {
        felt = extension.feel(game, felt);
    }
    foreach (channel, ref level; felt.level) {
        level = level + game.dialed[channel];
    }
    return felt;
}

void dial(ref Game game, Channel channel, DialTurn turned) {
    float step = DIALS[channel].step;
    final switch (turned) {
        case DialTurn.down:
            game.dialed[channel] = Ratio(higherOf(game.dialed[channel].value - step, DIALS[channel].least));
            break;
        case DialTurn.up:
            game.dialed[channel] = Ratio(lowerOf(game.dialed[channel].value + step, DIALS[channel].most));
            break;
    }
    if (fabsf(game.dialed[channel].value) < step / 2) {
        game.dialed[channel] = Ratio(0);
    }
    game.feelAgain();
}

void undial(ref Game game, Channel channel) {
    game.dialed[channel] = Ratio(0);
    game.feelAgain();
}

void undialAll(ref Game game) {
    game.dialed[] = Ratio(0);
    game.feelAgain();
}

void feelAgain(ref Game game) {
    game.perception = game.sensed();
    game.settleReveal();
    game.updateView();
}

void perceive(ref Game game, uint chosen) {
    game.seeing = IdSet.init;
    if (chosen != 0) {
        game.seeing.set(chosen);
    }
    game.feelAgain();
}

void toggleSense(ref Game game, uint chosen) {
    if (chosen == 0) {
        game.seeing = IdSet.init;
    } else {
        game.seeing.flip(chosen);
    }
    game.feelAgain();
}

bool isSeeing(ref const Game game, uint chosen) {
    if (chosen == 0) {
        return game.seeing == IdSet.init;
    } else {
        return game.seeing.has(chosen);
    }
}

void nextPreset(ref Game game) {
    uint count = cast(uint) game.tables.waysOfSeeing.length;
    uint last = count - 1;
    while (last > 0 && !game.seeing.has(last)) {
        last -= 1;
    }
    game.perceive((last + 1) % count);
}
