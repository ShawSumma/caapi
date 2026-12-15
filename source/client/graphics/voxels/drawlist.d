module client.graphics.voxels.drawlist;

import core.stdc.math : asinhf, fabsf, tanf;
import core.stdc.stdlib : qsort;
import base.array : Array;
import base.maybe : MaybeIndex;
import base.numbers : lowerOf;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import client.graphics.matrices : MATRIX_FLOATS, flatten;
import client.meshing : CORNERS_PER_FACE, FaceCorner, Quad, Resumed, SKY_BITS, SKY_MOST, SKY_REGIONS, faceCornerOf, reflectedLuminanceOf;
import common.graph : Graph, NodeContent;
import common.neighbors : Neighbourhood;
import geometry.cube : AXIS_COUNT;
import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, cubeCenter, cubeToNode;
import common.node : Awaited, COARSE_SCALE, Chunk, ChunkSlot, ChunkState, GROUND_PART, Level;
import geometry.lorentz : Point;
import plugins.api.flags : Flags;

enum uint NOT_LISTED = uint.max;
enum uint DETAIL_LINGER_FRAMES = 600;
enum float DETAIL_MARGIN = 0.4f;

enum DetailStage : ubyte {
    off,
    filling,
    shown,
}

struct DetailFill {
    double scannedTravel = 0;
    size_t unfilled;
    uint scannedList;
    uint idleFrames;
    float scannedRange = 0;
    DetailStage stage;

    bool isScanDue(double travel, uint listVersion, float range) const {
        return fabsf(cast(float)(travel - scannedTravel)) > DETAIL_MARGIN / 2 || listVersion != scannedList || range != scannedRange;
    }

    void filled(size_t taken) {
        if (stage == DetailStage.filling) {
            unfilled -= lowerOf(unfilled, taken);
            if (unfilled == 0) {
                stage = DetailStage.shown;
            }
        }
    }
}

struct CubeFrame {
    float[MATRIX_FLOATS] cubeToNode;
    Point!float center;
}

struct ListedNode {
    uint bits = NOT_LISTED;

    bool isListed() const {
        return bits != NOT_LISTED;
    }

    uint index() const {
        assert(isListed);
        return bits;
    }
}

struct DrawableRecord {
    ListedNode node;
    uint corner;
    uint faceOffset;
    uint faceCount;
    uint detailStart;
    uint blended;
}

enum ChunkMark : ubyte {
    drawable,
    nodeMissing,
    unlisted,
    blended,
    coarse,
    partial,
}

struct LightFill {
    double scannedTravel = 0;
    uint scannedList;
    float scannedReach = 0;

    bool isScanDue(double travel, uint listVersion, float reach) const {
        return fabsf(cast(float)(travel - scannedTravel)) > DETAIL_MARGIN / 2 || listVersion != scannedList || reach != scannedReach;
    }
}

float lampReach(float cellLength, uint pixelsTall, float halfVerticalFov) {
    return asinhf(cellLength * pixelsTall / (2 * tanf(halfVerticalFov)));
}

float fineReachOf(float cellLength, uint pixelsTall, float halfVerticalFov) {
    return lampReach(cellLength * COARSE_SCALE, pixelsTall, halfVerticalFov) + CUBE_RADIUS + DETAIL_MARGIN;
}

enum MeshKind : ubyte {
    first,
    toFine,
    toCoarse,
    unchanged,
    changed,
}

struct MeshTally {
    uint since;
    uint[MeshKind.max + 1] by;
    uint repeats;
    uint unlistedCoarse;
    uint zoneMarked;
    uint zoneQueued;
    uint dropped;
}

struct RenderChunk {
    ulong facesDigest;
    ulong detailsDigest;
    uint faceOffset;
    uint faceCount;
    uint detailOffset;
    uint detailCount;
    uint drawable;
    uint slot;
    uint lightDigest;
    uint meshings;
    uint applied;
    uint lightChanges;
    Flags!ChunkMark marks;

    uint detailStart() const {
        if (detailCount == 0) {
            return 0;
        } else {
            return detailOffset + 1;
        }
    }
}

CubeFrame[CORNER_COUNT] cubeFrameTable() {
    CubeFrame[CORNER_COUNT] table;
    foreach (index; 0 .. CORNER_COUNT) {
        Corner corner = cast(Corner) index;
        table[index] = CubeFrame(flatten(corner.cubeToNode), corner.cubeCenter);
    }
    return table;
}

ListedNode recordedNode(MaybeIndex!uint node) {
    if (node.exists) {
        return ListedNode(node.value);
    } else {
        return ListedNode.init;
    }
}

enum Lack : ubyte {
    buried,
    unmade,
    dropped,
    fresh,
    ground,
}

enum Pairing : ubyte {
    same,
    crossed,
}

enum uint NODE_MADE = 8;
enum uint GROUND_CAME = 9;
enum uint ARRIVAL_KINDS = 10;

enum SkyMeasure : ubyte {
    off,
    on,
}

struct FaceSky {
    uint place;
    uint sky;
    float lamp = 0;
    uint light;
}

enum Kept : ubyte {
    edited,
    layered,
    glowing,
}

struct MeshHistory {
    uint sequence;
    ulong cells;
    Level level;
    Neighbourhood read;
    Flags!Kept kept;
    uint rebuilt;
    uint unapplied;
    Resumed resumed;
    uint emitters;
}

