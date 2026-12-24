module app.scripts.areas;

import core.stdc.math : acos, cos, fabs, floor, sin, sqrt;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI, RADIANS_PER_DEGREE, clamped, higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3;
import common.character.controller : MovementMode;
import common.position : Position;
import common.worldgen.generation : Worldgen;
import common.content.load : Loaded;
import app.script : Script, StepHook;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.structure_caves : wayIntoCaves;
import app.scripts.structure_library : CopyWell, copyRoomUnder, ensureCopyWell, stopsDownWell;
import app.scripts.structure_subway : standAt;
import app.scripts.tests : MENU_HEIGHT, MENU_WIDTH;
import app.scripts.views : viewColumn;
import climb = app.scripts.climb;
import walk = app.scripts.walk;
import temples = app.scripts.temples;
import escher = app.scripts.escher;
import common.graph : Graph;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash, faceSite, forwarded, groundSite, sideAxis, turnSite;
import client.tilepaint : FACE_CORNERS;
import geometry.honeycomb : CORNER_COUNT, Corner, Face;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : HorosphereRef, ensureHorospheresAt;
import common.worldgen.measure : ensureSegmentSite;
import contract.material : Material;
import contract.site : SitePart, Span, Turn;
import contract.tags : KindTag, tagNamed;
import app.voidregions : MOST_PLACE_SAMPLES, RegionRule, Regioned, kindNameOf;
import app.voidsites : Sample, VoidSection = Section, VOID_MARGIN_EDGES, axesAt, belowCrust, isInSection, nextVertex, sampleVoid, seedUnderSpawn;
import plugins.turtle.vectors : Vec;
import plugins.worlds.temples : Layout;
import plugins.ship.trunk : KEEL_FLOOR, LANDINGS, StairStop, eachStairStop;
import plugins.game.game : RouteWaypoint;
import plugins.game.areas : AREAS, AREA_QUIET, AreaId, AreaKind, AreaPath, Crossing, Discovery, Finding, PASSAGES, Place, PlaceKind, Toast, areaNamed, areaPathAt, chainOf, crossingIndex, enterArea, hasUnseen, isCrossed, isFound, pathText, wayBetween;
import base.clock : nowMilliseconds;
import plugins.game.bindings : ACTIONS, Action;
import plugins.game.clicks : HudClick, Pressed, clickHud;
import plugins.game.game : Game, Linkage;
import plugins.game.keys : Key, KeyStroke;
import plugins.game.marks : MOST_MARKS, keepMark, route, toggleMark;
import client.drawing : Marker, ScreenPoint;
import geometry.lorentz : Point, Vec4;
import plugins.game.hud : Box, Hud, LINE_CAPACITY, Measures;
import plugins.game.input : Controls, ENTER_KEY, MARK_HERE_KEY, REMOVE_KEY, RENAME_KEY, typeText;
import plugins.game.mapabout : wayText;
import plugins.game.mapgraph : GridCell, MapGraph, WAY_CAPACITY, cardOf, chipOf, choosePlace, graphOf, markHere, markPlace, placeCode, placeOfCode, renameMark, rowOf, rowOfChip, toggleLead, unmark;
import plugins.game.maplayout : Picture, cardWidth, chipWidth, pictureOf;
import plugins.game.markers : MARK_HALF, MOST_MARKER_ANGLE, buildMarkers, nearbyEyeOf;
import plugins.game.restart : placeStructure;
import plugins.game.save : SaveData, Section, Writer, applyEdits, applyState, readGame, writeGame;
import plugins.game.ui : Act, Click, Screen, UiKind;
import plugins.game.visited : Look, Path, Route, pathsOf;

enum string WILD_AREA = "grounds:wild-area";
enum string CAVES_AREA = "caves:caves-area";
enum string LIBRARY_AREA = "library:library-area";
enum string STACKS_AREA = "library:stacks-area";
enum string COPY_ROOM_AREA = "library:copy-room-area";
immutable string[3] VOID_AREAS = ["worlds:upper-area", "worlds:drift-area", "worlds:branch-area"];
enum double SETTLED_SECONDS = 1.5;
enum double FLICKER_SECONDS = 0.4;
enum uint FLICKERS = 15;
enum uint STACKS_TREADS_UP = 12;

struct Watched {
    Array!Toast toasts;
    Maybe!Toast seen;
    AreaPath current;
    uint changes;

    void release() {
        toasts.release();
    }
}

void watchAreas(ref Script world, void* context) {
    Watched* watched = cast(Watched*) context;
    Maybe!Toast toast = world.game.areas.toast;
    if (toast.exists && toast != watched.seen) {
        watched.toasts.append(toast.value);
        watched.seen = toast;
    }
    if (world.game.areas.current != watched.current) {
        watched.changes += 1;
        watched.current = world.game.areas.current;
    }
}

void watch(ref Script world, ref Watched watched) {
    watched.current = world.game.areas.current;
    watched.seen = world.game.areas.toast;
    world.onStep(StepHook(&watchAreas, &watched));
}

Maybe!AreaId areaOf(ref const Game game, const(char)[] name) {
    return game.tables.areaKinds.slice().areaNamed(name);
}

AreaPath pathOf(ref const Game game, const(string)[] names...) {
    AreaPath path;
    foreach (name; names) {
        path.add(areaOf(game, name).value);
    }
    return path;
}

const(char)[] shown(ref const Game game, ref const AreaPath path, char[] buffer) {
    return game.tables.areaKinds.slice().pathText(path, buffer);
}

const(char)[] lastShown(ref const Game game, ref const Watched watched, char[] buffer) {
    if (watched.toasts.length == 0) {
        return "";
    } else {
        return game.tables.areaKinds.slice().pathText(watched.toasts.ptr[watched.toasts.length - 1].path, buffer);
    }
}

bool isVoidPath(ref const Game game, ref const AreaPath path) {
    bool placed = false;
    foreach (area; REGION_AREAS) {
        if (isRegionPath(game, path, area)) {
            placed = true;
        }
    }
    return placed;
}

AreaPath longestAreaPath(ref const Game game) {
    const(AreaKind)[] kinds = game.tables.areaKinds.slice();
    AreaPath longest;
    size_t most = 0;
    foreach (index; 0 .. kinds.length) {
        char[LINE_CAPACITY] buffer;
        AreaPath path = kinds.chainOf(AreaId(cast(ushort) index));
        size_t length = kinds.pathText(path, buffer[]).length;
        if (length > most) {
            most = length;
            longest = path;
        }
    }
    return longest;
}

void spawn(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Watched watched;
    watch(world, watched);
    world.wait(SETTLED_SECONDS);
    world.onStep(StepHook.init);
    char[LINE_CAPACITY] buffer;
    bool wild = world.game.areas.current == pathOf(world.game,WILD_AREA);
    bool marked = watched.toasts.length == 1 && watched.toasts.ptr[0].finding == Finding.discovered && watched.toasts.ptr[0].path == pathOf(world.game,WILD_AREA);
    world.claim(Topic.navigation, "Where Worlds starts the body is on wild ground: a second after the start the area is that ground's, and one toast shows it as a place found for the first time.", wild && marked, Measure.of("area", shown(world.game,world.game.areas.current, buffer[])), Measure.of("toasts", watched.toasts.length), Measure.of("places found", world.game.areas.found.length));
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
        AreaPath[3] wanted = [pathOf(world.game,LIBRARY_AREA), pathOf(world.game,LIBRARY_AREA, STACKS_AREA), pathOf(world.game,LIBRARY_AREA, STACKS_AREA, COPY_ROOM_AREA)];
        uint matched = 0;
        foreach (index, ref toast; watched.toasts.slice()) {
            if (index < wanted.length && toast.path == wanted[index] && toast.finding == Finding.discovered) {
                matched += 1;
            }
        }
        char[LINE_CAPACITY] buffer;
        bool journey = reached == stops.length && matched == wanted.length && watched.toasts.length == wanted.length && watched.changes == wanted.length;
        world.claim(Topic.navigation, "Walking from a library's floor in Worlds down its well into the copy room, the area goes from library to library, stacks to library, stacks, copy room: the area changes three times, with one toast each, each marked as a place found for the first time.", journey, Measure.of("stops reached", reached), Measure.of("stops", stops.length), Measure.of("area changes", watched.changes), Measure.of("toasts", watched.toasts.length), Measure.of("toasts as expected", matched), Measure.of("last toast", lastShown(world.game,watched, buffer[])));
        const(Discovery)[] found = world.game.areas.found.slice();
        bool cameFrom = found.length >= 3 && found[found.length - 1].from == Maybe!AreaId.of(areaOf(world.game,STACKS_AREA).value) && found[found.length - 2].from == Maybe!AreaId.of(areaOf(world.game,LIBRARY_AREA).value);
        world.claim(Topic.navigation, "Each place is kept with the place the body came from when it was first entered: the copy room came from the stacks, and the stacks from the library.", cameFrom, Measure.of("places found", found.length));
        watched.release();
        passages(world);
        reenter(world, stops.ptr[0], room);
        flicker(world, room, stops.ptr[stops.length - 1 - STACKS_TREADS_UP]);
        walkedAgain(world, stops.slice()[stops.length - 1 - STACKS_TREADS_UP .. $]);
        savedPassages(world);
        stops.release();
    }
}

uint crossedBetween(ref Script world, string one, string other) {
    MaybeIndex!uint index = crossingIndex(world.game, areaOf(world.game,one).value, areaOf(world.game,other).value);
    if (index.exists) {
        return world.game.areas.crossings.ptr[index.value].count;
    } else {
        return 0;
    }
}

bool isWay(ref const Game game, const(AreaId)[] way, const(string)[] names...) {
    size_t index = 0;
    while (index < way.length && index < names.length && way[index] == areaOf(game, names[index]).value) {
        index += 1;
    }
    return way.length == names.length && index == names.length;
}

void passages(ref Script world) {
    uint down = crossedBetween(world, LIBRARY_AREA, STACKS_AREA);
    uint deeper = crossedBetween(world, STACKS_AREA, COPY_ROOM_AREA);
    size_t kept = world.game.areas.crossings.length;
    world.claim(Topic.navigation, "Each passage the body walks between two places is kept as a link between them: walking from a library's floor down its well into the copy room keeps two links, library to stacks and stacks to copy room, each walked once, and none for the floor the body was set down on.", kept == 2 && down == 1 && deeper == 1, Measure.of("links kept", kept), Measure.of("library to stacks", down), Measure.of("stacks to copy room", deeper));
    Array!AreaId way;
    bool joined = wayBetween(world.game, areaOf(world.game,COPY_ROOM_AREA).value, areaOf(world.game,LIBRARY_AREA).value, way);
    char[WAY_CAPACITY] buffer;
    world.claim(Topic.navigation, "The way back from the copy room to the library's floor is the chain of passages walked, the shortest by links: copy room, stacks, library, two passages.", joined && isWay(world.game, way.slice(), COPY_ROOM_AREA, STACKS_AREA, LIBRARY_AREA), Measure.of("passages", way.length - 1), Measure.of("way", wayText(world.game.tables.areaKinds.slice(), way.slice(), buffer[])));
    way.release();
}

void walkedAgain(ref Script world, const(Position)[] stair) {
    world.mode(MovementMode.walk);
    world.game.placeAt(stair[0], world.game.bodyExtent() + world.game.character.skin);
    world.wait(SETTLED_SECONDS);
    AreaPath above = world.game.areas.current;
    size_t reached = climb.followStops(world, stair[1 .. $]) + 1;
    world.wait(SETTLED_SECONDS);
    uint deeper = crossedBetween(world, STACKS_AREA, COPY_ROOM_AREA);
    uint down = crossedBetween(world, LIBRARY_AREA, STACKS_AREA);
    bool walked = above == pathOf(world.game,LIBRARY_AREA, STACKS_AREA) && reached == stair.length && world.game.areas.current == pathOf(world.game,LIBRARY_AREA, STACKS_AREA, COPY_ROOM_AREA);
    world.claim(Topic.navigation, "A link counts how often it is walked: set down on the stair in the stacks and walking down into the copy room again, the link between them counts two walks and stays one link, and the library's link to the stacks still counts one.", walked && deeper == 2 && down == 1 && world.game.areas.crossings.length == 2, Measure.of("stops reached", reached), Measure.of("stops", stair.length), Measure.of("stacks to copy room", deeper), Measure.of("library to stacks", down), Measure.of("links kept", world.game.areas.crossings.length));
}

bool isSameCrossings(const(Crossing)[] a, const(Crossing)[] b) {
    size_t index = 0;
    while (index < a.length && index < b.length && a[index] == b[index]) {
        index += 1;
    }
    return a.length == b.length && index == a.length;
}

