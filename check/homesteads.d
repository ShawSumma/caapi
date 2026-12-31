module check.homesteads;

import check.aiming : aimAt, viewColumn;
import check.areapaths : generatedCell, isInArea, isOpenCell, isSolidCell, upright;
import check.cavewalks : CaveCell, Ledges, WalkSpread, cellFloor, standingUnder, walkFrom;
import check.claims : Measure, Topic, claim;
import climb = check.climb;
import check.grounds : groundsAround;
import check.lattice : OPEN_BAND;
import check.script : Script, degrees;
import walk = check.walk : apartOn, standAt;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.units : Length;
import base.vector3 : Vec3;
import client.sights : Arrival, Probed, probeSight, sightLeadingTo;
import client.tilepaint : FACE_CORNERS;
import common.graph : Graph;
import common.material : Material;
import common.position : Position;
import common.worldgen.site : Span, Turn;
import common.worldgen.structure : SiteFrame, faceSite, forwarded, frameOf, turnSite;
import common.worldgen.tags : RoomTag;
import geometry.honeycomb : Face;
import plugins.earth.blocks : BaseBlocks;
import plugins.worlds.tags : CROWN_AREA, PALACE, PALACE_AREA, WATCHTOWER_AREA;

enum size_t HOMESTEAD_GROUNDS = 1500;
enum float STANDING_IN = 2.5f;
enum int ROOM_CELL_Z = 2;
enum int PALACE_CEILING_Z = 10;

struct Homesteads {
    uint towers;
    uint walledTowers;
    const(char)[] room = "none";
    const(char)[] wall = "none";
    uint rings;
    uint walledRings;
    uint palaces;
    uint roofedPalaces;
    uint leafy;
    Leaf leaf;
    bool leafyTower;
}

enum Span WATCHTOWER_CELLS = Span(0, 5);
enum Span TOWER_RING_CELLS = Span(2, 11);
enum Span PALACE_CELLS = Span(0, 11);
enum int LEAF_TOP = 16;

bool isLeaves(ref const BaseBlocks base, Maybe!Material held) {
    Material[8] leaves = [base.oakLeaves, base.birchLeaves, base.spruceLeaves, base.cherryLeaves, base.mapleLeaves, base.willowLeaves, base.jungleLeaves, base.acaciaLeaves];
    return walk.isAnyOf(held, leaves[]);
}

struct Leaf {
    const(char)[] name = "none";
    Vec3!int cell;
}

Maybe!Leaf leafIn(ref Script world, SiteFrame column, Span across) {
    Maybe!Leaf found;
    foreach (z; 0 .. LEAF_TOP) {
        foreach (y; across.low .. across.high + 1) {
            foreach (x; across.low .. across.high + 1) {
                if (!found.exists) {
                    Maybe!Material held = generatedCell(world, column, x, y, z);
                    if (isLeaves(world.base, held)) {
                        found = Maybe!Leaf.of(Leaf(walk.nameOf(world, held), Vec3!int(x, y, z)));
                    }
                }
            }
        }
    }
    return found;
}

Span groundedOn(bool tower, bool ring) {
    if (tower) {
        return WATCHTOWER_CELLS;
    } else if (ring) {
        return TOWER_RING_CELLS;
    } else {
        return PALACE_CELLS;
    }
}

SiteFrame nextCorner(ref Graph graph, SiteFrame corner) {
    return graph.view.turnSite(forwarded(corner, 1), Turn.right);
}

bool isNamedAt(ref Script world, SiteFrame column, float x, float y, RoomTag area) {
    return isInArea(world, column, x, y, STANDING_IN, area);
}

Maybe!SiteFrame quarterNamed(ref Script world, float at, RoomTag area) {
    bool isNamed(SiteFrame column) {
        return isNamedAt(world, column, at, at, area);
    }
    return quarterWhere!isNamed(world);
}

Maybe!SiteFrame quarterSeen(ref Script world, float at, RoomTag area) {
    bool isSeen(SiteFrame column) {
        return isNamedAt(world, column, at, at, area) && !isNamedAt(world, column, HOUSE_AWAY, HOUSE_AWAY, area);
    }
    return quarterWhere!isSeen(world);
}

