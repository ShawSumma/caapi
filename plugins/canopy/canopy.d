module plugins.canopy.canopy;

import core.stdc.math : atan2, cosh, sqrt;
import contract.api : Api, Declare, dataOf;
import contract.binding : bound, settingsOf;
import contract.content : Content;
import contract.grounds : GroundKind, HorosphereForm, Risen;
import contract.material : Material;
import contract.site : Section, Site, SitePart, Span, Spot;
import contract.tags : KindTag, kindNamed;
import plugins.turtle.turtle : CORNER_WAYS, Drawing, FACE_CORNERS, PI, Turtle, aroundCorner, at, backOf, between, boxOf, cornersOf, higherOf, lowerOf, mixed, probeFootHash, roll, smoothed, upright;

enum KindTag CANOPY_TAG = kindNamed("canopy:canopy");
enum string LOOK = "base:sky";
enum int LEAST_RADIUS = 6;
enum int RADIUS_CHOICES = 5;
enum double LEAST_OUTLINE = 0.8;
enum double MOST_OUTLINE = 1.3;
enum double LEAST_TAPER = 0.5;
enum double MOST_TAPER = 1.3;
enum uint RAGGED = 3;
enum int SOIL = 2;
enum double LIMB_Z = -4;
enum int MOST_LIMB = 4;
enum int LIMB_STEPS = 4;
enum double LIMB_THIN = 0.6;
enum double BRIDGE_SAG = 1;
enum double BRIDGE_STEP = 0.5;
enum double BRIDGE_OVERLAP = 0.5;
enum double BRIDGE_WIDE = 1.5;
enum double BRIDGE_ONTO = 1;
enum double UPRIGHT_DEGREES = 90;
enum int TRUNK_CELLS = 5;
enum double TRUNK_RADIUS = 2.5;
enum double TRUNK_FOOT = 4;
enum int TRUNK_FLARE = 5;
enum int FLOOR_DEEP = 3;
enum double FLOOR_RISE = 5;
enum double VINE_ODDS = 0.4;
enum int PALM_TALL = 9;
enum int PALM_CROWN = 4;
enum ulong ISLAND_SALT = 0x49534C4E;
enum ulong RADIUS_SALT = 0x52414449;
enum ulong FORM_SALT = 0x464F524D;
enum ulong PALM_SALT = 0x50414C4D;
enum ulong RANK_SALT = 0x52414E4B;
enum ulong BRIDGE_SALT = 0x42524447;
enum ulong OUTLINE_SALT = 0x4F55544C;
enum ulong TAPER_SALT = 0x54415052;
enum ulong RAGGED_SALT = 0x52414747;
enum ulong FLOOR_SALT = 0x464C4F52;
enum ulong VINE_SALT = 0x56494E45;
enum ulong HOUSE_SALT = 0x484F5553;
enum int HOUSE_HALF = 4;
enum int HOUSE_TALL = 4;
enum int DOOR_TALL = 3;
enum int UPPER_HALF = 3;
enum int STAIR_X = HOUSE_HALF + 2;
enum int LEAST_STACK_RADIUS = 8;
enum ulong STACK_SALT = 0x53544B44;
enum ulong HAMLET_SALT = 0x48414D4C;
enum ulong PERCH_SALT = 0x50455243;
enum int PERCH_HALF = 5;
enum uint RISER_EDGES = 3;
enum int COTTAGE_LOW = 2;
enum int COTTAGE_HIGH = 5;

struct Materials {
    Material turf;
    Material soil;
    Material stone;
    Material limb;
    Material plank;
    Material trunk;
    Material leaves;
    Material hut;
    Material roof;
    Material bridge;
    Material vine;
}

struct Tuning {
    double islandOdds;
    double palmOdds;
    double houseOdds;
    double stackOdds;
    double hamletOdds;
    double perchOdds;
    double riserShare;
    double bridgeOdds;
}

struct Canopy {
    Materials materials;
    Tuning tuning;
}

void resolveCanopy(const(Content)* content, ref Canopy canopy) {
    canopy.materials = content.bound!Materials("canopy:materials");
    canopy.tuning = content.settingsOf!Tuning("canopy");
}

enum Form : ubyte {
    dome,
    mesa,
    tiers,
}

struct Island {
    int radius;
    Form form;
    double ahead = 1;
    double middle = 1;
    double behind = 1;
    double taper = 1;

