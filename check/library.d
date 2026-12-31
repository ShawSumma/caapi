module check.library;

import core.stdc.math : floor;
import check.claims : Measure, Place, Topic, claim, link;
import climb = check.climb;
import check.gene : GROUND_BRED, ruleDoing;
import grounds = check.grounds;
import check.quarters : NEAR_FACES, Quarter, ensureQuarter;
import check.recipes : MINING_SLACK_SECONDS, insightReading;
import check.script : Script, degrees;
import check.stairs : walkTrip;
import walk = check.walk : apartOn;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : RADIANS_PER_DEGREE;
import base.units : Length;
import client.hosting : ensureRisingTag;
import client.sights : Corners;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.material : Material;
import common.position : Position;
import common.worldgen.climatehere : ensureHorosphereHeight, ensureUndersideAt;
import common.worldgen.horospheres : edgeOf;
import common.worldgen.lineage : Lineage;
import common.worldgen.site : Turn;
import common.worldgen.structure : SiteFrame, edgeCells, forwarded, moveToLevel, siteOf, turnSite;
import common.worldgen.world : World;
import plugins.babel.plugin : babelScene;
import plugins.clones.clones : COLLATING_DRAFTS, Tape, copySpool, toggleRecording;
import plugins.controls.keys : Key;
import plugins.crafting.crafting : stationOf;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, SLOT_COUNT, Stack;
import plugins.crafting.items : itemOf;
import plugins.library.flights : FlightStop, LIBRARY_STORY, eachFlightStop;
import plugins.library.plugin : LibraryBlocks, addLibraryScenes, libraryWorld;
import plugins.library.tags : LIBRARY, STACKS;
import plugins.mining.around : BlockSpot, spotAt;
import plugins.pharmacology.compounds : pressLiving;
import plugins.pharmacology.doses : dropsFor;
import plugins.pharmacology.panels : buildBench, buildCatalog;
import plugins.pharmacology.state : compounds;
import plugins.pharmacology.synthesis : Reaction;
import plugins.screens.screens : isAddedShown;
import plugins.screens.ui : Screen;
import plugins.session.game : AimKind;
import plugins.turtle.turtle : floorDiv;

enum LibraryScene : uint {
    risen,
    stacked,
    copyRoom,
}

void enterLibrary(ref Script world) {
    world.scene(libraryWorld(&world.content.places.library));
}

void enterLibraryScene(ref Script world, LibraryScene which) {
    Array!World scenes;
    scenes.addLibraryScenes(&world.content.places.library);
    World chosen = scenes.ptr[which];
    scenes.release();
    world.scene(chosen);
}

ref const(LibraryBlocks) laidIn(ref const Script world) {
    return world.content.laid.library;
}

void libraryTrip(LibraryScene which)(ref Script world) {
    enterLibraryScene(world, which);
    walkTrip!(Place.flatGround)(world, world.base.concrete);
}

enum float CATALOG_LIFT = 0.06f;
enum int FINDER_CELL = 8;
enum int FINDER_Z = -11;

Maybe!int finderFloor(ref Script world, SiteFrame column) {
    if (isHeldAt(world, column, FINDER_CELL, FINDER_CELL, FINDER_Z, world.content.laid.labs.bookFinder)) {
        return Maybe!int.of(FINDER_Z);
    } else {
        return Maybe!int.init;
    }
}

Maybe!Position ensureBookFinder(ref Script world) {
    Maybe!Quarter atrium = ensureQuarter!finderFloor(world);
    world.check(atrium.exists, "no book finder stands in the %zu faces nearest the library's start", NEAR_FACES);
    if (atrium.exists) {
        return Maybe!Position.of(walk.cellPosition(world, atrium.value.column, FINDER_CELL, FINDER_CELL, FINDER_Z));
    } else {
        return Maybe!Position.init;
    }
}

void structureLibraryCatalog(ref Script world) {
    enterLibrary(world);
    walk.spawn(world);
    Maybe!Position found = ensureBookFinder(world);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(CATALOG_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.interact();
        world.step();
        world.claim(Topic.structures, "The library's atria hold a book finder: the nearest one opens where it stands.", isAddedShown(world.game, &buildCatalog), Measure.of("faces searched", NEAR_FACES));
    }
}

enum uint PAMPHLET_RINGS = 12;

enum Rumored : ubyte {
    library,
    babel,
}

