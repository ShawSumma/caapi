module plugins.ship.tether;

import common.material : Material;
import common.worldgen.site : Down, Rhythm, SitePart, Span, Weight;
import plugins.ship.materials : Materials;
import plugins.ship.plan : HUB_FLOOR;
import plugins.ship.tags : CABLE_AREA;
import plugins.ship.trunk : DOOR_HEIGHT, LAMP_PHASE, SHELL, StairStop, TURN_RISE, eachStairStop, paintWithin, treadOfHeight;
import plugins.turtle.turtle : NEWEL, PORT, Tread, Turtle, at, boxOf, centered;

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
    return centered(SHELL);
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
    Span inside = centered(PORT);
    up.paint(materials.hull, boxOf(across(), within(across()), heights));
    up.paint(Material.none, boxOf(inside, within(inside), heights));
    up.paint(materials.window, boxOf(at(SHELL - 1), within(centered(1)), heights), Rhythm(WINDOW_EVERY, WINDOW_FROM, WINDOW_HIGH));
    up.paint(materials.lamp, boxOf(centered(1), within(at(SHELL - 1)), heights), Rhythm(TURN_RISE, LAMP_PHASE, 1));
    up.paint(materials.rail, boxOf(NEWEL, within(NEWEL), heights));
    foreach (step; 0 .. TURN_RISE) {
        Tread tread = treadOfHeight(step);
        up.paint(materials.deck, boxOf(tread.x, within(tread.y), heights), Rhythm(TURN_RISE, HUB_FLOOR + step + 1, 1));
    }
    paintAlong(up, heights, materials.deck, inside, within(inside), at(HUB_FLOOR));
}

void tetherZone(Turtle up, Span heights, Weight weight) {
    up.room(boxOf(across(), within(across()), heights), CABLE_AREA);
    up.spinZone(boxOf(across(), within(across()), heights), Down.zLow, weight);
    up.spinZone(boxOf(Span(CAR_ACROSS - CAR_ROOM, -SHELL - 1), within(Span(CAR_ALONG - CAR_ROOM, CAR_ALONG + CAR_ROOM)), heights), Down.zLow, weight);
}

bool isCarTread(int height) {
    Tread tread = treadOfHeight(height - HUB_FLOOR - 1);
    return tread.x.low == -PORT && tread.y == at(CAR_ALONG);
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
    Span rail = at(CAR_ACROSS);
    Span sill = Span(CAR_ACROSS + 1, -SHELL - 1);
    Span along = within(at(CAR_ALONG));
    paintWithin(up, heights, materials.carRail, rail, along, Span(low, high));
    paintWithin(up, heights, materials.car, rail, along, at(low));
    foreach (stop; [low, high]) {
        paintWithin(up, heights, materials.hull, sill, along, at(stop));
        paintWithin(up, heights, Material.none, at(-SHELL), along, Span(stop + 1, stop + DOOR_HEIGHT));
    }
}

void tetherBase(Turtle up, ref const Materials materials) {
    up.paint(materials.hull, boxOf(across(), within(across()), at(HUB_FLOOR - 1)));
}

void tetherDoor(Turtle up) {
    up.paint(Material.none, boxOf(treadOfHeight(0).x, at(within(across()).low), Span(HUB_FLOOR + 1, HUB_FLOOR + DOOR_HEIGHT)));
}

Span underArm(Span y, int edge) {
    return Span(edge - 1 - y.high, edge - 1 - y.low);
}

void tetherMouth(Turtle arm, int topStep, ref const Materials materials) {
    int edge = arm.edgeCells();
    Span inside = centered(PORT);
    Span floor = at(HUB_FLOOR);
    Tread top = treadOfHeight(topStep);
    arm.paint(Material.none, boxOf(inside, floor, underArm(within(inside), edge)));
    arm.paint(materials.rail, boxOf(NEWEL, floor, underArm(within(NEWEL), edge)));
    arm.paint(materials.deck, boxOf(top.x, floor, underArm(within(top.y), edge)));
}