void savedPassages(ref Script world) {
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
        world.claim(Topic.saves, "The places found with the place each was first found inside, the links walked between them with their counts and times, and the place each map mark lies in are in the save: loaded back, they are the same.", kept && markedIn == Maybe!AreaId.of(areaOf(world.game,COPY_ROOM_AREA).value), Measure.of("places", found.length), Measure.of("links", crossings.length), Measure.of("marks", marks), Measure.of("links loaded", world.game.areas.crossings.length));
    }
    writer.bytes.release();
    Writer older;
    withoutSection(PASSAGES, world.game, older);
    if (loadsBack(world, older)) {
        bool bare = world.game.areas.crossings.length == 0 && world.game.marks.length == marks && !world.game.marks.ptr[marks - 1].area.exists && world.game.areas.found.length == found.length && !world.game.areas.found.ptr[found.length - 1].within.exists;
        world.claim(Topic.saves, "A save written without the links, as a build before them wrote it, loads with the places found and the marks but no links; its places stand on their own and its marks lie in no known place.", bare, Measure.of("links after loading", world.game.areas.crossings.length), Measure.of("places after loading", world.game.areas.found.length));
    }
    older.bytes.release();
    found.release();
    crossings.release();
}

void withoutSection(ref const Section left, ref Game game, ref Writer writer) {
    Array!Section kept;
    foreach (section; game.linkage.sections) {
        if (section.name != left.name) {
            kept.append(section);
        }
    }
    const(Linkage)* whole = game.linkage;
    Linkage fewer = *whole;
    fewer.sections = kept.slice();
    game.linkage = &fewer;
    writeGame(game, writer);
    game.linkage = whole;
    kept.release();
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
    bool again = watched.toasts.length == 2 && watched.toasts.ptr[0].path == pathOf(world.game,LIBRARY_AREA) && watched.toasts.ptr[1].path == pathOf(world.game,LIBRARY_AREA, STACKS_AREA, COPY_ROOM_AREA) && watched.toasts.ptr[0].finding == Finding.revisited && watched.toasts.ptr[1].finding == Finding.revisited;
    world.claim(Topic.navigation, "Going back to places found before shows a toast that is not marked as found: back on the library floor, then back in the copy room, more than ten seconds after leaving each.", again, Measure.of("toasts", watched.toasts.length), Measure.of("last toast", lastShown(world.game,watched, buffer[])));
    world.claim(Topic.navigation, "Being put somewhere is not a passage: set down on the library's floor and then in the copy room, the body changes place twice and the links stay the two it walked, each counted once.", world.game.areas.crossings.length == 2 && crossedBetween(world, LIBRARY_AREA, STACKS_AREA) == 1 && crossedBetween(world, STACKS_AREA, COPY_ROOM_AREA) == 1, Measure.of("links kept", world.game.areas.crossings.length));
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
    const(char)[] stairArea = shown(world.game,above, buffer[]);
    world.check(above == pathOf(world.game,LIBRARY_AREA, STACKS_AREA), "the tread %u treads above the end of the stair is not in the stacks but in '%.*s'", STACKS_TREADS_UP, cast(int) stairArea.length, stairArea.ptr);
    world.claim(Topic.navigation, "A body that keeps crossing a border between two places, faster than once a second, stays in the place it was in: no area change and no toast.", watched.changes == 0 && watched.toasts.length == 0, Measure.of("crossings", FLICKERS), Measure.of("seconds between crossings", FLICKER_SECONDS), Measure.of("area changes", watched.changes), Measure.of("toasts", watched.toasts.length));
    watched.release();
}

void underground(ref Script world) {
    world.defaultWorld();
    Array!Position path = wayIntoCaves(world);
    standAt(world, path.ptr[0]);
    world.wait(SETTLED_SECONDS);
    AreaPath before = world.game.areas.current;
    climb.followPath(world, path.slice());
    path.release();
    world.wait(SETTLED_SECONDS);
    if (!world.isFailed) {
        char[LINE_CAPACITY] buffer;
        char[LINE_CAPACITY] below;
        bool caves = before == pathOf(world.game,WILD_AREA) && world.game.areas.current == pathOf(world.game,WILD_AREA, CAVES_AREA);
        world.claim(Topic.navigation, "Outside the default world's way into the caves the body is on wild ground; walked down it, the area says it is in the caves under that ground.", caves, Measure.of("outside", shown(world.game,before, buffer[])), Measure.of("walked in", shown(world.game,world.game.areas.current, below[])));
        world.claim(Topic.navigation, "Walking into the caves from the open ground keeps one link, wild ground to caves.", caves && world.game.areas.crossings.length == 1 && crossedBetween(world, WILD_AREA, CAVES_AREA) == 1, Measure.of("links kept", world.game.areas.crossings.length));
    }
    Maybe!SiteFrame broken = seedUnderSpawn(world.game.world.graph);
    world.check(broken.exists, "no vertex under a ground vertex near spawn is in the open void below the hanging ways");
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(walk.columnPosition(world, broken.value, 0.5f, 0.5f, REGION_STAND_CELLS), Length(0));
        world.wait(SETTLED_SECONDS);
        char[LINE_CAPACITY] buffer;
        world.claim(Topic.navigation, "In the open void under the default world's crust the area names the ground above, the layer of the void the body is in and the kind of place it is in there.", isVoidPath(world.game,world.game.areas.current), Measure.of("area", shown(world.game,world.game.areas.current, buffer[])));
        AreaId layer = world.game.areas.current.leaf().value;
        Array!AreaId way;
        bool joined = wayBetween(world.game, layer, areaOf(world.game,WILD_AREA).value, way);
        way.release();
        world.claim(Topic.navigation, "A place reached only by being put there has no link and no way back on the map: set down in the open void from the caves, the void's layer has no passage to wild ground.", isVoidPath(world.game,world.game.areas.current) && !isCrossed(world.game, layer) && !joined, Measure.of("links kept", world.game.areas.crossings.length));
    }
}

immutable string[6] REGION_KINDS = ["lattice:works", "lattice:gardens", "lattice:grove", "lattice:islands", "lattice:rocks", "lattice:open"];
immutable string[6] REGION_AREAS = ["lattice:works-area", "lattice:gardens-area", "lattice:grove-area", "lattice:islands-area", "lattice:rocks-area", "lattice:open-area"];
enum float REGION_STAND_CELLS = 2.5f;

struct RegionSeeds {
    Maybe!SiteFrame[REGION_KINDS.length] seeds;
    Maybe!SiteFrame border;
    Maybe!SiteFrame beyond;
}

RegionSeeds regionSeeds(ref Graph graph, Loaded* loaded) {
    RegionSeeds found;
    Maybe!SiteFrame first = seedUnderSpawn(graph);
    if (first.exists) {
        Array!Sample samples;
        sampleVoid(graph, first.value, MOST_PLACE_SAMPLES, samples);
        RegionRule rule = RegionRule.make(loaded);
        foreach (ref sample; samples.slice()) {
            Regioned region = rule.regionOf(graph, sample.at, sample.vertex);
            if (region.distance == 0 && region.kind < rule.weights.kinds.count) {
                const(char)[] name = kindNameOf(&rule.api, region.kind, rule.weights.kinds.count);
                foreach (index, kind; REGION_KINDS) {
                    if (name == kind && !found.seeds[index].exists) {
                        found.seeds[index] = Maybe!SiteFrame.of(sample.up);
                    }
                }
            }
        }
        rule.release();
        samples.release();
    }
    return found;
}

bool isVoidLayer(ref const Game game, AreaId area) {
    size_t index = 0;
    while (index < VOID_AREAS.length && areaOf(game, VOID_AREAS[index]).value != area) {
        index += 1;
    }
    return index < VOID_AREAS.length;
}

bool isRegionPath(ref const Game game, ref const AreaPath path, string area) {
    return path.count == 3 && path.areas[0] == areaOf(game, WILD_AREA).value && isVoidLayer(game, path.areas[1]) && path.areas[2] == areaOf(game, area).value;
}

void voidPlaces(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    RegionSeeds seeds = regionSeeds(*graph, world.game.loaded);
    uint found = 0;
    uint named = 0;
    char[LINE_CAPACITY] buffer;
    const(char)[] wrong = "";
    foreach (index, seed; seeds.seeds) {
        if (seed.exists && !world.isFailed) {
            found += 1;
            world.mode(MovementMode.noclip);
            world.game.placeAt(walk.columnPosition(world, seed.value, 0.5f, 0.5f, REGION_STAND_CELLS), Length(0));
            world.wait(SETTLED_SECONDS);
            if (isRegionPath(world.game,world.game.areas.current, REGION_AREAS[index])) {
                named += 1;
            } else if (wrong.length == 0) {
                wrong = shown(world.game,world.game.areas.current, buffer[]);
            }
        }
    }
    world.claim(Topic.navigation, "In the void under Worlds' crust the area names the kind of place the body is in after the void's layer: set down at the seed of the nearest place of each of the six kinds under spawn, the area is wild ground, the layer, then that kind's place and no other.", found == REGION_KINDS.length && named == found, Measure.of("kinds found within the vertices searched", found), Measure.of("named as their kind", named), Measure.of("first named otherwise", wrong));
}

enum uint BORDER_STEPS = 16;
enum float BORDER_OFF_CELLS = 1.5f;
enum float BORDER_ALONG_CELLS = 0.5f;
enum double BORDER_STEP_SECONDS = 0.4;

struct Border {
    SiteFrame axis;
    AreaId near;
    AreaId far;
}

Maybe!Border borderNear(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Maybe!Border found;
    Maybe!SiteFrame first = seedUnderSpawn(*graph);
    if (first.exists) {
        Array!Sample samples;
        sampleVoid(*graph, first.value, MOST_PLACE_SAMPLES, samples);
        RegionRule rule = RegionRule.make(world.game.loaded);
        size_t index = 0;
        while (!found.exists && index < samples.length) {
            Sample sample = samples.ptr[index];
            Regioned region = rule.regionOf(*graph, sample.at, sample.vertex);
            foreach (axis; axesAt(*graph, sample.at)) {
                SiteFrame beside = nextVertex(*graph, axis);
                Regioned other = rule.regionOf(*graph, beside, graph.view.ensureSiteHash(beside, SitePart.vertex));
                if (!found.exists && region.kind < rule.weights.kinds.count && other.kind < rule.weights.kinds.count && other.kind != region.kind && belowCrust(*graph, beside) > VOID_MARGIN_EDGES && isInSection(*graph, beside, VoidSection.broken)) {
                    found = Maybe!Border.of(Border(axis, areaOf(world.game, REGION_AREAS[kindIndexIn(kindNameOf(&rule.api, region.kind, rule.weights.kinds.count))]).value, areaOf(world.game, REGION_AREAS[kindIndexIn(kindNameOf(&rule.api, other.kind, rule.weights.kinds.count))]).value));
                }
            }
            index += 1;
        }
        rule.release();
        samples.release();
    }
    return found;
}

size_t kindIndexIn(const(char)[] name) {
    size_t index = 0;
    while (index < REGION_KINDS.length && REGION_KINDS[index] != name) {
        index += 1;
    }
    return index;
}

void voidBorder(ref Script world) {
    world.defaultWorld();
    Maybe!Border border = borderNear(world);
    world.check(border.exists, "no two vertices of the open void under spawn lie in places of different kinds an edge apart");
    if (!world.isFailed) {
        float half = edgeCells(world.game.world.graph.layout.dimension) / 2.0f;
        Watched watched;
        world.mode(MovementMode.noclip);
        world.game.placeAt(walk.columnPosition(world, border.value.axis, 0.5f, 0.5f, half - BORDER_OFF_CELLS), Length(0));
        world.wait(SETTLED_SECONDS);
        AreaPath before = world.game.areas.current;
        watch(world, watched);
        foreach (step; 0 .. BORDER_STEPS) {
            float side = -BORDER_OFF_CELLS;
            if (step % 2 == 0) {
                side = BORDER_OFF_CELLS;
            }
            world.game.placeAt(walk.columnPosition(world, border.value.axis, 0.5f + step * BORDER_ALONG_CELLS, 0.5f, half + side), Length(0));
            world.wait(BORDER_STEP_SECONDS);
        }
        uint wobbled = watched.changes;
        size_t wobbleToasts = watched.toasts.length;
        world.game.placeAt(walk.columnPosition(world, border.value.axis, 0.5f, 0.5f, half + BORDER_OFF_CELLS), Length(0));
        world.wait(SETTLED_SECONDS);
        world.onStep(StepHook.init);
        char[LINE_CAPACITY] buffer;
        char[LINE_CAPACITY] after;
        bool held = before.leaf() == Maybe!AreaId.of(border.value.near) && wobbled == 0 && wobbleToasts == 0;
        bool crossed = world.game.areas.current.leaf() == Maybe!AreaId.of(border.value.far) && watched.changes == 1 && watched.toasts.length == 1;
        world.claim(Topic.navigation, "Going along the border between two places of the void, stepping from one side to the other every 0.4 seconds for six seconds, the area stays the place the body came from with no toast; once the body stays across, the area changes once to the other place with one toast.", held && crossed, Measure.of("before", shown(world.game,before, buffer[])), Measure.of("area changes along the border", wobbled), Measure.of("toasts along the border", wobbleToasts), Measure.of("after crossing", shown(world.game,world.game.areas.current, after[])), Measure.of("area changes in all", watched.changes));
        watched.release();
    }
}

enum string SHIP_AREA = "ship:ship-area";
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
    world.release(Key.forward, Key.up);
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

