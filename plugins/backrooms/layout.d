module plugins.backrooms.layout;

import core.stdc.math : floor;
import base.maybe : MaybeIndex;
import base.own : Own;
import common.worldgen.api : Api, dataOf;
import common.worldgen.grounds : Risen;
import common.worldgen.site : Site, SitePart, Span, Spot;
import common.worldgen.tags : RoomTag;
import plugins.backrooms.levels : Biome, Bounds, FIELD_COUNT, Field, HallLayout, Level, Opening, PlanRow, Rare, Rarity, Tuning;
import plugins.backrooms.rooms : Axis, Backrooms, Canvas, Doors, Floor, Frame, FrameMark, Halls, Laid, MAZE_CELLS, MaybeLayer, Owns, Plan, Quarter, QuarterKind, ROOF, SEPARATION, Stair, WallForm, WellDoor, frameOf, origin, paintFloor, stairs;
import plugins.backrooms.streets : Streets, probeStreet;
import plugins.carve.carve : Cell3, Choice, Slab, emit;
import plugins.carve.geometry : Folded, Point, QUARTER, Space, columnPlaceOf, columnPointOf, foldedOf, fromLower, lowerColumn, spaceOf;
import plugins.connector.settings : Routing;
import plugins.turtle.turtle : FACE_CORNERS, SIDES, Side, Turtle, cornersOf, higherOf, lowerOf, mixed, ownerAround, roll, upright;
import plugins.turtle.vectors : Vec;

enum int DOOR_LOW = 3;
enum int DOOR_HIGH = 8;
enum ulong SLOT_SALT = 0x2F4A7C15;
enum ulong SECOND_SALT = 0x4F1BBCDD;
enum ulong OFFSET_SALT = 0x6B43A9B5;
enum ulong MISSING_SALT = 0x1F83D9AB;
enum ulong DOOR_SALT = 0x5BE0CD19;
enum ulong STAIR_SALT = 0x6A09E667;
enum ulong STAIR_ODDS_SALT = 0x510E527F;
enum ulong PICK_SALT = 0x3C6EF372;
enum ulong RARE_SALT = 0x4A7C15F3;
enum ulong RARE_STRIDE = 16;
enum uint PIT_ASIDE = 3;
enum uint PIT_LAYER = 2;
immutable Side[2] OUTER_SIDES = [Side.xLow, Side.yLow];
enum uint RING_FACES = FACE_CORNERS + 1;
enum uint BALL_FACES = RING_FACES * RING_FACES;
enum uint FIELD_STEPS = 1000;
immutable ulong[FIELD_COUNT] FIELD_SALTS = [0x9E3779B9, 0x85EBCA6B, 0xC2B2AE35, 0x27D4EB2F];
immutable Reach[FIELD_COUNT] FIELD_REACH = [Reach.ring, Reach.ball, Reach.ball, Reach.ring];

enum Reach : ubyte {
    ring,
    ball,
}

enum ulong HALL_SALT = 0x7F4A7C15;
enum ulong SOLID_SALT = 0x1B873593;
enum ulong PLAN_SALT = 0x5BD1E995;
enum ulong FORM_SALT = 0x243F6A88;
enum uint WEDGE_SLABS = 3;
enum int WEDGE_DEPTH = 2 * QUARTER;
immutable Span[WEDGE_SLABS] WEDGE_X = [Span(0, QUARTER - 1), Span(0, QUARTER - 1), Span(-QUARTER, -1)];
immutable Span[WEDGE_SLABS] WEDGE_Y = [Span(0, QUARTER - 1), Span(-QUARTER, -1), Span(0, QUARTER - 1)];
enum Span WEDGE_Z = Span(0, WEDGE_DEPTH - 1);
immutable Spot DOOR = Spot(14, 4.5, 0);
immutable Spot ARRIVAL = Spot(10, 4.5, 0);
immutable Spot ARRIVAL_TOWARD = Spot(0, 0, 0);

Spot onFloor(Spot at, ref const Backrooms tables) {
    return Spot(at.x, at.y, at.z + tables.rooms.groundLevel);
}

struct WedgePlace {
    short x;
    short y;
    short z;
    ushort turned;
}

enum uint WEDGE_CELLS = QUARTER * QUARTER * WEDGE_DEPTH;

struct WedgePlaces {
    WedgePlace[WEDGE_CELLS][WEDGE_SLABS] slabs;