void enterRumored(ref Script world, Rumored place) {
    final switch (place) {
        case Rumored.library:
            enterLibrary(world);
            break;
        case Rumored.babel:
            world.scene(babelScene(&world.content.places.babel));
            break;
    }
}

uint noticedCount(ref Script world) {
    uint count = 0;
    foreach (index; 0 .. world.game.crafting.insights.length) {
        if (world.game.noticed.has(cast(uint) index)) {
            count += 1;
        }
    }
    return count;
}

void rumorIn(Rumored place, string law)(ref Script world) {
    enterRumored(world, place);
    walk.spawn(world);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, world.blocks.pamphlet, PAMPHLET_RINGS);
    world.check(found.exists, "no pamphlet lies within %u hops of the start", PAMPHLET_RINGS);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(CATALOG_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        uint before = noticedCount(world);
        world.interact();
        world.step();
        uint once = noticedCount(world);
        world.interact();
        world.step();
        uint twice = noticedCount(world);
        world.claim(Topic.learning, law, once == before + 1 && twice == once && world.game.screen == Screen.none && world.game.aim.kind == AimKind.readable, Measure.of("hops searched", PAMPHLET_RINGS), Measure.of("noticed before", before), Measure.of("after one reading", once), Measure.of("after two", twice));
    }
}

immutable float[6] ENDLESS_SPOTS = [2.1f, 5.3f, 9.7f, 14.2f, 20.4f, 40.0f];
enum float LIBRARY_LEAST_DESCENT = 20.0f;
enum double MOST_FLOOR_TILT = 3;
enum double LIBRARY_LOAD_SECONDS = 3;
enum float LIBRARY_FLIGHT_DEPTH = 30.0f;
enum float LIBRARY_FLIGHT_LEG = 0.5f;
enum float LIBRARY_MOST_FALL = 0.5f;
enum double LIBRARY_FREE_SECONDS = 0.1;
enum float LIBRARY_NUDGE = 0.03f;
enum uint LIBRARY_MOST_NUDGES = 10;

void walkDownShaft(ref Script world) {
    world.check(world.isOnGround(), "standing at the top of the shaft's stair");
    float start = world.altitude().value;
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    double tilt = world.floorTilt().value / RADIANS_PER_DEGREE;
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints", reached);
    world.check(world.isOnGround(), "standing in the shaft after %zu waypoints", reached);
    world.check(start - world.altitude().value >= LIBRARY_LEAST_DESCENT, "went down only %.3f", start - world.altitude().value);
    world.check(tilt <= MOST_FLOOR_TILT, "standing still, the floor tilts %.1f degrees against gravity at altitude %.2f", tilt, world.altitude().value);
    world.claim(Topic.structures, "A library's shaft is walked down its stair to the end of its route, more than twenty units down, onto a floor that lies level with gravity.", !world.isFailed, Measure.of("waypoints", reached), Measure.of("went down", start - world.altitude().value), Measure.of("floor tilt in degrees", tilt));
}

void structureLibraryFlight(ref Script world) {
    enterLibrary(world);
    world.live();
    world.enterRoute();
    world.wait(LIBRARY_LOAD_SECONDS);
    world.mode(MovementMode.noclip);
    float start = world.altitude().value;
    while (!world.isFailed && start - world.altitude().value < LIBRARY_FLIGHT_DEPTH) {
        world.press(LIBRARY_FLIGHT_LEG / walk.NOCLIP_SPEED, Key.sink);
        Maybe!Material below = walk.lookBelow(world);
        world.check(below.exists, "flying down the stair's ring, no floor below after %.1f down", start - world.altitude().value);
    }
    world.claim(Topic.structures, "Flying down a library's stair well, there is always a floor below.", !world.isFailed, Measure.of("flown down", start - world.altitude().value));
}

void structureLibrary(ref Script world) {
    enterLibrary(world);
    walk.spawn(world);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    walkDownShaft(world);
}

void structureLibraryLive(ref Script world) {
    enterLibrary(world);
    world.live();
    world.enterRoute();
    world.wait(LIBRARY_LOAD_SECONDS);
    walkDownShaft(world);
}

