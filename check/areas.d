module check.areas;

import check.areapaths : Cost, SETTLED_SECONDS, Watched, areaOf, costAt, crossedBetween, lastShown, pathAt, pathOf, pathUnder, shown, toastsMatching, watch;
import check.areavoid : REGION_STAND_CELLS, RegionSeeds, isVoidPath, regionSeeds;
import check.caves : wayIntoCaves;
import check.claims : Measure, Topic, claim;
import climb = check.climb;
import escher = check.escher;
import check.grounds : Beneath, ensureUnderGround, groundsAround;
import check.library : CopyWell, copyRoomUnder, ensureCopyWell, stopsDownWell;
import check.savecopies : loadsBack;
import check.scenes : wayInWorld;
import check.script : Script, StepHook;
import check.shippaths : enterShip;
import staircases = check.staircases;
import temples = check.temples;
import check.voidsites : seedUnderSpawn;
import walk = check.walk : standAt;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.units : Length;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.material : Material;
import common.position : Position;
import common.worldgen.site : Turn;
import common.worldgen.structure : SiteFrame, edgeCells, groundSite, sideAxis, turnSite;
import common.worldgen.tags : RoomTag;
import geometry.honeycomb : CORNER_COUNT, Corner, Face;
import plugins.caves.tables : CAVE_LAYER;
import plugins.controls.keys : Key;
import plugins.escher.escher : ESCHER_HALL_AREA = ROOM_AREA;
import plugins.grounds.tags : WILD;
import plugins.library.tags : COPY_ROOM_AREA, LIBRARY, STACKS_AREA;
import plugins.map.areas : AREA_QUIET, AreaId, AreaPath, Crossing, Discovery, Finding, areaPathAt, isCrossed, pathText, wayBetween;
import plugins.map.mapgraph : WAY_CAPACITY;
import plugins.map.marks : toggleMark;
import plugins.screens.hud : LINE_CAPACITY;
import plugins.screens.ui : Screen;
import plugins.session.game : Game, RouteWaypoint;
import plugins.session.save : Writer, writeGame;
import plugins.ship.tags : CABLE_AREA, HINGE_AREA, MODULE_AREA, TRUNK_AREA;
import plugins.ship.trunk : KEEL_FLOOR, LANDINGS, StairStop, eachStairStop;
import plugins.turtle.vectors : Vec;
import plugins.worlds.tags : BOTTOM_ROCK_AREA, BUNKER_AREA, GEODE_AREA, LAB_AREA, TEMPLE_AREA;
import plugins.worlds.templedesign : Layout;

enum double FLICKER_SECONDS = 0.4;
enum uint FLICKERS = 15;
enum uint STACKS_TREADS_UP = 12;

void spawn(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Watched watched;
    watch(world, watched);
    world.wait(SETTLED_SECONDS);
    world.onStep(StepHook.init);
    char[LINE_CAPACITY] buffer;
    bool wild = world.game.areas.current == pathOf(world.game, WILD);
    bool marked = watched.toasts.length == 1 && watched.toasts.ptr[0].finding == Finding.discovered && watched.toasts.ptr[0].path == pathOf(world.game, WILD);
    world.claim(Topic.navigation, "Where Worlds starts the body is on wild ground: a second after the start the area is that ground's, and one toast shows it as a place found for the first time.", wild && marked, Measure.of("area", shown(world.game, world.game.areas.current, buffer[])), Measure.of("toasts", watched.toasts.length), Measure.of("places found", world.game.areas.found.length));
    watched.release();
}

