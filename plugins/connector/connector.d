module plugins.connector.connector;

import common.material : Material;
import common.worldgen.api : Api, dataOf;
import common.worldgen.grounds : Risen;
import common.worldgen.site : Box, Cover, Rhythm, Site, SitePart, Span;
import common.worldgen.tags : KindTag;
import plugins.connector.course : Course, GRAND, Gate, IMPERIAL, Step, TIGHT, quartersOf;
import plugins.connector.dress : End, Half, band, boughs, lampsInside, roomsOf, trunk;
import plugins.connector.flight : FLIGHT_SPREAD, Gaps, Sweeps, isKnownThrough, leastEdgesPast, sweep, sweepsOf;
import plugins.connector.settings : Bridge, DOOR, DOOR_TOP, Dress, Ground, HALF_WIDTH, Materials, Pair, Palette, Routing, Style, isArched;
import plugins.turtle.turtle : CORNER_WAYS, Doorstep, Drawing, Offset, QUARTERS, QUARTER_TURN, STORY, Turtle, apart, aroundCorner, at, besideDoor, boxOf, cellFrom, centered, clamped, floorMod, higherOf, laidFlat, layDoorstep, lowerOf, mixed, probeBuilt, reversed, rimBoxes, riseBeside, riseUnder, risenSpan, surfaceCell, upright;

enum int BROAD_HALF = 10;
enum int SPIRAL_HALF = 9;
enum int COLUMN_HALF = 2;
enum int COLUMN_LAMP_EVERY = 14;
enum ulong CENTER_SALT = 0x4F50454E;
immutable int[2] TREAD_CORNERS = [-7, 6];
enum int LANE_AWAY = -4;
enum int LANE_ASIDE = 5;
enum int INTO_LAND = 2;
enum int INNER = HALF_WIDTH - 1;
enum int FLIP_SLACK = 2;
enum int TUNNEL_GAP = 5;
enum int LEAP_SLACK = 2;
enum int APRON = 2;
enum float DOOR_STAND = 1.5f;
enum float OUTSIDE_STAND = 0.5f;
enum int OPEN_GROUND = 0;
enum Span APRON_WIDTH = Span(-2, 1);
immutable Span[2] GLASS = [Span(-3, -2), Span(1, 2)];
immutable Span[4] SLITS = [Span(-7, -6), Span(-3, -2), Span(1, 2), Span(5, 6)];
enum int SLIT_EVERY = 2 * STORY;
enum int SLIT_HEIGHT = 5;
enum Span CORE = Span(-1, 0);
enum ulong STYLE_SALT = 0x3C6EF372;
immutable int[3] HALL_PILLAR_X = [-6, -1, 4];
immutable int[2] HALL_PILLAR_Y = [-5, 4];
enum int PILLAR_LAMP_EVERY = 11;
immutable int[3] FRONTS = [3, 6, 9];
immutable End[2] ENDS = [End.lower, End.upper];
enum int BURIED_COST = 2;
enum int MOST_RAISED = 12;
enum int RAISED_FURTHER = 12;

struct Ends {
    Dress lower;
    Dress upper;
}

enum StylePick : ubyte {
    rolled,
    forced,
}

struct Connection {
    Routing routing;
    StylePick pick;
    Style style;
    const(Materials)* materials;

    static Connection rolled(const(Materials)* materials) {
        return Connection(Routing.unrouted, StylePick.rolled, Style.tower, materials);
    }

    static Connection forced(Style style, Routing routing, const(Materials)* materials) {
        return Connection(routing, StylePick.forced, style, materials);
    }
}

Style styleOf(KindTag lower, KindTag upper, ulong vertex, ref const Materials materials) {
    const(Pair)[] pairs = materials.pairs.slice();
    size_t index = 0;
    while (index < pairs.length && !(lower.exists && pairs[index].lower == lower && pairs[index].upper == upper)) {
        index += 1;
    }
    if (index == pairs.length || pairs[index].total == 0) {
        return Style.paired;
    } else {
        uint roll = cast(uint)(mixed(vertex, STYLE_SALT) % pairs[index].total);
        uint below = 0;
        uint style = 0;
        while (style < Style.max && roll >= below + pairs[index].shares[style]) {
            below += pairs[index].shares[style];
            style += 1;
        }
        return cast(Style) style;
    }
}

struct Layout {
    int base;
    int top;
    int flip;
    int raisedBelow;
    int raisedAbove;

    int raisedAt(End end) const {
        final switch (end) {
            case End.lower:
                return raisedBelow;
            case End.upper:
                return raisedAbove;
        }
    }
}

enum Crossing : ubyte {
    leap,
    tunnel,
}

struct Stair {
    const(Course)* course;
    int half;
    int phase;
    int gap;
    Crossing crossing;

    int positionBelow(int layer) const {
        return layer + phase;
    }

    int positionAbove(int layer) const {
        return layer + phase - gap;
    }

    static Stair walled(Layout layout) {
        return Stair(&TIGHT, HALF_WIDTH, 0, TIGHT.period + floorMod(layout.top, LEAP_SLACK), Crossing.leap);
    }

