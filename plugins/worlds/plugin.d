module plugins.worlds.plugin;

import core.stdc.math : ceil, fabs, floor;
import plugins.api.api : Api, Box, Heights, HorosphereForm, KindId, KindTag, Material, Registry, Rhythm, Risen, RoomTag, Site, SitePart, Sowing, Span, Spot, Turn, dataOf, entryOf, tagNamed;
import plugins.api.binding : List, Named, Text, bound, settingsOf;
import plugins.api.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import box = plugins.box.box;
import canopy = plugins.canopy.canopy;
import escher = plugins.escher.escher;
import stairs = plugins.staircases.staircases;
import caves = plugins.caves.caves;
import plugins.connector.connector : Connection, Routing, Style, footTile, spreadFor;
import plugins.rooms.layout : ARRIVAL, ARRIVAL_TOWARD, Shaft, onFloor;
import plugins.rooms.rooms : SHAFT;
import plugins.horospheres.horospheres : BACKROOMS_TAG, CITY_TAG, Kinds, WILD_LOOK, WILD_TAG, addKinds, resolveHorospheres;
import blocks = plugins.blocks.blocks;
import lattice = plugins.lattice.lattice;
import palace = plugins.palace.palace;
import plugins.ship.lattice : TrunkEnds;
import plugins.ship.ship : seedShip, trunkEnds;
import plugins.ship.trunk : resolveShip;
import plugins.turtle.turtle : Cell, FACE_CORNERS, Found, Hashes, Lie, MOST_HASHES, MouthAbove, QUARTER_TURN, Turtle, UPRIGHT_ELEVATION, WellSegment, boxOf, cornersOf, flightAt, higherOf, isTrunkLevel, isTrunkMouth, lieOf, mixed, mouthAbove, nearEndOf, roll, settled, unitOf, upright, upwardFrom, wellSegmentOf;
import plugins.worlds.finds : findRoomOf, finds, resolveFinds, ruins;
import plugins.worlds.temples : isInTemple, resolveTemples, temples;
import plugins.worlds.sights : GroundSights, declare, declareGround, declareGrounds, declareMouth, declareShips, declareSought;

enum ulong TOWER_SALT = 0x544F_5752;
enum ulong TRAIL_SALT = 0x5452_4149;
enum int TRAIL_STEPS = 3;
enum int TRAIL_SHORT = 7;
enum int TRAIL_MOUTH = 12;
enum int TRAIL_HALF = 2;
enum int TRAIL_DEEP = 2;
enum int TRAIL_OVER = 1;
enum double TRAIL_SPAN = 6;
enum int CAIRN_HEIGHT = 3;
enum ulong CROWN_SALT = 0x4352_4F57;
enum double CROWN_LEVEL = 5;
enum Span CROWN_OUTER = Span(5, 11);
enum Span CROWN_INNER = Span(6, 10);
enum int CROWN_SIDE = 4;
enum int CROWN_RING = 4 * CROWN_SIDE;
enum int CROWN_DECK = 12;
enum int CROWN_TOP = 16;
enum int CROWN_FOOTING = 9;
enum Span CROWN_APPROACH = Span(2, 4);
enum int CROWN_LEVEL_CELLS = 6;
enum Span CROWN_DOOR = Span(7, 8);
enum int CROWN_DOOR_HEIGHT = 3;
enum Span CROWN_WALK = Span(2, 4);
enum ulong PALACE_SALT = 0x5041_4C41;
enum double PALACE_DEEPEST = -4;
enum double PALACE_HIGHEST = 4;
enum double PALACE_DOOR_LOWEST = -0.5;
enum uint GROUND_EDGES = 4;
enum double TOWER_RAISED = 0.5;
enum double TOWER_HIGHEST = 2;
enum double SHELTER_SLACK = 0.5;
enum int TREE_EDGES = 1;
enum int POST_HEIGHT = 2;
enum Span MARK_ACROSS = Span(-caves.LANDING_HALF, -caves.LANDING_HALF);
enum Span POST_ALONG = Span(caves.LANDING_HALF - 1, caves.LANDING_HALF - 1);
enum uint TREE_RISE = 2;
enum uint CANOPY_RISE = 5;
enum int CANOPY_AWAY = 3;
enum uint ESCHER_DROP = 3;
enum int STAIRCASE_ROOM = 7;
enum Span SIDE_PASSAGE = Span(-2, -2);
enum Span DROP_HOLE = Span(-SHAFT - 1, SHAFT);
enum int LANDMARK_RINGS = 6;
enum int SINK_EDGES = 2;
enum uint MOST_LANDMARK_TRIES = 64;
enum uint MOST_ROUTE_TRIES = 300;
enum double ROUTE_CRUST = 4.5;
enum int MAZE_EDGES_AWAY = 5;
enum size_t MOST_VOID_LAYERS = 8;
enum size_t MOST_GROUND_RULES = 16;
enum uint LIBRARY_TAG = tagNamed("library:library");
enum uint STACKS_TAG = tagNamed("library:stacks");
enum uint NO_VOID = tagNamed("");
enum uint REGIONS_TAG = tagNamed("lattice:regions");
enum uint BOTTOM_ROCK_AREA = tagNamed("worlds:bottom-rock-area");
enum uint TEMPLE_AREA = tagNamed("worlds:temple-area");
enum uint WATCHTOWER_AREA = tagNamed("worlds:watchtower-area");
enum uint CROWN_AREA = tagNamed("worlds:crown-area");
enum uint PALACE_AREA = tagNamed("worlds:palace-area");
enum double BOTTOM_ROCK_EDGES = 1;
immutable Spot SPAWN = Spot(-14, 12, 0);
immutable Connection CONNECTION = Connection.rolled();
immutable Connection CANOPY_CLIMB = Connection.forced(Style.paired, Routing.routed);
struct LandmarkSites {
    Turtle[4] arms;
    uint next;

    Turtle take() {
        uint arm = next % arms.length;
        Turtle site = arms[arm];
        if (next / arms.length % 2 == 0) {
            arms[arm] = site.forward(2).right();
        } else {
            arms[arm] = site.forward(2).left();
        }
        next += 1;
        return site;
    }
}

struct Clear {
    Hashes vertices;

    void keepFace(Turtle face) {
        foreach (corner; cornersOf(face)) {
            vertices.add(corner.probeHash(SitePart.vertex));
        }
    }

    void keepAround(Turtle site) {
        keepFace(site);
        foreach (corner; cornersOf(site)) {
            keepFace(corner.right());
            keepFace(corner.right().right());
            keepFace(corner.left());
        }
    }
}

