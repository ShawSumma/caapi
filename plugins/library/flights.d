module plugins.library.flights;

import contract.material : Material;
import plugins.turtle.turtle : Offset, Rows, STAIR_HEADROOM, TURN_TREADS, Turtle, floorMod, onWedge, treadSpan, wedgeRows;

enum int LIBRARY_STORY = 6;
enum double STAIR_IN = 4.5;
enum double STAIR_OUT = 8.5;
enum double ROUTE_RADIUS = 7;

struct FlightStop {
    float x;
    float y;
    int height;
}

void eachFlightStop(alias visit)(int highest, int lowest) {
    foreach_reverse (tread; lowest * LIBRARY_STORY .. highest * LIBRARY_STORY + 1) {
        Offset at = onWedge(tread, ROUTE_RADIUS);
        visit(FlightStop(at.x, at.y, tread + 1));
    }
}

void stairDown(Turtle tower, int lastTread, Material stair) {
    Rows[TURN_TREADS] treads = wedgeRows(tower.column(), STAIR_IN, STAIR_OUT);
    foreach (at; -STAIR_HEADROOM .. lastTread + 1) {
        Rows* wedge = &treads[floorMod(at, TURN_TREADS)];
        tower.clearOver(*wedge, at);
        if (at >= 0) {
            tower.paintRows(stair, *wedge, treadSpan(at));
        }
    }
}
