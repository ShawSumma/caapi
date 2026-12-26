module app.scripts.escher;

import core.stdc.math : floor;
import app.script : Script, degrees;
import app.scripts.claims : Measure, Topic, claim;
import climb = app.scripts.climb;
import app.scripts.grounds : groundTagged;
import app.scripts.staircases : climbedBetween;
import app.scripts.tests : MOST_SOWN_KEPT, MOST_SOWN_SEARCHED, SownSearch, searchSownFrom;
import app.scripts.tilt : setUnderFoot;
import walk = app.scripts.walk;
import app.scripts.ways : standOn;
import base.maybe : Maybe;
import base.units : Length;
import base.vector3 : dot;
import client.sights : firstCorner;
import common.character.controller : MovementMode;
import common.graph : NodeId;
import common.position : Position;
import common.worldgen.blueprint : Zone;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.gravity : gravityAt;
import common.worldgen.horospheres : Ground, HorosphereStage, ROOT, edgeOf;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash, forwarded, moveToLevel, rootSite, turnSite;
import contract.material : Material;
import contract.site : SitePart, Spin, Spot, Turn;
import contract.tags : KindTag;
import geometry.lorentz : Point;
import plugins.escher.escher : ESCHER_TAG;
import plugins.game.beacons : sightingOfPosition;
import plugins.game.keys : Key;
import plugins.grounds.grounds : BACKROOMS_TAG;
import stairs = plugins.staircases.staircases;
import plugins.turtle.turtle : Cell, higherOf, lowerOf;
import plugins.worlds.escherstairs : Staircase, staircaseDoor, staircaseDrop, staircaseOf;
import plugins.worlds.underground : ESCHER_DROP;

enum float ROCK_EDGES = 5;
enum float VOID_EDGES = 3;
enum float BAND = 0.5f;
enum int FLOOR_CELL = -4;
enum int CEILING_CELL = 8;

enum string ESCHER_SIGHT = "Escher";
enum float ESCHER_PULL = 0.95f;

void arriveInEscher(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    walk.goToSight(world, ESCHER_SIGHT);
    if (!world.isFailed) {
        world.wait(walk.LANDING_SECONDS);
    }
}

Maybe!SiteFrame backroomsFootOver(ref Script world, NodeId node) {
    Maybe!SiteFrame found;
    foreach (ref risen; world.game.world.graph.horospheres.horospheres.slice()) {
        if (risen.stage != HorosphereStage.free && world.game.world.graph.horospheres.kinds.ptr[risen.kind].tag == BACKROOMS_TAG && world.game.world.graph.idAt(risen.footNode) == node) {
            found = Maybe!SiteFrame.of(risen.foot);
        }
    }
    return found;
}

void inWorlds(ref Script world) {
    arriveInEscher(world);
    if (!world.isFailed) {
        Position at = world.game.characterState.position;
        Maybe!Ground ground = groundTagged(world, at, ESCHER_TAG);
        world.check(ground.exists, "the body arrived away from the Escher ground");
        if (!world.isFailed) {
            float cells = ground.value.surface.distanceTo(at.local * Point!float.origin()) / world.game.blockLength().value;
            float along = gravityAt(world.game.world.graph, at).up.dot(ground.value.surface.upAt(at.local));
            world.claim(Topic.structures, "Worlds holds the Escher world as a ground dropped a little under the backrooms: arriving there, the body stands under the Escher ground's plane, pulled along its up.", world.isOnGround() && cells < 0 && along > ESCHER_PULL, Measure.of("blocks over the Escher plane", cells), Measure.of("pull along the Escher ground's up", along));
        }
    }
}

