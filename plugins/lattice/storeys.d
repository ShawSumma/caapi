module plugins.lattice.storeys;

import core.stdc.math : fabs;
import plugins.lattice.regions : Laid, unitRoll;
import plugins.turtle.turtle : Found, mixed;

enum uint STOREYS = 2;
enum uint EDGES_AT = 6;
enum uint STUB_EDGES = 2;
enum size_t HEIGHT_MEMO = 1024;
enum ulong WALK_SALT = 0x5741594B;
enum ulong CLIMB_SALT = 0x57434C4D;
enum ulong VINE_SALT = 0x5756494E;
enum ulong DROP_SALT = 0x57445250;
enum ulong HEIGHT_SALT = 0x57484754;
enum double UPRIGHT_SHARE = 0.96;

struct WaySettings {
    double wayOdds = 0;
    double wayFade = 0;
    double wayLeast = 0;
    double[STOREYS] wayStoreys = 0;
    double wayBand = 0;
    double wayLean = 0;
    double climbOdds = 0;
    double climbEdges = 0;
    double vineShare = 0;
    double dropOdds = 0;
    double brokenTop = 0;
}

struct Storey {
    uint index;
    Found found;
}

struct HeightMemo {
    ulong[HEIGHT_MEMO] keys;
    double[HEIGHT_MEMO] heights = 0;
    Found[HEIGHT_MEMO] filled;
}

enum Climb : ubyte {
    none,
    stair,
    vine,
    drop,
}

struct Run(S) {
    S bottom;
    S top;
    uint index;
    Climb climb;
    ulong seed;
}

struct Recalled {
    double height = 0;
    Found found;
}

Recalled recalled()(ref const HeightMemo memo, ulong hash) {
    size_t slot = mixed(hash, HEIGHT_SALT) % HEIGHT_MEMO;
    if (memo.filled[slot] == Found.some && memo.keys[slot] == hash) {
        return Recalled(memo.heights[slot], Found.some);
    } else {
        return Recalled.init;
    }
}

void keep()(ref HeightMemo memo, ulong hash, double height) {
    size_t slot = mixed(hash, HEIGHT_SALT) % HEIGHT_MEMO;
    memo.keys[slot] = hash;
    memo.heights[slot] = height;
    memo.filled[slot] = Found.some;
}

Storey storeyOf()(double height, int cells, ref const WaySettings ways) {
    double depth = -height / cells;
    uint index = 0;
    while (index < STOREYS && !(fabs(depth - ways.wayStoreys[index]) <= ways.wayBand)) {
        index += 1;
    }
    if (index < STOREYS) {
        return Storey(index, Found.some);
    } else {
        return Storey.init;
    }
}

bool isUnderStoreys()(double height, int cells, ref const WaySettings ways) {
    return -height / cells > ways.wayStoreys[STOREYS - 1] + ways.wayBand;
}

bool isSameStorey()(double near, double far, int cells, ref const WaySettings ways) {
    Storey first = storeyOf(near, cells, ways);
    Storey second = storeyOf(far, cells, ways);
    return first.found == Found.some && second.found == Found.some && first.index == second.index;
}

bool isLevelEdge(W, S)(ref W walker, S edge) {
    S back = walker.backOf(edge);
    double near = walker.heightOf(edge);
    double far = walker.heightOf(back);
    return isSameStorey(near, far, walker.cells, walker.ways) && fabs(near - far) <= walker.ways.wayLean && walker.isOpenAt(edge, near) && walker.isOpenAt(back, far);
}

double wayOddsOn(W, S)(ref W walker, S edge) {
    double near = walker.wayShareAt(edge);
    double far = walker.wayShareAt(walker.backOf(edge));
    if (far < near) {
        return walker.ways.wayOdds * far;
    } else {
        return walker.ways.wayOdds * near;
    }
}

bool isRolledWay(W, S)(ref W walker, S edge, double rolled) {
    return rolled < walker.ways.wayOdds * walker.leastWayShare() || rolled < wayOddsOn(walker, edge);
}

bool isRawWalk(W, S)(ref W walker, S edge) {
    ulong hash = walker.edgeHashOf(edge);
    final switch (walker.rawWalks.known(hash)) {
        case Laid.unknown:
            return walker.rawWalks.keep(hash, unitRoll(hash, WALK_SALT) < walker.ways.wayOdds && isLevelEdge(walker, edge) && isRolledWay(walker, edge, unitRoll(hash, WALK_SALT)));
        case Laid.no:
            return false;
        case Laid.yes:
            return true;
    }
}

bool hasRawWalks(W, S)(ref W walker, S vertex, ulong except, uint least) {
    uint count = 0;
    foreach (edge; walker.edgesAt(vertex)) {
        if (count < least && walker.edgeHashOf(edge) != except && isRawWalk(walker, edge)) {
            count += 1;
        }
    }
    return count >= least;
}

