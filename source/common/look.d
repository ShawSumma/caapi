module common.look;

import core.stdc.math : log1pf, powf;
import base.maybe : Maybe, MaybeIndex;
import common.color : srgbToLinear;
import common.content.graph : ContentGraph;
import contract.content : ContentRef, Holder;

enum string LOOK_KIND = "look";
immutable string[3] GLOW_KEYS = ["glow-red", "glow-green", "glow-blue"];
immutable string[3] TAKES_KEYS = ["takes-red", "takes-green", "takes-blue"];
enum float SKY_HEIGHT = 2.5f;
enum float GREEN_REACH = -0.2f;

struct Air {
    float[3] glow = 0;
    float low = 0;
    float high = 0;
    float[3] depths = 0;
    float pressure = 1;
    float vaporShare = 1;
    float redOverBlue = 1;

    float[3] reachesOver(float scale) const {
        return [scale * powf(redOverBlue, 0.5f), scale * powf(redOverBlue, GREEN_REACH), scale * powf(redOverBlue, -0.5f)];
    }

    bool isGlowing() const {
        return high > low && (glow[0] > 0 || glow[1] > 0 || glow[2] > 0);
    }

    float scaleUnder(float gravity) const {
        return SKY_HEIGHT * pressure / gravity;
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
        foreach (part, key; TAKES_KEYS) {
            made.depths[part] = -log1pf(-cast(float) graph.number(at, key));
        }
        made.low = cast(float) graph.number(at, "glows-from");
        made.high = cast(float) graph.number(at, "glows-to");
        made.pressure = cast(float) graph.number(at, "pressure");
        made.vaporShare = cast(float) graph.number(at, "vapor-share");
        made.redOverBlue = cast(float) graph.number(at, "red-over-blue");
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
