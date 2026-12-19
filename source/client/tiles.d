module client.tiles;

import core.stdc.math : asin, asinh, atanhf, floorf;
import core.stdc.stdlib : calloc, free;
import base.array : Array;
import base.clock : Allowance, Deadline, nowMilliseconds;
import base.hashmap : HashMap, Present;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, higherOf, lowerOf;
import base.parallel : Executor, ParallelJob, Rank;
import base.splitmix : SplitMix;
import base.stdio : snprintf;
import client.structures : ONLY_LAMPS_EMIT, ONLY_ROOMS_RETRACE, apiEmitVoid;
import common.position : Position;
import client.structures : BAD_BOX_DRAW, apiLimbBoxed, apiPenKnown, apiPenLevel, boxSectionOf;
import client.structures : BAD_PEN_DRAW, MESSAGE_CAPACITY, ONLY_WORLD_FLATTENS, ONLY_WORLD_GIVES_KINDS, ONLY_WORLD_OPENS, ONLY_WORLD_ROOTS, ONLY_WORLD_SETS_LOAD_RADIUS, ONLY_WORLD_SETS_LOOK, ONLY_WORLD_SHAPES_GROUND, ONLY_WORLD_SOWS, ONLY_WORLD_TILES_EDGES,ONLY_WORLD_TILES_GROUND, ONLY_WORLD_TILES_VERTICES, ONLY_WORLD_TURNS_GRAVITY, PenFrame, RULE_CANNOT_ROLL, Refusing, SiteSpot, apiLimbBuilt, apiLimbFilled, apiPenStop, apiPenSurface, siteSpotOf, UNBOUNDED_PAINT, apiBottom, apiBuild, apiColumn, apiCrust, apiEdgeCells, apiFail, apiFailure, apiFill, apiForward, apiGridKlein, apiHash, apiLeaves, apiLimb, apiOwns, apiPaint, apiPenCrust, apiVoid, isLeastAround, apiPen, apiPenClearance, apiPenForward, apiPenHeight, apiPenRelief, apiPenOverLand, apiPenLift, apiPenRise, apiPenRoll, apiPenTurn, apiPick, apiPort, apiRandom, apiRelief, apiReplace, apiRising, apiSown, apiTurned, boxRefusal, cellBoxOf, cellLengthOf, columnOf, engineRhythm, ensureRisingTag, penCrust, probeBottom, probeCrust, probePort, probeRelief, unitNormal;
import client.sowing : SowCall, probeSown;
import common.graph : Exposure, Graph, NodeContent, NodeId;
import common.traversal : PAINT_MILLISECONDS;
import common.graph : Overlap, Quiet;
import common.view : Foresight, GraphView, ThreadViews;
import common.worldgen.blueprint : Blueprint, Brush, CellBox, Cover, LevelRange, LineEdge, LineKey, LineSpec, PLACER, Paint, PaintOwner, PaintResult,Rhythm, RouteStop, Routing, SiteLine, canonicalBox, canonicalRhythm, edgeOf, probeLineAhead;
import common.worldgen.horospheres : columnDistanceOf, edgeOf, isInFootCorridor, Fill, Ground, Grounds, Horosphere, HorosphereId, HorosphereRef, MOST_GROUNDS, ROOT, RiseMeasure, TileReach, ensureBalanceAlong, ensureGroundNode, ensureGrounds, ensureHeadroomAlong, ensureHorospheresAt, ensureMeasure, ensureMeasured, ensurePlaneIn, ensureSegmentSite, ensureSegmentsNear, madeReal, probeBelowBottom, probeBuried, probePaintedBy, probeReachedBy, storeMeasure;
import common.worldgen.plane : PlaneMeasure;
import common.worldgen.store : AheadPass, AheadStart, NodeMark, TileKey, edgeBit, holdsTouch;
import common.worldgen.strokes : PlacedStroke, Stroke, StrokeForm, StrokeReached, StrokeWalk, placedBox, placedStroke;
import common.worldgen.structure : columnPoint;
import common.worldgen.structure : CanonicalSite, ColumnSpot, EDGE_NODES, GROUND_RING, LineTouch, NODE_EDGES, SiteFrame, SlotTouch, addPendingTouch, canonicalOf, edgeCells, edgeLength, edgeSitesOf, ensureAroundEdge, ensureGroundRing, ensureSiteHash, faceSite, forwarded, frameOf, seedTouch, sideAxis, siteOf, sitePlacement, siteToNode, turnSite, walkTouch;
import common.node : ChunkLayout;
import base.vector3 : Vec3;
import geometry.honeycomb : CORNER_COUNT, FACE_COUNT, Face, NODE_RADIUS, cornerToNode;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.api.api : Shell;
import client.structures : ONLY_WORLD_SHELLS;
import plugins.api.api : Api, Box, Down, Heights, HorosphereForm, KindId, KindTag, Material, Pen, PortRule, Risen, Rising, RoomEdge, RoomRule, RoomTag, Section, Sight, Site, SitePart, Sowing, Span, Spot, Structure, Tile, Traced, Turn, Weight;
import plugins.api.api : ApiRhythm = Rhythm;
import plugins.api.api : Repeat;
import client.structures : BOUNDED_ZONE, isComplete;
import common.worldgen.blueprint : Spin, Turning, Zone, ZoneTurn, canonicalDown, canonicalTurn;

enum double INITIAL_MS_PER_TASK = PAINT_MILLISECONDS / 256;
enum double TILE_TASK_LEAST = 64;
enum double TILE_TASK_MOST = 4096;
enum uint PLAN_ROUNDS = 4;
enum double INITIAL_TASKS_PER_CANDIDATE = 4;
enum double LEAST_TASKS_PER_CANDIDATE = 0.25;
enum double PLAN_MARGIN = 1.5;
enum double LEAST_PLANNED = 16;
enum float CEILING_SLACK = 0.02f;
enum uint FACE_CORNERS = 5;
enum int CORNER_LINE_LEVELS = 8;
enum string TILE_CANNOT_PLACE = "a tile cannot place: tiles run in any order, so decide from site:hash";

enum TileSpan : ubyte {
    ground,
    edge,
}

immutable string[TileSpan.max + 1] SPAN_NAMES = [TileSpan.ground: "a ground's", TileSpan.edge: "the edge"];

enum TilePass : ubyte {
    first,
    restoring,
}

enum TaskEnd : ubyte {
    painted,
    failed,
    blocked,
}

enum StopKind : ubyte {
    route,
    entrance,
}

enum PlanEnd : ubyte {
    planned,
    blocked,
    buried,
}

enum Reached : ubyte {
    within,
    beyond,
}

enum AheadStage : ubyte {
    idle,
    planning,
    painting,
    merging,
}

enum Asking : ubyte {
    soon,
    first,
    covering,
}

enum Blocking : ubyte {
    paintedHere,
    deferred,
}

enum Census : ubyte {
    off,
    counting,
}

enum Burial : ubyte {
    judged,
    ignored,
}

enum Viewing : ubyte {
    perWorker,
    owning,
}

Viewing viewingOf(Executor executor) {
    if (executor.workers > 1) {
        return Viewing.perWorker;
    } else {
        return Viewing.owning;
    }
}

__gshared Census footprintCensus;

struct FootprintCount {
    uint brushes;
    uint strays;
}

__gshared FootprintCount footprintTotal;

struct TileCall {
    Tile tile;
    Array!ubyte data;
}

struct RoomCall {
    RoomEdge rule;
    Array!ubyte data;
}

struct PortCall {
    KindTag ground;
    double most;
    PortRule rule;
    Array!ubyte data;
}

struct FootCall {
    uint tag;
    TileCall call;
}

struct TileCalls {
    TileCall root;
    TileCall vertex;
    Array!TileCall edges;
    Array!TileCall kinds;
    Array!PortCall ports;
    Array!FootCall feet;
    Maybe!float edgeCeiling;
    Array!SowCall sowings;
    RoomCall room;

    bool hasRoot() const {
        return root.tile !is null;
    }

    bool hasEdge() const {
        return edges.length > 0;
    }

    MaybeIndex!uint footCallOf(KindTag ground) const {
        uint index = 0;
        while (index < feet.length && !(ground.exists && feet.ptr[index].tag == ground.value)) {
            index += 1;
        }
        if (index < feet.length) {
            return MaybeIndex!uint.of(index);
        } else {
            return MaybeIndex!uint.init;
        }
    }

    MaybeIndex!uint portCallOf(KindTag ground) const {
        uint index = 0;
        while (index < ports.length && ports.ptr[index].ground != ground) {
            index += 1;
        }
        if (index < ports.length) {
            return MaybeIndex!uint.of(index);
        } else {
            return MaybeIndex!uint.init;
        }
    }

    void release() {
        root.data.release();
        vertex.data.release();
        foreach (ref call; edges.slice()) {
            call.data.release();
        }
        edges.release();
        foreach (ref call; kinds.slice()) {
            call.data.release();
        }
        kinds.release();
        foreach (ref call; ports.slice()) {
            call.data.release();
        }
        ports.release();
        foreach (ref foot; feet.slice()) {
            foot.call.data.release();
        }
        feet.release();
        foreach (ref call; sowings.slice()) {
            call.release();
        }
        sowings.release();
        room.data.release();
    }
}

struct LineOutput {
    LineKey key;
    LineSpec spec;
    LevelRange edges;
}

struct BrushOutput {
    uint line;
    Brush brush;
    Material material;
}

struct TouchOutput {
    uint line;
    int level;
    NodeId[EDGE_NODES] nodes;
    LineTouch[EDGE_NODES] touches;
}

struct StopOutput {
    SiteFrame site;
    ColumnSpot spot;
    uint start;
    uint pathStart;
    uint pathLength;
    StopKind kind;
}

struct StrokeOutput {
    Stroke stroke;
    NodeId node;
    uint reachStart;
    uint reachCount;
}

struct ZoneOutput {
    uint line;
    Zone zone;
}

struct TileOutput {
    uint task;
    uint lineStart;
    uint lineCount;
    uint brushStart;
    uint brushCount;
    uint touchStart;
    uint touchCount;
    uint stopStart;
    uint stopCount;
    uint strokeStart;
    uint strokeCount;
    TaskEnd end;
    uint zoneStart;
    uint zoneCount;

    bool isBlank() const {
        return lineCount == 0 && brushCount == 0 && touchCount == 0 && stopCount == 0 && strokeCount == 0 && zoneCount == 0;
    }
}

struct TilePainter {
    Array!SiteLine known;
    Array!LineOutput lines;
    Array!BrushOutput brushes;
    Array!TouchOutput touches;
    Array!StopOutput stops;
    Array!StrokeOutput strokes;
    Array!ZoneOutput zones;
    Array!Face paths;
    Array!TileOutput outputs;
    Array!uint reached;
    Array!StrokeReached reaches;
    Array!StrokeReached probed;
    StrokeWalk walk;
    TileOutput current;
    TileReach reach;
    HorosphereId ground;
    TilePass pass;
    Array!ulong corners;
    int lineSlack;
    uint brushesCounted;
    uint strays;

    void clear() {
        lines.clear();
        brushes.clear();
        touches.clear();
        stops.clear();
        strokes.clear();
        zones.clear();
        paths.clear();
        outputs.clear();
        reaches.clear();
    }

