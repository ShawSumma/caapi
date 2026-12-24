module plugins.buildings.building;

import contract.binding : List;
import contract.flags : Flags;
import contract.material : Material;
import contract.site : Box, Rhythm, Span;
import plugins.turtle.turtle : Along, SIDES, Side, Turtle, boxOf, floorDiv, higherOf, lowerOf, middleCell, mixed, upright, width;

enum size_t MOST_PALETTES = 16;
enum size_t MOST_SHOPS = 16;
enum size_t MOST_TIERS = 8;
enum size_t MOST_BOXES = 32;
enum int DOOR_TOP = 3;
enum int DOOR_WIDTH = 2;
enum int PIER_SPACING = 3;
enum int ANTENNA = 6;
enum int MAST_RISE = 4;
enum int MAST_SPACING = 3;
enum int CHIMNEY = 3;
enum int LEAST_PAD = 6;
enum int CORE_WIDTH = 5;
enum int WALKWAY = 2;
enum int SECOND_LANE = 3;
enum int STAIRWELL_ROOM = 4;
enum int DESK_CLEAR = 2;
enum int DESK_SPACING = 3;
enum int ROAD_STOP = 3;
enum int SIDEWALK_STOP = 2;
enum int PODIUM_STORIES = 3;
enum int SILL = 2;
enum int SHELF_HEIGHT = 3;
enum int SHELF_SPACING = 3;
enum int BACK_ROOM = 4;
enum int BAY_HALF = 1;
enum int ESCAPE_LENGTH = 4;
enum ulong SHOP_SALT = 0x53484F50;
enum ulong FRONT_SALT = 0x46524F4E;

enum Stacking : ubyte {
    topmost,
    covered,
}

struct Palette {
    Material wall;
    Material trim;
    Material floor;
    Material band;
    Material roof;
}

struct Shop {
    Material counter;
    Material goods;
    Material others;
    Material awning;
}

enum Form : ubyte {
    brownstone,
    civic,
    deco,
    glass,
    modern,
    rowhouse,
    tenement,
    warehouse,
}

struct Traits {
    Form form;
    int storiesAbove;
    int storiesBelow;
    int story;
    uint halvesPercent;
    uint quartersPercent;
    uint yardPercent;
    Material roof;
    List!(Palette, MOST_PALETTES) palettes;

    Span stories() const {
        return Span(storiesAbove, storiesBelow);
    }
}

struct Materials {
    Material window;
    Material pad;
    Material marking;
    Material tankLeg;
    Material tank;
    Material lawn;
    Material leaves;
    Material trunk;
    Material lamp;
    Material escape;
    Material desk;
    List!(Shop, MOST_SHOPS) shops;
}

struct Plot {
    Span x;
    Span y;
    Side front;
    Flags!Side joined;
}

struct Spec {
    int stories;
    int story;
    Palette palette;
    Plot plot;
    ulong seed;
    int routeStories;
    const(Materials)* materials;

    int top() const {
        return stories * story;
    }
}

struct Tier {
    int low;
    int high;
    int shrink;
    Stacking stacking;
    int aboveShrink;

    bool hasAbove() const {
        return stacking == Stacking.covered;
    }
}

struct Part {
    Turtle tower;
    Turtle site;
    Span x;
    Span y;
    Side front;
    Flags!Side joined;
    int story;
    ulong seed;
    const(Materials)* materials;

    bool isOpen(Side side) const {
        return !joined.has(side);
    }

    Rhythm floors() const {
        return Rhythm(story, 0, 1);
    }

    Rhythm windowRows() const {
        return Rhythm(story, SILL, story - SILL - 1);
    }

    Rhythm rooms() const {
        return Rhythm(story, 1, story - 1);
    }
}

struct Tiers {
    Tier[MOST_TIERS] items;
    size_t count;

    const(Tier)[] slice() const return {
        return items[0 .. count];
    }

    Tier top() const {
        return items[count - 1];
    }
}

struct Boxes {
    Box[MOST_BOXES] items;
    size_t count;

    void add(Box box) {
        items[count] = box;
        count += 1;
    }

    const(Box)[] slice() const return {
        return items[0 .. count];
    }
}