uint toastsMatching(ref const Watched watched, const(AreaPath)[] wanted) {
    uint matched = 0;
    foreach (index, ref toast; watched.toasts.slice()) {
        if (index < wanted.length && toast.path == wanted[index] && toast.finding == Finding.discovered) {
            matched += 1;
        }
    }
    return matched;
}

void shipWalk(ref Script world) {
    world.structure("ship");
    world.enterRoute();
    world.wait(SETTLED_SECONDS);
    char[LINE_CAPACITY] outside;
    bool apart = world.game.areas.current.count == 0 || world.game.areas.current.areas[0] != areaOf(world.game,SHIP_AREA).value;
    world.claim(Topic.navigation, "Standing outside the door at the foot of the Ship's trunk is not being in the Ship: the area there names no part of it.", apart, Measure.of("area outside the door", shown(world.game,world.game.areas.current, outside[])));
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
    AreaPath[4] wanted = [pathOf(world.game,SHIP_AREA, "ship:trunk-area"), pathOf(world.game,SHIP_AREA, "ship:cabin-area"), pathOf(world.game,SHIP_AREA, "ship:tether-area"), pathOf(world.game,SHIP_AREA, "ship:pivot-area")];
    uint matched = toastsMatching(watched, wanted[]);
    char[LINE_CAPACITY] buffer;
    bool whole = world.routeWaypoint(first + 1 + walked).exists == false;
    world.claim(Topic.navigation, "Climbing the Ship's route from near the top of its trunk into the cabin over it, along the cabin, up its tether and into the pivot, the area is Ship then the part the body is in: trunk, cabin, tether, pivot, each toasted once as a place found for the first time.", whole && matched == wanted.length && watched.toasts.length == wanted.length && watched.changes == wanted.length, Measure.of("stops walked", walked), Measure.of("toasts", watched.toasts.length), Measure.of("toasts as expected", matched), Measure.of("area changes", watched.changes), Measure.of("last toast", lastShown(world.game,watched, buffer[])));
    watched.release();
}

void shipGraphView(ref Script view) {
    view.structure("ship");
    size_t first = trunkStops(view) - TRUNK_STOPS_WALKED;
    view.enterRoute(first);
    view.wait(SETTLED_SECONDS);
    followFrom(view, first + 1);
    view.wait(SETTLED_SECONDS);
    view.game.openScreen(Screen.map);
}

enum string CITY_AREA = "grounds:city-area";
enum string SUBWAY_AREA = "blocks:subway-area";
enum string STATION_AREA = "blocks:station-area";
enum float STAND_OVER = 1.5f;
enum float PLATFORM_Z = 8.5f;
enum int TRACK_Z = 10;

bool isPassingBore(ref Script world, walk.Sided end) {
    return end.holds(world, walk.SUBWAY_MIDDLE, walk.SUBWAY_BED, TRACK_Z, walk.SUBWAY_BALLAST) && !walk.isStation(world, end);
}

AreaPath pathStandingAt(ref Script world, Position at) {
    world.mode(MovementMode.noclip);
    world.game.placeAt(at, Length(0));
    world.wait(SETTLED_SECONDS);
    return world.game.areas.current;
}

void cityPlaces(ref Script world) {
    world.structure("city");
    Maybe!(walk.Sided) station = walk.ensureSided!(walk.isEntrance)(world);
    Maybe!(walk.Sided) passing = walk.ensureSided!isPassingBore(world);
    world.check(station.exists && passing.exists, "no kept station with an entrance, or no tunnel without a station, lies under a street near the city's start");
    if (!world.isFailed) {
        float middle = walk.SUBWAY_MIDDLE + 0.5f;
        float track = TRACK_Z + 0.5f;
        AreaPath street = pathStandingAt(world, station.value.spot(world, track, STAND_OVER, track));
        AreaPath platform = pathStandingAt(world, station.value.spot(world, middle, walk.SUBWAY_PLATFORM + STAND_OVER, PLATFORM_Z));
        AreaPath tunnel = pathStandingAt(world, passing.value.spot(world, middle, walk.SUBWAY_BED + STAND_OVER, track));
        char[LINE_CAPACITY] streetShown;
        char[LINE_CAPACITY] platformShown;
        char[LINE_CAPACITY] tunnelShown;
        bool named = street == pathOf(world.game,CITY_AREA) && platform == pathOf(world.game,CITY_AREA, SUBWAY_AREA, STATION_AREA) && tunnel == pathOf(world.game,CITY_AREA, SUBWAY_AREA);
        world.claim(Topic.navigation, "The city's subway is a place under its streets and a station a place in the subway: standing on a station's platform the area is city, subway, station; between the rails of a tunnel with no station it is city, subway; on the street over the station it is the city alone.", named, Measure.of("on the street", shown(world.game,street, streetShown[])), Measure.of("on the platform", shown(world.game,platform, platformShown[])), Measure.of("in the tunnel", shown(world.game,tunnel, tunnelShown[])));
    }
}

enum string BACKROOMS_AREA = "grounds:backrooms-area";
immutable string[4] LEVEL_AREAS = ["backrooms:offices-area", "backrooms:houses-area", "backrooms:mazes-area", "backrooms:works-area"];
enum int LEVEL_SWEEP_TOP = 40;
enum int LEVEL_SWEEP_BOTTOM = -120;
enum float LEVEL_SWEEP_ACROSS = 6.5f;

void backroomsLevels(ref Script world) {
    world.structure("backrooms");
    Graph* graph = &world.game.world.graph;
    SiteFrame column = upright(*graph, walk.ensureStart(world));
    Array!AreaPath seen;
    int z = LEVEL_SWEEP_TOP;
    while (z >= LEVEL_SWEEP_BOTTOM) {
        AreaPath here = areaPathAt(world.game, walk.columnPosition(world, column, LEVEL_SWEEP_ACROSS, LEVEL_SWEEP_ACROSS, z + 0.5f));
        if (here.count > 1 && (seen.length == 0 || seen.ptr[seen.length - 1] != here)) {
            seen.append(here);
        }
        z -= 1;
    }
    uint matched = 0;
    foreach (index, ref path; seen.slice()) {
        if (index < LEVEL_AREAS.length && path == pathOf(world.game,BACKROOMS_AREA, LEVEL_AREAS[index])) {
            matched += 1;
        }
    }
    char[LINE_CAPACITY] buffer;
    const(char)[] last = "";
    if (seen.length > 0) {
        last = shown(world.game,seen.ptr[seen.length - 1], buffer[]);
    }
    world.claim(Topic.navigation, "The backrooms' levels are places in the backrooms: going down the column at the start a cell at a time, the places named within the backrooms are each level in turn and none twice, offices, houses, mazes, works.", matched == LEVEL_AREAS.length && seen.length == LEVEL_AREAS.length, Measure.of("places met going down", seen.length), Measure.of("in the levels' order", matched), Measure.of("lowest", last));
    seen.release();
}

enum size_t LEVEL_VIEW_FACES = 3;
enum float LEVEL_EYE_INSET = 0.5f;
enum int LEVEL_AIM_AHEAD = 5;

struct OpenLine {
    SiteFrame column;
    int y;
    int z;
    int from;
    int length;
}

bool isOnLevel(ref Script world, SiteFrame column, int z, string area) {
    AreaPath here = areaPathAt(world.game, walk.columnPosition(world, column, LEVEL_SWEEP_ACROSS, LEVEL_SWEEP_ACROSS, z + 0.5f));
    return here.leaf() == Maybe!AreaId.of(areaOf(world.game, area).value);
}

OpenLine longestIn(ref Script world, SiteFrame column, int z, OpenLine best) {
    int half = world.game.world.graph.layout.dimension;
    OpenLine longest = best;
    foreach (y; -half .. half) {
        int run = 0;
        foreach (x; -half .. half) {
            if (isOpenCell(world, column, x, y, z)) {
                run += 1;
            } else {
                run = 0;
            }
            if (run > longest.length) {
                longest = OpenLine(column, y, z, x - run + 1, run);
            }
        }
    }
    return longest;
}

void levelView(string area)(ref Script view) {
    view.structure("backrooms");
    Graph* graph = &view.game.world.graph;
    SiteFrame start = upright(*graph, walk.ensureStart(view));
    Array!uint grounds = walk.groundsAround(view, LEVEL_VIEW_FACES);
    OpenLine longest;
    foreach (z; LEVEL_SWEEP_BOTTOM .. LEVEL_SWEEP_TOP) {
        if (isOnLevel(view, start, z, area)) {
            foreach (ground; grounds.slice()) {
                SiteFrame corner = faceSite(ground, Face.first);
                foreach (index; 0 .. FACE_CORNERS) {
                    longest = longestIn(view, upright(*graph, corner), z, longest);
                    corner = graph.view.turnSite(forwarded(corner, 1), Turn.right);
                }
            }
        }
    }
    grounds.release();
    view.check(longest.length > 0, "nothing is open at any height the backrooms name %s", area.ptr);
    if (!view.isFailed) {
        float across = longest.y + LEVEL_EYE_INSET;
        float eye = longest.z + LEVEL_EYE_INSET;
        float from = longest.from + LEVEL_EYE_INSET;
        viewColumn(view, longest.column, from, across, eye, from + LEVEL_AIM_AHEAD, across, eye);
    }
}

SiteFrame upright(ref Graph graph, SiteFrame site) {
    return graph.view.turnSite(graph.view.turnSite(site, Turn.pitchUp), Turn.rollRight);
}

enum string LIBRARY_HALL_AREA = "library:hall-area";
enum string ATRIUM_AREA = "library:atrium-area";
enum size_t LIBRARY_FACES = 60;
enum float QUARTER_MIDDLE = 5.5f;
enum int HALL_TABLE_Z = 1;
enum int MIDDLE_FLOOR_Z = 0;
enum int BEYOND_BALCONY = 9;
enum string HALL_TABLE = "base:oak-wood";

struct HallTally {
    uint quarters;
    uint halls;
    uint tabled;
    uint atria;
    uint open;
    uint plain;
    uint floored;
}

void libraryHalls(ref Script world) {
    world.structure("library");
    Graph* graph = &world.game.world.graph;
    Array!uint grounds = walk.groundsAround(world, LIBRARY_FACES);
    HallTally tally;
    foreach (ground; grounds.slice()) {
        SiteFrame corner = faceSite(ground, Face.first);
        foreach (index; 0 .. FACE_CORNERS) {
            SiteFrame column = upright(*graph, corner);
            int middle = cast(int) QUARTER_MIDDLE;
            world.game.generateWithin(walk.cellPosition(world, column, middle, middle, MIDDLE_FLOOR_Z), world.game.blockLength());
            AreaPath here = areaPathAt(world.game, walk.columnPosition(world, column, QUARTER_MIDDLE, QUARTER_MIDDLE, HALL_TABLE_Z + 1.5f));
            bool table = walk.isMaterial(world,walk.generatedAt(world, walk.cellPosition(world, column, middle, middle, HALL_TABLE_Z)), HALL_TABLE);
            Maybe!Material floor = walk.generatedAt(world, walk.cellPosition(world, column, BEYOND_BALCONY, BEYOND_BALCONY, MIDDLE_FLOOR_Z));
            bool open = floor.exists && floor.value == Material.none;
            tally.quarters += 1;
            if (here == pathOf(world.game,LIBRARY_AREA, LIBRARY_HALL_AREA)) {
                tally.halls += 1;
                if (table) {
                    tally.tabled += 1;
                }
            } else if (here == pathOf(world.game,LIBRARY_AREA, ATRIUM_AREA)) {
                tally.atria += 1;
                if (open) {
                    tally.open += 1;
                }
            } else if (here == pathOf(world.game,LIBRARY_AREA)) {
                tally.plain += 1;
                if (!table && !open) {
                    tally.floored += 1;
                }
            }
            corner = graph.view.turnSite(forwarded(corner, 1), Turn.right);
        }
    }
    grounds.release();
    world.claim(Topic.navigation, "The library's reading halls and atria are places in the library, told by the face its quarter belongs to: over the quarters of the faces nearest the library's start, where the area says reading hall the hall's long table stands at the quarter's middle a cell over the floor, where it says atrium the quarter is open through the floor between its stories, and everywhere else it says library alone over a floor with no such table.", tally.halls > 0 && tally.atria > 0 && tally.tabled == tally.halls && tally.open == tally.atria && tally.floored == tally.plain && tally.halls + tally.atria + tally.plain == tally.quarters, Measure.of("quarters", tally.quarters), Measure.of("reading hall", tally.halls), Measure.of("of them with the table", tally.tabled), Measure.of("atrium", tally.atria), Measure.of("of them open", tally.open), Measure.of("library alone", tally.plain), Measure.of("of them floored, no table", tally.floored));
}

enum uint COST_CALLS = 40;
enum uint COST_ROUNDS = 5;
enum double MICROSECONDS_PER_MILLISECOND = 1000;

struct Cost {
    double place = double.infinity;
    size_t depth;
}

