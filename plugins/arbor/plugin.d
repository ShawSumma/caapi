module plugins.arbor.plugin;

import core.stdc.math : atanh, cosh, floor, sinh, sqrt;
import contract.api : Api, dataOf, entryOf;
import contract.binding : bound;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.grounds : HorosphereForm, KindId, Risen, RisingKind, Traced, typedTile;
import contract.material : Material;
import contract.registry : Entered, Registry;
import contract.site : Site, Span, Spot;
import contract.tags : RoomTag, tagNamed;
import plugins.horospheres.horospheres : TREE_HEIGHTS, TREE_TAG;
import plugins.horospheres.tree : Bough, Growth, MOST_TRACED, Mode, ORDERS, Plan, Reach, TIP_LEAVES, TRUNK_RADIUS, TreeMaterials = Materials, Trunk, branch, coshApart, growthOf, isGrownAt, planned, segment, siteDistance, treeOf;
import plugins.turtle.turtle : Drawing, QUARTER_TURN, mixed, roll, Offset, Rows, STAIR_HEADROOM, TREAD_THICKNESS, TURN_TREADS, Turtle, boxOf, floorMod, higherOf, lawn, onWedge, ringRows, treadSpan, wedgeRows;

enum string LOOK = "arbor:look";

enum double TREAD_IN = TRUNK_RADIUS - 1;
enum double ROOM_IN = TRUNK_RADIUS + 1.5;
enum double TREAD_OUT = 8.5;
enum double DECK_OUT = 9.5;
enum double RAIL_IN = 8.5;
enum double ROUTE_RADIUS = 6.5;
enum int BURIED_TREADS = 8;
enum int DECK_EVERY = 3;
enum int ROUTE_TURNS = 4;
enum int LANTERN_EVERY = 6;
enum int LANTERN_HEIGHT = 2;
enum int BENCH_TREAD = LANTERN_EVERY / 2;
enum uint TREE_EDGES = 2;
enum double ROOT_SHARE = 0.1;
immutable Spot SPAWN = Spot(6, 0, 0);

struct Materials {
    Material step;
    Material deck;
    Material post;
    Material lantern;
    Material lawn;
    Material bench;
    Material vine;
    Material hut;
    Material roof;
}

struct Arbor {
    Materials materials;
    TreeMaterials tree;
    KeptPlans kept;
}

void resolve(const(Content)* content, void* state) {
    Arbor* arbor = &stateOf!Arbor(state);
    arbor.tree = treeOf(content);
    arbor.materials = content.bound!Materials("arbor:materials");
}

const(Arbor)* arborIn(const(void)* data) {
    return dataOf!(const(Arbor)*)(data);
}

void climb(Turtle tower, int bottom, int ground, ref const Materials materials) {
    Rows[TURN_TREADS] treads = wedgeRows(tower.column(), TREAD_IN, TREAD_OUT);
    Rows[TURN_TREADS] rooms = wedgeRows(tower.column(), ROOM_IN, TREAD_OUT);
    foreach (tread; -STAIR_HEADROOM .. TURN_TREADS) {
        Rows* wedge = &treads[floorMod(tread, TURN_TREADS)];
        int height = bottom + tread;
        Rows* room = &rooms[floorMod(tread, TURN_TREADS)];
        if (height >= ground - TREAD_THICKNESS) {
            tower.clearOver(*room, tread);
        }
        if (tread >= 0 && height >= ground - BURIED_TREADS) {
            tower.fillRows(materials.step, *wedge, treadSpan(tread));
            if (height >= ground) {
                tower.paintRows(materials.step, *room, treadSpan(tread));
            }
        }
    }
}

void deck(Turtle tower, ref const Materials materials) {
    Rows floor = ringRows(tower.column(), TREAD_IN, DECK_OUT);
    Rows rail = ringRows(tower.column(), RAIL_IN, DECK_OUT);
    tower.fillRows(materials.deck, floor, Span(0, 0));
    tower.fillRows(materials.post, rail, Span(1, 1));
    foreach (tread; 0 .. TURN_TREADS / LANTERN_EVERY) {
        Offset at = onWedge(tread * LANTERN_EVERY, RAIL_IN);
        int x = cast(int) at.x;
        int y = cast(int) at.y;
        tower.fill(materials.lantern, boxOf(Span(x, x), Span(y, y), Span(2, LANTERN_HEIGHT)));
    }
    Offset bench = onWedge(BENCH_TREAD, RAIL_IN);
    int benchX = cast(int) bench.x;
    int benchY = cast(int) bench.y;
    tower.paint(materials.bench, boxOf(Span(benchX, benchX), Span(benchY, benchY), Span(1, 1)));
}

