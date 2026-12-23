module app.scripts.structure_library;

import app.script : Script, degrees, extractOf, insightNamed, materialNamed, named, stationNamed, synthesisNamed;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.tests : GROUND_BRED, MINING_SLACK_SECONDS, PRESS_EXTRACT, WORKBENCH_STATION, apartOn;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : RADIANS_PER_DEGREE;
import base.units : Length;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.lineage : Lineage;
import client.hosting : ensureRisingTag;
import common.worldgen.climatehere : ensureHorosphereHeight, ensureUndersideAt;
import common.worldgen.horospheres : edgeOf;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash, forwarded, moveToLevel, siteOf, turnSite;
import core.stdc.math : floor;
import contract.material : Material;
import contract.site : SitePart, Turn;
import contract.tags : KindTag, tagNamed;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory, SLOT_COUNT, Stack;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.clones : COLLATING_DRAFTS, Tape, copySpool, toggleRecording;
import plugins.game.game : AimKind;
import plugins.game.ui : Screen;
import plugins.game.keys : Key;
import plugins.game.screens : isAddedShown;
import plugins.library.flights : FlightStop, STORY, eachFlightStop;
import plugins.turtle.turtle : floorDiv;
import plugins.pharmacology.compounds : pressLiving;
import plugins.pharmacology.panels : buildBench, buildCatalog;
import plugins.pharmacology.state : compounds, pharmacy;
import walk = app.scripts.walk;
import climb = app.scripts.climb;

enum uint CATALOG_RINGS = 12;
enum float CATALOG_FLOOR = 0.45f;
enum float CATALOG_LIFT = 0.06f;

void structureLibraryCatalog(ref Script world) {
    world.structure("library");
    walk.spawn(world);
    world.mode(MovementMode.noclip);
    world.press(CATALOG_FLOOR / walk.NOCLIP_SPEED, Key.down);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, world.game.materialNamed("pharmacology:catalog"), CATALOG_RINGS);
    world.check(found.exists, "no catalog stands within %u hops of the library's start", CATALOG_RINGS);
    if (!world.isFailed) {
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(CATALOG_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.interact();
        world.step();
        world.claim(Topic.structures, "The library's atriums hold a catalog: the nearest one opens its desk where it stands.", isAddedShown(world.game, &buildCatalog), Measure.of("hops searched", CATALOG_RINGS));
    }
}

enum string PAMPHLET = "game:pamphlet";
enum uint PAMPHLET_RINGS = 12;

uint noticedCount(ref Script world) {
    uint count = 0;
    foreach (index; 0 .. world.game.crafting.insights.length) {
        if (world.game.noticed.has(cast(uint) index)) {
            count += 1;
        }
    }
    return count;
}

void rumorIn(string name, string law)(ref Script world) {
    world.structure(name);
    walk.spawn(world);
    Maybe!Position found = walk.ensureNearest(world, world.game.characterState.position, world.game.materialNamed(PAMPHLET), PAMPHLET_RINGS);
    world.check(found.exists, "no pamphlet lies within %u hops of the start of %s", PAMPHLET_RINGS, name.ptr);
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
    world.structure("library");
    world.live();
    world.enterRoute();
    world.wait(LIBRARY_LOAD_SECONDS);
    world.mode(MovementMode.noclip);
    float start = world.altitude().value;
    while (!world.isFailed && start - world.altitude().value < LIBRARY_FLIGHT_DEPTH) {
        world.press(LIBRARY_FLIGHT_LEG / walk.NOCLIP_SPEED, Key.down);
        Maybe!Material below = walk.lookBelow(world);
        world.check(below.exists, "flying down the stair's ring, no floor below after %.1f down", start - world.altitude().value);
    }
    world.claim(Topic.structures, "Flying down a library's stair well, there is always a floor below.", !world.isFailed, Measure.of("flown down", start - world.altitude().value));
}

void structureLibrary(ref Script world) {
    world.structure("library");
    walk.spawn(world);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    walkDownShaft(world);
}