void structureLibraryEndless(ref Script world) {
    enterLibrary(world);
    world.mode(MovementMode.noclip);
    foreach (depth; ENDLESS_SPOTS) {
        world.enterStructure(Length(-depth));
        world.step();
        Maybe!Material below = walk.lookBelow(world);
        const(char)[] name = walk.nameOf(world, below);
        world.check(walk.isOf(below, world.base.glass), "no glass floor over the well %.1f down, facing %.*s", depth, cast(int) name.length, name.ptr);
    }
    world.claim(Topic.structures, "A library goes on without end below: at every depth tried, down to forty units, a glass floor lies over its well.", !world.isFailed, Measure.of("depths tried", ENDLESS_SPOTS.length));
}

enum int COPY_ROOM_MOST_EDGES = 12;
enum int COPY_ROOM_LEAST_EDGES = 2;
enum int DESK_CELL = -1;
enum int EDITOR_CELL = -4;
immutable Cell2[4] MOUTH_CELLS = [Cell2(6, 6), Cell2(-7, 6), Cell2(6, -7), Cell2(-7, -7)];
enum uint LIBRARY_CENSUS = 729;
enum uint COLUMN_SYMMETRIES = 8;
enum uint LEAST_VERTICES_TO_A_WELL = 30;
enum uint COLLATE_BLANKS = 9;
enum double COLLATE_RECORD_SECONDS = 0.5;
enum double DESK_PITCH_STEP = 2;
enum uint MOST_DESK_PITCHES = 40;
enum string COLLATE_LAW = "A spool collated at the desk at the end of the library loses nothing: the copy keeps the weight, the placed blocks, the walk and the count of earlier copies of the spool it was read from, for three blank spools.";

struct Cell2 {
    int x;
    int y;
}

struct CopyWell {
    grounds.RisenGround library;
    SiteFrame up;
}

Maybe!CopyWell ensureCopyWell(ref Script world) {
    Maybe!(grounds.RisenGround) library = grounds.ensureRisen(world, LIBRARY);
    Maybe!CopyWell found;
    if (library.exists) {
        Maybe!SiteFrame well = grounds.ensureRisingFrom(world, library.value.foot, library.value.ground, STACKS);
        world.check(well.exists, "no well sinks among the library's vertices searched from its foot");
        if (well.exists) {
            found = Maybe!CopyWell.of(CopyWell(library.value, world.game.world.graph.view.turnSite(well.value, Turn.pitchUp)));
        }
    }
    return found;
}

bool isHeldAt(ref Script world, SiteFrame segment, int x, int y, int z, Material wanted) {
    Position at = walk.cellPosition(world, segment, x, y, z);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    return walk.isOf(walk.generatedAt(world, at), wanted);
}

bool isClearAt(ref Script world, SiteFrame segment, int x, int y, int z) {
    Position at = walk.cellPosition(world, segment, x, y, z);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    return walk.generatedAt(world, at) == Maybe!Material.of(Material.none);
}

Maybe!int copyRoomUnder(ref Script world, SiteFrame up) {
    Graph* graph = &world.game.world.graph;
    int edges = 1;
    while (edges <= COPY_ROOM_MOST_EDGES && !isHeldAt(world, graph.view.moveToLevel(forwarded(up, -edges), 0), DESK_CELL, DESK_CELL, 1, world.blocks.collatingDesk)) {
        edges += 1;
    }
    if (edges <= COPY_ROOM_MOST_EDGES) {
        return Maybe!int.of(edges);
    } else {
        return Maybe!int.init;
    }
}

uint wellsAmong(ref Script world, grounds.RisenGround library, uint wanted, ref uint asked) {
    Graph* graph = &world.game.world.graph;
    Corners corners = Corners.from(graph.view, library.foot);
    uint wells = 0;
    while (asked < wanted && corners.hasNext()) {
        SiteFrame site = corners.ensureNext(graph.view);
        asked += 1;
        if (graph.view.ensureRisingTag(siteOf(site), library.ground) == STACKS) {
            wells += 1;
        }
    }
    corners.release();
    return wells;
}

Offset2 onColumn(uint symmetry, float x, float y) {
    float across = x;
    float along = y;
    if ((symmetry & 1) != 0) {
        across = y;
        along = x;
    }
    if ((symmetry & 2) != 0) {
        across = -across;
    }
    if ((symmetry & 4) != 0) {
        along = -along;
    }
    return Offset2(across, along);
}

struct Offset2 {
    float x;
    float y;
}

