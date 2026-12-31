module plugins.worlds.finds;

import core.stdc.math : cos, fabs, floor, sin, sqrt;
import common.material : Material;
import common.worldgen.site : Box, SitePart, Span, Spot;
import common.worldgen.tags : RoomTag;
import caves = plugins.caves.graph;
import plugins.caves.tables : Mouth;
import plugins.turtle.turtle : Flight, Found, PI, Tread, Turtle, Winding, boxOf, centered, eachPartRun, flightAt, floorDiv, higherOf, lowerOf, oneCell = at, roll, surfaceCell, upright, wound;
import plugins.turtle.vectors : Vec, dot;
import plugins.worlds.tags : BUNKER_AREA, GEODE_AREA, LAB_AREA;

enum ulong FIND_SALT = 0x4649_4E44;
enum ulong DEPTH_SALT = 0x4445_5054;
enum ulong TURN_SALT = 0x4649_5455;
enum double LEAST_COVER = 1.0;
enum double COVER_CHOICES = 0.5;
enum double HIGHEST = 1.5;
enum double ROCK_MARGIN = 0.5;
enum double WALL = 1;
enum double GEODE_RADIUS = 4.5;
enum double GEODE_HOLLOW = 3.5;
enum uint WINGS = 4;
enum double HALL_RADIUS = 5;
enum double HALL_SPRING = 4;
enum double HALL_DOME = 3;
enum int HALL_LAMP = 7;
enum double WING_LENGTH = 10;
enum double WING_HALF = 3;
enum double WING_SPRING = 2;
enum int WING_LAMP = 5;
enum double WING_MIDDLE = 7.5;
enum double DOOR_HALF = 1;
enum double DOOR_HIGH = 3;
enum double BESIDE_WALL = 2;
enum double FURNISHED_FROM = 6;
enum double BUNK_POST = 7;
enum double LAST_ROW = 9;
enum double TANK_HIGH = 3;
enum double CONSOLE_HALF = 1;
enum double SHAFT_HIGH = 13;
enum int SHAFT_WIDE = 1;
enum double CONSOLE_ASIDE = 3;
enum double HALL_LAMP_ASIDE = 2;
enum double HEAP_FROM = 6.5;
enum uint ALCOVES = 3;
enum double RING_INNER = 3;
enum double RING_GLASS = 4;
enum double RING_OUTER = 7;
enum double RING_HIGH = 5;
enum double CHAMBER_HIGH = 7;
enum double ALCOVE_AWAY = 7.2;
enum double ALCOVE_RADIUS = 2.8;
enum double ALCOVE_HIGH = 4;
enum double BENCH_FROM = 8.4;
enum double RING_LAMP_AWAY = 5.5;
enum double LAMP_REACH = 0.8;
enum double SHARD_RADIUS = 1.8;
enum double SHARD_HIGH = 5.5;
enum int ACROSS = 24;
enum int MIDDLE = ACROSS / 2;

struct FindsMaterials {
    Material wall;
    Material floor;
    Material lamp;
    Material sieve;
    Material pamphlet;
    Material labWall;
    Material pane;
    Material lab;
    Material catalog;
    Material crystal;
    Material spool;
    Material madeGround;
    Material ladder;
    Material chest;
    Material bunk;
    Material crate;
    Material water;
    Material press;
    double bunkerOdds = 0.04;
    double labOdds = 0.02;
    double geodeOdds = 0.04;
}

enum Find : ubyte {
    none,
    bunker,
    lab,
    geode,
}

enum Wing : ubyte {
    fallen,
    bunks,
    stores,
    plant,
}

enum Alcove : ubyte {
    benches,
    library,
    stores,
}

enum Part : ubyte {
    outside,
    room,
    wall,
    labWall,
    floor,
    lamp,
    sieve,
    pamphlet,
    pane,
    lab,
    catalog,
    crystal,
    spool,
    madeGround,
    ladder,
    chest,
    bunk,
    crate,
    water,
    press,
}

