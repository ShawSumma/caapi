module client.tilepaint;

import base.array : Array;
import base.hashmap : HashMap;
import base.maybe : MaybeIndex;
import client.calls : TileCall, TileCalls;
import client.hosting : isLeastAround;
import common.graph : Exposure, Graph, NodeId;
import common.view : GraphView;
import common.worldgen.blueprint : Brush, CellBox, LevelRange, LineEdge, LineKey, LineSpec, PLACER, Paint, PaintResult, Rhythm, SiteLine, Zone, canonicalBox, canonicalRhythm, canonicalZone, edgeOf, probeLineAhead;
import common.worldgen.burial : isOnFootLine, probePaintedBy, probeReachedBy;
import common.worldgen.gravity : probeBelowBottom;
import common.worldgen.horospheres : Fill, Ground, Grounds, Horosphere, HorosphereId, HorosphereRef, MOST_GROUNDS, ROOT, TileReach, edgeOf, ensureGroundNode, ensureGrounds, ensureHorospheresAt, isInCrown, isInFootCorridor, isWithinColumn, lineDistanceOf;
import common.worldgen.measure : RiseMeasure, ensureSegmentSite, ensureSegmentsNear;
import common.worldgen.plane : PlaneMeasure;
import common.worldgen.store : FIRST_CROWN_FEATURE, FIRST_EDGE_FEATURE, FIRST_FOOT_FEATURE, TileKey, holdsTouch;
import common.worldgen.strokes : PlacedStroke, Stroke, StrokeForm, StrokeReached, StrokeWalk;
import common.worldgen.structure : CanonicalSite, ColumnSpot, EDGE_NODES, LineTouch, NODE_EDGES, SiteFrame, SlotTouch, canonicalOf, edgeSitesOf, ensureAroundEdge, ensureGroundRing, ensureSiteHash, faceSite, forwarded, groundSite, rootedCorner, seedTouch,sideAxis, siteOf, turnSite, walkTouch;
import common.material : Material;
import common.worldgen.grounds : Risen, Rising;
import common.worldgen.site : Cover, Pull, Site, SitePart, Span, Turn;
import common.worldgen.tags : KindTag;
import geometry.honeycomb : CORNER_COUNT, Corner, FACE_COUNT, Face, cornerToNode, faces;
import geometry.lorentz : Point;

enum float CEILING_SLACK = 0.02f;
enum uint FACE_CORNERS = 5;
enum int CORNER_LINE_LEVELS = 8;
enum float ON_AXIS = 0.02f;

enum TileSpan : ubyte {
    ground,
    edge,
    foot,
    crown,
}

immutable string[TileSpan.max + 1] SPAN_NAMES = [TileSpan.ground: "a ground's", TileSpan.edge: "the edge", TileSpan.foot: "a trunk's foot", TileSpan.crown: "a crown's"];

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

enum Census : ubyte {
    off,
    counting,
}

enum Burial : ubyte {
    judged,
    ignored,
}

struct FootprintCount {
    uint brushes;
    uint strays;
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

enum Probe : ubyte {
    crust,
    relief,
    bottom,
}

enum uint LEVEL_HASH_SHIFT = 16;

struct ProbeKey {
    uint node;
    int level;
    HorosphereId over;
    ubyte corner;
    ubyte along;
    byte sign;
    Probe probe;

    static ProbeKey of(SiteFrame site, HorosphereId over, Probe probe) {
        ProbeKey key = ProbeKey(site.node, site.level, over, site.corner);
        key.probe = probe;
        if (site.level != 0) {
            key.along = site.zSide();
            key.sign = site.zSign;
        }
        return key;
    }

    size_t toHash() const {
        size_t place = ((cast(size_t) node * CORNER_COUNT + corner) * FACE_COUNT + along) * 2 + (sign < 0);
        return place ^ (cast(size_t) cast(uint) level << LEVEL_HASH_SHIFT) ^ (cast(size_t) over.bits * (Probe.max + 1) + probe);
    }
}

struct TilePainter {
    HashMap!(ProbeKey, double) probes;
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
    TileSpan span;
    SiteFrame site;
    TilePass pass;
    Array!ulong corners;
    int lineSlack;
    uint brushesCounted;
    uint strays;
    Census census;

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

