module plugins.canopy.canopy;

import core.stdc.math : cosh, sqrt;
import contract.api : Api, dataOf;
import contract.binding : bound, settingsOf;
import contract.content : Content;
import contract.grounds : Risen;
import contract.material : Material;
import contract.site : Site, SitePart, Span, Spot;
import contract.tags : KindTag, kindNamed;
import plugins.turtle.turtle : Drawing, FACE_CORNERS, Turtle, boxOf, cornersOf, higherOf, lowerOf, mixed, roll, upright;

enum KindTag CANOPY_TAG = kindNamed("canopy:canopy");
enum string LOOK = "base:sky";
enum uint PLANE_WAYS = 4;
enum int LEAST_RADIUS = 5;
enum int RADIUS_CHOICES = 6;
enum int SOIL = 2;
enum int MOST_ROOTS = 3;
enum int LIMB_Z = -2;
enum int MOST_LIMB = 4;
enum int LIMB_STEPS = 4;
enum int BRIDGE_HALF = 1;
enum double BRIDGE_SAG = 4;
enum double BRIDGE_STEP = 0.5;
enum double BRIDGE_OVERLAP = 0.5;
enum double BRIDGE_RADIUS = 1;
enum double BRIDGE_DECK = -0.5;
enum double UPRIGHT_DEGREES = 90;
enum int TRUNK_TALL = 9;
enum int CROWN = 4;
enum ulong ISLAND_SALT = 0x49534C4E;
enum ulong RADIUS_SALT = 0x52414449;
enum ulong FORM_SALT = 0x464F524D;
enum ulong PALM_SALT = 0x50414C4D;
enum ulong RANK_SALT = 0x52414E4B;
enum ulong BRIDGE_SALT = 0x42524447;
enum ulong HOUSE_SALT = 0x484F5553;
enum int HOUSE_HALF = 4;
enum int HOUSE_TALL = 4;
enum int DOOR_TALL = 3;
enum int UPPER_HALF = 3;
enum int STAIR_X = HOUSE_HALF + 2;
enum int STACK_RADIUS = 8;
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

Turtle[PLANE_WAYS] waysAt(Turtle corner) {
    return [corner, corner.right(), corner.right().right(), corner.left()];
}

ulong parentOf(Turtle corner) {
    ulong own = rankOf(corner.probeHash(SitePart.vertex));
    ulong best = 0;
    foreach (way; waysAt(corner)) {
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
        Turtle[PLANE_WAYS] ways = waysAt(at);
        while (index < PLANE_WAYS && ways[index].forward(1).probeHash(SitePart.vertex) != parent) {
            index += 1;
        }
        at = ways[index].forward(1).pitchUp().pitchUp();
        parent = parentOf(at);
        steps += 1;
    }
    return steps;
}

