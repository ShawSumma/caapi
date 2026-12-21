module app.scripts.escher;

import core.stdc.math : floor;
import base.maybe : Maybe;
import base.units : Length;
import common.character.controller : MovementMode;
import plugins.game.beacons : sightingOfPlace;
import plugins.game.keys : Key;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.horospheres : HorosphereStage, ROOT, edgeOf;
import common.worldgen.structure : SiteFrame, edgeCells, forwarded, moveToLevel, turnSite;
import contract.material : Material;
import contract.site : Spot, Turn;
import plugins.turtle.turtle : Cell, higherOf, lowerOf;
import plugins.worlds.escherstairs : Staircase, staircaseOf;
import app.scripts.tests : MOST_SOWN_KEPT, MOST_SOWN_SEARCHED, SownSearch;
import app.script : Script, degrees;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.tilt : setUnderFoot;
import walk = app.scripts.walk;

enum float ROCK_EDGES = 5;
enum float VOID_EDGES = 3;
enum float BAND = 0.5f;
enum int FLOOR_CELL = -4;
enum int CEILING_CELL = 3;

enum string ESCHER_SIGHT = "the Escher world";
enum float ESCHER_PULL = 0.95f;

void inWorlds(ref Script world) {
    import client.sights : sightAt, sightCount;
    import common.worldgen.gravity : gravityAt;
    import common.worldgen.horospheres : Grounds, groundsIn;
    import geometry.lorentz : Point;
    import base.vector3 : dot;
    import contract.tags : KindTag;
    import plugins.escher.escher : ESCHER_TAG;
    import plugins.game.finding : startAtSight;
    world.defaultWorld();
    walk.spawn(world);
    uint index = 0;
    while (index < sightCount(world.game.world.graph) && sightAt(world.game.world.graph, index).title != ESCHER_SIGHT) {
        index += 1;
    }
    world.check(index < sightCount(world.game.world.graph), "Worlds declares no place called %s", ESCHER_SIGHT.ptr);
    if (!world.isFailed) {
        startAtSight(world.game, index);
        world.wait(walk.LANDING_SECONDS);
        Position at = world.game.characterState.position;
        Grounds grounds = world.game.world.graph.groundsIn(world.game.world.graph.slotOf(at.node).value);
        uint found = 0;
        while (found < grounds.count && world.game.world.graph.horospheres.tagOf(grounds.items[found].horosphere) != KindTag.of(ESCHER_TAG)) {
            found += 1;
        }
        world.check(found < grounds.count, "the body arrived away from the Escher ground");
        if (!world.isFailed) {
            float cells = grounds.items[found].surface.distanceTo(at.local * Point!float.origin()) / world.game.blockLength().value;
            float along = gravityAt(world.game.world.graph, at).up.dot(grounds.items[found].surface.upAt(at.local));
            world.claim(Topic.structures, "Worlds holds the Escher world as a ground dropped a little under the backrooms: arriving there, the body stands under the Escher ground's plane, pulled along its up.", world.isOnGround() && cells < 0 && along > ESCHER_PULL, Measure.of("blocks over the Escher plane", cells), Measure.of("pull along the Escher ground's up", along));
        }
    }
}

