module plugins.canopy.canopy;

import core.stdc.math : atan2, atanh, ceil, sqrt;
import common.material : Material;
import common.worldgen.site : Limb, SitePart, Span;
import common.worldgen.tags : KindTag, RoomTag, kindTag, roomTag;
import plugins.canopy.islets : Ground, groundOf, layIslet, layVertexIslet;
import plugins.canopy.limbs : limb;
import plugins.canopy.plan : Canopy, Islet, Materials, cellOf, faceIslet, faceSeat, isBearing, isletJoint, trunkJoint, vertexIslet;
import plugins.canopy.ways : End, way;
import plugins.turtle.turtle : CORNER_WAYS, DEGREES_PER_RADIAN, Drawing, FACE_CORNERS, QUARTER_TURN, Rows, Turtle, aroundCorner, cornersOf, ringRows, roll, upright;

struct IslandTree {
}

struct AmongIslands {
}

enum KindTag CANOPY = kindTag!IslandTree;
enum RoomTag CANOPY_AREA = roomTag!AmongIslands;
enum double VINE_AHEAD = 4;
enum double VINE_AWAY = 10;
enum double VINE_GIRTH = 1.6;
enum double VINE_PIECE = 2;
enum double VINE_OVERLAP = 0.3;
enum double VINE_BURIED = 1;
enum int OPEN_HEADWAY = 5;
enum double OPEN_OUT = 9;
enum double OPEN_RADIUS = 2.2;
enum ulong WAY_ODDS_SALT = 0x5741_594F;

void growTier(Turtle flat, ref const Islet deck, int tier, ref const Canopy canopy) {
    layVertexIslet(upright(flat), groundOf(flat, flat.openPen(), deck), deck, canopy.materials);
    Turtle[CORNER_WAYS] ways = aroundCorner(flat);
    foreach (uint index, heading; ways) {
        if (isBearing(tier, index)) {
            vertexLimb(heading, deck, canopy.materials);
        }
        faceLimb(withinOneNode(heading), deck, canopy);
    }
    foreach (uint index, heading; ways) {
        if (isBearing(tier, index)) {
            vertexWay(heading, deck, canopy.materials);
        }
        faceWays(withinOneNode(heading), deck, isBearing(tier, index), canopy);
    }
}

Ground deckGround(Turtle corner, ref const Islet deck) {
    return groundOf(corner, corner.openPen(), deck);
}

void vertexLimb(Turtle heading, ref const Islet deck, ref const Materials materials) {
    Turtle there = heading.forward(1);
    Islet islet = vertexIslet(there.probeHash(SitePart.vertex), deck);
    layVertexIslet(upright(there.rebased()), groundOf(there, there.openPen(), islet), islet, materials);
    limb(trunkJoint(heading, deck), isletJoint(there, there.openPen(), islet), islet.hash, cellOf(heading), materials);
}

void vertexWay(Turtle heading, ref const Islet deck, ref const Materials materials) {
    Turtle there = heading.forward(1);
    Islet islet = vertexIslet(there.probeHash(SitePart.vertex), deck);
    way(End.of(deckGround(heading, deck), deck), End.of(groundOf(there, there.openPen(), islet), islet), heading.probeHash(SitePart.edge), cellOf(heading), materials);
}

Turtle steppedBack(Turtle at) {
    return at.forward(1).rebased().forward(-1).rebased();
}

Turtle withinOneNode(Turtle heading) {
    return steppedBack(steppedBack(heading).right()).left();
}

void faceLimb(Turtle corner, ref const Islet deck, ref const Canopy canopy) {
    Islet islet = faceIslet(corner.probeHash(SitePart.face), deck, canopy.tuning);
    if (islet.isThere()) {
        Drawing seat = faceSeat(corner, islet);
        layIslet(groundOf(corner, seat, islet), islet, canopy.materials);
        limb(trunkJoint(corner, deck), isletJoint(corner, seat, islet), islet.hash, cellOf(corner), canopy.materials);
    }
}

void faceWays(Turtle corner, ref const Islet deck, bool isAhead, ref const Canopy canopy) {
    Islet islet = faceIslet(corner.probeHash(SitePart.face), deck, canopy.tuning);
    if (islet.isThere()) {
        End middle = End.of(groundOf(corner, faceSeat(corner, islet), islet), islet);
        double cell = cellOf(corner);
        way(End.of(deckGround(corner, deck), deck), middle, islet.hash, cell, canopy.materials);
        Turtle[FACE_CORNERS] corners = cornersOf(corner);
        Turtle bearing = corners[FACE_CORNERS - 1];
        if (isAhead) {
            bearing = corners[1];
        }
        Islet beside = vertexIslet(bearing.probeHash(SitePart.vertex), deck);
        ulong pair = beside.hash ^ islet.hash;
        if (roll(pair, WAY_ODDS_SALT) < canopy.tuning.wayOdds) {
            way(middle, End.of(groundOf(bearing, bearing.openPen(), beside), beside), pair, cell, canopy.materials);
        }
    }
}

struct BesideTrunk {
    Drawing axis;
    double away;

    static BesideTrunk of(Turtle trunk) {
        double ahead = trunk.gridKlein(VINE_AHEAD);
        double aside = trunk.gridKlein(VINE_AWAY);
        return BesideTrunk(trunk.openPen().roll(vineTurn()), atanh(sqrt(ahead * ahead + aside * aside)) / cellOf(trunk));
    }

    Drawing at(double height) const {
        return axis.forward(height).turn(QUARTER_TURN, 0).forward(away).turn(-QUARTER_TURN, 0);
    }

    void column(Material material, double from, double to, double radius, double overlap) const {
        uint pieces = cast(uint) ceil((to - from) / VINE_PIECE);
        double piece = (to - from) / pieces;
        foreach (index; 0 .. pieces) {
            at(from + index * piece).disc(material, piece + overlap, radius, radius, Limb.built);
        }
    }
}

double vineTurn() {
    return -atan2(VINE_AWAY, VINE_AHEAD) * DEGREES_PER_RADIAN;
}

void openedOver(Turtle trunk, double girth, ref const Islet deck) {
    Rows rows = ringRows(trunk.column(), girth, OPEN_OUT);
    trunk.paintRows(Material.none, rows, Span(deck.top + 1, deck.top + OPEN_HEADWAY));
}

void climbingVine(Turtle trunk, double from, Material vine) {
    BesideTrunk beside = BesideTrunk.of(trunk);
    double edge = trunk.edgeCells();
    double start = 0;
    if (from > 0) {
        start = from - VINE_BURIED;
    }
    beside.column(Material.none, from, edge, OPEN_RADIUS, 0);
    beside.column(vine, start, edge, VINE_GIRTH, VINE_OVERLAP);
}
