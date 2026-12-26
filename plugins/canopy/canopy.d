module plugins.canopy.canopy;

import core.stdc.math : atan2, atanh, ceil, sqrt;
import contract.api : Api, Declare;
import contract.binding : bound, settingsOf;
import contract.content : Content, stateOf;
import contract.grounds : GroundKind, HorosphereForm, Risen, typedTile;
import contract.material : Material;
import contract.sights : Sighting;
import contract.site : Limb, Site, SitePart, Spot;
import contract.tags : KindTag, RoomTag, kindNamed, tagNamed;
import contract.trees : GreatTree;
import plugins.canopy.islets : Ground, groundOf, layIslet, layVertexIslet;
import plugins.canopy.limbs : limb;
import plugins.canopy.plan : Canopy, Islet, Materials, Tuning, cellOf, deckIslet, faceIslet, faceSeat, firstTier, heightOf, isBearing, isTier, isletJoint, lastTier, trunkJoint, vertexIslet;
import plugins.canopy.ways : End, way;
import plugins.tree.tree : Growth, TREE_HEIGHTS, Trunk, growthOf, segment, segmentAbove, treeOf;
import plugins.turtle.turtle : CORNER_WAYS, DEGREES_PER_RADIAN, Drawing, FACE_CORNERS, FULL_TURN, QUARTER_TURN, Turtle, aroundCorner, cornersOf, higherOf, laidFlat, unitOf, upright;

enum string CANOPY_KIND = "canopy:tree";
enum KindTag CANOPY_TAG = kindNamed(CANOPY_KIND);
enum uint CANOPY_AREA = tagNamed("canopy:canopy-area");
enum double CROWN_EDGES = 1.13;
enum int ROOM_UNDER = 16;
enum int ROOM_OVER = 8;
enum double VINE_AWAY = 7;
enum double VINE_ASIDE = 3;
enum double VINE_GIRTH = 1.2;
enum double VINE_PIECE = 2;
enum double VINE_OVERLAP = 0.3;
enum double VINE_SHAFT = 2.4;
enum double VINE_LIP = 5;
enum double VINE_BURIED = 1;
enum double VINE_HEADWAY = 5;
enum double VINE_CLEARED = 4;
enum uint OPEN_COLUMNS = 14;
enum double OPEN_AWAY = 6.8;
enum double OPEN_RADIUS = 2.2;
enum ulong WAY_ODDS_SALT = 0x5741_594F;
enum float ARRIVAL_OUT = 7.5f;
enum float ARRIVAL_TOWARD = 12;
enum int ARRIVAL_OVER = 4;

void resolveCanopy(const(Content)* content, ref Canopy canopy) {
    canopy.materials = content.bound!Materials("canopy:materials");
    canopy.tuning = content.settingsOf!Tuning("canopy");
    canopy.tree = treeOf(content);
}

void declareCanopyTree(const(Declare)* declare, double odds, const(Canopy)* canopy) {
    GroundKind kind = {tag: CANOPY_TAG, form: HorosphereForm.upright, odds: odds, tile: &typedTile!(canopyTile, const(Canopy)*), data: &canopy, size: canopy.sizeof, crownEdges: CROWN_EDGES};
    declare.horosphere(declare, &kind);
    declare.heights(declare, CANOPY_TAG, TREE_HEIGHTS);
}

void canopyTile(const(Api)* api, Site base, ref const Risen risen, ref const(Canopy*) canopy) {
    Turtle trunk = Turtle(api, base);
    double edge = trunk.edgeCells();
    Growth growth = growthOf(api, risen, &canopy.tree);
    int first = firstTier(growth, edge);
    int last = lastTier(growth, edge);
    GreatTree shape = canopy.tree;
    if (risen.segment >= first - 1 && risen.segment <= last) {
        shape.limbs.items[1].count = 0;
        shape.splits = 0;
    }
    segment(trunk, risen.segment, Growth(growth.tree, growth.ground, &shape), Trunk.bare, 0, null);
    Turtle flat = laidFlat(trunk);
    Islet deck;
    if (isTier(growth, risen.segment, edge)) {
        deck = deckIslet(flat.probeHash(SitePart.vertex));
        openedOver(trunk, flat, deck);
        growTier(flat, deck, risen.segment, *canopy);
    }
    if (risen.segment >= segmentAbove(growth, edge) && risen.segment <= last) {
        double from = higherOf(0.0, growth.ground - risen.segment * edge);
        climbingVine(trunk, flat, deck, from, risen.segment == last, canopy.materials);
    }
}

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
        if (unitOf(pair, WAY_ODDS_SALT) < canopy.tuning.wayOdds) {
            way(middle, End.of(groundOf(bearing, bearing.openPen(), beside), beside), pair, cell, canopy.materials);
        }
    }
}

