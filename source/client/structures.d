module client.structures;

import core.stdc.math : asin, asinh, atan2, cos, cosh, fabsf, sin, sinh, sqrt;
import core.stdc.string : memcpy, strlen;
import base.array : Array;
import base.clock : Allowance, Deadline, nowMilliseconds;
import base.hashmap : HashMap, Present;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : RADIANS_PER_DEGREE, clamped, higherOf;
import base.parallel : Executor;
import base.splitmix : SplitMix, unitOf;
import base.stdio : snprintf;
import base.vector3 : Vec3;
import client.calls : FootCall, PortCall, RoomCall, SowCall, TileCall, TileCalls;
import client.hosting : ACROSS, AHEAD, BAD_BOX_DRAW, BAD_PEN_DRAW, BOUNDED_ZONE, MESSAGE_CAPACITY, ONLY_LAMPS_EMIT, ONLY_ROOMS_RETRACE, ONLY_WORLD_FLATTENS, ONLY_WORLD_GIVES_KINDS, ONLY_WORLD_OPENS, ONLY_WORLD_ROOTS, ONLY_WORLD_SETS_LOAD_RADIUS, ONLY_WORLD_SETS_LOOK, ONLY_WORLD_SHAPES_GROUND, ONLY_WORLD_SHELLS, ONLY_WORLD_SOWS, ONLY_WORLD_TILES_EDGES, ONLY_WORLD_TILES_GROUND, ONLY_WORLD_TILES_VERTICES, ONLY_WORLD_TURNS_GRAVITY, PenFrame, RULE_CANNOT_ROLL, Refusing, SiteSpot, UNBOUNDED_PAINT, UP, boxRefusal, boxSectionOf, cellBoxOf, cellLengthOf, columnOf, crustAt, engineRhythm, ensureRisingTag, isComplete, isLeastAround, passed, penCrust, probeBottom, probeCrust, probePort, probeRelief, refused, sharedApi, siteSpotOf, startOf;
import client.plugins : Found, Worlds;
import client.sowing : hasRolledVertex, probeSown, probeSownBy, visitRolledVertices;
import client.tilepaint : TileSpan, isTiledBy, visitTilesAt;
import client.tilework : Blocking, TileWork;
import common.graph : Graph, NodeId;
import common.look : Look, lookNamed;
import common.node : ChunkLayout;
import common.position : Position;
import common.view : GraphView;
import common.worldgen.blueprint : Below, BlueprintBuilder, BuilderPhase, CellBox, Cover, PLACER, PaintOwner, PaintResult, Rhythm, SiteLine, Spin, Turning, Under, ZoneTurn;
import common.worldgen.climate : Climate, Land, coverOf, ensureCubeClimate, soilOf;
import common.worldgen.climatehere : ensureBottomAt, ensureClimateHere, ensureUndersideAt;
import common.worldgen.generation : StructureWorld;
import common.worldgen.gravity : columnGravityShare, columnUp;
import common.worldgen.horospheres : ChunkPoint, Fill, GravityPull, Ground, Grounds, HorosphereId, HorosphereKind, Horospheres, LOWEST_RISE_EDGES, ROOT, Rise, Thickness, TileReach, chunkPointOf, dropGround, edgeOf, ensureGrounds, ensureHorospheresAt, ensurePlaneIn, ensureRise, openHorosphere;
import common.worldgen.measure : ensureColumnSite;
import common.worldgen.palette : dressNamed;
import common.worldgen.plane : Plane;
import common.worldgen.shell : MOST_SHELL_REGIONS, WorldShell, mazeLevelsOf, warpOctaves;
import common.worldgen.store : AheadPass, AheadStart, NodeMark, TileKey;
import common.worldgen.strokes : BoxSection, PlacedStroke, StrokeForm, placedBox, placedStroke;
import common.worldgen.structure : ClaimKey, ColumnSpot, PLACE_SLACK, RootedCorner, SiteFrame, anchorBits, calmAt, edgeCells, edgeLength, ensureClaimKey, ensureSiteHash, ensureSiteOrigin, forwarded, frameOf, isBeyond, moveToLevel, sideAxis, siteOf, sitePlacement, spreadCalm, turnSite;
import contract.api : Api, Structure;
import contract.grounds : Heights, HorosphereForm, KindId, PortRule, RisingKind, RoomEdge, Shell, ShellRegion, Sowing, Tile, Traced;
import contract.material : Material, Surface;
import contract.registry : Choices, Entered;
import contract.sights : Sight, SightKind;
import contract.site : Box, ColumnCell, ContractRhythm = Rhythm, Down, Extent, Pen, Repeat, Section, Site, SitePart, Span, Spot, Turn, Weight;
import contract.tags : KindTag, RoomTag;
import geometry.honeycomb : Corner, Face, faces, nodeToCorner;
import geometry.lorentz : Motion, Point, Vec4;

enum string UNKNOWN_LOOK = "names a look that no mod defines";
enum string PLAIN_LOOK = "base:sky";
enum string BOTTOM_UNDER_CRUST = "a ground's bottom lies below the whole of its crust: give the ground a crust first, thinner than the bottom is deep";
enum string NOT_AN_EDGE_CLAIM = "a site claims its vertex or face, not its edge";
enum string SPROUT_BEHIND = "a grown structure paints only beyond its site's corner, as seen from the world's start";
enum string SPROUT_CANNOT_PLACE = "a grown structure cannot place: what it places would run by depth, not where someone is, so grow it";
enum string SPROUT_CANNOT_ROLL = "a grown structure cannot roll: it runs when someone comes near, in any order, so decide from site:hash";
enum string SPROUT_CANNOT_CLAIM = "a grown structure cannot claim: it runs when someone comes near, in any order";
enum string SPROUT_CANNOT_ROUTE = "a grown structure cannot lay the route or the entrance: it runs when someone comes near, in any order";
enum string UNKNOWN_KIND = "unknown kind of horosphere";

struct StructureProblem {
    char[MESSAGE_CAPACITY] text = 0;

    bool isPresent() const {
        return text[0] != 0;
    }

    const(char)[] message() const return {
        size_t length = 0;
        while (length < text.length && text[length] != 0) {
            length += 1;
        }
        return text[0 .. length];
    }

    static StructureProblem fromMessage(const(char)[] name, const(char)* message) {
        StructureProblem problem;
        snprintf(problem.text.ptr, problem.text.length, "structure %.*s: %s", cast(int) name.length, name.ptr, message);
        return problem;
    }
}

struct QueuedStructure {
    SiteFrame site;
    Array!uint held;
    Array!ubyte data;
    Structure structure;
    uint key;
    uint author;
}

