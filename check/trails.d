module check.trails;

import core.stdc.math : fabs, floor;
import check.aiming : aimAt;
import check.claims : Measure, Topic, claim;
import check.script : Script;
import walk = check.walk;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.units : Length;
import client.hosting : probeRelief;
import client.sights : firstCorner;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.material : Material, isOccluding;
import common.position : Position;
import common.worldgen.horospheres : ROOT;
import common.worldgen.structure : SiteFrame, edgeCells, forwarded, rootSite, siteOf;
import plugins.controls.bindings : Rules;
import plugins.mining.around : BlockSpot, spotAt;

enum size_t TRAIL_VERTICES = 400;
enum int TRAIL_SEEN_AT = 12;
enum int TRAIL_REACH = 8;
enum int LEAST_TRAIL_CELLS = 3;
enum int LAND_SWAY = 6;
enum int HOLE_TOP = -2;
enum int HOLE_DEEP = -5;
enum int WALL_TOP = 4;
immutable int[4] VERTEX_LOOKED = [-5, -1, 0, 4];
enum int COUNTER_NEAR = 10;
enum int COUNTER_FAR = 20;
enum int COUNTER_ASIDE = 12;
enum int COUNTER_STOOD = 2;
enum int COUNTER_SEEN = 7;
enum double COUNTER_WATCHED = 5;
enum int COUNTER_LEAST = 3;
enum int COUNTER_MOST = 6;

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

bool isPathAt(ref Script world, ref const Along along, int x, int z) {
    int lowest = along.groundAt(z) - LAND_SWAY;
    int y = along.groundAt(z) + LAND_SWAY;
    while (y >= lowest && !walk.isOf(cellAt(world, along.way, x, y, z), world.content.laid.worlds.packedDirt)) {
        y -= 1;
    }
    return y >= lowest;
}

struct Crossed {
    int cells;
    double middle = 0;
}

Crossed crossedAt(ref Script world, ref const Along along, int z) {
    Crossed made;
    foreach (x; -TRAIL_REACH .. TRAIL_REACH) {
        if (isPathAt(world, along, x, z)) {
            made.cells += 1;
            made.middle += x + 0.5;
        }
    }
    if (made.cells > 0) {
        made.middle /= made.cells;
    }
    return made;
}

bool isTrailAlong(ref Script world, ref const Along along) {
    return crossedAt(world, along, TRAIL_SEEN_AT).cells >= LEAST_TRAIL_CELLS || crossedAt(world, along, TRAIL_SEEN_AT - 1).cells >= LEAST_TRAIL_CELLS;
}

struct Found {
    Cell at;
    BlockSpot spot;
}

struct Cell {
    int x;
    int y;
    int z;
}

Maybe!Found foundAlong(ref Script world, ref const Along along, const(Material)[] wanted) {
    Maybe!Found found;
    foreach (z; 0 .. COUNTER_FAR) {
        foreach (y; along.groundAt(z) - LAND_SWAY .. along.groundAt(z) + LAND_SWAY) {
            foreach (x; -COUNTER_ASIDE .. COUNTER_ASIDE) {
                Maybe!Material held = cellAt(world, along.way, x, y, z);
                if (!found.exists && held.exists && isAmong(held.value, wanted)) {
                    found = Maybe!Found.of(Found(Cell(x, y, z), spotAt(world.game, walk.cellPosition(world, along.way, x, y, z)).value));
                }
            }
        }
    }
    return found;
}

bool isAmong(Material material, const(Material)[] wanted) {
    size_t index = 0;
    while (index < wanted.length && wanted[index] != material) {
        index += 1;
    }
    return index < wanted.length;
}

bool isCounterAlong(ref Script world, ref const Along along) {
    Material[1] notice = [world.content.laid.worlds.counterNotice];
    return foundAlong(world, along, notice[]).exists;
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
    uint places;
    uint counters;
    uint countedAfter;
    double widest = 0;
    Maybe!Along counted;
    Maybe!Along marked;
    Maybe!Along bare;
}