enum ulong HUT_SALT = 0x48555453;
enum double HUT_ODDS = 0.4;
enum int HUT_TREAD = TURN_TREADS / 2;
enum double HUT_OUT = 7;
enum int HUT_HALF = 2;
enum int HUT_WALLS = 4;
enum int DOOR_HEIGHT = 2;
enum int DOOR_BACK = 3;

struct Hut {
    int x;
    int y;
    int doorX;
    int doorY;
}

bool isHutAt()(Growth growth, int segment) {
    return roll(mixed(growth.tree, segment), HUT_SALT) < HUT_ODDS;
}

Hut hutOnDeck()() {
    Offset at = onWedge(HUT_TREAD, HUT_OUT);
    Offset toward = onWedge(HUT_TREAD - DOOR_BACK, HUT_OUT);
    Hut made = Hut(cast(int) floor(at.x), cast(int) floor(at.y), 0, 0);
    int[2][4] sides = [[HUT_HALF, 0], [-HUT_HALF, 0], [0, HUT_HALF], [0, -HUT_HALF]];
    double nearest = double.infinity;
    foreach (side; sides) {
        double dx = made.x + side[0] + 0.5 - toward.x;
        double dy = made.y + side[1] + 0.5 - toward.y;
        if (dx * dx + dy * dy < nearest) {
            nearest = dx * dx + dy * dy;
            made.doorX = made.x + side[0];
            made.doorY = made.y + side[1];
        }
    }
    return made;
}

void hut(Turtle tower, ref const Materials materials) {
    Hut at = hutOnDeck();
    Span xs = Span(at.x - HUT_HALF, at.x + HUT_HALF);
    Span ys = Span(at.y - HUT_HALF, at.y + HUT_HALF);
    Span walls = Span(1, HUT_WALLS);
    tower.paint(materials.deck, boxOf(xs, ys, Span(0, 0)));
    tower.paint(materials.hut, boxOf(xs, ys, walls));
    tower.paint(Material.none, boxOf(Span(xs.low + 1, xs.high - 1), Span(ys.low + 1, ys.high - 1), walls));
    tower.paint(Material.none, boxOf(Span(at.doorX, at.doorX), Span(at.doorY, at.doorY), Span(1, DOOR_HEIGHT)));
    tower.paint(materials.roof, boxOf(xs, ys, Span(HUT_WALLS + 1, HUT_WALLS + 1)));
}

enum ulong VINE_SALT = 0x56494E45;
enum ulong VINE_LENGTH_SALT = 0x564C454E;
enum uint DECK_VINES = 6;
enum int LEAST_VINE = 2;
enum int MOST_VINE = 6;
enum double VINE_OUT = DECK_OUT - 0.5;

void vines(Turtle tower, Growth growth, int segment, Material stem) {
    ulong deckHash = mixed(growth.tree, segment);
    foreach (vine; 0 .. DECK_VINES) {
        int tread = cast(int)(mixed(deckHash, VINE_SALT + vine) % TURN_TREADS);
        int length = LEAST_VINE + cast(int)(roll(deckHash, VINE_LENGTH_SALT + vine) * (MOST_VINE - LEAST_VINE + 1));
        Offset at = onWedge(tread, VINE_OUT);
        int x = cast(int) at.x;
        int y = cast(int) at.y;
        tower.fill(stem, boxOf(Span(x, x), Span(y, y), Span(-length, -1)));
    }
}