struct Placed {
    Turtle[LANDMARK_RINGS * 4] sites;
    uint count;
}

bool isNearRising(Turtle site) {
    foreach (corner; cornersOf(site)) {
        if (isRisingAt(corner)) {
            return true;
        }
    }
    return false;
}

Placed landmarks(const(Api)* api, Turtle at, ref Clear clear) {
    Turtle ahead = at.forward(2).left();
    Turtle behind = at.left().left().forward(2).right();
    Turtle aside = at.left().forward(2);
    Turtle beyond = at.right().forward(5).right();
    LandmarkSites sites = LandmarkSites([ahead.forward(1), behind.forward(1), aside, beyond]);
    Placed placed;
    uint index = 0;
    bool stands = true;
    uint tried = 0;
    while (index < placed.sites.length && stands && tried < MOST_LANDMARK_TRIES) {
        Turtle site = sites.take();
        tried += 1;
        while (isNearRising(site) && tried < MOST_LANDMARK_TRIES) {
            site = sites.take();
            tried += 1;
        }
        stands = api.landmark(api, index, site.site);
        if (stands) {
            api.flatten(api, site.site);
            clear.keepAround(site);
            placed.sites[placed.count] = site;
            placed.count += 1;
        }
        index += 1;
    }
    return placed;
}

caves.Root mouthsOf(const(Api)* api, Turtle at, ref const Clear clear, ref const Placed placed) {
    caves.Root root;
    root.blocked = clear.vertices;
    caves.Entry entry = caves.entryNear(at.right().forward(SINK_EDGES).right().forward(SINK_EDGES), root.blocked);
    if (entry.found == Found.some) {
        root.spawn = entry.surface.frame.probeHash(SitePart.vertex);
        api.flatten(api, entry.surface.frame.site);
    }
    uint shown = 0;
    foreach (site; placed.sites[0 .. placed.count]) {
        caves.Entry beside = caves.entryNear(site.left().forward(SINK_EDGES), root.blocked);
        if (beside.found == Found.some) {
            root.forced.add(beside.surface.frame.probeHash(SitePart.vertex));
            api.flatten(api, beside.surface.frame.site);
            if (shown == 0) {
                declareMouth(beside.surface.frame, "cave mouth by landmark");
                shown += 1;
            }
        }
    }
    if (entry.found == Found.some) {
        declareMouth(entry.surface.frame, "cave mouth by start");
    }
    return root;
}

enum Homestead : ubyte {
    none,
    watchtower,
}

Homestead homesteadAt(Turtle post, ref const caves.Root root) {
    ulong hash = post.probeHash(SitePart.vertex);
    if (root.blocked.contains(hash) || caves.isRolledMouth(hash, root) || post.probeRising().exists || post.probePort()) {
        return Homestead.none;
    } else {
        double relief = post.probeRelief();
        if (relief > TOWER_RAISED && relief < TOWER_HIGHEST && roll(hash, TOWER_SALT) < tuning.towerOdds && !post.probeSown()) {
            return Homestead.watchtower;
        } else {
            return Homestead.none;
        }
    }
}

void watchtower(Turtle post) {
    box.Palette palette = box.palettes.palettes.items[post.probeHash(SitePart.vertex) % box.palettes.palettes.count];
    int top = post.edgeCells() - 2 * box.STORY;
    box.tower(post, top, palette, 0);
    box.buttresses(post, top, palette, 0);
    box.door(post);
    post.paint(fixtures.watchLamp, boxOf(Span(-1, 0), Span(-1, 0), Span(top + 1, top + 1)));
    post.paint(palette.trim, boxOf(Span(box.LOW - 2, box.LOW - 2), Span(2, 2), Span(1, 1)));
    post.paint(fixtures.watchLamp, boxOf(Span(box.LOW - 2, box.LOW - 2), Span(2, 2), Span(2, 2)));
}

struct Post {
    Turtle at;
    Window window;
    Found found;
}

Post shelterOf(Turtle start, Lie lie, ref const caves.Root root) {
    Upright at = uprightAt(start, lie);
    if (at.found == Found.some && homesteadAt(at.post, root) == Homestead.watchtower) {
        return Post(settled(at.post), at.window, Found.some);
    } else {
        return Post.init;
    }
}

Span ownHeights(Window window, int edge) {
    final switch (window) {
        case Window.above:
            return Span(0, edge - 1);
        case Window.below:
            return Span(-edge, -1);
    }
}

void shelterAlong(Turtle start, Lie lie, ref const caves.Root root) {
    Post post = shelterOf(start, lie, root);
    if (post.found == Found.some) {
        watchtower(Turtle(post.at.api, post.at.site, ownHeights(post.window, post.at.edgeCells())));
    }
}

bool isInWatchtower(Turtle post) {
    Spot at = post.probeSpot();
    int top = post.edgeCells() - 2 * box.STORY;
    return isWithinSpan(at.x, Span(box.LOW, box.HIGH)) && isWithinSpan(at.y, Span(box.LOW, box.HIGH)) && isWithinSpan(at.z, Span(0, top + box.PINNACLE));
}

bool isWithinSpan(float at, Span span) {
    return !(at < span.low) && at < span.high + 1;
}

RoomTag homesteadRoom(Turtle start, Lie lie, ref const caves.Root root) {
    Post post = shelterOf(start, lie, root);
    if (post.found == Found.some && isInWatchtower(post.at)) {
        return RoomTag.of(WATCHTOWER_AREA);
    } else {
        return standingRoom(start, lie, root);
    }
}

RoomTag standingRoom(Turtle start, Lie lie, ref const caves.Root root) {
    Upright at = uprightAt(start, lie);
    RoomTag found;
    if (at.found == Found.some) {
        Turtle corner = at.post.rollLeft().pitchDown();
        Turtle[GROUND_EDGES] around = [corner, corner.right(), corner.right().right(), corner.left()];
        uint index = 0;
        while (index < GROUND_EDGES && !found.exists) {
            Turtle quarter = around[index];
            Spot spot = upright(quarter).probeSpot();
            int far = quarter.column().high;
            if (isPalaceFace(quarter, root)) {
                if (isWithinSpan(spot.x, Span(0, far)) && isWithinSpan(spot.y, Span(0, far)) && isWithinSpan(spot.z, Span(palace.FLOOR + 1, palace.CEILING - 1))) {
                    found = RoomTag.of(PALACE_AREA);
                }
            } else if (isCrownFace(quarter, root)) {
                if (isWithinSpan(spot.x, CROWN_OUTER) && isWithinSpan(spot.y, CROWN_OUTER) && isWithinSpan(spot.z, Span(0, CROWN_TOP))) {
                    found = RoomTag.of(CROWN_AREA);
                }
            }
            index += 1;
        }
    }
    return found;
}

