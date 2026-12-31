module plugins.worlds.underground;

import core.stdc.math : ceil, fabs;
import common.material : Material;
import common.worldgen.api : Api, Declare, dataOf;
import common.worldgen.grounds : LookBelow = Below, Risen, Thickness, VoidWorld;
import common.worldgen.site : Cover, Site, SitePart, Span;
import common.worldgen.tags : KindTag, RoomTag;
import plugins.backrooms.layout : PIT_ASIDE;
import plugins.backrooms.rooms : SHAFT;
import blocks = plugins.blocks.blocks;
import plugins.blocks.service : Service, belowRoomAt, serviceAt;
import caves = plugins.caves.graph;
import caveTables = plugins.caves.tables;
import plugins.caves.tiles : layCaves, tileAlong;
import plugins.connector.connector : Connection;
import escher = plugins.escher.escher;
import plugins.grounds.tags : BACKROOMS, CITY;
import lattice = plugins.lattice.lattice;
import plugins.lattice.maze : hangMaze;
import plugins.lattice.regions : Memo;
import plugins.lattice.tags : MAZE;
import plugins.lattice.weave : MOST_STRAND, Rule;
import plugins.library.library : endlessLook;
import plugins.library.tags : LIBRARY, STACKS;
import plugins.turtle.turtle : Depth, Drawing, Found, Lie, MouthAbove, Pass, STAIR_HEADROOM, Turtle, UPRIGHT_ELEVATION, WellSegment, at, backOf, boxOf, centered, flightAt, isTrunkLevel, isTrunkMouth, isWellGround, laidFlat, layLamp, lieOf, lowerOf, mouthAbove, nearEndOf, probeFoot, reversed, rimBoxes, settled, surfaceCell, upwardFrom, wellSegmentOf, wholeDepthOf;
import plugins.worlds.finds : Find, Housed, SHAFT_WIDE, Shaft, findRoomOf, finds, housedUnder, shaftOver;
import plugins.worlds.homesteads : SHELTER_SLACK, homesteadRoom, shelterAlong, standingAt;
import plugins.worlds.layers : BOTTOM_LAYERS, Darkness, GROUND_RULES, GroundCrust, GroundRule, VOID_LAYERS, voidLook;
import plugins.worlds.ruins : isInRuin, ruins;
import plugins.worlds.tags : BOTTOM_ROCK_AREA, DEEP_VOID, RUIN_AREA, TEMPLE_AREA;
import plugins.worlds.temples : isInTemple, temples;
import plugins.worlds.trails : trailAlong;
import plugins.worlds.tuning : Fixtures, Land, Tuning, Worlds;

enum int POST_HEIGHT = 2;
enum Span MARK_ACROSS = at(-caveTables.LANDING_HALF);
enum Span POST_ALONG = at(caveTables.LANDING_HALF - 1);
enum uint ESCHER_DROP = 3;
enum Span DROP_HOLE = Span(-SHAFT - 1, SHAFT);
enum double BOTTOM_ROCK_EDGES = 1;
enum int SHAFT_HALF = 2;
enum double HANGING_CLEAR = 40;
enum double ALOFT_MARGIN = 0.5;
enum double VOID_MARGIN = 1;

void sink(const(Declare)* declare, ref const Land land) {
    const(Worlds)* worlds = land.worlds;
    const(Tuning)* tuning = &worlds.tuning;
    declare.crust(declare, KindTag.init, Thickness.thick, tuning.rootCrust);
    declare.crust(declare, KindTag.init, Thickness.thin, tuning.rootThinCrust);
    declare.abyss(declare, KindTag.init, tuning.rootAbyss);
    declare.tileEdges(declare, &underground, &land, Land.sizeof);
    declare.lampEdges(declare, &undergroundLamps, &land, Land.sizeof);
    declare.edgeCeiling(declare, caveTables.SURFACE_BAND);
    declare.ports(declare, worlds.built.caves.tuning.portOdds);
    layCaves(declare, *worlds.built.caves, KindTag.init, caveTables.OPEN_UNDER);
    deepen(declare, KindTag.init);
    foreach (ref rule; GROUND_RULES) {
        if (declare.probeKind(declare, rule.tag)) {
            sinkGround(declare, rule, *worlds);
        }
    }
    if (declare.probeKind(declare, LIBRARY)) {
        declare.crust(declare, LIBRARY, Thickness.thick, tuning.libraryCrust);
        declare.crust(declare, STACKS, Thickness.thick, tuning.libraryCrust);
        declare.abyss(declare, LIBRARY, tuning.libraryAbyss);
        declare.under(declare, LIBRARY, endlessLook(), LookBelow.crust, 0, worlds.built.lattice.tuning.loadRadius);
    }
    hangMaze(declare, MAZE, tuning.rootAbyss - tuning.mazeEdges);
}