bool isLaidBy(ref Script world, SiteFrame under, uint symmetry, int cells) {
    bool laid = true;
    void readTread(FlightStop stop) {
        if (laid && stop.height <= 0 && stop.height > 1 - LIBRARY_STORY) {
            Offset2 at = onColumn(symmetry, stop.x, stop.y);
            int x = cast(int) floor(at.x);
            int y = cast(int) floor(at.y);
            laid = isHeldAt(world, under, x, y, cells + stop.height - 1, world.base.marble) && isClearAt(world, under, x, y, cells + stop.height);
        }
    }
    eachFlightStop!readTread(0, -1);
    return laid;
}

uint symmetryUnder(ref Script world, CopyWell well) {
    Graph* graph = &world.game.world.graph;
    SiteFrame under = graph.view.moveToLevel(forwarded(well.up, -1), 0);
    uint symmetry = 0;
    while (symmetry < COLUMN_SYMMETRIES && !isLaidBy(world, under, symmetry, edgeCells(graph.layout.dimension))) {
        symmetry += 1;
    }
    world.check(symmetry < COLUMN_SYMMETRIES, "the stair under the well's mouth does not lie as a library stair does, read any way round");
    return symmetry;
}

void stopsDownWell(ref Script world, CopyWell well, int depth, ref Array!Position stops) {
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    uint symmetry = symmetryUnder(world, well);
    void stopOn(FlightStop stop) {
        int segment = floorDiv(stop.height, cells);
        Offset2 at = onColumn(symmetry, stop.x, stop.y);
        SiteFrame frame = graph.view.moveToLevel(forwarded(well.up, segment), 0);
        stops.append(walk.columnPosition(world, frame, at.x, at.y, stop.height - segment * cells));
    }
    eachFlightStop!stopOn(0, -depth * cells / LIBRARY_STORY);
}

void walkDownWell(ref Script world, CopyWell well, int depth) {
    Graph* graph = &world.game.world.graph;
    Array!Position stops;
    stopsDownWell(world, well, depth, stops);
    world.mode(MovementMode.walk);
    world.game.placeAt(stops.ptr[0], world.game.bodyExtent() + world.game.character.skin);
    float start = graph.view.ensureHorosphereHeight(well.library.ground, world.game.characterState.position);
    size_t reached = climb.followStops(world, stops.slice()[1 .. $]) + 1;
    world.wait(walk.SETTLE_SECONDS);
    float descended = (start - graph.view.ensureHorosphereHeight(well.library.ground, world.game.characterState.position)) / graph.view.edgeOf();
    Maybe!Position desk = walk.nearestAround(world, world.game.characterState.position, world.blocks.collatingDesk);
    world.claim(Topic.structures, "In the default world a walker goes down a library's well on foot, out under the rock, to the collating desk.", reached == stops.length && world.isOnGround() && desk.exists && descended > COPY_ROOM_LEAST_EDGES, Measure.of("stops reached", reached), Measure.of("edges descended", descended));
    stops.release();
}