Box footprint(ref const Part part, int shrink, int low, int high) {
    return boxOf(Span(part.x.low + shrink, part.x.high - shrink), Span(part.y.low + shrink, part.y.high - shrink), Span(low, high));
}

Span middlePair(Span span) {
    return Span(middleCell(span), middleCell(span) + 1);
}

Span widened(Span span, int cells) {
    return Span(span.low - cells, span.high + cells);
}

Span xSpan(Box box) {
    return Span(box.low.x, box.high.x);
}

Span ySpan(Box box) {
    return Span(box.low.y, box.high.y);
}

bool isEmpty(Box box) {
    return box.low.x > box.high.x || box.low.y > box.high.y;
}

Box faceOf(Box box, Side side) {
    Box face = box;
    final switch (side) {
        case Side.xLow:
            face.high.x = box.low.x;
            break;
        case Side.xHigh:
            face.low.x = box.high.x;
            break;
        case Side.yLow:
            face.high.y = box.low.y;
            break;
        case Side.yHigh:
            face.low.y = box.high.y;
            break;
    }
    return face;
}

bool isAlongY(Side side) {
    return side == Side.xLow || side == Side.xHigh;
}

size_t axisIndex(Along along) {
    final switch (along) {
        case Along.x:
            return 0;
        case Along.y:
            return 1;
    }
}

size_t alongAxis(Side side) {
    if (isAlongY(side)) {
        return 1;
    } else {
        return 0;
    }
}

Span along(Box box, Side side) {
    size_t axis = alongAxis(side);
    return Span(box.low[axis], box.high[axis]);
}

Box withAlong(Box face, Side side, Span span) {
    Box piece = face;
    size_t axis = alongAxis(side);
    piece.low[axis] = span.low;
    piece.high[axis] = span.high;
    return piece;
}

Box withHeights(Box box, int low, int high) {
    Box piece = box;
    piece.low.z = low;
    piece.high.z = high;
    return piece;
}

Box movedOut(Box face, Side side, int cells) {
    int sign = cells;
    if (side == Side.xLow || side == Side.yLow) {
        sign = -cells;
    }
    Box moved = face;
    size_t axis = 1 - alongAxis(side);
    moved.low[axis] += sign;
    moved.high[axis] += sign;
    return moved;
}

Boxes strips(Box face, int spacing) {
    size_t axis = 1;
    if (face.low.x != face.high.x) {
        axis = 0;
    }
    int first = face.low[axis];
    int last = face.high[axis];
    Boxes list;
    int cell = first;
    while (cell <= last) {
        Box strip = face;
        strip.low[axis] = cell;
        strip.high[axis] = cell;
        list.add(strip);
        cell += spacing;
    }
    if (list.items[list.count - 1].low[axis] != last) {
        Box strip = face;
        strip.low[axis] = last;
        strip.high[axis] = last;
        list.add(strip);
    }
    return list;
}

int narrowestOf(Box box) {
    return lowerOf(width(ySpan(box)), width(xSpan(box)));
}

int narrowing(Span x, Span y, int wanted, int least) {
    int room = floorDiv(lowerOf(width(y), width(x)) - least, 2);
    return higherOf(lowerOf(wanted, room), 0);
}

Part partOf(Turtle site, ref const Spec spec) {
    return Part(upright(site), site, spec.plot.x, spec.plot.y, spec.plot.front, spec.plot.joined, spec.story, spec.seed, spec.materials);
}

int coreRoom(int story) {
    return higherOf(CORE_WIDTH, story + 1) + 2;
}

int setbacks(ref const Part part, int wanted) {
    return narrowing(part.x, part.y, wanted, coreRoom(part.story));
}

Tiers tiers(ref const Spec spec, int setbacks) {
    int top = spec.top();
    int podium = PODIUM_STORIES * spec.story;
    Tiers found;
    int low = 0;
    foreach (tier; 0 .. setbacks + 1) {
        int high = top;
        if (tier < setbacks) {
            high = lowerOf(top, podium + floorDiv(floorDiv((top - podium) * (tier + 1), setbacks + 1), spec.story) * spec.story);
        }
        if (high >= low) {
            found.items[found.count] = Tier(low, high, tier);
            found.count += 1;
            low = high + 1;
        }
    }
    foreach (index; 1 .. found.count) {
        Tier* below = &found.items[index - 1];
        below.stacking = Stacking.covered;
        below.aboveShrink = found.items[index].shrink;
    }
    return found;
}