void sinkGround(const(Declare)* declare, GroundRule rule, ref const Worlds worlds) {
    layCaves(declare, *worlds.built.caves, rule.tag, darknessDepth(rule.under));
    final switch (rule.crust) {
        case GroundCrust.none:
            break;
        case GroundCrust.risen:
            declare.crust(declare, rule.tag, Thickness.thick, worlds.tuning.risenCrust);
            declare.abyss(declare, rule.tag, worlds.tuning.risenAbyss);
            deepen(declare, rule.tag);
            break;
    }
}

void deepen(const(Declare)* declare, KindTag ground) {
    double from = 0;
    foreach (ref layer; VOID_LAYERS) {
        declare.under(declare, ground, voidLook(layer.tag), LookBelow.crust, from, layer.loadRadius);
        from = layer.until;
    }
    foreach (ref layer; BOTTOM_LAYERS) {
        declare.under(declare, ground, voidLook(DEEP_VOID), LookBelow.withinBottom, layer.within, layer.loadRadius);
    }
}

blocks.Root cityRootOf(const(Api)* api, ref const Risen risen, ref const Worlds worlds) {
    const(blocks.Blocks)* city = worlds.groundTables.city;
    if (risen.hasRisen) {
        return blocks.risenRootAt(Turtle(api, risen.foot), risen, risen.tag, Connection.rolled(&city.connector), city);
    } else {
        return blocks.rootless(Connection.rolled(&city.connector), city);
    }
}

bool isHollowed(Turtle ground, ref const Risen risen, ref const Worlds worlds) {
    if (risen.tag != CITY) {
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
        return TEMPLE_AREA;
    } else if (isInRuin(at, worlds)) {
        return RUIN_AREA;
    } else if (heightOf(at) < (BOTTOM_ROCK_EDGES - at.probeBottom()) * at.edgeCells()) {
        return BOTTOM_ROCK_AREA;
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
    if (risen.tag == CITY) {
        blocks.Root root = cityRootOf(api, *risen, *worlds);
        subway = belowRoomAt(at, root);
    }
    if (risen.tag == escher.ESCHER) {
        return escher.roomAt(start, *risen, escher.Root(0, worlds.built.escher));
    } else if (risen.tag == LIBRARY) {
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
        } else if (heightOf(at) < -at.probeCrust() * at.edgeCells()) {
            Memo memo;
            Rule rule = lattice.regionalRule(abyssUnder(*risen, *worlds), 0, worlds.built.lattice, &memo);
            return lattice.regionRoomAt(at, rule);
        } else {
            return RoomTag.init;
        }
    }
}

double abyssUnder(ref const Risen risen, ref const Worlds worlds) {
    if (risen.tag == LIBRARY) {
        return worlds.tuning.libraryAbyss;
    } else if (risen.hasRisen) {
        return worlds.tuning.risenAbyss;
    } else {
        return worlds.tuning.rootAbyss;
    }
}

