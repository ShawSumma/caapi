module plugins.worlds.underground;

import core.stdc.math : ceil, fabs;
import contract.api : Api, Declare, dataOf;
import contract.binding : List, Named, Text;
import contract.grounds : LookBelow = Below, Risen, Thickness;
import contract.material : Material;
import contract.site : Cover, Site, SitePart, Span;
import contract.tags : KindTag, RoomTag, tagNamed;
import plugins.backrooms.rooms : SHAFT;
import blocks = plugins.blocks.blocks;
import plugins.blocks.service : Service, belowRoomAt, serviceAt;
import caves = plugins.caves.graph;
import plugins.caves.routes : Entry, clearEntryAt, routeToDrain;
import caveTables = plugins.caves.tables;
import plugins.caves.tiles : layCaves, tile;
import plugins.connector.connector : Connection;
import escher = plugins.escher.escher;
import plugins.grounds.grounds : BACKROOMS_TAG, CITY_TAG;
import lattice = plugins.lattice.lattice;
import plugins.lattice.maze : hangMaze;
import plugins.lattice.regions : Memo;
import plugins.lattice.weave : Rule;
import plugins.turtle.turtle : Depth, Drawing, Found, Lie, MouthAbove, Pass, STAIR_HEADROOM, Turtle, UPRIGHT_ELEVATION, WellSegment, at, backOf, boxOf, centered, flightAt, isTrunkLevel, isTrunkMouth, isWellGround, laidFlat, layLamp, lieOf, lowerOf, mouthAbove, nearEndOf, reversed, rimBoxes, settled, surfaceCell, upwardFrom, wellSegmentOf, wholeDepthOf;
import plugins.worlds.finds : findRoomOf, finds;
import plugins.worlds.homesteads : SHELTER_SLACK, homesteadRoom, shelterAlong, standingAt;
import plugins.worlds.ruins : isInRuin, ruins;
import plugins.worlds.temples : isInTemple, temples;
import plugins.worlds.trails : trailAlong;
import plugins.worlds.tuning : Fixtures, Land, Tuning, Worlds;

enum int POST_HEIGHT = 2;
enum Span MARK_ACROSS = at(-caveTables.LANDING_HALF);
enum Span POST_ALONG = at(caveTables.LANDING_HALF - 1);
enum uint ESCHER_DROP = 3;
enum Span DROP_HOLE = Span(-SHAFT - 1, SHAFT);
enum uint MOST_ROUTE_TRIES = 300;
enum double ROUTE_CRUST = 4.5;
enum size_t MOST_VOID_LAYERS = 8;
enum size_t MOST_GROUND_RULES = 16;
enum uint NO_VOID = tagNamed("");
enum uint BOTTOM_ROCK_AREA = tagNamed("worlds:bottom-rock-area");
enum uint RUIN_AREA = tagNamed("worlds:ruin-area");
enum uint TEMPLE_AREA = tagNamed("worlds:temple-area");
enum double BOTTOM_ROCK_EDGES = 1;
enum string BOOK_VOID_LOOK = "library:endless";
enum int SHAFT_HALF = 2;
enum double HANGING_CLEAR = 40;

void sink(const(Declare)* declare, ref const Land land) {
    const(Worlds)* worlds = land.worlds;
    const(Tuning)* tuning = &worlds.tuning;
    declare.crust(declare, KindTag.init, Thickness.thick, tuning.rootCrust);
    declare.crust(declare, KindTag.init, Thickness.thin, tuning.rootThinCrust);
    declare.abyss(declare, KindTag.init, tuning.rootAbyss);
    declare.tileEdges(declare, &underground, &land, Land.sizeof);
    declare.lampEdges(declare, &undergroundLamps, &land, Land.sizeof);
    declare.edgeCeiling(declare, caveTables.SURFACE_BAND);
    declare.ports(declare, worlds.caves.tuning.portOdds);
    layCaves(declare, worlds.caves, KindTag.init, caveTables.OPEN_UNDER);
    deepen(declare, KindTag.init, *worlds);
    foreach (ref rule; worlds.grounds.grounds.slice()) {
        if (declare.probeKind(declare, KindTag.of(rule.tag.tag))) {
            sinkGround(declare, rule, *worlds);
        }
    }
    KindTag library = KindTag.of(worlds.library.ground.tag);
    if (declare.probeKind(declare, library)) {
        declare.crust(declare, library, Thickness.thick, tuning.libraryCrust);
        declare.crust(declare, KindTag.of(worlds.library.stacks.tag), Thickness.thick, tuning.libraryCrust);
        declare.abyss(declare, library, tuning.libraryAbyss);
        declare.under(declare, library, BOOK_VOID_LOOK, LookBelow.crust, 0, worlds.lattice.tuning.loadRadius);
    }
    hangMaze(declare, lattice.MAZE_TAG, tuning.rootAbyss - tuning.mazeEdges);
}

