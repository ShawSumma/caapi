module plugins.lattice.ways;

import core.stdc.math : fabs;
import contract.material : Material;
import contract.site : Box, SitePart, Span;
import plugins.lattice.regions : EdgeMemo, Laid, unitRoll;
import plugins.lattice.storeys : Climb, EDGES_AT, HeightMemo, Recalled, Run, STOREYS, WaySettings, gapOf, hasWalkways, isWalkway, keep, recalled, runThrough;
import plugins.lattice.weave : HANG_CLEAR, Lattice, Region, Rule, WELL, leastWayShareOf, placeAt, shareOfWaysAt = wayShareAt;
import plugins.turtle.turtle : Axis, Flight, Found, Lie, NEWEL, Tread, Turtle, WELL_TREADS, Winding, boxAcross, boxOf, downOf, flightAt, higherOf, isWellVertex, lowerOf, mixed, near, riseOf, steeperAxisOf, treadRhythm, waysFrom, wellTreadAt, wound;

enum ulong WANDER_SALT = 0x57574E44;
enum ulong DROP_LENGTH_SALT = 0x57444C4E;
enum ulong SHOOT_SALT = 0x5753484F;
enum int STAIR_HALF = WELL + 2;
enum int VINE_LANDING = 2;
enum int VINE_RISE = 4;
enum int WANDER_EVERY = 6;
enum double WANDER_ODDS = 0.5;
enum double SHOOT_ODDS = 0.15;
enum double STOREY_SLACK = 0.1;
enum double TIED_DEGREES = 0.1;

struct GroundEdges {
    EdgeMemo* memo;
    ulong ground;

    Laid known(ulong hash) const {
        return memo.known(hash ^ ground);
    }

    bool keep(ulong hash, bool isLaid) {
        return memo.keep(hash ^ ground, isLaid);
    }
}

struct TileWalker {
    Rule rule;
    WaySettings ways;
    int cells;
    HeightMemo memo;
    GroundEdges rawWalks;
    GroundEdges walkways;

    static TileWalker make(Turtle at, ref Rule rule) {
        TileWalker made;
        made.rule = rule;
        made.rawWalks = GroundEdges(&rule.memo.rawWalks, rule.ground);
        made.walkways = GroundEdges(&rule.memo.walkways, rule.ground);
        made.ways = rule.lattice.wayRules;
        made.cells = at.edgeCells();
        return made;
    }

    double heightOf(Turtle vertex) {
        ulong hash = vertex.probeHash(SitePart.vertex);
        Recalled known = recalled(memo, hash);
        if (known.found == Found.some) {
            return known.height;
        } else {
            double height = vertex.openPen().height();
            keep(memo, hash, height);
            return height;
        }
    }

    double wayShareAt(Turtle vertex) {
        return shareOfWaysAt(vertex, rule);
    }

    double leastWayShare() const {
        return leastWayShareOf(rule);
    }

    Turtle[EDGES_AT] edgesAt(Turtle vertex) {
        return waysFrom(vertex);
    }

    Turtle onwardOf(Turtle edge) {
        return edge.forward(1);
    }

    Turtle reversedOf(Turtle frame) {
        return frame.pitchUp().pitchUp();
    }

    Turtle backOf(Turtle edge) {
        return reversedOf(onwardOf(edge));
    }

    ulong edgeHashOf(Turtle edge) {
        return edge.probeHash(SitePart.edge);
    }

    ulong vertexHashOf(Turtle vertex) {
        return vertex.probeHash(SitePart.vertex);
    }

    bool isOpenAt(Turtle vertex, double height) {
        double crust = vertex.probeCrust();
        return height < -(crust * cells + HANG_CLEAR) && height > -(crust + rule.drop) * cells && !isWellVertex(vertex);
    }
}

struct Deck {
    Axis up;
    int sign;
    Span wide;
}

struct Ends {
    Run!Turtle above;
    Run!Turtle below;
}

Span wideOf(int width) {
    int half = width / 2;
    if (width % 2 == 0) {
        return Span(-half, half - 1);
    } else {
        return Span(-half, half);
    }
}

Deck deckOf(Turtle start, ref const Region kind) {
    Axis up = steeperAxisOf(start);
    return Deck(up, -downOf(start, up), wideOf(kind.wayWidth));
}

bool isUpward(Turtle frame) {
    double least = riseOf(frame, Axis.z) - TIED_DEGREES;
    return least > fabs(riseOf(frame, Axis.x)) && least > fabs(riseOf(frame, Axis.y));
}

Ends endsAt(ref TileWalker walker, Turtle up) {
    Ends ends;
    Run!Turtle above = runThrough(walker, up);
    if (above.climb != Climb.none && above.index == 0) {
        ends.above = above;
    }
    Run!Turtle below = runThrough(walker, walker.reversedOf(up));
    if (below.climb != Climb.none && cast(int) below.index == gapOf(walker.ways) - 1) {
        ends.below = below;
    }
    return ends;
}

bool isStairTop(ref TileWalker walker, Turtle end) {
    Turtle up = upwardAt(walker, end);
    return isUpward(up) && endsAt(walker, up).below.climb == Climb.stair;
}

