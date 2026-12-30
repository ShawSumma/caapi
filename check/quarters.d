module check.quarters;

import check.areapaths : upright;
import check.grounds : groundsAround;
import check.script : Script;
import base.array : Array;
import base.maybe : Maybe;
import client.tilepaint : FACE_CORNERS;
import common.graph : Graph;
import common.worldgen.site : Turn;
import common.worldgen.structure : SiteFrame, faceSite, forwarded, turnSite;
import geometry.honeycomb : Face;

enum size_t NEAR_FACES = 400;

struct Quarter {
    SiteFrame column;
    int floor;
}

Maybe!Quarter ensureQuarter(alias floorIn, size_t faces = NEAR_FACES)(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Array!uint grounds = groundsAround(world, faces);
    Maybe!Quarter found;
    foreach (ground; grounds.slice()) {
        SiteFrame corner = faceSite(ground, Face.first);
        foreach (index; 0 .. FACE_CORNERS) {
            if (!found.exists) {
                SiteFrame column = upright(*graph, corner);
                Maybe!int floor = floorIn(world, column);
                if (floor.exists) {
                    found = Maybe!Quarter.of(Quarter(column, floor.value));
                }
                corner = graph.view.turnSite(forwarded(corner, 1), Turn.right);
            }
        }
    }
    grounds.release();
    return found;
}