Maybe!SiteFrame quarterWhere(alias isWanted)(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Array!uint grounds = groundsAround(world, HOMESTEAD_GROUNDS);
    Maybe!SiteFrame found;
    size_t index = 0;
    while (index < grounds.length && !found.exists) {
        SiteFrame corner = faceSite(grounds.ptr[index], Face.first);
        uint turn = 0;
        while (turn < FACE_CORNERS && !found.exists) {
            SiteFrame column = upright(*graph, corner);
            if (isWanted(column)) {
                found = Maybe!SiteFrame.of(column);
            }
            corner = nextCorner(*graph, corner);
            turn += 1;
        }
        index += 1;
    }
    grounds.release();
    return found;
}

void homesteads(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    Array!uint grounds = groundsAround(world, HOMESTEAD_GROUNDS);
    Homesteads seen;
    foreach (ground; grounds.slice()) {
        SiteFrame corner = faceSite(ground, Face.first);
        foreach (index; 0 .. FACE_CORNERS) {
            SiteFrame column = upright(*graph, corner);
            bool tower = isNamedAt(world, column, 0.5f, 0.5f, WATCHTOWER_AREA);
            bool ring = isNamedAt(world, column, 8.5f, 8.5f, CROWN_AREA);
            bool palace = isNamedAt(world, column, 5.5f, 5.5f, PALACE_AREA);
            if (tower || ring || palace) {
                Maybe!Leaf leaf = leafIn(world, column, groundedOn(tower, ring));
                if (leaf.exists) {
                    seen.leafy += 1;
                    seen.leaf = leaf.value;
                    seen.leafyTower = tower;
                }
            }
            if (tower) {
                seen.towers += 1;
                if (isOpenCell(world, column, 0, 0, ROOM_CELL_Z) && isSolidCell(world, column, 4, 2, 1)) {
                    seen.walledTowers += 1;
                } else {
                    seen.room = walk.nameOf(world, generatedCell(world, column, 0, 0, ROOM_CELL_Z));
                    seen.wall = walk.nameOf(world, generatedCell(world, column, 4, 2, 1));
                }
            }
            if (ring) {
                seen.rings += 1;
                if (isOpenCell(world, column, 8, 8, ROOM_CELL_Z) && isSolidCell(world, column, 5, 2, ROOM_CELL_Z)) {
                    seen.walledRings += 1;
                }
            }
            if (palace) {
                seen.palaces += 1;
                if (isOpenCell(world, column, 5, 5, ROOM_CELL_Z) && isSolidCell(world, column, 5, 5, PALACE_CEILING_Z)) {
                    seen.roofedPalaces += 1;
                }
            }
            corner = nextCorner(*graph, corner);
        }
    }
    grounds.release();
    world.claim(Topic.navigation, "Watchtowers, rings of towers and palaces on Worlds' ground are places on it: over the quarters of the faces near the start, where the area names a watchtower the body stands in a walled room of it, where it names a ring of towers in the open court between its towers, and where it names a palace in a hall under its ceiling.", seen.towers > 0 && seen.walledTowers == seen.towers && seen.walledRings == seen.rings && seen.roofedPalaces == seen.palaces, Measure.of("quarters in a watchtower", seen.towers), Measure.of("walled", seen.walledTowers), Measure.of("the last unwalled has in its room", seen.room), Measure.of("and in its wall", seen.wall), Measure.of("in a ring of towers", seen.rings), Measure.of("walled", seen.walledRings), Measure.of("in a palace", seen.palaces), Measure.of("under its ceiling", seen.roofedPalaces));
    world.claim(Topic.structures, "No tree grows through a house on Worlds' ground: over the quarters of the faces near the start that a watchtower, a ring of towers or a palace stands on, no cell the building covers, from the ground to sixteen cells up, holds leaves.", seen.leafy == 0, Measure.of("quarters built on", seen.towers + seen.rings + seen.palaces), Measure.of("with leaves", seen.leafy), Measure.of("the last in a watchtower", seen.leafyTower), Measure.of("its leaves", seen.leaf.name), Measure.of("at x", seen.leaf.cell.x), Measure.of("y", seen.leaf.cell.y), Measure.of("z", seen.leaf.cell.z));
}

