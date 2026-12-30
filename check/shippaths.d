module check.shippaths;

import core.stdc.math : fabs;
import base.array : Array;
import base.hashmap : HashMap, Present;
import base.maybe : Maybe;
import base.units : Length;
import check.script : Script;
import walk = check.walk;
import client.growing : probeWorldSown;
import client.hosting : probeRelief;
import common.graph : Graph;
import common.material : Material;
import common.position : Position;
import common.worldgen.gravity : Gravity, Hold, ensureGravityAt;
import common.worldgen.horospheres : HorosphereId, ROOT, ensureHorospheresAt, ensureNeighbors;
import common.worldgen.site : Site, SitePart, Turn;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash, forwarded, frameOf, moveToLevel, rootSite, rootedCorner, siteOf, turnSite;
import plugins.ship.plugin : shipScene;
import plugins.ship.trunk : KEEL_FIRST_LANDING, KEEL_FLOOR, LANDINGS, footOn;
import plugins.turtle.turtle : floorDiv, floorMod;

enum int SHIP_SCENE_AHEAD = 3;
enum uint MOST_SOWN_SEARCHED = 2187;
enum size_t MOST_SOWN_KEPT = 16;
enum float DOOR_STAND_LIFT = 0.06f;
enum int TRUNK_CHECKED_CELLS = 72;
enum int TRUNK_SHELL_LOW = -5;
enum int TRUNK_SHELL_HIGH = 4;
enum int TRUNK_CROSS = TRUNK_SHELL_HIGH - TRUNK_SHELL_LOW + 1;
enum int TRUNK_LANDING_CELLS = 24;
enum int TRUNK_KEEL_CHECKED_TO = LANDINGS * TRUNK_LANDING_CELLS + KEEL_FLOOR;
enum int TRUNK_KEEL_CHECKED_FROM = KEEL_FIRST_LANDING * TRUNK_LANDING_CELLS;
enum size_t TRUNK_SAMPLES = cast(size_t)(TRUNK_CHECKED_CELLS + TRUNK_KEEL_CHECKED_TO - TRUNK_KEEL_CHECKED_FROM) * TRUNK_CROSS * TRUNK_CROSS;
enum uint TRUNK_LANDINGS = LANDINGS;
enum float TRUNK_STAND_X = -2.5f;
enum int SHIP_LINK_EDGES = 28;
enum int SHIP_CABIN_MIDDLE = 14;
enum uint SHIP_PIVOTS_CHECKED = 40;
enum uint SHIP_CABIN_KINDS = 3;
enum float SHIP_PROBE_X = 2.5f;
enum float SHIP_PROBE_Y = 6.5f;
enum float SHIP_WEIGHT_AGREES = 0.002f;
enum float SHIP_PIVOT_WEIGHT = 0.02f;
enum float SHIP_PIVOT_PROBE = 12.5f;
immutable float[SHIP_CABIN_KINDS] SHIP_WEIGHTS = [1.0f, 1.4f, 1.8f];
enum double SHIP_TURN_SECONDS = 43;
enum double SHIP_SLOW_TURN_SECONDS = 45;
enum float SHIP_SLOW_SHARE = (SHIP_TURN_SECONDS / SHIP_SLOW_TURN_SECONDS) * (SHIP_TURN_SECONDS / SHIP_SLOW_TURN_SECONDS);
enum uint SHIP_PIVOT_TURNS = 4;
enum uint SHIP_BACK_TURNS = 2;
enum int SHIP_KEEL_EDGE = 14;
enum uint SHIP_LIGHT = 0;
enum uint SHIP_MIDDLE = 1;
enum uint SHIP_HEAVY = 2;
enum float SHIP_OUT_X = -22;
enum float SHIP_DOOR_Y = -3;
enum int SHIP_HUB_FLOOR = 4;
enum int SHIP_FIRST_CABIN_EDGE = 8;
enum int SHIP_CABIN_EDGES = 12;

enum ShipFoot : ubyte {
    scene,
    found,
}

enum Bend : ubyte {
    straight,
    down,
    up,
}

enum Branch : ubyte {
    first,
    last,
}

enum Weighed : ubyte {
    middle,
    other,
}