    void fill(ref const Space space) {
        foreach (slab; 0 .. WEDGE_SLABS) {
            foreach (z; WEDGE_Z.low .. WEDGE_Z.high + 1) {
                foreach (y; WEDGE_Y[slab].low .. WEDGE_Y[slab].high + 1) {
                    foreach (x; WEDGE_X[slab].low .. WEDGE_X[slab].high + 1) {
                        slabs[slab][wedgeIndex(slab, x, y, z)] = wedgePlaceOf(space, x, y, z);
                    }
                }
            }
        }
    }
}

size_t wedgeIndex(uint slab, int x, int y, int z) {
    return ((z - WEDGE_Z.low) * QUARTER + y - WEDGE_Y[slab].low) * QUARTER + x - WEDGE_X[slab].low;
}

enum Shaft : ubyte {
    none,
    open,
    dropping,
}

enum Passage : ubyte {
    open,
    closed,
}

struct ForcedStair {
    ulong vertex;
    ulong face;
    MaybeLayer upper;
}

struct Root {
    ulong vertex;
    ulong pit;
    Shaft shaft;
    Routing routing;
    ForcedStair forced;
    const(Backrooms)* tables;
}

struct Line {
    ulong hash;
    ulong beyond;
}

void stackFloors(ref Backrooms tables) {
    int base = tables.rooms.groundLevel - 1;
    tables.floors = Own!Floor.init;
    foreach (index, ref level; tables.rooms.levels.slice()) {
        if (index > 0) {
            base = base - level.room - SEPARATION - 2;
        }
        tables.floors.add(Floor(cast(uint) index, base, &level));
    }
}

double reachAbove(ref const Backrooms tables) {
    const(Floor)* top = &tables.floors.slice()[0];
    return top.base + top.level().room + ROOF + 2;
}

double reachBelow(ref const Backrooms tables) {
    return SEPARATION - tables.floors.slice()[$ - 1].base;
}

RoomTag levelRoomAt(Spot at, ref const Backrooms tables) {
    const(Floor)[] floors = tables.floors.slice();
    uint index = 0;
    while (index < floors.length && at.z < floors[index].base) {
        index += 1;
    }
    if (index == floors.length || !(at.z < reachAbove(tables))) {
        return RoomTag.init;
    } else {
        return floors[index].level().area;
    }
}

RoomTag roomOf(const(Api)* api, Site corner, const(Risen)* risen, Spot at, const(void)* state, void* memo) {
    return levelRoomAt(at, dataOf!Backrooms(state));
}

bool probeHall(Turtle turtle, ref const Root root, ref const Level level, size_t index) {
    if (level.halls == HallLayout.none) {
        return false;
    } else if (level.halls == HallLayout.streets) {
        return probeStreet(turtle, Streets(root.vertex, &root.tables.tuning));
    } else {
        ulong start = turtle.probeHash(SitePart.vertex);
        bool rooted = start == root.vertex;
        if (!rooted) {
            ulong end = turtle.forward(1).probeHash(SitePart.vertex);
            rooted = end == root.vertex;
        }
        if (!rooted) {
            double rolled = roll(turtle.probeHash(SitePart.edge), HALL_SALT + index);
            rooted = rolled >= root.tables.tuning.gridDropped;
        }
        return rooted;
    }
}

bool isSolid(ulong face, ref const Level level, size_t index) {
    return roll(face, SOLID_SALT + index) < level.solid;
}

Doors lineDoors(ulong hash, size_t index, ref const Level level, Passage passage, ref const Tuning tuning) {
    if (level.isMaze()) {
        int first = cast(int)(mixed(hash, SLOT_SALT + index) % MAZE_CELLS);
        Doors slots = Doors.one(first);
        if (roll(hash, SECOND_SALT + index) < tuning.secondPassageOdds) {
            slots.at[1] = cast(int)((first + 1 + mixed(hash, OFFSET_SALT + index) % (MAZE_CELLS - 1)) % MAZE_CELLS);
            slots.count = 2;
        }
        return slots;
    } else if (passage == Passage.closed) {
        return Doors.init;
    } else if (roll(hash, MISSING_SALT + index) < level.missing) {
        return Doors([0, 0], 0, WallForm.missing);
    } else {
        return Doors.one(DOOR_LOW + cast(int)(mixed(hash, DOOR_SALT + index) % (DOOR_HIGH - DOOR_LOW + 1)));
    }
}