    void begin(uint task, TilePass chosen, HorosphereId over, TileSpan spanned, TileReach bound, SiteFrame from) {
        site = from;
        known.clear();
        reached.clear();
        ground = over;
        span = spanned;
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
                if (census == Census.counting && pass == TilePass.first && corners.length > 0) {
                    brushesCounted += 1;
                    if (!isThroughCorner(view, site, edgeOf(box.low.z, dimension) - lineSlack, edgeOf(box.high.z, dimension) + 1 + lineSlack)) {
                        strays += 1;
                    }
                }
                brushes.append(BrushOutput(found.line, Brush(canonical, canonicalRhythm(rhythm, found.transform, dimension), 0, Paint(MaybeIndex!ushort.init, cover)), material));
                return PaintResult.painted;
            }
        }
    }

    PaintResult zone(ref GraphView view, SiteFrame site, CellBox box, Pull pull) {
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
                zones.append(ZoneOutput(found.line, canonicalZone(box, canonical, found.transform, dimension, pull, PLACER)));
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
        return index < near.length && isPlannedFrom(view, slot, near[index]);
    }

    bool isPlannedFrom(ref GraphView view, uint slot, HorosphereRef near) const {
        if (!view.horospheres.isUpright(ground)) {
            return true;
        } else {
            final switch (span) {
                case TileSpan.crown:
                    return view.rootedCorner(slot, site.corner).key.slot == site.node;
                case TileSpan.foot:
                    return view.horospheres.isInFootCorridor(near, view.edgeOf());
                case TileSpan.ground:
                case TileSpan.edge:
                    return view.isWithinColumn(near);
            }
        }
    }

    void stroke(ref GraphView view, PlacedStroke drawn) {
        uint reachStart = cast(uint) reaches.length;
        walk.reach(view, drawn.node, drawn.stroke, reaches);
        StrokeForm form = drawn.stroke.form;
        if ((span == TileSpan.crown || form == StrokeForm.built || form == StrokeForm.filled || form == StrokeForm.boxed || form == StrokeForm.overgrown) && ground != ROOT) {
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
        probes.release();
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

enum Heft : ubyte {
    light,
    heavy,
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
    Heft heft;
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
    KindTag tag = graph.horospheres.tagOf(horosphere);
    return callFor(graph, calls, horosphere).tile !is null || (horosphere == ROOT && calls.vertex.tile !is null) || (horosphere != ROOT && (calls.footCallOf(tag).exists || calls.crownCallOf(tag).exists));
}

const(TileCall)* callFor(ref const Graph graph, ref const TileCalls calls, HorosphereId horosphere) {
    MaybeIndex!uint kind = graph.horospheres.kindOf(horosphere);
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
        Array!HorosphereRef around;
        around.appendAll(view.ensureHorospheresAt(slot));
        foreach (near; around.slice()) {
            if (!view.isBlocked && isTiledBy(*view.graph, calls, near.horosphere)) {
                if (view.horospheres.isUpright(near.horosphere)) {
                    if (calls.crownCallOf(view.horospheres.tagOf(near.horosphere)).exists) {
                        visitCrown!onTile(view, slot, near);
                    }
                    if (callFor(*view.graph, calls, near.horosphere).tile !is null && view.isWithinColumn(near)) {
                        Span segments = view.ensureSegmentsNear(near);
                        foreach (segment; segments.low .. segments.high + 1) {
                            SiteFrame site = view.ensureSegmentSite(near.horosphere, segment);
                            onTile(view.segmentKey(site), site, near.horosphere, segment, TileSpan.ground);
                        }
                    }
                    if (calls.footCallOf(view.horospheres.tagOf(near.horosphere)).exists && view.horospheres.isInFootCorridor(near, view.edgeOf())) {
                        SiteFrame foot = view.horospheres.horosphere(near.horosphere).foot;
                        onTile(view.footKey(foot), foot, near.horosphere, 0, TileSpan.foot);
                    }
                } else {
                    if (callFor(*view.graph, calls, near.horosphere).tile !is null && view.probePaintedBy(slot, near)) {
                        Face label = view.horospheres.horosphere(near.horosphere).label;
                        foreach (face; view.ensureGroundRing(view.ensureGroundNode(slot, near.horosphere), label)) {
                            onTile(view.faceKey(face, label), faceSite(face, label), near.horosphere, 0, TileSpan.ground);
                        }
                    }
                    if (isNearFoot(view, calls, slot, near)) {
                        visitFootOwner!onTile(view, near.horosphere);
                    }
                }
            }
        }
        around.release();
        if (calls.hasEdge) {
            EdgeOwners owners;
            foreach (site; view.edgeSitesOf(slot)) {
                TileKey key = view.edgeKey(site);
                if (!isKnownBlank(view, site.node, key)) {
                    const(OwnerGrounds)* owner = owners.ensure(view, calls, site.node);
                    if (!isOverCeiling(calls, site, *owner)) {
                        onTile(key, site, ROOT, 0, TileSpan.edge);
                    }
                }
            }
        }
    }
}

void visitCrown(alias onTile)(ref GraphView view, uint slot, ref const HorosphereRef near) {
    foreach (index; 0 .. CORNER_COUNT) {
        Corner corner = cast(Corner) index;
        Point!float vertex = corner.cornerToNode * Point!float.origin();
        if (lineDistanceOf(near.column, vertex) < ON_AXIS || (near.plane.distanceTo(vertex) > 0 && view.horospheres.isInCrown(near, vertex, 0))) {
            uint owner = view.rootedCorner(slot, corner).key.slot;
            TileKey key = view.crownKey(owner, corner);
            if (!isKnownBlank(view, owner, key)) {
                onTile(key, groundSite(owner, corner, corner.faces[0]), near.horosphere, 0, TileSpan.crown);
            }
        }
    }
}

bool isKnownBlank(ref const GraphView view, uint slot, TileKey key) {
    return !GraphView.isVirtual(slot) && view.graph.structures.at(slot).isBlank(key.feature);
}

bool isBlankable(TileSpan span) {
    return span == TileSpan.edge || span == TileSpan.crown;
}

bool isNearFoot(ref const GraphView view,ref const TileCalls calls, uint slot, ref const HorosphereRef near) {
    if (!calls.footCallOf(view.horospheres.tagOf(near.horosphere)).exists) {
        return false;
    } else if (view.horospheres.isInFootCorridor(near, view.edgeOf())) {
        return true;
    } else {
        return callFor(*view.graph, calls, near.horosphere).tile is null && view.isOnFootLine(slot, near.horosphere);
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

Heft heftOf(ref GraphView view, ref const TileCalls calls, SiteFrame site, HorosphereId horosphere, TileSpan span) {
    if (span == TileSpan.foot) {
        return Heft.heavy;
    } else if (span == TileSpan.ground && horosphere != ROOT && calls.footCallOf(view.horospheres.tagOf(horosphere)).exists && isFootOwner(view, site, view.horospheres.horosphere(horosphere).foot)) {
        return Heft.heavy;
    } else {
        return Heft.light;
    }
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

enum uint CORNER_EDGES = 3;

TileKey footKey(ref const GraphView view, SiteFrame foot) {
    return TileKey(view.idAt(foot.node), cast(ubyte)(FIRST_FOOT_FEATURE + foot.corner));
}

TileKey crownKey(ref const GraphView view, uint node, Corner corner) {
    return TileKey(view.idAt(node), cast(ubyte)(FIRST_CROWN_FEATURE + corner));
}

TileKey edgeKey(ref const GraphView view, SiteFrame site) {
    return TileKey(view.idAt(site.node), cast(ubyte)(FIRST_EDGE_FEATURE + site.corner * CORNER_EDGES + sideAxis(site.corner, site.zSide())));
}