Array!ubyte copied(const(void)* data, size_t size) {
    Array!ubyte bytes;
    bytes.resize(size);
    if (size > 0) {
        memcpy(bytes.ptr, data, size);
    }
    return bytes;
}

struct KeptSight {
    Sight declared;
    Array!ubyte data;
    Array!ubyte title;
}

struct UncoveredTile {
    TileKey key;
    SiteFrame site;
    HorosphereId over;
    int segment;
    TileSpan span;
}

struct StructureHost {
    BlueprintBuilder builder;
    Array!(Array!QueuedStructure) queue;
    HashMap!(NodeId, Array!QueuedStructure) sprouts;
    uint waiting;
    uint grownByThis;
    TileCalls calls;
    TileCalls lamps;
    TileWork tiles;
    Executor executor;
    SplitMix random;
    Api api;
    StructureWorld name;
    Choices choices;
    uint key;
    uint nextKey;
    uint rules;
    StructureProblem problem;
    Array!KeptSight sights;
    Array!(HashMap!(NodeId, Present)) seeded;
    Array!UncoveredTile uncovered;
    const(Worlds)* worlds;

    mixin Refusing;

    static StructureHost make(ref Graph graph, const(Worlds)* worlds) {
        StructureHost host;
        host.builder = BlueprintBuilder.make(graph);
        host.random = SplitMix(graph.anchorBits(graph.anchorSlot));
        host.name = StructureWorld.fromName(graph.worldgen.structureName(graph.palette));
        host.choices = graph.worldgen.choices();
        host.worlds = worlds;
        host.tiles.worlds = worlds;
        return host;
    }

    bool hasCover() const {
        foreach (call; calls.kinds.slice()) {
            if (call.tile !is null) {
                return true;
            }
        }
        return calls.root.tile !is null || calls.vertex.tile !is null || calls.hasEdge || calls.feet.length > 0;
    }

    void build(SiteFrame root) {
        api = mainApi(&this);
        tiles.calls = &calls;
        Found world = worlds.find(name.name());
        if (world.structure is null) {
            fail("no plugin has a world by this name");
        } else {
            Entered entered = Entered(world.state, choices);
            world.structure(&api, siteOf(root), &entered);
            takeRefusal();
        }
    }

    void fail(const(char)* message) {
        if (!problem.isPresent) {
            problem = StructureProblem.fromMessage(name.name(), message);
        }
    }

    void grow(ref Graph graph, int through) {
        builder.graph = &graph;
        while (!problem.isPresent && nextKey < queue.length && cast(int) nextKey <= through) {
            size_t index = 0;
            while (!problem.isPresent && index < queue.ptr[nextKey].length) {
                run(queue.ptr[nextKey].ptr[index]);
                index += 1;
            }
            if (!problem.isPresent) {
                queue.ptr[nextKey].release();
                nextKey += 1;
            }
        }
    }

    void run(ref QueuedStructure queued) {
        key = queued.key;
        builder.growFrom(queued.key);
        runQueued(queued);
    }

    void runQueued(ref QueuedStructure queued) {
        foreach (slot; queued.held.slice()) {
            builder.graph.unreference(slot);
        }
        queued.held.release();
        grownByThis = 0;
        queued.structure(&api, siteOf(queued.site), queued.data.ptr);
        queued.data.release();
        takeRefusal();
    }

    void sprout(ref Graph graph, uint slot) {
        builder.graph = &graph;
        BlueprintBuilder held = builder;
        builder.known = Array!SiteLine.init;
        uint grown = grownByThis;
        const(char)* pending = refusal;
        refusal = null;
        if (!problem.isPresent && isSeedDue(graph.view, slot)) {
            seed(graph, slot);
        }
        NodeId id = graph.idAt(slot);
        Array!QueuedStructure* found = sprouts.find(id);
        while (!problem.isPresent && found !is null) {
            Array!QueuedStructure ready = *found;
            sprouts.remove(id);
            foreach (ref queued; ready.slice()) {
                waiting -= 1;
                builder.sproutFrom(slot, queued.author);
                runQueued(queued);
            }
            ready.release();
            found = sprouts.find(id);
        }
        builder.known.release();
        builder = held;
        grownByThis = grown;
        refusal = pending;
    }

    bool isSeedDueBy(ref GraphView view, uint index, uint slot) {
        return view.hasRolledVertex(calls.sowings.ptr[index], slot) && seeded.ptr[index].find(view.idAt(slot)) is null;
    }

    bool isSeedDue(ref GraphView view, uint slot) {
        uint index = 0;
        while (index < calls.sowings.length && !isSeedDueBy(view, index, slot)) {
            index += 1;
        }
        return index < calls.sowings.length;
    }

    void seed(ref Graph graph, uint slot) {
        foreach (index; 0 .. cast(uint) calls.sowings.length) {
            if (!problem.isPresent && isSeedDueBy(graph.view, index, slot)) {
                seedBy(graph, index, slot);
            }
        }
    }

    void seedBy(ref Graph graph, uint index, uint slot) {
        seeded.ptr[index].insert(graph.idAt(slot), Present.init);
        void onRoll(SiteFrame ground) {
            Site frame;
            rules += 1;
            bool sown = builder.graph.view.probeSownBy(calls.sowings.ptr[index], calls, &api, siteOf(ground), &frame);
            rules -= 1;
            takeRefusal();
            if (sown) {
                grownByThis = 0;
                builder.sproutFrom(slot, builder.blueprint.addAuthor(PLACER, graph.idAt(slot).spice() ^ ground.corner ^ (cast(ulong) index << 40)));
                calls.sowings.ptr[index].structure(&api, frame, calls.sowings.ptr[index].data.ptr);
                takeRefusal();
            }
        }
        graph.view.visitRolledVertices!onRoll(calls.sowings.ptr[index], slot);
    }

    bool probeSownAt(Site vertex, Site* ground) {
        return probeSownOver(vertex, ROOT, ground);
    }

    bool probeSownOver(Site vertex, HorosphereId over, Site* ground) {
        rules += 1;
        bool sown = builder.graph.view.probeSown(calls, &api, vertex, over, ground);
        rules -= 1;
        return sown;
    }

    bool isSowingOn(KindTag ground) const {
        uint index = 0;
        while (index < calls.sowings.length && calls.sowings.ptr[index].ground != ground) {
            index += 1;
        }
        return index < calls.sowings.length;
    }