Box shell(ref const Part part, Palette palette, Tier tier) {
    Box box = footprint(part, tier.shrink, tier.low, tier.high);
    Box inside = footprint(part, tier.shrink + 1, tier.low, tier.high);
    part.tower.paint(palette.wall, box);
    if (palette.band != Material.none) {
        part.tower.paint(palette.band, box, part.floors());
    }
    part.tower.paint(palette.floor, inside, part.floors());
    part.tower.paint(Material.none, inside, part.rooms());
    return box;
}

void ring(ref const Part part, Palette palette, Tier tier) {
    int z = tier.high + 1;
    part.tower.paint(palette.trim, footprint(part, tier.shrink, z, z));
    part.tower.paint(Material.none, footprint(part, tier.shrink + 1, z, z));
}

void roof(ref const Part part, Palette palette, Material material, Tier tier) {
    part.tower.paint(material, footprint(part, tier.shrink, tier.high, tier.high));
    if (tier.hasAbove()) {
        part.tower.paint(palette.floor, footprint(part, tier.aboveShrink + 1, tier.high, tier.high));
    }
    ring(part, palette, tier);
}

void punched(ref const Part part, Palette palette, Box box, int spacing) {
    foreach (side; SIDES) {
        if (part.isOpen(side)) {
            Box face = faceOf(box, side);
            part.tower.paint(part.materials.window, face, part.windowRows());
            foreach (pier; strips(face, spacing).slice()) {
                part.tower.paint(palette.wall, pier);
            }
        }
    }
}

void masonry(ref const Part part, Palette palette, Box box) {
    punched(part, palette, box, PIER_SPACING);
}

void banded(ref const Part part, Box box, Rhythm rows) {
    foreach (side; SIDES) {
        if (part.isOpen(side)) {
            Box face = faceOf(box, side);
            Span run = along(face, side);
            part.tower.paint(part.materials.window, withAlong(face, side, Span(run.low + 1, run.high - 1)), rows);
        }
    }
}

void storefront(ref const Part part) {
    Box box = footprint(part, 0, 1, part.story - 1);
    foreach (side; SIDES) {
        if (part.isOpen(side)) {
            Box face = faceOf(box, side);
            Span run = along(face, side);
            part.tower.paint(part.materials.window, withAlong(face, side, Span(run.low + 1, run.high - 1)));
        }
    }
}

enum Front : ubyte {
    plain,
    cornice,
    bays,
    belts,
}

enum uint FRONT_COUNT = Front.max + 1;

void cornice(ref const Part part, Palette palette, Tier tier) {
    Box edge = footprint(part, tier.shrink, tier.high, tier.high + 1);
    foreach (side; SIDES) {
        if (part.isOpen(side)) {
            part.tower.paint(palette.trim, movedOut(faceOf(edge, side), side, 1));
        }
    }
}

void bays(ref const Part part, Palette palette, Tier tier) {
    Box box = movedOut(faceOf(footprint(part, 0, part.story, tier.high - 1), part.front), part.front, 1);
    int middle = middleCell(along(box, part.front));
    part.tower.paint(palette.wall, withAlong(box, part.front, widened(Span(middle, middle), BAY_HALF)));
    part.tower.paint(part.materials.window, withAlong(box, part.front, Span(middle, middle)), part.windowRows());
}

void belts(ref const Part part, Palette palette, Tier tier) {
    Box box = footprint(part, tier.shrink, part.story, tier.high - 1);
    foreach (side; SIDES) {
        if (part.isOpen(side)) {
            part.tower.paint(palette.trim, faceOf(box, side), part.floors());
        }
    }
}

void dressed(ref const Part part, Palette palette, Tier tier) {
    Front front = cast(Front)(mixed(part.seed, FRONT_SALT) % FRONT_COUNT);
    if (tier.high > part.story) {
        final switch (front) {
            case Front.plain:
                break;
            case Front.cornice:
                cornice(part, palette, tier);
                break;
            case Front.bays:
                bays(part, palette, tier);
                break;
            case Front.belts:
                belts(part, palette, tier);
                break;
        }
    }
}