struct Plan {
    Find find;
    uint first;
    uint step;
    double turn = 0;
}

struct Along {
    double out_ = 0;
    double aside = 0;
}

struct Extent {
    int below;
    int above;
}

Extent extentOf(Find find) {
    final switch (find) {
        case Find.none:
            return Extent(0, 0);
        case Find.bunker:
            return Extent(1, cast(int) SHAFT_HIGH - 1);
        case Find.lab:
            return Extent(1, cast(int) CHAMBER_HIGH);
        case Find.geode:
            return Extent(0, cast(int)(2 * GEODE_RADIUS) - 1);
    }
}

Find findOf(ulong hash, ref const FindsMaterials materials) {
    double chance = roll(hash, FIND_SALT);
    if (chance < materials.bunkerOdds) {
        return Find.bunker;
    } else if (chance < materials.bunkerOdds + materials.labOdds) {
        return Find.lab;
    } else if (chance < materials.bunkerOdds + materials.labOdds + materials.geodeOdds) {
        return Find.geode;
    } else {
        return Find.none;
    }
}

Plan planOf(Find find, ulong hash) {
    double turned = roll(hash, TURN_SALT);
    uint choice = cast(uint)(turned * 2 * WINGS);
    Plan plan = Plan(find, choice % WINGS, 1, 2 * PI * turned);
    if (choice >= WINGS) {
        plan.step = WINGS - 1;
    }
    return plan;
}

double awayOf(Vec at) {
    return sqrt(at.x * at.x + at.y * at.y);
}

Along alongAngle(Vec at, double angle) {
    return Along(at.x * cos(angle) + at.y * sin(angle), at.y * cos(angle) - at.x * sin(angle));
}

Along alongWing(Vec at, uint wing) {
    Along[WINGS] ways = [Along(at.x, at.y), Along(at.y, -at.x), Along(-at.x, -at.y), Along(-at.y, at.x)];
    return ways[wing];
}

bool isUnderDome(Vec at, double radius, double spring, double dome) {
    double away = awayOf(at) / radius;
    return away < 1 && at.z < spring + dome * sqrt(1 - away * away);
}

bool isInWing(Along along, double height, double grown) {
    double half = WING_HALF + grown;
    return along.out_ > 0 && along.out_ < WING_LENGTH + grown && fabs(along.aside) < half && height < WING_SPRING + sqrt(half * half - along.aside * along.aside);
}

bool isInHall(Vec at, double grown) {
    return isUnderDome(at, HALL_RADIUS + grown, HALL_SPRING, HALL_DOME + grown);
}

uint wingAt(Vec at) {
    uint wing = 0;
    while (alongWing(at, wing).out_ < fabs(alongWing(at, wing).aside)) {
        wing += 1;
    }
    return wing;
}

bool isRow(double at, double from) {
    return at > from && at < from + 1;
}

Part fallenPart(Along along, double height) {
    if (along.out_ > LAST_ROW || (along.aside < 0 && height < (along.out_ - HEAP_FROM) * -along.aside / 2)) {
        return Part.madeGround;
    } else {
        return Part.room;
    }
}

Part bunksPart(Along along, double height) {
    if (fabs(along.aside) < BESIDE_WALL || along.out_ < FURNISHED_FROM || height > TANK_HIGH) {
        return Part.room;
    } else if (isRow(along.out_, BUNK_POST)) {
        return Part.floor;
    } else if (height < 1 || height > TANK_HIGH - 1) {
        return Part.bunk;
    } else {
        return Part.room;
    }
}

Part storesPart(Along along, double height) {
    if (along.out_ > LAST_ROW && isRow(along.aside, 0) && height < 1) {
        return Part.chest;
    } else if (fabs(along.aside) < BESIDE_WALL || along.out_ < FURNISHED_FROM) {
        return Part.room;
    } else if (along.aside > 0 && height < 1) {
        return Part.sieve;
    } else if (along.aside < 0 && height < along.out_ - FURNISHED_FROM + 1 && height < TANK_HIGH) {
        return Part.crate;
    } else {
        return Part.room;
    }
}