enum float TOWERS_REACH = 1.6f;
enum float CLIMBED_CELLS = 2.5f;
enum float GROUND_CELLS = 7;
immutable float[3] WATCH_FLOOR = [0.5f, 0.5f, STANDING_IN];
immutable float[3] WATCH_GALLERY = [5.5f, 0.5f, 16.5f];
immutable float[3][4] WATCH_OUTSIDE = [[9.5f, 0.5f, 1.5f], [-9.5f, 0.5f, 1.5f], [0.5f, 9.5f, 1.5f], [0.5f, -9.5f, 1.5f]];
immutable float[3] RING_COURT = [8.5f, 8.5f, STANDING_IN];
immutable float[3][2] RING_WALKS = [[11.5f, 6, 12.5f], [6, 11.5f, 12.5f]];
immutable float[3][2] RING_OUTSIDE = [[11.5f, 0.5f, 1.5f], [0.5f, 11.5f, 1.5f]];

WalkSpread spreadFrom(ref Script world, SiteFrame column, float[3] from) {
    Graph* graph = &world.game.world.graph;
    Position start = walk.columnPosition(world, column, from[0], from[1], from[2]);
    world.game.generateWithin(start, Length(TOWERS_REACH));
    WalkSpread spread;
    Maybe!CaveCell under = (*graph).standingUnder(start);
    world.check(under.exists, "nothing to stand on inside the towers");
    if (under.exists) {
        walkFrom(*graph, under.value, OPEN_BAND, Ledges.taken, spread);
    }
    return spread;
}

uint walkedTo(ref Script world, ref const WalkSpread spread, SiteFrame column, const(float[3])[] places, float cells) {
    Graph* graph = &world.game.world.graph;
    float reach = cells * world.game.blockLength().value;
    uint count = 0;
    foreach (place; places) {
        Position at = walk.columnPosition(world, column, place[0], place[1], place[2]);
        size_t index = 0;
        while (index < spread.cells.length && !(apartOn(world, at, (*graph).cellFloor(spread.cells.ptr[index].cell)) < reach)) {
            index += 1;
        }
        if (index < spread.cells.length) {
            count += 1;
        }
    }
    return count;
}

void climbTowers(ref Script world) {
    world.defaultWorld();
    Maybe!SiteFrame tower = quarterNamed(world, 0.5f, WATCHTOWER_AREA);
    world.check(tower.exists, "no watchtower stands near where the default world starts");
    if (tower.exists) {
        WalkSpread spread = spreadFrom(world, tower.value, WATCH_FLOOR);
        immutable float[3][1] gallery = [WATCH_GALLERY];
        uint top = walkedTo(world, spread, tower.value, gallery[], CLIMBED_CELLS);
        uint out_ = walkedTo(world, spread, tower.value, WATCH_OUTSIDE[], GROUND_CELLS);
        world.claim(Topic.structures, "A watchtower is climbed on foot: from its floor a body walks out of the door onto the land, and up the stair along the wall onto the gallery round the beacon.", top == gallery.length && out_ > 0, Measure.of("on the gallery", top), Measure.of("sides of it walked to outside", out_), Measure.of("cells walked", spread.cells.length));
        spread.release();
    }
    Maybe!SiteFrame quarter = quarterNamed(world, 8.5f, CROWN_AREA);
    world.check(quarter.exists, "no ring of towers stands near where the default world starts");
    if (quarter.exists) {
        WalkSpread spread = spreadFrom(world, quarter.value, RING_COURT);
        uint walls = walkedTo(world, spread, quarter.value, RING_WALKS[], CLIMBED_CELLS);
        uint gates = walkedTo(world, spread, quarter.value, RING_OUTSIDE[], GROUND_CELLS);
        world.claim(Topic.structures, "A ring of towers is walked: from its court a body goes out through the gates in the wall, and up inside a tower onto the walk along the wall to both towers beside it.", walls == RING_WALKS.length && gates == RING_OUTSIDE.length, Measure.of("walks along the wall", walls), Measure.of("gates", gates), Measure.of("cells walked", spread.cells.length));
        spread.release();
    }
}