struct NodeKey {
    ulong vertex;

    size_t toHash() const {
        return cast(size_t) vertex;
    }
}

struct SownSearch {
    Maybe!SiteFrame first;
    uint searched;
    uint sown;
    SiteFrame[MOST_SOWN_KEPT] kept;
}

void enterShip(ref Script world) {
    world.scene(shipScene(&world.content.places.ship));
}

SownSearch searchSown(ref Script world, uint most, uint wanted) {
    Graph* graph = &world.game.world.graph;
    return searchSownFrom(world, rootSite(graph.anchorSlot), ROOT, most, wanted);
}

SownSearch searchSownFrom(ref Script world, SiteFrame from, HorosphereId over, uint most, uint wanted) {
    Graph* graph = &world.game.world.graph;
    SiteFrame[MOST_SOWN_SEARCHED] sites;
    HashMap!(NodeKey, Present) seen;
    sites[0] = graph.view.moveToLevel(from, 0);
    seen.insert(NodeKey(graph.view.ensureSiteHash(sites[0], SitePart.vertex)), Present.init);
    size_t count = 1;
    SownSearch found;
    while (found.sown < wanted && found.searched < most && found.searched < count) {
        SiteFrame site = sites[found.searched];
        found.searched += 1;
        Site ground;
        graph.view.ensureHorospheresAt(graph.view.rootedCorner(site.node, site.corner).key.slot);
        if ((*graph).probeWorldSown(siteOf(site), over, &ground)) {
            if (!found.first.exists) {
                found.first = Maybe!SiteFrame.of(frameOf(ground));
            }
            if (found.sown < MOST_SOWN_KEPT) {
                found.kept[found.sown] = frameOf(ground);
            }
            found.sown += 1;
        }
        foreach (neighbor; graph.view.ensureNeighbors(site)) {
            SiteFrame level = graph.view.moveToLevel(neighbor, 0);
            NodeKey key = NodeKey(graph.view.ensureSiteHash(level, SitePart.vertex));
            if (count < sites.length && seen.find(key) is null) {
                seen.insert(key, Present.init);
                sites[count] = level;
                count += 1;
            }
        }
    }
    seen.release();
    return found;
}

SiteFrame shipGround(ref Script world, ShipFoot foot) {
    Graph* graph = &world.game.world.graph;
    final switch (foot) {
        case ShipFoot.scene:
            return graph.view.moveToLevel(forwarded(rootSite(graph.anchorSlot), SHIP_SCENE_AHEAD), 0);
        case ShipFoot.found:
            SownSearch search = searchSown(world, MOST_SOWN_SEARCHED, 1);
            world.check(search.first.exists, "no ship's foot stands among the %u ground vertices nearest the start", search.searched);
            if (search.first.exists) {
                return search.first.value;
            } else {
                return rootSite(graph.anchorSlot);
            }
    }
}

Bend shipBendAfter(int edge) {
    if (edge == 0 || edge == SHIP_LINK_EDGES - 2) {
        return Bend.down;
    } else if (edge == SHIP_FIRST_CABIN_EDGE - 1 || edge == SHIP_FIRST_CABIN_EDGE + SHIP_CABIN_EDGES - 1) {
        return Bend.up;
    } else {
        return Bend.straight;
    }
}

SiteFrame shipOnward(ref Graph graph, SiteFrame path, int edge) {
    SiteFrame next = forwarded(path, 1);
    final switch (shipBendAfter(edge)) {
        case Bend.straight:
            return next;
        case Bend.down:
            return graph.view.turnSite(next, Turn.pitchDown);
        case Bend.up:
            return graph.view.turnSite(next, Turn.pitchUp);
    }
}

SiteFrame shipBack(ref Graph graph, SiteFrame path, int edge) {
    final switch (shipBendAfter(edge - 1)) {
        case Bend.straight:
            return forwarded(path, -1);
        case Bend.down:
            return forwarded(graph.view.turnSite(path, Turn.pitchUp), -1);
        case Bend.up:
            return forwarded(graph.view.turnSite(path, Turn.pitchDown), -1);
    }
}