enum ulong BALCONY_SALT = 0x42414C43;
enum ulong BALCONY_TURN_SALT = 0x42415452;
enum double BALCONY_ODDS = 0.35;
enum double BRIDGE_REACH = 22;
enum double BRIDGE_RADIUS = 1;
enum double BRIDGE_STEP = 1;
enum uint ISLAND_LUMPS = 3;
enum double ISLAND_LUMP = 3.5;
enum double ISLAND_STEP = 2.5;
enum double ISLAND_TREE = 10;
enum double ISLAND_TREE_RADIUS = 1.2;
enum double ISLAND_BOLE = TIP_LEAVES.largest + STAIR_HEADROOM;

bool isBalconyAt()(Growth growth, int segment) {
    return roll(mixed(growth.tree, segment), BALCONY_SALT) < BALCONY_ODDS;
}

double balconyTurn(Growth growth, int segment) {
    return mixed(mixed(growth.tree, segment), BALCONY_TURN_SALT) % 360;
}

bool isBalconyDeck(Growth growth, int segment, int ground, double edge) {
    return floorMod(segment, DECK_EVERY) == 0 && segment * edge > ground && isBalconyAt(growth, segment);
}

void island(Drawing end, ref const Arbor arbor) {
    Drawing lump = end.turn(0, QUARTER_TURN).forward(ISLAND_LUMP - BRIDGE_RADIUS).turn(0, -QUARTER_TURN);
    foreach (index; 0 .. ISLAND_LUMPS) {
        lump.leaves(arbor.materials.lawn, ISLAND_LUMP);
        lump = lump.forward(ISLAND_STEP);
    }
    Drawing trunk = end.forward(ISLAND_STEP * (ISLAND_LUMPS - 1)).turn(0, -QUARTER_TURN).forward(BRIDGE_RADIUS);
    Drawing crownFoot = trunk.limb(arbor.tree.bark, ISLAND_BOLE, ISLAND_TREE_RADIUS, ISLAND_TREE_RADIUS);
    branch!(Mode.paint)(crownFoot, ISLAND_TREE, ISLAND_TREE_RADIUS, 0, null, Bough.limb, arbor.tree);
}

Drawing bridgeFrom(Drawing start, ref const Materials materials) {
    Drawing pen = start.level();
    foreach (step; 0 .. cast(int)(BRIDGE_REACH / BRIDGE_STEP)) {
        pen = pen.limbBuilt(materials.deck, BRIDGE_STEP, BRIDGE_RADIUS, BRIDGE_RADIUS).level();
    }
    return pen;
}

enum ulong ONWARD_SALT = 0x4F4E5744;
enum ulong ONWARD_SIDE_SALT = 0x4F4E5344;
enum double SECOND_ONWARD_ODDS = 0.35;
enum double ONWARD_TURN = 60;

uint onwardCount(ulong deckHash) {
    if (roll(deckHash, ONWARD_SALT) < SECOND_ONWARD_ODDS) {
        return 2;
    } else {
        return 1;
    }
}

double onwardTurn(ulong deckHash, uint index) {
    double side = ONWARD_TURN;
    if (roll(deckHash, ONWARD_SIDE_SALT) < 0.5) {
        side = -ONWARD_TURN;
    }
    if (index == 1) {
        side = -side;
    }
    return side;
}

Drawing turnedLevel(Drawing pen, double degrees) {
    return pen.roll(QUARTER_TURN).turn(0, degrees).roll(-QUARTER_TURN);
}

enum ulong LADDER_SALT = 0x4C414444;
enum double LADDER_ODDS = 0.5;
enum double LADDER_OUT = 2;
enum double LADDER_TURN = 60;
enum double LADDER_PAD = 0.7;
enum double LADDER_PAD_LENGTH = 1;
enum double LADDER_VINE = 0.6;

bool isLadderAt()(Growth growth, int segment) {
    return roll(mixed(growth.tree, segment), LADDER_SALT) < LADDER_ODDS;
}

void ladder(Drawing islandEnd, double most, ref const Materials materials) {
    Drawing top = islandEnd.forward(ISLAND_STEP).turn(0, QUARTER_TURN).forward(2 * ISLAND_LUMP - BRIDGE_RADIUS);
    double depth = top.clearance();
    if (depth > LADDER_PAD_LENGTH && depth <= most) {
        top.limbBuilt(materials.vine, depth, LADDER_VINE, LADDER_VINE);
        foreach (tread; 0 .. cast(int) depth) {
            Drawing level = top.forward(tread).turn(0, -QUARTER_TURN);
            turnedLevel(level, tread * LADDER_TURN).forward(LADDER_OUT).limbBuilt(materials.vine, LADDER_PAD_LENGTH, LADDER_PAD, LADDER_PAD);
        }
    }
}

