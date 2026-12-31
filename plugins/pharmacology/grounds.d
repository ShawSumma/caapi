module plugins.pharmacology.grounds;

import base.array : Array;
import base.flags : Flags;
import base.maybe : MaybeIndex;
import common.position : Position;
import plugins.air.air : dressAt;
import plugins.crafting.crafting : Insight;
import plugins.pharmacology.state : pharmacy;
import plugins.session.game : Game;

enum CompoundMark : ubyte {
    grown,
    oxidized,
    finished,
}

struct Decompression {
    float settlesSeconds = 60;
    float safeRatio = 1.6f;
    float harmRate = 0.05f;
}

struct MarkingGround {
    CompoundMark gives;
    uint dress;
}

struct Grounds {
    Decompression decompression;
    Array!MarkingGround markingGrounds;
    Array!Insight keyedInsights;

    void release() {
        markingGrounds.release();
        keyedInsights.release();
    }
}

Flags!CompoundMark marksGivenAt(ref const Game game, Position at) {
    Flags!CompoundMark given;
    MaybeIndex!uint dress = dressAt(game, at);
    foreach (ref ground; game.pharmacy.grounds.markingGrounds.slice()) {
        if (dress.exists && ground.dress == dress.value) {
            given.set(ground.gives);
        }
    }
    return given;
}

bool isWhole(Flags!CompoundMark marks) {
    return marks.has(CompoundMark.grown) && marks.has(CompoundMark.oxidized) && marks.has(CompoundMark.finished);
}
