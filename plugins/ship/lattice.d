module plugins.ship.lattice;

import contract.api : Api;
import contract.material : Material;
import contract.site : Down, Rhythm, Site, SitePart, Span, Weight;
import contract.tags : KindTag, RoomTag;
import plugins.ship.materials : Materials, Trim, trimOf;
import plugins.ship.rooms : DECK_USES, DeckUse, GARDENED_ROOMS, Layout, Placed, ROOMS, Room, furnishRoom, layoutOf, roomAt, roomByUse;
import plugins.ship.tether : Annex, tetherAnnex, tetherCar, tetherDoor, tetherMouth, tetherShaft, tetherZone;
import plugins.ship.trunk : CABIN_AREA, DOOR_HEIGHT, Descent, FootDress, LANDINGS, PIVOT_AREA, Weights, descentStructure, treadOfHeight;
import plugins.turtle.turtle : Turtle, at, boxOf, centered, higherOf, negated, reversed;

enum int LINK_EDGES = 28;
enum int FIRST_CABIN_EDGE = 8;
enum int CABIN_EDGES = 12;
enum int PAST_CABIN_EDGE = FIRST_CABIN_EDGE + CABIN_EDGES;
enum int TETHER_EDGES = FIRST_CABIN_EDGE - 1;
enum double PIVOT_WEIGHT = 0.02;
enum double STAIR_LEAST_WEIGHT = 0.11;

enum int HUB_FLOOR = 4;
enum int HUB_CEILING = 11;
enum int TETHER_HALF = 5;
enum int DECKS = 5;
enum int DECK_PITCH = 4;
enum int STAIR_EDGE_EVERY = 5;
enum int FIRST_STAIR_EDGE = 1;
enum int STAIR_LOW_X = 6;
enum int STAIR_HIGH_X = 9;
enum int STAIR_RUN = 6;
enum int STAIR_START = 2;
enum int STAIR_STEPS = 3;
enum int PORTHOLE_EVERY = 8;
enum int PORTHOLE_FROM = 3;
enum int PORTHOLE_SPAN = 2;
enum int LAMP_EVERY = 8;
enum int LAMP_FROM = 3;
enum int LAMP_SPAN = 2;
enum Span MIDDLE_LAMP_X = Span(-1, 0);
enum Span MIDDLE_LAMP_ALONG = Span(7, 16);
enum int KEEL_EDGE = 14;
enum int HATCH_HALF = 4;
enum int CORRIDOR_HALF = 3;
enum int COMPARTMENT_CELLS = 8;
enum int DOOR_FROM = 3;
enum int DOOR_CELLS = 2;
enum int FURNITURE_DEPTH = 2;
enum int BUNK_FROM = 1;
enum int BUNK_CELLS = 4;
enum int DESK_FROM = 6;
enum int SHOP_DECK = 4;
enum int SHOP_EDGE = 5;
enum int SHOP_X = -6;
enum int SHOP_START = 4;
enum int SHOP_SPACING = 5;
enum int SHOP_LOCKERS = 2;
enum int SHOP_COUNTER = 5;
enum double BAY_WEIGHT = 0.5;
enum int LOCKER_AT = 7;
enum CabinKind : ubyte {
    light,
    middle,
    heavy,
}

enum uint CABIN_KINDS = CabinKind.max + 1;

immutable double[CABIN_KINDS] CABIN_WEIGHTS = [CabinKind.light: 1.0, CabinKind.middle: 1.4, CabinKind.heavy: 1.8];

enum Spin : ubyte {
    usual,
    slow,
}

immutable double[Spin.max + 1] TURN_SECONDS = [Spin.usual: 43, Spin.slow: 45];
enum uint SLOW_SPIN_ONE_IN = 5;

double spunWeight(double painted, Spin spin) {
    double share = TURN_SECONDS[Spin.usual] / TURN_SECONDS[spin];
    return painted * share * share;
}

Weight steadyWeight(double weight) {
    return Weight(weight, weight);
}