void balcony(Turtle tower, Growth growth, int segment, ref const Arbor arbor) {
    double turn = balconyTurn(growth, segment);
    ulong deckHash = mixed(growth.tree, segment);
    Drawing leaving = tower.openPen().roll(turn).turn(0, QUARTER_TURN).forward(DECK_OUT - 1);
    Drawing end = bridgeFrom(leaving, arbor.materials);
    island(end, arbor);
    if (isLadderAt(growth, segment)) {
        ladder(end, (DECK_EVERY + 1) * tower.edgeCells(), arbor.materials);
    }
    Drawing middle = end.forward(ISLAND_STEP);
    foreach (index; 0 .. onwardCount(deckHash)) {
        Drawing onward = turnedLevel(middle, onwardTurn(deckHash, index)).forward(ISLAND_LUMP - BRIDGE_RADIUS);
        island(bridgeFrom(onward, arbor.materials), arbor);
    }
}

size_t keptRollsAt(Growth growth, int segment, int cells, ref double[3] kept) {
    size_t count = 0;
    foreach (deckSegment; [segment, segment + 1, segment + 2]) {
        if (isBalconyDeck(growth, deckSegment, growth.ground, cells)) {
            kept[count] = balconyTurn(growth, deckSegment);
            count += 1;
        }
    }
    return count;
}

bool isClimbedAt(Growth growth, int segment, int cells) {
    return segment * cells + cells > growth.ground - BURIED_TREADS && isGrownAt(growth, segment, cells);
}

bool isDeckAt(Growth growth, int segment, int cells) {
    return isClimbedAt(growth, segment, cells) && floorMod(segment, DECK_EVERY) == 0 && segment * cells > growth.ground;
}

void tile(const(Api)* api, Site base, const(Risen)* risen, const(void)* data) {
    const(Arbor)* arbor = arborIn(data);
    Turtle tower = Turtle(api, base);
    Growth growth = growthOf(api, *risen, arbor.tree);
    int cells = tower.edgeCells();
    double[3] kept;
    size_t keptCount = keptRollsAt(growth, risen.segment, cells, kept);
    segment!(Mode.paint)(tower, risen.segment, growth, Trunk.climbed, CLEARED, kept[0 .. keptCount], null);
    int bottom = risen.segment * cells;
    if (isClimbedAt(growth, risen.segment, cells)) {
        if (isDeckAt(growth, risen.segment, cells)) {
            deck(tower, arbor.materials);
            vines(tower, growth, risen.segment, arbor.materials.vine);
            if (isHutAt(growth, risen.segment)) {
                hut(tower, arbor.materials);
            }
            if (isBalconyDeck(growth, risen.segment, risen.ground, tower.edgeCells())) {
                balcony(tower, growth, risen.segment, *arbor);
            }
        }
        climb(tower, bottom, risen.ground, arbor.materials);
    }
}

enum double CLEARED = DECK_OUT + TIP_LEAVES.largest;
enum uint GREAT_TREE_AREA = tagNamed("horospheres:great-tree-area");
enum uint CROWN_AREA = tagNamed("horospheres:tree-crown-area");
enum uint DECK_AREA = tagNamed("arbor:deck-area");
enum uint STAIR_AREA = tagNamed("arbor:stair-area");
enum int DECK_HEADROOM = HUT_WALLS + 1;
enum double ON_LIMB_CELLS = 2.5;
enum uint KEPT_PLANS = 4;

enum Among : ubyte {
    none,
    limb,
    crown,
}

struct Near {
    double reach;
    double around;
}

struct KeptPlan {
    ulong tree;
    int segment;
    Trunk trunk;
    Plan plan;
    Near[MOST_TRACED] near;
    double whole;
}

struct KeptPlans {
    KeptPlan[KEPT_PLANS] items;
    uint count;
    uint next;
}