enum float PALACE_DOOR_X = 3;
enum float PALACE_LANE = 3.5f;
enum int PALACE_CELLS_ACROSS = 12;
enum int PALACE_TREADS = 10;
enum int PALACE_TREAD_DEPTH = 2;

void palaceStair(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    MaybeIndex!uint sight = sightLeadingTo(*graph, PALACE);
    world.check(sight.exists, "Worlds declares no sight that leads to a palace");
    if (!world.isFailed) {
        Probed probed = probeSight(*graph, sight.value, Arrival.beside);
        world.check(probed.found.exists, "no palace stands near where Worlds starts");
        if (!world.isFailed) {
            SiteFrame door = frameOf(probed.found.value.column);
            SiteFrame corner = graph.view.turnSite(graph.view.turnSite(door, Turn.rollLeft), Turn.pitchDown);
            SiteFrame next = upright(*graph, nextCorner(*graph, corner));
            Position[PALACE_TREADS + 1] stops;
            stops[0] = walk.columnPosition(world, door, PALACE_DOOR_X, -0.5f, 0);
            foreach (tread; 1 .. PALACE_TREADS + 1) {
                float along = tread * PALACE_TREAD_DEPTH + 1;
                if (along < PALACE_CELLS_ACROSS) {
                    stops[tread] = walk.columnPosition(world, door, along, PALACE_LANE, -tread);
                } else {
                    stops[tread] = walk.columnPosition(world, next, PALACE_LANE, 2 * PALACE_CELLS_ACROSS - along, -tread);
                }
            }
            standAt(world, stops[0]);
            float start = world.altitude().value;
            size_t down = climb.followStops(world, stops[1 .. $]);
            float sunk = start - world.altitude().value;
            Position[PALACE_TREADS] back;
            foreach (index; 0 .. PALACE_TREADS) {
                back[index] = stops[PALACE_TREADS - 1 - index];
            }
            size_t up = climb.followStops(world, back[]);
            world.claim(Topic.structures, "A palace on Worlds' ground has a stair from its door down to its lower hall that is walked both ways: ten steps, each two blocks deep, down and up again to the door.", down == PALACE_TREADS && up == PALACE_TREADS && sunk > 0, Measure.of("steps down", down), Measure.of("sunk by", sunk), Measure.of("steps up", up));
        }
    }
}

enum float HOUSE_AWAY = -11;
enum float HOUSE_EYE = 26;
enum float HOUSE_AIM = 8;

enum float COURT_AT = 10.5f;
enum float COURT_EYE = 2.6f;
enum double COURT_PITCH = -25;

void courtView(ref Script view) {
    view.defaultWorld();
    Maybe!SiteFrame quarter = quarterNamed(view, 8.5f, CROWN_AREA);
    view.check(quarter.exists, "no ring of towers stands near where the default world starts");
    if (!view.isFailed) {
        viewColumn(view, quarter.value, COURT_AT, 8.5f, COURT_EYE, 5.5f, 5.5f, COURT_EYE);
        view.look(degrees(0), degrees(COURT_PITCH));
        view.step();
    }
}

void houseView(RoomTag area, float at)(ref Script view) {
    view.defaultWorld();
    Maybe!SiteFrame quarter = quarterSeen(view, at, area);
    view.check(quarter.exists, "no such house stands near where the default world starts");
    if (!view.isFailed) {
        viewColumn(view, quarter.value, HOUSE_AWAY, HOUSE_AWAY, HOUSE_EYE, at, at, HOUSE_EYE);
        aimAt(view, walk.columnPosition(view, quarter.value, at, at, HOUSE_AIM));
        view.step();
    }
}
