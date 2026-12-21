module client.tiles;

import core.stdc.math : atanhf, floorf;
import core.stdc.stdlib : calloc;
import base.array : Array;
import base.hashmap : HashMap, Present;
import base.maybe : MaybeIndex;
import base.splitmix : SplitMix;
import base.stdio : snprintf;
import base.vector3 : Vec3;
import client.calls : RoomCall, TileCall, TileCalls;
import client.hosting : BAD_BOX_DRAW, BAD_PEN_DRAW, BOUNDED_ZONE, MESSAGE_CAPACITY, ONLY_LAMPS_EMIT, ONLY_ROOMS_RETRACE, ONLY_WORLD_FLATTENS, ONLY_WORLD_GIVES_KINDS, ONLY_WORLD_OPENS, ONLY_WORLD_ROOTS, ONLY_WORLD_SETS_LOAD_RADIUS, ONLY_WORLD_SETS_LOOK, ONLY_WORLD_SHAPES_GROUND, ONLY_WORLD_SHELLS, ONLY_WORLD_SOWS, ONLY_WORLD_TILES_EDGES, ONLY_WORLD_TILES_GROUND, ONLY_WORLD_TILES_VERTICES, ONLY_WORLD_TURNS_GRAVITY, PenFrame, RULE_CANNOT_ROLL, Refusing, SiteSpot, UNBOUNDED_PAINT, boxRefusal, boxSectionOf, cellBoxOf, cellLengthOf, columnOf, engineRhythm, ensureRisingTag, isComplete, isLeastAround, passed, penCrust, probeBottom, probeCrust, probePort, probeRelief, refused, sharedApi, siteSpotOf;
import client.sowing : probeSown;
import client.plugins : Worlds;
import client.tilepaint : Burial, CORNER_LINE_LEVELS, Census, FACE_CORNERS, MeasuredRise, PlanEnd, PlanOutputs, PlanResult, PlannedTile, SPAN_NAMES, StopKind, TaskEnd, TilePainter, TilePass, TileSpan, TileTask, callFor, faceKey, isFootOwner, risenOf, segmentKey, slotAlong, visitTilesAt;
import common.graph : Exposure, Graph, NodeContent, NodeId;
import common.node : ChunkLayout;
import common.position : Position;
import common.view : GraphView;
import common.worldgen.blueprint : Cover, PaintResult, Rhythm, Turning, ZoneTurn;
import common.worldgen.burial : probeBuried;
import common.worldgen.horospheres : Fill, Grounds, HorosphereId, ROOT, TileReach, ensureGroundNode, ensureGrounds, ensureHeadroomAlong, ensurePlaneIn;
import common.worldgen.measure : RiseMeasure, ensureBalanceAlong, ensureMeasure, ensureSegmentSite;
import common.worldgen.store : TileKey;
import common.worldgen.strokes : StrokeForm, placedBox, placedStroke;
import common.worldgen.structure : ColumnSpot, GROUND_RING, SiteFrame, columnPoint, edgeCells, edgeLength, ensureGroundRing, ensureSiteHash, faceSite, forwarded, frameOf, siteOf, sitePlacement, siteToNode, turnSite;
import contract.api : Api, Structure;
import contract.grounds : Risen, RoomRule, Traced;
import contract.material : Material;
import contract.site : Box, ContractRhythm = Rhythm, Down, Pen, Repeat, Section, Site, SitePart, Span, Spot, Turn, Weight;
import contract.tags : KindTag, RoomTag;
import geometry.honeycomb : CORNER_COUNT, FACE_COUNT, Face;
import geometry.lorentz : Motion, Point, Vec4;