void onlyUnderBackrooms(ref Script world) {
    import client.sights : sightAt, sightCount;
    import contract.tags : KindTag;
    import plugins.escher.escher : ESCHER_TAG;
    import plugins.game.finding : startAtSight;
    import plugins.horospheres.horospheres : BACKROOMS_TAG;
    world.defaultWorld();
    walk.spawn(world);
    uint index = 0;
    while (index < sightCount(world.game.world.graph) && sightAt(world.game.world.graph, index).title != ESCHER_SIGHT) {
        index += 1;
    }
    world.check(index < sightCount(world.game.world.graph), "Worlds declares no place called %s", ESCHER_SIGHT.ptr);
    if (!world.isFailed) {
        startAtSight(world.game, index);
        world.wait(walk.LANDING_SECONDS);
        uint escherGrounds = 0;
        uint underBackrooms = 0;
        foreach (ref const node, ref dropped; world.game.world.graph.horospheres.droppedAt) {
            if (world.game.world.graph.horospheres.tagOf(dropped.horosphere) == KindTag.of(ESCHER_TAG)) {
                escherGrounds += 1;
                foreach (ref risen; world.game.world.graph.horospheres.horospheres.slice()) {
                    if (risen.stage != HorosphereStage.free && world.game.world.graph.horospheres.kinds.ptr[risen.kind].tag == BACKROOMS_TAG && world.game.world.graph.idAt(risen.footNode) == node) {
                        underBackrooms += 1;
                    }
                }
            }
        }
        world.claim(Topic.structures, "The Escher world lies only under the backrooms: every Escher ground there is dropped from the foot of a backrooms ground.", escherGrounds > 0 && underBackrooms == escherGrounds, Measure.of("Escher grounds", escherGrounds), Measure.of("dropped from a backrooms foot", underBackrooms));
    }
}

enum float IN_HOLE = -0.5f;
enum float STAND_OVER = 1.5f;
immutable Cell PIT = Cell(-1, -1);
immutable Cell BESIDE_PIT = Cell(-6, -3);
enum double DROP_SECONDS = 6;

enum Opening : ubyte {
    open,
    filled,
}

bool isOpening(ref Script world, SiteFrame up, Cell at, int depth, Opening wanted) {
    Position cell = walk.cellPosition(world, up, at.x, at.y, depth);
    world.game.generateWithin(cell, Length(world.game.blockLength().value));
    Maybe!Material held = walk.generatedAt(world, cell);
    bool open = !held.exists || held.value == Material.none;
    final switch (wanted) {
        case Opening.open:
            return open;
        case Opening.filled:
            return !open;
    }
}

int firstAbove(ref Script world, SiteFrame up, Cell at, int from, Opening wanted) {
    int depth = from;
    while (depth < 0 && !isOpening(world, up, at, depth, wanted)) {
        depth += 1;
    }
    return depth;
}