struct SkyFaces {
    Array!FaceSky faces;
    Array!Awaited awaited;
    Array!Awaited unappliedAwaited;
    uint lamps;
    Flags!Lack lacked;
    MeshHistory history;
}

Flags!Kept keptOf(ref const Chunk chunk) {
    Flags!Kept made;
    made.put(Kept.edited, chunk.isEdited);
    made.put(Kept.layered, chunk.isLayered);
    made.put(Kept.glowing, chunk.isGlowing);
    return made;
}

struct SkyChange {
    ChunkSlot chunk;
    uint[SKY_REGIONS] before;
    uint[SKY_REGIONS] after;
    double[SKY_REGIONS] lampBefore = 0;
    double[SKY_REGIONS] lampAfter = 0;
    ushort[SKY_REGIONS] corners;
    ushort[SKY_REGIONS] cornersAfter;
    uint[AXIS_COUNT][SKY_REGIONS] places;
    uint largest;
    uint compared;
    ulong steps;
    uint lampsBefore;
    uint lampsAfter;
    Flags!Lack lacked;
    Pairing pairing;
    uint[ARRIVAL_KINDS] arrived;
}

SkyChange crossChangeOf(ChunkSlot chunk, ref const SkyFaces before, ref const SkyFaces after) {
    SkyChange made;
    made.chunk = chunk;
    made.pairing = Pairing.crossed;
    made.lampsBefore = before.lamps;
    made.lampsAfter = after.lamps;
    made.lacked = before.lacked;
    foreach (face; before.faces.slice()) {
        foreach (corner; 0 .. CORNERS_PER_FACE) {
            FaceCorner at = faceCornerOf(face.place, corner);
            made.before[at.region] += (face.sky >> (SKY_BITS * corner)) & SKY_MOST;
            made.lampBefore[at.region] += face.lamp;
            made.corners[at.region] += 1;
            foreach (each; 0 .. AXIS_COUNT) {
                made.places[at.region][each] += at.at[each];
            }
        }
    }
    foreach (face; after.faces.slice()) {
        foreach (corner; 0 .. CORNERS_PER_FACE) {
            FaceCorner at = faceCornerOf(face.place, corner);
            made.after[at.region] += (face.sky >> (SKY_BITS * corner)) & SKY_MOST;
            made.lampAfter[at.region] += face.lamp;
            made.cornersAfter[at.region] += 1;
        }
    }
    return made;
}

extern (C) int byPlace(scope const(void)* a, scope const(void)* b) nothrow @nogc {
    uint first = (cast(const(FaceSky)*) a).place;
    uint second = (cast(const(FaceSky)*) b).place;
    if (first < second) {
        return -1;
    } else if (first > second) {
        return 1;
    } else {
        return 0;
    }
}

void fillSkyFaces(ref SkyFaces into, const(Quad)[] quads, Flags!Lack lacked) {
    into.faces.clear();
    ulong lamps = 0;
    foreach (ref quad; quads) {
        into.faces.append(FaceSky(quad.posAxis, quad.sky,cast(float) reflectedLuminanceOf(quad.light), quad.light));
        lamps = SplitMix(lamps ^ quad.light).next();
    }
    qsort(into.faces.ptr, into.faces.length, FaceSky.sizeof, &byPlace);
    into.lamps = cast(uint) lamps;
    into.lacked = lacked;
}

SkyChange skyChangeOf(ChunkSlot chunk, ref const SkyFaces before, ref const SkyFaces after) {
    SkyChange made;
    made.chunk = chunk;
    made.lampsBefore = before.lamps;
    made.lampsAfter = after.lamps;
    made.lacked = before.lacked;
    const(FaceSky)[] old = before.faces.slice();
    const(FaceSky)[] fresh = after.faces.slice();
    size_t first = 0;
    size_t second = 0;
    while (first < old.length && second < fresh.length) {
        if (old[first].place < fresh[second].place) {
            first += 1;
        } else if (old[first].place > fresh[second].place) {
            second += 1;
        } else {
            addCompared(made, old[first], fresh[second]);
            first += 1;
            second += 1;
        }
    }
    return made;
}

void addCompared(ref SkyChange change, FaceSky face, FaceSky fresh) {
    foreach (corner; 0 .. CORNERS_PER_FACE) {
        FaceCorner at = faceCornerOf(face.place, corner);
        uint region = at.region;
        uint was = (face.sky >> (SKY_BITS * corner)) & SKY_MOST;
        uint now = (fresh.sky >> (SKY_BITS * corner)) & SKY_MOST;
        change.before[region] += was;
        change.after[region] += now;
        change.lampBefore[region] += face.lamp;
        change.lampAfter[region] += fresh.lamp;
        change.corners[region] += 1;
        change.cornersAfter[region] += 1;
        foreach (each; 0 .. AXIS_COUNT) {
            change.places[region][each] += at.at[each];
        }
        uint step = now - was;
        if (was > now) {
            step = was - now;
        }
        if (step > change.largest) {
            change.largest = step;
        }
        change.steps += step;
        change.compared += 1;
    }
}

