module client.structures;

import core.stdc.string : memcpy;
import base.array : Array;
import base.clock : Allowance, Deadline, nowMilliseconds;
import base.hashmap : HashMap, Present;
import base.maybe : MaybeIndex;
import base.numbers : higherOf;
import base.parallel : Executor;
import base.splitmix : SplitMix;
import base.stdio : snprintf;
import client.calls : TileCalls;
import client.hosting : BAD_BOX_DRAW, BAD_PEN_DRAW, BOUNDED_ZONE, MESSAGE_CAPACITY, Memos, ONLY_LAMPS_EMIT, ONLY_RISEN_HAS_LOWER, ONLY_ROOMS_RETRACE, PenFrame, RULE_CANNOT_ROLL, Refusing, SiteSpot, UNBOUNDED_PAINT, boxRefusal, boxSectionOf, cellBoxOf, cellLengthOf, columnOf, distanceFromFoot, engineRhythm, ensureRisingTag, groundSeedOf, isComplete, passed, penCrust, probeBottom, probeCrust, probePort, probeRelief, refused, sharedApi, siteSpotOf, textIn;
import client.plugins : Worlds;
import client.sowing : hasRolledVertex, probeSown, probeSownBy, visitRolledVertices;
import client.tilelane : Covering;
import client.tilepaint : Heft, TileSpan, TileTask, visitTilesAt;
import client.tilework : Blocking, TileWork;
import common.graph : Graph, NodeId;
import common.view : GraphView;
import common.worldgen.blueprint : BlueprintBuilder, BuilderPhase, PLACER, PaintOwner, PaintResult, SiteLine;
import common.worldgen.horospheres : HorosphereId, LOWEST_RISE_EDGES, ROOT, dropGround;
import common.worldgen.store : AheadPass, AheadStart, NodeMark, TileKey;
import common.worldgen.strokes : PlacedStroke, StrokeForm, placedBox, placedStroke;
import common.worldgen.structure : ClaimKey, ColumnSpot, PLACE_SLACK, RootedCorner, SiteFrame, anchorBits, ensureClaimKey, ensureSiteOrigin, frameOf, isBeyond, moveToLevel, siteOf, sitePlacement;
import common.material : Material;
import common.worldgen.api : Api, Declare, Structure;
import common.worldgen.grounds : HorosphereForm;
import common.worldgen.sighting : Sight;
import common.worldgen.site : Box, Cover, Extent, Pen, Profile, Pull, Repeat, Section, Site, SitePart, SiteRhythm = Rhythm, Span, Spot;
import common.worldgen.tags : KindTag, RoomTag;
import common.worldgen.world : Choices, World;
import geometry.honeycomb : Corner;

enum string NOT_AN_EDGE_CLAIM = "a site claims its vertex or face, not its edge";
enum string SPROUT_BEHIND = "a grown structure paints only beyond its site's corner, as seen from the world's start";
enum string SPROUT_CANNOT_PLACE = "a grown structure cannot place: what it places would run by depth, not where someone is, so grow it";
enum string SPROUT_CANNOT_ROLL = "a grown structure cannot roll: it runs when someone comes near, in any order, so decide from site:hash";
enum string SPROUT_CANNOT_CLAIM = "a grown structure cannot claim: it runs when someone comes near, in any order";
enum string SPROUT_CANNOT_ROUTE = "a grown structure cannot lay the route or the entrance: it runs when someone comes near, in any order";
enum string ONLY_WORLD_DRAWS = "only the world's own structure draws with a pen";

enum string WORLD_FAILED = "This world could not start. The details are in the terminal.";

enum Audience : ubyte {
    developer,
    player,
}

struct StructureProblem {
    char[MESSAGE_CAPACITY] text = 0;
    Audience audience;

    bool isPresent() const {
        return text[0] != 0;
    }

    const(char)[] message() const return {
        return textIn(text);
    }

    const(char)[] shown() const return {
        final switch (audience) {
            case Audience.developer:
                return WORLD_FAILED;
            case Audience.player:
                return message();
        }
    }

    static StructureProblem toPlayer(const(char)[] message) {
        StructureProblem problem;
        snprintf(problem.text.ptr, problem.text.length, "%.*s", cast(int) message.length, message.ptr);
        problem.audience = Audience.player;
        return problem;
    }