    static Stair open(const(Course)* course, int half, Layout layout) {
        return Stair(course, half, floorMod(course.crossing - layout.flip, course.period), TUNNEL_GAP, Crossing.tunnel);
    }

    static Stair bare() {
        return Stair(&TIGHT, HALF_WIDTH, 0, TUNNEL_GAP, Crossing.tunnel);
    }
}

enum Shell : ubyte {
    tower,
    spiral,
    hall,
    hidden,
    paired,
}

Stair stairOf(Shell shell, Layout layout) {
    final switch (shell) {
        case Shell.tower:
        case Shell.paired:
            return Stair.walled(layout);
        case Shell.hidden:
            return Stair.bare();
        case Shell.spiral:
            return Stair.open(&GRAND, SPIRAL_HALF, layout);
        case Shell.hall:
            return Stair.open(&IMPERIAL, BROAD_HALF, layout);
    }
}

Box square(int half, Span z) {
    return boxOf(centered(half), centered(half), z);
}

Span riseOf(Layout layout) {
    return Span(layout.base, layout.base + layout.top);
}

Span roomOf(Layout layout) {
    return Span(layout.base + 1, layout.base + layout.top - 1);
}

void windows(Turtle tower, Span z, Rhythm rows, ref const Materials materials) {
    foreach (run; GLASS) {
        tower.paint(materials.window, boxOf(at(-HALF_WIDTH), run, z), rows);
        tower.paint(materials.window, boxOf(at(HALF_WIDTH - 1), run, z), rows);
        tower.paint(materials.window, boxOf(run, at(-HALF_WIDTH), z), rows);
        tower.paint(materials.window, boxOf(run, at(HALF_WIDTH - 1), z), rows);
    }
}

void shell(Turtle tower, Palette palette, Layout layout, ref const Materials materials) {
    int base = layout.base;
    int top = layout.top;
    int flip = layout.flip;
    tower.paint(palette.wall, square(HALF_WIDTH, riseOf(layout)));
    tower.paint(palette.trim, square(HALF_WIDTH, riseOf(layout)), Rhythm(STORY, floorMod(base, STORY), 1));
    windows(tower, Span(base + 1, base + flip), Rhythm(STORY, floorMod(base + 1, STORY), 2), materials);
    windows(tower, Span(base + flip + 1, base + top - 1), Rhythm(STORY, floorMod(base + top - 2, STORY), 2), materials);
    tower.paint(Material.none, square(INNER, roomOf(layout)));
    floors(tower, palette.floor, INNER, layout);
}

void floors(Turtle tower, Material material, int half, Layout layout) {
    tower.paint(material, square(half, at(layout.base)));
    tower.paint(material, square(half, at(layout.base + layout.top)));
}

void deck(Turtle tower, Palette palette, int half, Layout layout) {
    tower.paint(Material.none, square(half, roomOf(layout)));
    floors(tower, palette.floor, half, layout);
}

struct Core {
    Material wall;
    Material band;
}

void coreHalf(Turtle tower, Core core, Half half, Layout layout) {
    tower.paint(core.wall, boxOf(CORE, CORE, half.z));
    tower.paint(core.band, boxOf(CORE, CORE, roomsOf(half)), Rhythm(TIGHT.period, floorMod(layout.base + TIGHT.period / 2, TIGHT.period), 1));
}

void core(Turtle tower, Core lower, Core upper, Layout layout) {
    coreHalf(tower, lower, lowerHalf(layout), layout);
    coreHalf(tower, upper, upperHalf(layout), layout);
}

Material lightIn(Shell kind, Dress dress, ref const Materials materials) {
    if (kind == Shell.paired && dress == Dress.trunk) {
        return materials.glowmoss;
    } else {
        return materials.light;
    }
}

Material landingOf(Shell kind, Dress dress, Palette palette, ref const Materials materials) {
    if (kind == Shell.hidden || (kind == Shell.paired && dress == Dress.trunk)) {
        return palette.floor;
    } else {
        return materials.landing;
    }
}

void ring(Turtle tower, Material material, int half, Span z, Rhythm rows) {
    Span across = centered(half);
    foreach (box; rimBoxes(across, across, z)) {
        tower.paint(material, box, rows);
    }
}

enum Center : ubyte {
    column,
    open,
}

Center centerOf(Turtle site) {
    if (mixed(site.probeHash(SitePart.vertex), CENTER_SALT) % 2 == 0) {
        return Center.column;
    } else {
        return Center.open;
    }
}

void spiral(Turtle tower, Palette palette, Layout layout, Reach reach, Center center, Material light) {
    tower.paint(Material.none, square(SPIRAL_HALF, roomOf(layout)));
    final switch (center) {
        case Center.column:
            tower.fill(palette.wall, square(COLUMN_HALF, Span(reach.below.low, reach.above.high)));
            ring(tower, light, COLUMN_HALF, roomOf(layout), Rhythm(COLUMN_LAMP_EVERY, floorMod(layout.base + COLUMN_LAMP_EVERY / 2, COLUMN_LAMP_EVERY), 1));
            break;
        case Center.open:
            break;
    }
}