Spin spinOfLink(Turtle first) {
    if (first.probeHash(SitePart.vertex) % SLOW_SPIN_ONE_IN == 0) {
        return Spin.slow;
    } else {
        return Spin.usual;
    }
}

immutable double[CABIN_KINDS] SIDE_ROOM_WEIGHTS = [CabinKind.light: 0.7, CabinKind.middle: 0.85, CabinKind.heavy: 1.2];
immutable Annex[CABIN_KINDS] SIDE_ANNEXES = [CabinKind.light: Annex.plateStore, CabinKind.middle: Annex.relayRoom, CabinKind.heavy: Annex.gaugeWalk];

bool isStairEdge(int within) {
    return within % STAIR_EDGE_EVERY == FIRST_STAIR_EDGE;
}

bool areRoomsClearOfStairs(const(Placed)[] rows) {
    size_t index = 0;
    while (index < rows.length && !isStairEdge(rows[index].within) && !(rows[index].deck == SHOP_DECK && rows[index].within == SHOP_EDGE)) {
        index += 1;
    }
    return index == rows.length;
}

static assert(areRoomsClearOfStairs(ROOMS[]) && areRoomsClearOfStairs(GARDENED_ROOMS[]), "a room of the Ship stands on a stair or on the workshop");

enum Opening : ubyte {
    grown,
    home,
}

immutable double[CABIN_KINDS] FOOT_WEIGHTS = [CabinKind.light: 0.26, CabinKind.middle: 1.0, CabinKind.heavy: 2.0];

immutable double[CABIN_KINDS] LAST_BANDS = [CabinKind.light: 0.9, CabinKind.middle: 1.4, CabinKind.heavy: 1.9];
immutable int[CABIN_KINDS] BAND_COUNTS = [CabinKind.light: 7, CabinKind.middle: 4, CabinKind.heavy: 1];

struct TrunkEnds {
    KindTag[CABIN_KINDS] grounds;
    const(Materials)* materials;
}

Weights trunkWeights(CabinKind kind, Spin spin) {
    return Weights(FOOT_WEIGHTS[kind], spunWeight(CABIN_WEIGHTS[kind], spin), CABIN_WEIGHTS[kind], LAST_BANDS[kind], BAND_COUNTS[kind]);
}

enum Keel : ubyte {
    hanging,
    grounded,
}

struct Link {
    CabinKind kind;
    int edge;
    TrunkEnds ends;
    Spin spin;
    Keel keel;
}

struct Keelward {
    Link link;
    ulong foot;
}

struct HomeHub {
    TrunkEnds ends;
    ulong foot;
}

struct Arrival {
    CabinKind kind;
    TrunkEnds ends;
}

enum Heading : ubyte {
    ahead,
    right,
    back,
    left,
}

enum uint HEADINGS = Heading.max + 1;

Turtle headed(Turtle pivot, Heading heading) {
    final switch (heading) {
        case Heading.ahead:
            return pivot;
        case Heading.right:
            return pivot.right();
        case Heading.back:
            return pivot.right().right();
        case Heading.left:
            return pivot.left();
    }
}

enum Bend : ubyte {
    straight,
    down,
    up,
}

Bend bendAfter(int edge) {
    if (edge == 0 || edge == LINK_EDGES - 2) {
        return Bend.down;
    } else if (edge == FIRST_CABIN_EDGE - 1 || edge == PAST_CABIN_EDGE - 1) {
        return Bend.up;
    } else {
        return Bend.straight;
    }
}

Turtle onwardFrom(Turtle path, int edge) {
    Turtle next = path.forward(1);
    final switch (bendAfter(edge)) {
        case Bend.straight:
            return next;
        case Bend.down:
            return next.pitchDown();
        case Bend.up:
            return next.pitchUp();
    }
}

Turtle backFrom(Turtle path, int edge) {
    final switch (bendAfter(edge - 1)) {
        case Bend.straight:
            return path.forward(-1);
        case Bend.down:
            return path.pitchUp().forward(-1);
        case Bend.up:
            return path.pitchDown().forward(-1);
    }
}