    void begin(uint task, TilePass chosen, HorosphereId over, TileReach bound) {
        known.clear();
        reached.clear();
        ground = over;
        reach = bound;
        pass = chosen;
        current = TileOutput.init;
        current.task = task;
        current.lineStart = cast(uint) lines.length;
        current.brushStart = cast(uint) brushes.length;
        current.touchStart = cast(uint) touches.length;
        current.stopStart = cast(uint) stops.length;
        current.strokeStart = cast(uint) strokes.length;
        current.zoneStart = cast(uint) zones.length;
    }

    void finish(TaskEnd end) {
        current.lineCount = cast(uint) lines.length - current.lineStart;
        current.brushCount = cast(uint) brushes.length - current.brushStart;
        current.touchCount = cast(uint) touches.length - current.touchStart;
        current.stopCount = cast(uint) stops.length - current.stopStart;
        current.strokeCount = cast(uint) strokes.length - current.strokeStart;
        current.zoneCount = cast(uint) zones.length - current.zoneStart;
        current.end = end;
        outputs.append(current);
    }

    SiteLine* ensureLine(ref GraphView view, SiteFrame site) {
        uint index = 0;
        while (index < known.length && known.ptr[index].site != site) {
            index += 1;
        }
        if (index == known.length) {
            CanonicalSite canonical = view.canonicalOf(site);
            LineKey key = LineKey(view.idAt(canonical.line.node.value), canonical.line.lower, canonical.line.xSide, canonical.line.ySide);
            uint line = current.lineStart;
            while (line < lines.length && lines.ptr[line].key != key) {
                line += 1;
            }
            if (line == lines.length) {
                lines.append(LineOutput(key, canonical.line));
            }
            known.append(SiteLine(site, canonical.transform, line));
        }
        return &known.ptr[index];
    }

    PaintResult paint(ref GraphView view, SiteFrame site, CellBox box, Rhythm rhythm, Material material, Cover cover) {
        SiteLine* found = ensureLine(view, site);
        ubyte dimension = view.layout.dimension;
        CellBox canonical = canonicalBox(box, found.transform, dimension);
        int lowEdge = edgeOf(canonical.low.z, dimension);
        int highEdge = edgeOf(canonical.high.z, dimension);
        if (canonical.isEndless) {
            return PaintResult.endless;
        } else {
            Reached within = Reached.within;
            bool ahead = true;
            if (pass == TilePass.first) {
                const(uint)* existing = view.blueprint.lineIndex.find(lines.ptr[found.line].key);
                bool isClosed(SlotTouch around) {
                    if (!view.hasStructureAt(around.slot)) {
                        return false;
                    } else if (existing is null) {
                        return true;
                    } else {
                        LineTouch touch = around.touch;
                        touch.line = *existing;
                        return !(*view.graph).holdsTouch(around.slot, touch);
                    }
                }
                within = record(view, *found, lowEdge, highEdge);
                ahead = probeLineAhead!isClosed(view, *found, lines.ptr[found.line].spec, lowEdge, highEdge);
            }
            if (within == Reached.beyond) {
                return PaintResult.beyond;
            } else if (!ahead) {
                return PaintResult.behind;
            } else {
                if (footprintCensus == Census.counting && pass == TilePass.first && corners.length > 0) {
                    brushesCounted += 1;
                    if (!isThroughCorner(view, site, edgeOf(box.low.z, dimension) - lineSlack, edgeOf(box.high.z, dimension) + 1 + lineSlack)) {
                        strays += 1;
                    }
                }
                brushes.append(BrushOutput(found.line, Brush(canonical, canonicalRhythm(rhythm, found.transform, dimension), 0, Paint(MaybeIndex!ubyte.init, cover)), material));
                return PaintResult.painted;
            }
        }
    }

    PaintResult zone(ref GraphView view, SiteFrame site, CellBox box, Down down, Weight weight, ZoneTurn turn) {
        SiteLine* found = ensureLine(view, site);
        ubyte dimension = view.layout.dimension;
        CellBox canonical = canonicalBox(box, found.transform, dimension);
        if (canonical.isEndless) {
            return PaintResult.endless;
        } else {
            Reached within = Reached.within;
            if (pass == TilePass.first) {
                within = record(view, *found, edgeOf(canonical.low.z, dimension), edgeOf(canonical.high.z, dimension));
            }
            if (within == Reached.beyond) {
                return PaintResult.beyond;
            } else {
                Zone made = Zone(canonical, canonicalDown(down, found.transform), cast(float) weight.atLow, cast(float) weight.atHigh, PLACER, Spin.still, canonicalTurn(turn, box, found.transform, dimension));
                if (found.transform.zSign < 0) {
                    made.weightAtLow = cast(float) weight.atHigh;
                    made.weightAtHigh = cast(float) weight.atLow;
                }
                zones.append(ZoneOutput(found.line, made));
                return PaintResult.painted;
            }
        }
    }

    bool isThroughCorner(ref GraphView view, SiteFrame site, int low, int high) {
        int level = low;
        while (level <= high && !isCorner(view.ensureSiteHash(forwarded(site, level), SitePart.vertex))) {
            level += 1;
        }
        return level <= high;
    }

    bool isCorner(ulong vertex) const {
        size_t index = 0;
        while (index < corners.length && corners.ptr[index] != vertex) {
            index += 1;
        }
        return index < corners.length;
    }

    Reached record(ref GraphView view, ref SiteLine found, int lowEdge, int highEdge) {
        LineOutput* line = &lines.ptr[found.line];
        Reached within = Reached.within;
        if (!found.touched.contains(lowEdge, highEdge)) {
            const(uint)* existing = view.blueprint.lineIndex.find(line.key);
            SlotTouch edge = seedTouch(line.spec, found.line);
            foreach (level; lowEdge .. highEdge + 1) {
                bool fresh = existing is null || !view.blueprint.isEdgeTouched(LineEdge(*existing, level));
                if (fresh || reach.isBounded) {
                    edge = view.walkTouch(edge, line.spec, level);
                    TouchOutput touched = TouchOutput(found.line, level);
                    foreach (index, around; view.ensureAroundEdge(edge, line.spec)) {
                        touched.nodes[index] = view.idAt(around.slot);
                        touched.touches[index] = around.touch;
                        if (reach.isBounded && !probeReached(view, around.slot)) {
                            within = Reached.beyond;
                        }
                    }
                    if (fresh) {
                        touches.append(touched);
                    }
                }
            }
            found.touched.include(lowEdge, highEdge);
        }
        line.edges.widen(lowEdge, highEdge);
        return within;
    }

    bool probeReached(ref GraphView view, uint slot) {
        size_t index = 0;
        while (index < reached.length && reached.ptr[index] != slot) {
            index += 1;
        }
        if (index < reached.length) {
            return true;
        } else {
            bool within = view.probeReachedBy(slot, ground);
            if (within) {
                reached.append(slot);
            }
            return within;
        }
    }

    void stop(ref GraphView view, SiteFrame site, ColumnSpot spot, StopKind kind) {
        if (pass == TilePass.first) {
            uint pathStart = cast(uint) paths.length;
            uint start = view.pathTo(site.node, paths);
            stops.append(StopOutput(site, spot, start, pathStart, cast(uint) paths.length - pathStart, kind));
        }
    }

    void keepKnowing(ref GraphView view, uint reachStart) {
        size_t kept = reachStart;
        foreach (index; reachStart .. reaches.length) {
            StrokeReached reached = reaches.ptr[index];
            if (isKnownAt(view, view.slotOf(reached.node).value)) {
                reaches.ptr[kept] = reached;
                kept += 1;
            }
        }
        reaches.length = kept;
    }

    bool isKnownAt(ref GraphView view, uint slot) {
        const(HorosphereRef)[] near = view.ensureHorospheresAt(slot);
        size_t index = 0;
        while (index < near.length && near[index].horosphere != ground) {
            index += 1;
        }
        return index < near.length;
    }

    void stroke(ref GraphView view, PlacedStroke drawn) {
        uint reachStart = cast(uint) reaches.length;
        walk.reach(view, drawn.node, drawn.stroke, reaches);
        StrokeForm form = drawn.stroke.form;
        if ((form == StrokeForm.built || form == StrokeForm.filled || form == StrokeForm.boxed) && ground != ROOT) {
            keepKnowing(view, reachStart);
        }
        strokes.append(StrokeOutput(drawn.stroke, view.idAt(drawn.node), reachStart, cast(uint) reaches.length - reachStart));
    }

    bool isKnownAlong(ref GraphView view, PlacedStroke drawn) {
        if (ground == ROOT) {
            return true;
        } else {
            probed.clear();
            walk.reach(view, drawn.node, drawn.stroke, probed);
            size_t index = 0;
            while (index < probed.length && isKnownAt(view, view.slotOf(probed.ptr[index].node).value)) {
                index += 1;
            }
            return index == probed.length;
        }
    }

    void release() {
        known.release();
        lines.release();
        brushes.release();
        touches.release();
        stops.release();
        strokes.release();
        zones.release();
        paths.release();
        outputs.release();
        reached.release();
        reaches.release();
        probed.release();
        walk.release();
        corners.release();
    }
}

struct TileTask {
    TileKey key;
    uint start;
    uint pathStart;
    uint pathLength;
    MaybeIndex!uint record;
    HorosphereId horosphere;
    SiteFrame site;
    int segment;
    TileSpan span;
    TilePass pass;
}

struct PlannedTile {
    TileKey key;
    uint start;
    uint pathStart;
    uint pathLength;
    HorosphereId horosphere;
    SiteFrame site;
    int segment;
    TileSpan span;
}

struct PlanResult {
    uint candidate;
    uint tileStart;
    uint tileCount;
    PlanEnd end;
    Exposure exposure;
}

struct MeasuredRise {
    HorosphereId horosphere;
    RiseMeasure measure;
}

struct PlanOutputs {
    Array!PlannedTile tiles;
    Array!Face paths;
    Array!PlanResult results;
    Array!uint usedRecords;
    Array!MeasuredRise measures;

    void clear() {
        tiles.clear();
        paths.clear();
        results.clear();
        usedRecords.clear();
        measures.clear();
    }

    bool hasMeasure(HorosphereId horosphere) const {
        uint index = 0;
        while (index < measures.length && measures.ptr[index].horosphere != horosphere) {
            index += 1;
        }
        return index < measures.length;
    }

    void release() {
        tiles.release();
        paths.release();
        results.release();
        usedRecords.release();
        measures.release();
    }
}

bool isTiledBy(ref const Graph graph, ref const TileCalls calls, HorosphereId horosphere) {
    return callFor(graph, calls, horosphere).tile !is null || (horosphere == ROOT && calls.vertex.tile !is null) || (horosphere != ROOT && calls.footCallOf(graph.horospheres.tagOf(horosphere)).exists);
}

const(TileCall)* callFor(ref const Graph graph, ref const TileCalls calls, HorosphereId horosphere) {
    MaybeIndex!ubyte kind = graph.horospheres.kindOf(horosphere);
    if (kind.exists) {
        return &calls.kinds.ptr[kind.value];
    } else {
        return &calls.root;
    }
}

