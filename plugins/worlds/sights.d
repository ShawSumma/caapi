module plugins.worlds.sights;

import core.stdc.math : floor;
import common.material : Material;
import common.worldgen.api : Api, Declare, dataOf;
import common.worldgen.sighting : Leg, MOST_SIGHT_LEGS, Sight, SightKind, SightRule, Sighting;
import common.worldgen.site : Site, SitePart, Spot;
import common.worldgen.tags : KindTag;
import plugins.arbor.arbor : ARBOR;
import plugins.canopy.canopy : CANOPY, arrivalOver;
import caves = plugins.caves.graph;
import plugins.caves.tables : CAVE_LAYER;
import plugins.grounds.tags : CITY, TREE, WILD;
import plugins.lattice.tags : MAZE;
import plugins.library.tags : COPY_ROOM, ENDLESS_LIBRARY, LIBRARY, STACKS;
import plugins.ship.lattice : FIRST_CABIN_EDGE, KEEL_EDGE, LINK_EDGES, Pivot, headed, homePivot, onwardFrom, reachedPivot;
import plugins.ship.plan : CabinKind, HUB_FLOOR;
import plugins.ship.ship : MIDDLE_LANE, PIVOT_ALONG, homePivotOver, trunkOf;
import plugins.ship.tags : MONU, MONU_MODULE, OCHRE, OCHRE_MODULE, SHIP, SHIP_CABLE, SHIP_HINGE, SHIP_MODULE, TOXIC, TOXIC_MODULE;
import plugins.ship.trunk : LANDINGS, OUTSIDE_STOP, treadOfHeight;
import plugins.skies.garden : GARDEN;
import plugins.skies.terraces : TERRACES;
import plugins.skies.trellis : TRELLIS;
import plugins.turtle.turtle : CORNER_WAYS, Found, Turtle, aroundCorner, higherOf, middle, reversed, upright;
import plugins.vaults.tags : VAULTS;
import plugins.worlds.finds : Find, Housed, housedUnder, standIn, towardIn;
import plugins.worlds.homesteads : Homestead, homesteadAt, isCrownFace, isDoorCorner, isPalaceFace;
import plugins.worlds.layers : VOID_LAYERS;
import plugins.worlds.ruins : isRuinVertex, overRock;
import plugins.worlds.tags : BOTTOM_ROCK, BUNKER, BURIED_LAB, GEODE, PALACE, RUIN, TEMPLE, TOWER_RING, WATCHTOWER;
import plugins.worlds.templedesign : altarSpotOf, standOf;
import plugins.worlds.temples : Placed, columnSpotOf, placedUnder;
import plugins.worlds.trails : isMouthAt;
import plugins.worlds.tuning : Land, Worlds;

enum int SIGHT_LIFT = 3;
enum float BESIDE_MOUTH = 11;
enum float BESIDE_TOWER = 10;
enum float BESIDE_CROWN = 0.5f;
enum float CROWN_MIDDLE = 6;
enum float DOOR_AHEAD = 9;
enum float DOOR_MIDDLE = 3;
enum float PIVOT_SEEN = 20;
enum int CABIN_SEEN_EDGE = 17;
enum int CABLE_SEEN_EDGES = 3;
enum float CABLE_ACROSS = 2.5f;
enum float CABLE_ALONG = 2.5f;
enum double VOID_SPAN = 2;
enum float BESIDE_LINE = 8.5f;
enum float BESIDE_GROUND = 10;
enum float OVER_GROUND = 3;
enum float BESIDE_RUIN = 9.5f;
enum float RUIN_EYE = 6;
immutable Spot GROUND_STAND = Spot(BESIDE_GROUND, BESIDE_GROUND, OVER_GROUND);
immutable Spot GROUND_MIDDLE = Spot(0, 0, OVER_GROUND);

struct GroundSight {
    string title;
    KindTag leads;
    KindTag ground;
    KindTag over;
}