void treadLamps(Turtle tower, Layout layout, Material light) {
    foreach (x; TREAD_CORNERS) {
        foreach (y; TREAD_CORNERS) {
            tower.replace(light, boxOf(at(x), at(y), roomOf(layout)));
        }
    }
}

void post(Turtle tower, Palette palette, int x, int y, Layout layout, ref const Materials materials) {
    tower.paint(palette.trim, boxOf(at(x), at(y), riseOf(layout)));
    tower.paint(materials.light, boxOf(at(x), at(y), roomOf(layout)), Rhythm(PILLAR_LAMP_EVERY, floorMod(layout.base + PILLAR_LAMP_EVERY / 2, PILLAR_LAMP_EVERY), 1));
}

double spreadFor(ref const Connection how) {
    if (how.pick == StylePick.forced && how.style.isArched()) {
        return FLIGHT_SPREAD;
    } else {
        return 0;
    }
}

int risingOf(End end) {
    final switch (end) {
        case End.lower:
            return 1;
        case End.upper:
            return -1;
    }
}

Span upward(int level, End end, int from, int to) {
    return risenSpan(level, risingOf(end), from, to);
}

void fitDoor(Turtle door, Doorstep step, Material landing) {
    door.paint(Material.none, boxOf(at(-step.wall), DOOR, risenSpan(step.level, step.rising, 1, DOOR_TOP)));
    layDoorstep(door, step, landing);
}

void cutPath(Turtle door, Doorstep step) {
    if (riseBeside(door, step, APRON) > 0) {
        layDoorstep(door, step, besideDoor(door, step, APRON).surface().soil);
    }
}

void footing(Turtle tower, Material material, int half, int level, End end, int raised) {
    tower.fill(material, square(half, upward(level, end, -(half + APRON + raised), -1)));
}

Layout layoutOf(Turtle site, ref const Risen risen, int upper, int lower) {
    int length = risen.edges * site.edgeCells();
    Drawing foot = towerOf(site, risen).openPen();
    int base = cellFrom(0, 1, surfaceCell(foot.relief())) + lower;
    int top = cellFrom(length, -1, surfaceCell(foot.forward(length).relief())) - upper - base;
    return Layout(base, top, length - risen.balance - base - 1, lower, upper);
}

void slits(Turtle tower, Span z, Rhythm rows, ref const Materials materials) {
    foreach (run; SLITS) {
        tower.paint(materials.window, boxOf(at(-BROAD_HALF), run, z), rows);
        tower.paint(materials.window, boxOf(at(BROAD_HALF - 1), run, z), rows);
        tower.paint(materials.window, boxOf(run, at(-BROAD_HALF), z), rows);
        tower.paint(materials.window, boxOf(run, at(BROAD_HALF - 1), z), rows);
    }
}

void hall(Turtle tower, Palette palette, Layout layout, ref const Materials materials) {
    int base = layout.base;
    int top = layout.top;
    int flip = layout.flip;
    tower.paint(palette.wall, square(BROAD_HALF, riseOf(layout)));
    tower.paint(palette.trim, square(BROAD_HALF, riseOf(layout)), Rhythm(SLIT_EVERY, floorMod(base, SLIT_EVERY), 1));
    slits(tower, Span(base + 1, base + flip), Rhythm(SLIT_EVERY, floorMod(base + 2, SLIT_EVERY), SLIT_HEIGHT), materials);
    slits(tower, Span(base + flip + 1, base + top - 1), Rhythm(SLIT_EVERY, floorMod(base + top - 1 - SLIT_HEIGHT, SLIT_EVERY), SLIT_HEIGHT), materials);
    deck(tower, palette, BROAD_HALF - 1, layout);
    foreach (x; HALL_PILLAR_X) {
        foreach (y; HALL_PILLAR_Y) {
            post(tower, palette, x, y, layout, materials);
        }
    }
}

Half lowerHalf(Layout layout) {
    return Half(Span(layout.base, layout.base + layout.flip), layout.base, End.lower);
}

Half upperHalf(Layout layout) {
    return Half(Span(layout.base + layout.flip + 1, layout.base + layout.top), layout.base + layout.top, End.upper);
}

void dress(Turtle tower, Dress dress, Palette palette, Half half, ref const Materials materials) {
    final switch (dress) {
        case Dress.masonry:
            tower.paint(palette.wall, square(HALF_WIDTH, half.z));
            tower.paint(palette.trim, square(HALF_WIDTH, half.z), band(half, 0, 1));
            windows(tower, roomsOf(half), band(half, 1, 2), materials);
            break;
        case Dress.trunk:
            boughs(tower, half, materials.tree);
            trunk(tower, half, materials.tree);
            lampsInside(tower, half, materials.glowmoss);
            break;
        case Dress.stairwell:
            tower.paint(palette.wall, square(HALF_WIDTH, half.z));
            tower.paint(palette.trim, square(HALF_WIDTH, half.z), band(half, STORY - 1, 1));
            break;
        case Dress.shelves:
            tower.paint(palette.wall, square(HALF_WIDTH, half.z));
            tower.paint(palette.trim, square(HALF_WIDTH, half.z), band(half, 1, 2));
            break;
    }
}

