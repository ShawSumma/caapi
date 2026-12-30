module plugins.worlds.relay;

import common.worldgen.site : Pen, Turn;
import plugins.turtle.lorentz : inverted, product;
import plugins.turtle.turtle : Turtle, Way;

struct Relay {
    Turtle at;
    double[16] toStart;
}

immutable double[16] IDENTITY = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
immutable double[16][Turn.max + 1] TURNED = [
    Turn.left: [0, 0, 1, 0, 0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 0, 1],
    Turn.right: [0, 0, -1, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1],
    Turn.pitchUp: [1, 0, 0, 0, 0, 0, -1, 0, 0, 1, 0, 0, 0, 0, 0, 1],
    Turn.pitchDown: [1, 0, 0, 0, 0, 0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1],
    Turn.rollLeft: [0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],
    Turn.rollRight: [0, -1, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],
];

Relay relayFrom(Turtle start) {
    return Relay(start, IDENTITY);
}

Relay turned(Relay from, Turn turn) {
    Turtle next = from.at.turn(turn);
    Pen before = from.at.openPen().pen;
    Pen after = next.openPen().pen;
    if (before.node == after.node) {
        return Relay(next, from.toStart);
    } else {
        double[16] permuted = product(before.frame, TURNED[turn]);
        double[16] back = inverted(after.frame);
        double[16] across = product(permuted, back);
        return Relay(next, product(from.toStart, across));
    }
}

Relay forwarded(Relay from, int edges) {
    return Relay(from.at.forward(edges), from.toStart);
}

double[16] frameIn(Relay relay) {
    return product(relay.toStart, relay.at.openPen().pen.frame);
}

Relay wayRelay(Relay at, Way way) {
    final switch (way) {
        case Way.xPlus:
            return turned(at, Turn.right);
        case Way.xMinus:
            return turned(at, Turn.left);
        case Way.yPlus:
            return turned(at, Turn.pitchUp);
        case Way.yMinus:
            return turned(at, Turn.pitchDown);
        case Way.zPlus:
            return at;
        case Way.zMinus:
            return turned(turned(at, Turn.pitchUp), Turn.pitchUp);
    }
}

Relay rolledRelay(Relay at, uint rolls) {
    Relay made = at;
    foreach (_; 0 .. rolls) {
        made = turned(made, Turn.rollRight);
    }
    return made;
}

Relay backRelay(Relay start) {
    return turned(turned(forwarded(start, 1), Turn.pitchUp), Turn.pitchUp);
}
