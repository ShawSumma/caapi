module client.sowing;

import base.array : Array;
import base.maybe : Maybe;
import base.splitmix : SplitMix, unitOf;
import client.structures : ensureRisingTag, probePort;
import client.tiles : TileCalls;
import common.graph : ParentList;
import common.view : GraphView;
import common.worldgen.horospheres : Fill, HorosphereId, HorosphereRef, ROOT, ensureAirSideNode, ensureNeighbors, ensureReliefAt;
import common.worldgen.plane : Plane;
import common.worldgen.structure : ClaimKey, SiteFrame, ensureSiteHash, frameOf, groundSite, moveToLevel, rootedCorner, sideAxis, siteOf;
import geometry.honeycomb : CORNER_COUNT, Corner, Face;
import plugins.api.api : Api, Heights, KindTag, Site, SitePart, SowRule, Structure;

enum ulong SOW_SALT = 0x534F_574E_5F31;

struct SowCall {
    double odds = 0;
    Heights heights;
    SowRule rule;
    Array!ubyte ruleData;
    Structure structure;
    Array!ubyte data;
    KindTag ground;

    bool isRolled(ulong vertex) const {
        return unitOf(SplitMix(vertex ^ SOW_SALT).next()) < odds;
    }

    bool isSownOn(ref const GraphView view, HorosphereId over) const {
        if (ground.exists) {
            return over != ROOT && view.horospheres.tagOf(over) == ground;
        } else {
            return over == ROOT;
        }
    }

    void release() {
        ruleData.release();
        data.release();
    }
}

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
        if (view.hasHorospheresAt(slot)) {
            foreach (ref near; view.horospheresAt(slot)) {
                if (call.isSownOn(view, near.horosphere) && view.isOnPlane(near)) {
                    return Maybe!SownGround.of(SownGround(near.horosphere, view.horospheres.labelOf(near.horosphere)));
                }
            }
        } else {
            ParentList parents = view.parents(slot);
            foreach (link; parents.links[0 .. parents.count]) {
                if (view.hasHorospheresAt(link.slot)) {
                    foreach (ref near; view.horospheresAt(link.slot)) {
                        HorosphereRef moved = near.across(link.side);
                        if (call.isSownOn(view, moved.horosphere) && view.isOnPlane(moved)) {
                            return Maybe!SownGround.of(SownGround(moved.horosphere, view.horospheres.labelOf(moved.horosphere)));
                        }
                    }
                }
            }
        }
        return Maybe!SownGround.init;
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
        foreach (beyond; view.ensureNeighbors(near)) {
            if (view.probeSownOutranks(call, beyond, mine)) {
                return true;
            }
        }
        return false;
    }
}

bool probeSownCrowded(ref GraphView view, ref const SowCall call, SiteFrame ground, ulong mine) {
    foreach (near; view.ensureNeighbors(ground)) {
        if (view.probeSownOutranksAround(call, near, mine)) {
            return true;
        }
    }
    return false;
}

bool probeSownHeights(ref GraphView view, ref const SowCall call, SownVertex ground) {
    if (ground.horosphere != ROOT || view.horospheres.fillOf(ROOT) != Fill.terrain || !call.heights.isBounded()) {
        return true;
    } else if (!call.heights.admits(view.ensureReliefAt(ground.site, ROOT), double.infinity)) {
        return false;
    } else {
        foreach (neighbor; view.ensureNeighbors(ground.site)) {
            if (!call.heights.admits(view.ensureReliefAt(neighbor, ROOT), double.infinity)) {
                return false;
            }
        }
        return true;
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
