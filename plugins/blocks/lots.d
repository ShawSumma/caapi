module plugins.blocks.lots;

import contract.flags : Flags;
import contract.material : Material;
import contract.site : SitePart, Span, Spot;
import contract.tags : MaybeIndex, RoomTag, tagNamed;
import plugins.blocks.blocks : AROUND, District, LotRule, LotShape, Materials, Root, districtAt, probeIsland, probeOwner, probeRootVertex, probeStreet, quartersOf, ruleFor;
import plugins.buildings.building : Bound, Form, Join, Lot, Lots, Palette, Part, Side, Spec, Traits, partOf, pickCrown;
import types = plugins.buildings.types;
import plugins.connector.connector : connect;
import plugins.turtle.turtle : FACE_CORNERS, PORT, STORY, Turtle, boxOf, cornersOf, floorDiv, higherOf, isWithin, lowerOf, upright;

enum uint MOST_INSET = 1;
enum int FRONT = 4;
enum int PARKING_SPACING = 3;
enum int CROWN_ROOM = 10;
enum int PORT_FRAME = 6;
enum int ROUTE_STORIES = 2;
enum int ROUTE_BUILDING_STORIES = 4;
immutable Bound[4] RUN_BOUNDS = [Side.xLow: Bound.joined, Side.yLow: Bound.joined, Side.xHigh: Bound.lot, Side.yHigh: Bound.lot];
immutable Bound[4] ISLAND_BOUNDS = [Side.xLow: Bound.street, Side.yLow: Bound.street, Side.xHigh: Bound.joined, Side.yHigh: Bound.joined];

enum LotMark : ubyte {
    streetBefore,
    streetAfter,
    first,
}

struct Area {
    Turtle tower;
    Span x;
    Span y;
}

void tree(Turtle tower, int x, int y, ref const Materials materials) {
    tower.paint(materials.leaves, boxOf(Span(x - 2, x + 2), Span(y - 1, y + 1), Span(5, 7)));
    tower.paint(materials.leaves, boxOf(Span(x - 1, x + 1), Span(y - 2, y + 2), Span(5, 7)));
    tower.paint(materials.leaves, boxOf(Span(x - 1, x + 1), Span(y - 1, y + 1), Span(8, 9)));
    tower.paint(materials.trunk, boxOf(Span(x, x), Span(y, y), Span(1, 7)));
}

Area groundOf(ref const Lot lot) {
    Turtle tower = upright(lot.site);
    int far = tower.column().high;
    int xLow = 0;
    int yLow = 0;
    if (lot.bounds[Side.xLow] == Bound.street) {
        xLow = FRONT;
    }
    if (lot.bounds[Side.yLow] == Bound.street) {
        yLow = FRONT;
    }
    return Area(tower, Span(xLow, far), Span(yLow, far));
}

void pave(ref const Lots lots, Material material) {
    foreach (ref lot; lots.slice()) {
        Area area = groundOf(lot);
        area.tower.paint(material, boxOf(area.x, area.y, Span(-1, 0)));
    }
}

void paveAroundPort(ref const Lots lots, Material material) {
    foreach (ref lot; lots.slice()) {
        Area area = groundOf(lot);
        area.tower.paint(material, boxOf(Span(higherOf(area.x.low, PORT), area.x.high), area.y, Span(-1, 0)));
        if (area.x.low < PORT) {
            area.tower.paint(material, boxOf(Span(area.x.low, PORT - 1), Span(higherOf(area.y.low, PORT), area.y.high), Span(-1, 0)));
        }
    }
}

void portFrame(ref const Lots lots, ref const Materials materials) {
    foreach (ref lot; lots.slice()) {
        Turtle tower = upright(lot.site);
        tower.paint(materials.kerb, boxOf(Span(PORT, PORT), Span(0, PORT), Span(1, 1)));
        tower.paint(materials.kerb, boxOf(Span(0, PORT - 1), Span(PORT, PORT), Span(1, 1)));
        tower.paint(materials.frame, boxOf(Span(PORT, PORT), Span(PORT, PORT), Span(1, PORT_FRAME)));
        tower.paint(materials.frame, boxOf(Span(PORT, PORT), Span(0, PORT), Span(PORT_FRAME, PORT_FRAME)));
        tower.paint(materials.frame, boxOf(Span(0, PORT - 1), Span(PORT, PORT), Span(PORT_FRAME, PORT_FRAME)));
    }
}

bool isRoomy(Area area) {
    return area.x.high - area.x.low >= 4 && area.y.high - area.y.low >= 4;
}

int centre(Span span) {
    return floorDiv(span.low + span.high + 1, 2);
}