Line[4] linesOf(Turtle corner) {
    ulong vertex = corner.probeHash(SitePart.vertex);
    ulong face = corner.probeHash(SitePart.face);
    ulong edgeY = corner.probeHash(SitePart.edge);
    ulong edgeX = corner.right().probeHash(SitePart.edge);
    Line[4] lines;
    lines[Side.yLow] = Line(edgeY ^ vertex, corner.left().probeHash(SitePart.face));
    lines[Side.xLow] = Line(edgeX ^ vertex, corner.right().probeHash(SitePart.face));
    lines[Side.xHigh] = Line(edgeY ^ face, face);
    lines[Side.yHigh] = Line(edgeX ^ face, face);
    return lines;
}

bool probeForcedStair(Turtle corner, ref const Root root) {
    if (root.forced.upper.exists) {
        ulong vertex = corner.probeHash(SitePart.vertex);
        ulong face = corner.probeHash(SitePart.face);
        return vertex == root.forced.vertex && face == root.forced.face;
    } else {
        return false;
    }
}

Stair stairOf(Turtle corner, ref const Root root, const(Halls)[] halls, ref const Quarter q) {
    const(Floor)[] floors = root.tables.floors.slice();
    ulong hash = corner.probeHash(SitePart.vertex) ^ corner.probeHash(SitePart.face);
    uint upper = cast(uint)(mixed(hash, STAIR_SALT) % (root.tables.floorCount() - 1));
    bool forced = probeForcedStair(corner, root);
    if (forced) {
        upper = root.forced.upper.value;
    }
    if (q.isLobby() || (!forced && roll(hash, STAIR_ODDS_SALT) >= floors[upper].level.stairs)) {
        return Stair.init;
    } else {
        uint lower = upper + 1;
        int x = origin(halls[upper], Axis.x, floors[upper].level);
        int otherX = origin(halls[lower], Axis.x, floors[lower].level);
        int y = origin(halls[upper], Axis.y, floors[upper].level);
        int otherY = origin(halls[lower], Axis.y, floors[lower].level);
        return Stair(MaybeLayer.of(upper), lower, higherOf(x, otherX), higherOf(y, otherY));
    }
}

Laid laidOf(PlanRow row, ref const Floor floor) {
    final switch (row.plan) {
        case Opening.rooms:
            return Laid.of(Plan.rooms);
        case Opening.pillars:
            return Laid(Plan.pillars, row.pillarEvery);
        case Opening.pool:
            return Laid.of(Plan.pool);
        case Opening.court:
            if (floor.isTop()) {
                return Laid.of(Plan.court);
            } else {
                return Laid.of(Plan.rooms);
            }
    }
}

Laid openPlan(double chance, ref const Floor floor, ref const Biome biome) {
    const(PlanRow)[] rows = biome.plans.slice();
    double total = 0;
    foreach (ref row; rows) {
        total += row.weight;
    }
    double left = chance * total;
    size_t index = 0;
    while (index < rows.length && !(left < rows[index].weight)) {
        left -= rows[index].weight;
        index += 1;
    }
    if (index == rows.length) {
        return Laid.of(Plan.rooms);
    } else {
        return laidOf(rows[index], floor);
    }
}

bool isRareHere(ulong face, ref const Rare rare, ref const Floor floor, size_t index, uint row, Halls halls) {
    if (mixed(face, RARE_SALT + index * RARE_STRIDE + row) % rare.oneIn != 0) {
        return false;
    } else {
        final switch (rare.plan) {
            case Rarity.chapel:
                return !halls.has(Axis.x) && !halls.has(Axis.y);
            case Rarity.court:
                return floor.isTop();
            case Rarity.rings:
            case Rarity.pillars:
            case Rarity.pool:
                return true;
        }
    }
}

MaybeIndex!uint rareOn(ulong face, ref const Floor floor, size_t index, Halls halls) {
    const(Level)* level = &floor.level();
    uint row = 0;
    while (row < level.rare.count && !isRareHere(face, level.rare.slice()[row], floor, index, row, halls)) {
        row += 1;
    }
    return MaybeIndex!uint.within(row, level.rare.count);
}

Plan planOfRare(Rarity rarity) {
    final switch (rarity) {
        case Rarity.rings:
            return Plan.rings;
        case Rarity.chapel:
            return Plan.chapel;
        case Rarity.pillars:
            return Plan.pillars;
        case Rarity.pool:
            return Plan.pool;
        case Rarity.court:
            return Plan.court;
    }
}