void structureLibraryLive(ref Script world) {
    world.structure("library");
    world.live();
    world.enterRoute();
    world.wait(LIBRARY_LOAD_SECONDS);
    walkDownShaft(world);
}

void structureLibraryEndless(ref Script world) {
    world.structure("library");
    world.mode(MovementMode.noclip);
    foreach (depth; ENDLESS_SPOTS) {
        world.enterStructure(Length(-depth));
        world.step();
        Maybe!Material below = walk.lookBelow(world);
        const(char)[] name = walk.nameOf(world,below);
        world.check(walk.isMaterial(world,below, "base:glass"), "no glass floor over the well %.1f down, facing %.*s", depth, cast(int) name.length, name.ptr);
    }
    world.claim(Topic.structures, "A library goes on without end below: at every depth tried, down to forty units, a glass floor lies over its well.", !world.isFailed, Measure.of("depths tried", ENDLESS_SPOTS.length));
}

enum uint LIBRARY_GROUND = tagNamed("library:library");
enum uint LIBRARY_WELL = tagNamed("library:stacks");
enum int COPY_ROOM_MOST_EDGES = 12;
enum int COPY_ROOM_LEAST_EDGES = 2;
enum int DESK_CELL = -1;
enum int EDITOR_CELL = -4;
enum string COPY_DESK = "game:collating-desk";
enum string THREAD = "library:thread";
enum string WELL_NOTICE = "library:stacks-notice";
enum string WELL_NOTICE_INSIGHT = "library:the-copy-room";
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
    walk.RisenGround library;
    SiteFrame up;
}

Maybe!CopyWell ensureCopyWell(ref Script world) {
    Maybe!(walk.RisenGround) library = walk.ensureRisen(world, LIBRARY_GROUND);
    Maybe!CopyWell found;
    if (library.exists) {
        Maybe!SiteFrame well = walk.ensureRisingFrom(world, library.value.foot, library.value.ground, KindTag.of(LIBRARY_WELL));
        world.check(well.exists, "no well sinks among the library's vertices searched from its foot");
        if (well.exists) {
            found = Maybe!CopyWell.of(CopyWell(library.value, world.game.world.graph.view.turnSite(well.value, Turn.pitchUp)));
        }
    }
    return found;
}

bool isHeldAt(ref Script world, SiteFrame segment, int x, int y, int z, string material) {
    Position at = walk.cellPosition(world, segment, x, y, z);
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    Maybe!Material held = walk.generatedAt(world, at);
    return held.exists && held.value == world.game.materialNamed(material);
}

Maybe!int copyRoomUnder(ref Script world, SiteFrame up) {
    Graph* graph = &world.game.world.graph;
    int edges = 1;
    while (edges <= COPY_ROOM_MOST_EDGES && !isHeldAt(world, graph.view.moveToLevel(forwarded(up, -edges), 0), DESK_CELL, DESK_CELL, 1, COPY_DESK)) {
        edges += 1;
    }
    if (edges <= COPY_ROOM_MOST_EDGES) {
        return Maybe!int.of(edges);
    } else {
        return Maybe!int.init;
    }
}