void plant(ref const Lots lots, ref const Materials materials) {
    foreach (ref lot; lots.slice()) {
        Area area = groundOf(lot);
        if (isRoomy(area)) {
            tree(area.tower, centre(area.x), centre(area.y), materials);
        }
    }
}

void fountain(Turtle tower, int x, int y, ref const Materials materials) {
    tower.paint(materials.basin, boxOf(Span(x - 2, x + 2), Span(y - 2, y + 2), Span(1, 1)));
    tower.paint(materials.water, boxOf(Span(x - 1, x + 1), Span(y - 1, y + 1), Span(1, 1)));
    tower.paint(materials.basin, boxOf(Span(x, x), Span(y, y), Span(1, 2)));
    tower.paint(materials.water, boxOf(Span(x, x), Span(y, y), Span(3, 3)));
}

void fountains(ref const Lots lots, ref const Materials materials) {
    foreach (ref lot; lots.slice()) {
        Area area = groundOf(lot);
        if (isRoomy(area)) {
            fountain(area.tower, centre(area.x), centre(area.y), materials);
        }
    }
}

void ponds(ref const Lots lots, ref const Materials materials) {
    foreach (ref lot; lots.slice()) {
        Area area = groundOf(lot);
        if (isRoomy(area)) {
            Span x = Span(area.x.low + 1, area.x.high - 1);
            Span y = Span(area.y.low + 1, area.y.high - 1);
            area.tower.paint(materials.water, boxOf(x, y, Span(-1, 0)));
            area.tower.paint(materials.pondBed, boxOf(x, y, Span(-2, -2)));
        }
    }
}

void parking(ref const Lots lots, ref const Materials materials) {
    foreach (ref lot; lots.slice()) {
        Area area = groundOf(lot);
        area.tower.paint(materials.road, boxOf(area.x, area.y, Span(0, 0)));
        int x = area.x.low + 1;
        while (x <= area.x.high) {
            area.tower.paint(materials.marking, boxOf(Span(x, x), Span(area.y.low + 1, area.y.low + 3), Span(0, 0)));
            x += PARKING_SPACING;
        }
    }
}

struct Chosen {
    const(Traits)* traits;
    Spec spec;
}

Chosen chosenFor(Turtle site, ref const LotRule rule, ref const Root root) {
    const(Traits)* traits = &rule.types.items[site.pick(rule.types.count)];
    Span range = traits.stories;
    int most = lowerOf(range.high, rule.mostStories);
    int count = site.pickBetween(range.low, most);
    int gap = 0;
    if (rule.shape == LotShape.run) {
        bool alley = site.rollPercent(root.tuning.alleyPercent);
        if (alley) {
            gap = 1;
        }
    }
    int front = FRONT;
    if (rule.shape == LotShape.run) {
        front = FRONT + cast(int) site.pick(MOST_INSET + 1);
    }
    const(Palette)[] options = traits.palettes.slice();
    Spec spec = {stories: count, palette: options[site.pick(cast(uint) options.length)], front: front, gap: gap, materials: &root.blocks.buildings};
    return Chosen(traits, spec);
}

int fit(Turtle site, int stories) {
    int room = CROWN_ROOM + 1;
    int fitting = floorDiv(site.probeBalance(stories * STORY + room) - room, STORY);
    return lowerOf(stories, fitting);
}

Chosen fitted(Chosen chosen, ref const Lots lots) {
    Chosen result = chosen;
    foreach (ref lot; lots.slice()) {
        if (result.spec.stories >= 1) {
            result.spec.stories = fit(lot.site, result.spec.stories);
        }
    }
    return result;
}

void build(ref const Lots lots, Chosen chosen, ref const Materials materials) {
    pave(lots, materials.lot);
    types.build(*chosen.traits, lots, chosen.spec);
}

bool probePlaza(Turtle corner, ref const Root root) {
    bool plaza = probeRootVertex(corner, root) && root.isRisen();
    if (!plaza) {
        plaza = corner.probeRising().exists;
    }
    return plaza;
}

