module plugins.escher.escher;

import core.stdc.math : fabs, floor;
import contract.api : Api, dataOf;
import contract.binding : bound, settingsOf;
import contract.content : Content, stateOf;
import contract.grounds : Risen;
import contract.material : Material;
import contract.site : Site, SitePart, Span, Spot;
import contract.tags : KindTag, RoomTag, tagNamed;
import plugins.turtle.turtle : Axis, CROSS, Flight, Found, Tread, Turtle, along, backOf, boxOf, flightAt, floorMod, higherOf, lowerOf, mixed, near, nearEndOf, riseOf, roll, treadAround, upwardFrom, verticalOf, wound;

enum uint ESCHER_TAG = tagNamed("escher:escher");
enum uint ROOM_AREA = tagNamed("escher:room-area");
enum uint BOX_AREA = tagNamed("escher:box-area");
immutable Spot ARRIVAL = Spot(4.5, 0.5, -3);
immutable Spot ARRIVAL_TOWARD = Spot(8, 0.5, -3);
enum double UPRIGHT_RISE = 0.999;
enum double LEVEL_SLACK = 0.5;
enum double CEILING_CELLS = 1;
enum double BAND_SHARE = 0.5;
enum int FLOOR = -4;
enum int CEILING = 3;
enum int HEAD = -1;
enum Span DOORWAY = Span(-2, 1);
enum Span SHAFT = Span(-4, 3);
enum Span NEWEL = Span(-1, 0);
enum int STAIR_WIDTH = 3;
enum int STAIR_TREADS = 8;
enum ulong ROOM_SALT = 0x524F4F4D;
enum ulong SIZE_SALT = 0x53495A45;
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
}