void dropFromBackrooms(ref Script world) {
    import client.sights : sightAt, sightCount;
    import common.worldgen.gravity : gravityAt;
    import common.worldgen.horospheres : Grounds, HorosphereId, groundsIn;
    import common.worldgen.structure : SiteFrame, moveToLevel, turnSite;
    import geometry.lorentz : Point;
    import base.vector3 : dot;
    import contract.tags : KindTag;
    import plugins.escher.escher : ESCHER_TAG;
    import plugins.game.finding : startAtSight;
    import plugins.horospheres.horospheres : BACKROOMS_TAG;
    import plugins.worlds.underground : ESCHER_DROP;
    world.defaultWorld();
    walk.spawn(world);
    uint index = 0;
    while (index < sightCount(world.game.world.graph) && sightAt(world.game.world.graph, index).title != ESCHER_SIGHT) {
        index += 1;
    }
    world.check(index < sightCount(world.game.world.graph), "Worlds declares no place called %s", ESCHER_SIGHT.ptr);
    if (!world.isFailed) {
        startAtSight(world.game, index);
        world.wait(walk.LANDING_SECONDS);
        Grounds grounds = world.game.world.graph.groundsIn(world.game.world.graph.slotOf(world.game.characterState.position.node).value);
        Maybe!HorosphereId escherGround;
        foreach (ground; grounds.items[0 .. grounds.count]) {
            if (world.game.world.graph.horospheres.tagOf(ground.horosphere) == KindTag.of(ESCHER_TAG)) {
                escherGround = Maybe!HorosphereId.of(ground.horosphere);
            }
        }
        Maybe!SiteFrame backroomsFoot;
        foreach (ref const node, ref dropped; world.game.world.graph.horospheres.droppedAt) {
            if (escherGround.exists && dropped.horosphere == escherGround.value) {
                foreach (ref risen; world.game.world.graph.horospheres.horospheres.slice()) {
                    if (risen.stage != HorosphereStage.free && world.game.world.graph.horospheres.kinds.ptr[risen.kind].tag == BACKROOMS_TAG && world.game.world.graph.idAt(risen.footNode) == node) {
                        backroomsFoot = Maybe!SiteFrame.of(risen.foot);
                    }
                }
            }
        }
        world.check(backroomsFoot.exists, "found no backrooms ground over the Escher ground");
        if (!world.isFailed) {
            SiteFrame up = world.game.world.graph.view.moveToLevel(world.game.world.graph.view.turnSite(backroomsFoot.value, Turn.pitchUp), 0);
            int bottom = -cast(int)(ESCHER_DROP * edgeCells(world.game.world.graph.layout.dimension));
            int deepest = firstAbove(world, up, BESIDE_PIT, bottom + CEILING_CELL + 1, Opening.open) - 1;
            uint blocking = 0;
            foreach (z; bottom + CEILING_CELL .. deepest + 1) {
                if (isOpening(world, up, PIT, z, Opening.filled)) {
                    blocking += 1;
                }
            }
            world.game.placeAt(walk.columnPosition(world, up, IN_HOLE, IN_HOLE, deepest + STAND_OVER), Length(0));
            world.wait(DROP_SECONDS);
            Position at = world.game.characterState.position;
            Grounds under = world.game.world.graph.groundsIn(world.game.world.graph.slotOf(at.node).value);
            uint found = 0;
            while (found < under.count && under.items[found].horosphere != escherGround.value) {
                found += 1;
            }
            uint over = 0;
            while (over < under.count && world.game.world.graph.horospheres.tagOf(under.items[over].horosphere) != KindTag.of(BACKROOMS_TAG)) {
                over += 1;
            }
            world.check(found < under.count && over < under.count, "the drop ended away from the Escher ground or the backrooms over it");
            if (!world.isFailed) {
                float cells = under.items[found].surface.distanceTo(at.local * Point!float.origin()) / world.game.blockLength().value;
                float backrooms = under.items[over].surface.distanceTo(at.local * Point!float.origin()) / world.game.blockLength().value;
                float along = gravityAt(world.game.world.graph, at).up.dot(under.items[found].surface.upAt(at.local));
                world.claim(Topic.structures, "The pit at the backrooms' foot opens through the floor of their deepest level and on down through the rock, and a body that steps into it there falls into the Escher world's first room, where it stands under the Escher ground's plane.", world.isOnGround() && cells < 0 && along > ESCHER_PULL && blocking == 0, Measure.of("stands on", walk.nameOf(world,walk.lookBelow(world))), Measure.of("cell of the deepest floor beside the pit", deepest), Measure.of("filled cells in the pit from there to the first room's ceiling", blocking), Measure.of("blocks over the backrooms plane", backrooms), Measure.of("blocks over the Escher plane", cells), Measure.of("pull along the Escher ground's up", along));
            }
        }
    }
}

enum float CENSUS_EDGES = 3;

void sownStaircases(ref Script world) {
    import client.sights : sightAt, sightCount;
    import common.worldgen.blueprint : Spin, Zone;
    import plugins.game.finding : startAtSight;
    world.defaultWorld();
    walk.spawn(world);
    uint index = 0;
    while (index < sightCount(world.game.world.graph) && sightAt(world.game.world.graph, index).title != ESCHER_SIGHT) {
        index += 1;
    }
    world.check(index < sightCount(world.game.world.graph), "Worlds declares no place called %s", ESCHER_SIGHT.ptr);
    if (!world.isFailed) {
        startAtSight(world.game, index);
        world.wait(walk.LANDING_SECONDS);
        world.game.generateWithin(world.game.characterState.position, Length(CENSUS_EDGES * world.game.world.graph.view.edgeOf()));
        uint[64] authors;
        uint found = 0;
        uint zones = 0;
        foreach (ref const Zone zone; world.game.world.graph.structures.blueprint.zones.slice()) {
            if (zone.spin == Spin.still) {
                zones += 1;
                uint seen = 0;
                while (seen < found && authors[seen] != zone.author) {
                    seen += 1;
                }
                if (seen == found && found < authors.length) {
                    authors[found] = zone.author;
                    found += 1;
                }
            }
        }
        world.claim(Topic.structures, "Staircases are sown among the Escher world's rooms: around a place under the backrooms, some room vertices hold one, each declaring its own downs.", found > 0, Measure.of("staircases", found), Measure.of("still zones", zones), Measure.of("edges generated around", CENSUS_EDGES));
    }
}