bool isKeptClear(Turtle end, ref const caves.Root root) {
    ulong vertex = end.probeHash(SitePart.vertex);
    if (root.blocked.contains(vertex) || caves.isRolledMouth(vertex, root) || end.probeRising().exists) {
        return true;
    } else {
        bool port = end.probePort();
        return port || end.probeSown() || homesteadAt(end.pitchUp(), root) != Homestead.none;
    }
}

Box roadBox(Span across, Span height, Span along, Turn up, int sign) {
    Span z = height;
    if (sign < 0) {
        z = Span(-height.high - 1, -height.low - 1);
    }
    if (up == Turn.pitchUp) {
        return boxOf(across, z, along);
    } else {
        return boxOf(z, across, along);
    }
}

struct Skyward {
    Turn up;
    int sign;
}

Skyward skywardOf(Turtle start) {
    double sideways = start.openPen().turn(90, 0).rise();
    double pitched = start.openPen().turn(0, 90).rise();
    Turn up = Turn.pitchUp;
    double rise = pitched;
    if (fabs(sideways) > fabs(pitched)) {
        up = Turn.right;
        rise = sideways;
    }
    int sign = 1;
    if (rise < 0) {
        sign = -1;
    }
    return Skyward(up, sign);
}

Turn upOf(Turtle start) {
    return skywardOf(start).up;
}

Turtle[GROUND_EDGES] groundWaysOf(Turtle heading) {
    Turtle back = heading.pitchUp().pitchUp();
    if (upOf(heading) == Turn.pitchUp) {
        return [heading, back, heading.right(), heading.left()];
    } else {
        return [heading, back, heading.pitchUp(), heading.pitchDown()];
    }
}

struct Pointer {
    Turtle toward;
    ulong vertex;
    Found found;
}

ulong trailRank(ulong vertex) {
    return mixed(vertex, TRAIL_SALT);
}

Pointer parentOf(Turtle heading, ulong own) {
    Pointer best = Pointer(heading, own, Found.none);
    ulong highest = trailRank(own);
    foreach (way; groundWaysOf(heading)) {
        ulong next = way.forward(1).probeHash(SitePart.vertex);
        if (trailRank(next) > highest) {
            highest = trailRank(next);
            best = Pointer(way, next, Found.some);
        }
    }
    return best;
}

bool isMouthAt(Turtle at, ulong vertex, ref const caves.Root root) {
    if (!caves.isRolledMouth(vertex, root)) {
        return false;
    } else {
        caves.Vertex surface = caves.vertexAt(at, at.openPen());
        caves.Memo memo;
        caves.Bed bed = caves.Bed.ofSurface(&root, &memo);
        return caves.probeSunk(surface, vertex, bed);
    }
}

bool probeMouthBehind(Turtle heading, ulong vertex, ref const caves.Root root, int steps) {
    if (isMouthAt(heading, vertex, root)) {
        return true;
    } else if (steps == 0) {
        return false;
    } else {
        foreach (way; groundWaysOf(heading)) {
            Turtle child = way.forward(1);
            ulong childVertex = child.probeHash(SitePart.vertex);
            Pointer up = parentOf(child, childVertex);
            if (up.found == Found.some && up.vertex == vertex && probeMouthBehind(child, childVertex, root, steps - 1)) {
                return true;
            }
        }
        return false;
    }
}

void trailAlong(Turtle start, Lie lie, ref const caves.Root root) {
    if (isLevel(lie.near) && isLevel(lie.far)) {
        ulong first = start.probeHash(SitePart.vertex);
        Turtle end = start.forward(1);
        ulong second = end.probeHash(SitePart.vertex);
        Pointer up = parentOf(start, first);
        if (up.found == Found.some && up.vertex == second && probeMouthBehind(start, first, root, TRAIL_STEPS)) {
            layTrail(start, root);
        } else {
            Pointer down = parentOf(end.pitchUp().pitchUp(), second);
            if (down.found == Found.some && down.vertex == first && probeMouthBehind(end.pitchUp().pitchUp(), second, root, TRAIL_STEPS)) {
                layTrail(end.pitchUp().pitchUp(), root);
            }
        }
    }
}

bool isTrailGround(double relief) {
    return relief > -TRAIL_SPAN && relief < TRAIL_SPAN;
}

void layTrail(Turtle from, ref const caves.Root root) {
    if (isTrailGround(from.probeRelief()) && isTrailGround(from.forward(1).probeRelief()) && !isBesidePalace(from, root)) {
        paintTrail(from, root);
    }
}

void paintTrail(Turtle from, ref const caves.Root root) {
    int length = from.edgeCells();
    Turtle to = from.forward(1);
    int low = TRAIL_SHORT;
    if (isMouthAt(from, from.probeHash(SitePart.vertex), root)) {
        low = TRAIL_MOUTH;
    }
    int high = length - 1;
    if (isMouthAt(to, to.probeHash(SitePart.vertex), root)) {
        high = length - 1 - TRAIL_MOUTH;
    } else if (isKeptClear(to, root)) {
        high = length - 1 - TRAIL_SHORT;
    }
    double rising = to.probeRelief() - from.probeRelief();
    double base = from.probeRelief();
    Skyward sky = skywardOf(from);
    Turn up = sky.up;
    int sign = sky.sign;
    Span wide = Span(-TRAIL_HALF, TRAIL_HALF - 1);
    foreach (at; low .. high + 1) {
        int ground = cast(int) floor(base + rising * at / length);
        from.replace(fixtures.trail, roadBox(wide, Span(ground - TRAIL_DEEP, ground + TRAIL_OVER), Span(at, at), up, sign));
    }
    Pointer onward = parentOf(to, to.probeHash(SitePart.vertex));
    if (onward.found == Found.none) {
        int top = cast(int) floor(base + rising);
        from.paint(fixtures.cairn, roadBox(Span(-1, 0), Span(top, top + CAIRN_HEIGHT - 1), Span(length - 3, length - 2), up, sign));
    }
}

enum Homesteads : ubyte {
    allowed,
    refused,
}

struct Footing {
    double lowest;
    double highest;
    Homesteads homesteads;
}

