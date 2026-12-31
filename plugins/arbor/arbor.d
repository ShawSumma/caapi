module plugins.arbor.arbor;

import core.stdc.math : atanh, ceil, cosh, floor, sinh, sqrt;
import base.flags : Flags;
import base.own : Own;
import common.material : Material;
import common.worldgen.api : Api, Declare, dataOf;
import common.worldgen.greattree : GreatTree;
import common.worldgen.grounds : GroundKind, HorosphereForm, Risen, Traced, typedTile;
import common.worldgen.sighting : Sighting;
import common.worldgen.site : Site, SitePart, Span, Spot;
import common.worldgen.tags : KindTag, RoomTag, roomTag;
import common.worldgen.world : Entered;
import plugins.canopy.canopy : CANOPY_AREA, climbingVine, growTier, openedOver, vineTurn;
import plugins.canopy.plan : Canopy, CanopyMaterials = Materials, Islet, cellOf, deckIslet, heightOf;
import plugins.connector.flight : besideTrunk, footSpread, leap;
import plugins.connector.settings : ConnectorMaterials = Materials;
import plugins.grounds.tags : GREAT_TREE_AREA, TREE, TREETOP_AREA, WILD;
import plugins.skies.garden : GARDEN;
import plugins.tree.tree : Arc, Bough, Growth, Plan, Reach, Room, TREE_HEIGHTS, growthOf, planned, segment, segmentAbove, siteDistance;
import plugins.turtle.lorentz : minkowski;
import plugins.turtle.turtle : Offset, Recent, Rows, STAIR_HEADROOM, TREAD_THICKNESS, TURN_TREADS, Turtle, at, between, boxOf, floorMod, higherOf, laidFlat, lawn, mixed, onWedge, recentIn, ringRows, roll, signedKleinOf, treadSpan, upright, wedgeRows;

struct TreeDeck {
}

struct TreeStairs {
}

enum RoomTag DECK_AREA = roomTag!TreeDeck;
enum RoomTag STAIR_AREA = roomTag!TreeStairs;
enum double CROWN_EDGES = 1.13;
enum double TREAD_INTO_TRUNK = 1;
enum double ROOM_OFF_TRUNK = 1.5;
enum double TREAD_OUT = 8.5;
enum double DECK_OUT = 9.5;
enum double RAIL_IN = 8.5;
enum double ROUTE_RADIUS = 6.5;
enum int BURIED_TREADS = 8;
enum int DECK_EVERY = 3;
enum int LOWEST_DECK = 2;
enum int ROUTE_TURNS = 4;
enum int BENCH_TREAD = 3;
enum uint TREE_EDGES = 2;
immutable Spot SPAWN = Spot(10, 10, 0);

struct Materials {
    Material step;
    Material deck;
    Material post;
    Material lawn;
    Material bench;
    Material vine;
    Material creeper;
}

struct Habits {
    double stair = 0.6;
    double vine = 0.6;
    double islanded = 0.5;
    double leastIslands = 0.35;
    double rainbow = 0.35;
}

enum Habits EVERYTHING = Habits(1, 1, 1, 0.6, 1);

struct Arbor {
    Materials materials;
    GreatTree tree;
    const(Canopy)* canopy;
    ConnectorMaterials connector;
}

struct Planted {
    const(Arbor)* arbor;
    Habits habits;
}

enum ulong STAIR_SALT = 0x53544149;
enum ulong ROPE_SALT = 0x524F5045;
enum ulong ISLANDED_SALT = 0x49534C41;
enum ulong ISLANDS_SALT = 0x49534C53;
enum ulong STOREY_SALT = 0x53544F52;

enum ulong RAINBOW_SALT = 0x5241494E;

enum WayUp : ubyte {
    stair,
    vine,
    rainbow,
}

struct Habit {
    Flags!WayUp waysUp;
    double islands = 0;
}

Habit habitOf(ulong tree, Habits habits) {
    Habit made;
    bool isStaired = roll(tree, STAIR_SALT) < habits.stair;
    made.waysUp.put(WayUp.stair, isStaired);
    made.waysUp.put(WayUp.vine, !isStaired || roll(tree, ROPE_SALT) < habits.vine);
    made.waysUp.put(WayUp.rainbow, roll(tree, RAINBOW_SALT) < habits.rainbow);
    if (roll(tree, ISLANDED_SALT) < habits.islanded) {
        made.islands = between(tree, ISLANDS_SALT, habits.leastIslands, 1);
    }
    return made;
}

