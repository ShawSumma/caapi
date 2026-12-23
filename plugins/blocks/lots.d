module plugins.blocks.lots;

import contract.material : Material;
import contract.site : SitePart, Span, Spot;
import contract.tags : RoomTag, tagNamed;
import plugins.blocks.blocks : AROUND, District, FRONT, Materials, Root, Zoning, districtAt, probeOwner, probeRootVertex, quartersOf;
import plugins.buildings.building : Form, Palette, Part, Spec, Traits, partOf, pickCrown, widened;
import types = plugins.buildings.types;
import plugins.connector.connector : connect;
import plugins.turtle.turtle : FACE_CORNERS, PORT, STORY, Turtle, boxOf, floorDiv, higherOf, isWithin, lowerOf, upright;

enum uint MOST_INSET = 1;
enum int PARKING_SPACING = 3;
enum int CROWN_ROOM = 10;
enum int PORT_FRAME = 6;
enum int ROUTE_STORIES = 2;
enum int ROUTE_BUILDING_STORIES = 4;
enum int TREE_INSET = 3;
enum int FOUNTAIN_HALF = 3;

struct Area {
    Turtle tower;
    Span side;
}

Area areaOf(Turtle site) {
    Turtle tower = upright(site);
    Span column = tower.column();
    return Area(tower, Span(column.low + FRONT, column.high - FRONT));
}

void tree(Turtle tower, int x, int y, ref const Materials materials) {
    tower.paint(materials.leaves, boxOf(Span(x - 2, x + 2), Span(y - 1, y + 1), Span(5, 7)));
    tower.paint(materials.leaves, boxOf(Span(x - 1, x + 1), Span(y - 2, y + 2), Span(5, 7)));
    tower.paint(materials.leaves, boxOf(Span(x - 1, x + 1), Span(y - 1, y + 1), Span(8, 9)));
    tower.paint(materials.trunk, boxOf(Span(x, x), Span(y, y), Span(1, 7)));
}

void pave(Area area, Material material) {
    area.tower.paint(material, boxOf(area.side, area.side, Span(-1, 0)));
}

void paveAroundPort(Area area, Material material) {
    Span hole = Span(-PORT, PORT - 1);
    Span ground = Span(-1, 0);
    Span before = Span(area.side.low, hole.low - 1);
    Span after = Span(hole.high + 1, area.side.high);
    area.tower.paint(material, boxOf(before, area.side, ground));
    area.tower.paint(material, boxOf(after, area.side, ground));
    area.tower.paint(material, boxOf(hole, before, ground));
    area.tower.paint(material, boxOf(hole, after, ground));
}

void portRing(Turtle tower, Material material, Span z) {
    Span ring = Span(-PORT - 1, PORT);
    foreach (end; [ring.low, ring.high]) {
        tower.paint(material, boxOf(Span(end, end), ring, z));
        tower.paint(material, boxOf(ring, Span(end, end), z));
    }
}

void portFrame(Turtle tower, ref const Materials materials) {
    portRing(tower, materials.kerb, Span(1, 1));
    portRing(tower, materials.frame, Span(PORT_FRAME, PORT_FRAME));
    foreach (x; [-PORT - 1, PORT]) {
        foreach (y; [-PORT - 1, PORT]) {
            tower.paint(materials.frame, boxOf(Span(x, x), Span(y, y), Span(1, PORT_FRAME)));
        }
    }
}

void plant(Area area, ref const Materials materials) {
    int low = area.side.low + TREE_INSET - 1;
    int high = area.side.high - TREE_INSET + 1;
    foreach (x; [low, high]) {
        foreach (y; [low, high]) {
            tree(area.tower, x, y, materials);
        }
    }
}

void fountain(Turtle tower, ref const Materials materials) {
    Span basin = Span(-FOUNTAIN_HALF, FOUNTAIN_HALF - 1);
    Span middle = Span(-1, 0);
    tower.paint(materials.basin, boxOf(basin, basin, Span(1, 1)));
    tower.paint(materials.water, boxOf(widened(basin, -1), widened(basin, -1), Span(1, 1)));
    tower.paint(materials.basin, boxOf(middle, middle, Span(1, 2)));
    tower.paint(materials.water, boxOf(middle, middle, Span(3, 3)));
}