    void sow(const(Sowing)* sowing) {
        if (builder.isGrowing || isSowingOn(sowing.ground)) {
            refuse(ONLY_WORLD_SOWS);
        } else if (sowing.structure is null || !(sowing.odds >= 0) || sowing.odds > 1) {
            refuse("sowing takes a structure and a chance per vertex from 0 to 1");
        } else {
            calls.sowings.append(SowCall(sowing.odds, sowing.heights, sowing.rule, copied(sowing.ruleData, sowing.ruleSize), sowing.structure, copied(sowing.data, sowing.size), sowing.ground));
            HashMap!(NodeId, Present) sown;
            sown.admitReaders(builder.graph.limbo);
            seeded.append(sown);
            uint index = cast(uint) calls.sowings.length - 1;
            foreach (slot; 0 .. builder.graph.slotCount) {
                if (builder.graph.isLive(slot) && (builder.graph.isFinished(slot) || builder.graph.horospheres.hasHorospheresAt(slot)) && builder.graph.view.hasRolledVertex(calls.sowings.ptr[index], slot)) {
                    seeded.ptr[index].insert(builder.graph.idAt(slot), Present.init);
                }
            }
        }
    }

    size_t cover(ref Graph graph, const(uint)[] slots, Deadline deadline) {
        builder.graph = &graph;
        if (!problem.isPresent && hasCover()) {
            void onTile(TileKey key, SiteFrame site, HorosphereId over, int segment, TileSpan span) {
                coverTile(graph, key, site, over, segment, span);
            }
            uncovered.clear();
            size_t visited = 0;
            while (visited < slots.length && (visited == 0 || !deadline.isOverdue(nowMilliseconds()))) {
                visitTilesAt!onTile(graph.view, calls, slots[visited]);
                visited += 1;
            }
            if (uncovered.length > 0) {
                tiles.settle(graph, executor);
                foreach (ref wanted; uncovered.slice()) {
                    tiles.addTask(graph, wanted.key, wanted.site.node, null, wanted.over, wanted.site, wanted.segment, wanted.span);
                }
                runTiles(graph);
            }
            return visited;
        } else {
            return slots.length;
        }
    }

    void coverAll(ref Graph graph, const(uint)[] slots, Deadline deadline) {
        builder.graph = &graph;
        if (!problem.isPresent && hasCover()) {
            tiles.coverAll(graph, slots, executor, deadline);
            if (tiles.hasFailed) {
                fail(tiles.failure.ptr);
            }
        }
    }

    void coverTile(ref Graph graph, TileKey key, SiteFrame site, HorosphereId over, int segment, TileSpan span) {
        const(uint)* known = graph.structures.tiledFaces.find(key);
        if (known !is null && !graph.structures.blueprint.tiles.ptr[*known].isDropped) {
            graph.structures.blueprint.useTile(*known);
        } else {
            uncovered.append(UncoveredTile(key, site, over, segment, span));
        }
    }

    void runTiles(ref Graph graph) {
        tiles.fallbackTiles += cast(uint) tiles.tasks.length;
        tiles.runTasks(graph, executor, Deadline.init, Blocking.paintedHere);
        if (tiles.hasFailed) {
            fail(tiles.failure.ptr);
        }
    }

    AheadStart paintAhead(ref Graph graph, const(uint)[] candidates, Executor chosen, Allowance allowance) {
        executor = chosen;
        builder.graph = &graph;
        AheadStart started = AheadStart.none;
        if (!problem.isPresent && hasCover()) {
            started = tiles.paintAhead(graph, candidates, executor, allowance);
            if (tiles.hasFailed) {
                fail(tiles.failure.ptr);
            }
        }
        return started;
    }

    void settleAhead(ref Graph graph, Executor chosen) {
        executor = chosen;
        builder.graph = &graph;
        tiles.settle(graph, executor);
        if (tiles.hasFailed) {
            fail(tiles.failure.ptr);
        }
    }

    AheadStart startAhead(ref Graph graph, const(uint)[] candidates, Executor chosen, Allowance allowance) {
        executor = chosen;
        builder.graph = &graph;
        AheadStart started = AheadStart.none;
        if (!problem.isPresent && hasCover()) {
            started = tiles.startAhead(graph, candidates, executor, allowance);
            if (tiles.hasFailed) {
                fail(tiles.failure.ptr);
            }
        }
        return started;
    }

    AheadPass finishAhead(ref Graph graph, Executor chosen) {
        executor = chosen;
        builder.graph = &graph;
        AheadPass pass = tiles.finishAhead(graph, executor);
        if (tiles.hasFailed) {
            fail(tiles.failure.ptr);
        }
        return pass;
    }

    void enqueue(QueuedStructure queued) {
        while (queue.length <= queued.key) {
            queue.append(Array!QueuedStructure.init);
        }
        builder.graph.reference(queued.site.node);
        queued.held.append(queued.site.node);
        queue.ptr[queued.key].append(queued);
    }

    ref GraphView hostView() {
        return builder.graph.view;
    }

    ubyte dimension() const {
        return builder.graph.layout.dimension;
    }

    Span column() const {
        return columnOf(dimension());
    }

    double cellLength() const {
        return cellLengthOf(builder.graph.layout);
    }

    void paint(Site site, Material material, Box area, ContractRhythm rhythm, Cover cover) {
        const(char)* wrong = boxRefusal(area, rhythm, column());
        if (wrong !is null) {
            refuse(wrong);
        } else {
            PaintResult result = builder.paint(frameOf(site), cellBoxOf(area), engineRhythm(rhythm), material, cover);
            if (result == PaintResult.endless) {
                refuse(UNBOUNDED_PAINT);
            } else if (result == PaintResult.behind && isSprouting) {
                refuse(SPROUT_BEHIND);
            } else if (result == PaintResult.behind) {
                refuse("paints too far behind its site: a placed structure stays near where it was placed");
            }
        }
    }

    void zone(Site site, Box area, Down down, Weight weight, Spin spin, ZoneTurn turn) {
        const(char)* wrong = boxRefusal(area, ContractRhythm(0, 0, 0, Repeat.always), column());
        if (wrong !is null) {
            refuse(wrong);
        } else if (area.extent == Extent.endless) {
            refuse(BOUNDED_ZONE);
        } else if (!(weight.atLow >= 0) || !(weight.atHigh >= 0)) {
            refuse("a zone's weight is at least zero");
        } else {
            PaintResult result = builder.declareZone(frameOf(site), cellBoxOf(area), down, weight, spin, turn);
            if (result == PaintResult.behind && isSprouting) {
                refuse(SPROUT_BEHIND);
            } else if (result == PaintResult.behind) {
                refuse("declares a zone too far behind its site: a placed structure stays near where it was placed");
            }
        }
    }

