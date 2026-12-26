module plugins.blocks.lots;

import contract.flags : Flags;
import contract.material : Material;
import contract.site : SitePart, Span, Spot;
import contract.tags : RoomTag, tagNamed;
import plugins.blocks.blocks : District, FRONT, Materials, Root, Streets, Zoning, isOnRiver, probeOwner, probeRootVertex;
import plugins.blocks.parks : districtBeside, isParkland, streetTree;
import plugins.blocks.river : UNDER_DECK;
import plugins.buildings.building : Form, Palette, Plot, Spec, Traits, pickCrown, widened;
import types = plugins.buildings.types;
import plugins.connector.connector : connect;
import plugins.turtle.turtle : CORNER_WAYS, FACE_CORNERS, PERCENT, PORT, Side, Turtle, aroundCorner, at, boxOf, boxesAround, centered, floorDiv, higherOf, isWithin, lowerOf, mixed, rimBoxes, upright;

enum ulong SEED_SALT = 0x53454544;
enum ulong BED_SALT = 0x42454453;
enum ulong STONE_SALT = 0x53544F4E;
enum uint MOST_INSET = 1;
enum uint MOST_PIECES = 4;
enum int PARKING_SPACING = 3;
enum int CROWN_ROOM = 10;
enum int PORT_FRAME = 6;
enum int ROUTE_STORIES = 2;
enum int ROUTE_BUILDING_STORIES = 4;
enum int TREE_INSET = 3;
enum int FOUNTAIN_HALF = 3;
enum int GARDEN_PATH = 1;
enum int GARDEN_EDGE = 2;
enum int GROVE_SPACING = 5;
enum int STONES = 4;
enum int STONE_SPREAD = 4;
enum int STONE_HALF = 2;
enum int MOST_STONE = 4;

struct Area {
    Turtle site;
    Turtle tower;
    Span side;
}

Area areaOf(Turtle site) {
    Turtle tower = upright(site);
    return Area(site, tower, sideOf(tower, FRONT));
}

Span sideOf(Turtle tower, int front) {
    Span column = tower.column();
    return Span(column.low + front, column.high - front);
}

void tree(Turtle site, int x, int y, ref const Materials materials) {
    Turtle[CORNER_WAYS] quarters = aroundCorner(site);
    if (x >= 0 && y >= 0) {
        streetTree(quarters[0], x, y, materials);
    } else if (y >= 0) {
        streetTree(quarters[1], y, -x - 1, materials);
    } else if (x < 0) {
        streetTree(quarters[2], -x - 1, -y - 1, materials);
    } else {
        streetTree(quarters[3], -y - 1, x, materials);
    }
}

void pave(Area area, Material material) {
    area.tower.paint(material, boxOf(area.side, area.side, Span(-1, 0)));
}

void paveAroundPort(Area area, Material material) {
    Span hole = centered(PORT);
    foreach (box; boxesAround(area.side, area.side, hole, hole, Span(-1, 0))) {
        area.tower.paint(material, box);
    }
}

void portRing(Turtle tower, Material material, Span z) {
    Span ring = centered(PORT + 1);
    foreach (box; rimBoxes(ring, ring, z)) {
        tower.paint(material, box);
    }
}

void portFrame(Turtle tower, ref const Materials materials) {
    portRing(tower, materials.kerb, at(1));
    portRing(tower, materials.frame, at(PORT_FRAME));
    foreach (x; [-PORT - 1, PORT]) {
        foreach (y; [-PORT - 1, PORT]) {
            tower.paint(materials.frame, boxOf(at(x), at(y), Span(1, PORT_FRAME)));
        }
    }
}

void plant(Area area, ref const Materials materials) {
    int low = area.side.low + TREE_INSET - 1;
    int high = area.side.high - TREE_INSET + 1;
    foreach (x; [low, high]) {
        foreach (y; [low, high]) {
            tree(area.site, x, y, materials);
        }
    }
}