void visitTilesAt(alias onTile)(ref GraphView view, ref const TileCalls calls, uint slot) {
    bool bottomed = view.probeBelowBottom(slot);
    if (!bottomed) {
        if (isTiledBy(*view.graph, calls, ROOT) && view.horospheres.reachOf(ROOT).canReach(view.ensureState(slot).surface)) {
            foreach (face; view.ensureGroundRing(view.ensureGroundNode(slot, ROOT), Face.first)) {
                onTile(view.faceKey(face, Face.first), faceSite(face, Face.first), ROOT, 0, TileSpan.ground);
            }
        }
        size_t count = view.ensureHorospheresAt(slot).length;
        foreach (index; 0 .. count) {
            HorosphereRef near = view.horospheresAt(slot)[index];
            if (!view.isBlocked && isTiledBy(*view.graph, calls, near.horosphere)) {
                if (view.horospheres.isUpright(near.horosphere)) {
                    Span segments = view.ensureSegmentsNear(near);
                    foreach (segment; segments.low .. segments.high + 1) {
                        SiteFrame site = view.ensureSegmentSite(near.horosphere, segment);
                        onTile(view.segmentKey(site), site, near.horosphere, segment, TileSpan.ground);
                    }
                } else {
                    bool painted = view.probePaintedBy(slot, near);
                    if (painted) {
                        Face label = view.horospheres.horosphere(near.horosphere).label;
                        foreach (face; view.ensureGroundRing(view.ensureGroundNode(slot, near.horosphere), label)) {
                            onTile(view.faceKey(face, label), faceSite(face, label), near.horosphere, 0, TileSpan.ground);
                        }
                    }
                    if (calls.footCallOf(view.horospheres.tagOf(near.horosphere)).exists && view.horospheres.isInFootCorridor(near, view.edgeOf())) {
                        visitFootOwner!onTile(view, near.horosphere);
                    }
                }
            }
        }
        if (calls.hasEdge) {
            EdgeOwners owners;
            foreach (site; view.edgeSitesOf(slot)) {
                TileKey key = view.edgeKey(site);
                if (GraphView.isVirtual(site.node) || !view.graph.structures.at(site.node).isBlankEdge(key.feature)) {
                    const(OwnerGrounds)* owner = owners.ensure(view, calls, site.node);
                    if (!isOverCeiling(calls, site, *owner)) {
                        onTile(key, site, ROOT, 0, TileSpan.edge);
                    }
                }
            }
        }
    }
}

void visitFootOwner(alias onTile)(ref GraphView view, HorosphereId horosphere) {
    Face label = view.horospheres.labelOf(horosphere);
    SiteFrame foot = view.horospheres.horosphere(horosphere).foot;
    foreach (face; view.ensureGroundRing(view.ensureGroundNode(foot.node, horosphere), label)) {
        if (isFootOwner(view, faceSite(face, label), foot)) {
            onTile(view.faceKey(face, label), faceSite(face, label), horosphere, 0, TileSpan.ground);
        }
    }
}

bool isFootOwner(ref GraphView view, SiteFrame face, SiteFrame foot) {
    ulong vertex = view.ensureSiteHash(foot, SitePart.vertex);
    SiteFrame corner = face;
    uint index = 0;
    while (index < FACE_CORNERS && !(view.ensureSiteHash(corner, SitePart.vertex) == vertex && isLeastAround(view, corner, Turn.right))) {
        corner = view.turnSite(forwarded(corner, 1), Turn.right);
        index += 1;
    }
    return index < FACE_CORNERS;
}

struct OwnerGrounds {
    uint node;
    Grounds grounds;
    PlaneMeasure[MOST_GROUNDS] surfaces;
}

struct EdgeOwners {
    OwnerGrounds[NODE_EDGES] known = void;
    uint count;

    const(OwnerGrounds)* ensure(ref GraphView view, ref const TileCalls calls, uint node) {
        uint index = 0;
        while (index < count && known[index].node != node) {
            index += 1;
        }
        if (index == count) {
            OwnerGrounds* made = &known[index];
            made.node = node;
            made.grounds = view.ensureGrounds(node);
            if (calls.edgeCeiling.exists) {
                foreach (ground; 0 .. made.grounds.count) {
                    made.surfaces[ground] = made.grounds.items[ground].surface.measure();
                }
            }
            count += 1;
        }
        return &known[index];
    }
}

bool isOverCeiling(ref const TileCalls calls, SiteFrame site, ref const OwnerGrounds owner) {
    if (!calls.edgeCeiling.exists) {
        return false;
    } else {
        Point!float near = site.corner.cornerToNode * Point!float.origin();
        Point!float far = site.nextCorner().cornerToNode * Point!float.origin();
        float ceiling = calls.edgeCeiling.value + CEILING_SLACK;
        uint index = 0;
        while (index < owner.grounds.count && isClearOver(owner.grounds.items[index], owner.surfaces[index], index, near, far, ceiling)) {
            index += 1;
        }
        return index == owner.grounds.count;
    }
}

bool isClearOver(ref const Ground ground, ref const PlaneMeasure surface, uint index, Point!float near, Point!float far, float ceiling) {
    if (index > 0 && ground.fill == Fill.none) {
        return true;
    } else {
        return surface.distanceTo(near) > ceiling && surface.distanceTo(far) > ceiling;
    }
}

Risen risenOf(ref const Graph graph, HorosphereId horosphere, int segment) {
    Risen risen;
    risen.segment = segment;
    risen.tag = graph.horospheres.tagOf(horosphere);
    risen.form = graph.horospheres.formOf(horosphere);
    if (horosphere != ROOT) {
        const(Horosphere)* found = &graph.horospheres.horosphere(horosphere);
        risen.rising = Rising.risen;
        risen.foot = siteOf(found.foot);
        risen.edges = found.edges;
        risen.ground = found.ground;
        risen.balance = found.balance;
        risen.lower = graph.horospheres.tagOf(found.parent);
    }
    return risen;
}

uint slotAlong(View)(ref View view, uint start, const(Face)[] path) {
    uint slot = start;
    foreach (side; path) {
        slot = view.ensureNeighborSlot(slot, side);
    }
    return slot;
}

TileKey faceKey(ref const GraphView view, uint face, Face label) {
    return TileKey(view.idAt(face), label);
}

TileKey segmentKey(ref const GraphView view, SiteFrame site) {
    return TileKey(view.idAt(site.node), cast(ubyte)(FACE_COUNT + site.corner));
}

TileKey edgeKey(ref const GraphView view, SiteFrame site) {
    return TileKey(view.idAt(site.node), cast(ubyte)(FACE_COUNT + CORNER_COUNT + site.corner * 3 + sideAxis(site.corner, site.zSide())));
}

enum Probe : ubyte {
    crust,
    relief,
    bottom,
}

enum uint LEVEL_HASH_SHIFT = 16;

struct ProbeKey {
    Site site;
    HorosphereId over;
    Probe probe;

    size_t toHash() const {
        size_t place = ((cast(size_t) site.node * CORNER_COUNT + site.corner) * FACE_COUNT + site.xSide) * FACE_COUNT + site.ySide;
        return place ^ (cast(size_t) cast(uint) site.level << LEVEL_HASH_SHIFT) ^ (cast(size_t) over.bits * (Probe.max + 1) + probe);
    }
}

enum TileMode : ubyte {
    painting,
    emitting,
    asking,
}

enum string ROOM_RULE_PAINTS = "a room rule tells which room a place is in and paints nothing";

struct LampCell {
    NodeId node;
    Point!float at;
    Material material;
}

struct TileHost {
    TilePainter painter;
    PlanOutputs plan;
    HashMap!(ProbeKey, double) probes;
    GraphView* view;
    const(TileCalls)* calls;
    const(TileCalls)* running;
    TileMode mode;
    Burial burial;
    Array!LampCell lamps;
    Array!TileTask visited;
    Api api;
    SplitMix random;
    HorosphereId horosphere;
    int segment;
    TileSpan span;
    uint rules;
    uint askedSlot;
    Point!float asked;
    TaskEnd taskEnd;
    char[MESSAGE_CAPACITY] failure = 0;

    mixin Refusing;

    const(char)* rollRefusal() const {
        if (rules > 0) {
            return RULE_CANNOT_ROLL.ptr;
        } else {
            return null;
        }
    }

    void fail(const(char)* message) {
        taskEnd = TaskEnd.failed;
        if (failure[0] == 0) {
            snprintf(failure.ptr, failure.length, "%s (%s tile over horosphere %u of tag %x, segment %d)", message, SPAN_NAMES[span].ptr, horosphere.bits, view.horospheres.tagOf(horosphere).bits, segment);
        }
    }

    ref GraphView hostView() {
        return *view;
    }

    ubyte dimension() const {
        return view.layout.dimension;
    }

    Span column() const {
        return columnOf(dimension());
    }

    double cellLength() const {
        return cellLengthOf(view.layout);
    }

    void run(ref const Graph graph, GraphView* threadView, ref const TileTask task, const(Face)[] path, uint index) {
        view = threadView;
        uint node = (*view).slotAlong(task.start, path);
        TileReach reach = TileReach.init;
        if (task.span == TileSpan.ground) {
            reach = graph.horospheres.reachOf(task.horosphere);
        }
        painter.begin(index, task.pass, task.horosphere, reach);
        random = SplitMix(task.key.node.spice() ^ task.key.feature);
        bool failedBefore = failure[0] != 0;
        horosphere = task.horosphere;
        segment = task.segment;
        span = task.span;
        taskEnd = TaskEnd.painted;
        SiteFrame site = task.site;
        site.node = node;
        painter.corners.clear();
        painter.lineSlack = 0;
        if (footprintCensus == Census.counting) {
            noteCorners(graph, site, task);
        }
        final switch (task.span) {
            case TileSpan.ground:
                const(TileCall)* call = callFor(graph, *running, task.horosphere);
                Risen risen = risenOf(graph, task.horosphere, task.segment);
                if (call.tile !is null) {
                    call.tile(&api, siteOf(site), &risen, call.data.ptr);
                    takeRefusal();
                }
                runFoot(site, risen);
                if (task.horosphere == ROOT && running.vertex.tile !is null) {
                    runVertices(site, risen);
                }
                break;
            case TileSpan.edge:
                foreach (ref call; running.edges.slice()) {
                    horosphere = task.horosphere;
                    Risen risen = risenOf(graph, task.horosphere, task.segment);
                    call.tile(&api, siteOf(site), &risen, call.data.ptr);
                    takeRefusal();
                    runOverGrounds(graph, &call, site);
                }
                break;
        }
        if (view.isBlocked) {
            view.forget();
            probes.clear();
            taskEnd = TaskEnd.blocked;
            if (!failedBefore) {
                failure[0] = 0;
            }
        }
        painter.finish(taskEnd);
    }

    void noteCorners(ref const Graph graph, SiteFrame site, ref const TileTask task) {
        final switch (task.span) {
            case TileSpan.ground:
                if (!graph.horospheres.isUpright(task.horosphere)) {
                    painter.lineSlack = CORNER_LINE_LEVELS;
                    SiteFrame corner = site;
                    foreach (index; 0 .. FACE_CORNERS) {
                        SiteFrame upright = (*view).turnSite((*view).turnSite(corner, Turn.pitchUp), Turn.rollRight);
                        SiteFrame down = (*view).turnSite((*view).turnSite(upright, Turn.pitchUp), Turn.pitchUp);
                        painter.corners.append((*view).ensureSiteHash(corner, SitePart.vertex));
                        painter.corners.append((*view).ensureSiteHash(forwarded((*view).turnSite(forwarded(upright, 1), Turn.right), 1), SitePart.vertex));
                        painter.corners.append((*view).ensureSiteHash(forwarded((*view).turnSite(forwarded(down, 1), Turn.right), 1), SitePart.vertex));
                        corner = (*view).turnSite(forwarded(corner, 1), Turn.right);
                    }
                }
                break;
            case TileSpan.edge:
                painter.corners.append((*view).ensureSiteHash(site, SitePart.vertex));
                painter.corners.append((*view).ensureSiteHash(forwarded(site, 1), SitePart.vertex));
                break;
        }
    }