void libraryCopyRoom(ref Script world) {
    world.defaultWorld();
    Maybe!CopyWell well = ensureCopyWell(world);
    Maybe!int depth;
    if (!world.isFailed) {
        depth = copyRoomUnder(world, well.value.up);
        world.check(depth.exists, "no collating desk stands under a library's well within %d edges", COPY_ROOM_MOST_EDGES);
    }
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        SiteFrame room = graph.view.moveToLevel(forwarded(well.value.up, -depth.value), 0);
        float edge = graph.view.edgeOf();
        float below = -graph.view.ensureHorosphereHeight(well.value.library.ground, walk.cellPosition(world, room, DESK_CELL, DESK_CELL, 1)) / edge;
        float crust = graph.view.ensureUndersideAt(well.value.library.ground, walk.ensureVertex(*graph, well.value.up)) / edge;
        Offset2 beside = onColumn(symmetryUnder(world, well.value), EDITOR_CELL + 0.5f, DESK_CELL + 0.5f);
        bool editor = isHeldAt(world, room, cast(int) floor(beside.x), cast(int) floor(beside.y), 1, world.blocks.spoolEditor);
        bool floored = walk.generatedAt(world, walk.cellPosition(world, room, DESK_CELL, DESK_CELL, 0)) != Maybe!Material.of(Material.none);
        world.claim(Topic.structures, "A well sunk from a library ground in the default world ends under the library's rock, in a copy room where a collating desk stands on a floor beside a spool editor.", below > crust && editor && floored, Measure.of("edges under the library ground", below), Measure.of("edges of rock under it", crust));
        walkDownWell(world, well.value, depth.value);
        SiteFrame mouth = graph.view.moveToLevel(well.value.up, 0);
        uint posts = 0;
        foreach (post; MOUTH_CELLS) {
            if (isHeldAt(world, mouth, post.x, post.y, 2, laidIn(world).stacksNotice)) {
                posts += 1;
            }
        }
        world.claim(Topic.navigation, "At the mouth of a well that ends in a copy room, four posts stand on the library floor, each with a sign on top.", posts == MOUTH_CELLS.length, Measure.of("posts standing", posts));
        Position at = walk.cellPosition(world, mouth, MOUTH_CELLS[0].x, MOUTH_CELLS[0].y, 2);
        Maybe!BlockSpot notice = spotAt(world.game, at);
        uint wanted = insightReading(world, itemOf(laidIn(world).stacksNotice)).id;
        bool unknown = !world.game.noticed.has(wanted);
        bool read = notice.exists && world.game.read(laidIn(world).stacksNotice, notice.value.chunk, notice.value.cell);
        world.link(Topic.navigation, Topic.learning, "Reading the notice at a well's mouth puts into the journal that the stair ends at the copy room, the end of the library.", unknown && read && world.game.noticed.has(wanted), Measure.of("insight", world.game.crafting.insights.ptr[wanted].title));
        Maybe!Position line = walk.nearestAround(world, walk.ensureVertex(*graph, mouth), laidIn(world).guideLine);
        world.claim(Topic.navigation, "A guide line is laid in the floor of the library beside a well.", line.exists, Measure.of("searched this far from the well", walk.SEARCH_REACH));
        uint asked = 0;
        uint wells = wellsAmong(world, well.value.library, LIBRARY_CENSUS, asked);
        world.claim(Topic.navigation, "Wells down to the copy room are common on a library ground of the default world: among the vertices nearest where its stair arrives, more than one in thirty has one.", wells * LEAST_VERTICES_TO_A_WELL > asked, Measure.of("vertices asked", asked), Measure.of("wells", wells));
    }
}

uint slotOfTape(ref Script world, uint tape) {
    uint slot = 0;
    while (slot < SLOT_COUNT && world.game.inventory.slots[slot].tape != MaybeIndex!uint.of(tape)) {
        slot += 1;
    }
    world.check(slot < HOTBAR_SLOTS, "the spool holding tape %u is not in the hotbar", tape);
    return slot;
}

bool isSameRecording(ref const Tape a, ref const Tape b) {
    return a.copies == b.copies && a.weight == b.weight && a.body == b.body && a.frames.slice() == b.frames.slice();
}

void faceDesk(ref Script world, Position desk) {
    world.look(climb.waypointTo(world, desk).yaw, degrees(0));
    world.step();
    Material wanted = world.blocks.collatingDesk;
    uint pitched = 0;
    while (pitched < MOST_DESK_PITCHES && world.targetMaterial() != Maybe!Material.of(wanted)) {
        world.look(degrees(0), degrees(DESK_PITCH_STEP));
        world.step();
        pitched += 1;
    }
    const(char)[] facing = walk.nameOf(world, world.targetMaterial());
    world.check(pitched < MOST_DESK_PITCHES, "could not aim at the desk from where the stair ends, facing %.*s", cast(int) facing.length, facing.ptr);
}

