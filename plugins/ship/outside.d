module plugins.ship.outside;

import common.worldgen.site : Down, Span, Weight;
import plugins.ship.lattice : FIRST_CABIN_EDGE, FOOT_WEIGHTS, KEEL_EDGE, LINK_EDGES, PAST_CABIN_EDGE, TETHER_EDGES, steadyWeight;
import plugins.ship.plan : CabinKind;
import plugins.turtle.turtle : Turtle, boxOf, reversed;

enum int OUTSIDE_WHOLE = 5;

void outward(Turtle way, Down down, double weight) {
    int last = way.edgeCells() - 1;
    int hull = way.column().high + 1;
    way.turningZone(boxOf(way.column(), way.column(), Span(hull, last)), down, Down.zLow, Span(hull + OUTSIDE_WHOLE, last), steadyWeight(weight));
}

void besideShaft(Turtle up, double weight) {
    outward(up.right(), Down.xHigh, weight);
    outward(up.left(), Down.xLow, weight);
    outward(up.pitchUp(), Down.yHigh, weight);
    outward(up.pitchDown(), Down.yLow, weight);
}

void besideCabin(Turtle vertex, int index, double weight) {
    outward(vertex.right(), Down.yLow, weight);
    outward(vertex.left(), Down.yLow, weight);
    if (index != FIRST_CABIN_EDGE && index != PAST_CABIN_EDGE) {
        outward(vertex.pitchUp(), Down.zLow, weight);
    }
    if (index != KEEL_EDGE) {
        outward(vertex.pitchDown(), Down.zHigh, weight);
    }
}

void besideLink(Turtle vertex, int index, CabinKind kind) {
    double weight = FOOT_WEIGHTS[kind];
    if (index >= FIRST_CABIN_EDGE && index <= PAST_CABIN_EDGE) {
        besideCabin(vertex, index, weight);
    } else if (index > PAST_CABIN_EDGE && index < LINK_EDGES - 1) {
        besideShaft(vertex, weight);
    } else if (index > 1 && index < FIRST_CABIN_EDGE) {
        besideShaft(reversed(vertex), weight);
    }
}

void roundCable(Turtle up, Span heights, int fromPivot, CabinKind kind) {
    Weight weight = steadyWeight(FOOT_WEIGHTS[kind]);
    Span column = up.column();
    if (fromPivot == TETHER_EDGES) {
        up.zone(boxOf(column, Span(0, column.high), Span(heights.low, column.high)), Down.zLow, weight);
        up.zone(boxOf(column, column, Span(column.high + 1, heights.high)), Down.zLow, weight);
    } else {
        up.zone(boxOf(column, column, heights), Down.zLow, weight);
    }
}
