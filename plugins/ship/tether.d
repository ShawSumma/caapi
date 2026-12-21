module plugins.ship.tether;

import contract.material : Material;
import contract.site : Down, Rhythm, SitePart, Span, Weight;
import contract.tags : RoomTag;
import plugins.ship.lattice : HUB_FLOOR;
import plugins.ship.materials : Materials;
import plugins.ship.trunk : DOOR_HEIGHT, FIRST_TREAD, QUARTER_TREADS, SHELL, TETHER_AREA, TURN_RISE, paintWithin, treadOfHeight;
import plugins.turtle.turtle : PORT, Tread, Turtle, boxOf, middle;

enum int SHAFT_CENTER = SHELL;
enum int ANNEX_FLOOR = 4;
enum int ANNEX_HEIGHT = 18;
enum int ANNEX_WALL = 11;
enum int RACKS = 4;
enum int RACK_PITCH = 4;
enum int CROP_SPACING = 2;
enum int WINDOW_EVERY = 24;
enum int WINDOW_FROM = 8;
enum int WINDOW_HIGH = 4;
enum int LAMP_PHASE = 2;
enum int CAR_ACROSS = -SHELL - 2;
enum int CAR_ALONG = 0;
enum int CAR_ROOM = 1;

enum Annex : ubyte {
    none,
    farmBay,
    plateStore,
    relayRoom,
    gaugeWalk,
}

Span across() {
    return Span(-SHELL, SHELL - 1);
}

Span within(Span cross) {
    return Span(cross.low + SHAFT_CENTER, cross.high + SHAFT_CENTER);
}

void paintAlong(Turtle up, Span heights, Material material, Span x, Span y, Span z) {
    if (z.low <= heights.high && heights.low <= z.high) {
        up.paint(material, boxOf(x, y, z));
    }
}

void tetherShaft(Turtle up, Span heights, ref const Materials materials) {
    Span inside = Span(-PORT, PORT - 1);
    up.paint(materials.hull, boxOf(across(), within(across()), heights));
    up.paint(Material.none, boxOf(inside, within(inside), heights));
    up.paint(materials.rail, boxOf(Span(-1, 0), within(Span(-1, 0)), heights));
    up.paint(materials.window, boxOf(Span(SHELL - 1, SHELL - 1), within(Span(-1, 0)), heights), Rhythm(WINDOW_EVERY, WINDOW_FROM, WINDOW_HIGH));
    up.paint(materials.lamp, boxOf(Span(-1, 0), within(Span(SHELL - 1, SHELL - 1)), heights), Rhythm(TURN_RISE, LAMP_PHASE, 1));
    foreach (step; 0 .. TURN_RISE) {
        Tread tread = treadOfHeight(step);
        up.paint(materials.deck, boxOf(tread.x, within(tread.y), heights), Rhythm(TURN_RISE, HUB_FLOOR + step + 1, 1));
    }
    paintAlong(up, heights, materials.deck, inside, within(inside), Span(HUB_FLOOR, HUB_FLOOR));
}

void tetherZone(Turtle up, Span heights, Weight weight) {
    up.room(boxOf(across(), within(across()), heights), RoomTag.of(TETHER_AREA));
    up.spinZone(boxOf(across(), within(across()), heights), Down.zLow, weight);
    up.spinZone(boxOf(Span(CAR_ACROSS - CAR_ROOM, -SHELL - 1), within(Span(CAR_ALONG - CAR_ROOM, CAR_ALONG + CAR_ROOM)), heights), Down.zLow, weight);
}

bool isCarTread(int height) {
    Tread tread = treadOfHeight(height - HUB_FLOOR - 1);
    return tread.x.low == -PORT && tread.y == Span(CAR_ALONG, CAR_ALONG);
}

int carStop(int from, int step) {
    int height = from;
    while (!isCarTread(height)) {
        height += step;
    }
    return height;
}

void tetherCar(Turtle up, Span heights, int highest, ref const Materials materials) {
    int low = carStop(HUB_FLOOR + TURN_RISE, 1);
    int high = carStop(highest - DOOR_HEIGHT, -1);
    Span rail = Span(CAR_ACROSS, CAR_ACROSS);
    Span sill = Span(CAR_ACROSS + 1, -SHELL - 1);
    Span along = within(Span(CAR_ALONG, CAR_ALONG));
    paintWithin(up, heights, materials.carRail, rail, along, Span(low, high));
    paintWithin(up, heights, materials.car, rail, along, Span(low, low));
    foreach (stop; [low, high]) {
        paintWithin(up, heights, materials.deck, sill, along, Span(stop, stop));
        paintWithin(up, heights, Material.none, Span(-SHELL, -SHELL), along, Span(stop + 1, stop + DOOR_HEIGHT));
    }
}

void tetherDoor(Turtle up) {
    up.paint(Material.none, boxOf(treadOfHeight(0).x, Span(within(across()).low, within(across()).low), Span(HUB_FLOOR + 1, HUB_FLOOR + DOOR_HEIGHT)));
}

Span underArm(Span y, int edge) {
    return Span(edge - 1 - y.high, edge - 1 - y.low);
}

