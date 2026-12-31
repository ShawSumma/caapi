module plugins.worlds.trails;

import core.stdc.math : fabs, floor, sin, sqrt;
import common.material : Material;
import common.worldgen.site : Box, SitePart, Span, Turn;
import common.worldgen.tags : KindTag;
import caves = plugins.caves.graph;
import plugins.circuits.circuits : Within;
import plugins.circuits.standing : StandingCircuit;
import plugins.grounds.tags : BACKROOMS, CITY, TREE;
import plugins.lattice.tags : MAZE;
import plugins.library.tags : LIBRARY;
import plugins.turtle.turtle : CORNER_WAYS, Drawing, Lie, PI, QUARTER_TURN, Turtle, at, boxOf, higherOf, isWellGround, lowerOf, negated, reversed, roll;
import plugins.worlds.finds : Find, housedUnder;
import plugins.worlds.homesteads : Homestead, hasHatch, homesteadAt, isLevel, isPalaceFace;
import plugins.worlds.tuning : Land;

enum uint TRAIL_STEPS = 3;
enum uint MOST_REACHED = 64;
enum int TRAIL_SHORT = 7;
enum int TRAIL_MOUTH = 12;
enum int TRAIL_HALF = 2;
enum int TRAIL_DEEP = 3;
enum int TRAIL_OVER = 4;
enum double TRAIL_SPAN = 6;
enum double BEND_RADIUS = 12;
enum double WANDER = 1.5;
enum ulong WANDER_SALT = 0x5741_4E44;
enum uint LAND_PASSES = 3;
enum double MOSTLY_UP = 80;
enum ulong COUNTER_SALT = 0x434F_554E;
enum int COUNTER_OPEN = 1;
enum int COUNTER_DEEP = 5;
enum int COUNTER_ASIDE = 6;