bool isRisingAt(Turtle corner) {
    return corner.probeRising().exists || isRisingBeside(corner);
}

bool isRisingBeside(Turtle corner) {
    Turtle[GROUND_EDGES] ways = [corner, corner.right(), corner.right().right(), corner.left()];
    foreach (way; ways) {
        if (way.forward(1).probeRising().exists) {
            return true;
        }
    }
    return false;
}

bool isFreeCorner(Turtle corner, ref const caves.Root root, Footing footing) {
    ulong vertex = corner.probeHash(SitePart.vertex);
    double relief = corner.probeRelief();
    if (!(relief > footing.lowest && relief < footing.highest)) {
        return false;
    } else if (root.blocked.contains(vertex) || caves.isRolledMouth(vertex, root) || isRisingAt(corner)) {
        return false;
    } else if (corner.probePort() || corner.probeSown()) {
        return false;
    } else {
        final switch (footing.homesteads) {
            case Homesteads.allowed:
                return true;
            case Homesteads.refused:
                return homesteadAt(upright(corner), root) == Homestead.none;
        }
    }
}

bool isFreeFace(Turtle face, ref const caves.Root root, Footing footing, ulong salt, double odds) {
    if (!(roll(face.probeHash(SitePart.face), salt) < odds)) {
        return false;
    } else {
        Turtle[FACE_CORNERS] corners = cornersOf(face);
        uint index = 0;
        while (index < FACE_CORNERS && isFreeCorner(corners[index], root, footing)) {
            index += 1;
        }
        return index == FACE_CORNERS;
    }
}

bool isCrownFace(Turtle face, ref const caves.Root root) {
    return isFreeFace(face, root, Footing(-CROWN_LEVEL, CROWN_LEVEL, Homesteads.allowed), CROWN_SALT, tuning.crownOdds);
}

bool isPalaceFace(Turtle face, ref const caves.Root root) {
    if (!isFreeFace(face, root, Footing(PALACE_DEEPEST, PALACE_HIGHEST, Homesteads.refused), PALACE_SALT, tuning.palaceOdds)) {
        return false;
    } else {
        double highest = PALACE_DEEPEST;
        foreach (corner; cornersOf(face)) {
            highest = higherOf(highest, corner.probeRelief());
        }
        return highest > PALACE_DOOR_LOWEST;
    }
}

Turtle groundAlong(Turtle start) {
    if (upOf(start) == Turn.pitchUp) {
        return start;
    } else {
        return start.rollRight();
    }
}

bool isBesidePalace(Turtle start, ref const caves.Root root) {
    Turtle ground = groundAlong(start);
    return isPalaceFace(ground, root) || isPalaceFace(ground.left(), root);
}

Cell treadCell(int step) {
    int place = step % CROWN_RING;
    int side = place / CROWN_SIDE;
    int off = place % CROWN_SIDE;
    if (side == 0) {
        return Cell(CROWN_INNER.low + off, CROWN_INNER.low);
    } else if (side == 1) {
        return Cell(CROWN_INNER.high, CROWN_INNER.low + off);
    } else if (side == 2) {
        return Cell(CROWN_INNER.high - off, CROWN_INNER.high);
    } else {
        return Cell(CROWN_INNER.low, CROWN_INNER.high - off);
    }
}

void crownFooting(Turtle quarter, box.Palette palette) {
    quarter.fill(palette.wall, boxOf(CROWN_OUTER, CROWN_OUTER, Span(-CROWN_FOOTING, -1)));
}

void crownQuarter(Turtle quarter, box.Palette palette) {
    int far = quarter.column().high;
    Span outer = CROWN_OUTER;
    Span inner = CROWN_INNER;
    quarter.paint(palette.wall, boxOf(outer, outer, Span(0, CROWN_TOP)));
    quarter.paint(Material.none, boxOf(inner, inner, Span(1, CROWN_TOP - 1)));
    quarter.paint(palette.floor, boxOf(inner, inner, Span(0, 0)));
    quarter.paint(palette.floor, boxOf(inner, inner, Span(CROWN_DECK, CROWN_DECK)));
    foreach (step; 0 .. CROWN_DECK) {
        Cell at = treadCell(step);
        quarter.paint(palette.trim, boxOf(Span(at.x, at.x), Span(at.y, at.y), Span(step + 1, step + 1)));
    }
    foreach (step; CROWN_DECK - CROWN_SIDE .. CROWN_DECK) {
        Cell at = treadCell(step);
        quarter.paint(Material.none, boxOf(Span(at.x, at.x), Span(at.y, at.y), Span(CROWN_DECK, CROWN_DECK)));
    }
    quarter.paint(Material.none, boxOf(Span(outer.low, outer.low), CROWN_DOOR, Span(1, CROWN_DOOR_HEIGHT)));
    quarter.paint(Material.none, boxOf(CROWN_APPROACH, CROWN_DOOR, Span(1, CROWN_LEVEL_CELLS)));
    Span doorway = Span(CROWN_DECK + 1, CROWN_DECK + CROWN_DOOR_HEIGHT);
    quarter.paint(Material.none, boxOf(CROWN_DOOR, Span(outer.low, outer.low), doorway));
    quarter.paint(Material.none, boxOf(Span(outer.low, outer.low), CROWN_DOOR, doorway));
    quarter.paint(palette.floor, boxOf(Span(outer.low, far), CROWN_WALK, Span(CROWN_DECK, CROWN_DECK)));
    quarter.paint(palette.floor, boxOf(CROWN_WALK, Span(outer.low, far), Span(CROWN_DECK, CROWN_DECK)));
    quarter.paint(palette.trim, boxOf(outer, outer, Span(CROWN_TOP, CROWN_TOP)));
    foreach (x; outer.low .. outer.high + 1) {
        foreach (y; outer.low .. outer.high + 1) {
            bool rim = x == outer.low || x == outer.high || y == outer.low || y == outer.high;
            if (rim && (x + y) % 2 == 0) {
                quarter.paint(palette.trim, boxOf(Span(x, x), Span(y, y), Span(CROWN_TOP + 1, CROWN_TOP + 1)));
            }
        }
    }
    quarter.paint(box.palettes.lamp, boxOf(Span(inner.high, inner.high), Span(inner.high, inner.high), Span(CROWN_TOP - 1, CROWN_TOP - 1)));
}

enum Window : ubyte {
    above,
    below,
}

struct Upright {
    Turtle post;
    Window window;
    Found found;
}

bool isLevel(double height) {
    return height > -SHELTER_SLACK && height < SHELTER_SLACK;
}