    void runFoot(SiteFrame face, ref const Risen risen) {
        MaybeIndex!uint foot = running.footCallOf(risen.tag);
        if (risen.hasRisen && foot.exists && isFootOwner(*view, face, frameOf(risen.foot))) {
            const(TileCall)* call = &running.feet.ptr[foot.value].call;
            if (footprintCensus == Census.counting) {
                painter.corners.clear();
                painter.corners.append((*view).ensureSiteHash(frameOf(risen.foot), SitePart.vertex));
                painter.lineSlack = risen.edges;
            }
            call.tile(&api, risen.foot, &risen, call.data.ptr);
            takeRefusal();
        }
    }

    void runVertices(SiteFrame face, ref const Risen risen) {
        SiteFrame corner = face;
        foreach (index; 0 .. FACE_CORNERS) {
            if (isLeastAround(*view, corner, Turn.right)) {
                if (footprintCensus == Census.counting) {
                    painter.corners.clear();
                    painter.corners.append((*view).ensureSiteHash(corner, SitePart.vertex));
                    painter.lineSlack = CORNER_LINE_LEVELS;
                }
                running.vertex.tile(&api, siteOf(corner), &risen, running.vertex.data.ptr);
                takeRefusal();
            }
            corner = (*view).turnSite(forwarded(corner, 1), Turn.right);
        }
    }

    void runOverGrounds(ref const Graph graph, const(TileCall)* call, SiteFrame site) {
        Grounds grounds = (*view).ensureGrounds(site.node);
        foreach (ground; grounds.items[1 .. grounds.count]) {
            if (ground.fill != Fill.none) {
                horosphere = ground.horosphere;
                Risen risen = risenOf(graph, ground.horosphere, 0);
                call.tile(&api, siteOf(site), &risen, call.data.ptr);
                takeRefusal();
            }
        }
    }

    void emit(Site site, Material material, Box area, ApiRhythm rhythm) {
        const(char)* wrong = boxRefusal(area, rhythm, column());
        if (wrong !is null) {
            refuse(wrong);
        } else {
            final switch (mode) {
                case TileMode.painting:
                case TileMode.asking:
                    refuse(ONLY_LAMPS_EMIT);
                    break;
                case TileMode.emitting:
                    emitCells(frameOf(site), material, area, engineRhythm(rhythm));
                    break;
            }
        }
    }

    void emitCells(SiteFrame site, Material material, Box area, Rhythm rhythm) {
        Motion!float placement = sitePlacement(site, view.layout);
        NodeId node = view.idAt(site.node);
        foreach (z; area.low.z .. area.high.z + 1) {
            if (rhythm.includes(z)) {
                foreach (y; area.low.y .. area.high.y + 1) {
                    foreach (x; area.low.x .. area.high.x + 1) {
                        Point!float at = placement * columnPoint(view.layout, ColumnSpot(x + 0.5f, y + 0.5f, z + 0.5f));
                        Position found = (*view).ensureNormalized(Position(node, Motion!float.shiftTo(at)));
                        lamps.append(LampCell(found.node, found.local * Point!float.origin(), material));
                    }
                }
            }
        }
    }

    TaskEnd emitAt(ref const Graph graph, GraphView* threadView, uint slot, ref HashMap!(TileKey, Present) done) {
        view = threadView;
        probes.clear();
        visited.clear();
        void onTile(TileKey key, SiteFrame site, HorosphereId over, int segment, TileSpan span) {
            if (done.find(key) is null) {
                visited.append(TileTask(key, site.node, 0, 0, MaybeIndex!uint.init, over, site, segment, span, TilePass.first));
            }
        }
        visitTilesAt!onTile(*view, *running, slot);
        TaskEnd end = TaskEnd.painted;
        if (view.isBlocked) {
            view.forget();
            probes.clear();
            end = TaskEnd.blocked;
        }
        size_t index = 0;
        while (end == TaskEnd.painted && index < visited.length) {
            const(TileTask)* task = &visited.ptr[index];
            if (done.find(task.key) is null) {
                painter.clear();
                run(graph, threadView, *task, null, 0);
                end = painter.outputs.ptr[0].end;
                if (end == TaskEnd.painted) {
                    done.insert(task.key, Present.init);
                }
            }
            index += 1;
        }
        return end;
    }

    void paint(Site site, Material material, Box area, ApiRhythm rhythm, Cover cover) {
        const(char)* wrong = boxRefusal(area, rhythm, column());
        if (wrong !is null) {
            refuse(wrong);
        } else {
            final switch (mode) {
                case TileMode.painting:
                    PaintResult result = painter.paint(*view, frameOf(site), cellBoxOf(area), engineRhythm(rhythm), material, cover);
                    if (result == PaintResult.endless) {
                        refuse(UNBOUNDED_PAINT);
                    } else if (result == PaintResult.behind) {
                        refuse("paints ground that is already built: a tile paints only near its face");
                    } else if (result == PaintResult.beyond) {
                        refuse("paints farther from its ground than the reach its world gave that ground's tile");
                    }
                    break;
                case TileMode.emitting:
                    refuse("a lamp tile emits its lamps and paints nothing");
                    break;
                case TileMode.asking:
                    refuse(ROOM_RULE_PAINTS);
                    break;
            }
        }
    }

    void zone(Site site, Box area, Down down, Weight weight, ZoneTurn turn) {
        const(char)* wrong = boxRefusal(area, ApiRhythm(0, 0, 0, Repeat.always), column());
        if (wrong !is null) {
            refuse(wrong);
        } else {
            final switch (mode) {
                case TileMode.painting:
                    PaintResult result = painter.zone(*view, frameOf(site), cellBoxOf(area), down, weight, turn);
                    if (result == PaintResult.endless) {
                        refuse(BOUNDED_ZONE);
                    } else if (result == PaintResult.beyond) {
                        refuse("declares a zone farther from its ground than the reach its world gave that ground's tile");
                    }
                    break;
                case TileMode.emitting:
                    refuse("a lamp tile emits its lamps and declares no zone");
                    break;
                case TileMode.asking:
                    refuse(ROOM_RULE_PAINTS);
                    break;
            }
        }
    }

    void aim(GraphView* owning, uint slot, Point!float point) {
        view = owning;
        mode = TileMode.asking;
        askedSlot = slot;
        asked = point;
        probes.clear();
    }

    RoomTag askRoom(RoomRule rule, HorosphereId over, SiteFrame site, int segmentAsked, Spot at) {
        horosphere = over;
        segment = segmentAsked;
        span = TileSpan.ground;
        Risen risen = risenOf(*view.graph, over, segmentAsked);
        RoomTag found = rule(&api, siteOf(site), &risen, at);
        takeRefusal();
        return found;
    }

    RoomTag askEdge(ref const RoomCall call, HorosphereId over, SiteFrame edge) {
        horosphere = over;
        segment = 0;
        span = TileSpan.edge;
        Risen risen = risenOf(*view.graph, over, 0);
        RoomTag found = call.rule(&api, siteOf(edge), &risen, call.data.ptr);
        takeRefusal();
        return found;
    }

    Spot spotAt(Site site) {
        if (mode != TileMode.asking) {
            refuse("only a room rule asks where a body is");
            return Spot.init;
        } else {
            ColumnSpot spot = (*view).spotIn(frameOf(site), askedSlot, asked);
            return Spot(spot.x, spot.y, spot.z);
        }
    }

    Traced retrace(Site site) {
        if (mode != TileMode.asking) {
            refuse(ONLY_ROOMS_RETRACE);
            return Traced.init;
        } else {
            SiteFrame frame = frameOf(site);
            if (view.horospheres.isUpright(horosphere)) {
                Point!float base = sitePlacement(frame, view.layout) * Point!float.origin();
                float height = (*view).ensurePlaneIn(horosphere, frame.node).distanceTo(base);
                SiteFrame traced = (*view).ensureSegmentSite(horosphere, cast(int) floorf(height / edgeLength(view.layout).value + 0.5f));
                return retraced(traced, (*view).segmentKey(traced));
            } else {
                Face label = view.horospheres.labelOf(horosphere);
                ulong face = (*view).ensureSiteHash(frame, SitePart.face);
                uint[GROUND_RING] ring = (*view).ensureGroundRing((*view).ensureGroundNode(frame.node, horosphere), label);
                uint index = 0;
                while (index < GROUND_RING && (*view).ensureSiteHash(faceSite(ring[index], label), SitePart.face) != face) {
                    index += 1;
                }
                if (index == GROUND_RING) {
                    refuse("retraces a site that lies on none of its ground's faces near it");
                    return Traced.init;
                } else {
                    return retraced(faceSite(ring[index], label), (*view).faceKey(ring[index], label));
                }
            }
        }
    }

    Traced retraced(SiteFrame site, TileKey key) {
        random = SplitMix(key.node.spice() ^ key.feature);
        const(TileCall)* call = callFor(*view.graph, *calls, horosphere);
        return Traced(siteOf(site), call.tile, call.data.ptr);
    }

    const(char)* drawRefusal() const {
        final switch (mode) {
            case TileMode.painting:
                return null;
            case TileMode.emitting:
                return "a lamp tile emits its lamps and draws nothing";
            case TileMode.asking:
                return ROOM_RULE_PAINTS;
        }
    }

    void stop(Site site, Spot spot, StopKind kind) {
        const(char)* wrong = drawRefusal();
        if (wrong !is null) {
            refuse(wrong);
        } else {
            painter.stop(*view, frameOf(site), ColumnSpot(spot.x, spot.y, spot.z), kind);
        }
    }

    void penStop(Pen pen) {
        const(char)* wrong = drawRefusal();
        if (wrong !is null) {
            refuse(wrong);
        } else {
            SiteSpot at = siteSpotOf(*view, PenFrame.fromPen(pen));
            painter.stop(*view, at.site, at.spot, StopKind.route);
        }
    }

    PenFrame ensurePen(Site site) {
        SiteFrame frame = frameOf(site);
        return PenFrame(sitePlacement(frame, view.layout).as!double(), unitNormal((*view).ensurePlaneIn(horosphere, frame.node)), frame.node);
    }

    double penCrustAt(Pen pen) {
        return (*view).penCrust(pen, horosphere);
    }

    double gridKleinAt(double grid) const {
        return view.layout.gridToKlein(cast(float) grid);
    }

    void draw(Pen pen, double cells, double fromRadius, double toRadius, Material material, StrokeForm form) {
        const(char)* wrong = drawRefusal();
        if (wrong !is null) {
            refuse(wrong);
        } else if (!(cells >= 0) || !(fromRadius > 0) || !(toRadius > 0)) {
            refuse(BAD_PEN_DRAW);
        } else {
            double cell = cellLength();
            PenFrame frame = PenFrame.fromPen(pen);
            painter.stroke(*view, placedStroke(*view, frame.node, frame.frame, cells * cell, cast(float)(fromRadius * cell), cast(float)(toRadius * cell), material, form));
        }
    }