void fountain(Turtle tower, ref const Materials materials) {
    Span basin = centered(FOUNTAIN_HALF);
    Span middle = centered(1);
    tower.paint(materials.basin, boxOf(basin, basin, at(1)));
    tower.paint(materials.water, boxOf(widened(basin, -1), widened(basin, -1), at(1)));
    tower.paint(materials.basin, boxOf(middle, middle, Span(1, 2)));
    tower.paint(materials.water, boxOf(middle, middle, at(3)));
}

void pond(Area area, ref const Materials materials) {
    Span wide = widened(area.side, -1);
    Span narrow = widened(area.side, -3);
    area.tower.paint(materials.pondBed, boxOf(wide, narrow, at(-1)));
    area.tower.paint(materials.pondBed, boxOf(narrow, wide, at(-1)));
    area.tower.paint(materials.water, boxOf(wide, narrow, at(0)));
    area.tower.paint(materials.water, boxOf(narrow, wide, at(0)));
}

void garden(Area area, ulong seed, ref const Materials materials) {
    Span path = centered(GARDEN_PATH);
    Span ground = at(0);
    area.tower.paint(Material.none, boxOf(path, area.side, ground));
    area.tower.paint(Material.none, boxOf(area.side, path, ground));
    area.tower.paint(materials.path, boxOf(path, area.side, at(-1)));
    area.tower.paint(materials.path, boxOf(area.side, path, at(-1)));
    uint bed = 0;
    foreach (x; [Span(area.side.low + GARDEN_EDGE, path.low - GARDEN_EDGE), Span(path.high + GARDEN_EDGE, area.side.high - GARDEN_EDGE)]) {
        foreach (y; [Span(area.side.low + GARDEN_EDGE, path.low - GARDEN_EDGE), Span(path.high + GARDEN_EDGE, area.side.high - GARDEN_EDGE)]) {
            area.tower.paint(materials.beds.items[mixed(seed, BED_SALT + bed) % materials.beds.count], boxOf(x, y, at(1)));
            bed += 1;
        }
    }
}

void grove(Area area, ref const Materials materials) {
    foreach (across; -1 .. 2) {
        foreach (along; -1 .. 2) {
            if (across != 0 || along != 0) {
                tree(area.site, across * GROVE_SPACING, along * GROVE_SPACING, materials);
            }
        }
    }
}

void outcrop(Area area, ulong seed, ref const Materials materials) {
    foreach (stone; 0 .. STONES) {
        ulong rolled = mixed(seed, STONE_SALT + stone);
        int x = cast(int)(rolled % (2 * STONE_SPREAD + 1)) - STONE_SPREAD;
        int y = cast(int)((rolled >> 8) % (2 * STONE_SPREAD + 1)) - STONE_SPREAD;
        int tall = 1 + cast(int)((rolled >> 16) % MOST_STONE);
        foreach (level; 0 .. tall) {
            int half = STONE_HALF - level / 2;
            area.tower.paint(materials.outcrop, boxOf(Span(x - half, x + half), Span(y - half, y + half - 1), at(level + 1)));
        }
    }
}

void parking(Area area, ref const Materials materials) {
    pave(area, materials.road);
    int x = area.side.low + 1;
    while (x <= area.side.high) {
        foreach (y; [Span(area.side.low + 1, area.side.low + 4), Span(area.side.high - 4, area.side.high - 1)]) {
            area.tower.paint(materials.marking, boxOf(at(x), y, at(0)));
        }
        x += PARKING_SPACING;
    }
}

void yard(Area area, ref const Materials materials) {
    Span half = Span(0, area.side.high);
    area.tower.paint(materials.park, boxOf(half, area.side, Span(-1, 0)));
}

void yardTrees(Area area, ref const Materials materials) {
    tree(area.site, FRONT, area.side.low + TREE_INSET, materials);
    tree(area.site, FRONT, area.side.high - TREE_INSET, materials);
}

enum Division : ubyte {
    whole,
    halves,
    quarters,
    yard,
}

struct Pieces {
    Plot[MOST_PIECES] items;
    uint count;