void paired(Turtle tower, Ends ends, Palette lower, Palette upper, Layout layout, ref const Materials materials) {
    dress(tower, ends.lower, lower, lowerHalf(layout), materials);
    dress(tower, ends.upper, upper, upperHalf(layout), materials);
    tower.paint(Material.none, square(INNER, roomOf(layout)));
    tower.paint(lower.floor, square(INNER, at(layout.base)));
    tower.paint(upper.floor, square(INNER, at(layout.base + layout.top)));
}

Palette dressedIn(Dress dress, Palette masonry, ref const Materials materials) {
    final switch (dress) {
        case Dress.masonry:
            return masonry;
        case Dress.trunk:
            return materials.trunk;
        case Dress.stairwell:
            return materials.stairwell;
        case Dress.shelves:
            return materials.shelves;
    }
}

int firstPastFlip(Layout layout, int layer, int period) {
    return layout.flip + 1 + floorMod(layer - layout.flip - 1, period);
}

int lastBeforeFlip(Layout layout, int layer, int period) {
    return layout.flip - floorMod(layout.flip - layer, period);
}

void climb(Turtle tower, Stair stair, Material lower, Material upper, Layout layout, Span treads) {
    int base = layout.base;
    int period = stair.course.period;
    foreach (position; 0 .. period) {
        const(Step)* step = &stair.course.steps[position];
        int below = position - stair.phase;
        int above = below + stair.gap;
        int last = lastBeforeFlip(layout, below, period);
        int first = firstPastFlip(layout, above, period);
        foreach (part; step.parts[0 .. step.partCount]) {
            if (base + last >= treads.low) {
                tower.paint(lower, boxOf(part.x, part.y, Span(treads.low, base + last)), Rhythm(period, floorMod(base + below - 1, period), 2));
            }
            if (base + first <= treads.high) {
                tower.paint(upper, boxOf(part.x, part.y, Span(base + first, treads.high)), Rhythm(period, floorMod(base + above, period), 2));
            }
        }
    }
}

void windOn(Turtle tower, Stair stair, Material lower, Material upper, Layout layout, Reach reach) {
    int base = layout.base;
    int period = stair.course.period;
    foreach (position; 0 .. period) {
        const(Step)* step = &stair.course.steps[position];
        int below = position - stair.phase;
        int above = below + stair.gap;
        foreach (part; step.parts[0 .. step.partCount]) {
            tower.fill(lower, boxOf(part.x, part.y, reach.below), Rhythm(period, floorMod(base + below - 1, period), 2));
            tower.fill(upper, boxOf(part.x, part.y, reach.above), Rhythm(period, floorMod(base + above, period), 2));
        }
    }
}

struct Landfall {
    int position;
    int gate;
    Turtle door;
}

Turtle facing(Turtle tower, Gate gate) {
    Turtle door = tower;
    foreach (_; 0 .. quartersOf(gate)) {
        door = door.rollRight();
    }
    return door;
}

Landfall lowerLandfall(Turtle tower, Stair stair) {
    int position = stair.positionBelow(0);
    int gate = position;
    while (stair.course.stepAt(gate).gate == Gate.none) {
        gate -= 1;
    }
    return Landfall(position, gate, facing(tower, stair.course.stepAt(gate).gate));
}

Landfall upperLandfall(Turtle tower, Stair stair, Layout layout) {
    int position = stair.positionAbove(layout.top);
    int gate = position;
    while (stair.course.stepAt(gate).gate == Gate.none) {
        gate += 1;
    }
    return Landfall(position, gate, facing(tower, stair.course.stepAt(gate).gate));
}

void walkOn(Turtle tower, ref const Step step, int z) {
    foreach (at; step.walk[0 .. step.walkCount]) {
        tower.stop(at.x, at.y, z);
    }
}

void walkBack(Turtle tower, ref const Step step, int z) {
    foreach_reverse (at; step.walk[0 .. step.walkCount]) {
        tower.stop(at.x, at.y, z);
    }
}

void stopAt(Turtle tower, Offset at, int z) {
    tower.stop(at.x, at.y, z);
}

int highestBelow(Layout layout) {
    return layout.flip - FLIP_SLACK;
}

int firstAbove(Stair stair, Layout layout) {
    return firstPastFlip(layout, highestBelow(layout) + 1 + stair.gap, stair.course.period);
}

int lowestReturn(Stair stair, Layout layout) {
    final switch (stair.crossing) {
        case Crossing.leap:
            return layout.flip + FLIP_SLACK + 1;
        case Crossing.tunnel:
            return firstAbove(stair, layout) + 1;
    }
}

int resumedBelow(Stair stair, Layout layout) {
    final switch (stair.crossing) {
        case Crossing.leap:
            return lastBeforeFlip(layout, layout.flip + FLIP_SLACK - stair.gap, stair.course.period);
        case Crossing.tunnel:
            return highestBelow(layout) - 1;
    }
}