Lack lackOf(ref const Graph graph, Awaited awaited) {
    if (awaited.part == GROUND_PART) {
        return Lack.ground;
    } else if (awaited.part >= CORNER_COUNT) {
        return Lack.unmade;
    } else if (graph.chunks.has(awaited.slot) && graph.chunks.at(ChunkSlot(awaited.slot, cast(Corner) awaited.part)).state == ChunkState.dropped) {
        return Lack.dropped;
    } else if (graph.nodeAt(awaited.slot).content == NodeContent.deep) {
        return Lack.buried;
    } else {
        return Lack.fresh;
    }
}

mixin template DrawList() {
    import base.allocator : RangeAllocator;
    import base.array : Array;
    import base.maybe : Maybe, MaybeIndex;
    import base.slab : Slab;
    import client.detail : DetailZone, FaceDetail;
    import client.graphics.matrices : flatten;
    import client.airlight : LitAirs, addGroundAirs, litAirsIn, sortGrounds;
    import common.worldgen.horospheres : ensureGrounds;
    import client.graphics.voxels.drawlist : ChunkMark, DETAIL_LINGER_FRAMES, DETAIL_MARGIN, DetailFill, DetailStage, DrawableRecord, Lack, ListedNode, GROUND_CAME, MeshHistory, MeshKind, MeshTally, NODE_MADE, RenderChunk, SkyChange, SkyFaces, SkyMeasure, crossChangeOf, fillSkyFaces, keptOf, lackOf, recordedNode, skyChangeOf;
    import base.clock : nowMilliseconds;
    import client.meshing : Blended, MeshBatch, MeshRecord, MeshStage, Quad, WorkerMeshes, cellsDigestOf, lightDigestOf;
    import common.node : COARSE_SCALE, Level;
    import client.graphics.voxels.drawlist : LightFill, fineReachOf, lampReach;
    import client.graphics.uniforms : HALF_VERTICAL_FOV;
    import client.structures : cellLengthOf;
    import client.world : LocalWorld;
    import common.eviction : Unloaded;
    import common.neighbors : Neighbourhood;
    import common.graph : Graph, MeshReach, NodeContent, NodeId;
    import common.node : Awaited, Chunk, ChunkSlot, ChunkState, GROUND_PART;
    import common.traversal : NearbyScratch;
    import core.stdc.math : coshf, logf;
    import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, cubeCenter;
    import geometry.lorentz : Point;
    import plugins.api.flags : Flags;

    Slab!RenderChunk chunks;
    LightFill lightFill;
    Array!(MaybeIndex!uint) renderBlocks;
    Array!uint freeRenderBlocks;
    Array!uint drawableChunks;
    Array!DrawableRecord drawableRecords;
    Array!(Maybe!uint) placedVersions;
    Array!uint unlisted;
    MeshBatch batch;
    RangeAllocator allocator;
    RangeAllocator detailAllocator;
    DetailFill detailFill;
    Maybe!uint listedVersion;
    Maybe!uint airsListed;
    LitAirs airsAround;
    Array!uint airsPending;
    uint listedNodes;
    uint renderBlockCount;
    uint meshedChunks;
    ulong lightChangeCount;
    ulong levelChangeCount;
    Array!SkyFaces skyFaces;
    SkyFaces skyScratch;
    Array!SkyChange skyChanges;
    SkyMeasure skyMeasure;
    MeshTally meshTally;

    void tallyMesh(ref const NearbyScratch nearby, const(RenderChunk)* entry, MeshRecord record, size_t faces, uint digest) {
        if (entry.meshings == 0) {
            meshTally.by[MeshKind.first] += 1;
        } else if (entry.marks.has(ChunkMark.coarse) && record.level == Level.fine) {
            meshTally.by[MeshKind.toFine] += 1;
        } else if (!entry.marks.has(ChunkMark.coarse) && record.level == Level.coarse) {
            meshTally.by[MeshKind.toCoarse] += 1;
        } else if (faces == entry.faceCount && digest == entry.lightDigest) {
            meshTally.by[MeshKind.unchanged] += 1;
        } else {
            meshTally.by[MeshKind.changed] += 1;
        }
        if (entry.meshings > 0 && entry.applied >= meshTally.since) {
            meshTally.repeats += 1;
        }
        if (record.level == Level.coarse && !nearby.indexOf(record.slot.slot).exists) {
            meshTally.unlistedCoarse += 1;
        }
    }

    uint drawableCount() const {
        return cast(uint) drawableChunks.length;
    }

    ref const(LitAirs) settleAirs(ref LocalWorld world) {
        const(NearbyScratch)* nearby = &world.nearby[world.published];
        if (airsListed != Maybe!uint.of(world.listVersion)) {
            uint camera = world.cameraNearbyIndex().value;
            airsAround = litAirsIn(world, world.cameraPosition, nearby.nodes.ptr[camera].transform.as!double());
            MaybeIndex!uint previous;
            foreach (chunkIndex; drawableChunks.slice()) {
                uint slot = chunks.at(chunkIndex).slot;
                if (previous != MaybeIndex!uint.of(slot)) {
                    addNodeAirs(world, *nearby, slot);
                    previous = MaybeIndex!uint.of(slot);
                }
            }
            airsListed = Maybe!uint.of(world.listVersion);
        } else {
            foreach (drawable; airsPending.slice()) {
                if (drawable < drawableChunks.length) {
                    addNodeAirs(world, *nearby, chunks.at(drawableChunks.ptr[drawable]).slot);
                }
            }
        }
        sortGrounds(airsAround);
        airsPending.clear();
        return airsAround;
    }

    void addNodeAirs(ref LocalWorld world, ref const NearbyScratch nearby, uint slot) {
        MaybeIndex!uint index = nearby.indexOf(slot);
        if (index.exists) {
            addGroundAirs(world.graph, world.graph.view.ensureGrounds(slot), nearby.nodes.ptr[index.value].transform.as!double(), airsAround);
        }
    }

    void replaceNodes(uint capacity) {
        growNodes(capacity);
        placedVersions.resize(capacity);
        placedVersions.slice()[] = Maybe!uint.init;
    }

    void forgetWorld() {
        chunks.release();
        renderBlocks.clear();
        freeRenderBlocks.clear();
        renderBlockCount = 0;
        drawableChunks.clear();
        drawableRecords.clear();
        placedVersions.slice()[] = Maybe!uint.init;
        unlisted.clear();
        uint capacity = allocator.capacity;
        allocator.release();
        allocator.grow(capacity);
        clearDetailRanges();
        detailFill = DetailFill.init;
        batch.zone = DetailZone.init;
        batch.stage = MeshStage.idle;
        batch.forgetWorld();
        listedVersion = Maybe!uint.init;
        airsListed = Maybe!uint.init;
        airsPending.clear();
        listedNodes = 0;
        meshedChunks = 0;
        lightChangeCount = 0;
        levelChangeCount = 0;
        releaseSkyFaces();
        skyChanges.clear();
    }

    void releaseSkyFaces() {
        foreach (ref held; skyFaces.slice()) {
            held.faces.release();
            held.awaited.release();
            held.unappliedAwaited.release();
        }
        skyFaces.clear();
    }

    void list(ref const NearbyScratch nearby, uint listVersion) {
        Maybe!uint current = Maybe!uint.of(listVersion);
        if (current != listedVersion) {
            listedVersion = current;
            refreshDrawableNodes(nearby);
        } else if (nearby.nodes.length > listedNodes) {
            refreshUnlisted(nearby);
        }
        listedNodes = cast(uint) nearby.nodes.length;
    }

    MaybeIndex!uint placeNode(ref const NearbyScratch nearby, uint chunkIndex) {
        uint render = chunkIndex / CORNER_COUNT;
        MaybeIndex!uint node = nearby.indexOf(chunks.at(chunkIndex).slot);
        if (node.exists) {
            if (placedVersions.ptr[render] != listedVersion) {
                storeNode(render, flatten(nearby.nodes.ptr[node.value].transform.m));
                placedVersions.ptr[render] = listedVersion;
            }
            return MaybeIndex!uint.of(render);
        } else {
            return MaybeIndex!uint.init;
        }
    }

    void refreshDrawableNodes(ref const NearbyScratch nearby) {
        foreach (chunkIndex; unlisted.slice()) {
            chunks.at(chunkIndex).marks.clear(ChunkMark.unlisted);
        }
        unlisted.clear();
        foreach (drawable, chunkIndex; drawableChunks.slice()) {
            MaybeIndex!uint node = placeNode(nearby, chunkIndex);
            setDrawableNode(cast(uint) drawable, recordedNode(node));
            noteNode(chunkIndex, node);
        }
    }

    void setDrawableNode(uint drawable, ListedNode node) {
        drawableRecords.ptr[drawable].node = node;
        storeDrawableNode(drawable, node);
    }

    void setDrawable(uint drawable, DrawableRecord record) {
        drawableRecords.ptr[drawable] = record;
        storeDrawable(drawable, record);
        airsPending.append(drawable);
    }

    void noteNode(uint chunkIndex, MaybeIndex!uint node) {
        RenderChunk* entry = chunks.at(chunkIndex);
        entry.marks.put(ChunkMark.nodeMissing, !node.exists);
        if (!node.exists && !entry.marks.has(ChunkMark.unlisted)) {
            entry.marks.set(ChunkMark.unlisted);
            unlisted.append(chunkIndex);
        }
    }

    void refreshUnlisted(ref const NearbyScratch nearby) {
        size_t kept = 0;
        foreach (chunkIndex; unlisted.slice()) {
            RenderChunk* entry = chunks.at(chunkIndex);
            if (entry.marks.has(ChunkMark.drawable) && entry.marks.has(ChunkMark.nodeMissing)) {
                MaybeIndex!uint node = placeNode(nearby, chunkIndex);
                if (node.exists) {
                    setDrawableNode(entry.drawable, ListedNode(node.value));
                    entry.marks.clear(ChunkMark.nodeMissing);
                }
            }
            if (entry.marks.has(ChunkMark.drawable) && entry.marks.has(ChunkMark.nodeMissing)) {
                unlisted.ptr[kept] = chunkIndex;
                kept += 1;
            } else {
                entry.marks.clear(ChunkMark.unlisted);
            }
        }
        unlisted.length = kept;
    }

    void applyJoined(ref const NearbyScratch nearby) {
        double start = nowMilliseconds();
        applyBatch(nearby);
        detailFill.filled(batch.job.count);
        batch.stage = MeshStage.idle;
        batch.tally.applying.add(batch.settling + nowMilliseconds() - start);
    }

    void applyRecords(ref const NearbyScratch nearby) {
        foreach (worker; batch.workers.slice()) {
            foreach (record; worker.records.slice()) {
                if (record.block.exists) {
                    apply(nearby, record, worker.faces.ptr[record.offset .. record.offset + record.count], worker.details.ptr[record.detailOffset .. record.detailOffset + record.detailCount], lacksOf(worker, record.slot));
                }
            }
            if (skyMeasure == SkyMeasure.on) {
                foreach (slot; worker.unapplied.slice()) {
                    noteUnapplied(worker, slot);
                }
            }
        }
    }

    void noteUnapplied(ref const WorkerMeshes worker, ChunkSlot slot) {
        MaybeIndex!uint block = batch.graph.chunks.blockOf(slot.slot);
        if (block.exists && block.value < renderBlocks.length && renderBlocks.ptr[block.value].exists) {
            uint chunkIndex = renderBlocks.ptr[block.value].value * CORNER_COUNT + slot.corner;
            if (chunkIndex < skyFaces.length) {
                lacksOf(worker, slot);
                SkyFaces* held = &skyFaces.ptr[chunkIndex];
                held.history.unapplied += 1;
                held.unappliedAwaited.clear();
                held.unappliedAwaited.appendAll(skyScratch.awaited.slice());
            }
        }
    }

    Flags!Lack lacksOf(ref const WorkerMeshes worker, ChunkSlot slot) {
        Flags!Lack made;
        skyScratch.awaited.clear();
        if (skyMeasure == SkyMeasure.on) {
            foreach (entry; worker.awaiting.slice()) {
                if (entry.waiter == slot) {
                    foreach (awaited; worker.awaited.ptr[entry.offset .. entry.offset + entry.count]) {
                        made.set(lackOf(*batch.graph, awaited));
                        skyScratch.awaited.append(awaited);
                    }
                }
            }
        }
        return made;
    }

    void noteArrived(ref SkyChange change, ref const SkyFaces before) {
        foreach (awaited; before.awaited.slice()) {
            bool still = false;
            foreach (now; skyScratch.awaited.slice()) {
                if (now == awaited) {
                    still = true;
                }
            }
            if (!still && awaited.part == GROUND_PART) {
                change.arrived[GROUND_CAME] += 1;
            } else if (!still && awaited.part >= CORNER_COUNT) {
                change.arrived[NODE_MADE] += 1;
            } else if (!still) {
                uint kind = 3;
                if (batch.graph.chunks.has(awaited.slot)) {
                    const(Chunk)* came = batch.graph.chunks.at(ChunkSlot(awaited.slot, cast(Corner) awaited.part));
                    if (came.state == ChunkState.populated && came.voxels.isOpaqueFill()) {
                        kind = 0;
                    } else if (came.state == ChunkState.populated && came.voxels.isUniform()) {
                        kind = 1;
                    } else if (came.state == ChunkState.populated) {
                        kind = 2;
                    }
                }
                if (batch.graph.nodeAt(awaited.slot).content == NodeContent.deep) {
                    kind += 4;
                }
                change.arrived[kind] += 1;
            }
        }
    }

    void settleDetail(ref LocalWorld world) {
        if (world.view.wantsSurfaceDetail()) {
            detailFill.idleFrames = 0;
            bool starting = detailFill.stage == DetailStage.off;
            if (starting) {
                world.graph.meshReach = MeshReach.surroundings;
                detailFill.stage = DetailStage.filling;
                prepareDetails();
            }
            if (starting || detailFill.isScanDue(world.streamer.travel, world.listVersion, world.view.detailRange())) {
                scanDetails(world);
            }
            if (starting) {
                detailFill.unfilled = world.graph.chunks.pending().length;
                detailFill.filled(0);
            }
        } else if (detailFill.stage != DetailStage.off) {
            detailFill.idleFrames += 1;
            if (detailFill.idleFrames > DETAIL_LINGER_FRAMES) {
                world.graph.meshReach = MeshReach.faces;
                batch.zone = DetailZone.init;
                foreach (drawable, chunkIndex; drawableChunks.slice()) {
                    forgetDetail(cast(uint) drawable, chunkIndex);
                }
                detailFill = DetailFill.init;
            }
        }
        if (batch.zone.nearby !is null) {
            batch.zone.nearby = &world.nearby[world.published];
            batch.zone.camera = world.cameraInNearbyFrame() * Point!float.origin();
        }
    }

    void settleLight(ref LocalWorld world, uint pixelsTall) {
        float cell = cast(float) cellLengthOf(world.graph.layout);
        float reach = lampReach(cell, pixelsTall, HALF_VERTICAL_FOV.value);
        float fineReach = fineReachOf(cell, pixelsTall, HALF_VERTICAL_FOV.value);
        Point!float camera = world.cameraInNearbyFrame() * Point!float.origin();
        batch.fine = DetailZone(&world.nearby[world.published], camera, coshf(fineReach));
        batch.keptFine = DetailZone(&world.nearby[world.published], camera, coshf(fineReach + DETAIL_MARGIN));
        world.shellReach = reach + logf(2.0f);
        if (lightFill.isScanDue(world.streamer.travel, world.listVersion, reach)) {
            foreach (drawable, chunkIndex; drawableChunks.slice()) {
                RenderChunk* entry = chunks.at(chunkIndex);
                ChunkSlot slot = ChunkSlot(entry.slot, cast(Corner)(chunkIndex % CORNER_COUNT));
                if (entry.marks.has(ChunkMark.coarse) && !world.graph.chunks.at(slot).isFineWaiting && batch.fine.holds(slot)) {
                    bool queued = world.graph.chunks.at(slot).isQueued;
                    world.graph.markChanged(slot);
                    if (!queued) {
                        meshTally.zoneMarked += 1;
                    }
                    if (!queued && world.graph.chunks.at(slot).isQueued) {
                        meshTally.zoneQueued += 1;
                    }
                }
            }
            lightFill = LightFill(world.streamer.travel, world.listVersion, reach);
        }
    }

    void scanDetails(ref LocalWorld world) {
        float range = world.view.detailRange();
        float within = range + CUBE_RADIUS + DETAIL_MARGIN;
        batch.zone = DetailZone(&world.nearby[world.published], world.cameraInNearbyFrame() * Point!float.origin(), coshf(within));
        float dropped = coshf(within + DETAIL_MARGIN);
        foreach (drawable, chunkIndex; drawableChunks.slice()) {
            RenderChunk* entry = chunks.at(chunkIndex);
            Corner corner = cast(Corner)(chunkIndex % CORNER_COUNT);
            MaybeIndex!uint index = batch.zone.nearby.indexOf(entry.slot);
            if (index.exists) {
                float apart = batch.zone.camera.coshDistance(batch.zone.nearby.nodes.ptr[index.value].transform * corner.cubeCenter);
                if (entry.detailCount == 0 && apart < batch.zone.coshWithin) {
                    world.graph.markChanged(ChunkSlot(entry.slot, corner));
                } else if (entry.detailCount > 0 && apart > dropped) {
                    forgetDetail(cast(uint) drawable, chunkIndex);
                }
            }
        }
        detailFill.scannedTravel = world.streamer.travel;
        detailFill.scannedList = world.listVersion;
        detailFill.scannedRange = range;
    }

    void releaseDetail(uint chunkIndex) {
        RenderChunk* entry = chunks.at(chunkIndex);
        if (entry.detailCount > 0) {
            detailAllocator.release(entry.detailOffset, entry.detailCount);
            entry.detailCount = 0;
        }
    }

    void forgetDetail(uint drawable, uint chunkIndex) {
        releaseDetail(chunkIndex);
        drawableRecords.ptr[drawable].detailStart = 0;
        storeDrawable(drawable, drawableRecords.ptr[drawable]);
    }

    void clearDetailRanges() {
        uint capacity = detailAllocator.capacity;
        detailAllocator.release();
        if (capacity > 0) {
            detailAllocator.grow(capacity);
        }
    }

    uint allocateDetails(uint count) {
        Maybe!uint offset = detailAllocator.allocate(count);
        if (!offset.exists) {
            growDetails(count);
            offset = detailAllocator.allocate(count);
            assert(offset.exists);
        }
        return offset.value;
    }

    uint renderIndexFor(uint block, Corner corner) {
        if (renderBlocks.length <= block) {
            renderBlocks.resize(block + 1);
        }
        if (!renderBlocks.ptr[block].exists) {
            uint render = renderBlockCount;
            if (freeRenderBlocks.length > 0) {
                render = freeRenderBlocks.ptr[freeRenderBlocks.length - 1];
                freeRenderBlocks.length -= 1;
            } else {
                renderBlockCount += 1;
                chunks.ensure(cast(size_t) renderBlockCount * CORNER_COUNT);
            }
            renderBlocks.ptr[block] = MaybeIndex!uint.of(render);
        }
        return renderBlocks.ptr[block].value * CORNER_COUNT + corner;
    }

    void apply(ref const NearbyScratch nearby, MeshRecord record, const(Quad)[] meshed, const(FaceDetail)[] details, Flags!Lack lacked) {
        uint chunkIndex = renderIndexFor(record.block.value, record.slot.corner);
        if (renderBlockCount > nodeCapacity) {
            replaceNodes(cast(uint) grownCapacity(nodeCapacity, renderBlockCount));
            refreshDrawableNodes(nearby);
        }
        RenderChunk* entry = chunks.at(chunkIndex);
        if (isDrawnAlike(entry, record)) {
            meshTally.dropped += 1;
            entry.marks.put(ChunkMark.partial, record.read == Neighbourhood.partial);
            if (skyMeasure == SkyMeasure.on) {
                if (skyFaces.length <= chunkIndex) {
                    skyFaces.resize(chunkIndex + 1);
                }
                SkyFaces* held = &skyFaces.ptr[chunkIndex];
                const(Chunk)* meshedChunk = batch.graph.chunks.at(record.slot);
                held.history = MeshHistory(held.history.sequence, cellsDigestOf(meshedChunk.voxels, batch.graph.layout.dimension), record.level, record.read, keptOf(*meshedChunk), meshedChunks, 0, record.resumed, record.emitters);
                held.unappliedAwaited.clear();
                held.lacked = lacked;
                Array!Awaited awaited = held.awaited;
                held.awaited = skyScratch.awaited;
                skyScratch.awaited = awaited;
            }
        } else {
            replaceMesh(nearby, chunkIndex, record, meshed, details, lacked);
        }
    }

    bool isDrawnAlike(const(RenderChunk)* entry, MeshRecord record) const {
        return entry.meshings > 0 && entry.marks.has(ChunkMark.coarse) == (record.level == Level.coarse) && entry.marks.has(ChunkMark.blended) == (record.blended == Blended.some) && entry.faceCount == record.count && entry.facesDigest == record.facesDigest && entry.detailCount == record.detailCount && entry.detailsDigest == record.detailsDigest;
    }

    void replaceMesh(ref const NearbyScratch nearby, uint chunkIndex, MeshRecord record, const(Quad)[] meshed, const(FaceDetail)[] details, Flags!Lack lacked) {
        RenderChunk* entry = chunks.at(chunkIndex);
        if (entry.faceCount > 0) {
            allocator.release(entry.faceOffset, entry.faceCount);
        }
        releaseDetail(chunkIndex);
        if (skyMeasure == SkyMeasure.on) {
            if (skyFaces.length <= chunkIndex) {
                skyFaces.resize(chunkIndex + 1);
            }
            fillSkyFaces(skyScratch, meshed, lacked);
            const(Chunk)* meshedChunk = batch.graph.chunks.at(record.slot);
            skyScratch.history = MeshHistory(meshedChunks, cellsDigestOf(meshedChunk.voxels, batch.graph.layout.dimension), record.level, record.read, keptOf(*meshedChunk), meshedChunks, 0, record.resumed, record.emitters);
            skyScratch.unappliedAwaited.clear();
        }
        uint digest = lightDigestOf(meshed);
        tallyMesh(nearby, entry, record, meshed.length, digest);
        if (entry.marks.has(ChunkMark.drawable) && meshed.length > 0 && digest != entry.lightDigest) {
            if (entry.marks.has(ChunkMark.coarse) == (record.level == Level.coarse)) {
                entry.lightChanges += 1;
                lightChangeCount += 1;
                if (skyMeasure == SkyMeasure.on) {
                    SkyChange change = skyChangeOf(record.slot, skyFaces.ptr[chunkIndex], skyScratch);
                    noteArrived(change, skyFaces.ptr[chunkIndex]);
                    skyChanges.append(change);
                }
            } else {
                levelChangeCount += 1;
                if (skyMeasure == SkyMeasure.on) {
                    SkyChange change = crossChangeOf(record.slot, skyFaces.ptr[chunkIndex], skyScratch);
                    noteArrived(change, skyFaces.ptr[chunkIndex]);
                    skyChanges.append(change);
                }
            }
        }
        if (skyMeasure == SkyMeasure.on) {
            SkyFaces held = skyFaces.ptr[chunkIndex];
            skyFaces.ptr[chunkIndex] = skyScratch;
            skyScratch = held;
        }
        entry.faceCount = cast(uint) meshed.length;
        entry.facesDigest = record.facesDigest;
        entry.detailsDigest = record.detailsDigest;
        entry.lightDigest = digest;
        entry.meshings += 1;
        entry.applied = meshedChunks;
        entry.slot = record.slot.slot;
        entry.marks.put(ChunkMark.blended, record.blended == Blended.some);
        entry.marks.put(ChunkMark.coarse, record.level == Level.coarse);
        entry.marks.put(ChunkMark.partial, record.read == Neighbourhood.partial);
        meshedChunks += 1;
        if (meshed.length == 0) {
            removeDrawable(chunkIndex);
        } else {
            entry.faceOffset = allocateFaces(entry.faceCount);
            uploadFaces(meshed, entry.faceOffset);
            if (details.length > 0) {
                entry.detailCount = cast(uint) details.length;
                entry.detailOffset = allocateDetails(entry.detailCount);
                uploadDetails(details, entry.detailOffset);
            }
            writeDrawable(chunkIndex, record.slot, placeNode(nearby, chunkIndex));
        }
    }

    void forget(const(Unloaded)[] unloaded) {
        if (batch.stage == MeshStage.joined) {
            foreach (ref worker; batch.workers.slice()) {
                foreach (ref record; worker.records.slice()) {
                    foreach (released; unloaded) {
                        if (released.block == record.block) {
                            record.block = MaybeIndex!uint.init;
                        }
                    }
                }
            }
        }
        batch.forgetUnloaded(unloaded);
        foreach (released; unloaded) {
            if (released.block.exists && released.block.value < renderBlocks.length && renderBlocks.ptr[released.block.value].exists) {
                uint render = renderBlocks.ptr[released.block.value].value;
                foreach (corner; 0 .. CORNER_COUNT) {
                    uint chunkIndex = render * CORNER_COUNT + corner;
                    RenderChunk* entry = chunks.at(chunkIndex);
                    if (entry.faceCount > 0) {
                        allocator.release(entry.faceOffset, entry.faceCount);
                    }
                    releaseDetail(chunkIndex);
                    removeDrawable(chunkIndex);
                    Flags!ChunkMark kept;
                    kept.put(ChunkMark.unlisted, entry.marks.has(ChunkMark.unlisted));
                    *entry = RenderChunk.init;
                    entry.marks = kept;
                    if (chunkIndex < skyFaces.length) {
                        skyFaces.ptr[chunkIndex].faces.release();
                        skyFaces.ptr[chunkIndex].awaited.release();
                        skyFaces.ptr[chunkIndex].unappliedAwaited.release();
                        skyFaces.ptr[chunkIndex] = SkyFaces.init;
                    }
                }
                freeRenderBlocks.append(render);
                placedVersions.ptr[render] = Maybe!uint.init;
                renderBlocks.ptr[released.block.value] = MaybeIndex!uint.init;
            }
        }
    }

    uint allocateFaces(uint count) {
        Maybe!uint offset = allocator.allocate(count);
        if (!offset.exists) {
            growFaces(count);
            offset = allocator.allocate(count);
            assert(offset.exists);
        }
        return offset.value;
    }

    void writeDrawable(uint chunkIndex, ChunkSlot slot, MaybeIndex!uint node) {
        RenderChunk* entry = chunks.at(chunkIndex);
        if (!entry.marks.has(ChunkMark.drawable)) {
            makeDrawableRoom();
            entry.drawable = drawableCount;
            entry.marks.set(ChunkMark.drawable);
            drawableChunks.append(chunkIndex);
            drawableRecords.append(DrawableRecord.init);
        }
        setDrawable(entry.drawable, DrawableRecord(recordedNode(node), slot.corner, entry.faceOffset, entry.faceCount, entry.detailStart(), entry.marks.has(ChunkMark.blended)));
        noteNode(chunkIndex, node);
    }

    void removeDrawable(uint chunkIndex) {
        RenderChunk* entry = chunks.at(chunkIndex);
        if (entry.marks.has(ChunkMark.drawable)) {
            uint last = drawableCount - 1;
            uint movedChunk = drawableChunks.ptr[last];
            setDrawable(entry.drawable, drawableRecords.ptr[last]);
            drawableChunks.ptr[entry.drawable] = movedChunk;
            chunks.at(movedChunk).drawable = entry.drawable;
            drawableChunks.length = last;
            drawableRecords.length = last;
            entry.marks.clear(ChunkMark.drawable);
        }
    }

    bool isDrawn(ref const Graph graph, NodeId id, Corner corner) const {
        MaybeIndex!uint slot = graph.slotOf(id);
        MaybeIndex!uint block;
        if (slot.exists) {
            block = graph.chunks.blockOf(slot.value);
        }
        if (block.exists && block.value < renderBlocks.length && renderBlocks.ptr[block.value].exists) {
            const(RenderChunk)* entry = chunks.at(renderBlocks.ptr[block.value].value * CORNER_COUNT + corner);
            return entry.marks.has(ChunkMark.drawable) && !entry.marks.has(ChunkMark.nodeMissing);
        } else {
            return false;
        }
    }

    Level levelOf(MaybeIndex!uint block, Corner corner) const {
        if (block.exists && block.value < renderBlocks.length && renderBlocks.ptr[block.value].exists && chunks.at(renderBlocks.ptr[block.value].value * CORNER_COUNT + corner).marks.has(ChunkMark.coarse)) {
            return Level.coarse;
        } else {
            return Level.fine;
        }
    }

    Neighbourhood readOf(MaybeIndex!uint block, Corner corner) const {
        if (block.exists && block.value < renderBlocks.length && renderBlocks.ptr[block.value].exists && chunks.at(renderBlocks.ptr[block.value].value * CORNER_COUNT + corner).marks.has(ChunkMark.partial)) {
            return Neighbourhood.partial;
        } else {
            return Neighbourhood.whole;
        }
    }

    uint meshingsOf(MaybeIndex!uint block, Corner corner) const {
        if (block.exists && block.value < renderBlocks.length && renderBlocks.ptr[block.value].exists) {
            return chunks.at(renderBlocks.ptr[block.value].value * CORNER_COUNT + corner).meshings;
        } else {
            return 0;
        }
    }

    uint lightChangesOf(MaybeIndex!uint block, Corner corner) const {
        if (block.exists && block.value < renderBlocks.length && renderBlocks.ptr[block.value].exists) {
            return chunks.at(renderBlocks.ptr[block.value].value * CORNER_COUNT + corner).lightChanges;
        } else {
            return 0;
        }
    }

    const(SkyFaces)* skyFacesOf(MaybeIndex!uint block, Corner corner) const {
        if (block.exists && block.value < renderBlocks.length && renderBlocks.ptr[block.value].exists && renderBlocks.ptr[block.value].value * CORNER_COUNT + corner < skyFaces.length) {
            return &skyFaces.ptr[renderBlocks.ptr[block.value].value * CORNER_COUNT + corner];
        } else {
            return null;
        }
    }

    uint digestOf(MaybeIndex!uint block, Corner corner) const {
        if (block.exists && block.value < renderBlocks.length && renderBlocks.ptr[block.value].exists) {
            return chunks.at(renderBlocks.ptr[block.value].value * CORNER_COUNT + corner).lightDigest;
        } else {
            return 0;
        }
    }

    void releaseDrawList() {
        batch.release();
        drawableChunks.release();
        drawableRecords.release();
        airsPending.release();
        placedVersions.release();
        unlisted.release();
        allocator.release();
        detailAllocator.release();
        chunks.release();
        renderBlocks.release();
        freeRenderBlocks.release();
        releaseSkyFaces();
        skyFaces.release();
        skyScratch.faces.release();
        skyScratch.awaited.release();
        skyScratch.unappliedAwaited.release();
        skyChanges.release();
    }
}