uint wellsAmong(ref Script world, walk.RisenGround library, uint wanted, ref uint asked) {
    Graph* graph = &world.game.world.graph;
    SiteFrame[walk.MOST_PORT_SITES] sites;
    sites[0] = library.foot;
    size_t count = 1;
    size_t next = 0;
    Array!ulong seen;
    uint wells = 0;
    while (asked < wanted && next < count) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        ulong hash = graph.view.ensureSiteHash(site, SitePart.vertex);
        size_t index = 0;
        while (index < seen.length && seen.ptr[index] != hash) {
            index += 1;
        }
        if (index == seen.length) {
            seen.append(hash);
            asked += 1;
            if (graph.view.ensureRisingTag(siteOf(site), library.ground) == KindTag.of(LIBRARY_WELL)) {
                wells += 1;
            }
            if (count + 3 <= sites.length) {
                SiteFrame ahead = forwarded(site, 1);
                sites[count] = ahead;
                sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
                sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
                count += 3;
            }
        }
    }
    seen.release();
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
        if (laid && stop.height <= 0 && stop.height > 1 - STORY) {
            Offset2 at = onColumn(symmetry, stop.x, stop.y);
            int x = cast(int) floor(at.x);
            int y = cast(int) floor(at.y);
            laid = isHeldAt(world, under, x, y, cells + stop.height - 1, "base:marble") && walk.generatedAt(world, walk.cellPosition(world, under, x, y, cells + stop.height - STORY + 1)) != Maybe!Material.of(world.game.materialNamed("base:marble"));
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
    eachFlightStop!stopOn(0, -depth * cells / STORY);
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
    Maybe!Position desk = walk.nearestAround(world, world.game.characterState.position, world.game.materialNamed(COPY_DESK));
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
        bool editor = isHeldAt(world, room, cast(int) floor(beside.x), cast(int) floor(beside.y), 1, "game:spool-editor");
        bool floored = walk.generatedAt(world, walk.cellPosition(world, room, DESK_CELL, DESK_CELL, 0)) != Maybe!Material.of(Material.none);
        world.claim(Topic.structures, "A well sunk from a library ground in the default world ends under the library's rock, in a copy room where a collating desk stands on a floor beside a spool editor.", below > crust && editor && floored, Measure.of("edges under the library ground", below), Measure.of("edges of rock under it", crust));
        walkDownWell(world, well.value, depth.value);
        SiteFrame mouth = graph.view.moveToLevel(well.value.up, 0);
        uint posts = 0;
        foreach (post; MOUTH_CELLS) {
            if (isHeldAt(world, mouth, post.x, post.y, 1, WELL_NOTICE) && isHeldAt(world, mouth, post.x, post.y, 2, "library:room-sign") && isHeldAt(world, mouth, post.x, post.y, 3, "library:copy-sign")) {
                posts += 1;
            }
        }
        world.claim(Topic.navigation, "At the mouth of a well that ends in a copy room, four posts stand on the library floor, each two plates over a notice.", posts == MOUTH_CELLS.length, Measure.of("posts standing", posts));
        Position at = walk.cellPosition(world, mouth, MOUTH_CELLS[0].x, MOUTH_CELLS[0].y, 1);
        Maybe!BlockSpot notice = spotAt(world.game, at);
        uint wanted = world.game.insightNamed(WELL_NOTICE_INSIGHT).id;
        bool unknown = !world.game.noticed.has(wanted);
        bool read = notice.exists && world.game.read(world.game.materialNamed(WELL_NOTICE), notice.value.chunk, notice.value.cell);
        world.link(Topic.navigation, Topic.learning, "Reading the notice at a well's mouth puts into the journal that the stair ends at the copy room, the end of the library.", unknown && read && world.game.noticed.has(wanted), Measure.of("insight", WELL_NOTICE_INSIGHT));
        Maybe!Position thread = walk.nearestAround(world, walk.ensureVertex(*graph, mouth), world.game.materialNamed(THREAD));
        world.claim(Topic.navigation, "A red thread is laid in the floor of the library beside a well.", thread.exists, Measure.of("searched this far from the well", walk.SEARCH_REACH));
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
    Material wanted = world.game.materialNamed(COPY_DESK);
    uint pitched = 0;
    while (pitched < MOST_DESK_PITCHES && world.targetMaterial() != Maybe!Material.of(wanted)) {
        world.look(degrees(0), degrees(DESK_PITCH_STEP));
        world.step();
        pitched += 1;
    }
    const(char)[] facing = walk.nameOf(world,world.targetMaterial());
    world.check(pitched < MOST_DESK_PITCHES, "could not aim at the desk from where the stair ends, facing %.*s", cast(int) facing.length, facing.ptr);
}