struct BesideTrunk {
    Drawing axis;
    double away;

    static BesideTrunk of(Turtle trunk) {
        double ahead = trunk.gridKlein(VINE_ASIDE);
        double out_ = trunk.gridKlein(VINE_AWAY);
        return BesideTrunk(trunk.openPen().roll(-atan2(out_, ahead) * DEGREES_PER_RADIAN), atanh(sqrt(ahead * ahead + out_ * out_)) / cellOf(trunk));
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

void openedOver(Turtle trunk, Turtle flat, ref const Islet deck) {
    double top = heightOf(flat, deck.top + 1);
    foreach (index; 0 .. OPEN_COLUMNS) {
        BesideTrunk(trunk.openPen().roll(index * FULL_TURN / OPEN_COLUMNS), OPEN_AWAY).column(Material.none, top, top + VINE_HEADWAY, OPEN_RADIUS, 0);
    }
}

void climbingVine(Turtle trunk, Turtle flat, ref const Islet deck, double from, bool isTopmost, ref const Materials materials) {
    BesideTrunk beside = BesideTrunk.of(trunk);
    double edge = trunk.edgeCells();
    double end = edge;
    if (!deck.isThere()) {
        if (from + VINE_BURIED < edge) {
            beside.column(Material.none, from + VINE_BURIED, edge, VINE_SHAFT, 0);
        }
    } else {
        double top = heightOf(flat, deck.top + 1);
        beside.column(Material.none, top, top + VINE_HEADWAY, VINE_CLEARED, 0);
        if (isTopmost) {
            end = top + 1;
        } else {
            beside.column(Material.none, top + VINE_HEADWAY, edge, VINE_SHAFT, 0);
        }
        if (top - VINE_LIP > 0) {
            beside.column(Material.none, 0, top - VINE_LIP, VINE_SHAFT, 0);
        }
    }
    double start = 0;
    if (from > 0) {
        start = from - VINE_BURIED;
    }
    beside.column(materials.vine, start, end, VINE_GIRTH, VINE_OVERLAP);
}

Sighting arrivalOver(Turtle vertex, ref const Canopy canopy) {
    int edge = vertex.edgeCells();
    Growth growth = Growth(vertex.probeHash(SitePart.vertex), cast(int) ceil(vertex.probeRelief()), &canopy.tree);
    Turtle trunk = upright(vertex).forward(firstTier(growth, edge)).rebased();
    float stand = deckIslet(laidFlat(trunk).probeHash(SitePart.vertex)).top + ARRIVAL_OVER;
    return Sighting(trunk.site, Spot(ARRIVAL_OUT, 0.5f, stand), Spot(ARRIVAL_TOWARD, 0.5f, stand));
}

RoomTag canopyRoom(const(Api)* api, Site site, const(Risen)* risen, Spot at, const(void)* state, void* memo) {
    const(Canopy)* canopy = &stateOf!Canopy(state);
    double edge = Turtle(api, site).edgeCells();
    Growth growth = growthOf(api, *risen, &canopy.tree);
    int tier = risen.segment;
    if (isTier(growth, tier, edge) || (isTier(growth, tier + 1, edge) && at.z > edge - ROOM_UNDER) || (isTier(growth, tier - 1, edge) && at.z < ROOM_OVER)) {
        return RoomTag.of(CANOPY_AREA);
    } else {
        return RoomTag.init;
    }
}