    void drawBox(Pen pen, double cells, Section section, Material material) {
        const(char)* wrong = drawRefusal();
        if (wrong !is null) {
            refuse(wrong);
        } else if (!(cells >= 0) || !(section.acrossLow < section.acrossHigh) || !(section.upLow < section.upHigh)) {
            refuse(BAD_BOX_DRAW);
        } else {
            PenFrame frame = PenFrame.fromPen(pen);
            painter.stroke(*view, placedBox(*view, frame.node, frame.frame, cells * cellLength(), boxSectionOf(section, cellLength()), material));
        }
    }

    bool penKnownAt(Pen pen, double cells, Section section) {
        if (!(cells >= 0) || !(section.acrossLow < section.acrossHigh) || !(section.upLow < section.upHigh)) {
            refuse(BAD_BOX_DRAW);
            return false;
        } else {
            PenFrame frame = PenFrame.fromPen(pen);
            return painter.isKnownAlong(*view, placedBox(*view, frame.node, frame.frame, cells * cellLength(), boxSectionOf(section, cellLength()), Material.none));
        }
    }

    KindTag ensureRisingTagAt(Site site) {
        return (*view).ensureRisingTag(site, horosphere);
    }

    bool probePortAt(Site site) {
        rules += 1;
        bool port = (*view).probePort(*calls, &api, site, horosphere);
        rules -= 1;
        return port;
    }

    bool probeSownAt(Site site, Site* seeded) {
        rules += 1;
        bool sown = (*view).probeSown(*calls, &api, site, horosphere, seeded);
        rules -= 1;
        return sown;
    }

    double probeCrustAt(Site site) {
        ProbeKey key = ProbeKey(site, horosphere, Probe.crust);
        const(double)* known = probes.find(key);
        if (known !is null) {
            return *known;
        } else {
            double found = (*view).probeCrust(site, horosphere);
            probes.insert(key, found);
            return found;
        }
    }

    double probeBottomAt(Site site) {
        ProbeKey key = ProbeKey(site, horosphere, Probe.bottom);
        const(double)* known = probes.find(key);
        if (known !is null) {
            return *known;
        } else {
            double found = (*view).probeBottom(site, horosphere);
            probes.insert(key, found);
            return found;
        }
    }

    ref GraphView groundView() {
        return *view;
    }

    double probeReliefAt(Site site) {
        ProbeKey key = ProbeKey(site, horosphere, Probe.relief);
        const(double)* known = probes.find(key);
        if (known !is null) {
            return *known;
        } else {
            double found = (*view).probeRelief(site, horosphere);
            probes.insert(key, found);
            return found;
        }
    }

    void planCandidate(ref const Graph graph, GraphView* threadView, uint candidate, uint index) {
        view = threadView;
        uint tileStart = cast(uint) plan.tiles.length;
        PlanEnd end = PlanEnd.planned;
        Exposure exposure = Exposure.unjudged;
        if (!graph.isFinished(candidate)) {
            bool buried = false;
            if (burial == Burial.judged) {
                NodeContent content = graph.nodeAt(candidate).content;
                Exposure judged = graph.nodeAt(candidate).exposure;
                buried = judged == Exposure.buried;
                if (judged == Exposure.unjudged && (content == NodeContent.unknown || content == NodeContent.shallow)) {
                    buried = (*view).probeBuried(candidate);
                    exposure = Exposure.unburied;
                    if (buried) {
                        exposure = Exposure.buried;
                    }
                }
            }
            if (buried) {
                end = PlanEnd.buried;
            } else {
                void onTile(TileKey key, SiteFrame site, HorosphereId over, int segment, TileSpan span) {
                    planTile(graph, key, site, over, segment, span);
                }
                visitTilesAt!onTile(*view, *calls, candidate);
            }
        }
        if (view.isBlocked) {
            plan.tiles.length = tileStart;
            plan.results.append(PlanResult(index, tileStart, 0, PlanEnd.blocked));
            view.forget();
        } else {
            plan.results.append(PlanResult(index, tileStart, cast(uint) plan.tiles.length - tileStart, end, exposure));
            measureRises(graph, tileStart);
        }
    }

    void measureRises(ref const Graph graph, uint tileStart) {
        foreach (index; tileStart .. plan.tiles.length) {
            HorosphereId over = plan.tiles.ptr[index].horosphere;
            if (over != ROOT && !graph.horospheres.horosphere(over).isMeasured && !plan.hasMeasure(over)) {
                RiseMeasure measure = (*view).ensureMeasure(over);
                if (view.isBlocked) {
                    view.forget();
                } else {
                    plan.measures.append(MeasuredRise(over, measure));
                }
            }
        }
    }

    void planTile(ref const Graph graph, TileKey key, SiteFrame site, HorosphereId over, int segment, TileSpan span) {
        const(uint)* known = graph.structures.tiledFaces.find(key);
        if (known !is null) {
            plan.usedRecords.append(*known);
        }
        if (known is null || graph.structures.blueprint.tiles.ptr[*known].isDropped) {
            uint pathStart = cast(uint) plan.paths.length;
            uint start = view.pathTo(site.node, plan.paths);
            plan.tiles.append(PlannedTile(key, start, pathStart, cast(uint) plan.paths.length - pathStart, over, site, segment, span));
        }
    }

    void release() {
        painter.release();
        plan.release();
        lamps.release();
        visited.release();
        probes.release();
    }
}

TileHost* tileHost(const(Api)* api) {
    return cast(TileHost*) api.host;
}

ColumnSpot spotIn(ref const GraphView view, SiteFrame site, uint slot, Point!float point) {
    float edge = edgeLength(view.layout).value;
    Point!float inSite = view.siteToNode(site, slot).inverse() * point;
    float level = floorf(atanhf(inSite.v.c[2] / inSite.v.c[3]) / edge + 0.5f);
    Vec4!float onLevel = (Motion!float.shift(Vec3!float(0, 0, -level * edge)) * inSite).v;
    float across = signedGrid(view.layout, onLevel.c[0] / onLevel.c[3]);
    float along = signedGrid(view.layout, onLevel.c[1] / onLevel.c[3]);
    return ColumnSpot(across, along, level * edgeCells(view.layout.dimension) + signedGrid(view.layout, onLevel.c[2] / onLevel.c[3]));
}

float signedGrid(ref const ChunkLayout layout, float klein) {
    if (klein < 0) {
        return -layout.kleinToGrid(-klein);
    } else {
        return layout.kleinToGrid(klein);
    }
}

Spot tileSpot(const(Api)* api, Site site) {
    return tileHost(api).spotAt(site);
}

void tileRoomEdges(const(Api)* api, RoomEdge rule, const(void)* data, size_t size) {
    tileHost(api).refuse(ONLY_WORLD_TILES_EDGES);
}

void tileRoom(const(Api)* api, Site site, Box area, RoomTag room) {
    tileHost(api).refuse("only a structure names the rooms it builds, not a tile");
}

Api tileApi(TileHost* host) {
    Api api;
    api.host = host;
    api.failure = &apiFailure!tileHost;
    api.fail = &apiFail!tileHost;
    api.forward = &apiForward;
    api.turn = &apiTurned!tileHost;
    api.column = &apiColumn!tileHost;
    api.edgeCells = &apiEdgeCells!tileHost;
    api.pick = &apiPick!tileHost;
    api.random = &apiRandom!tileHost;
    api.probeHash = &apiHash!tileHost;
    api.paint = &apiPaint!tileHost;
    api.fill = &apiFill!tileHost;
    api.stop = &tileStop;
    api.penStop = &apiPenStop!tileHost;
    api.limbBuilt = &apiLimbBuilt!tileHost;
    api.entrance = &tileEntrance;
    api.place = &tilePlace;
    api.claim = &tileClaim;
    api.probeClaimed = &tileProbeClaimed;
    api.tile = &tileTile;
    api.tileEdges = &tileTileEdges;
    api.horosphere = &tileHorosphere;
    api.sunken = &tileSunken;
    api.openHorosphere = &tileOpenHorosphere;
    api.columnSite = &tileColumnSite;
    api.flatten = &tileFlatten;
    api.rooted = &tileRooted;
    api.invertGravity = &tileInvertGravity;
    api.loadRadius = &tileLoadRadius;
    api.probeRising = &apiRising!tileHost;
    api.probeBalance = &tileBalance;
    api.openPen = &apiPen!tileHost;
    api.penForward = &apiPenForward!tileHost;
    api.penTurn = &apiPenTurn;
    api.penRoll = &apiPenRoll;
    api.penLift = &apiPenLift;
    api.penRise = &apiPenRise;
    api.penHeight = &apiPenHeight!tileHost;
    api.limb = &apiLimb!tileHost;
    api.leaves = &apiLeaves!tileHost;
    api.build = &apiBuild!tileHost;
    api.look = &tileLook;
    api.worldLook = &tileWorldLook;
    api.risingKinds = &tileRisingKinds;
    api.landmark = &tileLandmark;
    api.under = &tileUnder;
    api.crust = &tileCrust;
    api.ports = &tilePorts;
    api.probePort = &apiPort!tileHost;
    api.thinCrust = &tileThinCrust;
    api.probeCrust = &apiCrust!tileHost;
    api.underCrust = &tileUnderCrust;
    api.abyss = &tileAbyss;
    api.edgeCeiling = &tileEdgeCeiling;
    api.probeRelief = &apiRelief!tileHost;
    api.replace = &apiReplace!tileHost;
    api.portRule = &tilePortRule;
    api.tileReach = &tileTileReach;
    api.hanging = &tileHanging;
    api.probeOwns = &apiOwns!tileHost;
    api.paintVoid = &apiVoid;
    api.foot = &tileFoot;
    api.tileVertices = &tileTileVertices;
    api.probeBottom = &apiBottom!tileHost;
    api.zone = &tileZone;
    api.grow = &tilePlace;
    api.dropGround = &tileDropGround;
    api.weigh = &tileWeigh;
    api.dress = &tileDress;
    api.heights = &tileHeights;
    api.sight = &tileSight;
    api.sow = &tileSow;
    api.probeSown = &apiSown!tileHost;
    api.bears = &tileBears;
    api.spinZone = &tileSpinZone;
    api.dropUnder = &tileDropUnder;
    api.penClearance = &apiPenClearance!tileHost;
    api.shell = &tileShell;
    api.emit = &tileEmit;
    api.emitVoid = &apiEmitVoid;
    api.lampEdges = &tileTileEdges;
    api.lampKind = &tileLampKind;
    api.gridKlein = &apiGridKlein!tileHost;
    api.penCrust = &apiPenCrust!tileHost;
    api.probeSpot = &tileSpot;
    api.roomEdges = &tileRoomEdges;
    api.room = &tileRoom;
    api.retrace = &tileRetrace;
    api.penRelief = &apiPenRelief!tileHost;
    api.limbFilled = &apiLimbFilled!tileHost;
    api.penSurface = &apiPenSurface!tileHost;
    api.turningZone = &tileTurningZone;
    api.penOverLand = &apiPenOverLand!tileHost;
    api.limbBoxed = &apiLimbBoxed!tileHost;
    api.penKnown = &apiPenKnown!tileHost;
    api.penLevel = &apiPenLevel!tileHost;
    return api;
}

static assert(isComplete(tileApi(null)));

Traced tileRetrace(const(Api)* api, Site site) {
    return tileHost(api).retrace(site);
}

void tileEmit(const(Api)* api, Site site, Material material, Box area, ApiRhythm rhythm) {
    tileHost(api).emit(site, material, area, rhythm);
}

void tileLampKind(const(Api)* api, KindId kind, Tile tile, const(void)* data, size_t size) {
    tileHost(api).refuse(ONLY_WORLD_GIVES_KINDS);
}

