module plugins.trail.plugin;

import contract.api : Api, dataOf, entryOf;
import contract.binding : bound;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.material : Material;
import contract.registry : Entered, Registry;
import contract.site : Site, SitePart, Span;
import box = plugins.box.box;
import plugins.turtle.turtle : SKY_LOOK, Turtle, boxOf;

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
    trail.materials = content.bound!Materials("trail:materials");
}

enum int HALF_WIDTH = 2;
enum uint HUT_EVERY = 3;
enum float ROUTE_LANE = 0.5f;
enum uint TURNS = 3;
enum int LANDMARK_SEGMENTS = 12;

enum Extent : ubyte {
    endless,
    counted,
}

struct Length {
    int left;
    Extent extent;
    const(Trail)* trail;

    bool isDone() const {
        return extent == Extent.counted && left == 0;
    }

    Length next() const {
        return Length(left - 1, extent, trail);
    }
}

void pave(Turtle segment, Material path) {
    int length = segment.edgeCells();
    segment.paint(path, boxOf(Span(-HALF_WIDTH, HALF_WIDTH - 1), Span(-1, -1), Span(-HALF_WIDTH, length + HALF_WIDTH - 1)));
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

bool extend(Turtle segment, Length length) {
    Turtle ahead = segment.forward(1);
    bool placed = false;
    bool claimed = ahead.probeClaimed(SitePart.vertex);
    if (!claimed) {
        placed = segment.place(&stretch, &length, Length.sizeof);
    }
    if (placed) {
        ahead.claim(SitePart.vertex);
    }
    return placed;
}

void stretch(const(Api)* api, Site site, const(void)* data) {
    Length length = dataOf!Length(data);
    Turtle segment = Turtle(api, site);
    segment.claim(SitePart.vertex);
    segment.forward(1).claim(SitePart.vertex);
    pave(segment, length.trail.materials.path);
    Turtle tip = segment.forward(1);
    ulong edge = segment.probeHash(SitePart.edge);
    if (edge % HUT_EVERY == 0) {
        addHut(tip, length.trail);
    }
    if (!length.isDone) {
        uint first = segment.pick(TURNS);
        uint tried = 0;
        bool extended = false;
        while (tried < TURNS && !extended) {
            extended = extend(turnedTo(tip, (first + tried) % TURNS), length.next);
            tried += 1;
        }
    }
}

const(Trail)* trailIn(const(void)* data) {
    return cast(const(Trail)*) dataOf!Entered(data).state;
}

void landmark(const(Api)* api, Site site, const(void)* data) {
    Length length = Length(LANDMARK_SEGMENTS, Extent.counted, trailIn(data));
    stretch(api, site, &length);
}

void world(const(Api)* api, Site site, const(void)* data) {
    Length length = Length(0, Extent.endless, trailIn(data));
    api.worldLook(api, SKY_LOOK);
    stretch(api, site, &length);
}

immutable Dependency[2] NEEDS = [dependencyOn(BASE), dependencyOn("box")];
immutable Manifest MANIFEST = Manifest("trail", FIRST_VERSION, NEEDS[], null, &resolve, null, null, import("plugins/trail/trail.decl"), import("plugins/trail/trail.content"), Trail.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "trail", "Trail", &world);
    registry.addLandmark(registry, "trail", &landmark);
}