    void room(Site site, Box area, RoomTag named) {
        const(char)* wrong = boxRefusal(area, ContractRhythm(0, 0, 0, Repeat.always), column());
        if (wrong !is null) {
            refuse(wrong);
        } else if (area.extent == Extent.endless) {
            refuse("a room covers bounded heights: give its box a z range");
        } else if (!named.exists) {
            refuse("a room is named by the area it is");
        } else {
            PaintResult result = builder.declareRoom(frameOf(site), cellBoxOf(area), named);
            if (result == PaintResult.behind && isSprouting) {
                refuse(SPROUT_BEHIND);
            } else if (result == PaintResult.behind) {
                refuse("names a room too far behind its site: a placed structure stays near where it was placed");
            }
        }
    }

    void roomEdges(RoomEdge rule, const(void)* data, size_t size) {
        if (builder.isGrowing || calls.room.rule !is null) {
            refuse("only the world's own structure says which rooms its edges build, and only once");
        } else if (rule is null) {
            refuse("a room rule is a function");
        } else {
            calls.room = RoomCall(rule, copied(data, size));
        }
    }

    bool isSprouting() const {
        return builder.phase == BuilderPhase.sprouting;
    }

    bool grow(Site site, Structure structure, const(void)* data, size_t size) {
        SiteFrame frame = frameOf(site);
        RootedCorner origin = builder.graph.view.ensureSiteOrigin(frame);
        uint root = origin.key.slot;
        if (builder.graph.isFinished(root) || builder.graph.horospheres.hasHorospheresAt(root) || (isSprouting && !builder.graph.view.isBeyond(root, builder.root))) {
            return false;
        } else {
            builder.graph.structures.at(root).marks.set(NodeMark.sprouting);
            ulong mark = builder.graph.idAt(root).spice() ^ (cast(ulong) origin.key.feature << 32 | grownByThis);
            grownByThis += 1;
            QueuedStructure made = QueuedStructure(frame, Array!uint.init, copied(data, size), structure, 0, builder.blueprint.addAuthor(builder.author, mark));
            builder.graph.reference(frame.node);
            made.held.append(frame.node);
            builder.graph.reference(root);
            made.held.append(root);
            NodeId id = builder.graph.idAt(root);
            Array!QueuedStructure* found = sprouts.find(id);
            if (found !is null) {
                found.append(made);
            } else {
                Array!QueuedStructure list;
                list.append(made);
                sprouts.insert(id, list);
            }
            waiting += 1;
            return true;
        }
    }