immutable GroundSight[11] GROUND_SIGHTS = [
    GroundSight("Wilderness", WILD, WILD),
    GroundSight("City", CITY, CITY),
    GroundSight("Library", LIBRARY, LIBRARY),
    GroundSight("Library stacks", STACKS, STACKS, LIBRARY),
    GroundSight("Vaults", VAULTS, VAULTS),
    GroundSight("Terraces", TERRACES, TERRACES),
    GroundSight("Sculpture garden", GARDEN, GARDEN),
    GroundSight("Trellis", TRELLIS, TRELLIS),
    GroundSight("Great tree", TREE, TREE),
    GroundSight("Tree stairs", ARBOR, ARBOR),
    GroundSight("Hanging maze", MAZE, MAZE),
];

void seek(T)(const(Declare)* declare, string title, KindTag leads, SightRule rule, ref const T data) {
    Sight sight = {title: title, leads: leads, kind: SightKind.sought, rule: rule, data: &data, size: T.sizeof};
    declare.sight(declare, &sight);
}

void seek(const(Declare)* declare, string title, KindTag leads, SightRule rule) {
    Sight sight = {title: title, leads: leads, kind: SightKind.sought, rule: rule};
    declare.sight(declare, &sight);
}

void declareGrounds(const(Declare)* declare, Material collatingDesk) {
    foreach (ref ground; GROUND_SIGHTS) {
        Sight sight = {title: ground.title, leads: ground.leads, kind: SightKind.ground, at: Sighting(Site.init, GROUND_STAND, GROUND_MIDDLE), ground: ground.ground, over: ground.over};
        declare.sight(declare, &sight);
    }
    Sight copyRoom = {title: "Copy room", leads: COPY_ROOM, kind: SightKind.ground, at: Sighting(Site.init, GROUND_STAND, GROUND_MIDDLE), ground: STACKS, over: LIBRARY, below: collatingDesk};
    declare.sight(declare, &copyRoom);
}

void declareGround(const(Declare)* declare, string title, KindTag leads, KindTag ground, Spot stand, Spot toward) {
    Sight sight = {title: title, leads: leads, kind: SightKind.ground, at: Sighting(Site.init, stand, toward), ground: ground};
    declare.sight(declare, &sight);
}

float groundCells(Turtle vertex) {
    return cast(float) floor(vertex.probeRelief()) + SIGHT_LIFT;
}

Sighting mouthSighting(Turtle vertex) {
    float height = groundCells(vertex);
    return Sighting(upright(vertex).site, Spot(BESIDE_MOUTH, BESIDE_MOUTH, height), Spot(0, 0, height - 2 * SIGHT_LIFT));
}

Sighting doorSighting(Turtle up) {
    float across = middle(treadOfHeight(0).y);
    return Sighting(up.site, Spot(OUTSIDE_STOP, across, SIGHT_LIFT), Spot(0, across, SIGHT_LIFT));
}

bool probeShipDoor(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    Site ground;
    if (!api.probeSown(api, site, &ground)) {
        return false;
    } else {
        *seen = doorSighting(trunkOf(Turtle(api, ground)));
        return true;
    }
}

bool probeShipPivot(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    Site ground;
    if (!api.probeSown(api, site, &ground)) {
        return false;
    } else {
        *seen = Sighting(homePivotOver(Turtle(api, ground)).site, Spot(MIDDLE_LANE, HUB_FLOOR + 2, PIVOT_ALONG), Spot(MIDDLE_LANE, HUB_FLOOR + 2, PIVOT_SEEN));
        return true;
    }
}

bool probeMoon(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    Site ground;
    if (!api.probeSown(api, site, &ground)) {
        return false;
    } else {
        Legs legs;
        Turtle arm = hangingArm(Turtle(api, ground), dataOf!CabinKind(data), legs);
        Turtle down = armAt(arm, KEEL_EDGE).pitchDown();
        legs.add(Leg(down.site, LANDINGS));
        *seen = doorSighting(reversed(down.forward(LANDINGS)));
        seen.legs = legs.items;
        seen.legCount = legs.count;
        return true;
    }
}