void copyRoom(ref Script world) {
    world.defaultWorld();
    Maybe!CopyWell well = ensureCopyWell(world);
    Maybe!int depth;
    if (!world.isFailed) {
        depth = copyRoomUnder(world, well.value.up);
        world.check(depth.exists, "no collating desk stands under the library's well");
    }
    if (!world.isFailed) {
        Array!Position stops;
        stopsDownWell(world, well.value, depth.value, stops);
        Watched watched;
        world.mode(MovementMode.walk);
        world.game.placeAt(stops.ptr[0], world.game.bodyExtent() + world.game.character.skin);
        watch(world, watched);
        world.wait(SETTLED_SECONDS);
        size_t reached = climb.followStops(world, stops.slice()[1 .. $]) + 1;
        world.wait(SETTLED_SECONDS);
        world.onStep(StepHook.init);
        Position room = world.game.characterState.position;
        AreaPath[3] wanted = [pathOf(world.game, LIBRARY), pathOf(world.game, STACKS_AREA), pathOf(world.game, COPY_ROOM_AREA)];
        uint matched = toastsMatching(watched, wanted[]);
        char[LINE_CAPACITY] buffer;
        bool journey = reached == stops.length && matched == wanted.length && watched.toasts.length == wanted.length && watched.changes == wanted.length;
        world.claim(Topic.navigation, "Walking from a library's floor in Worlds down its well into the copy room, the area goes from library to library, stacks to library, stacks, copy room: the area changes three times, with one toast each, each marked as a place found for the first time.", journey, Measure.of("stops reached", reached), Measure.of("stops", stops.length), Measure.of("area changes", watched.changes), Measure.of("toasts", watched.toasts.length), Measure.of("toasts as expected", matched), Measure.of("last toast", lastShown(world.game, watched, buffer[])));
        const(Discovery)[] found = world.game.areas.found.slice();
        bool cameFrom = found.length >= 3 && found[found.length - 1].from == Maybe!AreaId.of(areaOf(world.game, STACKS_AREA).value) && found[found.length - 2].from == Maybe!AreaId.of(areaOf(world.game, LIBRARY).value);
        world.claim(Topic.navigation, "Each place is kept with the place the body came from when it was first entered: the copy room came from the stacks, and the stacks from the library.", cameFrom, Measure.of("places found", found.length));
        watched.release();
        passages(world);
        reenter(world, stops.ptr[0], room);
        flicker(world, room, stops.ptr[stops.length - 1 - STACKS_TREADS_UP]);
        walkedAgain(world, stops.slice()[stops.length - 1 - STACKS_TREADS_UP .. $]);
        savedCrossings(world);
        stops.release();
    }
}

void passages(ref Script world) {
    uint down = crossedBetween(world, pathOf(world.game, LIBRARY), pathOf(world.game, STACKS_AREA));
    uint deeper = crossedBetween(world, pathOf(world.game, STACKS_AREA), pathOf(world.game, COPY_ROOM_AREA));
    size_t kept = world.game.areas.crossings.length;
    world.claim(Topic.navigation, "Each time the body walks from one place into another a crossing between them is kept: walking from a library's floor down its well into the copy room keeps two crossings, library to stacks and stacks to copy room, each walked once, and none for the floor the body was set down on.", kept == 2 && down == 1 && deeper == 1, Measure.of("crossings kept", kept), Measure.of("library to stacks", down), Measure.of("stacks to copy room", deeper));
    AreaId[3] back = [areaOf(world.game, COPY_ROOM_AREA).value, areaOf(world.game, STACKS_AREA).value, areaOf(world.game, LIBRARY).value];
    Array!AreaId way;
    bool joined = wayBetween(world.game, back[0], back[2], way);
    char[WAY_CAPACITY] buffer;
    world.claim(Topic.navigation, "The way back from the copy room to the library's floor is the shortest chain of crossings walked: copy room, stacks, library, two crossings.", joined && way.slice() == back[], Measure.of("crossings", way.length - 1), Measure.of("way", world.game.tables.areaKinds.slice().pathText(way.slice(), buffer[])));
    way.release();
}

void walkedAgain(ref Script world, const(Position)[] stair) {
    world.mode(MovementMode.walk);
    world.game.placeAt(stair[0], world.game.bodyExtent() + world.game.character.skin);
    world.wait(SETTLED_SECONDS);
    AreaPath above = world.game.areas.current;
    size_t reached = climb.followStops(world, stair[1 .. $]) + 1;
    world.wait(SETTLED_SECONDS);
    uint deeper = crossedBetween(world, pathOf(world.game, STACKS_AREA), pathOf(world.game, COPY_ROOM_AREA));
    uint down = crossedBetween(world, pathOf(world.game, LIBRARY), pathOf(world.game, STACKS_AREA));
    bool walked = above == pathOf(world.game, STACKS_AREA) && reached == stair.length && world.game.areas.current == pathOf(world.game, COPY_ROOM_AREA);
    world.claim(Topic.navigation, "A crossing counts how often it is walked: set down on the stair in the stacks and walking down into the copy room again, the crossing between them counts two walks and stays one crossing, and the library's crossing to the stacks still counts one.", walked && deeper == 2 && down == 1 && world.game.areas.crossings.length == 2, Measure.of("stops reached", reached), Measure.of("stops", stair.length), Measure.of("stacks to copy room", deeper), Measure.of("library to stacks", down), Measure.of("crossings kept", world.game.areas.crossings.length));
}

