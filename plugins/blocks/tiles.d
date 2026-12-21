module plugins.blocks.tiles;

import contract.api : Api;
import contract.grounds : Risen;
import contract.site : Site, SitePart, Span;
import plugins.blocks.blocks : CROSSING, FAR_SIDEWALK, ROAD, Root, SIDEWALK, probeStreet, probeTrees, reversed, sidewalk, streetTrees;
import plugins.blocks.lots : Planning, TilePlan, planTile;
import plugins.blocks.subway : End, EndMark, Stop, endAt, gapAt, stopOf, subway;
import plugins.turtle.turtle : FACE_CORNERS, PORT, Turtle, boxOf, cornersOf, higherOf;

void street(Turtle edge, ref const Root root) {
    End start = endAt(edge, root);
    End finish = endAt(reversed(edge), root);
    int last = edge.edgeCells() - 1;
    int startPort = gapAt(start, EndMark.port, PORT);
    int endPort = gapAt(finish, EndMark.port, PORT);
    edge.paint(root.materials.road, boxOf(ROAD, Span(-1, -1), Span(startPort, last - endPort)));
    sidewalk(edge, SIDEWALK, higherOf(startPort, gapAt(start, EndMark.right, CROSSING + 1)), higherOf(endPort, gapAt(finish, EndMark.left, CROSSING + 1)), root.materials);
    sidewalk(edge, FAR_SIDEWALK, higherOf(startPort, gapAt(start, EndMark.left, CROSSING + 1)), higherOf(endPort, gapAt(finish, EndMark.right, CROSSING + 1)), root.materials);
    if (start.isCrossed() && startPort == 0) {
        edge.paint(root.materials.marking, boxOf(ROAD, Span(-1, -1), Span(CROSSING + 1, CROSSING + 2)));
    }
    if (finish.isCrossed() && endPort == 0) {
        edge.paint(root.materials.marking, boxOf(ROAD, Span(-1, -1), Span(last - CROSSING - 2, last - CROSSING - 1)));
    }
    bool trees = probeTrees(edge, root.blocks.zoning);
    if (trees && stopOf(edge, root.tuning) == Stop.passing && !start.marks.has(EndMark.taken) && !finish.marks.has(EndMark.taken)) {
        streetTrees(edge, root.materials);
    }
    subway(edge, start, finish);
}

void tile(const(Api)* api, Site site, ref const Risen risen, ref const Root root) {
    tileAt(Turtle(api, site), root);
}

void tileAt(Turtle face, ref const Root root) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    ulong mine = face.probeHash(SitePart.face);
    foreach (edge; corners) {
        bool paved = probeStreet(edge, root);
        if (paved) {
            ulong beside = edge.left().probeHash(SitePart.face);
            if (mine > beside) {
                street(edge, root);
            }
        }
    }
    TilePlan plan;
    planTile!(Planning.painting)(face, root, plan);
}
