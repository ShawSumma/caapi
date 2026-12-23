module plugins.blocks.tiles;

import contract.api : Api;
import contract.grounds : Risen;
import contract.site : Site, SitePart, Span;
import plugins.blocks.blocks : ROAD_HALF, Root, SIDEWALK_WIDTH, bend, districtAt, inward;
import plugins.blocks.lots : Planning, TilePlan, planTile;
import plugins.blocks.subway : Stop, stopOf, subway;
import plugins.turtle.turtle : FACE_CORNERS, Turtle, boxOf, cornersOf, roll, upright;

enum ulong TREES_SALT = 0x297A2D39;
enum int TREE_ALONG = 4;

void streetTree(Turtle tower, int x, int y, ref const Root root) {
    tower.paint(root.materials.leaves, boxOf(Span(x - 1, x + 1), Span(y - 1, y + 1), Span(5, 7)));
    tower.paint(root.materials.leaves, boxOf(Span(x, x), Span(y, y), Span(8, 8)));
    tower.paint(root.materials.trunk, boxOf(Span(x, x), Span(y, y), Span(1, 6)));
}

void street(Turtle corner, Stop stop, ref const Root root) {
    Turtle tower = upright(corner);
    Span road = inward(tower, 0, ROAD_HALF - 1);
    Span sidewalk = inward(tower, ROAD_HALF, ROAD_HALF + SIDEWALK_WIDTH - 1);
    bend(tower, root.materials.sidewalk, sidewalk, Span(-1, 0));
    bend(tower, root.materials.road, road, Span(-1, -1));
    tower.paint(root.materials.marking, boxOf(road, sidewalk, Span(-1, -1)));
    tower.paint(root.materials.marking, boxOf(sidewalk, road, Span(-1, -1)));
    if (stop == Stop.passing && roll(corner.probeHash(SitePart.vertex), TREES_SALT) < districtAt(corner, root.blocks.zoning).streetTrees) {
        streetTree(tower, sidewalk.high, TREE_ALONG, root);
        streetTree(tower, TREE_ALONG, sidewalk.high, root);
    }
}

void tile(const(Api)* api, Site site, ref const Risen risen, ref const Root root) {
    tileAt(Turtle(api, site), root);
}

void tileAt(Turtle face, ref const Root root) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    Stop stop = stopOf(face, root.tuning);
    foreach (corner; corners) {
        street(corner, stop, root);
        subway(corner, stop, root);
    }
    TilePlan plan;
    planTile!(Planning.painting)(corners, root, plan);
}