void fireEscape(ref const Part part, Tier tier) {
    if (tier.high > part.story) {
        Box box = movedOut(faceOf(footprint(part, 0, part.story, tier.high - 1), part.front), part.front, 1);
        Span run = along(box, part.front);
        Span landing = Span(run.low + 1, run.low + ESCAPE_LENGTH);
        part.tower.paint(part.materials.escape, withAlong(box, part.front, landing), part.floors());
        part.tower.paint(part.materials.escape, withAlong(box, part.front, Span(landing.low, landing.low)));
    }
}

void masts(ref const Part part, Palette palette, Tier tier) {
    Box roofBox = footprint(part, tier.shrink + 1, tier.high, tier.high);
    int y = middleCell(ySpan(roofBox));
    int height = ANTENNA + MAST_RISE;
    int cell = roofBox.low.x + 1;
    while (cell <= roofBox.high.x - 1) {
        part.tower.paint(palette.trim, boxOf(Span(cell, cell), Span(y, y), Span(tier.high + 1, tier.high + height)));
        height = higherOf(height - 2, 2);
        cell += MAST_SPACING;
    }
}

void pyramid(ref const Part part, Palette palette, Tier tier) {
    int level = 1;
    Box box = footprint(part, tier.shrink + 1, tier.high + 1, tier.high + 1);
    while (!isEmpty(box)) {
        part.tower.paint(palette.trim, box);
        level += 1;
        box = footprint(part, tier.shrink + level, tier.high + level, tier.high + level);
    }
}

void helipad(ref const Part part, Palette palette, Tier tier) {
    Box roofBox = footprint(part, tier.shrink + 1, tier.high, tier.high);
    if (narrowestOf(roofBox) >= LEAST_PAD) {
        Span x = middlePair(xSpan(roofBox));
        Span y = middlePair(ySpan(roofBox));
        Span z = Span(tier.high + 1, tier.high + 1);
        part.tower.paint(part.materials.pad, boxOf(widened(x, 2), widened(y, 2), z));
        part.tower.paint(part.materials.marking, boxOf(Span(x.low - 1, x.low - 1), widened(y, 1), z));
        part.tower.paint(part.materials.marking, boxOf(Span(x.high + 1, x.high + 1), widened(y, 1), z));
        part.tower.paint(part.materials.marking, boxOf(x, y, z));
    }
}

void chimney(ref const Part part, Palette palette, Tier tier) {
    Box roofBox = footprint(part, tier.shrink + 1, tier.high, tier.high);
    int x = roofBox.high.x;
    int y = roofBox.high.y;
    part.tower.paint(palette.trim, boxOf(Span(x, x), Span(y, y), Span(tier.high + 1, tier.high + CHIMNEY)));
}

void waterTower(ref const Part part, Palette palette, Tier tier) {
    Box roofBox = footprint(part, tier.shrink, tier.high, tier.high);
    int x = roofBox.high.x - 2;
    int y = roofBox.high.y - 2;
    part.tower.paint(part.materials.tankLeg, boxOf(Span(x, x), Span(y, y), Span(tier.high + 1, tier.high + 1)));
    part.tower.paint(part.materials.tankLeg, boxOf(Span(x + 1, x + 1), Span(y + 1, y + 1), Span(tier.high + 1, tier.high + 1)));
    part.tower.paint(part.materials.tank, boxOf(Span(x, x + 1), Span(y, y + 1), Span(tier.high + 2, tier.high + 4)));
}

struct Core {
    Along along;
    int sign;
    int first;
    int across;
}

Core coreOf(ref const Part part, Box interior) {
    Along direction = Along.y;
    if (isAlongY(part.front)) {
        direction = Along.x;
    }
    size_t alongIndex = axisIndex(direction);
    size_t acrossIndex = 1 - alongIndex;
    int sign = 1;
    int first = interior.low[alongIndex];
    if (part.front == Side.xHigh || part.front == Side.yHigh) {
        sign = -1;
        first = interior.high[alongIndex];
    }
    int acrossWidth = interior.high[acrossIndex] - interior.low[acrossIndex] + 1;
    return Core(direction, sign, first, interior.low[acrossIndex] + floorDiv(acrossWidth - CORE_WIDTH, 2));
}

