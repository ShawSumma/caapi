module common.look;

import base.maybe : Maybe, MaybeIndex;
import common.color : srgbToLinear;
import common.content.graph : ContentGraph;
import contract.content : ContentRef, Holder;

enum string LOOK_KIND = "look";
immutable string[3] GLOW_KEYS = ["glow-red", "glow-green", "glow-blue"];

struct Air {
    float[3] glow = 0;
    float low = 0;
    float high = 0;

    bool isGlowing() const {
        return high > low && (glow[0] > 0 || glow[1] > 0 || glow[2] > 0);
    }
}

struct Look {
    const(char)[] name;
    Air air;
}

Air airOf(ref const ContentGraph graph, ContentRef at) {
    Air made;
    if (graph.numberOf(at, GLOW_KEYS[0]).exists) {
        float strength = cast(float) graph.number(at, "strength");
        foreach (part, key; GLOW_KEYS) {
            made.glow[part] = strength * srgbToLinear(cast(float) graph.number(at, key));
        }
        made.low = cast(float) graph.number(at, "glows-from");
        made.high = cast(float) graph.number(at, "glows-to");
    }
    return made;
}

Look lookOf(ref const ContentGraph graph, uint node) {
    return Look(graph.nameOf(node), airOf(graph, ContentRef(node, Holder.node)));
}

Maybe!Look lookNamed(ref const ContentGraph graph, const(char)[] name) {
    MaybeIndex!uint node = graph.nodeNamed(name);
    if (!node.exists || !graph.isKind(node.value, LOOK_KIND)) {
        return Maybe!Look.init;
    } else {
        return Maybe!Look.of(lookOf(graph, node.value));
    }
}