Turtle turnedAbout(Turtle path) {
    return path.forward(1).right().right();
}

struct Pivot {
    Heading[3] arms;
    CabinKind[3] kinds;
    uint incoming;
    Opening opening;
}

Pivot homePivot(ulong hash) {
    uint swapped = cast(uint)(hash % 2);
    Pivot home;
    home.arms = [Heading.ahead, Heading.right, Heading.left];
    home.kinds[0] = CabinKind.middle;
    home.kinds[1 + swapped] = CabinKind.light;
    home.kinds[2 - swapped] = CabinKind.heavy;
    home.incoming = 0;
    home.opening = Opening.home;
    return home;
}

Pivot reachedPivot(ulong hash, CabinKind arrived) {
    immutable Heading[2][3] ways = [[Heading.left, Heading.right], [Heading.ahead, Heading.left], [Heading.ahead, Heading.right]];
    uint way = cast(uint)(hash % ways.length);
    uint swapped = cast(uint)((hash / ways.length) % 2);
    Pivot reached;
    reached.arms = [ways[way][0], ways[way][1], Heading.back];
    reached.kinds[swapped] = cast(CabinKind)((arrived + 1) % CABIN_KINDS);
    reached.kinds[1 - swapped] = cast(CabinKind)((arrived + 2) % CABIN_KINDS);
    reached.kinds[2] = arrived;
    reached.incoming = 2;
    return reached;
}

Span whole(Turtle site) {
    return site.column();
}

Span alongEdge(Turtle site) {
    return Span(0, site.edgeCells() - 1);
}

void pivotShell(Turtle arm, ref const Materials materials) {
    arm.paint(materials.hull, boxOf(whole(arm), Span(HUB_FLOOR, HUB_CEILING), alongEdge(arm)));
}

enum PivotRoom : ubyte {
    reactorDeck,
    bearingHousing,
    catchStation,
}

enum int RAIL_HEIGHT = HUB_FLOOR + 2;
enum int PUMPS = 4;
enum int ANCHOR_RING = 2;
enum int ARM_OWN_FROM = 13;
enum int ANCHORS = 3;

void pivotFurnished(Turtle arm, PivotRoom which, ref const Materials materials) {
    Span column = arm.column();
    int edge = arm.edgeCells();
    Span along = Span(ARM_OWN_FROM, edge - 3);
    int floor = HUB_FLOOR + 1;
    arm.paint(materials.rail, boxOf(at(column.low + 1), at(RAIL_HEIGHT), along));
    arm.paint(materials.rail, boxOf(at(column.high - 1), at(RAIL_HEIGHT), along));
    Span right = Span(TETHER_HALF + 1, column.high - 3);
    Span left = Span(column.low + 3, -TETHER_HALF - 2);
    final switch (which) {
        case PivotRoom.reactorDeck:
            arm.paint(materials.metal, boxOf(right, Span(floor, floor + 2), along), Rhythm(PUMPS, ARM_OWN_FROM, 2));
            arm.paint(materials.paper, boxOf(at(left.low), at(floor + 1), along), Rhythm(PUMPS, ARM_OWN_FROM + 1, 1));
            arm.paint(materials.window, boxOf(at(left.high), Span(floor, floor + 2), along), Rhythm(PUMPS, ARM_OWN_FROM, 3));
            arm.paint(materials.lamp, boxOf(at(left.high), at(floor + 3), along), Rhythm(PUMPS, ARM_OWN_FROM + 1, 1));
            arm.paint(materials.seat, boxOf(at(right.low), at(floor), at(edge - 4)));
            break;
        case PivotRoom.bearingHousing:
            foreach (anchor; 0 .. ANCHORS) {
                int from = ARM_OWN_FROM + anchor * (ANCHOR_RING + 1);
                arm.paint(materials.metal, boxOf(right, Span(floor, floor + ANCHOR_RING), Span(from, from + ANCHOR_RING)));
                arm.paint(Material.none, boxOf(right, Span(floor + 1, floor + ANCHOR_RING - 1), Span(from + 1, from + ANCHOR_RING - 1)));
                arm.paint(materials.hull, boxOf(right, at(floor + ANCHOR_RING / 2), at(from + ANCHOR_RING / 2)));
            }
            arm.paint(materials.paper, boxOf(at(column.low + 2), Span(floor + 2, floor + 3), along));
            break;
        case PivotRoom.catchStation:
            arm.paint(materials.window, boxOf(at(column.high), Span(floor, floor + 3), along));
            arm.paint(materials.metal, boxOf(at(right.low), at(floor), along));
            arm.paint(materials.furniture, boxOf(left, Span(floor, floor + 3), along), Rhythm(PUMPS, ARM_OWN_FROM, 2));
            arm.paint(materials.band, boxOf(at(right.high), at(floor), along));
            break;
    }
}