enum uint MOST_SOWN_LOOKED = MOST_SOWN_SEARCHED;
enum double STAIRCASE_PITCH = 10;

SownSearch sownStaircasesNear(ref Script world, uint wanted) {
    import client.sights : sightAt, sightCount;
    import common.worldgen.horospheres : Grounds, groundsIn;
    import contract.tags : KindTag;
    import plugins.escher.escher : ESCHER_TAG;
    import plugins.game.finding : startAtSight;
    import app.scripts.tests : searchSownFrom;
    world.defaultWorld();
    walk.spawn(world);
    uint index = 0;
    while (index < sightCount(world.game.world.graph) && sightAt(world.game.world.graph, index).title != ESCHER_SIGHT) {
        index += 1;
    }
    world.check(index < sightCount(world.game.world.graph), "Worlds declares no place called %s", ESCHER_SIGHT.ptr);
    SownSearch found;
    if (!world.isFailed) {
        startAtSight(world.game, index);
        world.wait(walk.LANDING_SECONDS);
        Grounds grounds = world.game.world.graph.groundsIn(world.game.world.graph.slotOf(world.game.characterState.position.node).value);
        foreach (ground; grounds.items[0 .. grounds.count]) {
            if (!found.first.exists && world.game.world.graph.horospheres.tagOf(ground.horosphere) == KindTag.of(ESCHER_TAG)) {
                found = searchSownFrom(world, world.game.world.graph.horospheres.horosphere(ground.horosphere).foot, ground.horosphere, MOST_SOWN_LOOKED, wanted);
            }
        }
        world.check(found.first.exists, "no staircase is sown among %u Escher vertices around the arrival", MOST_SOWN_LOOKED);
    }
    return found;
}

Maybe!SiteFrame sownOfKind(ref Script world, ref const SownSearch sown, Staircase kind) {
    import contract.site : SitePart;
    import common.worldgen.structure : ensureSiteHash;
    uint index = 0;
    uint kept = cast(uint) lowerOf(sown.sown, MOST_SOWN_KEPT);
    while (index < kept && staircaseOf(world.game.world.graph.view.ensureSiteHash(sown.kept[index], SitePart.vertex)) != kind) {
        index += 1;
    }
    if (index < kept) {
        return Maybe!SiteFrame.of(sown.kept[index]);
    } else {
        return Maybe!SiteFrame.init;
    }
}

enum int ENTRY_DROP = -1 - FLOOR_CELL;
enum float INSIDE_DOOR = 2;
enum float OUT_IN_ROOM = TREAD_STEPS * ENTRY_DROP;
enum float TREAD_STEPS = 2;
enum float ENTRY_CLIMB_SHARE = 1;
enum float ENTRY_CLIMB_SLACK = 0.5f;

immutable string[Staircase.max + 1] STAIRCASE_NAMES = [Staircase.alwaysUp: "an always-up loop", Staircase.mobius: "a Mobius walkway", Staircase.threeDowns: "a hall of three downs"];