void route(Turtle tower, Stair stair, Layout layout, Lands outside) {
    const(Course)* course = stair.course;
    int base = layout.base;
    int top = layout.top;
    Landfall start = lowerLandfall(tower, stair);
    start.door.stop(-stair.half - DOOR_STAND, 0, base + 1 + outside.rises[End.lower]);
    int entry = base + 1 - outside.sunkPast(End.lower, start.position - start.gate);
    start.door.stop(DOOR_STAND - stair.half, 0, base + 1 + outside.rises[End.lower]);
    stopAt(tower, course.stepAt(start.gate).departure(), entry);
    foreach (position; start.gate + 1 .. start.position + 1) {
        walkOn(tower, course.stepAt(position), base + 1 - outside.sunkPast(End.lower, start.position - position));
    }
    foreach (layer; 1 .. highestBelow(layout) + 1) {
        walkOn(tower, course.stepAt(stair.positionBelow(layer)), base + layer + 1);
    }
    foreach (layer; firstAbove(stair, layout) .. top + 1) {
        walkOn(tower, course.stepAt(stair.positionAbove(layer)), base + layer);
    }
    Landfall end = upperLandfall(tower, stair, layout);
    foreach (position; end.position + 1 .. end.gate) {
        walkOn(tower, course.stepAt(position), base + top + outside.sunkPast(End.upper, position - end.position));
    }
    int exit = base + top + outside.sunkPast(End.upper, end.gate - end.position);
    if (end.gate != end.position) {
        stopAt(tower, course.stepAt(end.gate).arrival(), exit);
    }
    end.door.stop(DOOR_STAND - stair.half, 0, base + top - outside.rises[End.upper]);
    end.door.stop(-stair.half - OUTSIDE_STAND, 0, base + top - outside.rises[End.upper]);
}

void routeBack(Turtle tower, Stair stair, Layout layout, Lands outside) {
    const(Course)* course = stair.course;
    int base = layout.base;
    int top = layout.top;
    Landfall end = upperLandfall(tower, stair, layout);
    int exit = base + top + outside.sunkPast(End.upper, end.gate - end.position);
    end.door.stop(DOOR_STAND - stair.half, 0, base + top - outside.rises[End.upper]);
    if (end.gate != end.position) {
        stopAt(tower, course.stepAt(end.gate).arrival(), exit);
    }
    foreach_reverse (position; end.position + 1 .. end.gate) {
        walkBack(tower, course.stepAt(position), base + top + outside.sunkPast(End.upper, position - end.position));
    }
    int lowest = lowestReturn(stair, layout);
    foreach_reverse (layer; lowest .. top + 1) {
        walkBack(tower, course.stepAt(stair.positionAbove(layer)), base + layer);
    }
    foreach_reverse (layer; 1 .. resumedBelow(stair, layout) + 1) {
        walkBack(tower, course.stepAt(stair.positionBelow(layer)), base + layer + 1);
    }
    Landfall start = lowerLandfall(tower, stair);
    foreach_reverse (position; start.gate + 1 .. start.position + 1) {
        walkBack(tower, course.stepAt(position), base + 1 - outside.sunkPast(End.lower, start.position - position));
    }
    int entry = base + 1 - outside.sunkPast(End.lower, start.position - start.gate);
    stopAt(tower, course.stepAt(start.gate).departure(), entry);
    start.door.stop(DOOR_STAND - stair.half, 0, base + 1 + outside.rises[End.lower]);
    start.door.stop(-stair.half - DOOR_STAND, 0, base + 1 + outside.rises[End.lower]);
}

Ground groundOf(KindTag tag, ref const Materials materials) {
    const(Ground)[] grounds = materials.grounds.slice();
    size_t index = 0;
    while (index < grounds.length && !(tag.exists && grounds[index].tag == tag)) {
        index += 1;
    }
    if (index < grounds.length) {
        return grounds[index];
    } else {
        return Ground(KindTag.init, OPEN_GROUND, Bridge.built);
    }
}

Style chosenStyle(Turtle site, ref const Risen risen, KindTag upperTag, Connection how) {
    if (how.pick == StylePick.forced) {
        return how.style;
    } else {
        return rolledStyle(site, risen, upperTag, *how.materials);
    }
}

Style rolledStyle(Turtle site, ref const Risen risen, KindTag upperTag, ref const Materials materials) {
    return styleOf(risen.lower, upperTag, site.probeHash(SitePart.vertex), materials);
}

bool probeUnderFlight(Turtle corner, ref const Risen risen, ref const Materials materials) {
    if (!risen.hasRisen) {
        return false;
    } else {
        Turtle foot = Turtle(corner.api, risen.foot);
        if (!rolledStyle(foot, risen, risen.tag, materials).isArched()) {
            return false;
        } else {
            ulong vertex = corner.probeHash(SitePart.vertex);
            Turtle[CORNER_WAYS] ways = aroundCorner(foot);
            uint corners = CORNER_WAYS * cast(uint)(FLIGHT_SPREAD * risen.edges);
            uint index = 0;
            while (index < corners && ways[index % CORNER_WAYS].forward(1 + index / CORNER_WAYS).probeHash(SitePart.vertex) != vertex) {
                index += 1;
            }
            return index < corners;
        }
    }
}

bool probeTakenAlong(Turtle way, int edges, int lowerEdges, int upperEdges) {
    Turtle over = laidFlat(upright(way).forward(edges));
    int under = 1;
    while (under <= lowerEdges && !way.forward(under).probeLowerTaken()) {
        under += 1;
    }
    int above = 1;
    while (under > lowerEdges && above <= upperEdges && !probeBuilt(over.forward(above))) {
        above += 1;
    }
    return under <= lowerEdges || above <= upperEdges;
}