bool isSameFound(const(Discovery)[] a, const(Discovery)[] b) {
    size_t index = 0;
    while (index < a.length && index < b.length && a[index].area == b[index].area && a[index].from == b[index].from && a[index].at == b[index].at && a[index].within == b[index].within) {
        index += 1;
    }
    return a.length == b.length && index == a.length;
}

bool isSameCrossings(const(Crossing)[] a, const(Crossing)[] b) {
    size_t index = 0;
    while (index < a.length && index < b.length && a[index] == b[index]) {
        index += 1;
    }
    return a.length == b.length && index == a.length;
}

void savedCrossings(ref Script world) {
    world.game.toggleMark();
    Maybe!AreaId markedIn = world.game.marks.ptr[world.game.marks.length - 1].area;
    Array!Discovery found;
    found.appendAll(world.game.areas.found.slice());
    Array!Crossing crossings;
    crossings.appendAll(world.game.areas.crossings.slice());
    size_t marks = world.game.marks.length;
    Writer writer;
    writeGame(world.game, writer);
    if (loadsBack(world, writer)) {
        bool kept = isSameFound(found.slice(), world.game.areas.found.slice()) && isSameCrossings(crossings.slice(), world.game.areas.crossings.slice()) && world.game.marks.length == marks && world.game.marks.ptr[marks - 1].area == markedIn;
        world.claim(Topic.saves, "The places found with the place each was first found inside, the crossings walked between them with their counts and times, and the place each map mark lies in are in the save: loaded back, they are the same.", kept && markedIn == Maybe!AreaId.of(areaOf(world.game, COPY_ROOM_AREA).value), Measure.of("places", found.length), Measure.of("crossings", crossings.length), Measure.of("marks", marks), Measure.of("crossings loaded", world.game.areas.crossings.length));
    }
    writer.bytes.release();
    found.release();
    crossings.release();
}

void reenter(ref Script world, Position floor, Position room) {
    Watched watched;
    world.game.placeAt(floor, world.game.bodyExtent() + world.game.character.skin);
    watch(world, watched);
    world.wait(AREA_QUIET.value + SETTLED_SECONDS);
    world.game.placeAt(room, Length(0));
    world.wait(SETTLED_SECONDS);
    world.onStep(StepHook.init);
    char[LINE_CAPACITY] buffer;
    bool again = watched.toasts.length == 2 && watched.toasts.ptr[0].path == pathOf(world.game, LIBRARY) && watched.toasts.ptr[1].path == pathOf(world.game, COPY_ROOM_AREA) && watched.toasts.ptr[0].finding == Finding.revisited && watched.toasts.ptr[1].finding == Finding.revisited;
    world.claim(Topic.navigation, "Going back to places found before shows a toast that is not marked as found: back on the library floor, then back in the copy room, more than ten seconds after leaving each.", again, Measure.of("toasts", watched.toasts.length), Measure.of("last toast", lastShown(world.game, watched, buffer[])));
    world.claim(Topic.navigation, "Being put somewhere is not a crossing: set down on the library's floor and then in the copy room, the body changes place twice and the crossings stay the two it walked, each counted once.", world.game.areas.crossings.length == 2 && crossedBetween(world, pathOf(world.game, LIBRARY), pathOf(world.game, STACKS_AREA)) == 1 && crossedBetween(world, pathOf(world.game, STACKS_AREA), pathOf(world.game, COPY_ROOM_AREA)) == 1, Measure.of("crossings kept", world.game.areas.crossings.length));
    watched.release();
}

