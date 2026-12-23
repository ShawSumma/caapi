module plugins.escher.escher;

import core.stdc.math : fabs, floor;
import contract.api : Api, dataOf;
import contract.binding : bound, settingsOf;
import contract.content : Content, stateOf;
import contract.grounds : Risen;
import contract.material : Material;
import contract.site : Box, Down, Site, SitePart, Span, Spot, Weight;
import contract.tags : KindTag, RoomTag, kindNamed, tagNamed;
import plugins.turtle.turtle : Axis, CROSS, Flight, Found, Tread, Turtle, Way, Winding, along, backOf, boxOf, flightAt, higherOf, lowerOf, near, nearEndOf, negated, riseOf, roll, upwardFrom, verticalOf, wayOf, wound;

enum string LOOK = "escher:look";
enum KindTag ESCHER_TAG = kindNamed("escher:escher");
enum uint ROOM_AREA = tagNamed("escher:room-area");
enum uint BOX_AREA = tagNamed("escher:box-area");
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
enum int MIDDLE = 3;
enum Span DOORWAY = Span(-2, 1);
enum int CORNER = 4;
enum int STRIP = 2;
enum int WALL_DEEP = 4;
enum Span WALL_LANE = Span(2, 5);
enum Span SHAFT_LANE = Span(6, 9);
enum Span SHAFT_ACROSS = Span(-SIDE, -SIDE + 4);
enum Span WALL_FACE = Span(-SIDE - 1, -SIDE - 1);
enum int FLIGHT_FROM = 3;
enum int FLIGHT_TREADS = 6;
enum Span FLOOR_FLIGHT = Span(-9, -6);
enum Span CEILING_FLIGHT = Span(5, 8);
immutable Span[2] LAMPS = [Span(-8, -6), Span(5, 7)];
enum Span BEAM = Span(-1, 0);
enum Span KNOT = Span(-3, 2);
enum Weight WHOLE_WEIGHT = Weight(1, 1);
enum ulong ROOM_SALT = 0x524F4F4D;
enum ulong PASSAGE_SALT = 0x50415353;
enum ulong SHAFT_SALT = 0x53484654;
enum ulong BOX_SALT = 0x424F5845;
immutable int[2] SIGNS = [1, -1];

struct Materials {
    Material wall;
    Material floor;
    Material ceiling;
    Material light;
    Material plaster;
    Material walk;
    Material tube;
    Material tread;
    Material beam;
}

struct Tuning {
    int rockEdges;
    int voidEdges;
    double roomOdds;
    double passageOdds;
    double shaftOdds;
    double boxOdds;
}

struct Escher {
    Materials materials;
    Tuning tuning;
}

Escher escherOf(const(Content)* content) {
    return Escher(content.bound!Materials("escher:materials"), content.settingsOf!Tuning("escher"));
}

