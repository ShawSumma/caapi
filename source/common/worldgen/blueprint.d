module common.worldgen.blueprint;

import base.array : Array;
import base.hashmap : FIBONACCI_MULTIPLIER, HashMap, Present;
import base.limbo : Limbo;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, floorDivision, higherOf, lowerOf;
import base.slab : SlabList;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import common.graph : Graph, NodeId;
import common.look : Look;
import common.view : GraphView;
import common.worldgen.horospheres : HorosphereId;
import common.worldgen.shell : WorldShell;
import common.worldgen.strokes : Stroke, StrokeRun;
import common.worldgen.structure : AxisOrder, CanonicalSite, ClaimKey, ColumnSpot, EDGE_NODES, LineTouch, LineTransform, PAINT_REACH, SiteFrame, SlotTouch, addPendingTouch, canonicalOf, edgeCells, ensureAroundEdge, isBeyond, isEndless, seedTouch, walkTouch;
import common.material : Material;
import common.worldgen.grounds : Below;
import common.worldgen.site : Cover, Down, Extent, Pull, PullRule, Repeat, Span, Spin, Turning, ZoneTurn;
import common.worldgen.tags : KindTag, RoomTag;
import geometry.honeycomb : Corner, FACE_COUNT, Face;

enum ulong PLACED_RANK = ulong.max;

enum LaidBy : ubyte {
    tile,
    structure,
}

struct Paint {
    MaybeIndex!ushort material;
    Cover cover;
    LaidBy by;
}

struct PaintOwner {
    MaybeIndex!uint tile;

    static PaintOwner ofTile(uint index) {
        return PaintOwner(MaybeIndex!uint.of(index));
    }

    LaidBy laidBy() const {
        if (tile.exists) {
            return LaidBy.tile;
        } else {
            return LaidBy.structure;
        }
    }
}

struct CellBox {
    Vec3!int low;
    Vec3!int high;
    Extent extent;

    static CellBox make(int xLow, int xHigh, int yLow, int yHigh, int zLow, int zHigh) {
        return CellBox(Vec3!int(xLow, yLow, zLow), Vec3!int(xHigh, yHigh, zHigh));
    }

    static CellBox alongLine(int xLow, int xHigh, int yLow, int yHigh) {
        return CellBox(Vec3!int(xLow, yLow, 0), Vec3!int(xHigh, yHigh, 0), Extent.endless);
    }

    bool isEndless() const {
        return extent == Extent.endless;
    }

    bool contains(Vec3!int cell) const {
        return cell.x >= low.x && cell.x <= high.x && cell.y >= low.y && cell.y <= high.y && (isEndless || (cell.z >= low.z && cell.z <= high.z));
    }

    bool overlaps(ref const CellBox other) const {
        return low.x <= other.high.x && other.low.x <= high.x && low.y <= other.high.y && other.low.y <= high.y && (isEndless || other.isEndless || (low.z <= other.high.z && other.low.z <= high.z));
    }

    bool reachesEdge(int level, ubyte dimension) const {
        return isEndless || (edgeOf(low.z, dimension) <= level && edgeOf(high.z, dimension) >= level);
    }
}

struct Rhythm {
    int period;
    int phase;
    int span;
    Repeat repeat;

    bool includes(int height) const {
        final switch (repeat) {
            case Repeat.always:
                return true;
            case Repeat.rhythmic:
                int offset = (height - phase) % period;
                if (offset < 0) {
                    offset += period;
                }
                return offset < span;
        }
    }
}

enum Rhythm EVERY_HEIGHT = Rhythm(0, 0, 0, Repeat.always);

struct Author {
    uint generation;
    ulong id;

    bool isBefore(Author other) const {
        return generation < other.generation || (generation == other.generation && id < other.id);
    }
}

enum uint PLACER = 0;

struct BrushRank {
    ulong tile;
    Author author;
    uint index;

    bool isBefore(BrushRank other) const {
        if (tile != other.tile) {
            return tile < other.tile;
        } else if (author != other.author) {
            return author.isBefore(other.author);
        } else {
            return index < other.index;
        }
    }
}

struct Brush {
    CellBox box;
    Rhythm rhythm;
    uint order;
    Paint paint;

    bool covers(Vec3!int column) const {
        return box.contains(column) && rhythm.includes(column.z);
    }
}

struct Zone {
    CellBox box;
    Down down;
    float weightAtLow;
    float weightAtHigh;
    uint author;
    Spin spin;
    ZoneTurn turn;
    PullRule rule;
    ulong tile;
    uint order;

    float weightAt(float height) const {
        float share = clamped((height - box.low.z) / (box.high.z + 1 - box.low.z), 0.0f, 1.0f);
        return weightAtLow + (weightAtHigh - weightAtLow) * share;
    }