void intoStaircase(ref Script world) {
    import plugins.escher.escher : ESCHER_TAG;
    import plugins.horospheres.horospheres : BACKROOMS_TAG;
    import climb = app.scripts.climb;
    import app.scripts.staircases : climbedBetween;
    SownSearch sown = sownStaircasesNear(world, MOST_SOWN_KEPT);
    foreach (kind; [Staircase.alwaysUp, Staircase.mobius, Staircase.threeDowns]) {
        Maybe!SiteFrame site = sownOfKind(world, sown, kind);
        world.check(site.exists, "found not even %s among the %u staircases sown near the Escher arrival", STAIRCASE_NAMES[kind].ptr, cast(uint) lowerOf(sown.sown, MOST_SOWN_KEPT));
        if (!world.isFailed) {
            Entry entry = entryAt(world, site.value);
            float block = world.game.blockLength().value;
            world.game.placeAt(entry.start, Length(0));
            world.wait(walk.SETTLE_SECONDS);
            float upright = riseAlong(world, entry.up);
            float aligned = upDotWith(world, ESCHER_TAG);
            float backrooms = upDotWith(world, BACKROOMS_TAG);
            world.claim(Topic.gravity, "Gravity in the Escher world is its own ground's away from the first room too: at a sown staircase's room, where the backrooms' up has turned away from the Escher ground's, a standing body is pulled along the Escher ground's up, and the staircase stands upright in it.", world.isOnGround() && aligned > ESCHER_PULL && backrooms < ESCHER_PULL && upright > 1, Measure.of("staircase", STAIRCASE_NAMES[kind]), Measure.of("body's up along the Escher ground's up", aligned), Measure.of("along the backrooms' up", backrooms), Measure.of("blocks the Escher ground's up rises per cell of the staircase's up", upright));
            Position start = world.game.characterState.position;
            size_t passed = climb.followPath(world, entry.path[0 .. entry.stops]);
            world.wait(walk.SETTLE_SECONDS);
            float climbed = climbedBetween(world, start, world.game.characterState.position, world.game.characterState.up) / block;
            float wanted = (entry.stops - 1) * ENTRY_CLIMB_SHARE;
            world.claim(Topic.structures, "Each kind of staircase sown in the Escher world opens onto the Escher passages at its vertex: a body walks from the room's floor (up the entry steps where the staircase's floor is higher) through the door onto the staircase's own floor.", passed == entry.stops && world.isOnGround() && climbed > wanted - ENTRY_CLIMB_SLACK, Measure.of("staircase", STAIRCASE_NAMES[kind]), Measure.of("stops passed", passed), Measure.of("stops on the way", entry.stops), Measure.of("blocks climbed", climbed), Measure.of("blocks of entry steps", entry.stops - 1));
        }
    }
}

enum size_t HALL_STOPS = 2 * 3 + 1;
enum float HALL_CLOSES = 1.5f;

void threeDownsInEscher(ref Script world) {
    import climb = app.scripts.climb;
    import stairs = plugins.staircases.staircases;
    SownSearch sown = sownStaircasesNear(world, MOST_SOWN_KEPT);
    Maybe!SiteFrame site = sownOfKind(world, sown, Staircase.threeDowns);
    world.check(site.exists, "found no hall of three downs among the %u staircases sown near the Escher arrival", cast(uint) lowerOf(sown.sown, MOST_SOWN_KEPT));
    if (!world.isFailed) {
        Entry entry = entryAt(world, site.value);
        world.game.placeAt(entry.start, Length(0));
        world.wait(walk.SETTLE_SECONDS);
        size_t entered = climb.followPath(world, entry.path[0 .. entry.stops]);
        int floor = FLOOR_CELL + 1;
        float lane = stairs.FLIGHT_AT + stairs.FLIGHT_WIDE / 2.0f;
        Position[HALL_STOPS] stops;
        size_t count = 0;
        foreach (set; 0 .. stairs.AXES + 1) {
            stairs.Flight flight = stairs.Flight.of(set % stairs.AXES, floor);
            Spot foot = flight.spot(stairs.FLIGHT_RUN + 1.5f, 0, lane);
            stops[count] = walk.columnPosition(world, entry.up, foot.x, foot.y, foot.z);
            count += 1;
            if (set < stairs.AXES) {
                Spot head = flight.spot(0, stairs.FLIGHT_RISE + 2, lane);
                stops[count] = walk.columnPosition(world, entry.up, head.x, head.y, head.z);
                count += 1;
            }
        }
        size_t passed = climb.followPath(world, stops[0 .. count]);
        world.wait(walk.SETTLE_SECONDS);
        double gap = world.game.sightingOfPlace(stops[0]).distance.value / world.game.blockLength().value;
        world.claim(Topic.structures, "A hall of three downs sown in the Escher world can be walked there: entered from the Escher passage, a body walks from the foot to the head of each of its three stair sets in turn and the last sets it down at the foot of the first.", entered == entry.stops && passed == count && world.isOnGround() && gap < HALL_CLOSES, Measure.of("entry stops passed", entered), Measure.of("hall stops passed", passed), Measure.of("hall stops", count), Measure.of("blocks from the first foot at the end", gap));
    }
}