    double reachTo(double x, double y) const {
        double share = atan2(y, x) / (PI / 2);
        double wide = 0;
        if (share < 0.5) {
            wide = ahead + (middle - ahead) * smoothed(2 * share);
        } else {
            wide = middle + (behind - middle) * smoothed(2 * share - 1);
        }
        return lowerOf(wide * radius, cast(double) MOST_REACH);
    }
}

enum int MOST_REACH = 12;

double outlineOf(ulong vertex, ulong side) {
    return between(vertex ^ side, OUTLINE_SALT, LEAST_OUTLINE, MOST_OUTLINE);
}

struct Root {
    ulong vertex;
    const(Canopy)* canopy;
}

bool isIsland(ulong vertex, ref const Root root) {
    return vertex == root.vertex || roll(vertex, ISLAND_SALT) < root.canopy.tuning.islandOdds;
}

Island islandOf(ulong vertex) {
    return Island(LEAST_RADIUS + cast(int)(mixed(vertex, RADIUS_SALT) % RADIUS_CHOICES), cast(Form)(mixed(vertex, FORM_SALT) % (Form.max + 1)));
}

ulong rankOf(ulong vertex) {
    return mixed(vertex, RANK_SALT);
}

ulong parentOf(Turtle corner) {
    ulong own = rankOf(corner.probeHash(SitePart.vertex));
    ulong best = 0;
    foreach (way; aroundCorner(corner)) {
        ulong other = way.forward(1).probeHash(SitePart.vertex);
        if (rankOf(other) > own && rankOf(other) > rankOf(best)) {
            best = other;
        }
    }
    return best;
}

int depthOf(Turtle corner) {
    Turtle at = corner;
    int steps = 0;
    ulong parent = parentOf(at);
    while (steps < LIMB_STEPS && parent != 0) {
        uint index = 0;
        Turtle[CORNER_WAYS] ways = aroundCorner(at);
        while (index < CORNER_WAYS && ways[index].forward(1).probeHash(SitePart.vertex) != parent) {
            index += 1;
        }
        at = backOf(ways[index]);
        parent = parentOf(at);
        steps += 1;
    }
    return steps;
}

double heightAt(double away, double radius) {
    double share = away / radius;
    return 1 - share * share;
}

void stack(Turtle quarter, Material material, Span column, Span row, int low, int high) {
    if (low <= high) {
        quarter.paint(material, boxOf(column, row, Span(low, high)));
    }
}

int topAt(Island shape, double rise) {
    final switch (shape.form) {
        case Form.dome:
            return cast(int)(rise * shape.radius / 3);
        case Form.mesa:
            return 0;
        case Form.tiers:
            return cast(int)(rise * 3) * 2;
    }
}

int centerTop(Island shape) {
    return topAt(shape, heightAt(sqrt(0.5), shape.radius));
}

void hut(Turtle quarter, int floor, int half, ref const Materials materials) {
    Span inside = Span(0, half - 1);
    Span whole = Span(0, half);
    Span wall = at(half);
    Span rooms = Span(floor + 1, floor + HOUSE_TALL);
    quarter.paint(materials.plank, boxOf(whole, whole, at(floor)));
    quarter.paint(Material.none, boxOf(inside, inside, rooms));
    quarter.paint(materials.hut, boxOf(wall, whole, rooms));
    quarter.paint(materials.hut, boxOf(whole, wall, rooms));
    quarter.paint(Material.none, boxOf(wall, at(0), Span(floor + 1, floor + DOOR_TALL)));
    quarter.paint(Material.none, boxOf(at(0), wall, Span(floor + 1, floor + DOOR_TALL)));
    quarter.paint(materials.roof, boxOf(Span(0, half + 1), Span(0, half + 1), at(floor + HOUSE_TALL + 1)));
    quarter.paint(materials.roof, boxOf(Span(0, half - 1), Span(0, half - 1), at(floor + HOUSE_TALL + 2)));
}

void house(Turtle quarter, Island shape, ref const Materials materials) {
    hut(quarter, centerTop(shape), HOUSE_HALF, materials);
}

int deckOf(int floor) {
    return floor + HOUSE_TALL + 1;
}