bool probeRoute(Turtle corner, ref const Lots lots, ref const Root root) {
    bool rooted = probeRootVertex(corner, root);
    if (rooted) {
        foreach (ref lot; lots.slice()) {
            ulong face = lot.site.probeHash(SitePart.face);
            if (face == root.face) {
                return true;
            }
        }
    }
    return false;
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

enum Laid : ubyte {
    whole,
    cut,
}

struct LotPlan {
    Lots lots;
    Holding holding;
    Chosen chosen;
}

enum size_t MOST_LOT_PLANS = FACE_CORNERS * AROUND + 1;

struct TilePlan {
    LotPlan[MOST_LOT_PLANS] items;
    size_t count;
    Laid laid;

    void add(LotPlan lot) {
        items[count] = lot;
        count += 1;
    }

    const(LotPlan)[] slice() const return {
        return items[0 .. count];
    }
}

void lotAt(Planning planning)(Turtle corner, ref const Lots lots, ref const Root root, ref TilePlan plan) {
    LotPlan made = LotPlan(lots, Holding.open);
    bool plaza = probePlaza(corner, root);
    bool port = false;
    if (!plaza) {
        port = corner.probePort();
    }
    if (plaza) {
        made.holding = Holding.plaza;
    } else if (port) {
        made.holding = Holding.port;
    } else {
        bool route = probeRoute(corner, lots, root);
        if (route) {
            Spec spec = {stories: ROUTE_BUILDING_STORIES, palette: root.blocks.zoning.route.palettes.items[0], front: FRONT, routeStories: ROUTE_STORIES, materials: &root.blocks.buildings};
            made.holding = Holding.building;
            made.chosen = Chosen(&root.blocks.zoning.route, spec);
        } else {
            rolledLot(lots.items[0].site, lots, made, root);
        }
    }
    settleLot!planning(made, root);
    plan.add(made);
}

void rolledLot(Turtle site, ref const Lots lots, ref LotPlan made, ref const Root root) {
    const(District)* district = districtAt(site, root.blocks.zoning);
    bool park = site.rollPercent(district.parkPercent);
    if (park) {
        bool pond = site.rollPercent(root.tuning.pondPercent);
        if (pond) {
            made.holding = Holding.pond;
        } else {
            made.holding = Holding.park;
        }
    } else {
        bool plaza = site.rollPercent(district.plazaPercent);
        if (plaza) {
            bool fountain = site.rollPercent(root.tuning.fountainPercent);
            if (fountain) {
                made.holding = Holding.fountain;
            } else {
                made.holding = Holding.square;
            }
        } else {
            bool parked = site.rollPercent(district.parkingPercent);
            MaybeIndex!LotRule rule = ruleFor(*district, cast(uint) lots.count);
            if (parked) {
                made.holding = Holding.parking;
            } else if (rule.exists) {
                Chosen chosen = fitted(chosenFor(site, district.rules.items[rule.value], root), lots);
                if (chosen.spec.stories >= 1) {
                    made.holding = Holding.building;
                    made.chosen = chosen;
                }
            }
        }
    }
}

void settleLot(Planning planning)(ref const LotPlan made, ref const Root root) {
    static if (planning == Planning.painting) {
        paintLot(made, root.materials);
    } else {
        if (made.holding == Holding.building) {
            pickCrown(made.lots.items[0].site, made.chosen.traits.form);
        }
    }
}

void paintLot(ref const LotPlan made, ref const Materials materials) {
    final switch (made.holding) {
        case Holding.plaza:
            pave(made.lots, materials.plaza);
            break;
        case Holding.port:
            paveAroundPort(made.lots, materials.plaza);
            plant(made.lots, materials);
            portFrame(made.lots, materials);
            break;
        case Holding.park:
            pave(made.lots, materials.park);
            plant(made.lots, materials);
            break;
        case Holding.pond:
            pave(made.lots, materials.park);
            ponds(made.lots, materials);
            break;
        case Holding.square:
            pave(made.lots, materials.plaza);
            plant(made.lots, materials);
            break;
        case Holding.fountain:
            pave(made.lots, materials.plaza);
            fountains(made.lots, materials);
            break;
        case Holding.parking:
            parking(made.lots, materials);
            break;
        case Holding.open:
            pave(made.lots, materials.plaza);
            plant(made.lots, materials);
            break;
        case Holding.building:
            build(made.lots, made.chosen, materials);
            break;
    }
}

Lot lotOf(Turtle quarter, Flags!LotMark marks) {
    Lot lot;
    lot.site = quarter;
    lot.bounds = RUN_BOUNDS;
    if (marks.has(LotMark.streetAfter)) {
        lot.bounds[Side.xLow] = Bound.street;
    }
    if (marks.has(LotMark.streetBefore)) {
        lot.bounds[Side.yLow] = Bound.street;
    }
    if (marks.has(LotMark.first) && marks.has(LotMark.streetBefore)) {
        lot.front = Side.yLow;
    }
    return lot;
}

void join(ref Lots run) {
    foreach (index; 0 .. run.count) {
        if (run.items[index].bounds[Side.xLow] == Bound.joined) {
            uint next = cast(uint)((index + 1) % run.count);
            run.items[index].joins[Side.xLow] = Join(MaybeIndex!Lot.of(next), Side.yLow);
            run.items[next].joins[Side.yLow] = Join(MaybeIndex!Lot.of(cast(uint) index), Side.xLow);
        }
    }
}

void lotsAt(Planning planning)(ref const Turtle[AROUND] quarters, ref const Root root, ref TilePlan plan) {
    bool foot = probeRootVertex(quarters[0], root);
    if (foot && root.isRisen()) {
        static if (planning == Planning.painting) {
            connect(quarters[0], root.risen, root.tag, root.connection);
        } else {
            plan.laid = Laid.cut;
        }
    }
    if (plan.laid == Laid.whole) {
        uint start = 0;
        bool paved = false;
        while (start < AROUND && !paved) {
            paved = probeStreet(quarters[start], root);
            if (!paved) {
                start += 1;
            }
        }
        Lots run;
        foreach (step; 0 .. AROUND) {
            uint index = (start + step) % AROUND;
            uint after = (index + 1) % AROUND;
            bool isolated = probeIsland(quarters[index], root);
            bool streetAfter = probeStreet(quarters[after], root);
            if (!isolated) {
                bool streetBefore = probeStreet(quarters[index], root);
                Flags!LotMark marks;
                marks.put(LotMark.streetBefore, streetBefore);
                marks.put(LotMark.streetAfter, streetAfter);
                marks.put(LotMark.first, run.count == 0);
                run.add(lotOf(quarters[index], marks));
            }
            if (streetAfter || step == AROUND - 1) {
                if (run.count > 0) {
                    join(run);
                    lotAt!planning(quarters[0], run, root, plan);
                }
                run = Lots.init;
            }
        }
    }
}

void island(Planning planning)(ref const Turtle[FACE_CORNERS] corners, ref const Root root, ref TilePlan plan) {
    Lots parts;
    foreach (corner; corners) {
        Lot lot;
        lot.site = corner;
        lot.bounds = ISLAND_BOUNDS;
        parts.add(lot);
    }
    parts.items[0].front = Side.yLow;
    LotPlan made = LotPlan(parts, Holding.open);
    Chosen chosen = fitted(chosenFor(corners[0], districtAt(corners[0], root.blocks.zoning).island, root), parts);
    if (chosen.spec.stories >= 1) {
        made.holding = Holding.building;
        made.chosen = chosen;
    }
    settleLot!planning(made, root);
    plan.add(made);
}

void planTile(Planning planning)(Turtle face, ref const Root root, ref TilePlan plan) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    foreach (corner; corners) {
        Turtle[AROUND] quarters = quartersOf(corner);
        bool owner = probeOwner(quarters);
        if (owner && plan.laid == Laid.whole) {
            lotsAt!planning(quarters, root, plan);
        }
    }
    bool isolated = probeIsland(face, root);
    if (isolated && plan.laid == Laid.whole) {
        island!planning(corners, root, plan);
    }
}