enum string TILE_CANNOT_PLACE = "a tile cannot place: tiles run in any order, so decide from site:hash";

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
    const(Worlds)* worlds;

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
        if (painter.census == Census.counting) {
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
            if (painter.census == Census.counting) {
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
                if (painter.census == Census.counting) {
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

    void emit(Site site, Material material, Box area, ContractRhythm rhythm) {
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

    void paint(Site site, Material material, Box area, ContractRhythm rhythm, Cover cover) {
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
        const(char)* wrong = boxRefusal(area, ContractRhythm(0, 0, 0, Repeat.always), column());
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

    RoomTag askRoom(RoomRule rule, void* state, HorosphereId over, SiteFrame site, int segmentAsked, Spot at) {
        horosphere = over;
        segment = segmentAsked;
        span = TileSpan.ground;
        Risen risen = risenOf(*view.graph, over, segmentAsked);
        RoomTag found = rule(&api, siteOf(site), &risen, at, state);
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
        return PenFrame(sitePlacement(frame, view.layout).as!double(), (*view).ensurePlaneIn(horosphere, frame.node).unitNormal(), frame.node);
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

    double probed(alias probe)(Site site, Probe kind) {
        ProbeKey key = ProbeKey(site, horosphere, kind);
        const(double)* known = probes.find(key);
        if (known !is null) {
            return *known;
        } else {
            double found = probe(*view, site, horosphere);
            probes.insert(key, found);
            return found;
        }
    }

    double probeCrustAt(Site site) {
        return probed!probeCrust(site, Probe.crust);
    }

    double probeBottomAt(Site site) {
        return probed!probeBottom(site, Probe.bottom);
    }

    ref GraphView groundView() {
        return *view;
    }

    double probeReliefAt(Site site) {
        return probed!probeRelief(site, Probe.relief);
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

Api tileApi(TileHost* host) {
    Api api = sharedApi!tileHost();
    api.host = host;
    api.stop = &tileStop;
    api.entrance = &tileEntrance;
    api.zone = &tileZone;
    api.turningZone = &tileTurningZone;
    api.probeBalance = &tileBalance;
    api.probeSpot = &passed!(tileHost, "probeSpot", "spotAt");
    api.retrace = &passed!(tileHost, "retrace");
    api.emit = &passed!(tileHost, "emit");
    api.place = &tilePlace;
    api.grow = &tilePlace;
    api.claim = &tileClaim;
    api.columnSite = &tileColumnSite;
    api.probeClaimed = &refused!(tileHost, "probeClaimed", "a tile cannot read claims: tiles run in any order, so decide from site:hash");
    api.landmark = &refused!(tileHost, "landmark", TILE_CANNOT_PLACE);
    api.tile = &refused!(tileHost, "tile", ONLY_WORLD_TILES_GROUND);
    api.tileEdges = &refused!(tileHost, "tileEdges", ONLY_WORLD_TILES_EDGES);
    api.tileVertices = &refused!(tileHost, "tileVertices", ONLY_WORLD_TILES_VERTICES);
    api.lampEdges = &refused!(tileHost, "lampEdges", ONLY_WORLD_TILES_EDGES);
    api.roomEdges = &refused!(tileHost, "roomEdges", ONLY_WORLD_TILES_EDGES);
    api.edgeCeiling = &refused!(tileHost, "edgeCeiling", ONLY_WORLD_TILES_EDGES);
    api.room = &refused!(tileHost, "room", "only a structure names the rooms it builds, not a tile");
    api.horosphere = &refused!(tileHost, "horosphere", ONLY_WORLD_GIVES_KINDS);
    api.sunken = &refused!(tileHost, "sunken", ONLY_WORLD_GIVES_KINDS);
    api.hanging = &refused!(tileHost, "hanging", ONLY_WORLD_GIVES_KINDS);
    api.foot = &refused!(tileHost, "foot", ONLY_WORLD_GIVES_KINDS);
    api.lampKind = &refused!(tileHost, "lampKind", ONLY_WORLD_GIVES_KINDS);
    api.risingKinds = &refused!(tileHost, "risingKinds", ONLY_WORLD_GIVES_KINDS);
    api.openHorosphere = &refused!(tileHost, "openHorosphere", ONLY_WORLD_OPENS);
    api.dropGround = &refused!(tileHost, "dropGround", ONLY_WORLD_OPENS);
    api.dropUnder = &refused!(tileHost, "dropUnder", ONLY_WORLD_OPENS);
    api.rooted = &refused!(tileHost, "rooted", ONLY_WORLD_ROOTS);
    api.flatten = &refused!(tileHost, "flatten", ONLY_WORLD_FLATTENS);
    api.invertGravity = &refused!(tileHost, "invertGravity", ONLY_WORLD_TURNS_GRAVITY);
    api.loadRadius = &refused!(tileHost, "loadRadius", ONLY_WORLD_SETS_LOAD_RADIUS);
    api.look = &refused!(tileHost, "look", ONLY_WORLD_SETS_LOOK);
    api.worldLook = &refused!(tileHost, "worldLook", ONLY_WORLD_SETS_LOOK);
    api.under = &refused!(tileHost, "under", ONLY_WORLD_SETS_LOOK);
    api.underCrust = &refused!(tileHost, "underCrust", ONLY_WORLD_SETS_LOOK);
    api.crust = &refused!(tileHost, "crust", ONLY_WORLD_SHAPES_GROUND);
    api.thinCrust = &refused!(tileHost, "thinCrust", ONLY_WORLD_SHAPES_GROUND);
    api.abyss = &refused!(tileHost, "abyss", ONLY_WORLD_SHAPES_GROUND);
    api.ports = &refused!(tileHost, "ports", ONLY_WORLD_SHAPES_GROUND);
    api.portRule = &refused!(tileHost, "portRule", ONLY_WORLD_SHAPES_GROUND);
    api.tileReach = &refused!(tileHost, "tileReach", ONLY_WORLD_SHAPES_GROUND);
    api.weigh = &refused!(tileHost, "weigh", ONLY_WORLD_SHAPES_GROUND);
    api.dress = &refused!(tileHost, "dress", ONLY_WORLD_SHAPES_GROUND);
    api.heights = &refused!(tileHost, "heights", ONLY_WORLD_SHAPES_GROUND);
    api.bears = &refused!(tileHost, "bears", ONLY_WORLD_SHAPES_GROUND);
    api.sow = &refused!(tileHost, "sow", ONLY_WORLD_SOWS);
    api.sight = &refused!(tileHost, "sight", "only a structure declares what can be found, not a tile");
    api.spinZone = &refused!(tileHost, "spinZone", "only a structure lays a spinning zone, not a tile");
    api.shell = &refused!(tileHost, "shell", ONLY_WORLD_SHELLS);
    return api;
}

static assert(isComplete(tileApi(null)));

void tileZone(const(Api)* api, Site site, Box area, Down down, Weight weight) {
    tileHost(api).zone(site, area, down, weight, ZoneTurn.init);
}

void tileTurningZone(const(Api)* api, Site site, Box area, Down down, Down held, Span ramp, Weight weight) {
    tileHost(api).zone(site, area, down, weight, ZoneTurn(Turning.outward, held, ramp));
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

Site tileColumnSite(const(Api)* api, Site site) {
    tileHost(api).refuse("only the world's own structure opens horospheres, so only it asks for their frames");
    return site;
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

TileHost* makeTileHost(const(TileCalls)* calls, const(Worlds)* worlds) {
    TileHost* host = cast(TileHost*) calloc(1, TileHost.sizeof);
    *host = TileHost.init;
    host.api = tileApi(host);
    host.calls = calls;
    host.running = calls;
    host.worlds = worlds;
    return host;
}