void libraryCollate(ref Script world) {
    enterLibraryScene(world, LibraryScene.copyRoom);
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(world.game.tables.roles.spoolItem, COLLATING_DRAFTS);
    toggleRecording(world.game);
    world.press(COLLATE_RECORD_SECONDS, Key.forward);
    toggleRecording(world.game);
    world.check(world.game.tapes.length == 1 && world.game.tapes.ptr[0].frames.length > 0 && world.game.tapes.ptr[0].weight.exists, "winding a spool at the top of the well wrote %zu tapes", world.game.tapes.length);
    if (!world.isFailed) {
        world.game.tapes.ptr[0].frames.ptr[0].placed = itemOf(world.base.woodPlanks);
        world.enterRoute();
        world.wait(walk.SETTLE_SECONDS);
        float start = world.altitude().value;
        size_t reached = climb.follow(world, Maybe!size_t.init);
        world.wait(walk.SETTLE_SECONDS);
        float descended = (start - world.altitude().value) / world.game.world.graph.view.edgeOf();
        Maybe!Position desk = walk.nearestAround(world, world.game.characterState.position, world.blocks.collatingDesk);
        world.claim(Topic.structures, "The end of the library can be reached on foot: from the library floor the stair goes down its well and out under the rock to the collating desk.", !world.routeWaypoint(reached + 1).exists && world.isOnGround() && desk.exists && descended > COPY_ROOM_LEAST_EDGES, Measure.of("stops reached", reached), Measure.of("edges descended", descended));
        if (!world.isFailed) {
            faceDesk(world, desk.value);
        }
    }
    if (!world.isFailed) {
        uint written = slotOfTape(world, 0);
        world.material(written + 1);
        uint few = world.game.inventory.countOfKind(Stack(world.game.tables.roles.spoolItem, 1));
        world.interact();
        world.claim(Topic.clones, "The collating desk does nothing for fewer than three blank spools, and takes none of them.", few < COLLATING_DRAFTS && world.game.tapes.length == 1 && world.game.inventory.countOfKind(Stack(world.game.tables.roles.spoolItem, 1)) == few && world.game.screen == Screen.none, Measure.of("blank spools held", few));
        world.game.store(Stack(world.game.tables.roles.spoolItem, COLLATE_BLANKS - few));
        world.material(slotOfTape(world, 0) + 1);
        world.interact();
        bool whole = world.game.tapes.length == 2 && isSameRecording(world.game.tapes.ptr[0], world.game.tapes.ptr[1]);
        uint left = world.game.inventory.countOfKind(Stack(world.game.tables.roles.spoolItem, 1));
        world.material(slotOfTape(world, 0) + 1);
        bool worn = copySpool(world.game) && world.game.tapes.length == 3 && !world.game.tapes.ptr[2].weight.exists;
        uint before = world.game.inventory.countOfKind(Stack(world.game.tables.roles.spoolItem, 1));
        if (!world.isFailed && worn) {
            world.material(slotOfTape(world, 2) + 1);
            world.interact();
        }
        bool wornKept = world.game.tapes.length == 4 && isSameRecording(world.game.tapes.ptr[2], world.game.tapes.ptr[3]);
        uint after = world.game.inventory.countOfKind(Stack(world.game.tables.roles.spoolItem, 1));
        bool planks = whole && world.game.tapes.ptr[1].frames.ptr[0].placed == itemOf(world.base.woodPlanks) && world.game.tapes.ptr[1].weight.exists;
        world.link(Topic.structures, Topic.clones, COLLATE_LAW, whole && planks && worn && wornKept && left == COLLATE_BLANKS - COLLATING_DRAFTS && before - after == COLLATING_DRAFTS, Measure.of("blank spools a collated copy took", COLLATE_BLANKS - left), Measure.of("frames kept", world.game.tapes.ptr[0].frames.length), Measure.of("earlier copies on the worn spool and on its collated copy", world.game.tapes.ptr[world.game.tapes.length - 1].copies));
    }
}

void structureLibraryNoHole(ref Script world) {
    enterLibrary(world);
    foreach (depth; ENDLESS_SPOTS) {
        world.mode(MovementMode.noclip);
        world.enterStructure(Length(-depth));
        float dropped = world.altitude().value;
        uint nudges = 0;
        world.mode(MovementMode.walk);
        world.wait(LIBRARY_FREE_SECONDS);
        while (!world.isFailed && world.altitude().value == dropped && nudges < LIBRARY_MOST_NUDGES) {
            world.mode(MovementMode.noclip);
            world.press(LIBRARY_NUDGE / walk.NOCLIP_SPEED, Key.jump);
            dropped = world.altitude().value;
            world.mode(MovementMode.walk);
            world.wait(LIBRARY_FREE_SECONDS);
            nudges += 1;
        }
        world.check(world.altitude().value != dropped, "stuck in solid %.1f down after %u nudges", depth, nudges);
        world.wait(walk.LANDING_SECONDS);
        world.check(world.isOnGround(), "still falling down the well after %.1f from %.1f down", cast(double)(dropped - world.altitude().value), depth);
        world.check(dropped - world.altitude().value < LIBRARY_MOST_FALL, "fell %.2f down the well from %.1f down", cast(double)(dropped - world.altitude().value), depth);
    }
    world.claim(Topic.structures, "A library's well has no hole: let go in it at any depth tried, a body lands on a floor before it has fallen half a unit.", !world.isFailed, Measure.of("depths tried", ENDLESS_SPOTS.length), Measure.of("most fall allowed", LIBRARY_MOST_FALL));
}