void flicker(ref Script world, Position room, Position stair) {
    Watched watched;
    world.mode(MovementMode.noclip);
    world.game.placeAt(stair, Length(0));
    world.step();
    AreaPath above = areaPathAt(world.game, world.game.characterState.position);
    world.game.placeAt(room, Length(0));
    world.wait(SETTLED_SECONDS);
    watch(world, watched);
    foreach (crossing; 0 .. FLICKERS) {
        if (!world.isFailed) {
            if (crossing % 2 == 0) {
                world.game.placeAt(stair, Length(0));
            } else {
                world.game.placeAt(room, Length(0));
            }
            world.wait(FLICKER_SECONDS);
        }
    }
    world.onStep(StepHook.init);
    char[LINE_CAPACITY] buffer;
    const(char)[] stairArea = shown(world.game, above, buffer[]);
    world.check(above == pathOf(world.game, STACKS_AREA), "the tread %u treads above the end of the stair is not in the stacks but in '%.*s'", STACKS_TREADS_UP, cast(int) stairArea.length, stairArea.ptr);
    world.claim(Topic.navigation, "A body that keeps crossing a border between two places, faster than once a second, stays in the place it was in: no area change and no toast.", watched.changes == 0 && watched.toasts.length == 0, Measure.of("crossings", FLICKERS), Measure.of("seconds between crossings", FLICKER_SECONDS), Measure.of("area changes", watched.changes), Measure.of("toasts", watched.toasts.length));
    watched.release();
}

void underground(ref Script world) {
    world.scene(wayInWorld(&world.content.places.worlds));
    Array!Position path = wayIntoCaves(world);
    world.check(path.length > 0, "the scene with a way down has no way into its caves");
    AreaPath before;
    if (!world.isFailed) {
        standAt(world, path.ptr[0]);
        world.wait(SETTLED_SECONDS);
        before = world.game.areas.current;
        climb.followPath(world, path.slice());
        world.wait(SETTLED_SECONDS);
    }
    path.release();
    if (!world.isFailed) {
        char[LINE_CAPACITY] buffer;
        char[LINE_CAPACITY] below;
        bool caves = before == pathOf(world.game, WILD) && world.game.areas.current == pathUnder(world.game, WILD, CAVE_LAYER);
        world.claim(Topic.navigation, "Outside a way into the caves, in a world laid as the default one is, the body is on wild ground; walked down it, the area says it is in the caves under that ground.", caves, Measure.of("outside", shown(world.game, before, buffer[])), Measure.of("walked in", shown(world.game, world.game.areas.current, below[])));
        world.claim(Topic.navigation, "Walking into the caves from the open ground keeps one crossing, wild ground to caves.", caves && world.game.areas.crossings.length == 1 && crossedBetween(world, pathOf(world.game, WILD), pathUnder(world.game, WILD, CAVE_LAYER)) == 1, Measure.of("crossings kept", world.game.areas.crossings.length));
    }
    Maybe!SiteFrame broken = seedUnderSpawn(world.game.world.graph);
    world.check(broken.exists, "no vertex under a ground vertex near spawn is in the open void below the hanging ways");
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(walk.columnPosition(world, broken.value, 0.5f, 0.5f, REGION_STAND_CELLS), Length(0));
        world.wait(SETTLED_SECONDS);
        char[LINE_CAPACITY] buffer;
        world.claim(Topic.navigation, "In the open void under the default world's crust the area names the ground above, the layer of the void the body is in and the kind of place it is in there.", isVoidPath(world.game, world.game.areas.current), Measure.of("area", shown(world.game, world.game.areas.current, buffer[])));
        AreaId layer = world.game.areas.current.leaf().value;
        Array!AreaId way;
        bool joined = wayBetween(world.game, layer, areaOf(world.game, WILD).value, way);
        way.release();
        world.claim(Topic.navigation, "A place reached only by being put there has no crossing and no way back on the map: set down in the open void from the caves, the void's layer has no crossing to wild ground.", isVoidPath(world.game, world.game.areas.current) && !isCrossed(world.game, layer) && !joined, Measure.of("crossings kept", world.game.areas.crossings.length));
    }
}

enum size_t TRUNK_STOPS_WALKED = 8;