void tetherAnnex(Turtle up, Span heights, Annex which, Weight weight, ref const Materials materials) {
    int floor = heights.low + ANNEX_FLOOR;
    Tread landing = treadOfHeight(ANNEX_FLOOR - 1);
    Span beside = Span(SHELL, ANNEX_WALL);
    Span inside = Span(SHELL, ANNEX_WALL - 1);
    Span deep = within(centered(PORT));
    Span tall = Span(floor + 1, floor + ANNEX_HEIGHT - 1);
    up.paint(materials.hull, boxOf(beside, within(across()), Span(floor - 1, floor + ANNEX_HEIGHT)));
    up.paint(Material.none, boxOf(inside, deep, tall));
    up.paint(materials.deck, boxOf(inside, deep, at(floor)));
    up.paint(Material.none, boxOf(at(SHELL - 1), within(landing.y), Span(floor + 1, floor + DOOR_HEIGHT)));
    up.paint(materials.lamp, boxOf(at(ANNEX_WALL), within(centered(1)), at(floor + ANNEX_HEIGHT - 2)));
    final switch (which) {
        case Annex.none:
            break;
        case Annex.farmBay:
            farmRacks(up, floor, materials);
            break;
        case Annex.plateStore:
            up.paint(materials.furniture, boxOf(at(ANNEX_WALL - 1), deep, Span(floor + 1, floor + 10)), Rhythm(3, floor + 1, 2));
            break;
        case Annex.relayRoom:
            up.paint(materials.foam, boxOf(Span(SHELL + 2, ANNEX_WALL - 1), at(deep.low), tall));
            up.paint(materials.foam, boxOf(Span(SHELL + 2, ANNEX_WALL - 1), at(deep.high), tall));
            up.paint(materials.paper, boxOf(at(ANNEX_WALL - 1), within(centered(1)), at(floor + 1)));
            break;
        case Annex.gaugeWalk:
            up.paint(materials.metal, boxOf(at(ANNEX_WALL - 1), deep, at(floor + 1)));
            up.paint(materials.lamp, boxOf(at(ANNEX_WALL - 1), within(centered(1)), at(floor + 3)));
            break;
    }
    double slope = (weight.atHigh - weight.atLow) / up.edgeCells();
    Weight here = Weight(weight.atLow + slope * ANNEX_FLOOR, weight.atLow + slope * (ANNEX_FLOOR + ANNEX_HEIGHT + 1));
    up.spinZone(boxOf(beside, within(across()), Span(floor, floor + ANNEX_HEIGHT)), Down.zLow, here);
    up.room(boxOf(beside, within(across()), Span(floor, floor + ANNEX_HEIGHT)), CABLE_AREA);
}

void farmRacks(Turtle up, int floor, ref const Materials materials) {
    Span deep = within(centered(PORT));
    foreach (rack; 0 .. RACKS) {
        int shelf = floor + rack * RACK_PITCH;
        foreach (y; [deep.low, deep.high]) {
            Material crop = materials.crops.slice()[(up.probeHash(SitePart.edge) + rack + y) % materials.crops.count];
            up.paint(materials.soil, boxOf(Span(SHELL + 1, ANNEX_WALL - 1), at(y), at(shelf)));
            foreach (x; 0 .. (ANNEX_WALL - SHELL - 1) / CROP_SPACING + 1) {
                int cell = SHELL + 1 + x * CROP_SPACING;
                if (cell < ANNEX_WALL) {
                    up.paint(crop, boxOf(at(cell), at(y), at(shelf + 1)));
                }
            }
        }
    }
    up.paint(materials.window, boxOf(at(ANNEX_WALL), within(at(-2)), Span(floor + 1, floor + ANNEX_HEIGHT - 3)));
}

void tetherRoute(Turtle up, int height) {
    int edge = up.edgeCells();
    void stopOn(StairStop at) {
        int stand = at.height + 2 + HUB_FLOOR;
        up.forward(stand / edge).stop(at.x, at.y + SHAFT_CENTER, stand % edge);
    }
    eachStairStop!stopOn(0, height - 2);
}