struct Entry {
    Position start;
    Position goal;
    SiteFrame up;
    Position[ENTRY_DROP + 1] path;
    uint stops;
}

float upDotWith(ref Script world, uint tag) {
    import common.worldgen.horospheres : Grounds, groundsIn;
    import contract.tags : KindTag;
    import base.vector3 : dot;
    Position at = world.game.characterState.position;
    Grounds grounds = world.game.world.graph.groundsIn(world.game.world.graph.slotOf(at.node).value);
    uint found = 0;
    while (found < grounds.count && world.game.world.graph.horospheres.tagOf(grounds.items[found].horosphere) != KindTag.of(tag)) {
        found += 1;
    }
    if (found < grounds.count) {
        return world.game.characterState.up.dot(grounds.items[found].surface.upAt(at.local));
    } else {
        return float.nan;
    }
}

float riseAlong(ref Script world, SiteFrame frame) {
    import app.scripts.staircases : climbedBetween;
    import common.worldgen.horospheres : Grounds, groundsIn;
    import contract.tags : KindTag;
    import plugins.escher.escher : ESCHER_TAG;
    SiteFrame level = world.game.world.graph.view.moveToLevel(frame, 0);
    Position low = walk.columnPosition(world, level, 0, 0, 1);
    Position high = walk.columnPosition(world, level, 0, 0, 2);
    Grounds grounds = world.game.world.graph.groundsIn(world.game.world.graph.slotOf(high.node).value);
    uint found = 0;
    while (found < grounds.count && world.game.world.graph.horospheres.tagOf(grounds.items[found].horosphere) != KindTag.of(ESCHER_TAG)) {
        found += 1;
    }
    if (found < grounds.count) {
        return climbedBetween(world, low, high, grounds.items[found].surface.upAt(high.local)) / world.game.blockLength().value;
    } else {
        return float.nan;
    }
}

Entry entryAt(ref Script world, SiteFrame site) {
    import plugins.worlds.escherstairs : staircaseDoor, staircaseDrop;
    import stairs = plugins.staircases.staircases;
    import contract.site : SitePart;
    import common.worldgen.structure : ensureSiteHash;
    SiteFrame up = world.game.world.graph.view.moveToLevel(world.game.world.graph.view.turnSite(world.game.world.graph.view.turnSite(site, Turn.pitchUp), Turn.rollRight), 0);
    ulong vertex = world.game.world.graph.view.ensureSiteHash(site, SitePart.vertex);
    stairs.Door door = staircaseDoor(vertex);
    int drop = staircaseDrop(vertex);
    float sill = FLOOR_CELL + 1 + drop;
    float x = (door.x.low + door.x.high + 1) / 2.0f;
    Position goal = walk.columnPosition(world, up, x, door.wall + 0.5f - door.outward * INSIDE_DOOR, sill);
    float away = higherOf(TREAD_STEPS * drop, 1.0f);
    Position start = walk.columnPosition(world, up, x, door.wall + 0.5f + door.outward * away, FLOOR_CELL + 2.5f);
    Entry entry = Entry(start, goal, up);
    foreach (index; 0 .. drop) {
        int tread = drop - 1 - index;
        float along = door.wall + 0.5f + door.outward * higherOf(0.0f, TREAD_STEPS * tread - 0.5f);
        entry.path[index] = walk.columnPosition(world, up, x, along, sill - tread);
    }
    entry.path[drop] = goal;
    entry.stops = drop + 1;
    return entry;
}