void sinkGround(const(Declare)* declare, ref const GroundRule rule, ref const Worlds worlds) {
    KindTag ground = KindTag.of(rule.tag.tag);
    layCaves(declare, worlds.caves, ground, darknessDepth(rule.under));
    final switch (rule.crust) {
        case GroundCrust.none:
            break;
        case GroundCrust.risen:
            declare.crust(declare, ground, Thickness.thick, worlds.tuning.risenCrust);
            declare.abyss(declare, ground, worlds.tuning.risenAbyss);
            deepen(declare, ground, worlds);
            break;
    }
}

void deepen(const(Declare)* declare, KindTag ground, ref const Worlds worlds) {
    double from = 0;
    foreach (ref layer; worlds.voids.layers.slice()) {
        if (layer.look.text.length > 0) {
            declare.under(declare, ground, layer.look.text, LookBelow.crust, from, layer.loadRadius);
        }
        from = layer.until;
    }
    foreach (ref layer; worlds.voids.overBottom.slice()) {
        declare.under(declare, ground, layer.look.text, LookBelow.withinBottom, layer.within, layer.loadRadius);
    }
}

blocks.Root cityRootOf(const(Api)* api, ref const Risen risen, ref const Worlds worlds) {
    const(blocks.Blocks)* city = &worlds.groundTables.city;
    if (risen.hasRisen) {
        return blocks.risenRootAt(Turtle(api, risen.foot), risen, risen.tag.value, Connection.rolled(&city.connector), city);
    } else {
        return blocks.rootless(Connection.rolled(&city.connector), city);
    }
}

bool isHollowed(Turtle ground, ref const Risen risen, ref const Worlds worlds) {
    if (risen.tag != CITY_TAG) {
        return false;
    } else {
        blocks.Root root = cityRootOf(ground.api, risen, worlds);
        return serviceAt(ground, root) == Service.breach;
    }
}

double heightOf(Turtle at) {
    return at.openPen().height() + upwardFrom(at).probeSpot().z;
}

RoomTag bottomRoom(Turtle at, ref const Worlds worlds) {
    if (isInTemple(at, worlds)) {
        return RoomTag.of(TEMPLE_AREA);
    } else if (isInRuin(at, worlds)) {
        return RoomTag.of(RUIN_AREA);
    } else if (heightOf(at) < (BOTTOM_ROCK_EDGES - at.probeBottom()) * at.edgeCells()) {
        return RoomTag.of(BOTTOM_ROCK_AREA);
    } else {
        return RoomTag.init;
    }
}

