module plugins.road.road;

import core.stdc.math : fabs, floor, sqrt;
import common.material : Material;
import common.worldgen.api : Api, Declare, dataOf;
import common.worldgen.site : Rhythm, Site, Span;
import common.worldgen.world : Entered;
import plugins.earth.terrain : skyLook;
import plugins.turtle.turtle : Turtle, alongLine, at, boxOf, centered, higherOf;

enum int HALF_WIDTH = 6;
enum int DECK = 2;
enum int PARAPET = 1;
enum int INNER_HALF_WIDTH = HALF_WIDTH - 1;
enum int PIER_HALF_WIDTH = 2;
enum int PIER_EDGES = 8;
enum int CROWN = -2;
enum Rhythm DASHES = Rhythm(8, 2, 4);
enum float ROUTE_STOP_CELLS = 12;
enum int ROUTE_STOPS = 5;
enum float ROUTE_LANE = 0;
enum size_t MOST_EDGE_CELLS = 64;

struct Materials {
    Material surface;
    Material stripe;
    Material deck;
    Material parapet;
    Material masonry;
    Material ring;
}

struct ArchRow {
    int from;
    int span;
    int soffit;
    int ring;
}

struct ArchRows {
    ArchRow[MOST_EDGE_CELLS] rows;
    size_t count;
}

int[MOST_EDGE_CELLS] soffits(int edge, int below) {
    int[MOST_EDGE_CELLS] heights;
    double halfSpan = edge / 2.0 - PIER_HALF_WIDTH;
    double rise = CROWN - below;
    foreach (offset; PIER_HALF_WIDTH .. edge - PIER_HALF_WIDTH) {
        double fromMiddle = fabs(offset + 0.5 - edge / 2.0);
        double ratio = fromMiddle / halfSpan;
        double sag = rise * (1 - sqrt(1 - ratio * ratio));
        heights[offset] = CROWN - cast(int) floor(sag + 0.5);
    }
    return heights;
}

ArchRows archRows(int edge, int below) {
    int[MOST_EDGE_CELLS] heights = soffits(edge, below);
    ArchRows found;
    foreach (offset; PIER_HALF_WIDTH .. edge - PIER_HALF_WIDTH) {
        int inner = offset + 1;
        if (offset + 0.5 > edge / 2.0) {
            inner = offset - 1;
        }
        int soffit = heights[offset];
        int ring = higherOf(soffit, heights[inner]);
        if (found.count > 0 && found.rows[found.count - 1].soffit == soffit && found.rows[found.count - 1].ring == ring) {
            found.rows[found.count - 1].span += 1;
        } else {
            found.rows[found.count] = ArchRow(offset, 1, soffit, ring);
            found.count += 1;
        }
    }
    return found;
}

void arches(Turtle road, int below, ref const Materials materials) {
    int edge = road.edgeCells();
    Span width = centered(INNER_HALF_WIDTH);
    ArchRows found = archRows(edge, below);
    foreach (row; found.rows[0 .. found.count]) {
        Rhythm rhythm = Rhythm(edge, row.from, row.span);
        road.fill(materials.masonry, alongLine(width, Span(row.soffit, -1)), rhythm);
        road.fill(materials.ring, alongLine(width, Span(row.soffit, row.ring)), rhythm);
    }
}

void pier(const(Api)* api, Site at, const(void)* data) {
    Turtle site = Turtle(api, at);
    int depth = PIER_EDGES * site.edgeCells();
    site.pitchDown().fill(dataOf!Material(data), boxOf(centered(INNER_HALF_WIDTH), centered(PIER_HALF_WIDTH), Span(0, depth - 1)));
    bool placed = site.forward(1).place(&pier, data, Material.sizeof);
    if (!placed) {
        site.fail("the next pier is behind the road's piers");
    }
}

void world(const(Declare)* declare, Site start, const(Entered)* entered) {
    const(Materials)* materials = cast(const(Materials)*) entered.state;
    declare.worldLook(declare, skyLook());
    Turtle road = Turtle(&declare.api, start);
    Span column = road.column();
    Span width = centered(HALF_WIDTH);
    Span lanes = centered(INNER_HALF_WIDTH);
    road.paint(Material.none, alongLine(width, Span(DECK, column.high)));
    road.paint(materials.deck, alongLine(width, Span(0, DECK - 1)));
    road.paint(materials.surface, alongLine(lanes, at(DECK - 1)));
    road.paint(materials.stripe, alongLine(centered(1), at(DECK - 1)), DASHES);
    road.paint(materials.parapet, alongLine(at(-HALF_WIDTH), Span(DECK - 1, DECK + PARAPET - 1)));
    road.paint(materials.parapet, alongLine(at(HALF_WIDTH - 1), Span(DECK - 1, DECK + PARAPET - 1)));
    arches(road, column.low, *materials);
    road.place(&pier, &materials.masonry, Material.sizeof);
    road.left().left().forward(1).place(&pier, &materials.masonry, Material.sizeof);
    foreach (stop; 0 .. ROUTE_STOPS) {
        road.stop(ROUTE_LANE, DECK, 0.5f + stop * ROUTE_STOP_CELLS);
    }
}
