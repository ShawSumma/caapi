module plugins.lattice.ways;

import core.stdc.math : fabs;
import common.material : Material;
import common.worldgen.site : Box, Cover, SitePart, Span;
import plugins.lattice.regions : EdgeMemo, Laid;
import plugins.lattice.storeys : Climb, EDGES_AT, HeightMemo, Recalled, Run, STOREYS, WaySettings, gapOf, hasWalkways, keep, recalled, runThrough;
import plugins.lattice.tendrils : layTendrils;
import plugins.lattice.weave : HANG_CLEAR, Lattice, Region, Rule, WELL, leastWayShareOf, placeAt, shareOfWaysAt = wayShareAt;
import plugins.turtle.turtle : Axis, Flight, Found, Lie, NEWEL, Pass, Tread, Turtle, WELL_TREADS, Way, Winding, along, at, bothEnds, boxOf, boxesAround, centered, eachPaintedQuarter, flightAt, higherOf, isWellVertex, layLamp, lowerOf, mixed, reversed, riseOf, roll, treadRhythm, waysFrom, wellTreadAt, wound;

enum ulong WANDER_SALT = 0x57574E44;
enum ulong DROP_LENGTH_SALT = 0x57444C4E;
enum ulong SHOOT_SALT = 0x5753484F;
enum int STAIR_HALF = WELL + 2;
enum int VINE_LANDING = 2;
enum int VINE_RISE = 4;
enum int VINE_TURN = 2;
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
    GroundEdges climbs;

    static TileWalker make(Turtle start, ref Rule rule) {
        TileWalker made;
        made.rule = rule;
        made.rawWalks = GroundEdges(&rule.memo.rawWalks, rule.ground);
        made.walkways = GroundEdges(&rule.memo.walkways, rule.ground);
        made.climbs = GroundEdges(&rule.memo.climbs, rule.ground);
        made.ways = rule.lattice.wayRules;
        made.cells = start.edgeCells();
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
        return reversed(frame);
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

struct Ends {
    Run!Turtle above;
    Run!Turtle below;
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

bool isClimbed(ref const Ends ends) {
    return ends.above.climb != Climb.none || ends.below.climb != Climb.none;
}

bool isClimbedAt(ref TileWalker walker, Turtle vertex) {
    ulong hash = walker.vertexHashOf(vertex);
    final switch (walker.climbs.known(hash)) {
        case Laid.unknown:
            Turtle up = upwardAt(walker, vertex);
            Ends ends;
            if (isUpward(up)) {
                ends = endsAt(walker, up);
            }
            return walker.climbs.keep(hash, isClimbed(ends));
        case Laid.no:
            return false;
        case Laid.yes:
            return true;
    }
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
        if (isClimbed(landing.ends) || hasWalkways(walker, up, 1)) {
            landing.found = Found.some;
        }
    }
    return landing;
}

Box landingLampOf(ref const Ends ends) {
    if (ends.below.climb == Climb.stair) {
        return boxOf(Span(WELL, WELL + 1), Span(WELL, WELL + 1), at(-1));
    } else {
        return boxOf(centered(1), centered(1), at(-1));
    }
}

void eachLandingLamp(alias lay)(ref TileWalker walker, Turtle start, Turtle back) {
    Turtle[2] overs = [walker.reversedOf(start), walker.reversedOf(back)];
    foreach (up; overs) {
        if (isUpward(up)) {
            Landing landing = landingAt(walker, up);
            if (landing.found == Found.some && isClimbed(landing.ends)) {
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

Way sideOf(Winding winding) {
    final switch (winding) {
        case Winding.straight:
            return Way.yPlus;
        case Winding.mirrored:
            return Way.yMinus;
    }
}

ulong vineColumnHash(Turtle level, Winding winding) {
    return along(level, Way.xPlus).probeHash(SitePart.edge) ^ along(level, sideOf(winding)).probeHash(SitePart.edge);
}

bool isVineGoingOn(ref const Run!Turtle above, Turtle top, Winding winding) {
    if (above.climb != Climb.vine) {
        return false;
    } else {
        Flight next = flightAt(above.bottom);
        return vineColumnHash(next.frame, next.winding) == vineColumnHash(top, winding);
    }
}

void vineTop(ref TileWalker walker, Turtle up, ref const Ends ends, Material floor) {
    Flight flight = flightAt(ends.below.bottom);
    Turtle top = flight.frame.forward(gapOf(walker.ways));
    if (top.probeHash(SitePart.edge) == up.probeHash(SitePart.edge)) {
        Span column = at(VINE_LANDING);
        Span post = at(-VINE_LANDING);
        Span arm = at(VINE_RISE);
        Span side = at(VINE_LANDING - 1);
        top.fill(walker.rule.lattice.materials.vine, woundBox(column, column, Span(0, VINE_RISE - 1), flight.winding));
        if (!isVineGoingOn(ends.above, top, flight.winding)) {
            top.paint(walker.rule.lattice.materials.tie, woundBox(column, column, arm, flight.winding));
            top.paint(floor, woundBox(post, side, Span(1, VINE_RISE), flight.winding));
            top.paint(floor, woundBox(Span(-VINE_LANDING + 1, VINE_LANDING), side, arm, flight.winding));
        }
    }
}

void layLanding(ref TileWalker walker, Turtle up, ref Rule rule) {
    Landing landing = landingAt(walker, up);
    if (landing.found == Found.some && isClimbed(landing.ends)) {
        Ends ends = landing.ends;
        const(Region)* kind = placeAt(up, rule).kind;
        Material floor = kind.wayFloor;
        Span layer = at(0);
        if (ends.below.climb == Climb.stair) {
            if (!hasWalkways(walker, up, 1)) {
                Span whole = centered(STAIR_HALF);
                Span hole = centered(WELL);
                foreach (box; boxesAround(whole, whole, hole, hole, layer)) {
                    up.paint(floor, box);
                }
            }
        } else {
            int half = WELL;
            if (ends.above.climb == Climb.vine || isHungVine(ends.below.climb)) {
                half = VINE_LANDING;
            }
            Span whole = centered(half);
            up.paint(floor, boxOf(whole, whole, layer));
            if (isHungVine(ends.below.climb)) {
                vineTop(walker, up, ends, floor);
            }
        }
    }
}

bool isBendAt(ulong seed, int z, int top) {
    return wanderAt(seed, z - 1, top) != wanderAt(seed, z, top);
}

bool isShootAt(ulong seed, int z, int top) {
    return z >= WANDER_EVERY && z < top - WANDER_EVERY && !isBendAt(seed, z, top) && !isBendAt(seed, z + 1, top) && !isBendAt(seed, z + 2, top) && roll(seed ^ cast(ulong) z, SHOOT_SALT) < SHOOT_ODDS;
}

Box vineCellAt(int x, int y, int z, Winding winding) {
    return woundBox(at(x), at(y), at(z), winding);
}

int wanderAt(ulong seed, int z, int top) {
    int segment = z / WANDER_EVERY;
    if (z < WANDER_EVERY || z >= top - WANDER_EVERY || !(roll(seed ^ cast(ulong) segment, WANDER_SALT) < WANDER_ODDS)) {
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

struct StairFoot {
    Flight flight;
    int turned;
}

StairFoot stairFootOf(ref TileWalker walker, Turtle bottom) {
    Run!Turtle below = runThrough(walker, walker.reversedOf(bottom));
    if (isHungVine(below.climb)) {
        Flight vine = flightAt(below.bottom);
        return StairFoot(Flight(vine.frame.forward(gapOf(walker.ways)), vine.winding), VINE_TURN);
    } else {
        return StairFoot(flightAt(bottom), 0);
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
            StairFoot foot = stairFootOf(walker, run.bottom);
            frame = foot.flight.frame.forward(cast(int) run.index);
            Span whole = Span(0, length - 1);
            foreach (index; 0 .. WELL_TREADS) {
                Tread tread = wound(wellTreadAt(index), foot.flight.winding);
                frame.fill(floor, boxOf(tread.x, tread.y, whole), treadRhythm(WELL_TREADS, index, foot.turned + cast(int) run.index * length));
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

void layWays(Turtle start, ref Rule rule, Pass pass) {
    TileWalker walker = TileWalker.make(start, rule);
    Turtle back = walker.backOf(start);
    Material lamp = rule.lattice.materials.wayLamp;
    if (pass == Pass.paint && isUpward(start)) {
        layLanding(walker, start, rule);
    }
    if (pass == Pass.paint && isUpward(back)) {
        layLanding(walker, back, rule);
    }
    void layUnder(Turtle up, Box box) {
        layLamp(up, pass, lamp, box, Cover.over);
    }
    eachLandingLamp!layUnder(walker, start, back);
    ulong edge = walker.edgeHashOf(start);
    void layLand(Turtle chunk) {
        layTendrils(walker, chunk, edge, *placeAt(chunk, rule).kind, rule.lattice.materials, pass);
    }
    foreach (end; bothEnds(start)) {
        if (hasWalkways(walker, end, 1)) {
            eachPaintedQuarter!layLand(end, edge);
        }
    }
    if (pass == Pass.paint) {
        Run!Turtle run = runThrough(walker, start);
        if (run.climb != Climb.none) {
            layClimb(walker, run, placeAt(start, rule).kind.wayFloor);
        }
    }
}
