module plugins.worlds.underground;

import core.stdc.math : ceil, fabs, floor;
import contract.api : Api, dataOf;
import contract.binding : List, Named, Text;
import contract.grounds : Risen;
import contract.material : Material;
import contract.site : Box, Site, SitePart, Span;
import contract.tags : KindTag, RoomTag, tagNamed;
import blocks = plugins.blocks.blocks;
import plugins.blocks.subway : subwayRoomAt;
import caves = plugins.caves.graph;
import plugins.caves.routes : Entry, clearEntryAt, routeToDrain;
import caveTables = plugins.caves.tables;
import plugins.caves.tiles : layCaves, tile;
import plugins.connector.connector : Connection;
import escher = plugins.escher.escher;
import plugins.horospheres.horospheres : BACKROOMS_TAG, CITY_TAG;
import plugins.lattice.bookvoid : bookLamps, bookVoid;
import lattice = plugins.lattice.lattice;
import plugins.lattice.maze : hangMaze;
import plugins.lattice.regions : Memo;
import plugins.lattice.weave : Rule;
import plugins.rooms.rooms : SHAFT;
import plugins.turtle.turtle : Found, Lie, MouthAbove, Turtle, UPRIGHT_ELEVATION, WellSegment, backOf, boxOf, flightAt, isTrunkLevel, isTrunkMouth, lieOf, mouthAbove, nearEndOf, upwardFrom, wellSegmentOf;
import plugins.worlds.finds : findRoomOf, finds, ruins;
import plugins.worlds.homesteads : SHELTER_SLACK, homesteadRoom, shelterAlong, standingAt;
import plugins.worlds.temples : isInTemple, temples;
import plugins.worlds.trails : trailAlong;
import plugins.worlds.tuning : Fixtures, Land, Pass, Tuning, Worlds;

enum int POST_HEIGHT = 2;
enum Span MARK_ACROSS = Span(-caveTables.LANDING_HALF, -caveTables.LANDING_HALF);
enum Span POST_ALONG = Span(caveTables.LANDING_HALF - 1, caveTables.LANDING_HALF - 1);
enum uint ESCHER_DROP = 3;
enum Span DROP_HOLE = Span(-SHAFT - 1, SHAFT);
enum uint MOST_ROUTE_TRIES = 300;
enum double ROUTE_CRUST = 4.5;
enum size_t MOST_VOID_LAYERS = 8;
enum size_t MOST_GROUND_RULES = 16;
enum uint LIBRARY_TAG = tagNamed("library:library");
enum uint STACKS_TAG = tagNamed("library:stacks");
enum uint NO_VOID = tagNamed("");
enum uint REGIONS_TAG = tagNamed("lattice:regions");
enum uint BOTTOM_ROCK_AREA = tagNamed("worlds:bottom-rock-area");
enum uint TEMPLE_AREA = tagNamed("worlds:temple-area");
enum double BOTTOM_ROCK_EDGES = 1;

void sink(const(Api)* api, ref const Land land) {
    const(Worlds)* worlds = land.worlds;
    const(Tuning)* tuning = &worlds.tuning;
    api.crust(api, KindTag.init, tuning.rootCrust);
    api.thinCrust(api, KindTag.init, tuning.rootThinCrust);
    api.abyss(api, KindTag.init, tuning.rootAbyss);
    api.tileEdges(api, &underground, &land, Land.sizeof);
    api.lampEdges(api, &undergroundLamps, &land, Land.sizeof);
    api.edgeCeiling(api, caveTables.SURFACE_BAND);
    api.ports(api, worlds.caves.tuning.portOdds);
    layCaves(api, worlds.caves, KindTag.init, caveTables.OPEN_UNDER);
    const(GroundRule)[] rules = worlds.grounds.grounds.slice();
    foreach (ref rule; rules) {
        layCaves(api, worlds.caves, KindTag.of(rule.tag.tag), darknessDepth(rule.under));
    }
    deepen(api, KindTag.init, *worlds);
    foreach (ref rule; rules) {
        final switch (rule.crust) {
            case GroundCrust.none:
                break;
            case GroundCrust.risen:
                api.crust(api, KindTag.of(rule.tag.tag), tuning.risenCrust);
                api.abyss(api, KindTag.of(rule.tag.tag), tuning.risenAbyss);
                deepen(api, KindTag.of(rule.tag.tag), *worlds);
                break;
        }
    }
    api.crust(api, KindTag.of(LIBRARY_TAG), tuning.libraryCrust);
    api.crust(api, KindTag.of(STACKS_TAG), tuning.libraryCrust);
    api.abyss(api, KindTag.of(LIBRARY_TAG), tuning.libraryAbyss);
    lattice.deepen(api, KindTag.of(LIBRARY_TAG), worlds.lattice);
    hangMaze(api, KindTag.of(lattice.MAZE_TAG));
}