Upright uprightAt(Turtle start, Lie lie) {
    double edge = start.edgeCells();
    double near = lie.near;
    double far = lie.far;
    if (isLevel(near) && far > edge - SHELTER_SLACK) {
        return Upright(start, Window.above, Found.some);
    } else if (isLevel(far) && near > edge - SHELTER_SLACK) {
        return Upright(start.forward(1).pitchUp().pitchUp(), Window.above, Found.some);
    } else if (isLevel(near) && far < SHELTER_SLACK - edge) {
        return Upright(start.pitchUp().pitchUp(), Window.below, Found.some);
    } else if (isLevel(far) && near < SHELTER_SLACK - edge) {
        return Upright(start.forward(1), Window.below, Found.some);
    } else {
        return Upright(start, Window.above, Found.none);
    }
}

bool isAbove(Turtle other, double relief, ulong vertex) {
    double theirs = other.probeRelief();
    return theirs > relief || (theirs == relief && other.probeHash(SitePart.vertex) < vertex);
}

bool isDoorCorner(Turtle corner) {
    double relief = corner.probeRelief();
    ulong vertex = corner.probeHash(SitePart.vertex);
    Turtle[FACE_CORNERS] corners = cornersOf(corner);
    uint index = 1;
    while (index < FACE_CORNERS && !isAbove(corners[index], relief, vertex)) {
        index += 1;
    }
    return index == FACE_CORNERS;
}

void palaceQuarter(Turtle corner, Window window) {
    palace.Door door = palace.Door.none;
    if (isDoorCorner(corner)) {
        door = palace.Door.here;
    }
    final switch (window) {
        case Window.above:
            palace.upperQuarter(corner, door, higherOf(0, cast(int) floor(corner.probeRelief())));
            break;
        case Window.below:
            palace.lowerQuarter(corner, door);
            break;
    }
}

void crownAt(Turtle corner, Window window) {
    box.Palette palette = box.palettes.palettes.items[corner.probeHash(SitePart.face) % box.palettes.palettes.count];
    final switch (window) {
        case Window.above:
            crownQuarter(upright(corner), palette);
            break;
        case Window.below:
            crownFooting(upright(corner), palette);
            break;
    }
}

void standingAt(Turtle start, Lie lie, ref const caves.Root root) {
    Upright at = uprightAt(start, lie);
    if (at.found == Found.some) {
        Turtle corner = at.post.rollLeft().pitchDown();
        Turtle[GROUND_EDGES] around = [corner, corner.right(), corner.right().right(), corner.left()];
        foreach (quarter; around) {
            if (isPalaceFace(quarter, root)) {
                palaceQuarter(quarter, at.window);
            } else if (isCrownFace(quarter, root)) {
                crownAt(quarter, at.window);
            }
        }
    }
}

void sink(const(Api)* api, ref const caves.Root root) {
    api.crust(api, KindTag.init, tuning.rootCrust);
    api.thinCrust(api, KindTag.init, tuning.rootThinCrust);
    api.abyss(api, KindTag.init, tuning.rootAbyss);
    api.tileEdges(api, &underground, &root, caves.Root.sizeof);
    api.lampEdges(api, &undergroundLamps, &root, caves.Root.sizeof);
    api.edgeCeiling(api, caves.SURFACE_BAND);
    api.ports(api, caves.tuning.portOdds);
    caves.layCaves(api, KindTag.init, caves.OPEN_UNDER);
    const(GroundRule)[] rules = groundRules.grounds.items[0 .. groundRules.grounds.count];
    foreach (ref rule; rules) {
        caves.layCaves(api, KindTag.of(rule.tag.tag), darknessDepth(rule.under));
    }
    deepen(api, KindTag.init);
    foreach (ref rule; rules) {
        final switch (rule.crust) {
            case GroundCrust.none:
                break;
            case GroundCrust.risen:
                api.crust(api, KindTag.of(rule.tag.tag), tuning.risenCrust);
                api.abyss(api, KindTag.of(rule.tag.tag), tuning.risenAbyss);
                deepen(api, KindTag.of(rule.tag.tag));
                break;
        }
    }
    api.crust(api, KindTag.of(LIBRARY_TAG), tuning.libraryCrust);
    api.crust(api, KindTag.of(STACKS_TAG), tuning.libraryCrust);
    api.abyss(api, KindTag.of(LIBRARY_TAG), tuning.libraryAbyss);
    lattice.deepen(api, KindTag.of(LIBRARY_TAG));
    lattice.hangMaze(api, KindTag.of(lattice.MAZE_TAG));
}

void deepen(const(Api)* api, KindTag ground) {
    double from = 0;
    foreach (ref layer; voidLayers.layers.items[0 .. voidLayers.layers.count]) {
        if (layer.look.text.length > 0) {
            api.underCrust(api, ground, layer.look.text, from, layer.loadRadius);
        }
        from = layer.until;
    }
}

RoomTag undergroundRoom(const(Api)* api, Site edge, const(Risen)* risen, const(void)* data) {
    Turtle start = Turtle(api, edge);
    Turtle at = nearEndOf(start);
    RoomTag subway;
    if (risen.tag == KindTag.of(CITY_TAG)) {
        blocks.Root city = blocks.risenRootAt(Turtle(api, risen.foot), *risen, risen.tag.value, CONNECTION);
        subway = blocks.subwayRoomAt(at, city);
    }
    if (risen.tag == KindTag.of(escher.ESCHER_TAG)) {
        return escher.roomAt(start, *risen, escher.Root.init);
    } else if (risen.tag == KindTag.of(LIBRARY_TAG)) {
        return RoomTag.init;
    } else if (subway.exists) {
        return subway;
    } else {
        double cells = at.edgeCells();
        double height = at.openPen().height() + upwardFrom(at).probeSpot().z;
        Lie lie = lieOf(start);
        Below below = belowOf(start, lie);
        RoomTag found;
        if (below.found == Found.some) {
            caves.Memo memo;
            caves.Bed bed = caves.Bed.ofGround(&dataOf!(caves.Root)(data), *risen, &memo);
            found = findRoomOf(below.ground, below.corner, below.depth, bed);
        }
        if (!found.exists && !risen.hasRisen) {
            found = homesteadRoom(start, lie, dataOf!(caves.Root)(data));
        }
        if (found.exists) {
            return found;
        } else if (!risen.hasRisen && isInTemple(at)) {
            return RoomTag.of(TEMPLE_AREA);
        } else if (height < BOTTOM_ROCK_EDGES * cells - at.probeBottom() * cells) {
            return RoomTag.of(BOTTOM_ROCK_AREA);
        } else if (height < -at.probeCrust() * cells && voidLayers.world.tag == REGIONS_TAG) {
            return lattice.regionRoomAt(at);
        } else {
            return RoomTag.init;
        }
    }
}