bool isRivalAt(Turtle foot, KindTag ground, ulong own, ref const Materials materials) {
    KindTag rising = foot.probeLowerRising();
    ulong vertex = foot.probeHash(SitePart.vertex);
    return rising.exists && vertex < own && styleOf(ground, rising, vertex, materials).isArched();
}

bool hasRivalAlong(Turtle way, int reach, KindTag ground, ulong own, ref const Materials materials) {
    int away = 1;
    while (away <= reach && !isRivalAt(way.forward(away), ground, own, materials)) {
        away += 1;
    }
    return away <= reach;
}

bool isCrossed(Turtle way, int edges, int length, KindTag ground, ref const Materials materials) {
    ulong own = way.probeHash(SitePart.vertex);
    int reach = cast(int)(FLIGHT_SPREAD * edges);
    int along = 0;
    bool crossed = hasRivalAlong(way, length + reach, ground, own, materials);
    while (along <= length && !crossed) {
        Turtle over = way.forward(along);
        crossed = hasRivalAlong(over.left(), reach, ground, own, materials) || hasRivalAlong(over.right(), reach, ground, own, materials);
        along += 1;
    }
    return crossed;
}

bool hasRoomToClimb(Layout layout) {
    return layout.flip >= 1 && layout.flip <= layout.top - 2;
}

void connect(Turtle site, ref const Risen risen, KindTag upperTag, Connection how) {
    Ground upper = groundOf(upperTag, *how.materials);
    Ground lower = groundOf(risen.lower, *how.materials);
    Connection chosen = how;
    if (upper.bridge == Bridge.hidden) {
        chosen = Connection.forced(Style.hidden, how.routing, how.materials);
    }
    if (upper.bridge != Bridge.none && lower.bridge == Bridge.built) {
        Layout layout = layoutOf(site, risen, upper.level + upper.above, lower.level + lower.leaving);
        if (hasRoomToClimb(layout)) {
            bridge(site, risen, upperTag, chosen, layout, Ends(lower.dress, upper.dress));
        }
    }
}

void footTile(const(Api)* api, Site foot, const(Risen)* risen, const(void)* data) {
    connect(Turtle(api, foot), *risen, risen.tag, dataOf!Connection(data));
}

Turtle towerOf(Turtle site, ref const Risen risen) {
    return reversed(upright(site).forward(risen.edges)).rollRight();
}

bool probeHeldAlong(Turtle way, ref const Risen risen, StylePick pick, int lowerEdges, int upperEdges, ref const Materials materials) {
    return pick == StylePick.rolled && (probeTakenAlong(way, risen.edges, lowerEdges, upperEdges) || isCrossed(way, risen.edges, lowerEdges, risen.lower, materials));
}

bool probeSweepAlong(Turtle way, ref const Risen risen, StylePick pick, Palette palette, const(Material)[] bands, ref const Materials materials, ref Sweeps sweeps, ref Gaps gaps) {
    int plane = risen.edges * way.edgeCells();
    int least = leastEdgesPast(upright(way), plane);
    if (probeHeldAlong(way, risen, pick, least, least, materials)) {
        return false;
    } else {
        sweeps.clear();
        gaps.clear();
        sweepsOf(upright(way), plane, materials.sea, sweeps);
        return sweeps.isLanded() && !probeHeldAlong(way, risen, pick, sweeps.lower.edgesPast(), sweeps.upper.edgesPast(), materials) && isKnownThrough(palette, bands, sweeps, gaps);
    }
}

bool probeSweeps(Turtle site, ref const Risen risen, StylePick pick, Palette palette, const(Material)[] bands, ref const Materials materials, ref Sweeps sweeps, ref Gaps gaps) {
    Turtle[CORNER_WAYS] ways = aroundCorner(laidFlat(towerOf(site, risen)));
    uint index = 0;
    while (index < CORNER_WAYS && !probeSweepAlong(ways[index], risen, pick, palette, bands, materials, sweeps, gaps)) {
        index += 1;
    }
    return index < CORNER_WAYS;
}

void bridge(Turtle site, ref const Risen risen, KindTag upperTag, Connection how, Layout layout, Ends ends) {
    Style style = chosenStyle(site, risen, upperTag, how);
    const(Materials)* materials = how.materials;
    Palette palette = materials.palettes.slice()[site.pick(materials.palettes.count)];
    final switch (style) {
        case Style.tower:
            climbingBridge(site, risen, Shell.tower, palette, how, layout, ends);
            break;
        case Style.spiral:
            climbingBridge(site, risen, Shell.spiral, palette, how, layout, ends);
            break;
        case Style.hall:
            climbingBridge(site, risen, Shell.hall, palette, how, layout, ends);
            break;
        case Style.hidden:
            climbingBridge(site, risen, Shell.hidden, materials.hidden, how, layout, ends);
            break;
        case Style.paired:
            climbingBridge(site, risen, Shell.paired, palette, how, layout, ends);
            break;
        case Style.straight:
            archedBridge(site, risen, palette, null, how, layout, ends);
            break;
        case Style.rainbow:
            archedBridge(site, risen, materials.rainbow, materials.bands[], how, layout, ends);
            break;
    }
}