void tileShell(const(Api)* api, const(Shell)* shell) {
    tileHost(api).refuse(ONLY_WORLD_SHELLS);
}

void tileBears(const(Api)* api, KindId kind, double share, uint leastEdges) {
    tileHost(api).refuse(ONLY_WORLD_SHAPES_GROUND);
}

void tileSpinZone(const(Api)* api, Site site, Box area, Down down, Weight weight) {
    tileHost(api).refuse("only a structure lays a spinning zone, not a tile");
}

void tileDropUnder(const(Api)* api, KindId ground, KindId dropped, uint edges) {
    tileHost(api).refuse(ONLY_WORLD_OPENS);
}

void tileSow(const(Api)* api, const(Sowing)* sowing) {
    tileHost(api).refuse(ONLY_WORLD_SOWS);
}

void tileSight(const(Api)* api, const(Sight)* sight) {
    tileHost(api).refuse("only a structure declares what can be found, not a tile");
}

void tileWeigh(const(Api)* api, KindId kind, double weight) {
    tileHost(api).refuse(ONLY_WORLD_SHAPES_GROUND);
}

void tileDress(const(Api)* api, KindId kind, const(char)[] dress) {
    tileHost(api).refuse(ONLY_WORLD_SHAPES_GROUND);
}

void tileHeights(const(Api)* api, KindTag ground, Heights heights) {
    tileHost(api).refuse(ONLY_WORLD_SHAPES_GROUND);
}

void tileDropGround(const(Api)* api, Site site, KindId kind, uint edges) {
    tileHost(api).refuse(ONLY_WORLD_OPENS);
}

void tileZone(const(Api)* api, Site site, Box area, Down down, Weight weight) {
    tileHost(api).zone(site, area, down, weight, ZoneTurn.init);
}

void tileTurningZone(const(Api)* api, Site site, Box area, Down down, Down held, Span ramp, Weight weight) {
    tileHost(api).zone(site, area, down, weight, ZoneTurn(Turning.outward, held, ramp));
}

void tileTileVertices(const(Api)* api, Tile tile, const(void)* data, size_t size) {
    tileHost(api).refuse(ONLY_WORLD_TILES_VERTICES);
}

KindId tileHanging(const(Api)* api, double odds, uint under, uint edges, uint tag, Tile tile, const(void)* data, size_t size) {
    tileHost(api).refuse(ONLY_WORLD_GIVES_KINDS);
    return KindId.init;
}

void tileFoot(const(Api)* api, uint tag, Tile tile, const(void)* data, size_t size, double spread) {
    tileHost(api).refuse(ONLY_WORLD_GIVES_KINDS);
}

void tileTileReach(const(Api)* api, KindTag ground, double above, double below) {
    tileHost(api).refuse(ONLY_WORLD_SHAPES_GROUND);
}

void tilePortRule(const(Api)* api, KindTag ground, double most, PortRule rule, const(void)* data, size_t size) {
    tileHost(api).refuse(ONLY_WORLD_SHAPES_GROUND);
}

void tileEdgeCeiling(const(Api)* api, double cells) {
    tileHost(api).refuse(ONLY_WORLD_TILES_EDGES);
}

void tileStop(const(Api)* api, Site site, Spot spot) {
    tileHost(api).stop(site, spot, StopKind.route);
}

void tileEntrance(const(Api)* api, Site site, Spot spot) {
    tileHost(api).stop(site, spot, StopKind.entrance);
}

bool tilePlace(const(Api)* api, Site site, Structure structure, const(void)* data, size_t size) {
    tileHost(api).refuse(TILE_CANNOT_PLACE);
    return true;
}

bool tileClaim(const(Api)* api, Site site, SitePart part) {
    tileHost(api).refuse("a tile cannot claim: tiles run in any order, so decide from site:hash");
    return true;
}

bool tileProbeClaimed(const(Api)* api, Site site, SitePart part) {
    tileHost(api).refuse("a tile cannot read claims: tiles run in any order, so decide from site:hash");
    return false;
}

void tileTile(const(Api)* api, Tile tile, const(void)* data, size_t size) {
    tileHost(api).refuse(ONLY_WORLD_TILES_GROUND);
}

KindId tileHorosphere(const(Api)* api, double odds, HorosphereForm form, uint tag, Tile tile, const(void)* data, size_t size) {
    tileHost(api).refuse(ONLY_WORLD_GIVES_KINDS);
    return KindId.init;
}

KindId tileSunken(const(Api)* api, double odds, uint under, uint tag, Tile tile, const(void)* data, size_t size) {
    tileHost(api).refuse(ONLY_WORLD_GIVES_KINDS);
    return KindId.init;
}

void tileOpenHorosphere(const(Api)* api, Site site, KindId kind, uint edges) {
    tileHost(api).refuse(ONLY_WORLD_OPENS);
}

Site tileColumnSite(const(Api)* api, Site site) {
    tileHost(api).refuse("only the world's own structure opens horospheres, so only it asks for their frames");
    return site;
}

void tileRooted(const(Api)* api, KindId kind) {
    tileHost(api).refuse(ONLY_WORLD_ROOTS);
}

void tileTileEdges(const(Api)* api, Tile tile, const(void)* data, size_t size) {
    tileHost(api).refuse(ONLY_WORLD_TILES_EDGES);
}

void tileFlatten(const(Api)* api, Site site) {
    tileHost(api).refuse(ONLY_WORLD_FLATTENS);
}

void tileInvertGravity(const(Api)* api) {
    tileHost(api).refuse(ONLY_WORLD_TURNS_GRAVITY);
}

void tileLoadRadius(const(Api)* api, double units) {
    tileHost(api).refuse(ONLY_WORLD_SETS_LOAD_RADIUS);
}

int tileBalance(const(Api)* api, Site site, int most) {
    TileHost* host = tileHost(api);
    if (host.view.horospheres.isUpright(host.horosphere)) {
        host.refuse("only a ground that is a plane has others to balance against");
        return 0;
    } else if (most < 1) {
        host.refuse("balance looks at least one cell up");
        return 0;
    } else {
        SiteFrame tower = (*host.view).turnSite(frameOf(site), Turn.pitchUp);
        int clear = most;
        if (host.horosphere != ROOT) {
            clear = (*host.view).ensureBalanceAlong(tower, host.horosphere, most);
        }
        if (clear < 1) {
            return clear;
        } else {
            return (*host.view).ensureHeadroomAlong(tower, host.horosphere, clear);
        }
    }
}

void tileLook(const(Api)* api, KindId kind, const(char)[] look) {
    tileHost(api).refuse(ONLY_WORLD_SETS_LOOK);
}

void tileWorldLook(const(Api)* api, const(char)[] look) {
    tileHost(api).refuse(ONLY_WORLD_SETS_LOOK);
}

void tileRisingKinds(const(Api)* api, double odds) {
    tileHost(api).refuse(ONLY_WORLD_GIVES_KINDS);
}

void tileUnder(const(Api)* api, KindTag ground, const(char)[] look, double depth, double fog) {
    tileHost(api).refuse(ONLY_WORLD_SETS_LOOK);
}

void tileUnderCrust(const(Api)* api, KindTag ground, const(char)[] look, double edges, double fog) {
    tileHost(api).refuse(ONLY_WORLD_SETS_LOOK);
}

void tileCrust(const(Api)* api, KindTag ground, double edges) {
    tileHost(api).refuse(ONLY_WORLD_SHAPES_GROUND);
}

void tileThinCrust(const(Api)* api, KindTag ground, double edges) {
    tileHost(api).refuse(ONLY_WORLD_SHAPES_GROUND);
}

void tileAbyss(const(Api)* api, KindTag ground, double edges) {
    tileHost(api).refuse(ONLY_WORLD_SHAPES_GROUND);
}

void tilePorts(const(Api)* api, double odds) {
    tileHost(api).refuse(ONLY_WORLD_SHAPES_GROUND);
}

bool tileLandmark(const(Api)* api, uint index, Site site) {
    tileHost(api).refuse(TILE_CANNOT_PLACE);
    return false;
}

struct TileJob {
    Graph* graph;
    TileHost** hosts;
    const(TileTask)* tasks;
    const(Face)* paths;
    const(uint)* candidates;
    Viewing viewing;
    ThreadViews* views;

    GraphView* viewOf(uint worker) {
        final switch (viewing) {
            case Viewing.perWorker:
                return &(*views)[worker];
            case Viewing.owning:
                return &graph.view();
        }
    }
}

void runTileTask(void* context, size_t index, uint worker) {
    TileJob* job = cast(TileJob*) context;
    const(TileTask)* task = &job.tasks[index];
    job.hosts[worker].run(*job.graph, job.viewOf(worker), *task, job.paths[task.pathStart .. task.pathStart + task.pathLength], cast(uint) index);
}

void planCandidateTask(void* context, size_t index, uint worker) {
    TileJob* job = cast(TileJob*) context;
    job.hosts[worker].planCandidate(*job.graph, job.viewOf(worker), job.candidates[index], cast(uint) index);
}

struct TaskOutput {
    uint host;
    uint output;
}

struct TileWork {
    Array!(TileHost*) hosts;
    Array!TileTask tasks;
    Array!Face paths;
    Array!TaskOutput outputOf;
    Array!uint lineIndices;
    Array!uint lineFills;
    Array!uint brushOrder;
    Array!uint covered;
    Array!uint coveredNeeds;
    Array!uint planning;
    Array!uint blocked;
    HashMap!(TileKey, uint) taskOf;
    HashMap!(LineEdge, Present) usedEdges;
    Array!NodeId askedSoon;
    Array!NodeId askedFirst;
    Array!NodeId askedCovering;
    HashMap!(NodeId, Asking) asked;
    size_t soonHead;
    size_t firstHead;
    size_t coveringHead;
    ThreadViews views;
    const(TileCalls)* calls;
    TileJob planContext;
    ParallelJob planJob;
    TileJob paintContext;
    ParallelJob paintJob;
    Viewing viewing;
    AheadStage ahead;
    Burial burial;
    Burial staged;
    Maybe!double aheadAllowance;
    double msPerTask = INITIAL_MS_PER_TASK;
    double tasksPerCandidate = INITIAL_TASKS_PER_CANDIDATE;
    uint preparedTiles;
    uint fallbackTiles;
    uint repaintedTiles;
    uint replannedCandidates;
    char[MESSAGE_CAPACITY] failure = 0;

    bool hasFailed() const {
        return failure[0] != 0;
    }

    void ensureHosts(uint workers) {
        while (hosts.length < workers) {
            TileHost* host = cast(TileHost*) calloc(1, TileHost.sizeof);
            *host = TileHost.init;
            host.api = tileApi(host);
            host.calls = calls;
            host.running = calls;
            hosts.append(host);
        }
    }

    size_t taskBudget(Allowance allowance) const {
        if (allowance.tasks.exists) {
            return allowance.tasks.value;
        } else {
            return cast(size_t) clamped(allowance.milliseconds / msPerTask, TILE_TASK_LEAST, TILE_TASK_MOST);
        }
    }

    size_t candidatesFor(size_t room) const {
        return cast(size_t) higherOf(PLAN_MARGIN * room / higherOf(tasksPerCandidate, LEAST_TASKS_PER_CANDIDATE), LEAST_PLANNED);
    }

