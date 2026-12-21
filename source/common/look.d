module common.look;

import base.maybe : Maybe, MaybeIndex;
import common.content.graph : ContentGraph;

enum string LOOK_KIND = "look";

struct Look {
    const(char)[] name;
}

Maybe!Look lookNamed(ref const ContentGraph graph, const(char)[] name) {
    MaybeIndex!uint node = graph.nodeNamed(name);
    if (!node.exists || !graph.isKind(node.value, LOOK_KIND)) {
        return Maybe!Look.init;
    } else {
        return Maybe!Look.of(Look(graph.nameOf(node.value)));
    }
}