    float turnedAt(Vec3!float place) const {
        uint axis = turn.held / 2;
        float low = turn.ramp.low;
        float high = turn.ramp.high + 1;
        float share = clamped((place[axis] - low) / (high - low), 0.0f, 1.0f);
        if (turn.held % 2 == 1) {
            return 1 - share;
        } else {
            return share;
        }
    }
}

ZoneTurn canonicalTurn(ZoneTurn local, CellBox area, LineTransform transform, ubyte dimension) {
    if (local.turning == Turning.none) {
        return local;
    } else {
        uint axis = local.held / 2;
        CellBox along = area;
        along.low[axis] = local.ramp.low;
        along.high[axis] = local.ramp.high;
        CellBox canonical = canonicalBox(along, transform, dimension);
        Down held = canonicalDown(local.held, transform);
        uint turned = held / 2;
        return ZoneTurn(local.turning, held, Span(canonical.low[turned], canonical.high[turned]));
    }
}

struct ZoneRef {
    uint line;
    uint zone;
}

struct NamedBox {
    CellBox box;
    RoomTag room;
}

struct LineSpec {
    LevelRange edges;
    MaybeIndex!uint node;
    Corner lower;
    Face xSide;
    Face ySide;
    Extent extent;
}

struct LineKey {
    NodeId node;
    Corner lower;
    Face xSide;
    Face ySide;

    size_t toHash() const {
        return node.toHash() ^ ((cast(size_t) lower * FACE_COUNT + xSide) * FACE_COUNT + ySide);
    }
}

struct Spun {
    LineKey line;
    int low;
    int high;
    float share = 1;
}

struct LineEdge {
    uint line;
    int level;

    size_t toHash() const {
        return cast(size_t)(line * FIBONACCI_MULTIPLIER) ^ cast(uint) level;
    }
}

struct RouteStop {
    SiteFrame site;
    ColumnSpot spot;
}

struct Under {
    KindTag ground;
    Look look;
    float depth = 0;
    float loadRadius = 0;
    Below below;

    bool isOver(HorosphereId horosphere, KindTag tag) const {
        if (horosphere == HorosphereId.init) {
            return !ground.exists;
        } else {
            return ground.exists && ground == tag;
        }
    }
}

struct LineRun {
    uint line;
    uint first;
    uint count;
    uint author;
}

struct StoredBrush {
    short[2] low;
    short[2] high;
    int lowZ;
    int highZ;
    uint order;
    MaybeIndex!uint rhythm;
    Paint paint;
    Extent extent;
}

short columnCell(int cell) {
    assert(cell >= short.min && cell <= short.max);
    return cast(short) cell;
}

struct Painted {
    Array!StoredBrush brushes;
    Array!Rhythm rhythms;
    Array!LineRun runs;
    Array!Stroke strokes;
    Array!StrokeRun strokeRuns;
    Array!NodeId reached;

    void keepBrush(Brush brush) {
        MaybeIndex!uint rhythm;
        if (brush.rhythm.repeat != Repeat.always) {
            rhythm = MaybeIndex!uint.of(cast(uint) rhythms.length);
            rhythms.append(brush.rhythm);
        }
        CellBox box = brush.box;
        brushes.append(StoredBrush([columnCell(box.low.x), columnCell(box.low.y)], [columnCell(box.high.x), columnCell(box.high.y)], box.low.z, box.high.z, brush.order, rhythm, brush.paint, box.extent));
    }

    Brush brushAt(size_t index) const {
        StoredBrush stored = brushes.ptr[index];
        Rhythm rhythm = EVERY_HEIGHT;
        if (stored.rhythm.exists) {
            rhythm = rhythms.ptr[stored.rhythm.value];
        }
        CellBox box = CellBox(Vec3!int(stored.low[0], stored.low[1], stored.lowZ), Vec3!int(stored.high[0], stored.high[1], stored.highZ), stored.extent);
        return Brush(box, rhythm, stored.order, stored.paint);
    }

    void release() {
        brushes.release();
        rhythms.release();
        runs.release();
        strokes.release();
        strokeRuns.release();
        reached.release();
    }
}

struct RunRef {
    PaintOwner owner;
    uint run;
    int lowEdge;
    int highEdge;
    Extent extent;

    bool reachesEdge(int level) const {
        return extent == Extent.endless || (lowEdge <= level && highEdge >= level);
    }
}

enum TileState : ubyte {
    live,
    dropped,
    free,
}

struct TileRecord {
    Painted painted;
    Array!LineEdge edges;
    NodeId face;
    HorosphereId horosphere;
    MaybeIndex!uint nextOnFace;
    uint listIndex;
    ubyte feature;
    TileState state;
    Routing routing;
    Array!ZoneRef zones;