void archedBridge(Turtle site, ref const Risen risen, Palette palette, const(Material)[] bands, Connection how, Layout layout, Ends ends) {
    Sweeps sweeps;
    Gaps gaps;
    if (probeSweeps(site, risen, how.pick, palette, bands, *how.materials, sweeps, gaps)) {
        sweep(palette, bands, sweeps, gaps, how.routing, *how.materials);
    } else {
        climbingBridge(site, risen, Shell.spiral, how.materials.palettes.slice()[site.pick(how.materials.palettes.count)], how, layout, ends);
    }
    sweeps.release();
    gaps.release();
}

Doorstep doorstepAt(ref const Stair stair, ref const Layout layout, End end, int plane, Cover how) {
    final switch (end) {
        case End.lower:
            return Doorstep(stair.half, APRON_WIDTH, layout.base, risingOf(end), 0, DOOR_TOP, APRON, how, layout.raisedAt(end));
        case End.upper:
            return Doorstep(stair.half, APRON_WIDTH, layout.base + layout.top, risingOf(end), plane, DOOR_TOP, APRON, how, layout.raisedAt(end));
    }
}

struct Reach {
    Span below;
    Span above;
}

struct Seated {
    Turtle tower;
    Layout layout;
    Stair stair;

    int lowestLand(End end, int plane) const {
        Doorstep step = doorstepAt(stair, layout, end, plane, Cover.over);
        Turtle side = tower;
        int lowest = 0;
        foreach (_; 0 .. QUARTERS) {
            Drawing lane = besideDoor(side, step, LANE_AWAY);
            lowest = lowerOf(lowest, riseUnder(step, lane));
            lowest = lowerOf(lowest, riseUnder(step, lane.turn(QUARTER_TURN, 0).forward(LANE_ASIDE)));
            side = side.rollRight();
        }
        return higherOf(lowest - INTO_LAND, -tower.edgeCells());
    }

    Reach reachOf(int plane) const {
        int foot = layout.base;
        int head = layout.base + layout.top;
        return Reach(Span(foot + lowestLand(End.lower, plane), foot), Span(head, head - lowestLand(End.upper, plane)));
    }

    Turtle doorAt(End end) const {
        final switch (end) {
            case End.lower:
                return lowerLandfall(cast(Turtle) tower, stair).door;
            case End.upper:
                return upperLandfall(cast(Turtle) tower, stair, layout).door;
        }
    }

    int landBefore(End end, int plane) const {
        Turtle door = doorAt(end);
        Doorstep step = doorstepAt(stair, layout, end, plane, Cover.over);
        int highest = int.min;
        foreach (_; 0 .. openSides()) {
            foreach (away; FRONTS) {
                highest = higherOf(highest, riseBeside(door, step, away));
            }
            door = door.rollRight();
        }
        return highest;
    }

    int outsideRise(End end, int plane) const {
        if (stair.course is &GRAND) {
            Doorstep step = doorstepAt(stair, layout, end, plane, Cover.over);
            return riseBeside(doorAt(end), step, 1);
        } else {
            return 0;
        }
    }

    uint openSides() const {
        if (stair.course is &GRAND) {
            return QUARTERS;
        } else {
            return 1;
        }
    }

    Lands landsBefore(int plane) const {
        Lands lands;
        foreach (end; ENDS) {
            lands.rises[end] = landBefore(end, plane);
        }
        return lands;
    }
}

struct Lands {
    int[End.max + 1] rises;

    int sunkPast(End end, int steps) const {
        return clamped(-rises[end], 0, steps);
    }

    int cost() const {
        int total = 0;
        foreach (rise; rises) {
            total += apart(rise, 0);
            if (rise > 0) {
                total += BURIED_COST * rise;
            }
        }
        return total;
    }
}

Layout raisedBy(Layout layout, int below, int above) {
    Layout made = layout;
    made.base += below;
    made.top -= below + above;
    made.flip -= below;
    return made;
}

bool isOnSameWalls(ref const Seated one, ref const Seated other) {
    Turtle tower = cast(Turtle) one.tower;
    return one.stair.course.stepAt(lowerLandfall(tower, one.stair).gate).gate == other.stair.course.stepAt(lowerLandfall(tower, other.stair).gate).gate && one.stair.course.stepAt(upperLandfall(tower, one.stair, one.layout).gate).gate == other.stair.course.stepAt(upperLandfall(tower, other.stair, other.layout).gate).gate;
}