SiteFrame shipPath(ref Script world, SiteFrame arm, int edge) {
    Graph* graph = &world.game.world.graph;
    SiteFrame path = arm;
    foreach (walked; 0 .. edge) {
        path = shipOnward(*graph, path, walked);
    }
    return graph.view.moveToLevel(path, 0);
}

SiteFrame shipBeyond(ref Script world, SiteFrame arm) {
    return world.game.world.graph.view.moveToLevel(forwarded(shipPath(world, arm, SHIP_LINK_EDGES - 1), 1), 0);
}

SiteFrame shipHome(ref Script world, ShipFoot foot) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, foot), Turn.pitchUp);
    SiteFrame top = graph.view.moveToLevel(forwarded(up, TRUNK_LANDINGS), 0);
    SiteFrame path = graph.view.turnSite(top, Turn.pitchDown);
    foreach_reverse (edge; 1 .. SHIP_CABIN_MIDDLE + 1) {
        path = shipBack(*graph, path, edge);
    }
    return graph.view.moveToLevel(path, 0);
}

Position trunkSpot(ref Script world, SiteFrame up, float x, float y, int height) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    SiteFrame near = graph.view.moveToLevel(forwarded(up, floorDiv(height, cells)), 0);
    return walk.columnPosition(world, near, x, y, floorMod(height, cells));
}

HorosphereId moonAt(ref Script world, Position at) {
    Graph* graph = &world.game.world.graph;
    (*graph).ensureGravityAt(at);
    HorosphereId moon = ROOT;
    foreach (near; graph.horospheres.horospheresAt(graph.slotOf(at.node).value)) {
        if (graph.horospheres.isDropped(near.horosphere)) {
            moon = near.horosphere;
        }
    }
    return moon;
}

int trunkFoot(ref Script world, SiteFrame up) {
    return footOn(world.game.world.graph.view.probeRelief(siteOf(up), moonAt(world, trunkSpot(world, up, 0, 0, 0))));
}

int trunkSampleHeight(int layer) {
    if (layer < TRUNK_CHECKED_CELLS) {
        return layer;
    } else {
        return TRUNK_KEEL_CHECKED_FROM + layer - TRUNK_CHECKED_CELLS;
    }
}

void sampleTrunk(ref Script world, ShipFoot foot, ref Array!Material into) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(shipGround(world, foot), Turn.pitchUp);
    int cells = edgeCells(graph.layout.dimension);
    int layers = cast(int)(TRUNK_SAMPLES / (TRUNK_CROSS * TRUNK_CROSS));
    foreach (layer; 0 .. layers) {
        int height = trunkSampleHeight(layer);
        SiteFrame near = graph.view.moveToLevel(forwarded(up, height / cells), 0);
        world.game.generateWithin(walk.cellPosition(world, near, 0, 0, height % cells), Length(TRUNK_CROSS * world.game.blockLength().value));
        foreach (x; TRUNK_SHELL_LOW .. TRUNK_SHELL_HIGH + 1) {
            foreach (y; TRUNK_SHELL_LOW .. TRUNK_SHELL_HIGH + 1) {
                Maybe!Material held = walk.generatedAt(world, walk.cellPosition(world, near, x, y, height % cells));
                if (held.exists) {
                    into.append(held.value);
                } else {
                    into.append(Material.none);
                }
            }
        }
    }
}

Gravity shipGravityAt(ref Script world, SiteFrame arm, int edge, float cell) {
    SiteFrame near = shipPath(world, arm, edge);
    return world.game.world.graph.ensureGravityAt(walk.columnPosition(world, near, SHIP_PROBE_X, SHIP_PROBE_Y, cell));
}

bool isSlowCabinWeight(float strength, uint kind) {
    return fabs(strength - SHIP_WEIGHTS[kind] * SHIP_SLOW_SHARE) < SHIP_WEIGHT_AGREES;
}

Maybe!uint cabinKindOf(Gravity gravity) {
    uint kind = 0;
    while (kind < SHIP_CABIN_KINDS && !(fabs(gravity.strength - SHIP_WEIGHTS[kind]) < SHIP_WEIGHT_AGREES) && !isSlowCabinWeight(gravity.strength, kind)) {
        kind += 1;
    }
    if (gravity.hold == Hold.declared && kind < SHIP_CABIN_KINDS) {
        return Maybe!uint.of(kind);
    } else {
        return Maybe!uint.init;
    }
}

