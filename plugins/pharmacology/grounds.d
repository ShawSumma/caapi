module plugins.pharmacology.grounds;

import base.array : Array;
import base.maybe : MaybeIndex;
import common.content.graph : ContentGraph;
import common.position : Position;
import common.worldgen.palette : dressNamed;
import plugins.api.content : ContentRef, Holder;
import plugins.api.flags : Flags;
import plugins.crafting.crafting : Insight;
import plugins.game.air : dressAt;
import plugins.game.game : Game;

enum string DECOMPRESSION = "pharmacology:decompression";
enum string GROUND_DRESS_KIND = "ground-dress";
enum string INSIGHT_KIND = "insight";

enum Mark : ubyte {
    grown,
    oxidised,
    finished,
}

struct Decompression {
    float settlesSeconds = 1;
    float safeRatio = 1;
    float harmRate = 0;
}

struct MarkingGround {
    Flags!Mark gives;
    ubyte dress;
}

__gshared Decompression decompression;
__gshared Array!MarkingGround markingGrounds;
__gshared Array!Insight keyedInsights;

void buildGrounds(ref ContentGraph graph) {
    ContentRef rule = ContentRef(graph.nodeNamed(DECOMPRESSION).value, Holder.node);
    decompression = Decompression(cast(float) graph.number(rule, "settles-seconds"), cast(float) graph.number(rule, "safe-ratio"), cast(float) graph.number(rule, "harm-rate"));
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        ContentRef at = ContentRef(node, Holder.node);
        if (graph.isKind(node, GROUND_DRESS_KIND)) {
            MarkingGround made = MarkingGround(Flags!Mark.init, dressNamed(graph.nameOf(node)).value);
            if (graph.number(at, "ripens-key") != 0) {
                made.gives.set(Mark.grown);
            }
            if (graph.number(at, "oxidising") != 0) {
                made.gives.set(Mark.oxidised);
            }
            markingGrounds.append(made);
        } else if (graph.isKind(node, INSIGHT_KIND) && graph.number(at, "keyed") != 0) {
            keyedInsights.append(Insight(cast(ubyte) graph.ordinalOf(node)));
        }
    }
}

Flags!Mark marksGivenAt(ref const Game game, Position at) {
    MaybeIndex!ubyte dress = dressAt(game, at);
    size_t index = 0;
    while (index < markingGrounds.length && !(dress.exists && markingGrounds.ptr[index].dress == dress.value)) {
        index += 1;
    }
    if (index < markingGrounds.length) {
        return markingGrounds.ptr[index].gives;
    } else {
        return Flags!Mark.init;
    }
}

bool isWhole(Flags!Mark marks) {
    return marks.has(Mark.grown) && marks.has(Mark.oxidised) && marks.has(Mark.finished);
}