void forcedRoute(const(Api)* api, Site site, const(void)* data) {
    const(caves.Root)* root = &dataOf!(caves.Root)(data);
    Turtle frame = Turtle(api, site);
    uint tries = 0;
    Found routed = Found.none;
    while (routed == Found.none && tries < MOST_ROUTE_TRIES) {
        if (frame.probeCrust() < ROUTE_CRUST) {
            caves.Entry entry = caves.clearEntryAt(frame, root.blocked);
            if (entry.found == Found.some) {
                routed = caves.routeToDrain(entry, *root);
            }
        }
        frame = frame.forward(1);
        if (tries % 3 == 2) {
            frame = frame.right();
        }
        tries += 1;
    }
}

double abyssUnder(ref const Risen risen) {
    if (risen.tag == KindTag.of(LIBRARY_TAG)) {
        return tuning.libraryAbyss;
    } else if (risen.hasRisen) {
        return tuning.risenAbyss;
    } else {
        return tuning.rootAbyss;
    }
}

enum Pass : ubyte {
    paint,
    lamps,
}

void voidOf(Turtle start, Lie lie, double abyss, Named world, Pass pass) {
    final switch (pass) {
        case Pass.paint:
            paintVoid(start, lie, abyss, world);
            break;
        case Pass.lamps:
            emitVoid(start, lie, abyss, world);
            break;
    }
}

void emitVoid(Turtle start, Lie lie, double abyss, Named world) {
    if (world.tag != NO_VOID && !start.api.emitVoid(start.api, world.tag, start.site, lie.near, lie.far, abyss)) {
        start.fail("a void layer names a void world that no plugin registered");
    }
}

void paintVoid(Turtle start, Lie lie, double abyss, Named world) {
    if (world.tag != NO_VOID && !start.api.paintVoid(start.api, world.tag, start.site, lie.near, lie.far, abyss)) {
        start.fail("a void layer names a void world that no plugin registered");
    }
}

struct Below {
    Turtle ground;
    Turtle corner;
    int depth;
    Found found;
}

Below belowOf(Turtle start, Lie lie) {
    double edge = start.edgeCells();
    if (fabs(lie.far - lie.near + edge) < SHELTER_SLACK) {
        return belowPost(start.pitchUp().pitchUp(), lie.near, edge);
    } else if (fabs(lie.near - lie.far + edge) < SHELTER_SLACK) {
        return belowPost(start.forward(1), lie.far, edge);
    } else {
        return Below.init;
    }
}

Below belowPost(Turtle post, double height, double edge) {
    double levels = -height / edge;
    int depth = cast(int) floor(levels + 0.5);
    if (depth >= 0 && fabs(levels - depth) * edge < SHELTER_SLACK) {
        return Below(post.forward(depth).rollLeft().pitchDown(), post.rollLeft().pitchDown(), depth, Found.some);
    } else {
        return Below.init;
    }
}

void findsBelow(Turtle start, Lie lie, ref const caves.Root root, ref const Risen risen) {
    Below below = belowOf(start, lie);
    if (below.found == Found.some) {
        caves.Memo memo;
        caves.Bed bed = caves.Bed.ofGround(&root, risen, &memo);
        finds(below.ground, below.corner, below.depth, bed);
        ruins(below.ground, below.corner, below.depth);
    }
}

bool isUnderWell(Turtle end, double height) {
    double edge = end.edgeCells();
    double levels = -height / edge;
    int depth = cast(int) floor(levels + 0.5);
    if (depth > 0 && fabs(levels - depth) * edge < SHELTER_SLACK) {
        Turtle post = upwardFrom(end);
        Turtle top = post.forward(depth);
        return post.openPen().rise() > UPRIGHT_ELEVATION && fabs(top.openPen().height()) < SHELTER_SLACK && top.rollLeft().pitchDown().probeRising() == KindTag.of(STACKS_TAG);
    } else {
        return false;
    }
}

void underground(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle start = Turtle(api, site);
    if (isUndergroundOf(start, *risen)) {
        undergroundOf(api, site, risen, data, Pass.paint);
    }
    if (isDropGround(*risen) && isInDropColumn(start, *risen) && isInDropColumn(start.forward(1), *risen)) {
        start.paint(Material.none, boxOf(DROP_HOLE, DROP_HOLE, Span(0, start.edgeCells() - 1)));
    }
}

void undergroundLamps(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    if (isUndergroundOf(Turtle(api, site), *risen)) {
        undergroundOf(api, site, risen, data, Pass.lamps);
    }
}

bool isUndergroundOf(Turtle start, ref const Risen risen) {
    return risen.tag != KindTag.of(escher.ESCHER_TAG) && !(isDropGround(risen) && (isInDropColumn(start, risen) || isInDropColumn(start.forward(1), risen)));
}

bool isDropGround(ref const Risen risen) {
    return risen.hasRisen && (risen.tag == KindTag.of(escher.ESCHER_TAG) || risen.tag == KindTag.of(BACKROOMS_TAG));
}

Turtle dropColumnFrom(Turtle at, ref const Risen risen) {
    Turtle up = upwardFrom(Turtle(at.api, risen.foot));
    if (risen.tag == KindTag.of(escher.ESCHER_TAG)) {
        return up;
    } else {
        return up.pitchUp().pitchUp();
    }
}

bool isInDropColumn(Turtle at, ref const Risen risen) {
    Turtle column = dropColumnFrom(at, risen);
    ulong vertex = at.probeHash(SitePart.vertex);
    uint level = 0;
    while (level <= ESCHER_DROP && column.forward(level).probeHash(SitePart.vertex) != vertex) {
        level += 1;
    }
    return level <= ESCHER_DROP;
}

void trunkMark(Turtle start, Lie lie, Pass pass) {
    WellSegment segment = wellSegmentOf(start, lie);
    if (segment.found == Found.some && isTrunkMouth(segment.mouth) && isTrunkLevel(segment.mouth, segment.above + 1)) {
        Turtle top = flightAt(segment.mouth).frame.forward(segment.above);
        int over = top.edgeCells() - 2;
        Box lamp = boxOf(MARK_ACROSS, MARK_ACROSS, Span(over, over));
        final switch (pass) {
            case Pass.paint:
                top.paint(fixtures.watchLamp, lamp);
                break;
            case Pass.lamps:
                top.emit(fixtures.watchLamp, lamp);
                break;
        }
    }
}

