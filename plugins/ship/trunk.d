module plugins.ship.trunk;

import plugins.api.api : Api, Down, KindId, Material, Rhythm, Site, Span, Weight;
import plugins.api.content : Content;
import plugins.ship.materials : materials, resolveMaterials;
import plugins.turtle.turtle : PORT, Tread, Turtle, boxOf, higherOf, lowerOf, middle, negated;

enum int LANDINGS = 43;
enum int SEAM_FIRST_LANDING = 10;
enum int KEEL_FIRST_LANDING = 33;
enum int SHELL = PORT + 1;
enum int SIDE_TREADS = 2;
enum int QUARTER_TREADS = 1 + SIDE_TREADS;
enum int TURN_RISE = 4 * QUARTER_TREADS;
enum int FIRST_TREAD = 2 * QUARTER_TREADS;
enum int WINDOW_LOW = 8;
enum int WINDOW_HIGH = 4;
enum int LAMP_PHASE = 2;
enum int DOOR_HEIGHT = 5;
enum int KEEL_FLOOR = -12;
enum float OUTSIDE_STOP = -(SHELL + 2);
enum int PLAZA_FOOTING = 12;
enum int PLAZA_HALF = 10;
enum int LEG_EDGES = 2;
enum int LEG_WIDTH = 3;
enum double BAND_WEIGHT = 0.1;
enum int NUMBER_HEIGHT = 1;
enum int TENS_ACROSS = 0;
enum int UNITS_ACROSS = -1;
enum int WEIGHT_BAND_ACROSS = 2;
enum int BOARD_OUT = 3;
enum int BOARD_ACROSS = 4;
enum int MAST_FIRST_WINDOW_LANDING = 5;
enum int BUTTRESS_STEPS = 4;
enum int BUTTRESS_TREAD = 1;
enum int BUTTRESS_HALF = 2;
immutable int[4] CATAPULT_TRACKS = [-8, -5, 4, 7];
enum int LIFT_ACROSS = -1;
enum int LIFT_OUT = -SHELL - 2;
enum int LIFT_ROOM = 1;
enum int LIFT_BREAKER = 2;
enum int LAUNCH_RAMP = 3;

void resolveShip(const(Content)* content) {
    resolveMaterials(content);
}

struct Leg {
    int x;
    int y;
}

immutable Leg[3] LEGS = [Leg(7, 7), Leg(7, -10), Leg(-10, 7)];

enum FootDress : ubyte {
    ground,
    mast,
}

Material footStone(FootDress dress, Material usual) {
    final switch (dress) {
        case FootDress.ground:
            return usual;
        case FootDress.mast:
            return materials.mastStone;
    }
}

int firstWindowCell(FootDress dress, int edge) {
    final switch (dress) {
        case FootDress.ground:
            return 0;
        case FootDress.mast:
            return (MAST_FIRST_WINDOW_LANDING - 1) * edge;
    }
}

struct Weights {
    double foot;
    double keel;
    double paintedKeel;
    double lastBand;
    int bands;
}

int bandCell(int edge, Weights weights, int band) {
    int seam = (KEEL_FIRST_LANDING - SEAM_FIRST_LANDING) * edge;
    double climbing = 1;
    if (weights.paintedKeel < weights.foot) {
        climbing = -1;
    }
    double weight = weights.lastBand - climbing * BAND_WEIGHT * (weights.bands - band);
    double share = (weight - weights.foot) / (weights.paintedKeel - weights.foot);
    return SEAM_FIRST_LANDING * edge + cast(int)(seam * share + 0.5);
}

Tread treadOfHeight(int height) {
    int at = (height + FIRST_TREAD) % TURN_RISE;
    int part = at % QUARTER_TREADS;
    Span ring = Span(1, PORT - 1);
    Tread tread = Tread(ring, ring);
    if (part > 0) {
        tread.x = Span(1 - part, 1 - part);
    }
    foreach (_; 0 .. at / QUARTER_TREADS) {
        tread = Tread(negated(tread.y), tread.x);
    }
    return tread;
}

int trunkTop(Turtle up) {
    return LANDINGS * up.edgeCells() + KEEL_FLOOR;
}

bool overlaps(Span a, Span b) {
    return a.low <= b.high && b.low <= a.high;
}

Span overlapOf(Span a, Span b) {
    return Span(higherOf(a.low, b.low), lowerOf(a.high, b.high));
}

void paintWithin(Turtle up, Span heights, Material material, Span x, Span y, Span z, Rhythm rhythm) {
    if (overlaps(z, heights)) {
        up.paint(material, boxOf(x, y, overlapOf(z, heights)), rhythm);
    }
}