void libraryCollate(ref Script world) {
    world.structure("copyroom");
    world.wait(walk.SETTLE_SECONDS);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[0] = Stack(world.game.tables.roles.spoolItem, COLLATING_DRAFTS);
    toggleRecording(world.game);
    world.press(COLLATE_RECORD_SECONDS, Key.forward);
    toggleRecording(world.game);
    world.check(world.game.tapes.length == 1 && world.game.tapes.ptr[0].frames.length > 0 && world.game.tapes.ptr[0].weight.exists, "winding a spool at the top of the well wrote %zu tapes", world.game.tapes.length);
    if (!world.isFailed) {
        world.game.tapes.ptr[0].frames.ptr[0].placed = world.game.named("base:wood-planks");
        world.enterRoute();
        world.wait(walk.SETTLE_SECONDS);
        float start = world.altitude().value;
        size_t reached = climb.follow(world, Maybe!size_t.init);
        world.wait(walk.SETTLE_SECONDS);
        float descended = (start - world.altitude().value) / world.game.world.graph.view.edgeOf();
        Maybe!Position desk = walk.nearestAround(world, world.game.characterState.position, world.game.materialNamed(COPY_DESK));
        world.claim(Topic.structures, "The end of the library can be reached on foot: from the library floor the stair goes down its well and out under the rock to the collating desk.", !world.routeWaypoint(reached + 1).exists && world.isOnGround() && desk.exists && descended > COPY_ROOM_LEAST_EDGES, Measure.of("stops reached", reached), Measure.of("edges descended", descended));
        if (!world.isFailed) {
            faceDesk(world, desk.value);
        }
    }
    if (!world.isFailed) {
        uint written = slotOfTape(world, 0);
        world.material(written + 1);
        uint short_ = world.game.inventory.countOfKind(Stack(world.game.tables.roles.spoolItem, 1));
        world.interact();
        world.claim(Topic.clones, "The collating desk does nothing for fewer than three blank spools, and takes none of them.", short_ < COLLATING_DRAFTS && world.game.tapes.length == 1 && world.game.inventory.countOfKind(Stack(world.game.tables.roles.spoolItem, 1)) == short_ && world.game.screen == Screen.none, Measure.of("blank spools held", short_));
        world.game.store(Stack(world.game.tables.roles.spoolItem, COLLATE_BLANKS - short_));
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
        bool planks = whole && world.game.tapes.ptr[1].frames.ptr[0].placed == world.game.named("base:wood-planks") && world.game.tapes.ptr[1].weight.exists;
        world.link(Topic.structures, Topic.clones, COLLATE_LAW, whole && planks && worn && wornKept && left == COLLATE_BLANKS - COLLATING_DRAFTS && before - after == COLLATING_DRAFTS, Measure.of("blank spools a collated copy took", COLLATE_BLANKS - left), Measure.of("frames kept", world.game.tapes.ptr[0].frames.length), Measure.of("earlier copies on the worn spool and on its collated copy", world.game.tapes.ptr[world.game.tapes.length - 1].copies));
    }
}