Part plantPart(Along along, double height) {
    if (along.out_ < FURNISHED_FROM || height > TANK_HIGH) {
        return Part.room;
    } else if (along.aside > BESIDE_WALL) {
        return Part.water;
    } else if (along.aside > BESIDE_WALL - 1) {
        return Part.pane;
    } else if (along.aside < -BESIDE_WALL && isRow(height, 1) && !isRow(along.out_, BUNK_POST)) {
        return Part.lamp;
    } else if (along.aside < -BESIDE_WALL) {
        return Part.floor;
    } else {
        return Part.room;
    }
}

Part wingPart(Wing wing, Along along, double height) {
    if (isRow(along.out_, HALL_RADIUS) && !(fabs(along.aside) < DOOR_HALF && height < DOOR_HIGH)) {
        return Part.floor;
    } else {
        final switch (wing) {
            case Wing.fallen:
                return fallenPart(along, height);
            case Wing.bunks:
                return bunksPart(along, height);
            case Wing.stores:
                return storesPart(along, height);
            case Wing.plant:
                return plantPart(along, height);
        }
    }
}

bool isOnConsole(Vec at) {
    return fabs(at.x) < CONSOLE_HALF && fabs(at.y) < CONSOLE_HALF;
}

bool isInShaft(Vec at, double grown) {
    return fabs(at.x) < SHAFT_WIDE + grown && fabs(at.y) < SHAFT_WIDE + grown;
}

bool isHallLamp(Vec at) {
    return isRow(at.z, HALL_LAMP - 1) && isRow(fabs(at.x), HALL_LAMP_ASIDE) && isRow(fabs(at.y), HALL_LAMP_ASIDE);
}

Part bunkerPart(ref const Plan plan, Vec at) {
    uint side = wingAt(at);
    Along along = alongWing(at, side);
    Wing wing = cast(Wing)((plan.first + side * plan.step) % WINGS);
    bool inHall = isInHall(at, 0);
    bool inWing = isInWing(along, at.z, 0);
    bool covered = isInHall(at, WALL) || isInWing(along, at.z, WALL);
    if (at.z < 0 && covered) {
        if (inHall || inWing) {
            return Part.floor;
        } else {
            return Part.wall;
        }
    } else if (isRow(at.x, 0) && isRow(at.y, 0)) {
        return Part.ladder;
    } else if (inHall && isOnConsole(Vec(at.x + CONSOLE_ASIDE, at.y + CONSOLE_ASIDE, at.z)) && at.z < 1) {
        return Part.spool;
    } else if (inHall && isOnConsole(Vec(at.x + CONSOLE_ASIDE, at.y + CONSOLE_ASIDE, at.z)) && at.z < 2) {
        return Part.pamphlet;
    } else if (inHall || isInShaft(at, 0)) {
        return Part.room;
    } else if (inWing) {
        return wingPart(wing, along, at.z);
    } else if (isHallLamp(at)) {
        return Part.lamp;
    } else if (isRow(at.z, WING_LAMP) && fabs(along.aside) < DOOR_HALF && isRow(along.out_, WING_MIDDLE - 0.5)) {
        return Part.lamp;
    } else if (covered || isInShaft(at, WALL)) {
        return Part.wall;
    } else {
        return Part.outside;
    }
}

double alcoveAngle(ref const Plan plan, double alcove) {
    return plan.turn + 2 * PI * alcove / ALCOVES;
}

bool isInAlcove(Along along, double height, double grown) {
    double out_ = along.out_ - ALCOVE_AWAY;
    double reach = ALCOVE_RADIUS + grown;
    return out_ * out_ + along.aside * along.aside < reach * reach && height < ALCOVE_HIGH + grown;
}

bool isLampAt(Along along, double out_) {
    double away = along.out_ - out_;
    return away * away + along.aside * along.aside < LAMP_REACH * LAMP_REACH;
}

