module client.sowing;

import base.maybe : Maybe;
import client.calls : SowCall, TileCalls;
import client.hosting : ensureRisingTag, probePort;
import common.graph : ParentList;
import common.view : GraphView;
import common.worldgen.horospheres : Fill, GROUND_EDGES, HorosphereId, HorosphereRef, ROOT, ensureAirSideNode, ensureNeighbors, ensureReliefAt;
import common.worldgen.plane : Plane;
import common.worldgen.structure : ClaimKey, SiteFrame, ensureSiteHash, frameOf, groundSite, moveToLevel, rootedCorner, sideAxis, siteOf;
import common.worldgen.api : Api;
import common.worldgen.site : Site, SitePart;
import geometry.honeycomb : CORNER_COUNT, Corner, Face;

enum Face ROOT_GROUND = Face.first;

struct SownGround {
    HorosphereId horosphere;
    Face label;
}

bool isUnderRootGround(ref GraphView view, uint slot) {
    return view.ensureState(slot).surface == Plane.ofFace(ROOT_GROUND);
}

bool isOverRootGround(ref GraphView view, uint slot) {
    return view.ensureState(slot).surface == -Plane.ofFace(ROOT_GROUND);
}

bool isOnRootGround(ref GraphView view, uint slot) {
    return view.isUnderRootGround(slot) || view.isOverRootGround(slot);
}

bool isOnPlane(ref GraphView view, ref const HorosphereRef near) {
    Face label = view.horospheres.labelOf(near.horosphere);
    return near.plane == Plane.ofFace(label) || near.plane == -Plane.ofFace(label);
}

Maybe!SownGround sownGroundAt(ref GraphView view, ref const SowCall call, uint slot) {
    if (!call.ground.exists) {
        if (view.isOnRootGround(slot)) {
            return Maybe!SownGround.of(SownGround(ROOT, ROOT_GROUND));
        } else {
            return Maybe!SownGround.init;
        }
    } else {
        Maybe!SownGround found;
        if (view.hasHorospheresAt(slot)) {
            foreach (ref near; view.horospheresAt(slot)) {
                if (!found.exists && call.isSownOn(view, near.horosphere) && view.isOnPlane(near)) {
                    found = Maybe!SownGround.of(SownGround(near.horosphere, view.horospheres.labelOf(near.horosphere)));
                }
            }
        } else {
            ParentList parents = view.parents(slot);
            foreach (link; parents.links[0 .. parents.count]) {
                if (!found.exists && view.hasHorospheresAt(link.slot)) {
                    foreach (ref near; view.horospheresAt(link.slot)) {
                        HorosphereRef moved = near.across(link.side);
                        if (!found.exists && call.isSownOn(view, moved.horosphere) && view.isOnPlane(moved)) {
                            found = Maybe!SownGround.of(SownGround(moved.horosphere, view.horospheres.labelOf(moved.horosphere)));
                        }
                    }
                }
            }
        }
        return found;
    }
}

uint skySlotOf(ref GraphView view, uint slot, Corner corner, SownGround on) {
    if (on.horosphere != ROOT) {
        return view.ensureAirSideNode(slot, corner, on.label);
    } else if (view.isUnderRootGround(slot)) {
        return view.ensureNeighborSlot(slot, ROOT_GROUND);
    } else {
        return slot;
    }
}

struct SownVertex {
    SiteFrame site;
    HorosphereId horosphere;
}

Maybe!SownVertex groundVertexAt(ref GraphView view, ref const SowCall call, SiteFrame vertex) {
    SiteFrame at = view.moveToLevel(vertex, 0);
    ClaimKey rooted = view.rootedCorner(at.node, at.corner).key;
    Corner corner = cast(Corner) rooted.feature;
    Maybe!SownGround on = view.sownGroundAt(call, rooted.slot);
    if (!on.exists || sideAxis(corner, on.value.label) == 3) {
        return Maybe!SownVertex.init;
    } else {
        uint sky = view.skySlotOf(rooted.slot, corner, on.value);
        return Maybe!SownVertex.of(SownVertex(groundSite(sky, corner, on.value.label), on.value.horosphere));
    }
}