struct Legs {
    Leg[MOST_SIGHT_LEGS] items;
    uint count;

    void add(Leg leg) {
        items[count] = leg;
        count += 1;
    }
}

struct Hinge {
    Turtle at;
    Pivot pivot;

    Turtle armTo(CabinKind kind) {
        uint index = 0;
        while (pivot.kinds[index] != kind) {
            index += 1;
        }
        return headed(at, pivot.arms[index]);
    }
}

Hinge homeHinge(Turtle ground) {
    return Hinge(homePivotOver(ground), homePivot(ground.probeHash(SitePart.vertex)));
}

Hinge hingePast(Turtle arm, CabinKind arrived) {
    Turtle at = armAt(arm, LINK_EDGES - 1).forward(1);
    return Hinge(at, reachedPivot(at.probeHash(SitePart.vertex), arrived));
}

Turtle armAt(Turtle arm, int edge) {
    Turtle path = arm;
    foreach (walked; 0 .. edge) {
        path = onwardFrom(path, walked);
    }
    return path;
}

Turtle homeArm(Turtle ground) {
    Hinge home = homeHinge(ground);
    return home.armTo(home.pivot.kinds[0]);
}

Turtle hangingArm(Turtle ground, CabinKind wanted, ref Legs legs) {
    Hinge home = homeHinge(ground);
    if (wanted != home.pivot.kinds[0]) {
        return home.armTo(wanted);
    } else {
        Turtle across = home.armTo(home.pivot.kinds[1]);
        Turtle arm = hingePast(across, home.pivot.kinds[1]).armTo(wanted);
        legs.add(Leg(armAt(across, KEEL_EDGE).site, 0));
        legs.add(Leg(armAt(arm, KEEL_EDGE).site, 0));
        return arm;
    }
}

Sighting moduleSighting(Turtle arm) {
    return Sighting(armAt(arm, CABIN_SEEN_EDGE).site, Spot(MIDDLE_LANE, HUB_FLOOR + 2, PIVOT_ALONG), Spot(MIDDLE_LANE, HUB_FLOOR + 2, PIVOT_SEEN));
}

bool probeHomeModule(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    Site ground;
    if (!api.probeSown(api, site, &ground)) {
        return false;
    } else {
        *seen = moduleSighting(homeArm(Turtle(api, ground)));
        return true;
    }
}

bool probeModule(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    Site ground;
    if (!api.probeSown(api, site, &ground)) {
        return false;
    } else {
        Legs legs;
        Turtle arm = hangingArm(Turtle(api, ground), dataOf!CabinKind(data), legs);
        *seen = moduleSighting(arm);
        seen.legs = legs.items;
        seen.legCount = legs.count;
        return true;
    }
}

bool probeShipCable(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    Site ground;
    if (!api.probeSown(api, site, &ground)) {
        return false;
    } else {
        Turtle up = armAt(homeArm(Turtle(api, ground)), FIRST_CABIN_EDGE).pitchUp();
        float height = HUB_FLOOR + CABLE_SEEN_EDGES * up.edgeCells();
        *seen = Sighting(up.site, Spot(CABLE_ACROSS, CABLE_ALONG, height), Spot(-CABLE_ACROSS, CABLE_ALONG, height));
        return true;
    }
}

void declareShips(const(Declare)* declare) {
    seek(declare, "Ship", SHIP, &probeShipDoor);
    seek(declare, "Ship hinge", SHIP_HINGE, &probeShipPivot);
    seek(declare, "Module over the ground", SHIP_MODULE, &probeHomeModule);
    seekModule(declare, "Module over Ochre", OCHRE_MODULE, CabinKind.light);
    seekModule(declare, "Module over the toxic moon", TOXIC_MODULE, CabinKind.middle);
    seekModule(declare, "Module over Monu", MONU_MODULE, CabinKind.heavy);
    seek(declare, "Ship cable", SHIP_CABLE, &probeShipCable);
    seekMoon(declare, "Ochre", OCHRE, CabinKind.light);
    seekMoon(declare, "Toxic moon", TOXIC, CabinKind.middle);
    seekMoon(declare, "Monu", MONU, CabinKind.heavy);
}