double heightAt(double away, int radius) {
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

int centreTop(Island shape) {
    return topAt(shape, heightAt(sqrt(0.5), shape.radius));
}

void hut(Turtle quarter, int floor, int half, ref const Materials materials) {
    Span inside = Span(0, half - 1);
    Span whole = Span(0, half);
    Span wall = Span(half, half);
    Span rooms = Span(floor + 1, floor + HOUSE_TALL);
    quarter.paint(materials.plank, boxOf(whole, whole, Span(floor, floor)));
    quarter.paint(Material.none, boxOf(inside, inside, rooms));
    quarter.paint(materials.hut, boxOf(wall, whole, rooms));
    quarter.paint(materials.hut, boxOf(whole, wall, rooms));
    quarter.paint(Material.none, boxOf(wall, Span(0, 0), Span(floor + 1, floor + DOOR_TALL)));
    quarter.paint(Material.none, boxOf(Span(0, 0), wall, Span(floor + 1, floor + DOOR_TALL)));
    quarter.paint(materials.roof, boxOf(Span(0, half + 1), Span(0, half + 1), Span(floor + HOUSE_TALL + 1, floor + HOUSE_TALL + 1)));
    quarter.paint(materials.roof, boxOf(Span(0, half - 1), Span(0, half - 1), Span(floor + HOUSE_TALL + 2, floor + HOUSE_TALL + 2)));
}

void house(Turtle quarter, Island shape, ref const Materials materials) {
    hut(quarter, centreTop(shape), HOUSE_HALF, materials);
}

int deckOf(int floor) {
    return floor + HOUSE_TALL + 1;
}

void stackedHouse(Turtle quarter, Island shape, ref const Materials materials) {
    int floor = centreTop(shape);
    int deck = deckOf(floor);
    hut(quarter, floor, HOUSE_HALF, materials);
    quarter.paint(materials.plank, boxOf(Span(0, HOUSE_HALF + 1), Span(0, HOUSE_HALF + 1), Span(deck, deck)));
    hut(quarter, deck, UPPER_HALF, materials);
    foreach (tread; 0 .. HOUSE_TALL + 1) {
        quarter.paint(materials.plank, boxOf(Span(STAIR_X, STAIR_X), Span(tread, tread), Span(floor + 1 + tread, floor + 1 + tread)));
    }
}

void cottage(Turtle quarter, int floor, ref const Materials materials) {
    Span whole = Span(COTTAGE_LOW, COTTAGE_HIGH);
    Span inside = Span(COTTAGE_LOW + 1, COTTAGE_HIGH - 1);
    Span rooms = Span(floor + 1, floor + HOUSE_TALL);
    quarter.paint(materials.plank, boxOf(whole, whole, Span(floor, floor)));
    quarter.paint(materials.hut, boxOf(whole, whole, rooms));
    quarter.paint(Material.none, boxOf(inside, inside, rooms));
    quarter.paint(Material.none, boxOf(Span(COTTAGE_LOW, COTTAGE_LOW), inside, Span(floor + 1, floor + DOOR_TALL)));
    quarter.paint(materials.roof, boxOf(Span(COTTAGE_LOW - 1, COTTAGE_HIGH + 1), Span(COTTAGE_LOW - 1, COTTAGE_HIGH + 1), Span(floor + HOUSE_TALL + 1, floor + HOUSE_TALL + 1)));
}

bool isHamlet(ulong vertex, Island shape, ref const Tuning tuning) {
    return shape.form == Form.mesa && shape.radius >= STACK_RADIUS && roll(vertex, HAMLET_SALT) < tuning.hamletOdds;
}

bool isStacked(ulong vertex, Island shape, ref const Tuning tuning) {
    return shape.form == Form.mesa && shape.radius >= STACK_RADIUS && roll(vertex, STACK_SALT) < tuning.stackOdds;
}

void island(Turtle quarter, Island shape, ref const Materials materials) {
    foreach (x; 0 .. shape.radius) {
        foreach (y; 0 .. shape.radius) {
            double away = sqrt((x + 0.5) * (x + 0.5) + (y + 0.5) * (y + 0.5));
            if (away < shape.radius) {
                double rise = heightAt(away, shape.radius);
                int top = topAt(shape, rise);
                int bottom = -cast(int)(sqrt(rise) * shape.radius);
                Span column = Span(x, x);
                Span row = Span(y, y);
                stack(quarter, materials.stone, column, row, bottom, top - SOIL - 1);
                stack(quarter, materials.soil, column, row, higherOf(bottom, top - SOIL), top - 1);
                quarter.paint(materials.turf, boxOf(column, row, Span(top, top)));
            }
        }
    }
}

void palm(Turtle quarter, Island shape, ref const Materials materials) {
    int base = centreTop(shape) + 1;
    quarter.paint(materials.trunk, boxOf(Span(0, 0), Span(0, 0), Span(base, base + TRUNK_TALL)));
    quarter.fill(materials.leaves, boxOf(Span(0, CROWN), Span(0, 0), Span(base + TRUNK_TALL, base + TRUNK_TALL)));
    quarter.fill(materials.leaves, boxOf(Span(0, 0), Span(0, CROWN), Span(base + TRUNK_TALL, base + TRUNK_TALL)));
    quarter.fill(materials.leaves, boxOf(Span(0, 1), Span(0, 1), Span(base + TRUNK_TALL + 1, base + TRUNK_TALL + 1)));
}

enum Joint : ubyte {
    none,
    limb,
    bridge,
}

struct Link {
    Joint joint;
    int width;
}

Link linkOf(Turtle start, ref const Root root) {
    Turtle end = start.forward(1).pitchUp().pitchUp();
    ulong here = start.probeHash(SitePart.vertex);
    ulong there = end.probeHash(SitePart.vertex);
    if (parentOf(start) == there || parentOf(end) == here) {
        return Link(Joint.limb, higherOf(MOST_LIMB - lowerOf(depthOf(start), depthOf(end)), 1));
    } else if (isIsland(here, root) && isIsland(there, root) && roll(start.probeHash(SitePart.edge), BRIDGE_SALT) < root.canopy.tuning.bridgeOdds) {
        return Link(Joint.bridge, BRIDGE_HALF);
    } else {
        return Link.init;
    }
}

enum Along : ubyte {
    x,
    y,
}

void across(Turtle quarter, Along along, Material material, Span length, Span side, Span z) {
    final switch (along) {
        case Along.x:
            quarter.paint(material, boxOf(length, side, z));
            break;
        case Along.y:
            quarter.paint(material, boxOf(side, length, z));
            break;
    }
}

void joinAlong(Turtle quarter, Along along, Link link, int from, int far, ref const Materials materials) {
    final switch (link.joint) {
        case Joint.none:
        case Joint.bridge:
            break;
        case Joint.limb:
            if (from <= far) {
                across(quarter, along, materials.limb, Span(from, far), Span(0, link.width - 1), Span(LIMB_Z - link.width, LIMB_Z + link.width - 1));
            }
            break;
    }
}

void bridgeHalf(Turtle end, int reach, ref const Materials materials) {
    int edge = end.edgeCells();
    double lift = LIFT_EDGES * edge;
    double stretch = cosh(end.edgeLength() * LIFT_EDGES);
    double half = edge / 2.0;
    double rim = reach / stretch;
    double along = rim;
    Drawing plane = end.openPen();
    while (along < half) {
        double share = (along - rim) / (half - rim) / 2;
        double dip = BRIDGE_SAG * 4 * share * (1 - share);
        plane.forward(along).lift(UPRIGHT_DEGREES).forward(lift - dip + BRIDGE_DECK).lift(-UPRIGHT_DEGREES).limbBuilt(materials.bridge, BRIDGE_STEP * stretch + BRIDGE_OVERLAP, BRIDGE_RADIUS, BRIDGE_RADIUS);
        along += BRIDGE_STEP;
    }
}

void quarterOf(Turtle corner, Turtle previous, ref const Root root) {
    const(Materials)* materials = &root.canopy.materials;
    const(Tuning)* tuning = &root.canopy.tuning;
    Turtle quarter = upright(corner).forward(LIFT_EDGES);
    int far = quarter.column().high;
    ulong vertex = corner.probeHash(SitePart.vertex);
    int reach = 0;
    bool bearing = corner.probeRising().exists;
    if (isIsland(vertex, root) || bearing) {
        Island shape = islandOf(vertex);
        if (vertex == root.vertex || bearing) {
            shape = Island(LEAST_RADIUS + RADIUS_CHOICES - 1, Form.mesa);
        }
        island(quarter, shape, *materials);
        reach = shape.radius;
        if (vertex != root.vertex && !bearing) {
            if (isStacked(vertex, shape, *tuning)) {
                stackedHouse(quarter, shape, *materials);
            } else if (isHamlet(vertex, shape, *tuning)) {
                cottage(quarter, centreTop(shape), *materials);
            } else if (roll(vertex, HOUSE_SALT) < tuning.houseOdds) {
                house(quarter, shape, *materials);
            } else if (roll(vertex, PALM_SALT) < tuning.palmOdds) {
                palm(quarter, shape, *materials);
            }
        }
    }
    if (!isIsland(vertex, root) && roll(vertex, PERCH_SALT) < tuning.perchOdds) {
        quarter.paint(materials.plank, boxOf(Span(0, PERCH_HALF), Span(0, PERCH_HALF), Span(0, 0)));
        hut(quarter, 0, UPPER_HALF, *materials);
        reach = PERCH_HALF + 1;
    }
    Link ahead = linkOf(corner, root);
    Link behind = linkOf(previous, root);
    joinAlong(quarter, Along.x, ahead, reach, far, *materials);
    joinAlong(quarter, Along.y, behind, reach, far, *materials);
    if (ahead.joint == Joint.bridge) {
        bridgeHalf(corner, reach, *materials);
    }
    if (behind.joint == Joint.bridge) {
        bridgeHalf(previous.forward(1).pitchUp().pitchUp(), reach, *materials);
    }
}

enum int LIFT_EDGES = 1;
enum double REACH_ABOVE = 46;
enum double REACH_BELOW = 2;
immutable Spot ARRIVAL = Spot(7.5, 0.5, 28);
immutable Spot ARRIVAL_TOWARD = Spot(12, 0.5, 28);

void face(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Root root = dataOf!Root(data);
    if (risen.hasRisen) {
        root.vertex = Turtle(api, risen.foot).probeHash(SitePart.vertex);
    }
    Turtle[FACE_CORNERS] corners = cornersOf(Turtle(api, site));
    foreach (index, corner; corners) {
        quarterOf(corner, corners[(index + FACE_CORNERS - 1) % FACE_CORNERS], root);
    }
}
