module plugins.escher.escher;

import base.own : Own;
import common.look : Look, Sky;
import common.material : ByteColor, Material;
import common.worldgen.api : Api, dataOf;
import common.worldgen.grounds : Risen;
import common.worldgen.site : Box, Down, Site, SitePart, Span, Spot;
import common.worldgen.tags : KindTag, RoomTag, kindTag, roomTag;
import plugins.connector.settings : RAINBOW_BANDS;
import plugins.escher.halls : MOST_RINGS, Setting, ceilingPiece, floorPiece, rainbowUp, stoneworkOf;
import plugins.turtle.turtle : Axis, CROSS, Depth, Flight, Found, Tread, Turtle, Way, Winding, along, at, backOf, boxOf, centered, flightAt, higherOf, lowerOf, near, nearEndOf, negated, probeFootHash, riseOf, roll, upwardFrom, verticalOf, wayOf, wholeDepthOf, wound;

struct EscherGround {
}

struct EscherHall {
}

struct HangingHall {
}

enum KindTag ESCHER = kindTag!EscherGround;
enum RoomTag ROOM_AREA = roomTag!EscherHall;
enum RoomTag BOX_AREA = roomTag!HangingHall;
immutable Spot ARRIVAL = Spot(4.5, 0.5, -3);
immutable Spot ARRIVAL_TOWARD = Spot(8, 0.5, -3);
enum double UPRIGHT_RISE = 0.999;
enum double LEVEL_SLACK = 0.5;
enum double CEILING_CELLS = 1;
enum double BAND_SHARE = 0.5;
enum int SIDE = 10;
enum int FLOOR = -4;
enum int CEILING = 8;
enum int HEAD = -1;
enum int MIDDLE = 4;
enum Span DOORWAY = Span(-2, 1);
enum int CORNER = 4;
enum int STRIP = 2;
enum Span WALL_LANE = Span(2, 5);
enum Span SHAFT_LANE = Span(6, 9);
enum Span SHAFT_ACROSS = Span(-SIDE, -SIDE + 4);
enum Span WALL_FACE = Span(-SIDE - 1, -SIDE - 1);
immutable Span[2] LAMPS = [Span(-8, -6), Span(5, 7)];
enum Span BEAM = Span(-1, 0);
enum Span KNOT = Span(-3, 2);
enum ulong ROOM_SALT = 0x524F4F4D;
enum ulong PASSAGE_SALT = 0x50415353;
enum ulong SHAFT_SALT = 0x53484654;
enum ulong BOX_SALT = 0x424F5845;
immutable int[2] SIGNS = [1, -1];

struct Stonework {
    Material wall;
    Material floor;
    Material ceiling;
    Material trim;
}

struct Materials {
    Material light;
    Material walk;
    Material tube;
    Material tread;
    Material beam;
    Material water;
    Material soil;
    Material wood;
    Material leaves;
    Material chest;
    Material[RAINBOW_BANDS] bands;
    Own!Stonework stoneworks;
}

struct Tuning {
    int rockEdges = 5;
    int voidEdges = 3;
    double roomOdds = 0.8;
    double passageOdds = 0.75;
    double shaftOdds = 0.6;
    double boxOdds = 0.5;
}

struct Escher {
    Materials materials;
    Tuning tuning;
}

Look escherLook() {
    Sky sky = {glow: ByteColor.hex(0xf4ecdc), strength: 1.2f, glowsFrom: -8, glowsTo: 6};
    return sky.look();
}

struct Root {
    ulong vertex;
    const(Escher)* escher;
}

enum Cube : ubyte {
    solid,
    room,
    empty,
    box,
}

struct Vertex {
    Cube cube;
    Found rooted;
}

bool isHollow(Cube cube) {
    return cube == Cube.room || cube == Cube.box;
}

Found rootedAt(Turtle at, ref const Root root, double height) {
    Depth depth = wholeDepthOf(height, at.edgeCells(), LEVEL_SLACK);
    if (depth.found == Found.none || depth.edges < 0) {
        return Found.none;
    } else {
        Turtle up = upwardFrom(at);
        if (depth.edges > 0 && !(up.openPen().rise() > UPRIGHT_RISE)) {
            return Found.none;
        } else if (up.forward(depth.edges).probeHash(SitePart.vertex) == root.vertex) {
            return Found.some;
        } else {
            return Found.none;
        }
    }
}

