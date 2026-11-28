module plugins.ship.tether;

import plugins.api.api : Down, Material, Rhythm, SitePart, Span, Weight;
import plugins.ship.materials : materials;
import plugins.ship.trunk : QUARTER_TREADS, FIRST_TREAD, SHELL, TURN_RISE, treadOfHeight;
import plugins.turtle.turtle : PORT, Tread, Turtle, boxOf, higherOf, lowerOf, middle;

enum int SHAFT_CENTER = 7;
enum int GALLERY_WALL = -12;
enum int GALLERY_FAR = 8;
enum int GALLERY_FLOOR = 4;
enum int GALLERY_ROOF = 10;
enum int GALLERY_HEAD = 8;
enum int DOOR_FIRST = 1;
enum int DOOR_LAST = 5;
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
        up.paint(material, boxOf(x, y, Span(higherOf(z.low, heights.low), lowerOf(z.high, heights.high))));
    }
}

void tetherShaft(Turtle up, Span heights, Weight weight) {
    Span inside = Span(-PORT, PORT - 1);
    up.paint(materials.hull, boxOf(across(), within(across()), heights));
    up.paint(Material.none, boxOf(inside, within(inside), heights));
    up.paint(materials.rail, boxOf(Span(-1, 0), within(Span(-1, 0)), heights));
    up.paint(materials.window, boxOf(Span(SHELL - 1, SHELL - 1), within(Span(-1, 0)), heights), Rhythm(WINDOW_EVERY, WINDOW_FROM, WINDOW_HIGH));
    up.paint(materials.lamp, boxOf(Span(-1, 0), within(Span(SHELL - 1, SHELL - 1)), heights), Rhythm(TURN_RISE, LAMP_PHASE, 1));
    foreach (step; 0 .. TURN_RISE) {
        Tread tread = treadOfHeight(step);
        up.paint(materials.deck, boxOf(tread.x, within(tread.y), heights), Rhythm(TURN_RISE, step + 1, 1));
    }
    paintAlong(up, heights, materials.deck, inside, within(inside), Span(0, 0));
    up.zone(boxOf(across(), within(across()), heights), Down.zLow, weight);
}

void tetherGallery(Turtle up, Weight cabin) {
    Span length = Span(0, GALLERY_FAR);
    Span beside = Span(GALLERY_WALL, -SHELL - 1);
    Span rise = Span(GALLERY_FLOOR + 1, GALLERY_ROOF - 1);
    up.paint(materials.hull, boxOf(beside, Span(GALLERY_FLOOR, GALLERY_ROOF), length));
    up.paint(Material.none, boxOf(Span(GALLERY_WALL + 1, -SHELL - 1), rise, Span(0, GALLERY_FAR - 1)));
    up.paint(materials.deck, boxOf(Span(GALLERY_WALL + 1, -SHELL - 1), Span(GALLERY_FLOOR, GALLERY_FLOOR), Span(0, GALLERY_FAR - 1)));
    up.paint(materials.lamp, boxOf(Span(GALLERY_WALL, GALLERY_WALL), Span(GALLERY_HEAD, GALLERY_HEAD), Span(2, 3)));
    up.paint(Material.none, boxOf(Span(-SHELL, -SHELL), Span(GALLERY_FLOOR + 1, GALLERY_HEAD), Span(DOOR_FIRST, DOOR_LAST)));
    up.zone(boxOf(beside, up.column(), length), Down.yLow, cabin);
}

void tetherAnnex(Turtle up, int base, Annex which, Weight weight) {
    int floor = base + ANNEX_FLOOR;
    Tread landing = treadOfHeight(ANNEX_FLOOR - 1);
    Span beside = Span(SHELL, ANNEX_WALL);
    Span inside = Span(SHELL, ANNEX_WALL - 1);
    Span deep = within(Span(-PORT, PORT - 1));
    Span tall = Span(floor + 1, floor + ANNEX_HEIGHT - 1);
    up.paint(materials.hull, boxOf(beside, within(across()), Span(floor, floor + ANNEX_HEIGHT)));
    up.paint(Material.none, boxOf(inside, deep, tall));
    up.paint(materials.deck, boxOf(inside, deep, Span(floor, floor)));
    up.paint(Material.none, boxOf(Span(SHELL - 1, SHELL - 1), within(landing.y), Span(floor + DOOR_FIRST, floor + DOOR_LAST)));
    up.paint(materials.lamp, boxOf(Span(ANNEX_WALL, ANNEX_WALL), within(Span(-1, 0)), Span(floor + ANNEX_HEIGHT - 2, floor + ANNEX_HEIGHT - 2)));
    final switch (which) {
        case Annex.none:
            break;
        case Annex.farmBay:
            farmRacks(up, floor);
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
    up.zone(boxOf(beside, within(across()), Span(floor, floor + ANNEX_HEIGHT)), Down.zLow, weight);
}

void farmRacks(Turtle up, int floor) {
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
            up.forward((step + 2) / edge).stop(middle(tread.x), middle(tread.y) + SHAFT_CENTER, (step + 2) % edge);
        }
    }
}