void pivotRoom(Turtle arm, ref const Materials materials) {
    Span column = arm.column();
    Span inside = Span(column.low + 1, column.high - 1);
    int edge = arm.edgeCells();
    arm.paint(Material.none, boxOf(inside, Span(HUB_FLOOR + 1, HUB_CEILING - 1), Span(0, edge - 1)));
    arm.paint(materials.lamp, boxOf(centered(1), at(HUB_CEILING), Span(edge / 2 - 1, edge / 2)));
    arm.spinZone(boxOf(column, Span(HUB_FLOOR, column.high), Span(0, edge - 1)), Down.yLow, Weight(PIVOT_WEIGHT, PIVOT_WEIGHT));
    arm.room(boxOf(column, Span(HUB_FLOOR, HUB_CEILING), Span(0, edge - 1)), RoomTag.of(PIVOT_AREA));
}

void pivotEnd(Turtle arm, ref const Materials materials) {
    int last = arm.edgeCells() - 1;
    arm.paint(materials.hull, boxOf(arm.column(), Span(HUB_FLOOR + 1, HUB_CEILING - 1), at(last)));
}

int deckFloor(int deck) {
    return HUB_FLOOR - (deck - 1) * DECK_PITCH;
}

int stairStart(int lowerDeck) {
    return STAIR_START + (lowerDeck - 2) * STAIR_RUN;
}

void cabinStairs(Turtle site, ref const Materials materials) {
    foreach (deck; 1 .. DECKS) {
        int lower = deckFloor(deck + 1);
        int upper = deckFloor(deck);
        int start = stairStart(deck + 1);
        Span lane = Span(STAIR_LOW_X, STAIR_HIGH_X);
        site.paint(Material.none, boxOf(lane, at(upper), Span(start - 1, start + STAIR_STEPS - 1)));
        foreach (step; 0 .. STAIR_STEPS) {
            site.paint(materials.rail, boxOf(lane, Span(lower + 1, lower + 1 + step), at(start + step)));
        }
    }
}