size_t followFrom(ref Script world, size_t first) {
    size_t index = first;
    uint steps = 0;
    world.hold(Key.forward);
    Maybe!RouteWaypoint next = world.routeWaypoint(index);
    while (!world.isFailed && next.exists) {
        if (climb.approach(world, next.value, index, steps) == climb.Approach.reached) {
            index += 1;
        }
        next = world.routeWaypoint(index);
    }
    world.release(Key.forward, Key.jump);
    return index - first;
}

size_t trunkStops(ref Script world) {
    int top = LANDINGS * edgeCells(world.game.world.graph.layout.dimension) + KEEL_FLOOR;
    size_t count = 1;
    void tally(StairStop at) {
        count += 1;
    }
    eachStairStop!tally(0, top);
    return count;
}

void shipWalk(ref Script world) {
    enterShip(world);
    world.enterRoute();
    world.wait(SETTLED_SECONDS);
    char[LINE_CAPACITY] outside;
    bool apart = world.game.areas.current.count == 0 || world.game.areas.current.areas[0] != pathOf(world.game, TRUNK_AREA).areas[0];
    world.claim(Topic.navigation, "Standing outside the door at the foot of the Ship's trunk is not being in the Ship: the area there names no part of it.", apart, Measure.of("area outside the door", shown(world.game, world.game.areas.current, outside[])));
    world.game.areas.forget();
    world.game.areas.leave();
    size_t first = trunkStops(world) - TRUNK_STOPS_WALKED;
    Watched watched;
    watch(world, watched);
    world.enterRoute(first);
    world.wait(SETTLED_SECONDS);
    size_t walked = followFrom(world, first + 1);
    world.wait(SETTLED_SECONDS);
    world.onStep(StepHook.init);
    AreaPath[4] wanted = [pathOf(world.game, TRUNK_AREA), pathOf(world.game, MODULE_AREA), pathOf(world.game, CABLE_AREA), pathOf(world.game, HINGE_AREA)];
    uint matched = toastsMatching(watched, wanted[]);
    char[LINE_CAPACITY] buffer;
    bool whole = !world.routeWaypoint(first + 1 + walked).exists;
    world.claim(Topic.navigation, "Climbing the Ship's route from near the top of its trunk into the module over it, along the module, up its cable and into the hinge, the area is Ship then the part the body is in: trunk, module, cable, hinge, each toasted once as a place found for the first time.", whole && matched == wanted.length && watched.toasts.length == wanted.length && watched.changes == wanted.length, Measure.of("stops walked", walked), Measure.of("toasts", watched.toasts.length), Measure.of("toasts as expected", matched), Measure.of("area changes", watched.changes), Measure.of("last toast", lastShown(world.game, watched, buffer[])));
    watched.release();
}

void shipGraphView(ref Script view) {
    enterShip(view);
    size_t first = trunkStops(view) - TRUNK_STOPS_WALKED;
    view.enterRoute(first);
    view.wait(SETTLED_SECONDS);
    followFrom(view, first + 1);
    view.wait(SETTLED_SECONDS);
    view.game.openScreen(Screen.map);
}

enum double FRAME_FIFTIETH_MICROSECONDS = 333.3;