Part alcovePart(Alcove alcove, Along along, double height) {
    if (along.out_ < BENCH_FROM || height > 2) {
        return Part.room;
    } else {
        final switch (alcove) {
            case Alcove.benches:
                if (height < 1) {
                    return Part.lab;
                } else {
                    return Part.room;
                }
            case Alcove.library:
                if (height > 1 && along.aside > 0) {
                    return Part.pamphlet;
                } else if (height > 1) {
                    return Part.room;
                } else if (along.aside > 0) {
                    return Part.catalog;
                } else {
                    return Part.press;
                }
            case Alcove.stores:
                if (fabs(along.aside) < DOOR_HALF && height < 1) {
                    return Part.chest;
                } else if (fabs(along.aside) < DOOR_HALF) {
                    return Part.room;
                } else {
                    return Part.crate;
                }
        }
    }
}

Part ringPart(ref const Plan plan, Vec at, double away) {
    Along door = alongAngle(at, alcoveAngle(plan, 0.5));
    if (away < SHARD_RADIUS * (1 - at.z / SHARD_HIGH)) {
        return Part.crystal;
    } else if (away >= RING_INNER && away < RING_GLASS && !(door.out_ > 0 && fabs(door.aside) < DOOR_HALF && at.z < DOOR_HIGH)) {
        return Part.pane;
    } else {
        return Part.room;
    }
}

bool isInRing(Vec at, double away, double grown) {
    return (away < RING_OUTER + grown && at.z < RING_HIGH + grown) || (away < RING_GLASS + grown && at.z < CHAMBER_HIGH + grown);
}

Part labPart(ref const Plan plan, Vec at) {
    double away = awayOf(at);
    bool covered = isInRing(at, away, WALL);
    bool lit = isRow(at.z, CHAMBER_HIGH) && isOnConsole(at);
    Part found = Part.outside;
    foreach (index; 0 .. ALCOVES) {
        Along along = alongAngle(at, alcoveAngle(plan, index));
        Along between = alongAngle(at, alcoveAngle(plan, index + 0.5));
        covered = covered || isInAlcove(along, at.z, WALL);
        lit = lit || (isRow(at.z, RING_HIGH) && isLampAt(between, RING_LAMP_AWAY)) || (isRow(at.z, ALCOVE_HIGH) && away > RING_OUTER && isLampAt(along, ALCOVE_AWAY + LAMP_REACH));
        if (isInAlcove(along, at.z, 0)) {
            found = alcovePart(cast(Alcove) index, along, at.z);
        }
    }
    if (!covered) {
        return Part.outside;
    } else if (at.z < 0) {
        return Part.labWall;
    } else if (isInRing(at, away, 0)) {
        return ringPart(plan, at, away);
    } else if (found != Part.outside) {
        return found;
    } else if (lit) {
        return Part.lamp;
    } else {
        return Part.labWall;
    }
}

Part geodePart(Vec at) {
    double height = at.z - GEODE_RADIUS;
    double away = sqrt(at.x * at.x + at.y * at.y + height * height);
    if (away < GEODE_HOLLOW) {
        return Part.room;
    } else if (away < GEODE_RADIUS) {
        return Part.crystal;
    } else {
        return Part.outside;
    }
}

Part partAt(ref const Plan plan, Vec at) {
    final switch (plan.find) {
        case Find.none:
            return Part.outside;
        case Find.bunker:
            return bunkerPart(plan, at);
        case Find.lab:
            return labPart(plan, at);
        case Find.geode:
            return geodePart(at);
    }
}

Material materialOf(Part part, ref const FindsMaterials materials) {
    final switch (part) {
        case Part.outside:
        case Part.room:
            return Material.none;
        case Part.wall:
            return materials.wall;
        case Part.labWall:
            return materials.labWall;
        case Part.floor:
            return materials.floor;
        case Part.lamp:
            return materials.lamp;
        case Part.sieve:
            return materials.sieve;
        case Part.pamphlet:
            return materials.pamphlet;
        case Part.pane:
            return materials.pane;
        case Part.lab:
            return materials.lab;
        case Part.catalog:
            return materials.catalog;
        case Part.crystal:
            return materials.crystal;
        case Part.spool:
            return materials.spool;
        case Part.madeGround:
            return materials.madeGround;
        case Part.ladder:
            return materials.ladder;
        case Part.chest:
            return materials.chest;
        case Part.bunk:
            return materials.bunk;
        case Part.crate:
            return materials.crate;
        case Part.water:
            return materials.water;
        case Part.press:
            return materials.press;
    }
}

