module plugins.ship.ship;

import base.maybe : MaybeIndex;
import common.look : Look, Sky;
import common.material : ByteColor;
import common.worldgen.api : Api, Declare, dataOf;
import common.worldgen.grounds : GroundKind, HorosphereForm, Tile, typedTile;
import common.worldgen.site : Site, SitePart, Span;
import common.worldgen.tags : KindTag;
import plugins.ship.lattice : FIRST_CABIN_EDGE, FOOT_WEIGHTS, KEEL_EDGE, Spin, TETHER_EDGES, TrunkEnds, backFrom, layLattice, trunkWeights;
import plugins.ship.moons : Moon, monuSteps, ochreHeights, toxicVents;
import plugins.ship.plan : CabinKind, Flight, HUB_FLOOR, deckCount, deckFloor, flightUpTo;
import plugins.ship.rooms : doorOf;
import plugins.ship.tables : Ship;
import plugins.ship.tags : MONU, OCHRE, TOXIC;
import plugins.ship.tether : tetherRoute;
import plugins.ship.trunk : FootDress, LANDINGS, paintTrunk, treadOfHeight, trunkRoute, trunkTop;
import plugins.turtle.turtle : Turtle, middle;

enum float OCHRE_PRESSURE = 2.7f;
enum float MONU_PRESSURE = 0.29f;
enum float TOXIC_PRESSURE = 1.4f;

Look ochreLook() {
    Sky sky = {glow: ByteColor.hex(0xf0c898), strength: 1.375f, pressure: OCHRE_PRESSURE, takes: ByteColor.hex(0x0d1d4b), redOverBlue: 1.6f};
    return sky.look();
}

Look monuLook() {
    Sky sky = {glow: ByteColor.hex(0xd8c0a4), strength: 0.45f, glowsTo: 7, pressure: MONU_PRESSURE, takes: ByteColor.hex(0xc3e7f9), vaporShare: 0.2f};
    return sky.look();
}

Look toxicLook() {
    Sky sky = {glow: ByteColor.hex(0xd6dc8c), strength: 1.125f, pressure: TOXIC_PRESSURE, takes: ByteColor.hex(0x1b2a54)};
    return sky.look();
}

enum float KEEL_BESIDE_HATCH = -7;
enum float KEEL_HATCH_ALONG = 0.5f;
enum float KEEL_ASIDE_ALONG = 5.5f;
enum float ASIDE_LANE = 5;
enum float MIDDLE_LANE = 0;
enum float CELL_MIDDLE = 0.5f;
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

void addMoon(const(Declare)* declare, KindTag tag, Tile tile, Look look, MaybeIndex!uint dress, const(Ship)* ship) {
    Moon moon = Moon(&ship.materials);
    GroundKind kind = {tag: tag, form: HorosphereForm.dropped, tile: tile, data: &moon, size: Moon.sizeof};
    declare.horosphere(declare, &kind);
    declare.look(declare, tag, look);
    declare.dress(declare, tag, dress);
}

TrunkEnds trunkEnds(const(Declare)* declare, const(Ship)* ship) {
    addMoon(declare, OCHRE, &typedTile!(ochreHeights, Moon), ochreLook(), ship.dresses.ochre, ship);
    addMoon(declare, TOXIC, &typedTile!(toxicVents, Moon), toxicLook(), ship.dresses.toxic, ship);
    addMoon(declare, MONU, &typedTile!(monuSteps, Moon), monuLook(), ship.dresses.monu, ship);
    declare.weigh(declare, OCHRE, FOOT_WEIGHTS[CabinKind.light]);
    declare.weigh(declare, MONU, FOOT_WEIGHTS[CabinKind.heavy]);
    TrunkEnds ends;
    ends.grounds[CabinKind.light] = OCHRE;
    ends.grounds[CabinKind.middle] = TOXIC;
    ends.grounds[CabinKind.heavy] = MONU;
    ends.materials = &ship.materials;
    return ends;
}

void keelStop(Turtle keel, float x, int deck, float z) {
    keel.stop(x, deckFloor(CabinKind.middle, deck) + 1, z);
}

void shipRoute(Turtle ground) {
    Turtle up = trunkOf(ground);
    trunkRoute(up, trunkTop(up));
    Turtle keel = latticeOver(ground);
    int lowest = deckCount(CabinKind.middle);
    keelStop(keel, KEEL_BESIDE_HATCH, lowest, KEEL_HATCH_ALONG);
    keelStop(keel, KEEL_BESIDE_HATCH, lowest, KEEL_ASIDE_ALONG);
    keelStop(keel, ASIDE_LANE, lowest, KEEL_ASIDE_ALONG);
    float from = ASIDE_LANE;
    foreach_reverse (deck; 1 .. lowest) {
        Flight flight = flightUpTo(CabinKind.middle, deck);
        float lane = middle(flight.lane());
        keelStop(keel, from, deck + 1, flight.foot() + CELL_MIDDLE);
        keelStop(keel, lane, deck + 1, flight.foot() + CELL_MIDDLE);
        keelStop(keel, lane, deck, flight.head() + CELL_MIDDLE);
        keelStop(keel, MIDDLE_LANE, deck, flight.head() + CELL_MIDDLE);
        from = MIDDLE_LANE;
    }
    int edge = keel.edgeCells();
    foreach (back; 1 .. KEEL_EDGE - FIRST_CABIN_EDGE + 1) {
        float door = middle(doorOf(KEEL_EDGE - FIRST_CABIN_EDGE + 1 - back));
        keel.forward(1 - back).stop(door, HUB_FLOOR + 1, DOOR_BEFORE);
        keel.forward(-back).stop(door, HUB_FLOOR + 1, edge - DOOR_BEFORE);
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