void sownStaircaseView(ref Script view) {
    import climb = app.scripts.climb;
    SownSearch sown = sownStaircasesNear(view, 1);
    if (sown.first.exists) {
        Entry entry = entryAt(view, sown.first.value);
        view.game.placeAt(entry.start, Length(0));
        view.wait(walk.SETTLE_SECONDS);
        view.look(climb.waypointTo(view, entry.goal).yaw, degrees(STAIRCASE_PITCH));
    }
    view.step();
}

float depthOf(ref Script world) {
    return -world.game.world.graph.view.ensurePlaneHeight(ROOT, world.game.characterState.position) / world.game.world.graph.view.edgeOf();
}

enum float BOX_STAND_X = 4.5f;
enum float BOX_STAND_OVER = 1.5f;

void standInDeepestBox(ref Script world) {
    world.structure("escher");
    walk.spawn(world);
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    float deepest = -(ROCK_EDGES + VOID_EDGES - 1) * cells + FLOOR_CELL + BOX_STAND_OVER;
    world.game.placeAt(onRootLine(world, BOX_STAND_X, 0.5f, deepest), Length(0));
    world.wait(walk.SETTLE_SECONDS);
}

enum double LAMP_PITCH = 50;

void lampView(ref Script view) {
    standInDeepestBox(view);
    setUnderFoot(view, "game:beacon");
    view.wait(walk.SETTLE_SECONDS);
    view.look(degrees(0), degrees(LAMP_PITCH));
    view.step();
}

enum float OUT_OF_BOX = 1.5f;
enum float ABOVE_BOX = 0.4f;

void voidView(ref Script view) {
    standInDeepestBox(view);
    view.mode(MovementMode.noclip);
    view.press(OUT_OF_BOX / walk.NOCLIP_SPEED, Key.back);
    view.press(ABOVE_BOX / walk.NOCLIP_SPEED, Key.up);
    view.step();
}

void descend(ref Script world) {
    standInDeepestBox(world);
    float depth = depthOf(world);
    world.claim(Topic.structures, "In the Escher world the shaft under the room the body starts in runs through a room on every level of the rock into the void beneath it, down to a floating box a body stands in.", world.isOnGround() && depth > ROCK_EDGES - BAND && depth < ROCK_EDGES + VOID_EDGES - BAND, Measure.of("edges down", depth));
}

SiteFrame rootLine(ref Script world) {
    return world.game.world.graph.view.turnSite(walk.ensureStart(world), Turn.pitchUp);
}

Position onRootLine(ref Script world, float x, float y, float z) {
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    int edge = cast(int) floor(z / cells + 0.5f);
    SiteFrame site = world.game.world.graph.view.moveToLevel(forwarded(rootLine(world), edge), 0);
    return walk.columnPosition(world, site, x, y, z - edge * cells);
}

void axisOpen(ref Script world) {
    world.structure("escher");
    walk.spawn(world);
    checkAxisOpen(world);
}

enum int WELL_HALF = 4;
enum float NEWEL_AT = 0.5f;
enum float LANDING_REACH = 5;

float outwardOf(float along, TreadRow row) {
    import core.stdc.math : fabsf;
    return along * LANDING_REACH / higherOf(fabsf(row.x), fabsf(row.y));
}
enum float TREAD_STAND = 1.1f;