    void weigh(KindId kind, double weight) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!isKnownKind(kind) || builder.graph.horospheres.kinds.ptr[kind.value].form != HorosphereForm.dropped) {
            refuse("only a kind of the dropped form is given a weight");
        } else if (!(weight > 0)) {
            refuse("a ground's weight is above zero");
        } else {
            builder.graph.horospheres.kinds.ptr[kind.value].weight = cast(float) weight;
        }
    }

    void dropUnder(KindId ground, KindId dropped, uint edges) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!isKnownKind(ground) || !isKnownKind(dropped)) {
            refuse(UNKNOWN_KIND);
        } else if (builder.graph.horospheres.kinds.ptr[dropped.value].form != HorosphereForm.dropped) {
            refuse("dropUnder drops a kind of the dropped form");
        } else if (builder.graph.horospheres.kinds.ptr[ground.value].form == HorosphereForm.dropped || builder.graph.horospheres.isUprightKind(cast(ubyte) ground.value)) {
            refuse("a ground is dropped under a risen ground that lies flat");
        } else if (edges < LOWEST_RISE_EDGES || edges > ubyte.max) {
            refuse("a ground is dropped at least two edges");
        } else {
            builder.graph.horospheres.kinds.ptr[ground.value].dropsKind = MaybeIndex!ubyte.of(cast(ubyte) dropped.value);
            builder.graph.horospheres.kinds.ptr[ground.value].dropsEdges = cast(ubyte) edges;
        }
    }

    void bears(KindId kind, double share, uint leastEdges) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!isKnownKind(kind)) {
            refuse(UNKNOWN_KIND);
        } else if (!(share >= 0) || share > 1) {
            refuse("the share of a ground's vertices that bear grounds is from 0 to 1");
        } else if (leastEdges < LOWEST_RISE_EDGES || leastEdges > builder.graph.horospheres.tallestRise) {
            refuse("a ground rises at least two edges and at most as far as the tallest rise");
        } else {
            builder.graph.horospheres.kinds.ptr[kind.value].bears = cast(float) share;
            builder.graph.horospheres.kinds.ptr[kind.value].leastRise = cast(ubyte) leastEdges;
        }
    }

    void dress(KindId kind, const(char)[] name) {
        MaybeIndex!ubyte found = builder.graph.palette.dressNamed(name);
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!isKnownKind(kind) || builder.graph.horospheres.kinds.ptr[kind.value].form != HorosphereForm.dropped) {
            refuse("only a kind of the dropped form is dressed");
        } else if (!found.exists) {
            refuse("names a ground dress that no mod defines");
        } else {
            builder.graph.horospheres.kinds.ptr[kind.value].dress = found;
        }
    }

    void dropGroundAt(Site site, KindId kind, uint edges) {
        SiteFrame frame = frameOf(site);
        if (!isSprouting) {
            refuse("only a grown structure drops a ground: it has to be there before anyone looks past its corner");
        } else if (!isKnownKind(kind) || builder.graph.horospheres.kinds.ptr[kind.value].form != HorosphereForm.dropped) {
            refuse("dropGround takes a kind of the dropped form");
        } else if (edges < LOWEST_RISE_EDGES || edges > ubyte.max) {
            refuse("a ground is dropped at least two edges");
        } else if (builder.graph.view.ensureSiteOrigin(frame).key.slot != builder.root || builder.graph.horospheres.hasHorospheresAt(builder.root)) {
            refuse("a ground is dropped from the grown structure's own corner");
        } else {
            Corner corner = cast(Corner) builder.graph.view.ensureSiteOrigin(frame).key.feature;
            SiteFrame down = builder.graph.view.moveToLevel(frame, 0);
            if (!(*builder.graph).dropGround(builder.root, corner, down, cast(ubyte) kind.value, cast(ubyte) edges)) {
                refuse("one corner drops one ground");
            }
        }
    }

    bool place(Site site, Structure structure, const(void)* data, size_t size) {
        if (isSprouting) {
            refuse(SPROUT_CANNOT_PLACE);
            return true;
        } else {
            SiteFrame frame = frameOf(site);
            RootedCorner origin = builder.graph.view.ensureSiteOrigin(frame);
            if (cast(int) origin.depth + PLACE_SLACK >= cast(int) key) {
                enqueue(QueuedStructure(frame, Array!uint.init, copied(data, size), structure, higherOf(origin.depth, key)));
                return true;
            } else {
                return false;
            }
        }
    }

    ClaimKey ensureClaimKeyAt(Site site, SitePart part) {
        return builder.graph.view.ensureClaimKey(frameOf(site), part);
    }

    const(char)* rollRefusal() const {
        if (rules > 0) {
            return RULE_CANNOT_ROLL.ptr;
        } else if (isSprouting) {
            return SPROUT_CANNOT_ROLL.ptr;
        } else {
            return null;
        }
    }

    void stop(Site site, Spot spot) {
        if (isSprouting) {
            refuse(SPROUT_CANNOT_ROUTE);
        } else {
            builder.stop(builder.graph.view.moveToLevel(frameOf(site), 0), ColumnSpot(spot.x, spot.y, spot.z));
        }
    }

    void entrance(Site site, Spot spot) {
        if (isSprouting) {
            refuse(SPROUT_CANNOT_ROUTE);
        } else {
            builder.enter(frameOf(site), ColumnSpot(spot.x, spot.y, spot.z));
        }
    }

    void penStop(Pen pen) {
        if (isSprouting) {
            refuse(SPROUT_CANNOT_ROUTE);
        } else {
            SiteSpot at = siteSpotOf(builder.graph.view, PenFrame.fromPen(pen));
            builder.stop(at.site, at.spot);
        }
    }

    bool claim(Site site, SitePart part) {
        if (isSprouting) {
            refuse(SPROUT_CANNOT_CLAIM);
            return false;
        } else if (part == SitePart.edge) {
            refuse(NOT_AN_EDGE_CLAIM);
            return false;
        } else {
            return builder.claim(ensureClaimKeyAt(site, part));
        }
    }

    bool probeClaimed(Site site, SitePart part) {
        if (isSprouting) {
            refuse(SPROUT_CANNOT_CLAIM);
            return false;
        } else if (part == SitePart.edge) {
            refuse(NOT_AN_EDGE_CLAIM);
            return false;
        } else {
            ClaimKey key = ensureClaimKeyAt(site, part);
            return builder.blueprint.isClaimed(key);
        }
    }

    void tile(Tile tile, const(void)* data, size_t size) {
        if (builder.isGrowing || calls.hasRoot) {
            refuse(ONLY_WORLD_TILES_GROUND);
        } else {
            calls.root = TileCall(tile, copied(data, size));
        }
    }

    void tileVertices(Tile tile, const(void)* data, size_t size) {
        if (builder.isGrowing || calls.vertex.tile !is null) {
            refuse(ONLY_WORLD_TILES_VERTICES);
        } else if (tile is null) {
            refuse("a vertex tile is a function");
        } else {
            calls.vertex = TileCall(tile, copied(data, size));
        }
    }

    void tileEdges(Tile tile, const(void)* data, size_t size) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_TILES_EDGES);
        } else if (tile is null) {
            refuse("an edge tile is a function");
        } else {
            calls.edges.append(TileCall(tile, copied(data, size)));
        }
    }

    void lampEdges(Tile tile, const(void)* data, size_t size) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_TILES_EDGES);
        } else if (tile is null) {
            refuse("a lamp tile is a function");
        } else {
            lamps.edges.append(TileCall(tile, copied(data, size)));
        }
    }

    void lampKind(KindId kind, Tile tile, const(void)* data, size_t size) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_GIVES_KINDS);
        } else if (!isKnownKind(kind)) {
            refuse(UNKNOWN_KIND);
        } else if (lamps.kinds.ptr[kind.value].tile !is null) {
            refuse("a kind of ground has one lamp tile");
        } else if (tile is null) {
            refuse("a lamp tile is a function");
        } else {
            lamps.kinds.ptr[kind.value] = TileCall(tile, copied(data, size));
        }
    }

    void edgeCeiling(double cells) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_TILES_EDGES);
        } else if (!(cells >= 0)) {
            refuse("the edge tile's ceiling is at least zero cells over a ground");
        } else {
            calls.edgeCeiling = Maybe!float.of(cast(float)(cells * cellLength()));
            lamps.edgeCeiling = calls.edgeCeiling;
        }
    }

    void flatten(Site site) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_FLATTENS);
        } else {
            SiteFrame at = builder.graph.view.moveToLevel(frameOf(site), 0);
            builder.graph.structures.blueprint.flats.append(at);
            builder.graph.reference(at.node);
            (*builder.graph).spreadCalm(at);
            foreach (slot; 0 .. builder.graph.slotCount) {
                if (builder.graph.nodeAt(slot).hasState) {
                    builder.graph.states.at(slot).climate.calm = builder.graph.view.calmAt(slot);
                }
            }
            builder.graph.climateEra += 1;
        }
    }

    void invertGravity() {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_TURNS_GRAVITY);
        } else {
            builder.graph.horospheres.pull = GravityPull.up;
        }
    }

    void loadRadius(double units) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SETS_LOAD_RADIUS);
        } else if (!(units > 0)) {
            refuse("the world is loaded within a radius above zero");
        } else {
            builder.graph.structures.blueprint.loadRadius = Maybe!float.of(cast(float) units);
        }
    }

    void shell(const(Shell)* declared) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHELLS);
        } else if (!(declared.radius > 0) || !(declared.thickness > 0) || declared.count == 0 || declared.count > MOST_SHELL_REGIONS) {
            refuse("a shell has a radius and a thickness above zero and from one to sixteen regions");
        } else if (!(declared.warp >= 0) || !(declared.warpFrequency > 0) || !(declared.warpGain >= 0) || !(declared.warpGain < 1)) {
            refuse("a shell's warp is at least zero, its frequency above zero and its gain from 0 to under 1");
        } else if (!(declared.hedgeHeight >= 0) || !(declared.mazePitch >= 2) || !(declared.slope >= 0) || !(declared.slopeLength > 0)) {
            refuse("a shell's hedges are at least zero tall, its maze at least two blocks a cell, its slope at least zero over a length above zero");
        } else {
            WorldShell* made = &builder.graph.structures.blueprint.shell;
            made.release();
            made.radius = declared.radius;
            made.thickness = declared.thickness;
            made.warp = declared.warp;
            made.warpFrequency = declared.warpFrequency;
            made.warpGain = declared.warpGain;
            made.octaves = warpOctaves(declared.warpFrequency, declared.radius, cellLengthOf(builder.graph.layout));
            made.cell = cellLengthOf(builder.graph.layout);
            made.floorMaterial = declared.floor;
            made.stone = declared.stone;
            made.light = declared.light;
            made.water = declared.water;
            made.flower = declared.flower;
            made.chest = declared.chest;
            made.hedgeHeight = declared.hedgeHeight;
            made.slope = declared.slope;
            made.slopeLength = declared.slopeLength;
            made.mazeLevels = mazeLevelsOf(declared.radius, declared.mazePitch * made.cell);
            foreach (region; declared.regions[0 .. declared.count]) {
                double length = sqrt(region.direction[0] * region.direction[0] + region.direction[1] * region.direction[1] + region.direction[2] * region.direction[2]);
                if (!(length > 0) || !(region.share >= 0) || region.share > 1) {
                    refuse("a shell region points somewhere and mixes its two materials by a share from 0 to 1");
                } else {
                    ShellRegion kept = region;
                    foreach (axis; 0 .. 3) {
                        kept.direction[axis] = region.direction[axis] / length;
                    }
                    made.regions.append(kept);
                }
            }
        }
    }

    KindId horosphere(double odds, HorosphereForm form, uint tag, Tile tile, const(void)* data, size_t size) {
        if (form == HorosphereForm.hanging) {
            refuse("a hanging kind says how many edges it hangs under its ground, so it is given with hanging");
            return KindId.init;
        } else {
            return addKind(odds, form, tag, tile, data, size);
        }
    }

    KindId addKind(double odds, HorosphereForm form, uint tag, Tile tile, const(void)* data, size_t size) {
        Horospheres* horospheres = &builder.graph.horospheres;
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_GIVES_KINDS);
            return KindId.init;
        } else if (!(odds >= 0) || horospheres.totalOdds() + odds > 1) {
            refuse("horosphere odds are chances per vertex, and all kinds together add up to at most 1");
            return KindId.init;
        } else if (horospheres.kinds.length == ubyte.max) {
            refuse("too many kinds of horosphere");
            return KindId.init;
        } else {
            horospheres.kinds.append(HorosphereKind(odds, form, tag));
            calls.kinds.append(TileCall(tile, copied(data, size)));
            lamps.kinds.append(TileCall.init);
            return KindId.of(cast(uint) horospheres.kinds.length - 1);
        }
    }

    KindId sunken(double odds, uint under, uint tag, Tile tile, const(void)* data, size_t size) {
        KindId made = horosphere(odds, HorosphereForm.sunken, tag, tile, data, size);
        if (refusal is null) {
            builder.graph.horospheres.kinds.ptr[made.value].under = under;
        }
        return made;
    }

    KindId hanging(double odds, uint under, uint edges, uint tag, Tile tile, const(void)* data, size_t size) {
        if (edges < LOWEST_RISE_EDGES || edges > ubyte.max) {
            refuse("a ground hangs at least two edges under the ground it hangs from");
            return KindId.init;
        } else {
            KindId made = addKind(odds, HorosphereForm.hanging, tag, tile, data, size);
            if (refusal is null) {
                builder.graph.horospheres.kinds.ptr[made.value].under = under;
                builder.graph.horospheres.kinds.ptr[made.value].hang = cast(ubyte) edges;
            }
            return made;
        }
    }

    void look(KindId kind, const(char)[] name) {
        Maybe!Look chosen = lookNamed(builder.graph.loaded.graph, name);
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SETS_LOOK);
        } else if (!isKnownKind(kind)) {
            refuse(UNKNOWN_KIND);
        } else if (!chosen.exists) {
            refuse(UNKNOWN_LOOK);
        } else {
            builder.graph.horospheres.kinds.ptr[kind.value].look = chosen.value;
        }
    }

    void worldLook(const(char)[] name) {
        Maybe!Look chosen = lookNamed(builder.graph.loaded.graph, name);
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SETS_LOOK);
        } else if (!chosen.exists) {
            refuse(UNKNOWN_LOOK);
        } else {
            builder.graph.structures.blueprint.look = chosen.value;
        }
    }

    void under(KindTag ground, const(char)[] name, double depth, double loadRadius, Below below) {
        Maybe!Look chosen = lookNamed(builder.graph.loaded.graph, name);
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SETS_LOOK);
        } else if (!chosen.exists) {
            refuse(UNKNOWN_LOOK);
        } else if (!(depth >= 0) || !(loadRadius > 0)) {
            refuse("a ground has a layer below a depth of at least zero edges, loaded within a radius above zero");
        } else {
            builder.graph.structures.blueprint.unders.append(Under(ground, chosen.value, cast(float)(depth * edgeLength(builder.graph.layout).value), cast(float) loadRadius, below));
        }
    }

    void crust(KindTag ground, double edges, Thickness thickness) {
        Horospheres* horospheres = &builder.graph.horospheres;
        float units = cast(float)(edges * edgeLength(builder.graph.layout).value);
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!(edges > 0)) {
            refuse("a ground's crust is thicker than zero edges");
        } else if (!ground.exists) {
            horospheres.rootCrust = horospheres.rootCrust.withThickness(units, thickness);
        } else {
            foreach (ref kind; horospheres.kinds.slice()) {
                if (kind.tag == ground.value) {
                    kind.crust = kind.crust.withThickness(units, thickness);
                }
            }
        }
    }

    double probeCrustAt(Site site) {
        return builder.graph.view.probeCrust(site, ROOT);
    }

    double probeReliefAt(Site site) {
        return builder.graph.view.probeRelief(site, ROOT);
    }

    ref GraphView groundView() {
        return builder.graph.view;
    }

    double probeBottomAt(Site site) {
        return builder.graph.view.probeBottom(site, ROOT);
    }

    void abyss(KindTag ground, double edges) {
        Horospheres* horospheres = &builder.graph.horospheres;
        float units = cast(float)(edges * edgeLength(builder.graph.layout).value);
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!(edges > 0)) {
            refuse("a ground's bottom lies deeper than zero edges");
        } else if (!ground.exists && !horospheres.rootCrust.isShallowerThan(units)) {
            refuse(BOTTOM_UNDER_CRUST);
        } else if (!ground.exists) {
            horospheres.rootAbyss = Maybe!float.of(units);
        } else {
            foreach (index, ref kind; horospheres.kinds.slice()) {
                if (kind.tag == ground.value && horospheres.fillOfKind(cast(ubyte) index) != Fill.none && !kind.crust.isShallowerThan(units)) {
                    refuse(BOTTOM_UNDER_CRUST);
                } else if (kind.tag == ground.value) {
                    kind.abyss = Maybe!float.of(units);
                }
            }
        }
    }

    void ports(double odds) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!(odds >= 0) || odds > 1) {
            refuse("ports are a chance per vertex from 0 to 1");
        } else {
            builder.graph.structures.blueprint.portOdds = odds;
        }
    }

    bool probePortAt(Site site) {
        rules += 1;
        bool port = builder.graph.view.probePort(calls, &api, site, ROOT);
        rules -= 1;
        return port;
    }

    void portRule(KindTag ground, double most, PortRule rule, const(void)* data, size_t size) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!(most >= 0) || most > 1) {
            refuse("a port rule takes at most a share of the vertices from 0 to 1");
        } else if (calls.portCallOf(ground).exists) {
            refuse("a ground has one rule for its ports");
        } else if (rule is null) {
            refuse("a port rule is a function");
        } else {
            calls.ports.append(PortCall(ground, most, rule, copied(data, size)));
        }
    }

    void foot(uint tag, Tile tile, const(void)* data, size_t size, double spread) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_GIVES_KINDS);
        } else if (tile is null) {
            refuse("a foot tile is a function");
        } else if (!(spread >= 0)) {
            refuse("a foot tile spreads from its foot line by a share of the rise of at least zero");
        } else if (calls.footCallOf(KindTag.of(tag)).exists) {
            refuse("a ground has one foot tile");
        } else {
            calls.feet.append(FootCall(tag, TileCall(tile, copied(data, size))));
            foreach (ref kind; builder.graph.horospheres.kinds.slice()) {
                if (kind.tag == tag) {
                    kind.footSpread = cast(float) spread;
                }
            }
        }
    }

    void tileReach(KindTag ground, double above, double below) {
        Horospheres* horospheres = &builder.graph.horospheres;
        TileReach reach = TileReach(cast(float)(above * cellLength()), cast(float)(below * cellLength()));
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!(above >= 0) || !(below >= 0)) {
            refuse("a ground's tile reaches at least zero cells above its ground and at least zero below it");
        } else if (!ground.exists) {
            horospheres.plainRoot.reach = reach;
        } else {
            foreach (index, ref kind; horospheres.kinds.slice()) {
                if (kind.tag == ground.value && horospheres.isUprightKind(cast(ubyte) index)) {
                    refuse("an upright horosphere's tiles follow its column, so they have no reach above a ground to give");
                } else if (kind.tag == ground.value) {
                    kind.reach = reach;
                }
            }
        }
    }

    void heights(KindTag ground, Heights wanted) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!(wanted.leastPeak <= wanted.mostPeak)) {
            refuse("the least peak a ground rises over is at most the most");
        } else {
            foreach (ref kind; builder.graph.horospheres.kinds.slice()) {
                if (ground.exists && kind.tag == ground.value) {
                    kind.heights = wanted;
                }
            }
        }
    }

    void addRisingKinds(double odds) {
        foreach (index, ref kind; worlds.kinds.all()) {
            const(void)* data = &worlds.states[worlds.kinds.owners[index]];
            size_t size = (void*).sizeof;
            KindId made = horosphere(odds * kind.share, kind.form, kind.tag, kind.tile, data, size);
            if (refusal is null) {
                builder.graph.horospheres.kinds.ptr[made.value].under = kind.under;
                look(made, kind.look);
                if (kind.ports !is null) {
                    portRule(KindTag.of(kind.tag), kind.mostPorts(data), kind.ports, data, size);
                }
                if (kind.above < double.infinity || kind.below < double.infinity) {
                    tileReach(KindTag.of(kind.tag), kind.above, kind.below);
                }
                if (kind.foot !is null) {
                    foot(kind.tag, kind.foot, data, size, kind.footSpread);
                }
                builder.graph.horospheres.kinds.ptr[made.value].heights = kind.heights;
            }
        }
    }

    void sight(const(Sight)* declared) {
        if (builder.isGrowing) {
            refuse("only the world's own structure declares what can be found");
        } else if (declared.kind == SightKind.sought && declared.rule is null) {
            refuse("a sought sight has a rule that says where it is");
        } else {
            if (declared.kind == SightKind.place) {
                builder.graph.reference(declared.at.site.node);
            }
            KeptSight kept = KeptSight(*declared, copied(declared.data, declared.size), copied(declared.title.ptr, declared.title.length));
            kept.declared.title = cast(const(char)[]) kept.title.slice();
            sights.append(kept);
        }
    }

    bool isKnownKind(KindId kind) const {
        return kind.exists && kind.value < builder.graph.horospheres.kinds.length;
    }

    void openHorosphereAt(Site site, KindId kind, uint edges) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_OPENS);
        } else if (!isKnownKind(kind)) {
            refuse(UNKNOWN_KIND);
        } else if (edges < LOWEST_RISE_EDGES || edges > ubyte.max) {
            refuse("a horosphere rises at least two edges");
        } else {
            bool opened = (*builder.graph).openHorosphere(frameOf(site), Rise(MaybeIndex!ubyte.of(cast(ubyte) kind.value), cast(ubyte) edges));
            if (!opened) {
                refuse("a horosphere beside another one would cross it");
            }
        }
    }

    void rooted(KindId kind) {
        Horospheres* horospheres = &builder.graph.horospheres;
        if (builder.isGrowing || horospheres.rootKind.exists) {
            refuse(ONLY_WORLD_ROOTS);
        } else if (!isKnownKind(kind)) {
            refuse(UNKNOWN_KIND);
        } else if (horospheres.isUprightKind(cast(ubyte) kind.value)) {
            refuse("the root is a plane, so it cannot be an upright kind");
        } else if (horospheres.kinds.ptr[kind.value].form == HorosphereForm.hanging) {
            refuse("the root hangs from no ground, so it cannot be a hanging kind");
        } else {
            horospheres.rootKind = MaybeIndex!ubyte.of(cast(ubyte) kind.value);
        }
    }

    KindTag ensureRisingTagAt(Site site) {
        return builder.graph.view.ensureRisingTag(site, ROOT);
    }

    PenFrame ensurePen(Site site) {
        Graph* graph = builder.graph;
        SiteFrame frame = frameOf(site);
        return PenFrame(sitePlacement(frame, graph.layout).as!double(), graph.ensureState(frame.node).surface.unitNormal(), frame.node);
    }

    double penCrustAt(Pen pen) {
        return builder.graph.view.penCrust(pen, ROOT);
    }

    double gridKleinAt(double grid) const {
        return builder.graph.layout.gridToKlein(cast(float) grid);
    }

    void draw(Pen pen, double cells, double fromRadius, double toRadius, Material material, StrokeForm form) {
        if (builder.isGrowing) {
            refuse("only the world's own structure draws with a pen");
        } else if (!(cells >= 0) || !(fromRadius > 0) || !(toRadius > 0)) {
            refuse(BAD_PEN_DRAW);
        } else {
            Graph* graph = builder.graph;
            double cell = cellLength();
            PenFrame frame = PenFrame.fromPen(pen);
            PlacedStroke placed = placedStroke(graph.view, frame.node, frame.frame, cells * cell, cast(float)(fromRadius * cell), cast(float)(toRadius * cell), material, form);
            graph.structures.addStroke(graph.view, PaintOwner.init, placed.node, placed.stroke);
        }
    }

    void drawBox(Pen pen, double cells, Section section, Material material) {
        if (builder.isGrowing) {
            refuse("only the world's own structure draws with a pen");
        } else if (!(cells >= 0) || !(section.acrossLow < section.acrossHigh) || !(section.upLow < section.upHigh)) {
            refuse(BAD_BOX_DRAW);
        } else {
            Graph* graph = builder.graph;
            PenFrame frame = PenFrame.fromPen(pen);
            PlacedStroke placed = placedBox(graph.view, frame.node, frame.frame, cells * cellLength(), boxSectionOf(section, cellLength()), material);
            graph.structures.addStroke(graph.view, PaintOwner.init, placed.node, placed.stroke);
        }
    }

    bool penKnownAt(Pen pen, double cells, Section section) {
        return true;
    }

    void release() {
        foreach (ref bucket; queue.slice()) {
            foreach (ref queued; bucket.slice()) {
                queued.held.release();
                queued.data.release();
            }
            bucket.release();
        }
        queue.release();
        foreach (ref const id, ref list; sprouts) {
            foreach (ref queued; list.slice()) {
                queued.held.release();
                queued.data.release();
            }
            list.release();
        }
        sprouts.release();
        foreach (ref kept; sights.slice()) {
            kept.data.release();
            kept.title.release();
        }
        sights.release();
        foreach (ref sown; seeded.slice()) {
            sown.release();
        }
        seeded.release();
        uncovered.release();
        calls.release();
        lamps.release();
        tiles.release();
        builder.release();
    }
}