RoomTag undergroundRoom(const(Api)* api, Site edge, const(Risen)* risen, const(void)* data) {
    const(Land)* land = &dataOf!Land(data);
    const(Worlds)* worlds = land.worlds;
    Turtle start = Turtle(api, edge);
    Turtle at = nearEndOf(start);
    RoomTag subway;
    if (risen.tag == CITY_TAG) {
        blocks.Root root = cityRootOf(api, *risen, *worlds);
        subway = belowRoomAt(at, root);
    }
    if (risen.tag == escher.ESCHER_TAG) {
        return escher.roomAt(start, *risen, escher.Root(0, &worlds.escher));
    } else if (worlds.library.isIn(*risen)) {
        return bottomRoom(at, *worlds);
    } else if (subway.exists) {
        return subway;
    } else {
        Lie lie = lieOf(start);
        Below below = belowOf(start, lie);
        RoomTag found;
        if (below.found == Found.some && !isHollowed(below.ground, *risen, *worlds)) {
            caves.Memo memo;
            caves.Bed bed = caves.Bed.ofGround(&land.root, *risen, &memo);
            found = findRoomOf(below.ground, below.corner, below.depth, bed, worlds.finds);
        }
        if (!found.exists && !risen.hasRisen) {
            found = homesteadRoom(start, lie, *land);
        }
        if (!found.exists) {
            found = bottomRoom(at, *worlds);
        }
        if (found.exists) {
            return found;
        } else if (heightOf(at) < -at.probeCrust() * at.edgeCells() && worlds.voids.world.tag == lattice.REGIONS_TAG) {
            Memo memo;
            Rule rule = lattice.regionalRule(abyssUnder(*risen, *worlds), 0, &worlds.lattice, &memo);
            return lattice.regionRoomAt(at, rule);
        } else {
            return RoomTag.init;
        }
    }
}

void forcedRoute(const(Api)* api, Site site, const(void)* data) {
    const(caves.Root)* root = &dataOf!Land(data).root;
    Turtle frame = Turtle(api, site);
    uint tries = 0;
    Found routed = Found.none;
    while (routed == Found.none && tries < MOST_ROUTE_TRIES) {
        if (frame.probeCrust() < ROUTE_CRUST) {
            Entry entry = clearEntryAt(frame, *root);
            if (entry.found == Found.some) {
                routed = routeToDrain(entry, *root);
            }
        }
        frame = frame.forward(1);
        if (tries % 3 == 2) {
            frame = frame.right();
        }
        tries += 1;
    }
}

double abyssUnder(ref const Risen risen, ref const Worlds worlds) {
    if (worlds.library.isIn(risen)) {
        return worlds.tuning.libraryAbyss;
    } else if (risen.hasRisen) {
        return worlds.tuning.risenAbyss;
    } else {
        return worlds.tuning.rootAbyss;
    }
}

void voidOf(Turtle start, Lie lie, double abyss, Named world, Pass pass) {
    final switch (pass) {
        case Pass.paint:
            paintVoid(start, lie, abyss, world);
            break;
        case Pass.lamps:
            emitVoid(start, lie, abyss, world);
            break;
    }
}

void emitVoid(Turtle start, Lie lie, double abyss, Named world) {
    if (world.tag != NO_VOID && !start.api.emitVoid(start.api, world.tag, start.site, lie.near, lie.far, abyss)) {
        start.fail("a void layer names a void world that no plugin registered");
    }
}

void paintVoid(Turtle start, Lie lie, double abyss, Named world) {
    if (world.tag != NO_VOID && !start.api.paintVoid(start.api, world.tag, start.site, lie.near, lie.far, abyss)) {
        start.fail("a void layer names a void world that no plugin registered");
    }
}

struct Below {
    Turtle ground;
    Turtle corner;
    int depth;
    Found found;
}

Below belowOf(Turtle start, Lie lie) {
    double edge = start.edgeCells();
    if (fabs(lie.far - lie.near + edge) < SHELTER_SLACK) {
        return belowPost(reversed(start), lie.near, edge);
    } else if (fabs(lie.near - lie.far + edge) < SHELTER_SLACK) {
        return belowPost(start.forward(1), lie.far, edge);
    } else {
        return Below.init;
    }
}

Below belowPost(Turtle post, double height, double edge) {
    Depth depth = wholeDepthOf(height, edge, SHELTER_SLACK);
    if (depth.found == Found.some && depth.edges >= 0) {
        return Below(laidFlat(post.forward(depth.edges)), laidFlat(post), depth.edges, Found.some);
    } else {
        return Below.init;
    }
}

void findsBelow(Turtle start, Lie lie, ref const Land land, ref const Risen risen) {
    Below below = belowOf(start, lie);
    if (below.found == Found.some && !isHollowed(below.ground, risen, *land.worlds)) {
        caves.Memo memo;
        caves.Bed bed = caves.Bed.ofGround(&land.root, risen, &memo);
        finds(below.ground, below.corner, below.depth, bed, land.worlds.finds);
    }
}

