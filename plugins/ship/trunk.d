module plugins.ship.trunk;

import core.stdc.math : floor;
import contract.api : Api;
import contract.content : Content;
import contract.grounds : KindId;
import contract.material : Material;
import contract.site : Down, Rhythm, Site, Span, Weight;
import contract.tags : RoomTag, tagNamed;
import plugins.ship.materials : Materials;
import plugins.turtle.turtle : Doorstep, PORT, Tread, Turtle, boxOf, floorDiv, floorMod, higherOf, layDoorstep, lowerOf, middle, negated, surfaceCell;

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
enum int FOOT_WALK = LIFT_ROOM - LIFT_OUT - SHELL;
enum int FOOT_STEPS = FOOT_WALK + 1;
enum uint FOOT_SIDES = 4;
enum uint TRUNK_AREA = tagNamed("ship:trunk-area");
enum uint TETHER_AREA = tagNamed("ship:tether-area");
enum uint PIVOT_AREA = tagNamed("ship:pivot-area");
enum uint CABIN_AREA = tagNamed("ship:cabin-area");

struct Leg {
    int x;
    int y;
}

immutable Leg[3] LEGS = [Leg(7, 7), Leg(7, -10), Leg(-10, 7)];

enum FootDress : ubyte {
    ground,
    mast,
}