enum uint HOUSE_AREA = tagNamed("horospheres:house-area");
enum uint APARTMENTS_AREA = tagNamed("horospheres:apartments-area");
enum uint SHOP_AREA = tagNamed("horospheres:shop-area");
enum uint OFFICES_AREA = tagNamed("horospheres:offices-area");
enum uint HALL_AREA = tagNamed("horospheres:hall-area");
enum uint WAREHOUSE_AREA = tagNamed("horospheres:warehouse-area");
enum size_t MOST_HELD = FACE_CORNERS * (AROUND + 1);

struct HeldLot {
    ulong face;
    ulong vertex;
    Holding holding;
    Form form;
    int top;
    Span x;
    Span y;
}

struct Holdings {
    ulong face;
    HeldLot[MOST_HELD] lots;
    uint count;

    const(HeldLot)* find(ulong face, ulong vertex) const return {
        uint index = 0;
        while (index < count && !(lots[index].face == face && lots[index].vertex == vertex)) {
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
        foreach (ref lot; planned.lots.slice()) {
            HeldLot held = HeldLot(lot.site.probeHash(SitePart.face), lot.site.probeHash(SitePart.vertex), planned.holding);
            if (planned.holding == Holding.building) {
                Part part = partOf(lot, planned.chosen.spec);
                held.form = planned.chosen.traits.form;
                held.top = planned.chosen.spec.stories * STORY;
                held.x = part.x;
                held.y = part.y;
            }
            made.lots[made.count] = held;
            made.count += 1;
        }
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
    if (lot.holding == Holding.building && isWithin(at.x, lot.x) && isWithin(at.y, lot.y) && !(at.z < 1) && at.z < lot.top) {
        return useOf(lot.form, at.z);
    } else {
        return RoomTag.init;
    }
}