    void add(Plot plot) {
        items[count] = plot;
        count += 1;
    }

    const(Plot)[] slice() const return {
        return items[0 .. count];
    }
}

struct Chosen {
    const(Traits)* traits;
    Division division;
    Spec[MOST_PIECES] specs;
    uint count;

    const(Spec)[] slice() const return {
        return specs[0 .. count];
    }
}

Division divisionOf(uint rolled, ref const Traits traits) {
    if (rolled < traits.halvesPercent) {
        return Division.halves;
    } else if (rolled < traits.halvesPercent + traits.quartersPercent) {
        return Division.quarters;
    } else if (rolled < traits.halvesPercent + traits.quartersPercent + traits.yardPercent) {
        return Division.yard;
    } else {
        return Division.whole;
    }
}

Flags!Side joinedOn(const(Side)[] sides...) {
    Flags!Side joined;
    foreach (side; sides) {
        joined.set(side);
    }
    return joined;
}

Pieces piecesOf(Turtle site, Division division) {
    Turtle tower = upright(site);
    Pieces pieces;
    Span side = sideOf(tower, FRONT);
    Span low = Span(side.low, -1);
    Span high = Span(0, side.high);
    final switch (division) {
        case Division.whole:
            Span inset = sideOf(tower, FRONT + cast(int) site.pick(MOST_INSET + 1));
            pieces.add(Plot(inset, inset, Side.yHigh));
            break;
        case Division.halves:
            pieces.add(Plot(low, side, Side.yHigh, joinedOn(Side.xHigh)));
            pieces.add(Plot(high, side, Side.yLow, joinedOn(Side.xLow)));
            break;
        case Division.quarters:
            pieces.add(Plot(low, low, Side.yLow, joinedOn(Side.xHigh, Side.yHigh)));
            pieces.add(Plot(high, low, Side.yLow, joinedOn(Side.xLow, Side.yHigh)));
            pieces.add(Plot(low, high, Side.yHigh, joinedOn(Side.xHigh, Side.yLow)));
            pieces.add(Plot(high, high, Side.yHigh, joinedOn(Side.xLow, Side.yLow)));
            break;
        case Division.yard:
            pieces.add(Plot(low, side, Side.yHigh));
            break;
    }
    return pieces;
}

Chosen chosenFor(Turtle site, ref const District district, ref const Root root) {
    const(Traits)* traits = &district.types.items[site.pick(district.types.count)];
    Span range = traits.stories;
    const(Palette)[] options = traits.palettes.slice();
    Chosen chosen = Chosen(traits, divisionOf(site.pick(PERCENT), *traits));
    Pieces pieces = piecesOf(site, chosen.division);
    ulong seed = site.probeHash(SitePart.vertex);
    foreach (index, plot; pieces.slice()) {
        int count = fit(site, site.pickBetween(range.low, mostStoriesOf(range, district)), traits.story);
        Palette palette = options[site.pick(cast(uint) options.length)];
        if (count >= 1) {
            chosen.specs[chosen.count] = Spec(count, traits.story, palette, plot, mixed(seed, SEED_SALT + index), 0, &root.blocks.buildings);
            chosen.count += 1;
        }
    }
    return chosen;
}

double reachAbove(ref const Zoning zoning) {
    int most = ROUTE_BUILDING_STORIES * zoning.route.story;
    foreach (ref district; zoning.districts.slice()) {
        foreach (ref traits; district.types.slice()) {
            most = higherOf(most, mostStoriesOf(traits.stories, district) * traits.story);
        }
    }
    return most + CROWN_ROOM + 1;
}

int mostStoriesOf(Span range, ref const District district) {
    return higherOf(range.low, lowerOf(range.high, district.mostStories));
}

int fit(Turtle site, int stories, int story) {
    int room = CROWN_ROOM + 1;
    int fitting = floorDiv(site.probeBalance(stories * story + room) - room, story);
    return lowerOf(stories, fitting);
}