Vertex vertexAt(Turtle at, ref const Root root) {
    double height = at.openPen().height();
    double levels = -height / at.edgeCells();
    ulong hash = at.probeHash(SitePart.vertex);
    Found rooted = rootedAt(at, root, height);
    if (height > LEVEL_SLACK) {
        return Vertex(Cube.solid, rooted);
    } else if (levels < root.escher.tuning.rockEdges - BAND_SHARE) {
        if (rooted == Found.some || roll(hash, ROOM_SALT) < root.escher.tuning.roomOdds) {
            return Vertex(Cube.room, rooted);
        } else {
            return Vertex(Cube.solid, rooted);
        }
    } else if (levels < root.escher.tuning.rockEdges + root.escher.tuning.voidEdges - BAND_SHARE) {
        if (rooted == Found.some || roll(hash, BOX_SALT) < root.escher.tuning.boxOdds) {
            return Vertex(Cube.box, rooted);
        } else {
            return Vertex(Cube.empty, rooted);
        }
    } else {
        return Vertex(Cube.solid, rooted);
    }
}

bool isShaft(Turtle way, ref const Root root) {
    Turtle back = backOf(way);
    if (verticalOf(way) != Axis.z || verticalOf(back) != Axis.z || way.probeSown() || back.probeSown()) {
        return false;
    } else {
        Vertex here = vertexAt(way, root);
        Vertex there = vertexAt(back, root);
        if (!isHollow(here.cube) || !isHollow(there.cube)) {
            return false;
        } else if (here.rooted == Found.some && there.rooted == Found.some) {
            return true;
        } else {
            return roll(way.probeHash(SitePart.edge), SHAFT_SALT) < root.escher.tuning.shaftOdds;
        }
    }
}

bool isPassage(Turtle way, ref const Root root) {
    Turtle onward = way.forward(1);
    Axis up = verticalOf(way);
    if (up == Axis.z || verticalOf(onward) != up || (riseOf(way, up) > 0) != (riseOf(onward, up) > 0)) {
        return false;
    } else if (!isHollow(vertexAt(way, root).cube) || !isHollow(vertexAt(onward, root).cube)) {
        return false;
    } else {
        return roll(way.probeHash(SitePart.edge), PASSAGE_SALT) < root.escher.tuning.passageOdds;
    }
}

bool isLowest(Turtle up, ref const Root root) {
    Turtle below = backOf(along(up, Way.zMinus));
    return verticalOf(below) != Axis.z || vertexAt(below, root).cube == Cube.solid;
}

Setting settingOf(Turtle up, Cube cube, ref const Root root) {
    if (cube != Cube.box) {
        return Setting.inRock;
    } else if (isLowest(up, root)) {
        return Setting.lowest;
    } else {
        return Setting.hung;
    }
}

enum Lying : ubyte {
    upper,
    lower,
}

struct Half {
    Turtle up;
    Turtle own;
    Lying lying;
    int cells;
    Winding winding;
}

Half halfOf(Turtle frame) {
    int cells = frame.edgeCells() / 2;
    if (riseOf(frame, Axis.z) < 0) {
        return Half(along(frame, Way.zMinus), frame, Lying.lower, cells);
    } else {
        return Half(frame, frame, Lying.upper, cells);
    }
}

Half alignedHalf(Half half, ref const Root root) {
    Turtle top = half.up;
    int climbed = 0;
    int most = root.escher.tuning.rockEdges + root.escher.tuning.voidEdges;
    while (climbed < most && isShaft(top, root)) {
        top = top.forward(1);
        climbed += 1;
    }
    Flight flight = flightAt(top);
    Turtle up = flight.frame.forward(-climbed);
    final switch (half.lying) {
        case Lying.upper:
            return Half(up, up, half.lying, half.cells, flight.winding);
        case Lying.lower:
            return Half(up, along(up, Way.zMinus), half.lying, half.cells, flight.winding);
    }
}

Turtle sideOf(ref const Half half, Axis axis, int sign) {
    if (axis == Axis.y && half.winding == Winding.mirrored) {
        return along(half.up, wayOf(axis, -sign));
    } else {
        return along(half.up, wayOf(axis, sign));
    }
}

void within(alias lay)(ref const Half half, Span x, Span layY, int low, int high) {
    Span y = wound(Tread(x, layY), half.winding).y;
    final switch (half.lying) {
        case Lying.upper:
            int from = higherOf(low, 0);
            int to = lowerOf(high, half.cells - 1);
            if (from <= to) {
                lay(boxOf(x, y, Span(from, to)));
            }
            break;
        case Lying.lower:
            int from = higherOf(low, -half.cells);
            int to = lowerOf(high, -1);
            if (from <= to) {
                lay(boxOf(x, negated(y), near(-1, from, to)));
            }
            break;
    }
}

void layer(ref const Half half, Material material, Span x, Span y, int low, int high) {
    void paint(Box box) {
        half.own.paint(material, box);
    }
    within!paint(half, x, y, low, high);
}

