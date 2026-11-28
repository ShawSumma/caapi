module plugins.ship.ship;

import plugins.api.api : HorosphereForm, KindId, SitePart, Span, tagNamed;
import plugins.ship.lattice : CabinKind, DECKS, FIRST_CABIN_EDGE, FOOT_WEIGHTS, HUB_FLOOR, KEEL_EDGE, Spin, TETHER_EDGES, TrunkEnds, deckFloor, homePivot, layPivot, stairStart, trunkWeights;
import plugins.ship.tether : tetherRoute;
import plugins.ship.trunk : FootDress, LANDINGS, paintTrunk, trunkRoute, trunkTop;
import plugins.turtle.turtle : Turtle;

enum uint SHIP_GROUND_TAG = tagNamed("ship:ground");
enum uint OCHRE_TAG = tagNamed("ship:ochre");
enum uint MONU_TAG = tagNamed("ship:monu");

enum float KEEL_BESIDE_HATCH = -7;
enum float KEEL_HATCH_ALONG = 0.5f;
enum float KEEL_ASIDE_ALONG = 10;
enum float ASIDE_LANE = 4;
enum float STAIR_LANE = 8;
enum float MIDDLE_LANE = 0;
enum float BEFORE_STAIR = 1.5f;
enum float PAST_STAIR = 3.5f;
enum float PIVOT_ALONG = 6;
enum float GALLERY_LANE = -8.5f;
enum int GALLERY_BEFORE = 3;
enum int GALLERY_STAND = 3;

Turtle trunkOf(Turtle ground) {
    return ground.pitchUp();
}

Turtle latticeOver(Turtle ground) {
    return trunkOf(ground).forward(LANDINGS).pitchDown();
}

Turtle homePivotOver(Turtle ground) {
    return latticeOver(ground).left().left().forward(KEEL_EDGE).left().left();
}

void layShip(Turtle ground) {
    Turtle up = trunkOf(ground);
    paintTrunk(up, Span(0, trunkTop(up) - 1), trunkWeights(CabinKind.middle, Spin.usual), FootDress.ground);
    Turtle pivot = homePivotOver(ground);
    layPivot(pivot, homePivot(ground.probeHash(SitePart.vertex)), trunkEnds(ground));
}

KindId droppedKind(Turtle ground, uint tag) {
    return ground.api.horosphere(ground.api, 0, HorosphereForm.dropped, tag, null, null, 0);
}

TrunkEnds trunkEnds(Turtle ground) {
    TrunkEnds ends;
    ends.grounds[CabinKind.light] = droppedKind(ground, OCHRE_TAG);
    ends.grounds[CabinKind.middle] = droppedKind(ground, SHIP_GROUND_TAG);
    ends.grounds[CabinKind.heavy] = droppedKind(ground, MONU_TAG);
    ground.api.weigh(ground.api, ends.grounds[CabinKind.light], FOOT_WEIGHTS[CabinKind.light]);
    ground.api.weigh(ground.api, ends.grounds[CabinKind.heavy], FOOT_WEIGHTS[CabinKind.heavy]);
    ground.api.look(ground.api, ends.grounds[CabinKind.light], "ship:ochre-sky");
    ground.api.look(ground.api, ends.grounds[CabinKind.heavy], "ship:monu-sky");
    ground.api.dress(ground.api, ends.grounds[CabinKind.light], "ship:ochre-ground");
    ground.api.dress(ground.api, ends.grounds[CabinKind.heavy], "ship:monu-ground");
    return ends;
}

void keelStop(Turtle keel, float x, int deck, float z) {
    keel.stop(x, deckFloor(deck) + 1, z);
}

void shipRoute(Turtle ground) {
    Turtle up = trunkOf(ground);
    trunkRoute(up, trunkTop(up));
    Turtle pivot = homePivotOver(ground);
    Turtle keel = pivot.forward(KEEL_EDGE);
    keelStop(keel, KEEL_BESIDE_HATCH, DECKS, KEEL_HATCH_ALONG);
    keelStop(keel, KEEL_BESIDE_HATCH, DECKS, KEEL_ASIDE_ALONG);
    keelStop(keel, ASIDE_LANE, DECKS, KEEL_ASIDE_ALONG);
    foreach (climbed; 0 .. DECKS - 1) {
        int lower = DECKS - climbed;
        int start = stairStart(lower);
        keelStop(keel, ASIDE_LANE, lower, start - BEFORE_STAIR);
        keelStop(keel, STAIR_LANE, lower, start - BEFORE_STAIR);
        keelStop(keel, STAIR_LANE, lower - 1, start + PAST_STAIR);
        keelStop(keel, ASIDE_LANE, lower - 1, start + PAST_STAIR);
    }
    keelStop(keel, MIDDLE_LANE, 1, stairStart(2) + PAST_STAIR);
    foreach (back; 1 .. KEEL_EDGE - FIRST_CABIN_EDGE + 1) {
        pivot.forward(KEEL_EDGE - back).stop(MIDDLE_LANE, HUB_FLOOR + 1, pivot.edgeCells() / 2);
    }
    Turtle tether = pivot.forward(FIRST_CABIN_EDGE).right().right();
    tether.stop(GALLERY_LANE, HUB_FLOOR + 1, -GALLERY_BEFORE);
    tether.stop(GALLERY_LANE, HUB_FLOOR + 1, GALLERY_STAND);
    tetherRoute(tether, TETHER_EDGES * tether.edgeCells());
    pivot.stop(MIDDLE_LANE, HUB_FLOOR + 1, PIVOT_ALONG);
}