Trunk trunkOf(ref const Traced traced) {
    if (traced.tile is &tile) {
        return Trunk.climbed;
    } else {
        return Trunk.bare;
    }
}

bool isKept(ref const KeptPlan kept, Growth growth, int segment, Trunk trunk) {
    return kept.tree == growth.tree && kept.segment == segment && kept.trunk == trunk;
}

double nearOf(ref const Reach reach, double cell) {
    final switch (reach.bough) {
        case Bough.crown:
            return (reach.length * ORDERS[0].length + TIP_LEAVES.largest) * cell;
        case Bough.limb:
            return (reach.radius + ON_LIMB_CELLS) * cell;
    }
}

void measureNear(ref KeptPlan kept, double cell) {
    double outer = 0;
    foreach (index, ref reach; kept.plan.slice()) {
        double near = nearOf(reach, cell);
        kept.near[index] = Near(cosh(near), cosh(reach.spread + near));
        outer = higherOf(outer, siteDistance(reach.points[reach.middle]) + reach.spread + near);
    }
    kept.whole = cosh(outer);
}

const(KeptPlan)* planOf(Turtle tower, Growth growth, int segment, Trunk trunk, double cell, ref KeptPlans keptPlans) {
    uint index = 0;
    while (index < keptPlans.count && !isKept(keptPlans.items[index], growth, segment, trunk)) {
        index += 1;
    }
    if (index < keptPlans.count) {
        return &keptPlans.items[index];
    } else {
        KeptPlan* made = &keptPlans.items[keptPlans.next];
        made.tree = growth.tree;
        made.segment = segment;
        made.trunk = trunk;
        double[3] kept;
        final switch (trunk) {
            case Trunk.bare:
                planned(tower, segment, growth, trunk, 0, null, &made.plan);
                break;
            case Trunk.climbed:
                size_t count = keptRollsAt(growth, segment, tower.edgeCells(), kept);
                planned(tower, segment, growth, trunk, CLEARED, kept[0 .. count], &made.plan);
                break;
        }
        measureNear(*made, cell);
        keptPlans.next = (keptPlans.next + 1) % KEPT_PLANS;
        if (keptPlans.count < KEPT_PLANS) {
            keptPlans.count += 1;
        }
        return made;
    }
}

double kleinOf(Turtle site, double grid) {
    if (grid < 0) {
        return -site.gridKlein(-grid);
    } else {
        return site.gridKlein(grid);
    }
}

double edgeOf(Turtle site) {
    return 2 * atanh(site.gridKlein(site.edgeCells() / 2.0));
}

double[4] pointAt(Turtle site, Spot spot, double edge) {
    int cells = site.edgeCells();
    double level = floor(spot.z / cells);
    double local = spot.z - level * cells;
    double rise = site.gridKlein(local);
    if (local > cells / 2.0) {
        rise = -site.gridKlein(cells - local);
        level += 1;
    }
    double x = kleinOf(site, spot.x);
    double y = kleinOf(site, spot.y);
    double scale = 1 / sqrt(1 - x * x - y * y - rise * rise);
    double shift = level * edge;
    double[4] at = [x * scale, y * scale, rise * scale * cosh(shift) + scale * sinh(shift), rise * scale * sinh(shift) + scale * cosh(shift)];
    return at;
}

bool isNear(ref const Reach reach, Near near, ref const double[4] body) {
    if (!(coshApart(reach.points[reach.middle], body) < near.around)) {
        return false;
    } else {
        uint index = 0;
        while (index < reach.count && !(coshApart(reach.points[index], body) < near.reach)) {
            index += 1;
        }
        return index < reach.count;
    }
}

Among amongReach(ref const Reach reach, Near near, ref const double[4] body) {
    if (!isNear(reach, near, body)) {
        return Among.none;
    } else {
        final switch (reach.bough) {
            case Bough.crown:
                return Among.crown;
            case Bough.limb:
                return Among.limb;
        }
    }
}

Among amongOf(ref const KeptPlan kept, ref const double[4] body) {
    Among found = Among.none;
    if (body[3] < kept.whole) {
        foreach (index, ref reach; kept.plan.slice()) {
            found = higherOf(found, amongReach(reach, kept.near[index], body));
        }
    }
    return found;
}