enum Holding : ubyte {
    plaza,
    river,
    port,
    lawn,
    pond,
    garden,
    grove,
    outcrop,
    square,
    fountain,
    parking,
    open,
    building,
    parkland,
}

immutable Holding[5] PARKS = [Holding.lawn, Holding.pond, Holding.garden, Holding.grove, Holding.outcrop];

enum Planning : ubyte {
    painting,
    asking,
}

struct LotPlan {
    Turtle site;
    Holding holding;
    Chosen chosen;
}

struct TilePlan {
    LotPlan[FACE_CORNERS] items;
    size_t count;

    void add(LotPlan lot) {
        items[count] = lot;
        count += 1;
    }

    const(LotPlan)[] slice() const return {
        return items[0 .. count];
    }
}

Turtle rootSiteAmong(ref const Turtle[CORNER_WAYS] quarters, ref const Root root) {
    size_t index = 0;
    while (index < CORNER_WAYS && quarters[index].probeHash(SitePart.face) != root.face) {
        index += 1;
    }
    if (index < CORNER_WAYS) {
        return quarters[index];
    } else {
        return quarters[0];
    }
}

Chosen routeBuilding(Turtle site, ref const Root root) {
    const(Traits)* traits = &root.blocks.zoning.route;
    Span side = sideOf(upright(site), FRONT);
    Chosen chosen = Chosen(traits, Division.whole);
    chosen.specs[0] = Spec(ROUTE_BUILDING_STORIES, traits.story, traits.palettes.items[0], Plot(side, side, Side.yHigh), site.probeHash(SitePart.vertex), ROUTE_STORIES, &root.blocks.buildings);
    chosen.count = 1;
    return chosen;
}

LotPlan lotAt(ref const Turtle[CORNER_WAYS] quarters, ref const District district, ref const Root root) {
    bool rooted = probeRootVertex(quarters[0], root);
    bool plaza = rooted && root.isRisen();
    if (!plaza) {
        plaza = quarters[0].probeRising().exists;
    }
    if (plaza) {
        return LotPlan(quarters[0], Holding.plaza);
    } else if (rooted) {
        Turtle site = rootSiteAmong(quarters, root);
        return LotPlan(site, Holding.building, routeBuilding(site, root));
    } else if (isOnRiver(quarters[0], root.tuning)) {
        return LotPlan(quarters[0], Holding.river);
    } else if (quarters[0].probePort()) {
        return LotPlan(quarters[0], Holding.port);
    } else {
        return rolledLot(quarters[0], district, root);
    }
}

LotPlan settledLot(ref const Turtle[CORNER_WAYS] quarters, ref const District district, ref const Root root) {
    final switch (district.streets) {
        case Streets.paved:
            return lotAt(quarters, district, root);
        case Streets.paths:
            if (isParkland(quarters[0], root)) {
                return LotPlan(quarters[0], Holding.parkland);
            } else {
                return lotAt(quarters, *districtBeside(quarters, root), root);
            }
    }
}

LotPlan rolledLot(Turtle site, ref const District district, ref const Root root) {
    if (site.rollPercent(district.parkPercent)) {
        return LotPlan(site, PARKS[site.pick(PARKS.length)]);
    } else if (site.rollPercent(district.plazaPercent)) {
        if (site.rollPercent(root.tuning.fountainPercent)) {
            return LotPlan(site, Holding.fountain);
        } else {
            return LotPlan(site, Holding.square);
        }
    } else if (site.rollPercent(district.parkingPercent)) {
        return LotPlan(site, Holding.parking);
    } else {
        Chosen chosen = chosenFor(site, district, root);
        if (chosen.count > 0) {
            return LotPlan(site, Holding.building, chosen);
        } else {
            return LotPlan(site, Holding.open);
        }
    }
}

