module plugins.footpath.footpath;

import common.material : Material;
import common.worldgen.api : Api, Declare, dataOf;
import common.worldgen.site : Site, SitePart, Span;
import common.worldgen.world : Entered;
import box = plugins.box.box;
import plugins.earth.terrain : skyLook;
import plugins.turtle.turtle : Turtle, at, boxOf, centered;

struct Trail {
    box.Palettes palettes;
    Material path;
}

enum int HALF_WIDTH = 2;
enum uint HUT_EVERY = 3;
enum float ROUTE_LANE = 0.5f;
enum uint TURNS = 3;

void pave(Turtle segment, Material path) {
    int length = segment.edgeCells();
    segment.paint(path, boxOf(centered(HALF_WIDTH), at(-1), Span(-HALF_WIDTH, length + HALF_WIDTH - 1)));
    segment.stop(ROUTE_LANE, 0, length / 2.0f);
}

void hut(const(Api)* api, Site site, const(void)* data) {
    box.hut(Turtle(api, site).pitchUp(), dataOf!(const(Trail)*)(data).palettes);
}

void addHut(Turtle tip, const(Trail)* trail) {
    Turtle yard = tip.right().forward(1);
    bool claimed = yard.probeClaimed(SitePart.vertex);
    if (!claimed) {
        bool placed = yard.left().place(&hut, &trail, trail.sizeof);
        if (placed) {
            yard.claim(SitePart.vertex);
        }
    }
}

Turtle turnedTo(Turtle tip, uint turn) {
    if (turn == 0) {
        return tip;
    } else if (turn == 1) {
        return tip.left();
    } else {
        return tip.right();
    }
}

bool extend(Turtle segment, const(Trail)* trail) {
    Turtle ahead = segment.forward(1);
    bool placed = false;
    bool claimed = ahead.probeClaimed(SitePart.vertex);
    if (!claimed) {
        placed = segment.place(&stretch, &trail, trail.sizeof);
    }
    if (placed) {
        ahead.claim(SitePart.vertex);
    }
    return placed;
}

void stretch(const(Api)* api, Site site, const(void)* data) {
    const(Trail)* trail = dataOf!(const(Trail)*)(data);
    Turtle segment = Turtle(api, site);
    segment.claim(SitePart.vertex);
    segment.forward(1).claim(SitePart.vertex);
    pave(segment, trail.path);
    Turtle tip = segment.forward(1);
    ulong edge = segment.probeHash(SitePart.edge);
    if (edge % HUT_EVERY == 0) {
        addHut(tip, trail);
    }
    uint first = segment.pick(TURNS);
    uint tried = 0;
    bool extended = false;
    while (tried < TURNS && !extended) {
        extended = extend(turnedTo(tip, (first + tried) % TURNS), trail);
        tried += 1;
    }
}

void world(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(Trail)* trail = cast(const(Trail)*) entered.state;
    declare.worldLook(declare, skyLook());
    stretch(&declare.api, site, &trail);
}