SiteFrame onwardArm(ref Script world, SiteFrame pivot, Branch branch, uint arrived) {
    Graph* graph = &world.game.world.graph;
    SiteFrame heading = pivot;
    SiteFrame chosen = pivot;
    uint found = 0;
    foreach (turned; 0 .. SHIP_PIVOT_TURNS) {
        bool back = arrived == 1 && turned == SHIP_BACK_TURNS;
        if (!back && cabinKindOf(shipGravityAt(world, heading, SHIP_CABIN_MIDDLE, SHIP_PROBE_X)).exists) {
            if (found == 0 || branch == Branch.last) {
                chosen = heading;
            }
            found += 1;
        }
        heading = graph.view.turnSite(heading, Turn.right);
    }
    world.check(found > 0, "a pivot of the Ship has no module to go on by");
    return chosen;
}

SiteFrame shipArm(ref Script world, ShipFoot foot, uint wanted) {
    return cabinArm(world, shipHome(world, foot), wanted);
}

SiteFrame cabinArm(ref Script world, SiteFrame pivot, uint wanted) {
    Graph* graph = &world.game.world.graph;
    SiteFrame heading = pivot;
    uint turned = 0;
    while (turned < SHIP_PIVOT_TURNS && !isCabinArm(world, heading, wanted)) {
        heading = graph.view.turnSite(heading, Turn.right);
        turned += 1;
    }
    world.check(turned < SHIP_PIVOT_TURNS, "a pivot of the Ship has no module of kind %u", wanted);
    return heading;
}

bool isCabinArm(ref Script world, SiteFrame arm, uint wanted) {
    Maybe!uint kind = cabinKindOf(shipGravityAt(world, arm, SHIP_CABIN_MIDDLE, SHIP_PROBE_X));
    return kind.exists && kind.value == wanted;
}

SiteFrame otherTrunkUp(ref Script world, ShipFoot foot, uint kind) {
    return trunkUpFrom(world, shipArm(world, foot, kind));
}

bool isWeighed(uint kind, Weighed wanted) {
    final switch (wanted) {
        case Weighed.middle:
            return kind == SHIP_MIDDLE;
        case Weighed.other:
            return kind != SHIP_MIDDLE;
    }
}

SiteFrame armOfKind(ref Script world, SiteFrame pivot, Weighed wanted, uint skipped) {
    Graph* graph = &world.game.world.graph;
    SiteFrame heading = pivot;
    SiteFrame chosen = pivot;
    uint found = 0;
    foreach (turned; 0 .. SHIP_PIVOT_TURNS) {
        Maybe!uint kind = cabinKindOf(shipGravityAt(world, heading, SHIP_CABIN_MIDDLE, SHIP_PROBE_X));
        if (turned != skipped && kind.exists && isWeighed(kind.value, wanted) && found == 0) {
            chosen = heading;
            found += 1;
        }
        heading = graph.view.turnSite(heading, Turn.right);
    }
    world.check(found == 1, "a pivot of the Ship has no arm of the kind wanted");
    return chosen;
}

SiteFrame middleArmBeyond(ref Script world, ShipFoot foot) {
    SiteFrame pivot = shipBeyond(world, armOfKind(world, shipHome(world, foot), Weighed.other, SHIP_PIVOT_TURNS));
    return armOfKind(world, pivot, Weighed.middle, SHIP_BACK_TURNS);
}

SiteFrame trunkUpFrom(ref Script world, SiteFrame arm) {
    Graph* graph = &world.game.world.graph;
    SiteFrame keel = shipPath(world, arm, SHIP_KEEL_EDGE);
    SiteFrame down = graph.view.turnSite(keel, Turn.pitchDown);
    SiteFrame bottom = graph.view.moveToLevel(forwarded(down, TRUNK_LANDINGS), 0);
    return graph.view.turnSite(graph.view.turnSite(bottom, Turn.pitchUp), Turn.pitchUp);
}
