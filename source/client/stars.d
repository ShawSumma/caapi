module client.stars;

import core.stdc.math : coshf;
import base.numbers : higherOf;
import client.farlands : LandUniforms, MOST_STAR_FRAMES;
import client.world : LocalWorld;
import common.traversal : NodeVisit, VisitQueue;
import geometry.honeycomb : NODE_RADIUS;
import geometry.lorentz : Motion, Point, flatten;

enum float STAR_REACH = 1.4f;
enum uint MOST_STAR_VISITS = 64;
static assert(STAR_REACH > NODE_RADIUS);

struct StarFrame {
    NodeVisit visit;
    float share = 0;
}

float starShare(float coshAway, float coshReach) {
    float left = higherOf(1 - (coshAway - 1) / (coshReach - 1), 0.0f);
    return left * left;
}

void keepNearest(ref StarFrame[MOST_STAR_FRAMES] frames, StarFrame found) {
    uint at = MOST_STAR_FRAMES;
    while (at > 0 && frames[at - 1].share < found.share) {
        if (at < MOST_STAR_FRAMES) {
            frames[at] = frames[at - 1];
        }
        at -= 1;
    }
    if (at < MOST_STAR_FRAMES) {
        frames[at] = found;
    }
}

void settleStars(ref const LocalWorld world, ref LandUniforms made) {
    uint slot = world.graph.slotOf(world.cameraPosition.node).value;
    Point!float eye = world.cameraPosition.local * Point!float.origin();
    float coshReach = coshf(STAR_REACH);
    StarFrame[MOST_STAR_FRAMES] frames;
    auto queue = VisitQueue!MOST_STAR_VISITS.fromSlot(slot);
    float total = 0;
    while (queue.hasNext()) {
        NodeVisit visit = queue.current();
        keepNearest(frames, StarFrame(visit, starShare((visit.inverse * eye).v.c[3], coshReach)));
        queue.expand(world.graph, visit, eye.v, coshReach);
    }
    foreach (ref frame; frames) {
        total += frame.share;
    }
    Motion!float toCamera = world.cachedNodes[world.cameraNearbyIndex().value].transform.inverse();
    foreach (index, ref frame; frames) {
        if (frame.share > 0) {
            ulong spice = world.graph.idAt(frame.visit.slot).spice();
            made.starFrames[index] = flatten((frame.visit.inverse * toCamera).m);
            made.starShares[index] = frame.share / total;
            made.starSeeds[index] = cast(uint)(spice ^ (spice >> 32));
        }
    }
}