void mouthMark(Turtle start, Lie lie) {
    MouthAbove mouth = mouthAbove(start, lie);
    if (mouth.found == Found.some && isTrunkMouth(mouth.up)) {
        Turtle up = flightAt(mouth.up.pitchUp().pitchUp()).frame.pitchUp().pitchUp();
        int top = cast(int) ceil(mouth.up.probeRelief()) + POST_HEIGHT;
        up.paint(fixtures.cairn, boxOf(MARK_ACROSS, POST_ALONG, Span(0, top - 1)));
        up.paint(fixtures.watchLamp, boxOf(MARK_ACROSS, POST_ALONG, Span(top, top)));
    }
}

void undergroundOf(const(Api)* api, Site site, const(Risen)* risen, const(void)* data, Pass pass) {
    Turtle start = Turtle(api, site);
    Lie lie = lieOf(start);
    if (risen.tag != KindTag.of(LIBRARY_TAG)) {
        voidOf(start, lie, abyssUnder(*risen), voidLayers.world, pass);
        trunkMark(start, lie, pass);
        final switch (pass) {
            case Pass.paint:
                caves.tile(api, site, risen, data);
                mouthMark(start, lie);
                findsBelow(start, lie, dataOf!(caves.Root)(data), *risen);
                break;
            case Pass.lamps:
                break;
        }
    } else if (!isUnderWell(start, lie.near) && !isUnderWell(start.forward(1).pitchUp().pitchUp(), lie.far)) {
        final switch (pass) {
            case Pass.paint:
                lattice.bookVoid(start, lie, tuning.shelfLayer, abyssUnder(*risen));
                break;
            case Pass.lamps:
                lattice.bookLamps(start, lie, tuning.shelfLayer, abyssUnder(*risen));
                break;
        }
    }
    if (!risen.hasRisen) {
        temples(start, pass);
        final switch (pass) {
            case Pass.paint:
                const(caves.Root)* root = &dataOf!(caves.Root)(data);
                shelterAlong(start, lie, *root);
                trailAlong(start, lie, *root);
                standingAt(start, lie, *root);
                break;
            case Pass.lamps:
                break;
        }
    }
}

void world(const(Api)* api, Site site, const(void)* data) {
    Turtle at = Turtle(api, site);
    Clear clear;
    clear.keepAround(at);
    Kinds kinds = addKinds(api, tuning.riseOdds, tuning.treeOdds, &CONNECTION, Shaft.dropping);
    api.rooted(api, kinds.wild);
    api.risingKinds(api, tuning.riseOdds);
    KindId maze = api.hanging(api, tuning.mazeOdds, WILD_TAG, tuning.mazeEdges, lattice.MAZE_TAG, &lattice.maze, null, 0);
    api.lampKind(api, maze, &lattice.mazeLamps, null, 0);
    api.look(api, maze, lattice.LOOK);
    api.worldLook(api, WILD_LOOK);
    Turtle tree = at.right().forward(TREE_EDGES);
    api.openHorosphere(api, tree.site, kinds.tree, TREE_RISE);
    KindId canopyKind = api.horosphere(api, 0, HorosphereForm.bare, canopy.CANOPY_TAG, &canopy.face, null, 0);
    api.tileReach(api, KindTag.of(canopy.CANOPY_TAG), canopy.REACH_ABOVE, canopy.REACH_BELOW);
    api.bears(api, canopyKind, canopy.tuning.riserShare, canopy.RISER_EDGES);
    api.foot(api, canopy.CANOPY_TAG, &footTile, &CANOPY_CLIMB, Connection.sizeof, spreadFor(CANOPY_CLIMB));
    api.openHorosphere(api, at.left().forward(CANOPY_AWAY).site, canopyKind, CANOPY_RISE);
    declareGround(api, "the canopy", KindTag.of(canopy.CANOPY_TAG), canopy.ARRIVAL, canopy.ARRIVAL_TOWARD);
    api.openHorosphere(api, mazeSiteOf(at).site, maze, tuning.mazeEdges);
    KindId escherKind = api.horosphere(api, 0, HorosphereForm.dropped, escher.ESCHER_TAG, null, null, 0);
    api.dropUnder(api, kinds.backrooms, escherKind, ESCHER_DROP);
    api.tileEdges(api, &escher.edge, null, 0);
    declareGround(api, "the Escher world", KindTag.of(escher.ESCHER_TAG), escher.ARRIVAL, escher.ARRIVAL_TOWARD);
    tree.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
    Placed placed = landmarks(api, at, clear);
    caves.Root mouths = mouthsOf(api, at, clear, placed);
    TrunkEnds ends = trunkEnds(at);
    sink(api, mouths);
    api.roomEdges(api, &undergroundRoom, &mouths, caves.Root.sizeof);
    at.left().forward(SINK_EDGES).place(&forcedRoute, &mouths, caves.Root.sizeof);
    Sowing ships = Sowing(tuning.shipOdds, Heights(tuning.shipLowest, tuning.shipHighest), &mayHoldShip, &mouths, caves.Root.sizeof, &seedShip, &ends, TrunkEnds.sizeof);
    api.sow(api, &ships);
    Sowing staircases = Sowing(tuning.staircaseOdds, Heights(-double.infinity, double.infinity), &isEscherRoom, null, 0, &escherStaircase, null, 0, KindTag.of(escher.ESCHER_TAG));
    api.sow(api, &staircases);
    declareShips(api);
    declareGround(api, "the backrooms", KindTag.of(BACKROOMS_TAG), onFloor(ARRIVAL), onFloor(ARRIVAL_TOWARD));
    declareGrounds(api, groundSights);
    declareSought(api, mouths);
}

bool mayHoldShip(const(Api)* api, Site vertex, const(void)* data) {
    const(caves.Root)* root = &dataOf!(caves.Root)(data);
    ulong hash = Turtle(api, vertex).probeHash(SitePart.vertex);
    return !(root.blocked.contains(hash) || caves.isRolledMouth(hash, *root) || unitOf(hash, caves.ADIT_SALT) < caves.tuning.aditOdds);
}

bool isEscherRoom(const(Api)* api, Site vertex, const(void)* data) {
    return roll(Turtle(api, vertex).probeHash(SitePart.vertex), escher.ROOM_SALT) < escher.tuning.roomOdds;
}