bool isShell(Part part) {
    return part == Part.outside || part == Part.wall || part == Part.labWall || part == Part.floor || part == Part.crystal;
}

bool isHousedAt(Turtle at, int lowest, int highest) {
    return lowest > -(at.probeCrust() - ROCK_MARGIN) * at.edgeCells() && highest < 0;
}

struct Level {
    int floor;
    int level;
    Found found;
}

Level levelled(int floor, Extent extent, int cells) {
    int low = floor - extent.below;
    int high = floor + extent.above;
    int level = floorDiv(-(low + high) / 2 - 1, cells);
    int ceiling = -level * cells - 1;
    int lowest = -(level + 1) * cells;
    if (level < 0) {
        return Level(floor, level, Found.none);
    } else if (high > ceiling) {
        return Level(floor - (high - ceiling), level, Found.some);
    } else if (low < lowest) {
        return Level(floor + (lowest - low), level, Found.some);
    } else {
        return Level(floor, level, Found.some);
    }
}

struct Housed {
    Find find;
    Level placed;
}

Housed rolledUnder(Turtle at, ref const FindsMaterials materials) {
    ulong hash = at.probeHash(SitePart.vertex);
    Find find = findOf(hash, materials);
    if (find != Find.none && !at.probePort() && !at.probeRising().exists) {
        int cells = at.edgeCells();
        double cover = LEAST_COVER + COVER_CHOICES * roll(hash, DEPTH_SALT);
        double topEdges = higherOf(at.probeRelief() / cells, -HIGHEST) - cover;
        Extent extent = extentOf(find);
        return Housed(find, levelled(cast(int) floor(topEdges * cells) - lowerOf(extent.above, HALL_LAMP), extent, cells));
    } else {
        return Housed(Find.none, Level(0, 0, Found.none));
    }
}

bool isCaveVertex(Turtle vertex, ref caves.Bed bed) {
    caves.Vertex at = caves.vertexAt(vertex, vertex.openPen());
    return caves.isOpenVertex(at, bed);
}

bool isCaveFree(Turtle at, int level, ref caves.Bed bed) {
    if (bed.mouth == Mouth.none) {
        return true;
    } else {
        Turtle post = upright(at);
        return !isCaveVertex(post.forward(-level - 1), bed) && (level == 0 || !isCaveVertex(post.forward(-level), bed));
    }
}

bool isRoomed(Turtle at, ref const Housed housed, ref caves.Bed bed) {
    Extent extent = extentOf(housed.find);
    return housed.placed.found == Found.some && isHousedAt(at, housed.placed.floor - extent.below, housed.placed.floor + extent.above) && isCaveFree(at, housed.placed.level, bed);
}

Housed housedUnder(Turtle at, ref caves.Bed bed, ref const FindsMaterials materials) {
    Housed rolled = rolledUnder(at, materials);
    if (rolled.find != Find.none && isRoomed(at, rolled, bed)) {
        return rolled;
    } else {
        return Housed(Find.none, rolled.placed);
    }
}

RoomTag areaOf(Find find) {
    final switch (find) {
        case Find.none:
            return RoomTag.init;
        case Find.bunker:
            return BUNKER_AREA;
        case Find.lab:
            return LAB_AREA;
        case Find.geode:
            return GEODE_AREA;
    }
}

