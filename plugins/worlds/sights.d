module plugins.worlds.sights;

import core.stdc.math : floor;
import contract.api : Api, Declare, dataOf;
import contract.binding : List, Text;
import contract.material : Material;
import contract.sights : Leg, MOST_SIGHT_LEGS, Sight, SightKind, SightRule, Sighting;
import contract.site : Site, SitePart, Spot;
import contract.tags : KindTag, kindNamed;
import plugins.canopy.canopy : CANOPY_TAG, arrivalOver;
import caves = plugins.caves.graph;
import plugins.ship.lattice : CabinKind, FIRST_CABIN_EDGE, HUB_FLOOR, KEEL_EDGE, LINK_EDGES, Pivot, headed, homePivot, onwardFrom, reachedPivot;
import plugins.ship.ship : MIDDLE_LANE, PIVOT_ALONG, homePivotOver, trunkOf;
import plugins.ship.trunk : LANDINGS, OUTSIDE_STOP, treadOfHeight;
import plugins.turtle.turtle : CORNER_WAYS, Found, Turtle, aroundCorner, higherOf, middle, reversed, upright;
import plugins.worlds.finds : Find, Housed, housedUnder, standIn, towardIn;
import plugins.worlds.homesteads : Homestead, homesteadAt, isCrownFace, isDoorCorner, isPalaceFace;
import plugins.worlds.ruins : isRuinVertex, overRock;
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
enum size_t MOST_GROUND_SIGHTS = 24;
enum float BESIDE_GROUND = 10;
enum float OVER_GROUND = 3;
enum float BESIDE_RUIN = 9.5f;
enum float RUIN_EYE = 6;
immutable Spot GROUND_STAND = Spot(BESIDE_GROUND, BESIDE_GROUND, OVER_GROUND);
immutable Spot GROUND_MIDDLE = Spot(0, 0, OVER_GROUND);

struct GroundSight {
    Text title;
    Text tag;
    Text over;
    Material below;
}

struct GroundSights {
    List!(GroundSight, MOST_GROUND_SIGHTS) sights;
}

KindTag tagOrNone(const(char)[] name) {
    if (name.length == 0) {
        return KindTag.init;
    } else {
        return kindNamed(name);
    }
}

void seek(T)(const(Declare)* declare, const(char)[] title, SightRule rule, ref const T data) {
    Sight sight = {title: title, kind: SightKind.sought, rule: rule, data: &data, size: T.sizeof};
    declare.sight(declare, &sight);
}

void seek(const(Declare)* declare, const(char)[] title, SightRule rule) {
    Sight sight = {title: title, kind: SightKind.sought, rule: rule};
    declare.sight(declare, &sight);
}

void declareGrounds(const(Declare)* declare, ref const GroundSights grounds) {
    foreach (ref ground; grounds.sights.slice()) {
        Sight sight = {title: ground.title.text, kind: SightKind.ground, at: Sighting(Site.init, GROUND_STAND, GROUND_MIDDLE), ground: tagOrNone(ground.tag.text), over: tagOrNone(ground.over.text), below: ground.below};
        declare.sight(declare, &sight);
    }
}

void declareGround(const(Declare)* declare, const(char)[] title, KindTag ground, Spot stand, Spot toward) {
    Sight sight = {title: title, kind: SightKind.ground, at: Sighting(Site.init, stand, toward), ground: ground};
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
        CabinKind wanted = dataOf!CabinKind(data);
        Hinge home = homeHinge(Turtle(api, ground));
        Turtle arm = home.armTo(wanted);
        Legs legs;
        if (wanted == home.pivot.kinds[0]) {
            Turtle across = home.armTo(home.pivot.kinds[1]);
            Hinge beyond = hingePast(across, home.pivot.kinds[1]);
            arm = beyond.armTo(wanted);
            legs.add(Leg(armAt(across, KEEL_EDGE).site, 0));
            legs.add(Leg(armAt(arm, KEEL_EDGE).site, 0));
        }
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

bool probeShipCabin(const(Api)* api, Site site, Sighting* seen, const(void)* data) {
    Site ground;
    if (!api.probeSown(api, site, &ground)) {
        return false;
    } else {
        *seen = Sighting(armAt(homeArm(Turtle(api, ground)), CABIN_SEEN_EDGE).site, Spot(MIDDLE_LANE, HUB_FLOOR + 2, PIVOT_ALONG), Spot(MIDDLE_LANE, HUB_FLOOR + 2, PIVOT_SEEN));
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
    immutable string[3] moons = [CabinKind.light: "Ochre", CabinKind.middle: "Toxic moon", CabinKind.heavy: "Monu"];
    seek(declare, "Ship", &probeShipDoor);
    seek(declare, "Ship hinge", &probeShipPivot);
    seek(declare, "Ship cabin", &probeShipCabin);
    seek(declare, "Ship cable", &probeShipCable);
    foreach (index, title; moons) {
        CabinKind kind = cast(CabinKind) index;
        seek(declare, title, &probeMoon, kind);
    }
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
    if (vertex.probeRising() != CANOPY_TAG) {
        return false;
    } else {
        *seen = arrivalOver(vertex, dataOf!(const(Worlds)*)(data).canopy);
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
    seek(declare, "Palace", &probePalace, land);
    seek(declare, "Ring of towers", &probeCrown, land);
    seek(declare, "Watchtower", &probeWatchtower, land);
    seek(declare, "Caves", &probeSinkhole, land);
    seek(declare, "Canopy", &probeCanopy, worlds);
    immutable Find[3] kinds = [Find.bunker, Find.lab, Find.geode];
    immutable string[3] titles = ["Buried bunker", "Buried lab", "Geode"];
    foreach (index, kind; kinds) {
        Sought sought = Sought(kind, land);
        seek(declare, titles[index], &probeFind, sought);
    }
    double from = 0;
    foreach (ref layer; worlds.voids.layers.slice()) {
        double until = from + VOID_SPAN;
        if (layer.until < until) {
            until = layer.until;
        }
        Depth depth = Depth((from + until) / 2);
        if (layer.title.text.length > 0) {
            seek(declare, layer.title.text, &probeUnderCrust, depth);
        }
        from = layer.until;
    }
    seek(declare, "Ruin", &probeRuin, worlds);
    seek(declare, "Temple", &probeTemple, worlds);
    seek(declare, "Bottom rock", &probeBottomRock);
    float under = -cast(float)((worlds.tuning.libraryCrust + VOID_SPAN) * declare.api.edgeCells(&declare.api));
    declareGround(declare, "Endless library", KindTag.of(worlds.library.ground.tag), Spot(BESIDE_LINE, BESIDE_LINE, under), Spot(0.5f, 0.5f, under));
}