void compartments(Turtle site, int floor, Trim trim, ref const Materials materials) {
    Span column = site.column();
    Span along = alongEdge(site);
    Span room = Span(floor + 1, floor + DECK_PITCH - 1);
    Span low = Span(column.low + 1, -CORRIDOR_HALF - 1);
    Span high = Span(CORRIDOR_HALF, column.high - 1);
    Span knee = at(floor + 1);
    foreach (side; [low, high]) {
        site.paint(trim.paper, boxOf(side, room, along), Rhythm(COMPARTMENT_CELLS, 0, 1));
        site.paint(trim.furniture, boxOf(side, knee, along), Rhythm(COMPARTMENT_CELLS, 0, 1));
    }
    foreach (side; [at(low.high), at(high.low)]) {
        site.paint(trim.paper, boxOf(side, room, along));
        site.paint(trim.furniture, boxOf(side, knee, along));
        site.paint(materials.door, boxOf(side, room, along), Rhythm(COMPARTMENT_CELLS, DOOR_FROM, DOOR_CELLS));
    }
    foreach (wall; [Span(column.low + 1, column.low + FURNITURE_DEPTH), Span(column.high - FURNITURE_DEPTH, column.high - 1)]) {
        site.paint(trim.seat, boxOf(wall, at(floor + 1), along), Rhythm(COMPARTMENT_CELLS, BUNK_FROM, BUNK_CELLS));
        site.paint(trim.furniture, boxOf(wall, Span(floor + 1, floor + 2), along), Rhythm(COMPARTMENT_CELLS, BUNK_FROM, 1));
        site.paint(trim.furniture, boxOf(wall, at(floor + 1), along), Rhythm(COMPARTMENT_CELLS, DESK_FROM, 1));
    }
    foreach (wall; [at(column.low + 1), at(column.high - 1)]) {
        site.paint(materials.locker, boxOf(wall, at(floor + 1), along), Rhythm(COMPARTMENT_CELLS, LOCKER_AT, 1));
        site.paint(trim.paper, boxOf(wall, at(floor + 2), along), Rhythm(COMPARTMENT_CELLS, DESK_FROM, 1));
    }
    foreach (seat; [at(column.low + FURNITURE_DEPTH + 1), at(column.high - FURNITURE_DEPTH - 1)]) {
        site.paint(trim.seat, boxOf(seat, at(floor + 1), along), Rhythm(COMPARTMENT_CELLS, DESK_FROM, 1));
    }
    Material crop = materials.crops.items[site.probeHash(SitePart.edge) % materials.crops.count];
    foreach (corner; [at(low.high - 1), at(high.low + 1)]) {
        site.paint(materials.soil, boxOf(corner, at(floor + 1), along), Rhythm(COMPARTMENT_CELLS, LOCKER_AT, 1));
        site.paint(crop, boxOf(corner, at(floor + 2), along), Rhythm(COMPARTMENT_CELLS, LOCKER_AT, 1));
    }
}

void shopFloor(Turtle site, const(Material)[] pieces, Trim trim, ref const Materials materials) {
    int floor = deckFloor(SHOP_DECK);
    foreach (index, piece; pieces) {
        site.paint(piece, boxOf(at(SHOP_X), at(floor + 1), at(SHOP_START + cast(int) index * SHOP_SPACING)));
    }
    int wall = site.column().high - 1;
    site.paint(materials.locker, boxOf(at(wall), Span(floor + 1, floor + 2), alongEdge(site)), Rhythm(SHOP_SPACING, SHOP_START, SHOP_LOCKERS));
    site.paint(trim.furniture, boxOf(Span(SHOP_COUNTER, SHOP_COUNTER + 1), at(floor + 1), alongEdge(site)), Rhythm(COMPARTMENT_CELLS, SHOP_START, SHOP_SPACING));
    site.paint(trim.seat, boxOf(at(SHOP_COUNTER + 2), at(floor + 1), alongEdge(site)), Rhythm(COMPARTMENT_CELLS, SHOP_START + 1, SHOP_LOCKERS));
}

bool isBeforeHatch(int deck, int within) {
    return deck == DECKS && within == KEEL_EDGE - 1 - FIRST_CABIN_EDGE;
}

bool isShop(CabinKind kind, int deck, int within) {
    return kind != CabinKind.heavy && deck == SHOP_DECK && within == SHOP_EDGE;
}