void seekModule(const(Declare)* declare, string title, KindTag leads, CabinKind kind) {
    seek(declare, title, leads, &probeModule, kind);
}

void seekMoon(const(Declare)* declare, string title, KindTag moon, CabinKind over) {
    seek(declare, title, moon, &probeMoon, over);
}

bool probePalace(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    const(Land)* land = &dataOf!Land(data);
    Turtle[CORNER_WAYS] around = aroundCorner(Turtle(api, site));
    uint index = 0;
    while (index < CORNER_WAYS && !(isPalaceFace(around[index], *land) && isDoorCorner(around[index]))) {
        index += 1;
    }
    if (index < CORNER_WAYS) {
        float height = cast(float) higherOf(0.0, floor(around[index].probeRelief())) + SIGHT_LIFT;
        *seen = Sighting(upright(around[index]).site, Spot(DOOR_MIDDLE, -DOOR_AHEAD, height), Spot(DOOR_MIDDLE, 0, height));
        return true;
    } else {
        return false;
    }
}

bool probeCrown(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    const(Land)* land = &dataOf!Land(data);
    Turtle[CORNER_WAYS] around = aroundCorner(Turtle(api, site));
    uint index = 0;
    while (index < CORNER_WAYS && !(!isPalaceFace(around[index], *land) && isCrownFace(around[index], *land))) {
        index += 1;
    }
    if (index < CORNER_WAYS) {
        float height = groundCells(around[index]);
        *seen = Sighting(upright(around[index]).site, Spot(BESIDE_CROWN, BESIDE_CROWN, height), Spot(CROWN_MIDDLE, CROWN_MIDDLE, height + 2 * SIGHT_LIFT));
        return true;
    } else {
        return false;
    }
}

bool probeWatchtower(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    Turtle vertex = Turtle(api, site);
    if (homesteadAt(vertex, dataOf!Land(data)) != Homestead.watchtower) {
        return false;
    } else {
        float height = groundCells(vertex);
        *seen = Sighting(upright(vertex).site, Spot(BESIDE_TOWER, BESIDE_TOWER, height), Spot(0, 0, height + 2 * SIGHT_LIFT));
        return true;
    }
}

bool probeSinkhole(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    const(caves.Root)* root = &dataOf!Land(data).root;
    Turtle vertex = Turtle(api, site);
    ulong hash = vertex.probeHash(SitePart.vertex);
    if (!isMouthAt(vertex, hash, *root)) {
        return false;
    } else {
        *seen = mouthSighting(vertex);
        return true;
    }
}

bool probeCanopy(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    Turtle vertex = Turtle(api, site);
    if (vertex.probeRising() != CANOPY) {
        return false;
    } else {
        *seen = arrivalOver(vertex, *dataOf!(const(Worlds)*)(data).built.canopy);
        return true;
    }
}

struct Sought {
    Find find;
    Land land;
}

bool probeFind(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    const(Sought)* sought = &dataOf!Sought(data);
    Find wanted = sought.find;
    Turtle vertex = Turtle(api, site);
    caves.Memo memo;
    caves.Bed bed = caves.Bed.ofSurface(&sought.land.root, &memo);
    Housed housed = housedUnder(vertex, bed, sought.land.worlds.finds);
    if (housed.find != wanted) {
        return false;
    } else {
        *seen = Sighting(upright(vertex).site, standIn(wanted, housed.placed.floor), towardIn(wanted, housed.placed.floor));
        return true;
    }
}