bool isLedOn(W, S)(ref W walker, S edge, ulong cameBy, uint remaining) {
    ulong hash = walker.edgeHashOf(edge);
    return hash != cameBy && isRawWalk(walker, edge) && reachesOn(walker, walker.backOf(edge), hash, remaining - 1);
}

bool reachesOn(W, S)(ref W walker, S at, ulong cameBy, uint remaining) {
    if (remaining == 0) {
        return true;
    } else {
        bool reached = false;
        foreach (edge; walker.edgesAt(at)) {
            reached = reached || isLedOn(walker, edge, cameBy, remaining);
        }
        return reached;
    }
}

bool isStubFrom(W, S)(ref W walker, S edge) {
    ulong hash = walker.edgeHashOf(edge);
    return !reachesOn(walker, walker.backOf(edge), hash, STUB_EDGES) && hasRawWalks(walker, edge, hash, 2);
}

bool isLone(W, S)(ref W walker, S edge) {
    ulong hash = walker.edgeHashOf(edge);
    return !hasRawWalks(walker, edge, hash, 1) && !hasRawWalks(walker, walker.backOf(edge), hash, 1);
}

bool isWalkway(W, S)(ref W walker, S edge) {
    ulong hash = walker.edgeHashOf(edge);
    final switch (walker.walkways.known(hash)) {
        case Laid.unknown:
            return walker.walkways.keep(hash, isRawWalk(walker, edge) && !isLone(walker, edge) && !isStubFrom(walker, edge) && !isStubFrom(walker, walker.backOf(edge)));
        case Laid.no:
            return false;
        case Laid.yes:
            return true;
    }
}

bool hasWalkways(W, S)(ref W walker, S vertex, uint least) {
    uint count = 0;
    foreach (edge; walker.edgesAt(vertex)) {
        if (count < least && isWalkway(walker, edge)) {
            count += 1;
        }
    }
    return count >= least;
}

int gapOf()(ref const WaySettings ways) {
    return cast(int) ways.climbEdges;
}

bool isUprightStep()(double low, double high, int cells) {
    return high - low >= UPRIGHT_SHARE * cells;
}

S upwardEdge(W, S)(ref W walker, S edge) {
    if (walker.heightOf(walker.backOf(edge)) > walker.heightOf(edge)) {
        return edge;
    } else {
        return walker.backOf(edge);
    }
}

S belowOf(W, S)(ref W walker, S up) {
    return walker.reversedOf(walker.onwardOf(walker.reversedOf(up)));
}

Run!S runFrom(W, S)(ref W walker, S foot) {
    int gap = gapOf(walker.ways);
    Run!S run = Run!S(foot, foot, 0, Climb.none);
    S at = foot;
    int steps = 0;
    bool upright = true;
    while (upright && steps < gap) {
        S next = walker.onwardOf(at);
        upright = isUprightStep(walker.heightOf(at), walker.heightOf(next), walker.cells);
        at = next;
        steps += 1;
    }
    run.top = at;
    Storey low = storeyOf(walker.heightOf(foot), walker.cells, walker.ways);
    Storey high = storeyOf(walker.heightOf(at), walker.cells, walker.ways);
    ulong seed = walker.vertexHashOf(at) ^ walker.edgeHashOf(foot);
    if (upright && high.found == Found.some && walker.isOpenAt(foot, walker.heightOf(foot)) && walker.isOpenAt(at, walker.heightOf(at))) {
        if (low.found == Found.some && unitRoll(seed, CLIMB_SALT) < walker.ways.climbOdds && (hasWalkways(walker, foot, 1) || hasWalkways(walker, at, 1))) {
            if (unitRoll(seed, VINE_SALT) < walker.ways.vineShare) {
                run.climb = Climb.vine;
            } else {
                run.climb = Climb.stair;
            }
        } else if (isUnderStoreys(walker.heightOf(foot), walker.cells, walker.ways) && unitRoll(seed, DROP_SALT) < walker.ways.dropOdds && hasWalkways(walker, at, 1)) {
            run.climb = Climb.drop;
        }
    }
    run.seed = seed;
    return run;
}

Run!S runThrough(W, S)(ref W walker, S edge) {
    S up = upwardEdge(walker, edge);
    Run!S found = Run!S(up, up, 0, Climb.none);
    if (isUprightStep(walker.heightOf(up), walker.heightOf(walker.backOf(up)), walker.cells)) {
        int gap = gapOf(walker.ways);
        S foot = up;
        uint index = 0;
        while (found.climb == Climb.none && cast(int) index < gap) {
            Run!S run = runFrom(walker, foot);
            if (run.climb != Climb.none) {
                found = run;
                found.index = index;
            }
            foot = belowOf(walker, foot);
            index += 1;
        }
    }
    return found;
}