void resolveEscher(const(Content)* content, void* state) {
    stateOf!Escher(state) = escherOf(content);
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

double levelsAt(Turtle at) {
    return -at.openPen().height() / at.edgeCells();
}

Found rootedAt(Turtle at, ref const Root root, double levels) {
    int depth = cast(int) floor(levels + 0.5);
    if (depth < 0 || fabs(levels - depth) * at.edgeCells() > LEVEL_SLACK) {
        return Found.none;
    } else {
        Turtle up = upwardFrom(at);
        if (depth > 0 && !(up.openPen().rise() > UPRIGHT_RISE)) {
            return Found.none;
        } else if (up.forward(depth).probeHash(SitePart.vertex) == root.vertex) {
            return Found.some;
        } else {
            return Found.none;
        }
    }
}

Vertex vertexAt(Turtle at, ref const Root root) {
    double levels = levelsAt(at);
    ulong hash = at.probeHash(SitePart.vertex);
    Found rooted = rootedAt(at, root, levels);
    if (levels * at.edgeCells() < -LEVEL_SLACK) {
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

void pull(ref const Half half, Down down, Span x, Span y, int low, int high) {
    void declare(Box box) {
        half.own.zone(box, seenFrom(half.lying, down), WHOLE_WEIGHT);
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

void passage(ref const Half half, ref const Materials materials, Axis axis, int sign, Cube cube) {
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
        layer(half, materials.wall, walledX, walledY, FLOOR, CEILING);
    }
    layer(half, Material.none, x, y, FLOOR + 1, CEILING - 1);
    layer(half, materials.walk, x, y, FLOOR, FLOOR);
    layer(half, materials.walk, x, y, CEILING, CEILING);
    pull(half, Down.zHigh, x, y, MIDDLE, CEILING - 1);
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
    pull(half, Down.xLow, Span(-SIDE, -SIDE + STRIP - 1), WALL_LANE, FLOOR + 1, CEILING - 1);
    pull(half, Down.xLow, Span(-SIDE, -SIDE + WALL_DEEP - 1), SHAFT_LANE, FLOOR + 1, CEILING - 1);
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
    pull(half, Down.xLow, SHAFT_ACROSS, SHAFT_LANE, low, high);
}

void flights(ref const Half half, Material tread) {
    foreach (step; 0 .. FLIGHT_TREADS) {
        Span x = Span(FLIGHT_FROM + step, FLIGHT_FROM + step);
        int top = FLOOR + 1 + step;
        int under = CEILING - 1 - step;
        layer(half, tread, x, FLOOR_FLIGHT, higherOf(top - 1, FLOOR + 1), top);
        layer(half, tread, x, CEILING_FLIGHT, under, lowerOf(under + 1, CEILING - 1));
    }
}

void lamps(ref const Half half, Material light) {
    foreach (across; LAMPS) {
        foreach (sign; SIGNS) {
            Span wall = near(sign, SIDE, SIDE);
            layer(half, light, across, wall, MIDDLE - 1, MIDDLE);
        }
        layer(half, light, Span(SIDE, SIDE), across, MIDDLE - 1, MIDDLE);
    }
    layer(half, light, WALL_FACE, LAMPS[0], MIDDLE - 1, MIDDLE);
}

void paintHall(ref const Half half, ref const Root root, ref const Vertex vertex) {
    const(Materials)* materials = &root.escher.materials;
    Material shell = materials.wall;
    if (vertex.cube == Cube.box) {
        shell = materials.plaster;
    }
    Found pit = Found.none;
    if (vertex.rooted == Found.some && levelsAt(half.up) < BAND_SHARE) {
        pit = Found.some;
    }
    Span outer = Span(-SIDE - 1, SIDE);
    Span inner = Span(-SIDE, SIDE - 1);
    layer(half, shell, outer, outer, FLOOR, CEILING);
    layer(half, Material.none, inner, inner, FLOOR + 1, CEILING - 1);
    layer(half, materials.floor, inner, inner, FLOOR, FLOOR);
    layer(half, materials.ceiling, inner, inner, CEILING, CEILING);
    lamps(half, materials.light);
    if (pit == Found.none) {
        pull(half, Down.zHigh, inner, inner, MIDDLE, CEILING - 1);
        flights(half, materials.tread);
    }
    foreach (axis; CROSS) {
        foreach (sign; SIGNS) {
            if (isPassage(sideOf(half, axis, sign), root)) {
                passage(half, *materials, axis, sign, vertex.cube);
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
        return RoomTag.of(ROOM_AREA);
    } else if (cube == Cube.box) {
        return RoomTag.of(BOX_AREA);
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
    if (risen.tag != ESCHER_TAG) {
        return RoomTag.init;
    } else {
        Root root = given;
        if (risen.hasRisen) {
            root = Root(Turtle(edge.api, risen.foot).probeHash(SitePart.vertex), given.escher);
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
    if (risen.tag == ESCHER_TAG) {
        Turtle start = Turtle(api, site);
        Root root = dataOf!Root(data);
        if (risen.hasRisen) {
            root = Root(Turtle(api, risen.foot).probeHash(SitePart.vertex), root.escher);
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