StructureHost* mainHost(const(Api)* api) {
    return cast(StructureHost*) api.host;
}

Api mainApi(StructureHost* host) {
    Api api = sharedApi!mainHost();
    api.host = host;
    api.stop = &passed!(mainHost, "stop");
    api.entrance = &passed!(mainHost, "entrance");
    api.place = &passed!(mainHost, "place");
    api.grow = &passed!(mainHost, "grow");
    api.claim = &passed!(mainHost, "claim");
    api.probeClaimed = &passed!(mainHost, "probeClaimed");
    api.tile = &passed!(mainHost, "tile");
    api.tileEdges = &passed!(mainHost, "tileEdges");
    api.tileVertices = &passed!(mainHost, "tileVertices");
    api.lampEdges = &passed!(mainHost, "lampEdges");
    api.lampKind = &passed!(mainHost, "lampKind");
    api.roomEdges = &passed!(mainHost, "roomEdges");
    api.room = &passed!(mainHost, "room");
    api.edgeCeiling = &passed!(mainHost, "edgeCeiling");
    api.horosphere = &passed!(mainHost, "horosphere");
    api.sunken = &passed!(mainHost, "sunken");
    api.hanging = &passed!(mainHost, "hanging");
    api.foot = &passed!(mainHost, "foot");
    api.risingKinds = &passed!(mainHost, "risingKinds", "addRisingKinds");
    api.openHorosphere = &passed!(mainHost, "openHorosphere", "openHorosphereAt");
    api.dropGround = &passed!(mainHost, "dropGround", "dropGroundAt");
    api.dropUnder = &passed!(mainHost, "dropUnder");
    api.rooted = &passed!(mainHost, "rooted");
    api.flatten = &passed!(mainHost, "flatten");
    api.invertGravity = &passed!(mainHost, "invertGravity");
    api.loadRadius = &passed!(mainHost, "loadRadius");
    api.look = &passed!(mainHost, "look");
    api.worldLook = &passed!(mainHost, "worldLook");
    api.abyss = &passed!(mainHost, "abyss");
    api.ports = &passed!(mainHost, "ports");
    api.portRule = &passed!(mainHost, "portRule");
    api.tileReach = &passed!(mainHost, "tileReach");
    api.weigh = &passed!(mainHost, "weigh");
    api.dress = &passed!(mainHost, "dress");
    api.heights = &passed!(mainHost, "heights");
    api.bears = &passed!(mainHost, "bears");
    api.sow = &passed!(mainHost, "sow");
    api.sight = &passed!(mainHost, "sight");
    api.shell = &passed!(mainHost, "shell");
    api.columnSite = &mainColumnSite;
    api.landmark = &mainLandmark;
    api.zone = &mainZone;
    api.spinZone = &mainSpinZone;
    api.turningZone = &mainTurningZone;
    api.under = &mainUnder;
    api.underCrust = &mainUnderCrust;
    api.crust = &mainCrust;
    api.thinCrust = &mainThinCrust;
    api.probeBalance = &refused!(mainHost, "probeBalance", "only a horosphere's tiles have a plane below to balance against");
    api.probeSpot = &refused!(mainHost, "probeSpot", "only a room rule asks where a body is");
    api.retrace = &refused!(mainHost, "retrace", ONLY_ROOMS_RETRACE);
    api.emit = &refused!(mainHost, "emit", ONLY_LAMPS_EMIT);
    return api;
}