    bool isDropped() const {
        return state == TileState.dropped;
    }

    bool isRouted() const {
        return routing == Routing.stops;
    }
}

enum Routing : ubyte {
    none,
    stops,
}

struct EdgeRecord {
    NodeId[EDGE_NODES] nodes;
    LineTouch[EDGE_NODES] touches;
    uint users;
    LineLife life;
}

struct EdgeUses {
    uint kept;
    uint used;
    uint unused;
}

struct LineState {
    NodeId node;
    uint edges;
    uint touchers;
    LineLife life;
}

struct SiteLine {
    SiteFrame site;
    LineTransform transform;
    uint line;
    LevelRange open;
    LevelRange touched;
}

enum Coverage : ubyte {
    empty,
    covered,
}

struct LevelRange {
    int low;
    int high;
    Coverage coverage;

    bool contains(int first, int last) const {
        return coverage == Coverage.covered && first >= low && last <= high;
    }

    void include(int first, int last) {
        if (coverage == Coverage.covered && first <= high + 1L && last >= low - 1L) {
            low = lowerOf(low, first);
            high = higherOf(high, last);
        } else {
            low = first;
            high = last;
            coverage = Coverage.covered;
        }
    }

    void widen(int first, int last) {
        if (coverage == Coverage.covered) {
            low = lowerOf(low, first);
            high = higherOf(high, last);
        } else {
            low = first;
            high = last;
            coverage = Coverage.covered;
        }
    }

    void widen(ref const LevelRange other) {
        if (other.coverage == Coverage.covered) {
            widen(other.low, other.high);
        }
    }
}

enum PaintResult : ubyte {
    painted,
    endless,
    behind,
    beyond,
}

enum LineLife : ubyte {
    loose,
    kept,
}

enum BuilderPhase : ubyte {
    placing,
    growing,
    sprouting,
}

struct Blueprint {
    SlabList!LineSpec lines;
    SlabList!LineState lineStates;
    Array!uint freeLines;
    Array!uint freedLines;
    SlabList!(Array!RunRef) runsOn;
    SlabList!uint linePins;
    Painted placed;
    SlabList!TileRecord tiles;
    Array!uint liveTiles;
    Array!uint liveUses;
    Array!uint droppedTiles;
    Array!uint freeTiles;
    Array!RouteStop route;
    Array!SiteFrame flats;
    Array!Under unders;
    Array!Zone zones;
    SlabList!(Array!uint) zonesOn;
    Array!uint freeZones;
    Array!NamedBox rooms;
    SlabList!(Array!uint) roomsOn;
    Array!Spun spun;
    Array!Author authors;
    Array!Material materials;
    Array!(MaybeIndex!ushort) paints;
    HashMap!(LineKey, uint) lineIndex;
    HashMap!(LineEdge, EdgeRecord) touchedEdges;
    HashMap!(ClaimKey, Present) claims;
    HashMap!(NodeId, float) calms;
    Maybe!RouteStop entrance;
    Look look;
    Maybe!float loadRadius;
    WorldShell shell;
    double portOdds = 0;
    uint sweep;
    uint madeLive;
    uint brushCount;
    uint claimCount;
    uint restoredTiles;
    ubyte dimension;

    static Blueprint make(ubyte chunkDimension, Limbo* retired) {
        Blueprint blueprint;
        blueprint.dimension = chunkDimension;
        blueprint.lines.admitReaders(retired);
        blueprint.lineStates.admitReaders(retired);
        blueprint.runsOn.admitReaders(retired);
        blueprint.linePins.admitReaders(retired);
        blueprint.tiles.admitReaders(retired);
        blueprint.route.admitReaders(retired);
        blueprint.flats.admitReaders(retired);
        blueprint.unders.admitReaders(retired);
        blueprint.zones.admitReaders(retired);
        blueprint.zonesOn.admitReaders(retired);
        blueprint.rooms.admitReaders(retired);
        blueprint.roomsOn.admitReaders(retired);
        blueprint.spun.admitReaders(retired);
        blueprint.authors.admitReaders(retired);
        blueprint.materials.admitReaders(retired);
        blueprint.lineIndex.admitSteppedReaders(retired);
        blueprint.touchedEdges.admitSteppedReaders(retired);
        blueprint.claims.admitReaders(retired);
        blueprint.calms.admitReaders(retired);
        blueprint.authors.append(Author.init);
        return blueprint;
    }

    void settle() {
        freeLines.appendAll(freedLines.slice());
        freedLines.clear();
    }