void structureLibraryNoHole(ref Script world) {
    world.structure("library");
    foreach (depth; ENDLESS_SPOTS) {
        world.mode(MovementMode.noclip);
        world.enterStructure(Length(-depth));
        float dropped = world.altitude().value;
        uint nudges = 0;
        world.mode(MovementMode.walk);
        world.wait(LIBRARY_FREE_SECONDS);
        while (!world.isFailed && world.altitude().value == dropped && nudges < LIBRARY_MOST_NUDGES) {
            world.mode(MovementMode.noclip);
            world.press(LIBRARY_NUDGE / walk.NOCLIP_SPEED, Key.up);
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
enum string STUDY_PRESS = "pharmacology:press";
enum string PRESSED_LEAVES = "base:oak-leaves";

void structureLibraryPress(ref Script world) {
    world.structure("library");
    walk.spawn(world);
    Material press = world.game.materialNamed(STUDY_PRESS);
    Position entrance = world.game.characterState.position;
    Maybe!Position found = walk.ensureNearest(world, entrance, press, STATION_RINGS);
    world.check(found.exists, "no press stands within %u hops of the library's entrance", STATION_RINGS);
    if (!world.isFailed) {
        float away = apartOn(world, entrance, found.value);
        world.game.inventory = Inventory.init;
        Stack leaves = Stack.ofLiving(world.game.named(PRESSED_LEAVES), 1, Lineage([41, 42, 43, 44]), GROUND_BRED);
        world.game.inventory.slots[0] = leaves;
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(PRESS_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        const(char)[] facing = walk.nameOf(world,world.targetMaterial());
        world.check(walk.isMaterial(world,world.targetMaterial(), STUDY_PRESS), "above the press found %.2f from the entrance, looking down at %.*s", away, cast(int) facing.length, facing.ptr);
        world.check(world.interact() && world.game.screen == Screen.station && world.game.crafting.stations.ptr[world.game.workstation.id].block == press,"using the press in the study did not open it");
        bool queued = world.game.pressLiving(0);
        world.wait(world.game.pharmacy.syntheses.rules.ptr[world.game.synthesisNamed(PRESS_EXTRACT).id].time.value + MINING_SLACK_SECONDS);
        world.link(Topic.structures, Topic.chemistry, "A press that stands in one of the library's study rooms works where it stands: opened there, it presses a living block into extract.", queued && world.game.crafts.length == 0 && world.game.compounds.length == 1 && world.game.compounds.ptr[0].raw == world.game.extractOf(PRESS_EXTRACT), Measure.of("press found this far from the entrance", away), Measure.of("compounds held after pressing", world.game.compounds.length), Measure.of("extract expected", world.game.extractOf(PRESS_EXTRACT)));
    }
}

enum string HALL_BENCH = "pharmacology:bench";

void structureLibraryBench(ref Script world) {
    world.structure("library");
    walk.spawn(world);
    Position entrance = world.game.characterState.position;
    Maybe!Position found = walk.ensureNearest(world, entrance, world.game.materialNamed(HALL_BENCH), STATION_RINGS);
    world.check(found.exists, "no bench stands within %u hops of the library's entrance", STATION_RINGS);
    if (!world.isFailed) {
        float away = apartOn(world, entrance, found.value);
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(PRESS_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        const(char)[] facing = walk.nameOf(world,world.targetMaterial());
        bool opened = walk.isMaterial(world,world.targetMaterial(), HALL_BENCH) && world.interact();
        world.link(Topic.structures, Topic.plants, "A bench that stands at a table in one of the library's reading halls opens where it stands.", opened && isAddedShown(world.game, &buildBench), Measure.of("bench found this far from the entrance", away), Measure.of("looking down at", facing));
    }
}

enum uint STAFF_RINGS = 6;
enum float STAFF_ROOM_WIDTH = 0.55f;
enum string STAFF_WORKBENCH = "game:workbench";
enum string STAFF_LOCKER = "base:steel";

void structureLibraryStaff(ref Script world) {
    world.structure("library");
    walk.spawn(world);
    Position entrance = world.game.characterState.position;
    Maybe!Position found = walk.ensureNearest(world, entrance, world.game.materialNamed(STAFF_WORKBENCH), STAFF_RINGS);
    world.check(found.exists, "no workbench stands within %u hops of the library's entrance", STAFF_RINGS);
    if (!world.isFailed) {
        Maybe!Position locker = walk.ensureNearest(world, found.value, world.game.materialNamed(STAFF_LOCKER), 0);
        float beside = float.infinity;
        if (locker.exists) {
            beside = apartOn(world, found.value, locker.value);
        }
        world.mode(MovementMode.noclip);
        world.game.placeAt(found.value, Length(PRESS_LIFT));
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        const(char)[] facing = walk.nameOf(world,world.targetMaterial());
        bool opened = walk.isMaterial(world,world.targetMaterial(), STAFF_WORKBENCH) && world.interact();
        world.link(Topic.structures, Topic.crafting, "A workbench that stands in one of the library's staff rooms opens where it stands, and steel lockers stand within the room's width of it.", opened && world.game.screen == Screen.station && world.game.workstation == world.game.stationNamed(WORKBENCH_STATION) && beside < STAFF_ROOM_WIDTH, Measure.of("looking down at", facing), Measure.of("nearest steel to the workbench", beside), Measure.of("a room's width", STAFF_ROOM_WIDTH));
    }
}