void pond(Area area, ref const Materials materials) {
    Span side = widened(area.side, -2);
    area.tower.paint(materials.pondBed, boxOf(side, side, Span(-2, -2)));
    area.tower.paint(materials.water, boxOf(side, side, Span(-1, 0)));
}

void parking(Area area, ref const Materials materials) {
    pave(area, materials.road);
    int x = area.side.low + 1;
    while (x <= area.side.high) {
        foreach (y; [Span(area.side.low + 1, area.side.low + 4), Span(area.side.high - 4, area.side.high - 1)]) {
            area.tower.paint(materials.marking, boxOf(Span(x, x), y, Span(0, 0)));
        }
        x += PARKING_SPACING;
    }
}

struct Chosen {
    const(Traits)* traits;
    Spec spec;
}

Chosen chosenFor(Turtle site, ref const District district, ref const Root root) {
    const(Traits)* traits = &district.types.items[site.pick(district.types.count)];
    Span range = traits.stories;
    int count = site.pickBetween(range.low, mostStoriesOf(range, district));
    const(Palette)[] options = traits.palettes.slice();
    Spec spec = {stories: fit(site, count), palette: options[site.pick(cast(uint) options.length)], front: FRONT + cast(int) site.pick(MOST_INSET + 1), materials: &root.blocks.buildings};
    return Chosen(traits, spec);
}

double reachAbove(ref const Zoning zoning) {
    int most = ROUTE_BUILDING_STORIES;
    foreach (ref district; zoning.districts.slice()) {
        foreach (ref traits; district.types.slice()) {
            most = higherOf(most, mostStoriesOf(traits.stories, district));
        }
    }
    return most * STORY + CROWN_ROOM + 1;
}

int mostStoriesOf(Span range, ref const District district) {
    return higherOf(range.low, lowerOf(range.high, district.mostStories));
}

int fit(Turtle site, int stories) {
    int room = CROWN_ROOM + 1;
    int fitting = floorDiv(site.probeBalance(stories * STORY + room) - room, STORY);
    return lowerOf(stories, fitting);
}

enum Holding : ubyte {
    plaza,
    port,
    park,
    pond,
    square,
    fountain,
    parking,
    open,
    building,
}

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

Turtle rootSiteAmong(ref const Turtle[AROUND] quarters, ref const Root root) {
    size_t index = 0;
    while (index < AROUND && quarters[index].probeHash(SitePart.face) != root.face) {
        index += 1;
    }
    if (index < AROUND) {
        return quarters[index];
    } else {
        return quarters[0];
    }
}

LotPlan lotAt(ref const Turtle[AROUND] quarters, ref const Root root) {
    bool rooted = probeRootVertex(quarters[0], root);
    bool plaza = rooted && root.isRisen();
    if (!plaza) {
        plaza = quarters[0].probeRising().exists;
    }
    if (plaza) {
        return LotPlan(quarters[0], Holding.plaza);
    } else if (quarters[0].probePort()) {
        return LotPlan(quarters[0], Holding.port);
    } else if (rooted) {
        Spec spec = {stories: ROUTE_BUILDING_STORIES, palette: root.blocks.zoning.route.palettes.items[0], front: FRONT, routeStories: ROUTE_STORIES, materials: &root.blocks.buildings};
        return LotPlan(rootSiteAmong(quarters, root), Holding.building, Chosen(&root.blocks.zoning.route, spec));
    } else {
        return rolledLot(quarters[0], root);
    }
}