void voidOf(Turtle start, Lie lie, double abyss, const(VoidWorld)* world, Pass pass) {
    final switch (pass) {
        case Pass.paint:
            start.api.paintVoid(start.api, world, start.site, lie.near, lie.far, abyss);
            break;
        case Pass.lamps:
            start.api.emitVoid(start.api, world, start.site, lie.near, lie.far, abyss);
            break;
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

bool isUnderWell(Turtle end, double height) {
    Depth depth = wholeDepthOf(height, end.edgeCells(), SHELTER_SLACK);
    if (depth.found == Found.some && depth.edges > 0) {
        Turtle post = upwardFrom(end);
        Turtle top = post.forward(depth.edges);
        return post.openPen().rise() > UPRIGHT_ELEVATION && fabs(top.openPen().height()) < SHELTER_SLACK && laidFlat(top).probeRising() == STACKS;
    } else {
        return false;
    }
}

void underground(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle start = Turtle(api, site);
    Dropping dropping = droppingAlong(start, *risen);
    if (risen.tag != escher.ESCHER && !dropping.near && !dropping.far) {
        undergroundOf(start, risen, data, Pass.paint);
    }
    if (dropping.near && dropping.far) {
        start.paint(Material.none, boxOf(DROP_HOLE, DROP_HOLE, Span(0, start.edgeCells() - 1)));
    }
    dropLadders(start, dropping, *risen, dataOf!Land(data).worlds.fixtures.ladder);
}

void dropLadders(Turtle start, Dropping dropping, ref const Risen risen, Material ladder) {
    int cells = start.edgeCells();
    if (dropping.near && dropping.far) {
        cornerLadders(start, ladder, Span(0, cells - 1));
    } else if (risen.tag == escher.ESCHER && isEdgeUnder(start, risen)) {
        cornerLadders(start, ladder, Span(0, -escher.FLOOR - 2));
    } else if (risen.tag == escher.ESCHER && isEdgeUnder(backOf(start), risen)) {
        cornerLadders(start, ladder, Span(cells + escher.FLOOR + 1, cells - 1));
    }
}

bool isEdgeUnder(Turtle start, ref const Risen risen) {
    Turtle under = upwardFrom(Turtle(start.api, risen.foot)).forward(-1);
    return probeFoot(start, risen) && start.forward(1).probeHash(SitePart.vertex) == under.probeHash(SitePart.vertex);
}

void cornerLadders(Turtle line, Material ladder, Span along) {
    foreach (x; [DROP_HOLE.low, DROP_HOLE.high]) {
        foreach (y; [DROP_HOLE.low, DROP_HOLE.high]) {
            line.paint(ladder, boxOf(at(x), at(y), along));
        }
    }
}

void undergroundLamps(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle start = Turtle(api, site);
    Dropping dropping = droppingAlong(start, *risen);
    if (risen.tag != escher.ESCHER && !dropping.near && !dropping.far) {
        undergroundOf(start, risen, data, Pass.lamps);
    }
}

struct Dropping {
    bool near;
    bool far;
}

Dropping droppingAlong(Turtle start, ref const Risen risen) {
    if (isDropGround(risen)) {
        Turtle column = dropColumnFrom(start, risen);
        return Dropping(isInDropColumn(start, column), isInDropColumn(start.forward(1), column));
    } else {
        return Dropping.init;
    }
}

bool isDropGround(ref const Risen risen) {
    return risen.hasRisen && (risen.tag == escher.ESCHER || risen.tag == BACKROOMS);
}

Turtle dropColumnFrom(Turtle at, ref const Risen risen) {
    Turtle foot = Turtle(at.api, risen.foot);
    if (risen.tag == escher.ESCHER) {
        return upwardFrom(foot);
    } else {
        return reversed(upwardFrom(foot.forward(PIT_ASIDE)));
    }
}

bool isInDropColumn(Turtle at, Turtle column) {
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
    return ground.probeRising() == MAZE && isWellGround(ground.probeRelief());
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
            line.paint(Material.none, boxOf(centered(SHAFT_HALF), centered(SHAFT_HALF), Span(0, surface + STAIR_HEADROOM)));
            line.paint(worlds.fixtures.ladder, boxOf(at(0), at(0), Span(0, surface + 1)));
            rimmed(line, centered(SHAFT_HALF + 1), surface, worlds.fixtures);
        }
    }
}

