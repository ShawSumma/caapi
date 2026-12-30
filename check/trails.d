module check.trails;

import core.stdc.math : floor;
import check.aiming : aimAt;
import check.claims : Measure, Topic, claim;
import check.script : Script;
import walk = check.walk;
import base.maybe : Maybe;
import base.units : Length;
import client.hosting : probeRelief;
import client.sights : firstCorner;
import common.graph : Graph;
import common.material : Material, has, isOccluding;
import common.position : Position;
import common.worldgen.horospheres : ROOT;
import common.worldgen.structure : SiteFrame, edgeCells, forwarded, rootSite, siteOf;
import common.character.controller : MovementMode;
import plugins.game.bindings : Rules;
import plugins.worlds.trails : CAIRN_HEIGHT, TRAIL_HALF, TRAIL_SHORT;

enum size_t TRAIL_VERTICES = 400;
enum int TRAIL_SEEN_AT = 13;
enum int TRAIL_SEEN_AGAIN = 15;
enum int TRAIL_SEEN_NEAR = 9;
enum uint TRAIL_WAYS = 4;
enum int LAND_SWAY = 6;
enum int HOLE_TOP = -2;
enum int HOLE_DEEP = -5;
enum int WALL_TOP = 4;
immutable int[4] VERTEX_LOOKED = [-5, -1, 0, 4];

struct Along {
    SiteFrame way;
    double near = 0;
    double far = 0;
    int cells;

    int groundAt(int z) const {
        return cast(int) floor(near + (far - near) * z / cells);
    }
}

Maybe!Material cellAt(ref Script world, SiteFrame way, int x, int y, int z) {
    Position at = walk.cellPosition(world, way, x, y, z);
    world.game.generateWithin(at, Length(0));
    return walk.generatedAt(world, at);
}

Maybe!int gravelTop(ref Script world, ref const Along along, int x, int z) {
    int lowest = along.groundAt(z) - LAND_SWAY;
    int y = along.groundAt(z) + LAND_SWAY;
    while (y >= lowest && !walk.isOf(cellAt(world, along.way, x, y, z), world.base.gravel)) {
        y -= 1;
    }
    if (y >= lowest) {
        return Maybe!int.of(y);
    } else {
        return Maybe!int.init;
    }
}

bool isTrailAcross(ref Script world, ref const Along along, int z) {
    int x = -TRAIL_HALF - 1;
    while (x <= TRAIL_HALF && gravelTop(world, along, x, z).exists == (x >= -TRAIL_HALF && x < TRAIL_HALF)) {
        x += 1;
    }
    return x > TRAIL_HALF;
}

bool isTrailAlong(ref Script world, ref const Along along) {
    return (isTrailAcross(world, along, TRAIL_SEEN_AT) && isTrailAcross(world, along, TRAIL_SEEN_AGAIN)) || (isTrailAcross(world, along, TRAIL_SEEN_NEAR) && isTrailAcross(world, along, TRAIL_SEEN_NEAR + 1));
}

bool isCairnAlong(ref Script world, ref const Along along) {
    bool found = false;
    foreach (z; 1 .. TRAIL_SHORT) {
        int ground = along.groundAt(z);
        int tall = 0;
        foreach (y; ground - LAND_SWAY .. ground + LAND_SWAY) {
            if (walk.isOf(cellAt(world, along.way, 0, y, z), world.base.andesite) && !world.game.character.solid.has(cellAt(world, along.way, TRAIL_HALF, y, z).value)) {
                tall += 1;
            }
        }
        found = found || tall >= CAIRN_HEIGHT - 1;
    }
    return found;
}

bool isBuiltOrOpen(ref Script world, ref const Along along) {
    int ground = along.groundAt(0);
    bool found = false;
    foreach (x; VERTEX_LOOKED) {
        foreach (z; VERTEX_LOOKED) {
            foreach (y; ground + HOLE_DEEP .. ground + HOLE_TOP + 1) {
                found = found || walk.isOf(cellAt(world, along.way, x, y, z), Material.none);
            }
            foreach (y; ground + 1 .. ground + WALL_TOP + 1) {
                Maybe!Material held = cellAt(world, along.way, x, y, z);
                found = found || (held.exists && held.value != Material.none && world.game.loaded.materials.isOccluding(held.value));
            }
        }
    }
    return found;
}

struct Ends {
    uint vertices;
    uint trodden;
    uint ends;
    uint cairns;
    uint places;
    Maybe!Along marked;
    Maybe!Along bare;
}

Ends endsNearStart(ref Script world) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    Ends seen;
    bool isLast(SiteFrame corner) {
        uint trodden = 0;
        uint gravelly = 0;
        Along last;
        foreach (way; walk.waysAt(*graph, corner)) {
            Along along = Along(way, graph.view.probeRelief(siteOf(way), ROOT), graph.view.probeRelief(siteOf(forwarded(way, 1)), ROOT), cells);
            if (isTrailAlong(world, along)) {
                trodden += 1;
                last = along;
            } else if (gravelTop(world, along, 0, TRAIL_SEEN_AT).exists || gravelTop(world, along, 0, TRAIL_SEEN_NEAR).exists) {
                gravelly += 1;
            }
        }
        seen.vertices += 1;
        if (trodden > 0) {
            seen.trodden += 1;
        }
        if (trodden == 1 && gravelly == 0) {
            seen.ends += 1;
            if (isCairnAlong(world, last)) {
                seen.cairns += 1;
                seen.marked = Maybe!Along.of(last);
            } else if (isBuiltOrOpen(world, last)) {
                seen.places += 1;
            } else {
                seen.bare = Maybe!Along.of(last);
            }
        }
        return seen.vertices == TRAIL_VERTICES;
    }
    firstCorner!isLast(*graph, rootSite(graph.anchorSlot), TRAIL_VERTICES);
    return seen;
}

enum float TRAIL_EYE = 9;
enum float TRAIL_EYE_ALONG = 14;

void trailEndView(ref Script view) {
    view.defaultWorld();
    Ends seen = endsNearStart(view);
    Maybe!Along end = seen.marked;
    if (seen.bare.exists) {
        end = seen.bare;
    }
    view.check(end.exists, "no trail ends near where Worlds starts");
    if (!view.isFailed) {
        int ground = end.value.groundAt(0);
        view.game.rules = Rules.creative;
        view.mode(MovementMode.noclip);
        view.game.placeAt(walk.columnPosition(view, end.value.way, 0, ground + TRAIL_EYE, TRAIL_EYE_ALONG), Length(0));
        view.step();
        aimAt(view, walk.columnPosition(view, end.value.way, 0, ground, 0));
        view.step();
    }
}

void trailEnds(ref Script world) {
    world.defaultWorld();
    Ends seen = endsNearStart(world);
    world.claim(Topic.navigation, "A trail on Worlds' ground never just stops: each end of one near the start is at a cairn, or at something that stands or opens there.", seen.cairns > 0 && seen.cairns + seen.places == seen.ends, Measure.of("ground vertices looked at", seen.vertices), Measure.of("with a trail", seen.trodden), Measure.of("where one ends", seen.ends), Measure.of("at a cairn", seen.cairns), Measure.of("at a cave or a building", seen.places));
}