Box coreBox(Core core, int alongLow, int alongHigh, int acrossLow, int acrossHigh, Span z) {
    int a = core.first + core.sign * alongLow;
    int b = core.first + core.sign * alongHigh;
    Span alongSpan = Span(lowerOf(a, b), higherOf(a, b));
    Span acrossSpan = Span(core.across + acrossLow, core.across + acrossHigh);
    final switch (core.along) {
        case Along.x:
            return boxOf(alongSpan, acrossSpan, z);
        case Along.y:
            return boxOf(acrossSpan, alongSpan, z);
    }
}

void coreStairs(ref const Part part, Core core, int top, Material material) {
    int story = part.story;
    int last = top - story;
    foreach (parity; 0 .. 2) {
        int lane = SECOND_LANE * parity;
        int floor = parity * story;
        foreach (tread; 1 .. story) {
            part.tower.paint(material, coreBox(core, tread, tread, lane, lane + 1, Span(1, last - 1)), Rhythm(2 * story, floor + 1, tread));
        }
        part.tower.paint(Material.none, coreBox(core, 0, story - 1, lane, lane + 1, Span(story, last)), Rhythm(2 * story, floor + story, 1));
    }
}

int wallAlong(Core core, Box ground) {
    size_t axis = axisIndex(core.along);
    if (core.sign > 0) {
        return ground.low[axis];
    } else {
        return ground.high[axis];
    }
}

void coreDoor(ref const Part part, Core core, Box ground) {
    int wall = wallAlong(core, ground);
    Box door = coreBox(core, 0, 0, WALKWAY, WALKWAY + DOOR_WIDTH - 1, Span(1, DOOR_TOP));
    size_t axis = axisIndex(core.along);
    door.low[axis] = lowerOf(wall, wall + core.sign);
    door.high[axis] = higherOf(wall, wall + core.sign);
    part.tower.paint(Material.none, door);
}

void coreStop(ref const Part part, Core core, float alongAt, float across, float z) {
    final switch (core.along) {
        case Along.x:
            part.tower.stop(alongAt, across, z);
            break;
        case Along.y:
            part.tower.stop(across, alongAt, z);
            break;
    }
}

void coreRoute(ref const Part part, Core core, Box ground, int stories) {
    int wall = wallAlong(core, ground);
    float walkway = core.across + WALKWAY + 0.5f;
    coreStop(part, core, wall - core.sign * ROAD_STOP + 0.5f, walkway, 0);
    coreStop(part, core, wall - core.sign * SIDEWALK_STOP + 0.5f, walkway, 1);
    foreach (story; 0 .. stories) {
        int floor = story * part.story;
        float lane = core.across + SECOND_LANE * (story % 2) + 1;
        coreStop(part, core, core.first + 0.5f, walkway, floor + 1);
        coreStop(part, core, core.first + 0.5f, lane, floor + 1);
        foreach (tread; 1 .. part.story) {
            coreStop(part, core, core.first + core.sign * tread + 0.5f, lane, floor + tread + 1);
        }
        coreStop(part, core, core.first + core.sign * part.story + 0.5f, lane, floor + part.story + 1);
        coreStop(part, core, core.first + core.sign * part.story + 0.5f, walkway, floor + part.story + 1);
    }
}

void enter(ref const Part part, ref const Spec spec, Tier top) {
    Core core = coreOf(part, footprint(part, top.shrink + 1, 0, 0));
    Box ground = footprint(part, 0, 0, 0);
    coreDoor(part, core, ground);
    if (spec.stories > 1) {
        coreStairs(part, core, spec.top(), spec.palette.floor);
    }
    if (spec.routeStories > 0) {
        coreRoute(part, core, ground, spec.routeStories);
    }
}

int backOf(Core core, Box inside) {
    size_t axis = axisIndex(core.along);
    if (core.sign > 0) {
        return inside.high[axis] - core.first;
    } else {
        return core.first - inside.low[axis];
    }
}

void stairwell(ref const Part part, Tier top, Material wall) {
    Box inside = footprint(part, top.shrink + 1, 0, 0);
    Core core = coreOf(part, inside);
    size_t across = 1 - axisIndex(core.along);
    if (width(Span(inside.low[across], inside.high[across])) >= CORE_WIDTH + STAIRWELL_ROOM) {
        Span z = Span(1, top.high - 1);
        part.tower.paint(wall, coreBox(core, 0, part.story, -1, -1, z), part.rooms());
        part.tower.paint(wall, coreBox(core, 0, part.story, CORE_WIDTH, CORE_WIDTH, z), part.rooms());
    }
}