bool isRolledOrigin(ref GraphView view, ref const SowCall call, uint slot, Corner corner, Face label) {
    return sideAxis(corner, label) < 3 && view.rootedCorner(slot, corner).key.slot == slot && call.isRolled(view.ensureSiteHash(groundSite(slot, corner, label), SitePart.vertex));
}

bool hasRolledVertex(ref GraphView view, ref const SowCall call, uint slot) {
    Maybe!SownGround on = view.sownGroundAt(call, slot);
    if (!on.exists) {
        return false;
    } else {
        uint index = 0;
        while (index < CORNER_COUNT && !view.isRolledOrigin(call, slot, cast(Corner) index, on.value.label)) {
            index += 1;
        }
        return index < CORNER_COUNT;
    }
}

void visitRolledVertices(alias onRoll)(ref GraphView view, ref const SowCall call, uint slot) {
    Maybe!SownGround on = view.sownGroundAt(call, slot);
    if (on.exists) {
        foreach (index; 0 .. CORNER_COUNT) {
            if (view.isRolledOrigin(call, slot, cast(Corner) index, on.value.label)) {
                onRoll(groundSite(slot, cast(Corner) index, on.value.label));
            }
        }
    }
}

bool probeSownOutranks(ref GraphView view, ref const SowCall call, SiteFrame other, ulong mine) {
    ulong theirs = view.ensureSiteHash(other, SitePart.vertex);
    return theirs > mine && call.isRolled(theirs);
}

bool probeSownOutranksAround(ref GraphView view, ref const SowCall call, SiteFrame near, ulong mine) {
    if (view.probeSownOutranks(call, near, mine)) {
        return true;
    } else {
        SiteFrame[GROUND_EDGES] around = view.ensureNeighbors(near);
        uint edge = 0;
        while (edge < GROUND_EDGES && !view.probeSownOutranks(call, around[edge], mine)) {
            edge += 1;
        }
        return edge < GROUND_EDGES;
    }
}

bool probeSownCrowded(ref GraphView view, ref const SowCall call, SiteFrame ground, ulong mine) {
    SiteFrame[GROUND_EDGES] around = view.ensureNeighbors(ground);
    uint edge = 0;
    while (edge < GROUND_EDGES && !view.probeSownOutranksAround(call, around[edge], mine)) {
        edge += 1;
    }
    return edge < GROUND_EDGES;
}

bool probeSownHeights(ref GraphView view, ref const SowCall call, SownVertex ground) {
    if (view.horospheres.fillOf(ground.horosphere) != Fill.terrain || !call.heights.isBounded()) {
        return true;
    } else if (!call.heights.admits(view.ensureReliefAt(ground.site, ground.horosphere), double.infinity)) {
        return false;
    } else {
        SiteFrame[GROUND_EDGES] around = view.ensureNeighbors(ground.site);
        uint edge = 0;
        while (edge < GROUND_EDGES && call.heights.admits(view.ensureReliefAt(around[edge], ground.horosphere), double.infinity)) {
            edge += 1;
        }
        return edge == GROUND_EDGES;
    }
}

bool probeSownBy(ref GraphView view, ref const SowCall call, ref const TileCalls calls, const(Api)* api, Site vertex, Site* seeded) {
    Maybe!SownVertex ground = view.groundVertexAt(call, frameOf(vertex));
    if (!ground.exists) {
        return false;
    } else {
        ulong hash = view.ensureSiteHash(ground.value.site, SitePart.vertex);
        Site site = siteOf(ground.value.site);
        if (!call.isRolled(hash) || view.probeSownCrowded(call, ground.value.site, hash)) {
            return false;
        } else if (call.rule !is null && !call.rule(api, site, call.ruleData.ptr)) {
            return false;
        } else if (!view.probeSownHeights(call, ground.value) || view.ensureRisingTag(site, ground.value.horosphere).exists || view.probePort(calls, api, site, ground.value.horosphere)) {
            return false;
        } else {
            *seeded = site;
            return true;
        }
    }
}

bool probeSown(ref GraphView view, ref const TileCalls calls, const(Api)* api, Site vertex, HorosphereId over, Site* seeded) {
    uint index = 0;
    while (index < calls.sowings.length && !(calls.sowings.ptr[index].isSownOn(view, over) && view.probeSownBy(calls.sowings.ptr[index], calls, api, vertex, seeded))) {
        index += 1;
    }
    return index < calls.sowings.length;
}