void settleLot(Planning planning)(ref const LotPlan made, ref const Root root) {
    static if (planning == Planning.painting) {
        if (made.holding != Holding.river && isOnRiver(made.site, root.tuning)) {
            Area area = areaOf(made.site);
            area.tower.paint(root.materials.kerb, boxOf(area.side, area.side, UNDER_DECK));
        }
        paintLot(made, root.materials);
    } else {
        if (made.holding == Holding.building) {
            foreach (ref spec; made.chosen.slice()) {
                pickCrown(made.site, made.chosen.traits.form);
            }
        }
    }
}

void paintBuildings(Area area, ref const LotPlan made, ref const Materials materials) {
    pave(area, materials.lot);
    final switch (made.chosen.division) {
        case Division.whole:
        case Division.halves:
        case Division.quarters:
            break;
        case Division.yard:
            yard(area, materials);
            break;
    }
    foreach (ref spec; made.chosen.slice()) {
        types.build(*made.chosen.traits, made.site, spec);
    }
}

void paintLot(ref const LotPlan made, ref const Materials materials) {
    Area area = areaOf(made.site);
    ulong seed = made.site.probeHash(SitePart.vertex);
    final switch (made.holding) {
        case Holding.plaza:
            pave(area, materials.plaza);
            break;
        case Holding.river:
        case Holding.parkland:
            break;
        case Holding.port:
            paveAroundPort(area, materials.plaza);
            portFrame(area.tower, materials);
            break;
        case Holding.lawn:
        case Holding.grove:
            pave(area, materials.park);
            break;
        case Holding.pond:
            pave(area, materials.park);
            pond(area, materials);
            break;
        case Holding.garden:
            pave(area, materials.park);
            garden(area, seed, materials);
            break;
        case Holding.outcrop:
            pave(area, materials.park);
            outcrop(area, seed, materials);
            break;
        case Holding.square:
        case Holding.open:
            pave(area, materials.plaza);
            break;
        case Holding.fountain:
            pave(area, materials.plaza);
            fountain(area.tower, materials);
            break;
        case Holding.parking:
            parking(area, materials);
            break;
        case Holding.building:
            paintBuildings(area, made, materials);
            break;
    }
}

void plantLot(ref const LotPlan made, ref const Materials materials) {
    Area area = areaOf(made.site);
    final switch (made.holding) {
        case Holding.port:
        case Holding.lawn:
        case Holding.square:
        case Holding.open:
        case Holding.fountain:
            plant(area, materials);
            break;
        case Holding.grove:
            grove(area, materials);
            break;
        case Holding.building:
            if (made.chosen.division == Division.yard) {
                yardTrees(area, materials);
            }
            break;
        case Holding.plaza:
        case Holding.river:
        case Holding.pond:
        case Holding.garden:
        case Holding.outcrop:
        case Holding.parking:
        case Holding.parkland:
            break;
    }
}

void planTile(Planning planning)(ref const Turtle[FACE_CORNERS] corners, ref const District district, ref const Root root, ref TilePlan plan) {
    foreach (corner; corners) {
        Turtle[CORNER_WAYS] quarters = aroundCorner(corner);
        if (probeOwner(quarters)) {
            LotPlan made = settledLot(quarters, district, root);
            settleLot!planning(made, root);
            plan.add(made);
        }
    }
    static if (planning == Planning.painting) {
        foreach (ref lot; plan.slice()) {
            if (root.isRisen() && probeRootVertex(lot.site, root)) {
                connect(lot.site, root.risen, root.tag, root.connection);
            }
        }
    }
}

enum uint HOUSE_AREA = tagNamed("blocks:house-area");
enum uint APARTMENTS_AREA = tagNamed("blocks:apartments-area");
enum uint SHOP_AREA = tagNamed("blocks:shop-area");
enum uint OFFICES_AREA = tagNamed("blocks:offices-area");
enum uint HALL_AREA = tagNamed("blocks:hall-area");
enum uint WAREHOUSE_AREA = tagNamed("blocks:warehouse-area");
enum uint PARK_AREA = tagNamed("blocks:park-area");
enum int PARK_LOWEST = -6;

struct HeldPiece {
    Span x;
    Span y;
    int top;
}