bool isUnderWell(Turtle end, double height, KindTag stacks) {
    Depth depth = wholeDepthOf(height, end.edgeCells(), SHELTER_SLACK);
    if (depth.found == Found.some && depth.edges > 0) {
        Turtle post = upwardFrom(end);
        Turtle top = post.forward(depth.edges);
        return post.openPen().rise() > UPRIGHT_ELEVATION && fabs(top.openPen().height()) < SHELTER_SLACK && laidFlat(top).probeRising() == stacks;
    } else {
        return false;
    }
}

void underground(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle start = Turtle(api, site);
    if (isUndergroundOf(start, *risen)) {
        undergroundOf(api, site, risen, data, Pass.paint);
    }
    if (isDropGround(*risen) && isInDropColumn(start, *risen) && isInDropColumn(start.forward(1), *risen)) {
        start.paint(Material.none, boxOf(DROP_HOLE, DROP_HOLE, Span(0, start.edgeCells() - 1)));
    }
}

void undergroundLamps(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    if (isUndergroundOf(Turtle(api, site), *risen)) {
        undergroundOf(api, site, risen, data, Pass.lamps);
    }
}

bool isUndergroundOf(Turtle start, ref const Risen risen) {
    return risen.tag != escher.ESCHER_TAG && !(isDropGround(risen) && (isInDropColumn(start, risen) || isInDropColumn(start.forward(1), risen)));
}

bool isDropGround(ref const Risen risen) {
    return risen.hasRisen && (risen.tag == escher.ESCHER_TAG || risen.tag == BACKROOMS_TAG);
}

Turtle dropColumnFrom(Turtle at, ref const Risen risen) {
    Turtle up = upwardFrom(Turtle(at.api, risen.foot));
    if (risen.tag == escher.ESCHER_TAG) {
        return up;
    } else {
        return reversed(up);
    }
}

bool isInDropColumn(Turtle at, ref const Risen risen) {
    Turtle column = dropColumnFrom(at, risen);
    ulong vertex = at.probeHash(SitePart.vertex);
    uint level = 0;
    while (level <= ESCHER_DROP && column.forward(level).probeHash(SitePart.vertex) != vertex) {
        level += 1;
    }
    return level <= ESCHER_DROP;
}

void trunkMark(Turtle start, Lie lie, Pass pass, ref const Fixtures fixtures) {
    WellSegment segment = wellSegmentOf(start, lie);
    if (segment.found == Found.some && isTrunkMouth(segment.mouth) && isTrunkLevel(segment.mouth, segment.above + 1)) {
        Turtle top = flightAt(segment.mouth).frame.forward(segment.above);
        int over = top.edgeCells() - 2;
        layLamp(top, pass, fixtures.watchLamp, boxOf(MARK_ACROSS, MARK_ACROSS, at(over)), Cover.over);
    }
}

void mouthMark(Turtle start, Lie lie, ref const Fixtures fixtures) {
    MouthAbove mouth = mouthAbove(start, lie);
    if (mouth.found == Found.some && isTrunkMouth(mouth.up)) {
        Turtle up = reversed(flightAt(reversed(mouth.up)).frame);
        int top = cast(int) ceil(mouth.up.probeRelief()) + POST_HEIGHT;
        up.paint(fixtures.cairn, boxOf(MARK_ACROSS, POST_ALONG, Span(0, top - 1)));
        up.paint(fixtures.watchLamp, boxOf(MARK_ACROSS, POST_ALONG, at(top)));
    }
}

bool isByHangingGround(Turtle end) {
    Drawing pen = end.openPen();
    return pen.relief() == 0 && pen.overLand() > -HANGING_CLEAR;
}

bool isMazeVertex(Turtle ground) {
    return ground.probeRising() == lattice.MAZE_TAG && isWellGround(ground.probeRelief());
}