    static StructureProblem fromMessage(const(char)[] name, const(char)[] message) {
        StructureProblem problem;
        snprintf(problem.text.ptr, problem.text.length, "structure %.*s: %.*s", cast(int) name.length, name.ptr, cast(int) message.length, message.ptr);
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
    Declare declare;
    const(World)* world;
    Choices choices;
    uint key;
    uint nextKey;
    uint rules;
    StructureProblem problem;
    Array!KeptSight sights;
    Array!(HashMap!(NodeId, Present)) seeded;
    Array!UncoveredTile uncovered;
    Memos memos;
    const(Worlds)* worlds;

    mixin Refusing;

    static StructureHost make(ref Graph graph, const(Worlds)* worlds) {
        StructureHost host;
        host.builder = BlueprintBuilder.make(graph);
        host.random = SplitMix(graph.anchorBits(graph.anchorSlot));
        host.world = graph.worldgen.world;
        host.choices = graph.worldgen.choices;
        host.worlds = worlds;
        host.tiles.worlds = worlds;
        return host;
    }

    bool hasCover() const {
        size_t index = 0;
        while (index < calls.kinds.length && calls.kinds.ptr[index].tile is null) {
            index += 1;
        }
        return index < calls.kinds.length || calls.root.tile !is null || calls.vertex.tile !is null || calls.hasEdge || calls.feet.length > 0 || calls.crowns.length > 0;
    }

    void fail(const(char)[] message) {
        if (!problem.isPresent) {
            problem = StructureProblem.fromMessage(world.saveName, message);
        }
    }

    void failWithTiles() {
        if (tiles.hasFailed) {
            fail(textIn(tiles.failure));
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
        queued.structure(&declare.api, siteOf(queued.site), queued.data.ptr);
        queued.data.release();
        takeRefusal();
    }

    void sprout(ref Graph graph, uint slot) {
        builder.graph = &graph;
        BlueprintBuilder held = builder;
        builder.known = Array!SiteLine.init;
        uint grown = grownByThis;
        const(char)[] pending = refusal;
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
            bool sown = builder.graph.view.probeSownBy(calls.sowings.ptr[index], calls, &declare.api, siteOf(ground), &frame);
            rules -= 1;
            takeRefusal();
            if (sown) {
                grownByThis = 0;
                builder.sproutFrom(slot, builder.blueprint.addAuthor(PLACER, graph.idAt(slot).spice() ^ ground.corner ^ (cast(ulong) index << 40)));
                calls.sowings.ptr[index].structure(&declare.api, frame, calls.sowings.ptr[index].data.ptr);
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
        bool sown = builder.graph.view.probeSown(calls, &declare.api, vertex, over, ground);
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

    size_t cover(ref Graph graph, const(uint)[] slots, Deadline deadline) {
        builder.graph = &graph;
        if (!problem.isPresent && hasCover()) {
            uncovered.clear();
            size_t visited = 0;
            while (visited < slots.length && (visited == 0 || !deadline.isOverdue(nowMilliseconds()))) {
                collectUncovered(graph, slots[visited]);
                visited += 1;
            }
            if (uncovered.length > 0) {
                tiles.settle(graph, executor);
                Covering entry = Covering(slots[0]);
                foreach (ref wanted; uncovered.slice()) {
                    tiles.addTask(graph, *tiles.openLane(), entry, TileTask(wanted.key, wanted.site.node, 0, 0, MaybeIndex!uint.init, wanted.over, wanted.site, wanted.segment, wanted.span), null, Heft.light);
                }
                runTiles(graph);
            }
            return visited;
        } else {
            return slots.length;
        }
    }

    bool probeRestored(ref Graph graph, uint slot) {
        builder.graph = &graph;
        if (problem.isPresent || !hasCover()) {
            return true;
        } else if (graph.structures.at(slot).isRestoring) {
            return false;
        } else {
            uncovered.clear();
            collectUncovered(graph, slot);
            if (uncovered.length > 0) {
                tiles.requestRestoring(graph, slot);
            }
            return uncovered.length == 0;
        }
    }

    void collectUncovered(ref Graph graph, uint slot) {
        void onTile(TileKey key, SiteFrame site, HorosphereId over, int segment, TileSpan span) {
            coverTile(graph, key, site, over, segment, span);
        }
        visitTilesAt!onTile(graph.view, calls, slot);
    }

    void coverAll(ref Graph graph, const(uint)[] slots, Deadline deadline) {
        builder.graph = &graph;
        if (!problem.isPresent && hasCover()) {
            tiles.coverAll(graph, slots, executor, deadline);
            failWithTiles();
        }
    }

    void coverTile(ref Graph graph, TileKey key, SiteFrame site, HorosphereId over, int segment, TileSpan span) {
        const(uint)* known = graph.structures.tiledFaces.find(key);
        if (known !is null && !graph.structures.blueprint.tiles[*known].isDropped) {
            graph.structures.blueprint.useTile(*known);
        } else {
            uncovered.append(UncoveredTile(key, site, over, segment, span));
        }
    }

    void runTiles(ref Graph graph) {
        tiles.fallbackTiles += cast(uint) tiles.openLane().tasks.length;
        tiles.runTasks(graph, executor, Deadline.init, Blocking.paintedHere);
        failWithTiles();
    }

    AheadStart paintAhead(ref Graph graph, const(uint)[] candidates, Executor chosen, Allowance allowance) {
        executor = chosen;
        builder.graph = &graph;
        AheadStart started = AheadStart.none;
        if (!problem.isPresent && hasCover()) {
            started = tiles.paintAhead(graph, candidates, executor, allowance);
            failWithTiles();
        }
        return started;
    }

    void settleAhead(ref Graph graph, Executor chosen) {
        executor = chosen;
        builder.graph = &graph;
        tiles.settle(graph, executor);
        failWithTiles();
    }

    AheadStart startAhead(ref Graph graph, const(uint)[] candidates, Executor chosen, Allowance allowance) {
        executor = chosen;
        builder.graph = &graph;
        AheadStart started = AheadStart.none;
        if (!problem.isPresent && hasCover()) {
            started = tiles.startAhead(graph, candidates, executor, allowance);
            failWithTiles();
        }
        return started;
    }

    AheadPass finishAhead(ref Graph graph, Executor chosen) {
        executor = chosen;
        builder.graph = &graph;
        AheadPass pass = tiles.finishAhead(graph, executor);
        failWithTiles();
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

    ref GraphView groundView() {
        return builder.graph.view;
    }

    ulong groundSeed() {
        return groundSeedOf(builder.graph.view, ROOT);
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

    void paint(Site site, Material material, Box area, SiteRhythm rhythm, Cover cover) {
        const(char)[] wrong = boxRefusal(area, rhythm, column());
        if (wrong !is null) {
            refuse(wrong);
        } else {
            PaintResult result = builder.paint(frameOf(site), cellBoxOf(area), engineRhythm(rhythm), material, cover);
            if (result == PaintResult.endless) {
                refuse(UNBOUNDED_PAINT);
            } else {
                refuseBehind(result, "paints too far behind its site: a placed structure stays near where it was placed");
            }
        }
    }

    void refuseBehind(PaintResult result, string placed) {
        if (result == PaintResult.behind && isSprouting) {
            refuse(SPROUT_BEHIND);
        } else if (result == PaintResult.behind) {
            refuse(placed);
        }
    }

    void zone(Site site, Box area, Pull pull) {
        const(char)[] wrong = boxRefusal(area, SiteRhythm(0, 0, 0, Repeat.always), column());
        if (wrong !is null) {
            refuse(wrong);
        } else if (area.extent == Extent.endless) {
            refuse(BOUNDED_ZONE);
        } else if (!(pull.weight.atLow >= 0) || !(pull.weight.atHigh >= 0)) {
            refuse("a zone's weight is at least zero");
        } else {
            refuseBehind(builder.declareZone(frameOf(site), cellBoxOf(area), pull), "declares a zone too far behind its site: a placed structure stays near where it was placed");
        }
    }

    void room(Site site, Box area, RoomTag named) {
        const(char)[] wrong = boxRefusal(area, SiteRhythm(0, 0, 0, Repeat.always), column());
        if (wrong !is null) {
            refuse(wrong);
        } else if (area.extent == Extent.endless) {
            refuse("a room covers bounded heights: give its box a z range");
        } else if (!named.exists) {
            refuse("a room is named by the area it is");
        } else {
            refuseBehind(builder.declareRoom(frameOf(site), cellBoxOf(area), named), "names a room too far behind its site: a placed structure stays near where it was placed");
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

    void dropGroundAt(Site site, KindTag dropped, uint edges) {
        SiteFrame frame = frameOf(site);
        MaybeIndex!uint kind = builder.graph.horospheres.kindTagged(dropped);
        if (!isSprouting) {
            refuse("only a grown structure drops a ground: it has to be there before anyone looks past its corner");
        } else if (!kind.exists || builder.graph.horospheres.kinds.ptr[kind.value].form != HorosphereForm.dropped) {
            refuse("dropGround takes a kind of the dropped form");
        } else if (edges < LOWEST_RISE_EDGES || edges > ubyte.max) {
            refuse("a ground is dropped at least two edges");
        } else if (builder.graph.view.ensureSiteOrigin(frame).key.slot != builder.root || builder.graph.horospheres.hasHorospheresAt(builder.root)) {
            refuse("a ground is dropped from the grown structure's own corner");
        } else {
            Corner corner = cast(Corner) builder.graph.view.ensureSiteOrigin(frame).key.feature;
            SiteFrame down = builder.graph.view.moveToLevel(frame, 0);
            if (!(*builder.graph).dropGround(builder.root, corner, down, kind.value, cast(ubyte) edges)) {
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

    const(char)[] rollRefusal() const {
        if (rules > 0) {
            return RULE_CANNOT_ROLL;
        } else if (isSprouting) {
            return SPROUT_CANNOT_ROLL;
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

    double probeCrustAt(Site site) {
        return builder.graph.view.probeCrust(site, ROOT);
    }

    double probeReliefAt(Site site) {
        return builder.graph.view.probeRelief(site, ROOT);
    }

    double probeBottomAt(Site site) {
        return builder.graph.view.probeBottom(site, ROOT);
    }

    bool probePortAt(Site site) {
        rules += 1;
        bool port = builder.graph.view.probePort(calls, &declare.api, site, ROOT);
        rules -= 1;
        return port;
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

    double penFromFootAt(Pen pen) {
        return builder.graph.view.distanceFromFoot(pen, ROOT);
    }

    double gridKleinAt(double grid) const {
        return builder.graph.layout.gridToKlein(cast(float) grid);
    }

    void draw(Pen pen, Material material, double cells, double fromRadius, double toRadius, StrokeForm form, Profile profile) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_DRAWS);
        } else if (!(cells >= 0) || !(fromRadius > 0) || !(toRadius > 0)) {
            refuse(BAD_PEN_DRAW);
        } else {
            Graph* graph = builder.graph;
            double cell = cellLength();
            PenFrame frame = PenFrame.fromPen(pen);
            PlacedStroke placed = placedStroke(graph.view, frame.node, frame.frame, cells * cell, cast(float)(fromRadius * cell), cast(float)(toRadius * cell), material, form, profile);
            graph.structures.addStroke(graph.view, PaintOwner.init, placed.node, placed.stroke);
        }
    }

    void drawBox(Pen pen, Material material, double cells, Section section) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_DRAWS);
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
        memos.release();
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
    api.room = &passed!(mainHost, "room");
    api.dropGround = &passed!(mainHost, "dropGround", "dropGroundAt");
    api.probeBalance = &refused!(mainHost, "probeBalance", "only a horosphere's tiles have a plane below to balance against");
    api.probeLowerTaken = &refused!(mainHost, "probeLowerTaken", ONLY_RISEN_HAS_LOWER);
    api.probeLowerRising = &refused!(mainHost, "probeLowerRising", ONLY_RISEN_HAS_LOWER);
    api.probeSpot = &refused!(mainHost, "probeSpot", "only a room rule asks where a body is");
    api.retrace = &refused!(mainHost, "retrace", ONLY_ROOMS_RETRACE);
    api.emit = &refused!(mainHost, "emit", ONLY_LAMPS_EMIT);
    return api;
}

static assert(isComplete(mainApi(null)));