    uint addAuthor(uint parent, ulong mark) {
        Author from = authors.ptr[parent];
        authors.append(Author(from.generation + 1, SplitMix(SplitMix(from.id).next() ^ mark).next()));
        return cast(uint) authors.length - 1;
    }

    bool isZoneOver(uint zone, uint other) const {
        Author first = authors.ptr[zones.ptr[zone].author];
        Author second = authors.ptr[zones.ptr[other].author];
        if (first != second) {
            return second.isBefore(first);
        } else {
            return BrushRank(zones.ptr[other].tile, second, zones.ptr[other].order).isBefore(BrushRank(zones.ptr[zone].tile, first, zones.ptr[zone].order));
        }
    }

    LineKey keyOf(uint line) const {
        return LineKey(lineStates[line].node, lines[line].lower, lines[line].xSide, lines[line].ySide);
    }

    float spunShare(uint line, float height) const {
        if (spun.length == 0) {
            return 1;
        } else {
            LineKey key = keyOf(line);
            size_t index = 0;
            while (index < spun.length && !(spun.ptr[index].line == key && height >= spun.ptr[index].low && height < spun.ptr[index].high + 1)) {
                index += 1;
            }
            if (index < spun.length) {
                return spun.ptr[index].share;
            } else {
                return 1;
            }
        }
    }

    uint ensureLine(LineSpec spec, NodeId node) {
        LineKey key = LineKey(node, spec.lower, spec.xSide, spec.ySide);
        const(uint)* found = lineIndex.find(key);
        if (found !is null) {
            lines[*found].node = spec.node;
            return *found;
        } else if (freeLines.length > 0) {
            freeLines.length -= 1;
            uint index = freeLines.ptr[freeLines.length];
            lines[index] = spec;
            lineStates[index] = LineState(node);
            lineIndex.insert(key, index);
            return index;
        } else {
            uint index = cast(uint) lines.length;
            lines.append(spec);
            lineStates.append(LineState(node));
            runsOn.append(Array!RunRef.init);
            zonesOn.append(Array!uint.init);
            roomsOn.append(Array!uint.init);
            linePins.append(0);
            lineIndex.insert(key, index);
            return index;
        }
    }

    void keepLine(uint line) {
        lineStates[line].life = LineLife.kept;
    }

    void forgetLineIfUnused(uint line) {
        LineState* state = &lineStates[line];
        if (state.life == LineLife.loose && state.edges == 0 && state.touchers == 0 && linePins[line] == 0 && runsOn[line].length == 0 && zonesOn[line].length == 0) {
            LineSpec spec = lines[line];
            lineIndex.remove(LineKey(state.node, spec.lower, spec.xSide, spec.ySide));
            runsOn[line].release();
            lines[line] = LineSpec.init;
            *state = LineState.init;
            freedLines.append(line);
        }
    }

    bool isEdgeTouched(LineEdge edge) const {
        return touchedEdges.find(edge) !is null;
    }

    void touchEdge(LineEdge edge, NodeId[EDGE_NODES] nodes, LineTouch[EDGE_NODES] touches) {
        touchedEdges.insert(edge, EdgeRecord(nodes, touches));
        lineStates[edge.line].edges += 1;
    }

    void useEdge(LineEdge edge) {
        touchedEdges.change!((ref EdgeRecord record) { record.users += 1; })(edge);
    }

    void keepEdge(LineEdge edge) {
        touchedEdges.change!((ref EdgeRecord record) { record.life = LineLife.kept; })(edge);
    }

    bool releaseEdge(LineEdge edge) {
        touchedEdges.change!((ref EdgeRecord record) { record.users -= 1; })(edge);
        const(EdgeRecord)* found = touchedEdges.find(edge);
        return found.life == LineLife.loose && found.users == 0;
    }

    EdgeUses edgeUses() const {
        EdgeUses uses;
        foreach (ref const edge, ref const record; touchedEdges) {
            if (record.life == LineLife.kept) {
                uses.kept += 1;
            } else if (record.users > 0) {
                uses.used += 1;
            } else {
                uses.unused += 1;
            }
        }
        return uses;
    }

    size_t edgeCount() const {
        size_t count = 0;
        foreach (ref state; lineStates) {
            count += state.edges;
        }
        return count;
    }

    void forgetEdge(LineEdge edge) {
        touchedEdges.remove(edge);
        lineStates[edge.line].edges -= 1;
        forgetLineIfUnused(edge.line);
    }

    uint addTile(NodeId face, ubyte feature, HorosphereId horosphere) {
        TileRecord made;
        made.face = face;
        made.horosphere = horosphere;
        made.feature = feature;
        made.state = TileState.live;
        uint tile = cast(uint) tiles.length;
        if (freeTiles.length > 0) {
            freeTiles.length -= 1;
            tile = freeTiles.ptr[freeTiles.length];
            tiles[tile] = made;
        } else {
            tiles.append(made);
        }
        addLive(tile);
        return tile;
    }