void paintWithin(Turtle up, Span heights, Material material, Span x, Span y, Span z) {
    if (overlaps(z, heights)) {
        up.paint(material, boxOf(x, y, overlapOf(z, heights)));
    }
}

void trunkZone(Turtle up, Span heights, Span x, Span y, Span z, double low, double high) {
    if (overlaps(z, heights)) {
        Span held = overlapOf(z, heights);
        double slope = (high - low) / (z.high + 1 - z.low);
        up.spinZone(boxOf(x, y, held), Down.zLow, Weight(low + slope * (held.low - z.low), low + slope * (held.high + 1 - z.low)));
    }
}

bool isLiftTread(int height) {
    Tread tread = treadOfHeight(height);
    return tread.x == Span(LIFT_ACROSS, LIFT_ACROSS) && tread.y.high < 0;
}

int liftTop(Turtle up) {
    int height = trunkTop(up) - 1 - DOOR_HEIGHT;
    while (!isLiftTread(height)) {
        height -= 1;
    }
    return height;
}

void trunkLift(Turtle up, Span heights) {
    int top = liftTop(up);
    Span across = Span(LIFT_ACROSS, LIFT_ACROSS);
    Span rail = Span(LIFT_OUT, LIFT_OUT);
    Span sill = Span(LIFT_OUT + 1, -SHELL - 1);
    paintWithin(up, heights, materials.carRail, across, rail, Span(0, top));
    paintWithin(up, heights, materials.carDead, across, rail, Span(0, 0));
    paintWithin(up, heights, materials.deck, across, sill, Span(top, top));
    paintWithin(up, heights, Material.none, across, Span(-SHELL, -SHELL), Span(top + 1, top + DOOR_HEIGHT));
    if (heights.low == 0) {
        Span beside = Span(-SHELL - 1, -SHELL - 1);
        up.paint(materials.metal, boxOf(Span(LIFT_BREAKER, LIFT_BREAKER + 1), beside, Span(0, 0)));
        up.paint(materials.breakerClosed, boxOf(Span(LIFT_BREAKER, LIFT_BREAKER), beside, Span(1, 1)));
        up.paint(materials.plateA3, boxOf(Span(LIFT_BREAKER, LIFT_BREAKER), beside, Span(2, 2)));
        up.paint(materials.liftCard, boxOf(Span(LIFT_BREAKER + 1, LIFT_BREAKER + 1), beside, Span(1, 1)));
    }
}

double weightAt(int edge, Weights weights, int height) {
    int seam = SEAM_FIRST_LANDING * edge;
    int keel = KEEL_FIRST_LANDING * edge;
    if (height <= seam) {
        return weights.foot;
    } else if (height >= keel) {
        return weights.keel;
    } else {
        return weights.foot + (weights.keel - weights.foot) * (height - seam) / (keel - seam);
    }
}

void trunkZones(Turtle up, Span heights, Weights weights, FootDress dress) {
    int edge = up.edgeCells();
    int seam = SEAM_FIRST_LANDING * edge;
    int keel = KEEL_FIRST_LANDING * edge;
    Span shaft = Span(-SHELL, SHELL - 1);
    foreach (z; [Span(0, seam - 1), Span(seam, keel - 1), Span(keel, trunkTop(up) - 1)]) {
        trunkZone(up, heights, shaft, shaft, z, weightAt(edge, weights, z.low), weightAt(edge, weights, z.high + 1));
        if (dress == FootDress.ground) {
            trunkZone(up, heights, Span(LIFT_ACROSS - LIFT_ROOM, LIFT_ACROSS + LIFT_ROOM), Span(LIFT_OUT - LIFT_ROOM, -SHELL - 1), z, weightAt(edge, weights, z.low), weightAt(edge, weights, z.high + 1));
        }
    }
}

void mastLauncher(Turtle up) {
    int from = SHELL + BUTTRESS_STEPS * BUTTRESS_TREAD;
    int ramp = lowerOf(LAUNCH_RAMP, up.column().high - from);
    int level = up.column().high - ramp;
    foreach (track; CATAPULT_TRACKS) {
        Span y = Span(track, track);
        up.paint(materials.carRail, boxOf(Span(from, level), y, Span(0, 0)));
        foreach (step; 0 .. ramp + 1) {
            if (step > 0) {
                up.paint(materials.metal, boxOf(Span(level + step, level + step), y, Span(step - 1, step - 1)));
            }
            up.paint(materials.carRail, boxOf(Span(level + step, level + step), y, Span(step, step + 1)));
        }
        up.paint(materials.launchCar, boxOf(Span(from, from), y, Span(0, 0)));
    }
}