Cost costAt(ref Script world, Position at) {
    world.game.generateWithin(at, world.game.blockLength());
    Cost least;
    least.depth = areaPathAt(world.game, at).count;
    foreach (round; 0 .. COST_ROUNDS) {
        double start = nowMilliseconds();
        foreach (call; 0 .. COST_CALLS) {
            AreaPath path = areaPathAt(world.game, at);
        }
        double end = nowMilliseconds();
        least.place = lowerOf(least.place, (end - start) * MICROSECONDS_PER_MILLISECOND / COST_CALLS);
    }
    return least;
}

void areaCost(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Cost spawned = costAt(world, world.game.characterState.position);
    Graph* graph = &world.game.world.graph;
    RegionSeeds seeds = regionSeeds(*graph, world.game.loaded);
    Cost voided;
    if (seeds.seeds[0].exists) {
        voided = costAt(world, walk.columnPosition(world, seeds.seeds[0].value, 0.5f, 0.5f, REGION_STAND_CELLS));
    }
    Cost templed;
    Maybe!(temples.Seen) found = temples.nearestTemple(world);
    if (found.exists) {
        temples.loadTemple(world, found.value);
        templed = costAt(world, temples.positionOf(*graph, found.value, temples.roomSpotOf(found.value.layout)));
    }
    Cost copied;
    Cost floored;
    Maybe!CopyWell well = ensureCopyWell(world);
    if (well.exists) {
        Maybe!int depth = copyRoomUnder(world, well.value.up);
        if (depth.exists) {
            Array!Position stops;
            stopsDownWell(world, well.value, depth.value, stops);
            copied = costAt(world, stops.ptr[stops.length - 1]);
            floored = costAt(world, stops.ptr[0]);
            stops.release();
        }
    }
    double worst = higherOf(higherOf(higherOf(spawned.place, voided.place), higherOf(templed.place, copied.place)), floored.place);
    world.claim(Topic.navigation, "Telling which place the body is in, from the rules that build the places, costs under a fiftieth of a 60 Hz frame a call at each place measured in Worlds: on the ground at the start, in a place of the void, in a temple on the bottom rock, on a library's floor at its well and on the last tread of the well; the least of five rounds of forty calls.", worst < FRAME_FIFTIETH_MICROSECONDS && voided.depth == 3 && templed.depth == 4 && copied.depth == 2, Measure.of("at the start, microseconds", spawned.place), Measure.of("in the void", voided.place), Measure.of("in a temple", templed.place), Measure.of("on the library's floor", floored.place), Measure.of("on the well's last tread", copied.place), Measure.of("places deep in the void", voided.depth), Measure.of("in the temple", templed.depth), Measure.of("on the well's last tread", copied.depth));
}

enum double FRAME_FIFTIETH_MICROSECONDS = 333.3;

immutable string[3] FIND_AREAS = ["worlds:geode-area", "worlds:bunker-area", "worlds:lab-area"];
immutable string[3] FIND_FLOORS = ["worlds:crystal", "base:steel", "base:plaster"];
enum size_t FIND_GROUNDS = 400;
enum int FIND_HIGHEST = -20;
enum int FIND_LOWEST = -72;
enum int FIND_FLOOR_REACH = 12;
immutable float[2] FIND_SPOT = [1.5f, -1.5f];

struct FindTally {
    uint[FIND_AREAS.length] named;
    uint[FIND_AREAS.length] floored;
}

bool isMaterialNear(ref Script world, SiteFrame line, float z, string wanted) {
    bool found = false;
    int off = -FIND_FLOOR_REACH;
    while (off <= FIND_FLOOR_REACH && !found) {
        Position at = walk.columnPosition(world, line, FIND_SPOT[0], FIND_SPOT[1], z + off);
        world.game.generateWithin(at, Length(0));
        found = walk.isMaterial(world,walk.generatedAt(world, at), wanted);
        off += 1;
    }
    return found;
}

void findsPlaces(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    Array!uint grounds = walk.groundsAround(world, FIND_GROUNDS);
    FindTally tally;
    foreach (ground; grounds.slice()) {
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            if (sideAxis(corner, Face.first) < 3) {
                SiteFrame line = graph.view.turnSite(groundSite(ground, corner, Face.first), Turn.pitchUp);
                Maybe!size_t kind;
                int z = FIND_HIGHEST;
                while (!kind.exists && z >= FIND_LOWEST) {
                    Position spot = walk.columnPosition(world, line, FIND_SPOT[0], FIND_SPOT[1], z + 0.5f);
                    (*graph).ensureGravityAt(spot);
                    AreaPath here = areaPathAt(world.game, spot);
                    foreach (at, name; FIND_AREAS) {
                        if (here.leaf() == Maybe!AreaId.of(areaOf(world.game,name).value)) {
                            kind = Maybe!size_t.of(at);
                        }
                    }
                    z -= 1;
                }
                if (kind.exists) {
                    tally.named[kind.value] += 1;
                    if (isMaterialNear(world, line, z + 1.5f, FIND_FLOORS[kind.value])) {
                        tally.floored[kind.value] += 1;
                    }
                }
            }
        }
    }
    grounds.release();
    world.claim(Topic.navigation, "The finds under Worlds' ground are places of their own: going down the vertical line under each ground vertex near the start, where the area first names a geode its crystal lies on that line within twelve cells, where it names a bunker its steel floor does, and where it names a lab its plaster walls do.", tally.named[0] > 0 && tally.named[1] > 0 && tally.named[2] > 0 && tally.floored == tally.named, Measure.of("geodes named", tally.named[0]), Measure.of("with crystal", tally.floored[0]), Measure.of("bunkers named", tally.named[1]), Measure.of("with steel", tally.floored[1]), Measure.of("labs named", tally.named[2]), Measure.of("with plaster", tally.floored[2]));
}

enum string WATCHTOWER_AREA = "worlds:watchtower-area";
enum string CROWN_AREA = "worlds:crown-area";
enum string PALACE_AREA = "worlds:palace-area";
enum size_t HOMESTEAD_GROUNDS = 1500;
enum float STANDING_IN = 2.5f;
enum int ROOM_CELL_Z = 2;

struct Homesteads {
    uint towers;
    uint walledTowers;
    uint crowns;
    uint walledCrowns;
    uint palaces;
    uint roofedPalaces;
    uint leafy;
    Leaf leaf;
    bool leafyTower;
}

enum string LEAVES_SUFFIX = "-leaves";
enum Span WATCHTOWER_CELLS = Span(0, 5);
enum Span CROWN_CELLS = Span(5, 11);
enum Span PALACE_CELLS = Span(0, 11);
enum int LEAF_TOP = 16;

bool isLeaves(const(char)[] name) {
    return name.length > LEAVES_SUFFIX.length && name[$ - LEAVES_SUFFIX.length .. $] == LEAVES_SUFFIX;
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
                    const(char)[] name = walk.nameOf(world, generatedCell(world, column, x, y, z));
                    if (isLeaves(name)) {
                        found = Maybe!Leaf.of(Leaf(name, Vec3!int(x, y, z)));
                    }
                }
            }
        }
    }
    return found;
}

Span groundedOn(bool tower, bool crown) {
    if (tower) {
        return WATCHTOWER_CELLS;
    } else if (crown) {
        return CROWN_CELLS;
    } else {
        return PALACE_CELLS;
    }
}

Maybe!SiteFrame quarterNamed(ref Script world, float at, string area) {
    Graph* graph = &world.game.world.graph;
    Array!uint grounds = walk.groundsAround(world, HOMESTEAD_GROUNDS);
    Maybe!SiteFrame found;
    size_t index = 0;
    while (index < grounds.length && !found.exists) {
        SiteFrame corner = faceSite(grounds.ptr[index], Face.first);
        uint turn = 0;
        while (turn < FACE_CORNERS && !found.exists) {
            SiteFrame column = upright(*graph, corner);
            if (isNamedAt(world, column, at, at, area)) {
                found = Maybe!SiteFrame.of(column);
            }
            corner = graph.view.turnSite(forwarded(corner, 1), Turn.right);
            turn += 1;
        }
        index += 1;
    }
    grounds.release();
    return found;
}

Maybe!Material generatedCell(ref Script world, SiteFrame column, int x, int y, int z) {
    Position at = walk.cellPosition(world, column, x, y, z);
    world.game.generateWithin(at, Length(0));
    return walk.generatedAt(world, at);
}

bool isOpenCell(ref Script world, SiteFrame column, int x, int y, int z) {
    Maybe!Material held = generatedCell(world, column, x, y, z);
    return held.exists && held.value == Material.none;
}

bool isSolidCell(ref Script world, SiteFrame column, int x, int y, int z) {
    Maybe!Material held = generatedCell(world, column, x, y, z);
    return held.exists && held.value != Material.none;
}

bool isNamedAt(ref Script world, SiteFrame column, float x, float y, string area) {
    Position at = walk.columnPosition(world, column, x, y, STANDING_IN);
    world.game.world.graph.ensureGravityAt(at);
    return areaPathAt(world.game, at).leaf() == Maybe!AreaId.of(areaOf(world.game,area).value);
}

void homesteads(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    Array!uint grounds = walk.groundsAround(world, HOMESTEAD_GROUNDS);
    Homesteads seen;
    foreach (ground; grounds.slice()) {
        SiteFrame corner = faceSite(ground, Face.first);
        foreach (index; 0 .. FACE_CORNERS) {
            SiteFrame column = upright(*graph, corner);
            bool tower = isNamedAt(world, column, 0.5f, 0.5f, WATCHTOWER_AREA);
            bool crown = isNamedAt(world, column, 8.5f, 8.5f, CROWN_AREA);
            bool palace = isNamedAt(world, column, 5.5f, 5.5f, PALACE_AREA);
            if (tower || crown || palace) {
                Maybe!Leaf leaf = leafIn(world, column, groundedOn(tower, crown));
                if (leaf.exists) {
                    seen.leafy += 1;
                    seen.leaf = leaf.value;
                    seen.leafyTower = tower;
                }
            }
            if (tower) {
                seen.towers += 1;
                if (isOpenCell(world, column, 0, 0, ROOM_CELL_Z) && isSolidCell(world, column, -5, -5, 1)) {
                    seen.walledTowers += 1;
                }
            }
            if (crown) {
                seen.crowns += 1;
                if (isOpenCell(world, column, 8, 8, ROOM_CELL_Z) && isSolidCell(world, column, 5, 10, ROOM_CELL_Z)) {
                    seen.walledCrowns += 1;
                }
            }
            if (palace) {
                seen.palaces += 1;
                if (isOpenCell(world, column, 5, 5, ROOM_CELL_Z) && isSolidCell(world, column, 5, 5, PALACE_CEILING_Z)) {
                    seen.roofedPalaces += 1;
                }
            }
            corner = graph.view.turnSite(forwarded(corner, 1), Turn.right);
        }
    }
    grounds.release();
    world.claim(Topic.navigation, "Watchtowers, crowns and palaces on Worlds' ground are places on it: over the quarters of the faces near the start, where the area names a watchtower the body stands in a walled room of it, where it names a crown in a walled tower of the crown, and where it names a palace in a hall under its ceiling.", seen.towers > 0 && seen.walledTowers == seen.towers && seen.walledCrowns == seen.crowns && seen.roofedPalaces == seen.palaces, Measure.of("quarters in a watchtower", seen.towers), Measure.of("walled", seen.walledTowers), Measure.of("in a crown", seen.crowns), Measure.of("walled", seen.walledCrowns), Measure.of("in a palace", seen.palaces), Measure.of("under its ceiling", seen.roofedPalaces));
    world.claim(Topic.structures, "No tree grows through a house on Worlds' ground: over the quarters of the faces near the start that a watchtower, a crown or a palace stands on, no cell the building covers, from the ground to sixteen cells up, holds leaves.", seen.leafy == 0, Measure.of("quarters built on", seen.towers + seen.crowns + seen.palaces), Measure.of("with leaves", seen.leafy), Measure.of("the last in a watchtower", seen.leafyTower), Measure.of("its leaves", seen.leaf.name), Measure.of("at x", seen.leaf.cell.x), Measure.of("y", seen.leaf.cell.y), Measure.of("z", seen.leaf.cell.z));
}

enum int PALACE_CEILING_Z = 10;

enum string ESCHER_AREA = "escher:escher-area";
enum string ESCHER_ROOM_AREA = "escher:room-area";

void staircase(string scene, string area)(ref Script world) {
    world.structure(scene);
    world.enterRoute(2);
    world.wait(SETTLED_SECONDS);
    char[LINE_CAPACITY] buffer;
    world.claim(Topic.navigation, "On an Escher staircase the area names the staircase as a place of the Escher world: standing at its route's second stop, the area ends in the staircase's own name.", world.game.areas.current.leaf() == Maybe!AreaId.of(areaOf(world.game,area).value), Measure.of("scene", scene), Measure.of("area", shown(world.game,world.game.areas.current, buffer[])));
}