    void reviveTile(uint tile) {
        TileRecord* record = &tiles[tile];
        if (record.isDropped) {
            unlist(droppedTiles, tile);
            record.state = TileState.live;
            addLive(tile);
        }
    }

    void useTile(uint tile) {
        if (tiles[tile].state == TileState.live) {
            liveUses.ptr[tiles[tile].listIndex] = sweep;
        }
    }

    void addLive(uint tile) {
        enlist(liveTiles, tile);
        liveUses.append(sweep);
        madeLive += 1;
    }

    void removeLive(uint tile) {
        uint at = tiles[tile].listIndex;
        liveUses.ptr[at] = liveUses.ptr[liveUses.length - 1];
        liveUses.length -= 1;
        unlist(liveTiles, tile);
    }

    void freeTile(uint tile) {
        unlist(droppedTiles, tile);
        tiles[tile].edges.release();
        tiles[tile].zones.release();
        tiles[tile] = TileRecord.init;
        tiles[tile].state = TileState.free;
        freeTiles.append(tile);
    }

    void enlist(ref Array!uint list, uint tile) {
        tiles[tile].listIndex = cast(uint) list.length;
        list.append(tile);
    }

    void unlist(ref Array!uint list, uint tile) {
        uint at = tiles[tile].listIndex;
        uint last = list.ptr[list.length - 1];
        list.ptr[at] = last;
        tiles[last].listIndex = at;
        list.length -= 1;
    }

    ref inout(Painted) paintedBy(PaintOwner owner) inout return {
        if (owner.tile.exists) {
            return tiles[owner.tile.value].painted;
        } else {
            return placed;
        }
    }

    uint takeOrders(uint count) {
        uint first = brushCount;
        brushCount += count;
        return first;
    }

    uint addStroke(PaintOwner owner, NodeId node, Stroke stroke) {
        Painted* painted = &paintedBy(owner);
        if (painted.strokeRuns.length == 0 || painted.strokeRuns.ptr[painted.strokeRuns.length - 1].node != node) {
            painted.strokeRuns.append(StrokeRun(node, cast(uint) painted.strokes.length, 0));
        }
        painted.strokeRuns.ptr[painted.strokeRuns.length - 1].count += 1;
        painted.strokes.append(stroke);
        return cast(uint)(painted.strokeRuns.length - 1);
    }

    void addBrush(PaintOwner owner, uint author, uint line, Brush brush) {
        Painted* painted = &paintedBy(owner);
        int lowEdge = edgeOf(brush.box.low.z, dimension);
        int highEdge = edgeOf(brush.box.high.z, dimension);
        uint run = cast(uint) painted.runs.length - 1;
        if (painted.runs.length == 0 || painted.runs.ptr[run].line != line || painted.runs.ptr[run].author != author) {
            painted.runs.append(LineRun(line, cast(uint) painted.brushes.length, 0, author));
            run = cast(uint) painted.runs.length - 1;
            runsOn[line].append(RunRef(owner, run, lowEdge, highEdge, brush.box.extent));
        } else {
            Array!RunRef* listed = &runsOn[line];
            size_t at = listed.length - 1;
            while (listed.ptr[at].owner != owner || listed.ptr[at].run != run) {
                at -= 1;
            }
            listed.ptr[at].lowEdge = lowerOf(listed.ptr[at].lowEdge, lowEdge);
            listed.ptr[at].highEdge = higherOf(listed.ptr[at].highEdge, highEdge);
            if (brush.box.isEndless) {
                listed.ptr[at].extent = Extent.endless;
            }
        }
        painted.runs.ptr[run].count += 1;
        painted.keepBrush(brush);
    }

    void addTileZone(uint tile, uint line, Zone zone) {
        Zone ranked = zone;
        ranked.tile = tileRank(PaintOwner.ofTile(tile));
        ranked.order = takeOrders(1);
        uint index = cast(uint) zones.length;
        if (freeZones.length > 0) {
            freeZones.length -= 1;
            index = freeZones.ptr[freeZones.length];
            zones.ptr[index] = ranked;
        } else {
            zones.append(ranked);
        }
        zonesOn[line].append(index);
        tiles[tile].zones.append(ZoneRef(line, index));
    }