void areaCost(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Cost spawned = costAt(world, world.game.characterState.position);
    Graph* graph = &world.game.world.graph;
    RegionSeeds seeds = regionSeeds(world);
    Cost voided;
    if (seeds[0].exists) {
        voided = costAt(world, walk.columnPosition(world, seeds[0].value, 0.5f, 0.5f, REGION_STAND_CELLS));
    }
    Cost templed;
    Maybe!(temples.Seen) found = temples.nearestTemple(world);
    if (found.exists) {
        temples.loadTemple(world, found.value);
        templed = costAt(world, temples.positionOf(*graph, found.value, temples.roomSpotOf(found.value.layout)));
    }
    Cost copied;
    Cost floored;
    char[LINE_CAPACITY] buffer;
    const(char)[] last = "";
    Maybe!CopyWell well = ensureCopyWell(world);
    if (well.exists) {
        Maybe!int depth = copyRoomUnder(world, well.value.up);
        if (depth.exists) {
            Array!Position stops;
            stopsDownWell(world, well.value, depth.value, stops);
            copied = costAt(world, stops.ptr[stops.length - 1]);
            AreaPath path = areaPathAt(world.game, stops.ptr[stops.length - 1]);
            last = shown(world.game, path, buffer[]);
            floored = costAt(world, stops.ptr[0]);
            stops.release();
        }
    }
    double worst = higherOf(higherOf(higherOf(spawned.place, voided.place), higherOf(templed.place, copied.place)), floored.place);
    world.claim(Topic.navigation, "Telling which place the body is in, from the rules that build the places, costs under a fiftieth of a 60 Hz frame a call at each place measured in Worlds: on the ground at the start, in a place of the void, in a temple on the bottom rock, on a library's floor at its well and on the last tread of the well; the least of five rounds of forty calls.", worst < FRAME_FIFTIETH_MICROSECONDS && voided.depth == 3 && templed.depth == 4 && copied.depth >= 2, Measure.of("at the start, microseconds", spawned.place), Measure.of("in the void", voided.place), Measure.of("in a temple", templed.place), Measure.of("on the library's floor", floored.place), Measure.of("on the well's last tread", copied.place), Measure.of("places deep in the void", voided.depth), Measure.of("in the temple", templed.depth), Measure.of("on the well's last tread", copied.depth), Measure.of("which is", last));
}

immutable RoomTag[3] FIND_AREAS = [GEODE_AREA, BUNKER_AREA, LAB_AREA];
enum size_t FIND_GROUNDS = 1500;
enum int FIND_HIGHEST = -20;
enum int FIND_LOWEST = -72;
enum int FIND_FLOOR_REACH = 12;
immutable float[2] FIND_SPOT = [1.5f, -1.5f];

struct FindTally {
    uint[FIND_AREAS.length] named;
    uint[FIND_AREAS.length] floored;

    bool isWhole() const {
        return named[0] > 0 && named[1] > 0 && named[2] > 0;
    }
}

bool isMaterialNear(ref Script world, SiteFrame line, float z, Material wanted) {
    bool found = false;
    int off = -FIND_FLOOR_REACH;
    while (off <= FIND_FLOOR_REACH && !found) {
        Position at = walk.columnPosition(world, line, FIND_SPOT[0], FIND_SPOT[1], z + off);
        world.game.generateWithin(at, Length(0));
        found = walk.isOf(walk.generatedAt(world, at), wanted);
        off += 1;
    }
    return found;
}

void findsPlaces(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    Array!uint grounds = groundsAround(world, FIND_GROUNDS);
    Material[FIND_AREAS.length] floors = [world.content.laid.worlds.crystal, world.base.slate, world.base.plaster];
    FindTally tally;
    size_t searched = 0;
    while (searched < grounds.length && !tally.isWhole()) {
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            if (sideAxis(corner, Face.first) < 3) {
                SiteFrame line = graph.view.turnSite(groundSite(grounds.ptr[searched], corner, Face.first), Turn.pitchUp);
                Maybe!size_t kind;
                int z = FIND_HIGHEST;
                while (!kind.exists && z >= FIND_LOWEST) {
                    AreaPath here = pathAt(world, walk.columnPosition(world, line, FIND_SPOT[0], FIND_SPOT[1], z + 0.5f));
                    foreach (at, area; FIND_AREAS) {
                        if (here.leaf() == areaOf(world.game, area)) {
                            kind = Maybe!size_t.of(at);
                        }
                    }
                    z -= 1;
                }
                if (kind.exists) {
                    tally.named[kind.value] += 1;
                    if (isMaterialNear(world, line, z + 1.5f, floors[kind.value])) {
                        tally.floored[kind.value] += 1;
                    }
                }
            }
        }
        searched += 1;
    }
    grounds.release();
    world.claim(Topic.navigation, "The finds under Worlds' ground are places of their own: going down the vertical line under each ground vertex near the start, where the area first names a geode its crystal lies on that line within twelve cells, where it names a bunker its slate floor does, and where it names a lab its plaster walls do.", tally.isWhole() && tally.floored == tally.named, Measure.of("grounds searched", searched), Measure.of("geodes named", tally.named[0]), Measure.of("with crystal", tally.floored[0]), Measure.of("bunkers named", tally.named[1]), Measure.of("with slate", tally.floored[1]), Measure.of("labs named", tally.named[2]), Measure.of("with plaster", tally.floored[2]));
}