void deepen(const(Api)* api, KindTag ground, ref const Worlds worlds) {
    double from = 0;
    foreach (ref layer; worlds.voids.layers.slice()) {
        if (layer.look.text.length > 0) {
            api.underCrust(api, ground, layer.look.text, from, layer.loadRadius);
        }
        from = layer.until;
    }
}

RoomTag undergroundRoom(const(Api)* api, Site edge, const(Risen)* risen, const(void)* data) {
    const(Land)* land = &dataOf!Land(data);
    const(Worlds)* worlds = land.worlds;
    Turtle start = Turtle(api, edge);
    Turtle at = nearEndOf(start);
    RoomTag subway;
    if (risen.tag == KindTag.of(CITY_TAG)) {
        const(blocks.Blocks)* city = &worlds.horospheres.city;
        blocks.Root root = blocks.risenRootAt(Turtle(api, risen.foot), *risen, risen.tag.value, Connection.rolled(&city.connector), city);
        subway = subwayRoomAt(at, root);
    }
    if (risen.tag == KindTag.of(escher.ESCHER_TAG)) {
        return escher.roomAt(start, *risen, escher.Root(0, &worlds.escher));
    } else if (risen.tag == KindTag.of(LIBRARY_TAG)) {
        return RoomTag.init;
    } else if (subway.exists) {
        return subway;
    } else {
        double cells = at.edgeCells();
        double height = at.openPen().height() + upwardFrom(at).probeSpot().z;
        Lie lie = lieOf(start);
        Below below = belowOf(start, lie);
        RoomTag found;
        if (below.found == Found.some) {
            caves.Memo memo;
            caves.Bed bed = caves.Bed.ofGround(&land.root, *risen, &memo);
            found = findRoomOf(below.ground, below.corner, below.depth, bed, worlds.finds);
        }
        if (!found.exists && !risen.hasRisen) {
            found = homesteadRoom(start, lie, *land);
        }
        if (found.exists) {
            return found;
        } else if (!risen.hasRisen && isInTemple(at, *worlds)) {
            return RoomTag.of(TEMPLE_AREA);
        } else if (height < BOTTOM_ROCK_EDGES * cells - at.probeBottom() * cells) {
            return RoomTag.of(BOTTOM_ROCK_AREA);
        } else if (height < -at.probeCrust() * cells && worlds.voids.world.tag == REGIONS_TAG) {
            Memo memo;
            Rule rule = lattice.regionalRule(abyssUnder(*risen, worlds.tuning), &worlds.lattice, &memo);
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

double abyssUnder(ref const Risen risen, ref const Tuning tuning) {
    if (risen.tag == KindTag.of(LIBRARY_TAG)) {
        return tuning.libraryAbyss;
    } else if (risen.hasRisen) {
        return tuning.risenAbyss;
    } else {
        return tuning.rootAbyss;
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
        return belowPost(start.pitchUp().pitchUp(), lie.near, edge);
    } else if (fabs(lie.near - lie.far + edge) < SHELTER_SLACK) {
        return belowPost(start.forward(1), lie.far, edge);
    } else {
        return Below.init;
    }
}

Below belowPost(Turtle post, double height, double edge) {
    double levels = -height / edge;
    int depth = cast(int) floor(levels + 0.5);
    if (depth >= 0 && fabs(levels - depth) * edge < SHELTER_SLACK) {
        return Below(post.forward(depth).rollLeft().pitchDown(), post.rollLeft().pitchDown(), depth, Found.some);
    } else {
        return Below.init;
    }
}

void findsBelow(Turtle start, Lie lie, ref const Land land, ref const Risen risen) {
    Below below = belowOf(start, lie);
    if (below.found == Found.some) {
        caves.Memo memo;
        caves.Bed bed = caves.Bed.ofGround(&land.root, risen, &memo);
        finds(below.ground, below.corner, below.depth, bed, land.worlds.finds);
        ruins(below.ground, below.corner, below.depth, land.worlds.finds);
    }
}

bool isUnderWell(Turtle end, double height) {
    double edge = end.edgeCells();
    double levels = -height / edge;
    int depth = cast(int) floor(levels + 0.5);
    if (depth > 0 && fabs(levels - depth) * edge < SHELTER_SLACK) {
        Turtle post = upwardFrom(end);
        Turtle top = post.forward(depth);
        return post.openPen().rise() > UPRIGHT_ELEVATION && fabs(top.openPen().height()) < SHELTER_SLACK && top.rollLeft().pitchDown().probeRising() == KindTag.of(STACKS_TAG);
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
    return risen.tag != KindTag.of(escher.ESCHER_TAG) && !(isDropGround(risen) && (isInDropColumn(start, risen) || isInDropColumn(start.forward(1), risen)));
}

bool isDropGround(ref const Risen risen) {
    return risen.hasRisen && (risen.tag == KindTag.of(escher.ESCHER_TAG) || risen.tag == KindTag.of(BACKROOMS_TAG));
}

Turtle dropColumnFrom(Turtle at, ref const Risen risen) {
    Turtle up = upwardFrom(Turtle(at.api, risen.foot));
    if (risen.tag == KindTag.of(escher.ESCHER_TAG)) {
        return up;
    } else {
        return up.pitchUp().pitchUp();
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
        Box lamp = boxOf(MARK_ACROSS, MARK_ACROSS, Span(over, over));
        final switch (pass) {
            case Pass.paint:
                top.paint(fixtures.watchLamp, lamp);
                break;
            case Pass.lamps:
                top.emit(fixtures.watchLamp, lamp);
                break;
        }
    }
}

void mouthMark(Turtle start, Lie lie, ref const Fixtures fixtures) {
    MouthAbove mouth = mouthAbove(start, lie);
    if (mouth.found == Found.some && isTrunkMouth(mouth.up)) {
        Turtle up = flightAt(mouth.up.pitchUp().pitchUp()).frame.pitchUp().pitchUp();
        int top = cast(int) ceil(mouth.up.probeRelief()) + POST_HEIGHT;
        up.paint(fixtures.cairn, boxOf(MARK_ACROSS, POST_ALONG, Span(0, top - 1)));
        up.paint(fixtures.watchLamp, boxOf(MARK_ACROSS, POST_ALONG, Span(top, top)));
    }
}

void undergroundOf(const(Api)* api, Site site, const(Risen)* risen, const(void)* data, Pass pass) {
    const(Land)* land = &dataOf!Land(data);
    const(Worlds)* worlds = land.worlds;
    Turtle start = Turtle(api, site);
    Lie lie = lieOf(start);
    double abyss = abyssUnder(*risen, worlds.tuning);
    if (risen.tag != KindTag.of(LIBRARY_TAG)) {
        voidOf(start, lie, abyss, worlds.voids.world, pass);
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
    } else if (!isUnderWell(start, lie.near) && !isUnderWell(backOf(start), lie.far)) {
        final switch (pass) {
            case Pass.paint:
                bookVoid(start, lie, worlds.tuning.shelfLayer, abyss, worlds.lattice);
                break;
            case Pass.lamps:
                bookLamps(start, lie, worlds.tuning.shelfLayer, abyss, worlds.lattice);
                break;
        }
    }
    if (!risen.hasRisen) {
        temples(start, pass, *worlds);
        final switch (pass) {
            case Pass.paint:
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

struct VoidLayer {
    double until;
    Text look;
    double loadRadius;
    Text title;
}

struct Voids {
    Named world;
    List!(VoidLayer, MOST_VOID_LAYERS) layers;
}