    void dropTile(uint tile) {
        TileRecord* record = &tiles[tile];
        foreach (index, run; record.painted.runs.slice()) {
            Array!RunRef* listed = &runsOn[run.line];
            size_t at = 0;
            while (listed.ptr[at].owner != PaintOwner.ofTile(tile) || listed.ptr[at].run != index) {
                at += 1;
            }
            listed.length -= 1;
            listed.ptr[at] = listed.ptr[listed.length];
        }
        foreach (held; record.zones.slice()) {
            Array!uint* listed = &zonesOn[held.line];
            size_t at = 0;
            while (listed.ptr[at] != held.zone) {
                at += 1;
            }
            listed.length -= 1;
            listed.ptr[at] = listed.ptr[listed.length];
            zones.ptr[held.zone] = Zone.init;
            freeZones.append(held.zone);
        }
        foreach (run; record.painted.runs.slice()) {
            forgetLineIfUnused(run.line);
        }
        foreach (held; record.zones.slice()) {
            forgetLineIfUnused(held.line);
        }
        record.zones.clear();
        record.painted.release();
        removeLive(tile);
        record.state = TileState.dropped;
        enlist(droppedTiles, tile);
    }

    void collectBrushes(uint line, int level, ref Array!Brush into, ref Array!BrushRank ranks) const {
        foreach (listed; runsOn[line].slice()) {
            if (listed.reachesEdge(level)) {
                const(Painted)* painted = &paintedBy(listed.owner);
                LineRun run = painted.runs.ptr[listed.run];
                ulong tile = tileRank(listed.owner);
                foreach (index; run.first .. run.first + run.count) {
                    Brush brush = painted.brushAt(index);
                    if (brush.box.reachesEdge(level, dimension)) {
                        into.append(brush);
                        ranks.append(BrushRank(tile, authors.ptr[run.author], brush.order));
                    }
                }
            }
        }
    }

    ulong tileRank(PaintOwner owner) const {
        if (owner.tile.exists) {
            const(TileRecord)* tile = &tiles[owner.tile.value];
            return SplitMix(tile.face.spice() ^ (tile.feature * FIBONACCI_MULTIPLIER)).next() >> 1;
        } else {
            return PLACED_RANK;
        }
    }

    size_t brushTotal() const {
        size_t total = placed.brushes.length;
        foreach (ref tile; tiles) {
            total += tile.painted.brushes.length;
        }
        return total;
    }

    MaybeIndex!ushort ensurePaint(Material material) {
        while (paints.length <= material.id) {
            paints.append(MaybeIndex!ushort.init);
        }
        if (!paints.ptr[material.id].exists) {
            paints.ptr[material.id] = MaybeIndex!ushort.of(cast(ushort) materials.length);
            materials.append(material);
        }
        return paints.ptr[material.id];
    }

    void noteCalm(NodeId node, float calm) {
        float* known = calms.find(node);
        if (known !is null) {
            *known = lowerOf(*known, calm);
        } else if (calm < 1) {
            calms.insert(node, calm);
        }
    }

    bool isClaimed(ClaimKey key) const {
        return claims.find(key) !is null;
    }

    bool claim(ClaimKey key) {
        if (isClaimed(key)) {
            return false;
        } else {
            claims.insert(key, Present.init);
            claimCount += 1;
            return true;
        }
    }

    void release() {
        foreach (tile; 0 .. tiles.length) {
            tiles[tile].painted.release();
            tiles[tile].edges.release();
            tiles[tile].zones.release();
        }
        foreach (line; 0 .. lines.length) {
            runsOn[line].release();
            zonesOn[line].release();
            roomsOn[line].release();
        }
        lines.release();
        lineStates.release();
        freeLines.release();
        freedLines.release();
        runsOn.release();
        linePins.release();
        placed.release();
        tiles.release();
        liveTiles.release();
        liveUses.release();
        droppedTiles.release();
        freeTiles.release();
        route.release();
        flats.release();
        unders.release();
        zones.release();
        freeZones.release();
        spun.release();
        authors.release();
        zonesOn.release();
        rooms.release();
        roomsOn.release();
        materials.release();
        paints.release();
        lineIndex.release();
        touchedEdges.release();
        claims.release();
        calms.release();
        shell.release();
    }
}

struct BlueprintBuilder {
    Array!SiteLine known;
    Graph* graph;
    int paintLimit;
    uint root;
    uint author;
    BuilderPhase phase;

    static BlueprintBuilder make(ref Graph target) {
        return BlueprintBuilder(Array!SiteLine.init, &target, 0, 0, PLACER, BuilderPhase.placing);
    }

    bool isGrowing() const {
        return phase != BuilderPhase.placing;
    }

    void growFrom(uint key) {
        known.clear();
        paintLimit = cast(int) key - PAINT_REACH;
        author = PLACER;
        phase = BuilderPhase.growing;
    }