enum Staircase : ubyte {
    alwaysUp,
    mobius,
    threeDowns,
}

enum int STAIRCASE_DROP = -1 - escher.FLOOR;
enum Span HALL_ESCHER_DOOR = Span(-1, 0);

void escherStaircase(const(Api)* api, Site site, const(void)* data) {
    Turtle at = Turtle(api, site);
    Turtle tower = upright(at);
    final switch (staircaseOf(at.probeHash(SitePart.vertex))) {
        case Staircase.alwaysUp:
            staircaseRoom(tower);
            stairs.Seen seen = stairs.alwaysUp(at);
            stairs.entryDown(seen, STAIRCASE_DROP);
            break;
        case Staircase.mobius:
            staircaseRoom(tower);
            stairs.Seen seen = stairs.mobius(at);
            stairs.entryDown(seen, STAIRCASE_DROP);
            break;
        case Staircase.threeDowns:
            stairs.threeDownsAt(at, escher.FLOOR + 1, HALL_ESCHER_DOOR);
            Span edge = Span(tower.column().high, tower.column().high);
            tower.paint(Material.none, boxOf(escher.DOORWAY, edge, Span(escher.FLOOR + 1, escher.HEAD)));
            tower.paint(escher.materials.walk, boxOf(escher.DOORWAY, edge, Span(escher.FLOOR, escher.FLOOR)));
            break;
    }
}

void staircaseRoom(Turtle tower) {
    Span inner = Span(-STAIRCASE_ROOM, STAIRCASE_ROOM - 1);
    Span column = tower.column();
    Span head = Span(escher.FLOOR + 1, escher.HEAD);
    Span floor = Span(escher.FLOOR, escher.FLOOR);
    tower.paint(Material.none, boxOf(inner, inner, Span(escher.FLOOR + 1, escher.CEILING - 1)));
    tower.paint(escher.materials.floor, boxOf(inner, inner, floor));
    tower.paint(escher.materials.ceiling, boxOf(inner, inner, Span(escher.CEILING, escher.CEILING)));
    Span below = Span(column.low, -STAIRCASE_ROOM - 1);
    tower.paint(Material.none, boxOf(escher.DOORWAY, below, head));
    tower.paint(escher.materials.walk, boxOf(escher.DOORWAY, below, floor));
    Span[2] sides = [Span(column.low, -STAIRCASE_ROOM - 1), Span(STAIRCASE_ROOM, column.high)];
    foreach (side; sides) {
        tower.paint(Material.none, boxOf(side, SIDE_PASSAGE, head));
        tower.paint(escher.materials.walk, boxOf(side, SIDE_PASSAGE, floor));
    }
}

Staircase staircaseOf()(ulong vertex) {
    return cast(Staircase)(vertex % (Staircase.max + 1));
}

stairs.Door staircaseDoor()(ulong vertex) {
    final switch (staircaseOf(vertex)) {
        case Staircase.alwaysUp:
            return stairs.ALWAYS_UP_DOOR;
        case Staircase.mobius:
            return stairs.MOBIUS_ENTRY;
        case Staircase.threeDowns:
            return stairs.Door(HALL_ESCHER_DOOR, stairs.HALL_LOW + stairs.HALL_SIDE, 1);
    }
}

int staircaseDrop()(ulong vertex) {
    final switch (staircaseOf(vertex)) {
        case Staircase.alwaysUp:
        case Staircase.mobius:
            return STAIRCASE_DROP;
        case Staircase.threeDowns:
            return 0;
    }
}

Turtle mazeSiteOf(Turtle at) {
    return at.left().left().forward(MAZE_EDGES_AWAY);
}

immutable Dependency[14] NEEDS = [dependencyOn(BASE), dependencyOn("box"), dependencyOn("buildings"), dependencyOn("connector"), dependencyOn("blocks"), dependencyOn("rooms"), dependencyOn("horospheres"), dependencyOn("caves"), dependencyOn("lattice"), dependencyOn("palace"), dependencyOn("ship"), dependencyOn("canopy"), dependencyOn("escher"), dependencyOn("staircases")];
struct Tuning {
    double riseOdds;
    double treeOdds;
    double towerOdds;
    double crownOdds;
    double palaceOdds;
    double mazeOdds;
    int mazeEdges;
    double rootCrust;
    double rootThinCrust;
    double risenCrust;
    double rootAbyss;
    double risenAbyss;
    double libraryCrust;
    double libraryAbyss;
    double shelfLayer;
    double shipOdds;
    double shipLowest;
    double shipHighest;
    double staircaseOdds;
}

enum Darkness : ubyte {
    open,
    sealed,
}

enum GroundCrust : ubyte {
    none,
    risen,
}

struct GroundRule {
    Named tag;
    Darkness under;
    GroundCrust crust;
}

struct GroundRules {
    List!(GroundRule, MOST_GROUND_RULES) grounds;
}

__gshared GroundRules groundRules;

double darknessDepth(Darkness under) {
    final switch (under) {
        case Darkness.open:
            return caves.OPEN_UNDER;
        case Darkness.sealed:
            return caves.SEALED_UNDER;
    }
}

struct VoidLayer {
    double until;
    Text look;
    double loadRadius;
    Text title;
}

struct Voids {
    Named world;
    List!(VoidLayer, MOST_VOID_LAYERS) layers;
}

__gshared Voids voidLayers;

struct Fixtures {
    Material watchLamp;
    Material trail;
    Material cairn;
}

__gshared Fixtures fixtures;

__gshared GroundSights groundSights;

__gshared Tuning tuning;

void resolve(const(Content)* content) {
    resolveHorospheres(content);
    box.resolveBox(content);
    caves.resolveCaves(content);
    lattice.resolveLattice(content);
    palace.resolvePalace(content);
    resolveShip(content);
    resolveFinds(content);
    resolveTemples(content);
    canopy.resolveCanopy(content);
    escher.resolveEscher(content);
    stairs.resolveStaircases(content);
    tuning =content.settingsOf!Tuning("worlds");
    fixtures = content.bound!Fixtures("worlds:fixtures");
    voidLayers = content.bound!Voids("worlds:voids");
    groundRules = content.bound!GroundRules("worlds:grounds");
    groundSights = content.bound!GroundSights("worlds:sights");
}

immutable Manifest MANIFEST = Manifest("worlds", FIRST_VERSION, NEEDS[], null, &resolve, null, import("plugins/worlds/settings.conf"), import("plugins/worlds/worlds.decl"), import("plugins/worlds/worlds.content"));

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "worlds", "Worlds", &world);
}