bool probeRuin(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    Turtle ground = Turtle(api, site);
    double bottom = ground.probeBottom();
    if (!(bottom < double.infinity)) {
        return false;
    } else {
        Turtle vertex = upright(ground).forward(-cast(int) floor(bottom)).rebased();
        if (!isRuinVertex(vertex, *dataOf!(const(Worlds)*)(data))) {
            return false;
        } else {
            float height = cast(float) -overRock(vertex);
            *seen = Sighting(vertex.site, Spot(BESIDE_RUIN, BESIDE_RUIN, height + RUIN_EYE), Spot(0, 0, height + OVER_GROUND));
            return true;
        }
    }
}

bool probeTemple(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    Placed placed = placedUnder(Turtle(api, site), *dataOf!(const(Worlds)*)(data));
    if (placed.found != Found.some) {
        return false;
    } else {
        *seen = Sighting(placed.anchor.site, columnSpotOf(placed.temple, standOf(placed.temple.layout)), columnSpotOf(placed.temple, altarSpotOf(placed.temple.layout)));
        return true;
    }
}

struct Depth {
    double belowCrust = 0;
}

bool probeUnderCrust(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    Turtle vertex = Turtle(api, site);
    double crust = vertex.probeCrust();
    if (!(crust < double.infinity)) {
        return false;
    } else {
        float height = cast(float)(-(crust + dataOf!Depth(data).belowCrust) * vertex.edgeCells());
        *seen = Sighting(upright(vertex).site, Spot(BESIDE_LINE, BESIDE_LINE, height), Spot(0.5f, 0.5f, height));
        return true;
    }
}

bool probeBottomRock(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    Turtle vertex = Turtle(api, site);
    double bottom = vertex.probeBottom();
    if (!(bottom < double.infinity)) {
        return false;
    } else {
        float height = cast(float)(-bottom * vertex.edgeCells()) + SIGHT_LIFT;
        *seen = Sighting(upright(vertex).site, Spot(0.5f, 0.5f, height), Spot(BESIDE_TOWER, 0.5f, height - SIGHT_LIFT));
        return true;
    }
}

void declareSought(const(Declare)* declare, ref const Land land) {
    const(Worlds)* worlds = land.worlds;
    seek(declare, "Palace", PALACE, &probePalace, land);
    seek(declare, "Ring of towers", TOWER_RING, &probeCrown, land);
    seek(declare, "Watchtower", WATCHTOWER, &probeWatchtower, land);
    seek(declare, "Caves", CAVE_LAYER, &probeSinkhole, land);
    seek(declare, "Canopy", CANOPY, &probeCanopy, worlds);
    seekFind(declare, "Buried bunker", BUNKER, Sought(Find.bunker, land));
    seekFind(declare, "Buried lab", BURIED_LAB, Sought(Find.lab, land));
    seekFind(declare, "Geode", GEODE, Sought(Find.geode, land));
    double from = 0;
    foreach (ref layer; VOID_LAYERS) {
        double until = from + VOID_SPAN;
        if (layer.until < until) {
            until = layer.until;
        }
        Depth depth = Depth((from + until) / 2);
        seek(declare, layer.title, layer.tag, &probeUnderCrust, depth);
        from = layer.until;
    }
    seek(declare, "Ruin", RUIN, &probeRuin, worlds);
    seek(declare, "Temple", TEMPLE, &probeTemple, worlds);
    seek(declare, "Bottom rock", BOTTOM_ROCK, &probeBottomRock);
    float under = -cast(float)((worlds.tuning.libraryCrust + VOID_SPAN) * declare.api.edgeCells(&declare.api));
    declareGround(declare, "Endless library", ENDLESS_LIBRARY, LIBRARY, Spot(BESIDE_LINE, BESIDE_LINE, under), Spot(0.5f, 0.5f, under));
}

void seekFind(const(Declare)* declare, string title, KindTag leads, Sought sought) {
    seek(declare, title, leads, &probeFind, sought);
}
