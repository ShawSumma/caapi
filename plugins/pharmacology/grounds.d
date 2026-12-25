module plugins.pharmacology.grounds;

import base.array : Array;
import base.maybe : MaybeIndex;
import common.content.graph : ContentGraph;
import common.position : Position;
import common.worldgen.palette : Palette, dressNamed;
import contract.content : ContentRef, Holder;
import contract.flags : Flags;
import plugins.crafting.crafting : Insight;
import plugins.game.air : dressAt;
import plugins.game.game : Game;
import plugins.pharmacology.state : pharmacy;

enum string DECOMPRESSION = "pharmacology:decompression";
enum string GROUND_DRESS_KIND = "ground-dress";
enum string INSIGHT_KIND = "insight";

enum CompoundMark : ubyte {
    grown,
    oxidized,
    finished,
}

struct Decompression {
    float settlesSeconds = 1;
    float safeRatio = 1;
    float harmRate = 0;
}

struct MarkingGround {
    Flags!CompoundMark gives;
    ubyte dress;
}

struct Grounds {
    Decompression decompression;
    Array!MarkingGround markingGrounds;
    Array!Insight keyedInsights;
}

void buildGrounds(ref ContentGraph graph, ref const Palette palette, ref Grounds grounds) {
    ContentRef rule = ContentRef(graph.nodeNamed(DECOMPRESSION).value, Holder.node);
    grounds.decompression = Decompression(cast(float) graph.number(rule, "settles-seconds"), cast(float) graph.number(rule, "safe-ratio"), cast(float) graph.number(rule, "harm-rate"));
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        ContentRef at = ContentRef(node, Holder.node);
        if (graph.isKind(node, GROUND_DRESS_KIND)) {
            MarkingGround made = MarkingGround(Flags!CompoundMark.init, palette.dressNamed(graph.nameOf(node)).value);
            if (graph.number(at, "ripens-key") != 0) {
                made.gives.set(CompoundMark.grown);
            }
            if (graph.number(at, "oxidising") != 0) {
                made.gives.set(CompoundMark.oxidized);
            }
            grounds.markingGrounds.append(made);
        } else if (graph.isKind(node, INSIGHT_KIND) && graph.number(at, "keyed") != 0) {
            grounds.keyedInsights.append(Insight(cast(ubyte) graph.ordinalOf(node)));
        }
    }
}

Flags!CompoundMark marksGivenAt(ref const Game game, Position at) {
    const(MarkingGround)[] markingGrounds = game.pharmacy.grounds.markingGrounds.slice();
    MaybeIndex!ubyte dress = dressAt(game, at);
    size_t index = 0;
    while (index < markingGrounds.length && !(dress.exists && markingGrounds[index].dress == dress.value)) {
        index += 1;
    }
    if (index < markingGrounds.length) {
        return markingGrounds[index].gives;
    } else {
        return Flags!CompoundMark.init;
    }
}

bool isWhole(Flags!CompoundMark marks) {
    return marks.has(CompoundMark.grown) && marks.has(CompoundMark.oxidized) && marks.has(CompoundMark.finished);
}