Box roadBox(Span across, Span height, Span along, Turn up, int sign) {
    Span z = height;
    if (sign < 0) {
        z = negated(height);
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

enum uint AHEAD = 0;
enum uint TOWARD_PLUS = 2;
enum uint TOWARD_MINUS = 3;

Turtle[CORNER_WAYS] groundWaysOf(Turtle heading) {
    Turtle back = reversed(heading);
    if (upOf(heading) == Turn.pitchUp) {
        return [heading, back, heading.right(), heading.left()];
    } else {
        return [heading, back, heading.pitchUp(), heading.pitchDown()];
    }
}

struct Reached {
    Turtle at;
    Turtle leaving;
    ulong vertex;
    uint from;
    uint steps;
}

struct Spreading {
    Reached[MOST_REACHED] places;
    uint count;

    bool has(ulong vertex) const {
        uint index = 0;
        while (index < count && places[index].vertex != vertex) {
            index += 1;
        }
        return index < count;
    }

    void begin(Turtle heading) {
        places[0] = Reached(heading, heading, heading.probeHash(SitePart.vertex));
        count = 1;
    }

    void add(Onward onward, uint from) {
        if (count < MOST_REACHED) {
            places[count] = Reached(onward.way.forward(1), onward.way, onward.vertex, from, places[from].steps + 1);
            count += 1;
        }
    }
}

struct Onward {
    Turtle way;
    ulong vertex;
}

Onward[CORNER_WAYS] onwardsOf(Turtle at) {
    Onward[CORNER_WAYS] made;
    foreach (index, way; groundWaysOf(at)) {
        Onward next = Onward(way, way.forward(1).probeHash(SitePart.vertex));
        size_t slot = index;
        while (slot > 0 && made[slot - 1].vertex > next.vertex) {
            made[slot] = made[slot - 1];
            slot -= 1;
        }
        made[slot] = next;
    }
    return made;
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

bool isStandingFoot(Turtle ground) {
    KindTag risen = ground.probeRising();
    return risen == CITY || risen == BACKROOMS || risen == LIBRARY || risen == TREE || (risen == MAZE && isWellGround(ground.probeRelief()));
}

bool isHatchAt(Turtle ground, ref const Land land) {
    if (!hasHatch(ground, land)) {
        return false;
    } else {
        caves.Memo memo;
        caves.Bed bed = caves.Bed.ofSurface(&land.root, &memo);
        return housedUnder(ground, bed, land.worlds.finds).find == Find.bunker;
    }
}

bool isTrailStart(Turtle at, ulong vertex, ref const Land land) {
    Turtle ground = groundAlong(at);
    return isMouthAt(at, vertex, land.root) || isStandingFoot(ground) || isHatchAt(ground, land);
}

bool isTrailGoal(Turtle at, ulong vertex, ref const Land land) {
    Turtle ground = groundAlong(at);
    return isTrailStart(at, vertex, land) || (ground.probePort() && isWellGround(ground.probeRelief())) || homesteadAt(ground.pitchUp(), land) != Homestead.none;
}

struct Trail {
    Turtle[TRAIL_STEPS] ways;
    ulong[TRAIL_STEPS + 1] vertices;
    uint edges;
}

Trail trailTo(ref const Spreading spread, uint last) {
    Trail made;
    made.edges = spread.places[last].steps;
    uint at = last;
    foreach_reverse (edge; 0 .. made.edges) {
        made.ways[edge] = spread.places[at].leaving;
        made.vertices[edge + 1] = spread.places[at].vertex;
        at = spread.places[at].from;
    }
    made.vertices[0] = spread.places[0].vertex;
    return made;
}

Trail trailFrom(Turtle start, ref const Land land) {
    Spreading spread;
    spread.begin(start);
    Trail found;
    uint next = 0;
    while (next < spread.count && found.edges == 0) {
        if (spread.places[next].steps < TRAIL_STEPS) {
            foreach (onward; onwardsOf(spread.places[next].at)) {
                if (found.edges == 0 && !spread.has(onward.vertex) && canCarryTrail(onward.way, land)) {
                    spread.add(onward, next);
                    if (isTrailGoal(onward.way.forward(1), onward.vertex, land)) {
                        found = trailTo(spread, spread.count - 1);
                    }
                }
            }
        }
        next += 1;
    }
    return found;
}

Spreading spreadAround(Turtle start) {
    Spreading spread;
    spread.begin(start);
    uint next = 0;
    while (next < spread.count) {
        if (spread.places[next].steps < TRAIL_STEPS) {
            foreach (onward; onwardsOf(spread.places[next].at)) {
                if (!spread.has(onward.vertex)) {
                    spread.add(onward, next);
                }
            }
        }
        next += 1;
    }
    return spread;
}

void trailAlong(Turtle start, Lie lie, ref const Land land) {
    if (isLevel(lie.near) && isLevel(lie.far) && canCarryTrail(start, land)) {
        ulong first = start.probeHash(SitePart.vertex);
        ulong second = start.forward(1).probeHash(SitePart.vertex);
        Spreading around = spreadAround(start);
        foreach (ref place; around.places[0 .. around.count]) {
            if (isTrailStart(place.at, place.vertex, land)) {
                Trail trail = trailFrom(place.at, land);
                foreach (edge; 0 .. trail.edges) {
                    if (isAlong(trail, edge, first, second) || isAlong(trail, edge, second, first)) {
                        paintTrail(trail, edge, land);
                    }
                }
            }
        }
    }
}

bool isAlong(ref const Trail trail, uint edge, ulong first, ulong second) {
    return trail.vertices[edge] == first && trail.vertices[edge + 1] == second;
}

bool isTrailGround(double relief) {
    return relief > -TRAIL_SPAN && relief < TRAIL_SPAN;
}

bool canCarryTrail(Turtle from, ref const Land land) {
    return isTrailGround(from.probeRelief()) && isTrailGround(from.forward(1).probeRelief()) && !isBesidePalace(from, land);
}

Drawing skywardFrom(Drawing pen, Skyward sky) {
    if (sky.up == Turn.pitchUp) {
        return pen.turn(0, sky.sign * QUARTER_TURN);
    } else {
        return pen.turn(sky.sign * QUARTER_TURN, 0);
    }
}

Drawing asideFrom(Drawing pen, Skyward sky, double across) {
    if (sky.up == Turn.pitchUp) {
        return pen.turn(QUARTER_TURN, 0).forward(across).turn(-QUARTER_TURN, 0);
    } else {
        return pen.turn(0, QUARTER_TURN).forward(across).turn(0, -QUARTER_TURN);
    }
}

int landAlong(Turtle from, Skyward sky, int cell, double across) {
    Drawing rising = skywardFrom(asideFrom(from.openPen().forward(cell + 0.5), sky, across), sky);
    double height = 0;
    foreach (_; 0 .. LAND_PASSES) {
        height -= rising.forward(height).overLand();
    }
    return cast(int) floor(height);
}

struct Plinth {
    Turtle from;
    Skyward sky;
    int cell;
    int foot;
    Within size;

    Box boxAt(Span along, Span up, Span deep) const {
        return roadBox(Span(COUNTER_ASIDE + along.low, COUNTER_ASIDE + along.high), Span(foot + up.low, foot + up.high), Span(cell + deep.low, cell + deep.high), sky.up, sky.sign);
    }

    void lay(Material material, Span along, Span up, Span deep) const {
        from.paint(material, boxAt(along, up, deep));
    }
}

Plinth plinthAt(Turtle from, Skyward sky, ref const Land land) {
    Within size = land.worlds.fixtures.counter.size;
    int cell = from.edgeCells() / 2;
    return Plinth(from, sky, cell, landAlong(from, sky, cell + size.deep / 2, COUNTER_ASIDE + size.along / 2) + 1, size);
}

bool isWithinColumn(ref const Plinth plinth) {
    Span column = plinth.from.column();
    return plinth.foot - COUNTER_DEEP >= column.low && plinth.foot + plinth.size.up + COUNTER_OPEN <= column.high && COUNTER_ASIDE + plinth.size.along <= column.high;
}

void layCounter(ref const Plinth plinth, ref const Land land) {
    const(StandingCircuit)* counter = land.worlds.fixtures.counter;
    Within size = counter.size;
    Span along = Span(-1, size.along);
    Span deep = Span(0, size.deep - 1);
    plinth.lay(Material.none, along, Span(0, size.up + COUNTER_OPEN), deep);
    plinth.lay(land.worlds.fixtures.cairn, along, Span(-COUNTER_DEEP, -1), deep);
    foreach (ref part; counter.parts.slice()) {
        plinth.lay(part.material, at(part.at.along), at(part.at.up), at(part.at.deep));
    }
    plinth.lay(land.worlds.fixtures.counterNotice, at(size.along), at(0), at(0));
}

int sideToward(Turtle heading, ulong vertex) {
    Turtle[CORNER_WAYS] ways = groundWaysOf(heading);
    if (ways[TOWARD_PLUS].forward(1).probeHash(SitePart.vertex) == vertex) {
        return 1;
    } else if (ways[TOWARD_MINUS].forward(1).probeHash(SitePart.vertex) == vertex) {
        return -1;
    } else {
        return 0;
    }
}

double bentBy(double away) {
    if (away < BEND_RADIUS) {
        return BEND_RADIUS - sqrt(BEND_RADIUS * BEND_RADIUS - (BEND_RADIUS - away) * (BEND_RADIUS - away));
    } else {
        return 0;
    }
}

struct Course {
    int from;
    int to;
    double wander = 0;
    int cells;

    double acrossAt(double along) const {
        return from * bentBy(along) + to * bentBy(cells - along) + wander * sin(2 * PI * along / cells);
    }

    bool isOn(double along) const {
        return (from == 0 || bentBy(along) <= along + 1) && (to == 0 || bentBy(cells - along) <= cells - along + 1);
    }
}

int shortOf(Turtle at, ulong vertex, ref const Land land) {
    if (isMouthAt(at, vertex, land.root)) {
        return TRAIL_MOUTH;
    } else {
        return TRAIL_SHORT;
    }
}

void paintTrail(ref const Trail trail, uint edge, ref const Land land) {
    Turtle from = trail.ways[edge];
    Turtle to = from.forward(1);
    int length = from.edgeCells();
    ulong hash = from.probeHash(SitePart.edge);
    Course course = Course(0, 0, 0, length);
    int low = 0;
    int high = length - 1;
    if (edge == 0) {
        low = shortOf(from, trail.vertices[0], land);
    } else {
        course.from = sideToward(from, trail.vertices[edge - 1]);
    }
    if (edge + 1 == trail.edges) {
        high -= shortOf(to, trail.vertices[edge + 1], land);
    } else {
        course.to = sideToward(to, trail.vertices[edge + 2]);
    }
    course.wander = WANDER * (2 * roll(hash, WANDER_SALT) - 1);
    Skyward sky = skywardOf(from);
    foreach (cell; low .. high + 1) {
        double along = cell + 0.5;
        if (course.isOn(along)) {
            double across = course.acrossAt(along);
            int middle = cast(int) floor(across + 0.5);
            int ground = landAlong(from, sky, cell, across);
            Span column = from.column();
            Span height = Span(higherOf(ground - TRAIL_DEEP, column.low), lowerOf(ground + TRAIL_OVER, column.high));
            if (height.low <= height.high) {
                from.replace(land.worlds.fixtures.trail, roadBox(Span(middle - TRAIL_HALF, middle + TRAIL_HALF - 1), height, at(cell), sky.up, sky.sign));
            }
        }
    }
    if (edge + 1 == trail.edges && roll(trail.vertices[edge + 1], COUNTER_SALT) < land.worlds.tuning.counterOdds) {
        Plinth plinth = plinthAt(from, sky, land);
        if (isWithinColumn(plinth)) {
            layCounter(plinth, land);
        }
    }
}

Turtle groundAlong(Turtle start) {
    Turtle ground = start;
    while (!(ground.pitchUp().openPen().rise() > MOSTLY_UP)) {
        ground = ground.rollRight();
    }
    return ground;
}

bool isBesidePalace(Turtle start, ref const Land land) {
    Turtle ground = groundAlong(start);
    return isPalaceFace(ground, land) || isPalaceFace(ground.left(), land);
}