void escherRoom(ref Script world) {
    import client.sights : sightAt, sightCount;
    import plugins.game.finding : startAtSight;
    world.defaultWorld();
    walk.spawn(world);
    uint index = 0;
    while (index < sightCount(world.game.world.graph) && sightAt(world.game.world.graph, index).title != escher.ESCHER_SIGHT) {
        index += 1;
    }
    world.check(index < sightCount(world.game.world.graph), "Worlds declares no place called %s", escher.ESCHER_SIGHT.ptr);
    if (!world.isFailed) {
        startAtSight(world.game, index);
        world.wait(walk.LANDING_SECONDS);
        char[LINE_CAPACITY] buffer;
        world.claim(Topic.navigation, "Arriving in the Escher world under the backrooms, the body stands in its first room, and the area says so: Escher world, room.", world.game.areas.current == pathOf(world.game,ESCHER_AREA, ESCHER_ROOM_AREA), Measure.of("area", shown(world.game,world.game.areas.current, buffer[])));
    }
}

enum string TEMPLE_AREA = "worlds:temple-area";
enum double TEMPLE_BESIDE = 4;
enum string BOTTOM_ROCK_AREA = "worlds:bottom-rock-area";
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
        bool inTemple = current.leaf() == Maybe!AreaId.of(areaOf(world.game,TEMPLE_AREA).value);
        bool toasted = watched.toasts.length > 0 && watched.toasts.ptr[watched.toasts.length - 1].path == current;
        char[LINE_CAPACITY] buffer;
        world.claim(Topic.navigation, "Inside a temple on the bottom rock the area is the bottom rock and then temple: the place is a temple because the body stands within the temple's plan, and a toast shows it.", inTemple && toasted, Measure.of("area", shown(world.game,current, buffer[])), Measure.of("toasts", watched.toasts.length));
        watched.release();
        Position beside = temples.positionOf(*graph, found.value, Vec(layout.baseX + TEMPLE_BESIDE, 0, temples.STOP_HEIGHT));
        world.game.generateWithin(beside, world.game.blockLength());
        AreaPath outside = areaPathAt(world.game, beside);
        char[LINE_CAPACITY] outsideShown;
        world.claim(Topic.navigation, "Beside a temple, a few blocks past the foot of its steps, the body is on the bottom rock but not in the temple.", outside.leaf() == Maybe!AreaId.of(areaOf(world.game,BOTTOM_ROCK_AREA).value), Measure.of("area beside", shown(world.game,outside, outsideShown[])));
    }
}

bool isSameFound(const(Discovery)[] a, const(Discovery)[] b) {
    size_t index = 0;
    while (index < a.length && index < b.length && a[index].area == b[index].area && a[index].from == b[index].from && a[index].at == b[index].at && a[index].within == b[index].within) {
        index += 1;
    }
    return a.length == b.length && index == a.length;
}

bool loadsBack(ref Script world, ref Writer writer) {
    SaveData data;
    const(char)* problem = readGame(writer.bytes.slice(), world.game, data);
    world.check(problem is null, "the save does not read back: it %s", problem);
    if (!world.isFailed) {
        Worldgen same = world.game.world.graph.worldgen;
        world.game.rebuildWorld(same);
        world.game.startOver();
        applyEdits(world.game, data);
        world.check(!placeStructure(world.game).isPresent, "the world did not start again to load the save into");
        applyState(world.game, data);
    }
    data.release();
    return !world.isFailed;
}

void saved(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.wait(SETTLED_SECONDS);
    Maybe!Position window = walk.ensureUnderGround(world, walk.Beneath.open);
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
        Writer older;
        withoutSection(AREAS, world.game, older);
        if (loadsBack(world, older)) {
            world.claim(Topic.saves, "A save written without the places found, as a build before them wrote it, loads with no places found.", world.game.areas.found.length == 0, Measure.of("places found after loading", world.game.areas.found.length));
        }
        older.bytes.release();
        before.release();
    }
}

void lookedAtMap(ref Game game) {
    game.openScreen(Screen.map);
    game.closeScreen();
}

void graphView(ref Script view) {
    view.defaultWorld();
    Maybe!CopyWell well = ensureCopyWell(view);
    Maybe!int depth;
    if (!view.isFailed) {
        depth = copyRoomUnder(view, well.value.up);
        view.check(depth.exists, "no collating desk stands under the library's well");
    }
    if (!view.isFailed) {
        Array!Position stops;
        stopsDownWell(view, well.value, depth.value, stops);
        view.mode(MovementMode.walk);
        view.game.placeAt(stops.ptr[0], view.game.bodyExtent() + view.game.character.skin);
        view.wait(SETTLED_SECONDS);
        view.game.toggleMark();
        lookedAtMap(view.game);
        climb.followStops(view, stops.slice()[1 .. $]);
        view.wait(SETTLED_SECONDS);
        view.game.openScreen(Screen.map);
        stops.release();
    }
}

enum string VIEW_MARK_NAME = "foot of the well";

void markView(ref Script view) {
    graphView(view);
    if (!view.isFailed) {
        foreach (character; VIEW_MARK_NAME) {
            view.game.marks.ptr[0].name.append(character);
        }
        view.game.areas.chosen = Maybe!Place.of(markPlace(0));
        toggleLead(view.game, 0);
    }
}

void longGraphView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    longHistory(view.game);
    lookedAtMap(view.game);
    journey(view.game);
    view.game.openScreen(Screen.map);
}

void journey(ref Game game) {
    enterArea(game, pathOf(game, WILD_AREA));
    enterArea(game, pathOf(game, WILD_AREA, CAVES_AREA));
    enterArea(game, pathOf(game, WILD_AREA));
    enterArea(game, pathOf(game, LIBRARY_AREA));
    enterArea(game, pathOf(game, LIBRARY_AREA, STACKS_AREA));
    enterArea(game, pathOf(game, LIBRARY_AREA, STACKS_AREA, COPY_ROOM_AREA));
}

enum string LONG_MARK_NAME = "the stair down past the last shelves of the stacks";
enum size_t LONG_STRIDE = 5;

void longHistory(ref Game game) {
    const(AreaKind)[] kinds = game.tables.areaKinds.slice();
    foreach (index; 0 .. kinds.length) {
        enterArea(game, kinds.chainOf(AreaId(cast(ushort) index)));
    }
    foreach (index; 0 .. kinds.length) {
        enterArea(game, kinds.chainOf(AreaId(cast(ushort)(index * LONG_STRIDE % kinds.length))));
    }
    while (game.marks.length < MOST_MARKS) {
        game.keepMark(game.characterState.position, Maybe!AreaId.of(AreaId(cast(ushort)(game.marks.length % kinds.length))));
    }
    foreach (character; LONG_MARK_NAME) {
        game.marks.ptr[0].name.append(character);
    }
}

Place placeNamed(ref const Game game, string name) {
    return Place(areaOf(game, name).value.id, PlaceKind.area);
}

void openPlaces(ref Game game) {
    game.openScreen(Screen.map);
}

Maybe!Box spotOf(ref const Hud hud, Place place) {
    Maybe!Box found;
    foreach (ref spot; hud.hotspots.slice()) {
        if (spot.action.act is &choosePlace && spot.action.index == placeCode(place) && !found.exists) {
            found = Maybe!Box.of(spot.box);
        }
    }
    return found;
}

Maybe!AreaId unfoundRoot(ref const Game game) {
    const(AreaKind)[] kinds = game.tables.areaKinds.slice();
    size_t index = 0;
    while (index < kinds.length && (kinds[index].within.exists || kinds[index].under.length > 0 || isFound(game, AreaId(cast(ushort) index)))) {
        index += 1;
    }
    if (index < kinds.length) {
        return Maybe!AreaId.of(AreaId(cast(ushort) index));
    } else {
        return Maybe!AreaId.init;
    }
}

immutable uint[2][2] GRAPH_SIZES = [[1280, 720], [640, 360]];

bool isNextTo(GridCell one, GridCell other) {
    int across = one.column - other.column;
    int down = one.line - other.line;
    return (across != 0 || down != 0) && across * across <= 1 && down * down <= 1;
}

Array!Box cardBoxes(ref Script world, ref Hud hud) {
    MapGraph graph = graphOf(world.game);
    Measures kept = hud.zoomTo(hud.panning.zoom.value);
    Picture picture = pictureOf(hud, world.game, graph, hud.panning.box, hud.panning.by);
    hud.restore(kept);
    Array!Box boxes;
    foreach (ref shape; picture.cards.slice()) {
        boxes.append(shape.box);
    }
    picture.release();
    graph.release();
    return boxes;
}

void layout(ref Script world) {
    world.defaultWorld();
    Controls controls = Controls.make(world.game.linkage.extras);
    Hud hud;
    enterArea(world.game, pathOf(world.game,LIBRARY_AREA));
    enterArea(world.game, pathOf(world.game,LIBRARY_AREA, STACKS_AREA));
    enterArea(world.game, pathOf(world.game,LIBRARY_AREA, STACKS_AREA, COPY_ROOM_AREA));
    enterArea(world.game, pathOf(world.game,LIBRARY_AREA, STACKS_AREA));
    enterArea(world.game, pathOf(world.game,LIBRARY_AREA));
    openPlaces(world.game);
    hud.build(world.game, controls, GRAPH_SIZES[0][0], GRAPH_SIZES[0][1]);
    Array!Box lone = cardBoxes(world, hud);
    Box pane = hud.panning.box;
    MapGraph found = graphOf(world.game);
    float wanted = cardWidth(hud, world.game, found);
    found.release();
    float drawn = 0;
    if (lone.length > 0) {
        drawn = lone.ptr[0].w;
    }
    bool wide = lone.length == 1 && hud.panning.zoom.value == 1 && drawn == wanted && drawn <= pane.w;
    bool shown = spotOf(hud, placeNamed(world.game,STACKS_AREA)).exists && spotOf(hud, placeNamed(world.game,COPY_ROOM_AREA)).exists;
    world.claim(Topic.screens, "A map that fits opens at its full size: the library alone on where you have been, at 1280x720, is drawn unshrunk, as wide as its longest row, within the pane, and shows its rooms.", wide && shown, Measure.of("card width", drawn), Measure.of("its longest row", wanted), Measure.of("pane width", pane.w), Measure.of("zoom", hud.panning.zoom.value));
    lone.release();
    world.game.closeScreen();
    world.game.areas.forget();
    world.game.areas.leave();
    enterArea(world.game, pathOf(world.game,WILD_AREA));
    enterArea(world.game, pathOf(world.game,LIBRARY_AREA));
    enterArea(world.game, pathOf(world.game,LIBRARY_AREA, STACKS_AREA));
    enterArea(world.game, pathOf(world.game,LIBRARY_AREA, STACKS_AREA, COPY_ROOM_AREA));
    MapGraph before = graphOf(world.game);
    Maybe!AreaId other = unfoundRoot(world.game);
    world.check(other.exists, "every place that is not a room or a layer was found already");
    if (!world.isFailed) {
        enterArea(world.game, pathOf(world.game,WILD_AREA, CAVES_AREA));
        enterArea(world.game, pathOf(world.game,LIBRARY_AREA, STACKS_AREA, COPY_ROOM_AREA));
        AreaPath alone;
        alone.add(other.value);
        enterArea(world.game, alone);
        MapGraph after = graphOf(world.game);
        uint kept = 0;
        foreach (index, ref card; before.cards.slice()) {
            MaybeIndex!uint now = cardOf(after.cards.slice(), card.area);
            if (now.exists && after.cards.ptr[now.value].cell == card.cell) {
                kept += 1;
            }
        }
        MaybeIndex!uint caves = rowOf(after.rows.slice(), areaOf(world.game,CAVES_AREA).value);
        MaybeIndex!uint copy = rowOf(after.rows.slice(), areaOf(world.game,COPY_ROOM_AREA).value);
        MaybeIndex!uint library = cardOf(after.cards.slice(), areaOf(world.game,LIBRARY_AREA).value);
        MaybeIndex!uint added = cardOf(after.cards.slice(), other.value);
        bool rooms = caves.exists && after.rows.ptr[caves.value].card == cardOf(after.cards.slice(), areaOf(world.game,WILD_AREA).value).value && after.rows.ptr[caves.value].depth == 1 && copy.exists && after.rows.ptr[copy.value].card == library.value && after.rows.ptr[copy.value].depth == 2;
        bool beside = added.exists && isNextTo(after.cards.ptr[added.value].cell, after.cards.ptr[library.value].cell);
        world.claim(Topic.screens, "Where you have been is a graph whose cards stay put: each place that holds rooms is a card, its rooms rows inside it in the order found and indented by how deep they lie, and a place found later takes a free cell beside the card of the place it was reached from, while every card already drawn keeps its cell.", rooms && beside && kept == before.cards.length && after.cards.length == before.cards.length + 1, Measure.of("cards before", before.cards.length), Measure.of("cards after", after.cards.length), Measure.of("kept their cell", kept), Measure.of("new card beside the library", beside));
        after.release();
    }
    before.release();
    hud.release();
}

Place chosenPlace(ref Script world) {
    MapGraph graph = graphOf(world.game);
    Place chosen = graph.chosen.value;
    graph.release();
    return chosen;
}

size_t nodeCount(ref const Game game) {
    return game.areas.found.length + game.marks.length;
}