Turtle upwardAt(ref TileWalker walker, Turtle vertex) {
    Turtle best = vertex;
    double highest = -double.infinity;
    foreach (edge; walker.edgesAt(vertex)) {
        double height = walker.heightOf(walker.onwardOf(edge));
        if (height > highest) {
            highest = height;
            best = edge;
        }
    }
    return best;
}

void layWalkway(ref TileWalker walker, Turtle start, ref const Region kind) {
    int length = walker.cells;
    Deck deck = deckOf(start, kind);
    int from = 0;
    int to = length;
    if (isStairTop(walker, start)) {
        from = WELL;
    }
    if (isStairTop(walker, walker.onwardOf(start))) {
        to = length - WELL;
    }
    start.paint(kind.wayFloor, boxAcross(deck.up, deck.wide, near(deck.sign, 0, 0), Span(from, to - 1)));
}

struct Landing {
    Ends ends;
    Found found;
}

bool isByStoreys(Lie placed, int cells, ref const WaySettings ways) {
    double least = ways.wayStoreys[0] - ways.wayBand - STOREY_SLACK;
    double most = ways.wayStoreys[STOREYS - 1] + ways.wayBand + STOREY_SLACK + gapOf(ways);
    return higherOf(-placed.near, -placed.far) >= least * cells && lowerOf(-placed.near, -placed.far) <= most * cells;
}

bool isNearStorey(ref TileWalker walker, Turtle vertex) {
    double depth = -walker.heightOf(vertex) / walker.cells;
    double reach = walker.ways.wayBand + STOREY_SLACK;
    uint index = 0;
    while (index < STOREYS && !(fabs(depth - walker.ways.wayStoreys[index]) <= reach || fabs(depth - gapOf(walker.ways) - walker.ways.wayStoreys[index]) <= reach)) {
        index += 1;
    }
    return index < STOREYS;
}

Landing landingAt(ref TileWalker walker, Turtle up) {
    Landing landing;
    if (isNearStorey(walker, up)) {
        landing.ends = endsAt(walker, up);
        if (landing.ends.above.climb != Climb.none || landing.ends.below.climb != Climb.none || hasWalkways(walker, up, 2)) {
            landing.found = Found.some;
        }
    }
    return landing;
}

Box landingLampOf(ref const Ends ends) {
    if (ends.below.climb == Climb.stair) {
        return boxOf(Span(WELL, WELL + 1), Span(WELL, WELL + 1), Span(-1, -1));
    } else {
        return boxOf(Span(-1, 0), Span(-1, 0), Span(-1, -1));
    }
}

void eachLandingLamp(alias lay)(ref TileWalker walker, Turtle start, Turtle back) {
    Turtle[2] overs = [walker.reversedOf(start), walker.reversedOf(back)];
    foreach (up; overs) {
        if (isUpward(up)) {
            Landing landing = landingAt(walker, up);
            if (landing.found == Found.some) {
                lay(up, landingLampOf(landing.ends));
            }
        }
    }
}

bool isHungVine(Climb climb) {
    return climb == Climb.vine || climb == Climb.drop;
}

Box woundBox(Span x, Span y, Span z, Winding winding) {
    Tread across = wound(Tread(x, y), winding);
    return boxOf(across.x, across.y, z);
}

void vineTop(ref TileWalker walker, Turtle up, ref const Run!Turtle run, Material floor) {
    Flight flight = flightAt(run.bottom);
    Turtle top = flight.frame.forward(gapOf(walker.ways));
    if (top.probeHash(SitePart.edge) == up.probeHash(SitePart.edge)) {
        Span column = Span(VINE_LANDING, VINE_LANDING);
        Span post = Span(-VINE_LANDING, -VINE_LANDING);
        Span arm = Span(VINE_RISE, VINE_RISE);
        Span side = Span(VINE_LANDING - 1, VINE_LANDING - 1);
        top.fill(walker.rule.lattice.materials.vine, woundBox(column, column, Span(0, VINE_RISE - 1), flight.winding));
        top.paint(walker.rule.lattice.materials.tie, woundBox(column, column, arm, flight.winding));
        top.paint(floor, woundBox(post, side, Span(1, VINE_RISE), flight.winding));
        top.paint(floor, woundBox(Span(-VINE_LANDING + 1, VINE_LANDING), side, arm, flight.winding));
    }
}

