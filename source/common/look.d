module common.look;

import base.maybe : Maybe, MaybeIndex;
import base.names : enumNamed;
import common.content.content : content;
import common.content.graph : ContentGraph, targetOf;
import plugins.api.content : ContentRef, Holder;

enum string LOOK_KIND = "look";

enum Tint : ubyte {
    sky,
    fog,
}

struct Color {
    float red;
    float green;
    float blue;
}

struct UpperAir {
    Color glow;
    float from = 0;
    float depth = 0;
    float brightness = 0;
    float clearing = 0;
}

struct Look {
    const(char)[] name;
    Color fog = Color(0, 0, 0);
    Tint tint;
    Maybe!float reach;
    Maybe!UpperAir air;
}

Color colorAt(ref const ContentGraph graph, ContentRef at) {
    return Color(graph.number(at, "red"), graph.number(at, "green"), graph.number(at, "blue"));
}

Maybe!Look lookNamed(const(char)[] name) {
    const(ContentGraph)* graph = &content();
    MaybeIndex!uint node = graph.nodeNamed(name);
    if (!node.exists || !graph.isKind(node.value, LOOK_KIND)) {
        return Maybe!Look.init;
    } else {
        ContentRef at = ContentRef(node.value, Holder.node);
        Maybe!float reach;
        if (graph.numberOf(at, "reach").exists) {
            reach = Maybe!float.of(cast(float) graph.numberOf(at, "reach").value);
        }
        Maybe!UpperAir air;
        MaybeIndex!uint upper = targetOf(*graph, node.value, "air");
        if (upper.exists) {
            ContentRef high = ContentRef(upper.value, Holder.node);
            air = Maybe!UpperAir.of(UpperAir(colorAt(*graph, high), cast(float) graph.number(high, "from"), cast(float) graph.number(high, "depth"), cast(float) graph.number(high, "brightness"), cast(float) graph.number(high, "clearing")));
        }
        return Maybe!Look.of(Look(graph.nameOf(node.value), colorAt(*graph, at), enumNamed!Tint(graph.textAt(at, "tint")).value, reach, air));
    }
}
