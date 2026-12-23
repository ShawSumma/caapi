module plugins.library.flights;

import contract.material : Material;
import contract.site : Span;
import plugins.turtle.turtle : TREAD_DEPTH, Turtle, boxOf, floorMod, middle, negated;

enum int STORY = 6;
enum int FLIGHT_STEPS = STORY - 1;
enum int STAIR_HEADROOM = FLIGHT_STEPS - 1;
enum int FLIGHT_FROM = -5;
enum Span FLIGHT_ACROSS = Span(5, 7);
enum float FLIGHT_MIDDLE = middle(FLIGHT_ACROSS);
enum float LANDING_OUT = 5.5f;

struct FlightStop {
    float x;
    float y;
    int height;
}

Span sidedAt(Span span, int floor) {
    if (floorMod(floor, 2) == 0) {
        return negated(span);
    } else {
        return span;
    }
}

FlightStop stopAt()(int floor, float along, int height) {
    if (floorMod(floor, 2) == 0) {
        return FlightStop(-along, -FLIGHT_MIDDLE, height);
    } else {
        return FlightStop(along, FLIGHT_MIDDLE, height);
    }
}

void eachFlightStop(alias visit)(int highest, int lowest) {
    foreach_reverse (floor; lowest + 1 .. highest + 1) {
        int top = floor * STORY;
        visit(stopAt(floor, -LANDING_OUT, top + 1));
        foreach (step; 0 .. FLIGHT_STEPS) {
            visit(stopAt(floor, FLIGHT_FROM + step * TREAD_DEPTH + 1, top - step));
        }
        visit(stopAt(floor, LANDING_OUT, top - STORY + 1));
    }
}

void flightDown(Turtle tower, int floor, Material stair) {
    Span across = sidedAt(FLIGHT_ACROSS, floor);
    foreach (step; 0 .. FLIGHT_STEPS) {
        int from = FLIGHT_FROM + step * TREAD_DEPTH;
        int tread = floor * STORY - 1 - step;
        Span along = sidedAt(Span(from, from + TREAD_DEPTH - 1), floor);
        tower.paint(Material.none, boxOf(along, across, Span(tread + 1, tread + STAIR_HEADROOM)));
        tower.paint(stair, boxOf(along, across, Span(tread - 1, tread)));
    }
}