enum Storey : ubyte {
    open,
    planks,
    islands,
}

enum int RAINBOW_STOREY = 2;
enum int RAINBOW_CLEAR = 20;
enum double RAINBOW_TURN = 0;
enum double RAINBOW_ARC = 32;

bool hasRainbow(Growth growth, Habit habit, double edge) {
    return habit.waysUp.has(WayUp.rainbow) && growth.ground <= RAINBOW_STOREY * edge - RAINBOW_CLEAR;
}

Storey storeyAt(Growth growth, Habit habit, int segment, double edge) {
    if (segment == RAINBOW_STOREY && hasRainbow(growth, habit, edge) && !habit.waysUp.has(WayUp.stair)) {
        return Storey.planks;
    } else if (floorMod(segment, DECK_EVERY) != 0 || segment < segmentAbove(growth, edge) + LOWEST_DECK) {
        return Storey.open;
    } else if (roll(mixed(growth.tree, segment), STOREY_SALT) < habit.islands) {
        return Storey.islands;
    } else {
        return Storey.planks;
    }
}

int firstDeck(Growth growth, double edge) {
    int segment = segmentAbove(growth, edge) + LOWEST_DECK;
    while (floorMod(segment, DECK_EVERY) != 0) {
        segment += 1;
    }
    return segment;
}

enum double PLANKS_UNDER = 4;
enum double PLANKS_OVER = 7;
enum double ISLANDS_UNDER = 20;
enum double ISLANDS_OVER = 14;
enum double VINE_ARC = 26;

Room roomFor(Growth growth, Habit habit, int segment, double edge) {
    Room room = Room(DECK_OUT + growth.shape.leafReach());
    if (habit.waysUp.has(WayUp.vine)) {
        room.vine = Arc(vineTurn(), VINE_ARC);
    }
    if (hasRainbow(growth, habit, edge) && segment <= RAINBOW_STOREY) {
        room.rainbow = Arc(RAINBOW_TURN, RAINBOW_ARC);
    }
    final switch (storeyAt(growth, habit, segment, edge)) {
        case Storey.open:
            break;
        case Storey.planks:
            room.bareFrom = -1;
            room.bareTo = PLANKS_OVER;
            break;
        case Storey.islands:
            room.bareFrom = -1;
            room.bareTo = ISLANDS_OVER;
            break;
    }
    final switch (storeyAt(growth, habit, segment + 1, edge)) {
        case Storey.open:
            break;
        case Storey.planks:
            room.bareFrom = edge - PLANKS_UNDER;
            room.bareTo = edge + 1;
            break;
        case Storey.islands:
            room.bareFrom = edge - ISLANDS_UNDER;
            room.bareTo = edge + 1;
            break;
    }
    return room;
}