struct Tuning {
    int rockEdges;
    int voidEdges;
    double roomOdds;
    double passageOdds;
    double shaftOdds;
    double boxOdds;
    int leastHalf;
    int mostHalf;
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
    if (verticalOf(way) != Axis.z || verticalOf(back) != Axis.z) {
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

struct Half {
    Turtle frame;
    int up;
    Span own;
    int cells;
}

Half halfOf(Turtle frame) {
    int cells = frame.edgeCells() / 2;
    if (riseOf(frame, Axis.z) < 0) {
        return Half(frame, -1, Span(-cells, -1), cells);
    } else {
        return Half(frame, 1, Span(0, cells - 1), cells);
    }
}

void layer(ref const Half half, Material material, Span x, Span y, int low, int high) {
    int from = higherOf(low, half.own.low);
    int to = lowerOf(high, half.own.high);
    if (from <= to) {
        half.frame.paint(material, boxOf(x, y, near(half.up, from, to)));
    }
}

void carve(ref const Half half) {
    Span whole = half.frame.column();
    layer(half, Material.none, whole, whole, half.own.low, half.own.high);
}

void passage(ref const Half half, ref const Escher escher, Axis axis, int sign, int side, Cube cube) {
    Span reach = near(sign, side, half.cells - 1);
    Span x = DOORWAY;
    Span y = reach;
    Span walled = Span(DOORWAY.low - 1, DOORWAY.high + 1);
    Span wx = walled;
    Span wy = near(sign, side + 1, half.cells - 1);
    if (axis == Axis.x) {
        x = reach;
        y = DOORWAY;
        wx = wy;
        wy = walled;
    }
    if (cube == Cube.room) {
        layer(half, escher.materials.wall, wx, wy, FLOOR, HEAD + 1);
    }
    layer(half, Material.none, x, y, FLOOR + 1, HEAD);
    layer(half, escher.materials.walk, x, y, FLOOR, FLOOR);
}

void tube(ref const Half half, ref const Escher escher, int low, int high) {
    Span wall = Span(SHAFT.low - 1, SHAFT.high + 1);
    layer(half, escher.materials.tube, wall, wall, low, high);
}

void spiral(Turtle foot, Span own, int edge, Material walk) {
    Flight flight = flightAt(foot);
    Turtle frame = flight.frame;
    frame.heights = own;
    int top = edge + FLOOR;
    frame.paint(walk, boxOf(NEWEL, NEWEL, Span(FLOOR + 1, top)));
    foreach (z; FLOOR + 1 .. top + 1) {
        Tread tread = wound(treadAround(NEWEL.high + 1, STAIR_WIDTH, 1, floorMod(z, STAIR_TREADS)), flight.winding);
        frame.paint(walk, boxOf(tread.x, tread.y, Span(z, z)));
    }
}

int sideOf(ulong vertex, ref const Tuning tuning) {
    return tuning.leastHalf + cast(int)(mixed(vertex, SIZE_SALT) % cast(ulong)(tuning.mostHalf - tuning.leastHalf + 1));
}

void paintRoom(ref const Half half, ref const Root root, Material wall, Cube cube) {
    const(Escher)* escher = root.escher;
    const(Materials)* materials = &escher.materials;
    int side = sideOf(half.frame.probeHash(SitePart.vertex), escher.tuning);
    Span outer = Span(-side - 1, side);
    Span inner = Span(-side, side - 1);
    layer(half, wall, outer, outer, FLOOR, CEILING);
    layer(half, Material.none, inner, inner, FLOOR + 1, CEILING - 1);
    layer(half, materials.floor, inner, inner, FLOOR, FLOOR);
    layer(half, materials.ceiling, inner, inner, CEILING, CEILING);
    int quarter = (side + SHAFT.high + 1) / 2;
    Span[2] lamps = [Span(quarter - 1, quarter), Span(-quarter - 1, -quarter)];
    foreach (x; lamps) {
        foreach (y; lamps) {
            layer(half, materials.light, x, y, CEILING, CEILING);
        }
    }
    Turtle upward = half.frame;
    Turtle downward = along(half.frame, Axis.z, -1);
    if (half.up < 0) {
        upward = downward;
        downward = half.frame;
    }
    int edge = 2 * half.cells;
    if (isShaft(upward, root)) {
        if (cube == Cube.box) {
            tube(half, *escher, CEILING + 1, half.cells - 1);
        }
        layer(half, Material.none, SHAFT, SHAFT, CEILING, half.cells - 1);
        spiral(upward, half.own, edge, materials.walk);
    }
    if (isShaft(downward, root)) {
        if (cube == Cube.box) {
            tube(half, *escher, -half.cells, FLOOR - 1);
        }
        layer(half, Material.none, SHAFT, SHAFT, -half.cells, FLOOR);
        spiral(backOf(downward), Span(half.own.low + edge, half.own.high + edge), edge, materials.walk);
    }
    foreach (axis; CROSS) {
        foreach (sign; SIGNS) {
            if (isPassage(along(half.frame, axis, sign), root)) {
                passage(half, *escher, axis, sign, side, cube);
            }
        }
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
                carve(half);
                break;
            case Cube.room:
                paintRoom(half, root, root.escher.materials.wall, vertex.cube);
                break;
            case Cube.box:
                carve(half);
                paintRoom(half, root, root.escher.materials.plaster, vertex.cube);
                break;
        }
    }
}

RoomTag roomAt(Turtle edge, ref const Risen risen, Root given) {
    if (risen.tag != KindTag.of(ESCHER_TAG)) {
        return RoomTag.init;
    } else {
        Root root = given;
        if (risen.hasRisen) {
            root = Root(Turtle(edge.api, risen.foot).probeHash(SitePart.vertex), given.escher);
        }
        Turtle frame = nearEndOf(edge);
        if (verticalOf(frame) != Axis.z || frame.probeSown()) {
            return RoomTag.init;
        } else {
            Cube cube = vertexAt(frame, root).cube;
            Spot at = frame.probeSpot();
            int side = sideOf(frame.probeHash(SitePart.vertex), root.escher.tuning);
            double height = at.z * halfOf(frame).up;
            bool inside = !(at.x < -side) && at.x < side && !(at.y < -side) && at.y < side && !(height < FLOOR + 1) && height < CEILING;
            if (inside && cube == Cube.room) {
                return RoomTag.of(ROOM_AREA);
            } else if (inside && cube == Cube.box) {
                return RoomTag.of(BOX_AREA);
            } else {
                return RoomTag.init;
            }
        }
    }
}

void edge(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    if (risen.tag == KindTag.of(ESCHER_TAG)) {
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