void pressKey(ref Script world, ref Controls controls, string name) {
    controls.keyDown(world.game, name, KeyStroke.first);
    controls.keyUp(world.game, name);
}

void clickAt(ref Script world, ref Hud hud, ref Controls controls, Box box) {
    hud.pointAt(box.x + box.w / 2, box.y + box.h / 2);
    clickHud(world.game, hud, controls, HudClick(Pressed.button, Click.primary));
}

immutable Action[4] CHOICE_ACTIONS = [Action.forward, Action.back, Action.left, Action.right];

struct KeyStep {
    Place place;
    uint parent;
    Action action;
}

bool isStepped(const(KeyStep)[] steps, Place place) {
    size_t index = 0;
    while (index < steps.length && steps[index].place != place) {
        index += 1;
    }
    return index < steps.length;
}

MaybeIndex!uint keySteps(ref Script world, ref Controls controls, Maybe!Place goal, ref Array!KeyStep steps) {
    Place start = chosenPlace(world);
    steps.append(KeyStep(start, 0, Action.forward));
    uint next = 0;
    while (next < steps.length && !(goal.exists && steps.ptr[next].place == goal.value)) {
        foreach (action; CHOICE_ACTIONS) {
            world.game.areas.chosen = Maybe!Place.of(steps.ptr[next].place);
            pressKey(world, controls, ACTIONS[action].key);
            Place reached = chosenPlace(world);
            if (!isStepped(steps.slice(), reached)) {
                steps.append(KeyStep(reached, next, action));
            }
        }
        next += 1;
    }
    world.game.areas.chosen = Maybe!Place.of(start);
    if (next < steps.length) {
        return MaybeIndex!uint.of(next);
    } else {
        return MaybeIndex!uint.init;
    }
}

size_t reachedByKeys(ref Script world, ref Controls controls) {
    Array!KeyStep steps;
    keySteps(world, controls, Maybe!Place.init, steps);
    size_t reached = steps.length;
    steps.release();
    return reached;
}

uint keysTo(ref Script world, ref Controls controls, Place goal) {
    Array!KeyStep steps;
    MaybeIndex!uint found = keySteps(world, controls, Maybe!Place.of(goal), steps);
    Array!Action presses;
    if (found.exists) {
        uint at = found.value;
        while (at != 0) {
            presses.append(steps.ptr[at].action);
            at = steps.ptr[at].parent;
        }
    }
    size_t index = presses.length;
    while (index > 0) {
        index -= 1;
        pressKey(world, controls, ACTIONS[presses.ptr[index]].key);
    }
    uint pressed = cast(uint) presses.length;
    steps.release();
    presses.release();
    return pressed;
}

bool isThrough(Box box, ScreenPoint from, ScreenPoint to) {
    return higherOf(from.x, to.x) > box.x && lowerOf(from.x, to.x) < box.x + box.w && higherOf(from.y, to.y) > box.y && lowerOf(from.y, to.y) < box.y + box.h;
}

bool isOnSide(ref const Picture picture, uint line, ScreenPoint point) {
    Box card = picture.cards.ptr[picture.lines.ptr[line].card].box;
    float top = picture.lines.ptr[line].top;
    return (point.x == card.x || point.x == card.x + card.w) && point.y >= top && point.y <= top + picture.sizes.rowH;
}

bool isAtRow(ref const Picture picture, uint line, ScreenPoint point) {
    Box card = picture.cards.ptr[picture.lines.ptr[line].card].box;
    float top = picture.lines.ptr[line].top;
    return point.x > card.x && point.x < card.x + card.w && point.y >= top && point.y <= top + picture.sizes.rowH;
}

bool isEnded(ref const Picture picture, ref const Path path, uint near, uint far) {
    final switch (path.route) {
        case Route.between:
            return isOnSide(picture, near, path.points[0]) && isOnSide(picture, far, path.points[path.count - 1]);
        case Route.inside:
            ScreenPoint first = path.points[0];
            ScreenPoint last = path.points[path.count - 1];
            return (isAtRow(picture, near, first) && isAtRow(picture, far, last)) || (isAtRow(picture, far, first) && isAtRow(picture, near, last));
    }
}

struct Drawn {
    uint links;
    uint inside;
    uint ways;
    uint through;
    uint ended;
}

Drawn drawnOf(ref Script world, ref Hud hud) {
    MapGraph graph = graphOf(world.game);
    Measures kept = hud.zoomTo(hud.panning.zoom.value);
    Picture picture = pictureOf(hud, world.game, graph, hud.panning.box, hud.panning.by);
    Array!Path paths;
    pathsOf(hud, world.game, graph, picture, paths);
    hud.restore(kept);
    Drawn drawn;
    foreach (ref path; paths.slice()) {
        drawn.links += 1;
        if (path.route == Route.inside) {
            drawn.inside += 1;
        }
        if (path.look == Look.way) {
            drawn.ways += 1;
        }
        foreach (k; 1 .. path.count) {
            foreach (index, ref shape; picture.cards.slice()) {
                Box inside = Box(shape.box.x + 1, shape.box.y + 1, shape.box.w - 2, shape.box.h - 2);
                if (!(path.route == Route.inside && path.card == index) && isThrough(inside, path.points[k - 1], path.points[k])) {
                    drawn.through += 1;
                }
            }
        }
        const(Crossing)* crossing = &world.game.areas.crossings.ptr[path.crossing];
        uint near = picture.standIn.ptr[rowOf(graph.rows.slice(), crossing.near).value];
        uint far = picture.standIn.ptr[rowOf(graph.rows.slice(), crossing.far).value];
        if (isEnded(picture, path, near, far)) {
            drawn.ended += 1;
        }
    }
    paths.release();
    picture.release();
    graph.release();
    return drawn;
}

enum float DRAGGED_ACROSS = 30;
enum float DRAGGED_DOWN = 20;
enum float ZOOM_SLACK = 2;

void view(ref Script world) {
    world.defaultWorld();
    journey(world.game);
    world.game.keepMark(world.game.characterState.position, Maybe!AreaId.of(areaOf(world.game,COPY_ROOM_AREA).value));
    Controls controls = Controls.make(world.game.linkage.extras);
    Hud hud;
    bool waiting = hasUnseen(world.game);
    pressKey(world, controls, ACTIONS[Action.mark].key);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    bool opened = world.game.screen == Screen.map && !hasUnseen(world.game) && chosenPlace(world) == placeNamed(world.game,COPY_ROOM_AREA) && spotOf(hud, placeNamed(world.game,COPY_ROOM_AREA)).exists;
    world.claim(Topic.screens, "The map key opens the map on where you have been and clears the note of something new on the HUD; the place the body is in is the one chosen.", waiting && opened);
    MapGraph graph = graphOf(world.game);
    Drawn drawn = drawnOf(world, hud);
    MaybeIndex!uint chip = chipOf(graph, 0);
    bool marked = chip.exists && rowOfChip(graph, chip.value) == rowOf(graph.rows.slice(), areaOf(world.game,COPY_ROOM_AREA).value);
    world.claim(Topic.screens, "Where you have been draws each passage walked: between two cards as a line between the rows of its two places, leaving and entering each card at its edge and running through no other card, and between rooms of one card inside that card, from row to row in their indent; the way from the copy room back to the first place found, copy room, stacks, library, wild ground, is drawn green with nothing pressed; and a mark stands on the row of the place it was made in.", drawn.links == world.game.areas.crossings.length && drawn.ended == drawn.links && drawn.through == 0 && drawn.inside == 3 && drawn.ways == 3 && graph.way.length == 4 && marked, Measure.of("passages walked", world.game.areas.crossings.length), Measure.of("lines drawn", drawn.links), Measure.of("inside one card", drawn.inside), Measure.of("ending on their rows", drawn.ended), Measure.of("segments through a card", drawn.through), Measure.of("green lines", drawn.ways), Measure.of("mark on the copy room's row", marked));
    graph.release();
    pressKey(world, controls, "Up");
    bool upOne = chosenPlace(world) == placeNamed(world.game,STACKS_AREA);
    pressKey(world, controls, ACTIONS[Action.forward].key);
    bool upTwo = chosenPlace(world) == placeNamed(world.game,LIBRARY_AREA);
    pressKey(world, controls, "Down");
    bool down = chosenPlace(world) == placeNamed(world.game,STACKS_AREA);
    pressKey(world, controls, ACTIONS[Action.back].key);
    pressKey(world, controls, "Right");
    bool toMark = chosenPlace(world) == markPlace(0);
    pressKey(world, controls, "Left");
    bool back = chosenPlace(world) == placeNamed(world.game,COPY_ROOM_AREA);
    size_t reached = reachedByKeys(world, controls);
    world.claim(Topic.screens, "On where you have been the movement and look keys move the choice to the nearest thing that way: up and down go through the rows of a card, right from a row to its mark and left back; and from the place the body is in every place and mark on the map is reached by those keys.", upOne && upTwo && down && toMark && back && reached == nodeCount(world.game), Measure.of("places and marks", nodeCount(world.game)), Measure.of("reached by keys", reached));
    pressKey(world, controls, "Up");
    pressKey(world, controls, "Up");
    pressKey(world, controls, ENTER_KEY);
    Array!AreaId way;
    bool joined = wayBetween(world.game, areaOf(world.game,COPY_ROOM_AREA).value, areaOf(world.game,LIBRARY_AREA).value, way);
    way.release();
    world.claim(Topic.screens, "Enter shows the way from the place the body is in to the chosen place: chosen the library from the copy room, the way shown leads there.", world.game.areas.target == Maybe!Place.of(placeNamed(world.game,LIBRARY_AREA)) && joined);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    uint targets = 0;
    uint matched = 0;
    Box map = hud.panning.box;
    foreach (index; 0 .. hud.hotspots.length) {
        if (hud.hotspots.ptr[index].action.act is &choosePlace && map.holds(ScreenPoint(hud.hotspots.ptr[index].box.x, hud.hotspots.ptr[index].box.y))) {
            targets += 1;
            Place meant = placeOfCode(hud.hotspots.ptr[index].action.index);
            clickAt(world, hud, controls, hud.hotspots.ptr[index].box);
            if (chosenPlace(world) == meant) {
                matched += 1;
            }
        }
    }
    world.claim(Topic.screens, "Each card, row and mark of where you have been is a click target where it is drawn: a click in the middle of each chooses its own place or mark.", targets == nodeCount(world.game) && matched == targets, Measure.of("places and marks", nodeCount(world.game)), Measure.of("click targets", targets), Measure.of("chose their own", matched));
    world.game.areas.chosen = Maybe!Place.of(placeNamed(world.game,WILD_AREA));
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Box title = spotOf(hud, placeNamed(world.game,LIBRARY_AREA)).value;
    Box area = hud.panning.box;
    hud.pointAt(area.x + 1, area.y + 1);
    bool bare = !hud.actionAt().exists;
    clickHud(world.game, hud, controls, HudClick(Pressed.button, Click.primary));
    hud.pointAt(area.x + 1 + DRAGGED_ACROSS, area.y + 1 + DRAGGED_DOWN);
    hud.letGo();
    hud.pointAt(area.x + 1, area.y + 1);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Box dragged = spotOf(hud, placeNamed(world.game,LIBRARY_AREA)).value;
    clickHud(world.game, hud, controls, HudClick(Pressed.wheelBack, Click.primary));
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Box wheeled = spotOf(hud, placeNamed(world.game,LIBRARY_AREA)).value;
    bool moved = dragged.x == title.x + DRAGGED_ACROSS && dragged.y == title.y + DRAGGED_DOWN;
    clickHud(world.game, hud, controls, HudClick(Pressed.wheelAhead, Click.primary));
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Box returned = spotOf(hud, placeNamed(world.game,LIBRARY_AREA)).value;
    bool zoomed = wheeled.w > dragged.w && wheeled.h > dragged.h && fabs(returned.w - dragged.w) <= ZOOM_SLACK && fabs(returned.x - dragged.x) <= ZOOM_SLACK && fabs(returned.y - dragged.y) <= ZOOM_SLACK;
    world.claim(Topic.screens, "Where you have been moves under the mouse: dragged from a bare spot, every card follows the pointer, and the wheel zooms: turned back it draws the cards larger, and turned ahead again it draws them as they were.", bare && moved && zoomed, Measure.of("dragged across", dragged.x - title.x), Measure.of("dragged down", dragged.y - title.y), Measure.of("row width", dragged.w), Measure.of("zoomed in", wheeled.w), Measure.of("zoomed back", returned.w));
    pressKey(world, controls, ACTIONS[Action.mark].key);
    world.claim(Topic.screens, "The map key closes the map again, and nothing new waits unseen.", world.game.screen == Screen.none && !hasUnseen(world.game));
    hud.release();
}

bool isSpotFor(ref const Hud hud, UiKind kind) {
    size_t index = 0;
    while (index < hud.hotspots.length && hud.hotspots.ptr[index].action.kind != kind) {
        index += 1;
    }
    return index < hud.hotspots.length;
}

Maybe!Box spotFor(ref const Hud hud, UiKind kind) {
    Maybe!Box found;
    foreach (ref spot; hud.hotspots.slice()) {
        if (spot.action.kind == kind && !found.exists) {
            found = Maybe!Box.of(spot.box);
        }
    }
    return found;
}