Seated raisedOver(ref const Seated seated, Shell kind, Lands lands) {
    int below = clamped(lands.rises[End.lower], 0, MOST_RAISED);
    int above = clamped(lands.rises[End.upper], 0, MOST_RAISED);
    Seated plain = cast(Seated) seated;
    Seated best = plain;
    int least = int.max;
    if (below > 0 || above > 0) {
        foreach (more; 0 .. RAISED_FURTHER * RAISED_FURTHER) {
            int moreBelow = more % RAISED_FURTHER;
            int moreAbove = more / RAISED_FURTHER;
            Layout raised = raisedBy(plain.layout, below + moreBelow, above + moreAbove);
            if (moreBelow + moreAbove < least && hasRoomToClimb(raised)) {
                Seated tried = Seated(plain.tower, raised, stairOf(kind, raised));
                if (kind == Shell.spiral || isOnSameWalls(plain, tried)) {
                    least = moreBelow + moreAbove;
                    best = tried;
                }
            }
        }
    }
    return best;
}

Seated seatedOn(Turtle upright_, Shell kind, Layout layout, int plane) {
    Seated best;
    int least = int.max;
    Turtle tower = upright_;
    foreach (_; 0 .. QUARTERS) {
        void consider(Seated seated, Lands lands) {
            int cost = lands.cost() + apart(seated.outsideRise(End.lower, plane), 0) + apart(seated.outsideRise(End.upper, plane), 0);
            if (cost < least) {
                least = cost;
                best = seated;
            }
        }
        Seated plain = Seated(tower, layout, stairOf(kind, layout));
        Lands lands = plain.landsBefore(plane);
        consider(plain, lands);
        Seated lifted = raisedOver(plain, kind, lands);
        if (lifted.layout != layout) {
            consider(lifted, lifted.landsBefore(plane));
        }
        tower = tower.rollRight();
    }
    return best;
}

void climbingBridge(Turtle site, ref const Risen risen, Shell kind, Palette chosen, Connection how, Layout measured, Ends ends) {
    const(Materials)* materials = how.materials;
    Palette palette = chosen;
    Palette above = palette;
    if (kind == Shell.paired) {
        above = dressedIn(ends.upper, materials.palettes.slice()[site.pick(materials.palettes.count)], *materials);
        palette = dressedIn(ends.lower, palette, *materials);
    }
    int plane = risen.edges * site.edgeCells();
    Seated seated = seatedOn(towerOf(site, risen), kind, measured, plane);
    Turtle tower = seated.tower;
    Layout layout = seated.layout;
    Stair stair = seated.stair;
    Center center = centerOf(site);
    if (plane < layout.base + layout.top) {
        tower.paint(Material.none, square(stair.half, Span(plane, layout.base + layout.top - 1)));
    }
    final switch (kind) {
        case Shell.tower:
            shell(tower, palette, layout, *materials);
            break;
        case Shell.spiral:
            Reach reach = seated.reachOf(plane);
            spiral(tower, palette, layout, reach, center, materials.light);
            windOn(tower, stair, palette.floor, above.floor, layout, reach);
            break;
        case Shell.hall:
            hall(tower, palette, layout, *materials);
            break;
        case Shell.hidden:
            tower.paint(palette.wall, square(stair.half, roomOf(layout)));
            tower.paint(Material.none, square(stair.half - 1, roomOf(layout)));
            tower.fill(palette.floor, square(stair.half, at(layout.base)));
            tower.fill(palette.floor, square(stair.half, at(layout.base + layout.top)));
            break;
        case Shell.paired:
            paired(tower, ends, palette, above, layout, *materials);
            break;
    }
    Span treads = riseOf(layout);
    Cover landingCover = Cover.over;
    if (kind == Shell.hidden || kind == Shell.spiral) {
        treads = roomOf(layout);
    }
    if (kind == Shell.hidden) {
        landingCover = Cover.intoAir;
    }
    climb(tower, stair, palette.floor, above.floor, layout, treads);
    if (kind == Shell.hidden) {
        core(tower, Core(palette.trim, palette.trim), Core(palette.trim, palette.trim), layout);
    } else if (stair.course is &TIGHT) {
        core(tower, Core(palette.wall, lightIn(kind, ends.lower, *materials)), Core(above.wall, lightIn(kind, ends.upper, *materials)), layout);
    } else if (kind == Shell.spiral && center == Center.open) {
        treadLamps(tower, layout, materials.light);
    }
    Turtle lowerDoor = seated.doorAt(End.lower);
    Turtle upperDoor = seated.doorAt(End.upper);
    Doorstep lowerStep = doorstepAt(stair, layout, End.lower, plane, landingCover);
    Doorstep upperStep = doorstepAt(stair, layout, End.upper, plane, landingCover);
    if (kind == Shell.spiral) {
        cutPath(lowerDoor, lowerStep);
        cutPath(upperDoor, upperStep);
    } else {
        footing(tower, palette.wall, stair.half, layout.base, End.lower, layout.base - measured.base);
        footing(tower, above.wall, stair.half, layout.base + layout.top, End.upper, measured.base + measured.top - layout.base - layout.top);
        fitDoor(lowerDoor, lowerStep, landingOf(kind, ends.lower, palette, *materials));
        fitDoor(upperDoor, upperStep, landingOf(kind, ends.upper, above, *materials));
    }
    if (how.routing != Routing.unrouted) {
        Lands outside;
        foreach (end; ENDS) {
            outside.rises[end] = seated.outsideRise(end, plane);
        }
        route(tower, stair, layout, outside);
        if (how.routing == Routing.roundTrip) {
            routeBack(tower, stair, layout, outside);
        }
    }
}