void trunkShell(Turtle up, Span heights, FootDress dress) {
    Span shaft = Span(-SHELL, SHELL - 1);
    Span inside = Span(-PORT, PORT - 1);
    paintWithin(up, heights, materials.hull, shaft, shaft, heights);
    paintWithin(up, heights, Material.none, inside, inside, heights);
    paintWithin(up, heights, materials.rail, Span(-1, 0), Span(-1, 0), heights);
    paintWithin(up, heights, materials.window, Span(SHELL - 1, SHELL - 1), Span(-1, 0), Span(firstWindowCell(dress, up.edgeCells()), trunkTop(up) - 1), Rhythm(up.edgeCells(), WINDOW_LOW, WINDOW_HIGH));
    paintWithin(up, heights, materials.lamp, Span(-1, 0), Span(SHELL - 1, SHELL - 1), heights, Rhythm(TURN_RISE, LAMP_PHASE, 1));
}

void trunkStair(Turtle up, Span heights, FootDress dress) {
    Span dressed = Span(0, SEAM_FIRST_LANDING * up.edgeCells() - 1);
    Material stone = footStone(dress, materials.footStep);
    foreach (step; 0 .. TURN_RISE) {
        Tread tread = treadOfHeight(step);
        paintWithin(up, heights, materials.deck, tread.x, tread.y, heights, Rhythm(TURN_RISE, step, 1));
        paintWithin(up, heights, stone, tread.x, tread.y, dressed, Rhythm(TURN_RISE, step, 1));
    }
}

void trunkBands(Turtle up, Span heights, Weights weights) {
    foreach (band; 1 .. weights.bands + 1) {
        int cell = bandCell(up.edgeCells(), weights, band);
        paintWithin(up, heights, materials.band, Span(-SHELL, -SHELL), Span(-PORT, PORT - 1), Span(cell, cell));
        paintWithin(up, heights, materials.band, Span(-PORT, PORT - 1), Span(-SHELL, -SHELL), Span(cell, cell));
    }
}

void trunkStencil(Turtle up, Span heights, Material material, int across, int height) {
    paintWithin(up, heights, material, Span(-SHELL, -SHELL), Span(across, across), Span(height, height));
}

void trunkNumbers(Turtle up, Span heights) {
    int edge = up.edgeCells();
    foreach (landing; 1 .. LANDINGS + 1) {
        int height = (landing - 1) * edge + NUMBER_HEIGHT;
        if (landing >= 10) {
            trunkStencil(up, heights, materials.digits.items[landing / 10], TENS_ACROSS, height);
        }
        trunkStencil(up, heights, materials.digits.items[landing % 10], UNITS_ACROSS, height);
    }
}

void trunkWeightBands(Turtle up, Span heights, Weights weights) {
    foreach (band; 1 .. weights.bands + 1) {
        trunkStencil(up, heights, materials.weightBand, WEIGHT_BAND_ACROSS, bandCell(up.edgeCells(), weights, band) + 1);
    }
}

void trunkDoor(Turtle up, Span heights) {
    Tread first = treadOfHeight(0);
    paintWithin(up, heights, Material.none, Span(-SHELL, -SHELL), first.y, Span(0, DOOR_HEIGHT - 1));
}

Span joinedToShell(Span leg) {
    if (leg.low < 0) {
        return Span(leg.low, -SHELL - 1);
    } else {
        return Span(SHELL, leg.high);
    }
}

void trunkLegs(Turtle up, Span heights) {
    int height = LEG_EDGES * up.edgeCells();
    foreach (leg; LEGS) {
        Span x = Span(leg.x, leg.x + LEG_WIDTH - 1);
        Span y = Span(leg.y, leg.y + LEG_WIDTH - 1);
        paintWithin(up, heights, materials.leg, x, y, Span(0, height - 1));
        paintWithin(up, heights, materials.leg, joinedToShell(x), joinedToShell(y), Span(height - LEG_WIDTH, height - 1));
    }
}

void trunkFootBoard(Turtle up, Material board) {
    Span x = Span(-SHELL - BOARD_OUT, -SHELL - BOARD_OUT);
    Span y = Span(BOARD_ACROSS, BOARD_ACROSS);
    up.paint(materials.rail, boxOf(x, y, Span(0, 0)));
    up.paint(board, boxOf(x, y, Span(1, 1)));
}