Laid planOf(Turtle corner, ref const Quarter q, ref const Stair stair, ref const Floor floor, size_t index, Halls halls, ref const Biome biome) {
    const(Level)* level = &floor.level();
    ulong hash = corner.probeHash(SitePart.vertex) ^ corner.probeHash(SitePart.face);
    double chance = roll(hash, PLAN_SALT + index);
    ulong face = corner.probeHash(SitePart.face);
    MaybeIndex!uint rare = rareOn(face, floor, index, halls);
    if (level.isMaze()) {
        return Laid.of(Plan.maze);
    } else if (q.isLobby() && (floor.isTop() || q.hasShaft() || q.hasWell())) {
        return Laid.of(Plan.lobby);
    } else if (stair.isOn(floor.layer)) {
        return Laid.of(Plan.rooms);
    } else if (rare.exists) {
        return Laid.of(planOfRare(level.rare.at(rare.value).plan));
    } else if (isSolid(face, *level, index)) {
        return Laid.of(Plan.solid);
    } else if (chance < level.rings) {
        return Laid.of(Plan.rings);
    } else if (!halls.has(Axis.x) && !halls.has(Axis.y) && chance < level.rings + level.chapel) {
        return Laid.of(Plan.chapel);
    } else {
        return openPlan(roll(hash, FORM_SALT + index), floor, biome);
    }
}

QuarterKind kindOf(Turtle corner, ref const Root root) {
    ulong vertex = corner.probeHash(SitePart.vertex);
    if (vertex == root.vertex) {
        final switch (root.shaft) {
            case Shaft.none:
            case Shaft.dropping:
                return QuarterKind.lobby;
            case Shaft.open:
                return QuarterKind.lobbyWithShaft;
        }
    } else if (root.shaft == Shaft.dropping && vertex == root.pit) {
        return QuarterKind.lobbyWithDrop;
    } else if (corner.probeRising().exists) {
        return QuarterKind.lobby;
    } else if (corner.probePort()) {
        return QuarterKind.lobbyWithWell;
    } else {
        return QuarterKind.plain;
    }
}

Quarter quarterOn(ref const Quarter whole, uint layer) {
    Quarter made = whole;
    if (whole.dropsBelow() && layer < PIT_LAYER) {
        made.kind = QuarterKind.plain;
    }
    return made;
}

void quarter(Turtle corner, ref const Root root, const(Biome*)[] biomes, ref const Besides besides, ref Canvas canvas) {
    const(Backrooms)* tables = root.tables;
    const(Floor)[] floors = tables.floors.slice();
    ulong vertex = corner.probeHash(SitePart.vertex);
    ulong face = corner.probeHash(SitePart.face);
    QuarterKind kind = kindOf(corner, root);
    WellDoor door = WellDoor.elsewhere;
    if (kind == QuarterKind.lobbyWithWell && face == ownerAround(corner).probeHash(SitePart.face)) {
        door = WellDoor.here;
    }
    Quarter q = Quarter(upright(corner), kind, door);
    Owns owns;
    owns.put(Side.xHigh, vertex > corner.forward(1).probeHash(SitePart.vertex));
    owns.put(Side.yHigh, vertex > corner.right().forward(1).probeHash(SitePart.vertex));
    Own!Halls halls = Own!Halls.sized(tables.floorCount());
    foreach (index, ref floor; floors) {
        bool hallX = probeHall(corner.right(), root, floor.level, index + 1);
        bool hallY = probeHall(corner, root, floor.level, index + 1);
        halls.reach(index).put(Axis.x, hallX);
        halls.reach(index).put(Axis.y, hallY);
    }
    Line[4] lines = linesOf(corner);
    Stair stair = stairOf(corner, root, halls.slice(), q);
    bool forced = probeForcedStair(corner, root);
    if (stair.isPresent() && !forced && (isSolid(face, floors[stair.upper.value].level, stair.upper.value + 1) || isSolid(face, floors[stair.lower].level, stair.lower + 1))) {
        stair = Stair.init;
    }
    Own!Frame frames = Own!Frame.sized(tables.floorCount());
    foreach_reverse (index; 0 .. tables.floorCount()) {
        Floor floor = floors[index];
        const(Level)* level = &floor.level();
        Doors[4] doors;
        foreach (side; SIDES) {
            Passage passage = Passage.open;
            if (isSolid(face, *level, index + 1) || isSolid(lines[side].beyond, *level, index + 1)) {
                passage = Passage.closed;
            }
            doors[side] = lineDoors(lines[side].hash, index + 1, *level, passage, tables.tuning);
        }
        Quarter here = quarterOn(q, index);
        Laid plan = planOf(corner, here, stair, floor, index + 1, halls.at(index), *biomes[index]);
        frames.reach(index) = frameOf(here, halls.at(index), floor, biomes[index], stair, plan, owns, &canvas, tables);
        frames.reach(index).marks.put(FrameMark.pitTop, here.dropsBelow() && index == PIT_LAYER);
        Owns borders;
        foreach (side; OUTER_SIDES) {
            borders.put(side, isBorder(besides, lines[side].beyond, index, biomes[index]));
        }
        paintFloor(frames.reach(index), doors, plan.plan, borders);
    }
    if (stair.isPresent()) {
        Routing routing = Routing.unrouted;
        if (root.routing == Routing.routed && forced) {
            routing = Routing.routed;
        }
        stairs(frames.reach(stair.lower), frames.reach(stair.upper.value), stair, routing);
    }
}