    void planTasks(ref Graph target, const(uint)[] candidates, Executor executor, size_t budget, Deadline deadline) {
        ensureHosts(executor.workers);
        covered.clear();
        coveredNeeds.clear();
        planning.clear();
        size_t next = 0;
        uint round = 0;
        while (!hasFailed && (planning.length > 0 || next < candidates.length) && round < PLAN_ROUNDS && tasks.length < budget && !deadline.hasPassed(nowMilliseconds())) {
            size_t taken = lowerOf(candidatesFor(budget - tasks.length), candidates.length - next);
            planning.appendAll(candidates[next .. next + taken]);
            next += taken;
            size_t made = planCandidates(target, executor, deadline);
            takePlans(target, budget);
            planning.clear();
            if (made > 0) {
                planning.appendAll(blocked.slice());
            }
            round += 1;
        }
        preparedTiles += cast(uint) tasks.length;
    }

    void learnPace(double start, size_t painted) {
        if (painted >= TILE_TASK_LEAST) {
            msPerTask = (nowMilliseconds() - start) / painted;
        }
    }

    bool isPipelined(ref const Graph target, Executor executor) const {
        return target.overlap == Overlap.pipelined && executor.workers > 1;
    }

    bool isSettled() const {
        return ahead == AheadStage.idle;
    }

    void request(ref Graph target, const(uint)[] candidates, Asking asking) {
        foreach (slot; candidates) {
            NodeId id = target.idAt(slot);
            const(Asking)* known = asked.find(id);
            if (known is null || (*known != Asking.covering && asking == Asking.covering)) {
                asked.insert(id, asking);
                final switch (asking) {
                    case Asking.soon:
                        askedSoon.append(id);
                        break;
                    case Asking.first:
                        askedFirst.append(id);
                        break;
                    case Asking.covering:
                        askedCovering.append(id);
                        break;
                }
            }
        }
    }

    void takeAsked(ref Graph target, ref Array!NodeId queue, ref size_t head, size_t limit) {
        while (head < queue.length && planning.length < limit) {
            NodeId id = queue.ptr[head];
            head += 1;
            asked.remove(id);
            MaybeIndex!uint slot = target.slotOf(id);
            if (slot.exists && !target.isFinished(slot.value) && !target.structures.at(slot.value).isCovered) {
                planning.append(slot.value);
            }
        }
        if (head == queue.length) {
            queue.clear();
            head = 0;
        }
    }

    void pump(ref Graph target, Executor executor) {
        if (ahead == AheadStage.planning && executor.harvest(&planJob)) {
            finishPlanning(target, executor);
        }
        if (ahead == AheadStage.painting && executor.harvest(&paintJob)) {
            finishPainting(target);
        }
        if (ahead == AheadStage.idle && !hasFailed && target.quiet == Quiet.flowing) {
            startPlanning(target, executor);
        }
    }

    void settle(ref Graph target, Executor executor) {
        if (ahead == AheadStage.planning) {
            executor.await(&planJob);
            finishPlanning(target, executor);
        }
        if (ahead == AheadStage.painting) {
            executor.await(&paintJob);
            finishPainting(target);
        }
    }

    void startPlanning(ref Graph target, Executor executor) {
        ensureHosts(executor.workers);
        covered.clear();
        coveredNeeds.clear();
        planning.clear();
        size_t limit = candidatesFor(cast(size_t) TILE_TASK_MOST);
        takeAsked(target, askedCovering, coveringHead, limit);
        staged = Burial.ignored;
        if (planning.length == 0) {
            staged = Burial.judged;
            takeAsked(target, askedFirst, firstHead, limit);
            takeAsked(target, askedSoon, soonHead, limit);
        }
        if (planning.length > 0) {
            burial = staged;
            preparePlanning(target, executor, Deadline.init);
            burial = Burial.judged;
            planJob.rank = Rank.background;
            executor.start(&planJob);
            ahead = AheadStage.planning;
        }
    }

    Asking askingAgain() const {
        final switch (staged) {
            case Burial.judged:
                return Asking.first;
            case Burial.ignored:
                return Asking.covering;
        }
    }

    void finishPlanning(ref Graph target, Executor executor) {
        ahead = AheadStage.merging;
        collectPlanning(target);
        takePlans(target, cast(size_t) TILE_TASK_MOST);
        request(target, blocked.slice(), askingAgain());
        planning.clear();
        preparedTiles += cast(uint) tasks.length;
        if (tasks.length > 0 && !hasFailed) {
            beginTasks(target, executor, Deadline.init);
            paintJob.rank = Rank.background;
            executor.start(&paintJob);
            ahead = AheadStage.painting;
        } else {
            clearTasks();
            markCovered(target, 0);
            ahead = AheadStage.idle;
        }
    }

    void finishPainting(ref Graph target) {
        ahead = AheadStage.merging;
        size_t painted = endTasks(target, paintJob.count, Blocking.deferred);
        clearTasks();
        markCovered(target, painted);
        foreach (index, slot; covered.slice()) {
            if (coveredNeeds.ptr[index] > painted) {
                request(target, (&slot)[0 .. 1], askingAgain());
            }
        }
        ahead = AheadStage.idle;
    }

    AheadStart paintAhead(ref Graph target, const(uint)[] candidates, Executor executor, Allowance allowance) {
        if (isPipelined(target, executor)) {
            request(target, candidates, Asking.soon);
            pump(target, executor);
        } else {
            settle(target, executor);
            Deadline deadline = paintDeadline(nowMilliseconds(), allowance);
            double start = nowMilliseconds();
            planTasks(target, candidates, executor, taskBudget(allowance), deadline);
            size_t painted = runTasks(target, executor, deadline, Blocking.deferred);
            markCovered(target, painted);
            learnPace(start, painted);
        }
        return AheadStart.painting;
    }

    void coverAll(ref Graph target, const(uint)[] slots, Executor executor, Deadline deadline) {
        if (isPipelined(target, executor)) {
            request(target, slots, Asking.covering);
            pump(target, executor);
        } else {
            settle(target, executor);
            burial = Burial.ignored;
            planTasks(target, slots, executor, cast(size_t) TILE_TASK_MOST, deadline);
            burial = Burial.judged;
            size_t painted = runTasks(target, executor, deadline, Blocking.deferred);
            markCovered(target, painted);
        }
    }

    AheadStart startAhead(ref Graph target, const(uint)[] candidates, Executor executor, Allowance allowance) {
        if (isPipelined(target, executor)) {
            request(target, candidates, Asking.soon);
            pump(target, executor);
            return AheadStart.none;
        } else {
            settle(target, executor);
            Deadline deadline = paintDeadline(nowMilliseconds(), allowance);
            planTasks(target, candidates, executor, taskBudget(allowance), deadline);
            if (tasks.length > 0 && !hasFailed) {
                aheadAllowance = Maybe!double.init;
                if (!allowance.tasks.exists) {
                    aheadAllowance = Maybe!double.of(allowance.milliseconds);
                }
                beginTasks(target, executor, Deadline.at(double.infinity));
                executor.start(&paintJob);
                ahead = AheadStage.painting;
                return AheadStart.painting;
            } else {
                clearTasks();
                markCovered(target, 0);
                return AheadStart.none;
            }
        }
    }

    AheadPass finishAhead(ref Graph target, Executor executor) {
        if (isPipelined(target, executor)) {
            pump(target, executor);
            return AheadPass.none;
        } else if (ahead == AheadStage.planning) {
            settle(target, executor);
            return AheadPass.finished;
        } else if (ahead == AheadStage.painting) {
            ahead = AheadStage.idle;
            if (!aheadAllowance.exists) {
                executor.join(&paintJob);
            } else if (executor.workers > 1) {
                executor.joinClaimed(&paintJob);
            } else {
                paintJob.deadline = Deadline.at(nowMilliseconds() + aheadAllowance.value);
                executor.join(&paintJob);
            }
            size_t painted = endTasks(target, paintJob.count, Blocking.deferred);
            clearTasks();
            markCovered(target, painted);
            return AheadPass.finished;
        } else {
            return AheadPass.none;
        }
    }

    Deadline paintDeadline(double start, Allowance allowance) const {
        if (allowance.tasks.exists) {
            return Deadline.init;
        } else {
            return Deadline.at(start + allowance.milliseconds);
        }
    }

    void takePlans(ref Graph target, size_t budget) {
        size_t before = tasks.length;
        blocked.clear();
        size_t index = 0;
        while (index < planJob.count && tasks.length < budget) {
            const(TileHost)* host = hosts.ptr[outputOf.ptr[index].host];
            PlanResult result = host.plan.results.ptr[outputOf.ptr[index].output];
            if (result.end == PlanEnd.blocked) {
                replannedCandidates += 1;
                blocked.append(planning.ptr[index]);
            } else if (result.end == PlanEnd.buried) {
                target.nodeAt(planning.ptr[index]).content = NodeContent.deep;
            } else {
                uint needs = 0;
                foreach (tile; host.plan.tiles.ptr[result.tileStart .. result.tileStart + result.tileCount]) {
                    MaybeIndex!uint task = addTask(target, tile.key, tile.start, host.plan.paths.ptr[tile.pathStart .. tile.pathStart + tile.pathLength], tile.horosphere, tile.site, tile.segment, tile.span);
                    if (task.exists) {
                        needs = higherOf(needs, task.value + 1);
                    }
                }
                covered.append(planning.ptr[index]);
                coveredNeeds.append(needs);
            }
            index += 1;
        }
        if (index > 0) {
            tasksPerCandidate = cast(double)(tasks.length - before) / index;
        }
    }

    void markCovered(ref Graph target, size_t painted) {
        if (!hasFailed) {
            foreach (index, slot; covered.slice()) {
                if (coveredNeeds.ptr[index] <= painted) {
                    target.structures.at(slot).marks.set(NodeMark.covered);
                }
            }
        }
    }

    size_t planCandidates(ref Graph target, Executor executor, Deadline deadline) {
        preparePlanning(target, executor, deadline);
        executor.run(&planJob);
        return collectPlanning(target);
    }

    void preparePlanning(ref Graph target, Executor executor, Deadline deadline) {
        foreach (host; hosts.slice()) {
            host.plan.clear();
            host.burial = burial;
        }
        viewing = viewingOf(executor);
        if (viewing == Viewing.perWorker) {
            views.begin(target, executor.workers, Foresight.provisional);
        }
        planContext = TileJob(&target, hosts.ptr, null, null, planning.ptr, viewing, &views);
        planJob = ParallelJob(&planCandidateTask, &planContext, deadline, planning.length);
    }

    size_t collectPlanning(ref Graph target) {
        size_t made = 0;
        if (viewing == Viewing.perWorker) {
            made = views.finish(target);
        }
        outputOf.resize(planning.length);
        foreach (hostIndex, host; hosts.slice()) {
            foreach (record; host.plan.usedRecords.slice()) {
                target.structures.blueprint.useTile(record);
            }
            if (viewing == Viewing.perWorker) {
                GraphView* seen = &views[cast(uint) hostIndex];
                foreach (ref tile; host.plan.tiles.slice()) {
                    tile.horosphere = madeReal(target, *seen, tile.horosphere);
                }
                foreach (ref measured; host.plan.measures.slice()) {
                    measured.horosphere = madeReal(target, *seen, measured.horosphere);
                }
            }
            foreach (measured; host.plan.measures.slice()) {
                if (!target.horospheres.horosphere(measured.horosphere).isMeasured) {
                    target.storeMeasure(measured.horosphere, measured.measure);
                }
            }
            foreach (resultIndex, result; host.plan.results.slice()) {
                outputOf.ptr[result.candidate] = TaskOutput(cast(uint) hostIndex, cast(uint) resultIndex);
                if (result.exposure != Exposure.unjudged && target.nodeAt(planning.ptr[result.candidate]).exposure == Exposure.unjudged) {
                    target.nodeAt(planning.ptr[result.candidate]).exposure = result.exposure;
                }
            }
        }
        return made;
    }