void onlyUnderBackrooms(ref Script world) {
    arriveInEscher(world);
    if (!world.isFailed) {
        uint escherGrounds = 0;
        uint underBackrooms = 0;
        foreach (ref const node, ref dropped; world.game.world.graph.horospheres.droppedAt) {
            if (world.game.world.graph.horospheres.tagOf(dropped.horosphere) == ESCHER_TAG) {
                escherGrounds += 1;
                if (backroomsFootOver(world, node).exists) {
                    underBackrooms += 1;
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
    arriveInEscher(world);
    if (!world.isFailed) {
        Maybe!Ground escherGround = groundTagged(world, world.game.characterState.position, ESCHER_TAG);
        Maybe!SiteFrame backroomsFoot;
        foreach (ref const node, ref dropped; world.game.world.graph.horospheres.droppedAt) {
            if (escherGround.exists && dropped.horosphere == escherGround.value.horosphere) {
                backroomsFoot = backroomsFootOver(world, node);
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
            Maybe!Ground under = groundTagged(world, at, ESCHER_TAG);
            Maybe!Ground over = groundTagged(world, at, BACKROOMS_TAG);
            world.check(under.exists && under.value.horosphere == escherGround.value.horosphere && over.exists, "the drop ended away from the Escher ground or the backrooms over it");
            if (!world.isFailed) {
                float cells = under.value.surface.distanceTo(at.local * Point!float.origin()) / world.game.blockLength().value;
                float backrooms = over.value.surface.distanceTo(at.local * Point!float.origin()) / world.game.blockLength().value;
                float along = gravityAt(world.game.world.graph, at).up.dot(under.value.surface.upAt(at.local));
                world.claim(Topic.structures, "The pit at the backrooms' foot opens through the floor of their deepest level and on down through the rock, and a body that steps into it there falls into the Escher world's first room, where it stands under the Escher ground's plane.", world.isOnGround() && cells < 0 && along > ESCHER_PULL && blocking == 0, Measure.of("stands on", walk.nameOf(world, walk.lookBelow(world))), Measure.of("cell of the deepest floor beside the pit", deepest), Measure.of("filled cells in the pit from there to the first room's ceiling", blocking), Measure.of("blocks over the backrooms plane", backrooms), Measure.of("blocks over the Escher plane", cells), Measure.of("pull along the Escher ground's up", along));
            }
        }
    }
}

enum float CENSUS_EDGES = 3;

void sownStaircases(ref Script world) {
    arriveInEscher(world);
    if (!world.isFailed) {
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
    arriveInEscher(world);
    SownSearch found;
    if (!world.isFailed) {
        Maybe!Ground ground = groundTagged(world, world.game.characterState.position, ESCHER_TAG);
        if (ground.exists) {
            found = searchSownFrom(world, world.game.world.graph.horospheres.horosphere(ground.value.horosphere).foot, ground.value.horosphere, MOST_SOWN_LOOKED, wanted);
        }
        world.check(found.first.exists, "no staircase is sown among %u Escher vertices around the arrival", MOST_SOWN_LOOKED);
    }
    return found;
}

Maybe!SiteFrame sownOfKind(ref Script world, ref const SownSearch sown, Staircase kind) {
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
        double gap = world.game.sightingOfPosition(stops[0]).distance.value / world.game.blockLength().value;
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

float upDotWith(ref Script world, KindTag tag) {
    Position at = world.game.characterState.position;
    Maybe!Ground ground = groundTagged(world, at, tag);
    if (ground.exists) {
        return world.game.characterState.up.dot(ground.value.surface.upAt(at.local));
    } else {
        return float.nan;
    }
}

float riseAlong(ref Script world, SiteFrame frame) {
    SiteFrame level = world.game.world.graph.view.moveToLevel(frame, 0);
    Position low = walk.columnPosition(world, level, 0, 0, 1);
    Position high = walk.columnPosition(world, level, 0, 0, 2);
    Maybe!Ground ground = groundTagged(world, high, ESCHER_TAG);
    if (ground.exists) {
        return climbedBetween(world, low, high, ground.value.surface.upAt(high.local)) / world.game.blockLength().value;
    } else {
        return float.nan;
    }
}

Entry entryAt(ref Script world, SiteFrame site) {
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
    view.press(ABOVE_BOX / walk.NOCLIP_SPEED, Key.jump);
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

enum string BALCONY_TREAD = "base:sandstone";
enum uint HALL_SITES = 600;
enum float TREAD_FROM = -9;
enum float BACK_LANE = -8;
enum float SIDE_LANE = 8;
enum int BALCONY_RISE = 4;

struct Hall {
    SiteFrame column;
    uint quarters;
}

Position inHall(ref Script world, ref const Hall hall, float x, float y, float z) {
    Across at = quartered(Across(x, y), hall.quarters);
    return walk.columnPosition(world, hall.column, at.x, at.y, z);
}

bool isInHall(ref Script world, ref const Hall hall, float x, float y, int z, string wanted) {
    Position at = inHall(world, hall, x, y, z + 0.5f);
    world.game.generateWithin(at, Length(0));
    return walk.isMaterial(world, walk.generatedAt(world, at), wanted);
}

bool isHallFilled(ref Script world, ref const Hall hall, float x, float y, int z) {
    Maybe!Material held = walk.generatedAt(world, inHall(world, hall, x, y, z + 0.5f));
    return held.exists && held.value != Material.none;
}

bool isDecked(ref Script world, ref const Hall hall) {
    int deck = FLOOR_CELL + BALCONY_RISE;
    return isHallFilled(world, hall, 0.5f, BACK_LANE, deck) && !isHallFilled(world, hall, 0.5f, BACK_LANE, deck - 1) && !isHallFilled(world, hall, 0.5f, BACK_LANE, deck + 2) && isHallFilled(world, hall, SIDE_LANE, 0.5f, deck);
}

Maybe!Hall balconyHall(ref Script world) {
    Maybe!Hall found;
    bool isBalconied(SiteFrame site) {
        foreach (level; 0 .. cast(int) ROCK_EDGES) {
            SiteFrame up = world.game.world.graph.view.moveToLevel(forwarded(world.game.world.graph.view.turnSite(site, Turn.pitchUp), -level), 0);
            foreach (quarters; 0 .. 2 * QUARTERS) {
                Hall hall = Hall(up, quarters);
                if (!found.exists && isInHall(world, hall, TREAD_FROM, BACK_LANE, FLOOR_CELL + 1, BALCONY_TREAD) && isInHall(world, hall, SIDE_LANE, -TREAD_FROM, FLOOR_CELL + 1, BALCONY_TREAD) && isDecked(world, hall)) {
                    found = Maybe!Hall.of(hall);
                }
            }
        }
        return found.exists;
    }
    firstCorner!isBalconied(world.game.world.graph, rootSite(world.game.world.graph.anchorSlot), HALL_SITES);
    return found;
}

void overBalcony(ref Script world) {
    world.structure("escher");
    Maybe!Hall found = balconyHall(world);
    world.check(found.exists, "no Escher hall with a balcony lies near the start");
    if (found.exists) {
        Hall hall = found.value;
        float floor = FLOOR_CELL + 1;
        standOn(world, inHall(world, hall, -3, -4, floor));
        world.game.placeAt(inHall(world, hall, -9, -5, floor + 1), Length(0));
        world.wait(walk.SETTLE_SECONDS);
        Position[8] stops = [inHall(world, hall, -9, BACK_LANE, floor + 1), inHall(world, hall, -5, BACK_LANE, floor + 3), inHall(world, hall, -1, BACK_LANE, floor + BALCONY_RISE), inHall(world, hall, SIDE_LANE, BACK_LANE, floor + BALCONY_RISE), inHall(world, hall, SIDE_LANE, 0, floor + BALCONY_RISE), inHall(world, hall, SIDE_LANE, 5, floor + 3), inHall(world, hall, SIDE_LANE, 8.5f, floor + 1), inHall(world, hall, 4, 8.5f, floor)];
        size_t reached = climb.followPath(world, stops[]);
        world.wait(walk.SETTLE_SECONDS);
        world.claim(Topic.structures, "A stair in an Escher hall leads somewhere: a body walks up it onto a balcony, along two walls of the hall and over a doorway, and down the stair at its other end.", reached == stops.length && world.isOnGround(), Measure.of("stops", stops.length), Measure.of("stops reached", reached), Measure.of("blocks away from the next", climb.waypointTo(world, stops[lowerOf(reached, stops.length - 1)]).horizontal.value / world.game.blockLength().value), Measure.of("blocks up to it", climb.waypointTo(world, stops[lowerOf(reached, stops.length - 1)]).rise.value / world.game.blockLength().value));
    }
}

void hallView(ref Script view) {
    view.structure("escher");
    Maybe!Hall found = balconyHall(view);
    view.check(found.exists, "no Escher hall with a balcony lies near the start");
    if (found.exists) {
        Hall hall = found.value;
        view.mode(MovementMode.noclip);
        view.game.placeAt(inHall(view, hall, -8, BACK_LANE, FLOOR_CELL + 5), Length(0));
        view.wait(walk.SETTLE_SECONDS);
        view.look(climb.waypointTo(view, inHall(view, hall, 0, BACK_LANE, FLOOR_CELL + 5)).yaw, degrees(0));
        view.step();
    }
}

void axisOpen(ref Script world) {
    world.structure("escher");
    walk.spawn(world);
    checkAxisOpen(world);
}

enum uint QUARTERS = 4;
enum float FACE_X = -10;
enum float IN_WALL = 0.5f;
enum float SHAFT_X = -7.5f;
enum float SHAFT_Y = 8;
enum float LANE_Y = 4;
enum float OVER_FACE = 0.1f;

struct Across {
    float x;
    float y;
}

Across quartered(Across at, uint quarters) {
    Across turned = at;
    if (quarters >= QUARTERS) {
        turned.y = -turned.y;
    }
    foreach (_; 0 .. quarters % QUARTERS) {
        turned = Across(-turned.y, turned.x);
    }
    return turned;
}

bool isHeldOnLine(ref Script world, float x, float y, int z) {
    Position at = onRootLine(world, x, y, z + 0.5f);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    Maybe!Material held = walk.generatedAt(world, at);
    return held.exists && held.value != Material.none;
}

uint shaftQuarters(ref Script world) {
    uint quarters = 0;
    while (quarters < 2 * QUARTERS && isHeldInQuarter(world, Across(SHAFT_X, SHAFT_Y), quarters, FLOOR_CELL)) {
        quarters += 1;
    }
    world.check(quarters < 2 * QUARTERS, "the first room's floor opens on no shaft");
    return quarters;
}

bool isHeldInQuarter(ref Script world, Across at, uint quarters, int z) {
    Across turned = quartered(at, quarters);
    return isHeldOnLine(world, turned.x, turned.y, z);
}

void checkAxisOpen(ref Script world) {
    int cells = edgeCells(world.game.world.graph.layout.dimension);
    int lowest = -cast(int)(ROCK_EDGES + VOID_EDGES - 1) * cells + FLOOR_CELL;
    uint quarters = shaftQuarters(world);
    if (!world.isFailed) {
        uint heights = 0;
        uint walled = 0;
        uint blocked = 0;
        int first = 0;
        foreach (z; lowest + 1 .. FLOOR_CELL + 1) {
            heights += 1;
            if (isHeldInQuarter(world, Across(FACE_X - IN_WALL, SHAFT_Y), quarters, z)) {
                walled += 1;
            }
            if (isHeldInQuarter(world, Across(SHAFT_X, SHAFT_Y), quarters, z)) {
                if (blocked == 0) {
                    first = z;
                }
                blocked += 1;
            }
        }
        world.claim(Topic.structures, "The shaft under the Escher world's first room is open from the first room's floor to the floor of the deepest box, and the wall a body walks along it is unbroken all that way.", walled == heights && blocked == 0, Measure.of("cells of height", heights), Measure.of("with the wall", walled), Measure.of("blocked", blocked), Measure.of("first blocked", first));
    }
}

void ascend(ref Script world) {
    world.structure("escher");
    walk.spawn(world);
    uint quarters = shaftQuarters(world);
    if (!world.isFailed) {
        int cells = edgeCells(world.game.world.graph.layout.dimension);
        float wall = FACE_X + OVER_FACE;
        Spot[10] way = [
            Spot(-4.5, LANE_Y, -cells - 2.9),
            Spot(-6.5, LANE_Y, -cells - 1.9),
            Spot(-7.5, LANE_Y, -cells - 0.9),
            Spot(wall, LANE_Y, -cells + 2.5),
            Spot(wall, SHAFT_Y, -cells + 4.5),
            Spot(wall, SHAFT_Y, 2.5),
            Spot(wall, LANE_Y, 2.5),
            Spot(-7.5, LANE_Y, -0.9),
            Spot(-6.5, LANE_Y, -1.9),
            Spot(-4.5, LANE_Y, -2.9),
        ];
        Position[way.length] stops;
        foreach (index, spot; way) {
            Across at = quartered(Across(cast(float) spot.x, cast(float) spot.y), quarters);
            stops[index] = onRootLine(world, at.x, at.y, cast(float) spot.z);
        }
        standOn(world, stops[0]);
        size_t passed = 1 + climb.followPath(world, stops[1 .. $]);
        world.wait(walk.SETTLE_SECONDS);
        float to = depthOf(world);
        world.claim(Topic.structures, "A body walks up an Escher shaft: from the floor of the room under the first room it goes over the corner steps onto the wall, along the wall through the shaft with the wall for its floor, and over the corner steps onto the first room's floor, a whole edge higher.", passed == stops.length && world.isOnGround() && to < BAND, Measure.of("stops", stops.length), Measure.of("stops reached", passed), Measure.of("edges down at the end", to));
    }
}