void stackedHouse(Turtle quarter, Island shape, ref const Materials materials) {
    int floor = centerTop(shape);
    int deck = deckOf(floor);
    hut(quarter, floor, HOUSE_HALF, materials);
    quarter.paint(materials.plank, boxOf(Span(0, HOUSE_HALF + 1), Span(0, HOUSE_HALF + 1), at(deck)));
    hut(quarter, deck, UPPER_HALF, materials);
    foreach (tread; 0 .. HOUSE_TALL + 1) {
        quarter.paint(materials.plank, boxOf(at(STAIR_X), at(tread), at(floor + 1 + tread)));
    }
}

void cottage(Turtle quarter, int floor, ref const Materials materials) {
    Span whole = Span(COTTAGE_LOW, COTTAGE_HIGH);
    Span inside = Span(COTTAGE_LOW + 1, COTTAGE_HIGH - 1);
    Span rooms = Span(floor + 1, floor + HOUSE_TALL);
    quarter.paint(materials.plank, boxOf(whole, whole, at(floor)));
    quarter.paint(materials.hut, boxOf(whole, whole, rooms));
    quarter.paint(Material.none, boxOf(inside, inside, rooms));
    quarter.paint(Material.none, boxOf(at(COTTAGE_LOW), inside, Span(floor + 1, floor + DOOR_TALL)));
    quarter.paint(materials.roof, boxOf(Span(COTTAGE_LOW - 1, COTTAGE_HIGH + 1), Span(COTTAGE_LOW - 1, COTTAGE_HIGH + 1), at(floor + HOUSE_TALL + 1)));
}

bool isHamlet(ulong vertex, Island shape, ref const Tuning tuning) {
    return shape.form == Form.mesa && shape.radius >= LEAST_STACK_RADIUS && roll(vertex, HAMLET_SALT) < tuning.hamletOdds;
}

bool isStacked(ulong vertex, Island shape, ref const Tuning tuning) {
    return shape.form == Form.mesa && shape.radius >= LEAST_STACK_RADIUS && roll(vertex, STACK_SALT) < tuning.stackOdds;
}

void island(Turtle quarter, Island shape, ulong side, ref const Materials materials) {
    foreach (x; 0 .. MOST_REACH) {
        foreach (y; 0 .. MOST_REACH) {
            double away = sqrt((x + 0.5) * (x + 0.5) + (y + 0.5) * (y + 0.5));
            double reach = shape.reachTo(x + 0.5, y + 0.5);
            if (away < reach) {
                double rise = heightAt(away, reach);
                int top = topAt(shape, rise);
                int ragged = cast(int)(mixed(side ^ (cast(ulong) x * MOST_REACH + y), RAGGED_SALT) % RAGGED);
                int bottom = -cast(int)(sqrt(rise) * shape.radius * shape.taper) - ragged;
                Span column = at(x);
                Span row = at(y);
                stack(quarter, materials.stone, column, row, bottom, top - SOIL - 1);
                stack(quarter, materials.soil, column, row, higherOf(bottom, top - SOIL), top - 1);
                quarter.paint(materials.turf, boxOf(column, row, at(top)));
            }
        }
    }
}

void palm(Turtle quarter, Island shape, ref const Materials materials) {
    int base = centerTop(shape) + 1;
    quarter.paint(materials.trunk, boxOf(at(0), at(0), Span(base, base + PALM_TALL)));
    quarter.fill(materials.leaves, boxOf(Span(0, PALM_CROWN), at(0), at(base + PALM_TALL)));
    quarter.fill(materials.leaves, boxOf(at(0), Span(0, PALM_CROWN), at(base + PALM_TALL)));
    quarter.fill(materials.leaves, boxOf(Span(0, 1), Span(0, 1), at(base + PALM_TALL + 1)));
}

enum Crossing : ubyte {
    none,
    bridged,
}

struct Link {
    int limb;
    Crossing crossing;
}

Link linkOf(Turtle start, ref const Root root) {
    Turtle end = backOf(start);
    ulong here = start.probeHash(SitePart.vertex);
    ulong there = end.probeHash(SitePart.vertex);
    Link made;
    bool grown = parentOf(start) == there || parentOf(end) == here;
    if (grown) {
        made.limb = higherOf(MOST_LIMB - lowerOf(depthOf(start), depthOf(end)), 1);
    }
    if (isLanding(start, here, root) && isLanding(end, there, root) && (grown || roll(start.probeHash(SitePart.edge), BRIDGE_SALT) < root.canopy.tuning.bridgeOdds)) {
        made.crossing = Crossing.bridged;
    }
    return made;
}