void tetherMouth(Turtle arm, int topStep, ref const Materials materials) {
    int edge = arm.edgeCells();
    Span inside = Span(-PORT, PORT - 1);
    Span floor = Span(HUB_FLOOR, HUB_FLOOR);
    Tread top = treadOfHeight(topStep);
    arm.paint(Material.none, boxOf(inside, floor, underArm(within(inside), edge)));
    arm.paint(materials.rail, boxOf(Span(-1, 0), floor, underArm(within(Span(-1, 0)), edge)));
    arm.paint(materials.deck, boxOf(top.x, floor, underArm(within(top.y), edge)));
}

void tetherAnnex(Turtle up, Span heights, Annex which, Weight weight, ref const Materials materials) {
    int floor = heights.low + ANNEX_FLOOR;
    Tread landing = treadOfHeight(ANNEX_FLOOR - 1);
    Span beside = Span(SHELL, ANNEX_WALL);
    Span inside = Span(SHELL, ANNEX_WALL - 1);
    Span deep = within(Span(-PORT, PORT - 1));
    Span tall = Span(floor + 1, floor + ANNEX_HEIGHT - 1);
    up.paint(materials.hull, boxOf(beside, within(across()), Span(floor, floor + ANNEX_HEIGHT)));
    up.paint(Material.none, boxOf(inside, deep, tall));
    up.paint(materials.deck, boxOf(inside, deep, Span(floor, floor)));
    up.paint(Material.none, boxOf(Span(SHELL - 1, SHELL - 1), within(landing.y), Span(floor + 1, floor + DOOR_HEIGHT)));
    up.paint(materials.lamp, boxOf(Span(ANNEX_WALL, ANNEX_WALL), within(Span(-1, 0)), Span(floor + ANNEX_HEIGHT - 2, floor + ANNEX_HEIGHT - 2)));
    final switch (which) {
        case Annex.none:
            break;
        case Annex.farmBay:
            farmRacks(up, floor, materials);
            break;
        case Annex.plateStore:
            up.paint(materials.furniture, boxOf(Span(ANNEX_WALL - 1, ANNEX_WALL - 1), deep, Span(floor + 1, floor + 10)), Rhythm(3, floor + 1, 2));
            break;
        case Annex.relayRoom:
            up.paint(materials.foam, boxOf(Span(SHELL + 2, ANNEX_WALL - 1), Span(deep.low, deep.low), tall));
            up.paint(materials.foam, boxOf(Span(SHELL + 2, ANNEX_WALL - 1), Span(deep.high, deep.high), tall));
            up.paint(materials.paper, boxOf(Span(ANNEX_WALL - 1, ANNEX_WALL - 1), within(Span(-1, 0)), Span(floor + 1, floor + 1)));
            break;
        case Annex.gaugeWalk:
            up.paint(materials.metal, boxOf(Span(ANNEX_WALL - 1, ANNEX_WALL - 1), deep, Span(floor + 1, floor + 1)));
            up.paint(materials.lamp, boxOf(Span(ANNEX_WALL - 1, ANNEX_WALL - 1), within(Span(-1, 0)), Span(floor + 3, floor + 3)));
            break;
    }
    double slope = (weight.atHigh - weight.atLow) / up.edgeCells();
    Weight here = Weight(weight.atLow + slope * ANNEX_FLOOR, weight.atLow + slope * (ANNEX_FLOOR + ANNEX_HEIGHT + 1));
    up.spinZone(boxOf(beside, within(across()), Span(floor, floor + ANNEX_HEIGHT)), Down.zLow, here);
    up.room(boxOf(beside, within(across()), Span(floor, floor + ANNEX_HEIGHT)), RoomTag.of(TETHER_AREA));
}

void farmRacks(Turtle up, int floor, ref const Materials materials) {
    Span deep = within(Span(-PORT, PORT - 1));
    foreach (rack; 0 .. RACKS) {
        int shelf = floor + rack * RACK_PITCH;
        foreach (y; [deep.low, deep.high]) {
            Material crop = materials.crops.items[(up.probeHash(SitePart.edge) + rack + y) % materials.crops.count];
            up.paint(materials.soil, boxOf(Span(SHELL + 1, ANNEX_WALL - 1), Span(y, y), Span(shelf, shelf)));
            foreach (x; 0 .. (ANNEX_WALL - SHELL - 1) / CROP_SPACING + 1) {
                int at = SHELL + 1 + x * CROP_SPACING;
                if (at < ANNEX_WALL) {
                    up.paint(crop, boxOf(Span(at, at), Span(y, y), Span(shelf + 1, shelf + 1)));
                }
            }
        }
    }
    up.paint(materials.window, boxOf(Span(ANNEX_WALL, ANNEX_WALL), within(Span(-2, -2)), Span(floor + 1, floor + ANNEX_HEIGHT - 3)));
}

void tetherRoute(Turtle up, int height) {
    int edge = up.edgeCells();
    foreach (step; 0 .. height - 2) {
        if ((step + FIRST_TREAD) % QUARTER_TREADS == 0) {
            Tread tread = treadOfHeight(step);
            int stand = step + 2 + HUB_FLOOR;
            up.forward(stand / edge).stop(middle(tread.x), middle(tread.y) + SHAFT_CENTER, stand % edge);
        }
    }
}
