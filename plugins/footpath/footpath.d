module plugins.footpath.footpath;

import contract.api : Api, Declare, dataOf;
import contract.binding : bound;
import contract.content : Content, stateOf;
import contract.material : Material;
import contract.registry : Entered;
import contract.site : Site, SitePart, Span;
import box = plugins.box.box;
import plugins.turtle.turtle : SKY_LOOK, Turtle, at, boxOf, centered;

struct Materials {
    Material path;
}

struct Trail {
    box.Palettes palettes;
    Materials materials;
}

void resolve(const(Content)* content, void* state) {
    Trail* trail = &stateOf!Trail(state);
    trail.palettes = box.palettesOf(content);
    trail.materials = content.bound!Materials("footpath:materials");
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
    pave(segment, trail.materials.path);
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

void world(const(Declare)* declare, Site site, const(void)* data) {
    const(Trail)* trail = cast(const(Trail)*) dataOf!Entered(data).state;
    declare.worldLook(declare, SKY_LOOK);
    stretch(&declare.api, site, &trail);
}
