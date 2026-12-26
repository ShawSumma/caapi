module plugins.canopy.canopy;

import contract.api : Api, Declare, dataOf;
import contract.binding : bound, settingsOf;
import contract.content : Content;
import contract.grounds : Below, GroundKind, HorosphereForm, Risen, typedTile;
import contract.site : Site, SitePart, Spot;
import contract.tags : KindTag, kindNamed;
import plugins.canopy.islets : Ground, groundOf, layIslet, layVertexIslet;
import plugins.canopy.limbs : limb, trunkTile, tufts;
import plugins.canopy.plan : Canopy, Islet, Joint, Materials, Root, TRUNK_TAG, Tuning, cellOf, faceIslet, faceSeat, girthAway, isletAt, jointHeight, middleOf, nearestCorner, parentOf, vertexJoint;
import plugins.canopy.ways : End, way;
import plugins.turtle.turtle : FACE_CORNERS, Turtle, backOf, cornersOf, laidFlat, mixed, probeFootHash, unitOf, upright;

enum KindTag CANOPY_TAG = kindNamed("canopy:canopy");
enum string LOOK = "base:sky";
enum string AIR = "canopy:air";
enum uint RISER_EDGES = 3;
enum uint TRUNK_EDGES = 2;
enum double ABYSS_EDGES = 1;
enum string DEPTHS = "canopy:depths";
enum double DEPTHS_EDGES = 4;
enum double DEPTHS_LOADED = 3.6;
enum double REACH_ABOVE = 70;
enum double REACH_BELOW = 20;
enum ulong WAY_ODDS_SALT = 0x5741_594F;
enum ulong JOINING_SALT = 0x4A4F_494F;
immutable Spot ARRIVAL = Spot(7.5, 0.5, 28);
immutable Spot ARRIVAL_TOWARD = Spot(12, 0.5, 28);

void resolveCanopy(const(Content)* content, ref Canopy canopy) {
    canopy.materials = content.bound!Materials("canopy:materials");
    canopy.tuning = content.settingsOf!Tuning("canopy");
}

void declareCanopy(const(Declare)* declare, Root root) {
    GroundKind kind = {tag: CANOPY_TAG, form: HorosphereForm.bare, tile: &face, data: &root, size: Root.sizeof};
    declare.horosphere(declare, &kind);
    declare.tileReach(declare, CANOPY_TAG, REACH_ABOVE, REACH_BELOW);
    declare.look(declare, CANOPY_TAG, AIR);
    declare.abyss(declare, CANOPY_TAG, ABYSS_EDGES);
    declare.under(declare, CANOPY_TAG, DEPTHS, Below.ground, DEPTHS_EDGES, DEPTHS_LOADED);
    const(Materials)* materials = &root.canopy.materials;
    GroundKind trunk = {tag: TRUNK_TAG, form: HorosphereForm.sunken, tile: &typedTile!(trunkTile, const(Materials)*), data: &materials, size: materials.sizeof, under: CANOPY_TAG};
    declare.horosphere(declare, &trunk);
}

void openCanopy(const(Declare)* declare, Turtle foot, uint edges) {
    declare.openHorosphere(declare, foot.site, CANOPY_TAG, edges);
    growTrunk(declare, laidFlat(upright(foot).forward(edges)));
}

void growTrunk(const(Declare)* declare, Turtle foot) {
    declare.openHorosphere(declare, foot.site, TRUNK_TAG, TRUNK_EDGES);
}

struct Seats {
    Turtle[FACE_CORNERS] corners;
    ulong[FACE_CORNERS] vertices;
    Islet[FACE_CORNERS] islets;
    Joint[FACE_CORNERS] joints;

    static Seats of(Turtle site, ref const Root root) {
        Seats made;
        made.corners = cornersOf(site);
        foreach (index, corner; made.corners) {
            made.vertices[index] = corner.probeHash(SitePart.vertex);
            made.islets[index] = isletAt(corner, root);
            made.joints[index] = vertexJoint(corner, made.islets[index], root);
        }
        return made;
    }