RoomTag findRoomOf(Turtle ground, Turtle edge, int depth, ref caves.Bed bed, ref const FindsMaterials materials) {
    Housed housed = rolledUnder(ground, materials);
    if (housed.find == Find.none || housed.placed.level != depth || !isRoomed(ground, housed, bed)) {
        return RoomTag.init;
    } else {
        Flight flight = flightAt(edge.pitchUp());
        Spot spot = flight.frame.probeSpot();
        double y = spot.y;
        if (flight.winding == Winding.mirrored) {
            y = -y;
        }
        Plan plan = planOf(housed.find, ground.probeHash(SitePart.vertex));
        Vec at = Vec(floor(spot.x) + 0.5, floor(y) + 0.5, floor(spot.z) + 0.5 - (housed.placed.floor + depth * ground.edgeCells()));
        if (isShell(partAt(plan, at))) {
            return RoomTag.init;
        } else {
            return areaOf(housed.find);
        }
    }
}

void finds(Turtle at, Turtle edge, int depth, ref caves.Bed bed, ref const FindsMaterials materials) {
    Housed housed = rolledUnder(at, materials);
    if (housed.find != Find.none && housed.placed.level == depth && isRoomed(at, housed, bed)) {
        Flight flight = flightAt(edge.pitchUp());
        Plan plan = planOf(housed.find, at.probeHash(SitePart.vertex));
        int low = housed.placed.floor + depth * at.edgeCells();
        int below = extentOf(housed.find).below;
        int layers = extentOf(housed.find).above + below + 1;
        Part laidAt(int x, int y, int z) {
            if (z < layers) {
                return partAt(plan, Vec(x - MIDDLE + 0.5, y - MIDDLE + 0.5, z - below + 0.5));
            } else {
                return Part.outside;
            }
        }
        void layPart(Part part, Box box) {
            Tread tread = wound(Tread(Span(box.low.x - MIDDLE, box.high.x - MIDDLE), Span(box.low.y - MIDDLE, box.high.y - MIDDLE)), flight.winding);
            flight.frame.paint(materialOf(part, materials), boxOf(tread.x, tread.y, Span(box.low.z - below + low, box.high.z - below + low)));
        }
        eachPartRun!(laidAt, layPart)(ACROSS, Part.outside);
    }
    if (housed.find == Find.bunker && depth <= housed.placed.level && isRoomed(at, housed, bed)) {
        int cells = at.edgeCells();
        Shaft shaft = shaftOver(edge.pitchUp(), housed.placed.level - depth);
        int low = -cells;
        if (depth == housed.placed.level) {
            low = housed.placed.floor + depth * cells + cast(int) SHAFT_HIGH;
        }
        shaft.lay(Span(low, lowerOf(surfaceCell(at.probeRelief()) + depth * cells + 1, -1)), materials.ladder);
    }
}

struct Shaft {
    Turtle line;
    Winding winding;

    void lay(Span along, Material ladder) const {
        if (along.low <= along.high) {
            Tread rung = wound(Tread(oneCell(0), oneCell(0)), winding);
            line.paint(Material.none, boxOf(centered(SHAFT_WIDE), centered(SHAFT_WIDE), along));
            line.paint(ladder, boxOf(rung.x, rung.y, along));
        }
    }
}

Shaft shaftOver(Turtle post, int edges) {
    Flight flight = flightAt(post.forward(-edges));
    return Shaft(flight.frame.forward(edges), flight.winding);
}

Spot standIn(Find find, int floorCell) {
    final switch (find) {
        case Find.none:
        case Find.bunker:
            return Spot(3.5f, 0.5f, floorCell + 1);
        case Find.lab:
            return Spot(5.5f, 0.5f, floorCell + 1);
        case Find.geode:
            return Spot(0.5f, 0.5f, floorCell + cast(float) GEODE_RADIUS);
    }
}

Spot towardIn(Find find, int floorCell) {
    final switch (find) {
        case Find.none:
        case Find.bunker:
        case Find.lab:
            return Spot(0, 0, floorCell + 1);
        case Find.geode:
            return Spot(cast(float) GEODE_RADIUS, 0.5f, floorCell + cast(float) GEODE_RADIUS);
    }
}