enum string KEYED_MARK_NAME = "the oak by the start";
enum string CLICKED_MARK_NAME = "the second oak";
enum float MARKS_APART = 0.5f;

void moveApart(ref Script world) {
    world.mode(MovementMode.noclip);
    world.press(MARKS_APART / walk.NOCLIP_SPEED, Key.forward);
    world.wait(SETTLED_SECONDS);
}

bool isMarkOnRow(ref Script world, uint mark) {
    MapGraph graph = graphOf(world.game);
    MaybeIndex!uint chip = chipOf(graph, mark);
    Maybe!AreaId area = world.game.marks.ptr[mark].area;
    bool onRow = chip.exists && area.exists && area == world.game.areas.current.leaf() && rowOfChip(graph, chip.value) == rowOf(graph.rows.slice(), area.value);
    graph.release();
    return onRow;
}

void typeMarkName(ref Script world, string name) {
    foreach (character; name) {
        typeText(world.game, character);
    }
}

bool isShownNamed(ref Script world, ref Hud hud, ref Controls controls, uint mark) {
    hud.build(world.game, controls, GRAPH_SIZES[0][0], GRAPH_SIZES[0][1]);
    Maybe!Box chip = spotOf(hud, markPlace(mark));
    return chip.exists && chip.value.w > chipWidth(hud);
}

void marksByKeys(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.wait(SETTLED_SECONDS);
    Controls controls = Controls.make(world.game.linkage.extras);
    Hud hud;
    pressKey(world, controls, ACTIONS[Action.mark].key);
    bool opened = world.game.screen == Screen.map;
    pressKey(world, controls, MARK_HERE_KEY);
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    bool first = world.game.marks.length == 1 && chosenPlace(world) == markPlace(0) && isMarkOnRow(world, 0) && spotOf(hud, markPlace(0)).exists;
    pressKey(world, controls, ACTIONS[Action.mark].key);
    bool closed = world.game.screen == Screen.none;
    moveApart(world);
    pressKey(world, controls, ACTIONS[Action.mark].key);
    pressKey(world, controls, MARK_HERE_KEY);
    bool second = world.game.marks.length == 2 && chosenPlace(world) == markPlace(1) && isMarkOnRow(world, 1);
    world.claim(Topic.screens, "On the map the mark key's map is where marks are made: the mark key opens it, space marks where the body stands, and the new mark appears at once on the row of the place it was made in and is the one chosen; made again after walking on, a second mark does the same.", opened && first && closed && second, Measure.of("marks", world.game.marks.length));
    uint pressed = keysTo(world, controls, markPlace(0));
    bool chose = chosenPlace(world) == markPlace(0);
    pressKey(world, controls, ENTER_KEY);
    bool led = world.game.led == MaybeIndex!uint.of(1) && world.game.route().exists && world.game.areas.target == Maybe!Place.of(markPlace(0));
    world.claim(Topic.navigation, "Enter on a chosen mark leads to it: the compass needle points at the mark and the way to its place is the one the map shows, both from one key.", chose && led, Measure.of("keys pressed to choose it", pressed), Measure.of("chosen", chose), Measure.of("led there", led));
    pressKey(world, controls, RENAME_KEY);
    bool naming = world.game.naming.exists;
    typeMarkName(world, KEYED_MARK_NAME);
    pressKey(world, controls, ENTER_KEY);
    bool named = !world.game.naming.exists && world.game.marks.ptr[0].name.slice() == KEYED_MARK_NAME && world.game.screen == Screen.map;
    bool shown = isShownNamed(world, hud, controls, 0);
    world.claim(Topic.screens, "The rename key names the chosen mark: typed and kept with Enter, the map stays open and the mark's chip on its card shows the name.", naming && named && shown, Measure.of("name", world.game.marks.ptr[0].name.slice()), Measure.of("chip shows the name", shown));
    keysTo(world, controls, markPlace(1));
    pressKey(world, controls, REMOVE_KEY);
    bool removed = world.game.marks.length == 1 && world.game.marks.ptr[0].name.slice() == KEYED_MARK_NAME && world.game.led == MaybeIndex!uint.of(1);
    world.claim(Topic.screens, "The remove key takes the chosen mark away: after one press the chosen one is gone and the other keeps its name and lead.", removed, Measure.of("marks after the press", world.game.marks.length));
    pressKey(world, controls, ACTIONS[Action.mark].key);
    world.check(world.game.screen == Screen.none, "the mark key did not close the map");
    hud.release();
}

enum string TYPED_MARK_NAME = "oak";

void typeKey(ref Script world, ref Controls controls, const(char)[] name, Maybe!char typed) {
    controls.keyPressed(world.game, name, KeyStroke.first, typed);
    controls.keyUp(world.game, name);
}

void renameTyped(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.wait(SETTLED_SECONDS);
    Controls controls = Controls.make(world.game.linkage.extras);
    typeKey(world, controls, ACTIONS[Action.mark].key, Maybe!char.of('m'));
    typeKey(world, controls, MARK_HERE_KEY, Maybe!char.of(' '));
    typeKey(world, controls, RENAME_KEY, Maybe!char.of('n'));
    bool opened = world.game.naming.exists;
    size_t typedFirst = 0;
    if (opened) {
        typedFirst = world.game.naming.value.text.length;
    }
    foreach (character; TYPED_MARK_NAME) {
        char[1] key = [character];
        typeKey(world, controls, key[], Maybe!char.of(character));
    }
    typeKey(world, controls, ENTER_KEY, Maybe!char.init);
    const(char)[] name = "";
    if (world.game.marks.length > 0) {
        name = world.game.marks.ptr[0].name.slice();
    }
    world.claim(Topic.screens, "A key reaches the game with the character it types, the character first: on the map the map key, space and the rename key type nothing into a name; the rename key opens the chosen mark's name empty, the letters typed after it are the name, and Enter keeps it.", opened && typedFirst == 0 && name == TYPED_MARK_NAME && world.game.screen == Screen.map, Measure.of("name kept", name), Measure.of("characters in the name as it opened", typedFirst));
}

enum float MARK_AWAY = 2;

double seenApart(Point!double eye, Point!double one, Point!double other) {
    Vec4!double toOne = one.v + eye.v * one.v.minkowski(eye.v);
    Vec4!double toOther = other.v + eye.v * other.v.minkowski(eye.v);
    return acos(clamped(toOne.minkowski(toOther) / sqrt(toOne.minkowski(toOne) * toOther.minkowski(toOther)), -1.0, 1.0));
}

Point!double drawnPoint(ref const Marker marker, float x, float y, float z) {
    return (marker.frame * Vec4!float([x, y, z, 1])).as!double().toPoint();
}

double seenSpread(ref Script world, ref const Marker marker) {
    Point!double eye = nearbyEyeOf(world.game.world).as!double();
    Point!double centre = drawnPoint(marker, (marker.low.x + marker.high.x) / 2, (marker.low.y + marker.high.y) / 2, (marker.low.z + marker.high.z) / 2);
    double widest = 0;
    foreach (x; [marker.low.x, marker.high.x]) {
        foreach (y; [marker.low.y, marker.high.y]) {
            foreach (z; [marker.low.z, marker.high.z]) {
                widest = higherOf(widest, seenApart(eye, centre, drawnPoint(marker, x, y, z)));
            }
        }
    }
    return widest;
}

Maybe!Marker lastMarker(ref Script world, ref Hud hud) {
    hud.buildMarkers(world.game);
    if (hud.markers.length > 0) {
        return Maybe!Marker.of(hud.markers.ptr[hud.markers.length - 1]);
    } else {
        return Maybe!Marker.init;
    }
}

void markGivesWay(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.live();
    world.wait(SETTLED_SECONDS);
    world.check(world.game.world.cameraNearbyIndex().exists, "the camera's node is not in the nearby set after %.1f seconds", SETTLED_SECONDS);
    if (!world.isFailed) {
        Hud hud;
        world.game.toggleMark();
        Maybe!Marker standing = lastMarker(world, hud);
        double near = PI;
        if (standing.exists) {
            near = seenSpread(world, standing.value);
        }
        world.mode(MovementMode.noclip);
        world.press(MARK_AWAY / walk.NOCLIP_SPEED, Key.forward);
        world.wait(SETTLED_SECONDS);
        Maybe!Marker away = lastMarker(world, hud);
        double far = 0;
        bool whole = false;
        if (away.exists) {
            far = seenSpread(world, away.value);
            whole = away.value.high.x == MARK_HALF && away.value.low.x == -MARK_HALF;
        }
        double most = MOST_MARKER_ANGLE.value * (1 + 1e-3);
        world.claim(Topic.screens, "A marker gives way to the eye and keeps its size from afar: standing where a mark was just made, every corner of its drawn box lies within five degrees of its centre as seen from the eye; two units away the mark is drawn whole.", standing.exists && near <= most && whole, Measure.of("mark stood on, degrees from centre to corner", near / RADIANS_PER_DEGREE), Measure.of("mark two units away, degrees", far / RADIANS_PER_DEGREE), Measure.of("drawn whole there", whole));
        hud.release();
    }
}

bool clickActing(ref Script world, ref Hud hud, ref Controls controls, Act act, uint index) {
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Maybe!Box button = temples.spotActing(hud, act, index);
    if (button.exists) {
        clickAt(world, hud, controls, button.value);
    }
    return button.exists;
}

bool clickChosen(ref Script world, ref Hud hud, ref Controls controls, Place place) {
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Maybe!Box chip = spotOf(hud, place);
    if (chip.exists) {
        clickAt(world, hud, controls, chip.value);
    }
    return chip.exists && chosenPlace(world) == place;
}

bool clickClose(ref Script world, ref Hud hud, ref Controls controls) {
    hud.build(world.game, controls, MENU_WIDTH, MENU_HEIGHT);
    Maybe!Box close = spotFor(hud, UiKind.close);
    if (close.exists) {
        clickAt(world, hud, controls, close.value);
    }
    return world.game.screen == Screen.none;
}

void marksByMouse(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    world.wait(SETTLED_SECONDS);
    Controls controls = Controls.make(world.game.linkage.extras);
    Hud hud;
    pressKey(world, controls, ACTIONS[Action.mark].key);
    bool clicked = clickActing(world, hud, controls, &markHere, 0);
    bool first = world.game.marks.length == 1 && chosenPlace(world) == markPlace(0) && isMarkOnRow(world, 0);
    bool closed = clickClose(world, hud, controls);
    moveApart(world);
    pressKey(world, controls, ACTIONS[Action.mark].key);
    clicked = clicked && clickActing(world, hud, controls, &markHere, 0);
    bool second = world.game.marks.length == 2 && chosenPlace(world) == markPlace(1) && isMarkOnRow(world, 1);
    world.claim(Topic.screens, "Marks are made by mouse on the map: a click on mark here puts a mark on the row of the place the body is in and chooses it, and the close button closes the map.", clicked && first && closed && second, Measure.of("marks", world.game.marks.length));
    bool chose = clickChosen(world, hud, controls, markPlace(0));
    bool lead = clickActing(world, hud, controls, &toggleLead, 0);
    bool led = world.game.led == MaybeIndex!uint.of(1) && world.game.areas.target == Maybe!Place.of(markPlace(0));
    bool renamed = clickActing(world, hud, controls, &renameMark, 0) && world.game.naming.exists;
    typeMarkName(world, CLICKED_MARK_NAME);
    pressKey(world, controls, ENTER_KEY);
    bool named = world.game.marks.ptr[0].name.slice() == CLICKED_MARK_NAME && isShownNamed(world, hud, controls, 0);
    world.claim(Topic.screens, "A mark is chosen, led to and renamed by mouse: a click on its chip chooses it, its lead here button leads the needle and shows the way, and its rename button takes a typed name that the chip then shows.", chose && lead && led && renamed && named, Measure.of("chosen", chose), Measure.of("led", led), Measure.of("named", named));
    bool other = clickChosen(world, hud, controls, markPlace(1));
    bool removed = clickActing(world, hud, controls, &unmark, 1) && world.game.marks.length == 1 && world.game.marks.ptr[0].name.slice() == CLICKED_MARK_NAME;
    world.claim(Topic.screens, "A mark is removed by mouse: a click on its remove button takes it away, and the other mark stays.", other && removed, Measure.of("marks", world.game.marks.length));
    world.check(clickClose(world, hud, controls), "the close button did not close the map");
    hud.release();
}

void lines(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    longHistory(world.game);
    Controls controls = Controls.make(world.game.linkage.extras);
    Hud hud;
    openPlaces(world.game);
    uint drawnLinks = 0;
    uint ended = 0;
    uint through = 0;
    uint reached = 0;
    foreach (size; GRAPH_SIZES) {
        hud.build(world.game, controls, size[0], size[1]);
        Drawn drawn = drawnOf(world, hud);
        drawnLinks += drawn.links;
        ended += drawn.ended;
        through += drawn.through;
    }
    reached = cast(uint) reachedByKeys(world, controls);
    world.claim(Topic.screens, "With a long history on the map, at 1280x720 and 640x360, every line leaves and enters its cards at the edges of its rows and none runs through a card, and every place and mark is reached by the movement keys.", ended == drawnLinks && through == 0 && drawnLinks > 0 && reached == nodeCount(world.game), Measure.of("passages", world.game.areas.crossings.length), Measure.of("lines drawn at both sizes", drawnLinks), Measure.of("ending on their rows' edges", ended), Measure.of("segments through a card", through), Measure.of("places and marks", nodeCount(world.game)), Measure.of("reached by keys", reached));
    hud.release();
}