LotPlan rolledLot(Turtle site, ref const Root root) {
    const(District)* district = districtAt(site, root.blocks.zoning);
    if (site.rollPercent(district.parkPercent)) {
        if (site.rollPercent(root.tuning.pondPercent)) {
            return LotPlan(site, Holding.pond);
        } else {
            return LotPlan(site, Holding.park);
        }
    } else if (site.rollPercent(district.plazaPercent)) {
        if (site.rollPercent(root.tuning.fountainPercent)) {
            return LotPlan(site, Holding.fountain);
        } else {
            return LotPlan(site, Holding.square);
        }
    } else if (site.rollPercent(district.parkingPercent)) {
        return LotPlan(site, Holding.parking);
    } else {
        Chosen chosen = chosenFor(site, *district, root);
        if (chosen.spec.stories >= 1) {
            return LotPlan(site, Holding.building, chosen);
        } else {
            return LotPlan(site, Holding.open);
        }
    }
}

void settleLot(Planning planning)(ref const LotPlan made, ref const Root root) {
    static if (planning == Planning.painting) {
        paintLot(made, root.materials);
    } else {
        if (made.holding == Holding.building) {
            pickCrown(made.site, made.chosen.traits.form);
        }
    }
}

void paintLot(ref const LotPlan made, ref const Materials materials) {
    Area area = areaOf(made.site);
    final switch (made.holding) {
        case Holding.plaza:
            pave(area, materials.plaza);
            break;
        case Holding.port:
            paveAroundPort(area, materials.plaza);
            plant(area, materials);
            portFrame(area.tower, materials);
            break;
        case Holding.park:
            pave(area, materials.park);
            plant(area, materials);
            break;
        case Holding.pond:
            pave(area, materials.park);
            pond(area, materials);
            break;
        case Holding.square:
        case Holding.open:
            pave(area, materials.plaza);
            plant(area, materials);
            break;
        case Holding.fountain:
            pave(area, materials.plaza);
            plant(area, materials);
            fountain(area.tower, materials);
            break;
        case Holding.parking:
            parking(area, materials);
            break;
        case Holding.building:
            pave(area, materials.lot);
            types.build(*made.chosen.traits, made.site, made.chosen.spec);
            break;
    }
}

void planTile(Planning planning)(ref const Turtle[FACE_CORNERS] corners, ref const Root root, ref TilePlan plan) {
    foreach (corner; corners) {
        Turtle[AROUND] quarters = quartersOf(corner);
        if (probeOwner(quarters)) {
            LotPlan made = lotAt(quarters, root);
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

struct HeldLot {
    ulong vertex;
    Holding holding;
    Form form;
    int top;
    Span side;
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
        HeldLot held = HeldLot(planned.site.probeHash(SitePart.vertex), planned.holding);
        if (planned.holding == Holding.building) {
            Part part = partOf(planned.site, planned.chosen.spec);
            held.form = planned.chosen.traits.form;
            held.top = planned.chosen.spec.stories * STORY;
            held.side = part.x;
        }
        made.lots[made.count] = held;
        made.count += 1;
    }
    return made;
}

Turtle ownerOf(Turtle corner) {
    Turtle owner = corner;
    ulong most = corner.probeHash(SitePart.face);
    Turtle[AROUND] quarters = quartersOf(corner);
    foreach (quarter; quarters[1 .. $]) {
        ulong hash = quarter.probeHash(SitePart.face);
        if (hash > most) {
            most = hash;
            owner = quarter;
        }
    }
    return owner;
}

RoomTag useOf(Form form, float z) {
    final switch (form) {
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
            return shopUnder(z, OFFICES_AREA);
        case Form.modern:
        case Form.tenement:
            return shopUnder(z, APARTMENTS_AREA);
    }
}

RoomTag shopUnder(float z, uint above) {
    if (z < STORY) {
        return RoomTag.of(SHOP_AREA);
    } else {
        return RoomTag.of(above);
    }
}

RoomTag buildingRoomAt(ref const HeldLot lot, Spot at) {
    if (lot.holding == Holding.building && isWithin(at.x, lot.side) && isWithin(at.y, lot.side) && !(at.z < 1) && at.z < lot.top) {
        return useOf(lot.form, at.z);
    } else {
        return RoomTag.init;
    }
}