Down seenFrom(Lying lying, Down down) {
    if (lying == Lying.upper) {
        return down;
    } else if (down == Down.zHigh) {
        return Down.zLow;
    } else if (down == Down.zLow) {
        return Down.zHigh;
    } else {
        return down;
    }
}

void turnOnStair(ref const Half half, Down down, Span x, Span y, int low, int high) {
    void declare(Box box) {
        half.own.stairZone(box, seenFrom(half.lying, down));
    }
    within!declare(half, x, y, low, high);
}

void keepDown(ref const Half half, Span x, Span y, int low, int high) {
    void declare(Box box) {
        half.own.keepZone(box);
    }
    within!declare(half, x, y, low, high);
}

void beams(ref const Half half, ref const Materials materials) {
    Span whole = half.own.column();
    layer(half, Material.none, whole, whole, -half.cells, half.cells - 1);
    layer(half, materials.beam, whole, BEAM, BEAM.low, BEAM.high);
    layer(half, materials.beam, BEAM, whole, BEAM.low, BEAM.high);
    layer(half, materials.beam, BEAM, BEAM, -half.cells, half.cells - 1);
    layer(half, materials.beam, KNOT, KNOT, KNOT.low, KNOT.high);
}

void passage(ref const Half half, ref const Materials materials, Material wall, Axis axis, int sign, Cube cube) {
    Span x = DOORWAY;
    Span y = near(sign, SIDE, half.cells - 1);
    Span walledX = Span(DOORWAY.low - 1, DOORWAY.high + 1);
    Span walledY = near(sign, SIDE + 1, half.cells - 1);
    if (axis == Axis.x) {
        x = y;
        y = DOORWAY;
        Span walled = walledX;
        walledX = walledY;
        walledY = walled;
    }
    if (cube == Cube.room) {
        layer(half, wall, walledX, walledY, FLOOR, CEILING);
    }
    layer(half, Material.none, x, y, FLOOR + 1, CEILING - 1);
    layer(half, materials.walk, x, y, FLOOR, FLOOR);
    layer(half, materials.walk, x, y, CEILING, CEILING);
    keepDown(half, x, y, FLOOR + 1, CEILING - 1);
}

void window(ref const Half half, Material glass, Axis axis, int sign) {
    Span across = near(sign, SIDE, SIDE);
    if (axis == Axis.x) {
        layer(half, glass, across, DOORWAY, FLOOR + 2, CEILING - 2);
    } else {
        layer(half, glass, DOORWAY, across, FLOOR + 2, CEILING - 2);
    }
}

void wallWalk(ref const Half half, ref const Materials materials, Found pit) {
    layer(half, materials.walk, WALL_FACE, Span(WALL_LANE.low, SHAFT_LANE.high), FLOOR + 1, CEILING - 1);
    turnOnStair(half, Down.xLow, Span(-SIDE, -SIDE + STRIP - 1), WALL_LANE, FLOOR + 1, CEILING - 1);
    turnOnStair(half, Down.zLow, Span(-SIDE, -SIDE + CORNER + 1), WALL_LANE, FLOOR + 1, FLOOR + STRIP);
    if (pit == Found.none) {
        turnOnStair(half, Down.zHigh, Span(-SIDE, -SIDE + CORNER + 1), WALL_LANE, CEILING - STRIP, CEILING - 1);
    }
    foreach (step; 0 .. CORNER) {
        Span under = Span(-SIDE, -SIDE + CORNER - 1 - step);
        layer(half, materials.tread, under, WALL_LANE, FLOOR + 1 + step, FLOOR + 1 + step);
        if (pit == Found.none) {
            layer(half, materials.tread, under, WALL_LANE, CEILING - 1 - step, CEILING - 1 - step);
        }
    }
}

void shaft(ref const Half half, ref const Materials materials, Cube cube, int low, int high) {
    if (cube == Cube.box) {
        layer(half, materials.tube, Span(SHAFT_ACROSS.low - 1, SHAFT_ACROSS.high + 1), Span(SHAFT_LANE.low - 1, SHAFT_LANE.high + 1), low, high);
    }
    layer(half, Material.none, SHAFT_ACROSS, SHAFT_LANE, low, high);
    layer(half, materials.walk, WALL_FACE, SHAFT_LANE, low, high);
    keepDown(half, SHAFT_ACROSS, SHAFT_LANE, low, high);
}

void lamps(ref const Half half, Material light) {
    foreach (across; LAMPS) {
        foreach (sign; SIGNS) {
            Span wall = near(sign, SIDE, SIDE);
            layer(half, light, across, wall, MIDDLE - 1, MIDDLE);
        }
        layer(half, light, at(SIDE), across, MIDDLE - 1, MIDDLE);
    }
    layer(half, light, WALL_FACE, LAMPS[0], MIDDLE - 1, MIDDLE);
}