void tile(const(Api)* api, Site site, ref const Risen risen, ref const Root root) {
    tileAt(Turtle(api, site), root);
}

struct Neighborhood {
    ulong[BALL_FACES] faces;
    Turtle[BALL_FACES] turtles;
}

struct Mood {
    double[FIELD_COUNT] at = 0;
    ulong key;
}

void ringInto(Turtle face, uint from, ref Neighborhood near) {
    near.turtles[from] = face;
    near.faces[from] = face.probeHash(SitePart.face);
    uint index = from + 1;
    foreach (corner; cornersOf(face)) {
        near.turtles[index] = corner.left();
        near.faces[index] = corner.left().probeHash(SitePart.face);
        index += 1;
    }
}

Neighborhood neighborhoodOf(Turtle face) {
    Neighborhood near;
    ringInto(face, 0, near);
    uint ring = 1;
    foreach (corner; cornersOf(face)) {
        ringInto(corner.left(), ring * RING_FACES, near);
        ring += 1;
    }
    return near;
}

uint strongestIn(ref const Neighborhood near, uint field) {
    uint count = BALL_FACES;
    if (FIELD_REACH[field] == Reach.ring) {
        count = RING_FACES;
    }
    ulong best = 0;
    uint strongest = 0;
    foreach (index; 0 .. count) {
        ulong salted = mixed(near.faces[index], FIELD_SALTS[field]);
        if (salted > best) {
            best = salted;
            strongest = index;
        }
    }
    return strongest;
}

Mood moodOf(ref const Neighborhood near) {
    Mood mood;
    foreach (field; 0 .. FIELD_COUNT) {
        Neighborhood middle = neighborhoodOf(near.turtles[strongestIn(near, field)]);
        Neighborhood wide = neighborhoodOf(middle.turtles[strongestIn(middle, field)]);
        ulong winner = wide.faces[strongestIn(wide, field)];
        mood.at[field] = (mixed(winner, FIELD_SALTS[field] + 1) % FIELD_STEPS) / cast(double) FIELD_STEPS;
        mood.key ^= mixed(winner, FIELD_SALTS[field] + 2);
    }
    return mood;
}

double distanceTo(ref const Biome biome, ref const Mood mood) {
    double far = 0;
    foreach (field; 0 .. FIELD_COUNT) {
        Bounds bounds = biome.boundsOf(cast(Field) field);
        double value = mood.at[field];
        if (value < bounds.above) {
            far += (bounds.above - value) * (bounds.above - value);
        } else if (!(value < bounds.below)) {
            double over = value - bounds.below + 1.0 / FIELD_STEPS;
            far += over * over;
        }
    }
    return far;
}

const(Biome)* biomeIn(ref const Mood mood, size_t index, ref const Backrooms tables) {
    const(Biome)[] biomes = tables.floors.slice()[index].level().biomes.slice();
    double least = double.infinity;
    foreach (ref biome; biomes) {
        least = lowerOf(least, distanceTo(biome, mood));
    }
    double weights = 0;
    foreach (ref biome; biomes) {
        if (distanceTo(biome, mood) == least) {
            weights += biome.weight;
        }
    }
    double left = (mixed(mood.key, PICK_SALT + index) % FIELD_STEPS) / cast(double) FIELD_STEPS * weights;
    size_t picked = 0;
    foreach (at, ref biome; biomes) {
        if (distanceTo(biome, mood) == least) {
            if (!(left < 0)) {
                picked = at;
            }
            left -= biome.weight;
        }
    }
    return &biomes[picked];
}