void offices(ref const Part part, Tier top) {
    Box inside = footprint(part, top.shrink + 1, 0, 0);
    Core core = coreOf(part, inside);
    size_t acrossAxis = 1 - axisIndex(core.along);
    Span wide = Span(inside.low[acrossAxis] - core.across, inside.high[acrossAxis] - core.across);
    Span z = Span(1, top.high - 1);
    int back = backOf(core, inside);
    int row = part.story + DESK_CLEAR;
    while (row < back) {
        part.tower.paint(part.materials.desk, coreBox(core, row, row, wide.low + 1, WALKWAY - DESK_CLEAR, z), Rhythm(part.story, 1, 1));
        part.tower.paint(part.materials.desk, coreBox(core, row, row, WALKWAY + 1 + DESK_CLEAR, wide.high - 1, z), Rhythm(part.story, 1, 1));
        part.tower.paint(part.materials.lamp, coreBox(core, row, row, WALKWAY, WALKWAY + 1, z), Rhythm(part.story, part.story - 1, 1));
        row += DESK_SPACING;
    }
    if (back > part.story) {
        part.tower.paint(part.materials.trunk, coreBox(core, back, back, wide.low, wide.low, Span(1, 1)));
        part.tower.paint(part.materials.leaves, coreBox(core, back, back, wide.low, wide.low, Span(2, 2)));
        part.tower.paint(part.materials.trunk, coreBox(core, back, back, wide.high, wide.high, Span(1, 1)));
        part.tower.paint(part.materials.leaves, coreBox(core, back, back, wide.high, wide.high, Span(2, 2)));
    }
}

void awnings(ref const Part part, Material awning) {
    int z = part.story - 1;
    Box box = footprint(part, 0, z, z);
    foreach (side; SIDES) {
        if (part.isOpen(side)) {
            Box face = movedOut(faceOf(box, side), side, 1);
            Span run = along(face, side);
            part.tower.paint(awning, withAlong(face, side, Span(run.low + 1, run.high - 1)));
        }
    }
}

void shop(ref const Part part, Tier top) {
    const(Shop)* kind = &part.materials.shops.items[mixed(part.seed, SHOP_SALT) % part.materials.shops.count];
    Core core = coreOf(part, footprint(part, top.shrink + 1, 0, 0));
    Box inside = footprint(part, 1, 0, 0);
    size_t acrossAxis = 1 - axisIndex(core.along);
    Span wide = Span(inside.low[acrossAxis] - core.across, inside.high[acrossAxis] - core.across);
    int back = backOf(core, inside);
    int middle = middleCell(wide);
    Span hung = Span(part.story - 1, part.story - 1);
    if (back - part.story > BACK_ROOM) {
        part.tower.paint(kind.goods, coreBox(core, back, back, wide.low, wide.high, Span(1, SHELF_HEIGHT)));
        int cell = wide.low;
        while (cell <= wide.high) {
            part.tower.paint(kind.others, coreBox(core, back, back, cell, cell, Span(1, SHELF_HEIGHT)));
            cell += SHELF_SPACING;
        }
        part.tower.paint(kind.counter, coreBox(core, back - 3, back - 3, wide.low + 2, wide.high, Span(1, 1)));
        part.tower.paint(part.materials.lamp, coreBox(core, back - 2, back - 2, middle, middle + 1, hung));
    } else {
        part.tower.paint(kind.goods, coreBox(core, 2, back, wide.high, wide.high, Span(1, 2)));
        part.tower.paint(part.materials.lamp, coreBox(core, back, back, middle, middle, hung));
    }
    awnings(part, kind.awning);
}

uint crownChoices(Form form) {
    final switch (form) {
        case Form.brownstone:
            return 2;
        case Form.civic:
        case Form.deco:
        case Form.glass:
        case Form.modern:
        case Form.rowhouse:
        case Form.tenement:
        case Form.warehouse:
            return 3;
    }
}

uint pickCrown(Turtle site, Form form) {
    return site.pick(crownChoices(form));
}
