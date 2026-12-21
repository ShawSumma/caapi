module plugins.ship.ship;

import contract.api : Api, dataOf;
import contract.grounds : HorosphereForm, KindId, Tile, typedTile;
import contract.site : Site, SitePart, Span;
import contract.tags : tagNamed;
import plugins.ship.materials : Materials;
import plugins.ship.moons : Moon, monuSteps, ochreHeights, toxicVents;
import plugins.ship.lattice : CabinKind, DECKS, FIRST_CABIN_EDGE, FOOT_WEIGHTS, HUB_FLOOR, KEEL_EDGE, Spin, TETHER_EDGES, TrunkEnds, backFrom, deckFloor, layLattice, stairStart, trunkWeights;
import plugins.ship.tether : tetherRoute;
import plugins.ship.trunk : FootDress, LANDINGS, paintTrunk, treadOfHeight, trunkRoute, trunkTop;
import plugins.turtle.turtle : Turtle, middle;

enum uint OCHRE_TAG = tagNamed("ship:ochre");
enum uint MONU_TAG = tagNamed("ship:monu");
enum uint TOXIC_TAG = tagNamed("ship:toxic");

enum float KEEL_BESIDE_HATCH = -7;
enum float KEEL_HATCH_ALONG = 0.5f;
enum float KEEL_ASIDE_ALONG = 10;
enum float ASIDE_LANE = 4;
enum float STAIR_LANE = 8;
enum float MIDDLE_LANE = 0;
enum float BEFORE_STAIR = 1.5f;
enum float PAST_STAIR = 3.5f;
enum float PIVOT_ALONG = 6;
enum float DOOR_BEFORE = 2.5f;
enum float MOUTH_ALONG = 19.5f;
enum float BESIDE_MOUTH_LANE = -5.5f;
enum float PAST_MOUTH_ALONG = 11.5f;

Turtle trunkOf(Turtle ground) {
    return ground.pitchUp();
}

Turtle latticeOver(Turtle ground) {
    return trunkOf(ground).forward(LANDINGS).pitchDown();
}

Turtle homePivotOver(Turtle ground) {
    Turtle path = latticeOver(ground);
    foreach_reverse (edge; 1 .. KEEL_EDGE + 1) {
        path = backFrom(path, edge);
    }
    return path;
}

struct HomeTrunk {
    TrunkEnds ends;
    ulong foot;
}

void seedShip(const(Api)* api, Site site, const(void)* data) {
    Turtle ground = Turtle(api, site);
    HomeTrunk trunk = HomeTrunk(dataOf!TrunkEnds(data), ground.probeHash(SitePart.vertex));
    Turtle up = trunkOf(ground);
    if (!latticeOver(ground).grow(&keelStructure, &trunk, HomeTrunk.sizeof)) {
        up.fail("a ship's keel lies behind its trunk");
    }
    paintTrunk(up, Span(0, trunkTop(up) - 1), trunkWeights(CabinKind.middle, Spin.usual), FootDress.ground, *trunk.ends.materials);
}

void keelStructure(const(Api)* api, Site at, const(void)* data) {
    HomeTrunk trunk = *cast(const(HomeTrunk)*) data;
    layLattice(Turtle(api, at), trunk.ends, trunk.foot);
}

KindId droppedKind(Turtle ground, uint tag, Tile tile, const(Materials)* materials) {
    Moon moon = Moon(materials);
    return ground.api.horosphere(ground.api, 0, HorosphereForm.dropped, tag, tile, &moon, Moon.sizeof);
}

TrunkEnds trunkEnds(Turtle ground, const(Materials)* materials) {
    TrunkEnds ends;
    ends.materials = materials;
    ends.grounds[CabinKind.light] = droppedKind(ground, OCHRE_TAG, &typedTile!(ochreHeights, Moon), materials);
    ends.grounds[CabinKind.middle] = droppedKind(ground, TOXIC_TAG, &typedTile!(toxicVents, Moon), materials);
    ends.grounds[CabinKind.heavy] = droppedKind(ground, MONU_TAG, &typedTile!(monuSteps, Moon), materials);
    ground.api.weigh(ground.api, ends.grounds[CabinKind.light], FOOT_WEIGHTS[CabinKind.light]);
    ground.api.weigh(ground.api, ends.grounds[CabinKind.heavy], FOOT_WEIGHTS[CabinKind.heavy]);
    ground.api.look(ground.api, ends.grounds[CabinKind.light], "ship:ochre-sky");
    ground.api.look(ground.api, ends.grounds[CabinKind.heavy], "ship:monu-sky");
    ground.api.dress(ground.api, ends.grounds[CabinKind.light], "ship:ochre-ground");
    ground.api.dress(ground.api, ends.grounds[CabinKind.heavy], "ship:monu-ground");
    ground.api.look(ground.api, ends.grounds[CabinKind.middle], "ship:toxic-sky");
    ground.api.dress(ground.api, ends.grounds[CabinKind.middle], "ship:toxic-ground");
    return ends;
}

void keelStop(Turtle keel, float x, int deck, float z) {
    keel.stop(x, deckFloor(deck) + 1, z);
}

void shipRoute(Turtle ground) {
    Turtle up = trunkOf(ground);
    trunkRoute(up, trunkTop(up));
    Turtle keel = latticeOver(ground);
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
    int edge = keel.edgeCells();
    foreach (back; 1 .. KEEL_EDGE - FIRST_CABIN_EDGE + 1) {
        keel.forward(-back).stop(MIDDLE_LANE, HUB_FLOOR + 1, edge / 2);
    }
    Turtle cabin = keel.forward(FIRST_CABIN_EDGE - KEEL_EDGE);
    cabin.stop(middle(treadOfHeight(0).x), HUB_FLOOR + 1, DOOR_BEFORE);
    tetherRoute(cabin.pitchUp(), TETHER_EDGES * edge);
    Turtle pivot = homePivotOver(ground);
    pivot.stop(middle(treadOfHeight(TETHER_EDGES * edge - 1).x), HUB_FLOOR + 1, MOUTH_ALONG);
    pivot.stop(BESIDE_MOUTH_LANE, HUB_FLOOR + 1, MOUTH_ALONG);
    pivot.stop(BESIDE_MOUTH_LANE, HUB_FLOOR + 1, PAST_MOUTH_ALONG);
    pivot.stop(MIDDLE_LANE, HUB_FLOOR + 1, PIVOT_ALONG);
}