    Ground groundAt(size_t index) const {
        Turtle corner = cast(Turtle) corners[index];
        return groundOf(corner, corner.openPen(), islets[index]);
    }
}

bool isLaidFrom(Turtle corner) {
    return corner.probeHash(SitePart.face) < corner.left().probeHash(SitePart.face);
}

void face(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Root root = dataOf!Root(data);
    if (risen.hasRisen) {
        root.vertex = probeFootHash(api, *risen);
    }
    Turtle at = Turtle(api, site);
    const(Materials)* materials = &root.canopy.materials;
    Seats seats = Seats.of(at, root);
    double cell = cellOf(at);
    foreach (index; 0 .. FACE_CORNERS) {
        if (isLaidFrom(seats.corners[index])) {
            alongEdge(seats, index, cell, root);
        }
        if (seats.corners[index].probeOwns(SitePart.vertex)) {
            if (seats.islets[index].isThere()) {
                layVertexIslet(upright(seats.corners[index]), seats.groundAt(index), seats.islets[index], *materials);
            } else {
                tufts(seats.joints[index], seats.vertices[index], *materials);
            }
        }
    }
    acrossFace(seats, at.probeHash(SitePart.face), cell, root);
}

void alongEdge(ref const Seats seats, size_t index, double cell, ref const Root root) {
    const(Materials)* materials = &root.canopy.materials;
    size_t next = (index + 1) % FACE_CORNERS;
    Turtle corner = cast(Turtle) seats.corners[index];
    ulong edge = corner.probeHash(SitePart.edge);
    if (parentOf(corner) == seats.vertices[next]) {
        limb(seats.joints[next], seats.joints[index], edge, cell, *materials);
    } else if (parentOf(backOf(corner)) == seats.vertices[index]) {
        limb(seats.joints[index], seats.joints[next], edge, cell, *materials);
    }
    if (seats.islets[index].isThere() && seats.islets[next].isThere() && unitOf(edge, WAY_ODDS_SALT) < root.canopy.tuning.edgeWayOdds) {
        way(End.of(seats.groundAt(index), seats.islets[index]), End.of(seats.groundAt(next), seats.islets[next]), edge, cell, *materials);
    }
}

void acrossFace(ref const Seats seats, ulong hash, double cell, ref const Root root) {
    const(Materials)* materials = &root.canopy.materials;
    Turtle corner = cast(Turtle) seats.corners[0];
    Islet islet = faceIslet(hash, root.canopy.tuning);
    Joint joint;
    joint.seat = middleOf(corner);
    if (islet.isThere()) {
        joint.seat = faceSeat(corner, islet);
    }
    uint nearest = nearestCorner(seats.joints, seats.vertices);
    joint.away = joint.seat.fromFoot();
    joint.girth = girthAway(joint.away + corner.edgeCells(), corner.edgeCells());
    joint.height = jointHeight(corner, islet, hash);
    limb(seats.joints[nearest], joint, hash, cell, *materials);
    if (!islet.isThere()) {
        tufts(joint, hash, *materials);
    } else {
        Ground ground = groundOf(corner, joint.seat, islet);
        layIslet(ground, islet, *materials);
        End middle = End.of(ground, islet);
        ulong first = ulong.max;
        foreach (index; 0 .. FACE_CORNERS) {
            if (seats.islets[index].isThere() && mixed(seats.vertices[index], JOINING_SALT) < first) {
                first = mixed(seats.vertices[index], JOINING_SALT);
            }
        }
        foreach (index; 0 .. FACE_CORNERS) {
            ulong pair = seats.vertices[index] ^ hash;
            if (seats.islets[index].isThere() && (mixed(seats.vertices[index], JOINING_SALT) == first || unitOf(pair, WAY_ODDS_SALT) < root.canopy.tuning.wayOdds)) {
                way(middle, End.of(seats.groundAt(index), seats.islets[index]), pair, cell, *materials);
            }
        }
    }
}