bool isLanding(Turtle corner, ulong vertex, ref const Root root) {
    return isIsland(vertex, root) || corner.probeRising().exists;
}

bool isLaidFrom(Turtle corner) {
    return corner.probeHash(SitePart.face) < corner.left().probeHash(SitePart.face);
}

Drawing liftedAlong(Drawing pen, double along, double height) {
    return pen.forward(along).lift(UPRIGHT_DEGREES).forward(height).lift(-UPRIGHT_DEGREES);
}

double stretchOf(Turtle end) {
    return cosh(end.edgeLength() * LIFT_EDGES);
}

void limbHalf(Turtle end, int width, ref const Materials materials) {
    double half = end.edgeCells() / 2.0;
    double length = BRIDGE_STEP * stretchOf(end) + BRIDGE_OVERLAP;
    double radius = LIMB_THIN + width / 2.0;
    double height = LIFT_EDGES * end.edgeCells() + LIMB_Z - radius;
    Drawing pen = end.openPen();
    double along = 0;
    while (along < half) {
        liftedAlong(pen, along, height).limbFilled(materials.limb, length, radius, radius);
        along += BRIDGE_STEP;
    }
}

void bridgeHalf(Turtle end, double reach, ref const Materials materials) {
    double half = end.edgeCells() / 2.0;
    double stretch = stretchOf(end);
    double rim = higherOf(reach - BRIDGE_ONTO, 0.0) / stretch;
    double level = LIFT_EDGES * end.edgeCells();
    Drawing pen = end.openPen();
    double along = rim;
    while (along < half) {
        double share = (along - rim) / (half - rim) / 2;
        double dip = BRIDGE_SAG * 4 * share * (1 - share);
        liftedAlong(pen, along, level - dip).limbBoxed(materials.bridge, BRIDGE_STEP * stretch + BRIDGE_OVERLAP, Section(-BRIDGE_WIDE, BRIDGE_WIDE, 0, 1));
        along += BRIDGE_STEP;
    }
}

double floorRise(ulong hash) {
    return between(hash, FLOOR_SALT, 0, FLOOR_RISE);
}

struct Mounds {
    double vertex;
    double ahead;
    double behind;
    double face;

    int topAt(int x, int y, int cells) const {
        double across = smoothed((x + 0.5) / cells);
        double along = smoothed((y + 0.5) / cells);
        double near = vertex + (ahead - vertex) * across;
        double far = behind + (face - behind) * across;
        return cast(int)(near + (far - near) * along);
    }
}

void leafFloor(Turtle base, Mounds mounds, ref const Materials materials) {
    int cells = base.column().high + 1;
    foreach (x; 0 .. cells) {
        int from = 0;
        while (from < cells) {
            int top = mounds.topAt(x, from, cells);
            int to = from;
            while (to + 1 < cells && mounds.topAt(x, to + 1, cells) == top) {
                to += 1;
            }
            base.fill(materials.leaves, boxOf(at(x), Span(from, to), Span(-FLOOR_DEEP, top)));
            from = to + 1;
        }
    }
}

void trunk(Turtle quarter, int top, ref const Materials materials) {
    int foot = -LIFT_EDGES * quarter.edgeCells() - FLOOR_DEEP;
    int flared = foot + FLOOR_DEEP + TRUNK_FLARE + cast(int) FLOOR_RISE;
    foreach (x; 0 .. TRUNK_CELLS) {
        foreach (y; 0 .. TRUNK_CELLS) {
            double away = sqrt((x + 0.5) * (x + 0.5) + (y + 0.5) * (y + 0.5));
            if (away < TRUNK_RADIUS) {
                quarter.paint(materials.limb, boxOf(at(x), at(y), Span(foot, top)));
            } else if (away < TRUNK_FOOT) {
                quarter.paint(materials.limb, boxOf(at(x), at(y), Span(foot, flared)));
            }
        }
    }
}

void climbingVine(Turtle quarter, Island shape, ref const Materials materials) {
    int rim = 0;
    while (sqrt(0.5) * 2 * (rim + 0.5) < shape.reachTo(1, 1)) {
        rim += 1;
    }
    quarter.fill(materials.vine, boxOf(at(rim), at(rim), Span(-LIFT_EDGES * quarter.edgeCells(), 1)));
}