Material footStone(FootDress dress, Material usual, ref const Materials materials) {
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

void trunkLift(Turtle up, Span heights, int foot, ref const Materials materials) {
    int top = liftTop(up);
    Span across = Span(LIFT_ACROSS, LIFT_ACROSS);
    Span rail = Span(LIFT_OUT, LIFT_OUT);
    Span sill = Span(LIFT_OUT + 1, -SHELL - 1);
    paintWithin(up, heights, materials.carRail, across, rail, Span(foot, top));
    paintWithin(up, heights, materials.carDead, across, rail, Span(foot, foot));
    paintWithin(up, heights, materials.deck, across, sill, Span(top, top));
    paintWithin(up, heights, Material.none, across, Span(-SHELL, -SHELL), Span(top + 1, top + DOOR_HEIGHT));
    if (heights.low <= foot) {
        Span beside = Span(-SHELL - 1, -SHELL - 1);
        up.paint(materials.metal, boxOf(Span(LIFT_BREAKER, LIFT_BREAKER + 1), beside, Span(foot, foot)));
        up.paint(materials.breakerClosed, boxOf(Span(LIFT_BREAKER, LIFT_BREAKER), beside, Span(foot + 1, foot + 1)));
        up.paint(materials.plateA3, boxOf(Span(LIFT_BREAKER, LIFT_BREAKER), beside, Span(foot + 2, foot + 2)));
        up.paint(materials.liftCard, boxOf(Span(LIFT_BREAKER + 1, LIFT_BREAKER + 1), beside, Span(foot + 1, foot + 1)));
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
    foreach (z; [Span(lowerOf(0, heights.low), seam - 1), Span(seam, keel - 1), Span(keel, trunkTop(up) - 1)]) {
        trunkZone(up, heights, shaft, shaft, z, weightAt(edge, weights, z.low), weightAt(edge, weights, z.high + 1));
        if (dress == FootDress.ground) {
            trunkZone(up, heights, Span(LIFT_ACROSS - LIFT_ROOM, LIFT_ACROSS + LIFT_ROOM), Span(LIFT_OUT - LIFT_ROOM, -SHELL - 1), z, weightAt(edge, weights, z.low), weightAt(edge, weights, z.high + 1));
        }
    }
}

void mastLauncher(Turtle up, int foot, ref const Materials materials) {
    int from = SHELL + BUTTRESS_STEPS * BUTTRESS_TREAD;
    int ramp = lowerOf(LAUNCH_RAMP, up.column().high - from);
    int level = up.column().high - ramp;
    foreach (track; CATAPULT_TRACKS) {
        Span y = Span(track, track);
        up.paint(materials.carRail, boxOf(Span(from, level), y, Span(foot, foot)));
        foreach (step; 0 .. ramp + 1) {
            if (step > 0) {
                up.paint(materials.metal, boxOf(Span(level + step, level + step), y, Span(foot + step - 1, foot + step - 1)));
            }
            up.paint(materials.carRail, boxOf(Span(level + step, level + step), y, Span(foot + step, foot + step + 1)));
        }
        up.paint(materials.launchCar, boxOf(Span(from, from), y, Span(foot, foot)));
    }
}

void trunkShell(Turtle up, Span heights, FootDress dress, ref const Materials materials) {
    Span shaft = Span(-SHELL, SHELL - 1);
    Span inside = Span(-PORT, PORT - 1);
    paintWithin(up, heights, materials.hull, shaft, shaft, heights);
    paintWithin(up, heights, Material.none, inside, inside, heights);
    paintWithin(up, heights, materials.rail, Span(-1, 0), Span(-1, 0), heights);
    paintWithin(up, heights, materials.window, Span(SHELL - 1, SHELL - 1), Span(-1, 0), Span(firstWindowCell(dress, up.edgeCells()), trunkTop(up) - 1), Rhythm(up.edgeCells(), WINDOW_LOW, WINDOW_HIGH));
    paintWithin(up, heights, materials.lamp, Span(-1, 0), Span(SHELL - 1, SHELL - 1), heights, Rhythm(TURN_RISE, LAMP_PHASE, 1));
}

void trunkStair(Turtle up, Span heights, FootDress dress, ref const Materials materials) {
    Span dressed = Span(lowerOf(0, heights.low), SEAM_FIRST_LANDING * up.edgeCells() - 1);
    Material stone = footStone(dress, materials.footStep, materials);
    foreach (step; 0 .. TURN_RISE) {
        Tread tread = treadOfHeight(step);
        paintWithin(up, heights, materials.deck, tread.x, tread.y, heights, Rhythm(TURN_RISE, step, 1));
        paintWithin(up, heights, stone, tread.x, tread.y, dressed, Rhythm(TURN_RISE, step, 1));
    }
}

void trunkBands(Turtle up, Span heights, Weights weights, ref const Materials materials) {
    foreach (band; 1 .. weights.bands + 1) {
        int cell = bandCell(up.edgeCells(), weights, band);
        paintWithin(up, heights, materials.band, Span(-SHELL, -SHELL), Span(-PORT, PORT - 1), Span(cell, cell));
        paintWithin(up, heights, materials.band, Span(-PORT, PORT - 1), Span(-SHELL, -SHELL), Span(cell, cell));
    }
}

void trunkStencil(Turtle up, Span heights, Material material, int across, int height) {
    paintWithin(up, heights, material, Span(-SHELL, -SHELL), Span(across, across), Span(height, height));
}

void trunkNumbers(Turtle up, Span heights, ref const Materials materials) {
    int edge = up.edgeCells();
    foreach (landing; 1 .. LANDINGS + 1) {
        int height = (landing - 1) * edge + NUMBER_HEIGHT;
        if (landing >= 10) {
            trunkStencil(up, heights, materials.digits.items[landing / 10], TENS_ACROSS, height);
        }
        trunkStencil(up, heights, materials.digits.items[landing % 10], UNITS_ACROSS, height);
    }
}

void trunkWeightBands(Turtle up, Span heights, Weights weights, ref const Materials materials) {
    foreach (band; 1 .. weights.bands + 1) {
        trunkStencil(up, heights, materials.weightBand, WEIGHT_BAND_ACROSS, bandCell(up.edgeCells(), weights, band) + 1);
    }
}

void trunkDoor(Turtle up, Span heights, int foot) {
    Tread first = treadOfHeight(0);
    paintWithin(up, heights, Material.none, Span(-SHELL, -SHELL), first.y, Span(foot, foot + DOOR_HEIGHT - 1));
}

Span joinedToShell(Span leg) {
    if (leg.low < 0) {
        return Span(leg.low, -SHELL - 1);
    } else {
        return Span(SHELL, leg.high);
    }
}

void trunkLegs(Turtle up, Span heights, ref const Materials materials) {
    int height = LEG_EDGES * up.edgeCells();
    foreach (leg; LEGS) {
        Span x = Span(leg.x, leg.x + LEG_WIDTH - 1);
        Span y = Span(leg.y, leg.y + LEG_WIDTH - 1);
        paintWithin(up, heights, materials.leg, x, y, Span(0, height - 1));
        paintWithin(up, heights, materials.leg, joinedToShell(x), joinedToShell(y), Span(height - LEG_WIDTH, height - 1));
        if (heights.low <= 0) {
            up.fill(materials.leg, boxOf(x, y, Span(heights.low - SHELL - FOOT_WALK, -1)));
        }
    }
}

void trunkFootBoard(Turtle up, Material board, int foot, ref const Materials materials) {
    Span x = Span(-SHELL - BOARD_OUT, -SHELL - BOARD_OUT);
    Span y = Span(BOARD_ACROSS, BOARD_ACROSS);
    up.paint(materials.rail, boxOf(x, y, Span(foot, foot)));
    up.paint(board, boxOf(x, y, Span(foot + 1, foot + 1)));
}

int footLevel(Turtle up) {
    int feet = surfaceCell(up.openPen().relief()) + 1;
    return TURN_RISE * cast(int) floor(cast(double) feet / TURN_RISE + 0.5);
}

void walkOver(Turtle up, Material paving, Span x, Span y, int foot) {
    up.paint(paving, boxOf(x, y, Span(foot - 1, foot - 1)));
    up.paint(Material.none, boxOf(x, y, Span(foot, foot + DOOR_HEIGHT - 1)));
    up.fill(paving, boxOf(x, y, Span(foot - 1 - SHELL - FOOT_WALK, foot - 2)));
}

void trunkFoot(Turtle up, FootDress dress, int foot, ref const Materials materials) {
    Material paving = footStone(dress, materials.plaza, materials);
    Span shaft = Span(-SHELL, SHELL - 1);
    int bottom = lowerOf(0, foot) - 1;
    up.paint(paving, boxOf(shaft, shaft, Span(bottom, bottom)));
    up.fill(paving, boxOf(shaft, shaft, Span(bottom - SHELL, bottom - 1)));
    final switch (dress) {
        case FootDress.ground:
            Turtle side = up;
            foreach (_; 0 .. FOOT_SIDES) {
                layDoorstep(side, Doorstep(SHELL, shaft, foot - 1, 1, 0, DOOR_HEIGHT, FOOT_STEPS), paving);
                side = side.rollRight();
            }
            break;
        case FootDress.mast:
            Span outer = Span(-SHELL - FOOT_WALK, SHELL - 1 + FOOT_WALK);
            Span[2] sides = [Span(outer.low, -SHELL - 1), Span(SHELL, outer.high)];
            foreach (side; sides) {
                walkOver(up, paving, side, outer, foot);
                walkOver(up, paving, shaft, side, foot);
            }
            layDoorstep(up, Doorstep(SHELL, treadOfHeight(0).y, foot - 1, 1, 0, DOOR_HEIGHT, FOOT_STEPS), paving);
            break;
    }
}

void mastButtresses(Turtle up, Span heights, ref const Materials materials) {
    Span across = Span(-BUTTRESS_HALF, BUTTRESS_HALF - 1);
    foreach (step; 0 .. BUTTRESS_STEPS) {
        Span tall = Span(lowerOf(0, heights.low), (BUTTRESS_STEPS - step) * up.edgeCells() / 2 - 1);
        int out_ = SHELL + step * BUTTRESS_TREAD;
        Span beyond = Span(out_, out_ + BUTTRESS_TREAD - 1);
        paintWithin(up, heights, materials.mastStone, beyond, across, tall);
        paintWithin(up, heights, materials.mastStone, across, beyond, tall);
        paintWithin(up, heights, materials.mastStone, across, negated(beyond), tall);
    }
}

void mastRails(Turtle up, int foot, ref const Materials materials) {
    Span run = Span(SHELL + BUTTRESS_STEPS * BUTTRESS_TREAD, up.column().high);
    foreach (track; CATAPULT_TRACKS) {
        walkOver(up, materials.metal, run, Span(track, track), foot);
    }
}

void paintTrunk(Turtle up, Span heights, Weights weights, FootDress dress, ref const Materials materials) {
    int foot = footLevel(up);
    Span painted = heights;
    if (heights.low == 0) {
        painted.low = lowerOf(0, foot - 1);
    }
    trunkShell(up, painted, dress, materials);
    trunkStair(up, painted, dress, materials);
    if (heights.low == 0) {
        trunkFoot(up, dress, foot, materials);
    }
    final switch (dress) {
        case FootDress.ground:
            trunkLegs(up, painted, materials);
            break;
        case FootDress.mast:
            mastButtresses(up, painted, materials);
            break;
    }
    trunkBands(up, heights, weights, materials);
    trunkNumbers(up, heights, materials);
    trunkWeightBands(up, heights, weights, materials);
    trunkDoor(up, painted, foot);
    if (dress == FootDress.ground) {
        trunkLift(up, painted, foot, materials);
    }
    if (heights.low == 0 && dress == FootDress.mast) {
        mastRails(up, foot, materials);
        mastLauncher(up, foot, materials);
        trunkFootBoard(up, materials.airBoard, foot, materials);
    }
    trunkZones(up, painted, weights, dress);
    up.room(boxOf(Span(-SHELL, SHELL - 1), Span(-SHELL, SHELL - 1), painted), RoomTag.of(TRUNK_AREA));
}

void trunkRoute(Turtle up, int top) {
    Tread first = treadOfHeight(0);
    int foot = footLevel(up);
    up.stop(OUTSIDE_STOP, middle(first.y), foot);
    int edge = up.edgeCells();
    foreach (height; foot .. top) {
        if (floorMod(height + FIRST_TREAD, QUARTER_TREADS) == 0) {
            Tread tread = treadOfHeight(floorMod(height, TURN_RISE));
            up.forward(floorDiv(height + 1, edge)).stop(middle(tread.x), middle(tread.y), floorMod(height + 1, edge));
        }
    }
}

struct Descent {
    KindId ground;
    Weights weights;
    FootDress dress;
    const(Materials)* materials;
}

void descentStructure(const(Api)* api, Site at, const(void)* data) {
    Descent descent = *cast(const(Descent)*) data;
    Turtle site = Turtle(api, at);
    site.dropGround(descent.ground, LANDINGS);
    Turtle up = site.forward(LANDINGS).pitchUp().pitchUp();
    paintTrunk(up, Span(0, trunkTop(up) - 1), descent.weights, descent.dress, *descent.materials);
}
