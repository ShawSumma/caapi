module plugins.lattice.maze;

import contract.api : Api, Declare, dataOf;
import contract.grounds : Risen;
import contract.site : Box, Rhythm, Site, SitePart, Span;
import contract.tags : KindTag;
import plugins.lattice.lattice : Lamp, RAFTER_EVERY, STAR_ACROSS_SALT, STAR_HEIGHT_SALT, STAR_SIDE_SALT, STAR_SPACING_SALT, SUPPORT_SALT, WALK_HALF;
import plugins.lattice.weave : Lattice, Materials, Tuning;
import plugins.turtle.turtle : Along, FACE_CORNERS, Found, Turtle, aroundCorner, boxOf, cornersOf, mixed, roll, upright;

enum ulong WALK_SALT = 0x57414C4B;
enum ulong SPOKE_SALT = 0x53504F4B;
immutable ulong[6] MAZE_STAR_SALTS = [0x4D535431, 0x4D535432, 0x4D535433, 0x4D535434, 0x4D535435, 0x4D535436];
immutable int[3] MAZE_STAR_SPACINGS = [5, 7, 9];
enum uint MAZE_WAYS = 4;
enum Span MAZE_DECK = Span(-1, -1);
enum int MAZE_RAFTER = -2;
enum int MAZE_HUB = 3;
enum int MAZE_SUPPORT_EDGES = 3;
enum int MAZE_ABYSS_EDGES = 3;
enum int MAZE_STAR_NEAREST = 12;
enum int MAZE_STAR_FARTHEST = 35;

struct Maze {
    const(Lattice)* lattice;
}

bool isWalked(ulong edge, ref const Tuning tuning) {
    return roll(edge, WALK_SALT) < tuning.mazeWalkOdds;
}

bool isSpoke(ulong edge, ref const Tuning tuning) {
    return roll(edge, SPOKE_SALT) < tuning.mazeSpokeOdds;
}

Turtle[MAZE_WAYS] waysAt(Turtle corner) {
    return aroundCorner(corner);
}

bool probeSupport(Turtle corner, ref const Tuning tuning) {
    if (!(roll(corner.probeHash(SitePart.vertex), SUPPORT_SALT) < tuning.mazeSupportOdds)) {
        return false;
    } else {
        Turtle[MAZE_WAYS] ways = waysAt(corner);
        uint index = 0;
        while (index < MAZE_WAYS && !isWalked(ways[index].probeHash(SitePart.edge), tuning)) {
            index += 1;
        }
        return index < MAZE_WAYS;
    }
}

void deck(Turtle quarter, Box area, ref const Materials materials) {
    quarter.fill(materials.deck, area);
}

void rafters(Turtle quarter, Along along, ref const Materials materials) {
    int far = quarter.column().high;
    Span walk = Span(0, WALK_HALF - 1);
    Span under = Span(MAZE_RAFTER, MAZE_RAFTER);
    int at = 0;
    while (at <= far) {
        if (along == Along.x) {
            quarter.fill(materials.rafter, boxOf(Span(at, at), walk, under));
        } else {
            quarter.fill(materials.rafter, boxOf(walk, Span(at, at), under));
        }
        at += RAFTER_EVERY;
    }
}

Lamp mazeStarOf(Turtle quarter, ulong hash, ulong salt, ref const Tuning tuning) {
    if (roll(hash, salt) < tuning.mazeStarOdds) {
        ulong width = quarter.column().high + 1;
        int x = cast(int)(mixed(hash, salt ^ STAR_ACROSS_SALT) % width);
        int y = cast(int)(mixed(hash, salt ^ STAR_SIDE_SALT) % width);
        int every = MAZE_STAR_SPACINGS[mixed(hash, salt ^ STAR_SPACING_SALT) % MAZE_STAR_SPACINGS.length];
        int from = cast(int)(mixed(hash, salt ^ STAR_HEIGHT_SALT) % cast(ulong) every);
        return Lamp(Found.some, boxOf(Span(x, x), Span(y, y), Span(-MAZE_STAR_FARTHEST, -MAZE_STAR_NEAREST)), Rhythm(every, from, 1));
    } else {
        return Lamp.init;
    }
}