void layLanding(ref TileWalker walker, Turtle up, ref Rule rule) {
    Landing landing = landingAt(walker, up);
    if (landing.found == Found.some) {
        Ends ends = landing.ends;
        const(Region)* kind = placeAt(up, rule).kind;
        Material floor = kind.wayFloor;
        Span layer = Span(0, 0);
        if (ends.below.climb == Climb.stair) {
            Span whole = Span(-STAIR_HALF, STAIR_HALF - 1);
            Span hole = Span(-WELL, WELL - 1);
            up.paint(floor, boxOf(Span(-STAIR_HALF, -WELL - 1), whole, layer));
            up.paint(floor, boxOf(Span(WELL, STAIR_HALF - 1), whole, layer));
            up.paint(floor, boxOf(hole, Span(-STAIR_HALF, -WELL - 1), layer));
            up.paint(floor, boxOf(hole, Span(WELL, STAIR_HALF - 1), layer));
        } else {
            int half = kind.wayLanding;
            if (ends.above.climb == Climb.vine || isHungVine(ends.below.climb)) {
                half = VINE_LANDING;
            }
            Span whole = Span(-half, half - 1);
            up.paint(floor, boxOf(whole, whole, layer));
            if (isHungVine(ends.below.climb)) {
                vineTop(walker, up, ends.below, floor);
            }
        }
    }
}

bool isBendAt(ulong seed, int z, int top) {
    return wanderAt(seed, z - 1, top) != wanderAt(seed, z, top);
}

bool isShootAt(ulong seed, int z, int top) {
    return z >= WANDER_EVERY && z < top - WANDER_EVERY && !isBendAt(seed, z, top) && !isBendAt(seed, z + 1, top) && !isBendAt(seed, z + 2, top) && unitRoll(seed ^ cast(ulong) z, SHOOT_SALT) < SHOOT_ODDS;
}

Box vineCellAt(int x, int y, int z, Winding winding) {
    return woundBox(Span(x, x), Span(y, y), Span(z, z), winding);
}

int wanderAt(ulong seed, int z, int top) {
    int segment = z / WANDER_EVERY;
    if (z < WANDER_EVERY || z >= top - WANDER_EVERY || !(unitRoll(seed ^ cast(ulong) segment, WANDER_SALT) < WANDER_ODDS)) {
        return 0;
    } else {
        return 1;
    }
}

int vineFootOf(ref const Run!Turtle run, int cells, int gap) {
    if (run.climb == Climb.drop) {
        return cast(int)(mixed(run.seed, DROP_LENGTH_SALT) % cast(ulong)(gap * cells / 2)) + 1;
    } else {
        return 1;
    }
}

void eachVineCell(alias lay)(ref const Run!Turtle run, int from, int to, int cells, int gap, Winding winding, Material vine) {
    int top = gap * cells;
    int foot = vineFootOf(run, cells, gap);
    int base = (from / cells) * cells;
    foreach (z; from .. to) {
        int at = z - base;
        if (z >= foot && z < top) {
            int x = VINE_LANDING + wanderAt(run.seed, z, top);
            lay(vine, vineCellAt(x, VINE_LANDING, at, winding));
            if (z > foot && isBendAt(run.seed, z, top)) {
                lay(vine, vineCellAt(VINE_LANDING + wanderAt(run.seed, z - 1, top), VINE_LANDING, at, winding));
            } else if (isShootAt(run.seed, z, top)) {
                lay(vine, vineCellAt(x, VINE_LANDING + 1, at, winding));
            }
        }
    }
}

void layClimb(ref TileWalker walker, ref const Run!Turtle run, Material floor) {
    Flight flight = flightAt(run.bottom);
    Turtle frame = flight.frame.forward(cast(int) run.index);
    int length = walker.cells;
    final switch (run.climb) {
        case Climb.none:
            break;
        case Climb.stair:
            Span whole = Span(0, length - 1);
            foreach (index; 0 .. WELL_TREADS) {
                Tread tread = wound(wellTreadAt(index), flight.winding);
                frame.fill(floor, boxOf(tread.x, tread.y, whole), treadRhythm(WELL_TREADS, index, cast(int) run.index * length));
            }
            frame.fill(floor, boxOf(NEWEL, NEWEL, whole));
            break;
        case Climb.vine:
        case Climb.drop:
            void lay(Material material, Box box) {
                frame.fill(material, box);
            }
            int from = cast(int) run.index * length;
            eachVineCell!lay(run, from, from + length, length, gapOf(walker.ways), flight.winding, walker.rule.lattice.materials.vine);
            break;
    }
}

void layWays(Turtle start, ref Rule rule) {
    TileWalker walker = TileWalker.make(start, rule);
    Turtle back = walker.backOf(start);
    if (isUpward(start)) {
        layLanding(walker, start, rule);
    }
    if (isUpward(back)) {
        layLanding(walker, back, rule);
    }
    void layLamp(Turtle up, Box box) {
        up.paint(rule.lattice.materials.wayLamp, box);
    }
    eachLandingLamp!layLamp(walker, start, back);
    if (isWalkway(walker, start)) {
        layWalkway(walker, start, *placeAt(start, rule).kind);
    } else {
        Run!Turtle run = runThrough(walker, start);
        if (run.climb != Climb.none) {
            layClimb(walker, run, placeAt(start, rule).kind.wayFloor);
        }
    }
}

void emitWays(Turtle start, ref Rule rule) {
    TileWalker walker = TileWalker.make(start, rule);
    void emitLamp(Turtle up, Box box) {
        up.emit(rule.lattice.materials.wayLamp, box);
    }
    eachLandingLamp!emitLamp(walker, start, walker.backOf(start));
}