void furnishCabin(Turtle site, int within, CabinKind kind, Spin spin, Keel keel, ref const Materials materials) {
    Layout layout = layoutOf(site, keel);
    ulong cabin = site.probeHash(SitePart.line) / HEADINGS;
    foreach (deck; 1 .. DECKS + 1) {
        Room room = roomAt(kind, layout, deck, within);
        if (room == Room.none && (isStairEdge(within) || isBeforeHatch(deck, within))) {
            room = Room.landing;
        } else if (room == Room.none && !isShop(kind, deck, within)) {
            room = roomByUse(deck, within, cabin);
        }
        if (room != Room.none) {
            furnishRoom(site, deckFloor(deck), room, kind, materials.spinControls.items[spin], materials);
        } else if (DECK_USES[deck] == DeckUse.housing) {
            compartments(site, deckFloor(deck), trimOf(kind, materials), materials);
        }
    }
    if (within == SHOP_EDGE) {
        final switch (kind) {
            case CabinKind.light:
                shopFloor(site, materials.lightShop.items[0 .. materials.lightShop.count], trimOf(kind, materials), materials);
                break;
            case CabinKind.middle:
                shopFloor(site, materials.middleShop.items[0 .. materials.middleShop.count], trimOf(kind, materials), materials);
                break;
            case CabinKind.heavy:
                break;
        }
    }
}

int edgeWeighing(double cabin, double weight) {
    int fromPivot = 1;
    while (fromPivot < TETHER_EDGES && tetherWeight(cabin, fromPivot) < weight) {
        fromPivot += 1;
    }
    return fromPivot;
}

Annex annexAt(CabinKind kind, int fromPivot) {
    double cabin = CABIN_WEIGHTS[kind];
    if (fromPivot == edgeWeighing(cabin, BAY_WEIGHT)) {
        return Annex.farmBay;
    } else if (fromPivot == edgeWeighing(cabin, SIDE_ROOM_WEIGHTS[kind])) {
        return SIDE_ANNEXES[kind];
    } else {
        return Annex.none;
    }
}

void tetherEdge(Turtle up, Link link, int fromPivot) {
    double cabin = spunWeight(CABIN_WEIGHTS[link.kind], link.spin);
    int cells = up.edgeCells();
    int low = HUB_FLOOR + (TETHER_EDGES - fromPivot) * cells;
    Span heights = Span(low, low + cells - 1);
    Weight weight = Weight(higherOf(tetherWeight(cabin, fromPivot), STAIR_LEAST_WEIGHT), hubwardWeight(cabin, fromPivot - 1));
    const(Materials)* materials = link.ends.materials;
    tetherShaft(up, heights, *materials);
    tetherCar(up, heights, HUB_FLOOR + (TETHER_EDGES - 1) * cells - 1, *materials);
    if (fromPivot == TETHER_EDGES) {
        tetherDoor(up);
        tetherZone(up, Span(heights.low, HUB_CEILING), steadyWeight(cabin));
        tetherZone(up, Span(HUB_CEILING + 1, heights.high), Weight(cabin, weight.atHigh));
    } else {
        tetherZone(up, heights, weight);
    }
    Annex annex = annexAt(link.kind, fromPivot);
    if (annex != Annex.none) {
        tetherAnnex(up, heights, annex, weight, *materials);
    }
}

void middleLamps(Turtle site, int height, ref const Materials materials) {
    site.paint(materials.lamp, boxOf(MIDDLE_LAMP_X, at(height), MIDDLE_LAMP_ALONG), Rhythm(LAMP_EVERY, MIDDLE_LAMP_ALONG.low, LAMP_SPAN));
}