void climb(Turtle tower, int bottom, int ground, double trunk, ref const Materials materials) {
    Rows[TURN_TREADS] treads = wedgeRows(tower.column(), trunk - TREAD_INTO_TRUNK, TREAD_OUT);
    Rows[TURN_TREADS] rooms = wedgeRows(tower.column(), trunk + ROOM_OFF_TRUNK, TREAD_OUT);
    foreach (tread; -STAIR_HEADROOM .. TURN_TREADS) {
        Rows* wedge = &treads[floorMod(tread, TURN_TREADS)];
        Rows* room = &rooms[floorMod(tread, TURN_TREADS)];
        int height = bottom + tread;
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

void deck(Turtle tower, double trunk, ref const Materials materials) {
    Rows floor = ringRows(tower.column(), trunk - TREAD_INTO_TRUNK, DECK_OUT);
    Rows rail = ringRows(tower.column(), RAIL_IN, DECK_OUT);
    tower.fillRows(materials.deck, floor, at(0));
    tower.fillRows(materials.post, rail, at(1));
    Offset bench = onWedge(BENCH_TREAD, RAIL_IN);
    tower.paint(materials.bench, boxOf(at(cast(int) bench.x), at(cast(int) bench.y), at(1)));
}

enum ulong KEPT_SALT = 0x4B45_5054;

enum Keeping : ubyte {
    camp,
    workplace,
    reading,
}

void setOnRail(Turtle tower, int wedge, int height, Material material) {
    Offset spot = onWedge(wedge, RAIL_IN);
    tower.paint(material, boxOf(at(cast(int) floor(spot.x)), at(cast(int) floor(spot.y)), at(height)));
}

void furnished(Turtle tower, ulong deckHash, ref const CanopyMaterials materials) {
    setOnRail(tower, 6, 1, materials.lantern);
    setOnRail(tower, 17, 1, materials.lantern);
    final switch (cast(Keeping)(mixed(deckHash, KEPT_SALT) % (Keeping.max + 1))) {
        case Keeping.camp:
            setOnRail(tower, 8, 1, materials.bedding);
            setOnRail(tower, 9, 1, materials.bedding);
            setOnRail(tower, 11, 1, materials.chest);
            setOnRail(tower, 14, 1, materials.furnace);
            break;
        case Keeping.workplace:
            setOnRail(tower, 8, 1, materials.workbench);
            setOnRail(tower, 10, 1, materials.furnace);
            setOnRail(tower, 12, 1, materials.sieve);
            setOnRail(tower, 14, 1, materials.chest);
            break;
        case Keeping.reading:
            setOnRail(tower, 8, 1, materials.seat);
            setOnRail(tower, 10, 1, materials.shelf);
            setOnRail(tower, 10, 2, materials.pamphlet);
            foreach (wedge; [12, 13, 14]) {
                setOnRail(tower, wedge, 1, materials.shelf);
                setOnRail(tower, wedge, 2, materials.books);
            }
            setOnRail(tower, 15, 1, materials.chest);
            break;
    }
}

enum ulong CREEPER_SALT = 0x56494E45;
enum ulong CREEPER_LENGTH_SALT = 0x564C454E;
enum uint DECK_CREEPERS = 6;
enum int LEAST_CREEPER = 2;
enum int MOST_CREEPER = 6;
enum double CREEPER_OUT = DECK_OUT - 0.5;

void creepers(Turtle tower, Growth growth, int segment, Material stem) {
    ulong deckHash = mixed(growth.tree, segment);
    foreach (creeper; 0 .. DECK_CREEPERS) {
        int slot = cast(int)(mixed(deckHash, CREEPER_SALT + creeper) % TURN_TREADS);
        int length = LEAST_CREEPER + cast(int)(roll(deckHash, CREEPER_LENGTH_SALT + creeper) * (MOST_CREEPER - LEAST_CREEPER + 1));
        Offset hung = onWedge(slot, CREEPER_OUT);
        tower.fill(stem, boxOf(at(cast(int) hung.x), at(cast(int) hung.y), Span(-length, -1)));
    }
}

bool isOverGround(Growth growth, int segment, int cells) {
    return segment * cells + cells > growth.ground - BURIED_TREADS;
}

void tile(const(Api)* api, Site base, ref const Risen risen, ref const Planted planted) {
    const(Arbor)* arbor = planted.arbor;
    Turtle tower = Turtle(api, base);
    Growth growth = growthOf(api, risen, &arbor.tree);
    Habit habit = habitOf(growth.tree, planted.habits);
    int cells = tower.edgeCells();
    Room room = roomFor(growth, habit, risen.segment, cells);
    segment(tower, risen.segment, growth, room);
    if (isOverGround(growth, risen.segment, cells)) {
        final switch (storeyAt(growth, habit, risen.segment, cells)) {
            case Storey.open:
                break;
            case Storey.planks:
                deck(tower, arbor.tree.girth, arbor.materials);
                furnished(tower, mixed(growth.tree, risen.segment), arbor.canopy.materials);
                creepers(tower, growth, risen.segment, arbor.materials.creeper);
                break;
            case Storey.islands:
                Turtle flat = laidFlat(tower);
                Islet islet = deckIslet(flat.probeHash(SitePart.vertex));
                growTier(flat, islet, risen.segment, *arbor.canopy);
                openedOver(tower, arbor.tree.girth + ROOM_OFF_TRUNK, islet);
                break;
        }
        if (habit.waysUp.has(WayUp.stair)) {
            climb(tower, risen.segment * cells, risen.ground, arbor.tree.girth, arbor.materials);
        }
        if (habit.waysUp.has(WayUp.vine) && risen.segment >= segmentAbove(growth, cells)) {
            climbingVine(tower, higherOf(0.0, cast(double)(growth.ground - risen.segment * cells)), arbor.materials.vine);
        }
    }
}

enum int DECK_HEADROOM = 5;
enum int ROOM_UNDER = 16;
enum int ROOM_OVER = 8;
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
    Plan plan;
    Own!Near near;
    double whole;
}

alias KeptPlans = Recent!(KeptPlan, KEPT_PLANS);

double nearOf(ref const Reach reach, double cell, ref const GreatTree tree) {
    final switch (reach.bough) {
        case Bough.crown:
            return (reach.length * tree.limbs.at(2).length + tree.leafReach()) * cell;
        case Bough.limb:
            return (reach.radius + ON_LIMB_CELLS) * cell;
    }
}

void measureNear(ref KeptPlan kept, double cell, ref const GreatTree tree) {
    double outer = 0;
    kept.near = Own!Near.sized(kept.plan.reaches.count);
    foreach (index, ref reach; kept.plan.reaches.slice()) {
        double near = nearOf(reach, cell, tree);
        kept.near.reach(index) = Near(cosh(near), cosh(reach.spread + near));
        outer = higherOf(outer, siteDistance(reach.middle) + reach.spread + near);
    }
    kept.whole = cosh(outer);
}

const(KeptPlan)* planOf(Turtle tower, Growth growth, Habit habit, int segment, double cell, ref KeptPlans keptPlans) {
    bool isSame(ref const KeptPlan kept) {
        return kept.tree == growth.tree && kept.segment == segment;
    }
    const(KeptPlan)* known = recentIn!isSame(keptPlans);
    if (known !is null) {
        return known;
    } else {
        KeptPlan* made = keptPlans.take();
        made.tree = growth.tree;
        made.segment = segment;
        Room room = roomFor(growth, habit, segment, tower.edgeCells());
        planned(tower, segment, growth, room, &made.plan);
        measureNear(*made, cell, *growth.shape);
        return made;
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
    double x = signedKleinOf(site, spot.x);
    double y = signedKleinOf(site, spot.y);
    double scale = 1 / sqrt(1 - x * x - y * y - rise * rise);
    double shift = level * edge;
    double[4] at = [x * scale, y * scale, rise * scale * cosh(shift) + scale * sinh(shift), rise * scale * sinh(shift) + scale * cosh(shift)];
    return at;
}

bool isNear(ref const Reach reach, Near near, ref const double[4] body) {
    if (!(-minkowski(reach.middle, body) < near.around)) {
        return false;
    } else {
        const(double[4])[] points = reach.points.slice();
        size_t index = 0;
        while (index < points.length && !(-minkowski(points[index], body) < near.reach)) {
            index += 1;
        }
        return index < points.length;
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
        foreach (index, ref reach; kept.plan.reaches.slice()) {
            found = higherOf(found, amongReach(reach, kept.near.at(index), body));
        }
    }
    return found;
}

bool isAmongIslands(Growth growth, Habit habit, int segment, double edge, double z) {
    return storeyAt(growth, habit, segment, edge) == Storey.islands || (storeyAt(growth, habit, segment + 1, edge) == Storey.islands && z > edge - ROOM_UNDER) || (storeyAt(growth, habit, segment - 1, edge) == Storey.islands && z < ROOM_OVER);
}

RoomTag builtRoomAt(Growth growth, Habit habit, int segment, int cells, Spot at) {
    double across = sqrt(at.x * at.x + at.y * at.y);
    if (isAmongIslands(growth, habit, segment, cells, at.z)) {
        return CANOPY_AREA;
    } else if (!isOverGround(growth, segment, cells) || across < growth.shape.girth - TREAD_INTO_TRUNK) {
        return RoomTag.init;
    } else if (storeyAt(growth, habit, segment, cells) == Storey.planks && across < DECK_OUT && !(at.z < 1) && at.z < 1 + DECK_HEADROOM) {
        return DECK_AREA;
    } else if (habit.waysUp.has(WayUp.stair) && across < TREAD_OUT && segment * cells + at.z > growth.ground) {
        return STAIR_AREA;
    } else {
        return RoomTag.init;
    }
}

RoomTag treeRoom(const(Api)* api, Site site, const(Risen)* risen, Spot at, const(void)* state, void* memo) {
    const(Arbor)* arbor = &dataOf!Arbor(state);
    KeptPlans* kept = cast(KeptPlans*) memo;
    Traced here = api.retrace(api, site);
    Turtle tower = Turtle(api, here.site);
    Growth growth = growthOf(api, *risen, &arbor.tree);
    Habit habit = habitOf(growth.tree, dataOf!Planted(here.data).habits);
    int cells = tower.edgeCells();
    RoomTag found = builtRoomAt(growth, habit, risen.segment, cells, at);
    if (!found.exists) {
        double edge = edgeOf(tower);
        double cell = edge / cells;
        double[4] body = pointAt(tower, at, edge);
        Among among = amongOf(*planOf(tower, growth, habit, risen.segment, cell, *kept), body);
        if (among != Among.crown) {
            Turtle below = Turtle(api, api.retrace(api, tower.forward(-1).site).site);
            double[4] beneath = pointAt(below, below.probeSpot(), edge);
            among = higherOf(among, amongOf(*planOf(below, growth, habit, risen.segment - 1, cell, *kept), beneath));
        }
        final switch (among) {
            case Among.none:
                break;
            case Among.limb:
                found = GREAT_TREE_AREA;
                break;
            case Among.crown:
                found = TREETOP_AREA;
                break;
        }
    }
    return found;
}

enum int ARRIVAL_OVER = 4;
enum float ARRIVAL_OUT = 7.5f;
enum float ARRIVAL_TOWARD = 12;

bool probeIslands(Turtle vertex, Planted planted, ref Sighting seen) {
    int edge = vertex.edgeCells();
    Growth growth = Growth(vertex.probeHash(SitePart.vertex), cast(int) ceil(vertex.probeRelief()), &planted.arbor.tree);
    int first = firstDeck(growth, edge);
    if (storeyAt(growth, habitOf(growth.tree, planted.habits), first, edge) != Storey.islands) {
        return false;
    } else {
        Turtle trunk = upright(vertex).forward(first).rebased();
        float stand = deckIslet(laidFlat(trunk).probeHash(SitePart.vertex)).top + ARRIVAL_OVER;
        seen = Sighting(trunk.site, Spot(ARRIVAL_OUT, 0.5f, stand), Spot(ARRIVAL_TOWARD, 0.5f, stand));
        return true;
    }
}

void declareTree(const(Declare)* declare, double odds, Planted planted) {
    GroundKind kind = {tag: TREE, form: HorosphereForm.upright, odds: odds, tile: &typedTile!(tile, Planted), data: &planted, size: Planted.sizeof, crownEdges: CROWN_EDGES};
    declare.horosphere(declare, &kind);
    declare.heights(declare, TREE, TREE_HEIGHTS);
    declare.foot(declare, TREE, &typedTile!(foot, Planted), &planted, Planted.sizeof, footSpread());
}

void foot(const(Api)* api, Site site, ref const Risen risen, ref const Planted planted) {
    Turtle tower = Turtle(api, site).pitchUp();
    Growth growth = growthOf(api, risen, &planted.arbor.tree);
    if (hasRainbow(growth, habitOf(growth.tree, planted.habits), tower.edgeCells()) && isRainbowGround(risen.lower)) {
        double cell = cellOf(tower);
        double height = heightOf(tower, RAINBOW_STOREY * tower.edgeCells() + 1) * cell;
        leap(tower, risen.edges, besideTrunk(height, atanh(tower.gridKlein(TREAD_OUT))), planted.arbor.connector);
    }
}

bool isRainbowGround(KindTag ground) {
    return ground == WILD || ground == GARDEN;
}

void route(Turtle tower) {
    Offset foot = onWedge(0, TREAD_OUT + 2);
    tower.stop(foot.x, foot.y, 0);
    foreach (tread; 0 .. ROUTE_TURNS * TURN_TREADS) {
        Offset at = onWedge(tread, ROUTE_RADIUS);
        tower.stop(at.x, at.y, tread + 1);
    }
}

void world(const(Declare)* declare, Site at, const(Entered)* entered) {
    const(Arbor)* arbor = cast(const(Arbor)*) entered.state;
    GroundKind land = {tag: WILD, form: HorosphereForm.solid, tile: &typedTile!(lawn, Material), data: &arbor.materials.lawn, size: Material.sizeof};
    declare.horosphere(declare, &land);
    declare.rooted(declare, WILD);
    declareTree(declare, 0, Planted(arbor, EVERYTHING));
    declare.openHorosphere(declare, at, TREE, TREE_EDGES);
    Turtle tower = Turtle(&declare.api, declare.columnSite(declare, at));
    route(tower);
    tower.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}