    void sproutFrom(uint slot, uint grownBy) {
        known.clear();
        root = slot;
        author = grownBy;
        phase = BuilderPhase.sprouting;
    }

    ref Blueprint blueprint() {
        return graph.structures.blueprint;
    }

    bool isOpen(uint slot) {
        final switch (phase) {
            case BuilderPhase.placing:
                return true;
            case BuilderPhase.growing:
                return cast(int) graph.depthOf(slot) >= paintLimit;
            case BuilderPhase.sprouting:
                return graph.view.isBeyond(slot, root);
        }
    }

    SiteLine* ensureLine(SiteFrame site) {
        uint index = 0;
        while (index < known.length && known.ptr[index].site != site) {
            index += 1;
        }
        if (index == known.length) {
            CanonicalSite canonical = graph.view.canonicalOf(site);
            known.append(SiteLine(site, canonical.transform, blueprint.ensureLine(canonical.line, graph.idAt(canonical.line.node.value))));
        }
        return &known.ptr[index];
    }

    PaintResult paint(SiteFrame site, CellBox box, Rhythm rhythm, Material material, Cover cover) {
        SiteLine* found = ensureLine(site);
        ubyte dimension = graph.layout.dimension;
        CellBox canonical = canonicalBox(box, found.transform, dimension);
        PaintResult result = claimBox(*found, canonical);
        if (result == PaintResult.painted) {
            blueprint.addBrush(PaintOwner.init, author, found.line, Brush(canonical, canonicalRhythm(rhythm, found.transform, dimension), blueprint.takeOrders(1), Paint(blueprint.ensurePaint(material), cover, LaidBy.structure)));
        }
        return result;
    }

    PaintResult declareZone(SiteFrame site, CellBox box, Pull pull) {
        SiteLine* found = ensureLine(site);
        CellBox canonical = canonicalBox(box, found.transform, graph.layout.dimension);
        PaintResult result = claimBox(*found, canonical);
        if (result == PaintResult.painted) {
            blueprint.zonesOn[found.line].append(cast(uint) blueprint.zones.length);
            Zone made = canonicalZone(box, canonical, found.transform, graph.layout.dimension, pull, author);
            made.tile = PLACED_RANK;
            made.order = blueprint.takeOrders(1);
            blueprint.zones.append(made);
        }
        return result;
    }

    PaintResult declareRoom(SiteFrame site, CellBox box, RoomTag room) {
        SiteLine* found = ensureLine(site);
        CellBox canonical = canonicalBox(box, found.transform, graph.layout.dimension);
        PaintResult result = claimBox(*found, canonical);
        if (result == PaintResult.painted) {
            blueprint.roomsOn[found.line].append(cast(uint) blueprint.rooms.length);
            blueprint.rooms.append(NamedBox(canonical, room));
        }
        return result;
    }

    PaintResult claimBox(ref SiteLine found, CellBox canonical) {
        ubyte dimension = graph.layout.dimension;
        int lowEdge = edgeOf(canonical.low.z, dimension);
        int highEdge = edgeOf(canonical.high.z, dimension);
        if (isGrowing && canonical.isEndless) {
            return PaintResult.endless;
        } else {
            bool ahead = true;
            if (isGrowing) {
                bool isClosed(SlotTouch around) {
                    return !isOpen(around.slot);
                }
                ahead = probeLineAhead!isClosed(graph.view, found, blueprint.lines[found.line], lowEdge, highEdge);
            }
            if (!ahead) {
                return PaintResult.behind;
            } else {
                if (canonical.isEndless) {
                    recordEndless(found.line);
                } else {
                    record(found, lowEdge, highEdge);
                }
                blueprint.keepLine(found.line);
                return PaintResult.painted;
            }
        }
    }

    void recordEndless(uint line) {
        LineSpec spec = blueprint.lines[line];
        if (!spec.isEndless()) {
            SlotTouch seed = seedTouch(spec, line);
            (*graph).addPendingTouch(seed.slot, seed.touch);
        }
        blueprint.lines[line].extent = Extent.endless;
    }

    void record(ref SiteLine found, int lowEdge, int highEdge) {
        uint line = found.line;
        LineSpec spec = blueprint.lines[line];
        if (!spec.isEndless() && !found.touched.contains(lowEdge, highEdge)) {
            touchEdges(line, spec, lowEdge, highEdge);
            found.touched.include(lowEdge, highEdge);
        }
        blueprint.lines[line].edges.widen(lowEdge, highEdge);
    }