void rimmed(Turtle line, Span rim, int surface, ref const Fixtures fixtures) {
    foreach (box; rimBoxes(rim, rim, Span(0, surface + 1))) {
        line.paint(fixtures.cairn, box);
    }
    foreach (x; [rim.low, rim.high]) {
        line.paint(fixtures.watchLamp, boxOf(at(x), at(x), at(surface + 2)));
    }
}

void bunkerHatch(Turtle start, Lie lie, ref const Land land) {
    MouthAbove mouth = mouthAbove(start, lie);
    if (mouth.found == Found.some) {
        caves.Memo memo;
        caves.Bed bed = caves.Bed.ofSurface(&land.root, &memo);
        Housed housed = housedUnder(mouth.up.pitchDown(), bed, land.worlds.finds);
        int surface = surfaceCell(mouth.up.probeRelief());
        if (housed.find == Find.bunker && surface >= 0) {
            Shaft shaft = shaftOver(mouth.up, housed.placed.level);
            shaft.lay(Span(0, surface + 1), land.worlds.fixtures.ladder);
            shaft.line.paint(Material.none, boxOf(centered(SHAFT_WIDE), centered(SHAFT_WIDE), Span(surface + 2, surface + STAIR_HEADROOM)));
            rimmed(shaft.line, centered(SHAFT_WIDE + 1), surface, land.worlds.fixtures);
        }
    }
}

bool isAloft(Lie lie) {
    return lie.near > caveTables.SURFACE_BAND + ALOFT_MARGIN && lie.far > caveTables.SURFACE_BAND + ALOFT_MARGIN;
}

bool mayHoldVoid(Turtle end, double height) {
    double reach = end.edgeCells() + MOST_STRAND + VOID_MARGIN;
    return height < reach && height + end.probeCrust() * end.edgeCells() < reach;
}

bool isVoidAlong(Turtle start, Lie lie) {
    return mayHoldVoid(start, lie.near) || mayHoldVoid(start.forward(1), lie.far);
}

void undergroundOf(Turtle start, const(Risen)* risen, const(void)* data, Pass pass) {
    const(Land)* land = &dataOf!Land(data);
    const(Worlds)* worlds = land.worlds;
    Lie lie = lieOf(start);
    double abyss = abyssUnder(*risen, *worlds);
    if (risen.tag == LIBRARY) {
        if (!isUnderWell(start, lie.near) && !isUnderWell(backOf(start), lie.far)) {
            voidOf(start, lie, abyss, &worlds.voids.books, pass);
        }
        ruins(start, pass, *worlds);
        temples(start, pass, *worlds);
    } else {
        if (isVoidAlong(start, lie) && !isByHangingGround(start) && !isByHangingGround(start.forward(1))) {
            voidOf(start, lie, abyss, &worlds.voids.regions, pass);
        }
        if (!isAloft(lie)) {
            nearGroundOf(start, lie, risen, *land, pass);
        }
    }
}

void nearGroundOf(Turtle start, Lie lie, const(Risen)* risen, ref const Land land, Pass pass) {
    const(Worlds)* worlds = land.worlds;
    trunkMark(start, lie, pass, worlds.fixtures);
    if (pass == Pass.paint) {
        tileAlong(start, lie, risen, &land.root);
        mouthMark(start, lie, worlds.fixtures);
        findsBelow(start, lie, land, *risen);
    }
    ruins(start, pass, *worlds);
    temples(start, pass, *worlds);
    if (pass == Pass.paint && !risen.hasRisen) {
        mazeShaft(start, lie, *worlds);
        bunkerHatch(start, lie, land);
        shelterAlong(start, lie, land);
        trailAlong(start, lie, land);
        standingAt(start, lie, land);
    }
}

double darknessDepth(Darkness under) {
    final switch (under) {
        case Darkness.open:
            return caveTables.OPEN_UNDER;
        case Darkness.sealed:
            return caveTables.SEALED_UNDER;
    }
}