enum string GREAT_TREE_AREA = "grounds:great-tree-area";
enum string TREE_CROWN_AREA = "grounds:tree-crown-area";
enum string DECK_AREA = "arbor:deck-area";
enum string STAIR_AREA = "arbor:stair-area";
enum uint TREE_GROUND = tagNamed("grounds:tree");
enum string BARK = "base:oak-wood";
enum int LIMB_LOWEST = 11;
enum int LIMB_HIGHEST = 72;
enum int LIMB_NEAREST = 6;
enum int LIMB_FARTHEST = 9;
enum uint LIMB_TURNS = 16;
enum float BESIDE_TRUNK = 11.5f;
enum float BESIDE_OVER = 1.5f;
enum float AWAY_FROM_TRUNK = 40;
enum float AWAY_OVER = 20;
enum double CHECK_MICROSECONDS = 15;

struct TreeColumn {
    SiteFrame base;
    int ground;
}

Maybe!TreeColumn treeNear(ref Script world, Position at) {
    Graph* graph = &world.game.world.graph;
    uint slot = graph.slotOf(at.node).value;
    Maybe!TreeColumn found;
    size_t count = graph.view.ensureHorospheresAt(slot).length;
    foreach (index; 0 .. count) {
        HorosphereRef near = graph.view.ensureHorospheresAt(slot)[index];
        if (!found.exists && graph.horospheres.tagOf(near.horosphere) == KindTag.of(TREE_GROUND) && graph.horospheres.isUpright(near.horosphere)) {
            found = Maybe!TreeColumn.of(TreeColumn(graph.view.ensureSegmentSite(near.horosphere, 0), graph.horospheres.horosphere(near.horosphere).ground));
        }
    }
    return found;
}

Maybe!Position limbBark(ref Script world, TreeColumn tree) {
    Maybe!Position found;
    int z = tree.ground + LIMB_LOWEST;
    while (!found.exists && z <= tree.ground + LIMB_HIGHEST) {
        world.game.generateWithin(walk.cellPosition(world, tree.base, 0, 0, z), Length(LIMB_FARTHEST * world.game.blockLength().value));
        uint turn = 0;
        while (!found.exists && turn < LIMB_TURNS) {
            double angle = turn * 2 * PI / LIMB_TURNS;
            int reach = LIMB_NEAREST;
            while (!found.exists && reach <= LIMB_FARTHEST) {
                Position cell = walk.cellPosition(world, tree.base, cast(int) floor(reach * cos(angle)), cast(int) floor(reach * sin(angle)), z);
                if (walk.isMaterial(world,walk.generatedAt(world, cell), BARK)) {
                    found = Maybe!Position.of(cell);
                }
                reach += 1;
            }
            turn += 1;
        }
        z += 1;
    }
    return found;
}

AreaPath pathAt(ref Script world, Position at) {
    world.game.world.graph.ensureGravityAt(at);
    return areaPathAt(world.game, at);
}

bool isInGreatTree(ref const Game game, ref const AreaPath path) {
    return path.count > 0 && path.areas[0] == areaOf(game, GREAT_TREE_AREA).value;
}

void greatTree(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    Maybe!TreeColumn tree = treeNear(world, world.game.characterState.position);
    world.check(tree.exists, "no great tree stands near Worlds' start");
    Maybe!Position limb;
    if (!world.isFailed) {
        limb = limbBark(world, tree.value);
        world.check(limb.exists, "no bark lies %d to %d cells off the great tree's axis between %d and %d cells over its ground", LIMB_NEAREST, LIMB_FARTHEST, LIMB_LOWEST, LIMB_HIGHEST);
    }
    if (!world.isFailed) {
        AreaPath spawned = pathAt(world, world.game.characterState.position);
        AreaPath inside = pathAt(world, limb.value);
        AreaPath beside = pathAt(world, walk.columnPosition(world, tree.value.base, BESIDE_TRUNK, 0.5f, tree.value.ground + BESIDE_OVER));
        AreaPath away = pathAt(world, walk.columnPosition(world, tree.value.base, AWAY_FROM_TRUNK, 0.5f, tree.value.ground + AWAY_OVER));
        char[LINE_CAPACITY] insideShown;
        char[LINE_CAPACITY] besideShown;
        char[LINE_CAPACITY] awayShown;
        char[LINE_CAPACITY] spawnShown;
        world.claim(Topic.navigation, "The great tree by Worlds' start is a place of its own: on the bark of one of its limbs the area is great tree, or great tree, crown among its crown; on the ground beside its trunk, forty cells off its axis and at the start under it, the area names no great tree.", isInGreatTree(world.game,inside) && !isInGreatTree(world.game,beside) && !isInGreatTree(world.game,away) && !isInGreatTree(world.game,spawned), Measure.of("on a limb", shown(world.game,inside, insideShown[])), Measure.of("beside the trunk", shown(world.game,beside, besideShown[])), Measure.of("forty cells off its axis", shown(world.game,away, awayShown[])), Measure.of("at the start", shown(world.game,spawned, spawnShown[])));
        Cost cost = costAt(world, limb.value);
        world.claim(Topic.navigation, "Telling that the body is in the great tree costs a few microseconds a call once the tree's plan is known: on a limb of the tree at Worlds' start, the least of five rounds of forty calls.", cost.place < CHECK_MICROSECONDS, Measure.of("microseconds a call", cost.place), Measure.of("places deep", cost.depth));
    }
}

void arborTree(ref Script world) {
    world.structure("arbor");
    size_t stops = world.game.world.graph.structures.blueprint.route.length;
    world.check(stops > 1, "the arbor has no route up its stair");
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.enterRoute(1);
        AreaPath foot = pathAt(world, world.game.characterState.position);
        uint stair = 0;
        uint deck = 0;
        uint other = 0;
        char[LINE_CAPACITY] otherShown = 0;
        size_t otherLength = 0;
        foreach (stop; 2 .. stops + 1) {
            world.enterRoute(stop);
            AreaPath here = pathAt(world, world.game.characterState.position);
            if (here == pathOf(world.game,GREAT_TREE_AREA, STAIR_AREA)) {
                stair += 1;
            } else if (here == pathOf(world.game,GREAT_TREE_AREA, DECK_AREA)) {
                deck += 1;
            } else {
                other += 1;
                if (otherLength == 0) {
                    otherLength = shown(world.game,here, otherShown[]).length;
                }
            }
        }
        char[LINE_CAPACITY] footShown;
        world.claim(Topic.navigation, "The arbor's climbed tree is a place: at every stop of its route up the stair round its trunk the area is great tree, stair, or great tree, deck where the stair comes out on a deck; at the route's first stop, on the ground beside the trunk, it names no great tree.", !isInGreatTree(world.game,foot) && stair > 0 && other == 0, Measure.of("at the foot", shown(world.game,foot, footShown[])), Measure.of("stops on the stair", stair), Measure.of("stops on a deck", deck), Measure.of("stops named otherwise", other), Measure.of("first named otherwise", otherShown[0 .. otherLength]));
    }
}

immutable string[6] BUILDING_AREAS = ["blocks:house-area", "blocks:apartments-area", "blocks:shop-area", "blocks:offices-area", "blocks:hall-area", "blocks:warehouse-area"];
enum size_t BUILDING_FACES = 60;
enum int ROOM_CELL = 2;
enum int ROOM_FLOOR_Z = 2;
immutable int[2] CEILINGS_Z = [5, 6];
enum int SKY_Z = 24;
enum int STREET_CELL = 11;
enum float CELL_MIDDLE = 0.5f;

struct BuildingTally {
    uint rooms;
    uint named;
    uint open;
    uint plain;
    Maybe!Position first;
    AreaPath otherwise;
    uint otherwiseAt;
}

bool isBuildingPath(ref const Game game, ref const AreaPath path) {
    bool use = false;
    if (path.count == 2 && path.areas[0] == areaOf(game, CITY_AREA).value) {
        foreach (name; BUILDING_AREAS) {
            if (path.areas[1] == areaOf(game, name).value) {
                use = true;
            }
        }
    }
    return use;
}

bool isRoomAt(ref Script world, SiteFrame column, int cell) {
    bool covered = false;
    foreach (z; CEILINGS_Z) {
        covered = covered || isSolidCell(world, column, cell, cell, z);
    }
    return covered && isOpenCell(world, column, cell, cell, ROOM_FLOOR_Z);
}

bool isUnderSky(ref Script world, SiteFrame column, int cell) {
    int z = ROOM_FLOOR_Z;
    while (z < SKY_Z && isOpenCell(world, column, cell, cell, z)) {
        z += 1;
    }
    return z == SKY_Z;
}

void tallyBuildingAt(ref Script world, ref BuildingTally tally, SiteFrame column, int cell) {
    world.game.generateWithin(walk.cellPosition(world, column, cell, cell, ROOM_FLOOR_Z), Length(SKY_Z * world.game.blockLength().value));
    Position standing = walk.columnPosition(world, column, cell + CELL_MIDDLE, cell + CELL_MIDDLE, ROOM_FLOOR_Z + CELL_MIDDLE);
    if (isRoomAt(world, column, cell)) {
        tally.rooms += 1;
        AreaPath here = pathAt(world, standing);
        if (isBuildingPath(world.game,here)) {
            tally.named += 1;
        } else if (tally.otherwiseAt == 0) {
            tally.otherwise = here;
            tally.otherwiseAt = tally.rooms;
        }
        if (!tally.first.exists) {
            tally.first = Maybe!Position.of(standing);
        }
    } else if (isUnderSky(world, column, cell)) {
        tally.open += 1;
        if (pathAt(world, standing) == pathOf(world.game,CITY_AREA)) {
            tally.plain += 1;
        }
    }
}

size_t memoBytesKept(ref const Game game) {
    size_t kept = 0;
    foreach (ref memo; game.areas.rooms.memos.items.slice()) {
        foreach (held; cast(const(ubyte)[]) memo.bytes[0 .. memo.size]) {
            if (held != 0) {
                kept += 1;
            }
        }
    }
    return kept;
}

void roomsForgotten(ref Script world) {
    world.structure("city");
    SiteFrame column = upright(world.game.world.graph, walk.ensureStart(world));
    pathAt(world, walk.columnPosition(world, column, ROOM_CELL + CELL_MIDDLE, ROOM_CELL + CELL_MIDDLE, ROOM_FLOOR_Z + CELL_MIDDLE));
    size_t asked = memoBytesKept(world.game);
    Worldgen same = world.game.world.graph.worldgen;
    world.game.rebuildWorld(same);
    size_t left = memoBytesKept(world.game);
    world.check(asked > 0, "asking for a room of the city kept nothing for the next call");
    world.check(left == 0, "%zu bytes that the room rules kept from the last world were still there in the next", left);
}

void cityBuildings(ref Script world) {
    world.structure("city");
    Graph* graph = &world.game.world.graph;
    Array!uint grounds = walk.groundsAround(world, BUILDING_FACES);
    BuildingTally tally;
    foreach (ground; grounds.slice()) {
        SiteFrame corner = faceSite(ground, Face.first);
        foreach (index; 0 .. FACE_CORNERS) {
            SiteFrame column = upright(*graph, corner);
            tallyBuildingAt(world, tally, column, ROOM_CELL);
            tallyBuildingAt(world, tally, column, STREET_CELL);
            corner = graph.view.turnSite(forwarded(corner, 1), Turn.right);
        }
    }
    grounds.release();
    char[LINE_CAPACITY] otherwise;
    world.claim(Topic.navigation, "The city's buildings are places in the city named by their use: over the quarters of the faces nearest the city's start, wherever the body stands in a room on a building's ground story, under the floor of the story above, the area is city, then house, apartments, shop, offices, hall or warehouse; wherever it stands with open sky over it the area is the city alone.", tally.rooms > 0 && tally.named == tally.rooms && tally.open > 0 && tally.plain == tally.open, Measure.of("standing in a room", tally.rooms), Measure.of("named by a building's use", tally.named), Measure.of("first room named otherwise", tally.otherwiseAt), Measure.of("as", shown(world.game, tally.otherwise, otherwise[])), Measure.of("standing under open sky", tally.open), Measure.of("named the city alone", tally.plain));
    if (tally.first.exists) {
        Cost cost = costAt(world, tally.first.value);
        world.claim(Topic.navigation, "Telling which building the body is in costs a few microseconds a call once the plan of the lots around it is known: in the first building room found by the city's start, the least of five rounds of forty calls.", cost.place < CHECK_MICROSECONDS, Measure.of("microseconds a call", cost.place), Measure.of("places deep", cost.depth));
    }
}
