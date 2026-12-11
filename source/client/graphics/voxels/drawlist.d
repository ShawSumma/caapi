module client.graphics.voxels.drawlist;

import core.stdc.math : asinhf, fabsf, tanf;
import base.maybe : MaybeIndex;
import base.numbers : lowerOf;
import client.graphics.matrices : MATRIX_FLOATS, flatten;
import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, cubeCenter, cubeToNode;
import common.node : COARSE_SCALE;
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
}

enum ChunkMark : ubyte {
    drawable,
    nodeMissing,
    unlisted,
    blended,
    unlit,
    coarse,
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

struct RenderChunk {
    uint faceOffset;
    uint faceCount;
    uint detailOffset;
    uint detailCount;
    uint drawable;
    uint slot;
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

mixin template DrawList() {
    import base.allocator : RangeAllocator;
    import base.array : Array;
    import base.maybe : Maybe, MaybeIndex;
    import base.slab : Slab;
    import client.detail : DetailZone, FaceDetail;
    import client.graphics.matrices : flatten;
    import client.graphics.voxels.drawlist : ChunkMark, DETAIL_LINGER_FRAMES, DETAIL_MARGIN, DetailFill, DetailStage, DrawableRecord, ListedNode, RenderChunk, recordedNode;
    import client.meshing : Blended, Lighting, MeshBatch, MeshRecord, Quad, WorkerMeshes;
    import common.node : COARSE_SCALE, Level;
    import client.graphics.voxels.drawlist : LightFill, fineReachOf, lampReach;
    import client.graphics.uniforms : HALF_VERTICAL_FOV;
    import client.structures : cellLengthOf;
    import client.world : LocalWorld;
    import common.eviction : Unloaded;
    import common.graph : MeshReach;
    import common.node : ChunkSlot;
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
    uint listedNodes;
    uint renderBlockCount;
    uint meshedChunks;

    uint drawableCount() const {
        return cast(uint) drawableChunks.length;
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
        listedVersion = Maybe!uint.init;
        listedNodes = 0;
        meshedChunks = 0;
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

    void applyRecords(ref const NearbyScratch nearby) {
        foreach (worker; batch.workers.slice()) {
            foreach (record; worker.records.slice()) {
                apply(nearby, record, worker.faces.ptr[record.offset .. record.offset + record.count], worker.details.ptr[record.detailOffset .. record.detailOffset + record.detailCount]);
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
        batch.lit = DetailZone(&world.nearby[world.published], camera, coshf(reach + CUBE_RADIUS + DETAIL_MARGIN));
        batch.fine = DetailZone(&world.nearby[world.published], camera, coshf(fineReach));
        world.shellReach = reach + logf(2.0f);
        if (lightFill.isScanDue(world.streamer.travel, world.listVersion, reach)) {
            foreach (drawable, chunkIndex; drawableChunks.slice()) {
                RenderChunk* entry = chunks.at(chunkIndex);
                ChunkSlot slot = ChunkSlot(entry.slot, cast(Corner)(chunkIndex % CORNER_COUNT));
                if ((entry.marks.has(ChunkMark.unlit) && batch.lit.holds(slot)) || (entry.marks.has(ChunkMark.coarse) && batch.fine.holds(slot))) {
                    world.graph.markChanged(slot);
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

    void apply(ref const NearbyScratch nearby, MeshRecord record, const(Quad)[] meshed, const(FaceDetail)[] details) {
        uint chunkIndex = renderIndexFor(record.block.value, record.slot.corner);
        if (renderBlockCount > nodeCapacity) {
            replaceNodes(cast(uint) grownCapacity(nodeCapacity, renderBlockCount));
            refreshDrawableNodes(nearby);
        }
        RenderChunk* entry = chunks.at(chunkIndex);
        if (entry.faceCount > 0) {
            allocator.release(entry.faceOffset, entry.faceCount);
        }
        releaseDetail(chunkIndex);
        entry.faceCount = cast(uint) meshed.length;
        entry.slot = record.slot.slot;
        entry.marks.put(ChunkMark.blended, record.blended == Blended.some);
        entry.marks.put(ChunkMark.unlit, record.lighting == Lighting.unlit);
        entry.marks.put(ChunkMark.coarse, record.level == Level.coarse);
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
        setDrawable(entry.drawable, DrawableRecord(recordedNode(node), slot.corner, entry.faceOffset, entry.faceCount, entry.detailStart()));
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

    Level levelOf(MaybeIndex!uint block, Corner corner) const {
        if (block.exists && block.value < renderBlocks.length && renderBlocks.ptr[block.value].exists && chunks.at(renderBlocks.ptr[block.value].value * CORNER_COUNT + corner).marks.has(ChunkMark.coarse)) {
            return Level.coarse;
        } else {
            return Level.fine;
        }
    }

    void releaseDrawList() {
        batch.release();
        drawableChunks.release();
        drawableRecords.release();
        placedVersions.release();
        unlisted.release();
        allocator.release();
        detailAllocator.release();
        chunks.release();
        renderBlocks.release();
        freeRenderBlocks.release();
    }
}