void quarterOf(Turtle corner, Turtle previous, Link ahead, Link behind, ref const Root root) {
    const(Materials)* materials = &root.canopy.materials;
    const(Tuning)* tuning = &root.canopy.tuning;
    Turtle quarter = upright(corner).forward(LIFT_EDGES);
    ulong vertex = corner.probeHash(SitePart.vertex);
    ulong side = corner.probeHash(SitePart.face);
    ulong aheadEdge = corner.probeHash(SitePart.edge);
    ulong behindEdge = previous.probeHash(SitePart.edge);
    leafFloor(upright(corner), Mounds(floorRise(vertex), floorRise(aheadEdge), floorRise(behindEdge), floorRise(side)), *materials);
    double aheadReach = 0;
    double behindReach = 0;
    bool bearing = corner.probeRising().exists;
    if (isLanding(corner, vertex, root)) {
        Island shape = islandOf(vertex);
        if (vertex == root.vertex || bearing) {
            shape = Island(LEAST_RADIUS + RADIUS_CHOICES - 1, Form.mesa);
        } else {
            shape.ahead = outlineOf(vertex, aheadEdge);
            shape.middle = outlineOf(vertex, side);
            shape.behind = outlineOf(vertex, behindEdge);
            shape.taper = between(vertex, TAPER_SALT, LEAST_TAPER, MOST_TAPER);
        }
        trunk(quarter, -SOIL - 1, *materials);
        island(quarter, shape, vertex ^ side, *materials);
        if (roll(vertex ^ side, VINE_SALT) < VINE_ODDS) {
            climbingVine(quarter, shape, *materials);
        }
        aheadReach = shape.reachTo(1, 0);
        behindReach = shape.reachTo(0, 1);
        if (vertex != root.vertex && !bearing) {
            if (isStacked(vertex, shape, *tuning)) {
                stackedHouse(quarter, shape, *materials);
            } else if (isHamlet(vertex, shape, *tuning)) {
                cottage(quarter, centerTop(shape), *materials);
            } else if (roll(vertex, HOUSE_SALT) < tuning.houseOdds) {
                house(quarter, shape, *materials);
            } else if (roll(vertex, PALM_SALT) < tuning.palmOdds) {
                palm(quarter, shape, *materials);
            }
        }
    }
    if (!isLanding(corner, vertex, root) && roll(vertex, PERCH_SALT) < tuning.perchOdds) {
        quarter.paint(materials.plank, boxOf(Span(0, PERCH_HALF), Span(0, PERCH_HALF), at(0)));
        hut(quarter, 0, UPPER_HALF, *materials);
        trunk(quarter, -1, *materials);
    }
    joinAlong(corner, ahead, aheadReach, *materials);
    joinAlong(backOf(previous), behind, behindReach, *materials);
}

void joinAlong(Turtle end, Link link, double reach, ref const Materials materials) {
    if (link.limb > 0) {
        limbHalf(end, link.limb, materials);
    }
    final switch (link.crossing) {
        case Crossing.none:
            break;
        case Crossing.bridged:
            bridgeHalf(end, reach, materials);
            break;
    }
}

enum int LIFT_EDGES = 1;
enum double REACH_ABOVE = 46;
enum double REACH_BELOW = FLOOR_DEEP + 1;
immutable Spot ARRIVAL = Spot(7.5, 0.5, 28);
immutable Spot ARRIVAL_TOWARD = Spot(12, 0.5, 28);

void declareCanopy(const(Declare)* declare, Root root) {
    GroundKind kind = {tag: CANOPY_TAG, form: HorosphereForm.bare, tile: &face, data: &root, size: Root.sizeof};
    declare.horosphere(declare, &kind);
    declare.tileReach(declare, CANOPY_TAG, REACH_ABOVE, REACH_BELOW);
}

void face(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Root root = dataOf!Root(data);
    if (risen.hasRisen) {
        root.vertex = probeFootHash(api, *risen);
    }
    Turtle[FACE_CORNERS] corners = cornersOf(Turtle(api, site));
    Link[FACE_CORNERS] links;
    foreach (index, corner; corners) {
        if (isLaidFrom(corner)) {
            links[index] = linkOf(corner, root);
        }
    }
    foreach (index, corner; corners) {
        size_t before = (index + FACE_CORNERS - 1) % FACE_CORNERS;
        quarterOf(corner, corners[before], links[index], links[before], root);
    }
}
