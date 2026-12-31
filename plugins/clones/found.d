module plugins.clones.found;

import base.array : Array;
import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf;
import base.splitmix : SplitMix;
import base.stdio : printed;
import base.units : Angle, Ratio, Time;
import client.camera : Camera;
import base.flags : Flags;
import common.material : Material;
import plugins.clones.clones : CloneFrame, LEAST_LOOP_SECONDS, Tape, TapeOrigin, writtenSpool;
import plugins.controls.keys : Key;
import plugins.crafting.inventory : Stack;
import plugins.crafting.items : placedBlock;
import plugins.journal.notes : NOTE_CAPACITY;
import plugins.mining.around : BlockSpot;
import plugins.session.game : Game;

enum Time FOUND_STEP = Time(1.0f / 60);
enum uint FOUND_CORNER_SHIFT = 32;
enum ulong FOUND_TAPE_SALT = 0x54_4150_45;

struct FoundTape {
    const(char)[] title;
    float weight = 0;
    uint copies;
    float walks = 0;
    uint jumps;
    float share = 1;
}

float sharesTogether(const(FoundTape)[] foundTapes) {
    float total = 0;
    foreach (ref found; foundTapes) {
        total += found.share;
    }
    return total;
}

MaybeIndex!uint foundAt(const(FoundTape)[] foundTapes, BlockSpot at) {
    ulong place = (cast(ulong) at.chunk.corner << FOUND_CORNER_SHIFT) | at.cell;
    float left = SplitMix(at.chunk.node.spice() ^ FOUND_TAPE_SALT ^ ((place + 1) * FIBONACCI_MULTIPLIER)).roll() * foundTapes.sharesTogether();
    uint index = 0;
    while (index < foundTapes.length && !(left < foundTapes[index].share)) {
        left -= foundTapes[index].share;
        index += 1;
    }
    if (index < foundTapes.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

bool isJumpFrame(ref const FoundTape found, uint frame, uint frames) {
    uint jump = 1;
    while (jump <= found.jumps && frame != jump * frames / (found.jumps + 1)) {
        jump += 1;
    }
    return jump <= found.jumps;
}

Tape tapeOf(ref const Game game, ref const FoundTape found) {
    Tape made;
    made.startCamera = Camera.make(game.character.eyeOffset);
    made.body = game.character;
    made.origin = TapeOrigin.found;
    if (found.weight > 0) {
        made.weight = Maybe!Ratio.of(Ratio(found.weight));
    }
    uint frames = higherOf(cast(uint)(found.walks / FOUND_STEP.value), 1u);
    foreach (frame; 0 .. frames) {
        Flags!Key held;
        held.set(Key.forward);
        if (isJumpFrame(found, frame, frames)) {
            held.set(Key.jump);
        }
        made.frames.append(CloneFrame(FOUND_STEP, Angle(0), Angle(0), held));
    }
    foreach (_; 0 .. found.copies) {
        Tape worn = made.worn(game.character);
        made.release();
        made = worn;
    }
    if (made.frames.length > 0) {
        made.retime(higherOf(made.wholeSeconds(), LEAST_LOOP_SECONDS));
    }
    return made;
}

bool isFoundSpool(ref const Game game, BlockSpot at, Material broken) {
    return broken == placedBlock(game.tables.roles.spoolItem) && game.placingOf.find(at) is null && game.tables.foundTapes.slice().foundAt(at).exists;
}

Stack foundSpool(ref Game game, BlockSpot at) {
    char[NOTE_CAPACITY] buffer;
    const(FoundTape)[] foundTapes = game.tables.foundTapes.slice();
    const(FoundTape)* found = &foundTapes[foundTapes.foundAt(at).value];
    game.tapes.append(tapeOf(game, *found));
    game.write(0, printed(buffer[], "You found this: %.*s.", cast(int) found.title.length, found.title.ptr));
    return game.writtenSpool(cast(uint) game.tapes.length - 1);
}