void trunkPlaza(Turtle up, FootDress dress) {
    Span flat = Span(-PLAZA_HALF, PLAZA_HALF - 1);
    Material paving = footStone(dress, materials.plaza);
    up.fill(paving, boxOf(flat, flat, Span(-PLAZA_FOOTING, -2)));
    up.paint(paving, boxOf(flat, flat, Span(-1, -1)));
    up.paint(Material.none, boxOf(flat, flat, Span(0, up.edgeCells() - 1)));
    foreach (step; 1 .. up.column().high + 2 - PLAZA_HALF) {
        plazaRing(up, paving, PLAZA_HALF + step, step);
    }
}

void plazaRing(Turtle up, Material paving, int half, int step) {
    Span side = Span(-half, half - 1);
    Span between = Span(1 - half, half - 2);
    Span under = Span(-PLAZA_FOOTING, -1 - step);
    Span over = Span(step, up.edgeCells() - 1);
    Span low = Span(side.low, side.low);
    Span high = Span(side.high, side.high);
    foreach (x; [low, high]) {
        up.fill(paving, boxOf(x, side, under));
        up.paint(Material.none, boxOf(x, side, over));
    }
    foreach (y; [low, high]) {
        up.fill(paving, boxOf(between, y, under));
        up.paint(Material.none, boxOf(between, y, over));
    }
}

void mastButtresses(Turtle up, Span heights) {
    Span across = Span(-BUTTRESS_HALF, BUTTRESS_HALF - 1);
    foreach (step; 0 .. BUTTRESS_STEPS) {
        Span tall = Span(0, (BUTTRESS_STEPS - step) * up.edgeCells() / 2 - 1);
        int out_ = SHELL + step * BUTTRESS_TREAD;
        Span beyond = Span(out_, out_ + BUTTRESS_TREAD - 1);
        paintWithin(up, heights, materials.mastStone, beyond, across, tall);
        paintWithin(up, heights, materials.mastStone, across, beyond, tall);
        paintWithin(up, heights, materials.mastStone, across, negated(beyond), tall);
    }
}

void mastRails(Turtle up) {
    Span run = Span(SHELL + BUTTRESS_STEPS * BUTTRESS_TREAD, up.column().high);
    foreach (track; CATAPULT_TRACKS) {
        up.paint(materials.metal, boxOf(run, Span(track, track), Span(-1, -1)));
    }
}

void paintTrunk(Turtle up, Span heights, Weights weights, FootDress dress) {
    if (heights.low == 0) {
        trunkPlaza(up, dress);
    }
    trunkShell(up, heights, dress);
    trunkStair(up, heights, dress);
    final switch (dress) {
        case FootDress.ground:
            trunkLegs(up, heights);
            break;
        case FootDress.mast:
            mastButtresses(up, heights);
            break;
    }
    trunkBands(up, heights, weights);
    trunkNumbers(up, heights);
    trunkWeightBands(up, heights, weights);
    trunkDoor(up, heights);
    if (dress == FootDress.ground) {
        trunkLift(up, heights);
    }
    if (heights.low == 0 && dress == FootDress.mast) {
        mastRails(up);
        mastLauncher(up);
        trunkFootBoard(up, materials.airBoard);
    }
    trunkZones(up, heights, weights, dress);
}

void trunkRoute(Turtle up, int top) {
    Tread first = treadOfHeight(0);
    up.stop(OUTSIDE_STOP, middle(first.y), 0);
    int edge = up.edgeCells();
    foreach (height; 0 .. top) {
        if ((height + FIRST_TREAD) % QUARTER_TREADS == 0) {
            Tread tread = treadOfHeight(height);
            up.forward((height + 1) / edge).stop(middle(tread.x), middle(tread.y), (height + 1) % edge);
        }
    }
}

struct Descent {
    KindId ground;
    Weights weights;
    int walked;
    FootDress dress;
}

void descentStructure(const(Api)* api, Site at, const(void)* data) {
    Descent descent = *cast(const(Descent)*) data;
    Turtle site = Turtle(api, at);
    if (descent.walked == 0) {
        site.dropGround(descent.ground, LANDINGS);
    }
    int edge = site.edgeCells();
    Turtle up = site.forward(LANDINGS - descent.walked).pitchUp().pitchUp();
    int low = (LANDINGS - 1 - descent.walked) * edge;
    paintTrunk(up, Span(low, lowerOf(low + edge, trunkTop(up)) - 1), descent.weights, descent.dress);
    descent.walked += 1;
    if (descent.walked < LANDINGS && !site.forward(1).grow(&descentStructure, &descent, Descent.sizeof)) {
        site.fail("a ship's trunk ran back behind itself");
    }
}