struct HeldLot {
    ulong vertex;
    ulong ahead;
    ulong aside;
    Holding holding;
    Form form;
    int story;
    HeldPiece[MOST_PIECES] pieces;
    uint count;
}

struct Holdings {
    ulong face;
    HeldLot[FACE_CORNERS] lots;
    uint count;

    const(HeldLot)* find(ulong vertex) const return {
        uint index = 0;
        while (index < count && lots[index].vertex != vertex) {
            index += 1;
        }
        if (index < count) {
            return &lots[index];
        } else {
            return null;
        }
    }
}

Holdings holdingsOf(ref const TilePlan plan, ulong face) {
    Holdings made;
    made.face = face;
    foreach (ref planned; plan.slice()) {
        HeldLot held = HeldLot(planned.site.probeHash(SitePart.vertex), planned.site.probeHash(SitePart.edge), planned.site.right().probeHash(SitePart.edge), planned.holding);
        if (planned.holding == Holding.building) {
            held.form = planned.chosen.traits.form;
            held.story = planned.chosen.traits.story;
            foreach (ref spec; planned.chosen.slice()) {
                held.pieces[held.count] = HeldPiece(spec.plot.x, spec.plot.y, spec.top());
                held.count += 1;
            }
        }
        made.lots[made.count] = held;
        made.count += 1;
    }
    return made;
}

Turtle ownerOf(Turtle corner) {
    Turtle owner = corner;
    ulong most = corner.probeHash(SitePart.face);
    foreach (quarter; aroundCorner(corner)[1 .. $]) {
        ulong hash = quarter.probeHash(SitePart.face);
        if (hash > most) {
            most = hash;
            owner = quarter;
        }
    }
    return owner;
}

float reachToward(ulong edge, ref const Turtle[CORNER_WAYS] quarters, Spot at) {
    if (quarters[0].probeHash(SitePart.edge) == edge) {
        return at.x;
    } else if (quarters[1].probeHash(SitePart.edge) == edge) {
        return at.y;
    } else if (quarters[2].probeHash(SitePart.edge) == edge) {
        return -at.x;
    } else {
        return -at.y;
    }
}

Spot spotInLot(ref const HeldLot lot, Turtle quarter, Spot at) {
    Turtle[CORNER_WAYS] quarters = aroundCorner(quarter);
    return Spot(reachToward(lot.ahead, quarters, at), reachToward(lot.aside, quarters, at), at.z);
}

RoomTag useOf(ref const HeldLot lot, float z) {
    final switch (lot.form) {
        case Form.brownstone:
        case Form.rowhouse:
            return RoomTag.of(HOUSE_AREA);
        case Form.civic:
            return RoomTag.of(HALL_AREA);
        case Form.glass:
            return RoomTag.of(OFFICES_AREA);
        case Form.warehouse:
            return RoomTag.of(WAREHOUSE_AREA);
        case Form.deco:
            return shopUnder(z, lot.story, OFFICES_AREA);
        case Form.modern:
        case Form.tenement:
            return shopUnder(z, lot.story, APARTMENTS_AREA);
    }
}

RoomTag shopUnder(float z, int story, uint above) {
    if (z < story) {
        return RoomTag.of(SHOP_AREA);
    } else {
        return RoomTag.of(above);
    }
}

RoomTag buildingRoomAt(ref const HeldLot lot, Turtle quarter, Spot spot) {
    Spot at = spotInLot(lot, quarter, spot);
    uint index = 0;
    while (index < lot.count && !isInPiece(lot.pieces[index], at)) {
        index += 1;
    }
    if (index < lot.count) {
        return useOf(lot, at.z);
    } else if (lot.holding == Holding.parkland && at.z >= PARK_LOWEST) {
        return RoomTag.of(PARK_AREA);
    } else {
        return RoomTag.init;
    }
}

bool isInPiece(HeldPiece piece, Spot at) {
    return isWithin(at.x, piece.x) && isWithin(at.y, piece.y) && !(at.z < 1) && at.z < piece.top;
}