static assert(isComplete(mainApi(null)));

void mainZone(const(Api)* api, Site site, Box area, Down down, Weight weight) {
    mainHost(api).zone(site, area, down, weight, Spin.still, ZoneTurn.init);
}

void mainSpinZone(const(Api)* api, Site site, Box area, Down down, Weight weight) {
    mainHost(api).zone(site, area, down, weight, Spin.spinning, ZoneTurn.init);
}

void mainTurningZone(const(Api)* api, Site site, Box area, Down down, Down held, Span ramp, Weight weight) {
    mainHost(api).zone(site, area, down, weight, Spin.still, ZoneTurn(Turning.outward, held, ramp));
}

Site mainColumnSite(const(Api)* api, Site site) {
    return siteOf((*mainHost(api).builder.graph).ensureColumnSite(frameOf(site)));
}

void mainUnder(const(Api)* api, KindTag ground, const(char)[] look, double depth, double loadRadius) {
    mainHost(api).under(ground, look, depth, loadRadius, Below.ground);
}

void mainUnderCrust(const(Api)* api, KindTag ground, const(char)[] look, double edges, double loadRadius) {
    mainHost(api).under(ground, look, edges, loadRadius, Below.crust);
}

void mainCrust(const(Api)* api, KindTag ground, double edges) {
    mainHost(api).crust(ground, edges, Thickness.thick);
}

void mainThinCrust(const(Api)* api, KindTag ground, double edges) {
    mainHost(api).crust(ground, edges, Thickness.thin);
}

bool mainLandmark(const(Api)* api, uint index, Site site) {
    const(Worlds)* worlds = mainHost(api).worlds;
    if (index >= worlds.landmarks.count) {
        return false;
    } else {
        Found landmark = worlds.landmarkAt(index);
        Entered entered = Entered(landmark.state, Choices.init);
        landmark.structure(api, site, &entered);
        return true;
    }
}