void staircase(staircases.Staircase which, RoomTag area)(ref Script world) {
    staircases.start(world, which);
    world.enterRoute(2);
    world.wait(SETTLED_SECONDS);
    char[LINE_CAPACITY] buffer;
    world.claim(Topic.navigation, "On an impossible staircase the area names the staircase as a place in Escher: standing at its route's second stop, the area ends in the staircase's own name.", world.game.areas.current.leaf() == areaOf(world.game, area), Measure.of("area", shown(world.game, world.game.areas.current, buffer[])));
}

void escherRoom(ref Script world) {
    escher.arriveInEscher(world);
    if (!world.isFailed) {
        char[LINE_CAPACITY] buffer;
        world.claim(Topic.navigation, "Arriving in Escher under the backrooms, the body stands in its first hall, and the area says so: Escher, Escher hall.", world.game.areas.current == pathOf(world.game, ESCHER_HALL_AREA), Measure.of("area", shown(world.game, world.game.areas.current, buffer[])));
    }
}

enum double TEMPLE_BESIDE = 4;
enum double TEMPLE_SECONDS = 3;

void temple(ref Script world) {
    world.defaultWorld();
    Maybe!(temples.Seen) found = temples.nearestTemple(world);
    if (found.exists) {
        Graph* graph = &world.game.world.graph;
        const(Layout)* layout = &found.value.layout;
        temples.loadTemple(world, found.value);
        world.mode(MovementMode.walk);
        world.game.placeAt(temples.positionOf(*graph, found.value, temples.roomSpotOf(*layout)), Length(0));
        Watched watched;
        watch(world, watched);
        world.wait(TEMPLE_SECONDS);
        world.onStep(StepHook.init);
        AreaPath current = world.game.areas.current;
        bool inTemple = current.leaf() == Maybe!AreaId.of(areaOf(world.game, TEMPLE_AREA).value);
        bool toasted = watched.toasts.length > 0 && watched.toasts.ptr[watched.toasts.length - 1].path == current;
        char[LINE_CAPACITY] buffer;
        world.claim(Topic.navigation, "Inside a temple on the bottom rock the area is the bottom rock and then temple: the place is a temple because the body stands within the temple's plan, and a toast shows it.", inTemple && toasted, Measure.of("area", shown(world.game, current, buffer[])), Measure.of("toasts", watched.toasts.length));
        watched.release();
        Position beside = temples.positionOf(*graph, found.value, Vec(layout.baseX + TEMPLE_BESIDE, 0, temples.STOP_HEIGHT));
        world.game.generateWithin(beside, world.game.blockLength());
        AreaPath outside = areaPathAt(world.game, beside);
        char[LINE_CAPACITY] outsideShown;
        world.claim(Topic.navigation, "Beside a temple, a few blocks past the foot of its steps, the body is on the bottom rock but not in the temple.", outside.leaf() == Maybe!AreaId.of(areaOf(world.game, BOTTOM_ROCK_AREA).value), Measure.of("area beside", shown(world.game, outside, outsideShown[])));
    }
}

void saved(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.wait(SETTLED_SECONDS);
    Maybe!Position window = ensureUnderGround(world, Beneath.open);
    world.check(window.exists, "no node under a ground vertex near spawn is in the open void");
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(window.value, Length(0));
        world.wait(SETTLED_SECONDS);
        Array!Discovery before;
        before.appendAll(world.game.areas.found.slice());
        Writer writer;
        writeGame(world.game, writer);
        if (loadsBack(world, writer)) {
            bool kept = before.length >= 2 && before.ptr[1].from == Maybe!AreaId.of(before.ptr[0].area) && isSameFound(before.slice(), world.game.areas.found.slice());
            world.claim(Topic.saves, "The places found are in the save: loaded back, the same places come back in the order they were found, each with when it was found and the place the body came from.", kept, Measure.of("places found", before.length), Measure.of("loaded back", world.game.areas.found.length));
        }
        writer.bytes.release();
        before.release();
    }
}