void paintHall(ref const Half half, ref const Root root, ref const Vertex vertex) {
    const(Materials)* materials = &root.escher.materials;
    ulong hash = half.up.probeHash(SitePart.vertex);
    const(Stonework)* stone = &stoneworkOf(hash, *materials);
    Setting setting = settingOf(half.up, vertex.cube, root);
    Found pit = Found.none;
    if (vertex.rooted == Found.some && -half.up.openPen().height() < BAND_SHARE * half.up.edgeCells()) {
        pit = Found.some;
    }
    Span outer = centered(SIDE + 1);
    Span inner = centered(SIDE);
    layer(half, stone.wall, outer, outer, FLOOR, CEILING);
    layer(half, Material.none, inner, inner, FLOOR + 1, CEILING - 1);
    layer(half, stone.floor, inner, inner, FLOOR, FLOOR);
    layer(half, stone.ceiling, inner, inner, CEILING, CEILING);
    lamps(half, materials.light);
    if (setting == Setting.inRock) {
        keepDown(half, inner, inner, FLOOR - MOST_RINGS, CEILING + MOST_RINGS);
    } else {
        keepDown(half, inner, inner, FLOOR + 1, CEILING - 1);
    }
    if (pit == Found.none) {
        ceilingPiece(half, hash, setting, *materials);
    }
    if (vertex.rooted == Found.none) {
        floorPiece(half, hash, setting, *materials);
    }
    foreach (axis; CROSS) {
        foreach (sign; SIGNS) {
            if (isPassage(sideOf(half, axis, sign), root)) {
                passage(half, *materials, stone.wall, axis, sign, vertex.cube);
            } else if (vertex.cube == Cube.box) {
                window(half, materials.tube, axis, sign);
            }
        }
    }
    wallWalk(half, *materials, pit);
    if (isShaft(half.up, root)) {
        shaft(half, *materials, vertex.cube, CEILING, half.cells - 1);
    }
    if (isShaft(along(half.up, Way.zMinus), root)) {
        shaft(half, *materials, vertex.cube, -half.cells, FLOOR);
    }
    if (setting == Setting.lowest) {
        rainbowUp(half, *materials);
    }
}

void paintHalf(Turtle frame, ref const Root root) {
    if (!frame.probeSown()) {
        Half half = halfOf(frame);
        Vertex vertex = vertexAt(frame, root);
        final switch (vertex.cube) {
            case Cube.solid:
                break;
            case Cube.empty:
                beams(half, root.escher.materials);
                break;
            case Cube.box:
                beams(half, root.escher.materials);
                Half boxed = alignedHalf(half, root);
                paintHall(boxed, root, vertex);
                break;
            case Cube.room:
                Half hall = alignedHalf(half, root);
                paintHall(hall, root, vertex);
                break;
        }
    }
}

bool isInHall(Spot at, double height) {
    return !(at.x < -SIDE) && at.x < SIDE && !(at.y < -SIDE) && at.y < SIDE && !(height < FLOOR + 1) && height < CEILING;
}

RoomTag hallRoomAt(Cube cube) {
    if (cube == Cube.room) {
        return ROOM_AREA;
    } else if (cube == Cube.box) {
        return BOX_AREA;
    } else {
        return RoomTag.init;
    }
}

double risenHeight(Turtle frame, double along) {
    if (riseOf(frame, Axis.z) < 0) {
        return -along;
    } else {
        return along;
    }
}

RoomTag roomAt(Turtle edge, ref const Risen risen, Root given) {
    if (risen.tag != ESCHER) {
        return RoomTag.init;
    } else {
        Root root = given;
        if (risen.hasRisen) {
            root = Root(probeFootHash(edge.api, risen), given.escher);
        }
        Turtle frame = nearEndOf(edge);
        Spot at = frame.probeSpot();
        if (verticalOf(frame) != Axis.z || frame.probeSown() || !isInHall(at, risenHeight(frame, at.z))) {
            return RoomTag.init;
        } else {
            return hallRoomAt(vertexAt(frame, root).cube);
        }
    }
}

void edge(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    if (risen.tag == ESCHER) {
        Turtle start = Turtle(api, site);
        Root root = dataOf!Root(data);
        if (risen.hasRisen) {
            root = Root(probeFootHash(api, *risen), root.escher);
        }
        if (verticalOf(start) == Axis.z) {
            paintHalf(start, root);
        }
        Turtle back = backOf(start);
        if (verticalOf(back) == Axis.z) {
            paintHalf(back, root);
        }
    }
}
