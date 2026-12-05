module client.sowing;

import base.array : Array;
import base.maybe : Maybe;
import base.splitmix : SplitMix, unitOf;
import client.structures : ensureRisingTag, probePort;
import client.tiles : TileCalls;
import common.view : GraphView;
import common.worldgen.horospheres : Fill, ROOT, ensureNeighbors, ensureReliefAt;
import common.worldgen.plane : Plane;
import common.worldgen.structure : ClaimKey, SiteFrame, ensureSiteHash, frameOf, groundSite, moveToLevel, rootedCorner, sideAxis, siteOf;
import geometry.honeycomb : CORNER_COUNT, Corner, Face;
import plugins.api.api : Api, Heights, Site, SitePart, SowRule, Structure;

enum ulong SOW_SALT = 0x534F_574E_5F31;

struct SowCall {
    double odds = 0;
    Heights heights;
    SowRule rule;
    Array!ubyte ruleData;
    Structure structure;
    Array!ubyte data;

    bool exists() const {
        return structure !is null;
    }

    bool isRolled(ulong vertex) const {
        return unitOf(SplitMix(vertex ^ SOW_SALT).next()) < odds;
    }

    void release() {
        ruleData.release();
        data.release();
    }
}

enum Face ROOT_GROUND = Face.first;

bool isUnderRootGround(ref GraphView view, uint slot) {
    return view.ensureState(slot).surface == Plane.ofFace(ROOT_GROUND);
}

bool isOverRootGround(ref GraphView view, uint slot) {
    return view.ensureState(slot).surface == -Plane.ofFace(ROOT_GROUND);
}

bool isOnRootGround(ref GraphView view, uint slot) {
    return view.isUnderRootGround(slot) || view.isOverRootGround(slot);
}

Maybe!SiteFrame groundVertexAt(ref GraphView view, SiteFrame vertex) {
    SiteFrame at = view.moveToLevel(vertex, 0);
    ClaimKey rooted = view.rootedCorner(at.node, at.corner).key;
    Corner corner = cast(Corner) rooted.feature;
    if (sideAxis(corner, ROOT_GROUND) == 3 || !view.isOnRootGround(rooted.slot)) {
        return Maybe!SiteFrame.init;
    } else {
        uint sky = rooted.slot;
        if (view.isUnderRootGround(sky)) {
            sky = view.ensureNeighborSlot(sky, ROOT_GROUND);
        }
        return Maybe!SiteFrame.of(groundSite(sky, corner, ROOT_GROUND));
    }
}

bool isRolledOrigin(ref GraphView view, ref const SowCall call, uint slot, Corner corner) {
    return sideAxis(corner, ROOT_GROUND) < 3 && view.rootedCorner(slot, corner).key.slot == slot && call.isRolled(view.ensureSiteHash(groundSite(slot, corner, ROOT_GROUND), SitePart.vertex));
}

bool hasRolledVertex(ref GraphView view, ref const SowCall call, uint slot) {
    if (!view.isOnRootGround(slot)) {
        return false;
    } else {
        uint index = 0;
        while (index < CORNER_COUNT && !view.isRolledOrigin(call, slot, cast(Corner) index)) {
            index += 1;
        }
        return index < CORNER_COUNT;
    }
}

void visitRolledVertices(alias onRoll)(ref GraphView view, ref const SowCall call, uint slot) {
    if (view.isOnRootGround(slot)) {
        foreach (index; 0 .. CORNER_COUNT) {
            if (view.isRolledOrigin(call, slot, cast(Corner) index)) {
                onRoll(groundSite(slot, cast(Corner) index, ROOT_GROUND));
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

bool probeSownHeights(ref GraphView view, ref const SowCall call, SiteFrame ground) {
    if (view.horospheres.fillOf(ROOT) != Fill.terrain || !call.heights.isBounded()) {
        return true;
    } else if (!call.heights.admits(view.ensureReliefAt(ground, ROOT), double.infinity)) {
        return false;
    } else {
        foreach (neighbor; view.ensureNeighbors(ground)) {
            if (!call.heights.admits(view.ensureReliefAt(neighbor, ROOT), double.infinity)) {
                return false;
            }
        }
        return true;
    }
}

bool probeSown(ref GraphView view, ref const TileCalls calls, const(Api)* api, Site vertex, Site* seeded) {
    if (!calls.sowing.exists) {
        return false;
    } else {
        Maybe!SiteFrame ground = view.groundVertexAt(frameOf(vertex));
        if (!ground.exists) {
            return false;
        } else {
            ulong hash = view.ensureSiteHash(ground.value, SitePart.vertex);
            Site site = siteOf(ground.value);
            if (!calls.sowing.isRolled(hash) || view.probeSownCrowded(calls.sowing, ground.value, hash)) {
                return false;
            } else if (calls.sowing.rule !is null && !calls.sowing.rule(api, site, calls.sowing.ruleData.ptr)) {
                return false;
            } else if (!view.probeSownHeights(calls.sowing, ground.value) || view.ensureRisingTag(site, ROOT).exists || view.probePort(calls, api, site, ROOT)) {
                return false;
            } else {
                *seeded = site;
                return true;
            }
        }
    }
}