double mostWellShare(ref const Backrooms tables) {
    const(Level)* level = &tables.floors.slice()[$ - 1].level();
    double most = 0;
    foreach (ref biome; level.biomes.slice()) {
        most = higherOf(most, biome.well);
    }
    return most;
}

bool portAt(const(Api)* api, Site vertex, double rolled, const(void)* data) {
    const(Backrooms)* tables = dataOf!(const(Backrooms)*)(data);
    Neighborhood near = neighborhoodOf(ownerAround(Turtle(api, vertex)));
    Mood mood = moodOf(near);
    return rolled < biomeIn(mood, tables.floorCount() - 1, *tables).well;
}

struct Beside {
    ulong face;
    Own!(const(Biome)*) biomes;
}

Own!(const(Biome)*) biomesOf(ref const Mood mood, ref const Backrooms tables) {
    Own!(const(Biome)*) biomes = Own!(const(Biome)*).sized(tables.floorCount());
    foreach (index; 0 .. tables.floorCount()) {
        biomes.reach(index) = biomeIn(mood, index, tables);
    }
    return biomes;
}

alias Besides = Beside[FACE_CORNERS];

Beside besideOf(Turtle other, ref const Backrooms tables) {
    Neighborhood near = neighborhoodOf(other);
    Mood mood = moodOf(near);
    return Beside(near.faces[0], biomesOf(mood, tables));
}

bool isBorder(ref const Besides besides, ulong face, size_t index, const(Biome)* own) {
    uint at = 0;
    while (at < FACE_CORNERS && besides[at].face != face) {
        at += 1;
    }
    return at < FACE_CORNERS && besides[at].biomes.slice()[index] !is own;
}

void tileAt(Turtle face, ref const Root root) {
    const(Backrooms)* tables = root.tables;
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    Neighborhood near = neighborhoodOf(face);
    Mood mood = moodOf(near);
    Own!(const(Biome)*) biomes = biomesOf(mood, *tables);
    Besides besides;
    foreach (index, corner; corners) {
        besides[index] = besideOf(corner.left(), *tables);
    }
    Canvas[FACE_CORNERS] canvases;
    foreach (index, corner; corners) {
        canvases[index].far = corner.column().high;
        quarter(corner, root, biomes.slice(), besides, canvases[index]);
    }
    if (hasWedgeStrokes(canvases)) {
        Space space = spaceOf(corners[0]);
        WedgePlaces places = void;
        places.fill(space);
        foreach (index, corner; corners) {
            wedgesOf(corner, cast(uint) index, places, canvases);
        }
    }
    foreach (ref canvas; canvases) {
        canvas.release();
    }
}

bool hasWedgeStrokes(ref const Canvas[FACE_CORNERS] canvases) {
    uint index = 0;
    while (index < FACE_CORNERS && canvases[index].count == 0) {
        index += 1;
    }
    return index < FACE_CORNERS;
}

WedgePlace wedgePlaceOf(ref const Space space, int x, int y, int z) {
    Point at = fromLower(space, columnPointOf(space, x, y, z));
    Folded folded = foldedOf(space, at.x, at.y, at.t, 0);
    Vec place = columnPlaceOf(space, Point(folded.x, folded.y, at.z, folded.t));
    if (folded.edgeB == (folded.edgeA + 1) % FACE_CORNERS) {
        return WedgePlace(cast(short) floor(place.x), cast(short) floor(place.y), cast(short) floor(place.z), cast(ushort) folded.edgeB);
    } else {
        return WedgePlace(cast(short) floor(place.y), cast(short) floor(place.x), cast(short) floor(place.z), cast(ushort) folded.edgeA);
    }
}

void emitWedge(Turtle lower, ref const WedgePlaces places, uint quarter, uint slab, ref const Canvas[FACE_CORNERS] canvases) {
    Choice choose(Cell3 cell) {
        WedgePlace place = places.slabs[slab][wedgeIndex(slab, cell.x, cell.y, cell.z)];
        return canvases[(place.turned + quarter) % FACE_CORNERS].choiceAtCell(place.x, place.y, place.z);
    }
    emit!choose(Slab(lower, WEDGE_X[slab], WEDGE_Y[slab], WEDGE_Z));
}

void wedgesOf(Turtle corner, uint quarter, ref const WedgePlaces places, ref const Canvas[FACE_CORNERS] canvases) {
    Turtle lower = lowerColumn(corner);
    foreach (slab; 0 .. WEDGE_SLABS) {
        emitWedge(lower, places, quarter, slab, canvases);
    }
}