Ends endsNearStart(ref Script world) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    Ends seen;
    bool isLast(SiteFrame corner) {
        uint trodden = 0;
        Along last;
        foreach (way; walk.waysAt(*graph, corner)) {
            Along along = Along(way, graph.view.probeRelief(siteOf(way), ROOT), graph.view.probeRelief(siteOf(forwarded(way, 1)), ROOT), cells);
            if (isTrailAlong(world, along)) {
                trodden += 1;
                last = along;
                seen.widest = higherOf(seen.widest, fabs(crossedAt(world, along, TRAIL_SEEN_AT / 2).middle));
                if (!seen.counted.exists && isCounterAlong(world, along)) {
                    seen.counters += 1;
                    seen.counted = Maybe!Along.of(along);
                    seen.countedAfter = seen.vertices;
                }
            }
        }
        seen.vertices += 1;
        if (trodden > 0) {
            seen.trodden += 1;
        }
        if (trodden == 1) {
            seen.ends += 1;
            if (isBuiltOrOpen(world, last)) {
                seen.places += 1;
                seen.marked = Maybe!Along.of(last);
            } else {
                seen.bare = Maybe!Along.of(last);
            }
        }
        return seen.vertices == TRAIL_VERTICES;
    }
    firstCorner!isLast(*graph, rootSite(graph.anchorSlot), TRAIL_VERTICES);
    return seen;
}

enum float TRAIL_EYE = 30;
enum float TRAIL_EYE_ALONG = 10;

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

void standBefore(ref Script world, ref const Along along, ref const Found lever, int back) {
    int z = lever.at.z + back;
    world.game.placeAt(walk.columnPosition(world, along.way, lever.at.x + 0.5f, along.groundAt(z) + LAND_SWAY, z + 0.5f), Length(0));
    world.wait(walk.LANDING_SECONDS);
    aimAt(world, walk.cellPosition(world, along.way, lever.at.x, lever.at.y, lever.at.z));
    world.step();
}

Maybe!Found leverAlong(ref Script world, ref const Along along) {
    Material[1] lever = [world.blocks.lever];
    return foundAlong(world, along, lever[]);
}

int sideStoodOn(ref Script world, ref const Along along, ref const Found lever, int away) {
    if (cellAt(world, along.way, lever.at.x, lever.at.y, lever.at.z + 1).value == Material.none) {
        return away;
    } else {
        return -away;
    }
}

void trailCounter(ref Script world) {
    world.defaultWorld();
    Ends seen = endsNearStart(world);
    world.check(seen.counted.exists, "no counting machine stands beside a trail near the start");
    if (!world.isFailed) {
        Maybe!Found lever = leverAlong(world, seen.counted.value);
        world.check(lever.exists, "the counting machine has no lever");
        if (!world.isFailed) {
            standBefore(world, seen.counted.value, lever.value, sideStoodOn(world, seen.counted.value, lever.value, COUNTER_STOOD));
            bool stood = world.isOnGround();
            Maybe!Found before = foundAlong(world, seen.counted.value, world.blocks.digits[]);
            world.interact();
            world.wait(COUNTER_WATCHED);
            int counted = -1;
            Maybe!Found digit = foundAlong(world, seen.counted.value, world.blocks.digits[]);
            foreach (value, block; world.blocks.digits) {
                if (digit.exists && world.game.materialAt(digit.value.spot.chunk, digit.value.spot.cell).value == block) {
                    counted = cast(int) value;
                }
            }
            world.claim(Topic.signals, "Near the start a machine written in the circuit language stands beside a trail. A body standing before it can pull its lever, and it counts the seconds.", stood && !before.exists && counted >= COUNTER_LEAST && counted <= COUNTER_MOST, Measure.of("ground vertices from the start", seen.countedAfter), Measure.of("counted in five seconds", counted));
        }
    }
}

void trailCounterView(ref Script view) {
    view.defaultWorld();
    Ends seen = endsNearStart(view);
    view.check(seen.counted.exists, "no counting machine stands beside a trail near the start");
    if (!view.isFailed) {
        Maybe!Found lever = leverAlong(view, seen.counted.value);
        standBefore(view, seen.counted.value, lever.value, sideStoodOn(view, seen.counted.value, lever.value, COUNTER_STOOD));
        view.interact();
        view.wait(COUNTER_WATCHED);
        standBefore(view, seen.counted.value, lever.value, sideStoodOn(view, seen.counted.value, lever.value, COUNTER_SEEN));
    }
}

void trailEnds(ref Script world) {
    world.defaultWorld();
    Ends seen = endsNearStart(world);
    world.claim(Topic.navigation, "A trail on Worlds' ground joins two places: each end of one near the start is at something that stands or opens there, and none stops in the open.", seen.ends > 0 && seen.places == seen.ends, Measure.of("ground vertices looked at", seen.vertices), Measure.of("with a trail", seen.trodden), Measure.of("where one ends", seen.ends), Measure.of("at a place", seen.places));
    world.claim(Topic.navigation, "A trail curves: where it turns it leaves the straight line between two ground vertices.", seen.widest >= 1, Measure.of("blocks off the line, at most", seen.widest));
}