RoomTag builtRoomAt(Growth growth, int segment, int cells, Trunk trunk, Spot at) {
    double across = sqrt(at.x * at.x + at.y * at.y);
    if (trunk != Trunk.climbed || !isClimbedAt(growth, segment, cells) || across < TREAD_IN) {
        return RoomTag.init;
    } else if (isDeckAt(growth, segment, cells) && across < DECK_OUT && !(at.z < 1) && at.z < 1 + DECK_HEADROOM) {
        return RoomTag.of(DECK_AREA);
    } else if (across < TREAD_OUT && segment * cells + at.z > growth.ground) {
        return RoomTag.of(STAIR_AREA);
    } else {
        return RoomTag.init;
    }
}

RoomTag treeRoom(const(Api)* api, Site site, const(Risen)* risen, Spot at, void* state) {
    Arbor* arbor = &stateOf!Arbor(state);
    Traced here = api.retrace(api, site);
    Turtle tower = Turtle(api, here.site);
    Growth growth = growthOf(api, *risen, arbor.tree);
    int cells = tower.edgeCells();
    RoomTag found = builtRoomAt(growth, risen.segment, cells, trunkOf(here), at);
    if (!found.exists) {
        double edge = edgeOf(tower);
        double cell = edge / cells;
        double[4] body = pointAt(tower, at, edge);
        Among among = amongOf(*planOf(tower, growth, risen.segment, trunkOf(here), cell, arbor.kept), body);
        if (among != Among.crown) {
            Traced lower = api.retrace(api, tower.forward(-1).site);
            Turtle below = Turtle(api, lower.site);
            double[4] beneath = pointAt(below, below.probeSpot(), edge);
            among = higherOf(among, amongOf(*planOf(below, growth, risen.segment - 1, trunkOf(lower), cell, arbor.kept), beneath));
        }
        final switch (among) {
            case Among.none:
                break;
            case Among.limb:
                found = RoomTag.of(GREAT_TREE_AREA);
                break;
            case Among.crown:
                found = RoomTag.of(CROWN_AREA);
                break;
        }
    }
    return found;
}

void plant(const(Api)* api, Site at, const(Arbor)* arbor) {
    KindId kind = api.horosphere(api, 0, HorosphereForm.upright, TREE_TAG, &tile, &arbor, arbor.sizeof);
    api.openHorosphere(api, at, kind, TREE_EDGES);
}

const(Arbor)* enteredArbor(const(void)* data) {
    return cast(const(Arbor)*) dataOf!Entered(data).state;
}

void route(Turtle tower) {
    Offset foot = onWedge(0, TREAD_OUT + 2);
    tower.stop(foot.x, foot.y, 0);
    foreach (tread; 0 .. ROUTE_TURNS * TURN_TREADS) {
        Offset at = onWedge(tread, ROUTE_RADIUS);
        tower.stop(at.x, at.y, tread + 1);
    }
}

void landmark(const(Api)* api, Site at, const(void)* data) {
    plant(api, at, enteredArbor(data));
}

void world(const(Api)* api, Site at, const(void)* data) {
    const(Arbor)* arbor = enteredArbor(data);
    plant(api, at, arbor);
    api.tile(api, &typedTile!(lawn, Material), &arbor.materials.lawn, Material.sizeof);
    api.worldLook(api, LOOK);
    Turtle tower = Turtle(api, at).columnSite();
    route(tower);
    tower.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}

immutable Dependency[2] NEEDS = [dependencyOn(BASE), dependencyOn("horospheres")];
immutable Manifest MANIFEST = Manifest("arbor", FIRST_VERSION, NEEDS[], null, &resolve, null, null, import("plugins/arbor/arbor.decl"), import("plugins/arbor/arbor.content"), Arbor.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "arbor", "Arbor", &world);
    RisingKind rising = RisingKind(ROOT_SHARE, HorosphereForm.upright, TREE_TAG, &tile, LOOK);
    rising.heights = TREE_HEIGHTS;
    registry.addKind(registry, "arbor", &rising);
    registry.addLandmark(registry, "arbor", &landmark);
    registry.addRooms(registry, "horospheres:tree", &treeRoom);
}