void cabinEdge(Turtle site, int within, CabinKind kind, Spin spin, Keel keel, ref const Materials materials) {
    Span column = site.column();
    Span inside = Span(column.low + 1, column.high - 1);
    Span along = alongEdge(site);
    site.paint(materials.hull, boxOf(column, column, along));
    site.paint(Material.none, boxOf(inside, inside, along));
    foreach (deck; 1 .. DECKS) {
        int floor = deckFloor(deck);
        site.paint(trimOf(kind, materials).deck, boxOf(inside, at(floor), along));
    }
    foreach (deck; 1 .. DECKS + 1) {
        int eye = deckFloor(deck) + 2;
        site.paint(materials.window, boxOf(at(column.low), at(eye), along), Rhythm(PORTHOLE_EVERY, PORTHOLE_FROM, PORTHOLE_SPAN));
        site.paint(materials.window, boxOf(at(column.high), at(eye), along), Rhythm(PORTHOLE_EVERY, PORTHOLE_FROM, PORTHOLE_SPAN));
    }
    foreach (deck; 1 .. DECKS + 1) {
        int high = deckFloor(deck) + DECK_PITCH - 1;
        site.paint(materials.lamp, boxOf(at(column.low), at(high), along), Rhythm(LAMP_EVERY, LAMP_FROM, LAMP_SPAN));
        site.paint(materials.lamp, boxOf(at(column.high), at(high), along), Rhythm(LAMP_EVERY, LAMP_FROM, LAMP_SPAN));
    }
    foreach (deck; 1 .. DECKS) {
        middleLamps(site, deckFloor(deck), materials);
    }
    middleLamps(site, column.high, materials);
    if (isStairEdge(within)) {
        cabinStairs(site, materials);
    }
    furnishCabin(site, within, kind, spin, keel, materials);
    site.spinZone(boxOf(column, column, along), Down.yLow, steadyWeight(spunWeight(CABIN_WEIGHTS[kind], spin)));
    site.room(boxOf(column, column, along), RoomTag.of(CABIN_AREA));
}

void bulkhead(Turtle site, int along, Span door, ref const Materials materials) {
    Span column = site.column();
    site.paint(materials.hull, boxOf(column, column, at(along)));
    site.paint(Material.none, boxOf(door, Span(HUB_FLOOR + 1, HUB_FLOOR + DOOR_HEIGHT), at(along)));
}

double tetherWeight(double cabin, int fromPivot) {
    return PIVOT_WEIGHT + (cabin - PIVOT_WEIGHT) * fromPivot / TETHER_EDGES;
}

double hubwardWeight(double cabin, int fromPivot) {
    if (fromPivot == 0) {
        return PIVOT_WEIGHT;
    } else {
        return higherOf(tetherWeight(cabin, fromPivot), STAIR_LEAST_WEIGHT);
    }
}

void linkEdge(Turtle path, Link link) {
    if (link.edge < FIRST_CABIN_EDGE) {
        tetherEdge(reversed(path.forward(FIRST_CABIN_EDGE - link.edge)), link, link.edge);
    } else if (link.edge >= PAST_CABIN_EDGE) {
        tetherEdge(path.forward(PAST_CABIN_EDGE - link.edge).rollRight().rollRight(), link, LINK_EDGES - 1 - link.edge);
    } else {
        cabinEdge(path, link.edge - FIRST_CABIN_EDGE, link.kind, link.spin, link.keel, *link.ends.materials);
        if (link.edge == KEEL_EDGE - 1 || link.edge == KEEL_EDGE) {
            hatch(path, link.edge);
        }
        if (link.edge == FIRST_CABIN_EDGE) {
            bulkhead(path, 0, treadOfHeight(0).x, *link.ends.materials);
        } else if (link.edge == PAST_CABIN_EDGE - 1) {
            bulkhead(path, path.edgeCells() - 1, negated(treadOfHeight(0).x), *link.ends.materials);
        }
    }
}

void hatch(Turtle site, int edge) {
    int cells = site.edgeCells();
    Span along = Span(0, HATCH_HALF - 1);
    if (edge < KEEL_EDGE) {
        along = Span(cells - HATCH_HALF, cells - 1);
    }
    site.paint(Material.none, boxOf(centered(HATCH_HALF), at(site.column().low), along));
}

void growPivotAfter(Turtle last, Link link) {
    Arrival arrival = Arrival(link.kind, link.ends);
    if (!last.forward(1).grow(&pivotStructure, &arrival, Arrival.sizeof)) {
        last.fail("a ship's pivot lies behind its link");
    }
}

FootDress footDressOf(CabinKind kind) {
    final switch (kind) {
        case CabinKind.light:
        case CabinKind.middle:
            return FootDress.ground;
        case CabinKind.heavy:
            return FootDress.mast;
    }
}