    void touchEdges(uint line, ref const LineSpec spec, int lowEdge, int highEdge) {
        SlotTouch edge = seedTouch(spec, line);
        foreach (level; lowEdge .. highEdge + 1) {
            LineEdge key = LineEdge(line, level);
            if (!blueprint.isEdgeTouched(key)) {
                edge = graph.view.walkTouch(edge, spec, level);
                NodeId[EDGE_NODES] nodes = void;
                LineTouch[EDGE_NODES] touches = void;
                foreach (index, around; graph.view.ensureAroundEdge(edge, spec)) {
                    nodes[index] = graph.idAt(around.slot);
                    touches[index] = around.touch;
                    (*graph).addPendingTouch(around.slot, around.touch);
                }
                blueprint.touchEdge(key, nodes, touches);
            }
            blueprint.keepEdge(key);
        }
    }

    void stop(SiteFrame site, ColumnSpot spot) {
        blueprint.route.append(RouteStop(site, spot));
        graph.reference(site.node);
    }

    void enter(SiteFrame site, ColumnSpot spot) {
        if (!blueprint.entrance.exists) {
            blueprint.entrance = Maybe!RouteStop.of(RouteStop(site, spot));
            graph.reference(site.node);
        }
    }

    bool claim(ClaimKey key) {
        bool claimed = blueprint.claim(key);
        if (claimed) {
            graph.reference(key.slot);
        }
        return claimed;
    }

    void release() {
        known.release();
    }
}

bool probeLineAhead(alias isClosed)(ref GraphView view, ref SiteLine found, LineSpec spec, int lowEdge, int highEdge) {
    if (found.open.contains(lowEdge, highEdge)) {
        return true;
    } else {
        SlotTouch edge = seedTouch(spec, found.line);
        bool ahead = true;
        int level = lowEdge;
        while (ahead && level <= highEdge) {
            edge = view.walkTouch(edge, spec, level);
            foreach (around; view.ensureAroundEdge(edge, spec)) {
                ahead = ahead && !isClosed(around);
            }
            level += 1;
        }
        if (ahead) {
            found.open.include(lowEdge, highEdge);
        }
        return ahead;
    }
}

Zone canonicalZone(CellBox box, CellBox canonical, LineTransform transform, ubyte dimension, Pull pull, uint author) {
    Zone made = Zone(canonical, canonicalDown(pull.down, transform), cast(float) pull.weight.atLow, cast(float) pull.weight.atHigh, author, pull.spin, canonicalTurn(pull.turn, box, transform, dimension), pull.rule);
    if (transform.zSign < 0) {
        made.weightAtLow = cast(float) pull.weight.atHigh;
        made.weightAtHigh = cast(float) pull.weight.atLow;
    }
    return made;
}

Down canonicalDown(Down local, LineTransform transform) {
    uint axis = local / 2;
    uint toward = local % 2;
    int sign = transform.zSign;
    if (axis == 0) {
        sign = transform.xSign;
    } else if (axis == 1) {
        sign = transform.ySign;
    }
    if (sign < 0) {
        toward = 1 - toward;
    }
    if (axis < 2 && transform.order == AxisOrder.swapped) {
        axis = 1 - axis;
    }
    return cast(Down)(2 * axis + toward);
}

CellBox canonicalBox(CellBox local, LineTransform transform, ubyte dimension) {
    Span x = signedRange(local.low.x, local.high.x, transform.xSign);
    Span y = signedRange(local.low.y, local.high.y, transform.ySign);
    Span z = heightRange(local.low.z, local.high.z, transform, dimension);
    if (transform.order == AxisOrder.swapped) {
        return CellBox(Vec3!int(y.low, x.low, z.low), Vec3!int(y.high, x.high, z.high), local.extent);
    } else {
        return CellBox(Vec3!int(x.low, y.low, z.low), Vec3!int(x.high, y.high, z.high), local.extent);
    }
}

Span signedRange(int low, int high, int sign) {
    if (sign > 0) {
        return Span(low, high);
    } else {
        return Span(-1 - high, -1 - low);
    }
}

Span heightRange(int low, int high, LineTransform transform, ubyte dimension) {
    int offset = transform.offsetLevels * edgeCells(dimension);
    if (transform.zSign > 0) {
        return Span(low + offset, high + offset);
    } else {
        return Span(offset - 1 - high, offset - 1 - low);
    }
}

Rhythm canonicalRhythm(Rhythm local, LineTransform transform, ubyte dimension) {
    int offset = transform.offsetLevels * edgeCells(dimension);
    if (local.repeat == Repeat.always) {
        return local;
    } else if (transform.zSign > 0) {
        return Rhythm(local.period, local.phase + offset, local.span);
    } else {
        return Rhythm(local.period, offset - local.phase - local.span, local.span);
    }
}

int edgeOf(int height, ubyte dimension) {
    return floorDivision(height, edgeCells(dimension));
}
