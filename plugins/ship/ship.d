module plugins.ship.ship;

import contract.api : Api, Declare, dataOf;
import contract.grounds : GroundKind, HorosphereForm, Tile, typedTile;
import contract.site : Site, SitePart, Span;
import contract.tags : KindTag, kindNamed;
import plugins.ship.materials : Materials;
import plugins.ship.moons : Moon, monuSteps, ochreHeights, toxicVents;
import plugins.ship.lattice : CabinKind, DECKS, FIRST_CABIN_EDGE, FOOT_WEIGHTS, HUB_FLOOR, KEEL_EDGE, Spin, TETHER_EDGES, TrunkEnds, backFrom, deckFloor, layLattice, stairStart, trunkWeights;
import plugins.ship.tether : tetherRoute;
import plugins.ship.trunk : FootDress, LANDINGS, paintTrunk, treadOfHeight, trunkRoute, trunkTop;
import plugins.turtle.turtle : Turtle, middle;

enum KindTag OCHRE_TAG = kindNamed("ship:ochre");
enum KindTag MONU_TAG = kindNamed("ship:monu");
enum KindTag TOXIC_TAG = kindNamed("ship:toxic");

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

void addMoon(const(Declare)* declare, KindTag tag, Tile tile, string look, string dress, const(Materials)* materials) {
    Moon moon = Moon(materials);
    GroundKind kind = {tag: tag, form: HorosphereForm.dropped, tile: tile, data: &moon, size: Moon.sizeof};
    declare.horosphere(declare, &kind);
    declare.look(declare, tag, look);
    declare.dress(declare, tag, dress);
}

TrunkEnds trunkEnds(const(Declare)* declare, const(Materials)* materials) {
    addMoon(declare, OCHRE_TAG, &typedTile!(ochreHeights, Moon), "ship:ochre-sky", "ship:ochre-ground", materials);
    addMoon(declare, TOXIC_TAG, &typedTile!(toxicVents, Moon), "ship:toxic-sky", "ship:toxic-ground", materials);
    addMoon(declare, MONU_TAG, &typedTile!(monuSteps, Moon), "ship:monu-sky", "ship:monu-ground", materials);
    declare.weigh(declare, OCHRE_TAG, FOOT_WEIGHTS[CabinKind.light]);
    declare.weigh(declare, MONU_TAG, FOOT_WEIGHTS[CabinKind.heavy]);
    TrunkEnds ends;
    ends.grounds[CabinKind.light] = OCHRE_TAG;
    ends.grounds[CabinKind.middle] = TOXIC_TAG;
    ends.grounds[CabinKind.heavy] = MONU_TAG;
    ends.materials = materials;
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