void growTrunkDown(Turtle keel, Link link) {
    Descent descent = Descent(link.ends.grounds[link.kind], trunkWeights(link.kind, link.spin), footDressOf(link.kind), link.ends.materials);
    if (!keel.pitchDown().grow(&descentStructure, &descent, Descent.sizeof)) {
        keel.fail("a ship's trunk starts behind its keel");
    }
}

void linkStructure(const(Api)* api, Site at, const(void)* data) {
    Link link = *cast(const(Link)*) data;
    Turtle path = Turtle(api, at);
    linkEdge(path, link);
    if (link.edge == KEEL_EDGE && link.keel == Keel.hanging) {
        growTrunkDown(path, link);
    }
    Turtle next = onwardFrom(path, link.edge);
    link.edge += 1;
    if (link.edge < LINK_EDGES - 1) {
        if (!next.grow(&linkStructure, &link, Link.sizeof)) {
            path.fail("a ship's link ran back behind itself");
        }
    } else {
        growPivotAfter(next, link);
    }
}

void keelwardStructure(const(Api)* api, Site at, const(void)* data) {
    Keelward walk = *cast(const(Keelward)*) data;
    Turtle path = turnedAbout(Turtle(api, at));
    linkEdge(path, walk.link);
    Turtle before = backFrom(path, walk.link.edge);
    if (walk.link.edge > 1) {
        walk.link.edge -= 1;
        if (!turnedAbout(before).grow(&keelwardStructure, &walk, Keelward.sizeof)) {
            path.fail("a ship's keel link ran back behind itself");
        }
    } else {
        HomeHub hub = HomeHub(walk.link.ends, walk.foot);
        if (!before.grow(&homeHubStructure, &hub, HomeHub.sizeof)) {
            path.fail("a ship's first pivot lies behind its link");
        }
    }
}

void layLattice(Turtle keel, TrunkEnds ends, ulong foot) {
    Link ahead = Link(CabinKind.middle, KEEL_EDGE, ends, Spin.usual, Keel.grounded);
    linkStructure(keel.api, keel.site, &ahead);
    Keelward behind = Keelward(Link(CabinKind.middle, KEEL_EDGE - 1, ends, Spin.usual, Keel.grounded), foot);
    keelwardStructure(keel.api, turnedAbout(backFrom(keel, KEEL_EDGE)).site, &behind);
}

void layPivot(Turtle at, Pivot pivot, TrunkEnds ends) {
    const(Materials)* materials = ends.materials;
    foreach (arm; pivot.arms) {
        pivotShell(headed(at, arm), *materials);
    }
    foreach (arm; pivot.arms) {
        pivotRoom(headed(at, arm), *materials);
    }
    foreach (index, arm; pivot.arms) {
        pivotFurnished(headed(at, arm), cast(PivotRoom) index, *materials);
    }
    foreach (arm; pivot.arms) {
        pivotEnd(headed(at, arm), *materials);
    }
    foreach (arm; pivot.arms) {
        tetherMouth(headed(at, arm), TETHER_EDGES * at.edgeCells() - 1, *materials);
    }
    foreach (index, heading; pivot.arms) {
        if (index != pivot.incoming) {
            Turtle first = onwardFrom(headed(at, heading), 0);
            Link link = Link(pivot.kinds[index], 1, ends, Spin.usual, Keel.hanging);
            if (pivot.opening == Opening.grown) {
                link.spin = spinOfLink(first);
            }
            if (!first.grow(&linkStructure, &link, Link.sizeof)) {
                at.fail("a ship's link starts behind its pivot");
            }
        }
    }
}

void pivotStructure(const(Api)* api, Site at, const(void)* data) {
    Turtle site = Turtle(api, at);
    Arrival arrival = *cast(const(Arrival)*) data;
    layPivot(site, reachedPivot(site.probeHash(SitePart.vertex), arrival.kind), arrival.ends);
}

void homeHubStructure(const(Api)* api, Site at, const(void)* data) {
    HomeHub hub = *cast(const(HomeHub)*) data;
    layPivot(Turtle(api, at), homePivot(hub.foot), hub.ends);
}