ulong starSpotOf(Turtle corner, ulong faceHash) {
    return corner.probeHash(SitePart.vertex) ^ faceHash;
}

void mazeStar(Turtle quarter, ulong hash, ulong salt, ref const Lattice lattice) {
    Lamp star = mazeStarOf(quarter, hash, salt, lattice.tuning);
    if (star.found == Found.some) {
        quarter.fill(lattice.materials.star, star.box, star.rhythm);
    }
}

void mazeLamps(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    const(Lattice)* lattice = dataOf!Maze(data).lattice;
    Turtle face = Turtle(api, site);
    ulong faceHash = face.probeHash(SitePart.face);
    foreach (corner; cornersOf(face)) {
        Turtle quarter = upright(corner);
        ulong spot = starSpotOf(corner, faceHash);
        foreach (salt; MAZE_STAR_SALTS) {
            Lamp star = mazeStarOf(quarter, spot, salt, lattice.tuning);
            if (star.found == Found.some) {
                quarter.emit(lattice.materials.star, star.box, star.rhythm);
            }
        }
    }
}

int mazeAbove(Turtle at) {
    return MAZE_SUPPORT_EDGES * at.edgeCells();
}

void maze(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    const(Lattice)* lattice = dataOf!Maze(data).lattice;
    const(Tuning)* tuning = &lattice.tuning;
    const(Materials)* materials = &lattice.materials;
    Turtle face = Turtle(api, site);
    ulong faceHash = face.probeHash(SitePart.face);
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    ulong[FACE_CORNERS] edges;
    Found hub = Found.none;
    foreach (index, corner; corners) {
        edges[index] = corner.probeHash(SitePart.edge);
        if (isSpoke(edges[index], *tuning)) {
            hub = Found.some;
        }
    }
    foreach (index, corner; corners) {
        Turtle quarter = upright(corner);
        int far = quarter.column().high;
        Span walk = Span(0, WALK_HALF - 1);
        Span inner = Span(far - WALK_HALF + 1, far);
        Span whole = Span(0, far);
        ulong after = edges[index];
        ulong before = edges[(index + FACE_CORNERS - 1) % FACE_CORNERS];
        if (isWalked(after, *tuning)) {
            deck(quarter, boxOf(whole, walk, MAZE_DECK), *materials);
            rafters(quarter, Along.x, *materials);
        }
        if (isWalked(before, *tuning)) {
            deck(quarter, boxOf(walk, whole, MAZE_DECK), *materials);
            rafters(quarter, Along.y, *materials);
        }
        if (isSpoke(after, *tuning)) {
            deck(quarter, boxOf(inner, whole, MAZE_DECK), *materials);
        }
        if (isSpoke(before, *tuning)) {
            deck(quarter, boxOf(whole, inner, MAZE_DECK), *materials);
        }
        if (hub == Found.some) {
            Span middle = Span(far - MAZE_HUB + 1, far);
            deck(quarter, boxOf(middle, middle, MAZE_DECK), *materials);
        }
        if (probeSupport(corner, *tuning)) {
            quarter.fill(materials.rafter, boxOf(Span(0, 0), Span(0, 0), Span(0, mazeAbove(quarter) - 1)));
        }
        ulong spot = starSpotOf(corner, faceHash);
        foreach (salt; MAZE_STAR_SALTS) {
            mazeStar(quarter, spot, salt, *lattice);
        }
    }
}

void hangMaze(const(Declare)* declare, KindTag ground) {
    declare.tileReach(declare, ground, MAZE_SUPPORT_EDGES * declare.api.edgeCells(&declare.api), MAZE_STAR_FARTHEST + 1);
    declare.abyss(declare, ground, MAZE_ABYSS_EDGES);
}