void mazeShaft(Turtle start, Lie lie, ref const Worlds worlds) {
    Below below = belowOf(start, lie);
    if (below.found == Found.some && below.depth < worlds.tuning.mazeEdges && isMazeVertex(below.ground)) {
        Turtle line = settled(below.ground.pitchUp()).forward(-below.depth);
        int cells = line.edgeCells();
        int top = lowerOf(surfaceCell(below.ground.probeRelief()) + below.depth * cells + 1, -1);
        line.paint(Material.none, boxOf(centered(SHAFT_HALF), centered(SHAFT_HALF), Span(-cells, top)));
        line.paint(worlds.fixtures.ladder, boxOf(at(0), at(0), Span(-cells, top)));
    }
    MouthAbove mouth = mouthAbove(start, lie);
    if (mouth.found == Found.some && isMazeVertex(mouth.up.pitchDown())) {
        Turtle line = settled(mouth.up);
        int surface = surfaceCell(mouth.up.probeRelief());
        if (surface >= 0) {
            Span through = Span(0, surface + STAIR_HEADROOM);
            line.paint(Material.none, boxOf(centered(SHAFT_HALF), centered(SHAFT_HALF), through));
            line.paint(worlds.fixtures.ladder, boxOf(at(0), at(0), Span(0, surface + 1)));
            Span rim = centered(SHAFT_HALF + 1);
            foreach (box; rimBoxes(rim, rim, Span(0, surface + 1))) {
                line.paint(worlds.fixtures.cairn, box);
            }
            foreach (x; [rim.low, rim.high]) {
                line.paint(worlds.fixtures.watchLamp, boxOf(at(x), at(x), at(surface + 2)));
            }
        }
    }
}

void undergroundOf(const(Api)* api, Site site, const(Risen)* risen, const(void)* data, Pass pass) {
    const(Land)* land = &dataOf!Land(data);
    const(Worlds)* worlds = land.worlds;
    Turtle start = Turtle(api, site);
    Lie lie = lieOf(start);
    double abyss = abyssUnder(*risen, *worlds);
    KindTag stacks = KindTag.of(worlds.library.stacks.tag);
    if (!worlds.library.isIn(*risen)) {
        if (!isByHangingGround(start) && !isByHangingGround(start.forward(1))) {
            voidOf(start, lie, abyss, worlds.voids.world, pass);
        }
        trunkMark(start, lie, pass, worlds.fixtures);
        final switch (pass) {
            case Pass.paint:
                tile(api, site, risen, &land.root);
                mouthMark(start, lie, worlds.fixtures);
                findsBelow(start, lie, *land, *risen);
                break;
            case Pass.lamps:
                break;
        }
    } else if (!isUnderWell(start, lie.near, stacks) && !isUnderWell(backOf(start), lie.far, stacks)) {
        voidOf(start, lie, abyss, worlds.library.under, pass);
    }
    ruins(start, pass, *worlds);
    temples(start, pass, *worlds);
    if (!risen.hasRisen) {
        final switch (pass) {
            case Pass.paint:
                mazeShaft(start, lie, *worlds);
                shelterAlong(start, lie, *land);
                trailAlong(start, lie, *land);
                standingAt(start, lie, *land);
                break;
            case Pass.lamps:
                break;
        }
    }
}

enum Darkness : ubyte {
    open,
    sealed,
}

enum GroundCrust : ubyte {
    none,
    risen,
}

struct GroundRule {
    Named tag;
    Darkness under;
    GroundCrust crust;
}

struct GroundRules {
    List!(GroundRule, MOST_GROUND_RULES) grounds;
}

double darknessDepth(Darkness under) {
    final switch (under) {
        case Darkness.open:
            return caveTables.OPEN_UNDER;
        case Darkness.sealed:
            return caveTables.SEALED_UNDER;
    }
}

struct RisenLibrary {
    Named ground;
    Named stacks;
    Named under;

    bool isIn(ref const Risen risen) const {
        return risen.tag == KindTag.of(ground.tag);
    }
}

struct VoidLayer {
    double until;
    Text look;
    double loadRadius;
    Text title;
}

struct BottomLayer {
    double within;
    Text look;
    double loadRadius;
}

struct Voids {
    Named world;
    List!(VoidLayer, MOST_VOID_LAYERS) layers;
    List!(BottomLayer, MOST_VOID_LAYERS) overBottom;
}