    void takeFailure(const(TileHost)* host) {
        failure = host.failure;
    }

    void clearTasks() {
        tasks.clear();
        paths.clear();
        taskOf.clear();
    }

    MaybeIndex!uint addTask(ref Graph target, TileKey key, uint start, const(Face)[] path, HorosphereId horosphere, SiteFrame site, int segment, TileSpan span) {
        const(uint)* queued = taskOf.find(key);
        const(uint)* known = target.structures.tiledFaces.find(key);
        if (queued !is null) {
            return MaybeIndex!uint.of(*queued);
        } else if (known is null || target.structures.blueprint.tiles.ptr[*known].isDropped) {
            MaybeIndex!uint record;
            TilePass pass = TilePass.first;
            if (known !is null) {
                record = MaybeIndex!uint.of(*known);
                target.structures.blueprint.tiles.ptr[record.value].horosphere = horosphere;
                pass = TilePass.restoring;
            }
            if (horosphere != ROOT) {
                target.horospheres.horospheres.ptr[horosphere.index].tiles += 1;
                target.ensureMeasured(horosphere);
            }
            uint index = cast(uint) tasks.length;
            taskOf.insert(key, index);
            tasks.append(TileTask(key, start, cast(uint) paths.length, cast(uint) path.length, record, horosphere, site, segment, span, pass));
            paths.appendAll(path);
            return MaybeIndex!uint.of(index);
        } else {
            return MaybeIndex!uint.init;
        }
    }

    uint ensureRecord(ref Graph target, ref const TileTask task, uint face) {
        Blueprint* blueprint = &target.structures.blueprint;
        if (task.record.exists) {
            blueprint.reviveTile(task.record.value);
            target.structures.linkTile(face, task.record.value);
            return task.record.value;
        } else {
            uint record = blueprint.addTile(task.key.node, task.key.feature, task.horosphere);
            target.structures.tiledFaces.insert(task.key, record);
            target.structures.linkTile(face, record);
            return record;
        }
    }

    void apply(ref Graph target, ref const TileTask task, ref const TilePainter painter, TileOutput output) {
        uint face = target.slotAlong(task.start, paths.ptr[task.pathStart .. task.pathStart + task.pathLength]);
        if (task.span == TileSpan.edge && output.isBlank) {
            target.structures.at(face).blankEdges |= edgeBit(task.key.feature);
        } else {
            keep(target, task, ensureRecord(target, task, face), painter, output);
        }
    }

    size_t runTasks(ref Graph target, Executor executor, Deadline deadline, Blocking blocking) {
        assert(ahead == AheadStage.idle);
        size_t painted = 0;
        if (tasks.length > 0 && !hasFailed) {
            beginTasks(target, executor, deadline);
            executor.run(&paintJob);
            painted = endTasks(target, paintJob.count, blocking);
        }
        clearTasks();
        return painted;
    }

    void beginTasks(ref Graph target, Executor executor, Deadline deadline) {
        ensureHosts(executor.workers);
        foreach (host; hosts.slice()) {
            host.painter.clear();
            host.probes.clear();
        }
        viewing = viewingOf(executor);
        if (viewing == Viewing.perWorker) {
            views.begin(target, executor.workers, Foresight.provisional);
        }
        paintContext = TileJob(&target, hosts.ptr, tasks.ptr, paths.ptr, null, viewing, &views);
        paintJob = ParallelJob(&runTileTask, &paintContext, deadline, tasks.length);
    }

    size_t endTasks(ref Graph target, size_t painted, Blocking blocking) {
        if (viewing == Viewing.perWorker) {
            views.finish(target);
        }
        foreach (host; hosts.slice()) {
            footprintTotal.brushes += host.painter.brushesCounted;
            footprintTotal.strays += host.painter.strays;
            host.painter.brushesCounted = 0;
            host.painter.strays = 0;
        }
        outputOf.resize(painted);
        foreach (hostIndex, host; hosts.slice()) {
            foreach (outputIndex, output; host.painter.outputs.slice()) {
                outputOf.ptr[output.task] = TaskOutput(cast(uint) hostIndex, cast(uint) outputIndex);
            }
        }
        foreach (ref task; tasks.slice()[painted .. $]) {
            if (task.horosphere != ROOT) {
                target.horospheres.horospheres.ptr[task.horosphere.index].tiles -= 1;
            }
        }
        size_t complete = painted;
        size_t index = 0;
        while (index < painted && !hasFailed) {
            TileHost* host = hosts.ptr[outputOf.ptr[index].host];
            TileOutput output = host.painter.outputs.ptr[outputOf.ptr[index].output];
            if (output.end == TaskEnd.blocked && blocking == Blocking.deferred) {
                repaintedTiles += 1;
                complete = lowerOf(complete, index);
                if (tasks.ptr[index].horosphere != ROOT) {
                    target.horospheres.horospheres.ptr[tasks.ptr[index].horosphere.index].tiles -= 1;
                }
            } else {
                if (output.end == TaskEnd.blocked) {
                    output = runHere(target, host, cast(uint) index);
                }
                final switch (output.end) {
                    case TaskEnd.failed:
                        takeFailure(host);
                        break;
                    case TaskEnd.painted:
                        apply(target, tasks.ptr[index], host.painter, output);
                        break;
                    case TaskEnd.blocked:
                        assert(false);
                }
            }
            index += 1;
        }
        foreach (host; hosts.slice()) {
            host.painter.reaches.release();
        }
        return complete;
    }

    TileOutput runHere(ref Graph target, TileHost* host, uint index) {
        const(TileTask)* task = &tasks.ptr[index];
        repaintedTiles += 1;
        host.run(target, &target.view(), *task, paths.ptr[task.pathStart .. task.pathStart + task.pathLength], index);
        return host.painter.outputs.ptr[host.painter.outputs.length - 1];
    }

    void keep(ref Graph target, ref const TileTask task, uint record, ref const TilePainter painter, TileOutput output) {
        Blueprint* blueprint = &target.structures.blueprint;
        lineIndices.resize(output.lineCount);
        uint[] lines = lineIndices.slice();
        foreach (local; 0 .. output.lineCount) {
            const(LineOutput)* line = &painter.lines.ptr[output.lineStart + local];
            LineSpec spec = line.spec;
            spec.node = MaybeIndex!uint.init;
            uint index = blueprint.ensureLine(spec, line.key.node);
            blueprint.lines.ptr[index].edges.widen(line.edges);
            lines[local] = index;
        }
        const(BrushOutput)[] painted = painter.brushes.ptr[output.brushStart .. output.brushStart + output.brushCount];
        blueprint.tiles.ptr[record].painted.brushes.reserve(output.brushCount);
        lineFills.resize(output.lineCount + 1);
        lineFills.slice()[] = 0;
        foreach (made; painted) {
            lineFills.ptr[made.line - output.lineStart + 1] += 1;
        }
        foreach (local; 0 .. output.lineCount) {
            lineFills.ptr[local + 1] += lineFills.ptr[local];
        }
        brushOrder.resize(output.brushCount);
        foreach (index, made; painted) {
            uint local = made.line - output.lineStart;
            brushOrder.ptr[lineFills.ptr[local]] = cast(uint) index;
            lineFills.ptr[local] += 1;
        }
        foreach (index; brushOrder.slice()) {
            const(BrushOutput)* made = &painted[index];
            Brush brush = made.brush;
            brush.order = index;
            brush.paint.material = blueprint.ensurePaint(made.material);
            blueprint.addBrush(PaintOwner.ofTile(record), PLACER, lines[made.line - output.lineStart], brush);
        }
        foreach (ref made; painter.zones.ptr[output.zoneStart .. output.zoneStart + output.zoneCount]) {
            blueprint.addTileZone(record, lines[made.line - output.lineStart], made.zone);
        }
        foreach (touched; painter.touches.ptr[output.touchStart .. output.touchStart + output.touchCount]) {
            uint line = lines[touched.line - output.lineStart];
            if (!blueprint.isEdgeTouched(LineEdge(line, touched.level))) {
                LineTouch[EDGE_NODES] touches = touched.touches;
                foreach (corner; 0 .. EDGE_NODES) {
                    touches[corner].line = line;
                    target.addPendingTouch(touched.nodes[corner], touches[corner]);
                }
                blueprint.touchEdge(LineEdge(line, touched.level), touched.nodes, touches);
            }
        }
        if (task.pass == TilePass.first) {
            useEdges(blueprint, record, painted, lines, output.lineStart);
        }
        if (output.stopCount > 0) {
            blueprint.tiles.ptr[record].routing = Routing.stops;
        }
        foreach (stop; painter.stops.ptr[output.stopStart .. output.stopStart + output.stopCount]) {
            uint slot = target.slotAlong(stop.start, painter.paths.ptr[stop.pathStart .. stop.pathStart + stop.pathLength]);
            SiteFrame site = stop.site;
            site.node = slot;
            if (stop.kind == StopKind.route) {
                blueprint.route.append(RouteStop(site, stop.spot));
                target.reference(slot);
            } else if (!blueprint.entrance.exists) {
                blueprint.entrance = Maybe!RouteStop.of(RouteStop(site, stop.spot));
                target.reference(slot);
            }
        }
        foreach (ref drawn; painter.strokes.ptr[output.strokeStart .. output.strokeStart + output.strokeCount]) {
            target.structures.addReachedStroke(PaintOwner.ofTile(record), drawn.node, drawn.stroke, painter.reaches.ptr[drawn.reachStart .. drawn.reachStart + drawn.reachCount]);
        }
        blueprint.useTile(record);
        if (task.pass == TilePass.restoring) {
            blueprint.restoredTiles += 1;
        }
    }

    void useEdges(Blueprint* blueprint, uint tile, const(BrushOutput)[] painted, const(uint)[] lines, uint lineStart) {
        Array!LineEdge* edges = &blueprint.tiles.ptr[tile].edges;
        usedEdges.clear();
        foreach (edge; edges.slice()) {
            usedEdges.insert(edge, Present.init);
        }
        foreach (ref made; painted) {
            uint line = lines[made.line - lineStart];
            foreach (level; edgeOf(made.brush.box.low.z, blueprint.dimension) .. edgeOf(made.brush.box.high.z, blueprint.dimension) + 1) {
                LineEdge edge = LineEdge(line, level);
                if (usedEdges.find(edge) is null) {
                    usedEdges.insert(edge, Present.init);
                    blueprint.useEdge(edge);
                    edges.append(edge);
                }
            }
        }
    }

    void release() {
        foreach (host; hosts.slice()) {
            host.release();
            free(host);
        }
        hosts.release();
        tasks.release();
        paths.release();
        outputOf.release();
        lineIndices.release();
        lineFills.release();
        brushOrder.release();
        covered.release();
        coveredNeeds.release();
        planning.release();
        blocked.release();
        taskOf.release();
        usedEdges.release();
        askedSoon.release();
        askedFirst.release();
        askedCovering.release();
        asked.release();
        views.release();
    }
}
