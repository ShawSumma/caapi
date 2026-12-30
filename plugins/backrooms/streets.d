module plugins.backrooms.streets;

import common.worldgen.site : SitePart;
import plugins.backrooms.levels : Tuning;
import plugins.turtle.turtle : EDGE_FACES, FACE_CORNERS, Turtle, cornersOf, roll;

enum ulong ISLAND_SALT = 0x51ED270B;
enum ulong DROPPED_SALT = 0x2C1B3C6D;

struct Streets {
    ulong root;
    const(Tuning)* tuning;

    bool probeRooted(Turtle site) const {
        return site.probeHash(SitePart.vertex) == root;
    }
}

bool probeIsland(Turtle face, Streets streets) {
    if (roll(face.probeHash(SitePart.face), ISLAND_SALT) >= streets.tuning.island) {
        return false;
    } else {
        Turtle[FACE_CORNERS] corners = cornersOf(face);
        size_t index = 0;
        while (index < FACE_CORNERS && !streets.probeRooted(corners[index]) && !corners[index].probePort()) {
            index += 1;
        }
        return index == FACE_CORNERS;
    }
}

bool probePlanned(Turtle edge, Streets streets) {
    return streets.probeRooted(edge) || streets.probeRooted(edge.forward(1)) || probeIsland(edge, streets) || probeIsland(edge.left(), streets) || roll(edge.probeHash(SitePart.edge), DROPPED_SALT) >= streets.tuning.droppedStreet;
}

bool probeKeptForAccess(Turtle edge, Streets streets) {
    ulong mine = edge.probeHash(SitePart.edge);
    Turtle turtle = edge.right();
    uint index = 1;
    while (index < EDGE_FACES && !probePlanned(turtle, streets) && turtle.probeHash(SitePart.edge) < mine) {
        turtle = turtle.right();
        index += 1;
    }
    return index == EDGE_FACES;
}

bool probeStreet(Turtle edge, Streets streets) {
    return probePlanned(edge, streets) || probeKeptForAccess(edge, streets) || probeKeptForAccess(edge.forward(1).right().right(), streets);
}