enum float PRESS_LIFT = 0.06f;
enum uint STATION_RINGS = 3;

void structureLibraryPress(ref Script world) {
    enterLibrary(world);
    walk.spawn(world);
    Material press = world.content.laid.labs.press;
    Position entrance = world.game.characterState.position;
    Maybe!Position found = walk.ensureNearest(world, entrance, press, STATION_RINGS);
    world.check(found.exists, "no press stands within %u hops of the library's entrance", STATION_RINGS);
    if (!world.isFailed) {
        float away = apartOn(world, entrance, found.value);
        world.game.inventory = Inventory.init;
        Stack leaves = Stack.ofLiving(itemOf(world.base.oakLeaves), 1, Lineage([41, 42, 43, 44]), GROUND_BRED);
        world.game.inventory.slots[0] = leaves;
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(PRESS_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        const(char)[] facing = walk.nameOf(world, world.targetMaterial());
        world.check(walk.isOf(world.targetMaterial(), press), "above the press found %.2f from the entrance, looking down at %.*s", away, cast(int) facing.length, facing.ptr);
        world.check(world.interact() && world.game.screen == Screen.station && world.game.crafting.stations.ptr[world.game.workstation.id].block == press, "using the press in the study did not open it");
        bool queued = world.game.pressLiving(0);
        world.wait(ruleDoing(world, Reaction.extract).time.value + MINING_SLACK_SECONDS);
        uint expected = dropsFor(ruleDoing(world, Reaction.extract).extract);
        world.link(Topic.structures, Topic.chemistry, "A press that stands in one of the library's study rooms works where it stands: opened there, it presses a living block into extract.", queued && world.game.crafts.length == 0 && world.game.compounds.length == 1 && world.game.inventory.countOf(world.content.pharmacy.machines.extractItem) == expected, Measure.of("press found this far from the entrance", away), Measure.of("compounds known after pressing", world.game.compounds.length), Measure.of("drops expected", expected));
    }
}

void structureLibraryBench(ref Script world) {
    enterLibrary(world);
    walk.spawn(world);
    Position entrance = world.game.characterState.position;
    Maybe!Position found = walk.ensureNearest(world, entrance, world.content.laid.labs.bench, STATION_RINGS);
    world.check(found.exists, "no bench stands within %u hops of the library's entrance", STATION_RINGS);
    if (!world.isFailed) {
        float away = apartOn(world, entrance, found.value);
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(PRESS_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        const(char)[] facing = walk.nameOf(world, world.targetMaterial());
        bool opened = walk.isOf(world.targetMaterial(), world.content.laid.labs.bench) && world.interact();
        world.link(Topic.structures, Topic.plants, "A bench that stands at a table in one of the library's reading halls opens where it stands.", opened && isAddedShown(world.game, &buildBench), Measure.of("bench found this far from the entrance", away), Measure.of("looking down at", facing));
    }
}

enum uint STAFF_RINGS = 6;
enum float STAFF_ROOM_WIDTH = 0.55f;

void structureLibraryStaff(ref Script world) {
    enterLibrary(world);
    walk.spawn(world);
    Position entrance = world.game.characterState.position;
    Maybe!Position found = walk.ensureNearest(world, entrance, world.blocks.workbench, STAFF_RINGS);
    world.check(found.exists, "no workbench stands within %u hops of the library's entrance", STAFF_RINGS);
    if (!world.isFailed) {
        Maybe!Position locker = walk.ensureNearest(world, found.value, world.base.birchPlanks, 0);
        float beside = float.infinity;
        if (locker.exists) {
            beside = apartOn(world, found.value, locker.value);
        }
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(PRESS_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        const(char)[] facing = walk.nameOf(world, world.targetMaterial());
        bool opened = walk.isOf(world.targetMaterial(), world.blocks.workbench) && world.interact();
        world.link(Topic.structures, Topic.crafting, "A workbench that stands in one of the library's staff rooms opens where it stands, and birch lockers stand within the room's width of it.", opened && world.game.screen == Screen.station && world.game.workstation == world.game.crafting.stationOf(world.blocks.workbench).value && beside < STAFF_ROOM_WIDTH, Measure.of("looking down at", facing), Measure.of("nearest locker to the workbench", beside), Measure.of("a room's width", STAFF_ROOM_WIDTH));
    }
}