bool isHeldOnLine(ref Script world, float x, float y, int z) {
    Position at = onRootLine(world, x, y, z + 0.5f);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    Maybe!Material held = walk.generatedAt(world, at);
    return held.exists && held.value != Material.none;
}

bool isNewelCell(int x, int y) {
    return (x == -1 || x == 0) && (y == -1 || y == 0);
}

struct TreadRow {
    uint cells;
    float x = 0;
    float y = 0;
}

TreadRow treadRowAt(ref Script world, int z) {
    TreadRow row;
    float sumX = 0;
    float sumY = 0;
    foreach (x; -WELL_HALF .. WELL_HALF) {
        foreach (y; -WELL_HALF .. WELL_HALF) {
            if (!isNewelCell(x, y) && isHeldOnLine(world, x + 0.5f, y + 0.5f, z)) {
                sumX += x + 0.5f;
                sumY += y + 0.5f;
                row.cells += 1;
            }
        }
    }
    if (row.cells > 0) {
        row.x = sumX / row.cells;
        row.y = sumY / row.cells;
    }
    return row;
}

void checkAxisOpen(ref Script world) {
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    int lowest = -cast(int)(ROCK_EDGES + VOID_EDGES - 1) * cells + FLOOR_CELL;
    uint heights = 0;
    uint newel = 0;
    uint treadless = 0;
    int first = 0;
    foreach (z; lowest + 1 .. FLOOR_CELL + 1) {
        heights += 1;
        if (isHeldOnLine(world, NEWEL_AT, NEWEL_AT, z)) {
            newel += 1;
        }
        if (treadRowAt(world, z).cells == 0) {
            if (treadless == 0) {
                first = z;
            }
            treadless += 1;
        }
    }
    world.claim(Topic.structures, "The shaft under the Escher world's first room holds a spiral stair from the floor of the deepest box up to the first room's floor: its newel is unbroken and every cell of height holds a tread round it.", newel == heights && treadless == 0, Measure.of("cells of height", heights), Measure.of("holding the newel", newel), Measure.of("without a tread", treadless), Measure.of("first without a tread", first));
}

void ascend(ref Script world) {
    import app.scripts.ways : standOn;
    import base.array : Array;
    import climb = app.scripts.climb;
    world.structure("escher");
    walk.spawn(world);
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    int bottom = -cells + FLOOR_CELL;
    Array!Position stops;
    TreadRow first = treadRowAt(world, bottom + 1);
    TreadRow last = treadRowAt(world, FLOOR_CELL);
    stops.append(onRootLine(world, outwardOf(first.x, first), outwardOf(first.y, first), bottom + TREAD_STAND));
    foreach (z; bottom + 1 .. FLOOR_CELL + 1) {
        TreadRow row = treadRowAt(world, z);
        if (row.cells > 0) {
            stops.append(onRootLine(world, row.x, row.y, z + TREAD_STAND));
        }
    }
    stops.append(onRootLine(world, outwardOf(last.x, last), outwardOf(last.y, last), FLOOR_CELL + TREAD_STAND));
    standOn(world, stops.ptr[0]);
    float from = world.altitude().value;
    size_t passed = 1 + climb.followStops(world, stops.slice()[1 .. $]);
    world.wait(walk.SETTLE_SECONDS);
    float rose = (world.altitude().value - from) / world.game.blockLength().value;
    float to = depthOf(world);
    world.claim(Topic.structures, "A body climbs an Escher shaft on its spiral stair: from the floor of the room under the first room it walks up the stair tread by tread and steps off onto the first room's floor, a whole edge higher.", passed == stops.length && world.isOnGround() && to < BAND, Measure.of("stops", stops.length), Measure.of("stops reached", passed), Measure.of("blocks risen", rose), Measure.of("edges down at the end", to));
    stops.release();
}
